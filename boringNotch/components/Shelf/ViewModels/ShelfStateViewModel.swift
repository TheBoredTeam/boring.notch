//
//  ShelfStateViewModel.swift
//  boringNotch
//
//  Created by Alexander on 2025-10-09.

import Foundation
import AppKit

@MainActor
final class ShelfStateViewModel: ObservableObject {
    static let shared = ShelfStateViewModel()

    @Published private(set) var items: [ShelfItem] = [] {
        didSet { schedulePersistence() }
    }

    @Published var isLoading: Bool = false

    var isEmpty: Bool { items.isEmpty }

    // Debounced persistence
    private var persistenceTask: Task<Void, Never>?
    private let persistenceDelay: Duration = .seconds(1)

    private init() {
        items = ShelfPersistenceService.shared.load()
    }

    private func schedulePersistence() {
        persistenceTask?.cancel()
        persistenceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: self?.persistenceDelay ?? .seconds(1))
            guard let self = self, !Task.isCancelled else { return }
            await ShelfPersistenceService.shared.saveAsync(self.items)
        }
    }

    func add(_ newItems: [ShelfItem]) {
        guard !newItems.isEmpty else { return }
        var merged = items
        // Deduplicate by identityKey while preserving order (existing first)
        var seen: Set<String> = Set(merged.map { $0.identityKey })
        for it in newItems {
            let key = it.identityKey
            if !seen.contains(key) {
                merged.append(it)
                seen.insert(key)
            } else if it.isTemporary {
                let existingURLs = Set(merged.compactMap { $0.fileURL?.standardizedFileURL.resolvingSymlinksInPath() })
                if let dupURL = it.fileURL?.standardizedFileURL.resolvingSymlinksInPath(),
                   !existingURLs.contains(dupURL) {
                    it.cleanupStoredData()
                }
            }
        }
        items = merged
    }

    func remove(_ item: ShelfItem) {
        items.removeAll { $0.id == item.id }
        let remainingURLs = activeFileURLs()
        if let itemURL = item.fileURL?.standardizedFileURL.resolvingSymlinksInPath(),
           remainingURLs.contains(itemURL) {
            return
        }
        item.cleanupStoredData()
    }

    func clear() {
        let removedItems = items
        items.removeAll()
        ShelfSelectionModel.shared.clear()
        for item in removedItems {
            item.cleanupStoredData()
        }
        TemporaryFileStorageService.shared.cleanupOrphanedTemporaryFiles(referencedURLs: [])
    }

    func activeFileURLs() -> Set<URL> {
        var urls: Set<URL> = []
        for item in items {
            if case .file(let bookmarkData) = item.kind,
               let resolved = Bookmark(data: bookmarkData).resolvedURL {
                urls.insert(resolved.standardizedFileURL.resolvingSymlinksInPath())
            }
        }
        return urls
    }

    func cleanupOrphanedTemporaryFiles() {
        TemporaryFileStorageService.shared.cleanupOrphanedTemporaryFiles(referencedURLs: activeFileURLs())
    }

    func updateBookmark(for item: ShelfItem, bookmark: Data) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        if case .file = items[idx].kind {
            items[idx] = ShelfItem(id: items[idx].id, kind: .file(bookmark: bookmark), isTemporary: items[idx].isTemporary)
        }
    }

    func load(_ providers: [NSItemProvider]) {
        guard !providers.isEmpty else { return }
        isLoading = true
        Task { [weak self] in
            let dropped = await ShelfDropService.items(from: providers)
            await MainActor.run {
                self?.add(dropped)
                self?.isLoading = false
            }
        }
    }

    func cleanupInvalidItems() {
        Task { [weak self] in
            guard let self else { return }
            var keep: [ShelfItem] = []
            for item in self.items {
                switch item.kind {
                case .file(let data):
                    let bookmark = Bookmark(data: data)
                    if await bookmark.validate() {
                        keep.append(item)
                    } else {
                        item.cleanupStoredData()
                    }
                default:
                    keep.append(item)
                }
            }
            await MainActor.run {
                self.items = keep
                self.cleanupOrphanedTemporaryFiles()
            }
        }
    }

    /// Resolves the file URL for an item and updates the bookmark if stale.
    /// Use this for user-initiated actions where bookmark refresh is desired.
    func resolveAndUpdateBookmark(for item: ShelfItem) -> URL? {
        guard case .file(let bookmarkData) = item.kind else { return nil }
        let bookmark = Bookmark(data: bookmarkData)
        let result = bookmark.resolve()
        if let refreshed = result.refreshedData, refreshed != bookmarkData {
            NSLog("Bookmark for \(item) stale; refreshing")
            updateBookmark(for: item, bookmark: refreshed)
        }
        return result.url
    }

    func resolveFileURLs(for items: [ShelfItem]) -> [URL] {
        items.compactMap { $0.fileURL }
    }

    @MainActor
    func flushSync() {
        // Cancel any scheduled persistence task (we'll save synchronously now)
        persistenceTask?.cancel()
        persistenceTask = nil

        // Perform a synchronous, atomic save to disk
        ShelfPersistenceService.shared.save(self.items)
    }
}

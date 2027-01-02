//
//  ClipboardView.swift
//  boringNotch
//
//  Clipboard history tab: click an item to paste it into the app you were using.
//

import SwiftUI

struct ClipboardView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var clipboard = ClipboardManager.shared
    @State private var pastedID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Clipboard")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.gray)
                Spacer()
                if !clipboard.items.isEmpty {
                    Button("Clear") { clipboard.clear() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(.gray)
                }
            }

            if clipboard.items.isEmpty {
                Text("Copy something and it will show up here.\nClick an item to paste it.")
                    .font(.system(size: 12))
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(clipboard.items) { item in
                            ClipboardRow(item: item, isPasted: pastedID == item.id) {
                                guard pastedID == nil else { return }
                                // Brief checkmark so you can see what was picked, then paste.
                                withAnimation(.easeOut(duration: 0.15)) { pastedID = item.id }
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(220))
                                    vm.close()
                                    clipboard.paste(item)
                                    pastedID = nil
                                }
                            } onDelete: {
                                withAnimation(.smooth) { clipboard.remove(item) }
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct ClipboardRow: View {
    let item: ClipboardItem
    let isPasted: Bool
    let onPaste: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 8) {
            preview
            Spacer(minLength: 4)
            if isPasted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.green)
                    .transition(.scale.combined(with: .opacity))
            } else {
                Text(item.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                    .font(.system(size: 10))
                    .foregroundStyle(.gray.opacity(0.7))
                    .lineLimit(1)
                RemoveButton(rowHovered: isHovering, help: "Remove from history", action: onDelete)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isPasted ? Color.green.opacity(0.18)
                      : isHovering ? Color.white.opacity(0.1) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture(perform: onPaste)
        .help("Click to paste")
    }

    @ViewBuilder
    private var preview: some View {
        switch item.kind {
        case .text:
            HStack(spacing: 8) {
                Image(systemName: "doc.text")
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
                    .frame(width: 20)
                Text(singleLine(item.text ?? ""))
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        case .image:
            HStack(spacing: 8) {
                if let image = ClipboardManager.shared.image(for: item) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 20, height: 20)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(.gray)
                        .frame(width: 20)
                }
                Text("Image")
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
            }
        }
    }

    private func singleLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ⏎ ")
    }
}

/// Small round ✕: faint until its row (or the button itself) is hovered.
struct RemoveButton: View {
    var rowHovered: Bool
    var help: String
    let action: () -> Void

    @State private var selfHovered = false

    var body: some View {
        let active = rowHovered || selfHovered
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.white.opacity(active ? 0.9 : 0.35))
                .frame(width: 16, height: 16)
                .background(Circle().fill(Color.white.opacity(selfHovered ? 0.28 : active ? 0.15 : 0.06)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { selfHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: active)
        .help(help)
    }
}

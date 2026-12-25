//
//  LiveLyricsComponents.swift
//  boringNotch
//

import SwiftUI

@MainActor
enum LyricsFont {
    static let synced: NSFont = {
        let bold = NSFont.systemFont(ofSize: 16, weight: .bold)
        return bold.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 16) } ?? bold
    }()
    static let plain = NSFont.systemFont(ofSize: 13, weight: .medium)

    static func width(of text: String, font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width) + 1
    }
}

/// Untimed lyrics as one long row that only moves when scrolled.
struct PlainLyricsStrip: View {
    private let text: String
    private let width: CGFloat
    private let maximumPosition: CGFloat
    @State private var position: CGFloat = 0

    init(text: String, width: CGFloat) {
        let joined = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        self.text = joined
        self.width = width
        maximumPosition = max(LyricsFont.width(of: joined, font: LyricsFont.plain) - width + LyricsPan.trailingFade, 0)
    }

    var body: some View {
        Text(verbatim: text)
            .font(Font(LyricsFont.plain))
            .foregroundStyle(.white.opacity(0.75))
            .lineLimit(1)
            .fixedSize()
            .offset(x: LiveLyricsView.leadingInset - position)
            .frame(width: width + LiveLyricsView.leadingInset, alignment: .leading)
            .background(LyricsScrollMonitor { delta in
                position = min(max(position - delta, 0), maximumPosition)
            })
    }
}

/// Reports wheel travel over its bounds, from either axis, as horizontal points.
struct LyricsScrollMonitor: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = PassthroughView()
        context.coordinator.onScroll = onScroll
        context.coordinator.install(on: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onScroll = onScroll
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    private final class PassthroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    @MainActor
    final class Coordinator {
        /// A notched mouse wheel reports lines rather than points.
        private static let pointsPerLine: CGFloat = 10

        var onScroll: (CGFloat) -> Void = { _ in }
        private var monitor: Any?

        func install(on view: NSView) {
            remove()
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self, weak view] event in
                if let view, event.window === view.window,
                   view.bounds.contains(view.convert(event.locationInWindow, from: nil)) {
                    let isHorizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
                    let delta = isHorizontal ? event.scrollingDeltaX : event.scrollingDeltaY
                    if delta != 0 {
                        self?.onScroll(event.hasPreciseScrollingDeltas ? delta : delta * Self.pointsPerLine)
                    }
                }
                return event
            }
        }

        func remove() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
    }
}

struct LyricLineButton: View {
    let text: String
    let color: Color
    let isActive: Bool
    let hitArea: CGRect
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(verbatim: text)
                .font(Font(LyricsFont.synced))
                .foregroundStyle(color)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 4)
                .frame(height: LiveLyricsView.height)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(.white.opacity(isHovering ? 0.12 : 0))
                )
                .contentShape(Path(hitArea))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// Stands for an instrumental stretch, and for lyrics still loading.
struct LyricsDots: View {
    private static let diameter: CGFloat = 6
    private static let spacing: CGFloat = 5
    static let width = 3 * diameter + 2 * spacing

    let color: Color
    let isBreathing: Bool

    var body: some View {
        Group {
            // The animator is only in the tree while breathing, so nothing keeps animating otherwise.
            if isBreathing {
                PhaseAnimator([false, true]) { isExpanded in
                    dots
                        .scaleEffect(isExpanded ? 1 : 0.75, anchor: .leading)
                        .opacity(isExpanded ? 1 : 0.5)
                } animation: { _ in
                    .easeInOut(duration: 1.1)
                }
            } else {
                dots
            }
        }
        .padding(.horizontal, 4)
        .accessibilityHidden(true)
    }

    private var dots: some View {
        HStack(spacing: Self.spacing) {
            ForEach(0..<3, id: \.self) { _ in
                Circle()
                    .fill(color)
                    .frame(width: Self.diameter, height: Self.diameter)
            }
        }
    }
}

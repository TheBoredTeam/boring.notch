//
//  WindowCard.swift
//  boringNotch
//
//  One open window, with its picture and controls.
//

import SwiftUI

struct WindowCard: View {
    let window: AppWindow
    var size = CGSize(width: 184, height: 112)
    var isSelected = false
    var showsIcon = true
    var onAction: ((WindowAction) -> Void)?
    let onOpen: () -> Void

    @ObservedObject private var manager = WindowManager.shared
    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 5) {
            picture
                .frame(width: size.width, height: size.height)
                .overlay(alignment: .topLeading) { controls.padding(6) }
            HStack(spacing: 5) {
                if showsIcon, let icon = manager.icon(for: window.pid) {
                    Image(nsImage: icon).resizable().frame(width: 14, height: 14)
                }
                Text(window.displayTitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isSelected || isHovering ? .white : .white.opacity(0.65))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(width: size.width, height: 16)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.white.opacity(isSelected ? 0.2 : isHovering ? 0.1 : 0))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isSelected ? Color.effectiveAccent : .clear, lineWidth: 2)
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture(perform: onOpen)
        .onHover { isHovering = $0 }
        .animation(Motion.quick, value: isHovering)
        .animation(Motion.quick, value: isSelected)
        .help(window.displayTitle)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(window.appName), \(window.displayTitle)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onOpen)
    }

    @ViewBuilder private var picture: some View {
        ZStack {
            if let image = manager.thumbnails[window.id] {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .opacity(window.isMinimized ? 0.5 : 1)
                    .transition(.opacity)
            } else {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.07))
                if let icon = manager.icon(for: window.pid) {
                    Image(nsImage: icon).resizable().scaledToFit().frame(height: min(48, size.height * 0.55))
                }
            }
            if window.isMinimized {
                Image(systemName: "minus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.white, .black.opacity(0.6))
            }
        }
        .animation(.easeOut(duration: 0.2), value: manager.thumbnails[window.id])
    }

    @ViewBuilder private var controls: some View {
        if isHovering, let onAction {
            HStack(spacing: 5) {
                control("xmark", .red, "Close window") { onAction(.close) }
                if window.isMinimized {
                    control("arrow.up", .yellow, "Restore window") { onAction(.restore) }
                } else {
                    control("minus", .yellow, "Minimize window") { onAction(.minimize) }
                }
                control("arrow.up.left.and.arrow.down.right", .green, window.isFullScreen ? "Exit full screen" : "Full screen") { onAction(.fullScreen) }
                control("power", .gray, "Quit \(window.appName)") { onAction(.quit) }
            }
            .transition(.scale(scale: 0.8, anchor: .topLeading).combined(with: .opacity))
        }
    }

    private func control(_ symbol: String, _ color: Color, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.black.opacity(0.7))
                .frame(width: 16, height: 16)
                .background(Circle().fill(color))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

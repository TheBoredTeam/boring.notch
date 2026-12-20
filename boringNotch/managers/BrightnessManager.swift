//  BrightnessManager.swift
//  boringNotch
//
//  Created by JeanLouis on 08/22/24.

import AppKit
import Defaults

private let passiveBrightnessPollInterval: TimeInterval = 0.35
private let passiveBrightnessChangeThreshold: Float = 0.005

private func startPassiveBrightnessMonitor(
	type: SneakContentType,
	isAvailable: @escaping () async -> Bool,
	readValue: @escaping () async -> Float?,
	onChange: @escaping (Float) -> Void
) -> Task<Void, Never> {
	Task {
		guard await isAvailable() else { return }

		var lastValue = await readValue()
		if let initial = lastValue {
			onChange(initial)
		}

		while !Task.isCancelled {
			try? await Task.sleep(for: .seconds(passiveBrightnessPollInterval))
			guard !Task.isCancelled else { break }
			guard Defaults[.showNotchHUD], !Defaults[.hudReplacement] else { continue }

			guard let current = await readValue() else { continue }
			guard let previous = lastValue else {
				lastValue = current
				onChange(current)
				continue
			}

			guard abs(current - previous) > passiveBrightnessChangeThreshold else { continue }
			lastValue = current
			onChange(current)
			await MainActor.run {
				BoringViewCoordinator.shared.toggleSneakPeek(
					status: true,
					type: type,
					value: CGFloat(current)
				)
			}
		}
	}
}

final class BrightnessManager: ObservableObject {
	static let shared = BrightnessManager()

	@Published private(set) var rawBrightness: Float = 0
	@Published private(set) var animatedBrightness: Float = 0
	@Published private(set) var lastChangeAt: Date = .distantPast

	private let visibleDuration: TimeInterval = 1.2
	private let client = XPCHelperClient.shared
	private var monitorTask: Task<Void, Never>?

	private init() { refresh() }

	var shouldShowOverlay: Bool { Date().timeIntervalSince(lastChangeAt) < visibleDuration }

	func startPassiveMonitoring() {
		guard monitorTask == nil else { return }
		monitorTask = startPassiveBrightnessMonitor(
			type: .brightness,
			isAvailable: { [client] in await client.isScreenBrightnessAvailable() },
			readValue: { [client] in await client.currentScreenBrightness() },
			onChange: { [weak self] value in self?.publish(brightness: value, touchDate: false) }
		)
	}

	func stopPassiveMonitoring() {
		monitorTask?.cancel()
		monitorTask = nil
	}

	func refresh() {
		Task { @MainActor in
			if let current = await client.currentScreenBrightness() {
				publish(brightness: current, touchDate: false)
			}
		}
	}

	@MainActor func setRelative(delta: Float) {
		Task { @MainActor in
			let starting = await client.currentScreenBrightness() ?? rawBrightness
			let target = max(0, min(1, starting + delta))
			let ok = await client.setScreenBrightness(target)
			if ok {
				publish(brightness: target, touchDate: true)
			} else {
				refresh()
			}
			BoringViewCoordinator.shared.toggleSneakPeek(status: true, type: .brightness, value: CGFloat(target))
		}
	}

	func setAbsolute(value: Float) {
		let clamped = max(0, min(1, value))
		Task { @MainActor in
			let ok = await client.setScreenBrightness(clamped)
			if ok {
				publish(brightness: clamped, touchDate: true)
			} else {
				refresh()
			}
		}
	}

	private func publish(brightness: Float, touchDate: Bool) {
		DispatchQueue.main.async {
			if self.rawBrightness != brightness || touchDate {
				if touchDate { self.lastChangeAt = Date() }
				self.rawBrightness = brightness
				self.animatedBrightness = brightness
			}
		}
	}
}

// (DisplayServices helpers moved into XPC helper)

// MARK: - Keyboard Backlight Controller
final class KeyboardBacklightManager: ObservableObject {
	static let shared = KeyboardBacklightManager()

	@Published private(set) var rawBrightness: Float = 0
	@Published private(set) var lastChangeAt: Date = .distantPast

	private let visibleDuration: TimeInterval = 1.2
	private let client = XPCHelperClient.shared
	private var monitorTask: Task<Void, Never>?

	private init() { refresh() }

	var shouldShowOverlay: Bool { Date().timeIntervalSince(lastChangeAt) < visibleDuration }

	func startPassiveMonitoring() {
		guard monitorTask == nil else { return }
		monitorTask = startPassiveBrightnessMonitor(
			type: .backlight,
			isAvailable: { [client] in await client.isKeyboardBrightnessAvailable() },
			readValue: { [client] in await client.currentKeyboardBrightness() },
			onChange: { [weak self] value in self?.publish(brightness: value, touchDate: false) }
		)
	}

	func stopPassiveMonitoring() {
		monitorTask?.cancel()
		monitorTask = nil
	}

	func refresh() {
		Task { @MainActor in
			if let current = await client.currentKeyboardBrightness() {
				publish(brightness: current, touchDate: false)
			}
		}
	}

	@MainActor func setRelative(delta: Float) {
		Task { @MainActor in
			let starting = await client.currentKeyboardBrightness() ?? rawBrightness
			let target = max(0, min(1, starting + delta))
			let ok = await client.setKeyboardBrightness(target)
			if ok {
				publish(brightness: target, touchDate: true)
			} else {
				refresh()
			}
			BoringViewCoordinator.shared.toggleSneakPeek(
				status: true,
				type: .backlight,
				value: CGFloat(target)
			)
		}
	}

	func setAbsolute(value: Float) {
		let clamped = max(0, min(1, value))
		Task { @MainActor in
			let ok = await client.setKeyboardBrightness(clamped)
			if ok {
				publish(brightness: clamped, touchDate: true)
			} else {
				refresh()
			}
		}
	}

	private func publish(brightness: Float, touchDate: Bool) {
		DispatchQueue.main.async {
			if self.rawBrightness != brightness || touchDate {
				if touchDate { self.lastChangeAt = Date() }
				self.rawBrightness = brightness
			}
		}
	}
}


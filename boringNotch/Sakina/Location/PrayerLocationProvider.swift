import AppKit
import CoreLocation
import Defaults
import Foundation
import Observation
import SakinaKit

@MainActor
@Observable
final class PrayerLocationProvider: NSObject, CLLocationManagerDelegate {
    static let shared = PrayerLocationProvider()

    private(set) var location: PrayerLocation?
    private(set) var needsManualCity = false
    private(set) var revision = 0

    @ObservationIgnored private var manager: CLLocationManager?
    @ObservationIgnored private var lookup = LocationLookup()
    @ObservationIgnored private var retry = LocationRetry()
    @ObservationIgnored private var isRequestingFix = false
    @ObservationIgnored private var authorization: CLAuthorizationStatus?
    @ObservationIgnored private var timeoutTask: Task<Void, Never>?
    @ObservationIgnored private var geocodeTask: Task<Void, Never>?
    @ObservationIgnored private var nextAttemptTask: Task<Void, Never>?
    @ObservationIgnored private var toggleTask: Task<Void, Never>?
    @ObservationIgnored private var isAutomatic = false
    @ObservationIgnored private let geocoder = CLGeocoder()

    private static let timeout: Duration = .seconds(15)

    override private init() {
        super.init()
    }

    func start() {
        guard toggleTask == nil else { return }
        observe(.NSSystemTimeZoneDidChange, in: .default) { $0.timeZoneDidChange() }
        observe(NSWorkspace.willSleepNotification, in: NSWorkspace.shared.notificationCenter) { $0.cancelRequest() }
        observe(NSWorkspace.didWakeNotification, in: NSWorkspace.shared.notificationCenter) { $0.requestFix() }
        toggleTask = Task { [weak self] in
            for await automatic in Defaults.updates(.useAutomaticLocation, initial: false) {
                guard let self else { return }
                if automatic != self.isAutomatic {
                    self.restart()
                }
            }
        }
        restart()
    }

    func setManualCity(_ city: PrayerLocation) {
        Defaults[.prayerLocation] = city
        let isAwaitingPermission = isAutomatic && authorization == .notDetermined
        if !needsManualCity && !isAwaitingPermission {
            Defaults[.useAutomaticLocation] = false
        }
        needsManualCity = needsManualCity && Defaults[.useAutomaticLocation]
        publish(city)
    }

    private func observe(
        _ name: Notification.Name,
        in center: NotificationCenter,
        perform action: @escaping @Sendable @MainActor (PrayerLocationProvider) -> Void
    ) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
            }
        }
    }

    private func restart() {
        isAutomatic = Defaults[.useAutomaticLocation]
        if isAutomatic {
            needsManualCity = false
            if let stored = Defaults[.lastAutomaticLocation] ?? Defaults[.prayerLocation] {
                publish(stored)
            }
            requestFix()
        } else {
            cancelRequest()
            forgetAutomaticLocation()
            useManualCity()
        }
    }

    private func timeZoneDidChange() {
        TimeZone.ReferenceType.resetSystemTimeZone()
        revision += 1
        requestFix()
    }

    private func requestFix() {
        retry.reset()
        attemptFix()
    }

    private func attemptFix() {
        guard isAutomatic else { return }
        cancelRequest()
        let manager = self.manager ?? makeManager()
        let status = manager.authorizationStatus
        authorization = status
        switch status {
        case .denied, .restricted:
            forgetAutomaticLocation()
            useManualCity()
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        default:
            isRequestingFix = true
            scheduleTimeout()
            manager.requestLocation()
        }
    }

    private func makeManager() -> CLLocationManager {
        let manager = CLLocationManager()
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.delegate = self
        self.manager = manager
        return manager
    }

    private func cancelRequest() {
        manager?.stopUpdatingLocation()
        isRequestingFix = false
        timeoutTask?.cancel()
        nextAttemptTask?.cancel()
        geocodeTask?.cancel()
        geocoder.cancelGeocode()
    }

    private func attemptFix(after delay: Duration) {
        nextAttemptTask?.cancel()
        nextAttemptTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.attemptFix()
        }
    }

    private func forgetAutomaticLocation() {
        Defaults[.lastAutomaticLocation] = nil
        lookup = LocationLookup()
    }

    private func scheduleTimeout() {
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Self.timeout)
            guard !Task.isCancelled, let self else { return }
            self.useManualCityIfNeeded()
            self.attemptFix(after: self.retry.delayAfterFailure())
        }
    }

    private func fixFailed() {
        cancelRequest()
        useManualCityIfNeeded()
        attemptFix(after: retry.delayAfterFailure())
    }

    private func useManualCityIfNeeded() {
        if Defaults[.lastAutomaticLocation] == nil {
            useManualCity()
        }
    }

    private func useManualCity() {
        let city = Defaults[.prayerLocation]
        needsManualCity = isAutomatic || city == nil
        publish(city)
    }

    private func receive(_ fix: CLLocation) {
        isRequestingFix = false
        guard isAutomatic, Defaults[.useAutomaticLocation] else { return }
        guard lookup.isNeeded(for: Self.location(for: fix.coordinate, placemark: nil)) else {
            timeoutTask?.cancel()
            attemptFix(after: retry.delayAfterSuccess())
            return
        }
        geocodeTask?.cancel()
        geocoder.cancelGeocode()
        geocodeTask = Task { [weak self] in
            guard let self else { return }
            let language = Locale(identifier: CityCatalog.language)
            let placemark = try? await self.geocoder
                .reverseGeocodeLocation(fix, preferredLocale: language)
                .first
            guard !Task.isCancelled, Defaults[.useAutomaticLocation] else { return }
            self.needsManualCity = false
            let location = self.lookup.resolve(
                Self.location(for: fix.coordinate, placemark: placemark),
                nameFound: placemark != nil,
                stored: Defaults[.lastAutomaticLocation]
            )
            Defaults[.lastAutomaticLocation] = location
            self.publish(location)
            self.timeoutTask?.cancel()
            self.attemptFix(
                after: placemark == nil ? self.retry.delayAfterFailure() : self.retry.delayAfterSuccess()
            )
        }
    }

    private func publish(_ newLocation: PrayerLocation?) {
        guard newLocation != location else { return }
        location = newLocation
        revision += 1
    }

    private static func location(
        for coordinate: CLLocationCoordinate2D,
        placemark: CLPlacemark?
    ) -> PrayerLocation {
        let timeZoneID = [placemark?.timeZone?.identifier, TimeZone.current.identifier]
            .compactMap { $0 }
            .first { TimeZone(identifier: $0) != nil } ?? TimeZone.gmt.identifier
        var location = PrayerLocation(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            timeZoneID: timeZoneID,
            countryCode: placemark?.isoCountryCode,
            displayName: ""
        )
        let cities = CityCatalog.cities.map(\.location)
        if location.countryCode == nil {
            location.countryCode = location.nearest(in: cities, withinKilometers: 500)?.countryCode
        }
        location.displayName = placemark?.locality
            ?? placemark?.subAdministrativeArea
            ?? placemark?.administrativeArea
            ?? location.nearest(in: cities, withinKilometers: 100)?.displayName
            ?? String(format: "%.2f, %.2f", coordinate.latitude, coordinate.longitude)
        return location
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard status != self.authorization else { return }
            self.requestFix()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let fix = locations.last else { return }
        Task { @MainActor in
            self.receive(fix)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let isDenied = (error as? CLError)?.code == .denied
        Task { @MainActor in
            guard self.isRequestingFix else { return }
            if isDenied {
                self.authorization = .denied
                self.cancelRequest()
                self.forgetAutomaticLocation()
                self.useManualCity()
            } else {
                self.fixFailed()
            }
        }
    }
}

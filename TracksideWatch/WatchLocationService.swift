import CoreLocation
import Observation
import TracksideCore

/// When In Use location only. One-shot fixes (no continuous updates), like the phone's LocationService.
@MainActor
@Observable
final class WatchLocationService: NSObject, CLLocationManagerDelegate {
    private(set) var status: CLAuthorizationStatus
    /// This session's fix. Cleared by the first refresh after the app comes back to the foreground,
    /// so an old fix never counts as live. Swiping pages or opening a place keeps it.
    private(set) var live: CodableLocation?
    /// Set when the app leaves the foreground (and at launch); the next refresh drops `live`.
    private var clearOnNextRefresh = true

    private let manager = CLLocationManager()
    private let store: SharedStore
    private var timeout: Task<Void, Never>?
    private static let timeoutSeconds = 10

    init(store: SharedStore) {
        self.store = store
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var isDenied: Bool { status == .denied || status == .restricted }

    /// Core Location's cached fix, if it has one.
    var cached: CodableLocation? { manager.location.map(Self.codable) }

    func requestPermission() { manager.requestWhenInUseAuthorization() }

    /// The app went inactive or to the background: the fix it had is no longer live.
    func appLeftForeground() { clearOnNextRefresh = true }

    func refresh() {
        if clearOnNextRefresh {
            live = nil
            clearOnNextRefresh = false
        }
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        request(retriesLeft: 1)
    }

    /// Asks for one fix; with none after 10 s, asks once more.
    private func request(retriesLeft: Int) {
        timeout?.cancel()
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.timeoutSeconds))
            guard !Task.isCancelled, let self, retriesLeft > 0 else { return }
            self.request(retriesLeft: retriesLeft - 1)
        }
        manager.requestLocation()
    }

    private nonisolated static func codable(_ l: CLLocation) -> CodableLocation {
        CodableLocation(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude, at: l.timestamp)
    }

    private func received(_ fix: CodableLocation) {
        timeout?.cancel()
        live = fix
        // The fallback for the next launch (used only while under 5 min old).
        store.updateLastKnownLocationIfNewer(fix)
    }

    // MARK: CLLocationManagerDelegate (hops to the main actor)

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.status = status }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let fix = Self.codable(last)
        Task { @MainActor in self.received(fix) }
    }

    // A failed request is retried by the timeout.
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

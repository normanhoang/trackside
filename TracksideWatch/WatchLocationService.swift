import CoreLocation
import Observation
import WidgetKit
import TracksideCore

/// When In Use location only. One-shot fixes (no continuous updates), like the phone's LocationService.
@MainActor
@Observable
final class WatchLocationService: NSObject, CLLocationManagerDelegate {
    private(set) var status: CLAuthorizationStatus
    /// This activation's fix (W15). Cleared the moment the app leaves the foreground, so an old fix
    /// never counts as live. Swiping pages or opening a place keeps it.
    private(set) var live: CodableLocation?
    /// True only while the app is active; set by the app's scenePhase handler.
    private var isActive = false
    /// W16: the first live fix of each activation reloads the watch face.
    private var reloadedFaceThisActivation = false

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

    /// The app became active: ask for a fix now (a child view's refresh task can run before this).
    func appBecameActive() {
        isActive = true
        reloadedFaceThisActivation = false
        refresh()
    }

    /// The app went inactive or to the background: the fix it had is no longer live (W15).
    func appLeftForeground() {
        isActive = false
        live = nil
        timeout?.cancel()
    }

    /// Does nothing unless the app is active and allowed When In Use location.
    func refresh() {
        guard isActive, status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        request(retriesLeft: 1)
    }

    /// Asks for one fix; with none after 10 s, asks once more.
    private func request(retriesLeft: Int) {
        timeout?.cancel()
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.timeoutSeconds))
            guard !Task.isCancelled, let self, self.isActive, retriesLeft > 0 else { return }
            self.request(retriesLeft: retriesLeft - 1)
        }
        manager.requestLocation()
    }

    private nonisolated static func codable(_ l: CLLocation) -> CodableLocation {
        CodableLocation(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude, at: l.timestamp)
    }

    private func received(_ fix: CodableLocation) {
        timeout?.cancel()
        // The fallback for the next launch (used only while under 5 min old), even if it lands late.
        store.updateLastKnownLocationIfNewer(fix)
        // A fix that lands after the app left the foreground is never live (W15).
        guard isActive else { return }
        live = fix
        if !reloadedFaceThisActivation {
            reloadedFaceThisActivation = true
            WidgetCenter.shared.reloadAllTimelines()
        }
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

import CoreLocation
import Observation
import TracksideCore

/// When In Use location only. One-shot fixes (no continuous updates), like the phone's LocationService.
@Observable
final class WatchLocationService: NSObject, CLLocationManagerDelegate {
    private(set) var status: CLAuthorizationStatus
    /// This session's fix. Cleared each time the app becomes active, so an old fix never counts as live.
    private(set) var live: CodableLocation?

    private let manager = CLLocationManager()
    private let store: SharedStore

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

    func refresh(clearingLive: Bool = false) {
        if clearingLive { live = nil }
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        manager.requestLocation()
    }

    private static func codable(_ l: CLLocation) -> CodableLocation {
        CodableLocation(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude, at: l.timestamp)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let fix = Self.codable(last)
        live = fix
        // The fallback for the next launch (used only while under 5 min old).
        store.updateLastKnownLocationIfNewer(fix)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

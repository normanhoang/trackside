import CoreLocation
import Observation
import TracksideCore

/// When In Use location only. One-shot fixes (no continuous updates) to save battery.
@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    private(set) var status: CLAuthorizationStatus
    private(set) var location: CLLocation?
    /// The last fix request failed, or no fix arrived within 10 s.
    private(set) var failed = false

    private let manager = CLLocationManager()
    private let store: SharedStore
    private var timeout: Task<Void, Never>?

    init(store: SharedStore) {
        self.store = store
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var isDenied: Bool { status == .denied || status == .restricted }

    func requestPermission() { manager.requestWhenInUseAuthorization() }

    func refresh() {
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        failed = false
        timeout?.cancel()
        timeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            self?.failed = true
        }
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        timeout?.cancel()
        failed = false
        location = last
        // Auto widgets fall back to this when they can't get a fix of their own.
        store.lastKnownLocation = CodableLocation(latitude: last.coordinate.latitude,
                                                  longitude: last.coordinate.longitude,
                                                  at: last.timestamp)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        timeout?.cancel()
        failed = true
    }
}

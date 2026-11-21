import CoreLocation
import Observation
import TransitCore

/// When In Use location only. One-shot fixes (no continuous updates) to save battery.
@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    private(set) var status: CLAuthorizationStatus
    private(set) var location: CLLocation?

    private let manager = CLLocationManager()
    private let store = SharedStore.appGroup()

    override init() {
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var isDenied: Bool { status == .denied || status == .restricted }

    func requestPermission() { manager.requestWhenInUseAuthorization() }

    func refresh() {
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        location = last
        // Auto widgets fall back to this when they can't get a fix of their own.
        store?.lastKnownLocation = CodableLocation(latitude: last.coordinate.latitude,
                                                   longitude: last.coordinate.longitude,
                                                   at: last.timestamp)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

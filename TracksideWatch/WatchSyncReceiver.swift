import Foundation
import Observation
import WatchConnectivity
import TracksideCore

/// Watch side of the phone→watch sync: decodes the application context the iPhone sends and
/// applies it to the watch's own store. The store keeps the last copy, so it works with the phone off.
@Observable
final class WatchSyncReceiver: NSObject, WCSessionDelegate {
    @ObservationIgnored let store: SharedStore
    /// Mirrors `store.savedPlaces.count` for the placeholder screen.
    private(set) var placeCount: Int

    init(store: SharedStore) {
        self.store = store
        self.placeCount = store.savedPlaces.count
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private func apply(_ context: [String: Any]) {
        // W3: a payload that doesn't decode is dropped and the last good copy stays.
        guard let data = context[WatchSyncPayload.contextKey] as? Data,
              let payload = WatchSyncPayload.decoded(from: data),
              store.applySync(payload) else { return }
        let count = payload.places.count
        DispatchQueue.main.async { self.placeCount = count }
    }

    // MARK: WCSessionDelegate (called on a background queue)

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                 error: Error?) {
        // A context that arrived while the app wasn't running.
        if activationState == .activated { apply(session.receivedApplicationContext) }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        apply(applicationContext)
    }
}

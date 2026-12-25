import Foundation
import Observation
import WatchConnectivity
import WidgetKit
import TracksideCore

/// Watch side of the phone→watch sync: decodes the application context the iPhone sends and
/// applies it to the watch's own store. The store keeps the last copy, so it works with the phone off.
@Observable
final class WatchSyncReceiver: NSObject, WCSessionDelegate {
    @ObservationIgnored let store: SharedStore
    /// Bumped each time a payload is applied, so open boards reload with the new places and settings.
    private(set) var applied = 0

    init(store: SharedStore) {
        self.store = store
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
        // W16: new places or settings change what the watch face shows.
        WidgetCenter.shared.reloadAllTimelines()
        DispatchQueue.main.async { self.applied += 1 }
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

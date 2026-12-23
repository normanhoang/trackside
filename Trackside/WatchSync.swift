import Foundation
import WatchConnectivity
import TracksideCore

/// iPhone side of the phone→watch sync: sends the saved places and settings as the
/// WatchConnectivity application context (latest value wins). Call from the main thread.
final class WatchSync: NSObject, WCSessionDelegate {
    static let shared = WatchSync()

    /// The store last passed to `send`, so the payload can go out again once the session
    /// activates or the watch app gets installed.
    private var store: SharedStore?

    private override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Sends `store`'s places and settings stamped `sentAt = now`, only when the session is
    /// activated and paired with the watch app installed.
    func send(store: SharedStore) {
        self.store = store
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let payload = WatchSyncPayload(places: store.savedPlaces, settings: store.settings, sentAt: Date())
        guard let data = try? payload.encoded() else { return }
        try? session.updateApplicationContext([WatchSyncPayload.contextKey: data])
    }

    private func resend() {
        DispatchQueue.main.async {
            if let store = self.store { self.send(store: store) }
        }
    }

    // MARK: WCSessionDelegate (called on a background queue)

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                 error: Error?) {
        resend()
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        // The user switched watches: activate again for the new one.
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        // Covers the watch app being installed after the phone app launched.
        resend()
    }
}

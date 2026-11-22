import Foundation
import Testing
@testable import TracksideCore

private let start = Date(timeIntervalSince1970: 1_795_095_720)

private func tempDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("WidgetLogTests-\(UUID().uuidString)")
}

private func entry(_ i: Int) -> WidgetLogEntry {
    WidgetLogEntry(at: start.addingTimeInterval(TimeInterval(i) * 60), family: "medium", station: "110 St",
                   path: .fetched, snapshotAge: 4, fetchSeconds: 1.2)
}

@Suite struct WidgetLogTests {
    @Test func roundTripsOldestFirst() {
        let dir = tempDirectory()
        let store = SharedStore(directory: dir)
        #expect(store.widgetLog.isEmpty)

        let noStation = WidgetLogEntry(at: start.addingTimeInterval(60), family: "circular", station: nil,
                                       path: .noStation, snapshotAge: nil, fetchSeconds: nil)
        store.appendWidgetLog(entry(0))
        store.appendWidgetLog(noStation)

        #expect(SharedStore(directory: dir).widgetLog == [entry(0), noStation])
    }

    @Test func keepsTheLast50Entries() {
        let store = SharedStore(directory: tempDirectory())
        for i in 0..<53 { store.appendWidgetLog(entry(i)) }
        #expect(store.widgetLog == (3..<53).map(entry))
    }

    @Test func corruptFileReadsAsEmptyAndRecoversOnAppend() throws {
        let dir = tempDirectory()
        let store = SharedStore(directory: dir)
        try Data("not json{".utf8).write(to: dir.appendingPathComponent("widget-log.json"))
        #expect(store.widgetLog == [])

        store.appendWidgetLog(entry(0))
        #expect(store.widgetLog == [entry(0)])
    }
}

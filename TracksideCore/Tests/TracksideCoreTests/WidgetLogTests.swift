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

// MARK: - Location note (why Auto did or didn't pick a saved place)

@Test func locationNoteRoundTrips() {
    let dir = tempDirectory()
    let note = WidgetLogEntry.LocationNote(age: 720, accuracy: 35, fromWidget: true, place: "Work NJ", placeMeters: 410)
    let e = WidgetLogEntry(at: start, family: "medium", station: "Newport", path: .fetched,
                           snapshotAge: 1, fetchSeconds: 0.8, location: note)
    SharedStore(directory: dir).appendWidgetLog(e)
    #expect(SharedStore(directory: dir).widgetLog == [e])
}

@Test func oldLogWithoutLocationStillReads() throws {
    let dir = tempDirectory()
    let store = SharedStore(directory: dir)
    store.appendWidgetLog(entry(0))   // creates the directory
    let old = #"[{"at":0,"family":"medium","station":"110 St","path":"fetched","snapshotAge":4,"fetchSeconds":1.2}]"#
    try Data(old.utf8).write(to: dir.appendingPathComponent("widget-log.json"))
    #expect(store.widgetLog.count == 1)
    #expect(store.widgetLog.first?.location == nil)
}

@Test func locationNotePicksNearestPlace() {
    let near = SavedPlace(name: "Work NJ", latitude: 40.7270, longitude: -74.0340, stationID: "path-newport")
    let far = SavedPlace(name: "Home", latitude: 40.7990, longitude: -73.9516, stationID: "complex-441")
    let fix = CodableLocation(latitude: 40.7270 + 0.0018, longitude: -74.0340, at: start)   // ~200 m north
    let note = WidgetLogEntry.LocationNote(fix: fix, accuracy: 20, fromWidget: false, places: [far, near],
                                           now: start.addingTimeInterval(90))
    #expect(note.age == 90)
    #expect(note.accuracy == 20)
    #expect(note.fromWidget == false)
    #expect(note.place == "Work NJ")
    #expect(abs((note.placeMeters ?? 0) - 200) < 5)
}

@Test func locationNoteWithNoPlaces() {
    let fix = CodableLocation(latitude: 40.7, longitude: -74.0, at: start)
    let note = WidgetLogEntry.LocationNote(fix: fix, accuracy: nil, fromWidget: true, places: [], now: start)
    #expect(note.place == nil)
    #expect(note.placeMeters == nil)
}

// Widget Activity text, shared by the phone and the watch.

@Test func linesWithoutLocation() {
    let e = WidgetLogEntry(at: start, family: "rectangular", station: "110 St", path: .fetched,
                           snapshotAge: 4, fetchSeconds: 1.2)
    #expect(e.lines.first == [USFormat.clock(start), "rectangular", "110 St",
                              "fetched (\(USFormat.seconds(1.2)))"].joined(separator: " · "))
    #expect(e.lines.second == nil)
}

@Test func linesNoStationStaleFix() {
    let note = WidgetLogEntry.LocationNote(age: 47 * 60, accuracy: nil, fromWidget: false,
                                           place: "Home", placeMeters: 10140)
    let e = WidgetLogEntry(at: start, family: "circular", station: nil, path: .noStation,
                           snapshotAge: nil, fetchSeconds: nil, location: note)
    #expect(e.lines.first == [USFormat.clock(start), "circular", "noStation"].joined(separator: " · "))
    #expect(e.lines.second == "saved fix 47 min old · Home " + USFormat.distance(meters: 10140))
}

@Test func linesWidgetFixWithAccuracy() {
    let note = WidgetLogEntry.LocationNote(age: 90, accuracy: 30, fromWidget: true, place: nil, placeMeters: nil)
    let e = WidgetLogEntry(at: start, family: "rectangular", station: "116 St", path: .reused,
                           snapshotAge: 10, fetchSeconds: nil, location: note)
    #expect(e.lines.second == "fix 1 min old ±" + USFormat.distance(meters: 30))
}

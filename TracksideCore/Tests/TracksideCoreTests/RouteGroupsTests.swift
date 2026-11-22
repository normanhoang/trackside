import Testing
@testable import TracksideCore

private let colors = ["1": "red", "2": "red", "3": "red", "7": "purple", "A": "blue", "C": "blue",
                      "E": "blue", "B": "orange", "D": "orange", "J": "brown", "Z": "brown", "M": "orange"]

private func groups(_ routes: [String]) -> [[String]] {
    RouteGroups.byColor(routes) { colors[$0] ?? "gray" }
}

@Suite struct RouteGroupsTests {
    @Test func neighborsOfOneColorShareAGroup() {
        #expect(groups(["1", "2", "3", "7", "A", "C", "E"]) == [["1", "2", "3"], ["7"], ["A", "C", "E"]])
    }

    /// Catalog routes are sorted by name, so colors interleave at 10 stations.
    @Test func interleavedColorsAreGatheredInFirstSeenOrder() {
        #expect(groups(["1", "A", "B", "C", "D"]) == [["1"], ["A", "C"], ["B", "D"]])
        #expect(groups(["J", "M", "Z"]) == [["J", "Z"], ["M"]])
    }

    @Test func noRoutesNoGroups() {
        #expect(groups([]).isEmpty)
    }
}

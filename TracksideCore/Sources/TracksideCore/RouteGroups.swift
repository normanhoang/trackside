public enum RouteGroups {
    /// Routes gathered by color, e.g. 1 A B C D → [1] [A C] [B D]: groups in first-seen order,
    /// each keeping its routes' order.
    public static func byColor(_ routes: [String], color: (String) -> String) -> [[String]] {
        var order: [String] = []
        var groups: [String: [String]] = [:]
        for route in routes {
            let key = color(route)
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(route)
        }
        return order.compactMap { groups[$0] }
    }
}

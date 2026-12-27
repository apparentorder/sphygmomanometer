import Foundation

public enum CloudWatchDashboardParser {
    public static let idPrefix = "cloudwatch:"

    public static func dashboardID(name: String) -> String {
        idPrefix + name
    }

    public static func dashboardName(from id: String) -> String? {
        guard id.hasPrefix(idPrefix) else { return nil }
        let name = String(id.dropFirst(idPrefix.count))
        return name.isEmpty ? nil : name
    }

    public static func definition(name: String, body: String) throws -> DashboardDefinition {
        guard let data = body.data(using: .utf8),
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw CloudWatchClientError.decoding("dashboard \(name) body is not JSON")
        }
        let widgets = root["widgets"] as? [[String: Any]] ?? []
        let ordered = widgets.enumerated().sorted { lhs, rhs in
            let leftY = intValue(lhs.element["y"]) ?? 0
            let rightY = intValue(rhs.element["y"]) ?? 0
            if leftY != rightY { return leftY < rightY }
            let leftX = intValue(lhs.element["x"]) ?? 0
            let rightX = intValue(rhs.element["x"]) ?? 0
            if leftX != rightX { return leftX < rightX }
            return lhs.offset < rhs.offset
        }
        let panels = ordered.enumerated().map { index, item in
            panel(from: item.element, index: index)
        }
        return DashboardDefinition(
            id: dashboardID(name: name),
            title: name,
            summary: "CloudWatch dashboard",
            panels: panels
        )
    }

    private static func panel(from widget: [String: Any], index: Int) -> DashboardPanel {
        let type = (widget["type"] as? String) ?? "metric"
        let properties = widget["properties"] as? [String: Any] ?? [:]
        let title = (properties["title"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        switch type {
        case "metric":
            return metricPanel(properties: properties, title: title, index: index)
        case "text":
            let markdown = properties["markdown"] as? String ?? ""
            return DashboardPanel(
                id: "cw-\(index)",
                title: title ?? "Text",
                namespace: "",
                metricName: "",
                statistic: .average,
                statisticTitle: "",
                bodyText: markdown
            )
        default:
            return DashboardPanel(
                id: "cw-\(index)",
                title: title ?? type,
                namespace: "",
                metricName: "",
                statistic: .average,
                unsupportedNote: "\(type) widgets are not plotted yet."
            )
        }
    }

    private static func metricPanel(properties: [String: Any], title: String?, index: Int) -> DashboardPanel {
        let defaultStat = (properties["stat"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Average"
        let widgetRegion = nonempty(properties["region"] as? String)
        let widgetAxis = axis(from: properties["yAxis"]) ?? .left
        let rawMetrics = properties["metrics"] as? [Any] ?? []
        var queries: [DashboardPanelQuery] = []
        var previous: [String] = []
        var sawExpression = false
        for item in rawMetrics {
            if isExpression(item) {
                sawExpression = true
                continue
            }
            guard var parts = item as? [Any] else { continue }
            var options: [String: Any]?
            if let last = parts.last as? [String: Any] {
                options = last
                parts.removeLast()
            }
            var tokens = parts.compactMap { $0 as? String }
            guard tokens.count == parts.count, tokens.count >= 2 else { continue }
            for tokenIndex in tokens.indices where tokens[tokenIndex] == "." {
                if tokenIndex < previous.count {
                    tokens[tokenIndex] = previous[tokenIndex]
                }
            }
            previous = tokens
            if isHidden(options?["visible"]) { continue }
            let dimensions = dimensionPairs(Array(tokens.dropFirst(2)))
            let metric = MetricDescriptor(namespace: tokens[0], name: tokens[1], dimensions: dimensions)
            let stat = (options?["stat"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? defaultStat
            let label = options?["label"] as? String
            let region = nonempty(options?["region"] as? String) ?? widgetRegion
            let axis = axis(from: options?["yAxis"]) ?? widgetAxis
            queries.append(DashboardPanelQuery(metric: metric, statistic: stat, label: label, region: region, axis: axis))
        }
        let note: String?
        if queries.isEmpty && sawExpression {
            note = "This panel uses a metric expression this version does not plot yet."
        } else if sawExpression {
            note = "Metric expressions on this panel are not plotted yet."
        } else if queries.isEmpty {
            note = "This panel has no metrics this version can plot."
        } else {
            note = nil
        }
        let first = queries.first
        return DashboardPanel(
            id: "cw-\(index)",
            title: title ?? first?.metric.name ?? "Metric",
            namespace: first?.metric.namespace ?? "",
            metricName: first?.metric.name ?? "",
            statistic: Statistic.matching(cloudWatchName: first?.statistic ?? defaultStat) ?? .average,
            statisticTitle: sharedStatisticTitle(queries, fallback: defaultStat),
            queries: queries,
            unsupportedNote: note,
            region: widgetRegion
        )
    }

    private static func nonempty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private static func axis(from value: Any?) -> YAxisSide? {
        guard let raw = value as? String else { return nil }
        return YAxisSide(rawValue: raw.lowercased())
    }

    private static func dimensionPairs(_ tokens: [String]) -> [MetricDimension] {
        var dimensions: [MetricDimension] = []
        var index = 0
        while index + 1 < tokens.count {
            dimensions.append(MetricDimension(name: tokens[index], value: tokens[index + 1]))
            index += 2
        }
        return dimensions
    }

    private static func sharedStatisticTitle(_ queries: [DashboardPanelQuery], fallback: String) -> String {
        let stats = Set(queries.map(\.statistic))
        if stats.count == 1, let only = stats.first { return only }
        if queries.isEmpty { return fallback }
        return "Mixed"
    }

    private static func isExpression(_ item: Any) -> Bool {
        if let object = item as? [String: Any], object["expression"] != nil { return true }
        if let parts = item as? [Any], let object = parts.first as? [String: Any], object["expression"] != nil {
            return true
        }
        return false
    }

    private static func isHidden(_ value: Any?) -> Bool {
        if let flag = value as? Bool { return !flag }
        if let flag = value as? NSNumber { return !flag.boolValue }
        return false
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let number = value as? Int { return number }
        if let number = value as? NSNumber { return number.intValue }
        return nil
    }
}

extension Statistic {
    public static func matching(cloudWatchName: String) -> Statistic? {
        switch cloudWatchName.lowercased() {
        case "average": .average
        case "minimum": .minimum
        case "maximum": .maximum
        case "sum": .sum
        case "p99": .p99
        default: nil
        }
    }
}

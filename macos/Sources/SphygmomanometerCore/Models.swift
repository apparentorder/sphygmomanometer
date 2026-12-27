import Foundation

public struct AwsProfile: Hashable, Identifiable, Codable, Sendable {
    public var name: String
    public var region: String?
    public var isSSO: Bool
    public var credentialProcess: String?

    public var id: String { name }

    public init(name: String, region: String? = nil, isSSO: Bool = false, credentialProcess: String? = nil) {
        self.name = name
        self.region = region
        self.isSSO = isSSO
        self.credentialProcess = credentialProcess
    }
}

public enum AwsPartition: String, Codable, Sendable, CaseIterable, Hashable {
    case commercial
    case eusc
    case china
    case usGov = "us-gov"
}

public struct AwsRegion: Hashable, Identifiable, Codable, Sendable {
    public var id: String
    public var partition: AwsPartition
    public var displayName: String

    public init(id: String, partition: AwsPartition, displayName: String) {
        self.id = id
        self.partition = partition
        self.displayName = displayName
    }
}

public struct MetricDimension: Hashable, Codable, Sendable {
    public var name: String
    public var value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

public struct MetricDescriptor: Hashable, Identifiable, Codable, Sendable {
    public var namespace: String
    public var name: String
    public var dimensions: [MetricDimension]

    public var id: String {
        let dims = dimensions
            .sorted { $0.name < $1.name }
            .map { "\($0.name)=\($0.value)" }
            .joined(separator: ",")
        return "\(namespace)|\(name)|\(dims)"
    }

    public var dimensionSummary: String {
        dimensions
            .sorted { $0.name < $1.name }
            .map { "\($0.name)=\($0.value)" }
            .joined(separator: ", ")
    }

    public var dimensionLabel: String {
        dimensionSummary.isEmpty ? "no dimensions" : dimensionSummary
    }

    public init(namespace: String, name: String, dimensions: [MetricDimension] = []) {
        self.namespace = namespace
        self.name = name
        self.dimensions = dimensions
    }
}

public enum MetricTableSort: Equatable, Sendable {
    case namespace
    case name
    case dimensions
}

public enum MetricTableColumns {
    public static func sorted(
        _ metrics: [MetricDescriptor],
        by sort: MetricTableSort,
        ascending: Bool
    ) -> [MetricDescriptor] {
        let keyed = metrics.map { metric in
            (metric: metric, key: sortKey(metric, sort: sort), id: metric.id)
        }
        return keyed.sorted { lhs, rhs in
            let order = lhs.key.localizedStandardCompare(rhs.key)
            if order == .orderedSame {
                return lhs.id < rhs.id
            }
            return ascending ? order == .orderedAscending : order == .orderedDescending
        }.map(\.metric)
    }

    private static func sortKey(_ metric: MetricDescriptor, sort: MetricTableSort) -> String {
        switch sort {
        case .namespace:
            metric.namespace
        case .name:
            metric.name
        case .dimensions:
            metric.dimensionLabel
        }
    }
}

public struct MetricCatalogGroup: Hashable, Sendable, Identifiable {
    public var namespace: String
    public var metricName: String
    public var metrics: [MetricDescriptor]

    public var id: String { "\(namespace)|\(metricName)" }

    public var hasDimensions: Bool {
        metrics.contains { !$0.dimensions.isEmpty }
    }

    public init(namespace: String, metricName: String, metrics: [MetricDescriptor]) {
        self.namespace = namespace
        self.metricName = metricName
        self.metrics = metrics
    }

    public func rowLabel(for metric: MetricDescriptor) -> String {
        let dims = metric.dimensions.sorted { $0.name < $1.name }
        if dims.isEmpty { return "no dimensions" }
        let keySets = Set(metrics.map { groupMetric in
            groupMetric.dimensions.map(\.name).sorted()
        })
        if keySets.count == 1 {
            return dims.map(\.value).joined(separator: ", ")
        }
        return dims.map { "\($0.name)=\($0.value)" }.joined(separator: ", ")
    }
}

public enum YAxisSide: String, Codable, Sendable, Hashable, CaseIterable {
    case left
    case right

    public var title: String {
        switch self {
        case .left: "Left"
        case .right: "Right"
        }
    }

    public var symbolName: String {
        switch self {
        case .left: "arrow.left.to.line"
        case .right: "arrow.right.to.line"
        }
    }
}

public struct MetricSelection: Hashable, Identifiable, Sendable {
    public var metric: MetricDescriptor
    public var statistic: Statistic
    public var axis: YAxisSide

    public var id: String { metric.id }

    public init(metric: MetricDescriptor, statistic: Statistic = .average, axis: YAxisSide = .left) {
        self.metric = metric
        self.statistic = statistic
        self.axis = axis
    }
}

public enum MetricTableRows {
    /// Selected metrics stay at the top, in selection order. The rest are the search matches that are not already selected.
    public static func pinned(
        selected: [MetricDescriptor],
        matches: [MetricDescriptor]
    ) -> (pinned: [MetricDescriptor], rest: [MetricDescriptor]) {
        let ids = Set(selected.map(\.id))
        return (selected, matches.filter { !ids.contains($0.id) })
    }
}

/// Independent left and right scales. A right-hand value is mapped onto the left scale only when both sides are in use.
public struct ChartAxisScale: Equatable, Sendable {
    public var left: ClosedRange<Double>?
    public var right: ClosedRange<Double>?

    public var dual: Bool { left != nil && right != nil }
    public var rightOnly: Bool { left == nil && right != nil }

    public static func make(series: [MetricSeries]) -> ChartAxisScale {
        ChartAxisScale(
            left: domain(series.filter { $0.axis == .left }),
            right: domain(series.filter { $0.axis == .right })
        )
    }

    public func plot(_ value: Double, axis: YAxisSide) -> Double {
        guard dual, axis == .right, let left, let right else { return value }
        return Self.map(value, from: right, onto: left)
    }

    public func rightValue(plotted: Double) -> Double {
        guard dual, let left, let right else { return plotted }
        return Self.map(plotted, from: left, onto: right)
    }

    public func rightTicks(count: Int = 5) -> [Double] {
        guard let right, count > 1 else { return [] }
        let span = right.upperBound - right.lowerBound
        return (0..<count).map { index in
            right.lowerBound + span * Double(index) / Double(count - 1)
        }
    }

    private static func domain(_ series: [MetricSeries]) -> ClosedRange<Double>? {
        let values = series.flatMap { item in
            item.datapoints.map(\.value)
                + (item.bandMinimum ?? []).map(\.value)
                + (item.bandMaximum ?? []).map(\.value)
        }
        guard let low = values.min(), let high = values.max() else { return nil }
        if low == high {
            let pad = max(abs(low) * 0.1, 1)
            return (low - pad)...(high + pad)
        }
        let pad = (high - low) * 0.08
        return (low - pad)...(high + pad)
    }

    private static func map(_ value: Double, from: ClosedRange<Double>, onto: ClosedRange<Double>) -> Double {
        let span = from.upperBound - from.lowerBound
        let t = span == 0 ? 0.5 : (value - from.lowerBound) / span
        return onto.lowerBound + t * (onto.upperBound - onto.lowerBound)
    }
}

public enum Statistic: String, Codable, Sendable, CaseIterable, Hashable {
    case average
    case minimum
    case maximum
    case sum
    case rate
    case p99
    case envelope

    public var cloudWatchName: String {
        switch self {
        case .average: "Average"
        case .minimum: "Minimum"
        case .maximum: "Maximum"
        case .sum: "Sum"
        case .rate: "Sum"
        case .p99: "p99"
        case .envelope: "Average"
        }
    }

    public var title: String {
        switch self {
        case .rate: "Per second"
        case .envelope: "Envelope"
        default: cloudWatchName
        }
    }

    /// SF Symbol when one exists. Percentiles, average, rate, and envelope use a short mark.
    public var symbolName: String? {
        switch self {
        case .minimum: "arrow.down.to.line"
        case .maximum: "arrow.up.to.line"
        case .sum: "sum"
        case .average, .rate, .p99, .envelope: nil
        }
    }

    public var mark: String {
        switch self {
        case .average: "avg"
        case .rate: "/s"
        case .p99: "p99"
        case .envelope: "env"
        case .minimum, .maximum, .sum: ""
        }
    }
}

public enum Period: Hashable, Sendable, CaseIterable {
    case s60
    case s300
    case s900
    case s3600
    case s21600
    case s86400
    case auto

    public static var allCases: [Period] { [.s60, .s300, .s900, .s3600, .s21600, .s86400, .auto] }

    public var seconds: Int? {
        switch self {
        case .s60: 60
        case .s300: 300
        case .s900: 900
        case .s3600: 3600
        case .s21600: 21600
        case .s86400: 86400
        case .auto: nil
        }
    }

    public var title: String {
        switch self {
        case .s60: "1 min"
        case .s300: "5 min"
        case .s900: "15 min"
        case .s3600: "1 hour"
        case .s21600: "6h"
        case .s86400: "1d"
        case .auto: "Auto"
        }
    }

    public static func matching(seconds: Int) -> Period? {
        allCases.first { $0.seconds == seconds }
    }

    /// Token the Blood GetMetricData builder accepts: `auto` or a second count.
    public var ffiToken: String {
        if let seconds { return String(seconds) }
        return "auto"
    }
}

public enum TimeRange: Hashable, Sendable {
    case last1h
    case last3h
    case last6h
    case last12h
    case last1d
    case last3d
    case last1w
    case last4w
    case last3mo
    case last6mo
    case custom(start: Date, end: Date)

    public var presetTitle: String {
        switch self {
        case .last1h: "1h"
        case .last3h: "3h"
        case .last6h: "6h"
        case .last12h: "12h"
        case .last1d: "1d"
        case .last3d: "3d"
        case .last1w: "1w"
        case .last4w: "4w"
        case .last3mo: "3mo"
        case .last6mo: "6mo"
        case .custom: "Custom"
        }
    }

    /// Chip text. A custom window includes its ISO 8601 bounds so the selected range stays visible.
    public var chipTitle: String {
        switch self {
        case .custom(let start, let end):
            let lo = min(start, end)
            let hi = max(start, end)
            return "Custom \(lo.formatted(.iso8601)) – \(hi.formatted(.iso8601))"
        default:
            return presetTitle
        }
    }

    /// Relative window length. Months use 30-day units so the bounds stay stable in tests.
    public var duration: TimeInterval? {
        switch self {
        case .last1h: 60 * 60
        case .last3h: 3 * 60 * 60
        case .last6h: 6 * 60 * 60
        case .last12h: 12 * 60 * 60
        case .last1d: 24 * 60 * 60
        case .last3d: 3 * 24 * 60 * 60
        case .last1w: 7 * 24 * 60 * 60
        case .last4w: 28 * 24 * 60 * 60
        case .last3mo: 90 * 24 * 60 * 60
        case .last6mo: 180 * 24 * 60 * 60
        case .custom: nil
        }
    }

    public static var presets: [TimeRange] {
        [.last1h, .last3h, .last6h, .last12h, .last1d, .last3d, .last1w, .last4w, .last3mo, .last6mo]
    }
}

public struct MetricFilter: Hashable, Sendable {
    public var namespace: String?
    public var search: String?

    public init(namespace: String? = nil, search: String? = nil) {
        self.namespace = namespace
        self.search = search
    }
}

public struct MetricQuery: Hashable, Codable, Sendable, Identifiable {
    public var id: String
    public var namespace: String
    public var metricName: String
    public var dimensions: [MetricDimension]
    public var stat: String
    public var period: Int

    public init(
        id: String,
        namespace: String,
        metricName: String,
        dimensions: [MetricDimension],
        stat: String,
        period: Int
    ) {
        self.id = id
        self.namespace = namespace
        self.metricName = metricName
        self.dimensions = dimensions
        self.stat = stat
        self.period = period
    }
}

public struct MetricDataQueryRequest: Hashable, Codable, Sendable {
    public var startTime: Date
    public var endTime: Date
    public var queries: [MetricQuery]
    public var period: Period
    public var preset: String?

    public init(
        startTime: Date,
        endTime: Date,
        queries: [MetricQuery],
        period: Period = .auto,
        preset: String? = nil
    ) {
        self.startTime = startTime
        self.endTime = endTime
        self.queries = queries
        self.period = period
        self.preset = preset
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        startTime = try container.decode(Date.self, forKey: .startTime)
        endTime = try container.decode(Date.self, forKey: .endTime)
        queries = try container.decode([MetricQuery].self, forKey: .queries)
        period = .auto
        preset = try container.decodeIfPresent(String.self, forKey: .preset)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(startTime, forKey: .startTime)
        try container.encode(endTime, forKey: .endTime)
        try container.encode(queries, forKey: .queries)
        try container.encodeIfPresent(preset, forKey: .preset)
    }

    private enum CodingKeys: String, CodingKey {
        case startTime, endTime, queries, preset
    }
}

public struct Datapoint: Hashable, Codable, Sendable, Identifiable {
    public var timestamp: Date
    public var value: Double

    public var id: Date { timestamp }

    public init(timestamp: Date, value: Double) {
        self.timestamp = timestamp
        self.value = value
    }
}

public struct MetricSeries: Hashable, Codable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var datapoints: [Datapoint]
    public var unit: String?
    public var axis: YAxisSide
    public var statusCode: String?
    /// Envelope lower bound, aligned with `datapoints` by timestamp.
    public var bandMinimum: [Datapoint]?
    /// Envelope upper bound, aligned with `datapoints` by timestamp.
    public var bandMaximum: [Datapoint]?

    public init(
        id: String,
        label: String,
        datapoints: [Datapoint],
        unit: String? = nil,
        axis: YAxisSide = .left,
        statusCode: String? = nil,
        bandMinimum: [Datapoint]? = nil,
        bandMaximum: [Datapoint]? = nil
    ) {
        self.id = id
        self.label = label
        self.datapoints = datapoints
        self.unit = unit
        self.axis = axis
        self.statusCode = statusCode
        self.bandMinimum = bandMinimum
        self.bandMaximum = bandMaximum
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        label = try container.decode(String.self, forKey: .label)
        datapoints = try container.decode([Datapoint].self, forKey: .datapoints)
        unit = try container.decodeIfPresent(String.self, forKey: .unit)
        axis = try container.decodeIfPresent(YAxisSide.self, forKey: .axis) ?? .left
        statusCode = try container.decodeIfPresent(String.self, forKey: .statusCode)
        bandMinimum = try container.decodeIfPresent([Datapoint].self, forKey: .bandMinimum)
        bandMaximum = try container.decodeIfPresent([Datapoint].self, forKey: .bandMaximum)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(label, forKey: .label)
        try container.encode(datapoints, forKey: .datapoints)
        try container.encodeIfPresent(unit, forKey: .unit)
        try container.encode(axis, forKey: .axis)
        try container.encodeIfPresent(statusCode, forKey: .statusCode)
        try container.encodeIfPresent(bandMinimum, forKey: .bandMinimum)
        try container.encodeIfPresent(bandMaximum, forKey: .bandMaximum)
    }

    private enum CodingKeys: String, CodingKey {
        case id, label, datapoints, unit, axis, statusCode, bandMinimum, bandMaximum
    }
}

public struct MetricDataResponse: Hashable, Codable, Sendable {
    public var series: [MetricSeries]

    public init(series: [MetricSeries]) {
        self.series = series
    }
}

public enum CloudWatchClientError: Error, Equatable, Sendable, LocalizedError {
    case credentialsExpired(profile: String, message: String = "")
    case fixtureMissing(String)
    case decoding(String)
    case libraryMissing(String)
    case backend(String)

    public var errorDescription: String? {
        switch self {
        case .credentialsExpired(let profile, let message):
            if message.isEmpty {
                "No credentials are available for \(profile)."
            } else {
                message
            }
        case .fixtureMissing(let name):
            "Fixture \(name) is missing."
        case .decoding(let detail):
            "Could not decode Blood FFI JSON: \(detail)"
        case .libraryMissing(let detail):
            "Blood library is not available: \(detail)"
        case .backend(let detail):
            detail
        }
    }
}

enum FixtureJSON {
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = try? Date(raw, strategy: Date.ISO8601FormatStyle()) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO-8601 date \(raw)")
        }
        return decoder
    }()

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Date.ISO8601FormatStyle()))
        }
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
}

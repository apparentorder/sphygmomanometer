import Foundation

public struct AwsProfile: Hashable, Identifiable, Codable, Sendable {
    public var name: String
    public var region: String?
    public var isSSO: Bool

    public var id: String { name }

    public init(name: String, region: String? = nil, isSSO: Bool = false) {
        self.name = name
        self.region = region
        self.isSSO = isSSO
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

    public func dimensionValue(named name: String) -> String {
        dimensions.first { $0.name == name }?.value ?? ""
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
    case dimension(String)
}

public enum MetricTableColumns {
    /// Dimension names when every row shares one namespace. `nil` means the table
    /// should show a single Dimensions column, because the rows span namespaces.
    public static func dimensionKeys(for metrics: [MetricDescriptor]) -> [String]? {
        guard let namespace = metrics.first?.namespace else { return nil }
        guard metrics.allSatisfy({ $0.namespace == namespace }) else { return nil }
        return Array(Set(metrics.flatMap { $0.dimensions.map(\.name) })).sorted()
    }

    public static func sorted(
        _ metrics: [MetricDescriptor],
        by sort: MetricTableSort,
        ascending: Bool
    ) -> [MetricDescriptor] {
        let keys = dimensionKeys(for: metrics)
        let keyed = metrics.map { metric in
            (metric: metric, key: sortKey(metric, sort: sort, dimensionKeys: keys), id: metric.id)
        }
        return keyed.sorted { lhs, rhs in
            let order = lhs.key.localizedStandardCompare(rhs.key)
            if order == .orderedSame {
                return lhs.id < rhs.id
            }
            return ascending ? order == .orderedAscending : order == .orderedDescending
        }.map(\.metric)
    }

    private static func sortKey(
        _ metric: MetricDescriptor,
        sort: MetricTableSort,
        dimensionKeys: [String]?
    ) -> String {
        switch sort {
        case .namespace:
            metric.namespace
        case .name:
            metric.name
        case .dimensions where dimensionKeys == nil:
            metric.dimensionSummary
        case .dimension(let key) where dimensionKeys?.contains(key) == true:
            metric.dimensionValue(named: key)
        case .dimensions, .dimension:
            metric.namespace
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

public enum Statistic: String, Codable, Sendable, CaseIterable, Hashable {
    case average
    case sum
    case p95
    case maximum

    public var cloudWatchName: String {
        switch self {
        case .average: "Average"
        case .sum: "Sum"
        case .p95: "p95"
        case .maximum: "Maximum"
        }
    }

    public var title: String {
        switch self {
        case .average: "Average"
        case .sum: "Sum"
        case .p95: "p95"
        case .maximum: "Maximum"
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

    public init(startTime: Date, endTime: Date, queries: [MetricQuery]) {
        self.startTime = startTime
        self.endTime = endTime
        self.queries = queries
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

    public init(id: String, label: String, datapoints: [Datapoint], unit: String? = nil) {
        self.id = id
        self.label = label
        self.datapoints = datapoints
        self.unit = unit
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
    case unimplemented(String)
    case fixtureMissing(String)
    case decoding(String)
    case libraryMissing(String)
    case backend(String)

    public var errorDescription: String? {
        switch self {
        case .credentialsExpired(let profile, let message):
            if message.isEmpty {
                "Credentials for \(profile) expired. Refresh SSO to continue."
            } else {
                message
            }
        case .unimplemented(let method):
            "Blood FFI is not linked yet (\(method))."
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

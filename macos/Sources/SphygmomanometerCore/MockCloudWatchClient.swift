import Foundation

public final class MockCloudWatchClient: CloudWatchClient, @unchecked Sendable {
    public var expiredSSOProfiles: Set<String>
    public let session: ClientSession
    private let catalog: MetricCatalog
    private let lock = NSLock()

    public init(session: ClientSession = ClientSession(), expireSSO: Bool = true) {
        self.session = session
        self.catalog = (try? MetricCatalog.load()) ?? MetricCatalog(profiles: [], metrics: [], series: [:], anchor: FixtureAnchor.date, dashboards: [])
        self.expiredSSOProfiles = expireSSO ? Set(catalog.profiles.filter(\.isSSO).map(\.name)) : []
    }

    public func listProfiles() async throws -> [AwsProfile] {
        catalog.profiles
    }

    public func listRegions() async -> [AwsRegion] {
        RegionCatalog.all
    }

    public func listMetrics(filter: MetricFilter) async throws -> [MetricDescriptor] {
        try checkCredentials()
        return catalog.metrics.filter { metric in
            if let namespace = filter.namespace, metric.namespace != namespace { return false }
            if let search = filter.search?.trimmingCharacters(in: .whitespacesAndNewlines), !search.isEmpty {
                return metric.matches(search)
            }
            return true
        }
    }

    public func listMetrics(filter: MetricFilter, region: String?) async throws -> [MetricDescriptor] {
        try await listMetrics(filter: filter)
    }

    public func getMetricData(query: MetricDataQueryRequest) async throws -> MetricDataResponse {
        try checkCredentials()
        let series = query.queries.compactMap { item -> MetricSeries? in
            let descriptor = MetricDescriptor(
                namespace: item.namespace,
                name: item.metricName,
                dimensions: item.dimensions
            )
            guard let template = catalog.series[descriptor.id] else { return nil }
            let points = resample(
                template.datapoints,
                start: query.startTime,
                end: query.endTime,
                period: item.period,
                statistic: item.stat
            )
            return MetricSeries(id: item.id, label: template.label, datapoints: points)
        }
        return MetricDataResponse(series: series)
    }

    public func getMetricData(query: MetricDataQueryRequest, region: String?) async throws -> MetricDataResponse {
        try await getMetricData(query: query)
    }

    public func listDashboards() async throws -> [CloudWatchDashboardEntry] {
        try checkCredentials()
        return catalog.dashboards.map { CloudWatchDashboardEntry(name: $0.name) }
    }

    public func getDashboard(name: String) async throws -> CloudWatchDashboardDocument {
        try checkCredentials()
        guard let dashboard = catalog.dashboards.first(where: { $0.name == name }) else {
            throw CloudWatchClientError.decoding("dashboard \(name) is missing")
        }
        return CloudWatchDashboardDocument(name: dashboard.name, body: dashboard.body)
    }

    public func refreshCredentials() async throws {
        clearExpiredProfiles()
    }

    public func expire(profile: String) {
        _ = withExpiredProfiles { $0.insert(profile) }
    }

    private func clearExpiredProfiles() {
        withExpiredProfiles { $0.removeAll() }
    }

    private func checkCredentials() throws {
        let expired = withExpiredProfiles { $0 }
        let profile = session.profileName
        if expired.contains(profile) {
            throw CloudWatchClientError.credentialsExpired(profile: profile)
        }
    }

    private func withExpiredProfiles<T>(_ body: (inout Set<String>) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&expiredSSOProfiles)
    }

    private func resample(
        _ points: [Datapoint],
        start: Date,
        end: Date,
        period: Int,
        statistic: String
    ) -> [Datapoint] {
        guard !points.isEmpty, period > 0, end > start else { return [] }
        let span = catalog.anchor.timeIntervalSince(points[0].timestamp)
        var output: [Datapoint] = []
        var cursor = start
        while cursor <= end {
            let offset = catalog.anchor.timeIntervalSince(cursor)
            let wrapped = span > 0 ? offset.truncatingRemainder(dividingBy: span) : 0
            let sampleTime = catalog.anchor.addingTimeInterval(-(wrapped < 0 ? wrapped + span : wrapped))
            let value = interpolate(points, at: sampleTime)
            output.append(Datapoint(timestamp: cursor, value: apply(statistic, value: value, period: period)))
            cursor = cursor.addingTimeInterval(TimeInterval(period))
        }
        return output
    }

    private func interpolate(_ points: [Datapoint], at time: Date) -> Double {
        if time <= points[0].timestamp { return points[0].value }
        if time >= points[points.count - 1].timestamp { return points[points.count - 1].value }
        var low = 0
        var high = points.count - 1
        while low + 1 < high {
            let mid = (low + high) / 2
            if points[mid].timestamp <= time { low = mid } else { high = mid }
        }
        let a = points[low]
        let b = points[high]
        let span = b.timestamp.timeIntervalSince(a.timestamp)
        if span == 0 { return a.value }
        let t = time.timeIntervalSince(a.timestamp) / span
        return a.value + (b.value - a.value) * t
    }

    private func apply(_ statistic: String, value: Double, period: Int) -> Double {
        switch statistic {
        case "Sum": value * Double(max(period, 60)) / 60.0
        case "Maximum": value * 1.08
        case "Minimum": value * 0.92
        case "p99": value * 1.06
        default: value
        }
    }
}

extension MetricDescriptor {
    func matches(_ search: String) -> Bool {
        matches(terms: Self.searchTerms(search))
    }

    func matches(terms: [String]) -> Bool {
        guard !terms.isEmpty else { return true }
        let haystack = searchHaystack
        return terms.allSatisfy { haystack.contains($0) }
    }

    /// Lowercased namespace, metric, and dimension text. Newlines keep a term from matching across fields.
    var searchHaystack: String {
        var parts = [namespace, name]
        parts.reserveCapacity(2 + dimensions.count * 2)
        for dimension in dimensions {
            parts.append(dimension.name)
            parts.append(dimension.value)
        }
        return parts.joined(separator: "\n").lowercased()
    }

    static func searchTerms(_ search: String) -> [String] {
        search.split { $0.isWhitespace }.map { $0.lowercased() }
    }
}

struct FixtureMetricSeries: Codable, Sendable {
    var id: String
    var label: String
    var namespace: String
    var name: String
    var dimensions: [MetricDimension]
    var datapoints: [Datapoint]
}

struct FixtureMetricDataFile: Codable, Sendable {
    var anchor: Date
    var period: Int
    var series: [FixtureMetricSeries]
}

struct FixtureDashboard: Decodable, Sendable {
    var name: String
    var body: FixtureDashboardBody

    var bodyJSON: String { body.json }
}

struct FixtureDashboardBody: Decodable, Sendable {
    var json: String

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            json = text
            return
        }
        let object = try container.decode(JSONValue.self)
        let data = try JSONEncoder().encode(object)
        json = String(decoding: data, as: UTF8.self)
    }
}

enum JSONValue: Codable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null; return }
        if let value = try? container.decode(Bool.self) { self = .bool(value); return }
        if let value = try? container.decode(Double.self) { self = .number(value); return }
        if let value = try? container.decode(String.self) { self = .string(value); return }
        if let value = try? container.decode([String: JSONValue].self) { self = .object(value); return }
        if let value = try? container.decode([JSONValue].self) { self = .array(value); return }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}

struct FixtureDashboardDocument: Sendable {
    var name: String
    var body: String
}

struct MetricCatalog: Sendable {
    var profiles: [AwsProfile]
    var metrics: [MetricDescriptor]
    var series: [String: FixtureMetricSeries]
    var anchor: Date
    var dashboards: [FixtureDashboardDocument]

    static func load() throws -> MetricCatalog {
        let profiles = try FixtureStore.decode([AwsProfile].self, named: "profiles.json")
        let metrics = try FixtureStore.decode([MetricDescriptor].self, named: "metrics.json")
        let data = try FixtureStore.decode(FixtureMetricDataFile.self, named: "metric-data.json")
        let dashboards = (try? FixtureStore.decode([FixtureDashboard].self, named: "dashboards.json")) ?? []
        let series = Dictionary(uniqueKeysWithValues: data.series.map { ($0.id, $0) })
        return MetricCatalog(
            profiles: profiles,
            metrics: metrics,
            series: series,
            anchor: data.anchor,
            dashboards: dashboards.map { FixtureDashboardDocument(name: $0.name, body: $0.bodyJSON) }
        )
    }
}

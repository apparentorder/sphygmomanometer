import Foundation

/// Live CloudWatch client over the Blood cdylib (`libsphygmo`).
public final class BloodCloudWatchClient: CloudWatchClient, @unchecked Sendable {
    public let session: ClientSession
    private let library: SphygmoLibrary
    private let queue = DispatchQueue(label: "app.sphygmomanometer.ffi")
    private let lock = NSLock()
    private var handle: UInt64 = 0
    private var openedProfile = ""
    private var openedRegion = ""
    private var extraHandle: UInt64 = 0
    private var extraProfile = ""
    private var extraRegion = ""

    public init(session: ClientSession = ClientSession(), libraryPath: String? = nil) throws {
        self.session = session
        if let libraryPath {
            self.library = try SphygmoLibrary(path: libraryPath)
        } else if let shared = SphygmoLibrary.shared {
            self.library = shared
        } else {
            self.library = try SphygmoLibrary()
        }
    }

    deinit {
        if handle != 0 {
            library.sessionClose(handle)
        }
        if extraHandle != 0 {
            library.sessionClose(extraHandle)
        }
    }

    public func listProfiles() async throws -> [AwsProfile] {
        try await ffi { try BloodFFIJSON.profiles(self.library.listProfiles()) }
    }

    public func listRegions() -> [AwsRegion] {
        (try? BloodFFIJSON.regions(library.listRegions())) ?? RegionCatalog.all
    }

    public func listMetrics(filter: MetricFilter) async throws -> [MetricDescriptor] {
        try await ffi {
            let sessionHandle = try self.openSession()
            var request: [String: String] = [:]
            if let namespace = filter.namespace, !namespace.isEmpty { request["namespace"] = namespace }
            if let search = filter.search, !search.isEmpty { request["query"] = search }
            let payload = try self.library.listMetrics(
                session: sessionHandle,
                request: try JSONEncoder().encode(request),
                profile: self.session.profileName
            )
            return try BloodFFIJSON.metrics(payload)
        }
    }

    public func getMetricData(query: MetricDataQueryRequest) async throws -> MetricDataResponse {
        try await getMetricData(query: query, region: nil)
    }

    public func listMetrics(filter: MetricFilter, region: String?) async throws -> [MetricDescriptor] {
        try await ffi {
            let sessionHandle = try self.openSession(region: region)
            var request: [String: String] = [:]
            if let namespace = filter.namespace, !namespace.isEmpty { request["namespace"] = namespace }
            if let search = filter.search, !search.isEmpty { request["query"] = search }
            let payload = try self.library.listMetrics(
                session: sessionHandle,
                request: try JSONEncoder().encode(request),
                profile: self.session.profileName
            )
            return try BloodFFIJSON.metrics(payload)
        }
    }

    public func getMetricData(query: MetricDataQueryRequest, region: String?) async throws -> MetricDataResponse {
        try await ffi {
            let sessionHandle = try self.openSession(region: region)
            let payload = try self.library.getMetricData(
                session: sessionHandle,
                request: try BloodFFIJSON.encodeMetricData(query),
                profile: self.session.profileName
            )
            return try BloodFFIJSON.metricData(payload)
        }
    }

    public func listDashboards() async throws -> [CloudWatchDashboardEntry] {
        try await ffi {
            let sessionHandle = try self.openSession()
            let payload = try self.library.listDashboards(session: sessionHandle, profile: self.session.profileName)
            return try BloodFFIJSON.dashboards(payload)
        }
    }

    public func getDashboard(name: String) async throws -> CloudWatchDashboardDocument {
        try await ffi {
            let sessionHandle = try self.openSession()
            let payload = try self.library.getDashboard(
                session: sessionHandle,
                request: try JSONEncoder().encode(["name": name]),
                profile: self.session.profileName
            )
            return try BloodFFIJSON.dashboard(payload)
        }
    }

    public func refreshCredentials() async throws {
        try await ffi {
            let sessionHandle = try self.openSession()
            try self.library.sessionRefresh(sessionHandle, profile: self.session.profileName)
            if self.extraHandle != 0 {
                try self.library.sessionRefresh(self.extraHandle, profile: self.session.profileName)
            }
        }
    }

    private func ffi<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    continuation.resume(returning: try body())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func openSession(region override: String? = nil) throws -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        let profile = session.profileName
        let region = override ?? session.regionId
        if region != session.regionId {
            if extraHandle != 0, profile == extraProfile, region == extraRegion {
                return extraHandle
            }
            if extraHandle != 0 {
                library.sessionClose(extraHandle)
                extraHandle = 0
            }
            extraHandle = try library.sessionOpen(profile: profile, region: region)
            extraProfile = profile
            extraRegion = region
            return extraHandle
        }
        if handle != 0, profile == openedProfile, region == openedRegion {
            return handle
        }
        if handle != 0 {
            library.sessionClose(handle)
            handle = 0
        }
        handle = try library.sessionOpen(profile: profile, region: region)
        openedProfile = profile
        openedRegion = region
        return handle
    }
}

enum BloodFFIJSON {
    static func profiles(_ data: Data) throws -> [AwsProfile] {
        let rows = try decode([FFIProfile].self, data)
        return rows.map { AwsProfile(name: $0.name, region: $0.region, isSSO: $0.sso) }
    }

    static func regions(_ data: Data) throws -> [AwsRegion] {
        let rows = try decode([FFIRegion].self, data)
        return rows.map { row in
            let known = RegionCatalog.region(id: row.id)
            return AwsRegion(
                id: row.id,
                partition: partition(row.partition),
                displayName: known?.displayName ?? row.label
            )
        }
    }

    static func metrics(_ data: Data) throws -> [MetricDescriptor] {
        let payload = try decode(FFIMetrics.self, data)
        return payload.metrics.map { metric in
            MetricDescriptor(
                namespace: metric.namespace,
                name: metric.metricName,
                dimensions: (metric.dimensions ?? []).map { MetricDimension(name: $0.name, value: $0.value) }
            )
        }
    }

    static func encodeMetricData(_ query: MetricDataQueryRequest) throws -> Data {
        let statistic = query.queries.first?.stat ?? Statistic.average.cloudWatchName
        let period = query.queries.first.map { String($0.period) } ?? "auto"
        let body = FFIMetricDataRequest(
            metrics: query.queries.map {
                FFISelectedMetric(
                    id: $0.id,
                    namespace: $0.namespace,
                    metricName: $0.metricName,
                    dimensions: $0.dimensions.map { FFIDimension(name: $0.name, value: $0.value) },
                    stat: $0.stat
                )
            },
            statistic: statistic,
            period: period,
            startTime: query.startTime.formatted(Date.ISO8601FormatStyle()),
            endTime: query.endTime.formatted(Date.ISO8601FormatStyle())
        )
        return try JSONEncoder().encode(body)
    }

    static func metricData(_ data: Data) throws -> MetricDataResponse {
        let payload = try decode(FFIMetricData.self, data)
        let series = payload.series.map { row in
            let points = zip(row.timestamps ?? [], row.values ?? []).compactMap { stamp, value -> Datapoint? in
                guard let date = Self.parseTimestamp(stamp) else { return nil }
                return Datapoint(timestamp: date, value: value)
            }
            .sorted { $0.timestamp < $1.timestamp }
            return MetricSeries(id: row.id, label: row.label, datapoints: points)
        }
        return MetricDataResponse(series: series)
    }

    static func dashboards(_ data: Data) throws -> [CloudWatchDashboardEntry] {
        let payload = try decode(FFIDashboards.self, data)
        return payload.dashboards.map { CloudWatchDashboardEntry(name: $0.name) }
    }

    static func dashboard(_ data: Data) throws -> CloudWatchDashboardDocument {
        let payload = try decode(FFIDashboard.self, data)
        return CloudWatchDashboardDocument(name: payload.name, body: payload.body)
    }

    private static func parseTimestamp(_ stamp: String) -> Date? {
        if let date = try? Date(stamp, strategy: Date.ISO8601FormatStyle()) { return date }
        return try? Date(stamp, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    private static func partition(_ raw: String) -> AwsPartition {
        switch raw {
        case "aws-eusc", "eusc": .eusc
        case "aws-cn", "china": .china
        case "aws-us-gov", "us-gov": .usGov
        default: .commercial
        }
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw CloudWatchClientError.decoding(String(describing: error))
        }
    }
}

private struct FFIProfile: Decodable {
    var name: String
    var region: String?
    var sso: Bool
}

private struct FFIRegion: Decodable {
    var id: String
    var partition: String
    var label: String
}

private struct FFIDimension: Codable {
    var name: String
    var value: String
}

private struct FFIMetric: Decodable {
    var namespace: String
    var metricName: String
    var dimensions: [FFIDimension]?
}

private struct FFIMetrics: Decodable {
    var metrics: [FFIMetric]
}

private struct FFISelectedMetric: Encodable {
    var id: String
    var namespace: String
    var metricName: String
    var dimensions: [FFIDimension]
    var stat: String
}

private struct FFIMetricDataRequest: Encodable {
    var metrics: [FFISelectedMetric]
    var statistic: String
    var period: String
    var startTime: String
    var endTime: String
}

private struct FFISeries: Decodable {
    var id: String
    var label: String
    var timestamps: [String]?
    var values: [Double]?
}

private struct FFIMetricData: Decodable {
    var series: [FFISeries]
}

private struct FFIDashboardName: Decodable {
    var name: String
}

private struct FFIDashboards: Decodable {
    var dashboards: [FFIDashboardName]
}

private struct FFIDashboard: Decodable {
    var name: String
    var body: String
}

import Darwin
import Foundation

/// Loads `libsphygmo` and calls the Blood C ABI. Slice arguments are `(ptr, len)`.
final class SphygmoLibrary: @unchecked Sendable {
    static let shared: SphygmoLibrary? = try? SphygmoLibrary()

    private let handle: UnsafeMutableRawPointer
    private let listProfilesFn: ListJSON
    private let listRegionsFn: ListJSON
    private let sessionOpenFn: SessionOpen
    private let sessionCloseFn: SessionClose
    private let sessionRefreshFn: SessionRefresh
    private let listMetricsFn: SessionJSON
    private let getMetricDataFn: SessionJSON
    private let listDashboardsFn: SessionList
    private let getDashboardFn: SessionJSON
    private let threadEnter: ThreadEnter
    private let lastTrapCode: TrapCode
    private let lastTrapMsg: TrapMsg

    init(path: String? = SphygmoLibrary.locate()) throws {
        guard let path else {
            throw CloudWatchClientError.libraryMissing("libsphygmo.dylib was not found next to the app.")
        }
        guard let handle = dlopen(path, RTLD_NOW) else {
            let detail = dlerror().map { String(cString: $0) } ?? path
            throw CloudWatchClientError.libraryMissing(detail)
        }
        self.handle = handle
        listProfilesFn = try Self.load(handle, "sph_list_profiles")
        listRegionsFn = try Self.load(handle, "sph_list_regions")
        sessionOpenFn = try Self.load(handle, "sph_session_open")
        sessionCloseFn = try Self.load(handle, "sph_session_close")
        sessionRefreshFn = try Self.load(handle, "sph_session_refresh")
        listMetricsFn = try Self.load(handle, "sph_list_metrics")
        getMetricDataFn = try Self.load(handle, "sph_get_metric_data")
        listDashboardsFn = try Self.load(handle, "sph_list_dashboards")
        getDashboardFn = try Self.load(handle, "sph_get_dashboard")
        threadEnter = try Self.load(handle, "blood_thread_enter")
        lastTrapCode = try Self.load(handle, "blood_last_trap_code")
        lastTrapMsg = try Self.load(handle, "blood_last_trap_msg")
        _ = threadEnter()
    }

    deinit {
        dlclose(handle)
    }

    func listProfiles() throws -> Data { try callJSON(listProfilesFn) }
    func listRegions() throws -> Data { try callJSON(listRegionsFn) }

    /// Same as `listRegions`, with a custom initial out-buffer capacity (for truncation tests).
    func listRegions(initialCapacity: Int) throws -> Data {
        try enter()
        return try readBuffer(initialCapacity: initialCapacity) { out, outLen, written, err, errLen in
            listRegionsFn(out, outLen, written, err, errLen)
        }
    }

    func sessionOpen(profile: String, region: String) throws -> UInt64 {
        try enter()
        var handle: UInt64 = 0
        var err = [UInt8](repeating: 0, count: 4096)
        let profileBytes = Array(profile.utf8)
        let regionBytes = Array(region.utf8)
        let code = profileBytes.withUnsafeBufferPointer { profileBuf in
            regionBytes.withUnsafeBufferPointer { regionBuf in
                err.withUnsafeMutableBufferPointer { errBuf in
                    sessionOpenFn(
                        profileBuf.baseAddress, profileBuf.count,
                        regionBuf.baseAddress, regionBuf.count,
                        &handle,
                        errBuf.baseAddress, errBuf.count
                    )
                }
            }
        }
        try check(code, err: err, profile: profile)
        return handle
    }

    func sessionClose(_ session: UInt64) {
        _ = threadEnter()
        sessionCloseFn(session)
    }

    func sessionRefresh(_ session: UInt64, profile: String) throws {
        try enter()
        var err = [UInt8](repeating: 0, count: 4096)
        let code = err.withUnsafeMutableBufferPointer { errBuf in
            sessionRefreshFn(session, errBuf.baseAddress, errBuf.count)
        }
        try check(code, err: err, profile: profile)
    }

    func listMetrics(session: UInt64, request: Data, profile: String) throws -> Data {
        try callSessionJSON(listMetricsFn, session: session, request: request, profile: profile)
    }

    func getMetricData(session: UInt64, request: Data, profile: String) throws -> Data {
        try callSessionJSON(getMetricDataFn, session: session, request: request, profile: profile)
    }

    func listDashboards(session: UInt64, profile: String) throws -> Data {
        try enter()
        return try readBuffer(profile: profile) { out, outLen, written, err, errLen in
            listDashboardsFn(session, out, outLen, written, err, errLen)
        }
    }

    func getDashboard(session: UInt64, request: Data, profile: String) throws -> Data {
        try callSessionJSON(getDashboardFn, session: session, request: request, profile: profile)
    }

    static func locate() -> String? {
        let fm = FileManager.default
        var candidates: [String] = []
        if let override = ProcessInfo.processInfo.environment["SPHYGMO_LIB"], !override.isEmpty {
            candidates.append(override)
        }
        let executable = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
        let macOSDir = executable.deletingLastPathComponent()
        candidates.append(macOSDir.appendingPathComponent("libsphygmo.dylib").path)
        candidates.append(macOSDir.appendingPathComponent("../Frameworks/libsphygmo.dylib").path)
        candidates.append(macOSDir.appendingPathComponent("../Resources/libsphygmo.dylib").path)
        if let resources = Bundle.main.resourceURL {
            candidates.append(resources.appendingPathComponent("libsphygmo.dylib").path)
        }
        let bundle = Bundle.main.bundleURL
        candidates.append(bundle.appendingPathComponent("Contents/MacOS/libsphygmo.dylib").path)
        candidates.append(bundle.appendingPathComponent("Contents/Frameworks/libsphygmo.dylib").path)
        return candidates
            .map { URL(fileURLWithPath: $0).standardizedFileURL.path }
            .first { fm.isReadableFile(atPath: $0) }
    }

    private func callJSON(_ fn: ListJSON) throws -> Data {
        try enter()
        return try readBuffer { out, outLen, written, err, errLen in
            fn(out, outLen, written, err, errLen)
        }
    }

    private func callSessionJSON(_ fn: SessionJSON, session: UInt64, request: Data, profile: String) throws -> Data {
        try enter()
        let bytes = Array(request)
        return try bytes.withUnsafeBufferPointer { req in
            try readBuffer(profile: profile) { out, outLen, written, err, errLen in
                fn(session, req.baseAddress, req.count, out, outLen, written, err, errLen)
            }
        }
    }

    /// Grows the out buffer when Blood reports `written > capacity` (truncation).
    func readBuffer(
        initialCapacity: Int = 256 * 1024,
        profile: String = "",
        _ body: (
            UnsafeMutablePointer<UInt8>?, Int,
            UnsafeMutablePointer<UInt64>?,
            UnsafeMutablePointer<UInt8>?, Int
        ) -> Int32
    ) throws -> Data {
        var capacity = max(1, initialCapacity)
        var attempts = 0
        while true {
            attempts += 1
            precondition(attempts <= 8, "FFI out buffer failed to grow")
            var out = [UInt8](repeating: 0, count: capacity)
            var err = [UInt8](repeating: 0, count: 4096)
            var written: UInt64 = 0
            let code = out.withUnsafeMutableBufferPointer { outBuf in
                err.withUnsafeMutableBufferPointer { errBuf in
                    body(outBuf.baseAddress, outBuf.count, &written, errBuf.baseAddress, errBuf.count)
                }
            }
            if written > UInt64(capacity) {
                capacity = Int(written)
                continue
            }
            try check(code, err: err, profile: profile)
            return Data(out.prefix(Int(written)))
        }
    }

    private func enter() throws {
        _ = threadEnter()
        let trap = lastTrapCode()
        if trap != 0 {
            throw CloudWatchClientError.backend(String(cString: lastTrapMsg()))
        }
    }

    private func check(_ code: Int32, err: [UInt8], profile: String) throws {
        let trap = lastTrapCode()
        if trap != 0 {
            throw CloudWatchClientError.backend(String(cString: lastTrapMsg()))
        }
        guard code != 0 else { return }
        let message = String(decoding: err.prefix { $0 != 0 }, as: UTF8.self)
        let api = try? JSONDecoder().decode(FFIApiError.self, from: Data(message.utf8))
        let detail = api?.message ?? message
        if code == 2 || api?.kind == "credentials" {
            throw CloudWatchClientError.credentialsExpired(profile: profile, message: detail)
        }
        throw CloudWatchClientError.backend(detail.isEmpty ? "Blood FFI call failed (\(code))" : detail)
    }

    private static func load<T>(_ handle: UnsafeMutableRawPointer, _ name: String) throws -> T {
        guard let symbol = dlsym(handle, name) else {
            throw CloudWatchClientError.libraryMissing("missing symbol \(name)")
        }
        return unsafeBitCast(symbol, to: T.self)
    }
}

private typealias ListJSON = @convention(c) (
    UnsafeMutablePointer<UInt8>?, Int,
    UnsafeMutablePointer<UInt64>?,
    UnsafeMutablePointer<UInt8>?, Int
) -> Int32

private typealias SessionJSON = @convention(c) (
    UInt64,
    UnsafePointer<UInt8>?, Int,
    UnsafeMutablePointer<UInt8>?, Int,
    UnsafeMutablePointer<UInt64>?,
    UnsafeMutablePointer<UInt8>?, Int
) -> Int32

private typealias SessionList = @convention(c) (
    UInt64,
    UnsafeMutablePointer<UInt8>?, Int,
    UnsafeMutablePointer<UInt64>?,
    UnsafeMutablePointer<UInt8>?, Int
) -> Int32

private struct FFIApiError: Decodable {
    var code: String
    var message: String
    var kind: String?
    var retryable: Bool?
}

private typealias SessionOpen = @convention(c) (
    UnsafePointer<UInt8>?, Int,
    UnsafePointer<UInt8>?, Int,
    UnsafeMutablePointer<UInt64>?,
    UnsafeMutablePointer<UInt8>?, Int
) -> Int32

private typealias SessionClose = @convention(c) (UInt64) -> Void
private typealias SessionRefresh = @convention(c) (
    UInt64,
    UnsafeMutablePointer<UInt8>?, Int
) -> Int32
private typealias ThreadEnter = @convention(c) () -> Int32
private typealias TrapCode = @convention(c) () -> Int32
private typealias TrapMsg = @convention(c) () -> UnsafePointer<CChar>

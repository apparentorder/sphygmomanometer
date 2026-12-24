import Foundation

public enum FixtureStore {
    public static func data(named name: String) throws -> Data {
        if let url = locate(name) {
            return try Data(contentsOf: url)
        }
        throw CloudWatchClientError.fixtureMissing(name)
    }

    public static func decode<T: Decodable>(_ type: T.Type, named name: String) throws -> T {
        let data = try data(named: name)
        do {
            return try FixtureJSON.decoder.decode(T.self, from: data)
        } catch {
            throw CloudWatchClientError.decoding("\(name): \(error)")
        }
    }

    public static func locate(_ name: String) -> URL? {
        if let override = ProcessInfo.processInfo.environment["SPHYGMOMANOMETER_FIXTURES"] {
            let url = URL(fileURLWithPath: override, isDirectory: true).appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }

        if let bundled = Bundle.module.url(forResource: name, subdirectory: "Fixtures") {
            return bundled
        }
        if let bundled = Bundle.module.url(forResource: (name as NSString).deletingPathExtension,
                                           withExtension: (name as NSString).pathExtension,
                                           subdirectory: "Fixtures") {
            return bundled
        }

        let besideSource = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: besideSource.path) { return besideSource }

        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: source.path) { return source }

        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: cwd.path) { return cwd }

        return nil
    }
}

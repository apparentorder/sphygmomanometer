import Foundation

public protocol Clock: Sendable {
    var now: Date { get }
}

public struct SystemClock: Clock {
    public init() {}
    public var now: Date { Date() }
}

public struct FixedClock: Clock {
    public var now: Date

    public init(now: Date) {
        self.now = now
    }
}

public enum FixtureAnchor {
    /// Shared instant for fixtures, mock series, and snapshot tests.
    public static let date: Date = {
        try! Date("2026-03-20T12:00:00Z", strategy: Date.ISO8601FormatStyle())
    }()
}

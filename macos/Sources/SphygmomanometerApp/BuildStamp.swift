enum BuildStamp {
    static let version = "0.1.0"
    /// ISO 8601 UTC. Packaged builds replace `dev` in `scripts/macos-build.sh`.
    static let builtAt = "dev"

    static var label: String { "\(version)  \(builtAt)" }
}

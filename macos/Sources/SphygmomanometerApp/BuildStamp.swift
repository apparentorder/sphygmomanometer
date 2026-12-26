enum BuildStamp {
    static let version = "0.1.0"
    /// Short commit of the packaged build. `dev` until `scripts/macos-build.sh` stamps it.
    static let commit = "dev"
    /// ISO 8601 UTC. Packaged builds replace `dev` in `scripts/macos-build.sh`.
    static let builtAt = "dev"

    static var label: String { "\(version)  \(commit)  \(builtAt)" }
}

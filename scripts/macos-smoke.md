# macOS smoke test

Sphygmomanometer v0.1 is a SwiftPM app under `macos/`. Build it on Apple Silicon with macOS 15+ and a Swift 6 toolchain.

```bash
cd macos
swift build
swift test
swift run Sphygmomanometer
```

`swift run` is an unbundled executable. The app promotes itself to a regular
macOS application on launch so the search field receives typing and the process
shows up in Cmd-Tab.

`swift test` writes `metrics-populated.png` to `$SNAPSHOT_DIR` or `/tmp/sphygmomanometer-snapshots`.

The app launches with `MockCloudWatchClient` fixture data. SSO profiles (`lab-sso`, `eusc-ward`) start expired so the credential banner and Refresh action can be checked. Region lists include `eusc-de-east-1`.

## Blood FFI

`BloodCloudWatchClient` is the seam for the blood-swift generated library. Until that library is linked it can decode the JSON stubs in `macos/Fixtures/` (shapes are documented on the client type).

```bash
cd macos
SPHYGMO_CLIENT=blood swift run Sphygmomanometer
```

When the FFI lands:

1. Build the Blood static library for `arm64-apple-macosx`.
2. Add a system library or binary target in `macos/Package.swift` and call the generated C/Swift bindings from `BloodCloudWatchClient`.
3. Keep the JSON field names in `BloodCloudWatchClient` unless the generator emits matching `Codable` types.
4. Re-run `swift test` and confirm live `ListMetrics` / `GetMetricData` against a clinic profile.

# macOS smoke test

Sphygmomanometer v0.1 is a SwiftPM app under `macos/`. Build it on Apple Silicon with macOS 15+ and a Swift 6 toolchain.

```bash
./scripts/macos-run.sh
```

That builds the Blood cdylib, sets `SPHYGMO_LIB`, and runs the app against live CloudWatch.

```bash
cd macos
swift test
SPHYGMO_CLIENT=mock swift run Sphygmomanometer
```

`swift run` is an unbundled executable. The app promotes itself to a regular
macOS application on launch so the search field receives typing and the process
shows up in Cmd-Tab.

`swift test` writes `metrics-populated.png` to `$SNAPSHOT_DIR` or `/tmp/sphygmomanometer-snapshots`.

The mock path uses fixture data. SSO profiles (`lab-sso`, `eusc-ward`) start expired so the credential banner and Refresh action can be checked. Region lists include `eusc-de-east-1`.

## Live AWS

`BloodCloudWatchClient` loads `libsphygmo.dylib` and calls `sph_list_profiles`, `sph_session_open`, `sph_list_metrics`, and `sph_get_metric_data`. Credentials come from `aws configure export-credentials`. After `aws sso login`, pick a profile and select a metric.

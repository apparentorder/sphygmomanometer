# macOS smoke test

Download `Sphygmomanometer-app` from the macOS CI job, unzip it, and open `Sphygmomanometer.app`. That bundle already contains `libsphygmo.dylib`. `./scripts/fetch-ci-app.sh` finds the latest successful CI run, downloads that artifact, and replaces the local app.

An SSO profile needs a session the user has already started. The app reads that cached session and does not start a login.

A local rebuild is only needed while changing the app:

```bash
./scripts/macos-run.sh
```

```bash
cd macos
swift test
SPHYGMO_CLIENT=mock swift run Sphygmomanometer
```

`swift run` is an unbundled executable. The app promotes itself to a regular
macOS application on launch so the search field receives typing and the process
shows up in Cmd-Tab.

`swift test` writes `metrics-populated.png` to `$SNAPSHOT_DIR` or `/tmp/sphygmomanometer-snapshots`.

The mock path uses fixture data. SSO profiles (`lab-sso`, `eusc-ward`) start expired so the credential banner and Refresh action can be checked.

## Live AWS

`BloodCloudWatchClient` loads `libsphygmo.dylib` from the app bundle and calls CloudWatch. Credentials come from the selected profile's existing files and caches.

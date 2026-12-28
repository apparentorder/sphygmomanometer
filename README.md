# Sphygmomanometer

Native macOS AWS CloudWatch Metrics client (v0.4.0).

The shipping Mac app is still the SwiftUI frontend on macOS 15+ (Apple Silicon)
with a Blood backend over [`blood-aws`](https://github.com/guizmaii-opensource/blood-aws) `v1.5.0`.
`app/` is the Blood-only window: `pkg/ui` for the shell and hemocharts for the graphs.

## Architecture

```
macos/          SwiftUI app + SwiftPM tests (mockable CloudWatchClient)
backend/        Blood package: generated CloudWatch client, config/creds, FFI
app/            Blood UI: pkg/ui shell, hemocharts graphs, mock and live clients
scripts/        install, Linux gate, macOS build, CI app fetch
```

- **Blood / blood-aws:** generated CloudWatch client (`aws.cloudwatch`, awsJson1_0,
  `monitoring` / `2010-08-01`) from the Smithy model, using the blood-aws v1.5.0
  generator. `blood-aws` v1.5.0 checks in twelve clients; CloudWatch is generated
  the same way and vendored under `backend/aws_cloudwatch`. The `aws` and `aws.crt`
  sources from that tag are vendored under `backend/aws` and `backend/aws_crt`.
  Endpoints use the model's Smithy rules (commercial dual-stack + `aws-eusc` /
  `eusc-*` classic `amazonaws.eu`). `cloudwatch.blood` follows the generated
  paginators, with a page cap, and keeps GetMetricData merge and status handling.
  Live calls use the SDK standard retry strategy.
- **Profiles:** `~/.aws/config` parsing for the profile picker. The selected profile's
  credentials are read from the files and caches already on the machine, including an
  SSO session the user has already started. The app does not start that session.
- **FFI:** `c_api.blood` exposes JSON string APIs over a C slice ABI
  (`sph_list_profiles`, `sph_list_regions`, session open/refresh/close,
  `sph_list_metrics`, `sph_get_metric_data`, `sph_list_dashboards`, `sph_get_dashboard`).
  `schema.binding` lists those symbols for header checks. Failures return `ApiError` JSON.
  A session keeps one CRT runtime for its profile and region.
- **SwiftUI:** profile + region pickers, metric browser with multi-select, query bar
  (single-click period and range presets), Swift Charts multi-series graph.
  Profile, region, and dashboards stay in the left column. Metric search and selection
  sit in a table under the graph. The table shows namespace, metric, one
  dimensions column, and, for a selected metric, its statistic and Y axis.
  Selected metrics stay pinned at the top of the list, including when the search
  filter would hide them. Each selected metric has its own statistic: average,
  minimum, maximum, sum, `/s`, p99, or envelope. `/s` graphs Sum divided by the
  period in seconds. Envelope draws the Average line with a shaded band from
  Minimum to Maximum. A metric can use the right-hand axis,
  which has its own labels and scale.
  Column headers sort. The divider above the table resizes it. Escape clears the metric
  filter. Refresh sits on the same row as the cost display.
  The app loads `libsphygmo` and calls CloudWatch for the selected profile and region.
  Tests use `MockCloudWatchClient` (no live AWS).
- **Period:** 1 min, 5 min, 15 min, 1 hour, 6h, 1d, and Auto. CloudWatch has no Auto
  period. This app chooses 1 min for ranges up to 1 day, 5 min up to 3 days,
  15 min up to 1 week, and 1 hour after that. The period row outlines that
  choice while Auto is selected.
- **Dashboards:** the menu has a Built-in tab, selected first, and a CloudWatch tab.
  Built-in views are API Gateway, ALB, CloudFront, DynamoDB, DSQL, EC2, Lambda, RDS, S3, and a short service overview.
  API Gateway shows requests, latency, REST and HTTP errors, data processed, and WebSocket connects, messages, and errors.
  The CloudWatch tab lists dashboards from `ListDashboards`, opens the previously
  selected dashboard or the first one, and draws the panels in each `GetDashboard`
  body: metric widgets with explicit metrics, and text widgets.
  Expressions, alarms, logs, and other widget types are shown as not plotted yet.
  Each dashboard row is clickable across the full line. Click a panel to show only
  that panel; **All panels** returns to the grid. No dashboard editor.
  CloudFront publishes its metrics in the partition's primary region, `us-east-1` on commercial AWS. The CloudFront dashboard, and CloudFront panels on the service overview, query that region even when another region is selected.
- **Range:** 1h, 3h, 6h, 12h, 1d, 3d, 1w, 4w, 3mo, and 6mo. The default is 1d.
  `3mo` and `6mo` are 90 and 180 days. Periods rise when CloudWatch no longer
  keeps the finer points: 5 minutes after 15 days, 1 hour after 63 days.
  Drag horizontally across a chart to zoom into that time span. The range becomes
  Custom, and a range chip returns to a preset window. A drag shorter than one
  minute is ignored.
- **Cost:** the query bar shows a GetMetricData list-price estimate
  ($0.01 per 1,000 metrics requested) for the last refresh and for the session.
  GetMetricData is always billed. Period sits on the same row as the cost
  display and Refresh. Range sits on the same row as auto-refresh, which
  defaults to every 5 minutes. Its single-click chips are Off, 10 sec,
  30 sec, 1 min, 5 min, or 15 min. It requests only the metrics on screen and
  pauses while the window is inactive. A manual Refresh still reloads the full
  view. Shorter intervals issue more GetMetricData requests.

## Requirements

| Piece | Notes |
|---|---|
| Blood | `0.0.25` |
| blood-aws CRT | `scripts/ensure-crt.sh` installs the v1.5.0 prebuilt archive into `backend/aws_crt/vendor` and reuses `~/.cache/sphygmo-crt`. A platform with no archive is built from source |
| macOS app | macOS 15+, Apple Silicon, full Xcode and Swift 6. Command Line Tools alone cannot compile SwiftUI `@State` on the macOS 27 SDK. |
| Credentials | a profile the user has already made usable: static keys, or an SSO session already cached |

## Backend (Linux)

```sh
# once
curl -fsSLO https://github.com/anomalyco/blood/raw/v0.0.25/tools/install/install.sh
sh install.sh --version 0.0.25
export PATH="$HOME/.blood/bin:$PATH"

./scripts/ensure-crt.sh
./scripts/linux-backend.sh
# or:
cd backend && blood check && blood test
cd ../app && blood check && blood test
```

Mock window, from the repository root after the CRT is installed:

```sh
SPHYGMO_CLIENT=mock blood run sphygmo.main
```

## macOS app

A version tag on `main`, such as `v0.4.0`, publishes a GitHub Release with
`Sphygmomanometer.app.zip`. Download that zip, unzip it, and open
`Sphygmomanometer.app`.

The release build is ad-hoc signed and not notarized. macOS 15 and later no
longer lets a Control-click or right-click **Open** override Gatekeeper for
that kind of app. On the first launch:

1. Open `Sphygmomanometer.app`. macOS says it cannot verify the developer, or
   that the app cannot be opened. Dismiss that alert.
2. Open **System Settings → Privacy & Security** and scroll to **Security**.
3. Click **Open Anyway** next to the message about Sphygmomanometer, then
   confirm **Open**. macOS may ask for an administrator password.

That exception lasts until the app is replaced. A later download of the same
build opens normally.

Until a release exists, download `Sphygmomanometer-app` from the macOS CI job,
unzip it, and open `Sphygmomanometer.app`. CI already builds the Blood library
into that app.
An SSO profile needs a session the user has already started. The app reads that
cached session and does not start a login.

To fetch the latest successful CI build and replace the local app:

```sh
./scripts/fetch-ci-app.sh
```

The script needs `gh` logged in. It replaces an existing
`Sphygmomanometer.app` in `/Applications`, `~/Applications`, `~/Desktop`, or
`~/Downloads`, or installs to `~/Applications` when none of those exist.
Pass a `.app` path to choose the destination. `BRANCH=name` limits the search
to that branch. The sidebar footer shows the app version, commit, and the
ISO 8601 UTC build time.

A local rebuild is only needed while changing the app:

```sh
./scripts/macos-run.sh
```

`swift test` stays on the fixture mock. `SPHYGMO_CLIENT=mock swift run Sphygmomanometer`
opens the fixture window.

`swift run` starts a bare executable. On launch the app sets a regular
activation policy so the window takes keyboard focus and appears in Cmd-Tab.

Full CI-style macOS build (Blood cdylib + Swift + `.app`):

```sh
./scripts/macos-build.sh
```

## Caveats (v0.4)

- CloudWatch Logs is deferred.
- Blood refuses `--emit staticlib` when a dependency carries `-l`/`-L` flags (`aws.crt`).
  The PoC emits a **cdylib** for FFI. Swift tests stay on the mock client in CI.
- `blood-aws` v1.5.0 vendors `aws` and `aws.crt` under `backend/aws` and `backend/aws_crt`.
  `scripts/ensure-crt.sh` installs that release's prebuilt CRT archive into
  `backend/aws_crt/vendor` after checking its pinned SHA-256. A platform with no
  archive is built from the tag, which still patches aws-c-http. The script
  installs again when the pin changes.
- Live AWS calls need credentials already available for the selected profile. Starting an SSO session is the user's responsibility. A missing session is reported as unavailable credentials.
- Dual-stack endpoints are requested by default (`use_dual_stack: true`).

## Layout

```
backend/
  cloudwatch.blood          paging / merge over generated ListMetrics, GetMetricData, dashboards
  aws_cloudwatch/           generated aws.cloudwatch client (Smithy 2010-08-01)
  profiles.blood            ~/.aws/config + region catalog
  query.blood               GetMetricData builder (period, presets, retention)
  api.blood / c_api.blood   JSON DTOs + @export FFI
  schema.binding            FFI symbol list
  aws/                      vendored blood-aws v1.5.0 protocol package
  aws_crt/                  vendored aws.crt v1.5.0
app/                        Blood UI over the same backend
macos/
  Sources/SphygmomanometerCore/   models, protocol, mock, view-model, dashboards, cost
  Sources/SphygmomanometerApp/    SwiftUI
  Tests/                          unit + NSHostingView PNG snapshots
```

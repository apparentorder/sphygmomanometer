# Sphygmomanometer

Native macOS AWS CloudWatch Metrics client (v0.1 PoC).

SwiftUI frontend on macOS 15+ (Apple Silicon) with a Blood backend over
[`blood-aws`](https://github.com/guizmaii-opensource/blood-aws) `v0.1.0`.

## Architecture

```
macos/          SwiftUI app + SwiftPM tests (mockable CloudWatchClient)
backend/        Blood package: CloudWatch awsQuery client, config/creds, FFI
scripts/        install, Linux gate, macOS build helpers
```

- **Blood / blood-aws:** handwritten CloudWatch `ListMetrics` + `GetMetricData` on the
  awsQuery protocol (`monitoring` / `2010-08-01`), because `blood-aws` v0.1.0 has no
  generated `aws/cloudwatch` package. The `aws` and `aws.crt` sources from that tag
  are vendored under `backend/aws` and `backend/aws_crt`. Endpoints use `blood-aws`
  partition rules (commercial + `aws-eusc` / `eusc-*`).
- **Profiles:** `~/.aws/config` parsing for the profile picker; SSO / process profiles
  resolve credentials via `aws configure export-credentials --format process`.
- **FFI:** `backend/schema.binding` + `c_api.blood` expose JSON string APIs for
  `blood-swift` (`sph_list_profiles`, `sph_list_regions`, session open/refresh/close,
  `sph_list_metrics`, `sph_get_metric_data`).
- **SwiftUI:** profile + region pickers, metric browser with multi-select, query bar
  (statistic / period / time range), Swift Charts multi-series graph. Previews and
  tests use `MockCloudWatchClient` (no live AWS).
- **Dashboards:** fixed multi-panel views for ALB, EC2, Lambda, RDS, and a short
  service overview. No dashboard editor.
- **Cost:** the query bar shows a GetMetricData list-price estimate
  ($0.01 per 1,000 metrics requested) for the last refresh and for the session.
  GetMetricData is always billed. Auto-refresh defaults to every 5 minutes
  (Off, 5 min, or 15 min), requests only the metrics on screen, and pauses
  while the window is inactive. A manual Refresh still reloads the full view.

## Requirements

| Piece | Notes |
|---|---|
| Blood | `0.0.19` (matches blood-aws v0.1.0) |
| blood-aws CRT | `scripts/build-crt.sh` + `install-crt.sh` from blood-aws |
| macOS app | macOS 15+, Apple Silicon, Xcode / Swift 6 |
| AWS CLI | for SSO `export-credentials` on live sessions |

## Backend (Linux)

```sh
# once
curl -fsSLO https://github.com/anomalyco/blood/raw/v0.0.19/tools/install/install.sh
sh install.sh --version 0.0.19
export PATH="$HOME/.blood/bin:$PATH"

git clone --depth 1 --branch v0.1.0 https://github.com/guizmaii-opensource/blood-aws.git
(cd blood-aws && scripts/build-crt.sh && sudo scripts/install-crt.sh)

./scripts/linux-backend.sh
# or:
cd backend && blood check && blood test
```

## macOS app

```sh
cd macos
swift build
swift test
swift run Sphygmomanometer
```

Tests and the default run path use fixture-backed mocks. Live Blood FFI wiring is
described in `scripts/macos-smoke.md`.

Full CI-style macOS build (Blood cdylib + Swift + `.app`):

```sh
./scripts/macos-build.sh
```

## Caveats (v0.1)

- CloudWatch Logs is deferred.
- Blood refuses `--emit staticlib` when a dependency carries `-l`/`-L` flags (`aws.crt`).
  The PoC emits a **cdylib** for FFI; the Swift UI/tests run against the mock client in CI.
- `blood-aws` v0.1.0’s `aws.crt` package only declares a Linux `Link` stanza. This repo
  vendors that package under `backend/aws_crt` with a macOS `Link` stanza so the FFI
  dylib can compile `shim.c` and link the CRT on Apple Silicon.
- Live AWS calls need a working AWS CLI profile (`aws sso login` for SSO/EUSC).
- Dual-stack endpoints are requested by default (`use_dual_stack: true`).

## Layout

```
backend/
  cloudwatch.blood          ListMetrics / GetMetricData (awsQuery)
  profiles.blood            ~/.aws/config + region catalog
  credentials_export.blood  export-credentials process JSON
  filter.blood / query.blood client-side filter + query builder
  api.blood / c_api.blood   JSON DTOs + @export FFI
  schema.binding            blood-swift schema
  aws/                      vendored blood-aws v0.1.0 protocol package
  aws_crt/                  vendored aws.crt (v0.1.0 + macOS Link)
macos/
  Sources/SphygmomanometerCore/   models, protocol, mock, view-model, dashboards, cost
  Sources/SphygmomanometerApp/    SwiftUI
  Tests/                          unit + NSHostingView PNG snapshots
```

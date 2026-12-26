---
name: verify
description: Verify a Carbide/FitLog change before opening a PR. Use after code, docs, backend, or script edits, and whenever deciding which build, unit, UI, or Node checks to run.
---

# Verify FitLog / Carbide

Run this skill before opening or updating a pull request. Read [`docs/PRODUCT.md`](../../../docs/PRODUCT.md), [`docs/DESIGN.md`](../../../docs/DESIGN.md), and [`docs/SECURITY.md`](../../../docs/SECURITY.md) first when the change touches product, UI, or data boundaries.

## Environment

Managed Cursor Cloud Agent VMs are **Linux**. They cannot run Xcode or the iOS Simulator. On those agents:

- Do **not** claim a local `xcodebuild` or simulator run.
- Rely on GitHub **iOS CI** job **Build & Unit Tests** (workflow `ios-ci.yml`) for compile, `FitLogTests`, and the UI smoke subset.
- Node checks (`backend`, `scripts/`) can run on Linux.

Mac workers (`fitlog-mac`) and local Macs follow [`.cursor/rules/06-swiftui-validation.mdc`](../../rules/06-swiftui-validation.mdc): default simulator **iPhone 17 Pro**, prefer XcodeBuildMCP, never boot a new simulator unless the user asks. See also [`docs/CLOUD_AGENT_XCODE.md`](../../../docs/CLOUD_AGENT_XCODE.md).

`ios-ci.yml` runs on pull requests that touch iOS paths (`FitLog/`, tests, widgets, Live Activity, `Shared/`, the Xcode project, test plans, `Config/`, `Configuration.storekit`, `scripts/pick-iphone-simulator.py`, or the workflow itself). Docs-only PRs may skip that job. Backend PRs still run **AI proxy**.

## Build

On a Mac, after `session_show_defaults` when XcodeBuildMCP is available:

- Preferred: XcodeBuildMCP `build_sim` with scheme `FitLog`, Debug, iPhone 17 Pro (`.xcodebuildmcp/config.yaml`).
- Shell fallback:

```bash
xcodebuild build \
  -project FitLog.xcodeproj \
  -scheme FitLog \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

CI (`ios-ci.yml`) uses `macos-15`, `build-for-testing`, Debug, a simulator chosen by `scripts/pick-iphone-simulator.py`, and `CODE_SIGNING_ALLOWED=NO`.

## Unit tests

Scheme `FitLog` defaults to [`FitLog.xctestplan`](../../../FitLog.xctestplan) (`FitLogTests` + `FitLogUITests`). [`FitLogPR.xctestplan`](../../../FitLogPR.xctestplan) is the slim plan: **`FitLogTests` only**. Xcode Cloud **PR Tests** uses the `FitLogPR` plan name.

On a Mac, run unit tests with the slim plan and `-only-testing` for the touched area:

```bash
xcodebuild test \
  -project FitLog.xcodeproj \
  -scheme FitLog \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -testPlan FitLogPR \
  -only-testing:FitLogTests/<TestClass> \
  CODE_SIGNING_ALLOWED=NO
```

CI runs the full `FitLogTests` target (`-only-testing:FitLogTests`) after one `build-for-testing`.

**Schema or migration changes:** `SwiftDataMigration*` tests are mandatory (`SwiftDataMigrationV2ToV4Tests`, `SwiftDataMigrationV3ToV4Tests`, `SwiftDataMigrationV4ToV5Tests`, `SwiftDataMigrationV5ToV6Tests`, plus `SwiftDataSchemaV2Tests` when V2 is touched). Follow [`.cursor/rules/04-persistence-migration.mdc`](../../rules/04-persistence-migration.mdc).

## UI smoke subset

Mirror `ios-ci.yml`. After unit tests, CI runs:

```bash
xcodebuild test-without-building \
  -project FitLog.xcodeproj \
  -scheme FitLog \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=<SIM_ID>" \
  -only-testing:FitLogUITests \
  -skip-testing:FitLogUITests/FitLogSimulatedUserUITests \
  -skip-testing:FitLogUITests/FitLogUITests/testLaunchPerformance \
  CODE_SIGNING_ALLOWED=NO
```

That subset covers launch, onboarding, delete account, tabs, create Push A, Coach gate, History, Plan, and the share-card journey. Persona loops stay on `fitlog-mac` via `scripts/run-simulated-users.sh`. Details: [`docs/AUTOMATED_USER_TESTING.md`](../../../docs/AUTOMATED_USER_TESTING.md).

UI PRs also need screenshots. See [`docs/DESIGN.md`](../../../docs/DESIGN.md).

## Backend and scripts

These run on Linux and in GitHub Actions:

```bash
cd backend && npm test
node --test scripts/<area>/*.test.mjs
```

Examples: `scripts/kpi-report/*.test.mjs`, `scripts/asc/*.test.mjs`, `scripts/asc-release/*.test.mjs`, `scripts/asc-provision/*.test.mjs`, `scripts/asc-testflight/*.test.mjs`. `backend/package.json` uses `node --test --test-concurrency=1`. Install proxy deps with `npm ci` in `backend/` when `cbor-x` is missing.

## Design-token drift (SwiftUI PRs)

SwiftUI pull requests must run the added-line drift guard. It compares the working tree against the merge-base of `HEAD` and `origin/main` (or `--base`) and never flags untouched legacy lines. Shallow clones deepen history with a non-interactive, time-bounded fetch, then fall back to a direct diff against the base ref. The scan covers the FitLog app target, where the tokens compile.

```bash
scripts/check-design-drift.sh --self-test
scripts/check-design-drift.sh
```

`--files path.swift` scans whole files. `--strict` also flags numeric `RoundedRectangle(cornerRadius:)` and `.font(.system(size:))`. Exit `0` is clean, `1` is a violation, `2` is a usage error. Token and theme files (`CarbideDesignTokens.swift`, `CarbideChrome.swift`, `FitlogPalette.swift`, `Theme*.swift`, `AppTheme*.swift`, `*Colors*.swift`, `*Palette*.swift`) may still construct raw colors. See the script header and [`docs/DESIGN.md`](../../../docs/DESIGN.md).

## Guardrails

- `DataManagerCouplingGuardrailTests` must not regress. If a PR lowers a coupling count on purpose, lower `FitLogTests/Fixtures/datamanager-coupling-baseline.json` in the same PR.
- Secret scan the diff before push:

```bash
git diff --cached
git diff origin/main...HEAD
```

Reject the change if it adds `AuthKey_*.p8`, `Config/Secrets.release.xcconfig`, RevenueCat `sk_` keys, App Store Connect private keys, or a real `FITLOG_PROXY_SHARED_SECRET` value.

## Required PR evidence

Include a short block in the PR body:

```markdown
## Verification
- Environment: <Mac / Linux cloud agent>
- Commands run: <exact commands, or "Linux agent; relied on CI">
- Result: <pass/fail per command or check>
- Design drift: <`scripts/check-design-drift.sh --self-test` and default scan; n/a if the PR has no SwiftUI>
- Screenshots: <required for UI changes; otherwise n/a>
- Workflows: ios-ci "Build & Unit Tests" <green / skipped by path filter / pending>; other touched workflows <names>
```

## Done bar

A PR is verified when:

1. iOS CI job **Build & Unit Tests** is green, unless `ios-ci.yml` path filters skipped it.
2. Every other workflow touched by the diff is green (for example **AI proxy**, **KPI report** unit tests, ASC script tests).
3. UI changes include simulator screenshots or UI-test attachments.
4. The evidence block above is in the PR.

Linux agents must state that they could not run Xcode locally.

# Carbide security and privacy

Threat model, data boundaries, and the PR checklist for this repository. Policy text lives in [`PRIVACY_POLICY.md`](../PRIVACY_POLICY.md) and [`docs/APP_STORE_COMPLIANCE.md`](APP_STORE_COMPLIANCE.md).

## Threat model and data boundaries

Carbide is a local-first iPhone app. The high-value assets are the on-device SwiftData store, optional Apple Health samples, Sign in with Apple identifiers, RevenueCat subscription state, and the server-side AI / form-guide API keys.

| Boundary | Rule | Source |
| --- | --- | --- |
| Workout store | SwiftData on device. `ModelConfiguration(..., cloudKitDatabase: .none)` | [`FitLog/FitLogApp.swift`](../FitLog/FitLogApp.swift) |
| Body metrics and progress photos | Stay on device. Photos use the system picker and local `ProgressPhotos/` | [`PRIVACY_POLICY.md`](../PRIVACY_POLICY.md), [`docs/APP_STORE_COMPLIANCE.md`](APP_STORE_COMPLIANCE.md) |
| Apple Health reads | Read-only for readiness (sleep, HRV, resting heart rate, related metrics) | [`FitLog/Features/Readiness/Services/HealthMetricsReader.swift`](../FitLog/Features/Readiness/Services/HealthMetricsReader.swift), `NSHealthShareUsageDescription` |
| Apple Health writes | Opt-in only. `HealthKitSyncService.writeWorkoutIfAuthorized` returns unless `syncEnabled` and authorization are both true | [`FitLog/HealthKitSyncService.swift`](../FitLog/HealthKitSyncService.swift) |
| Product analytics | On-device by default. `AnalyticsPrivacy.sanitize` allow-lists properties before any sink. The only off-device product analytics allowed is anonymous daily aggregate paywall funnel counts sent to our proxy (`POST /v1/funnel-counts`) with no identifiers and totals only. Coarse `app_version` (`1.6`) is allowed so totals can be split by release; it is not a device or install identifier. Storefront country is not sent. No third-party analytics SDK. No per-user or per-device events | [`FitLog/Core/Services/AnalyticsPrivacy.swift`](../FitLog/Core/Services/AnalyticsPrivacy.swift), [`FitLog/Core/Services/AnalyticsService.swift`](../FitLog/Core/Services/AnalyticsService.swift), [`FitLog/Core/Services/FunnelCountsUploader.swift`](../FitLog/Core/Services/FunnelCountsUploader.swift) |
| Privacy manifests | App and widgets declare tracking off and accessed-API reasons | [`FitLog/PrivacyInfo.xcprivacy`](../FitLog/PrivacyInfo.xcprivacy), [`FitLogWidgets/PrivacyInfo.xcprivacy`](../FitLogWidgets/PrivacyInfo.xcprivacy) |
| Apple Watch sync | Workout snapshots and log commands move **on-device** between Watch and iPhone via **WatchConnectivity** (`CarbideWatchSync`). No new server endpoints, cloud persistence, or network calls are added for Watch logging in 1.7 | [`Packages/CarbideWatchSync`](../Packages/CarbideWatchSync), [`FitLogWatch/`](../FitLogWatch) |

Optional Premium AI and form guides send workout context through the Render proxy. Raw Health records, progress photos, name, and email stay on device. Cloud-fallback AI may send a readiness score and summary. See the privacy policy.

Issue #63 still holds App Store privacy-label claims. Allowed public phrases are listed in [`APP_STORE_METADATA.md`](../APP_STORE_METADATA.md).

## AI proxy security

Verified from [`backend/README.md`](../backend/README.md) and [`Config/`](../Config/):

- `OPENAI_API_KEY` and `MUSCLEWIKI_API_KEY` stay on the server. The iOS app talks to `FITLOG_AI_BASE_URL` / `FITLOG_FORM_GUIDE_BASE_URL`.
- Production requires `FITLOG_PROXY_SHARED_SECRET`. The app sends it as `X-FitLog-Proxy-Secret`.
- Release injection path: gitignored `Config/Secrets.release.xcconfig` (see `Config/Secrets.release.xcconfig.example`) → `Config/Release.xcconfig` → `FitLog/Info.plist` `$(FITLOG_PROXY_SHARED_SECRET)`. Xcode Cloud writes the same file from the `FITLOG_PROXY_SHARED_SECRET` environment secret in [`ci_scripts/ci_pre_xcodebuild.sh`](../ci_scripts/ci_pre_xcodebuild.sh).
- App Attest modes: `ATTEST_MODE` = `off` \| `report` \| `enforce`. Attested traffic uses per-install / per-subscriber UTC daily quotas (`QUOTA_*`) and attest rate limits (`ATTEST_RATE_LIMIT_PER_MIN`, `ATTEST_GLOBAL_RATE_LIMIT_PER_MIN`). Chat and form-guide IP limits still apply.
- Dev attest bypass: `ALLOW_DEV_ATTEST_BYPASS=1` accepts `X-FitLog-Debug-Attest` **only** when `NODE_ENV !== "production"`. `ATTEST_ALLOW_DEV=1` accepts the development AAGUID. Neither belongs in production.

Proxy contract tests: `cd backend && npm test` (workflow **AI proxy**).

## Secrets hygiene

Never commit:

- `Config/Secrets.release.xcconfig` (gitignored)
- `AuthKey_*.p8` (gitignored)
- RevenueCat secret keys (`sk_…`)
- App Store Connect private keys
- Real values in `Config/Secrets.release.xcconfig.example`

The RevenueCat **public** SDK key (`appl_…`) may live in `FitLog/Info.plist`. The RevenueCat **secret** key must not ship in the app. KPI docs repeat that split in [`docs/KPI_REPORT.md`](KPI_REPORT.md).

## Premium boundary

RevenueCat entitlement identifier is exactly **`premium`** (`RevenueCatConfig.premiumEntitlementID`). Feature gates go through `EntitlementStore` / `PremiumFeature`. The live paywall is StoreKit `SubscriptionStoreView` for monthly and annual only. Lifetime stays Test Store / local StoreKit. Setup: [`docs/REVENUECAT_SETUP.md`](REVENUECAT_SETUP.md).

## Account deletion and erase

- Signed-in users: **More → Account → Delete Account** (Guideline 5.1.1(v)). Removes local account details and on-device app data. Does not cancel the App Store subscription.
- Signed-out users: **More → Account → Erase all app data**.
- Apple Health samples already written stay in Health until the user deletes them there.

Implementation: `FitLog/Features/Account/Views/AccountSettingsView.swift`. UI smoke includes `testDeleteAccountFlowReturnsToSignIn`.

## SwiftData migrations

Live schema is **`FitLogSchemaV6`** ([`FitLog/Services/Persistence/Schemas/V6/FitLogSchemaV6.swift`](../FitLog/Services/Persistence/Schemas/V6/FitLogSchemaV6.swift)). [`FitLogMigrationPlan`](../FitLog/Services/Persistence/Migrations/FitLogMigrationPlan.swift) covers V1→V2→V3→V4→V5→V6. Users must not lose data on upgrade. Follow [`.cursor/rules/04-persistence-migration.mdc`](../.cursor/rules/04-persistence-migration.mdc): new schema version, explicit plan, `Schema(versionedSchema:)`, and migration tests (`FitLogTests/SwiftDataMigrationV2ToV4Tests.swift`, `SwiftDataMigrationV3ToV4Tests.swift`, `SwiftDataMigrationV4ToV5Tests.swift`, `SwiftDataMigrationV5ToV6Tests.swift`).

## PR security checklist

- [ ] No secrets, `.p8` keys, or `Secrets.release.xcconfig` in the diff
- [ ] New analytics properties pass `AnalyticsPrivacy` (no raw scores, emails, receipts, or user ids)
- [ ] Off-device analytics, if any, is limited to anonymous daily paywall funnel totals (`day`, coarse `app_version`, allowlisted `counts`) with no user, device, install, attest, receipt, or sub-day timestamp
- [ ] Health writes remain behind the opt-in sync flag
- [ ] Premium features still check entitlement `premium`
- [ ] Schema changes include a new version, migration plan update, and `SwiftDataMigration*` tests
- [ ] Proxy changes keep API keys server-only and do not enable the dev attest bypass in production
- [ ] Privacy copy still matches [`PRIVACY_POLICY.md`](../PRIVACY_POLICY.md) and [`docs/APP_STORE_COMPLIANCE.md`](APP_STORE_COMPLIANCE.md)
- [ ] Account deletion / erase-all paths still wipe local data

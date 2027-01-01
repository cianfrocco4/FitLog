# App Store Connect release

Xcode Cloud signs the app and uploads a TestFlight build from `main`. This workflow starts after that upload. It checks build and version status, submits a build for App Review, and can release a version that is waiting on you.

It does not upload a binary, and it does not replace Xcode Cloud signing. Merging the workflow does not submit anything: every App Store write is a manual **workflow_dispatch** run.

## API key

Use the same key as [ASC review intake](ASC_REVIEW_INTAKE.md), with role **App Manager** or **Admin**. A Developer key can upload builds in Xcode Cloud and still get **403** on submit and release.

The key must be allowed to access **Workout Log AI**.

| Secret | Value |
|--------|--------|
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID |
| `APP_STORE_CONNECT_KEY_ID` | Key ID |
| `APP_STORE_CONNECT_PRIVATE_KEY` | Full `.p8` PEM, or the key body. Literal `\n` is accepted. |
| `APP_STORE_CONNECT_APP_ID` | Numeric Apple ID of the app |

Do not commit the `.p8`. `AuthKey_*.p8` is gitignored.

## How it fits with Xcode Cloud

1. Bump `MARKETING_VERSION` before the next train. A closed version fails upload with **ITMS-90186** / **ITMS-90062**. See [APP_STORE_CONNECT_SETUP.md](APP_STORE_CONNECT_SETUP.md).
2. Xcode Cloud archives `main`, runs `ci_scripts/ci_pre_xcodebuild.sh` (proxy secret only), and uploads to TestFlight. `CFBundleVersion` is the Xcode Cloud build number.
3. Wait until the build's `processingState` is `VALID`. Processing often takes several minutes. `INVALID`, `FAILED`, `PROCESSING`, expired, and `INTERNAL_ONLY` builds are not attachable.
4. Actions → **ASC Release** → **Run workflow**.
   - `check` anytime.
   - `sync` with **dry_run** checked to preview metadata (and screenshots, if requested), then run `sync` again with dry run off. You can also leave `sync_metadata` on during `submit`.
   - `submit` with **dry_run** checked, read the plan, then run `submit` again with dry run off.
   - `release` only if you chose `MANUAL` and Apple has approved the version.

`releaseType` defaults to **AFTER_APPROVAL**. Apple releases that version after approval, so it does not stop in Pending Developer Release and the `release` action has nothing to do. Choose **MANUAL** when you want to hold the approved build and trigger it yourself.

## Workflow inputs

| Input | Used by | Meaning |
|-------|---------|---------|
| `action` | all | `check`, `sync` / `sync-metadata`, `submit`, or `release` |
| `version` | sync, submit, release | Marketing version, e.g. `1.1`. Submit defaults to the selected build's preRelease version. Sync defaults to the only editable iOS version. Release is required when more than one version is Pending Developer Release. |
| `build_number` | submit | `CFBundleVersion`. Defaults to the latest `VALID` iOS TestFlight build for that marketing version. |
| `release_type` | submit | `AFTER_APPROVAL` (default) or `MANUAL`. Applied when the version is created, or patched when the version is still editable. |
| `whats_new` | submit, sync | What's New text. `\\n` becomes a newline. Empty reads `APP_STORE_METADATA.md` when a `## What's New` heading names the same marketing version. |
| `locale` | submit, sync | Localization to update. Default `en-US`. Pass `all` to sync every locale configured in `APP_STORE_METADATA.md` (`en-US`, `es-MX`, `en-GB`, `en-CA`, `en-AU`). A missing or unknown locale fails instead of falling back to `en-US`. |
| `metadata_only` | sync, submit | Validate `APP_STORE_METADATA.md` for the selected locale or `all` and print the parsed fields. Does not call App Store Connect. |
| `dry_run` | sync, submit, release | Reads App Store Connect and prints the planned requests. It does not create a version, edit metadata, upload screenshots, attach a build, submit review, or release. Use `metadata_only` when you only need to validate listing copy. |
| `sync_metadata` | submit | Default `true`. Writes name, subtitle, privacy policy URL, description, keywords, promotional text, support URL, marketing URL, and What's New from `APP_STORE_METADATA.md`. Uncheck to keep the previous What's New-only submit path. `sync` always writes metadata. |
| `screenshots_dir` | sync, submit | Optional directory of `.png` files. Screenshot sync runs only when this or `screenshots_run_id` is set. |
| `screenshots_run_id` | sync, submit | Optional GitHub Actions run ID. The workflow downloads `screenshots_artifact` with `gh run download` before the script runs. |
| `screenshots_artifact` | sync, submit | Artifact name. Default `carbide-screenshots`, matching `.github/workflows/carbide-screenshots.yml`. |
| `screenshot_display_type` | sync, submit | `AUTO` (default), `APP_IPHONE_67`, or `APP_IPHONE_65`. `AUTO` maps `1320x2868` and `1290x2796` to `APP_IPHONE_67`, and `1284x2778` to `APP_IPHONE_65`. Apple Watch screenshots are read from `<resolved-iPhone-screenshot-directory>/watch/` and uploaded as `APP_WATCH_ULTRA` (`410x502` for Ultra / Ultra 2 or `422x514` for Ultra 3, opaque PNG only). An empty or missing `watch/` folder skips Watch upload. |

`check` prints the latest TestFlight builds (`version`, `buildNumber`, `processingState`, `uploadedDate`) and iOS App Store versions with their state (`PREPARE_FOR_SUBMISSION`, `WAITING_FOR_REVIEW`, `PENDING_DEVELOPER_RELEASE`, `READY_FOR_DISTRIBUTION`, and the legacy `READY_FOR_SALE` value when Apple still sends `appStoreState`).

## What submit does

When the plan is valid and dry run is off:

1. Reuses an editable iOS version (`PREPARE_FOR_SUBMISSION`, `DEVELOPER_REJECTED`, `REJECTED`, `METADATA_REJECTED`, `INVALID_BINARY`) for the marketing version, or creates one. It will not open a second in-progress version.
2. Sets `releaseType`.
3. If the build has no `usesNonExemptEncryption` value, sets it to `false`, matching `ITSAppUsesNonExemptEncryption` in `FitLog/Info.plist`. A value that is already true or false is left alone.
4. When `sync_metadata` is true (the default), syncs `appInfoLocalizations` (`name`, `subtitle`, `privacyPolicyUrl`) and `appStoreVersionLocalizations` (`description`, `keywords`, `promotionalText`, `supportUrl`, `marketingUrl`, `whatsNew`) from `APP_STORE_METADATA.md`. Character limits are enforced before any write. What's New still comes from the versioned heading that matches the marketing version.
5. When `sync_metadata` is false, sets What's New only. The first App Store version has no What's New field. Notes in `APP_STORE_METADATA.md` are used only when the heading version matches, so 1.0.1 notes are not copied onto 1.1.
6. When screenshots are requested, replaces the matching iPhone `appScreenshotSet` in alphabetical `.png` order, then replaces the `APP_WATCH_ULTRA` set from `watch/` when that folder contains PNGs (each `410x502` or `422x514`, no alpha).
7. Attaches the build with `PATCH /v1/appStoreVersions/{id}/relationships/build`.
8. Submits App Review through `reviewSubmissions` and `reviewSubmissionItems` (`submitted: true`). An open `READY_FOR_REVIEW` submission is reused only when it is empty or already contains this version and nothing else.

A version already `WAITING_FOR_REVIEW` or `IN_REVIEW` with this same build is reported as already submitted and is not modified. `PENDING_DEVELOPER_RELEASE` is not submitted again; use `release`.

## What sync does

`sync` (or `sync-metadata`) updates listing metadata for an editable iOS version without attaching a build or submitting review. Pass `screenshots_dir` or `screenshots_run_id` to upload screenshots in the same run. `dry_run` prints the field diff and screenshot upload plan and makes no mutating App Store Connect calls.

## What release does

`POST /v1/appStoreVersionReleaseRequests` for an iOS version in `PENDING_DEVELOPER_RELEASE`.

If you pass `version` and that version is already `READY_FOR_DISTRIBUTION`, `READY_FOR_SALE`, or processing for distribution, the run exits successfully and does not post. This request cannot be cancelled.

## Local commands

```bash
export APP_STORE_CONNECT_ISSUER_ID=...
export APP_STORE_CONNECT_KEY_ID=...
export APP_STORE_CONNECT_PRIVATE_KEY="$(cat AuthKey_XXXX.p8)"
export APP_STORE_CONNECT_APP_ID=...

node scripts/asc-release/run.mjs check

ASC_METADATA_ONLY=1 ASC_LOCALE=all ASC_VERSION=1.4 node scripts/asc-release/run.mjs
node scripts/asc-release/run.mjs sync-metadata --metadata-only --locale all
ASC_DRY_RUN=1 node scripts/asc-release/run.mjs submit
ASC_DRY_RUN=1 ASC_VERSION=1.1 node scripts/asc-release/run.mjs sync
ASC_DRY_RUN=0 ASC_VERSION=1.1 node scripts/asc-release/run.mjs sync
ASC_DRY_RUN=0 ASC_VERSION=1.1 ASC_SCREENSHOTS_DIR=./carbide-screenshots node scripts/asc-release/run.mjs sync
ASC_DRY_RUN=0 ASC_VERSION=1.1 node scripts/asc-release/run.mjs submit
ASC_DRY_RUN=0 ASC_VERSION=1.1 node scripts/asc-release/run.mjs release
```

`submit` and `release` refuse to run when `ASC_DRY_RUN` is unset. `0` / `false` performs the writes. `1` / `true` does not. The GitHub Action always sets this from the dry run checkbox.

## Tests

```bash
node --test scripts/asc/*.test.mjs scripts/asc-release/*.test.mjs
```

The Action runs those tests before it calls App Store Connect. Pull requests that touch these scripts run the tests only.

JWT signing is shared with review intake in `scripts/asc/jwt.mjs` (Node 20, no npm packages).

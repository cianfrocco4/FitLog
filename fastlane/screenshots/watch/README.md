# Apple Watch App Store screenshots

422×514 PNG (no alpha), `APP_WATCH_ULTRA` slot. Used by `scripts/asc-release` when `screenshots_dir` points at the parent iPhone screenshot folder’s `watch/` subdirectory (see PR #269). iPhone marketing PNGs are not committed in this repo; Watch frames for 1.7 live here.

Regenerate locally (paired **Apple Watch Ultra 3 (49mm)** sim, demo bench 185 lb × 8 → Crown to 190):

```bash
chmod +x scripts/run-watch-ui-tests.sh
./scripts/run-watch-ui-tests.sh
```

This runs `FitLogWatchUITests/FitLogWatchCrownUITests` (Crown stepping + `testExportAppStoreScreenshotFrames`). UITest seed uses `-fitlog-watch-ui-demo` only under XCTest; Release installs ignore it.
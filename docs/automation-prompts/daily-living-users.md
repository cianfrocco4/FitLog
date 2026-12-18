# Daily living users — cloud + Mac

## Cloud (GitHub Actions)

Cursor Cloud Linux **cannot** run Xcode. Use the **Living users** GitHub Action (`macos-15` + iOS Simulator). Stores persist in Actions cache and the `living-user-stores` artifact. Each tick also writes likes/dislikes/bugs (`INBOX.md`) and posts them to the **Living user feedback inbox** GitHub issue. Tab screenshots are the `living-user-screenshots` artifact.

After the workflow is on `main`:

```bash
gh workflow run "Living users" --ref main
```

Schedule: `.github/workflows/living-users.yml` (`cron: 23 7 * * *` UTC). If GitHub cancels a run because no `macos-15` runner was assigned, `.github/workflows/living-users-retry.yml` reruns that first attempt once. A maintainer cancel is left alone.

If you are in a Cursor Cloud agent, run that `gh` command. Do not try `xcodebuild` on Linux.

## Mac worker (optional)

```text
You are on the FitLog Mac worker (fitlog-mac) for repo cianfrocco4/FitLog.

## Goal
Run the daily living-user tick so simulated gym-goers build real History over calendar time.

## Environment
uname -s && which xcodebuild && xcodebuild -version
If xcodebuild is missing, Slack #workoutlogai-agents:

  Cloud path: gh workflow run "Living users" --ref main

Then stop.

## Do
1) Prefer GitHub Actions: gh workflow run "Living users" --ref main
2) Or locally: LIVING_USERS_STORE_DIR=$PWD/living-users scripts/run-daily-living-users.sh 5
3) Do NOT pass -fitlog-ui-reset-store. Slack tick outcomes from the log.
4) If living-users/INBOX.md exists, Slack a short digest of likes/dislikes/bugs (or link the Living user feedback inbox issue).
```

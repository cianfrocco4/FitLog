# Carbide

Carbide (formerly Workout Log AI) is a local-first iOS strength-training app built with **SwiftUI**, **SwiftData**, and optional **Apple Health** readiness scoring. Log workouts, track readiness from sleep/HRV/resting HR, and unlock AI coaching with **Premium**.

**App Store:** [Carbide](https://apps.apple.com/app/id6759616774). If search does not show it, search **Carbide** or **Carbide workout**.

## Core features (free)

- Workout logging, rest timer, and Live Activity
- Manual plans, templates, and custom exercises
- Today's **Readiness Score** (training load + optional Apple Health)
- Home screen readiness widget and quick-log deep link
- History with a free 30-day progress chart; longer ranges and advanced analytics stay Premium
- Deterministic coach recommendations (no cloud AI)

## Premium

- AI Coach chat, program generation, form tips, and workout suggestions
- Readiness trends (7–90 days)
- Advanced analytics, unlimited history, and data export

Subscriptions are managed via **RevenueCat** and App Store In-App Purchases.

## Requirements

- Xcode 16+
- iOS 18+
- SwiftData with explicit schema migrations (V1→V6)

## Build & run

1. Clone the repo and open `FitLog.xcodeproj`
2. For local IAP testing, the **FitLog** scheme uses `Configuration.storekit`
3. Set `REVENUECAT_API_KEY` in the scheme environment or `Info.plist` for purchase flows
4. Build & Run (⌘R)

See [docs/REVENUECAT_SETUP.md](docs/REVENUECAT_SETUP.md) for subscription configuration. After an App Review IAP / EULA rejection, see [docs/APP_REVIEW_RESOLUTION.md](docs/APP_REVIEW_RESOLUTION.md).

## Agent & contributor docs

- Product identity, tabs, shipped features, and pricing: [docs/PRODUCT.md](docs/PRODUCT.md)
- Carbide visual language, color tokens, and UI evidence: [docs/DESIGN.md](docs/DESIGN.md)
- Data boundaries, proxy secrets, and the PR security checklist: [docs/SECURITY.md](docs/SECURITY.md)
- Build, test, and PR verification: [.cursor/skills/verify/SKILL.md](.cursor/skills/verify/SKILL.md)

## Automated testing (bots + UI)

Cloud Linux agents cannot tap the iPhone UI. GitHub **iOS CI** runs a `FitLogUITests` smoke subset on `macos-15` for every PR. On a Mac worker (`fitlog-mac`) you can:

- Run **XCUITest** journeys (tabs, create Push A, Coach gate)
- Simulate **N distinct users** (`scripts/run-simulated-users.sh`, personas in `docs/AUTOMATED_USER_TESTING.md`)
- Grow History daily on **GitHub Actions** (`Living users` workflow) or locally (`scripts/run-daily-living-users.sh`)
- Read **likes / dislikes / bugs / UX notes** from those users (`living-users/INBOX.md` or the **Living user feedback inbox** GitHub issue)
- Schedule or Slack an **exploratory Simulator bot** that uses the app like a new free user

See [docs/AUTOMATED_USER_TESTING.md](docs/AUTOMATED_USER_TESTING.md). Xcode/worker setup: [docs/CLOUD_AGENT_XCODE.md](docs/CLOUD_AGENT_XCODE.md).

## Data & privacy

- Workouts are stored on your iPhone with SwiftData. The app is local-first. Sign-in is optional, and no account is required to log.
- Readiness uses on-device scoring from Apple Health metrics you authorize
- Cloud AI features require Premium and send workout context to the configured proxy
- Privacy Policy and Terms of Use (Apple Standard EULA) are linked in-app (paywall, More → Subscription, More → Legal & Support)
- See [PRIVACY_POLICY.md](PRIVACY_POLICY.md) and [docs/APP_STORE_COMPLIANCE.md](docs/APP_STORE_COMPLIANCE.md).

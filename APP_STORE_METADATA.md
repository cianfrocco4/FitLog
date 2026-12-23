# App Store Connect – copy & paste

**`1.0.1` cleared App Review on Dec 18 and is live as Workout Log AI. `1.3` is the current Carbide listing, and `1.4` is the upcoming Carbide release.**

The `1.0.1` and `1.1` What’s New blocks below stay in the file so `scripts/asc-release` still reads them when the marketing version is `1.0.1` or `1.1`. Use the Carbide name, subtitle, keywords, description, and URLs for the Carbide listing, and the `1.4` What’s New for the upcoming **1.4** version.

Character limits are Apple’s. Counts below are Unicode scalar values inside each paste value (spaces and commas included, no trailing newline).

Screenshot storyboard for the Carbide listing: [docs/V1_1_SCREENSHOT_PLAN.md](docs/V1_1_SCREENSHOT_PLAN.md).

---

## v1.3 name, subtitle, keywords

Apple indexes the name, subtitle, and keyword field together. No keyword repeats a word from the title or the subtitle.

| Field | Limit | Characters | Paste value |
| --- | ---: | ---: | --- |
| Name | 30 | 29 | `Carbide: AI Workout & Gym Log` |
| Subtitle | 30 | 25 | `Strength, HRV & readiness` |
| Keywords | 100 | 99 | `tracker,hypertrophy,periodization,lifting,timer,training,recovery,sleep,coach,program,overload,reps` |

Title words, not repeated below: `carbide`, `ai`, `workout`, `gym`, `log`.

Subtitle words, not repeated in keywords: `strength`, `hrv`, `readiness`.

`gym` moved into the title. `tracker` takes that slot. `rest` was dropped so the field stays within 100 characters; `timer` still covers rest-timer searches.

### Name (max **30** characters)

**29 characters:**

```
Carbide: AI Workout & Gym Log
```

### Subtitle (max **30** characters)

**25 characters.** No overlap with the title.

```
Strength, HRV & readiness
```

Indexed words: `strength`, `HRV`, `readiness`.

### Keywords (max **100** characters)

Comma-separated, **no spaces** after commas. No overlap with the title or the subtitle.

**99 characters:**

```
tracker,hypertrophy,periodization,lifting,timer,training,recovery,sleep,coach,program,overload,reps
```

Indexed words: `tracker`, `hypertrophy`, `periodization`, `lifting`, `timer`, `training`, `recovery`, `sleep`, `coach`, `program`, `overload`, `reps`.

---

## Promotional text (optional, max **170** characters)

Updates anytime without a new binary. **133 characters.** For the 1.4 version.

```
New: Injury & Limitation Profile, workout CSV import with preview and undo, Consistency Lock, and local JSON snapshots. Free logging.
```

---

## Description (max **4000** characters)

Copy into App Store Connect → **Description** on the **1.4** version. `1.0.1` is live and should keep the listing that shipped.

```
Carbide is the iPhone workout log formerly called Workout Log AI. Log every set, see today's readiness, and add Premium only when you want AI coaching and deeper analytics.

FREE — ALWAYS
• Log workouts with a rest timer and Live Activity
• Plan sessions from templates or build your own
• Today's readiness score from training load, plus sleep, HRV, and resting heart rate if you connect Apple Health
• Home Screen widget with a quick-log shortcut
• Custom exercises and full workout history
• Free CSV workout export
• Equipment and increment double progression
• Muscle-recovery guardrails and one-tap missed-day reschedule
• No account required to log

PREMIUM — OPTIONAL
• AI Coach chat, Guided Coach, and a natural-language program builder
• Readiness trends (7–90 days)
• Advanced analytics
• Day-12 recap during the 14-day free trial
• $5.99/month or $49.99/year, each with a 14-day free trial

READINESS
Connect Apple Health when you want sleep, HRV, and resting heart rate included. Scores are computed on your iPhone. They are general fitness guidance, not medical advice.

LOCAL-FIRST
Carbide is local-first. Workouts are stored on your iPhone. Sign-in is optional, and no account is required to log. If you use optional Premium AI, the app may send workout context, such as exercise names and session structure, to generate a suggestion. You review every suggestion before it changes your plan. Subscriptions are managed by Apple. Restore anytime in Settings.

Whether you are chasing hypertrophy, strength, or consistency, Carbide keeps logging free.

SUBSCRIPTIONS
Premium is an auto-renewable subscription at $5.99/month or $49.99/year, each with a 14-day free trial. Payment is charged to your Apple ID. The subscription renews unless you cancel at least 24 hours before the end of the current period. Manage it in iOS Settings or in More → Subscription.

Privacy Policy: https://cianfrocco4.github.io/FitLog/privacy-policy.html
Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

---

## Pricing (United States)

Live App Store Premium is monthly and annual only. Do not add a one-time unlock product or price to App Store Connect copy, the paywall screenshots, or this description.

| Tier | Product ID | Type | US price |
| --- | --- | --- | --- |
| Premium Monthly | `workoutlogai_premium_monthly` | Auto-renewable, 14-day free trial | **$5.99**/month |
| Premium Annual | `workoutlogai_premium_annual` | Auto-renewable, 14-day free trial | **$49.99**/year |

Product IDs stay the live SKUs. This rebrand does not create a new subscription.

Free tier: logging, today's readiness, full workout history, and CSV workout export. Optional Premium is $5.99/month or $49.99/year with a 14-day free trial.

---

## Issue #63 privacy-claims hold

Do not make App Store privacy-label claims in the name, subtitle, promotional text, description, What’s New, screenshots, or the public landing page until [issue #63](https://github.com/cianfrocco4/FitLog/issues/63) is resolved and the live nutrition label is verified.

Allowed:

- local-first
- workouts stored on your iPhone
- optional sign-in
- no account required to log

Not allowed in this copy:

- “zero data linked”
- “collects nothing”
- “nothing leaves your phone”
- “100% private”
- Any claim about the App Store privacy nutrition label (“Data Not Collected”, “Data Not Linked to You”, “Data Linked to You”)

Optional Premium AI can send workout context to generate a suggestion. The description says so. Do not delete that sentence to make the listing sound more private.

---

## URLs

Canonical App Store URL. Use the permanent slug-free link. The App Store ID `6759616774` does not change when the listing name becomes Carbide. Do not use the `workout-log-ai` slug, and do not invent a `carbide` slug.

```
https://apps.apple.com/app/id6759616774
```

Support URL:

```
https://cianfrocco4.github.io/FitLog/support.html
```

Marketing URL (GitHub Pages, no custom domain):

```
https://cianfrocco4.github.io/FitLog/
```

Privacy Policy URL (App Information):

```
https://cianfrocco4.github.io/FitLog/privacy-policy.html
```

Terms of Use (EULA). This app uses Apple’s Standard Licensed Application EULA. The URL is already in the description block above.

```
https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

Optional first-party Terms page: `https://cianfrocco4.github.io/FitLog/terms-of-use.html`. In-app Terms of Use still opens Apple’s standard EULA.

Support, privacy, and terms pages are on the same GitHub Pages site and are titled Carbide (formerly Workout Log AI). The landing page is `docs/index.html`.

---

## Live — 1.0.1 (build 201)

`1.0.1` cleared App Review on Dec 18 and is live as **Workout Log AI**. Recorded here so the shipped listing stays in the repo. Use the Carbide fields above for **1.4**.

| Field | Paste value on the live 1.0.1 listing |
| --- | --- |
| Name | `Workout Log AI` |
| Subtitle | `Strength, HRV & readiness` |
| Keywords | `hypertrophy,periodization,lifting,timer,gym,training,recovery,sleep,coach,program,overload,rest,reps` |

## What’s new (release notes) – 1.0.1

```
Workout Log AI 1.0.1

• Delete your account from Settings
• More reliable exercise form-guide videos
• Clearer first-run setup and Home tour
• Accessibility and Guided Coach polish
```

---

## What’s new (release notes) – 1.1

Staged draft for marketing version **1.1** only. `scripts/asc-release` selects this block when the marketing version is `1.1`, the `1.0.1` block when the marketing version is `1.0.1`, the `1.3` block when the marketing version is `1.3`, and the `1.4` block when the marketing version is `1.4`.

```
Carbide 1.1

Workout Log AI is now Carbide.

• Dark machined design and a hexagonal daily readiness gauge
• Personal-record share cards
• Log every set for free, with no account required
• Optional Premium: $5.99/month or $49.99/year, with a 14-day free trial
```

---

## What’s new (release notes) – 1.3

Staged draft for marketing version **1.3** only. `scripts/asc-release` selects this block when the marketing version is `1.3`.

```
Carbide 1.3

A clearer dark-mode interface, smarter training tools, and a more transparent Premium trial.

• Refreshed dark-mode screens across Home, Workout, History, Progress, and Coach
• Double progression that respects your equipment and load increments
• Muscle-recovery guardrails before you stack another hard session
• One-tap reschedule when you miss a planned day
• Guided Coach reliability and flow improvements
• Day-12 trial recap so you can review Premium before the 14-day trial ends
• Free CSV workout export from History and More

Logging, today's readiness, full history, and CSV export stay free. Optional Premium is $5.99/month or $49.99/year, with a 14-day free trial.
```

---

## What’s new (release notes) – 1.4

Staged draft for marketing version **1.4** only. `scripts/asc-release` selects this block when the marketing version is `1.4`.

```
Carbide 1.4

New ways to train around limitations, bring your history with you, and protect your data.

• Persistent Injury & Limitation Profile with safer exercise swaps and training guardrails
• Import workout history from more popular workout app CSVs, with preview and 1-tap undo
• Consistency Lock pauses your streak and holds progression during travel or recovery
• Local JSON snapshots and recovery tools to restore your data
• Privacy and polish improvements

Training guidance in Carbide is general fitness guidance, not medical advice.
```

---

## App Review notes (paste into ASC)

Paste into App Review Information → Notes for the **1.4** submission. Sign in with Apple is optional. Delete Account and Erase all app data live on **More → Account**, matching the current More layout.

```
Carbide — Review Notes (1.3)

AUTHENTICATION
Sign in with Apple is optional. Tap "Continue without signing in" to use the app locally. No account is required to log.

ACCOUNT DELETION (Guideline 5.1.1(v))
- Sign in with Apple → More → Account → Delete Account.
- Confirm the Delete Account alert. This permanently deletes the in-app account and all local user data, then returns to the sign-in screen.
- Users who skipped sign-in: More → Account → Erase all app data.
- Sign Out does not delete workouts. Delete Account does.
- App Store subscriptions are not canceled by Delete Account; manage them in iOS Settings.
- No demo password. Use Sign in with Apple on the review device, then delete that account.

FREE LOGGING
- Home → start a workout → log sets → finish workout. Logging works offline.
- History shows completed sessions and full workout history.
- History or More → Export Workouts (CSV) shares a free CSV of logged workouts.
- Rest timer with local notifications and Live Activity.
- Today's readiness score on Home; optional Connect Apple Health. General fitness guidance, not medical advice.

GUIDED COACH
- Plan → Program → Guided Coach walks through goals, schedule, equipment, and a program preview.
- Guided Coach and AI Coach chat are Premium. Start the 14-day free trial from the paywall to review them, or use templates without Premium.

PREMIUM / 14-DAY TRIAL PAYWALL
- Auto-renewable: workoutlogai_premium_monthly ($5.99/month) and workoutlogai_premium_annual ($49.99/year), each with a 14-day free trial. Attach both products to this version.
- Paywall: More → Subscription → Upgrade to Premium.
- Trial-eligible accounts see Start 14-day free trial, 14-day free trial — cancel anytime, and a Day-12 reminder before charge.
- Title, length, and price appear on the store view. Restore purchases is visible on that screen.
- Terms of Use (Apple Standard EULA) and Privacy Policy are on the paywall, More → Subscription, and More → Legal & Support.
- Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
- Privacy Policy: https://cianfrocco4.github.io/FitLog/privacy-policy.html
- Comp path: More → Subscription → copy App User ID → RevenueCat promotional entitlement → Restore / Refresh

NO DEMO ACCOUNT REQUIRED.
```

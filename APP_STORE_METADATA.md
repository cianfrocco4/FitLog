# App Store Connect – copy & paste

**v1.1 (Carbide rebrand) is staged in this file. Do not paste it onto the version in review.**

`1.0.1` (build 201) remains in review as **Workout Log AI**. Leave that version’s name, subtitle, keywords, description, and What’s New as submitted. The `1.0.1` What’s New block below is unchanged so `scripts/asc-release` still reads it when the marketing version is `1.0.1`. Paste the Carbide fields only when the **1.1** version is open.

Character limits are Apple’s. Counts below are Unicode scalar values inside each paste value (spaces and commas included, no trailing newline).

Screenshot storyboard for this version: [docs/V1_1_SCREENSHOT_PLAN.md](docs/V1_1_SCREENSHOT_PLAN.md).

---

## v1.1 name, subtitle, keywords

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

Updates anytime without a new binary. **139 characters.** For the 1.1 version only.

```
Now Carbide — the free iPhone lifting log, formerly Workout Log AI. Daily readiness from sleep, HRV, and RHR. Optional Premium AI coaching.
```

---

## Description (max **4000** characters)

Copy into App Store Connect → **Description** on the **1.1** version only. Do not replace the description on `1.0.1` while it is in review.

```
Carbide is the iPhone workout log formerly called Workout Log AI. Log every set, see today's readiness, and add Premium only when you want AI coaching and deeper analytics.

FREE — ALWAYS
• Log workouts with a rest timer and Live Activity
• Plan sessions from templates or build your own
• Today's readiness score from training load, plus sleep, HRV, and resting heart rate if you connect Apple Health
• Home Screen widget with a quick-log shortcut
• Custom exercises and 14-day history
• No account required to log

PREMIUM — OPTIONAL
• AI Coach chat and a natural-language program builder
• Readiness trends (7–90 days)
• Advanced analytics, unlimited history, and export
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

Live App Store Premium is monthly and annual only. There is no lifetime tier on the live listing. Do not add `workoutlogai_premium_lifetime` or a $99.99 price to App Store Connect copy, the paywall screenshots, or this description.

| Tier | Product ID | Type | US price |
| --- | --- | --- | --- |
| Premium Monthly | `workoutlogai_premium_monthly` | Auto-renewable, 14-day free trial | **$5.99**/month |
| Premium Annual | `workoutlogai_premium_annual` | Auto-renewable, 14-day free trial | **$49.99**/year |

Product IDs stay the live SKUs. This rebrand does not create a new subscription.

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

## In review — 1.0.1 (build 201)

Do not paste the v1.1 fields over this version. Recorded here so the in-review listing is still in the repo.

| Field | Paste value on the version in review |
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

Staged draft for marketing version **1.1** only. `scripts/asc-release` selects this block when the marketing version is `1.1`, and the `1.0.1` block when the marketing version is `1.0.1`.

```
Carbide 1.1

Workout Log AI is now Carbide.

• Dark machined design and a hexagonal daily readiness gauge
• Personal-record share cards
• Log every set for free, with no account required
• Optional Premium: $5.99/month or $49.99/year, with a 14-day free trial
```

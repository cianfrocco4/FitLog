# App Store Connect – copy & paste

Replace placeholders (`YOUR_EMAIL`, your GitHub username) where noted. **Character limits** are enforced by Apple.

App name (unchanged): **Workout Log AI** (14 characters). Apple indexes the name, subtitle, and keyword field together, so none of `workout`, `log`, or `ai` is repeated below, and no word appears in both the subtitle and the keyword field.

| Field | Limit | Characters | Paste value |
| --- | ---: | ---: | --- |
| Name | 30 | 14 | `Workout Log AI` |
| Subtitle | 30 | 25 | `Strength, HRV & readiness` |
| Keywords | 100 | 100 | `hypertrophy,periodization,lifting,timer,gym,training,recovery,sleep,coach,program,overload,rest,reps` |

Counts are the characters inside each paste value (spaces and commas included, no trailing newline).

---

## Subtitle (max **30** characters)

**Recommended (25 characters):**
```
Strength, HRV & readiness
```

Indexed words: `strength`, `HRV`, `readiness`.

---

## Keywords (max **100** characters total)

Comma-separated, **no spaces** after commas. Don’t repeat words from the app **name** (“Workout Log AI”) or the subtitle above.

**Recommended string (100 characters):**
```
hypertrophy,periodization,lifting,timer,gym,training,recovery,sleep,coach,program,overload,rest,reps
```

Indexed words: `hypertrophy`, `periodization`, `lifting`, `timer`, `gym`, `training`, `recovery`, `sleep`, `coach`, `program`, `overload`, `rest`, `reps`. `rest` plus `timer` covers rest-timer searches. `training` and `overload` cover strength-training and progressive-overload searches without repeating `strength` from the subtitle.

---

## Promotional text (optional, max **170** characters)

Updates anytime without a new binary. Example:
```
Train smarter with readiness scores from Apple Health, home screen widgets, and optional Premium AI coaching—logging stays free.
```

---

## Description (max **4000** characters)

Copy below into App Store Connect → **Description**.

```
Workout Log AI helps you train with intention: log every set, see today's readiness, and upgrade to Premium for AI coaching and deeper analytics.

FREE — ALWAYS
• Log workouts with rest timer and Live Activity
• Plan sessions from templates or build your own
• Today's Readiness Score (training load + optional Apple Health)
• Home screen widget with quick-log shortcut
• Custom exercises and 14-day history

PREMIUM
• AI Coach chat and natural-language program builder
• Readiness trends (7–90 days)
• Advanced analytics, unlimited history, and export

READINESS
Connect Apple Health when you're ready for sleep, HRV, and resting heart rate inputs. Scores are computed on device and are general fitness guidance—not medical advice.

PRIVACY-FIRST
Workouts stay on your iPhone with SwiftData. Sign in with Apple is optional. Subscriptions are managed by Apple; restore anytime in Settings.

Whether you're chasing hypertrophy, strength, or consistency, Workout Log AI keeps logging free and puts smarter coaching one upgrade away.

SUBSCRIPTIONS
Premium is an auto-renewable subscription (monthly and annual) with an optional 14-day free trial. Payment is charged to your Apple ID. Subscriptions renew unless cancelled at least 24 hours before the end of the period. Manage in iOS Settings or More → Subscription.

Privacy Policy: https://cianfrocco4.github.io/FitLog/privacy-policy.html
Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

---

## Pricing (United States)

US list prices match `Configuration.storekit` (`displayPrice`). Use these amounts in App Store Connect.

| Tier | Product ID | Type | US price |
| --- | --- | --- | --- |
| Premium Monthly | `workoutlogai_premium_monthly` | Auto-renewable, 14-day free trial | **$5.99**/month |
| Premium Annual | `workoutlogai_premium_annual` | Auto-renewable, 14-day free trial | **$49.99**/year |
| Premium Lifetime | `workoutlogai_premium_lifetime` | Non-consumable | **$99.99** |

Lifetime is optional. The in-app paywall lists monthly and annual only. Submit `workoutlogai_premium_lifetime` at **$99.99** only when that non-consumable exists in App Store Connect and is attached to the version.

---

## Support URL

Apple needs a **web page** (not only `mailto:`). Options:

1. **Host `docs/support.html`** the same way as your privacy policy (e.g. GitHub Pages from `/docs`):  
   `https://YOUR_USERNAME.github.io/FitLog/support.html`

2. **GitHub repo** (if you’re okay with it):  
   `https://github.com/cianfrocco4/FitLog` — acceptable as support for many indie apps, but a dedicated support page looks more professional.

**Before publishing:** Edit `docs/support.html` and set your real support email.

---

## Terms of Use (EULA) — required for subscriptions (Guideline 3.1.2(c))

This app uses **Apple’s Standard Licensed Application EULA** (do not upload a custom EULA in App Store Connect unless you wrote one).

Paste this URL into the **App Description** (already included in the Description block above):

```
https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Privacy Policy URL** (App Information):

```
https://cianfrocco4.github.io/FitLog/privacy-policy.html
```

Optional first-party Terms page (GitHub Pages): `https://cianfrocco4.github.io/FitLog/terms-of-use.html` — in-app Terms of Use still opens Apple’s standard EULA.

---

## Marketing URL (optional)

Same as Support, your personal site, or GitHub repo.

---

## What’s new (release notes) – 1.0.1

```
Workout Log AI 1.0.1

• Delete your account from Settings
• More reliable exercise form-guide videos
• Clearer first-run setup and Home tour
• Accessibility and Guided Coach polish
```

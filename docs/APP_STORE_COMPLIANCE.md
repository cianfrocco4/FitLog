# App Store Connect — Privacy, Compliance & Review Notes

Use this when filling out App Store Connect questionnaires for **Workout Log AI**.

---

## Privacy Nutrition Labels (detailed)

### Tracking
**Does this app track users?** → **No**

### Data collection summary

Declare these five types as **Collected** and **Linked to You**. Do **not** declare Email Address, Name, or Photos or Videos: those stay on-device and are Data Not Collected.

| Category | Collected | Linked to identity | Used for tracking | Purpose |
|----------|-----------|-------------------|-------------------|---------|
| User ID | Yes (RevenueCat App User ID; Sign in with Apple `credential.user` when signed in) | Yes | No | App Functionality |
| Purchase History | Yes | Yes | No | App Functionality, Analytics |
| Fitness | Yes (optional AI / cloud fallback) | Yes | No | App Functionality |
| Health | Yes (optional cloud-fallback readiness summaries) | Yes | No | App Functionality |
| Other User Content | Yes (optional AI coach chat and program notes) | Yes | No | App Functionality |
| Product Interaction | Yes (anonymous daily paywall funnel counts) | No | No | Analytics |

Operator click-path: [SHIP_CHECKLIST.md](SHIP_CHECKLIST.md) §3.4.

### User ID — detail
- Sign in with Apple is optional. When signed in, `credential.user` is passed to `Purchases.shared.logIn` and used as the RevenueCat App User ID.
- Unsigned-in users keep RevenueCat’s anonymous `$RCAnonymousID`.
- AI chat requests attach `X-FitLog-RC-User` with that App User ID. The Render proxy HMAC-hashes it for per-subscriber fair-use quotas.
- Email and name from Sign in with Apple stay in on-device `@AppStorage` and are not sent to RevenueCat, the proxy, OpenAI, or iCloud.

### Purchases — detail
- Auto-renewable subscriptions and optional lifetime unlock via RevenueCat / StoreKit
- Managed by Apple; restore available in-app
- Purchase History is Linked because signed-in users use `credential.user` as their RevenueCat App User ID
- Purposes follow RevenueCat’s Apple App Privacy guide: App Functionality and Analytics

### Fitness — detail
- Workout sessions, sets, reps, weight, programs, and history are stored on device (SwiftData with `cloudKitDatabase: .none`)
- When Premium AI Coach, program generation, or cloud fallback runs, a workout/training snapshot and coach chat history are sent to the Render AI proxy → OpenAI with `X-FitLog-RC-User`

### Health — detail
- **Readiness reads (optional):** sleep analysis, HRV (SDNN), resting heart rate — scores computed on device
- Raw Apple Health records stay on device
- On cloud fallback, an Apple Health-derived readiness score and summary text (which can reference HRV/sleep signals) are sent to the Render AI proxy → OpenAI with `X-FitLog-RC-User`
- Apple Health workout write **only when user enables** sync

### Other User Content — detail
- Free-text coach chat messages and program notes (`limitationsNotes`, `additionalNotes`, `priorityMusclesOrLiftsNotes`, `recoveryContextNotes`) are sent to the Render AI proxy → OpenAI with `X-FitLog-RC-User`
- Linked for signed-in users because that header carries the Sign in with Apple user identifier as the RevenueCat App User ID
- MuscleWiki form guide requests send mapped exercise names with no user header

### Product Interaction — detail
- Once a day the app may send anonymous daily totals of Premium paywall events to the Render proxy (`POST /v1/funnel-counts`)
- Payload is a UTC day, coarse app version, and allowlisted counts only
- No user id, RevenueCat App User ID, device id, App Attest key, install id, receipt, or sub-day timestamp
- Totals are not linked to identity and are not used for tracking

### Data Not Collected (on-device only)
- **Email Address** and **Name:** stored only in on-device `@AppStorage`, shown only in local UI
- **Photos or Videos:** progress photos selected via `PhotosPicker` and saved only under local `ProgressPhotos/`; share cards use the system share sheet
- **Diagnostics / Search History:** no crash/perf SDK or MetricKit

---

## Age rating (expected answers)

| Question | Answer |
|----------|--------|
| Unrestricted web access | No |
| User-generated content broadly shared | No |
| Made for Kids | No |
| Gambling | No |
| Violence | None |
| Mature/suggestive themes | None |

**Expected result:** 4+

---

## Export compliance

| Question | Answer |
|----------|--------|
| Is your app exempt from encryption registration? | Yes |
| Uses only standard HTTPS/TLS? | Yes |
| Info.plist flag | `ITSAppUsesNonExemptEncryption = false` |

In App Store Connect upload dialog: **No** for non-exempt encryption (or use exemption documentation).

---

## Sign in with Apple

- Sign in is **optional**
- No other third-party login providers
- Compliant with Apple guidelines for optional authentication

---

## Account deletion (Guideline 5.1.1(v))

Sign in with Apple users can **permanently delete** their account in-app. This is not a temporary deactivation and does not require email or customer service.

- **Path:** More → **Account** → **Delete Account**
- Confirm the **Delete Account** alert. The app erases Sign in with Apple details stored locally, all local user data, and RevenueCat identity, then returns to the sign-in screen.
- **Sign Out** does not delete workouts. **Delete Account** does.
- App Store subscriptions are billed by Apple and are **not** canceled by Delete Account; manage them in iOS Settings.
- Users who skipped sign-in use More → **Account** → **Erase all app data** (there is no cloud account).
- Hosted privacy policy: `https://cianfrocco4.github.io/FitLog/privacy-policy.html` (GitHub Pages; wait for `main` to deploy after merge)

---

## HealthKit

Declared usage strings in Info.plist:
- **Read (readiness, user-initiated):** sleep analysis, heart rate variability (SDNN), resting heart rate
- **Write (optional sync):** completed workouts, distance, active energy, heart rate

Nutrition labels should document readiness reads separately from workout logging. Readiness scoring is on-device. Cloud-fallback AI may send a readiness score and summary off device; declare that under Health, Linked, App Functionality.

---

## Subscriptions (Guideline 3.1 / 3.1.2(c))

- **Free tier:** logging, rest timer, today's readiness score, basic history, widgets, custom exercises
- **Premium:** AI features, readiness trends, advanced analytics, unlimited history, export
- In-app paywall is StoreKit **`SubscriptionStoreView`** (title, duration, price, Restore, Privacy Policy, Terms of Use)
- Additional **Terms of Use** and **Privacy Policy** links: paywall marketing content, More → Subscription, More → Legal & Support
- **Manage Subscription** in More → Subscription (active subscribers)
- Local testing: `Configuration.storekit` wired in the FitLog scheme
- **App Store metadata:** Privacy Policy URL in App Information; Apple Standard EULA URL in the App Description (see [APP_STORE_METADATA.md](../APP_STORE_METADATA.md))
- **IAP packaging:** attach monthly + annual products to the version and upload a Review Information screenshot per SKU before Submit — [APP_REVIEW_RESOLUTION.md](APP_REVIEW_RESOLUTION.md)

---

## App Review notes (paste into ASC)

```
Workout Log AI — Review Notes

AUTHENTICATION
Sign in with Apple is optional. Tap "Continue without signing in" to use the app locally.

ACCOUNT DELETION (Guideline 5.1.1(v))
- Sign in with Apple → More → Account → Delete Account.
- Confirm the Delete Account alert. This permanently deletes the in-app account and all local user data, then returns to the sign-in screen.
- Sign out does not delete workouts. Delete Account does.
- App Store subscriptions are not canceled by Delete Account; manage in iOS Settings.
- No demo password. Use Sign in with Apple on the review device, then delete that account.

CORE FUNCTIONALITY (works offline)
- Home → start a workout → log sets → finish workout
- History tab shows completed sessions (14-day range on free tier)
- Rest timer with local notifications and Live Activity

READINESS (free)
- Today's readiness score on Home; optional Connect Apple Health CTA
- Not medical advice — general fitness guidance only

PREMIUM / SUBSCRIPTIONS
- Auto-renewable: workoutlogai_premium_monthly and workoutlogai_premium_annual (14-day trial). Attached to this version.
- Paywall: More → Subscription → Upgrade to Premium (StoreKit SubscriptionStoreView).
- Title, length, and price appear on the store view. Restore purchases is visible on that screen.
- Terms of Use (Apple Standard EULA) and Privacy Policy are on the paywall, More → Subscription, and More → Legal & Support.
- Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
- Privacy Policy: https://cianfrocco4.github.io/FitLog/privacy-policy.html
- Public RevenueCat SDK key is in Info.plist (REVENUECAT_API_KEY, appl_…)
- Comp path: More → Subscription → copy App User ID → RevenueCat promotional entitlement → Restore / Refresh

OPTIONAL FEATURES
- HealthKit workout sync: More → Data & Integrations
- AI Coach / program builder / Daily Adjust / Week in review: Premium
- On Apple Intelligence devices (iOS 26+), short coaching may run on-device; otherwise cloud/heuristic fallbacks. Logging never depends on AI.

NO DEMO ACCOUNT REQUIRED.
```

---

## App Store Connect packaging (before Submit)

Complete in ASC (also tracked in [SHIP_CHECKLIST.md](SHIP_CHECKLIST.md) §3–4):

1. App Information: Privacy Policy + Support URLs (GitHub Pages `/docs`)
2. Version **Description** includes Terms of Use (EULA) URL — [APP_STORE_METADATA.md](../APP_STORE_METADATA.md)
3. Privacy Nutrition Labels: **User ID**, **Purchase History**, **Fitness**, **Health**, **Other User Content** — all Linked; Tracking = No. Do **not** declare Email Address, Name, or Photos or Videos. Match the table above.
4. Screenshots: Home+readiness, paywall, Coach, History, widget
5. Attach subscription products / IAP group to this version (Review Information screenshot on each SKU)
6. Paste **App Review notes** (section above), including the Delete Account path
7. For 5.1.1(v) resubmission: attach physical-device recording (sign in → More → Account → Delete Account → confirm) in Resolution Center and Notes — [APP_REVIEW_RESOLUTION.md](APP_REVIEW_RESOLUTION.md)
8. Select signed-off TestFlight build → Submit for Review (do not reuse rejected build 177)

## Review contact

| Field | Value |
|-------|--------|
| First name | Anthony |
| Last name | Cianfrocco |
| Phone | (your phone) |
| Email | acianfrocco@gmail.com |

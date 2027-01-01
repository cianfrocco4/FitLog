# Carbide product principles

Canonical product identity, shipped surface, and success metrics for this repository. Prefer the linked sources over copying them.

## Identity

| Field | Value | Source |
| --- | --- | --- |
| Product name | Carbide (formerly Workout Log AI) | [`AppBrand.name`](../FitLog/Core/Utilities/AppBrand.swift), [`README.md`](../README.md) |
| App Store name | Carbide: AI Workout & Gym Log | [`APP_STORE_METADATA.md`](../APP_STORE_METADATA.md) |
| Tagline | Hardened under pressure. | [`AppBrand.tagline`](../FitLog/Core/Utilities/AppBrand.swift) |
| App Store ID | `6759616774` | [`AppBrand.appStoreURL`](../FitLog/Core/Utilities/AppBrand.swift) |
| Display name | Carbide | `FitLog/Info.plist` `CFBundleDisplayName` |
| Handles | X `@carbideapp` · Instagram `@carbidegym` · Reddit `u/carbideapp` | [`docs/llms.txt`](llms.txt) |
| Website | https://cianfrocco4.github.io/FitLog/ | [`docs/llms.txt`](llms.txt) |

Internal identifiers stay **FitLog** on purpose. [`AppBrand.swift`](../FitLog/Core/Utilities/AppBrand.swift) states that the user-facing name is Carbide while the module, bundle id, and persistence keys stay FitLog:

| Identifier | Value |
| --- | --- |
| GitHub repo | `cianfrocco4/FitLog` |
| Swift module / Xcode project | `FitLog` (`FitLog.xcodeproj`, scheme `FitLog`) |
| App bundle ID | `com.acianfrocco.FitLog` |
| Live Activity bundle ID | `com.acianfrocco.FitLog.LiveActivity` |
| Widgets bundle ID | `com.acianfrocco.FitLog.Widgets` |
| App Group | `group.com.acianfrocco.FitLog.shared` |
| Test targets | `FitLogTests`, `FitLogUITests` |

Do not rename those identifiers as part of Carbide branding work.

## Audience and core use case

Carbide is an iPhone (iOS 18+) strength-training log for people chasing hypertrophy, strength, or consistency. See the App Store description in [`APP_STORE_METADATA.md`](../APP_STORE_METADATA.md).

The core loop is: log every set on device, keep a rest timer running (including Lock Screen / Dynamic Island Live Activity), see today's readiness, and add Premium only when AI coaching or deeper analytics are wanted. Logging does not require an account.

## Positioning & activation

**Positioning:** "The calmest, fastest strength log, with a coach that explains your progress."

### Competitive contrast

Differentiate from social-feed-first apps, bare-bones loggers, and apps that generate workouts for you: Carbide is calm, fast, and explains progress.

### North-star activation metric

A new user is activated when they log **3 workouts in their first 7 days**.

### Rule

Features, App Store copy, and social content should sharpen this positioning: calm, fast strength logging and a coach that explains progress.

## Apple Watch (1.7 MVP)

Carbide 1.7 ships a **companion** Apple Watch app (`FitLogWatch`) for in-session logging while a workout is already running on iPhone.

| Ships in 1.7 | Deferred to 1.8 |
| --- | --- |
| Live workout snapshot over WatchConnectivity (exercise, set X of Y, weight/reps prefill, rest end time) | HealthKit `HKWorkoutSession` started from Watch |
| Crown edits for weight and reps, **Log Set** through the same iPhone `logSet` path as the checkmark | Heart rate and workout metrics on Watch |
| Rest countdown with haptics near zero | Workout mirroring / starting a workout from Watch |
| Offline command outbox with reconnect replay | Complications and standalone Watch plans |

Logging still requires an active phone session today. The Watch does not call the network or add server-side data.

## Five-tab map

[`FitLog/MainTabView.swift`](../FitLog/MainTabView.swift) ships five tabs:

| Tab | Root view | Role |
| --- | --- | --- |
| Home | `HomeView` | Today, readiness, start/resume workout, recovery context |
| Plan | `PlanCalendarView` | Calendar, templates, splits, program builder |
| History | `HistoryView` | Session history, analytics, personal records, body measurements, progress photos, CSV export |
| Coach | `AIChatView` | Free local tips plus Premium AI Coach |
| More | `MoreTabRootView` | Library, limitations, Consistency Lock, account, subscription, data |

## Shipped feature map

Verified from [`FitLog/Features/`](../FitLog/Features/) plus the matching root views those features use.

| Area | What ships | Where it lives |
| --- | --- | --- |
| Workout logging | Sets with types `working`, `warmup`, `dropSet`, `failure`, `timed`, `amrap`, plus cardio types; supersets; per-side (unilateral) sets | `Features/ActiveWorkout/`, `Features/Logging/`, `Features/Unilateral/`, `ExerciseSetType` in `FitLog/Models.swift` |
| Rest timer + Live Activity | In-session rest timer and Lock Screen / Dynamic Island activity | `Features/ActiveWorkout/Views/WorkoutRestTimerBar.swift`, `FitLogLiveActivityExtension/` |
| Readiness | On-device score from training load; optional Apple Health sleep, HRV, and resting heart rate | `Features/Readiness/` |
| Readiness widget | Home Screen widget and quick-log deep link | `FitLogWidgets/ReadinessWidget.swift` |
| Recovery guardrails | Muscle-recovery flags and estimated recovery | `Features/Recovery/`, `Features/RecoveryGuardrails/` |
| Plan | Templates, calendar, split builder, dynamic / AI-adjacent program builder | `Features/Plan/`, `Features/SplitBuilder/`, `Features/DynamicProgram/` |
| Coach | Free rule-based local tips (`CoachLocalTipEngine`); Premium AI tries on-device Apple Foundation Models first, then cloud fallback | `Features/Coach/`, `Features/OnDeviceAI/`, [`docs/ON_DEVICE_AI.md`](ON_DEVICE_AI.md) |
| Form guides | MuscleWiki-backed exercise form guides via the proxy | `Features/FormGuide/`, [`FORM_GUIDE_SETUP.md`](../FORM_GUIDE_SETUP.md) |
| History / analytics | Session history, personal records, body measurements, progress photos, and a free 30-day strength and consistency hero chart; 3M / 1Y / All ranges, heatmap, and advanced analytics are Premium | `Features/History/`, `PersonalRecordsView`, `BodyMeasurementsView`, `ProgressPhotosView` |
| Cardio | Cardio logging, templates, and prescriptions | `Features/Cardio/` |
| Consistency Lock | Streak / lock progression | `Features/ConsistencyLock/` |
| Injury / training limitations | Limitation profile used by planning and Coach cards | `Features/InjuryLimitations/`, `Features/TrainingLimitations/` |
| Missed-day rescheduling | One-tap reschedule of a missed planned day | `Features/MissedDayReschedule/` |
| Ramp-in | Optional standalone mode: lighter suggested loads (~80–85%), RPE 6–7, and 1–2 fewer working sets for 3 or 6 sessions. Off by default, 1-tap reversible, recommend-only. Training presets, Build program (local/template and AI), and a dismissible ≥14-day inactivity offer. Saved programs keep full volume | `Features/RampIn/` |
| CSV import / export | Competitor CSV import with preview; free workout CSV export from History and More (`WorkoutCSVExportSettingsRow`). Free on-device AI Analysis Export (Markdown / JSON) lives on Data & Integrations. Data & Integrations archive / sessions CSV share path is gated by `PremiumFeature.dataExport` | `Features/DataIntegrations/`, `Features/History/Views/WorkoutCSVExportControls.swift`, `FitLog/DataAndIntegrationsView.swift` |
| Routine & program sharing | Versioned JSON and `carbide://import` share links for a routine or multi-week program, with a pre-commit preview, #165 mapping memory, and limitation flags | `Features/RoutineSharing/`, [`docs/ROUTINE_SHARING_FORMAT.md`](ROUTINE_SHARING_FORMAT.md) |
| Share cards | Summary, PR, and milestone cards | `Features/ActiveWorkout/Views/WorkoutShareCardView.swift` |
| Onboarding | First-run welcome, path choice, weekly rhythm | `Features/Onboarding/` |
| Account | Optional Sign in with Apple, Delete Account, Erase all app data | `Features/Account/` |
| Subscription | RevenueCat entitlement `premium`, StoreKit paywall | `Features/Subscription/` |

Free vs Premium split is summarized in [`README.md`](../README.md) and gated in `PremiumFeature`. CSV workout export stays free (`PremiumFeature.paywallHighlights` comment: "CSV export stays free in History and More"). Bring-your-own-AI structured analysis export is also free: it is generated on device with no AI proxy cost. Carbide's interactive Coach remains Premium.

## Pricing and tiers

Live App Store Premium, from [`docs/REVENUECAT_SETUP.md`](REVENUECAT_SETUP.md):

| Tier | Product ID | Price |
| --- | --- | --- |
| Premium Monthly | `workoutlogai_premium_monthly` | **$5.99/month**, 14-day free trial |
| Premium Annual | `workoutlogai_premium_annual` | **$49.99/year**, 14-day free trial |
| Lifetime | `workoutlogai_premium_lifetime` | Test Store and local StoreKit only. Not a live App Store product. |

The app unlocks Premium when RevenueCat reports entitlement **`premium`**. Offering **`default`** must be Current. Operator setup stays in [`docs/REVENUECAT_SETUP.md`](REVENUECAT_SETUP.md).

## Product principles

1. **Local-first.** Workouts, history, programs, body metrics, and progress photos persist on device with SwiftData (`cloudKitDatabase: .none` in [`FitLog/FitLogApp.swift`](../FitLog/FitLogApp.swift)).
2. **No account required.** Sign in with Apple is optional. Logging works signed out.
3. **Offline logging.** Core logging, rest timer, plans, and history do not need the network. Cloud AI and form guides are optional.
4. **User-approved AI changes.** Coach mutations arrive as Before → After previews and apply only after **Apply** (`CoachChatMutationActionCardView`). Guided program plans stay editable until the lifter builds them (`CoachConversationViewModel` plan preview). App Store copy: "You review every suggestion before it changes your plan."
5. **Not medical advice.** Readiness and AI surfaces show this disclaimer (`AIChatView`, paywall, on-device AI views, [`PRIVACY_POLICY.md`](../PRIVACY_POLICY.md)).

Privacy details: [`docs/SECURITY.md`](SECURITY.md) and [`PRIVACY_POLICY.md`](../PRIVACY_POLICY.md).

## Evidence and success metrics

Weekly conversion, retention, and App Store numbers come from [`docs/KPI_REPORT.md`](KPI_REPORT.md) and the **KPI report** workflow.

Unavailable data is reported as missing (`null` / `missing_sources`), never as zero. The only intentional zero is `paid_acquisition_spend`, the no-paid-spend guardrail.

## Growth Milestones

These three user-population growth milestones are Carbide's approved targets. A milestone is met when every listed target for that row is reached. Judge the numbers from [`docs/KPI_REPORT.md`](KPI_REPORT.md) and the **KPI report** workflow. Keep missing sources as missing; do not treat them as zero.

| Milestone | MAU | App Store ratings | Paid / revenue |
| --- | --- | --- | --- |
| 1 | `250` | `15+` | `5+` paid subscribers |
| 2 | `1,000` | `50+` | `$200+` MRR |
| 3 | `5,000` | — | `$1k+` MRR |

Related operator docs: [`docs/SHIP_CHECKLIST.md`](SHIP_CHECKLIST.md), [`docs/APP_STORE_COMPLIANCE.md`](APP_STORE_COMPLIANCE.md), [`docs/V1_1_SCREENSHOT_PLAN.md`](V1_1_SCREENSHOT_PLAN.md).

## Release queue rule

- Standing rule from Anthony, set Dec 29, 2026: whenever a version is finished, the next two versions must already be queued with the highest-priority work to do next.
- No version ships to the App Store unless the next two versions are already queued, with their highest-priority work scoped and assigned.
- Carbide - Chief owns this rule and reviews it in the Friday executive brief.

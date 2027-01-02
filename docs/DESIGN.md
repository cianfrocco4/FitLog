# Carbide design principles

Dark-first visual language, tokens, and UI evidence rules for this repository. Implementation sources: [`FitLog/FitlogPalette.swift`](../FitLog/FitlogPalette.swift), [`FitLog/CarbideDesignTokens.swift`](../FitLog/CarbideDesignTokens.swift), and [`FitLog/Shared/Styles/CarbideChrome.swift`](../FitLog/Shared/Styles/CarbideChrome.swift).

## Visual language

Carbide is **dark-first**. Dark mode uses the brand hexes in `FitlogPalette`. Light mode keeps the same semantic roles with darker text and accent colors so small type stays legible (`FitlogPalette` file comment).

The machined **hex** is a brand motif: `ChamferedHexagon` in `CarbideChrome.swift`, the readiness hex, and the hex-grid share-card ground described in [`docs/V1_1_SCREENSHOT_PLAN.md`](V1_1_SCREENSHOT_PLAN.md).

### Wordmark

[`AppBrand.wordmark`](../FitLog/Core/Utilities/AppBrand.swift) is the tracked caps string **`CARBIDE`**. The comment on that property says: header and share-card footer lockup only. Prose uses `AppBrand.name` (`Carbide`), not the tracked caps.

Shipped lockup: `CarbideWordmark` (hex-C asset `CarbideMark` + `AppBrand.wordmark`) appears on Home, Login, and Onboarding welcome. Share cards print `AppBrand.wordmark` in the card header and `ShareCardCopy.footerBrand` in the footer. Do not put the tracked wordmark into sentences, captions, or settings copy.

## Color tokens

Brand hexes from `FitlogPalette` (dark-mode values). Semantic roles are the dynamic `canvas` / `card` / `accent` / `success` / `caution` / `destructive` properties, which darken in light mode.

| Token | Hex | Semantic role |
| --- | --- | --- |
| `obsidian` | `#0B0F14` | Canvas (dark). Also `onBrightFill` text on bright chips in dark mode |
| `graphite` | `#151B23` | Card fill (dark) |
| `hairline` | `#26303D` | Card border / metallic hairline (dark) |
| `titanium` | `#F3F6FA` | Primary text (dark) |
| `steel` | `#8E9BAE` | Secondary text (dark) |
| `ice` | `#38BDF8` | Accent. Filled buttons pair ice with `obsidian` text |
| `emerald` | `#34D399` | Success: completed checks, peak / ready readiness |
| `amber` | `#F59E0B` | Caution / highlight: moderate readiness, PR and milestone badges |
| `coral` | `#EF4444` | Destructive: recover / deload readiness and destructive actions |

Light-mode semantic overrides in the same file: canvas `#F1F4F7`, card white, accent `#0284C7`, success `#059669`, caution `#B45309`, destructive `#B91C1C`.

Use `FitlogPalette` tokens. Do not introduce new hardcoded colors.

### Discrepancy with the screenshot plan

[`docs/V1_1_SCREENSHOT_PLAN.md`](V1_1_SCREENSHOT_PLAN.md) lists Obsidian, Graphite, Hairline, Titanium, Ice blue, and Amber with the same hexes as `FitlogPalette`. It also lists:

- **Emerald `#10B981`** for the readiness gauge and completed checks
- **Emerald text `#34D399`** for "READY TO PUSH"

`FitlogPalette.emerald` is **`#34D399`**, and `success` uses that value in dark mode. There is no `#10B981` token in `FitlogPalette`. Treat the Swift palette as the implementation source of truth. Update the screenshot plan when a capture depends on the older `#10B981` listing.

The screenshot plan table also omits `steel` and `coral`, which exist in code.

## Core surfaces

From [`CarbideChrome.swift`](../FitLog/Shared/Styles/CarbideChrome.swift) and [`HomeCardStyles.swift`](../FitLog/Features/Home/Views/HomeCardStyles.swift):

| API | Behavior |
| --- | --- |
| `carbideScreen()` | Screen canvas: `FitlogPalette.canvas` ignoring safe area |
| `carbideCardChrome(cornerRadius: 16)` | Graphite/card fill, continuous rounded rect, 1pt `cardBorder` hairline. Default radius **16pt** |
| `homeCardTier(_:)` | Home dashboard tiers: primary (ice hairline), secondary (card border), tertiary (subtle fill). All use 16pt corners and 16pt padding |
| `.carbideProminent` | Ice fill, obsidian label, 14pt continuous corners, pressed opacity 0.84 |

Prefer these surfaces over one-off card chrome.

## Layout tokens

[`FitLog/CarbideDesignTokens.swift`](../FitLog/CarbideDesignTokens.swift) is the source of truth for spacing, typography, corner radii, and tap targets. Color stays in `FitlogPalette`. Surfaces stay in `CarbideChrome`. New SwiftUI work uses these tokens. Home, Active Workout, History, and Coach use them for spacing, type, radii, and tap targets.

### `CarbideSpacing`

Locked 4-point scale. `xs`, `md`, `xl`, and `xxl` also sit on the 8-point rhythm.

| Token | Value | Role |
| --- | --- | --- |
| `xxs` | 4 | Tight inline gaps, hairline-adjacent padding |
| `xs` | 8 | Compact stacks, pill vertical padding |
| `sm` | 12 | Row vertical padding, pill horizontal padding |
| `md` | 16 | Card padding, screen horizontal margin |
| `lg` | 20 | Loose inset inside large chrome |
| `xl` | 24 | Section gap |
| `xxl` | 32 | Major block separation |
| `screenHorizontalMargin` | 16 | Leading/trailing screen inset |
| `sectionGap` | 24 | Space between stacked sections |
| `cardPadding` | 16 | Inner padding for cards and grouped containers |
| `rowVerticalPadding` | 12 | Vertical padding for list and grouped rows |
| `pillHorizontalPadding` | 12 | Horizontal padding inside numeric and status pills |
| `pillVerticalPadding` | 8 | Vertical padding inside numeric and status pills |
| `hairlineDividerHeight` | 1 | Layout hairline matching existing card chrome |
| `hairlineDividerHeight(displayScale:)` | `1 / displayScale` | True device-pixel divider |

### `CarbideTypography`

Named Dynamic Type styles. Numeric styles use tabular figures (`.monospacedDigit()`).

| Token | Style | Role |
| --- | --- | --- |
| `heroMetric` | Large title, rounded, bold, tabular | Readiness score, session volume, rest timer |
| `screenTitle` | Large title, bold | Top-of-screen title |
| `sectionHeader` | Headline | Header above a group of rows or cards |
| `rowTitle` | Body, semibold | Primary label on a list or settings row |
| `body` | Body | Default reading text |
| `caption` | Caption | Secondary supporting text |
| `tabularNumericPill` | Body, semibold, tabular | Weights, reps, timers, percentages |

View helpers: `.carbideHeroMetric()`, `.carbideScreenTitle()`, `.carbideSectionHeader()`, `.carbideRowTitle()`, `.carbideBody()`, `.carbideCaption()`, `.carbideTabularNumericPill()`.

### `CarbideRadius`

Continuous corners. Prefer `RoundedRectangle(cornerRadius:style: .continuous)` or the matching chrome helper.

| Token | Value | Role |
| --- | --- | --- |
| `badge` | 8 | Compact status and count badges |
| `input` | 12 | Text fields and compact inputs |
| `cardCompact` | 12 | Nested or dense cards |
| `button` | 14 | Filled primary buttons (`.carbideProminent`) |
| `card` | 16 | Standard cards (`carbideCardChrome` default) |
| `sheet` | 20 | Sheets and large grouped containers |
| `pill` | 20 | Numeric fallback for pill-shaped chrome. Prefer `Capsule()` for true pills |

### `CarbideHitTarget`

| Token | Value | Role |
| --- | --- | --- |
| `minimum` | 44 | Apple HIG minimum tap target, in points |

Apply `.carbideMinHitTarget()` or `.carbideTapTarget()` to the tappable content so the hit area is at least 44×44pt with `.contentShape(Rectangle())`. Put the modifier on the `Button` or `Menu` **label**, or on a view that owns the gesture. A `Button` hit-tests its label, so the same modifier on the `Button` itself can enlarge layout without enlarging the action area. Keep the button’s existing style; the hit-target helpers do not replace `.automatic`, `.plain`, `.bordered`, or `.carbideProminent`. Visual chrome may stay smaller than the hit area.

## Layout and whitespace rhythm

- Standard screen horizontal margin is **16pt** (`CarbideSpacing.screenHorizontalMargin`). Section gap is **24pt** (`CarbideSpacing.sectionGap`).
- Inside a grouped container, separate rows with hairline dividers (`FitlogPalette.cardBorder`, `CarbideSpacing.hairlineDividerHeight` or the display-scale helper). Keep the group as one card.
- Use separate cards when the groups are independent destinations or have their own chrome. Do not nest a card inside another card.
- Dark-glass toolbar, capsule, and body text stay at **4.5:1** contrast or better. Use `FitlogPalette.primaryText` / `secondaryText`, never raw `Color.gray`.
- Interactive controls keep a **44×44pt** tap target even when the drawn icon or label is smaller.

## UI standards

Follow [`.cursor/rules/02-swiftui-ui.mdc`](../.cursor/rules/02-swiftui-ui.mdc):

- SwiftUI-first, Apple HIG, `NavigationStack` / `navigationDestination`
- Dynamic Type, dark **and** light mode, all screen sizes and orientations
- VoiceOver: `accessibilityLabel`, `accessibilityHint`, and traits on interactive elements
- Stable UI-test identifiers in [`FitLog/FitLogA11yID.swift`](../FitLog/FitLogA11yID.swift)
- Rich `#Preview` blocks with light/dark and size variants
- Mid-set logging stays fast: large tap targets, previous-session context, rest timer always reachable

Simulator and device rules: [`.cursor/rules/06-swiftui-validation.mdc`](../.cursor/rules/06-swiftui-validation.mdc). Default device is **iPhone 17 Pro**.

### Interaction Standards

Standing iOS UX rules for Carbide:

1. Tapping an explicit search icon expands the field, auto-focuses it, and raises the keyboard in **1 tap**. Scrolling results dismisses the keyboard interactively. The **X** control clears the query and dismisses search and the keyboard in 1 tap.
2. Prefer plain text labels over ambiguous icons (for example **Today**, not a sun icon). Hide navigation or jump buttons when the user is already on the target so a tap always produces a visible change.
3. Secondary detail disclosures open in native half-sheets (`.medium` / `.large` detents) so hero content and primary CTAs stay put.
4. **Dark-glass toolbar and capsule text contrast.** Navigation bar, toolbar, and capsule text buttons (`Edit`, `Done`, `Today`, `Cancel`, `Save`, and siblings) use high-contrast foreground styling of at least **4.5:1**. On dark glass that is `FitlogPalette.primaryText` / crisp titanium-white; in Light Mode the same token stays crisp obsidian. Apply `carbideToolbarTextButton()` or an equivalent explicit foreground. Enabled labels never fall back to dim default gray on dark glass. Disabled labels may use `FitlogPalette.secondaryText`, and must stay readable.
5. **No orphan or stacked `•••` overflow menus.** Never render a standalone overflow button on its own row in empty vertical space, and never stack duplicate `•••` menus in adjacent hero zones. Keep one overflow beside the primary CTA, or fold leftover secondary actions into an existing menu or inline affordance.
6. **Design-token drift.** New SwiftUI lines in the FitLog app target use `FitlogPalette`, `CarbideSpacing`, `CarbideTypography`, `CarbideRadius`, and `CarbideHitTarget`. Run [`scripts/check-design-drift.sh`](../scripts/check-design-drift.sh) on the PR diff. The check inspects added lines against the merge-base, so legacy screens stay untouched until they are migrated. Widget and Live Activity targets do not compile those app tokens yet.
7. **`+` buttons and `+` menus are creation-only.** A `+` control adds or creates something. Its menu contains only creation or add actions, such as **New workout**, **Build a program**, and **New exercise**. View destinations and tab-navigation shortcuts such as Progress, Readiness, or Ask Coach stay on their own screens, tabs, or existing hero controls.
8. **Tappable status disclosures use a distinct pill and chevron.** A status that opens a detail view, such as Home readiness, renders as a compact capsule with a semantic dot, label, optional score, and trailing chevron. Do not hide that disclosure in muted inline subtitle text.
9. **One name, one entry per feature.** Each feature has one user-facing name and one primary entry screen. Labels, titles, and accessibility labels use that name everywhere. Every entry point opens the same screen directly, with no intermediate hop, delay, or second sheet.

### Active Workout Simplification

The Active Workout sheet matches Home's calm hierarchy so Set 1 is immediately loggable.

1. **One clean header.** The expanded logger shows a single compact header row: workout title, elapsed timer, one `•••` overflow, and one `Finish` control. Do not stack a second session chrome bar, and do not repeat `Finish`, `•••`, the workout title, or `Edit`. While the sheet is expanded, suppress the underlying `WorkoutPlanView` navigation bar so it cannot peek behind or sit above the sheet header. Timers and rest labels never wrap onto 2 lines: elapsed and rest text use `.lineLimit(1)`, `.fixedSize(horizontal: true, vertical: false)`, and `.monospacedDigit()`. Keep the rest countdown off Header Row 1 so `H:MM:SS` elapsed time has room to stay on one line.
2. **Set 1 + `✓` above the fold.** On a standard iPhone screen, Set 1 and the log checkmark are visible and loggable in 1 tap. Do not place coaching banners, form-video rows, stacked action pills, or expanded last-session cards between the exercise title and the logging box.
3. **Single Last-time / Target reference.** Show one compact last-session line (omit it when empty). Do not stack duplicate previous-session cards or banners.
4. **Tappable exercise title.** The exercise title opens Form Guide + History in a native half-sheet (`.medium` / `.large` detents) with a clear tap affordance such as a chevron and a 44×44pt hit target.
5. **Secondary exercise tools live in overflow.** `Swap`, `Skip`, `Repeat last`, `Warm-up`, `Superset`, `Rest`, and `Exercise options` belong in one exercise `•••` menu, sheets, or the keyboard bar rather than stacked pill rows.
6. **Single compact rest surface.** When a rest timer is active, show one unified horizontal bar directly below Header Row 1: rest countdown on the left (`Rest 1:10` at 60s or longer, otherwise `Rest 45s`) and compact `-15`, `+15`, and `Skip` on the same line. Do not park the rest pill beside the elapsed timer, and do not stack a second rest bar or a detached Skip / ±15 row. Editing an already-logged set never restarts the rest timer.
7. **Calm logging box.** The upcoming-set row keeps Set type, Prev, Weight, Reps, optional RPE/RIR, and `✓`. Steppers stay hidden until a field is focused or the row is tapped. Logged sets delete with swipe, with the existing Undo snackbar. `Drop` stays in the `Work` set-type badge menu. Do not show a timed `Add drop` prompt in the logging box or a standalone `+ Drop` row under logged sets.
8. **Timer isolation.** One-second elapsed and rest timers live in isolated leaf subviews driven by stable reference dates and `TimelineView`. Those ticks never invalidate parent sheets, scroll views, menus, or focused text fields.
9. **Concise exercise overflow.** The per-exercise `•••` menu stays at **7 items or fewer**. Deeper configuration, including Done, unilateral, plan slot, Bodyweight, Plates, Notes, and Full log, opens in a native half-sheet (`.medium` / `.large` detents).
10. **Compact logged set rows.** Logged sets are compact single-line table rows about **44pt** tall. Do not repeat a per-set `Rest: XXs` subtitle, and do not add duplicate drop-set buttons under those rows. Rest duration stays on the active rest bar and in `Notes and rest`. Tap-to-edit and swipe-to-delete keep a **44×44pt** hit target.
11. **Single bottom toast slot.** Transient workout toasts and snackbars (`Set logged [Undo]`, `Set deleted [Undo]`, PR celebrations) anchor at the bottom of the Active Workout sheet above the exercise switcher bar. They never overlay the active logger or `Sets` header. At most **one** bottom banner is visible at a time: when logging a set also earns a PR, coalesce into one compact banner such as `Set logged · New weight PR` with `Undo` preserved.

## First-run guidance

Carbide teaches the first session with Apple TipKit and a Home checklist. Tips never block logging.

1. **Configure TipKit at launch.** Call `Tips.configure` from `FitLogApp`. Show **one tip at a time**, in context. Home Start and tab tips use `.popoverTip`. Active Workout tips use inline `TipView` so Set 1, the rest bar, and Finish stay tappable.
2. **Wait for onboarding.** Tips stay hidden while the first-run sheet is open, while onboarding is incomplete, and while a post-onboarding Home sheet is still presenting.
3. **First-workout sequence.** Only while the user has **0 completed sessions**, in this order, each step gated on the previous TipKit event:
   - **Start** on the Home today card (Later in onboarding).
   - **Log Set 1** on the first inline set row in `CurrentWorkoutPullUpSheet`.
   - **Rest bar** after the first set is checked.
   - **Finish** in `ActiveWorkoutMergedHeader`.
4. **Tab tips.** The first time Home, Plan, History, Coach, or More opens, one short tip says what that tab is for. Workout-sequence tips win over tab tips.
5. **Getting started checklist.** Home shows a dismissible hairline card with 44pt rows: start the first workout, log the first set, finish a workout, try Plan / Build a program, and an optional Ramp-in item. The card hides when the required items are done or the user dismisses it. State lives in `UserPreferences` / UserDefaults, not SwiftData.
6. **Replay tips.** More → **Replay tips** resets the checklist and queues `Tips.resetDatastore()` before the next `Tips.configure`, which is the TipKit reset order.
7. **No stacking.** Tips never share the screen with the paywall, the App Store review prompt, or a toast. Active Workout still keeps a **single bottom toast slot**. `FirstRunGuidanceCoordinator` is the pure decision for that rule.
8. **Reduce Motion.** Checklist and tip presentation skip extra animation when Reduce Motion is on.

## watchOS (FitLogWatch)

The Watch companion reuses Carbide’s **dark-first** palette from `FitlogPalette` (implemented in `FitLogWatch/CarbideWatchPalette.swift` because the phone app module is not linked on watchOS).

| Token | Hex | Watch role |
| --- | --- | --- |
| `canvas` / obsidian | `#0B0F14` | Full-screen background |
| `card` / graphite | `#151B23` | Focused value chips |
| `hairline` | `#26303D` | Rings and borders |
| `titanium` | `#F3F6FA` | Primary labels and values |
| `steel` | `#8E9BAE` | Set progress, rest label |
| `ice` | `#38BDF8` | Log Set button, rest ring, focused field outline |
| `emerald` | `#34D399` | Log confirmation checkmark |

Typography: SF system styles with `.monospacedDigit()` on weight, reps, and the rest timer (`M:SS`). Exercise titles use `.lineLimit(2)` with `.minimumScaleFactor(0.75)` so long names truncate cleanly on 49mm watches.

Interaction: tap weight or reps to focus, then use the Digital Crown in unit-aware steps (5 lb / 2.5 kg, reps ±1, clamped ≥ 0). **Log Set** is a full-width prominent control. Rest uses a single countdown ring; no duplicate chrome.

## Visual evidence for UI PRs

UI pull requests need simulator screenshots, either:

1. Artifacts from [`.github/workflows/carbide-screenshots.yml`](../.github/workflows/carbide-screenshots.yml) (`workflow_dispatch`, `CaptureCarbideScreenshotsUITests`), or
2. UI-test `XCTAttachment` screenshots from `FitLogUITests` (`attachScreenshot` in [`FitLogUITests/FitLogUITestSupport.swift`](../FitLogUITests/FitLogUITestSupport.swift)).

App Store composite rules, caption holds, and slot sizes live in [`docs/V1_1_SCREENSHOT_PLAN.md`](V1_1_SCREENSHOT_PLAN.md). Journey attachments are evidence, not App Store files.

Linux cloud agents cannot boot the simulator. They must say so and rely on macOS CI / a Mac worker. See [`.cursor/skills/verify/SKILL.md`](../.cursor/skills/verify/SKILL.md).

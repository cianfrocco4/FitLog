# Carbide design principles

Dark-first visual language, tokens, and UI evidence rules for this repository. Implementation sources: [`FitLog/FitlogPalette.swift`](../FitLog/FitlogPalette.swift) and [`FitLog/Shared/Styles/CarbideChrome.swift`](../FitLog/Shared/Styles/CarbideChrome.swift).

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

## Visual evidence for UI PRs

UI pull requests need simulator screenshots, either:

1. Artifacts from [`.github/workflows/carbide-screenshots.yml`](../.github/workflows/carbide-screenshots.yml) (`workflow_dispatch`, `CaptureCarbideScreenshotsUITests`), or
2. UI-test `XCTAttachment` screenshots from `FitLogUITests` (`attachScreenshot` in [`FitLogUITests/FitLogUITestSupport.swift`](../FitLogUITests/FitLogUITestSupport.swift)).

App Store composite rules, caption holds, and slot sizes live in [`docs/V1_1_SCREENSHOT_PLAN.md`](V1_1_SCREENSHOT_PLAN.md). Journey attachments are evidence, not App Store files.

Linux cloud agents cannot boot the simulator. They must say so and rely on macOS CI / a Mac worker. See [`.cursor/skills/verify/SKILL.md`](../.cursor/skills/verify/SKILL.md).

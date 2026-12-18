# v1.1 Carbide App Store screenshots

Execution plan for the dark-mode Carbide screenshot set. Capture **after** the Carbide UI theme PR from WL - iOS is on `main`. Do not upload these frames onto `1.0.1` (build 201). That version stays in review as Workout Log AI.

This plan does not change Swift, the Xcode project, or `scripts/capture-app-store-screenshots.sh`. That script only saves Home and uses older slot names (`6.7-inch`, `6.1-inch`, iPad). It is not the v1.1 set.

Listing copy and the privacy hold: [APP_STORE_METADATA.md](../APP_STORE_METADATA.md).

Visual references (approved):

- Readiness hex and Active Workout Log: obsidian field, graphite cards, ice-blue selection, emerald gauge reading **88 · READY TO PUSH**.
- PR share card: gold **NEW PR** hex pill, **245 LB × 5**, hex-grid ground, metallic hex-C with **CARBIDE**.

## When to run

1. The Carbide UI theme PR is merged. Tokens in the app match the table below. If a token changed, update this doc before shooting.
2. You are on a Mac with Xcode and the simulators listed under [Sizes](#sizes).
3. The binary you install is that theme build. A pre-Carbide capture cannot be recolored in post.
4. Attach the finished PNGs to the **1.1** version only.

## Design tokens

| Token | Hex | Use on the frame |
| --- | --- | --- |
| Obsidian | `#0B0F14` | Canvas, caption band, screen background |
| Graphite card | `#151B23` | Cards inside the UI |
| Hairline | `#26303D` | Borders, device bezel |
| Titanium | `#F3F6FA` | Caption and primary UI text |
| Ice blue | `#38BDF8` | Selected set, primary button, edge glow |
| Emerald | `#10B981` | Readiness gauge, completed checks |
| Emerald text | `#34D399` | “READY TO PUSH”, readiness number on the share card |
| Amber | `#F59E0B` | NEW PR hex pill |

Muted secondary text inside the UI stays a slate that clears 4.5:1 on `#151B23`. Captions are `#F3F6FA` on `#0B0F14` (about 17:1).

## Sizes

Shoot each of the six frames at each size. 18 PNGs. Do not scale a smaller capture up to fill a larger slot.

| ASC slot | Pixels (portrait) | Simulator |
| --- | --- | --- |
| 6.9" | `1320×2868` | iPhone 16 Pro Max (or a newer Pro Max whose screenshot is exactly 1320×2868) |
| 6.7" | `1290×2796` | iPhone 15 Pro Max or iPhone 14 Pro Max |
| 6.5" | `1284×2778` | iPhone 14 Plus, iPhone 13 Pro Max, or iPhone 12 Pro Max |

Confirm with `sips` after every file. Portrait only.

iPad: `TARGETED_DEVICE_FAMILY` still includes iPad, so the 13-inch slot still needs a dark Carbide set later. Repeat these six frames at the native 13-inch iPad Pro pixel size. Do not upscale an iPhone PNG, and do not hold the iPhone set for iPad. Do not upload iPad frames that still show the pre-Carbide UI.

## Caption rules

Burn the caption into the PNG. App Store Connect’s separate caption field is not a substitute: the image itself has to read correctly.

- One caption per frame, copied exactly from the [storyboard](#storyboard). No emoji, no extra line of marketing.
- `#F3F6FA` on a solid `#0B0F14` band. No hex-grid, photo, or gauge behind the glyphs.
- Semibold SF Pro / system font. Size at least 4.8% of the canvas width (64px at 1320, 62px at 1290, 62px at 1284).
- At most two lines. Horizontal inset at least 8% of the width. Centered.
- The caption sits **outside** the device, in the top band (about 20% of the canvas height), with at least 48px of `#0B0F14` between the text and the device.
- The device shot is scaled uniformly (no stretch), centered, width about 78% of the canvas. Status bar inside the device stays **9:41**, full battery, full Wi-Fi.
- Do not cover the hex gauge, the set table, the price, or the PR figures with the caption.
- After export, OCR must return the caption string. If Live Text drops a word, increase the type size. Do not rewrite the caption to satisfy OCR.

## Issue #63 privacy hold

[Issue #63](https://github.com/cianfrocco4/FitLog/issues/63) is open. The live nutrition label is not cleared for privacy-led claims.

Frame 4’s caption is the only privacy line, and it is exact: **Your workouts stay on your iPhone.**

Do not add, on the image or in an ASC caption field:

- “zero data linked”
- “collects nothing”
- “nothing leaves your phone”
- “100% private”
- Any nutrition-label wording (“Data Not Collected”, “Data Not Linked to You”, “Data Linked to You”)

Allowed nearby UI copy, if it is already on the screen: local-first, workouts stored on your iPhone, optional sign-in, no account required to log.

## Pricing hold

Frame 6 shows live prices only:

- **$5.99/month**
- **$49.99/year**
- **14-day free trial** on each

No lifetime row, no `$99.99`, and the word “lifetime” does not appear on the image. If the captured paywall shows a lifetime product or a DEBUG “Configure RevenueCat” line, do not upload it. Recapture from the shipping subscription screen (`SubscriptionStoreView`: monthly and annual only).

## Storyboard

Demo figures match the approved references. Set them in the app (log the sets, finish the session, or adjust Health samples). Do not paint numbers onto the PNG.

| # | File slug | Caption | What is on the device |
| --- | --- | --- | --- |
| 1 | `01-active-workout` | Log every set. Free, no account needed. | Active Workout Log. **Upper Push**, timer pill **01:45**. Barbell Bench Press: set 1 **225 lb × 5**, set 2 **235 lb × 5**, set 3 **245 lb × 5** with the ice-blue `#38BDF8` row and emerald checks. Footer **Rest Timer 01:45**. |
| 2 | `02-readiness` | Today's readiness from sleep, HRV & RHR. | Today / Readiness. Tracked-out **CARBIDE** and the hex-C. Emerald hex **88** and **READY TO PUSH**. Cards: HRV **74 ms**, Sleep **7h 48m**, RHR **51 bpm**. Ice-blue **Start Workout**. |
| 3 | `03-ai-coach` | AI that suggests, you decide. | A coach suggestion the lifter can review, edit, or ignore. Example line already in the product: Upper Push, push +5 lb on bench. The plan must not look auto-applied. No error state, no “AI unconfigured” debug copy. |
| 4 | `04-history` | Your workouts stay on your iPhone. | History list of this lifter’s sessions on the phone. No social feed, no cloud-sync badge, no nutrition-label claim. See the privacy hold above. |
| 5 | `05-pr-card` | Track every PR. Share the milestone. | The in-app share card: gold **NEW PR** hex pill, **BARBELL BENCH PRESS**, **245 LB × 5**, ice-blue hairline, **14,820 LB VOLUME · 52 MIN · READINESS 88** (88 in emerald), hex-grid ground, metallic hex-C and **CARBIDE**. |
| 6 | `06-free-and-premium` | Keep logging free. Add AI when you want. | Logging stays free. Premium is optional: **$5.99/month** or **$49.99/year**, each with a 14-day free trial. No lifetime product. |

Output path:

```text
AppStoreScreenshots/v1.1/<slot>/<slug>.png
```

`<slot>` is `6.9-inch`, `6.7-inch`, or `6.5-inch`. Do not commit the PNGs until the theme build is what they show.

## Capture

Bundle ID: `com.acianfrocco.FitLog`.

Premium UI-test unlock and persona seeding are DEBUG-only. Use a Debug simulator build for frames 1–5. Frame 6 still has to show the shipping prices with no debug chrome. If Debug shows “Configure RevenueCat”, shoot frame 6 from a Release simulator build pointed at the local StoreKit configuration, and confirm lifetime is absent.

### 1. Boot, dark mode, clean status bar

```bash
# Name must match the slot: "iPhone 16 Pro Max", "iPhone 15 Pro Max", or "iPhone 14 Plus".
DEVICE="iPhone 16 Pro Max"
UDID=$(xcrun simctl list devices available | grep "$DEVICE (" | head -1 | sed -E 's/.*\(([A-F0-9-]+)\).*/\1/')
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl ui "$UDID" appearance dark
xcrun simctl status_bar "$UDID" override \
  --time "9:41" \
  --batteryState charged \
  --batteryLevel 100 \
  --wifiBars 3 \
  --cellularMode active \
  --cellularBars 4
```

### 2. Install the theme build and seed a lifter

Build the Carbide theme scheme for the simulator (Debug, code signing off for local capture). Install `FitLog.app`, then launch with the UI-test flags. Those flags are ignored by a normal App Store install; they only affect this process.

`premiumLifter` has history and an active Premium entitlement in DEBUG. `returningFree` is the fallback for frame 4 if you want the free History list. `-fitlog-skip-onboarding` skips the first-run tour. `-fitlog-ui-reset-store` wipes the store on that launch so the persona seed is the only data.

```bash
xcrun simctl terminate "$UDID" com.acianfrocco.FitLog 2>/dev/null || true
xcrun simctl launch "$UDID" com.acianfrocco.FitLog \
  -fitlog-ui-testing \
  -fitlog-skip-onboarding \
  -fitlog-ui-reset-store \
  -fitlog-ui-persona premiumLifter
```

`fitlog://uitest/tab/{home|plan|history|coach|more}` switches tabs only while `-fitlog-ui-testing` is set. Production ignores those URLs (`FitLog/MainTabView.swift`).

```bash
xcrun simctl openurl "$UDID" "fitlog://uitest/tab/history"
xcrun simctl openurl "$UDID" "fitlog://uitest/tab/coach"
xcrun simctl openurl "$UDID" "fitlog://readiness"
xcrun simctl openurl "$UDID" "fitlog://uitest/tab/more"
```

### 3. Shoot the raw device, then composite

Raw capture (status bar already overridden):

```bash
xcrun simctl io "$UDID" screenshot "raw/02-readiness.png"
sips -g pixelWidth -g pixelHeight "raw/02-readiness.png"
```

The raw file must already be the slot size (1320×2868, 1290×2796, or 1284×2778). If it is not, you booted the wrong simulator. Do not resize it to fake the slot.

Per frame, before the raw shot:

1. **Active workout.** Start Upper Push (or a push session that includes Barbell Bench Press). Log 225×5, 235×5, and 245×5. Leave the rest timer at 01:45 with set 3 selected. Shoot when the ice-blue row and **Rest Timer 01:45** are both on screen.
2. **Readiness.** Open Home or `fitlog://readiness`, whichever shows the hex gauge after the theme PR. Health samples on this simulator should produce **88**, **READY TO PUSH**, HRV **74 ms**, sleep **7h 48m**, RHR **51 bpm**. If they do not, fix the samples and shoot again. Do not typeset the score in the composite.
3. **AI Coach.** `fitlog://uitest/tab/coach` with `premiumLifter`. Stay on a suggestion the lifter still has to accept or edit. Skip any unconfigured or error state.
4. **History.** `fitlog://uitest/tab/history`. Session rows visible. No privacy slogan other than the burned-in caption.
5. **PR card.** Finish the bench session so the share card is on screen with **NEW PR**, **245 LB × 5**, volume **14,820 LB**, **52 MIN**, and readiness **88**. If the summary totals differ, adjust the session until they match. Do not composite a fake card over a different screen.
6. **Free + Premium.** More → Subscription, or the paywall. **$5.99/month**, **$49.99/year**, 14-day trial, no lifetime row, no debug banner.

Composite each raw PNG with the caption. Run this on the Mac (AppKit). It writes an exact-pixel canvas, draws the caption in the top band, and places the screenshot uniformly below it. Save as `/tmp/carbide-frame.swift` (not into the Xcode project) and run once per file.

```bash
swift /tmp/carbide-frame.swift \
  raw/02-readiness.png \
  AppStoreScreenshots/v1.1/6.9-inch/02-readiness.png \
  1320 2868 \
  "Today's readiness from sleep, HRV & RHR."
```

```swift
import AppKit

let args = CommandLine.arguments
precondition(args.count == 6, "usage: input output width height caption")
let input = URL(fileURLWithPath: args[1])
let output = URL(fileURLWithPath: args[2])
let width = Int(args[3])!
let height = Int(args[4])!
let caption = args[5]

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: width,
    pixelsHigh: height,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let canvas = NSRect(x: 0, y: 0, width: width, height: height)
NSColor(srgbRed: 0x0B/255, green: 0x0F/255, blue: 0x14/255, alpha: 1).setFill()
canvas.fill()

let shot = NSImage(contentsOf: input)!
let band = (CGFloat(height) * 0.20).rounded()
let side = (CGFloat(width) * 0.11).rounded()
let bottom = (CGFloat(height) * 0.045).rounded()
let availW = CGFloat(width) - side * 2
let availH = CGFloat(height) - band - bottom
let scale = min(availW / shot.size.width, availH / shot.size.height)
let dw = (shot.size.width * scale).rounded()
let dh = (shot.size.height * scale).rounded()
let dx = ((CGFloat(width) - dw) / 2).rounded()
shot.draw(in: NSRect(x: dx, y: bottom, width: dw, height: dh))

let style = NSMutableParagraphStyle()
style.alignment = .center
let fontSize = (CGFloat(width) * 0.048).rounded()
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: fontSize, weight: .semibold),
    .foregroundColor: NSColor(srgbRed: 0xF3/255, green: 0xF6/255, blue: 0xFA/255, alpha: 1),
    .paragraphStyle: style
]
let textRect = NSRect(x: CGFloat(width) * 0.08, y: CGFloat(height) - band + 36, width: CGFloat(width) * 0.84, height: band - 72)
(caption as NSString).draw(in: textRect, withAttributes: attrs)
NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
try png.write(to: output)
```

Pass the caption as one argument so the shell does not split it. Width and height must be the slot you captured, not a different slot.

### 4. Check pixels and OCR

```bash
sips -g pixelWidth -g pixelHeight AppStoreScreenshots/v1.1/6.9-inch/02-readiness.png
```

Required pairs: 1320×2868, 1290×2796, 1284×2778. Then open each PNG and run Live Text (or Vision). The caption string from the storyboard must appear in full. Spot-check frame 6 for `$5.99` and `$49.99` and the absence of a lifetime price. Spot-check frame 4 for the absence of the banned privacy lines.

## UI-test path

`FitLogUITests/FitLogUITestSupport.swift` already launches with `-fitlog-ui-testing`, `-fitlog-ui-reset-store`, `-fitlog-skip-onboarding`, and `-fitlog-ui-persona`, and `attachScreenshot` keeps an `XCTAttachment`. A Mac run of `FitLogUserJourneyUITests` / `FitLogSimulatedUserUITests` can grab Home, History, Coach, and More after the theme PR.

Those attachments are evidence, not the ASC files. They are the test runner’s point size, they have no burned-in caption, and they are not framed at 1320×2868. Promote a frame only by recapturing with `simctl io` at the slot size and running the composite above.

Do not add that UI test in the metadata PR. Wire it in the theme PR if you want the journey shots to fail when the Carbide chrome regresses.

## Regeneration checklist

Run this whole list again any time the theme, the six captions, or the prices change.

- [ ] Carbide UI theme PR is on the build you installed
- [ ] Tokens still match this doc (`#0B0F14`, `#151B23`, `#26303D`, `#F3F6FA`, `#38BDF8`, `#10B981`, `#F59E0B`)
- [ ] Dark appearance and 9:41 status bar override are on before the first shot
- [ ] Six frames × three slots = 18 PNGs, each confirmed with `sips`
- [ ] No PNG was upscaled from a smaller device
- [ ] Captions match the storyboard exactly and OCR reads them
- [ ] Frame 4 has no nutrition-label claim and none of the banned privacy lines
- [ ] Frame 6 shows `$5.99/month` and `$49.99/year` with a 14-day trial, and no lifetime tier
- [ ] Frame 6 has no “Configure RevenueCat” debug line
- [ ] PR card shows 245 LB × 5, 14,820 LB, 52 MIN, readiness 88, NEW PR, and the Carbide mark
- [ ] Readiness frame shows 88 and READY TO PUSH with HRV, sleep, and RHR
- [ ] Files are destined for the **1.1** version, not `1.0.1` (build 201)
- [ ] Issue #63 is still open, so the captions were not “strengthened” into privacy-label claims

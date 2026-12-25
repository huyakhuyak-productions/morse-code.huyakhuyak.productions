# Morse Lamp

Personal iPhone Morse trainer. SwiftUI, iOS 26, Swift 6. The app (`MorseLamp/`), its widget
extension (`MorseLampWidgets/`, the daily goal Live Activity), the folder both compile
(`MorseLampShared/`) and the pure logic package (`Packages/MorseCore`: codes, timing,
progression, pickers, playback schedules, the day log). Unit tests use Swift Testing, UI tests use XCTest.

## Build and test

```bash
xcodebuild test -project MorseLamp.xcodeproj -scheme MorseLamp \
  -destination 'platform=iOS Simulator,id=<booted simulator id>' \
  -parallel-testing-enabled NO [-only-testing:MorseLampTests]
```

- Run UI tests on a **booted** simulator with `-parallel-testing-enabled NO`: the XCUITest
  runner times out initialising on simulator clones.
- A simulator that has been up for hours degrades (tests stall for minutes in "Set Up",
  "Timed out while preparing execution worker"). Shut it down and boot it again.
- Do not edit source files while an `xcodebuild` run is in progress: the synchronized groups
  pick new files up at build time and a half-written test breaks the run.
- Launch arguments for tests and screenshots live in `MorseLamp/LaunchConfiguration.swift`:
  `--fixture <fresh|aboutToUnlock|tenUnlocked|listeningBehind|complete|goalAlmostMet|goalMet|streakBroken>`,
  `--screen <keying|listening|settings|controls>`, `--first-target <char>`, `--rng-seed <n>`,
  `--silent-audio`, `--reset-state`, `--now <2026-11-24T18:59:30>` (local time; the clock keeps
  running from there) and `--reminders <undetermined|authorized|denied>` (a scripted notification
  permission). The three goal fixtures are dated from `--now`, so pass both.
- A launch with `--fixture` or `--reset-state` gets `NullReminders` (reports itself denied, so the
  reminder offer never shows) and `NullGoalActivity`: a test run leaves no notifications and no
  Live Activity on the simulator. A UI test that needs the offer or the switch passes `--reminders`.

## Concurrency

The app target builds with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`. Anything that is
pure data or runs off the main actor must be declared `nonisolated` (persistence types,
launch configuration, copy enums, the tone protocol and its renderer). Closures handed to
system threads (audio render block, haptic engine handlers) must be `@Sendable`.

## UI and accessibility gotchas

- Icon-only buttons need an explicit `accessibilityIdentifier`; otherwise the SF Symbol name
  becomes the identifier and label lookups in UI tests fail.
- `LampSwitch` carries `.isToggle`, so UI tests find it under `app.switches`, not `app.buttons`.
- Screen headers (`DrillTopBar`, Settings, Home) are `accessibilityElement(children: .contain)`.
  Without the container, a re-render under a dismissing sheet let the back button's
  accessibility node adopt the content below it and grow to the full screen.
- Hiding a container of bare shapes needs `.accessibilityElement(children: .ignore)` before
  `.accessibilityHidden(true)`, or an unlabeled element stays in the tree.
- Every text change crossfades (`CrossfadeText`); the only instant text is the live keying
  pattern. Destructive actions use the custom confirm sheet, never a system alert.
- The solid red `PrimaryButton` (`.destructive`) belongs to the confirm sheet only. A button that
  opens that sheet keeps the muted weight, or it reads as the screen's CTA: `.muted` for Relearn,
  `.mutedDestructive` (muted fill, `badText`) for Reset progress. `bad` on `muted` is 3.8:1 in
  light, under the audit's 4.5:1, which is why `badText` exists. Known gap: the sheet's white on
  `bad` is 3.3:1 in dark, and the audit test never opens a confirm sheet.
- The accessibility audit UI test filters Dynamic Type findings on purpose: the spec caps body
  text at xxLarge and keeps glyphs fixed.
- Hiding the navigation bar disables the stack's left-edge pop gesture. `Screens/Shared/SwipeBack.swift`
  re-enables it by taking over the recogniser's delegate: `RootView` owns one `SwipeBackDelegate`,
  every pushed destination installs it, and anything that covers the back chevron must call
  `blocksSwipeBack` (the Lamp presenter does). The delegate also makes other recognisers wait for
  the swipe; without that, the touch recogniser SwiftUI leaves behind after a dismissed Lamp sheet
  claims the touch and the swipe is dead until the next push.

## Settings

- A new setting decodes with `decodeIfPresent` (or `try?` for a convenience) so an older file loads.
- "Unlock pace" defaults to Relaxed since 1.2 build 9. Every save writes the pace, so a file
  from an earlier build holds `standard` whether or not it was chosen: `Settings.init(from:)` moves `standard` to
  Relaxed once, when the file has no `movedFromStandardToRelaxedPace` key, which every save now
  writes. Every launch fixture except `fresh` pins Standard, the rule their numbers are built from.

## Daily goal

- `AppModel.record(_:_:correct:)` is the only way a scored answer enters the app. It logs the
  letter and, for a correct answer on an unlocked letter, adds 1 to today. Drills never call
  `progress.log` themselves, or the day count drifts from scoring.
- A day is the phone's local Gregorian date at the moment of the answer (`WallClock`, `DayKey`).
  The streak is strict; an open today does not break a streak alive through yesterday. `met` is
  stored per day and never taken back by a later goal change. `DayLog.prune` counts its 60 days
  back from the newest logged day, not from today, so a clock set forward and back costs nothing.
- Time comes from `AppModel.clock`, never `Date.now`, in anything that decides a day. The day rolls
  over on `record`, on a midnight timer, on becoming active and on the three system time notices.
- Reminders (`MorseLamp/Reminders/`): `ReminderPlanner` is pure, `SystemReminders` talks to
  `UNUserNotificationCenter`. Every sync goes through `AppModel.scheduleSync()`, a serial queue
  (`pendingSync`); a direct `syncReminders()` can interleave with a queued sync and leave the union
  of two plans. `replaceAll` adds before it removes, so a sync cut short never empties the schedule.
- A notification trigger must carry bare date parts. Parts with a `calendar` attached pin the
  trigger to the time zone it was made in (checked: 19:00 Kyiv stayed 17:00 UTC after the zone
  changed). `SystemReminders.fireTime` writes the year in the device's calendar for that reason.
- Live Activity (`GoalActivity.swift`, `MorseLampWidgets/`): scheduled on the device with
  `Activity.request(... start:)` and `pushType: nil`. Found by trying it on the simulator: a
  scheduled activity is listed as `.pending`; ending it cancels it; a second request leaves two;
  `update` on a pending activity changes nothing. So a pending activity whose content changed is
  replaced: the new activity is requested first and the old ended only when that worked, since a
  request made as the app leaves the screen can be refused. That happens on scene phase
  `.inactive`. Background syncs leave the activity alone. What to do with the activities on the
  phone is decided by the pure `ActivityDecision.decide`, which is where the tests are.
- No double alert: the day the activity covers gets no notification (`activityDay`). If Live
  Activities are off or the request fails, that day keeps its notification.
- Known limits: nothing can end the activity at midnight while the app is suspended (it reads
  "Day over" once stale); iOS ends a Live Activity 8 hours after it starts; the start alert cannot
  be silenced; only the next reminder day gets an activity; its start is a fixed instant, so
  after a flight it alerts at the old zone's hour until the app is opened. `staleDate` is
  midnight and nothing earlier, or the card would read "Day over" in the afternoon.
- `ActivityKit` values are not sendable: `SystemGoalActivity`'s methods are `@concurrent`.
- The extension is added by hand in `project.pbxproj` (ids `06D1A7..`). `MorseLampShared/` is a
  synchronized folder listed in both targets, so a file dropped there compiles into both; its types
  are `nonisolated`, because only the app has `MainActor` as default isolation. The extension
  registers the fonts itself. Its `CURRENT_PROJECT_VERSION` and `MARKETING_VERSION` must equal the
  app's (`BundleTests` checks; `agvtool next-version -all` bumps both).

## Audio

One `ToneEngine` is shared by the home sheet, both drills and Settings. Each screen on screen
makes its own `ToneUser` (a model's `toneUser`, a view's `@State`), calls `start(for:)` on appear
and `stop(for:)` on disappear, and the engine stops only when its last user leaves. A screen that
leaves is told so after the screen that arrives has started (a nudge's "Listen now", Practice from
the letter sheet, back then straight into a drill, even the same drill), so a `stop` with no user
on it used to silence the arriving screen for good. A user is one screen, never a kind of screen:
two listening drills overlap for the length of the slide back. The app calls
`stopAll()` on background and the shared `onBackgroundReturn` modifier restarts the engine.

A second `play` replaces the first: the superseded call returns false at once and clears only its
own schedule. It must never call the unscoped `clearSchedule()`, which is for `stopAll` and
interruptions.

## Layout

- Home opens screens through `HomeView.open`, which does nothing unless Home is the top screen:
  its buttons still take taps while a pushed screen slides in. The letter cells have the same guard.
- Home's grid is rows in stacks so its cells can give up height on an iPhone SE (48 to 66 pt). A
  cell is `minWidth: 0`: in an `HStack` a cell otherwise grows to its code's width and the columns
  stop lining up. `homeFitsTheSmallestPhone` measures the page at 375 x 647 pt.
- "Key position" (Settings, Keying) places the keying drill's key: Bottom is the default (a fixed
  20 pt above the safe area), Raised has the key's centre 21% of the screen height above the
  bottom edge, High 30%, where a thumb rests (`KeyPosition`, `KeyPlacement`). For Raised and High
  the gap under the key is flexible with `layoutPriority(1)`: it fills first and, on a short
  phone, gives way first, down to 20 pt. A stack gives the priority child everything above the
  other children's minimum sizes, and a wrapping `Text` has a minimum of one line: the status
  line is `fixedSize` vertically and always two lines tall, or the gap would cut it to one line
  on an iPhone SE and the key would move when it wraps. The screen height comes from
  `onGeometryChange`, not a `GeometryReader`, which would accept any size and blind the fit test
  in `KeyPlacementTests`. `KeyingView` takes an optional ready-made model for that test.
- "Previous letter" (Settings, Keying, off by default) shows the character that is one element
  shorter above the keying target (`Morse.previous(of:)`: W for P). E, T, 0, 2, 8 and 9 have
  none. Its slot has a fixed height and exists only while the setting is on. Keying drill only.
- A row whose length comes from input goes in `FittedRow` (the keying readouts): fixed-size shapes
  in an `HStack` cannot shrink, and one row wider than the screen widens the whole column, which
  moves the top bar and the paddle off both edges.

## Release assets

The app icon is an Icon Composer bundle, `MorseLamp/AppIcon.icon`: a JSON manifest plus one PNG
per layer, compiled by actool because `ASSETCATALOG_COMPILER_APPICON_NAME` matches its basename.
The PNGs are rendered from the SVGs in `design/icon/` by `scripts/render-icon.sh`; never edit them
by hand. `UIImage(named: "AppIcon")` throws for a layered icon, so `BundleTests` checks the flat
fallback file that `CFBundleIconFiles` names. A layer whose alpha fades under glass shows a hard
seam where the glass mask ends, so only the opaque dot has glass on. Store screenshots come from
`scripts/screenshots.sh` at 1206 x 2622: App Store Connect requires the 6.3" set and scales it to
every other iPhone, and it rejects 1320 x 2868 as "file dimensions are invalid".

## Release

`scripts/release.sh` is the whole TestFlight upload: it refuses on a dirty tree, bumps the build
number with `agvtool next-version -all` (which needs `VERSIONING_SYSTEM = apple-generic`, set in
the project), commits `🔖 Build <n>`, archives for `generic/platform=iOS` into
`$TMPDIR/MorseLamp-<n>.xcarchive`, and exports with `scripts/ExportOptions.plist`
(`app-store-connect`, `destination upload`). `--dry-run` prints the commands. It authenticates
with the Apple ID signed into Xcode; if that fails, export `ASC_KEY_PATH` (a `.p8` kept outside
the repo), `ASC_KEY_ID` and `ASC_ISSUER_ID` and run it again. Marketing version is `1.2`, raised by
hand in every target's build settings at once. The App Store Connect record (id 6824568488) is named
"Morse Lamp: Learn Morse Code" because "Morse Lamp" was taken; the bundle display name stays
"Morse Lamp", and `web/src/lib/site.ts` carries the id for the Smart App Banner meta.

## Web page

`web/` is the site at `https://morse-code.huyakhuyak.productions`: Astro 6 on Bun with Tailwind
CSS 4 (`@tailwindcss/vite`), `astro-og-canvas` for the og-image and `@astrojs/sitemap`. It wears
the app's palette as `@theme` tokens in `web/src/styles/lamp.css`, with a `prefers-color-scheme`
override for light. The stylesheet's own element rules sit in `@layer base` and its `.prose-lamp`
rules in `@layer components`: an unlayered rule outranks Tailwind's `@layer utilities` whatever the
order, and a bare `a { color: inherit }` once turned the landing button's text black in light.
`web/src/lib/site.ts` holds the constants, including the landing button
`GET_APP` (the App Store page since the 1.0 approval on 2026-11-13; never an empty href). In `web/`:
`bun run dev`, `bun run check`, `bun run test` (builds, then checks `dist/` for the og images,
the button link and the contact address). The icon copies in `web/public` and `web/src/assets`
come from `scripts/render-icon.sh`, the screenshots from `scripts/compose-screenshots.swift`;
regenerate, do not edit. Deploys with `git push dokku main` to `dokku@oasis.wg`, app
`morse-code-huyakhuyak-productions`, built from `web/` as the Docker context
(`builder:set ... build-dir web`); the one-time dokku commands are in `web/README.md` and were
run on 2026-10-20 (HTTPS via letsencrypt).

## Deploying to an iPhone

The bundle id is `productions.huyakhuyak.MorseLamp` (capital M and L). The team registered that
capitalisation from the Xcode template, and Apple compares App IDs case-insensitively, so the
lowercase spelling cannot coexist with it. The `LampLog.subsystem` string mirrors the id and a
unit test keeps them equal.

```bash
xcodebuild build -project MorseLamp.xcodeproj -scheme MorseLamp \
  -destination 'platform=iOS,id=<device id from: xcrun devicectl list devices>' -allowProvisioningUpdates
xcrun devicectl device install app --device <device id> <DerivedData>/Build/Products/Debug-iphoneos/MorseLamp.app
xcrun devicectl device process launch --device <device id> productions.huyakhuyak.MorseLamp
```

A new phone needs Developer Mode on and `xcrun devicectl manage pair --device <id>` first;
`-allowProvisioningUpdates` registers its UDID with the team. Launching fails with
`BSErrorCodeDescription = Locked` while the phone is locked.

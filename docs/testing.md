# Testing

How to verify Sweat Buddy changes on iPhone, Watch, and Android, and the rules that keep parallel pull requests from colliding.

## iPhone unit tests (`GarageTests`)

`GarageTests` is an XCTest bundle hosted in `Garage.app` (`TEST_HOST`), so tests use `@testable import Garage` and reach internal types. The **Garage** scheme's Test action runs it.

| Suite | Covers |
|---|---|
| `SlotValueParserTests` | Load (lb and kg), clock and minute times, reps that ignore loads and distance, time-domain boundaries |
| `AdaptationEngineTests` | Seed counts match Android, hotel gym adapts Row to Run, home garage keeps equipped movements, bodyweight gym keeps every slot in its pattern |
| `WorkoutScalerTests` | Methodology and fitness labels, fitness minutes and sets, one bounded time step, heavier load snaps to stored gym values and never invents gear |
| `MovementGuideContentTests` | The bundled `movement-guides.json` covers every catalog movement once, with a 2–3 sentence summary, three cues, one or two faults, catalog-valid easier and harder options, `patternArt` matching the catalog pattern, the required glossary terms, and no banned methodology names or medical wording |
| `GuideOptionResolverTests` | Home garage versus hotel availability labels, unknown option keys skipped, Adapted sentence, first Watch cue, Watch slot payload without `cue` still decodes |
| `SessionOverlayTests` | Equipment taken / Busy gym: bench taken swaps within the press pattern, Quiet corner never drops a slot and uses only free gear, Cardio taken, Reset restores the original render, reason labels, presets limited to the gym, the overlay never changes the gym |
| `OnboardingTests` | Fresh install waits for setup before gyms and a week, Skip seeds samples, existing users are marked complete on upgrade, Finish creates exactly one active gym and generates the week, the equipment check decides the inventory, Run setup again reuses a gym, days per week 2–6 give that many training days for every methodology, 0 keeps the built-in week |
| `PrescriptionParserTests` | Prescription text → planned set rows (reps, loads, RPE, timed, duration, distance, free row), gym unit default |
| `SetSummaryFormatterTests` | Completed sets → `loadText` summary; only done sets count; summaries stay readable by `SlotValueParser` |
| `LegacyLoadInterpreterTests` | Old free text → estimated sets; unreadable text stays text; completed rows beat text |
| `LastTimeServiceTests` | Most recent same performed movement at any gym, gym name only when different, current workout and empty logs skipped, old text marked estimated |
| `PersonalRecordServiceTests` | Sets beat text, legacy fallback, baseline rule, reps at or above best load, kg vs lb, fastest time over the same distance |
| `PlateMathTests` | Plates per side on a 45 lb bar with the default plates, a kg gym with the default 20 kg bar, unreachable targets snapping to the nearest totals, limited plate sets that never use unlisted sizes, empty Bar weights as the default bar, no plates (bar only), no barbell (no plate math), taken plates, bumper plates, several bars, kg plates for a lb target, the plates (not the bar) deciding the load unit |
| `RestDefaultsTests` | Rest per methodology, conditioning slots capped at the General conditioning value, ±15 s clamp |
| `GuidedExternalActionTests` | Live Activity / Watch **Set done** applies once and ignores a repeated tap, the last set ends rest, Live Activity content from the draft, Watch guided payload round trip and older payloads without it, `GuidedSessionCenter` against an in-memory store |
| `BarbellStampTests` | Barbell lifts get no plate-size stamp, older plate stamps lighter than the bar drop at render, coach loads at or above the bar stay, kg gyms, heavier bars, free-weight stamps unchanged, load bias never steps a barbell load into plate sizes |
| `GuidedSessionStateTests` | Start at the first open slot, Set done starts rest, the last set of a slot moves on, the last set of the session finishes with no rest, tick ends rest on time, ±15 s keeps the slot's new rest, timed sets run a work timer then rest, checklist toggle, slot navigation, draft round-trip after relaunch, older drafts without guided progress, reconcile keeps progress |
| `OneRepMaxEstimatorTests` | Epley table (RIR adjustment and cap, singles, 1–10 reps only, barbell only, completed sets only, kg kept), best estimate compared in pounds |
| `ProgressServiceTests` | Gym filter with deleted and unknown gyms, 8-week and 6-month ranges, pattern filter, PR board values and order, legacy rows marked from notes, Adapted marks, history grouped by Monday week, weekly volume buckets and the 26-week cap, average RPE by Monday week and by movement, this-week summary, metric per movement, last 10 entries |
| `SetLoggingCompletionTests` | Adapted movement saved as performed with `plannedMovementKey`, set rows plus summary, draft autosave and reload, Skip clears the draft, unscored sessions set no score record, Watch payload decodes with and without `lastTime` |
| `EntitlementLogicTests` | Free vs paid, lifetime override, monthly expiry, grace, failed store read keeps the cache, successful empty read clears paid, first gym is free |
| `StoreKitEntitlementTests` | `SweatBuddy.storekit`: products load, monthly purchase, lifetime override, expiry, grace, restore/refresh, offline cache. StoreKit Testing needs a signed Simulator build (`CODE_SIGN_IDENTITY=-`) |
| `LimitationRulesTests` | Chip toggle, full rule table, knees / shoulders / lower-back swaps, never-drop slots, week generation, free installs ignore stored flags |
| `ScalingPresetTests` | Rx as generated, Scaled lighter load and reduced volume, DB-only dumbbell swaps, Bodyweight no-equipment, Rx restore, limitation flags, per-gym memory, stored week unchanged |
| `FormCheckRulesTests` | Cue cycling wraps, initial movement prefers the requested key then today's session, bundled guide has three cues |
| `WarmUpGeneratorTests` | Squat and press pattern rules, gym equipment, limitation swaps, 5–8 minute duration, check-off, skip never a missed workout, JSON round trip, warm-up card starts collapsed with nothing checked and expanded after a partial check |
| `MondayReviewTests` | Last-week digest reuses `weekSummary`, two missed sessions drop days, add 5 lb to squat, hold loads when effort is high, warm-up only when present, notification permission never on first launch, load bump text |
| `ConditioningTimerTests` | Interval work/rest/finish, catch-up after a gap, 3-second cues, as-many-rounds Round done and leftover reps, for-time finish score, stale Round done ignored, draft round trip, descriptive labels |
| `TimerCueSchedulerTests` | Countdown defaults, 3-2-1 and go schedule, station names from the session, injected monotonic clock, late cues dropped on resume, for-time stop during countdown, station catch-up past 64 steps, beeps off, station-rotation state machine, timed-set countdown |

Run on a Mac (Xcode 16 or newer) with signing off:

```bash
xcodebuild test \
  -project Garage.xcodeproj -scheme Garage \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= DEVELOPMENT_TEAM=
```

StoreKit Testing (`StoreKitEntitlementTests`) needs an ad-hoc signed Simulator build, because unsigned `Product.purchase` and entitlement reads do not see the `.storekit` transactions:

```bash
xcodebuild test \
  -project Garage.xcodeproj -scheme Garage \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
```

Pick any installed simulator for `-destination` (`xcrun simctl list devices available`).

The **Garage** scheme also builds and embeds the `SweatBuddyLiveActivity` widget extension; the unsigned flags above cover it. For Simulator screenshots of the Live Activity, build ad-hoc signed instead (`CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=`), start a guided session, then press Home (Dynamic Island) or lock the Simulator (Lock Screen). Device installs need the extension's App ID; see the README's Live Activity signing step.

A fresh simulator install opens first-run setup. Pass `-GarageSkipOnboarding` to land on Today with the sample gyms (for screenshots of the tabs), or `-GarageOnboardingStep 1…5` to open setup on one step (add `-GarageOnboardingEquipment` on step 3 to expand the equipment check):

```bash
xcrun simctl launch booted com.garage.Garage -GarageOnboardingStep 3 -GarageOnboardingEquipment
```

For Progress screenshots, a Debug build accepts `-GarageProgressDemo`, which seeds eight weeks of logs into a store with no results (including an older free-text log, a log from a deleted gym, and an Adapted swap). `-GarageTab 2` opens Progress (tabs are 0 Today, 1 Week, 2 Progress, 3 Gyms, 4 More), and `-GarageProgressRoute back_squat` or `-GarageProgressRoute session:0` opens a movement or the newest session:

```bash
xcrun simctl launch booted com.garage.Garage -GarageSkipOnboarding -GarageProgressDemo -GarageUnlockPaid -GarageTab 2
```

`-GarageConditioningTimer` opens the guided session with a running intervals clock (use `-GarageSkipOnboarding -GarageUnlockPaid`). `-GarageTimerCountdown` opens the 10-second start countdown. `-GarageStationRotation` starts a station-rotation clock from today’s movement names. `-GarageTab 4` opens More for Timer cues:

```bash
xcrun simctl launch booted com.garage.Garage -GarageSkipOnboarding -GarageUnlockPaid -GarageConditioningTimer
```

`-GarageMondayReview` opens the Monday review sheet (add the Progress demo and paid unlock flags above):

```bash
xcrun simctl launch booted com.garage.Garage -GarageSkipOnboarding -GarageProgressDemo -GarageUnlockPaid -GarageMondayReview
```

`-GarageFormCheck back_squat` opens Form Check on that movement (use `-GarageSkipOnboarding`):

```bash
xcrun simctl launch booted com.garage.Garage -GarageSkipOnboarding -GarageFormCheck back_squat
```

Unsigned builds crash at launch outside XCTest, so build screenshot runs ad-hoc signed (`CODE_SIGN_IDENTITY=-`).

Unsigned builds (`CODE_SIGNING_ALLOWED=NO`) carry no CloudKit entitlement. When the simulator app is hosting XCTest, `CloudSyncService` treats CloudKit as unavailable and never creates a `CKContainer`, so the test host launches instead of crashing in `GarageApp.init`. Signed simulator runs outside tests still use CloudKit as before.

Writing tests:

- Use `GarageModelContainer.make(inMemory: true)` for SwiftData. It seeds the catalog, movements, substitutions, sample gyms, and the current week (it skips first-run setup), and never touches CloudKit. Use `make(inMemory: true, skipOnboarding: false)` for a fresh-install store with no gyms or week.
- Do not construct `CKContainer` directly in code that runs at launch; go through `CloudSyncService`, which skips CloudKit while hosting XCTest.
- Mark suites that use `container.mainContext` with `@MainActor`.
- Prefer pure services (parsers, engines, scalers) over views. Keep the same input table as the matching Android test.
- New Swift files must be added to the Xcode project: app code to the **Garage** target, tests to **GarageTests**.

## Watch build

```bash
xcodebuild build \
  -project Garage.xcodeproj -scheme GarageWatch \
  -destination 'generic/platform=watchOS Simulator' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= DEVELOPMENT_TEAM=
```

The first Watch build on a fresh Mac may need `xcodebuild -downloadPlatform watchOS`.

## Android (no emulator needed)

Linux cloud machines have no `/dev/kvm`, so Android changes are verified with JVM tests and builds:

```bash
cd android
./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug
```

Requirements: JDK 17 or newer and an Android SDK with platform 36 (`ANDROID_HOME` or `android/local.properties`). On a Mac without the SDK, `brew install --cask android-commandlinetools`, then `sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"` and write `sdk.dir=…` to `android/local.properties` (ignored by git).

If Maven Central rate-limits the build (HTTP 429), point Gradle at Google's Maven Central mirror with a local-only init script instead of editing the repo build files:

```kotlin
// ~/.gradle/init.d/central-mirror.gradle.kts
settingsEvaluated {
    pluginManagement.repositories { maven("https://maven-central.storage-download.googleapis.com/maven2/") }
    dependencyResolutionManagement.repositories { maven("https://maven-central.storage-download.googleapis.com/maven2/") }
}
```

| Test | Covers |
|---|---|
| `ParityTest` | Seed counts, methodology and fitness labels, hotel-gym adaptation, scaling rules, coach-import sample |
| `MovementGuideParityTest` | Reads `content/movement-guides.json` from the repo path; same content rules and tables as `MovementGuideContentTests` and `GuideOptionResolverTests` |
| `BusyGymParityTest` | Same table as iPhone `SessionOverlayTests` |
| `OnboardingParityTest` | Same days-per-week tables as iPhone `OnboardingTests`, template and gym-name rules, setup copy |
| `SetLoggingParityTest` | Same tables as the iPhone set-logging suites: prescription parser, summary formatter, legacy interpreter, last time, effort scale, duration input |
| `GuidedSessionParityTest` | Same tables as iPhone `PlateMathTests`, `RestDefaultsTests`, `GuidedSessionStateTests`, and the external **Set done** cases in `GuidedExternalActionTests`, plus Bar weights staying empty by default |
| `BarbellStampParityTest` | Same table as iPhone `BarbellStampTests` |
| `GuidedNotificationTest` (Robolectric) | Ongoing notification content, count-down chronometer, **Set done** / **Skip rest** action intents and extras, notification actions applied once to the saved draft, the rest-end alarm posting **Rest done**, completed workouts removing the notification |
| `ProgressParityTest` | Same tables as iPhone `OneRepMaxEstimatorTests` and `ProgressServiceTests`, including average RPE by week and by movement |
| `PersonalRecordsParityTest` | Same cases as iPhone `PersonalRecordServiceTests`, for the Kotlin record rules used by the PR board |
| `EntitlementParityTest` | Same tables as iPhone `EntitlementLogicTests`: free vs paid, lifetime, expiry, grace, cache on a failed store read |
| `LimitationParityTest` | Same tables as iPhone `LimitationRulesTests`: chip toggle, rule table, knees / shoulders / lower-back swaps, never-drop week generation |
| `ScalingPresetParityTest` | Same tables as iPhone `ScalingPresetTests` |
| `FormCheckParityTest` | Same tables as iPhone `FormCheckRulesTests` |
| `WarmUpParityTest` | Same tables as iPhone `WarmUpGeneratorTests` |
| `MondayReviewParityTest` | Same tables as iPhone `MondayReviewTests` |
| `ConditioningTimerParityTest` | Same tables as iPhone `ConditioningTimerTests` |
| `TimerCueParityTest` | Same tables as iPhone `TimerCueSchedulerTests` |
| `MigrationTest` (Robolectric) | Room v1 → v2 keeps workouts, slots, results, and settings and fills the new columns; v2 → v3 adds `workouts.unavailableEquipmentJson` as `[]`; v3 → v4 keeps results and adds an empty `set_results`, planned-movement columns, `logDraftJson`, and `effortScaleKey`; v4 → v5 marks existing users onboarded with the built-in week; v5 → v6 adds empty `user_settings.limitationFlagKeys`; v6 → v7 adds empty warm-up columns on workouts and session results; v7 → v8 adds empty conditioning score columns on session results; v8 → v9 adds empty `user_settings.scalingPresetByGym`; v9 → v10 adds timer-cue defaults on `user_settings`; a v1 database opens on the latest version through `AppDatabase.ALL_MIGRATIONS` |
| `BusyGymRepositoryTest` (Robolectric) | Taken equipment is saved on the workout, normalized to the gym, frozen after completion, and never changes the gym's equipment rows |
| `OnboardingRepositoryTest` (Robolectric) | Same cases as iPhone `OnboardingTests` against an in-memory Room database |
| `ProgressRepositoryTest` (Robolectric) | Progress snapshots read set rows, legacy text, planned movement names, and results from deleted or unknown gyms out of Room |
| `SetLogRepositoryTest` (Robolectric) | Re-saving a result or slot result keeps its set rows (no `REPLACE` cascade); Save records the adapted movement with its planned key and sets; drafts reopen and stay cleared after completion; last time reads saved sets |

New shared rules get their own parity file (for example `SetLoggingParityTest.kt`) instead of growing `ParityTest.kt`, so parallel pull requests do not edit the same test file.

## Room schema changes

Room exports each schema version to `android/app/schemas/com.sweatbuddy.app.data.AppDatabase/<version>.json`. The files are committed. They are also added as debug-variant assets, because Robolectric reads assets from the debug variant and `MigrationTest` loads schemas from there; release APKs do not include them.

1. Change the entities and bump `version` in `AppDatabase`.
2. Add `MIGRATION_<n>_<n+1>` and append it to `AppDatabase.ALL_MIGRATIONS`.
3. Build (`./gradlew :app:kspDebugKotlin` is enough) to export `<n+1>.json`, and commit it. Never edit an exported file by hand.
4. Add a `MigrationTest` case that writes rows at version `n`, runs the migration, and checks the data.

If two pull requests claim the same version, the one that merges second rebases, renumbers its migration, and re-exports its schema.

Child rows that use a foreign key with `ON DELETE CASCADE` must not be written with `OnConflictStrategy.REPLACE` on the parent. REPLACE deletes and reinserts the parent row, which deletes its children.

## SwiftData changes

SwiftData uses automatic lightweight migration and optional CloudKit mirroring, so model changes stay additive:

- New entities need optional relationships with inverses.
- New attributes need a default value or must be optional.
- No renames, deletions, type changes, or `@Attribute(.unique)`.

Upgrade check for any model change, on a simulator:

1. Install the `main` build and log a session, including a free-text load such as `3×5 @ 185 lb`.
2. Install the branch build over it (`xcrun simctl install` keeps the app container).
3. Confirm the old sessions and results still show and new features work on them.

A new synced record type also needs the CloudKit schema deployed to Production before a TestFlight or App Store build. An additive field such as `UserSettings.limitationFlagKeys`, `UserSettings.scalingPresetByGym`, the timer-cue fields on `UserSettings`, `Workout.warmUpJSON`, `SessionResult.warmUpStatus`, or `SessionResult.conditioningScore` also needs the updated CloudKit schema deployed.

## Parallel work

- Android UI lives in one file per screen under `android/app/src/main/java/com/sweatbuddy/app/ui/<feature>/`. Add a feature's screens, ViewModel, and DAO or repository in new files instead of growing `MainShell.kt`, `AppViewModel.kt`, or `TrainingRepository.kt`.
- The Today slot row is its own view on both phones (`Garage/Views/Today/TodaySlotRow.swift` and `ui/today/TodaySlotRow.kt`), so slot-level actions do not touch the rest of Today.
- Watch payload fields are optional and additive. `WatchTodayPayload.payloadVersion` stays 1 unless a change breaks older Watch builds.

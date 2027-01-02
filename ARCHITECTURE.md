# Architecture

Sweat Buddy is a SwiftUI **iPhone** app with a paired **watchOS** companion. Persistence is **SwiftData** on the phone (local-first). Optional **iCloud Sync** uses SwiftData’s private CloudKit database. There is no custom network backend. The Watch does **not** open SwiftData; it mirrors a Codable today-session snapshot over **WatchConnectivity**. Internal target, type, bundle, and CloudKit names remain `Garage` / `com.garage.Garage` / `iCloud.com.garage.Garage`. iPhone and Watch show **Session complete** after Save or Skip; Android still shows the short **Session logged** card.

The Android phone app is **Sweat Buddy** (`com.sweatbuddy.app`) under `android/`. It uses Jetpack Compose and a local Room store. It ports the same training rules, seed catalog, adaptation, week generation, and `garage.coach.import` v1 contract. Android does not join CloudKit, and it has no Wear OS companion in v1. The Android health write uses Health Connect. The two phone databases are separate files.

## Runtime shape

```
GarageApp (iPhone)
  └─ ModelContainer (seed on launch; CloudKit when sync enabled)
       ├─ PhoneWatchBridge (WCSession) ←→ GarageWatch
       └─ RootView
            ├─ GarageLoadingView (brief brand-forward startup)
            ├─ OnboardingView (first run only: goal → experience → gym → schedule → train around)
            └─ ContentView (TabView)
                 ├─ TodayView      → AdaptationEngine + scale controls + Form check + LogResultsView + Session complete / New best / Scaling + Watch publish
                 ├─ WeekView       → week plan query + Generate week
                 ├─ ProgressTabView → ProgressSnapshots → ProgressService (summary, PR board, weekly volume, RPE trend, history) → Session / Movement detail / Monday review
                 ├─ GymsView       → create / edit / default / delete
                 └─ MoreView       → methodology + fitness level + Train around + Learn (Movement guide, Terms) + Run setup again + Generate week + iCloud Sync + Coach import + Apple Health + catalog

GarageWatchApp (watchOS)
  └─ WatchSessionStore (WCSession applicationContext + messages)
       └─ WatchTodayView → slots with Last: line / Start / Complete (optional score) / Full log on iPhone
```

## SwiftData models (high level)

| Model | Role |
|---|---|
| `EquipmentCatalogItem` | Stable equipment keys + `attributeKind` (`none` / `weightSet` / `heightSet`) |
| `Movement` | Name, pattern (`squat` \| `hinge` \| `press` \| `pull` \| `monostructural` \| `core`), `requiredEquipmentKeys` |
| `UserSettings` | `methodologyKey`, `fitnessLevelKey` (default `training`), `activeGymId`, `appleHealthSyncEnabled`, `onboardingCompletedAt` (nil until setup finishes or is skipped), `trainingDaysPerWeek` (0 = built-in week), `defaultTimeBiasKey` (default `planned`), `effortScaleKey` (`rir` default / `rpe` / `off`), `limitationFlagKeys` (comma-separated flags, default empty; CloudKit additive field), `scalingPresetByGym` (last-used Today preset per gym, default empty = Rx; CloudKit additive field) |
| `Workout` / `WorkoutSlot` | Planned session + ordered slots; `startedAt` set by phone **Start session**, **Log without guide**, or Watch Start; optional methodology override, `timeBias`, `loadBias`, `baseEstimatedMinutes`, `fitnessLevelKey`; `unavailableEquipmentKeys` (session-only taken gear, default empty); slots keep `basePrescription` for later time nudges; `logDraftJSON` holds the autosaved Log draft (`LogDraft`, including guided session progress) until Save or Skip; `warmUpJSON` holds the day's warm-up check-off |
| `SessionResult` / `SlotResult` | Logged score (0 = not scored) + per-slot summary `loadText`/notes. `SlotResult.movementKey` / `movementName` / `pattern` are the **performed** (adapted) movement; `plannedMovementKey` and `plannedPrescription` keep the plan (nil on logs saved before set logging); **`gymId`** + optional **`healthKitWorkoutUUID`**; **Completed** writes `startedAt`, `endedAt`, `durationSeconds`, and `timeDomain` (`short` / `medium` / `long`); scaling check writes `plannedMinutes`, biases, `timeFit`, and `loadFit`; `warmUpStatus` and `warmUpJSON` copy the day's warm-up at save |
| `SetResult` | One set under a `SlotResult` (cascade delete, optional inverse): `index`, `kind` (`reps` / `time` / `distance`), `reps`, `loadValue` + `loadUnit` (`lb` / `kg`), `durationSeconds`, `distanceMeters`, `rpe` (canonical effort; reps in reserve = 10 − RPE), `isCompleted`. Every attribute is optional or defaulted for CloudKit. |
| `Gym` / `GymEquipment` | Named profile + toggleable inventory; optional discrete `attributeValues` (`weightSet` / `heightSet`) + unit. The barbell row's weight set is **Bar weights** (empty = default bar) |
| `MovementSubstitution` | Priority-ordered from→to movement swaps |

CloudKit forbids `@Attribute(.unique)`. Stable string ids/keys are still used; seed and query code enforce uniqueness.

## Set-level logging

Shared rules (Swift in `Garage/Services/SetEntry.swift`, `SetLoggingRules.swift`, `LastTimeService.swift`; Kotlin in `domain/SetLogging.kt`; same test tables):

1. **`PrescriptionParser`** — adapted prescription → planned `SetEntry` rows (`5×5 @ RPE 7`, `4×8 · 35 lb`, `3×45 s`, `5×4 min hard / 2 min easy`, `15 min easy`, `1000 m`, `1 mile`). Unparseable text gives one free row. Up to 20 sets.
2. **`LogDraftBuilder`** — one `SlotLogDraft` per slot from `WorkoutAdaptation.renderForActiveGym`: performed movement, planned key and prescription, Adapted label, unit from the active gym. Autosaves to `Workout.logDraftJSON`; a saved draft is reused while its slot ids still match.
3. **`SessionCompletionService.complete`** — writes `SlotResult` (performed + planned keys), a `SetResult` per row that has a value, and `loadText` from **`SetSummaryFormatter`** (completed sets only). Clears the draft. Skip and Watch simple Complete write no slots.
4. **Old free text** — never backfilled. **`LegacyLoadInterpreter`** turns `3×5 @ 185 lb`, `185 lb × 5`, `225 lb`, `3:42`, `3×12` into estimated sets at read time. **`EffectiveSets`** uses completed set rows first, else the interpreter, and flags the second as estimated (**From notes**). Reasons: a backfill would sync duplicates from each device through CloudKit, ambiguous text should not become fake data, and older builds keep reading unchanged rows.
5. **`LastTimeService`** — most recent `SlotResult` with the same performed `movementKey`, at any gym, excluding the current workout and logs with nothing to show; gym name only when it differs from the active gym.
6. **`PersonalRecordService`** / `SlotRecordRules` — load (heaviest completed set, compared in pounds), reps (most reps at or above the previous best load, or most reps unloaded), time (fastest at the same distance; old text times match any distance), score (0 ignored). First value is a baseline.
7. **`ScalingEvaluator`** — load fit uses the top completed set when set rows exist, otherwise the load in `loadText`.

## Warm-up

`WarmUpGenerator` (Kotlin `domain/WarmUp.kt`) builds a 5–8 minute list from the day's adapted patterns, the active gym minus taken gear, and limitation flags only when `LimitationAccess` is on and flags are set. Today and the guided session show a dark collapsed strip by default and expand to a compact checklist. **Skip warm-up** writes `skipped` and never completes or misses the workout. `WarmUpStore` saves `Workout.warmUpJSON`; `SessionCompletionService` copies it onto `SessionResult`. Watch mirrors `WatchWorkoutPayload.warmup` and sends `toggleWarmUp` / `skipWarmUp`. Android Room schema 7 stores the same JSON.

## Conditioning timers

`ConditioningTimer` (Kotlin `domain/ConditioningTimer.kt`) is a pure state machine for intervals, as many rounds as possible, for time, and station rotation. The run lives on `LogDraft.conditioning`. Paid access uses `EntitlementManager.canUse(.conditioningTimers)`. Finish copies mode + score onto `SessionResult` (`conditioningMode`, `conditioningScore`, `conditioningJSON`). The Live Activity shows the clock with `timerInterval` and **Round done**; interval rounds catch up when the app runs again. Watch mirrors `WatchWorkoutPayload.conditioning` and does not play the phone cues. Android keeps the ongoing guided notification with a chronometer and **Round done**. Room schema 8 adds the score columns.

`TimerCueScheduler` (Kotlin `domain/TimerCueScheduler.kt`) builds the beep and speech timeline from an injected monotonic clock. `TimerCuePlayer` ducks other audio, speaks station names from the session slots, and keeps firing while the process stays alive. Defaults live on `UserSettings` / Room schema 10. Timed sets reuse the same countdown before the work clock. If the system kills the app, cues stop and the existing phase-end notification remains.

## Guided session

**Start session** on Today opens `GuidedSessionView` (Android `ui/session/GuidedSessionScreen.kt`, a full-screen dialog over Today). There is no new model or Room column: guided progress is an optional `guided` field on the same `LogDraft` JSON in `Workout.logDraftJSON` / `workouts.logDraftJson`, so it survives backgrounding and relaunch, older drafts decode without it, and **Finish** opens Log with the same sets. Shared rules (Swift in `Garage/Services/GuidedSessionState.swift`, `RestDefaults.swift`, `PlateMath.swift`; Kotlin in `data/GuidedSessionState.kt` and `domain/GuidedSession.kt`; same test tables):

1. **`GuidedSessionState`** — a pure state machine over the draft. `GuidedProgress` holds the current slot index, phase (`work` / `rest` / `finished`), `restEndsAt` and `workEndsAt` as epoch seconds, the running rest length, and per-slot rest overrides. **Set done** (or the checklist's done check) marks the next open set and starts rest; after a slot's last set it moves to the next slot with an open set; the last set of the session ends in `finished` with no rest. `tick(now)` ends rest when time is up and completes a timed set when its work timer ends. ±15 s moves the running rest and keeps the new length for that slot. `LogDraftBuilder.reconcile` carries `guided` across a swap.
2. **`RestDefaults`** — rest by methodology: Strength 180 s, Power 180 s, Hypertrophy 90 s, General conditioning 60 s, Endurance 45 s, HIIT · fat loss 30 s. Monostructural slots use at most the General conditioning value (60 s), so a row inside a strength day rests 60 s.
3. **`PlateMath`** — `PlateInventory.from(profile:unit:)` reads the active gym's **Bar weights** (`barbell` is now a weight set) and the union of `plates` and `bumper_plates` sizes, converted to the set's unit, from a profile that already excludes this session's taken gear. An empty Bar weights list reads as one 45 lb bar, or 20 kg when the gym's plates are in kg. `solve(target:)` finds the fewest plates per side for each reachable total (heaviest plates first on ties, heaviest bar first when several build the target), assuming pairs of every listed size and never using a size the gym does not list. It returns the exact load or the nearest buildable totals below and above. No barbell means no plate math; no plates means bar-only loads.
4. **Alerts** — iPhone keeps the screen awake in the guided view, schedules one local notification for the rest end (`RestAlertScheduler`, permission asked the first time rest starts), and plays a haptic and sound when rest ends in the app. Android keeps the screen on and plays a tone and vibration (`RestAlert`, `VIBRATE` permission) while the guided screen is open. Outside the app, see **Guided session outside the app** below.
5. **Equipment taken in the guided view** reuses `TakenEquipmentSheet` / `TakenEquipmentDialog` and `BusyGymService` / `BusyGymRepository`. If the slot has logged sets, a confirm explains they are cleared when it swaps; `LogDraftBuilder.reconcileSavedDraft` resets only the swapped slot, and the guided view reloads the draft with its progress.

Gym edit labels the barbell row **Bar weights**. `ensureDefaultAttributesIfNeeded` / `withDefaultsIfNeeded` leave it empty, and **Fill typical set** writes 45 lb or 20 kg from the gym's plate unit. `LogDraftBuilder.defaultUnit` ignores the bar's own unit, so the plates still decide a slot's load unit.

## Progress

Read-only, with no model change. `ProgressTabView` queries `SessionResult`, `Workout`, `Gym`, `Movement`, and `UserSettings`; `ProgressSnapshots` copies them into value types (`ProgressSession` → `ProgressSlot` with `SetEntry` rows), and pure functions do the rest (Swift `ProgressService.swift` and `OneRepMaxEstimator.swift`; Kotlin `domain/Progress.kt` and `domain/OneRepMax.kt`; same test tables).

1. **Effective sets** — every rule reads `EffectiveSets`: completed set rows first, else `LegacyLoadInterpreter` on the old `loadText`, flagged as estimated and shown **from notes**.
2. **Filters** — `ProgressGymFilter`: all, one gym, **deleted** (`gymId` set but no longer a saved gym), **unknown** (`gymId` nil). `ProgressRange`: 8 weeks from the Monday seven weeks before this week, 6 months by calendar, or all. Pattern filtering keeps only matching slots and drops sessions with none.
3. **`OneRepMaxEstimator`** — Epley, `load × (1 + reps / 30)`, on completed `reps` sets of 1–10 logged reps with a load, for movements whose catalog equipment includes `barbell`. Logged effort adds reps in reserve (`10 − RPE`, capped at 4) to the reps first. A single with nothing in reserve returns the load. The label rounds to a whole number in the set’s own unit; comparisons use pounds.
4. **PR board** — per performed `movementKey`: best load (heaviest completed set, pounds), best estimated 1RM, most reps at the best load (or most unloaded reps), and fastest time over the distance logged most recently (old text times match any distance). Each value keeps whether it came from notes. Rows sort by last logged.
5. **Movement detail** — metric per movement: estimated 1RM (barbell), top-set load (other loads), time (monostructural), else best reps. Load points convert to the unit of the latest loaded set. Last 10 entries, newest first.
6. **Weekly volume** — completed effective sets per pattern per Monday week, from the range start (or first log) to this week, capped at 26 weeks.
7. **Effort trend** — average logged RPE per Monday week and per performed movement. Sets without RPE add nothing. Same week window and cap as weekly volume. No schema change.
8. **This week** — training days planned versus completed this Monday week, effective sets logged this week, and minutes from `durationSeconds` on monostructural sets. Planned or estimated minutes never count.

Charts are Swift Charts on iPhone and a small Compose `Canvas` line and bar chart on Android (no chart dependency). Android adds `PersonalRecords.kt`, a port of `SlotRecordRules` and the score rule, and the Progress tab reads through `data/ProgressDao` and `ProgressRepository` into `ui/progress/ProgressViewModel`, which rebuilds when `session_results` changes. Debug iPhone builds accept `-GarageProgressDemo` to seed eight weeks of logs into an empty store for screenshots.

## Guided session outside the app

The same draft drives three surfaces, and every outside tap goes through `GuidedSessionState.completeSetExternally(draft, expectedSetId:)`. It applies **Set done** only when `expectedSetId` is still the next open set, so a repeated or late tap is ignored (Android mirrors it in `data/GuidedSessionState.kt`).

1. **iPhone Live Activity.** New widget extension target `SweatBuddyLiveActivity` (bundle ID `com.garage.Garage.LiveActivity`, embedded under `PlugIns/`). `GarageShared/SessionActivityAttributes.swift` (ActivityKit attributes and content state) and `GarageShared/GuidedSetDoneIntent.swift` (a `LiveActivityIntent`) compile into the app and the extension. `GuidedActivityContent` (pure) turns the draft into content state: movement, slot and set numbers, the open set's id and detail, phase, rest start and end, and **Up next**. `GuidedLiveActivityController` starts the activity when the guided view opens, updates it with local `Activity.update` calls (stale date = rest end), and ends it on Save or Skip (`SessionCompletionService.complete`) or at launch for a completed session. The intent runs in the app process and calls `GuidedIntentHandler.onCompleteSet`, which `GuidedSessionCenter` sets at launch. The app target sets `NSSupportsLiveActivities`. No App Group or push is used.
2. **`GuidedSessionCenter`** (iPhone) is the one path for outside changes and the side effects of every guided change: Live Activity, rest notification, and the Watch mirror. The guided view calls `didChange` when the Live Activity content changes (not on every keystroke) and reloads its draft when `externalRevision` bumps.
3. **Watch.** `WatchWorkoutPayload.guided: WatchGuidedPayload?` (current slot position, movement, `setIndex`, `setCount`, `setId`, `phase`, `restEndsAt`, set detail) comes from the same content as the Live Activity. **Set done** sends `WatchPhoneCommand.completeSet` with the `setId`. Both fields are optional, so `payloadVersion` stays 1 and older Watch builds keep decoding.
4. **Android ongoing notification.** `ui/session/GuidedSessionController` (app-wide, on `SweatBuddyApp.guided`) posts the `guided_session` notification from `GuidedNotificationContent` (pure) with a count-down chronometer during rest and **Set done** / **Skip rest** actions to `GuidedActionReceiver`. It schedules an inexact rest-end alarm (`AlarmManager.setAndAllowWhileIdle`) that ticks the draft and posts **Rest done** on the `guided_rest_done` channel. Actions apply to the saved draft and emit `changes`, so an open guided screen reloads. `POST_NOTIFICATIONS` is requested the first time the guided screen opens on Android 13 and later. Save or Skip removes the notification and alarm.

## Adaptation flow

1. Today loads the day’s `Workout` slots.
2. Active gym comes from `UserSettings.activeGymId` (fallback: default gym).
3. `WorkoutAdaptation.render` runs `ScalingPresetOverlay`, which constrains the gym profile for the last-used Today preset, calls `SessionOverlay.render` / `AdaptationEngine`, then applies load bias and, for **Scaled**, Starting-level volume.
4. **Session overlay.** When `Workout.unavailableEquipmentKeys` is not empty, `SessionOverlay` renders twice: once on the gym's `GymInventoryProfile`, once on `profile.excluding(takenKeys)`. A swapped-in movement with no loadable gear drops the planned movement's trailing ` · 30 lb` stamp (`PrescriptionTuning.removingStamp`), on either render. A slot whose movement differs gets `takenEquipmentKeys` (the taken gear the gym-only render needed), so `AdaptedSlot.reason` is `takenThisSession`. Other substituted slots keep `gymLacksEquipment`. `excluding` only removes keys and their attribute values, so the overlay can never add gear. `AdaptationEngine` itself is unchanged.
5. UI shows `renderedMovementName` and, when substituted, `adaptedLabel`: `Adapted · was …` (gym lacks it) or `Swapped · bench taken` (taken this session).
6. Slots are **never omitted** — equipped keep → substitution table → same-pattern fallback → last-resort same-pattern movement.

Today, Log suggestions, the Watch payload (`WatchSessionBuilder`), and the scaling check (`ScalingEvaluator`) all go through `WorkoutAdaptation`, so they see the same swaps and the same scaling preset. The preset is remembered per gym and never rewrites stored slots. `BusyGymService` writes the overlay (normalized to keys this gym stores, never `floor_space`, only while the session is not completed). `WorkoutRebuildService` carries it onto a rebuilt day. Android mirrors this with `domain/SessionOverlay.kt`, `data/BusyGymRepository.kt`, and Room `workouts.unavailableEquipmentJson` (schema v3).

Helpers: `GymFactory` (templates, active/default gym), `WorkoutAdaptation` (overlay + scale convenience), `WeekPlanSeeder` / `TodaySessionSeeder` / `GymSeedData` / `SeedData`.

## Movement guide

Guide content is one bundled JSON file, `content/movement-guides.json`, shared by iPhone (bundle resource) and Android (extra assets directory). There is no model or schema change; content is read-only and keyed by `movementKey`.

- `MovementGuideCatalog` (Swift and Kotlin) decodes the file once and looks up a guide, a glossary term, or the first cue.
- `GuideOptionResolver` turns each easier or harder option into a title plus the equipment it needs, then compares that with the active gym's enabled equipment (`GymInventoryProfile.enabledKeys`) to label it **Available here** or **Needs: …**.
- `AdaptationExplanation` builds the Adapted sentence from the rendered movement's pattern and the original movement's equipment that the gym lacks, falling back to the substitution's `notes`.
- iPhone views live in `Garage/Views/Guide/` (`MovementGuideSheet`, `FormCheckView`, `MovementGuideListView`, `GlossaryView`, `GlossaryInfoButton`, `PatternArtView`). `TodaySlotRow` owns the Guide menu and the Adapted alert. Form Check is a sheet from Today and from the guided session; it is not a tab. Pattern art is six SVG template images in the asset catalog (`PatternSquat` … `PatternCore`); Android uses vector drawables with the same path data (`pattern_*.xml`).
- `WatchSessionBuilder` adds the first cue to each `WatchSlotPayload.cue` (optional, so older Watch builds still decode).

Authoring rules: [docs/movement-guide-content.md](docs/movement-guide-content.md).

## Seeding and first-run onboarding

Seeding order on every launch (`SeedData.seedIfNeeded`, Android `TrainingRepository.seedIfNeeded`):

1. Settings row, equipment catalog, movements, and substitutions.
2. `OnboardingService.markExistingUsersComplete` (Android `TrainingRepository.markExistingUsersComplete`): if `onboardingCompletedAt` is empty and any gym, workout, or session result exists, stamp it now. Older builds always seeded gyms and a week, so upgrading users never see setup. Android's Room `MIGRATION_4_5` also stamps existing rows.
3. If setup is still pending, stop: no sample gyms, no week. `RootView` (Android `SweatBuddyRoot`) shows `OnboardingView` / `OnboardingScreen` instead of the tabs. `WeekPlanSeeder.ensureCurrentWeek` and Android `ensureCurrentWeek` also return early until setup is done.
4. Otherwise seed sample gyms if none exist, then fill the current week.

Setup outcomes (`OnboardingService`, Android `OnboardingRepository`):

- **Finish** saves methodology, fitness level, `trainingDaysPerWeek` (clamped 2–6), and the default time bias; creates one gym from the template and the optional equipment selection (template rows outside the selection stay as disabled rows) or reuses an existing gym on **Run setup again**; makes it active (and default when it is the only gym); stamps `onboardingCompletedAt`; then runs `WeekPlanGenerator.generateCurrentWeek`.
- **Skip** stamps `onboardingCompletedAt`, seeds the three sample gyms, and fills the default week, exactly like earlier builds.
- `GarageModelContainer.make(inMemory: true)` skips setup by default so previews and tests keep sample data; `make(inMemory: true, skipOnboarding: false)` gives a fresh-install store. `-GarageSkipOnboarding` does the same for screenshot runs, and `-GarageOnboardingStep 1…4` opens setup on a given step.

New iPhone files live under `Garage/Views/Onboarding/` plus `Services/OnboardingService.swift` and `Services/TrainingDaySchedule.swift`. Android adds `ui/onboarding/` (`OnboardingScreen`, `OnboardingViewModel`, `SetupAgainSection`), `data/OnboardingRepository.kt`, and `domain/Onboarding.kt`.

## Generative programming

`WeekPlanGenerator` builds a Mon–Sun prescribed plan beyond static seed templates:

1. **Inputs** — Settings `TrainingMethodology` or a day’s override, `FitnessLevel`, active gym inventory + attribute profile (`GymFactory.activeGym` → `GymInventoryProfile`), recent `SessionResult` / `SlotResult` movement keys (~21 days).
2. **Blueprints** — per-methodology day shapes (pattern slots + preferred movement keys + prescriptions). Descriptive titles only.
3. **Scale** — fitness adjusts volume, planned minutes, effort language, and the starting load target. Time bias then rewrites planned minutes and timed prescriptions. Load bias is applied at Today render after gym retune, stepping only within stored inventory values.
4. **Selection** — for each slot, score catalog movements by preferred key, gym-equipped, detailed weight/height sets, and not-recently-logged; stamp free-weight / box prescriptions via `PrescriptionTuning`. Barbell lifts get no stamp: a plate size is not a working load. `PrescriptionTuning.removingPlateSizeStamp` drops a trailing load lighter than the gym's lightest bar from older barbell plans at render time; coach loads at or above the bar stay, and load bias never steps a barbell load into plate sizes.
5. **Safety** — completed workouts (and their results) are never overwritten; incomplete days may refresh after explicit confirm in Week/More (`GenerateWeekSection`). Generate week keeps per-day methodology overrides.
6. **Days per week** — `TrainingDaySchedule` (same tables in Kotlin) maps weekdays to blueprint days. `trainingDaysPerWeek == 0` keeps the seven-day blueprint unchanged. For 2–6 it takes that many blueprint days from a per-methodology priority list, keeps their blueprint order, and places them on fixed weekdays (2: Mon Thu, 3: Mon Wed Fri, 4: Mon Tue Thu Fri, 5: Mon Tue Thu Fri Sun, 6: Mon–Fri + Sun); other days become Rest. Generated days use the settings default time bias from setup.
7. **Adaptation** — generation does **not** bake substitutions into storage. Today still runs `AdaptationEngine` for the active gym at render time, retunes loads/heights to inventory, then applies the saved load bias.

Initial empty-week fill remains `WeekPlanSeeder` for Skip and existing users. After setup with a days-per-week choice, `WeekPlanSeeder` fills missing days with `WeekPlanGenerator.fillMissingDays` instead, and today's rebuild (methodology or fitness change) follows the same schedule, so a Rest day stays Rest. Generate week replaces incomplete days with the richer plan.

## Coach import

`CoachImportService` + `CoachImportPayload` parse portable JSON (`format: garage.coach.import`, version `1`):

1. **Entry** — More → Coach import: paste JSON or `.fileImporter` a `.json` file.
2. **Preview** — lists insert / skip / replace outcomes for workouts and optional gyms without mutating the store until confirm.
3. **Conflicts** — workout: same `id` or same calendar day; gym: same `id` or same name. Default policy **skip**; optional **replace**. Never wipe-all.
4. **Apply** — inserts `Workout` / `WorkoutSlot` (and optional `Gym` / `GymEquipment`) into SwiftData. Unknown movement keys use file `movementName`/`pattern` when provided; otherwise the slot is skipped with a warning.
5. **Not imported** — session results, HealthKit samples, accounts / live coach push.

Schema + sample: `docs/coach-import-schema.md`, `docs/examples/coach-import-sample.json`.

## iCloud Sync (CloudKit)

`CloudSyncPreferences` (UserDefaults) + `CloudSyncService` + `ModelConfiguration.cloudKitDatabase`:

1. **Default off** — local-only `ModelConfiguration` so simulators and first launches stay simple. `CloudSyncService` only constructs `CKContainer` when the CloudKit entitlement is present (avoids device `SIGTRAP` on free Personal Team builds).
2. **Enable in More** — sets the preference and shows a **restart required** banner. On next launch, `GarageModelContainer.make` opens with `.private(iCloud.com.garage.Garage)`.
3. **Synced entities** — gyms/inventory, settings (including `limitationFlagKeys`), workouts/slots (including `logDraftJSON`), session/slot/set results (and seed catalog rows that share the store). Each new record type (for example `CD_SetResult`) must be deployed to the Production CloudKit schema in the CloudKit Console before a TestFlight or App Store build. Adding `limitationFlagKeys` to `CD_UserSettings`, `warmUpJSON` to `CD_Workout`, and `warmUpStatus` / `warmUpJSON` to `CD_SessionResult` is an additive field deploy, not a new record type.
4. **Not synced** — HealthKit samples. `HealthKitService` talks only to the on-device Health store. Optional `healthKitWorkoutUUID` on a result is just a string marker.
5. **Status UX** — More shows account state (`CKContainer.accountStatus`), network reachability, last remote-change time, and error copy. Offline edits continue against SwiftData.
6. **Fallback** — if CloudKit container setup fails at launch, Sweat Buddy opens a local store and surfaces the error instead of crashing.

Entitlements: `Garage/Garage.entitlements` (`CloudKit` + container id). Capability must also be enabled for the App ID in the developer portal / Xcode Signing & Capabilities.

## Apple Health (HealthKit)

`HealthKitService` is the only HealthKit boundary:

1. **Availability** — `HKHealthStore.isHealthDataAvailable()`; More shows unavailable copy when false.
2. **Auth** — user taps Connect in More; requests workout share + read of workouts / active energy / exercise time. Usage strings live in generated Info.plist keys; capability in `Garage/Garage.entitlements`.
3. **Write** — after Log **Save** / **Skip**, if `appleHealthSyncEnabled` and write auth granted, save an `HKWorkout` (duration = estimated minutes; activity type from methodology). Persist `healthKitWorkoutUUID` on `SessionResult`. Failures never roll back the local result.
4. **Read** — More shows today’s exercise minutes / active energy (when Health returns them) and a short recent-workouts list. Apple does not expose read-grant status; empty lists are treated as no visible data.

## Apple Watch companion

Phone owns planning, adaptation, logging persistence, HealthKit, and CloudKit. Watch is glanceable:

1. **Publish** — `WatchSessionBuilder` builds `WatchTodayPayload` (active gym name + adapted slots, each with an optional `lastTime` line from `LastTimeService`; `loggedScore` is nil when unscored) after Today refreshes; `PhoneWatchBridge` calls `WCSession.updateApplicationContext`.
2. **Shared types** — `GarageShared/WatchSessionPayload.swift` is compiled into both targets.
3. **Commands** — Watch sends `startSession` (persists `Workout.startedAt`), `completeSimple` (optional score, no set rows), `openFullLog`, or `finishCelebration` (records time domains on **Completed** and writes the scaling fit). Completions reuse `SessionCompletionService` (same path as phone Log, including optional HealthKit write). `openFullLog` sets `pendingOpenLogWorkoutId` so Today presents `LogResultsView` with that workout. After phone **Save** / **Skip**, and after Watch simple Complete while Sweat Buddy is in the foreground, the phone shows the full **Session complete** celebration. Watch shows the compact celebration after a wrist save and after a phone save that completes the mirrored session. **Completed** is the only exit. If that save set a new record, **New best** follows. **Scaling** then shows time and load fit and changes nothing. Log **Close** shows neither screen.
4. **Non-goals** — Watch inventory editing, coach import, iCloud/Health settings, complications (see [docs/watch-companion.md](./docs/watch-companion.md)).

## Membership

`EntitlementManager` is the free vs paid check on iPhone (`Garage/Services/EntitlementManager.swift`) and Android (`billing/EntitlementManager.kt`). Free keeps one gym, the generated week, the guided session, and logging. Paid unlocks extra gyms, Progress, limitation flags, Monday review, and conditioning timers. StoreKit 2 reads `com.garage.Garage.monthly` and `com.garage.Garage.lifetime`. Play Billing reads `sweatbuddy_monthly` and `sweatbuddy_lifetime`. The last successful snapshot is cached so an offline launch keeps the previous entitlement. Lifetime is paid forever. The paywall is a sheet with Monthly, Sweat Buddy Lifetime, Restore Purchases, and placeholder Terms and Privacy URLs.

## Visual language

Coal / molten-orange theme from the Ferguson mockup: tokens live in `Garage/Theme/GarageTheme.swift` on iPhone, `WatchTheme` on Watch, Live Activity colors in the widget extension, and `ui/theme/Theme.kt` on Android. Dark-only coal `#141414`, cards `#22211f`, accent `#e83e08` / bright `#ff6a33`, warm off-white text. Display type is bundled **Barlow Condensed** (700–800, uppercase); body/UI is bundled **Barlow** (400–800). Both families are SIL Open Font License 1.1 (`Garage/Fonts/OFL.txt`, Android `licenses/Barlow-OFL.txt`). Brand-forward **Sweat Buddy** wordmark on primary phone screens; compact **SWEAT BUDDY** mark on Watch. Home Screen and Watch display names are Sweat Buddy. No branded methodology company names in UI or seeds.

## Android

`SweatBuddyApp` opens Room, seeds on first launch, and hosts one Compose activity. `SweatBuddyRoot` shows the loading screen, then first-run setup (`OnboardingScreen`) until it finishes or is skipped, then Today, Week, Progress, Gyms, and More.

- `AdaptationEngine`, `WeekPlanGenerator` rules, and coach import follow the iPhone behavior on `main`.
- Log uses its own `ui/log/LogViewModel` and `data/SetLogRepository` (drafts in `workouts.logDraftJson`, last-time hints, effort scale). `TrainingRepository.completeSession` writes `slot_results` with performed and planned movement keys and `set_results` through `SetLogDao`. Results and slot results are written with `@Upsert`, never `REPLACE`, because REPLACE deletes and reinserts the parent row and cascades away its children.
- Log **Save** and **Skip** persist the Room result first. If **Save sessions to Health** is on and exercise write permission is granted, `HealthConnectService` inserts one exercise session and stores the record id on the result.
- More shows Health Connect as **Not available**, **Not connected**, **Access denied**, or the connected toggle and light readout.
- The finish moment is still the short **Session logged** card, then **Scaling**. iPhone and Watch use **Session complete**, **Completed**, **New best**, then **Scaling**.
- Room schema version 2 adds fitness, methodology override, time/load bias, Android `startedAt`, duration, and scaling-fit fields, with a real migration from version 1. Version 3 adds `workouts.unavailableEquipmentJson` for the session-only Busy gym overlay. Version 4 (`MIGRATION_3_4`) adds `set_results` (foreign key to `slot_results` with `ON DELETE CASCADE`), `slot_results.plannedMovementKey` / `plannedPrescription` plus an index on `movementKey`, `workouts.logDraftJson`, and `user_settings.effortScaleKey` (default `rir`). Version 5 (`MIGRATION_4_5`) adds `user_settings.onboardingCompletedAt`, `trainingDaysPerWeek`, and `defaultTimeBias`, and marks existing installs onboarded. Version 9 (`MIGRATION_8_9`) adds `user_settings.scalingPresetByGym` for the last-used Today scaling preset. Schemas are exported to `android/app/schemas/`; `AppDatabase.ALL_MIGRATIONS` lists every migration and `MigrationTest` checks them on the JVM.
- Compose UI is split per screen: `ui/MainShell.kt` hosts the tabs, and `ui/onboarding/`, `ui/today/`, `ui/session/` (guided session), `ui/week/`, `ui/log/`, `ui/progress/`, `ui/gyms/`, `ui/more/`, `ui/guide/`, and `ui/components/` hold the screens and shared pieces.
- The guided session has its own `ui/session/GuidedSessionViewModel` on top of `SetLogRepository` (same draft, plus a 0.5 s ticker for the timers). `SetLogRepository.openSession` also returns the plate math inventory for each barbell movement.
- Progress uses `ui/progress/ProgressViewModel`, `data/ProgressRepository`, and `data/ProgressDao` (read-only queries; no schema change), with the same rules as iPhone in `domain/Progress.kt`, `domain/OneRepMax.kt`, and `domain/PersonalRecords.kt`.
- The movement guide reads `assets/movement-guides.json` through `MovementGuideStore` and the same `MovementGuideCatalog`, `GuideOptionResolver`, and `AdaptationExplanation` rules as iPhone (`domain/MovementGuide.kt`).

See [docs/android-setup.md](./docs/android-setup.md).

## Tests

- **iPhone:** `GarageTests` is an XCTest bundle hosted in `Garage.app` (`@testable import Garage`). It covers `SlotValueParser`, `AdaptationEngine` against seeded gyms, `WorkoutScaler`, movement guide content rules, `GuideOptionResolver`, the Equipment taken overlay, set logging (`PrescriptionParser`, `SetSummaryFormatter`, `LegacyLoadInterpreter`, `LastTimeService`, record rules, and saving the performed movement with its plan), the guided session (`PlateMathTests`, `RestDefaultsTests`, `GuidedSessionStateTests`), Progress (`OneRepMaxEstimatorTests`, `ProgressServiceTests`), first-run onboarding with the days-per-week schedule (`OnboardingTests`), membership (`EntitlementLogicTests`, `StoreKitEntitlementTests` against `SweatBuddy.storekit`), limitation flags (`LimitationRulesTests`), warm-up (`WarmUpGeneratorTests`), and Monday review (`MondayReviewTests`), and conditioning timers (`ConditioningTimerTests`), using `GarageModelContainer.make(inMemory: true)`. While hosting XCTest on the simulator, `CloudSyncService` skips `CKContainer` because unsigned test builds have no CloudKit entitlement.
- **Android:** JVM tests only (`ParityTest`, `MovementGuideParityTest`, `BusyGymParityTest`, `OnboardingParityTest`, `SetLoggingParityTest`, `GuidedSessionParityTest`, `ProgressParityTest`, `PersonalRecordsParityTest`, `EntitlementParityTest`, `LimitationParityTest`, `WarmUpParityTest`, `MondayReviewParityTest`, `ConditioningTimerParityTest`, Robolectric `MigrationTest`, `BusyGymRepositoryTest`, `OnboardingRepositoryTest`, `SetLogRepositoryTest`, and `ProgressRepositoryTest`), so verification needs no emulator.
- Shared rules use the same input tables on both platforms. See [docs/testing.md](docs/testing.md).

## Out of scope (current tree)

- Custom accounts / multiplayer / live coach push
- ML / remote model-based programming
- Location-based gym detection
- Health background delivery / clinical records
- Cross-user shared CloudKit databases
- Watch complications, Watch set entry beyond **Set done**, and Live Activity push updates from a server
- Wear OS, Android backup, and moving logged results between phones
- Conditioning timers (paid check exists; the feature does not)

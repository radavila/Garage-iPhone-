# Android setup (Sweat Buddy)

The Android phone app lives in [`android/`](../android/). The user-visible name is **Sweat Buddy**. The application id is `com.sweatbuddy.app`. It does not reuse the iPhone bundle id `com.garage.Garage`.

Android matches the iPhone training loop for first-run setup, Today, Week, Generate week, set-level Log (set rows, optional effort, last time, autosaved drafts, optional score) with Save / Skip / Close, the **Progress** tab (history, session detail, PR board with estimated 1RM, movement charts, weekly volume, and gym, range, and pattern filters), Gyms and adaptation, Settings methodology, fitness level, per-workout methodology, time and load scaling, session-only **Equipment taken** and **Busy gym** swaps, coach import, a local Room store, an optional Health Connect workout write, and Google Play Billing for Monthly (`sweatbuddy_monthly`) and Sweat Buddy Lifetime (`sweatbuddy_lifetime`). Progress and adding a second gym stay locked until Play reports an active purchase or the offline cache still says paid. The finish moment is the short **Session logged** card, then **Scaling**. iPhone and Watch use the **Session complete** celebration instead. Limitation flags are paid and use the same Play entitlement as Progress. Room migrates every older schema to the current version (10, which adds timer-cue settings; 9 added `user_settings.scalingPresetByGym`; 8 added conditioning score columns on session results; 7 added warm-up JSON on workouts and session results; 6 added `user_settings.limitationFlagKeys`; 5 added the onboarding settings; 3 added `workouts.unavailableEquipmentJson` for taken equipment, and 4 added set-level logging) so gyms and logs survive the upgrade. Today and the guided session show the same collapsed 5–8 minute warm-up strip as iPhone, expanding to the compact checklist. Paid Monday review opens from Progress and on Monday, with the same Accept / Keep as-is adjustment and an optional local Monday notification. Paid conditioning timers run on the guided session (intervals, as many rounds as possible, for time, and station rotation) and keep an ongoing notification with **Round done**. Start countdown, beeps, and spoken cues match iPhone; **More → Timer cues** stores the toggles. Room schema 10 adds those timer-cue columns. Room schema 8 adds conditioning score columns on session results. Today has the same **Rx / Scaled / DB-only / Bodyweight** scaling presets as iPhone. Room schema 9 adds `user_settings.scalingPresetByGym` so the last-used preset is remembered per gym. Every schema version is exported to `android/app/schemas/` and covered by `MigrationTest`. Android records session start when **Complete** is tapped and writes duration at Save or Skip.

## Requirements

- JDK 17 or newer
- Android SDK with platform 36, build-tools 36, platform-tools, and an emulator or device at **API 26+**
- First distribution is a debug install. Play Billing is wired, but a real purchase needs the Play Console products in the README membership checklist.

```bash
cd android
./gradlew :app:assembleDebug :app:testDebugUnitTest
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n com.sweatbuddy.app/.MainActivity
```

On first launch the app seeds the same equipment, movements, and substitutions as iPhone, shows a short Sweat Buddy loading screen, then opens first-run setup: **Goal**, **Experience**, **Where you train**, **Schedule**, and **Train around**. **Generate my first week** creates the gym, makes it active, generates the week, and opens Today. **Skip** seeds the same sample gyms and current-week sessions as earlier builds. **More → Run setup again** reopens the steps. Upgrading installs are marked onboarded by `MIGRATION_4_5` and never see setup.

## Health Connect

Health Connect is the Android equivalent of the iPhone Apple Health workout write. It is optional. Training and logging work when it is unavailable or denied.

| Device | What More shows |
|---|---|
| Android 14 (API 34) and higher | Health Connect is part of the system. **Connect Health Connect** requests exercise write access. A grant turns on **Save sessions to Health**. |
| Android 9 through 13 | Install or update the Health Connect app. If it is missing, More shows **Not available**. |
| Android 8 (API 26–27) | More shows **Not available**. Save and Skip still store the local result. |

After Log **SAVE RESULT** or **Skip**, the Room result is saved first. If the toggle is on and write permission is granted, Sweat Buddy inserts one `ExerciseSessionRecord`:

- End time is the local completion time.
- Duration is `max(estimatedMinutes, 1)`. This is the plan estimate, matching iPhone.
- Title is the workout title.
- Strength, Hypertrophy, Power, and General conditioning use `EXERCISE_TYPE_STRENGTH_TRAINING`. Endurance uses `EXERCISE_TYPE_OTHER_WORKOUT`. HIIT · fat loss uses `EXERCISE_TYPE_HIGH_INTENSITY_INTERVAL_TRAINING`.
- Energy, distance, heart rate, and route are omitted.
- The session result id is the client record id. The Health Connect record id is stored on the Android result and is not written again.

**Close** writes nothing. A failed insert leaves the local result saved.

More can also read recent exercise sessions, today’s exercise duration, and today’s active calories when those read permissions are granted. Read permission is separate from the write.

Manifest permissions: `WRITE_EXERCISE`, `READ_EXERCISE`, `READ_ACTIVE_CALORIES_BURNED`, `VIBRATE` (rest-end vibration in the guided session; granted at install), and `POST_NOTIFICATIONS` (the ongoing guided notification and **Rest done**; Android 13 and later ask the first time the guided screen opens). `GuidedActionReceiver` is a non-exported receiver for the notification actions and the rest-end alarm. The alarm is inexact (`setAndAllowWhileIdle`), so no exact-alarm permission is declared. The privacy rationale activity is `PermissionsRationaleActivity`.

## What stays on iPhone

- Apple Watch companion. Wear OS is out of Android v1.
- iCloud / CloudKit sync. The Android Room database is local and separate. An iPhone with CloudKit on does not sync to Android.
- Logged results do not transfer from iPhone. Coach import moves plans and gyms only, through `garage.coach.import` version 1.

## Code layout

| Path under `app/src/main/java/com/sweatbuddy/app/` | Holds |
|---|---|
| `ui/SweatBuddyRoot.kt` | Theme, loading screen, and the switch into onboarding or `MainShell` |
| `ui/onboarding/` | `OnboardingScreen`, `OnboardingViewModel`, `SetupAgainSection` (More) |
| `ui/MainShell.kt` | Bottom tabs, sheets, and dialogs that span screens |
| `ui/today/` | `TodayScreen` (**Start session** / **Log without guide** / **Form check**), `TodaySlotRow` (with its actions menu), `GymSwitcherDialog`, `TakenEquipmentDialog` (Equipment taken and Busy gym) |
| `ui/session/` | `GuidedSessionScreen` (full-screen guided session over Today, including **Form check**), `GuidedSessionViewModel` (draft-backed state and the timer ticker), `RestAlert` (tone and vibration at rest end), `GuidedSessionController` + `GuidedNotifier` (ongoing notification, actions, rest-end alarm), `GuidedActionReceiver` |
| `ui/progress/` | `ProgressScreen` (summary, filters, PR board, weekly volume, effort trend, history), `ProgressDetailScreens` (session and movement detail), `ProgressCharts` (Compose `Canvas` bar and line charts, no chart library), `ProgressViewModel` |
| `ui/week/`, `ui/log/`, `ui/gyms/`, `ui/more/` | One folder per screen. `ui/log/` holds `LogScreen`, `SetRow`, and `LogViewModel`; `ui/more/LoggingSection.kt` is More → Logging |
| `ui/guide/` | Movement guide, Form check, guide list, Terms glossary, pattern art, and `MovementGuideStore` (reads the shared JSON from assets) |
| `ui/theme/` | Coal / orange tokens, Barlow and Barlow Condensed, card modifiers |
| `ui/components/` | `Wordmark`, `PrimaryButton`, `GhostButton`, `Field` |
| `data/` | Room entities, DAOs (`TrainingDao`, `SetLogDao`, `ProgressDao`), migrations, `TrainingRepository`, `OnboardingRepository`, `SetLogRepository` (Log drafts, last time, effort scale, plate math inventory), `BusyGymRepository`, `ProgressRepository` (read-only snapshots for Progress), `GuidedSessionState` (guided progress inside the Log draft) |
| `domain/` | Catalog, adaptation, scaling, week plans, onboarding schedule (`TrainingDaySchedule`), coach import, movement guide rules (`MovementGuide.kt`), Form check cue cycling (`FormCheck.kt`), set logging rules (`SetLogging.kt`), rest defaults and plate math (`GuidedSession.kt`), Progress rules (`Progress.kt`, `OneRepMax.kt`), record rules (`PersonalRecords.kt`) |

New features add their own folder, ViewModel, and DAO or repository file. See [testing.md](./testing.md).

The movement guide content is not copied into `android/`. `app/build.gradle.kts` adds the repo-root `content/` folder as an extra `main` assets directory, so `content/movement-guides.json` ships as `assets/movement-guides.json` and iPhone and Android always read the same file. Pattern illustrations are vector drawables (`res/drawable/pattern_*.xml`) that use the same path data as the iPhone SVG assets.

## Parity and tests

Shared catalog and behavior checks live in `android/app/src/test/java/com/sweatbuddy/app/ParityTest.kt`. They lock the seed counts, the six methodology labels, the four fitness-level labels, hotel-gym adaptation of Row to Run, bounded time and load scaling, and the coach-import sample. The iPhone `GarageTests` target checks the same tables. `OnboardingParityTest.kt` locks the days-per-week schedule (same tables as iPhone `OnboardingTests`), and Robolectric `data/OnboardingRepositoryTest.kt` covers Skip, Finish, Run setup again, and the existing-user rule against an in-memory Room database.

`MovementGuideParityTest.kt` reads `content/movement-guides.json` from the repo path and runs the same content rules and tables as the iPhone `MovementGuideContentTests` and `GuideOptionResolverTests`: every catalog movement has a guide, three cues, valid easier and harder keys, no banned or medical terms, home garage versus hotel availability labels, and the Adapted sentence.

`BusyGymParityTest.kt` uses the same table as iPhone `SessionOverlayTests`: bench taken in a home garage swaps Bench press to Dumbbell press, Quiet corner keeps every slot in its pattern with free gear only, Cardio taken swaps Row and Bike to Run, Reset restores the original render, and labels read **Swapped · … taken** or **Adapted · was …**.

Set logging parity lives in `SetLoggingParityTest.kt` with the same input tables as the iPhone tests:

| Rule | iPhone | Android |
|---|---|---|
| Prescription → planned set rows | `PrescriptionParser` | `PrescriptionParser` |
| Completed sets → summary text | `SetSummaryFormatter` | `SetSummaryFormatter` |
| Old free text → estimated sets | `LegacyLoadInterpreter` | `LegacyLoadInterpreter` |
| Last time line | `LastTimeService` | `LastTimeService` |
| Effort scale (stored as RPE) | `EffortScale` | `EffortScale` |
| Record rules (load, reps at best load, time, score) | `PersonalRecordService` / `SlotRecordRules` | `PersonalRecords.kt` (`PersonalRecordsParityTest`); the **New best** screen itself is still iPhone-only |

Progress parity lives in `ProgressParityTest.kt` with the same tables as iPhone `OneRepMaxEstimatorTests` and `ProgressServiceTests`: Epley values, the reps-in-reserve adjustment and cap, sets over 10 reps excluded, barbell only, the gym filter including deleted and unknown gyms, 8-week and 6-month ranges on Monday weeks, the pattern filter, PR board values and order, legacy rows marked estimated, metric choice per movement, weekly volume buckets, average RPE by week and by movement, and the this-week summary. Robolectric `data/ProgressRepositoryTest.kt` reads set rows, legacy text, and a deleted gym out of Room into the same snapshots.

Form Check parity lives in `FormCheckParityTest.kt` with the same tables as iPhone `FormCheckRulesTests`: cue cycling wraps, and the initial movement prefers the requested key, then today's session, then the catalog.

Guided session parity lives in `GuidedSessionParityTest.kt`, with the same tables as iPhone `PlateMathTests`, `RestDefaultsTests`, and `GuidedSessionStateTests`:

| Rule | iPhone | Android |
|---|---|---|
| Plates per side from the gym's bar and plates | `PlateMath`, `PlateInventory` | `PlateMath`, `PlateInventory` |
| Rest by methodology | `RestDefaults` | `RestDefaults` |
| Guided state machine (draft-backed) | `GuidedSessionState` | `GuidedSessionState` |
| Rest end while the app is open | Haptic and sound | Tone and vibration (`VIBRATE` permission) |
| Rest end in the background | Local notification and the Live Activity | Ongoing notification with a countdown, plus a **Rest done** alert from an inexact alarm |
| **Set done** outside the app | Live Activity (Lock Screen, Dynamic Island) and Watch | Ongoing notification actions **Set done** and **Skip rest** |
| Repeated or late outside tap | Ignored (`completeSetExternally` checks the set id) | Ignored (same rule) |
| Barbell prescriptions | No plate-size stamp (`PrescriptionTuning`, `BarbellStampTests`) | Same (`BarbellStampParityTest`) |

`data/MigrationTest.kt` runs under Robolectric on the JVM. It writes version 1 rows and migrates to version 2, writes version 2 rows and migrates to version 3 (nothing taken on existing workouts), migrates version 1 rows through version 4 and checks that version 4 keeps existing results and adds an empty `set_results`, migrates version 4 to 5 (existing users marked onboarded with the built-in week), validates each step against the exported schema, and opens a version 1 database through `AppDatabase.ALL_MIGRATIONS`. `data/BusyGymRepositoryTest.kt` checks that the overlay is saved on the workout and never changes the gym's equipment rows. No emulator is needed; see [testing.md](./testing.md). `data/SetLogRepositoryTest.kt` proves that re-saving a result or slot result keeps its set rows, that Save records the performed (adapted) movement with its planned key, that drafts reopen, that an Equipment taken swap clears only that slot's draft sets, and that last time reads saved sets.

Stimulus language stays movement patterns and equipment. Methodology labels are Strength, Hypertrophy, Power, General conditioning, Endurance, and HIIT · fat loss.

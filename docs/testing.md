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

Run on a Mac (Xcode 16 or newer) with signing off:

```bash
xcodebuild test \
  -project Garage.xcodeproj -scheme Garage \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= DEVELOPMENT_TEAM=
```

Pick any installed simulator for `-destination` (`xcrun simctl list devices available`).

Unsigned builds (`CODE_SIGNING_ALLOWED=NO`) carry no CloudKit entitlement. When the simulator app is hosting XCTest, `CloudSyncService` treats CloudKit as unavailable and never creates a `CKContainer`, so the test host launches instead of crashing in `GarageApp.init`. Signed simulator runs outside tests still use CloudKit as before.

Writing tests:

- Use `GarageModelContainer.make(inMemory: true)` for SwiftData. It seeds the catalog, movements, substitutions, sample gyms, and the current week, and never touches CloudKit.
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

Requirements: JDK 17 or newer and an Android SDK with platform 36 (`ANDROID_HOME` or `android/local.properties`).

| Test | Covers |
|---|---|
| `ParityTest` | Seed counts, methodology and fitness labels, hotel-gym adaptation, scaling rules, coach-import sample |
| `MovementGuideParityTest` | Reads `content/movement-guides.json` from the repo path; same content rules and tables as `MovementGuideContentTests` and `GuideOptionResolverTests` |
| `BusyGymParityTest` | Same table as iPhone `SessionOverlayTests` |
| `MigrationTest` (Robolectric) | Room v1 → v2 keeps workouts, slots, results, and settings and fills the new columns; v2 → v3 adds `workouts.unavailableEquipmentJson` as `[]`; a v1 database opens on the latest version through `AppDatabase.ALL_MIGRATIONS` |
| `BusyGymRepositoryTest` (Robolectric) | Taken equipment is saved on the workout, normalized to the gym, frozen after completion, and never changes the gym's equipment rows |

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

A new synced record type also needs the CloudKit schema deployed to Production before a TestFlight or App Store build.

## Parallel work

- Android UI lives in one file per screen under `android/app/src/main/java/com/sweatbuddy/app/ui/<feature>/`. Add a feature's screens, ViewModel, and DAO or repository in new files instead of growing `MainShell.kt`, `AppViewModel.kt`, or `TrainingRepository.kt`.
- The Today slot row is its own view on both phones (`Garage/Views/Today/TodaySlotRow.swift` and `ui/today/TodaySlotRow.kt`), so slot-level actions do not touch the rest of Today.
- Watch payload fields are optional and additive. `WatchTodayPayload.payloadVersion` stays 1 unless a change breaks older Watch builds.

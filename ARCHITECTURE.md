# Architecture

Garage is a single-target SwiftUI iOS app. Persistence is **SwiftData** on device. There is no network layer in Phases 1–4 / 5a.

## Runtime shape

```
GarageApp
  └─ ModelContainer (seed on launch)
       └─ ContentView (TabView)
            ├─ TodayView      → AdaptationEngine + LogResultsView
            ├─ WeekView       → week plan query
            ├─ GymsView       → create / edit / default / delete
            └─ MoreView       → methodology + Apple Health + catalog
```

## SwiftData models (high level)

| Model | Role |
|---|---|
| `EquipmentCatalogItem` | Stable equipment keys shared by inventories & movement tags |
| `Movement` | Name, pattern (`squat` \| `hinge` \| `press` \| `pull` \| `monostructural` \| `core`), `requiredEquipmentKeys` |
| `UserSettings` | `methodologyKey`, `activeGymId`, `appleHealthSyncEnabled` |
| `Workout` / `WorkoutSlot` | Planned session + ordered slots |
| `SessionResult` / `SlotResult` | Logged score + per-slot loads/notes; **`gymId`** + optional **`healthKitWorkoutUUID`** |
| `Gym` / `GymEquipment` | Named profile + toggleable inventory from a template |
| `MovementSubstitution` | Priority-ordered from→to movement swaps |

## Adaptation flow

1. Today loads the day’s `Workout` slots.
2. Active gym comes from `UserSettings.activeGymId` (fallback: default gym).
3. `AdaptationEngine.render(slots:gym:movements:substitutions:)` returns `[AdaptedSlot]`.
4. UI shows `renderedMovementName` and, when substituted, `adaptedLabel` (`Adapted · was …`).
5. Slots are **never omitted** — equipped keep → substitution table → same-pattern fallback → last-resort same-pattern movement.

Helpers: `GymFactory` (templates, active/default gym), `WorkoutAdaptation` (context convenience), `WeekPlanSeeder` / `TodaySessionSeeder` / `GymSeedData` / `SeedData`.

## Apple Health (HealthKit)

`HealthKitService` is the only HealthKit boundary:

1. **Availability** — `HKHealthStore.isHealthDataAvailable()`; More shows unavailable copy when false.
2. **Auth** — user taps Connect in More; requests workout share + read of workouts / active energy / exercise time. Usage strings live in generated Info.plist keys; capability in `Garage/Garage.entitlements`.
3. **Write** — after Log **Save** / **Skip**, if `appleHealthSyncEnabled` and write auth granted, save an `HKWorkout` (duration = estimated minutes; activity type from methodology). Persist `healthKitWorkoutUUID` on `SessionResult`. Failures never roll back the local result.
4. **Read** — More shows today’s exercise minutes / active energy (when Health returns them) and a short recent-workouts list. Apple does not expose read-grant status; empty lists are treated as no visible data.

## Visual language

Charcoal / steel theme (`GarageTheme`). Brand-forward **Garage** wordmark on primary screens. No branded methodology company names in UI or seeds.

## Out of scope (current tree)

- Cloud sync, accounts, coach import
- Location-based gym detection
- Health background delivery / clinical records

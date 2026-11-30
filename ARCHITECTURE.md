# Architecture

Garage is a single-target SwiftUI iOS app. Persistence is **SwiftData** on device. There is no network layer in Phases 1–4.

## Runtime shape

```
GarageApp
  └─ ModelContainer (seed on launch)
       └─ ContentView (TabView)
            ├─ TodayView      → AdaptationEngine + LogResultsView
            ├─ WeekView       → week plan query
            ├─ GymsView       → create / edit / default / delete
            └─ MoreView       → methodology picker (UserSettings)
```

## SwiftData models (high level)

| Model | Role |
|---|---|
| `EquipmentCatalogItem` | Stable equipment keys shared by inventories & movement tags |
| `Movement` | Name, pattern (`squat` \| `hinge` \| `press` \| `pull` \| `monostructural` \| `core`), `requiredEquipmentKeys` |
| `UserSettings` | `methodologyKey`, `activeGymId` |
| `Workout` / `WorkoutSlot` | Planned session + ordered slots |
| `SessionResult` / `SlotResult` | Logged score + per-slot loads/notes; **`gymId`** on the session |
| `Gym` / `GymEquipment` | Named profile + toggleable inventory from a template |
| `MovementSubstitution` | Priority-ordered from→to movement swaps |

## Adaptation flow

1. Today loads the day’s `Workout` slots.
2. Active gym comes from `UserSettings.activeGymId` (fallback: default gym).
3. `AdaptationEngine.render(slots:gym:movements:substitutions:)` returns `[AdaptedSlot]`.
4. UI shows `renderedMovementName` and, when substituted, `adaptedLabel` (`Adapted · was …`).
5. Slots are **never omitted** — equipped keep → substitution table → same-pattern fallback → last-resort same-pattern movement.

Helpers: `GymFactory` (templates, active/default gym), `WorkoutAdaptation` (context convenience), `WeekPlanSeeder` / `TodaySessionSeeder` / `GymSeedData` / `SeedData`.

## Visual language

Charcoal / steel theme (`GarageTheme`). Brand-forward **Garage** wordmark on primary screens. No branded methodology company names in UI or seeds.

## Out of scope (current tree)

- HealthKit / Apple Health (planned next; not wired)
- Cloud sync, accounts, coach import
- Location-based gym detection

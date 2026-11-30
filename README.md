# Garage

On-device iPhone app for personal strength and conditioning. Plan the week, train today, log results, and (later) adapt workouts to whatever gym you are in.

**Stack:** SwiftUI + SwiftData, local-first  
**Brand:** Garage — methodology-agnostic stimulus language (movement patterns + equipment). No branded gym-company names in UI or seed data.

## Requirements

- macOS with **Xcode 16+** (iOS 17 deployment target)
- iPhone Simulator or a physical iPhone

> **Cloud agents cannot compile or run this iOS app.** Build and preview locally in Xcode / Simulator only.

## Open & run

1. Clone the repo and open `Garage.xcodeproj` in Xcode.
2. Select the **Garage** scheme and an iPhone simulator (e.g. iPhone 16).
3. Press **Run** (⌘R).

On first launch the app seeds:

- Equipment catalog keys (`barbell`, `pull_up_bar`, `rower`, …)
- Movements tagged with patterns: `squat` | `hinge` | `press` | `pull` | `monostructural` | `core`
- `user_settings.methodology_key` defaulting to `general_conditioning`

## Tabs (Phase 1)

| Tab | Status |
|---|---|
| **Today** | Active day’s session; Complete opens Log results (score + per-slot loads/notes) |
| **Week** | Calm Mon–Sun plan with today highlighted |
| **Gyms** | Seeded gym profiles stub (full management UI in Phase 4b) |
| **More** | Training methodology picker (persisted) |

### Gyms + adaptation (Phase 4a data/engine)

- Models: `Gym`, `GymEquipment`, `MovementSubstitution`
- Templates: Full garage gym, Commercial gym, Functional fitness box, Hotel gym, Bodyweight only
- `AdaptationEngine` / `WorkoutAdaptation` render slots for an active gym — **never omits a slot**; marks adaptations for UI
- Logged `SessionResult.gymId` stamps the active gym
- Rich Gyms UI + Today gym switcher: Phase 4b

## Training methodology

Chosen only in **More** (Settings). v1 keys:

| Key | Label |
|---|---|
| `strength` | Strength |
| `hypertrophy` | Hypertrophy |
| `power` | Power |
| `general_conditioning` | General conditioning |
| `endurance` | Endurance |
| `hiit_fat_loss` | HIIT · fat loss |

Changing methodology does not rewrite past results; it affects newly planned/generated sessions later.

## Project layout

```
Garage/
  GarageApp.swift          # @main + SwiftData container
  ContentView.swift        # Tab shell
  Theme/                   # Charcoal / steel look
  Models/                  # SwiftData + methodology enums
  Data/                    # Seed + ModelContainer helper
  Views/                   # Today, Week, Gyms, More
```

## Build phases (roadmap)

1. **App foundation** ← this PR  
2. Today session UI  
3. Week + result logging  
4. Gyms + adaptation engine  
5. Later: HealthKit, sync, richer programming  

## Notes

- Set your Apple **Development Team** in the Garage target signing settings before running on a device.
- Bundle ID default: `com.garage.Garage` (change as needed).

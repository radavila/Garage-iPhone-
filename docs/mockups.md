# Design mockups and screenshots

Phase 0 approved charcoal/steel reference screens for Sweat Buddy. Files live in [`screenshots/`](./screenshots/). Phase 0 PNGs were captured under the former Garage wordmark.

Live UI is now the Ferguson mockup restyle: coal `#141414`, molten orange accent, Barlow Condensed display type, **Sweat Buddy** wordmark. Tokens: `Garage/Theme/GarageTheme.swift` and Android `ui/theme/Theme.kt`.

## Core flow

### Today
Hero session, Sweat Buddy wordmark, collapsed warm-up strip, ordered pattern-tagged slots, Start session, gym control.

![Today](./screenshots/today.png)

### Week
Calm day list for the week (not a dense dashboard), with today highlighted.

![Week](./screenshots/week.png)

### Log results
After-session logging: optional session score plus per-slot set rows; Save result. A successful Save or Skip shows **Session complete** until **Completed**. Log **Close** returns with no celebration.

![Log results](./screenshots/log-results.png)

### Log results · sets (shipped)
Set-level Log on the iPhone simulator: each card shows the performed movement, its Adapted mark and prescription, a **Last time** line with **Fill**, set rows with load stepper, reps, effort chip, and done check, and **+ Set** / **Copy last set** / **All done**. The session score is optional and starts blank.

![Log results with sets](./screenshots/log-sets.png)

### Progress (shipped)
Fifth tab on the iPhone simulator: this week’s sessions, sets, and conditioning minutes; gym, range, and pattern filters; the PR board with best load, estimated 1RM, reps at best load, and fastest time. Values read from older free-text logs carry a **from notes** badge. Tapping a card opens the movement chart; tapping a history row opens the session.

![Progress tab](./screenshots/progress.png)

Live Form check and the Progress effort trend: [form-check.png](./screenshots/form-check.png), [progress-effort.png](./screenshots/progress-effort.png).

![Back squat estimated 1RM chart](./screenshots/progress-movement.png)

## Gyms + adaptation

### Gyms management
Saved gyms (Home Garage default, Hotel Downtown, Travel Box), create-from-template chooser with all five presets, chevrons into inventory edit.

![Gyms management](./screenshots/gyms-management.png)

### Today · Active gym switcher
Today dimmed behind an Active gym sheet; switch gyms with note that switching re-adapts the session.

![Today gym switcher](./screenshots/today-gym-switcher.png)

### Workout adapted
Session at a limited gym (e.g. Hotel Downtown); substituted movements marked **Adapted · was …** — every slot still present, none dropped.

![Workout adapted](./screenshots/workout-adapted.png)

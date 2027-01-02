# Build phases

Product intent lives in the Project store plan; this file maps **what shipped in this repo** vs what’s next.

| Phase | Scope | Repo status |
|---|---|---|
| **1. App foundation** | Tab shell, SwiftData, equipment/movement seeds, methodology in More | Shipped |
| **2. Today** | Day session UI, Complete CTA, gym control placement | Shipped |
| **3. Week + Log** | Week overview, log score + per-slot notes, completion, **Session complete** celebration, **Completed** time domains, **New best** when a record is set | Shipped |
| **4. Gyms + adaptation** | Multi-gym templates, inventory edit, AdaptationEngine, visible Adapted marks, `gymId` on results | Shipped (4a engine + 4b UI) |
| **5a. Apple Health** | HealthKit entitlements + usage strings; write workout after log/skip; read recent activity in More; deny/unavailable UX | Shipped |
| **5b. iCloud Sync** | SwiftData + private CloudKit; More status/toggle/last sync/errors; gyms, settings, workouts, results; Health stays on-device | Shipped |
| **5c. Coach import** | Portable JSON (`garage.coach.import` v1); paste/file in More; preview + skip/replace conflicts; workouts + optional gyms; no wipe-by-default | Shipped |
| **5d. Generative programming** | `WeekPlanGenerator` from methodology + active gym + recent results; Generate week on Week/More with confirm; keep completed; AdaptationEngine still render-time | Shipped |
| **5e. Apple Watch companion** | watchOS target; WatchConnectivity mirror of today + active gym; Start/Complete + simple score; handoff to phone Log | Shipped |
| **6. Android phone** | Sweat Buddy Compose app; Room store; Today / Week / Log / Gyms / Settings; coach import; Health Connect workout write | Shipped |
| **7. Workout scaling** | Fitness level, per-workout methodology, time/load scale, gym-constrained prescriptions, post-workout scaling check on iPhone, Watch, and Android | Shipped |
| **Test harness** | iPhone `GarageTests` target, Room schema export + Robolectric migration tests, Android screens split into per-screen files | Shipped (#20) |
| **8. Movement guide** | On-device guide for every catalog movement from one shared JSON file: cues, faults, gym-aware easier and harder options, pattern art, Terms glossary, Adapted explanations, first cue on Watch | Shipped (#21); catalog now includes the limitation-flag swap movements |
| **9. Busy gym swap** | Session-only Equipment taken and Busy gym overlay; never drops a slot | Shipped (#22) |
| **10. First-run onboarding** | Goal, experience, gym, days per week → first week | Shipped (#23) |
| **11. Set-level logging** | Sets, effort, last time, drafts, optional score; Watch **Last:** line | Shipped (#24) |
| **12. Guided session (in-app)** | **Start session** on Today: one slot at a time, set checklist, rest timer by methodology, plate math from the gym's **Bar weights** and plates, Equipment taken in the session; iPhone and Android | Shipped (#25) |
| **13. Progress** | Fifth tab: history and session detail, PR board with estimated 1RM, per-movement charts, weekly volume by pattern, gym / range / pattern filters, older free-text logs read as **from notes**; iPhone and Android | Shipped (#26) |
| **14. Guided session outside the app** | iPhone Live Activity (Lock Screen, Dynamic Island) with **Set done**, Android ongoing rest notification with **Set done** / **Skip rest**, Watch guided card with **Set done**; barbell prescriptions without plate-size stamps | Shipped (#27) |
| **15. Design restyle** | Coal / orange tokens, Barlow Condensed and Barlow, shared buttons and cards on iPhone, Watch, Live Activity, and Android | Shipped on `cursor/design-restyle-1d69` |
| **16. Membership** | Monthly $28 and Sweat Buddy Lifetime $300; paywall; EntitlementManager; gates for extra gyms and Progress; StoreKit 2 and Play Billing | Shipped on `cursor/monetization-paywall-668c` |
| **17. Limitation flags** | Paid chips for what to train around; AdaptationEngine and WeekPlanGenerator constraints; Today chips; iCloud profile field; Android parity | Shipped on `cursor/limitation-flags-bc7d` |
| **18. Warm-up** | 5–8 minute pattern-based warm-up with check-off on Today and the guided session; skip never misses the workout; persisted with the session log; Watch and Android. The card starts as a collapsed dark strip and expands to the checklist | Shipped on `cursor/warmup-checkoff-1ebb` |
| **19. Monday review** | Paid weekly digest from Progress this-week aggregates; one adjustment with Accept / Keep as-is; optional Monday notification; iPhone and Android | Shipped on `cursor/monday-review-a9c6` |
| **20. Conditioning timers** | Paid interval, as-many-rounds, and for-time clocks on the guided session; scores on the session log; Live Activity, Watch Round done, Android ongoing notification | Shipped |
| **21. Scaling presets** | One-tap Rx / Scaled / DB-only / Bodyweight on Today; render-time overlay on AdaptationEngine; remembered per gym; iPhone and Android | Shipped on `cursor/scaling-presets-d126` |
| **22. Form check + RPE trend** | Form Check from Today and the guided session (one cue, another cue, fault and fix, gym-checked easier/harder); Progress average RPE by week and by movement; no schema change; iPhone and Android | Shipped |
| **23. Warm-up collapsed strip** | Collapsed dark warm-up strip that expands to the checklist | Shipped |
| **24. Timer audio cues** | Start countdown, work/rest beeps, spoken station-rotation cues, settings; iPhone and Android | This change |
| **5. Later** | Multiplayer / live coach push. Wear OS and Android backup stay later. | Not started |

## Stack invariant

Native iPhone + Watch companion, SwiftUI + SwiftData (phone), local-first. Android is a separate Compose + Room phone app. Watch mirrors via WatchConnectivity (no SwiftData on wrist). Optional iCloud Sync via CloudKit stays iPhone-only. Portable coach import is file/paste only and is shared with Android. Generative week plans stay on-device. User-facing brand is **Sweat Buddy** on iPhone, Watch, and Android. Methodology-agnostic copy (no branded gym-company names).

## Design references

Phase 0 mockups: [mockups.md](./mockups.md) · [screenshots/](./screenshots/) · also embedded in the root [README](../README.md). Live UI uses the coal / orange design system from GitHub issue #33 (`GarageTheme`, Android `Theme.kt`, Barlow / Barlow Condensed).

Coach import schema: [coach-import-schema.md](./coach-import-schema.md) · [examples/coach-import-sample.json](./examples/coach-import-sample.json).

Watch companion: [watch-companion.md](./watch-companion.md).

## How to merge to `main`

Phases 1–4 → PR **#7**. HealthKit **#8**. iCloud Sync **#9**. Coach import **#10**. Generative programming + equipment attributes on `main`. Watch companion opens against `main`.

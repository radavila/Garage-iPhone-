# Contributing

## Docs with every check-in

**Every GitHub PR / check-in must update `README.md` and related project docs in the same change** when behavior, setup, or architecture changes (including HealthKit when it lands). Do not leave docs for a follow-up.

## Conventions

- **Stack:** SwiftUI + SwiftData, local-first unless the product plan explicitly adds a backend.
- **Language:** movement patterns + equipment only. Never add CrossFit or other branded methodology company names to UI, copy, seeds, or docs.
- **Methodology:** Settings / More only — not on Today or Week.
- **Adaptation:** never silently drop a slot; mark substitutions with **Adapted · was …**; stamp `gymId` on logged results.
- **HealthKit:** keep permission UX in More; never block local logging if Health is denied/unavailable; document entitlements + usage strings in the same PR.

## Local development

1. Open `Garage.xcodeproj` in Xcode 16+ on a Mac.
2. Run the **Garage** scheme on a simulator.
3. Cloud agents cannot compile iOS — verify on a Mac.

See [ARCHITECTURE.md](./ARCHITECTURE.md), [docs/phases.md](./docs/phases.md) (incl. how to merge tip → `main`), and [docs/mockups.md](./docs/mockups.md) (Phase 0 screenshots under `docs/screenshots/`) for structure and design references.

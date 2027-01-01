# Contributing

## Docs with every check-in

**Every GitHub PR / check-in must update `README.md` and related project docs in the same change** when behavior, setup, or architecture changes (including HealthKit when it lands). Do not leave docs for a follow-up.

## Conventions

- **Stack:** iPhone is SwiftUI + SwiftData, local-first. Android is Kotlin + Compose + Room under `android/`. Optional iCloud Sync uses SwiftData + private CloudKit (no custom backend unless the product plan adds one). Android has no CloudKit equivalent in v1.
- **Brand:** user-facing name is **Sweat Buddy**. Keep internal identifiers (`Garage` targets, bundle IDs, CloudKit container) unless a visible string needs the product name.
- **Language:** movement patterns + equipment only. Never add CrossFit or other branded methodology company names to UI, copy, seeds, or docs.
- **Methodology:** Settings / More is the default. Today and Week may override one incomplete unstarted workout. Do not use branded methodology names.
- **Fitness and scaling:** Fitness level is user-set (Starting, Building, Training, Advanced; default Training). Time and load each move one bounded step. Gym inventory stays a hard constraint. Scaling results show fit only.
- **Adaptation:** never silently drop a slot; mark substitutions with **Adapted · was …**; stamp `gymId` on logged results.
- **HealthKit:** keep permission UX in More; never block local logging if Health is denied/unavailable; document entitlements + usage strings in the same PR. Do **not** push Health samples through CloudKit.
- **iCloud Sync:** keep enable/status UX in More; offline must keep working; document CloudKit container + entitlements in the same PR. Avoid `@Attribute(.unique)` on synced models.
- **Coach import:** portable JSON only for this cut; preview + confirm in More; never wipe local data by default; document schema + sample in the same PR.
- **Membership:** free keeps one gym, the generated week, the guided session, logging, and the warm-up. Gate paid features with `EntitlementManager.canUse`. Limitation flags and Monday review are paid; the warm-up uses flags only when the user is entitled and has set them. Monday review stays on-device. Ask for Monday notification permission only after the person opens a review, never on first launch. User-facing lifetime name is **Sweat Buddy Lifetime**. Keep Terms and Privacy as swappable URLs. Do not invent App Store Connect or Play credentials.
- **Generative programming:** generate prescribed slots from methodology + gym + recent results; confirm before refresh; never overwrite completed/logged sessions; keep AdaptationEngine at render time.

## Local development

1. Open `Garage.xcodeproj` in Xcode 16+ on a Mac.
2. Confirm **HealthKit** and **iCloud (CloudKit)** under Signing & Capabilities; set a Development Team.
3. Run the **Garage** scheme on a simulator or device.
4. Linux cloud agents cannot compile iOS — verify on a Mac (local or cloud).
5. Android: from `android/`, run `./gradlew :app:assembleDebug :app:testDebugUnitTest`. See [docs/android-setup.md](./docs/android-setup.md).
6. A training-rule, catalog, or coach-import change should keep iPhone and Android behavior aligned, or the docs should name the platform gap.

## Tests and data changes

Full commands and checklists: [docs/testing.md](./docs/testing.md).

- **iPhone:** run `xcodebuild test` on the **Garage** scheme (`GarageTests`). Add new Swift files to the Xcode project — app code to **Garage**, tests to **GarageTests**.
- **Android:** run `./gradlew :app:testDebugUnitTest :app:assembleDebug`. No emulator is needed.
- **Parity:** a new shared rule ships with matching iPhone and Android tests that use the same input table. Put Android parity tests for a new feature in their own file (for example `SetLoggingParityTest.kt`).
- **SwiftData:** additive changes only — defaulted or optional attributes, optional relationships with inverses, no renames or `@Attribute(.unique)`. Run the upgrade check from `docs/testing.md`.
- **Room:** one migration per schema change, appended to `AppDatabase.ALL_MIGRATIONS`, with the exported `android/app/schemas/…/<version>.json` committed and a `MigrationTest` case. If two pull requests claim the same version, the later merge renumbers.
- **Structure:** add a feature's Android screens, ViewModel, and DAO in new files under `ui/<feature>/` and `data/` instead of growing `MainShell.kt`, `AppViewModel.kt`, or `TrainingRepository.kt`.

See [ARCHITECTURE.md](./ARCHITECTURE.md), [docs/phases.md](./docs/phases.md), and [docs/mockups.md](./docs/mockups.md) for structure and design references. Visual tokens live in `Garage/Theme/GarageTheme.swift` and Android `ui/theme/Theme.kt`. Live screenshots are under `docs/screenshots/`.

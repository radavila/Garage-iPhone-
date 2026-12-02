# Build phases

Product intent lives in the Project store plan; this file maps **what shipped in this repo** vs what’s next.

| Phase | Scope | Repo status |
|---|---|---|
| **1. App foundation** | Tab shell, SwiftData, equipment/movement seeds, methodology in More | Shipped |
| **2. Today** | Day session UI, Complete CTA, gym control placement | Shipped |
| **3. Week + Log** | Week overview, log score + per-slot notes, completion | Shipped |
| **4. Gyms + adaptation** | Multi-gym templates, inventory edit, AdaptationEngine, visible Adapted marks, `gymId` on results | Shipped (4a engine + 4b UI) |
| **5a. Apple Health** | HealthKit entitlements + usage strings; write workout after log/skip; read recent activity in More; deny/unavailable UX | Shipped |
| **5b. iCloud Sync** | SwiftData + private CloudKit; More status/toggle/last sync/errors; gyms, settings, workouts, results; Health stays on-device | Shipped |
| **5. Later** | Coach import, richer generative programming, multiplayer | Not started |

## Stack invariant

Native iPhone, SwiftUI + SwiftData, local-first. Optional iCloud Sync via CloudKit. Methodology-agnostic copy (no branded gym-company names).

## Design references

Phase 0 mockups: [mockups.md](./mockups.md) · [screenshots/](./screenshots/) · also embedded in the root [README](../README.md).

## How to merge to `main`

Phases 1–4 landed via tip→`main` PR **#7** (`cursor/garage-v1-main-152d`). **HealthKit (5a)** merged as PR **#8**. **iCloud Sync (5b)** opens directly against `main`.

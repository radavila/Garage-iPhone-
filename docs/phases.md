# Build phases

Product intent lives in the Project store plan; this file maps **what shipped in this repo** vs what’s next.

| Phase | Scope | Repo status |
|---|---|---|
| **1. App foundation** | Tab shell, SwiftData, equipment/movement seeds, methodology in More | Shipped |
| **2. Today** | Day session UI, Complete CTA, gym control placement | Shipped |
| **3. Week + Log** | Week overview, log score + per-slot notes, completion | Shipped |
| **4. Gyms + adaptation** | Multi-gym templates, inventory edit, AdaptationEngine, visible Adapted marks, `gymId` on results | Shipped (4a engine + 4b UI) |
| **5a. Apple Health** | HealthKit entitlements + usage strings; write workout after log/skip; read recent activity in More; deny/unavailable UX | Shipped |
| **5. Later** | Cloud sync, coach import, richer generative programming | Not started |

## Stack invariant

Native iPhone, SwiftUI + SwiftData, local-first. Methodology-agnostic copy (no branded gym-company names).

## Design references

Phase 0 mockups: [mockups.md](./mockups.md) · [screenshots/](./screenshots/) · also embedded in the root [README](../README.md).

## How to merge to `main`

Phases 1–4 were reviewed as a stack (`#1` → `#2` → `#4` → `#5` → `#6`). For landing everything at once, use the single tip→`main` PR from branch `cursor/garage-v1-main-152d` (same tip as Phase 4b / aggregate PR **#7**). That aggregate PR supersedes reviewing the stacked PRs separately; leave `#1`/`#2`/`#4`/`#5`/`#6` open until a human closes them after merge if desired.

**HealthKit (5a)** opens as a PR **targeting `cursor/garage-v1-main-152d`** while #7 is open. After #7 merges to `main`, retarget or reopen the HealthKit PR against `main`.

# Coach import schema (v1)

Portable JSON for bringing a coach’s planned sessions (and optional gym profiles) into the iPhone Sweat Buddy app or the Android Sweat Buddy app. Import is **local-first**: paste or open a file in **More → Coach import**, preview conflicts, then confirm. The store is **never wiped** by default. The on-disk format key remains `garage.coach.import` on both phones. Logged results and Health samples are not imported.

## Document

| Field | Type | Required | Notes |
|---|---|---|---|
| `format` | string | yes | Must be `garage.coach.import` |
| `version` | int | yes | `1` for this schema |
| `exportedAt` | string (ISO-8601) | no | Metadata only |
| `sourceLabel` | string | no | Shown in the preview header |
| `workouts` | array | no | Planned sessions (default `[]`) |
| `gyms` | array | no | Optional gym profiles (default `[]`) |

HealthKit / Apple Health payloads are **not** part of this format and are ignored if present.

## Workout

| Field | Type | Required | Notes |
|---|---|---|---|
| `id` | string | no | Stable id; conflicts if a local workout shares it |
| `title` | string | yes | Session title |
| `scheduledDate` | string | yes | Prefer `yyyy-MM-dd`; full ISO-8601 accepted |
| `estimatedMinutes` | int | yes | Duration estimate |
| `methodologyKey` | string | no | One of: `strength`, `hypertrophy`, `power`, `general_conditioning`, `endurance`, `hiit_fat_loss`. Invalid/missing → `general_conditioning`. Import keeps this key and does not change Settings. Fitness, time bias, and load bias start at the defaults until the user scales that day. |
| `slots` | array | yes | Ordered movement slots |

**Conflict rule:** same `id`, or same calendar day as an existing local workout (v1 plans one session per day).

### Slot

| Field | Type | Required | Notes |
|---|---|---|---|
| `id` | string | no | Stable slot id |
| `position` | int | no | Defaults to file order (1-based) |
| `movementKey` | string | yes | Prefer Sweat Buddy catalog keys (`back_squat`, `row`, …) |
| `movementName` | string | no | Used when the key is unknown locally |
| `pattern` | string | no | `squat` \| `hinge` \| `press` \| `pull` \| `monostructural` \| `core` |
| `prescription` | string | yes | e.g. `5×3 @ RPE 8` |
| `notes` | string | no | |

Unknown `movementKey` without `movementName` → slot skipped (warned). With `movementName`, the slot is kept using file metadata.

## Gym (optional)

| Field | Type | Required | Notes |
|---|---|---|---|
| `id` | string | no | Stable id |
| `name` | string | yes | Display name |
| `templateKey` | string | no | `full_garage_gym`, `commercial_gym`, `functional_fitness_box`, `hotel_gym`, `bodyweight_only` |
| `isDefault` | bool | no | If true, becomes the member’s default gym after import |
| `equipment` | array | no | When present, overrides template inventory |

**Conflict rule:** same `id`, or same name (case-insensitive).

### Equipment row

| Field | Type | Required | Notes |
|---|---|---|---|
| `equipmentKey` | string | yes | Catalog key (`barbell`, `dumbbells`, …) |
| `quantity` | int | no | Default `1` |
| `enabled` | bool | no | Default `true` |
| `attributeUnit` | string | no | `lb` \| `kg` \| `inch` \| `cm` — unit for weight/height sets |
| `attributeValues` | number[] | no | Discrete available weights or heights (e.g. `[10,15,20,25]`) |

Catalog keys with `weightSet` / `heightSet` (dumbbells, kettlebells, box, …) use these values when generating and adapting prescriptions. If omitted on an enabled row, Sweat Buddy may fill a typical starter set.

If `equipment` is omitted, Sweat Buddy applies `templateKey` (or `bodyweight_only` when the template is missing/unknown).

## Conflict policies (More UI)

| Policy | Behavior |
|---|---|
| **Skip conflicts** (default) | Insert only non-conflicting workouts/gyms. Local wins. |
| **Replace conflicts** | Delete/overwrite the matching local workout or gym inventory, then insert the coach copy. |

## Example

See [examples/coach-import-sample.json](./examples/coach-import-sample.json).

## Out of scope (v1)

- Coach accounts, live push, or multiplayer
- Importing session **results** / HealthKit samples
- Branded methodology company names in keys or sample copy

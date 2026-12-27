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

#### Prescriptions and Log set rows

The schema is unchanged. Log results reads each prescription to prefill set rows. Write prescriptions in these forms to get structured rows; anything else still imports and shows one free row on Log.

| Prescription | Log rows |
|---|---|
| `5×5`, `4x8`, `5×3 @ RPE 8` | That many rep sets; `@ RPE n` prefills effort |
| `4×8 · 35 lb`, `3×10 @ 20 kg` | Rep sets with that load and unit (`lb` / `kg` only; heights such as `20 in` are ignored) |
| `3×45 s`, `8×30 s on / 30 s off`, `5×4 min hard / 2 min easy` | That many timed sets of the work interval |
| `15 min easy`, `10 min`, `3:00` | One duration row |
| `1000 m`, `1 mile`, `500 m / 4 min`, `3×400 m` | Distance rows with a time field |

Up to 20 sets per slot. Results are never imported, so set rows only come from logging on the device.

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

On `barbell`, `attributeValues` are the gym's **Bar weights** for plate math in the guided session and on Log (for example `"attributeUnit": "lb", "attributeValues": [35, 45]`). If omitted, the row stays empty and plate math uses one 45 lb bar, or 20 kg when the gym's plates are in kg. The schema itself is unchanged.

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

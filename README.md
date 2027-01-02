# Sweat Buddy

On-device training app for personal strength and conditioning: plan the week, train today, log results, and adapt workouts to whatever gym you are in.

**iPhone stack:** SwiftUI + SwiftData, **watchOS** companion via WatchConnectivity, local-first with optional **iCloud / CloudKit** sync.

**Android stack:** Kotlin, Jetpack Compose, and Room. The Android app is branded **Sweat Buddy**. Application id: `com.sweatbuddy.app`. Setup: [docs/android-setup.md](./docs/android-setup.md).

**Brand:** Sweat Buddy — stimulus language is movement patterns and equipment only. **No CrossFit or other branded methodology company names** in UI, copy, or seed data. The GitHub repo, Xcode targets, bundle IDs, and CloudKit container keep the internal `Garage` names.

Internal identifiers that stay unchanged: repo `Garage-iPhone-`, schemes/targets `Garage` and `GarageWatch`, bundle IDs `com.garage.Garage` / `com.garage.Garage.watchkitapp`, CloudKit container `iCloud.com.garage.Garage`. Android application id is `com.sweatbuddy.app`.

## Requirements

- macOS with **Xcode 16+** (iOS 17 + **watchOS 10** deployment targets)
- iPhone Simulator or a physical iPhone; optional **Watch** simulator / paired Apple Watch for the companion
- **Apple Health / HealthKit:** physical device preferred. Enable the **HealthKit** capability (entitlements ship in-repo). On first connect, grant read/write in the system sheet. Some simulators report Health as unavailable — the More tab shows a clear unavailable state.
- **iCloud Sync (CloudKit):** sign in to iCloud on the device/simulator. Enable the **iCloud → CloudKit** capability (entitlements ship in-repo; container `iCloud.com.garage.Garage`). Sync is **off by default**; turn it on in **More**. Changing the toggle requires quitting and reopening Sweat Buddy so the SwiftData store can open with or without CloudKit.
- **In-App Purchase:** enable the **In-App Purchase** capability on the **Garage** target. Local Simulator runs use `Garage/SweatBuddy.storekit`. App Store and Play products must be created before a real purchase; see [Membership](#membership).

> **Linux cloud agents cannot compile or run this iOS / watchOS app.** Build, test, and preview on a Mac (local or cloud) in Xcode / Simulator. The Android app builds and tests with the Gradle wrapper under `android/`, no emulator needed. See [Tests](#tests).

## Open & run

1. Clone the repo and open `Garage.xcodeproj` in Xcode.
2. Select the **Garage** scheme and an iPhone simulator (or device).
3. Set your Apple **Development Team** (Signing & Capabilities) on **Garage**, **GarageWatch**, and **SweatBuddyLiveActivity** before running on device. Confirm **HealthKit** and **iCloud (CloudKit)** are listed under the iPhone target. The Live Activity extension needs its own App ID first; see [Live Activity signing](#live-activity-signing-one-time-apple-developer-step).
4. Press **Run** (⌘R).

### Apple Watch companion

1. Prefer launching **Sweat Buddy** (Garage scheme) on the paired iPhone first (seeds today + starts WatchConnectivity).
2. Select the **GarageWatch** scheme and a **Watch** destination (simulator or device).
3. Run (⌘R). Today’s adapted session, active gym name, a **Last:** line per slot (for example `Last: 3×5 @ 185 lb`), Start / Complete (optional score), and **Full log on iPhone** handoff appear on the wrist. Today’s warm-up items appear with check-off and **Skip**. While a guided session runs on the phone, a card shows the current slot, set n of m, the rest countdown, and **Set done**. After a wrist save, Watch shows the same **Session complete** celebration; **Completed** records the time domain.

Bundle IDs: iPhone `com.garage.Garage` · Watch `com.garage.Garage.watchkitapp` · Live Activity extension `com.garage.Garage.LiveActivity`. CloudKit container: `iCloud.com.garage.Garage`. Setup details: [docs/watch-companion.md](./docs/watch-companion.md).

### Android

1. Install JDK 17+ and an Android SDK (platform 36).
2. From `android/`, run `./gradlew :app:assembleDebug`.
3. Install `app/build/outputs/apk/debug/app-debug.apk` on an emulator or device with `minSdk` 26.
4. The launcher name is **Sweat Buddy**. Application id is `com.sweatbuddy.app`.

Android covers first-run setup (including limitation flags), Today, Week, Generate week, the guided session (set checklist, rest timer, plate math, Equipment taken, Form check, paid conditioning timers with start countdown and audio cues, and an ongoing rest notification with **Set done**, **Skip rest**, and **Round done**), set-level Log with effort, last time, and drafts (Save / Skip / Close), the **Progress** tab (history, PR board, estimated 1RM, charts including average RPE, per-gym filter), Gyms and adaptation, Settings methodology, fitness level, per-workout methodology, time and load scaling, Today scaling presets, Form check, the movement guide and terms, coach import, the optional Health Connect workout write, and Google Play Billing for Monthly and Sweat Buddy Lifetime. Wear OS and device backup are out of this cut. Logged results do not move from iPhone; coach import moves plans and gyms. Watch and CloudKit stay iPhone-only. Details: [docs/android-setup.md](./docs/android-setup.md).

## Tests

| Platform | Command | What runs |
|---|---|---|
| iPhone | `xcodebuild test -project Garage.xcodeproj -scheme Garage -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO` | `GarageTests` (XCTest hosted in `Garage.app`): slot value parsing, adaptation engine, workout scaling, movement guide content and gym-aware options, Equipment taken / Busy gym overlay, first-run onboarding, set logging (prescription parser, set summary, old-text interpreter, last time, records, saving the performed movement), guided session (plate math, rest defaults, state machine, Live Activity and Watch **Set done**, Live Activity and Watch payloads), barbell prescriptions without plate-size stamps, Progress (estimated 1RM, gym and range filters, history, PR board, movement charts, weekly volume, this-week summary), entitlement logic (free vs paid, lifetime, expiry, grace, offline cache) and StoreKit Testing against `SweatBuddy.storekit`, limitation flags (rule table, chip toggle, never-drop swaps, week generation), scaling presets (Rx / Scaled / DB-only / Bodyweight), Form check cue cycling, Progress average RPE by week and movement, warm-up generation (patterns, gym equipment, flags, 5–8 minutes, skip never misses the workout, collapsed/expanded card defaults), Monday review adjustment rules, conditioning timer state machine, timer cue scheduling with an injected clock |
| Watch | `xcodebuild build -project Garage.xcodeproj -scheme GarageWatch -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO` | Watch companion build (the Garage scheme also builds and embeds the `SweatBuddyLiveActivity` extension) |
| Android | `cd android && ./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug` | JVM tests: `ParityTest`, `MovementGuideParityTest`, `BusyGymParityTest`, `OnboardingParityTest`, `SetLoggingParityTest`, `GuidedSessionParityTest`, `BarbellStampParityTest`, `ProgressParityTest`, `PersonalRecordsParityTest`, `EntitlementParityTest`, `LimitationParityTest`, `ScalingPresetParityTest`, `FormCheckParityTest`, `WarmUpParityTest`, `MondayReviewParityTest`, `ConditioningTimerParityTest`, `TimerCueParityTest`, and Robolectric `MigrationTest` for Room schema upgrades, `GuidedNotificationTest` (ongoing notification and its actions), `BusyGymRepositoryTest`, `OnboardingRepositoryTest`, `SetLogRepositoryTest`, and `ProgressRepositoryTest`; debug APK; lint |

Room exports every schema version to `android/app/schemas/`, and each schema change adds a migration test. SwiftData changes stay additive. Details, upgrade checks, and parallel-work rules: [docs/testing.md](./docs/testing.md).

On first launch the app seeds equipment, movements, and substitution rules, shows a brand-forward **loading screen** (Sweat Buddy wordmark + short progress), then opens **first-run setup** (see [First run](#first-run)). Sample gyms and the default week seed only when setup is skipped. The Home Screen and Watch display name is **Sweat Buddy**.

## First run

New installs answer a few quick questions on iPhone and Android, then land on Today with a real first week for their own gym.

| Step | Question | Stored as |
|---|---|---|
| 1. **Goal** | The six methodology labels, each with one plain-language line | Settings methodology |
| 2. **Experience** | **Starting**, **Building**, **Training**, **Advanced**. A self-chosen preference: no test, no diagnosis | Fitness level |
| 3. **Where you train** | Gym name and one of the five templates, with an optional equipment check that toggles every catalog item | A new gym, made default and active |
| 4. **Schedule** | Training days per week (2–6) and usual session length (shorter / as planned / longer) | `trainingDaysPerWeek` and the default time bias for generated days |
| 5. **Train around** | **Anything we should train around?** Chips: Knees, Shoulders, Lower back, Hips, Wrists/elbows, Ankles, Neck, None. Paid. Copy stays non-medical. | `limitationFlagKeys` on the user profile |

- **Generate my first week** runs the week generator for the new gym and lands on Today.
- **Skip** keeps the earlier behavior: three sample gyms (Home Garage, Hotel Downtown, Travel Box) and the General conditioning week.
- **More → Run setup again** reopens the setup steps. It can reuse an existing gym or add a new one, refreshes this week’s incomplete days, and never deletes gyms, results, or completed days.
- Existing users never see setup. On upgrade, any install that already has gyms, workouts, or results is marked complete (Android also marks existing rows in the Room v5 migration). With iCloud Sync on, a device that receives a completed settings row skips setup; a fresh device that has not synced yet may show it, and **Skip** is always there.
- Gym equipment stays a hard constraint: the generator prefers what the new gym has, and Today still adapts anything it lacks without dropping a slot. Step 3 explains **Adapted** with the same ⓘ glossary term the movement guide uses.

| Goal | Experience | Where you train | Schedule |
|---|---|---|---|
| <img src="docs/screenshots/onboarding-goal.png" alt="Onboarding goal step" width="180" /> | <img src="docs/screenshots/onboarding-experience.png" alt="Onboarding experience step" width="180" /> | <img src="docs/screenshots/onboarding-gym.png" alt="Onboarding gym step" width="180" /> | <img src="docs/screenshots/onboarding-schedule.png" alt="Onboarding schedule step" width="180" /> |

## Tabs

Five tabs on iPhone and Android: Today, Week, Progress, Gyms, More.

| Tab | What it does |
|---|---|
| **Today** | Active day’s session, rendered for the **active gym** through the adaptation engine. Gym switcher re-adapts slots. A 5–8 minute **warm-up** starts as a collapsed dark strip at the top of a training day (see [Warm-up](#warm-up)). A one-tap **Rx / Scaled / DB-only / Bodyweight** row re-adapts today’s session (see [Scaling presets](#scaling-presets)). Incomplete unstarted sessions can set **This workout** methodology, planned **Time** (shorter / planned / longer), and **Load** (lighter / as prescribed / heavier). Paid limitation flags show as small chips so Today remembers what to train around. Each slot’s **⋯** menu opens its **Guide**; tapping **Adapted · was …** explains the swap. **Form check** opens one coaching cue at a time (see [Form check](#form-check)). **Start session** (or **Resume session**) opens the [guided session](#guided-session); **Log without guide** opens Log results directly. After Save or Skip, a full-screen **Session complete** celebration stays up until **Completed**. After **Completed**, and after **New best** when that screen appears, **Scaling** shows whether time and load fit. |
| **Week** | Calm Mon–Sun overview of planned sessions; today highlighted; completed sessions marked. Tap an incomplete unstarted day to set **This workout**. **Generate week** rebuilds incomplete days and keeps per-day methodology overrides. |
| **Progress** | Paid. Read-only history and trends: this week’s sessions and sets, a **PR board** (best load, estimated 1RM, reps at best load, fastest time), per-movement charts, weekly volume by pattern, average RPE by week and by movement, and history grouped by week. Filter by gym, range, and pattern. **Monday review** opens from here any day. Free installs see the tab with a lock and a paywall sheet. See [Progress](#progress), [Monday review](#monday-review), and [Membership](#membership). |
| **Gyms** | Gym profiles: list, create from template, edit inventory item-by-item (including the barbell row's **Bar weights**), set default, delete. Free keeps the gyms already on the device. Adding another gym is paid. |
| **More** | **Settings** — **Membership**, methodology, **Fitness level**, **Train around** (limitation flags, paid), **Logging** (effort scale), **Timer cues** (countdown, beeps, voice), **Learn** (**Movement guide**, **Terms**), **Run setup again**, **Generate week**, **iCloud Sync**, **Coach import**, **Apple Health**, movement catalog. |

## Training methodology

Settings / More stays the default. Descriptive labels only — no brand names. Default: **General conditioning**. Today and Week can override one incomplete unstarted workout. Settings itself does not change when a day is overridden.

| Key | Label |
|---|---|
| `strength` | Strength |
| `hypertrophy` | Hypertrophy |
| `power` | Power |
| `general_conditioning` | General conditioning |
| `endurance` | Endurance |
| `hiit_fat_loss` | HIIT · fat loss |

Changing Settings methodology does not rewrite past results. Incomplete days that still follow the Settings default pick up the new default on the next seed or **Generate week**. A day with a per-workout override keeps that override until it is cleared.

## Limitation flags

**Anything we should train around?** is a paid step in setup and a matching **More → Train around** section. Chips: Knees, Shoulders, Lower back, Hips, Wrists/elbows, Ankles, Neck, None. Selected chips are solid `#e83e08`. Copy stays non-medical: no diagnosis and no medical claims.

Flags live on the user profile (`UserSettings.limitationFlagKeys`, Android `user_settings.limitationFlagKeys`) and sync with iCloud on iPhone. `AdaptationEngine` and `WeekPlanGenerator` treat them as constraints, reuse **Adapted · was …**, and never drop a slot. Today shows active flags as small chips. Free installs keep the generated week, guided session, logging, and the warm-up; tapping a locked flag opens the paywall sheet. Warm-up generation uses flags only when the user is entitled and has set them.

## Warm-up

Every training day gets a **5–8 minute warm-up** built from that day’s movement patterns, the active gym’s equipment, and paid limitation flags when they apply. Squat work opens hips, squats to a target, and bridges. Press work uses band pull-aparts when the gym has bands, plus scapular push-ups. Other patterns add matching prep. The list is rule-based, not one fixed routine.

On Today and at the start of the guided session the warm-up is a dark card (`#22211f`, 1px `#35342f` border, radius 16). While nothing is checked it stays a 56 pt collapsed strip: flame icon in `#ff6a33`, **Warm-up**, `N pieces · ~M min`, and a chevron. One tap expands the checklist inline. Checking any piece starts the card expanded. Expanded, the header reads `WARM-UP · ~M MIN` in Barlow Condensed with a `#ff6a33` progress bar, each row is one line (name left, prescription right), and **Skip warm-up** is a quiet text button. After skip or completion, Today and the guided session show the quiet `WarmUpSummaryRow`. The guided session keeps slot 1 on screen under the collapsed strip. Skipping or missing the warm-up never counts as a missed workout. Completion is saved on the workout (`Workout.warmUpJSON`) and copied onto the session result, and history detail shows it. The Watch lists the same items with check-off and Skip. Free users get the warm-up; flags change it only for a paid install that has set them.

| Today collapsed | Today expanded | Guided collapsed | Guided expanded |
|---|---|---|---|
| <img src="docs/screenshots/warmup-collapsed.png" alt="Today warm-up collapsed strip" width="180" /> | <img src="docs/screenshots/warmup-expanded.png" alt="Today warm-up expanded checklist" width="180" /> | <img src="docs/screenshots/guided-session.png" alt="Guided session with collapsed warm-up" width="180" /> | <img src="docs/screenshots/guided-warmup-expanded.png" alt="Guided session with expanded warm-up" width="180" /> |

## Fitness level

**More → Fitness level** is a preference the user sets: **Starting**, **Building**, **Training**, **Advanced**. Default is **Training**, so existing plans keep today’s volume, minutes, and effort. Sweat Buddy does not test, diagnose, or infer a medical category. Changing fitness level retunes today’s incomplete unstarted session. Other incomplete days wait for **Generate week**. Gym equipment stays a hard constraint: loads snap to weights and heights that gym actually stores. First-run setup asks for fitness level as step 2 and also sets **training days per week**, which **Generate week** uses (see below).

## Workout scaling

On Today, before the session starts, planned length and load heaviness can each move one bounded step. Planned `~N min` is separate from the logged `short` / `medium` / `long` domain written on **Completed**. After the finish moment, **Scaling** compares logged duration and parseable loads with the scaled adapted plan. The check shows the fit only and changes nothing automatically.

## Scaling presets

Today has a one-tap row: **Rx**, **Scaled**, **DB-only**, **Bodyweight**. It reuses the adaptation engine, load bias, and fitness volume rules. It does not build a second engine and does not rewrite the stored week.

| Preset | What Today shows |
|---|---|
| **Rx** | The session as generated, adapted for the active gym |
| **Scaled** | Lighter load bias plus Starting-level reduced volume |
| **DB-only** | Adaptation constrained to dumbbell movements (floor space stays as the standing surface) |
| **Bodyweight** | No-equipment constraint: only floor space this gym already has |

Swapped slots keep **Adapted · was …**. **Rx** restores the generated session in one tap. The last-used preset is remembered per gym (`UserSettings.scalingPresetByGym`, Android `user_settings.scalingPresetByGym`). Paid limitation flags still apply. The guided session, Log, Watch, and the scaling check use the same adapted plan. Labels stay descriptive — no branded methodology names.

## Generative programming

Beyond the static seed templates, **Generate week** (Week tab or More) builds a Mon–Sun plan from:

1. Settings **training methodology**, or that day’s override when set
2. **Fitness level**
3. Active **gym equipment** (prefer movements the inventory can support)
4. Recent **SessionResults** (variety bias away from recently logged movements)
5. **Training days per week** from setup. `0` (Skip and existing users) keeps the methodology’s built-in week. 2–6 keeps that many of the highest-priority blueprint days, spread across the week (for example 3 days: Mon · Wed · Fri), and makes the rest Rest days. The usual session length from setup sets the default time bias for generated days.
6. Paid **limitation flags**. Generate week prefers movements that stay inside those flags and never drops a slot.

| Topic | Behavior |
|---|---|
| **Writes** | Prescribed `Workout` / `WorkoutSlot` rows into SwiftData for the current week |
| **Keeps** | Completed sessions and their logged results — never silently overwritten |
| **Refreshes** | Incomplete planned days (and empty days) after confirmation |
| **Adaptation** | Still **render-time** via `AdaptationEngine` on Today for the active gym |
| **Language** | Pattern + equipment only — no branded methodology company names |

## iCloud Sync (CloudKit)

Opt-in from **More → iCloud Sync**. SwiftData remains the on-device source of truth; when sync is on, the private CloudKit database mirrors user data across devices on the same iCloud account.

| Topic | Behavior |
|---|---|
| **Synced** | Gyms + inventory, methodology / active-gym / effort-scale / limitation-flag settings, planned workouts/sessions (including the Log draft), session, slot, and set results (including `gymId`). Seed catalog rows may ride along so substitutes stay consistent. `UserSettings.limitationFlagKeys`, `UserSettings.scalingPresetByGym`, `UserSettings` timer-cue fields (`timerCountdownEnabled`, `timerCountdownSeconds`, `timerBeepsEnabled`, `timerVoiceEnabled`, `timerVoiceRate`, `timerRespectSilentSwitch`), `Workout.warmUpJSON`, and `SessionResult.warmUpStatus` / `warmUpJSON` are additive CloudKit fields. Deploy the updated `CD_UserSettings`, `CD_Workout`, and `CD_SessionResult` schemas to Production before a TestFlight or App Store build. No new record type. |
| **Not synced** | **Apple Health / HealthKit** samples stay on-device. Sweat Buddy never pushes Health data through CloudKit. |
| **Offline** | Train and log as usual. Edits stay local until the network and iCloud account are available again. |
| **UX** | More shows sync on/off, account/network status, last sync time, conflict/error copy, and a restart banner when the store configuration must change. |
| **Setup** | `Garage.entitlements` includes CloudKit + container `iCloud.com.garage.Garage`. Models avoid `@Attribute(.unique)` (CloudKit requirement); seed/app logic keeps stable keys. A new record type (such as `SetResult`) needs the CloudKit schema deployed to Production in the CloudKit Console before a TestFlight or App Store build. |
| **Tests** | When the simulator app hosts XCTest (unsigned, no entitlements), CloudKit is treated as unavailable and no `CKContainer` is created. See [docs/testing.md](./docs/testing.md). |

## Coach import

Portable JSON plans from a coach (or another Sweat Buddy export) land in **More → Coach import** on iPhone and on Android. Local-first: paste JSON or choose a `.json` file, **preview** inserts/skips/replaces, then **confirm**. The store is **never wiped** by default. The format string stays `garage.coach.import`.

| Topic | Behavior |
|---|---|
| **Imports** | Planned workouts/sessions (slots + prescriptions) and optional gym profiles / template inventories |
| **Does not import** | Session results, HealthKit samples, accounts |
| **Conflicts** | Same workout id or same calendar day; same gym id or name. Default **Skip conflicts**; optional **Replace conflicts** |
| **Schema** | `format: garage.coach.import`, `version: 1` — see [docs/coach-import-schema.md](./docs/coach-import-schema.md) and [docs/examples/coach-import-sample.json](./docs/examples/coach-import-sample.json) |

## Apple Health (HealthKit)

Opt-in from **More → Apple Health**. Training and logging always work without Health access. Health data is **not** part of iCloud Sync or coach import.

| Direction | Behavior |
|---|---|
| **Write** | After you **Save result** or **Skip** on a completed session, Sweat Buddy can save an `HKWorkout` (duration from estimated minutes; activity type mapped from methodology). Toggle **Save sessions to Health** after connecting. |
| **Read** | Pulls today’s exercise minutes + active energy (when readable) and a short list of recent workouts for the More panel — no Home-tab clutter. |
| **Permissions** | Usage strings + `Garage.entitlements` (`com.apple.developer.healthkit`). Deny / unavailable paths show status copy and never block local saves. Synced results store `SessionResult.healthKitWorkoutUUID` to avoid duplicate writes. |

## Health Connect (Android)

Opt-in from **More → Health Connect** on the Android app. This is the Android equivalent of the iPhone Apple Health workout write. Training and logging always work without Health Connect.

| Direction | Behavior |
|---|---|
| **Write** | After **Save result** or **Skip**, Sweat Buddy can save one exercise session. Duration comes from estimated minutes. The toggle **Save sessions to Health** turns on after a successful connect. |
| **Read** | More can show today’s exercise duration, today’s active calories, and a short recent-workout list when those reads are granted. |
| **Unavailable** | Android 8, or a missing Health Connect app on Android 9–13, shows **Not available**. Local Save and Skip still succeed. |
| **Denied** | More shows **Access denied** and **Try again**. A denied write never blocks the local log. |

Health Connect records stay on the device. They are not part of coach import or iCloud Sync.

## Multi-gym + adaptation

Members keep multiple gyms (e.g. Home Garage, Hotel Downtown, Travel Box). Creating a gym starts from a template, then inventory is editable piece by piece:

| Template | Intent |
|---|---|
| Full garage gym | Barbell, plates, rack, pull-up bar, DBs/KBs, rower/bike, box, rings, bands, … |
| Commercial gym | Machines + free weights typical of a full floor |
| Functional fitness box | Barbells, bumpers, rig, rowers/bikes, boxes, wall balls, ropes, rings, … |
| Hotel gym | DBs, cables/machines, treadmill/bike, limited floor |
| Bodyweight only | Floor space + pull-up option |

**AdaptationEngine** (render-time):

1. For each workout slot, check required equipment against the active gym.
2. If equipped → keep the prescribed movement.
3. Else apply the first valid **substitution** (priority table), e.g. Row → Run, Rope climb → Towel pull-up, GHD sit-up → V-up, Wall ball → Dumbbell thruster.
4. Else same-pattern bodyweight / monostructural fallback.
5. **Never drop a slot.** Substituted slots show **Adapted · was …** on Today.
6. Paid **limitation flags** then swap remaining blocked movements with the same never-drop rule. Examples: Knees prefers box squat, step-up, and glute bridge; Shoulders prefers landmine and floor press; Lower back keeps the hinge light with hip hinge, carries, and bridges.
7. Logged results stamp `SessionResult.gymId` for the gym that was active.

### Equipment taken / Busy gym

When something in the gym is in use, swap it for today's session without editing the gym:

- **Equipment taken** in a Today slot's actions menu (**⋯**) lists the gear the shown movement uses. Mark what's taken and **Apply**; the slot swaps within its pattern.
- **Busy gym** on Today lists everything this gym stores, with presets: **Quiet corner** (keep only the floor space, dumbbells, kettlebells, bands, and mats this gym has), **Cardio taken** (rower, bike, and ski erg off), and **Reset**.
- The adaptation engine runs again on the gym's inventory minus what's taken. It only removes gear, so a swap never uses equipment the gym doesn't store, and no slot is dropped. Floor space is never marked taken.
- Swapped slots read **Swapped · bench taken** (taken this session) instead of **Adapted · was Bench press** (the gym doesn't have it). Tapping the label explains it, for example “Dumbbell press keeps the press pattern. Taken this session: bench.” The Watch shows the same label.
- The overlay is saved on that day's workout (`Workout.unavailableEquipmentKeys`, Android `workouts.unavailableEquipmentJson`). It survives relaunch, carries over if today's session is rebuilt, and never changes `Gym` or `GymEquipment`. It can change until the session is **Completed**, including after Start. Log suggestions and the scaling check use the swapped plan.
- The guided session has the same **Equipment taken** action for its current slot; logged sets on a slot that swaps are cleared after a confirm.
- Barbell lifts never get a load stamp. A plate size is not a working load, so `5×5 @ RPE 7` stays as written instead of reading `5×5 @ RPE 7 · 25 lb`. Older plans that still end in a plate size lighter than the gym's lightest bar drop it when Today renders them; coach loads at or above the bar (`5×5 · 135 lb`) stay, and **Lighter** / **Heavier** never step them into plate sizes.
- A swapped-in movement with no loadable gear drops the planned movement's load stamp (Goblet squat `4×8 · 30 lb` becomes Air squat `4×8`). This applies to gym adaptation too.

| Equipment taken | Busy gym | Today after swaps |
|---|---|---|
| <img src="docs/screenshots/equipment-taken-sheet.png" alt="Equipment taken sheet" width="200" /> | <img src="docs/screenshots/busy-gym-sheet.png" alt="Busy gym sheet" width="200" /> | <img src="docs/screenshots/today-swapped.png" alt="Today with swapped slots" width="200" /> |

## Movement guide

On-device how-to for all 46 catalog movements, on iPhone and Android, with no network and no account. One shared file, [`content/movement-guides.json`](./content/movement-guides.json), feeds both apps.

- **Guide** in each Today slot’s **⋯** menu opens the rendered movement: a pattern illustration, a short summary, three cues, one or two common faults with a fix, then **Easier** and **Harder** options.
- Each option is checked against the **active gym**: **Available here** when the gym has its equipment, or **Needs: Gymnastic rings** (for example) when it does not. Options are information only and never swap the slot.
- Tapping **Adapted · was …** explains the swap from the pattern and the gym’s missing equipment, for example “Run keeps the monostructural pattern. This gym has no rower.” **Open guide** shows the same note on the guide.
- **More → Learn → Movement guide** lists every movement by pattern. **More → Learn → Terms** explains Score, RPE, reps in reserve, `5×5`, `@ RPE 8`, time domain, estimated 1RM, Adapted, pattern, and monostructural. Inline ⓘ buttons explain **Session score** on the celebration, the time domain on **New best**, and **What is RPE?** in the slot menu when a prescription uses RPE.
- The Watch shows the first cue under each slot.
- Copy uses pattern and equipment language only and makes no medical claims. Authoring rules: [docs/movement-guide-content.md](./docs/movement-guide-content.md).

| Guide from Today | Adapted explanation (Hotel gym) |
|---|---|
| <img src="docs/screenshots/movement-guide.png" alt="Goblet squat guide" width="220" /> | <img src="docs/screenshots/movement-guide-adapted.png" alt="Run guide explaining the adapted swap" width="220" /> |

## Form check

**Form check** is reachable from Today and from the guided session. It is not a sixth tab, and this pass has no camera or video.

- Pick a movement. Today lists that day’s movements as chips; the picker also lists every catalog movement.
- One coaching cue is shown large, in condensed uppercase, on the orange focal card.
- **Another cue** cycles the guide’s three cues.
- The common fault and its fix sit below the cue.
- **Easier** and **Harder** options are checked against the active gym (**Available here** or **Needs: …**). Options never change today’s slot.

| Today | Form check |
|---|---|
| <img src="docs/screenshots/today-form-check.png" alt="Today with Form check" width="200" /> | <img src="docs/screenshots/form-check.png" alt="Form check with one cue on the orange card" width="200" /> |

## Week

**Week** lists planned sessions for the current week (methodology shapes today’s seed; other days use a calm week template).

## Guided session

**Start session** on Today opens a full-screen guided session on iPhone and Android, for the standing-on-the-floor moment of “what’s next?”. **Log without guide** keeps the direct Log flow. Both record the session start once.

| Topic | Behavior |
|---|---|
| **Warm-up** | The guided session opens with the same collapsed warm-up strip as Today above slot 1. Expand to check items off or **Skip warm-up**. A skipped or finished warm-up shows the quiet summary row. |
| **Focus** | One slot at a time: the movement you do at the active gym with its **Adapted** or **Swapped** mark, the prescription, the **Last time** line, **Guide**, **Form check**, the set checklist (load, reps, effort, done), and **Up next**. A progress strip across the top jumps to any slot; **Previous** and **Next slot** sit under the main button. |
| **Set done** | Marks the next open set and starts rest automatically. The checklist's done check does the same; tapping a done set reopens it. After a slot's last set, the session moves to the next slot with an open set. |
| **Rest** | A countdown ring with **−15 s**, **+15 s**, and **Skip rest**. Defaults by methodology: Strength 180 s, Power 180 s, Hypertrophy 90 s, General conditioning 60 s, Endurance 45 s, HIIT · fat loss 30 s. Conditioning (monostructural) slots inside heavier days use 60 s. ±15 s also sets that slot's rest for its later sets. |
| **Timed work** | Timed sets (`3×45 s`) and duration blocks (`15 min easy`) show **Start 0:45**. A start countdown (10 s by default) runs first, then the work countdown completes the set and starts rest when it ends. Tap the countdown numerals to skip. |
| **Conditioning timers** | Paid. Intervals (work/rest × rounds), **As many rounds as possible** (countdown, **Round done**, leftover reps), **For time** (count-up, round counter, **Finish**), and **Station rotation** (one minute per station from this session’s movement names, rotate, one minute rest between rounds). The clock uses 74 pt condensed numerals. Round dots are 34 pt; done dots fill `#e83e08`. Haptics fire at round changes and the last 3 seconds. The timer score saves with the session log, separate from the optional 1–100 rating, and history shows mode + score. See [Timer cues](#timer-cues). |
| **Plate math** | Under any barbell load: `Per side: 45 + 25 · bar 45 lb`. It uses only the active gym's **Bar weights** and plate sizes (`plates` and `bumper_plates`, unit-converted), assumes enough pairs of each listed size, and never uses a size the gym does not list or gear taken this session. If the load can't be built here: **Closest here: 180 lb 185 lb**; tap one to use it. No plates means bar-only loads. The same hint shows on Log set rows. |
| **Bar weights** | The barbell row in gym edit lists the bars this gym has (for example 35 lb and 45 lb). Empty means one 45 lb bar, or 20 kg when the plates are in kg; **Fill typical set** writes that default. Plate counts are not tracked. |
| **Equipment taken** | **Equipment taken** in the session reuses the session-only swap. If the slot already has logged sets, a confirm says they are cleared when it swaps; sets never move to a different movement. |
| **Progress** | Saved in the Log draft on the workout, so it survives backgrounding and relaunch. Today then shows **Resume session**. **Close** keeps everything. **Finish** opens Log prefilled with the same sets, then the usual celebration, New best, and scaling flow. |
| **Alerts** | iPhone keeps the screen awake, plays a haptic and sound when rest ends in the app, and schedules a local notification for the rest end (permission is asked the first time rest starts). Android keeps the screen on and plays a tone and vibration while the session is open, and posts a **Rest done** alert from the rest-end alarm when it is not. |
| **Outside the app** | See [Live Activity, ongoing notification, and Watch](#live-activity-ongoing-notification-and-watch). |

| Today | Set checklist + plate math | Rest | Closest here | Equipment taken | Bar weights |
|---|---|---|---|---|---|
| <img src="docs/screenshots/today-start-session.png" alt="Today with Start session" width="140" /> | <img src="docs/screenshots/guided-session.png" alt="Guided session with collapsed warm-up above slot 1" width="140" /> | <img src="docs/screenshots/guided-rest.png" alt="Guided session rest countdown" width="140" /> | <img src="docs/screenshots/guided-closest-here.png" alt="Closest buildable loads" width="140" /> | <img src="docs/screenshots/guided-equipment-taken.png" alt="Guided session after Equipment taken" width="140" /> | <img src="docs/screenshots/gym-bar-weights.png" alt="Gym edit Bar weights" width="140" /> |

### Live Activity, ongoing notification, and Watch

The rest countdown and the next set stay visible outside the app. Every **Set done** tap from these surfaces goes through the same state machine as the guided view. The tap carries the id of the set it showed, so a repeated or late tap that no longer matches the next open set is ignored and never marks two sets.

| Surface | What it shows | Actions |
|---|---|---|
| **iPhone Lock Screen** (Live Activity) | Movement, slot n of m, set n of m with load and reps, **Up next**, a rest countdown with a progress bar. While a conditioning timer runs, the clock and round count replace the rest countdown. | **Set done**, or **Round done** during as-many-rounds and for-time (App Intents in the app process). |
| **Dynamic Island** | Compact: icon and rest or conditioning countdown (or set n/m). Expanded: movement, set or timer line, countdown, **Up next** | **Set done** or **Round done** |
| **Android ongoing notification** | Rest: `1. Back squat` · `Set 2 of 5 · 185 lb × 5 · Lower Strength`, with a countdown chronometer. Conditioning: mode label, round count, and a countdown or count-up chronometer. | **Set done**, **Skip rest**, **Round done**. Inexact rest-end and timer-end alarms (`AlarmManager.setAndAllowWhileIdle`) post the next phase. Android 13 and later ask for notification permission the first time the guided session opens. |
| **Apple Watch** | Guided card: current slot, set n of m, rest countdown. Conditioning card: mode, clock, rounds. | **Set done** / **Round done** send to the phone. A haptic plays at rest end while the Watch app is open. |

- The Live Activity starts when the guided view opens and updates with local `Activity.update` calls (no push server). It turns stale at rest end or conditioning phase end, so the Lock Screen can show the clock hitting zero even if the app is suspended. Interval rounds do **not** auto-advance while the app is fully suspended; opening the app (or a local phase-end notification) catches the state machine up. Final-3-second haptics play only while the guided view is running. 74 pt numerals stay on the in-app clock; the Live Activity uses a smaller condensed clock that fits the Lock Screen. It ends when the session is saved or skipped, and launch ends any activity left from a completed session. **Close** keeps it, like the guided progress. On watchOS 11 and later the system also shows it in the Smart Stack.
- The Android notification follows the same rules: it updates on every guided change, stays after **Close**, and is removed on Save or Skip.

| Lock Screen | Dynamic Island (expanded) | Dynamic Island (compact) |
|---|---|---|
| <img src="docs/screenshots/live-activity-lock-screen.png" alt="Live Activity on the Lock Screen" width="200" /> | <img src="docs/screenshots/live-activity-island-expanded.png" alt="Expanded Dynamic Island with Set done" width="200" /> | <img src="docs/screenshots/live-activity-island-compact.png" alt="Compact Dynamic Island with rest countdown" width="200" /> |

#### Live Activity signing (one-time Apple Developer step)

The extension target `SweatBuddyLiveActivity` builds, tests, and runs on the Simulator unsigned or ad-hoc signed (`CODE_SIGN_IDENTITY=-`). Installing on a device, TestFlight, or the App Store needs its App ID on the team's Apple Developer account first:

1. In [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list), add an **App ID** (type **App**) with the explicit bundle ID **`com.garage.Garage.LiveActivity`** and a description such as "Sweat Buddy Live Activity". It must stay a child of the app's `com.garage.Garage`.
2. Enable **no capabilities** on it. Live Activities need no capability: updates are local, there is no push, and the intent runs in the app, so no App Group and no Push Notifications are required. The app's existing App ID `com.garage.Garage` also needs no new capability; `NSSupportsLiveActivities` is an Info.plist key already set on the app target.
3. In Xcode, select the **SweatBuddyLiveActivity** target → **Signing & Capabilities**, choose the same **Team** as **Garage**, and keep **Automatically manage signing** on. Xcode creates the development and distribution profiles. (With automatic signing, Xcode can register the App ID itself the first time; step 1 makes it explicit.) If the team signs manually, create a Development and an App Store profile for `com.garage.Garage.LiveActivity` and select them on the target.
4. Archive the **Garage** scheme as usual. The extension is embedded in the app (`PlugIns/SweatBuddyLiveActivity.appex`), so no separate App Store Connect record is needed.

## Logging

**Log results** opens from **Log without guide** on Today or **Finish** in the guided session, and records each slot set by set (or **Skip**). The same rules run on iPhone and Android.

| Topic | Behavior |
|---|---|
| **Cards** | One card per slot showing the movement you actually do at the active gym, its **Adapted · was …** mark, and the planned prescription. The result records the performed movement and keeps the plan’s movement as `plannedMovementKey`, so history never credits a goblet squat to back squat. |
| **Set rows** | Prefilled from the prescription: `5×5 @ RPE 7` gives five rows of 5 reps, `3×45 s` gives three timed rows, `15 min easy` gives one duration row, `1000 m` gives one distance row with a time field. Rows have load (stepper plus field), reps, an optional effort chip, and a done check. **+ Set**, **Copy last set**, **All done**, and swipe left to delete. Text that does not parse (often coach-imported) gives one free row. |
| **Units** | Load follows the active gym’s weight unit (the movement’s own weights, then plates or free weights); the `lb` / `kg` chip on each card switches it. Barbell sets show plates per side from the active gym's bar and plates (see [Guided session](#guided-session)). |
| **Effort** | Optional. **More → Logging** picks **Reps in reserve** (default, chips RIR 0 / 1 / 2 / 3 / 4+), **RPE** (6–10 in half steps), or **Off**. Effort is always stored as RPE, so switching scales keeps old entries. |
| **Last time** | Each card shows `Last time: 3×5 @ 185 lb · Home Garage · Dec 19` from the most recent log of the same performed movement at any gym. The gym name shows only when it differs from the active gym. **Fill** copies those sets into the card. Older free-text logs show as written, marked **From notes**. |
| **Drafts** | The Log autosaves to the workout as you type. **Close** keeps the draft and reopening Log restores it; **Save** or **Skip** clears it. |
| **Score** | Optional: your own 1–100 rating of the session. No prefill. Blank saves as 0, which means not scored; Today, the celebration, Watch, and records hide or ignore a 0. |
| **Summary** | Only sets marked done count. Save writes the set rows plus a summary such as `3×5 @ 185 lb`, `185/195/205 lb × 5`, `3×45 s`, or `15:00` into the slot’s load text, so older builds, Watch, coach tools, and text-based checks keep working. |
| **Old logs** | Never rewritten. A read-time interpreter turns old text such as `3×5 @ 185 lb`, `185 lb × 5`, `225 lb`, `3:42`, or `3×12` into estimated sets for last time, records, and Progress (marked **from notes**). Text it cannot read stays as text. |

- After Save or Skip, phone and Watch show **Session complete** with **You logged today’s session.** Save recaps every logged slot. Skip and Watch simple Complete show the score (when given), gym, and time with no slot recap. Exit is **Completed** only — no swipe. **Completed** logs session duration and a time domain: `short` under 10 minutes, `medium` 10 to 20, `long` over 20. Planned `estimatedMinutes` is not the logged time domain. A shorter duration is not a personal record.
- A **New best** screen appears after **Completed** only when something beats prior logs of the same movement: the heaviest completed set, the most reps at or above the previous best load (most reps for unloaded sets), the fastest time over the same distance, or a higher score. Set rows count first; older logs count through the interpreter. First-ever values are a baseline. Neither screen replays for a past session.
- After **Completed**, and after **New best** when it appears, iPhone and Watch show **Scaling**: time fit within 20 percent of planned minutes, and load fit from the top completed set (or the load in older text). Missing start leaves **Not enough time data**. Skip and Watch simple Complete leave **Not enough load data**.
- Android Log Save or Skip still shows the short **Session logged** card, then the same **Scaling** result. Android records session start when **Start session** or **Log without guide** is tapped and writes duration at Save or Skip. The iPhone celebration and New best are not on Android in this cut.

## Membership

Free includes one gym profile, the generated week, the guided session, and logging. Paid unlocks extra gyms, the Progress / PR board, limitation flags, Monday review, and conditioning timers (`EntitlementManager.canUse(.conditioningTimers)`). **Sweat Buddy Lifetime** is paid forever. Free users keep the rest of the app; a locked timer opens the paywall sheet.

| Plan | Price | Kind |
|---|---|---|
| Monthly | $28/month | Auto-renewing subscription |
| Sweat Buddy Lifetime | $300 one-time | Non-consumable |

The paywall is a sheet, never a dead end. Locked Progress stays visible with a lock and **See plans**. **Create from template** stays visible and shows **Paid** when a free install already has a gym. **Restore Purchases**, Terms, and Privacy sit under the plan cards. Terms and Privacy currently open placeholder URLs (`https://example.com/sweat-buddy/terms` and `https://example.com/sweat-buddy/privacy`) that Robert can swap.

`EntitlementManager` starts from the last saved entitlement so an existing install keeps working offline, then refreshes StoreKit 2 on iPhone or Play Billing on Android. A failed store read keeps the cache. A successful empty read writes free. Lifetime overrides an expired monthly plan. A billing grace period keeps monthly paid until the grace end.

Local iPhone testing uses `Garage/SweatBuddy.storekit` on the **Garage** scheme. Debug builds also accept `-GarageUnlockPaid` so screenshot runs can open Progress without a purchase. `-GarageProgressDemo` still seeds history; add `-GarageUnlockPaid` to view it.

### Product IDs (proposed)

| Store | Product | ID |
|---|---|---|
| App Store | Monthly | `com.garage.Garage.monthly` |
| App Store | Sweat Buddy Lifetime | `com.garage.Garage.lifetime` |
| Google Play | Monthly | `sweatbuddy_monthly` |
| Google Play | Sweat Buddy Lifetime | `sweatbuddy_lifetime` |

### App Store Connect (Robert creates these)

1. Accept the Paid Applications agreement and complete banking and tax.
2. Enable **In-App Purchase** on App ID `com.garage.Garage`.
3. Create subscription group **Sweat Buddy**.
4. Create auto-renewable subscription **Sweat Buddy Monthly**, product ID `com.garage.Garage.monthly`, duration 1 month, price $28 (or the closest price tier), localization display name **Sweat Buddy Monthly**.
5. Create non-consumable **Sweat Buddy Lifetime**, product ID `com.garage.Garage.lifetime`, price $300, localization display name **Sweat Buddy Lifetime**.
6. Add a sandbox tester. Do not invent shared secrets in the repo.

### Play Console (steps that cannot be done from code)

1. Create or open the Play app for `com.sweatbuddy.app` and complete the payments profile.
2. Create subscription `sweatbuddy_monthly` with a monthly base plan at $28.
3. Create one-time product `sweatbuddy_lifetime` at $300, named **Sweat Buddy Lifetime**.
4. Activate both products.
5. Add license testers.
6. Upload a signed build to an internal testing track. Debug sideloads cannot complete a real Play purchase.

## Timer cues

Conditioning timers stay a paid feature. Audio cues sit on that existing clock, and the same start countdown also runs before a free timed set.

| Topic | Behavior |
|---|---|
| **Start countdown** | Default 10 seconds before every conditioning timer and timed set. Huge condensed numerals. Tap to skip. Last 3 seconds beep; a higher, longer tone marks **Go**. Voice, when on, speaks “3, 2, 1, Go”. **More → Timer cues** can turn the countdown off or set it to 5 or 10 seconds. |
| **Interval cues** | High beep starts work, low beep starts rest, warning beeps at 3-2-1 before each change, buzzer at the end. Spoken cues (default on for intervals and station rotation) include “Work”, “Rest”, “Round 2”, “30 seconds left”, “Last round”, and “Time”. |
| **Station rotation** | One minute per station, then the next station. One minute rest between rounds. The phone speaks the session’s actual movement names, warns “10 seconds. Next: …” before each rotation, and announces rest and rounds. |
| **Audio** | Cues duck the current music instead of pausing it, route to headphones or Bluetooth when connected, and use a monotonic clock so they stay on schedule if the screen turns off. Defaults: countdown 10 s on, beeps on, voice on. **Stay quiet when the silent switch is on** mutes cues on Android. iPhone has no public silent-switch reading, and lock-screen cues use playback audio, so that toggle does not mute iPhone cues. Turn beeps and voice off to silence them. VoiceOver and TalkBack still announce transitions when audible cues are off. |
| **Locked screen** | While Sweat Buddy stays alive, cues keep firing with the screen locked. iPhone uses background audio. The silent-switch setting does not mute iPhone cues, because iOS does not expose the switch and ambient audio stops when the screen locks. If the system suspends the app, returning drops cues that are already late instead of playing them all at once. If the system kills the app, interval rounds still catch up when you return, matching the Live Activity note above, and the phase-end notification can still sound. Final cues are not guaranteed after a process kill. |
| **Access** | Visual flash on transitions, VoiceOver / TalkBack announcements, rest stays muted coal (no new green). |

| Countdown | Station rotation | Timer cues settings |
|---|---|---|
| <img src="docs/screenshots/timer-countdown.png" alt="Conditioning timer start countdown" width="180" /> | <img src="docs/screenshots/timer-station-rotation.png" alt="Station rotation naming the current movement" width="180" /> | <img src="docs/screenshots/timer-cue-settings.png" alt="More Timer cues settings" width="180" /> |

## Progress

The **Progress** tab (fifth tab, between Week and Gyms) reads logged results on the phone. It never edits them; past results are view-only in this cut. Progress is a paid feature: free installs still open the tab and see a lock with **See plans**. iPhone draws charts with Swift Charts; Android draws them on a Compose `Canvas` with no chart library.

| Part | What it shows |
|---|---|
| **This week** | Sessions done versus planned (training days, not Rest), completed sets, and conditioning minutes. Conditioning minutes add up the times logged on monostructural sets (row, run, bike, and so on); planned minutes never count. Always all gyms. |
| **Filters** | **Gym:** All gyms, each saved gym, **Deleted gym** (results whose gym was deleted), and **Unknown gym** (older results saved before the gym was recorded). The last two appear only when such results exist. **Range:** 8 weeks (this Monday week and the seven before), 6 months, or All. **Pattern:** squat, hinge, press, pull, monostructural, or core. Filters apply to the PR board, weekly volume, effort trend, history, and movement charts. |
| **Effort trend** | Average RPE by Monday week (line) and by movement (bars), drawn in `#ff6a33` on the `#22211f` card. Only completed sets with logged effort count. No schema change: effort is already stored as RPE per set. |
| **PR board** | One card per performed movement, most recently logged first: **Best load** (heaviest completed set), **Est. 1RM** (barbell movements only), **Reps at best** (most reps at the best load; **Most reps** for bodyweight movements), and **Fastest** (fastest time over the distance logged most recently). Tap a card for the movement chart. |
| **Movement detail** | A chart over time: estimated 1RM for barbell lifts, top-set load for dumbbell and kettlebell movements, time for conditioning, and best reps for bodyweight movements. Below it are the records and the last 10 logs, each linking to its session. |
| **Weekly volume** | Completed sets per pattern per Monday week as stacked bars, up to 26 weeks. |
| **History** | Sessions newest first, grouped by week. Each row shows the date, workout title, gym, measured duration, and up to three slot summaries. Tap for **Session detail**: every slot and set, effort in the scale chosen under More → Logging, **Adapted · was …** marks, score when given, and the scaling line. |

**Estimated 1RM** uses the Epley formula, load × (1 + reps ÷ 30), on completed barbell sets of 1–10 logged reps. When effort was logged, reps in reserve (10 − RPE, up to 4) are added to the reps first. A single with nothing in reserve counts as its own load. It is always labeled an estimate, never a tested max. Dumbbell and kettlebell movements show best load and reps without a 1RM.

**Older free-text logs** are never rewritten. The same read-time interpreter that Logging uses turns text such as `3×5 @ 185 lb` or `3:58` into estimated sets. Those values count toward records, charts, and volume, and carry a **from notes** badge (square chart points on iPhone, hollow points on Android). Text it cannot read appears as written and adds nothing to records. Older rows have no planned movement, so they are never marked Adapted.

New users see a short empty state until the first log. Paid installs can still open **Monday review** from Progress.

## Monday review

Monday review is a paid weekly coaching digest on iPhone and Android. It reuses Progress **This week** aggregates (`ProgressService.weekSummary`) for the last completed Monday week: sessions logged versus planned, completed sets, and conditioning minutes. Supporting cards show sets and load volume by pattern, new best loads, average effort (RPE) versus the week before, and warm-up completion when a session recorded a warm-up. A skipped warm-up is never a missed workout.

The review summary is the one solid-orange card. Supporting stats sit on `#22211f` cards with condensed uppercase numerals.

On Monday, a paid install that has finished setup and has not yet chosen for that review week opens the digest. Progress also opens it on demand any day. The digest proposes **one** adjustment for the coming week, with **Accept** and **Keep as-is**:

| Rule | Proposal |
|---|---|
| Two or more missed sessions, and the week has more than 2 training days | Drop to fewer days (for example, two missed sessions from a 5-day week → 3 days) |
| Average RPE 8.5 or higher, and fewer than two misses | Hold the main lift’s loads |
| The week was completed or nearly completed, effort was easy or a new best landed | Add 5 lb to the squat (or heaviest) top set |
| Otherwise | Keep this week’s plan as written |

**Accept** applies the change to the generated week: fewer days rebuilds incomplete days and keeps completed ones; a load bump writes the new top set onto this week’s matching slots. **Keep as-is** records the choice and leaves the week alone. Decisions stay on the device.

An optional Monday 8:00 local notification can remind you. Sweat Buddy asks for notification permission only after you open a review and tap **Remind me Monday morning**, never on first launch. There is no server.

Debug iPhone screenshots: `-GarageSkipOnboarding -GarageProgressDemo -GarageUnlockPaid -GarageMondayReview`.

| Progress | Movement detail | Session detail |
|---|---|---|
| <img src="docs/screenshots/progress.png" alt="Progress tab with this week, filters, and PR board" width="200" /> | <img src="docs/screenshots/progress-movement.png" alt="Back squat estimated 1RM chart" width="200" /> | <img src="docs/screenshots/progress-session.png" alt="Session detail with sets and Adapted mark" width="200" /> |

| Effort trend |
|---|
| <img src="docs/screenshots/progress-effort.png" alt="Average RPE by week and by movement" width="220" /> |

## Project layout

```
android/                # Sweat Buddy Android app (Compose + Room)
  app/schemas/          # Exported Room schema JSON per version (committed; migration test assets)
  app/src/main/…/ui/    # MainShell + one folder per screen: onboarding/, today/, session/, week/, log/, progress/, gyms/, more/, guide/, components/
  app/src/test/         # ParityTest + per-feature parity tests (MovementGuideParityTest, BusyGymParityTest, OnboardingParityTest, SetLoggingParityTest, GuidedSessionParityTest, ProgressParityTest, PersonalRecordsParityTest) + Robolectric Room tests
content/                # movement-guides.json, shared by iPhone (bundle resource) and Android (assets)
Garage/                 # iPhone app
  GarageApp.swift       # @main + SwiftData container + Watch bridge activate
  ContentView.swift     # Tab shell: Today | Week | Progress | Gyms | More
  Garage.entitlements   # HealthKit + iCloud CloudKit
  Theme/                # Coal / orange tokens, Barlow type, shared chrome
  Fonts/                # Barlow and Barlow Condensed (SIL OFL 1.1)
  Models/               # SwiftData models + enums
  Data/                 # Seeds + ModelContainer (optional CloudKit)
  Services/             # AdaptationEngine, set logging rules + LastTimeService, guided session (GuidedSessionState, RestDefaults, PlateMath), ProgressService + OneRepMaxEstimator, EntitlementManager, Watch bridge/builder, HealthKit, CloudSync, …
  SweatBuddy.storekit   # Local StoreKit Testing products for Monthly and Sweat Buddy Lifetime
  Views/                # Onboarding, Today (incl. TodaySlotRow), Session (guided session), Week, Gyms, More, Log (SlotLogCard, SetRowView), Progress, Guide
GarageTests/            # XCTest unit tests hosted in Garage.app
GarageShared/           # Codable WatchConnectivity payload (phone + Watch); Live Activity attributes and Set done intent (phone + extension)
GarageWatch/            # watchOS companion (Today, simple log, guided Set done)
SweatBuddyLiveActivity/ # Widget extension: guided Live Activity on the Lock Screen and Dynamic Island
docs/                   # Phases, Watch setup, Android setup, coach import schema, mockups
docs/examples/          # Sample coach import JSON
docs/screenshots/       # Phase 0 mockup PNGs and live feature screenshots (onboarding, movement guide, logging, progress)
ARCHITECTURE.md         # Stack & data flow
CONTRIBUTING.md         # Docs-with-PR and conventions
```

## Build phases

| Phase | Status |
|---|---|
| 1. App foundation (shell, SwiftData, seeds, methodology) | Shipped |
| 2. Today session UI | Shipped |
| 3. Week + Log | Shipped |
| 4. Gyms + adaptation (engine + UI) | Shipped |
| 5a. Apple Health / HealthKit (read + write) | Shipped |
| 5b. iCloud Sync (SwiftData + CloudKit) | Shipped |
| 5c. Coach import (JSON paste/file → SwiftData) | Shipped |
| 5d. Generative programming (methodology + gym + results → week) | Shipped |
| 5e. Apple Watch companion (WatchConnectivity today + simple log) | Shipped |
| 6. Android phone app (Sweat Buddy, Health Connect write) | Shipped |
| 7. Workout scaling (fitness level, per-workout methodology, time and load, scaling check) | Shipped |
| 8. Movement guide (cues, faults, gym-aware easier and harder options, terms, Watch cue) | Shipped |
| 9. Busy gym swap (Equipment taken, session only) | Shipped |
| 10. First-run onboarding (goal, experience, gym, days per week → first week) | Shipped |
| 11. Set-level logging (sets, effort, last time, drafts, optional score) | Shipped |
| 12. Guided session, in-app (set checklist, rest timer, plate math, Bar weights) | Shipped |
| 13. Progress tab (history, PR board, estimated 1RM, charts, per-gym filter) | Shipped |
| 14. Guided session outside the app (Live Activity, Android ongoing notification, Watch **Set done**) | Shipped |
| 15. Design restyle (coal / orange tokens, Barlow type) | Shipped |
| 16. Membership (Monthly $28, Sweat Buddy Lifetime $300) | Shipped on `cursor/monetization-paywall-668c` |
| 17. Limitation flags (train around knees, shoulders, back, and more) | Shipped on `cursor/limitation-flags-bc7d` |
| 18. Warm-up with check-off | Shipped on `cursor/warmup-checkoff-1ebb` |
| 19. Monday review | Shipped on `cursor/monday-review-a9c6` |
| 20. Conditioning timers | Shipped |
| 21. Scaling presets | Shipped |
| 22. Form check + RPE trend | Shipped |
| 23. Warm-up collapsed strip | Shipped |
| 24. Timer audio cues | This change |
| Later | Multiplayer / live coach push; Wear OS and Android backup |

This change adds start countdown, work/rest beeps, and spoken cues on the existing conditioning timer and timed sets, plus a station-rotation interval workout that speaks the session’s movement names.

## Design system

Visual-only restyle (issue #33). Behavior, data models, and navigation are unchanged. Tokens and shared chrome are centralized so later screens inherit them:

| Token | Value |
|---|---|
| Background | `#141414` coal, dark-only |
| Card | fill `#22211f`, 1px border `#35342f`, radius 16 |
| Raised / plan card | fill `#2a2926`, radius 14 |
| Control border | `#4a4a45`, transparent fill |
| Text | `#f5f2ee`; secondary 50–68% |
| Accent | `#e83e08`; bright `#ff6a33` |
| Success | `#9ed69e` (checkmarks and PR arrows) |
| Progress | track `#333333`, fill `#ff6a33` |

Primary buttons are full-width solid accent, white ExtraBold text, radius 12, min height 44. Ghost buttons and chips use the control border. One solid-orange focal card per screen at most. Display titles use **Barlow Condensed**; body uses **Barlow**. Both families ship in the app under the SIL Open Font License 1.1.

Live iPhone captures of the restyle are in [`docs/screenshots/`](./docs/screenshots/).

## Screenshots

Live iPhone Simulator captures of the coal / orange restyle (also under [`docs/screenshots/`](./docs/screenshots/) and cataloged in [`docs/mockups.md`](./docs/mockups.md)).

| Screen | Preview |
|---|---|
| **Today** — session with Sweat Buddy wordmark, collapsed warm-up strip, slots, Start session, gym control | <img src="docs/screenshots/today.png" alt="Today session" width="220" /> |
| **Week** — calm Mon–Sun list with today highlighted | <img src="docs/screenshots/week.png" alt="Week overview" width="220" /> |
| **Log results · sets** — set rows, effort chips, last time, optional score | <img src="docs/screenshots/log-sets.png" alt="Set-level Log results" width="220" /> |
| **Gyms management** — list, Default, create from template | <img src="docs/screenshots/gyms-management.png" alt="Gyms management" width="220" /> |
| **Today · Active gym** — switcher sheet; switching re-adapts the session | <img src="docs/screenshots/today-gym-switcher.png" alt="Today gym switcher" width="220" /> |
| **Workout adapted** — **Adapted · was …** marks; no slots dropped | <img src="docs/screenshots/workout-adapted.png" alt="Adapted workout" width="220" /> |

## Docs

- [ARCHITECTURE.md](./ARCHITECTURE.md) — stack, models, adaptation, generative week, HealthKit, iCloud Sync, coach import, Watch
- [CONTRIBUTING.md](./CONTRIBUTING.md) — how to contribute; README/docs must ship with every PR
- [docs/phases.md](./docs/phases.md) — phase map vs product plan
- [docs/watch-companion.md](./docs/watch-companion.md) — Watch scheme, destinations, WatchConnectivity
- [docs/android-setup.md](./docs/android-setup.md) — Android build, Health Connect, and platform gaps
- [docs/testing.md](./docs/testing.md) — iPhone tests, Watch build, Android JVM tests, Room and SwiftData migration rules
- [docs/movement-guide-content.md](./docs/movement-guide-content.md) — movement guide JSON shape and authoring rules
- [docs/coach-import-schema.md](./docs/coach-import-schema.md) — portable coach JSON schema
- [docs/mockups.md](./docs/mockups.md) — Phase 0 screenshot captions + paths

## Notes

- Local-first: SwiftData on the iPhone and Room on Android are each authoritative for that phone. The two stores do not sync. The Watch mirrors today’s adapted session; optional iCloud Sync uses the member’s private CloudKit database — no custom backend. Coach import is file/paste only (no live coach push in this cut). Logged results do not transfer from iPhone to Android.
- Prefer pattern/equipment language over branded programming styles everywhere (UI, seeds, docs).
- **On `main`:** iPhone and Watch celebration (#16), Sweat Buddy rename (#17), the Android phone app (#18), workout scaling (#19), the test harness with smaller Android screen files (#20), the movement guide (#21), the Equipment taken / Busy gym swap (#22), first-run onboarding (#23), set-level logging (#24), the in-app guided session (#25), the Progress tab (#26), and the Live Activity / Watch **Set done** work (#27). The design restyle (#33) is the base of this branch. This change adds Monthly and Sweat Buddy Lifetime.
- User-facing name is **Sweat Buddy**. Internal Xcode / bundle / CloudKit names remain `Garage`.

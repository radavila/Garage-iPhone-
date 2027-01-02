# Apple Watch companion

Sweat Buddy ships a **watchOS 10+** companion (`GarageWatch`) paired with the iPhone app. The Watch display name is **Sweat Buddy**. Watch chrome follows the same coal / orange tokens as the phone (`WatchTheme`), with Barlow Condensed for the wordmark, session title, and rest countdown. The phone remains the SwiftData source of truth; the Watch mirrors today’s adapted session over **WatchConnectivity**. Internal scheme, target, and bundle IDs stay `Garage` / `GarageWatch` / `com.garage.Garage`.

## What the Watch shows

| Surface | Behavior |
|---|---|
| **Today** | Session title, scaled adapted slot list (movement + prescription), pattern / Adapted marks, and the first movement guide cue under each slot (`WatchSlotPayload.cue`, optional). A slot swapped by the phone's **Equipment taken** or **Busy gym** shows **Swapped · bench taken** in the same `adaptedLabel` field (no payload change). Marking equipment taken happens on the phone only. A **Last:** line per slot (for example `Last: 3×5 @ 185 lb`) shows the most recent log of the performed movement at any gym. Methodology, fitness, time, and load stay on the phone. |
| **Active gym** | Name from phone `UserSettings.activeGymId` |
| **Start** | Local “in progress” state + phone persists `Workout.startedAt` |
| **Complete** | Optional wrist score (Digital Crown / steppers; starts blank, and blank saves as 0 = not scored) → phone marks workout complete + `SessionResult` score. This simple log writes no slot or set rows. Watch then shows compact **Session complete**. If Sweat Buddy on iPhone is in the foreground, the phone also shows the full celebration. **Completed** on Watch records duration and time domain. After that finish moment, Watch can show the one-line **Scaling** fit the phone wrote. |
| **Warm-up** | Today’s 5–8 minute warm-up items (`WatchWorkoutPayload.warmup`, optional) with check-off and **Skip**. Toggle sends `toggleWarmUp`; Skip sends `skipWarmUp`. Skip never marks the workout missed. |
| **Guided session** | While a guided session runs on the phone, a card at the top of Today shows the current slot, set n of m with its load and reps, and the rest countdown (`WatchWorkoutPayload.guided`, optional). **Set done** sends `completeSet` with the set's id; the phone applies it only if that set is still the next open one, then republishes. A haptic plays at rest end while the Watch app is open. On watchOS 11 and later the phone's Live Activity also appears in the Smart Stack. |
| **Conditioning timer** | While a paid timer runs, a card shows the mode, clock, and completed rounds (`WatchWorkoutPayload.conditioning`, optional). **Round done** sends `roundDone` with the completed-round count the Watch saw; the phone ignores a stale tap. Spoken cues and beeps play on the phone, not the Watch. |
| **Full log on iPhone** | Asks phone to open the full Log results sheet for set-by-set logging. Saving or skipping on the phone shows the phone celebration. Watch shows the compact celebration when the completed session arrives. |

Non-goals (v1): gym inventory editing, coach import, iCloud toggle, Health connect UI, complications.

## How to run (Xcode)

1. Open `Garage.xcodeproj`.
2. Select the **GarageWatch** scheme.
3. Choose a **Watch** destination (paired Watch simulator, or a physical Watch paired to a device that has Sweat Buddy installed).
4. Set your **Development Team** on both **Garage** and **GarageWatch** targets if needed.
5. Run (⌘R). Prefer launching **Sweat Buddy** (Garage scheme) on the paired iPhone first so today’s session seeds and mirrors.

Bundle IDs:

- iPhone: `com.garage.Garage`
- Watch: `com.garage.Garage.watchkitapp`
- Live Activity extension (iPhone): `com.garage.Garage.LiveActivity` (needs its App ID registered before device installs; see the README's Live Activity signing step)

The **Garage** scheme embeds `GarageWatch.app` under the iPhone app’s Watch content. Building Garage also builds the companion.

> Cloud agents cannot compile or run watchOS. Use a Mac with Xcode 16+.

## Architecture sketch

```
iPhone Sweat Buddy                     Apple Watch
─────────────                          ───────────
SwiftData + AdaptationEngine
        │
WatchSessionBuilder ──► WatchTodayPayload
        │
PhoneWatchBridge ── WCSession.updateApplicationContext ──► WatchSessionStore
        ▲                                                      │
        └── WCSession messages (start / complete / openLog / finishCelebration / completeSet) ◄──┘
```

Shared Codable types live in `GarageShared/WatchSessionPayload.swift` (membership on both targets). New fields are optional and additive, so `payloadVersion` stays 1 and older Watch builds keep decoding: `WatchSlotPayload.lastTime` is a ready-to-show string, `loggedScore` is nil when the session was not scored, and `WatchWorkoutPayload.guided` is nil unless a guided session is running. `WatchWorkoutPayload.warmup` is nil on rest days and completed sessions. `WatchPhoneMessage.setId` is set only for `completeSet`. `WatchPhoneMessage.warmUpItemId` is set only for `toggleWarmUp`. Pattern/equipment language only — no branded methodology company names.

## Offline / unpaired

- If the phone is unreachable, Start/Complete queue via `transferUserInfo` when possible.
- DEBUG builds show a small preview session when no application context has arrived yet so UI can be reviewed in Simulator alone. Launch with `-GarageWatchGuidedPreview` to add a resting guided card to that preview.

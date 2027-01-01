# Movement guide content

The movement guide is bundled, read-only content in [`content/movement-guides.json`](../content/movement-guides.json). The same file ships in both apps: iPhone copies it into the app bundle, and Android adds `content/` as an extra assets directory. Nothing is downloaded and nothing is stored in SwiftData or Room.

## File shape

```json
{
  "version": 1,
  "movements": [
    {
      "key": "back_squat",
      "patternArt": "squat",
      "summary": "Two or three sentences.",
      "cues": ["First cue.", "Second cue.", "Third cue."],
      "faults": [{ "fault": "What goes wrong.", "fix": "How to fix it." }],
      "easier": [{ "movementKey": "goblet_squat" }],
      "harder": [{ "text": "Pause back squat: hold two seconds at the bottom", "needs": ["barbell", "plates", "rack"] }]
    }
  ],
  "glossary": [{ "key": "rpe", "term": "RPE", "definition": "Plain-language definition." }]
}
```

| Field | Rule |
|---|---|
| `key` | A catalog movement key (`SeedData.movements` on iPhone, `SeedCatalog.movements` on Android). Every catalog movement has exactly one entry. |
| `patternArt` | The movement's catalog pattern: `squat`, `hinge`, `press`, `pull`, `monostructural`, or `core`. It picks one of six pattern illustrations. |
| `summary` | Two or three sentences: what the movement is and what it trains. |
| `cues` | Exactly three, in the order you would think of them during a rep. |
| `faults` | One or two `{fault, fix}` pairs. |
| `easier`, `harder` | At least one option each. An option is either `{"movementKey": "…"}` (a different catalog movement; its equipment comes from the catalog) or `{"text": "…", "needs": ["…"]}` (plain text plus the equipment keys it needs). |
| `glossary` | Must include `score`, `rpe`, `rir`, `sets_reps`, `at_rpe`, `time_domain`, `estimated_1rm`, and `adapted`. |

Options are labeled against the active gym: **Available here** when every needed equipment key is enabled, otherwise **Needs:** followed by the missing equipment names. Options never change a slot.

**Form check** reads the same file. It shows one cue at a time from `cues`, cycles with **Another cue**, then the first faults with their fixes, then the same gym-checked easier and harder options. No extra content fields are required.

## Writing rules

- **Tone:** short, plain, encouraging. Write to a newer lifter standing in the gym. One idea per cue.
- **Pattern and equipment language only.** Never name a branded methodology, program, gym chain, or named workout. Describe equipment generically ("air bike", not a product name).
- **No medical claims.** Do not diagnose, mention injury or pain, promise rehabilitation, or suggest a medical category. Fitness level stays the member's own choice.
- **Conservative, widely accepted cues.** If a cue is debated, leave it out.
- **Gym equipment is a hard constraint.** Every text option lists the equipment it needs, so the app can say what the gym is missing.
- The catalog movement **Ab-mat sit-up** keeps its name; guide copy says "abdominal mat".

## Adding a movement

1. Add the movement to the catalog on both platforms (`Garage/Data/SeedData.swift` and `android/…/domain/Catalog.kt`).
2. Add its entry to `content/movement-guides.json` following the rules above.
3. Run the iPhone `MovementGuideContentTests` and the Android `MovementGuideParityTest`. They fail if a catalog movement has no guide, the cue count is wrong, an option points at an unknown movement or equipment key, `patternArt` does not match the catalog pattern, or the copy contains a banned or medical term.
4. Update the movement count in `README.md` if it changed.

## Review

Robert reviews guide copy in the pull request before it merges.

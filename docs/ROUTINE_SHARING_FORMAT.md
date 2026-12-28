# Carbide routine and program sharing format

Carbide exports a single routine (library workout) or a multi-week training program as versioned JSON. The same document can travel as a `.json` file or as a compact share link.

Nothing in this format is executed. Import always shows a preview and writes only after the lifter confirms.

## Document

```json
{
  "schemaVersion": 1,
  "kind": "routine",
  "name": "Push A",
  "exportedAt": "2026-12-28T12:00:00Z",
  "sessionsPerWeek": 1,
  "weeks": [
    {
      "weekIndex": 1,
      "name": "Week 1",
      "days": [
        {
          "name": "Push A",
          "exercises": [
            {
              "name": "Barbell Bench Press",
              "sets": 3,
              "reps": "8-12",
              "weight": 135,
              "weightUnit": "lb",
              "restSeconds": 90,
              "supersetGroup": "A",
              "supersetOrder": 0
            },
            {
              "name": "Barbell Overhead Press",
              "sets": 3,
              "reps": "8-10",
              "restSeconds": 90,
              "supersetGroup": "A",
              "supersetOrder": 1
            }
          ]
        }
      ]
    }
  ]
}
```

| Field | Required | Notes |
| --- | --- | --- |
| `schemaVersion` | yes | Integer. This document describes version `1`. Any other value is rejected. |
| `kind` | yes | `routine` (one workout) or `program` (one or more weeks). |
| `name` | yes | Routine or program name. Trimmed; empty names are rejected. |
| `exportedAt` | no | ISO-8601 timestamp. Ignored on import. |
| `sessionsPerWeek` | no | `1...7`. Defaults to the longest week’s day count. |
| `weeks` | yes | At least one week. A routine uses a single week with a single day. |
| `weeks[].weekIndex` | yes | 1-based week number. |
| `weeks[].name` | no | Display label such as `Week 1`. |
| `weeks[].days` | yes | At least one day. |
| `days[].name` | yes | Workout / day name. |
| `days[].exercises` | yes | At least one exercise. |
| `exercises[].name` | yes | Exercise name as exported. Import maps it through the #165 matcher. |
| `exercises[].sets` | yes | Integer `1...20`. |
| `exercises[].reps` | yes | Target reps, including ranges such as `8-12`. |
| `exercises[].weight` | no | Target load. Must be finite and `>= 0`. Maximum `10000` lb or `5000` kg. |
| `exercises[].weightUnit` | no | `lb` or `kg`. Defaults to `lb` when `weight` is present. |
| `exercises[].restSeconds` | no | Rest target in seconds. Defaults to `90`. |
| `exercises[].supersetGroup` | no | Shared label (`A`, `B`, …) for a superset or circuit. |
| `exercises[].supersetOrder` | no | 0-based order inside the group. |
| `exercises[].notes` | no | Optional coaching note. |

Unknown keys are ignored. Malformed JSON, an unsupported `schemaVersion`, empty weeks/days/exercises, or invalid set counts import nothing.

## Share link

```
carbide://import?payload=<encoded>
```

`fitlog://import?payload=<encoded>` is accepted as the same import action.

Encoding:

1. UTF-8 JSON for `schemaVersion` 1.
2. If the JSON is larger than 1,500 bytes, zlib-compress it and prefix the payload with `z.`; otherwise prefix with `j.`.
3. Base64url-encode the bytes (`+` → `-`, `/` → `_`, padding stripped).

Safety limits:

- Encoded payload length ≤ 24,000 characters.
- Decoded / decompressed JSON ≤ 65,536 bytes.
- JSON file import ≤ 1,048,576 bytes. The file size is checked before the file is read.
- Payload alphabet is base64url plus the `j.` / `z.` prefix.
- Only the `import` host is honored. Other hosts and schemes are ignored.
- A corrupt, oversized, or truncated payload shows an error and imports nothing.

Large programs should be shared as a `.json` file when the link would exceed the size cap.

## Import behavior

1. Parse and validate the document. Fail closed.
2. Show a preview: name, weeks/days, exercises, set/rep/weight/rest targets, superset badges, Matched / Suggested / Unmatched mapping, and active training-limitation flags.
3. Mapping remaps stay in memory until Confirm. Confirmed remaps are saved to the #165 mapping-memory store.
4. Confirm creates **new** library workouts. Existing routines are never overwritten. A routine name collision requires an explicit “Create as new” choice.
5. Carbide keeps one active program. Importing a program while another is active requires an explicit choice: **Replace active program** or **Import workouts only**. The preview never describes that import as creating a second active program copy.
6. Starting an imported workout still runs the existing training-limitation checks (#147 / #163).

---
reader: developer
---

# How mac-reclaim works

```
 ┌──────────── ~/.claude/scripts/zreclaim ────────────┐
 │ home.py: kinds, sizes, in-use, clear, the lock     │
 │ kept result: ~/.local/state/zcmd/zreclaim/home.json│
 └───────┬──────────────────────────────▲─────────────┘
    JSON │ one object a line            │ argv
 ┌───────▼──────────────────────────────┴─────────────┐
 │ mac-reclaim: Contract -> Store -> views            │
 └────────────────────────────────────────────────────┘
```

The command owns every fact and every deletion; `contract.md` beside it is the JSON. mac-reclaim draws it, and
has no rule of its own about what may go. The jobs the window is built around are in `AGENTS.md`.

## Runs

| When | Runs |
|---|---|
| Opening | `zreclaim home --json --kept`; with no kept result, a scan |
| Scan | `zreclaim home --json --fresh`: a `start` line, a `kind` line each, then `result` |
| Stop, or quitting mid-scan | SIGTERM; zreclaim stops everything the scan started |
| Going into a folder | `zreclaim look --json -- PATH`, once until the next scan |
| Clear | `zreclaim clear KIND ITEM... -y --json [--skip-missing]` a kind at a time, every tick by its item's name (a cache its own tool clears, and the Trash, go by the kind), then `zreclaim trash --json -- PATH...`; what is gone at once goes first. `--kept` again after each |
| Stop during a clear | SIGTERM, from zreclaim 1.5: it finishes the item it is on and reports the rest as still here |
| After a scan, with something ticked in a folder | `zreclaim look` for that folder again; Clear waits for it |
| Cleared | `zreclaim history --json` and `zreclaim trashed --json` |
| Put back, Empty now | `zreclaim put-back ID... --json`, `zreclaim empty ID... -y --json` |
| Settings | `zreclaim -V` |

Each run goes through `zsh -lc 'exec "$0" "$@"'`, so folders set in `~/.zprofile` (compiled Python, model
caches) are the ones a terminal sees. `ZRECLAIM_BY=mac-reclaim` is kept in the result.

## Files

| File | Job |
|---|---|
| `Command/Contract.swift` | Decodes each line; a missing field or another schema is refused whole |
| `Command/Zreclaim.swift` | Finds and runs the command, a line at a time |
| `Model/Thing.swift` | The result as things in four sections, and what "I need 50 GB" ticks |
| `Model/Store.swift` | State, ticks, where the right side is, scan, clear, search |
| `Model/Plan.swift` | What one press of Clear runs, and the receipt of what it did |
| `Model/Words.swift` | Sizes, ages and names as they are written |
| `UI/MainView.swift` | The bar, the free figure with its strip, the foot |
| `UI/ThingList.swift` | The left: things by section |
| `UI/Pane.swift` | The right: one thing and what is in it, a clear under way, the receipt, Cleared |
| `UI/TreeMap.swift` | Things as blocks |
| `UI/Cards.swift` | The one question, Settings, Keys |
| `Shell/` | Window, menu, keys, appearance |
| `Preview/` | Made-up data, pictures, rehearsal, cost probe |
| `SelfTest.swift` | The checks |

## Checking it without a screen

| Flag | Does |
|---|---|
| `--self-test` | Words, parsing, states, keys, the contract, and a real clear in a made home folder |
| `--pictures <dir> [names] [--live]` | Every state, dark and light, in windows under the desktop picture |
| `--rehearse <dir> "<steps>" [--state name] [--live]` | Keys and clicks on the real window; `--live` reads the real disk and clears nothing |
| `--probe-cost <seconds> [scan]` | The app's own processor time and memory |
| `--dump` | The last result as the window would show it, as text |

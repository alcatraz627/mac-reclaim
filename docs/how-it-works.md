---
reader: developer
---

# How Space works

```
 ┌──────────── ~/.claude/scripts/zreclaim ────────────┐
 │ home.py: kinds, sizes, in-use, clear, the lock     │
 │ kept result: ~/.local/state/zcmd/zreclaim/home.json│
 └───────┬──────────────────────────────▲─────────────┘
    JSON │ one object a line            │ argv
 ┌───────▼──────────────────────────────┴─────────────┐
 │ Space: Contract -> Store -> views                  │
 └────────────────────────────────────────────────────┘
```

The command owns every fact and every deletion; `contract.md` beside it is the JSON. Space draws it, and
has no rule of its own about what may go.

## Runs

| When | Runs |
|---|---|
| Opening | `zreclaim home --json --kept`; with no kept result, a scan |
| Scan | `zreclaim home --json --fresh`: a `start` line, a `kind` line each, then `result` |
| Stop, or quitting mid-scan | SIGTERM; zreclaim stops everything the scan started |
| Clear | `zreclaim clear KIND [ITEM...] -y --json`, one after another for a group, then `--kept` again |
| Settings | `zreclaim -V` |

Each run goes through `zsh -lc 'exec "$0" "$@"'`, so folders set in `~/.zprofile` (compiled Python, model
caches) are the ones a terminal sees. `ZRECLAIM_BY=Space` is kept in the result, and a result scanned from a
terminal says so under the free figure.

## Files

| File | Job |
|---|---|
| `Command/Contract.swift` | Decodes each line; a missing field or another schema is refused whole |
| `Command/Zreclaim.swift` | Finds and runs the command, a line at a time |
| `Model/Store.swift` | State, scan, clear, cursor, search |
| `Model/Plan.swift` | What a button runs, and what a clear did |
| `Model/Rows.swift` | The list as one run of rows |
| `UI/` | Ring, header, list, cards, theme |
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

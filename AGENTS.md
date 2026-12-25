# mac-reclaim agent guide

Reader: an agent about to change this repo.

## Intent

Answer one question: what do I let go, and how much room do I really get? In ten seconds a stranger can say
how much is free, how much more is one press away, and what the big things are. Owner, 2026-12-25: "ensure it
doesn't fight or contradict the underlying cli too".

## Jobs

Each one starts and ends inside the window. A change that breaks a row here is a regression, whatever the tests say.

| Job | From | To |
|---|---|---|
| S1 | "I need 50 GB" | Press 50 GB: the safest things are ticked until it is reached, and what is short is said with the next thing to look at. Clear. The free figure is higher by what was promised |
| S2 | "What is the biggest thing, can it go?" | The blocks. Press one: what it is, and a yes, a no with the reason, or a way inside |
| S3 | "What did I just clear?" | A receipt: each thing, what came back, what stayed and why, what to do next. Kept under Cleared |
| S4 | "Old models and games" | Your call, longest untouched first, one press ticks the old ones |
| S5 | "What is in this folder?" | Press it, go in as deep as needed, tick what goes |
| S6 | "I changed my mind" | Untick, Stop between two things, Put back from the Trash |
| S7 | "Why can this not go?" | The program that holds it, by name, and Look again |

| Rule | Why |
|---|---|
| The unit is a thing a person names: one model, one game, one folder | `gemma4:26b`, 17 GB and 6 months old, was two presses deep in 0.1.0 |
| The size on a row is what it gives back. When that is less than its size on disk, the details say both | The Trash said 41.9 GB and gave 3 |
| One total, one Clear. Ticking is free, clearing asks once | 0.1.0 had twelve Clear buttons, none of them an answer |
| "Free now" is measured before and after, never a sum of sizes | Files can share their blocks with a copy |
| "I need N GB" takes only what is rebuilt, then what can be downloaded again and is untouched for two months. It falls short rather than reach further | Nobody's data goes on a round figure |

## Who owns what

| Thing | Owner |
|---|---|
| Kinds, names, groups, order, sizes, what comes back, `lost` words, in-use and by whom, what may be cleared together, what may go to the Trash, every deletion and put-back, the history, the lock, the kept result | `zreclaim` (`~/.claude/scripts/zreclaim/`, `contract.md` is its JSON) |
| The four sections, the blocks, search, keys, what a goal ticks, when to ask | mac-reclaim |

A gap is fixed in `zreclaim`, with a test there. Never delete a file from Swift, never add a rule about
what may go, and never parse the printed text.

## Layout

`docs/how-it-works.md` lists every file.

| Part | Code |
|---|---|
| The door to the command | `Sources/mac-reclaim/Command/` |
| State and plans | `Sources/mac-reclaim/Model/` |
| Views | `Sources/mac-reclaim/UI/` |
| Window, keys, appearance | `Sources/mac-reclaim/Shell/` |
| Pictures, rehearsal, probe, made-up data | `Sources/mac-reclaim/Preview/` |
| Shared kit | `Vendor/` (copy of `../claude-mac-kit`; edit the kit, run its `scripts/kit-sync.sh`) |

## Build, run, test

```bash
./build.sh                 # release build, ./mac-reclaim.app
./build.sh --install       # and copy to ~/Applications
tests/run.sh               # zreclaim's tests, then --self-test (must end ALL PASS)
.build/debug/mac-reclaim --pictures .claude/output/pictures
.build/debug/mac-reclaim --rehearse .claude/output/rehearsal "key down; key right; shot open"
~/Applications/mac-reclaim.app/Contents/MacOS/mac-reclaim --probe-cost 60
```

Never open a window on the owner's screen from a test or a check. The picture, rehearsal and probe modes
run as `.prohibited` under the desktop picture. Never run a clear on the real Mac: the self-test makes its own
home folder (`ZRECLAIM_HOME`).

## Before calling a change done

1. `tests/run.sh` passes. A new promise has a check that fails without it.
2. For a UI change, `--pictures` and read every state touched, dark and light.
3. For a key or click, `--rehearse` it and read the picture.
4. `python3 ~/.claude/scripts/standards/standards.py audit .` has 0 failures. `suites.py breaks` (tests/suites.json) breaks each promise in a copy.
5. Install, and have the real screen checked by someone who may use it.

## Release

Set `VERSION`, add the `CHANGELOG.md` entry, `tests/run.sh`, `./build.sh --install`, commit, tag,
`~/.claude/conventions/release-notes.md`.

## Constraints

- The app never deletes or moves a file. Clearing is `zreclaim clear`, a folder or file goes with `zreclaim trash`; both
  are asked once, with the lines ready to copy.
- Empty now deletes only what zreclaim moved to the Trash, by the names it gave out, whoever asked for the move. It takes a
  second press, and asks again when the list changed in between.
- A tick is on one thing, known by the command that takes it (`Thing.act`). A clear names each one; never the kind for a list.
- What the command could not measure (`null`) is said to be unknown. Its size on disk never stands in for it.
- A missing field or an unknown schema shows no figures, never half of them.
- While a scan or a clear runs, no Clear is offered or run.
- Safe to clear holds only kinds with `clear.bulk`.
- A tick stands only on something still there and still free: a new result drops the others.
- Sizes count 1000, and the free figure is Finder's (`zreclaim` works it out), so macOS, the terminal and
  mac-reclaim show one number.
- Names of folders and tools only; never a file's contents.
- Closing the window quits; a clear finishes first, a scan is stopped with everything it started.
- No menu bar icon, login item, LaunchAgent or background work.
- Sleeping cost: nothing runs on a timer except the elapsed count while a scan or clear is visible.
- Flair to keep: the blocks and the strip drawn from the disk, striped where something is ticked to go (living data);
  both gliding as things are found, ticked and cleared (motion); the icon, a ring of the cost colours (identity).

## Differs from the Mac app standard

| Standard | Here | Why |
|---|---|---|
| Menu bar app, Dock switch off by default | Ordinary window with a Dock icon, no menu bar item | The owner's choice for mac-reclaim |
| Five text sizes | Three | The build brief |
| Settings as tabs with a banner | A card over the one screen (⌘,) | Three rows of settings |
| Keys rebindable | Listed (⌘/), fixed | Not built |
| Widget | None | Not asked for |

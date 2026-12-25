# Space agent guide

Reader: an agent about to change this repo.

## Intent

Say in ten seconds what fills the disk and what is lost if each thing goes, and give room back safely.
Compact rows, comfortable spacing; the focal point is the ring at the top. Owner, 2026-12-25: "ensure it
doesn't fight or contradict the underlying cli too".

## Who owns what

| Thing | Owner |
|---|---|
| Kinds, names, groups, order, sizes, `lost` words, in-use, what may be cleared together, every deletion, the lock, the kept result | `zreclaim` (`~/.claude/scripts/zreclaim/`, `contract.md` is its JSON) |
| Colour, symbols, the ring, search, keys, when to ask | Space |

A gap is fixed in `zreclaim`, with a test there. Never delete a file from Swift, never add a rule about
what may go, and never parse the printed text.

## Layout

`docs/how-it-works.md` lists every file.

| Part | Code |
|---|---|
| The door to the command | `Sources/Space/Command/` |
| State and plans | `Sources/Space/Model/` |
| Views | `Sources/Space/UI/` |
| Window, keys, appearance | `Sources/Space/Shell/` |
| Pictures, rehearsal, probe, made-up data | `Sources/Space/Preview/` |
| Shared kit | `Vendor/` (copy of `../claude-mac-kit`; edit the kit, run its `scripts/kit-sync.sh`) |

## Build, run, test

```bash
./build.sh                 # release build, ./Space.app
./build.sh --install       # and copy to ~/Applications
tests/run.sh               # zreclaim's tests, then --self-test (must end ALL PASS)
.build/debug/Space --pictures .claude/output/pictures
.build/debug/Space --rehearse .claude/output/rehearsal "key down; key right; shot open"
~/Applications/Space.app/Contents/MacOS/Space --probe-cost 60
```

Never open a window on the owner's screen from a test or a check. The picture, rehearsal and probe modes
run as `.prohibited` under the desktop picture. Never run a clear on the real Mac: the self-test makes its own
home folder (`ZRECLAIM_HOME`).

## Before calling a change done

1. `tests/run.sh` passes. A new promise has a check that fails without it.
2. For a UI change, `--pictures` and read every state touched, dark and light.
3. For a key or click, `--rehearse` it and read the picture.
4. `python3 ~/.claude/scripts/standards/standards.py audit .` has 0 failures.
5. Install, and have the real screen checked by someone who may use it.

## Release

Set `VERSION`, add the `CHANGELOG.md` entry, `tests/run.sh`, `./build.sh --install`, commit, tag,
`~/.claude/conventions/release-notes.md`. The repo has no remote yet.

## Constraints

- The app never deletes a file. Clearing is `zreclaim clear`, shown as it will run, asked once.
- A missing field or an unknown schema shows no figures, never half of them.
- While a scan or a clear runs, no Clear is offered or run.
- A group button takes only kinds with `clear.bulk`. While searching, no button clears more than is shown.
- Sizes count 1000, and the free figure is Finder's (`zreclaim` works it out), so macOS, the terminal and\n  Space show one number.
- Names of folders and tools only; never a file's contents.
- Closing the window quits; a clear finishes first, a scan is stopped with everything it started.
- No menu bar icon, login item, LaunchAgent or background work.
- Sleeping cost: nothing runs on a timer except the elapsed count while a scan or clear is visible.
- Flair to keep: the ring that lights a kind from the list and the list from the ring (living data);
  slices and rows gliding as things are found and cleared, and the tick that draws itself (motion);
  the translucent header (material); the icon, a ring of the five cost colours (identity).

## Differs from the Mac app standard

| Standard | Here | Why |
|---|---|---|
| Menu bar app, Dock switch off by default | Ordinary window with a Dock icon, no menu bar item | The owner's choice for Space |
| Five text sizes | Three | The build brief |
| Settings as tabs with a banner | A card over the one screen (⌘,) | One screen; the ring is the banner |
| Keys rebindable | Listed (⌘/), fixed | Not built in 0.1.0 |
| Widget | None | Not asked for |

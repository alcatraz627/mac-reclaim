<p align="center"><img src="assets/cover.svg" alt="mac-reclaim" width="100%"></p>

Say how much room you need, and mac-reclaim ticks the safest things that make it. It shows what fills the Mac, what
each thing is, whether it can go and what comes back, and it clears through `zreclaim`, never by itself.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-lightgrey) ![version 0.2.0](https://img.shields.io/badge/version-0.2.0-blue) ![licence](https://img.shields.io/badge/licence-MIT-green)

<p align="center"><img src="assets/screenshots/disk-dark.png" alt="50 GB asked for: what is ticked on the left, the disk as blocks on the right" width="80%"></p>

## What it does

| | |
|---|---|
| Make room | Press 50 GB or 100 GB. What is rebuilt by itself is ticked first, then old downloads. If that is not enough it says how much is short, and what to look at next |
| The list | Safe to clear, Your call, Your folders, and what stays. Each row's size is what comes back, not what it takes |
| The blocks | The whole disk, each thing as large as the room it takes. Press one for what it is, why it can or cannot go, and what is in it, as deep as the folders go |
| Clearing | Tick anything, anywhere, then one Clear and one question. Folders, large models and emulators go to the Trash for 7 days |
| The receipt | What went, how much more is free now, what stayed and why |
| Cleared | Every past clear, with Put back and Empty now for what mac-reclaim put in the Trash |
| Scanning | The last result shows at once with its age. A new scan fills in as each kind is measured, and can be stopped |
| Not looked at | Folders macOS keeps closed are named, with a way to Full Disk Access |

<p align="center"><img src="assets/screenshots/confirm-light.png" alt="The one question before a clear: what is gone at once and what goes to the Trash" width="80%"></p>

## Quick start

Needs the Command Line Tools and [`zreclaim`](https://github.com/alcatraz627/its-my-claude/tree/main/scripts/zreclaim)
1.4.0 or newer at `~/.local/bin/zreclaim`.

```bash
./build.sh --install     # builds and copies mac-reclaim.app to ~/Applications
open ~/Applications/mac-reclaim.app
```

mac-reclaim is an ordinary app: a Dock icon while its window is open, nothing running once it is closed. Full
Disk Access is optional; without it mac-reclaim says what it could not look at.

Sizes count 1000 to the unit, and the free figure is the one Finder and the Storage settings show, so
`zreclaim home`, mac-reclaim and macOS say the same.

## Keys

`⌘/` shows them all. The main ones: arrows or `j` `k` move, `→` `←` go inside and come back, `Space` ticks,
`⌘1` to `⌘3` make room, `⌘Return` clears what is ticked and confirms, `⌘L` shows what was cleared, `⌘F` searches,
`⌘R` scans, `⌘O` shows in Finder, `⌘Y` Quick Look.

## Develop and test

```bash
tests/run.sh             # the command's tests, then the app's self-test against the installed command
./build.sh --test        # the self-test alone
```

## Docs

| Doc | What it covers |
|---|---|
| [docs/how-it-works.md](docs/how-it-works.md) | The line between the app and the command, and each file |
| [AGENTS.md](AGENTS.md) | For an agent about to change the app |
| [CHANGELOG.md](CHANGELOG.md) | What changed |

## Licence

MIT. See [LICENSE](LICENSE).

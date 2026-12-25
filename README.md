<p align="center"><img src="assets/cover.svg" alt="Space" width="100%"></p>

Space is a Mac window over `zreclaim home`: what fills the disk, what is lost if each thing goes, and a
button that gives the room back through `zreclaim clear`. It never deletes anything itself.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-lightgrey) ![version 0.1.0](https://img.shields.io/badge/version-0.1.0-blue) ![licence](https://img.shields.io/badge/licence-MIT-green)

<p align="center"><img src="assets/screenshots/disk-dark.png" alt="The disk as a ring of groups, with each kind below it" width="80%"></p>

## What it does

| | |
|---|---|
| The ring | The whole disk. Each kind `zreclaim` knows is a slice, coloured by what losing it costs; grey is the rest of what is used; the empty part is free |
| The list | zreclaim's groups, in its order, with its names, sizes and words. Open a kind to see its items |
| Clearing | One question, with the exact `zreclaim clear` line, ready to copy. What zreclaim refuses is listed with its reason |
| Scanning | The last result shows at once with its age. A new scan fills in as each kind is measured, and can be stopped |
| Not looked at | Folders macOS will not open are counted at the foot, with a way to Full Disk Access |

<p align="center"><img src="assets/screenshots/confirm-light.png" alt="The question before a clear, with the commands it runs" width="80%"></p>

## Quick start

Needs the Command Line Tools and [`zreclaim`](https://github.com/alcatraz627/its-my-claude/tree/main/scripts/zreclaim)
1.3.0 or newer at `~/.local/bin/zreclaim`.

```bash
./build.sh --install     # builds and copies Space.app to ~/Applications
open ~/Applications/Space.app
```

Space is an ordinary app: a Dock icon while its window is open, nothing running once it is closed. Full
Disk Access is optional; without it Space says what it could not look at.

Sizes count 1000 to the unit, and the free figure is the one Finder and the Storage settings show, so
`zreclaim home`, Space and macOS say the same.

## Keys

`⌘/` shows them all. The main ones: arrows or `j` `k` move, `→` `←` open and close, `Space` ticks an item,
`⌘⌫` asks to clear, `⌘Return` confirms, `⌘F` searches, `⌘R` scans, `⌘O` shows in Finder, `⌘Y` Quick Look.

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

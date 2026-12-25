#!/usr/bin/env python3
"""Makes a small home folder to try mac-reclaim on, with the real zreclaim and nothing of yours in it.

  python3 tests/made-home.py DIR     then     mac-reclaim --rehearse OUT "steps" --home DIR

DIR gets `home`, `state` and `bin`. The tools in `bin` stand in for npm, Ollama and the Trash command, so
a clear there reaches no real cache or model. About 700 MB. Throw DIR away when done.
"""
import os
import sys
import time

if len(sys.argv) != 2 or sys.argv[1].startswith("-"):
    sys.exit(__doc__)
root = os.path.realpath(sys.argv[1])
if os.path.exists(os.path.join(root, "home")):
    sys.exit(f"made-home: {root} already has one")
home, tools = os.path.join(root, "home"), os.path.join(root, "bin")
os.makedirs(tools)


def put(name, megabytes, days=0):
    path = os.path.join(home, name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(os.urandom(megabytes << 20))
    for one in (path, os.path.dirname(path)):
        os.utime(one, (time.time() - days * 86400,) * 2)


def tool(name, body):
    path = os.path.join(tools, name)
    with open(path, "w") as f:
        f.write("#!/bin/sh\n" + body)
    os.chmod(path, 0o755)


put(".npm/_cacache/index", 60)
put(".cache/Python" + home + "/old-site/app.cpython-312.pyc", 12)
put(".cache/Python" + home + "/scratch/run.cpython-312.pyc", 7)
put("Code/shop/dist/bundle.js", 25, 40)
put("Code/shop/src/main.js", 1, 40)
put("Code/shop/node_modules/lib/index.js", 45, 40)
put("Code/blog/build/index.html", 18, 5)
put("Code/blog/src/post.md", 1, 5)
put("Movies/Screen recordings/demo take 1.mov", 80, 190)
put("Movies/Screen recordings/demo take 2.mov", 70, 190)
put("Movies/Screen recordings/walkthrough.mov", 30, 20)
put("Movies/Holiday 2019/beach.mp4", 90, 400)
put("Downloads/Shown_App_1.2.dmg", 35, 120)
put("Downloads/bank statement.pdf", 2, 30)
os.makedirs(os.path.join(home, "Applications/Shown App.app"))
put("Old laptop/photos.zip", 110, 700)
put(".Trash/draft.key", 20, 3)
hub = ".cache/huggingface/hub/models--org--"
put(hub + "speech-large/blobs/weights", 55, 210)
put(hub + "tiny-draw/blobs/weights", 22, 6)
for one, days in (("speech-large", 210), ("tiny-draw", 6)):
    model = os.path.join(home, hub + one)
    os.makedirs(os.path.join(model, "snapshots/r"))
    os.symlink("../../blobs/weights", os.path.join(model, "snapshots/r/weights"))
    for path in ("snapshots/r/weights", "snapshots/r", "snapshots", "blobs", "."):
        os.utime(os.path.join(model, path), (time.time() - days * 86400,) * 2, follow_symlinks=False)

tool("npm", f'''[ "$1 $2 $3" = "config get cache" ] && {{ echo "{home}/.npm"; exit 0; }}
find "{home}/.npm/_cacache" -type f -delete
''')
tool("ztrash", '''case "$1" in
  --dry-run) echo "Trash  $(ls -A "$ZTRASH_DIR" | wc -l | tr -d ' ') items, $(du -sk "$ZTRASH_DIR" | awk '{printf "%.1fM", $1/1000}')" ;;
  -y) find "$ZTRASH_DIR" -mindepth 1 -delete ;;
esac
''')
print(root)

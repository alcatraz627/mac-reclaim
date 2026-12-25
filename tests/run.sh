#!/bin/bash
# Both halves of the one tool: the command's tests, then the app's self-test against the
# installed command. Each clears only folders it made.
set -euo pipefail
cd "$(dirname "$0")/.."

bash "$HOME/.claude/scripts/zreclaim/zreclaim.test.sh" | tail -n 3
./build.sh --test

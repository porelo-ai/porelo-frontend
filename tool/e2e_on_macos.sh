#!/usr/bin/env bash
# What the interface on a Mac does with a machine over ssh, each part a run of tool/e2e.sh of its own, since a desktop
# app is started once per run: connecting to it, then a terminal in a task and the live list beside it.
#
#   PORELO_E2E_HOST=user@host \
#   PORELO_E2E_REMOTE_SOCKET=/run/user/<uid>/porelo/porelod.sock \
#   PORELO_E2E_KEY=~/.ssh/the_key_for_that_host \
#   tool/e2e_on_macos.sh
#
# Without PORELO_E2E_HOST the machine is the one build/leased.properties names. The machine's host key must be in
# ~/.ssh/known_hosts already. The window shows on this Mac's desktop while a part runs. The runs' results are written to
# build/e2e-macos-<part>.json.
set -euo pipefail

[ "$(uname -s)" = Darwin ] || {
    echo "e2e: this is the Mac's leg; on Linux run tool/e2e.sh" >&2
    exit 64
}
cd "$(dirname "$0")/.."
mkdir -p build
red=''
for part in reaching_a_machine a_terminal_and_live_list; do
    # A red part does not keep the next one from saying what it finds.
    code=0
    tool/e2e.sh "--file-reporter=json:build/e2e-macos-$part.json" "integration_test/${part}_test.dart" || code=$?
    # Stopped from outside, not red: nothing more is started.
    [ "$code" -ne 130 ] || exit 130
    [ "$code" -eq 0 ] || red="$red $part"
done
[ -z "$red" ] || {
    echo "e2e: red on macOS:$red" >&2
    exit 1
}

#!/usr/bin/env bash
# Refuses a window built with another collection than the one packed beside it: it would send none to a server it sets
# up, since it finds no file of the name and SHA-256 it was built with.
#
#   window_collection.sh <the window's compiled Dart code> <sha256> <file>
set -euo pipefail

fail() {
    printf 'window-collection: %s\n' "$*" >&2
    exit 65
}

[ "$#" -eq 3 ] || fail 'usage: window_collection.sh <compiled code> <sha256> <file>'
[ -f "$1" ] || fail "no compiled window at $1"
for value in "$2" "$3"; do
    [ -n "$value" ] || fail 'the SHA-256 and the file are both named'
    # Compiled code holds each text it uses as it was written.
    LC_ALL=C grep -aqF -- "$value" "$1" || fail "the window was not built with the collection $3, SHA-256 $2"
done

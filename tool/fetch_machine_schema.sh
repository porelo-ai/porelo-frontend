#!/usr/bin/env bash
# The machine list's schema and cases that the daemon's repository publishes, by tool/pins/machines-schema, into
# build/machines-schema/ for the contract test. A file there with the pinned digest is kept; a failed fetch or a wrong
# digest fails.
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
# shellcheck source=../.github/actions/porelo-fetch/pinned.sh
. .github/actions/porelo-fetch/pinned.sh

while read -r url sha256; do
    [ -n "$url" ] || continue
    pinned_fetch "$url" "$sha256" "build/machines-schema/${url##*/}"
done <tool/pins/machines-schema

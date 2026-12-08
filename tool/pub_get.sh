#!/usr/bin/env bash
# The dependencies the four lock files name. From the pub cache alone where it holds them all: `pub get` asks pub.dev
# for security advisories even then, and ends red while it does not answer. Online otherwise, by the one rule for
# pinned downloads.
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
# shellcheck source=../.github/actions/porelo-fetch/pinned.sh
. .github/actions/porelo-fetch/pinned.sh

get() { # <what> <command>...
    local what=$1
    shift
    if "$@" --offline --enforce-lockfile >/dev/null 2>&1; then
        echo "$what: from the pub cache"
        return 0
    fi
    # On a runner the lock is the whole answer; a person who changes pubspec.yaml lets pub write it.
    if [ -n "${CI:-}" ]; then set -- "$@" --enforce-lockfile; fi
    pinned_retry --attempt 300 "$what" "$@"
}

pinned_retry --attempt 300 "the git pins" bash tool/fetch_pinned_git.sh
pinned_retry --attempt 300 "the machine list's schema" bash tool/fetch_machine_schema.sh
get "the interface's dependencies" flutter pub get
get "porelo-host's dependencies" dart pub get --directory=packages/porelo_host
get "the mock's dependencies" dart pub get --directory=packages/porelo_mock
get "the block package's dependencies" flutter pub get --directory=packages/porelo_block

#!/usr/bin/env bash
# Prints the compiler options that build one collection into a program, separated by spaces: the one place that names
# them, since the window and porelo-host both check the collection they carry against what they were built with.
#
#   collection_defines.sh <-D|--dart-define=>   the way the compiler takes one: `dart compile` or `flutter build`
#
# The collection is the one tool/host_collection.sh chose, given as PORELO_HOST_COLLECTION_VERSION, _SHA256 and _FILE.
# Without them nothing is printed, and the release porelo-host pins stands.
set -euo pipefail

fail() {
    printf 'collection-defines: %s\n' "$*" >&2
    exit 65
}

[ "$#" -eq 1 ] || fail 'usage: collection_defines.sh <-D|--dart-define=>'
case $1 in -D | --dart-define=) ;; *) fail "no compiler takes a value by $1" ;; esac
version=${PORELO_HOST_COLLECTION_VERSION:-}
sha256=${PORELO_HOST_COLLECTION_SHA256:-}
file=${PORELO_HOST_COLLECTION_FILE:-}
[ -n "$version$sha256$file" ] || exit 0
[ -n "$version" ] && [ -n "$sha256" ] && [ -n "$file" ] ||
    fail 'PORELO_HOST_COLLECTION_VERSION, _SHA256 and _FILE are given all three or none'
# The caller splits them at the spaces, so none may hold one, nor anything a shell expands.
for value in "$version" "$sha256" "$file"; do
    case $value in *[!A-Za-z0-9._~+-]*) fail "not a value of a collection: $value" ;; esac
done
printf '%s ' "$1porelo_host.collection.version=$version" "$1porelo_host.collection.sha256=$sha256"
printf '%s\n' "$1porelo_host.collection.file=$file"

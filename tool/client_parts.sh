#!/usr/bin/env bash
# Fetches one archive the Windows and the macOS app carry and prints it as one line `<version> <sha256> <file> <commit>`.
#
#   client_parts.sh <porelo-client|porelo-adapters> <windows-x64|macos-arm64> <releases|snapshots> <out-dir>
#
# The newest build of the channel is read once from the product's `latest.json`, the pointer its Build uploads last; the
# archive is taken from the folder of that version and checked against the pointer's SHA-256. A release takes only a
# released build. PORELO_PARTS_SOURCE names a local directory with `<product>-latest.json` and the archives beside it,
# for a build of files handed over; they are checked alike. PORELO_PARTS_CACHE keeps an archive between builds.
set -euo pipefail

fail() {
    printf 'client-parts: %s\n' "$*" >&2
    exit 65
}

[ "$#" -eq 4 ] || fail 'usage: client_parts.sh <product> <system> <releases|snapshots> <out-dir>'
product=$1 system=$2 channel=$3 out=$4
case $product in porelo-client | porelo-adapters) ;; *) fail "unknown product: $product" ;; esac
case $system in
windows-x64) ending=zip ;;
macos-arm64) ending=tar.gz ;;
*) fail "unknown system: $system" ;;
esac
case $channel in releases | snapshots) ;; *) fail "unknown channel: $channel" ;; esac
[ -n "$out" ] || fail 'the output directory must not be empty'
command -v jq >/dev/null || fail 'jq is needed to read latest.json'

here=$(cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../.github/actions/porelo-fetch/pinned.sh
. "$here/.github/actions/porelo-fetch/pinned.sh"
place=https://fuinorg.jfrog.io/artifactory/porelo-files/$product

mkdir -p -- "$out"
stage=$(mktemp -d "$out/.parts.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
pointer=$stage/latest.json

# One read of the pointer, its answer's status beside it: 0 unless a 5xx or no answer makes another try worth it.
read_pointer() {
    local code
    code=$(curl -sS -L --proto '=https' --proto-redir '=https' --connect-timeout 30 --max-time 120 \
        -o "$pointer" -w '%{http_code}' "$place/$channel/$system/latest.json") || return 1
    printf '%s' "$code" >"$pointer.code"
    case $code in 5?? | 000) return 1 ;; esac
}

# The whole string the pointer holds under <key>, into $got; trailing newlines are kept, so the checks below see them.
field() {
    got=$(jq -ej --arg key "$1" 'if type == "object" then .[$key] | strings else empty end' "$pointer" && printf .) ||
        fail "$product's latest.json holds no string $1"
    got=${got%.}
}

if [ -n "${PORELO_PARTS_SOURCE:-}" ]; then
    [ -d "$PORELO_PARTS_SOURCE" ] || fail 'PORELO_PARTS_SOURCE must name a local directory'
    cp -- "$PORELO_PARTS_SOURCE/$product-latest.json" "$pointer"
else
    pinned_retry --attempt 120 "$product's latest.json" read_pointer
    code=$(cat -- "$pointer.code")
    [ "$code" = 200 ] || fail "$place/$channel/$system/latest.json answered HTTP $code"
fi

field version && version=$got
field file && file=$got
field sha256 && sha256=$got
field commit && commit=$got
if [ "$channel" = releases ]; then
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "a release carries a released $product, not $version"
else
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+[~-]snapshot\.[0-9]+$ ]] || fail "latest.json names no snapshot: $version"
fi
name=$product-$version-$system.$ending
# The pointer of porelo-client names the archive by its place in the repository, the adapters' by its name alone.
case $product in porelo-client) named=$product/$version/$name ;; *) named=$name ;; esac
[ "$file" = "$named" ] || fail "latest.json names $file, not $named"
file=$name
[[ $sha256 =~ ^[0-9a-f]{64}$ ]] || fail 'latest.json names no SHA-256 of 64 lower-case hexadecimal digits'
[[ $commit =~ ^[0-9a-f]{40}$ ]] || fail 'latest.json names no commit of 40 lower-case hexadecimal digits'

if [ -n "${PORELO_PARTS_SOURCE:-}" ]; then
    cp -- "$PORELO_PARTS_SOURCE/$file" "$stage/$file"
    actual=$(pinned_sha256 "$stage/$file")
    [ "$actual" = "$sha256" ] || fail "$file: expected SHA-256 $sha256; got $actual"
else
    # What it says goes to standard error, so the line below stays the only one printed.
    kept=${PORELO_PARTS_CACHE:-$stage/fetched}/$file
    pinned_fetch "$place/$version/$file" "$sha256" "$kept" || fail "$file could not be fetched"
    cp -- "$kept" "$stage/$file"
fi
chmod 0644 -- "$stage/$file"
mv -f -- "$stage/$file" "$out/$file"
printf 'client-parts: carrying %s %s, SHA-256 %s, from %s\n' "$product" "$version" "$sha256" "$commit" >&2
printf '%s %s %s %s\n' "$version" "$sha256" "$file" "$commit"

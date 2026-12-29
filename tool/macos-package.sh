#!/usr/bin/env bash
# Packs the built macOS app as `porelo-frontend-<version>-macos-arm64.dmg` with `SHA256SUMS` beside it.
#
#   macos-package.sh <app> <parts-dir> <out-dir>
#
# PORELO_WINDOW_VERSION is the version the app was built as; the packages carry the same. The app comes as
# `flutter build macos` made it, and one whose signature does not verify is refused before anything is added.
#
# What it carries, each of the three named by the variables <NAME>_VERSION, _SHA256 and _FILE and lying in <parts-dir>:
# PORELO_HOST_COLLECTION, which is compiled into porelo-host as well, PORELO_CLIENT and PORELO_ADAPTERS, the archives
# tool/client_parts.sh fetched. No forge is named here. PORELO_RELEASED=1 takes released ones alone.
#
# Programs go to Contents/Helpers, where macOS wants code, the adapters' folder beside the command that looks for it
# there. Every file in Helpers has to be code, or the app cannot be signed, so the collection and the archives' licenses
# lie in Contents/Resources. Everything is signed ad hoc, the programs first and the app after them.
#
# Written for macOS' own bash 3.2.
set -euo pipefail

fail() {
    printf 'macos-package: %s\n' "$*" >&2
    exit 65
}

[ "$#" -eq 3 ] || fail 'usage: macos-package.sh <app> <parts-dir> <out-dir>'
app=${1%/} parts=$2 out=$3
[ "$(uname -s)" = Darwin ] || fail 'the app is packed on macOS alone'
[ -d "$app/Contents" ] || fail "no app at $app"
version=${PORELO_WINDOW_VERSION:?the version the app was built as}
here=$(cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../.github/actions/porelo-fetch/pinned.sh
. "$here/.github/actions/porelo-fetch/pinned.sh"

verified() { codesign --verify --deep --strict --verbose=2 "$1"; }
verified "$app" || fail "the signature of $app does not verify"

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# checked <name> <version> <sha256> <file>: the part, once its bytes are the ones named, into $part.
checked() {
    [ -n "$2" ] && [ -n "$3" ] && [ -n "$4" ] || fail "$1 is named by its version, SHA-256 and file, all three"
    if [ "${PORELO_RELEASED:-0}" = 1 ] && ! [[ $2 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        fail "a release carries only what is released, not $1 $2"
    fi
    part=$parts/$4
    [ -f "$part" ] || fail "missing archive of $1: $part"
    local got
    got=$(pinned_sha256 "$part")
    [ "$got" = "$3" ] || fail "$1 SHA-256: expected $3; got $got"
    printf 'The app carries %s %s, SHA-256 %s\n' "$1" "$2" "$3"
}

# Every part is checked before the first one is taken, and each is unpacked in a folder of its own, so that none can
# replace what another one brought.
collection=(
    "${PORELO_HOST_COLLECTION_VERSION:-}" "${PORELO_HOST_COLLECTION_SHA256:-}" "${PORELO_HOST_COLLECTION_FILE:-}"
)
checked 'porelo-host collection' "${collection[@]}"
host=$part
checked porelo-client "${PORELO_CLIENT_VERSION:-}" "${PORELO_CLIENT_SHA256:-}" "${PORELO_CLIENT_FILE:-}"
mkdir "$work/porelo-client" "$work/porelo-adapters"
tar -xzf "$part" -C "$work/porelo-client"
checked porelo-adapters "${PORELO_ADAPTERS_VERSION:-}" "${PORELO_ADAPTERS_SHA256:-}" "${PORELO_ADAPTERS_FILE:-}"
tar -xzf "$part" -C "$work/porelo-adapters"
[ -f "$work/porelo-client/porelo-client" ] || fail 'the archive of porelo-client holds no porelo-client'
for adapter in "$work"/porelo-adapters/adapters/*/adapter; do
    [ -f "$adapter" ] || fail 'the app carries no forge adapter, so no organization could be read'
done
# The adapters' archive names its product below `licenses`, the one of porelo-client is the whole folder.
client_licenses=$work/porelo-client/licenses
adapter_licenses=$work/porelo-adapters/licenses/porelo-adapters
licensed() { [ -d "$2" ] && [ -n "$(find "$2" -type f)" ] || fail "$1 comes without its licenses"; }
licensed porelo-client "$client_licenses"
licensed porelo-adapters "$adapter_licenses"

helpers=$app/Contents/Helpers
resources=$app/Contents/Resources
mkdir -p "$helpers" "$resources/porelo-host" "$resources/licenses"
cp "$host" "$resources/porelo-host/"
mv "$work/porelo-client/porelo-client" "$helpers/porelo-client"
mv "$work/porelo-adapters/adapters" "$helpers/adapters"
mv "$client_licenses" "$resources/licenses/porelo-client"
mv "$adapter_licenses" "$resources/licenses/porelo-adapters"
host_defines=$(bash "$here/tool/collection_defines.sh" -D)
# shellcheck disable=SC2086 # Split at the spaces: none of the values holds one.
dart compile exe "$here/packages/porelo_host/bin/porelo_host.dart" "-Dporelo_host.version=$version" $host_defines \
    -o "$helpers/porelo-host"

# Each program, whatever its name; the app last, since its signature covers them.
find "$helpers" -type f -exec codesign --force --sign - {} +
codesign --force --sign - --entitlements "$here/macos/Runner/Release.entitlements" "$app"

# Asked from inside the app, as it is signed: each answers, and names the version it was taken by.
said=$("$helpers/porelo-host" --version)
[ "$said" = "$version" ] || fail "porelo-host says '$said', not $version"
said=$("$helpers/porelo-host" --collection-info)
[ "$said" = "${collection[*]}" ] || fail "porelo-host names the collection '$said', not '${collection[*]}'"
bash "$here/tool/window_collection.sh" "$app/Contents/Frameworks/App.framework/App" "${collection[1]}" "${collection[2]}"
"$helpers/porelo-host" check --available || fail 'porelo-host does not find the collection it carries'
said=$("$helpers/porelo-client" --version) || fail 'porelo-client does not run'
# An archive's version writes `-snapshot.` where the program says `~snapshot.`.
says=$PORELO_CLIENT_VERSION
case $says in *-snapshot.*) says="${says%-snapshot.*}~snapshot.${says##*-snapshot.}" ;; esac
# The version as a whole word: a snapshot's name holds that of the release it leads to.
case " $(printf '%s' "$said" | tr '\n\t' '  ') " in
*" $says "*) ;;
*) fail "porelo-client says '$said', not $says" ;;
esac
for adapter in "$helpers"/adapters/*/; do
    name=$(basename "$adapter")
    said=$("${adapter}adapter" describe) && [ -n "$said" ] || fail "the adapter $name does not describe itself"
    printf 'The app carries the adapter %s\n' "$name"
done
verified "$app" || fail 'the signature of the finished app does not verify'

image=porelo-frontend-$version-macos-arm64.dmg
mkdir -p "$out" "$work/image"
ditto "$app" "$work/image/Porelo Control Tower.app"
ln -s /Applications "$work/image/Applications"
# hdiutil answers `Resource busy` at times where another program looks at the new volume.
tries=1
until hdiutil create -quiet -volname 'Porelo Control Tower' -srcfolder "$work/image" -fs APFS -format UDZO -ov \
    "$work/$image"; do
    [ "$tries" -lt 5 ] || fail 'hdiutil made no disk image'
    tries=$((tries + 1))
    sleep 10
done

# Verified as a person gets it: from the image, not from the folder it was made of.
mkdir "$work/volume"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$work/volume" "$work/$image"
ok=yes
verified "$work/volume/Porelo Control Tower.app" || ok=no
[ "$(readlink "$work/volume/Applications")" = /Applications ] || ok=no
hdiutil detach -quiet "$work/volume" || hdiutil detach -quiet -force "$work/volume"
[ "$ok" = yes ] || fail 'the app in the disk image is not the one that was signed'

mv -f "$work/$image" "$out/$image"
sum=$(pinned_sha256 "$out/$image")
[ "${#sum}" -eq 64 ] || fail 'the disk image has no SHA-256'
printf '%s  %s\n' "$sum" "$image" | tee "$out/SHA256SUMS"

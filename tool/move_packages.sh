#!/usr/bin/env bash
# Moves the pinned package lists in tool/packages/ to the versions each distribution's archive serves now: every list
# is resolved in a container of its distribution, with an empty package status, so it names each package apt installs
# for the tools, whatever a machine has already. Run by hand when a Build names a version the archive no longer serves.
# usage: tool/move_packages.sh [<list>...]   (a list is build-ubuntu-22.04, build-ubuntu-24.04, integration-ubuntu-26.04
#        or workflows-ubuntu-26.04; none names all four; needs podman)
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(dirname "$here")
fetch=$root/.github/actions/porelo-fetch

# The tools each job installs on its runner, which its list is resolved from.
tools_for() { # <list>
    case $1 in
    build-*) echo "clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libsecret-1-dev gnome-keyring" \
        "libstdc++-12-dev dpkg-dev binutils rpm" ;;
    integration-*) echo "clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libsecret-1-dev" \
        "libstdc++-12-dev xvfb" ;;
    workflows-*) echo "python3-yaml" ;;
    *) echo "::error::'$1' is no list this moves" >&2 && return 1 ;;
    esac
}

# Runs in the container, as root: the list on standard output, everything else on standard error.
resolve() { # <distribution> <package>...
    local distribution=$1 simulated pins='' line
    local pattern='^Inst ([^ :]+)(:[a-z0-9]+)? (\[[^]]*\] )?\(([^ ]+) '
    shift
    # shellcheck source=../.github/actions/porelo-fetch/pinned.sh
    . /porelo-fetch/pinned.sh
    bash /porelo-fetch/porelo-packages.sh mirrors "$distribution" >&2
    # Without this option apt-get answers 0 for an index it could not fetch.
    pinned_retry "apt's lists" apt-get update -qq -o APT::Update::Error-Mode=any >&2
    simulated=$(apt-get -s -qq --no-install-recommends -o Dir::State::status=/dev/null install "$@")
    while IFS= read -r line; do
        case $line in
        'Inst '*)
            if ! [[ $line =~ $pattern ]]; then
                echo "::error::apt simulates an install this cannot read: '$line'" >&2
                return 1
            fi
            pins+="${BASH_REMATCH[1]}=${BASH_REMATCH[4]}"$'\n'
            ;;
        esac
    done <<<"$simulated"
    [ -n "$pins" ] || {
        echo "::error::apt installs nothing for $*" >&2
        return 1
    }
    printf '%s' "$pins" | LC_ALL=C sort -u
}

if [ "${1:-}" = --inside ]; then
    shift
    resolve "$@"
    exit
fi

mkdir -p "$here/packages"
lists=("$@")
[ ${#lists[@]} -gt 0 ] || lists=(build-ubuntu-22.04 build-ubuntu-24.04 integration-ubuntu-26.04 workflows-ubuntu-26.04)
command -v podman >/dev/null || {
    echo "::error::podman is not installed" >&2
    exit 1
}
for list in "${lists[@]}"; do
    distribution=${list#*-}
    read -ra tools <<<"$(tools_for "$list")"
    part=$(mktemp "$here/packages/.$list.XXXXXX")
    trap 'rm -f "$part"' EXIT
    podman run --rm -v "$fetch:/porelo-fetch:ro" -v "$here/move_packages.sh:/move_packages.sh:ro" \
        "docker.io/library/${distribution%-*}:${distribution#*-}" \
        bash /move_packages.sh --inside "$distribution" "${tools[@]}" >"$part"
    chmod 644 "$part"
    mv -f "$part" "$here/packages/$list"
    echo "$list moved: $(wc -l <"$here/packages/$list") packages" >&2
done

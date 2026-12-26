#!/usr/bin/env bash
# The install proof's steps in a clean container of a supported system, run by the Build's installs job on a runner.
# The image is the one porelo-image.sh loaded under its own name, run with no pull possible. The runtime is the one
# porelo-image.sh loaded it into: podman where the runner has it, else docker.
# usage: install_proof.sh needs <image>
#        install_proof.sh download <image> <distribution>
#        install_proof.sh install <image> <distribution>
# needs prints a hash of what the built package asks of the system, read in the image with no network, and the channel
# of Porelo's repository it is taken from. download fills
# the install cache with the lists and packages the package needs, from the distribution's mirror list, tried again
# by pinned.sh's rule. `porelo-client`, which the package requires, comes from Porelo's own package repository, whose
# signed index is checked against the key pinned in tool/pins/porelo-packages-key. install installs the package there with no network, from that cache alone.
# <distribution> is ubuntu-26.04, debian-13 or fedora-<release>. Reads ./packages and writes ~/.cache/porelo-pinned/install.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
fetch=$(dirname "$here")/.github/actions/porelo-fetch
# shellcheck source=../.github/actions/porelo-fetch/pinned.sh
. "$fetch/pinned.sh"

verb=${1:-}
image=${2:-}
distribution=${3:-}
[[ $image =~ ^[A-Za-z0-9][A-Za-z0-9._:/-]*$ ]] || {
    echo "::error::install_proof.sh: '$image' is no image name" >&2
    exit 1
}
if command -v podman >/dev/null 2>&1; then
    runtime=podman
else
    runtime=docker
fi
cache=$HOME/.cache/porelo-pinned/install
packages=$PWD/packages
# pull=never: the image is the one loaded and checked, never one a registry would serve under that name.
run=("$runtime" run --rm --pull=never)
# The image's own apt rule that deletes downloaded packages is covered by an empty file, and dnf is told to keep them.
noclean=$(mktemp)
trap 'rm -f "$noclean"' EXIT
mounts=(-v "$cache/lists:/var/lib/apt/lists" -v "$cache/archives:/var/cache/apt/archives"
    -v "$cache/dnf:/var/cache/libdnf5" -v "$noclean:/etc/apt/apt.conf.d/docker-clean:ro"
    -v "$fetch:/porelo-fetch:ro")
# A snapshot of the package takes a snapshot of the command, a release a release.
channel=releases
[ -z "$(find "$packages" -name '*snapshot*' -print -quit 2>/dev/null)" ] || channel=snapshots
prepare() {
    local url digest
    mkdir -p "$cache/lists/partial" "$cache/archives/partial" "$cache/dnf"
    read -r url digest <"$here/pins/porelo-packages-key"
    pinned_fetch "$url" "$digest" "$cache/porelo-packages.asc"
    chmod 0644 "$cache/porelo-packages.asc"
    mounts+=(-v "$cache/porelo-packages.asc:/porelo-packages.asc:ro")
}

# What the package pulls in is read from its own control data or its requirements.
needs() {
    local read_needs='
        set -e
        if command -v dpkg-deb >/dev/null; then
            dpkg-deb -f /packages/*.deb Pre-Depends Depends Recommends
        else
            rpm -qp --requires /packages/*.rpm
            rpm -qp --recommends /packages/*.rpm
        fi'
    "${run[@]}" --network none -v "$packages:/packages:ro" "$image" sh -c "$read_needs" | sha256sum | cut -c1-16 | sed "s/\$/-$channel/"
}

# Porelo's own package repository beside the distribution's, taken only with its index signed by the pinned key.
# shellcheck disable=SC2016 # the container's shell expands these
porelo_source='
    porelo_source() {
        place=https://fuinorg.jfrog.io/artifactory
        if command -v apt-get >/dev/null; then
            echo "deb [arch=amd64 signed-by=/porelo-packages.asc] $place/porelo-dist-deb $1 main" >/etc/apt/sources.list.d/porelo.list
        else
            printf "%s\n" "[porelo]" "name=Porelo" "baseurl=$place/porelo-dist-rpm/$1" enabled=1 gpgcheck=0 \
                repo_gpgcheck=1 "gpgkey=file:///porelo-packages.asc" >/etc/yum.repos.d/porelo.repo
        fi
    }'

# The distribution's sources are replaced by the shared mirror list inside the container, which orders the mirrors by
# which answer; the list is written again in the install, where none answers and the order stays as listed, so apt
# finds its lists under the same names.
# shellcheck disable=SC2016 # the container's shell expands these
download_inside="$porelo_source"'
    set -e
    bash /porelo-fetch/porelo-packages.sh mirrors "$1"
    if command -v apt-get >/dev/null; then
        # Without this option apt-get answers 0 for an index it could not fetch.
        apt-get -o Acquire::Retries=3 -o APT::Update::Error-Mode=any update
        # The clean image trusts no https address yet, and Porelo'"'"'s repository is one.
        apt-get -o Acquire::Retries=3 install -y ca-certificates
        porelo_source "$2"
        apt-get -o Acquire::Retries=3 -o APT::Update::Error-Mode=any update
        apt-get -o Acquire::Retries=3 install -y --download-only /packages/*.deb
    else
        porelo_source "$2"
        dnf install -y --downloadonly --setopt=keepcache=True /packages/*.rpm
    fi'

# shellcheck disable=SC2016 # the container's shell expands these
install_inside="$porelo_source"'
    set -e
    bash /porelo-fetch/porelo-packages.sh mirrors "$1" 2>/dev/null
    porelo_source "$2"
    if command -v apt-get >/dev/null; then
        apt-get install -y /packages/*.deb
        test -x /usr/bin/porelo-frontend
        test -f /usr/lib/porelo-frontend/lib/libapp.so
        test -f /usr/lib/porelo-frontend/data/icudtl.dat
        test "$(/usr/lib/porelo-frontend/porelo-host --version)" = "$(dpkg-query -W -f "\${Version}" porelo-frontend)"
    else
        dnf install -y --cacheonly --setopt=keepcache=True /packages/*.rpm
        test -x /usr/bin/porelo-frontend
        test -f /usr/lib/porelo-frontend/lib/libapp.so
        test -f /usr/lib/porelo-frontend/data/icudtl.dat
        test "$(/usr/lib/porelo-frontend/porelo-host --version)" = "$(rpm -q --qf "%{VERSION}" porelo-frontend)"
    fi
    test -f /usr/share/applications/porelo-frontend.desktop
    # Required, and no more than it: the window needs no daemon here.
    porelo-client --version'

own_cache() {
    # The containers wrote as root, and apt as its own user: the cache is saved as the runner's user. Rootless podman
    # maps its root to that user, so inside its user namespace the files go to root.
    if [ "$runtime" = docker ]; then
        sudo chown -R "$(id -u):$(id -g)" "$cache"
    else
        podman unshare chown -R 0:0 "$cache"
    fi
}

# An attempt that is ended as a stall ends the client alone: its container is removed by its name before the next one.
container=porelo-install-proof-$$
download() {
    "$runtime" rm -f "$container" >/dev/null 2>&1 || true
    "${run[@]}" --name "$container" -v "$packages:/packages:ro" "${mounts[@]}" "$image" sh -c "$download_inside" sh \
        "$distribution" "$channel"
}

case $verb in
needs) needs ;;
download)
    rm -rf "$cache"
    prepare
    pinned_retry "what the package needs from $image's mirror" download
    "$runtime" rm -f "$container" >/dev/null 2>&1 || true
    own_cache
    ;;
install)
    prepare
    status=0
    "${run[@]}" --network none -v "$packages:/packages" "${mounts[@]}" "$image" sh -c "$install_inside" sh \
        "$distribution" "$channel" || status=$?
    own_cache
    exit "$status"
    ;;
*)
    echo "::error::usage: install_proof.sh needs|download|install ..." >&2
    exit 1
    ;;
esac

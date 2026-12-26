#!/usr/bin/env bash
# The image for Intel that the window's own definition of a Lima VM names, for the job that keeps it in GitHub's cache.
# Works in macOS' bash 3.2.
# usage: tool/lima_image.sh named <definition>   prints url=, sha256= and folder=, the folder Lima keeps it in
#        tool/lima_image.sh check <definition>   takes away a kept copy that is not the image, since Lima compares only
#                                                the digest it wrote beside it, and asks whether its address still serves it
set -euo pipefail

[ $# -eq 2 ] && [ -f "$2" ] || {
    echo "usage: tool/lima_image.sh named|check <the file with the window's definition>; got: $*" >&2
    exit 2
}
# shellcheck source=../.github/actions/porelo-fetch/pinned.sh
. "$(dirname -- "$0")/../.github/actions/porelo-fetch/pinned.sh"

# The digest is the first one after the address.
said=$(perl -0777 -ne "print \"\$1 \$2\\n\" while m{(https://[^\\s'\"]+-amd64\\.img).*?sha256:([0-9a-f]{64})}sg" "$2")
if [ -z "$said" ] || [ "$(wc -l <<<"$said")" -ne 1 ]; then
    echo "::error::$2 does not name exactly one image for Intel with its digest" >&2
    exit 1
fi
url=${said% *}
sha256=${said#* }
# Lima names the folder by the address' own SHA-256; os.UserCacheDir of a Mac is Library/Caches.
folder="$HOME/Library/Caches/lima/download/by-url-sha256/$(pinned_sha256 <(printf %s "$url"))"

case $1 in
named)
    printf 'url=%s\nsha256=%s\nfolder=%s\n' "$url" "$sha256" "$folder"
    ;;
check)
    if [ -e "$folder" ] && { [ ! -f "$folder/data" ] || [ "$(pinned_sha256 "$folder/data")" != "$sha256" ]; }; then
        echo "::warning::the kept copy of $url is not the image; it is fetched anew"
        rm -rf "$folder"
    fi
    # A kept image would hide that its address is gone, which every person who sets a VM up would meet.
    code=$(curl -sS -L -I --proto '=https' --connect-timeout 30 --max-time 60 -o /dev/null -w '%{http_code}' "$url") ||
        code=000
    case $code in
    200) echo "$url is served" ;;
    404 | 410)
        echo "::error::$url is gone (HTTP $code), so no VM can be made from the window's definition"
        exit 1
        ;;
    *) echo "::notice::$url could not be asked (HTTP $code), so whether it is still served is not known" ;;
    esac
    ;;
*)
    echo "usage: tool/lima_image.sh named|check <the file with the window's definition>; got: $*" >&2
    exit 2
    ;;
esac

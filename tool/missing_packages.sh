#!/usr/bin/env bash
# The lines of a pinned package list whose package this machine lacks, on one line, so a pin never downgrades what a
# runner's image ships. The Build hands those to the porelo-packages action.
# usage: tool/missing_packages.sh <list>
set -euo pipefail

list=${1:?usage: missing_packages.sh <list>}
[ -f "$list" ] || {
    echo "::error::$list is no pinned package list; this runner has none for its distribution" >&2
    exit 1
}
missing=
while IFS= read -r pin; do
    [ -n "$pin" ] || continue
    have=$(dpkg-query -W -f='${db:Status-Status}' "${pin%%=*}" 2>/dev/null) || have=
    [ "$have" = installed ] || missing+="$pin "
done <"$list"
echo "${missing% }"

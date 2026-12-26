#!/usr/bin/env bash
# Keeps what tells why the test against a Lima VM failed, as it stands: it starts nothing and stops nothing, so it goes
# before tool/lima_verdict.sh, which may start both. Each file is named, since the folders beside them hold Lima's private
# key. At most 45 seconds. Works in macOS' bash 3.2.
# usage: tool/lima_evidence.sh <the VM's name> <folder>
set -uo pipefail

[ $# -eq 2 ] && [[ $1 =~ ^[a-z][a-z0-9-]*$ ]] || {
    echo "usage: tool/lima_evidence.sh <the VM's name> <folder>; got: $*" >&2
    exit 2
}
# shellcheck source=lima_within.sh
. "$(dirname -- "$0")/lima_within.sh"
vm=$1 into=$2 folder=$HOME/.lima/$1
mkdir -p "$into" || exit 1

for each in "$folder"/ha.stderr.log "$folder"/ha.stdout.log "$folder"/serial*.log \
    "$HOME/Library/Application Support/porelo/lima/$vm.yaml"; do
    if [ -f "$each" ]; then cp "$each" "$into/"; fi
done
within 10 limactl list >"$into/vms.txt" 2>&1 || echo "limactl list ended with $?" >>"$into/vms.txt"
if [ -f "$folder/ssh.config" ]; then
    inside 35 "$folder" "$vm" 'systemctl --user status porelod --no-pager -n 0; journalctl --user -u porelod --no-pager -n 500' \
        >"$into/porelod.log" 2>&1 || echo "the way into the VM ended with $?" >>"$into/porelod.log"
fi
exit 0

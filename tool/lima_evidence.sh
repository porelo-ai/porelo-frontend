#!/usr/bin/env bash
# Keeps what tells why the test against a Lima VM failed, as it stands: it stops nothing and starts nothing that stays, so
# it goes before tool/lima_verdict.sh, which may start both. Each file is named, since the folders beside them hold Lima's
# private key. At most 45 seconds. Works in macOS' bash 3.2.
# From the VM: porelod.log, the daemon's own; starts.txt, how long each of Porelo's programs took to start; journal.log,
# all that the account's journal holds since the VM was made.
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

# Its shell runs it in the VM; a line "== <file>" says where what follows goes.
# shellcheck disable=SC2016
asks='
systemctl --user status porelod --no-pager -n 0; journalctl --user -u porelod --no-pager -n 500
echo "== starts.txt"
echo "Each program of this machine, started now to say its version, in seconds:"
for each in porelo porelod; do
    began=$(date +%s.%N); timeout 5 "$each" --version </dev/null 2>&1 | head -n 1
    echo "$each: $(echo "$(date +%s.%N) $began" | awk "{ printf \"%.2f\", \$1 - \$2 }")"
done
echo; echo "The daemon, from its start by systemd to its first line:"
journalctl --user -u porelod --no-pager -o short-precise | grep -E "Start(ing|ed) |porelod listening|Main process exited|Failed"
echo; echo "The steps in which a task starts its programs, with their milliseconds:"
journalctl --user -t porelo-steps --no-pager -o short-precise | grep -E " (start|image|check)-[a-z-]+ (start|end)"
echo; echo "What the services of the account took to start:"
systemd-analyze --user blame --no-pager
echo "== journal.log"
journalctl --user --no-pager -o short-precise
'

# Splits what the VM said into its files.
splits() { # <folder>
    perl -ne '
        BEGIN { $into = shift @ARGV; sub to { open(OUT, ">>", "$into/$_[0]") or die "$_[0]: $!" } to("porelod.log") }
        if (/^== ([a-z]+\.(?:txt|log))$/) { to($1); next }
        print OUT;
    ' "$1"
}

for each in "$folder"/ha.stderr.log "$folder"/ha.stdout.log "$folder"/serial*.log \
    "$HOME/Library/Application Support/porelo/lima/$vm.yaml"; do
    if [ -f "$each" ]; then masks <"$each" >"$into/${each##*/}"; fi
done
within 10 limactl list >"$into/vms.txt" 2>&1 || echo "limactl list ended with $?" >>"$into/vms.txt"
if [ -f "$folder/ssh.config" ]; then
    inside 35 "$folder" "$vm" "$asks" 2>&1 | masks | splits "$into"
    ended=${PIPESTATUS[*]}
    [ "$ended" = '0 0 0' ] || echo "the way into the VM and the keeping of what it said ended with $ended" >>"$into/porelod.log"
fi
exit 0

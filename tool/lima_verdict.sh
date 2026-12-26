#!/usr/bin/env bash
# Whose fault it is that the window's test against a Lima VM failed, asked without the window: Lima and the runner first,
# then Porelo in the VM; what both of them pass is the window's. Prints one line, "<title>: <why>", with the title
# "Lima or the runner", "Porelo in the VM" or "The window". Works in macOS' bash 3.2.
# It starts a VM or a daemon that is down, and says whose fault it is that it was, so what tells why is kept before it
# runs (tool/lima_evidence.sh). It deletes only the VM it made. LIMA_TEST_MARKS names the folder in which the test marks
# how far it came: `vm-stopped` and `daemon-stopped` while it has stopped one itself, `setup-asked` once `porelo setup`
# asked for the passphrase in the VM, before which it has started the daemon.
# LIMA_VERDICT_MOST is the most seconds it takes, 240 where it is not given; with the VM running it takes 210 at most.
# usage: tool/lima_verdict.sh <the VM's name>
set -uo pipefail

[ $# -eq 1 ] && [[ $1 =~ ^[a-z][a-z0-9-]*$ ]] && [[ ${LIMA_VERDICT_MOST:-240} =~ ^[1-9][0-9]*$ ]] || {
    echo "usage: [LIMA_VERDICT_MOST=<seconds>] tool/lima_verdict.sh <the VM's name>; got: $*" >&2
    exit 2
}
# shellcheck source=lima_within.sh
. "$(dirname -- "$0")/lima_within.sh"
vm=$1
probe=porelo-verdict
until=$((SECONDS + ${LIMA_VERDICT_MOST:-240}))

says() { # <title> <why>
    echo "$1: $2"
    exit 0
}

marked() { # <mark>
    [ -n "${LIMA_TEST_MARKS:-}" ] && [ -e "$LIMA_TEST_MARKS/$1" ]
}

# A fault of the window's definition, not of Lima, only if a VM of Lima's own starts where the window's did not. That VM
# does without what Lima adds to one: a container engine, folders and ports.
of_the_definition_or_of_lima() { # <what became of the window's VM>
    local left=$((until - SECONDS - 30)) status=0
    [ "$left" -ge 120 ] ||
        says 'Lima or the runner' "$1, and no time was left to see whether a VM from Lima's own template starts"
    within "$left" limactl start --tty=false --name="$probe" --vm-type=vz --cpus=2 --memory=4 --mount-none --plain \
        --containerd=none template:ubuntu-lts >&2 || status=$?
    within 30 limactl delete --force "$probe" >&2 || true
    [ "$status" -ne 0 ] || says 'The window' "$1, while a VM from Lima's own template starts"
    says 'Lima or the runner' "$1, and a VM from Lima's own template does not start either"
}

within 10 limactl --version >&2 || says 'Lima or the runner' 'limactl does not run here'
listed=$(within 20 limactl list --format '{{.Name}} {{.Status}} {{.Dir}}') ||
    says 'Lima or the runner' 'limactl cannot list its VMs'
status='' folder=''
while read -r name its_status its_folder; do
    [ "$name" = "$vm" ] || continue
    status=$its_status folder=$its_folder
done <<<"$listed"

[ -n "$status" ] || of_the_definition_or_of_lima "there is no VM $vm"
if [ "$status" != Running ]; then
    # Written by Lima once a VM is started for the first time.
    ran=no
    [ ! -s "$folder/ha.stderr.log" ] || ran=yes
    left=$((until - SECONDS - 180))
    [ "$left" -ge 60 ] || left=60
    within "$left" limactl start --tty=false "$vm" >&2 || of_the_definition_or_of_lima "the VM $vm does not start"
    if ! marked vm-stopped; then
        [ "$ran" = yes ] || says 'The window' "$vm was made and never started, and it starts by hand"
        says 'Lima or the runner' "$vm did not run although nothing had stopped it, and it starts by hand"
    fi
fi

# How apt words a source it cannot resolve or reach, never one that answers and lacks the package.
unreached='Temporary failure resolving|Could not resolve|Could not connect|Cannot initiate the connection|Unable to connect|Connection (timed out|failed|refused)|Network is unreachable'

in_vm() { inside "$1" "$folder" "$vm" "$2" >&2; }
in_vm 30 true || says 'Lima or the runner' "Lima's own ssh does not get into $vm"

if ! in_vm 20 'command -v porelo'; then
    in_vm 20 'test -e /etc/apt/sources.list.d/porelo.list' ||
        says 'The window' "$vm is reached, but the setup never came to Porelo's packages there"
    # shellcheck disable=SC2016
    in_vm 20 'test -z "$(dpkg --audit)"' ||
        says 'Porelo in the VM' "$vm is reached, but a package broke off while it was installed there"
    # Fetched once more, installing nothing: a network that was gone is not Porelo's, even where it is back by now.
    fetched=$(inside 90 "$folder" "$vm" 'sudo apt-get update 2>&1 && sudo apt-get install --download-only -y porelo 2>&1')
    status=$?
    tail -n 15 <<<"$fetched" >&2
    [ "$status" -ne 0 ] ||
        says 'Lima or the runner' "Porelo's packages could not be fetched in $vm by the setup, and can be now"
    if [ "$status" -eq 124 ] || grep -Eq "$unreached" <<<"$fetched"; then
        whose='though the runner does'
        within 15 curl -sS -o /dev/null --max-time 12 https://fuinorg.jfrog.io/artifactory/api/system/ping >&2 ||
            whose='nor does the runner'
        says 'Lima or the runner' "$vm does not reach what its packages come from, $whose"
    fi
    says 'Porelo in the VM' "$vm is reached, but Porelo's packages did not install there"
fi

# Any answer over HTTP is the daemon's; a socket that takes a connection and says nothing is none.
# shellcheck disable=SC2016
answers='printf "GET / HTTP/1.1\r\nHost: porelo\r\nConnection: close\r\n\r\n" |
    timeout 15 porelo daemon connect | head -c 5 | grep -q "^HTTP/"'
if ! in_vm 25 "$answers"; then
    in_vm 40 'systemctl --user start porelod && sleep 5' ||
        says 'Porelo in the VM' "$vm is reached, but Porelo's daemon does not start there"
    in_vm 25 "$answers" || says 'Porelo in the VM' "$vm is reached, but Porelo's daemon does not answer there"
    if ! marked daemon-stopped && ! marked vm-stopped; then
        marked setup-asked ||
            says 'The window' "$vm is reached and Porelo is installed there, but the setup never came to porelo setup"
        says 'Porelo in the VM' "Porelo's daemon did not answer in $vm although nothing had stopped it, and does once started by hand"
    fi
fi
says 'The window' "$vm is reached and Porelo's daemon answers there, and the test still failed"

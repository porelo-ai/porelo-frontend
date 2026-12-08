#!/usr/bin/env bash
# Walks integration_test/each_machine_plans_its_own_projects.feature through the real window on three test machines:
# "laptop", where the window runs headless with its own planner, "host", set up by porelo-host with the planner as the
# test person's service, and "third", watched and running no planner.
#
#   tool/walk_each_machine.sh run --laptop USER@ADDR --host USER@ADDR --third USER@ADDR --key FILE --known-hosts FILE
#                                 --verbs PROGRAM --report DIR --flutter DIR
#                                 --names LAPTOP,HOST,THIRD --projects LAPTOP_ONLY,HOST_ONLY,SHARED
#                                 [--jump USER@HOST --jump-known-hosts FILE [--jump-key FILE]] [--no-revert] [--until LINE]
#                                 [--red planner-stopped|no-go-on] [--planner-screen DIR] [--host-identity FILE.pub] [--hold]
#   tool/walk_each_machine.sh prewalk ... the same, with --from LINE --until LINE [--skip LINES] [--host-pending]
#
# --key reaches the test person on each machine from here, and the jump unless --jump-key names its own key; --known-hosts pins the three (and the jump). Where the
# host's person is reached with another key, --host-identity names its public half, and PORELO_WALK_AGENT the socket
# of an ssh-agent the caller started for the walk alone, holding that key: the driver reaches the host with it and
# forwards it to "laptop" for the window's runs, so the key itself never leaves this computer; the caller ends that
# agent after the walk. The session's own agent is never used. --verbs is the
# test machines' one program with the verbs revert, reboot-host, stop-laptop and start-laptop, which no step calls:
# only this driver, when a step asks for it in the exchange. --flutter is the Flutter SDK's folder on "laptop",
# under the test person's home. --names are the machines as the window shows them: the laptop's is the window's name
# for this computer, `this machine`.
#
# The run reverts the machines to their clean snapshot (not with --no-revert, for a pre-walk on machines as they
# stand), writes the window's machine list and an ssh configuration for "host" and "third" on "laptop" as the test
# person had them, copies this checkout's HEAD there, and plays the scenario in two runs of the window: lines 0 to 8,
# after which the window closes and "laptop" is stopped while "host" is probed, read-only, for its three authors (one
# per work repository) ending and no other task starting in the three minutes after, since each author's work waits at
# the gate for the person; then "laptop" is started and lines 9 to 19 are played, the window approving that work, the
# driver rebooting "host" and
# probing it where a step asks. --until ends the walk after a line (a pre-walk). --red plays a run that must fail: with the
# host's planner stopped (line 5 fails) or with no Go on (line 17 fails); such a run is green only where that line,
# and no earlier one, failed.
#
# --hold keeps a run on the line that failed instead of ending it: the driver says "held at line N", touches nothing
# and waits, its own state kept (the laptop vault's passphrase among it), until the file go-on appears in the report
# DIR; a go-on that says `ship` copies this checkout's HEAD (and the screen) to the laptop again first. The window then
# starts again from line N, the line before it that opens the host's Planning played again where N is 5 to 8, and the
# walk goes on as before; the failed line stays in steps.txt as HELD, and a walk that held once is no clean run.
#
# --planner-screen ships a planning screen not yet pushed (porelo-planner's screen/ folder) as vendor-planner/screen,
# with a pubspec_overrides.yaml naming it beside the overrides pubspec.yaml has.
#
# `prewalk` plays lines FROM to UNTIL in one run of the window and stops, on machines as they stand (no revert), with
# no stop and no reboot; --skip leaves lines out (comma-separated), and --host-pending lists "host" in the window's
# machines without reaching it, for a host not yet ready: its ssh files pin no key it has, so the window shows it
# unreached.
#
# Each run makes the test person's Porelo vault anew on "laptop", with a passphrase it generates and holds only in its
# own memory, handed over on standard input and never written anywhere; it puts the stub agent's provider key
# `provider-a` in, a test value. The host's vault is the test person's own, open in the clean snapshot with the token
# the gate's approval pushes with; after the host's reboot the run unlocks it as a person would, with the passphrase
# given in PORELO_WALK_HOST_PASSPHRASE, which it takes out of its environment at once. A pre-walk removes its vault and its run's folder again at its end, so a snapshot taken
# after holds neither; Flutter's SDK stays in the test person's cache.
#
# The report DIR holds steps.txt (one line per scenario line, OK, FAIL or SKIPPED), the pictures of lines 3, 5, 7, 15
# and 17, the probes' JSON, and each run's output; the walk exits 0 only where no line of either run failed. Nothing
# here starts, stops or changes a task (the approval is the window's, line 12): the probes read `porelo task list` and
# `porelo task status --json` on "host" alone. The driver does stop and start the laptop, reboot the host and open its
# vault again after that, and stop and start the host's planner for --red planner-stopped; whatever ends a run starts
# again a laptop or a planner it stopped.
set -euo pipefail

die() {
    echo "walk_each_machine: $*" >&2
    exit 1
}

mode=${1:-}
case "$mode" in run | prewalk) ;; *) die "usage: tool/walk_each_machine.sh run|prewalk ... (see the head of this file)" ;; esac
shift
laptop='' host='' third='' key='' known='' verbs='' report='' flutter='' names='' projects='' jump='' jump_known='' revert=1
until_line='' red='' screen='' from_line=0 skip_lines='' host_pending=0 host_identity='' jump_key='' hold=0
while [ $# -gt 0 ]; do
    case "$1" in
    --laptop) laptop=$2 ;;
    --host) host=$2 ;;
    --third) third=$2 ;;
    --key) key=$2 ;;
    --known-hosts) known=$2 ;;
    --verbs) verbs=$2 ;;
    --report) report=$2 ;;
    --flutter) flutter=$2 ;;
    --names) names=$2 ;;
    --projects) projects=$2 ;;
    --jump) jump=$2 ;;
    --jump-known-hosts) jump_known=$2 ;;
    --jump-key) jump_key=$2 ;;
    --until) until_line=$2 ;;
    --red) red=$2 ;;
    --planner-screen) screen=$2 ;;
    --host-identity) host_identity=$2 ;;
    --from) from_line=$2 ;;
    --skip) skip_lines=$2 ;;
    --host-pending)
        host_pending=1
        shift
        continue
        ;;
    --no-revert)
        revert=0
        shift
        continue
        ;;
    --hold)
        hold=1
        shift
        continue
        ;;
    *) die "unknown option $1" ;;
    esac
    shift 2
done
for each in laptop host third key known verbs report flutter names projects; do
    [ -n "${!each}" ] || die "--${each/known/known-hosts} is required"
done
if [ "$mode" = prewalk ]; then
    revert=0
    [ -n "$until_line" ] || die "prewalk needs --until"
    [ "$hold" = 0 ] || die "--hold is for run"
else
    [ "$hold" = 0 ] || [ -z "$red" ] || die "--hold does not go with --red, whose failing line ends the run"
    [ "$from_line" = 0 ] && [ -z "$skip_lines" ] || die "--from and --skip are for prewalk; run plays from line 0"
fi
# The host's vault is the test person's, made with the test token and the stub's provider before the clean snapshot;
# the run only opens it again after the host's restart, with the passphrase from PORELO_WALK_HOST_PASSPHRASE, taken
# out of the environment before any other program starts.
host_passphrase=${PORELO_WALK_HOST_PASSPHRASE:-}
unset PORELO_WALK_HOST_PASSPHRASE
# The host is reached with a key the walk's own agent holds, never the session's: the caller starts that agent with
# that key alone, names its socket in PORELO_WALK_AGENT and ends it after the walk.
agent=${PORELO_WALK_AGENT:-}
unset PORELO_WALK_AGENT
# Every path given is read from where the walk was called, since the walk works from the checkout's top.
absolute() { case "$1" in '' | /*) printf '%s' "$1" ;; *) printf '%s/%s' "$PWD" "$1" ;; esac }
key=$(absolute "$key") known=$(absolute "$known") verbs=$(absolute "$verbs") report=$(absolute "$report")
screen=$(absolute "$screen") host_identity=$(absolute "$host_identity") jump_known=$(absolute "$jump_known")
jump_key=$(absolute "$jump_key")
[ -z "$screen" ] || [ -f "$screen/pubspec.yaml" ] || die "--planner-screen $screen holds no pubspec.yaml"
if [ -n "$host_identity" ]; then
    [ -f "$host_identity" ] || die "no public key at $host_identity"
    case "$(head -c 40 "$host_identity")" in ssh-*) ;; *) die "--host-identity takes the public half of the key" ;; esac
    [ -S "$agent" ] || die "--host-identity needs the walk's own agent named in PORELO_WALK_AGENT"
    identity_key=$(cut -d' ' -f2 "$host_identity")
    [ -n "$identity_key" ] || die "$host_identity names no key"
    held_keys=$(SSH_AUTH_SOCK=$agent ssh-add -L 2>/dev/null) || true
    grep -qF "$identity_key" <<<"$held_keys" || die "the walk's agent does not hold the key of $host_identity"
fi
case "$red" in '' | planner-stopped | no-go-on) ;; *) die "--red is planner-stopped or no-go-on, not $red" ;; esac
[ -f "$key" ] || die "no key at $key"
[ -f "$known" ] || die "no known hosts at $known"
IFS=, read -r laptop_name host_name third_name <<<"$names"
IFS=, read -r laptop_project host_project shared_project <<<"$projects"
[ -n "$third_name" ] && [ -n "$shared_project" ] || die "--names and --projects take three, comma-separated"
[ ! -e "$report" ] || die "the report $report is there already: a run never writes over another's"
mkdir -p "$report/pictures"
cd "$(dirname "$0")/.."
run="walk-each-$(date -u +%Y%m%dT%H%M%SZ)"

ssh_to() {
    local identity=$key socket=''
    # The host, where its key is the agent's: the agent signs, the public half names which key.
    if [ -n "$host_identity" ] && [ "$1" = "$host" ]; then
        identity=$host_identity socket=$agent
    fi
    local options=(-o BatchMode=yes -o IdentitiesOnly=yes -i "$identity" -o "UserKnownHostsFile=$known"
        -o StrictHostKeyChecking=yes -o ConnectTimeout=15 -o ServerAliveInterval=15)
    [ -z "$jump" ] || options+=(-o "ProxyCommand=env -u SSH_AUTH_SOCK ssh -o BatchMode=yes -o IdentitiesOnly=yes -i ${jump_key:-$key} -o UserKnownHostsFile=${jump_known:-$known} -o StrictHostKeyChecking=yes -W %h:%p $jump")
    if [ -n "$socket" ]; then
        env -u DISPLAY -u WAYLAND_DISPLAY SSH_AUTH_SOCK="$socket" SSH_ASKPASS_REQUIRE=never ssh "${options[@]}" "$@"
    else
        env -u DISPLAY -u WAYLAND_DISPLAY -u SSH_AUTH_SOCK SSH_ASKPASS_REQUIRE=never ssh "${options[@]}" "$@"
    fi
}
# Runs the script on standard input on the laptop with the walk's agent forwarded, so the window there reaches the host
# with the agent's key; the key itself never leaves this computer.
on_laptop_forwarded() {
    local options=(-o BatchMode=yes -o IdentitiesOnly=yes -i "$key" -o "UserKnownHostsFile=$known"
        -o StrictHostKeyChecking=yes -o ConnectTimeout=15 -o ServerAliveInterval=15 -o ForwardAgent=yes)
    [ -z "$jump" ] || options+=(-o "ProxyCommand=env -u SSH_AUTH_SOCK ssh -o BatchMode=yes -o IdentitiesOnly=yes -i ${jump_key:-$key} -o UserKnownHostsFile=${jump_known:-$known} -o StrictHostKeyChecking=yes -W %h:%p $jump")
    env -u DISPLAY -u WAYLAND_DISPLAY SSH_AUTH_SOCK="$agent" SSH_ASKPASS_REQUIRE=never ssh "${options[@]}" "$laptop" 'bash -s'
}
# Runs the script on standard input on the machine [1], never -n: ssh -n would hand it /dev/null.
on() { ssh_to "$1" 'bash -s'; }
says() { printf '%s %s\n' "$(date -u +%H:%M:%SZ)" "$*" | tee -a "$report/driver.log" >&2; }

# Waits until [1] answers. A machine back from its snapshot starts at the snapshot's time and catches up slowly, so
# the sources are unpacked there with its own time (`tar -m`): a file dated in its future is one a build never settles on.
until_up() {
    local machine=$1 by=$((SECONDS + 600))
    until echo true | on "$machine" >/dev/null 2>&1; do
        [ $SECONDS -lt $by ] || die "$machine did not answer within 10 minutes"
        sleep 5
    done
}

# The status of each task of the host's project the stock named (`ahead-<8 hex>`), one line each: the name the list
# gives it, a tab, and its JSON object as
# `porelo task status --json` gives it: the list answers text alone, so its names are read from it; read-only.
# A list or a status that cannot be read fails the whole answer, never reads as no task.
host_tasks() {
    printf 'list=$(porelo task list --project=%q </dev/null) || exit 3
printf "%%s\\n" "$list" | grep -oE "[A-Za-z0-9._-]*ahead-[0-9a-f]{8}[A-Za-z0-9._-]*" | sort -u >"${TMPDIR:-/tmp}/walk-names.$$" || true
while read -r t; do
    s=$(porelo task status "$t" --json </dev/null) || { rm -f "${TMPDIR:-/tmp}/walk-names.$$"; exit 3; }
    printf "%%s\\t%%s\\n" "$t" "$(printf "%%s" "$s" | tr -d "\\n")"
done <"${TMPDIR:-/tmp}/walk-names.$$"
rm -f "${TMPDIR:-/tmp}/walk-names.$$"\n' "$host_project" |
        on "$host"
}
# One task's status on the host; read-only.
host_status() { printf 'porelo task status %q --json\n' "$1" | on "$host"; }

# The run's vault on [1]: made where none is, unlocked, with the stub's provider key in it; the passphrase is [2],
# which reaches the machine on standard input alone.
make_vault() {
    local machine=$1 passphrase=$2 state=0
    ssh_to "$machine" 'porelo vault status >/dev/null 2>&1' || state=$?
    [ "$state" = 4 ] || die "$machine has a vault already (status $state): a run makes its own on a clean machine"
    printf '%s\n' "$passphrase" | ssh_to "$machine" 'porelo vault init --passphrase-stdin >/dev/null'
    unlock_vault "$machine" "$passphrase"
    printf 'walk-stub-test-key-not-a-real-credential\n' | ssh_to "$machine" 'porelo vault put provider-a --type api-key >/dev/null'
}
unlock_vault() {
    printf '%s\n' "$2" | ssh_to "$1" 'porelo vault unlock --passphrase-stdin --for=12h >/dev/null'
}
laptop_passphrase=$(head -c 32 /dev/urandom | base64 -w0)

if [ "$revert" = 1 ]; then
    says "reverting the test machines to their clean snapshot"
    "$verbs" revert
fi
for machine in "$laptop" "$third"; do until_up "$machine"; done
third_socket=$(echo 'echo /run/user/$(id -u)/porelo/porelod.sock' | on "$third")
if [ "$host_pending" = 1 ]; then
    host_socket=$third_socket
    host_key_line='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
else
    until_up "$host"
    host_socket=$(echo 'echo /run/user/$(id -u)/porelo/porelod.sock' | on "$host")
    host_key_line=$(echo 'cat /etc/ssh/ssh_host_ed25519_key.pub' | on "$host")
fi

# The window's machine list and the ssh files beside it, as the test person had them before the first start.
third_key_line=$(echo 'cat /etc/ssh/ssh_host_ed25519_key.pub' | on "$third")
says "making the run's vault on the laptop"
make_vault "$laptop" "$laptop_passphrase"
if [ "$mode" = prewalk ]; then
    # shellcheck disable=SC2016
    trap 'echo "porelo vault lock >/dev/null 2>&1; rm -f \${XDG_DATA_HOME:-\$HOME/.local/share}/porelo/vault.bin; rm -rf ~/$run" | on "$laptop" || true' EXIT
fi
if [ "$host_pending" = 0 ]; then
    [ "$mode" = prewalk ] || [ -n "$host_passphrase" ] ||
        die "PORELO_WALK_HOST_PASSPHRASE is not set: the host's vault cannot be opened after its restart"
    ssh_to "$host" 'porelo vault status >/dev/null 2>&1' ||
        die "the host's vault is not open: the clean snapshot must hold the test person's vault unlocked"
fi
# The host as the window lists a host the person was admitted to: by its verified card, whose ssh files the window
# writes itself, so a block reaches its services there; the card's identity is the public half of the key the
# forwarded agent holds. A host still to come has no card yet and is listed by plain ssh.
host_entry="{\"name\": \"$host_name\", \"kind\": \"host\", \"host\": \"$host_name\", \"hostProject\": \"$host_name\", \"remoteSocket\": \"$host_socket\"}"
if [ -n "$host_identity" ]; then
    host_login=${host%%@*}
    host_entry="{\"name\": \"$host_name\", \"host\": \"$host_name\", \"remoteSocket\": \"/run/porelo-host/people/$host_login/porelod.sock\", \"sshConfig\": \"@CONF@/ssh/$host_name.conf\", \"hostCard\": {\"name\": \"$host_name\", \"address\": \"${host#*@}\", \"ssh_port\": 22, \"host_key\": \"$(cut -d' ' -f1,2 <<<"$host_key_line")\", \"login\": \"$host_login\", \"public_key\": \"$(cut -d' ' -f1,2 "$host_identity")\", \"services\": {\"forge\": null, \"matrix\": null}}}"
fi
says "writing the window's machine list on the laptop"
on "$laptop" <<EOF
set -euo pipefail
umask 077
conf=\${XDG_CONFIG_HOME:-\$HOME/.config}/porelo
mkdir -p "\$conf/ssh"
write_host() {
    printf 'Host %s\n  HostName %s\n  User %s\n  IdentityFile %s\n  IdentitiesOnly yes\n  BatchMode yes\n' "\$1" "\$2" "\$3" "\${5:-~/.ssh/id_ed25519}" >"\$conf/ssh/\$1.conf"
    printf '%s %s\n' "\$2" "\$4" >"\$conf/ssh/\$1.conf.known_hosts"
}
# The card's files are the window's to write: any left from an earlier list would be refused as not its own.
rm -f "\$conf/ssh/$host_name.conf" "\$conf/ssh/$host_name.conf.known_hosts" "\$conf/ssh/$host_name.conf.pub" \
    "\$conf/ssh/$host_name.pub"
[ -n '$host_identity' ] ||
    write_host '$host_name' '${host#*@}' '${host%%@*}' '$(cut -d' ' -f1,2 <<<"$host_key_line")'
write_host '$third_name' '${third#*@}' '${third%%@*}' '$(cut -d' ' -f1,2 <<<"$third_key_line")'
host_entry='$host_entry'
host_entry=\${host_entry//@CONF@/\$conf}
# The laptop is listed by its own socket, as a person adds this computer beside two hosts: a list of other machines
# alone shows this computer as one to add and watches it not.
printf '%s\n' '{"form": 2, "machinesVersion": 1, "machines": [
  {"name": "$laptop_name", "socket": "'"\${XDG_RUNTIME_DIR:-/run/user/\$(id -u)}"'/porelo/porelod.sock"},
  '"\$host_entry"',
  {"name": "$third_name", "kind": "host", "host": "$third_name", "hostProject": "$third_name", "remoteSocket": "$third_socket"}]}' >"\$conf/frontend.json"
python3 -c 'import json, sys; json.load(open(sys.argv[1]))' "\$conf/frontend.json"
mkdir -p ~/$run/exchange ~/$run/pictures ~/$run/src
EOF

# Copies this checkout's HEAD, and the planning screen where one is shipped, into the run's folder on the laptop.
ship() {
    says "copying $(git rev-parse --short HEAD) to the laptop"
    git archive HEAD | ssh_to "$laptop" "tar -x -m -C ~/$run/src"
    git rev-parse HEAD >>"$report/COMMIT"
    [ -n "$screen" ] || return 0
    says "shipping the planning screen of $screen"
    tar -C "$screen" -c --exclude=.dart_tool --exclude=build . |
        ssh_to "$laptop" "mkdir -p ~/$run/src/vendor-planner/screen && tar -x -m -C ~/$run/src/vendor-planner/screen"
    python3 -I -c '
import re
text = open("pubspec.yaml").read()
block = re.search(r"^dependency_overrides:\n((?:[ \t]+.*\n|\n)*)", text, re.M)
lines = block.group(1).rstrip().splitlines() if block else []
indent = next((len(each) - len(each.lstrip()) for each in lines if each.strip()), 2)
print("dependency_overrides:")
for each in lines:
    print(each)
print(" " * indent + "porelo_planning:")
print(" " * indent * 2 + "path: vendor-planner/screen")' | ssh_to "$laptop" "cat >~/$run/src/pubspec_overrides.yaml"
}
: >"$report/COMMIT"
ship

# Flutter of pubspec.yaml's version in the test person's cache on the laptop, and the packages, before any line.
flutter_version=$(sed -n 's/^ *flutter: *\([0-9][0-9.]*\) *$/\1/p' pubspec.yaml | head -1)
[ -n "$flutter_version" ] || die "pubspec.yaml names no flutter version"
[ "$flutter" = ".cache/porelo-frontend/flutter-$flutter_version" ] ||
    die "--flutter is .cache/porelo-frontend/flutter-$flutter_version for this checkout"
says "Flutter $flutter_version and the packages on the laptop"
on "$laptop" >>"$report/prepare.log" 2>&1 <<PREPARE || die "the laptop could not be prepared: $report/prepare.log says why"
set -euo pipefail
if [ ! -x ~/$flutter/bin/flutter ]; then
    mkdir -p ~/.cache/porelo-frontend && cd ~/.cache/porelo-frontend
    line=\$(curl -fsSL https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json |
        python3 -I -c 'import json,sys
d = json.load(sys.stdin)
r = [r for r in d["releases"] if r["version"] == "$flutter_version" and r["channel"] == "stable"]
print(r[0]["archive"], r[0]["sha256"]) if r else None')
    [ -n "\$line" ] || { echo 'Flutter $flutter_version is not listed' >&2; exit 1; }
    set -- \$line
    curl -fsSL -o flutter.tar.xz "https://storage.googleapis.com/flutter_infra_release/releases/\$1"
    echo "\$2  flutter.tar.xz" | sha256sum -c --quiet
    rm -rf part && mkdir part && tar -xJf flutter.tar.xz -C part && rm flutter.tar.xz
    mv part/flutter ~/$flutter && rmdir part
fi
cd ~/$run/src
# A shipped screen stands in for the planner's pin, which may name a commit not pushed yet; the other pins are fetched.
[ -f pubspec_overrides.yaml ] || bash tool/fetch_pinned_git.sh
PATH=\$HOME/$flutter/bin:\$PATH flutter --suppress-analytics pub get >/dev/null
PATH=\$HOME/$flutter/bin:\$PATH flutter --suppress-analytics precache --linux >/dev/null
PREPARE

# Whatever ends the run, a laptop or a planner it stopped is started again, a window still playing is ended and the
# report is collected.
laptop_stopped=0 planner_stopped=0 played='' plays=0
if [ "$mode" = run ]; then
    ended() {
        local status=$?
        [ -z "$played" ] || kill "$played" 2>/dev/null || true
        if [ "$laptop_stopped" = 1 ]; then
            "$verbs" start-laptop || true
            laptop_stopped=0
        fi
        if [ "$planner_stopped" = 1 ]; then
            echo 'systemctl --user start porelo-planner.service' | on "$host" || true
            planner_stopped=0
        fi
        ! declare -F collect >/dev/null || collect
        exit "$status"
    }
    trap ended EXIT
fi
if [ "$red" = planner-stopped ]; then
    says "red run: stopping the host's planner"
    planner_stopped=1
    echo 'systemctl --user stop porelo-planner.service' | on "$host"
fi

# Plays the scenario's lines from [1] to [2] in one run of the window, in the background over ssh; its pid in $played.
play() {
    local from=$1 to=$2 skip=${3:-} reach=on
    [ -z "$host_identity" ] || reach=on_laptop_forwarded
    plays=$((plays + 1))
    $reach "$laptop" >"$report/run-$plays-$from.json" 2>"$report/run-$plays-$from.log" <<EOF &
cd ~/$run/src && exec env -u DISPLAY -u WAYLAND_DISPLAY -u DBUS_SESSION_BUS_ADDRESS \
    PATH=\$HOME/$flutter/bin:\$PATH \
    PORELO_E2E_HOST=localhost PORELO_E2E_REMOTE_SOCKET=/run/user/\$(id -u)/porelo/porelod.sock \
    PORELO_E2E_ACCOUNT_RUNTIME=1 XDG_RUNTIME_DIR=/run/user/\$(id -u) PORELO_E2E_OWN_SETTINGS=1 \
    PORELO_WALK_LAPTOP='$laptop_name' PORELO_WALK_HOST='$host_name' PORELO_WALK_THIRD='$third_name' \
    PORELO_WALK_LAPTOP_PROJECT='$laptop_project' PORELO_WALK_HOST_PROJECT='$host_project' \
    PORELO_WALK_SHARED_PROJECT='$shared_project' PORELO_WALK_EXCHANGE=\$HOME/$run/exchange \
    PORELO_WALK_FROM='$from' PORELO_WALK_UNTIL='$to' PORELO_WALK_SKIP='$skip' \
    PORELO_WALK_STEPS=\$HOME/$run/steps.txt PORELO_REHEARSAL_SHOTS=\$HOME/$run/pictures \
    timeout --signal=TERM 60m dbus-run-session -- \
    tool/e2e.sh --machine integration_test/each_machine_plans_its_own_projects_test.dart
EOF
    played=$!
}

# Whether the step asked for [1]; taken once.
asked() { printf 'f=~/%s/exchange/ask-%s; [ -f "$f" ] && rm "$f"\n' "$run" "$1" | on "$laptop" 2>/dev/null; }
# Answers the step that asked for [1] with [2]: OK or why not.
answer() { printf 'printf "%%s\\n" %q >~/%s/exchange/done-%s\n' "$2" "$run" "$1" | on "$laptop"; }
# Puts the probe [1], JSON on standard input, into the report and the exchange.
probe_into() {
    tee "$report/probe-$1.json" | ssh_to "$laptop" "cat >~/$run/exchange/probe-$1.json"
}

collect() {
    echo "cat ~/$run/steps.txt 2>/dev/null" | on "$laptop" >"$report/steps.txt" || true
    ssh_to "$laptop" "tar -C ~/$run/pictures -c ." 2>/dev/null | tar -x -C "$report/pictures" || true
}

# The plan's tasks on the host: the stock names them ahead-<8 hex>. Answers JSON {name: running} of those seen, and
# fails where the host could not be read. A task runs while its container is up and its agent has not ended: the
# container stays up after the agent's end, which `endedAt` alone tells.
plan_tasks() {
    local listed
    listed=$(host_tasks) || return 1
    printf '%s\n' "$listed" | python3 -I -c '
import json, sys
seen = {}
for line in sys.stdin:
    if line.strip():
        name, status = line.rstrip("\n").split("\t", 1)
        task = json.loads(status)
        seen[name] = bool(task.get("running")) and not task.get("endedAt")
print(json.dumps(seen))'
}

# The line that failed in the window's last run, from steps.txt; empty where none failed.
failed_line() { sed -n 's/^FAIL \([0-9]*\) .*/\1/p' "$report/steps.txt" | head -1; }
# With --hold, holds the run on the failed line [1] until go-on appears in the report folder, the line marked HELD in
# steps.txt, and answers in $again_from and $again_skip where the window starts again; without, ends the run.
again_from='' again_skip=''
hold_at() {
    local line=$1 order each
    [ "$hold" = 1 ] || return 1
    echo "sed -i 's/^FAIL $line /HELD $line /' ~/$run/steps.txt" | on "$laptop"
    rm -f "$report/go-on"
    collect
    says "held at line $line: the machines stand as they are; write go-on (or ship) into $report/go-on to go on from it"
    until [ -f "$report/go-on" ]; do sleep 10; done
    order=$(cat "$report/go-on")
    rm -f "$report/go-on"
    if [ "$order" = ship ]; then
        ship
        echo "cd ~/$run/src && PATH=\$HOME/$flutter/bin:\$PATH flutter --suppress-analytics pub get >/dev/null" |
            on "$laptop" >>"$report/prepare.log" 2>&1 || die "the packages could not be got again: $report/prepare.log says why"
    fi
    again_from=$line again_skip=''
    if [ "$line" -ge 5 ] && [ "$line" -le 8 ]; then
        again_from=4
        for ((each = 5; each < line; each++)); do again_skip="$again_skip${again_skip:+,}$each"; done
    fi
    says "going on from line $line"
}

if [ "$mode" = prewalk ]; then
    says "pre-walk: lines $from_line to $until_line"
    play "$from_line" "$until_line" "$skip_lines"
    wait "$played" && status=0 || status=$?
    collect
    says "pre-walk ended with status $status"
    exit "$status"
fi

first_end=${until_line:-8}
[ "$first_end" -le 8 ] || first_end=8
says "first run: lines 0 to $first_end"
play 0 "$first_end"
while :; do
    wait "$played" && first_status=0 || first_status=$?
    collect
    held=$(failed_line)
    [ -n "$held" ] && [ -z "$until_line" ] && hold_at "$held" || break
    play "$again_from" "$first_end" "$again_skip"
done
if [ -n "$until_line" ] && [ "$until_line" -le 8 ]; then
    says "pre-walk ends after line $until_line (run status $first_status)"
    exit "$first_status"
fi
if [ "$red" = planner-stopped ]; then
    failed=$(sed -n 's/^FAIL \([0-9]*\) .*/\1/p' "$report/steps.txt" | head -1)
    echo 'systemctl --user start porelo-planner.service' | on "$host" || true
    planner_stopped=0
    [ "$failed" = 5 ] || die "red run planner-stopped: line ${failed:-none} failed, not line 5"
    says "red run planner-stopped: line 5 failed, as it must"
    exit 0
fi
asked stop-laptop || {
    collect
    die "the first run ended (status $first_status) without asking for the laptop's stop: steps.txt says why"
}

# Line 9: the host, read-only, while the laptop is stopped; the first task is the one running when the laptop stops.
boot_id='cat /proc/sys/kernel/random/boot_id'
boot_before=$(echo "$boot_id" | on "$laptop")
says "stopping the laptop"
laptop_stopped=1
"$verbs" stop-laptop
# Stopped is measured: the laptop no longer answers within two minutes of the stop.
unreachable=false down_by=$((SECONDS + 120))
while [ $SECONDS -lt $down_by ]; do
    if ! echo true | on "$laptop" >/dev/null 2>&1; then
        unreachable=true
        break
    fi
    sleep 5
done
# The plan starts one author per work repository (three, one issue each), all before the approval. Once each has run
# and ended, the host is watched for three minutes more: no other task of the plan may run then, since each author's
# work waits at the gate for the person's approval and the readers follow the landing. A look at the host that fails
# counts for nothing, so the quiet minutes are only those its looks answered.
authors_wanted=3
authors='' ended='' others='' quiet=0 ended_at=0 quiet_looks=0 failed_looks=0 by=$((SECONDS + 3600))
while [ $SECONDS -lt $by ]; do
    if ! seen=$(plan_tasks); then
        failed_looks=$((failed_looks + 1))
        sleep 15
        continue
    fi
    [ "$ended_at" = 0 ] || quiet_looks=$((quiet_looks + 1))
    for name in $(python3 -I -c 'import json,sys; print(" ".join(n for n,v in json.loads(sys.argv[1]).items() if v))' "$seen"); do
        case " $authors " in *" $name "*) continue ;; esac
        if [ "$(wc -w <<<"$authors")" -lt "$authors_wanted" ] && [ -z "$ended" ]; then
            authors="$authors $name"
        else
            others="$others $name"
        fi
    done
    if [ "$(wc -w <<<"$authors")" -ge "$authors_wanted" ] && [ "$(wc -w <<<"$ended")" -lt "$authors_wanted" ]; then
        ended=''
        for name in $authors; do
            status=$(host_status "$name") || continue
            end=$(printf '%s' "$status" | python3 -I -c 'import json,sys; s=json.load(sys.stdin); print(s.get("endedAt") or "")')
            [ -z "$end" ] || ended="$ended $name"
        done
        [ "$(wc -w <<<"$ended")" -lt "$authors_wanted" ] || ended_at=$SECONDS
    elif [ "$(wc -w <<<"$ended")" -ge "$authors_wanted" ]; then
        quiet=$(((SECONDS - ended_at) / 60))
        [ "$quiet" -lt 3 ] || break
    fi
    sleep 15
done
says "starting the laptop"
"$verbs" start-laptop
laptop_stopped=0
until_up "$laptop"
python3 -I -c 'import json,sys; print(json.dumps({"authors": sys.argv[1].split(), "authorsEnded": sys.argv[2].split(), "othersRan": sorted(set(sys.argv[3].split())), "quietMinutes": int(sys.argv[4]), "quietLooks": int(sys.argv[5]), "failedLooks": int(sys.argv[6]), "laptopStopped": sys.argv[7] == "true"}))' \
    "$authors" "$ended" "$others" "$quiet" "$quiet_looks" "$failed_looks" "$unreachable" | probe_into without-window
boot_after=$(echo "$boot_id" | on "$laptop")
python3 -I -c 'import json,sys; print(json.dumps({"bootBefore": sys.argv[1], "bootAfter": sys.argv[2]}))' \
    "$boot_before" "$boot_after" | probe_into laptop-started

skip=''
[ "$red" != no-go-on ] || skip=16
says "second run: lines 9 to ${until_line:-19}"
second_from=9 second_skip=$skip
# The steps ask while the run goes on: the readers after the approval at line 13, the host's reboot at line 14, the
# probe after Go on at line 17.
# A look at the host is tried four times, 15 seconds apart, before it fails the run.
plan_tasks_again() {
    local try
    for try in 1 2 3 4; do
        plan_tasks && return 0
        [ "$try" = 4 ] || sleep 15
    done
    die "the host's tasks could not be read four times in a row"
}
# The host's vault is opened once its daemon answers again, within five minutes of the host answering.
unlock_after_reboot() {
    local by=$((SECONDS + 300))
    until unlock_vault "$host" "$host_passphrase" 2>/dev/null; do
        [ $SECONDS -lt $by ] || die "the host's vault could not be opened within five minutes of its restart"
        sleep 10
    done
}
while :; do
    play "$second_from" "${until_line:-19}" "$second_skip"
    while kill -0 "$played" 2>/dev/null; do
        if asked reboot-host; then
            running=$(plan_tasks_again | python3 -I -c 'import json,sys; r=[n for n,v in json.load(sys.stdin).items() if v]; print(r[0] if r else "")')
            if [ -z "$running" ]; then
                answer reboot-host 'no unattended task of the plan runs on the host'
            else
                python3 -I -c 'import json,sys; print(json.dumps({"running": sys.argv[1]}))' "$running" | probe_into before-reboot
                says "rebooting the host while $running runs"
                "$verbs" reboot-host
                until_up "$host"
                unlock_after_reboot
                answer reboot-host OK
            fi
        fi
        if asked probe-readers; then
            # The readers follow the landings; the probe waits up to ten minutes for three to run besides the authors.
            readers_by=$((SECONDS + 600))
            while :; do
                running=$(plan_tasks_again | python3 -I -c 'import json,sys; print(json.dumps({"running": [n for n,v in json.load(sys.stdin).items() if v]}))')
                count=$(python3 -I -c 'import json,sys; print(len([n for n in json.loads(sys.argv[1])["running"] if n not in sys.argv[2].split()]))' "$running" "$authors")
                [ "$count" -lt 3 ] && [ $SECONDS -lt $readers_by ] || break
                sleep 15
            done
            printf '%s\n' "$running" | probe_into readers
            answer probe-readers OK
        fi
        if asked probe-held; then
            # Held is watched for a minute after the order, since the planner starts on its own pace: every task of the
            # plan then known, and those of them that ran in any look.
            looks=''
            for _ in 1 2 3 4 5; do
                looks="$looks$(plan_tasks_again)"$'\n'
                sleep 15
            done
            printf '%s' "$looks" | python3 -I -c '
import json, sys
known, running = set(), set()
for line in sys.stdin:
    if line.strip():
        for name, runs in json.loads(line).items():
            known.add(name)
            if runs:
                running.add(name)
print(json.dumps({"running": sorted(running), "known": sorted(known)}))' | probe_into held
            answer probe-held OK
        fi
        if asked probe-after-go-on; then
            interrupted=$(echo "cat ~/$run/exchange/probe-before-reboot.json" | on "$laptop" | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["running"])')
            host_status "$interrupted" | tee "$report/probe-interrupted.json" | ssh_to "$laptop" "cat >~/$run/exchange/probe-interrupted.json"
            plan_tasks_again | probe_into after-go-on
            answer probe-after-go-on OK
        fi
        sleep 3
    done
    wait "$played" && second_status=0 || second_status=$?
    collect
    held=$(failed_line)
    [ -n "$held" ] && hold_at "$held" || break
    second_from=$again_from second_skip=$again_skip
done
if [ -n "$red" ]; then
    expected=$([ "$red" = planner-stopped ] && echo 5 || echo 17)
    failed=$(sed -n 's/^FAIL \([0-9]*\) .*/\1/p' "$report/steps.txt" | head -1)
    [ "$failed" = "$expected" ] || die "red run $red: line ${failed:-none} failed, not line $expected"
    says "red run $red: line $expected failed, as it must"
    exit 0
fi
says "second run ended with status $second_status"
# The walk is green only where both runs were and no line of either failed.
if grep -q '^FAIL ' "$report/steps.txt" 2>/dev/null || [ "$first_status" != 0 ]; then
    [ "$second_status" != 0 ] || second_status=1
fi
# A walk that held on a line and went through after is no clean run: it ends with 2.
if [ "$second_status" = 0 ] && grep -q '^HELD ' "$report/steps.txt" 2>/dev/null; then
    says "the walk went through after holding: no clean run"
    second_status=2
fi
exit "$second_status"

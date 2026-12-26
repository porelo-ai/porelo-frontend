#!/usr/bin/env bash
# Runs the GUI integration tests against a real Porelo machine.
#
#   PORELO_E2E_HOST=user@host \
#   PORELO_E2E_REMOTE_SOCKET=/run/user/<uid>/porelo/porelod.sock \
#   PORELO_E2E_KEY=~/.ssh/the_key_for_that_host \
#   tool/e2e.sh [integration_test/connecting_test.dart]
#
# The app gets a config and runtime directory of its own and ssh a private agent holding only that
# key, so a running interface, its settings and the person's ssh setup are all left alone.
#
# Shell, not Java: what it builds is the environment of external programs - the app's own ssh, an
# ssh-agent, known_hosts, Xvfb - and Porelo's Java tooling speaks ssh inside the JVM, with no agent,
# no known_hosts and no forwards, and starts no program against a machine.
# The lease and the sweep around it are Java, in pom.xml.
set -euo pipefail

# A machine leased by the build (-Pleased) names itself in this file; otherwise the caller does.
leased=build/leased.properties
forget_host=''
if [ -z "${PORELO_E2E_HOST:-}" ] && [ -f "$leased" ]; then
    # Each one named or the run stops here, before anything is asked of a machine: a missing user
    # would run as "@host", which ssh fills with whoever runs the build.
    value() {
        local found
        found=$(grep "^$1=" "$leased" | cut -d= -f2-) || true
        [ -n "$found" ] || {
            echo "e2e: $leased names no $1" >&2
            exit 1
        }
        printf '%s\n' "$found"
    }
    address=$(value address)
    user=$(value user)
    socket=$(value socket)
    hostkey=$(value hostkey)
    export PORELO_E2E_HOST="$user@$address" PORELO_E2E_REMOTE_SOCKET="$socket"
    export PORELO_E2E_KEY="${PORELO_E2E_KEY:-${PORELO_MACHINES_KEY:-}}"
    # The host key the lease made for the machine, and no other: what answers at the address is not
    # asked, and the interface never accepts a key on its own.
    mkdir -p ~/.ssh
    printf '%s %s\n' "$address" "$hostkey" >>~/.ssh/known_hosts
    forget_host=$address
fi
: "${PORELO_E2E_HOST:?name the machine as ssh would, e.g. user@host}"
: "${PORELO_E2E_REMOTE_SOCKET:?the daemon socket on that machine}"

system=$(uname -s)
if [ "$system" = Darwin ]; then
    # In the home folder: the window takes no socket below a folder others may write to, as /tmp is, or reached through
    # a link, as mktemp's own is there; and a socket's path has only 103 bytes.
    here=$(mktemp -d "$HOME/.pe2e.XXXXXX")
    sockets="$here/cache/porelo/ssh"
else
    here=$(mktemp -d)
    sockets="$here/run"
fi
agent=''
# A homeserver's port is forwarded while the window runs, no longer only while its dialog is open,
# and a test ending is not a window closing. The port forwards to the test machine that run before
# this one are somebody else's and stay; the ones this run raised go.
port_forwards() { pgrep -f -- "ssh -N .*-L [0-9]+:localhost:[0-9]+ $PORELO_E2E_HOST\$" || true; }
before=" $(port_forwards | tr '\n' ' ') "
# Run by the trap on EXIT below, which shellcheck does not follow.
# shellcheck disable=SC2329
cleanup() {
    # The app raises its forwards with ssh, and a test ending is not a window closing: nothing takes
    # them down. Every one raised under this run's directory goes, even after a crash.
    pkill -f -- "-L $sockets/" 2>/dev/null || true
    for pid in $(port_forwards); do
        case "$before" in *" $pid "*) ;; *) kill "$pid" 2>/dev/null || true ;; esac
    done
    if [ -n "$agent" ]; then kill "$agent" 2>/dev/null || true; fi
    if [ -n "$forget_host" ]; then ssh-keygen -R "$forget_host" >/dev/null 2>&1 || true; fi
    rm -rf "$here"
}
trap cleanup EXIT
mkdir -p "$here/run" "$here/config"
chmod 700 "$here/run"
# A walk on the machine itself runs in the account's own runtime directory: its entry for this machine looks for
# porelod there, and the porelo a terminal of the window runs finds a task's records only where porelod wrote them.
runtime="$here/run"
if [ "${PORELO_E2E_ACCOUNT_RUNTIME:-}" = 1 ]; then runtime=${XDG_RUNTIME_DIR:?name the runtime directory of the account}; fi

if [ -n "${PORELO_E2E_KEY:-}" ] || [ -n "${PORELO_MACHINES_SSH:-}" ]; then
    eval "$(ssh-agent -s -a "$here/agent.sock")" >/dev/null
    agent=$SSH_AGENT_PID
    if [ -n "${PORELO_E2E_KEY:-}" ]; then
        ssh-add -q "${PORELO_E2E_KEY/#\~/$HOME}"
    else
        # CI hands the key over as material, and a secret is never written to a file: a pipe it is.
        printf '%s\n' "$PORELO_MACHINES_SSH" | ssh-add -q -
    fi
fi

if [ "$system" = Darwin ]; then
    # macOS has no display to hide a window on, so there it shows: a runner's desktop is nobody's.
    unset XDG_RUNTIME_DIR
    export XDG_CACHE_HOME="$here/cache"
else
    # Headless only: a test window on somebody's desktop takes their keyboard mid-sentence.
    command -v xvfb-run >/dev/null || {
        echo "xvfb-run is missing: sudo apt install xvfb" >&2
        exit 1
    }
    unset WAYLAND_DISPLAY
    export GDK_BACKEND=x11 XDG_RUNTIME_DIR="$runtime"
fi
# A rehearsed move keeps the account's own settings: its window reads the person's organization through the local
# porelo, from the card that account holds. Everything else starts from nothing.
if [ "${PORELO_E2E_OWN_SETTINGS:-}" != 1 ]; then export XDG_CONFIG_HOME="$here/config"; fi

# Options pass through (CI adds --machine); the target is added when none was named, or
# flutter would run `test/` instead. One file: a desktop app is started once per run, and a second
# file's start fails. The walk of a person new to Porelo empties its account, so it runs only named:
#   PORELO_E2E_NEW_PERSON=1 PORELO_E2E_HOST=<an empty account>@host … tool/e2e.sh integration_test/a_new_person_test.dart
# The options of flutter test whose value may be the next word (its `flutter test --help -v`) are skipped with it:
# that word is never the target.
target=integration_test/reaching_a_machine_test.dart
value_next=''
for argument in "$@"; do
    if [ -n "$value_next" ]; then
        value_next=''
        continue
    fi
    case "$argument" in
    -r | --reporter | -j | --concurrency | --name | --plain-name | -t | --tags | -x | --exclude-tags | --timeout | \
        --total-shards | --shard-index | --coverage-path | --coverage-package | --file-reporter | \
        --test-randomize-ordering-seed | -D | --dart-define | --dart-define-from-file | --flavor | -d | --device-id | \
        --device-user | --platform | --packages | --enable-experiment | --dds-port | --debug-logs-dir | --wrap-column | \
        --local-engine | --local-engine-src-path | --local-engine-host | --local-web-sdk | --frontend-server-starter-path)
        value_next=1
        ;;
    -*) ;;
    *) target='' ;;
    esac
done
# Xvfb hides only the window: the app's notifications (notify-send) went to the person's desktop
# ("grant needed on e2e machine"). A notify-send that shows nothing comes first on the
# app's PATH. Not a D-Bus session of its own: flutter installed as a snap cannot start without theirs.
mkdir -p "$here/bin"
printf '#!/bin/sh\nexit 0\n' >"$here/bin/notify-send"
chmod 755 "$here/bin/notify-send"
export PATH="$here/bin:$PATH"

# A cancelled build signals only its step's shell, so what runs below it - Maven, this script, the
# test driving the machine - would run on until the runner kills orphans at the job's end. The test
# runs in a process group of its own and goes whole on INT or TERM, or once a process that started
# this script has ended; the cleanup above then takes the forwards down.
ancestors=''
pid=$PPID
while [ "$pid" -gt 1 ]; do
    ancestors="$ancestors $pid"
    # Over ssh the session's own process ends with the connection; the daemon above it is the machine's, which it
    # may restart on its own while the run's connection stands.
    case "$(ps -o comm= -p "$pid")" in sshd | sshd-session) break ;; esac
    pid=$(ps -o ppid= -p "$pid" | tr -d ' ')
done
test_run=''
watch=''
# Run by the trap on INT and TERM below, which shellcheck does not follow.
# shellcheck disable=SC2329
stop() {
    trap - INT TERM
    if [ -n "$watch" ]; then kill "$watch" 2>/dev/null || true; fi
    if [ -n "$test_run" ]; then kill -TERM -- "-$test_run" 2>/dev/null || true; fi
    echo "e2e: stopped, the build that ran it was cancelled" >&2
    exit 130
}
trap stop INT TERM
# The dependencies are the build's own step before this one where it ran: a `pub get` here would write the checkout's
# package configuration again with whatever cache this caller has. A tree nobody got them for, a fresh clone or a
# copied one, gets them here, since the test below runs with --no-pub.
if [ ! -f .dart_tool/package_config.json ]; then bash tool/pub_get.sh >&2; fi
bash tool/fetch_pinned_git.sh >&2
if [ "$system" = Darwin ]; then
    # macOS has no setsid: job control gives the run its process group.
    set -m
    flutter test --no-pub -d macos "$@" $target &
    test_run=$!
    set +m
else
    setsid xvfb-run -a -s '-screen 0 1280x800x24' flutter test --no-pub -d linux "$@" $target &
    test_run=$!
fi
(
    while sleep 1; do
        for ancestor in $ancestors; do
            # Whether it exists, not whether it may be signalled: over ssh root's sshd refuses kill -0 while it lives.
            ps -p "$ancestor" >/dev/null 2>&1 || {
                kill -TERM $$
                exit 0
            }
        done
    done
) &
watch=$!
status=0
wait "$test_run" || status=$?
kill "$watch" 2>/dev/null || true
exit "$status"

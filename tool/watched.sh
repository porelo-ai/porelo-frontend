#!/usr/bin/env bash
# Runs a command with its output both shown and written to a file, and ends it, with every process under it, once that
# output has not grown for a while: a test that holds its isolate past every timer otherwise holds the runner until
# the step's bound, which on Windows leaves neither a log nor the steps after it. Its last lines name where it stood.
# usage: tool/watched.sh <log file> <quiet seconds> -- <command> [arguments...]
# Exits with the command's status, or 124 once it was ended, for its silence or after WATCHED_MOST seconds where that is
# given, whatever it printed.
set -uo pipefail

usage="usage: tool/watched.sh <log file> <quiet seconds> -- <command> [arguments...]"
[ $# -ge 4 ] && [ "$3" = -- ] && [[ $2 =~ ^[1-9][0-9]*$ ]] || {
    echo "$usage; got: $*" >&2
    exit 2
}
log=$1
quiet=$2
shift 3
# How often the output is looked at, at most the quiet time itself.
every=${WATCHED_EVERY:-10}
[[ $every =~ ^[1-9][0-9]*$ ]] || {
    echo "WATCHED_EVERY must be a positive number of seconds, was '$every'" >&2
    exit 2
}
[ "$every" -le "$quiet" ] || every=$quiet
most=${WATCHED_MOST:-}
[[ $most =~ ^([1-9][0-9]*)?$ ]] || {
    echo "WATCHED_MOST must be a positive number of seconds, was '$most'" >&2
    exit 2
}
began=$SECONDS

mkdir -p -- "$(dirname -- "$log")"
: >"$log"
windows=no
case "$(uname -s)" in
MINGW* | MSYS* | CYGWIN*) windows=yes ;;
esac

# In a process group of its own, which job control gives it, so the whole tree can be ended together; macOS has no setsid.
[ "$windows" = yes ] || set -m
"$@" >>"$log" 2>&1 </dev/null &
run=$!
set +m
tail -n +1 -f -- "$log" &
shown=$!

# Ends the command and every process it started: on Windows through the Windows process tree, which ends
# flutter_tester and dart.exe too, where bash's own kill ends only the processes bash knows.
end_tree() {
    if [ "$windows" = yes ]; then
        local winpid
        winpid=$(cat "/proc/$run/winpid" 2>/dev/null) || winpid=
        [ -z "$winpid" ] || taskkill //F //T //PID "$winpid" >/dev/null 2>&1 || true
    else
        kill -KILL -- "-$run" 2>/dev/null || true
    fi
    kill -KILL "$run" 2>/dev/null || true
}

last=-1
still=0
ended=
while kill -0 "$run" 2>/dev/null; do
    sleep "$every"
    size=$(($(wc -c <"$log")))
    if [ "$size" -eq "$last" ]; then
        still=$((still + every))
    else
        still=0
        last=$size
    fi
    if [ "$still" -ge "$quiet" ] && kill -0 "$run" 2>/dev/null; then
        ended="No output for ${quiet} seconds"
        end_tree
        break
    fi
    if [ -n "$most" ] && [ $((SECONDS - began)) -ge "$most" ] && kill -0 "$run" 2>/dev/null; then
        ended="Not done after ${most} seconds"
        end_tree
        break
    fi
done
wait "$run"
status=$?
# A tail that polls shows the last lines within a second; macOS' has no --pid to end by itself.
sleep 2
kill "$shown" 2>/dev/null || true
wait "$shown" 2>/dev/null || true
if [ -n "$ended" ]; then
    echo "::error::${ended}, so the command was ended; its last lines:"
    tail -n 40 -- "$log"
    exit 124
fi
exit "$status"

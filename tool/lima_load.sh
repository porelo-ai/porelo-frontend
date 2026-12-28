#!/usr/bin/env bash
# For a trial branch alone: runs a command apart from the job's steps and writes every 10 seconds what the Mac has left,
# so that short steps bring it out before the runner goes away. It ends the command where memory or disk run out, and
# after LIMA_LOAD_MOST seconds. Works in macOS' bash 3.2.
# usage: tool/lima_load.sh start <command> [arguments...]   starts it and the measuring, and returns
#        tool/lima_load.sh watch <seconds>                  prints what is new; ends early once the command is done
#        tool/lima_load.sh status                           exits as the command did, 75 where it was ended here
set -uo pipefail
into=build/lima-load
every=${LIMA_LOAD_EVERY:-10}
most=${LIMA_LOAD_MOST:-2980}
# In percent of the memory and in KB of the disk.
least_memory=${LIMA_LOAD_MEMORY:-8}
least_disk=${LIMA_LOAD_DISK:-1048576}

asked() { sysctl -n "$1" 2>/dev/null || echo '?'; }

sample() {
    memory=$(asked kern.memorystatus_level)
    disk=$(df -k "$HOME" | awk 'NR == 2 { print $4 }')
    echo "$(date -u +%H:%M:%SZ) load $(asked vm.loadavg) memory left $memory% pressure" \
        "$(asked kern.memorystatus_vm_pressure_level) swap $(asked vm.swapusage) disk left $((disk / 1024)) MB"
}

largest() {
    vm_stat 2>&1 | grep -E 'page size|free|inactive|wired|compressor|Swapouts' | tr -s ' ' | tr '\n' ';'
    echo
    ps -Ao pcpu,rss,pid,comm | sort -rn | head -n 7 | cut -c1-150
    echo '-- by memory'
    ps -Ao rss,pcpu,pid,comm | sort -rn | head -n 7 | cut -c1-150
    echo '-- the runner itself'
    ps -Ao pcpu,rss,pid,comm | grep -F Runner. | cut -c1-150
    curl -sS -I -o /dev/null --max-time 5 -w 'github.com: %{http_code} in %{time_total} s\n' https://github.com 2>&1
}

under() { # <pid>
    local child
    for child in $(pgrep -P "$1"); do
        under "$child"
        echo "$child"
    done
}

# The VM first, which holds the most.
end() { # <why>
    local all
    echo "ENDED HERE: $1" | tee "$into/ended.txt"
    all=$(under "$run")
    pkill -KILL -x limactl
    # shellcheck disable=SC2086
    kill -KILL "$run" $all 2>/dev/null
    echo 75 >"$into/status"
}

case ${1:-} in
start)
    shift
    mkdir -p "$into"
    rm -f "$into/status"
    nohup bash "$0" measure "$@" >>"$into/load.txt" 2>&1 </dev/null &
    ;;
measure)
    shift
    # A summary file of its own: the step's is gone with the step.
    (
        export GITHUB_STEP_SUMMARY=$PWD/$into/summary.md
        "$@" >"$into/test.log" 2>&1 </dev/null
        code=$?
        echo "$code" >"$into/status"
    ) &
    run=$!
    round=0
    while [ ! -e "$into/status" ]; do
        sample
        [ $((round % 6)) -ne 0 ] || largest
        round=$((round + 1))
        if [ "$memory" != '?' ] && [ "$memory" -lt "$least_memory" ]; then
            largest
            end "only $memory% of the memory is left"
        elif [ "$disk" -lt "$least_disk" ]; then
            largest
            end "only $disk KB of the disk are left"
        elif [ "$SECONDS" -ge "$most" ]; then
            end "$most seconds are over"
        else
            sleep "$every"
        fi
    done
    ;;
watch)
    until=$((SECONDS + $2))
    while [ ! -e "$into/status" ] && [ "$SECONDS" -lt "$until" ]; do sleep 1; done
    for each in test.log load.txt; do
        [ -e "$into/$each" ] || continue
        seen=$(cat "$into/.$each.seen" 2>/dev/null || echo 0)
        now=$(($(wc -l <"$into/$each")))
        echo "---- $each"
        head -n "$now" "$into/$each" | tail -n +"$((seen + 1))"
        echo "$now" >"$into/.$each.seen"
    done
    if [ -e "$into/status" ]; then echo LIMA_DONE=yes >>"${GITHUB_ENV:-/dev/null}"; fi
    ;;
status)
    cat "$into/ended.txt" 2>/dev/null
    [ -e "$into/status" ] || {
        echo 'The test is not done'
        exit 1
    }
    exit "$(cat "$into/status")"
    ;;
*)
    echo "usage: tool/lima_load.sh start <command>...|watch <seconds>|status" >&2
    exit 2
    ;;
esac

#!/usr/bin/env bash
# Runs the window's test against a Lima VM and, where it fails, keeps what tells why and names whose fault it is; once
# more, with the VM made anew, only where Lima or the runner failed and time for a whole try is left. A second failure is
# red too, since nothing was tested then. Works in macOS' bash 3.2.
# All of it ends within the seconds given: a try ends 300 before them, which the evidence and the verdict take.
# What was kept goes to build/lima-logs/try-<n>, the verdict to build/lima-logs/verdict.txt, and the times to the file
# GITHUB_STEP_SUMMARY names.
# usage: tool/lima_try.sh <seconds> -- <the test's command> [arguments...]
set -uo pipefail

[ $# -ge 3 ] && [[ $1 =~ ^[1-9][0-9]*$ ]] && [ "$1" -gt 300 ] && [ "$2" = -- ] || {
    echo "usage: tool/lima_try.sh <seconds, more than 300> -- <command> [arguments...]; got: $*" >&2
    exit 2
}
here=$(dirname -- "$0")
# shellcheck source=lima_within.sh
. "$here/lima_within.sh"
until=$((SECONDS + $1))
shift 2
vm=porelo
kept=$PWD/build/lima-logs
summary=${GITHUB_STEP_SUMMARY:-/dev/null}
# What a second try takes on the runner by what each part was measured to take: the app is built and the image there.
whole_try=1200

# The scenarios' scripts go in by Lima's own ssh, and each part writes its time as a row of the summary.
export PORELO_E2E_HOST=lima-$vm PORELO_E2E_SSH_CONFIG="$HOME/.lima/$vm/ssh.config" LIMA_TEST_TIMES="$summary"
export LIMA_TEST_MARKS="$PWD/build/lima-marks"
rm -f "$kept/verdict.txt"

# A picture of the screen for a test that failed, asked for by a file <name>.ask: from here, since macOS lets a program
# picture other windows only where it was allowed to, as this job's shell is.
picture() { # <folder>
    local ask
    while :; do
        for ask in "$1"/*.ask; do
            [ -e "$ask" ] || continue
            # Twice: on the runner it once hung.
            [ -e "$LIMA_TEST_MARKS/typing" ] || within 10 screencapture -x "${ask%.ask}.png" >"${ask%.ask}.said" 2>&1 ||
                within 10 screencapture -x "${ask%.ask}.png" >>"${ask%.ask}.said" 2>&1 ||
                echo "screencapture ended with $?" >>"${ask%.ask}.said"
            [ -s "${ask%.ask}.said" ] || rm -f "${ask%.ask}.said"
            rm -f "$ask"
        done
        sleep 1
    done
}

# Keeps what the Mac wrote of an app that ended during the test: its crash reports of this try, which come some seconds
# after the end, and the system's own lines about it, which also name a process the system ended itself.
app_gone() { # <folder>
    local reports=$HOME/Library/Logs/DiagnosticReports found=()
    for _ in {1..20}; do
        found=()
        while IFS= read -r each; do found+=("$each"); done < <(find "$reports" -maxdepth 1 -type f \
            -name 'porelo_frontend*' -newer "$LIMA_TEST_MARKS/began" 2>/dev/null)
        [ ${#found[@]} -eq 0 ] || break
        sleep 1
    done
    within 60 log show --last 5m --style compact --predicate \
        'process == "porelo_frontend" OR eventMessage CONTAINS "porelo_frontend"' 2>&1 | tail -n 3000 >"$1/app.log"
    if [ ${#found[@]} -eq 0 ]; then
        echo 'The window: its app ended during the test, and the Mac wrote no crash report of it'
    else
        cp "${found[@]}" "$1/"
        echo 'The window: its app ended during the test, and its crash report is kept'
    fi
}

for try in 1 2; do
    began=$SECONDS
    status=0
    rm -rf "$LIMA_TEST_MARKS"
    mkdir -p "$LIMA_TEST_MARKS" "$kept/try-$try"
    touch "$LIMA_TEST_MARKS/began"
    echo "| **Try $try** | |" >>"$summary"
    picture "$kept/try-$try" &
    picturing=$!
    PORELO_REHEARSAL_SHOTS="$kept/try-$try" PORELO_STORY_STEPS="$kept/try-$try/steps.txt" \
        WATCHED_MOST=$((until - 300 - SECONDS)) bash "$here/watched.sh" "$kept/try-$try/test.log" 900 -- "$@" || status=$?
    kill "$picturing" 2>/dev/null
    wait "$picturing" 2>/dev/null
    echo "| Try $try as a whole, the app's build with it | $((SECONDS - began)) s |" >>"$summary"
    [ "$status" -ne 0 ] || exit 0
    bash "$here/lima_evidence.sh" "$vm" "$kept/try-$try"
    # Flutter's word for a test whose app is gone; a step that failed ends its test with a reason. What is missing in the
    # VM then only follows from it.
    if [ "$status" -ne 124 ] && grep -q ' - did not complete \[E\]' "$kept/try-$try/test.log"; then
        verdict=$(app_gone "$kept/try-$try")
    else
        verdict=$(LIMA_VERDICT_MOST=$((until - SECONDS - 10)) bash "$here/lima_verdict.sh" "$vm")
    fi
    # The first step that failed: those after it fail for want of the VM it did not make.
    first=$(grep -m 1 '^FAIL ' "$kept/try-$try/steps.txt" 2>/dev/null | cut -c6-400)
    [ -n "$verdict" ] || verdict='Not told: tool/lima_verdict.sh said nothing'
    [ -z "$first" ] || verdict="$verdict. The first step that failed: $first"
    echo "Try $try: $verdict" | tee -a "$summary"
    echo "$verdict" >"$kept/verdict.txt"
    if [ "${verdict%%: *}" != 'Lima or the runner' ] || [ "$try" -eq 2 ] || [ $((until - SECONDS - 360)) -lt "$whole_try" ]; then
        echo "::error title=${verdict%%: *}::${verdict#*: }"
        exit 1
    fi
    echo "::notice title=${verdict%%: *}::${verdict#*: }; tried once more with the VM made anew"
    within 60 limactl delete --force "$vm" || true
    rm -rf "$HOME/Library/Application Support/porelo"
done

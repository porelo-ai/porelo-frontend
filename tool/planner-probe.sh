#!/usr/bin/env bash
# Reads what the planner, Porelo and the forge show after one step of a walk, and checks it against what the step must
# have made. Every check of a story or an issue asks the planner's API, never a store's files. It reads only: no call
# that saves, moves or starts, and what it needs on disk lives in a temporary directory it removes.
#
# Usage: planner-probe.sh <check> [arguments]
#
#   health                               the planner answers UP
#   faults                               the board was read without a fault
#   story-id <title>                     prints the id of the one story with this title
#   story-state <story> <state>          the board shows the story in this state
#   issue-state <issue> <state>          the board shows the issue in this state, needing nobody
#   issues <story>                       prints each issue of the story with its state
#   issues-in <state>                    prints the id of each issue the board shows in this state, one per line, the
#                                        stories' issues first; none is no failure
#   work <story> none|offered|started|ended
#                                        the story's run: no record, offers not yet started, a task at work, or every
#                                        started task ended and none at work
#   attention <issue> <reason>           the issue's attention reason, NONE when nobody must act
#   events <seconds>                     the changes stream sends a board within this time
#   forge-head <clone-url>               prints the branch's tip as the forge has it
#   forge-commit <clone-url> <commit>    the forge holds this commit, on whichever ref; prints its author and subject,
#                                        and each ref whose tip it is
#   records <since>                      Porelo's task records of the project since this UTC time
#
# Environment:
#   XDG_RUNTIME_DIR   the account's runtime directory: the planner answers on porelo-planner/planner.sock below it
#   PLANNER_PROJECT   the project's name (required)
#   PLANNER_BRANCH    the branch forge-head reads; main when unset
#   PORELO            Porelo's executable for 'records'; porelo on the PATH when unset
#   PORELO_PROJECT    Porelo's project for 'records'; PLANNER_PROJECT when unset
#
# Exit codes: 0 the check holds, 1 it does not, 2 the probe cannot run (usage, a tool missing, the planner or the forge
# not reachable). Every failure prints what was asked and what was got.
set -euo pipefail

readonly PROBE=${0##*/}

die() {
    printf '%s: %s\n' "$PROBE" "$1" >&2
    exit 2
}

fail() {
    printf '%s: FAIL %s\n  asked: %s\n  got:   %s\n' "$PROBE" "$1" "$2" "$3" >&2
    exit 1
}

pass() {
    printf '%s: OK %s\n' "$PROBE" "$1"
}

need() {
    command -v "$1" >/dev/null 2>&1 || die "$1 is not installed"
}

need curl
need jq

readonly PROJECT=${PLANNER_PROJECT:-}
[[ $PROJECT =~ ^[a-z0-9][a-z0-9._-]{0,99}$ ]] || die "PLANNER_PROJECT is unset or not a project name"
PORELO_PROJECT=${PORELO_PROJECT:-$PROJECT}
[[ $PORELO_PROJECT =~ ^[a-z0-9][a-z0-9._-]{0,99}$ ]] || die "PORELO_PROJECT is not a project name"
readonly BRANCH=${PLANNER_BRANCH:-main}
[[ $BRANCH =~ ^[A-Za-z0-9][A-Za-z0-9._/-]{0,199}$ ]] || die "PLANNER_BRANCH is not a branch name"
readonly SOCKET=${XDG_RUNTIME_DIR:-}/porelo-planner/planner.sock

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

listening() {
    [[ -S $SOCKET ]] || die "no planner socket at $SOCKET"
}

# One GET over the person's socket, which takes no login but refuses any Host other than localhost.
ask() {
    local path=$1
    shift
    curl -q -sS --noproxy '*' --unix-socket "$SOCKET" "$@" "http://localhost$path"
}

# Prints the answer's body; exits 2 with the status on anything but 200.
get() {
    local path=$1 status
    listening
    status=$(ask "$path" -o "$work/body" -w '%{http_code}' --max-time 30 -H 'Accept: application/json') ||
        die "GET $path did not answer"
    [[ $status == 200 ]] ||
        die "GET $path answered $status $(jq -r '.type + ": " + .detail' "$work/body" 2>/dev/null || true)"
    cat "$work/body"
}

api() {
    get "/projects/$PROJECT$1"
}

# Collects a complete read before printing anything, so a stale page cannot look like a complete scan.
pages() {
    local path=$1 member=$2 reply revision='' next target=$1 separator='?' combined='[]' seen='[]'
    [[ $path != *'?'* ]] || separator='&'
    while :; do
        reply=$(api "$target") || return "$?"
        next=$(jq -er --arg m "$member" '
            if (.revision | type) == "string" and (.revision | length) > 0 and
                (.[$m] | type) == "array" and has("next") and
                (.next == null or ((.next | type) == "string" and (.next | test("^[A-Za-z0-9_-]{1,4096}$"))))
            then .next // "" else error("invalid page") end' <<<"$reply") || die "GET $target answered an invalid page"
        if [[ -z $revision ]]; then
            revision=$(jq -r '.revision' <<<"$reply")
        elif [[ $(jq -r '.revision' <<<"$reply") != "$revision" ]]; then
            die "GET $target answered another revision; read again from the start"
        fi
        combined=$(jq -sc --arg m "$member" '.[0] + .[1][$m]' <<<"$combined
$reply") || die "GET $target could not be collected"
        [[ -n $next ]] || break
        jq -e --arg next "$next" 'index($next) == null' <<<"$seen" >/dev/null || die "GET $target repeated a cursor"
        seen=$(jq -c --arg next "$next" '. + [$next]' <<<"$seen")
        target="$path${separator}after=$next"
    done
    jq -c --arg revision "$revision" --arg m "$member" '{revision: $revision, ($m): .}' <<<"$combined"
}

# A story's or an issue's id, in the one form the planner takes from every store.
readonly ID_PATTERN='^[A-Za-z0-9][A-Za-z0-9._#-]{0,127}$'

id_arg() {
    [[ $1 =~ $ID_PATTERN && $1 != *..* ]] || die "'$1' is not the id of a story or an issue"
}

# An id as one segment of a path: a tracker reference's # is sent as %23.
segment() {
    printf '%s' "${1//#/%23}"
}

# What the planner's runs know of one issue, which the board's own answers do not carry.
issue_work() {
    api "/issues/$(segment "$1")/work"
}

url_arg() {
    [[ $1 =~ ^(https://|ssh://|[A-Za-z0-9._-]+@)[^[:space:]]+$ ]] || die "'$1' is not a clone URL"
}

check=${1:-}
[[ -n $check ]] || die "usage: $PROBE <check> [arguments]; see the head of the script"
shift

case $check in
health)
    got=$(get /health | jq -r '.status')
    [[ $got == UP ]] || fail "health" "UP" "$got"
    pass "the planner at $SOCKET answers UP"
    ;;
faults)
    got=$(api /workflow | jq -c '.faults')
    [[ $got == '[]' ]] || fail "faults" "[]" "$got"
    pass "the board of $PROJECT was read without a fault"
    ;;
story-id)
    title=${1:-}
    [[ -n $title ]] || die "story-id needs a title"
    ids=$(pages /stories stories | jq -r --arg t "$title" '[.stories[] | select(.title == $t) | .id] | join(" ")')
    [[ $ids =~ $ID_PATTERN ]] || fail "story-id" "one story titled '$title'" "${ids:-none}"
    printf '%s\n' "$ids"
    ;;
story-state)
    id_arg "${1:-}"
    want=${2:-}
    [[ -n $want ]] || die "story-state needs a state"
    got=$(api "/stories/$(segment "$1")" | jq -r '.story.state')
    [[ $got == "$want" ]] || fail "story-state $1" "$want" "$got"
    pass "$1 stands in $want"
    ;;
issue-state)
    id_arg "${1:-}"
    want=${2:-}
    [[ -n $want ]] || die "issue-state needs a state"
    got=$(api "/issues/$(segment "$1")" | jq -r '.issue.state')
    [[ $got == "$want" ]] || fail "issue-state $1" "$want" "$got"
    raised=$(issue_work "$1" | jq -r '"needsYou \(.work.needsYou), attention \(.work.attention)"')
    [[ $raised == "needsYou false, attention NONE" ]] ||
        fail "issue-state $1" "needsYou false, attention NONE" "$raised"
    pass "$1 stands in $want and needs nobody"
    ;;
issues)
    id_arg "${1:-}"
    listed=$(api "/stories/$(segment "$1")/issues" |
        jq -r '.issues[] | "\(.id)\t\(.id) \(.repository) \(.state) worker=\(.worker)"')
    [[ -n $listed ]] || exit 0
    while IFS=$'\t' read -r id line; do
        id_arg "$id"
        known=$(issue_work "$id" | jq -r '"atWork=\(.work.atWork) attention=\(.work.attention)"')
        printf '%s %s\n' "$line" "$known"
    done <<<"$listed"
    ;;
issues-in)
    want=${1:-}
    [[ -n $want ]] || die "issues-in needs a state"
    # Both lists are collected before printing, so a refusal cannot leave a partial scan that looks complete.
    stories=$(pages /stories stories)
    loose=$(pages '/issues?story=none' issues)
    ids=$(jq -sr --arg s "$want" '
        if .[0].revision != .[1].revision then error("the board changed between lists")
        else (.[0].stories[].issues[], .[1].issues[]) | select(.state == $s) | .id end' <<<"$stories
$loose") || die "the issues scan could not read one complete board; read again from the start"
    if [[ -n $ids ]]; then
        printf '%s\n' "$ids" | awk '!seen[$0]++'
    fi
    ;;
work)
    id_arg "${1:-}"
    want=${2:-}
    [[ $want =~ ^(none|offered|started|ended)$ ]] || die "work needs none, offered, started or ended"
    reply=$(api "/stories/$(segment "$1")/work")
    got=$(jq -r '
        if .work == null then "none"
        elif (.work.tasks | length) == 0 then "offered"
        elif (.work.tasks | any(.atWork)) then "started"
        elif (.work.tasks | all(.ended != null)) then "ended"
        else "unclear" end' <<<"$reply")
    # A task is shown by its role's name and the parts it was started with, never by a role word of Porelo's.
    jq -r '.work.tasks[]? | "  task \(.task) role=\(.role.name) end=\(.role.endKind) workspace=\(.role.workspace) rights=\(.role.rights | join(",")) services=\(.role.projectServices) readLanded=\(.readLanded | join(",")) place=\(.place // "-" | tostring) \(.repository) \(.state)->\(.done) \(.agent)/\(.model) atWork=\(.atWork) finished=\(if .ended then .ended.finished else "-" end) unpushed=\(if .ended then .ended.unpushed else "-" end) since=\(.since)"' <<<"$reply"
    [[ $got == "$want" ]] || fail "work $1" "$want" "$got"
    pass "$1's run is $want"
    ;;
attention)
    id_arg "${1:-}"
    want=${2:-}
    [[ -n $want ]] || die "attention needs a reason"
    got=$(issue_work "$1" | jq -r '.work.attention')
    [[ $got == "$want" ]] || fail "attention $1" "$want" "$got"
    pass "$1's attention is $want"
    ;;
events)
    seconds=${1:-}
    [[ $seconds =~ ^[1-9][0-9]{0,2}$ ]] || die "events needs a number of seconds"
    listening
    code=0
    ask "/projects/$PROJECT/events" -f -N --max-time "$seconds" -H 'Accept: text/event-stream' \
        -o "$work/stream" 2>"$work/said" || code=$?
    # 28 is curl's own time limit, which ends every stream that is still open.
    [[ $code == 0 || $code == 28 ]] ||
        die "the changes stream of $PROJECT did not open (exit $code): $(cat "$work/said")"
    # An event counts once its data and the empty line that ends it have come.
    awk '{ sub(/\r$/, "") } /^event: ?/ { board = /^event: ?board$/; data = 0 } /^data: ?./ { data = 1 }
        /^$/ { if (board && data) found = 1; board = data = 0 } END { exit !found }' "$work/stream" ||
        fail "events" "a whole board event within ${seconds}s" "none"
    pass "the changes stream of $PROJECT sends a board"
    ;;
forge-head)
    url_arg "${1:-}"
    need git
    head=$(GIT_TERMINAL_PROMPT=0 git ls-remote -- "$1" "refs/heads/$BRANCH" | cut -f1) ||
        die "cannot read the refs of $1"
    [[ $head =~ ^[0-9a-f]{40,64}$ ]] || die "the forge answered no tip for $BRANCH of $1"
    printf '%s\n' "$head"
    ;;
forge-commit)
    url_arg "${1:-}"
    want=${2:-}
    [[ $want =~ ^[0-9a-f]{40,64}$ ]] || die "'$want' is not a full commit id"
    need git
    refs=$(GIT_TERMINAL_PROMPT=0 git ls-remote -- "$1") || die "cannot read the refs of $1"
    git init -q --bare "$work/repo.git"
    # A forge serves a commit by its id only when a ref reaches it, so a fetched commit is one the forge holds.
    GIT_TERMINAL_PROMPT=0 git --git-dir "$work/repo.git" fetch -q --depth 1 --filter=blob:none -- "$1" "$want" 2>/dev/null ||
        fail "forge-commit" "$want on the forge of $1" "no ref of the forge reaches it"
    git --git-dir "$work/repo.git" log -1 --format='  %h %an: %s' "$want"
    awk -v c="$want" '$1 == c { print "  tip of " $2 }' <<<"$refs"
    pass "the forge of $1 holds $want"
    ;;
records)
    since=${1:-}
    [[ $since =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] ||
        die "records needs a time like 2026-01-01T00:00:00Z"
    porelo=${PORELO:-porelo}
    need "$porelo"
    got=$("$porelo" task records -p "$PORELO_PROJECT" --since "$since" --json) ||
        die "Porelo did not answer its task records"
    count=$(jq -r 'if type == "array" then length else (.records // [] | length) end' <<<"$got")
    [[ $count =~ ^[1-9][0-9]*$ ]] || fail "records" "at least one task record since $since" "${count:-none}"
    pass "Porelo holds $count task record(s) of $PORELO_PROJECT since $since"
    ;;
*)
    die "unknown check $check; see the head of the script"
    ;;
esac

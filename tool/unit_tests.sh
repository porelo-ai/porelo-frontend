#!/usr/bin/env bash
# The app's own tests, or one share of them for one of several parallel jobs; the repository's, the tools' and the live
# daemon's tests run apart. The results go to build/test-results.json for tool/test_report.dart.
# usage: tool/unit_tests.sh <index> <count> [-- <flutter test options>]   index from 0; `0 1` runs every file
#        tool/unit_tests.sh --list <index> <count>   prints the share's files and runs nothing
# Options after `--` take the place of the tag filter and the report, for a runner that leaves out other tests, as
# Windows leaves out those marked linux; at least one is given, or no filter would be left at all. On Windows a share
# goes to flutter test in several calls, each under cmd.exe's line limit (below).
#
# Whole files dealt out in turn from every *_test.dart under test/ in sorted order, the set a bare `flutter test` finds,
# so each share holds part of every folder. Not `flutter test --total-shards`, which splits by test and has every job
# compile every file.
set -euo pipefail
cd -- "$(dirname -- "$0")/.."

list=no
if [ "${1:-}" = --list ]; then
    list=yes
    shift
fi
usage="usage: tool/unit_tests.sh [--list] <index> <count> [-- <flutter test options>], with 0 <= index < count"
options=(--exclude-tags='repo || tool || live' --file-reporter=json:build/test-results.json)
if [ $# -gt 3 ] && [ "$3" = -- ] && [ "$list" = no ]; then
    options=("${@:4}")
    set -- "$1" "$2"
fi
# No leading zero: bash's arithmetic below would read the number as octal.
[ $# -eq 2 ] && [[ $1 =~ ^(0|[1-9][0-9]*)$ ]] && [[ $2 =~ ^[1-9][0-9]*$ ]] && [ "$1" -lt "$2" ] || {
    echo "$usage; got: $*" >&2
    exit 2
}
index=$1
count=$2

# Listed in a command substitution, whose failure stops the script, where a process substitution's would not.
listed=$(find test -name '*_test.dart' -type f | LC_ALL=C sort)
every=()
# Read line by line: macOS' Bash 3.2 has no mapfile.
[ -z "$listed" ] || while IFS= read -r file; do every+=("$file"); done <<<"$listed"
files=()
for ((i = index; i < ${#every[@]}; i += count)); do files+=("${every[i]}"); done
# Given no file, flutter test runs them all, and a share would be every share.
[ ${#files[@]} -gt 0 ] || {
    echo "share $index of $count has no test file: test/ holds ${#every[@]}" >&2
    exit 1
}

if [ "$list" = yes ]; then
    printf '%s\n' "${files[@]}"
    exit 0
fi
# On Windows flutter is flutter.bat, which cmd.exe runs, and cmd.exe refuses a command line over 8,191 characters
# before any test starts: there the files go in batches whose arguments stay under 7,000, leaving room for what
# flutter.bat puts before them (the paths of dart.exe, the package config and the tool's snapshot). UNIT_TESTS_LINE_LIMIT sets the limit, for a test; elsewhere, unset
# or empty, there is none and one call takes every file.
limit=${UNIT_TESTS_LINE_LIMIT-}
if [ -z "$limit" ] && [ -z "${UNIT_TESTS_LINE_LIMIT+set}" ]; then
    case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*) limit=7000 ;;
    esac
fi
[ -z "$limit" ] || [[ $limit =~ ^[1-9][0-9]*$ ]] || {
    echo "UNIT_TESTS_LINE_LIMIT must be a positive number of characters, was '$limit'" >&2
    exit 2
}

# Each argument counted with a space and two quotes, as cmd.exe may be given it.
length() {
    local total=0 argument
    for argument in "$@"; do total=$((total + ${#argument} + 3)); done
    echo "$total"
}
batches=()
if [ -n "$limit" ]; then
    fixed=$(length test --no-pub "${options[@]}")
    batch=()
    used=$fixed
    for file in "${files[@]}"; do
        size=$((${#file} + 3))
        if [ ${#batch[@]} -gt 0 ] && [ $((used + size)) -gt "$limit" ]; then
            batches+=("$(printf '%s\n' "${batch[@]}")")
            batch=()
            used=$fixed
        fi
        [ $((used + size)) -le "$limit" ] || {
            echo "the options and $file alone are longer than the command line's limit of $limit" >&2
            exit 2
        }
        batch+=("$file")
        used=$((used + size))
    done
    batches+=("$(printf '%s\n' "${batch[@]}")")
fi
# Each call writes its results over the last one's, so a file report would hold the last batch alone.
if [ ${#batches[@]} -gt 1 ]; then
    for option in "${options[@]}"; do
        case "$option" in
        --file-reporter*)
            echo "share $index of $count needs ${#batches[@]} calls of flutter test, and $option would keep only the last one's results" >&2
            exit 2
            ;;
        esac
    done
fi

echo "share $index of $count: ${#files[@]} of ${#every[@]} test files"
mkdir -p build
# A run that ends before it reports leaves no earlier run's results to be read as its own.
rm -f build/test-results.json
[ ${#batches[@]} -gt 1 ] || exec flutter test --no-pub "${options[@]}" "${files[@]}"

# Every batch runs, so one red batch hides no other; the share ends as the first red one ended.
ended=0
number=0
for listed in "${batches[@]}"; do
    number=$((number + 1))
    batch=()
    while IFS= read -r file; do batch+=("$file"); done <<<"$listed"
    echo "batch $number of ${#batches[@]}: ${#batch[@]} test files"
    status=0
    flutter test --no-pub "${options[@]}" "${batch[@]}" || status=$?
    [ "$ended" -ne 0 ] || ended=$status
done
exit "$ended"

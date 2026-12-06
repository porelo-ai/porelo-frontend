#!/usr/bin/env bash
# The app's own tests, or one share of them for one of several parallel jobs; the repository's, the tools' and the live
# daemon's tests run apart. The results go to build/test-results.json for tool/test_report.dart.
# usage: tool/unit_tests.sh <index> <count> [-- <flutter test options>]   index from 0; `0 1` runs every file
#        tool/unit_tests.sh --list <index> <count>   prints the share's files and runs nothing
# Options after `--` take the place of the tag filter and the report, for a runner that leaves out other tests, as
# Windows leaves out those marked linux; at least one is given, or no filter would be left at all.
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
[ -z "$listed" ] || mapfile -t every <<<"$listed"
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
echo "share $index of $count: ${#files[@]} of ${#every[@]} test files"
mkdir -p build
# A run that ends before it reports leaves no earlier run's results to be read as its own.
rm -f build/test-results.json
exec flutter test --no-pub "${options[@]}" "${files[@]}"

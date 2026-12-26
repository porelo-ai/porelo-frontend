#!/usr/bin/env bash
# Names whose fault a failure of the Build's job against a Lima VM is where tool/lima_try.sh did not: a step before the
# test failed, or the test's step was ended before it had a verdict, and then what tells why is still kept.
# It reads how each step ended from SDK, PACKAGES, LIMA, IMAGE, SERVED and WORKS, in GitHub's words.
# usage: tool/lima_outside.sh
set -uo pipefail

verdict=build/lima-logs/verdict.txt
[ ! -s "$verdict" ] || {
    echo "said already: $(cat "$verdict")"
    exit 0
}
says() { # <title> <why>
    mkdir -p "$(dirname "$verdict")"
    echo "$1: $2" | tee "$verdict" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
    echo "::error title=$1::$2"
    exit 0
}
[ "${SDK:-}" != failure ] || says 'Lima or the runner' "Flutter's SDK did not come to the runner"
[ "${PACKAGES:-}" != failure ] || says 'Lima or the runner' "the project's packages did not come to the runner"
[ "${LIMA:-}" != failure ] || says 'Lima or the runner' "Lima's pinned archive did not install"
[ "${IMAGE:-}" != failure ] || says 'The window' 'its definition names no image for Intel that can be read'
[ "${SERVED:-}" != failure ] || says 'The window' 'the image its definition names is not served'
if [ "${WORKS:-}" = failure ]; then
    bash "$(dirname -- "$0")/lima_evidence.sh" porelo build/lima-logs/ended
    says 'Not told' "the test's step was ended before anything could say whose fault it is"
fi
says 'Lima or the runner' 'a step of the job itself failed'

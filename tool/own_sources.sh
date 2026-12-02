#!/usr/bin/env bash
# Leaves apt on a runner with Ubuntu's own sources alone: `apt-get update` exits 100 when any index fails, and every
# package a job installs here is Ubuntu's, so a third-party index (a browser's, say) must not turn a build red. Ubuntu's
# own is ubuntu.sources there since 24.04, which porelo-packages replaces by the shared mirror list.
# usage: tool/own_sources.sh
set -euo pipefail

sudo find /etc/apt/sources.list.d -maxdepth 1 -type f \( -name '*.list' -o -name '*.sources' \) \
    ! -name ubuntu.sources -delete

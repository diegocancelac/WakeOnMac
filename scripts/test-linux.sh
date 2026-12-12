#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs the WakeCore tests on Linux inside the official Swift image, so no
# local toolchain is needed. The source tree is mounted read-only and the
# build directory lives in a Docker volume, so nothing root-owned is written
# to the working copy.
set -euo pipefail

SWIFT_IMAGE="${SWIFT_IMAGE:-swift:6.0.3}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

exec docker run --rm \
    --volume "$ROOT:/src:ro" \
    --volume wakeonmac-build:/build \
    --workdir /src \
    "$SWIFT_IMAGE" \
    swift test --scratch-path /build "$@"

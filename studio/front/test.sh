#!/bin/bash
# Runs the studio's tests: what the studio computes itself, such as rounding,
# must be what the engine computes.
set -euo pipefail
cd "$(dirname "$0")"
. ../../versions.env

npx --yes "elm-test@$ELM_TEST_VERSION"

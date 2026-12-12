#!/bin/bash
# Builds the page, then runs the reading service on :8083 for one agent:
#   tables/rundev.sh --agent <identifier of the agent>
# BAZALT_GATEWAY_TOKEN must hold the token of the gateway, which must run.
set -euo pipefail
cd "$(dirname "$0")"

front/build.sh
cabal run tables -- -d build "$@"

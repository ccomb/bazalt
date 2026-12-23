#!/bin/bash
# Builds the page, then runs the service of the tables on :8083 for one agent:
#   tables/rundev.sh --agent <identifier of the agent>
# BAZALT_GATEWAY_TOKEN must hold the token of the gateway, which must run.
# No proxy names a person here: the page only reads.
set -euo pipefail
cd "$(dirname "$0")"

front/build.sh
cabal run tables -- -d build "$@"

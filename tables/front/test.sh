#!/bin/bash
# Runs the tests of the page: it reads what the gateway answers.
set -euo pipefail
cd "$(dirname "$0")"
. ../../versions.env

npx --yes "elm-test@$ELM_TEST_VERSION"

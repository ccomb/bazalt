#!/bin/bash
# Builds the page of the reading service into ../build: -o optimizes it.
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p ../build/static
if [ "${1:-}" == "-o" ]; then
    elm make --optimize --output ../build/static/app.js src/Main.elm
else
    elm make --output ../build/static/app.js src/Main.elm
fi
cp src/index.html ../build/index.html

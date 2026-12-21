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
# one stylesheet: Bulma, what the page adds to it, and the licence Bulma asks to be kept with it
{
    cat vendor/bulma-*.min.css src/style.css
    echo "/*"
    cat vendor/bulma-*.LICENSE.txt
    echo "*/"
} > ../build/static/style.css
cp src/index.html ../build/index.html

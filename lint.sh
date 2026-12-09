#!/bin/bash
# The two hlint passes of the continuous integration, over the committed
# Haskell files. hlint must be the version named in versions.env.
set -euo pipefail
cd "$(dirname "$0")"

# Every hint, tests included, with the baselines of .hlint.yaml.
git ls-files -z '*.hs' | xargs -0 hlint -j

# Partial functions, everywhere but in the tests: .hlint-partials.yaml says why
# this is a run of its own.
git ls-files -z '*.hs' ':!:*/test/*' |
    xargs -0 hlint -j --hint=.hlint-partials.yaml --only="Avoid restricted function"

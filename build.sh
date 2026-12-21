#!/bin/bash

set -e
cd "$(dirname "$0")"
mkdir -p build data

# A binary built from a working copy is going to be run, not shipped: level 1
# unless the caller asks for another.
BAZALT_OPT_LEVEL="${BAZALT_OPT_LEVEL:-1}" ./gen-cabal-config.sh
# Resolve against Hackage as of a Monday at least a day old; fetches at most once a week.
./update-hackage-index.sh >/dev/null

if which cabal-cache >/dev/null 2>&1 && [ -f ./dist-newstyle/cache/plan.json ]; then
    cabal-cache sync-from-archive --threads 4 --archive-uri s3://cabal-store.prelab.fr --host-name-override=s3.fr-par.scw.cloud --host-port-override=443 --host-ssl-override=True --region fr-par
fi

cabal build all
cabal install studio store ident dumb rules gateway tables --installdir=build --overwrite-policy=always --install-method=copy

if which cabal-cache >/dev/null 2>&1; then
    cabal-cache sync-to-archive --threads 4 --archive-uri s3://cabal-store.prelab.fr --host-name-override=s3.fr-par.scw.cloud --host-port-override=443 --host-ssl-override=True --region fr-par
fi

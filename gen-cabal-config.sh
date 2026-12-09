#!/bin/bash
# Generate cabal.project.local: the compiler, and the optimization level of
# Bazalt's own packages. Shared by build.sh, the Dockerfile and CI.
#
#   BAZALT_OPT_LEVEL   0, 1 or 2 (default 2)
#
# The level follows what the build is for, and each caller picks its own:
#   0  a build that only has to run the tests: CI
#   1  a working-copy binary that is going to be run: build.sh
#   2  anything that ships: the Docker image
# Default 2, because an unset variable must never quietly under-optimise
# something that ships.
#
# One `package` stanza per Bazalt package rather than one top-level field:
# `cabal install` builds each package from its source tarball, which a
# top-level field does not reach. Dependencies are named by no stanza and keep
# cabal's default level, so the cabal store serves every level with the same
# builds of them.
set -eu
cd "$(dirname "$0")"
. ./versions.env

level="${BAZALT_OPT_LEVEL:-2}"
case "$level" in
    0 | 1 | 2) ;;
    *)
        echo "BAZALT_OPT_LEVEL must be 0, 1 or 2, got: $level" >&2
        exit 1
        ;;
esac

# The library is registered once for every level, under the build tree of the
# level that registered it last, while cabal remembers per tree that it has
# registered. Back on a level, it would link the services against the library
# of the other one, as it stood when that level was last built. Forgetting the
# registrations when the level changes makes cabal register again.
if ! grep -qsx "  optimization: $level" cabal.project.local; then
    find dist-newstyle/build -path '*/cache/registration' -delete 2>/dev/null || true
fi

{
    echo "with-compiler: ghc-$GHC_VERSION"
    # Hidden directories are skipped: they can hold other working copies.
    find . -name '*.cabal' -not -path './dist-newstyle/*' -not -path './.*' -exec sed -n 's/^name: *//p' {} + |
        sort -u |
        while read -r package; do
            printf '\npackage %s\n  optimization: %s\n' "$package" "$level"
        done
} >cabal.project.local

echo "Generated cabal.project.local (optimization $level)"

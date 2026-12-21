#!/bin/sh
# Bring the local Hackage index to the state it had on a Monday at 00:00 UTC,
# at most once a week, and print that state. The Monday changes on Tuesday
# at 00:00 UTC, a day late: cabal refuses a state later than the last upload
# it knows, and Hackage can stay an hour without one.
#
# Every machine that builds during the same week then resolves the same
# dependency versions: the cabal store compiles each one once, and the CI
# cache, keyed on the printed state, stays valid all week. A plain
# `cabal update` would take Hackage as it stands that minute, and one upload
# anywhere in the tree would give every package above it a new hash.
#
# cabal records the requested state in 01-index.timestamp; when it already
# names that Monday, nothing is fetched and a build stays off the network.
set -eu

now=$(date -u +%s)
# The Unix epoch fell on a Thursday, so its first Tuesday 00:00 UTC is five
# days after it. The Monday asked for is the day before the last Tuesday: at
# least a day old.
monday=$((now - (now - 432000) % 604800 - 86400))
state=$(date -u -d "@$monday" +%Y-%m-%dT%H:%M:%SZ)

stamp="$(cabal path --remote-repo-cache 2>/dev/null)/hackage.haskell.org/01-index.timestamp"
if [ "$(cat "$stamp" 2>/dev/null)" != "$state" ]; then
    cabal update "hackage.haskell.org,$state" >&2
fi
echo "$state"

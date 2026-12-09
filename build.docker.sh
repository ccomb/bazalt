#!/bin/bash

set -e
cd "$(dirname "$0")"
. ./versions.env

versions=(
    --build-arg "GHC_VERSION=$GHC_VERSION"
    --build-arg "ELM_VERSION=$ELM_VERSION"
    --build-arg "ELM_FORMAT_VERSION=$ELM_FORMAT_VERSION"
)
docker build --target build --cache-from bazalt-build -t bazalt-build "${versions[@]}" .
docker build --cache-from bazalt-build -t bazalt "${versions[@]}" .

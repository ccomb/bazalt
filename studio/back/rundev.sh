#!/bin/bash
HERE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
pushd $HERE

pushd ../front
./build.sh
popd
mkdir -p ../data
cabal run studio -- -d ../build -f ../data/messagestore.txt

popd

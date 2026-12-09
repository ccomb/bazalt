#!/bin/bash

mkdir -p data
cabal run dumb -- -f ./data/messagestore.txt

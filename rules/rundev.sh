#!/bin/bash

mkdir -p data
cabal run rules -- -f ./data/messagestore.txt

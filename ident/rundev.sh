#!/bin/bash

mkdir -p data
cabal run ident -- -f ./data/messagestore.txt

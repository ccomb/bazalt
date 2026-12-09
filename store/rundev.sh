#!/bin/bash

mkdir -p data
cabal run store -- -f ./data/messagestore.txt

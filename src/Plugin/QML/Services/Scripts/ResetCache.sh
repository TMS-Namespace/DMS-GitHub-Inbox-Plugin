#!/usr/bin/env bash
# ResetCache.sh - empties the cache root, then recreates the objects and avatars directories.
# Arguments: cache root, objects directory, avatars directory.
find "$1" -mindepth 1 -exec rm -rf -- {} + && mkdir -p -- "$2" "$3"

#!/usr/bin/env bash
# ResolveCacheRoot.sh - prints the named cache root under XDG_CACHE_HOME, or under HOME/.cache when unset.
printf "%s\n" "${XDG_CACHE_HOME:-$HOME/.cache}/$1"

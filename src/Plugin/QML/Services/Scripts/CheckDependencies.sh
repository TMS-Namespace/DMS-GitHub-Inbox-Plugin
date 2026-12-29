#!/usr/bin/env bash
# CheckDependencies.sh - prints each named command that is not available on PATH.
for dependency in "$@"; do command -v "$dependency" >/dev/null 2>&1 || printf '%s\n' "$dependency"; done

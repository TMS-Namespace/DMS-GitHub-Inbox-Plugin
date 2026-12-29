#!/usr/bin/env bash
# FetchAuthors.sh - fetches each author URL with the token from stdin and prints the raw response bodies.
# Arguments: split token, connect timeout, max time, accept header, API version, retry count, retry max time, then URLs.
IFS= read -r token || exit 1
split=$1
connect_timeout=$2
max_time=$3
accept_header=$4
api_version=$5
retry_count=$6
retry_max_time=$7
shift 7
for url in "$@"; do
    # -f makes HTTP errors (rate limits, auth, missing subjects) fail the run instead of printing an error body as data.
    printf 'Authorization: token %s\n' "$token" | curl -f -sS --connect-timeout "$connect_timeout" --max-time "$max_time" --retry "$retry_count" --retry-connrefused --retry-max-time "$retry_max_time" -H "Accept: $accept_header" -H "X-GitHub-Api-Version: $api_version" -H @- -w "\n$split\n" "$url" || exit $?
done

#!/usr/bin/env bash
# ExtractAuthors.sh - fetches each author URL with the token from stdin and prints the jq-extracted details.
# Arguments: split token, connect timeout, max time, accept header, API version, retry count, retry max time, jq file, then URLs.
IFS= read -r token || exit 1
split=$1
connect_timeout=$2
max_time=$3
accept_header=$4
api_version=$5
retry_count=$6
retry_max_time=$7
filter_file=$8
shift 8
command -v jq >/dev/null 2>&1 || exit 127
for url in "$@"; do
    body=$(printf 'Authorization: token %s\n' "$token" | curl -f -sS -L --connect-timeout "$connect_timeout" --max-time "$max_time" --retry "$retry_count" --retry-connrefused --retry-max-time "$retry_max_time" -H "Accept: $accept_header" -H "X-GitHub-Api-Version: $api_version" -H @- "$url") || exit $?
    printf '%s\n' "$body" | jq -c -f "$filter_file" || exit $?
    printf '\n%s\n' "$split"
done

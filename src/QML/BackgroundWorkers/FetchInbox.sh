#!/usr/bin/env bash
# FetchInbox.sh - prints the GitHub inbox pages, then the participating pages, each followed by a separator line.
# The token is read from stdin so it never appears in the process arguments. Page counts go to stderr.

IFS= read -r token || exit 1
separator=$1
page_size=$2
page_limit=$3
connect_timeout=$4
max_time=$5
accept_header=$6
api_version=$7
inbox_url=$8
http2_retries=$9
http2_retry_delay_base_seconds=${10}
curl_retry_count=${11}
curl_retry_max_time=${12}
command -v jq >/dev/null 2>&1 || exit 127
retry_count=0

# Read one page into $body, retrying only HTTP/2 stream errors (curl status 92).
fetch_page() {
    page_url=$1
    attempts=0
    while :; do
        body=$(printf 'Authorization: token %s\n' "$token" | curl -f -sS -L --connect-timeout "$connect_timeout" --max-time "$max_time" --retry "$curl_retry_count" --retry-connrefused --retry-max-time "$curl_retry_max_time" -H "Accept: $accept_header" -H "X-GitHub-Api-Version: $api_version" -H @- "$page_url")
        status=$?
        if [ "$status" -eq 0 ]; then return 0; fi
        if [ "$status" -ne 92 ] || [ "$attempts" -ge "$http2_retries" ]; then return "$status"; fi
        retry_delay_seconds=$((http2_retry_delay_base_seconds << attempts))
        sleep "$retry_delay_seconds" || return $?
        attempts=$((attempts + 1))
        retry_count=$((retry_count + 1))
    done
}

# Fetch pages of one list until it ends or reaches the given page count; sets $fetched_pages.
fetch_list() {
    list_url=$1
    last_page=$2
    fetched_pages=0
    while [ "$fetched_pages" -lt "$last_page" ]; do
        fetch_page "${list_url}&page=$((fetched_pages + 1))" || exit $?
        printf '%s\n%s\n' "$body" "$separator"
        fetched_pages=$((fetched_pages + 1))
        length=$(printf '%s\n' "$body" | jq 'if type == "array" then length else -1 end') || exit $?
        if [ "$length" -lt 0 ]; then exit 22; fi
        if [ "$length" -lt "$page_size" ]; then break; fi
    done
}

inbox_list_url="${inbox_url}?per_page=${page_size}&all=true&is_done=false"
fetch_list "$inbox_list_url" "$page_limit"
inbox_pages=$fetched_pages
# Participating threads are a subset of the inbox, so they never need more pages than the inbox did.
fetch_list "${inbox_list_url}&participating=true" "$inbox_pages"
printf '__GH_FETCH_PAGES=%s\n__GH_FETCH_PARTICIPATING_PAGES=%s\n__GH_FETCH_RETRIES=%s\n' "$inbox_pages" "$fetched_pages" "$retry_count" >&2

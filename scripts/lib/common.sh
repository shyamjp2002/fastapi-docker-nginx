#!/bin/bash
# Shared helpers for the deployment scripts.

banner() {
    echo "=============================="
    echo "$1"
    echo "=============================="
}

log() {
    echo "$1"
}

fail() {
    echo "$1" >&2
    exit 1
}

require_command() {
    local description="$1"
    shift
    "$@" &> /dev/null || fail "$description"
}

# retry <attempts> <delay_seconds> <command...>
# Returns 0 as soon as the command succeeds, non-zero if all attempts fail.
retry() {
    local attempts="$1"
    local delay="$2"
    shift 2

    local i
    for ((i = 1; i <= attempts; i++)); do
        if "$@"; then
            return 0
        fi
        sleep "$delay"
    done

    return 1
}

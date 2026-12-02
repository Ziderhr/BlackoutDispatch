#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
logs=$(realpath -m "${1:?Indica un directorio nuevo para los resultados}")
mkdir "$logs"
profiles=$(mktemp -d)
trap 'rm -rf -- "$profiles"' EXIT

run() {
    local label=$1 profile_id=$2
    shift 2
    local profile="$profiles/$profile_id"
    env XDG_CONFIG_HOME="$profile/config" XDG_DATA_HOME="$profile/data" XDG_CACHE_HOME="$profile/cache" \
        XDG_STATE_HOME="$profile/state" timeout 55s godot --headless "$@" > "$logs/$label.log" 2>&1
}
run_isolated() {
    local label=$1
    local profile="$profiles/$label"
    env XDG_CONFIG_HOME="$profile/config" XDG_DATA_HOME="$profile/data" XDG_CACHE_HOME="$profile/cache" \
        XDG_STATE_HOME="$profile/state" unshare -Urn bash -c 'ip link set lo up && timeout 55s godot --headless --script "$1"' \
        _ "tests/bd041/probe_$label.gd" > "$logs/$label.log" 2>&1
}

run import import --import
run quit quit --quit
run_isolated entry
run_isolated campaign
run save save --script tests/bd041/probe_save.gd
run prepare relaunch --script tests/bd041/probe_relaunch.gd -- prepare
run reopen relaunch --script tests/bd041/probe_relaunch.gd -- reopen
if [[ -f tests/bd041/probe_unload.gd ]]; then
    run unload unload --verbose --script tests/bd041/probe_unload.gd
fi
if rg -n '^[[:space:]]*(ERROR|WARNING|SCRIPT ERROR):' "$logs" -g '*.log'; then
    exit 1
fi
rg 'BD041_.*RESULT .*failures=0$' "$logs" -g '*.log'

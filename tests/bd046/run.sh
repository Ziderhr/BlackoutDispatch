#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
logs=$(realpath -m "${1:?Indica un directorio nuevo para resultados}")
mkdir "$logs"
run() {
    local name=$1
    shift
    local profile="$logs/profile-$name"
    env XDG_CONFIG_HOME="$profile/config" XDG_DATA_HOME="$profile/data" \
        XDG_CACHE_HOME="$profile/cache" XDG_STATE_HOME="$profile/state" \
        timeout 120s godot --headless "$@" > "$logs/$name.log" 2>&1
}
run quit --quit-after 8
run spatial --script tests/bd046/probe_spatial.gd
run direct --script tests/bd046/probe_route.gd -- direct
run tunnel --script tests/bd046/probe_route.gd -- tunnel
run live --script tests/bd046/probe_route.gd -- live
if rg -n '^[[:space:]]*(ERROR|WARNING|SCRIPT ERROR):' "$logs"/*.log; then
    exit 1
fi
rg 'BD046_.*RESULT .*failures=0$' "$logs"/*.log

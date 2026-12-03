#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.."
logs=$(realpath -m "${1:?Indica un directorio de evidencia nuevo}")
mkdir "$logs" || exit 1
run() {
    local name=$1
    shift
    local profile="$logs/profile-$name"
    env XDG_CONFIG_HOME="$profile/config" XDG_DATA_HOME="$profile/data" \
        XDG_CACHE_HOME="$profile/cache" XDG_STATE_HOME="$profile/state" \
        timeout 110s godot --headless "$@" > "$logs/$name.log" 2>&1
}

pids=()
for mode in route skip escape legacy; do
    run "intro-$mode" --script tests/bd051/probe_intro.gd -- "$mode" &
    pids+=("$!")
done
run integration --script tests/bd051/probe_integration.gd -- close &
pids+=("$!")
for mode in direct tunnel live; do
    run "grid-$mode" --script tests/bd051/probe_route.gd -- "$mode" &
    pids+=("$!")
done
status=0
for pid in "${pids[@]}"; do
    wait "$pid" || status=1
done
if rg -n '^[[:space:]]*(FAIL|ERROR|WARNING|SCRIPT ERROR):' "$logs"/*.log; then
    status=1
fi
results=$(rg 'BD051_.*RESULT .*failures=0$' "$logs"/*.log || true)
printf '%s\n' "$results"
[[ $(printf '%s\n' "$results" | wc -l) -eq 8 ]] || status=1
exit "$status"

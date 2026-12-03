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

status=0
pids=()
wait_batch() {
    local pid
    for pid in "${pids[@]}"; do
        wait "$pid" || status=1
    done
    pids=()
}
queue() {
    run "$@" &
    pids+=("$!")
    if [[ ${#pids[@]} -ge 2 ]]; then
        wait_batch
    fi
}

for mode in route swap skip escape late-skip legacy; do
    queue "intro-$mode" --script tests/bd052/probe_intro.gd -- "$mode"
done
queue integration --script tests/bd051/probe_integration.gd -- close
for mode in direct tunnel live; do
    queue "grid-$mode" --script tests/bd051/probe_route.gd -- "$mode"
done
wait_batch
if rg -n '^[[:space:]]*(FAIL|ERROR|WARNING|SCRIPT ERROR):' "$logs"/*.log; then
    status=1
fi
results=$(rg '(BD051|BD052)_.*RESULT .*failures=0$' "$logs"/*.log || true)
printf '%s\n' "$results"
[[ $(printf '%s\n' "$results" | wc -l) -eq 10 ]] || status=1
exit "$status"

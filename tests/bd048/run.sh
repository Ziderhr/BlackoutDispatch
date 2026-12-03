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
run boot --quit-after 12 || status=1
run keys-base --script tests/bd048/probe_movement.gd -- base || status=1
run keys-z3 --script tests/bd048/probe_movement.gd -- integrated || status=1
run integration --script tests/bd048/probe_integration.gd || status=1
for route in direct tunnel live; do
    run "$route" --script tests/bd048/probe_route.gd -- "$route" || status=1
done
if rg -n '^[[:space:]]*(ERROR|WARNING|SCRIPT ERROR):' "$logs"/*.log; then
    status=1
fi
rg 'BD048_.*RESULT .*failures=0$' "$logs"/*.log || status=1
exit "$status"

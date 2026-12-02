#!/usr/bin/env bash
set -euo pipefail
suite=$(cd "$(dirname "$0")" && pwd)
project=$(realpath "${1:?Ruta de la copia restaurada de BD-035}")
results=$(realpath -m "${2:?Directorio nuevo para los resultados}")
expected=3b63ba834a09c19ed75f03697ec206dc412c365a
if [[ $(git -C "$project" rev-parse HEAD) != "$expected" ||
      -n $(git -C "$project" status --porcelain) ]]; then
    printf '%s\n' "Se requiere una copia limpia del commit histórico $expected." >&2
    exit 1
fi
mkdir "$results"
profiles=$(mktemp -d)
trap 'rm -rf -- "$profiles"' EXIT
run() {
    local name=$1
    shift
    local profile="$profiles/$name"
    env XDG_CONFIG_HOME="$profile/config" XDG_DATA_HOME="$profile/data" \
        XDG_CACHE_HOME="$profile/cache" XDG_STATE_HOME="$profile/state" \
        timeout 65s godot --path "$project" --headless "$@" > "$results/$name.log" 2>&1
}

run import --import
run quit --quit
run blockout --script res://tests/bd035/probe_blockout.gd
run solo --script "$suite/probe_solo_lab.gd"
run mission --script res://tests/audio/probe_mission.gd -- direct bd035
run lifecycle --script res://tests/audio/probe_lifecycle.gd
run direct-unload --script "$suite/probe_direct_unload.gd"
run spatial --script res://tests/audio/probe_spatial.gd

if rg -n '^[[:space:]]*(ERROR|WARNING|SCRIPT ERROR):' "$results"/*.log; then
    exit 1
fi
rg 'RESULT failures=0$|MISSION_RESULT \["direct", true' "$results"/*.log
test -z "$(git -C "$project" status --porcelain)"

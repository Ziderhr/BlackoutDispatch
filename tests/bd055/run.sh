#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
logs=$(realpath -m "${1:?Indica un directorio de evidencia nuevo}")
mkdir "$logs"
profile=$(mktemp -d)
trap 'rm -r -- "$profile"' EXIT

run() {
    local label=$1
    shift
    env XDG_CONFIG_HOME="$profile/config" XDG_DATA_HOME="$profile/data" \
        XDG_CACHE_HOME="$profile/cache" XDG_STATE_HOME="$profile/state" \
        timeout 35s godot --headless --script tests/bd055/probe_ui.gd "$@" > "$logs/$label.log" 2>&1
}
run interfaz
run persistencia -- persistence
if rg -n '^[[:space:]]*(FAIL|ERROR|WARNING|SCRIPT ERROR):' "$logs"/*.log; then
    exit 1
fi
rg 'BD055_UI_RESULT failures=0' "$logs/interfaz.log"
rg '^PASS:' "$logs/persistencia.log"

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
logs=$(realpath -m "${1:?Indica un directorio nuevo para resultados}")
mkdir "$logs"
profiles=$(mktemp -d)
trap 'python3 -c "import shutil, sys; shutil.rmtree(sys.argv[1])" "$profiles"' EXIT

run() {
    local name=$1
    shift
    local profile="$profiles/$name"
    env XDG_CONFIG_HOME="$profile/config" XDG_DATA_HOME="$profile/data" XDG_CACHE_HOME="$profile/cache" \
        XDG_STATE_HOME="$profile/state" timeout 65s godot --headless "$@" > "$logs/$name.log" 2>&1
}

run import --import
run quit --quit
run contract --script tests/bd043/probe_contract.gd
run direct --script tests/bd043/probe_route.gd -- direct
run explore --script tests/bd043/probe_route.gd -- explore
if rg -n '^[[:space:]]*(ERROR|WARNING|SCRIPT ERROR):' "$logs" -g '*.log'; then
    exit 1
fi
rg 'BD043_.*RESULT .*failures=0$' "$logs" -g '*.log'

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
logs=$(realpath -m "${1:?Indica un directorio nuevo para los resultados}")
mkdir -p "$logs"
mkdir "$logs/pcm"
run_local() {
    local name=$1
    shift
    local profile="$logs/xdg-$name"
    env XDG_CONFIG_HOME="$profile/config" XDG_DATA_HOME="$profile/data" XDG_CACHE_HOME="$profile/cache" \
        XDG_STATE_HOME="$profile/state" timeout 45s godot --headless "$@" > "$logs/$name.log" 2>&1
}
status=0
run_local import --import || status=1
run_local quit --quit || status=1
run_local lifecycle --script tests/audio/probe_lifecycle.gd || status=1
run_local spatial --script tests/audio/probe_spatial.gd || status=1
run_local mix --script tests/audio/probe_mix.gd -- "$logs/pcm" || status=1
python3 tests/audio/check-mix.py "$logs/pcm" "$logs/mix.log" | tee "$logs/mix-analysis.txt" || status=1
bash tests/audio/run-network.sh "$logs/enet" tests/audio/probe_network.gd host client late || status=1
results=$(rg 'RESULT( role=\w+)? failures=0$' "$logs" -g '*.log' -g '!**/xdg-*/**' || true)
printf '%s\n' "$results"
if [[ $(printf '%s\n' "$results" | wc -l) -ne 5 ]] || rg -n '^[[:space:]]*(ERROR|WARNING|SCRIPT ERROR):' "$logs" -g '*.log' -g '!**/xdg-*/**'; then
    status=1
fi
exit "$status"

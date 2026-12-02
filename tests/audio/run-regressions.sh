#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
logs=$(realpath -m "${1:?Indica un directorio nuevo para los resultados}")
mkdir "$logs"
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
for name in ai_headless entity_motion pacing_headless ambient_regression navigation_regression perception_regression retreat_regression; do
    run_local "$name" --script "tests/test_$name.gd" || status=1
done
network() {
    local name=$1
    shift
    bash tests/audio/run-network.sh "$logs/$name" "$@" || status=1
}
network solo tests/test_solo_regression.gd solo
network previous-enet tests/network_sync.gd host client
network connection-ui tests/test_client_connection.gd ui
network connection-enet tests/test_client_connection.gd host client
network shutdown-session tests/test_session_shutdown.gd host client observer
network shutdown-during-delta tests/test_session_shutdown.gd delta-host delta-client
network shutdown-during-join tests/test_session_shutdown.gd early-host early-client
results=$(rg 'RESULT failures=0$' "$logs" -g '*.log' -g '!**/xdg-*/**' || true)
printf '%s\n' "$results"
if [[ $(printf '%s\n' "$results" | wc -l) -ne 20 ]] || rg -n '^[[:space:]]*(ERROR|WARNING|SCRIPT ERROR):' "$logs" -g '*.log' -g '!**/xdg-*/**'; then
    status=1
fi
exit "$status"

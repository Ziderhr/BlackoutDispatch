#!/usr/bin/env bash
set -euo pipefail
bd_log_dir=$1
bd_script=$2
shift 2
mkdir -p "$bd_log_dir"
export bd_log_dir bd_script
run_role() {
    local bd_role=$1
    mkdir -p "$bd_log_dir/xdg-$bd_role"
    env XDG_CONFIG_HOME="$bd_log_dir/xdg-$bd_role/config" XDG_DATA_HOME="$bd_log_dir/xdg-$bd_role/data" XDG_CACHE_HOME="$bd_log_dir/xdg-$bd_role/cache" XDG_STATE_HOME="$bd_log_dir/xdg-$bd_role/state" timeout 25s godot --headless --script "$bd_script" -- "$bd_role" > "$bd_log_dir/$bd_role.log" 2>&1
}
export -f run_role
unshare -Urn bash -c '
    ip link set lo up || exit 1
    bd_pids=()
    for bd_role in "$@"; do
        run_role "$bd_role" &
        bd_pids+=("$!")
        sleep 0.30
    done
    bd_rc=0
    for bd_pid in "${bd_pids[@]}"; do
        wait "$bd_pid" || bd_rc=1
    done
    exit "$bd_rc"
' _ "$@"

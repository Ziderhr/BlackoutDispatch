#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
destination=$(realpath -m "${1:?Indica un directorio nuevo para los informes}")
mode=${2:-forward_plus}
case "$mode" in
    forward_plus) engine=(--rendering-method forward_plus); routes=(direct tunnel live); frame_limit=0 ;;
    headless) engine=(--headless); routes=(live); frame_limit=60 ;;
    *) printf 'Modo esperado: forward_plus o headless\n' >&2; exit 2 ;;
esac
mkdir "$destination"
for route in "${routes[@]}"; do
    profile=$(mktemp -d)
    trap 'rm -r -- "$profile"' EXIT
    app_data="$profile/data/godot/app_userdata/BlackoutDispatch"
    mkdir -p "$app_data"
    cat > "$app_data/settings.cfg" <<CONFIG
[graphics]
resolution="1920x1080"
preset="native"
vsync=false
fps_limit=$frame_limit
CONFIG
    status=0
    env XDG_CONFIG_HOME="$profile/config" XDG_DATA_HOME="$profile/data" \
        XDG_CACHE_HOME="$profile/cache" XDG_STATE_HOME="$profile/state" \
        timeout 310s godot "${engine[@]}" --script tests/bd056/probe_full.gd -- \
        "$route" "$destination/$route.json" > "$destination/$route.log" 2>&1 || status=$?
    if ((status != 0)); then
        cat "$destination/$route.log" >&2
        exit "$status"
    fi
    if rg -n '^[[:space:]]*(FAIL|ERROR|WARNING|SCRIPT ERROR):' "$destination/$route.log"; then
        exit 1
    fi
    rg 'BD056_FULL_RESULT .*failures=0$' "$destination/$route.log"
    rm -r -- "$profile"
    trap - EXIT
done

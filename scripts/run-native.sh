#!/usr/bin/env bash
# Starts the native Xash3D FWGS Counter-Strike 1.6 client built by
# scripts/build-native.sh. Game data is read from your Steam installation
# through -rodir, so nothing is copied and Steam files are never modified.
#
# Usage:
#   scripts/run-native.sh [STEAM_HALF_LIFE_DIR] [play [MAP] | join [HOST[:PORT]] | menu] [extra engine args...]
#
#   play [MAP]        start a local game on MAP (default de_dust2)
#   join [HOST:PORT]  join a server (default 127.0.0.1:27015, the `make server-run` server)
#   menu              open the main menu (default)
#
# STEAM_HALF_LIFE_DIR can also come from the STEAM_HALF_LIFE environment variable.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
OUT="${CSJS_NATIVE_DIR:-$PROJECT_ROOT/game/dist/native}"

fail() {
  echo "error: $*" >&2
  exit 1
}

steam="${STEAM_HALF_LIFE:-}"
if [ $# -gt 0 ] && [ -d "$1" ]; then
  steam="$1"
  shift
fi
[ -n "$steam" ] || fail "pass the Half-Life directory (the one containing valve and cstrike) or set STEAM_HALF_LIFE."
steam="$(cd -- "$steam" && pwd)"
[ -f "$steam/valve/gfx.wad" ] || fail "$steam/valve/gfx.wad not found; this is not a Half-Life installation."
[ -f "$steam/cstrike/liblist.gam" ] || fail "$steam/cstrike/liblist.gam not found; Counter-Strike 1.6 is missing from that installation."
[ -x "$OUT/xash3d" ] || fail "no native build found at $OUT; run scripts/build-native.sh first."

mode="${1:-menu}"
[ $# -gt 0 ] && shift

args=()
case "$mode" in
  menu)
    ;;
  play)
    map="${1:-de_dust2}"
    [ $# -gt 0 ] && shift
    [[ "$map" =~ ^[a-z0-9_-]+$ ]] || fail "map name must use lowercase letters, numbers, hyphens or underscores."
    [ -f "$steam/cstrike/maps/$map.bsp" ] || fail "map $map.bsp not found in $steam/cstrike/maps."
    shopt -s nullglob
    game_libs=("$OUT"/cstrike/dlls/cs*.so)
    shopt -u nullglob
    [ "${#game_libs[@]}" -gt 0 ] || fail "no game library in $OUT/cstrike/dlls; rebuild with scripts/build-native.sh."
    args=(-dll "${game_libs[0]}" +maxplayers 16 +map "$map")
    ;;
  join)
    address="${1:-127.0.0.1:27015}"
    [ $# -gt 0 ] && shift
    [[ "$address" =~ ^[A-Za-z0-9.:_-]+$ ]] || fail "unexpected characters in the server address."
    args=(+connect "$address")
    ;;
  *)
    fail "unknown mode '$mode'. Use menu, play or join."
    ;;
esac

cd "$OUT"
export LD_LIBRARY_PATH="$OUT${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec ./xash3d -game cstrike -rodir "$steam" "${args[@]}" "$@"

#!/usr/bin/env bash
# Builds the native (non-browser) Xash3D FWGS client, the Counter-Strike 1.6
# client/menu libraries and the ReGameDLL_CS game library for Linux x86_64.
# Everything is built as 32-bit, which is what Steam Counter-Strike 1.6 data
# and the bundled engine expect on x86.
#
# Output: game/dist/native (already ignored by git)
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
ENGINE_SRC="$PROJECT_ROOT/game/engine"
CS16_SRC="$PROJECT_ROOT/game/cs16-client"
DIST="$PROJECT_ROOT/game/dist"
OUT="$DIST/native"
BUILD="$DIST/native-build"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"
# BOTS=ON also builds YaPB and downloads its graphs (needs network access).
BOTS="${BOTS:-OFF}"

fail() {
  echo "error: $*" >&2
  exit 1
}

[ "$(uname -s)" = "Linux" ] || fail "this script targets Linux; on Windows or macOS build game/engine and game/cs16-client by hand (see their READMEs)."
[ "$(uname -m)" = "x86_64" ] || fail "this script expects an x86_64 host with 32-bit multilib support."

for tool in cmake ninja python3 gcc g++ pkg-config; do
  command -v "$tool" >/dev/null 2>&1 || fail "missing tool: $tool"
done

# 32-bit pkg-config path, same approach as server/Dockerfile.
export PKG_CONFIG_LIBDIR="${PKG_CONFIG_LIBDIR:-/usr/lib/i386-linux-gnu/pkgconfig:/usr/lib32/pkgconfig:/usr/share/pkgconfig}"

probe_dir="$(mktemp -d)"
trap 'rm -rf "$probe_dir"' EXIT
printf 'int main(void){return 0;}\n' > "$probe_dir/probe.c"
gcc -m32 "$probe_dir/probe.c" -o "$probe_dir/probe" 2>/dev/null \
  || fail "gcc cannot build 32-bit programs. On Debian/Ubuntu: sudo dpkg --add-architecture i386 && sudo apt-get update && sudo apt-get install gcc-multilib g++-multilib"

for pkg in sdl2 freetype2; do
  pkg-config --exists "$pkg" \
    || fail "32-bit development package for '$pkg' not found via pkg-config (PKG_CONFIG_LIBDIR=$PKG_CONFIG_LIBDIR). On Debian/Ubuntu: sudo apt-get install libsdl2-dev:i386 libfreetype-dev:i386"
done

rm -rf "$OUT"
mkdir -p "$OUT" "$BUILD"

echo "== Xash3D FWGS engine (client, 32-bit) =="
(
  cd "$ENGINE_SRC"
  ./waf configure -T release -4 --out="$BUILD/engine"
  ./waf build -j "$JOBS"
  ./waf install --destdir="$OUT"
)

echo "== Counter-Strike 1.6 client, menu and game library (32-bit) =="
cmake -S "$CS16_SRC" -B "$BUILD/cs16" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_FLAGS=-m32 -DCMAKE_CXX_FLAGS=-m32 -DCMAKE_SHARED_LINKER_FLAGS=-m32 \
  -DBUILD_CLIENT=ON -DBUILD_MAINUI=ON -DBUILD_SERVER=ON -DBUILD_BOTS="$BOTS"
cmake --build "$BUILD/cs16" --parallel "$JOBS"
cmake --install "$BUILD/cs16" --prefix "$OUT"

echo "== Checking the result =="
missing=0
require_file() {
  if [ ! -e "$1" ]; then
    echo "missing: ${1#"$OUT"/}" >&2
    missing=1
  fi
}
require_glob() {
  local description="$1"
  shift
  local match
  for match in "$@"; do
    if [ -e "$match" ]; then
      return 0
    fi
  done
  echo "missing: $description" >&2
  missing=1
}

require_file "$OUT/xash3d"
require_file "$OUT/filesystem_stdio.so"
require_glob "engine library (libxash.so)" "$OUT"/libxash*.so "$OUT"/xash*.so
require_glob "renderer library (ref_gl*.so)" "$OUT"/ref_gl*.so
require_glob "client library under cstrike/cl_dlls" "$OUT"/cstrike/cl_dlls/*.so
require_glob "game library under cstrike/dlls" "$OUT"/cstrike/dlls/*.so

if [ "$missing" -ne 0 ]; then
  echo "Installed files, for comparison:" >&2
  (cd "$OUT" && find . -type f | sort) >&2
  fail "the build finished but the layout is not what scripts/run-native.sh expects; compare the list above."
fi

echo "Native build ready in $OUT"
echo "Next: scripts/run-native.sh /path/to/Steam/steamapps/common/Half-Life"

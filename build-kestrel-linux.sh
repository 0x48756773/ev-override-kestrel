#!/usr/bin/env bash
# Builds the Kestrel engine for Linux from source in one folder: the Linux counterpart of build-kestrel-macos.sh.
# x86_64 only (the Steam Deck's architecture). Steps:
#   1. Check the tools and the engine submodules.
#   2. LuaJIT 2.1, static, built from a copy of submodules/LuaJIT (its Makefile builds in place).
#   3. Kestrel with CMake and Ninja, then the engine tests with CTest.
# Clang is the compiler: Graphite's SIMD code does not compile with GCC (libSIMD/intel/float64.cpp passes
# __m128 where __m128d is wanted, which Clang accepts and GCC rejects), and upstream's Linux CI uses Clang too.
# FreeType, GLFW, GLEW, libpng and OpenAL come from the system (apt), unlike macOS, which builds static copies
# from the submodules. The AppImage packaging (override/package-linux.sh) bundles the shared libraries the
# player loads, so the game itself does not need them installed. Build on the oldest glibc you mean to support:
# a binary built against a newer glibc will not start on an older one (SteamOS 3.x ships glibc 2.37 or newer; Ubuntu
# 22.04's 2.35 is a safe build base, which is what the Linux CI workflow uses).
# Each step logs to <build>/logs. Nothing outside <build> is written: the submodules stay clean.
#
# Usage: ./build-kestrel-linux.sh [--build-dir DIR] [--config Debug|Release] [--clean] [--skip-tests]
#   --build-dir   build folder to create (default KestrelEngine/build-linux)
#   --config      CMake build type (default Debug)
#   --clean       delete the build folder first
#   --skip-tests  build only
set -euo pipefail

workspace="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
engine="$workspace/KestrelEngine"
build="$engine/build-linux"
config=Debug
clean=0
skip_tests=0
while [ $# -gt 0 ]; do
    case "$1" in
        --build-dir) build="$2"; shift 2 ;;
        --config) config="$2"; shift 2 ;;
        --clean) clean=1; shift ;;
        --skip-tests) skip_tests=1; shift ;;
        *) echo "Unknown option $1" >&2; exit 2 ;;
    esac
done
case "$config" in Debug|Release) ;; *) echo "--config must be Debug or Release" >&2; exit 2 ;; esac
mkdir -p "$build"
build="$(cd "$build" && pwd)"
logs="$build/logs"
deps="$build/linux-deps"
started=$SECONDS
jobs="$(nproc 2>/dev/null || echo 4)"

# Runs a step with its output in a log; on failure prints the log's tail and stops.
step() {
    local name="$1"; shift
    local log="$logs/$name.log" t=$SECONDS
    if "$@" > "$log" 2>&1; then
        printf '%-18s ok    %4d s  %s\n' "$name" $((SECONDS - t)) "$log"
    else
        local code=$?
        printf '%-18s exit %d  %4d s  %s\n' "$name" $code $((SECONDS - t)) "$log"
        tail -30 "$log"
        echo "$name failed. See $log" >&2
        exit $code
    fi
}

# --- 1. Prerequisites -----------------------------------------------------------------------------------------------
if [ "$(uname -m)" != x86_64 ]; then
    echo "This script builds for x86_64 only; this machine is $(uname -m)." >&2
    exit 1
fi
# Default to the newest clang/clang++ pair; CC/CXX in the environment win. The two must be the same version: a
# machine can have a clang from one LLVM and a clang++ from another.
if [ -z "${CC:-}" ] || [ -z "${CXX:-}" ]; then
    for v in "" -20 -19 -18 -17 -16 -15 -14; do
        if command -v "clang$v" > /dev/null && command -v "clang++$v" > /dev/null \
            && [ "$("clang$v" -dumpversion)" = "$("clang++$v" -dumpversion)" ]; then
            CC="${CC:-clang$v}"; CXX="${CXX:-clang++$v}"; break
        fi
    done
    CC="${CC:-cc}"; CXX="${CXX:-c++}"
fi
export CC CXX
missing=()
for tool in git make cmake ninja "$CC" "$CXX"; do
    command -v "$tool" > /dev/null || missing+=("$tool")
done
# kdtool needs libclang's headers and library (any LLVM version; sdk/bin/kdtool/CMakeLists.txt searches
# $KESTREL_LLVM_DIR, then /usr/lib/llvm-*, then /usr).
llvm_dir="${KESTREL_LLVM_DIR:-}"
if [ -z "$llvm_dir" ]; then
    for d in $(ls -d /usr/lib/llvm-* 2>/dev/null | sort -V -r) /usr; do
        if [ -f "$d/include/clang-c/Index.h" ]; then llvm_dir="$d"; break; fi
    done
fi
[ -n "$llvm_dir" ] && [ -f "$llvm_dir/include/clang-c/Index.h" ] || missing+=("libclang headers (libclang-*-dev)")
# System libraries the engine's CMake looks for with find_package / plain -l names.
for header in GL/glew.h GLFW/glfw3.h AL/al.h freetype2/freetype/freetype.h png.h fontconfig/fontconfig.h zlib.h; do
    found=0
    for inc in /usr/include /usr/local/include; do [ -f "$inc/$header" ] && found=1; done
    [ $found -eq 1 ] || missing+=("$header")
done
if [ ${#missing[@]} -gt 0 ]; then
    printf 'Missing: %s\n' "${missing[*]}" >&2
    echo 'On Debian/Ubuntu: sudo apt-get install -y --no-install-recommends build-essential clang cmake ninja-build' >&2
    echo '  libglew-dev libglfw3-dev libopenal-dev libgl1-mesa-dev libfreetype-dev libpng-dev libbz2-dev' >&2
    echo '  libfontconfig-dev zlib1g-dev libclang-dev' >&2
    echo '  libxrandr-dev libxinerama-dev libxcursor-dev libxi-dev libxkbcommon-dev libwayland-dev wayland-protocols' >&2
    exit 1
fi
absent=()
for f in glfw/CMakeLists.txt LuaJIT/src/Makefile graphite/CMakeLists.txt imgui/imgui.h \
         lua_bridge/Source/LuaBridge/LuaBridge.h glm/glm/glm.hpp freetype/CMakeLists.txt minimp3/minimp3.h png/CMakeLists.txt; do
    [ -e "$engine/submodules/$f" ] || absent+=("$f")
done
if [ ${#absent[@]} -gt 0 ]; then
    echo "Missing engine submodules (${absent[*]}). Run engine-patches/apply.sh, or:" >&2
    echo "  git -C '$engine' submodule update --init --recursive" >&2
    exit 1
fi

if [ $clean -eq 1 ]; then
    [ "$build" = "$engine/build" ] && { echo 'Refusing to clean the development build folder.' >&2; exit 1; }
    find "$build" -mindepth 1 -delete
fi
mkdir -p "$logs" "$deps/lib"
# CMake 4 no longer configures projects that declare compatibility with CMake older than 3.5, as some submodules do.
export CMAKE_POLICY_VERSION_MINIMUM=3.10

echo "Kestrel $config build in $build"
echo "  compiler: $($CXX --version | head -1)"
echo "  cmake:    $(cmake --version | head -1)"
echo "  glibc:    $(ldd --version | head -1)"
echo "  libclang: $llvm_dir"
if git -C "$engine" rev-parse --short HEAD > /dev/null 2>&1; then
    echo "  engine:   $(git -C "$engine" rev-parse --short HEAD), $(git -C "$engine" status --porcelain --ignore-submodules=all | wc -l | tr -d ' ') local changes"
fi

# --- 2. LuaJIT ------------------------------------------------------------------------------------------------------
# Built from a copy: its Makefile writes into its source tree. The copy keeps .relver, which its version step
# reads when there is no .git.
if [ ! -f "$deps/lib/libluajit.a" ]; then
    rm -rf "$build/luajit" && cp -a "$engine/submodules/LuaJIT" "$build/luajit"
    step luajit make -C "$build/luajit" -j"$jobs" BUILDMODE=static
    cp "$build/luajit/src/libluajit.a" "$deps/lib/libluajit.a"
fi

# --- 3. Kestrel -----------------------------------------------------------------------------------------------------
step kestrel-configure cmake -S "$engine" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE="$config" \
    "-DKESTREL_LUAJIT_LIB_DIR=$deps/lib" "-DKESTREL_VENDOR_LIB_DIR=$deps/lib" "-DKESTREL_LLVM_DIR=$llvm_dir"
step kestrel-build cmake --build "$build" -j"$jobs"
if [ $skip_tests -eq 0 ]; then
    step kestrel-tests ctest --test-dir "$build" -j"$jobs" --output-on-failure
    grep 'tests passed' "$logs/kestrel-tests.log" | sed 's/^/  /' || true
fi
for exe in kestrel kdl kdtool; do
    [ -f "$build/$exe" ] && printf '  %s: %s\n' "$exe" "$(du -h "$build/$exe" | cut -f1)"
done
printf 'Done in %d min %d s.\n' $(((SECONDS - started) / 60)) $(((SECONDS - started) % 60))

#!/usr/bin/env bash
# Builds the Kestrel engine for macOS from source in one folder: the macOS counterpart of build-kestrel.ps1.
# Apple Silicon (arm64) only: upstream Kestrel builds universal binaries, but no Intel slices are built here. Steps:
#   1. Check the tools (Xcode or the Command Line Tools, CMake, Ninja, Homebrew's llvm@15) and the engine submodules.
#   2. FreeType, GLFW and libpng, static, from the engine's submodules, into <build>/macos-deps/lib.
#   3. LuaJIT 2.1, static, built from a copy of submodules/LuaJIT (its Makefile builds in place), into the same folder.
#   4. Kestrel with CMake and Ninja, then the engine tests with CTest.
# Each step logs to <build>/logs. Nothing outside <build> is written: the submodules stay clean.
#
# Usage: ./build-kestrel-macos.sh [--build-dir DIR] [--config Debug|Release] [--clean] [--skip-tests]
#   --build-dir   build folder to create (default KestrelEngine/build-macos)
#   --config      CMake build type (default Debug)
#   --clean       delete the build folder first
#   --skip-tests  build only
set -euo pipefail

workspace="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
engine="$workspace/KestrelEngine"
build="$engine/build-macos"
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
deps="$build/macos-deps"
started=$SECONDS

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
missing=()
for tool in git xcrun make cmake ninja brew; do
    command -v $tool > /dev/null || missing+=("$tool")
done
if [ ${#missing[@]} -eq 0 ]; then
    xcrun --find clang > /dev/null 2>&1 || missing+=("Xcode or the Command Line Tools (xcode-select --install)")
    [ -f "$(brew --prefix llvm@15)/include/clang-c/Index.h" ] || missing+=("llvm@15 (kdtool's libclang headers)")
fi
if [ ${#missing[@]} -gt 0 ]; then
    printf 'Missing: %s\n' "${missing[*]}" >&2
    echo 'Install the Command Line Tools with: xcode-select --install' >&2
    echo 'Install the rest with:                brew install cmake ninja llvm@15' >&2
    exit 1
fi
absent=()
for f in glfw/CMakeLists.txt LuaJIT/src/Makefile graphite/CMakeLists.txt imgui/imgui.h \
         lua_bridge/Source/LuaBridge/LuaBridge.h glm/glm/glm.hpp freetype/CMakeLists.txt minimp3/minimp3.h png/CMakeLists.txt; do
    [ -e "$engine/submodules/$f" ] || absent+=("$f")
done
if [ ${#absent[@]} -gt 0 ]; then
    echo "Missing engine submodules (${absent[*]}). Run: git -C '$engine' submodule update --init --recursive" >&2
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
echo "  clang: $(clang --version | head -1)"
echo "  sdk:   $(xcrun --show-sdk-path)"
echo "  cmake: $(cmake --version | head -1)"
echo "  engine: $(git -C "$engine" rev-parse --short HEAD), $(git -C "$engine" status --porcelain | wc -l | tr -d ' ') local changes"

# Copies a submodule's committed tree into a folder, for builds that write into their source. git archive also fills
# in LuaJIT's .relver, which its version step reads when there is no .git.
export_submodule() {
    rm -rf "$2" && mkdir -p "$2"
    git -C "$engine/submodules/$1" archive --format=tar HEAD | tar -xf - -C "$2"
}

# Apple Silicon only: no Intel slices are built. The deployment target is 11.0, the first macOS for Apple Silicon,
# as in support/scripts/compile-library-macos.sh.
arch=arm64
target=11.0
if [ "$(uname -m)" != arm64 ]; then
    echo "This script builds for Apple Silicon only; this Mac is $(uname -m)." >&2
    exit 1
fi

# Builds a CMake library for arm64 and copies the static library into the dependency folder.
#   cmake_library <name> <source> <library inside the build> <output name> [extra cmake arguments...]
cmake_library() {
    local name="$1" source="$2" built="$3" output="$4"; shift 4
    [ -f "$deps/lib/$output" ] && return 0
    step "$name-configure" cmake -S "$source" -B "$build/$name-$arch" -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_OSX_ARCHITECTURES=$arch -DCMAKE_OSX_DEPLOYMENT_TARGET=$target -DBUILD_SHARED_LIBS=OFF "$@"
    step "$name-build" cmake --build "$build/$name-$arch"
    cp "$build/$name-$arch/$built" "$deps/lib/$output"
}

# --- 2. FreeType, GLFW, libpng --------------------------------------------------------------------------------------
cmake_library freetype "$engine/submodules/freetype" libfreetype.a libfreetype.a \
    -DFT_DISABLE_BROTLI=TRUE -DFT_DISABLE_HARFBUZZ=TRUE
cmake_library glfw "$engine/submodules/glfw" src/libglfw3.a libglfw.a \
    -DGLFW_BUILD_DOCS=OFF -DGLFW_BUILD_EXAMPLES=OFF -DGLFW_BUILD_TESTS=OFF
if [ ! -f "$deps/lib/libpng.a" ]; then
    # Upstream's libpng.macos.patch is applied to a copy, not to the submodule. Not with git apply: the copy is inside
    # the engine's working tree, where git apply would take its paths as the engine's and skip them all.
    export_submodule png "$build/png-source"
    step png-patch patch -p1 -d "$build/png-source" -i "$engine/support/patches/libpng.macos.patch"
    # libpng 1.6's pngpriv.h includes the classic Mac OS <fp.h> whenever TARGET_OS_MAC is defined, which current
    # SDKs define and which no SDK ships. Including <math.h> first defines the guard that makes it skip <fp.h>.
    export CFLAGS="-include math.h"
    cmake_library png "$build/png-source" libpng16.a libpng.a -DPNG_SHARED=OFF -DPNG_TESTS=OFF -DPNG_ARM_NEON=off
    unset CFLAGS
fi
# The engine includes png.h (F12 screenshots). pnglibconf.h is generated by libpng's build.
mkdir -p "$deps/include"
cp "$build/png-source/png.h" "$build/png-source/pngconf.h" "$build/png-$arch/pnglibconf.h" "$deps/include/"

# --- 3. LuaJIT ------------------------------------------------------------------------------------------------------
if [ ! -f "$deps/lib/libluajit.a" ]; then
    export_submodule LuaJIT "$build/luajit-$arch"
    step luajit env MACOSX_DEPLOYMENT_TARGET=$target make -C "$build/luajit-$arch" -j8 \
        BUILDMODE=static HOST_CC=clang TARGET_CC="clang -arch $arch" TARGET_STCC="clang -arch $arch" TARGET_LD="clang -arch $arch"
    cp "$build/luajit-$arch/src/libluajit.a" "$deps/lib/libluajit.a"
fi

# --- 4. Kestrel -----------------------------------------------------------------------------------------------------
step kestrel-configure cmake -S "$engine" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=$config -DCMAKE_OSX_DEPLOYMENT_TARGET=$target "-DKESTREL_VENDOR_LIB_DIR=$deps/lib" \
    -DKESTREL_OSX_ARCHITECTURES=$arch "-DCMAKE_CXX_STANDARD_INCLUDE_DIRECTORIES=$deps/include"
# -k 0: go on past an error, so one run lists them all.
step kestrel-build cmake --build "$build" -- -k 0
if [ $skip_tests -eq 0 ]; then
    step kestrel-tests ctest --test-dir "$build" -j8 --output-on-failure
    grep 'tests passed' "$logs/kestrel-tests.log" | sed 's/^/  /'
fi
for exe in Kestrel.app/Contents/MacOS/Kestrel kdl kdtool; do
    printf '  %s: %s, %s\n' "$exe" "$(du -h "$build/$exe" | cut -f1)" "$(xcrun lipo -archs "$build/$exe")"
done
printf 'Done in %d min %d s.\n' $(((SECONDS - started) / 60)) $(((SECONDS - started) % 60))

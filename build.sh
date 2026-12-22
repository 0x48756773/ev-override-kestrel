#!/usr/bin/env bash
# Builds EV Override for Linux (an AppImage) or macOS (an app): sets up the engine, compiles it and packs the game.
# Run it again after changing something: only what changed is compiled again. The result is in build/package.
#
# Usage: bash build.sh [--no-hd] [--test]
#   --no-hd   leave out the HD pictures
#   --test    also run the engine's own tests
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
test=0
pack=(--smoke)
while [ $# -gt 0 ]; do
    case "$1" in
        --no-hd) pack+=(--no-hd) ;;
        --test) test=1 ;;
        *) echo "Unknown option $1" >&2; exit 2 ;;
    esac
    shift
done
case "$(uname -s)" in
    Linux) system=linux; release="$root/KestrelEngine/build-linux" ;;
    Darwin) system=macos; release="$root/KestrelEngine/build-release" ;;
    *) echo "Use build.ps1 on Windows." >&2; exit 1 ;;
esac

# 1. The engine: the pinned Kestrel, with this port's changes. The marker is written last, so a download that was cut
# short is noticed, and names the changes it was set up with, so an update that brings new ones is noticed too.
ready="$root/KestrelEngine/.ev-override-ready"
changes="$(cat "$root"/engine-patches/{BASE.txt,kestrel-engine.patch,graphite.patch} | git hash-object --stdin)"
if [ -f "$ready" ] && [ "$(cat "$ready")" != "$changes" ]; then
    echo "The engine has changed since you last built. Delete the KestrelEngine folder and run this again." >&2
    exit 1
fi
if [ ! -f "$ready" ]; then
    if [ -d "$root/KestrelEngine" ]; then
        echo "KestrelEngine is there but was not finished. Delete that folder and run this again." >&2
        exit 1
    fi
    bash "$root/engine-patches/apply.sh"
    echo "$changes" > "$ready"
fi
options=(--config Release --build-dir "$release")
[ $test -eq 1 ] || options+=(--skip-tests)
bash "$root/build-kestrel-$system.sh" "${options[@]}"

# 2. The original game's data.
data="$root/build/override"
mkdir -p "$data/installed"
cp "$root"/game-data/*.rsrc "$data/installed/"
cp "$root/game-data/override_layouts.lua" "$data/"
cat > "$data/override_layouts.kdl" <<EOF
component<LuaScript, #2> overrideLayouts {
    files ("$data") { "override_layouts.lua" -> "Generated Override layouts"; };
};
EOF

# 3. The game. Plug-ins are packed only if there is a prepared plugins-rsrc folder.
[ -f "$root/plugins-rsrc/plugin_manifest.json" ] || pack+=(--no-plugins)
bash "$root/override/package-$system.sh" --build "$release" "${pack[@]}"
echo "Done. The game is in $root/build/package."

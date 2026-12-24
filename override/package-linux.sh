#!/usr/bin/env bash
# WP6.5: the Linux AppImage, the counterpart of package.ps1 (Windows zip). Assembles an AppDir that runs on
# its own (kestrel, the shared libraries it loads, the compiled core, the Override scenario and the bundled
# fonts) and packs it as an AppImage with appimagetool. The Steam Deck is the target: SteamOS's root
# filesystem is read-only, so a self-contained AppImage in the home folder is the install. Saves and Mods
# cannot live inside the AppImage (it mounts read-only), so AppRun works from
# ${XDG_DATA_HOME:-~/.local/share}/EVOverride and creates Saves/ and Mods/ there on first run.
#
# The original game data is not in git (finish-plan rule 9): a full package needs build/override from
# run.sh's extraction step, exactly as package.ps1 does. Without it, --engine-only packs just the engine,
# the fonts and the launcher, which is what CI and a data-less checkout can check.
#
# Usage: override/package-linux.sh [--build DIR] [--output-root DIR] [--hd-folder DIR] [--no-hd] [--plugin-folder DIR]
#        [--no-plugins] [--engine-only] [--smoke]
#   --build        Kestrel build folder (default KestrelEngine/build-linux)
#   --output-root  output folder (default build); the AppImage lands in <output>/package/
#   --hd-folder    HD pictures (default upscale), put in ready-packed; without them the script stops
#   --no-hd        leave the HD pictures out
#   --plugin-folder  third-party plug-ins (default plugins-rsrc), put in Plug-ins, all off; --no-plugins leaves them out
#   --engine-only  pack without the game data (no override-core.rsrc, no scenario)
#   --smoke        after packing, run the AppImage's data check in both settings (needs the game data),
#                  or, with --engine-only, check that every bundled library resolves
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(dirname "$here")"
build="$root/KestrelEngine/build-linux"
output_root="$root/build"
engine_only=0
smoke=0
hd_folder="$root/upscale"
no_hd=0
plugin_folder="$root/plugins-rsrc"
no_plugins=0
while [ $# -gt 0 ]; do
    case "$1" in
        --build) build="$2"; shift 2 ;;
        --output-root) output_root="$2"; shift 2 ;;
        --engine-only) engine_only=1; shift ;;
        --smoke) smoke=1; shift ;;
        --hd-folder) hd_folder="$2"; shift 2 ;;
        --no-hd) no_hd=1; shift ;;
        --plugin-folder) plugin_folder="$2"; shift 2 ;;
        --no-plugins) no_plugins=1; shift ;;
        *) echo "Unknown option $1" >&2; exit 2 ;;
    esac
done
fail() { echo "Error: $*" >&2; exit 1; }

kestrel="$build/kestrel"
kdl="$build/kdl"
[ -x "$kestrel" ] || fail "no kestrel in $build. Run ./build-kestrel-linux.sh --config Release first."
[ -x "$kdl" ] || fail "no kdl in $build. Run ./build-kestrel-linux.sh --config Release first."

data="$output_root/override"
layouts="$data/override_layouts.kdl"
if [ $engine_only -eq 0 ]; then
    if [ $no_hd -eq 0 ] && ! compgen -G "$hd_folder/PICT-*.png" > /dev/null; then
        fail "no HD pictures (PICT-<id>.png) in $hd_folder. Name their folder with --hd-folder, or use --no-hd."
    fi
    if [ $no_plugins -eq 0 ] && [ ! -f "$plugin_folder/plugin_manifest.json" ]; then
        fail "no plugin_manifest.json in $plugin_folder. Name the plug-ins' folder with --plugin-folder, or use --no-plugins."
    fi
    [ -f "$layouts" ] || fail "no $layouts. Prepare the original game's data first, as README.md describes, or use --engine-only."
    for fork in "EV Override" "Override Data 1" "Override Data 2" "Override Graphics" \
                "Override Music" "Override Sounds" "Override Titles"; do
        [ -f "$data/installed/$fork.rsrc" ] || fail "missing $data/installed/$fork.rsrc"
    done
fi

stamp="$(date +%Y-%m-%d)"
packages="$output_root/package"
appdir="$packages/EVOverride.AppDir"
if [ $engine_only -eq 1 ]; then
    image="$packages/EV-Override-Linux-engine-only-$stamp-x86_64.AppImage"
else
    image="$packages/EV-Override-Linux-$stamp-x86_64.AppImage"
fi
rm -rf "$appdir"
mkdir -p "$appdir/usr/bin" "$appdir/usr/lib" "$appdir/usr/share/ev-override/Fonts"

cp "$kestrel" "$appdir/usr/bin/kestrel"
# The program must not show whose computer it was built on.
if LC_ALL=C grep -aqF "$HOME/" "$kestrel"; then fail "$kestrel names your home folder, $HOME"; fi
cp "$root/LICENSE" "$appdir/usr/share/ev-override/LICENSE.txt"
cp "$here/licences/THIRD-PARTY-NOTICES.txt" "$appdir/usr/share/ev-override/"
# WP6.26: the game's own fonts and their licences (override/fonts/README.md), as in the Windows zip.
for f in "$here"/fonts/*; do
    [ "$(basename "$f")" = README.md ] || cp "$f" "$appdir/usr/share/ev-override/Fonts/"
done

if [ $engine_only -eq 0 ]; then
    scenario="$appdir/usr/share/ev-override/Scenarios/Override.scenario"
    mkdir -p "$scenario"
    for fork in "EV Override" "Override Data 1" "Override Data 2" "Override Graphics" \
                "Override Music" "Override Sounds" "Override Titles"; do
        cp "$data/installed/$fork.rsrc" "$scenario/"
    done
    (cd "$here" && "$kdl" -f extended -o "$scenario/package.rsrc" package.kdlproj) \
        || fail "scenario package compilation failed"
    # WP6.38: the side panel's typeface, from the game's data.
    python3 -I -X utf8 "$here/panel_font.py" "$scenario/EV Override.rsrc" "$appdir/usr/share/ev-override/Fonts" \
        || fail "copying the panel's font failed"
    if [ $no_hd -eq 0 ]; then
        python3 -I -X utf8 "$here/hd_pack.py" pack "$hd_folder" "$scenario/Override Graphics.rsrc" \
            "$scenario/Override HD.rsrc" --cache "$output_root/hd-cache" || fail "HD picture packing failed"
    fi
    plugin_count=0
    if [ $no_plugins -eq 0 ]; then
        bundle="$(python3 -I -X utf8 "$here/plugin_bundle.py" "$plugin_folder" "$appdir/usr/share/ev-override/Plug-ins")" \
            || fail "gathering the plug-ins failed: $bundle"
        echo "$bundle"
        plugin_count="$(echo "$bundle" | sed -n 's/^PLUGIN_BUNDLE_OK \([0-9]*\) .*/\1/p')"
    fi
    # The layouts file names the folder it was generated in, which is wrong once build/override has been copied from
    # another computer. Compile a copy that names the folder it is in now.
    local_layouts="$packages/override_layouts.kdl"
    data_escaped="$(printf '%s' "$(cd "$data" && pwd)" | sed 's/[&|\\]/\\&/g')"
    sed "s|^\( *files (\)\"[^\"]*\"|\1\"$data_escaped\"|" "$layouts" > "$local_layouts"
    (cd "$here" && "$kdl" -f classic -o "$appdir/usr/share/ev-override/override-core.rsrc" \
        project.kdlproj "$local_layouts") || fail "game core compilation failed"
fi

# Bundle the shared libraries kestrel loads, found with ldd so the list follows the engine's dependencies,
# as package.ps1 does with the MinGW DLLs. The exclusions are the AppImage project's excludelist in short:
# glibc and the graphics/input stack must come from the host (SteamOS provides them, and a bundled libGL or
# libX11 breaks more than it fixes). So must libstdc++ and libgcc_s: the host's graphics driver loads into the
# same process and needs its own, newer version. With Ubuntu 22.04's copy bundled, Mesa could not load on 24.04
# and no window opened ("GLX: No GLXFBConfigs returned"). Build on the oldest system to support, and every host
# new enough for the game's glibc has a new enough libstdc++. Everything else the game needs travels with it.
excluded='^(ld-linux|libc|libm|libdl|libpthread|librt|libresolv|libutil|libGL|libEGL|libGLX|libGLdispatch|libOpenGL|libX11|libXext|libXrandr|libXinerama|libXcursor|libXi|libXfixes|libxcb|libXau|libXdmcp|libwayland|libxkbcommon|libdrm|libgbm|libasound|libpulse|libpipewire|libsystemd|libudev|libdbus|libstdc\+\+|libgcc_s)(\.|-)'
bundled=0
while read -r name arrow path rest; do
    [ "$arrow" = "=>" ] || continue
    [ -f "$path" ] || continue
    if echo "$name" | grep -Eq "$excluded"; then continue; fi
    cp -L "$path" "$appdir/usr/lib/$name"
    bundled=$((bundled + 1))
done <<EOF
$(ldd "$kestrel")
EOF
for f in "$appdir"/usr/lib/libstdc++* "$appdir"/usr/lib/libgcc_s*; do
    [ ! -e "$f" ] || fail "$(basename "$f") must come from the host, not the AppImage"
done
[ $bundled -gt 0 ] || fail "ldd found no libraries to bundle for $kestrel"

# Icon: the player's icon, until the game has one of its own (WP6.5a left that open too).
icon="$root/KestrelEngine/sdk/bin/player/icon.png"
[ -f "$icon" ] && cp "$icon" "$appdir/ev-override.png"

cat > "$appdir/ev-override.desktop" <<'EOF'
[Desktop Entry]
Name=EV Override
Exec=kestrel
Icon=ev-override
Type=Application
Categories=Game;
Comment=Escape Velocity Override on the Kestrel engine
EOF

cat > "$appdir/AppRun" <<'EOF'
#!/usr/bin/env bash
# The AppImage mounts read-only, so pilots, preferences and Mods live in the user's data folder.
# The game saves into ./Saves under its working directory, as in the Windows zip.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
data_home="${XDG_DATA_HOME:-$HOME/.local/share}/EVOverride"
mkdir -p "$data_home/Saves" "$data_home/Mods"
cd "$data_home"
# The system's own programs (the file manager) get the player's value back: open_folder.cpp.
export EVO_HOST_LD_LIBRARY_PATH="${LD_LIBRARY_PATH:-}"
export LD_LIBRARY_PATH="$here/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
share="$here/usr/share/ev-override"
if [ -f "$share/override-core.rsrc" ]; then
    exec "$here/usr/bin/kestrel" --game "$share/override-core.rsrc" \
        --scenarios "$share/Scenarios" --mods "$data_home/Mods" --fonts "$share/Fonts" "$@"
else
    echo "This AppImage was packed without the game data (--engine-only); there is no game to start." >&2
    exec "$here/usr/bin/kestrel" "$@"
fi
EOF
chmod +x "$appdir/AppRun"

# appimagetool: use one on PATH, else download the continuous build into the package folder.
tool="$(command -v appimagetool || true)"
if [ -z "$tool" ]; then
    tool="$packages/appimagetool-x86_64.AppImage"
    if [ ! -x "$tool" ]; then
        echo "Downloading appimagetool..."
        curl -fsSL -o "$tool" \
            https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage \
            || fail "could not download appimagetool"
        chmod +x "$tool"
    fi
fi
# --appimage-extract-and-run: no FUSE needed to pack. SteamOS ships FUSE 2, so the result mounts there;
# on a desktop without libfuse2, run it with the same flag.
chmod -R a+rX "$appdir"
ARCH=x86_64 "$tool" --appimage-extract-and-run "$appdir" "$image" > "$packages/appimagetool.log" 2>&1 \
    || { tail -20 "$packages/appimagetool.log"; fail "appimagetool failed"; }
size="$(du -h "$image" | cut -f1)"
echo "PACKAGE_OK $image ($size, $bundled bundled libraries)"

if [ $smoke -eq 1 ]; then
    if [ $engine_only -eq 1 ]; then
        # No game data: check the packed binary's libraries all resolve inside the AppDir.
        missing="$(LD_LIBRARY_PATH="$appdir/usr/lib" ldd "$appdir/usr/bin/kestrel" | grep 'not found' || true)"
        [ -z "$missing" ] || fail "unresolved libraries in the AppDir: $missing"
        echo "PACKAGE_SMOKE_OK engine-only every library resolves inside the AppDir"
    else
        # As package.ps1 -Smoke: load all the data in both settings and check the plug-in line.
        runs="original fixed"
        [ $no_plugins -eq 1 ] || runs="$runs plugin"
        for mode in $runs; do
            plugin="" setting=$mode line='loaded= shield=1500 padded=false'
            if [ $mode = plugin ]; then
                plugin='Dread Not the Dreadnought.rsrc' setting=fixed line="loaded=$plugin shield=2 padded=true"
            fi
            out="$(EVO_BEHAVIOUR_MODE=$setting EVO_PLUGIN_CHECK=1 EVO_DISPLAY=windowed EVO_PLUGINS="$plugin" \
                   ALSOFT_DRIVERS=null timeout 60 "$image" --appimage-extract-and-run 2>&1)" \
                || fail "the packaged game failed in $mode: $out"
            echo "$out" | grep -Fxq "PLUGIN_CHECK_OK $line" \
                || fail "the packaged game failed in $mode: $out"
            hd=true; [ $no_hd -eq 0 ] || hd=false
            echo "$out" | grep -q "^PLUGIN_CHECK_HD $hd\$" || fail "the packaged game's HD pictures are wrong in $mode: $out"
            echo "$out" | grep -Fxq "PLUGIN_BUNDLE_CHECK_OK $plugin_count" \
                || fail "the packaged game's plug-ins are wrong in $mode: $out"
            echo "PACKAGE_SMOKE_OK $mode the AppImage loaded all its data"
        done
    fi
fi

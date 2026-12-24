#!/usr/bin/env bash
# WP6.5: the macOS app, the counterpart of package.ps1 (Windows zip) and package-linux.sh (AppImage). Assembles
# "EV Override.app" (Apple Silicon, as build-kestrel-macos.sh builds): a launcher, the engine, the bundled fonts and,
# with the game data, the compiled core and the Override scenario. Signs it ad hoc and zips it with a Read Me.
# Pilots, preferences and Mods live in ~/Library/Application Support/EVOverride (override/macos/launcher.c).
#
# The original game data is not in git (finish-plan rule 9): a full package needs build/override from run.sh's
# extraction step. --engine-only packs without it, which is what CI does. That app reads the data from
# ~/Library/Application Support/EVOverride/Game Data: override-core.rsrc and Scenarios, which are the same files as in
# the Windows zip.
#
# Usage: override/package-macos.sh [--build DIR] [--output-root DIR] [--hd-folder DIR] [--no-hd] [--plugin-folder DIR]
#        [--no-plugins] [--engine-only] [--smoke]
#   --build        Kestrel build folder (default KestrelEngine/build-release, as run.sh)
#   --output-root  output folder (default build); the zip lands in <output>/package/
#   --hd-folder    HD pictures (default upscale), put in ready-packed; without them the script stops
#   --no-hd        leave the HD pictures out
#   --plugin-folder  third-party plug-ins (default plugins-rsrc), put in Plug-ins, all off; --no-plugins leaves them out
#   --engine-only  pack without the game data
#   --smoke        unzip the package elsewhere and run it: the game's data check in both settings, or, with
#                  --engine-only, a small test game (override/macos/smoke), started directly and as Finder starts it
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(dirname "$here")"
build="$root/KestrelEngine/build-release"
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
[ "$(uname -s)" = Darwin ] || fail "this script needs macOS (clang, codesign, iconutil and ditto)"

kestrel="$build/Kestrel.app/Contents/MacOS/Kestrel"
kdl="$build/kdl"
[ -x "$kestrel" ] && [ -x "$kdl" ] ||
    fail "no Kestrel.app and kdl in $build. Run ./build-kestrel-macos.sh --config Release --build-dir '$build' first."
build="$(cd "$build" && pwd)"
kestrel="$build/Kestrel.app/Contents/MacOS/Kestrel"
kdl="$build/kdl"
mkdir -p "$output_root"
output_root="$(cd "$output_root" && pwd)"

forks=("EV Override" "Override Data 1" "Override Data 2" "Override Graphics" "Override Music" "Override Sounds"
       "Override Titles")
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
    for fork in "${forks[@]}"; do
        [ -f "$data/installed/$fork.rsrc" ] || fail "missing $data/installed/$fork.rsrc"
    done
fi

stamp="$(date +%Y-%m-%d)"
packages="$output_root/package"
folder="$packages/EV Override"
app="$folder/EV Override.app"
kind=macOS
[ $engine_only -eq 1 ] && kind=macOS-engine-only
zip="$packages/EV-Override-$kind-$stamp-arm64.zip"
rm -rf "$folder"
resources="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$resources/Fonts"

# The app: launcher, engine, Info.plist, icon, fonts.
cp "$kestrel" "$app/Contents/MacOS/Kestrel"
xcrun clang -arch arm64 -mmacosx-version-min=11.0 -O2 -Wall -Wextra -Werror \
    -o "$app/Contents/MacOS/EV Override" "$here/macos/launcher.c" || fail "the launcher did not compile"
sed "s/@VERSION@/$(date +%Y.%m.%d)/g" "$here/macos/Info.plist.in" > "$app/Contents/Info.plist"
plutil -lint -s "$app/Contents/Info.plist" || fail "Info.plist is not valid"
# WP6.26: the game's own fonts and their licences (override/fonts/README.md), as in the other packages.
for f in "$here"/fonts/*; do
    [ "$(basename "$f")" = README.md ] || cp "$f" "$resources/Fonts/"
done
# The engine player's icon, until the game has one of its own (as in the AppImage).
cp "$root/LICENSE" "$resources/LICENSE.txt"
cp "$here/licences/THIRD-PARTY-NOTICES.txt" "$resources/"
iconset="$packages/AppIcon.iconset"
rm -rf "$iconset" && mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    sips -z $size $size "$root/KestrelEngine/sdk/bin/player/icon.png" --out "$iconset/icon_${size}x${size}.png" > /dev/null
    sips -z $((size * 2)) $((size * 2)) "$root/KestrelEngine/sdk/bin/player/icon.png" \
        --out "$iconset/icon_${size}x${size}@2x.png" > /dev/null
done
iconutil -c icns -o "$resources/AppIcon.icns" "$iconset" || fail "the icon could not be made"
rm -rf "$iconset"

if [ $engine_only -eq 0 ]; then
    scenario="$resources/Scenarios/Override.scenario"
    mkdir -p "$scenario"
    for fork in "${forks[@]}"; do cp "$data/installed/$fork.rsrc" "$scenario/"; done
    (cd "$here" && "$kdl" -f extended -o "$scenario/package.rsrc" package.kdlproj) \
        || fail "scenario package compilation failed"
    # WP6.38: the side panel's typeface, from the game's data.
    python3 -I -X utf8 "$here/panel_font.py" "$scenario/EV Override.rsrc" "$resources/Fonts" \
        || fail "copying the panel's font failed"
    if [ $no_hd -eq 0 ]; then
        python3 -I -X utf8 "$here/hd_pack.py" pack "$hd_folder" "$scenario/Override Graphics.rsrc" \
            "$scenario/Override HD.rsrc" --cache "$output_root/hd-cache" || fail "HD picture packing failed"
    fi
    plugin_count=0
    if [ $no_plugins -eq 0 ]; then
        bundle="$(python3 -I -X utf8 "$here/plugin_bundle.py" "$plugin_folder" "$resources/Plug-ins")" \
            || fail "gathering the plug-ins failed: $bundle"
        echo "$bundle"
        plugin_count="$(echo "$bundle" | sed -n 's/^PLUGIN_BUNDLE_OK \([0-9]*\) .*/\1/p')"
    fi
    # The layouts file names the folder it was generated in, which is wrong once build/override has been copied from
    # another computer. Compile a copy that names the folder it is in now.
    local_layouts="$packages/override_layouts.kdl"
    data_escaped="$(printf '%s' "$(cd "$data" && pwd)" | sed 's/[&|\\]/\\&/g')"
    sed "s|^\( *files (\)\"[^\"]*\"|\1\"$data_escaped\"|" "$layouts" > "$local_layouts"
    (cd "$here" && "$kdl" -f classic -o "$resources/override-core.rsrc" project.kdlproj "$local_layouts") \
        || fail "game core compilation failed"
fi

# The engine is linked with a search path in the build folder, which it does not need: it would show whose computer it was
# built on. Nothing else may name the home folder either.
otool -l "$app/Contents/MacOS/Kestrel" | sed -n '/LC_RPATH/,/path /s/^ *path \(.*\) (offset [0-9]*)$/\1/p' | while IFS= read -r path; do
    install_name_tool -delete_rpath "$path" "$app/Contents/MacOS/Kestrel" 2> /dev/null || fail "could not remove the search path $path"
done
for program in "$app/Contents/MacOS/Kestrel" "$app/Contents/MacOS/EV Override"; do
    if LC_ALL=C grep -aqF "$HOME/" "$program"; then fail "$program names your home folder, $HOME"; fi
done

# Self-contained: everything it loads must come with macOS, and run on macOS 11, the first for Apple Silicon.
for program in "$app/Contents/MacOS/Kestrel" "$app/Contents/MacOS/EV Override"; do
    [ "$(lipo -archs "$program")" = arm64 ] || fail "$program is not arm64 alone: $(lipo -archs "$program")"
    foreign="$(otool -L "$program" | tail -n +2 | awk '{ print $1 }' | grep -Ev '^(/usr/lib/|/System/Library/)' || true)"
    [ -z "$foreign" ] || fail "$program needs libraries that macOS does not have: $foreign"
    least="$(xcrun vtool -show-build "$program" | awk '$1 == "minos" { print $2 }')"
    [ "$least" = 11.0 ] || fail "$program needs macOS $least, not 11.0"
done

# Apple Silicon runs only signed programs. Ad hoc (-): there is no Apple developer account, so macOS asks the player
# the first time (see the Read Me). Inside out: the engine, then the app around it.
codesign --force --sign - "$app/Contents/MacOS/Kestrel" 2> /dev/null || fail "signing the engine failed"
codesign --force --sign - "$app" 2> /dev/null || fail "signing the app failed"
codesign --verify --deep --strict "$app" || fail "the app's signature does not verify"

{
    cat <<'EOF'
Escape Velocity Override on the Kestrel engine

This app needs a Mac with Apple Silicon (M1 or later) and macOS 11 or later.

INSTALL
Drag EV Override to your Applications folder.

THE FIRST TIME YOU OPEN IT
The app isn't registered with Apple, so macOS stops it once.
- macOS 15 or later: open it and close the warning. Then open System Settings, choose Privacy & Security,
  scroll down to the message about EV Override and click Open Anyway.
- macOS 11 to 14: Control-click the app, choose Open, then click Open.
After that it opens normally.

EOF
    if [ $engine_only -eq 1 ]; then cat <<'EOF'
GAME DATA
This copy doesn't include the game data. Open the app once: it offers to open its Game Data folder.
Put these two items from the Windows version's folder there, then open the app again:
- override-core.rsrc
- Scenarios
Add its Plug-ins folder too, if you want the plug-ins that come with the game.

EOF
    fi
    cat <<'EOF'
YOUR FILES
Pilots, preferences and plug-ins are in your home folder, under Library/Application Support/EVOverride.
To get there in Finder, choose Go > Go to Folder and enter:
~/Library/Application Support/EVOverride

Plug-ins: click Mods on the Main Screen (or press M) to switch them on and set their order. Changes apply the next
time the game starts. Those that come with the game start switched off, and plug-ins that interfere with
each other can't be on together. To add your own, put classic .rsrc plug-ins in the Mods folder there.

If you played an earlier version with run.sh, its pilots are in Library/Application Support/Kestrel/Saves.
Copy the contents of that folder to EVOverride/Saves to keep them.
EOF
} > "$folder/Read Me.txt"

rm -f "$zip"
ditto -c -k --keepParent "$folder" "$zip"
echo "PACKAGE_OK $zip ($(du -h "$zip" | cut -f1 | tr -d ' '))"
[ $smoke -eq 1 ] || exit 0

# Runs a command for at most the given seconds (macOS has no timeout command; the alarm outlives exec).
limited() { perl -e 'alarm shift; exec { $ARGV[0] } @ARGV or die "exec: $!"' "$@"; }

trial="$packages/smoke test"
rm -rf "$trial"
mkdir -p "$trial"
ditto -x -k "$zip" "$trial"
unzipped="$trial/EV Override/EV Override.app"
codesign --verify --deep --strict "$unzipped" || fail "the unzipped app's signature does not verify"
player="$unzipped/Contents/MacOS/EV Override"
for name in $(env | sed -n 's/^\(EVO_[A-Z0-9_]*\)=.*/\1/p'); do unset "$name"; done
export EVO_NO_DIALOG=1

if [ $engine_only -eq 0 ]; then
    # As package.ps1 -Smoke: load all the data in both settings and check the plug-in line.
    runs="original fixed"
    [ $no_plugins -eq 1 ] || runs="$runs plugin"
    for mode in $runs; do
        plugin="" setting=$mode line='loaded= shield=1500 padded=false'
        if [ $mode = plugin ]; then
            plugin='Dread Not the Dreadnought.rsrc' setting=fixed line="loaded=$plugin shield=2 padded=true"
        fi
        out="$(EVO_DATA_HOME="$trial/home" EVO_BEHAVIOUR_MODE=$setting EVO_PLUGIN_CHECK=1 EVO_DISPLAY=windowed EVO_PLUGINS="$plugin" \
               limited 60 "$player" 2>&1)" || fail "the packaged game failed in $mode: $out"
        echo "$out" | grep -Fxq "PLUGIN_CHECK_OK $line" \
            || fail "the packaged game failed in $mode: $out"
        hd=true; [ $no_hd -eq 0 ] || hd=false
        echo "$out" | grep -q "^PLUGIN_CHECK_HD $hd\$" || fail "the packaged game's HD pictures are wrong in $mode: $out"
        echo "$out" | grep -Fxq "PLUGIN_BUNDLE_CHECK_OK $plugin_count" \
            || fail "the packaged game's plug-ins are wrong in $mode: $out"
        echo "PACKAGE_SMOKE_OK $mode the unzipped app loaded all its data"
    done
    rm -rf "$trial"
    exit 0
fi

# Without game data it must say so, make its folders and stop.
code=0
out="$(EVO_DATA_HOME="$trial/empty" limited 30 "$player" 2>&1)" || code=$?
[ $code -eq 3 ] && echo "$out" | grep -q 'no game data' || fail "without game data: exit $code, $out"
[ -d "$trial/empty/Saves" ] && [ -d "$trial/empty/Mods" ] && [ -d "$trial/empty/Game Data" ] \
    || fail "the launcher did not make its folders"
echo "PACKAGE_SMOKE_OK engine-only without game data the app says so and makes its folders"

# The test game, first as a program, then through Launch Services, as a double-click starts it.
for how in direct finder; do
    home="$trial/home $how"
    game="$home/Game Data"
    mkdir -p "$game/Scenarios/Override.scenario"
    (cd "$here" && "$kdl" -f extended -o "$game/Scenarios/Override.scenario/package.rsrc" package.kdlproj) \
        || fail "scenario package compilation failed"
    (cd "$here/macos/smoke" && "$kdl" -f classic -o "$game/override-core.rsrc" project.kdlproj) \
        || fail "test game compilation failed"
    log="$packages/smoke-$how.log"
    : > "$log"
    code=0
    if [ $how = direct ]; then
        EVO_DATA_HOME="$home" limited 60 "$player" > "$log" 2>&1 || code=$?
    else
        limited 60 open -n -W --env "EVO_DATA_HOME=$home" --stdout "$log" --stderr "$log" "$unzipped" || code=$?
    fi
    grep -q '^PACKAGE_TEST_OK' "$log" || fail "the test game failed ($how, exit $code): $(cat "$log")"
    [ -f "$home/Saves/package-test.txt" ] || fail "the test game did not save ($how)"
    [ -s "$home/package-test.png" ] || fail "the test game drew no picture ($how)"
    cp "$home/package-test.png" "$packages/smoke-$how.png"
    seen="$(python3 -I "$here/macos/smoke/check_picture.py" "$packages/smoke-$how.png")" \
        || fail "the test game's picture is wrong ($how): $seen"
    echo "PACKAGE_SMOKE_OK engine-only $how $(grep '^PACKAGE_TEST_OK' "$log"); $seen"
done
rm -rf "$trial"

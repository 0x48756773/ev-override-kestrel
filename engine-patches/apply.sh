#!/usr/bin/env bash
# Sets up KestrelEngine at the pinned upstream commit and applies this port's engine patches: the macOS and
# Linux counterpart of apply.ps1.
#
# If KestrelEngine/ does not exist, clones upstream Kestrel from the URL in BASE.txt, checks out the pinned commit
# and initialises its submodules. Then checks that KestrelEngine and its submodules/graphite are at the commits in
# BASE.txt with no local changes, and that both patches apply, before changing anything.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(dirname "$here")"
engine="$root/KestrelEngine"

base_of() { awk -v n="$1" '{ sub(/\r$/, "") } $1 == n { print $2 }' "$here/BASE.txt"; }
url_of() { awk -v n="$1" '{ sub(/\r$/, "") } $1 == n { print $3 }' "$here/BASE.txt"; }
repo_of() { [ "$1" = KestrelEngine ] && echo "$engine" || echo "$engine/submodules/graphite"; }
patch_of() { [ "$1" = KestrelEngine ] && echo "$here/kestrel-engine.patch" || echo "$here/graphite.patch"; }

if [ ! -d "$engine" ]; then
    echo "Cloning $(url_of KestrelEngine) at $(base_of KestrelEngine)"
    git clone --quiet --no-checkout "$(url_of KestrelEngine)" "$engine"
    git -C "$engine" checkout --quiet --detach "$(base_of KestrelEngine)"
    git -C "$engine" submodule update --quiet --init --recursive
fi

# Check both repositories before touching either.
for name in KestrelEngine graphite; do
    repo="$(repo_of $name)"
    head="$(git -C "$repo" rev-parse HEAD)"
    [ "$head" = "$(base_of $name)" ] || { echo "$name is at $head, not the base commit $(base_of $name)." >&2; exit 1; }
    [ -z "$(git -C "$repo" status --porcelain --ignore-submodules=all)" ] ||
        { echo "$name has local changes; the patches expect a clean checkout." >&2; exit 1; }
    git -C "$repo" apply --check "$(patch_of $name)" || { echo "$(basename "$(patch_of $name)") does not apply to $name." >&2; exit 1; }
done
for name in KestrelEngine graphite; do
    git -C "$(repo_of $name)" apply "$(patch_of $name)"
    echo "Applied $(basename "$(patch_of $name)") to $name"
done

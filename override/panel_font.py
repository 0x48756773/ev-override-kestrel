#!/usr/bin/env python3
"""Copies the side panel's typeface out of the original game's data (WP6.38).

  python panel_font.py <EV Override.rsrc> <Fonts folder>

The original draws its side panel in FOND 2020, whose outlines are the TrueType font in sfnt 9295. The font belongs to
the game's data, so it isn't kept in override/fonts: run.ps1, run.sh and the package scripts copy it into the game's
Fonts folder as Sillycon.ttf. Without it, the panel is drawn in Arimo.
"""
import importlib.util
import os
import sys

SFNT_ID = 9295


def main(fork_path, folder):
    here = os.path.dirname(os.path.abspath(__file__))
    spec = importlib.util.spec_from_file_location('hd_pack', os.path.join(here, 'hd_pack.py'))
    hd_pack = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(hd_pack)
    entry = hd_pack.read_fork(fork_path).get('sfnt', {}).get(SFNT_ID)
    if not entry or entry[1][:4] not in (b'\0\1\0\0', b'true'):
        raise SystemExit(f'No TrueType font in sfnt {SFNT_ID} of {fork_path}')
    target = os.path.join(folder, 'Sillycon.ttf')
    # A running game keeps its fonts open, so a font that is there already is left alone.
    if os.path.exists(target) and open(target, 'rb').read() == entry[1]:
        return
    with open(target, 'wb') as out:
        out.write(entry[1])


if __name__ == '__main__':
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(*sys.argv[1:])

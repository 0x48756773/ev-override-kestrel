"""WP6.4f: gathers the third-party plug-ins that come with the game into one folder.

    python plugin_bundle.py <plugins-rsrc> <output folder>

Reads <plugins-rsrc>/plugin_manifest.json. Left out: plug-ins made for the original EV, files with no resources, and
second copies of the same file. Files that share a name get their folder's name added, as in "Main [Incomplete].rsrc";
PluginCatalog.simplify (mod_manager.lua) leaves that part out again. Files already there are kept, so a second run is
quick, and .rsrc files that no longer belong are removed. The output is named Plug-ins in a release, beside Scenarios.
"""
import collections
import filecmp
import json
import os
import re
import shutil
import sys


def main():
    source, output = sys.argv[1:3]
    with open(os.path.join(source, 'plugin_manifest.json'), encoding='utf-8') as file:
        manifest = json.load(file)
    chosen, seen = collections.defaultdict(list), set()
    for plug in manifest['plugins']:
        path = next((p for p in (os.path.join(source, plug['output']), os.path.join(source, 'rsrc', plug['output']))
                     if os.path.isfile(p)), None)
        if not path:
            sys.exit(f'{plug["output"]} is in the manifest but not in {source}')
        if plug['kind'] == 'classic' or not plug['resources'] or plug['sha256'] in seen:
            continue
        seen.add(plug['sha256'])
        chosen[os.path.basename(path).lower()].append(path)
    wanted = {}
    for paths in chosen.values():
        for path in paths:
            stem, extension = os.path.splitext(os.path.basename(path))
            if len(paths) > 1:
                folder = re.sub(r'\.sit$|[\[\]]', '', os.path.basename(os.path.dirname(path)))
                stem = f'{stem} [{folder}]'
            if (stem + extension).lower() in wanted:
                sys.exit(f'Two plug-ins would be named {stem + extension}')
            wanted[(stem + extension).lower()] = (stem + extension, path)
    os.makedirs(output, exist_ok=True)
    for name in os.listdir(output):
        if name.lower().endswith('.rsrc') and name.lower() not in wanted:
            os.remove(os.path.join(output, name))
    copied = 0
    for name, path in wanted.values():
        target = os.path.join(output, name)
        if not (os.path.isfile(target) and filecmp.cmp(path, target)):
            shutil.copy2(path, target)
            copied += 1
    size = sum(os.path.getsize(path) for _, path in wanted.values())
    print(f'PLUGIN_BUNDLE_OK {len(wanted)} plug-ins, {size / 1048576:.0f} MB, {copied} copied')


main()

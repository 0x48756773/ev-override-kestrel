"""HD pictures for the port: replacement PICTs drawn at a whole multiple of their classic size.

The HD folder holds PICT-<id>.png files (the names the upscale export gives them). Each is either
  - a sprite sheet named by a spïn record, with its mask PICT-<mask id>.png beside it (white = opaque),
  - a plain picture (target blueprint, shipyard picture, ...),
  - a landing picture, PICT 10000 + the stellar's type, from the Override Titles fork beside the graphics fork.
    It must be opaque. An RGB PNG (no alpha channel) is packed as it is; one with alpha is read and checked first,
    which takes seconds a picture, or
  - a smoke puff, cicn-1000.png to cicn-1015.png, at a whole multiple of its size. It takes the stock
    icon's mask from EV Override.rsrc and is smoothed as the stock puffs are; a puff with no PNG uses the stock icon.

  python hd_pack.py mask <sprite.png> <mask.png> [--threshold N]
      Rebuilds a sprite's mask from its alpha: opaque where alpha >= N (default 128). Writes a 1-bit PNG.

  python hd_pack.py pack <hd folder> <Override Graphics.rsrc> <out.rsrc> [--cache DIR]
      Checks every PNG against its classic PICT (and spïn grid for sprites) and writes a resource file
      of sïmg resources, one per picture, with the PICT's ID. Large packs use Kestrel's extended format
      when the classic resource offsets would overflow. A sprite's sïmg is the sheet with its mask as
      alpha, so the game needs no separate mask. Masks are not written on their own. The resource's name is
      the scale ("x4"). Fully transparent pixels take the colour of the nearest opaque one, so filtering the
      shrunk sheet does not pull a white or black fringe in from around the ship.
      Packing takes over a minute. With --cache, the pack is kept in DIR and used again until a picture, a fork it
      reads or this script changes.

Standard library only. These are the original game's assets: do not commit or redistribute the output.
"""
import hashlib
import os
import re
import math
import importlib.util
import shutil
import struct
import sys
import zlib

# Validate an HD-only portrait against a stock portrait with the same slot size.
# Keep the IDs the same as hdOnlyPictureSizes in sprite_index.lua.
HD_ONLY_PICTURE_REFERENCES = {
    5011: 5311,  # Voinian Dreadnought shipyard
    5027: 5327,  # Azdgari Warship shipyard
    5028: 5328,  # Renegade Arada shipyard
    5029: 5329,  # Azdgari Arada shipyard
    5030: 5330,  # Zidagar Fighter shipyard
    5033: 5333,  # Emalgha Warship shipyard
    5035: 5335,  # Merchant Arada shipyard
    5036: 5022,  # Igadzra Arada shipyard, sized from the standard Arada
    5037: 5337,  # Zachit Arada shipyard
    5038: 5338,  # Zachit Fighter shipyard
    5326: 5026,  # Igazra comms
    5336: 5322,  # Igadzra Arada comms, sized from the standard Arada
}

# Smoke puffs (cïcn 1000-1015 in the application fork) are dithered: on the original's screen every other
# pixel read as soft grey. Enlarged, the dots show as a checkerboard. Their HD sïmg replacements, at this ID
# offset so they can't clash with PICT IDs, turn the dither into alpha. A port choice, for HD only.
SMOKE_CICN_IDS = range(1000, 1016)
SMOKE_SIMG_OFFSET = 30000
SMOKE_SCALE = 4

# Landing pictures live in Override Titles, not Override Graphics (Override Bible, spöb Type is 0-63). The other
# pictures in that fork are always drawn from their classic PICTs, so an HD version of one is refused.
LANDING_PICT_IDS = range(10000, 10064)

# The status panel (PICT 128 in Override Titles) in the darker greens of the HD target drawings. Its three greens
# are swapped and its grey frame is kept. The colours the game draws on it are CombatPanelLayout.hdColors.
PANEL_PICT_ID = 128
ARMOR_PICT_ID = 160  # the labels that cover the panel's when the shields are gone, in EV Override
PANEL_GREENS = {(0, 34, 0): (4, 16, 11), (0, 68, 0): (19, 61, 36), (0, 153, 0): (60, 158, 87)}

# Reads the status panel's PICT. Loaded by path: the launchers run this script with python -I, which leaves its folder
# off the import path.
PICT_READER = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'resource-compatibility', 'sprite-check',
                           'pict_reference.py')

# --- PNG ---------------------------------------------------------------------------------------------------


def read_png(path):
    """Returns (width, height, bytearray of RGBA)."""
    data = open(path, 'rb').read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError(f'{path}: not a PNG')
    pos, idat, palette, trns = 8, b'', None, None
    while pos < len(data):
        length, kind = struct.unpack('>I4s', data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b'IHDR':
            width, height, depth, ctype, _, _, interlace = struct.unpack('>IIBBBBB', body)
            if interlace:
                raise ValueError(f'{path}: interlaced PNGs are not supported')
        elif kind == b'PLTE':
            palette = [tuple(body[i:i + 3]) for i in range(0, length, 3)]
        elif kind == b'tRNS':
            trns = body
        elif kind == b'IDAT':
            idat += body
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ctype]
    if depth == 16:
        raise ValueError(f'{path}: 16-bit PNGs are not supported')
    bpp = max(1, channels * depth // 8)
    stride = (width * channels * depth + 7) // 8
    raw = zlib.decompress(idat)
    out = bytearray(width * height * 4)
    prev = bytearray(stride)
    o = 0
    for y in range(height):
        kind = raw[o]
        line = bytearray(raw[o + 1:o + 1 + stride])
        o += 1 + stride
        if kind == 1:
            for x in range(bpp, stride):
                line[x] = (line[x] + line[x - bpp]) & 255
        elif kind == 2:
            for x in range(stride):
                line[x] = (line[x] + prev[x]) & 255
        elif kind == 3:
            for x in range(stride):
                left = line[x - bpp] if x >= bpp else 0
                line[x] = (line[x] + (left + prev[x]) // 2) & 255
        elif kind == 4:
            for x in range(stride):
                a = line[x - bpp] if x >= bpp else 0
                b = prev[x]
                c = prev[x - bpp] if x >= bpp else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        prev = line
        row = y * width * 4
        if depth == 8:
            if ctype == 6:
                out[row:row + width * 4] = line
                continue
            for x in range(width):
                d = row + x * 4
                if ctype == 2:
                    out[d:d + 4] = bytes(line[x * 3:x * 3 + 3]) + b'\xff'
                elif ctype == 0:
                    v = line[x]
                    out[d:d + 4] = bytes((v, v, v, 255))
                elif ctype == 4:
                    v = line[x * 2]
                    out[d:d + 4] = bytes((v, v, v, line[x * 2 + 1]))
                else:
                    out[d:d + 4] = bytes(palette[line[x]]) + bytes((trns[line[x]] if trns and line[x] < len(trns) else 255,))
        else:
            if ctype not in (0, 3):
                raise ValueError(f'{path}: {depth}-bit colour type {ctype} is not supported')
            per = 8 // depth
            mask = (1 << depth) - 1
            for x in range(width):
                v = (line[x // per] >> (8 - depth * (x % per + 1))) & mask
                d = row + x * 4
                if ctype == 3:
                    alpha = trns[v] if trns and v < len(trns) else 255
                    out[d:d + 4] = bytes(palette[v]) + bytes((alpha,))
                else:
                    g = v * 255 // mask
                    out[d:d + 4] = bytes((g, g, g, 255))
    return width, height, out


def _chunk(kind, body):
    return struct.pack('>I', len(body)) + kind + body + struct.pack('>I', zlib.crc32(kind + body) & 0xffffffff)


def png_rgba(width, height, rgba):
    raw = b''.join(b'\x00' + bytes(rgba[y * width * 4:(y + 1) * width * 4]) for y in range(height))
    return (b'\x89PNG\r\n\x1a\n' + _chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0))
            + _chunk(b'IDAT', zlib.compress(raw, 9)) + _chunk(b'IEND', b''))


def png_bits(width, height, bits):
    """A 1-bit greyscale PNG; bits is a list of 0/1 per pixel, 1 = white."""
    rows = []
    for y in range(height):
        line = bytearray((width + 7) // 8)
        for x in range(width):
            if bits[y * width + x]:
                line[x // 8] |= 0x80 >> (x % 8)
        rows.append(b'\x00' + bytes(line))
    return (b'\x89PNG\r\n\x1a\n' + _chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 1, 0, 0, 0, 0))
            + _chunk(b'IDAT', zlib.compress(b''.join(rows), 9)) + _chunk(b'IEND', b''))


# --- Resource forks ----------------------------------------------------------------------------------------


def read_fork(path):
    """{type: {id: (name, data)}} from a classic resource fork."""
    d = open(path, 'rb').read()
    data_off, map_off, _, map_len = struct.unpack('>IIII', d[:16])
    m = d[map_off:map_off + map_len]
    types_off, names_off = struct.unpack('>HH', m[24:28])
    count = (struct.unpack('>H', m[types_off:types_off + 2])[0] + 1) & 0xffff
    out = {}
    for i in range(count):
        kind, n, refs = struct.unpack('>4sHH', m[types_off + 2 + 8 * i:types_off + 10 + 8 * i])
        kind = kind.decode('mac_roman')
        for j in range(n + 1):
            b = types_off + refs + 12 * j
            rid, name_off = struct.unpack('>hH', m[b:b + 4])
            offset = int.from_bytes(m[b + 5:b + 8], 'big')
            length = struct.unpack('>I', d[data_off + offset:data_off + offset + 4])[0]
            name = ''
            if name_off != 0xffff:
                name = m[names_off + name_off + 1:names_off + name_off + 1 + m[names_off + name_off]].decode('mac_roman')
            out.setdefault(kind, {})[rid] = (name, d[data_off + offset + 4:data_off + offset + 4 + length])
    return out


def write_fork(path, kind, resources):
    """A resource fork holding one type; resources is [(id, name, data)]."""
    resources = sorted(resources)
    last_offset = sum(4 + len(body) for _, _, body in resources[:-1])
    if last_offset > 0xffffff:
        write_extended_fork(path, kind, resources)
        return

    data, names, refs = bytearray(), bytearray(), bytearray()
    for rid, name, body in resources:
        name_off = 0xffff
        if name:
            encoded = name.encode('mac_roman')[:255]
            name_off = len(names)
            names += bytes((len(encoded),)) + encoded
        refs += struct.pack('>hHB', rid, name_off, 0) + len(data).to_bytes(3, 'big') + b'\0\0\0\0'
        data += struct.pack('>I', len(body)) + body
    type_list = struct.pack('>H', 0) + kind.encode('mac_roman') + struct.pack('>HH', len(resources) - 1, 2 + 8)
    types_off = 28
    names_off = types_off + len(type_list) + len(refs)
    resource_map = bytearray(16 + 4 + 2 + 2) + struct.pack('>HH', types_off, names_off) + type_list + refs + names
    data_off = 256
    map_off = data_off + len(data)
    header = struct.pack('>IIII', data_off, map_off, len(data), len(resource_map))
    resource_map[:16] = header
    with open(path, 'wb') as f:
        f.write(header + bytes(data_off - 16) + data + resource_map)


def write_extended_fork(path, kind, resources):
    """Write a Kestrel RSRX v1 resource file with 64-bit offsets."""
    data_off = 256
    data_len = sum(8 + len(body) for _, _, body in resources)
    map_off = data_off + data_len
    names, refs = bytearray(), bytearray()
    offset = 0
    for rid, name, body in resources:
        name_off = 0xffffffffffffffff
        if name:
            encoded = name.encode('mac_roman')[:255]
            name_off = len(names)
            names += bytes((len(encoded),)) + encoded
        refs += struct.pack('>qQBQI', rid, name_off, 0, offset, 0)
        offset += 8 + len(body)

    # The lone type's references follow the 8-byte count and 36-byte type entry.
    type_list = struct.pack('>Q4sQQQQ', 0, kind.encode('mac_roman'), len(resources) - 1, 44, 0, 0)
    types_off = 64
    names_off = types_off + len(type_list) + len(refs)
    map_len = names_off + len(names)
    size_fields = struct.pack('>QQQQ', data_off, map_off, data_len, map_len)
    header = struct.pack('>4sI', b'RSRX', 1) + size_fields
    with open(path, 'wb') as f:
        f.write(header.ljust(data_off, b'\0'))
        for _, _, body in resources:
            f.write(struct.pack('>Q', len(body)))
            f.write(body)
        f.write(size_fields + struct.pack('>8xQQQ', types_off, names_off, map_off + map_len))
        f.write(type_list + refs + names)


def pict_size(body):
    top, left, bottom, right = struct.unpack('>hhhh', body[2:10])
    return right - left, bottom - top


# --- Pictures ----------------------------------------------------------------------------------------------


def bleed(width, height, rgba, passes=8):
    """Gives fully transparent pixels the average colour of their opaque neighbours, grown `passes` pixels out
    from the edge, and black beyond that. Alpha is unchanged."""
    if 0 not in rgba[3::4]:
        return
    known = [rgba[i * 4 + 3] > 0 for i in range(width * height)]
    for i in range(width * height):
        if not known[i]:
            rgba[i * 4:i * 4 + 3] = b'\0\0\0'
    frontier = [i for i in range(width * height) if not known[i]
                and any(known[j] for j in _neighbours(i, width, height))]
    for _ in range(passes):
        if not frontier:
            break
        filled = []
        for i in frontier:
            if known[i]:
                continue
            r = g = b = n = 0
            for j in _neighbours(i, width, height):
                if known[j]:
                    r += rgba[j * 4]; g += rgba[j * 4 + 1]; b += rgba[j * 4 + 2]; n += 1
            if n:
                rgba[i * 4:i * 4 + 3] = bytes((r // n, g // n, b // n))
                filled.append(i)
        for i in filled:
            known[i] = True
        frontier = {j for i in filled for j in _neighbours(i, width, height) if not known[j]}


def _neighbours(i, width, height):
    x, y = i % width, i // width
    if x > 0: yield i - 1
    if x < width - 1: yield i + 1
    if y > 0: yield i - width
    if y < height - 1: yield i + width


def rebuild_mask(sprite_path, mask_path, threshold=128):
    width, height, rgba = read_png(sprite_path)
    bits = [1 if rgba[i * 4 + 3] >= threshold else 0 for i in range(width * height)]
    open(mask_path, 'wb').write(png_bits(width, height, bits))
    return width, height, sum(bits)


def decode_cicn(body):
    """A cïcn's width, height and RGBA bytes, with its mask as alpha."""
    row_bytes = struct.unpack('>H', body[4:6])[0] & 0x3FFF
    top, left, bottom, right = struct.unpack('>hhhh', body[6:14])
    pixel_size = struct.unpack('>h', body[32:34])[0]
    mask_row = struct.unpack('>H', body[54:56])[0]
    icon_row = struct.unpack('>H', body[68:70])[0]
    width, height = right - left, bottom - top
    offset = 82
    mask = body[offset:offset + mask_row * height]
    offset += mask_row * height + icon_row * height
    ct_size = struct.unpack('>h', body[offset + 6:offset + 8])[0]
    colours = {}
    for entry in range(ct_size + 1):
        value, r, g, b = struct.unpack('>HHHH', body[offset + 8 + entry * 8:offset + 16 + entry * 8])
        colours[value] = (r >> 8, g >> 8, b >> 8)
    offset += 8 + (ct_size + 1) * 8
    pixels = body[offset:offset + row_bytes * height]
    rgba = bytearray(width * height * 4)
    per_byte = 8 // pixel_size
    for y in range(height):
        for x in range(width):
            if not mask[y * mask_row + x // 8] & (0x80 >> (x % 8)):
                continue
            byte = pixels[y * row_bytes + x // per_byte]
            shift = 8 - pixel_size * (x % per_byte + 1)
            index = (byte >> shift) & ((1 << pixel_size) - 1)
            i = (y * width + x) * 4
            rgba[i:i + 3] = bytes(colours.get(index, (0, 0, 0)))
            rgba[i + 3] = 255
    return width, height, rgba


def smooth_dither(width, height, rgba, scale):
    """rgba with its dither averaged into alpha (a 1-2-1 kernel: a checkerboard becomes an even 50%), then
    enlarged by scale with bilinear sampling. Colour is averaged over the opaque pixels only."""
    weights = ((1, 2, 1), (2, 4, 2), (1, 2, 1))
    alpha, colour = [0.0] * (width * height), [(0.0, 0.0, 0.0)] * (width * height)
    for y in range(height):
        for x in range(width):
            total = covered = r = g = b = 0.0
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    w = weights[dy + 1][dx + 1]
                    total += w
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < width and 0 <= ny < height:
                        i = (ny * width + nx) * 4
                        if rgba[i + 3]:
                            covered += w
                            r, g, b = r + w * rgba[i], g + w * rgba[i + 1], b + w * rgba[i + 2]
            k = y * width + x
            alpha[k] = covered / total
            colour[k] = (r / covered, g / covered, b / covered) if covered else (0.0, 0.0, 0.0)
    out_w, out_h = width * scale, height * scale
    out = bytearray(out_w * out_h * 4)

    def sample(x, y):
        x, y = min(max(x, 0), width - 1), min(max(y, 0), height - 1)
        k = y * width + x
        a = alpha[k]
        return a, colour[k][0] * a, colour[k][1] * a, colour[k][2] * a

    for oy in range(out_h):
        fy = (oy + 0.5) / scale - 0.5
        y0 = math.floor(fy)
        ty = fy - y0
        for ox in range(out_w):
            fx = (ox + 0.5) / scale - 0.5
            x0 = math.floor(fx)
            tx = fx - x0
            acc = [0.0, 0.0, 0.0, 0.0]
            for (sx, sy, w) in ((x0, y0, (1 - tx) * (1 - ty)), (x0 + 1, y0, tx * (1 - ty)),
                                (x0, y0 + 1, (1 - tx) * ty), (x0 + 1, y0 + 1, tx * ty)):
                s = sample(sx, sy)
                for c in range(4):
                    acc[c] += w * s[c]
            a = acc[0]
            i = (oy * out_w + ox) * 4
            if a > 0:
                out[i:i + 4] = bytes((min(255, round(acc[1] / a)), min(255, round(acc[2] / a)),
                                      min(255, round(acc[3] / a)), min(255, round(a * 255))))
    return out_w, out_h, out


def recolour_icon(path, width, height, rgba):
    """Gives a cïcn's visible pixels the average colours of an HD PNG of it. Returns a problem, or None."""
    hd_w, hd_h, hd = read_png(path)
    scale = hd_w // width
    if scale < 1 or (hd_w, hd_h) != (width * scale, height * scale):
        return f'is {hd_w}x{hd_h}, not a whole multiple of {width}x{height}'
    for y in range(height):
        for x in range(width):
            i = (y * width + x) * 4
            if not rgba[i + 3]:
                continue
            r = g = b = total = 0
            for hy in range(y * scale, (y + 1) * scale):
                for j in range((hy * hd_w + x * scale) * 4, (hy * hd_w + (x + 1) * scale) * 4, 4):
                    a = hd[j + 3]
                    r, g, b, total = r + a * hd[j], g + a * hd[j + 1], b + a * hd[j + 2], total + a
            if total:
                rgba[i:i + 3] = bytes((r // total, g // total, b // total))
    return None


def smoke_pictures(graphics_path, picts, pngs, problems, log=print):
    """(sïmg ID, name, data) for each smoke cïcn in the application fork beside the graphics fork. pngs: HD PNGs of
    them by cïcn ID, for their colours."""
    app_path = os.path.join(os.path.dirname(graphics_path), 'EV Override.rsrc')
    if not os.path.exists(app_path):
        if pngs:
            problems.append(f'The smoke PNGs need {app_path}')
        log(f'HD smoke skipped: no {app_path}')
        return []
    icons = read_fork(app_path).get('cicn', {})
    out = []
    for cicn_id in SMOKE_CICN_IDS:
        if cicn_id not in icons:
            continue
        simg_id = SMOKE_SIMG_OFFSET + cicn_id
        if simg_id in picts:
            raise SystemExit(f'PICT {simg_id} clashes with the HD smoke ID for cïcn {cicn_id}')
        width, height, rgba = decode_cicn(icons[cicn_id][1])
        if cicn_id in pngs:
            problem = recolour_icon(pngs[cicn_id], width, height, rgba)
            if problem:
                problems.append(f'cicn {cicn_id} {problem}')
                continue
        w, h, smooth = smooth_dither(width, height, rgba, SMOKE_SCALE)
        out.append((simg_id, f'smoke x{SMOKE_SCALE}', b'PNG ' + png_rgba(w, h, smooth)))
    log(f'HD smoke: {len(out)} puff pictures, x{SMOKE_SCALE}, {len(pngs)} from PNGs')
    return out


def opaque_png(path):
    """(width, height, data) of an 8-bit RGB PNG with no transparent colour, which the engine reads as it is, or None."""
    data = open(path, 'rb').read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        return None
    pos, size, whole = 8, None, False
    while pos + 12 <= len(data):
        length, kind = struct.unpack('>I4s', data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        if pos + 12 + length > len(data) or zlib.crc32(kind + body) != int.from_bytes(data[pos + 8 + length:pos + 12 + length], 'big'):
            raise ValueError(f'{path}: the PNG is damaged')
        if kind == b'IHDR':
            width, height, depth, ctype, _, _, interlace = struct.unpack('>IIBBBBB', body)
            if (depth, ctype, interlace) != (8, 2, 0):
                return None
            size = width, height
        elif kind == b'tRNS':
            return None
        elif kind == b'IEND':
            whole = True
            break
        pos += 12 + length
    if not size or not whole:
        raise ValueError(f'{path}: the PNG is damaged')
    return size[0], size[1], data


def landing_pictures(graphics_path):
    """The classic landing PICTs in the titles fork beside the graphics fork."""
    titles_path = os.path.join(os.path.dirname(graphics_path), 'Override Titles.rsrc')
    if not os.path.exists(titles_path):
        return {}
    return {pict_id: entry for pict_id, entry in read_fork(titles_path).get('PICT', {}).items()
            if pict_id in LANDING_PICT_IDS}


def panel_picture(graphics_path, log=print):
    """[(sïmg ID, name, data)] for the recoloured status panel, from the titles and application forks beside the
    graphics fork."""
    entries = []
    for fork, pict_id in (('Override Titles.rsrc', PANEL_PICT_ID), ('EV Override.rsrc', ARMOR_PICT_ID)):
        path = os.path.join(os.path.dirname(graphics_path), fork)
        entry = read_fork(path).get('PICT', {}).get(pict_id) if os.path.exists(path) else None
        if entry:
            entries.append((pict_id, entry))
        else:
            log(f'HD panel skipped: no PICT {pict_id} in {path}')
    spec = importlib.util.spec_from_file_location('pict_reference', PICT_READER)
    reader = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(reader)
    out = []
    for pict_id, entry in entries:
        width, height, rgba = reader.decode(entry[1])
        for i in range(0, len(rgba), 4):
            green = PANEL_GREENS.get(tuple(rgba[i:i + 3]))
            if green:
                rgba[i:i + 3] = bytes(green)
        log(f'HD panel: PICT {pict_id} in the dark green palette')
        out.append((pict_id, 'dark green panel', b'PNG ' + png_rgba(width, height, rgba)))
    return out


def pack_key(folder, graphics_path):
    """A digest of everything pack() reads: the scripts, the forks and the pictures' names and contents."""
    forks = os.path.dirname(graphics_path)
    inputs = [('script', os.path.abspath(__file__)), ('reader', PICT_READER), ('graphics', graphics_path),
              ('titles', os.path.join(forks, 'Override Titles.rsrc')),
              ('application', os.path.join(forks, 'EV Override.rsrc'))]
    inputs += [(name, os.path.join(folder, name)) for name in sorted(os.listdir(folder))
               if re.fullmatch(r'(PICT-(-?\d+)|cicn-(100[0-9]|101[0-5]))\.png', name, re.IGNORECASE)]
    digest = hashlib.sha256()
    for name, path in inputs:
        body = open(path, 'rb').read() if os.path.exists(path) else b''
        digest.update(f'{name}\0{len(body)}\0'.encode('utf-8') + body)
    return digest.hexdigest()


def pack_cached(folder, graphics_path, out_path, cache, log=print):
    os.makedirs(cache, exist_ok=True)
    kept = f'hd-pack-{pack_key(folder, graphics_path)}.rsrc'
    kept_path = os.path.join(cache, kept)
    if os.path.exists(kept_path):
        log('HD: the pictures have not changed since they were last packed')
    else:
        # Under another name until it is whole, so a run that is stopped leaves nothing to be mistaken for a pack.
        part = f'{kept_path}.{os.getpid()}.part'
        try:
            pack(folder, graphics_path, part, log)
            os.replace(part, kept_path)
        finally:
            if os.path.exists(part):
                os.remove(part)
    shutil.copyfile(kept_path, out_path)
    for name in os.listdir(cache):
        if name != kept and re.fullmatch(r'hd-pack-[0-9a-f]{64}\.rsrc', name):
            try:
                os.remove(os.path.join(cache, name))
            except OSError:
                pass  # Another run is copying it. The next run removes it.


def pack(folder, graphics_path, out_path, log=print):
    graphics = read_fork(graphics_path)
    landings = landing_pictures(graphics_path)
    picts = {**graphics.get('PICT', {}), **landings}
    sprites, masks = {}, set()
    for rid, (_, body) in graphics.get('spïn', {}).items():
        sprite_id, mask_id, frame_w, frame_h, tiles_x, tiles_y = struct.unpack('>hhhhhh', body[:12])
        sprites[sprite_id] = (rid, mask_id, frame_w, frame_h, tiles_x, tiles_y)
        masks.add(mask_id)
    found, smoke = {}, {}
    for name in os.listdir(folder):
        match = re.fullmatch(r'PICT-(-?\d+)\.png', name, re.IGNORECASE)
        if match:
            found[int(match.group(1))] = os.path.join(folder, name)
        match = re.fullmatch(r'cicn-(100[0-9]|101[0-5])\.png', name, re.IGNORECASE)
        if match:
            smoke[int(match.group(1))] = os.path.join(folder, name)
    out, problems = [], []
    for pict_id in sorted(found):
        if pict_id in masks and pict_id not in sprites:
            if not any(s[1] == pict_id and s_id in found for s_id, s in sprites.items()):
                problems.append(f'PICT {pict_id} is a mask with no HD sprite beside it')
            continue
        reference_id = pict_id if pict_id in picts else HD_ONLY_PICTURE_REFERENCES.get(pict_id)
        if reference_id not in picts:
            problems.append(f'PICT {pict_id} is not in {os.path.basename(graphics_path)}, nor a landing picture')
            continue
        ready = opaque_png(found[pict_id]) if pict_id in landings else None
        width, height, rgba = ready or read_png(found[pict_id])
        classic_w, classic_h = pict_size(picts[reference_id][1])
        if width % classic_w or height % classic_h or width // classic_w != height // classic_h:
            problems.append(f'PICT {pict_id} is {width}x{height}, not a whole multiple of {classic_w}x{classic_h}')
            continue
        scale = width // classic_w
        kind = 'picture' if reference_id == pict_id else f'HD-only picture, sized from PICT {reference_id}'
        if pict_id in sprites:
            spin, mask_id, frame_w, frame_h, tiles_x, tiles_y = sprites[pict_id]
            if (classic_w, classic_h) != (frame_w * tiles_x, frame_h * tiles_y):
                problems.append(f'PICT {pict_id} does not match spïn {spin}\'s grid')
                continue
            mask_path = found.get(mask_id)
            if not mask_path:
                problems.append(f'PICT {pict_id} needs its mask, PICT-{mask_id}.png '
                                f'(hd_pack.py mask can build it from the sprite\'s alpha)')
                continue
            mw, mh, mask = read_png(mask_path)
            if (mw, mh) != (width, height):
                problems.append(f'PICT {mask_id} is {mw}x{mh}, but its sprite PICT {pict_id} is {width}x{height}')
                continue
            for i in range(width * height):
                if mask[i * 4] < 128:
                    rgba[i * 4 + 3] = 0
            kind = f'sprite, spïn {spin}, mask PICT {mask_id}'
        if pict_id in landings:
            if not ready and rgba[3::4].count(255) != width * height:
                problems.append(f'PICT {pict_id} is a landing picture with transparent pixels; it must be opaque')
                continue
            kind = 'landing picture'
        if not ready:
            bleed(width, height, rgba)
        out.append((pict_id, f'x{scale}', b'PNG ' + (ready[2] if ready else png_rgba(width, height, rgba))))
        log(f'HD PICT {pict_id}: {width}x{height}, x{scale} ({kind})')
    if out or smoke:
        out.extend(smoke_pictures(graphics_path, picts, smoke, problems, log))
    if problems:
        raise SystemExit('HD pictures not packed:\n  ' + '\n  '.join(problems))
    if not out:
        raise SystemExit(f'No PICT-<id>.png or smoke cicn-<id>.png files in {folder}')
    out.extend(panel_picture(graphics_path, log))
    write_fork(out_path, 'sïmg', out)
    log(f'HD: {len(out)} pictures written to {out_path}')


def main(argv):
    if len(argv) >= 3 and argv[0] == 'mask':
        threshold = 128
        if '--threshold' in argv:
            threshold = int(argv[argv.index('--threshold') + 1])
        width, height, solid = rebuild_mask(argv[1], argv[2], threshold)
        print(f'{argv[2]}: {width}x{height}, {solid} opaque pixels (alpha >= {threshold})')
    elif len(argv) == 4 and argv[0] == 'pack':
        pack(argv[1], argv[2], argv[3])
    elif len(argv) == 6 and argv[0] == 'pack' and argv[4] == '--cache':
        pack_cached(argv[1], argv[2], argv[3], argv[5])
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

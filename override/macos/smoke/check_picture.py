"""Checks the test game's picture: its blue panel fills it and has white text. Usage: check_picture.py <png>"""
import struct
import sys
import zlib


def pixels(path):
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
    at, packed = 8, b""
    while at < len(data):
        size, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if kind == b"IHDR":
            width, height, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            packed += body
        at += size + 12
    assert depth == 8 and colour in (2, 6) and interlace == 0, "unexpected PNG format"
    step = 4 if colour == 6 else 3
    raw, stride, above, result = zlib.decompress(packed), width * step, bytearray(width * step), []
    for y in range(height):
        start = y * (stride + 1)
        mode, row = raw[start], bytearray(raw[start + 1:start + 1 + stride])
        for i in range(stride):
            left = row[i - step] if i >= step else 0
            up = above[i]
            corner = above[i - step] if i >= step else 0
            if mode == 1:
                row[i] = (row[i] + left) & 255
            elif mode == 2:
                row[i] = (row[i] + up) & 255
            elif mode == 3:
                row[i] = (row[i] + (left + up) // 2) & 255
            elif mode == 4:
                guess = left + up - corner
                near = min((left, up, corner), key=lambda v: abs(guess - v))
                row[i] = (row[i] + near) & 255
        above = row
        result += [tuple(row[i:i + 3]) for i in range(0, stride, step)]
    return result


def share(found, colour):
    # Wide enough for a display's colour profile.
    return sum(all(abs(a - b) <= 40 for a, b in zip(p, colour)) for p in found) / len(found)


found = pixels(sys.argv[1])
panel, text = share(found, (40, 60, 120)), share(found, (255, 255, 255))
print("panel %.1f%%, text %.1f%%" % (100 * panel, 100 * text))
sys.exit(0 if panel > 0.7 and text > 0.01 else 1)

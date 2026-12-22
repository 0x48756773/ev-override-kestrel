"""An independent decoder for the PICTs Escape Velocity Override's sprites use, written from the PICT
format (Inside Macintosh: Imaging With QuickDraw, appendix A) and not from Kestrel or Graphite.

Handles version 1 and 2 pictures made of BitsRect, BitsRgn, PackBitsRect, PackBitsRgn, DirectBitsRect
and DirectBitsRgn records at 1, 2, 4 or 8 bits indexed and 16 or 32 bits direct, plus the clip region,
comment, header and hilite opcodes around them. decode() returns RGBA bytes, row by row from the
top-left: pixels a bits record drew have alpha 255, pixels nothing drew are 0, 0, 0, 0.
"""
import struct

MASK_OPAQUE_SUM = 384   # a mask pixel whose red + green + blue reaches this is opaque (lighter than mid-grey)


def unpack_bits(source, length, unit=1):
    """PackBits, in units of 1 byte (or 2 bytes for 16-bit pixels), cut or padded to length bytes."""
    out = bytearray()
    p = 0
    while len(out) < length and p < len(source):
        count = source[p]
        p += 1
        if count < 128:
            n = (count + 1) * unit
            out += source[p:p + n]
            p += n
        elif count > 128:
            out += source[p:p + unit] * (257 - count)
            p += unit
    out += bytes(max(0, length - len(out)))
    return bytes(out[:length])


class Reader:
    def __init__(self, data, position=0):
        self.data, self.p = data, position

    def u8(self):
        self.p += 1
        return self.data[self.p - 1]

    def u16(self):
        self.p += 2
        return struct.unpack_from('>H', self.data, self.p - 2)[0]

    def u32(self):
        self.p += 4
        return struct.unpack_from('>I', self.data, self.p - 4)[0]

    def rect(self):
        self.p += 8
        return struct.unpack_from('>hhhh', self.data, self.p - 8)   # top, left, bottom, right

    def take(self, n):
        self.p += n
        return self.data[self.p - n:self.p]


def _bits_record(r, op, frame, out, width):
    direct = op in (0x9A, 0x9B)
    if direct:
        r.p += 4                                        # base address
    row_bytes = r.u16()
    pixmap = bool(row_bytes & 0x8000)
    row_bytes &= 0x3FFF
    bt, bl, bb, br = r.rect()
    bw, bh = br - bl, bb - bt
    pack_type, depth, components = 0, 1, 1
    table = {0: (255, 255, 255), 1: (0, 0, 0)}           # a 1-bit BitMap is white and black
    if pixmap:
        r.u16()                                         # version
        pack_type = r.u16()
        r.p += 12                                       # pack size, h and v resolution
        r.u16()                                         # pixel type
        depth = r.u16()
        components = r.u16()
        r.u16()                                         # component size
        r.p += 12                                       # plane bytes, table handle, reserved
        if not direct:
            r.u32()                                     # seed
            flags = r.u16()
            entries = r.u16() + 1
            table = {}
            for index in range(entries):
                value = r.u16()
                red, green, blue = r.u16(), r.u16(), r.u16()
                table[index if flags & 0x8000 else value] = (red >> 8, green >> 8, blue >> 8)
    st, sl, sb, sr = r.rect()
    dt, dl, db, dr = r.rect()
    r.u16()                                             # transfer mode
    if (sb - st, sr - sl) != (db - dt, dr - dl):
        raise ValueError('scaled bits records are not handled')
    if op in (0x91, 0x99, 0x9B):
        size = r.u16()                                  # mask region, its size word included
        r.p += size - 2

    unpacked = op in (0x90, 0x91) or row_bytes < 8 or (direct and pack_type in (1, 2))
    ft, fl = frame
    for y in range(bh):
        if unpacked:
            row = r.take(bw * 3 if direct and pack_type == 2 else row_bytes)
        else:
            source = r.take(r.u16() if row_bytes > 250 else r.u8())
            if direct and depth == 16:
                row = unpack_bits(source, row_bytes, 2)
            elif direct and depth == 32 and pack_type == 4:
                row = unpack_bits(source, bw * components)
            else:
                row = unpack_bits(source, row_bytes)
        py = dt - ft + (y - (st - bt))
        if not (st - bt <= y < sb - bt) or py < 0:
            continue
        for x in range(sl - bl, sr - bl):
            if direct:
                if depth == 32 and pack_type == 4:
                    first = components - 3              # an alpha plane, if present, comes first
                    color = (row[first * bw + x], row[(first + 1) * bw + x], row[(first + 2) * bw + x])
                elif depth == 32 and pack_type == 2:
                    color = tuple(row[x * 3:x * 3 + 3])
                elif depth == 32:
                    color = tuple(row[x * 4 + 1:x * 4 + 4])
                else:
                    v = struct.unpack_from('>H', row, x * 2)[0]
                    color = tuple(((v >> shift) & 31) * 255 // 31 for shift in (10, 5, 0))
            else:
                bit = x * depth
                v = (row[bit >> 3] >> (8 - depth - (bit & 7))) & ((1 << depth) - 1)
                color = table[v]
            px = dl - fl + (x - (sl - bl))
            if 0 <= px < width:
                i = (py * width + px) * 4
                out[i:i + 4] = bytes((color[0], color[1], color[2], 255))


def decode(data):
    """Returns (width, height, RGBA bytearray) for a PICT resource's data."""
    ft, fl, fb, fr = struct.unpack_from('>hhhh', data, 2)
    width, height = fr - fl, fb - ft
    out = bytearray(width * height * 4)
    version1 = data[10:12] == b'\x11\x01'
    if version1:
        r = Reader(data, 12)
    else:
        if data[10:14] != b'\x00\x11\x02\xff':
            raise ValueError('not a version 1 or 2 PICT')
        r = Reader(data, 14)
        if r.u16() != 0x0C00:
            raise ValueError('missing version 2 header opcode')
        r.p += 24
    while r.p < len(data):
        if not version1 and r.p & 1:
            r.p += 1
        op = r.u8() if version1 else r.u16()
        if op == 0x00FF:
            break
        if op in (0x0000, 0x001E):                      # no-op, default hilite
            continue
        if op == 0x0001:                                # clip region, its size word included
            size = r.u16()
            r.p += size - 2
        elif op == 0x00A0:                              # short comment
            r.p += 2
        elif op == 0x00A1:                              # long comment: kind, then sized data
            r.p += 2
            size = r.u16()
            r.p += size
        elif op in (0x90, 0x91, 0x98, 0x99, 0x9A, 0x9B):
            _bits_record(r, op, (ft, fl), out, width)
        else:
            raise ValueError(f'unhandled opcode {op:#06x} at byte {r.p}')
    return width, height, out


def apply_mask(picture, mask):
    """Escape Velocity's sprite masks: white mask pixels keep the picture's pixel, opaque; all others,
    and pixels the mask never drew, become 0, 0, 0, 0."""
    if len(picture) != len(mask):
        raise ValueError('mask and picture sizes differ')
    out = bytearray(len(picture))
    for i in range(0, len(picture), 4):
        if mask[i + 3] and mask[i] + mask[i + 1] + mask[i + 2] >= MASK_OPAQUE_SUM:
            out[i:i + 3] = picture[i:i + 3]
            out[i + 3] = 255
    return out


def fnv1a64(data):
    """64-bit FNV-1a as 16 hex digits: the engine's Picture.pixelDigest."""
    value = 0xcbf29ce484222325
    for byte in data:
        value = ((value ^ byte) * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF
    return f'{value:016x}'

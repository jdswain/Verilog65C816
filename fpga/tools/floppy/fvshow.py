#!/usr/bin/env python3
"""fmtv's results: fvshow.py hdr.bin trk.bin first-cylinder"""
import sys
h, d, c0 = open(sys.argv[1], 'rb').read(), open(sys.argv[2], 'rb').read(), int(sys.argv[3])
print('recal', h[0x20:0x24].hex(' '), 'ST3 %02X' % h[0x24], 'prot %02X' % h[0x25], 'last recal', h[0x28:0x2b].hex(' '),
      'seek fail', h[0x2c:0x2e].hex(' '), 'tracks %d formats %d' % (h[0x30] | h[0x31] << 8, h[0x32] | h[0x33] << 8))
n = h[0x30] | h[0x31] << 8
for k in range(len(d) // 16):
    r = d[16 * k:16 * k + 16]
    if r[8] == 0:
        break
    if r[8] > 1 or k >= n:
        print('  cyl %2d head %d: formats %d, format %s%s, read %s' % (c0 + k // 2, k % 2, r[8], r[:3].hex(' '), ' (a timeout)' if r[7] == 0xff else '', r[9:12].hex(' ')))

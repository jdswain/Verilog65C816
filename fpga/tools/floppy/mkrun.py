#!/usr/bin/env python3
"""One secio run as Intel hex for mload: secio.hex (in the current directory)
plus its parameters.

    mkrun.py out.hex op base lbas [blob]

op: read, write or verify; base: the memory of the first sector (hex, 24
bit); lbas: the sectors, comma separated, a-b for a range; blob: a file
loaded at base too (the bytes to write or to verify against), padded with
zeros to whole sectors."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def rec(kind, addr, data):
    b = bytes([len(data), addr >> 8 & 0xFF, addr & 0xFF, kind]) + data
    return ':' + (b + bytes([-sum(b) & 0xFF])).hex().upper()


def hexlines(addr, data):
    """Intel hex records of data at a 24-bit address, with type 04 records
    for its upper 16 bits."""
    out, upper = [], None
    for i in range(0, len(data), 16):
        a = addr + i
        if a >> 16 != upper:
            upper = a >> 16
            out.append(rec(4, 0, bytes([0, upper])))
        out.append(rec(0, a & 0xFFFF, data[i:i + 16]))
    return out


def lbas(spec):
    out = []
    for part in spec.split(','):
        if '-' in part:
            a, b = part.split('-')
            out += range(int(a), int(b) + 1)
        else:
            out.append(int(part))
    return out


def main():
    out, op, base, spec = sys.argv[1:5]
    op = {'read': 0, 'write': 1, 'verify': 2}[op]
    base = int(base, 16)
    secs = lbas(spec) if not os.path.exists(spec) else lbas(open(spec).read().strip())
    assert len(secs) <= 512
    prog = [l.strip() for l in open('secio.hex')
            if l.strip() and not l.startswith(':00000001')]
    prm = bytes([op, 0]) + len(secs).to_bytes(2, 'little') + base.to_bytes(3, 'little') + bytes(9 + 32)
    lines = prog + hexlines(0x2F00, prm)
    lines += hexlines(0x3400, b''.join(s.to_bytes(2, 'little') for s in secs))
    if len(sys.argv) > 5:
        blob = open(sys.argv[5], 'rb').read()
        blob += bytes(-len(blob) % 512)
        assert len(blob) == 512 * len(secs), (len(blob), len(secs))
        lines += hexlines(base, blob)
    lines.append(':00000001FF')
    open(out, 'w').write('\n'.join(lines) + '\n')
    print('%s: %s, %d sectors at %06X' % (out, sys.argv[2], len(secs), base))


if __name__ == '__main__':
    main()

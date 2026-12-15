#!/usr/bin/env python3
"""fmtv's run file for cylinders a up to b: fvrun.py out.hex a b (fmtv.hex in
the current directory)"""
import sys
sys.path.insert(0, sys.path[0])
from mkrun import hexlines
out, a, b = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
prog = [l.strip() for l in open('fmtv.hex') if l.strip() and not l.startswith(':00000001')]
open(out, 'w').write('\n'.join(prog + hexlines(0x2F80, bytes([a, b])) + [':00000001FF']) + '\n')

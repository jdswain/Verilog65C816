#!/usr/bin/env python3
"""Memory out of the board with MiniMon's dm, to a file: dmread.py addr len out

addr and len in hex. Reads until the monitor's prompt comes back, then
parses the "AAAAAA: xx ..." lines."""
import os
import re
import sys
import time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))   # fpga/tools: board
import board

addr, n, out = int(sys.argv[1], 16), int(sys.argv[2], 16), sys.argv[3]
fd = board.open_port(board.find_port())
board.drain(fd, 0.3)
for c in ('dm %x %x\r' % (addr, n)).encode():
    os.write(fd, bytes([c]))
    time.sleep(0.02)
got, last = b'', time.time()
while time.time() - last < 3:
    try:
        d = os.read(fd, 65536)
        if d:
            got += d
            last = time.time()
    except BlockingIOError:
        time.sleep(0.02)
mem = {}
for m in re.finditer(rb'([0-9A-F]{6}): ((?:[0-9A-F]{2} {1,2}){1,16})', got):
    a = int(m.group(1), 16)
    for i, h in enumerate(m.group(2).split()):
        mem[a + i] = int(h, 16)
data = bytes(mem.get(addr + i, 0) for i in range(n))
missing = sum(1 for i in range(n) if addr + i not in mem)
open(out, 'wb').write(data)
print('%s: %d bytes from %06X, %d missing' % (out, n, addr, missing))

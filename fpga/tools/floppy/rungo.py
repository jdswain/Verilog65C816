#!/usr/bin/env python3
"""go ADDR in MiniMon and wait for its prompt to come back: rungo.py addr [secs]"""
import os, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))   # fpga/tools: board
import board

addr = sys.argv[1]
secs = float(sys.argv[2]) if len(sys.argv) > 2 else 60
fd = board.open_port(board.find_port())
board.drain(fd, 0.3)
for b in ('go ' + addr + '\r').encode():
    os.write(fd, bytes([b]))
    time.sleep(0.02)
t0 = time.time()
got = b''
while time.time() - t0 < secs:
    try:
        got += os.read(fd, 4096)
    except BlockingIOError:
        time.sleep(0.01)
    if got.rstrip().endswith(b'>'):
        break
print('%.1f s' % (time.time() - t0), repr(got[-30:]))

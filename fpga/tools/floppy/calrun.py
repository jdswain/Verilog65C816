#!/usr/bin/env python3
"""Run calib at $2000 (already loaded): the times between its a, b and c."""
import os, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))   # fpga/tools: board
import board
fd = board.open_port(board.find_port())
board.drain(fd, 0.3)
for b in b'go 2000\r':
    os.write(fd, bytes([b])); time.sleep(0.02)
t = {}
t0 = time.time()
while time.time() - t0 < 30 and 'c' not in t:
    try:
        d = os.read(fd, 1)
    except BlockingIOError:
        continue
    c = chr(d[0])
    if c in 'abc' and c not in t:
        t[c] = time.perf_counter()
print('a-b (10000) %.1f ms, b-c (20000) %.1f ms' % ((t['b'] - t['a']) * 1000, (t['c'] - t['b']) * 1000))
print('per count: %.4f ms' % ((t['c'] - t['b']) * 1000 / 20000))

#!/usr/bin/env python3
"""Wait for "done" on the board's serial port: waitdone.py [secs]"""
import os
import sys
import time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))   # fpga/tools: board
import board

secs = float(sys.argv[1]) if len(sys.argv) > 1 else 300
fd = board.open_port(board.find_port())
t0, got = time.time(), b''
while time.time() - t0 < secs and b'done' not in got:
    try:
        got += os.read(fd, 4096)
    except BlockingIOError:
        time.sleep(0.05)
print('%.1f s %s' % (time.time() - t0, 'done' if b'done' in got else 'NOT done: %r' % got[-40:]))

#!/usr/bin/env python3
"""The board's serial output to a file, with times: serlog.py out secs"""
import os, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))   # fpga/tools: board
import board
out, secs = sys.argv[1], float(sys.argv[2])
fd = board.open_port(board.find_port())
f = open(out, 'w')
t0 = time.time(); line = b''; last = t0
while time.time() - t0 < secs:
    try:
        d = os.read(fd, 4096)
    except BlockingIOError:
        if line and time.time() - last > 0.5:   # a line left unfinished: out now, marked
            f.write('%7.2f %s (part)\n' % (time.time() - t0, line.decode('latin1'))); f.flush(); line = b''
        time.sleep(0.01); continue
    last = time.time()
    for b in d:
        if b == 10:
            f.write('%7.2f %s\n' % (time.time() - t0, line.decode('latin1').rstrip('\r'))); f.flush(); line = b''
        else:
            line += bytes([b])
f.write('%7.2f %s (end)\n' % (time.time() - t0, line.decode('latin1'))); f.close()

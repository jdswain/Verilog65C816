#!/usr/bin/env python3
"""Hold the board at MiniMon after a reset: send a CR every 50 ms (the boot
ROM listens for one in its first fifth of a second) until the monitor's
'>' prompt, then exit and leave the port free. holdboot.py [seconds]"""
import os, sys, time
import board

secs = float(sys.argv[1]) if len(sys.argv) > 1 else 60
fd = board.open_port(board.find_port())
got = b''
end = time.time() + secs
while time.time() < end:
    os.write(fd, b'\r')
    time.sleep(0.05)
    try:
        got += os.read(fd, 4096)
    except BlockingIOError:
        pass
    if got.rstrip().endswith(b'>'):
        # quiet for a moment, so the last CRs' prompts are all in
        time.sleep(0.2)
        try:
            got += os.read(fd, 4096)
        except BlockingIOError:
            pass
        print(got.decode('latin-1').replace('\r', '')[-300:])
        print('MiniMon: at the prompt')
        sys.exit(0)
print(got.decode('latin-1').replace('\r', '')[-300:])
sys.exit('no prompt in %g s' % secs)

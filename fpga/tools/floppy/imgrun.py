#!/usr/bin/env python3
"""Write the image runs (img-lbasK.txt, img-blobK.bin, made by mkruns.py) with
secio, each then verified from the same memory: imgrun.py first last. Run in
the directory with the runs and secio.hex; the results are written there."""
import os, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
T = os.path.join(HERE, '..')   # fpga/tools: mload


def run(hexf, tag):
    t0 = time.time()
    m = subprocess.run(['python3', T + '/mload.py', hexf, '2000'], capture_output=True, text=True)
    if 'loaded' not in m.stdout + m.stderr:   # mload reports on stderr
        print('mload:', m.stdout[-300:], m.stderr[-300:], flush=True)
    out = subprocess.run(['python3', os.path.join(HERE, 'waitdone.py'), '400'], capture_output=True, text=True).stdout.strip()
    time.sleep(1)
    subprocess.run(['python3', os.path.join(HERE, 'dmread.py'), '2f10', '20', tag + '-prm.bin'], capture_output=True)
    subprocess.run(['python3', os.path.join(HERE, 'dmread.py'), '3a00', '200', tag + '-st.bin'], capture_output=True)
    p = open(tag + '-prm.bin', 'rb').read()
    st = open(tag + '-st.bin', 'rb').read()
    return out, p, st, time.time() - t0


for k in range(int(sys.argv[1]), int(sys.argv[2]) + 1):
    lb = [int(x) for x in open('img-lbas%d.txt' % k).read().split(',')]
    subprocess.run(['python3', os.path.join(HERE, 'mkrun.py'), 'w%d.hex' % k, 'write', '100000', 'img-lbas%d.txt' % k, 'img-blob%d.bin' % k], check=True, capture_output=True)
    subprocess.run(['python3', os.path.join(HERE, 'mkrun.py'), 'v%d.hex' % k, 'verify', '100000', 'img-lbas%d.txt' % k], check=True, capture_output=True)
    for op in ('w', 'v'):
        out, p, st, secs = run('%s%d.hex' % (op, k), 'r%s%d' % (op, k))
        failed, retries, st3, prot = p[0] | p[1] << 8, p[2] | p[3] << 8, p[4], p[5]
        mism, done = p[6] | p[7] << 8, p[8] | p[9] << 8
        bad = [(lb[i], '%02X' % st[i]) for i in range(len(lb)) if st[i]]
        print('run %d %s: %s, %.0f s, done %d/%d failed %d retries %d mismatched %d ST3 %02X%s; bad %s'
              % (k, 'write' if op == 'w' else 'verify', out, secs, done, len(lb), failed, retries, mism, st3,
                 ' PROTECTED' if prot else '', bad[:30]), flush=True)
        if prot:
            sys.exit(1)

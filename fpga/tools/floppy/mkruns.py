#!/usr/bin/env python3
"""The sectors of NEW that differ from OLD (the disk's content now), split
into runs of 512 for imgrun.py (img-lbasK.txt, img-blobK.bin, written to the
current directory):
mkruns.py old.img new.img"""
import os, sys
old = open(sys.argv[1], 'rb').read()
new = open(sys.argv[2], 'rb').read()
sec = lambda b, i: b[i * 512:(i + 1) * 512]
need = [i for i in range(2880) if sec(new, i) != sec(old, i)]
print(len(need), 'sectors differ')
for f in os.listdir('.'):
    if f.startswith('img-lbas') or f.startswith('img-blob'):
        os.remove(f)
for k, i in enumerate(range(0, len(need), 512)):
    r = need[i:i + 512]
    open('img-lbas%d.txt' % k, 'w').write(','.join(map(str, r)))
    open('img-blob%d.bin' % k, 'wb').write(b''.join(sec(new, l) for l in r))
    print('run %d: %d sectors, LBA %d-%d' % (k, len(r), r[0], r[-1]))

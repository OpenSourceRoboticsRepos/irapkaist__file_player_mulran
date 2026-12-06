#!/usr/bin/env python
"""Writes a tiny synthetic sequence in the MulRan layout (replication helper).
3 s: Ouster 10 Hz (64x1024 pts), radar 4 Hz (3360 range x 400 azimuth polar png), GPS 10 Hz, IMU 100 Hz."""
import os, sys
import numpy as np, cv2
seq = sys.argv[1]
sd = os.path.join(seq, 'sensor_data')
for d in ('Ouster', 'radar/polar'):
    os.makedirs(os.path.join(sd, d)) if not os.path.isdir(os.path.join(sd, d)) else None
t0 = 1565944761000000000; T = 3.0
rows = []
for i in range(int(T * 10)):
    t = t0 + int(i * 1e8) + 1234
    az = np.repeat(np.linspace(0, 2 * np.pi, 1024, endpoint=False), 64)
    el = np.tile(np.linspace(-0.29, 0.29, 64), 1024)
    r = 10 + i * 0.1
    pts = np.stack([r * np.cos(el) * np.cos(az), r * np.cos(el) * np.sin(az), r * np.sin(el),
                    np.full(az.shape, 100.0)], 1).astype(np.float32)
    pts.tofile(os.path.join(sd, 'Ouster', '%d.bin' % t)); rows.append((t, 'ouster'))
for i in range(int(T * 4)):
    t = t0 + int(i * 2.5e8) + 5678
    img = (np.random.RandomState(i).rand(3360, 400) * 60).astype(np.uint8)
    cv2.imwrite(os.path.join(sd, 'radar/polar', '%d.png' % t), img); rows.append((t, 'radar'))
with open(os.path.join(sd, 'gps.csv'), 'w') as f:
    for i in range(int(T * 10)):
        t = t0 + int(i * 1e8) + 999; rows.append((t, 'gps'))
        f.write('%d,36.37,127.36,50.0,%s\n' % (t, ','.join(['0.1'] * 9)))
with open(os.path.join(sd, 'xsens_imu.csv'), 'w') as f:
    for i in range(int(T * 100)):
        t = t0 + int(i * 1e7) + 77; rows.append((t, 'imu'))
        f.write('%d,0,0,0,1,0,0,0,0.01,0.02,0.03,0.1,0.2,9.8,0.3,0.1,0.5\n' % t)
with open(os.path.join(sd, 'data_stamp.csv'), 'w') as f:
    for t, n in sorted(rows):
        f.write('%d,%s\n' % (t, n))
with open(os.path.join(seq, 'global_pose.csv'), 'w') as f:
    for i in range(int(T * 100)):
        f.write('%d,1,0,0,%f,0,1,0,0,0,0,1,0\n' % (t0 + int(i * 1e7), i * 0.05))
print(seq)

#!/usr/bin/env python
"""Counts messages and measures rates of the file_player topics (replication helper).
Writes a JSON summary to argv[1] on SIGTERM/SIGINT, or after argv[2] seconds without messages."""
import json, sys, time, signal
import rospy
from sensor_msgs.msg import PointCloud2, Image, Imu, NavSatFix
from rosgraph_msgs.msg import Clock

TOPICS = {'/os1_points': PointCloud2, '/radar/polar': Image,
          '/imu/data_raw': Imu, '/gps/fix': NavSatFix}
stats = {t: {'count': 0, 'stamps': [], 'wall': [], 'info': None} for t in TOPICS}
clock_count = [0]

def cb(msg, topic):
    s = stats[topic]
    s['count'] += 1
    s['stamps'].append(msg.header.stamp.to_sec())
    s['wall'].append(time.time())
    if s['info'] is None:
        if isinstance(msg, PointCloud2):
            s['info'] = {'points': msg.width * msg.height, 'fields': [f.name for f in msg.fields],
                         'frame_id': msg.header.frame_id}
        elif isinstance(msg, Image):
            s['info'] = {'height': msg.height, 'width': msg.width, 'encoding': msg.encoding,
                         'frame_id': msg.header.frame_id}
        else:
            s['info'] = {'frame_id': msg.header.frame_id}

def summary():
    out = {'clock_msgs': clock_count[0]}
    for t, s in stats.items():
        d = {'count': s['count'], 'info': s['info']}
        if s['count'] > 1:
            st = sorted(s['stamps'])
            d['stamp_rate_hz'] = (len(st) - 1) / (st[-1] - st[0]) if st[-1] > st[0] else None
            d['wall_rate_hz'] = (len(s['wall']) - 1) / (s['wall'][-1] - s['wall'][0])
            d['first_stamp'] = st[0]; d['last_stamp'] = st[-1]
            d['out_of_order'] = sum(1 for a, b in zip(s['stamps'], s['stamps'][1:]) if b < a)
        out[t] = d
    return out

def main():
    rospy.init_node('topic_monitor', disable_signals=True)
    for t, ty in TOPICS.items():
        rospy.Subscriber(t, ty, cb, callback_args=t, queue_size=10000, buff_size=2**26)
    rospy.Subscriber('/clock', Clock, lambda m: clock_count.__setitem__(0, clock_count[0] + 1))
    done = [False]
    signal.signal(signal.SIGTERM, lambda *a: done.__setitem__(0, True))
    signal.signal(signal.SIGINT, lambda *a: done.__setitem__(0, True))
    idle = float(sys.argv[2]) if len(sys.argv) > 2 else 0  # optional: exit after <idle> s without data
    while not done[0]:
        time.sleep(0.1)
        if idle > 0:
            last = max([s['wall'][-1] for s in stats.values() if s['wall']] or [None])
            if last is not None and time.time() - last > idle:
                break
    with open(sys.argv[1], 'w') as f:
        json.dump(summary(), f, indent=1)
    rospy.signal_shutdown('done')

if __name__ == '__main__':
    main()

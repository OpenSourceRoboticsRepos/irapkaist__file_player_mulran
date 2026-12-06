#!/usr/bin/env python
"""Inspects the bag written by file_player's 'Save bag' (replication helper)."""
import sys, json, rosbag
bag = rosbag.Bag(sys.argv[1])
info = bag.get_type_and_topic_info()
out = {'topics': {}, 'duration_s': bag.get_end_time() - bag.get_start_time()}
for t, ti in info.topics.items():
    out['topics'][t] = {'type': ti.msg_type, 'count': ti.message_count, 'freq_hz': ti.frequency}
for t, m, _ in bag.read_messages(topics=['/Navtech/Polar']):
    out['radar_image'] = {'height': m.height, 'width': m.width, 'encoding': m.encoding}
    break
for t, m, _ in bag.read_messages(topics=['/gt']):
    p = m.pose.pose.position
    out['first_gt'] = [p.x, p.y, p.z]
    break
print(json.dumps(out, indent=1))

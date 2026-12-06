#!/bin/bash
# Headless MulRan file-player demo (replication helper). Prints "[demo] RESULT: PASS|FAIL".
set -o pipefail
source /opt/ros/melodic/setup.bash
source /catkin_ws/devel/setup.bash
PORT=${ROS_MASTER_PORT:-11311}
export ROS_MASTER_URI=http://localhost:$PORT ROS_HOSTNAME=localhost
PLAY_RATE=${PLAY_RATE:-5.0}
GUI_TEST=${GUI_TEST:-1}
OUT=${OUT_DIR:-/data/demo_out}; mkdir -p "$OUT"

roscore -p "$PORT" > "$OUT/roscore.log" 2>&1 &
for i in $(seq 30); do rosnode list >/dev/null 2>&1 && break; sleep 1; done

if [ "${SYNTHETIC:-0}" = 1 ]; then
  SEQ=/data/synthetic_seq; rm -rf "$SEQ"; python /demo/make_synthetic.py "$SEQ" >/dev/null
else
  SEQ=$(/demo/fetch_sample.sh /data | tail -1) || { echo "[demo] download failed"; echo "[demo] RESULT: FAIL"; exit 1; }
fi
SD=$SEQ/sensor_data
N_OUS=$(ls "$SD/Ouster" | wc -l); N_RAD=$(ls "$SD/radar/polar" | wc -l)
echo "[demo] sequence $SEQ: $(wc -l < "$SD/data_stamp.csv") data_stamp rows, $N_OUS Ouster .bin, $N_RAD radar .png, $(wc -l < "$SEQ/global_pose.csv") global_pose rows, gps rows $(wc -l < "$SD/gps.csv"), imu rows $(wc -l < "$SD/xsens_imu.csv")"
echo "[demo] host: $(nproc) cpus, load $(cut -d' ' -f1-3 /proc/loadavg)"

# 1) replay through the upstream ROSThread (Load -> Play) and record topic statistics
python /demo/topic_monitor.py "$OUT/topics.json" 8 & MON=$!
sleep 3
rm -f "$SEQ/output.bag"
rosrun file_player_headless file_player_headless "$SEQ" "$PLAY_RATE" 1 1 900 2>&1 | grep -v '^radar: ' | tee "$OUT/player.log"
wait $MON   # monitor exits 8 s after the last message (publisher threads may lag the dispatcher)
cat "$OUT/topics.json"
# 2) inspect the bag written by SaveRosbag()
python /demo/check_bag.py "$SEQ/output.bag" | tee "$OUT/bag.json"

# 3) optional: the real Qt GUI under Xvfb, driven with xdotool
GUI_OK=skip
if [ "$GUI_TEST" = 1 ]; then
  if /demo/gui_test.bash "$SEQ" "$OUT"; then GUI_OK=pass; else GUI_OK=fail; fi
fi

python3 - "$OUT/topics.json" "$OUT/bag.json" "$SD" "$SEQ" "$GUI_OK" <<'PY'
import json, sys, os
top = json.load(open(sys.argv[1])); bag = json.load(open(sys.argv[2])); sd = sys.argv[3]; seq = sys.argv[4]; gui = sys.argv[5]
rows = [l.strip().split(',') for l in open(os.path.join(sd, 'data_stamp.csv')) if l.strip()]
ous = set(os.listdir(os.path.join(sd, 'Ouster'))); rad = set(os.listdir(os.path.join(sd, 'radar/polar')))
exp_o = sum(1 for t, n in rows if n == 'ouster' and t + '.bin' in ous)
exp_r = sum(1 for t, n in rows if n == 'radar' and t + '.png' in rad)
def nlines(p): return sum(1 for l in open(p) if l.strip()) if os.path.exists(p) else 0
exp_g = min(sum(1 for t, n in rows if n == 'gps'), nlines(os.path.join(sd, 'gps.csv')))
exp_i = min(sum(1 for t, n in rows if n == 'imu'), nlines(os.path.join(sd, 'xsens_imu.csv')))
exp_gt = nlines(os.path.join(seq, 'global_pose.csv'))
o = top['/os1_points']; r = top['/radar/polar']; g = top['/gps/fix']; i = top['/imu/data_raw']
checks = []
def chk(name, ok, msg): checks.append(ok); print('[demo] %-28s %s  %s' % (name, 'OK ' if ok else 'BAD', msg))
chk('/os1_points count', o['count'] >= 0.98 * exp_o, '%d published / %d expected' % (o['count'], exp_o))
chk('/os1_points rate (stamps)', o.get('stamp_rate_hz') and abs(o['stamp_rate_hz'] - 10) < 1, '%.2f Hz (OS1-64: 10 Hz)' % (o.get('stamp_rate_hz') or 0))
chk('/os1_points points/scan', o['info'] and o['info']['points'] in (65536, 65537), '%s (64 x 1024 = 65536)' % (o['info'] and o['info']['points']))
chk('/radar/polar count', r['count'] >= 0.98 * exp_r, '%d published / %d expected' % (r['count'], exp_r))
chk('/radar/polar rate (stamps)', r.get('stamp_rate_hz') and abs(r['stamp_rate_hz'] - 4) < 0.5, '%.2f Hz (Navtech CIR204-H: 4 Hz)' % (r.get('stamp_rate_hz') or 0))
chk('/radar/polar image', r['info'] and sorted([r['info']['height'], r['info']['width']]) == [400, 3360], '%s (3360 range bins x 400 azimuths)' % r['info'])
chk('/gps/fix count', g['count'] >= 0.98 * exp_g, '%d / %d expected' % (g['count'], exp_g))
chk('/imu/data_raw count', i['count'] >= 0.98 * exp_i, '%d / %d expected' % (i['count'], exp_i))
bt = bag['topics']
chk('bag /Navtech/Polar', bt.get('/Navtech/Polar', {}).get('count') == len(rad), '%s / %d png' % (bt.get('/Navtech/Polar', {}).get('count'), len(rad)))
chk('bag /gt', bt.get('/gt', {}).get('count') == exp_gt, '%s / %d global_pose rows' % (bt.get('/gt', {}).get('count'), exp_gt))
print('[demo] wall-clock rates: os1 %.1f Hz, radar %.1f Hz' % (o.get('wall_rate_hz') or 0, r.get('wall_rate_hz') or 0))
print('[demo] GUI test (Xvfb+xdotool): %s' % gui)
ok = all(checks) and gui != 'fail'
print('[demo] RESULT: %s' % ('PASS' if ok else 'FAIL'))
sys.exit(0 if ok else 1)
PY
RC=$?
kill %1 2>/dev/null; sleep 1
exit $RC

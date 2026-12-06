#!/bin/bash
# Drives the real Qt GUI (rosrun file_player file_player) under Xvfb with xdotool:
# Load (types the sequence dir into the Qt directory dialog) -> Speed -> Play -> Save bag.
# Coordinates are those of the 668x207 window defined in src/mainwindow.ui.
# usage: gui_test.bash <seq_dir> <out_dir>   (needs a running roscore / ROS_MASTER_URI)
SEQ=$1; OUT=$2; SPEED=${GUI_SPEED:-2.0}
export DISPLAY=:99
Xvfb :99 -screen 0 1280x800x24 >/dev/null 2>&1 & XVFB=$!
sleep 2
rosrun file_player file_player > "$OUT/gui_player.log" 2>&1 & PL=$!
WID=""
for i in $(seq 30); do WID=$(xdotool search --name "^File Player$" 2>/dev/null | head -1); [ -n "$WID" ] && break; sleep 1; done
fail() { echo "[gui] FAIL: $*"; import -window root "$OUT/gui_fail.png" 2>/dev/null; kill $PL $XVFB 2>/dev/null; exit 1; }
[ -n "$WID" ] || fail "window not found"
click() { xdotool mousemove --window "$WID" "$1" "$2" click 1; }
echo "[gui] window $WID found; Load"
click 500 70
for i in $(seq 20); do xdotool search --name "Find Directory" >/dev/null 2>&1 && break; sleep 0.5; done
sleep 1; xdotool type --delay 20 "$SEQ"; sleep 0.5; xdotool key Return
for i in $(seq 60); do grep -q "IMU data are loaded" "$OUT/gui_player.log" && break; sleep 1; done
grep -q "IMU data are loaded" "$OUT/gui_player.log" || fail "sequence not loaded"
echo "[gui] loaded; speed $SPEED; Play"
xdotool mousemove --window "$WID" 615 141 click --repeat 3 1; xdotool key ctrl+a; xdotool type "$SPEED"; xdotool key Tab
python /demo/topic_monitor.py "$OUT/gui_topics.json" 8 & MON=$!
sleep 3; click 500 101
wait $MON
import -window root "$OUT/gui_after_play.png"
echo "[gui] Save bag"
rm -f "$SEQ/output.bag"
click 606 70
for i in $(seq 300); do grep -q "rosbag stored at" "$OUT/gui_player.log" && break; sleep 1; done
grep -q "rosbag stored at" "$OUT/gui_player.log" || fail "bag not written"
sleep 1; import -window root "$OUT/gui_after_savebag.png"
python /demo/check_bag.py "$SEQ/output.bag" > "$OUT/gui_bag.json"
click 617 181; sleep 2   # Quit
kill $PL 2>/dev/null; kill $XVFB 2>/dev/null
python3 - "$OUT/gui_topics.json" "$OUT/gui_bag.json" "$SEQ" <<'PY'
import json, sys, os
t = json.load(open(sys.argv[1])); b = json.load(open(sys.argv[2])); seq = sys.argv[3]
n_o = len(os.listdir(os.path.join(seq, 'sensor_data/Ouster'))); n_r = len(os.listdir(os.path.join(seq, 'sensor_data/radar/polar')))
o, r = t['/os1_points']['count'], t['/radar/polar']['count']
nb = b['topics'].get('/Navtech/Polar', {}).get('count', 0)
print('[gui] GUI playback: /os1_points %d (files %d), /radar/polar %d (files %d), /gps/fix %d, /imu/data_raw %d; bag /Navtech/Polar %d, /gt %s'
      % (o, n_o, r, n_r, t['/gps/fix']['count'], t['/imu/data_raw']['count'], nb, b['topics'].get('/gt', {}).get('count')))
ok = o >= 0.98 * (n_o - 1) and r >= 0.98 * n_r and nb == n_r
print('[gui] %s' % ('PASS' if ok else 'FAIL'))
sys.exit(0 if ok else 1)
PY

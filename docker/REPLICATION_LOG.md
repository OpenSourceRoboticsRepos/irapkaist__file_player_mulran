---
venue: ICRA
year: 2020
repo: irapkaist__file_player_mulran
url: https://github.com/irapkaist/file_player_mulran
commit: dfc46fb
paper: "MulRan: Multimodal Range Dataset for Urban Place Recognition"
languages: C++ (Qt5/ROS), MATLAB (one radar-format conversion utility)
ros: ROS 1 Melodic
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, .dockerignore, docker/run_demo.bash, docker/fetch_sample.sh, docker/make_synthetic.py, docker/topic_monitor.py, docker/check_bag.py, docker/gui_test.bash, docker/file_player_headless/ (package.xml, CMakeLists.txt, src/main.cpp)
base_image: osrf/ros:melodic-desktop-full
gpu_required: "no"
data: downloaded official MulRan "ParkingLot" sample (public Google Drive folder, no form; Ouster.zip 0.65 GB + polar.zip 0.2 GB + CSVs); plus synthetic 3 s sequence for GPS/IMU
demo: replays the ParkingLot sample through the unmodified player code (headless driver at 5x and the real Qt GUI under Xvfb driven by xdotool at 2x), counts/rates all topics and checks the "Save bag" rosbag
run_command: docker build --progress=plain -t osrr/irapkaist__file_player_mulran:demo . && docker run --rm --name osrr_mulran -e ROS_DOMAIN_ID=244 -e ROS_MASTER_PORT=11544 -v <data_dir>:/data osrr/irapkaist__file_player_mulran:demo
result: success
result_detail: "ParkingLot sample (119.5 s): /os1_points 1176/1176 scans at 10.00 Hz, 65537 pts each; /radar/polar 477/477 at 3.99 Hz, 3360x400 mono8; Save bag: 477 /Navtech/Polar + 10093 /gt; GUI (Xvfb+xdotool) same counts; synthetic GPS/IMU 30/30, 300/300; RESULT: PASS"
fixes: empty gps.csv/xsens_imu.csv created for the pre-2020-11 sample (player fopen()s them unconditionally); Qt5 dev/OpenGL packages added; headless driver links unmodified ROSThread.cpp and waits for publisher-thread queues to drain before exit (lagging Ouster thread at 5x lost ~50% of scans otherwise); Drive downloads via curl drive.usercontent.google.com
image_size: 2.79 GB
build_minutes: 1
work_minutes: 25
date: "2026-12-06"
---

## Summary
The MulRan file player (Qt5 + ROS Melodic) builds in Docker and replays real MulRan data correctly.
The paper's main sequences (DCC, KAIST, Riverside, Sejong) are only available after a Google request
form (https://forms.gle/..., linked from https://sites.google.com/view/mulran-pr/download), which was not
filled in. However the same download page links a **public sample sequence "ParkingLot"** (Google Drive
folder, no form/registration), which was downloaded (~0.85 GB zipped, LiDAR + radar polar + CSVs) and
played headless. All 1176 Ouster scans and 477 radar scans were published with the dataset's sensor
rates (10 Hz OS1-64, 4 Hz Navtech), and the "Save bag" function produced a bag with all radar scans and
all ground-truth poses. The real GUI was also driven under Xvfb (Load / Speed / Play / Save bag) with
identical results. GPS/IMU publishing (absent from the sample) was exercised on a synthetic sequence.

## Repository
- `src/main.cpp`, `src/mainwindow.*` (Qt GUI), `src/ROSThread.*` (CSV parsing, timeline dispatcher,
  per-sensor publisher threads, `SaveRosbag()`), `launch/file_player.launch`, `utils/mulran2oxfordFormat.m`.
- No tests, no Docker files upstream. Branch `master` = Melodic (upstream also has a `noetic` branch, not cloned).

## Steps
1. Read the code. Inputs: `<seq>/sensor_data/{data_stamp.csv,gps.csv,xsens_imu.csv,Ouster/*.bin,radar/polar/*.png}`
   and `<seq>/global_pose.csv`. Topics `/os1_points`, `/radar/polar`, `/imu/data_raw`, `/gps/fix`, `/clock`.
2. Data access check: download page has only a "Download Request Form" for the full sequences, but a
   ParkingLot sample in a public Drive folder. Listed it with gdown (`--json`), downloaded data_stamp.csv,
   global_pose.csv, navtech/ouster stamp CSVs, polar.zip (200 MB), Ouster.zip (654 MB). The radar-ray zip
   was not needed. In-container fetcher uses `curl https://drive.usercontent.google.com/download?id=...&confirm=t`.
3. The sample predates the IMU/GPS release; `Ready()` does `fopen(gps.csv)`+`fscanf` without a NULL check,
   so `fetch_sample.sh` creates empty `gps.csv`/`xsens_imu.csv` (the download page suggests an old
   commit instead; empty files are equivalent and keep current HEAD).
4. Dockerfile on `osrf/ros:melodic-desktop-full` + qtbase5-dev, libqt5opengl5-dev, camera_info_manager,
   eigen_conversions, Xvfb, xdotool, imagemagick; `catkin_make -j3`. Upstream package built without changes
   (only CMP0046 warnings about the non-existent `file_player_msgs_generate_messages_cpp` dependency).
5. Headless driver `docker/file_player_headless`: first build failed (`QLabel: No such file` -> added
   Qt5Widgets). It compiles the unmodified `src/ROSThread.cpp` and calls Ready(), sets play_flag_/play_rate_,
   and SaveRosbag(), exactly like the Load/Play/Save-bag buttons.
6. First run: everything OK except my image-shape check (images are 3360 rows x 400 cols, not 400x3360).
   Second run: headless only 596/1176 Ouster scans: the Ouster publisher thread (load 1 MB .bin + toROSMsg)
   lags the dispatcher at 5x (~19-50 Hz achievable on this loaded host), and the driver exited after Save bag
   while its queue was still full. Fixed by waiting for the per-sensor queues to drain (driver accesses the
   private DataThread members via `#define private public`; upstream files untouched). The upstream GUI does
   not drop anything either (queue 1000) - it simply publishes late at high speeds.
7. GUI test: Xvfb 1280x800, window "File Player" 668x207; xdotool clicks Load (500,70), types the path into
   the Qt "Find Directory" dialog + Return, sets Speed 2.00, clicks Play (500,101), waits for the topics
   to go idle, clicks Save bag (606,70), waits for "rosbag stored at", screenshots, Quit.
8. Synthetic sequence (3 s; 30 Ouster, 12 radar, 30 GPS, 300 IMU lines with 17 columns) to exercise GPS/IMU.

## Result
Real ParkingLot sample, PLAY_RATE=5 (host load ~9 on 16 CPUs; run 2m08s incl. GUI test):
```
[demo] sequence /data/ParkingLot: 182377 data_stamp rows, 1176 Ouster .bin, 477 radar .png, 10093 global_pose rows, gps rows 0, imu rows 0
[headless] initial_stamp=1565944761445227014 last_stamp=1565944880915833940 duration_s=119.471
[headless] Playback finished, wall_s=23.9261
[headless] Publisher queues drained, wall_s=26.2288
[gui] GUI playback: /os1_points 1176 (files 1176), /radar/polar 477 (files 477), /gps/fix 0, /imu/data_raw 0; bag /Navtech/Polar 477, /gt 10093
[gui] PASS
[demo] /os1_points count            OK   1176 published / 1176 expected
[demo] /os1_points rate (stamps)    OK   10.00 Hz (OS1-64: 10 Hz)
[demo] /os1_points points/scan      OK   65537 (64 x 1024 = 65536)
[demo] /radar/polar count           OK   477 published / 477 expected
[demo] /radar/polar rate (stamps)   OK   3.99 Hz (Navtech CIR204-H: 4 Hz)
[demo] /radar/polar image           OK   {'width': 400, 'encoding': 'mono8', 'frame_id': 'radar_polar', 'height': 3360} (3360 range bins x 400 azimuths)
[demo] bag /Navtech/Polar           OK   477 / 477 png
[demo] bag /gt                      OK   10093 / 10093 global_pose rows
[demo] wall-clock rates: os1 45.4 Hz, radar 19.3 Hz
[demo] GUI test (Xvfb+xdotool): pass
[demo] RESULT: PASS
```
Bag: `/Navtech/Polar` 477 msgs at 3.99 Hz, `/gt` nav_msgs/Odometry 10093 msgs at ~98 Hz (UTM, first pose
353087.59 E, 4025695.57 N, 19.33 m), duration 118.5 s. Point fields x,y,z,intensity,t,ring.
Synthetic (PLAY_RATE=1): /gps/fix 30/30 at 10 Hz, /imu/data_raw 300/300 at 100 Hz, all checks OK, GUI PASS.

## How to reproduce
```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/irapkaist__file_player_mulran.git
cd irapkaist__file_player_mulran
docker build --progress=plain -t osrr/irapkaist__file_player_mulran:demo .
docker run --rm --name osrr_mulran -e ROS_DOMAIN_ID=244 -e ROS_MASTER_PORT=11544 \
    -v /data/ecervera/replication_scratch/irapkaist__file_player_mulran/data:/data osrr/irapkaist__file_player_mulran:demo
# synthetic GPS/IMU check:   add -e SYNTHETIC=1 -e PLAY_RATE=1.0
# skip the GUI part:         add -e GUI_TEST=0
```
Outputs (topics.json, bag.json, gui_*.png, logs) go to `/data/demo_out`. Build logs and runs:
`/data/ecervera/replication_scratch/irapkaist__file_player_mulran/`.

## Limitations / notes
- The paper's evaluation sequences (DCC/KAIST/Riverside/Sejong 01-03) require the request form and were not
  used; the ParkingLot sample is the official public sample from the same page, but it has no GPS/IMU files
  (those paths were only checked on synthetic data). No place-recognition results are part of this repo.
- The player is a tool; "replication" here means correct replay of the dataset format: counts and sensor rates
  match the dataset description (OS1-64 64x1024 @10 Hz, Navtech 400 azimuths x 3360 bins @4 Hz).
- Upstream quirks observed: every cloud has 65537 points (the `while(!eof)` reader appends a duplicate/garbage
  last point); one ParkingLot .bin is empty (still published as a 1-point cloud); radar prefetch path misses
  `sensor_data/` (harmless, falls back to direct load); `magnet_pub_` is never advertised; at high Speed the
  Ouster thread falls behind the clock (messages keep correct header stamps but are published late);
  Save bag writes only radar + ground truth (as the README states).
- `utils/mulran2oxfordFormat.m` (MATLAB) was not run.
- CPU only; GPU not needed.

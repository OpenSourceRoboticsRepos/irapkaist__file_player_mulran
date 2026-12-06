# CLAUDE.md

## What this is
`file_player` is the ROS 1 (catkin) Qt5 GUI that replays the MulRan dataset (ICRA 2020,
"MulRan: Multimodal Range Dataset for Urban Place Recognition") from its raw files as ROS topics,
and can convert a sequence's radar scans + ground truth into a rosbag ("Save bag"). This branch
(`master`) targets ROS Melodic; upstream keeps a separate `noetic` branch.
`utils/mulran2oxfordFormat.m` (MATLAB) converts radar "ray" CSVs to the Oxford Radar RobotCar format.

## Dataset layout expected (selected with the Load button)
```
<seq>/global_pose.csv                       # t_ns, 3x4 SE(3) row-major (UTM), used by Save bag
<seq>/sensor_data/data_stamp.csv            # t_ns,<sensor> - master timeline (ouster/radar/imu/gps/...)
<seq>/sensor_data/gps.csv                   # t,lat,lon,alt,cov[9]   (must exist, may be empty)
<seq>/sensor_data/xsens_imu.csv             # t,q(4),euler(3)[,gyro(3),acc(3),mag(3)] (must exist)
<seq>/sensor_data/Ouster/<t_ns>.bin         # float32 x,y,z,intensity, 64x1024 points
<seq>/sensor_data/radar/polar/<t_ns>.png    # 3360 range bins x 400 azimuths, mono8
```

## Topics published
`/os1_points` (PointCloud2, fields x y z intensity t ring, frame `ouster`), `/radar/polar` (Image mono8,
frame `radar_polar`), `/imu/data_raw` (Imu), `/gps/fix` (NavSatFix), `/clock`. Subscribes
`/file_player_start`, `/file_player_stop` (std_msgs/Bool, auto start/stop). Save bag writes
`<seq>/output.bag` with `/Navtech/Polar` (all radar PNGs) and `/gt` (nav_msgs/Odometry from global_pose.csv).

## Build / run (native)
```
mkdir -p ws/src && ln -s $PWD ws/src/file_player && cd ws && catkin_make
source devel/setup.bash && roslaunch file_player file_player.launch   # then Load a <seq> dir
```

## Architecture
- `src/main.cpp`: ros::init + QApplication + MainWindow.
- `src/mainwindow.{cpp,h,ui}`: buttons Load/Play/Pause/Save bag/Quit, speed spin box, loop/skip/auto-start, slider.
- `src/ROSThread.{cpp,h}`: all logic. `Ready()` parses CSVs and lists files; `DataStampThread` walks
  data_stamp.csv against a 10 kHz ROS timer scaled by the play rate and pushes stamps to per-sensor
  `DataThread` queues (`include/file_player/datathread.h`); `OusterThread`/`RadarpolarThread`/`GpsThread`/
  `ImuThread` load and publish (with one-file prefetch). `SaveRosbag()` implements Save bag.
- Quirks: the `.bin` reader's `while(!eof)` adds one spurious point (65537 per scan); the radar prefetch
  path lacks `sensor_data/` so it always falls back to loading the current file; `magnet_pub_` is never
  advertised; gps.csv/xsens_imu.csv are fopen()ed unconditionally (missing file -> crash).

## Docker (replication)
- `Dockerfile` (osrf/ros:melodic-desktop-full + Qt5 dev, Xvfb, xdotool) builds `file_player` and
  `docker/file_player_headless` (a driver that compiles the unmodified `src/ROSThread.cpp` and calls the
  same entry points as the GUI buttons: Ready -> play_flag_ -> SaveRosbag).
- `docker/run_demo.bash` (default CMD): downloads the public "ParkingLot" sample (`docker/fetch_sample.sh`,
  ~0.85 GB, no form) into `/data`, replays it headless at `PLAY_RATE` (default 5x), records counts/rates with
  `docker/topic_monitor.py`, checks `output.bag` with `docker/check_bag.py`, then (`GUI_TEST=1`) drives the real
  GUI under Xvfb with `docker/gui_test.bash`; prints `[demo] RESULT: PASS|FAIL`. `SYNTHETIC=1` uses
  `docker/make_synthetic.py` instead (3 s with GPS/IMU, which the sample lacks).
```
docker build --progress=plain -t osrr/irapkaist__file_player_mulran:demo .
docker run --rm --name osrr_mulran -e ROS_DOMAIN_ID=244 -e ROS_MASTER_PORT=11544 \
    -v /path/to/mulran_data:/data osrr/irapkaist__file_player_mulran:demo
```

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/irapkaist__file_player_mulran:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/irapkaist__file_player_mulran:demo osrr/irapkaist__file_player_mulran:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).

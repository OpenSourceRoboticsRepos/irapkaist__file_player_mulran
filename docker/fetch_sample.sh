#!/bin/bash
# Downloads the public MulRan "ParkingLot" sample (Google Drive folder linked on
# https://sites.google.com/view/mulran-pr/download, no request form for this sample) and
# arranges it in the layout the file player expects:
#   <seq>/global_pose.csv
#   <seq>/sensor_data/{data_stamp.csv,gps.csv,xsens_imu.csv,Ouster/*.bin,radar/polar/*.png}
# The sample predates the IMU/GPS release (2020-11-19): it has no gps.csv/xsens_imu.csv, so
# empty files are created (the current player fopen()s them unconditionally).
# usage: fetch_sample.sh <data_root>  -> prints the sequence dir on the last line
set -e
ROOT=${1:-/data}
DL=$ROOT/download; SEQ=$ROOT/ParkingLot
mkdir -p "$DL"
get() {  # id name
  if [ ! -s "$DL/$2" ]; then
    echo "[fetch] $2" >&2
    curl -sSL --retry 3 -o "$DL/$2.part" \
      "https://drive.usercontent.google.com/download?id=$1&export=download&confirm=t"
    mv "$DL/$2.part" "$DL/$2"
  fi
}
get 1kLW7T_VTfCj2LMQdzpKETFUgq9woE30I data_stamp.csv
get 1F9UjrP45ky36USw_W3Lj5snLtJm1zNzV global_pose.csv
get 1p3DoiRdScPpsd6-rUhMEqb7zk8gg6EAL navtech_top_stamp.csv
get 19ky2E_yDOZd5oAmfFjIrdFjXIX10682s ouster_front_stamp.csv
get 1JGPX-Gk6cThqB5_xQ-2LvK0dvXwx5GkH polar.zip
get 1KpudsH3SnhiIHRkjBNPM8jbbjNOcB7cJ Ouster.zip
if [ ! -f "$SEQ/.ready" ]; then
  echo "[fetch] unpacking into $SEQ" >&2
  rm -rf "$SEQ"; mkdir -p "$SEQ/sensor_data/radar"
  cp "$DL/global_pose.csv" "$SEQ/"
  cp "$DL/data_stamp.csv" "$DL/navtech_top_stamp.csv" "$DL/ouster_front_stamp.csv" "$SEQ/sensor_data/"
  : > "$SEQ/sensor_data/gps.csv"; : > "$SEQ/sensor_data/xsens_imu.csv"
  unzip -q "$DL/polar.zip" -d "$SEQ/sensor_data/radar"
  unzip -q "$DL/Ouster.zip" -d "$SEQ/sensor_data"
  touch "$SEQ/.ready"
fi
echo "$SEQ"

# MulRan file player (ICRA 2020, "MulRan: Multimodal Range Dataset for Urban Place Recognition")
# ROS 1 Melodic (the master branch targets Melodic; a separate upstream 'noetic' branch exists).
#
# Build:
#   docker build --progress=plain -t osrr/irapkaist__file_player_mulran:demo .
#
# Demo (headless; downloads the public MulRan "ParkingLot" sample, ~0.8 GB zipped, from the
# Google Drive folder linked on the MulRan download page - no form needed for this sample -
# replays it through the upstream player code, measures topic rates/counts and writes a rosbag
# with the player's "Save bag" function). Keep the data in a host volume to download only once:
#   docker run --rm --name osrr_mulran -e ROS_DOMAIN_ID=244 -e ROS_MASTER_PORT=11544 \
#       -v /path/to/mulran_data:/data osrr/irapkaist__file_player_mulran:demo
#   -> prints "[demo] RESULT: PASS|FAIL"
#
# Options (env): PLAY_RATE (default 5.0), GUI_TEST=1|0 (also launch the real Qt GUI under Xvfb and
#   drive Load/Play/Save-bag with xdotool; default 1), SYNTHETIC=1 (skip the download and use a
#   tiny generated sequence in the MulRan layout).
#
# Your own (form-requested) MulRan sequence, with the GUI on the host X server:
#   xhost +local:docker
#   docker run --rm -it -e DISPLAY=$DISPLAY -v /tmp/.X11-unix:/tmp/.X11-unix -v /path/KAIST01:/seq \
#       osrr/irapkaist__file_player_mulran:demo bash -c 'roscore & sleep 3; rosrun file_player file_player'
FROM osrf/ros:melodic-desktop-full

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        qtbase5-dev libqt5opengl5-dev libglu1-mesa-dev \
        ros-melodic-camera-info-manager ros-melodic-eigen-conversions \
        xvfb xdotool x11-utils x11-apps imagemagick \
        unzip ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /catkin_ws
COPY . /catkin_ws/src/file_player
COPY docker/file_player_headless /catkin_ws/src/file_player_headless
RUN rm -rf /catkin_ws/src/file_player/docker/file_player_headless \
    && . /opt/ros/melodic/setup.sh \
    && catkin_make -DCMAKE_BUILD_TYPE=Release -j3

ENV ROS_MASTER_PORT=11311
COPY docker/run_demo.bash docker/fetch_sample.sh docker/make_synthetic.py docker/topic_monitor.py docker/check_bag.py docker/gui_test.bash /demo/
RUN chmod +x /demo/*
CMD ["/demo/run_demo.bash"]

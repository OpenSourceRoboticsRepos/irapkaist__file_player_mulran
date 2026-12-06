// Headless driver for the MulRan file_player (replication helper, not upstream).
// It instantiates the upstream ROSThread exactly as MainWindow does and calls the
// same entry points the GUI buttons call:
//   Load     -> data_folder_path_ = <dir>; Ready()
//   Play     -> play_flag_ = true; pause_flag_ = false   (play_rate_ = Speed box)
//   Save bag -> SaveRosbag()
// usage: file_player_headless <sequence_dir> [rate=1.0] [save_bag=1] [play=1] [timeout_s=600]
#include <QCoreApplication>
#include <QMutex>
#include <chrono>
#include <cstdlib>
#include <unistd.h>
// Pull in the heavy headers first, then expose ROSThread's private DataThread members so the
// driver can wait until the per-sensor publisher threads have drained their queues.
#include <QObject>
#include <QThread>
#include <ros/ros.h>
#include <rosbag/bag.h>
#include <cv_bridge/cv_bridge.h>
#include <pcl_conversions/pcl_conversions.h>
#include <pcl/point_cloud.h>
#include <pcl/point_types.h>
#include <Eigen/Dense>
#include <map>
#include <queue>
#define private public
#include "ROSThread.h"
#undef private

int main(int argc, char **argv)
{
  ros::init(argc, argv, "file_player");
  ros::NodeHandle nh;
  QCoreApplication app(argc, argv);
  if (argc < 2) { std::cerr << "usage: file_player_headless <seq_dir> [rate] [save_bag] [play] [timeout_s]" << std::endl; return 2; }
  std::string dir = argv[1];
  double rate   = argc > 2 ? atof(argv[2]) : 1.0;
  bool save_bag = argc > 3 ? atoi(argv[3]) != 0 : true;
  bool play     = argc > 4 ? atoi(argv[4]) != 0 : true;
  double tmax   = argc > 5 ? atof(argv[5]) : 600.0;

  QMutex mutex;
  ROSThread *t = new ROSThread(nullptr, &mutex);
  t->play_flag_ = false;   // MainWindow initialises these in FilePathSet()
  t->pause_flag_ = false;
  t->start();              // MainWindow ctor: my_ros_->start()
  t->ros_initialize(nh);   // main.cpp: w.RosInit(nh)

  std::cout << "[headless] Load " << dir << std::endl;
  t->data_folder_path_ = dir;
  t->Ready();
  std::cout << "[headless] initial_stamp=" << t->initial_data_stamp_ + 1
            << " last_stamp=" << t->last_data_stamp_ + 1
            << " duration_s=" << (t->last_data_stamp_ - t->initial_data_stamp_) * 1e-9 << std::endl;

  if (play) {
    sleep(2);  // let subscribers connect
    t->play_rate_ = rate;
    std::cout << "[headless] Play at rate " << rate << std::endl;
    auto t0 = std::chrono::steady_clock::now();
    t->play_flag_ = true;
    usleep(200000);
    // DataStampThread sets play_flag_=false when the last stamp has been dispatched
    while (t->play_flag_ && ros::ok()) {
      usleep(50000);
      double el = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
      if (el > tmax) { std::cout << "[headless] TIMEOUT" << std::endl; break; }
    }
    double el = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
    std::cout << "[headless] Playback finished, wall_s=" << el << std::endl;
    // the dispatcher only queues stamps; the Ouster/radar threads may lag behind it
    while (!(t->ouster_thread_.data_queue_.empty() && t->radarpolar_thread_.data_queue_.empty()
             && t->gps_thread_.data_queue_.empty() && t->imu_thread_.data_queue_.empty())) {
      usleep(50000);
      double e2 = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
      if (e2 > tmax) { std::cout << "[headless] TIMEOUT while draining" << std::endl; break; }
    }
    el = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
    std::cout << "[headless] Publisher queues drained, wall_s=" << el << std::endl;
    sleep(2);
  }
  if (save_bag) {
    std::cout << "[headless] Save bag" << std::endl;
    t->SaveRosbag();
  }
  std::cout << "[headless] done" << std::endl;
  std::cout.flush();
  // ROSThread's destructor would block in DataStampThread's "wait for replay" loop
  // (same behaviour as the GUI after the end of a sequence); exit directly.
  _exit(0);
}

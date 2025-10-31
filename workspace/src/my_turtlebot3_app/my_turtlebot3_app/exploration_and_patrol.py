#!/usr/bin/env python3
"""
探索 + 地図作成 → 巡回走行プログラム

フェーズ1: 地図なしで探索しながらSLAMで地図作成
フェーズ2: 作成した地図で繰り返し巡回走行
"""

import rclpy
from rclpy.node import Node
from rclpy.action import ActionClient
from sensor_msgs.msg import LaserScan
from geometry_msgs.msg import Twist, PoseStamped
from nav_msgs.msg import Odometry
from nav2_msgs.action import NavigateToPose
import numpy as np
import math
import subprocess
import time
import os


class ExplorationAndPatrol(Node):
    def __init__(self):
        super().__init__('exploration_and_patrol')
        
        # パラメータ
        self.declare_parameter('exploration_duration', 180)  # 探索時間（秒）
        self.declare_parameter('min_waypoints', 10)          # 最小ウェイポイント数
        self.declare_parameter('waypoint_distance', 1.0)     # ウェイポイント間の最小距離
        self.declare_parameter('obstacle_distance', 0.25)    # 障害物検出距離（デフォルト25cm）
        self.declare_parameter('linear_speed', 0.15)         # 前進速度（デフォルト0.15m/s）
        self.declare_parameter('angular_speed', 0.8)         # 回転速度（デフォルト0.8rad/s）

        self.exploration_duration = self.get_parameter('exploration_duration').value
        self.min_waypoints = self.get_parameter('min_waypoints').value
        self.waypoint_distance = self.get_parameter('waypoint_distance').value
        self.obstacle_distance = self.get_parameter('obstacle_distance').value
        self.linear_speed = self.get_parameter('linear_speed').value
        self.angular_speed = self.get_parameter('angular_speed').value

        # 状態管理
        self.phase = 'EXPLORATION'  # EXPLORATION or PATROL
        self.start_time = self.get_clock().now()
        
        # スタック検出用
        self.last_position = None
        self.stuck_counter = 0
        self.stuck_threshold = 20  # 2秒間（0.1秒×20）動かなければスタック

        # センサーデータ
        self.scan_data = None
        self.current_pose = None
        
        # ウェイポイント記録
        self.waypoints = []
        self.last_waypoint_pose = None
        
        # パブリッシャー/サブスクライバー（探索フェーズ用）
        self.cmd_vel_pub = self.create_publisher(Twist, 'cmd_vel', 10)
        self.scan_sub = self.create_subscription(
            LaserScan,
            'scan',
            self.scan_callback,
            10
        )
        self.odom_sub = self.create_subscription(
            Odometry,
            'odom',
            self.odom_callback,
            10
        )

        # タイマー
        self.control_timer = self.create_timer(0.1, self.control_loop)
        self.check_timer = self.create_timer(5.0, self.check_exploration_status)
        
        self.get_logger().info('='*50)
        self.get_logger().info('Exploration and Patrol Node Started!')
        self.get_logger().info('='*50)
        self.get_logger().info(f'Phase: {self.phase}')
        self.get_logger().info(f'Exploration duration: {self.exploration_duration}s')
        self.get_logger().info(f'Minimum waypoints: {self.min_waypoints}')
        self.get_logger().info(f'Obstacle distance: {self.obstacle_distance}m')
        self.get_logger().info(f'Linear speed: {self.linear_speed}m/s')
        self.get_logger().info(f'Angular speed: {self.angular_speed}rad/s')
        self.get_logger().info('='*50)
        self.get_logger().info('')
        self.get_logger().info('🗺️  Starting exploration with SLAM...')
        self.get_logger().info('💡 Optimized for narrow passages (柱間1m対応)')
        self.get_logger().info('')
    
    def scan_callback(self, msg):
        """LiDARデータを受信"""
        self.scan_data = msg
    
    def odom_callback(self, msg):
        """Odometryデータを受信"""
        self.current_pose = msg.pose.pose
        
        # ウェイポイント記録（一定距離移動したら記録）
        if self.phase == 'EXPLORATION':
            self.record_waypoint()
    
    def record_waypoint(self):
        """現在位置をウェイポイントとして記録"""
        if self.current_pose is None:
            return
        
        # 最後のウェイポイントから一定距離離れていたら記録
        if self.last_waypoint_pose is None:
            distance = float('inf')
        else:
            dx = self.current_pose.position.x - self.last_waypoint_pose.position.x
            dy = self.current_pose.position.y - self.last_waypoint_pose.position.y
            distance = math.sqrt(dx**2 + dy**2)
        
        if distance >= self.waypoint_distance:
            # ウェイポイントを記録
            waypoint = {
                'x': self.current_pose.position.x,
                'y': self.current_pose.position.y,
                'z': self.current_pose.position.z,
                'qx': self.current_pose.orientation.x,
                'qy': self.current_pose.orientation.y,
                'qz': self.current_pose.orientation.z,
                'qw': self.current_pose.orientation.w,
            }
            self.waypoints.append(waypoint)
            self.last_waypoint_pose = self.current_pose
            
            self.get_logger().info(
                f'📍 Waypoint {len(self.waypoints)} recorded: '
                f'({waypoint["x"]:.2f}, {waypoint["y"]:.2f})'
            )
    
    def is_stuck(self):
        """ロボットがスタックしているか判定"""
        if self.current_pose is None:
            return False
        
        current_pos = (self.current_pose.position.x, self.current_pose.position.y)
        
        if self.last_position is None:
            self.last_position = current_pos
            return False
        
        # 移動距離を計算
        dx = current_pos[0] - self.last_position[0]
        dy = current_pos[1] - self.last_position[1]
        distance = math.sqrt(dx**2 + dy**2)
        
        # 0.05m以下の移動ならスタック判定
        if distance < 0.05:
            self.stuck_counter += 1
        else:
            self.stuck_counter = 0
        
        self.last_position = current_pos
        
        # スタック検出
        if self.stuck_counter >= self.stuck_threshold:
            self.stuck_counter = 0  # リセット
            return True
        
        return False

    def control_loop(self):
        """制御ループ"""
        if self.phase != 'EXPLORATION':
            return
        
        if self.scan_data is None:
            return
        
        # スタック検出
        if self.is_stuck():
            self.get_logger().warn('🚨 Stuck detected! Executing escape maneuver...')
            self.escape_maneuver()
            return
        
        # LiDARデータを解析
        ranges = np.array(self.scan_data.ranges)
        ranges = np.where(np.isinf(ranges), 10.0, ranges)
        ranges = np.where(np.isnan(ranges), 10.0, ranges)
        
        num_readings = len(ranges)
        
        # 前方セクター（±15度）- より狭く正確に
        front_start = int(num_readings * (345 / 360))
        front_end = int(num_readings * (15 / 360))
        front_ranges = np.concatenate([ranges[front_start:], ranges[:front_end]])
        
        # 左セクター（15度〜60度）
        left_start = int(num_readings * (15 / 360))
        left_end = int(num_readings * (60 / 360))
        left_ranges = ranges[left_start:left_end]
        
        # 右セクター（300度〜345度）
        right_start = int(num_readings * (300 / 360))
        right_end = int(num_readings * (345 / 360))
        right_ranges = ranges[right_start:right_end]
        
        # 最小距離
        front_min = np.min(front_ranges) if len(front_ranges) > 0 else 10.0
        left_min = np.min(left_ranges) if len(left_ranges) > 0 else 10.0
        right_min = np.min(right_ranges) if len(right_ranges) > 0 else 10.0
        
        # 制御ロジック
        cmd = Twist()
        
        if front_min > self.obstacle_distance:
            # 前方クリア：前進
            cmd.linear.x = self.linear_speed
            cmd.angular.z = 0.0
        #elif left_min > right_min and left_min > self.obstacle_distance * 0.8:
        #    # 左が広い：左回転
        #    cmd.linear.x = 0.0
        #    cmd.angular.z = self.angular_speed
        #elif right_min > self.obstacle_distance * 0.8:
        #    # 右が広い：右回転
        #    cmd.linear.x = 0.0
        #    cmd.angular.z = -self.angular_speed
        else:
            # 両側とも狭い：その場回転（左）
            cmd.linear.x = 0.0
            cmd.angular.z = self.angular_speed * 1.5  # より速く回転
        
        self.cmd_vel_pub.publish(cmd)
    
    def escape_maneuver(self):
        """スタック時の脱出動作"""
        # 1. 後退
        cmd = Twist()
        cmd.linear.x = -0.1
        for _ in range(10):  # 1秒間後退
            self.cmd_vel_pub.publish(cmd)
            time.sleep(0.1)
        
        # 2. 180度回転
        cmd = Twist()
        cmd.angular.z = self.angular_speed
        for _ in range(int(math.pi / self.angular_speed / 0.1)):
            self.cmd_vel_pub.publish(cmd)
            time.sleep(0.1)
        
        # 3. 停止
        cmd = Twist()
        self.cmd_vel_pub.publish(cmd)
        
        self.get_logger().info('✅ Escape maneuver completed')
    
    def check_exploration_status(self):
        """探索状態をチェック"""
        if self.phase != 'EXPLORATION':
            return
        
        elapsed = (self.get_clock().now() - self.start_time).nanoseconds / 1e9
        
        self.get_logger().info(
            f'⏱️  Exploration: {elapsed:.0f}s / {self.exploration_duration}s, '
            f'Waypoints: {len(self.waypoints)} / {self.min_waypoints}'
        )
        
        # 終了条件チェック
        if elapsed >= self.exploration_duration and len(self.waypoints) >= self.min_waypoints:
            self.get_logger().info('')
            self.get_logger().info('='*50)
            self.get_logger().info('✅ Exploration completed!')
            self.get_logger().info(f'Total waypoints: {len(self.waypoints)}')
            self.get_logger().info('='*50)
            self.finish_exploration()
    
    def finish_exploration(self):
        """探索フェーズを終了"""
        # ロボットを停止
        stop_cmd = Twist()
        self.cmd_vel_pub.publish(stop_cmd)
        
        # タイマーを停止
        self.control_timer.cancel()
        self.check_timer.cancel()
        
        self.get_logger().info('')
        self.get_logger().info('🗺️  Saving map...')
        
        # 地図を保存
        self.save_map()
        
        self.get_logger().info('💾 Saving waypoints...')
        
        # ウェイポイントを保存
        self.save_waypoints()
        
        self.get_logger().info('')
        self.get_logger().info('='*50)
        self.get_logger().info('📝 Exploration completed successfully!')
        self.get_logger().info('='*50)
        
        # ノードを終了
        rclpy.shutdown()
    
    def save_map(self):
        """地図を保存"""
        # mapsディレクトリを作成
        os.makedirs('/root/maps', exist_ok=True)
        
        # 地図を保存
        try:
            subprocess.run([
                'ros2', 'run', 'nav2_map_server', 'map_saver_cli',
                '-f', '/root/maps/exploration_map'
            ], check=True, timeout=30)
            
            self.get_logger().info('✅ Map saved: /root/maps/exploration_map.yaml')
        except Exception as e:
            self.get_logger().error(f'Failed to save map: {e}')
    
    def save_waypoints(self):
        """ウェイポイントをファイルに保存"""
        waypoint_file = '/root/maps/waypoints.txt'
        
        try:
            with open(waypoint_file, 'w') as f:
                f.write(f'# Waypoints recorded during exploration\n')
                f.write(f'# Total: {len(self.waypoints)}\n')
                f.write(f'# Format: x y z qx qy qz qw\n')
                for i, wp in enumerate(self.waypoints):
                    f.write(
                        f"{wp['x']:.6f} {wp['y']:.6f} {wp['z']:.6f} "
                        f"{wp['qx']:.6f} {wp['qy']:.6f} {wp['qz']:.6f} {wp['qw']:.6f}\n"
                    )
            
            self.get_logger().info(f'✅ Waypoints saved: {waypoint_file}')
        except Exception as e:
            self.get_logger().error(f'Failed to save waypoints: {e}')


def main(args=None):
    rclpy.init(args=args)
    
    node = ExplorationAndPatrol()
    
    try:
        rclpy.spin(node)
    except KeyboardInterrupt:
        node.get_logger().info('Interrupted by user')
    finally:
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == '__main__':
    main()

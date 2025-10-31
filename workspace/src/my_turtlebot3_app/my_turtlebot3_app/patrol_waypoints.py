#!/usr/bin/env python3
"""
ウェイポイント巡回プログラム
保存されたウェイポイントを繰り返し巡回
"""

import rclpy
from rclpy.node import Node
from rclpy.action import ActionClient
from nav2_msgs.action import NavigateToPose
from geometry_msgs.msg import PoseStamped
import time


class PatrolWaypoints(Node):
    def __init__(self):
        super().__init__('patrol_waypoints')
        
        # NavigateToPoseアクションクライアント
        self.nav_client = ActionClient(
            self,
            NavigateToPose,
            'navigate_to_pose'
        )
        
        # ウェイポイントを読み込み
        self.waypoints = self.load_waypoints()
        
        if len(self.waypoints) == 0:
            self.get_logger().error('No waypoints found!')
            return
        
        self.current_index = 0
        self.patrol_count = 0
        
        self.get_logger().info('='*50)
        self.get_logger().info('Patrol Waypoints Node Started!')
        self.get_logger().info('='*50)
        self.get_logger().info(f'Total waypoints: {len(self.waypoints)}')
        self.get_logger().info('Waiting for Navigation2...')
        
        # Navigation2の起動を待つ
        self.nav_client.wait_for_server()
        
        self.get_logger().info('✅ Navigation2 ready!')
        self.get_logger().info('')
        self.get_logger().info('🔄 Starting patrol...')
        self.get_logger().info('')
        
        # 最初のウェイポイントへ移動
        self.send_next_waypoint()
    
    def load_waypoints(self):
        """ウェイポイントファイルを読み込み"""
        waypoint_file = '/root/maps/waypoints.txt'
        waypoints = []
        
        try:
            with open(waypoint_file, 'r') as f:
                for line in f:
                    line = line.strip()
                    if line.startswith('#') or not line:
                        continue
                    
                    parts = line.split()
                    if len(parts) >= 7:
                        waypoint = {
                            'x': float(parts[0]),
                            'y': float(parts[1]),
                            'z': float(parts[2]),
                            'qx': float(parts[3]),
                            'qy': float(parts[4]),
                            'qz': float(parts[5]),
                            'qw': float(parts[6]),
                        }
                        waypoints.append(waypoint)
            
            self.get_logger().info(f'✅ Loaded {len(waypoints)} waypoints from {waypoint_file}')
            
        except FileNotFoundError:
            self.get_logger().error(f'Waypoint file not found: {waypoint_file}')
        except Exception as e:
            self.get_logger().error(f'Failed to load waypoints: {e}')
        
        return waypoints
    
    def send_next_waypoint(self):
        """次のウェイポイントへ移動"""
        if len(self.waypoints) == 0:
            return
        
        # 現在のウェイポイント
        wp = self.waypoints[self.current_index]
        
        # ゴールメッセージを作成
        goal_msg = NavigateToPose.Goal()
        goal_msg.pose = PoseStamped()
        goal_msg.pose.header.frame_id = 'map'
        goal_msg.pose.header.stamp = self.get_clock().now().to_msg()
        
        goal_msg.pose.pose.position.x = wp['x']
        goal_msg.pose.pose.position.y = wp['y']
        goal_msg.pose.pose.position.z = wp['z']
        
        goal_msg.pose.pose.orientation.x = wp['qx']
        goal_msg.pose.pose.orientation.y = wp['qy']
        goal_msg.pose.pose.orientation.z = wp['qz']
        goal_msg.pose.pose.orientation.w = wp['qw']
        
        self.get_logger().info(
            f'📍 Waypoint {self.current_index + 1}/{len(self.waypoints)} '
            f'(Patrol #{self.patrol_count + 1}): '
            f'({wp["x"]:.2f}, {wp["y"]:.2f})'
        )
        
        # ゴールを送信
        send_future = self.nav_client.send_goal_async(goal_msg)
        send_future.add_done_callback(self.goal_response_callback)
    
    def goal_response_callback(self, future):
        """ゴール受理時"""
        goal_handle = future.result()
        
        if not goal_handle.accepted:
            self.get_logger().error('❌ Goal rejected!')
            # 次のウェイポイントへ
            self.move_to_next()
            return
        
        # 結果を待つ
        result_future = goal_handle.get_result_async()
        result_future.add_done_callback(self.result_callback)
    
    def result_callback(self, future):
        """ゴール到達時"""
        result = future.result()
        
        if result.status == 4:  # SUCCEEDED
            self.get_logger().info(f'✅ Waypoint {self.current_index + 1} reached!')
        else:
            self.get_logger().warn(f'⚠️  Waypoint {self.current_index + 1} failed (status: {result.status})')
        
        # 次のウェイポイントへ
        self.move_to_next()
    
    def move_to_next(self):
        """次のウェイポイントへ移動"""
        self.current_index += 1
        
        # 全ウェイポイント到達後、最初に戻る
        if self.current_index >= len(self.waypoints):
            self.current_index = 0
            self.patrol_count += 1
            
            self.get_logger().info('')
            self.get_logger().info('='*50)
            self.get_logger().info(f'🔄 Patrol #{self.patrol_count} completed!')
            self.get_logger().info('Starting next patrol...')
            self.get_logger().info('='*50)
            self.get_logger().info('')
        
        # 少し待ってから次のウェイポイントへ
        time.sleep(2)
        self.send_next_waypoint()


def main(args=None):
    rclpy.init(args=args)
    
    node = PatrolWaypoints()
    
    try:
        rclpy.spin(node)
    except KeyboardInterrupt:
        node.get_logger().info('Patrol interrupted by user')
    finally:
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == '__main__':
    main()

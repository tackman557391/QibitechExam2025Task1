#!/usr/bin/env python3
"""
Navigation2を使った地図なし走行
DWA（Dynamic Window Approach）で障害物回避
"""

import rclpy
from rclpy.node import Node
from rclpy.action import ActionClient
from nav2_msgs.action import NavigateToPose
from geometry_msgs.msg import PoseStamped
import math
import random


class NavigationWithoutMap(Node):
    def __init__(self):
        super().__init__('navigation_without_map')
        
        # NavigateToPoseアクションクライアント
        self.nav_client = ActionClient(
            self,
            NavigateToPose,
            'navigate_to_pose'
        )
        
        self.get_logger().info('Waiting for Navigation2...')
        self.nav_client.wait_for_server()
        self.get_logger().info('Navigation2 ready!')
        
        # ランダムなゴールを生成して送信
        self.send_random_goal()
    
    def send_random_goal(self):
        """ランダムなゴールを送信"""
        # ランダムな位置（現在地から2-4m圏内）
        distance = random.uniform(2.0, 4.0)
        angle = random.uniform(0, 2 * math.pi)
        
        x = distance * math.cos(angle)
        y = distance * math.sin(angle)
        yaw = random.uniform(-math.pi, math.pi)
        
        goal_msg = NavigateToPose.Goal()
        goal_msg.pose = self.create_pose(x, y, yaw)
        
        self.get_logger().info(f'Sending random goal: x={x:.2f}, y={y:.2f}')
        
        send_future = self.nav_client.send_goal_async(goal_msg)
        send_future.add_done_callback(self.goal_response_callback)
    
    def create_pose(self, x, y, yaw):
        """PoseStampedを作成"""
        pose = PoseStamped()
        pose.header.frame_id = 'odom'  # mapではなくodom
        pose.header.stamp = self.get_clock().now().to_msg()
        
        pose.pose.position.x = x
        pose.pose.position.y = y
        pose.pose.position.z = 0.0
        
        pose.pose.orientation.z = math.sin(yaw / 2.0)
        pose.pose.orientation.w = math.cos(yaw / 2.0)
        
        return pose
    
    def goal_response_callback(self, future):
        """ゴール受理時"""
        goal_handle = future.result()
        
        if not goal_handle.accepted:
            self.get_logger().error('Goal rejected!')
            return
        
        self.get_logger().info('Goal accepted!')
        
        result_future = goal_handle.get_result_async()
        result_future.add_done_callback(self.result_callback)
    
    def result_callback(self, future):
        """ゴール到達/失敗時"""
        result = future.result()
        
        if result.status == 4:  # SUCCEEDED
            self.get_logger().info('Goal reached! Sending new random goal...')
        else:
            self.get_logger().warn(f'Goal failed (status: {result.status}). Trying new goal...')
        
        # 新しいランダムゴールを送信
        self.create_timer(2.0, self.send_random_goal, one_shot=True)


def main(args=None):
    rclpy.init(args=args)
    node = NavigationWithoutMap()
    
    try:
        rclpy.spin(node)
    except KeyboardInterrupt:
        pass
    finally:
        node.destroy_node()
        rclpy.shutdown()


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""
シンプルな移動ノード
X方向に-1m/sで5秒間移動（後退）してから停止
"""

import rclpy
from rclpy.node import Node
from geometry_msgs.msg import Twist


class SimpleMover(Node):
    def __init__(self):
        super().__init__('simple_mover')

        # パブリッシャーの作成（cmd_velトピックに速度指令を送信）
        self.publisher = self.create_publisher(Twist, 'cmd_vel', 10)

        # タイマーの作成（0.1秒ごとに実行）
        self.timer = self.create_timer(0.1, self.timer_callback)

        # 経過時間のカウンター
        self.elapsed_time = 0.0
        self.duration = 5.0  # 5秒間動かす

        self.get_logger().info('Simple Mover started!')
        self.get_logger().info('Moving backward (X = -1.0 m/s) for 5 seconds...')

    def timer_callback(self):
        """0.1秒ごとに実行されるコールバック"""
        msg = Twist()

        if self.elapsed_time < self.duration:
            # X方向に-1m/s（後退）
            msg.linear.x = -1.0
            msg.linear.y = 0.0
            msg.linear.z = 0.0

            # 回転なし
            msg.angular.x = 0.0
            msg.angular.y = 0.0
            msg.angular.z = 0.0

            # パブリッシュ
            self.publisher.publish(msg)

            # 経過時間を更新
            self.elapsed_time += 0.1

        else:
            # 5秒経過したら停止
            msg.linear.x = 0.0
            msg.angular.z = 0.0
            self.publisher.publish(msg)

            self.get_logger().info('Movement completed. Robot stopped.')
            self.get_logger().info('Shutting down...')

            # ノードを終了
            rclpy.shutdown()

    def destroy_node(self):
        """終了時の処理"""
        # 停止コマンドを送信
        stop_msg = Twist()
        self.publisher.publish(stop_msg)
        super().destroy_node()


def main(args=None):
    rclpy.init(args=args)

    try:
        node = SimpleMover()
        rclpy.spin(node)
    except KeyboardInterrupt:
        pass
    finally:
        # 終了処理
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == '__main__':
    main()


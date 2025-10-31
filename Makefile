.PHONY: help build start stop restart shell clean check-gpu check-ros gazebo teleop slam nav rviz

# デフォルトターゲット
help:
	@echo "TurtleBot3 Docker Environment - Make Commands"
	@echo ""
	@echo "Basic Commands:"
	@echo "  make build       - Dockerイメージをビルド"
	@echo "  make start       - コンテナを起動"
	@echo "  make stop        - コンテナを停止"
	@echo "  make restart     - コンテナを再起動"
	@echo "  make shell       - コンテナのbashに接続"
	@echo "  make clean       - 未使用リソースをクリーンアップ"
	@echo ""
	@echo "Simulation Commands:"
	@echo "  make gazebo      - Gazeboシミュレーションを起動"
	@echo "  make teleop      - テレオペレーションを起動"
	@echo "  make slam        - SLAMを起動"
	@echo "  make rviz        - RVizを起動"
	@echo ""
	@echo "Check Commands:"
	@echo "  make check-gpu   - GPU加速を確認"
	@echo "  make check-ros   - ROSシステムを確認"
	@echo "  make logs        - ログを表示"
	@echo ""
	@echo "Note: helper.shスクリプトも利用可能です"

# ビルド
build:
	docker-compose build

# 起動
start:
	docker-compose up -d
	@echo "コンテナを起動しました"
	@docker ps | grep turtlebot3

# 停止
stop:
	docker-compose down
	@echo "コンテナを停止しました"

# 再起動
restart: stop start

# シェル接続
shell:
	docker exec -it turtlebot3_simulation bash

# クリーンアップ
clean:
	@echo "未使用のDockerリソースをクリーンアップします..."
	docker system prune -f

# GPU確認
check-gpu:
	@docker exec turtlebot3_simulation bash -c "glxinfo -B 2>/dev/null || echo 'GPU情報を取得できません'"

# ROS確認
check-ros:
	@docker exec turtlebot3_simulation bash -c " \
		source /opt/ros/humble/setup.bash && \
		ros2 --version && \
		echo 'ROS_DOMAIN_ID: '$$ROS_DOMAIN_ID && \
		echo 'TURTLEBOT3_MODEL: '$$TURTLEBOT3_MODEL"

# Gazebo起動
gazebo:
	@echo "Gazeboシミュレーションを起動中..."
	docker exec -it turtlebot3_simulation bash -c " \
		source /opt/ros/humble/setup.bash && \
		source /root/workspace/install/setup.bash && \
		ros2 launch turtlebot3_gazebo turtlebot3_world.launch.py"

# テレオペレーション
teleop:
	@echo "テレオペレーションを起動中..."
	@echo "操作: w(前進) x(後退) a(左) d(右) s(停止)"
	docker exec -it turtlebot3_simulation bash -c " \
		source /opt/ros/humble/setup.bash && \
		source /root/workspace/install/setup.bash && \
		ros2 run turtlebot3_teleop teleop_keyboard"

# SLAM
slam:
	@echo "Cartographer SLAMを起動中..."
	docker exec -it turtlebot3_simulation bash -c " \
		source /opt/ros/humble/setup.bash && \
		source /root/workspace/install/setup.bash && \
		ros2 launch turtlebot3_cartographer cartographer.launch.py use_sim_time:=True"

# RViz
rviz:
	@echo "RViz2を起動中..."
	docker exec -it turtlebot3_simulation bash -c " \
		source /opt/ros/humble/setup.bash && \
		source /root/workspace/install/setup.bash && \
		rviz2"

# ログ表示
logs:
	docker-compose logs -f

# 初期セットアップ（初回のみ）
setup: build start check-gpu check-ros
	@echo ""
	@echo "セットアップ完了！"
	@echo "次のコマンドでシミュレーションを開始できます："
	@echo "  make gazebo   # ターミナル1"
	@echo "  make teleop   # ターミナル2"

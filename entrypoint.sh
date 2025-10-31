#!/bin/bash
set -e

# ROS2環境のセットアップ
source /opt/ros/${ROS_DISTRO}/setup.bash

# カスタムワークスペースがあればソース
if [ -f /root/workspace/install/setup.bash ]; then
    source /root/workspace/install/setup.bash
fi

# 環境変数の設定
export TURTLEBOT3_MODEL=${TURTLEBOT3_MODEL:-burger}
export ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-30}
export GAZEBO_MODEL_PATH=/opt/ros/${ROS_DISTRO}/share/turtlebot3_gazebo/models:${GAZEBO_MODEL_PATH}

echo "======================================"
echo "TurtleBot3 Simulation Container Ready"
echo "======================================"
echo "ROS_DISTRO: ${ROS_DISTRO}"
echo "TURTLEBOT3_MODEL: ${TURTLEBOT3_MODEL}"
echo "ROS_DOMAIN_ID: ${ROS_DOMAIN_ID}"
echo "AUTO_START: ${AUTO_START:-false}"
echo "MISSION_MODE: ${MISSION_MODE:-manual}"
echo ""

# AUTO_STARTが有効な場合のみ自動起動
if [ "${AUTO_START}" = "true" ]; then
    
    case "${MISSION_MODE}" in
        
        "simple")
            WORLD_NAME=${WORLD_NAME:-turtlebot3_world}
            echo "=================================================="
            echo "  MISSION MODE: Simple Simulation"
            echo "=================================================="
            echo "Starting ${WORLD_NAME}..."
            echo ""
            
            echo "Waiting for X11 connection..."
            for i in {1..10}; do
                if xdpyinfo >/dev/null 2>&1; then
                    echo "✅ X11 connection established"
                    break
                fi
                echo "Waiting for X11... ($i/10)"
                sleep 1
            done
            
            echo ""
            echo "[1/3] Starting Gazebo world..."
            nohup ros2 launch turtlebot3_gazebo ${WORLD_NAME}.launch.py \
                > /tmp/gazebo.log 2>&1 &
            GAZEBO_PID=$!
            echo "      Gazebo started (PID: $GAZEBO_PID)"
            
            echo "[2/3] Waiting for Gazebo to be ready..."
            TIMEOUT=180
            ELAPSED=0
            GAZEBO_READY=false
            
            while [ $ELAPSED -lt $TIMEOUT ]; do
                if ros2 service list 2>/dev/null | grep -q "/spawn_entity"; then
                    echo "      ✅ Gazebo is ready! (${ELAPSED} seconds)"
                    GAZEBO_READY=true
                    break
                fi
                
                if [ $((ELAPSED % 10)) -eq 0 ] && [ $ELAPSED -gt 0 ]; then
                    echo "      Still waiting... (${ELAPSED}/${TIMEOUT} seconds)"
                fi
                
                sleep 5
                ELAPSED=$((ELAPSED + 5))
            done
            
            if [ "$GAZEBO_READY" = "false" ]; then
                echo "❌ ERROR: Gazebo startup timeout"
            else
                sleep 20
                echo "[3/3] Spawning robot..."
                MODEL_FILE="/opt/ros/${ROS_DISTRO}/share/turtlebot3_gazebo/models/turtlebot3_${TURTLEBOT3_MODEL}/model.sdf"
                
                ros2 run gazebo_ros spawn_entity.py \
                    -entity ${TURTLEBOT3_MODEL} \
                    -file ${MODEL_FILE} \
                    -x -2.0 -y -0.5 -z 0.01 \
                    -timeout 120.0 > /tmp/spawn.log 2>&1 &

                echo "      Robot spawn initiated"
                echo ""
                echo "✅ Simple Simulation Ready!"
            fi
            ;;
        
        "complete")
            WORLD_NAME=${WORLD_NAME:-turtlebot3_world}
            EXPLORATION_DURATION=${EXPLORATION_DURATION:-180}
            MIN_WAYPOINTS=${MIN_WAYPOINTS:-10}
            OBSTACLE_DISTANCE=${OBSTACLE_DISTANCE:-0.3}
            LINEAR_SPEED=${LINEAR_SPEED:-0.2}
            ANGULAR_SPEED=${ANGULAR_SPEED:-0.8}
            MAP_DIR="/root/maps"
            
            echo "=================================================="
            echo "  MISSION MODE: Complete Mission"
            echo "=================================================="
            echo "Config: ${EXPLORATION_DURATION}s, ${MIN_WAYPOINTS}wp, ${OBSTACLE_DISTANCE}m, ${LINEAR_SPEED}m/s"
            echo ""
            
            # Gazebo起動
            echo "[Phase 0] Starting Gazebo..."
            for i in {1..10}; do
                xdpyinfo >/dev/null 2>&1 && break
                sleep 1
            done
            
            nohup ros2 launch turtlebot3_gazebo ${WORLD_NAME}.launch.py > /tmp/gazebo.log 2>&1 &
            
            ELAPSED=0
            while [ $ELAPSED -lt 180 ]; do
                ros2 service list 2>/dev/null | grep -q "/spawn_entity" && break
                sleep 5
                ELAPSED=$((ELAPSED + 5))
            done
            
            sleep 20
            ros2 run gazebo_ros spawn_entity.py \
                -entity ${TURTLEBOT3_MODEL} \
                -file /opt/ros/${ROS_DISTRO}/share/turtlebot3_gazebo/models/turtlebot3_${TURTLEBOT3_MODEL}/model.sdf \
                -x -2.0 -y -0.5 -z 0.01 -timeout 120.0 > /tmp/spawn.log 2>&1
            
            sleep 3
            echo "✅ Gazebo ready"
            
            # SLAM + 探索
            echo "[Phase 1] Exploration..."
            nohup ros2 launch turtlebot3_cartographer cartographer.launch.py use_sim_time:=True > /tmp/slam.log 2>&1 &
            SLAM_PID=$!
            sleep 15
            
            ros2 run my_turtlebot3_app exploration_and_patrol \
                --ros-args \
                -p exploration_duration:=${EXPLORATION_DURATION} \
                -p min_waypoints:=${MIN_WAYPOINTS} \
                -p obstacle_distance:=${OBSTACLE_DISTANCE} \
                -p linear_speed:=${LINEAR_SPEED} \
                -p angular_speed:=${ANGULAR_SPEED}
            
            kill $SLAM_PID 2>/dev/null || true
            pkill -f cartographer 2>/dev/null || true
            sleep 5
            echo "✅ Exploration done"
            
            # Navigation2 + 巡回
            echo "[Phase 2] Patrol..."
            nohup ros2 launch turtlebot3_navigation2 navigation2.launch.py \
                use_sim_time:=True map:=${MAP_DIR}/exploration_map.yaml > /tmp/nav2.log 2>&1 &
            
            ELAPSED=0
            while [ $ELAPSED -lt 120 ]; do
                ros2 action list 2>/dev/null | grep -q "navigate_to_pose" && break
                sleep 5
                ELAPSED=$((ELAPSED + 5))
            done
            
            sleep 10
            nohup ros2 run my_turtlebot3_app patrol_waypoints > /tmp/patrol.log 2>&1 &
            echo "✅ Patrol started"
            ;;
        
        *)
            echo "Manual mode - no auto-start"
            ;;
    esac
fi

exec "$@"

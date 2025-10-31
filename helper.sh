#!/bin/bash
# TurtleBot3 Docker環境用ヘルパースクリプト

set -e

# 色定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 関数定義
print_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# ヘルプメッセージ
show_help() {
    cat << EOF
TurtleBot3 Docker環境 ヘルパースクリプト

使用方法:
    ./helper.sh <command> [options]

コマンド:
    build               - Dockerイメージをビルド
    start               - コンテナを起動
    stop                - コンテナを停止
    restart             - コンテナを再起動
    shell               - コンテナのbashシェルに接続
    
    gazebo              - Gazeboシミュレーションを起動
    teleop              - テレオペレーション起動
    slam                - SLAM（Cartographer）起動
    nav                 - Navigation2起動
    rviz                - RViz2起動
    
    save-map <name>     - 地図を保存
    load-map <name>     - 保存した地図でNavigation起動
    
    check-gpu           - GPU加速の確認
    check-ros           - ROSシステムの確認
    logs                - コンテナログ表示
    clean               - 未使用リソースのクリーンアップ
    
    help                - このヘルプを表示

例:
    ./helper.sh build
    ./helper.sh start
    ./helper.sh gazebo
    ./helper.sh save-map my_first_map
    ./helper.sh nav my_first_map

EOF
}

# GPU加速確認
check_gpu() {
    print_info "GPU加速を確認中..."
    
    if ! docker ps -a | grep -q turtlebot3_simulation; then
        print_error "コンテナが起動していません。'./helper.sh start'を実行してください。"
        exit 1
    fi
    
    docker exec turtlebot3_simulation bash -c "
        echo '=== DISPLAY変数 ==='
        echo \$DISPLAY
        echo ''
        echo '=== GPU情報 ==='
        glxinfo -B 2>/dev/null || echo 'glxinfoが見つかりません'
    "
    
    print_info "D3D12が表示されていればGPU加速が有効です"
}

# ROSシステム確認
check_ros() {
    print_info "ROSシステムを確認中..."
    
    if ! docker ps -a | grep -q turtlebot3_simulation; then
        print_error "コンテナが起動していません。'./helper.sh start'を実行してください。"
        exit 1
    fi
    
    docker exec turtlebot3_simulation bash -c "
        source /opt/ros/humble/setup.bash
        
        echo '=== ROSバージョン ==='
        ros2 --version
        echo ''
        echo '=== 環境変数 ==='
        echo \"ROS_DISTRO: \$ROS_DISTRO\"
        echo \"ROS_DOMAIN_ID: \$ROS_DOMAIN_ID\"
        echo \"TURTLEBOT3_MODEL: \$TURTLEBOT3_MODEL\"
        echo ''
        echo '=== アクティブなノード ==='
        ros2 node list 2>/dev/null || echo 'ノードが見つかりません（正常：シミュレーション未起動）'
        echo ''
        echo '=== アクティブなトピック ==='
        ros2 topic list 2>/dev/null || echo 'トピックが見つかりません（正常：シミュレーション未起動）'
    "
}

# イメージビルド
build_image() {
    print_info "Dockerイメージをビルド中..."
    docker-compose build --no-cache
    print_info "ビルド完了"
}

# コンテナ起動
start_container() {
    print_info "コンテナを起動中..."
    docker-compose up -d
    sleep 2
    print_info "コンテナが起動しました"
    docker ps -a | grep turtlebot3
}

# コンテナ停止
stop_container() {
    print_info "コンテナを停止中..."
    docker-compose down
    print_info "コンテナを停止しました"
}

# コンテナ再起動
restart_container() {
    stop_container
    start_container
}

# シェル接続
connect_shell() {
    print_info "コンテナに接続中..."
    docker exec -it turtlebot3_simulation bash
}

# Gazebo起動
launch_gazebo() {
    local world="${1:-turtlebot3_world}"
    print_info "Gazeboシミュレーション（${world}）を起動中..."
    print_warning "新しいターミナルウィンドウで起動します"
    
    docker exec -it turtlebot3_simulation bash -c "
        source /opt/ros/humble/setup.bash
        ros2 launch turtlebot3_gazebo ${world}.launch.py
    "
}

# テレオペレーション起動
launch_teleop() {
    print_info "テレオペレーションを起動中..."
    print_info "操作方法: w(前進) x(後退) a(左回転) d(右回転) s(停止)"
    
    docker exec -it turtlebot3_simulation bash -c "
        source /opt/ros/humble/setup.bash
        ros2 run turtlebot3_teleop teleop_keyboard
    "
}

# SLAM起動
launch_slam() {
    print_info "Cartographer SLAMを起動中..."
    
    docker exec -it turtlebot3_simulation bash -c "
        source /opt/ros/humble/setup.bash
        ros2 launch turtlebot3_cartographer cartographer.launch.py use_sim_time:=True
    "
}

# Navigation起動
launch_navigation() {
    local map_name="$1"
    
    if [ -z "$map_name" ]; then
        print_error "地図名を指定してください: ./helper.sh nav <map_name>"
        exit 1
    fi
    
    print_info "Navigation2を起動中（地図: ${map_name}）..."
    
    docker exec -it turtlebot3_simulation bash -c "
        source /opt/ros/humble/setup.bash
        
        if [ ! -f /root/maps/${map_name}.yaml ]; then
            echo '地図ファイルが見つかりません: /root/maps/${map_name}.yaml'
            exit 1
        fi
        
        ros2 launch turtlebot3_navigation2 navigation2.launch.py \
            use_sim_time:=True \
            map:=/root/maps/${map_name}.yaml
    "
}

# RViz起動
launch_rviz() {
    print_info "RViz2を起動中..."
    
    docker exec -it turtlebot3_simulation bash -c "
        source /opt/ros/humble/setup.bash
        rviz2
    "
}

# 地図保存
save_map() {
    local map_name="$1"
    
    if [ -z "$map_name" ]; then
        print_error "地図名を指定してください: ./helper.sh save-map <name>"
        exit 1
    fi
    
    print_info "地図を保存中: ${map_name}"
    
    docker exec -it turtlebot3_simulation bash -c "
        source /opt/ros/humble/setup.bash
        
        mkdir -p /root/maps
        ros2 run nav2_map_server map_saver_cli -f /root/maps/${map_name}
    "
    
    # ホストにもコピー
    mkdir -p ./maps
    docker cp turtlebot3_simulation:/root/maps/${map_name}.pgm ./maps/
    docker cp turtlebot3_simulation:/root/maps/${map_name}.yaml ./maps/
    
    print_info "地図を保存しました: ./maps/${map_name}.*"
}

# ログ表示
show_logs() {
    print_info "コンテナログを表示中..."
    docker-compose logs -f
}

# クリーンアップ
cleanup() {
    print_warning "未使用のDockerリソースをクリーンアップします"
    read -p "続行しますか？ (y/N): " -n 1 -r
    echo
    
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        docker system prune -f
        print_info "クリーンアップ完了"
    else
        print_info "キャンセルしました"
    fi
}

# メインロジック
case "${1:-help}" in
    build)
        build_image
        ;;
    start)
        start_container
        ;;
    stop)
        stop_container
        ;;
    restart)
        restart_container
        ;;
    shell)
        connect_shell
        ;;
    gazebo)
        launch_gazebo "${2:-turtlebot3_world}"
        ;;
    teleop)
        launch_teleop
        ;;
    slam)
        launch_slam
        ;;
    nav)
        launch_navigation "$2"
        ;;
    rviz)
        launch_rviz
        ;;
    save-map)
        save_map "$2"
        ;;
    load-map)
        launch_navigation "$2"
        ;;
    check-gpu)
        check_gpu
        ;;
    check-ros)
        check_ros
        ;;
    logs)
        show_logs
        ;;
    clean)
        cleanup
        ;;
    help|--help|-h)
        show_help
        ;;
    *)
        print_error "不明なコマンド: $1"
        echo ""
        show_help
        exit 1
        ;;
esac

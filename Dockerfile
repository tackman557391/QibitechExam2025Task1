# TurtleBot3 ROS2 Humble Simulation Environment (Simple Version)
# この版は依存関係の問題を最小限にし、確実にビルドできるように設計されています

FROM osrf/ros:humble-desktop-full

# 環境変数設定
ENV DEBIAN_FRONTEND=noninteractive
ENV ROS_DISTRO=humble
ENV TURTLEBOT3_MODEL=burger
ENV ROS_DOMAIN_ID=30
ENV GAZEBO_MODEL_PATH=/opt/ros/${ROS_DISTRO}/share/turtlebot3_gazebo/models:${GAZEBO_MODEL_PATH}

# Pythonパスの設定（ROS2のPythonパッケージと共存）
ENV PYTHONPATH=/opt/ros/${ROS_DISTRO}/lib/python3.10/site-packages:${PYTHONPATH}

# aptキャッシュをクリアして最新の状態にする
RUN rm -rf /var/lib/apt/lists/* && \
    apt clean && \
    apt update && \
    apt upgrade -y

# 必要なパッケージのインストール
RUN apt update && apt install -y \
    # 基本ツール
    git \
    wget \
    curl \
    vim \
    nano \
    # Python開発ツール
    python3-pip \
    python3-colcon-common-extensions \
    # GPU関連
    mesa-utils \
    libgl1-mesa-glx \
    libgl1-mesa-dri \
    # Gazebo関連
    ros-${ROS_DISTRO}-gazebo-ros \
    ros-${ROS_DISTRO}-gazebo-ros-pkgs \
    ros-${ROS_DISTRO}-gazebo-plugins \
    ros-${ROS_DISTRO}-gazebo-ros2-control \
    # Navigation2関連
    ros-${ROS_DISTRO}-navigation2 \
    ros-${ROS_DISTRO}-nav2-bringup \
    # SLAM関連
    ros-${ROS_DISTRO}-cartographer \
    ros-${ROS_DISTRO}-cartographer-ros \
    # TurtleBot3依存パッケージ
    ros-${ROS_DISTRO}-turtlebot3 \
    ros-${ROS_DISTRO}-turtlebot3-msgs \
    ros-${ROS_DISTRO}-turtlebot3-gazebo \
    ros-${ROS_DISTRO}-turtlebot3-simulations \
    ros-${ROS_DISTRO}-dynamixel-sdk \
    # 可視化ツール
    ros-${ROS_DISTRO}-rqt \
    ros-${ROS_DISTRO}-rqt-common-plugins \
    && rm -rf /var/lib/apt/lists/*

# rosdep初期化
RUN rosdep update

# pipのアップグレード
RUN python3 -m pip install --upgrade pip setuptools wheel


## 開発用ライブラリ ##########

RUN apt update && apt install -y \
    # Python開発ツール
    python3-dev \
    python3-venv \
    python3-setuptools \
    python3-wheel \
    && rm -rf /var/lib/apt/lists/*

# Python科学計算ライブラリのインストール
RUN pip3 install --no-cache-dir \
    # 数値計算
    numpy>=1.21.0 \
    scipy>=1.7.0 \
    pandas>=1.3.0 \
    # 可視化
    matplotlib>=3.4.0 \
    seaborn>=0.11.0 \
    plotly>=5.0.0 \
    # 画像処理
    opencv-python>=4.5.0 \
    Pillow>=8.3.0 \
    # 機械学習（基本）
    scikit-learn>=0.24.0 \
    # ユーティリティ
    pyyaml>=5.4.0 \
    tqdm>=4.62.0 \
    jupyter>=1.0.0 \
    ipython>=7.26.0

# ロボティクス固有のPythonライブラリ
RUN pip3 install --no-cache-dir \
    # 座標変換・回転行列
    transforms3d>=0.4.1 \
    # ロボット工学計算
    spatialmath-python>=1.1.0
    # ディープラーニング（CPU版）
#RUN pip3 install --no-cache-dir \
#    torch>=2.0.0 --index-url https://download.pytorch.org/whl/cpu \
#    torchvision>=0.15.0 --index-url https://download.pytorch.org/whl/cpu

## 開発用ライブラリ（ここまで） ##########

# ワークスペース用ディレクトリ
RUN mkdir -p /root/workspace/src

# bashrc設定
RUN echo "source /opt/ros/${ROS_DISTRO}/setup.bash" >> ~/.bashrc && \
    echo "if [ -f /root/workspace/install/setup.bash ]; then source /root/workspace/install/setup.bash; fi" >> ~/.bashrc && \
    echo "export ROS_DOMAIN_ID=30" >> ~/.bashrc && \
    echo "export TURTLEBOT3_MODEL=burger" >> ~/.bashrc && \
    echo "export GAZEBO_MODEL_PATH=\$GAZEBO_MODEL_PATH:/opt/ros/${ROS_DISTRO}/share/turtlebot3_gazebo/models" >> ~/.bashrc && \
    echo "" >> ~/.bashrc && \
    echo "# Useful aliases" >> ~/.bashrc && \
    echo "alias tb3_sim='ros2 launch turtlebot3_gazebo turtlebot3_world.launch.py'" >> ~/.bashrc && \
    echo "alias tb3_empty='ros2 launch turtlebot3_gazebo empty_world.launch.py'" >> ~/.bashrc && \
    echo "alias tb3_house='ros2 launch turtlebot3_gazebo turtlebot3_house.launch.py'" >> ~/.bashrc && \
    echo "alias tb3_teleop='ros2 run turtlebot3_teleop teleop_keyboard'" >> ~/.bashrc && \
    echo "alias tb3_nav='ros2 launch turtlebot3_navigation2 navigation2.launch.py'" >> ~/.bashrc && \
    echo "alias tb3_slam='ros2 launch turtlebot3_cartographer cartographer.launch.py'" >> ~/.bashrc && \
    echo "alias start_sim='/root/workspace/start_simulation.sh'" >> ~/.bashrc

# エントリーポイント設定
COPY --chmod=755 entrypoint.sh /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]

WORKDIR /root/workspace
CMD ["tail", "-f", "/dev/null"]

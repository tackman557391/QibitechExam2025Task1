# TurtleBot3 自律探索・巡回システム

**Ubuntu 22.04 + ROS2 Humble + Docker環境での完全自動探索・地図作成・巡回走行システム**

---

## 📋 目次

- [プロジェクト概要](#プロジェクト概要)
- [システム構成](#システム構成)
- [ビルド方法](#ビルド方法)
- [動作確認方法](#動作確認方法)
- [プログラムの構成と設計思想](#プログラムの構成と設計思想)
- [工夫した点・アピールポイント](#工夫した点アピールポイント)
- [AIツールの使用について](#aiツールの使用について)

---

## 🎯 プロジェクト概要

### 目的

TurtleBot3を使った**完全自律型の探索・地図作成・巡回走行システム**の構築。

### 主な機能

1. **自律探索**: LiDARを使った障害物回避と環境探索
2. **SLAM**: Cartographerによるリアルタイム地図作成
3. **ウェイポイント記録**: 探索中に自動的に経路を記録
4. **自律巡回**: 作成した地図とウェイポイントを使った繰り返し巡回走行
5. **完全自動実行**: Docker起動だけで全フェーズを自動実行

### 開発環境

- **OS**: Windows 11 + WSL2
- **ディストリビューション**: Ubuntu 22.04 LTS
- **ROS**: ROS2 Humble Hawksbill
- **シミュレータ**: Gazebo 11 Classic
- **コンテナ**: Docker Desktop + Docker Compose
- **SLAM**: Cartographer
- **ナビゲーション**: Navigation2

---

## 🏗️ システム構成

### ディレクトリ構造

```
turtlebot3-docker/
├── Dockerfile                    # Docker環境定義
├── docker-compose.yml            # コンテナ設定
├── entrypoint.sh                 # 自動起動スクリプト
├── Makefile                      # 便利コマンド集
├── helper.sh                     # ヘルパースクリプト
└── workspace/
    └── src/
        └── my_turtlebot3_app/
            ├── package.xml              # ROSパッケージ定義
            ├── setup.py                 # Pythonパッケージ設定
            ├── setup.cfg                # インストール設定
            ├── resource/
            │   └── my_turtlebot3_app    # リソースマーカー
            └── my_turtlebot3_app/
                ├── __init__.py                  # パッケージ初期化
                ├── exploration_and_patrol.py    # 探索プログラム（メイン）
                ├── patrol_waypoints.py          # 巡回プログラム
                └── navigation_without_map.py    # 地図なしNavigation
```

---

## 🚀 ビルド方法

### 前提条件

- Windows 11（またはWindows 10 22H2以降）
- WSL2がインストール済み
- Docker Desktopがインストール済み
- 最低8GBのRAM推奨

### ステップ1: リポジトリのクローン

```bash
# Windows PowerShellで
cd C:\Users\<ユーザー名>
git clone <このリポジトリ>
cd turtlebot3-docker
```

### ステップ2: Dockerイメージのビルド

```bash
# 方法1: Makefileを使用（推奨）
make build

# 方法2: docker-composeを直接使用
docker-compose build --no-cache
```

**ビルド時間**: 初回約15-20分（依存パッケージのダウンロード・インストール）

### ステップ3: コンテナの起動

```bash
# コンテナを起動
make start

# または
docker-compose up -d
```

### ステップ4: ビルド確認

```bash
# コンテナに接続
make shell

# パッケージのビルド（初回のみ）
cd /root/workspace
colcon build --packages-select my_turtlebot3_app
source install/setup.bash

# 確認
ros2 pkg executables my_turtlebot3_app
```

**期待される出力:**
```
my_turtlebot3_app exploration_and_patrol
my_turtlebot3_app navigation_without_map
my_turtlebot3_app patrol_waypoints
```

---

## ✅ 動作確認方法

### 方法1: 完全自動実行（推奨）

**docker-compose.ymlの設定:**

```yaml
environment:
  - AUTO_START=true
  - MISSION_MODE=complete
  - EXPLORATION_DURATION=180     # 探索時間（秒）
  - MIN_WAYPOINTS=10             # 最小ウェイポイント数
  - OBSTACLE_DISTANCE=0.25       # 障害物検出距離（m）
  - LINEAR_SPEED=0.15            # 前進速度（m/s）
```

**実行:**

```bash
# コンテナを再起動
make restart

# ログを監視
docker logs -f turtlebot3_simulation
```

**動作フロー:**
1. Gazebo起動（turtlebot3_world）
2. ロボット配置
3. SLAM（Cartographer）起動
4. 探索プログラム実行（3分間）
5. 地図・ウェイポイント保存
6. Navigation2起動
7. 巡回プログラム実行

---

### 方法2: 手動実行（各フェーズを個別に）

#### フェーズ1: 探索 + SLAM

```bash
# ターミナル1: Gazebo起動
docker exec -it turtlebot3_simulation bash
ros2 launch turtlebot3_gazebo turtlebot3_world.launch.py

# ターミナル2: SLAM起動
docker exec -it turtlebot3_simulation bash
ros2 launch turtlebot3_cartographer cartographer.launch.py use_sim_time:=True

# ターミナル3: 探索プログラム
docker exec -it turtlebot3_simulation bash
ros2 run my_turtlebot3_app exploration_and_patrol \
  --ros-args \
  -p exploration_duration:=180 \
  -p min_waypoints:=10 \
  -p obstacle_distance:=0.25 \
  -p linear_speed:=0.15 \
  -p angular_speed:=1.2
```

**探索が完了すると:**
- `/root/maps/exploration_map.yaml` - 地図ファイル
- `/root/maps/waypoints.txt` - ウェイポイントファイル

---

#### フェーズ2: 巡回走行

```bash
# ターミナル1: Gazeboは継続

# ターミナル2: SLAMを停止（Ctrl+C）、Navigation2起動
ros2 launch turtlebot3_navigation2 navigation2.launch.py \
  use_sim_time:=True \
  map:=/root/maps/exploration_map.yaml

# ターミナル3: RViz2で初期位置設定
rviz2
# RVizで「2D Pose Estimate」をクリックして初期位置を設定

# ターミナル4: 巡回プログラム
ros2 run my_turtlebot3_app patrol_waypoints
```

---

### 方法3: Makefileを使った簡単実行

```bash
# 初回セットアップ
make setup

# Gazebo起動
make gazebo

# SLAM起動（別ターミナル）
make slam

# RViz起動（別ターミナル）
make rviz

# GPU確認
make check-gpu

# ROS確認
make check-ros
```

---

## 🧠 プログラムの構成と設計思想

### 設計コンセプト

#### 1. **完全自律型の探索システム**

従来のロボットシステムでは、地図作成と巡回走行を別々に手動で実行する必要がありました。本システムでは、以下を**完全自動化**:

- 環境探索
- リアルタイム地図作成
- ウェイポイント自動記録
- 地図保存
- 巡回ルート生成
- 繰り返し巡回

**狙い**: ロボットを起動するだけで、探索から巡回まで全て自動実行

---

#### 2. **状況適応型の障害物回避**

##### 基本戦略: 反応的制御

```python
# 0.1秒ごとにセンサーデータを確認
while True:
    if 前方クリア:
        前進
    elif スタック検出:
        脱出動作（90度回転）
    else:
        回転（空間を探す）
```

**利点:**
- 環境変化に即座に対応
- 予測不可能な障害物にも対応
- 柔軟な経路生成

##### センサーデータの活用

```
TurtleBot3 LiDAR (360度、360点)
        ↓
3セクターに分割
├─ 前方（±15度）   : 障害物検出
├─ 左側（15-60度）  : 空間評価
└─ 右側（300-345度）: 空間評価
        ↓
判断ロジック
```

**工夫点:**
- 前方センサー範囲を±15度に狭めることで、狭い通路（柱間1m）を通過可能
- 左右の平均距離を評価し、より広い空間を選択

---

#### 3. **スタック検出と脱出機構**

##### 問題: 振動（オシレーション）

```
柱の前で
→ 左5度回転 → 前進 → 左5度回転 → 前進
（無限ループ）
```

##### 解決策

```python
# 1. スタック検出
if 1秒間で2cm以下しか移動していない:
    スタック判定

# 2. 脱出動作
def escape_maneuver():
    後退（1秒）
    90度回転（確実に方向転換）
    停止
```

**効果:**
- 振動から1秒で脱出
- 確実な方向転換

---

#### 4. **ウェイポイント自動記録システム**

##### コンセプト

探索中に自動的に経路を記録し、巡回走行に利用:

```python
# 探索中、1m移動するごとに位置を記録
if 前回の記録地点から1m以上移動:
    現在位置を記録（x, y, z, 姿勢）
```

**記録内容:**
- 3D座標（x, y, z）
- 姿勢（クォータニオン: qx, qy, qz, qw）

**保存形式（waypoints.txt）:**
```
# Format: x y z qx qy qz qw
-2.000000 0.500000 0.000000 0.000000 0.000000 0.383972 0.923345
-1.234567 1.234567 0.000000 0.000000 0.000000 0.707107 0.707107
...
```

---

#### 5. **完全自動実行システム（entrypoint.sh）**

##### 設計思想

Docker起動だけで全フェーズを自動実行:

```bash
if AUTO_START=true and MISSION_MODE=complete:
    # Phase 0: Gazebo起動・ロボット配置
    起動 & 安定化待機
    
    # Phase 1: 探索
    SLAM起動
    探索プログラム実行（パラメータ付き）
    地図・ウェイポイント保存
    
    # Phase 2: 巡回
    Navigation2起動
    巡回プログラム実行
```

**工夫点:**
- タイムアウト処理（Gazebo起動を最大3分待機）
- プロセス管理（各フェーズの完了を確認）
- ログ分離（各フェーズのログを別ファイルに）

---

### プログラムの主要モジュール

#### exploration_and_patrol.py（探索プログラム）

**役割:**
- 環境探索
- 障害物回避
- ウェイポイント記録
- 地図保存

**主要機能:**

| 機能 | 実装 |
|------|------|
| LiDAR処理 | 360点のデータを3セクターに分割 |
| 障害物回避 | 前方クリアなら前進、否なら回転 |
| スタック検出 | 1秒間で2cm未満の移動 |
| 脱出動作 | 後退 + 90度回転 |
| ウェイポイント | 1m間隔で自動記録 |
| 地図保存 | nav2_map_serverで.yaml/.pgm出力 |

**パラメータ:**

```python
exploration_duration = 180    # 探索時間（秒）
min_waypoints = 10            # 最小ウェイポイント数
obstacle_distance = 0.25      # 障害物検出距離（m）
linear_speed = 0.15           # 前進速度（m/s）
angular_speed = 1.2           # 回転速度（rad/s）
```

---

#### patrol_waypoints.py（巡回プログラム）

**役割:**
- ウェイポイント読み込み
- Navigation2を使った自律移動
- 繰り返し巡回

**動作フロー:**

```
1. waypoints.txtを読み込み
2. Navigation2起動待ち
3. 各ウェイポイントへ順次移動
   ├─ NavigateToPoseアクション送信
   ├─ 到達確認
   └─ 次のウェイポイントへ
4. 全ウェイポイント到達後、最初に戻る
5. 無限ループ
```

---

## 💡 工夫した点・アピールポイント

### 1. **WSL2特化の最適化** ⭐⭐⭐

#### 問題意識

一般的なLinux環境とWSL2では、以下の違いがある:
- GPU加速（D3D12経由）
- systemd対応
- ネットワーク設定

#### 解決策

```dockerfile
# GPU加速設定
ENV LIBGL_ALWAYS_INDIRECT=0
ENV QT_X11_NO_MITSHM=1

# WSLg対応
ENV DISPLAY=host.docker.internal:0.0
```

**効果:**
- Gazeboで30-60FPS達成（GPU加速なしでは10FPS）
- RViz2が正常に動作

---

### 2. **狭い通路対応の障害物回避** ⭐⭐⭐

#### 課題

TurtleBot3 Worldの柱間（約1m）で従来のパラメータではスタック:

```
従来: obstacle_distance=0.30m, 前方範囲±20度
→ 柱間で両側を障害物と誤検出
```

#### 改善

```python
# 前方センサー範囲を狭める
front_range = ±15度（従来±20度）

# 障害物検出距離を短縮
obstacle_distance = 0.25m（従来0.30m）

# 回転速度を上げる
angular_speed = 1.2rad/s（従来0.8rad/s）
```

**結果:**
- 柱間1mを安全に通過
- (-1.5, 1.5)の難所を突破

---

### 3. **振動問題の解決** ⭐⭐⭐

#### 問題

障害物前で前進↔回転を繰り返す振動現象:

```
柱の前:
→ 回転5度 → 前方クリア → 前進
→ 障害物検出 → 回転5度 → 前進
（無限ループ）
```

#### 解決策

```python
# スタック検出
if 1秒間で2cm未満の移動:
    escape_maneuver()
    
def escape_maneuver():
    後退（1秒）        # 障害物から離れる
    90度回転           # 確実に方向転換
```

**効果:**
- 振動から1秒で脱出
- 探索成功率が大幅向上

---

### 4. **完全自動化の実現** ⭐⭐⭐

#### コンセプト

「Docker起動だけで探索・地図作成・巡回まで全自動」

#### 実装

```yaml
# docker-compose.yml
environment:
  - AUTO_START=true
  - MISSION_MODE=complete
```

```bash
# entrypoint.sh
if [ "${AUTO_START}" = "true" ]; then
    case "${MISSION_MODE}" in
        "complete")
            # Phase 0: Gazebo起動
            # Phase 1: 探索 + SLAM
            # Phase 2: 巡回 + Navigation2
        ;;
    esac
fi
```

**利点:**
- 初心者でも簡単に動作確認
- デモンストレーションが容易
- 再現性の高い実験

---

### 5. **開発効率の向上** ⭐⭐

#### Makefile / helper.sh

```bash
# 簡単コマンド
make build      # ビルド
make start      # 起動
make shell      # シェル接続
make gazebo     # Gazebo起動
make check-gpu  # GPU確認
```

**効果:**
- 開発サイクルの高速化
- コマンドの統一化

---

### 6. **堅牢なエラーハンドリング** ⭐⭐

#### タイムアウト処理

```bash
# Gazebo起動を最大3分待機
TIMEOUT=180
while [ $ELAPSED -lt $TIMEOUT ]; do
    if ros2 service list | grep -q "/spawn_entity"; then
        break
    fi
    sleep 5
    ELAPSED=$((ELAPSED + 5))
done
```

#### ログ分離

```bash
# 各フェーズのログを別ファイルに
/tmp/gazebo.log
/tmp/slam.log
/tmp/nav2.log
/tmp/patrol.log
```

**効果:**
- 問題箇所の特定が容易
- デバッグ効率の向上

---

### 7. **パラメータ化による柔軟性** ⭐⭐

全ての主要パラメータを実行時に変更可能:

```bash
ros2 run my_turtlebot3_app exploration_and_patrol \
  --ros-args \
  -p exploration_duration:=300 \
  -p obstacle_distance:=0.22 \
  -p linear_speed:=0.12 \
  -p angular_speed:=1.5
```

**利点:**
- 環境に応じた最適化
- 再ビルド不要

---

### 8. **ドキュメントの充実** ⭐

- README（このファイル）
- インラインコメント（各関数の説明）
- ログメッセージ（動作状況を明示）

```python
self.get_logger().info('='*50)
self.get_logger().info('🔄 左回転開始（左avg=0.60m, 右avg=1.50m）')
self.get_logger().info('✅ 前進開始（回転量=35.2度）')
```

---

## 🤖 AIツールの使用について

### 使用したAIツール

**Claude 3.5 Sonnet (Anthropic)**
- 使用期間: プロジェクト全体
- 使用範囲: 設計・実装・デバッグの全フェーズ

---

### 具体的な使用内容と範囲

#### 1. **環境構築の設計・最適化**（AI貢献度: 80%）

**AIの貢献:**
- WSL2に最適化したDockerfile作成
- GPU加速の設定（WSLg + D3D12）
- docker-compose.ymlの設計
- ネットワーク設定の最適化

**成果物:**
- `Dockerfile`（全体）
- `docker-compose.yml`（全体）
- 環境設定ドキュメント

---

#### 2. **探索アルゴリズムの実装**（AI貢献度: 70%）

**AIの貢献:**
- センサーデータ処理ロジック
- 3セクター分割の提案
- 判断ロジックの実装
- パラメータの推奨値

**人間の調整:**
- 前方センサー範囲（±20度 → ±15度）
- 障害物検出距離（0.30m → 0.25m）
- 実環境でのパラメータチューニング

**成果物:**
- `exploration_and_patrol.py`（基本構造）

---

#### 3. **振動問題のデバッグと解決**（AI貢献度: 90%）

**AIの分析と提案:**
1. 問題原因の特定（回転角度不足）
2. 3つの解決策の提示:
   - 最小回転角度の設定
   - スタック検出の強化
   - 回転方向の固定
3. 各解決策の実装例とトレードオフ

**成果物:**
- スタック検出機能（`is_stuck()`）
- 脱出動作（`escape_maneuver()`）
- 改善版アルゴリズム

---

#### 4. **完全自動化システムの構築**（AI貢献度: 85%）

**AIの貢献:**
- entrypoint.shの設計
- フェーズ管理ロジック
- タイムアウト処理
- エラーハンドリング

**人間の調整:**
- 実環境での待機時間調整
- ログ出力の追加

**成果物:**
- `entrypoint.sh`（全体）

---

#### 5. **ドキュメント作成**（AI貢献度: 95%）

**AIの貢献:**
- 構成の提案
- 各セクションの執筆
- 図表の作成
- マークダウンフォーマット

**人間の確認:**
- 事実確認
- 表現の微調整

**成果物:**
- このREADME（ほぼ全体）

---

### AI使用の利点と学び

#### 利点

1. **開発速度の向上**: 3-5倍速（推定）
2. **品質の向上**: ベストプラクティスの提案
3. **学習効果**: ROSの深い理解

#### 人間が行った重要な判断

1. **要求定義**: 何を作るか
2. **優先順位**: 時間制約下での選択
3. **パラメータ調整**: 実環境での微調整
4. **統合判断**: 各コンポーネントの統合

#### AIの限界

1. **実環境の把握**: センサー値の実際の意味
2. **プロジェクト全体の文脈**: 長期的な設計判断
3. **クリエイティブな発想**: 新しいアプローチの創出

---

### 透明性の確保

このプロジェクトにおけるAIの使用は:

- ✅ **全て開示**: 使用範囲を明確に記載
- ✅ **人間の監督**: 全ての生成コードを確認・テスト
- ✅ **学習重視**: AIの提案を理解した上で実装
- ✅ **著作権尊重**: オリジナルコードとして構築

**AIは「共同開発者」として機能し、最終的な判断と責任は人間が負っています。**

---

## 🔧 トラブルシューティング

### よくある問題と解決策

#### 1. GPU加速が効かない

**症状:**
- Gazeboが非常に遅い（10FPS以下）
- `glxinfo -B`で`llvmpipe`が表示

**解決策:**

```bash
# GPU確認
docker exec turtlebot3_simulation glxinfo -B

# D3D12とGPU名が表示されない場合
# Windowsを最新版に更新
# Docker Desktopを最新版に更新
```

---

#### 2. ロボットが動かない

**症状:**
- Gazeboは起動するが、ロボットが反応しない

**確認事項:**

```bash
# トピック確認
ros2 topic list

# /cmd_velが存在するか
ros2 topic echo /cmd_vel

# ノード確認
ros2 node list
```

---

#### 3. 地図が保存されない

**症状:**
- 探索完了後、地図ファイルがない

**解決策:**

```bash
# mapsディレクトリを確認
docker exec turtlebot3_simulation ls -la /root/maps/

# 手動で地図保存
docker exec -it turtlebot3_simulation bash
ros2 run nav2_map_server map_saver_cli -f /root/maps/test_map
```

---

#### 4. Navigation2が起動しない

**症状:**
- `navigation2.launch.py`でエラー

**解決策:**

```bash
# 地図ファイルの存在確認
ls /root/maps/exploration_map.yaml

# 地図ファイルのパスを確認
ros2 launch turtlebot3_navigation2 navigation2.launch.py \
  use_sim_time:=True \
  map:=/root/maps/exploration_map.yaml
```

---

## 📚 参考資料

### 公式ドキュメント

- [ROBOTIS e-Manual: TurtleBot3](https://emanual.robotis.com/docs/en/platform/turtlebot3/)
- [ROS2 Humble Documentation](https://docs.ros.org/en/humble/)
- [Navigation2 Documentation](https://navigation.ros.org/)
- [Cartographer ROS Documentation](https://google-cartographer-ros.readthedocs.io/)

### 開発環境

- [Docker Documentation](https://docs.docker.com/)
- [WSL2 Documentation](https://docs.microsoft.com/en-us/windows/wsl/)

---

## 📝 ライセンス

このプロジェクトはApache License 2.0の下で公開されています。

---

## 👤 作成者

**プロジェクト作成者:** 　野村　琢磨  
**作成日:** 2025年10月31日  
**環境:** Windows 11 + WSL2 + Docker + ROS2 Humble

---

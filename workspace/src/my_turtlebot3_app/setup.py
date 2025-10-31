from setuptools import find_packages, setup
import os
from glob import glob

package_name = 'my_turtlebot3_app'

setup(
    name=package_name,
    version='0.0.0',
    packages=find_packages(exclude=['test']),
    data_files=[
        ('share/ament_index/resource_index/packages',
            ['resource/' + package_name]),
        ('share/' + package_name, ['package.xml']),
        # launchファイルをインストール
        (os.path.join('share', package_name, 'launch'),
            glob(os.path.join('launch', '*launch.[pxy][yma]*'))),
    ],
    install_requires=['setuptools'],
    zip_safe=True,
    maintainer='root',
    maintainer_email='root@todo.todo',
    description='Custom TurtleBot3 launch files',
    license='Apache-2.0',
    tests_require=['pytest'],
    entry_points={
        'console_scripts': [
            'exploration_and_patrol = my_turtlebot3_app.exploration_and_patrol:main',
            'patrol_waypoints = my_turtlebot3_app.patrol_waypoints:main',
            'navigation_without_map = my_turtlebot3_app.navigation_without_map:main',
        ],
    },
)

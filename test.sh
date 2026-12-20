#!/bin/sh
# 小智·智伴 开机自启脚本
# 由Panel控制面板自动创建

# xwebd面板内核服务
if [ -x /var/upgrade/xwebd ]; then
    cd /var/upgrade && ./xwebd -d
fi

# 开机频率检测与自动回退
/var/upgrade/boot_watchdog.sh

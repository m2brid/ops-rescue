#!/usr/bin/env bash
# OpsWatch 巡检脚本
# 用途：一键输出主机健康快照，用于日常巡检与故障初判
# 用法：bash scripts/healthcheck.sh [主机角色 web|db]

set -uo pipefail
ROLE="${1:-web}"

echo "========== 主机信息 =========="
hostname
uptime

echo "========== 负载 =========="
uptime | awk -F'load average:' '{print "load avg:" $2}'
echo "CPU 核数: $(nproc)"

echo "========== 内存 =========="
free -h

echo "========== 磁盘 =========="
df -h | grep -E 'Filesystem|/$'
echo "--- inode ---"
df -i | grep -E 'Filesystem|/$'

echo "========== 连接统计 =========="
ss -s

echo "========== TIME_WAIT 数量 =========="
ss -tan state time-wait | wc -l

echo "========== 关键服务 =========="
for svc in sshd firewalld nginx mysqld redis; do
  if systemctl is-active --quiet "$svc" 2>/dev/null; then
    echo "[OK]   $svc"
  else
    echo "[DOWN] $svc"
  fi
done

echo "========== 端口监听 =========="
ss -lntp | grep -E ':(80|8000|3306|6379|9090|9104)\b' || echo "(无关键端口监听)"

echo "========== 慢查询（db 角色） =========="
if [[ "$ROLE" == "db" ]]; then
  mysql -e "SHOW GLOBAL STATUS LIKE 'Slow_queries';" 2>/dev/null || echo "(需 mysql 客户端凭据)"
fi

echo "========== OOM 历史 =========="
dmesg -T 2>/dev/null | grep -i 'killed process' | tail -n 5 || echo "(无 OOM 记录)"

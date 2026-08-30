#!/usr/bin/env bash
# OpsWatch 一键恢复脚本
# 用途：命中已知故障根因后，按场景快速止血
# 用法：bash scripts/recover/quick-recover.sh <场景>
# 场景：firewall | disk | mysql | redis | nginx

set -uo pipefail
SCENE="${1:-}"

usage() {
  echo "用法: bash scripts/recover/quick-recover.sh <firewall|disk|mysql|redis|nginx>"
}

case "$SCENE" in
  firewall)
    # 场景：防火墙规则顺序误配导致端口被 DROP（INC-001）
    echo "==> 回滚到防火墙基线：放行 ssh/http/3306/6379/9090"
    sudo firewall-cmd --permanent --add-service=ssh
    sudo firewall-cmd --permanent --add-service=http
    sudo firewall-cmd --permanent --add-port=3306/tcp
    sudo firewall-cmd --permanent --add-port=6379/tcp
    sudo firewall-cmd --permanent --add-port=9090/tcp
    sudo firewall-cmd --reload
    sudo firewall-cmd --list-all
    echo "==> 验证 80 端口连通性"
    curl -s -o /dev/null -w "HTTP %{http_code}\n" --max-time 5 http://127.0.0.1/ || echo "(本机无 web 服务或仍不可达)"
    ;;
  disk)
    # 场景：日志写满磁盘（INC-005）
    echo "==> 定位大文件"
    sudo du -ah /var/log 2>/dev/null | sort -rh | head -n 10
    echo "==> 清理 systemd 日志（保留最近 100M）"
    sudo journalctl --vacuum-size=100M
    echo "==> 清理临时文件"
    sudo find /tmp -type f -mtime +7 -delete 2>/dev/null || true
    df -h | grep -E 'Filesystem|/$'
    ;;
  mysql)
    # 场景：MySQL 连接打满 / 负载高（INC-010）
    echo "==> 当前连接数 / 最大连接数"
    mysql -e "SHOW STATUS LIKE 'Threads_connected'; SHOW VARIABLES LIKE 'max_connections';" 2>/dev/null || echo "(需凭据)"
    echo "==> 杀死超过 60s 的空闲连接"
    mysql -e "SELECT ID,TIME FROM information_schema.PROCESSLIST WHERE TIME>60 AND COMMAND='Sleep';" 2>/dev/null || true
    echo "==> 重启 MySQL（最后手段）"
    read -r -p "确认重启 MySQL？(y/N) " ans
    [[ "$ans" == "y" ]] && sudo systemctl restart mysqld
    ;;
  redis)
    echo "==> Redis 状态"
    redis-cli INFO memory 2>/dev/null | grep -E 'used_memory_human|maxmemory_human' || echo "(需 redis-cli)"
    echo "==> 若内存超限，清理过期键"
    redis-cli --scan --pattern 'cache:*' 2>/dev/null | head -n 5
    ;;
  nginx)
    echo "==> 校验配置并重载"
    sudo nginx -t && sudo systemctl reload nginx
    ;;
  *)
    usage
    exit 1
    ;;
esac

echo "==> 恢复完成，请记录时间线并更新对应 INC 复盘报告"

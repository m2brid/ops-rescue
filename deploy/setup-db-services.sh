#!/usr/bin/env bash
# OpsWatch db01 数据服务部署脚本
# 用途：启动 MySQL/Redis，建库建用户，应用调优基线，放行防火墙
# 运行：bash setup-db-services.sh（在 db01 上以 root 执行）
set -e

echo "==> 启动服务"
systemctl enable --now mysqld redis

echo "==> 建库建用户"
mysql -e "CREATE DATABASE IF NOT EXISTS opsdb CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci; CREATE USER IF NOT EXISTS 'opswatch'@'192.168.88.%' IDENTIFIED BY 'OpsWatch@2026'; GRANT ALL PRIVILEGES ON opsdb.* TO 'opswatch'@'192.168.88.%'; FLUSH PRIVILEGES;"

echo "==> MySQL 调优基线"
mkdir -p /var/log/mysql && chown mysql:mysql /var/log/mysql
cat > /etc/my.cnf.d/99-opswatch.cnf <<'EOF'
[mysqld]
bind-address = 192.168.88.12
innodb_buffer_pool_size = 1G
innodb_buffer_pool_instances = 4
max_connections = 300
slow_query_log = 1
slow_query_log_file = /var/log/mysql/slow.log
long_query_time = 1
innodb_flush_log_at_trx_commit = 2
character-set-server = utf8mb4
collation-server = utf8mb4_general_ci
EOF
systemctl restart mysqld

echo "==> Redis 配置（绑内网 + 密码）"
sed -i 's/^bind .*/bind 127.0.0.1 192.168.88.12/' /etc/redis/redis.conf
grep -q '^requirepass ' /etc/redis/redis.conf || echo 'requirepass OpsWatch@2026' >> /etc/redis/redis.conf
systemctl restart redis

echo "==> 放行防火墙端口"
firewall-cmd --permanent --add-port=3306/tcp --add-port=6379/tcp
firewall-cmd --reload

echo "==> 验证"
systemctl is-active mysqld redis
ss -lntp | grep -E ':3306|:6379'

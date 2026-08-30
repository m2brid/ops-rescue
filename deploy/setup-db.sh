#!/usr/bin/env bash
set -euo pipefail

# OpsWatch db01 初始化脚本
# 用途：hostname / 时区 / 基础包 / firewalld 基线 / MySQL + Redis / 内核调优基线
# 运行：sudo bash deploy/setup-db.sh

if [[ $EUID -ne 0 ]]; then
  echo "请用 sudo 运行本脚本" >&2
  exit 1
fi

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> 设置 hostname"
hostnamectl set-hostname db01

echo "==> 设置时区"
timedatectl set-timezone Asia/Shanghai

echo "==> 安装基础包 + 数据服务"
dnf install -y vim curl wget git net-tools bind-utils \
  htop sysstat lsof psmisc tcpdump mysql-server redis

echo "==> 配置 firewalld 基线"
systemctl enable --now firewalld
firewall-cmd --permanent --add-service=ssh
firewall-cmd --permanent --add-port=3306/tcp   # MySQL（仅内网访问）
firewall-cmd --permanent --add-port=6379/tcp   # Redis（仅内网访问）
firewall-cmd --permanent --add-port=9090/tcp   # node_exporter
firewall-cmd --permanent --add-port=9104/tcp   # mysqld_exporter
firewall-cmd --reload
firewall-cmd --list-all

echo "==> 应用 MySQL 调优基线"
cp "${ROOT_DIR}/configs/mysql/my.cnf" /etc/my.cnf.d/99-opswatch.cnf

echo "==> 启动服务"
systemctl enable --now mysqld redis

echo "==> 配置 journald"
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/ops.conf <<'EOF'
[Journal]
SystemMaxUse=200M
SystemMaxFileSize=50M
EOF
systemctl restart systemd-journald

echo "==> 应用内核调优基线"
cp "${ROOT_DIR}/configs/sysctl.conf" /etc/sysctl.d/99-opswatch.conf
sysctl --system

echo "==> db01 初始化完成"
echo "    请继续执行 mysql_secure_installation 并建库建用户（见 docs/02-deployment.md 第 5 节）"

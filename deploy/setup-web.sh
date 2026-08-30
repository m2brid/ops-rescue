#!/usr/bin/env bash
set -euo pipefail

# OpsWatch web01 初始化脚本
# 用途：hostname / 时区 / 基础包 / firewalld 基线 / journald / 内核调优基线
# 运行：sudo bash deploy/setup-web.sh

if [[ $EUID -ne 0 ]]; then
  echo "请用 sudo 运行本脚本" >&2
  exit 1
fi

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> 设置 hostname"
hostnamectl set-hostname web01

echo "==> 设置时区"
timedatectl set-timezone Asia/Shanghai

echo "==> 安装基础包"
dnf install -y vim curl wget git net-tools bind-utils \
  htop sysstat lsof psmisc tcpdump nginx \
  python3 python3-pip policycoreutils-python-utils

echo "==> 配置 firewalld 基线（默认拒绝，只放行必要端口）"
systemctl enable --now firewalld
firewall-cmd --permanent --add-service=ssh
firewall-cmd --permanent --add-service=http
firewall-cmd --permanent --add-service=https
firewall-cmd --permanent --add-port=9090/tcp   # node_exporter
firewall-cmd --reload
firewall-cmd --list-all

echo "==> 放行 SELinux：Nginx 反代到后端"
setsebool -P httpd_can_network_connect 1 || true

echo "==> 配置 journald（限制日志体积，防磁盘写满）"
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

echo "==> web01 初始化完成"
echo "    后续步骤见 docs/02-deployment.md（部署平台 + agent）"

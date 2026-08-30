#!/usr/bin/env bash
# OpsWatch web01 应用服务部署脚本
# 用途：Nginx 反向代理、SELinux 放行、内核调优、启动 agent
# 前置：uvicorn 已在 127.0.0.1:8000 运行；/root/ 下已有 ops-watch.conf 与 sysctl.conf
set -e

echo "==> Nginx 反向代理"
cp /root/ops-watch.conf /etc/nginx/conf.d/ops-watch.conf
setsebool -P httpd_can_network_connect 1
systemctl enable --now nginx

echo "==> 内核调优基线"
cp /root/sysctl.conf /etc/sysctl.d/99-opswatch.conf
sysctl --system > /dev/null 2>&1 || true

echo "==> 启动 agent（上报走 Nginx 80）"
cd /opt/opswatch
nohup python3 app/agent/agent.py --server http://127.0.0.1/api/v1/report --interval 15 > /var/log/opswatch-agent.log 2>&1 &
sleep 3

echo "==> 验证"
curl -s --max-time 5 http://127.0.0.1/healthz
echo
systemctl is-active nginx
ss -lntp | grep -E ':80\b|:8000\b'

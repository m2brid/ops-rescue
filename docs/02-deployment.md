# 02 · 环境部署手册

> 目标：在两台 VirtualBox VM 上，从零部署可运行的 OpsWatch 平台与被管端 agent，全部步骤可复现。

## 1. 前置准备

- 宿主机：Windows + VirtualBox 7.x，内存 ≥ 16G
- ISO：Rocky Linux 9.x **Minimal**（官方下载：https://rockylinux.org/download ，选 x86_64 Minimal）
- 工具：宿主机安装 Git（用于 clone 本项目）

## 2. 创建虚拟机

两台 VM 参数如下：

| 项 | web01 | db01 |
|----|-------|------|
| 内存 | 5120 MB | 4096 MB |
| 处理器 | 4 vCPU | 2 vCPU |
| 磁盘 | 40G（动态分配） | 40G（动态分配） |
| 网卡1 | NAT | NAT |
| 网卡2 | Host-Only | Host-Only |

安装时选 Minimal Install，设置 root 密码，创建普通用户 `ops`。

## 3. 网络配置（两台都要做）

### 3.1 确认网卡名

```bash
nmcli device status
# 通常 NAT=ens33, Host-Only=ens37
```

### 3.2 配置 Host-Only 静态 IP

web01：

```bash
sudo nmcli con mod ens37 ipv4.addresses 192.168.88.11/24
sudo nmcli con mod ens37 ipv4.method manual
sudo nmcli con up ens37
```

db01（IP 换成 .12）：

```bash
sudo nmcli con mod ens37 ipv4.addresses 192.168.88.12/24
sudo nmcli con mod ens37 ipv4.method manual
sudo nmcli con up ens37
```

验证互通：`ping -c 3 192.168.88.12`（从 web01）。

## 4. 基础初始化

将本项目 clone 到两台机器（或先在宿主机 clone 后 scp 进去）：

```bash
sudo dnf install -y git
git clone https://github.com/<your>/ops-rescue.git
cd ops-rescue
```

执行初始化脚本（已包含 hostname、时区、dnf 源、基础包、firewalld 基线、journald 配置）：

```bash
# web01
sudo bash deploy/setup-web.sh
# db01
sudo bash deploy/setup-db.sh
```

## 5. db01：部署 MySQL + Redis

```bash
sudo dnf install -y mysql-server redis
sudo systemctl enable --now mysqld redis

# MySQL 初始安全
sudo mysql_secure_installation

# 建库建用户（按 configs/mysql/my.cnf 调整后）
sudo mysql -e "CREATE DATABASE opsdb CHARACTER SET utf8mb4;
CREATE USER 'opswatch'@'192.168.88.%' IDENTIFIED BY '<强密码>';
GRANT ALL ON opsdb.* TO 'opswatch'@'192.168.88.%'; FLUSH PRIVILEGES;"
```

将 `configs/mysql/my.cnf` 覆盖 `/etc/my.cnf.d/mysql-server.cnf` 后重启：

```bash
sudo cp configs/mysql/my.cnf /etc/my.cnf.d/99-opswatch.cnf
sudo systemctl restart mysqld
```

## 6. web01：部署平台与 agent

```bash
# Python 环境
sudo dnf install -y python3 python3-pip
python3 -m venv ~/ops-venv
source ~/ops-venv/bin/activate
pip install -r app/requirements.txt
```

启动应用（生产用 gunicorn + uvicorn worker，开发可用 uvicorn）：

```bash
# 开发验证
uvicorn app.main:app --host 127.0.0.1 --port 8000
# 生产（systemd 托管，见 deploy/）
gunicorn app.main:app -k uvicorn.workers.UvicornWorker -w 4 -b 127.0.0.1:8000
```

部署 Nginx 反向代理：

```bash
sudo dnf install -y nginx
sudo cp configs/nginx/ops-watch.conf /etc/nginx/conf.d/
sudo systemctl enable --now nginx
```

启动被管端 agent（监控 web01 自己）：

```bash
python3 app/agent/agent.py --server http://127.0.0.1/api/v1/report
```

## 7. 验证

```bash
# 平台健康
curl -s http://127.0.0.1/healthz

# 资产列表（应能看到 web01/db01 上报的资产）
curl -s http://127.0.0.1/api/v1/servers

# 手动上报一次心跳
curl -s -X POST http://127.0.0.1/api/v1/report \
  -H 'Content-Type: application/json' \
  -d '{"hostname":"web01","ip":"192.168.88.11","cpu":12.5,"mem":43.2,"disk":61.0,"load":0.8}'
```

## 8. 部署监控（可观测性，防复发的基础）

```bash
# 三台（含宿主机可选）安装 exporter
sudo dnf install -y golang-github-prometheus-node-exporter
sudo systemctl enable --now prometheus-node-exporter

# web01 或独立机器装 Prometheus，套用 monitoring/ 下的配置
```

详见 `monitoring/`。

## 9. 常见坑

- Host-Only 网段与 VirtualBox 默认可能不同，以 `VirtualBox → 全局设定 → 网络` 里的 Host-Only 网卡为准
- SELinux 下 Nginx 反代到 8000 端口需 `setsebool -P httpd_can_network_connect 1`
- MySQL 8 默认 auth 插件为 caching_sha2_password，客户端需支持，或改 mysql_native_password

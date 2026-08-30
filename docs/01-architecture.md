# 01 · 架构设计

## 1. 业务定位

OpsWatch 是一套面向中小团队的服务器监控与资产管理平台，核心目标：

- 把分散的服务器资产纳入统一台账（CMDB）
- 通过被管端 agent 采集指标与心跳，实现状态可视化与失联发现
- 用规则引擎把"异常"变成"告警"，让问题在用户感知前被发现

**设计原则：自举闭环。** 平台运行在 web01/db01 之上，同时监控这两台机器自己。这带来两个好处：一是监控对象（承载平台的服务器）本身具备真实业务负载，故障现象不会失真；二是平台始终处于"自我验证"状态，任何一层出问题都能被它自己暴露出来。

## 2. 组件与数据流

```
被管服务器(agent, psutil 采集)
        │  POST /api/v1/report  (心跳 15s / 指标 60s)
        ▼
web01 ── Nginx :80 ──► FastAPI :8000 (uvicorn/gunicorn)
        │                    │
        │ 资产/告警/指标      │ 心跳去重 / 热点缓存 / 限流
        ▼                    ▼
db01 ── MySQL 8 :3306    Redis :6379
```

### 2.1 数据流细节

| 链路 | 协议 | 频率 | 说明 |
|------|------|------|------|
| agent → 平台 | HTTP POST | 心跳 15s / 指标 60s | 短连接，高 QPS，是网络调优的主要压力源 |
| 平台 → MySQL | TCP 3306 | 按需 | 资产、告警、指标聚合写入与查询 |
| 平台 → Redis | TCP 6379 | 按需 | 心跳去重、服务器详情热点缓存、上报限流 |
| 用户 → 平台 | HTTP 80 | 按需 | 资产查询、告警查询、详情页 |

### 2.2 关键 API

| 方法 | 路径 | 用途 |
|------|------|------|
| GET | `/healthz` | 平台健康检查 |
| GET | `/api/v1/servers` | 资产列表（分页/筛选） |
| GET | `/api/v1/servers/{id}` | 服务器详情（含最新指标） |
| POST | `/api/v1/report` | agent 上报心跳 + 指标 |
| GET | `/api/v1/alerts` | 告警列表 |
| GET | `/metrics` | 平台自身 Prometheus 指标 |

## 3. 网络拓扑

每台 VM 双网卡，职责分离：

| 网卡 | 模式 | 网段 | 用途 |
|------|------|------|------|
| ens33 | NAT | DHCP | 出外网（dnf 装包、同步时间） |
| ens37 | Host-Only | 192.168.88.0/24 | 业务流量（VM 互通 + 宿主机访问） |

静态 IP 规划：

| 主机 | 业务 IP | 角色 | 关键端口 |
|------|---------|------|----------|
| web01 | 192.168.88.11 | Nginx + FastAPI + agent | 80, 8000 |
| db01 | 192.168.88.12 | MySQL + Redis + agent | 3306, 6379 |

**安全边界（基线）**：

- MySQL 只绑定 `192.168.88.12`，不对 NAT 网段开放
- Redis 绑定 `127.0.0.1 192.168.88.12`，requirepass 开启
- firewalld 默认拒绝，只放行 80 / 3306 / 6379 / 9090（node_exporter）/ 9104（mysqld_exporter）
- SELinux 保持 enforcing，用正确上下文放行，而非一关了之

## 4. 容量规划（宿主机 16G）

| 项 | web01 | db01 | 宿主保留 |
|----|-------|------|----------|
| 内存 | 5G | 4G | ~7G（含 Windows 与 VirtualBox 开销） |
| vCPU | 4 | 2 | — |
| 磁盘 | 40G | 40G | — |

db01 内存分配参照：MySQL `innodb_buffer_pool_size = 1G`，Redis `maxmemory = 512M`，余量留给系统与 OS cache。

## 5. 可观测性

- **指标**：node_exporter（宿主机系统指标）+ mysqld_exporter（MySQL 指标）+ 平台 `/metrics`
- **存储**：Prometheus 抓取，Grafana 展示
- **告警**：Alertmanager 规则触发，通知渠道本地模拟（Webhook）
- **日志**：平台与应用日志统一走 systemd journal + 文件轮转（logrotate），避免 INC-005 类磁盘写满

## 6. 为什么是这套选型

| 决策 | 选择 | 理由 |
|------|------|------|
| 系统 | Rocky Linux 9 | 红帽系，生产主流，systemd/firewalld/SELinux 全覆盖 |
| 后端 | FastAPI + uvicorn/gunicorn | 异步 I/O，天然扛高并发指标上报，调优空间大 |
| 数据 | MySQL 8 + Redis | 关系型账本 + 热点缓存，故障场景丰富且贴近生产 |
| 监控 | Prometheus 全家桶 | 行业标准，简历加分项，与"规避重复故障"直接挂钩 |

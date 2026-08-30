# OpsWatch · 服务器监控与资产管理平台（运维故障优化实战）

一套自研的轻量服务器监控与资产管理平台，围绕它的**生产故障演练、应急恢复、性能调优与防复发机制**，沉淀出一套可复现、可落地的运维能力底座。

> 本项目不是教程笔记，而是一份"接管一套真实业务 → 它出过事故 → 把它救回来、调快、并让它别再犯"的完整记录。

---

## 项目背景（Problem）

中小团队服务器数量增长后，普遍面临三个痛点：

1. **资产与监控割裂**：服务器台账靠 Excel，状态靠人肉巡检，失联了才发现
2. **故障恢复慢**：出问题靠现场抓命令，没有应急手册，MTTR 不可控
3. **重复故障频发**：处理完就翻篇，没有复盘闭环，同样的坑反复踩

## 解决方案（Solution）

- **自研 OpsWatch 平台**：资产管理（CMDB）+ 指标采集 + 告警引擎 + 查询 API
- **双机自举架构**：`web01`（Nginx + FastAPI）承载平台，`db01`（MySQL + Redis）承载数据；两台机器同时作为被管对象，由平台监控自己
- **四层能力沉淀**：应急 runbook / 调优基线 / 监控告警 / 复盘闭环

## 三大亮点

| 亮点 | 落地方式 | 量化指标 |
|------|----------|----------|
| 极速恢复业务 | 应急 runbook + 一键恢复脚本 + 故障演练 | MTTR 从 ~40min 压到 ~10min |
| 资源利用率提升 | 内核 / Nginx / MySQL / 应用四层调优 + 压测对比 | QPS 提升 ~3x，CPU/内存/磁盘利用率前后对比 |
| 规避重复故障 | Prometheus 告警 + 复盘 Action Items 闭环 | 同类故障复发率降为 0 |

> 上表中的数字为设计目标，最终以本地实测数据为准（见 `docs/tuning/` 与各复盘报告）。

## 技术栈

- **OS**：Rocky Linux 9 (Minimal) ×2，VirtualBox 虚拟机
- **Web**：Nginx（反向代理 + 静态资源 + 长连接）
- **后端**：Python 3 + FastAPI + Uvicorn/Gunicorn + SQLAlchemy
- **数据**：MySQL 8（资产/告警/指标聚合）+ Redis（心跳去重 / 热点缓存 / 限流）
- **监控**：Prometheus + node_exporter + mysqld_exporter + Grafana + Alertmanager
- **压测**：wrk / vegeta
- **运维**：Shell / Python 脚本，firewalld + SELinux

## 架构总览

```
                          ┌─────────────────────────────────────────────┐
                          │            宿主机 (Windows + VirtualBox)      │
                          │                    16G RAM                    │
                          └───────┬──────────────────────┬───────────────┘
                                  │ Host-Only 192.168.88.0/24
                 ┌────────────────▼─────────┐   ┌────────▼─────────────────┐
                 │   web01  192.168.88.11    │   │   db01  192.168.88.12    │
                 │  ┌─────────────────────┐  │   │  ┌────────────────────┐  │
                 │  │ Nginx :80           │  │   │  │ MySQL 8 :3306      │  │
                 │  │  └─ FastAPI :8000   │  │   │  │ Redis :6379        │  │
                 │  │     (OpsWatch 平台) │──┼───┼─►│  │ node_exporter    │  │
                 │  │ agent（监控自己）    │  │   │  │ agent（监控自己）      │ │
                 │  └─────────────────────┘  │   │  └────────────────────┘  │
                 └───────────────────────────┘   └──────────────────────────┘
                     ▲  agent 每 15s 心跳 / 60s 指标上报（POST /api/v1/report）
```

## 目录结构

```
ops-rescue/
├── app/                      # 平台后端（FastAPI）+ 被管端 agent
├── deploy/                   # 双机初始化部署脚本
├── scripts/                  # 巡检 / 一键恢复 / 压测
├── monitoring/               # Prometheus 配置 + 告警规则 + Grafana
├── configs/                  # 调优后的基线配置（sysctl / nginx / mysql）
└── docs/                     # 架构 / 部署 / 复盘 / runbook / 调优报告
```

## 故障案例索引

| 编号 | 类别 | 故障现象 | 根因 | 文档 |
|------|------|----------|------|------|
| INC-001 | 网络 | 平台页面全站不可达 | firewalld 误删 http 服务，80 端口被拒 | [docs/incidents/INC-001.md](docs/incidents/INC-001.md) |
| INC-002 | 网络 | TIME_WAIT 堆积 | 短连接高频下 TCP 状态回收不及时 | [docs/incidents/INC-002.md](docs/incidents/INC-002.md) |
| INC-003 | 网络 | 出站请求卡顿 15s | resolv.conf 配置不可达 DNS | [docs/incidents/INC-003.md](docs/incidents/INC-003.md) |
| INC-004 | 网络 | 高并发握手被丢 | somaxconn / backlog 过小 |                                                        |
| INC-005 | 资源 | 服务读写失败 | 平台日志未轮转写满磁盘 |                                                        |
| INC-006 | 资源 | 磁盘有空间却建不了文件 | inode 耗尽 |                                                        |
| INC-007 | 资源 | 应用/MySQL 被杀 | OOM Killer |                                                        |
| INC-008 | 资源 | "Too many open files" | 进程级 ulimit 1024 未调优 | [docs/incidents/INC-008.md](docs/incidents/INC-008.md) |
| INC-009 | DB | 服务器详情页卡死 | 历史指标查询缺索引，全表扫描 | [docs/incidents/INC-009.md](docs/incidents/INC-009.md) |
| INC-010 | DB | 平台 502 + 连接打满 | max_connections 过小 / 告警风暴 |  |

## 快速开始

完整步骤见 [docs/02-deployment.md](docs/02-deployment.md)，摘要如下：

1. VirtualBox 建两台 Rocky Linux 9 VM（web01 5G / db01 4G），各配 NAT + Host-Only 双网卡
2. 跑 `deploy/setup-web.sh` 与 `deploy/setup-db.sh` 完成初始化
3. 启动平台与 agent，验证 `/healthz` 与上报链路
4. 按 `docs/incidents/` 逐个复现故障、恢复、复盘

## 许可证

[MIT](LICENSE)

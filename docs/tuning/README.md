# 调优基线索引

> 目标：每项调优都有"调优前 → 调优后"的实测对比数据。本文是索引，各分项报告见下表。

## 调优矩阵

| 层 | 项 | 预期收益 | 报告 |
|----|----|----------|------|
| 内核 | `net.core.somaxconn` / `tcp_max_syn_backlog` | 高并发握手不再丢 | 待补充 |
| 内核 | `tcp_tw_reuse` / `tcp_fin_timeout` | TIME_WAIT 快速回收，端口不再耗尽 | 待补充 |
| 内核 | `vm.swappiness` | 降低 swap 抖动，DB 性能稳定 | 待补充 |
| 内核 | `fs.file-max` / ulimit | 突破 fd 上限，高并发不再报错 | 待补充 |
| Nginx | worker 数 / keepalive / gzip / upstream 长连接 | 吞吐提升、后端连接复用 | 待补充 |
| MySQL | `innodb_buffer_pool_size` / `max_connections` | 命中率提升、连接打满消除 | 待补充 |
| MySQL | 慢查询 + 索引优化 | 详情页 12s → <200ms | 见 INC-009 |
| Redis | maxmemory / 持久化策略 | 内存可控、写入不阻塞 | 待补充 |
| 应用 | Gunicorn worker 数 / SQLAlchemy 连接池 | 并发上报吞吐提升 | 待补充 |
| 系统 | transparent hugepage / 挂载 noatime | 数据库场景降低延迟抖动 | 待补充 |

## 压测基线（统一方法）

- 工具：wrk / vegeta（不用 ab，单线程模型有瓶颈，数据失真）
- 场景 1（写链路）：`POST /api/v1/report`，模拟 200 agent 并发上报
- 场景 2（读链路）：`GET /api/v1/servers` 与 `GET /api/v1/servers/{id}`
- 记录指标：QPS、P99 延迟、CPU 均值、内存、磁盘 IO、连接数

## 数据记录规范

每项调优报告必须包含：

1. 变更前配置与实测数据（截图/命令输出留存）
2. 变更动作（具体命令与参数）
3. 变更后实测数据
4. 对比结论与副作用说明

> 空口谈"提升了多少"没有意义，本目录所有数字均以压测输出为准。

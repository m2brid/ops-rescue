# 调优报告：uvicorn 单 worker → 多 worker

## 1. 背景

OpsWatch 平台的上报接口 `POST /api/v1/report` 是 agent 高频调用的短连接写链路。平台初始以 uvicorn 单进程运行，在 4 vCPU 的 web01 上只占用单个核心，CPU 利用率低，成为吞吐瓶颈。

## 2. 压测方法

| 项 | 值 |
|----|----|
| 压测机 | db01（与被测服务分离，避免资源竞争） |
| 目标 | `http://192.168.88.11/api/v1/report`（经 Nginx 反代） |
| 工具 | ApacheBench (ab) |
| 请求量 | 10000 次，并发 100（短连接） |
| payload | `scripts/benchmark/report.json` |

## 3. 调优前基线（单 worker）

```
Requests per second:    836.15 [#/sec]
Time per request:       119.596 [ms] (mean)
Failed requests:        0
```

## 4. 调优动作

将 uvicorn worker 数从 1 提升到 4，对齐 4 个 vCPU：

```
ExecStart=/usr/local/bin/uvicorn app.main:app --host 127.0.0.1 --port 8000 --workers 4
```

应用方式：修改 `deploy/systemd/opswatch-api.service`，`systemctl daemon-reload && systemctl restart opswatch-api`。

验证：`ps` 确认 1 个 master + 4 个 worker 进程（multiprocessing spawn）。

## 5. 调优后（4 worker）

```
Requests per second:    1235.23 [#/sec]
Time per request:       80.957 [ms] (mean)
Failed requests:        0
```

## 6. 结果对比

| 指标 | 调优前 | 调优后 | 变化 |
|------|--------|--------|------|
| QPS | 836 | 1235 | **+48%** |
| 平均延迟 | 119.6 ms | 81.0 ms | -32% |

## 7. 补充：keep-alive 场景

连接复用（`ab -k -c 200`）下 QPS 达 2001，说明短连接场景的 TCP 三次握手与连接建立是主要开销来源，而非应用处理能力。

## 8. 结论与后续

- worker 1→4 使 CPU 利用率对齐核数，QPS 提升 48%，延迟下降 32%
- 短连接上报场景下，连接建立开销显著，后续可配合内核参数（`tcp_tw_reuse` / `tcp_fin_timeout`，已在 `configs/sysctl.conf`）进一步降低 TIME_WAIT 影响
- 下一层调优方向：Nginx `worker_connections` 与 upstream keepalive（已配置，待专项压测验证）

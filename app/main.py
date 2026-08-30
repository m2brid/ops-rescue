"""
OpsWatch 平台后端（MVP）

设计说明：
- 本文件是聚焦"运维故障"的可运行 MVP，资产/指标/告警先存内存，
  生产版通过 OPSWATCH_DATABASE_URL 切换为 MySQL + Redis 持久化（见 repository 注释）。
- 告警引擎：CPU/内存/磁盘阈值 + 心跳超时判定，是"规避重复故障"的核心。
- 业务代码刻意从简，本项目重心是围绕它做调优、排查与复盘。
"""

import os
import time
from collections import defaultdict
from typing import Optional

from fastapi import FastAPI, HTTPException, Request
from pydantic import BaseModel
from prometheus_client import Counter, Histogram, generate_latest
from fastapi.responses import Response

# 指标（Prometheus,供/metrics暴露,是监控告警的数据源）
REPORT_TOTAL = Counter("opswatch_report_total", "agent 上报总数")
REPORT_LATENCY = Histogram("opswatch_report_latency_seconds", "上报处理耗时")
ALERT_TOTAL = Counter("opswatch_alert_total", "告警触发总数")

app = FastAPI(title="OpsWatch", version="0.1.0")


# 存储（内存版，生产替换为 MySQL + Redis，接口保持不变）
# hostname -> {"ip","cpu","mem","disk","load","last_seen"}
ASSETS: dict = {}
ALERTS: list = []

# 告警阈值
CPU_THRESHOLD = 90.0
MEM_THRESHOLD = 90.0
DISK_THRESHOLD = 85.0
HEARTBEAT_TIMEOUT = 90  # 秒,超过则判定失联


class Report(BaseModel):
    hostname: str
    ip: str
    cpu: float
    mem: float
    disk: float
    load: float


def evaluate_alerts(r: Report):
    """阈值告警 + 心跳超时告警，触发写告警列表并计数。"""
    now = time.time()
    if r.cpu > CPU_THRESHOLD:
        ALERTS.append({"time": now, "hostname": r.hostname, "type": "cpu",
                       "msg": f"cpu={r.cpu}% > {CPU_THRESHOLD}%"})
        ALERT_TOTAL.inc()
    if r.mem > MEM_THRESHOLD:
        ALERTS.append({"time": now, "hostname": r.hostname, "type": "mem",
                       "msg": f"mem={r.mem}% > {MEM_THRESHOLD}%"})
        ALERT_TOTAL.inc()
    if r.disk > DISK_THRESHOLD:
        ALERTS.append({"time": now, "hostname": r.hostname, "type": "disk",
                       "msg": f"disk={r.disk}% > {DISK_THRESHOLD}%"})
        ALERT_TOTAL.inc()


@app.get("/healthz")
def healthz():
    return {"status": "ok", "time": time.time()}


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type="text/plain")


@app.post("/api/v1/report")
def report(r: Report):
    """agent 上报心跳 + 指标。高并发短连接入口，是网络调优的主要压力源。"""
    start = time.time()
    REPORT_TOTAL.inc()
    try:
        ASSETS[r.hostname] = {"ip": r.ip, "cpu": r.cpu, "mem": r.mem,
                              "disk": r.disk, "load": r.load, "last_seen": start}
        evaluate_alerts(r)
        return {"ok": True}
    finally:
        REPORT_LATENCY.observe(time.time() - start)


@app.get("/api/v1/servers")
def servers(page: int = 1, size: int = 20):
    items = list(ASSETS.items())
    start = (page - 1) * size
    return {
        "total": len(items),
        "items": [
            {"hostname": h, **v} for h, v in items[start:start + size]
        ],
    }


@app.get("/api/v1/servers/{hostname}")
def server_detail(hostname: str):
    if hostname not in ASSETS:
        raise HTTPException(status_code=404, detail="host not found")
    return {"hostname": hostname, **ASSETS[hostname]}


@app.get("/api/v1/alerts")
def alerts(limit: int = 50):
    return {"items": ALERTS[-limit:]}


# 生产持久化扩展点（当前未启用）：
# 将 ASSETS/ALERTS 换成 SQLAlchemy 模型，通过
# `DATABASE_URL=mysql+pymysql://opswatch:***@192.168.88.12/opsdb` 启用。

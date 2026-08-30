#!/usr/bin/env python3
"""
OpsWatch 被管端 agent

用途：采集本机 CPU/内存/磁盘/负载，定时上报到平台。
- 心跳 15s / 指标 60s（简化：统一 15s 上报一次，字段齐全）
- 短连接 HTTP POST，天然产生 TIME_WAIT 压力，是网络调优对象

用法：
  python3 app/agent/agent.py --server http://127.0.0.1/api/v1/report
"""

import argparse
import socket
import time

import psutil
import requests


def collect() -> dict:
    return {
        "hostname": socket.gethostname(),
        "ip": _local_ip(),
        "cpu": psutil.cpu_percent(interval=None),
        "mem": psutil.virtual_memory().percent,
        "disk": psutil.disk_usage("/").percent,
        "load": psutil.getloadavg()[0],
    }


def _local_ip() -> str:
    # 优先取 HostOnly 网段（192.168.88.x），否则回退第一个非回环 IPv4
    for name, addrs in psutil.net_if_addrs().items():
        for a in addrs:
            if a.family == socket.AF_INET and a.address.startswith("192.168.88."):
                return a.address
    for name, addrs in psutil.net_if_addrs().items():
        for a in addrs:
            if a.family == socket.AF_INET and not a.address.startswith("127."):
                return a.address
    return "127.0.0.1"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--server", default="http://127.0.0.1/api/v1/report")
    ap.add_argument("--interval", type=int, default=15, help="上报间隔（秒）")
    args = ap.parse_args()

    print(f"[agent] 上报目标: {args.server}, 间隔: {args.interval}s")
    while True:
        payload = collect()
        try:
            # timeout 短，避免 DNS/网络异常导致上报线程卡死
            r = requests.post(args.server, json=payload, timeout=5)
            if r.status_code != 200:
                print(f"[agent] 上报异常 HTTP {r.status_code}")
        except requests.RequestException as e:
            print(f"[agent] 上报失败: {e}")
        time.sleep(args.interval)


if __name__ == "__main__":
    main()

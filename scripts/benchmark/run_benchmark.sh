#!/usr/bin/env bash
# OpsWatch 压测脚本
# 用途：对上报接口与查询接口做基准测试，为调优提供前后对比数据
# 依赖：wrk（dnf install -y wrk）或 vegeta
# 用法：bash scripts/benchmark/run_benchmark.sh [写链路|读链路]

set -uo pipefail
TARGET="${1:-write}"
BASE_URL="http://127.0.0.1"
THREADS=4
CONN=200
DURATION=30s

REPORT_BODY='{"hostname":"bench01","ip":"192.168.88.99","cpu":12.5,"mem":43.2,"disk":61.0,"load":0.8}'

if ! command -v wrk >/dev/null 2>&1; then
  echo "缺少 wrk，请先安装：sudo dnf install -y wrk" >&2
  exit 1
fi

case "$TARGET" in
  write)
    echo "==> 压测写链路 POST /api/v1/report（${THREADS} 线程 ${CONN} 并发 ${DURATION}）"
    wrk -t"$THREADS" -c"$CONN" -d"$DURATION" \
      -s <(cat <<'EOF'
wrk.method = "POST"
wrk.headers["Content-Type"] = "application/json"
wrk.body = '{"hostname":"bench01","ip":"192.168.88.99","cpu":12.5,"mem":43.2,"disk":61.0,"load":0.8}'
EOF
      ) "$BASE_URL/api/v1/report"
    ;;
  read)
    echo "==> 压测读链路 GET /api/v1/servers（${THREADS} 线程 ${CONN} 并发 ${DURATION}）"
    wrk -t"$THREADS" -c"$CONN" -d"$DURATION" "$BASE_URL/api/v1/servers"
    ;;
  *)
    echo "用法: $0 [write|read]" >&2
    exit 1
    ;;
esac

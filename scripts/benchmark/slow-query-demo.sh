#!/usr/bin/env bash
# INC-009 慢查询演示：缺索引全表扫描 vs 加索引
set -e

echo '=== 缺索引：EXPLAIN（关注 type 和 rows）==='
mysql opsdb -e "EXPLAIN SELECT * FROM metrics_history WHERE host_id=1 AND metric='cpu.usage5' LIMIT 10"

echo ''
echo '=== 缺索引：查询耗时（全表扫描）==='
time mysql opsdb -e "SELECT COUNT(*) FROM metrics_history WHERE host_id=1 AND metric='cpu.usage5'" > /dev/null

echo ''
echo '=== 加组合索引 (host_id, metric) ==='
mysql opsdb -e "CREATE INDEX idx_host_metric ON metrics_history(host_id, metric)"

echo ''
echo '=== 加索引后：EXPLAIN（关注 type 和 rows 变化）==='
mysql opsdb -e "EXPLAIN SELECT * FROM metrics_history WHERE host_id=1 AND metric='cpu.usage5' LIMIT 10"

echo ''
echo '=== 加索引后：查询耗时 ==='
time mysql opsdb -e "SELECT COUNT(*) FROM metrics_history WHERE host_id=1 AND metric='cpu.usage5'" > /dev/null

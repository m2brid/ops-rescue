# Runbook 01 · 服务不可达排查

> 适用：业务页面/接口访问失败、curl 超时、连接被拒。目标：5 分钟内定位到层。

## 排查顺序（务必按序，先排除最快能确认的层）

### 第 1 步：确认故障范围

```bash
# 从业务侧（或宿主机）确认是否可达
curl -v --max-time 5 http://<host>/
telnet <host> <port>
ping -c 3 <host>
```

- ping 通、telnet 不通 → 端口层问题，跳到第 2 步
- ping 都不通 → 主机 / 网络层问题，跳到第 4 步

### 第 2 步：防火墙（头号嫌疑）

```bash
sudo firewall-cmd --list-all          # 看放行端口与规则顺序
sudo iptables -L -n --line-numbers    # 直接看内核规则
```

- 重点检查规则**顺序**：放行规则必须在 reject/drop 之前
- 临时验证：`sudo firewall-cmd --add-port=<port>/tcp` 后重试 curl

### 第 3 步：进程与监听

```bash
ss -lntp | grep <port>               # 是否在监听、监听哪个地址
systemctl status <service>            # 服务是否 running
```

- 监听 `127.0.0.1` 而非 `0.0.0.0` 或业务 IP → 修改 bind 地址（INC 场景）

### 第 4 步：主机与资源

```bash
uptime                               # 负载
free -h                              # 内存
df -h; df -i                         # 磁盘空间与 inode
ss -s                                # 连接统计（看 TIME_WAIT 是否堆积）
```

- 磁盘满 / inode 满 → 清日志（见 INC-005/006）
- TIME_WAIT 大量堆积 → 网络参数调优（见 INC-002）

### 第 5 步：应用层

```bash
tail -n 200 /var/log/nginx/error.log
journalctl -u <app> -n 100 --no-pager
curl -s http://127.0.0.1:8000/healthz   # 绕过 Nginx 直连后端
```

## 快速恢复

命中根因后，优先执行对应的一键恢复脚本：

```bash
bash scripts/recover/quick-recover.sh <场景>
```

## 恢复后必做

1. 记录时间线（精确到分钟），更新对应 INC 复盘报告
2. 判断是否需转成永久修复（配置/索引/参数），而非临时止血
3. 补一条监控告警规则，确保下次"先于用户发现"

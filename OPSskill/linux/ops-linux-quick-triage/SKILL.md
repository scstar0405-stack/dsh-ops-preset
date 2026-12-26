---
name: ops-linux-quick-triage
description: Linux 5-组 L0 快速巡检（按需加载）：仅在用户显式点名「Linux 快速巡检 / Linux快检 / linux quick triage」时加载正文，常规对话不主动读取。加载即视为 L0 授权，只读、免确认，跑完落盘 host_info-LINUX-QUICK-<YYYY-MM-DD>.md。Use only when the user explicitly asks for a quick Linux triage.
---

# Linux 精简快速巡检（ops-linux-quick-triage）

## 这是什么

五分钟内回答「这台 Linux 现在有没有硬伤」。5 组探针，全部只读、全部带 `--since` / `-n` / 限深上限。它**不替代** `ops-linux-host-triage` 的 14 维全量取证：发现疑点就转过去补证据。

## 加载与执行约定

- **只在用户显式点名时加载**：中文 `Linux快速巡检` / `Linux快检` / `linux 快速巡检`；英文 `linux quick triage` / `LinuxQuickTriage.skill` / "give me a quick linux look"。泛泛的「看看这台机器」不加载本技能，走 14 维。
- 加载即 **L0 授权**：只读、免确认、跑完直接落盘。
- **禁止伪只读**：`find /`、`grep -rn /`、无 `-n`/`--since` 的 `journalctl`、`dmesg -w`、`tail -f`、`du` 全盘无 `-d`、`cat /etc/shadow` 或任何私钥、`tcpdump` 无 `-c`、网段扫描——一律不许。
- 每条命令装 `timeout 30`（或 60）兜底；整轮超 10 分钟按「跑偏」中止，剩下的组记为未跑（进盲区，不猜结论）。
- 非 root 可跑，但 D4 的进程名、D5 的日志会缺——缺的部分写盲区。

## 5 组探针（按顺序，bash）

### 探针 1：系统基线与磁盘余量

```bash
timeout 30 bash -c '
id; uname -sr; . /etc/os-release 2>/dev/null && echo "$PRETTY_NAME"
uptime; date; timedatectl 2>/dev/null | head -4
free -m
df -hT -x tmpfs -x devtmpfs; df -i -x tmpfs -x devtmpfs
cat /proc/loadavg; nproc
systemd-detect-virt 2>/dev/null
'
```

判读：`rootfs/var` 余量 <5% 或 inode 100% 属阻断候选；`MemAvailable` <10% 属高；负载/核数 >2 属高（先看是否短时尖峰，D3 再拉进程）。

### 探针 2：`dmesg` / OOM / Panic 与 `/var/crash`

```bash
timeout 40 bash -c '
dmesg -T 2>/dev/null | grep -iE "out of memory|oom-kill|killed process" | tail -10
dmesg -T 2>/dev/null | grep -iE "panic|BUG:|Oops|call trace|hung task|soft lockup|hard lockup" | tail -15
journalctl --list-boots --no-pager 2>/dev/null | tail -5
ls -l /var/crash /var/spool/abrt 2>/dev/null | head -10
cat /proc/sys/kernel/panic 2>/dev/null
'
```

判读：有 `oom-kill` 就按「谁被杀、为什么」追到 D3；`boot` 列表不连续（boot id 跳跃）= 非正常重启；`/var/crash` 有 vmcore 说明崩溃被捕获（解析属 L1）；`dmesg` 读不到是 `kernel.dmesg_restrict=1`，写盲区。

### 探针 3：24h 高频 `journalctl` 错误

```bash
timeout 60 bash -c '
journalctl -p err -S "-24h" --no-pager 2>/dev/null | tail -120
echo "--- 聚合 ---"
journalctl -p err -S "-24h" --no-pager 2>/dev/null | awk -F" " "{tag=\$5; sub(/\[[0-9]+\]/, \"\", tag); print tag\" \"\$6}" | sort | uniq -c | awk "\$1 >= 3" | sort -rn | head -10
journalctl --disk-usage 2>/dev/null
'
```

只报 ≥3 次的重复项（聚合键剔除 `[pid]` 等进程实例号）；`--since "-24h"` 与 `tail` 必须同时在，否则就是扫全量 journal。

### 探针 4：failed 单元与 `ss -tulnp` 暴露面

```bash
timeout 40 bash -c '
systemctl --failed --no-pager 2>/dev/null
systemctl list-units --type=service --state=running --no-legend --no-pager 2>/dev/null | awk "NF" | wc -l
ss -tulnp 2>/dev/null | awk "NR==1 || \$5 ~ /^(0\.0\.0\.0|\*|\[::\]):/"
ss -tnH state established 2>/dev/null | wc -l
'
```

判读：`failed` 单元 = 明确发现（看影响面定级）；`0.0.0.0:22/3306/6379/9200` 等无来源限制 = 高（配合探针 5 的防火墙结论）。

### 探针 5：权限盲区与防火墙概况

```bash
timeout 40 bash -c '
whoami; sudo -n true 2>/dev/null && echo "sudo=可用" || echo "sudo=不可用"
nft list ruleset 2>/dev/null | head -20
iptables -S 2>/dev/null | head -15; ufw status 2>/dev/null; firewall-cmd --state 2>/dev/null
systemctl is-enabled firewalld ufw nftables 2>/dev/null
getenforce 2>/dev/null; aa-status 2>/dev/null | head -3
'
```

没有 `DROP`/`REJECT` 且 policy `ACCEPT` = 主机层无收敛（观察/高，取决于 D4 暴露面）；`nft`/`iptables` 都读不到 = 权限盲区，不是「没防火墙」。`getenforce` 空、`aa-status` 无输出 = 未安装/未启用，记观察。

## P1 深挖交接（不新增探针）

- 性能、load、内存/swap、I/O wait、PSI、OOM、cgroup 资源限额疑点 → `ops-linux-perf-triage`
- 包状态、仓库/锁、依赖、更新与补丁明细（含 DNF/RPM、ZYPP/RPM）→ `ops-linux-package-manager`
- 进程身份/父子链、线程、cgroup→systemd unit 映射、信号控制风险 → `ops-linux-process-manager`
- 账户/sudoers、SSH、登录记录、防火墙策略、SELinux/AppArmor、补丁基线 → `ops-linux-security-audit`

本技能仍只提供 5 组快检，不替代 `ops-linux-host-triage` 的 14 维取证，也不复制上述 P1/P2 主责技能的深挖能力。

## P2 专项深挖交接（不新增探针）

- 容器运行时、容器状态/健康/卷/网络、cgroup/OOM、镜像占用疑点 → `ops-linux-container-triage`
- 块设备、LVM/mdraid、文件系统与挂载、fstab、SMART/NVMe、ZFS/zpool 只读健康疑点 → `ops-linux-storage-manager`
- cron/anacron/at/systemd timer 不触发、重复、漏跑、身份/环境/日志疑点 → `ops-linux-scheduler`
- 备份任务、快照/备份产物、目标容量/保留、恢复就绪性与失败事件 → `ops-linux-backup-recovery`

## 写盘格式（唯一交付物）

`host_info-LINUX-QUICK-<YYYY-MM-DD>.md`

```markdown
# 快速巡检 host_info-LINUX-QUICK-<YYYY-MM-DD>

## 1. 一句话结论
<阻断/高/中/低/观察>：<主因一句话>（证据见第 N 节）

## 2. 探针 1：系统基线与磁盘余量
### 命令
### 原始输出
### 判读（命中阈值表哪一行，数字是多少）

## 3–6. 探针 2–5（同结构）

## 7. 分级汇总
| 级别 | 项 | 证据位置 |

## 8. 盲区（未验证项）
- 未查 / 为什么没查（权限、容器、耗时）/ 补查的最小命令

## 9. 下一步
- 需要 14 维补证据的维度：D?

---
分级口径沿用 ops-linux-host-triage「判定阈值与分级」；本报告只据实描述，不推断未取证的事实。
```

## Linux 侧常见误判（先排除再定级）

- `dmesg` 里的 `Call Trace` / `Oops` 不等于崩溃：系统没重启就按「中」记账，看是否反复；只有 `Kernel panic` 才是致命。
- `oom-kill` 日志里的 victim 是「被杀的那个」，不是「凶手」；要看 RSS 排名，容器内 OOM 记在 cgroup 而不是 dmesg。
- `journalctl -p err` 里 `Failed to start` 后紧跟 `Succeeded` 多半是 systemd 重试，按最终状态定级，别按首条报错定级。
- `ss -tulnp` 的 `0.0.0.0` / `::` 是监听面，不是暴露面；暴露面要叠加 nft/firewalld 规则，云主机还要加安全组（本机看不到，写进盲区）。
- `df` 有余量但 `df -i` inode 耗尽，照样会出现「磁盘满」类故障，两组都要看。
- `/var/log` 被 logrotate 切走后，`journalctl --since` 还能读，`/var/log/messages` 只剩最近窗口；缺的部分写进盲区，不要用「没有记录」当「没有发生」。
## 收尾

- 有阻断/高项，第一行结论就写，别埋在表里。
- 交付物是 md 本身；如需 PDF，先确认 `pandoc`/`wkhtmltopdf` 是否安装，未装就照实写「无 PDF」，不许写跑不通的命令。
- 结束用一行回：`分级 + 文件路径 + 建议是否转 14 维`。

---
name: ops-linux-perf-triage
description: "Linux 性能揪凶（Ubuntu 24.04.3 Server 基线）：按 G0–G8 对 Linux 主机 CPU、内存/swap、I/O、负载与进程卡顿做 L0 只读取证和性能分级；总预算 90 秒、顶层探针 ≤60、有界采样与输出截断、8 个统一状态。先只读后分级，任何进程/服务/内核参数/限额/负载注入变更都过三道闸门，固定带外控制台、快照与延时回滚。仅在用户点名 Linux性能揪凶.skill / LinuxPerfTriage.skill / ops-linux-perf-triage，或明确遇到 CPU 高、内存/swap 压力、I/O 卡顿、load 高、进程卡死问题时加载正文。"
---

# Linux 性能揪凶（ops-linux-perf-triage）

## 这是什么

这是一份 **Linux 主机 CPU、内存/swap、I/O、负载与进程卡顿的 L0 只读取证与性能分级技能**，首批基线为 Ubuntu 24.04.3 Server 虚拟机。它回答「慢在哪一层、是算力、内存压力、I/O 等待、配额、内核还是虚拟化，哪一组证据互相矛盾，下一步补什么证据」，再决定是否进入受授权的变更。它不替代 `ops-linux-host-triage` 的全机排障，不替代 `ops-linux-quick-triage` 的快速巡检，也不替代 `ops-linux-service-manager` 的服务级诊断；本技能专注性能瓶颈的短时、有界、可复核取证。

- **加载即 L0**：只读、带超时和采样上限，不需要先问「可以开始吗」。
- **结论先行**：第一段给方向、已验证证据与未验证项；命令和原文放后面。
- **性能要看持续与分布**：单次 `top`、单次 `free`、一次 `%CPU` 快照都不足以定因；默认 3 个样本，最多 5 个样本或 5 秒，明确采样窗口。
- **不把「没有样本」写成「正常」**：权限不足、工具缺失、特性不存在、输出截断、超时都单独标记。
- **只有 >L0 的动作才进入闸门**：结束进程、renice/ionice/affinity、服务重启、cgroup/unit 限额、sysctl、perf/eBPF、压测或负载注入都必须过 `ops-change-safety` 三道闸门；本技能不自动执行这些动作。
- **先证据后归属**：OOM victim 不等于凶手，高 load 不等于 CPU 忙，D 状态不等于本地磁盘坏，容器内视图不等于宿主视图。

交付物：`perf_triage-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 用 `LINUX` 或主机标签）。报告格式见第 8 节。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–H>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. CPU 持续饱和** | CPU 一直在忙，任务排队 | G1 load/runqueue、`vmstat` 的 `r`/`us`/`sy`、`mpstat` 的单核分布、PSI CPU、G3 TopN | 定位 TopN 进程、线程与 cgroup；不要只看整机平均 CPU |
| **B. 内存/swap 压力或 OOM** | 内存不够迫使换页、回收或杀进程 | G2 MemAvailable、swap in/out、PSI memory、OOM 记录、G6 cgroup 限额 | 区分匿名页、page cache、swap、cgroup limit；OOM victim 只作证据 |
| **C. I/O 延迟与 D 状态阻塞** | 任务卡在等待磁盘或远端文件系统 | G4 `vmstat` 的 `wa`/`b`、`iostat` 的 await/util、PSI io、D 状态任务、G5 内核 I/O 错误 | 先区分本地盘、dm/RAID、NFS/CIFS 与虚拟化；不要用 `wa` 单独定因 |
| **D. load 高但 CPU 不忙** | 运行队列或不可中断任务多，CPU 实际空闲 | G1 load/nproc 与 `r`、G4 D 状态、G5 内核锁/驱动、`steal` | 查 D 状态、锁、内核、存储；不要直接怪应用 |
| **E. 单进程/线程热点或失控** | 一两个进程/线程吃满资源 | G3 TopN、线程视图、`pidstat`、G1/G2 的整机对照 | 核对 PID/starttime/PID 复用、父子关系与 cgroup；结束前走门禁 |
| **F. cgroup/容器限额** | 宿主空闲，但容器或 cgroup 被限额、节流 | G6 `cpu.max`、`cpu.stat`、`memory.max/current/events`、`pids`、容器命名空间、G2/G4 | 同时看宿主与 cgroup 视图；不要把宿主 `free` 当作容器可用内存 |
| **G. 内核/硬件/虚拟化异常** | 锁死、降频、热、MCE、steal 或内核日志异常 | G5 内核日志、`lscpu`、热区温度、`systemd-detect-virt`、steal 计数 | 先保留现场和日志；驱动/固件/内核参数属于 >L0 |
| **H. 证据不足/未定因** | 关键组无权限、工具缺失、超时或结果冲突 | 状态表含未检查/无权限/工具缺失/超时或部分完成/不确定 | 写清盲区与补证路径；不要把单次高点当根因 |

**判定顺序**：先 G0（能不能查、覆盖范围），再 G1（CPU 与负载）与 G2（内存/PSI/OOM），G3 找 TopN 对象，G4 看 I/O 与 D 状态，G5 看内核/硬件/虚拟化，G6 看 cgroup/容器限额，G7 做时间窗与交叉验证，G8 汇总。**单个组不足以给根因**；关键组缺失或只完成部分时写「不确定」或「未完全验证」。

**「没有发现性能瓶颈」的成立条件**：G0 工具与权限足够；G1/G2/G4 至少各有 3 个样本且未触发阈值；G3 TopN 与 G6 限额无异常；G5 无相关内核日志；G7 复核一致。任何「不适用」都要附带对象确实不存在的理由；少一项只能写「未发现异常线索」，不能写成「系统没有问题」。

---

## 2. L0 纪律、8 个状态、预算与截断

### 2.1 统一状态（每个子项与每组都要标）

| 状态 | 什么时候写 | 触发示例（Ubuntu 24.04.3 Server） | 报告处理 |
|---|---|---|---|
| **正常** | 命令真实执行、退出码符合预期、样本完整，且在该组的覆盖范围内未发现异常 | G1 三样本 load/nproc 与 PSI 正常；G2 MemAvailable 充足；G3 无异常 TopN；G4 无持续 D 状态 | 附样本数、采样窗口与覆盖范围；阴性结论必须说明「完整执行」 |
| **异常** | 命令真实执行并证明风险：持续高 load/CPU、PSI 持续高、OOM、持续 D 状态、明显 I/O 延迟、cgroup 限额或内核错误 | G1 PSI CPU `some avg60 > 50`；G2 `oom_kill` 增长且 MemAvailable 低；G4 持续 D 状态；G6 `memory.events` 的 high/max 增长 | 写证据、影响面、方向与分级建议；不自动结束进程或改限额 |
| **不确定** | 命令执行了，但证据矛盾、对象身份/范围不清，或只能证明「部分样本」 | 单次 `wa` 高但 PSI/await 无对应；PID 复用；容器与宿主视图冲突；只有 G3 无 G1/G2 | 写「补证什么」；不要把不确定写成正常或异常 |
| **未检查** | 因预算不足、剩余时间少于 8 秒、目标未提供、前置组中止，或组尚未启动而跳过 | 90 秒用完未跑 G7/G8；未给出 `TARGET_ROOT` 时跳过定向日志；预算模拟下 G6 未运行 | 写「未检查 + reason」；保留占位，不留空白 |
| **无权限** | 命令因 `Permission denied`、`Operation not permitted`、需要 root 或访问被 ACL/沙箱拒绝而失败 | 非 root 读取其他用户进程、`/var/log` 受限、`/proc/<pid>/environ` 受限（本技能本就不读）、cgroup 受限 | 记录缺的权限与影响字段；不自动 `sudo` 提权 |
| **不适用** | 对象/特性在该主机本来不存在、未启用或未被使用 | 无 PSI 文件（旧内核或未启用）；无 swap；无 cgroup v2；无容器运行时；无 NFS/CIFS 挂载 | 写「不适用 + 原因」；不能借此掩盖工具缺失 |
| **工具缺失** | 对象存在，但所需工具不在 PATH、被沙箱限制或运行时 CLI 不存在 | 有 PSI 但 `awk` 缺失导致无法解析；`mpstat`/`iostat`/`pidstat` 未安装；`journalctl` 缺失但日志对象存在 | 写缺的工具与受影响字段；不编造数据、不安装工具 |
| **超时或部分完成** | 任何命令超时、组超时、输出/候选被截断，或只完成了部分子命令/对象 | `vmstat`/`pidstat` 被杀；命中 120 行/64 KiB 上限；只取到部分 cgroup 路径 | 写明截断点、已覆盖窗口与未覆盖项；不能宣布「没有其它异常」 |

判定规则：

- **先判对象是否存在，再判工具与结果**：对象不存在记「不适用」；对象存在但工具缺失记「工具缺失」；工具存在且命令真实失败才记「异常」或「不确定」。
- **组状态只由子项状态按规则汇总，组级退出码（RC）不得单独成为结论**：一个组内出现多种状态时，按 `异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常` 取主状态，并在明细里保留全部子项状态与原因；只有全部必需子项真实执行、样本完整且结论一致，组才可写「正常」。
- **管道不传递真实 RC**：`cmd | head` 的退出码通常只反映 `head`；runner 对每条子命令分别记录 `rc`、stdout/stderr 是否截断、是否超时、耗时与样本数；必要时使用 `set -o pipefail` 或 `PIPESTATUS`。`rc=0` 且空输出/截断/权限错误，不可写「正常」。
- **退出码分类**：`timeout` 的 124/137 归「超时或部分完成」；命令缺失 127 归「工具缺失」；126/权限拒绝归「无权限」；其他非零先看 stderr、路径是否存在和运行身份，再归「异常」或「不确定」。
- **未检查/不适用必须有可见占位**：每个未运行组或子项都要写 `未检查(reason=budget<8s>)`、`不适用(reason=no_psi)`、`不适用(reason=no_swap)`、`工具缺失(missing=mpstat)` 等；不得留空白，也不得用「未见异常」代替未知。
- **只读边界**：本技能在 L0 只运行查询、读取、统计与有界解析；不执行 `renice`、`ionice`、`taskset`、`kill`、`pkill`、`systemctl restart/stop/reload`、`sysctl -w`、写 cgroup、`perf record`、eBPF、压测、负载注入、`swapoff`、`drop_caches` 或挂载/文件系统操作。报告是唯一落盘产物（以及报告附带的本地证据归档）。

### 2.2 预算与采样上限

| 范围 | 上限 | 到达上限时 |
|---|---|---|
| 整轮 L0 | **总预算 90 秒**；顶层探针 **≤60 条** | 剩余时间不足 8 秒时不再启动新组；未跑组/子项记「未检查」 |
| G0 环境、权限与范围 | **5 秒 / 4 探针** | 记超时或部分完成；核心组只跑最小命令 |
| G1 负载与 CPU | **12 秒 / 9 探针** | 保留已有样本；不足 3 样本时下调结论 |
| G2 内存、swap、PSI 与 OOM | **12 秒 / 9 探针** | 保留 Meminfo/PSI 已有输出，截断处标「部分完成」 |
| G3 进程/线程 TopN | **12 秒 / 9 探针** | TopN 各 20 行；不做全进程长时采样 |
| G4 块 I/O、延迟与 D 状态 | **12 秒 / 8 探针** | `iostat` 最多 1 秒间隔 3 样本；只保留关键行 |
| G5 内核、锁、降频与虚拟化 | **10 秒 / 7 探针** | 日志最多 100 行；不追加新的全局枚举 |
| G6 cgroup/容器与限额 | **10 秒 / 6 探针** | 最多 20 个 cgroup 路径；不进入容器内部全量遍历 |
| G7 交叉验证与时间线 | **10 秒 / 5 探针** | 只对已选候选做短重采样，不追加全量探测 |
| G8 汇总、停止与报告 | **7 秒 / 3 探针** | 只记录时间、状态与结论；未完成项写明 |
| 单条命令 stdout | **64 KiB 或 120 行**，任一先到即截断 | 标截断；保留错误摘要与关键行 |
| 单条命令 stderr | **16 KiB 或 40 行** | 标截断 |
| 单组输出（原样证据） | **256 KiB** | 超限即截断，只保留头尾与关键行索引 |
| 原始证据总量 | **1 MiB** | 超限时保留每组摘要与关键行，原文移入本地归档 |
| 最终报告 | **32 KiB 或 300 行**以内 | 超限用表格汇总；命令原文放附录或本地证据文件 |
| 采样 | 默认 3 个样本；单命令最多 5 个样本或 5 秒 | 写明采样窗口；不把瞬时峰值当持续状态 |

**顶层探针定义**：一次独立的只读命令或一个独立采集块为一条顶层层探针；同一组内共享脚本中的只读子命令不重复计为外层探针，但每个组仍受组预算与 TopN 上限约束。探针数由 runner 记录，超过 60 条的部分记「未检查(reason=probe_budget)」。

执行纪律：

- **统一 runner**：每条命令的真实调用为 `timeout <秒>s bash -c '<命令>'`（或等价进程级超时）；runner 记录退出码、墙钟耗时、stdout/stderr 是否截断、是否超时、覆盖窗口与样本数。命令中的 `timeout` 是上限；管道里的 `head` 只是辅助上限，不替代状态记录。
- **采样窗口固定**：默认使用 3 个样本；`vmstat`/`iostat`/`pidstat` 等使用 1 秒间隔 3 样本（最多 5 秒），总耗时受组预算约束。不得使用交互式 `top`、`watch`、`tail -f`、`journalctl -f` 或无超时的 `perf top`。
- **日志默认窗口**：默认最近 24 小时；只有在问题时间已知且明确写出窗口时可扩到最多 7 天，事件/日志取最近 100 行。禁止无过滤 `dmesg`、`journalctl` 全量导出和无界 `/var/log` 递归。
- **明确作用域**：`TARGET_PID`、`TARGET_UNIT`/`TARGET_CGROUP`、`TARGET_MOUNT` 仅由用户问题或证据链给出；没有目标时只做整机初筛，并说明「未指定对象」。不得对 `/proc` 做无界全遍历，不得递归 `/` 找进程/文件。
- **不用 `sudo` 代替权限判断**：当前用户无权限时记「无权限」；需要 root 才能看到的 `/proc/<pid>/environ`、内核计数或日志字段写入盲区并给出补证路径；本技能在 L0 不自动提权。
- **不把写盘当 L0**：报告与本地证据归档是唯一允许的落盘产物；任何进程、服务、sysctl、cgroup、unit 或压测变更都属于 >L0，必须在第 5–7 节的三道闸门后由变更流程执行。

---

## 3. G0–G8 只读取证组

> 以下是我们自己在 Ubuntu 24.04.3 Server 上做的内部审计步骤。命令是**命令行草稿与代码片段**，不是面向终端用户的完整「复制即跑」脚本。`TARGET_PID`、`TARGET_UNIT`、`TARGET_CGROUP`、`TARGET_MOUNT` 不是必须参数；没有环境或预算/权限条件中的白名单限制时，不执行可选命令。所有命令都必须套上第 2.2 节的统一 runner：`timeout <秒>s bash -c '<cmd>'` 并记录 `rc`、截断、超时与样本数。

**空列表不是正常**。下表「正常/异常门」只是辅助判断；实际状态按第 2.1 节的 8 状态表与证据记录。没有权限、没有 PSI、工具缺失、被截断或只跑了一半，都不能计作「正常」。默认采样窗口为 3 个 1 秒样本；不跑交互式监控。

### G0 环境、权限、工具与范围（5 秒 / 4 探针）

| 目的 | 命令草稿 | 判定/注意 |
|---|---|---|
| 身份、时间与基线 | `timeout 2s bash -c 'date -Ins; id; uname -sr; cat /proc/loadavg'`；`timeout 2s bash -c 'cat /etc/os-release'` | 记录真实用户（非 root 标注「无权限风险」）、内核、uptime；时间用于关联日志 |
| CPU 数与虚拟化 | `timeout 2s bash -c 'nproc --all; systemd-detect-virt 2>/dev/null || true'` | 无 systemd 时记工具缺失或后续 Linux 发行版待验证，不把它当作异常 |
| 工具与特性资产 | `timeout 2s bash -c 'for t in free vmstat pidstat mpstat iostat sar ps journalctl dmesg timeout awk stat; do command -v "$t" >/dev/null 2>&1 && printf "%s=yes\n" "$t" || printf "%s=no\n" "$t"; done'`；`timeout 1s bash -c 'test -r /proc/pressure/cpu && echo psi=yes || echo psi=no; stat -fc %T /sys/fs/cgroup 2>/dev/null || true'` | 工具缺失与 PSI/ cgroup 不支持要分开记录；`command -v` 只证明命令存在，不证明权限足够 |

G0 也要确认时区、`/proc` 可读性和当前 cgroup 路径的基础读取权限。若 `/proc/pressure/*` 不存在，G1/G2/G4 中相关子项记 **不适用(reason=no_psi)**，不能写「正常」；若 `mpstat`/`iostat` 缺失，只能记 **工具缺失** 并使用 `/proc` 兜底或未检查。

### G1 负载、CPU 饱和与调度（12 秒 / 9 探针）

| 目的 | 命令草稿 | 判定/注意 |
|---|---|---|
| load 与运行队列 | `timeout 6s bash -c 'cat /proc/loadavg; printf "nproc="; nproc --all'`；`timeout 7s bash -c 'vmstat 1 3'` | 看 `r`/`b`、`us`/`sy`/`id`/`wa`/`st` 与 load/nproc，不以单次 load 定性 |
| 每秒 CPU 视图 | `timeout 8s bash -c 'command -v mpstat >/dev/null && mpstat -P ALL 1 3 || echo "tool-missing:mpstat"'` | 缺 `mpstat` 记工具缺失；`%iowait`/`%steal` 只作线索，不能单独定因 |
| PSI CPU 与单核饱和度 | `timeout 3s bash -c 'test -r /proc/pressure/cpu && cat /proc/pressure/cpu || echo "not-applicable:no_psi"'`；`timeout 3s bash -c 'awk "{print \$1}" /proc/loadavg'` | PSI 可用时看 `some`/`full` 的 10/60/300 秒趋势；只看一次 `some` 不作最终结论 |

**异常门（下的是判词，不是自动裁决）**：连续三样本 `r` 明显大于 vCPU；`us+sy` 持续高且 `id` 低；PSI CPU `some avg60` 持续偏高；或单核负载高导致排队而其他核空闲。负载高于核数但 CPU 空闲、`wa` 高、`st` 高时转向 D、I/O、虚拟化或内核，不得写成「CPU 忙」。样本不足三份时把结论改为「不确定」或「未完全验证」。

### G2 内存、swap、PSI 与 OOM（12 秒 / 9 探针）

| 目的 | 命令草稿 | 判定/注意 |
|---|---|---|
| 内存快照 | `timeout 5s bash -c 'free -b; awk "/^(MemTotal|MemFree|MemAvailable|Buffers|Cached|SReclaimable|Dirty|Writeback|SwapTotal|SwapFree):/ {print}" /proc/meminfo'` | 用 `MemAvailable` 而非 `MemFree` 判断可用性；Cached 大不等于泄露 |
| swap 与压力 | `timeout 3s bash -c 'swapon --show 2>/dev/null || true; test -r /proc/pressure/memory && cat /proc/pressure/memory || echo "not-applicable:no_psi"'` | 只有 active swap-in/out 或 PSI 持续升高才叫 swap 压力；仅存在 swap 不是异常 |
| OOM 与回收 | `timeout 4s bash -c 'awk "/^(pswpin|pswpout|pgmajfault|oom_kill|compact_stall|compact_fail|allocstall)/ {print}" /proc/vmstat; journalctl -k --since "-24h" --no-pager 2>/dev/null | grep -Ei "out of memory|oom-kill|killed process|memory cgroup" | tail -n 100'` | OOM victim 只说明谁被杀，不说明谁导致；要查 G6 cgroup 限额和 G3 匿名页占用 |

记录 `MemAvailable`、swap in/out、`/proc/pressure/memory` 的 `some`/`full` 与 OOM 行的时间。内存充足但 `free` 的 `free` 很小、`Cached` 很大时，按 cache 解释；没有 3 份样本时不把一次内存高点写成 OOM 前兆。OOM 日志权限不足时写明 **无权限** 与未见范围。

### G3 进程/线程 TopN、PID 与状态（12 秒 / 9 探针）

| 目的 | 命令草稿 | 判定/注意 |
|---|---|---|
| CPU TopN | `timeout 5s bash -c 'ps -eo pid,ppid,user,stat,etimes,pcpu,pmem,rss,comm --sort=-pcpu | head -n 21'`；若 `pidstat` 存在：`timeout 8s bash -c 'pidstat -u 1 3 2>/dev/null | head -n 80'` | `ps` 的 `%CPU` 是生命周期口径，不能当瞬时占用；看 `etimes`/PID/名称并防 PID 复用 |
| RSS TopN 与 D/Z | `timeout 5s bash -c 'ps -eo pid,ppid,user,stat,etimes,pcpu,pmem,rss,comm --sort=-rss | head -n 21; ps -eo state,pid,ppid,comm | awk "\$1 ~ /^D/ || \$1 ~ /^Z/" | head -n 30'` | Z 状态是退出后残留，通常不等于占 CPU；D 状态任务是阻塞线索，需 G4/G5 交叉验证 |
| 指定目标（若有） | `test -n "${TARGET_PID:-}" && timeout 3s bash -c 'ps -o pid,ppid,user,stat,etimes,pcpu,pmem,rss,comm -p "$TARGET_PID"'` | 参数为空时不执行；缺失参数要写「未指定目标」而非异常 |

不读取 `/proc/<pid>/environ`、`cmdline` 中的敏感参数、进程内存内容或 `/proc/<pid>/mem`。进程名可能被截断（`comm` 15 字符限制），必要时在权限允许下看 `comm` 与 `ps` 的 user/pid 对照。热点进程或线程的归属用 G6 的 cgroup 路径和 G1/G2 的整机数据交叉；没有对应整机压力时，标记「单进程热点，整机影响未证实」。

### G4 块 I/O、延迟与 D 状态（12 秒 / 8 探针）

| 目的 | 命令草稿 | 判定/注意 |
|---|---|---|
| I/O 压力与等待 | `timeout 3s bash -c 'test -r /proc/pressure/io && cat /proc/pressure/io || echo "not-applicable:no_psi"'`；`timeout 6s bash -c 'vmstat 1 3'` | 用 `wa`/`b`、PSI io 与 G3 的 D 状态联合；`wa` 受多核与虚拟化口径影响 |
| 磁盘延迟/利用率 | `timeout 8s bash -c 'command -v iostat >/dev/null && iostat -xz 1 3 || echo "tool-missing:iostat"'` | `await`/`r_await`/`w_await`/util 要结合设备类型；工具缺失时退回 `/proc/diskstats` 模板 |
| 设备与磁盘计数 | `timeout 3s bash -c 'lsblk -dno NAME,TYPE,TRAN 2>/dev/null | head -n 20; awk "NR>3 {print}" /proc/diskstats | head -n 30'` | `/proc/diskstats` 字段是累计值；只作补充，不以没有名称映射的单行下诊断 |
| 目标挂载（若有） | `test -n "${TARGET_MOUNT:-}" && timeout 2s bash -c 'findmnt -no SOURCE,FSTYPE,OPTIONS "$TARGET_MOUNT" 2>/dev/null || true'` | 远端 NFS/CIFS 的 D 状态不指向当地盘；挂载信息权限不足记无权限 |

**不要**用 `iostat` 的 `%util` 对 SSD/NVMe 作绝对饱和判断，不要用 `wa` 单项宣布磁盘瓶颈；D 状态也可能来自 NFS、CIFS、dm/RAID、虚拟化或内核锁。若设备名与挂载来源无法对应，把结论降为「I/O 层可疑，未定位具体设备」。

### G5 内核、锁、降频、热与虚拟化（10 秒 / 7 探针）

| 目的 | 命令草稿 | 判定/注意 |
|---|---|---|
| 内核日志异常 | `timeout 6s bash -c 'journalctl -k --since "-24h" --no-pager -p warning 2>/dev/null | grep -Ei "soft lockup|hard lockup|hung task|blocked for more than|out of memory|oom-kill|I/O error|memory failure|mce|thermal|throttl|under-voltage|segfault" | tail -n 100'` | 无权限记无权限；不刷整份 `dmesg`；日志时间与 G1–G4 样本时间需对齐 |
| 锁、hung 与虚拟化 | `timeout 3s bash -c 'command -v systemd-detect-virt >/dev/null && systemd-detect-virt 2>/dev/null || true; test -r /proc/sys/kernel/hung_task_timeout_secs && cat /proc/sys/kernel/hung_task_timeout_secs || true; uname -sr'` | 容器内 `systemd-detect-virt -c` 要看是否容器；没有相关日志不等于排除锁问题 |
| CPU 拓扑/频率/热（若存在） | `timeout 3s bash -c 'lscpu | grep -Ei "Model name|CPU\\(s\\)|Thread|Core|Socket|Hypervisor|Virtualization|Steal|MHz" | head -n 20'`；`for z in /sys/class/thermal/thermal_zone*/temp; do test -r "$z" && printf "%s " "$z" && cat "$z"; done 2>/dev/null` | 无热传感器记不适用；虚拟化 steal 与宿主负载有关，不能当容器内应用根因 |

只检查 `perf` 是否存在及 `perf_event_paranoid` 等只读属性；**不在 L0 执行 `perf record`、`perf top` 或 eBPF**。如果相关内核日志缺失，写「日志对象存在但当前权限/窗口无结果」，不要推断为无锁/无硬件问题。

### G6 cgroup/容器与限额（10 秒 / 6 探针）

| 目的 | 命令草稿 | 判定/注意 |
|---|---|---|
| cgroup 版本与归属 | `timeout 3s bash -c 'stat -fc %T /sys/fs/cgroup 2>/dev/null; cat /proc/self/cgroup; cat /proc/1/cgroup 2>/dev/null; systemd-detect-virt -c 2>/dev/null || true'` | cgroup v2 统一层级 vs v1 混合；容器路径与 host pid1 路径要分开 |
| cgroup v2 限额/统计 | `timeout 5s bash -c 'for f in memory.current memory.max memory.events cpu.stat cpu.max io.stat pids.current pids.max; do test -r /sys/fs/cgroup/$f && printf "== %s\n" "$f" && head -n 20 /sys/fs/cgroup/$f; done'` | 这些是根/默认示例；实际作用域按所查 cgroup 的路径，不遍历容器根下所有叶子 |
| cgroup v1 兼容 | `timeout 2s bash -c 'for f in memory/memory.usage_in_bytes memory/memory.limit_in_bytes memory/memory.stat cpu/cpu.stat blkio/blkio.stat; do test -r /sys/fs/cgroup/$f && printf "== %s\n" "$f" && head -n 20 /sys/fs/cgroup/$f; done'` | 不存在记不适用；不要混用 v1/v2 的字段名 |

重点记 `memory.events` 的 `high`/`max`/`oom`/`oom_kill`、`cpu.stat` 的 `nr_throttled`/`throttled_usec`、`memory.max`/`memory.current`、CPU `max`。容器命名空间里看到的内存和宿主不是同一分母；宿主 MemAvailable 充足时，仍可能存在 cgroup OOM 或 CPU 限额节流。若没有容器运行时但存在 cgroup 限额，按 cgroup 证据记录，不把「无容器」写成「无 cgroup 问题」。

### G7 交叉验证与时间线（10 秒 / 5 探针）

| 检查 | 命令草稿 | 判定/注意 |
|---|---|---|
| 同一时间窗的再采样 | `timeout 4s bash -c 'date -Ins; cat /proc/loadavg; cat /proc/pressure/cpu /proc/pressure/memory /proc/pressure/io 2>/dev/null'`；`test -r /proc/pressure/cpu || echo not-applicable:no_psi` | 只在已选方向需要的字段上短采样；不要引入新的全局枚举 |
| Top 对象与整机对照 | `timeout 4s bash -c 'ps -eo pid,ppid,stat,pcpu,rss,comm --sort=-pcpu | head -n 16; ps -eo stat,pid,comm | awk "\$1 ~ /^D/" | head -n 20'` | 对比 G1/G2/G4 的整机压力，判断是单点还是系统性 |
| 时间线对齐 | `timeout 3s bash -c 'date -Ins; uptime'`；在证据表中写明 G5 日志窗口、G2 OOM 时间、G3 进程启动时间（`etimes`） | 不因日志时间戳跨时区就认定无关联 |

裁决原则：至少要有一条主证据与一条独立交叉证据；CPU、内存、I/O、cgroup、内核五类不能互相替代。如果 G1 高 load + G4 D 状态 + G5 I/O 日志指向 I/O，才可写方向 C；如果只有 G3 一个高 CPU 进程而 G1/G2 无压力，写「局部热点，影响面未证实」。矛盾证据进入「不确定」并要求补证。

### G8 汇总、停止与报告（7 秒 / 3 探针）

G8 不增加新的全量枚举；最多做一次 `date`/`uptime` 对齐和报告生成。按下列顺序收口：主状态（依据 2.1 的汇总优先级）→ 方向（A–H）→ 有证据的结论 → 未检查/盲区 → 不建议项/需门禁项 → 下一步最小补证。终止条件：总预算到 90 秒、顶层探针到 60 条，或发生权限/主机不可达时立即停止新探针；未检查项保留原因。

组结果登记建议：

```text
Gx: 主状态=异常/不确定/未检查/无权限/不适用/工具缺失/超时或部分完成/正常
   探针=实际条数；窗口=开始/结束；样本=3
   证据=命令/行号/样本值/来源；截断=是/否；备注=未知或矛盾点
```

---

## 4. 判定、阈值与交叉验证

**先有样本，再有阈值**。下面的阈值是主线提示，不是唯一判决；单个瞬间、单次命令、被截断输出和缺失组都不足以触发最终根因。方向判定必须同时列出「主证据」「交叉证据」「反证/未覆盖项」。阈值在 Ubuntu 24.04.3 Server 上首次校准；其它发行版未验证时只作方向提示。

### 4.1 主机级方向卡

| 方向 | 主证据（至少两条） | 交叉证据（至少一条） | 必须排除/补证 |
|---|---|---|---|
| CPU 饱和 | `vmstat` 连续 3 样本 `r` > vCPU；CPU `us+sy` 持续高；PSI CPU `some avg60` 显著高 | `mpstat -P ALL` 单核分布、G3 TopN、G6 cgroup `cpu.stat` 节流 | 高 `wa`/`st`/D 状态；容器限额；采样窗口不足 |
| 内存/swap/OOM | `MemAvailable` 低且 PSI memory 持续高；`oom_kill` 与 OOM 日志增长；持续 swap-in/out | cgroup `memory.events`、G3 匿名内存最大进程、G1/G4 次生压力 | page cache 占大头；单次 free 快照；OOM victim 身份；日志权限 |
| I/O 与 D 状态 | 持续 D 状态任务；PSI io 高；`iostat` await/util 连续高 | G5 I/O error；G4 设备映射；G3 D 状态任务名；G1 `wa` | NFS/CIFS 远端等待；dm/RAID；SSD 的 util 语义；单设备参数口径 |
| load 高 CPU 不忙 | load/nproc 高但 `r`/CPU 利用率低；持续 D 状态或 `steal` 高 | G5 锁/内核日志、G4 I/O、虚拟化计数 | 仅看 load 或 `uptime` 一次输出；把 D 状态当 CPU 排队 |
| 单进程/线程热点 | TopN 某进程/线程持续吃 CPU 或 RSS，整机指标共振 | `pidstat`、G1/G2 全机对照、G6 cgroup、PID/starttime 核对 | PID 复用；`ps %CPU` 生命周期口径；采样过短 |
| cgroup/容器限额 | `cpu.max` 与 `cpu.stat` 节流增长；`memory.max/current/events` 触顶；pids 上限耗尽 | 容器命名空间/父 cgroup、宿主整体与容器内视图对照 | 宿主 `free` 不等于容器可用内存；是否存在容器运行时；无权限 |
| 内核/硬件/虚拟化 | 内核 warning+ 日志；锁/hung/MCE/I/O 错误；持续 steal/thermal throttling | G1-vmstat `st`、lscpu、热区、G4 设备证据 | 无日志 ≠ 无问题；timezone 对齐；云主机不可见的物理计数 |
| 证据不足 | 关键组未检查/无权限/工具缺失/超时；主证与交叉证冲突 | 保留未知项与补证路径 | 不能以「未见异常」替代未知 |

### 4.2 交叉验证规则

- **CPU 与负载**：先算 load/nproc；再检查 `vmstat` 的 `r`、`b`、`wa`、`st` 以及 PSI CPU。`load` 高而 `us+sy` 不高时，转向 D 状态、I/O、`steal`、锁；不能写「CPU 高」。`mpstat` 存在时检查单核分布；某单核 100% 而整机平均低，仍是 CPU 热点。
- **内存与 OOM**：观察 `MemAvailable` 与 PSI memory、`/proc/vmstat` 的 `pswpin/pswpout/oom_kill`。`MemFree` 低、`Cached` 大时，按页缓存解释，不叫内存泄露。OOM victim 要看 cgroup 限额、匿名页 TopN 与 OOM 时间；`oom_kill` 前后的 `ps` TopN 可能已经变化，不能把被杀的进程直接当根因。
- **I/O 与 D 状态**：`wa` 的单次快照只作线索；至少结合 PSI io、`iostat`（若存在）或 `/proc/diskstats`、D 状态清单与内核 I/O error。若 D 状态指向 NFS/CIFS，按远端文件系统线索处理；若 `iostat` 缺失，记工具缺失并用 `/proc/pressure/io`、`/proc/diskstats` 与 `vmstat` 的交叉证据，结论降级为「I/O 层可疑」。
- **进程/线程**：`ps` 的 `%CPU` 是生命周期统计（不同工具/版本的 per-CPU 归一方式不同），不能当「此刻占用」。默认至少有 3 样本；`pidstat` 缺失时用两次短 `ps` 的不一致/PID/etime 作辅助，并标注采样口径。PID 复用用 `etimes`、`lstart`（若可得）与 cgroup 路径核对。
- **CPU 配额与容器**：宿主空闲但容器内 CPU 饱和时，查 `cpu.stat` 的 `nr_throttled`/`throttled_usec` 与 `cpu.max`；宿主看到 `MemAvailable` 充足，容器仍会因 `memory.max` 被 OOM。容器和宿主必须分别列出分母，不能用一个视图推断另一个。
- **内核/硬件/虚拟化**：看 `systemd-detect-virt`、`lscpu` 的 Hypervisor 与 `vmstat`/`mpstat` 的 `st`/`%steal`、热区温度与内核 warning+ 日志。`perf` 的可用性只记录；L0 不运行 perf、eBPF 或任何 tracing。内核日志缺失时，写明 `/proc` 可读但与 `journalctl` 权限/窗口有关的盲区。
- **时间线**：以 `date -Ins` 与样本窗口为锚，把 G2 OOM 行、G5 内核行、G3 进程 `etimes` 放到同一时间线。日志窗口默认 24h；临时扩到 7 天须写明开始/结束与原因。样本、日志和报告时间不一致时保留原始时间说明。
- **冲突处理**：G1 指向 CPU、G4 指向 I/O、G6 指向 cgroup 时，不把三组都硬凑成主因；按「有主证 + 独立交叉证」的一方定方向，其余写成「并存风险/未定」。如果没有任何方向有足够交叉证据，结论写 H（证据不足）并列下一步最小补证。

### 4.3 采样结论的写法

- 采样窗口不足 3 个样本或任一关键组非正常完成时，结论用「不确定」「未完全验证」或「方向待补证」；不要写「无瓶颈」。
- 写数值时给单位、口径、样本值范围与窗口：例如「G1 `vmstat 1 3`：r=14/15/13（vCPU=4），PSI CPU `some avg60=61.2`，G3 `comm=worker` 约 380% CPU，G6 `cpu.stat nr_throttled` 3 样本增加 420」。不要只写「CPU 高」。
- 解释「ps `%CPU` 生命周期」时不要把它和 `pidstat` 瞬时百分比混比；只可用同口径样本比较。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

本技能加载时只执行 L0。以下分级沿用 `ops-change-safety` 的基线：L0 只读；L1 低影响可逆；L2 单对象/单服务操作；L3 较大暴露面或持久配置；L4 高风险/不可逆/全局变更。任何写操作必须由人工发起并由变更流程执行；本技能只输出提案与回滚方案。

| 级别 | 典型动作（本技能语境） | 必需控制 | 最后授权 |
|---|---|---|---|
| **L0 只读** | G0–G8 的查询、采样、解析、报告；读取 `/proc`、`/sys`、`journalctl`、只读命令；生成报告/本地证据 | 超时、采样/截断上限；不自动 `sudo`；不改进程/文件/内核状态 | 无需变更授权；可自动执行 |
| **L1 低影响可逆** | 单文件、非关键对象、影响面可立即撤销且不中断服务的配置修正；先备份并记录原值 | 变更单；范围与回滚验证；用户确认影响面 | 观察者/操作者人工确认后执行 |
| **L2 单进程/单服务** | 对已确认的单个非关键进程 `renice`/`ionice`/改 affinity；重启或停止单个可恢复服务；一次缩小范围的配置测试 | 变更单 + 原值快照 + 备用会话；确认业务窗口与影响对象 | 人工最后授权 |
| **L3 持久/较大暴露面** | 修改 systemd unit 的 CPU/内存限额、持久 cgroup 配额、sysctl 可调项、开启有界 perf/eBPF tracing、持续监控代理参数 | 逐项变更单；配置备份；快照；风险与暴露面说明；分阶段执行 | 人工最后授权 + 风险确认 |
| **L4 高风险系统级** | 全局内核参数/启动参数、内核或驱动/固件、OOM killer 策略、关闭安全缓解、重启、批量进程/服务操作、对生产机做压测/负载注入、全局清缓存、不可逆变更 | 高危确认；固定带外控制台；VM 快照/可恢复备份；可取消的延时回滚定时器；书面复验标准；出错即停 | 人工最后授权 + 高危二次确认 |

**三道闸门（固定顺序，不可跳步）**：

1. **核对校验**：复述目标主机/发行版/内核、采样窗口、证据、影响对象与未验证项；确认用户真实意图。没有证据链不进入写操作。
2. **危险操作确认（先出变更单）**：写明 L 级、精确命令或配置差异、影响面、失败模式、备份路径、回滚命令（含可直接粘贴的逆操作）、复验指标与停止条件；先输出变更单，等待用户确认。
3. **人工最后授权**：只有用户对本次具体变更明确说「执行」后才执行；授权只覆盖这一条命令/这一组范围，不泛化到其它进程、服务、内核对象或后续重启。L4 还须完成第二次高危确认。

**高危确认**：L4 必须说出「可能失去什么数据/可用性、在哪个窗口、怎样恢复、谁在带外盯着、什么条件立即停止」。没有固定带外控制台、没有可验证快照/备份或没有回滚/复验标准时，停止在提案阶段。**不应**为了验证诊断去对生产机施加无限压力；需要压测时必须在隔离 VM，并记录资源上限、时间与清理计划（不启动测试 VM 的约束仍优先）。

触发停止的条件：用户未明确授权；目标主机/对象不明确；证据不足却要求修改；备份未完成；带外/快照不可用；复验指标无法定义；命令会扩大到未批准对象。停止时保留报告与未执行项，不用「先试一下」替代准入。

---

## 6. 远程防断连与变更顺序

- **带外优先**：Linux 主机变更前先确认有独立于当前 SSH 会话/TTY 的带外控制台或虚拟机控制台。没有带外通道时，涉及 sshd、网络、cgroup/unit、内核/驱动、重启、负载注入的 L2+ 操作不进入执行。
- **快照与复查点**：在测试 VM 中先快照；宿主上至少导出本次要改的 unit/drop-in/sysctl/进程原值。快照不是备份的替代品：快照前仍需确认数据盘/业务状态；恢复快照会影响所有写入，先通知用户。
- **先备份再变动**：备份放 `/var/backups/ops-perf-triage/<UTC>-<ID>/`（UTF-8 文本，权限 `0700`，只留 `sysctl`/unit 配置差异和原值，不复制私钥/凭据/`environ`）；记录校验和与恢复命令。L0 的普通报告不放该目录，除非是明确的证据归档。
- **可取消延时回滚**：L4 或可能影响远程管理的变更，使用带外方式预置延时回滚定时器（例如独立 cron/`systemd-run --on-active=...` 执行受审计的回滚脚本）；定时器 ID、到期时间、取消方法与手动触发方法都必须写进变更单。不要在要修改的同一服务/同一连接中放唯一的回滚开关。
- **保持会话**：不主动重启 sshd/网络/审计服务来「验证」性能；必要时先在独立窗口和新会话验证。管理面单点：目标是 SSH/WinRM/串口/代理/容器宿主时，按高危处理。
- **顺序**：只读证据 → 结论 → L 级判定 → 变更单 → 人工确认 → 带外准备/快照 → 备份 → 单对象执行 → 立即观察 → 3 样本复验 → 保留或回滚 → 写报告/更新日志。任一步失败，停止并回滚；不在失败后串联第二条高风险命令。
- **重启/断电类**：Linux 性能诊断不默认要求重启；重启属于 L4，非必要不做。内核参数、驱动、固件、负载注入和持久限额变更都按 L4 准备。

---

## 7. 变更前备份、回滚与复验标准

### 7.1 变更前记录（L1–L4 必做）

把以下原始值写入 `/var/backups/ops-perf-triage/<UTC>-<ID>/before/`：

- 主机信息：`hostname`、`uname -sr`、发行版、虚拟化、时间与时区；
- 上至本次对象：进程 PID/PID 启动时间/`renice`/`ionice`/affinity、cgroup 路径与相关 `cpu.max`/`memory.max`/`pids.max`、systemd unit 的 drop-in/参数、相关 `sysctl` 原值；
- 业务与采样基线：至少 3 样本的 CPU/内存/PSI/I/O/TopN 摘要；变更后复验用同一采样口径；
- 恢复材料：要恢复的文件原件（权限 `0700`）、差异 diff、服务的 `systemctl show`/unit 文件原文；不复制私钥、`/etc/shadow`、`environ` 或凭据；
- 回滚命令与阈值：逐条写出撤销值、状态码检查与回滚成功的验收方式。

### 7.2 回滚

- 文件/unit/sysctl：用备份原件恢复，重新加载对应单元，确认原值与 hash；重新加载前先检查语法。
- 进程级：`renice`/`ionice`/affinity 用记录的原值恢复；服务重启或停止后按原 `systemctl` 状态恢复。`kill` 终止的进程通常无法恢复内存状态，应作为不可逆动作，优先考虑不杀进程的诊断路径。
- cgroup/unit/内核：用备份与原始配置复原；不确定是否生效时先在隔离 VM 演练，不在生产上反复试错。
- L4 回滚：优先独立带外控制台、已验证快照或延时回滚；若回滚后仍无法连接，停止继续脚本并通知用户。

### 7.3 复验（至少 3 个样本）

变更后在同一时间窗按同一采样口径重新采集，至少 3 样本；预设复验条件必须同时满足：目标指标回到用户确认的阈值内/不再恶化，PSI 与 TopN 无新增异常，cgroup 无新节流/OOM，内核日志无新增 warning+，相关服务可访问且延迟在可接受范围。报告写明「基线值 → 变更后值」、采样窗口、样本数与未覆盖项；只有命令 `rc=0` 不算复验通过。复验失败或出现副作用，按第 6 节停止并回滚；回滚后再次采样确认。任何样本不足 3 份的复验写「复验未完成」，不写「已恢复」。

报告只需记录结论、证据、风险和回滚/复验结果；命令原文放在报告附录或本地证据归档，避免把敏感参数带入正文。

---

## 8. 报告与变更提案

### 8.1 报告骨架

报告名：`perf_triage-<TAG>-<YYYY-MM-DD>.md`。推荐至少包含：

- 0. **摘要与主状态**：总状态、方向 A–H、决定性证据、未验证/盲区和下一步；用一句话让值班人能转告。
- 1. **范围与环境**：`TARGET_HOST`（用占位符/脱敏）、Ubuntu 24.04.3 Server、内核、用户/权限、是否 root、是否容器、cgroup 版本、虚拟化、采样窗口；其它发行版标「未验证」。
- 2. **状态看板**：每个 G0–G8 主状态、子项状态、样本数、截断/超时、原因（含 `未检查(reason=...)`）。
- 3. **关键证据表**：方向、指标、基线/当前值（单位/口径）、来源命令、时间、权限与截断情况。
- 4. **方向判定与交叉验证**：主证、交叉证、反证、排除项；证据不足时写 H。
- 5. **风险分级与变更提案**：L0 已完成、可选 L1–L4 项逐条列目标、影响、前置备份、回滚与复验、所需授权；没有提案就写「当前不需要变更」。
- 6. **盲区与建议补证**：缺权限、缺工具、PSI 不支持、日志窗口不足、容器/宿主视角差异、时间线缺失；给出最小补证命令（控制在后续 90 秒/60 探针内）。
- 7. **附录（可选）**：证据索引、截断标记、per-device/ per-cgroup 摘要、原始命令的脱敏输出；注意 32 KiB/300 行报告预算，超限时用索引。

### 8.2 变更提案模板

```text
变更等级：Lx
对象：host / unit / PID / cgroup / sysctl 别名（不写凭据）
当前证据：...
拟变更：单命令/单配置差异（可粘贴）
影响面与失败模式：...
备份路径：/var/backups/ops-perf-triage/<UTC>-<ID>/
回滚命令：...
复验指标与样本数：...
带外控制台/快照：...
需要的人工授权：...
```

**报告语言**：结论先写事实与不确定性，不把推测写进「已验证」。用户只读提问时只交报告与 L0 证据；用户要求变更时先出变更提案，不在同一消息里默认执行。

### 8.3 脱敏规则

- 用户名、主机名、IP/MAC、SSID、容器名/ID、绝对路径中的个人目录、命令行里的 token/密码/URL、PID 外的稳定进程标识、cgroup 叶子标识，报告中使用 `<redacted>` 或稳定占位符（如 `<HOST_A>`、`<USER_A>`、`<SERVICE_A>`、`<PID_A>`）。
- 不输出 `/proc/<pid>/environ`、`/proc/<pid>/cmdline` 中秘密、`/etc/shadow`、私钥、SSH 配置、`environ`/`systemd` 环境、完整 shell history、进程内存内容；`/proc/<pid>/cmdline` 仅允许在用户明确要求且已脱敏时展示非敏感参数。
- IP/端口按既有项目规则统一脱敏为 `<IP_A>:<PORT_A>` 或网段；主机名用 `<HOST_A>`，不要用真实用户名或机器名。
- 敏感日志（认证失败、包含 token 的 URL）只保留事件类型与时间，原文截取到安全字段。证据中 `rc` 与错误信息可保留；密码、令牌、环境变量值一律不写。
- 报告和证据归档的权限建议 `0600`（目录 `0700`）；不自动上传、不发送到外部；远程汇报前再扫描一次是否还有未脱敏字段。

---

## 9. 常见误判（24 条）

1. **把单次 `top`/一次 PSI/一次 `free` 当持续状态**：性能是时间窗问题，默认至少 3 个样本；没有窗口就写「不确定」。
2. **把 `load average` 高直接判成 CPU 忙**：load 包含 D 状态与不可中断等待；要配合 `vmstat` 的 `r`/`wa`、CPU 利用率、PSI 与 G4。
3. **把容器里的 `free`/`ps` 当宿主视图**：容器有独立内存/CPU 配额与命名空间；必须同时读 cgroup 限额和限制来源。
4. **把 `ps` 的 `%CPU` 当瞬时占用**：常见 `ps` 的 `%CPU` 是生命周期平均口径；应与 `pidstat` 或短窗口对比，并说明口径。
5. **用 RSS 高直接判内存泄漏**：RSS 含共享页且不等于进程独占；要比较 PSS/匿名页、`MemAvailable`、swap 与 PSI memory。
6. **把 `MemFree` 低判为内存压力**：Linux 会把内存用于 page cache；`MemAvailable`、PSI memory 与 OOM 记录比 `MemFree` 更有意义。
7. **看到 swap 已用就断言内存不足**：存在 swap 与正在 swap-in/out 是两件事；看 `pswpin`/`pswpout` 增量、major fault 与 PSI。
8. **把 OOM victim 当作根因**：被杀的进程往往只是内存最大的可见进程；查 cgroup 限额、匿名页 TopN、OOM 时间线和内存增长。
9. **用 `wa` 一项判定磁盘瓶颈**：`wa` 受核数/虚拟化口径影响；要配合 PSI io、`iostat` 的 await/util、D 状态和内核 I/O 日志。
10. **把 `%iowait` 高当作所有 CPU 都在等盘**：它只是部分 CPU 的等待口径；单核采样与 `iostat` 交叉，SSD/NVMe 的 `%util` 也不是消耗掉的带宽。
11. **把 D 状态任务都归咎本地盘**：D 也可能来自 NFS/CIFS、dm/RAID、设备驱动或内核锁；先确认挂载来源与 G5 证据。
12. **把 zombie 进程当 CPU/内存消耗者**：Z 状态通常不占 CPU/内存，重点是父进程未回收；要查 PPID 与进程生命周期。
13. **被截断的 `comm` 当完整进程名**：`comm` 常有长度限制；用 PID、`etimes`、cgroup 与可用的 `cmdline`（脱敏）核对，留意 PID 复用。
14. **只看整机 CPU 平均而漏掉单核饱和**：总利用率 25% 可能是 1 个核满载而 4 核空闲；`mpstat -P ALL` 或 `vmstat`/per-cpu 数据要列分布。
15. **宿主空闲就推断容器不受限**：CPU quota、cgroup OOM 与 pids.max 与宿主不是同一分母；查 `cpu.stat`/`memory.events`。
16. **把 PSI `some` 当 CPU 平均占用**：PSI some 是「有任务被延迟」的比例，不是利用率；some/full 与 60/300 秒窗口要一起看。
17. **PSI 文件缺失就写「正常」**：可能是旧内核/未启用；对象不存在记「不适用」，工具/权限问题另记，不要和阴性结果混淆。
18. **忽略日志时间与采样时间的对齐**：OOM、内核 warning 与 D 状态可能不在同一窗口；记录 `date -Ins`、时区与日志窗口。
19. **把 perf/eBPF 等 tracing 当无成本只读**：它们会改变采样、产生事件开销或启用内核探针；L0 只检查可用性，执行需 L2/L3 授权与隔离验证。
20. **把 `steal` 当作 guest 应用问题**：`%st`/hypervisor steal 指向宿主/虚拟机调度；同时看宿主负载、vCPU 和 `lscpu` 虚拟化标志。
21. **将远端文件系统的 D 状态当本地磁盘故障**：NFS/CIFS 阻塞会呈现 D 状态与 I/O 等待；先看 `findmnt`/挂载来源、网络与服务端线索。
22. **把 page cache/压缩/透明大页误判为进程内存**：内存统计口径不同；比较 `/proc/meminfo`、`MemAvailable`、swap 与 cgroup 的 anon/file 字段。
23. **把单次 transient spike 当持续异常**：启动、备份、日志轮转、更新等短峰在 3 样本窗口外会消失；默认看 60 秒趋势并写观察窗口。
24. **用「命令没有报错」替代证据完整**：空输出、权限拒绝、被 `head` 截断、`timeout` 124 与 rc 0 的管道都可能掩盖失败；检查 runner 的 rc、stderr、样本数和覆盖范围。

---

## 10. Ubuntu 24.04.3 Server 基线与平台边界

- **首批基线**：Ubuntu 24.04.3 Server 虚拟机（镜像 `ubuntu-24.04.3-live-server-amd64.iso`），systemd、cgroup v2；默认应以真实 `/proc/pressure/*` 与 `/sys/fs/cgroup` 读取结果为准，不靠版本号推断。
- **工具可用性**：`free`、`vmstat`、`ps`、`awk`、`timeout` 通常在基础系统可用；`mpstat`/`iostat`/`pidstat`/`sar`（sysstat 包）可能未安装，按 **工具缺失** 记录并用 `/proc` 兜底；`journalctl` 可用但访问部分日志可能需 root/特定组，按「无权限」记录。
- **cgroup**：Ubuntu 24.04.3 Server 使用 cgroup v2 统一层级；读取 `/sys/fs/cgroup/...` 时遵守权限与作用域，避免遍历全部叶子。cgroup v1 字段只作兼容分支，不混用数值。
- **日志**：`journalctl` 是主入口；`dmesg` 是否可读取决于 `kernel.dmesg_restrict`，不能用普通用户的空输出判「没有内核错误」；日志窗口默认 24h，最多 7 天且需说明。
- **虚拟化/硬件**：VM 的 `steal`/`thermal`/`MCE` 可能不可见或为虚拟值，结论写「guest 视角」；`perf` 与 `perf_event_paranoid` 仅作能力检查，不在 L0 运行。
- **其它发行版**：Debian、Rocky Linux 等不是首轮验证对象，命令差异（如 `sysstat` 包名、cgroup v1、初始化系统）要标注「未验证」；不得把 Ubuntu 的字段名或工具存在性当作其它发行版的默认行为。
- **Server 范围**：Linux Server 场景不等同于桌面；性能结论以 CPU、内存、I/O、cgroup 为主，不把发行版更新策略、内核热补丁等未读字段作为结论。

---

## 11. 与其他技能的衔接

- `ops-linux-quick-triage`：快速 5 组巡检发现「load/CPU 或内存可疑」时转入本技能做有界性能取证；本技能完成后把方向、证据和下一步回给它即可。
- `ops-linux-host-triage`：14 维全机排障提供系统、进程、OOM/PSI、日志上下文；本技能不重做整套 14 维，只深挖 CPU/内存/I/O/负载/进程卡顿的方向与交叉验证。
- `ops-linux-service-manager`：unit 级限额、服务启停与失败循环由服务管理技能负责；本技能看到某服务进程/unit 热点时建议交给它做服务级诊断。跨技能写操作都由 `ops-change-safety` 统一出变更单。
- `ops-linux-net-rescue`：网络延迟、DNS 等方向不是本技能根因；若 I/O/D 状态实际来自 NFS/CIFS，先转网络或挂载排障。
- `ops-linux-disk-clean`：磁盘满、inode 用尽和日志清理属于磁盘清理技能；它提供的空间危机线索可用于解释性能，但不把「磁盘满」和「磁盘延迟」混成同一结论。
- `ops-change-safety`：本技能任何 L1–L4 动作都必须使用其 5 行变更单与三道闸门；不自动执行 `renice`/`kill`/服务重启/内核参数/负载注入。跨技能复用其 L0–L4 分级与回滚审核。
- `ops-incident-report`：需要正式事件报告时，将本技能的方向、主证据、时间线与未验证项填入事件报告；本技能报告不替代事故时间线/根因复盘。
- `ops-bug-triage`：发现技能命令、平台适配或报告格式缺陷时，按 `ops-bug-triage` 的预设反馈路径记录；不在性能故障现场混改技能。
- Windows 专属技能（`ops-win-perf-triage` 等）：本技能仅面向 Linux 主机；不要把 Windows 的 `Get-Counter`/CIM 字段套用到 Linux，也不以 Linux 结论解释 Windows 主机。

---

## 12. 测试摘要与引用

- **独立测试矩阵**：`docs/linux-perf-triage-test-matrix.md`（T01–T12），覆盖 Ubuntu 24.04.3 Server 上的基线、CPU 满载、内存/swap/OOM、I/O/D 状态、PSI/工具缺失降级、采样与 PID 复用、cgroup/容器、非 root 权限、截断超时、误判交叉、交叉验证、门禁/备份/回滚/复验；每用例必须有隔离 VM、前置快照、清理条件和恢复验收。
- **当前状态**：2026-12-25 L-03 已在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）隔离 VM 执行 T01–T12 只读批次（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pre-linux-perf-triage` 不存在，偏差见矩阵 §8）：T01/T03/T06–T12 通过（T01 环境偏差、T10 合成 runner、T11/T12 静态走查），T02/T04 部分通过，T05 未执行（NOT-RUN）；整体未全量 PASS。此前 45 探针快速回归仅为历史预检；Windows、macOS 不在本技能范围，Linux 其他发行版标后续验证。
- **测试标签**：矩阵预设 `pre-linux-perf-triage`；L-03 实际使用快照 `pre-stage4-sec-container-20261223T1235`（预设不存在，偏差见矩阵 §8）。测试中的压测仅在隔离环境、有上限、有清理和恢复检查时执行；本技能自身不自动启动虚拟机或安装压测工具。
- **关键依赖与入口**：本技能通过 `ops-change-safety` 进入任何写操作；与 quick-triage、host-triage、service-manager、disk-clean、net-rescue、incident-report 的接口见第 11 节。
- **变更台账**：所有命令草稿的阈值与采样口径以本文件第 2–4 节为准；若计划日志、测试矩阵或本文件出现不一致，以本文件已审阅版本为准并记录到开发日志，避免在生产主机上试错。

---

## 附：最小 L0 快速命令骨架（供实现时复制）

> 这部分是辅助骨架，实际执行仍经过 runner 的超时、截断与状态记录。G0–G8 的完整口径以上文表格为准。

```bash
# 只读；每个 timeout 块按顶层探针计数
timeout 2s bash -c 'date -Ins; id; uname -sr; nproc --all'
timeout 3s bash -c 'cat /proc/loadavg; vmstat 1 3'
timeout 4s bash -c 'free -b; cat /proc/meminfo | grep -E "^(MemAvailable|MemFree|SwapTotal|SwapFree):"'
timeout 4s bash -c 'cat /proc/pressure/cpu /proc/pressure/memory /proc/pressure/io 2>/dev/null'
timeout 4s bash -c 'ps -eo pid,ppid,stat,pcpu,pmem,rss,etimes,comm --sort=-pcpu | head -n 21'
timeout 4s bash -c 'ps -eo pid,ppid,stat,pcpu,pmem,rss,etimes,comm --sort=-rss | head -n 21'
timeout 4s bash -c 'journalctl -k --since "-24h" --no-pager -p warning 2>/dev/null | tail -n 100'
```

**骨架不是保证**：`vmstat` 的真实样本数、输出截断、权限和 `rc` 由 runner 记录；没有 PSI、工具缺失或样本不足时按第 2 节的状态规则处理。最后更新：0.2.0-alpha.2 基线；本技能 40 份技能中的 Linux 第 6 项（common 4 / win 23 / linux 13；Windows 视图 27、Linux 视图 17、allskill 40）。



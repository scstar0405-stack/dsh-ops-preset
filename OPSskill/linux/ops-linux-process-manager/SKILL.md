---
name: ops-linux-process-manager
description: "Linux 进程管家（Ubuntu 24.04.3 Server 基线）：面向 Linux 主机的进程/线程生命周期、资源、父子归属、cgroup/systemd unit/容器/fd/socket 只读取证与控制前门禁；按 G0–G8、90 秒总预算、60 条顶层探针、8 个统一状态执行；任何信号、优先级、限额或服务重启动作都按 L1–L4 与三道闸门处理，固定带外控制台、可验证 VM 快照与可取消延时回滚。仅在用户点名 Linux进程管家.skill / LinuxProcessManager.skill / ops-linux-process-manager，或遇到进程/线程异常、僵尸、孤儿、进程归属不明、进程控制风险时加载正文。"
---

# Linux 进程管家（ops-linux-process-manager）

## 这是什么

这是一份 **Linux 主机进程与线程的只读取证、归属判定和进程控制前评估技能**，首批基线为 Ubuntu 24.04.3 Server。它回答「这个 PID 到底是谁、属于哪个父链、unit、cgroup、容器、用户和什么文件/socket，为什么异常，是否可以安全处理，处理前需要确认什么」，并且只将进程控制作为按 L1–L4 分级的提案交给人来授权。

- **加载即 L0**：`procfs`、`ps`、`ss`、`lsof`、`systemctl show`、`journalctl` 的只读查询与报告生成免再次确认；所有命令都必须带超时与输出上限。
- **先身份后结论**：PID 会复用，`comm` 可被改名；任何涉及判断或控制的结论都以 `PID + starttime + UID + comm` 为身份锚，控制前再次复核。
- **先证据后归因**：父进程、僵尸、孤儿、OOM、D 状态、容器内 PID 1 和宿主进程不可混为一谈；至少两个独立证据相互验证。
- **只读默认**：结束、暂停、继续、改优先级、改亲和性、改 cgroup/unit、跟踪或重启服务都属于 >L0 动作，统一交 `ops-change-safety` 的三道闸门处理；本技能自身只生成报告与变更提案。
- **不按名称批量处理**：`killall`、`pkill` 或按 name 批量信号属于 L4；不得用名称替代 PID 和身份核验。
- **宿主和容器各有视图**：容器里的 PID 1、cgroup、namespace 和 `ss` 结果不能直接当作宿主事实；结论要注明观察视角。
- **无证据不写正常**：无权限、工具缺失、超时、未检查、不适用和不确定都必须单独保留。

交付物：`process-manager-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 用 `LINUX` 或主机标签）。报告模板见第 8 节。

**职责边界**：本技能不替代 `ops-linux-perf-triage` 的 CPU/内存/I/O 性能普查，不替代 `ops-linux-host-triage` 的 14 维全机体检，不替代 `ops-linux-quick-triage` 的快速巡检，也不接管 `ops-linux-service-manager` 的 unit 级服务修复。它聚焦任意进程/线程的专用诊断、归属、资源、生命周期和控制前门禁；涉及服务级持久配置修改时回到服务管理，涉及网络修复时回到网络急救，涉及磁盘清理时回到磁盘清理。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–H>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 目标正常** | 进程存在且状态和资源符合用途 | G2 身份/父子链、G3 资源/线程、G4 归属、G6 事件 | 给出证据窗口与未读项；不因单次快照就写全机正常 |
| **B. 资源或线程异常** | CPU、内存、I/O、线程数或阻塞异常 | G1 TopN、G3 `/proc/PID/status`、limits、smaps_rollup、io、G6 事件 | 转入资源交叉验证；控制或优先级调整走 L2+ |
| **C. 僵尸进程** | 子进程已退出但父进程未回收 | G2 state=Z、PPID、父进程状态、子进程退出证据 | 定位父进程；不要归因于僵尸占用资源；不要按名批量处理 |
| **D. 孤儿或父子归属异常** | 父进程退出、被 subreaper/systemd 收养或父子链不清 | G2 父链、PPID、sid/pgid、`/proc/PID/status`、G4 unit/cgroup | 区分正常收养与异常；记录收养者和控制路径 |
| **E. cgroup/systemd/容器归属** | 进程属于 unit、cgroup、容器或其他命名空间 | G4 `/proc/PID/cgroup`、unit 属性、cgroup v2 文件、namespace inode | 明确宿主/容器视角；容器内 PID 1 与宿主 PID 1 分开 |
| **F. fd、文件或 socket 异常** | 进程打开文件、socket 或已删除句柄异常 | G5 fd 列表、`lsof`、`ss`、socket inode 对照 | 只读映射；清理已删除句柄不通过 kill 完成 |
| **G. 控制风险或关键进程** | 目标可能是 PID 1、systemd、sshd、网络/登录/容器管理面 | G7 身份/角色/管理面依赖，G4 unit/cgroup | 停止自动判断；走带外控制台、人工授权与 L3/L4 门禁 |
| **H. 证据不足或未定因** | 关键组无权限、工具缺失、超时或证据冲突 | 状态表含无权限/工具缺失/超时或部分完成/未检查/不确定 | 写清盲区与补证路径；保持只读 |

**判定顺序**：先 G0（能不能查、平台和工具边界），再 G1（进程全景和候选），G2 找身份、父链和生命周期，G3 看资源与线程，G4 看 cgroup/systemd/容器，G5 查 fd 与 socket，G6 看等待、OOM 和事件，G7 做控制前复核和冲突验证，G8 汇总。**单个组不足以给结论**；关键组缺失、目标来源不明或控制对象为关键进程时，写「不确定」或「不适用」，不要用猜测填空。

**没有发现异常的成立条件**：G0 工具和权限足够；G2 身份与父子链完整；G3/G4/G6 的关键观测已完成且没有异常；G5 在目标涉及 fd/socket 时完成映射；G7 证据没有冲突；每个「不适用」都有原因（例如系统未使用 systemd、cgroup 类型不适用、对象没有 socket）。少一项只能写「未发现异常线索」，不得写成「进程没有问题」。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 统一状态（每个子项、每组和总报告都要标）

| 状态 | 什么时候写 | 典型触发（Ubuntu 24.04.3 Server） | 报告处理 |
|---|---|---|---|
| 正常 | 所需证据充分并与预期一致 | G2 身份完整，G3 资源符合用途，G4 归属无冲突 | 保留证据与采样窗口 |
| 异常 | 直接证据表明目标或系统偏离预期 | 僵尸链、失控资源、异常 fd/socket、关键进程被发现异常 | 写影响范围与下一步，不自动执行控制 |
| 不确定 | 证据冲突、样本不足或字段互相矛盾 | 同一进程不同归属、启动时间不符、`ps` 与 `/proc` 不一致 | 保留冲突证据与补证路径 |
| 未检查 | 因时间、顺序或预算未运行 | 剩余预算不足 8 秒后停止新探针 | 写明原因，例如 `未检查(reason=budget<8s)` |
| 无权限 | 关键路径因权限受限不可读 | 读取其它用户进程 `/proc/PID/*` 被拒、`journalctl` 拒绝 | 保留错误摘要，不作正常结论 |
| 不适用 | 对象或特性确实不存在 | 无 systemd、无该 cgroup 控制器、无 socket | 写明 reason，例如 `不适用(reason=no_systemd)` |
| 工具缺失 | 所需工具缺失且 `/proc` 兜底不足 | `ps`/`ss`/`lsof`/`systemctl`/`journalctl`/`pidstat` 不在 PATH | 写明实际缺失项，不编造数值 |
| 超时或部分完成 | 命令超时、输出截断或只完成部分样本 | `timeout` 返回 124/137，或 82 秒后停止 | 保留局部证据，不把局部当完整正常 |

**汇总优先级**：`异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常`。`不适用` 不参与降级；只有全部必要子项都确实不适用时，对象才总体记为不适用。单个成功命令不抵消失败组；组级状态必须保留。

### 2.2 G0–G8 预算表

| 组 | 主题 | 秒 | 顶层探针 | 主要数据源 |
|---|---|---:|---:|---|
| G0 | 环境、权限、工具、范围 | 5 | 4 | `/etc/os-release`、`uname`、`id`、cgroup 类型、systemd/容器检测、工具可用性 |
| G1 | 进程全景与目标选择 | 12 | 8 | `/proc`、`ps` 统计、CPU/RSS TopN、D/Z 计数、名称候选 |
| G2 | 目标身份、进程树、生命周期 | 13 | 9 | `/proc/PID/stat`、`status`、`ps`、父链、子进程、exe/cwd |
| G3 | 资源与线程 | 12 | 9 | `ps -L`、`/proc/PID/status`、`limits`、`smaps_rollup`、`io`、可选 `pidstat` |
| G4 | cgroup、systemd unit、容器归属 | 10 | 7 | `/proc/PID/cgroup`、cgroup 文件、`systemctl show`、namespace、虚拟化检测 |
| G5 | fd、文件与监听 socket | 12 | 8 | `/proc/PID/fd`、`lsof`（可选）、`ss` 与 socket inode 对照 |
| G6 | 状态、等待、OOM、事件与内核线索 | 12 | 8 | `wchan`、`ps` 状态、`oom_score*`、`journalctl _PID`、内核 OOM/segfault 日志 |
| G7 | 控制前置评估与交叉验证 | 8 | 4 | PID/starttime、关键系统进程识别、所属 unit/cgroup/session、证据冲突复核 |
| G8 | 汇总、脱敏、报告与停止 | 6 | 3 | 聚合状态、证据、缺口、风险等级、报告与变更提案 |
| **合计** |  | **90** | **60** |  |

- 总预算 **90 秒**，顶层探针上限 **60 条**；**82 秒后**不再启动新探针，剩余时间用于汇总与报告。
- 每条独立命令或独立采样块算 1 条顶层探针；采样默认 **3 个样本**，最多 **5 个样本或 5 秒**。
- 所有外部命令应由 runner 或 `timeout` 包裹，记录 `rc`、stdout/stderr 是否截断、样本数、开始/结束时间；不使用交互式 `top`、`watch`、`tail -f`。
- 目标 TopN 不超过 **20**；子进程不超过 **40**；父链向上最多 **10** 层；fd/socket/lsof 各不超过 **50** 项（`lsof` 最多 **60 行**）。
- PID 1 以及 systemd、dbus、sshd、networkd、systemd-logind、容器运行时等关键角色，G7 要单独标注；不确定时按关键/未知处理。

### 2.3 输出截断与脱敏

| 对象 | 上限/默认 |
|---|---|
| 单条命令 stdout | 64 KiB 或 120 行，先到为准 |
| 单条命令 stderr | 16 KiB 或 40 行，错误摘要另列 |
| 单组输出 | 256 KiB |
| 总证据 | 1 MiB |
| 最终报告 | 32 KiB 或 300 行 |
| 采样 | 默认 3 个样本；最多 5 个样本或 5 秒 |
| 进程/线程 TopN | 各不超过 20 |
| 子进程/父链 | 子进程 40；父链 10 |
| fd / socket / lsof | 各不超过 50 项（lsof 60 行） |
| 事件日志 | 默认 24h、单次不超过 100 行；扩展最多 7 天并记录理由 |
| 时间预算 | 90 秒 / 60 条顶层探针；82 秒后停止启动新探针 |

**脱敏规则**：输出、报告与错误摘要使用 `<redacted>`，必要时用稳定占位符（如 `<host-A>`、`<user-A>`、`<path-A>`）并记录映射但不外泄。需要脱敏的内容包括主机名、用户名/UID 映射、IP/MAC、完整路径、容器名或 ID、命名空间 inode、命令行中的账号/口令/令牌/URL 参数、socket 对端地址。PID、PPID、starttime、状态、资源量和必要 unit/cgroup 名称保留用于诊断；涉及控制时必须同时显示 PID、starttime 与 comm。**不读取** `/proc/PID/environ`、`/proc/PID/mem`、文件内容、`/etc/shadow`、私钥、完整 SSH/sudoers/history；不自动 `sudo` 提权。命令行由 `ps` 读取时仅保留必要字段并脱敏，避免泄露密钥。

---

## 3. G0–G8 只读取证组

### G0 环境、权限、工具、范围

- 系统与时间：`uname -sr`、`cat /etc/os-release`、`date -Ins`、`id`。
- cgroup 类型：`stat -fc %T /sys/fs/cgroup`；检查 systemd 与容器/虚拟化线索：`systemd-detect-virt -c 2>/dev/null || true`。
- 工具可用性：`ps`、`pgrep`、`pstree`、`ss`、`lsof`、`systemctl`、`journalctl`、`timeout`、`awk`、`stat`、`readlink`、`getconf`。缺失项在 G0 和最终状态中保留。
- 目标来源：明确 `TARGET_PID` 是用户显式给出，还是由名称/父进程候选产生；`comm` 精确匹配或经用户确认，候选最多 20 个，不把候选集合当作已确认目标。
- 只读边界：本组不写文件、不发信号、不读敏感文件，也不调用 `sudo`。

### G1 进程全景与目标选择

- 进程总数：`timeout 3s bash -c 'ps -e --no-headers | wc -l'`。
- CPU TopN：`timeout 4s bash -c 'ps -eo pid,ppid,user,stat,etimes,pcpu,pmem,rss,comm --sort=-pcpu | head -n 21'`。
- 内存 TopN：`timeout 4s bash -c 'ps -eo pid,ppid,user,stat,etimes,pcpu,pmem,rss,comm --sort=-rss | head -n 21'`。
- D/Z 状态：`timeout 4s bash -c 'ps -eo pid,ppid,user,stat,comm | awk "NR==1 || $5 ~ /^[DZ]/"'`；按输出上限截断并记录 `stat` 前缀。
- 目标候选按 `pid/ppid/user/stat/comm` 列出，最多 20 个；此步只选择目标，不做信号或控制。
- 命令失败、权限不足或输出被截断时保留状态，不把空输出当作「没有进程」。

### G2 目标身份、进程树与生命周期

- 目标基础行：`timeout 3s bash -c 'ps -o pid,ppid,user,lstart,etimes,stat,comm -p "$PID"'`。
- 读取 `/proc/$PID/stat` 时先处理 `comm` 括号（括号内可能包含空格或右括号），再取字段：状态、PPID 和字段 22 的 **starttime**。身份锚固定为 `PID + starttime + UID + comm`；没有 starttime 时明确标「不确定」。
- 父链最多向上 10 层；子进程最多 40 条；线程数取 `/proc/$PID/status` 的 `Threads:`。父链与子进程都必须限制行数。
- `readlink /proc/$PID/exe`、`readlink /proc/$PID/cwd`；路径缺失、权限不足和 `(deleted)` 分开标注。
- **僵尸判定**：`/proc/$PID/stat` 状态为 `Z`，记录 PPID、父进程状态与其是否仍有子进程；僵尸已退出，资源问题归因于父进程未回收，不要说僵尸占满 CPU/内存。
- **孤儿/收养判定**：沿父链找到终点，结合 PPID、procfs 的子进程列表、systemd 用户实例、容器或 subreaper 线索判断；父进程退出不等于必然异常，正常收养必须与 unit/cgroup 交叉确认。
- 进程名 `comm` 最多 15 字节并可被改写；不用名称、pidfile 或单个 PID 作为唯一身份。

### G3 资源与线程

- 线程视图：`timeout 4s bash -c 'ps -L -p "$PID" -o pid,lwp,stat,pcpu,pri,ni,comm --sort=-pcpu | head -n 21'`。
- `/proc/$PID/status`：关注 `Threads`、`VmRSS`、`VmSize`、上下文切换等必要字段；按关键字段摘录，不粘贴整文件。
- `/proc/$PID/limits`；可读时读取 `/proc/$PID/smaps_rollup` 与 `/proc/$PID/io`，按对象截断。`RSS`、`PSS` 与共享页的关系需在报告解释。
- 若 `pidstat` 可用：`timeout 8s pidstat -p "$PID" -u -r -d -w 1 3`，最多 5 个样本；缺失时只用 `/proc` 两到三次快照，并在状态表写「工具缺失」或降级来源。
- 所有采样记录时间窗和间隔；单次 `ps` 的 `%CPU` 是生命周期平均口径，瞬时热点需多采样、线程视图或 `pidstat`。

### G4 cgroup、systemd unit 与容器归属

- `/proc/$PID/cgroup`；识别 `system.slice`、`.service`、`.scope`、用户 slice、容器 cgroup 线索与 cgroup 驱动类型。
- `systemctl show "<unit>" -p MainPID,ActiveState,SubState,ControlGroup,User,Group,TasksMax,CPUQuotaPerSecUSec,MemoryMax`（只选择所需属性，输出按行截断）。
- 读取 cgroup 的 `pids.current`、`pids.max`、内存和 CPU 限额文件（仅在路径可读且适用时），记录 cgroup v2 路径与权限。
- 用 `/proc/$PID/ns/pid`、`ns/mnt`、`ns/net` 的 inode 判断命名空间归属；比较容器内 PID 1 与宿主 PID 1 的区别。**容器内 `ps` 视角不等于宿主视角**。
- 非 systemd、无对应控制器或容器不可见时记「不适用/无权限」；不据此推断进程不受管理。

### G5 fd、文件与监听 socket

- `/proc/$PID/fd` 数量与类型统计，目录列表最多 50 项；symlink 目标只读，不读取文件内容。
- `lsof -nP -p "$PID"` 输出最多 60 行；`lsof` 缺失时不补造映射。
- 监听与连接：`ss -H -tunap 2>/dev/null` 按 `pid=$PID,` 精确过滤，最多 50 行；必要时将 `/proc/$PID/fd` 的 `socket:[inode]` 与 socket 表交叉核对。
- 已删除文件句柄只记录，不以 kill 释放；归属不明写「无权限」或「不确定」。不要使用未过滤的 `ss`/`lsof` 全量输出。

### G6 状态、等待、OOM、事件与内核线索

- `/proc/$PID/wchan`、`timeout 3s bash -c 'ps -o pid,stat,wchan:32,pri,ni,comm -p "$PID"'`。
- `oom_score`、`oom_score_adj`、`limits` 等只读字段；OOM 分数高只说明可能成为受害者，不等于根因。
- 进程日志：`timeout 6s bash -c 'journalctl _PID=$PID --since=-24h -n 100 --no-pager'`；内核线索：`journalctl -k --since=-24h -n 100 --no-pager` 经关键词过滤后仅保留 OOM、killed process、segfault、hung task 等相关行。
- 默认事件窗口 24 小时，扩展最多 7 天且记录理由；统一时区、时间戳和采样窗口。无权限读取日志单列「无权限」。
- D 状态只表示不可中断等待；需结合 `wchan`、挂载（NFS/FUSE/设备）和日志，不能仅凭 D 判定本地磁盘问题。

### G7 控制前置评估与交叉验证

- 用 `timeout 3s bash -c 'ps -o pid,ppid,user,stat,comm,sid,pgid -p "$PID"'` 复核目标，再确认 `PID + starttime + UID + comm`。
- 识别 PID 1、systemd、dbus、sshd、networkd、systemd-logind、容器运行时等关键角色；不确定时按关键/未知处理，标记控制风险。
- 复核目标是否属于 systemd unit、用户会话、容器或其它父进程；G1–G6 的证据冲突要降为「不确定」并保留冲突来源。
- 只提出变更级别、前置条件与回滚要求，不执行控制动作；涉及关键进程或按名批量的提案直接列为 L4。

### G8 汇总、脱敏、报告与停止

- 合并八个状态并按第 2 节优先级取总状态；保留每项证据的来源组、命令、采样窗口和限制。
- 汇总中写明已验证、未验证、无权限、工具缺失、超时或部分完成和未检查项；没有新探针。
- 输出脱敏报告与「需要确认的控制提案」；剩余预算不足 8 秒时停止启动新探针。
- 本组保持系统状态不变，不生成或执行控制动作。

### 3.1 常用只读骨架

```bash
# 每行均应由 runner 独立计时与截断；仅作为参考
timeout 2s bash -c 'date -Ins; id; uname -sr; cat /etc/os-release'
timeout 3s bash -c 'ps -e --no-headers | wc -l'
timeout 4s bash -c 'ps -eo pid,ppid,user,stat,etimes,pcpu,pmem,rss,comm --sort=-pcpu | head -n 21'
timeout 4s bash -c 'ps -eo pid,ppid,user,stat,etimes,pcpu,pmem,rss,comm --sort=-rss | head -n 21'
timeout 4s bash -c 'ps -eo pid,ppid,user,stat,comm | awk "NR==1 || $5 ~ /^[DZ]/"'
timeout 3s bash -c 'ps -o pid,ppid,user,lstart,etimes,stat,comm -p "$PID"'
timeout 3s bash -c 'cat /proc/$PID/status | grep -E "^(Name|State|Pid|PPid|Uid|Threads|VmRSS|VmSize):"'
timeout 4s bash -c 'ps -L -p "$PID" -o pid,lwp,stat,pcpu,pri,ni,comm --sort=-pcpu | head -n 21'
timeout 3s bash -c 'cat /proc/$PID/cgroup; readlink /proc/$PID/ns/pid /proc/$PID/ns/net'
timeout 4s bash -c 'ls -l /proc/$PID/fd 2>/dev/null | head -n 51'
timeout 4s bash -c 'ss -H -tunap 2>/dev/null | grep "pid=$PID," | head -n 51'
timeout 6s bash -c 'journalctl _PID="$PID" --since=-24h -n 100 --no-pager 2>/dev/null'
```

**骨架不是保证**：需要根据 G0 的权限和工具可用性调整；输出截断、rc、true sample 数由 runner 记录；没有 ps、ss、lsof、systemctl 或 journalctl 时按状态规则处理，不得伪造。

---

## 4. 判定与交叉验证

- **身份锚固定**：任何「这个进程」的判断至少包含 `PID + starttime + UID + comm`；控制前再次读取 starttime，防止 PID 复用。`ps` 中的 `lstart` 与 `/proc/PID/stat` 的 starttime 要统一到同一时间基。
- **至少两个独立证据**：例如「线程多」需结合 G3 线程状态和 CPU/资源；「僵尸」需 `state=Z` 与父进程未回收证据；「容器内进程」需 namespace、cgroup 与宿主映射；「socket 归属」需 `ss` 与 inode 交叉。
- **父链/孤儿规则**：父进程退出后可能由 systemd、用户 subreaper 或 init 收养；PPID=1 不等同异常。沿父链向上最多 10 层，记录收养者；无法读父进程时写不确定。
- **僵尸规则**：`Z` 是退出后未回收，不是 CPU 或内存消耗者；定位父进程、父进程状态以及是否有 wait 处理线索。不得把僵尸个数当作性能根因。
- **等待与 D 状态**：D 可能是本地磁盘、NFS/FUSE、设备或内核等待；必须结合 `wchan`、挂载信息、内核日志；I/O 工具不可用时写「工具缺失」而不是「没有 I/O 问题」。
- **OOM 规则**：`oom_score*` 高不证明是根因；优先检查 cgroup 限额、内存分配者、内核 OOM 记录；OOM victim 可能是被选中的受害者，报告要区分受害者和导致压力的进程。
- **容器/namespace 规则**：容器内 PID 1 与宿主 PID 1 是不同对象；同一进程的 `/proc` 路径、cgroup、ns inode 要标注宿主或容器视角，不把容器内 `ps` 结果外推到宿主。
- **证据冲突**：`ps`、`/proc`、systemd、journal、ss 之间不一致时，降级为「不确定」，列出矛盾与优先复核顺序；绝不选择最有利的一条掩盖冲突。
- **控制前置**：G7 必须再次确认身份、关键角色、所属父链、unit/cgroup 与对管理面的影响；任何「按名处理」「批量处理」直接归入 L4 提案。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

| 级别 | 本技能动作示例 | 规则 |
|---|---|---|
| L0 | `/proc`、`ps`、`ss`、`lsof`、`systemctl show`、`journalctl` 只读取证与报告生成 | 默认且唯一自动路径；保持系统状态不变 |
| L1 | 仅 common 可接受的低影响、可逆、非信号的单项配置调整（含原值与立即回滚）；**进程控制本身不列为 L1** | 五要素变更单 + 人工授权 |
| L2 | 单个已核验非关键 PID 的 `SIGTERM`/`SIGSTOP`/`SIGCONT`；单个进程 `renice`、`ionice`、affinity；单个非关键服务的受控重启（service-manager 主导） | 三道闸门 + 变更窗口；先保留原值 |
| L3 | 单个已核验非关键 PID 的 `SIGKILL`；持久 cgroup/unit 资源限额、`oom_score_adj`；有界 `ptrace`/`strace`/`perf`/eBPF 跟踪 | 三道闸门 + 备份/快照 + 可取消回滚；明确数据丢失风险 |
| L4 | 关键系统进程（PID 1、systemd、dbus、sshd、networkd、systemd-logind、容器运行时等）；按名 `killall`/`pkill` 或批量；全局内核/OOM/命名空间设置；重启、驱动/固件、全局压力注入；批量不可逆操作 | 二次确认 + 带外控制台 + 可验证快照/外部备份 + 可取消延时回滚 + 复验 |

**三道闸门**（沿用 `ops-change-safety`）：**核对校验 → 危险操作确认（先出变更单） → 人工最后授权**。任何 L1–L4 动作都要由用户给出明确变更目标和授权；本技能不得自动执行进程信号、优先级/亲和性、cgroup/unit 限额、跟踪、内核参数或批量处理。

**高危确认**：L4 必须具备带外控制台/独立联网路径，冻结或可验证 VM 快照与外部备份，给出恢复耗时与停止条件，进行二次确认，并使用可取消延时回滚。关键进程的识别不确定时按 L4 处理。`killall -9 node` 属于按名批量处理禁区；`kill -9 1` 属于高风险，直接停止自动判断。

**不可逆边界**：`SIGTERM`/`SIGKILL` 没有内存状态在线回滚路径；服务重启仅恢复已定义的持久状态。报告中必须明确哪些状态可能丢失，不能把「可以重启」写成「可以回滚」。`SIGSTOP` 用 `SIGCONT` 恢复，但恢复前仍要确认 PID 与 starttime 未变化。

---

## 6. 远程防断连与变更顺序

- 本技能多数场景为本地只读；任何可能影响 `sshd`、`systemd`、`systemd-networkd`、`systemd-logind`、容器运行时或远程代理的操作，先检查它是否为管理面依赖；影响管理面时转为带外控制台。
- 不依赖目标进程自身或目标会话执行恢复：使用独立会话、带外控制台或宿主机控制台；为可能失联的命令准备可取消延时回滚任务，记录任务归属和触发时间。
- 证据先行：先完成 G0–G8 基线取证，再进行身份复核与变更提案；变更后在同一时间窗观测并复验。
- 变更顺序固定：
  1. 取证基线（报告先行） → 2. 目标身份复核（PID + starttime + comm + UID） → 3. 五要素变更单 → 4. 用户人工最后授权 → 5. 备份/快照 → 6. 只处理单目标 → 7. 同一窗口观测 → 8. 复验 → 9. 清理或回滚。
- 未获授权时只输出报告和控制提案；不执行信号、优先级、unit、cgroup、内核或批量操作。
- VM 快照应是可验证的恢复点，不能只看截图；带外控制台、可取消延时回滚任务、独立会话至少准备其中可用的组合，并在报告中写明实际可用性。

---

## 7. 备份、回滚与复验

- 备份根建议：`/var/backups/ops-linux-process-manager/<UTC>-<ID>/`（权限不足时由用户指定目录；两者都不可用时记「无权限」并停止任何 >L0 动作）。目录建议 `0700`，文件 `0600`。
- 备份内容：目标 `PID + starttime + comm + UID + PPID`、cgroup/unit/namespace 归属、原 `nice`/`ionice`/affinity/`oom_score_adj`、相关 unit 设置或 drop-in、资源基线、相关监听 socket/fd 摘要、操作日志与证据索引。快照不使用敏感明文。
- 回滚映射：
  - `SIGSTOP` → `SIGCONT`；`renice`、affinity、`oom_score_adj` → 写回原值；
  - unit/cgroup 配置 → 用已备份内容恢复并 `systemctl daemon-reload`（服务级操作由 `ops-linux-service-manager` 接管）；
  - `SIGTERM`/`SIGKILL` → **没有内存在线回滚**，报告中明确状态丢失和不可逆边界；仅在存在已定义服务时考虑重启，按二次确认处理。
- 复验：在同一时间窗和采样口径下至少 **3 个样本**；确认 PID 与 starttime 一致、目标状态符合变更意图、资源/等待/错误指标改善、未引入新 OOM/系统错误、父链/子进程/cgroup 归属仍符合预期。失败或出现副作用时立即按回滚方案恢复并记录。
- 任何 >L0 动作在备份或快照不可用时停止；不得用「先做了再说」替代恢复点。

---

## 8. 报告与变更提案

交付报告名：`process-manager-<TAG>-<YYYY-MM-DD>.md`。

建议固定节：

1. **结论卡**：方向 A–H、总状态、已验证、未验证、下一步；
2. **目标身份**：PID/PPID、starttime、UID、comm、父链、子进程、exe/cwd 及脱敏标记；
3. **采样与预算**：G0–G8 时间、探针数、样本数、输出截断、超时；
4. **分组结果**：每组状态、关键证据、无权限/工具缺失/不适用原因；
5. **资源与归属**：线程、CPU/RSS/PSS、cgroup/unit、容器/namespace、fd/socket；
6. **生命周期**：僵尸/孤儿/父链断点、等待、OOM、退出或重启线索；
7. **交叉验证与冲突**：至少两个独立证据、冲突项和不确定原因；
8. **风险与控制提案**：L0 结论；若有 >L0 提案则列五要素、关键进程判别、回滚/不可逆边界；
9. **未检查与盲区**：剩余预算、权限、工具、数据窗口；
10. **证据索引**：每条证据的来源组、命令、窗口与截断信息。

**五要素变更单**（由 `ops-change-safety` 定稿）：目标对象（身份锚 + 所属 unit/cgroup）、动作与级别、影响/风险、备份与回滚、复验标准与停止条件。没有人工最后授权时，报告停在「待确认」。

---

## 9. 常见误判

1. `ps` 的 `%CPU` 是进程生命周期平均口径，不等于当前瞬时 CPU；需多采样或读完 `/proc/PID/stat` 增量后再判定。
2. 单次 `top`/`ps` 快照不足以证明持续热点；至少 3 个样本，并记录窗口与间隔。
3. `comm` 仅有 15 字节且可被改写；进程身份需 `PID + starttime + UID`，避免 PID 复用误判。
4. 高 RSS 不等于高 PSS 或内存泄漏；共享页、缓存、`smaps_rollup` 和增长趋势需交叉。
5. 线程数量多不等于性能异常；需结合状态、CPU、等待原因和用途判断。
6. 单个进程高 CPU 不等于单因；要同时看核数、cgroup/unit 限额、I/O、PSI 与系统总量。
7. D 状态不等于磁盘问题；NFS、FUSE、设备或内核等待同样可能出现 D 状态，需查 `wchan`、挂载和日志。
8. 僵尸（Z）占用 CPU/内存的结论不成立；Z 已退出，问题是父进程未回收，应查 PPID 和父进程状态。
9. 父进程消失不等于 PPID=1；systemd 用户实例或 subreaper 可能收养，需核对父链和归属。
10. 孤儿不必然是异常；正常 daemon 收养和控制面退出要结合 unit/cgroup/PPID 区分。
11. 容器内 PID 1 与宿主 PID 1 混合；要用 PID namespace、`/proc/PID/cgroup` 和宿主映射区分。
12. 只看 systemd unit 名称不看 cgroup；同一 unit 可能有多个进程，MainPID 只是主进程。
13. `ss` 未显示 PID 不等于端口无主；可能是权限、命名空间或非监听状态。
14. `/proc/PID/fd` 的 socket 归属不可读或 inode 未匹配时，不可据此推断占用者；要用 `ss` 与 inode 交叉。
15. 已删除文件句柄不等于异常；清理文件句柄要经授权，且不把 kill 作为释放手段。
16. `/proc/PID/exe` 指向 `(deleted)` 不等同于恶意；可能是升级后仍运行的旧 inode。
17. 服务重启或进程退出后仍沿用旧 PID 判断存活；必须重查 PID/starttime/cgroup。
18. OOM score 高不等于该进程是根因；它可能只是受害者，需查 cgroup 限额、分配者与内核事件。
19. `SIGKILL` 尚无在线回滚路径；服务重启、数据/内存状态丢失代价必须在变更单写明。
20. `killall`/`pkill` 按名批量处理容易误杀同名或特权进程；列为 L4 并走高危确认。
21. 无权限读取 `/proc/PID/*` 不等于字段为空；应记「无权限」，不应按正常继续推断。
22. `ps` 输出完整命令行并非更准确；命令行可能含密钥，且环境暴露面大；只读必要字段并脱敏。
23. pidfile 中的 PID 不等于当前进程；pidfile 可能陈旧，需 PID+starttime+comm+UID 复核。
24. 时间窗口不一致会造成进程、日志和 OOM 错关联；统一时区、时间戳和采样窗口后再下结论。

**共 24 条**。不得只凭一条误判方向下结论；遇到不掌握的证据，按未检查/不确定标记。

---

## 10. Ubuntu 24.04.3 Server 基线

- 首批验证平台：Ubuntu 24.04.3 Server（`ubuntu-24.04.3-live-server-amd64.iso`），使用 procfs、systemd、cgroup v2、常规 procps/iproute2 工具链。
- 默认以无特权用户执行 G0–G8；需要读取其它用户进程时，权限不足是预期结果，写「无权限」，不自动提权；仅在用户批准后使用带外控制台/受控测试账户验证权限差异。
- 不依赖交互式 `top`、`watch`、`tail -f`、全量 PID 遍历或无限 `lsof`；所有命令带 `timeout` 和行数上限。
- 容器：容器内 PID 1、`/proc` 挂载与 namespace 仅代表容器视角；需要同时记录宿主 cgroup/namespace 线索，不能把容器内 `ps` 计数当作宿主总数。
- 日志：`journalctl` 是否可读取决于权限和系统配置；`dmesg` 受 `kernel.dmesg_restrict` 影响。空输出时按无权限或未配置处理，不直接写「没有错误」。
- 其它 Linux 发行版（Debian、Rocky、RHEL 等）列为后续验证；不要假设 systemd、cgroup v2、工具路径或字段一致。
- `/proc/$PID/stat` 字段解析要处理 `comm` 中括号与空格；涉及 `/proc/$PID/environ`、`mem`、`/etc/shadow`、私钥、完整 SSH/sudoers/history 的内容不读取。
- Server 范围：目标是 Linux Server 进程和资源；不要套用 Windows 的 `Get-Process`/CIM 字段到 Linux。

---

## 11. 与其他技能的衔接

- `ops-linux-perf-triage`：CPU、内存/swap、I/O、load 和进程卡顿性能分层；当问题是「为什么慢」而不是「这个进程是谁/怎么控制」时，先走性能揪凶，回到本技能做进程身份和归属确认。
- `ops-linux-quick-triage`：30 秒 5 组快检；发现 OOM、进程异常、systemd failed 后转入本技能做专用诊断。本技能不回写快速巡检的固定结构。
- `ops-linux-host-triage`：14 维总览中的 D3 进程资源、D4 监听、D6 OOM；主机体检需要进程深挖时转本技能，完成后再回到主机体检继续其它维度。
- `ops-linux-service-manager`：unit、drop-in、journal、启动耗时、服务失败循环与服务变更由服务管理技能负责；本技能发现目标属于某个 unit 时，提出服务层面转交，不直接重写 unit。
- `ops-linux-net-rescue`：监听、域名、路由、DNS 和 SSH 防护由网络急救负责；本技能只把 socket/fd 和进程 PID 关联到网络对象，不修改网络配置。
- `ops-linux-disk-clean`：容量/inode、已删除句柄和日志缓存清理由磁盘清理负责；本技能只记录 `lsof +L1` 线索，不用 kill 释放磁盘空间。
- `ops-win-process-manager`：Windows 平台同类技能的参考；不要复用 Windows 命令或字段作为 Linux 证据。
- `ops-change-safety`：任何 L1–L4 动作都使用其五要素变更单、三道闸门与回滚模板；本技能不另造授权体系。
- `ops-incident-report`：正式事件复盘采用事件报告结构；本技能报告提供进程证据、时间线和未验证项。
- `ops-bug-triage`：发现本技能命令、平台适配或报告格式缺陷时按预设反馈流程记录；不在进程现场顺手改技能。
- `ops-tool-selfcheck`：工具缺失或平台判定异常时，先做工具自检；不凭猜测选择命令路径。

---

## 12. 测试摘要与引用

- **独立测试矩阵**：`docs/linux-process-manager-test-matrix.md`（T01–T12），覆盖 Ubuntu 24.04.3 Server 上的干净基线、父子链/陈旧 pidfile/僵尸/孤儿、CPU/线程、systemd/cgroup/容器归属、fd/socket、D 等待/OOM、权限、工具缺失、预算截断、24 条误判交叉验证、L1–L4 门禁/备份/回滚/复验。
- **当前状态**：2026-12-25 L-04 已在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）隔离 VM 执行 T01–T12 只读/受控夹具批次（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pre-linux-process-manager` 不存在，偏差见矩阵 §8）：T01/T03–T07/T09–T12 通过（T01 环境偏差、T06 容器分支不适用、T11 合成 runner、T12 静态走查），T02 通过（限制：PID 复用未强制），T08 部分通过（仅 OOM 分支，D 状态未捕获）；整体未全量 PASS。其他发行版标后续验证。此前 45 探针快速回归仅为历史预检。
- **测试标签**：矩阵预设 `pre-linux-process-manager`；L-04 实际使用快照 `pre-stage4-sec-container-20261223T1235`（预设不存在，偏差见矩阵 §8）；测试只在批准后的隔离 VM 进行，本技能自身不自动启动 VM 或安装工具。
- **关键入口**：本技能通过 `ops-change-safety` 进入任何写操作；与 perf-triage、host-triage、quick-triage、service-manager、net-rescue、disk-clean、incident-report 的边界见第 11 节。
- **变更台账**：所有命令阈值与采样口径以本文件第 2–4 节为准；若计划日志、测试矩阵或本文件不一致，以本文件已审阅版本为准并记录到开发日志。

---

## 附：报告最小结构（可复制）

```text
# 进程诊断报告 <TAG> <YYYY-MM-DD>

## 结论卡
方向：<A–H>；总状态：<...>；已验证：...；未验证：...；下一步：...

## 目标身份
PID/PPID/starttime/UID/comm/父链/子进程/exe/cwd（敏感值脱敏）

## G0–G8 结果
| 组 | 状态 | 证据 | 限制 |
...

## 交叉验证与误判
- 支持证据：
- 反证/冲突：
- 落入的已知误判：

## 控制提案（如有）
级别：L2/L3/L4；五要素：...

## 未检查与盲区
...
```

最后更新：0.2.0-alpha.2 基线；本技能 40 份技能中的 Linux 第 7 项（common 4 / win 23 / linux 13；Windows 视图 27、Linux 视图 17、allskill 40）。

---

## 附录 B：状态与输出格式速查

### B.1 每个探针的返回记录

| 字段 | 内容 | 示例 |
|---|---|---|
| 组/探针 | G2-01、G5-03 | `G5-03` |
| 命令 | 去掉凭证后的模板 | `ss -H -tunap` |
| rc | 原始退出码 | `0`、`124`、`137` |
| 状态 | 八状态之一 | `异常`/`不确定`/`无权限` |
| 时间窗 | 采样开始与结束 | `2026-12-22T08:15:00+08:00` |
| 样本数 | 实际有效样本 | `3` |
| 截断 | stdout/stderr 是否截断 | `stdout-truncated` |
| 证据摘要 | 可复核的最小结论 | `state=Z, ppid=1234` |
| 限制 | 权限、工具、解析偏差 | `未读取 environ` |

- 记录命令时保留 `timeout`、过滤条件、行数上限；不把原始输出中的敏感字段写入证据索引。
- `rc=124` 或 `137` 一律记「超时或部分完成」，不是正常；`rc=1` 若伴随权限错误原文，记「无权限」。
- 单条命令缺少 `ss`/`lsof`/`pidstat` 时记「工具缺失」，仍可保留 `/proc` 兜底证据；不补造缺失工具的输出。
- systemd 不存在或非 cgroup v2 时，按对象写「不适用」，例如 `不适用(reason=no_systemd)`；预算耗尽时写 `未检查(reason=budget<8s)`。

### B.2 结论与证据的最低组合

| 方向 | 最低证据 | 不能只凭 |
|---|---|---|
| 僵尸 | `/proc/PID/stat` 状态 Z + PPID 与父进程状态 | 进程列表中的名字、单个 `ps` 行 |
| 孤儿 | 父链终点 + 收养者（systemd/subreaper/init）证据 | PPID=1 单独判断 |
| 资源异常 | G3 多样本 + G4 限额/宿主对照 | 单次 `%CPU`、`RSS` 高 |
| 容器归属 | `/proc/PID/cgroup` + namespace + 宿主映射 | 容器内 PID 1 或容器内 `ps` 单独 |
| socket 归属 | `/proc/PID/fd` inode + `ss` 行 | 端口扫描或仅凭 `lsof` |
| OOM 归因 | 内核 OOM 行 + cgroup 限额 + 受害者/分配者线索 | `oom_score` 高单独 |
| 控制风险 | G7 角色/父链/unit/管理面复核 + 用户授权 | 目标名称或单一 PID |

### B.3 最小变更提案模板

```text
对象：PID=<pid> starttime=<starttime> comm=<comm> uid=<uid> ppid=<ppid>
归属：unit=<unit> cgroup=<path> namespace=<pid/ns inode>
级别：L2/L3/L4
动作：<仅写用户已明确要求的单个动作>
风险：<对进程、服务、父链、管理面的影响；是否可能丢失内存状态>
备份/恢复：<备份路径或快照名称；回滚步骤；不可逆说明>
复验：<至少 3 个样本、PID/starttime 复核、预期指标与副作用观察>
人工授权：待用户确认（未确认时不执行）
```

### B.4 只读执行顺序与停止点

1. G0 先确认平台、身份、工具和权限；缺关键工具时记录「工具缺失」，继续能做的 `/proc` 取证。
2. G1 只用来建立候选；未确认用户目标前保持只读；候选超过 20 个时只保留 TopN 并说明截断。
3. G2 一旦发现 PID/starttime 不符或父链冲突，回 G7 复核；未确认身份不进入控制提案阶段。
4. G3–G6 至少形成两条独立证据；其中任一组「无权限」「超时或部分完成」时，结论不得降为正常。
5. G7 若识别到关键角色或管理面依赖，直接标为 L4 风险，停止自动判断并进入人工确认路径。
6. 剩余预算小于 8 秒，停止新探针并写 `未检查(reason=budget<8s)`；90 秒硬上限之后只汇总，不再启动命令。
7. 整个流程只产生报告和变更提案，不执行信号、优先级、亲和性、unit/cgroup、跟踪或重启。

### B.5 安全边界与敏感路径

- 只读路径：`/proc/*/stat`、`status`、`cmdline`（仅必要且脱敏）、`cgroup`、`fd`、`ns`、`limits`、`io`、`smaps_rollup`、`oom_score*`。
- 谨慎读取：`/proc/*/cmdline` 可能含口令或令牌，只保留脱敏后的字段摘要；不读取 `/proc/*/environ`、`/proc/*/mem`。
- 不读取：`/etc/shadow`、私钥、完整 SSH 配置、`sudoers` 完整内容、shell history、数据库文件、应用日志正文。
- 不自动改变：任何 `sudo`、`kill`/`pkill`/`killall`、`renice`、`taskset`、`systemctl restart/stop`、cgroup、sysctl、`ptrace`、`perf`、eBPF。
- 绝不把 `kill` 当作释放已删除文件句柄或清理僵尸的手段；句柄与僵尸的处理路径分别交磁盘清理/父进程回收评估。

### B.6 只读命令常见失败与对应状态

| 现象 | 常见原因 | 状态与下一步 |
|---|---|---|
| `/proc/PID/stat` 读不到 | 进程已退出、PID 不存在或权限不足 | 不确定/无权限；重新枚举 PID + starttime，不沿用旧身份 |
| `ss` 输出无 PID | 非本用户进程、命名空间或权限不足 | 无权限/不确定；用 socket inode 与 `/proc` 交叉，必要时补证 |
| `lsof` 不在 PATH | 最小化系统或 procps 包缺失 | 工具缺失；保留 `/proc/PID/fd` 映射，报告说明 |
| `systemctl show` 失败 | 非 systemd、dbus 不可达或权限不足 | 不适用/无权限/工具缺失；`/proc/PID/cgroup` 兜底 |
| `ps` 线程数与 `/proc` 不一致 | 采样时刻不同或线程刚退出 | 不确定；增加采样并对齐时间窗，避免把差异当异常 |
| `journalctl` 空输出 | 无权限、日志不包含该 PID 或时间窗不正确 | 无权限/未检查/不适用；记录命令与窗口，不能写「无异常」 |
| 输出被截断 | 超过 64 KiB/120 行或组上限 | 超时或部分完成；报告截断标记和剩余盲区 |
| 命令超时 | 系统繁忙、权限等待或工具阻塞 | 超时或部分完成；停止该探针，优先保留已有证据 |

### B.7 审查清单

- [ ] 报告中的每个结论都有至少一个组级状态和证据来源。
- [ ] 目标身份包含 PID、starttime、UID、comm，控制提案前再次复核。
- [ ] 未读字段/无权限/工具缺失/未检查没有被写成正常。
- [ ] 容器与宿主、systemd unit 与 cgroup、ppid 与 subreaper 已分别说明。
- [ ] 所有敏感字段已经替换为 `<redacted>` 或稳定占位符。
- [ ] >L0 提案有三道闸门、备份/快照、回滚、复验和停止条件。
- [ ] 本技能未执行任何控制动作，也未启动测试 VM。

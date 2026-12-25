---
name: ops-linux-disk-clean
description: "Linux 磁盘清理（Ubuntu 24.04.3 Server 基线）：按 G0–G8 做 L0 只读诊断——容量、inode、挂载、目录占用、大文件与活跃度、已删除句柄、日志/轮转/缓存与包、容器/卷、文件系统/配额/快照、交叉复核；总预算 90 秒、顶层探针 ≤60、输出截断上限、8 个统一状态。只读阶段不清理；清理按 L0–L4 与 C0–C3/X 候选分级过三道闸门，固定备份、回滚与复验。仅在用户点名 Linux磁盘清理.skill / LinuxDiskClean.skill / ops-linux-disk-clean，或明确遇到磁盘满、inode 耗尽、目录占用、日志缓存、容器卷占用问题时加载正文。"
---

# Linux 磁盘清理（ops-linux-disk-clean）

## 这是什么

这是一份 **Linux 磁盘空间/inode 占用的 L0 只读取证、候选分级与清理提案技能**，基线目标是 Ubuntu 24.04.3 Server 虚拟机。它回答「空间被谁占用、是数据块还是 inode、`df` 与 `du` 为什么不一致、哪些目录/文件是候选、清理后如何恢复与复验」，再决定是否进入受授权的变更。它不替代 `ops-linux-host-triage` 的全面排障，也不替代 `ops-linux-quick-triage` 的快速巡检；本技能专注磁盘占用证据与清理安全边界。

- **加载即 L0**：只读、带超时和数量上限，不需要先问「可以开始吗」。
- **结论先行**：第一段先给方向、已验证证据与未验证项；命令和原文放后面。
- **不把「没查到」写成「正常」**：空输出、权限不足、工具缺失、超时都分别标记。
- **只有 >L0 的清理才进入闸门**：删除、截断、压缩、prune、vacuum、包清理、quota/挂载/文件系统改动都必须过三道闸门；本技能不顺手执行清理。
- **先分级再建议**：候选先按数据价值/可恢复性分 C0–C3/X，再按影响面定 L1–L4；大文件不等于垃圾，旧日志也不等于可删。
- **禁用无界遍历**：不接受 `find /`、`du -a /`、无超时的 `du` 或无上限的目录枚举；所有遍历有根、有深度、有目标、有时钟、有上限。

交付物：`disk_clean-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 用 `LINUX` 或主机标签）。格式见第 8 节。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–H>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 清理提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 数据块容量不足** | 文件系统可用数据块少，写入可能失败 | G1 `df -B1 -T` 的 Avail 与 `Use%`；G2 目录占用；G3 大文件；G5/G6 热点；G7 保留块/薄池/快照 | 形成候选表；清理按 L1–L4；不先动文件系统 |
| **B. inode 耗尽** | 还有数据空间，但 inode/小文件数用尽，创建文件报 `No space left on device` | G1 `df -i -T` 的 IUse% 接近 100%；G2/G7 小文件/inode TopN；目录数量和文件数 | 定位大量小文件的目录；清理前确认文件价值；inode 释放需按文件数复验 |
| **C. `df` 与 `du` 不一致** | 空间看起来被「看不见的东西」占着 | G1 与 G2/G4；G4 `lsof +L1`；G7 快照/薄池/配额/保留块；G8 复核 | 先区分已删除打开文件、快照/extent、挂载遮蔽、sparse/hardlink、保留块；不凭单次差值下结论 |
| **D. 目录/大文件热点** | 某个目录或大文件是主要占用者 | G2 TopN（深度 1，Top5 再深一级）；G3 Top30（>100M，mtime 7/30/90 天分桶）；G8 复核 | 按 C0–C3/X 评价；删除建议必须精确到路径，不以“大”作为唯一理由 |
| **E. 日志/缓存/包** | journal、旧日志/logrotate 轮转、apt/snap 缓存占用大 | G5 `journalctl --disk-usage`、日志/缓存 du、logrotate 配置/定时器/状态、snap 列表、apt/dpkg 日志尾部；G1 inode | 安全候选可到 C0/C1；审计/事故证据 C2/C3；vacuum/clean/autoremove/改 logrotate 配置仍按 L2–L4 |
| **F. 容器/镜像/卷** | Docker/Podman 的镜像层、停止容器、卷、overlay 占空间 | G6 `system df -v`、`ps -a`、`images`、`volume ls`；G1/G2 宿主存储 | 镜像可重建 C1；卷/绑定挂载 C2/C3；不手动删 `/var/lib/docker`，不自动 prune |
| **G. 文件系统/卷/配额** | 不是普通文件占满，而是快照、薄池、配额、只读或 I/O 异常 | G7 `stat -f`、btrfs/LVM/quota；G1 `findmnt` 的 `ro`/挂载选项；G8 内核错误 | 文件系统/卷操作 L4；先停手与备选恢复；容量数字与文件系统语义要交叉核对 |
| **H. 证据不足/未定因** | 关键组无权限、工具缺失、超时或结果冲突 | 状态表含未检查/无权限/工具缺失/超时或部分完成/不确定；只得到部分根或部分子命令 | 写清盲区与补证路径；不把空白、截断或孤证写成结论 |

**判定顺序**：先 G0（能不能查、查得全不全），再 G1（容量/inode/挂载），G2/G3 找占用，G4 查已删除句柄，G5/G6 查日志缓存与容器，G7 查 inode/文件系统/配额/快照，G8 复核时间线与差异。**单个组不足以给清理结论**；关键组缺失或部分完成时写「不确定」或「未完全验证」。

**「没有可清理项」的成立条件**：G0 工具齐全且权限足够，G1 容量与 inode 正常，G2/G3 在白名单根内完整遍历，G4 完整检查（root 或明确权限边界），G5/G6 对存在的对象完成检查，G7 无快照/薄池/配额异常，G8 复核一致；任何「不适用」都要附带对象确实不存在的理由。少一项就只能写「未发现候选」而非「没有占用」。

---

## 2. L0 纪律、8 个状态、预算与截断

### 2.1 统一状态（每个子项和每个组都要标）

| 状态 | 什么时候写 | 触发示例（Ubuntu 24.04.3 Server） | 报告处理 |
|---|---|---|---|
| **正常** | 命令真实执行、退出码符合预期、输出完整，且完整检查后未发现异常或候选风险 | 完整 du/find 后目录小于阈值；`df -i` 正常；root 下 `lsof +L1` 无命中 | 附覆盖范围与上限；阴性结论必须说明「完整执行」 |
| **异常** | 命令真实执行并证明风险：容量/inode 耗尽、确认的已删除句柄占用、只读或 I/O 错误、可解释的 `df`–`du` 差异、事实确认的候选 | `df -B1` Avail 极低；`df -i` IUse% 100%；测试挂载只读；`lsof +L1` 指向已删除大文件 | 写证据、影响面、候选 C/L 级；不自动清理 |
| **不确定** | 命令执行了，但证据矛盾、对象身份/范围不清，或只能证明「部分未发现」 | `df` 与 `du` 差值无句柄/快照证据；btrfs 共享 extent；只能看到部分进程/路径 | 写「补证什么」；不把不确定写成正常或异常 |
| **未检查** | 因预算不足、剩余时间少于 8 秒、目标未提供、前置组中止，或组尚未启动而跳过 | 90 秒用完未跑 G8；未给出 `TARGET_ROOT` 时跳过 G2/G3 的深扫；预算模拟下 G6 未运行 | 写「未检查 + 原因」；保留占位，不能留空白 |
| **无权限** | 命令因 `Permission denied`、`Operation not permitted`、需要 root、docker.sock 权限或 journal ACL 受限而失败 | 非 root 的 `/var/log` 子目录、其他用户进程句柄、docker socket、LVM/quota 查询 | 记录缺的权限与盲区；不自动 `sudo` 代为提权 |
| **不适用** | 对象/特性在该主机本来不存在、没有启用或未被使用 | 无 btrfs、无 snap、无容器运行时、无独立挂载、未启用配额、目标挂载为 ext4 且无快照 | 写「不适用 + 原因」；不算故障，不能借此掩盖工具缺失 |
| **工具缺失** | 对象存在，但所需工具不在 PATH、被沙箱限制或运行时 CLI 不存在 | 有 btrfs 挂载但 `btrfs` 缺失；有 LVM 但 `lvs` 缺失；需要 docker 检查却无 CLI；`lsof` 不在 PATH | 写缺的工具与受影响字段；不用猜测数值 |
| **超时或部分完成** | 任何命令超时、组超时、输出/候选被截断，或只完成组内部分路径/子命令 | `du`/`find` 被杀；命中 120 行/64 KiB 上限；只扫了第一个根目录 | 写明截断点、已覆盖根与未覆盖根；不宣布「没有其它候选」 |

判定规则：

- **先判对象是否存在，再判工具/结果**：对象不存在记「不适用」；对象存在但工具缺失记「工具缺失」；工具存在且命令真实失败才记「异常」或「不确定」。例如没有 btrfs 挂载，不能因为 `btrfs` 不在 PATH 就写「工具缺失」；存在 btrfs 挂载且工具缺失，才写「工具缺失」。
- **组状态只由子项状态按规则汇总，组级退出码（RC）不得单独作为结论**：一个组内同时出现多种状态时，按 `异常 > 无权限/工具缺失/超时或部分完成/未检查 > 不确定 > 正常` 取主状态，并在明细里保留全部子项状态与原因；只有全部必需子项真实执行、输出完整且结论一致，组才可写「正常」。
- **管道不传递真实 RC**：`cmd | head` 的退出码通常只反映 `head`；不可据此断言原命令成功。runner 对每条子命令分别记录 `rc`、stdout/stderr 是否截断、是否超时、耗时；必要时用 `set -o pipefail` 或 `PIPESTATUS`。`rc=0` 且空输出/截断/权限错误，不可写「正常」。
- **退出码分类**：`timeout` 的 124/137 归「超时或部分完成」；命令缺失 127 归「工具缺失」；126/权限拒绝归「无权限」；其他非零先看 stderr、路径是否存在和运行身份，再归「异常」或「不确定」，不单凭数字定因。
- **未检查/不适用必须有可见占位**：每个未运行组或子项都要写 `未检查(reason=budget<8s>)`、`未检查(reason=no_target_root)`、`不适用(reason=no_btrfs)` 等；不得留空白，也不得用「未见异常」代替未知。
- **只读边界**：本技能在 L0 只运行查询、读取、统计与有界解析；不执行 `rm`、`truncate`、`unlink`、`find -delete`、`du` 写操作、`journalctl --vacuum-*`/`--rotate`/`--flush`、`apt-get clean/autoremove/purge`、`snap remove`、`docker system prune`/`volume rm`、`btrfs balance/defrag/subvolume delete`、`lvm` 写入、`mount/umount`、`fstrim`、`drop_caches` 或任何 quota/logrotate/挂载配置修改。报告是唯一落盘产物。

### 2.2 预算与上限

| 范围 | 上限 | 到达上限时 |
|---|---|---|
| 整轮 L0 | **90 秒**；顶层探针 **≤ 60 条** | 剩余时间不足 8 秒时不再启动新组；未跑组/子项记「未检查」 |
| G0 环境与工具 | **5 秒** | 记超时或部分完成；核心组继续时只跑最小命令 |
| G1 容量、inode 与挂载 | **8 秒** | 保留已有输出，截断处标「超时或部分完成」 |
| G2 目录占用 | **16 秒** | 每根最多 12 行、合计 Top30；只对 Top5 再深一级 |
| G3 大文件与活跃度 | **12 秒** | 最多 6 个显式根、每根 2 秒；最多收集 200 条，最终 Top30 |
| G4 已删除但被占用 | **6 秒** | `lsof` 最多 Top30；超时或权限不足写状态 |
| G5 日志、缓存与包 | **12 秒** | 每个目录 Top20；日志轮转只读；不 vacuum、不 clean |
| G6 容器/镜像/卷 | **10 秒** | 每个子命令 Top20；不全量 inspect、不 prune |
| G7 inode/文件系统/卷/配额 | **8 秒** | 每根 Top20；btrfs/LVM/quota 只读报告 |
| G8 交叉复核与时间线 | **5 秒** | 只保留已执行的部分，不再追加全局枚举 |
| 单条命令 stdout | **64 KiB 或 120 行**，任一先到即截断 | 标截断；保留错误摘要与关键行 |
| 单条命令 stderr | **16 KiB 或 40 行** | 标截断 |
| 单组输出（原样证据） | **256 KiB** | 超限即截断，只保留头尾与关键行索引 |
| 原始证据总量 | **1 MiB** | 超限时先保留每组摘要与关键行，原文移入本地归档 |
| 最终报告 | **32 KiB 或 300 行**以内 | 超限用表格汇总；命令原文放附录或本地证据文件 |

执行纪律：

- **统一 runner**：每条命令的真实调用为 `timeout <秒>s bash -c '<命令>'`（或等价进程级超时）；runner 记录退出码、墙钟耗时、stdout/stderr 是否截断、是否超时、覆盖根与遗漏根。命令中的 `timeout` 是上限；管道里的 `head` 只是辅助上限，不替代状态记录。
- **明确作用域**：`TARGET_ROOT` 默认为 `/`；G2–G4 只扫描显式目标路径和最多 5 个显式附加路径（最多 6 个根）；不接受「全盘都看看」这种无界指令。`/` 与它的子目录不能同时作为独立根重复计数。
- **禁止无界遍历**：禁止无 `-x`、无深度上限、无超时的 `du`；禁止 `du -a /`、`find /`、`ls -R /`、`grep -r /`、无过滤的 `find / -type f`、`lsof +D`、全量 `docker inspect`、全量 `/proc/*/fd` 遍历、无上限的 `du --max-depth=1 /` 递归。`du --max-depth=1` 仍会递归计算子目录总量，必须有单文件系统、明确根、超时和输出上限；这不是「无界扫描」的许可。
- **`find` 约束**：只允许显式白名单根、`-xdev`、`-maxdepth 6`、类型/大小过滤和超时；L0 不使用 `-L` 跟随符号链接、不使用 `-delete`、不使用 `-exec`/`-execdir`。不得读取文件内容用于占用判断（G3 只取元数据）；禁止读取 `/etc/shadow`、私钥、`Environment` 值；文件名/路径中的敏感信息先脱敏。
- **不用 `sudo` 代替权限判断**：当前用户无权限时记「无权限」；需要 root 才能看清的字段写入盲区并给出补证路径，后续在变更单中说明，不在本轮提权。
- **不把写盘当 L0**：报告是唯一允许的落盘产物；备份、回滚脚本、测试镜像、变更后在 `>L0` 按变更单执行。

---

## 3. G0–G8 只读取证组

**通用约定**：以下所有命令均为 L0；`TARGET_ROOT` 由用户给出或明确默认 `/`；`SCAN_ROOTS` 为最多 6 个显式根。G2 的白名单有 8 个候选根（`/`、`/var`、`/home`、`/tmp`、`/opt`、`/srv`、`/usr`、`/boot`），但实际选择不重叠的最多 **6** 个；G2–G4 的根总数上限统一为 6，不能把 8 个白名单候选当成 8 个实际扫描根。每个组先记组状态，再决定是否用剩余预算继续下一组。命令是取证上限的示例，runner 必须记录真实状态与截断，不依赖 `head` 的 RC。

### G0 环境与工具（5 秒）

```bash
timeout 5s bash -c '
id
uname -sr
. /etc/os-release 2>/dev/null && printf "%s\n" "$PRETTY_NAME"
systemd-detect-virt 2>/dev/null || true
if [ -d /run/systemd/system ]; then printf "SYSTEMD=yes\n"; else printf "SYSTEMD=no (systemd-only probes not applicable)\n"; fi
date -Ins
printf "PWD=%s\n" "$PWD"
printf "BOOT_ID=%s\n" "$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)"
for c in df du find stat findmnt lsblk lsof journalctl timeout docker podman btrfs lvs vgs dmsetup quota xfs_quota snap dpkg-query apt-get logrotate systemctl; do
  command -v "$c" >/dev/null 2>&1 || printf "MISSING %s\n" "$c"
done
' 2>&1 | head -n 40
```

判读：记录 root/非 root、容器/VM、时钟、PATH 缺失项；缺失项在后续组按对象是否存在决定「不适用」或「工具缺失」。最多 40 行。

### G1 容量、inode 与挂载（8 秒）

```bash
timeout 8s bash -c '
echo "== capacity =="; df -B1 -T 2>&1 | head -n 120
echo "== inode =="; df -i -T 2>&1 | head -n 120
echo "== block =="; lsblk -o NAME,SIZE,FSTYPE,TYPE,MOUNTPOINTS,ROTA 2>&1 | head -n 80
echo "== mounts =="; findmnt -rn -o TARGET,SOURCE,FSTYPE,OPTIONS,PROPAGATION 2>&1 | head -n 120
' 2>&1 | head -n 240
```

判读：同时看数据块 `Avail` 与 inode `IUse%`，记录只读（`ro`）、保留块、overlay/squashfs、btrfs/LVM、独立挂载与目标挂载。不要把 Merged/overlay 的 `df` 当成底层卷的完整证据。

### G2 目录占用（16 秒）

```bash
timeout 16s bash -c '
if [ -n "${TARGET_ROOT:-}" ]; then roots=("$TARGET_ROOT"); else roots=("/"); fi
if [ -n "${EXTRA_ROOTS:-}" ]; then
  IFS=":" read -r -a extra <<< "$EXTRA_ROOTS"
  roots+=("${extra[@]}")
fi
for root in "${roots[@]:0:6}"; do
  [ -d "$root" ] || { printf "SKIP=%s\n" "$root"; continue; }
  printf "== %s ==\n" "$root"
  timeout 2s du -x -B1 --max-depth=1 "$root" 2>&1 | sort -nr | head -n 12
done
' 2>&1 | head -n 120
```

判读：每根 Top12、合计取 Top30；只对 Top5 候选在剩余预算内再做一级 `du -x -B1 --max-depth=1`（总深度不超过 2，候选不超过 5 个，根总数仍受最多 6 个限制）。`du` 仍递归计算子目录，必须保留 2 秒超时、`-x` 和输出上限。白名单根：`/`、`/var`、`/home`、`/tmp`、`/opt`、`/srv`、`/usr`、`/boot`；`/` 与其子目录不得同时计入。显式跳过伪文件系统与独立挂载，并在报告里写「未检查」。保留 `du` 的权限错误与超时状态。

### G3 大文件与活跃度（12 秒）

```bash
timeout 12s bash -c '
if [ "${#SCAN_ROOTS[@]}" -gt 0 ]; then roots=("${SCAN_ROOTS[@]:0:6}"); else roots=("${TARGET_ROOT:-/}"); fi
for root in "${roots[@]}"; do
  [ -d "$root" ] || { printf "SKIP=%s\n" "$root"; continue; }
  printf "== %s ==\n" "$root"
  timeout 2s find "$root" -xdev -maxdepth 6 -type f -size +100M \
    -printf "%s\t%TY-%Tm-%Td\t%p\n" 2>&1 | head -n 200
done
' 2>&1 | head -n 240
```

判读：最多 6 个显式根，每根 2 秒；先收集最多 200 条元数据，再按实际分配大小排序取 Top30；mtime 按 7/30/90 天分桶。只取大小、时间、路径元数据，不读文件内容；`-xdev` 不跨挂载，`-maxdepth 6` 不无界，不跟随符号链接。权限错误和截断必须显式保留。

### G4 已删除但被占用（6 秒）

```bash
timeout 6s bash -c '
timeout 5s lsof -nP +L1 2>&1 | head -n 31
' 2>&1 | head -n 80
```

判读：只取 FD/TYPE/SIZE/NAME 等有界字段，最多 Top30；与 G1/G2 的 `df` 与 `du` 差值交叉核对。非 root 时只能看到当前用户可访问的进程：缺输出不等于没有隐藏空间，应写「无权限」或「不确定」。`lsof` 缺失时记「工具缺失」，不用无界 `/proc/*/fd` 遍历替代。不要 kill 进程来「释放空间」；那属于 >L0 且可能造成数据丢失。

### G5 日志、缓存与包状态（12 秒）

```bash
timeout 12s bash -c '
if [ -d /run/systemd/system ] && command -v journalctl >/dev/null 2>&1; then
  echo "== journal =="; journalctl --disk-usage 2>&1 | head -n 5
  journalctl --list-boots 2>&1 | head -n 30
else printf "== journal ==\nNOT_SYSTEMD or journalctl missing (inspect /var/log; not applicable)\n"; fi
echo "== logs-and-cache =="
for p in /var/log /var/cache /var/cache/apt/archives /var/lib/apt/lists /var/lib/snapd; do
  if [ -e "$p" ]; then
    printf "== %s ==\n" "$p"
    timeout 2s du -x -B1 --max-depth=1 "$p" 2>&1 | sort -nr | head -n 20
  fi
done
echo "== snap =="; command -v snap >/dev/null 2>&1 && snap list --all 2>&1 | head -n 40
echo "== apt-dpkg-tail =="; tail -n 20 /var/log/apt/history.log /var/log/dpkg.log 2>&1
echo "== logrotate-config =="
for p in /etc/logrotate.conf /etc/logrotate.d; do
  if [ -e "$p" ]; then ls -ld "$p" 2>&1 | head -n 3; else printf "ABSENT %s\n" "$p"; fi
done
[ -d /etc/logrotate.d ] && ls -1 /etc/logrotate.d 2>&1 | head -n 40
if command -v logrotate >/dev/null 2>&1; then
  if [ -e /etc/logrotate.conf ]; then
    timeout 3s logrotate --debug /etc/logrotate.conf 2>&1 | head -n 60
  else printf "ABSENT /etc/logrotate.conf\n"; fi
else printf "MISSING logrotate (config may still exist)\n"; fi
echo "== logrotate-timer =="
if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
  timeout 2s systemctl list-timers --all --no-pager 2>&1 | grep -E "NEXT|LEFT|logrotate" | head -n 20
  if systemctl cat logrotate.timer >/dev/null 2>&1; then
    timeout 2s systemctl show logrotate.timer -p LoadState -p ActiveState -p SubState -p UnitFileState -p LastTriggerUSec -p NextElapseUSecRealtime 2>&1 | head -n 20
  else printf "ABSENT logrotate.timer (check cron or other scheduler)\n"; fi
else printf "systemctl unavailable or not systemd (check cron or other scheduler)\n"; fi
for p in /etc/cron.daily/logrotate /etc/cron.d/logrotate; do
  [ -e "$p" ] && { printf "== %s ==\n" "$p"; ls -l "$p" 2>&1 | head -n 2; }
done
echo "== logrotate-status =="
for p in /var/lib/logrotate/status /var/lib/logrotate/logrotate.status /var/lib/logrotate.status; do
  [ -e "$p" ] || continue
  if [ -r "$p" ]; then printf "== %s ==\n" "$p"; tail -n 30 "$p" 2>&1; else printf "UNREADABLE %s\n" "$p"; fi
done
' 2>&1 | head -n 240
```

判读：`journalctl --disk-usage` 与 `/var/log` 不是同一对象；区分 journald 持久/易失、当前/旧启动、压缩/日志。**G5 只读查看 logrotate 配置、状态和 timer，不执行 `logrotate -f`、不删除 status/旧日志、不修改配置**：`logrotate --debug` 只解析 `/etc/logrotate.conf` 与 `/etc/logrotate.d/*`，展示的是“将要如何轮转”，不是已发生轮转；`/var/lib/logrotate/status`（或 `logrotate.status`、`/var/lib/logrotate.status`）只作上次轮转时间和状态线索。timer 可能是 `logrotate.timer`，也可能由 cron（如 `/etc/cron.daily/logrotate`）触发；没有系统 timer 不等于没有轮转，有 timer 也不等于上次成功，必须结合 LastTriggerUSec、NextElapseUSecRealtime、状态文件和时间。配置/状态缺失、无权限、timer 不存在、工具缺失分别记「不适用/无权限/未检查/工具缺失」，不得笼统写成“日志轮转异常”。不要执行 `journalctl --vacuum-*`、`--rotate`、`--flush`、`apt-get clean`、`autoremove`、`snap remove`；snap 不存在记「不适用」，对象存在但工具缺失记「工具缺失」。结果只作候选与证据，日志内容和配置中的敏感路径先脱敏。发行版可能用不同包管理器/缓存路径和轮转调度，见第 10 节边界。

### G6 容器/镜像/卷（10 秒）

```bash
timeout 10s bash -c '
for rt in docker podman; do
  command -v "$rt" >/dev/null 2>&1 || { printf "MISSING %s\n" "$rt"; continue; }
  echo "== $rt =="
  timeout 3s "$rt" system df -v 2>&1 | head -n 60
  timeout 2s "$rt" ps -a --no-trunc 2>&1 | head -n 21
  timeout 2s "$rt" images --no-trunc 2>&1 | head -n 21
  timeout 2s "$rt" volume ls 2>&1 | head -n 21
done
' 2>&1 | head -n 200
```

判读：有运行时才检查；无运行时/无 socket 记「不适用」或「无权限/工具缺失」，不把两者混同。记录镜像 ID/digest、容器状态、卷名与挂载、项目标签；`system df -v` 的「可回收」是估算，共享层/活跃容器会使实际回收量更小。不执行 `prune`、`volume rm`、`image rm`、不手动删除 `/var/lib/docker/overlay2`，不读取容器内文件；卷默认 C2/C3，绑定挂载需按宿主路径重新评估。

### G7 inode/文件系统/卷/配额（8 秒）

```bash
timeout 8s bash -c '
echo "== inode =="; df -i -T 2>&1 | head -n 80
echo "== stat =="; stat -f -c "type=%T blocks=%b free=%f avail=%a files=%c ffree=%d" "${TARGET_ROOT:-/}" 2>&1
echo "== inode-roots =="
roots=("/var" "/home" "/tmp" "/opt" "/srv" "/boot")
for root in "${roots[@]}"; do
  [ -d "$root" ] || continue
  timeout 2s du -x --inodes --max-depth=1 "$root" 2>&1 | sort -nr | head -n 20
done
echo "== btrfs =="
command -v btrfs >/dev/null 2>&1 && for m in $(findmnt -rn -t btrfs -o TARGET 2>/dev/null | head -n 6); do
  timeout 2s btrfs filesystem df "$m" 2>&1 | head -n 20
  timeout 2s btrfs subvolume list "$m" 2>&1 | head -n 20
done
echo "== lvm =="
command -v lvs >/dev/null 2>&1 && timeout 2s lvs -o lv_name,vg_name,lv_size,lv_layout,data_percent,metadata_percent 2>&1 | head -n 40
echo "== quota =="
command -v quota >/dev/null 2>&1 && timeout 2s quota -s 2>&1 | head -n 30
command -v xfs_quota >/dev/null 2>&1 && timeout 2s xfs_quota -x -c "report -h" 2>&1 | head -n 30
' 2>&1 | head -n 240
```

判读：`df -i` 与 `stat -f`、`du --inodes` 交叉核对；btrfs 有挂载才查共享 extent/snapshot；LVM 薄池看 data/metadata 百分比与 `lvs`，文件系统有空间不代表池安全；quota/xfs_quota 报 EDQUOT 不等同于物理容量耗尽。工具缺失与特性不存在分开；`btrfs`/`lvs`/`quota` 的写入、balance、resize、删除均不在 L0。

### G8 交叉复核与时间线（5 秒）

```bash
timeout 5s bash -c '
date -Ins
printf "TARGET=%s\n" "${TARGET_ROOT:-/}"
df -B1 -T "${TARGET_ROOT:-/}" 2>&1 | head -n 5
df -i -T "${TARGET_ROOT:-/}" 2>&1 | head -n 5
findmnt -T "${TARGET_ROOT:-/}" -o TARGET,SOURCE,FSTYPE,OPTIONS 2>&1
timeout 2s du -x -B1 --max-depth=0 "${TARGET_ROOT:-/}" 2>&1
printf "lsof_lines="; timeout 2s lsof -nP +L1 2>/dev/null | wc -l
if [ -d /run/systemd/system ] && command -v journalctl >/dev/null 2>&1; then
  timeout 2s journalctl -k -p err --no-pager 2>&1 | tail -n 20
else printf "journalctl unavailable or not systemd\n"; fi
uptime -s
' 2>&1 | head -n 80
```

判读：只对已选候选与目标挂载做有界重查，确认 `df`/`df -i`/`du`、挂载读写状态、`lsof +L1` 计数、内核错误与时间线一致；不要在此追加全局枚举。候选在两次读数间变化，或空间未立即回收时，记「不确定」并等待/重查，不立刻归因。

---

## 4. 判定与交叉验证

### 4.1 最低证据组合

| 结论 | 至少需要的证据 | 不能作为结论的单证 |
|---|---|---|
| 数据块容量不足 | G1 `df -B1 -T` 的 Avail/Use% + 目标挂载 + G2/G3/G5/G6 的占用来源 | 单看 `df -h`、单看一个大文件、单看 `du` 总量 |
| inode 耗尽 | G1 `df -i -T` 的 IUse% + G7 inode TopN + G2 大量小文件证据 | 只看 `df -h` 还有空间；只看某个目录文件数 |
| 已删除仍被占用 | `df` 与 `du` 差值 + root 可覆盖的 `lsof +L1` + 打开进程/路径 + 关闭后复验 | 非 root 无输出；只有空洞差值 |
| 快照/共享 extent/薄池占用 | G7 的 `btrfs subvolume list`/`filesystem df`、LVM `lvs` 数据/元数据、快照或薄池关系 | 单看 `du` 小；单看 `df` 小 |
| 配额问题 | G7 `quota`/`xfs_quota` 报告 + 报错/写入路径 + 对应文件系统 | 只看 `df` 有可用块 |
| 容器/卷占用 | G6 `system df -v` + ps/images/volume + G1/G2 存储路径 + 挂载关系 | 单看 `/var/lib/docker` 的 `du`；单看「可回收」 |
| 只读/I/O/文件系统异常 | G1 的 `ro`/挂载选项 + G8 内核错误 + 目标路径 `stat -f`/读写状态 | 单看一条 `No space left on device` |

### 4.2 交叉核对规则

1. **容量与 inode 必须同时看**：`df -B1 -T` 与 `df -i -T` 缺一不可；保留块、文件系统元数据、inode 与数据块是不同维度。Btrfs/XFS 等动态 inode 的文件系统，不能仅用 `df -i` 的百分比判断耗尽，要结合文件系统工具与写入错误。
2. **`df` 与 `du` 差异先解释再归因**：可解释来源包括已删除打开文件、保留块、挂载遮蔽/绑定挂载重复计数、sparse/hardlink、snapshot/共享 extent、薄池、配额、日志/元数据、延迟分配。没有相应证据时只能写「不确定」。
3. **挂载优先于路径**：先 `findmnt -T <路径>` 确认路径所在挂载与读写状态，再做 `df`/`du`；`du -x` 不会跨挂载，`find -xdev` 也不跨，报告必须写出覆盖的挂载与未检查的独立挂载。
4. **对象存在性与权限分开**：`lsof`、docker socket、journal、`quota` 需要权限；无权限写「无权限」，对象/特性不存在写「不适用」，工具不在 PATH 写「工具缺失」。不能用一个状态替代另外两个。
5. **容器视图要回到宿主**：容器内 `df`/`du` 与宿主命名空间可能不同；卷、绑定挂载、overlay upperdir、whiteout 需在 G6 与 G1/G2 中交叉确认；不手动删宿主 overlay 存储。
6. **先读后写**：L0 只生成证据和候选表；任何超过 L0 的动作都先过第 5–7 节的闸门，L0 的命令和报告模板不含 `rm -rf`、通配清理或「一键清理」。

---

## 5. L0–L4 风险分级与候选分级（C0–C3/X）

### 5.1 L0–L4 风险分级

| 级别 | 磁盘清理中的范围 | 执行前要求与示例 |
|---|---|---|
| **L0** | 全部只读探测、统计、候选表、报告与备份计划展示 | 不修改系统；无需变更授权；仅生成本地证据/报告。`df`、`du`、`find`、`lsof`、`journalctl` 只读、只读容器查询。 |
| **L1** | 低影响且可立即恢复的临时状态 | 仍需变更记录；示例：`sync`、`fstrim`（可能触发薄置备/SSD 空间回收与短暂性能影响）、清理**本次技能/测试明确创建且已确认无数据价值**的临时文件；不得把 `drop_caches` 当作释放磁盘空间。 |
| **L2** | 可重建的普通缓存，不承载唯一业务数据 | 三道闸门；确认重建来源；变更单写路径、重建命令和验证。示例：`apt-get clean` 清 `.deb` 缓存、明确的用户缩略图/构建缓存、已确认的 `~/.cache` 子项；不包含 `/var/lib/dpkg`、数据库、容器卷。批量/递归即升 L4。 |
| **L3** | 单对象持久数据或有成本的重建 | 完整变更单、备份或快照、影响窗口、回滚负责人；示例：超过保留期且无审计锁定的单个压缩日志、单个悬空镜像、单个停止容器（无数据卷）、单个旧 snap revision、明确的 `apt-get autoremove --purge` 包列表、修改单个 logrotate/journald 配置。 |
| **L4** | 系统级、批量、通配、不可逆或会破坏证据 | 停下确认；按 common 安全要求更严格的人工/双人确认；快照首选、带外控制台、可取消回滚。示例：`journalctl --vacuum-*`、`rm -rf`/通配批量删除、`find -delete`、`truncate` 活跃日志、`docker system prune -a --volumes`、卷删除、`btrfs subvolume delete/balance`、`lvremove`/`lvreduce`、删改系统日志策略、删 `/var/lib`/`/boot`/包数据库。 |

所有 >L0 动作先执行 `ops-change-safety` 的三道闸门：先**核对校验**（原值、范围、路径、备份/快照可用性与校验和），再做**危险操作确认**（展示精确命令、影响面与回滚步骤），最后等待**人工最后授权**；L4 额外要求停下并重新复述目标/范围/回滚，远程操作必须有带外控制台与快照。L0 不执行任何清理命令。

### 5.2 候选分级（数据价值与可恢复性）

| 级别 | 定义 | 典型对象 | 处置边界 |
|---|---|---|---|
| **C0** | 可自动重建、无唯一数据价值 | 已下载的 `.deb` 缓存、缩略图、可重新生成的构建缓存、明确的测试临时文件 | 仍需精确路径和重建来源；批量/递归即 L4 |
| **C1** | 可重建但有成本或依赖网络/工具链 | 应用程序普通缓存、部分构建产物、可重新拉取的 tags/镜像 | 保留 rebuild/来源信息；离线或受限网络时按 C2 处理 |
| **C2** | 有业务/恢复价值、备份可恢复 | 有保留要求的轮转日志、已停止容器的命名卷、旧 snap revision、备份镜像 | 备份/快照确认后再清理；需要所有者/保留策略确认 |
| **C3** | 唯一、状态型、审计或敏感数据 | 数据库、用户数据、VM 镜像、容器卷、coredump/审计/事故证据、证书与密钥、活动日志 | 不自动清理；必须快照/原生备份并人工确认；很多场景只允许 L4 |
| **X** | 禁止清理 | `/usr`、`/etc`、`/var/lib/dpkg`、活动进程仍打开的日志、系统包数据库、正在运行的容器可写层、当前 journal、挂载点本身、SSH 配置与主机密钥、根文件系统关键目录 | 永不由本技能自动删除；只能转人工评估或回滚方案；发现 X 对象时必须单独高亮 |

**候选表必须包含**：精确路径、对象类型、表观大小/实际分配块、inode 数、mtime/最近使用证据、是否被打开、所属挂载/文件系统、候选级别 C0–C3 或 X、建议动作与 L 级、可恢复方式、预计释放字节/inode、证据编号、置信度与盲区。**不得仅按「大文件」排序就给出删除建议。**

---

## 6. 变更边界、执行顺序与远程防断连

### 6.1 变更边界

- L0 只产出证据与提案。任何 `rm`、`unlink`、`truncate`、`find -delete`、`journalctl --vacuum-*`、`apt-get clean/autoremove/purge`、`snap remove`、`docker prune/rm`、`btrfs`/LVM/quota/挂载操作都必须走出本技能正文之外的三道闸门，并获得明确人工授权。
- **精确目标**：使用候选表中的精确绝对路径；禁止通配符、变量展开、空变量、相对路径、`..`、`~` 扩大范围。一次只处理一个已确认对象；批量/递归默认 L4，必须逐项清单并失败即停。
- **系统区锁死**：`/usr`、`/etc`、`/boot`、`/var/lib/dpkg`、`/var/lib/apt`、正在运行容器可写层、当前 journal、挂载点本身、SSH 配置与主机密钥、`/proc`/`/sys`/`/dev` 不可作为清理目标；发现即标 X 并停止对它的清理建议。
- **证据保护**：审计日志、事故证据、coredump、备份与快照可能正是恢复依据；删除前必须确认保留策略、所有者、法务/安全锁定。不要为了「腾空间」先删证据。

### 6.2 执行顺序（获授权后）

1. 先确认 G8 状态与候选表，复核目标路径、挂载、inode/块、占用进程和数据所有者。
2. 保存变更前展示、目标清单和备份计划；确认目标与待删除目录不在同一文件系统上，或已有可恢复快照；空间不足时停止，不「先删再备份」。
3. 执行备份/快照并做抽样验证；记录 `manifest.tsv`、校验和、四份前后读数。
4. 按 L 级执行最小对象变更（L1→L4 逐级）；同一时刻只改一个对象，出现错误立即停。
5. 短暂等待后复验 `df`/`df -i`/`du`/`findmnt`/相关进程句柄；空间延迟回收时重查，不猜测。
6. 回滚验证通过、独立 SSH/业务探针正常、带外控制台正常后，才移除回滚保护与临时定时器。

### 6.3 远程防断连

- **固定三件套**：带外控制台 + 可取消延时回滚定时器 + VM 快照（首选恢复手段）。任何可能影响 SSH、系统盘、挂载、服务、文件系统或可写层的 >L0 动作都先准备这三件套；L4 必须先在隔离 VM 验证。
- **快照优先**：VM 场景先创建并校验 `pre-disk-clean-<UTC>` 快照；失败时从快照恢复，再验证 SSH、挂载、服务与数据。快照占用本身要计入空间证据，不能把快照当作免费恢复。
- **保留入口**：不要删除/移动 SSH 的配置、主机密钥、authorized_keys 或 socket 依赖；不要清理当前会话正在写入的日志。若变更必须重启 SSH、挂载或网络相关服务，沿用 `ops-linux-service-manager` 的保留旧入口、显式双栈新增、独立会话复验后再清理旧入口流程。
- **延时回滚**：回滚脚本与备份必须位于目标删除范围之外（例如独立的 `/var/backups/ops-disk-clean/` 或外部存储），定时器要能取消、失败要留日志；定时器成功执行并验证后才清理它的临时单元。不要用不会持久化的临时方式承担跨重启恢复。
- **独立复验**：不要用当前会话自证；从另一 SSH 会话或带外控制台确认 22 端口、登录、`df`/`df -i`、目标挂载和业务探针；确认后再撤销回滚保护。

---

## 7. 变更前展示、备份、回滚与复验

### 7.1 变更前展示

- 先展示候选表、将要执行的确切命令（禁止通配符和变量展开）、影响的服务/用户/挂载、预计释放空间与 inode、不可恢复部分、备份位置和回滚步骤。
- inode 清理同时展示文件数/inode 变化；文件空间清理同时展示实际分配块（`du -B1`/`stat`），不以 `ls -lh` 的表观大小代替。
- 容器展示镜像 digest、容器 ID、卷名与挂载、项目标签；btrfs/LVM 展示 subvolume/snapshot/thin pool 关系；日志展示保留策略和当前打开句柄。
- L0 报告只能给出提案；执行前必须再次获得明确人工授权。候选表中有 X 项或 C3 且没有备份/快照时，停止清理建议，只给补证与保护方案。

### 7.2 备份目录与内容

默认目录：`/var/backups/ops-disk-clean/<UTC>-<ID>/`（`<ID>` 使用主机标签 + 短随机串）。

- 备份目录不得位于待删除目录内，也不得与目标共用空间直到回滚受阻；优先放入独立文件系统、只读快照或 VM 快照。空间不足时停止清理，不用「先删再备份」。
- 关键内容：`manifest.tsv`（原路径、类型、所有权/权限、大小/块数/inode、mtime、C 级、重建或恢复来源、哈希）、`before-df.txt`、`before-dfi.txt`、`before-du.txt`、`findmnt.txt`、`lsof-L1.txt`、`commands.log`、`checksums.sha256`、`restore-plan.md`。
- 小文件使用可保留 ACL/xattr/硬链接的归档或 `rsync -aHAX`/`tar --acls --xattrs`；大文件/数据库优先一致快照或原生备份；备份后至少抽样验证哈希或恢复可用性。
- C0 可记录重建/重新下载方式而不复制全部内容；C1 以上必须给出可恢复路径；C2/C3 不使用「反正在缓存里」作为不备份理由。

### 7.3 回滚顺序

1. 停止/隔离本次变更涉及的写入者（只停明确服务，禁止 `restart --all`）；释放仍打开的句柄前确认业务影响。
2. 先恢复配置文件（logrotate/journald/容器运行时/配额等），再恢复被删除或截断的数据文件；恢复所有权、权限、ACL/xattr、时间戳和硬链接。
3. 恢复容器镜像/命名卷或 snap/apt 状态；需要离线时可使用快照中的镜像/包缓存。
4. 执行必要的 `daemon-reload`、服务重载/重启或容器重建，只影响本次变更对象。
5. 若使用快照，直接恢复整机快照是最优先的兜底；若使用延时回滚，保留独立控制台并确认定时器执行结果，成功复验后再取消/清理计时器。

L1/L2 的「回滚」可以是重建来源（重新下载/重建缓存），但必须验证重建成功且业务恢复；C2/C3 必须有已验证的备份或快照，不可把「缓存可再生」当作数据回滚。

### 7.4 复验标准

- 清理前后对同一目标执行 `df -B1 -T`、`df -i -T`、`du -x -B1 --max-depth=1`（或候选所在路径的定向检查）；等待数秒后再取一次，避免延迟分配、open handle 或后台写入造成误判。
- 目标空间实际释放量与提案的差额在可解释范围内；inode 释放量符合候选；`df` 与 `du` 的差异不被新的未知因素放大。
- `findmnt` 仍保持预期挂载和读写状态；没有新的 `No space left on device`/I/O error；受影响服务健康（活动状态、日志、最小业务探针）。
- 备份可读、哈希/抽样恢复通过；恢复路径和所有者正确；清理后的 `lsof +L1` 不再显示预期已关闭的句柄。
- 持久化配置变更需重启验证；远程场景需独立 SSH 会话仍可用、带外控制台仍可用；未在成功前移除回滚保护。
- 只读 L0 的复核还需证明没有改动目标文件（mtime/哈希/差异采样）。

---

## 8. 报告与清理提案模板

```markdown
# 磁盘清理报告（disk_clean-<TAG>-<YYYY-MM-DD>）

## 1. 结论卡
- 结论：方向 <A–H>；已验证：<证据>；未验证：<盲区>；下一步：<L0 补证 / L1–L4 提案>
- 状态汇总：正常 <n> / 异常 <n> / 不确定 <n> / 未检查 <n> / 无权限 <n> / 不适用 <n> / 工具缺失 <n> / 超时或部分完成 <n>
- 授权状态：L0 只读；>L0 未执行（或：已获授权，授权对象 = <精确对象>）

## 2. 容量与 inode 概况
| 挂载/路径 | 文件系统 | 大小/可用 | Use% | inode IUse% | 读/写 | 证据 |
|---|---:|---:|---:|---:|---|---|

## 3. G0–G8 结果
| 组 | 状态 | 耗时 | 覆盖范围/根 | 盲区/截断 | 证据 |
|---|---|---:|---|---|---|
| G0 | ... | ... | ... | ... | ... |

## 4. 候选表
| 编号 | 精确路径/对象 | 类型 | 表观/实际分配 | inode 数 | 打开/挂载 | C 级 | 建议动作/L 级 | 可恢复方式 | 预计释放 | 置信度 |
|---|---|---|---:|---:|---|---|---|---|---:|---|
| C-01 | /... | ... | ... | ... | ... | C1 | 提案：L2 ... | 重建/备份/快照 | ... | 高/中/低 |

## 5. 差异与交叉验证
- df–du 差异：<数值>；已解释来源：<...>；未解释盲区：<...>
- 快照/薄池/配额/容器：<...>
- 只读/I/O/内核错误：<...>

## 6. 变更提案（未执行）
- 目标、确切命令（不使用通配符）、影响面、备份位置、回滚步骤、复验命令、审批请求。

## 7. 未检查/不适用/无权限
- ...（逐项原因）

## 8. 证据与限制
- 原始证据路径（脱敏后）：...
- 预算/截断：...
```

敏感字段先脱敏再写入报告与原始证据：`Environment=`/`EnvironmentFile=` 值、URL 凭据、token、密码、命令参数中的秘密、文件名/路径中的敏感信息，统一替换为 `<redacted>`；无法可靠过滤时删除敏感行并记「不确定」。不要读取文件内容来判断占用；`tail` 查看的日志片段只在报告里保留与占用相关的摘要。报告不写主机名全名/内部地址，必要时用 `<HOST>`、`<PATH>` 占位。

---

## 9. 常见误判（27 条）

> 每条都按「错误结论 → 正确判据 → 对应证据」使用；至少覆盖空间/inode、挂载、已删除句柄、日志、容器和文件系统语义。

1. **`df` 满不等于 inode 满，反之亦然**。正确判据：容量看 G1 `df -B1 -T`，inode 看 `df -i -T`；都查，且看目标挂载。证据：G1/G7。
2. **`df` 的 Avail 小于 Free/存在保留块，非 root 可能先写入失败**。正确判据：看 Avail 与保留块、目标用户；不能把 Free 当可用。证据：G1/G7。
3. **`df` 与 `du` 不一致就断言有隐藏文件不成立**。正确判据：分别检查已删除打开文件、CoW/snapshot、sparse、配额、绑定挂载、保留块和延迟分配。证据：G1/G4/G7/G8。
4. **`du -x` 不跨挂载；多个根可能重复计数绑定挂载/子卷**。正确判据：先列出挂载，只选不重叠根，报告统计范围；未指定的独立挂载写「未检查」。证据：G1/G2/G8。
5. **非 root 的 `lsof +L1` 只覆盖可访问进程；无输出不代表没有已删除句柄**。正确判据：非 root 写「无权限/不确定」，不写「正常」。证据：G4。
6. **删除正在被写入的日志不会立即释放空间**。正确判据：文件进入 unlinked/open 状态，必须看 `lsof +L1`，在安全停止/重启后复验。证据：G4/G8。
7. **`journalctl --disk-usage` 与 `/var/log` 不是同一对象；vacuum 会丢掉启动记录/证据**。正确判据：区分 journald 持久/易失、当前/旧 boot、压缩日志与普通文件。证据：G5。
8. **logrotate 不是 journald 的轮转器；`copytruncate` 与 `create` 行为不同**。正确判据：读各自配置与保留策略，确认打开句柄；不能把删日志等同于安全轮转。证据：G5/G7。
9. **`apt-get clean` 只清下载缓存，不等于卸载包；`autoremove` 可能移除依赖和配置，`/var/lib/dpkg` 不是缓存**。正确判据：区分缓存、已安装包与包数据库；不自动 clean/remove/purge。证据：G5。
10. **清理 snap 旧 revision 可能影响回退；`snap remove --purge` 会删除应用数据**。正确判据：先确定当前/旧 revision、回退需求和应用数据；不把 snap 当普通缓存。证据：G5。
11. **`docker system df` 的「可回收」是估算；共享镜像层会让实际回收量小于表面值**。正确判据：结合镜像 digest、共享层、容器状态和卷；`prune -a` 不等于安全清理。证据：G6。
12. **宿主 `/var/lib/docker` 的 `du` 与 `docker system df` 不一致可能来自 overlay 层、共享层与 whiteout**。正确判据：用运行时视图与宿主挂载交叉核对，不手动删 overlay2 目录。证据：G6/G1/G2。
13. **停止的容器有可写层、日志和挂载卷；删除容器不等于删除卷，`--volumes` 可能删业务数据**。正确判据：容器、卷、绑定挂载分开列出，卷按 C2/C3；不自动 prune。证据：G6。
14. **btrfs 共享 extent 和 snapshot 可能让删除文件不释放空间**。正确判据：一起看 `df`、`btrfs filesystem df`、subvolume/snapshot 关系，不把单个 `du` 当唯一证据。证据：G7。
15. **LVM 薄池中文件系统还有空间不代表池子安全**。正确判据：数据/元数据百分比和 `lvs`/`dmsetup` 一起看；不得仅凭 `df` 判断。证据：G7。
16. **`df` 显示空间而配额已满（EDQUOT）**。正确判据：查 quota/xfs_quota/项目配额，不能把配额错误当物理容量错误。证据：G7/G8。
17. **sparse 文件的表观大小远大于实际块**。正确判据：用 `du -B1`/`stat` 的分配块，不用 `ls -lh` 的表观大小。证据：G3/G8。
18. **硬链接只计一次、符号链接不是目标文件**。正确判据：`du` 默认不跟随符号链接；禁止用 `-L` 造成重复和逃逸。证据：G2/G3。
19. **atime 可能因 relatime/noatime 失真，近期 mtime 不代表未使用**。正确判据：结合打开句柄、业务和所有者确认；不能只按时间排序决定删除。证据：G3/G4。
20. **`No space left on device` 也可能是只读文件系统、I/O 错误或配额导致**。正确判据：看 `findmnt ro`、内核日志、quota 与写入路径；禁止直接 remount 成读写。证据：G1/G7/G8。
21. **容器内的 `/` 与宿主 `/` 不是同一挂载视图**。正确判据：在宿主与容器分别核对挂载/卷；不能混用两个命名空间的路径。证据：G6/G1。
22. **`/tmp` 可能是 tmpfs（占内存而非磁盘），`/var/tmp` 才常持久**。正确判据：先看文件系统类型与挂载，不能按「临时」直接删 socket/lock/正在使用的文件。证据：G1/G5。
23. **coredump、审计日志和事故证据不是垃圾**。正确判据：`/var/lib/systemd/coredump`、`/var/crash` 等先确认所有者、保留策略与证据锁定；默认 C3/X。证据：G5/G7。
24. **权限受限的遍历会静默漏目录；没有报错≠没有数据**。正确判据：识别 `du`/`find` 的权限错误并降级为无权限/不确定。证据：G2/G3。
25. **备份放在同一文件系统不会释放空间，快照还会钉住旧块；备份/快照本身可能成为空间压力来源**。正确判据：核对备份位置、可用空间和快照占用；空间不足时停止。证据：G7/G8。
26. **删除后空间瞬间未回收可能是延迟分配、open handle 或 journal/快照所致**。正确判据：等待并重查，不只看一次 `df`；记录差额解释。证据：G8。
27. **通配符、变量展开和 `rm -rf` 可能删除意外目标或跟随路径**。正确判据：清理必须给精确路径，禁止通配/空变量/相对路径；`rm -rf` 批量属 L4，不得自动执行。证据：变更提案与三道闸门。

---

## 10. Ubuntu 24.04.3 Server 基线

- **典型工具**：`df`/`du`/`find`/`stat`（coreutils/findutils）、`findmnt`/`lsblk`（util-linux）、`journalctl`（systemd 255）、`dpkg-query`/`apt-get` 只读状态；`lsof`、`btrfs`、`lvs`/`vgs`/`dmsetup`、`quota`/`xfs_quota`、`docker`/`podman`、`snap` 可能未安装，按 G0 的 `MISSING` 与实际对象区分「不适用」与「工具缺失」。
- **安装形态差异**：根文件系统可能是 ext4 或其它本地文件系统；`/tmp`、`/run` 可能是 tmpfs；挂载布局、LVM、btrfs、独立 `/var` 和 `/home` 取决于安装选项与云镜像，不能假定所有主机都有 `/var` 独立分区或 btrfs 快照。
- **systemd/journald**：journal 可能持久或易失；`journalctl --disk-usage` 只反映 journal 自身，`/var/log` 还包含 rsyslog/应用日志；权限受限时可能看不到其它用户/旧启动。不要以空 journal 判断「没有日志」。
- **包管理**：`apt-get clean` 只清下载缓存，`/var/lib/apt/lists` 是索引，`/var/lib/dpkg` 是包数据库；`autoremove`/`purge` 是 L3/L4，且可能影响系统回滚能力。`snap` 的旧 revision 不是普通缓存。
- **容器**：Docker/Podman 可能未安装；有运行时也要区分 docker.sock 权限、rootless 与 root、宿主与容器命名空间。默认不执行 prune，不手动删除 overlay/容器存储目录。
- **配额/卷**：btrfs 共享 extent、LVM thin snapshot、XFS/ext4 quota 都可能让 `df` 与 `du` 的表观不一致；工具缺失时保留为盲区，不进行挂载、resize、balance、quota 写入。
- **权限**：root 能看到更多进程句柄、journal、LVM/quota 字段；本技能不自动 `sudo`。普通用户执行时，目录权限错误、非本人进程、socket 权限和受限日志分别记「无权限」，并在报告中列出补证方式。
- **非 systemd 与其他发行版边界**：本技能以 Ubuntu 24.04.3 Server 为基线（apt/snap 缓存路径、`/var/log`、systemd/journald、logrotate）；其它发行版可能用 dnf/zypper/pacman 及不同缓存/日志/轮转路径，先核对发行版、包管理器、文件系统、容器运行时和 init 系统，再采用相应只读命令，不套用 apt/snap 路径。非 systemd（SysVinit、OpenRC、runit、s6 等）下 `journalctl` 与 `systemctl` 计时器检查不适用（G5 记不适用并检查 `/var/log` 与 cron/其它调度器），G1–G4/G7 的只读文件系统/inode/目录检查仍可做；不得把 systemd 缺失误报为日志轮转缺失或磁盘异常。工具缺失、对象不存在、不适用必须是三个不同状态。

---

## 11. 与其他技能和 common 护栏的衔接

- `ops-linux-host-triage`：先做全机 D1–D14 式排障，D5 的容量/inode 初筛可作为方向 A/B 的入口；需要清理候选、差异解释与分级时转本技能。
- `ops-linux-quick-triage`：快速巡检只给「满/inode 风险」提示；不替代本技能的目录、句柄、容器、快照与清理安全报告。
- `ops-linux-net-rescue`：若磁盘满导致日志/配置无法写、服务或 SSH 故障，先记下磁盘证据，再按网络急救处理连通性；本技能不替网络急救改网卡/防火墙。
- `ops-linux-service-manager`：清理导致服务异常或需要改 logrotate/journald 配置或 `logrotate.timer` 服务动作时，服务动作走服务管理技能；本技能只给磁盘/文件系统证据和变更边界。
- `ops-change-safety`：所有 >L0 清理、挂载、配额、文件系统、包和容器动作前加载其要点；三道闸门、回滚模板与人工确认不可省略。
- `ops-incident-report`：需要对外交付时加载七段骨架；报告文件名使用 `disk_clean-<TAG>-<YYYY-MM-DD>.md`，内容按第 8 节并脱敏。
- `ops-bug-triage`：若本技能自身出现菜单/路由/自检脚本故障，交给 Bug 反馈技能；不要用「清理磁盘」代替「修预设」。
- `ops-tool-selfcheck`：G0 报出的工具缺失属于本技能结论的一部分；工具自检只解决「本会话有哪些工具」，不改变 G0 的对象存在性判断。
- `ops-linux-container-triage`：容器/镜像/卷/可写层的占用与清理候选只作为线索；容器状态、卷语义与安全清理边界交容器专项。
- `ops-linux-storage-manager`：LVM thin/快照、mdraid、文件系统/挂载、fstab 或 ZFS/池容量异常交存储专项。
- `ops-linux-backup-recovery`：清理候选涉及备份、快照或唯一副本时，先交备份技能确认保留/恢复价值。
- `ops-linux-scheduler`：轮转/清理相关的 cron、systemd timer 或 logrotate 调度异常交调度专项；本技能只给容量与证据。

---

## 12. 测试摘要与测试矩阵引用

独立测试矩阵：`docs/linux-disk-clean-test-matrix.md`（T01–T12 动态记录；2026-12-25 L-10 完成 T13/T14 部分只读补测、T15 静态通过；含 loop/专用挂载注入与 `pre-disk-clean` 快照恢复）。

当前状态：**2026-12-20 已在 Ubuntu 24.04.3 Server 隔离 VM 完成 T01–T12 并恢复 `pre-disk-clean-20261220T003125Z` 干净快照**；动态证据见本地测试报告与开发日志。2026-12-25 L-10 在同一隔离 VM（实际快照 `pre-disk-clean-20261220T003125Z`，与矩阵预设一致，无偏差）执行 T13/T14 只读补测：T13 部分通过（logrotate 3.21.0 配置/timer/状态文件、root 189 行 debug、普通用户权限拒绝；缺失配置、root-only 无权限、工具缺失与合成缺失 timer/cron 分支；真实 timer 禁用/无计划任务未构造），T14 部分通过（10 个候选只选前 6 个实际根扫描、`/usr` 2s 超时；受限 PATH 屏蔽 systemctl/journalctl/logrotate 但保留 systemd 目录，真实非 systemd/其他发行版未执行），T15 仅静态通过、未动态执行；T01–T12 的 2026-12-20 结论不变，整体未全量 PASS。T01–T15 覆盖：

| 用例 | 核心验收 |
|---|---|
| T01 干净基线 | G0–G8 正常/不适用分支；L0 不改动目标文件；无容器/btrfs 时不适用而非工具缺失 |
| T02 容量耗尽 | loop ext4 小文件系统写满；G1 异常；候选能解释占用；不自动删除 |
| T03 inode 耗尽 | 小文件写满 inode；G7 异常；明确数据块有余但 inode 用尽 |
| T04 已删除句柄 | 大文件被打开后删除；`lsof +L1` 与 `df`/`du` 差异；关闭句柄后复验 |
| T05 挂载/稀疏/只读 | 绑定挂载、sparse 文件、只读测试挂载；不重复计数，只读状态可辨 |
| T06 日志/缓存/包 | 旧/压缩日志与缓存分级；不 vacuum/clean；活跃与旧日志区分 |
| T07 容器/卷 | 无运行时「不适用」；有运行时检验 system df/卷/镜像分级；不 prune |
| T08 非 root | 权限受限的日志/句柄/socket/LVM；无权限与不确定分支 |
| T09 工具缺失 | 受限 PATH 去掉 lsof/du/journalctl/btrfs/docker；工具缺失与不适用分开 |
| T10 超时/截断/预算 | 单命令超时、输出截断、后续组未检查；保留部分证据 |
| T11 文件系统异常 | RO/I/O error/快照/共享 extent/配额，工具不可用时不适用 |
| T12 备份/回滚/复验 | 测试挂载上备份、清理、哈希/恢复、`df`/`df -i`、SSH 与快照干净恢复 |
| T13 日志轮转证据 | G5 只读 logrotate 配置/debug、timer 或 cron、状态文件；缺失/无权限/无 timer 不误报，不执行轮转或修改配置 |
| T14 根上限与发行版边界 | G2 最多 6 个实际根（8 个只是白名单候选）；非 systemd/其它发行版不套用 Ubuntu journald/apt/snap 假设，G1–G4/G7 与不适用/工具缺失边界成立 |
| T15 P2 专项交接 | 容器/存储/调度/备份候选分离，向四个 P2 主责技能交接；不替代专项健康/恢复判断，不越界清理；缺失/无权限不误报 |

本技能的 8 状态覆盖、C0–C3/X 分级、90 秒/60 探针上限、无界遍历红线与第 9 节 27 条误判是矩阵的验收基线；详细前置、步骤、预期和清理动作见测试矩阵。T13/T14 为 2026-12-25 的部分动态结果，T15 仅静态通过、未动态执行；不能把它冒充完整的 T01–T15 动态结果，也不得把未执行的真实 timer 禁用/无计划任务、非 systemd/其他发行版分支写成 PASS。
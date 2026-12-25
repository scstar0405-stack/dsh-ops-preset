---
name: ops-linux-storage-manager
description: "Linux 存储管理（Ubuntu 24.04.3 Server 基线，`ubuntu-24.04.3-live-server-amd64.iso`）：面向 Linux 主机块设备/分区、fstab/UUID/PARTUUID、LVM、mdraid、文件系统/挂载、swap、systemd mount/swap、SMART/NVMe 与内核存储错误的只读诊断与变更前风险评估；执行 G0–G8、90 秒/60 条顶层探针、8 个统一状态、L0–L4 与三道闸门。仅在用户点名 Linux存储管理.skill / LinuxStorageManager.skill / ops-linux-storage-manager，或遇到设备消失、只读挂载、容量/inode 异常、LVM/RAID 降级、fstab 启动风险、SMART/NVMe 告警与 I/O 错误时加载正文。"
---

# Linux 存储管理（ops-linux-storage-manager）

## 这是什么

这是一份 **Linux 主机存储栈的只读取证、关系图解释和变更前风险评估技能**，首批完整基线为 **Ubuntu 24.04.3 Server（块设备/分区、fstab/UUID/PARTUUID、LVM、mdraid、文件系统/挂载、swap、systemd mount/swap、SMART/NVMe、内核存储错误）**。它回答「物理盘、分区、md/LVM/dm、文件系统和挂载之间是什么关系；设备为什么消失或变成只读；空间看似足够为何仍写不进；LVM thin、mdraid 和换页区是否异常；fstab 的意图和本次启动实际是否一致；SMART/NVMe 与内核日志能否支持介质或链路判断；变更前要核对、备份、回滚和复验什么」。任何写入或存储变更都按 L1–L4 分级，作为变更提案交给人确认。

- **加载即 L0**：读取 `lsblk`、`findmnt`、`df`、`swapon`、`pvs`/`vgs`/`lvs`、`/proc/mdstat`、有限 `dmsetup`、有限 `smartctl`/`nvme` 查询、fstab/crypttab/mdadm.conf 与受限 journal 等只读命令和报告输出免再次确认；每条命令都要有超时、行数/体积上限和脱敏。
- **不改变存储对象**：诊断阶段不运行 `mkfs`、`wipefs`、`fsck` 修复、`parted`/`fdisk`/`sgdisk`、`mount`/`umount`、`swapon`/`swapoff`、`vgchange`、`lvcreate`/`lvresize`、`mdadm --assemble/--stop/--fail/--remove/--add`、`cryptsetup open/close`，不加载模块、不重启、不注入故障。
- **只读取原始元数据，不读原始磁盘内容**：不 `dd` 数据区，不做全盘 `find`/`du`，不下载在线数据，不安装工具，不创建临时分区或文件系统。
- **块栈优先于单个命令**：先建立「物理盘 → 分区 → md/LVM/dm → 文件系统 → 挂载/swap → 持久化意图」的关系图，再解释容量、只读、缺失或错误。`df` 只能说明容量结果，不能单独解释根因。
- **运行态与持久化分开**：已挂载不等于已写入 fstab；fstab 有条目也不等于当前挂载。必须比较 `UUID`/`PARTUUID`、源设备、挂载点、文件系统类型、挂载选项以及 `nofail`/`noauto`/`x-systemd.*`/`_netdev` 的启动语义。
- **健康是多源证据**：容量/inode、挂载选项、内核 I/O 错误、md 状态、LVM 状态、SMART/NVMe 摘要与设备能力必须交叉核对；没有 SMART、虚拟盘或共享控制器上的 I/O 错误不能说明「健康」也不能直接指向单盘。
- **不跨发行版套命令**：Ubuntu 是完整基线；RHEL/SUSE 只做工具、路径、服务和能力探测与后续适配提示，不把 Debian 专属路径或工具当跨发行版证据。
- **无证据不写正常**：无权限、工具缺失、超时或部分完成、未检查、不适用与不确定必须单独保留。空输出、无 SMART、无日志都不能当「没有问题」。
- **变更不自动做**：挂载/卸载、swap、fstab、systemd mount/swap、分区、文件系统、LVM、mdraid、加密与多路径相关动作都属于 >L0 提案；不自动提权、不使用 `sudo`、不以「先试一下」执行不可逆命令。
- **远程不拿管理面冒险**：存储变更可能影响根、启动、SSH、日志和外部数据。远程主机必须有带外控制台、可验证 VM 快照、外部数据备份和可取消延时回滚，且回滚不能只依赖被改动的同一管理面。
- **与其他技能分流**：本技能不包办空间清理、进程 I/O 分析、服务修复、包管理、定时任务或网络修复；只解释存储结构、意图、健康与风险。发现清理需求交 `ops-linux-disk-clean`，纯 I/O 性能交 `ops-linux-perf-triage`，服务/unit 生命周期交 `ops-linux-service-manager`，调度任务交 `ops-linux-scheduler`，软件包事务交 `ops-linux-package-manager`，远程挂载连通性交 `ops-linux-net-rescue`。

交付物：`storage-<HOSTTAG>-<YYYY-MM-DD>.md`（`<HOSTTAG>` 用 `LINUX` 或主机标签）。证据只保存在受控位置；报告默认不带完整 UUID/WWN/序列号。报告模板见第 8 节与附录 B。

**职责边界**：不替代 `ops-linux-host-triage` 的 14 维全机体检（D5 只做存储快照）、不替代 `ops-linux-quick-triage` 的快速全身分诊、不替代 `ops-linux-disk-clean` 的清理执行、不替代 `ops-linux-perf-triage` 的性能归因、不替代 `ops-linux-process-manager` 的进程控制、不替代 `ops-linux-service-manager` 的 unit 操作、不替代 `ops-linux-scheduler` 的调度语义、不替代 `ops-linux-package-manager` 的包事务、不替代 `ops-linux-net-rescue` 的网络修复、不替代 `ops-win-storage-manager` 的 Windows 存储语义，也不替代 `ops-change-safety` 的闸门审批。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–H>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 未发现异常线索** | 存储关系清楚，运行态与意图一致，健康证据可用，未见 I/O 错误 | G0 基线、G1 拓扑、G2 块栈、G3 挂载、G4 持久化、G5 内核日志、G6 SMART/NVMe 能力、G7 交叉验证 | 写明覆盖的组、时间窗与盲区；不能把缺少 SMART/权限写成全机正常 |
| **B. 块设备/分区拓扑异常** | 设备消失、容量/只读标记异常、分区关系冲突、设备名漂移或疑似脱盘 | G1 `lsblk`/`/proc/partitions`、G2 块栈关系、G5 内核错误、G7 目标关系核对 | 先只读定位；任何重扫、重新组装、分区变更按 L4 提案 |
| **C. 挂载/文件系统异常** | 只读、挂载失败、容量/inode 耗尽、只读降级、fstab 与运行态不一致 | G3 `findmnt`/`df`/`swapon`、G4 fstab/unit、G5 文件系统错误、G6 文件系统能力 | 保留挂载与容量/inode 证据；修复挂载选项、fstab 或 fsck 按 L3–L4 |
| **D. LVM/RAID/块栈异常** | PV/VG/LV 缺失或 inactive、thin pool 满、md degraded/sync、dm 映射异常 | G2 `pvs`/`vgs`/`lvs`/`dmsetup`/`/proc/mdstat`、G5 内核/阵列日志、G7 拓扑对齐 | 不激活、不组装、不修复；任何变更按 L4 提案 |
| **E. 持久化/启动意图风险** | fstab/crypttab/mdadm.conf/systemd mount 与当前设备或启动语义不一致 | G4 配置、G1/G2 当前对象、G3 运行态、G7 UUID/PARTUUID 与挂载点对照 | 先报告启动风险；改 fstab/unit/crypttab/initramfs 按 L3–L4，保留带外入口 |
| **F. 介质/内核健康异常** | SMART/NVMe 告警、内核 I/O/文件系统错误、控制器或链路超时、只读降级 | G5 当前启动/24 小时日志、G6 SMART/NVMe 能力与摘要、G1/G2 对象、G7 时间窗关联 | 写明设备/控制器/链路边界；不可把无 SMART 当健康，也不凭单一字段断盘 |
| **G. 范围或能力边界** | 非 root、工具缺失、远程/NFS/CIFS、加密锁、容器 overlay、虚拟盘无 SMART、RHEL/SUSE 未适配 | G0 权限/工具/虚拟化、G1 远程/overlay、G3 挂载类型、G6 能力探测 | 标记未检查/不适用/无权限/工具缺失；不套用 Ubuntu 专属路径 |
| **H. 证据不足或待决策** | 关键证据缺失、相互冲突或需要维护窗口 | 状态表与证据冲突；缺少对象、日志或权限 | 写清补证路径；保持只读，不猜结果，不仓促归因硬件 |

**方向判定顺序**：先 G0（环境/权限/工具/范围），再 G1（块设备与分区）、G2（LVM/RAID/块栈）、G3（文件系统/挂载/swap）、G4（fstab/持久化）、G5（内核与文件系统事件）、G6（SMART/NVMe 与能力）、G7（交叉验证），最后 G8 汇总。**单个组不足以给结论**；至少要把与问题相关的拓扑、挂载/意图和一源健康证据对齐。

**「未发现异常线索」的成立条件**：G0 已确认 Ubuntu 24.04.3 Server 或明确是仅能力探测的 RHEL/SUSE 分支；G1/G2/G3 覆盖到问题相关对象；G4 已核对运行态与持久化意图；G5 在问题涉及 I/O、只读或事件时已检查可用日志；G6 的能力缺失已标为工具缺失/不适用/不确定；所有「不适用」都有 reason。少一项只能写「未发现异常线索」，不得写「存储没有问题」。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 统一状态（每个子项、每组和总报告都要标）

| 状态 | 什么时候写 | 典型证据 | 报告处理 |
|---|---|---|---|
| 正常 | 该组所需探针齐全并与预期一致 | 命令成功、对象存在、挂载/容量/意图和健康证据互相支持 | 保留覆盖范围、时间窗、未检查项与证据 ID |
| 异常 | 有足够证据证明偏离预期 | 设备缺失、只读、I/O 错误、md 降级、thin pool 满、fstab 冲突 | 写清对象、影响、下一步；不自动执行修复 |
| 不确定 | 证据冲突、解析失败或只有单点线索 | 运行态与 fstab 不一致、日志/健康矛盾、字段解析失败 | 保留两方证据与补证路径 |
| 未检查 | 因预算/顺序未执行 | 82 秒后停止启动新探针、优先级排序跳过 | 写明原因，例如 `未检查(reason=budget)` |
| 无权限 | 需要权限且被拒绝 | 非 root 读不到关键设备/日志、`Permission denied` | 保留错误摘要，不作正常结论 |
| 不适用 | 对象或特性确实不存在 | VM 无 SMART、主机无 LVM/mdraid、无远程挂载、无加密 | 写明 reason，例如 `不适用(reason=no_smart)` |
| 工具缺失 | 命令未安装或不可用 | `command -v smartctl` 无结果、`pvs`/`mdadm` 缺失 | 写明缺失项，不编造输出 |
| 超时或部分完成 | 命令超时、输出被截断、部分对象未完成 | runner 124/137、`truncated=true`、仅完成 N/M | 保留局部证据，不把局部当完整 |

**汇总优先级**：`异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常`。`不适用` 单列并附 reason，不参与常规降级；只有全部必要子项确实不适用时，对象才记为不适用。单个成功命令不能抵消其他组的失败。**未验证不等于正常；空输出、无 SMART、无日志都不是健康证据。**

### 2.2 G0–G8 预算表

| 组 | 主题 | 秒 | 顶层探针 | 主要数据源 |
|---|---|---:|---:|---|
| G0 | 基线、权限、工具、虚拟化/容器能力 | 5 | 4 | `/etc/os-release`、`uname -r`、`id`、`date -Is`、`command -v`、有限 `/proc/1/cgroup` |
| G1 | 块设备与分区 | 12 | 8 | `lsblk -b -o ...`、`lsblk -f`、`df -hT`、`df -i`、`findmnt`、`/proc/partitions`、有限 `/proc/mounts` |
| G2 | 块栈、LVM、mdraid | 12 | 8 | `pvs`/`vgs`/`lvs`、`dmsetup ls --tree`、`/proc/mdstat`、定向 `mdadm --detail` |
| G3 | 文件系统、挂载与 swap | 12 | 8 | 定向 `findmnt`、`findmnt -D`、`df`、`swapon --show`、`/proc/swaps`、能力允许的只读文件系统元数据 |
| G4 | 持久化意图与启动差异 | 12 | 8 | `/etc/fstab`、`/etc/crypttab`、`/etc/mdadm/mdadm.conf`、`systemctl list-units --type=mount,swap`、定向 unit、`findmnt --verify` |
| G5 | 内核与文件系统事件 | 12 | 8 | `journalctl -k -b` 限量过滤、`dmesg` 权限检查、存储相关失败单元 |
| G6 | SMART/NVMe 与专用能力 | 12 | 8 | 定向 `smartctl`、`nvme smart-log`、匹配文件系统的只读分支、能力探测 |
| G7 | 交叉验证与定向补证 | 8 | 5 | 盘→分区→md/LVM/dm→FS→挂载/swap 对齐、`findmnt -T/-S`、UUID/PARTUUID 对照 |
| G8 | 汇总、脱敏、报告与停止 | 5 | 3 | 状态聚合、证据目录、风险与停止条件 |
| **合计** |  | **90** | **60** |  |

- 总预算 **90 秒**，顶层探针上限 **60 条**；**82 秒后**不再启动新探针，**88 秒后**停止新采样并进入 G8，剩余时间用于汇总与报告。
- 每条独立命令或独立采样块算 1 条顶层探针；组预算不结转。默认单命令 **≤8 秒**、相同数据最多 **采样 3 次**（易变字段最多 5 个样本或 5 秒）；禁止并行启动大量存储命令。超时写入状态，不反复重试。
- 所有外部命令由 runner 或 `timeout` 包裹，记录 `rc`、stdout/stderr 是否截断、时间窗、样本数、时区与失败原因；不使用交互式命令（`less`、`watch`、`tail -f`、`blkid` 写入、`fsck` 交互修复等）。
- 对象上限：块设备 160、分区 256、挂载点 200、LVM PV/VG/LV 各 128（可按环境收紧）、md 数组 32 / 成员 128、fstab/crypttab/mdadm.conf 各 200 行、相关内核日志 200 行/最近 24 小时、SMART 最多 16 个设备且每个 ≤2 秒（受组预算约束）。
- 需要优先识别的关键对象（只读）：`/`、`/boot`、`/var`、`/home`、swap、加密卷、多路径、根/启动相关 md/LVM、外部备份路径、管理面依赖的 NFS/CIFS。无法判断时按关键/未知处理，不按普通盘降级。

### 2.3 输出截断与脱敏

| 对象 | 上限/默认 |
|---|---|
| 单条命令 stdout | 64 KiB 或 120 行，先到为准 |
| 单条命令 stderr | 16 KiB 或 40 行 |
| 单组输出 | 256 KiB |
| 整轮证据 | 1 MiB |
| 最终报告 | 32 KiB 或 300 行 |
| 块设备/分区/挂载点 | 160 / 256 / 200 个 |
| LVM PV/VG/LV | 各 128 个；超出只计数并标 `truncated` |
| md 数组/成员 | 32 / 128 |
| fstab/crypttab/mdadm.conf | 各 200 行；完整内容不进入结论卡 |
| 内核日志 | 单源 24 小时、200 行；扩展最多 7 天并说明理由 |
| SMART/NVMe | 最多 16 个设备，每个 ≤2 秒；受组预算约束 |
| 时间预算 | 90 秒 / 60 条顶层探针；82 秒停止启动新探针，88 秒停止采样，90 秒硬截止 |

- 任何截断必须保留计数与 `truncated=true`，写明上限与原因；从截断区域不能推断「正常」。绝对总数超过上限时只保留对象清单与计数，不伪装成完整结果。
- **脱敏规则**：主机名、用户名、IP/MAC、SSH/管理地址、设备序列号、WWN/WWID、文件系统/PARTUUID/UUID、LUKS UUID、NFS/CIFS 服务器与路径、挂载凭据、环境变量中的秘密统一写 `<redacted>`。
- 多命令需要关联时使用本次运行稳定别名：`DISK-A`、`PART-A`、`FS-A`、`VG-A`、`LV-A`、`MD-A`、`MP-A`、`USER-A`；别名映射只保留在受控证据物料，不进入对外摘要。
- 不读取 `/etc/shadow`、SSH 私钥、LUKS 密钥文件、磁盘原始内容或 memory dump；`/etc/crypttab` 只读结构与状态，敏感路径和密钥材料脱敏。不把完整 `journalctl`、完整 `mount` 或大目录清单直接带入结论卡。

---

## 3. G0–G8 只读取证组

### G0 基线、权限、工具、虚拟化与范围

- 基线与时间：`timeout 2s bash -c 'date -Is; id; uname -sr; cat /etc/os-release'`；读取 `/etc/debian_version`（存在时）仅作确认。记录时区/时间基准（如读取失败记无权限/工具缺失）。
- 发行版判定：**Ubuntu 24.04.3 Server** 为完整基线（`ubuntu-24.04.3-live-server-amd64.iso`）；RHEL/SUSE 只做工具、路径、服务与文件系统能力探测，不把 Debian 专属路径当已证实存在。
- 环境类型：读取有限的 `/proc/1/cgroup`、必要时 `systemd-detect-virt`（若存在）；判断 VM、容器、物理机，重点记录虚拟盘/共享控制器对 SMART/NVMe 的限制。
- 工具存在性：`timeout 2s bash -c 'for t in lsblk findmnt blkid df mount du stat timeout journalctl dmesg systemctl lvs vgs pvs dmsetup mdadm smartctl nvme cryptsetup btrfs xfs_info dumpe2fs zfs zpool; do command -v "$t" >/dev/null 2>&1 && echo "$t=yes" || echo "$t=no"; done'`。缺失记「工具缺失」，不编造输出。
- 权限与范围：确认是否 root、当前用户、是否指定 `TARGET_DISK`/`TARGET_MOUNT`/`TARGET_FS`/时间窗口；非 root 不尝试 `sudo`。明确本次是「单盘」「单挂载点」「整机存储栈」还是「跨主机」问题。
- 关键边界：只读命令不写任何设备、不 mount/umount、不激活/组装 LVM/md、不运行 fsck、不修改 fstab/unit、不加载模块或重启。

### G1 块设备与分区

- 块设备总览：`timeout 8s lsblk -b -o NAME,KNAME,TYPE,SIZE,RO,PARTTYPE,MOUNTPOINTS`；在有限对象上补 `lsblk -f` 读取文件系统、UUID 与挂载点。不要用不带 `-f` 的结果推断不存在文件系统。
- 空间与 inode：`timeout 8s df -hT`、`timeout 8s df -i`；按对象保留容量、已用、可用、文件系统类型和挂载点，并把异常结果与后续 inode/保留块/配额/thin pool 线索区分。
- 挂载与源：`timeout 8s findmnt -A -o TARGET,SOURCE,FSTYPE,OPTIONS`（对象过多时定向 `findmnt -T <path>` / `-S <source>`）；核对 `/proc/partitions` 与有限 `/proc/mounts`。
- 设备身份：只读取 `/dev/disk/by-*` 或 `blkid` 的只读摘要用于对照 UUID/PARTUUID；记录设备名可能漂移，不把 `sdX`/`nvmeXnY` 当作永久身份。
- 告警与边界：只读标记、容量异常、设备消失、父子关系冲突必须列出证据 ID；不执行 `blockdev --setro/rw`、`partprobe`、分区表修改或重扫设备。

### G2 块栈、LVM 与 mdraid

- 工具与范围：先判定 `pvs`/`vgs`/`lvs`/`dmsetup`/`mdadm` 是否存在；工具缺失记「工具缺失」，有对象而权限不足记「无权限」。
- LVM 只读：`timeout 8s pvs`、`timeout 8s vgs`、`timeout 8s lvs -a`（按能力使用 `-o` 精简字段）；保留 PV missing、VG partial、LV active/inactive、thin data/metadata 使用率与 snapshot 关系线索；不激活、扩缩容、删除或清空。
- device-mapper：`timeout 8s dmsetup ls --tree`；按对象读取 `dmsetup info` 的必要只读字段，记录 dm 映射层级与 `dm-*` 名称可能漂移。
- mdraid：读取 `/proc/mdstat`；只对已发现的数组执行定向 `timeout 8s mdadm --detail`，记录 array state、成员缺失、resync/rebuild 百分比和事件；不运行 `mdadm --assemble`、`--stop`、`--fail`、`--remove`、`--add` 或 `--create`。
- 解释边界：VG 空闲容量不等于 thin pool 或文件系统有空间；`/proc/mdstat` 有数组不等于健康；未激活 LV、未挂载成员或冷备盘可能是正常设计，需结合 fstab/服务/业务线索。

### G3 文件系统、挂载与 swap

- 挂载状态：`timeout 8s findmnt -D`（或按对象定向）、`findmnt` 记录目标、源、文件系统类型、挂载选项和只读状态；结合 `/proc/mounts` 校验。区分有意只读（`ro`）与异常只读降级。
- 容量与 inode：`df -hT`、`df -i` 同时读取；对疑似空间问题补查保留块、配额、LVM thin、快照或文件系统错误（只读能力范围内）。
- swap：`timeout 8s swapon --show`、读取 `/proc/swaps`；记录 swap 设备/文件、优先级、容量与使用状态。是否持久化交给 G4。
- 文件系统专用只读元数据：只在文件系统类型匹配且工具存在时，对确定对象使用有界只读命令（例如 `dumpe2fs -h`、`xfs_info` 的摘要；Btrfs `btrfs device stats` 仅在能力允许时）；不执行修复、挂载、resize、scrub、balance 或清理写入命令。
- ZFS 只读分支：仅在 `zfs`/`zpool` 可用且挂载或数据集确为 ZFS 时执行。`zpool list -Hp -o name,size,alloc,free,health`（最多 8 个池）、`zpool status -x`；`zfs list -Hp -o name,used,avail,refer,mountpoint -t filesystem,volume`（最多 200 个数据集）；需要快照线索时只读 `zfs list -Hp -t snapshot -o name,used,refer,creation`（最多 200 条）。池/数据集名、加密根和挂载路径按脱敏规则处理；不执行 `zpool scrub/import/export/online/offline`、`zfs mount/rollback/create/destroy/snapshot/rename/set`，不读取加密密钥或原始数据。
- 解释边界：容量足够仍可能因 inode、保留块、配额、thin pool、快照、只读或文件系统错误而无法写入；`df` 异常只是结果，不能单独充当根因。

### G4 持久化意图、fstab、systemd mount/swap

- fstab：读取 `/etc/fstab`（最多 200 行）的必要字段；标记源标识（UUID/PARTUUID/设备/远程）、挂载点、类型、选项、dump/pass 与 `nofail`、`noauto`、`x-systemd.*`、`_netdev`。
- crypttab/mdadm.conf：读取 `/etc/crypttab`（可能不存在）与 `/etc/mdadm/mdadm.conf`（可能不存在）的受控摘要；对密钥路径与敏感字段脱敏，不读取密钥文件。
- systemd 单元：`timeout 8s systemctl list-units --all --type=mount,swap`；按需读取 `systemctl list-unit-files --type=mount,swap` 与定向 `systemctl cat`（最多若干相关 unit）。不启用/禁用/重启/重载单元。
- 只读校验：仅使用系统可用选项执行 `findmnt --verify`（如受阻记录原因/无权限/工具缺失）；不得用 `mount -a`、`systemctl daemon-reload` 或实际挂载验证。
- 差异对照：比较运行态挂载/swap、fstab/crypttab、systemd unit、设备 UUID/PARTUUID 与 G1/G2 的对象关系；明确 `nofail` 影响启动阻断程度，但不把设备缺失变成正常。

### G5 内核与文件系统事件

- 当前启动日志：`timeout 8s journalctl -k -b` 限量过滤 `I/O error|Buffer I/O|EXT4-fs error|XFS.*error|BTRFS.*error|md/raid|md:.*degraded|device-mapper|thin|nvme|ata|scsi|read-only|remount`；输出上限 200 行/最近 24 小时，保留时间窗。
- 回退与权限：`journalctl` 不可用或受限时检查 `dmesg_restrict`，必要时尝试有界 `dmesg`；权限不足记「无权限」，不绕过限制。
- 相关失败单元：读取与存储相关的 failed mount/swap/服务单元摘要（只读）；只记录与本次对象相关的条目。
- 归因边界：共享控制器、虚拟盘、云盘或多路径链路的 I/O 错误不能只归到单个分区；内核日志必须结合 G1/G2/G3/G6 证据与时间窗。

### G6 SMART/NVMe 与专用能力

- 能力探测：先查 `smartctl`、`nvme`、`cryptsetup` 等是否存在，再判断设备类型/控制器是否可能支持；虚拟盘、USB 桥、RAID 控制器后端可记「不适用」或「不确定」，不能记健康。
- SMART：仅对确定存在的物理设备执行有界只读摘要（如 `smartctl -H` 与必要属性），单盘 ≤2 秒、最多 16 个设备，受 12 秒组预算限制；不得执行短/长自检、修复或写入。
- NVMe：有工具且设备支持时读取 `nvme smart-log` 的摘要；NVMe 与 SATA/SAS 字段不混用。
- 专用文件系统能力：只在文件系统匹配、工具存在且对象已确认时执行只读分支（Btrfs device stats、XFS 元信息等）；不把 ZFS/Btrfs/XFS 的命令套到其他文件系统上。
- RHEL/SUSE：仅记录发行版、工具可用性和能力边界，后续适配提示；不作为首批完整验证结论。

### G7 交叉验证与定向补证

- 建立关系图：把 G1–G6 的「盘 → 分区 → md/LVM/dm → 文件系统 → 挂载/swap → 持久化意图」对齐；为关键对象标注证据 ID、时间窗与来源组。
- 定向核对：最多 5 条补充探针（如 `findmnt -T/-S`、目标 `lsblk`、目标 UUID/PARTUUID 对照、相关 unit），用于确认冲突或缺口；不再无界重复读取大输出。
- 置信度检查：`df` 与 inode/thin/配额/只读、挂载与实际、fstab 与运行态、md degraded 与挂载、SMART 与内核错误、未挂载设备与 `noauto` 逐项交叉验证；冲突时保留两方证据，状态按优先级定级。
- 输出：对象关系表、异常证据、冲突/缺口、最小补证建议；将不必要的大表留在受控证据中，不灌入结论卡。

### G8 汇总、脱敏、报告与停止

- 停止启动新探针；按 8 个统一状态与汇总优先级聚合组级/对象级结论。
- 输出结论卡、对象关系图、异常与证据、未检查/无权限/工具缺失/不适用/不确定清单、L0–L4 变更提案、备份/回滚/复验要求与停止条件。
- 用稳定别名和 `<redacted>` 处理敏感标识；报告 ≤32 KiB 或 300 行；任何截断、部分完成与盲区必须显式写出。

### 3.1 常用只读骨架（示意，实际以 runner 超时/截断为准）

```bash
# 仅示意只读；不包含所有发行版分支
timeout 2s bash -c 'date -Is; id; uname -sr; cat /etc/os-release'
timeout 8s lsblk -b -o NAME,KNAME,TYPE,SIZE,RO,PARTTYPE,MOUNTPOINTS
timeout 8s lsblk -f
timeout 8s df -hT
timeout 8s df -i
timeout 8s findmnt -D
timeout 8s swapon --show
timeout 8s pvs
timeout 8s vgs
timeout 8s lvs -a
timeout 8s dmsetup ls --tree
timeout 8s cat /proc/mdstat
timeout 8s systemctl list-units --all --type=mount,swap
timeout 8s journalctl -k -b --since '24 hours ago' -n 200 --no-pager
```

输出必须先经行数/字节上限与 `<redacted>` 过滤；不得把原始命令输出整段复制到主报告。

---

## 4. 判定与交叉验证规则

- **先关系图后结论**：每条异常必须对应对象、至少一条原始只读证据和一个时间窗；命令失败、权限不足、空输出、日志缺省分别记录，不把空当正常。
- **容量不等于空间健康**：`df` 同时看空间与 inode；容量足够仍要核对 inode、保留块、LVM thin、配额、快照、只读与文件系统错误。`df` 异常不能单独解释根因。
- **只读要分层判断**：`ro` 可能来自挂载选项、文件系统错误保护、设备只读、策略或意图；必须结合 `/proc/mounts`、挂载选项、内核/I/O 错误与设备标记。没有证据不能归因为硬件故障。
- **运行态与持久化分开**：已挂载不等于已持久化；fstab 有条目不等于本次已挂载。比较 UUID/PARTUUID、源设备、挂载点、类型与选项；`nofail` 影响启动阻断程度，但不把设备缺失变成正常。
- **LVM 分开记录**：PV missing、VG partial、LV inactive、thin data/metadata 使用率、snapshot 关系分别记录；VG 空闲容量不代表 thin pool 或文件系统有空间。
- **mdraid 多源核对**：`/proc/mdstat`、`mdadm --detail` 的 array state、成员状态、sync/rebuild 百分比与事件交叉核对；degraded 但仍挂载不等于健康，也不等于可安全重建。
- **SMART 的能力边界**：虚拟盘、USB 桥、RAID 控制器后端可能不暴露 SMART；不可用记「工具缺失/不适用/不确定」，不能记正常；NVMe 与 SATA 字段不混用。
- **未挂载设备不当然故障**：未挂载设备、未激活 LV、无 md 设备可能是正常设计（`noauto`/冷备/未使用）；需与 fstab、业务和服务线索对照，没有证据不仓促判故障。
- **内核错误归因到时间与链路**：按设备、控制器、时间、文件系统、挂载点归因；共享控制器、虚拟盘和云磁盘上的 I/O 错误不能只归到单个分区。
- **证据冲突保留两方**：例如 `lsblk` 显示设备缺失但 fstab 有非 `nofail` 条目，应同时报告设备/启动意图风险，状态按优先级定级，再做定向只读验证。
- **两条独立证据原则**：单一 SMART 字段、单条 dmesg 行、单次 `df` 结果或一条未挂载记录都不能单独支撑不可逆结论；报告要列出「已验证/未验证」。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

| 级别 | 范围 | 实施要求 |
|---|---|---|
| **L0** | 只读诊断、证据/报告写入、只读校验（如 `findmnt --verify`）；不改变对象状态 | 本技能默认止于 L0；预算、脱敏与状态纪律始终生效 |
| **L1** | 仅 `ops-change-safety` 认可的低影响、可逆配置调整，不涉及存储拓扑、设备、文件系统、挂载或 LVM/RAID | 本技能不提供存储专项 L1 模板；按 common 处理 |
| **L2** | 单个非系统、非启动、非关键数据卷上的受控运行态动作：临时挂载/卸载、可逆挂载选项调整、非关键 swap 启停等 | 先核对卷、占用/依赖与目标标识；生成变更单；备份当前状态；三道闸门与回滚窗口；不触及 `/`、`/boot`、`/var`、`/home`、加密、多路径或管理面 |
| **L3** | 非系统、非启动数据卷的持久化配置：fstab/systemd mount 单元条目、挂载选项或非关键 swap 持久化配置 | 需要配置备份、`findmnt --verify` 等静态校验、维护窗口与回滚步骤；远程主机保留带外入口 |
| **L4** | 根/启动/系统或关键数据卷、`/etc/fstab` 等可能影响启动或管理面的修改；分区表、`mkfs`/`wipefs`、`fsck` 修复、扩缩容、PV/VG/LV 创建/修改/删除、thin/snapshot、`mdadm` 组装/停止/成员变更、加密/多路径、强制批量与不可逆操作 | 必须有**带外控制台**、可验证 **VM 快照**、外部数据备份、可取消**延时回滚**和人工最后授权；缺少任一条件停止 |

**三道闸门（所有 >L0）**：

1. **核对校验**：目标标识（别名 + 二次核对原始设备/卷身份）、当前状态、依赖、风险、影响范围、备份/快照、回滚方案和维护窗口。
2. **危险操作确认**：先向用户输出只读变更提案/变更单；明确数据、启动、控制台/SSH、服务、不可逆性与恢复路径；由用户确认对象与动作。
3. **人工最后授权**：真正实施前再次取得人工授权；L4 还要求带外控制台、已验证 VM 快照/外部备份和可取消延时回滚。没有带外入口或备份验证结果时停止，不做「先做后说」。

**高危确认要点**：对 `/`、`/boot`、`/var`、`/home`、swap、加密卷、多路径、根/启动相关 md/LVM、外部备份路径和管理面依赖的远程挂载，先确认当前登录/SSH/控制台路径与块栈的关系；任何可能造成启动失败、只读降级、数据不可逆丢失或远程失联的动作，缺少带外/快照/备份证据时一律停止并转为报告。

---

## 6. 远程防断连与变更顺序

- 变更前检查 `/`、`/boot`、`/var`、`/home`、swap、加密卷等目标是否承载当前 SSH/管理面、日志、系统服务或关键业务；先确认带外控制台、第二管理入口和回滚通道。
- 远程主机没有带外控制台时，L4 及可能影响启动/管理面的变更一律停止；L2/L3 也必须保留可用的第二管理入口。
- 获批后的顺序（仅作为提案）：冻结相关写入者/服务（如适用）→ 核对目标 → 快照与配置/数据备份 → 修改最小可逆层 → 静态校验 → 实施 → 定向验证 → 观察日志与健康 → 失败则立即回滚并复验。
- 禁止用 `umount -l`、`umount -f`、对未知对象盲目 `mount -a`、`vgchange -ay`、`mdadm --assemble --scan`、`fsck -y` 或 `mkfs` 作为「先试一下」；这些动作需要变更单与窗口，且可能属于 L4。
- 执行中若发现目标设备漂移、新内核错误、文件系统转只读、阵列开始重建、关键挂载消失或备份验证失败，立即停止后续步骤。
- 不依赖被改动的同一存储/调度/服务作为唯一回滚通道；回滚脚本与验证步骤需预先准备并可观察。

---

## 7. 备份、回滚与复验

- **变更前配置备份目录**：`/var/backups/ops-linux-storage-manager/<UTC>-<ID>/`，目录 0700、文件 0600（仅在批准后的变更阶段创建；L0 不创建）。
- **按动作备份**：`/etc/fstab`、`/etc/crypttab`、`/etc/mdadm/mdadm.conf`、相关 systemd mount/swap unit 与 drop-in、挂载/swap 运行态快照、日志证据；LVM 相关变更另存 LVM metadata 备份/受控快照；记录来源、时间与校验值。
- **配置备份不等于数据备份**：L2/L3 非关键数据卷至少具备可恢复的数据/快照；L4 必须验证快照可启动/可恢复、外部数据备份可用、回滚路径可执行。thin snapshot 在池满时可能失效，不能作为唯一备份。
- **回滚按动作明确**：
  - fstab/crypttab/mdadm.conf：用原件恢复并做静态校验；
  - mount/swap unit：恢复原件、必要的启用状态并做重载/状态验证；
  - 运行态挂载或 swap：恢复原挂载/选项/优先级；
  - mdadm/分区/mkfs/fsck 修复类不可逆动作：只能从已验证数据备份/快照恢复，不能承诺原地回滚。
- **回滚后复验**：`findmnt`/`/proc/mounts`、`lsblk`、`df -hT`、`df -i`、`swapon --show`、`pvs`/`vgs`/`lvs`/`/proc/mdstat`/定向 `mdadm --detail`、目标文件系统状态、当前启动内核错误窗口、关键服务与 SSH/控制台可用性；任何一项未恢复都继续停止观察，不进入下一阶段。
- **回滚证据**：记录恢复时间、命令、退出码、对象别名、前后状态与未解决项；无法回滚或复验失败时升级为事故处理，不掩盖。

---

## 8. 报告与变更提案

- 报告采用结构化字段：主机/环境/权限/工具状态、关系图、异常发现（证据 ID、对象、时间窗）、8 状态表、盲区/未检查/工具缺失、L0–L4 后续建议、每个建议的备份/回滚/复验/风险、停止条件。
- 对外摘要使用稳定别名与 `<redacted>`；原始标识不进入摘要。对所有「正常」结论列出已完成组与证据，未覆盖部分明确写未检查/不确定。
- 存储变更提案只作为 L0 输出之后的下一步候选，不能直接变成执行命令；L2–L4 必须走 `ops-change-safety` 的三道闸门和人工授权。
- 变更提案应包含：对象别名与原身份复核要点、动作、最小变更层、前置备份/快照、验证命令、回滚触发条件、回滚步骤、复验标准、预计影响、维护窗口、需要带外/人工确认的事项。
- 报告末尾固定写：证据目录、采样时间/时区、未读对象、未检查项、授权状态与「本轮仅 L0 只读」标识。

```markdown
# Linux 存储管理报告（storage-<HOSTTAG>-<YYYY-MM-DD>）

## 结论卡
- 方向：<A–H>
- 已验证：<...>
- 未验证 / 盲区：<...>
- 下一步：<L0 补证 / 提案编号>

## 环境与权限
- 发行版 / 内核 / 虚拟化：<...>
- 工具状态：<...>
- 用户 / 权限：<...>

## G0–G8 状态表
| 组 | 状态 | 证据 ID | 说明 |
|---|---|---|---|

## 存储关系图
- DISK-A → PART-A → <md/LVM/dm> → FS-A → MP-A
- 未挂载/未激活/远程/加密对象：<...>

## 异常与交叉验证
- <异常 / 冲突 / 证据缺口>

## 变更提案（如有）
- 级别：<L1–L4>；对象：<...>；前置备份/快照：<...>
- 回滚：<...>；复验：<...>；需要人工确认：<...>

## 未检查与盲区
- <...>
```

---

## 9. 常见误判（24 条）

1. 把 `sdX`/`nvmeXnY` 等设备名当作永久身份，忽略 udev/重启后的名称漂移。
2. 看到 `df` 有剩余空间就判定容量正常，忽略 inode、保留块、配额、快照、thin pool 与只读。
3. 容量充足但 inode/目录项/保留块耗尽导致写入失败，却归因于「磁盘坏了」。
4. `lsblk` 未带 `-f` 或只读 `MOUNTPOINT` 列，漏掉文件系统、UUID 或设备关系。
5. 已挂载的源设备与 fstab 条目不一致时只信运行态，忽略重启后的不同结果。
6. 忽略 fstab/crypttab 中 `UUID`/`PARTUUID`、`nofail`/`noauto`/`x-systemd.*`/`_netdev` 的差异。
7. 未挂载的设备一律当故障，忽略 `noauto`、冷备或未使用设备；反之把未挂载当正常也不成立。
8. 把所有 `ro` 挂载都归因于 I/O 故障，忽略有意的只读挂载或保护策略。
9. 只看到 `ro` 的表面现象，没有追溯到文件系统/内核错误或设备只读状态。
10. 对已挂载文件系统运行 `fsck` 修复，或认为修复不会造成数据风险。
11. 忽略 ext4 的只读状态字段、`needs_recovery`、feature 与只读/错误保护含义。
12. 用 `df` 的结果推断 XFS/Btrfs/ZFS 的专用健康，忽略 `btrfs device stats`、`xfs_info` 等能力差异。
13. 忽略 LVM PV missing、VG partial 或 LV inactive，只报告「LVM 存在」。
14. 只看 VG 空闲容量，忽略 thin pool data/metadata 与 LV 实际使用率。
15. 把 thin snapshot/快照当作完整备份，或忽略快照与原卷、池容量的关系。
16. 只看到 md 仍可挂载，忽略 degraded、成员缺失、resync/rebuild 与重建风险。
17. 对 `dm-*` 名称漂移或 device-mapper 层级做错误归因。
18. 把未激活的 LVM/md 成员当坏盘，或把已降级阵列当健康。
19. 在 VM/USB 桥/RAID 控制器后端把 SMART 不可用当作健康，未记录工具缺失/不适用。
20. 把 NVMe 与 SATA 的 SMART 字段语义混用。
21. 把共享控制器、虚拟盘或云盘的 I/O 错误归因到某个单个盘/分区。
22. 对 swap、加密卷、多路径、NFS/CIFS、autofs、overlay/tmpfs 等按本地固定盘判断。
23. 把配置备份/快照当作数据级备份，忽略不可逆操作和回滚不可行的情况。
24. 忽略并发变更、维护窗口、主机/设备标识漂移导致前后证据不可比，或在截断输出上给出正常结论。

---

## 10. Ubuntu 24.04.3 Server 基线

- 预期基础工具：`lsblk`、`findmnt`、`blkid`、`df`、`mount` 与 `/proc` 文件由 `util-linux`/`coreutils` 提供；`lvm2`、`mdadm`、`smartmontools`、`nvme-cli`、`cryptsetup`、`btrfs-progs`、`xfsprogs` 等按实际安装情况探测，缺失记工具缺失或按对象记不适用。
- 不假设默认布局为 ext4、LVM 或 mdraid；Ubuntu Server 安装器可能采用不同布局。以实际 `lsblk`/`findmnt`/`pvs`/`/proc/mdstat` 为准。
- 读取 `/etc/fstab`、`/etc/crypttab`（可能不存在）、`/etc/mdadm/mdadm.conf`（可能不存在）；`/proc/mounts`、`/proc/partitions`、`/proc/mdstat`、`/proc/swaps` 是只读证据来源。
- systemd 管理 `.mount`/`.swap` 单元；日志通过 `journalctl -k`，受限时使用 `dmesg` 权限检查并记录工具/权限状态。
- **非 systemd 边界**：若 PID 1 不是 systemd、`systemctl` 不可用或系统不使用 `.mount`/`.swap` 单元，相关 systemd 检查项记为 `不适用(reason=no_systemd)` 或 `工具缺失`，不据此判定对象不存在；`lsblk`、`findmnt`、`df`、`/proc/mounts`、`/proc/swaps`、fstab 与内核日志等只读证据仍可用。诊断报告必须说明缺少的 systemd 证据，不能把单元查询失败写成存储健康或 fstab 正常。
- VM 虚拟磁盘可能没有 SMART 支持；USB 设备也可能不提供 SMART；不假定 `nvme-cli` 或 `cryptsetup` 已安装。
- RHEL/SUSE 仅在识别到对应发行版时做工具/路径/服务名称能力探测，标记适配边界；首批完整验证只针对 Ubuntu 24.04.3 Server。
- 不对 Btrfs/XFS/ZFS 等非默认文件系统强制执行特定命令；有工具且文件系统匹配时才走对应只读分支。

---

## 11. 与其他技能的衔接

- `ops-linux-host-triage` 的 D5 → 本技能深挖；本技能返回结构化存储结论后，必要时回写 host-triage 的分层结论。
- `ops-linux-quick-triage` 的快速全身分诊发现存储危险信号 → 本技能做契约化只读取证；本技能不替代其全机分流。
- `ops-linux-disk-clean` 处理容量/空间/清理；遇到只读、文件系统错误、LVM thin 满、md 降级等交本技能。
- `ops-linux-perf-triage` / `ops-linux-process-manager` 提供 I/O 延迟、D 状态、资源占用线索；本技能解释存储拓扑与设备健康，不复制进程全量分析。
- `ops-linux-service-manager` 处理 `.mount`/`.swap` unit 生命周期和 systemd 依赖；本技能解释意图与持久化差异。
- `ops-linux-scheduler` 处理清理/scrub/检查任务的调度语义；本技能只读取存储对象，不把 cron 问题混入。
- `ops-linux-package-manager` 处理包状态和安装事务；需要检查 `lvm2`/`mdadm`/`smartmontools` 等工具可用性时引用其结论，不当成本技能的包管理任务。
- `ops-linux-net-rescue` 处理 NFS/CIFS 网络路径与连通性；本技能仅把远程挂载纳入关系图并标明边界。
- `ops-linux-container-triage` 处理容器运行时、overlay/卷挂载与容器命名空间；本技能区分宿主块设备、LVM/mdraid/文件系统与容器视图，不把容器的可写层当宿主磁盘。
- `ops-linux-backup-recovery` 处理备份任务、快照可用性、恢复就绪性与恢复演练；本技能只解释存储拓扑、设备/文件系统健康与快照关系，不把存储配置备份等同于数据级备份。
- `ops-win-storage-manager` 为 Windows 侧对照技能，不共用命令、路径或存储语义；跨平台结论需明确平台。
- `ops-change-safety` 负责闸门、备份/回滚/复验；`ops-incident-report` 负责统一报告；`ops-tool-selfcheck` 处理缺失工具；`ops-bug-triage` 增加 Linux 存储管理路由，避免存储故障被直接分到 host-triage 或 disk-clean。

---

## 12. 测试摘要与引用

- 对应独立矩阵：`docs/linux-storage-manager-test-matrix.md`（T01–T14；2026-12-25 L-01 在 Ubuntu 24.04.3 Server 隔离 VM 完成 T01–T12 只读动态批次；实际使用快照 `pre-stage4-sec-container-20261223T1235`，矩阵预设 `pre-linux-storage-manager` 不存在且未新建，偏差见矩阵 §8；T01/T03/T05–T09/T11/T12 通过（T01 环境偏差、T12 静态门禁走查），T02/T04 部分通过，T10 部分通过/环境阻断；T13/T14 仍为 2026-12-25 新增的 ZFS/zpool 只读与 systemd/交接静态设计，未执行 VM；整体未全量 PASS。此前 45 探针 / 2,414 ms 快速回归仅为历史预检，不替代 T01–T12 动态结果）。
- 参考路径：路线图 `C:\Users\ASUS\Desktop\dsh-ops-preset-windows-linux-gap-roadmap.md:156,465-468`；`README.md:96`；`docs/HANDOFF.md:54-55,570-584`；`docs/RECOVERY_CONTEXT.md:99,137,149`；`tools/ops-verify.ps1:271,276,304,313-344,355-582,585,596,768-792,1037`。
- 静态验收：新增技能与矩阵、同步 7 个文件、更新自检计数与 5e6 断言；验证技能结构/计数/菜单/路由/编码；运行 `tools\ops-verify.ps1` 与 `tools\verify.ps1 -Boot`。上述本地检查和历史快速回归不等同于完整动态验收；2026-12-25 的 T01–T12 动态结果与限制见矩阵 §8，T13/T14 仍为静态设计、未执行 VM，不虚报 PASS。
- 基线：Ubuntu 24.04.3 Server（`ubuntu-24.04.3-live-server-amd64.iso`）；RHEL/SUSE 仅作能力探测与后续适配。

---

## 附录 B：状态与输出格式速查

### B.1 每个探针的返回记录

`id=<Gx-N> | object=<DISK-A/FS-A/...> | rc=<0/124/...> | status=<8 状态> | truncated=<true/false> | time=<UTC> | note=<截断/权限/缺失>`

### B.2 结论与证据的最低组合

- 「正常」：所需组齐全 + 对象存在 + 关系图一致 + 至少一源健康/事件证据 + 未检查项明确。
- 「异常」：对象 + 可定位证据 + 影响方向 + 建议级别；不自动实施。
- 「不确定」：两侧证据并列 + 缺口 + 补证路径；不写成正常或异常。
- 「不适用/工具缺失/无权限」：reason + 实际尝试的命令/错误摘要；不算作异常，但限制总体结论。

### B.3 最小变更提案模板

`目标：<别名>（原始身份二次核对项）；动作：<...>；级别：<L2-L4>；前置：<备份/快照/带外>；验证：<只读校验>；回滚触发：<...>；回滚步骤：<...>；复验：<...>；人工确认：<待确认>`

### B.4 只读执行顺序与停止点

G0 → G1 → G2 → G3 → G4 → G5 → G6 → G7 → G8。单命令 ≤8 秒，82 秒后不再启动新探针，88 秒停止采样，90 秒硬截止；超时/截断记录状态，不反复重试。任何新内核 I/O 错误、目标漂移、关键挂载消失、阵列开始重建或备份验证失败时立即停止后续步骤。

### B.5 安全边界与敏感路径

不读取原始磁盘块、`/etc/shadow`、SSH 私钥、LUKS 密钥；`/etc/crypttab` 只读结构和状态并脱敏。禁止 `mkfs`、`wipefs`、`fsck` 修复、分区写、`mount -a`、`umount -l/-f`、`swapon/swapoff`、`vgchange -ay`、`mdadm` 写操作、`cryptsetup open/close`、重启和故障注入。

### B.6 只读命令常见失败与对应状态

`Permission denied` → 无权限；`command not found` → 工具缺失；`timeout` → 超时或部分完成；设备不支持 SMART/VM 虚拟盘 → 不适用或不确定；对象不存在 → 不适用（附 reason）；输出截断 → 超时或部分完成，不能推断正常。

### B.7 审查清单

- [ ] 是否先核对 `/`、`/boot`、`/var`、`/home`、swap、加密卷与当前管理面？
- [ ] 是否把运行态、fstab/unit 意图和 UUID/PARTUUID 对齐？
- [ ] 是否区分 LVM thin/pool、mdraid 状态、只读与内核错误？
- [ ] 是否验证了备份/快照可恢复性与回滚复验步骤？
- [ ] 是否存在未检查、无权限、工具缺失或不适用项未写入结论？
- [ ] 是否保持 L0 只读，未把提案直接变成执行？

---

*本技能为 `dsh-ops-preset` Linux 存储管理只读技能；2026-12-25 L-01 已在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）隔离 VM 完成 T01–T12 动态只读批次（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pre-linux-storage-manager` 不存在，偏差见矩阵 §8；T01/T03/T05–T09/T11/T12 通过，T02/T04/T10 部分/环境阻断，整体未全量 PASS）；T13/T14 于 2026-12-25 新增，仅做静态设计与本地自检；此前 45 探针快速回归不替代矩阵结论。*

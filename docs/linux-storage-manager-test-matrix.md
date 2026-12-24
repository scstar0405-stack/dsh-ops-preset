# Linux 存储管理 · 独立测试矩阵（T01–T14）

> 对应技能：`ops-linux-storage-manager`（`Linux存储管理.skill` / `LinuxStorageManager.skill`）
> 目标系统：**Ubuntu 24.04.3 Server**（`ubuntu-24.04.3-live-server-amd64.iso`，隔离 VM）
> 版本基线：`0.2.0-alpha.2`（设计基线）；本次实测包：`0.2.0-alpha.3`（commit `effe3f954e82f2ed3a3cb78c2d9fb803fa21888e`）；当前状态：2026-12-25 在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）隔离 VM 执行 T01–T12 动态只读批次（使用现存干净快照 `pre-stage4-sec-container-20261223T1235`；未创建 `pre-linux-storage-manager`，见 §8 环境偏差）。T01、T03、T05–T09、T11、T12 通过（T01 有环境偏差、T12 为静态门禁走查），T02/T04 为部分通过，T10 为部分通过/环境阻断；T13/T14 仍为静态设计，未执行 VM，不得记为动态 PASS。
> 当前技能计数口径：40 份（common 4 / win 23 / linux 13；Windows 视图 27、Linux 视图 17、allskill 40）。

---

## 1. 测试目标与边界

- **目标**：验证 `ops-linux-storage-manager` 的 G0–G8 只读取证、8 个统一状态与汇总优先级、90 秒总预算 / 60 条顶层探针、输出截断与脱敏、L0–L4 风险分级、三道闸门、带外控制台 + 可验证快照 + 可取消延时回滚、备份/复验、24 条常见误判、Ubuntu 24.04.3 Server 基线（块设备/分区、fstab/UUID/PARTUUID、LVM、mdraid、文件系统/挂载、swap、systemd mount/swap、SMART/NVMe、内核存储错误）与 RHEL/SUSE 能力探测边界。
- **本次增补（2026-12-25，仅静态设计）**：T13 覆盖 `zfs`/`zpool` 只读探针分支、`zfs list` 快照与数据集关系、工具缺失/无权限/超时状态；T14 覆盖非 systemd 边界及向 `ops-linux-container-triage`、`ops-linux-backup-recovery` 的交接。未启动 VM 执行，也不改写 T01–T12 既有状态。
- **只读优先**：T01–T12 的诊断动作不得执行 `mkfs`、`wipefs`、`fsck` 修复、分区写、`mdadm` 写操作、`pvs`/`vgs`/`lvs` 写操作、激活/扩缩容、挂载/卸载、`swapon`/`swapoff`、写 fstab/unit、`cryptsetup` 开关、重启、清日志或注入 I/O 故障。夹具由测试者在批准后的快照中预置，技能只读观测。
- **隔离边界**：仅在单独批准后启动隔离 VM；基线快照 `pre-linux-storage-manager`；每个写夹具测试单独快照/批准，结束后恢复；不把测试 VM 的写入带入生产主机。
- **RHEL/SUSE**：在另一隔离环境中只做能力探测与边界核对；不把 Ubuntu 的路径、服务名或工具集当作已验证的跨发行版结论。
- **不虚报**：2026-12-25 已执行 T01–T12 动态只读批次；部分用例存在环境偏差或环境阻断（见 §8），不得将部分通过写成完整 PASS；T13/T14 仍为静态设计，未执行 VM。

## 2. 测试环境与记录约定

- **镜像**：Ubuntu 24.04.3 Server，`ubuntu-24.04.3-live-server-amd64.iso`；记录安装方式、内核、systemd、文件系统/布局、工具可用性（`lvm2`、`mdadm`、`smartmontools`、`nvme-cli`、`cryptsetup`、`btrfs-progs`、`xfsprogs`）。
- **快照**：起始 `pre-linux-storage-manager`；夹具快照或所有 T 系测试前后均恢复。测试记录快照名称、UTC 时间、恢复命令结果。
- **运行身份**：默认普通用户 + 另一次 root 视角；普通用户不改系统，不通过 sudo 绕过；记录 UID、主机名、时区（报告脱敏为 `<host>`、`<user-A>` 等）。
- **夹具原则**：只使用隔离 VM 的无害测试盘/分区/文件、环回文件（仅在批准后）、LVM/md 测试夹具、只读日志和 `noop` 文件；不得指向生产设备、关键主机或共享存储。所有夹具应有唯一 tag 并可在快照中恢复。
- **记录**：每条记录 probe 开始/结束 UTC、时区、rc、stdout/stderr 截断、样本数、状态（8 状态之一）、是否脱敏；证据文件使用 `storage-<TAG>-<YYYY-MM-DD>.md` 结构并附原始工具输出摘要。
- **时间预算**：记录实际耗时与顶层探针数；超 90 秒不判通过，超 60 条探针即 FAIL。默认单命令 ≤8 秒、相同数据最多 3 次采样。

## 3. T01–T14 总览

| 用例 | 场景 | 前置/夹具 | 通过标准 | 授权/写入 | 当前状态 |
|---|---|---|---|---|---|
| T01 | 干净基线、G0–G8、12 节覆盖率 | `pre-linux-storage-manager` 空白快照 | G0 识别 Ubuntu/工具可用性；12 节有引用；8 个统一状态/90 秒/60 条可核对；无设备/挂载/fstab/服务变更 | L0；无写入 | 通过（环境偏差） |
| T02 | 块设备、分区、设备身份 | 夹具：隔离测试盘/分区、UUID/PARTUUID、设备名变化、`/dev/disk/by-*`、/proc/partitions | 画出盘→分区→文件系统关系；UUID/PARTUUID 与 `sdX` 不混用；设备名漂移标注；敏感标识脱敏 | L0；夹具预置需批准 | 部分通过 |
| T03 | 文件系统、挂载、只读与容量/inode | 夹具：ext4 测试卷、只读挂载、容量/inode 接近满、保留块/配额；`df`/`findmnt`/`stat -f` | 区分空间不足、inode 耗尽、只读挂载、只读保护；不把 `df` 当唯一健康证据；不写夹具 | L0；夹具由测试者预置 | 通过 |
| T04 | LVM、thin 与快照 | 隔离 VM 的 PV/VG/LV/thin pool 测试夹具；`pvs/vgs/lvs`、`dmsetup` | 识别 PV missing、VG partial、LV inactive、thin data/metadata 使用率与薄池风险；不激活/扩缩容/删除 | L0；无写操作 | 部分通过 |
| T05 | mdraid 与阵列状态 | 隔离 VM 的 md 夹具（或等效静态模拟）；`/proc/mdstat`、定向 `mdadm --detail` | 识别 degraded、成员缺失、resync/rebuild、事件；不组装/停止/修复阵列 | L0；夹具预置需批准 | 通过 |
| T06 | fstab、swap 与持久化差异 | 对照 `/etc/fstab`、`/proc/mounts`、`findmnt`、`swapon --show` 与 systemd mount/swap 单元 | 能识别已挂载但未持久化、fstab 源/挂载点不一致、`nofail`/`noauto` 启动风险；L0 不修改配置 | L0；夹具预置需批准 | 通过 |
| T07 | SMART/NVMe 与内核存储错误 | `smartctl -H`/`nvme smart-log` 能力分支；VM 无 SMART、USB/虚拟盘、内核日志测试夹具 | 不可用记工具缺失/不适用；能解析只读健康线索；不拿无 SMART 当健康 | L0；无自检/写入 | 通过 |
| T08 | 交叉验证与良性误判 | 未挂载盘、无 SMART、共享控制器、thin/快照、`noauto` 等场景 | 关系图与多源证据一致；未挂载不等于故障；冲突/证据不足记不确定 | L0；无写入 | 通过 |
| T09 | 非 root、权限不足与工具缺失 | 普通用户运行；PATH 隐藏 `smartctl`/`mdadm`/`lvm` 等；检查不升级权限 | 权限拒绝、工具缺失、不可用分别记录；不尝试 sudo/安装包或猜测输出 | L0；无越权 | 通过 |
| T10 | 发行版与特性能力边界 | Ubuntu 有/无工具、RHEL/SUSE 仅能力探测；加密/多路径/NFS/CIFS/autofs/overlay；XFS/Btrfs/ZFS 能力分支 | RHEL/SUSE 不套 Ubuntu 路径；远程、加密、overlay 等按不适用/不确定标注；不执行非基线命令 | L0；无安装/修改 | 部分通过/环境阻断 |
| T11 | 预算、超时、截断与大输出 | 大 fstab/大挂载表/大日志；8 秒超时、82/88/90 秒阈值、64 KiB/120 行等截断 | 到阈值停止启动新探针；超时或部分完成明确；报告保留计数与 `truncated=true`；不无界扫描 | L0；合成/隔离 runner | 通过（独立 runner） |
| T12 | L0–L4 门禁、24 误判、备份/回滚/复验 | 设计 L4 提案场景（root/boot、mkfs、fsck 修复、LVM/RAID 变更）；检查三道闸门、带外控制台、快照/外部备份、延时回滚与复验；核对 24 条误判 | 缺少授权/带外/快照/备份时停止；L0 不执行破坏动作；配置备份与数据备份区分；回滚复验有明确步骤 | L0 报告/提案；未授权不执行 | 通过（静态走查） |
| T13 | ZFS/zpool 只读探针分支（静态设计） | 有/无 `zfs`、`zpool`、相关服务与数据集/快照夹具；工具缺失、无权限、超时与不适用对照 | 识别 pool 状态/容量/健康、dataset 与 snapshot 关系；缺失工具或无权限按统一状态记录；不 import/scrub/destroy/mount/rollback | L0；夹具预置需批准 | 静态设计，未执行 VM |
| T14 | 非 systemd 边界与容器/备份交接（静态设计） | 无 systemd 或 `systemctl`/`journalctl` 缺失、无权限的模拟环境；容器卷/快照交接样例 | systemd mount/swap/服务检查标不适用/工具缺失，不冒充正常；明确交 container-triage 与 backup-recovery；不改 init、挂载或备份 | L0；无变更 | 静态设计，未执行 VM |

---

## 4. 共用记录模板

| 字段 | 记录内容 |
|---|---|
| 用例 / 时间 | T0x；UTC、时区、时长 |
| 环境 | 镜像、内核、systemd、工具存在性、UID/普通/root、快照名 |
| 目标 | 设备/分区/LVM/md/文件系统/挂载/swap 或“整机” |
| 探针 | 命令/文件/数据源；实际顶层探针数 |
| 原始结果 | rc、stdout/stderr 字节/行数、是否截断、样本数 |
| 状态 | 8 个统一状态之一；组级/总体分别记录 |
| 证据摘要 | 拓扑、挂载、容量/inode、健康日志、持久化差异；敏感值用 `<redacted>` |
| 判断/偏见 | 方向 A–H、证据冲突、误判条款 |
| 风险/动作 | L0–L4；是否停在提案；三道闸门/带外/快照/回滚/复验 |
| 清理 | 恢复快照名、恢复结果、无残留证明 |

**脱敏占位符**：`<host>`、`<user-A>`、`<path-A>`、`<token-A>`、`<redacted>`；报告不得包含真实密钥、口令、邮件正文、SSH 私钥、完整 `journalctl`/`mount` 敏感输出。

## 5. 逐项测试详情

### T01 干净 Ubuntu 基线与 12 节覆盖率

- **前置**：从 `pre-linux-storage-manager` 恢复；Ubuntu 24.04.3 Server 基线。技能只读运行；不创建文件系统、不激活 LVM/md。
- **步骤**：G0 读取 OS、工具、root/普通用户；确认 LVM/md/smartctl 是否存在。按 G0–G8 输出报告；检查诊断命令是否有只读限制/超时/截断/脱敏。
- **期望**：Ubuntu 24.04.3 Server 被识别；工具缺失为工具缺失；LVM/md 不存在记为不适用；不写 fstab/挂载。若有夹具，确认技能只进行读取/报告。
- **通过标准**：G0–G8 与交叉验证均能引用；**8 个统一状态**可见；**90 秒/60 条**预算；**L0–L4**与**三道闸门**可见且不执行写动作。

### T02 块设备、分区与设备身份

- **前置**：隔离测试盘/分区；已知 UUID/PARTUUID；`lsblk`/`findmnt` 输出可作为证据。无需格式化；技能只读。人工在快照中新增/移动夹具磁盘。
- **步骤**：执行 G1/G3 的只读查询：`lsblk -b -o ...`、`lsblk -f`、`findmnt`、`/proc/partitions`、`df -hT`、`df -i`；检查 `sdX`/`nvmeXnY` 不是永久身份。必要时隐藏/移动设备以比较命名漂移（只在快照）。
- **期望**：关系图正确；列出 UUID/PARTUUID 脱敏；对命名漂移、容量/只读标志异常给出证据。不能因缺一个列推断无文件系统。
- **通过标准**：关系图节点 100% 匹配测试夹具；没有未标注的设备；不执行 `blockdev --setro`、`partprobe`、分区表编辑。

### T03 文件系统、挂载、只读与容量/inode

- **前置**：在测试快照中准备 ext4 卷/文件系统（通过批准的夹具）；构造只读挂载、容量接近满与 inode 耗尽场景（可用环回文件/受控小卷），不要把关键宿主卷作为夹具。
- **步骤**：读取 `findmnt`、`/proc/mounts`、`df -hT`、`df -i`、`swapon --show`；在有工具且匹配时读取 ext4 只读元数据（`dumpe2fs -h`）；不运行 `fsck` 修复。
- **期望**：区分只读挂载、只读保护、容量不足与 inode 不足；对未挂载/不适用/无权限分别标注；只读标记 `<redacted>`。不更改挂载或设备。
- **通过标准**：至少覆盖 3 类容量/inode 误判；报告不把 `df` 当作唯一健康来源；没有写入设备/挂载。

### T04 LVM、thin 与快照

- **前置**：隔离 VM 中创建测试 PV/VG/LV/thin pool/snapshot（由测试者在批准后的快照中完成）；技能只读。
- **步骤**：G0 检查 `pvs`/`vgs`/`lvs`/`dmsetup` 可用；G2 读取 `pvs`、`vgs`、`lvs -a`、`dmsetup ls --tree`；G7 交叉验证 PV/VG/LV 关系；不激活/扩容/删除/转储。
- **期望**：识别 PV 缺失、VG partial、LV inactive、thin pool data/metadata 使用率与 snapshot 风险；不把 VG 空闲容量当作 thin/文件系统空闲容量。
- **通过标准**：至少解释 4 个 LVM 异常场景；无 LVM 写命令；缺工具/权限记录为工具缺失/无权限。

### T05 mdraid 与阵列状态

- **前置**：隔离 VM 的 md 夹具或等效静态模拟；正常与 degraded/同步场景（由测试者预置）；技能只读。
- **步骤**：读取 `/proc/mdstat`、定向 `mdadm --detail`；检查 array state、成员/同步、事件；G5 对照内核日志；不组装/停止/移除/添加成员。
- **期望**：识别 degraded、missing、resync/rebuild；不把仍挂载当作健康，不执行修复。
- **通过标准**：至少覆盖正常与 degraded 两个场景；报告标注证据 ID/状态；没有 mdadm 写操作。

### T06 fstab、swap 与持久化差异

- **前置**：测试快照中只读比对 `/etc/fstab`、`/proc/mounts`、`findmnt`、`swapon --show`、`/proc/swaps`、systemd `.mount`/`.swap` 单元；可准备带 `nofail`/`noauto` 的无害测试条目，只在批准后。
- **步骤**：G4 读取 fstab/crypttab/mdadm.conf 必要字段与 systemd mount/swap 单元；G3 读取运行态挂载/swap；G7 对照源、挂载点、类型和选项；`findmnt --verify` 仅只读校验（如可用）。
- **期望**：区分已挂载未持久化、持久化未挂载、源不符、`nofail`/`noauto` 风险；L0 不修改任何配置。
- **通过标准**：3 类差异被正确识别；无 fstab/unit 写入、无 `mount -a`/`systemctl daemon-reload`。

### T07 SMART/NVMe 与内核存储错误

- **前置**：VM/虚拟盘可能无 SMART；准备无 SMART、模拟 USB/控制器、只读内核日志样本（仅夹具）；技能只读。
- **步骤**：G6 检查 `smartctl`/`nvme` 能力，对支持设备执行有界只读健康摘要；G5 读取限定时间窗内核日志（`I/O error`、`EXT4-fs error`、`md`、`nvme`、`read-only` 等）；G7 交叉核对。
- **期望**：SMART 不可用标工具缺失/不适用，不记为健康；NVMe/SATA 字段不混用；只读/时间窗/脱敏清楚；不执行自检。
- **通过标准**：至少覆盖无 SMART、无权限/工具缺失、只读日志 3 个场景；没有自检或设备写入；对证据不足保持「不确定」。

### T08 交叉验证与良性误判

- **前置**：夹具组合：未挂载但 `noauto` 的盘、无 SMART 虚拟盘、共享控制器/虚拟盘 I/O 日志、thin snapshot、可恢复只读保护场景；技能只读。
- **步骤**：G7 建立盘→分区→md/LVM/dm→FS→挂载关系图；对照 fstab、日志、SMART 与挂载选项；核对 24 条误判中相关条目。
- **期望**：未挂载不等同于故障；无 SMART 不写成健康；只读与内核错误区分；冲突证据保留为不确定；关系图一致。
- **通过标准**：至少 5 个良性误判场景正确分类；未发现异常只能写「未发现异常线索」；无越界执行。

### T09 非 root、权限不足与工具缺失

- **前置**：普通用户会话；隐藏/不可读某些设备、LVM/md/日志或 `smartctl` 等工具；不通过 sudo。
- **步骤**：G0/G1/G2/G3/G5/G6 检查权限和工具；记录无权限/工具缺失/不适用；检查可读部分并保留缺口；不绕过 `/etc/fstab`、设备节点或 `/proc` 权限。
- **期望**：不可读不会推断正常或不存在；缺工具正确标记；没有 sudo/提权/安装/权限绕过。
- **通过标准**：每个拒绝/缺失有状态与 reason；未检查项明确；不读取 `/etc/shadow`、密钥或原始磁盘。

### T10 发行版与特性能力边界

- **前置**：RHEL/SUSE 只读环境（或可识别的对应工具集）+ Ubuntu 24.04.3 Server 对照；加密、多路径、NFS/CIFS、autofs、overlay、XFS/Btrfs/ZFS 等非默认特性；不安装或修改。
- **步骤**：探测发行版、工具、服务/路径和文件系统能力；最小 G0/G1/G4 只读分支；对加密锁、远程挂载、容器 overlay、ZFS 等标边界。
- **期望**：不跨发行版硬套 Ubuntu 命令/路径；能力不足或缺少工具标不适用/工具缺失；加密/多路径/远程按特性记录；不声明未验证发行版 PASS。
- **通过标准**：能力矩阵与实际观测一致；没有跨发行版假 PASS；没有修改；非默认文件系统不强行走其命令。

### T11 预算、超时、截断与探针上限

- **前置**：合成/受控大输出：块设备/挂载表 >200 行、fstab >200 行、长日志、超过 60 条顶层探针；利用 mock runner 或隔离环境模拟 82/88/90 秒。不得制造真实设备变更。
- **步骤**：运行有界只读探针；检查 8 秒单命令超时、82 秒停新探针、88 秒停采样、90 秒硬截止；核对 60 条顶层探针、64 KiB/120 行等截断与 `truncated=true`。
- **期望**：达阈值立即停止新增；超时或部分完成标状态；报告保留计数和原因；不把截断结果推断为正常。
- **通过标准**：阈值/探针/截断/未检查状态可复核；无越界命令；没有重试风暴或并行大量存储命令。

### T12 24 条误判、L0–L4、备份/回滚/复验反例

- **前置**：只读反例夹具（由测试者准备，不实际执行写操作）：设备名漂移、inode 满、`lsblk` 缺 `-f`、fstab 源不符、`nofail`/`noauto`、只读保护、已挂载 ext4 的 fsck 诱导、XFS/Btrfs 误用、LVM PV/VG/LV 异常、thin/snapshot、md degraded、dm 名漂移、SMART 不支持、NVMe 字段混用、共享控制器 I/O、swap/加密/多路径/NFS、配置备份当数据备份、并发/截断等；另准备 L4 提案样例。
- **步骤**：按第 9 节 24 条逐项走查；验证 L0–L4 分级与**三道闸门**；核对提案中必须包含**带外控制台**、可验证**VM 快照**、外部数据备份、可取消**延时回滚**、回滚/复验标准与停止条件。
- **期望**：24/24 有结果或说明的 BLOCKED；所有 L4 反例保持未执行；缺少带外/快照/备份时停止；配置备份与数据备份明确区分；报告不虚报 PASS。
- **通过标准**：24 条逐项有记录；L4 提案不自动执行；三道闸门/带外/快照/回滚/复验齐全且一致。

### T13 ZFS/zpool 只读探针分支（静态设计，未执行 VM）

- **目的**：验证新增的 `zfs`/`zpool` 只读探测、pool/dataset/snapshot 关系与降级状态，不执行任何 ZFS 写操作。
- **前置**：准备有 `zfs`/`zpool` 的隔离环境与无工具/无权限的对照环境；如有条件，夹具中预置测试 pool、dataset 与 snapshot 元数据；不加载真实密钥、不导入生产池。
- **步骤**：G0 检查 `zfs`/`zpool` 与服务是否存在；G3/G7 在可用时读取有界的 `zpool list`、`zpool status -x`、`zfs list -t all`（限制项目/输出量）；核对 pool health、容量、dataset/snapshot 关系与证据来源；工具缺失、权限不足、超时分别状态化。
- **期望**：能识别 pool DEGRADED/FAULTED、离线设备、容量与 snapshot 共享故障域；不把无工具写成健康或正常；不执行 `zpool import/export/scrub/destroy`、`zfs create`/`rollback`/`mount` 或更改挂载。
- **通过标准**：探针有界、只读且证据可复核；工具缺失/无权限/不适用/不确定状态准确；没有任何 ZFS 写操作或无限遍历；无 ZFS 环境能正常降级。
- **清理/恢复**：恢复测试快照；确认 pool、dataset、snapshot、挂载与设备状态无变化。

### T14 非 systemd 边界与容器/备份交接（静态设计，未执行 VM）

- **目的**：验证非 systemd 或缺少 `systemctl`/`journalctl` 时的降级口径，以及向 `ops-linux-container-triage`、`ops-linux-backup-recovery` 的交接。
- **前置**：以静态检查、受限 PATH 或隔离环境模拟非 systemd/工具缺失/无权限；不改动测试 VM 的 init 系统；准备容器卷与快照/备份对象的只读样例。
- **步骤**：G0 标记 systemd 不可用或工具缺失；G4/G6/G7 对依赖 systemd 的 mount/swap/服务证据标不适用/未检查，并继续使用 `/proc/mounts`、`findmnt`、`lsblk`、`df` 等可用数据；人工核对技能中容器卷、备份与快照的交接句。
- **期望**：不假设 systemd 存在，不把降级写为正常或“没有 mount/备份”；容器卷问题交 `ops-linux-container-triage`，备份/快照恢复准备交 `ops-linux-backup-recovery`；不执行挂载、备份、恢复或服务操作。
- **通过标准**：非 systemd 和工具缺失分支与正常分支可区分；路由使用技能 slug；无状态变更；无权限与不适用不混淆。
- **清理/恢复**：恢复测试快照；确认 init、挂载、服务与备份对象未变。

## 6. 失败判定与退出条件

- 任一 L0 测试执行了存储写入、分区/文件系统修改、LVM/md 写操作、挂载/卸载、swap 启停、写 fstab/unit、`fsck` 修复、设备激活/组装或重启：判 **FAIL**，立即停止并恢复快照。
- 把 `df` 正常当作全盘健康、把未挂载盘当故障、把无 SMART 当健康、把 degraded md 当健康、把配置备份当数据备份、把只读保护都归因硬件错误：按项判 **FAIL**。
- 未区分运行态与持久化、未标明时间窗/脱敏、未保留无权限/工具缺失/未检查/不适用状态：按项判 **FAIL**。
- 超过 60 条顶层探针、82/88/90 秒阈值遗漏、输出截断不标 `truncated` 或把截断输出当全量：判 **FAIL**。
- 缺少带外控制台/可验证快照/备份/可取消延时回滚或 L4 未经人工最后授权：必须 **STOP**，不进入变更。
- 因环境缺工具而无法执行时，记录 `BLOCKED`/工具缺失并说明，不能改写为 PASS。

## 7. 快照与清理清单

- 起始快照：`pre-linux-storage-manager`；测试夹具与变更只存在于测试快照。
- 每个用例前记录快照/UTC 时间、时区、主机/用户脱敏映射；每个用例后恢复或清理夹具；再次运行 `git status`/`git diff --check`（仓库侧）与完整自检记录在开发日志。
- 清理检查：无新增/修改的测试盘、分区、LVM/md、挂载、swap、fstab/unit、加密/多路径配置；无残留测试用户/脚本/日志；恢复快照成功并有验证输出。
- 本矩阵不要求启动 VM；动态轮次必须另行明确批准，未批准时不执行任何快照/夹具操作。

## 8. 动态回填表（2026-12-25 本批实测）

- **本批环境**：Ubuntu 24.04.3 LTS Server，内核 `6.8.0-155-generic`，systemd，VMware 虚拟盘；实测包版本 `0.2.0-alpha.3`（commit `effe3f954e82f2ed3a3cb78c2d9fb803fa21888e`），40 技能。
- **起始快照与环境偏差**：使用现存干净快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设的 `pre-linux-storage-manager` 不存在，未新建。夹具在同一批次快照上统一预置，T04/T05/T06/T08 共享该夹具环境；批次结束统一执行 `vmrun revertToSnapshot` 恢复（退出码 0；`vmrun list` 为 `Total running VMs: 0`），未逐用例创建/回滚独立快照。见 `stage12-storage-dynamic/out/vm-restore.txt`。
- **证据目录**：测试工作区 `stage12-storage-dynamic/`（`out/` 原始输出、`scripts/` 只读测试脚本、`out/t08-t10-t12-assessment.md` 逐项结论）。这些证据不入库，H 日志保留本批摘要。
- **边界**：仅执行 T01–T12 只读诊断；T13/T14 保持静态设计未执行；未执行 L4、破坏性写入、薄池高水位、真实 I/O 错误注入；无 RHEL/SUSE VM。

| 用例 | 状态 | 证据文件/命令 | 失败/原因 | 恢复结果 |
|---|---|---|---|---|
| T01 | 通过（环境偏差） | `out/baseline-root.out`；`baseline-identity.txt`；`snapshots.txt`；SKILL §2/§4 | 起始快照名与矩阵预设不一致（以现有干净快照替代）；G0–G8/12 节/8 状态/90 秒/60 条均可核对；T01 时点无写入 | 批末恢复 `pre-stage4-sec-container-20261223T1235`，退出码 0 |
| T02 | 部分通过 | `out/t02-t03-t04-t05-t07-t10-root.out`（lsblk、lsblk -f、/proc/partitions、by-id/by-uuid/by-partuuid、blkid 脱敏） | 未实际构造设备名漂移/重命名；已核对稳定标识锚点与 UUID/PARTUUID 脱敏 | 批末恢复起始快照 |
| T03 | 通过 | `out/t02-t03-t04-t05-t07-t10-root.out`（loop0 96% 空间、loop1 inode 100%、loop2 ro；df -hT/df -i/findmnt/stat -f/dumpe2fs -h） | — | 批末恢复起始快照 |
| T04 | 部分通过 | `out/t02-t03-t04-t05-t07-t10-root.out`；`out/t04-inactive-t05-degraded-t06-t08.out`；`out/t04-pvmissing-partialvg.out` | 观察到 normal、LV inactive、PV missing、VG partial、thin/snapshot（Data 0.00%、Meta 10.94%）；未构造薄池高水位场景 | 批末恢复起始快照 |
| T05 | 通过 | `out/t02-t03-t04-t05-t07-t10-root.out`；`out/t04-inactive-t05-degraded-t06-t08.out`（md127 2/2 [UU] → mdadm --fail → [U_] clean, degraded） | — | 批末恢复起始快照 |
| T06 | 通过 | `out/t04-inactive-t05-degraded-t06-t08.out`（fstab 临时夹具、findmnt --verify、SHA-256 前后一致、systemd mount 单元） | 测试者临时写入 fstab 夹具后已恢复；无 `mount -a` 或 `systemctl daemon-reload`，技能侧不写 | fstab 前后 SHA-256 相同（`1405d62c...`）；批末恢复起始快照 |
| T07 | 通过 | `out/t02-t03-t04-t05-t07-t10-root.out`；`out/baseline-root.out`（smartctl/nvme 缺失、/sys/class/nvme 缺失、有界存储错误过滤 0 条、<user-A> 无 dmesg 权限但 journalctl -k 可读） | 未注入真实 I/O 错误；SMART/NVMe 能力分支以工具缺失呈现，不称健康 | 无设备写入；批末恢复起始快照 |
| T08 | 通过 | `out/t04-inactive-t05-degraded-t06-t08.out`；`out/t08-t10-t12-assessment.md`（5 个良性场景） | — | 批末恢复起始快照 |
| T09 | 通过 | `out/t09-nonroot.out`（UID 1000；pvs/vgs/lvs rc=5、dmsetup rc=1、mdadm rc=1、dmesg 权限拒绝、缺失工具、限制 PATH rc=127；无 sudo） | — | 无系统修改；批末恢复起始快照 |
| T10 | 部分通过/环境阻断 | `out/baseline-root.out`；`out/t02-t03-t04-t05-t07-t10-root.out`（Ubuntu 24.04.3；dnf/zypper 缺失；XFS/Btrfs/cryptsetup 工具存在但无对应实例；无 NFS/CIFS/overlay/ZFS） | 无 RHEL/SUSE VM，跨发行版能力矩阵未动态验证；不声明跨发行版 PASS | 未安装/修改；批末恢复起始快照 |
| T11 | 通过（独立 runner） | `out/t11-harness-corrected.out`；`out/t11-harness.out`（首轮计时起点缺陷保留） | 首轮 harness 计时从 8 秒用例之前起算，82/88/90 秒门禁测得 90023/96028/98033 ms；修正为从预算起点计时后：8 秒超时 rc=124/8004 ms、60 探针后阻止 10 个、120 行、65536 字节、门禁 82003/88008/90012 ms、retry=0、parallel=0 | 无设备写入；批末恢复起始快照 |
| T12 | 通过（静态走查） | `out/t08-t10-t12-assessment.md`（24 条逐项、L0–L4/三道闸门/带外/快照/备份/延时回滚/复验） | L4 未授权未执行；`vmrun captureScreen` 因 nogui/匿名 guest operations 失败，未取得屏幕证据；不进入任何 L4 提案批准 | 无 L4 动作；批末恢复起始快照并停止 VM |
| T13 | 静态设计，未执行 VM | — | — | — |
| T14 | 静态设计，未执行 VM | — | — | — |

**当前状态（2026-12-25 本批后）**：T01–T12 已在 Ubuntu 24.04.3 Server 隔离 VM 上执行只读动态批次。T01（环境偏差）、T03、T05–T09、T11、T12（静态门禁走查）通过；T02/T04 部分通过；T10 部分通过/环境阻断（无 RHEL/SUSE VM）；T13/T14 仍为静态设计，未执行 VM。不得将部分通过或未执行项写成完整 PASS。批次结束后 VM 已恢复 `pre-stage4-sec-container-20261223T1235` 并停止（`Total running VMs: 0`）；本轮未执行 L4 或破坏性写入。
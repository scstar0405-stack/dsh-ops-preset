---
name: ops-win-storage-manager
description: "Windows 存储管理（Windows 10/11 桌面版，PowerShell 5.1 基线）：按 G0–G8 对磁盘、分区、卷、挂载点、文件系统、SMART / Storage Reliability 与 Storage Spaces 做 L0 只读取证，区分容量、介质、文件系统、布局与控制器/驱动故障，并交付 L0–L4 控制门禁；总预算 90 秒、顶层探针 ≤60，使用 8 个统一状态与 <redacted> 脱敏。加载即授权 L0；初始化、格式化、清除磁盘、分区增删改、磁盘联机/脱机/只读切换、chkdsk /f 或 /r、Storage Spaces 结构变更、驱动或固件动作按 L0–L4 定级并走三道闸门，高危变更须带外控制台、可验证 VM 快照与可取消延时回滚。仅在用户点名 Windows存储管理.skill / WindowsStorageManager.skill / ops-win-storage-manager，或明确询问磁盘、分区、卷、挂载点、文件系统健康、SMART、Reliability、Storage Spaces 排查时加载正文。与 ops-win-newpc-check、ops-win-perf-triage、ops-win-share-acl、ops-win-security-audit、ops-win-service-manager、ops-win-scheduler 明确分工；Windows Server 2022/2025 未覆盖，当前无 Windows 11 镜像，Windows 11 未实测。"
---

# Windows 存储管理（ops-win-storage-manager）

## 这是什么

这是一份 **Windows 10/11 桌面本机磁盘、分区、卷、文件系统与 Storage Spaces 的 L0 只读取证与变更门禁技能**。它回答四个问题：

1. 当前磁盘、分区、卷和挂载点是什么关系，启动盘/系统盘、页面文件/转储盘和普通数据盘分别是谁？
2. 问题更像容量不足、介质/链路异常、文件系统问题、分区布局问题、Storage Spaces 分层问题，还是控制器/驱动/服务线索？
3. 证据之间是否一致：`Get-Disk`、`Get-Partition`、`Get-Volume`、`Get-PhysicalDisk`、`Get-StorageReliabilityCounter`、Storage Spaces cmdlet、事件日志和启动链能否互相印证？
4. 下一步是补 L0 证据、转交容量/性能/安全/共享技能，还是形成带备份、回滚与复验标准的 L1–L4 变更提案？

它只读本机存储配置、健康、容量、事件与只读元数据，不连接远程主机，不读取文件正文、分区原始内容、BitLocker 恢复密钥、密码或凭据库，不初始化、格式化、清除、重分区或调整磁盘状态。Windows Server 2022/2025 未覆盖；当前没有 Windows 11 镜像，Windows 11 未实测；不把 Windows 10 结果外推到 Windows 11 或 Server。

- **加载即授权 L0**：只读查询、只读 CIM/WMI、限窗事件查询、只读元数据检查、脱敏与报告不需要重复询问；只读不等于授权修改存储。
- **结论先行**：第一段给出方向、已验证证据、未验证项和下一步；命令、原始字段与长证据放后面。
- **对象分层**：磁盘、分区、卷、物理盘、Storage Spaces 池、虚拟盘、文件系统、控制器/驱动/服务、事件是不同对象；不把单一层的 Healthy 当作所有层正常。
- **证据带状态**：每组和关键子项使用 8 个统一状态（正常、异常、不确定、未检查、无权限、不适用、工具缺失、超时或部分完成）；空输出、无事件、读受限、工具缺失和预算耗尽分别标记。
- **报告与证据**：报告命名 `storage-WIN-<DATE>.md`；受控证据目录为 `%ProgramData%\ops-win-storage-manager\evidence\<UTC>-<ID>\`；备份目录为 `%ProgramData%\ops-win-storage-manager\backups\<UTC>-<ID>\`。聊天和公开报告只留最小必要、脱敏后的证据；原始输出不进入仓库或公开报告。
- **证据保存与变更分离**：只读查询只写证据目录；备份目录不覆盖已有文件。本轮只读不执行修复、联机、清盘或重分区命令。
- **未覆盖边界**：远程主机、群集共享卷/Cluster Shared Volumes、SAN/iSCSI 阵列、硬件 RAID 控制器管理界面、厂商专属固件工具、BitLocker 恢复流程、文件内容恢复、Server 存储角色不在本技能承诺范围；Windows 11 未实测，静态实现和测试矩阵不代表动态验收。
- **与其他技能分工**：`ops-win-newpc-check` 负责新机/二手设备基线；`ops-win-perf-triage` 负责 I/O 延迟、争用与性能采样；`ops-win-sysdisk-clean` 与 `ops-win-fulldisk-clean` 负责容量清理；`ops-win-share-acl` 负责共享与 ACL；`ops-win-security-audit` 负责 BitLocker/TPM/Secure Boot/Device Guard 与安全基线；`ops-win-service-manager` 负责存储相关服务/驱动生命周期；`ops-win-scheduler` 负责计划任务来源与调度。本技能专注 **存储对象关系、健康/容量/介质/文件系统/布局故障分层和变更门禁**。

---

## 1. 结论卡与分流

先写一句固定结论：

> **结论**：方向 `<A–I>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证、分流到其他技能或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 容量不足或清理问题** | 卷空间少，但没有介质/文件系统故障证据 | G2 容量/卷类型 × G4 健康 × G6 容量相关事件 | 先分流 `ops-win-sysdisk-clean` / `ops-win-fulldisk-clean`；不因空间少直接判磁盘损坏 |
| **B. 磁盘/分区布局异常** | 磁盘离线、只读、分区丢失、未分配空间、启动/系统盘标记异常 | G1 磁盘/分区 × G0 权限 × G6 事件 | 区分策略性离线、控制器问题、布局配置与故障；布局变更走 L1–L4 提案 |
| **C. 卷、挂载点、盘符或文件系统类型异常** | 卷未挂载、盘符消失、挂载路径错误、文件系统/卷类型不符 | G2 卷/挂载 × G1 分区 × 平台信息 | 用对象标识而非单一盘符判断；挂载/盘符变更走 L2–L4 |
| **D. 文件系统状态异常** | 只读、脏位、文件系统事件或健康状态异常 | G3 文件系统状态 × G6 Ntfs/卷事件 × G0 权限 | 只读状态只作证据；`chkdsk` 修复与扫描不是 L0 探针，按 L3/L4 提案 |
| **E. 介质或链路健康风险** | SMART/Reliability 温度、磨损、读写错误、预测失败等异常 | G1 物理盘 × G4 Reliability 计数 × G6 存储事件 | 不凭单点数值定性；增量/时间趋势/交叉证据；物理介质修复转厂商/基础设施 |
| **F. Storage Spaces 分层异常** | 池、虚拟盘、成员盘健康不一致，或 provider 不报数据 | G5 池/虚拟盘/物理盘 × G6 事件 × G0 工具 | 按池→虚拟盘→成员盘分层；结构变更属 L4，只输出提案 |
| **G. 控制器、驱动、服务或启动链线索** | 存储控制器、驱动、服务、启动配置异常或设备错误 | G6 事件/设备/服务 × G1/G4 交叉 | 服务生命周期分流 `ops-win-service-manager`；驱动/固件动作走 L4 |
| **H. 风险、加密或权限问题** | BitLocker/TPM、访问权限、共享路径或安全暴露面 | G2/G3/卷属性 × 专项技能 | BitLocker/TPM/Secure Boot 转 `ops-win-security-audit`；共享/ACL 转 `ops-win-share-acl` |
| **I. 暂缓判定 / 需要补证** | 权限、工具、事件历史、预算或证据矛盾导致无法定因 | 各组状态 × 未检查项 × 时间线缺口 | 列出补证命令与所需权限；进入 L1–L4 提案前过三道闸门 |

**分流顺序**：

1. 先确认问题属于存储对象、容量、I/O 性能、共享权限、加密安全、服务还是启动链。性能/卡顿走 `ops-win-perf-triage`；容量清理走 `ops-win-sysdisk-clean` / `ops-win-fulldisk-clean`；共享与 ACL 走 `ops-win-share-acl`；安全/加密走 `ops-win-security-audit`；服务走 `ops-win-service-manager`；计划任务走 `ops-win-scheduler`。
2. 先跑 G0，确认 Windows 10/11 桌面、PowerShell、权限、Storage/PnP 模块、时区和平台边界。Server 出现时写 `未覆盖(reason=server_not_covered)`；Windows 11 未实测如实写明。
3. 对象定位以 **磁盘号 + 分区号 + 卷唯一标识/挂载点** 为主，盘符只是展示字段；不假设 Disk 0 永远是系统盘。
4. 先看容量和布局（A/B），再看卷/文件系统（C/D），再看介质与 Storage Spaces（E/F），最后用事件、控制器与驱动交叉（G）；安全/加密线索转 H，证据不足走 I。
5. 任何初始化、格式化、分区增删改、磁盘联机/脱机/只读切换、文件系统修复、Storage Spaces 结构或驱动/固件动作，退出 L0，按第 5 节生成单对象变更提案并过 `ops-change-safety` 三道闸门。`ops-win-storage-manager` 自己不执行写操作。
6. 已有 `ops-win-newpc-check` 或安全管理报告时，先复用其中健康/加密摘要，避免重复全量采集；本技能补存储对象关系、故障分层和变更门禁。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 L0 只读白名单与禁止项

**默认允许的 L0**：

- `Get-Disk`、`Get-Partition`、`Get-Volume`、`Get-PhysicalDisk`、`Get-StorageReliabilityCounter`、`Get-StoragePool`、`Get-VirtualDisk`、`Get-StorageTier`（模块/provider 可用时）；
- `Get-CimInstance Win32_DiskDrive`、`Win32_DiskPartition`、`Win32_LogicalDisk`、`Win32_PhysicalDisk`、`Win32_DiskDriveToDiskPartition`、`Win32_LogicalDiskToPartition`、`Win32_PnPEntity`；
- `Get-PnpDevice`、`Get-Service`、`Get-Process`、`Get-WinEvent`（有界时间窗和最大条数）、`Get-CimInstance Win32_OperatingSystem`、`Get-Command`、`Get-Module`、`Get-TimeZone`、`whoami /user`、`whoami /groups`；
- `fsutil dirty query <卷>`、`fsutil fsinfo volumeinfo <卷>` 等只查询；只读文件元数据、`Test-Path`、卷/分区/磁盘属性的只读检查；
- 在批准的受控证据目录保存脱敏报告、摘要、事件片段与哈希；原始输出不进入仓库或公开报告。

**L0 中禁止**：

- `Format-Volume`、`Clear-Disk`、`Initialize-Disk`、`New-Partition`、`Resize-Partition`、`Remove-Partition`、`Set-Partition`、`Set-Disk`（尤其 `-IsOffline` / `-IsReadOnly`）、`Add-PartitionAccessPath`、`Remove-PartitionAccessPath`；
- `Repair-Volume`、`chkdsk`（包括 `/scan`、`/f`、`/r`、`/spotfix`）、`Optimize-Volume`、`Defrag`、`diskpart` 写入命令、`mountvol` 修改命令；
- `New-VirtualDisk`、`New-StoragePool`、`Remove-VirtualDisk`、`Remove-StoragePool`、`Set-StoragePool`、`Set-VirtualDisk`、`Repair-VirtualDisk`、`Resize-StorageTier`、`Optimize-StoragePool`、Storage Spaces 结构或成员状态变更；
- `Update-StorageFirmware`、`Update-StorageProviderCache`、驱动/固件安装卸载、控制器管理界面写入、注册表/启动配置写入；
- BitLocker 解密、挂起保护、恢复密钥导出、TPM 清除、`Clear-Tpm`、`Reset-Tpm` 等安全/加密写操作；
- 执行文件恢复、磁盘镜像写入、原始扇区读取、读取文件正文或分区原始内容；无界枚举整个磁盘/全量事件日志、长时间连续计数器、长时间压力测试；
- 伪只读：为验证故障而创建 VHD/VHDX 并挂载、启动 `chkdsk` 预检、切换 Offline/Online、修改页面文件或转储配置、重启服务、清理事件日志、格式化测试盘。

### 2.2 8 个统一状态与汇总优先级

| 状态 | 定义（存储语境） | 示例 |
|---|---|---|
| **正常** | 所需观测项都有命令证据，对象关系、状态、容量和历史一致 | 系统盘/数据盘布局与 `Get-Volume` 一致，健康与事件无可复核矛盾 |
| **异常** | 有可复核证据指向失败、缺失或配置矛盾 | 分区表缺失且卷不可访问；磁盘离线且系统盘不可读；卷只读且有对应事件 |
| **不确定** | 已有证据不足以定因，或字段矛盾但缺少时间线/权限补全 | `HealthStatus=Healthy` 但事件有介质错误；无 SMART 数据且无权限验证 |
| **未检查** | 预算、探针上限或执行顺序导致该项没有执行 | 剩余预算不足，未查询事件日志；磁盘超过 64 条上限 |
| **无权限** | 读取 Storage/PnP/事件/卷元数据时访问受限或返回错误 | 标准用户读不到某些事件；Storage provider 拒绝访问 |
| **不适用** | 对象/版本/配置确定没有该项，且有依据 | 系统没有 Storage Spaces 池；没有可用的 Reliability 计数器 |
| **工具缺失** | 必需 cmdlet、模块、provider 或事件提供者不可用 | `Get-Disk` 模块缺失；`Get-StorageReliabilityCounter` 不存在；`Get-WinEvent` 不可用 |
| **超时或部分完成** | 命令/组超时、输出截断、对象上限到达或结果不完整 | 64 盘、256 分区、128 卷上限；单次事件 30 条；命令超时 |

汇总优先级：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常**。`不适用`不拉低正常结论；只有全部关键子项都有明确依据时才把整项标为不适用。不得把“未检查”写成正常，也不得把“无权限”写成“没有”或“卷不存在”。

### 2.3 总预算、组预算与剩余时间

整轮总预算 **90 秒**、顶层只读探针 **≤60** 条。G0–G8 预算：

| 组 | 关注点 | 秒 | 探针上限 |
|---|---|---:|---:|
| G0 | 环境、权限、工具、平台边界 | 5 | 4 |
| G1 | 磁盘与分区布局、离线/只读/启动/系统标记 | 12 | 8 |
| G2 | 卷、挂载点/盘符、容量、文件系统类型 | 12 | 8 |
| G3 | 文件系统状态、脏位、只读与健康 | 12 | 8 |
| G4 | SMART / Storage Reliability 与预测失败 | 10 | 7 |
| G5 | Storage Spaces 池、虚拟盘、成员盘 | 10 | 7 |
| G6 | 存储事件、控制器/驱动/服务与启动链 | 14 | 8 |
| G7 | 介质、文件系统、容量、布局、启动盘交叉判定 | 9 | 6 |
| G8 | 汇总、风险门禁、变更提案与盲区 | 6 | 4 |
| **合计** | | **90** | **60** |

- 剩余总预算不足 **15 秒**时停止启动新组；最后约 **10 秒**只做汇总。组预算耗尽或 G8 预留被挤占时停止新探针，已完成证据照常汇总；未执行项标“未检查”并写明原因。
- 单次命令超时取 **8–15 秒**与组剩余时间的较小值；超时标“超时或部分完成”，不得把部分输出当完整结论。
- 不重复无意义的全量枚举；已有 `ops-win-newpc-check` 等报告时复用结果，不重复同一套宽泛磁盘采集。
- 组预算不是必须用满；宁可在关键链路（G1 布局、G2 容量、G4 Reliability、G6 事件）保留证据，也不将剩余时间耗在无关事件的全量深挖上。
- `Get-Disk`/`Get-Partition`/`Get-Volume` 在坏盘、断开或控制器卡死时可能阻塞；必须在受控 PowerShell 中运行并设置外层超时，超时按“超时或部分完成”处理。

### 2.4 输出截断与对象上限

- 单命令 stdout **64 KiB / 120 行**；stderr **16 KiB / 40 行**；单组原始输出 **256 KiB**；全部证据 **1 MiB**；最终报告 **32 KiB / 300 行**；单字段 **200 字符**。
- 磁盘最多 **64** 条；分区最多 **256** 条；卷最多 **128** 条；物理盘最多 **64** 条；Storage Spaces 池最多 **32** 条、虚拟盘最多 **32** 条；每个物理盘读取 1 次 Reliability 计数器。事件默认最近 **7 天**、最长 **30 天**、单次查询 **30** 条、整轮最多 **240** 条；事件消息每条截断 **2 KiB**。
- 超过上限时写 `[truncated: ...]`、剩余盲区和“超时或部分完成”；不用结论口吻补全未读内容。用户提供精确磁盘号、卷标/盘符或挂载路径时优先深挖对应对象，不必全量深挖每个盘。
- 所有命令应记录退出码、耗时、输出截断状态、时间窗和权限上下文；未执行项不得以空表格或“无异常”代替。

### 2.5 脱敏、隐私与证据边界

- `<redacted>` 用于用户名、域名、主机名、设备名/序列号、WWN/唯一标识、卷 GUID、用户目录、事件中的令牌/凭据、密码、BitLocker 恢复密钥等；需要保留对象身份时使用稳定内部别名（如 `DISK-A`、`VOL-1`）。
- 保留用于复核的必要字段：磁盘号/分区号（脱敏环境或哈希化）、总线/介质类型、容量与可用空间、文件系统类型、健康/操作状态、事件时间与 ID、错误码、必要的系统路径；SID、账号与路径只在确有必要时保留并脱敏。
- 不读取文件正文、分区原始内容、动态磁盘/Storage Spaces 元数据中的敏感字段、BitLocker 恢复密钥、密码或凭据库；不运行 `chkdsk`、文件系统修复、数据恢复或镜像写入。
- 事件日志可能包含用户名/设备路径/业务信息；只摘取判定必要字段并脱敏，不复制整段原始事件消息。原始输出进入受控证据目录，不进入仓库、公开报告或聊天。

---

## 3. G0–G8 只读取证组（90 秒 / 60 探针上限）

> 以下命令均为**设计示例**，使用前按当前 Windows 版本/PowerShell 5.1 调整可用属性；每条命令均须受组预算、超时、输出上限和脱敏规则约束。只读示例中不得出现初始化、格式化、分区、联机、修复或 Storage Spaces 结构变更 cmdlet。

### G0 环境、权限、工具、平台边界（5 秒 / 4 探针）

- 读取 PowerShell 版本、OS Caption/Version/Build、架构、当前用户/是否提升、时区/DST 策略。
- 检查 `Get-Disk`、`Get-Partition`、`Get-Volume`、`Get-PhysicalDisk`、`Get-StorageReliabilityCounter`、`Get-StoragePool`、`Get-VirtualDisk`、`Get-WinEvent` 是否可用；记录模块/provider 缺失。
- 用 `Win32_OperatingSystem.ProductType` 识别工作站/Server；Server 2022/2025 写“未覆盖”，Windows 11 未实测如实写明。
- 判断是否管理员会话；标准用户读取受限时保留无权限状态，不尝试提权。

```powershell
$PSVersionTable | Select-Object PSVersion, Edition, OS
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, ProductType, OSArchitecture
whoami /user; whoami /groups
$names = 'Get-Disk','Get-Partition','Get-Volume','Get-PhysicalDisk','Get-StorageReliabilityCounter','Get-StoragePool','Get-VirtualDisk','Get-WinEvent'
$names | ForEach-Object { [pscustomobject]@{Name=$_; Available=[bool](Get-Command $_ -ErrorAction SilentlyContinue)} }
Get-TimeZone | Select-Object Id, DisplayName, BaseUtcOffset
```

**观察**：Server 标记为平台未覆盖；标准用户/模块缺失/Storage provider 不可用分别记录。`Get-Command` 不可用不等于磁盘故障。

### G1 磁盘与分区布局（12 秒 / 8 探针）

- 读取磁盘编号、FriendlyName、总线类型、介质类型、容量、分区表、离线/只读/启动/系统/群集标记、健康与操作状态。
- 读取分区号、磁盘号、偏移、大小、类型、活动/启动/系统标记、盘符或访问路径。
- 用 CIM/WMI 交叉；记录 Disk 0 不一定是系统盘，盘符不是稳定对象标识。

```powershell
Get-Disk | Select-Object Number, FriendlyName, SerialNumber, BusType, PartitionStyle,
  OperationalStatus, HealthStatus, Size, IsBoot, IsSystem, IsReadOnly, IsOffline
Get-Partition | Select-Object DiskNumber, PartitionNumber, DriveLetter, Size, Offset,
  Type, IsActive, IsBoot, IsSystem, AccessPaths
Get-CimInstance Win32_DiskDrive | Select-Object Index, Model, InterfaceType, Size, Status, DeviceID
Get-CimInstance Win32_DiskDriveToDiskPartition | Select-Object Antecedent, Dependent
```

**观察**：`Offline`、`ReadOnly`、`IsBoot`、`IsSystem`、分区表类型、未分配空间和分区数量；不把 `Healthy` 当成布局正常。DeviceID/序列号在报告中脱敏或别名。

### G2 卷、挂载点、容量与对象关系（12 秒 / 8 探针）

- 读取卷盘符、标签、文件系统、文件系统类型/版本、健康/操作状态、总容量、剩余容量、驱动器类型、访问路径。
- 交叉 `Get-Partition`、`Win32_LogicalDisk` 与卷-分区关联；区分卷、分区、未分配空间、未挂载卷与 Volume Shadow Copy 等。
- 对挂载路径、盘符、卷 GUID、用户目录脱敏；容量显示使用同一单位（GiB）。

```powershell
Get-Volume | Select-Object DriveLetter, FileSystemLabel, FileSystem, FileSystemType,
  HealthStatus, OperationalStatus, Size, SizeRemaining, AllocationUnitSize, DriveType, Path
Get-Partition | Where-Object { $_.AccessPaths } | Select-Object DiskNumber, PartitionNumber, DriveLetter, AccessPaths
Get-CimInstance Win32_LogicalDisk | Select-Object DeviceID, DriveType, FileSystem, Size, FreeSpace, VolumeName
Get-CimInstance Win32_LogicalDiskToPartition | Select-Object Antecedent, Dependent
```

**观察**：容量不足（剩余比例低）先转容量清理；无盘符/无挂载路径不等于数据消失；文件系统类型与驱动器类型要分开。

### G3 文件系统状态、只读与脏位（12 秒 / 8 探针）

- 只读 `Get-Volume` 的健康/操作状态、`Size`/`SizeRemaining` 与路径；对每个已知盘符做 `fsutil dirty query` 与 `fsutil fsinfo volumeinfo`（均为只读查询）。
- 交叉 Ntfs/System 事件与卷/分区状态；区分不安全关机留下的 dirty 位与文件系统结构损坏。
- `chkdsk`、`Repair-Volume`、`Optimize-Volume` 不属于 L0；即使 `/scan` 也只是设计上的 L3 提案，修复类 `/f`、`/r`、`/spotfix` 属 L4。

```powershell
Get-Volume | Select-Object DriveLetter, FileSystem, HealthStatus, OperationalStatus, Size, SizeRemaining
$vols = Get-Volume | Where-Object { $_.DriveLetter } | Select-Object -ExpandProperty DriveLetter
foreach ($v in $vols) {
  "--- $v`: ---"
  fsutil dirty query "${v}:"
  fsutil fsinfo volumeinfo "${v}:"
}
```

**观察**：dirty 位不等于损坏；只读状态可来自策略、保护或介质问题；容量与 Cluster/AllocationUnitSize 只作证据，不凭单字段判定。

### G4 SMART / Storage Reliability 与预测失败（10 秒 / 7 探针）

- 读取 `Get-PhysicalDisk` 的 FriendlyName、MediaType、BusType、OperationalStatus、HealthStatus、Usage、Size、FirmwareVersion、CanPool（串号脱敏）。
- 对每个物理盘逐盘读取 `Get-StorageReliabilityCounter`，记录 Temperature/TemperatureMax、ReadErrorsTotal/Uncorrected、WriteErrorsTotal/Uncorrected、PowerOnHours、Wear、StartStopCycleCount、LoadUnloadCycleCount 等可用字段；单盘失败不中断整组。
- 记录 provider/虚拟化限制：Windows 10/11 的 Reliability 计数器不等同厂商 SMART；虚拟盘可能无真实介质指标。
- 坏道 L0 直接证据口径：L0 可取得的“直接证据”是设备/provider 上报的未纠正读写错误（`ReadErrorsUncorrected`/`WriteErrorsUncorrected`）、健康/操作状态、预测失败字段，以及同一时间窗内可关联到该物理盘的存储事件；这些是设备报告层的直接证据，不等同于逐扇区扫描或坏道确诊。累计 `ReadErrorsTotal`/`WriteErrorsTotal` 只能作线索，须看增量、时间趋势和跨来源印证；没有计数器或虚拟化不透传时记工具缺失/不确定，不写健康。L0 不读取原始扇区；`chkdsk /scan` 仍属 L3，修复类仍属 L4。

```powershell
$pds = Get-PhysicalDisk | Select-Object FriendlyName, MediaType, BusType, OperationalStatus,
  HealthStatus, Usage, Size, FirmwareVersion, CanPool
$pds
Get-PhysicalDisk | ForEach-Object {
  $pd = $_
  try {
    Get-StorageReliabilityCounter -PhysicalDisk $pd -ErrorAction Stop |
      Select-Object @{n='Disk';e={$pd.FriendlyName}}, Temperature, TemperatureMax,
        ReadErrorsTotal, ReadErrorsUncorrected, WriteErrorsTotal, WriteErrorsUncorrected,
        PowerOnHours, Wear, StartStopCycleCount, LoadUnloadCycleCount
  } catch {
    [pscustomobject]@{Disk=$pd.FriendlyName; Reliability='unavailable'; Reason=$_.Exception.Message}
  }
}
```

**观察**：`PredictFailure`/`HealthStatus` 可能缺失，不能用缺失推断健康；读写错误看增量与时间趋势，磨损/温度看设备和规格。未纠正错误可作为设备层直接证据，但不要从单个计数器或单个事件直接下“坏道确诊/磁盘坏了”的结论；缺少计数、权限或虚拟化透传时写工具缺失/不确定。

### G5 Storage Spaces 池、虚拟盘、成员盘（10 秒 / 7 探针）

- 检测 Storage 模块与 `Get-StoragePool` 可用性；无 Storage Spaces/非池环境记录“不适用”，provider 缺失记录“工具缺失”。
- 分层读取池（FriendlyName、HealthStatus、OperationalStatus、IsPrimordial、Size）、虚拟盘（HealthStatus、OperationalStatus、ResiliencySettingName、NumberOfColumns、NumberOfDataCopies、Size、FootprintOnPool）、成员物理盘和可用的 StorageTier。
- 不创建/修改/修复/扩容池或虚拟盘；不运行自动修复。

```powershell
if (Get-Command Get-StoragePool -ErrorAction SilentlyContinue) {
  Get-StoragePool | Select-Object FriendlyName, IsPrimordial, HealthStatus, OperationalStatus, Size
  Get-VirtualDisk | Select-Object FriendlyName, HealthStatus, OperationalStatus,
    ResiliencySettingName, NumberOfColumns, NumberOfDataCopies, Size, FootprintOnPool
  Get-PhysicalDisk | Select-Object FriendlyName, MediaType, HealthStatus, OperationalStatus, CanPool, Size
  if (Get-Command Get-StorageTier -ErrorAction SilentlyContinue) {
    Get-StorageTier | Select-Object FriendlyName, MediaType, ResiliencySettingName, Size
  }
} else {
  'Storage module unavailable'
}
```

**观察**：池、虚拟盘、成员盘状态分层；池 Healthy 不代表所有虚拟盘/成员盘健康；provider/权限限制保留状态。

### G6 存储事件、控制器/驱动/服务与启动链（14 秒 / 8 探针）

- System 日志的事件筛选必须在事件端完成：先限定 provider、Level 1–3 和时间窗，再取最多 30 条；禁止先取全量 Level 1–3 的前 30 条再按 provider 过滤。按 provider/ID 归类：`disk`、`partmgr`、`volmgr`、`volsnap`、`Ntfs`、`storport`、`storahci`、`stornvme`、`Spaceport` 等。
- 对存在的 Storage Spaces Operational 通道单独限窗查询（默认最近 7 天、单次最多 30 条）；通道不存在、被禁用或查询被拒分别记不适用/未检查/无权限，不能混同为“无存储事件”。
- `Get-WinEvent` 的 `ProviderName` 数组在某个 provider 不存在时可能整体报错；不要用单个宽泛查询冒充完整事件证据。XPath/Provider 不兼容或事件字段缺失时保留错误与盲区。
- 只读查看 PnP 设备状态（磁盘/SCSI/存储控制器/Unknown）与存储相关服务状态；控制器/驱动/服务是线索，不直接归因为磁盘故障。
- 结合 G1/G2/G4 的时间线；事件无记录不等于无故障，查询失败/通道缺失记无权限/工具缺失；单次 30 条上限与整轮 240 条上限在所有事件查询间共享。

```powershell
$since = (Get-Date).AddDays(-7)
$windowMs = [int]([Math]::Max(0, ((Get-Date) - $since).TotalMilliseconds))
$providers = 'disk','partmgr','volmgr','volsnap','Ntfs','storport','storahci','stornvme','Spaceport'
$providerExpr = ($providers | ForEach-Object { "Provider[@Name='$_']" }) -join ' or '
$xpath = "*[System[($providerExpr) and (Level=1 or Level=2 or Level=3) and " +
  "TimeCreated[timediff(@SystemTime) <= $windowMs]]]"
try {
  Get-WinEvent -LogName System -FilterXPath $xpath -MaxEvents 30 -ErrorAction Stop |
    Select-Object TimeCreated, Id, LevelDisplayName, ProviderName,
      @{n='Message';e={ if ($_.Message) { $m = $_.Message -replace '\s+',' ';
        $m.Substring(0,[Math]::Min(500,$m.Length)) } else { '' } }}
} catch {
  # 记录无匹配事件/权限/查询失败；无事件不等于无故障。
  $systemEventState = if ($_.Exception.Message -match 'No events|找不到任何') { '不确定（无匹配事件）' }
    elseif ($_.Exception.Message -match 'Access|拒绝访问') { '无权限' } else { '不确定（查询失败）' }
}
$ssLog = Get-WinEvent -ListLog 'Microsoft-Windows-StorageSpaces-Driver/Operational' -ErrorAction SilentlyContinue
if ($ssLog -and $ssLog.IsEnabled) {
  Get-WinEvent -FilterHashtable @{ LogName = $ssLog.LogName; StartTime = $since; Level = 1,2,3 } `
    -MaxEvents 30 -ErrorAction SilentlyContinue |
    Select-Object TimeCreated, Id, LevelDisplayName, ProviderName,
      @{n='Message';e={ if ($_.Message) { $m = $_.Message -replace '\s+',' ';
        $m.Substring(0,[Math]::Min(500,$m.Length)) } else { '' } }}
} else {
  [pscustomobject]@{ Channel = 'Microsoft-Windows-StorageSpaces-Driver/Operational'; QueryState = '未检查（通道不存在或未启用）' }
}
Get-CimInstance Win32_PnPEntity |
  Where-Object { $_.PNPClass -match 'DiskDrive|SCSIAdapter|System|Volume|Storage' } |
  Select-Object Name, Status, ConfigManagerErrorCode, PNPClass, DeviceID
Get-Service disk, partmgr, volmgr, volsnap, storahci, stornvme, storport, Spaceport -ErrorAction SilentlyContinue |
  Select-Object Name, Status, StartType
```

**观察**：记录事件时间窗、是否截断、权限与通道状态；磁盘/文件系统/控制器的事件可能与多个对象对应。`Get-Service` 缺失/权限错误按工具缺失/无权限处理，不能用空输出写“服务正常”。XPath/Provider 或 Events 查询不兼容时记不确定，禁止回退成“全量事件先截断再筛 provider”。

### G7 介质、文件系统、容量、布局、启动盘交叉判定（9 秒 / 6 探针）

| 层次 | 典型证据 | 典型结论 | 要排除的误判 |
|---|---|---|---|
| 容量 | 卷 Size/SizeRemaining、目录/大文件（仅引用既有清理技能） | 容量压力、清理候选、增长趋势 | 剩余空间少不等于介质损坏 |
| 介质 | `Get-PhysicalDisk`、Reliability 计数器、磁盘事件 | 介质/链路风险、预测失败线索 | 单次温度/单次读写错误不直接定性 |
| 文件系统 | `Get-Volume` 健康、dirty query、Ntfs/卷事件 | 文件系统脏位、只读、结构事件 | dirty 位不等于损坏；只读可能来自策略 |
| 布局 | 磁盘/分区表、启动/系统标记、分区表类型 | 未分配空间、布局异常、盘符映射问题 | Disk 0 不一定系统盘；盘符会变化 |
| Storage Spaces | 池/虚拟盘/成员盘健康 | 池层、虚拟盘层、成员层故障 | 池 Healthy 不代表成员/虚拟盘都健康 |
| 控制器/服务/驱动 | PnP 状态、存储事件、服务状态 | 控制器/驱动/服务线索、启动链影响 | 服务停止不等于介质故障 |
| 安全/加密 | BitLocker/TPM/Secure Boot（转专项） | 加密锁定或安全保护线索 | 不把加密锁定当文件系统损坏；不读取恢复密钥 |

**交叉判定规则**：

1. 先区分“单对象异常”与“多对象共同异常”；多盘同时异常优先考虑控制器/驱动/链路/供电/虚拟化层。
2. 同方向至少两条证据一致才下“异常”；证据冲突写“不确定”并列出矛盾。
3. 保留原始时间线：故障事件时间早于/晚于状态快照要说明。
4. 任何修复/联机/重分区建议只进入变更提案，不在 L0 自动执行。
5. 维护盘/转储盘/页面文件盘的 Boot/System/Dump 关系只读核对；页面文件与转储配置调整属 L4。

### G8 汇总、风险门禁、变更提案与盲区（6 秒 / 4 探针）

- 按对象和 G0–G8 汇总状态，计算总状态（异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常；“不适用”不拉低正常结论）。
- 写出未验证项、无权限项、工具缺失项、预算截断项、平台边界（Win11 未实测、Server 2022/2025 未覆盖）。
- 只提出单对象、最小化、可回滚的 L1–L4 变更提案；提案必须带备份、回滚、复验、停产窗口与人工授权要求。
- 输出报告 `storage-WIN-<DATE>.md`；原始证据写受控证据目录；没有证据的“建议修复”一律不写为结论。

---

## 4. 判定与交叉验证

### 4.1 判定顺序

1. 平台/权限/工具（G0）→ 对象存在性和布局（G1）→ 卷/挂载/容量（G2）→ 文件系统状态（G3）→ 介质/Reliability（G4）→ Storage Spaces（G5）→ 事件/控制器/服务（G6）→ 分层交叉（G7）→ 汇总/门禁（G8）。
2. 任何一层读到 `HealthStatus=Healthy` 只说明该 provider 当前未报告异常；要结合容量、事件、Reliability、只读/离线状态和启动/系统标记。
3. 发现“没有盘符/没有容量”时，先确认是未挂载、未分配、权限/工具缺失、还是对象不存在；不得直接写“数据丢失”。
4. 发现“文件系统只读/dirty”时，先确认脏位、只读属性、Volume 健康、事件与是否有正在进行的维护/快照；修复属于 L3/L4 提案。
5. 多盘/多卷同时失败优先排查共同的控制器、驱动、电源、存储服务、虚拟化层或事件时间线；单盘失败再看介质/布局/文件系统。
6. 结论与证据必须一一对应：每条“异常”至少有一个命令输出或事件 ID（脱敏）支撑；没有证据的推测标“不确定”。

### 4.2 交叉验证表

| 问题 | 需要交叉的证据 | 不足时 |
|---|---|---|
| 盘真的离线还是查询失败 | `Get-Disk`/`Win32_DiskDrive`/PnP/事件/权限 | 标无权限/工具缺失/不确定 |
| 容量问题还是介质问题 | 卷容量、物理盘 Reliability、磁盘事件、性能线索 | 先分流容量/性能，不把容量不足当坏盘 |
| 文件系统问题还是卷/布局问题 | `Get-Volume`、分区、dirty 查询、Ntfs/卷事件、只读状态 | 标不确定，不执行修复 |
| 池/虚拟盘/成员盘谁异常 | `Get-StoragePool`、`Get-VirtualDisk`、`Get-PhysicalDisk`、Storage Spaces 事件 | 分层列出，不把池 Healthy 当全健康 |
| 单盘还是共同控制器/驱动问题 | 多盘事件、PnP、服务、时间线、同控制器设备 | 保留多假设，不强制单因果 |
| 是否需要变更 | 对象、影响范围、备份/快照、回滚路径、带外入口 | 不足时停在 L0 并补证 |

### 4.3 结论写法与不确定性

- 结论格式：`对象 → 现象 → 证据 → 可能原因 → 下一步`。例如：`VOL-1 → 只读且 dirty → Get-Volume 与 fsutil 均确认 → 可能是不安全关机或文件系统事件 → 需事件交叉，提出 L3/L4 修复前检查提案`。
- 证据状态未读取的维度不写“正常”；用“未检查/无权限/工具缺失/不确定”并说明原因。
- 任何“修复/联机/重分区/格式化”建议都要注明等级和“非自动执行”；不提供未经授权的具体删除/格式化命令作为即时操作。
- 报告与聊天中的对象名用脱敏别名；证据文件 SHA256 用于复核，但不得把敏感原始输出贴进公开报告。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

### 5.1 分级表

| 级别 | 存储动作类别 | 例子 | 前提与边界 |
|---|---|---|---|
| **L0** | 只读查询、只读 CIM/事件、元数据检查、脱敏证据/报告 | `Get-Disk`、`Get-Partition`、`Get-Volume`、`Get-PhysicalDisk`、`Get-StorageReliabilityCounter`、有界 `Get-WinEvent`、`fsutil dirty query` | 不写存储配置；只写受控证据/报告；命令也需超时与截断 |
| **L1** | 非系统、非启动卷的低影响可逆元数据动作 | 修改卷标、可逆的只读展示配置 | 变更单 + 备份 + 人工授权；不改变数据内容 |
| **L2** | 单卷、非系统的挂载点/盘符映射调整 | 为单卷分配/移动盘符或挂载路径（核对依赖） | 只针对单对象；记录原映射、依赖与中断窗口；有业务影响时升级 L3/L4 |
| **L3** | 单卷、非系统、非启动、已备份的受控文件系统检查（非修复扫描；可能写日志/影响 I/O） | `chkdsk X:` 无修复参数、`Repair-Volume -Scan` 等候选扫描 | 仅限隔离/已备份窗口；**不得当作 L0 探针**；任何修复参数升级 L4 |
| **L4** | 破坏性或高影响存储结构/修复/启动链动作 | 初始化/格式化/清除磁盘、分区增删改/扩容、磁盘联机/脱机/只读切换、`chkdsk /f` `/r` `/spotfix`、`Repair-Volume` 修复、Storage Spaces 结构/成员变更、驱动/固件、系统盘/启动盘、批量/通配符 | 必须双人/人工最后授权、带外控制台、可验证快照/外部备份和可取消延时回滚；证据不足时停在 L0 |

> L3/L4 边界采用保守口径：任何可能修复文件系统、重建元数据、改动分区/磁盘状态或变更数据可用性的动作都按 L4；`chkdsk /f`、`/r`、`/spotfix`、`Repair-Volume` 修复不是 L0，也不得放在 L3。

### 5.2 三道闸门

1. **核对校验**：核对目标磁盘/分区/卷唯一标识、当前状态、计划动作、影响范围、备份/快照是否可用；确认不是错误对象（盘符/磁盘号可变化）。
2. **危险操作确认（先出变更单）**：输出变更单（目标、动作、等级、风险、备份、回滚、复验、窗口、停止条件），不直接执行；对 L4 要求用户复述目标和风险。
3. **人工最后授权**：取得明确的最后授权后才可执行；L4 同时要求带外控制台、可验证快照/外部备份、可取消延时回滚准备就绪。任何一项缺失就停在 L0 并汇报缺口。

`ops-change-safety` 保持通用门禁与回滚模板；本技能把它具体化到存储对象。`ops-win-storage-manager` 自己在 L0 阶段不执行写命令。

### 5.3 高危确认与停止条件

- 目标是系统盘、启动盘、页面文件/转储盘、存储控制器/驱动、BitLocker 加密卷或包含唯一副本的卷：默认 L4。
- 目标是 Storage Spaces 池/虚拟盘/成员盘、群集/共享卷、外部存储或生产数据盘：默认 L4，且需确认外部备份与业务窗口。
- 批量/通配符（多个盘、`-All`、`*`、按容量条件选择）默认 L4；只能逐对象审批并逐条执行。
- 遇到正在重建、修复、扩展、格式化、联机、chkdsk 或数据恢复运行：停止新探针/变更，记录“进行中”状态，等待用户/变更窗口。
- 无法获得带外控制台、快照/备份验证失败、回滚不可取消、目标身份不确定、权限/工具不足：停止并汇报缺口。

### 5.4 变更提案最小字段

目标对象（盘/分区/卷的唯一标识与脱敏别名）；当前状态与证据；计划动作和 L0–L4 等级；影响面（系统/启动/数据/远程管理/业务）；备份类型与位置；回滚动作与验证；复验标准；停机/观察窗口；人工授权与高危确认记录；停止条件。

---

## 6. 远程/管理面保护与变更顺序

- 任何盘符/挂载路径、卷状态、磁盘联机/脱机、文件系统修复、Storage Spaces 或驱动/固件变更，先确认 RDP、WinRM、SSH、监控代理、备份服务是否依赖该卷或控制器；必要时先保留/修复管理面。
- 远程管理会话可能位于受影响盘上；L3/L4 变更必须有带外控制台（本地控制台、IPMI/远程控制台或已验证的救护路径）。延时回滚任务不得依赖正在修改的同一卷或同一服务。
- 变更顺序：只读取证 → 保存基线 → 形成变更单 → 人工授权 → 最小单对象变更 → 复验 → 观察窗口 → 回滚或收口；不得先做后补证据。
- 变更前后对象标识、事件时间线、健康、容量与挂载映射要保留；不得把“命令成功”当“业务可访问”。

---

## 7. 备份、回滚与复验

### 7.1 备份对象（L1 起）

- 磁盘/分区/卷映射（磁盘号、分区号、卷唯一标识、挂载点/盘符）、大小、文件系统类型、健康/操作/只读/离线状态、Storage Spaces 池/虚拟盘/成员关系、相关服务状态与事件基线。
- 备份目录为 `%ProgramData%\ops-win-storage-manager\backups\<UTC>-<ID>\`；证据目录为 `%ProgramData%\ops-win-storage-manager\evidence\<UTC>-<ID>\`。备份不得覆盖已有文件；记录 SHA256 与清理计划。
- 只读查询仅写证据目录；备份目录在 L0 保持为空。
- 分区表、卷 GUID、盘符/挂载映射、Storage Spaces 配置、事件基线与 Related 服务状态各自保存；对需要数据恢复的 L4 动作同时明确外部数据备份位置和可恢复性，不以配置导出冒充数据备份。

### 7.2 回滚原则

- L1/L2：按原始记录恢复卷属性或挂载映射；确认依赖的服务/代理可用。
- L3：按变更单的受控窗口执行；若扫描/检查影响 I/O 或状态，先验证业务备份与暂停窗口；异常停止并回滚到变更前状态。
- L4：以经验证的 VM 快照或外部备份为用户侧回滚前提；初始化/格式化/清除/分区/修复可能不可逆，缺少可恢复备份不得批准。
- Storage Spaces：记录池/虚拟盘/成员盘关系与配置；结构变更的回滚以可验证快照或外部备份为主，不假设删除/重建可恢复数据。
- 回滚后必须复核基础对象状态、挂载映射、事件与业务可访问性；逻辑回滚与数据恢复能力分别记录。

### 7.3 复验标准

- 重新只读读取 `Get-Disk`、`Get-Partition`、`Get-Volume`、`Get-PhysicalDisk`、Storage Spaces 状态；确认对象 ID/挂载点/大小/文件系统/状态与变更单目标一致。
- 检查事件时间线是否仍有新错误；L4 至少跨一个明确的观察窗口，未到窗口时写“未到验证窗口”，不写成功。
- 记录复验状态（8 状态）与未通过条件；命令退出码/成功提示只作参考，不能替代对象状态。
- 证据哈希、备份校验、恢复记录和清理用例写入开发日志与测试矩阵；静态自检与动态验收分开。

---

## 8. 报告与变更提案

### 8.1 只读报告

报告文件命名 `storage-WIN-<DATE>.md`，至少包含：

- 平台/权限/工具/时区与 Windows 11/Server 边界；
- 对象清单：磁盘、分区、卷、挂载点、物理盘、Storage Spaces、控制器/驱动/服务（脱敏）；
- G0–G8 状态、探针数、耗时、退出码、截断与未检查项；
- 容量、文件系统、Reliability、事件与交叉判定；
- 风险分级与不确定项；
- 下一步分流或 L1–L4 变更提案入口。

### 8.2 变更提案（与只读报告分开）

提案独立于只读报告，包含第 5.4 节字段；不得把变更命令嵌进“只读报告”当作建议直接执行。所有变更提案先走 `ops-change-safety` 的三道闸门与人工最后授权。

### 8.3 事实与推断分离

- 事实：命令输出、事件 ID/时间、状态字段；推断：可能原因、交叉判断。
- 无权限/工具缺失/未检查/不确定项显式列出；不能用“正常”掩盖未测到的层。
- 原始证据进入受控目录并记录哈希；报告中只放脱敏后的最小必要摘录。

---

## 9. 常见误判（24 条）

1. `HealthStatus=Healthy` 等于没有故障：健康状态只反映 provider 当前状态，预测故障和历史错误仍需交叉证据。
2. `OperationalStatus=OK` 等于没有瞬时/间歇故障：操作状态可能未体现间歇性坏块、超时或链路错误。
3. 磁盘 Offline 就是损坏：可能是策略性离线、外部存储、保护动作或控制器问题。
4. 空闲空间少就是磁盘损坏：先区分为容量/清理问题，介质健康需另证。
5. 磁盘利用率 100% 就是硬盘故障：可能是索引、更新、杀软或测试负载，优先分流性能技能。
6. SMART/Reliability 读不到就是健康：可能是权限、控制器、虚拟化或 provider 限制。
7. `ReadErrorsTotal>0` 立即判死刑：需看增量、时间趋势、写入/未纠正错误与介质证据。
8. Wear 数值高就立即损坏：不同设备语义、单位和阈值不同，单点数据不足以定性。
9. 单次温度读数就是过热/损坏：传感器位置、瞬时负载与规格阈值需一并核对。
10. 没有 `PredictFailure=True` 就绝对安全：指标可能缺失、过期或受虚拟化限制。
11. MBR/老式布局就是异常：需结合平台、启动方式和设计目的判断。
12. 未分配空间就是数据丢失：可能是正常保留、恢复分区、未初始化或策略性留空。
13. Disk 0 永远是系统盘：磁盘编号会因控制器、热插拔和枚举顺序变化。
14. 盘符是稳定对象标识：盘符可重映射，需用磁盘/卷唯一标识并脱敏展示。
15. `Get-Partition` 看不到卷就是数据没了：可能是离线、只读、未挂载、访问路径缺失或权限不足。
16. 把 `chkdsk /scan` 或其他扫描当成 L0 只读探针：该类命令可能写日志、改变状态或触发 I/O；修复类命令更不属于 L0。
17. `fsutil dirty query` 显示 dirty 就是文件系统损坏：脏位可能是不安全关机或挂起写入，需事件与结构证据。
18. Storage Spaces 池 `Healthy` 等于所有虚拟盘和成员盘健康：池、虚拟盘、物理盘状态是分层对象。
19. 卷 `HealthStatus` 与文件系统事件冲突时只取一个：应保留两个来源并标注不确定性。
20. 存储服务停止就说明存储故障：服务可能按需停止、仅管理面不可用或与磁盘故障无因果关系。
21. “磁盘联机”属于无害操作：联机可能自动挂载卷、改变访问路径或触发业务依赖，应按变更处理。
22. Reliability 计数器中的温度/读写错误一定来自磁盘本体：也可能来自控制器、总线、驱动或虚拟化透传，需看设备来源。
23. 页面文件/休眠文件所在盘只是普通数据盘：它们会影响系统稳定性、转储与启动链，需确认 Boot/System/Dump 关系。
24. 工具/命令报错就是磁盘问题：权限、模块、provider、OS 版本和服务状态都可能造成，应归入无权限、工具缺失或不确定。

---

## 10. Windows 基线与环境约束

### 10.1 权限与可见性

- 目标平台为 Windows 10/11 桌面；Windows Server 2022/2025 未覆盖。当前没有 Windows 11 镜像，Windows 11 未实测。
- PowerShell 5.1 兼容优先；`Get-Disk`/Storage 模块及 provider 在版本/版本类型/虚拟化环境间存在差异，缺失按工具缺失处理。
- 标准用户可能读不到部分事件、Storage provider 或受保护磁盘属性；记录无权限，不尝试提权、不调用管理员写命令。
- Win32 与 CIM cmdlet 可能在同一对象上给出不同字段/状态；保留来源和时间，不强行合并成单一值。

### 10.2 版本与动态测试边界

- `ops-win-storage-manager` 已于 2026-12-25 在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 完成 W-06 首轮只读实测（实际快照 `pre-win-update-rescue`，预设 `pre-win-storage-manager` 不存在），**部分完成、未全量 PASS**；单盘、无 Storage Spaces/故障/写夹具，T11/T12 仅 L0 无写/证据边界验证，无新增技能缺陷；结果见矩阵 §8。
- Windows 10 企业版可作为后续隔离测试基线；Windows 11 未实测，Server 2022/2025 未覆盖；虚拟化平台下 Reliability/SMART 结果只代表宿主可见视图，不外推为物理介质健康。
- 本技能输出基于当前 PowerShell/provider 可见数据；不得把当前未读取的控制器/阵列信息当作已知。

---

## 11. 与其他技能的衔接

- `ops-win-newpc-check`：新机/二手设备基线、BitLocker/TPM/Secure Boot、`Get-StorageReliabilityCounter` 概览；本技能接续故障分层、事件/控制器/Storage Spaces 与变更门禁。
- `ops-win-perf-triage`：磁盘 I/O 延迟、队列、争用与性能问题；本技能用其性能证据辅助区分容量/负载 vs 介质故障。
- `ops-win-sysdisk-clean` / `ops-win-fulldisk-clean`：容量清理与空间画像；本技能在确认容量压力后分流，不重复全盘清理。
- `ops-win-share-acl`：共享可达性、ACL/权限/路径链；本技能不处理共享 ACL。共享不可达且存储卷异常时先读卷状态再交给 ACL。
- `ops-win-security-audit`：BitLocker/TPM/Secure Boot/Device Guard、加密保护与安全基线；本技能只读卷健康与挂载，不读取恢复密钥。
- `ops-win-service-manager`：存储相关服务/驱动生命周期、恢复策略与服务事件；本技能记录控制器/服务线索并分流。
- `ops-win-scheduler`：计划任务来源/调度/触发；本技能可读取其存储维护任务线索，但把任务诊断交回 scheduler。
- `ops-win-host-triage`：总览式 14 维取证；本技能是其存储故障的深挖专项，复用已有结果。
- `ops-change-safety`：三道闸门、变更单、回滚模板与复验。
- `ops-incident-report`、`ops-tool-selfcheck`：报告格式与工具自检。

---

## 12. 测试摘要与引用

### 12.1 引用

- 测试矩阵：`docs/win-storage-manager-test-matrix.md`（8 节结构、T01–T14；2026-12-25 W-06 已动态执行部分用例，未全量 PASS）。
- 当前状态：**2026-12-25 W-06 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 动态执行，部分完成、未全量 PASS**；单盘/无 Storage Spaces/无故障或写夹具，T11/T12 仅 L0 无写与证据边界；Windows 11 未实测，Windows Server 2022/2025 未覆盖；没有 Windows 11 镜像。
- 测试用例 T01 基线/权限/8 状态；T02 预算/截断/超时；T03 磁盘与分区布局；T04 卷/挂载点/容量；T05 文件系统状态；T06 SMART/Reliability；T07 Storage Spaces；T08 存储事件/控制器链；T09 工具缺失/无权限/超时；T10 故障分层与误判；T11 L0–L4 闸门；T12 备份/回滚/复验与清理；T13 事件端过滤与 Storage Spaces 通道；T14 坏道 L0 证据口径与变更边界。

### 12.2 最小证据包

- 平台/版本/权限/工具/时区（脱敏）；
- 磁盘、分区、卷、物理盘、Storage Spaces 对象摘要；原始字段按截断上限保存；
- Reliability 计数器可用性、缺失原因（若可用则保存值）；
- 存储事件的时间窗、最大条数、过滤条件、截断状态与事件 ID/时间；
- 交叉验证、8 状态分组、未检查/无权限/工具缺失、平台边界与报告/证据路径。

### 12.3 变更前最小检查表

- [ ] 目标对象唯一标识与别名、当前状态、是否系统/启动/页面/转储盘；
- [ ] L0–L4 等级、影响范围、风险与停产窗口；
- [ ] 原始配置/卷/分区/Storage Spaces/挂载映射备份，哈希、保存位置与恢复方式；
- [ ] L3/L4 外部数据备份与可恢复性；L4 可验证快照、带外控制台与延时回滚；
- [ ] 三道闸门与人工最后授权；停止条件、复验标准与观察窗口；
- [ ] 测试 VM 的快照与清理计划（如后续补测；W-06 实际使用 `pre-win-update-rescue`，预设 `pre-win-storage-manager` 不存在，见矩阵 §8）。

### 12.4 附：只读取证命令速查（命令模板）

```powershell
# G0
$PSVersionTable | Select-Object PSVersion, Edition, OS
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, ProductType
Get-Command Get-Disk,Get-Partition,Get-Volume,Get-PhysicalDisk,Get-StorageReliabilityCounter,Get-StoragePool,Get-VirtualDisk -ErrorAction SilentlyContinue

# G1
Get-Disk | Select-Object Number, FriendlyName, BusType, MediaType, PartitionStyle, OperationalStatus,
  HealthStatus, Size, IsBoot, IsSystem, IsReadOnly, IsOffline
Get-Partition | Select-Object DiskNumber, PartitionNumber, DriveLetter, Size, Offset, Type, IsActive, IsBoot, IsSystem

# G2
Get-Volume | Select-Object DriveLetter, FileSystem, FileSystemType, HealthStatus, OperationalStatus,
  Size, SizeRemaining, DriveType, Path
Get-CimInstance Win32_LogicalDisk | Select-Object DeviceID, DriveType, FileSystem, Size, FreeSpace, VolumeName

# G3
Get-Volume | Where-Object { $_.DriveLetter } | Select-Object DriveLetter, FileSystem, HealthStatus, OperationalStatus, Size, SizeRemaining
# 对每个 DriveLetter（把 X 替换成单个盘符）：
# fsutil dirty query X:
# fsutil fsinfo volumeinfo X:

# G4
Get-PhysicalDisk | Select-Object FriendlyName, MediaType, BusType, OperationalStatus, HealthStatus, Usage, Size, FirmwareVersion, CanPool
Get-PhysicalDisk | ForEach-Object { try { Get-StorageReliabilityCounter -PhysicalDisk $_ -ErrorAction Stop | Select-Object Temperature, TemperatureMax, ReadErrorsTotal, ReadErrorsUncorrected, WriteErrorsTotal, WriteErrorsUncorrected, PowerOnHours, Wear } catch { $_.Exception.Message } }

# G5
Get-StoragePool -ErrorAction SilentlyContinue | Select-Object FriendlyName, IsPrimordial, HealthStatus, OperationalStatus, Size
Get-VirtualDisk -ErrorAction SilentlyContinue | Select-Object FriendlyName, HealthStatus, OperationalStatus, ResiliencySettingName, NumberOfColumns, NumberOfDataCopies, Size, FootprintOnPool
Get-PhysicalDisk | Select-Object FriendlyName, MediaType, HealthStatus, OperationalStatus, CanPool, Size

# G6（默认最近 7 天、单次 30 条；事件端过滤，禁止先截断再筛 provider）
$since = (Get-Date).AddDays(-7)
$windowMs = [int]([Math]::Max(0, ((Get-Date) - $since).TotalMilliseconds))
$providers = 'disk','partmgr','volmgr','volsnap','Ntfs','storport','storahci','stornvme','Spaceport'
$providerExpr = ($providers | ForEach-Object { "Provider[@Name='$_']" }) -join ' or '
$xpath = "*[System[($providerExpr) and (Level=1 or Level=2 or Level=3) and TimeCreated[timediff(@SystemTime) <= $windowMs]]]"
Get-WinEvent -LogName System -FilterXPath $xpath -MaxEvents 30 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
Get-WinEvent -ListLog 'Microsoft-Windows-StorageSpaces-Driver/Operational' -ErrorAction SilentlyContinue |
  ForEach-Object { if ($_.IsEnabled) { Get-WinEvent -FilterHashtable @{LogName=$_.LogName; StartTime=$since; Level=1,2,3} -MaxEvents 30 -ErrorAction SilentlyContinue } } |
  Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
Get-CimInstance Win32_PnPEntity | Where-Object { $_.PNPClass -match 'DiskDrive|SCSIAdapter|System|Volume|Storage' } |
  Select-Object Name, Status, ConfigManagerErrorCode, PNPClass
Get-Service disk,partmgr,volmgr,volsnap,storahci,stornvme,storport,Spaceport -ErrorAction SilentlyContinue |
  Select-Object Name, Status, StartType
```

> 示例中的 `Get-PhysicalDisk`/`Get-Volume`/`Get-WinEvent` 字段在 Windows 10/11 版本之间可能缺失；缺失字段按工具/provider 限制记录。`fsutil` 命令必须逐个有效本地卷执行；非本地/离线/无盘符卷不猜测盘符。

---

## 附录 A：存储故障分层速查

| 症状 | 先看 | 再看 | 不应直接做 |
|---|---|---|---|
| 卷空间少 | G2 容量/驱动器类型/回收站/清理候选 | G4 健康、G6 容量/文件系统事件 | 格式化、删分区 |
| 盘符消失 | G2 卷/挂载、G1 分区 | G6 事件/服务/权限 | 直接改盘符或重建分区 |
| 磁盘离线/只读 | G1 状态/分区、G6 事件/设备 | G2 卷、控制器/服务线索 | 直接联机、清除只读标志 |
| 文件系统报错 | G3 `Get-Volume`/dirty query、G6 Ntfs 事件 | 备份、业务窗口、外部数据备份 | 在 L0 运行 `chkdsk /f` |
| 读写慢/卡顿 | `ops-win-perf-triage`、G4 Reliability | G6 控制器/驱动器事件、容量 | 把性能问题直接判为坏盘 |
| SMART/Reliability 异常 | G4 计数/增量、G1 物理盘 | G6 事件、控制器/虚拟化 | 凭单点温度/磨损报废 |
| Storage Spaces 告警 | G5 池/虚拟盘/成员 | G6 事件、驱动/provider | 直接删池/重建虚拟盘 |
| 数据无法访问 | G2 卷/挂载、G3 状态、G1 布局 | 备份/恢复能力、事件 | 反复修复/初始化/格式化 |

---

## 附录 B：范围边界与不做的事

- 不读取文件正文、分区原始内容、BitLocker 恢复密钥、TPM 密钥、密码或凭据库；不执行数据恢复或磁盘镜像。
- 不连接远程主机；不管理 SAN、RAID 控制器固件、云盘、iSCSI/光纤通道阵列或群集共享卷。
- 不负责 Linux/Server 存储或第三方虚拟化存储控制面；不把 Windows 10 VM 结果外推到 Windows 11/Server。
- 所有修复、初始化、格式化、分区、联机/只读切换、Storage Spaces 结构、驱动/固件动作都在第 5 节作为提案，且需要明确最后授权。

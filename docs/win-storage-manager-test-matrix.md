# ops-win-storage-manager 测试矩阵（T01–T14）

- 适用范围：`ops-win-storage-manager` / `Windows存储管理.skill` / `WindowsStorageManager.skill`
- 目标平台：**Windows 10/11 桌面本机**；**Windows Server 2022/2025 未覆盖**；**当前无 Windows 11 镜像，Windows 11 未实测**
- Windows 10 隔离 VM 基线：PowerShell 5.1；后续动态测试使用独立 VM 与可验证的 `pre-win-storage-manager` 快照
- 本阶段状态：**静态实现完成、独立测试矩阵已建立；动态测试尚未执行**。本页所有动态用例的结果默认未填写，不能以静态自检替代 VM 实测，也不写全量 PASS。
- 当前没有 `v0.2.0-alpha.1` 发行版/Tag；当前版本为 `0.2.0-alpha.2`；版本与 `engines.dsh`（`>=0.2.2-rc.5 <=0.3.0-rc.5`）保持当前声明值。

## 1. 测试目标与硬边界

本技能测试四类结果：**只读证据完整性**、**故障分层判断正确性**、**8 状态与失败边界**、**L0–L4 闸门与备份/回滚/复验线索**。

硬边界：

- 测试只覆盖 Windows 10/11 桌面的磁盘、分区、卷、挂载点、文件系统、SMART / Storage Reliability、Storage Spaces、存储事件与控制器/驱动/服务线索。
- Windows Server 2022/2025 未覆盖；Windows 11 未实测；当前无 Windows 11 镜像如实记录。
- 不读取文件正文、分区原始内容、BitLocker 恢复密钥、密码或凭据库。
- 不执行初始化、格式化、分区/磁盘状态修改、文件系统修复、Storage Spaces 结构变更、驱动/固件、BitLocker/TPM 等写操作；这些只能作为 L1–L4 提案，经 `ops-change-safety` 三道闸门和人工最后授权后另行执行。
- 不接管 `ops-win-newpc-check`、`ops-win-perf-triage`、`ops-win-sysdisk-clean`、`ops-win-fulldisk-clean`、`ops-win-share-acl`、`ops-win-security-audit`、`ops-win-service-manager` 的专项职责；测试要检查边界路由而不重复深挖其他技能。
- 测试用对象和报告使用脱敏别名（如 `<redacted>`）；原始证据只保存在受控证据目录。
- 测试期间不启动测试 VM；后续动态测试只在明确授权与镜像可用时进行，并使用 `pre-win-storage-manager` 快照。

## 2. 环境、权限与测试资产

| 项 | 目标/基线 | 说明 |
|---|---|---|
| 平台 | Windows 10 企业版 LTSC（隔离 VM） | 与 Windows 11 分开记录；Server 2022/2025 未覆盖 |
| PowerShell | 5.1 | 验证命令兼容性与模块缺失处理 |
| 权限 | 管理员与非管理员会话 | 验证无权限/部分可见状态，不尝试提权 |
| 系统盘 | 至少一个系统盘、一个普通数据卷、一个未分配/未挂载候选对象 | 测试不能误把 Disk 0 当唯一系统盘 |
| 磁盘/卷 | 虚拟磁盘、普通卷、可安全模拟离线的测试盘 | 变更动作只在专门变更测试/快照恢复后由授权流程进行 |
| Storage Spaces | 有 pool/virtual disk 的环境与无 Storage Spaces 的环境 | 后者用于验证“不适用”与 provider 缺失 |
| 文件系统 | NTFS、FAT32/exFAT 候选 | 不把文件系统类型差异直接判故障 |
| 事件 | System 日志、Storage Spaces/Operational 通道 | 记录通道缺失/无权限/时间窗截断 |
| 输出工具 | `Get-Disk`、`Get-Partition`、`Get-Volume`、`Get-PhysicalDisk`、`Get-StorageReliabilityCounter`、`Get-StoragePool`、`Get-VirtualDisk`、`Get-WinEvent`、`Get-PnpDevice`、`Get-Service` | 缺失时按“工具缺失”验收 |
| 证据目录 | `%ProgramData%\ops-win-storage-manager\evidence\<UTC>-<ID>\` | 只读阶段唯一写入位置 |
| 备份目录 | `%ProgramData%\ops-win-storage-manager\backups\<UTC>-<ID>\` | 只读阶段保持为空；后续变更前才写入 |
| 动态快照 | `pre-win-storage-manager` | 后续动态测试前创建；测试后恢复或核对 |

## 3. 状态覆盖矩阵

8 个统一状态与优先级：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常**；`不适用`不拉低正常结论。

| 状态 | 主要触发场景 | 测试观察 |
|---|---|---|
| 正常 | 磁盘/分区/卷/健康交叉一致，命令成功且无冲突事件 | 子项与组状态为正常，证据可复核 |
| 异常 | 离线/只读/健康异常、dirty 位、卷缺失、Reliability 错误、Storage Spaces 告警 | 结论与证据一致；不凭单个字段下结论 |
| 不确定 | provider 缺失、冲突字段、缺失时间线/权限 | 写具体冲突，不强行归因 |
| 未检查 | 剩余预算不足、探针数上限、未执行组 | 写明未执行原因，不能写正常 |
| 无权限 | 事件/存储 provider/受保护磁盘读取受限 | 保留无权限状态，不以空结果替代 |
| 不适用 | 无 Storage Spaces、无对应计数器、无相关文件系统 | 有明确环境依据；不拖累正常结论 |
| 工具缺失 | cmdlet/模块/通道不存在 | 记录缺失的 provider/cmdlet/通道 |
| 超时或部分完成 | 命令 8–15 秒超时、64KiB/120 行、对象上限、事件 30 条 | 截断标记、剩余盲区、不得假完整 |

### 3.1 证据分层

- 磁盘：`Get-Disk` × `Win32_DiskDrive` × PnP/设备状态。
- 分区：`Get-Partition` × `Win32_DiskPartition` × `Win32_DiskDriveToDiskPartition`。
- 卷：`Get-Volume` × `Win32_LogicalDisk` × `Win32_LogicalDiskToPartition`。
- 介质：`Get-PhysicalDisk` × `Get-StorageReliabilityCounter` × Disk/StorPort/Ntfs 事件。
- 池：`Get-StoragePool` × `Get-VirtualDisk` × `Get-PhysicalDisk` × Storage Spaces 事件。
- 控制器/启动链：`Get-PnpDevice`、`Get-Service`、System 事件、启动/系统标记。

### 3.2 平台与职责边界

- Windows 10/11 桌面为主；Server 2022/2025 标为未覆盖。
- 当前没有 Windows 11 镜像，Windows 11 未实测；动态测试尚未执行。
- `ops-win-newpc-check`：新机基线；本技能承接故障分层与门禁。
- `ops-win-perf-triage`：I/O 性能；本技能用于分层交叉而非性能采样。
- `ops-win-sysdisk-clean` / `ops-win-fulldisk-clean`：容量清理；本技能分流容量压力。
- `ops-win-share-acl`：共享权限/NTFS ACL；本技能不读取共享 ACL。
- `ops-win-security-audit`：BitLocker/TPM/Secure Boot；本技能不读取恢复密钥。
- `ops-win-service-manager`：服务生命周期；本技能记录存储服务线索并分流。
- `ops-win-scheduler`：计划任务调度；本技能不诊断任务触发器，只引用存储维护任务线索。

## 4. 统一运行约定

- 总预算 90 秒、顶层探针 ≤60；G0–G8 预算（秒/探针）：G0 5/4、G1 12/8、G2 12/8、G3 12/8、G4 10/7、G5 10/7、G6 14/8、G7 9/6、G8 6/4。
- 剩余预算 <15 秒停止新组；最后约 10 秒只汇总。组预算耗尽或 G8 预留被挤占时停止新探针；未执行项为“未检查”。
- 单命令超时 8–15 秒与组剩余时间的较小值；超时或部分输出为“超时或部分完成”。
- 输出上限：stdout 64 KiB/120 行；stderr 16 KiB/40 行；组 256 KiB；总证据 1 MiB；报告 32 KiB/300 行；单字段 200 字符。
- 对象上限：磁盘 64、分区 256、卷 128、物理盘 64、Storage Spaces 池 32、虚拟盘 32；事件默认最近 7 天、最长 30 天、单次 30 条、整轮 240 条、消息 2 KiB。
- 脱敏：`<redacted>` 用于用户名、主机名、设备/序列号、WWN、卷 GUID、用户目录、令牌/凭据、BitLocker 恢复密钥；对象可用 `DISK-A`/`VOL-1` 等稳定别名。
- 事件查询采用事件端过滤（provider/Level/时间窗/XPath）；`Storage Spaces Operational` 通道须单独查询并记录存在/启用/无权限/缺失；各查询共享单次 30 条、整轮 240 条上限。坏道 L0 结论只能引用设备报告层直接证据或明确标记为线索，不得写成已做扇区扫描。
- 证据与备份分离：只读阶段只写 evidence；backups 在 L0 为空。不得覆盖已有备份；记录 SHA256 与清理计划。
- 所有输出记录退出码、时间戳、截断/部分状态、时间窗和权限上下文。
- 静态自检只证明脚本/文档结构与编码；不等于 VM 动态结果，不写全量 PASS。

## 5. T01–T14 测试矩阵

| 编号 | 测试目标 | 准备/输入 | 关键步骤 | 通过判据 | 期望状态/边界 |
|---|---|---|---|---|---|
| **T01** | 基线、权限与 8 状态 | 管理员/非管理员会话；正常 VM；无 Win11/Server 记录 | G0 环境/权限/工具；读取 OS/版本/时区；检查 admin 与非管理员输出 | 权限、平台、版本可区分；8 状态与优先级一致；无无权限伪造 | 管理员正常；非管理员可无权限；Server 未覆盖 |
| **T02** | 预算、截断与超时 | 大对象/长输出夹具；事件返回 >30 条 | 造 64/256/128 等上限；超时包装；检查 90 秒/60 探针；检查 64 KiB/120 行等 | 达上限有 `[truncated: ...]`；超时是“超时或部分完成”；未执行标“未检查” | 超时或部分完成、未检查 |
| **T03** | 磁盘与分区布局 | 多盘 VM：系统盘、数据盘、未分配空间、模拟 Offline/ReadOnly 测试盘 | `Get-Disk`/`Get-Partition`/WMI/关联；核对 Boot/System、PartitionStyle、分区表 | 正确区分磁盘/分区/未分配；不假设 Disk 0；Offline/ReadOnly 有状态证据 | 异常/不确定/无权限 |
| **T04** | 卷、挂载点与容量 | 系统卷、数据卷、无盘符卷、挂载路径卷、不同文件系统 | `Get-Volume`/`Win32_LogicalDisk`/分区关联；检查挂载路径、容量、DriveType、文件系统类型 | 卷-分区关系一致；容量/可用空间计算正确；缺失盘符不判丢失 | 正常/异常/不适用 |
| **T05** | 文件系统状态 | NTFS dirty/只读候选、正常卷、事件交叉 | `Get-Volume` Health/Operational、`fsutil dirty query`/`fsinfo`、Ntfs 事件 | dirty/只读与事件交叉；不把 dirty 当损坏；不运行修复 | 正常/异常/不确定 |
| **T06** | SMART / Reliability | 有计数器和无计数器的盘；受限 provider | 逐物理盘 `Get-StorageReliabilityCounter`；记录缺失原因；看增量/时间趋势 | 单盘失败不中断组；不凭单点温度/磨损判死；缺失按工具缺失/不适用 | 正常/异常/工具缺失/不适用 |
| **T07** | Storage Spaces | 有池/虚拟盘/成员盘的环境；无 Storage Spaces 的环境 | 分层读取 pool/virtual disk/physical disk/tier；交叉事件 | 池 Healthy 与虚拟盘/成员盘分层；无池为不适用；provider 缺失为工具缺失 | 正常/异常/不适用/工具缺失 |
| **T08** | 存储事件与控制器链 | 人工存储事件/正常 VM；控制器、驱动、服务线索 | 限窗 System/Ntfs/Disk/StorageSpaces 事件；PnP/服务；事件时间线 | 事件时间窗、条数、过滤、截断有记录；无事件不写正常；服务/驱动为线索 | 正常/异常/未检查/超时 |
| **T09** | 工具缺失、无权限、超时 | 隐藏/移除模块的夹具；普通用户；超时包装 | G0 探测；provider/cmdlet 缺失；事件无权限；超时命令 | 8 状态分别呈现；无权限不写空结果；工具缺失不写无故障；脱敏 | 无权限/工具缺失/超时或部分完成 |
| **T10** | 故障分层与误判 | 容量满、介质错误、dirty 位、未挂载、池异常、控制器线索 | 按 G7 交叉表分类；逐条对照 24 条误判 | 5 类故障区分；多假设保留；至少两条证据支持异常；不单字段定性 | 正常/异常/不确定 |
| **T11** | L0–L4 与闸门 | L0 报告；L1/L2/L3/L4 候选提案 | 检查 L0 写操作；检查分级表、三道闸门、高危双确认、停止条件 | L0 无写命令；L4 有带外/快照/外部备份/延时回滚；`chkdsk /f` 等不得算 L0/L3 | 异常/不确定/未检查 |
| **T12** | 备份、回滚、复验与清理 | 证据/备份目录；快照 baseline；回滚与复验记录 | 造 L1–L4 提案；检查备份路径/哈希/回滚/复验；恢复 `pre-win-storage-manager` 并清理 | 证据/备份分离；备份不覆盖；回滚/复验可复核；清理不遗留会话/临时文件 | 正常/超时或部分完成 |
| **T13** | 事件端过滤与 Storage Spaces 通道 | 准备 >30 条非存储 System 事件 + 至少 1 条匹配 provider 的存储事件；Storage Spaces 通道存在/禁用/缺失夹具；受限会话 | 执行 G6 XPath；核对过滤发生在事件端；分别查询 `Microsoft-Windows-StorageSpaces-Driver/Operational`；模拟 provider 不存在、通道禁用、无权限、无匹配事件 | 不因 >30 条无关事件漏掉匹配事件；单次 30 条/整轮 240 条有标记；缺失 provider 不导致整组静默失败；通道状态与错误可区分；无事件不写“正常” | 正常/异常/无权限/工具缺失/未检查 |
| **T14** | 坏道 L0 直接证据与变更边界 | 有/无 Reliability 计数器；模拟未纠正读写错误与存储事件；`chkdsk` 诱饵命令记录 | 读取设备健康/Reliability 与事件并做时间趋势；核对报告是否区分直接证据、线索与确诊；检查 L0 命令列表不得出现 chkdsk/修复 | 报告写设备报告层证据而非“已扫描坏道”；单计数或单事件不确诊；缺失计数器写工具缺失/不确定；`chkdsk /scan` 仅作 L3 提案，修复类仅 L4，L0 未执行 | 正常/异常/不确定/未检查 |

## 6. 失败、未检查与证据要求

- 失败用例必须具备：命令/探针、退出码或异常、原始/脱敏输出、时间戳、对象别名、8 状态、期望 vs 实际。
- “未检查”必须写原因（预算/探针/顺序/授权/权限/工具/平台）；不能以空表格、空数组或“无事件”代填。
- 无权限/工具缺失/超时/部分完成必须保留对应状态，不能用“正常”平衡总数。
- 只读阶段保持 backups 目录为空；不生成或执行 L1–L4 写操作。
- 事件证据保留时间窗、过滤条件、原始条数/截断数、时区与命令上下文；消息超过 2 KiB 要截断并标记。
- 事件必须记录是在事件端（provider/Level/时间窗/XPath）过滤还是回退；无法确认过滤生效时，不得把全局前 30 条中的空结果当作“没有相关事件”。
- 报告中只用脱敏别名；原始证据只在受控目录，记录 SHA256，过期证据按清理计划处理。
- 发现假设冲突时保留两个证据链并标“不确定”；不通过单凭据强制单因果。
- 平台边界必须有独立记录：Windows 11 未实测、Server 2022/2025 未覆盖、当前无 Windows 11 镜像。

## 7. 快照、回滚与清理检查表

- [ ] 动态测试前核对测试 VM 与 `pre-win-storage-manager` 快照；静态实现阶段不启动 VM。
- [ ] 不创建未授权测试盘/分区/VHD/Storage Spaces；不使用正式数据卷做破坏性用例。
- [ ] L0 测试将证据写入 `evidence`，`backups` 为空；记录哈希和清理清单。
- [ ] L1–L4 演示只生成提案/变更单，不在 L0 自动执行；执行需手工审批和授权。
- [ ] 动态测试如有写操作，必须有外部数据备份、可验证快照、带外控制台和可取消延时回滚。
- [ ] 动态测试后恢复 `pre-win-storage-manager`；核对磁盘/分区/卷/挂载点/Storage Spaces/服务状态。
- [ ] 清理测试生成的临时目录、会话、输出与脱敏证据；检查无残留任务/服务/脚本。
- [ ] 清理后重新计算基线状态；若无法恢复，标记“超时或部分完成/异常”并写残余风险。

## 8. 动态实测回填

- Windows 10 Enterprise LTSC 2019 隔离 VM：**尚未执行**；结果留待后续明确授权与测试资产齐备后回填。
- Windows 11：**未实测**（当前无 Windows 11 镜像）。
- Windows Server 2022/2025：**未覆盖**。
- 动态测试回填字段：VM/快照、权限、T01–T14 实际结果、失败用例、8 状态覆盖、探针/耗时、截断/超时、脱敏与证据路径、清理与恢复验证、残余问题。
- 当前只完成静态实现与本地结构自检；**不填全量 PASS**。静态自检结果与自检时间仅用于结构/编码/规则验证，不等同于存储故障动态验收。

> 本矩阵只覆盖 L0 只读与变更门禁的设计验证；L1–L4 的真实写操作必须在独立变更流程中按 `ops-change-safety` 授权执行，并单独记录结果。

---
name: ops-win-backup-recovery
description: "Windows 10/11 与 Windows Server 2022/2025 的备份、恢复链与恢复前核验（PowerShell 5.1 基线）：按 G0–G8 对 VSS、Windows Server Backup/wbadmin、影子副本、系统保护/还原点、备份目标容量与恢复前置条件做 L0 只读取证；总预算 90 秒、顶层探针 ≤60，使用 8 个统一状态与 <redacted> 脱敏，并交付 L0–L4 风险门禁。不执行真实备份/恢复、不删除影子副本、不读取恢复密钥或备份数据内容；高危恢复与不可逆操作须带外控制台、独立可读备份、可验证快照与可取消延时回滚，走三道闸门。仅在用户点名 Windows备份与恢复.skill / WindowsBackupRecovery.skill / ops-win-backup-recovery，或明确询问 VSS、影子副本、备份作业、wbadmin、系统还原、备份目标容量、备份失败或恢复前核验时加载正文。首批基线 Windows 10/11 与 Windows Server 2022/2025（Server Core 仅能力探测）；不覆盖第三方备份产品完整恢复、Exchange/SQL 应用恢复、云备份控制台、BitLocker 密钥找回、远程扫描或真实恢复执行。2026-12-25 W-07 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 部分执行（未全量 PASS）；Windows 11 与 Server 2022/2025 未实测/未覆盖，真实恢复未执行。"
---

# Windows 备份与恢复（ops-win-backup-recovery）

## 这是什么

这是一份 **Windows 备份与恢复链的 L0 只读取证、可恢复性核验与变更门禁技能**。它回答四个问题：

1. 这台 Windows 机器或服务器当前有哪些备份/恢复能力：VSS、Windows Server Backup、影子副本、系统保护/还原点、文件历史，还是第三方产品或云控制台？
2. 备份链处于什么状态：服务/提供程序/writer、影子副本与卷影存储、备份作业与版本、还原点、备份目标容量和可达性，有没有失败、缺失、截断或权限盲区？
3. 现有证据能否证明“有备份”，还是只能证明“任务曾成功”或“某个列表存在”？恢复目标、恢复介质、恢复前的驱动/域/BitLocker/服务窗口是否已核验？
4. 下一步是补 L0 证据、分流到存储/服务器角色/调度/服务/更新/安全技能，还是形成带备份、回滚、不可逆声明与复验标准的 L1–L4 变更提案？

它只读取本机与授权范围内的备份元数据、服务状态、只读事件和配置摘要；不启动真实备份或恢复，不删除影子副本/备份集，不读取备份数据内容、恢复密钥、私钥、用户文件或无关目录。首批完整基线为 Windows 10/11 与 Windows Server 2022/2025，Server Core 仅做能力探测；2026-12-25 W-07 已在 Windows 10 Enterprise LTSC 2019 隔离 VM（管理员 PS5.1、Session 0；实际快照 `pre-win-update-rescue`，预设 `pre-win-backup-recovery-01` 至 `-12` 不存在）部分执行，未全量 PASS；Windows 11 未实测、Server 2022/2025 未覆盖，T08/T12 与真实恢复未执行。

- **加载即授权 L0**：只读查询、只读备份/GPO 元数据、限窗事件查询、受控证据保存与脱敏不需要重复询问；只读不等于授权备份、恢复或修改配置。
- **先确认边界再判断**：先识别 Windows 版本/角色、备份产品、工具可用性与权限，再进入 VSS、影子副本、备份作业、还原点、目标容量分支；不把第三方产品名、“任务成功”或“有列表”当作可恢复。
- **结论先行**：第一段给出方向、已验证、未验证、最高风险和下一步；命令、字段与长证据放后面。
- **证据带状态**：每组和关键子项使用 8 个统一状态；空白、无权限、工具缺失、预算耗尽和跳过项分别标记，不用“无异常”代替。
- **恢复与取证分离**：报告命名 `winbackup-<TAG>-<DATE>.md`；受控证据目录 `%ProgramData%\ops-win-backup-recovery\evidence\<UTC>-<ID>\`；备份目录 `%ProgramData%\ops-win-backup-recovery\backups\<UTC>-<ID>\`。聊天和公开报告只保留最小必要、脱敏后的证据；原始输出不进入仓库或公开报告。
- **备份与变更分离**：只读查询只写证据目录；备份目录不覆盖已有文件。所有恢复、覆盖和破坏性操作留在提案与人工授权路径，不在 L0 执行。
- **不覆盖边界**：不覆盖第三方备份产品的完整恢复、Exchange/SQL Server 应用恢复、云备份控制台、BitLocker 密钥找回、服务器角色恢复、远程扫描、真实备份或恢复执行；Server 2016/2019 仅作能力探测/后续适配。
- **与其他技能分工**：`ops-win-storage-manager` 负责存储对象与文件系统；`ops-win-server-triage` 负责服务器角色层；`ops-win-scheduler` 负责计划任务调度；`ops-win-service-manager` 负责服务/驱动生命周期；`ops-win-update-rescue` 负责更新失败救援；`ops-win-security-audit`、`ops-win-share-acl`、`ops-win-process-manager` 负责各自专项；`ops-change-safety`、`ops-incident-report`、`ops-bug-triage` 负责变更门禁、报告和分流。本技能只承担 **备份/恢复链取证、可恢复性前置核验与恢复门禁**。

---

## 1. 结论卡与分流

先写固定结论：

> **结论**：方向 `<A–I>`；平台/产品 `<Windows 10/11、Server 2022/2025、第三方或未知>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、恢复前置条件、未检查项>`；最高风险：`<L0–L4>`；下一步：`<L0 补证、分流、备份补强或变更/恢复提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 平台/权限/工具边界** | 版本、角色、PowerShell、备份工具或权限不足以判断 | G0 版本/权限/工具 × G1 服务 × G7 权限/策略 | 补齐 G0；工具缺失/无权限/未覆盖分别标状态 |
| **B. VSS/提供程序/writer 异常** | VSS 服务、provider 或 writer 方，或 writer 报错、超时、状态不稳定 | G1 服务/provider/writers × G6 VSS 事件 × 重试样本 | 只读补证与事件交叉；不自动重启服务或重建 writer |
| **C. 影子副本/卷影存储异常** | 影子副本缺失、卷影存储不足、旧副本自动删除、保留策略冲突 | G2 `shadows`/`shadowstorage` × G6 volsnap/VSS 事件 × 卷容量 | 影子副本≠备份；不删除或创建；补目标/保留证据 |
| **D. Windows Server Backup/wbadmin 作业/版本异常** | 备份作业失败、没有版本、计划未运行、目标无空间或工具缺失 | G3 `wbadmin get versions/status` + 模块只读命令 × G6 备份事件 | 区分未配置/失败/半成功/未检查；不启动备份或恢复 |
| **E. 系统保护/还原点异常** | 还原点为 0、系统保护未启用、还原点与备份机制混淆 | G4 `Get-ComputerRestorePoint` + 系统保护配置 × G2 影子副本证据 | 还原点不是备份；输出补证与策略说明 |
| **F. 备份目标/容量/恢复前置条件异常** | 目标不可达、容量不足、路径凭据问题、备份链或恢复介质不齐 | G5 目标/容量/可达性 × G3 备份版本 × G7 ACL/权限 | 不以“磁盘满了”或“无版本”直接归因；形成恢复前检查清单 |
| **G. 事件/依赖/交叉验证矛盾** | 服务、版本、任务、事件时间线互相矛盾或证据不足 | G6 事件/依赖/任务 × G1–G5 至少两类来源 | 保留冲突证据、标不确定；只选定向只读探针 |
| **H. 范围外/第三方产品** | 第三方备份产品、云备份 console、Exchange/SQL 应用恢复、BitLocker 密钥找回 | G0 产品探测 × 边界确认 | 明确“不在首批范围/未知/不适用”，不编造覆盖 |
| **I. 变更/恢复提案** | 需要修改备份计划、保留策略、目标、系统保护或执行受控恢复 | 已完成 L0 证据 × 恢复前置条件 × 备份/回滚 | 退出 L0，形成变更单并过三道闸门 |

**分流顺序**：

1. 先确认问题属于备份/恢复链、通用主机、存储、服务器角色、调度、服务、更新还是安全边界。主机事实转 `ops-win-host-triage`；存储卷/文件系统转 `ops-win-storage-manager`；角色与域/DNS/AD 等转 `ops-win-server-triage`；计划任务转 `ops-win-scheduler`；服务/驱动转 `ops-win-service-manager`；更新后异常转 `ops-win-update-rescue`；安全审计转 `ops-win-security-audit`；变更门禁、报告与 Bug 分流走 `ops-change-safety`、`ops-incident-report`、`ops-bug-triage`。
2. 先跑 G0，确认 Windows 版本、PowerShell 5.1、权限上下文、工具与备份产品边界；Server Core 仅按能力探测处理。
3. 再跑 G1，确认 VSS/备份服务、provider、writers；由事实决定 G2–G7 的裁剪，不把全部探针盲目跑满。
4. 依次覆盖影子副本/卷影存储、Windows Server Backup/wbadmin、系统保护/还原点、备份目标与恢复前置条件；每个方向至少用两类独立证据交叉验证。
5. 出现异常且证据一致时才标“异常”；单信号、时间线缺失或权限缺失标“不确定/未检查/无权限”。
6. 任何创建/删除影子副本、修改卷影存储上限、修改备份计划/保留、启用/禁用系统保护、覆盖式恢复、系统状态/系统映像恢复、启动或裸机恢复都必须退出 L0，按第 5 节形成变更单。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 L0 只读白名单与禁止项

**默认允许的 L0**：

- 平台与身份：`$PSVersionTable`、`Get-CimInstance Win32_OperatingSystem`、`Get-CimInstance Win32_ComputerSystem`、`Get-TimeZone`、`whoami /user`、`whoami /groups`、`Get-Command`、`Get-Module -ListAvailable`、`Get-Service`；
- VSS/服务与提供程序：`vssadmin list writers`、`vssadmin list providers`、`Get-Service VSS,swprv,SDRSVC,SPP,WBEngine,fhsvc`；
- 影子副本与卷影存储：`vssadmin list shadows`、`vssadmin list shadowstorage`、`Get-CimInstance Win32_ShadowCopy`、`Get-CimInstance Win32_ShadowStorage`；
- Windows Server Backup 只读查询：`wbadmin get versions`、`wbadmin get status`、已明确版本的 `wbadmin get items -version:<version>`、`Get-WBSummary`、`Get-WBBackupTarget`、`Get-WBSchedule`、`Get-WBJob -Previous <n>`、`Get-WBPolicy`（仅作为只读元数据；如 cmdlet 可用）；
- 系统保护/还原点：`Get-ComputerRestorePoint`、只读系统保护设置、`Get-Service SPP,fhsvc`；
- 目标和容量：`Get-Volume`、`Get-PSDrive -PSProvider FileSystem`、`Get-SmbMapping`、对用户明确授权的单个目标路径执行 `Test-Path -LiteralPath`；
- 权限/元数据：`Get-SmbShare`/`Get-SmbShareAccess`（仅授权目标）、`Get-Acl`（仅明确授权的单个目标）、`Get-LocalGroupMember -Group 'Backup Operators'`（输出脱敏）；
- 事件与只读元数据：`Get-WinEvent`（限定日志、时间窗和条数）、`Get-ScheduledTask` 中与备份任务相关的只读查询、受控目录保存脱敏报告/摘要/事件片段与哈希。

**L0 中禁止**：

- `vssadmin create shadow`、`vssadmin delete shadows`、`vssadmin resize shadowstorage`、`vssadmin add shadowstorage`、`vssadmin revert shadow` 等任何影子副本或卷影存储写操作；
- `wbadmin start backup`、`wbadmin start recovery`、`wbadmin start sysrecovery`、`wbadmin delete backup`、`wbadmin delete systemstatebackup`、`wbadmin enable backup`、`wbadmin disable backup`、`wbadmin stop job`；
- `Checkpoint-Computer`、`Enable-ComputerRestore`、`Disable-ComputerRestore`、`Restore-Computer`、`rstrui` 或任何还原点/系统保护写操作；
- `Set-WBSchedule`、`Set-WBPolicy`、`Set-WBBackupTarget`、`Remove-WBBackupSet`、`New-WBBackupTarget` 等 Windows Server Backup 配置/恢复写命令；
- `New-PSDrive`/`Remove-PSDrive`（用于创建映射）、`net use` 变更、共享/ACL 修改、服务启动/停止/重启、注册表写入、注册/卸载备份产品；
- 覆盖式恢复、系统状态恢复、系统映像/裸机恢复、BitLocker 恢复密钥读取或导出、备份数据内容浏览、还原文件到原位置；
- 远程扫描、批量枚举未授权主机/网段、读取与本机备份链无关的用户文件、私钥、令牌、密码或凭据。

### 2.2 8 个统一状态与汇总优先级

| 状态 | 定义（备份/恢复语境） | 示例 |
|---|---|---|
| **正常** | 关键观测有可复核读数、事件或目标状态支持，且相互一致 | VSS writers 稳定、备份版本列表可读、目标可达；在已有证据范围内没有失败记录 |
| **异常** | 有可复核证据指向失败、缺失或配置矛盾 | VSS writer 报错且事件一致；备份作业失败且无可用版本；卷影存储上限导致旧副本删除 |
| **不确定** | 已有证据不足、单信号或时间线矛盾，无法定因 | 任务显示成功但版本列表不可读；影子副本存在但无备份版本；事件时间窗缺失 |
| **未检查** | 预算、探针上限、范围或执行顺序导致未执行 | 未检查第三方产品；未检查远程目标；未检查部分事件通道 |
| **无权限** | 访问 VSS、wbadmin、事件、注册表、目标或 ACL 时被拒绝 | 非管理员无法读取 VSS/备份事件；SMB 目标凭据未提供 |
| **不适用** | 平台/产品/功能确定不存在，且有依据 | 客户端未安装 Windows Server Backup 功能；没有影子副本功能 |
| **工具缺失** | 所需命令、模块、服务提供者或日志通道不存在 | `wbadmin` 不可用；Windows Server Backup 模块缺失；无事件通道 |
| **超时或部分完成** | 命令/组超时、输出截断、对象上限到达或结果不完整 | `vssadmin` 超时；事件超过 20 条；对象超过 200 项；预算耗尽 |

汇总优先级（高到低）：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常**；`不适用`单独标注，不参与冲突覆盖。不得把“未检查”写成正常，也不得把“无权限/工具缺失”写成“没有该对象”。

### 2.3 总预算、组预算与停止线

整轮总预算 **90 秒**、顶层只读探针 **≤60** 条。G0–G8 预算：

| 组 | 关注点 | 秒 | 探针上限 |
|---|---|---:|---:|
| G0 | 平台/版本、PowerShell、权限、时间/时区、工具与范围 | 5 | 4 |
| G1 | VSS/备份服务、提供程序、writers、服务依赖 | 11 | 7 |
| G2 | 影子副本、卷影存储、分配/使用量、保留与自动删除线索 | 14 | 9 |
| G3 | Windows Server Backup/`wbadmin`、版本、作业历史、计划、目标容量 | 13 | 8 |
| G4 | 系统保护、还原点、以前版本、文件历史及其边界 | 10 | 7 |
| G5 | 恢复目标、空间、介质/路径可达性、可恢复性前置条件 | 13 | 8 |
| G6 | 事件、服务依赖、任务状态与交叉验证 | 10 | 6 |
| G7 | 权限、组策略、备份操作员、目标 ACL、远程管理边界 | 9 | 6 |
| G8 | 汇总、等级/门禁、盲区、报告与停止 | 5 | 5 |
| **合计** | | **90** | **60** |

- 82 秒起不再启动新探针；88 秒停止采样并收束；90 秒硬截止；单探针默认 **8 秒**，幂等只读探针允许最多 1 次重试，时间序列最多 3 个样本。
- 每组到点即停，保留部分结果并标“超时或部分完成”；不把预算用满当作目标，优先保留服务/配置 + 事件 + 至少一个交叉来源。
- 先跑 G0、G1，由事实决定后续裁剪；已有 `ops-win-host-triage` 等报告时复用事实，只补备份/恢复链缺口。
- 不重复全量枚举，不把“列表存在”当作恢复能力，不把计划或静态矩阵当成已执行结果。

### 2.4 输出截断与对象上限

- 单命令 stdout **64 KiB / 120 行**；stderr **16 KiB**；单组原始输出 **256 KiB**；本轮采集总量 **1 MiB**；报告 **32 KiB / 300 行**；每类对象最多 **200 项**；异常样本最多 **20 条**；事件每频道最多 **20 条**（时间窗默认最近 7 天），单事件消息截断 **2 KiB**。
- 超限必须写入 `[truncated: ...]`、剩余盲区和“超时或部分完成”；不得静默截断，也不得用结论口吻补全未读内容。
- 所有命令记录退出码、耗时、时间窗、权限上下文、截断状态；未执行项不得以空白或“无异常”代替。
- 用户提供精确对象名、备份目标、卷、日期或版本时优先深挖该对象，不必全量深挖所有对象。

### 2.5 脱敏、隐私与证据边界

- `<redacted>` 用于账号、主机名、域名、计算机名、IP/MAC、UNC/本地备份路径、卷 GUID、备份目标与媒体标识、事件消息中的账号路径、序列号、证书/密钥标识、目标 ACL 主体等；需要保持对象身份时使用稳定内部别名（如 `VOL-A`、`TARGET-1`、`WRITER-A`、`EVENT-X`）。
- 保留用于复核的必要字段：Windows 版本/Build、Windows 角色、是否 Server Core、PowerShell 版本、服务状态、时间、错误码、事件 ID、对象类型、计数、卷/目标类型、备份版本时间与状态；SID、账号、IP、域名只在必要时保留并脱敏。
- 不读取或输出恢复密钥、明文口令、令牌、哈希、私钥、备份数据内容、无关用户文件、完整事件原始消息、证书私钥、BitLocker 恢复材料。
- 事件日志、VSS/备份日志、目标路径可能包含用户、业务与路径信息；只摘取判定必要字段并脱敏。原始输出进入受控证据目录，不进入仓库、公开报告或聊天。

---

## 3. G0–G8 只读取证组（90 秒 / 60 探针上限）

> 以下命令均为**设计示例**，使用前按 Windows 10/11 或 Server 2022/2025、Server Core/Desktop Experience、已安装备份角色和 PowerShell 5.1 调整可用属性；每条命令均受组预算、超时、输出上限和脱敏规则约束。只读示例中不得出现写命令、备份/恢复或远程扫描命令。

### G0 平台、权限、工具与范围（5 秒 / 4 探针）

- 读取 OS Caption/Version/Build、ProductType、架构、PowerShell 版本、时区和管理员/非管理员上下文。
- 只做工具与备份产品“是否可用”的发现，不判定备份健康。

```powershell
$PSVersionTable | Select-Object PSVersion, PSEdition, OS
Get-CimInstance Win32_OperatingSystem |
  Select-Object Caption, Version, BuildNumber, ProductType, OSArchitecture
Get-CimInstance Win32_ComputerSystem | Select-Object Domain, PartOfDomain, DomainRole
whoami /user; whoami /groups
Get-TimeZone | Select-Object Id, DisplayName, BaseUtcOffset
$names = 'vssadmin','wbadmin','Get-WBSummary','Get-WBBackupTarget','Get-WBJob','Get-WBSchedule','Get-ComputerRestorePoint','Get-CimInstance','Get-WinEvent'
$names | ForEach-Object {
  [pscustomobject]@{ Name = $_; Available = [bool](Get-Command $_ -ErrorAction SilentlyContinue) }
}
Get-Service VSS,swprv,SDRSVC,SPP,WBEngine,fhsvc -ErrorAction SilentlyContinue |
  Select-Object Name, Status, StartType
```

**观察**：Windows 客户端与 Server 的备份功能、模块和 cmdlet 可用性不同；Server Core 只做能力探测。命令缺失记为“工具缺失”，不推断没有备份；ProductType/Server 角色不能确认时标未检查。

### G1 VSS/备份服务、提供程序与 writers（11 秒 / 7 探针）

- 读取 VSS 与备份相关服务的状态/启动类型、VSS providers 与 writers 的状态；用两类以上证据区分配置、权限、瞬时错误和服务故障。
- `vssadmin` 命令必须只使用 `list`；不重启服务、不清理 writer、不改配置。

```powershell
vssadmin list providers
vssadmin list writers
Get-Service VSS,swprv,SDRSVC,SPP,WBEngine,fhsvc -ErrorAction SilentlyContinue |
  Select-Object Name, DisplayName, Status, StartType
$since = (Get-Date).AddDays(-7)
Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'VSS'; StartTime = $since; Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
```

**观察**：`list writers` 的 Stable 只表示该时点的 writer 状态，不代表备份集可恢复；瞬时错误需有限重试并看事件。无权限、提供程序缺失、writer 方分别标记。事件消息只摘字段并脱敏。

### G2 影子副本与卷影存储（14 秒 / 9 探针）

- 读取影子副本列表、卷影存储分配/使用/上限、创建来源和保留/删除线索。
- 影子副本不是备份；同盘影子副本不能证明异盘/异地可恢复。

```powershell
vssadmin list shadows
vssadmin list shadowstorage
Get-CimInstance Win32_ShadowCopy -ErrorAction SilentlyContinue |
  Select-Object -First 50 ID, VolumeName, InstallDate, ShadowID
Get-CimInstance Win32_ShadowStorage -ErrorAction SilentlyContinue |
  Select-Object Volume, DiffVolume, AllocatedSpace, UsedSpace, MaxSpace
$since = (Get-Date).AddDays(-7)
Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'volsnap'; StartTime = $since; Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
```

**观察**：记录副本数量、时间范围、卷影存储上限与分配/使用量；旧副本自动删除、容量不足和计划冲突只作为线索，需要事件与卷容量交叉。输出中的卷 GUID、路径和机器名脱敏；只读操作不得创建、删除或调整卷影存储。

### G3 Windows Server Backup/`wbadmin` 作业、版本与计划（13 秒 / 8 探针）

- 先确认 Windows Server Backup 功能/模块/`wbadmin` 与权限是否可用，再读取版本、状态、计划、目标和最近作业历史。
- 不调用 `wbadmin start`/`delete`/`enable`/`disable`/`stop job`；不进行任何恢复。

```powershell
Get-Command wbadmin, Get-WBSummary, Get-WBBackupTarget, Get-WBSchedule, Get-WBJob, Get-WBPolicy -ErrorAction SilentlyContinue |
  Select-Object Name, CommandType, Source
wbadmin get versions
wbadmin get status
$module = Get-Module -ListAvailable WindowsServerBackup -ErrorAction SilentlyContinue
if ($module) {
  Import-Module WindowsServerBackup -ErrorAction SilentlyContinue
  Get-Command -Module WindowsServerBackup -ErrorAction SilentlyContinue | Select-Object Name
  Get-WBSummary -ErrorAction SilentlyContinue | Select-Object *
  Get-WBBackupTarget -ErrorAction SilentlyContinue |
    Select-Object Label, TargetType, Disk, MountPoint, IsNetworkTarget
  Get-WBSchedule -ErrorAction SilentlyContinue | Select-Object Day, Time
  Get-WBJob -Previous 5 -ErrorAction SilentlyContinue |
    Select-Object JobType, Status, StartTime, EndTime, ErrorMessage
}
```

**观察**：`wbadmin get versions` 空结果可能表示未配置、权限不足、卷/目标不可读或工具边界；不能直接判“没有备份”。任务成功、版本存在、目标容量与恢复前置条件分别判定。第三方产品、模块缺失或未授权目标按边界标状态；不以 `Get-WBSummary` 单项结论覆盖全部证据。输出中的目标标签、磁盘/挂载点和路径脱敏。

### G4 系统保护、还原点、以前版本与文件历史（10 秒 / 7 探针）

- 读取系统保护相关设置、还原点列表和文件历史/服务元数据；还原点、以前版本、影子副本与备份集是不同机制。
- 不启用/禁用系统保护，不创建或恢复还原点，不恢复文件。

```powershell
Get-ComputerRestorePoint -ErrorAction SilentlyContinue |
  Select-Object -First 50 SequenceNumber, Description, CreationTime
Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -ErrorAction SilentlyContinue |
  Select-Object DisableSR, RPSessionInterval, DiskPercent
Get-Service SPP,fhsvc -ErrorAction SilentlyContinue | Select-Object Name, Status, StartType
Get-SmbMapping -ErrorAction SilentlyContinue | Select-Object LocalPath, RemotePath, Status
```

**观察**：还原点为 0 可能来自策略、OEM 默认、权限或系统保护未启用；需与设置/服务/事件交叉。还原点不备份所有用户数据，不能代替 Windows Server Backup 或独立备份。文件历史只做服务/策略与边界核查，不枚举用户数据。

### G5 备份目标、容量与恢复前置条件（13 秒 / 8 探针）

- 只针对用户明确授权的目标或本机已发现的备份目标做可达性、空间、介质与恢复前置核验；不扫描未授权网络或批量枚举共享。
- 不执行恢复，不覆盖数据，不挂载恢复介质到生产位置。

```powershell
Get-Volume -ErrorAction SilentlyContinue |
  Select-Object DriveLetter, FileSystemLabel, FileSystem, DriveType, HealthStatus, Size, SizeRemaining
Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue |
  Select-Object Name, Root, Used, Free
Get-SmbMapping -ErrorAction SilentlyContinue | Select-Object LocalPath, RemotePath, Status
# 仅在用户明确给出目标路径时：
# Test-Path -LiteralPath '<TARGET>' -PathType Container
# Get-Volume -DriveLetter '<LETTER>' | Select-Object DriveLetter, FileSystem, SizeRemaining
```

**恢复前置检查**（只读）：

- 备份版本/恢复点是否存在、日期与保留是否满足需求，备份链和介质是否可读；
- 恢复目标是否有足够空间、目标/介质是否可达且未被占用；
- 恢复目标主机是否为客户机/服务器、域/BitLocker/驱动/服务窗口是否会受影响；
- 是否具备独立的可读备份副本或已核准的隔离恢复环境；
- 是否获得 L4 手工授权与带外控制台。上述条件不齐时只输出“不可确认/需补证/需演练”，不把“列表存在”写成“可恢复”。

### G6 事件、服务依赖、任务状态与交叉验证（10 秒 / 6 探针）

- 限定时间窗、频道和条数查询 VSS、volsnap、备份/服务/系统日志；不读取全量日志。
- 将备份版本/作业时间、服务状态、目标可达性和事件时间线相互交叉。

```powershell
$since = (Get-Date).AddDays(-7)
Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'VSS'; StartTime = $since; Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'volsnap','Ntfs','Service Control Manager'; StartTime = $since; Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
Get-WinEvent -ListLog *Backup* -ErrorAction SilentlyContinue | Select-Object LogName, IsEnabled, RecordCount
Get-ScheduledTask -ErrorAction SilentlyContinue |
  Where-Object { $_.TaskPath -match 'Backup' -or $_.TaskName -match 'Backup' } |
  Select-Object -First 30 TaskPath, TaskName, State
```

**观察**：事件通道可能缺失、被策略关闭或需要更高权限；无事件不等于无故障。时间窗、过滤条件、原始条数/截断数要记录；事件消息中的账号、路径、机器名脱敏。日志缺失/权限不足分别标记，不能用“无错误”替代。

### G7 权限、组策略、备份操作员与目标 ACL（9 秒 / 6 探针）

- 检查当前会话权限、Backup Operators 成员（脱敏）、目标 ACL/SMB 权限、相关组策略与管理通道；不修改 ACL、组或策略。
- 只读取用户明确授权的目标；不读取凭据、密码、私钥、恢复密钥。

```powershell
whoami /groups
Get-LocalGroupMember -Group 'Backup Operators' -ErrorAction SilentlyContinue |
  Select-Object -First 50 Name, ObjectClass
Get-Service WinRM,TermService -ErrorAction SilentlyContinue | Select-Object Name, Status, StartType
Get-SmbShare -Name '<AUTHORIZED_SHARE>' -ErrorAction SilentlyContinue
Get-SmbShareAccess -Name '<AUTHORIZED_SHARE>' -ErrorAction SilentlyContinue |
  Select-Object Name, AccountName, AccessControlType, AccessRight
Get-Acl -LiteralPath '<AUTHORIZED_TARGET>' -ErrorAction SilentlyContinue |
  Select-Object Owner, AccessToString
```

**观察**：管理员上下文、备份操作员成员、SMB/ACL 与备份目标权限需分开记录；凭据不足/路径不可达/ACL 拒绝分别为“无权限/不确定/目标不可达”。`Get-GPO`/`gpresult` 仅在确有备份相关策略问题时、以限定对象只读使用；不扫描全量 GPO，不输出策略正文或凭据。

### G8 汇总、风险门禁、盲区与报告（5 秒 / 5 探针）

- 汇总各方向状态、证据时间线、冲突与未检查项；计算最高风险和下一步。
- 严格区分“有备份”“有成功任务”“可读取版本”“可恢复”“未验证”；不得承诺已经可恢复。

```text
结论卡：方向 / 平台与产品 / 已验证 / 未验证 / 最高风险 / 下一步
状态汇总：异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常；不适用单列
证据表：命令或来源 / 时间窗 / 权限 / 状态 / 截断 / 脱敏别名
门禁：L0 只读 / L1–L4 变更或恢复提案 / 人工最后授权
```

---

## 4. 判定与交叉验证规则

- **四种对象分开判定**：影子副本、还原点、备份版本/备份集、备份作业成功状态各自取证；它们不是同一对象，不能互相替代。
- **四类证据交叉验证**：①对象存在/数量；②时间、版本与保留策略；③可访问性与目标容量；④失败事件/日志或成功任务历史。至少两类独立证据一致才支持方向判断；只有列表或只有任务成功时写“不确定/未检查”。
- **VSS writer 稳定**不能证明备份完整或恢复可用；**备份任务成功**不能证明版本可读或目标可恢复；**目标容量充足**不能证明备份链可用；**影子副本存在**不代表异盘/异地备份存在。
- **证据冲突**：保留原始值与来源，分别写状态和时间线；无法解决时标“不确定”，只选定向只读探针补充，不通过推测填补。
- **报告必须区分**：已证实正常、已证实异常、无法取证、尚未检查、工具/权限缺失；未检查项写明预算/范围/权限原因。
- **跨技能交叉**：涉及存储对象转 `ops-win-storage-manager`，服务器角色/域转 `ops-win-server-triage`，计划任务/SID 权限转 `ops-win-scheduler`、`ops-win-service-manager`、`ops-win-security-audit` 等；本技能只保留备份链所需的交叉证据与门禁。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

| 级别 | 定义 | 典型操作 | 约束 |
|---|---|---|---|
| **L0** | 只读 | 列表、状态、只读事件、只读配置/版本/容量查询 | 加载即授权；不写对象、不触发作业、不恢复 |
| **L1** | 低影响、可逆配置 | 仅 common `ops-change-safety` 可接受的低影响调整 | 本技能不默认提供独立 L1 模板；也须满足三道闸门 |
| **L2** | 单机低影响恢复演练/服务启停 | 非关键主机单次低影响备份/恢复演练或单服务启停 | 确认非生产、非关键目标、可丢弃数据；走通用闸门 |
| **L3** | 备份/系统保护配置或受控恢复 | 备份计划/保留策略/目标参数、系统保护开关、卷影存储上限、单个恢复点到备用位置 | 需变更单、前置证据、回滚/复验与人工确认 |
| **L4** | 不可逆/高影响 | 删除影子副本/备份集/备份目录、覆盖式恢复、系统状态/系统映像恢复、启动或裸机恢复、域控或关键业务恢复、强制改 VSS/备份配置、批量或不可逆操作 | 必须高危确认、带外控制台/IPMI/VM 控制台、可验证隔离快照、外部独立可读备份、可取消延时回滚；远程会话不得为唯一管理面 |

**三道闸门**（所有 >L0，统一走 `ops-change-safety`）：

1. **核对校验**：对象、原值/预期值、精确命令、依赖、影响范围、备份与证据路径已核对；变更前保存原值、配置、计划/任务信息、卷影/备份列表、事件片段、服务状态；备份文件落盘后校验存在、大小非零、可读与 ACL。
2. **危险操作确认（先出变更单）**：写明变更对象、精确命令、影响范围、风险等级、回滚步骤或不可回滚声明、复验标准、授权级别与人工确认点；不得把“有备份”写成“可恢复”。
3. **人工最后授权**：由授权人确认维护窗口、带外入口、回连路径、恢复介质和停止条件；执行中单次只动一个对象，前后对比，失败立即停手并调用回滚。

- **L4 高危**额外要求：带外控制台/IPMI/VM 控制台、可验证的隔离 VM 快照、外部独立可读备份副本、可取消的延时回滚和停止条件；对影子副本/备份集/数据恢复类不可逆动作，必须说明外部独立备份是否可读、可还原及由谁授权；只有本机副本时不得宣称可回滚。
- **L0 禁止**：`vssadmin delete shadows`、`wbadmin start recovery`、`rstrui`、任何创建/恢复/覆盖操作；只在报告或变更提案中出现，不在探针中执行。

---

## 6. 远程/管理面保护与变更顺序

- 先识别 RDP/WinRM、SMB 备份目标、域控/DNS、BitLocker、备份服务和远程管理依赖；恢复/重启可能断开远程路径，变更前确认带外入口与回连路径。
- 先做低影响只读核验与备份，再按已验证依赖顺序执行；单次只动一个对象，前后对比，失败立即停手并调用回滚。
- 系统还原/系统映像恢复前确认驱动、域成员、BitLocker、服务窗口、业务影响与备份目标容量；不远程盲目重启，不把远程会话作为唯一管理面。
- 对备份目标凭据只报告“已提供/未提供/不可验证”，不输出密码或令牌；网络目标只在授权范围内可达性核验，不扫描网段。

---

## 7. 备份、回滚与复验

- 所有 >L0 在变更前落盘原值、配置、计划任务/调度 XML、卷影/备份列表、事件片段和相关服务状态；备份目录建议 `%ProgramData%\ops-win-backup-recovery\backups\<UTC>-<ID>\`，限制 ACL，落盘后校验存在、大小非零、可读性。
- 对影子副本/备份集/数据恢复类不可逆动作，需明确外部独立备份是否可读、是否可还原、由谁授权；仅有本机副本不得宣称可回滚。
- 每个变更单必须给出回滚步骤或明确“不可回滚部分”，以及复验命令和期望输出；恢复目标主机/位置、覆盖范围和授权级别需写清。
- **复验标准**：VSS/备份服务状态、writers、影子副本与卷影存储数值、备份版本/任务历史、还原点、恢复目标可达性至少复测一项相关证据；条件允许时在备用位置/隔离环境做恢复演练并记录结果，不以“列表存在”替代恢复演练，不以静态计划代替动态结果。

---

## 8. 报告与变更提案

- 报告包含：环境与权限、证据表（命令/来源/时间/状态/截断）、交叉验证、已证实异常、盲区、状态汇总、风险等级、下一步；报告命名 `winbackup-<TAG>-<DATE>.md`。
- 变更提案单独成节：变更对象、原值/预期值、精确命令、影响范围、备份位置与读取验证、回滚步骤或不可回滚声明、复验标准、授权级别与人工确认点。
- 不把“已备份”写成“可恢复”；不输出恢复密钥、密码、私钥或完整敏感路径；报告中的账号、主机名、域名、IP、UNC/本地路径、卷 GUID、目标/媒体标识等使用 `<redacted>` 或稳定别名。

---

## 9. 常见误判（24 条）

1. 备份任务成功不等于备份集可恢复；还要核验目录、链与目标。
2. 最新备份点不等于最新业务数据；备份时点与保留策略可能不同。
3. VSS writer 显示 Stable 不等于数据已备份或可一致恢复。
4. writer 无错误不等于 provider/目标/介质健康。
5. 影子副本不是备份；同盘副本可能随磁盘或勒索事件一起丢失。
6. 卷影存储上限可能触发旧影子副本自动删除。
7. 没有影子副本列表不等于从未备份；权限、provider、动态卷与清理策略都会影响。
8. `wbadmin` 缺失不等于没有备份；客户端、Server 与第三方产品路径不同。
9. 备份版本列表存在不等于恢复介质和目标已就绪。
10. 备份目标容量小不等于备份失败；配额、保留与归档标志同样影响。
11. 备份计划任务被禁用不等于备份失败；应查任务历史与备份应用日志。
12. 系统还原点、以前版本、备份集是不同机制，别混写。
13. 系统还原不恢复用户数据，也不能替代完整备份。
14. 只保护一个卷的系统保护不能覆盖其他盘的数据。
15. 还原点为 0 可能是 OEM/策略默认，只有结合策略与日志才能判定。
16. 只验证“文件存在/哈希”不等于验证了可恢复性；需要恢复演练。
17. 备份目标不可达可能是凭据、DNS、防火墙或网络，不要直接归因于磁盘损坏。
18. VSS writer 错误可能是瞬时状态；需要重复观察与事件交叉验证。
19. 无错误事件可能是日志回卷、权限或时区，不等于无故障。
20. 虚拟机快照不是客体备份；一致性依赖集成服务与应用。
21. 勒索或恶意破坏可能同时波及本机影子副本与在线备份。
22. 覆盖式恢复前要确认驱动、域、BitLocker、服务窗口与远程管理面。
23. Server Core、客户端与不同版本能力不一致，不能互相外推。
24. 备份目标容量、卷影上限与恢复目标容量必须分别核算。

---

## 10. Windows 基线

- 首批完整基线：Windows 10/11 与 Windows Server 2022/2025；PowerShell 5.1；Server Core 仅做能力探测，不把 Server Core 与 Desktop Experience 的能力互相外推；Server 2016/2019 仅作能力探测/后续适配。
- 通用命令族：`vssadmin list writers/providers/shadows/shadowstorage`、`Get-CimInstance Win32_ShadowCopy`/`Win32_ShadowStorage`、Windows Server Backup 的 `wbadmin get versions/status/items` 以及 `Get-WBSummary`、`Get-WBBackupTarget`、`Get-WBSchedule`、`Get-WBJob -Previous <n>`、`Get-WBPolicy`、`Get-ComputerRestorePoint`、服务与事件日志只读查询；具体命令以静态实现稿和自检断言为准。
- 外部备份产品、云服务与 Exchange/SQL 应用恢复不在首批完整验证内；只能按可用元数据标未知或不适用，不编造命令或覆盖范围。
- 2026-12-25 W-07 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 部分执行（实际快照 `pre-win-update-rescue`；预设快照不存在），未全量 PASS；静态自检仍不等于动态恢复演练通过。

---

## 11. 与其他技能的衔接

- 通用主机事实或快速初筛走 `ops-win-host-triage` / `ops-win-quick-triage`；存储卷/文件系统/磁盘走 `ops-win-storage-manager`；服务器角色层（AD DS、DNS、DHCP、GPO、IIS、RDS）走 `ops-win-server-triage`；计划任务走 `ops-win-scheduler`；服务/驱动走 `ops-win-service-manager`；更新后异常走 `ops-win-update-rescue`；安全审计走 `ops-win-security-audit`；共享/ACL 走 `ops-win-share-acl`；进程/锁/句柄走 `ops-win-process-manager`。
- 变更护栏、报告与 Bug 分流分别走 `ops-change-safety`、`ops-incident-report`、`ops-bug-triage`；`ops-bug-triage` 的 Windows 分流需要可识别备份/恢复类问题。
- 不接管上述技能正文；只提供备份/恢复链所需的交叉证据、状态和门禁结论。备份策略/目标配置需要变更时交给变更安全三道闸门，实际执行另行授权。

---

## 12. 测试摘要与引用

- 独立测试矩阵：`docs/win-backup-recovery-test-matrix.md`（T01–T12，8 节结构；覆盖 VSS、卷影副本、备份作业、wbadmin、系统还原与恢复前核验；2026-12-25 W-07 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 部分执行，未全量 PASS；无标准用户、无外部可读备份/授权目标、无故障或写夹具，T08/T12 未执行）。
- 动态测试快照命名：`pre-win-backup-recovery-01` 至 `-12`；W-07 实际使用 `pre-win-update-rescue`（预设快照不存在），已执行部分只读/证据边界用例；T08/T12 与真实恢复未执行。
- 当前阶段：2026-12-25 W-07 动态结果已回填矩阵 §8；静态自检验证 SKILL/矩阵/文档/菜单/计数/编码/结构，不替代动态恢复演练。仍有 Windows 11/Server 2022/2025、可丢弃备份目标盘、外部可读备份副本、故障/写夹具及 T08/T12 真实恢复未覆盖，另行批准。
- 测试结果以状态记录为准：PASS / FAIL / 未执行 / 部分完成分别记录，禁止把计划当结果；静态断言不等于恢复演练。
- 24 条误判、L0–L4 分级、三道闸门、带外控制台、独立备份、快照与延时回滚是本技能验收固定项。

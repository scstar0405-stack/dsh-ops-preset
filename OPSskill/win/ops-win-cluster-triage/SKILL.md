---
name: ops-win-cluster-triage
description: "Windows Server 2022/2025 故障转移群集排障（PowerShell 5.1 基线）：按 G0–G8 对 WSFC 节点、Quorum/见证、群集网络、角色与资源、资源依赖、群集共享卷、事件和跨节点一致性做 L0 只读取证；总预算 90 秒、顶层探针 ≤60，使用 8 个统一状态与 <redacted> 脱敏，交付 L0–L4 风险门禁。高危群集变更须带外控制台、可验证快照或群集原生备份与可取消延时回滚，走三道闸门。仅在用户点名 Windows Server 故障转移群集排障.skill / WindowsFailoverClusterTriage.skill / ops-win-cluster-triage，或询问 WSFC、Failover Cluster、群集仲裁、节点状态、群集角色、CSV 排障时加载正文。首批基线 Windows Server 2022/2025，标注 Server Core 与 Desktop Experience 差异；不覆盖 Windows 10/11 桌面、Hyper-V/SQL Server/Exchange 应用级恢复、SAN/RAID/固件、Azure/VMware/Linux 集群或远程大范围扫描。当前动态测试未执行。"
---

# Windows Server 故障转移群集排障（ops-win-cluster-triage）

## 这是什么

这是一份 **Windows Server 2022/2025 故障转移群集（WSFC）L0 只读取证与变更门禁技能**。它回答四个问题：

1. 当前主机属于哪个群集、是否具备只读诊断条件，是 Server Core 还是 Desktop Experience，节点身份、功能安装状态、ClusSvc 状态和访问权限如何？
2. 群集状态是否跨节点一致：节点是否 Down/Paused/Draining/Evicted、Quorum 与见证如何配置、群集网络是否有通信风险、角色和资源的 Owner/状态/依赖链是否异常？
3. 角色切换、资源失败、网络或 CSV 异常是否得到节点、资源、依赖、事件与时间线的多重证据支持；现有证据能证实的部分和盲区分别是什么？
4. 下一步是补 L0 证据、分流到服务器角色/服务/存储/备份/更新/安全专项，还是形成带原生备份、回滚和复验标准的 L1–L4 变更提案？

它只读取本机或用户明确授权目标上的群集对象、事件与只读元数据；不做远程大范围扫描，不修改群集状态，不重启 ClusSvc 或节点，不导出凭据、证书私钥或完整事件载荷。Windows Server 2022/2025 Failover Cluster 是首批静态基线；当前没有 Windows Server 2022/2025 双节点群集 VM，动态测试尚未执行。

- **加载即授权 L0**：只读群集 cmdlet、限窗事件查询、受控证据保存与脱敏不需要重复询问；只读不等于授权变更。
- **先识别后取数**：先用 G0 确认平台、权限、FailoverClustering 功能与模块，再进入 G1–G7；不是群集节点时写入“不适用”。
- **结论先行**：先给方向、已验证事实、未验证项与下一步，再给命令和字段。
- **证据带状态**：每组和关键子项使用 8 个统一状态；空结果、无权限、工具缺失、预算耗尽和跳过项分开标记，不用“无异常”代替。
- **证据与变更分离**：只读证据写入 `%ProgramData%\ops-win-cluster-triage\evidence\<UTC>-<ID>\`；报告命名 `wincluster-<CLUSTER>-<DATE>.md`；变更前备份目录为 `%ProgramData%\ops-win-cluster-triage\backups\<UTC>-<ID>\`。原始输出保留在受控目录，公开报告只保留脱敏摘要。
- **不覆盖边界**：不覆盖 Windows 10/11 桌面、Windows Server 2019 及更早版本（仅能力探测）、Hyper-V/Storage Spaces Direct/SQL Server/Exchange 专用应用层、SAN/RAID/固件、Azure/VMware/Linux 集群、Kubernetes 或远程大范围扫描。
- **与其他技能分工**：AD DS/DNS/DHCP/GPO/IIS/RDS 角色内部故障走 `ops-win-server-triage`；普通服务走 `ops-win-service-manager`；桌面磁盘/卷走 `ops-win-storage-manager`；备份与恢复执行走 `ops-win-backup-recovery`；节点更新走 `ops-win-update-rescue`；安全面走 `ops-win-security-audit`。本技能承担 **群集对象层取证、交叉判定与群集变更门禁**。

---

## 1. 结论卡与分流

先写固定结论：

> **结论**：方向 `<A–H>`；目标群集/节点 `<CLUSTER / NODE>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；最高风险：`<L0–L4>`；下一步：`<补 L0 证据、分流或变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 群集节点/核心服务** | 节点 Down/Paused/Evicted、ClusSvc 异常、节点退出或加入线索 | G0 功能/权限 × G1 节点状态、ClusSvc × G7 事件 | 先补齐节点和跨节点视角；写可行性、Quorum 影响和门禁等级 |
| **B. 仲裁/见证** | 群集可能丢失仲裁，或见证不可用、投票变化 | G2 Quorum/Witness/投票 × G1 节点状态 × G7 事件 | 不修改见证；按当前配置与状态形成 L4 提案 |
| **C. 群集网络** | 心跳或客户端访问路径异常，群集网络/接口/优先级异常 | G3 Network/Interface × G1 节点 × G7 网络事件 | 区分群集通信与客户端可达性；网络设置默认为 L4 |
| **D. 群集角色与资源** | 群集角色 Offline/Failed、Owner/Preferred Owner 异常 | G4 Group/Resource × G5 依赖 × G7 角色/资源事件 | 区分计划内转移与意外失败；变更须过闸门 |
| **E. 资源依赖** | 依赖资源、Network Name/IP/Storage/Service 关系或失败传播异常 | G5 依赖树 × G4 资源状态/Owner × G7 事件 | 不修改依赖；输出依赖链和可能的失败传播 |
| **F. 共享存储/CSV** | 群集共享卷或群集磁盘状态、Owner、重定向 I/O 线索异常 | G6 CSV/群集磁盘 × G1 节点 × G7 存储事件 | 只读状态；底层 SAN/RAID 转交人工或存储团队 |
| **G. 事件与全局一致性** | 跨节点事件矛盾、时钟漂移、计划内切换与故障时间线混淆 | G1 节点 × G4 资源 × G7 事件时间线 × 时钟 | 统一时间窗，标出截断/无权限/不确定 |
| **H. 权限/工具/版本** | 普通用户、模块缺失、功能未安装、Server Core 或版本差异 | G0 权限/模块/功能/OS × G8 盲区 | 标为无权限/工具缺失/不适用；不据此推断无故障 |

**分流顺序**：

1. 先确认问题是否属于群集对象层；纯主机事实走 `ops-win-host-triage`，纯角色内部状态走 `ops-win-server-triage`，普通服务走 `ops-win-service-manager`，备份/恢复执行走 `ops-win-backup-recovery`，更新问题走 `ops-win-update-rescue`。  
2. 执行 G0，确认 Windows Server 2022/2025、PowerShell 5.1、FailoverClustering 功能、`FailoverClusters` 模块、管理员/普通用户权限、Server Core 或 Desktop Experience、群集访问权限和管理面入口。  
3. 执行 G1，确认当前节点、群集名称、节点状态视图、ClusSvc 与最近群集事件；多节点时逐节点比较。  
4. 按 A–G 进入对应分支，至少用两类证据交叉验证；不确定、权限缺失、工具缺失和超时分别保留状态。  
5. 任何改变 Quorum/见证、节点状态、群集网络、角色所有权、依赖、CSV/磁盘所有权、ClusSvc、节点或群集功能的操作都退出 L0，按第 5 节形成变更提案并过三道闸门。  

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 L0 只读白名单与禁止项

**默认允许的 L0**：

- 平台与权限：`Get-CimInstance Win32_OperatingSystem`、`Get-CimInstance Win32_ComputerSystem`、`Get-ComputerInfo`、`Get-ItemProperty`（只读 OS/功能元数据）、`Get-WindowsFeature Failover-Clustering`、`Get-Module FailoverClusters`、`Get-Command`、`whoami /user`、`whoami /groups`、`Get-TimeZone`、`w32tm /query /status`；
- 群集核心：`Get-Cluster`、`Get-ClusterNode`、`Get-Service ClusSvc`；
- 仲裁：`Get-ClusterQuorum`、`Get-ClusterNode` 的投票/权重字段（可用时）、群集属性只读查询；
- 群集网络：`Get-ClusterNetwork`、`Get-ClusterNetworkInterface`；
- 角色与资源：`Get-ClusterGroup`、`Get-ClusterResource`；
- 依赖与策略：`Get-ClusterResourceDependency`、`Get-ClusterResource` 的依赖/重启/失败策略字段（可用时）；
- 共享存储：`Get-ClusterSharedVolume`、`Get-ClusterSharedVolumeState`（可用时）、`Get-ClusterResource` 中磁盘资源状态；
- 群集权限：`Get-ClusterAccess`；
- 事件与元数据：`Get-WinEvent`（限定日志、时间窗、条数）及受控证据目录中的脱敏报告、摘要和哈希。

**L0 中禁止**（作为纯检查执行也不允许）：

- `Start-Cluster`、`Stop-Cluster`、`Restart-Service ClusSvc`、`Restart-Computer`、`Stop-Computer`；
- `Set-ClusterQuorum`、`Add-ClusterNode`、`Remove-ClusterNode`、`Suspend-ClusterNode`、`Resume-ClusterNode`、节点驱逐/排空命令；
- `Set-ClusterNetwork`、`Set-ClusterNetworkInterface`、修改节点/子网/优先级；
- `Start-ClusterGroup`/`Stop-ClusterGroup`、`Move-ClusterGroup`、`Start-ClusterResource`/`Stop-ClusterResource`、修改 Owner/Preferred Owner；
- 修改依赖、重启/失败策略、`Set-ClusterParameter`、修改群集名称/IP/CNO/AD 权限；
- 修改 CSV/群集磁盘/所有权/脱机状态、启动/停止 CSV、移动 CSV；
- `Test-Cluster`、`Get-ClusterLog`、`Get-ClusterLog -Destination` 等带写文件、生成日志或写群集状态的命令（需要导出时走 L1/L3 证据导出流程并过闸门）；
- 安装或移除 Failover Clustering、修改仲裁/见证、修改防火墙/RDP/WinRM、采集凭据、读取私钥或证书私钥；
- 自动修复、自动驱逐、自动重启节点或自动切换角色。 

### 2.2 8 个统一状态与汇总优先级

| 状态 | 含义 |
|---|---|
| **正常** | 在已解释范围内有可用、相互印证的只读证据，且符合预期 |
| **异常** | 存在明确、可复核的异常证据，或关键健康条件不满足 |
| **不确定** | 现象存在，但证据不足、时间线缺失或因果未确认 |
| **未检查** | 未执行或某项没有可取数据，原因需要单列 |
| **无权限** | 当前身份/访问控制导致看不到目标对象或字段 |
| **不适用** | 平台、角色、功能或对象根本不适用 |
| **工具缺失** | 所需 cmdlet、模块、功能或系统工具不可用 |
| **超时或部分完成** | 超时、截断、数量上限或提前收尾导致结果不完整 |

**汇总优先级**：**异常** > **无权限** > **工具缺失** > **超时或部分完成** > **未检查** > **不确定** > **正常**；**不适用** 单独保留原因，不拉低其他结论。

### 2.3 总预算、组预算与停止线

总预算 **90 秒**，顶层探针上限 **60 条**；单条命令默认超时 **8 秒**。总耗时到 **82 秒**停止开启新探针，**88 秒**停止采样，**90 秒**硬停止并标注已执行/未完成范围。

| 组 | 秒 / 探针 | 取证主题 |
|---|---:|---|
| G0 | 5 / 4 | 环境、平台、权限、功能与模块 |
| G1 | 11 / 7 | 群集核心、节点、ClusSvc、跨节点状态 |
| G2 | 10 / 6 | Quorum、见证、投票、权重 |
| G3 | 10 / 6 | 群集网络与接口 |
| G4 | 12 / 8 | 群集角色与资源 |
| G5 | 12 / 8 | 资源依赖与失败策略 |
| G6 | 10 / 6 | CSV、群集磁盘、存储所有权 |
| G7 | 10 / 7 | 事件、时间线、跨节点交叉验证 |
| G8 | 10 / 8 | 汇总、风险、盲区、门禁、报告 |

所有查询失败按状态表记录，不用空结果充当正常。

### 2.4 输出截断与对象上限

- 单条命令 stdout ≤ 64 KiB 或 120 行；stderr ≤ 16 KiB；单组 ≤ 128 KiB；整轮 ≤ 1 MiB；报告正文 ≤ 32 KiB 或 300 行。
- 节点、角色、资源、网络接口默认最多 200 个对象；事件查询默认最多 80 条、时间窗不超过 24 小时，事件日志只读指定通道；超限须截断说明。
- 保留截断标记、字段缺失标记、执行时间、耗时和超时状态；报告按“超时或部分完成”处理。
- 禁止无界遍历群集对象、全量事件导出、全量群集日志或全量注册表/文件系统枚举。

### 2.5 脱敏、隐私与证据边界

- 口令、令牌、私钥、证书私钥、凭据、敏感事件参数和可识别个人信息脱敏为 `<redacted>`。
- 群集名、节点名、IP、资源名、角色名等诊断必需标识保留最小集合并按授权范围输出。
- 不输出完整事件消息载荷、脚本/批处理正文、凭据或密钥材料；只保留事件 ID、时间、来源、简短摘要与必要参数。
- 证据目录权限受限；聊天与公开报告只放脱敏摘要；原始证据留在受控目录，不进入仓库。

---

## 3. G0–G8 只读取证组（90 秒 / 60 探针上限）

### G0 平台、权限、模块与群集适用性（5 秒 / 4 探针）

- 读取 OS Caption/Build/ProductType、`Get-ComputerInfo` 或等价只读字段，识别 Windows Server 2022/2025 与构建号。
- 识别 Server Core / Desktop Experience：读取 `InstallationType` 等只读 OS 元数据；把管理界面可用性记为能力差异，不改变风险边界。
- 检查 `Failover-Clustering` 功能安装状态、`FailoverClusters` 模块与 `Get-Cluster` 是否可用；记录模块缺失、功能未安装、非管理员、非群集节点。
- 检查当前用户/组、管理员或只读权限、ClusSvc 状态、群集访问能力；记录时间、时区与访问目标节点。
- 示例：`Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,BuildNumber,OSArchitecture; Get-WindowsFeature Failover-Clustering; Get-Module -ListAvailable FailoverClusters; Get-Service ClusSvc; Get-Command Get-Cluster,Get-ClusterNode,Get-ClusterQuorum,Get-ClusterNetwork,Get-ClusterGroup,Get-ClusterResource,Get-ClusterSharedVolume -ErrorAction SilentlyContinue`。
- 状态：正常/不适用/无权限/工具缺失；不把模块缺失写成“没有群集”。

### G1 群集核心与节点（11 秒 / 7 探针）

- `Get-Cluster` 读取群集名、功能级别、版本、节点/资源摘要（只选必要字段）；用 `Get-ClusterGroup` 的 `Cluster Group`（Cluster Core Resources）作为核心状态交叉证据。
- `Get-ClusterNode` 读取 Name、Id、State、Status、NodeWeight、DynamicWeight（可用时）、节点角色/成员关系；每个节点都记录视角。
- `Get-Service ClusSvc`、群集核心事件窗口与当前节点列表交叉；记录节点 Down/Paused/Draining/Evicted、成员丢失线索。
- 节点时间与系统时区、群集节点状态时间线同时记录；不把单节点读数当全局结论。
- 示例：`Get-Cluster | Format-List Name,Domain,ClusterName; Get-ClusterNode | Select-Object Name,Id,State,Status,NodeWeight,DynamicWeight; Get-Service ClusSvc`。

### G2 仲裁与见证（10 秒 / 6 探针）

- `Get-ClusterQuorum` 读取 Quorum 类型、动态仲裁（可用时）、见证类型、路径/共享/磁盘与状态、节点投票提示。
- 读取节点投票/权重字段并与 Quorum 配置对照；区分静态多数、动态仲裁、节点投票与见证可用性。
- 不修改见证、不进行重新配置；文件共享或磁盘见证的协议/权限/路径只读即可，不做远程修复。
- 若字段因版本或权限缺失，标“未检查/无权限/工具缺失”；不能仅按静态多数公式推断仲裁结论。
- 示例：`Get-ClusterQuorum | Format-List *; Get-ClusterNode | Select-Object Name,State,NodeWeight,DynamicWeight`。

### G3 群集网络（10 秒 / 6 探针）

- `Get-ClusterNetwork` 读取 Name、Role、State、Address（只选必要字段）、子网/优先级线索。
- `Get-ClusterNetworkInterface` 读取节点、接口、网络、状态、地址与角色线索；逐个节点记录，不以单节点接口状态代替全部节点。
- 区分群集通信（心跳/群集网络）与客户端访问路径；不把 `Get-ClusterNetwork` 的状态当端到端可达性证明。
- 读取接口优先级、绑定顺序、子网配置等只读摘要；任何网络设置变更按 L3/L4 提案处理。
- 示例：`Get-ClusterNetwork | Select-Object Name,Role,State,Address; Get-ClusterNetworkInterface | Select-Object Node,Network,Name,State,Address`。

### G4 群集角色与资源（12 秒 / 8 探针）

- `Get-ClusterGroup` 读取 Name、State、OwnerNode、OwnerGroup、GroupType/GroupTypeName（可用时）、Description；记录 Online/Offline/Failed/Pending 等状态。
- `Get-ClusterResource` 读取 Name、State、Status、OwnerNode、OwnerGroup、ResourceType、RestartAction/RestartDelay/RestartThreshold（可用时）。
- 记录当前 Owner 与 Preferred Owner 的差异（字段可用时）；区分计划内转移与失败转移。
- 角色 Online 不等于应用健康；结合资源状态、依赖、事件和业务证据交叉验证。
- 示例：`Get-ClusterGroup | Select-Object Name,State,OwnerNode,GroupType,GroupTypeName,Description; Get-ClusterResource | Select-Object Name,State,Status,OwnerNode,OwnerGroup,ResourceType,RestartAction,RestartDelay,RestartThreshold`。

### G5 资源依赖与失败策略（12 秒 / 8 探针）

- `Get-ClusterResourceDependency` 或可用只读字段读取依赖表达式、资源依赖顺序与失败传播线索。
- 读取资源失败策略、重启尝试/阈值（可用时）；不修改依赖、重启策略、Preferred Owner 或资源参数。
- 重点看 Network Name/IP/Storage/Service 依赖链与资源失败是否同时出现；将依赖关系以脱敏文本保存。
- 示例：`Get-ClusterResourceDependency | Format-List *; Get-ClusterResource | Where-Object {$_.ResourceType -match 'Network Name|IP Address|Physical Disk|Service'} | Select-Object Name,State,OwnerNode,ResourceType`。

### G6 群集共享存储与 CSV（10 秒 / 6 探针）

- `Get-ClusterSharedVolume` 读取 Name、State、OwnerNode、VolumeName 等可用字段；`Get-ClusterSharedVolumeState` 可用时读取状态摘要。
- `Get-ClusterResource | Where-Object {$_.ResourceType -match 'Physical Disk|CSV|Cluster Shared Volume'}` 读取群集磁盘/CSV 资源的状态、Owner 与可用字段。
- 记录 CSV Online/Offline、Owner、Redirected/Offline 线索；不扩展为 SAN/RAID/固件/Storage Spaces 诊断，不修改所有权/脱机状态。
- 示例：`Get-ClusterSharedVolume | Select-Object Name,State,OwnerNode,VolumeName; Get-ClusterResource | Where-Object {$_.ResourceType -match 'Disk|CSV|Shared'} | Select-Object Name,State,OwnerNode,ResourceType`。

### G7 事件与跨节点交叉验证（10 秒 / 7 探针）

- 读取本节点及授权范围内的跨节点事件摘要：System、Application、FailoverClustering/Operational、FailoverClustering/Diagnostic（若存在）等，限定时间窗、条数和通道。
- 关注 ClusSvc、Cluster Resource Monitor、Cluster Network、Quorum、Resource/Group 失败事件；记录事件 ID、时间、节点、来源与脱敏摘要。
- 统一时间窗与时区，比较节点时钟、角色切换时间、资源失败时间与 Owner 变化；截断和无权限必须标注。
- 最多 3 次重复采样，避免长时间 `Get-WinEvent` 阻塞；不导出完整事件载荷。
- 示例：`Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-FailoverClustering/Operational'; StartTime=(Get-Date).AddHours(-24); MaxEvents=80} -ErrorAction SilentlyContinue | Select-Object TimeCreated,Id,LevelDisplayName,ProviderName,NodeRecordId | Format-Table -AutoSize`（按节点在授权范围内执行）。

### G8 交叉验证、汇总、风险与门禁（10 秒 / 8 探针）

- 汇总事实：节点/Quorum/网络/角色/依赖/CSV/事件分别列表；标明每个组的状态与阻断项。
- 交叉规则：节点正常不等于群集健康；Quorum 配置不等于见证可用；角色 Online 不等于应用健康；群集网络 Up 不等于客户端可达。
- 输出风险等级、盲区、缺失字段、无权限/工具缺失、是否有管理面风险、是否需要 L3/L4 变更单。
- 门禁前核对：目标节点集合、Quorum/见证、管理通道、业务窗口、备份位置、回滚/复验标准；输出最小报告（≤32 KiB/300 行）。

---

## 4. 判定与交叉验证规则

- “节点在线”与“群集健康”分开；至少同时检查 Node State、Quorum 状态、群集网络、角色/资源分布和近期事件。
- 群集状态须跨节点比较：单节点命令显示正常不代表其他节点视角一致；节点版本、OS 构建号、节点权重和状态差异需要记录。
- 仲裁判定以 Quorum 实际配置为准：Witness 类型、Witness 状态、Dynamic Quorum 与节点投票是不同维度；不得只按静态多数公式推断。
- 角色 Online 不单独等同应用健康；需结合 Resource 状态、Owner、依赖链、事件与最近失败时间。
- 角色切换可能是计划内操作；通过事件时间线、时间窗、操作者/维护窗口线索区分计划内与意外，证据不足写“不确定”。
- 群集网络状态要区分 Cluster Network（心跳/群集通信）与客户端可达性；`Get-ClusterNetwork` 的状态不是端到端可达证明。
- 失败转移/资源重启记录要区分“当前 Owner”与“Preferred Owner”，不得把正常计划内切换当作故障。
- 群集共享卷 Online 不代表底层存储、Redirected I/O 或节点访问路径正常；不扩展为 SAN/RAID/固件判断。
- 事件跨节点查询统一时间窗和时区；时钟漂移、日志轮转、权限不足和截断必须显著标注。
- 结论分开记录：观察到的事实、可能解释、已证实根因、盲区；不把单条错误码作为根因。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

| 级别 | 典型操作 / 边界 | 必要门禁 |
|---|---|---|
| **L0** | 只读查询、只读事件/状态/配置读取、无副作用枚举 | 可直接执行；仍受超时、数量、脱敏和预算约束 |
| **L1** | 受控本地证据导出/报告写盘（保持群集状态不变）、受 `ops-change-safety` 约束的低影响动作 | 变更前说明范围/路径/权限；确认保持群集对象不变；使用受控目录，后续清理 |
| **L2** | 单个非关键群集角色/资源的启停、计划内移动或重启（先有维护窗口与回退验证） | 三道闸门 + 维护窗口 + 备份/快照；不在核心管理通道路径上操作 |
| **L3** | 节点暂停/排空/恢复、单节点受控重启、单条非核心网络/存储设置调整、单节点 ClusSvc 重启等 | 三道闸门 + 变更单 + 人工最终授权 + 带外控制台 + 可验证快照；逐节点操作并观察 Quorum/工作负载 |
| **L4** | Quorum/见证变更、加入/驱逐/删除节点、群集核心网络/名称/IP/CNO/AD 权限、CSV/群集磁盘所有权/脱机、停止/启动群集、群集配置恢复、节点批量更新、多个节点同时变更、不可逆或恢复路径不清的操作 | 默认阻断；三道闸门 + 高危确认 + 业务/服务责任人确认 + 维护窗口 + 带外控制台 + 原生群集备份/可验证快照（含见证） + 延时回滚；缺少可靠回滚时默认不执行 |

**三道闸门**：

1. **核对校验**：确认目标、节点集合、当前 Quorum/Owner、业务窗口、依赖关系、回滚能力，复述风险与影响。
2. **危险操作确认（先出变更单）**：列出精确命令/对象/预期变化/影响范围/备份位置/回滚步骤/复验标准，等待明确确认。
3. **人工最后授权**：高风险操作必须有人工最后授权；带外控制台已就绪，快照/备份已验证，延时回滚可取消。无人值守或唯一远程管理通道不做阻断性操作。

**高危确认要求**：提供服务/业务责任人、维护窗口、节点操作序列（逐节点）、Quorum 影响、见证可用性、工作负载分布、停止条件、回滚触发时间、复验通过条件。任何理由均不得跳过 L4 的人工最后授权。

---

## 6. 远程/管理面防断连与变更顺序

- 修改前先读取当前 RDP/WinRM/SSH（可用时）/防火墙/群集网络与管理路径；确认管理流量依赖的节点、网络或服务。
- 禁止通过唯一远程通道直接停用管理网卡、防火墙、WinRM、RDP 或 ClusSvc；涉及管理面的变更必须有带外控制台（iDRAC/iLO/IPMI/VM 宿主/物理控制台）与可执行回滚。
- 只对明确指定的节点操作；不做节点并发/批量操作；一次只改变一个节点或一个非关键角色，等待 Quorum 和角色状态稳定后再看下一步。
- 变更顺序：只读取证 → 变更单 → 备份/快照 → 单节点维护/暂停或角色移动（如获批） → 观察 Quorum/角色/事件 → 复验 → 记录证据 → 再决定下一节点。
- 群集网络优先级/子网等可能影响通信的设置默认归 L4；先在 L0 读取当前网络角色与接口，避免把普通网卡路径误当心跳路径。
- 任何不确定或无可靠回滚的路径，停在变更单，不执行。

---

## 7. 备份、回滚与复验

- 证据备份目录：`%ProgramData%\ops-win-cluster-triage\backups\<UTC>-<ID>\`，目录权限限制定向；保存前确认不含口令、私钥和凭据。
- L0 阶段仅生成只读快照：当前节点列表与状态、`Get-Cluster` 关键属性、Quorum 配置、群集网络/接口、角色/资源/依赖/Owner、CSV/群集磁盘状态、事件时间窗；L0 输出仅写报告/受控证据目录，保持群集对象不变。
- 变更前备份至少包含：目标节点角色与功能状态、群集核心配置导出（可行时使用原生只读/导出方式）、Quorum/见证设置、目标资源/角色当前 Owner 与依赖、群集网络配置、事件片段与时间戳；高风险前由业务负责人确认备份可恢复性。
- 群集级操作除本地证据外需要：已通过验证的 VM/宿主快照（含所有节点和见证）或原生群集备份；快照仅作恢复手段的补充，仍记录回滚前提。L4 变更要求延时回滚机制并验证其可取消/可执行。
- 回滚顺序：停止后续操作 → 维持/恢复 Quorum 与见证 → 逐节点恢复服务/网络/群集配置 → 恢复角色 Owner/资源状态 → 验证群集节点/资源/CSV 状态 → 事件与业务复验。
- 复验通过条件：节点状态、Quorum、群集网络、角色/资源 Online、Owner、CSV、管理面可达、相关事件均回到变更前或达到预期；用同一 G0–G8 只读快照对比；失败时停止，不叠加操作。
- 停手条件：Quorum 可能丢失、管理面可能断开、无可靠回滚、备份/快照未验证、节点状态不明、理由不明或业务窗口不明时停止并输出变更提案。

---

## 8. 报告与变更提案

报告固定字段：

1. 目标群集、节点、OS/构建号、Server Core/Desktop Experience 识别结果。
2. 结论状态（异常/不确定/未检查/无权限/工具缺失/超时或部分完成/不适用）及汇总优先级。
3. 证据表：组、命令/读取对象、结果摘要、时间窗、截断/失败/权限标记。
4. 跨节点一致性：节点视角、Quorum 视角、角色/资源、CSV、事件时间线。
5. 风险与影响：当前证据支持的根因/可能原因、尚存盲区、业务影响、停止条件。
6. 变更提案：目标对象、精确操作、L0–L4 等级、受影响节点/角色、维护窗口、备份位置、回滚命令/快照、复验标准、所需人工授权。
7. 脱敏检查：不含口令、令牌、私钥、证书私钥、凭据及多余个人数据。

---

## 9. 常见误判清单（24 条）

1. 所有节点显示 Up 就认定群集健康；未核对 Quorum、见证、群集网络与角色/资源状态。
2. 单节点 `Get-Cluster` 正常就认定全部节点视角一致；缺少跨节点比较。
3. 用静态多数公式判断仲裁，忽略 Dynamic Quorum、Witness 类型、节点投票与权重。
4. 文件共享或磁盘见证的主机可达即认定见证有效；未核对共享权限、路径、见证状态或群集事件。
5. 节点状态“Up”就认为可以承载角色；未区分 Paused、Draining、Evicted、NodeDown 等状态。
6. 群集网络显示 Up 就认为心跳和客户端路径都健康；未看接口角色、优先级、子网与事件。
7. ping 通群集 IP/名称就认定 Cluster Name 对象正常；未核对 DNS、CNO、AD 权限与 Network Name 资源。
8. 群集角色 Online 就认定应用健康；未看资源状态、依赖、Owner 与应用证据。
9. 把当前 Owner 当作 Preferred Owner；将正常计划内转移误判为故障。
10. 资源失败就归因到 Owner 节点故障；未跨节点查看事件、服务和资源依赖。
11. 只看资源自身状态，不看 Network Name/IP/Storage/Service 依赖与依赖顺序。
12. CSV Online 就认定共享存储、底层磁盘与 Redirected I/O 正常；未看群集磁盘/卷/节点访问。
13. 群集磁盘 Online 就排除 SAN/RAID/固件/多路径问题；底层硬件不在本技能诊断范围。
14. ClusSvc 运行就代表群集功能正常；未看群集资源、节点与事件。
15. 只看单节点 System 事件；忽略 Cluster/Operational/Admin、Application 事件与其他节点。
16. 用一台节点的时间线代替全部节点；忽略时区、时钟漂移、日志轮转与时间窗差异。
17. 失败转移一定是故障；未区分计划内维护、人工 Move 与意外失败。
18. 将节点重启、暂停或驱逐视为普通维护；未评估 Quorum 影响与见证可用性。
19. 群集名称/IP 不可达直接判断 Cluster Service 故障；未核对资源状态、DNS 与 CNO 权限。
20. 事件查询被截断或权限不足仍按完整证据下结论；未标注“超时或部分完成/无权限”。
21. 未枚举全部节点或只看默认群集对象；忽略旧节点、重复名称、错误目标群集。
22. 把 Server 2022 的行为直接外推到 Server 2025、Server Core 或桌面体验；未记录版本/SKU/功能差异。
23. 命令不可用或普通用户无权限就判断“不存在群集/没有故障”；未按“工具缺失/无权限”处理。
24. 仅做一个节点快照或未备份见证/配置就认为具备回滚；未验证群集恢复前提与复验标准。

---

## 10. Windows Server 2022 / 2025 基线

- 命令面优先使用 Windows PowerShell 5.1 可用的 `FailoverClusters` 模块与 CIM/事件查询；保留 Server Core 与 Desktop Experience 的角色/工具差异说明。
- 首批完整基线为 Windows Server 2022 / 2025 Failover Cluster；Windows Server 2019 只做能力探测与后续适配，Windows 10/11 不纳入。
- G0 必须确认：OS 版本/构建、Server Core/Desktop Experience、Failover Clustering 功能安装状态、`FailoverClusters` 模块、当前用户权限与当前节点是否已有群集。
- Server Core 侧重只靠 PowerShell/事件/CIM 的只读路径；Desktop Experience 多出的 GUI/管理工具仅作为可执行能力差异记录，保持风险边界不变。
- 当前测试环境没有 Windows Server 2022/2025 或双节点群集 VM，动态故障注入未执行；本计划不虚构 PASS 或兼容性结论。
- 后续测试拓扑草案：至少 2 节点群集 + 文件共享见证（或磁盘见证），每个节点独立管理入口；故障注入前逐节点做 VM 快照（命名基线 `pre-win-cluster-triage`）并记录恢复演练。

---

## 11. 与其他技能的衔接

| 场景 | 主技能 | 交接要点 |
|---|---|---|
| AD DS/DNS/DHCP/GPO/IIS/RDS 角色内部故障 | `ops-win-server-triage` | 群集技能提供节点/群集对象证据，角色分支只读角色原生状态 |
| 普通服务/依赖/恢复策略 | `ops-win-service-manager` | ClusSvc 仅作为群集证据；非群集服务不重复深层诊断 |
| 群集共享卷/群集磁盘的底层硬件/文件系统问题 | `ops-win-storage-manager`（桌面）/人工/存储团队 | 本技能只读 Cluster Disk/CSV 状态；不延伸 SAN/RAID/固件或修复 |
| 备份、VSS、恢复点、恢复前核验 | `ops-win-backup-recovery` | 本技能负责群集对象恢复前提与 Quorum/见证证据，恢复执行不在 L0 |
| 群集节点更新 | `ops-win-update-rescue` | 更新机制由其负责；本技能不修改 Cluster-Aware Updating |
| 安全策略、账户、防火墙、审计 | `ops-win-security-audit` | 安全技能负责主机安全面；群集技能读取群集对象权限与事件 |
| 共享/ACL（非群集） | `ops-win-share-acl` | 群集文件服务器角色优先走本技能对象视图；桌面共享不重复 |
| 快速初筛与入口分流 | `ops-win-quick-triage` | 先做通用主机快检，再按群集证据缺口进入本技能；不把快检摘要当群集根因结论 |
| 项目/工具异常 | Common（`ops-bug-triage`、`ops-tool-selfcheck`、`ops-change-safety`、`ops-incident-report`） | 保留变更单、报告、脱敏与反馈路由 |

---

## 12. 测试摘要、引用与验收计划

- 本阶段只写测试矩阵：动态测试全部标记未执行；不把静态文档检查当动态验收。
- 测试基线为 Windows Server 2022/2025 双节点 Failover Cluster + 见证；Windows Server 2019、Server Core 与 Desktop Experience 的差异单独记录。
- 测试矩阵为 `docs/win-cluster-triage-test-matrix.md`，T01–T12，覆盖干净基线、节点状态、Quorum/见证、群集网络、角色与资源、依赖、CSV、跨节点事件、权限/工具/版本、Server Core/Desktop Experience 与 2022/2025 差异、预算/截断/脱敏、三道闸门与 24 条误判。
- 每个测试结束恢复快照并清理测试用临时群集角色/网络对象；不把恢复动作留到下一次测试。
- 最小证据包：目标/节点清单、关键 `Get-Cluster*` 只读输出摘要、事件时间窗摘要、状态表、盲区、脱敏检查、必要的备份/快照路径与复验结果。
- 变更前最小检查表：目标节点、当前 Quorum/见证、Owner/OwnerGroup、资源依赖、管理通道、维护窗口、带外控制台、快照/备份可验证性、回滚与复验标准。

---

## 附录 A：只读取证命令速查

```powershell
# G0
Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,BuildNumber,OSArchitecture
Get-CimInstance Win32_ComputerSystem | Select-Object Name,Domain,PartOfDomain
Get-WindowsFeature Failover-Clustering
Get-Module -ListAvailable FailoverClusters
Get-Service ClusSvc
Get-Command Get-Cluster,Get-ClusterNode,Get-ClusterQuorum,Get-ClusterNetwork,Get-ClusterNetworkInterface,Get-ClusterGroup,Get-ClusterResource,Get-ClusterSharedVolume -ErrorAction SilentlyContinue

# G1
Get-Cluster | Select-Object Name,Domain,ClusterName
Get-ClusterNode | Select-Object Name,Id,State,Status,NodeWeight,DynamicWeight

# G2
Get-ClusterQuorum | Format-List *
Get-ClusterNode | Select-Object Name,State,NodeWeight,DynamicWeight

# G3
Get-ClusterNetwork | Select-Object Name,Role,State,Address
Get-ClusterNetworkInterface | Select-Object Node,Network,Name,State,Address

# G4
Get-ClusterGroup | Select-Object Name,State,OwnerNode,GroupType,GroupTypeName
Get-ClusterResource | Select-Object Name,State,Status,OwnerNode,OwnerGroup,ResourceType

# G5
Get-ClusterResourceDependency | Format-List *
Get-ClusterResource | Where-Object {$_.ResourceType -match 'Network Name|IP Address|Physical Disk|Service'} | Select-Object Name,State,OwnerNode,ResourceType

# G6
Get-ClusterSharedVolume | Select-Object Name,State,OwnerNode,VolumeName
Get-ClusterResource | Where-Object {$_.ResourceType -match 'Disk|CSV|Shared'} | Select-Object Name,State,OwnerNode,ResourceType

# G7（时间窗与条数必须有界；按节点在授权范围内执行；不导出完整载荷）
Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-FailoverClustering/Operational'; StartTime=(Get-Date).AddHours(-24); MaxEvents=80} -ErrorAction SilentlyContinue |
  Select-Object TimeCreated,Id,LevelDisplayName,ProviderName,NodeRecordId | Format-Table -AutoSize

# 不使用：Test-Cluster、Get-ClusterLog -Destination、Set-Cluster*、Start/Stop-Cluster、Suspend/Resume-ClusterNode、
# Move-ClusterGroup、Get-ClusterSharedVolumeState 的写操作（如版本不提供只读状态则记工具缺失）
```

## 附录 B：范围边界与不做的事

- 不做：`Test-Cluster`、`Get-ClusterLog`、群集日志导出、Quorum/见证修改、节点驱逐/加入/暂停/恢复、角色移动/启停、Owner/Preferred Owner 修改、依赖/失败策略修改、CSV/群集磁盘所有权或脱机修改、ClusSvc 重启、节点重启、群集功能安装/移除、群集名称/IP/CNO/AD 权限修改、凭据/证书私钥读取、应用级恢复。
- 只做 L0 只读查看和脱敏证据；涉及任何群集写动作都按第 5 节的三道闸门形成 L2–L4 变更提案，由人工最终授权后另行执行。
- 没有 Windows Server 2022/2025 群集测试环境时，不虚构动态 PASS；Server Core/Desktop Experience 与 2022/2025 的差异只在报告中列为待验证项。

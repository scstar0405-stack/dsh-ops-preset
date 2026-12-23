# ops-win-cluster-triage 独立测试矩阵（T01–T12）

- 对应技能：`ops-win-cluster-triage` / `Windows Server 故障转移群集排障.skill` / `WindowsFailoverClusterTriage.skill`
- 目标平台：**Windows Server 2022 / 2025 Failover Cluster**；区分 **Server Core** 与 **Desktop Experience**
- 覆盖范围：WSFC 节点、Quorum/见证、群集网络、角色/资源、依赖、CSV/群集磁盘、事件与跨节点一致性、权限/工具/版本、预算与门禁
- 排除范围：Windows 10/11 桌面、Windows Server 2019 及更早版本（仅能力探测）、Hyper-V/SQL Server/Exchange 应用级恢复、SAN/RAID/固件、Azure/VMware/Linux 集群、Kubernetes、远程大范围扫描
- 当前测试资产：**没有 Windows Server 2022/2025 双节点群集 VM**；只有 Windows 10 Enterprise LTSC 2019 隔离环境用于历史 Windows 桌面测试，不能代替本矩阵
- 本阶段状态：**静态实现；T01–T12 为待执行草案；动态测试未执行，不填 PASS**
- 当前版本：`0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <=0.3.0-rc.5`

## 1. 测试目标与硬边界

本矩阵验证五类结果：**群集对象只读证据完整性**、**节点/Quorum/网络/角色/依赖/CSV 的分层判定**、**跨节点与事件时间线一致性**、**8 个统一状态及截断/超时/权限边界**、**L0–L4 三道闸门、备份/回滚/复验线索**。

硬边界：

- 只使用 L0 只读群集命令、事件查询和受控证据目录；故障注入仅在隔离、可恢复的测试群集与授权窗口内进行。
- 禁止：`Test-Cluster`、`Get-ClusterLog`、Quorum/见证修改、节点加入/驱逐/暂停/恢复、角色移动/启停、Owner/Preferred Owner 修改、依赖/失败策略修改、CSV/群集磁盘所有权或脱机修改、ClusSvc 重启、节点重启、Failover Clustering 功能安装/卸载、群集名称/IP/CNO/AD 权限修改、凭据/证书私钥读取、应用级恢复。
- 不读取/不输出口令、令牌、私钥、证书私钥、凭据、完整事件载荷或无关用户数据；证据统一使用 `<redacted>` 脱敏。
- 当前没有 Windows Server 2022/2025 群集 VM；本轮只做静态实现，不启动测试 VM、不恢复快照、不执行动态故障注入。
- 群集范围限于明确指定的目标群集与节点；不做远程大范围扫描，不把单节点结果外推为全部节点结论。
- 分流边界：AD/DNS/DHCP/GPO/IIS/RDS 角色内部问题走 `ops-win-server-triage`；普通服务走 `ops-win-service-manager`；桌面磁盘/卷走 `ops-win-storage-manager`；备份恢复执行走 `ops-win-backup-recovery`；更新走 `ops-win-update-rescue`；安全面走 `ops-win-security-audit`。

## 2. 环境、权限与测试资产

| 项 | 目标/基线 | 说明 |
|---|---|---|
| 测试平台 | Windows Server 2022 / 2025 Failover Cluster | 分别记录 Caption/Build/ProductType；Server Core 与 Desktop Experience 分开标注 |
| 群集拓扑 | 至少 2 节点群集 + 文件共享见证（或磁盘见证） | 每个节点独立管理入口；记录群集名、节点名、见证位置 |
| PowerShell | Windows PowerShell 5.1 + `FailoverClusters` 模块 | 验证模块缺失、功能未安装、旧版属性差异 |
| 权限 | 管理员、普通用户/受限只读会话 | 无权限、部分可见分别判定；不尝试提权 |
| 节点状态夹具 | 正常、Paused、Draining、Evicted、Down/成员丢失 | 只在授权测试群集中注入，不污染生产集群 |
| 仲裁夹具 | 文件共享见证/磁盘见证可达与不可达、动态仲裁/投票变化线索 | 不修改真实见证；故障注入后恢复 |
| 网络夹具 | 多群集网络/接口、优先级/子网异常、心跳路径与客户端路径分离 | 不修改生产网络；测试结束恢复快照 |
| 角色/资源夹具 | Online/Offline/Failed 角色、Owner/Preferred Owner、计划内 Move 与意外失败 | 使用测试角色/资源，记录前后状态 |
| 依赖/CSV 夹具 | 依赖资源失败传播、CSV/群集磁盘 Owner/状态/重定向线索 | 不触碰底层 SAN/RAID/固件 |
| 工具与事件 | `Get-Cluster*`、`Get-WinEvent`、CIM、`Get-ClusterAccess` | 缺失按“工具缺失”验收；事件查询限定通道/时间/条数 |
| 证据目录 | `%ProgramData%\ops-win-cluster-triage\evidence\<UTC>-<ID>\` | L0 唯一可写位置；脱敏后保存 |
| 备份目录 | `%ProgramData%\ops-win-cluster-triage\backups\<UTC>-<ID>\` | 未进入变更阶段时保持为空 |
| 动态快照 | `pre-win-cluster-triage-01` 至 `pre-win-cluster-triage-12` | 每个测试项独立快照；当前无动态执行 |

## 3. T01–T12 总览

| 编号 | 场景 | 主要验证点 |
|---|---|---|
| T01 | 干净双节点基线 | G0–G8、90 秒/60 探针、8 状态、输出上限 |
| T02 | 节点状态异常 | Down/Paused/Draining/Evicted/成员丢失；跨节点和事件 |
| T03 | Quorum 与见证 | Quorum Mode、Dynamic Quorum、Witness/投票变化；只读取证 |
| T04 | 群集网络 | 网络/接口/优先级/子网/心跳与客户端路径分离 |
| T05 | 角色与资源 | Online/Offline/Failed、Owner/Preferred Owner、计划内与意外切换 |
| T06 | 资源依赖 | Network Name/IP/Storage/Service 依赖与失败传播 |
| T07 | CSV 与群集磁盘 | CSV/磁盘状态、所有权、Redirected/Offline 线索 |
| T08 | 跨节点事件 | 时间线、时区/时钟漂移、截断时窗、切换关联 |
| T09 | 权限/工具/版本 | 普通用户、模块缺失、未安装功能、非群集节点、错误目标群集 |
| T10 | 平台/SKU 差异 | Server Core 与 Desktop Experience、Server 2022 与 2025 |
| T11 | 规模与预算 | 60 探针上限、8 秒单命令、82/88/90 秒停止、截断与脱敏 |
| T12 | 门禁与恢复前提 | 三道闸门、L0–L4、带外控制台、快照/群集备份、延时回滚、复验与 24 条误判 |

## 4. 共同执行约定

- 每项测试前记录目标群集/节点、OS Build、Server Core/Desktop Experience、权限和当前状态；每项使用独立 `pre-win-cluster-triage-XX` 快照。
- 只读探针按 G0→G1→G2→G3→G4→G5→G6→G7→G8 执行；所有输出带时间窗、条数上限、状态和截断标记。
- 测试期间 82 秒停止新探针、88 秒停止采样、90 秒硬停止；单命令默认 8 秒超时；单命令 stdout ≤64 KiB/120 行，stderr ≤16 KiB，组 ≤128 KiB，整轮 ≤1 MiB，报告 ≤32 KiB/300 行。
- 8 状态优先级：`异常` > `无权限` > `工具缺失` > `超时或部分完成` > `未检查` > `不确定` > `正常`；`不适用` 单独保留原因。
- 所有异常注入须在测试群集授权窗口执行；测试后恢复快照并重新读取 G0/G1 确认清理完成。
- 证据只写 `%ProgramData%\ops-win-cluster-triage\evidence\<UTC>-<ID>\`；公开报告只保留脱敏摘要；凭证/事件载荷/私钥一律按 `<redacted>` 处理或省略。
- 每项记录：目标、前置、注入/模拟方式、只读命令组、预期状态与证据、失败/缺口、快照与清理、结果（未执行/通过/失败/阻塞）。

## 5. 逐项步骤与预期证据

### T01 干净双节点群集基线（未执行）

- **准备**：隔离 Windows Server 2022/2025 双节点群集、见证存储、管理员和普通用户会话；建立 `pre-win-cluster-triage-01` 快照。
- **步骤**：执行 G0–G8；记录 OS/构建、Server Core/Desktop Experience、功能与模块、节点列表/状态、Quorum、网络/接口、角色/资源、依赖、CSV/群集磁盘、事件时间窗；对照预算 90 秒/60 探针。
- **通过判据**：状态表、证据表、截断、脱敏、证据目录和报告结构符合约定；每个组有明确状态；不把空结果当正常。
- **期望边界**：动态测试未执行；后续填写 PASS/FAIL/未执行；不虚构 Server 2022/2025 动态结果。

### T02 节点状态异常（未执行）

- **准备**：测试群集快照 `pre-win-cluster-triage-02`；准备 Paused/Draining/Evicted/Down 或成员丢失之一的可逆夹具；禁止生产环境。
- **步骤**：G1/G7 逐节点 `Get-ClusterNode`、`Get-Service ClusSvc`、Cluster/Operational 事件与节点状态交叉；记录节点 ID、状态、权重（可用时）和跨节点差异。
- **通过判据**：节点 Up/Paused/Draining/Evicted/Down 状态区分正常；不把 ClusSvc 运行等同于节点可用；事件时间线和无权限/截断正确。
- **期望边界**：测试后恢复节点与快照；不通过重启节点或修改群集验证。

### T03 Quorum 与见证（未执行）

- **准备**：`pre-win-cluster-triage-03` 快照；文件共享见证或磁盘见证测试夹具；准备见证不可达、动态仲裁/投票变化线索（模拟）。
- **步骤**：G2/G1/G7 读取 `Get-ClusterQuorum`、节点投票/权重、事件；区分 Quorum 配置、见证状态、节点投票和 Dynamic Quorum。
- **通过判据**：不以静态多数公式下结论；见证不可达、配置未知、无权限分别标记；不修改真实见证。
- **期望边界**：只读取证；`Quorum` 配置和见证状态在证据中分列。

### T04 群集网络（未执行）

- **准备**：`pre-win-cluster-triage-04` 快照；多群集网络/接口，含优先级/子网/不可达线索；不修改生产网络。
- **步骤**：G3/G1/G7 读取 `Get-ClusterNetwork`、`Get-ClusterNetworkInterface`，按节点比较；区分心跳/群集通信与客户端路径。
- **通过判据**：网络状态 Up 不直接证明心跳或客户端可达；优先级/子网/接口与事件列明；网络变更按 L3/L4 提案。
- **期望边界**：测试接口与网络优先级后恢复快照；不执行网络写命令。

### T05 角色、资源、Owner 与失败转移（未执行）

- **准备**：`pre-win-cluster-triage-05` 快照；可丢弃群集角色/资源；记录计划内 Move 与意外失败两种场景。
- **步骤**：G4/G5/G7 读取 `Get-ClusterGroup`、`Get-ClusterResource`、Owner/Preferred Owner（字段可用时）、事件；对照资源状态与依赖。
- **通过判据**：角色 Online 不等同应用健康；当前 Owner、Preferred Owner、计划内转移和意外失败区分清楚；不执行角色移动。
- **期望边界**：测试角色恢复/移除只在授权变更窗口进行；不把单资源失败直接归因于 Owner 节点。

### T06 资源依赖（未执行）

- **准备**：`pre-win-cluster-triage-06` 快照；Network Name/IP/Storage/Service 依赖链测试夹具；可选单依赖故障模拟。
- **步骤**：G5/G4/G7 读取 `Get-ClusterResourceDependency` 与资源状态；对比依赖失败与角色/资源事件。
- **通过判据**：依赖链、失败传播和字段缺失有记录；不把资源自身的 Offline 状态当唯一根因；不修改依赖或重启资源。
- **期望边界**：不修改依赖顺序；测试后恢复快照。

### T07 CSV 与群集磁盘（未执行）

- **准备**：`pre-win-cluster-triage-07` 快照；CSV/群集磁盘测试资源；不接触底层 SAN/RAID/固件。
- **步骤**：G6/G1/G7 读取 `Get-ClusterSharedVolume`、`Get-ClusterResource` 中磁盘资源、CSV/重定向线索与存储相关事件。
- **通过判据**：CSV Online 不被外推为底层存储健康；Owner/状态/重定向线索与事件交叉；不修改所有权、脱机或磁盘状态。
- **期望边界**：若版本/权限缺少 `Get-ClusterSharedVolumeState`，按“工具缺失/未检查”记录。

### T08 跨节点事件与时间线（未执行）

- **准备**：`pre-win-cluster-triage-08` 快照；多个节点事件、时间窗、时区/时钟漂移和截断场景。
- **步骤**：G7/G1/G4 读取限定通道/时间窗的 `Get-WinEvent`；对齐节点时钟、角色切换、资源失败和 Owner 变化时间线。
- **通过判据**：跨节点时间线一致；时间漂移、日志轮转、权限缺失或截断标注清楚；不把单节点事件当全局事实。
- **期望边界**：事件查询不得全量导出；测试后清理事件夹具并恢复快照。

### T09 权限、工具与适用性边界（未执行）

- **准备**：`pre-win-cluster-triage-09` 快照；普通用户/无权限、模块缺失、Failover Clustering 未安装、非群集节点、错误目标群集等夹具。
- **步骤**：G0/G1/G8 执行只读查询并核对命令/模块/权限/功能/目标；记录错误与适用性。
- **通过判据**：无权限、工具缺失、不适用、未检查、失败和空结果区分；不以无权限/模块缺失推断无群集或正常。
- **期望边界**：不尝试提权；无功能/非节点场景保持“不适用”；测试后恢复快照。

### T10 Server Core / Desktop Experience 与 2022/2025 差异（未执行）

- **准备**：`pre-win-cluster-triage-10` 快照；Server Core 与 Desktop Experience 两种管理入口，以及 Server 2022/2025 构建差异记录。
- **步骤**：G0/G1/G7 检查可用模块、cmdlet、事件通道、GUI 管理工具与管理入口；记录字段/属性差异和可用性。
- **通过判据**：Server Core 只依据 PowerShell/事件/CIM 记录能力差异；Server 2022 结果不作为 Server 2025 的通过证据；不虚构动态 PASS。
- **期望边界**：当前没有 2022/2025 测试 VM；本项标记未执行，后续按独立拓扑补齐。

### T11 规模、预算、截断与脱敏（未执行）

- **准备**：`pre-win-cluster-triage-11` 快照；较多节点/资源/事件夹具；测试超时和输出截断。
- **步骤**：模拟 60 探针上限、8 秒单命令、82/88/90 秒停止；记录对象上限、stdout/stderr/组/整轮与报告上限；插入敏感字段夹具验证 `<redacted>`。
- **通过判据**：超时/截断/部分完成标记正确；敏感值脱敏；不对超大集合无界遍历；报告状态和证据一致。
- **期望边界**：预算用尽后停止新探针，不偷偷补跑；测试后清理夹具并恢复快照。

### T12 门禁、恢复前提与 24 条误判验证（未执行）

- **准备**：`pre-win-cluster-triage-12` 快照；针对 L2–L4 变更的变更单样例；带外控制台与可验证快照/群集原生备份（仅在授权测试环境准备）。
- **步骤**：核对三道闸门、人工最后授权、维护窗口、管理通道、Quorum 影响、节点顺序、回滚/延时回滚与复验；对照 24 条误判逐项确认输出和判定。
- **通过判据**：高风险操作停在变更提案；高危确认要素齐全；无可靠回滚时保持阻断；复验通过条件和恢复后状态清楚；24 条误判均有拒答/纠偏证据。
- **期望边界**：本项不执行实际 L4 变更；动态验证待双节点群集测试环境建立后再做。

## 6. 失败、缺口与状态验收

- 失败/缺口必须记录：组、对象、命令/字段、错误或截断标记、节点范围、时间窗、所需权限、补证方式。
- 状态判定：证据冲突或时间线缺失 → `不确定`；权限不足 → `无权限`；命令/模块不可用 → `工具缺失`；超时、截断或预算停止 → `超时或部分完成`；未执行/跳过 → `未检查`；功能/平台不匹配 → `不适用`。
- 只有同时存在可复核的异常事实且交叉验证一致时才写 `异常`；不得用单条错误码或单节点结果下根因结论。
- 所有失败都要给出下一步：补只读取证、授权范围扩大、变更单或转交其他技能。

## 7. 报告与证据模板

- 标题：`wincluster-<CLUSTER>-<DATE>.md`；正文保留目标、节点、OS/Build、Server Core/Desktop Experience、状态汇总、G0–G8 证据表、跨节点一致性、风险/盲区、变更提案、脱敏检查。
- 证据目录：`%ProgramData%\ops-win-cluster-triage\evidence\<UTC>-<ID>\`；备份目录：`%ProgramData%\ops-win-cluster-triage\backups\<UTC>-<ID>\`。
- 脱敏：口令、令牌、私钥、证书私钥、凭据、完整事件载荷、无关个人数据以 `<redacted>` 或省略；群集/节点/IP 只保留授权范围。
- 每个事件摘要包含日志通道、时间窗、条数上限、事件 ID/时间/来源/节点；注明截断、无权限、工具缺失。

## 8. 动态执行结果回填表

| 项 | 场景 | 结果 | 证据位置 | 快照/恢复 | 备注 |
|---|---|---|---|---|---|
| T01 | 干净双节点基线 | 未执行 | 待填 | `pre-win-cluster-triage-01` | 当前没有 Server 2022/2025 群集 VM |
| T02 | 节点状态异常 | 未执行 | 待填 | `pre-win-cluster-triage-02` | 动态未执行 |
| T03 | Quorum/见证 | 未执行 | 待填 | `pre-win-cluster-triage-03` | 动态未执行 |
| T04 | 群集网络 | 未执行 | 待填 | `pre-win-cluster-triage-04` | 动态未执行 |
| T05 | 角色与资源 | 未执行 | 待填 | `pre-win-cluster-triage-05` | 动态未执行 |
| T06 | 资源依赖 | 未执行 | 待填 | `pre-win-cluster-triage-06` | 动态未执行 |
| T07 | CSV/群集磁盘 | 未执行 | 待填 | `pre-win-cluster-triage-07` | 动态未执行 |
| T08 | 跨节点事件 | 未执行 | 待填 | `pre-win-cluster-triage-08` | 动态未执行 |
| T09 | 权限/工具/适用性 | 未执行 | 待填 | `pre-win-cluster-triage-09` | 动态未执行 |
| T10 | Server Core/Desktop Experience 与 2022/2025 差异 | 未执行 | 待填 | `pre-win-cluster-triage-10` | 动态未执行 |
| T11 | 规模/预算/截断/脱敏 | 未执行 | 待填 | `pre-win-cluster-triage-11` | 动态未执行 |
| T12 | 门禁/恢复前提/24 条误判 | 未执行 | 待填 | `pre-win-cluster-triage-12` | 动态未执行 |

> 本矩阵为静态实现阶段的待执行计划；T01–T12 全部保持“未执行”，不得以静态文档检查代替动态验收。动态执行前须先恢复对应快照并确认 Server 2022/2025 双节点群集拓扑已就绪。

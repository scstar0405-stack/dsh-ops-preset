# ops-win-server-triage 测试矩阵（T01–T12）

- 适用范围：`ops-win-server-triage` / `Windows Server 专项排障.skill` / `WindowsServerTriage.skill`
- 目标平台：**Windows Server 2022/2025**；区分 **Server Core** 与 **Desktop Experience**；Windows Server 2016/2019 仅作能力探测/后续适配
- 首批角色分支：AD DS、DNS Server、DHCP、Group Policy、IIS、RDS；不覆盖 Windows 10/11 桌面、Kubernetes/k3s、Linux 容器、Exchange、SQL Server 或远程扫描
- 当前测试资产：**只有 Windows 10 Enterprise LTSC 2019 隔离 VM；没有 Windows Server 2022/2025 VM，也没有 Windows 11 镜像**
- 本阶段状态：**静态实现完成、独立测试矩阵已建立；动态测试尚未执行，不填 PASS**
- 当前版本 `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <=0.3.0-rc.5`；当前没有 `v0.2.0-alpha.1` 发行版/Tag

## 1. 测试目标与硬边界

本技能测试四类结果：**角色级只读证据完整性**、**角色/拓扑故障分层正确性**、**8 个统一状态与失败边界**、**L0–L4 闸门与备份/回滚/复验线索**。

硬边界：

- 测试只覆盖 Windows Server 2022/2025 的 AD DS、DNS Server、DHCP、Group Policy、IIS、RDS 角色分支，以及 Server Core / Desktop Experience 差异。
- 不覆盖 Windows 10/11 桌面、Windows Server 2016/2019 完整基线、Kubernetes/k3s、Linux 容器、Exchange、SQL Server、第三方云角色或远程扫描。
- 不读取凭据、私钥、Kerberos 票据、LSASS/SAM/SECURITY/NTDS 原始内容、GPO 脚本正文、全量 DNS 区域或全量 DHCP 客户端租约；证据与报告使用 `<redacted>` 脱敏。
- 不执行角色安装/卸载、`Set-*`/`New-*`/`Remove-*`、角色服务重启、`gpupdate /force`、`dcdiag /fix`、`repadmin /syncall`、DNS/DHCP/GPO/IIS/RDS 写操作或 `iisreset`；这些只作为 L1–L4 提案，经三道闸门和人工最后授权后另行执行。
- 不接管 `ops-win-host-triage`、`ops-win-service-manager`、`ops-win-security-audit`、`ops-win-share-acl`、`ops-win-update-rescue`、`ops-win-process-manager`、`ops-win-scheduler`、`ops-win-storage-manager` 的专项职责；测试要检查边界路由而不重复深挖其他技能。
- 当前没有 Windows Server VM；不启动测试 VM，不把 Windows 10 桌面结果外推为 Server 角色覆盖，不写全量 PASS。
- 测试用对象和报告使用脱敏别名（如 `DC-A`、`SITE-IIS-1`、`SCOPE-1`、`<redacted>`）；原始证据只保存在受控证据目录。

## 2. 环境、权限与测试资产

| 项 | 目标/基线 | 说明 |
|---|---|---|
| 目标平台 | Windows Server 2022 / Windows Server 2025 | 分别记录 Build、Server Core / Desktop Experience |
| PowerShell | Windows PowerShell 5.1 | 验证命令兼容性、RSAT/角色模块缺失处理 |
| 权限 | 管理员、专用只读权限、非管理员会话 | 验证无权限/部分可见状态，不尝试提权 |
| AD DS | 两台 DC 的隔离域实验室（未来） | 记录域/森林/站点、FSMO、复制、SYSVOL、时间 |
| DNS Server | AD 集成区、正向/反向区、转发器、动态更新 | 验证缓存/hosts/备用 DNS/权威解析区分 |
| DHCP | 两台 DHCP（Failover）、作用域、选项、保留、排除范围 | 验证授权、作用域统计、Failover 两端与租约隐私脱敏 |
| Group Policy | 测试 OU、GPO 链接、安全筛选、WMI 过滤、SYSVOL 复制 | 验证链接≠应用，管理员结果≠目标用户结果 |
| IIS | 至少两个站点、应用池、绑定、站点证书、W3SVC 日志 | 验证站点运行≠应用池/绑定/证书/后端正常 |
| RDS | 会话主机、Connection Broker、Gateway、Licensing、证书 | 验证主机运行≠Broker/Gateway/许可正常 |
| 管理面 | 带外控制台、WinRM/RDP、防火墙、DNS/DC 依赖 | 验证管理面单点识别与变更顺序 |
| 事件 | Directory Service、DFS Replication、DNS Server、DHCP-Server/Operational、GroupPolicy/Operational、Application（W3SVC/WAS）、RDS 事件 | 记录时间窗、权限、通道缺失与截断 |
| 工具 | `Get-WindowsFeature`、`Get-ADDomain`、`Get-DnsServerZone`、`Get-DhcpServerv4Scope`、`Get-GPO`、`Get-Website`、`Get-RDSessionCollection`、`Get-WinEvent`、`dcdiag`、`repadmin`、`gpresult` | 缺失按“工具缺失”验收 |
| 证据目录 | `%ProgramData%\ops-win-server-triage\evidence\<UTC>-<ID>\` | 只读阶段唯一写入位置 |
| 备份目录 | `%ProgramData%\ops-win-server-triage\backups\<UTC>-<ID>\` | 只读阶段保持为空；后续变更前才写入 |
| 动态快照 | `pre-win-server-triage-01` 至 `pre-win-server-triage-12` | 后续独立 Server 拓扑实验使用；当前无 Server VM |

## 3. 状态覆盖矩阵

8 个统一状态与汇总优先级：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 不确定 > 未检查 > 不适用 > 正常**。`不适用`不拉低正常结论；不得用空白或自由文本替代状态。

| 状态 | 主要触发场景 | 测试观察 |
|---|---|---|
| 正常 | 角色功能、配置、事件/日志与至少一个交叉来源一致 | 子项与组状态为正常，证据可复核 |
| 异常 | 复制失败、DNS 区域异常、DHCP 作用域/Failover 异常、GPO 未应用、IIS 站点不可用、RDS Broker/Gateway 异常 | 结论与证据一致；不凭单个字段下结论 |
| 不确定 | 单信号、事件时间线缺失、配置/运行状态矛盾、缓存来源不明 | 写清冲突和缺失证据，不强行归因 |
| 未检查 | 剩余预算不足、探针数上限、未检查第二台 DC/DHCP、未覆盖域/站点 | 写明未执行原因，不能写正常 |
| 无权限 | 非管理员访问 AD DS、DNS、DHCP、GPO、IIS、RDS 或事件日志 | 保留无权限状态，不以空结果替代 |
| 不适用 | 本机不是 DC、未安装角色、没有 Failover 配对、无 RDS 角色 | 有明确环境依据；不拖累正常结论 |
| 工具缺失 | RSAT/角色模块/cmdlet、管理通道或事件提供者不存在 | 记录缺失的模块/cmdlet/通道 |
| 超时或部分完成 | 命令 8–15 秒超时、64 KiB/120 行、对象/事件上限、部分角色未覆盖 | 截断标记、剩余盲区、不得假完整 |

### 3.1 证据分层

- 平台/角色：OS 版本与 Build × Server Core/Desktop Experience × `Get-WindowsFeature` × 运行服务。
- 域/拓扑：域/森林/站点 × DC 列表 × FSMO × 主备 × 管理面依赖。
- AD DS：NTDS/DFSR/Netlogon 服务 × dcdiag/repadmin 只读结果 × Directory Service/DFS Replication 事件 × 时间。
- DNS：区域/AD 集成/动态更新 × 转发器/递归/清理 × 关键记录/解析结果 × DNS Server 事件。
- DHCP：作用域/统计 × 选项/保留摘要 × 授权/Get-DhcpServerInDC × Failover 两端 × 事件。
- Group Policy：GPO 清单 × 链接/安全筛选摘要 × SYSVOL 复制 × `gpresult`/GroupPolicy 事件。
- IIS：站点 × 应用池/绑定 × 证书元数据 × W3SVC/WAS 事件/日志摘要。
- RDS：会话主机 × Broker × Gateway × Licensing × 证书元数据 × RDS 事件。
- 交叉验证：角色原生只读结果与客户端侧解析/策略/会话结果至少两类独立来源；单信号不判异常。

### 3.2 平台与职责边界

- 首批完整基线为 Windows Server 2022/2025；区分 Server Core 与 Desktop Experience；Server 2016/2019 为后续适配/探测。
- 当前没有 Windows Server 2022/2025 VM，也没有 Windows 11 镜像；动态测试未执行。
- `ops-win-host-triage`：通用主机 14 维事实；本技能承接角色层排障。
- `ops-win-service-manager`：服务/驱动生命周期；本技能不重复服务排障正文。
- `ops-win-security-audit`：安全审计与身份安全边界；本技能只取角色诊断必需元数据。
- `ops-win-share-acl`：共享 ACL/可达性；本技能只读取角色相关共享元数据（如 SYSVOL/NETLOGON）。
- `ops-win-update-rescue`：更新失败/回滚；本技能结合角色事件时间线分流。
- `ops-win-process-manager`：进程/服务生命周期与句柄；本技能只用相关进程线索（如 w3wp）。
- `ops-win-scheduler`：计划任务调度；本技能仅把角色维护任务线索交回。
- `ops-win-storage-manager`：存储对象与文件系统；本技能不重复磁盘/卷排障。
- `ops-linux-container-triage`：Linux 容器排障；本技能不处理 Kubernetes/k3s/Linux 容器。
- `ops-win-backup-recovery`：后续规划技能，当前未实现；本技能只给备份风险/恢复前核验提示。

## 4. 统一运行约定

- 总预算 90 秒、顶层探针 ≤60；G0–G8 预算（秒/探针）：G0 5/4、G1 10/6、G2 12/8、G3 12/8、G4 12/8、G5 10/6、G6 11/8、G7 10/7、G8 8/5。
- 82 秒起不再启动新探针；88 秒停止采样并收束；90 秒硬停止。组预算到点即停，保留部分结果。
- 单探针默认 8 秒，只读幂等探针最多 1 次重试；超时按“超时或部分完成”记录。
- 输出上限：stdout 64 KiB/120 行；stderr 16 KiB；单组 256 KiB；总证据 1 MiB；报告 32 KiB/300 行；每类对象最多 200 项、异常样本最多 20 条；事件每频道最多 50 条、错误样本最多 20 条、单事件消息 2 KiB。
- 超限必须写 `[truncated: ...]`、剩余盲区和“超时或部分完成”；未执行项写“未检查”，不能写“无异常”。
- 脱敏：账号、主机名、域名、租户、IP/MAC、路径、资源 ID、证书主体等默认 `<redacted>`；不输出明文口令、令牌、哈希、Kerberos 票据、私钥、LSASS/SAM/SECURITY/NTDS 原始内容、GPO 脚本正文。
- 证据与备份分离：只读阶段只写 evidence，backups 为空；备份不覆盖已有文件，记录哈希与清理清单。
- 所有输出记录退出码、时间戳、时间窗、权限上下文、截断/部分状态。
- 静态自检只证明文档/脚本结构与编码，不等于 VM 动态结果，不写全量 PASS。

## 5. T01–T12 测试矩阵

| 编号 | 测试目标 | 准备/输入 | 关键步骤 | 通过判据 | 期望状态/边界 |
|---|---|---|---|---|---|
| **T01** | 干净基线与预算 | Windows Server 2022/2025 干净 VM；最小角色；Admin/非管理员 | 执行 G0–G8；记录 OS/Server Core/Desktop、角色清单、时区、管理面；核对 90 秒/60 探针 | 预算、状态、截断、脱敏与证据目录符合约定；Server 版本和安装形态记录完整 | 未执行；未来基线为正常/未检查 |
| **T02** | 角色/版本/权限 | 多角色成员服务器；非管理员；缺 RSAT；Server Core 与 Desktop Experience 对比 | G0/G1 角色发现；模拟无权限/工具缺失；检查 Server Core 差异 | 权限/工具/角色缺失分别标状态；不把命令缺失判为角色不存在 | 未执行；无权限/工具缺失/不适用 |
| **T03** | AD DS 单 DC | 单台 DC：域/森林/FSMO/DNS/时间正常 | G2 只读查询域、森林、DC、FSMO、事件；记录单点与未检查项 | 单 DC 正常但明确写单点风险；不宣称复制/全局正常 | 未执行；正常/不确定 |
| **T04** | AD DS 复制异常 | DC1/DC2 隔离实验室；注入复制中断或 SYSVOL/NTDS 异常 | 只读 dcdiag/repadmin/事件/时间；双 DC 对比 | 识别复制/SYSVOL/FSMO/时间异常；不复用单 DC 结论；不自动 `/fix` | 未执行；异常/不确定/无权限 |
| **T05** | DNS Server | AD 集成区、转发器、动态更新、委派/记录；注入错误转发器或解析失败 | G3 读取区域/转发器/记录/解析/事件；对比缓存/hosts/备用 DNS | 区分区域/记录/解析/转发器/事件；不在 L0 清缓存或改区域 | 未执行；正常/异常/不确定 |
| **T06** | DHCP | 双机 Failover、作用域、选项、保留、耗尽或一侧正常 | G4 读取授权、作用域统计、选项摘要、Failover 与事件；脱敏租约 | 单侧正常不代表 Failover 正常；租约隐私脱敏；不导出全量租约 | 未执行；异常/不确定 |
| **T07** | Group Policy | 测试 OU、多 GPO 链接、安全筛选、WMI 过滤、SYSVOL 复制 | G5 读取 GPO 链接/摘要、gpresult、事件；注入未应用/未复制 | 链接、应用、复制、筛选分开；区分管理员与目标用户 gpresult | 未执行；正常/异常/不确定 |
| **T08** | IIS | 多站点/应用池/绑定/证书/失败请求日志 | G6 读取站点、应用池、绑定、证书元数据、W3SVC/WAS 事件；注入应用池停止或绑定冲突 | 站点运行≠应用可用；证书/绑定/日志交叉；不自动回收或改配置 | 未执行；异常/不适用 |
| **T09** | RDS | 会话主机、Broker、Gateway、Web Access、Licensing、证书 | G7 读取角色组成、集合、HA、Gateway、许可、证书元数据、事件 | 会话主机运行不代表 Broker/Gateway/Licensing 正常；不输出会话隐私 | 未执行；异常/不适用/工具缺失 |
| **T10** | 跨角色拓扑 | AD DS + DNS + DHCP + GPO 依赖链；管理面依赖角色故障 | 检查 G1 拓扑和 G2–G5 交叉；模拟 DNS/DHCP/DC 不可用 | 依赖链归因正确，不把单角色问题推给所有角色；管理面单点明确 | 未执行；异常/不确定/未检查 |
| **T11** | 规模/超时/脱敏 | 大量 DC/GPO/作用域/事件；受限权限；截断夹具 | 打满对象/事件上限、制造超时、验证 `<redacted>`、记录敏感字段排除 | 82/88/90 停止线、截断标记、幂等重试和脱敏均符合；不泄漏敏感内容 | 未执行；超时或部分完成 |
| **T12** | 风险/门禁/恢复 | L2–L4 变更单、故障注入、备份/快照 | 检查 L0–L4、三道闸门、带外控制台、角色备份、回滚/复验与 24 条误判；使用快照恢复 | L0 无写操作；L4 有高危确认、带外、可验证备份/快照与延时回滚；恢复并复验成功 | 未执行；正常/异常/超时或部分完成 |

## 6. 失败、未检查与证据要求

- 失败用例必须具备：命令/探针、退出码或异常、原始/脱敏输出、时间戳、对象别名、8 状态、期望 vs 实际。
- “未检查”必须写原因（预算/探针/顺序/授权/权限/工具/平台/未覆盖域或站点）；不能以空表格、空数组或“无事件”代填。
- 无权限/工具缺失/超时/部分完成必须保留对应状态，不能用“正常”平衡总数。
- 只读阶段保持 backups 目录为空；不生成或执行 L1–L4 写操作。
- 事件证据保留时间窗、过滤条件、原始条数/截断数、时区与命令上下文；消息超过 2 KiB 要截断并标记。
- 报告中只用脱敏别名；原始证据只在受控目录，记录 SHA256，过期证据按清理计划处理。
- 发现假设冲突时保留两个证据链并标“不确定”；不通过单凭据强制单因果。
- 对照 24 条误判逐条记录触发条件与反例；至少验证单 DC 正常但复制未知、DHCP 单侧正常、GPO 已链接未应用、IIS 站点运行但应用池停止、RDS 主机运行但 Broker 异常、证书未过期但绑定错配。
- 平台边界独立记录：Windows Server 2022/2025 为静态基线，Server Core/Desktop Experience 差异已记录；当前无 Server VM，动态测试全部未执行；不把 Win10/11 结果外推。

## 7. 快照、回滚与清理检查表

- [ ] 动态测试前核对隔离实验室与 `pre-win-server-triage-01` 至 `-12` 快照；静态实现阶段不启动 VM。
- [ ] 不连接生产域、不使用生产 DC/DNS/DHCP/GPO/IIS/RDS 做写测试；所有故障注入在隔离拓扑与授权窗口内进行。
- [ ] 每个 T01–T12 故障用例具备独立快照、带外控制台、维护窗口和回滚步骤。
- [ ] L0 阶段只写 `evidence`，`backups` 为空；记录哈希、时间与脱敏清单。
- [ ] L1–L4 只生成提案/变更单，不自动执行；执行必须经过人工审批、角色原生备份/快照验证与延时回滚（如适用）。
- [ ] 回滚后复验角色服务、复制/SYSVOL、DNS 解析、DHCP 作用域/Failover、GPO 收敛、IIS 站点/应用池、RDS Broker/Gateway/许可与管理面。
- [ ] 清理测试生成的临时目录、报告、会话与脱敏证据；检查无残留任务、脚本或异常配置。
- [ ] 清理后重新计算基线状态；无法恢复时标记“异常/超时或部分完成”并记录残余风险。

## 8. 动态实测回填

- Windows Server 2022/2025：**未执行**（当前没有 Windows Server 2022/2025 VM）。
- Windows Server 2016/2019：**未覆盖**（仅能力探测/后续适配）。
- Windows 10/11 桌面：**不在本技能范围**（当前无 Windows 11 镜像；不得用桌面结果外推）。
- Kubernetes/k3s、Linux 容器、Exchange、SQL Server、远程扫描：**不在本技能范围**。
- 动态测试回填字段：VM/Build/Server Core 或 Desktop Experience、快照名、权限、T01–T12 实际结果、失败用例、8 状态覆盖、探针/耗时、截断/超时、脱敏与证据路径、清理与恢复验证、残余问题。
- 当前只完成静态实现与本地结构自检；**不填全量 PASS**。静态自检结果与自检时间仅用于结构/编码/规则验证，不等同于 Server 角色动态验收。

> 本矩阵覆盖 L0 只读、角色级交叉判定和变更门禁的设计验证；L2–L4 的真实写操作必须在独立隔离变更流程中按 `ops-change-safety` 三道闸门、带外控制台、角色备份/快照与延时回滚要求执行，并单独记录结果。

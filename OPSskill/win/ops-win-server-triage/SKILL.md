---
name: ops-win-server-triage
description: "Windows Server 2022/2025 角色专项排障（PowerShell 5.1 基线）：按 G0–G8 对 AD DS、DNS Server、DHCP、Group Policy、IIS、RDS 做 L0 只读取证，先确认本机安装角色与运行角色，再区分单服务、角色配置、复制/拓扑、客户端收敛和管理面故障；总预算 90 秒、顶层探针 ≤60，使用 8 个统一状态与 <redacted> 脱敏，并交付 L0–L4 风险门禁。高危角色变更须带外控制台、可验证快照/角色备份与可取消延时回滚，走三道闸门。仅在用户点名 Windows Server 专项排障.skill / WindowsServerTriage.skill / ops-win-server-triage，或明确询问 Windows Server 角色、域控/AD DS、DNS Server、DHCP、组策略、IIS、RDS 排障时加载正文。首批基线 Windows Server 2022/2025，区分 Server Core 与 Desktop Experience；不覆盖 Windows 10/11 桌面、Kubernetes/k3s、Linux 容器、Exchange、SQL Server 或远程扫描。当前动态测试未执行。"
---

# Windows Server 专项排障（ops-win-server-triage）

## 这是什么

这是一份 **Windows Server 2022/2025 角色专项 L0 只读取证与变更门禁技能**。它回答四个问题：

1. 这台服务器安装了哪些角色，当前实际运行哪些角色，是 Server Core 还是 Desktop Experience，域/森林/站点/主备关系如何？
2. 异常位于 AD DS、DNS Server、DHCP、Group Policy、IIS、RDS 的哪一层：角色服务未运行、配置错误、复制/收敛失败、客户端侧问题，还是管理面依赖故障？
3. 证据是否互相印证：角色功能状态、角色 cmdlet 读数、事件日志、客户端查询/解析/策略结果与拓扑约束是否一致？
4. 下一步是补 L0 证据、分流到主机/服务/安全/更新/共享/进程/调度/存储技能，还是形成带备份、回滚和复验标准的 L1–L4 变更提案？

它只读本机与授权范围内的角色服务、配置摘要、事件和只读拓扑元数据；不远程扫描网络，不修改角色，不重启关键服务，不导出凭据、证书私钥、目录数据库或策略脚本正文。Windows Server 2022/2025 是首批静态基线；当前没有 Windows Server VM，动态测试尚未执行。

- **加载即授权 L0**：只读查询、只读角色 cmdlet、限窗事件查询、受控证据保存与脱敏不需要重复询问；只读不等于授权修改角色。
- **先角色后专项**：先用 G0/G1 确认角色、版本、域/拓扑与管理面，再进入对应角色分支；多角色共存时逐角色取证，不把单角色正常当作整机正常。
- **结论先行**：第一段给出方向、已验证、未验证和下一步；命令、字段与长证据放后面。
- **证据带状态**：每组和关键子项使用 8 个统一状态；空白、无权限、工具缺失、预算耗尽和跳过项分别标记，不用“无异常”代替。
- **报告与证据**：报告命名 `winserver-<ROLE>-<DATE>.md`；受控证据目录 `%ProgramData%\ops-win-server-triage\evidence\<UTC>-<ID>\`；备份目录 `%ProgramData%\ops-win-server-triage\backups\<UTC>-<ID>\`。聊天和公开报告只保留最小必要、脱敏后的证据；原始输出不进入仓库或公开报告。
- **证据保存与变更分离**：只读查询只写证据目录；备份目录不覆盖已有文件。本轮静态实现不执行任何角色变更。
- **不覆盖边界**：Windows Server 2016/2019 仅作能力探测/后续适配；不覆盖 Windows 10/11 桌面、Kubernetes/k3s、Linux 容器、Exchange、SQL Server、远程端口扫描、域外主机枚举、Server Core 无 RSAT 时的交互式 GUI 操作。
- **与其他技能分工**：`ops-win-host-triage` 负责通用主机 14 维事实；`ops-win-service-manager` 负责服务/驱动生命周期；`ops-win-security-audit`、`ops-win-share-acl`、`ops-win-update-rescue`、`ops-win-process-manager`、`ops-win-scheduler`、`ops-win-storage-manager` 负责各自专项；`ops-win-backup-recovery` 是后续规划技能，当前未实现。本技能只承担 **服务器角色层取证、交叉判定与变更门禁**。

---

## 1. 结论卡与分流

先写固定结论：

> **结论**：方向 `<A–I>`；角色/版本 `<AD DS / DNS / DHCP / GPO / IIS / RDS 等>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；最高风险：`<L0–L4>`；下一步：`<L0 补证、分流或变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 角色清单/基线与管理员权限问题** | 角色看似存在，但权限、RSAT、Server Core/GUI 或版本边界不清 | G0 权限/版本 × G1 角色清单 × G1 域/拓扑 | 先补齐 G0/G1；非管理员/工具缺失/平台差异明确标状态 |
| **B. AD DS / 域控问题** | 域登录、复制、FSMO、SYSVOL 或时间异常 | G2 AD DS × G1 域/站点 × 事件 + 时间 | 只产出补证或 L3/L4 提案；不得按普通单机重启 DC |
| **C. DNS Server 问题** | 域内解析、转发、区域加载、动态更新或委派异常 | G3 DNS Server × G2 AD DS × G6 客户端查询结果 | 区分缓存/hosts/备用 DNS；区域写操作属 L3/L4 |
| **D. DHCP 问题** | 地址分配、作用域、选项、租约、授权或 Failover 异常 | G4 DHCP × G1 主备拓扑 × 事件 | 区分租约耗尽/授权/作用域/Failover；全量租约导出不做 |
| **E. Group Policy 问题** | 策略未生效、链接/筛选/复制/客户端刷新异常 | G5 Group Policy × G1 拓扑 × `gpresult`/事件 | 区分链接、应用、安全筛选、WMI 过滤与 SYSVOL 复制 |
| **F. IIS 问题** | 站点、应用池、绑定、证书、日志或后端异常 | G6 IIS × 主机/服务 × 证书元数据 + 事件/日志 | 只回收单个非关键应用池属 L2；站点/绑定/证书变更按 L3/L4 |
| **G. RDS 问题** | 会话主机、Broker、Gateway、Web Access、授权或证书异常 | G7 RDS × 角色服务 × 事件/客户端入口 | 区分 Brokered 单机/多机与 Gateway；高危变更需 L4 门禁 |
| **H. 管理面/安全边界问题** | WinRM/RDP、防火墙、证书、认证、审计或角色权限异常 | G1 管理面 × 各角色事件 × G0 权限 | 先保管理通道；防火墙/证书/认证变更属 L4 |
| **I. 暂缓判定 / 需要补证** | 权限、工具、事件历史、拓扑或预算导致无法定因 | 各组状态 × 未检查项 × 时间线缺口 | 列出补证命令与所需权限；不把未知写成正常 |

**分流顺序**：

1. 先确认问题属于服务器角色层、普通主机层、服务层、安全基线、共享 ACL、更新、进程、计划任务、存储还是备份恢复。纯主机事实转 `ops-win-host-triage`；纯服务/驱动转 `ops-win-service-manager`；安全/加密转 `ops-win-security-audit`；共享与 ACL 转 `ops-win-share-acl`；更新救援转 `ops-win-update-rescue`；进程转 `ops-win-process-manager`；调度转 `ops-win-scheduler`；存储转 `ops-win-storage-manager`。
2. 先跑 G0，确认 Windows Server 2022/2025、PowerShell 5.1、管理员/只读权限、Server Core 或 Desktop Experience、RSAT/角色 cmdlet、时区和管理面可用性。
3. 再跑 G1，确认安装角色≠运行角色，多角色共存时分别列明；先用角色清单和拓扑决定哪些分支适用。
4. 依次按 B 到 G 进入角色分支；每个分支至少用服务/功能、配置读数、事件/日志、只读客户端查询或角色原生只读结果中的两类证据交叉验证。
5. 出现异常且证据一致时才标“异常”；单信号、时间线缺失或权限缺失标“不确定/未检查/无权限”。
6. 任何重启角色服务、修改 DNS/DHCP/GPO/IIS/RDS、安装/卸载角色、修改防火墙/证书/认证的行为都退出 L0，按第 5 节形成变更提案并过三道闸门。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 L0 只读白名单与禁止项

**默认允许的 L0**：

- 系统与身份：`Get-CimInstance Win32_OperatingSystem`、`Get-CimInstance Win32_ComputerSystem`、`Get-ComputerInfo`、`Get-WindowsFeature`、`Get-Service`、`Get-Process`、`Get-Command`、`Get-Module`、`Get-TimeZone`、`w32tm /query /status`、`whoami /user`、`whoami /groups`；
- AD DS 查询：`Get-ADDomain`、`Get-ADForest`、`Get-ADDomainController`、`Get-ADReplicationSite`、`Get-ADObject`（限定对象和属性）、`dcdiag /test:connectivity /test:advertising /test:replications /test:fsmocheck /test:VerifyReferences`、`repadmin /showrepl`、`repadmin /replsummary`；
- DNS 查询：`Get-DnsServerZone`、`Get-DnsServerForwarder`、`Get-DnsServerRecursion`、`Get-DnsServerScavenging`、`Get-DnsServerResourceRecord`（限定区域/记录）、`Resolve-DnsName`（只读查询，不写 hosts）；
- DHCP 查询：`Get-DhcpServerv4Scope` / `v6`、`Get-DhcpServerv4ScopeStatistics`、`Get-DhcpServerv4OptionValue`（限定作用域）、`Get-DhcpServerv4Failover`、`Get-DhcpServerv4FailoverScope`、`Get-DhcpServerInDC`、`Get-DhcpServerv4Reservation`（仅计数或脱敏摘要）；
- 组策略查询：`Get-GPO`、`Get-GPOReport`（仅内存 XML，不写文件）、`gpresult /r`（不写报告文件）、`Get-ADObject` 读取 GPO 容器/链接属性（限定对象）；
- IIS 查询：`Get-Website`、`Get-WebBinding`、`Get-WebApplication`、`Get-WebAppPoolState`、`Get-ChildItem IIS:\AppPools`、证书存储元数据只读、应用/系统事件和选定站点日志尾部摘要；
- RDS 查询：`Get-RDSessionCollection`、`Get-RDSessionHost`、`Get-RDServer`、`Get-RDConnectionBrokerHighAvailability`、`Get-RDDeploymentGatewayConfiguration`、`Get-RDLicenseConfiguration`、`Get-RDUserSession`（仅计数/脱敏摘要，按授权范围）；
- 事件与只读元数据：`Get-WinEvent`（限定日志、时间窗和条数）、`Get-SmbShare`/`Get-SmbShareAccess`（仅 SYSVOL/NETLOGON 等授权对象）、受控目录保存脱敏报告、摘要、事件片段与哈希。

**L0 中禁止**：

- `Set-*`、`New-*`、`Remove-*`、`Add-*`、`Clear-*`、`Reset-*` 角色写命令；`Restart-Service`、`Stop-Service`、`Start-Service`（除非用户明确进入 L2/L3/L4 提案流程并另行确认）；
- `Install-WindowsFeature`、`Uninstall-WindowsFeature`、`Add-WindowsFeature`、`Remove-WindowsFeature`；
- `gpupdate /force`、修改 GPO 链接/安全筛选/WFS、`Backup-GPO` 的写入会改变文件系统，仅可在已授权的 L3/L4 变更阶段使用；`gpresult /h`、`/x` 等写报告文件也不作为 L0；
- `dcdiag /fix`、`repadmin /syncall`、`/replicate`、`/queue`、`/add`、FSMO 转移、`Move-ADDirectoryServerOperationMasterRole`、DC 提升/降级、域/信任变更、`Restart-Computer`、`Stop-Computer`；
- 修改 DNS 区域/记录/转发器/递归/清理设置、`Clear-DnsServerCache`、动态更新开关、DNSSEC/委派变更；
- DHCP 授权/撤权、作用域/选项/保留/排除/Failover 变更、`Remove-DhcpServerv4Lease`、`Backup-DhcpServer`（写操作）；
- 修改 IIS 站点/应用池/绑定/证书、回收应用池、`iisreset`；读取证书私钥或导出 PFX；
- 修改 RDS 集合/会话主机/Broker/Gateway/授权/证书、`Invoke-RDUserLogoff`、远程用户会话控制；
- 远程扫描网络、批量枚举不相关主机/域对象、读取 LSASS/SAM/SECURITY/NTDS 原始数据库、GPO 脚本正文、凭据库、Kerberos 票据、密码、令牌、证书私钥；
- 无界读取全量事件日志、全量 GPO XML/注册表/Cert 枚举、全量 DNS 记录/租约导出、长时间连续采样。

### 2.2 8 个统一状态与汇总优先级

| 状态 | 定义（Server 角色语境） | 示例 |
|---|---|---|
| **正常** | 关键观测都有角色原生读数、事件/日志或客户端结果支持，且互相一致 | AD DS 复制、DNS 解析、DHCP 作用域与 Failover 在可用证据范围内一致 |
| **异常** | 有可复核证据指向失败、缺失或配置矛盾 | DC 复制失败且事件/repadmin 一致；DNS 区域无法加载；DHCP 作用域耗尽并有事件；IIS 应用池停止且站点不可用 |
| **不确定** | 已有证据不足、单信号或时间线矛盾，无法定因 | 角色服务运行但事件异常；DNS 解析成功但缓存来源未知；只有备份文件无恢复验证 |
| **未检查** | 预算、探针上限、拓扑范围或执行顺序导致该项没有执行 | 未检查第二台 DC/第二台 DHCP；事件超过上限；未覆盖的域/站点 |
| **无权限** | 访问角色 cmdlet、事件日志、共享、证书元数据或域对象时被 ACL 拒绝 | 非管理员无法读取 AD DS 事件；域权限不足 |
| **不适用** | 服务器/角色/版本确定没有该项，且有依据 | 本机不是 DC，没有 AD DS 角色；单机 DHCP 没有 Failover 配对 |
| **工具缺失** | 必需角色 cmdlet、模块、RSAT、服务提供者或日志通道不可用 | `Get-ADDomain` 不存在；DNS Server 模块缺失；DHCP 事件日志未启用 |
| **超时或部分完成** | 命令/组超时、输出截断、对象上限到达或结果不完整 | 200 个对象上限、50 条事件上限、分组预算耗尽、`dcdiag` 超时 |

汇总优先级（高到低）：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 不确定 > 未检查 > 不适用 > 正常**。不得把“未检查”写成正常，也不得把“无权限”或“工具缺失”写成“没有该角色/该对象不存在”。

### 2.3 总预算、组预算与停止线

整轮总预算 **90 秒**、顶层只读探针 **≤60** 条。G0–G8 预算：

| 组 | 关注点 | 秒 | 探针上限 |
|---|---|---:|---:|
| G0 | 平台、权限、工具、角色与范围 | 5 | 4 |
| G1 | 角色清单、域/森林/站点/拓扑、DC/主备与管理面 | 10 | 6 |
| G2 | AD DS：域/森林/DC/FSMO/复制/SYSVOL/NTDS/事件 | 12 | 8 |
| G3 | DNS Server：区域/转发器/AD 集成/动态更新/记录/解析/事件 | 12 | 8 |
| G4 | DHCP：作用域/选项/保留/授权/Failover/租约摘要/事件 | 12 | 8 |
| G5 | Group Policy：GPO/链接/安全筛选/SYSVOL/gpresult/事件 | 10 | 6 |
| G6 | IIS：站点/应用池/绑定/证书元数据/日志/失败请求/W3SVC | 11 | 8 |
| G7 | RDS：集合/主机/Broker/Gateway/授权/证书/会话摘要/事件 | 10 | 7 |
| G8 | 交叉验证、冲突/盲区、最高风险、报告与变更门禁 | 8 | 5 |
| **合计** | | **90** | **60** |

- 82 秒起不再启动新探针；88 秒停止采样并收束；90 秒硬停止。每组到点即停，保留部分结果。
- 单探针默认 **8 秒**，只读幂等探针允许最多 1 次重试；超时按“超时或部分完成”记录，不把部分输出当成完整结论。
- 不重复大范围全量枚举；已有 `ops-win-host-triage` 等报告时复用事实，只补角色层缺口。
- 不把组预算用满作为目标；优先保留角色服务/配置 + 事件 + 至少一个交叉来源。

### 2.4 输出截断与对象上限

- 单命令 stdout **64 KiB / 120 行**；stderr **16 KiB**；单组原始输出 **256 KiB**；全部原始证据 **1 MiB**；最终报告 **32 KiB / 300 行**；每类对象列表最多 **200 项**；异常样本最多 **20 条**；事件每频道最多 **50 条**、错误样本最多 **20 条**；单事件消息截断 **2 KiB**。
- 超限必须写入 `[truncated: ...]`、剩余盲区和“超时或部分完成”；不得静默截断，也不得用结论口吻补全未读内容。
- 所有命令记录退出码、耗时、时间窗、权限上下文、截断状态。未执行项不得以空白或“无异常”代替。
- 用户提供精确角色、对象名、域名、站点、作用域或站点 ID 时优先深挖该对象，不必全量深挖所有角色。

### 2.5 脱敏、隐私与证据边界

- `<redacted>` 用于账号、主机名、域名、租户、IP/MAC、路径、资源 ID、证书主体、GPO 名称中的敏感部分、事件中的令牌/凭据等；需要保持对象身份时使用稳定内部别名（如 `DC-A`、`SITE-1`、`SCOPE-1`、`SITE-IIS-1`）。
- 保留用于复核的必要字段：角色类型、Server 版本/Build、是否 Server Core、服务状态、时间、错误码、事件 ID、对象类型、计数、拓扑主备关系、是否已复制/已收敛的摘要；SID、账号、IP、域名只在必要时保留并脱敏。
- 不读取或输出明文口令、令牌、哈希、Kerberos 票据、私钥、LSASS/SAM/SECURITY/NTDS 原始内容、GPO 脚本正文、DNS/DHCP 全量租约或配置秘密。
- 事件日志、IIS 日志、`gpresult` 可能包含用户、路径、业务信息；只摘取判定必要字段并脱敏，不复制整段原始消息。原始输出进入受控证据目录，不进入仓库、公开报告或聊天。

---

## 3. G0–G8 只读取证组（90 秒 / 60 探针上限）

> 以下命令均为**设计示例**，使用前按 Server 2022/2025、Server Core/Desktop Experience、已安装角色和 PowerShell 5.1 调整可用属性；每条命令均受组预算、超时、输出上限和脱敏规则约束。只读示例中不得出现写命令、角色变更或远程扫描。

### G0 平台、权限、工具、角色与范围（5 秒 / 4 探针）

- 读取 OS Caption/Version/Build、ProductType、架构、PowerShell 版本、时区和 Server Core/Desktop Experience 特征。
- 检查是否是域成员、当前会话是否提升、角色 cmdlet/RSAT/事件日志是否可用。
- 只做角色“是否安装”的发现，不判定角色健康。

```powershell
$PSVersionTable | Select-Object PSVersion, Edition, OS
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, ProductType, OSArchitecture
whoami /user; whoami /groups
$names = 'Get-ADDomain','Get-DnsServerZone','Get-DhcpServerv4Scope','Get-GPO','Get-Website','Get-RDSessionCollection','Get-WinEvent'
$names | ForEach-Object { [pscustomobject]@{ Name = $_; Available = [bool](Get-Command $_ -ErrorAction SilentlyContinue) } }
Get-WindowsFeature AD-Domain-Services,DNS,DHCP,Web-Server,RDS-RD-Server,RDS-Connection-Broker,RDS-Gateway,RDS-Licensing,RDS-Web-Access -ErrorAction SilentlyContinue |
  Select-Object Name, DisplayName, InstallState
Get-WindowsFeature Server-Gui-Shell,Server-Gui-Mgmt-Infra -ErrorAction SilentlyContinue |
  Select-Object Name, InstallState
Get-TimeZone | Select-Object Id, DisplayName, BaseUtcOffset
```

**观察**：`Server-Gui-Shell` 为 `Installed` 表示 Desktop Experience，否则为 Server Core / 最小安装；角色 cmdlet 不存在记录“工具缺失”，不推断角色不存在。当前非 Windows Server 或 Server 2016/2019 写“未覆盖/未完整基线”。

### G1 角色清单、域/森林/站点/拓扑、主备与管理面（10 秒 / 6 探针）

- 读取安装角色与运行服务的区别、域/森林/站点、DC 列表、主备/管理面依赖。
- 只读取本机可见的角色拓扑；不主动扫描网段或跨域批量枚举。

```powershell
Get-CimInstance Win32_ComputerSystem | Select-Object Domain, PartOfDomain, DomainRole
Get-WindowsFeature | Where-Object { $_.InstallState -eq 'Installed' } |
  Select-Object Name, DisplayName | Sort-Object Name
if (Get-Command Get-ADForest -ErrorAction SilentlyContinue) {
  Get-ADForest | Select-Object Name, ForestMode, RootDomain, SchemaMaster, DomainNamingMaster
  Get-ADDomain | Select-Object Name, DNSRoot, NetBIOSName, DomainMode, PDCEmulator, RIDMaster, InfrastructureMaster
  Get-ADDomainController -Filter * -ErrorAction SilentlyContinue |
    Select-Object -First 50 Name, HostName, Site, IsGlobalCatalog, IsReadOnly, OperatingSystem, OperatingSystemVersion
}
Get-Service WinRM,TermService -ErrorAction SilentlyContinue | Select-Object Name, Status, StartType
Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue |
  Where-Object { $_.LocalPort -in 3389,5985,5986 } |
  Select-Object LocalAddress, LocalPort, OwningProcess
```

**观察**：角色服务列表与 `Get-WindowsFeature` 需分开；WinRM/RDP 监听只在管理面评估中有意义。域/森林/站点字段中的名称、地址在报告中脱敏。多角色共存时每个角色独立列状态。

### G2 AD DS：域/森林/DC/FSMO/复制/SYSVOL/NTDS/事件（12 秒 / 8 探针）

- 先确认本机是 DC 且 AD DS 角色已安装，再读取域/森林、FSMO、复制、SYSVOL/NETLOGON 与时间。
- 单台 DC 正常不能证明全局正常；至少把另一台 DC、复制或 SYSVOL 标为未检查/不确定。
- `dcdiag` 只使用只读测试；不使用 `/fix`；`repadmin` 不使用 `/syncall`、`/replicate`、`/queue`、`/add`。

```powershell
if (Get-Service NTDS -ErrorAction SilentlyContinue) {
  Get-Service NTDS,DFSR,Netlogon -ErrorAction SilentlyContinue | Select-Object Name, Status, StartType
  Get-ADDomain | Select-Object Name, DNSRoot, DomainMode, PDCEmulator, RIDMaster, InfrastructureMaster
  Get-ADForest | Select-Object Name, ForestMode, RootDomain, SchemaMaster, DomainNamingMaster
  Get-ADDomainController -Filter * -ErrorAction SilentlyContinue |
    Select-Object -First 50 Name, HostName, Site, IsGlobalCatalog, IsReadOnly, OperatingSystem
  dcdiag /test:connectivity /test:advertising /test:replications /test:fsmocheck /test:VerifyReferences
  repadmin /showrepl /csv
  repadmin /replsummary /bysrc /bydst
  Get-SmbShare -Name SYSVOL,NETLOGON -ErrorAction SilentlyContinue | Select-Object Name, Path
  Get-SmbShareAccess -Name SYSVOL,NETLOGON -ErrorAction SilentlyContinue | Select-Object Name, AccountName, AccessControlType, AccessRight
  w32tm /query /status
}
```

**事件（最近 7 天、每频道最多 20 条，输出按需脱敏）**：

```powershell
$since = (Get-Date).AddDays(-7)
Get-WinEvent -FilterHashtable @{ LogName = 'Directory Service'; StartTime = $since; Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
Get-WinEvent -FilterHashtable @{ LogName = 'DFS Replication'; StartTime = $since; Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
```

**观察**：DC/复制/SYSVOL/时间任何一项无权限或未检查都要显式记录；`dcdiag`/`repadmin` 的输出不能替代拓扑、时间或客户端影响判断。不要在报告中输出 NTDS、目录数据库内容或域用户列表。

### G3 DNS Server：区域/转发器/AD 集成/动态更新/记录/解析/事件（12 秒 / 8 探针）

- 确认本机是否安装 DNS Server 角色；读取区域类型、AD 集成、动态更新、转发器、递归、清理与关键记录。
- 解析结果要区分当前缓存、hosts、备用 DNS 与权威查询；需要指定服务器时只使用授权 DC/DNS 主机名。记录级输出按上限和脱敏规则处理。

```powershell
if (Get-Service DNS -ErrorAction SilentlyContinue) {
  Get-DnsServerZone -ErrorAction SilentlyContinue |
    Select-Object ZoneName, ZoneType, IsDsIntegrated, DynamicUpdate, IsReverseLookupZone, IsAutoCreated
  $zones = Get-DnsServerZone -ErrorAction SilentlyContinue | Where-Object { -not $_.IsAutoCreated } | Select-Object -First 20
  foreach ($z in $zones) {
    Get-DnsServerResourceRecord -ZoneName $z.ZoneName -ErrorAction SilentlyContinue |
      Select-Object -First 20 HostName, RecordType
  }
  Get-DnsServerForwarder -ErrorAction SilentlyContinue | Select-Object IPAddress, EnableReordering
  Get-DnsServerRecursion -ErrorAction SilentlyContinue | Select-Object Enable, AdditionalTimeout, MaxPointers
  Get-DnsServerScavenging -ErrorAction SilentlyContinue | Select-Object ScavengingState, ScavengingInterval, RefreshInterval, NoRefreshInterval
  Resolve-DnsName -Name $env:USERDNSDOMAIN -Type SOA -DnsOnly -NoHostsFile -ErrorAction SilentlyContinue |
    Select-Object Name, Type, NameHost, TTL
  Get-WinEvent -FilterHashtable @{ LogName = 'DNS Server'; StartTime = (Get-Date).AddDays(-7); Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
    Select-Object TimeCreated, Id, LevelDisplayName, Message
}
```

**观察**：`Resolve-DnsName` 默认可能命缓存/备用解析器；未指定目标服务器或未获得权威结果时应标不确定。区域/转发器/递归/清理设置属于配置读数，不等同于解析健康；不要导出全量区域或读取 DNSSEC 私钥。

### G4 DHCP：作用域/选项/保留/授权/Failover/租约摘要/事件（12 秒 / 8 探针）

- 作用域列表、统计（已用/可用/保留）、选项摘要、Failover/授权状态和少量事件；不导出全量客户端租约。
- 保留项只取计数/摘要，MAC、ClientId、地址等脱敏；双机 Failover 必须两侧核对，单侧正常不算全局正常。

```powershell
if (Get-Service DHCPServer -ErrorAction SilentlyContinue) {
  Get-DhcpServerInDC -ErrorAction SilentlyContinue | Select-Object IPAddress, DnsName
  $scopes4 = Get-DhcpServerv4Scope -ErrorAction SilentlyContinue | Select-Object -First 50 ScopeId, Name, StartRange, EndRange, SubnetMask, State, LeaseDuration
  $scopes4
  foreach ($s in $scopes4) {
    Get-DhcpServerv4ScopeStatistics -ScopeId $s.ScopeId -ErrorAction SilentlyContinue |
      Select-Object ScopeId, Free, InUse, Reserved, PercentageInUse
    Get-DhcpServerv4OptionValue -ScopeId $s.ScopeId -ErrorAction SilentlyContinue |
      Select-Object OptionId, Name, Value
    Get-DhcpServerv4Reservation -ScopeId $s.ScopeId -ErrorAction SilentlyContinue |
      Measure-Object | Select-Object Count
  }
  Get-DhcpServerv4Failover -ErrorAction SilentlyContinue | Select-Object Name, ServerName, PartnerServerName, Mode, State, MaximumClientLeadTime
  Get-DhcpServerv4FailoverScope -ErrorAction SilentlyContinue | Select-Object FailoverName, ScopeId
  Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-DHCP-Server/Operational'; StartTime = (Get-Date).AddDays(-7); Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
    Select-Object TimeCreated, Id, LevelDisplayName, Message
}
```

**观察**：`Get-DhcpServerv4ScopeStatistics` 的 Free/InUse 不能证明客户可用（还受选项、路由、Failover、授权影响）；`Get-DhcpServerv4Lease` 全量不是 L0 默认动作；Failover 必须读两侧状态。

### G5 Group Policy：GPO/链接/安全筛选/SYSVOL/gpresult/事件（10 秒 / 6 探针）

- 读取 GPO 清单与最近变更、必要时的链接/安全筛选摘要、SYSVOL 共享和复制事件；客户端应用结果用 `gpresult /r`，不写报告文件。
- 管理员会话的 `gpresult` 不代表目标用户/计算机；链接存在不代表已应用。

```powershell
if (Get-Command Get-GPO -ErrorAction SilentlyContinue) {
  $gpos = Get-GPO -All -ErrorAction SilentlyContinue | Sort-Object ModificationTime -Descending | Select-Object -First 50 DisplayName, Id, GpoStatus, ModificationTime
  $gpos
  $first = $gpos | Select-Object -First 5
  foreach ($g in $first) {
    $xml = Get-GPOReport -Name $g.DisplayName -ReportType Xml -ErrorAction SilentlyContinue
    if ($xml -and $xml.Length -le 65536) {
      $doc = [xml]$xml
      [pscustomobject]@{ Gpo = $g.DisplayName; Links = @($doc.GPO.Computer.LinksTo).Count + @($doc.GPO.User.LinksTo).Count }
    }
  }
}
gpresult /r
Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-GroupPolicy/Operational'; StartTime = (Get-Date).AddDays(-7); Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id, LevelDisplayName, Message
Get-WinEvent -FilterHashtable @{ LogName = 'DFS Replication'; StartTime = (Get-Date).AddDays(-7); Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id, LevelDisplayName, Message
```

**观察**：`GPO 清单`数量、`GPO 链接`、`已应用策略` 是三类证据；`gpresult` 需标清会话/用户/计算机上下文，不能把管理员结果当作目标用户结果。GPO XML 可能包含脚本/敏感设置，只取链接/状态摘要并脱敏；不读取 GPO 脚本正文。

### G6 IIS：站点/应用池/绑定/证书元数据/日志/失败请求/W3SVC（11 秒 / 8 探针）

- 读取站点、应用池状态、绑定与证书元数据、应用池回收/工作进程错误和最近 W3SVC/WAS 事件。
- 站点“运行中”不等于应用池正常、绑定正确或后端可用；证书只读元数据，不导出私钥。

```powershell
if (Get-Command Get-Website -ErrorAction SilentlyContinue) {
  Get-Website -ErrorAction SilentlyContinue | Select-Object -First 50 Name, Id, State, PhysicalPath, Bindings, ApplicationPool
  Get-ChildItem IIS:\AppPools -ErrorAction SilentlyContinue | Select-Object -First 50 Name, State, managedRuntimeVersion, startMode
  Get-Website -ErrorAction SilentlyContinue | ForEach-Object {
    Get-WebBinding -Name $_.Name -ErrorAction SilentlyContinue |
      Select-Object @{n='Site';e={$_.ItemXPath}}, protocol, bindingInformation, certificateHash, certificateStoreName
  }
  Get-ChildItem Cert:\LocalMachine\My -ErrorAction SilentlyContinue | Select-Object -First 50 Subject, Issuer, NotBefore, NotAfter, Thumbprint, HasPrivateKey
  Get-WinEvent -FilterHashtable @{ LogName = 'Application'; StartTime = (Get-Date).AddDays(-7); Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
    Where-Object { $_.ProviderName -match 'W3SVC|WAS' } | Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
  $logRoot = Join-Path $env:SystemDrive 'inetpub\logs\LogFiles'
  Get-ChildItem $logRoot -Directory -ErrorAction SilentlyContinue | Select-Object Name, LastWriteTime
}
```

**观察**：需要查看日志时只取最近文件尾部或 5xx/4xx 摘要，不输出含 IP/查询串/用户名的整段原文；证书指纹/主体在报告中脱敏或只保留指纹后 8 位。应用池回收只属于 L2 提案，不在 L0 执行。

### G7 RDS：集合/会话主机/Broker/Gateway/授权/证书/会话摘要/事件（10 秒 / 7 探针）

- 先确认 RDS 角色组成（会话主机、Connection Broker、Gateway、Web Access、Licensing），再读取集合、主机、HA、Gateway 配置、授权配置、证书元数据和会话计数。
- 会话主机在运行不等于 Broker/Gateway/Licensing 正常；多角色 RDS 需要读取 Broker/连接代理角色。当前无 Server VM 时只保留设计示例。

```powershell
if (Get-Command Get-RDServer -ErrorAction SilentlyContinue) {
  Get-WindowsFeature RDS-RD-Server,RDS-Connection-Broker,RDS-Gateway,RDS-Licensing,RDS-Web-Access -ErrorAction SilentlyContinue |
    Select-Object Name, InstallState
  $broker = '<broker-fqdn>'
  if ($broker -ne '<broker-fqdn>' -and (Get-Command Get-RDSessionCollection -ErrorAction SilentlyContinue)) {
    Get-RDServer -ConnectionBroker $broker -ErrorAction SilentlyContinue | Select-Object Server, Roles
    Get-RDSessionCollection -ConnectionBroker $broker -ErrorAction SilentlyContinue | Select-Object CollectionName, CollectionType, ResourceType, Size
    Get-RDSessionHost -CollectionName $env:USERNAME -ConnectionBroker $broker -ErrorAction SilentlyContinue
    Get-RDConnectionBrokerHighAvailability -ConnectionBroker $broker -ErrorAction SilentlyContinue | Select-Object DatabaseConnectionString, DatabaseFilePath, ConnectionBroker
    if (Get-Command Get-RDDeploymentGatewayConfiguration -ErrorAction SilentlyContinue) {
      Get-RDDeploymentGatewayConfiguration -ConnectionBroker $broker -ErrorAction SilentlyContinue | Select-Object GatewayMode, GatewayExternalFqdn, LogonMethod, BypassLocal
    }
    if (Get-Command Get-RDLicenseConfiguration -ErrorAction SilentlyContinue) {
      Get-RDLicenseConfiguration -ConnectionBroker $broker -ErrorAction SilentlyContinue | Select-Object LicenseMode, ConnectionBroker, LicenseServer
    }
    if (Get-Command Get-RDCertificate -ErrorAction SilentlyContinue) {
      Get-RDCertificate -Role RDGateway -ConnectionBroker $broker -ErrorAction SilentlyContinue | Select-Object Role, Subject, Expiration, Thumbprint
    }
  }
  Get-Service TermService,SessionEnv,UmRdpService -ErrorAction SilentlyContinue | Select-Object Name, Status, StartType
  Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-TerminalServices-RemoteConnectionManager/Operational'; StartTime = (Get-Date).AddDays(-7); Level = 1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue |
    Select-Object TimeCreated, Id, LevelDisplayName, Message
}
```

**观察**：示例中的 `$broker` 需替换为已授权 Broker 名称并在报告中脱敏；不得输出会话用户名、源 IP 或连接字符串中的敏感字段。`Get-RDSessionHost -CollectionName` 需要真实集合名，不能把占位变量当查询结果。无 RDS 角色或 cmdlet 缺失分别记 `不适用` 或 `工具缺失`。

### G8 交叉验证、冲突/盲区、最高风险、报告与变更门禁（8 秒 / 5 探针）

- 按角色列出服务/配置/事件/客户端结果，标出缺失证据、未检查域/站点/主备、权限与工具缺口。
- 形成固定结论卡和第 8 节报告；对每个候选变更标 L0–L4、三道闸门、备份与复验标准。
- 不给未验证对象下“正常”，不把角色变化立即判定为全局收敛。

---

## 4. 判定与交叉验证规则

- 角色功能已安装 ≠ 角色服务运行 ≠ 角色功能正常；至少用两个独立来源交叉验证：服务/功能状态 + 事件/日志 + 只读业务路径/解析/查询结果 + 客户端结果（如 gpresult、DNS 解析、DHCP 租约摘要）。
- AD DS 不能因一台 DC 正常就判定复制/SYSVOL/FSMO 正常；至少检查域/森林/DC/复制/SYSVOL 与时间，对未检查的 DC/站点写“未检查”。单台 DC 也要标注单点风险。
- DNS 解析成功需区分缓存、hosts、备用 DNS 与权威记录；未指定服务器或未核对区域时应标“不确定”。记录存在不等于区域加载正常，动态更新/AD 集成/转发/委派需分别读取。
- DHCP 租约存在不等于授权/作用域/选项/Failover 正常；作用域统计只能说明地址池，不能说明客户端已获得可用配置；双机 Failover 必须双端核对。
- GPO 链接不等于已应用；管理员会话的 `gpresult` 不代表目标用户/计算机。安全筛选、WMI 过滤、链接启用、SYSVOL 复制与客户端 `gpresult` 分别记录。
- IIS 站点进程存在不等于应用可用；应用池状态、绑定、证书、后端和事件要交叉。证书未过期不等于绑定证书有效、主机名匹配或私钥权限正确。
- RDS 会话主机存在不等于 Broker、Gateway、Licensing 正常；单机/多机 RDS 需按角色拓扑读取，不因会话主机可登录就判定整体正常。
- 时间/时区不一致、日志轮转、事件保留窗口、权限缺失与 Server Core/GUI 可用命令差异必须列为盲区。
- `异常` 需有清晰证据和影响范围；证据冲突或仅单信号时用 `不确定`；预算/权限/工具导致未覆盖用对应状态；不把未知当作正常。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

| 级别 | 定义 | 本技能示例 | 门禁 |
|---|---|---|---|
| **L0** | 只读 | 全部 G0–G8 取证 | 无需变更授权；仅可在授权范围读取 |
| **L1** | 极低风险、可瞬间逆转的本机用户态动作 | 本技能首版不预置角色专属 L1 自动化 | 必须保留前置证据 |
| **L2** | 单一非关键、影响可控且可回滚的角色局部动作 | 单个非关键 IIS 站点/应用池的受控回收；单个测试会话主机的非破坏性检查 | 三道闸门全部生效；须维护窗口 |
| **L3** | 单角色/单对象的配置变更，可能影响客户端或复制 | 单条 DNS 记录、单个 DHCP 保留/选项、测试 OU 的 GPO、单站点 IIS 绑定/证书检查 | 三道闸门 + 备份 + 复验 |
| **L4** | 域/森林级、关键角色、管理面或安全敏感变更 | DC/AD DS 重启或 FSMO/复制/信任变更、AD 集成 DNS 区域、DHCP 授权/Failover/删除作用域、域级 GPO 安全筛选/链接、RDS Broker/Gateway/授权、角色安装卸载、防火墙/RDP/WinRM、证书库、批量操作、主备同时操作 | 三道闸门 + 高危确认 + 带外控制台 + 可验证快照/角色备份 + 延时回滚 |

**三道闸门（任何 L1 以上变更都必须经过）**：

1. **核对校验**：验证版本、权限、角色、拓扑、证据、范围和预算；变更前确认目标、主备/复制关系、管理面依赖与影响面；确认是否有第二台 DC/第二台 DHCP/第二条管理路径。
2. **变更提案与危险操作确认**：列出精确命令、影响对象、停机/复制/安全影响、备份位置、回滚步骤和复验标准；等待人工明确确认，不自动执行。
3. **人工最后授权**：维护窗口开始、带外控制台可用、已验证备份/快照与回滚计划就绪后逐项执行；任一步异常立即停止并回滚或报告 `不确定`。

**高危确认**：

- L4 必须提供带外管理路径（VM/服务器控制台、IPMI/物理控制台），不能只依赖 WinRM、RDP、域认证、DNS 或 DHCP。
- 对 AD DS/复制/FSMO、DNS 权威区、DHCP 授权/Failover、域级 GPO、RDS Gateway/Broker、证书和角色安装/卸载，默认不执行；执行需业务负责人/服务责任人确认维护窗口、主备与恢复策略。
- 禁止在主备/复制节点上同时操作两台 DC、两套 DHCP 或一对复制节点；不得把重启、强制同步或清除缓存作为首个探针。
- 禁止在无备份验证的情况下用覆盖数据库、批量重置或删除来“回滚”。

---

## 6. 远程/管理面保护与变更顺序

- 变更前确认管理面依赖：RDP/WinRM、DNS、DC、DHCP、防火墙、路由、证书和带外控制台，识别会导致管理面失联的单点。
- 只读查询在本机或授权管理面执行；变更逐项、单对象、单角色推进；不批量枚举、不并发变更、不自动重试写操作。
- 远程会话不得修改 WinRM/RDP/防火墙/DNS/AD DS 自身，除非有第二条已验证管理路径和带外控制台。
- 顺序：只读取证 → 人工决策/风险门禁 → 备份/快照校验 → 带外就绪 → 单对象变更 → 读回配置 → 等待复制/DNS TTL/GPO 刷新/客户端收敛 → 复验 → 必要时回滚。
- 任何与业务窗口、主备、作用域、复制或安全基线冲突的操作，停止并交还人工；不把“立即读回正常”当作全量收敛。

---

## 7. 备份、回滚与复验

备份路径草案：

```text
%ProgramData%\ops-win-server-triage\backups\<UTC>-<ID>\
```

- ACL 限制为管理员与 SYSTEM；目录不包含凭据正文、私钥、Kerberos 票据或 NTDS 原始副本；记录哈希、时间、对象与结果。备份目录不覆盖已有文件。
- 分角色备份：AD DS 用服务器系统状态/域服务备份（不复制活动 `ntds.dit`）；DNS 导出区域配置；DHCP 用 `Backup-DhcpServer`（授权路径）；GPO 用 `Backup-GPO`；IIS 导出站点/应用池配置与证书元数据（私钥另行受控）；RDS 导出集合/主机/Broker/Gateway 配置。备份前核验可写权限、可用空间与时间同步。
- “有备份”不等于可恢复；变更前需要可恢复性核验/演练证据。VM 快照只是测试环境辅助，不能替代生产 AD 系统状态备份或原生角色备份。
- 回滚必须使用角色原生恢复/回滚流程，记录时间、操作者、目标对象与结果；不得用覆盖生产数据库、删除整个角色或批量重置来“回滚”。回滚动作也需复验。
- 复验：角色服务与功能状态、AD 复制/SYSVOL、DNS 解析、DHCP 作用域/Failover、GPO 收敛、IIS 站点/应用池、RDS 会话/网关、管理面与事件日志；以同一套只读 G0–G8 证据比对前后，并记录观察窗口。
- L4 回滚须有可取消延时回滚或人工确认移除条件；带外路径保持可用。测试环境快照命名见第 12 节。

---

## 8. 报告与变更提案

- 报告固定包含：结论卡、角色/版本/权限与覆盖、G0–G8 表、异常证据（时间、对象、错误码、影响）、交叉验证、盲区与未检查、最高风险、可选变更提案。
- 变更提案包含：目标对象、精确命令、影响面/主备/复制、备份证据、回滚命令或步骤、维护窗口、复验标准和带外路径。
- 所有敏感标识按 `<redacted>` 处理，并记录脱敏边界；不把凭证、私钥、事件原文或策略正文写入报告。
- 只读阶段不给出自动执行；任何变更等待明确人工授权。报告路径使用受控证据目录，不写仓库或共享公共目录。

---

## 9. 常见误判清单（24 条）

1. 角色功能已安装，就认为角色服务健康或业务可用。
2. 单台 DC 能登录，就认为 AD DS 正常，忽略复制、FSMO、SYSVOL 与时间。
3. 把 `dcdiag` 某项失败直接归为某台 DC 硬件故障，忽略具体测试、权限与工具缺失。
4. 域内 DNS 解析成功，就认为 DNS Server 服务正常，忽略缓存、hosts、备用解析器与委派。
5. 单条 DNS 记录存在，就认为区域加载、动态更新与 AD 集成正常。
6. DHCP 有租约，就认为授权、作用域、选项和 Failover 都正常；全量导出客户端租约还会扩大隐私暴露。
7. 一侧 DHCP 正常，就认为双机 Failover 正常。
8. GPO 已链接，就认为已应用；管理员会话的 `gpresult` 不代表目标用户/计算机。
9. GPO 没有错误，就认为设置一致或备份可用；SYSVOL 复制、安全筛选和 WMI 过滤仍需证明。
10. IIS 站点“运行中”，就认为应用池、绑定、证书、后端和日志都正常。
11. IIS 应用池回收或 worker 崩溃，就等同为站点配置损坏；或者只看事件日志下结论。
12. 证书未过期，就认为绑定证书有效；指纹、主机名、信任链、私钥权限都可能错配。
13. RDS 会话主机在运行，就认为 Connection Broker、Gateway 与 Licensing 正常。
14. 角色服务已启动，就认为角色功能完整；RDS 依赖、许可、证书与集合状态可能缺失。
15. `Get-WindowsFeature` 状态正常，就认为运行中角色健康；Server Core/GUI 的命令和模块差异未计入。
16. 域成员的本地管理员，就当作域管理员；权限边界与域控角色混为一谈。
17. 一台 DC 的时间和事件正常，就认为其他 DC/客户端一致；时钟偏差会造成错误因果。
18. 事件日志里没有错误，就认为没有故障；轮转、删除、权限、过滤和级别限制都可能屏蔽证据。
19. 配置变更后立即读到正常，就认为复制、DNS TTL、GPO 刷新与客户端收敛已完成。
20. 只用主机名/显示名判断角色，忽略多角色共存、站点归属和真实拓扑。
21. 看到备份文件或 VM 快照，就认为可恢复；未验证系统状态、时间一致性和恢复演练。
22. 把域控/DNS/DHCP 当普通单机重启或改防火墙，同时破坏认证、解析、地址分配和管理面。
23. 用 Windows 10/11 桌面测试结果外推 Windows Server 2022/2025 或 Server Core。
24. 把账号、域、主机、证书、路径、日志原文直接输出，既泄漏敏感信息又破坏证据边界。

---

## 10. Windows Server 2022/2025 基线

- **目标平台**：Windows Server 2022 / Windows Server 2025，Windows PowerShell 5.1；必须区分 Server Core 与 Desktop Experience。Server 2016/2019 只作能力探测，不是首批完整基线。
- **首批角色**：AD DS、DNS Server、DHCP、Group Policy、IIS、RDS。角色可多角色共存；报告必须区分“本机安装角色”与“实际运行角色”。
- **所需前提**：管理员或专用只读权限；RSAT/角色 PowerShell 模块可用性透明记录；时间同步；角色拓扑（DC1/DC2、DHCP 主备、IIS 站点、RDS 集合）。
- **Server Core 差异**：部分 GUI 工具和模块不可用；`Get-WindowsFeature`、角色 cmdlet、事件读取与命令示例需按实际安装角色检查。Server Core 结果不能套用 Desktop Experience 的 GUI 诊断步骤。
- **当前测试资产**：只有 Windows 10 Enterprise LTSC 2019 隔离 VM；没有 Windows Server 2022/2025 VM，也没有 Windows 11 镜像。Server 动态测试待后续独立环境与授权；静态实现不代表动态验收。
- **后续测试拓扑建议**：两台 DC（AD DS + DNS，含复制与 FSMO 分布）、两台 DHCP（Failover）、一台或多台成员服务器（IIS、RDS 角色）；每种故障注入使用独立快照（如 `pre-win-server-triage-01` 至 `-12`）并在结束恢复。
- **不做**：不把 Windows 10 桌面或单机服务测试结果宣称为 Server 角色覆盖；不远程扫描整个域或网段；不把运行中服务当成角色端到端健康。

---

## 11. 与其他技能的衔接

- `ops-win-host-triage`：通用 14 维主机事实；本技能复用其基线和平台信息，专门做角色层诊断。
- `ops-win-quick-triage`：只读快速巡检的主机初步事实；本技能的角色细节诊断不替代它。
- `ops-win-service-manager`：角色服务的服务/驱动生命周期，恢复策略、服务账号与 SCM 层面；本技能不重复其服务排障正文。
- `ops-win-security-audit`：安全基线、域/AD 安全、证书/身份保护边界；本技能只读取角色元数据，不替代安全审计。
- `ops-win-share-acl`：共享可达性、ACL、SYSVOL/NETLOGON 之外的文件共享；本技能只读取角色相关的 SMB 共享元数据。
- `ops-win-update-rescue`：更新失败与回滚、重启恢复；本技能把角色异常与更新事件的时间线关联后分流。
- `ops-win-process-manager`：进程/服务生命周期、句柄、崩溃；本技能只用其证据判断 IIS/RDS/角色服务进程。
- `ops-win-scheduler`：计划任务/系统定时任务；本技能只将角色维护任务线索交给它。
- `ops-win-storage-manager`：磁盘、卷、文件系统、Storage Spaces；本技能在角色依赖到存储层时转交，不重复块设备诊断。
- `ops-win-backup-recovery`：后续规划的备份/恢复专项；当前未实现，本技能只给备份风险和恢复前核验提示。
- `ops-linux-container-triage`：Linux 容器排障，阶段 4 首个 Linux 技能；不与 Windows Server 角色诊断互推。
- `ops-bug-triage`：分流入口；已补充 Windows Server 角色排障路由。
- `ops-change-safety`：三道闸门、变更单、回滚模板与复验。
- `ops-incident-report`、`ops-tool-selfcheck`：报告格式与工具自检。

---

## 12. 测试摘要与引用

### 12.1 引用与静态状态

- 测试矩阵：`docs/win-server-triage-test-matrix.md`（8 节结构、T01–T12、静态实现；动态测试尚未执行，未填 PASS）。
- 本技能静态实现状态：**静态实现完成，动态测试尚未执行，未填 PASS**；Windows Server 2022/2025 为静态基线，Server Core/Desktop Experience 已分别标注；当前无 Windows Server VM，也没有 Windows 11 镜像。
- 测试用例 T01 基线与预算；T02 角色/版本/权限；T03 AD DS 单 DC；T04 AD DS 复制异常；T05 DNS Server；T06 DHCP；T07 Group Policy；T08 IIS；T09 RDS；T10 跨角色拓扑；T11 规模/超时/脱敏；T12 风险/门禁/恢复。
- 测试快照建议：`pre-win-server-triage-01` 至 `pre-win-server-triage-12`；每个故障注入使用独立快照并在结束后恢复。当前没有 Server VM，T01–T12 动态状态全部“未执行”。

### 12.2 最小证据包

- 平台/版本/Build/权限/Server Core 特征/时区/角色 cmdlet 可用性（脱敏）；
- 安装角色列表、运行角色/服务、域/森林/站点/DC 摘要、管理面监听摘要；
- 各角色分支的只读 cmdlet 结果摘要、事件时间窗/数量、仅必要的客户端只读结果；
- 交叉验证、8 状态分组、未检查/无权限/工具缺失、平台边界与报告/证据路径；
- 每个异常的时间、对象、错误码、影响范围与所缺证据；不包含凭据、私钥或 NTDS 原始内容。

### 12.3 变更前最小检查表

- [ ] 目标对象唯一标识与别名、当前状态、角色与主备/复制关系；
- [ ] L0–L4 等级、影响范围、停机/复制/安全风险与维护窗口；
- [ ] 角色原生备份或 AD 系统状态备份、哈希、保存位置与恢复方式；
- [ ] L3/L4 外部数据备份与可恢复性；L4 可验证快照/角色备份、带外控制台与延时回滚；
- [ ] 三道闸门与人工最后授权；停止条件、复验标准与观察窗口；
- [ ] 测试 VM 的 `pre-win-server-triage` 快照与清理计划（仅后续动态阶段）。

### 12.4 附：只读取证命令速查

```powershell
# G0
$PSVersionTable | Select-Object PSVersion, Edition, OS
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, ProductType
Get-Command Get-ADDomain,Get-DnsServerZone,Get-DhcpServerv4Scope,Get-GPO,Get-Website,Get-RDSessionCollection -ErrorAction SilentlyContinue
Get-WindowsFeature AD-Domain-Services,DNS,DHCP,Web-Server,RDS-RD-Server,RDS-Connection-Broker,RDS-Gateway,RDS-Licensing,RDS-Web-Access -ErrorAction SilentlyContinue

# G1
Get-ADForest | Select-Object Name, ForestMode, RootDomain, SchemaMaster, DomainNamingMaster
Get-ADDomain | Select-Object Name, DNSRoot, DomainMode, PDCEmulator, RIDMaster, InfrastructureMaster
Get-ADDomainController -Filter * -ErrorAction SilentlyContinue | Select-Object -First 50 Name, Site, IsGlobalCatalog, IsReadOnly

# G2（只读示例；dcdiag 不使用 /fix，repadmin 不使用 /syncall）
dcdiag /test:connectivity /test:advertising /test:replications /test:fsmocheck /test:VerifyReferences
repadmin /showrepl /csv
repadmin /replsummary /bysrc /bydst
Get-WinEvent -FilterHashtable @{ LogName='Directory Service'; StartTime=(Get-Date).AddDays(-7); Level=1,2,3 } -MaxEvents 20 -ErrorAction SilentlyContinue

# G3
Get-DnsServerZone -ErrorAction SilentlyContinue | Select-Object ZoneName, ZoneType, IsDsIntegrated, DynamicUpdate
Get-DnsServerForwarder -ErrorAction SilentlyContinue | Select-Object IPAddress, EnableReordering
Get-DnsServerResourceRecord -ZoneName $env:USERDNSDOMAIN -ErrorAction SilentlyContinue | Select-Object -First 20 HostName, RecordType

# G4
Get-DhcpServerv4Scope -ErrorAction SilentlyContinue | Select-Object -First 50 ScopeId, Name, StartRange, EndRange, State
Get-DhcpServerv4Failover -ErrorAction SilentlyContinue | Select-Object Name, ServerName, PartnerServerName, Mode, State
Get-DhcpServerInDC -ErrorAction SilentlyContinue | Select-Object IPAddress, DnsName

# G5
Get-GPO -All -ErrorAction SilentlyContinue | Sort-Object ModificationTime -Descending | Select-Object -First 20 DisplayName, Id, GpoStatus, ModificationTime
gpresult /r

# G6
Get-Website -ErrorAction SilentlyContinue | Select-Object -First 50 Name, State, ApplicationPool, Bindings
Get-ChildItem IIS:\AppPools -ErrorAction SilentlyContinue | Select-Object -First 50 Name, State
Get-WebBinding -ErrorAction SilentlyContinue | Select-Object protocol, bindingInformation, certificateHash

# G7（把 <broker-fqdn> 替换为授权 Broker，并在报告脱敏）
# Get-RDServer -ConnectionBroker <broker-fqdn>
# Get-RDSessionCollection -ConnectionBroker <broker-fqdn>
# Get-RDConnectionBrokerHighAvailability -ConnectionBroker <broker-fqdn>
```

> 示例中的 cmdlet/字段随 Server 版本、已安装角色和 RSAT 模块变化；缺失按 `工具缺失`/`不适用` 记录。Server Core 与 Desktop Experience 结果不可直接互推；当前没有 Server VM，动态测试未执行。

---

## 附录 A：角色故障分层速查

| 症状 | 先看 | 再看 | 不应直接做 |
|---|---|---|---|
| 域登录/认证异常 | G2 AD DS（NTDS、复制、FSMO、时间） | G1 域/站点、DNS、客户端时间与事件 | 重启 DC、强制同步、重置账号 |
| 域内解析失败 | G3 DNS（区域/转发器/动态更新/记录） | G2 AD DS、客户端 hosts/备用 DNS | 清空缓存、改转发器、删除记录 |
| DHCP 地址分配异常 | G4 作用域/统计/授权/Failover | G1 主备、事件、选项摘要 | 删除租约、重建作用域、重授权 |
| 组策略未生效 | G5 GPO 链接/应用/SYSVOL | G1 拓扑、gpresult/事件 | 强制刷新、删链接、改域级安全筛选 |
| IIS 站点不可用 | G6 站点/应用池/绑定/证书 | 事件、日志尾部、后端依赖 | iisreset、回收应用池、改绑定/证书 |
| RDS 登录/会话失败 | G7 会话主机/Broker/Gateway/授权 | 证书、事件、登录入口 | 重启 Broker/Gateway、重建集合、改授权 |
| 角色服务报警 | 角色服务状态 + 角色事件 | 拓扑、时间、依赖 | 重启关键角色服务或整机 |
| 证据不足/权限受限 | 8 状态与未检查清单 | 补证命令、权限与预算 | 把无权限/工具缺失判为正常或不存在 |

---

## 附录 B：范围边界与不做的事

- 不读取凭据、私钥、Kerberos 票据、LSASS/SAM/SECURITY/NTDS 原始内容、GPO 脚本正文、全量 DNS 区/租约导出。
- 不远程扫描网络、不批量枚举域/站点/主机、不执行跨主机远程变更；所有写操作仅以 L1–L4 提案形式在授权窗口执行。
- 不覆盖 Windows 10/11 桌面、Windows Server 2016/2019 完整基线、Kubernetes/k3s、Linux 容器、Exchange、SQL Server 或第三方云角色。
- 当前没有 Windows Server 2022/2025 VM；静态实现、测试矩阵和示例命令不代表动态验收。不得用 Windows 10 桌面测试结果外推 Server。
- 所有 L2–L4 动作都必须经过第 5 节三道闸门；高危变更必须有带外控制台、可验证快照/角色备份与延时回滚。

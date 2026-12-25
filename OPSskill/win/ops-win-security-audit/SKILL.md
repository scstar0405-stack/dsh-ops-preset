---
name: ops-win-security-audit
description: "Windows 安全审计（Windows 10/11 桌面版，PowerShell 5.1 基线）：按 G0–G8 做本机安全态势 L0 只读取证——本地账户/组/UAC/密码策略、Defender/ASR/CFA/排除项、防火墙与本地监听暴露面、BitLocker/TPM/Secure Boot/Device Guard、审计策略与事件日志可见性、补丁/待重启摘要、SMB/RDP/WinRM/SSH 远程管理面及交叉验证；总预算 90 秒、顶层探针 ≤60、输出截断、8 个统一状态与 <redacted> 脱敏。加载仅授权 L0；任何安全配置改动按 L0–L4 定级并走三道闸门，高危变更需带外控制台、可验证快照和延时回滚。仅在用户点名 Windows安全审计.skill / WindowsSecurityAudit.skill / ops-win-security-audit，或明确要求本机安全检查、安全基线、暴露面、账户与防火墙审计、Defender 审计、日志审计时加载正文。Windows Server 2022/2025 未覆盖；当前没有 Windows 11 镜像可用于动态测试。"
---

# Windows 安全审计（ops-win-security-audit）

## 这是什么

这是一份 **Windows 10/11 桌面本机安全态势的 L0 只读取证与分级整改分流技能**。它回答四个问题：这台机器目前有哪些可复核的安全配置与暴露面；哪些证据支持风险判断；哪些只是单点线索或未覆盖项；下一步是补 L0 证据，还是形成带备份、回滚和复验的 L1–L4 变更提案。

它**只审计本机**，不远程扫描网段、不端口探测外部主机、不做漏洞利用/口令破解、不读取凭据库或恢复密钥、不查询 AD/Entra、不连接第三方 EDR 管理台，也不做全量合规认证。Windows Server 2022/2025 不在承诺范围；遇到 Server 写 `未覆盖(reason=server_not_covered)`，不得把桌面结论外推到 Server。

- **加载即授权 L0**：只读查询、有限读取、统计、脱敏、受控证据保存与报告；不需要先问「可以开始吗」。但只读不等于授权修复。
- **结论先行**：第一段写方向、已验证证据、未验证项和下一步；命令、原始输出和长证据放后面。
- **证据带状态**：每个组和关键子项使用 8 个统一状态；空结果、读受限、工具缺失、超时分别标记。
- **先取证再判断**：单点配置不是整机安全结论；把账户、UAC、防火墙、监听、远程入口、日志与补丁交叉起来看。
- **只读阶段保持现场原样**：不启动/停止服务，不修改注册表、账户、权限、防火墙、Defender、审计策略、BitLocker、TPM、Secure Boot 或更新配置；不安装/卸载软件，不执行修复。
- **加载范围**：仅在用户点名 `Windows安全审计.skill` / `WindowsSecurityAudit.skill` / `ops-win-security-audit`，或明确要求本机安全检查、安全基线、暴露面、账户与防火墙审计、Defender 审计、日志审计时加载。常规性能、网络、更新、服务排障走各自技能；与安全审计题面同时出现时，先给安全审计取证入口，再按需衔接到专项技能。
- **报告与证据**：报告命名 `win_security_audit-<TAG>-<YYYY-MM-DD>.md`；受控证据目录为 `%ProgramData%\ops-win-security-audit\evidence\<UTC>-<ID>\`；备份目录为 `%ProgramData%\ops-win-security-audit\backups\<UTC>-<ID>\`。报告与聊天只保留最小必要证据；原始证据不进入仓库、公开报告或聊天正文。`<TAG>` 推荐 `WIN` 或非敏感主机标签，不得使用用户名、完整主机名或真实邮箱。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–I>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证、分流到专项技能或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 账户/权限风险** | 高权限账户、管理员组、UAC 或密码/锁定策略超出预期 | G1 账户/组/UAC/策略 × G7 远程入口 × G5 登录审计 | 先给账户与登录暴露面证据；必要时交 `ops-change-safety` 做变更提案 |
| **B. 杀软/攻击面风险** | Defender 未启用或状态异常、签名陈旧、ASR/CFA 防护弱、排除项覆盖过宽或来源不清 | G2 Defender/ASR/CFA/排除项 × 第三方杀软注册 × G5 事件 | 核验保护层与排除项范围；处置按 L3/L4，先给提案 |
| **C. 防火墙/本地暴露面风险** | profile 关闭或默认放行异常，入站规则与大量监听共同构成高价值暴露面 | G3 profile/规则/监听 × G7 服务与共享 | 关联端口、绑定地址和服务；不得只凭局域监听断言外网可达 |
| **D. 远程管理面风险** | RDP、WinRM、SMB、SSH、共享或远程管理服务存在超出预期的入口 | G7 服务/注册表/共享 × G3 监听与防火墙 | 逐入口核验 NLA、签名/加密、监听绑定与来源限制；任何变更先做带外保护 |
| **E. 加密/启动安全风险** | BitLocker 保护器/恢复密钥托管、TPM、Secure Boot、Device Guard/HVCI 状态不清或风险高 | G4 卷保护器/TPM/Secure Boot/VBS | 保护器类型与恢复密钥托管分开；不输出密钥材料；处置仅作为 L4 提案 |
| **F. 审计可见性风险** | 审计策略未配置、日志通道停用/过小、PowerShell 日志缺失，导致事件证据不可见 | G5 审计策略/日志通道/服务/日志策略 | 先区分“没配置”“没生成”“没权限”；补齐属 L2/L3 |
| **G. 补丁/更新基线风险** | 热修复可见覆盖有限、最近补丁时间线异常、更新服务或待重启状态异常 | G6 热修复/更新服务/待重启多源 | 真实更新故障交 `ops-win-update-rescue`；本技能只取摘要，不安装/卸载补丁 |
| **H. 未见已知高风险，但证据有限** | 已完成的关键组未发现明显偏离，但仍有未检查或不确定项 | 全部关键组状态、失败原因和关键交叉证据 | 明写“已检查范围”；把未检查项和限制列出，勿据此宣称整机绝对安全 |
| **I. 证据不足/未定因** | 关键组读受限、工具缺失、超时、证据互相矛盾、用户范围不清 | 状态表显示无权限、工具缺失、超时或部分完成、未检查或不确定 | 给补证命令与盲区；保持 `不确定`，不凭单项猜事件 |

**分流顺序**：

1. 确认用户要的是**本机安全审计**，还是网络断连、更新失败、服务故障、性能、新机验机、可疑广告软件等专项；专项优先交对应技能，本技能只保留安全态势入口与交叉摘要。
2. 先跑 G0 确定 OS、权限、工具、时区和范围；G0 失败或为 Server 时，先写清盲区/未覆盖，再决定哪些兼容探针值得继续。
3. 账户/权限、杀软/攻击面、暴露面、远程入口、加密、日志可见性、补丁摘要这几组中，优先保证能改变风险判断的组完整；预算不足时写明 `超时或部分完成`，不要用推测补齐。
4. 结论分为“已验证证据”“线索/待核验”“未检查/不确定”，不要把线索写成根因，也不要把一项配置写成整机结论。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 L0 只读边界与白名单

**默认允许的 L0**：

- `Get-*`、`Get-CimInstance`、`Get-LocalUser`、`Get-LocalGroupMember`、`Get-MpComputerStatus`、`Get-MpPreference`、`Get-BitLockerVolume`、`Get-Tpm`、`Get-NetFirewall*`、`Get-NetTCPConnection`、`Get-NetUDPEndpoint`、`Get-SmbShare`、`Get-SmbSession`、`Get-SmbServerConfiguration`、`Get-WinEvent`、`Get-HotFix`、`Get-Service` 等只读查询。
- `whoami /groups`、`net accounts`、`auditpol /get`、`wevtutil gl`、`netsh advfirewall show`、`winrm enumerate winrm/config/Listener`、注册表 `Get-ItemProperty` 等只读查询。
- 创建受控证据目录、保存脱敏输出、生成报告和记录 SHA256（这些是报告产出，不是系统配置修改）。

**不得在 L0 中做**：

- 任何写系统配置的命令：`Set-Service`、`Start-Service`、`Stop-Service`、`Restart-Service`、`Set-ItemProperty`、`reg add/delete/import`、`Set-LocalUser`、`Set-NetFirewallRule`、`New/Remove-NetFirewallRule`、`Set-MpPreference`、`Add-MpPreference`、`Disable-BitLocker`、`Enable-BitLocker`、`Clear-Tpm`、`auditpol /set`、`auditpol /clear`、`auditpol /backup`、`secedit /configure`、`netsh advfirewall reset/import`、`gpupdate /force`。
- 修复或破坏证据的命令：`DISM /RestoreHealth`、`sfc /scannow`、`Clear-WinEvent`、`wevtutil cl`、`vssadmin delete`、关闭 Defender/防火墙、开启 SMBv1、关闭 NLA/UAC、清除/停用 BitLocker 或 TPM。
- **伪只读**：无界 `Get-ChildItem -Recurse C:\`、无 `-MaxEvents` 或大时间窗的事件全表、无上限递归、网段扫描、外部端口探测、持续采样、读取 SAM/SECURITY/LSA 秘密/DPAPI/凭据库。它们耗预算、扩大爆炸半径，不属于本技能 L0。
- `secedit /export`、`auditpol /backup /file=...`、`gpresult /h` 等会写证据文件的动作归 **L1 受控导出**，不纳入 L0；只有进入第 5 节流程并确认受控目录后才做。

### 2.2 8 个统一状态与汇总优先级

| 状态 | 含义 | 本技能示例 |
|---|---|---|
| **正常** | 命令真实执行、输出完整且值符合预期 | G3 所有 profile 均为启用且默认入站为阻止，证据完整 |
| **异常** | 真实结果证明了偏离安全基线的事实 | Defender 实时保护关闭且没有接管证据；防火墙 profile 关闭；管理员组存在未知高权限账户 |
| **不确定** | 有线索但缺少关键交叉证据，或证据互相矛盾 | 检测到第三方杀软注册，但模块状态和事件均读不到 |
| **未检查** | 未执行、预算耗尽、探针上限或范围外，且没有取得结果 | 剩余预算不足 8 秒导致 G6 未运行；`未检查(reason=probe-cap)` |
| **无权限** | 工具存在但当前令牌读取受限 | 标准用户读取 Security 日志被拒；管理员查询被 ACL 阻断 |
| **不适用** | 功能在当前平台/启动/设备上不存在，且有明确依据 | Legacy BIOS 下 Secure Boot 查询；无 TPM 的虚拟机 |
| **工具缺失** | 所需的命令/模块/提供程序/日志通道不存在 | `Get-MpComputerStatus` 模块缺失；Defender 日志通道不存在 |
| **超时或部分完成** | 预算/超时/截断导致只取得部分结果，或组内子项部分失败 | 监听聚合超过 60 条；事件查询达到 `MaxEvents 30`；命令墙钟超时 |

**汇总优先级**：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常**。`不适用` 只在全部关键子项均不适用且理由明确时作为组状态，否则保留在明细。先区分“是否存在、是否配置、是否适用”，再判断故障；空结果、权限错误、工具错误与超时不得混写。

### 2.3 预算与探针

| 组 | 主题 | 预算 | 顶层探针 |
|---|---|---:|---:|
| G0 | 环境、范围、权限、工具、时区 | 4 秒 | 4 |
| G1 | 本地账户、组、UAC、密码与登录策略 | 12 秒 | 9 |
| G2 | Defender、第三方杀毒、ASR、CFA、排除项 | 10 秒 | 7 |
| G3 | 防火墙、TCP/UDP 监听与本地暴露面 | 12 秒 | 8 |
| G4 | BitLocker、TPM、Secure Boot、Device Guard/HVCI | 10 秒 | 6 |
| G5 | 审计策略、事件日志、PowerShell 日志可见性 | 12 秒 | 8 |
| G6 | 补丁、更新基线与待重启摘要 | 8 秒 | 6 |
| G7 | SMB/RDP/WinRM/SSH 远程管理与共享摘要 | 13 秒 | 8 |
| G8 | 交叉验证与汇总 | 9 秒 | 4 |
| **合计** | | **90 秒** | **60** |

- 每个顶层探针是一次统一的只读查询或有界外部命令；循环只处理有限对象。单个外部命令的墙钟上限取“组剩余预算”和 6 秒中的较小值；组剩余不足 4 秒时停止启动新探针，标记为 `未检查(reason=budget<8s)` 或更具体的组耗尽原因。
- 整轮剩余不足 **8 秒** 时停止启动新组；达到 **60 个顶层探针** 后停止追加探针，剩余组/子项写 `未检查(reason=probe-cap)` 或 `未检查(reason=budget<8s)`。
- 每个探针记录：组/子项、实际耗时、探针计数、退出码/`$LASTEXITCODE`、stdout/stderr 截断、状态、关键字段或失败原因；不要只保留最后的汇总。
- 只读查询优先 `Get-*`；外部工具必须设置墙钟上限并检查退出码。异常捕获后记录错误类型，再继续不依赖该结果的后续探针；不要用 `-ErrorAction SilentlyContinue` 隐藏掉权限与模块错误。

### 2.4 输出截断、采集窗口与上限

- 单命令 stdout **64 KiB 或 120 行**（先到即截断），stderr **16 KiB 或 40 行**；单组原样输出 **256 KiB**；原始证据总量 **1 MiB**；最终报告 **32 KiB 或 300 行**。
- 默认事件窗口 **24 小时**，单次查询 **最多 30 条**；经明确说明可扩到 **7 天**，仍须 `MaxEvents` 与截断标记。不要把时间窗口无限放大。
- 对象上限：本地账户 50、Administrators 成员 50、入站规则 40、TCP 监听 60、UDP 端点 40、威胁记录 20、热修复 20、SMB 共享 30、SMB 会话 20、WinRM listener 10、日志尾部 500 行或 256 KiB。实现与测试需保持这些常量一致；超过任一项写 `超时或部分完成` 或 `部分完成(reason=limit)`，保留头部/尾部和关键行索引。
- 截断标记格式建议：`[truncated: stdout bytes=65536 limit=64KiB; lines=120]`；时间截断写 `[timeout: 6000ms]`。不要用“输出少”推断“对象少”。
- 每个查询均须有界；达到上限后不重复使用不同窗口反复刷同一结论。

### 2.5 脱敏与证据边界

- 一律以 `<redacted>` 替换：口令/口令哈希、令牌、票据、私钥、API key、BitLocker 恢复密码/数字保护器、TPM owner auth、事件消息中的认证参数、完整 UPN/邮箱、用户主目录与包含用户名的路径段。
- 账号名、组名、SID、服务名和策略名是必要的修复标识，可按最小必要保留；外部 IP、域名、完整 URL、共享路径中的用户段按脱敏规则处理。报告中默认以 `<TAG>` 代替真实主机名；本地端口/绑定地址只保留判定所需最小信息。
- 原始证据只在 `%ProgramData%\ops-win-security-audit\evidence\<UTC>-<ID>\`，目录 ACL 限必要身份；记录文件哈希与创建时刻；报告与聊天只引用脱敏摘要和证据索引。
- 不读取 SAM/SECURITY/LSA secret/DPAPI/凭据库；`Get-BitLockerVolume` 不读取或打印 `RecoveryPassword`/`NumericalPassword`；`Get-Tpm` 不读取或打印 owner auth。
- 报告默认 UTF-8 可读文本，标明采集时刻与时区。

---

## 3. G0–G8 只读取证组

> 下面的代码是命令形状与字段约束，便于复制、裁剪和有界执行；每次执行都要套统一 runner 的预算、探针计数、截断、退出码与状态处理。命令在 PowerShell 5.1 上运行，涉及缺失命令/模块时按 8 状态归类，不要硬编码假定模块存在。

### 3.1 G0 环境、范围、权限、工具、时区（4 秒 / 4 探针）

**目标**：确认桌面/Server、权限、工具可用性、时区，给后续所有组定范围。

```powershell
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop |
  Select-Object Caption, Version, BuildNumber, OSArchitecture, ProductType
$os
$PSVersionTable.PSVersion.ToString()
Get-Date -Format o
(Get-TimeZone).Id
whoami /groups | Select-String 'S-1-5-32-544'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
  [Security.Principal.WindowsBuiltInRole]::Administrator)
$tools = 'Get-LocalUser','Get-LocalGroupMember','Get-NetFirewallProfile','Get-NetTCPConnection',
  'Get-NetUDPEndpoint','Get-MpComputerStatus','Get-MpPreference','Get-BitLockerVolume',
  'Get-Tpm','Get-WinEvent','Get-SmbServerConfiguration','Get-HotFix'
$tools | ForEach-Object {
  [pscustomobject]@{ Name = $_; Available = [bool](Get-Command $_ -ErrorAction SilentlyContinue) }
}
[pscustomobject]@{
  auditpol = [bool](Get-Command auditpol.exe -ErrorAction SilentlyContinue)
  wevtutil = [bool](Get-Command wevtutil.exe -ErrorAction SilentlyContinue)
  netsh = [bool](Get-Command netsh.exe -ErrorAction SilentlyContinue)
  winrm = [bool](Get-Command winrm.exe -ErrorAction SilentlyContinue)
}
```

- `ProductType=1` 为工作站，其他值按 Server 处理：报告 `未覆盖(reason=server_not_covered)`，可保留最小桌面兼容探查并标注差异。
- 当前不是管理员时，不自动提权；G1/G5/G7 的受限查询保持 `无权限`。
- 若 OS 为 Windows 11 但当前没有测试镜像，仅在报告写“未实测”；不要冒称已验证。Server 2022/2025 写明未覆盖。

### 3.2 G1 本地账户、组、UAC、密码与登录策略（12 秒 / 9 探针）

**目标**：识别高权限账户、UAC 削弱、密码/锁定策略异常，并保留范围。

```powershell
Get-LocalUser -ErrorAction Stop |
  Select-Object -First 50 Name, Enabled, PasswordRequired, PasswordLastSet, Description

$adminsSid = 'S-1-5-32-544'
Get-LocalGroupMember -SID $adminsSid -ErrorAction Stop |
  Select-Object -First 50 Name, ObjectClass, PrincipalSource, SID

net accounts
$uac = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction Stop
$uac | Select-Object EnableLUA, ConsentPromptBehaviorAdmin, PromptOnSecureDesktop,
  FilterAdministratorToken, LocalAccountTokenFilterPolicy
$lsa = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -ErrorAction Stop
$lsa | Select-Object NoLmHash, LmCompatibilityLevel, RestrictAnonymous, RestrictAnonymousSAM
```

- 账号/成员均限制在 50 条内；区分本地用户、域账户、未解析 SID、`PrincipalSource`。域/Entra/gMSA 不在本机 API 覆盖范围内，写清盲区。
- `EnableLUA=1` 只证明一个值，必须与 `ConsentPromptBehaviorAdmin`、`PromptOnSecureDesktop`、`FilterAdministratorToken`、`LocalAccountTokenFilterPolicy` 联合解释。
- `net accounts` 的输出受语言、管理员权限和域/本地策略来源影响；不可把单条输出当成域策略真相。
- `Get-LocalUser` 不读取口令；不尝试登录、不读取凭据库。`secedit /export` 是 L1 受控导出，不属于本组 L0。

### 3.3 G2 Defender、第三方杀软、ASR、CFA、排除项（10 秒 / 7 探针）

**目标**：确定实际运行的杀毒层、实时保护、签名、攻击面规则与排除项范围。

```powershell
Get-MpComputerStatus -ErrorAction Stop |
  Select-Object AMServiceEnabled, AntivirusEnabled, RealTimeProtectionEnabled,
    AntispywareEnabled, BehaviorMonitorEnabled, IoavProtectionEnabled, NISEnabled,
    AntivirusSignatureVersion, AntivirusSignatureLastUpdated, AntivirusSignatureAge,
    TamperProtectionSource

$mp = Get-MpPreference -ErrorAction Stop
[pscustomobject]@{
  PUAProtection = $mp.PUAProtection
  EnableControlledFolderAccess = $mp.EnableControlledFolderAccess
  ASRIds = @($mp.AttackSurfaceReductionRules_Ids)
  ASRActions = @($mp.AttackSurfaceReductionRules_Actions)
  ExclusionPathCount = @($mp.ExclusionPath).Count
  ExclusionProcessCount = @($mp.ExclusionProcess).Count
  ExclusionExtensionCount = @($mp.ExclusionExtension).Count
}

Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue |
  Select-Object displayName, productState, timestamp
Get-CimInstance -Namespace root/SecurityCenter2 -ClassName FirewallProduct -ErrorAction SilentlyContinue |
  Select-Object displayName, productState, timestamp

Get-MpThreatDetection -ErrorAction SilentlyContinue |
  Sort-Object InitialDetectionTime -Descending | Select-Object -First 20 |
  Select-Object ThreatID, InitialDetectionTime, LastThreatStatusChangeTime, ThreatStatusErrorCode
```

- `Get-MpPreference` 排除路径与进程只输出数量、范围类别和脱敏摘要；完整原值如需保留，只进入受控证据目录，不进入报告或聊天。ASR 规则按 ID/动作解释，规则列表为空不等于防护一定不存在，也不等于已生效。
- `root/SecurityCenter2` 可显示第三方 AV/防火墙注册状态；这只是注册信息，不足以替代第三方管理台或 EDR 状态核验。第三方 EDR/管理台未纳入范围。
- Defender 事件（若日志存在且可读）：`Microsoft-Windows-Windows Defender/Operational`，最近 24 小时，`-MaxEvents 30`；空结果与权限/通道缺失分开写。
- Tamper Protection 或模块缺失时，不尝试绕过；按 `工具缺失`/`无权限`/`不确定` 报告。

### 3.4 G3 防火墙、TCP/UDP 监听与本地暴露面（12 秒 / 8 探针）

**目标**：把 profile 状态、入站规则、TCP/UDP 监听与远程管理面关联；只做本机查询。

```powershell
Get-NetFirewallProfile -ErrorAction Stop |
  Select-Object Name, Enabled, DefaultInboundAction, DefaultOutboundAction

Get-NetFirewallRule -Direction Inbound -Enabled True -Action Allow -ErrorAction Stop |
  Select-Object -First 40 DisplayName, Profile, Direction, Action |
  ForEach-Object {
    $p = $_ | Get-NetFirewallPortFilter -ErrorAction SilentlyContinue
    $a = $_ | Get-NetFirewallAddressFilter -ErrorAction SilentlyContinue
    [pscustomobject]@{
      DisplayName = $_.DisplayName; Profile = $_.Profile
      LocalPort = @($p.LocalPort) -join ','; RemoteAddress = @($a.RemoteAddress) -join ','
    }
  }

Get-NetTCPConnection -State Listen -ErrorAction Stop |
  Select-Object -First 60 LocalAddress, LocalPort, OwningProcess
Get-NetUDPEndpoint -ErrorAction Stop |
  Select-Object -First 40 LocalAddress, LocalPort, OwningProcess

netsh advfirewall show allprofiles
```

- 重点端口：139/445/3389/5985/5986/22（以及 135、593、5986 等远程管理相关端口）；只看监听并不等于“外网可达”。报告必须写“本机监听 + 本机 firewall profile/规则”，NAT、路由器、云安全组、VPN 和上游 ACL 未验证。
- `0.0.0.0`/`::` 与仅 loopback 绑定要区分；TCP 与 UDP 都要看，端口 0/动态端口单独标注。
- 入站规则仅取前 40 条进行有限解析；若关键规则不在样本内，写 `超时或部分完成/部分完成(reason=limit)`，不要打印全表。
- 不创建/修改防火墙规则；不执行 `netsh advfirewall reset`、全局放行或端口扫描。

### 3.5 G4 BitLocker、TPM、Secure Boot、Device Guard/HVCI（10 秒 / 6 探针）

**目标**：区分“卷加密”“保护器”“恢复密钥托管”“启动安全”“虚拟化安全”等不同层面。

```powershell
Get-BitLockerVolume -ErrorAction Stop |
  Select-Object -First 20 MountPoint, VolumeStatus, ProtectionStatus,
    EncryptionPercentage, EncryptionMethod, AutoUnlockEnabled

# 只取保护器类型/数量，不读取或打印恢复密码/数字保护器
Get-BitLockerVolume -ErrorAction SilentlyContinue | ForEach-Object {
  [pscustomobject]@{
    MountPoint = $_.MountPoint
    ProtectorTypes = (@($_.KeyProtector | ForEach-Object KeyProtectorType) | Sort-Object -Unique) -join ','
    ProtectorCount = @($_.KeyProtector).Count
  }
}

Get-Tpm -ErrorAction Stop |
  Select-Object TpmPresent, TpmReady, TpmEnabled, TpmActivated, ManufacturerVersion
try { Confirm-SecureBootUEFI } catch { "SecureBoot: $($_.Exception.Message)" }
Get-CimInstance -Namespace root/Microsoft/Windows/DeviceGuard -ClassName Win32_DeviceGuard -ErrorAction Stop |
  Select-Object VirtualizationBasedSecurityStatus, SecurityServicesRunning, SecurityServicesConfigured
```

- `Confirm-SecureBootUEFI` 异常时结合固件类型/平台判断是 `不适用`、`工具缺失` 还是 `不确定`，不直接写成“Secure Boot 关闭”。
- `EncryptionPercentage=100` 不等于受保护；还须看 `ProtectionStatus`、保护器类型、TPM-only 是否有恢复密钥托管以及挂起状态。不读取、不导出、不打印恢复密钥或 TPM owner auth。
- 不执行 `manage-bde -off`、`Disable-BitLocker`、`Clear-Tpm`、改 Secure Boot/DB/DBX 或启用/关闭 HVCI；这些仅作为 L4 提案。

### 3.6 G5 审计策略、事件日志、PowerShell 日志可见性（12 秒 / 8 探针）

**目标**：判断“策略是否配置”与“日志是否实际可用”两件事。

```powershell
auditpol /get /category:*
wevtutil gl Security
wevtutil gl System
wevtutil gl Application
Get-WinEvent -ListLog Security, System, Application,
  'Windows PowerShell', 'Microsoft-Windows-PowerShell/Operational' -ErrorAction SilentlyContinue |
  Select-Object LogName, IsEnabled, RecordCount, FileSize, MaximumSizeInBytes, LogMode

Get-Service EventLog -ErrorAction Stop | Select-Object Name, Status, StartType

$pslog = @(
  'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging',
  'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging',
  'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\Transcription'
)
foreach ($k in $pslog) {
  if (Test-Path $k) { Get-ItemProperty $k -ErrorAction SilentlyContinue | Select-Object PSPath, EnableScriptBlockLogging, EnableModuleLogging, EnableTranscripting }
}
$since = (Get-Date).AddHours(-24)
Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 1102, 4719; StartTime = $since } -MaxEvents 20 -ErrorAction SilentlyContinue
```

- `auditpol /get` 输出按行数/字节截断并保留关键子类别；不同语言 Windows 的子类别名称可能本地化，报告用可核对的原值/ID。
- `wevtutil gl` 与 `Get-WinEvent -ListLog` 是通道配置证据；`Get-WinEvent` 事件查询是“实际可见性”证据；两者分开。
- 默认事件窗口 24 小时、最多 30 条；日志空、通道禁用、权限不足、被清空、轮转/覆盖是不同状态。`auditpol` 或日志通道查询失败时，不自动关闭审计或改容量。

### 3.7 G6 补丁、更新基线与待重启摘要（8 秒 / 6 探针）

**目标**：摘要补丁时间线和待重启多源；真实更新故障交 `ops-win-update-rescue`。

```powershell
Get-HotFix -ErrorAction SilentlyContinue
Get-CimInstance Win32_QuickFixEngineering -ErrorAction SilentlyContinue |
  Select-Object -First 20 HotFixID, InstalledOn, Description
$paths = @(
  'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending',
  'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
)
$paths | ForEach-Object { [pscustomobject]@{ Path = $_; Present = (Test-Path $_) } }
$pfro = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ErrorAction SilentlyContinue).PendingFileRenameOperations
@($pfro | Select-Object -First 10) | ForEach-Object { '<redacted>' }
Get-Service wuauserv, BITS, UsoSvc, TrustedInstaller -ErrorAction SilentlyContinue |
  Select-Object Name, Status, StartType
```

- 把 `Get-HotFix` 的权限或提供程序错误记入状态，不要用静默失败代替 `无权限`/`工具缺失`。

- `Get-HotFix` 并非补丁全貌；缺少某 KB 不可直接推导“未修补”，可能被累积更新/取代。待重启的多源线索分别保留，不合并为一个布尔值。
- `PendingFileRenameOperations` 只取前 10 项并脱敏路径；不打印完整原始列表。
- 不安装/卸载补丁，不 `wusa /uninstall`，不重启、不修改更新策略；更新服务/组件诊断不要在本技能里重复做长查询。

### 3.8 G7 SMB/RDP/WinRM/SSH 远程管理与共享摘要（13 秒 / 8 探针）

**目标**：找出远程管理入口与共享/会话；不建立远程连接。

```powershell
Get-Service TermService, WinRM, sshd, LanmanServer, LanmanWorkstation -ErrorAction SilentlyContinue |
  Select-Object Name, Status, StartType

Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' |
  Select-Object fDenyTSConnections
Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' |
  Select-Object UserAuthentication, SecurityLayer, MinEncryptionLevel, PortNumber

$smb = Get-SmbServerConfiguration -ErrorAction Stop
$smb | Select-Object EnableSMB1Protocol, RequireSecuritySignature, EnableSecuritySignature, EncryptData
Get-SmbShare -ErrorAction SilentlyContinue |
  Select-Object -First 30 Name, Path, Description, ConcurrentUserLimit, EncryptData
Get-SmbSession -ErrorAction SilentlyContinue | Select-Object -First 20 ClientComputerName, ClientUserName

winrm enumerate winrm/config/Listener
Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue |
  Where-Object { $_.LocalPort -in 22, 137, 138, 139, 445, 3389, 5985, 5986 } |
  Select-Object -First 20 LocalAddress, LocalPort, OwningProcess
```

- RDP 关闭不等于没有远程入口；WinRM、SSH、WMI/DCOM、远程注册表、远程协助、SMB 和第三方远控是独立路径。
- SMB 服务端配置与共享列表是不同证据；共享路径中的用户段脱敏；`EnableSMB1Protocol=False` 不等于 SMB 无暴露。
- WinRM listener 最多 10 条；SSH 只查服务、监听和配置存在性，不读取私钥；不主动连接外部主机。
- 只读阶段保持服务启动类型、注册表、共享与防火墙规则原样。

### 3.9 G8 交叉验证与汇总（9 秒 / 4 探针）

**目标**：只做不超过 4 个有界补证，把前面各组整合成方向与下一步。

- 交叉链：
  1. **管理员组 × UAC/密码策略 × 登录审计**：高权限账户与 UAC 缺口是否相互放大。
  2. **防火墙 × 监听 × 服务 × 远程管理配置**：同一端口是否同时有监听、放行规则和服务配置。
  3. **Defender 状态 × 第三方杀软注册 × 排除项 × 事件日志**：保护层是否实际生效，证据是否缺失。
  4. **审计策略 × 日志通道可用性 × 日志清除/审计变更事件**：可见性风险是否被误当成无风险。
  5. **BitLocker 保护状态 × 保护器类型 × TPM/Secure Boot**：加密与恢复能力分层。
  6. **补丁时间 × 待重启多源 × 更新服务**：补丁基线摘要而非完整更新故障诊断。
- 输出：结论方向、每组状态、已验证/不确定/未检查、风险级别（按第 4、5 节）和下一步；关键组无权限/工具缺失/超时/未检查时，结论保持 `不确定`、`部分完成` 或 `未定因`。
- G8 只消费前面取得的有限结果，不再启动大范围采集；补证命令需在报告中列出。

---

## 4. 判定与交叉验证

### 4.1 结论层级

| 层级 | 写法 | 例子 | 禁止替代 |
|---|---|---|---|
| 已验证证据 | 有命令结果、时间/字段、范围清晰 | “G3: Domain/Private/Public 均 Enabled=True，DefaultInboundAction=Block（来源 G3-04）” | 用“应该”“估计”替代已取得结果 |
| 线索 | 有单点证据但缺交叉，不足以定因 | “G7 发现 5985 监听，尚未读取 WinRM listener/相关规则” | 把线索写成“已被入侵/外网可访问” |
| 盲区 | 无权限/工具缺失/超时/未检查 | “G5 Security 日志读取被拒，未能核对 1102” | 把空结果写正常 |
| 结论 | 多条证据在范围内一致，附反例检查 | “在已检查范围内存在高权限远程入口的叠加风险，是否真正可达需外部网络验证” | 外推到未测网络/域/Entra/EDR |

### 4.2 必须交叉的判定链

1. **账户/权限**：本地管理员组成员 × UAC 值 × RDP/WinRM/SSH/SMB 入口 × 登录事件可见性。管理员组多不等于一定有恶意，但高权限与弱 UAC/未知远程入口同时出现时，提出高风险线索并写明未验证项。
2. **防火墙/暴露面**：profile × 入站规则 × TCP/UDP 监听 × 服务 × 远程配置。区分“未监听”“未放行/阻止”“服务未启动”“配置不清”；不要用一个端口或一个 profile 代表全局。
3. **杀软/攻击面**：Defender 状态 × 实时保护 × 签名年龄 × ASR/CFA × 排除项 × 第三方杀软注册 × Defender 事件。空威胁列表不等于安全证明；第三方注册不等于防护一定有效。
4. **审计可见性**：审计策略是否配置 × 日志通道是否启用/有容量 × EventLog 服务 × 访问权限 × 1102/4719 × 日志清空/轮转。0 条事件、权限受阻和日志停用分别报告。
5. **加密/启动**：BitLocker 卷保护状态 × 保护器类型/数量 × 恢复密钥托管位置（无密钥输出）× TPM 状态 × Secure Boot/VBS。TPM 存在不等于 BitLocker 已启用。
6. **补丁/待重启**：热修复列表限制 × 最近 KB/时间 × CBS/WU/PendingFileRenameOperations × 更新服务状态。缺少 KB 不等于未修补；本技能只取摘要，真实更新失败交 `ops-win-update-rescue`。

### 4.3 风险初判（需在变更提案前复核）

- **高关注线索**：管理员组包含未知高权限账户，且 UAC/远程入口/防火墙配置同时支持远程访问；Defender 实时保护关闭且无第三方接管证据；防火墙 profile 关闭或默认入站放行异常；BitLocker 保护器/恢复密钥托管风险高；Security 日志被停用或清空且无可解释变更记录。以上均为需要补证/确认的风险线索，不是入侵定论。
- **中关注线索**：多个高价值端口存在本机监听，且远程入口/规则状态不清；Defender 排除项范围广且来源不明；ASR/CFA 未配置且无明显补偿控制；审计子类别缺口影响关键事件；签名陈旧、热修复时间线混乱或待重启多源不一致。
- **低关注/观察**：单点配置偏离但影响面有限，或已有补偿控制；需要补充基线而非立即改动。
- **正常记录**：关键组完成、证据可复核、符合当前基线，且未检查/不确定项已单独列出。

风险级别不是修复授权；它只用于排序。任何变更进入第 5–7 节，并接受 `ops-change-safety` 更严格约束。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

### 5.1 本技能动作分级

| 级别 | 安全审计中的典型动作 | 要求 |
|---|---|---|
| **L0** | G0–G8 只读查询、有限注册表/日志/配置读取、服务/监听/共享只读、生成报告与脱敏证据 | 默认授权；保持系统配置、服务与访问控制原样 |
| **L1** | 受控证据导出与会产生证据文件的只读动作：`secedit /export`、`auditpol /backup /file=...`、`gpresult /h`、`netsh advfirewall export` 到指定目录 | 过 `ops-change-safety`；固定路径，记录哈希/ACL/清理计划；文件只用于审计证据，不代表配置变更 |
| **L2** | 低影响单对象加固：启用审计子类别、调整单一日志通道容量/保留、启用防火墙日志、可立即回退的单项限制 | 备份/快照 + 三道闸门 + 独立复验；不得影响登录/远程入口或隐藏安全证据 |
| **L3** | 管理员组成员、账户与密码/LSA 策略、UAC、Defender 排除项/ASR/CFA、防火墙规则/profile、RDP/WinRM/SMB/SSH 服务或配置、审计策略停用/改写、更新策略、远程管理服务启动类型 | 精确对象、变更单、快照/备份、回滚、人工最终授权；远程/管理面入口按更严格约束 |
| **L4** | 关闭 Defender 实时保护/杀毒、全局排除、关闭防火墙/全局放行、开启 SMBv1、关闭 NLA/UAC、RDP/WinRM 任意来源、停用审计/清空事件日志、BitLocker 停用/解密/移除保护器、清除 TPM、改 Secure Boot/DB/DBX、启动配置/系统驱动、批量/无界配置变更、没有带外控制的远程安全变更 | 带外控制台 + 已验证快照/恢复点 + 可取消延时回滚 + 用户复述目标与风险 + 现场双确认；默认只生成提案 |

- 与 `ops-change-safety` 的级别冲突时取更严格者；管理员权限或 UAC 通过不替代三道闸门；测试机也要记录风险与恢复点。
- 任何 L1–L4 动作都退出只读取证流程进入变更流程；不得用“只是检查”包装写操作。

### 5.2 三道闸门

1. **核对校验**：重新读取当前账户/组、UAC/策略、Defender/排除项、防火墙、服务状态、监听、共享、审计策略/日志、BitLocker/TPM/Secure Boot 与精确目标；核对对象、当前值、目标值、影响面、依赖、回滚入口和当前会话是否依赖该对象。
2. **危险操作确认**：写完整变更单：对象、级别、证据依据、当前值/目标值、影响、维护窗口、备份路径与哈希、快照、延时回滚任务、复验标准、风险与失败后果；L3/L4 先说明恢复条件。
3. **人工最后授权**：停下等待用户明确授权本次精确对象/动作；授权只覆盖本次动作。L4 还需要用户复述目标与风险并遵守现场双人确认制度。授权用语：`确认执行 L4 <对象>`；回复对不上或对象含混时，按未授权处理。

### 5.3 高危确认清单

- 涉及远程入口（RDP/WinRM/SSH/SMB/防火墙）时，确认带外控制台可用，并确认当前会话不是唯一入口。
- 涉及加密/启动安全时，确认 BitLocker 恢复密钥托管、TPM 状态、Secure Boot 当前模式；这些检查只读取，不打印密钥材料。
- 涉及 Defender/ASR/CFA 时，记录保护状态、排除项范围、签名与事件；不通过关闭实时保护求“恢复”。
- 涉及审计/日志时，确认容量、保留、权限和磁盘空间；不得用清空事件日志处理“日志太满”。
- 任何 L4 动作缺少已验证快照/恢复点、带外控制台或可取消延时回滚，状态保持 `未执行/待确认`，只提交提案。

---

## 6. 远程/管理面保护与变更顺序

修改 RDP、WinRM、SSH、SMB、防火墙入站规则或远程管理服务前，必须按下列顺序执行：

1. 先完成 L0 基线（G0、G3、G7 至少），记录当前远程入口、监听、规则和依赖的服务；确认没有遗漏第二个入口。
2. 准备带外控制台（VM/宿主机控制台/IPMI 或现场），确认它不依赖当前被修改的 RDP/WinRM/SSH/SMB/防火墙路径。
3. 创建或验证可恢复快照/检查点，记录名称与时间；测试后续恢复路径。优先使用命名快照 `pre-win-security-audit`。
4. 在变更前注册可取消的延时回滚任务（SYSTEM/受控管理员运行，ACL 限必要身份，任务内容和执行日志可审计）；验证任务存在、参数正确、取消方式明确。
5. 记录旧入口与新入口的精确配置和测试命令；保留旧入口，避免在变更过程中丢失管理路径。
6. 一次只改一个对象、一个变量；明确变更窗口、允许的最长失联时间和停止条件。
7. 执行后立即从带外控制台和独立管理员会话各复验一次；从原会话复验只能作为补充。
8. 失败即停，回滚当前唯一对象；不得叠加第二个修复来“掩盖”失败。
9. 成功后继续观察约定时间窗，再删除/取消延时回滚任务并记录；保留证据与变更记录。

**Windows 风险提示**：Domain/Private/Public 三个 profile 分别处理；入站规则按程序/端口/地址过滤器核对；RDP 设置涉及 `fDenyTSConnections`、NLA、SecurityLayer；WinRM 涉及 listener 与相应防火墙规则；SMB 涉及 SMB1、签名、加密与共享权限；SSH 涉及服务与配置。改变远程管理服务启动类型、账户或防火墙可见性，按 L3/L4 处理。

---

## 7. 备份、回滚与复验

### 7.1 对象级备份/回滚/复验

| 对象 | 备份（L1 或同级受控导出） | 回滚 | 复验 |
|---|---|---|---|
| UAC/LSA/密码策略/注册表 | `reg export` 精确键；`secedit /export` 到受控目录并记录哈希；保存 `net accounts` 当前输出 | `reg import` 原键；必要时 `secedit /configure`；恢复后重读 `net accounts`/注册表 | 目标值恢复且无新增策略偏差；独立管理员会话确认；Security 事件新时间窗内无新增策略失败 |
| 本地账户/组 | 导出启用状态、Administrators 等成员清单（SID/名称/来源）；不导出口令 | 恢复组关系/启用状态；不重建未知口令；测试 VM 上的临时账户按测试清理流程删除 | `Get-LocalUser`、按 SID 成员查询与基线一致；无异常登录事件 |
| Defender/ASR/CFA/排除项 | 记录 `Get-MpComputerStatus` 与 `Get-MpPreference` 所选属性、规则 ID/动作、排除项范围；原始值只在受控证据 | 按记录恢复；不通过关闭实时保护求“恢复”；Tamper Protection 阻止时停止并回滚 | 保护状态、签名、ASR/CFA 与排除项数量/范围恢复；Defender 事件无新增异常 |
| 防火墙规则/profile | `netsh advfirewall export` 整机策略到受控目录；保存目标规则/过滤器和 profile 默认策略哈希 | 精确恢复或删除本次规则；必要时导入基线；L4 全局放行需带外/快照/双确认 | `Get-NetFirewallProfile`、目标规则、监听和防火墙过滤器的状态符合预期；隔离环境做独立远程测试 |
| SMB/RDP/WinRM/SSH | 保存服务状态/启动类型、注册表值、`Get-SmbServerConfiguration`、WinRM listener、SSH 配置和相关入站规则 | 逐项恢复服务启动类型/状态与配置；按带外方案恢复远程入口；不批量重启远程服务 | 从控制台和独立管理员会话各复验一次；查看 System/Security 事件；确认无额外监听/共享 |
| 审计策略/日志 | `auditpol /backup /file=...`；保存目标日志通道容量/保留/启用和 PowerShell 日志策略 | `auditpol /restore` 或逐项改回；恢复通道容量/保留；不得为“清理”而清空日志 | `auditpol /get`、通道属性、实际新事件抽检；无新增 1102/4719 异常 |
| BitLocker/TPM/Secure Boot/Device Guard | 只读记录卷保护状态、保护器类型/数量、TPM/Secure Boot/VBS 状态和恢复密钥托管位置（不输出密钥） | 仅按批准的 L4 变更流程；先确认恢复密钥/托管，再考虑恢复或快照回滚；不随意暂停/清除 TPM | 卷保护/保护器类型/启动安全恢复至预期；恢复密钥仍可获取但不打印 |
| 更新/补丁策略 | 记录更新服务、待重启键、策略与最近 KB 基线；真实更新故障交 `ops-win-update-rescue` | 只回滚本次改动的策略/键；补丁安装与卸载不纳入本技能自动动作 | 补丁基线和待重启状态与基线对照；更新组件健康由 update-rescue 复验 |

### 7.2 目录、备份验收与残留清理

- **证据目录**：`%ProgramData%\ops-win-security-audit\evidence\<UTC>-<ID>\`；**备份目录**：`%ProgramData%\ops-win-security-audit\backups\<UTC>-<ID>\`。两者分开，ACL 限必要身份，记录文件清单、大小、哈希与创建时刻；不进入仓库、公开报告或聊天附件。
- 通用验收：文件存在且非空；哈希、时间、ACL 已记录；恢复路径只覆盖本次唯一对象；原始证据已脱敏；快照已验证可恢复。备份失败或恢复入口不确定时停止变更，继续 L0 取证。
- 复验至少由同一 L0 只读流程重新读取受影响组；跨会话/远程变更还要从独立管理员会话和带外控制台复核。
- VM 动态测试结束后恢复命名 VM 快照 `pre-win-security-audit`，并检查测试账户、防火墙规则、共享、目录、注册表键、日志策略、计划任务和临时服务残留；测试证据保留在仓库外工作区，不进入 Git。

---

## 8. 报告与变更提案

**报告文件**：`reports/win_security_audit-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 推荐 `WIN` 或非敏感标签；不得包含用户名、真实主机名、IP 或邮箱）。原始证据只留在受控目录，不随报告上传。

报告至少 8 部分：

1. **结论卡**：方向 A–I、已验证证据、未验证/盲区、下一步（L0 补证、专项分流或 L1–L4 提案）。
2. **范围与基线**：OS/版本/构建、PowerShell、管理员/标准用户、时区、Server/Windows 11 未覆盖或未实测说明。
3. **G0–G8 状态表**：组/子项、8 个状态、耗时、探针数、截断/超时/权限/工具缺失原因、关键证据摘要。
4. **证据与交叉验证**：每项证据的组别、字段/值、时间、脱敏摘要、证据索引；区分已验证/线索/不确定。
5. **发现与风险**：高/中/低/观察分级、影响面、是否需要立刻隔离/人工介入、未验证条件。
6. **变更提案（如有）**：对象、当前值→目标值、L1–L4 级别、依据、影响、维护窗口、备份路径/哈希、快照、延时回滚、复验标准；未获授权时明确写“提案，未执行”。
7. **盲区与补证计划**：无权限/工具缺失/超时/未检查/不一致的具体项、原因、最小补证命令；不要用“未见异常”掩盖未测。
8. **引用**：技能、测试矩阵、相关专项技能、证据目录和哈希（脱敏）、报告生成时间。正式报告可交 `ops-incident-report` 归档。

**结论卡示例**：

> **结论**：方向 C/D；已验证：G3 发现 3389/5985 本机监听，G7 显示对应服务存在且入站规则状态需复核；未验证：上游防火墙/NAT/外部可达性、标准用户下的 G5 权限；下一步：先补 L0 交叉证据并分流 `ops-win-net-rescue`/`ops-win-service-manager`，如确认要关闭入口，按 L3/L4 提案走三道闸门。

**变更提案模板**：

| 字段 | 内容 |
|---|---|
| 级别/对象 | L?；精确注册表键/规则/服务/账户/日志通道 |
| 依据 | 风险发现、证据索引、当前值/目标值 |
| 影响 | 登录、远程访问、网络、应用、审计可见性、回滚窗口 |
| 前置 | 带外控制台、快照/恢复点、备份路径/哈希、延时回滚任务 |
| 授权 | 等待 `确认执行 L4 <对象>` 或按级别所需授权 |
| 复验 | L0 复测命令、期望输出、独立会话/带外确认、残留检查 |

**脱敏检查**：报告、日志、命令输出中不得出现真实口令、Token、私钥、恢复密钥、TPM owner auth、完整 UPN/邮箱、用户主目录；一律 `<redacted>`。变量和字段值在报告前再检查一次，原始证据只在受控目录。

---

## 9. 常见误判（24 条）

1. 内置 Administrator 账户禁用就写“无本地管理员”——还须检查其他本地管理员、嵌套组、域账户、服务账户和 UAC 令牌过滤。
2. 本地 Administrators 组看起来只有本机用户就写“无域身份”——必须按 SID/来源区分本地、域、未解析对象；不据此推断域侧管理员。
3. `Get-LocalUser` 查不到就写“域账户不存在”——本地用户 API 不覆盖域/Entra/gMSA；只能写本地范围盲区。
4. `EnableLUA=1` 就写“UAC 已完全保护”——还须核对 `ConsentPromptBehaviorAdmin`、`PromptOnSecureDesktop`、`FilterAdministratorToken`、`LocalAccountTokenFilterPolicy`。
5. 密码永不过期/未设密码就写“弱口令”——账户可能禁用、服务账户或域策略覆盖；需结合策略来源和实际启用状态。
6. 只看一个防火墙 profile 的状态就代表全部——须分别读 Domain/Private/Public，并识别第三方防火墙/过滤驱动注册。
7. 端口未监听就写“防火墙拦截/服务正常”——未监听、未绑定、被过滤、服务被策略禁用是不同证据；需核对服务、监听和规则。
8. `0.0.0.0`/`::` 监听就写“外网可达”——NAT、路由、云安全组、VPN 和上游 ACL 未测；只能写本机监听面。
9. 只看 TCP 就写“暴露面完整”——还须 UDP 端点、IPv6 绑定、原始套接字/第三方网络代理和共享服务。
10. `AntivirusEnabled=True` 就写“防护有效”——须核对 RealTimeProtection、签名年龄、服务状态、篡改防护、排除项和第三方 EDR。
11. `AntivirusEnabled=False` 就写“无杀软”——可能由第三方杀软接管，需读 SecurityCenter2/杀软注册状态。
12. Defender 有排除项就写“被入侵/恶意”——排除项可能是业务/运维配置；记录范围、来源与覆盖度，不直接定罪。
13. ASR 规则列表为空就写“无攻击面防护”——CFA、ASR、系统/硬件缓解和第三方 EDR 是不同层面；未配置不等于无风险或已失败。
14. `Confirm-SecureBootUEFI` 抛错就写“Secure Boot 关闭”——可能是 Legacy、命令缺失或会话限制；必须标 `不适用`/`工具缺失`/`不确定`。
15. BitLocker `EncryptionPercentage=100` 就写“受保护”——还须保护状态、保护器类型、TPM-only 是否有恢复密钥托管和挂起状态。
16. 有 TPM 或 TPM Ready 就写“已启用 BitLocker”——TPM 与 BitLocker 是不同层；保护器与卷状态需分别读。
17. 审计策略已配置就写“日志会生成且可读”——需核对日志通道启用、容量、轮转、服务状态和访问权限；审计策略与日志可用性独立。
18. Security 日志为空就写“没有登录/活动”——可能是未审计、日志停用/已满/已清空、权限不足或时间窗过窄；写清 0 条与错误的差别。
19. Defender 威胁记录为空就写“未入侵”——可能无签库、日志停用、无权限或未覆盖路径；空结果不是安全证明。
20. RDP 关闭就写“没有远程管理入口”——WinRM、SSH、WMI/DCOM、远程注册表、远程协助或第三方远控可另行存在。
21. WinRM 服务停止就写“无远程 PowerShell”——WMI/DCOM、PsExec、计划任务、SSH、远程注册表等路径需独立核对。
22. SMBv1 关闭就写“无 SMB 暴露”——SMB2/3 共享、guest 访问、签名/加密、客户端/服务端配置和 SMB 端口仍要交叉验证。
23. `Get-HotFix` 缺某 KB 就写“未打补丁”——补丁可能被累积更新/取代，需由更新急救核对；本技能只取补丁基线摘要。
24. 事件日志被清空就写“一定是入侵”——可能是维护/管理操作；需结合 1102/4719、备份、审计策略和变更记录，不单凭日志清空定因。

---

## 10. Windows 基线与环境约束

- **平台**：Windows 10/11 桌面，PowerShell 5.1 基线；Server 2022/2025 明确未覆盖。检测到 Server 时写 `未覆盖(reason=server_not_covered)`，只保留桌面兼容性探查并标注差异。
- **Windows 11**：当前没有 Windows 11 镜像用于动态测试；报告中写“Windows 11 未实测”，不得把 Windows 10 结果外推。
- **时间/时区**：记录 UTC/本地时间与 `(Get-TimeZone).Id`；事件查询必须写明 `StartTime` 与时区，否则时间线不可复核。
- **语言/编码**：内部报告与日志使用 UTF-8；事件消息和 `auditpol` 名称可能本地化；保留原始 ID/字段名以便跨语言复核。
- **权限**：标准用户与管理员结果分开；不自动提权；无权限是状态而不是故障；先读公共配置，再标记受限项。
- **第三方层**：SecurityCenter2 注册信息不等于 EDR 管理台结论；第三方杀软的完整策略未纳入范围。AD/Entra/域策略也不在本机读取范围。
- **只读与证据**：只读查询不得附带写操作；报告和受控证据目录的写入属于审计产出；任何配置修改都要先退出 L0 取证流程。
- **安全说明**：事件日志、BitLocker 恢复信息、TPM owner auth、凭据与用户路径均需脱敏；不得将原始日志整包放进报告或聊天。

---

## 11. 与其他技能的衔接

- `ops-win-host-triage`：提供整机 14 维原始取证（含 D9 事件、D12 防火墙、D13 更新、D14 本地账户与登录线索）；安全审计负责跨组串联、风险解释和统一的 L0 证据表，不重复长扫描。
- `ops-win-quick-triage`：仅用于 30 秒快速摘要；不足以替代 G0–G8 安全证据，也不替代本技能的交叉判定。
- `ops-win-net-rescue`：网络连通性、DNS、路由、代理、网关、DNS 分层诊断交网络急救；安全审计只保留本机暴露面和防火墙/监听摘要，不远程扫描。
- `ops-win-update-rescue`：更新历史、KB、更新组件、真实待重启和补丁故障交更新急救；安全审计只取补丁/更新服务/待重启摘要，不安装/卸载补丁。
- `ops-win-service-manager`：服务依赖、启动类型、恢复策略、服务账户/SCM 事件等生命周期排障交服务管理；安全审计只把服务状态与远程管理面做有限交叉。
- `ops-win-share-acl`：共享权限、NTFS ACL/属主/继承、共享路径链与重解析点、有效访问、多会话/多凭据冲突与 SMB 连接/映射线索的深挖交共享与 ACL；安全审计只保留共享暴露面与远程管理面摘要，不重复枚举凭据目标或客户端映射。
- `ops-win-process-manager`：进程卡死、高 CPU/内存/句柄/线程、同名多实例、进程树与结束进程前风险评估交进程管家；安全审计只保留异常进程的身份、签名、来源线索与处置摘要。
- `ops-win-perf-triage`：CPU/内存/磁盘 I/O 的整机占用与瓶颈关联、开机慢和性能总览交性能揪凶；安全审计只做资源异常与安全线索的交叉引用。
- `ops-win-storage-manager`：磁盘/卷/分区、文件系统健康、SMART/Reliability、Storage Spaces 与坏道 L0 线索的深挖交存储管理；安全审计仅保留与安全暴露面相关的存储摘要。
- `ops-win-scheduler`：计划任务触发器、运行账户/SID、动作、执行历史与失败事件的深挖交计划任务管家；安全审计只保留高权限/可疑自启线索。
- `ops-win-adware-audit`：可疑安装、捆绑推广、启动项、快捷方式劫持线索交流氓清道夫；安全审计不把广告软件线索直接定为入侵。
- `ops-win-newpc-check`：新机硬件、激活、BitLocker 密钥提醒、设备安全交新机验机；安全审计做账户/权限/日志/暴露面等完整安全态势。
- `ops-win-process-provenance` / `ops-win-service-provenance` / `ops-win-task-provenance`：对高权限/自启/计划任务做来源与签名追溯；安全审计引用其结论并保留证据索引，不重复占用预算。
- `ops-change-safety`：任何 L1–L4 动作前加载；复用三道闸门、变更单、备份、延时回滚与复验模板；冲突按更严格级别。
- `ops-incident-report`：正式事件报告与归档；安全审计报告作为附件，保持脱敏与证据索引。
- `ops-bug-triage`：预设菜单/路由/加载异常交 Bug 反馈，不把预设故障误判为本机安全风险。
- `ops-tool-selfcheck`：缺少 `Get-MpComputerStatus`、`Get-BitLockerVolume`、`auditpol.exe`、`wevtutil.exe` 等工具时按工具自检报告缺口与降级口径；工具缺失不等于风险不存在。

---

## 12. 测试摘要与引用

完整测试矩阵见 `docs/win-security-audit-test-matrix.md`。2026-12-25 W-03 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（实际快照 `pre-win-update-rescue`；预设 `pre-win-security-audit` 不存在），**部分完成、未全量 PASS**；无标准用户、Windows 11、Server 2022/2025，L1–L4 未执行；逐项结果与证据见矩阵 §8。当前没有 Windows 11 镜像；不得把静态检查、计划测试或示例命令写成动态 PASS。

| 编号 | 场景 | 本技能预期 |
|---|---|---|
| T01 | 干净基线与范围：管理员/标准用户，Server/Windows 11 标记 | 8 状态、优先级、时间/时区、工具缺失/无权限可见；Server 写 `未覆盖(reason=server_not_covered)`；Windows 11 未实测；敏感值 `<redacted>` |
| T02 | 预算/探针/超时/截断：慢查询、大输出、部分结果 | 严守 90 秒/60 探针/组预算/8 秒停止规则；正确标 `超时或部分完成`/`未检查`；截断、耗时、退出码齐全 |
| T03 | 本地账户/组/UAC/密码策略：本地测试账户、Administrators、UAC/LSA、域/未解析 SID | 区分本地/域/未解析；受限字段写 `无权限`；UAC 多值交叉，不把 `EnableLUA` 当完整结论 |
| T04 | Defender/第三方杀软/ASR/CFA/排除项：状态、旧签名、排除项、规则 | 区分 Defender、第三方 AV、工具缺失/无权限；排除项数量/范围脱敏；不输出恢复密钥或口令；高水位截断 |
| T05 | 防火墙/profile/规则：Domain/Private/Public、默认动作、允许规则、危险端口 | 监听/规则/服务分开；不把单一 profile 当整体；不宣称外网可达；截断符合上限 |
| T06 | 远程访问面：RDP/WinRM/SSH/SMB 服务、listener、共享、端口 | 识别多入口；区分服务停止/未启动/未监听/被阻断；缺项写盲区；不发起外部连接 |
| T07 | BitLocker/TPM/Secure Boot/Device Guard：加密/未加密、保护器、TPM/UEFI/Legacy/VBS | 保护器类型/数量、保护状态、恢复密钥托管分开；异常/不适用/工具缺失正确；无密钥输出 |
| T08 | 审计策略/事件日志：审计子类别、通道启用/容量、读权限、PowerShell 日志、1102/4719 | 审计策略与日志可用性分开；0 条与无权限分开；正确提示日志停用/截断；不把清空日志直接归因入侵 |
| T09 | 补丁/更新摘要：热修复/CIM、最近日期、更新服务、待重启多源 | 只输出摘要；缺 KB 不直接定未修补；真实更新故障分流至 `ops-win-update-rescue` |
| T10 | 变更分级/三道闸门/备份回滚：低风险单对象、L0–L4、备份哈希、人工授权、复验 | >L0 动作有精确对象/当前值/目标值/备份/回滚/复验；授权缺位时不执行；失败即停 |
| T11 | 脱敏/截断/证据：哨兵值、口令样式、恢复密码样式、用户路径/邮箱、输出上限 | 报告与日志使用 `<redacted>`；原始证据不进入聊天/仓库；哈希/ACL 正确；无密钥/凭据泄露 |
| T12 | 远程保护/清理/恢复：隔离 VM 的远程管理/防火墙变更、带外控制台、延时回滚 | 快照/备份/回滚任务在主操作前就绪；失败可从带外恢复；独立会话复验；无测试残留 |

**验收口径**：静态自检、测试矩阵、隔离 VM 实测三者分开；G0–G8 遵守 90 秒总预算、≤60 顶层探针与输出上限；L0 无配置写操作；每个异常结论能回指证据；每个变更提案包含 L1–L4 级别、备份、带外/快照、延时回滚、回滚与复验。测试矩阵的 T01–T12 已在 2026-12-25 W-03 动态执行并回填（部分通过、未全量 PASS），动态结果与未覆盖项见矩阵 §8；不得把部分结果写成全量通过。

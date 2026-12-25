---
name: ops-win-share-acl
description: "Windows 共享与 ACL（Windows 10/11 桌面版，PowerShell 5.1 基线）：按 G0–G8 对本机 SMB 共享、共享级权限、NTFS ACL/属主/继承、共享路径祖先链与重解析点、本地身份与有效访问线索、SMB 连接/映射与凭据冲突/多身份映射线索（仅非秘密元数据）、SMB 服务端/客户端安全配置、会话/打开文件摘要及异常共享面做 L0 只读取证；总预算 90 秒、顶层探针 ≤60、输出截断、8 个统一状态与 <redacted> 脱敏。加载即授权 L0；共享权限、ACL、共享配置或 SMB 远程入口的任何写入按 L0–L4 定级并走三道闸门，相关高危变更需带外控制台、可验证 VM 快照和可取消延时回滚。仅在用户点名 Windows共享与ACL.skill / WindowsShareAcl.skill / ops-win-share-acl，或明确询问共享访问异常、共享权限、NTFS ACL/属主/继承、有效访问线索、凭据冲突/多会话多身份映射线索、共享审计/共享暴露面时加载正文。Windows Server 2022/2025 未覆盖；当前没有 Windows 11 镜像可用于动态测试。"
---

# Windows 共享与 ACL（ops-win-share-acl）

## 这是什么

这是一份 **Windows 10/11 桌面本机 SMB 共享与 ACL 的 L0 只读取证与变更前置审计技能**。它回答四个问题：本机有哪些文件共享和共享路径；共享级权限与 NTFS ACL/属主/继承各自呈现什么；路径链、重解析点、当前令牌和本地身份线索是否足以支持结论；下一步是补 L0 证据、转入网络/服务/安全分流，还是形成带备份、回滚和复验的 L1–L4 变更提案。

它只读本机，不遍历共享内容、不读取文件内容、不连接远程 SMB 服务器、不建立 UNC 或不使用共享连接、不做网络探测/漏洞利用/口令破解；不读取凭据秘密、凭据库原始存储/导出或恢复密钥，仅在白名单内读取 `Get-SmbConnection`、`Get-SmbMapping`、`cmdkey /list` 的非秘密元数据与有界 SMB Operational 事件；也不展开 Active Directory、Entra、DFS、NFS、Samba 或 Server 2022/2025 专属共享栈。遇到 Server 写 `未覆盖(reason=server_not_covered)`，不把桌面结论外推到 Server。

- **加载即授权 L0**：只读查询、有限读取、汇总、脱敏、受控证据保存与报告，不需要再问「可以开始吗」。只读不等于授权修复。
- **结论先行**：第一段写方向、已验证证据、未验证项和下一步；命令、原始输出与长证据放在后面。
- **共享权限与 NTFS ACL 分开**：`Get-SmbShareAccess` 读共享级权限，`Get-Acl` 读 NTFS ACL；远程访问与本地访问的判定条件不同，不合并成一个模糊结论。
- **证据带状态**：每组和关键子项使用 8 个统一状态；空结果、读受限、工具缺失、超时分别标记。
- **对象原始状态保持不变**：不增删共享，不授予/撤销/阻止共享权限，不改 NTFS ACL/属主/继承，不改 SMB 服务端或客户端配置，不启用/禁用 SMB1，不重启 LanmanServer，不删除默认管理共享。任何实质改动只做提案，按第 5 节移交 `ops-change-safety`。
- **加载范围**：仅在用户点名 `Windows共享与ACL.skill` / `WindowsShareAcl.skill` / `ops-win-share-acl`，或明确询问共享访问异常、共享权限、NTFS ACL/属主/继承、有效访问线索、凭据冲突/多会话多身份映射线索、共享审计/共享暴露面时加载。共享可达性同时涉及网络时，先用 `ops-win-net-rescue` 区分链路与防火墙；安全态势摘要用 `ops-win-security-audit`；服务状态用 `ops-win-service-manager`；本技能负责共享/ACL 深层取证。
- **报告与证据**：报告命名 `share_acl-WIN-<DATE>.md`；受控证据目录为 `%ProgramData%\ops-win-share-acl\evidence\<UTC>-<ID>\`；备份目录为 `%ProgramData%\ops-win-share-acl\backups\<UTC>-<ID>\`。报告与聊天只保留最小必要证据；原始证据不进入仓库、公开报告或聊天正文。`<TAG>` 推荐 `WIN` 或不含身份信息的标签，不用真实用户名、完整主机名或真实邮箱。
- **未覆盖边界**：Windows Server 2022/2025 专属共享栈、域控/AD/Entra 全局策略、DFS/NFS/Samba、远程共享服务器、云文件同步和跨机路径遍历不在本技能承诺范围。当前没有 Windows 11 镜像，Windows 11 未实测；静态实现和测试矩阵不代表动态验收。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–I>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证、分流到专项技能或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 未见用户共享或仅默认管理共享** | 共享清单可读，未见用户创建的数据共享，或仅有系统默认共享 | G1 共享/类型/路径 × G2 共享权限 × G6 会话 | 明写已检查范围；默认共享和系统共享单列，不据此判断整机安全 |
| **B. 共享存在但当前不可用** | 共享路径缺失、对象类型非文件共享、服务未运行或文件系统不支持 | G0 服务状态 × G1 ShareType/Path × G3 文件系统 | 区分共享配置问题、服务问题与对象不适用；按网络/服务分流 |
| **C. 共享权限与 NTFS ACL 分层冲突** | 共享级权限与 NTFS 权限分别指向不同结论 | G2 共享权限 × G3 NTFS ACL × G4 路径链 × 账号/SID | 远程访问取更严格的重叠结果；本地访问看 NTFS，不做简单相加 |
| **D. 权限宽泛或远程暴露线索** | Everyone/Users/Anonymous/Guest 等宽权限，或共享与远程入口同时暴露 | G2/G3 权限 × G6 会话/打开文件 × 外部网络/防火墙证据 | 列为风险线索；按敏感数据、网络入口和账号条件复核，不当作入侵定论 |
| **E. 路径、重解析点或对象异常** | 共享路径为 junction/symlink/重解析点，祖先链异常，或路径指向异常位置 | G1 路径 × G3 属主/继承 × G4 祖先链/重解析点 | 确认目标对象与 NTFS 边界；修复路径前做快照与回滚设计 |
| **F. 身份或有效访问未确定** | 域账号、未知 SID、本地组成员未解析、UAC 分裂令牌或缺少访问检查证据 | G4 身份/SID × G2/G3 × 当前令牌 | 只给当前令牌的带条件线索；域组和有效访问缺口写 `不确定` |
| **G. 权限受限、工具缺失或部分完成** | `Get-SmbShareAccess`、`Get-Acl` 或会话读取遭拒，Cmdlet/模块缺失、超时或截断 | G0 工具与令牌 × 各组状态 × 截断/超时标记 | 分列无权限、工具缺失、对象缺失和未检查；补证命令放报告末尾 |
| **H. 正常只读基线** | 关键对象查询成功、证据完整，权限与路径在预期内，已列出盲区 | G0–G8 状态与交叉证据 | 写清已检查范围和未覆盖项，不做“整机绝对安全”的结论 |
| **I. 建议进入变更流程** | 有明确的 >L0 治理目标，需修正共享/ACL/SMB 配置 | 精确对象、当前值、目标值、影响面、备份/回滚条件 | 输出 L1–L4 提案；按第 5 节闸门和 `ops-change-safety` 执行，人工最后授权 |

**分流顺序**：

1. 确认用户要的是本机共享/ACL 审计，还是“共享打不开/访问被拒”的网络故障、服务异常、账号问题或安全态势摘要。网络不可达走 `ops-win-net-rescue`，LanmanServer 服务问题走 `ops-win-service-manager`，安全审计走 `ops-win-security-audit`；本技能保留共享取证入口与交叉摘要。
2. 先跑 G0 确定 OS、权限、工具、时区和范围；若平台是 Server 2022/2025，先写 `未覆盖(reason=server_not_covered)`。G0 显示工具缺失或令牌受限时，继续做能做的只读项，并如实记录盲区。
3. 先保证 G1/G2/G3 的对象清单、共享权限和 NTFS ACL 完整，再补 G4 路径链、G5 SMB 配置、G6 会话和 G7 异常共享面。预算不足时写 `超时或部分完成`，不使用推测补齐。
4. 结论区分“已验证证据”“待核验线索”“未检查/不确定”；宽 ACL、默认共享、隐藏共享和普通会话都不能单独定性为恶意。
5. 任何会写共享、ACL、属主、继承、SMB 配置或远程入口的动作，退出 L0，进入 L1–L4 提案与人工授权流程。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 L0 只读边界与白名单

**默认允许的 L0**：

- `Get-SmbShare`、`Get-SmbShareAccess`、`Get-SmbConnection`、`Get-SmbMapping`、`cmdkey /list`、`Get-SmbServerConfiguration`、`Get-SmbClientConfiguration`、`Get-SmbSession`、`Get-SmbOpenFile`、`Get-CimInstance Win32_Share`、`Get-Acl -LiteralPath`、`Get-Item -LiteralPath`、`Get-ChildItem -LiteralPath`（仅限有界非递归的路径元数据）、`Test-Path -LiteralPath`、`Get-LocalUser`、`Get-LocalGroupMember`、`whoami /user`、`whoami /groups`、`Get-Service LanmanServer, LanmanWorkstation`、`Get-NetTCPConnection`、`Get-WindowsOptionalFeature` 等只读查询。
- 仅对当前存在且可读的 `Microsoft-Windows-SMBClient/Operational`、`Microsoft-Windows-SMBServer/Operational` 做 24 小时内合计最多 30 条的有界 `Get-WinEvent` 查询；只保留时间、事件 ID、级别、来源和脱敏后的事件线索。
- 只读查看卷/文件系统类型的最小元数据（如 `Get-Volume`、`Get-CimInstance Win32_LogicalDisk`），用于判断路径是否适用 NTFS ACL 语义。
- 输出与证据的受控保存、脱敏摘要、报告生成和 SHA256 记录属于报告产出，不属于系统配置修改；保存时使用最小必要字段，不把原始会话/用户名/路径全文回显到聊天或仓库。
- 外部命令只允许保持系统状态原样的只读查询；所有命令记录退出码、耗时、stdout/stderr 截断和状态。PowerShell 5.1 兼容语法优先。

**不得在 L0 中做**：

- 写共享或权限：`New-SmbShare`、`Set-SmbShare`、`Remove-SmbShare`、`Grant-SmbShareAccess`、`Revoke-SmbShareAccess`、`Block-SmbShareAccess`、`Unblock-SmbShareAccess`、`net share ... /add`、`net share ... /delete`、`net share ... /grant`、`net share ... /remove`。
- 写 ACL/属主/继承：`Set-Acl`、`icacls /grant`、`icacls /deny`、`icacls /remove`、`icacls /setowner`、`icacls /inheritance`、`icacls /restore`、`icacls /reset`、`takeown`、`SetOwner`。读取 `Get-Acl` 可以；将 ACL 导出为文件属于 L1 受控导出，不纳入 L0。
- 写 SMB/系统配置：`Set-SmbServerConfiguration`、`Set-SmbClientConfiguration`、`Set-Service LanmanServer`、`Restart-Service LanmanServer`、`Enable-WindowsOptionalFeature`/`Disable-WindowsOptionalFeature`（包括 SMB1）、`Set-ItemProperty`、`reg add/delete`、`netsh advfirewall` 修改命令、`cmdkey /add`、`cmdkey /delete`、`Remove-SmbMapping`。
- 读内容或扩大爆炸半径：共享根下递归遍历（`Get-ChildItem -Recurse`）、读取文件内容、建立远程 SMB/UNC 连接、`net use`、`New-SmbMapping`、网络扫描、端口探测、口令/哈希/密钥/凭据秘密、凭据库原始存储或导出、`Get-ChildItem -Recurse C:\`、无界事件查询、持续采样。
- 凭据冲突 L0 只读取上述非秘密元数据与有界 SMB Operational 事件；不得调用 `net use`、`New-SmbMapping`、`Remove-SmbMapping`、`cmdkey /add`、`cmdkey /delete` 或访问远端 UNC 来验证，不得读取密码、哈希、DPAPI blob、LSA secret、凭据库原始存储或导出。
- 伪只读：改名、复制到共享根、改变 ACL 的“临时测试”、修改共享路径或属性来验证访问、递归复制/导出整个共享内容。它们有副作用，不能算 L0。
- 任何删除默认管理共享、全局开放 ACL、修改 SMB 签名/加密/SMB1、修改远程入口/防火墙的动作，均属于 L4 或需先审核的变更；L0 中只记录提案线索，不执行。

### 2.2 8 个统一状态与汇总优先级

| 状态 | 含义 | 本技能示例 |
|---|---|---|
| **正常** | 命令真实执行、对象完整且值符合当前基线 | G1 文件共享清单完整，G2 共享权限可读，G3 目标路径 NTFS ACL 可读，无截断 |
| **异常** | 真实结果证明存在配置偏离或共享与 ACL 不一致，且证据明确 | 共享路径不存在；已知对象读取成功且权限状态与变更基线不一致；某项 ACL 被取消继承但仍有未解释的宽 ACE |
| **不确定** | 有线索但缺少关键交叉证据，或证据矛盾 | 域组或未知 SID 无法解析；重解析点指向目标未确认；共享权限和 NTFS ACL 给出了不同信号 |
| **未检查** | 未执行、预算耗尽、探针上限、范围外，且没有结果 | 剩余预算不足 8 秒，G7 未运行；记录 `未检查(reason=budget<8s)` |
| **无权限** | 工具存在但当前令牌读取受限 | 标准用户读 `Get-SmbShareAccess` 被拒；`Get-SmbSession` 管理员权限不足；ACL 路径被拒绝 |
| **不适用** | 对象在当前平台/对象类型上不适用，且有明确依据 | IPC/Printer 共享不适用文件共享 ACL；FAT/exFAT 路径不适用 NTFS ACL 语义 |
| **工具缺失** | 所需命令、模块、CIM provider 或功能不存在 | `Get-SmbShareAccess` 模块缺失；`Get-LocalGroupMember` 不存在；卷查询 provider 缺失 |
| **超时或部分完成** | 预算/超时/截断导致只取得部分结果，或组内子项部分失败 | 共享超过 50 条；共享权限超过 200 条；ACE 超过 200；命令超时；探查达到 60 个探针 |

**汇总优先级**：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常**。`不适用` 只在全部关键子项均不适用且理由明确时作为组状态，否则保留在明细。先区分“对象是否存在、是否适用、是否读得到”，再判断风险；空结果、权限错误、工具错误与超时不得混写。

### 2.3 预算与探针

| 组 | 主题 | 预算 | 顶层探针 |
|---|---|---:|---:|
| G0 | 环境、范围、权限、工具、时区 | 5 秒 | 4 |
| G1 | 本机 SMB 共享清单、类型与路径 | 10 秒 | 7 |
| G2 | 共享级权限 | 10 秒 | 7 |
| G3 | NTFS ACL、属主与继承 | 12 秒 | 8 |
| G4 | 路径链、重解析点、身份与有效访问线索 | 12 秒 | 8 |
| G5 | SMB 服务端/客户端安全配置 | 10 秒 | 7 |
| G6 | 会话、打开文件与共享使用状态 | 8 秒 | 5 |
| G7 | 异常共享、路径、重解析点与暴露面交叉 | 13 秒 | 7 |
| G8 | 交叉验证、汇总与盲区 | 10 秒 | 7 |
| **合计** | | **90 秒** | **60** |

- 每个顶层探针是一次统一只读查询或有界外部命令；循环只处理有限对象，循环结果计入探针和对象上限。
- 单个外部命令墙钟上限取“组剩余预算”和 6 秒中的较小值；组剩余不足 4 秒时停止启动新探针；整轮剩余不足 8 秒时停止启动新组；达到 60 个顶层探针后停止追加，剩余项写入 `未检查(reason=probe-cap)` 或 `未检查(reason=budget<8s)`。
- 每个探针记录：组/子项、实际耗时、探针计数、退出码/`$LASTEXITCODE`、stdout/stderr 截断、状态、关键字段或失败原因。不要用 `-ErrorAction SilentlyContinue` 吞掉权限/模块错误；错误分类后再继续不依赖该结果的后续探针。
- 不重复用不同窗口刷同一结论；“输出少”不能推断“对象少”。G1–G7 的有界循环由脚本按表内对象上限截断，截断时把状态标为 `超时或部分完成` 或 `部分完成(reason=limit)`。
- **G4.5 凭据冲突与多身份映射线索**是 G4 的子项：连接、映射、`cmdkey /list` 元数据与 SMB Operational 事件查询各计 1 个顶层探针，必须与 G4 共用 12 秒 / 8 探针上限；按 G4 剩余预算执行，放不下的项写 `未检查(reason=probe-cap)`，不得为它追加组预算，也不得使整轮超过 90 秒 / 60 探针。

### 2.4 输出截断、采集窗口与对象上限

- 单命令 stdout **64 KiB 或 120 行**；stderr **16 KiB 或 40 行**；单组原样输出 **256 KiB**；原始证据总量 **1 MiB**；最终报告 **32 KiB 或 300 行**。截断写 `[truncated: stdout bytes=65536 limit=64KiB; lines=120]`，超时写 `[timeout: 6000ms]`。
- 默认事件窗口 24 小时、SMB Operational 日志合计最多 30 条（不是每个通道各 30 条）；仅查询 `Microsoft-Windows-SMBClient/Operational`、`Microsoft-Windows-SMBServer/Operational` 中当前存在且可读的通道，只保留时间、事件 ID、级别、来源和脱敏线索。通道不存在、无权限或查询失败时单独记状态，不得写成“无事件/无冲突”；需要扩到 7 天时必须明确说明并继续受限，不做全表查询。
- 对象上限：共享 50、共享权限条目 200、NTFS ACL 路径 50、每条路径 ACE 200、路径祖先 20（深度 16）、会话 50、打开文件 50、SMB 连接 50、SMB 映射 50、凭据目标元数据 20、SMB Operational 事件 30。超过任一项记 `超时或部分完成` 或 `部分完成(reason=limit)`，保留头尾和关键行索引。
- 不把被截断的 ACL/共享清单当作完整对象集；在结论卡和报告里写明 `部分完成` 的实际范围。

### 2.5 脱敏与证据边界

- `<redacted>`：口令/口令哈希、令牌、票据、私钥、API key、完整 UPN/邮箱、用户主目录及含用户名的路径段、远程客户端主机名/用户名、SMB 连接/映射中的服务器/共享/本地与远端路径、凭据目标与用户名/域、`cmdkey` 原始输出、凭据材料；不读取 RecoveryKey、TPM owner auth 或其他秘密。
- 本地账号名、组名、SID、共享名、服务名和策略名是必要的修复标识，可按最小必要保留；报告默认用 `<TAG>` 代替主机名，外部 IP/域名/UNC 目标按脱敏规则处理。会话的客户端主机名/用户名和打开文件完整路径一律脱敏。
- 原始证据只存受控目录，记录创建时刻与 SHA256；报告只引用脱敏摘要和证据索引；报告采用 UTF-8 可读文本并注明采集时区。不要把原始 `Get-SmbOpenFile.Path`、`Get-SmbSession.ClientUserName`、`Get-SmbSession.ClientComputerName`、`cmdkey /list` 原始文本、SMB 连接/映射的原始目标或凭据目标元数据原样写进聊天或仓库。
- `cmdkey /list` 只允许在内存中提取条目数量/类型等非秘密元数据，原始输出不得写盘、入库或进入聊天/报告；无法可靠解析（包括本地化未知）时记 `未检查` 或 `工具缺失(reason=parse)`，不得猜测或输出原始文本。
- 证据目录创建与报告保存是报告产出；不对既有目录、共享或 ACL 做权限写入。需要修改证据目录 ACL 时，按 L1 受控变更处理。

---

## 3. G0–G8 只读取证组

### 3.1 G0 环境、范围、权限、工具、时区（5 秒 / 4 探针）

确认 OS 类型与版本、当前用户/令牌是否提升、相关模块可用性、LanmanServer/LanmanWorkstation 服务状态、时区与运行模式。确认只读本地主机，不建立网络连接。

```powershell
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
[pscustomobject]@{
  User = $id.Name
  UserSid = $id.User.Value
  IsAdmin = $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
Get-CimInstance Win32_OperatingSystem -ErrorAction Stop |
  Select-Object Caption, Version, BuildNumber, OSArchitecture
Get-Service LanmanServer, LanmanWorkstation -ErrorAction Stop |
  Select-Object Name, Status, StartType
Get-Date -Format o
[TimeZoneInfo]::Local.Id
```

```powershell
foreach ($n in @('Get-SmbShare','Get-SmbShareAccess','Get-SmbConnection','Get-SmbMapping','cmdkey.exe','Get-WinEvent','Get-Acl','Get-LocalGroupMember','Get-SmbServerConfiguration','Get-SmbClientConfiguration','Get-SmbSession','Get-SmbOpenFile')) {
  $c = Get-Command $n -ErrorAction SilentlyContinue
  [pscustomobject]@{ Name = $n; Available = [bool]$c; Source = $(if ($c) { $c.Source } else { '' }) }
}
```

- `whoami /priv` 可用于确认当前令牌是否具备备份/恢复等特权；它只记能力线索，不推断用户是否“有权做所有 ACL 操作”。
- 若 `Get-SmbShare` 缺失，记录工具缺失；不得通过安装模块、启用服务或修改 SMB 配置“修复”工具。
- `Get-SmbConnection`、`Get-SmbMapping`、`cmdkey.exe`、`Get-WinEvent` 还受当前用户令牌、模块、日志通道是否存在及输出语言影响；命令/通道不存在记 `工具缺失`，权限不足记 `无权限`，本地化解析失败记 `未检查(reason=parse)`。不得安装模块、改服务或建立远端连接补证；`cmdkey` 只允许 `/list`。
- OS 为 Server 2022/2025 时在报告开头写 `未覆盖(reason=server_not_covered)`；Windows 11 无镜像时在动态测试状态中写未实测，静态命令仍可记录平台信息但不得写成已验收。

### 3.2 G1 本机 SMB 共享清单、类型与路径（10 秒 / 7 探针）

只读枚举共享，最多 50 个，记录名称、范围、路径、描述、类型、并发上限、加密缓存等字段。`Get-SmbShare` 返回的 `ShareType` 是字符串：文件共享类型为 `FileSystemDirectory`（并兼容旧枚举的 `Disk`）；`InterprocessCommunication`、`Print`/`PrintQueue`、`CommunicationDevice`、`Unknown` 等是非文件共享，标 `不适用` 或单独说明，不进入文件共享权限/ACL/路径主流程，也不据此认定异常或恶意。`Win32_Share.Type` 的数字映射与 `Get-SmbShare` 不同，不能直接替代这里的字符串判断。`CurrentUsers` 等字段如果不支持，记录为不可用。

```powershell
$shares = @(
  Get-SmbShare -ErrorAction Stop |
    Sort-Object Name |
    Select-Object -First 50 Name, ScopeName, Path, Description, ShareType,
      ConcurrentUserLimit, EncryptData, CachingMode, FolderEnumerationMode, CurrentUsers
)
$shares | Select-Object Name, ShareType, Path, Description, ConcurrentUserLimit
```

```powershell
$pathRows = foreach ($s in $shares) {
  if ($s.ShareType -notin @('FileSystemDirectory', 'Disk')) {
    [pscustomobject]@{ Name = $s.Name; ShareType = $s.ShareType; Path = $s.Path; Exists = $null; Note = '不适用：非文件共享' }
    continue
  }
  $exists = $false
  if ($s.Path) { $exists = Test-Path -LiteralPath $s.Path -ErrorAction Stop }
  [pscustomobject]@{ Name = $s.Name; ShareType = $s.ShareType; Path = $s.Path; Exists = $exists; Note = '' }
}
$pathRows
```

- `Get-SmbShare` 失败时，可用 `Get-CimInstance Win32_Share -ErrorAction Stop | Sort-Object Name | Select-Object -First 50 Name, Path, Description, Type, MaximumAllowed, AllowMaximum` 做有限补证；`Win32_Share.Type` 的数字映射与 `Get-SmbShare` 不同，报告中注明来源和映射不确定。
- `net share` 只作为人工兜底，输出依赖本地化，不解析其文本；使用 `net share` 的组标 `超时或部分完成` 或 `不确定`，并写明原因。
- 以 `$` 结尾的名称是隐藏共享属性，不是恶意结论；`ADMIN$`、`C$` 等默认管理共享单独列示，`IPC$` 等非文件共享标 `不适用`，并记录类型。
- 只读取路径字符串和存在性；不列出共享根下文件，不读取文件内容，不递归。

### 3.3 G2 共享级权限（10 秒 / 7 探针）

对每个文件共享逐个读取共享级权限，最多 50 个共享、最多 200 条共享权限；明确 Allow/Deny、账号/组和权限级别。共享权限只影响通过 SMB 发起的网络访问，不等同于 NTFS ACL；本地文件访问不以共享权限为门禁。

```powershell
$sharePerms = New-Object System.Collections.ArrayList
foreach ($s in ($shares | Where-Object { $_.ShareType -in @('FileSystemDirectory', 'Disk') })) {
  try {
    $rows = @(Get-SmbShareAccess -Name $s.Name -ErrorAction Stop |
      Select-Object AccountName, AccessControlType, AccessRight)
    foreach ($r in $rows) {
      if ($sharePerms.Count -ge 200) { break }
      [void]$sharePerms.Add([pscustomobject]@{
        Share = $s.Name; AccountName = $r.AccountName
        AccessControlType = $r.AccessControlType; AccessRight = $r.AccessRight
      })
    }
  } catch {
    [pscustomobject]@{ Share = $s.Name; ErrorType = $_.Exception.GetType().FullName; Message = $_.Exception.Message }
  }
}
$sharePerms | Format-Table -AutoSize
```

- 记录显式 Deny、Everyone、Users、Anonymous Logon、Guest 类账号；账号是 SID、未解析别名还是组，交给 G4 身份核对，不凭名称直接推断。
- `Get-SmbShareAccess` 返回空、权限拒绝、对象不存在和 Cmdlet 缺失分别记录；不把读取失败写成“没有权限”或“安全”。
- 共享权限与 NTFS ACL 的冲突由 G8/第 4 节交叉判定；在此组只记录原值。

### 3.4 G3 NTFS ACL、属主与继承（12 秒 / 8 探针）

对每个本地文件共享路径执行 `Get-Acl -LiteralPath`，最多 50 个路径、每条路径最多 200 个 ACE。提取属主、属组、继承保护标志、ACE 顺序、`IdentityReference`、`FileSystemRights`、`AccessControlType`、`IsInherited`、`InheritanceFlags` 与 `PropagationFlags`。只读 ACL，不读取文件内容，不施加 ACL，不把 `Get-Acl` 结果当成完整的有效访问结论。

```powershell
$targets = @($shares | Where-Object { $_.ShareType -in @('FileSystemDirectory', 'Disk') -and $_.Path } | Select-Object -First 50)
$aclRows = New-Object System.Collections.ArrayList
$aceRows = New-Object System.Collections.ArrayList
foreach ($s in $targets) {
  if ($s.Path -like '\\*') {
    [pscustomobject]@{ Share = $s.Name; Path = $s.Path; State = '不适用'; Reason = 'UNC/remote_path_not_checked' }
    continue
  }
  try {
    $acl = Get-Acl -LiteralPath $s.Path -ErrorAction Stop
    [void]$aclRows.Add([pscustomobject]@{
      Share = $s.Name; Path = $s.Path; Owner = $acl.Owner; Group = $acl.Group
      AreAccessRulesProtected = $acl.AreAccessRulesProtected
      AccessCount = @($acl.Access).Count
    })
    $n = 0
    foreach ($ace in @($acl.Access)) {
      if ($n -ge 200) { break }
      [void]$aceRows.Add([pscustomobject]@{
        Share = $s.Name; Path = $s.Path
        Identity = $ace.IdentityReference.Value
        Rights = $ace.FileSystemRights
        Type = $ace.AccessControlType
        IsInherited = $ace.IsInherited
        InheritanceFlags = $ace.InheritanceFlags
        PropagationFlags = $ace.PropagationFlags
      })
      $n++
    }
  } catch {
    [pscustomobject]@{ Share = $s.Name; Path = $s.Path; State = '异常'; ErrorType = $_.Exception.GetType().FullName; Message = $_.Exception.Message }
  }
}
$aclRows
$aceRows | Select-Object -First 200 | Format-Table -AutoSize
```

- `$ace.IdentityReference.Value` 优先保留 SID 与名称；若只有显示名，记录为名称线索，后续用 G4 的本地 SID 对照。域组与未知 SID 不强行解析。
- 属主、属组、继承保护标志、ACE 顺序和 `Deny` 都是独立字段；某个字段为空记为 `未返回`，不当作“无 ACL”。
- 共享路径是非 NTFS（如 FAT/exFAT）或非文件系统时，G3 记 `不适用` 或 `不确定`，并保留 G4 的卷/文件系统证据。
- 未解析、跨域、已删除账户或本地化名称仅表示解析受限，不能据此定性为恶意账户。

### 3.5 G4 路径链、重解析点、身份与有效访问线索（12 秒 / 8 探针）

从共享路径向上检查至卷根，最多取 20 个节点且深度不超过 16；检查对象存在性、属性、是否重解析点、父目录 ACL、属主、继承与路径类型。`Get-SmbShare.Path` 只当原始配置路径，最终解析对象需单独核实。只记录重解析线索；不无界跟随，不越过本地卷边界，不访问 UNC 目标。

```powershell
$pathRows = New-Object System.Collections.ArrayList
foreach ($s in ($targets)) {
  if ($s.Path -like '\\*') { continue }
  $p = $s.Path
  $depth = 0
  while ($p -and $depth -lt 20) {
    try {
      $item = Get-Item -LiteralPath $p -Force -ErrorAction Stop
      [void]$pathRows.Add([pscustomobject]@{
        Share = $s.Name; Depth = $depth; Path = $p
        Attributes = [string]$item.Attributes
        ReparsePoint = (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)
        LinkType = $item.LinkType
        Target = $(if ($item.LinkType) { $item.Target } else { $null })
      })
      $parent = Split-Path -LiteralPath $p -Parent
    } catch {
      [pscustomobject]@{ Share = $s.Name; Depth = $depth; Path = $p; State = '无权限或未检查'; Message = $_.Exception.Message }
      break
    }
    if ([string]::IsNullOrEmpty($parent) -or $parent -eq $p) { break }
    $p = $parent
    $depth++
  }
}
$pathRows | Select-Object -First 20 | Format-Table -AutoSize
```

```powershell
$roots = @($targets | ForEach-Object { [IO.Path]::GetPathRoot($_.Path).TrimEnd('\') } | Sort-Object -Unique)
Get-CimInstance Win32_LogicalDisk -ErrorAction Stop |
  Where-Object { $_.DeviceID -in $roots } |
  Select-Object DeviceID, FileSystem, DriveType, VolumeName
```

```powershell
$me = [Security.Principal.WindowsIdentity]::GetCurrent()
$me.Groups | Select-Object -First 20 @{ n = 'SID'; e = { $_.Value } }
Get-LocalUser -ErrorAction Stop | Select-Object -First 50 Name, Enabled, SID
Get-LocalGroupMember -Group 'Administrators' -ErrorAction SilentlyContinue |
  Select-Object -First 50 Name, ObjectClass, PrincipalSource,
    @{ n = 'SID'; e = { if ($_.SID) { $_.SID.Value } else { $null } } }
```

- 卷/文件系统读不到时写 `不确定`；`GetVolumeInformation` 结果需与卷设备对应，不能只凭驱动器字母匹配。
- 重解析点可能造成循环或跨界；只记录 `ReparsePoint`、`LinkType`、`Target` 线索并在报告中标 `不确定`。需要解析目标时先确认目标仍在本机卷内，再做一次有界核对。
- 身份部分只说明当前令牌、本地 SID/组与可验证的线索。域组、外部林、未知 SID、Administrators 组归属与非提升令牌之间的差异均须注明；**有效访问**缺少实际访问检查或完全令牌模拟证据时不得写成确定结论。
- UAC 分裂令牌：同一管理员账号在提升与非提升会话中的令牌能力不同；不要把“组里有 Administrators”直接写成“当前会话有管理员权限”。
- 本地账号/组清单最多 50 条；当前令牌组最多 20 条；发现列表截断时标 `超时或部分完成`。

#### G4.5 凭据冲突与多身份映射线索

在 G4 剩余预算内，只读当前用户可见的非秘密连接、映射和保存凭据目标元数据，并与 G6 的脱敏会话汇总交叉；不验证口令、不访问远端 UNC、不建立连接、不读取或导出秘密。连接、映射、`cmdkey /list` 和 SMB Operational 事件查询各计 1 个顶层探针，余量不足时按预算跳过并标记，不追加组预算。

```powershell
# 原始对象只留在内存；禁止输出原始 cmdkey 文本、ServerName、UserName、RemotePath。
$conn = @(); $map = @(); $credRaw = @(); $credTargets = @()
try { $conn = @(Get-SmbConnection -ErrorAction Stop | Select-Object -First 50) }
catch { [pscustomobject]@{ Probe = 'SMB connection'; State = '无权限或未检查'; Reason = $_.Exception.Message } }
try { $map = @(Get-SmbMapping -ErrorAction Stop | Select-Object -First 50) }
catch { [pscustomobject]@{ Probe = 'SMB mapping'; State = '无权限或未检查'; Reason = $_.Exception.Message } }
try {
  $credRaw = @(& cmdkey.exe /list 2>&1)
  $credTargets = @($credRaw | Where-Object { $_ -match '^\s*(Target|目标)\s*:' } | Select-Object -First 20)
} catch { [pscustomobject]@{ Probe = 'cmdkey'; State = '无权限或未检查'; Reason = $_.Exception.Message } }

$events = @()
$eventErrors = @()
$since = (Get-Date).AddHours(-24)
foreach ($log in @('Microsoft-Windows-SMBClient/Operational','Microsoft-Windows-SMBServer/Operational')) {
  if ($events.Count -ge 30) { break }
  try {
    $events += @(Get-WinEvent -FilterHashtable @{ LogName = $log; StartTime = $since } -MaxEvents (30 - $events.Count) -ErrorAction Stop)
  } catch {
    $eventErrors += [pscustomobject]@{ Channel = $log; State = '未检查'; Reason = [string]$_.Exception.Message }
  }
}

# 身份与目标的关联只在内存中完成；报告只输出脱敏聚合和线索，不输出原始对象。
[pscustomobject]@{
  SmbConnectionCount = $conn.Count
  SmbMappingCount = $map.Count
  SavedCredentialTargetCount = $credTargets.Count
  SmbEventCount = @($events | Where-Object { $_ -is [System.Diagnostics.EventLogEntry] }).Count
  SmbEventState = $(if ($eventErrors.Count -eq 0) { '已检查' } else { '部分完成或未检查' })
} | Format-List
$eventErrors
```

- 判定只能用“多源交叉线索”：同一服务器/共享出现多个映射或身份、当前连接身份与保存凭据目标不一致、G6 会话汇总出现多身份线索，或 24 小时 SMB Operational 错误事件与上述对象/时间线相符。至少两组相互独立的证据才写“凭据冲突线索待核验”，单条 `cmdkey` 条目、单次登录失败或仅一个映射不能定性为冲突。
- `cmdkey /list` 只提供非秘密目标元数据，不能验证口令是否有效；“存在保存凭据”不等于“当前正使用”或“发生攻击”。用户名、域、服务器/共享、映射路径和目标名只在内存中关联，报告写脱敏计数、类型或线索，不写原始值。
- 空结果、无权限、工具缺失、日志通道不存在、本地化解析失败、查询超时必须分别记录，不得写成“无凭据冲突/无事件”。连接、映射、凭据目标或事件被截断时按 `超时或部分完成` / `部分完成(reason=limit)` 上报。
- 禁止用 `net use`、`New-SmbMapping`、`Remove-SmbMapping`、`cmdkey /add`、`cmdkey /delete`、`Test-Path \\server\share` 或口令验证来做“确认”；禁止读取/导出密码、哈希、DPAPI blob、LSA secret、SAM/SECURITY 秘密或凭据库原始存储。删除映射、删除保存凭据、重建映射或调整 SMB 配置都退出 L0，按第 5 节分级、授权闸门与回滚条件执行。

### 3.6 G5 SMB 服务端/客户端安全配置（10 秒 / 7 探针）

只读查看 SMB1/SMB2、签名、加密、阻止未加密访问、来宾/空会话线索以及服务端与客户端的差异。以当前 PowerShell 5.1 和 OS 实际返回属性为准，不伪造属性名；不建立 SMB 连接，不测试远程主机。

```powershell
$srv = Get-SmbServerConfiguration -ErrorAction Stop
$srv.PSObject.Properties |
  Where-Object { $_.Name -in @('EnableSMB1Protocol','EnableSMB2Protocol','RequireSecuritySignature','EnableSecuritySignature','EncryptData','RejectUnencryptedAccess','EnableInsecureGuestLogons','EnableLeasing','EnableMultiChannel','AutoShareServer','AutoShareWks') } |
  Select-Object Name, @{ n = 'Value'; e = { $_.Value } }
$cli = Get-SmbClientConfiguration -ErrorAction Stop
$cli.PSObject.Properties |
  Where-Object { $_.Name -in @('EnableSMB1Protocol','EnableSMB2Protocol','RequireSecuritySignature','EnableSecuritySignature','EncryptData','EnableInsecureGuestLogons') } |
  Select-Object Name, @{ n = 'Value'; e = { $_.Value } }
Get-WindowsOptionalFeature -Online -FeatureName SMB1Protocol -ErrorAction Stop |
  Select-Object FeatureName, State
```

- SMB1 状态的 `Get-WindowsOptionalFeature` 可能需要提升令牌；权限不足时标 `无权限`，不把它当作已关闭。
- 服务端配置与客户端配置分开记录；某字段缺失写 `属性不可用`，不推断“禁用”。
- 不将 SMB 签名/加密设置单独扩展为整机安全结论；未授权的 SMB 配置改动按 L3/L4 提案处理。

### 3.7 G6 会话、打开文件与共享使用状态（8 秒 / 5 探针）

获取共享会话与打开文件摘要，各最多 50 条；只保留共享名、计数、协议/加密/签名、会话/打开文件数量等最小必要字段。远程客户端名、用户名和打开文件完整路径在输出前脱敏。

```powershell
$sessions = @(Get-SmbSession -ErrorAction Stop |
  Select-Object -First 50 ClientComputerName, ClientUserName, NumOpens, Dialect, Encrypted, Signed)
$opens = @(Get-SmbOpenFile -ErrorAction Stop |
  Select-Object -First 50 ShareName, ScopeName, ClientComputerName, ClientUserName, Path)
$sessions | Select-Object @{ n = 'Client'; e = { '<redacted>' } },
  @{ n = 'User'; e = { '<redacted>' } }, NumOpens, Dialect, Encrypted, Signed
$opens | Select-Object ShareName, ScopeName, @{ n = 'Client'; e = { '<redacted>' } },
  @{ n = 'User'; e = { '<redacted>' } }, @{ n = 'Path'; e = { '<redacted>' } }
```

- 会话和打开文件是瞬时线索；服务已停止、无会话或清单为空都不能推出“没有访问”或“没有威胁”。
- 会话/打开文件查询受权限影响；无权限时保留错误类型。不要把客户端主机名/用户名/打开文件路径写进报告正文。
- 会话/打开文件数超过 50 时标记截断，只保留汇总，不继续扩大读取。

### 3.8 G7 异常共享、路径、重解析点与暴露面交叉（13 秒 / 7 探针）

把 G1–G6 的有限证据做交叉，优先寻找：默认管理共享与隐藏共享、共享路径在卷根或高风险系统目录、UNC/非本地路径、缺失路径、宽带共享权限、宽带 NTFS ACE、异常继承/显式 Deny、未解析 SID、重解析点、非 NTFS 路径，以及 LanmanServer/445 监听与远程访问线索。只列线索，不把默认共享、隐藏名或宽权限直接定性为恶意。

```powershell
$broadNames = @('Everyone','BUILTIN\Users','NT AUTHORITY\ANONYMOUS LOGON','NT AUTHORITY\Authenticated Users','Guest')
$sharePerms | Where-Object {
  $_.AccountName -in $broadNames -or $_.AccountName -match 'S-1-(1-0|5-7|5-11)'
} | Select-Object -First 200
$shares | Where-Object { $_.Name -like '*$' -or $_.Name -in @('ADMIN$','C$','IPC$') } |
  Select-Object Name, ShareType, Path
Get-Service LanmanServer -ErrorAction SilentlyContinue | Select-Object Name, Status, StartType
Get-NetTCPConnection -State Listen -LocalPort 445 -ErrorAction SilentlyContinue |
  Select-Object -First 10 LocalAddress, LocalPort, State, OwningProcess
```

- 默认管理共享（`ADMIN$`、盘符共享、`IPC$`）是 Windows 自带线索，记录启用状态、路径和共享类型；是否构成风险要结合权限、暴露面与业务基线。
- `Everyone`、`Users`、`Anonymous Logon`、`Authenticated Users`、`Guest` 等要结合真实 SID、匿名登录策略、NTFS ACL、网络入口与数据敏感度；不能单凭名称下入侵结论。
- 共享权限或 NTFS ACL 宽并不等于已发生越权；报告用“关注/待核验”程度，不将线索提升为确定风险。
- 本组不重复做网络扫描或深度安全审计；防火墙/入站远程入口需与 `ops-win-security-audit` 的 G7 交叉引用。

### 3.9 G8 交叉验证、汇总与盲区（10 秒 / 7 探针）

核对同一对象的共享类型、路径、共享权限、NTFS ACL、属主/继承、路径链、卷类型和状态，处理“同一对象多视图不一致”的情况。汇总优先级、盲区、未检查原因与变更提案；不得为补齐证据而绕出 L0 边界或扩大对象范围。

- 远程访问线索需把共享权限、NTFS ACL、账号/令牌、服务与网络可达性并列；本地访问线索主要看文件系统 ACL、令牌、特权与对象类型。
- 共享路径存在但 ACL 读失败、共享权限可读但 NTFS 不可读、对象是重解析点或路径为 UNC 时，保留每条证据的状态；不用一条成功覆盖另一条失败。
- `Get-Acl` 成功不等于有效访问已证实；需要写出未验证的组、令牌、条件 ACE、UAC 分裂和域上下文。
- 只写“正常基线”需同时满足：关键查询成功、范围明确、证据完整、盲区已列出；否则按 `不确定` 或 `超时或部分完成` 报告。
- 汇总时保留原始对象名、路径线索、SID、共享权限与 ACE 摘要（脱敏后）以及证据索引；不将未执行的动作写成结果。

---

## 4. 判定与交叉验证

### 4.1 访问层次

| 访问方式 | 需要看什么 | 本技能的边界 |
|---|---|---|
| 远程 SMB 访问 | 共享级权限 + NTFS ACL + 账号/令牌/登录 + SMB 服务 + 网络与防火墙 + SMB 配置 | 只读取本机两套权限与配置；不实际建立远程连接 |
| 本地控制台/进程访问 | 文件系统 ACL/属主/继承 + 当前令牌/组/特权 + UAC 提升状态 + 对象类型 | 只给当前令牌线索；不会用其他身份模拟 |
| 管理共享/默认共享 | 共享类型、默认性、路径、共享级权限、NTFS ACL、服务与暴露面 | 默认性不等于风险；只列线索 |
| IPC/Printer 等非文件共享 | 共享类型、用途与相关服务/权限 | 不套用文件共享 ACL；标 `不适用` 或单独说明 |
| 凭据冲突/多身份映射 | SMB 连接/映射、非秘密保存凭据目标元数据、有界 SMB Operational 事件、G6 会话汇总（不得读取秘密） | 只读线索；不验证口令、不建立远端连接、不读凭据秘密或原始存储 |

### 4.2 必须并列判定的条件

1. **共享权限与 NTFS ACL 是两层**：远程访问受两层共同影响；本地访问不以共享级权限为门禁。共享权限 `Allow` 与 NTFS `Allow` 不按并集算有效权限。
2. **允许与拒绝**：显式/继承 ACE 的适用对象、继承标志、传播标志、ACE 顺序和显式 Deny 必须一起看；不要只看某一条 Allow。存在冲突或条件不确定时用 `不确定`。
3. **身份解析**：本地账号、组、SID 与域名/外部林 SID 要分开；未解析 SID 不等于恶意或已删除账号。
4. **属主与特权**：属主、Administrators、Backup Operators、备份/恢复特权、SeRestorePrivilege 等会影响实际结果；不要把“属主”当作“拥有全部访问权”。
5. **有效访问**：没有访问检查 API、完整令牌/组展开或实际测试时，只写“当前令牌下可能/受限”，不写“已验证 getUserEffectiveAccess”。
6. **路径与对象类型**：共享路径可能是重解析点、环境变量结果、挂载点或非 NTFS 卷；`Get-SmbShare.Path` 与最终对象、父目录权限分开记录。
7. **状态与严重度分离**：异常只在命令成功执行且证据明确时使用；“关注/高疑点”不自动等于入侵。无权限、工具缺失、超时与未检查分别报告。
8. **凭据与多身份映射**：连接、映射、保存凭据目标元数据、G6 会话汇总和 SMB Operational 事件必须至少两组独立来源相互印证；单一来源只能写“不确定/待核验线索”。错误码与事件是线索，不是根因定论。
9. **凭据元数据最小化**：`cmdkey /list`、SMB 连接/映射中的身份、服务器、共享和路径只在内存中关联；报告只保留脱敏计数与线索类型，不得保存或复制原始 `cmdkey` 输出、凭据目标或秘密。

### 4.3 交叉验证顺序

1. 先确认 G0 平台/令牌/工具/服务；若 Server 或非 Windows 桌面，写未覆盖边界。
2. 确认 G1 对象清单并核对共享类型、路径存在性与本地/UNC 属性。
3. 对同一文件共享并列 G2 共享权限与 G3 NTFS ACL/属主/继承；失败项保留状态。
4. 用 G4 检视路径祖先链、重解析点、卷类型、当前令牌 SID/组线索和 UAC 状态；在 G4 剩余预算内运行 G4.5，只保留非秘密连接/映射/凭据目标元数据与 SMB Operational 事件的脱敏摘要。
5. 用 G5 检视 SMB 服务端/客户端差异，用 G6 看会话和打开文件，用 G7 列异常/宽权限/暴露面交叉线索；G4.5 的连接/映射/凭据目标摘要与 G6 会话汇总、有界事件时间线交叉后再下结论。
6. G8 生成“已验证证据/待核验线索/盲区”，再决定 L0 补证、专项分流或 L1–L4 变更提案。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

### 5.1 风险分级

| 级别 | 本技能动作示例 | 必须满足 |
|---|---|---|
| **L0** | G0–G8 只读查询、只读 ACL/共享/会话读取、脱敏报告和受控证据摘要 | 默认授权；保持共享、ACL、服务与配置原样 |
| **L1** | 受控导出/备份证据文件（例如将共享权限、ACL 字段或 SMB 配置摘要保存到专用目录），不修改系统配置 | 受控目录、访问限制、哈希/清理计划；按 `ops-change-safety` 流程 |
| **L2** | 低影响单对象加固：为已确认对象追加/移除一条显式非继承 ACE，或仅删除当前用户一条已确认 SMB 映射（不删除保存凭据且可重建），可立即回退且不影响登录/远程入口 | 精确对象、备份、三道闸门、独立复验；不带通配符 |
| **L3** | 共享权限变更、继承/属主变更、共享增删、路径/重解析点相关修复、SMB 服务端配置或远程访问相关策略变更；删除/重建保存凭据、持久映射、SMB 客户端配置或指定会话 | 精确对象、变更单、快照/备份、回滚、人工最终授权；影响远程入口时使用带外控制台 |
| **L4** | 对 Everyone/Anonymous 全面开放、全局放宽 ACL、删除默认管理共享、启用 SMB1/关闭签名或加密、远程管理面或防火墙的无带外变更、批量/无界 ACL 更改；批量清凭据、跨用户清会话或批量改 SMB 安全配置 | 带外控制台 + 已验证快照/恢复点 + 可取消延时回滚 + 用户复述目标与风险 + 现场双确认；默认只生成提案 |

- 级别存在歧义时按更严格者处理；管理员权限不等于已获用户授权；第 3 节的命令组本身不授权任何写入。
- `Get-Acl` 读取是 L0；把 ACL 写成文件是 L1 受控导出，不混在只读探针中。工具、模块、服务或远程入口的写入都退出 L0。
- 凭据冲突清理：仅删除当前用户一条已确认映射且不删除保存凭据，按 L2；删除/重建保存凭据、持久映射、SMB 客户端配置，或关闭指定会话，按 L3；批量清凭据、跨用户清会话、改 SMB1/签名/加密/来宾或远程入口，按 L4。至少要写明对象、当前值/目标值、备份、回滚和人工授权。
- 口令、哈希、DPAPI blob、LSA secret、凭据库原始存储等秘密不能备份或恢复；删除保存凭据后只能由用户在受控会话重新输入。回滚只能恢复非秘密映射/配置元数据、重建连接并确认用户重新输入成功，不得写成“秘密已恢复”；删除映射导致共享访问或登录异常时立即停止并回滚已备份元数据。

### 5.2 三道闸门

1. **核对校验**：重新核对当前用户/令牌、目标对象、共享类型、路径、SID、共享权限、NTFS ACL、属主/继承、祖先链和重解析点；核对当前值、目标值、影响面、影响用户与回滚入口。
2. **危险操作确认**：形成完整变更单，写明对象、级别、证据、影响、维护窗口、备份路径/哈希、快照、延时回滚任务、复验标准与失败后果；L3/L4 先说明恢复条件。
3. **人工最后授权**：暂停并等待用户明确授权本次精确对象和动作；授权只覆盖本次，对象含糊或回复与提案不匹配时继续按未授权处理。

### 5.3 高危确认与停止条件

- 涉及远程访问面时，确认带外控制台当前位于修改路径之外，且不会依赖将要变更的共享、SMB、RDP、WinRM、SSH 或防火墙入口。
- 涉及共享清空、权限放开、Everyone/Anonymous 变更或删除默认管理共享时，确认数据与用户影响；涉及路径/重解析点时，先确认目标对象与真实解析路径。
- 涉及凭据删除/重建或映射清理时，先确认用户能在受控会话重新输入，且变更不会影响其他会话或服务账户；不得用登录尝试或口令验证来“确认”。备份只含非秘密元数据，失败后的恢复仍须用户重新输入和独立复验。
- 缺少已批准备份/快照/带外控制/回滚时，保留提案与 `未执行/待确认`；不在原会话上继续叠加第二个高风险动作。
- 失败即停：权限不足、读 ACL 异常、继承意外、对象类型不符、远程入口依赖或访问检查失败时，回滚当前唯一对象，不把未执行或回滚失败写成成功。

---

## 6. 远程/管理面保护与变更顺序

本技能默认只读；只要后续动作会影响共享访问、SMB 服务、防火墙入站或远程管理面，就按以下顺序准备与执行，避免把操作者锁在机器之外。这里讨论的是已获人工授权并进入 `ops-change-safety` 流程后的变更；L0 报告不执行这些步骤。

1. **保存 L0 基线**：先完成 G0、G1、G2、G3、G4/G4.5、G5、G6、G7，保存共享清单、共享权限、NTFS ACL、SMB 配置、凭据冲突线索摘要与远程入口基线。基线缺失时只写提案。
2. **准备带外控制台**：确认控制台不依赖将要修改的 SMB、RDP、WinRM、SSH、共享访问或防火墙入站路径；可以是虚拟化控制台、物理/KVM 控制台或其他已确认独立的本地通道。把“带外控制台可用”写进变更单，并在开始前验证一次。
3. **创建/核对快照与恢复点**：动态测试 VM 使用命名快照 `pre-win-share-acl`；生产变更准备已验证的恢复点或系统备份。快照/恢复点名称、创建时间、容量与恢复测试结果都要记录。
4. **注册可取消的延时回滚**：为本次唯一对象准备可取消的回滚任务或自动回滚计划，记录任务身份、权限、参数、触发时间、取消方式与日志路径。回滚任务不得依赖被修改的共享、SMB 或远程入口；执行前验证它能被查询和取消。
5. **保留旧对象并做精确差异**：保留旧共享配置、共享级权限、ACL/属主/继承和 SMB 配置的备份；列出新旧精确差异。一次只改一个对象、一个变量，不做“顺手清理”或批量批处理。
6. **变更后独立复验**：通过带外控制台和独立管理员会话核对共享存在性、共享权限、NTFS ACL、属主、继承保护、SMB 服务与原访问入口；原操作会话只作补充证据，不能作为唯一验证。远程 SMB 访问测试仅在已授权的隔离环境进行。
7. **成功/失败收口**：失败即停并回滚当前唯一对象，不在失败对象上叠加第二个变更；成功后保留规定观察时间，确认回滚任务已取消/已删除，保留必要证据与变更记录，清理测试对象。

远程入口特别约束：

- 修改共享权限或共享路径前，确认不会移除自己或运维依赖的访问路径；涉及远程管理面时，保留一个独立管理员登录通道。
- 变更防火墙/远程管理配置属于 L3/L4 的高影响范围，必须使用带外控制台；本技能只读取共享/ACL 证据，不进行此类修改。
- 变更 SMB1、签名、加密、来宾访问或空会话设置属于 L3/L4；不要把它当作“普通加固”直接套用。是否需要变更应由安全基线、兼容性评估和人工授权决定。
- 删除保存凭据或清理映射前，确认用户能在受控会话重新输入，且不会影响其他会话、服务账户或独立访问路径；只重建本地映射与配置元数据，不通过远端 UNC 建连测试口令，秘密无法备份恢复。
- 如果用户要求“立刻生效”“直接清空共享”，仍然先把对象、级别、影响、备份、带外和回滚条件写清；高风险操作进入 L4 确认，未获授权就保留提案。

---

## 7. 备份、回滚与复验

### 7.1 备份对象

- **共享配置**：每个文件共享的名称、ScopeName、Path、Description、ShareType、ConcurrentUserLimit、EncryptData、CachingMode、FolderEnumerationMode 等当前可读字段；记录采集时间、来源模块和截断情况。
- **共享级权限**：每个共享的账号/组、AccessControlType、AccessRight，保留顺序与来源（本地账户、组或 SID）。遇到未解析 SID 要保留原始字符串，不替换成猜测名称。
- **NTFS ACL**：对本地共享路径读取 `Get-Acl -LiteralPath`，保存精确 SDDL/ACL：Owner、Group、DACL、ACE 顺序、继承保护标志、继承/传播标志、`IsInherited`、`AccessControlType`。同时记录卷标、文件系统、采集时间和 SHA256。
- **SMB 配置**：SMB 服务端/客户端当前可读配置摘要、SMB1 功能状态及读取权限状态。
- **SMB 映射与保存凭据元数据**：当前用户可见的 SMB 连接/映射的本地路径、远端目标、状态、连接类型和保存凭据目标元数据（仅非秘密字段）；只写入受控备份目录并记录哈希。不要把 `cmdkey /list` 原始输出写入文件；不保存口令、哈希、DPAPI blob、LSA secret、凭据库原始存储/导出或任何秘密。
- **远程入口**：共享/ACL 变更可能影响的远程管理入口、服务状态与带外控制可用性记录。
- 原始备份含配置细节，只放受控目录；不保存口令、哈希、密钥、DPAPI blob、LSA secret、TPM owner auth、恢复密钥、凭据库原始存储或导出；非秘密目标元数据仅按上一条最小化保存。

### 7.2 受控备份示例（仅在已批准的 L1 阶段使用）

下面代码中的占位符必须在人工确认对象后替换；这段代码会创建文件，属于 L1 受控导出，不是 L0 探针。

```powershell
$runId = '<UTC>-<ID>'
$backupRoot = Join-Path $env:ProgramData 'ops-win-share-acl\backups'
$backupDir = Join-Path $backupRoot $runId
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

$shareName = '<SHARE_NAME>'
$share = Get-SmbShare -Name $shareName -ErrorAction Stop
$share | ConvertTo-Json -Depth 4 |
  Set-Content -LiteralPath (Join-Path $backupDir 'share.json') -Encoding UTF8
Get-SmbShareAccess -Name $shareName -ErrorAction Stop |
  Select-Object AccountName, AccessControlType, AccessRight |
  Export-Clixml -LiteralPath (Join-Path $backupDir 'share-permissions.xml')

$localPath = $share.Path
if ($localPath -and $localPath -notlike '\\*') {
  $acl = Get-Acl -LiteralPath $localPath -ErrorAction Stop
  $sddlPath = Join-Path $backupDir 'ntfs-acl.sddl'
  [IO.File]::WriteAllText($sddlPath, $acl.Sddl, (New-Object System.Text.UTF8Encoding($false)))
  Get-FileHash -Algorithm SHA256 -LiteralPath $sddlPath
}
```

- 备份目录创建后按环境既定受控目录策略限制访问；如需额外改 ACL，按 L1 变更处理并留审计记录。
- 备份完成后重新读取并核对关键字段；哈希文件与原始文件一同保存。备份不可读、哈希不符或对象不一致时，不进入写入阶段。
- 凭据相关变更的备份只保留非秘密映射/配置和目标元数据索引，绝不保存 `cmdkey` 原始输出或秘密；回滚时由用户在受控会话重新输入保存凭据，不能把恢复秘密当作回滚步骤。

### 7.3 回滚原则

- **共享配置**：按备份中的精确对象恢复；需要重新创建共享时，先核验该共享当前不存在或只存在已批准的变更，再按原名称、路径、类型、并发与属性恢复。共享级权限按备份逐条恢复，核对 Allow/Deny 与账号/SID。
- **NTFS ACL**：使用精确恢复，不用 `icacls /reset`、通配符或全盘递归重置。可将备份 SDDL 转回 ACL 对象后应用到同一本地对象；属主、继承保护、DACL 顺序需一并核对。设置属主/特权操作需要相应权限，缺少权限时停止并报告。
- **SMB 配置**：只恢复变更单列出的精确属性，记录旧值/新值，不把“恢复默认”当成回滚。
- **SMB 映射与保存凭据**：按备份/变更单重建本地映射或客户端配置，恢复后由用户在受控会话重新输入保存凭据；不得导出、复制或猜测秘密，也不得用口令验证或远端 UNC 建连来“确认”。无法完成重输或独立复验时写明失败，不写成已恢复。
- **对象级回滚**：一次只回滚一个对象。回滚后再次读取共享权限、NTFS ACL、属主、继承标志和关键 ACE，确认恢复到变更前基线；若回滚失败，保留失败现场并升级，不叠加新的修复。

### 7.4 复验标准

1. 共享对象存在性、类型、路径与变更前/批准后的目标一致；没有未批准的共享、路径或重解析点变化。
2. 共享权限的账号/SID、允许/拒绝和权限级别与批准结果一致；已知显式 Deny 和继承状态清晰。
3. NTFS ACL 的 Owner/Group、继承保护、ACE 顺序与关键 ACE 与备份/目标一致；无意外扩权、无意外锁死。
4. LanmanServer 服务状态、SMB 配置与必要远程入口与变更单一致；带外控制台和独立管理员会话均可复核。
5. 未检查、无权限、工具缺失、超时或部分完成项已重新列出，没有被“验证成功”的表述覆盖。
6. 测试对象或临时共享已清理，回滚任务已结束/取消，证据和审计日志完整，无未授权的后续操作。
7. 凭据冲突相关变更后：确认映射/连接状态与批准结果一致，删除的保存凭据已由用户在受控会话重新输入并通过独立复核；报告和日志不含 `cmdkey` 原始文本、目标元数据、用户名/域、服务器/共享或映射路径；任一无法恢复时不写成功。

---

## 8. 报告与变更提案

### 8.1 报告结构

报告名 `share_acl-WIN-<DATE>.md`，上限 32 KiB 或 300 行，UTF-8 可读文本。推荐结构：

1. **结论卡**：一句结论（A–I 方向）、已验证证据、未验证项、下一步。
2. **8 状态汇总**：正常、异常、不确定、未检查、无权限、不适用、工具缺失、超时或部分完成的计数与范围。
3. **共享证据表**：共享名、类型、路径（脱敏）、共享权限摘要、NTFS ACL 摘要、属主/继承、采集状态。
4. **NTFS ACL/继承摘要**：关键 ACE、显式 Deny、未解析 SID、继承与传播标志；避免输出原始终极长 ACL。
5. **路径链与重解析点**：祖先链、卷/文件系统、重解析点线索与未确认目标。
6. **SMB 配置与使用摘要**：服务端/客户端差异、SMB1/签名/加密/来宾状态；会话与打开文件按脱敏摘要展示；凭据冲突线索只列脱敏连接/映射数量、多身份线索、保存凭据目标差异和 SMB Operational 事件时间线，不输出原始目标、用户名或 `cmdkey` 文本。
7. **交叉发现与盲区**：宽权限、默认/隐藏共享、未解析身份、无权限/工具缺失/截断、未检查项。
8. **L0–L4 风险分级与变更提案**（如有）。
9. **证据索引与哈希**：脱敏摘要、采集时间、对象数量、命令退出码与状态。
10. **引用与复现**：只读查询名、限制、错误类型、后续需补的证据。

### 8.2 报告用语约束

- 每条结论标明“已核实证据”“待核验线索”“盲区/未检查”；不把宽 ACL、默认共享、隐藏共享或普通会话写成入侵定论。
- “已检查的范围”与“整机结论”分开；无共享、无会话、空权限列表都只是当前采样结果。
- `Get-Acl` 成功不等于有效访问已验证；`Get-SmbShareAccess` 成功不等于 NTFS 权限安全。报告结尾明确未覆盖的域组、未知 SID、UAC 分裂、远程访问与文件系统限制。
- `<redacted>` 字段用于口令/哈希、令牌、凭据、远程客户端主机名/用户名、含用户名的路径段等；不在报告正文输出原始 `Get-SmbOpenFile.Path` 或 `Get-SmbSession` 客户端身份。
- 报告先给结论，再给证据表与附件索引；同一证据只引用一次，不在正文复制大段原始输出。
- 凭据冲突只写“多源交叉线索/待核验/未检查”及脱敏计数；不得输出 `cmdkey` 原始文本、原始目标/用户名/域、服务器/共享名、映射远端路径或任何秘密。空结果、无权限、工具缺失、通道缺失和解析失败必须分别写明，不能汇总成“无冲突”。

### 8.3 变更提案模板

| 字段 | 内容 |
|---|---|
| 对象 | 精确共享名/路径/SID/ACE/属性，或映射/保存凭据目标的脱敏引用；不用通配符 |
| 凭据恢复 | 删除/重建的映射或保存凭据目标、用户重新输入条件与独立复验方式；不保存或输出秘密 |
| 目的 | 要解决的访问或安全需求，关联证据编号 |
| 当前值 / 目标值 | 共享权限、NTFS ACE、属主/继承或 SMB 属性的精确差异 |
| 风险级别 | L0–L4；有歧义取更严格者 |
| 影响面 | 本地用户、远程访问、业务共享、登录/管理面、数据敏感度 |
| 备份与恢复 | 备份路径、哈希、快照/恢复点、验证方法 |
| 带外与回滚 | 带外控制台、可取消延时回滚、触发时间、取消方式 |
| 复验 | 变更后的对象级检查、独立管理员会话/带外复核 |
| 人工授权 | 待用户对本次精确对象和动作明确授权；未授权=未执行 |

---

## 9. 常见误判（28 条）

1. **共享存在就可访问**：忽略 SMB 服务、网络/防火墙、登录、共享权限和 NTFS ACL。
2. **把 `Get-SmbShareAccess` 当作 NTFS ACL**：共享权限与 NTFS 是两层不同对象。
3. **以为共享级权限也约束本地访问**：共享权限面向网络 SMB 访问，本地路径看文件系统 ACL。
4. **把共享权限和 NTFS 权限简单取并集**：远程访问看更严格的重叠结果，具体取决于账号、令牌和访问类型。
5. **看到共享权限 `Everyone=Allow` 就断定匿名可读**：还要看 guest/anonymous、登录与网络条件、NTFS 及服务状态。
6. **看到宽 ACL 就直接定性为越权或恶意**：宽权限可能是业务或系统默认，需结合数据敏感度与暴露面。
7. **只检查最终目录的 ACL**：祖先目录、共享路径链、遍历权限和继承都会影响结果。
8. **把 `Allow FullControl` 当成有效完全控制**：Deny、令牌、UAC、属主/特权与访问检查缺一不可。
9. **以为 `Deny Everyone` 后谁都打不开**：管理员/属主/备份恢复特权与本地上下文可能不同，且误配会锁死。
10. **在 ACL 中看到管理员账号名就认为整个管理员组都有该权限**：要看 SID、组归属、远程/本地令牌与 UAC 分裂令牌。
11. **认为管理员总是绕过全部 ACL**：是否可绕过取决于特权、访问路径与是否启用备份/恢复特权。
12. **把未解析 SID 当作已删除的恶意账户**：域离线、外部林或本地未解析都可能产生未知 SID。
13. **把对象属主等同于权限持有者**：属主身份与 ACL 授权不是同一概念。
14. **认为继承被禁用就没有权限**：显式 ACE 仍可存在，祖先链和其他组 ACE 仍需检查。
15. **读不到 ACL 就写“没有 ACL/没有风险”**：应区分无权限、对象缺失、工具缺失和未检查。
16. **把 `Get-Acl` 输出当作完整有效访问**：条件 ACE、中央策略、域组、令牌和实际访问检查未覆盖。
17. **把默认 `C$` / `ADMIN$` / `IPC$` 共享当作后门**：默认管理共享有既定用途，需看路径、权限和暴露面。
18. **把名称以 `$` 结尾的隐藏共享当作恶意**：隐藏只是共享名属性，需检查创建者、路径、权限和业务上下文。
19. **认为关闭 SMB1 或打开签名后所有 SMB 都安全**：加密、guest、空会话、NTLM、防火墙和 ACL 仍是独立面。
20. **把服务端 `Get-SmbServerConfiguration` 当成客户端配置或全部连接状态**：服务端/客户端、策略与实际会话是三组不同证据。
21. **把存在会话或打开文件当成攻击行为**：正常业务同样产生会话；会话是瞬时线索，需最小化保留并避免归因。
22. **把 `Get-SmbShare.Path` 当作最终解析路径**：环境变量、junction、symlink、挂载点等重解析线索都要检查后再判断。
23. **认为所有共享路径都有 NTFS ACL**：FAT/exFAT、非文件系统或其它卷类型可能不适用，需单独标注。
24. **看完只读报告就直接修改 ACL/共享权限**：任何 >L0 动作都需级别判定、精确对象、备份/回滚、三道闸门和人工授权。
25. **把 `cmdkey /list` 当密码、哈希或凭据导出工具**：它只提供非秘密目标元数据，不能验证或恢复口令；原始输出不得写入报告、仓库或磁盘。
26. **没有当前 SMB 连接就认为没有保存凭据**：连接是瞬时状态，保存凭据可能在但未连接；连接、映射、目标元数据和 G6 会话必须交叉，空结果、无权限、解析失败或通道缺失不能写成“无凭据冲突”。
27. **用 `net use`、`New-SmbMapping`、`cmdkey /add` 或访问 UNC 来“确认”凭据冲突**：这些动作建立连接、修改映射或凭据，属于 >L0；认证失败还可能触发锁定，不能用口令验证。
28. **认为删除凭据后能从备份恢复秘密**：备份只保存非秘密映射/配置元数据；删除或重建保存凭据后需用户在受控会话重新输入并独立复核，恢复不了就保留失败与待确认。

---

## 10. Windows 基线与环境约束

- 本技能针对 Windows 10/11 桌面版，按 PowerShell 5.1 兼容写法设计；当前测试资产为 Windows 10 Enterprise LTSC 2019，Windows 11 镜像当前不存在，Windows 11 未实测；Server 2022/2025 未覆盖。Server 专用共享栈、域控/AD/Entra 全局策略、DFS/NFS/Samba 与远程共享服务器不在本技能范围。
- 依赖 Windows 自带的 SmbShare、Security、本地账户、事件日志和文件系统能力；模块、cmdlet、`cmdkey.exe`、日志通道或 CIM provider 缺失时标 `工具缺失`，不安装模块、不改系统服务。
- `Get-SmbShare`、`Get-SmbShareAccess`、`Get-SmbConnection`、`Get-SmbMapping`、`cmdkey.exe`、`Get-WinEvent`、`Get-SmbSession`、`Get-SmbOpenFile`、`Get-SmbServerConfiguration` 及 `Get-Acl` 都可能受当前令牌/权限影响；区分当前令牌、提升管理员会话和对象访问错误。
- 路径使用 `-LiteralPath`，不越出本地卷边界；对重解析点只记录并限深，避免循环和跨界读取；不连接 UNC 远程路径，不建立一个共享映射。凭据只读白名单中的非秘密目标元数据与有界 SMB Operational 事件，不能导出原始 `cmdkey` 输出。
- 不依赖本地化文本解析；优先使用对象字段和 SID。`cmdkey /list` 和事件字段解析不稳定时记 `未检查(reason=parse)`。域组和未解析 SID 保留原始值并标 `不确定`；不要把名称替换成猜测。
- 不联网、不读取文件内容、不建立 SMB 连接、不读取 SAM/SECURITY/LSA 秘密、DPAPI blob、凭据库原始存储或恢复密钥；`cmdkey /list` 等白名单元数据只按最小必要在内存中处理。
- 报告默认用 `<TAG>` 代替主机名；会话的客户端名/用户名和打开文件路径按脱敏规则处理。报告与聊天只展示最小必要证据。
- 加载只授权 L0；任何共享、ACL、属主、继承、SMB 配置或远程入口写入都退出只读流程，按第 5 节分级与 `ops-change-safety` 执行。

---

## 11. 与其他技能的衔接

- **`ops-win-security-audit` G7**：安全审计只保留共享权限、凭据冲突线索与远程管理面的摘要；需要共享权限、NTFS ACL、路径链、重解析点或凭据/多身份映射深挖时进入本技能，避免两边重复执行相同读取。
- **`ops-win-host-triage` D14**：主机分诊给出共享/本地账户权限的系统级线索；发现共享不可达、ACL 异常、凭据冲突或多会话身份矛盾时，本技能读取精确共享权限、ACL 与凭据冲突上下文。需要全机安全态势时回到安全审计。
- **`ops-win-net-rescue`**：先区分网络可达性、路由、监听/防火墙与 SMB 层；本技能不把远程不可达直接归因于 ACL，也不进行远程连接测试。
- **`ops-win-service-manager`**：LanmanServer/LanmanWorkstation 服务异常、启动类型或服务配置由服务管理技能定位；这里只读取服务状态作为共享可用性的交叉证据。
- **`ops-change-safety`**：>L0 的共享、ACL、属主、继承、SMB 配置或远程入口变更交由变更安全技能；本技能提供对象、证据、级别、备份、回滚和复验条件，并由人工最终授权。
- **`ops-incident-report`**：正式事件记录、证据链与归档；本技能只生成脱敏的 L0 取证摘要和变更提案。
- **`ops-tool-selfcheck` / `ops-bug-triage`**：工具缺失、模块不可用、技能/工具故障分别交给工具自检或缺陷分流；本技能记录原始错误类型，不自行安装模块。
- **`ops-win-update-rescue`、`ops-win-adware-audit`、三个只读 provenance 技能**：更新/补丁、启动与可疑程序、服务/进程/任务来源是相邻的只读证据域；共享与 ACL 结论不替代它们的检查结果。

---

## 12. 测试摘要与引用

- 独立测试矩阵为 `docs/win-share-acl-test-matrix.md`，包含 T01–T14、W-04 动态结果与 DEF-W04-01 复测、统一夹具前缀 `ops-sa-test-`、快照 `pre-win-share-acl`、清理与残留核对要求。
- 当前状态：2026-12-25 W-04 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测，**部分完成、未全量 PASS**（实际快照 `pre-win-update-rescue`，预设 `pre-win-share-acl` 不存在）；P0 缺陷 DEF-W04-01 已修复（提交 `69d043e`）并于 2026-12-25 复测通过（G1–G4/T02–T05），整体仍未全量 PASS；无标准用户、Windows 11、Server 2022/2025，L1–L4 未执行；矩阵中的“通过标准”不代表动态 PASS。
- 本地自检结果：`tools/ops-verify.ps1` **2790 项全部通过**；`tools/verify.ps1 -Boot` **4/4 全部通过**；`git diff --check` 与文本/PS1 编码检查通过。本轮未执行 `git commit` / `git push`。
- 测试摘要：T01 干净基线与 L0 预算；T02 共享类型/路径；T03 共享权限；T04 NTFS ACL/属主/继承；T05 路径链/重解析点/非 NTFS；T06 身份与有效访问线索；T07 SMB 服务端/客户端配置；T08 会话/打开文件隐私；T09 无权限与工具缺失；T10 超时/预算/截断/探针上限；T11 L0–L4 与闸门；T12 备份/回滚/复验、快照与清理；T13 凭据冲突只读诊断（白名单、脱敏、有界事件、空结果/无权限不误报、禁止建连）；T14 多会话/凭据冲突清理与边界验证（分级、授权闸门、回滚、秘密不备份、用户重输）。
- 规范引用：`OPSskill/common/ops-change-safety/SKILL.md`、`OPSskill/common/ops-incident-report/SKILL.md`、`OPSskill/win/ops-win-security-audit/SKILL.md`、`OPSskill/win/ops-win-host-triage/SKILL.md`；本技能报告命名 `share_acl-WIN-<DATE>.md`，证据/备份位于 `%ProgramData%\ops-win-share-acl\`。
- 已知边界：不覆盖 Windows Server 2022/2025 共享池、DFS/NFS/Samba、AD/Entra 全域策略、跨机访问或远程文件服务器；不执行任何共享/ACL/SMB 写入。需要修改时只生成 L1–L4 变更提案并等待人工授权。

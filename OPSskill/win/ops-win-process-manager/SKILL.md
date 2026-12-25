---
name: ops-win-process-manager
description: "Windows 进程管家（Windows进程管家.skill / WindowsProcessManager.skill；ops-win-process-manager；Windows 10/11 桌面版，PowerShell 5.1 基线）：针对单个进程、同名多实例、进程树、资源占用、无响应、句柄/线程与结束进程前的风险评估，按 G0–G8 做 90 秒、顶层探针 ≤60 条的 L0 只读取证，并给出 L0–L4 处置门禁、三道闸门、高危确认、带外控制台、VM 快照与延时回滚建议。总预算 90 秒、8 个统一状态、输出截断与 <redacted> 脱敏；Windows Server 2022/2025 未覆盖，当前没有 Windows 11 镜像。加载仅授权 L0；终止、重启、挂起、改优先级/亲和性或修改服务配置均须退出只读流程并按 L1–L4、三道闸门和人工最后授权处理。仅在用户点名 Windows进程管家.skill / WindowsProcessManager.skill / ops-win-process-manager，或明确询问进程卡死、高 CPU/内存/句柄/线程、同名多实例、进程树、无法结束、结束进程前风险评估时加载正文。"
---

# Windows 进程管家（ops-win-process-manager）

## 这是什么

这是一份 **Windows 10/11 桌面本机实时进程的 L0 只读诊断与受控处置门禁技能**。它不是任务管理器的替代按钮，而是一套先取证、再分级、最后才形成变更提案的流程，回答四个问题：

1. 哪个进程、哪个 PID、哪次启动的实例正在占用资源或影响响应？
2. 它是谁：路径、命令行、所有者、父链、会话、签名、服务映射是什么？
3. 它为什么表现异常：资源趋势、响应性、事件、线程/句柄/模块线索相互印证到什么程度？
4. 下一步是观察、L0 补证、分流给来源/性能/服务/安全技能，还是提出带备份、回滚和复验的 L1–L4 变更？

它**只处理本机**，不远程扫描、不连接其他主机、不读进程内存、不生成进程 dump、不加载驱动、不批量结束进程，也不改服务配置、注册表或安全策略。`Windows Server 2022/2025 未覆盖`；当前没有 Windows 11 镜像可用于动态测试，Windows 11 未实测，Windows 10 的结果不得外推为 Windows 11 通过。

- **加载即授权 L0**：只读查询、有界采样、事件读取、签名验证、有限模块/线程枚举、脱敏、受控证据保存与报告；不需要先问“可以开始吗”。只读不等于授权处置。
- **结论先行**：第一段写方向、已验证证据、未验证项与下一步；命令、原始输出和长证据放后面。
- **证据带状态**：每个组、关键子项与最终汇总都使用 8 个统一状态；空结果、读受限、工具缺失、超时和部分完成分别标记。
- **PID 必须绑定启动时间**：报告引用目标时写成 `PID + StartTime + Path` 三元组，避免 PID 复用导致误判或误操作。
- **只读阶段保持现场原样**：不结束/挂起/恢复进程，不调用 `CloseMainWindow` 造成退出，不改变优先级、亲和性、工作集、服务、注册表或启动项；L0 不安装工具。
- **处置不自动升级**：结束进程、结束进程树、重启服务宿主与重启系统都是改变现场的动作，必须退出 L0 并走第 5 节的分级与闸门。
- **报告与证据**：报告命名 `win_process_manager-<TAG>-<YYYY-MM-DD>.md`；受控证据目录 `%ProgramData%\ops-win-process-manager\evidence\<UTC>-<ID>\`；备份目录 `%ProgramData%\ops-win-process-manager\backups\<UTC>-<ID>\`。报告与聊天只保留最小必要证据；原始输出不进入仓库、公开报告或聊天正文。`<TAG>` 使用 `WIN` 或不含用户名、完整主机名、真实邮箱的非敏感标签。
- **加载范围**：仅在点名 `Windows进程管家.skill` / `WindowsProcessManager.skill` / `ops-win-process-manager`，或用户明确询问单个进程卡死、高 CPU/内存/句柄/线程、同名实例、进程树、结束进程前风险、进程级响应问题时加载。整机性能、开机慢、进程来源、服务配置、安全基线与蓝屏 dump 分析分别交给对应专项技能；本技能只保留必要的进程级交叉摘要。

---

## 1. 结论卡与分流

先写固定格式的一句话结论：

> **结论**：方向 `<A–H>`；已验证：`<PID + StartTime + 1–2 条可复核证据>`；未验证：`<无权限、工具缺失、未检查或不确定项>`；下一步：`<L0 补证、分流、观察或 L1–L4 处置提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 未见明显异常** | 目标进程存在、身份稳定、资源与响应性在证据范围内，当前只看到低风险峰值 | G1/G2/G3/G4/G5/G6 的关键项完整，事件无关联线索 | 说明观察窗口和盲区；继续观察或按用户需求做专项下钻 |
| **B. 单个用户态非关键进程高资源** | 只在受控范围内显示高 CPU、内存、I/O、句柄或线程，尚未证明卡死或泄漏 | G1 资源 Top 榜 × G2 身份 × G3 两次趋势 × G4 树 | 先补 L0 证据；可观察，必要时形成 L2 正常关闭提案 |
| **C. 应用无响应/卡死** | `Responding` 异常、窗口无回应，或事件/用户现象指向等待 | G2 目标 × G3 `Responding`/CPU × G5 1000/1001/WER × G7 线程线索 | 先区分 UI 等待、I/O 阻塞、进程已退出；L2 `CloseMainWindow` 提案需提醒未保存数据 |
| **D. 进程树/子进程残留或结束受阻** | 父子关系不清、子进程持续、结束父进程后仍有残留或 PID 复用线索 | G1 父子 PID × G2 启动时间 × G4 树形 × G3 存活状态 | 限定树节点/深度；给出影响范围、会话影响和 L3 人工提案 |
| **E. 服务宿主/服务进程异常** | svchost、dllhost、服务进程异常，可能牵涉多个服务或会话 0 | G2 路径/所有者 × G4 `Win32_Service` PID 映射 × G5 SMC 7031/7034 | 只做只读映射；启停/恢复策略/账户变更交 `ops-win-service-manager` |
| **F. 系统关键、受保护或业务关键进程** | 命中 SYSTEM、核心系统、受保护、关键业务或远程管理入口相关进程 | G6 身份/保护属性/服务映射 × G4 会话依赖 × 用户确认的业务影响 | 默认保持“待确认”，只给 L4 人工步骤；不自动终止 |
| **G. 证据不足/部分完成** | 权限受限、工具缺失、采样超时、截断、对象已退出或证据互斥 | 状态表出现无权限、工具缺失、超时或部分完成、未检查、不确定 | 写清补证方法与盲区；不把“没读到”写成“正常” |
| **H. 疑似安全或恶意线索** | 路径、签名、账户、父链或事件出现异常线索，但尚未证实恶意 | G2 路径/签名 × G6 保护边界 × G5 事件 × G7 模块线索 | 只作线索分流到 `ops-win-security-audit` 或 `ops-win-adware-audit`；不凭名称或签名断言恶意 |

**分流顺序**：

1. 先确认问题是**单个进程/进程树**，还是整机卡顿、开机慢、网络断连、服务配置、进程来源、蓝屏 dump 或更新问题。整机性能交 `ops-win-perf-triage`，来源与启动链交 `ops-win-process-provenance`，服务配置交 `ops-win-service-manager`，安全基线交 `ops-win-security-audit`，可疑安装/自启交 `ops-win-adware-audit`，蓝屏 dump/cdb 交 `ops-emulator-vmm-bsod`，网络交 `ops-win-net-rescue`，更新后异常交 `ops-win-update-rescue`。
2. G0 先确认 OS、身份、会话、权限和工具；G0 失败、为 Server 或为提权受限会话时，先写清盲区再决定继续哪些兼容探针。
3. 先保证目标身份（G2）、资源状态（G3）、进程树（G1/G4）和事件（G5）可解释；句柄、线程明细、模块与等待链依赖工具和权限，读取不到时如实标 `无权限` 或 `工具缺失`。
4. 先取证再给处置建议；只把“观察到”“推断”“未确认”分开写，不把高资源直接称为泄漏、卡死或恶意。
5. 任何结束/重启/挂起/改优先级/改亲和性/改服务宿主关联的动作，退出 L0，按第 5 节与 `ops-change-safety` 的流程处理。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 L0 只读边界与白名单

**默认允许的 L0**：

- `Get-Process`、`Get-CimInstance Win32_Process`、`Get-CimInstance Win32_Service`、`Get-CimInstance Win32_OperatingSystem`、`Get-CimInstance Win32_ComputerSystem` 等有界枚举。
- `Get-Process -Id <PID>`、读取路径、启动时间、父 PID、会话、CPU/工作集/私有字节/句柄/线程数、`Responding`；`Get-AuthenticodeSignature -LiteralPath` 读取签名。
- `Get-Process -Id <PID> | Select-Object -ExpandProperty Threads` 与 `Get-Process -Id <PID> | Select-Object -ExpandProperty Modules` 等**带上限**的线程/模块线索；模块最多 80 条。
- `Get-WinEvent -FilterHashtable @{...} -MaxEvents 30` 的 24 小时事件查询，读取 Application/System 中与进程相关的最小字段。
- `whoami /user`、`whoami /groups`、`[Security.Principal.WindowsIdentity]::GetCurrent()`、`[Security.Principal.WindowsPrincipal]`、`Get-Process -IncludeUserName`（有权限时）、Session ID 读取等身份与会话查询。
- 创建受控证据目录、保存脱敏输出、生成报告、计算 SHA256；这些是报告与证据产出，不是系统处置。

**不得在 L0 中做**：

- `Stop-Process`、`CloseMainWindow` 导致退出、`taskkill`、`wmic process ... call terminate`、`TerminateProcess`、`Suspend-Process`/`Resume-Process`、调试器附加、句柄注入、改优先级/亲和性/工作集/令牌。
- 读进程内存、生成 dump、调试进程、加载驱动、安装 Sysinternals 或任何工具、修改服务/计划任务/注册表/启动项/安全策略/防火墙。
- 无界枚举：全量 `Get-Process | ForEach-Object { $_.Modules }`、无上限线程/句柄枚举、无界递归进程树、无固定窗口的 `Get-WinEvent`、持续循环采样、全盘文件扫描。
- 任何以“只是看看”为名的写操作，例如 `Stop-Service`、`Restart-Service`、`Set-ItemProperty`、`reg add/delete/import`、`sc config`。
- 远程会话内的危险终止：RDP/SSH/WinRM/VPN/代理/安全客户端相关的进程树不得自动终止；没有带外控制台时只保留 L0/L1。

### 2.2 8 个统一状态与汇总优先级

| 状态 | 含义 | 本技能示例 |
|---|---|---|
| **正常** | 命令真实执行、输出完整，关键值与基线一致 | 目标身份稳定，资源趋势平稳，无响应性问题，事件无关联 |
| **异常** | 真实结果证明了异常事实 | 目标持续高 CPU 且两次采样一致；目标已退出但树中仍有正常关联子进程；事件与用户现象一致指向应用崩溃 |
| **不确定** | 线索存在但关键交叉证据不足，或证据互相矛盾 | 单次采样高但无第二次趋势；同名多实例中 PID 复用线索未确认；无事件且日志可见性未确认 |
| **未检查** | 因预算、探针上限或范围原因未执行且没有结果 | 剩余预算不足 8 秒，G7 未运行；`未检查(reason=probe-cap)` |
| **无权限** | 工具存在但当前令牌读不到对象或属性 | 标准用户无法读取受保护进程的模块；非管理员无法取某些进程的用户名 |
| **不适用** | 功能/对象在当前平台上不存在，且有明确依据 | 目标不是服务进程时，服务映射组全部关键子项不适用；无模块枚举能力时标明不适用或工具缺失（按实际原因） |
| **工具缺失** | 命令、模块、提供程序或可选工具不存在 | `Get-Counter` 或 `Get-AuthenticodeSignature` 缺失；没有句柄枚举工具 |
| **超时或部分完成** | 命令到达时间上限、输出截断或对象超过上限 | 进程树达到 100 节点/深度 8；事件查询只返回 30 条；模块达到 80 条 |

**汇总优先级**：`异常` > `无权限` > `工具缺失` > `超时或部分完成` > `未检查` > `不确定` > `正常`。`不适用` 不参与常规优先级，只有该组全部关键子项均有明确依据时才可作为组状态；冲突时取更严重者并保留各子项原状态。

**关键规则**：

- 空结果不是正常。必须同时检查命令是否成功、对象是否存在、权限是否足够、日志窗口是否覆盖。
- 无权限不是异常证据，也不是工具缺失；当前身份读不到的对象按 `无权限` 记录，不从名称、签名或常见行为猜测内容。
- 部分完成必须带范围：例如“进程树达到 100 节点”“模块输出截断到 80 条”“事件只读到 30 条”。
- 同一对象的两次结果不一致时优先标 `不确定`，除非有独立证据证明其中一个已经失效；不能静默选取有利结果。

### 2.3 总预算、分组预算与剩余时间

**总预算 90 秒；顶层探针 ≤60 条。**

| 组 | 目标 | 建议只读探针 | 预算（秒/探针） |
|---|---|---|---:|
| G0 | 环境、账号、权限、工具与范围 | OS/build、PowerShell 版本、当前身份、会话、工具可用性、进程列表可见性 | 4 / 4 |
| G1 | 进程全景与进程树 | 有界进程清单、Top 15、父子关系、启动时间与 PID 复用线索 | 12 / 9 |
| G2 | 目标身份、所有者、签名、服务映射 | 指定 PID/名称的路径、命令行、父 PID、所有者、会话、启动时间、签名、服务 PID 映射 | 10 / 8 |
| G3 | 资源与响应状态 | 两次 1–2 秒采样、CPU/工作集/私有字节/句柄/线程/I/O 趋势、`Responding` | 14 / 9 |
| G4 | 树、关联会话与服务宿主 | 父子链、子进程、Session ID、svchost/dllhost 托管关联 | 10 / 7 |
| G5 | 状态、事件与错误时间线 | Application Error/Hang、1000/1001/WER、SMC 7031/7034 等有界事件 | 12 / 8 |
| G6 | 安全边界与保护属性 | 路径、签名、账户、Session 0、服务进程/关键进程线索 | 10 / 6 |
| G7 | 句柄、线程、模块与等待链线索 | 有界句柄/线程数、最多 80 条模块、可选等待链线索 | 10 / 5 |
| G8 | 交叉验证与汇总 | 身份 × 资源 × 状态 × 树 × 事件 × 安全 × 服务交叉 | 8 / 4 |

**合计：90 秒 / 60 探针。** 各组允许少于预算，空余回收到 G8；不得用重复探针占预算。整体剩余不足 8 秒时停止启动新组，把未完成组标为 `未检查(reason=budget<8s)` 或 `超时或部分完成`；组剩余不足时停止新探针并写明已执行范围。单次命令超时建议 8–15 秒，具体取组剩余与固定上限中的较小值。

### 2.4 输出截断与采集上限

| 项目 | 上限 |
|---|---:|
| 单命令 stdout | 64 KiB / 120 行 |
| 单命令 stderr | 16 KiB / 40 行 |
| 单组输出 | 256 KiB |
| 全流程证据 | 1 MiB |
| 最终报告 | 32 KiB / 300 行 |
| 单字段摘要 | 200 字符 |
| 进程清单 | 最多 200 条 |
| 资源 Top 榜 | 每榜 Top 15（CPU、工作集、句柄、线程、I/O） |
| 单进程模块 | 最多 80 条 |
| 进程树 | 最多 100 节点、深度 8 |
| 事件查询 | 默认 24 小时窗口、单次最多 30 条 |
| 命令行 | 最多保留 1024 字符，超出截断并保留证据路径 |

达到任何上限时输出 `[truncated: reason; limit; got]`，并在状态中写 `超时或部分完成` 或 `部分完成(reason=limit)`。截断必须保留已取得数据的范围，不得用截断后的结论替代完整验证。

### 2.5 脱敏、隐私与证据边界

- 统一使用 `<redacted>` 脱敏设备名/用户名/域名、序列号、命令行中的口令/令牌/密钥、环境变量、凭据、用户目录绝对路径中的敏感部分；保留 PID、启动时间、路径中的必要系统路径、SID、服务名与签名字段以支持复核。
- 不读进程内存、不导出完整环境、不生成 dump、不记录网络凭据；涉及安全令牌/敏感路径时只记录哈希或概要。
- 签名与路径只证明“文件有签名/来自某路径”，不单独证明进程可信或恶意；未签名也不自动等于恶意。
- 进程名只是显示名，不能作为唯一定位依据。每次从 PID 查询回到对象时重新核对启动时间与路径，防止 PID 复用。
- 证据目录与报告分开保存；报告只引用最小字段和证据哈希，不把完整命令行、用户名或原始事件正文直接贴进聊天。

---

## 3. G0–G8 只读取证组

以下命令是**示意模板**，不是无脑执行的固定脚本。每个探针都应带组标记、超时、输出上限和错误捕获；只读命令失败时按权限/对象不存在/工具缺失映射状态，不吞掉错误。

### G0 环境、身份、权限、工具与范围（4 秒/4 探针）

目标：确定操作系统、PowerShell、当前身份、会话、工具清单与进程可见性。

```powershell
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
$cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
[pscustomobject]@{ Caption=$os.Caption; Version=$os.Version; Build=$os.BuildNumber; PS=$PSVersionTable.PSVersion.ToString(); User="$env:USERDOMAIN\$env:USERNAME"; Session=(Get-Process -Id $PID).SessionId; IsAdmin=([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }
Get-Command Get-Process,Get-CimInstance,Get-WinEvent,Get-AuthenticodeSignature,Get-Counter -ErrorAction SilentlyContinue | Select-Object Name,CommandType
```

记录：OS 名称/构建、PS 版本、当前用户、是否提升、会话 ID、可见进程数、缺少的 cmdlet。Server 2022/2025 标记 `未覆盖`，Windows 11 无镜像时标 `Windows 11 未实测`，不将 Windows 10 的结果外推。

### G1 进程全景与进程树（12 秒/9 探针）

目标：在 200 条进程上限和 Top 15 资源榜内建立全景；记录父子关系、PID 与启动时间。

```powershell
$all = @(Get-CimInstance Win32_Process -ErrorAction Stop | Select-Object -First 200 ProcessId,ParentProcessId,Name,CreationDate,ExecutablePath,SessionId,CommandLine)
$topCpu = Get-Process -ErrorAction SilentlyContinue | Sort-Object CPU -Descending | Select-Object -First 15 Id,ProcessName,CPU,WorkingSet64,PrivateMemorySize64,Handles,@{n='Threads';e={$_.Threads.Count}},StartTime
$topMem = Get-Process -ErrorAction SilentlyContinue | Sort-Object WorkingSet64 -Descending | Select-Object -First 15 Id,ProcessName,WorkingSet64,PrivateMemorySize64,StartTime
$seen = @($all).Count; $limitHit = ($seen -ge 200)
```

说明：`Get-Process.CPU` 是累计处理器时间（秒），不是瞬时 CPU 百分比；不同工具字段和采样口径不能混用。`Win32_Process.CommandLine` 只保留 1024 字符并脱敏。超出 200 条时记录 `超时或部分完成(reason=process-list-limit)`，不能声称拿到了全量进程。

### G2 目标身份、所有者、签名与服务映射（10 秒/8 探针）

目标：先锁定 `PID + StartTime + Path`，再读所有者、命令行、签名与 `Win32_Service` 映射。若用户只给名称，先列同名实例再按 PID + StartTime 选择；不能凭名称结束进程。

```powershell
$target = Get-Process -Id $TargetPid -ErrorAction Stop
$cim = Get-CimInstance Win32_Process -Filter "ProcessId=$TargetPid" -ErrorAction Stop
$owner = try { (Invoke-CimMethod -InputObject $cim -MethodName GetOwner -ErrorAction Stop) | Select-Object User,Domain,ReturnValue } catch { $_.Exception.Message }
$sig = if ($target.Path) { Get-AuthenticodeSignature -LiteralPath $target.Path -ErrorAction SilentlyContinue | Select-Object Status,@{n='Signer';e={$_.SignerCertificate.Subject}} } else { $null }
$svc = Get-CimInstance Win32_Service -Filter "ProcessId=$TargetPid" -ErrorAction SilentlyContinue | Select-Object Name,DisplayName,State,StartMode,PathName
```

记录：PID、启动时间、路径、Owner、SessionId、父 PID、命令行（截断+脱敏）、签名状态、服务 PID 映射。`GetOwner` 被拒、路径读不到或签名工具缺失时分别标 `无权限`、`未检查`、`工具缺失`，不能推测。

### G3 资源与响应状态（14 秒/9 探针）

目标：两次短采样确认趋势。两次采样必须重新读取对象，确认 PID 的启动时间一致，且采样间隔约 1–2 秒；不要循环到 90 秒预算耗尽。

```powershell
$s1 = Get-Process -Id $TargetPid -ErrorAction Stop
Start-Sleep -Milliseconds 1500
$s2 = Get-Process -Id $TargetPid -ErrorAction Stop
$trend = [pscustomobject]@{
  PID=$TargetPid; StartTime=$s2.StartTime; DeltaCpuSec=[math]::Round($s2.CPU-$s1.CPU,3);
  WorkingSet=$s2.WorkingSet64; Private=$s2.PrivateMemorySize64; Handles=$s2.Handles;
  Threads=$s2.Threads.Count; Responding=if ($null -ne $s2.Responding) { $s2.Responding } else { 'n/a' }
}
```

记录：两次 CPU、工作集/私有字节、句柄、线程、I/O、`Responding`、采样时间。高工作集不等于泄漏；单峰不等于持续异常；句柄持续上升只在两次趋势与对象稳定时标线索。窗口无关进程的 `Responding` 可能不代表业务状态，需结合 `Threads`、事件与用户现象。

### G4 父子链、子进程、会话与服务宿主（10 秒/7 探针）

目标：有界展开父链（最多 8 层）、子进程（最多 100 节点）、Session ID 与服务托管关系。父子关系只是线索，不是来源定论的替代。

```powershell
$chain = @(); $cur = $s2.Id
for ($i=0; $i -lt 8 -and $cur; $i++) {
  $p = Get-CimInstance Win32_Process -Filter "ProcessId=$cur" -ErrorAction SilentlyContinue
  if (-not $p) { break }
  $chain += [pscustomobject]@{ PID=$p.ProcessId; Name=$p.Name; Parent=$p.ParentProcessId; StartTime=$p.CreationDate; Session=$p.SessionId }
  $cur = $p.ParentProcessId
}
$children = Get-CimInstance Win32_Process -Filter "ParentProcessId=$($s2.Id)" -ErrorAction SilentlyContinue | Select-Object -First 100 ProcessId,Name,CreationDate
$svcMap = Get-CimInstance Win32_Service -Filter "ProcessId=$($s2.Id)" -ErrorAction SilentlyContinue | Select-Object Name,State,StartMode
```

说明：超过节点/深度上限写 `超时或部分完成`；同名父 PID 需结合创建时间。svchost/dllhost 可能托管多个服务，单个服务异常不能推出整个进程可结束。服务和任务来源分别交 `ops-win-service-manager`、服务/任务 provenance 技能，不在这项技能里重建追溯体系。

### G5 状态、事件与错误时间线（12 秒/8 探针）

目标：读取 24 小时内与目标进程或应用崩溃相关的有界事件；日志不可见时记录权限、通道或服务状态，不以空结果断言正常。

```powershell
$since = (Get-Date).AddHours(-24)
$appEvents = try { Get-WinEvent -FilterHashtable @{LogName='Application'; StartTime=$since; Id=1000,1001} -MaxEvents 30 -ErrorAction Stop } catch { [pscustomobject]@{ Error=$_.Exception.Message } }
$svcEvents = try { Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Service Control Manager'; StartTime=$since; Id=7031,7034} -MaxEvents 30 -ErrorAction Stop } catch { [pscustomobject]@{ Error=$_.Exception.Message } }
```

按 PID/时间/应用名筛选最小字段：时间、Id、Provider、Message 摘要、目标 PID（如可得）。记录读取窗口；Application Error/Application Hang（1000/1001）、WER、SMC 7031/7034 等只作事件线索，不能替代身份/资源证据。24 小时窗口、单次最多 30 条；无事件时写“在已查询窗口内未返回事件”，不写“没有故障”。

### G6 安全边界与保护属性（10 秒/6 探针）

目标：读取路径、签名、账户、Session 0、服务/系统关键线索；无法读取的属性如实标 `无权限`。不读取内存、dump、令牌内容或安全秘密。

```powershell
$ident = [Security.Principal.WindowsIdentity]::GetCurrent()
$procUser = try { (Get-Process -Id $TargetPid -IncludeUserName -ErrorAction Stop).UserName } catch { $null }
$auth = if ($target.Path) { Get-AuthenticodeSignature -LiteralPath $target.Path -ErrorAction SilentlyContinue } else { $null }
$sess0 = ($target.SessionId -eq 0)
$isSystemLike = ($target.Path -like "$env:SystemRoot\System32\*") -and ($auth.Status -eq 'Valid')
```

**高危对象清单（默认只做只读与 L4 人工步骤，不自动终止）**：`System`、`smss`、`csrss`、`wininit`、`winlogon`、`services`、`lsass`、`fontdrvhost`、`dwm`、`Memory Compression`、`MsMpEng` 及其他安全组件，以及用户明确指出的关键业务进程、数据库/存储/网络/显示/远程管理入口进程。清单以实际 OS 与服务映射为准，不凭单个名字宣告“安全/恶意”。受保护或 PPL 进程读不到模块/句柄时按 `无权限`；管理员权限也不能绕过全部保护边界。

### G7 句柄、线程、模块与等待链线索（10 秒/5 探针）

目标：读取有界的句柄数、线程数与模块线索，作为等待/死锁/依赖分析的方向性证据。句柄明细工具缺失时标 `工具缺失`，不从线程数猜测。

```powershell
$h = [pscustomobject]@{ Handles=$s2.Handles; Threads=$s2.Threads.Count; ModuleStatus='not_checked' }
try { $h.Modules = @(Get-Process -Id $TargetPid -Module -ErrorAction Stop | Select-Object -First 80 ModuleName,FileName,ModuleMemorySize); $h.ModuleStatus='ok' } catch { $h.ModuleStatus='无权限/工具缺失' }
try { $h.Threads = @(Get-Process -Id $TargetPid -ErrorAction Stop | Select-Object -ExpandProperty Threads | Select-Object -First 80 Id,ThreadState,WaitReason) } catch { }
```

模块只保留最多 80 条；线程明细只读有上限的字段；没有 Sysinternals `handle.exe`、Windows Performance Toolkit 或其他经批准工具时，句柄/等待链明细标 `工具缺失`。不安装新工具、不附加调试器、不枚举无上限内核对象。`Get-Process -Module` 失败通常与权限或保护级别有关，不能当作进程异常证据。

**工具盲区口径**：当前 L0 只取有界句柄数、线程明细（最多 80 条 `ThreadState/WaitReason`）与模块名；不枚举句柄明细，也不构造完整等待链。句柄数或线程数只能作为趋势线索，不能单独推断句柄泄漏、死锁或异常等待链；完整句柄明细、等待链和内核对象依赖需要经批准工具或专项，未取得时保留盲区并标 `工具缺失`。

### G8 交叉验证与汇总（8 秒/4 探针）

目标：把 G0–G7 的身份、资源、状态、树、事件、安全和映射合并，给出结论卡、8 状态、已检查/未检查与最小提案。交叉检查示例：

- PID 相同但启动时间变化 → 不当作同一实例。
- 资源高但身份/响应性正常 → 方向 B 或“需要基线观察”，不直接称泄漏。
- `Responding=$false` + 事件 + 线程/句柄线索 → 方向 C/D；没有带权限事件证据时写 `不确定`。
- 服务 PID 映射存在但路径/签名字段异常 → 交 `ops-win-service-manager` 与服务 provenance，安全线索交 security audit。
- 系统关键/远程管理相关进程 → 方向 F，默认待确认；结论只写 L4 人工步骤。

汇总时列出：结论方向、主状态及优先级、每组状态、已验证证据、盲区（无权限/工具缺失/未检查/超时）、建议的下一步与可交给其他技能的线索。未检查项不能从“正常”汇总中消失。

---

## 4. 判定与交叉验证

- **身份交叉**：PID + 启动时间 + 路径 + 会话。仅凭进程名、父 PID 或显示名不作身份确认；每次变更提案前重新核对。
- **资源交叉**：当前值 + 两次短采样趋势 + 与稳定基线/其他进程的相对比较。CPU 累计秒、工作集、私有字节、提交大小与句柄/线程不是同一指标。
- **状态交叉**：`Responding`、线程等待线索、事件、用户现象与对象存续同时看；`Responding=$false` 只支持“需要进一步检查”，不单独证明永久卡死。
- **关系交叉**：父子树 + 服务映射 + 会话 + 仅只读引用的 provenance/任务线索。父 PID 可能复用，父子树不能单独证明来源，来源交 `ops-win-process-provenance`。
- **安全交叉**：路径、签名、账户和保护属性只构成证据；签名有效不等于可信，未签名不等同于恶意；可疑线索交 `ops-win-security-audit` 或 `ops-win-adware-audit`。
- **变更前提**：只有足以支持提案的身份、资源、状态、树、会话和用户影响证据同时存在，且已写清未检查与盲区，才能形成 L1–L4 建议；证据不足时先补 L0 或标 `不确定`。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

| 级别 | 典型动作 | 要求 |
|---|---|---|
| **L0** | 只读枚举、采样、事件读取、签名验证、有界模块/线程信息、报告/证据生成 | 默认授权；不改进程状态、服务、注册表、权限或系统配置 |
| **L1** | 受控证据导出：进程树 JSON/CSV、事件摘要、文本报告写到固定证据目录 | 经 `ops-change-safety`；记录路径、ACL、内容/哈希与清理计划；不改进程状态 |
| **L2** | 单个用户态非关键、可重建进程的正常关闭（优先 `CloseMainWindow`）或同等低影响单对象操作 | 备份元数据、提醒未保存数据；过三道闸门；单对象、可立即复验；服务/系统/业务进程不在此级 |
| **L3** | 强制结束卡死用户进程、结束其进程树、结束或重启服务宿主/业务相关进程、影响用户会话的结束 | 维护窗口、精确 PID+启动时间、变更单、证据备份、回滚/重启方案、人工最后授权；说明未保存数据可能丢失 |
| **L4** | 结束/重启 SYSTEM、核心系统、受保护或关键业务进程，批量终止，或没有带外恢复的远程进程操作 | 带外控制台 + 已验证 VM 快照/恢复点 + 可取消的延时回滚计划 + 用户复述目标与风险 + 高危确认；默认只给人工步骤或提案 |

**硬边界**：

- 终止进程不可视为可逆：进程内存中的未保存数据没有回滚；必须在变更单和确认中说明。快照/恢复点不是未保存数据的恢复手段。
- 与 `ops-change-safety` 的分级冲突时取更严格者。管理员权限、UAC 通过、签名有效或“用户之前说过可以”不替代三道闸门。
- 任何 L1–L4 动作退出只读取证流程，按变更流程执行；不得把写操作包装成“检查”或“诊断”。

### 5.1 三道闸门

1. **核对校验**：重新读取 PID、启动时间、路径、父进程、会话、服务映射、资源证据、用户现象与当前身份；确认对象存在且未漂移。PID 复用或对象已退出时重新定位并重做身份核对。
2. **危险操作确认**：填写变更单：对象、级别、证据、当前/目标状态、影响范围、业务/数据风险、备份路径、回滚/重启方案、复验标准、停止条件；明确哪些数据无法恢复。
3. **人工最后授权**：停下等待用户明确授权本次精确对象和动作；授权只覆盖该次动作。L4 还要带外/现场双确认、用户复述目标/风险，并验证快照与延时回滚机制；计划中的“稍后处理”不是授权。

### 5.2 高危确认与停止条件

- 目标是 SYSTEM、受保护、核心系统、安全/杀软、存储或会话关键组件（如 `System`、`smss`、`csrss`、`wininit`、`winlogon`、`services`、`lsass`、`fontdrvhost`、`dwm`、`Memory Compression`）时：默认不自动终止，保持“待确认”，只给 L4 人工步骤。
- 目标 PID 已漂移、启动时间与记录不符、路径/所有者不符，或用户会话正在依赖该进程时：停止操作，重新核对身份与会话依赖。
- 远程操作（RDP/SSH/WinRM）中的目标涉及会话宿主、网络、VPN、代理、安全客户端或 RDP 进程时：先确认带外控制台；没有时只保留 L0/L1，不执行 L3/L4。
- 结束进程树会连带子进程、未保存文档、数据库事务、业务连接、服务宿主或其他关键进程时：先说明数据影响，必要时先让用户保存并切换应用。
- 读取关键属性失败（PPL、无权限、工具缺失等）时，不能据此“确认安全”或“确认可终止”；按 `无权限`/`工具缺失`/`未检查` 记录并降级结论。
- 目标为服务进程时，服务宿主可能托管多个服务；不得只因单个服务异常就结束整个进程，服务启停与恢复策略交 `ops-win-service-manager`。

---

## 6. 远程/管理面保护与变更顺序

1. 先完成 L0 基线（至少 G0/G1/G2/G5），确认当前进程树与远程入口（RDP、SSH、WinRM、VPN/代理、安全客户端）的依赖。
2. 确认带外控制台或现场替代通道可用，且不依赖将被终止的会话、网络或服务进程；没有独立入口时，不进入 L3/L4。
3. 保存进程/服务状态与证据，形成与精确 PID+启动时间绑定的变更单；检查是否存在服务恢复策略、自动重启、作业对象或会话依赖。
4. 通知用户保存数据并正常关闭应用；对无响应进程设置合理等待时间；结束前复读 PID、启动时间、路径、影响与未保存数据风险。
5. L3/L4 需要可验证 VM 快照/恢复点和延时回滚计划（仅对可重启服务或配置有意义），写清停止条件；结束进程本身不可回滚。
6. 远程场景保留备用管理通道；先验证新入口可用再迁移，不切断唯一入口；避免结束保护进程、网络进程或当前远程会话。
7. 变更后按第 7 节复验，把实际结果写进报告；没有复验证据时不得写“已修复”。

---

## 7. 备份、回滚与复验

### 7.1 证据/备份对象（L1 起，先于 L2/L3）

- 路径：`%ProgramData%\ops-win-process-manager\backups\<UTC>-<ID>\`（示范；可用用户明确指定的安全目录，避免用户家目录与公共可写路径）。
- 保存：目标 PID + 启动时间、路径、命令行（脱敏）、父/子进程树、Session、用户、签名/版本、服务映射、资源快照、两次趋势、相关事件摘要、服务状态与启动配置、变更单、命令记录与 manifest。
- ACL：限制为管理员/系统与所需审计身份；报告与证据分离；L4 之外的敏感字段脱敏并记录。
- 若涉及服务启停/重启，先导出服务配置、当前状态、依赖和恢复动作；服务配置修改交 `ops-win-service-manager`。
- 证据和变更单分别保存；所有导出文件记录 SHA256，避免把未脱敏的原始证据写进报告或聊天。

### 7.2 回滚原则

- 结束进程无法“回滚进程内存/未保存数据”；在变更前告知并确认，可重启的应用给出重新打开/恢复路径。
- 自动重启后的新 PID 要重新核对服务状态和启动时间；不能把 PID 变化当作操作失败或成功。
- L3/L4 涉及服务/会话变更时，使用 `ops-win-service-manager`/`ops-change-safety` 的回滚流程；本技能不直接改服务配置。
- L4 没有带外控制台、VM 快照、可取消延时回滚或人工复述时保持待确认，不执行。
- 测试环境使用恢复快照（命名建议 `pre-win-process-manager`）；VM 快照不代表未保存数据可恢复。

### 7.3 复验标准

- 目标 PID + 启动时间已退出，或已重启为新 PID/新启动时间且身份核对完成；父进程/子树无意外残留。
- 父进程、服务宿主、用户会话正常；服务映射进程状态符合预期，若服务应重启则新 PID 与服务状态可解释。
- 系统资源回落且持续；事件日志没有新的应用崩溃、服务失败或重启失败记录；用户确认业务/界面恢复。
- 未保存数据/业务中断影响已向用户明示；未检查、无权限、工具缺失和截断项保留在报告中。
- 没有复验结果时只写“变更已执行，复验未完成”，不写“已修复”。

---

## 8. 报告与变更提案

报告至少包含 9 个部分：

1. **结论卡**：方向、状态、优先级、最可信解释、未确认项与下一步。
2. **范围与权限**：OS/版本/构建、当前用户/提升状态、会话、PS 版本、工具、盲区。
3. **进程身份与树**：目标 PID + 启动时间、路径、父链、子进程、同名实例、服务映射；同名多实例逐一列 PID + StartTime。
4. **资源与状态证据**：两次采样、CPU（说明累计秒口径）、工作集/私有字节、句柄/线程、I/O、`Responding`、签名与模块线索。
5. **交叉验证与不确定项**：为什么不是其他解释，哪些字段口径不同，哪些证据缺失。
6. **风险分级与门禁**：L0–L4、三道闸门、高危条件与停止条件。
7. **处置提案**（不自动执行）：对象、影响、备份、回滚、复验、停止条件；区分 L2/L3/L4。
8. **技能分流**：provenance、perf、service-manager、security-audit、adware、VMM 蓝屏、更新、net-rescue 等交接说明。
9. **脱敏证据与时间线**：证据路径、哈希、未检查项；只保留最小必要数据。

**报告用语规范**：区分“观察到”“推断”“未确认”；不把高资源直接称为泄漏/卡死/恶意；不写“已修复”除非复验通过；引用 PID 时同时带启动时间/路径；L0 结果写明采样时刻与窗口；L4 提案写明人工步骤，不写成自动执行计划。

**变更提案模板（最小字段）**：

```text
级别：L2/L3/L4
目标：PID=…；StartTime=…；Path=…；Name=…；Session=…；Owner=…
证据摘要：…（附证据路径与哈希）
影响：子进程/服务/会话/用户未保存数据/远程入口：…
备份：…（路径、ACL、SHA256）
回滚/重启：…（说明进程内存不可回滚）
复验：…（PID/启动时间、服务状态、事件、用户确认）
停止条件：…（身份漂移、权限失败、入口断开、应用保存失败等）
等待人工最后授权：是
```

---

## 9. 常见误判（24 条）

1. 单次高 CPU/高内存快照不是根因；需要基线与时间趋势。
2. 同名进程不是同一实例；须用 PID + 启动时间 + 路径确定。
3. 父 PID 可能被系统复用，父子关系不是永久可靠的因果链。
4. 名字像系统组件不代表真是系统进程；路径、签名、账户、会话要一起看。
5. 签名有效不代表进程健康或可信；未签名也不自动等于恶意。
6. “无响应”可能只是窗口线程阻塞或等待外部 I/O，不等于永久卡死。
7. `Responding` 只反映窗口消息泵；后台进程高负载可能不显示为无响应。
8. 任务管理器“结束任务”等价于强制终止，可能丢失未保存数据并留下子进程。
9. `Stop-Process -Force` 跳过清理；有窗口的用户应用应先尝试 `CloseMainWindow`。
10. 结束父进程不保证子树全部退出；子进程、服务恢复和作业对象都要检查。
11. svchost/dllhost 可托管多个服务，单个服务异常不等于整个进程可结束。
12. `Win32_Process`、`Get-Process` 与性能计数器的字段和采样口径不同，数值不能混用。
13. 工作集、私有字节和提交大小不是同一指标；单峰不能证明内存泄漏。
14. CPU 百分比受核心数、归一化与采样间隔影响，不能直接跨机器比较。
15. Session 0 服务进程没有普通交互窗口，不能当桌面应用处理。
16. 受保护进程读不到句柄/模块属于权限边界，不是进程异常的证据。
17. 即使以管理员运行，也可能因保护级别、ACL 或系统策略读不到详情。
18. 没有事件不等于没有问题：日志可能关闭、窗口过短、事件 ID 不同或已覆盖。
19. 结束进程后计数器与事件归属可能丢失，先留存证与时间线再操作。
20. 结束 PID 后服务/应用可能自动重启，出现新 PID 不等于操作失败。
21. 结束 RDP/SSH/代理/安全客户端/网络进程可能切断管理入口，需带外控制台。
22. 来源与启动链是 provenance 的职责；当前进程树不足以证明来源。
23. 服务账户运行的进程未必是系统服务；要看服务映射、会话与系统边界。
24. 句柄、线程、模块与等待链依赖工具/权限；工具缺失应记状态，不作臆测。

---

## 10. Windows 基线与环境约束

- 主力目标：Windows 10/11 桌面；PowerShell 5.1 为主，命令需有版本/权限适配回退。当前没有 Windows 11 镜像，Windows 11 未实测；Server 2022/2025 标 `未覆盖`。
- 管理员与非管理员能力不同（例如 `Get-Process -IncludeUserName`、部分服务/受保护进程信息）；权限不足按 `无权限`，不做提权绕过。
- 无界/伪只读命令不进入 L0：全量模块枚举、递归全盘扫描、强制终止、内存 dump、无上限事件查询、全量句柄枚举均移出 L0 或加上硬上限。
- 进程内存和 dump 不读取；需要 dump/cdb 蓝屏分析时交 `ops-emulator-vmm-bsod` 或用户人工处理。
- 服务配置变更、启停和恢复策略交 `ops-win-service-manager`；网络断连交 `ops-win-net-rescue`；整机性能初筛交 `ops-win-perf-triage`；进程来源/启动链交 `ops-win-process-provenance`。
- 同一台机器上的安全基线、共享/ACL 或更新问题分别交 `ops-win-security-audit`、`ops-win-share-acl`、`ops-win-update-rescue`；不在本技能中重复全量审计。
- 退出码、权限拒绝、对象不存在、超时与截断分别记录；不以空的 `Get-Process` 结果判断目标不存在，先检查 PID、会话、权限和命令错误。

---

## 11. 与其他技能的衔接

- `ops-win-process-provenance`：来源、启动链、svchost 拆解、任务/Run/服务追溯；本技能只做实时状态与处置，不重复展开。
- **异常进程交接**：可疑进程的启动链、父链和来源交 `ops-win-process-provenance`；疑似恶意、防护绕过或安全基线线索交 `ops-win-security-audit`；捆绑安装和自启残留交 `ops-win-adware-audit`。完整句柄明细与等待链依赖经批准工具或专项，未取得时只记录 `工具缺失` 盲区，不凭句柄数/线程数推断。
- `ops-win-perf-triage`：整机卡顿、开机慢、资源总览；本技能只做单个进程/进程树专项，并引用其整机结论。
- `ops-win-service-manager`：服务状态、启动类型、依赖、账户、恢复策略、服务配置备份/变更；本技能只做服务 PID 映射和只读咨询。
- `ops-win-service-provenance` / `ops-win-task-provenance`：服务与计划任务的归属、触发器和启动链交它们。
- `ops-win-security-audit`：疑似恶意、防护状态、账户/防火墙/日志/安全基线交它；本技能只把签名、路径、账户等线索交接。
- `ops-win-adware-audit`：可疑捆绑、安装残留、自启异常线索交它。
- `ops-win-update-rescue`：更新后待重启、组件异常和更新失败背景交它。
- `ops-emulator-vmm-bsod`：进程崩溃 dump/cdb 或模拟器 VMM 蓝屏交它。
- `ops-win-host-triage` / `ops-win-quick-triage`：先行普查；本技能用于进程级下钻。
- `ops-win-net-rescue`：网络、DNS、代理、hosts、监听端口；仅在进程树涉及网络客户端/服务时做只读交叉。
- common：`ops-change-safety`（闸门/备份/回滚/复验）、`ops-incident-report`（报告与归档）、`ops-bug-triage`（预设/工具/路由异常）、`ops-tool-selfcheck`（工具可用性与降级）。
- `ops-bug-triage` 路由：进程卡死、资源异常、进程树、结束进程前风险评估 → `ops-win-process-manager`（`Windows进程管家.skill` / `WindowsProcessManager.skill`）。

---

## 12. 测试摘要与引用

- 当前状态：**2026-12-25 W-02 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 动态执行，部分完成、未全量 PASS**。无标准用户、Windows 11、Server 2022/2025；L2–L4 未执行。实际使用快照 `pre-win-update-rescue`（预设 `pre-win-process-manager` 不存在），逐项结果与证据见矩阵 §8。当前没有 Windows 11 镜像；不得把部分结果写成全部动态通过。
- 方案与盘点日志：`H:\DSH\开发日志\dsh-ops-preset-阶段2后下一项-进程管家盘点与方案-2026-12-22_0507.md`（静态实现前方案）。
- 独立测试矩阵：`docs/win-process-manager-test-matrix.md`（T01–T13，8 节，UTF-8 无 BOM + LF，≥12,000 B）。
- 本 SKILL 维持 12 节结构；`## 这是什么` 是加载入口说明，不另计编号章节。
- 静态自检：`tools/ops-verify.ps1` 与 `tools/verify.ps1 -Boot` 的本地结果见对应开发日志；上述静态实现阶段记录不替代 W-02 动态结果，当前状态以矩阵 §8 和上条为准。
- 静态基线依赖：`package.json` 版本保持 `0.2.0-alpha.1`，`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；不新增依赖。
- 目标平台：Windows 10/11 桌面；当前环境 Windows 11 未实测、Server 2022/2025 未覆盖；测试环境限制在报告和矩阵中保留。

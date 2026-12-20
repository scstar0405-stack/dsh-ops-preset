---
name: ops-win-service-manager
description: "Windows 服务管理（Windows 10/11 与 Windows Server 2022/2025，PowerShell 5.1 基线）：按 G0–G8 做 L0 只读诊断——服务/驱动状态、进程、依赖与逆依赖、注册表真实配置、启动类型与触发、服务账户/服务 SID/权限、恢复策略与失败动作、事件日志与启动耗时、SCM 健康与时钟；总预算 90 秒、顶层探针 ≤60、带输出截断上限、8 个统一状态与 <redacted> 脱敏。加载仅授权 L0；启停/重启/暂停、启动类型、恢复策略、服务账户、ImagePath/ServiceDll、依赖/触发、服务删除等按 L0–L4 定级并过三道闸门。仅在用户点名 Windows服务管理.skill / WindowsServiceManager.skill / ops-win-service-manager，或明确遇到 Windows 服务起不来、循环重启、依赖失败、启动类型/恢复策略/服务账户问题时加载正文。"
---

# Windows 服务管理（ops-win-service-manager）

## 这是什么

这是一份 **Windows 服务/驱动与 SCM（Service Control Manager）故障的 L0 只读取证与分流技能**。它回答「问题落在服务的运行时状态、进程或退出码、二进制/ServiceDll、依赖与触发、启动类型与启动顺序、服务账户与权限、恢复策略/失败动作、事件日志与启动耗时、SCM 自身健康，还是证据盲区」，再给出下一步动作。

它不替代 `ops-win-service-provenance`（服务归属/厂商/该不该留的 S1–S5 解释），不替代 `ops-win-perf-triage`（整机负载与卡顿），也不替代 `ops-win-net-rescue`（网络入口故障）。本技能专注服务生命周期、配置、依赖、账户、失败恢复和事件证据。

- **加载即 L0**：只读取证、带时间/探针/输出上限，无需先问「可以开始吗」。
- **结论先行**：第一段先给方向、已验证证据与未验证项；命令和关键原文放后面。
- **不把「没查到」写成「正常」**：空输出、权限不足、工具缺失、事件日志被清空、超时都各自标记。
- **运行态与配置分开**：`Get-Service` 的 Running、`Win32_Service` 的 State、注册表的 Start、`sc.exe qc` 的 START_TYPE、`sc.exe qfailure` 的恢复动作互为证据，不相互覆盖。
- **只有 >L0 的变更才进入闸门**：服务启停、重启、启动类型、恢复策略、服务账户、ImagePath/ServiceDll、依赖/触发、权限/删除等按第 5–7 节执行；本技能自身不顺手做变更。
- **按需加载**：只在用户说「Windows 服务管理」「Windows服务管理.skill」「WindowsServiceManager.skill」「ops-win-service-manager」或明确描述服务起不来、循环重启、依赖失败、启动类型/恢复策略/服务账户/Journel（事件日志）问题时加载正文。泛泛的「看看这台机器」走 `ops-win-host-triage`，服务归属走 `ops-win-service-provenance`，卡顿走 `ops-win-perf-triage`，断网走 `ops-win-net-rescue`。

交付物：`win_service_manager-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 用 `WIN` 或主机标签）。格式见第 8 节。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–I>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 运行时/进程状态** | 服务 Running 之外还有 start-pending、pause-pending、stop-pending、Paused、Stopped；进程不存在、PID 为 0 或共享宿主 | G1 `Get-Service`/`Win32_Service`/`sc queryex`；G2 依赖；G5 7036/7031；G8 SCM 健康 | 区分「服务配置问题」与「当前进程挂起/退出」；先补 G5/G1/G7，不反复重启 |
| **B. 可执行文件/ServiceDll/路径** | ImagePath、ServiceDll、工作目录、文件版本或访问权限导致加载失败 | G1 PathName/ServiceDll；G3 注册表与 `sc qc`；G5 7000/7024；G4 账户权限 | 核对路径、引号、文件存在与哈希；二进制替换属 L4，改配置/账户属 L3–L4 |
| **C. 依赖/排序/触发** | `DependOnService` 的必需依赖缺失/停用/循环，或触发条件未满足 | G2 `ServicesDependedOn`/`DependentServices`/`sc enumdepend`；G6 触发；G5 7000/7009/7023；G8 SCM 状态 | 区分「依赖失败」与「仅排序/触发等待」；改依赖/触发属 L3，管理面依赖属 L4 |
| **D. 账户、权限与服务 SID** | 登录账户/密码/登录权限/组策略、服务 SID、RequiredPrivileges、文件 ACL 导致启动失败 | G4 StartName/ObjectName、ServiceSidType、RequiredPrivileges、`sc showsid`、`sc sdshow`；G5 7045? 7000；G3 配置 | 只列账户名与权限名，不读口令；服务账户变更按 L3/L4，未能证明回滚时按 L4 |
| **E. 启动类型/延迟/触发器** | Automatic、Manual、Disabled、Boot、System、延迟自动、按需触发、事件触发混用 | G6 `Get-Service.StartType`/`Win32_Service.StartMode`/`DelayedAutoStart`/`sc qc`/`sc qtriggerinfo`；G2 反向依赖；G5 启动证据 | 区分「没有启动类型」与「触发条件未到」；改启动类型属 L2–L4，boot/system 驱动属 L4 |
| **F. 恢复策略/失败循环** | 失败动作是重启、运行程序还是重启机器；重置周期、延迟、失败命令或恢复循环导致反复重启 | G7 `sc qfailure`、FailureActions、FailureActionsOnNonCrashFailures、ResetPeriod；G5 7031/7034/7000/7009/7036；G1 NRestarts/ExitCode | 先确认是否真有失败事件；恢复策略属于持久变更，按 L2–L3；失败命令含敏感参数时脱敏 |
| **G. 事件日志/启动耗时/可见性** | 日志被清空、轮转、停用、权限受限，7036 状态变化有延迟，svchost 为共享宿主 | G5 `Get-WinEvent` 有界查询、`Get-WinEvent -ListLog System`；G8 时间/时钟；G1 进程启动时间 | 用事件 ID + 服务显示名/内部名 + 时间窗交叉；空日志写盲区，勿写「无异常」 |
| **H. 应用自身/外部依赖** | SCM 显示 Running，但应用卡死、健康检查失败、端口/数据库/外部依赖异常 | G1 Running；G5 应用日志；G8 SCM 正常；网络/应用层证据另证 | 保持现场，转应用日志、端口/网络或数据库技能；不以重启代替定位 |
| **I. 证据不足/未定因** | 关键组无权限、工具缺失、超时、未检查，或运行态与配置冲突 | 状态表含无权限/工具缺失/超时或部分完成/未检查；G1 与 G3 矛盾；G5 日志缺口 | 记「不确定」并写补证命令；不把空白、旧日志或单一退出码当结论 |

**判定顺序**：先看 G0（能否查、权限与工具是否齐全），再看 G1（当前状态与实际进程）、G3（注册表/服务配置），然后用 G2 核对依赖、G6 核对启动类型与触发、G7 核对恢复策略、G5 用有界事件日志定位失败点与启动耗时，最后用 G8 复核 SCM 健康、全局自动但未运行的服务线索与时钟。**只有一个组的结果不足以给高置信度结论**；关键组为无权限、工具缺失、超时或部分完成、未检查时，结论写「不确定」或「部分完成」。

**「服务正常」的成立条件**：目标服务的 G1 运行态与进程、G3 实际配置、G4 账户与权限、G5 日志窗口、G6 启动类型/延迟/触发、G7 恢复策略（服务适用时）、G8 SCM 健康与时间都有实际输出并与预期一致；G2 无未解释的依赖异常或确认无依赖。若某组属于可选/不适用，必须写出原因。少一项就写「未完全验证」。`Get-Service` 返回 Running 只是 G1 的一个子项，不代表应用健康。

---

## 2. L0 纪律、8 个状态、预算与截断

### 2.1 统一状态（每个子项和每个组都要标）

| 状态 | 什么时候写 | 触发示例（Windows） | 报告处理 |
|---|---|---|---|
| **正常** | 命令真实执行、结果完整，且输出与预期一致 | 服务按预期 Running，StartType/延迟配置符合预期，无失败恢复事件 | 附证据；Running 不可冒充业务健康 |
| **异常** | 命令真实执行并证明故障 | Automatic 服务停在 Stopped；状态 StartPending 超时；ExitCode 非零；7031/7000/7034 与目标服务匹配；必需依赖缺失且启动失败 | 写证据、影响与方向；不自动修复 |
| **不确定** | 命令执行了，但结果有歧义、运行态与配置矛盾，或只能证明「未发现」 | `Get-Service` 与 `Win32_Service` 状态不同；事件日志为空但日志被清空/轮转；svchost 共享 PID 未能归因；账户是域账户且本机无目录查询能力 | 写补证动作；不可与「异常」混同 |
| **未检查** | 因预算不足、剩余少于 8 秒、无目标服务名、前置组中止而没有运行 | 90 秒预算耗尽后未跑 G7/G8；没有 `<SERVICE>` 时 G1–G8 未执行；剩余 7 秒时 G6–G8 被跳过 | 写 `未检查(reason=budget<8s)`、`未检查(reason=no_service)`、`未检查(reason=prerequisite_failed)` 等；保留占位 |
| **无权限** | 命令因访问控制、UAC/非管理员或服务/日志 ACL 受限而失败 | 非管理员读取受保护注册表键、`sc sdshow`/`sc showsid`、部分服务详情、受保护路径或事件日志访问受限 | 标明所需权限与受影响字段；不自动提权，不把权限错误写成空结果 |
| **不适用** | 对象本身没有该特性、未配置或未被使用 | 服务没有依赖、没有恢复动作、没有 FailureCommand、没有触发条件；Win32 服务不适用驱动专属字段；非 svchost 服务没有 ServiceDll | 写 `不适用(reason=no_recovery_actions)` 等；可选子项不适用不拉低正常结论；已配置却读不到才转「不确定/无权限」 |
| **工具缺失** | 所需命令或模块不在 PATH/会话 | 受限环境中 `Get-Service`、`Get-CimInstance`、`sc.exe`、`reg.exe`、`wevtutil.exe` 或 `Get-WinEvent` 不可用；PowerShell 约束模式阻止 CIM | 写缺失项与替代路径/盲区；不凭打印文本猜结果 |
| **超时或部分完成** | 任一命令超时、组超时、输出被截断，或只完成组内部分查询 | `Get-WinEvent` 超过 120 行/64 KiB；`Get-CimInstance` 超时；G5 截断；G8 预算提前耗尽 | 标明截断点/超时点；后续组按剩余预算决定继续；结论写部分完成 |

判定规则：

- **先判「对象是否存在/是否适用」，再判故障**：服务不存在、显示名重复、驱动类型与 Win32 服务类型不同，都先按 G1/G0 核实。可选子项未配置（例如没有恢复动作、没有 DependentServices）记「不适用」；已配置但因权限读不到记「无权限」；配置存在且命令真实执行后失败才记「异常」。
- **组状态由子项状态按规则汇总，组级退出码或管道退出码不得单独作为结论**：优先级为 **异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常**；不适用只在「全部关键子项均不适用且确有理由」时作为组状态，否则在明细里保留。任何一项关键子项缺失都要降低置信度。
- **PowerShell 的错误语义不同**：`Get-Service`/`Get-CimInstance` 的非终止错误可能让管道继续，`$LASTEXITCODE` 只对 `sc.exe`、`reg.exe`、`wevtutil.exe` 等外部程序有意义。统一 runner 对每项记录真实输出、错误流、`$Error`/`-ErrorVariable`、退出码、耗时、是否超时与截断；`-ErrorAction SilentlyContinue` 不可用来掩盖「未找到」或权限错误。退出码 0 + 空输出、0 + 截断输出、0 + 错误流，都不直接算正常。
- **`sc.exe` 输出有本地化差异**：不要只靠英文 `STATE : 4 RUNNING` 或 `START_TYPE` 的字面值下结论；优先读取 `Get-Service.Status`、`Win32_Service.State/StartMode/DelayedAutoStart`、`Get-CimInstance` 的强类型字段和注册表键值，并用 `sc queryex`/`sc qc` 交叉验证。语言不同的机器要按字段结构解析，不按某一种语言的字符串硬编码。
- **超时、截断、未检查必须有可见占位**：每个未运行的组和未运行的子项都写出状态与原因，例如 `未检查(reason=budget<8s)`、`未检查(reason=no_service)`、`不适用(reason=no_recovery_actions)`、`不适用(reason=not_svchost)`；不留空白，也不用「未见异常」代替未知。
- **只读边界**：只运行查询、读取、统计、脱敏与有界解析；不执行 `Start-Service`、`Stop-Service`、`Restart-Service`、`Set-Service`、`sc.exe start/stop/pause/continue/config/failure/failureflag/sidtype/privs/sdset/delete/create`、`Set-ItemProperty`、`reg import/add/delete`、`wevtutil cl/sl`、`Restart-Computer`、`Stop-Computer`、`Set-ExecutionPolicy` 或服务二进制/驱动的任何写入。报告是 L0 唯一允许的落盘产物；备份、回滚脚本、计划任务和虚拟机快照属于 >L0 变更准备。
- **不读敏感明文**：服务账户口令、LSA secret、DPAPI/凭据库、Windows Credential Manager、`ImagePath`/命令行中的口令、`FailureCommand` 中的参数和事件消息中的凭据都不采集为报告原文。命令行的参数值、环境类的键值对和连接串一律以 `<redacted>` 替换；只保留字段名、路径的必要前缀和判断所需的最小证据。`sc qc`、注册表、`Win32_Service` 中的 `PathName`/`ObjectName` 可能含敏感参数，原始证据同样需要脱敏后才可进入报告。
- **只查本机，聚焦单一目标**：默认只对用户给出的 `<SERVICE>`（内部服务名）做本地只读查询；不使用 `-ComputerName`/远程 WinRM/Invoke-Command 扩展范围，不扫全机服务详情、不遍历注册表 `Services` 全树、不读安全日志。全局线索只在 G8 取有限条自动但未运行服务，并明确标注「全局线索，不代表已定位」。

### 2.2 预算与上限

| 范围 | 上限 | 到达上限时 |
|---|---|---|
| 整轮 L0 | **90 秒**；顶层探针 **≤ 60 条** | 剩余时间少于 8 秒时停止启动新组；未跑组/子项记「未检查」 |
| G0 | 5 秒 / 5 探针 | 记超时或部分完成；核心组仍可按剩余预算执行 |
| G1 | 10 秒 / 8 探针 | 保留既有输出，截断处标「超时或部分完成」 |
| G2 | 10 秒 / 7 探针 | 不追加无界递归依赖/逆依赖 |
| G3 | 12 秒 / 8 探针 | 注册表只读指定服务键；不再展开其他键 |
| G4 | 10 秒 / 6 探针 | 只保留账户名、SID 类型、权限名与一个目标路径的有限证据 |
| G5 | 15 秒 / 8 探针 | 事件日志只取当前时间窗内的有限事件，不扩大窗口 |
| G6 | 8 秒 / 6 探针 | 只查目标服务的启动类型、延迟标志与触发条件 |
| G7 | 10 秒 / 5 探针 | 只保留恢复策略与目标服务的失败恢复证据 |
| G8 | 10 秒 / 4 探针 | 只保留有限自动但未运行线索、SCM 核心状态与时间复核 |

- 顶层探针合计 **57 条**（上表 5+8+7+8+6+8+6+5+4），**硬上限 60 条**。一次 runner 调用、外包超时的一组查询计为一个顶层探针；探针内部的循环/管道只能处理有限条，不可用通配符扩大对象。
- 单条命令 stdout **64 KiB 或 120 行**，任一先到即截断；stderr **16 KiB 或 40 行**；单组原样输出 **256 KiB**；原始证据总量 **1 MiB**；最终报告 **32 KiB 或 300 行**。超限即截断，保留头部/尾部和关键行索引。
- G5 默认查询最近 24 小时；为覆盖跨夜故障可扩到 72 小时，但必须在报告中写明时间窗。超过窗口的事件不纳入结论。
- **8 秒停止规则**：总预算剩不足 8 秒时停止启动新组；已启动组只能收尾，输出标截断/部分完成。`未检查(reason=budget<8s)` 是合法且必须写出的结果。
- **runner**：每条查询由带墙钟超时的统一 runner 执行，记录 `rc`（PowerShell 命令可能没有）、`$LASTEXITCODE`（外部程序）、错误流、stdout/stderr 截断、超时、组内探针数与墙钟耗时。示例命令块中的查询顺序即为默认顺序；遇到对象类型不匹配时跳过不适用的子项并记录原因。
- **不重复重跑求答案**：同一子项只读两次也不一致时，第二次记录时间并标「不确定」，不在循环中不断重试；服务状态变化需要等待时，明确等待秒数和观测时间。

---

## 3. G0–G8 只读取证组

**通用约定**：`<SERVICE>` 是用户给出的**内部服务名**（如 `Spooler`、`WinDefend`、`MSSQLSERVER`、`W32Time`），不是显示名、通配符或产品名。先用精确匹配找服务；显示名匹配必须唯一，否则记 `未检查(reason=ambiguous_service)` 并索要内部名。不接收 `*`、`?`、`[]`、列表或 `--all`。先判定是 **Win32 服务**还是**内核驱动**：`Win32_Service` 通常不包含驱动，驱动要用 `Win32_SystemDriver`、注册表 `Type` 与 `sc.exe query/qc` 交叉确认；把驱动报成「服务不存在」是错误结论。

以下 PowerShell 5.1 片段是 L0 的命令形状；实际执行由 runner 包在 5/10/12/15 秒等组的超时内。`$svc` 用精确内部名，`$svcEsc` 用于 WQL 单引号转义。每条查询的输出只保留关键字段，再由 runner 截断。

### G0 环境、工具与查询身份（5 秒 / 5 探针）

```powershell
$ErrorActionPreference = 'Stop'
$svc = '<SERVICE>'
$svcEsc = $svc.Replace("'", "''")
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$p = New-Object Security.Principal.WindowsPrincipal($id)
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
[pscustomobject]@{
  Computer = $env:COMPUTERNAME
  User = $id.Name
  IsAdmin = $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  PSVersion = $PSVersionTable.PSVersion.ToString()
  Caption = $os.Caption; Version = $os.Version; Build = $os.BuildNumber
  NowLocal = (Get-Date).ToString('o'); NowUtc = [DateTime]::UtcNow.ToString('o')
  Culture = [Globalization.CultureInfo]::CurrentUICulture.Name
}
foreach ($c in 'Get-Service','Get-CimInstance','sc.exe','reg.exe','wevtutil.exe','Get-WinEvent','Get-Process','tasklist.exe') {
  $cmd = Get-Command $c -ErrorAction SilentlyContinue
  [pscustomobject]@{ Command = $c; Available = [bool]$cmd; Source = $cmd.Source }
}
# 精确服务名是否可见（只有唯一命中才继续）
@(Get-CimInstance Win32_Service -Filter "Name='$svcEsc'" -ErrorAction SilentlyContinue).Count
@(Get-CimInstance Win32_SystemDriver -Filter "Name='$svcEsc'" -ErrorAction SilentlyContinue).Count
```

判定：记录 Windows 版本/构建、PowerShell、当前用户/管理员状态、系统语言、时间与时区、工具可用性与 SCM 是否可查询。非管理员不是「无权限」的充分条件：先实际查询，再对失败的具体子项记无权限。受限会话/SEL/受保护服务读取失败要保留原始错误摘要。管理员状态只说明当前会话权限，不代表目标服务的运行账户权限。

### G1 运行时状态、进程与退出码（10 秒 / 8 探针）

```powershell
$svc = '<SERVICE>'; $svcEsc = $svc.Replace("'", "''")
Get-Service -Name $svc -ErrorAction Stop |
  Select-Object Name, DisplayName, Status, StartType, CanStop, CanPauseAndContinue,
                ServicesDependedOn, DependentServices
$w = Get-CimInstance Win32_Service -Filter "Name='$svcEsc'" -ErrorAction Stop
if ($w) {
  $w | Select-Object Name, DisplayName, State, Status, ProcessId, ExitCode, ServiceSpecificExitCode,
                   StartMode, DelayedAutoStart, StartName, PathName, ServiceType, ErrorControl,
                   Started, AcceptStop, AcceptPause, CheckPoint, WaitHint
} else {
  Get-CimInstance Win32_SystemDriver -Filter "Name='$svcEsc'" -ErrorAction Stop |
    Select-Object Name, DisplayName, State, Status, StartMode, PathName, ServiceType,
                  ErrorControl, Started, AcceptStop, AcceptPause, ExitCode
}
sc.exe queryex "$svc"
# 仅当 ProcessId > 0 且进程仍存在时读取有界的进程证据
$svcPid = if ($w) { [int]$w.ProcessId } else { 0 }
if ($svcPid -gt 0) {
  Get-Process -Id $svcPid -ErrorAction SilentlyContinue |
    Select-Object Id, ProcessName, StartTime, CPU, WorkingSet64, Threads, HandleCount, Path
  tasklist.exe /svc /fi "PID eq $svcPid"
}
```

判定：区分 Running、StartPending、PausePending、ContinuePending、StopPending、Stopped、Paused（`Get-Service` 与 CIM 状态可能有取值映射差异）；`Started/AcceptStop/AcceptPause` 分别表示 SCM 视角。**`ProcessId=0`、进程已退出、退出码为空、ExitCode=0 与 State=Running 都不自动等于健康**：前者可能是 StopPending/服务宿主切换，后者可能业务卡死或由恢复策略反复拉起。共享 `svchost.exe` 的 StartTime/CPU 属于宿主进程，不是目标服务的独立启动时间；需在报告中写明共享宿主。内核驱动可能没有用户态 PID，按驱动字段记录并标「不适用」。查看 `StartName`/`PathName` 时执行脱敏。

### G2 依赖、逆依赖与依赖边（10 秒 / 7 探针）

```powershell
$svc = '<SERVICE>'
$s = Get-Service -Name $svc -ErrorAction Stop
$s.ServicesDependedOn | Select-Object Name, DisplayName, Status, StartType
$s.DependentServices  | Select-Object Name, DisplayName, Status, StartType
sc.exe enumdepend "$svc"
sc.exe qc "$svc"
# 有界依赖图（最多 32 个节点）：从目标沿 ServicesDependedOn 正向遍历，并单独沿 DependentServices 反向遍历
$edges = New-Object System.Collections.Generic.List[object]
$seen = @{}; $queue = New-Object System.Collections.Queue; $queue.Enqueue($svc)
while ($queue.Count -gt 0 -and $seen.Count -lt 32) {
  $n = $queue.Dequeue(); if ($seen.ContainsKey($n)) { continue }; $seen[$n] = $true
  $o = Get-Service -Name $n -ErrorAction SilentlyContinue
  if ($o) {
    foreach ($d in @($o.ServicesDependedOn)) {
      if ($d.Name) {
        $edges.Add([pscustomobject]@{ Direction = 'Forward'; From = $n; To = $d.Name })
        if (-not $seen.ContainsKey($d.Name)) { $queue.Enqueue($d.Name) }
      }
    }
  }
}
$edges | Select-Object -First 64 | Format-Table -AutoSize
"ForwardNodes=$($seen.Count); ForwardEdges=$($edges.Count); ForwardTruncated=$($edges.Count -gt 64 -or $seen.Count -ge 32)"

$rEdges = New-Object System.Collections.Generic.List[object]
$rSeen = @{}; $rQueue = New-Object System.Collections.Queue; $rQueue.Enqueue($svc)
while ($rQueue.Count -gt 0 -and $rSeen.Count -lt 32) {
  $n = $rQueue.Dequeue(); if ($rSeen.ContainsKey($n)) { continue }; $rSeen[$n] = $true
  $o = Get-Service -Name $n -ErrorAction SilentlyContinue
  if ($o) {
    foreach ($d in @($o.DependentServices)) {
      if ($d.Name) {
        $rEdges.Add([pscustomobject]@{ Direction = 'Reverse'; From = $d.Name; To = $n })
        if (-not $rSeen.ContainsKey($d.Name)) { $rQueue.Enqueue($d.Name) }
      }
    }
  }
}
$rEdges | Select-Object -First 64 | Format-Table -AutoSize
"ReverseNodes=$($rSeen.Count); ReverseEdges=$($rEdges.Count); ReverseTruncated=$($rEdges.Count -gt 64 -or $rSeen.Count -ge 32)"

# 有界正向边上的环检测（颜色标记：1=当前路径，2=已完成）
$adj = @{}
foreach ($e in $edges) {
  if (-not $adj.ContainsKey($e.From)) { $adj[$e.From] = New-Object System.Collections.Generic.List[string] }
  [void]$adj[$e.From].Add($e.To)
}
$color = @{}; $cycle = New-Object System.Collections.Generic.List[string]
$walk = $null
$walk = {
  param([string]$node)
  if ($color[$node] -eq 1) { [void]$cycle.Add($node); return }
  if ($color[$node] -eq 2) { return }
  $color[$node] = 1
  if ($adj.ContainsKey($node)) { foreach ($next in $adj[$node]) { & $walk $next } }
  $color[$node] = 2
}
foreach ($n in @($seen.Keys)) { & $walk $n }
if ($cycle.Count -gt 0) { "CycleDetected=$($cycle -join ' -> ')" } else { 'CycleDetected=NoneInBoundedForwardGraph' }
```

判定：G2 要产出正向依赖、反向依赖、缺失/Disabled 依赖、环路或重复边、依赖拓扑中的 `start-pending` 线索。`Wants`/`Requires` 是 systemd 术语，Windows 对应的是 **SCM 的必需依赖（DependOnService/RequiredServices）与触发条件/启动顺序**，不要套用 Linux 的语义。`Get-Service` 的 `ServicesDependedOn` 是直接依赖；`sc enumdepend` 与反向遍历要分别做，不可只列一个方向。依赖服务停着并不必然等于故障：SCM 可能按依赖关系拉起它；但若依赖被 Disabled/缺失、或依赖自身 failed，才是强失败证据。检测到环路时记录节点与边，不无限递归；若 SCM 以 1059 驳回成环配置，记录拒绝结果与“未成功构造环”，不得把被拒绝的写入当成已构造的环。

### G3 注册表真实配置、ImagePath/ServiceDll 与安全描述符（12 秒 / 8 探针）

```powershell
$svc = '<SERVICE>'
$reg = "HKLM:\SYSTEM\CurrentControlSet\Services\$svc"
Get-ItemProperty -Path $reg -ErrorAction Stop |
  Select-Object PSChildName, Type, Start, DelayedAutoStart, ImagePath, ObjectName,
                DependOnService, Group, Tag, ErrorControl, ServiceSidType,
                RequiredPrivileges, FailureActionsOnNonCrashFailures,
                FailureActions, FailureCommand, ResetPeriod
sc.exe qc "$svc"
sc.exe qdescription "$svc"
sc.exe sdshow "$svc"
Get-Item -LiteralPath $reg | Select-Object Name, Owner, LastWriteTimeUtc
Get-ItemProperty -Path (Join-Path $reg 'Parameters') -ErrorAction SilentlyContinue |
  Select-Object ServiceDll, ServiceDllUnloadOnStop, ServiceMain
```

判定：注册表是 SCM 读取服务配置的直接来源，`sc qc` 与 `Get-CimInstance` 是核对视图。`Start` 数值、`Type` 位标志、`DelayedAutoStart`、`ImagePath`（可能含引号/参数/环境变量）、`ObjectName`、`DependOnService`、Group/Tag、`ServiceSidType`、`RequiredPrivileges`、`FailureActions` 等要与 `sc qc`/`sc qfailure`/`sc qtriggerinfo` 对读。**注册表存在不等于运行态正确，注册表读不到也不等于服务不存在**：受保护服务或非管理员会话可能返回访问受限，按实际错误分类。`ImagePath`、`ServiceDll` 和 `FailureCommand` 只保留必要路径/参数名；参数值、口令、连接串、令牌以 `<redacted>` 呈现。`ServiceDll` 只适用于 svchost 承载的服务；普通 exe 服务该项属于「不适用」，不据此判缺失。驱动与服务的 Type 不同，驱动没有 ServiceDll/用户态进程时标「不适用」。

### G4 服务账户、服务 SID、权限与路径可访问性（10 秒 / 6 探针）

```powershell
$svc = '<SERVICE>'; $svcEsc = $svc.Replace("'", "''")
$w = Get-CimInstance Win32_Service -Filter "Name='$svcEsc'" -ErrorAction Stop
$w | Select-Object Name, StartName, StartMode, ServiceType
$obj = (Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$svc" -ErrorAction Stop).ObjectName
# 仅对本地账户做有界的本地查询；域账户/受管服务账户不做网络查询
$account = $obj -replace '^\.\\',''
if ($account -and $account -notmatch '^(LocalSystem|NT AUTHORITY\\(LocalService|NetworkService)|LocalService|NetworkService)$') {
  Get-LocalUser -Name $account -ErrorAction SilentlyContinue |
    Select-Object Name, Enabled, PasswordRequired, Lockout, SID
}
sc.exe showsid "$svc"
sc.exe sdshow "$svc"
Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$svc" -ErrorAction Stop |
  Select-Object ServiceSidType, RequiredPrivileges, ObjectName
```

判定：账户分类优先按 SCM 的 `StartName`/注册表 `ObjectName` 原文记录并脱敏；`LocalSystem`、`LocalService`、`NetworkService`、gMSA（`DOMAIN\name$`）、域用户、本地用户的行为不同，不可只用「不是管理员」概括。`Get-LocalUser` 只查本地账户，域账户、gMSA、账号是否锁定/密码是否过期、登录权限（SeServiceLogonRight）与服务 SID 实际注册情况可能属于盲区，需由组织目录/安全基线工具证明；不可因 `Get-LocalUser` 查不到就判定账户不存在。`sc showsid`/`sc sdshow` 的失败按无权限或未检查处理；SDDL 只反映服务安全描述符，不等于文件 ACL/服务 SID/登录权限。读取服务二进制所在目录的 ACL 时用 `Get-Acl` 并同样脱敏路径；不读取 `C:\Windows\System32\config\SAM`/LSA/DPAPI/凭据文件。

### G5 事件日志、SCM 事件、启动耗时与日志盲区（15 秒 / 8 探针）

```powershell
$svc = '<SERVICE>'
$disp = (Get-Service -Name $svc -ErrorAction Stop).DisplayName
$since = [DateTime]::UtcNow.AddHours(-24)
$pat = [regex]::Escape($disp) + '|' + [regex]::Escape($svc)
function Get-BoundedEvents([hashtable]$Filter, [int]$Max) {
  try { Get-WinEvent -FilterHashtable $Filter -MaxEvents $Max -ErrorAction Stop }
  catch { Write-Warning ("event query empty or failed: " + $_.Exception.Message) }
}
Get-BoundedEvents @{LogName='System'; ProviderName='Service Control Manager'; Level=2; StartTime=$since} 80 |
  Where-Object { $_.Message -match $pat } |
  Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
Get-BoundedEvents @{LogName='System'; ProviderName='Service Control Manager'; Id=7036; StartTime=$since} 60 |
  Where-Object { $_.Message -match $pat } |
  Select-Object TimeCreated, Id, LevelDisplayName, Message
Get-BoundedEvents @{LogName='Application'; Level=2; StartTime=$since} 60 |
  Where-Object { $_.Message -match $pat } |
  Select-Object TimeCreated, Id, ProviderName, LevelDisplayName, Message
Get-WinEvent -ListLog System -ErrorAction Stop |
  Select-Object LogName, IsEnabled, RecordCount, FileSize, LogMode, LastWriteTime
$p = (Get-CimInstance Win32_Service -Filter "Name='$($svc.Replace("'","''"))'" -ErrorAction SilentlyContinue).ProcessId
if ($p -and $p -gt 0) { Get-Process -Id $p -ErrorAction SilentlyContinue | Select-Object Id, StartTime }
```

判定：重点事件 ID 包括 **7000**（服务启动失败）、**7001**（依赖服务失败传播）、**7009**（启动超时）、**7011**（服务响应超时）、**7022**（挂起）、**7023**（服务终止并带错误）、**7024**（服务以特定 exit code 终止）、**7026**（boot-start 驱动/服务加载失败）、**7031**（意外终止，可关联恢复动作）、**7034**（意外终止且带服务名）、**7036**（服务状态变更）、**7040**（启动类型变更）、**7042**（启动类型变更被拒）、**7043**（禁用服务的启动请求被忽略）、**7045**（新服务安装）。事件消息会本地化，优先用 Id、`Properties`、时间窗和服务显示名/内部名匹配；不要把英文消息硬编码。7036 可近似给出 start-pending→running 的启动耗时，但事件记录可能延迟/批量写入；**没有 7036 启动对，就写未测到，不虚构耗时**。`Get-WinEvent -ListLog System`/`wevtutil gl System` 的 IsEnabled、RecordCount、FileSize、LogMode、LastWriteTime（以及保留策略）用于识别日志停用、清空、轮转或过小的盲区；空结果和有权限的空日志分开写。应用日志层可用同名/同程序错误事件补充，但只做有限时间窗与条数。

### G6 启动类型、延迟标志与触发条件（8 秒 / 6 探针）

```powershell
$svc = '<SERVICE>'; $svcEsc = $svc.Replace("'", "''")
Get-Service -Name $svc -ErrorAction Stop | Select-Object Name, Status, StartType
Get-CimInstance Win32_Service -Filter "Name='$svcEsc'" -ErrorAction Stop |
  Select-Object Name, State, StartMode, DelayedAutoStart, Started
sc.exe qc "$svc"
sc.exe qtriggerinfo "$svc"
$reg = "HKLM:\SYSTEM\CurrentControlSet\Services\$svc"
Get-ItemProperty -Path $reg -ErrorAction Stop | Select-Object Start, DelayedAutoStart, Type, TriggerInfo
if (Test-Path (Join-Path $reg 'TriggerInfo')) {
  Get-ChildItem -Path (Join-Path $reg 'TriggerInfo') -ErrorAction SilentlyContinue | Select-Object -First 16 Name, PSChildName
}
```

判定：Win32 服务的 `StartMode`（Auto/Manual/Disabled/Boot/System）与 `DelayedAutoStart` 必须一起看；"Automatic (Delayed Start)" 不是单独的 Start 数值，`Get-Service.StartType` 可能仍显示 Automatic，延迟标志以 WMI/注册表/`sc qc` 为准。触发条件与依赖、延迟启动、手动启动是不同机制；`sc qtriggerinfo` 或 TriggerInfo 不存在时先区分「没有配置触发条件」（不适用）与「工具/版本不支持、权限受限」（不确定/无权限/工具缺失）。服务类型是驱动（Boot/System 驱动）时启动类型字段必须特别标注，修改属 L4。硬件/事件触发、ETW 回调等新机制不在本技能静态配置之外的内部状态中，遇到未列字段写盲区。

### G7 恢复策略、失败动作与重启循环（10 秒 / 5 探针）

```powershell
$svc = '<SERVICE>'; $svcEsc = $svc.Replace("'", "''")
sc.exe qfailure "$svc"
Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$svc" -ErrorAction Stop |
  Select-Object FailureActions, FailureCommand, ResetPeriod, FailureActionsOnNonCrashFailures
Get-CimInstance Win32_Service -Filter "Name='$svcEsc'" -ErrorAction Stop |
  Select-Object Name, State, ProcessId, ExitCode, ServiceSpecificExitCode
# 近 72 小时内与目标的 7031/7034/7000/7009/7036 事件（与 G5 共享有界窗口，不另开无界查询）
$since = [DateTime]::UtcNow.AddHours(-72)
function Get-BoundedEvents([hashtable]$Filter, [int]$Max) {
  try { Get-WinEvent -FilterHashtable $Filter -MaxEvents $Max -ErrorAction Stop }
  catch { Write-Warning ("event query empty or failed: " + $_.Exception.Message) }
}
Get-BoundedEvents @{LogName='System'; ProviderName='Service Control Manager'; Id=7031,7034,7000,7009; StartTime=$since} 60 |
  Where-Object { $_.Message -match ([regex]::Escape($svc) + '|' + [regex]::Escape((Get-Service -Name $svc).DisplayName)) } |
  Select-Object TimeCreated, Id, Message
```

判定：`sc qfailure` 的 FAILURE_ACTIONS 可能含 RESTART（延迟毫秒）、RUN PROCESS（失败命令）、REBOOT（重启消息）；`ResetPeriod` 决定失败计数重置窗口；`FailureActionsOnNonCrashFailures` 为真时，服务正常退出但报告失败也可能触发恢复动作。区分「已配置恢复动作」与「本次事件真的触发恢复」：用 7031/7034、进程启动时间、7036 与 `ProcessId` 是否变更交叉核对；仅看到 qfailure 配置不可证明恢复已发生，仅看到一次事件也不可证明恢复策略已生效。RUN PROCESS 的 FailureCommand 宜指向可执行文件；指向 `.cmd`/`.bat` 时需在报告里说明脚本宿主/路径差异，避免把「已配置」当成「已触发」。失败命令/失败消息可能含路径、口令或令牌，报告前脱敏。Win32 驱动通常不适用用户态服务的恢复动作，按 G1 类型标「不适用」；读取失败/权限不足按无权限处理。不要把 `ExitCode=0` 当作没有失败；也不可只看 `sc qfailure` 的英文输出解析所有动作。

### G8 SCM 健康、自动但未运行线索、时间与复核（10 秒 / 4 探针）

```powershell
$svc = '<SERVICE>'
Get-Service -Name EventLog,RpcSs,DcomLaunch,PlugPlay,Power -ErrorAction SilentlyContinue |
  Select-Object Name, Status, StartType
$autoStopped = Get-CimInstance Win32_Service -Filter "StartMode='Auto'" -ErrorAction Stop |
  Where-Object { $_.State -ne 'Running' } |
  Select-Object -First 40 Name, DisplayName, State, StartMode, ProcessId, ExitCode, StartName
$autoStopped
Get-CimInstance Win32_OperatingSystem -ErrorAction Stop |
  Select-Object Caption, Version, BuildNumber, LastBootUpTime, LocalDateTime, CurrentTimeZone
sc.exe queryex "$svc"
w32tm.exe /query /status 2>&1 | Select-Object -First 40
```

判定：SCM 核心依赖（RPC/DCOM、事件日志、即插即用、电源）异常时，先怀疑 SCM/系统层，不在目标服务上继续加重启；但 `Get-Service` 对受限服务可能返回受限/空结果，要与 `sc queryex` 和 G0 交叉。自动启动但未运行列表是**全局线索**，可能含特意 Manual/Disabled?（只取 `StartMode='Auto'`）、被事件触发、被组策略覆盖或当前环境不适用；需要逐个回到 G1/G3/G6。默认最多 40 条且只列摘要，超出截断并写「部分完成」。时间/时区/LastBootUpTime 用于解释事件时间窗与 24/72 小时过滤；`w32tm` 在服务不可用、权限不足或域环境下可能失败，按实际状态记录。最后复核目标服务的当前 Running/Stopped 与最初快照是否变化，防止诊断期间发生变化。

---

## 4. 判定与交叉验证

| 观察组合 | 结论倾向 | 必须补的对照 | 避免 |
|---|---|---|---|
| G1 `State=Running` 但 G4 进程不存在/`ProcessId=0`，或被托管在共享 svchost | A（运行时/进程） | `sc queryex`、7036、`tasklist /svc /fi "PID eq <pid>"`、进程 StartTime、G5 | 把 Running 当作应用健康；把 svchost 进程 CPU/时间是服务自身消耗 |
| G1 StopPending/StartPending 持续，G5 有 7009/7011 或 G7 有恢复配置与 7031 | A/F（挂起或恢复循环） | 时间戳、`CheckPoint`/`WaitHint`、7036 状态变化、恢复动作与延迟 | 只执行一次 restart 覆盖现场；把 Pending 直接判成进程死亡 |
| G3 ImagePath/ServiceDll 缺失、路径不可读，G5 7000/7024，G2 依赖失败 | B（二进制/执行链） | 文件存在与 ACL、账户读取权限、`sc qc` 与 `Win32_Service`、应用程序事件 | 不区分路径不存在与权限受限；将服务 Dll 与普通 exe 混淆 |
| G2 必需依赖缺失/Disabled/失败，G5 7001/7000，G1 服务 failed | C（依赖/触发） | `ServicesDependedOn`、`DependentServices`、`sc enumdepend` 双向遍历、G8 SCM | 把 `Get-Service` 的间接依赖当全图；把停着的可选依赖一律判故障 |
| G3 ObjectName 与 G4 账户/`sc showsid` 不一致；G5 有 7000/7034 账户或文件访问错误 | D（账户/权限） | StartName、注册表 ObjectName、gMSA/域账户、ServiceSidType、RequiredPrivileges、路径 ACL | 把域账户查不到=账户不存在；把账户密码/登录权限当成可读元数据 |
| G6 `StartMode=Manual`/Disabled 但 G1 Running；或 Auto 但 Stopped；或 DelayedAutoStart 未显示 | E（启动类型/触发） | `StartMode` + `DelayedAutoStart` + `Type` + `sc qc` + 触发条件 + G2 依赖 | 把 Auto 当一定启动成功；把 Manual 当不会运行；只看 `Get-Service.StartType` |
| G7 qfailure 有 RESTART，G5 有 7031/7034 与 7036 的启动间隔 | F（恢复策略/循环） | `FailureActionsOnNonCrashFailures`、ResetPeriod、进程启动时间、ExitCode | 把「配置了恢复动作」当成「已触发」；把一次内部错误重启当成自动恢复成功 |
| G5 有 7036/7031 时间对，但日志被清空/轮转；或空日志因禁用/权限受限 | G（事件可见性/启动耗时） | `Get-WinEvent -ListLog System`、`wevtutil gl`、应用日志、G8 时间 | 把空输出当「没有故障」；用事件时间差冒充精确启动耗时 |
| G1-G8 显示 Running 且配置正常，但应用健康检查/端口/业务失败 | H（应用/外部依赖） | 应用日志、线程/响应/健康检查、端口与下游；不扩大服务重启 | 用 SCM Running 掩盖应用层故障 |
| G1 与 G3 矛盾，或关键组「无权限/工具缺失/超时或部分完成/未检查」 | I（证据不足）或系统层 | 重跑失败子项、`sc queryex`/`Get-CimInstance`、G0/G8 | 用配置覆盖运行态；用空白冒充正常 |

**证据权重**：当前 SCM 实时状态与进程（G1/G8）优先于当前注册表/服务配置（G3），再优先于近期事件日志（G5/G7）；配置与运行时不一致时并列两边证据，写「配置与运行时不一致」，不自行猜哪边正确。事件日志可能有延迟、被轮转、被清空或受权限限制；看不到不等于没有。`Get-Service` 与 CIM 冲突时在 2 秒内复核一次并记录两次时间，仍不一致就写「不确定」。

---

## 5. L0–L4 风险分级

**通用定义**：L0 只读；L1 低影响且可立即恢复的单对象运行期/配置动作；L2 普通服务的启停/重启/暂停或单对象低风险启动类型调整；L3 持久改变服务语义、账户、恢复动作、依赖、触发、二进制路径或受影响面的变更；L4 可能切断当前 RDP/SSH/WinRM/网络管理入口、影响 SCM/boot/关键系统/数据库/存储/安全面，或批量/通配/删除/重装级变更。任何 >L0 动作都必须加载 `ops-change-safety` 并依次通过三道闸门：**核对校验 → 危险操作确认 → 人工最后授权**；L4 另需用户复述目标与风险（双人确认按现场制度）。加载本技能只给 L0，不代表授权任何变更。

| 对象/动作 | L0（只读） | L1 | L2 | L3 | L4 |
|---|---|---|---|---|---|
| 诊断：状态、CIM、`sc queryex/qc/qfailure/qtriggerinfo/sdshow/showsid`、事件查询、注册表读取 | 全部只读 | — | — | — | — |
| `Start-Service`/`Stop-Service`/`Restart-Service`/`Suspend-Service`、`sc start/stop/pause/continue` | 不执行 | 隔离测试机中无依赖、无管理面影响的测试/可选服务，且可立即恢复 | 普通非关键、无下游或下游已确认、已有备份的单服务启停/重启 | 有状态/业务关键服务、带下游依赖、重启会传播影响但非管理面 | SCM/远程/网络/日志/安全/存储核心、启动关键链、管理面或批量/通配符服务操作 |
| 启动类型 `Set-Service -StartupType`、`sc config start=`、DelayedAutoStart | `Get-Service.StartType`、CIM/`sc qc`/注册表只读 | — | 普通非关键服务单对象、已有备份、维护窗口明确 | 管理相关但有回滚路径者、Boot/System 以外驱动、与依赖/触发组合变更 | Boot/System 驱动、SCM/网络/远程/存储/安全服务、批量或组策略级修改 |
| `Set-Service` 账户、`sc config obj=`、`sc sidtype`、`sc privs`、服务 SID/权限 | 只读 `StartName`/ObjectName/ServiceSidType/RequiredPrivileges/`sc showsid`/`sc sdshow` | — | — | 受管账户/服务 SID/权限的精确单对象变更，已有可验证回滚与凭据管理，且不影响管理面 | 原始账户为域用户且口令/回滚凭据未证明可用、管理面/关键服务、批量或删除 SID/权限 |
| ImagePath、ServiceDll、参数/工作目录、binary 替换、驱动安装/卸载 | 只读路径/哈希/版本/ACL/注册表 | — | — | 普通非关键服务单文件精确替换，已有备份、哈希和可恢复路径 | 驱动、受保护系统目录/服务、启动链、批量/整文件覆盖、删除/重注册服务 |
| 依赖 `DependOnService`/SCM 依赖、触发条件 `TriggerInfo`、Group/Tag | 只读依赖图与触发 | — | — | 普通服务单对象依赖/触发变更，先快照与备份 | 管理面/网络/存储/启动链依赖、循环依赖修复、批量/通配符修改 |
| 恢复策略 `sc failure`、`sc failureflag`、FailureActions/FailureCommand/ResetPeriod | 只读 `sc qfailure`、注册表、事件 | — | 普通非关键服务的单个恢复延迟/计数类参数，先备份 | 普通服务的失败命令、重启/运行程序组合、关键业务服务恢复策略 | 管理面/关键服务恢复策略、失败命令指向系统级程序、恢复循环/批量 |
| `sc create/delete`、服务注册/注销、驱动 `sc create type= kernel` | 只读服务存在与配置 | — | — | 隔离测试 VM 上的测试服务创建/删除（须快照、专用前缀、回滚） | 生产主机、未知/系统服务、批量、驱动、删除服务键或服务 |
| `wevtutil cl`、日志配置/清空、`Clear-EventLog`、审计策略 | 只读事件和日志设置 | — | — | — | 清除事件日志/改日志配置会破坏证据；变更审计策略/日志大小或保留策略按 L4 |
| 注册表服务键批量/整键导入、`sc sdset`、安全描述符、服务 ACL | 读取单个键和 SDDL | — | — | 单个服务键的精确值改回/恢复，且已有备份 | 批量/递归/整键覆盖、SCM/系统级键、SDDL/ACL 改变权限边界、组策略级 |
| 重启/关机、`Restart-Computer`、`bcdedit`、启动配置、系统还原点恢复 | 只读 uptime/启动时间 | — | — | — | 重启/关机、启动配置、系统级恢复/快照回滚：远程/无带外时按 L4 |

**定级细则**：

- 只要动作可能切断当前 RDP、WinRM、SSH、VPN/网络、防火墙或远程管理服务（`TermService`、`WinRM`、`sshd`、网络/防火墙/SCM/EventLog/DcomLaunch/RpcSs/PlugPlay/Power` 等），**至少 L4**；无带外控制台、无快照、无延时回滚任务时不执行。把管理面服务放在普通“重启”里是错误定级。
- `Start-Service`/`Stop-Service`/`Restart-Service` 的最小级别为 **L2**（仅限 L1 表中列出的隔离测试/明确低影响条件）；带 `-Force`/依赖级联或在关键/管理面/数据库/存储服务上执行升到 **L3–L4**。`Restart-Service` 只重启进程，不可替代配置修改、`sc failure` 或 SCM 重载；服务状态 Pending 时先查原因，不反复重启。
- `Set-Service -StartupType`、`sc config start=`、`DelayedAutoStart`、`sc failure` 都是持久配置变更，必须备份；`Start-Service` 只改变当前运行态，**启动类型**只影响服务下一次启动，二者分开记录、分开回滚。`Automatic (Delayed Start)` 与 Automatic 不同，不可互相替代。
- 服务账户/`sc sidtype`/`sc privs`/服务二进制/ServiceDll/依赖/触发/恢复命令属于 L3；其中能直接影响管理面、启动关键链、数据库、存储或安全基线的按 L4。**服务账户变更必须有可验证的原始账户恢复路径**；原始账户口令不可恢复、受管账户不可回滚、域账户查询不唯一时直接按 L4，并以快照为首选恢复。
- `sc failure`（恢复动作）、`sc failureflag`（FailureActionsOnNonCrashFailures）和失败命令组合作为同一变更单评估；失败命令可能执行系统级操作，不可因为是“恢复”而降低级别。恢复策略的重置/延迟看起来很小，也会改变故障循环，按用途和服务等级定级。
- 单服务 `sc sdshow`/`sc sdset` 是只读/写入两端：`sdshow` 是 L0，`sdset` 影响谁能控制/查询/启动服务，按 L4；`sc showsid` 是 L0，`sc sidtype`/`sc privs` 修改服务安全上下文，按 L3/L4。
- 任何批量、通配符、`Get-Service | ... | Restart-Service`、整键 `reg import`/`reg delete`、通配符删除、大规模服务中断级联按 **L4**；一次只改一个确切服务名。`-Force` 和 `-DependentServices` 扩大影响面，先列清单再评估，不顺手使用。
- 事件日志/证据清理不在 L0：`Clear-EventLog`、`wevtutil cl`、删除日志文件会破坏证据，按 L4 并先保存证据。服务删除/重装/驱动安装也按 L3–L4；生产主机上的服务删除按 L4。
- 三道闸门的具体留痕：变更单写清目标内部名/显示名、当前/目标状态、级别、L1–L4 依据、影响面、维护窗口、备份路径、带外/快照、延时回滚任务、回滚与复验；**用户明确授权只覆盖该精确对象和动作**，不扩展到同族服务/通配符/重启机器。用户只说“看看”或“是否可以关”不构成 >L0 授权。

---

## 6. 远程/管理面保护与变更顺序

**远程及管理面变更固定前置条件**（L1–L4 均适用；L0 只读查询不需要）：

1. **带外控制台已就绪**：VMware/vSphere/Hyper-V VMConnect、云串口/控制台、IPMI/物理带外或宿主控制台已打开并能登录。RDP、WinRM、SSH、VPN 只有当前会话时不算带外；当前 RDP/WinRM/SSH 会话断开时不可自救。
2. **快照/恢复点优先**：在隔离 VM 先创建并验证命名快照（如 `pre-service-<ID>-<UTC>`）；物理机使用已验证的备份/系统映像/恢复介质。快照成功前不执行变更；记录恢复入口和最近验证时间。
3. **延时回滚任务独立于会话，最好独立于重启**：用任务计划程序创建一次性、以 `SYSTEM` 运行且 ACL 限管理员的回滚任务（或运维平台受控回滚作业），在目标主机本地触发，不依赖当前 PowerShell 会话。若变更跨重启，要加启动触发/启动后回滚路径，或明确以 VM 快照为恢复手段；临时 PowerShell Job/当前会话里的 `Start-Sleep` 不算可靠回滚。任务准备本身按 L3 评估，执行前先验证任务触发、日志位置和取消命令：
   ```powershell
   # 变更准备示例，不在 L0 执行
   schtasks.exe /Create /TN "\ops-win-service-manager\rollback-<ID>" /SC ONCE /ST <HH:mm> /RU SYSTEM /RL HIGHEST /TR "powershell.exe -NoProfile -ExecutionPolicy Bypass -File <ADMIN_ONLY_ROLLBACK_SCRIPT>"
   schtasks.exe /Query /TN "\ops-win-service-manager\rollback-<ID>" /V /FO LIST
   schtasks.exe /Delete /TN "\ops-win-service-manager\rollback-<ID>" /F   # 成功后取消
   ```
   时间、脚本路径和 ACL 由变更单确定；脚本不可写入仓库，勿写出口令/Token，恢复动作只覆盖本次对象。跨重启验证时定期任务/启动回滚必须在快照之后、变更之前建立，否则按快照恢复优先。
4. **保留当前入口、先增量后移除**：不从当前 RDP/WinRM/SSH 会话里重启自身依赖的 SCM/RPC/网络/远程服务；需要改 RDP 端口、防火墙或监听时，先在带外控制台增加可用新入口并验证，确认后再谈旧入口清理。当前管理会话只用于读取和已批准的单步变更。
5. **先核对、再备份、再变更**：按第 7 节生成备份并校验；在变更前跑 G1/G3/G5 的目标子集，确认初始状态；任何命令执行前先核对目标名、账户、依赖和回滚路径。
6. **一次一个对象、失败即停**：不在失败配置上叠加第二个变更；不把 `Restart-Service -Force` 当作回滚；服务配置变更后按第 7.3 节验证，必要重启只在隔离窗口/快照保护下做。

**推荐顺序**：

1. 打开/确认带外控制台，记录快照名/恢复入口；若没有带外或快照未验证，变更提案停在这里，继续补证。
2. 生成备份目录 `%ProgramData%\ops-win-service-manager\backups\<UTC>-<ID>\`，保存配置、恢复策略、账户、依赖、SDDL、状态和哈希。
3. 准备并验证回滚脚本、计划任务触发日志、备份哈希；记录取消条件。
4. 在获授权的单步变更中执行服务动作；每次输出 RC/对象/时间，不在同一会话失去控制时继续下一个。
5. 从独立新 RDP/WinRM/SSH 会话（或带外控制台）验证：目标服务状态、依赖、新入口/管理面、事件日志无新失败；不可只看原会话仍在。
6. 需要跨重启的配置变更，在隔离 VM 重启后再跑 G1/G3/G5/G8 的目标子集；持久化未测时明确写「持久化未验证」。失败按第 7.2 节回滚或从快照恢复，恢复后再分析。
7. 验证通过后才取消延时回滚任务并记录；旧服务配置/注册表旧值的清理另立变更单，不与本次成功路径混合。

**管理面特别规则**：涉及 `TermService`/RDP、`WinRM`、`sshd`、`LanmanServer`、`Dhcp`/网络适配器相关服务、`MpsSvc`/Windows Firewall、`EventLog`、`DcomLaunch`、`RpcSs`、`PlugPlay`、`Power`、存储/文件系统驱动、或启动值为 Boot/System 的驱动，变更前先假定可能失去远程管理；没有带外和已验证快照时只给只读证据与 L4 提案，不执行。与 `ops-change-safety` 的 Windows 服务回滚模板一起使用，级别取两者中更严格者。

---

## 7. 备份、回滚与复验

### 7.1 备份

变更前备份目录固定为 **`%ProgramData%\ops-win-service-manager\backups\<UTC>-<ID>\`**（只落在受控运维路径，不进入代码仓库；脚本用 `$env:ProgramData` 展开，实际用户可见路径不等于 SYSTEM 可访问路径）。备份目录 ACL 只允许 Administrators（及必要的 SYSTEM/运维恢复身份）读取；备份可能包含服务配置路径/参数，报告只写路径、哈希与脱敏摘要。

| 对象 | 备份内容 | 备份要点 |
|---|---|---|
| 服务配置/注册表 | `reg.exe export "HKLM\SYSTEM\CurrentControlSet\Services\<SERVICE>" "<BK>\service.reg" /y`；`sc qc`、`sc qfailure`、`sc qtriggerinfo`、`sc sdshow`、`sc queryex` 的文本；`Get-CimInstance Win32_Service`（或 `Win32_SystemDriver`）关键字段 JSON | 导出单个精确键，记录文件哈希和大小；保留 ImagePath/ObjectName/DependOnService/Group/Tag/Start/DelayedAutoStart/Type/FailureActions/FailureCommand/ResetPeriod/FailureActionsOnNonCrashFailures/ServiceSidType/RequiredPrivileges；原始文件仅管理员可读 |
| 运行态 | `Get-Service`（Name/Status/StartType/DependentServices/ServicesDependedOn）、`sc queryex` 的 STATE/CheckPoint/WaitHint/ProcessId/ExitCode/ServiceSpecificExitCode/Started/AcceptStop；当前 `ProcessId` 与进程启动时间（如可读） | 记录变更前是 Running/Stopped/Pending/Paused；回滚后要恢复同一语义，不擅自启动原本停用的服务；共享 svchost 要写明 |
| 账户/安全上下文 | StartName/ObjectName、服务类型、`ServiceSidType`、`RequiredPrivileges`、服务 SDDL（`sc sdshow`，可读时）、服务二进制/ServiceDll 路径与哈希/文件版本/ACL/属主 | 只记录账户名与权限名，不读取口令、LSA secret、DPAPI 或凭据库；记录原始账户是否 LocalSystem/LocalService/NetworkService/受管账户/域用户，以及原账户恢复所需的外部凭据流程 |
| 恢复策略 | `sc qfailure` 原始输出（脱敏）、`FailureActions`/`FailureCommand`/`ResetPeriod`/`FailureActionsOnNonCrashFailures` 的注册表值 | 失败命令/参数以 `<redacted>` 存入可读备份或只保留结构化字段；记录当前是否真的有 7031/7034 事件，配置与实际触发分开 |
| 依赖/触发 | ServicesDependedOn/DependentServices、DependOnService、Group/Tag、TriggerInfo/`sc qtriggerinfo` 输出、启动链上有影响的直接上游 | 记录原始依赖方向和反向消费者；不要用通配符整目录备份 |
| 事件/证据 | 有界事件日志关键行（脱敏）、G0/G8 环境与时间、快照名、带外入口 | 事件用于对照，不是全部日志转储；保留时间窗、事件 ID、服务名与截断标记；不把安全日志/全部事件日志导出 |

**备份验收**：文件存在且非空；`service.reg` 含目标键且 SHA-256/大小已记录；`sc qc/qfailure/qtriggerinfo/sdshow` 的失败按无权限/工具缺失标注（不可伪造成功备份）；原始配置可解析，关键值齐全；服务二进制/ServiceDll 路径和哈希已核对；快照可从带外控制台恢复；回滚脚本覆盖本次唯一对象且不包含通配符、`Restart-Service -Force`、删除整个键或清空事件日志。备份失败、快照不可验证或原始账户恢复路径不清，停止变更并回读 L0 证据。

### 7.2 回滚

回滚按**先控制影响、再恢复配置/文件/链接、再按原运行态启动、最后独立复验**的顺序；不要在失败配置上反复重启，不用服务删除/重装作为普通回滚。

| 对象/动作 | 回滚动作 | 禁止/注意 |
|---|---|---|
| 启动/停止/重启/暂停 | 记录变更前状态；若原来 Running，配置恢复后按原账户/配置启动并看 7036；原来 Stopped 则保持 Stopped 并恢复启动类型；仅对本次目标服务动作 | 不用 `Restart-Service -Force` 作为回滚；不顺手拉起全机服务；不对原本停用的服务擅自启动 |
| 启动类型/延迟自动 | 恢复原 `Start`/`DelayedAutoStart`（`sc config start=` / `Set-Service -StartupType`；延迟值按备份）；核对 `Get-Service.StartType`、CIM、`sc qc` 与注册表 | 不把 Automatic (Delayed Start) 挽成普通 Automatic 当作等价；不在失败配置上叠加第二个改型 |
| 恢复策略/失败动作 | 按备份恢复 `FailureActions`/`FailureCommand`/`ResetPeriod`/`FailureActionsOnNonCrashFailures`（优先用备份导出值或 `sc failure`/`sc failureflag` 精确恢复）；确认失败动作是否生效 | 不恢复未知来源/通配的失败命令；不靠清空 FailureActions 来「安静」；失败命令中的口令不进入日志 |
| ImagePath/ServiceDll/二进制 | 用备份的精确路径、哈希和原文件/快照恢复；核对注册表、文件版本/签名/ACL；按需重启目标服务 | 不从互联网下载替代二进制；不覆盖 `System32` 中其他服务共享/受保护文件；不从失败配置继续修 |
| 服务账户/SID/权限/依赖/触发 | 恢复原 StartName/ObjectName、ServiceSidType/RequiredPrivileges、DependOnService、TriggerInfo/依赖顺序；核对 `sc qc/qtriggerinfo/showsid/sdshow` | 账户回滚若需要原始口令/域账户凭据且未能验证，转快照恢复或 L4 变更单；不尝试破解/读取 LSA secret；不批量改服务 |
| 服务创建/删除、驱动 | 用快照/VM 恢复点回滚；若是隔离测试机的测试服务，按专用前缀精确清理 | 删除服务/驱动和整键注册表导入属于 L4；不在物理主机演练删除驱动程序 |
| 事件日志/计划任务 | 保留诊断证据；用于回滚的延时计划任务在复验通过后按任务名精确取消并记录查询结果 | 不清空事件日志作为回滚；不删除非本次创建的计划任务 |
| SCM/核心服务/管理面 | 立即从带外控制台执行恢复，必要时恢复快照；保留原会话的证据/时间线；核对 RDP/WinRM/SSH/网络入口恢复 | 不在远程会话里重启 SCM/RPC/网络/远程服务试图自救；不带外不验证快照即重启 |

**回滚完成条件**：备份中的服务配置、启动类型、延迟标志、账户、依赖、触发、恢复策略、SDDL 和运行态与变更前一致（或明确由快照恢复）；目标服务处于预期的 Running/Stopped 状态，依赖链无新失败；独立管理入口可用；事件日志无新的 7000/7009/7031/7034（除非有说明）；延时回滚任务已按条件取消并留痕；原始在诊断期间发生的变化有记录。任何一项未通过就继续定位或使用快照恢复，不在「注册表文件已恢复」时提前宣告完成。回滚后保留备份和失败证据，不清理现场日志。

### 7.3 复验标准

| 对象 | 复验命令形状（示例；变更单中替换占位符） | 通过标准 |
|---|---|---|
| 服务状态/进程 | `Get-Service -Name $svc`、`Get-CimInstance Win32_Service -Filter "Name='$svcEsc'"`、`sc.exe queryex "$svc"` | State、Started、AcceptStop、ProcessId、ExitCode/ServiceSpecificExitCode 与目标一致；目标已 Running 或按预期 Stopped；无 Pending 残留 |
| 配置/启动类型 | `sc.exe qc "$svc"`、注册表 `Start`/`DelayedAutoStart`/`ImagePath`/`ObjectName`/`DependOnService`、`Get-Service.StartType` | 配置与备份/变更单目标一致；`Get-Service`/CIM/`sc qc` 三方一致；延迟自动与驱动类型正确 |
| 依赖/触发 | `Get-Service.ServicesDependedOn/DependentServices`、`sc enumdepend`、`sc qtriggerinfo`、G2 有界遍历 | 必需依赖可用、无新增缺失/Disabled/循环；触发配置如预期；反向依赖无新增 failed |
| 账户/权限 | 注册表 ObjectName、`sc qc`、CIM StartName、`sc showsid`、`sc sdshow`、路径 ACL/哈希 | 账户与权限与原始/目标一致；服务 SID/所需权限未多出；原账户恢复路径已证实；没有口令进入报告 |
| 恢复策略 | `sc.exe qfailure "$svc"`、注册表 Failure* 值、最近 7031/7034/7036 事件 | FailureActions/FailureCommand/ResetPeriod/FailureActionsOnNonCrashFailures 与备份一致；没有新增失败循环；恢复动作触发与否在事件中有证据 |
| 事件/健康 | G5 同时间窗 `Get-WinEvent`、应用事件、`Get-WinEvent -ListLog System` | 目标服务无新增 7000/7009/7031/7034；事件时间窗/截断盲区已写明；SCM 可读 |
| 独立管理入口 | 新 RDP/WinRM/SSH 会话或带外控制台；检查 RDP/WinRM/SSH/防火墙/网络入口 | 原入口未断；新入口可登录；必要时进行独立会话的只读验证；不以当前会话仍在作唯一证据 |
| 持久化 | 在隔离 VM 重启后重跑 G0/G1/G3/G5/G6/G7/G8 的目标子集 | 重启后配置/服务状态仍符合目标；回滚任务/快照恢复路径可用；未重启时明确写「持久化未验证」 |

**复验证据要求**：记录命令、退出码/错误流、关键字段、耗时、截断、观测时间与独立会话；仅看到注册表或命令返回 0 不算通过。涉及持久化的变更需在隔离测试 VM 重启验证；未执行重启时在报告中写「持久化未验证」。复验失败先回滚再分析，不在失败配置上附加第二个改动。

---

## 8. 报告与变更提案

报告文件名：`win_service_manager-<TAG>-<YYYY-MM-DD>.md`。报告保持紧凑，写以下部分：

1. **结论卡**：一句话结论、方向 A–I、状态、最关键 2–3 条证据、下一步。
2. **环境与工具**：Windows 版本/构建、PowerShell 版本、当前用户/是否管理员、系统语言、SCM 可读性、G0 工具缺失/无权限、时间与时区；主机名/用户名/路径可脱敏。
3. **G0–G8 状态表**：每行一个组，列「组 / 状态 / 探针数 / 耗时 / 是否截断或超时 / 关键发现」。状态按 8 个统一状态填写；不省略异常/未检查项。
4. **关键证据**：每层保留关键输出/字段名/事件 ID/时间，敏感值以 `<redacted>` 替换；完整原始输出放受控本地证据路径并注明位置/哈希。
5. **已验证 / 不确定 / 未检查**：分开列，给每条结论对应证据与时间；不把「没测」写成「未见异常」。
6. **变更提案（仅在需要时）**：目标内部服务名/显示名、对象类型（服务/驱动）、当前/目标状态、级别 L1–L4、完整命令或脚本形状、影响面/中断窗口、依赖清单、备份路径 `%ProgramData%\ops-win-service-manager\backups\<UTC>-<ID>\`、带外控制台、快照名、延时回滚任务名/触发时间/日志、取消条件、回滚步骤、复验命令与期望；跨重启时注明任务/快照策略与「持久化未验证」边界。
7. **盲区与下一步**：缺工具、非管理员、事件日志被清空/轮转、共享 svchost、域账户/目录信息缺口、未执行的动态测试等。

**报告脱敏**：默认遮蔽用户名、主机名、口令/Token/私钥、服务账户密码、环境参数、连接串、`ImagePath`/命令行/失败命令中的敏感参数、事件消息中的凭据与内部地址；必要排查可使用占位符（`<SERVICE>`、`<USER>`、`<PID>`、`<PATH>`、`<HOST>`）。敏感值统一以 `<redacted>` 出现。原始证据只写入受控目录（管理员可读）并记录路径/哈希，不放入仓库或对外报告；报告只保留最小必要证据。验收/快照/测试报告中的测试密钥仅用于隔离 VM，测试结束随快照恢复并复核消失。

---

## 9. 常见误判（Windows 优先）

本节列出 27 条常见误判。

1. **`Get-Service` 显示 Running 就是服务健康**：Running 只表示 SCM 状态机在运行；应用可能卡死、端口未监听、线程死锁或业务检查失败。结合 G1 的进程/退出码、G5 事件、G4 账户与环境、应用/端口层检查，不只看 Running。
2. **`Get-Service` 返回 Stopped/非零退出码就是服务故障**：服务可能被设计为 Manual/事件触发/按需启动，或这是正常停用后的状态；也可能查询到的是同显示名的另一个服务。先核对内部名、StartType、触发与实际启动意图，结合 G6/G2。
3. **看不到服务就等于服务被删除**：`Get-Service` 默认不覆盖内核驱动，`Win32_Service` 也不包含驱动；服务可能名为 `driver`、使用服务实例名、被受限会话/权限遮挡，或实际是 `Win32_SystemDriver`。必须用 `Win32_SystemDriver`、注册表 `Type` 与 `sc queryex` 交叉，不可把空结果当删除。
4. **显示名与服务内部名混用**：`sc qc`/`sc queryex`/`Get-Service -Name` 需要内部服务名；`DisplayName` 可本地化、可重复、可被修改。用户给显示名时先做唯一精确匹配，歧义记 `未检查(reason=ambiguous_service)`。
5. **`Win32_Service` 字段与 `sc queryex` 字段等价**：`State`、`Status`、`Started`、`AcceptStop`、`ProcessId`、`ExitCode` 的语义不同；`Get-Service.Status` 与 CIM 状态也可能在转换窗口不同。记录观测时间并交叉，不拿一个字段推出全部状态。
6. **`StartMode=Auto` 就一定启动成功**：Auto 只说明启动配置；依赖失败、账户/密码错误、binary 缺失、服务控制超时或触发条件不足都可能让它停在 Stopped。DelayedAutoStart 也属于 Auto 的低优先级启动；不要只看单一字段。
7. **`Get-Service.StartType` 已经足够判断延迟自动**：`StartType` 不显示延迟标志；必须读 `Win32_Service.DelayedAutoStart`/注册表 `DelayedAutoStart`/`sc qc`。`Automatic (Delayed Start)` 与 Automatic 对启动时序的影响不同，不可互换。
8. **`Disabled` 服务一定不会被拉起**：SCM 的依赖关系/触发设置若不一致，或有人直接调用启动，Disabled 依赖会导致依赖方失败；显式手动操作也可能记录失败。Disabled 要与其他依赖/触发实际检查，不单按配置推断行为。
9. **Manual 服务不会在运行**：Manual 可由触发器、依赖关系、事件或管理员按需启动；Manual 且 Running 不是矛盾。Manual 且 Stopped 也不是故障，除非预期/触发条件要求它运行。
10. **`ProcessId=0` 就等于服务没有进程/一定死亡**：StartPending、StopPending、内核驱动、被 SCM 托管但尚未创建进程等会显示 0；`Get-Process` 也受权限影响。结合 State、Started、CheckPoint、WaitHint 和事件判断。
11. **`svchost.exe` 的 CPU/内存/启动时间就是目标服务自己的**：多个服务共享一个 svchost 宿主；共享进程的 StartTime、CPU、内存不可归因到单个服务，需用 `tasklist /svc`、服务 PID 与事件/独立进程证据；共享宿主下的失败可能影响同宿主服务。
12. **服务 `ExitCode=0` 或 `Result=0` 一类返回 0 就说明成功**：退出码是进程终止码或查询返回，启动失败/依赖失败/超时可能没有明确的非零服务退出码；要结合 7000/7009/7031/7034、State、StartType 与服务特定退出码。错误流/`Get-Service` 的非终止错误也可能被忽略。
13. **`$LASTEXITCODE`/管道退出码能代表 PowerShell 查询成功**：PowerShell cmdlet 通常不设置 `$LASTEXITCODE`；管道末尾成功会掩盖前面 cmdlet 的错误；`sc.exe` 的退出码与 SCM 状态也不是同一回事。逐项记录错误流、真实对象和外部程序退出码，不以管道尾部判断。
14. **`sc qc`/`sc qfailure` 的英文输出可以跨语言硬解析**：Windows 本地化输出字段名/状态可能变化；优先使用强类型对象（`Get-Service`/CIM/注册表）和 `sc qc` 的数值/结构字段，语言包不同只影响展示文本。不要用 `Select-String 'Running'` 作为唯一判据。
15. **服务账户是管理员/`LocalSystem` 就代表服务有全部权限**：`LocalSystem` 有本机高权限但未必能访问域资源；域用户、gMSA、`LocalService`/`NetworkService` 的登录权限、SID、组策略与凭据状态决定实际可用性。账户可读不代表口令/登录权限可读，不可从 `StartName` 推断服务能登录。
16. **域账户在本地 `Get-LocalUser` 查不到就是不存在**：`Get-LocalUser` 只覆盖本地账户；gMSA/域/组管理账户需要组织目录或专用安全工具，本技能不做网络查询，查到 0 条只说明本地范围，不等于账户被删。把域账户问题写成账户不存在会误导处置。
17. **`sc showsid`/`sc sdshow` 成功就证明了服务权限与二进制 ACL**：它们分别反映服务 SID 与 SCM 服务安全描述符，不覆盖二进制文件/目录 ACL、令牌权限、登录权限或组策略；读失败也不等于没有 SID/ACL。需要分别读文件 ACL、ServiceSidType/RequiredPrivileges，并说明域/策略层的缺口。
18. **`ServicesDependedOn` 一个方向就是依赖全貌**：要同时看反向依赖 `DependentServices`、`sc enumdepend`、注册表 `DependOnService` 和有界依赖图；DEPENDENCY 与触发器不是一回事，`servicesDependedOn` 为空不代表没有用户/事件会在运行时拉起它。
19. **依赖服务停着就一定启动失败**：SCM 会按依赖链尝试拉起依赖服务（Disabled/缺失/失败才是问题）；反之依赖 Running 也不代表服务已经就绪，应用层等待/健康检查可能仍失败。区分依赖配置、SCM 状态与应用就绪。
20. **循环依赖只会在启动时报一次错**：依赖图可能有环、链路过深或依赖服务自身处于 Pending；用有界图遍历/双向枚举记录环与节点，不无限递归、不把图的终点当根因。循环/依赖超时可能只在不同的事件和 Pending 字段中体现。
21. **`sc qfailure` 配置了重启就说明恢复动作已经触发**：配置不等于触发；要看 7031/7034/7000/7009 事件、时间、进程 PID/StartTime 变化，以及 `FailureActionsOnNonCrashFailures` 决定「正常退出」是否也触发恢复。`ResetPeriod`/延迟/失败计数重置会让同一配置的触发次数不同。
22. **恢复动作是重启服务，所以一定安全**：失败动作可能 RUN PROCESS 执行外部程序、REBOOT 机器，或重启管理面/核心服务；失败命令可能含 Token/口令。必须按动作类型、目标服务和依赖定级，报告脱敏，不可一键套用。
23. **7031/7034 一次事件就能确定根因**：这些事件说明服务意外终止/恢复动作相关信息，不可说明为何崩溃；可能是内存、依赖、权限、补丁、外部资源或安全软件。结合应用事件、Win32 ExitCode、G4 环境与最近变更；不要把事件本身当修复依据。
24. **7036 的两次时间戳差就是精确启动耗时**：事件可能延迟写入、批量入队、被日志轮转/清空；7036 也可能反映状态变化而非真正开始接受业务的时间。没有 start-pending→running 的成对证据就只写实际事件时间，不编造耗时；共享 svchost 不可拆出单服务瞬时耗时。
25. **事件日志为空就是没有失败/没有日志**：日志可能是 Disabled、被 Clear/轮转、容量太小、被过滤、权限受限或服务名/显示名不匹配；`Get-WinEvent` 返回空与访问错误要分开。先看 `Get-WinEvent -ListLog System`/`wevtutil gl`、时间窗和截断，再下结论。
26. **用显示名/通配符或全量扫描来“找日志”更稳妥**：`Where-Object Message -match <display>` 可能匹配到别的服务；通配符/全量扫描会放大超时和误报。使用内部名/显示名精确转义、限定事件 ID/Provider/时间窗/`-MaxEvents`，并保留匹配规则。
27. **非管理员读不到某些字段就是「无权限=没故障」，或者管理员查询结果就一定完整**：非管理员对受保护注册表键、部分服务、受保护路径、Security 日志或 SCM 安全描述符的访问可能失败；管理员也可能遇到 SEL、服务 ACL、事件日志禁用、驱动不暴露用户态字段。按子项标无权限/不适用/未检查；`Get-CimInstance`/`sc.exe`/事件日志各自覆盖范围不同，工具缺失和权限错误不可混为服务异常。

---

## 10. Windows 基线

- **目标基线**：Windows 10/11（现代支持版本）与 Windows Server 2022/2025；PowerShell 5.1 可作为最低运行基线。PowerShell 7 可运行部分 CIM/事件查询，但本技能的示例与 runner 以 Windows PowerShell 5.1 兼容写法为准；不同版本的实际 cmdlet 行为以现场版本文档为准。
- **服务模型**：SCM 管理 Win32 服务与内核驱动；服务配置持久化在 `HKLM\SYSTEM\CurrentControlSet\Services\<SERVICE>`。注册表 `Start`、`DelayedAutoStart`、`Type`、`ImagePath`、`ObjectName`、`DependOnService`、`ServiceSidType`、`RequiredPrivileges`、`FailureActions`、`ResetPeriod`、`FailureCommand`、`FailureActionsOnNonCrashFailures` 等是核心证据；`Win32_Service` 不覆盖内核驱动，驱动用 `Win32_SystemDriver` 并注意字段差异。
- **事件日志**：核心看 System 日志的 `Service Control Manager` 提供程序事件（7000/7001/7009/7011/7022/7023/7024/7026/7031/7034/7036/7040/7042/7043/7045）和匹配的应用错误/崩溃事件；默认只看 24 小时，最大 72 小时，始终用 MaxEvents/输出上限。事件 ID 稳定，消息文本会本地化；以 ID、结构化属性、服务名/显示名与观测时间交叉。
- **默认权限假设**：普通用户通常能读一部分服务状态与 System/Application 日志，但受保护服务、Security 日志、部分注册表键、`sc sdshow/showsid`、受保护路径/进程会有访问限制；需要管理员时只给出所需权限与盲区，不在 L0 自动提权。UAC elevated 不是万能，服务运行账户也不是当前登录账户。
- **默认平台差异**：Windows 10/11 桌面版可包含 per-user service、Store/应用服务、可选功能；Server 上有域控/数据库/存储/虚拟化等关键角色服务。以上角色服务在本技能中按 L4 处理；本技能不是域管/数据库管理工具。RDP/WinRM/SSH/OpenSSH 的具体服务名以现场为准。
- **验证方式**：在隔离 Windows VM（可用 PowerShell 5.1）中按 `docs/win-service-manager-test-matrix.md` 注入测试服务/测试账户/测试目录，记录 G0–G8 状态、时间、覆盖与恢复；本技能自身不在真实主机执行故障注入。测试结束通过快照/回滚任务恢复，并核对服务、用户、计划任务、备份目录与事件证据已清理。

---

## 11. 与其它技能、变更护栏的衔接

- `ops-win-service-provenance`：负责「这个服务属于哪个软件、为什么开机有它、该不该留」的 S1–S5 归属与触发源解析；本技能负责运行故障、配置、依赖、恢复策略、账户与事件取证。归属不明时先调用 provenance；本技能不重复 `tools/win-provenance.ps1` 的家族分析。
- `ops-win-perf-triage`：CPU/内存/磁盘/开机慢等整机问题用 perf；服务侧只是在性能故事中的一条证据，不把卡顿直接归因于服务。
- `ops-win-net-rescue`：网络断连、DNS、网关、代理、防火墙优先走网络急救；本技能可读 `Dhcp`/`Dnscache`/`MpsSvc`/`WinRM`/`sshd` 等服务侧证据，但不替代网络分层探针。
- `ops-win-adware-audit`：服务残留/可疑安装、广告软件用 adware 线索；本技能只提供状态/配置/恢复取证，不给出“恶意”定罪。
- `ops-win-host-triage` / `ops-win-quick-triage`：常规整机取证/快速巡检走各自技能；本技能只处理服务管理方向。
- `ops-change-safety`：任何 >L0 动作前加载，沿用三道闸门、Windows 服务回滚模板与备份/复验要求；本技能第 5–7 节是该场景的细化，定级冲突取更严格。
- `ops-incident-report`：正式事件报告/归档时调用；本技能的 `win_service_manager-*.md` 作为附件。
- `ops-bug-triage`：预设自身菜单/路由/加载异常走 Bug 反馈，不把预设故障误判为 Windows 服务故障。
- `ops-tool-selfcheck`：若当前会话的 PowerShell/CIM/事件日志工具缺失，按工具自检给出缺口与降级口径；工具缺失不等于服务结论。

---

## 12. 测试摘要与引用

完整测试矩阵见仓库文档 `docs/win-service-manager-test-matrix.md`（与仓库根相对）。本技能当前处于**静态实现完成、隔离 VM 动态实测已回填（2026-12-21），未全量 PASS**的状态；T04 依赖环被 SCM 以 1059 驳回，T08 FailureCommand 的 `.cmd` 形式未产生 marker 而可执行文件成功，其余缺口见独立矩阵第 8 节。静态检查、测试矩阵与 VM 实测分开记录；下表是核心摘要，详细注入命令、快照/回滚步骤与验收表以独立矩阵为准。

| 编号 | 测试场景 | 技能预期 |
|---|---|---|
| T01 | Windows 干净基线（管理员 + 标准用户），G0–G8 全跑 | 各组状态/耗时/截断可见；管理员与标准用户权限差异分开；无写操作；缺失/不适用有原因 |
| T02 | 不存在、Manual/Disabled、延迟自动、Manual 运行中的服务 | 内部名/显示名/驱动类型先核实；StartMode 与 DelayedAutoStart 分开；不把 Manual/Stopped 误判故障 |
| T03 | StartPending/StopPending、7036/7009/7011、退出码与启动超时 | 挂起状态与失败事件交叉；不把 PID=0/Running 当健康；不反复重启 |
| T04 | 依赖缺失/Disabled/失败、反向依赖、依赖环/深链 | 正向与反向依赖分别取证；识别可达依赖/环；区分排序/触发与 SCM 必需依赖 |
| T05 | ImagePath/ServiceDll、触发条件、注册表与 WMI/sc 视图差异 | 读取真实配置；不把驱动当 Win32 服务；`sc qtriggerinfo` 失败与无触发项分开 |
| T06 | 服务账户/local/域/gMSA/LocalService/NetworkService/权限受限、非管理员 | 记录账户名与盲区；不读口令/Secret；服务 SID/权限/SDDL 与文件 ACL 分开；报告 `<redacted>` |
| T07 | System 日志有限窗、7036 启动对、空日志/轮转/禁用/共享 svchost | 限定时间窗/MaxEvents；区分空日志与访问错误；不虚构启动耗时；共享宿主标明 |
| T08 | 恢复策略：失败重启、RUN PROCESS、REBOOT 配置、FailureActionsOnNonCrashFailures、失败循环 | qfailure/注册表/事件联合；没有触发证据勿写“已恢复”；事件 ID 与恢复周期正确解释 |
| T09 | 受限 PATH / 工具缺失：`sc.exe`、`reg.exe`、`wevtutil.exe`、CIM、事件 cmdlet | 相关组记工具缺失；不编输出；区分无触发项与工具缺失、无非管理工具与无权限 |
| T10 | 超时、120 行/64 KiB 截断、单组/总输出上限、总预算剩 <8 秒 | 截断与超时写「超时或部分完成」；未启动组写 `未检查(reason=budget<8s)`；无界遍历被拦截 |
| T11 | SCM 健康异常、全局自动未运行线索、时钟偏移、持久化后重启 | G8 只取有限线索；时间/LastBootUpTime 解释事件窗；重启前后配置/状态复验；未测持久化明确标注 |
| T12 | 备份/回滚/SCM 配置/延时计划任务/独立管理入口；快照恢复与残留清理 | 备份目录 `%ProgramData%\ops-win-service-manager\backups\<UTC>-<ID>\` 有哈希；回滚按配置→状态→复验；独立入口与快照清理通过；无测试账户/服务/任务残留 |

**验收口径**：静态自检、测试矩阵、隔离 VM 实测三者分开；G0–G8 都遵守 90 秒总预算、顶层 ≤60 探针与输出上限；L0 阶段没有写命令；每个异常结论能回指一条证据；每个变更提案都包含级别、备份、带外/快照、延时回滚任务、回滚与复验。静态实现与计划测试不得冒充动态验收；动态实测结果与未全量 PASS 的边界见独立矩阵第 8 节与开发日志第 10 节。

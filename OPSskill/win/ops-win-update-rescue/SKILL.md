---
name: ops-win-update-rescue
description: "Windows 更新急救（Windows 10/11 桌面版，PowerShell 5.1 基线）：按 G0–G8 做 L0 只读取证——更新历史与 KB、Windows Update 服务与进程、下载/安装错误码与时间线、WU 策略/代理/WSUS 线索、CBS/DISM 日志与组件健康、更新缓存元数据、待重启多源状态、BITS 与更新路径线索；总预算 90 秒、顶层探针 ≤60、输出截断、8 个统一状态与 <redacted> 脱敏。加载仅授权 L0；重置更新组件、清理缓存、修改策略、修复组件、卸载补丁、重启等按 L0–L4 定级并过三道闸门。仅在用户点名 Windows更新急救.skill / WindowsUpdateRescue.skill / ops-win-update-rescue，或明确遇到 Windows 更新失败、卡在检查/下载/安装、补丁后异常问题时加载正文。Windows Server 2022/2025 明确未覆盖，不作为本技能的承诺范围。"
---

# Windows 更新急救（ops-win-update-rescue）

## 这是什么

这是一份 **Windows 10/11 桌面更新故障的 L0 只读取证与分级修复分流技能**。它回答四个问题：更新卡在哪个阶段；有哪些可复核的更新历史、错误码、日志与组件证据；问题属于服务/进程、网络/代理/策略、组件存储/磁盘、待重启状态还是补丁后异常；下一步应当继续 L0 补证，还是提交带备份与回滚的 L1–L4 变更提案。

它不替代 `ops-win-host-triage` 的整机 14 维取证，不替代 `ops-win-net-rescue` 的网络分层诊断，不替代 `ops-win-service-manager` 的通用服务生命周期检查，也不替代 `ops-win-sysdisk-clean` 的磁盘占用清理。更新急救把“更新”当做一个跨服务、日志、KB、组件与重启状态的时间线问题；它只负责这条时间线和修复门禁，不把通用主机/磁盘/网络结论直接复制成更新根因。

- **加载即 L0**：只读查询、读取、统计、脱敏和有界解析；无需先问“可以开始吗”。但“只读”不等于授权修复。
- **结论先行**：第一段写方向、已验证证据与未验证项；命令、日志原文与长证据放后面。
- **不把“没查到”写成“正常”**：空日志、权限不足、工具缺失、超时、事件窗口过窄、日志轮转或组件状态只做缓存判断，都必须保持可见。
- **阶段与时间线一起看**：检查、下载、安装、待重启、安装后异常是不同阶段；单一错误码、单一 `Get-HotFix` 结果或单一服务 Running 都不足以定因。
- **只读阶段不改现场**：不停止/禁用更新服务，不改注册表/策略，不删缓存，不运行 `DISM /RestoreHealth`、`sfc /scannow`、`Get-WindowsUpdateLog` 或安装/卸载更新。
- **范围边界**：面向 Windows 10/11 桌面版；Windows Server 2022/2025 的更新栈不在覆盖范围。文本中出现 Server 功能时必须标 `未覆盖(reason=server_not_covered)`，不得把桌面结论外推到 Server。

交付报告命名：`win_update_rescue-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 用 `WIN` 或主机标签；建议 `<TAG>` 只写 `WIN`，不得把用户名当作标签）。格式见第 8 节。原始证据只落在管理员可读的受控证据目录，关键字段以 `<redacted>` 替换，不进入仓库、公开报告或聊天正文。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–I>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 更新服务/进程卡住** | `wuauserv`、`UsoSvc`、`TrustedInstaller`、BITS 或更新协调进程异常、停止、被禁用，或共享 svchost 导致归因困难 | G1 服务/进程；G2 错误码与事件；G5 组件；G8 交叉 | 区分服务异常、组件占用与启动阶段卡住；先补证据，不反复重启 |
| **B. 更新历史/KB 与错误码** | 某个 KB 下载或安装失败、历史里只有失败而没有成功、KB 被取代或需要先装前置补丁 | G2 更新历史/KB；G3 时间线；G5 包状态；G6 待重启 | 对照 KB、错误码、时间与阶段；不能只看 `Get-HotFix` 表 |
| **C. 下载/网络/代理/WSUS** | 检查或下载阶段停滞、代理或 WSUS 不可达、BITS 传输失败、DNS/证书/服务端点异常 | G1 BITS/服务；G2/G3 事件；G4 策略/代理；G7 路径线索 | 先做更新端路径只读取证；需要分层网络排查时交 `ops-win-net-rescue`，不重复扫描 |
| **D. 安装失败/回滚/文件与组件** | 安装到一定比例失败、回退、报组件存储或文件损坏线索，CBS/DISM 日志出现部署错误 | G2/G3 事件与 CBS 日志；G5 `DISM /CheckHealth`/包状态；G4 环境 | 区分安装器、组件存储、磁盘空间与权限；修复动作按 L3/L4 |
| **E. 组件存储/磁盘/权限** | 系统盘或 WinSxS 空间不足、组件存储需要读取或服务账户无权限，导致更新无法安装 | G5 空间/CheckHealth/包；G1 服务账户；G3 访问错误；G4 缓存元数据 | 检查是否容量/权限/组件问题；清理与修复走 L2–L3，快照与备份先行 |
| **F. 待重启/挂起状态** | 安装成功但需要重启、CBS/WU 多个来源的 RebootRequired 不一致、挂起文件重命名 | G6 多来源；G2 最近成功/失败；G3 事件；G8 时间 | 多来源分别记录；重启或强制重启属于 L4；不要反复重启求消失 |
| **G. 策略/管理/本地配置** | 组策略、WSUS、更新暂停、计量连接、代理配置、第三方更新管理器干扰 | G4 只读策略/代理/客户端键；G2/G3 时间线；G1 服务 | 区分策略存在、配置生效与服务器可达；修改策略按 L3 并保留旧值 |
| **H. 补丁后异常/应用或驱动** | 更新后蓝屏、应用崩溃、驱动不兼容、登录或网络异常，更新只是时间关联而非已证因果 | G2 最近 KB/时间；G3 Setup/System 事件；G6 重启；相应应用/驱动证据 | 用时间线关联并交给对应技能；卸载补丁按 L3/L4，不凭“刚更新过”直接卸载 |
| **I. 证据不足/未定因** | 权限受限、工具缺失、日志为空/轮转、预算耗尽、关键组未运行或证据互相矛盾 | 状态表出现无权限/工具缺失/超时或部分完成/未检查；交叉证据缺失 | 写 `不确定`、补证命令与盲区；不写“更新正常”或“组件坏了” |

**判定顺序**：G0 确认系统版本、权限与工具 → G1 看服务/进程 → G2 看历史/KB/错误码 → G3 对齐事件与日志时间线 → G4 看策略/代理 → G5 看组件与磁盘线索 → G6 看待重启多源 → G7 看更新路径与 BITS → G8 交叉汇总。任何一组缺失都要降低置信度；关键组为无权限、工具缺失、超时或部分完成、未检查时，结论只能是“不确定”或“部分完成”。

**“更新正常”的成立条件**：目标时间窗内的更新历史、事件、错误码、服务/进程、关键策略、组件线索与待重启状态都有实际输出并与预期一致；没有未解释的失败或缺失；若某项不适用，必须写出原因。`Windows Update` 界面显示“已是最新”或 `Get-HotFix` 有一串 KB，只是其中一条线索。

---

## 2. L0 纪律、8 个状态、预算与截断

### 2.1 统一状态（每个子项和每个组都要标）

| 状态 | 什么时候写 | 触发示例（Windows 更新） | 报告处理 |
|---|---|---|---|
| **正常** | 命令真实执行、结果完整，且输出与预期一致 | 目标时间窗内历史/事件完整，更新服务状态符合预期，无失败事件，待重启状态符合预期 | 附证据；不把单个 Running 或“已是最新”写成更新整体健康 |
| **异常** | 命令真实执行并证明故障 | 最近一次检查/下载/安装失败且错误码与目标一致；组件健康提示损坏；必需服务被禁用；日志显示确定失败 | 写证据、时间线、影响；不自动修复 |
| **不确定** | 命令执行了，但结果有歧义、互相矛盾，或只能证明“未发现” | 历史显示成功但事件有失败；日志为空且可能被轮转/清空；KB 缺失但可能被取代；共享 `svchost` 未能归因 | 写补证动作与盲区；不可与“异常”或“正常”混同 |
| **未检查** | 因预算不足、剩余少于 8 秒、前置条件缺失或探针达到上限而没有运行 | 90 秒总预算耗尽；没有明确的错误码但需要进一步查日志；剩余 7 秒时跳过 G7/G8 | 写 `未检查(reason=budget<8s)`、`未检查(reason=probe-cap)`、`未检查(reason=prerequisite_failed)` 等；保留占位 |
| **无权限** | 因访问控制、UAC、非管理员、注册表/日志/组件 API 权限受限而失败 | 非管理员读策略/注册表/事件日志受限；`dism.exe` 需要管理员；目录/服务 API 返回访问拒绝 | 标明所需权限与受影响字段；不自动提权，不把权限错误写成空结果 |
| **不适用** | 目标对象/该版本没有此功能、未配置或明确未启用 | 没有 WSUS 策略；没有 `PendingFileRenameOperations` 值；没有更新相关计划任务；不是桌面版导致 Server 专属栈不适用 | 写 `不适用(reason=no_wsus_policy)` 等；可选子项不适用不拉低正常结论；Server 范围写未覆盖 |
| **工具缺失** | 所需命令、模块或提供程序不在 PATH/会话 | `dism.exe`、`sc.exe`、`reg.exe`、`Get-WinEvent`、`Get-WindowsPackage`、`Get-BitsTransfer` 不可用；PowerShell 约束模式阻断 CIM | 写缺失项、替代路径与盲区；复用 `ops-tool-selfcheck` 的平台工具快照结论 |
| **超时或部分完成** | 任一命令超时、组超时、输出被截断，或只完成组内部分查询 | 单条命令超过组时限；事件结果被限制为 30 条；日志尾部被截到 500 行/256 KiB；最终报告截断 | 标明截断点/超时点；后续组按剩余预算决定继续；结论写部分完成 |

判定规则：

- **先判“是否存在/是否适用”，再判故障**：没有 WSUS 策略、没有待重启键、没有更新历史，可能是“未配置/不适用”，不是“正常”；已配置但读不到才是“无权限”或“工具缺失”。
- **组状态由子项按优先级汇总**：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常**；`不适用` 只在“全部关键子项均不适用且确有理由”时作为组状态，否则留在明细里。组级退出码、管道 `$LASTEXITCODE` 或某个字段的值不得单独作为组结论。
- **PowerShell 错误语义不同**：`Get-Service`、`Get-CimInstance`、`Get-WinEvent` 的非终止错误可能不抛异常；外部程序（`dism.exe`、`sc.exe`、`reg.exe`）的退出码才有意义。统一 runner 记录真实输出、错误流、`$LASTEXITCODE`、耗时、超时与截断；`-ErrorAction SilentlyContinue` 不得用来掩盖未找到或权限错误。退出码 0、空输出、截断输出、错误流都分别判定。
- **时间统一**：事件、日志与报告使用可比较的时间；报告注明时区和采集时刻。`LastBootUpTime`、事件记录时间与手工操作时间要换算到同一时间基准，不把 UTC/本地时间混用后直接排序。
- **只读边界**：只做查询、读取、统计、有界解析、脱敏和报告/受控证据保存。默认不执行 `Start-Service`、`Stop-Service`、`Restart-Service`、`Set-Service`、`sc config/stop/start`、`reg add/import/delete`、`Set-ItemProperty`、`Remove-Item`、`Restart-Computer`、`DISM /RestoreHealth`、`sfc /scannow`、`Get-WindowsUpdateLog`、`wusa /uninstall`、`usoclient StartScan`、`Get-WindowsUpdate -Install`、`wuauclt /updatenow` 或任何更新安装/卸载命令。需要这些动作时进入第 5–7 节的 L1–L4 变更流程。
- **只读白名单的边界**：`Get-ItemProperty`、`Get-WinEvent -MaxEvents N`、`Get-Content -Tail N`、`Get-CimInstance`、`Get-HotFix`、`Get-WindowsPackage -Online`、`Dism.exe /Online /Cleanup-Image /CheckHealth` 等只读查询在白名单内；`DISM /ScanHealth` 会写日志且耗时，按 L1 受控取证处理；`DISM /RestoreHealth` 和 `sfc /scannow` 属于修复动作（L3）。`Get-WindowsUpdateLog` 会生成日志文件，不作为 L0 探针。
- **不读敏感明文**：代理凭据、WSUS/更新服务器内部 URL、用户主目录路径、产品/激活标识、凭据、Token、私钥、更新服务器认证信息，以及事件/日志中的认证参数统一用 `<redacted>`。保留 KB 编号、错误码/HRESULT、事件 ID、时间、服务名、版本号、构建号、策略名等判断必需的最小信息。原始日志不得进入聊天正文或仓库。
- **单机与有界**：只查本机，不使用 `-ComputerName`/远程 WinRM/Invoke-Command 扩展范围；不扫描网段、不主动探测外部更新端点、不打开无界日志、不递归全盘。G7 只收集已有本地配置/BITS 线索，需要网络故障分层时交 `ops-win-net-rescue`。
- **原始证据**：如确需保存原始输出，落在管理员可读的受控目录 `%ProgramData%\ops-win-update-rescue\evidence\<UTC>-<ID>\`，记录哈希与创建时刻；报告只放最小必要证据。备份目录是另一个受控目录（第 7 节），二者不混用。

### 2.2 预算、截断与输入窗口

| 范围 | 上限 | 到达上限时 |
|---|---|---|
| 整轮 L0 | **90 秒**；顶层探针 **≤ 60 条** | 剩余不足 8 秒停止启动新组；未跑组/子项写 `未检查` |
| G0 | 5 秒 / 5 探针 | 记超时或部分完成；保留已采集的环境信息 |
| G1 | 10 秒 / 8 探针 | 保留已取得服务/进程输出，截断处标 `超时或部分完成` |
| G2 | 10 秒 / 8 探针 | 历史/KB 查询保留有界结果，不扩大事件窗口 |
| G3 | 15 秒 / 10 探针 | 事件/CBS/DISM 日志只保留尾部与关键字段，不打开无界日志 |
| G4 | 8 秒 / 6 探针 | 策略/缓存/代理只做指定键和有界元数据 |
| G5 | 15 秒 / 8 探针 | 组件/包/空间只做目标页与有界查询，不转为修复 |
| G6 | 8 秒 / 5 探针 | 待重启多源分别保留是否可读与结果 |
| G7 | 10 秒 / 6 探针 | BITS/路径/代理线索只读，不主动扫描或探测 |
| G8 | 9 秒 / 4 探针 | 只做汇总与交叉验证，不新开无界查询 |

- 以上顶层探针合计 **60 条**，硬上限 60。一次统一 runner 调用/外包超时查询计为一个顶层探针；循环和管道只能处理有限对象，不得用通配符或无界递归扩大范围。
- **输出上限**：单命令 stdout **64 KiB 或 120 行**（先到即截断），stderr **16 KiB 或 40 行**，单组原样输出 **256 KiB**，原始证据总量 **1 MiB**，最终报告 **32 KiB 或 300 行**。触发任一上限即标记截断、超时或部分完成，并保留头部/尾部和关键行索引。
- **默认时间窗口 14 天**，允许按问题扩展到 **30 天**；扩展必须写进报告。事件每条查询最多 **30 条**；CBS/DISM 日志只读尾部 **500 行或 256 KiB**。不要打开无界日志或拉取全历史更新记录。
- **剩余 8 秒规则**：总预算剩不足 8 秒时停止启动新组；已启动组只做收尾并标截断/部分完成。达到 60 个顶层探针后不再追加，后续组写 `未检查(reason=budget<8s)` 或 `未检查(reason=probe-cap)`。
- **runner**：每条查询带墙钟超时，统一记录组、探针数、命令、退出码（适用时）、错误流、stdout/stderr 截断、耗时、是否超时。示例命令是默认形状；对象类型不匹配时跳过并记录 `不适用`。
- **不重复刷查询求答案**：同一子项短时间两次结果不一致时，记录时间并标 `不确定`，不在循环中重试；更新状态可能仍在变化。

---

## 3. G0–G8 只读取证组

**通用输入**：症状（检查/下载/安装/待重启/补丁后异常）、可选 KB、错误码/HRESULT、时间窗（默认 14 天，最大 30 天）。没有错误码也应先运行 G0/G1/G2/G3；不要因缺少参数虚构对象。

### G0 系统、权限、工具与范围（5 秒 / 5 探针）

```powershell
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
$os | Select-Object Caption, Version, BuildNumber, LastBootUpTime
# 管理员/标准用户、当前时间与工具可用性
whoami /groups | Select-String 'S-1-5-32-544'
Get-Date -Format o
Get-Command Get-HotFix, Get-CimInstance, Get-WinEvent, dism.exe, sc.exe, reg.exe, Get-WindowsPackage, Get-BitsTransfer -ErrorAction SilentlyContinue |
  Select-Object Name, CommandType, Source
```

- 记录 OS 版本、Build、PowerShell 版本、管理员/标准用户、工具存在性、时区/当前时间与输入的错误码/KB。
- **范围先判**：Windows 10/11 桌面继续；Windows Server 2022/2025 标 `未覆盖(reason=server_not_covered)`，不宣称 Server 支持。若在一个被标注为 Server 的主机上取证，明确说明“与桌面版更新栈不完全一致”。
- 无管理员权限仍可运行只读查询；把受限字段标 `无权限`，不自动提权。
- 工具缺失时记录具体命令/模块，用现有 PowerShell 原语做安全替代，并在报告保留盲区。

### G1 更新服务、共享宿主与进程（10 秒 / 8 探针）

```powershell
$svcNames = 'wuauserv','UsoSvc','TrustedInstaller','BITS','DoSvc','WinHttpAutoProxySvc','WaaSMedicSvc'
Get-Service -Name $svcNames -ErrorAction SilentlyContinue |
  Select-Object Name, DisplayName, Status, StartType
Get-CimInstance Win32_Service -Filter "Name='wuauserv' OR Name='UsoSvc' OR Name='TrustedInstaller' OR Name='BITS' OR Name='DoSvc' OR Name='WinHttpAutoProxySvc' OR Name='WaaSMedicSvc'" -ErrorAction SilentlyContinue |
  Select-Object Name, DisplayName, State, StartMode, DelayedAutoStart, StartName, ProcessId, ExitCode
foreach ($n in $svcNames) { sc.exe queryex $n 2>$null }
Get-Process -Name TiWorker, MoUsoCoreWorker, TrustedInstaller, usocoreworker, wuauclt, UsoClient, DoSvc, BITS -ErrorAction SilentlyContinue |
  Select-Object Name, Id, StartTime, CPU, WorkingSet64
```

- 记录每个服务的 Running/Stopped/StartPending/StopPending/Paused、StartType、账户、退出码与 PID；`Get-Service`、CIM、`sc queryex` 三者字段语义不同，分开写来源。
- 更新相关进程可以是共享 `svchost`（例如某些服务被托管或版本差异）；新进程名/服务名以本机 `Get-Process`、事件与版本为准。不要把 PID 0 或共享宿主直接归因给某个更新阶段。
- 只查询上述有界名单；不以通配符遍历全部服务或全部进程。发现额外更新相关线索时写入 G8 候选，不偷偷扩大该组预算。
- `TrustedInstaller`/`TiWorker` 休眠或不存在不自动等于故障；结合 G2/G3/G5 的时间和活动更新状态判断。

### G2 更新历史、KB、错误码与阶段（10 秒 / 8 探针）

```powershell
$since = (Get-Date).AddDays(-14)
Get-HotFix -ErrorAction Continue |
  Sort-Object InstalledOn -Descending | Select-Object -First 20 HotFixID, InstalledOn, Description
Get-CimInstance Win32_QuickFixEngineering -ErrorAction SilentlyContinue |
  Sort-Object InstalledOn -Descending | Select-Object -First 20 HotFixID, InstalledOn
# 例：更新客户端事件；-MaxEvents 与时间窗必须同时存在；空结果须单独解释
try {
  Get-WinEvent -FilterHashtable @{
    LogName = 'Microsoft-Windows-WindowsUpdateClient/Operational'
    StartTime = $since
  } -MaxEvents 30 -ErrorAction Stop |
    Select-Object TimeCreated, Id, LevelDisplayName, @{n='Message';e={$_.Message}}
} catch {
  [pscustomobject]@{ Status = 'no-events-or-access'; Error = $_.Exception.Message }
}
```

- 从结果提取：KB、安装/下载/检查时间、事件 ID、阶段（检查/下载/安装/回滚/成功/失败）、错误码或 HRESULT、是否需要重启。历史为空、日志提供程序缺失、权限受限分别记录。
- `Get-HotFix` 只覆盖 Windows 安装器识别的补丁；看不到某个 KB并不等于“未安装”或“安装失败”——可能被累积更新/取代或由其他补丁包含。G5 的包状态和 G3 的时间线用于交叉。
- 错误码是线索不是定因：同一 `0x8024…`、`0x800f…`、`0x8007…` 可能出现在不同阶段。保留原始错误码与消息摘要，不把错误码单独翻译成根因。
- 事件 ID 写法与可用性随版本/日志清空情况变化；以本机实际日志校准。不要凭某博客的固定 ID 猜结论。
- 历史/事件查询默认每条最多 30 条；需要扩大时间窗到 30 天时写明，仍保持 `-MaxEvents`。

### G3 日志与时间线（15 秒 / 10 探针）

- 有界事件查询：WindowsUpdateClient 操作日志、`System` 日志中的相关提供程序、`Setup` 日志（以本机实际存在的日志和提供程序为准），统一加 `StartTime` 与 `-MaxEvents 30`。
- 读取 `C:\Windows\Logs\CBS\CBS.log`、`C:\Windows\Logs\DISM\dism.log`（存在时）的**尾部**，最多 500 行或 256 KiB；仅扫描更新相关关键字（例如 `error`、`fail`、`corrupt`、`reboot`、`CBS`、`DISM`、`0x`、KB 号），不把整份日志拉入报告。
- 若存在 `C:\Windows\WindowsUpdate.log` 只做有界尾部读取；现代 Windows 可能不生成该文件，**缺失不等于没有更新活动**。
- `Get-WindowsUpdateLog` 会写文件，不能作为 G0–G8 的 L0 探针；必须导出 ETL 时走 L1 受控证据流程（见第 5、7 节）。
- 统一时间线：把事件、CBS/DISM 日志、更新历史、服务/进程出现时间和用户操作时间对齐到同一时区；标出日志被清空/轮转/权限受限与截断点。
- 不要用无界 `Get-Content`、`Select-String` 递归整盘或 `wevtutil qe ... /f:xml` 全量导出。任何读数都受输出上限约束。

### G4 策略、缓存与代理线索（8 秒 / 6 探针）

```powershell
$regPaths = @(
  'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate',
  'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU',
  'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate',
  'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update',
  'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
)
foreach ($p in $regPaths) {
  if (Test-Path $p) { Get-ItemProperty -Path $p -ErrorAction Continue |
    Select-Object * -ExcludeProperty PSPath,PSParentPath,PSChildName,PSDrive,PSProvider }
}
```

- 重点值：`NoAutoUpdate`、`NoAutoUpdate`/`AUOptions`、`UseWUServer`、`WUServer`、`WUStatusServer`、更新暂停键、计量连接线索、`ProxyEnable`、`ProxyServer`、`AutoConfigURL`。WSUS/更新服务器 URL、代理地址中的认证信息、用户路径、令牌等统一以 `<redacted>` 输出；只保留“是否配置、是否为内部地址类型、策略名、布尔值和必要端口”等结论。
- 缓存元数据只做顶层与限额：`C:\Windows\SoftwareDistribution\Download`、`C:\Windows\System32\catroot2` 的存在性、顶层条目数、总大小和修改时间（不递归整盘；单个文件超过上限时只记元数据）。缓存大不自动等于故障，也不自动等于可清除。
- 只读注册表；**不要**在此组执行 `reg add`、`Set-ItemProperty`、`Remove-ItemProperty` 或删除缓存。更改策略/暂停设置属于 L3。
- 区分“策略不存在”与“策略存在但服务器不可达”“本地客户端历史冲突”；WSUS/代理 URL 探活不是本组默认动作。

### G5 更新组件、包与磁盘线索（15 秒 / 8 探针）

```powershell
# 只读缓存判断；不执行 /RestoreHealth、/StartComponentCleanup 或 sfc
& dism.exe /Online /Cleanup-Image /CheckHealth
$free = Get-PSDrive -Name C -ErrorAction SilentlyContinue | Select-Object Used, Free
# 只查非 Installed 状态，最多 20 条；PS 5.1 兼容
Get-WindowsPackage -Online -ErrorAction Continue |
  Where-Object { $_.PackageState -ne 'Installed' } |
  Select-Object -First 20 PackageName, PackageState, ReleaseType, InstallTime
```

- `DISM /Online /Cleanup-Image /CheckHealth` 只返回组件存储缓存健康判断，不能单独证明组件存储完整；`/ScanHealth` 会耗时并写日志，按 L1 受控取证处理；`/RestoreHealth` 与 `sfc /scannow` 属于 L3 修复，**不在 G5 L0 执行**。
- `Get-WindowsPackage` 只保留非 `Installed` 状态的有界结果，以及必要的时间/名称；不列出全部包。
- 记录 C: 可用空间、WinSxS 元数据（如安全、只读且不递归巨大目录）；不要用 `Get-ChildItem -Recurse` 扫全系统。
- 可选功能/组件只查明确目标、最多有限条。若工具/语言导致命令没有对应参数，记 `不适用` 或 `工具缺失`；不把报错文本猜成组件故障。

### G6 待重启与挂起状态（8 秒 / 5 探针）

```powershell
$pendingPaths = @(
  'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending',
  'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootRequired',
  'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
)
foreach ($p in $pendingPaths) { [pscustomobject]@{ Path=$p; Exists=Test-Path $p } }
(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction SilentlyContinue).PendingFileRenameOperations |
  Select-Object -First 10
Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue | Select-Object LastBootUpTime
Get-ScheduledTask -TaskPath '\Microsoft\Windows\WindowsUpdate\*' -ErrorAction SilentlyContinue |
  Select-Object TaskName, State
```

- 待重启来源分别报告：CBS `RebootPending`/`RebootRequired`、WU `Auto Update\RebootRequired`、`PendingFileRenameOperations`、更新历史/事件中的重启阶段。**某一个键不存在不能推出“无待重启”**。
- `PendingFileRenameOperations` 只取前 10 项，路径和用户目录脱敏；`PendingFileRenameOperations` 为空可能是 `不适用(reason=no_pending_rename)`。
- 计划任务只读 `\Microsoft\Windows\WindowsUpdate\*`；不要改 `State`、不启动或禁用任务。
- 记录 `LastBootUpTime` 并换算时区；与其他待重启来源的时间关系要写清楚。重启/强制重启属于 L4，不能因为“想清掉挂起”就默认执行。

### G7 更新路径、BITS 与边界线索（10 秒 / 6 探针）

- `Get-NetConnectionProfile`、`Get-DnsClientServerAddress`、`netsh winhttp show proxy`、Internet Settings 的只读值：只取更新/下载路径所需线索；URL 与身份信息脱敏。
- `Get-BitsTransfer -AllUsers -ErrorAction SilentlyContinue | Select-Object -First 20`（或本机等价 BITS 查询）：只看状态、所有者、作业名/类型等最小字段；不接管、取消或完成作业。
- 查看更新服务、`WinHttpAutoProxySvc` 与 BITS 线索，不重复做完整端口扫描、网段探测或外部主动连接；`Test-NetConnection` 仅可作为已有的最小连通性复核，默认不扫描端口。
- 需要 DNS/代理/路由/证书的分层排查时，把已取得 G4/G7 片段交给 `ops-win-net-rescue`；本技能不重复深度网络扫描，也不把网络不可达自动判成更新组件故障。
- 更新端点、WSUS/代理 URL 不得在报告正文原样出现；用“内部 URL 已配置/不可达/未验证”等脱敏叙述并保留判断依据。

### G8 交叉验证与汇总（9 秒 / 4 探针）

用一张小表把以下线索对齐：

| 维度 | 来源 | 要看什么 |
|---|---|---|
| 时间线 | G2 历史/事件、G3 日志 | 最后成功/失败 KB 与阶段；错误发生前后服务/策略/重启变化 |
| 更新对象 | G2 KB、G5 包状态 | KB 是否存在、被取代、非 Installed 状态、回滚记录 |
| 运行态 | G1 服务/进程 | 服务状态/启动类型/账户/退出码；共享宿主；活动安装器 |
| 组件/空间 | G5 | CheckHealth 线索、非 Installed 包、C: 空间、WinSxS 线索 |
| 配置 | G4 | 策略、WSUS/代理、暂停/计量连接、更新客户端键 |
| 待重启 | G6 | CBS/WU/文件重命名/LastBootUpTime 多源 |
| 路径 | G7 | 网络配置、BITS 状态、已有连通性线索 |
| 权限/工具 | G0/G 各组的错误 | 无权限、工具缺失、超时、截断、日志为空 |

- 输出方向（A–I）、每组状态、已验证/不确定/未检查项、风险 L0–L4 与建议下一步。
- G8 不新增无界采集；只处理前面组已有的有限结果。未取的组写 `未检查` 并说明原因；关键组无权限/工具缺失时不能给出“正常”结论。
- 若出现多个互相冲突的源头（例如历史成功但事件失败、WU 要求重启而普通键不存在），写 `不确定` 并列出补证命令/所需权限。

---

## 4. 判定与交叉验证

### 4.1 阶段判定

| 阶段 | 典型证据 | 需要排除的误读 |
|---|---|---|
| 检查 | 更新历史/客户端事件、`wuauserv`/`UsoSvc`/代理/WSUS 线索 | 单凭“点了检查无反应”不能判断组件损坏 |
| 下载 | BITS 作业、客户端事件、SoftwareDistribution 元数据、代理/端点线索 | 缓存大或 BITS 无作业不自动等于下载失败 |
| 安装 | WindowsUpdateClient/CBS/DISM 日志、TrustedInstaller/TiWorker 活动、包非 Installed 状态 | 安装器 Running 不等于安装成功；退出码/事件按实际解析 |
| 待重启 | CBS/WU/PendingFileRenameOperations/事件多源 | 单键缺失不等于无挂起；反复重启不是低风险清理 |
| 安装后异常 | KB 时间线、Setup/System/应用事件、重启记录 | 时间关联不等同因果；不凭“刚更新过”直接卸载补丁 |

### 4.2 错误码与方向（线索表，不是结论表）

| 线索 | 优先方向 | 必须补的交叉证据 |
|---|---|---|
| `0x8024…` 系列 | 下载/网络/代理/WSUS/BITS/时间 | G2 阶段、G3 事件、G4 策略/代理、G7 BITS |
| `0x800f…` 系列 | 组件存储/CBS/DISM/安装 | G3 CBS/DISM 尾部、G5 CheckHealth/包、磁盘空间 |
| `0x80070070` 或空间类错误 | 磁盘空间/更新文件占用 | G5 卷可用空间、缓存元数据、事件时间线 |
| `0x80070422` 或服务禁用线索 | WU 相关服务/策略 | G1 服务/启动类型、G4 策略、G2 事件 |
| `0x8024402C`、代理/证书线索 | 代理/WSUS/网络 | G4 代理/策略、G7 路径、net-rescue 结论 |
| `0x80070570`/文件损坏线索 | 文件/组件存储 | G3 CBS/DISM、G5 CheckHealth、磁盘证据 |
| `0x800F0922` 等空间/系统保留线索 | 系统保留分区/磁盘/组件 | G5 空间、G3 部署日志、G2 时间线 |

- 同一错误码可能出现在不同阶段；表中只表示“优先检查方向”，报告必须写“线索 + 已证实的交叉证据”，不能把错误码单独等同根因。
- 错误码、HRESULT、事件 ID 按原始值保留（十进制/十六进制注明），必要时加来源与时间。不能根据单一错误码给出具体修复动作。
- 系统事件 ID、更新客户端事件 ID 与日志位置随 Windows 版本和更新栈变化；G0 应检测日志/提供程序是否存在，G3 按本机实际日志校准。

### 4.3 状态判断的边界

- **异常**：至少一条真实执行结果直接证明目标更新失败或组件/服务异常，并与时间线/KB/阶段相符。
- **不确定**：证据相互矛盾、关键组不可读、只有“未发现”、日志为空且可能被清空/轮转、KB 可能被取代。
- **正常**：所有关键组都有真实输出并与预期一致，且没有未解释失败；不要求所有可选子项都适用。
- **未检查**：预算、工具、权限或前置条件阻止运行；写原因与补证命令。
- **不适用**：对象没有该配置/属性（例如没有 WSUS 策略、没有计划任务）；不要写成正常，也不把它计入失败。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

### 5.1 分级表

| 级别 | 更新急救中的典型动作 | 要求 |
|---|---|---|
| **L0** | G0–G8 查询、有限日志/事件读取、`DISM /CheckHealth`、包/空间/组件状态读取、策略与缓存元数据读取、证据脱敏、报告生成 | 只读白名单；默认授权；不改服务/策略/缓存/组件，不执行修复，不启动更新检查 |
| **L1** | 在隔离测试 VM 中受控导出原始证据（例如 `Get-WindowsUpdateLog` 到测试证据目录）、耗时型只读扫描（`DISM /ScanHealth`） | 仍加载 `ops-change-safety`；确认路径/对象、记录文件名与清理计划；非测试主机的默认不执行 |
| **L2** | 普通、有限、可回退的单对象修复：确认无活动安装/无待重启后停止或重启单个更新辅助服务；清理已确认无待安装内容的单个下载缓存条目（有清单与备份）；重试单次更新检查（如使用受控命令） | 变更单、精确对象、备份/恢复路径、独立复验；活动更新/待重启/管理面服务时升级为 L3/L4 |
| **L3** | 重置更新组件（SoftwareDistribution/Catroot2 精确处理、重注册 WU 组件/服务权限）；修改 WU 策略/注册表/代理/WSUS；卸载非安全特征的具体补丁；`DISM /RestoreHealth`、`sfc /scannow`；大量缓存清理；重新配置更新辅助服务（非管理面） | 先快照/备份；变更单 + 三道闸门 + 人工最终授权；失败即停；按第 7 节回滚 |
| **L4** | 重启/强制重启；卸载安全/累积更新或可能影响启动链的补丁；关闭/长期禁用 Windows Update 或削弱安全基线；修改 Boot/启动配置/系统驱动；批量/通配符或删除组件存储；无已验证快照、无带外控制台的远程重启/修复；影响生产可用性/安全性的动作 | 带外控制台 + 已验证快照 + 延时回滚任务；用户复述目标与风险，按现场制度双确认；不得用“看看”或一次口头同意代替 |

- 本表与 `ops-change-safety` 冲突时取**更严格级别**。管理员权限/UAC 通过不替代三道闸门；测试机也需要记录风险与恢复点。
- 更新修复默认假设会改变系统文件、组件存储、待重启状态和启动结果；不在没有备份/恢复入口时执行 L3–L4。
- 高风险动作禁止包装成“只读检查”。以下命令不进入 L0：`DISM /RestoreHealth`、`DISM /ScanHealth`（见 L1）、`sfc /scannow`、`Get-WindowsUpdateLog`、`Remove-Item SoftwareDistribution\...`、`reg add`/`Set-ItemProperty`、`net stop wuauserv`/`sc config`、`usoclient StartScan`、`Get-WindowsUpdate -Install`、`wuauclt /updatenow`、`wusa /uninstall`、`Restart-Computer`、`Stop-Computer`。

### 5.2 三道闸门（所有 L1–L4 动作）

1. **核对校验**：核对当前真实更新服务/进程、历史与事件、策略/注册表、KB、组件健康、待重启状态和磁盘空间；再核对计划动作的目标、当前值、目标值、影响面、依赖与回滚入口。禁止按记忆或猜测修改。
2. **危险操作确认**：写出完整变更单（目标、当前/目标状态、级别、依据、影响、维护窗口、备份路径/哈希、快照、延时回滚任务、复验标准）；高危动作先向用户解释影响与失败后果。
3. **人工最后授权**：停下并等待用户明确授权本次精确对象与动作；授权只覆盖本次动作，L4 需用户复述目标与风险并遵守现场双人确认制度。只读查询不等于修复授权。

### 5.3 高危确认与保护

- 远程/管理面场景必须准备带外控制台、可验证快照/恢复点与独立于当前会话的延时回滚任务；没有这些条件时，L3–L4 只输出提案。
- 回滚任务应使用 SYSTEM 或受控管理员身份运行、ACL 限管理员/SYSTEM、任务定义与日志可审计、支持取消；任务应在主操作前完成注册和试运行记录。
- 一次只处理一个对象/一个补丁/一个策略；失败即停，不叠加第二个修复。不得用 `Restart-Computer -Force`、`wusa /uninstall /force`、反复重启或批量重置“修一下”代替根因处理。
- 禁止把关闭 Windows Update、永久禁用更新服务、删除整个组件目录当作默认修复；这些动作按 L4 评估，并且需要明确的安全/运维负责人授权。
- 卸载安全/累积更新、修改启动配置、修改 Boot/System 驱动或可能影响启动链的操作属于 L4；仅在验证快照/带外/可恢复后的维护窗口执行。
- 任何重启前都要确认待重启来源、当前活动安装、远程入口与恢复计划；测试 VM 优先使用快照恢复而非在线硬重启。

---

## 6. 远程/管理面保护与变更顺序

1. **先建立恢复面**：确认带外控制台可用；创建/验证 VM 快照或系统恢复点；记录快照名、创建时间、验证方式（测试机使用独立快照，命名包含 `pre-win-update-rescue`）。
2. **保留旧入口**：不在当前会话中重启/停止自己依赖的传输、防火墙、RDP/SSH、网络配置或服务；保留本地控制台/带外会话；不在远程会话中执行没有回滚的单向操作。
3. **完成 L0 证据**：先跑 G0–G8（或按预算能运行的组），记录现状、待重启、活动更新和服务状态。没有基线不开始修复。
4. **编写变更单并备份**：按第 7 节目录保存服务/策略/注册表/组件元数据/运行态和恢复点信息；计算关键文件哈希，记录原件路径；备份失败即停止。
5. **注册延时回滚**：在主操作前确认回滚脚本、任务定义、触发时间、取消条件和日志位置；验证任务可查询/可取消；不要等到失败后才设计回滚。
6. **单步执行**：按一个对象、一个动作、一个验证点执行；记录墙钟耗时、退出码、事件与前后差异；出现新错误/待重启/活动安装冲突时停止后续步骤。
7. **独立复验**：从独立管理会话或带外控制台运行必要的 G1/G2/G3/G5/G6 子集；涉及重启时验证重启后的持久化和恢复入口；失败走回滚或快照恢复。
8. **通过后取消延时回滚**：复验通过且稳定后才取消/删除延时任务；保留操作与证据记录；清理临时策略/缓存/文件，并做残留复核。
9. **不绕过闸门**：用户只让“看看”不等于授权修复；需要变更时停下给出精确 L1–L4 提案。

---

## 7. 备份、回滚与复验

**受控备份目录**：`%ProgramData%\ops-win-update-rescue\backups\<UTC>-<ID>\`（ACL 限 Administrators/SYSTEM 等必要身份；不进入仓库、不做聊天附件）。报告只记录路径、哈希和脱敏摘要；不得把原始凭据、激活信息、完整用户目录或原始日志复制到仓库/公开位置。

| 备份对象 | 内容与做法 | 验收 |
|---|---|---|
| 更新服务配置 | 对涉及的 `wuauserv`、`UsoSvc`、`TrustedInstaller`、`BITS`、`DoSvc` 等执行 `sc qc`/`sc queryex`，记录 Get-Service/CIM 关键字段 | 非空可读；原启动类型/状态/依赖/账户可恢复 |
| 相关注册表/策略 | `reg export` 精确导出 WU 策略、WU 客户端设置、Internet Settings、待重启相关键及失败动作（如涉及） | 文件非空、路径精确、哈希/大小已记录；敏感值已脱敏；只导出目标键 |
| 组件/目录状态 | SoftwareDistribution/Catroot2 元数据、下载缓存清单、KB/包状态快照、待重启标志、相关计划任务 XML | 清单/数量/大小/哈希可验证；不复制凭据/激活信息；不递归全盘 |
| 运行态 | 更新服务/进程、更新会话线索、最后成功/失败时间、当前待重启标志 | 记录观测时间；共享宿主已标注 |
| 恢复点 | 快照名/创建时间/恢复入口、带外控制台；回滚脚本与任务名 | 快照可恢复；任务可查询/可取消；无快照时记录缺口 |

**备份验收**：关键文件存在且非空，哈希已记录，原件可解析，快照已验证，回滚路径覆盖本次唯一对象，原始证据已脱敏。备份失败或恢复入口不确定时停止变更并继续 L0 取证。

**回滚顺序**：先控制影响（停止后续修复，不重启、不重复更新），再恢复服务启动类型与配置、注册表/策略、代理/WSUS 设置、任务与文件；优先按备份精确恢复，跨重启/系统级变更使用已验证快照；组件重置等 L3 动作回滚前先核对组件状态。回滚后不在旧失败配置上叠加新修复。不得用清空日志、删除整个注册表键或再次强制安装/卸载补丁代替回滚。

**复验标准（全部通过才算修复完成）**：
1. 更新服务状态/启动类型/配置与变更前或目标一致，无无法解释的 Pending 状态残留。
2. 更新历史、事件日志的约定窗口内无新增失败；有成功检查/安装证据，或明确写出无法验证的盲区。
3. KB/组件/包状态与目标一致；待重启标志符合预期（已修复或明确仍待重启）。
4. `DISM /CheckHealth`/组件健康线索与变更前相比达到目标；OEM/第三方更新器未被意外改变。
5. 涉及远程/重启时，独立管理会话或带外控制台可登录；重启后运行 G1/G2/G3/G5/G6 目标子集验证持久化。
6. 备份、回滚任务、证据哈希与清理记录齐全；测试对象/临时策略/缓存清理完成；恢复快照后残留复核通过。

---

## 8. 报告与变更提案

**报告文件**：`win_update_rescue-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 推荐 `WIN` 或主机标签；文件名不得包含用户名/真实主机名/IP）。报告写入 `reports/` 或约定输出目录；原始证据目录只在本地受控路径，不随报告上传。

固定结构：

1. **结论卡**：方向 A–I、已验证证据、未验证/盲区、下一步（L0 补证或 L1–L4 提案）。
2. **范围与输入**：Windows 版本/Build（可脱敏主机名）、PowerShell 版本、管理员/标准用户、症状、KB/错误码、时间窗、时区。
3. **G0–G8 状态表**：组/子项、8 个状态、耗时、探针数、截断/超时/权限/工具缺失原因、关键证据摘要。
4. **时间线与 KB 记录**：时间（统一时区）、事件/日志、KB、阶段、错误码/HRESULT（原始值），只列最小必要内容。
5. **交叉验证与方向**：与第 4 节表对应，说明哪些证据相互印证、哪些只有单源或不确定。
6. **风险与变更提案**：如需修复，按 `ops-change-safety` 写变更单：级别 L1–L4、精确对象、当前/目标值、依据、影响、维护窗口、备份路径/哈希、快照、带外控制台、延时回滚任务、复验标准、取消条件。
7. **盲区与未检查项**：逐条写原因（`budget<8s`、`probe-cap`、`no_permission`、`tool_missing`、`server_not_covered`、`log_unavailable` 等）。
8. **引用**：技能路径、测试矩阵、相关技能、原始证据路径与哈希（脱敏）。

**脱敏**：口令、Token、私钥、代理认证、WSUS/更新服务器内部 URL、账号邮箱、用户主目录、产品/激活标识、原始事件消息中的凭据，统一 `<redacted>`。保留 KB、错误码、事件 ID、时间、服务名、版本号、策略名、构建号等判断所需最小信息。写报告前检查是否把原始日志/敏感值复制进正文；原始证据只在受控目录，必要时记录 SHA256。

**变更提案措辞**：不写“直接重置更新组件”“一键卸载最新补丁”之类无边界指令；写清对象、备份、回滚、复验，并明确该动作只在获得人工授权后执行。

---

## 9. 常见误判（Windows 更新优先，17 条）

1. `wuauserv` 显示 Running 就等于更新系统健康——其他 WU 组件、策略、网络和组件存储可能异常；以 G1/G2/G3/G5/G6/G8 交叉。
2. `Get-HotFix` 里没有某个 KB，就等于未安装或安装失败——KB 可能被取代、由累积更新包含，或历史来源不同；需看 G2/G3/G5。
3. Windows Update 界面显示“已是最新”，就没有历史失败记录——同时检查更新历史、事件与日志窗口。
4. 事件日志查不到错误，就没有失败——日志可能轮转、被清空、提供程序不同、窗口过窄或权限受限；G0/G3 记录盲区。
5. 看到一个 `0x8024…`/`0x800f…` 错误码就足以确定根因——同一错误码可对应不同阶段和原因；必须结合阶段与时间线。
6. 清理 `SoftwareDistribution\Download` 是修复第一步且没有风险——可能删除待安装内容、引起重新下载、丢失证据；按 L2/L3 评估。
7. `DISM /Online /Cleanup-Image /CheckHealth` 正常，就等于组件存储完整健康——它只反映缓存判断，需要 CBS/DISM 日志和包状态交叉。
8. `sfc /scannow` 是纯只读检查——它会修复/改动系统文件，属于需授权的 L3 修复。
9. `Get-WindowsUpdateLog` 不会改系统——它会生成日志文件；按 L1 受控取证，不进入 G0–G8。
10. 只要某个 `RebootRequired` 键不存在，就没有待重启——CBS、WU、PendingFileRenameOperations 等多来源必须分别核对。
11. 更新缓存很大，就等于磁盘满或更新失败主因——要看空间、待安装状态、下载阶段与事件时间线。
12. 没有 WSUS/GPO 策略键，就等于没有更新策略影响——还可能有本地策略、客户端历史、代理、第三方管理。
13. 待重启/挂起状态可以通过反复重启或反复重启服务清除——属于高风险，可能循环失败；重启按 L4 评估。
14. 卸载最近一个 KB 或重装补丁是低风险操作——可能影响安全基线和启动；按 L3/L4 评估并备份。
15. 禁用 Windows Update 服务或永久关闭更新就是“修复”——削弱安全基线，属于 L4，不作为默认恢复。
16. 事件时间用本地时间还是 UTC 不影响结论——时间线对因果判断关键，必须统一时区并记录采集时刻。
17. 标准用户看到“无权限”就等于更新故障——它是证据权限状态，需要提升权限或改用允许的只读来源核实。

---

## 10. Windows 基线

- **适用**：Windows 10/11 桌面版，PowerShell 5.1 兼容；Windows Server 2022/2025 的更新栈**明确未覆盖**（遇到 Server 时标记 `未覆盖(reason=server_not_covered)`，不要以桌面版结论替代）。
- **关键服务**（存在性须动态核实）：`wuauserv`、`UsoSvc`、`TrustedInstaller`、`BITS`、`DoSvc`、`WinHttpAutoProxySvc`、`WaaSMedicSvc`。服务名称和进程名称随版本可能变化，以 G0/G1 实际结果为准。
- **关键日志/证据位置**（只读、有界）：WindowsUpdateClient 操作日志；`System` 与 `Setup` 日志；`C:\Windows\Logs\CBS\CBS.log`；`C:\Windows\Logs\DISM\dism.log`；`C:\Windows\WindowsUpdate.log`（存在时）。日志可能缺失、轮转、被清空或受 ACL 限制，缺失时写盲区。
- **关键注册表只读位置**：`HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate`、`...\WindowsUpdate\AU`、`HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate`、`...\WindowsUpdate\Auto Update`、`HKCU:\...\Internet Settings`、CBS 的 `RebootPending`/`RebootRequired`、WU 的 `RebootRequired` 与 `PendingFileRenameOperations`（存在时）。
- **编码与时区**：报告与日志时间注明时区；路径、主机名、用户名、URL 等按需脱敏；文本输出统一 UTF-8 可读格式；不要把含控制字符/原始 ANSI 的日志原样粘贴到报告。
- **事件 ID**：不同版本/日志通道的 ID 可能不同，必须按本机日志提供程序和实际消息校准；不要把某个版本的示例 ID 当作所有 Windows 10/11 的固定事实。

---

## 11. 与其它技能、变更护栏的衔接

- `ops-win-host-triage`：整机 14 维取证提供补丁/更新事件等浅层线索（D13）；本技能在更新专项内深挖历史、错误码、日志、组件、策略与待重启，不重复整机扫描。
- `ops-win-net-rescue`：检查/下载阶段的 DNS、代理、网关、路由、证书问题交给网络急救；本技能只读取更新路径的最小线索并引用其结论，不重复扫描或改网络。
- `ops-win-service-manager`：更新服务的启动类型、账户、依赖、恢复策略和 SCM 事件可由服务管理技能提供通用视角；本技能不重复通用服务全量取证，重点关联更新历史/组件/待重启。
- `ops-win-sysdisk-clean` / `ops-win-fulldisk-clean`：缓存/磁盘占用清理由磁盘技能负责；本技能只做有界元数据与更新上下文，清理动作按本技能与磁盘技能的更严格等级执行。
- `ops-win-perf-triage`：高 CPU/磁盘/内存与更新器关系只作为线索；整机性能分析走性能技能。
- `ops-win-adware-audit` / `ops-win-newpc-check`：验机/残留线索与更新故障分开；不把广告软件或新机验机逻辑混入更新根因。
- `ops-change-safety`：任何 L1–L4 动作前加载；沿用三道闸门、变更单、备份、延时回滚与复验模板，冲突取更严格级别。本技能第 5–7 节是更新场景的细化。
- `ops-incident-report`：正式事件报告/归档时调用；本技能报告可作为附件，保持脱敏与证据索引。
- `ops-bug-triage`：预设菜单/路由/加载异常走 Bug 反馈，不把预设故障误判为更新故障。
- `ops-tool-selfcheck`：缺少 `dism.exe`/`wevtutil.exe`/`Get-WindowsPackage`/`Get-WinEvent` 等工具时按工具自检报告缺口与降级口径；工具缺失不等于系统正常。

---

## 12. 测试摘要与引用

完整测试矩阵见 `docs/win-update-rescue-test-matrix.md`。2026-12-22 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 执行 T01–T12 动态实测（部分完成、未全量 PASS；Windows 11 未实测，Server 2022/2025 未覆盖；快照 `pre-win-update-rescue` 与清理要求见矩阵 §8）。不得把静态检查、计划测试或单个示例命令说成动态验收；Server 2022/2025 不在覆盖范围，报告写 `未覆盖(reason=server_not_covered)`。

| 编号 | 场景 | 技能预期 |
|---|---|---|
| T01 | 干净基线、权限与范围（含 Server 不适用检查） | G0–G8 状态/耗时/截断可见；管理员与标准用户权限差异区分；Server 标记未覆盖；敏感值 `<redacted>` |
| T02 | 更新历史与 KB 映射 | KB 存在/缺失/被取代/累积补丁有交叉证据；不凭缺失定失败 |
| T03 | 更新服务/进程状态与共享宿主 | Running/Stopped/Disabled/Pending 与进程/事件交叉；共享 svchost 标注 |
| T04 | 下载/安装失败与错误码 | 阶段、错误码、KB、时间线能区分；证据不足写不确定 |
| T05 | 策略/WSUS/代理与脱敏 | 策略名/布尔/存在性可见；内部 URL、凭据 `<redacted>`；不混淆策略存在与可达 |
| T06 | 日志、时间窗与盲区 | 14/30 天窗口、CBS/DISM 尾部、截断/轮转/权限不足正确标记 |
| T07 | 组件与包状态 | CheckHealth/包/空间只读；`/RestoreHealth`、`sfc` 不误触 |
| T08 | 待重启/挂起多源 | CBS/WU/PendingFileRenameOperations/LastBootUpTime 分别报告 |
| T09 | 工具缺失与权限受限 | 工具缺失/无权限与替代路径正确；输出不凭猜 |
| T10 | 预算、超时与截断 | 90 秒、60 探针、组时限、8 秒规则与 120 行/64 KiB 截断准确 |
| T11 | L0–L4 闸门、备份与回滚 | 未授权停提案；备份/快照/延时回滚/独立复验齐全 |
| T12 | 证据、清理与最终恢复 | 临时策略/任务/缓存/日志夹具清理；恢复 `pre-win-update-rescue` 快照并复核 |

**验收口径**：静态自检、测试矩阵、隔离 VM 实测三者分开；G0–G8 遵守 90 秒总预算、≤60 顶层探针与输出上限；L0 无写操作；每个异常结论能回指证据；每个变更提案包含 L1–L4 级别、备份、带外/快照、延时回滚、回滚与复验。测试矩阵的 T01–T12 已于 2026-12-22 在 Windows 10 隔离 VM 部分执行并回填（见矩阵 §8，未全量 PASS）；Windows 11 与 Server 2022/2025 的限制及未覆盖项保留。

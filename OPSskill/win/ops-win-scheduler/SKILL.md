---
name: ops-win-scheduler
description: "Windows 计划任务管家（Windows 10/11 桌面版，PowerShell 5.1 基线）：按 G0–G8 对本机 Task Scheduler / 计划任务做 L0 只读取证，解释任务没运行、没触发、重复执行、运行身份、动作目标、条件设置、LastTaskResult、NextRun 与事件历史不一致，并交付可复核证据和 L0–L4 控制门禁；总预算 90 秒、顶层探针 ≤60，使用 8 个统一状态与 <redacted> 脱敏。加载即授权 L0；禁用、启用、运行、停止、修改触发器/动作/身份/条件/设置/路径或注册注销任务按 L0–L4 定级并走三道闸门，高危变更须带外控制台、可验证 VM 快照与可取消延时回滚。仅在用户点名 Windows计划任务管家.skill / WindowsScheduler.skill / ops-win-scheduler，或明确询问计划任务未触发、不执行、重复执行、运行账户错误、LastTaskResult、Task Scheduler 排查时加载正文。与 ops-win-task-provenance、ops-win-perf-triage、ops-win-process-manager 明确分工；Windows Server 2022/2025 未覆盖，当前无 Windows 11 镜像，Windows 11 未实测。"
---

# Windows 计划任务管家（ops-win-scheduler）

## 这是什么

这是一份 **Windows 10/11 桌面本机 Task Scheduler / 计划任务的 L0 只读取证与变更门禁技能**。它回答四个问题：

1. 目标任务是否确实存在并已注册，TaskPath + TaskName 是否精确，任务、触发器和动作各自是什么状态？
2. 如果任务没有按预期运行，卡在哪一层：任务/触发器禁用、计划时间、时区/DST、条件/设置、运行身份、动作目标、包装器、Schedule 服务，还是历史/事件观测盲区？
3. `LastTaskResult`、`LastRunTime`、`NextRunTime`、触发器时间线、事件日志与动作退出码是否互相印证，还是存在矛盾？
4. 下一步是补 L0 证据、转交其他只读技能，还是形成带备份、回滚与复验标准的 L1–L4 变更提案？

它只读本机任务计划程序配置与可读事件，不连接远程主机，不读取任务动作脚本正文、密码、凭据库或 LSA secret，不执行任务动作中出现的 EXE/脚本，不改任务存储、TaskCache、注册表、账户、组策略、防火墙或 Schedule 服务。Windows Server 2022/2025 专属行为未覆盖，遇到 Server 写 `未覆盖(reason=server_not_covered)`；当前没有 Windows 11 镜像，Windows 11 未实测，不把 Windows 10 结果外推到 Windows 11 或 Server。

- **加载即授权 L0**：只读查询、有限 XML 读取、路径存在性检查、受控证据保存、脱敏与报告不需要重复询问；只读不等于授权修改任务。
- **结论先行**：第一段给出方向、已验证证据、未验证项、下一步；命令、原始字段与长证据放后面。
- **任务存在不等于会运行**：任务的 Enabled 状态、任务 `State`、触发器是否启用、触发器是否到期、条件/设置、运行身份和日志盲区是不同层次，不合并成一个结论。
- **结果码不当唯一根因**：任务调度状态码/HRESULT（例如 `0x41301` 表示任务正在运行）与应用程序退出码分开；一个 `LastTaskResult` 值不能单独证明成功或失败原因。
- **对象状态保持原样**：不禁用/启用、不启动/停止、不修改触发器/动作/身份/条件/设置、不注册/注销、不删除任务、不重启 Schedule 服务；任何实质动作只输出提案，按第 5 节移交 `ops-change-safety`。
- **证据带状态**：每组和关键子项使用 8 个统一状态（正常、异常、不确定、未检查、无权限、不适用、工具缺失、超时或部分完成）；空输出、无事件、读受限、工具缺失和预算耗尽分别标记。
- **报告与证据**：报告命名 `scheduler-WIN-<DATE>.md`；受控证据目录为 `%ProgramData%\ops-win-scheduler\evidence\<UTC>-<ID>\`；备份目录为 `%ProgramData%\ops-win-scheduler\backups\<UTC>-<ID>\`。聊天和公开报告只留最小必要、脱敏后的证据；原始证据不进入仓库、公开报告或聊天正文。`<TAG>` 不使用真实用户名、完整主机名或真实邮箱。
- **未覆盖边界**：远程主机、域控/AD/Entra 全局策略、SCCM/Intune 任务下发、Server 2022/2025 专属任务、非 Task Scheduler 的 Linux cron/systemd timer、第三方调度器不在本技能承诺范围；Windows 11 未实测，静态实现和测试矩阵不代表动态验收。
- **与其他技能分工**：`ops-win-task-provenance` 负责任务来源、归属签名、T1–T5 家族和活跃进程关联；`ops-win-perf-triage` 负责卡顿/资源采样；`ops-win-process-manager` 负责进程诊断与控制门禁；`ops-win-adware-audit` 负责可疑软件残留线索；`ops-win-security-audit` 负责安全基准与暴露面。本技能专注 **调度/触发/执行结果/身份/条件/事件的诊断链**，复用已有溯源报告，不重复整套 provenance 采集。

---

## 1. 结论卡与分流

先写一句固定结论：

> **结论**：方向 `<A–I>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证、分流到其他技能或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 任务不存在或定位不精确** | 找不到目标任务，或 TaskPath/TaskName 大小写、路径、嵌套目录不一致 | G1 全量任务数量/路径 × 精确查询错误 × 权限状态 | 区分"不存在""被权限挡住""读工具缺失"；不先怀疑触发器 |
| **B. 任务或触发器被禁用** | 任务 `State=Disabled`，或任务 Enabled 但关键触发器 `Enabled=false` | G1 State × G2 Trigger.Enabled × G6 NextRun/LastRun | 明确是哪一层被禁用；只读结论，具体改动走第 5 节 |
| **C. 计划时间或条件未满足** | 触发器尚未到期、时间边界已过、时区/DST/随机延迟、电池/网络/空闲/登录条件不满足，或错过运行策略未生效 | G2 时间表/时区 × G5 条件/设置 × G6 NextRun/LastRun | 把"时间已到"和"条件满足"分开给证据；缺条件证据写不确定 |
| **D. 运行身份不可用** | LogonType、账户、RunLevel、登录会话或密码变更导致任务静默失败 | G4 Principal/LogonType × G2 触发器类型 × G6 事件/结果 | 只读范围无法验证密码；不可验证项写不确定或无权限 |
| **E. 动作或目标异常** | 目标 EXE/脚本/工作目录缺失或错误、包装器吞错、COM Handler 失效、超时 | G3 动作/目标/元数据 × G0 工具 × G6 事件/结果 | 复用 provenance 的套壳与签名结论；不执行目标、不读脚本正文 |
| **F. 调度器、历史或日志盲区** | Schedule 服务异常、任务历史关闭、事件通道不可读、无事件不等于没运行 | G0 Schedule 服务/工具 × G2 触发器 × G6 历史/事件 | 记录服务状态、通道、权限与时间窗；保留不确定/无权限/未检查 |
| **G. 并发、重复或恢复策略偏差** | 重复触发、多个触发源、MultipleInstances、重启策略或错过的运行导致重复/跳过 | G2 重复/随机延迟 × G5 并发/重启设置 × G6 时间线 | 对照多个任务/触发器与事件序列；不把重复都归因于触发器 |
| **H. 疑似持久化或恶意调度线索** | 可疑路径、异常身份、`\Microsoft\Windows\` 外的高权限任务、不明包装器 | G1/G3/G4/G6 × provenance 与安全/流氓软件分流 | 只列线索与证据，恶意定性交相应专项；不要修改或删除任务 |
| **I. 暂缓判定 / 需要补证** | 预算、权限、工具、历史缺失或证据矛盾，尚不足以定因 | 各组状态 × 未检查项 × 时间线缺口 | 输出补证命令与所需权限；进入 L1–L4 提案前过三道闸门 |

**分流顺序**：

1. 先确认用户问题属于 Task Scheduler 调度/触发/结果，还是"程序卡顿""进程卡死""服务启动失败""更新失败""安全基线异常"。整机症状走 `ops-win-host-triage` / `ops-win-perf-triage`；进程走 `ops-win-process-manager`；服务走 `ops-win-service-manager`；更新走 `ops-win-update-rescue`；安全/持久化风险走 `ops-win-security-audit` 或 `ops-win-adware-audit`；任务来源、归属和签名走 `ops-win-task-provenance`。
2. 先跑 G0，确认 OS 版本、权限、可用 cmdlet、Schedule 服务、时区和动态测试边界。Server 2022/2025 先写 `未覆盖(reason=server_not_covered)`；Windows 11 未实测须如实写明。
3. 任务定位以 `TaskPath + TaskName` 精确匹配为第一原则。有同名任务时按完整路径区分；全量清单只是发现入口，不直接用模糊名称做写操作提案。
4. 先看任务/触发器是否禁用（B），再看时间与条件（C），再看身份/动作（D/E），最后用历史/事件交叉核验（F/G）；只有证据链指向可疑持久化时才走 H。
5. 任何修改任务状态、触发器、动作、身份、条件/设置或注册信息的动作，退出 L0，按第 5 节生成单任务变更提案并过 `ops-change-safety` 三道闸门。`ops-win-scheduler` 自己不执行写操作。
6. 若已有 `ops-win-task-provenance` 结果，先复用其来源与签名证据，避免重复全量采集；本技能只补调度语义/结果/条件/事件链。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 L0 只读白名单与禁止项

**默认允许的 L0**：

- `Get-ScheduledTask`、`Get-ScheduledTaskInfo`、`Export-ScheduledTask`（只取得 XML 文本，任务存储保持只读）；
- 只读读取任务对象的 `State`、`Actions`、`Triggers`、`Principal`、`Settings`、`Author`、`Description` 与 `Get-ScheduledTaskInfo` 的 `LastRunTime`、`LastTaskResult`、`NextRunTime`、`NumberOfMissedRuns` 等字段；
- `Get-Service Schedule`、`Get-WinEvent`（有界时间窗与最大条数）、`Get-CimInstance Win32_OperatingSystem`、`Get-Command`、`Get-Module`、`Get-TimeZone`、`whoami /user`、`whoami /groups`；
- 本地账户/组/SID 只读核对：`Get-LocalUser`、`Get-LocalGroup`、`Get-LocalGroupMember`、`Get-CimInstance Win32_UserAccount -Filter "LocalAccount=True"`（只读本地元数据；不连域控制器、不尝试登录、不读密码、凭据或哈希）；
- 只读文件元数据、`Test-Path`、基本路径存在性与属性检查、受限的只读注册表/CIM 查询（只限任务计划程序相关键值）；
- 在批准的受控证据目录保存脱敏报告、摘要、受限 XML 片段与哈希；原始证据不进入仓库或公开报告。

**L0 中禁止**：

- `Disable-ScheduledTask`、`Enable-ScheduledTask`、`Start-ScheduledTask`、`Stop-ScheduledTask`、`Register-ScheduledTask`、`Unregister-ScheduledTask`、`Set-ScheduledTask`、`New-ScheduledTask*`；
- `schtasks /create`、`/delete`、`/change`、`/run`、`/end`、`/disable`、`/enable`、`/xml` 写入，或任何等价的任务存储写入；
- 修改任务 XML、TaskCache 注册表、Windows 系统/账户/组策略/安全策略/防火墙/Schedule 服务；
- 执行任务动作中发现的 EXE、脚本、COM Handler 或运行任务验证；读取任务动作脚本正文、密码、凭据库、LSA secret 或登录会话哈希；
- 无界枚举：递归扫描整个盘、全量事件日志无时间窗、长时间采样、`Get-ScheduledTask` 后对每一条都深挖 XML；
- 伪只读：为验证任务而新建临时任务、改写触发器、暂停/恢复任务、清理日志、修改系统时间、重启服务。

### 2.2 8 个统一状态与汇总优先级

| 状态 | 定义（计划任务语境） | 示例 |
|---|---|---|
| **正常** | 所需观测项都有命令证据，任务配置、触发器、身份、动作和历史一致 | 目标已启用，触发器有效，条件/设置与结果吻合，最近结果与事件一致 |
| **异常** | 有可复核证据指向失败、缺失或配置矛盾 | 目标/工作目录不存在且有失败记录；账户被禁用；触发器与 NextRun 矛盾 |
| **不确定** | 已有证据不足以定因，或字段矛盾但缺少时间线/权限补全 | LastTaskResult=0 但无最近运行事件；历史不可读；时间线缺失 |
| **未检查** | 预算、探针上限或执行顺序导致该项没有执行 | 剩余预算不足，未查询事件日志；任务超过 200 条上限 |
| **无权限** | 读取任务 XML、Principal、历史或事件时访问受限或返回错误 | 标准用户读不到受保护任务；事件日志访问受限 |
| **不适用** | 对象/版本/配置确定没有该项，且有依据 | 任务没有重复触发器；没有 COM 动作；Windows 版本不含该字段 |
| **工具缺失** | 必需 cmdlet、模块、事件提供者或命令不可用 | `Get-ScheduledTask` 模块缺失；`Get-WinEvent` 不可用 |
| **超时或部分完成** | 命令/组超时、输出截断、对象上限到达或结果不完整 | 任务 >200、XML 深挖 >8、单次事件 >30、命令超时 |

汇总优先级：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常**。`不适用`不拉低正常结论；只有全部关键子项都有明确依据时才把整项标为不适用。不得把"未检查"写成正常，也不得把"无权限"写成"没有"或"任务不存在"。

### 2.3 总预算、组预算与剩余时间

整轮总预算 **90 秒**、顶层只读探针 **≤60** 条。G0–G8 预算：

| 组 | 关注点 | 秒 | 探针上限 |
|---|---|---:|---:|
| G0 | 环境、权限、工具、时区、Schedule 服务 | 5 | 4 |
| G1 | 任务清单、注册状态与目标任务定位 | 12 | 8 |
| G2 | 触发器调度语义与 XML 时间表 | 12 | 8 |
| G3 | 动作、目标、工作目录、COM/套壳 | 12 | 8 |
| G4 | 运行身份、登录类型、RunLevel、账户/SID | 10 | 7 |
| G5 | 条件、设置、并发、重启、超时 | 10 | 7 |
| G6 | 历史、最后结果、NextRun、事件关联 | 14 | 8 |
| G7 | 失败层次与交叉验证 | 9 | 6 |
| G8 | 汇总、风险门禁、未覆盖与盲区 | 6 | 4 |
| **合计** | | **90** | **60** |

- 剩余总预算不足 **8 秒**停止启动新组；组预算耗尽或 G8 预留被挤占时停止新探针，已完成证据照常汇总；未执行项标"未检查"并写明原因。
- 单次命令超时取 **8–15 秒**与组剩余时间的较小值；超时标"超时或部分完成"，不得把部分输出当完整结论。
- 不重复无意义的全量枚举；已有 `ops-win-task-provenance` 报告时复用结果（一次读取），不重复同一套全量签名单次采集。
- 组预算不是必须用满；宁可在关键链路（G2 时间表、G3 动作、G4 身份、G6 历史）保留证据，也不将剩余时间耗在无关任务的全量深挖上。

### 2.4 输出截断与对象上限

- 单命令 stdout **64 KiB / 120 行**；stderr **16 KiB / 40 行**；单组原始输出 **256 KiB**；全部证据 **1 MiB**；最终报告 **32 KiB / 300 行**；单字段 **200 字符**。
- 任务清单最多 **200** 条；完整 XML 深挖最多 **8** 个目标（必须精确匹配 `TaskPath + TaskName`）；每个任务最多读取 **32** 个触发器、**16** 个动作；事件默认最近 **7 天**、最长 **30 天**、单次查询 **30** 条、整轮 **240** 条；事件消息每条截断 **2 KiB**。
- 账户/SID 核对最多 **64 个本地用户、64 个本地组、每组最多 128 个成员**；只保留判定所需字段，不读取密码、凭据或哈希；域账户/未知主体不联网解析。
- 超过上限时写 `[truncated: ...]`、剩余盲区和"超时或部分完成"；不用结论口吻补全未读内容。用户提供精确任务名时优先深挖该任务，不必全量深挖所有任务。
- 所有命令应记录退出码、耗时、输出截断状态、时间窗和权限上下文；未执行项不得以空表格或"无异常"代替。

### 2.5 脱敏、隐私与证据边界

- `<redacted>` 用于用户名、域名、主机名、设备名/序列号、任务参数中的口令/令牌/密钥、环境变量、凭据、用户目录中的敏感部分；任务 XML 中敏感参数以 `<redacted>` 代替。
- 保留用于复核的必要字段：`TaskPath`、`TaskName`（如含用户名/邮箱则脱敏或改用内部别名）、任务状态、触发器类别与时间、事件时间、错误码、必要的系统路径；SID 仅在确有必要时保留，不进入公开报告。
- 不读取任务动作脚本正文、密码、凭据库、LSA secret；不记录登录会话哈希。报告和聊天只保留最小必要证据；原始输出进入受控证据目录，不进入仓库和公开报告。
- 事件日志可能包含用户名/命令行/路径等敏感信息；只摘取判定必要字段并脱敏，不复制整段原始事件消息。

---

## 3. G0–G8 只读取证组（90 秒 / 60 探针上限）

> 以下命令均为**设计示例**，使用前按当前 Windows 版本/PowerShell 5.1 调整可用属性；每条命令均须受组预算、超时、输出上限和脱敏规则约束。只读示例中不得出现任务写入/启动/禁用/删除 cmdlet。

### G0 环境、权限、工具、时区（5 秒 / 4 探针）

- 读取 PowerShell 版本、OS Caption/Version/Build、架构、当前用户/是否提升、时区/DST 策略。
- 读取 `Get-Service Schedule` 的只读状态与启动类型。
- 检查 `Get-ScheduledTask`、`Get-ScheduledTaskInfo`、`Export-ScheduledTask`、`Get-WinEvent`、`Get-CimInstance`、`Get-LocalUser`、`Get-LocalGroup`、`Get-LocalGroupMember` 的可用性。
- 记录标准用户/管理员边界、权限盲区与工具缺失；不尝试提权。

```powershell
$PSVersionTable | Select-Object PSVersion,PSEdition,WSManStackVersion
Get-CimInstance Win32_OperatingSystem |
  Select-Object Caption,Version,BuildNumber,OSArchitecture
Get-TimeZone | Select-Object Id,BaseUtcOffset,SupportsDaylightSavingTime
whoami /user
Get-Service Schedule | Select-Object Name,Status,StartType
Get-Command Get-ScheduledTask,Get-ScheduledTaskInfo,Export-ScheduledTask,
  Get-WinEvent,Get-CimInstance,Get-LocalUser,Get-LocalGroup,
  Get-LocalGroupMember -ErrorAction SilentlyContinue |
  Select-Object Name,CommandType,ModuleName
```

说明：`whoami` 的 SID/账户输出如进入报告按 `<redacted>` 处理；没有管理员令牌时不等同于工具缺失，记为权限盲区。

### G1 任务清单、注册状态与目标任务（12 秒 / 8 探针）

- 先获取有界任务清单，按 `TaskPath/TaskName/State/Author` 统计；按需区分用户任务、`\Microsoft\Windows\` 系统任务和第三方面经。
- 目标任务优先用精确 `TaskPath + TaskName` 查询；同名前缀不作精确匹配。
- 用 `Get-ScheduledTaskInfo` 读取 `LastRunTime`、`LastTaskResult`、`NextRunTime`、`NumberOfMissedRuns`。
- 区分任务 `State=Disabled`、任务脚本状态 `Running` 和"任务存在但触发器禁用"；任务存储读受限记 `无权限`。

```powershell
$all = @(Get-ScheduledTask -ErrorAction SilentlyContinue)
$all.Count
$all | Group-Object TaskPath |
  Sort-Object Count -Descending | Select-Object -First 10 Name,Count
$all | Select-Object -First 200 TaskPath,TaskName,State,Author

$task = Get-ScheduledTask -TaskName '<TASK_NAME>' -TaskPath '<TASK_PATH>' \
  -ErrorAction SilentlyContinue
$info = Get-ScheduledTaskInfo -TaskName '<TASK_NAME>' -TaskPath '<TASK_PATH>' \
  -ErrorAction SilentlyContinue
$info | Select-Object TaskName,TaskPath,LastRunTime,LastTaskResult,
  NextRunTime,NumberOfMissedRuns
```

注意：先输出总数和路径统计，再截取前 200；超过 200 时在报告注明 `[truncated: tasks>200]` 并把状态标为超时或部分完成。若名称/路径含用户名或邮箱，报告使用别名或 `<redacted>`。

### G2 触发器调度语义与 XML（12 秒 / 8 探针）

- 读取目标任务的 `Triggers` 与 `Export-ScheduledTask` 返回的 XML 文本；解析 Boot、Logon、SessionStateChange、Idle、Time、Calendar、Event 等触发器。
- 核对 `Enabled`、`StartBoundary`、`EndBoundary`、`Repetition`、`Delay`、`TimeZone`、随机延迟、日历设置与 `NextRunTime`。
- 无触发器、仅禁用触发器、时间已过/未到、时区或 DST 差异、随机延迟造成的行为按证据记录。
- 只读 XML；不调用任务存储写入 API，不把原始 XML 全文复制到聊天。

```powershell
$task = Get-ScheduledTask -TaskName '<TASK_NAME>' -TaskPath '<TASK_PATH>'
$task.Triggers | ForEach-Object {
  [pscustomobject]@{
    Type = $_.CimClass.CimClassName
    Enabled = $_.Enabled
    StartBoundary = $_.StartBoundary
    EndBoundary = $_.EndBoundary
    Delay = $_.Delay
    Repetition = $_.Repetition
    TimeZone = $_.TimeZone
  }
}
$xml = Export-ScheduledTask -TaskName '<TASK_NAME>' -TaskPath '<TASK_PATH>'
[xml]$doc = $xml
$doc.Task.Triggers.OuterXml
```

说明：不同触发器类型的属性名不同；缺字段应标为不确定或使用 XML 节点核对。XML 片段在报告中只保留判定所需的触发器/设置/身份/动作节点，敏感参数替换为 `<redacted>`。不要把 `NextRunTime` 空白直接判定为任务损坏。

### G3 动作与目标（12 秒 / 8 探针）

- 读取 `Actions` 的 `Execute`、`Arguments`、`WorkingDirectory`、`ClassId` 等可用字段（参数脱敏）。
- 只读检查路径存在性和基本文件元数据；不执行 EXE/脚本，不读取脚本正文。
- 复用 `ops-win-task-provenance` 的套壳剥离、签名和归属结果；本技能不重复完整 T1–T5 来源分级。
- COM Handler 仅看注册线索，不激活 COM；包装器（cmd/powershell/rundll32/wscript）只分析外层退出码是否吞掉内层失败。

```powershell
$task = Get-ScheduledTask -TaskName '<TASK_NAME>' -TaskPath '<TASK_PATH>'
$task.Actions | ForEach-Object {
  [pscustomobject]@{
    Type = $_.CimClass.CimClassName
    Execute = $_.Execute
    Arguments = '<redacted>'
    WorkingDirectory = $_.WorkingDirectory
    ClassId = $_.ClassId
    Data = '<redacted>'
  }
}
```

说明：只检查路径/文件是否存在与基本元数据；不要运行任务动作的 EXE/脚本。参数、命令行中的口令/令牌一律脱敏。

### G4 运行身份、登录类型、RunLevel 与账户/SID（10 秒 / 7 探针）

- 读取 `Principal.UserId`、`GroupId`、`LogonType`、`RunLevel`、`DisplayName`，与 `Author` 分开。
- 必要且有权限时，对 `UserId`/`GroupId` 做本地只读账户或组/SID 核对：只查询本机用户、组与内置主体，不连接域控制器、不尝试登录、不读密码/凭据/哈希；域账户或无法解析的主体记为未验证，不推断为不存在。
- 区分 InteractiveToken、Password、S4U/GroupId 等登录类型及其对登录会话、密码变更的依赖；`LogonType=Password` 只说明配置需要密码，不代表 L0 能验证密码是否有效。
- 用户名/域名输出按 `<redacted>`；SID 只在内存中用于核对，报告输出是否解析及脱敏占位，受保护主体读不到时记权限盲区，不推断为账户不存在。

```powershell
$task = Get-ScheduledTask -TaskName '<TASK_NAME>' -TaskPath '<TASK_PATH>'
$principal = $task.Principal
$principal | Select-Object UserId,GroupId,LogonType,RunLevel,DisplayName
$known = @{
  'NT AUTHORITY\SYSTEM' = 'S-1-5-18'
  'NT AUTHORITY\LOCAL SERVICE' = 'S-1-5-19'
  'NT AUTHORITY\NETWORK SERVICE' = 'S-1-5-20'
  'BUILTIN\Administrators' = 'S-1-5-32-544'
}
$ids = @($principal.UserId,$principal.GroupId) |
  Where-Object { $_ } | Select-Object -Unique
foreach ($entry in $ids) {
  $sid = $known[[string]$entry]
  $enabled = $null
  $resolution = '未验证（域/非本地/无权限/类型不明）'
  if (-not $sid -and ([string]$entry -match '^S-1-')) {
    $sid = [string]$entry; $resolution = 'SID 字符串'
  }
  if (-not $sid) {
    $name = ([string]$entry -split '\\')[-1]
    try {
      $u = Get-LocalUser -Name $name -ErrorAction Stop
      $sid = $u.SID.Value; $enabled = [bool]$u.Enabled
      $resolution = '本地用户'
    } catch {
      try {
        $g = Get-LocalGroup -Name $name -ErrorAction Stop
        $sid = $g.SID.Value; $resolution = '本地组'
      } catch {
        $resolution = '未验证（域/非本地/无权限/类型不明）'
      }
    }
  }
  $slot = if ($entry -eq $principal.UserId) { 'UserId' } else { 'GroupId' }
  [pscustomobject]@{
    Slot = $slot; Identity = '<redacted>'
    SID = $(if ($sid) { '<redacted>' } else { $null })
    SIDResolved = [bool]$sid; Enabled = $enabled; Resolution = $resolution
  }
}
```

说明：完整 SID 仅在受控证据目录确有必要时保留，进入报告前仍须脱敏；`Get-LocalUser`/`Get-LocalGroup` 不可用、权限不足或主体为域账户时分别按工具缺失/无权限/不确定处理。`Author` 是任务创建者信息，不等同于执行身份；密码是否仍有效不属于 L0 可验证范围。报告必须把"身份不可用"的证据、推断和未验证项分开。

### G5 条件、设置、并发、重启与超时（10 秒 / 7 探针）

- 读取 `Settings` 中的电池、网络、空闲、唤醒、执行时长、并发、重启、按需启动、隐藏、优先级等可用字段。
- 核对"触发器到点不等于条件满足"；电源、网络、空闲、用户登录会话、并发和重启策略分别记录证据。
- 不凭设置字段直接修改任务，只输出条件/设置导致行为的证据。

```powershell
$task = Get-ScheduledTask -TaskName '<TASK_NAME>' -TaskPath '<TASK_PATH>'
$task.Settings | Format-List *
```

说明：仅摘取与调度/执行决策有关的字段；隐藏、优先级和空闲设置如与当前问题无关可简写。字段缺失或版本不支持时记不适用/不确定。

### G6 历史、最后结果、NextRun 与事件关联（14 秒 / 8 探针）

- 用 `Get-ScheduledTaskInfo` 读取历史字段；Operational 事件须在查询端按事件中的 `TaskName`（完整任务路径）过滤，不能先取全局 30 条再按任务筛选。
- System 通道只做定向查询：`Service Control Manager` 的 Schedule 服务相关事件，按 Provider/EventID/时间窗过滤并保留条数上限；不把 System 全量错误直接当作任务历史。
- 默认最近 **7 天**、最长 **30 天**、单次 **30 条**、整轮 **240 条**；事件消息每条截断 **2 KiB**。
- 解析任务启动、动作完成/失败、注册更新、历史关闭等事件；`TaskName` 字段名、事件 ID 与查询语法以目标系统实际事件和微软文档校准，不预先写成结论。
- 检查任务历史是否开启、日志通道是否可读、事件是否滚动丢失、权限是否受限；没有事件时保留不确定/未检查，不能等同"没有运行"；事件过滤条件无效或字段缺失也不得回退为无限定事件。

```powershell
$since = (Get-Date).AddDays(-7)
$windowMs = [int]([Math]::Max(0, ((Get-Date) - $since).TotalMilliseconds))
$fullTask = $TaskPath.TrimEnd('\') + '\' + $TaskName
$taskEsc = [System.Security.SecurityElement]::Escape($fullTask)
Get-ScheduledTaskInfo -TaskName '<TASK_NAME>' -TaskPath '<TASK_PATH>' |
  Select-Object LastRunTime,LastTaskResult,NextRunTime,NumberOfMissedRuns
$xpath = "*[System[Provider[@Name='Microsoft-Windows-TaskScheduler'] and " +
  "TimeCreated[timediff(@SystemTime) <= $windowMs]] and " +
  "EventData[Data[@Name='TaskName']='$taskEsc']]"
try {
  Get-WinEvent -LogName 'Microsoft-Windows-TaskScheduler/Operational' `
    -FilterXPath $xpath -MaxEvents 30 -ErrorAction Stop |
    Select-Object TimeCreated,Id,ProviderName,LevelDisplayName,Message
} catch {
  # 区分“无匹配事件”“无权限”“查询语法/字段不支持”；均不得写成任务未运行。
  $eventState = if ($_.Exception.Message -match 'No events|找不到任何') { '不确定（无匹配事件）' }
    elseif ($_.Exception.Message -match 'Access|拒绝访问') { '无权限' }
    else { '不确定（查询失败，保留错误）' }
}
Get-WinEvent -FilterHashtable @{
  LogName = 'System'; ProviderName = 'Service Control Manager'
  Id = 7000,7009,7011,7031,7036,7045; StartTime = $since
} -MaxEvents 30 -ErrorAction SilentlyContinue |
  Where-Object { $_.Message -match 'TaskScheduler|Schedule|任务计划' } |
  Select-Object TimeCreated,Id,ProviderName,LevelDisplayName,Message
```

说明：Operational 的 XPath 用完整 `TaskPath + TaskName` 在事件端过滤，避免同一通道内其他任务的事件占满 30 条窗口；如果目标系统没有 `TaskName` 字段、XPath 不兼容或通道被禁用，按不确定/工具缺失/无权限记录并停止该查询，不改用无过滤全量事件代替。System 查询只针对 SCM 的指定 ID/时间窗，消息过滤仅用于保留 Schedule 服务相关项，条数达到上限时写部分完成。只读取事件必要字段并对消息中的账户/路径/参数脱敏；`-MaxEvents 30` 和 7 天窗口必须保留。

### G7 失败层次与交叉验证（9 秒 / 6 探针）

- 按链路逐层关联：任务存在 → 启用 → 触发器/时间表 → 条件/设置 → 身份/登录 → 动作/目标 → 调度服务/历史/日志 → 系统级事件。
- 将 `LastTaskResult`、`LastRunTime`、`NextRunTime`、触发器时间、事件时间线、动作目标和身份互相印证。
- 对照多个任务/触发器、并发实例策略、重复间隔、随机延迟和恢复策略；给出最可能原因与备选假设，未证实项保留 `不确定`。
- 不把一个结果码当作根因，不把局部事件缺失当作任务没运行。

### G8 汇总、风险门禁与盲区（6 秒 / 4 探针）

- 汇总每组状态、证据索引、最可能原因、未检查/无权限/工具缺失/超时或部分完成项。
- 为需要变更的用户请求生成单任务变更提案（任务路径/名称、当前/目标状态、影响、风险、备份路径、回滚与复验标准）；不执行 L1–L4 动作。
- 明确引用第 5 节三道闸门和高危条件；提醒 Windows 11 未实测、Server 2022/2025 未覆盖，以及静态自检和动态验收分离。

---

## 4. 判定与交叉验证

### 4.1 判定顺序

1. **精确定位**：确认 `TaskPath + TaskName`；找不到时先检查路径/名称解析、权限、任务模块和 `\Microsoft\Windows\` 下的系统任务，不先怀疑触发器。
2. **启用状态**：区分任务 `State=Disabled`、任务 `State=Ready` 但触发器 `Enabled=false`、任务正在运行（`Running`）和任务脚本正在运行。
3. **触发时间是否已到**：核对 `StartBoundary`、`EndBoundary`、重复间隔/持续时间、随机延迟、时区/DST、`NextRunTime`、`LastRunTime` 与 `NumberOfMissedRuns`；区分"有下一次计划"和"下一次计划可能不会触发"。
4. **触发条件是否满足**：电池/电源、网络、空闲、用户登录会话（`RunOnlyWhenUserLoggedOn` / InteractiveToken）、网络可用性等；把"时间已到"和"条件满足"分开记录。
5. **运行身份是否可用**：区分 InteractiveToken、Password、S4U/GroupId 等 LogonType，以及 RunLevel、账户/密码/登录权限；L0 只读不能验证密码，需把未验证项列为盲区。
6. **动作与目标是否有效**：目标路径、工作目录、参数、包装器、COM Handler、执行时间上限和退出码；包装器外层 `0` 不能证明内层目标成功。
7. **结果与事件是否一致**：`LastTaskResult`、`LastRunTime`、`NextRunTime`、NumberofMissedRuns 与 `Microsoft-Windows-TaskScheduler/Operational`、System 事件的时间线互相印证；任务历史关闭、日志滚动、权限不足和通道不可读分别处理。
8. **调度服务与系统层**：`Schedule` 服务状态、操作系统事件与资源/登录会话状态；服务故障与任务错误分开，不把 Schedule 服务停止误判为触发器错误。

### 4.2 交叉验证表

| 证据组合 | 可支持的判断 | 不能单独支持的判断 | 必补证据 |
|---|---|---|---|
| 任务存在 + State=Ready + 所有触发器 Enabled | 配置层面可调度 | 一定按时运行、动作一定成功 | 条件/设置、身份、动作、历史/事件 |
| State=Running + LastRunTime 接近现在 | 任务当前处于运行态或上次运行仍在进行 | 动作目标仍在运行且结果正常；不代表无卡死 | `LastTaskResult`、Schedule 事件、动作目标状态、超时设置 |
| LastTaskResult=0 + LastRunTime 是几周前 | 上次记录的结果码为 0 | 任务近期正常运行或当前配置正常 | 上次运行时间、触发器计划、历史/事件窗口 |
| `NextRunTime` 为空 + State=Ready | 当前没有可计算的下一次运行时间 | 任务损坏或触发器一定错误 | 触发器时间边界、条件、任务/触发器启用状态、错误信息 |
| 任务 Enabled 但触发器全部禁用 | 任务容器启用、调度入口被关闭 | 整个任务被禁用或触发器时间/条件有问题 | 每个触发器 Enabled 与任务 State 分别列证据 |
| 无 TaskScheduler Operational 事件 | 当前窗口/权限/通道内未取得事件 | 任务从未运行；任务失败或成功 | 历史设置、通道存在性、权限、时间窗、System/应用事件 |
| LastTaskResult=0 + 无最近事件 | 结果字段为 0 | 任务成功运行或配置一致 | LastRunTime、任务历史、事件时间窗；必要时标不确定 |
| `Author=Admin` + `Principal=SYSTEM` | 创建者与执行身份不同 | 任务恶意或安全；Author 等于执行身份 | Principal/LogonType、任务路径、来源/签名（provenance） |
| `\Microsoft\Windows\...` 路径 | 属于系统命名空间路径 | 绝对安全、无第三方/OEM 任务 | 来源、签名、路径/动作、当前状态、安全审计分流 |
| 任务文件签名有效 | 程序来源/篡改状态有签名线索 | 行为安全、任务配置正确 | 来源归属、动作/参数、事件与结果 |
| Schedule 服务 Stopped | 调度服务未运行，可解释"没有调度" | 任务不存在、触发器配置错误、动作失败 | 服务状态、服务事件、任务/触发器、可恢复状态 |
| 条件设置（电池/网络/空闲）不满足 | 任务即使启用也可能不启动 | 条件一定是唯一根因或触发器错误 | 触发器时间、条件证据、事件/结果链 |
| 包装器退出码 0 + 目标事件失败 | 外层包装器可能吞错 | 任务真正成功；内层脚本一定失败 | 内层目标日志/事件、包装器行为、provenance 证据 |

### 4.3 结论写法与不确定性

- 每一条结论至少附一条可复核证据（字段/事件/命令及时间），写明证据来源和样本窗口。
- "已证实"只用于实际读取到的事实；"推测"单独成段；"未测/未检查/无权限/工具缺失"不得并入正常项。
- 一个字段有多个合理解释时，按最可能、备选两种并列，给出下一步只读补证；不要为了给出单一答案而忽略矛盾。
- 事件 ID 和 `LastTaskResult` 的错误类别指向应与实际系统版本和动态测试校准；当前静态实现不把未经验证的映射写成定论。
- 任务路径、名称、用户名、参数、主机名等含身份信息的内容按 `<redacted>` 或稳定别名输出。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

> 本技能在 L0 中只读、只输出提案；实际写入由 `ops-change-safety` 组织，并按本节重新分级。与 `ops-change-safety` 或其他技能分级冲突时取更严格者。

### 5.1 分级表

| 级别 | 计划任务相关典型动作 | 要求与退出条件 |
|---|---|---|
| **L0** | 查询任务、XML、触发器、动作、身份、设置、事件、Schedule 服务状态；写脱敏报告/受控证据 | 默认授权；任务存储、系统状态或服务保持只读；不得调用任务写入/启停/注册接口 |
| **L1** | 受控证据导出：完整任务 XML 快照、当前状态/结果 JSON、事件摘要、变更前备份清单和哈希 | 过 `ops-change-safety` 的变更准备；记录路径/ACL/哈希/清理计划；任务状态保持原样 |
| **L2** | 单个非系统、非管理面、可快速回退的任务启用/禁用或等价低影响单对象运行期操作（整段变更须有 XML 备份） | 过三道闸门；说明中断/触发中断和影响；禁止批量/通配；立即复验；系统/关键任务不在 L2 |
| **L3** | 修改单个任务的触发器、动作、运行身份、条件/设置、路径、重启/并发策略，或注册/注销单个任务 | 变更单、完整 XML 备份、影响范围、回滚与复验；一次一张变更单，改完复验后再申请下一张 |
| **L4** | 系统/安全/更新/登录链/远程管理面相关任务、SYSTEM/Administrator/最高权限任务、批量/通配/删除、清空或篡改任务历史/日志、TaskCache/注册表写入、无带外控制的远程变更 | 高危拦截；用户复述目标与风险；带外控制台；已验证 VM 快照或恢复点；可取消延时回滚计划按现场制度确认；默认只给人工步骤或提案 |

### 5.2 三道闸门

1. **核对校验**：先写实际值（任务 XML/任务状态/触发器/身份/动作/条件/证据），不采用"按理说"或推测；校验目标对象精确到 `TaskPath + TaskName`，并说明当前平台/版本边界。
2. **危险操作确认**：用五行变更单说明**定级、目标、动作、影响面/窗口、备份/回滚/复验**，并增加独立风险行；对 L2/L3/L4 说明可能中断、影响后续触发和恢复条件。
3. **人工最后授权**：L2/L3/L4 在得到本次明确授权前保持只读；之前说过"可以"、管理员权限、UAC、签名有效均不替代本次授权；授权只覆盖该精确对象和动作。

与 `ops-change-safety` 的关系：本技能只生成单任务提案和分级；正式执行前加载 `ops-change-safety` 复核并保留它的回滚模板和授权记录。

### 5.3 高危确认与停止条件

- 目标为系统/安全/更新/登录/管理面任务（例如登录链、远程访问、更新相关任务）、身份为 SYSTEM/Administrator/最高权限、涉及登录/启动/网络暴露面、批量/通配/删除任务时，立即停止自动操作，只输出 L4 提案。
- 用户须复述任务路径/名称与风险并明确回复 `确认执行 L4 <对象>`（或按现场制度双人确认）；回复不精确或缺少对象时保持待确认。
- 出现以下任一情况时保持待确认：目标/路径/XML 在核对后变化；没有带外入口；没有可验证快照/可取消延时回滚；凭据无法验证；任务影响范围或触发窗口不清。
- L4 默认不提供批量处理、通配符操作、自动删除或日志清理；人工步骤必须逐对象、可回滚、可复验。
- L2 也不包括 `\Microsoft\Windows\` 系统任务、服务器管理/远程访问任务、密码登录类型且凭据不可验证的任务。

### 5.4 变更提案最小字段

- 任务：完整 `TaskPath + TaskName`、当前 State、当前相关字段值、目标值。
- 影响：触发行为、运行账户/上下文、可能中断的运行、依赖任务/服务、网络/远程管理面。
- 备份：XML 快照路径与 SHA256、当前状态/结果快照、Schedule 服务状态、事件摘要。
- 回滚：逆操作或按 XML 重注册、凭据可用性限制、快照恢复步骤。
- 复验：字段比对、触发窗口、LastTaskResult/NextRunTime/事件检查、残留清理。
- 风险：L1–L4 级别、高危确认文本、带外控制台、快照名 `pre-win-scheduler`、停止条件。

---

## 6. 远程/管理面保护与变更顺序

1. 先完成 L0 基线（至少 G0 环境、G1 任务、G2 触发器、G3 动作、G4 身份、G5 条件、G6 事件），未完成前不进入任何修改提案。
2. 判断目标任务是否可能影响 RDP、SSH、WinRM、VPN、网络管理、登录/启动链、安全客户端、更新或当前远程会话；有影响时先确认带外控制台/现场替代入口，没有时保持 L0/L1。
3. 在变更前导出完整 XML、当前状态、触发器、动作、身份、设置、LastRun/LastTaskResult/NextRun、关键事件和哈希；写明快照名 `pre-win-scheduler` 或后继名称。
4. 以精确 `\TaskPath\TaskName` 生成**单任务**变更单；禁止批量或通配符操作；同一时间只处理一张 L2/L3 变更单。
5. L3/L4 需要可验证 VM 快照、独立于当前会话的可取消延时回滚计划、停止条件和带外恢复路径；远端/管理面不能只靠当前连接。
6. 变更后按第 7 节复验；没有复验证据时只写"变更已执行，复验未完成"，不能写"已修复"。
7. 本技能不代替 `ops-win-service-manager` 启停 Schedule 服务，也不代替 `ops-change-safety` 执行变更；只输出门禁决策、提案与证据。
8. 修改任务前若发现当前连接正是任务依赖的登录链/远程入口，优先使用 VM 快照作为恢复点，禁止在单会话中连续修改多个入口。

---

## 7. 备份、回滚与复验

### 7.1 备份对象（L1 起）

备份目录示例：`%ProgramData%\ops-win-scheduler\backups\<UTC>-<ID>\`，使用管理员/系统 ACL 或用户明确指定的安全目录，并记录目录、ACL、哈希和清理计划。

- 目标任务完整 XML：`Export-ScheduledTask` 快照原样保存，计算 SHA256；XML 中敏感参数在公开报告里替换为 `<redacted>`。
- 当前快照：`TaskPath`、`TaskName`、`State`、`Author`、`Principal`、`Triggers`、`Actions`、`Settings`、`LastRunTime`、`LastTaskResult`、`NextRunTime`、`NumberOfMissedRuns`。
- 环境快照：`Schedule` 服务状态、相关事件摘要、当前日期/时区、操作系统版本、执行用户/权限级别。
- 变更材料：变更单、命令记录、备份清单（hash）、回滚/复验命令和已知盲区。
- 原始证据进入受控目录；报告与聊天只保留最小必要脱敏证据；未知密文、密码或凭据不进入公开报告。

### 7.2 回滚原则

- **任务启用/禁用状态**：按原状态执行逆操作，并重新读取 `State` 复验；原状态未知时停止操作。
- **触发器/动作/身份/设置/路径**：用已备份 XML 按原样重新注册（`Register-ScheduledTask -Xml` 或现场等价流程）；比较变更涉及字段和关键字段。
- **Password 登录类型**：若原始凭据不可回放，停止自动化，按 L4/快照恢复处理；不得尝试读取、猜测或重置密码。
- **注销/删除保护**：本技能默认不执行 L4 删除；需要时由人工按精确备份、快照和复合授权处理。
- **快照恢复**：VM 快照优先于逐项手工回滚；但快照不自动覆盖卷外状态或 LSA 等系统状态，恢复前后仍需核对。
- 任何回滚都要记录时间、执行人、命令、输出、结果与未完成项；无法确认回滚成功时保留为待处理。

### 7.3 复验标准

- 任务 XML、State、触发器/动作/身份/设置及关键字段与预期一致；可使用备份 SHA256 核对未变更的字段。
- 目标动作在可等待的触发窗口内按预期执行；如果尚未到验证窗口，明确写"未到验证窗口"，不写成功。
- `LastRunTime`、`LastTaskResult`、`NextRunTime` 和 TaskScheduler Operational/System 事件时间线一致或给出合理解释；不出现新的未解释失败事件。
- 无新增临时任务、临时账户、测试目录、夹具和备份残留；测试环境恢复 `pre-win-scheduler` 快照并记录恢复结果。
- 无权限、工具缺失、未检查、超时或部分完成项保留在报告中；未完成复验不标记成功。

---

## 8. 报告与变更提案

### 8.1 只读报告

报告命名：`scheduler-WIN-<DATE>.md`（或 `scheduler-<TAG>-<DATE>.md`）；`<TAG>` 不含用户名、完整主机名或真实邮箱；报告正文最小必要脱敏，原始证据与报告分离。

报告结构：

1. 一句话结论（方向 A–I + 证据 + 盲区 + 下一步）。
2. 环境与权限：OS/构建、PowerShell、时区/日期、当前权限、工具可用性、Schedule 服务、平台边界（Windows 11 未实测、Server 未覆盖）。
3. 目标任务：精确 `TaskPath + TaskName`、State、Author、是否找到/是否精确匹配；脱敏说明。
4. 故障判定（方向 A–I）与逐层分析：任务/触发器/条件/身份/动作/历史/事件/服务。
5. 状态矩阵：G0–G8、关键子项、8 个统一状态、汇总优先级、未检查原因。
6. 证据索引：命令、时间、退出码、证据文件、SHA256；原始 XML/参数只列脱敏必要字段。
7. 未检查/无权限/工具缺失/超时或部分完成清单；说明补证所需权限或后续步骤。
8. 只读下一步：按优先级给出补证命令或分流对象。
9. 如需要变更：单独输出五行变更单、风险行、L1–L4 等级、备份/回滚/复验、`pre-win-scheduler` 快照与带外要求。

### 8.2 变更提案（与只读报告分开）

- 必须精确到 `TaskPath + TaskName`；禁止"所有任务""计划任务文件夹"等模糊对象。
- 必须列出当前值与目标值、影响范围、触发窗口、当前运行状态、XML 备份路径和 SHA256、回滚步骤、复验步骤、停止条件。
- L3/L4 必须有变更单编号、带外控制台、可验证 VM 快照和可取消延时回滚计划；L4 必须提供人工步骤或提案，不自动执行。
- 任何 L2–L4 提案在人工最后授权前都只是提案，不修改任务存储、系统状态或服务。

---

## 9. 常见误判（24 条）

1. 看到任务 `Enabled` 就认为会按时触发，忽略触发器禁用、时间边界或条件不满足。
2. `LastTaskResult=0` 就认定任务正常，忽略 `LastRunTime` 可能很久以前，且没有最近执行。
3. 把 `LastTaskResult`（任务调度状态码/HRESULT）当应用进程退出码或唯一根因。
4. 看到 `State=Running` 就认为动作成功；运行中或卡死也会停留在这个状态。
5. 没有 TaskScheduler 事件就认定任务从未运行；历史可能关闭、日志滚动、权限不足或通道不可读。
6. `NextRunTime` 为空就认定任务损坏；任务可能没有下一次触发、被禁用或只在条件满足时才计算。
7. `State=Ready` 就认为触发器条件已满足；Ready 不等于下一次运行一定会发生。
8. 任务启用与触发器启用混为一谈，忽略“触发器全禁用但任务本身 Enabled”。
9. 忽略 `RunOnlyWhenUserLoggedOn` / InteractiveToken 对登录会话的要求，把登录用户退出后的未运行当配置错误。
10. 把 `Author` 当成运行身份；`Principal.UserId` / `GroupId` 才是执行上下文。
11. 混淆 Password、S4U、InteractiveToken 等 LogonType，忽略密码变更/账户禁用后任务静默失败。
12. 把 StartBoundary、日历/重复时间按本地时间或 UTC 混读，忽略时区偏移。
13. 忽略 DST 或系统时区变化，错误解释 `NextRunTime` / `LastRunTime`。
14. 把随机延迟（RandomDelay）或 `StartWhenAvailable` 误判为配置错误或任务迟到。
15. 忽略电池、网络、空闲、WLAN/以太网等条件分支，用“应该运行”替代条件证据。
16. 混淆 `MultipleInstances` 的 Parallel / IgnoreNew / Queue / StopExisting，把重复/跳过都归因于触发器。
17. 忽略包装器（cmd/powershell/rundll32/wscript）的退出码掩盖了真实目标失败，只看外层 0。
18. 看到 COM Handler 没有 EXE 路径就认定动作缺失，忽略 ComHandler ClassId 解析。
19. 把 `schtasks /query` 的中文/本地化列名当稳定的结构化输出，解析错列导致误判。
20. 只因为任务位于 `\Microsoft\Windows\...` 就认定绝对安全；该路径也可能存在 OEM/第三方任务。
21. 文件有有效签名就认定行为安全；签名只能证明来源/篡改状态，不单独验证行为。
22. 忽略 Schedule 服务停止、服务异常或事件通道缺失而把任务问题归因于触发器/动作。
23. 把无权限/读不到 XML/事件当成“任务不存在”或“任务被篡改”；无权限只能作为盲区。
24. 看到一次失败就改触发器或身份，未先确认失败是条件、身份、动作还是观测窗口导致。

---

## 10. Windows 基线与环境约束

| 项目 | 本技能基线 | 未覆盖/边界 |
|---|---|---|
| 目标平台 | Windows 10/11 桌面版 | Windows Server 2022/2025 未覆盖，不按桌面结果外推 |
| PowerShell | Windows PowerShell 5.1 兼容优先 | PowerShell 7 可用时保持同一语义，不依赖 7 专属语法 |
| 时间/时区 | 以当前系统本地时区和 DST 状态解释触发器与 `NextRunTime` | 多时区跨机/远程调度不在覆盖范围 |
| 当前实测环境 | Windows 10 Enterprise LTSC 2019（build 17763），2026-12-25 W-05 管理员 PS5.1、Session 0 | 无 Windows 11 镜像；Windows 11 未实测；无标准用户；Operational 通道禁用；T11/T12（P1）未执行；动态结果部分完成、未全量 PASS |
| 权限 | 标准用户/管理员分别记录 | 不尝试提权；读不到的任务 XML/身份/事件记无权限或盲区 |
| 任务历史 | TaskScheduler Operational 与 System 事件 | 历史关闭、日志滚动、通道缺失或清理导致证据不足 |
| 调度服务 | `Schedule` 服务只读查询 | 不由本技能启停/恢复服务；服务问题交 `ops-win-service-manager` |
| 数据/凭据 | 不读取动作脚本正文、密码、凭据库或 LSA secret | 密码是否仍有效无法在 L0 验证，保留不确定/无权限 |
| 行为安全 | 只描述来源/签名/归属线索 | 恶意定性交 `ops-win-security-audit` / `ops-win-adware-audit` / provenance |
| 远程操作 | 仅本机 | 不连接远程主机、不读远程账号/凭据、不远程创建或修改任务 |

### 10.1 权限与可见性

- 管理员会话看到的任务集合与 XML 可能比标准用户完整；报告必须写当前令牌/提升状态，不能用标准用户读不到的项推断任务不存在。
- 受保护任务、其他用户任务、`SYSTEM` 任务可能需要更高权限；读受限时保留 `无权限`，不尝试绕过 ACL/UAC。
- `Get-ScheduledTask -ErrorAction SilentlyContinue` 会掩盖部分错误；应对关键查询记录错误并区分"命令成功但空集"与"命令失败"。
- 事件通道可能被策略、日志服务或保留策略影响；事件缺失只作为证据不足，不能作为任务未运行的定论。

### 10.2 版本与动态测试边界

- 当前没有 Windows 11 镜像，Windows 11 未实测；所有 Windows 11 行为、UI 差异和新字段均须在获得授权后用隔离 VM 验证。
- Server 2022/2025 的任务路径、默认任务、组策略和服务依赖不同，本技能只标未覆盖。
- 静态自检只能证明文件/计数/菜单/断言一致，不等于 T01–T14 动态验收；动态结果以矩阵 §8 实际回填为准。
- 每个动态用例须记录 VM 标识、OS/构建、时区、权限会话、快照名、开始/结束时间、探针数、耗时和证据 SHA256。

---

## 11. 与其他技能的衔接

| 问题或阶段 | 交接技能 | 交接内容 |
|---|---|---|
| 需要任务来源、L1–L5 家族、签名、套壳剥离、活跃进程/服务关联 | `ops-win-task-provenance` | 已有任务名/路径、复用报告、待查家族；本技能不重复全量来源采集 |
| 整机卡顿、资源占用、启动慢、自启聚合 | `ops-win-perf-triage` / `ops-win-host-triage` | 任务性能线索、触发时间与资源样本；不互相替代 |
| 任务动作导致进程卡死、高 CPU/内存或需结束进程 | `ops-win-process-manager` / `ops-win-process-provenance` | 目标 PID/进程树/风险边界，另行门禁 |
| 任务依赖/被依赖的服务异常、Schedule 服务恢复 | `ops-win-service-manager` / `ops-win-service-provenance` | 服务状态/依赖/恢复策略；本技能只读 Schedule 服务状态 |
| 更新相关任务/补丁后异常 | `ops-win-update-rescue` | 更新计划任务线索、LastTaskResult 与更新事件 |
| 高权限任务、持久化、可疑安全暴露面 | `ops-win-security-audit` | 安全基线证据与风险列表；本技能不给定恶意定性 |
| 可疑软件/残留/推广任务 | `ops-win-adware-audit` | 可疑任务清单与线索；签名/来源证据按需补充 |
| SMB 共享/ACL 任务之外的文件访问异常 | `ops-win-share-acl` / `ops-win-net-rescue` | 网络路径/ACL 证据；任务动作目标路径问题留在本技能 |
| 需要变更任务状态、触发器、身份、动作、条件或注册信息 | `ops-change-safety` | 单任务变更单、L1–L4 分级、三道闸门、回滚/复验、人工授权 |
| 形成正式事件报告 | `ops-incident-report` | 已脱敏结论、证据索引、范围与盲区 |
| 预设/菜单/工具/断言本身的问题 | `ops-tool-selfcheck` / `ops-bug-triage` | 宿主/预设环境快照与脱敏报告；不混入任务诊断 |

交接时保留：已取得证据的索引、精确任务路径/名称、状态与盲区、未验证假设；不要传递未脱敏的用户名、完整主机名、密码、令牌或原始 XML 敏感片段。

---

## 12. 测试摘要与引用

- 独立测试矩阵：`docs/win-scheduler-test-matrix.md`（8 节，T01–T14；含 T13 账户/SID 与任务过滤事件、T14 查询边界；本技能静态实现阶段创建）。
- 当前状态：2026-12-25 W-05 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（实际快照 `pre-win-update-rescue`，预设 `pre-win-scheduler` 不存在），**部分完成、未全量 PASS**；无标准用户、Operational 通道禁用、未构造合成任务/夹具，T11/T12（P1）未执行；Windows 11 未实测，Server 2022/2025 未覆盖；逐项结果见矩阵 §8。
- 静态自检不等于动态验收，不能在矩阵中预填 PASS；动态测试须在经单独授权的隔离 Windows VM 上执行，保存快照、证据和缺陷记录。
- 只读验证命令设计应始终遵守：90 秒总预算、顶层探针 ≤60、G0–G8 分组预算、输出截断、对象上限、`<redacted>` 脱敏与 8 个统一状态。

### 12.1 引用

- 方案与盘点：`H:\DSH\开发日志\dsh-ops-preset-阶段3下一项-计划任务管家盘点与方案-2026-12-22_0555.md`（实现时以本技能正文为准）。
- 任务来源与签名：`OPSskill/win/ops-win-task-provenance/SKILL.md` 与 `tools/win-provenance.ps1`（本技能不修改这些文件）。
- 变更门禁：`OPSskill/common/ops-change-safety/SKILL.md`（三道闸门、回滚模板与 L1–L4 规则）。
- 相近测试矩阵：`docs/win-process-manager-test-matrix.md`、`docs/win-share-acl-test-matrix.md`（沿用 8 节结构和证据字段）。
- 主机基线：`README.md`、`docs/HANDOFF.md`、`docs/RECOVERY_CONTEXT.md` 的当前版本与技能计数（本技能落地后为 27 份；common 4 / win 18 / linux 5；Windows 视图 22、Linux 视图 9、allskill 27）。
- 平台边界：Windows 10/11 桌面；Windows Server 2022/2025 未覆盖；当前无 Windows 11 镜像，Windows 11 未实测；W-05 已在 Win10 管理员 PS5.1、Session 0 上部分执行（未全量 PASS），W-P1-01（T11/T12）仍未执行。

### 12.2 最小证据包

每次报告或动态用例至少保存以下脱敏摘要（原始证据放受控目录）：

| 项目 | 内容 | 备注 |
|---|---|---|
| 任务标识 | `TaskPath`、`TaskName`（敏感时别名/脱敏） | 精确匹配；禁止只看 TaskName |
| 状态 | Task State、触发器 Enabled、NextRunTime、LastRunTime、LastTaskResult、NumberOfMissedRuns | 发现矛盾时保留两侧证据 |
| 触发器 | 类型、StartBoundary、EndBoundary、重复/延迟、时间边界、时区/DST | 只留判定所需 XML 节点 |
| 身份 | Principal、GroupId、LogonType、RunLevel（按脱敏规则） | 与 Author 分开；不读密码 |
| 动作 | 类型、目标 basename、工作目录、是否存在、COM ClassId | 参数与敏感字段 `<redacted>` |
| 设置 | 电池/网络/空闲、ExecutionTimeLimit、MultipleInstances、RestartCount/Interval | 仅记录与当前问题相关的字段 |
| 事件 | 时间窗、通道、EventID、Provider、截断状态 | 不把无事件当作没运行 |
| 服务 | Schedule 服务状态/启动类型 | 服务问题分流 |
| 证据 | 命令、退出码、耗时、文件哈希、截断标记、权限上下文 | 静态自检与动态验收分开 |

### 12.3 变更前最小检查表

- [ ] 已精确确认 `TaskPath + TaskName`，并保存完整 XML 与 SHA256。
- [ ] 已读取当前 State/触发器/动作/Principal/设置/LastRunTime/LastTaskResult/NextRunTime。
- [ ] 已确认目标是否为系统/安全/更新/登录链/远程管理面任务（若是先按 L4 处理）。
- [ ] 已确定当前连接是否受影响，是否有带外控制台/现场入口。
- [ ] 已按 `pre-win-scheduler` 检查快照/恢复点和可取消延时回滚条件。
- [ ] 已写出五行变更单、风险行、回滚和复验标准。
- [ ] 已加载 `ops-change-safety` 并知道需要本次人工最后授权。
- [ ] L0 只读阶段保持任务存储、Schedule 服务、账户和系统配置原样；未执行 EXEC、脚本或任务启动。

---

## 附录 A：只读诊断速查（命令模板）

> 下列模板用于规划和报告；执行前按 5.1 只读白名单、预算、超时和脱敏规则裁剪。模板中的占位符必须在实际运行时替换为精确值；没有证据的字段保持空白并标状态，不用猜测填充。

```powershell
# A. 目标任务精确查询
$taskPath = '<TASK_PATH>'
$taskName = '<TASK_NAME>'
$task = Get-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction SilentlyContinue
$info = Get-ScheduledTaskInfo -TaskName $taskName -TaskPath $taskPath -ErrorAction SilentlyContinue

# B. 触发器与设置摘要
$task.Triggers | ForEach-Object {
    [pscustomobject]@{
        TriggerType = $_.CimClass.CimClassName
        Enabled = $_.Enabled
        StartBoundary = $_.StartBoundary
        EndBoundary = $_.EndBoundary
        Delay = $_.Delay
        TimeZone = $_.TimeZone
    }
}
$task.Settings | Format-List *

# C. 身份（输出前对敏感值脱敏）
$task.Principal | Select-Object UserId,GroupId,LogonType,RunLevel,DisplayName

# D. 动作（禁止执行目标；Arguments/Data 输出为 <redacted>）
$task.Actions | ForEach-Object {
    [pscustomobject]@{
        ActionType = $_.CimClass.CimClassName
        Execute = $_.Execute
        Arguments = '<redacted>'
        WorkingDirectory = $_.WorkingDirectory
        ClassId = $_.ClassId
        Data = '<redacted>'
    }
}

# E. 有界事件窗口
$since = (Get-Date).AddDays(-7)
Get-WinEvent -FilterHashtable @{
    LogName = 'Microsoft-Windows-TaskScheduler/Operational';
    StartTime = $since
} -MaxEvents 30 -ErrorAction SilentlyContinue |
    Select-Object TimeCreated,Id,ProviderName,LevelDisplayName,Message
```

### A.1 证据裁剪策略

- 先查任务清单和精确任务；只有任务名称/路径匹配后才读完整 XML 深挖（最多 8 个目标）。
- 触发器、动作、身份、设置中任一字段读不到时，把该子项标 `无权限` 或 `不确定`，继续完成其他只读组，不因一个字段停止全部报告。
- 事件超过 30 条时保留最相关的时间窗和字段，报告写 `[truncated: events>30]` 与时间范围；不把截断结果称作完整历史。
- 任务清单超过 200 条时优先目标任务的精确查询，清单统计用总数/路径分组，其他任务不深挖。
- 结束前核对是否还有剩余预算；预算不足 8 秒时停止启动新组，汇总已完成项，把未执行项标 `未检查`。

---

## 附录 B：常见调度状态码读取口径（保守）

- `LastTaskResult=0` 仅表示最近一次任务调度器记录的结果码为 0；必须结合 `LastRunTime` 判断是否为近期运行，并结合动作目标/事件确认结果。
- 任务调度状态码（如 `0x41301` Running、`0x41303` Never Run 等）与应用程序退出码分开解释；具体映射以当前系统实际 `Get-ScheduledTaskInfo`、TaskScheduler 事件和微软文档校准。
- 非零结果码不能直接等同某个应用错误；先确认是调度器层面的结果还是任务动作退出码，再判断身份、动作、条件、超时或事件链。
- 没有事件、历史关闭、权限不足时写 `不确定`/`无权限`/`未检查`，不以结果码单独编造根因。

---

## 附录 C：静态与动态测试分离

- 静态阶段验证：YAML frontmatter、12 节结构、`G0–G8`、90 秒/60 探针、8 状态与优先级、24 条误判、L0–L4 与三道闸门、脱敏/截断/证据边界、与技能路由/计数/矩阵引用的一致性。
- 动态阶段验证：在 `pre-win-scheduler` 快照的隔离 Windows 10/11 VM 上执行 T01–T14，记录实际探针数、耗时、事件 ID、错误码、权限与证据；当前静态阶段不得预填动态 PASS。
- 动态测试中如发现静态设计偏差，先记录缺陷与边界，再修订技能/矩阵；不得用静态自检掩盖动态失败。


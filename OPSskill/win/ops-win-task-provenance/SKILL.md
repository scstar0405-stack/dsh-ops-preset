---
name: ops-win-task-provenance
description: "Windows 专属只读任务计划程序追源（T1–T5）：用于“任务计划程序追源／计划任务溯源／定时任务排查／为什么总自动唤醒／谁在后台定时拉起／计划任务都是干嘛的／task provenance”等问题。调用 tools/win-provenance.ps1 -Mode Task 读取全量计划任务、XML 触发器与动作、ComHandler 注册表解析、套壳剥离后的真实目标、目标验签与当前活跃进程/服务关联，按 T1–T5 解释，不禁用、不删除、不修改任何计划任务。"
---

# Windows 任务计划程序追源（只读剖析）

## 定位

把 Task Scheduler 里的全部计划任务翻译成：**这个任务属于哪个软件、靠什么触发（登录延迟 / 解锁 / 空闲 / 周期 / 事件）、实际跑的是哪个真实二进制、带不带静默参数、现在有没有把进程或服务拉起来，以及它属于 T1–T5 哪一级**。很多软件关掉常规开机自启后，仍会通过计划任务在登录后、解锁时、空闲时、网络事件或每小时静默唤醒后台，本技能就是为这类“没开软件却总被拉起”的问题准备的只读追源。

本技能只读分析，不承担禁用（Disable）、删除（Unregister）、修改任务 XML、改触发器、改注册表、启停服务或结束进程的动作。进程侧交给 `ops-win-process-provenance`，服务侧交给 `ops-win-service-provenance`，性能采样交给 `ops-win-perf-triage`，可疑驻留线索交给 `ops-win-adware-audit`；需要变更时一律先交付只读结论，再按 `ops-change-safety` 确认。

## 触发词与加载边界

用户出现下列任一意图时加载：

- 中文：`任务计划程序追源`、`计划任务溯源`、`定时任务排查`、`为什么总自动唤醒`、`谁在后台定时拉起`、`计划任务都是干嘛的`、`多出来的计划任务`、`开机后自己弹出来`、`解锁后又启动`、`每小时唤醒`、`计划任务里都是什么`。
- 英文：`task provenance`、`what are these scheduled tasks`、`why is this app launching itself`、`scheduled task audit`、`task scheduler wake-up`、`unexpected scheduled tasks`。
- `进程溯源`、`服务溯源`、`卡顿揪凶`、`流氓清道夫` 在需要“计划任务归属与触发条件解释”时可转交；转交后仍按本技能执行。
- 用户明确说“帮我把这个任务关了/删了”时，本技能只给只读证据与人话版影响；实际动作用 `ops-change-safety` 的计划任务流程，先复述任务路径、触发器、动作、影响与回滚，再按闸门确认。

## 只读红线（硬护栏）

1. **L0 只读**：绝不禁用（Disable）、不删除（Unregister）、不修改任何计划任务；不执行 `Disable-ScheduledTask`、`Enable-ScheduledTask`、`Unregister-ScheduledTask`、`Register-ScheduledTask`、`Set-ScheduledTask`、`Start-ScheduledTask`，也不执行 `schtasks /change`、`/delete`、`/create`、`/disable`、`/run`。
2. **不写任务存储**：不改任务 XML、不写注册表、不启停服务、不结束进程、不修改文件权限。
3. **只跑采集器**：只运行 `tools/win-provenance.ps1 -Mode Task`，只写诊断报告（`-Output` / `-RawOut` 到临时目录或工作区报告目录），不写系统目录。
4. **用户要求清理时交 `ops-change-safety`**：复述任务路径与名称、当前状态、触发条件、动作目标、影响与回滚方案，按 L2 闸门取得确认后才由那个流程处理；本技能不代为执行，也不把“用户问能不能关”当作授权。
5. **不运行未知目标**：不执行从任务动作里发现的二进制或脚本，不把文件上传到外部服务，不把任务 XML 里的脚本内容原样执行。
6. **不回显凭据**：输出不回显 Token、PAT、密码、连接字符串或其他凭据；动作参数里的敏感值需脱敏。
7. **权限不足只记盲区**：普通权限读不到 XML 或目标路径时如实写“读不到”，不把权限缺口当成可疑证据。

## 配套工具

包根下的 `tools/win-provenance.ps1`（Windows PowerShell 5.1；C# 辅助在 `tools/win-provenance-helper.cs`）。`-Mode Task` 采集包含：

- **全量任务与状态**：遍历 `\Microsoft\` 与全部非 Microsoft 路径（含禁用任务），提取 `TaskPath`、`TaskName`、`State`（Ready / Running / Disabled / Queued / Unknown）、`Author`、`Description`、`Principal`（运行账户与 `RunLevel` 最高权限）、`LastRunTime`、`LastTaskResult`（翻译成十六进制错误码）、`NextRunTime`。
- **触发器深度还原**：直接解析每个任务的 XML——`BootTrigger`、`LogonTrigger`（含 `Delay`）、`SessionStateChangeTrigger`（如 SessionUnlock 解锁、SessionLock 锁屏、RemoteConnect 远程连接、RemoteDisconnect）、`IdleTrigger`、`TimeTrigger` / `CalendarTrigger`（含 `Repetition.Interval` 与 `Duration`）、`EventTrigger`（订阅的日志通道与 EventID）；并生成人话版触发条件翻译。
- **动作与套壳拆解**：`ExecAction` 的 `Command`（Path）+ `Arguments` + `WorkingDirectory`，以及 `ComHandlerAction` 的 `ClassId`——工具会查注册表的 `InprocServer32` / `LocalServer32` 解析出真实 DLL / EXE；对 `cmd.exe` / `powershell.exe` / `rundll32.exe` / `wscript.exe` / `mshta.exe` 等套壳会继续剥离出真实目标二进制与参数。
- **验签与存在性**：对全部解析出的真实目标路径做唯一去重后批量 Authenticode / 目录签名校验与缓存，标记文件是否存在（识别已卸载软件遗留的失效目标/僵尸任务）、签名状态、签发者厂商与产品。
- **当前激活关联**：把任务的目标路径与当前运行 PID、已启动 Windows 服务（含 ServiceDll）比对，并合并任务自身 `State=Running`，给出“该计划任务当前已拉起活跃进程/服务”的证据（`activeSummary`）。
- **分级与摘要**：按 T1–T5 计数、按软件/厂商家族折叠；提取静默参数（如 `/silent`、`--background`、`--minimized`、`/b`、`-WindowStyle Hidden`、`--headless`）。
- **盲区**：权限读不到的任务、被 `-SkipScheduledTasks` 跳过的采集、XML 解析失败与未解析的套壳/COM 目标都会记录。

普通权限可读取多数非受保护任务；管理员权限能补受保护任务的 XML 与路径细节。`PathUnavailable` 或权限缺口不等同于可疑。

定位包根：在 DSH profile 下的 `node_modules\dsh-ops-preset`，或在 profile 目录用 `node -e "console.log(require.resolve('dsh-ops-preset/package.json'))"` 取路径后取目录。将 `<PACKAGE_ROOT>` 替换为真实包根。

### 推荐运行

```powershell
$report = Join-Path $env:TEMP ("task-provenance-{0}.md" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "<PACKAGE_ROOT>\tools\win-provenance.ps1" -Mode Task -Format Markdown -Output $report -Quiet
```

结构化分析改用 `-Format Json`；需要保留 T1–T3 的完整明细与原始 XML 时加 `-RawOut "<临时>\task-raw.json"`。`-Mode All` 会同时输出进程（L1–L5）、服务（S1–S5）与任务（T1–T5）三节。只有排障时才加 `-SkipScheduledTasks` 或 `-SkipNetwork`，一旦使用要在盲区里注明。

- 报告含采样耗时、管理员状态、盲区、T1–T5 计数与分组；先看这些，再读 T4/T5 详情。
- 只读报告文件，不把长报告原样刷屏；需要对比时保留本轮原始报告，不覆盖已有文件。
- 实测耗时按工具输出照实写，不把未测到的时间写成目标值。

## 执行流程

1. **声明范围**：只读任务计划程序追源；不禁用、不删除、不修改任何计划任务。
2. **运行采集**：确认退出码与报告存在；失败就报告 stderr 的失败阶段，不编造结果。
3. **读总览**：总任务数、启用/禁用数、`\Microsoft\Windows\` 原生任务数、第三方任务数、T1–T5 分布、分组折叠结果、盲区、管理员状态与采样耗时。
4. **先看 T1–T3**：折叠摘要处理，不逐条刷屏；T2 要标明硬件/安全厂商归属，T3 要说明属于哪个常用软件、更新频率是否低频。
5. **重点拆解 T4**：逐个（或逐家族）给软件归属、**人话版触发条件**（例如“用户登录后延迟 2 分钟拉起”“每次解锁屏幕触发”“电脑空闲 10 分钟唤醒”“每 30 分钟静默轮询”）、静默参数、真实目标与签名、**当前是否已把对应进程/服务拉起**（activeSummary）、**人话版关闭指引**（去哪个软件设置关，或如何在任务计划程序 `taskschd.msc` 定位到 `\路径\任务名`）。
6. **重点核验 T5**：逐项给出完整 XML、任务路径/名称、触发器与动作、真实目标路径与存在性、签名与厂商、`LastTaskResult`、为什么进入 T5 与只读核验建议；区分“卸载残留僵尸任务”和“签名正常但归属未知”。
7. **交叉核对**：任务动作目标与当前进程/服务、最近运行结果、触发器与事件订阅是否互相印证；单个任务列表不足以判断“多出来的”。
8. **交付**：按下方模板输出，给下一步交接建议；用户若要求处置，再走 `ops-change-safety`。

## T1–T5 分级标准

| 级别 | 名称 | 判定要点 | 输出策略 |
|---|---|---|---|
| T1 | Windows 核心系统计划任务 | `\Microsoft\Windows\...` 下微软原生的系统维护、遥测、更新、时间同步、安全扫描、任务调度等任务 | 折叠汇总，不刷屏 |
| T2 | 硬件驱动与安全底座维护任务 | 显卡 / 声卡 / 主板 / OEM 硬件厂商与合法安全软件的官方维护任务（如 AMD、Realtek、NVIDIA、Intel 及安全软件底座） | 折叠摘要，标明厂商归属 |
| T3 | 已知常用软件的常规更新与维护任务 | 主流浏览器、办公 / 开发工具的常规低频更新任务；也包括被停用、暂不生效的常规任务 | 折叠摘要，说明归属软件与用途 |
| T4 | 第三方软件高频唤醒 / 隐蔽后台拉起器 | 登录 / 解锁 / 空闲 / 启动 / 事件触发或带周期重复（≤ 2 小时）、多触发器、隐藏窗口 / 静默参数、经 cmd/powershell/rundll32 等套壳拉起的第三方任务——**“没开软件却总被拉起”的元凶** | 逐项拆解归属、人话触发条件、静默参数、当前是否拉起、人话关闭指引 |
| T5 | 疑似僵尸残留 / 失效目标 / 高疑点未知计划任务 | 目标可执行文件已不存在但任务仍在空转的“卸载残留僵尸任务”；无数字签名或路径位于临时 / 非常规目录；使用 `cmd` / `powershell` / `mshta` / `rundll32` 隐藏窗口执行或可疑 COM Handler；XML 解析失败 / 无动作可识别 | 逐项给完整 XML、路径、签名证据链与只读核验建议 |

边界口径：

- **分级顺序由工具固定**：XML 解析失败或无有效动作 → T5；`\Microsoft\Windows\` 原生路径 → T1；存在异常特征（目标全部/部分缺失、COM 未解析、套壳未解析、隐藏窗口 + 未知签名/临时目录、非脚本目标验签失败或处在临时/非常规目录、脚本目标厂商未知）→ T5；硬件 / 安全底座 → T2；第三方活跃唤醒特征（登录/解锁/空闲/启动/事件触发、周期重复、多触发器、静默/隐藏、套壳）→ T4；其余 → T3（被停用的唤醒型任务归 T3，理由会写明触发暂不生效）。
- **有效签名不等于安全**，但它是降低“未知厂商”怀疑的重要证据；仍需结合路径、描述、厂商与触发条件。
- **路径不存在才是强残留信号**：目标 `FileMissing` 且任务仍启用/计划运行时，优先按 T5 处理。
- **路径不可读不是残留**：`PathUnavailable` 只能记盲区，管理员复核后再判断。
- **任务存在不等于活跃**：是否被拉起看 `activeSummary`（活跃 PID / 服务）与任务自身 `State=Running`。
- **禁用任务仍会被列出**：它们不触发，不应当作“正在唤醒”，但可能是软件升级或手动启动时的后备路径。
- **`\Microsoft\Windows\` 不等于全是微软组件**：该路径下也可能出现 OEM 或第三方下发任务；工具按路径先归 T1，发现可疑目标（失效/未知签名）时以 T5 证据为准。
- **单个触发条件不构成可疑**：登录、空闲、解锁都是系统正常能力；是否值得关注看归属、频率、静默参数与是否已被拉起。

## 人话版触发翻译与关闭指引（只解释，不执行）

- **登录后延迟 N 分钟拉起**：`LogonTrigger` 的 `Delay`；常见于软件把常驻进程藏在登录之后。
- **每次解锁屏幕触发**：`SessionStateChangeTrigger`（SessionUnlock）；锁屏、远程连接同理。
- **电脑空闲 N 分钟唤醒**：`IdleTrigger`；空闲检测受系统电源策略影响，不一定立即触发。
- **每 N 分钟 / 每小时静默轮询**：`TimeTrigger` 或 `CalendarTrigger` 的 `Repetition.Interval`（工具会翻译为“每 30 分钟”等）。
- **网络 / 事件触发**：`EventTrigger` 订阅的 Windows 事件日志通道与 EventID。
- **怎么关（人话版指引，由用户自己操作）**：
  - 先看归属软件的设置：自动更新、后台运行、开机 / 登录启动、空闲时维护、遥测与体验改善计划等；
  - 或在任务计划程序里定位：`Win+R` 输入 `taskschd.msc`，按报告给出的 `\任务路径\任务名` 找到对应任务，核对“触发器”和“操作”两页；
  - 卸载残留（T5 僵尸任务）先核对安装来源与残留文件，再交 `ops-win-adware-audit` 出只读证据，清理动作交 `ops-change-safety`；
  - 本技能不给出直接禁用/删除命令；需要变更时走 `ops-change-safety` 的计划任务 L2 流程（复述任务路径、触发器、影响与回滚）。
- **关闭前想清楚代价**：浏览器 / Office 更新任务关掉会影响安全更新；硬件厂商维护任务关掉可能影响驱动更新与设备诊断；安全软件任务关掉会降低防护。

## 交付模板

```markdown
## 一句话结论
<任务主要由哪些来源构成；最值得关注的高频唤醒 / 僵尸任务；采样耗时 / 权限 / 盲区>

## 分级总览
| 级别 | 数量/分组 | 代表任务或说明 |
...
（启用 / 禁用、`\Microsoft\Windows\` 原生 / 第三方计数、管理员状态、采样耗时）

## T1–T3（折叠）
- T1：…
- T2：…（厂商归属）
- T3：…（软件归属与更新频率）

## T4 第三方高频唤醒 / 隐蔽拉起器（逐项或逐家族）
### <软件/厂商家族>（N 项）
- 任务：<TaskPath\TaskName，状态>
- 人话版触发条件：<例如“用户登录后延迟 2 分钟拉起”“每次解锁屏幕触发”“每 30 分钟静默轮询”>
- 静默参数 / 隐藏特征：…（如 /silent、--background、-WindowStyle Hidden）
- 动作与真实目标：<Path + Arguments；套壳剥离后的 EXE/DLL>
- 签名与厂商：…
- 当前是否已拉起：<activeSummary / State=Running / 无活跃>
- 最近运行：LastRunTime / LastTaskResult / NextRunTime
- 人话版关闭指引：<去哪个软件设置关；或在 taskschd.msc 按路径定位到 `\路径\任务名`>
- 关闭影响：…

## T5 待核验 / 疑似残留僵尸任务（逐项）
### <TaskPath\TaskName>
- 触发器与动作：…（完整 XML 见报告 / 原始报告）
- 真实目标路径与存在性：…
- 签名状态与厂商：…
- LastTaskResult / 最近运行：…
- 为什么进入 T5：…
- 完整 XML / 路径 / 签名证据链：…
- 只读核验建议：…

## 盲区与边界
<权限读不到、是否跳过任务/网络、XML 解析失败的项、PathUnavailable>

## 下一步
<保持只读 / 交进程溯源 / 交服务溯源 / 交卡顿揪凶 / 交流氓清道夫 / 如需处置交 ops-change-safety 并复述任务路径与回滚>
```

## 质量自检

- 每个 T4 任务都有“归属软件 + 人话版触发条件 + 静默参数 + 当前是否拉起 + 人话版关闭指引 + 关闭影响”。
- 每个 T5 任务都至少列出两项可复核证据（XML / 路径 / 存在性 / 签名 / LastTaskResult / 活跃关联），并区分“可疑”与“已确认”。
- `ComHandlerAction` 已解析到 `InprocServer32` / `LocalServer32` 的真实 DLL/EXE（或明确标记未解析），`cmd` / `powershell` / `rundll32` 套壳已剥离或明确标记未解析。
- 不出现实际禁用、删除、修改计划任务或启停服务的命令；所有处置提示都交回 `ops-change-safety`。
- 明确写出采样耗时、管理员权限与盲区，未读到的内容不写成“没有”。
- 关闭指引是“用户自己去软件设置或任务计划程序里操作”的人话说明，不是让技能代为执行。

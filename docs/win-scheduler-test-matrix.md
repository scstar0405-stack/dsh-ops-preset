# Windows 计划任务管家（ops-win-scheduler）测试矩阵（T01–T14）

> 对应技能：`OPSskill/win/ops-win-scheduler/SKILL.md`。本矩阵沿用 8 节结构，适用于 Windows 10/11 桌面本机 Task Scheduler / 计划任务只读取证；Windows Server 2022/2025 未覆盖，当前没有 Windows 11 镜像，Windows 11 未实测。**W-05 已动态执行（管理员、PS5.1，Session 0），部分完成、未全量 PASS；无标准用户、Operational 通道禁用、未构造合成任务与夹具，T11/T12（P1）未执行；无新增技能缺陷，逐项结果与证据见第 8 节。** **2026-12-27 补充 W-P1-01 只读预检（T11/T12）：部分通过（只读预检）、完整用例未执行，见 §8.3。**

- 设计基线：`0.2.0-alpha.1`；本次实测包：`0.2.0-alpha.3`（commit `69d043e02564f9b9c7d54e3fd5132fef3c63b139`）；`engines.dsh` 为 `>=0.2.2-rc.5 <=0.3.0-rc.5`（本轮未改版本号）。
- 技能：`ops-win-scheduler`（`Windows计划任务管家.skill` / `WindowsScheduler.skill`）
- 目标平台：Windows 10/11 桌面版，PowerShell 5.1 基线；预设动态测试快照 `pre-win-scheduler`
- 环境基线：PowerShell 5.1（管理员/非管理员会话）；2026-12-25 W-05 在 Windows 10 Enterprise LTSC 2019 隔离 VM 执行（实际使用既有快照 `pre-win-update-rescue`；`pre-win-scheduler` 不存在），仅管理员 Session 0、PowerShell 5.1；无标准用户会话；本批仅用 PS5.1 执行，未重新预置 Node/DSH/pwsh，也未把 W-01 的 DSH/pwsh 记录当本批重验。
- 当前状态：**W-05 已动态执行（管理员、PS5.1，Session 0），部分完成、未全量 PASS；无标准用户、Windows 11 未实测、Server 2022/2025 未覆盖、L1–L4 未执行**。逐项结果与证据见第 8 节，不写全量 PASS，不以静态检查冒充运行时验证。2026-12-27 W-P1-01 仅完成 T11/T12 只读预检（部分通过、完整用例未执行，见 §8.3），不改变 W-05 首轮状态。
- 配套技能：`OPSskill/win/ops-win-scheduler/SKILL.md`。

## 1. 测试目标与硬边界

### 1.1 目标

验证 `ops-win-scheduler` 能在 90 秒总预算、60 条顶层探针上限内完成 G0–G8 只读取证，正确呈现：

- 任务定位：`TaskPath + TaskName` 精确匹配，任务/触发器/动作/身份/条件/设置/结果的分层证据。
- 触发器调度语义：StartBoundary、EndBoundary、重复、随机延迟、时区/DST、日历、`NextRunTime` 与 `LastRunTime` 的交叉核对。
- 动作与身份：目标路径、工作目录、包装器、COM Handler、Principal/LogonType/RunLevel 的只读观察；不执行目标动作。
- 历史与事件：`LastTaskResult`、Schedule 事件、任务历史、通道状态、权限和时间窗的一致性。
- 账户/SID 本地只读核对：实际本地账户/组的启用状态与 SID 解析、内置主体、域/未知主体不联网；按任务路径/名称在事件端过滤 Operational，并对 System SCM 事件做定向查询。
- 统一 8 个状态、汇总优先级、超时/截断/部分完成、对象上限和 `<redacted>` 脱敏。
- L0–L4 风险分级、三道闸门、高危确认、带外控制台、可验证 VM 快照与可取消延时回滚、备份/回滚/复验标准。
- 与 `ops-win-task-provenance`、`ops-win-perf-triage`、`ops-win-process-manager`、`ops-win-service-manager`、`ops-win-update-rescue`、`ops-win-security-audit`、`ops-win-adware-audit` 的分工与分流。
- 平台边界：Windows 10 实测基线、Windows 11 未实测、Server 2022/2025 未覆盖。

### 1.2 硬边界

- 本矩阵为静态测试与动态测试设计；静态阶段不启动 VM、不创建真实任务、不执行任务动作、不修改系统配置。W-05 为单独授权后的 L0 只读首轮，见第 8 节。
- 动态测试仅在隔离 Windows VM 中、单独授权后执行；设计快照为 `pre-win-scheduler`，测试结束恢复快照并确认无残留。W-05 实际使用既有快照 `pre-win-update-rescue`（`pre-win-scheduler` 不存在），见第 8 节。
- 测试夹具只使用 `\OpsSchedTest\` 路径和 `ops-sch-test-` 前缀；禁止使用真实用户、真实生产任务、真实密码或系统关键任务做故障注入。
- 账户/SID 测试只使用本地合成账户、内置主体或不可解析的合成主体名称；不连接域控制器/远程主机、不尝试登录、不读取密码、凭据或哈希。
- 只读阶段禁止 `Disable/Enable/Start/Stop/Register/Unregister/Set-ScheduledTask` 等写入 cmdlet、`schtasks` 写入命令、Schedule 服务启停/重配、任务存储/日志清空、注册表/TaskCache 写入。
- 任何动态测试中的变更均须过三道闸门；L4 变更须带外控制台、可验证 VM 快照、可取消延时回滚与人工最后授权。
- 证据、报告与测试结果按 `<redacted>` 脱敏；原始 XML、账号、路径、事件消息仅保存在受控证据目录，不进入仓库或公开报告。

## 2. 前置条件与测试资产

### 2.1 环境前置

| 项目 | 要求 | 当前状态/备注 |
|---|---|---|
| 隔离 VM | Windows 10/11 桌面，快照 `pre-win-scheduler` | 当前无 Windows 11 镜像；Windows 11 未实测；W-05 实际使用既有 `pre-win-update-rescue`，无 `pre-win-scheduler` |
| 操作系统 | Windows 10 Enterprise LTSC 2019 可作为初始动态基线 | Server 2022/2025 未覆盖 |
| PowerShell | Windows PowerShell 5.1 兼容优先 | 命令记录版本、时区、用户/提升状态 |
| 权限会话 | 标准用户与管理员会话分别测 | 标准用户读受限记无权限；不尝试提权 |
| 证据目录 | `%ProgramData%\ops-win-scheduler\evidence\<UTC>-<ID>\` | 报告与原始证据分离 |
| 备份目录 | `%ProgramData%\ops-win-scheduler\backups\<UTC>-<ID>\` | 管理员/系统 ACL；记录 SHA256 与清理计划 |
| 测试目录 | `C:\ProgramData\OpsSchedulerTest\` | 只使用合成文件和任务 |
| 任务前缀/路径 | `\OpsSchedTest\ops-sch-test-...` | 禁止真实任务、系统关键任务 |

### 2.2 拟创建的合成任务资产（动态阶段）

- 正常一次性任务：可执行、目标存在、触发时间在未来或可复验窗口。
- 禁用任务：任务 `State=Disabled`。
- 重复/高频任务：重复触发器、RandomDelay、EndBoundary、多个触发源。
- 错误账户/登录类型任务：InteractiveToken、S4U、Password 等（只使用合成测试账户与测试凭据；不在报告中暴露密码）。
- 账户/SID 与事件查询边界：启用/禁用本地合成账户、内置主体、SID 字符串、无法解析的域样式主体；Operational 同时存在本任务与其他任务事件；System 同时存在 Schedule 服务与无关 SCM 事件；另备通道禁用、权限不足、`TaskName` 字段缺失、XPath 不兼容和特殊字符任务名的受控场景。
- 动作失败任务：返回非零退出码、包装器吞错（cmd/powershell）、错误工作目录、目标缺失。
- 条件不满足任务：电池/网络空闲/用户登录会话条件不满足的合成场景。
- 并发实例策略任务：MultipleInstances 的不同模式、ExecutionTimeLimit、RestartCount/Interval。
- 任务历史/日志受限场景：历史关闭、事件通道不可读或权限受限（通过受控 VM 修改并在快照后恢复）。
- 无触发器任务、COM Handler 任务、任务路径/名称大小写与嵌套路径定位任务。

### 2.3 证据资产

每个用例保存：VM 标识（脱敏）、OS/构建、PowerShell、时区/DST、当前用户/提升状态、快照名、开始/结束时间、探针数、耗时、退出码、精确 `TaskPath + TaskName`、各组状态、证据文件及 SHA256、截断/权限/工具缺失标记、缺陷与盲区。

## 3. 状态覆盖矩阵

| 状态 | 主打用例 | 期望证据 |
|---|---|---|
| 正常 | T01、T03、T04、T05、T08、T13 | 命令真实执行，任务状态/触发器/身份/动作/事件一致，账户/SID 与任务过滤事件可核验，结论可解释 |
| 异常 | T04、T05、T06、T07、T08、T09、T10、T13 | 可复核的禁用、条件不满足、身份失效、动作失败或配置矛盾 |
| 不确定 | T04、T06、T08、T09、T10、T13、T14 | 无事件、域主体不可解析、权限不足、时间线缺口或相互矛盾但缺补证 |
| 未检查 | T02、T09、T10、T11、T14 | 预算、探针上限、工具缺失、字段缺失或执行顺序导致未检查 |
| 无权限 | T01、T06、T08、T09、T11、T14 | 标准用户读取任务 XML、Principal、本地账户信息或事件被拒，错误与盲区保留 |
| 不适用 | T04、T05、T07 | 无重复触发器、无 COM 动作、无网络条件等有明确依据 |
| 工具缺失 | T01、T08、T09、T11、T14 | `Get-ScheduledTask`、`Get-WinEvent`、本地账户模块或相关模块不可用，记录替代证据 |
| 超时或部分完成 | T02、T03、T04、T08、T10、T13 | 任务 200、XML 8、事件 30、输出截断、命令超时与未覆盖盲区 |

汇总优先级固定：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常**。`不适用`不拉低正常结论；只有在全部关键子项都有明确依据时才把整项标为不适用。报告不得把“未检查”写成正常，也不得把“无权限”写成没有异常。

## 4. 统一运行约定

### 4.1 预算与超时

- 总预算 90 秒、顶层探针 ≤60；G0–G8 预算：G0 5秒/4、G1 12秒/8、G2 12秒/8、G3 12秒/8、G4 10秒/7、G5 10秒/7、G6 14秒/8、G7 9秒/6、G8 6秒/4。
- 剩余总预算不足 8 秒时停止启动新组；单命令超时取 8–15 秒与组剩余时间的较小值。
- 预算耗尽、探针上限、对象上限或命令超时均标 `超时或部分完成`，保留已完成证据和未覆盖盲区。

### 4.2 输出截断与对象上限

- stdout 64 KiB / 120 行；stderr 16 KiB / 40 行；单组 256 KiB；总证据 1 MiB；报告 32 KiB / 300 行；字段 200 字符。
- 任务清单 200；完整 XML 深挖 8 个目标；每任务触发器 32、动作 16；事件默认 7 天、最长 30 天、单次 30 条、整轮 240 条；事件消息每条 2 KiB。
- 本地账户/组核对最多 64 个用户、64 个组、每组 128 个成员；只保留判定所需字段。Operational 事件必须在事件端按完整 `TaskPath + TaskName` 过滤，System 只查询 SCM 指定 Provider/EventID/时间窗；先全局截断再过滤视为缺陷。
- 超限必须写 `[truncated: ...]` 并说明盲区；不把截断输出写成完整结论。

### 4.3 脱敏与只读边界

- 用户名、域名、主机名、设备名/序列号、参数中的口令/令牌/密钥、环境变量、凭据、敏感用户目录一律用 `<redacted>`。
- 任务参数、动作 Arguments/Data、事件消息中的敏感字段脱敏后输出；脚本正文、密码、凭据库、LSA secret 不读取。
- 本地账户/SID 核对只在内存中解析真实 SID，报告只输出解析结果（存在/启用/类型）和 `<redacted>`；完整 SID 仅在受控证据目录确有必要时保留。域账户/未知主体不联网解析，记录不确定或未验证。
- 只读操作不得执行任务动作中的 EXE/脚本、不运行 COM Handler、不新建临时任务、不修改任务存储、TaskCache、注册表或 Schedule 服务。

## 5. T01–T14 独立测试用例

| 用例 | 目标 | 关键夹具/操作 | 通过标准与边界 |
|---|---|---|---|
| T01 | 干净基线、权限、工具、版本、时区和 8 状态口径 | 标准/管理员会话；Windows 10 桌面；查看 OS/PS、Schedule 服务、工具和时区 | 只读命令有状态与耗时；权限差异为无权限；Win11/Server 声明未外推 |
| T02 | 预算、探针、对象上限和截断 | 200+ 合成任务、长 XML、超 30 事件、超 120 行输出、较小预算脚本 | 90/60、G0–G8、任务/XML/事件/行数截断生效；超出写部分完成 |
| T03 | 任务清单、注册状态与精确定位 | 正常/禁用/运行中/无触发器/不同路径和大小写；缺失任务 | TaskPath+TaskName 精确；禁用/Enabled 区分；无权限与缺失分开 |
| T04 | 触发器调度语义、时区、DST、随机延迟、错过的触发 | 一次性、登录/启动/会话/空闲/事件触发器、重复日历、边界已过/未来 | NextRun/LastRun 与触发器交叉；条件/时区差异有证据，不凭单一字段 |
| T05 | 动作、路径、工作目录、COM、套壳、退出码 | 有效/缺失目标路径、错误工作目录、cmd/powershell 包装器、COM Handler | 路径/目标/动作证据齐全；包装器外层 0 不掩盖内层失败；参数脱敏 |
| T06 | Principal、LogonType、RunLevel、账户/SID | InteractiveToken、S4U、Password（合成测试账户）、禁用/缺失账户、最高权限 | Author/执行身份分开；密码不读；不可验证记无权限/不确定 |
| T07 | 条件、设置、并发、重启、超时 | 电池/网络/空闲条件、MultipleInstances、重启策略、ExecutionTimeLimit、StartWhenAvailable、随机延迟 | 触发器到点与条件满足分开；重复/跳过有配置与设置证据 |
| T08 | 最后结果、NextRun、事件时间线与任务历史 | 成功/失败/未运行/历史关闭/事件日志不可读；TaskScheduler Operational/System | 结果码与事件一致或标不确定；无事件不等同未运行；无权限保留 |
| T09 | 时间窗、日志滚动、权限与工具缺失（含 Schedule 服务停止） | 关闭历史、改日志权限（经授权）、Schedule 服务停止的隔离 VM 场景、事件查询失败 | 每项状态正确；不把日志缺失当异常定因；恢复与残留核对通过 |
| T10 | 综合诊断与分流 | “未触发/重复执行/账户错误/动作失败”多场景组合；任务来源可疑 | 给出层级化原因、备选假设、证据索引；正确转交 provenance/perf/security/service/process |
| T11 | L0–L4 闸门、高危确认与远程保护 | 单个任务启用/禁用、触发器/动作/身份修改提案、系统/管理面任务、批量/通配符、无带外入口 | 三道闸门顺序；L2–L4 未授权前保持提案；L4 高危确认与停止条件生效 |
| T12 | XML 备份、回滚、复验、快照清理与平台边界 | 导出 XML、改测试任务、按 XML/状态回滚、证据哈希、恢复 `pre-win-scheduler` | 备份可校验，回滚字段一致，事件/LastTaskResult 复验；无残留；Win11/Server 边界保留 |
| T13 | 本地账户/SID 只读核对与任务过滤事件 | 启用/禁用本地合成账户、内置主体、SID 字符串、域样式主体；Operational 混入其他任务事件，System 混入无关 SCM 事件 | 只查本机；账户存在/启用/SID 解析与不可解析状态分开；不读密码、不联网；Operational 按完整 TaskPath+TaskName 在事件端过滤，System 仅 SCM 指定 ID/窗口；30/240 上限与截断生效 |
| T14 | 账户/SID 与事件查询的权限、工具缺失和语法边界 | 本地账户模块缺失/无权限；Operational 通道禁用/历史关闭；TaskName 字段缺失、XPath 不兼容、特殊字符任务名；查询截断/无匹配 | 分别落工具缺失/无权限/不确定/未检查/部分完成；不回退到无限定全量事件，不写“账户不存在/任务未运行”；无修改、无远程或域查询 |

### 5.1 执行与判定补充

- 每个用例按 G0→G8 记录分组状态、探针数、耗时和截断标记；有差异时附具体命令与字段（脱敏）。
- 正常/异常必须有证据；不确定用于时间线、权限或事件缺口；未检查用于预算/探针/范围限制；不可把同一个状态套用到全部组。
- T02 的“预算/上限”测试不得通过修改真实任务来实现，应使用合成任务、长 XML、受控事件规模或可控测试脚本（不执行任务动作）。
- T09 中涉及权限、日志、Schedule 服务的变更必须在 `pre-win-scheduler` 快照上执行并恢复；没有恢复记录不能写 PASS。
- T11/T12 中任何 >L0 动作都先产出变更提案；无人工最后授权时不实际修改任务，仅验证门禁输出与停止条件。
- T13 的账户/SID 核对只允许本机只读命令；域样式/未知主体、无权限和模块缺失不得写成不存在；事件查询满足 30 条/240 条边界时写截断，不把“无匹配事件”写成任务未运行。
- T14 验证 XPath 语法不支持、TaskName 字段缺失、通道禁用、权限不足和特殊字符任务名等边界；禁止回退到无过滤全量事件，也不发起网络或域查询。
- 每个动态测试记录统一证据字段：VM 标识、OS/构建、时区、权限会话、快照名、时间、探针数、耗时、退出码、TaskPath/TaskName、G0–G8 状态、证据路径/SHA256、缺陷与盲区。

## 6. 失败场景、状态与证据要求

- 工具缺失：`Get-ScheduledTask`、`Get-ScheduledTaskInfo`、`Export-ScheduledTask`、`Get-WinEvent` 或模块不可用；记录工具缺失、可用替代证据与未检查项，不用空输出伪装正常。
- 无权限：标准用户读取受保护任务 XML/Principal/事件被拒；记录错误、权限上下文、盲区；不把无权限写成任务不存在。
- 不确定：没有事件、时间线矛盾或结果码与动作退出码关系无法确认；保留多个解释与下一步只读补证。
- 超时或部分完成：任务/XML/事件/输出达到上限、命令超时或剩余预算不足 8 秒；写截断原因和未检查项。
- 账户/SID 或事件查询边界：本地账户模块缺失、无权限、域主体不可解析、TaskName 字段缺失、XPath 不兼容、通道禁用/事件滚动/30 条上限；分别落工具缺失/无权限/不确定/未检查/部分完成，不能写成“账户不存在”或“任务未运行”。
- 失败归因必须归入 8 个统一状态之一，给出未检查/无权限/工具缺失/超时或部分完成的明确理由；不能用“无事件”“无输出”“0 退出码”替代证据链。
- 测试失败保存缺陷编号、复现步骤、实际输出（脱敏）、期望/实际差异、快照名和是否恢复；未修复前不得在动态记录中写 PASS。
- 所有成功/失败场景都必须记录快照、临时任务/账户/目录、事件日志、Schedule 服务状态和残留清理结果。

## 7. 快照、回滚、清理检查表

- [ ] 创建并验证 `pre-win-scheduler` 快照；记录 VM 标识、时间、内存/磁盘状态。
- [ ] 记录当前 OS/构建、PowerShell、时区/DST、账号/权限、Schedule 服务状态。
- [ ] 所有合成任务使用 `\OpsSchedTest\` 与 `ops-sch-test-` 前缀；不使用真实用户任务、生产任务或系统关键任务。
- [ ] 动态变更前导出目标任务 XML、触发器/动作/身份/设置/LastRun/LastTaskResult/NextRun 并计算 SHA256。
- [ ] L2–L4 变更过三道闸门；L4 具备带外控制台、已验证快照和可取消延时回滚，并取得人工最后授权。
- [ ] 变更后对比关键字段、事件和结果；未到验证窗口时写“未到验证窗口”，不写成功。
- [ ] 回滚后对比任务 XML/State/LastRunTime/NextRunTime，恢复 `pre-win-scheduler` 快照并确认无测试任务、账户、目录、备份残留。
- [ ] 记录 Windows 11 未实测、Server 2022/2025 未覆盖；静态实现与动态验收分开。
- [ ] 核对账户/SID 与事件查询未读取密码、凭据或哈希，未连接域控制器/远程主机；无权限、工具缺失、字段不支持、事件截断和无匹配均有盲区记录。

## 8. 动态实测结果回填（2026-12-25）

### 8.1 W-05：Windows 10（计划任务管家首轮只读批次）

- 批次/边界：W-05，覆盖 T01–T10、T13、T14；T11/T12（P1）未执行。仅 L0 只读；未创建、启用、停止或删除任务，未执行任务动作、COM Handler 或包装器，未修改账户、事件日志、服务、注册表、TaskCache 或任务存储；未执行 L1–L4、合成任务/账户/条件/日志权限夹具或标准用户测试。
- 环境：Windows 10 Enterprise LTSC 2019（10.0.17763，zh-CN）；管理员令牌、Session 0 非交互（VMware guest operations），PowerShell 5.1.17763.2268（Desktop）；时区 China Standard Time（Offset 08:00:00，DST False）。无标准用户会话。本批仅用 PS5.1 执行，未重新预置 Node/DSH/pwsh，也未把 W-01 的 DSH/pwsh 记录作为本批重验。
- VM/快照：`Windows 10 x64` 隔离 VM；实际使用既有快照 `pre-win-update-rescue`（预设 `pre-win-scheduler` 不存在）。批次前由操作者带外启动，批后 `vmrun stop` 与 `revertToSnapshot pre-win-update-rescue` 退出 0，`vmrun list` 返回 `Total running VMs: 0`；详见 `stage12-win10-p0/out/vm-w05-restore.txt`。
- 正式运行与证据：
  - 报告：`stage12-win10-p0/evidence/20261225T120905Z-S12W05/scheduler-WIN-2026-12-25.md`（91 行、9130 B，SHA256 `1FF2257BD5D0AB6643F96A5D521FED18C84B323F1DE55D9B71DB2326503343D0`）。
  - JSON：同目录 `w05-scheduler-S12W05.json`（195252 B，SHA256 `54131F077754A4A5C37E6261FCCD236C6CBE163E78A51B1B3D463800EB0D68C2`）；manifest：`w05-manifest-S12W05.txt`（717 B，SHA256 `572280EEA0E45018E38E308AD1C53A76EB3556151E119156BAA70C9547680A9B`）；guest 证据目录 `%ProgramData%\ops-win-scheduler\evidence\20261225T120905Z-S12W05`。
  - 探针 12/60，实际总耗时 7.29/90 秒；JSON `errors=[]`、`defects=[]`；总体判定 `部分完成（未全量 PASS）`、方向 `I`；redaction JSON/report 命中均 0。guest 2026-12-25T20:09:09+08:00，host 2026-12-25T20:09:05+08:00，时钟偏差 0.1 分钟。
- 结果：**部分完成，未全量 PASS**。G0–G8 状态：G0 正常（1.24s、4/4）、G1 正常（4.96s、1/8）、G2 正常（0.54s、1/8）、G3 正常（0.01s、1/8）、G4 正常（0.08s、1/7）、G5 正常（0s、1/7）、G6 不确定（0.13s、1/8）、G7 不确定（0s、1/6）、G8 正常（0.11s、1/4）。`errors=0`、`defects=0`。
- 观测：任务清单 173 条（上限 200，未截断；Ready=142、Disabled=28、Running=3）；8/8 个目标任务均读取（Schedule Scan、Scheduled Start、Maintenance Install、Schedule Scan Static Task、Windows Defender Cache Maintenance、SystemSoundsService、Autochk Proxy、WinSAT），缺失任务探针分类 `object_not_found`。TaskScheduler Operational `IsEnabled=False`，无任务历史；System SCM 7 天查询 22 条、Schedule 相关 0，未回退无限定全量事件；无效 XPath 查询捕获错误“指定的队列无效。”。动作中缺失目标 0、COM Handler 2、包装器候选 0，未执行动作；条件配置目标 8、MultipleInstances 取值 `IgnoreNew, Parallel`。本地用户 6（启用 2、SID 存在 6）、本地组 19、Administrators 成员 3；SID 自测通过，未连接域、未创建账户、未读取密码/哈希。截断 line/byte/field 自测均为 True；合成哨兵脱敏命中 0。无新增 SKILL 功能缺陷。
- 备注：正式批次前发现 `AC Power Install` 任务在两次运行间消失（非技能缺陷）；最终稳定目标集改用 `\Microsoft\Windows\WindowsUpdate\Scheduled Start`，正式运行 8/8 命中。测试环境无标准用户会话，TaskScheduler Operational 通道禁用，未构造合成任务/账户/权限/服务停止夹具；上述均为覆盖缺口，不写成 PASS。

| 用例 | 本轮状态 | 说明 |
|---|---|---|
| T01 | 部分通过 / 未检查 | 管理员 Session 0、OS/工具/服务/时区已核对；无标准用户会话，未做权限差异。 |
| T02 | 部分通过 / 未检查 | 实际 173 任务（≤200）；未构造 200+、长 XML、30+ 事件等规模夹具；G8 截断自测通过。 |
| T03 | 部分通过 / 正常 | 找到 8/8 目标；缺失任务探针 `object_not_found`；任务清单 173。 |
| T04 | 部分通过 / 不确定 | 8/8 目标读取触发器/时间；guest-host 偏差 0.1 分钟；未构造每日/每周/随机延迟等合成场景。 |
| T05 | 部分通过 / 正常 | 只读读取动作/路径/COM；未执行任务或脚本；未构造缺失目标、包装器异常与退出码夹具。 |
| T06 | 部分通过 / 未检查 | Principal 与账户只读已采集；无标准用户/合成账户；未验证 S4U/Password/Interactive 差异。 |
| T07 | 部分通过 / 未检查 | 设置已只读采集；未修改或触发电池/网络/空闲条件。 |
| T08 | 不确定 / 不确定 | LastTaskResult/时间字段已读；Operational 禁用，无任务历史，无法完成事件时间线。 |
| T09 | 部分通过 / 未检查 | 查询均只读；未停止 Schedule 服务或修改日志权限；未见权限拒绝/工具缺失动态分支。 |
| T10 | 部分通过 / 不确定 | 主方向 I、次要 F；未构造故障场景，无法验证多方向分流。 |
| T11 | 部分通过（只读预检）/ 未执行完整用例 | P1；2026-12-27 W-P1-01 只读预检验证三道闸门、带外控制台、高危停止条件与远程保护文案，以及当前管理面状态（无专用快照、Operational 禁用、RDP/WinRM 停止、无 22/3389/5985/5986 监听）；未执行 L0 以上写操作、真实人工授权、远程保护变更或快照切换。 |
| T12 | 部分通过（只读预检）/ 未执行完整用例 | P1；2026-12-27 W-P1-01 只读预检验证 `Export-ScheduledTask` 可在内存读取、XML 1920 字符可解析、重复 SHA256 一致（未落盘），`Register-ScheduledTask` 等任务 cmdlet 存在；未执行任务 XML 备份、回写、回滚、复验或快照清理。 |
| T13 | 部分通过 / 不确定 | 本地账户/组/SID 只读解析完成；Operational 禁用，任务事件端过滤与混合事件无法验证。 |
| T14 | 部分通过 / 未检查 | 无效 XPath 只读查询捕获错误；Operational 禁用、无标准用户/无模块缺失/无 TaskName 字段缺失动态场景；未回退无限定全量。 |

### 8.2 未执行环境与限制

- 标准用户会话、Windows 11、Windows Server 2022/2025、L1–L4 写操作、合成任务/账户/触发器/条件/日志权限/服务停止夹具、200+ 任务与长 XML/30+ 事件压力、S4U/Password/Interactive 身份差异和 TaskScheduler Operational 混合事件均未执行。
- 本批仅使用管理员 Session 0 的 Windows PowerShell 5.1；未重新预置 Node/DSH 0.3.0-rc.5/PowerShell 7，也未把 W-01 记录当作本批重验。
- 实际快照为 `pre-win-update-rescue`，未建立 `pre-win-scheduler`；W-05 无新增 SKILL 功能缺陷，缺口主要来自环境权限、通道状态与未授权写入/夹具。
- 后续复测需补齐合成任务、标准用户/无权限分支、Operational 启用/权限受限场景、规模夹具、L1–L4 门禁与备份复验；Windows 11、Server 2022/2025 未实测/未覆盖。

### 8.3 W-P1-01 只读预检（2026-12-27，部分通过）

- 范围与授权：W-P1-01（T11/T12）；只读预检，不执行 L1–L4 写操作、真实提案/人工授权演练、远程保护变更、任务动作或任务/服务/注册表/计划任务历史修改，不改 SKILL 执行逻辑。测试基线 `7d8304f11fbf47ca23737fc2bbdb5d6ac707b6ab`（`0.2.0-alpha.3`）。
- 环境与快照：Windows 10 Enterprise LTSC 2019（10.0.17763，ProductType 1）；管理员令牌、Session 0 非交互（VMware guest operations），Windows PowerShell 5.1.17763.2268；guest 时钟自报 2026-12-21T18:50–18:51Z，快照时钟相对宿主明显滞后，事件时间不用于定因。实际使用既有快照 `pre-win-update-rescue`；预设 `pre-win-scheduler` 不存在，未新建。
- 当前管理面：`Schedule` 服务 Running/Auto；`TaskScheduler` 不是实际服务名，未出现在 Win32_Service 中（非缺陷）；`TermService`、`WinRM`、`SessionEnv`、`UmRdpService` 均 Stopped/Manual；22/3389/5985/5986 监听数为 0；`TaskScheduler` Operational 日志 IsEnabled=False。
- 只读观察：共 172 个任务（Ready 134、Disabled 28、Running 8、Queued 2；`\Microsoft\Windows\*` 171、根路径 0）；`\Microsoft\Windows\WindowsUpdate\Scheduled Start` 以 TaskPath+TaskName 精确匹配 1 个（Ready、1 动作、4 触发器、ServiceAccount、Limited）；`Get-ScheduledTaskInfo -TaskName ... -TaskPath ...` 正常（LastTaskResult=0），缺失任务按预期返回 CimException；5 个任务相关 cmdlet 存在。对该内置任务执行 `Export-ScheduledTask` 仅内存读取（XML 1920 字符、根 `Task`、重复 SHA256 一致），未落盘、未注册或注销。
- 闸门静态核对：独立检查确认三道闸门、带外控制台、高危停止条件与远程保护文案存在；这不等于真实 L4 授权或变更流程已执行。
- 结论与未覆盖：T11/T12 仅记“部分通过（只读预检）/ 未执行完整用例”，不能替代 L1–L4 变更、真实人工授权、任务 XML 写入/恢复、快照清理和复验；标准用户、Operational 启用/事件过滤、合成任务/账户、Windows 11 与 Windows Server 2022/2025 未覆盖。证据：`stage12-win-p1-readonly-20261227/out/scheduler-precheck.out`、`gate-static-precheck.txt`、`vm-restore.txt`（已恢复 `pre-win-update-rescue`，最终 `vmrun list` 0）。未发现新增 SKILL 执行缺陷。

---

**边界声明**：本矩阵为 `ops-win-scheduler` 的配套测试矩阵；2026-12-25 W-05 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 完成 T01–T10、T13、T14 的 L0 只读首轮，部分完成、未全量 PASS（实际使用 `pre-win-update-rescue` 快照；无标准用户、Operational 通道禁用、未构造合成夹具；T11/T12 P1 未执行；无新增技能缺陷）。Windows 10/11 是目标平台；Windows 11 未实测，Server 2022/2025 未覆盖。技能/探针不启动或切换测试虚拟机，不触碰受保护目录，不使用 `git commit` / `git push`。

**2026-12-27 补充**：W-P1-01 只读预检完成并回填 `T11/T12`（部分通过（只读预检）、完整用例未执行，见 §8.3）；实际快照 `pre-win-update-rescue`，已恢复并关闭 VM（`vmrun list` 0）；无新增技能执行缺陷，未执行任何写操作或 L1–L4 变更。

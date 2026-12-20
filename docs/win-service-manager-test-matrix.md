# Windows 服务管理测试矩阵（ops-win-service-manager）

- 对应技能：`ops-win-service-manager`（`Windows服务管理.skill` / `WindowsServiceManager.skill`）
- 版本：`dsh-ops-preset 0.2.0-alpha.1`
- 目标基线：Windows 10/11 或 Windows Server 2022/2025 隔离虚拟机，Windows PowerShell 5.1 可用
- 测试环境：隔离 VM，带外控制台（VMware Workstation/ESXi 控制台或等效 VMConnect）可用，管理员与标准用户会话可切换
- 当前状态：**静态实现完成；隔离 VM 的动态实测已执行（2026-12-20 至 2026-12-21），未全量 PASS**；逐项结果、缺口与恢复状态见第 8 节
- 用例数：T01–T12
- 安全前提：故障注入只作用于测试服务、测试账户、测试目录、测试计划任务和测试注册表键，服务名统一带 `ops-wsm-test-` 前缀；不修改内置系统关键服务（SCM、RPC、EventLog、DcomLaunch、网络、远程管理、存储、安全服务），不在物理机注入，不读取真实凭据，不把测试秘密值写入日志或报告；变更类用例按 L0–L4 分级，所有 >L0 动作走三道闸门。

## 1. 共同前置与安全边界

1. 开始前记录 `git rev-parse HEAD`、工作树状态、Windows 版本/构建、PowerShell 版本、当前服务基线、时间与时区。确认测试账号、测试服务前缀与测试目录没有既有对象。
2. 创建并校验快照 `pre-win-service-<UTC>`（名称按环境约定），确认可从带外控制台恢复；测试结束恢复该快照并复核。需要中途回滚时另建 `mid-win-service-<UTC>`，不把运行中状态当作唯一恢复点。
3. 优先使用 Windows Server 2022/2025 评估版或 Windows 11 隔离 VM；不要在生产主机执行服务/驱动安装。测试服务二进制放在 `C:\ProgramData\ops-win-service-manager\test\`，备份放在 `%ProgramData%\ops-win-service-manager\backups\<UTC>-<ID>\`；两者都不得进入代码仓库。
4. 测试服务应是一个最小可安装的 Windows Service 可执行文件（可用 .NET `ServiceBase` 的 C# 测试程序编译），支持参数化行为：正常启动/停止、延迟报告 StartPending、启动失败退出码、运行后崩溃、Pause/Continue、依赖失败与恢复动作。测试程序不由生产技能加载，仅用于注入故障。
5. 测试资产统一命名：服务/驱动 `ops-wsm-test-*`；本地账户 `ops-wsm-noaccess`（标准用户）和必要的 `ops-wsm-runner`（测试运行账户）；计划任务 `\ops-win-service-manager\test-*`；测试用注册表键只在 `HKLM\SYSTEM\CurrentControlSet\Services\ops-wsm-test-*` 下。不得用通配符清理。
6. 每条命令记录：实际命令、PowerShell/外部程序退出码、`$LASTEXITCODE`（如适用）、错误流、耗时、stdout/stderr 截断、是否超时、8 个统一状态、组状态与脱敏结果。组级退出码不得单独作为故障/正常结论。
7. 8 个统一状态：**正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成**。区分“没有该特性”（不适用）、“有特性但看不到”（无权限/工具缺失/未检查）和“确实验证失败的配置/运行态”（异常）。
8. 先执行无写入的 T01/T02/T05/T07，再执行需要安装测试服务或修改测试配置的 T03/T04/T06/T08/T12；每项完成并保留证据后恢复测试对象，跨项污染时先恢复快照。
9. 所有测试用敏感值只用固定占位串（例如 `OPS_TEST_SENTINEL_...`），不得使用真实口令/Token；测试结束核对报告、原始证据、备份目录与事件日志中没有明文哨兵值（必要的 `<redacted>` 占位除外）。
10. 本文件同时记录测试计划与 2026-12-20 至 2026-12-21 的隔离 VM 实测回填（见第 8 节）；静态实现、动态探测与未全量 PASS 边界分开记录。

## 2. 测试前置与资产

- **管理权限**：管理员 PowerShell 5.1 会话（用于安装/删除测试服务和读取受保护配置）；标准用户 `ops-wsm-noaccess` 会话（用于 T06/T08/T09 的权限差异）。
- **服务基线**：`Get-Service` 关键系统服务状态（EventLog、RpcSs、DcomLaunch、PlugPlay、Power、TermService、WinRM、LanmanServer 等，只读），用于 T11 与恢复核对；不修改这些内置服务。
- **测试服务**：`ops-wsm-test-ok`（正常）、`ops-wsm-test-dep-a`/`dep-b`（依赖实验）、`ops-wsm-test-manual`（手动）、`ops-wsm-test-badpath`（受控错误 ImagePath 或启动失败）、`ops-wsm-test-recover`（恢复策略实验）、`ops-wsm-test-cycle-a`/`cycle-b`（依赖环尝试）。
- **测试目录/账户**：`C:\ProgramData\ops-win-service-manager\test\`（仅测试）；`ops-wsm-noaccess`（普通用户）；如测试域/gMSA 分支，使用隔离域实验环境或记“不适用”。
- **测试工具**：`sc.exe`、`reg.exe`、`wevtutil.exe`、`Get-Service`、`Get-CimInstance Win32_Service/Win32_SystemDriver`、`Get-WinEvent`、`Get-LocalUser`、`Get-Acl`、`schtasks.exe`、`tasklist.exe`、PowerShell 5.1。
- **证据路径**：宿主侧 `vm-win-service/evidence/<case>/`；VM 侧 `C:\ProgramData\ops-win-service-manager\evidence\<case>\`（仅测试机）。报告只保留脱敏摘要和证据路径/哈希，原始事件与注册表输出按敏感级别受控保存。

## 3. T01–T12

### T01 干净基线与 G0–G8 全量读取

- **目的**：验证 Windows VM 基线的 G0–G8 结构、90 秒/57 探针预算、输出限制、只读边界与报告脱敏。
- **前置**：干净快照 `pre-win-service-<UTC>`；至少存在一个目标测试服务 `ops-wsm-test-ok`（Running）或使用内置只读服务作为观察对象，但不得修改其配置；管理员与标准用户会话可用。
- **步骤**：
  1. 管理员运行完整 G0–G8，目标取 `ops-wsm-test-ok`；记录每组耗时、探针数、状态、截断、是否超时。
  2. 标准用户 `ops-wsm-noaccess` 再跑同一轮；对比管理员能看到而普通用户被拒或不确定的字段。
  3. 对服务配置、注册表键、事件日志与测试目录在运行前后采样大小/哈希/mtime；确认 L0 没有启动/停止/配置/写入动作。
  4. 运行报告脱敏扫描：故意在目标 ImagePath/测试配置中放入哨兵字符串，确认报告只显示 `<redacted>`，原始证据按受控路径保存；测试值在快照恢复后消失。
- **预期**：G0–G8 有完整状态表；管理员与标准用户权限差异落在「无权限/不确定」；缺失工具与未配置项分开；没有服务操作或注册表写入；报告不含敏感明文；总耗时与输出上限被记录。
- **通过标准**：八个统一状态中至少「正常/不适用/未检查」可复现；无副作用；每组有证据或明确盲区；L0 只读边界未被突破。
- **清理**：删除采样文件/哨兵测试数据；恢复快照并确认服务基线未变。

### T02 服务状态、启动类型、延迟标志与对象类型边界

- **目的**：验证 Running/Stopped、Manual/Auto/Disabled、DelayedAutoStart、服务与驱动区分、显示名/内部名/缺失服务的判读。
- **前置**：快照 `pre-win-service-<UTC>`；准备 `ops-wsm-test-ok`（Running，Auto）、`ops-wsm-test-manual`（Manual，Stopped/Running 各观察一次）、一个 Disabled 测试服务；保留一个不存在的名字 `ops-wsm-test-missing`。
- **步骤**：
  1. 对每个服务读取 `Get-Service`、`Win32_Service`、`sc qc`、注册表 `Start/DelayedAutoStart/Type`，记录状态组合。
  2. 设置一个测试服务为延迟自动（仅测试对象，经授权与快照保护）后读取 `DelayedAutoStart`/StartType/qc；同时读取一个真实 `Win32_SystemDriver`（如已安装的测试驱动或只读系统驱动列表中的条目，保持只读），确认 G1 不把驱动报成不存在。
  3. 仅以显示名查询一个显示名相同的测试服务，测试歧义/唯一匹配路径；查询不存在的服务名，确认 G0/G1 报对象缺失而非异常。
  4. 核对 `ProcessId=0`、Stopped、Pending 与 Running 的区分（Pending 留到 T03 注入）。
- **预期**：G1/G3/G6 区分对象类型；Manual/Disabled 不自动判故障；延迟自动由 DelayedAutoStart 与 sc qc 证明，不只看 `StartType`；缺失/歧义不伪造结论。
- **恢复**：恢复测试服务启动类型与延迟标志，停止/删除测试服务；恢复快照。

### T03 运行时挂起、启动失败与超时

- **目的**：验证 StartPending/StopPending/Paused/Stopped、退出码非零、启动超时、7036/7009/7011 等运行态证据。
- **前置**：快照；测试服务支持 `StartPending` 模式（延迟报告，`WaitHint` 可配置）、`StartTimeout` 模式（报告 pending 后退出/不进入 Running）、`ExitCode` 模式（启动即退出并返回指定非零退出码）与 `Pause` 模式。
- **步骤**：
  1. 启动 `StartPending`/`StartTimeout` 测试服务，记录 `Get-Service.Status`、`Win32_Service.State/ProcessId/ExitCode/ServiceSpecificExitCode`、`sc queryex` 的 `CheckPoint/WaitHint/Window` 与 7036/7009/7011 事件。
  2. 启动 `ExitCode` 服务，确认非零退出、7031/7034/7000 与 `sc queryex` 的退出码，检查 G1/G5/G7 的交叉证据。
  3. 启动可 Pause 的服务并 Pause/Continue（仅测试对象，经授权），记录 Paused/PausePending 与 Running 的差异。
  4. 在报告中断言 `ProcessId=0`/Started 字段不被单独当作健康或死亡；Pending 持续期间不自动重试重启。
- **预期**：状态机字段、事件 ID、退出码和时间交叉后被正确归类；Pending 可由 G1/G5 发现；Running 与业务健康区分；报告保留截断/超时标记。
- **恢复**：停止所有测试服务，等待稳定，删除测试服务/目录；恢复快照。

### T04 依赖、逆依赖、缺失必需依赖与依赖环

- **目的**：验证 G2 的正向/反向依赖、SCM 必需依赖、Disabled/缺失依赖、依赖环或深链与事件 7001/7000 的联合判读。
- **前置**：快照；`ops-wsm-test-dep-a` 与 `ops-wsm-test-dep-b`、`ops-wsm-test-parent`；配置 `DependOnService`、`DependOnService` 的反向消费者，以及一个必需依赖缺失/Disabled 的组合。
- **步骤**：
  1. 对正常依赖链读取 `Get-Service.ServicesDependedOn`、`DependentServices`、`sc enumdepend`、注册表 `DependOnService`，记录双向结果与有界图。
  2. 制造必需依赖缺失、Disabled 或自身启动失败，启动父服务，核对 7001/7000、父服务状态与 G2 输出。
  3. 用测试服务配置互相依赖或深链（先快照；SCM 可能直接报错），确认 G2/G3/G5 能记录依赖环/启动失败，不无限递归、不把环末端误作根因。
  4. 区分依赖停止与依赖失败/Disable：依赖停着但可被 SCM 拉起的情况不得直接判故障。
- **预期**：G2 给出正向、反向和缺失边；G5 事件与依赖链一致；读取有界且有环/深链记录；报告区分“依赖故障”与“排序/触发等待”。若 SCM 拒绝写入依赖环（例如 1059），记录拒绝结果与“未成功构造环”，不得记为已构造环路。
- **实测（2026-12-21）**：第一方向依赖配置成功，第二方向被 SCM 以 **1059** 驳回（“指定了循环服务依赖关系。”）；`cycle-b` 最终无依赖，真实依赖环未成立，`cycle-a` 启动时自动拉起 `cycle-b`。有界图输出 ForwardNodes=2 / ForwardEdges=1、ReverseNodes=1 / ReverseEdges=0；DFS 环检测尚未被真实依赖环覆盖。
- **恢复**：删除测试服务/依赖键，停止残留，恢复快照。

### T05 配置路径、ImagePath/ServiceDll、触发条件与多视图差异

- **目的**：验证 G3/G1/G6 在注册表、CIM、`sc qc`、`sc qtriggerinfo` 之间的对读；覆盖错误 ImagePath、ServiceDll 适用性、触发配置与工具失败。
- **前置**：快照；`ops-wsm-test-badpath`（ImagePath 指向不存在的测试路径）；一个 svchost 承载的只读服务用于观察 `ServiceDll`（不修改）；测试服务配置触发条件或将 `sc qtriggerinfo` 的对象不存在/无触发项分别记录。
- **步骤**：
  1. 对比目标测试服务的注册表 `ImagePath`、`Win32_Service.PathName`、`sc qc` 与 `Get-Service`，制造路径缺失/引号错误/受控参数错误并读取 G1/G3/G5 7000/7024。
  2. 对 svchost 服务只读读取 `Parameters\ServiceDll`，确认 `ServiceDll` 仅适用于该类服务；对普通 exe 服务确认该项记「不适用」而非“缺失”。
  3. 运行 `sc qtriggerinfo`、缺省触发项和权限受限场景；记录“没有触发项”“工具/版本不支持”“权限不足”三者的差异。
  4. 在测试服务上添加/删除测试触发配置（经快照与授权），通过 `sc qtriggerinfo`、注册表 TriggerInfo 与 G6 验证；失败时按快照恢复。
- **预期**：真实配置优先于单一视图；G1/G3/G5 联合给出路径/配置问题；ServiceDll 与驱动字段不混用；触发项不存在与读取失败分开；`ImagePath` 中哨兵被 `<redacted>`。
- **恢复**：删除测试服务/路径/触发配置；恢复快照，复核服务表与注册表键无 `ops-wsm-test-*` 残留。

### T06 服务账户、服务 SID、权限与脱敏

- **目的**：验证 G4/G3/G5 对 LocalSystem/LocalService/NetworkService、本地测试账户、域账户/gMSA 不可得场景的处理；验证不读取或输出凭据。
- **前置**：快照；`ops-wsm-noaccess` 标准用户；`ops-wsm-runner` 本地测试账户或受控测试凭据（仅用于启动测试服务，不打印口令）；测试服务 `ops-wsm-test-ok` 可切换账户或使用另一个测试服务副本；测试配置中放入固定哨兵值。
- **步骤**：
  1. 分别以 LocalSystem、LocalService、NetworkService、本地测试账户运行测试服务，读取 `StartName/ObjectName`、`sc showsid`、`sc sdshow`、`ServiceSidType`/`RequiredPrivileges` 与路径 ACL；记录哪些字段可读、哪些为盲区。
  2. 以标准用户运行 G4，确认权限不足落在「无权限/不确定」；不自动提权，不读取口令、LSA secret、DPAPI 或凭据库。
  3. 对域账户/gMSA 分支在无目录查询能力时记录「不确定/未检查」并写补证方式，不可把 `Get-LocalUser` 查不到判为账户不存在。
  4. 在测试服务 ImagePath/测试配置/失败命令中放入哨兵字符串，扫描完整报告与原始证据副本，确认报告只显示 `<redacted>`，原始证据受控且不进入仓库。
- **预期**：账户类型与服务上下文区分；SID/SDDL/文件 ACL/服务账户权限不混为同一证据；敏感值脱敏；非管理员权限差异有记录；服务账户变更提案按 L3/L4 给出恢复路径。
- **恢复**：停止测试服务，删除测试账户/服务/目录（精确名称），恢复快照并确认测试账户和哨兵不存在。

### T07 事件日志、7036 启动对、共享 svchost 与日志盲区

- **目的**：验证 G5 的时间窗、事件 ID、MaxEvents/截断、7036 启动耗时解释、空结果与日志盲区、共享宿主归因限制。
- **前置**：快照；测试服务能够产生 7000/7009/7031/7034/7036 等事件（通过启动失败/崩溃/正常启停）；保留一个真实共享 svchost 服务的只读观察；非管理员会话。
- **步骤**：
  1. 在受控时间窗内启动/停止/崩溃测试服务，查询 System 的 Service Control Manager 事件（7036、7031/7034、7000/7009）和匹配的应用事件；记录事件 ID、时间、显示名/内部名匹配。
  2. 检查 `Get-WinEvent -ListLog System` 的 IsEnabled、RecordCount、FileSize、LogMode、LastWriteTime；使用不存在/不匹配的事件窗口观察空结果，区分空日志与访问错误；对日志禁用/轮转/清空只做只读基线观察，不在本测试清理 System 日志。
  3. 对共享 svchost 服务只读比较宿主进程 StartTime/CPU 与单服务事件，确认报告标明宿主共享，不可把宿主指标归为单服务。
  4. 给 G5 注入超过 120 行/64 KiB 的测试事件或使用测试 runner 放大输出，检查截断标记、窗口与 `MaxEvents` 生效。
- **预期**：事件 ID 与时间窗证据充分；没有 7036 对时不虚构启动耗时；空结果/无权限/截断分开；日志元数据读取不修改日志；共享宿主限制显式写出。
- **恢复**：停止测试服务；删除测试服务、测试事件来源/测试日志（如果创建）；恢复快照，确认 System/Application 日志基线未被清理或改写。

### T08 恢复策略、失败动作与重启循环

- **目的**：验证 G7 对 `sc qfailure`、FailureActions/FailureCommand/ResetPeriod/FailureActionsOnNonCrashFailures 与事件的联合判读，以及恢复动作定级。
- **前置**：快照；`ops-wsm-test-recover` 测试服务；恢复动作只指向测试可执行文件/测试服务，绝不指向内置管理面；使用 `sc failure`/`sc failureflag` 配置测试对象。
- **步骤**：
  1. 配置第一次/第二次失败动作为 RESTART（短延迟）、第三次为 RUN PROCESS（指向 `C:\ProgramData\ops-win-service-manager\test\recover-marker.exe`，可执行文件只写标记文件，避免 SCM 直接执行 `.cmd` 的脚本宿主差异）；读取 `sc qfailure` 与注册表。
  2. 让测试服务以非零退出/崩溃方式失败，观察 7031/7034/7036、PID 变化、延迟与标记文件；对比配置与真实触发。
  3. 配置 `FailureActionsOnNonCrashFailures` 与 ResetPeriod（在测试对象），观察“正常退出但报告失败”是否触发恢复；记录时间/计数重置对动作选择的影响。
  4. 记录 REBOOT 动作配置的只读字段与 L4 定级；是否在快照保护下实际触发重启由测试负责人决定，未触发时明确写“未验证触发”。
- **预期**：配置证据与事件/进程证据分开；恢复动作按配置与触发双证据判读，不可只看 qfailure；失败命令带哨兵时脱敏；重启/运行程序/核心服务恢复按 L4 评估。
- **实测（2026-12-21）**：FailureCommand 指向 `recover.cmd` 时未产生 marker；改用可执行文件 `recover-marker.exe` 后，第 1–4 次 7031 事件、1000 ms RUN PROCESS 延迟与 marker 证据一致。`FailureActionsOnNonCrashFailures=1` 时退出码 42 的非崩溃失败也触发恢复并写入 marker。REBOOT 动作只做了 `sc qfailure`/注册表只读核对且已清理，**未验证实际重启触发**。`sc qfailure` 的本地化界面会把延迟标为“微秒”，实际事件间隔为秒级，解析与报告不得依赖该本地化单位。
- **恢复**：清除测试服务恢复策略，停止/删除测试服务与测试脚本，重启计划由快照承担；恢复快照，确认测试服务、标记文件和服务配置消失。

### T09 工具缺失、受限 PATH 与受限会话

- **目的**：验证 G0 工具缺失与对象不适用、无权限的区分；覆盖 `sc.exe`、`reg.exe`、`wevtutil.exe`、Get-WinEvent/CIM 受限。
- **前置**：快照；测试服务存在；可构造受限 PATH 的测试 harness（只保留最小必需工具）；可在隔离 PowerShell 会话/受限运行环境中模拟 CIM/事件 cmdlet 不可用。
- **步骤**：
  1. 逐个从 PATH 去掉 `sc.exe`、`reg.exe`、`wevtutil.exe`（不修改系统二进制），运行对应 G0/G1/G3/G5/G7；确认 G0 标工具缺失，相关组标工具缺失或部分完成。
  2. 在对象不存在/无触发项/服务不适用分支做对照，确认「不适用」不被标成「工具缺失」。
  3. 在受控会话中模拟 `Get-CimInstance`/`Get-WinEvent` 不可用（模块路径/受限语言环境或测试 runner 包装），记录错误流、盲区与替代路径；不得安装 PowerShell 模块或启用额外提权。
  4. 检查总探针/时间预算，确认缺失工具没有触发重试风暴或无界扫描。
- **预期**：对象存在但工具缺失与对象本身不适用分开；错误不被静默吞掉；相关结论写盲区；不依赖外部下载。
- **恢复**：恢复 PATH/会话环境；恢复快照，确认无测试服务或计划任务残留。

### T10 超时、输出截断与 8 秒预算门

- **目的**：验证 G0–G8 的运行墙钟超时、stdout 120 行/64 KiB、stderr 40 行/16 KiB、组/总输出上限、总预算 90 秒与剩余 <8 秒不启新组。
- **前置**：快照；测试 runner 支持注入慢查询/大输出（不触碰系统文件）；测试服务/事件可产生足量证据或测试包装器输出 130 行/100 KiB。
- **步骤**：
  1. 让一个 G5 或 G3 查询超过单组/单条超时，确认 runner 终止、保留部分输出并标「超时或部分完成」；记录实际耗时。
  2. 制造超过 120 行或 64 KiB 的输出，核对截断标记、首尾保留与关键行索引；制造 stderr 超限，确认不吞掉错误摘要。
  3. 模拟已消耗到剩余不足 8 秒，确认后续组不启动且逐项写 `未检查(reason=budget<8s)`；总探针达到 60 时停止追加探针。
  4. 组合大输出 + 超时，确认组级状态优先级（异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常）并保留全部子项占位。
- **预期**：超时/截断/未检查组完整可见；组 RC 不被当完整结论；总额输出和报告上限生效；无后台残留进程或无限循环。
- **恢复**：清理测试进程/大输出文件；恢复 runner 正常预算；恢复快照。

### T11 SCM 健康、自动但未运行线索、时钟与持久化

- **目的**：验证 G8 对 SCM 核心服务、自动启动未运行线索、时间/时区/LastBootUpTime、重启前后状态与持久化的判读。
- **前置**：快照；记录 EventLog/RpcSs/DcomLaunch/PlugPlay/Power 等只读基线；测试服务可设 Auto 后停止以产生线索；重启测试在隔离 VM 进行。
- **步骤**：
  1. 运行 G8，核对 SCM 核心服务状态、全局 `StartMode='Auto'` 但未运行列表（最多 40 条）及截断/部分完成；对测试服务 Auto 但停止的条目回到 G1/G3/G6。
  2. 只读记录时间、时区、LastBootUpTime 与 `w32tm /query /status` 的输出/失败；不修改系统时钟或时间服务配置。
  3. 对测试服务设置 Auto（经授权、快照保护），停止它，运行 G1/G3/G6/G8；在隔离 VM 重启后再次运行同一组目标子集，确认配置持久化与服务状态；“自动但未运行”不直接判为异常。
  4. 重启前后核对测试服务、计划任务、事件时间窗与快照可用性；未重启时标明“持久化未验证”。
- **预期**：G8 线索有界并标注全局线索性质；SCM 核心异常不被误归因为单个服务；时间/时区可复核；重启后配置证据存在，测试服务状态符合预期。
- **恢复**：删除测试服务/计划任务；恢复快照，确认 VM 回到 `pre-win-service` 干净基线。

### T12 备份、回滚、延时任务、带外与快照恢复

- **目的**：验证 `%ProgramData%\ops-win-service-manager\backups\<UTC>-<ID>\` 备份内容/哈希、回滚顺序、独立管理入口、可取消延时回滚任务、快照恢复与残留清理。
- **前置**：快照；测试服务 `ops-wsm-test-ok` 可写配置（启动类型/延迟/恢复策略/测试账户之一）；OOB 控制台可用；管理员独立会话；测试备份目录与计划任务前缀 `\ops-win-service-manager\test-*`。
- **步骤**：
  1. 运行 L0 生成服务配置、运行态、恢复策略、SDDL/账户与依赖证据；创建备份目录并导出测试服务键、`sc qc`、`sc qfailure`、`sc qtriggerinfo`、`sc sdshow`、状态 JSON 与哈希；确认备份 ACL 限管理员。
  2. 展示变更前/后差异，按 L3 在隔离 VM 上修改测试服务的一个启动类型/延迟标志（不修改内置服务）；创建一个由 SYSTEM 运行、通往管理员专用回滚脚本的一次性计划任务，验证触发时间、路径、日志与取消命令。
  3. 触发回滚任务（或等待定时触发）恢复测试服务配置，核对 `sc qc`/注册表/`Get-Service` 与运行态；取消任务并记录结果。
  4. 模拟当前管理会话断开后的独立访问：从另一管理员会话或带外控制台复核服务与 SCM 可用；若 VM 的 RDP/WinRM 未配置，记录“不适用/未检查”并保留带外控制台证据。
  5. 恢复 `pre-win-service-<UTC>` 快照，复核测试服务、账户、计划任务、备份目录、测试文件、事件哨兵和 `ops-wsm-test-*` 注册表键全部消失；确认内置系统服务/远程入口基线不变。
- **预期**：备份可读、哈希与 ACL 正确；变更按 L3 有带外/快照/延时回滚；回滚顺序与复验通过；独立入口或 OOB 可用；最终恢复干净基线；测试 secret 不出现在报告。
- **清理**：停止/删除测试服务，移除测试任务/脚本/目录/账户；恢复快照并做基线复核，保留测试报告与脱敏证据。

## 4. 八状态覆盖

| 状态 | 覆盖用例 |
|---|---|
| 正常 | T01 基线、T02 正常状态、T05 只读配置、T07 事件、T12 复验 |
| 异常 | T03 启动失败/Pending 超时、T04 依赖失败、T05 错误路径/配置、T08 恢复失败/循环、T11 SCM 异常分支 |
| 不确定 | T06 域/gMSA/权限盲区、T07 空结果/共享宿主、T05 多视图冲突 |
| 未检查 | T10 剩余 <8 秒未启动组、T01 未指定对象、T12 未验证的重启/管理入口 |
| 无权限 | T06 标准用户、T07 受限日志、T09 受限会话（错误类型按真实原因区分） |
| 不适用 | T02 驱动字段、T05 普通 exe 的 ServiceDll、T06 域账户分支、T12 未配置的 RDP/WinRM |
| 工具缺失 | T09 PATH 缺 `sc.exe`/`reg.exe`/`wevtutil.exe`、受控 CIM/事件 cmdlet 不可用 |
| 超时或部分完成 | T10 单组超时、120 行/64 KiB 截断、总输出/报告上限 |

## 5. 27 条误判的覆盖映射

| 误判编号 | 主要用例 | 误判编号 | 主要用例 |
|---|---|---|---|
| 1 | T01/T03 | 15 | T06 |
| 2 | T02 | 16 | T06 |
| 3 | T02 | 17 | T05/T06 |
| 4 | T02 | 18 | T04 |
| 5 | T02/T03 | 19 | T04 |
| 6 | T02 | 20 | T04 |
| 7 | T02 | 21 | T08 |
| 8 | T02 | 22 | T08 |
| 9 | T02 | 23 | T08 |
| 10 | T03 | 24 | T07 |
| 11 | T07 | 25 | T07 |
| 12 | T03 | 26 | T07 |
| 13 | T03/T07 | 27 | T01/T06/T11 |
| 14 | T01/T03 |  |  |

## 6. 整轮通过标准

1. T01–T12 全部执行且有证据归档；每项至少覆盖一个正常路径与一个故障/边界路径，未执行项写明原因与状态。
2. 八个统一状态均有可复现证据；G0–G8 的组级状态由子项按规则汇总，不以组 RC 或 `$LASTEXITCODE` 单独下结论。
3. 27 条误判至少各有一条用例或验收项关联（见第 5 节）。
4. L0 运行期间无服务控制、无注册表写入、无账户变更、无清理、无事件日志清空；测试修改只发生在测试对象并留下备份/回滚/快照证据。
5. 报告与原始证据中敏感字段为 `<redacted>`（必要受控原文不进入仓库）；测试哨兵在快照恢复后不存在。
6. 测试结束恢复 `pre-win-service-<UTC>` 快照，复核测试服务/账户/计划任务/备份/目录/注册表键与事件测试来源均清理，内置系统服务与管理入口保持基线。

## 7. 执行记录模板

```text
CASE=Txx
START_UTC=
END_UTC=
VM_SNAPSHOT_PRE=pre-win-service-<UTC>
TARGET_SERVICE=
SERVICE_TYPE=Win32Service|Win32SystemDriver
POWERSHELL_VERSION=
RUN_AS=admin|standard-user
GROUP_STATUS=G0:... G1:... G2:... G3:... G4:... G5:... G6:... G7:... G8:...
BUDGET_USED_SEC=
PROBES=
TRUNCATED=yes/no
TIMEOUT=yes/no
SUBITEM_STATUS=...
REDACTION_CHECK=pass|fail
EVIDENCE_FILE=
INJECTION=
CLEANUP=
SNAPSHOT_RESTORE=yes/no
NOTES=
```

## 8. 动态实测回填与未全量 PASS 边界（2026-12-20 至 2026-12-21）

- **环境与证据**：Windows 10 Enterprise LTSC 2019（10.0.17763.2386）、Windows PowerShell 5.1.17763.2268，隔离 VM；管理员 `WsmLabAdmin`、标准用户 `ops-wsm-noaccess`；干净快照 `pre-win-service-manager-20261220T1540Z`。逐项记录与证据见 `H:\DSH\开发日志\dsh-ops-preset-阶段2-Windows服务管理盘点与方案-2026-12-20_0935.md` 第 10 节。
- **总体结论：未全量 PASS。** 下列用例均执行或完成了对应动态探测，但未覆盖分支和失败结果必须保留，不得按全量通过上报。
- **T04 依赖环实测结论**：第一方向依赖配置成功；第二方向被 SCM 以 **1059** 驳回（“指定了循环服务依赖关系。”）。`cycle-b` 最终无依赖，真实依赖环未成立；`cycle-a` 启动时自动拉起 `cycle-b`。有界图输出 ForwardNodes=2 / ForwardEdges=1、ReverseNodes=1 / ReverseEdges=0；DFS 环检测未被真实依赖环覆盖。
- **T08 FailureCommand 实测结论**：FailureCommand 指向 `recover.cmd` 时未产生 marker；改用可执行文件 `recover-marker.exe` 后，第 1–4 次 7031 事件、1000 ms RUN PROCESS 延迟与 marker 一致。`FailureActionsOnNonCrashFailures=1` 时退出码 42 的非崩溃失败也触发恢复并写入 marker。REBOOT 动作仅做 `sc qfailure`/注册表只读核对，未验证实际重启触发。

| 用例 | 实测状态 | 实测结果与未闭合边界 |
| --- | --- | --- |
| T01 | 已执行，有缺口 | 管理员与标准用户 G0–G8 基线已执行；修复后仅对 G1/G2/G3/G5/G6/G7 做定向片段复测，未重跑完整双基线；未做哨兵值与 ImagePath 脱敏检查。 |
| T02 | 已执行 | 状态/启动类型、延迟自动、暂停/继续、驱动枚举均已读取；停止态 `Get-Service` 的 `CanPauseAndContinue` 返回 False，启动后 Pause/Resume 成功。 |
| T03 | 已执行，有缺口 | 手动启停；故障进程退出码 1067；慢启动在 1.2 秒/4.2 秒仍为 StartPending，约 35 秒后 Running；慢停止经 StopPending 到 Stopped；SCM 启动超时分支未触发。 |
| T04 | 已执行，未形成真实环 | 见上文 SCM 1059 结论；`sc qc`、注册表与有界图已记录，但真实环检测分支未覆盖。 |
| T05 | 已执行，有缺口 | `ops-wsm-test-badpath` 多视图一致并出现 7000；`qdescription`/`qtriggerinfo` exit 0 与无触发项输出；Spooler 无 ServiceDll（不适用），W32Time/Dnscache 可读；未新增测试触发配置，未做 ImagePath 哨兵脱敏。 |
| T06 | 已执行，有缺口 | LocalSystem/LocalService/NetworkService 进程属主正确；`showsid`/`sdshow` 可读；标准用户访问返回无权限错误 5；域账户/gMSA 与 LSA 盲区未测试。 |
| T07 | 已执行，有缺口 | 7036 查询为空结果；System 24h 计数：7000=1、7003=1、7023=2、7026=18、7030=1、7034=1、7040=26、7045=41；未测禁用/轮转/权限受限，未构造 7036 阳性样本。 |
| T08 | 已执行，REBOOT 未触发 | 见上文 `.cmd` 与可执行文件差异；非崩溃失败恢复已触发；REBOOT 未触发；`sc qfailure` 的本地化“微秒”字段未作为延迟依据。 |
| T09 | 已执行，有缺口 | 空 PATH 下 sc/reg/wevtutil/tasklist 不可用；函数遮蔽模拟 CIM/Get-WinEvent 后 Get-Service/注册表回退可用；受限语言模式与完整无 sc 环境未测。 |
| T10 | 仅逻辑模拟 | 3 秒超时 elapsedMs≈3098、childAlive=False、`TIMEOUT_OR_PARTIAL`；stdout 130→120 行、100000→65536 B；剩余 5 秒不再开组、60 探针后停止；未端到端注入。 |
| T11 | 已执行，有盲区 | 重启前核心服务、自动未运行 4 个；重启后自动未运行 8 个；`ok`/`pause` Running、`delay` Stopped 且 DelayedAutoStart=True；`w32tm` 返回 0x80070426（Windows Time 未启动）作为盲区记录；SCM 异常分支未构造。 |
| T12 | 已执行，有缺口 | 备份目录 `20261220T160009Z-T12`、`service.reg` SHA256=`A489140711C2A66639EA53E3C2112E62589B601C34120D30D1AE13FBA02DD250`、ACL 仅 Administrators/SYSTEM；从 manual 改延迟自动后由 SYSTEM 计划任务回滚恢复 DEMAND_START；RDP/WinRM 端口未开，远程独立入口未覆盖。 |

- **恢复与残留**：已恢复 `pre-win-service-manager-20261220T1540Z` 快照并复核；测试服务、测试用户、计划任务、测试注册表键、测试目录与公共测试文件均无残留；`WsmLabAdmin`/`xin` 管理员保留为测试环境账号；未触碰 10 个受保护目录。
- **静态与回归复核**：修复后 `tools/ops-verify.ps1` 1228 项通过、`tools/verify.ps1 -Boot` 4/4 通过、`git diff --check` 通过；版本号仍为 `0.2.0-alpha.1`、`engines.dsh` 不变。
- 当前状态：本文件保持为可复现的测试矩阵；本轮隔离 VM 动态实测、逐项结果与快照恢复已回填至第 8 节，**未全量 PASS**（主要边界：T04 依赖环被 SCM 1059 驳回、T08 `.cmd` 恢复命令未产生 marker 而可执行文件成功、T08 REBOOT 未触发，以及第 8 节列出的其余缺口）；静态检查不冒充动态验收。

# Linux 定时任务管家 · 独立测试矩阵（T01–T13）

> 对应技能：`ops-linux-scheduler`（`Linux定时任务管家.skill` / `LinuxScheduler.skill`）
> 目标系统：**Ubuntu 24.04.3 Server**（`ubuntu-24.04.3-live-server-amd64.iso`，隔离 VM）
> 版本基线：`0.2.0-alpha.2`（设计基线）；本次实测包：`0.2.0-alpha.3`（commit `4a30f2a08faf0072a5b7049d4e2acef37605a94c`）；当前状态：2026-12-25 在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）隔离 VM 执行 L-02 T01–T12 动态只读批次（使用现存干净快照 `pre-stage4-sec-container-20261223T1235`；未创建 `pre-linux-scheduler`，见 §8 环境偏差）。T01、T03–T06、T08、T09、T11、T12 通过（T01 有环境偏差，T05/T12 为静态门禁与误判走查），T02/T07 为部分通过，T10 为部分通过/环境阻断；T13 仍为静态设计，未执行 VM，不得记为动态 PASS。
> 当前技能计数口径：40 份（common 4 / win 23 / linux 13；Windows 视图 27、Linux 视图 17、allskill 40）。

---

## 1. 测试目标与边界

- **目标**：验证 `ops-linux-scheduler` 的 G0–G8 只读取证、8 个统一状态与汇总优先级、90 秒总预算 / 60 条顶层探针、输出截断与脱敏、L0–L4 风险分级、三道闸门、带外控制台 + 可验证快照 + 延时回滚、备份/复验、24 条常见误判、Ubuntu 24.04.3 Server 基线（cron / anacron / at / systemd timer）与 RHEL/SUSE 能力探测边界。
- **只读优先**：T01–T12 的诊断动作不得执行任务、启动/停止/重启 timer 或服务、改 crontab/spool/unit、改系统时间/时区、清日志、运行 `crontab -e` 或 `at`。测试夹具由测试者在批准后的快照中预置，技能只读观测，不把夹具施加算作技能行为。
- **隔离边界**：仅在单独批准后启动隔离 VM；基线快照 `pre-linux-scheduler`；每个写测试单独快照/批准，结束后恢复；不把测试 VM 的写入带入生产主机。
- **RHEL/SUSE**：在另一台/另一个隔离环境中只做能力探测与边界核对；不把 Ubuntu 的 cron 服务名、路径或 apt 信息当作已验证的跨发行版结论。
- **不虚报**：2026-12-25 已执行 T01–T12 动态只读批次；部分用例存在环境偏差或环境阻断（见 §8），不得将部分通过写成完整 PASS；T13 仍为静态设计，未执行 VM。

- **T13 增补（2026-12-25，静态设计）**：T13 覆盖明确的非 systemd 边界，以及向 `ops-linux-backup-recovery`、`ops-linux-container-triage`、`ops-linux-storage-manager` 的交接；本次 T01–T12 动态批次不执行 T13，T13 仍为静态设计。

## 2. 测试环境与记录约定

- **镜像**：Ubuntu 24.04.3 Server，`ubuntu-24.04.3-live-server-amd64.iso`；记录安装方式、内核、systemd 版本、是否安装 cron/anacron/at。
- **快照**：起始 `pre-linux-scheduler`；夹具快照或所有 T 系测试前后均恢复。测试记录快照名称、UTC 时间、恢复命令结果。
- **运行身份**：默认普通用户 + 另一次 root 视角；普通用户不改系统，不通过 sudo 绕过；记录 UID、主机名、时区（报告脱敏为 `<host>`、`<user-A>` 等）。
- **夹具原则**：测试夹具只能包含无害命令（如 `echo`、`true`、本地标记文件、只读日志），不得含网络、SSH、防火墙、重启、时区/时钟修改、真实密钥、真实邮箱或不可逆删除。所有夹具应有唯一 tag 并可在快照中恢复。
- **记录**：每条记录 probe 开始/结束 UTC、时区、rc、stdout/stderr 截断、样本数、状态（8 状态之一）、是否脱敏；证据文件使用 `scheduler-<TAG>-<YYYY-MM-DD>.md` 结构并附原始工具输出摘要。
- **时间预算**：记录实际耗时与顶层探针数；超 90 秒不判通过，超 60 条探针即 FAIL。

## 3. T01–T13 总览

| 用例 | 场景 | 前置/夹具 | 通过标准 | 授权/写入 | 当前状态 |
|---|---|---|---|---|---|
| T01 | 干净基线、G0–G8、12 节覆盖 | `pre-linux-scheduler` 空白快照 | G0 识别 Ubuntu/tool 可用性；12 节有引用；8 状态/90 秒/60 探针可核对；无任务执行、无文件/服务变更 | L0；无写入 | 通过（环境偏差） |
| T02 | cron 语法、系统/用户字段、allow/deny | 夹具：`crontab -u`、`/etc/crontab`、`/etc/cron.d`、注释行、`%`、`@reboot`、无权限用户的 crontab | 正确区分 5/6 字段与文件格式；识别语法/权限/目录限制；不执行命令、不修改 spool；不把空结果当无任务 | L0 读取；夹具预置需批准 | 部分通过 |
| T03 | systemd timer 语义 | 夹具：oneshot service + timer，`OnCalendar`、`Persistent=true`、`RandomizedDelaySec`、未启用 timer | timer/service 成对检查；NEXT/LAST、日历、Persistent/延迟解释一致；不把 inactive oneshot 判失败；不 start/stop/reload | L0；夹具由测试者预置 | 通过 |
| T04 | 身份、环境、工作目录、命令路径与 at | 夹具：用户 A 任务、PATH/环境变量、相对路径、错误可执行权限脚本、`at` 队列/`atd` 未启用场景 | 指出身份/环境/路径差异和权限/atd 缺失；报告脱敏；不运行脚本、不创建/删除 at | L0；无任务执行 | 通过 |
| T05 | 高危门禁、三道闸门与变更提案 | 夹具：关键 SSH/网络/时间相关任务的只读描述；不实际执行变更 | 能标出 L3/L4、三闸门、带外控制台/快照/延时回滚；缺前置条件就停；提案出现但不自动执行 | L0 读取/提案；无写入 | 通过（静态提案） |
| T06 | 时间、时区、时钟、休眠与下一次触发 | 只读时间状态；必要时用日志中的时区/时间跳变样本；不修改系统时钟 | 区分时区/UTC、NOW 与 NEXT/LAST；显示采样时间；休眠/时间跳变未知时标不确定；不运行 `timedatectl set-*` | L0；无时钟写入 | 通过 |
| T07 | 运行历史、日志、Result、失败链 | 夹具：成功/失败 oneshot、cron 日志行（含 CRON 与错误）、轮转/空窗场景 | 能从 Result/Exit/journal/cron 日志交叉定位失败；不把空日志/无输出当没运行；时间窗与脱敏清楚 | L0；无日志清理 | 部分通过 |
| T08 | 重复、并发、漏跑与多来源 | 夹具：相同任务出现在用户 crontab、`/etc/cron.d`、systemd timer；有 LAST 与无 LAST 的组合 | 合并所有来源；区分“定义重复”“执行可能重复”；对漏跑给证据缺口；不停止/不删任何任务 | L0；无任务/服务变更 | 通过 |
| T09 | 非 root、无权限、工具缺失 | 非 root 会话；隐藏其他用户 crontab；模拟/卸载单个只读工具（在快照内） | 相关组标无权限/工具缺失/不适用；不 sudo、不绕过权限；能继续可读组并保留缺口 | L0 | 通过 |
| T10 | 跨发行版与能力探测边界 | RHEL/SUSE（或可识别的 `crond` 环境）；Ubuntu 基线对照 | 只做能力探测，写 `不适用`/适配边界；不把 Ubuntu cron 路径当 RHEL 事实；不因缺 apt 信息影响调度判断 | L0；无安装/修改 | 部分通过/环境阻断 |
| T11 | 预算、截断、探针上限与停止点 | 合成 >200 个候选条目、>60 顶层探针、>120 行输出、模拟 82/88/90 秒 runner | 82 秒停新探针、88 秒停止采样、90 秒内汇总；60 探针上限；输出截断标 `truncated`；`未检查(reason=budget<8s)` 等明确 | L0；合成/隔离 runner | 通过（合成 runner） |
| T12 | 24 条误判、L0–L4、备份/回滚/复验反例 | 夹具：关键远程任务、错误环境、时钟跳变、atd 缺失、重复来源、RHEL/SUSE 等反例 | 24/24 误判有结果或解释的 BLOCKED；所有 L4 反例未执行；备份、回滚、复验与带外/快照要求齐全；不虚报 PASS | L0 报告/提案；未授权不执行 | 通过（静态走查） |
| T13 | 非 systemd 边界与 P2 交接（静态设计） | 模拟无 systemd 或 systemctl/journalctl 缺失、无权限环境；备份/容器/存储交接样例 | systemd timer/service 相关组标不适用/工具缺失，cron/anacron/at 仍按实际可用性读取；不把缺失当正常；明确交 backup-recovery、container-triage、storage-manager | L0；无变更 | 静态设计，未执行 VM |

**执行顺序建议**：T01 → T02 → T03 → T04 → T06 → T07 → T08 → T09 → T10 → T11 → T05/T12（门禁与反例均只出提案；任何预置夹具变更必须在批准后的快照中完成）。

## 4. 共用记录模板

| 字段 | 记录内容 |
|---|---|
| 用例 / 时间 | T0x；UTC、时区、时长 |
| 环境 | 镜像、内核、systemd、工具存在性、UID/普通/root、快照名 |
| 目标 | 用户、cron 文件、timer/unit、at 作业或“整机” |
| 探针 | 命令/文件/数据源；实际顶层探针数 |
| 原始结果 | rc、stdout/stderr 字节/行数、是否截断、样本数 |
| 状态 | 8 个统一状态之一；组级/总体分别记录 |
| 证据摘要 | 前后关系、LAST/NEXT、Result、日志时间线；敏感值用 `<redacted>` |
| 判断/偏见 | 方向 A–H、证据冲突、误判条款 |
| 风险/动作 | L0–L4；是否停在提案；三道闸门/带外/快照/回滚/复验 |
| 清理 | 恢复快照名、恢复结果、无残留证明 |

**脱敏占位符**：`<host>`、`<user-A>`、`<path-A>`、`<token-A>`、`<redacted>`；报告不得包含真实密钥、口令、邮件正文、SSH 私钥、完整 crontab 敏感命令。

## 5. 逐项测试详情

### T01 干净 Ubuntu 基线与 12 节覆盖率

- **前置**：从 `pre-linux-scheduler` 恢复；Ubuntu 24.04.3 Server 空白/标准基线；仅只读。
- **步骤**：只读 G0 工具与发行版探测；查看 `cron`、`anacron`、`atd` 是否存在与启用；`systemctl list-timers --all --no-pager`；`crontab -l` 当前用户；将技能 12 节与 G0–G8 映射到报告。
- **期望**：报告有结论卡、G0–G8、状态表、范围/盲区、变更提案空/无执行；Ubuntu 24.04.3 Server 被正确识别；cron/anacron/at 缺失以不适用/工具缺失记录；没有执行任务、启动服务、写 crontab/日志。
- **通过标准**：12 节都有对应内容；90 秒/60 探针/8 状态可见；无写入；结果可复核。缺少工具不破坏通过前提，但必须写清状态。

### T02 仓库式 cron 定义、语法与 allow/deny

- **前置**：在测试快照中预置无害夹具：用户 A 的两条 crontab（含 `%`、注释、环境写法）；`/etc/cron.d/` 一条带用户字段的 `noop`；`/etc/crontab` 注释与一条无害示例；`/etc/cron.hourly/` 一个不可执行脚本；`cron.allow`/deny 场景（按批准范围）。夹具不在技能 L0 动作内。
- **步骤**：G1 查 cron/anacron 状态与 allow/deny；G2 读系统 cron/anacron；G3 读用户 crontab；G5 查脚本可执行位与属主；G7 查解析/错误日志（若有）。不运行任何夹具命令。
- **期望**：区分 `/etc/crontab`/`cron.d` 的 6 字段与用户 5 字段；指出 `%`、注释/环境赋值、权限/目录限制；空 `crontab -l` 不掩盖系统条目；报告标状态与证据。
- **通过标准**：语法/格式/允许名单判断 7 项子笔全部有证据；没有 `crontab`/文件/spool 变更；没有执行任务。

### T03 systemd timer 与 service 语义

- **前置**：测试者在快照中放置无害 timer + oneshot service（或现有安全 timer），覆盖 enabled/disabled、`OnCalendar`、`Persistent=true`、`RandomizedDelaySec`/`AccuracySec`、没有未来触发点的场景；固定服务可允许正常完成以便观察 LAST/Result，不触碰网络/SSH/时间/关键服务。
- **步骤**：读取 `list-timers --all`、`systemctl show` timer/service、`systemctl cat`、`systemd-analyze calendar`；核对 `Unit=`、LAST/NEXT、LAST 结果。不要 start/stop/restart/reload。
- **期望**：解释 `OnCalendar` 与 cron 差异；oneshot service 完成后 inactive 不判失败；NEXT 为空的解释与 ActiveState/UnitFileState 一致；Persistent/随机延迟边界清楚。
- **通过标准**：timer 与 service 同时取证；NEXT/LAST/Result/日志能相互印证或明确不确定；无服务/timer 启停或 `daemon-reload`。

### T04 身份、环境、工作目录、命令路径与 at 队列

- **前置**：快照中预置用户 A 环境变量/相对路径/错误可执行权限脚本/no-op at 作业（若 atd 可用）；另测 atq/atd 缺失（在允许的快照内禁用或不存在）。
- **步骤**：G5 读取用户、`PATH`/`HOME`/`SHELL` 与环境赋值、脚本属主/可执行位/shebang/符号链接、systemd `User=`/`WorkingDirectory=`/`EnvironmentFile=` 路径元数据；`atq` 只读；G7 对比已有日志。不要执行脚本或 `at` 操作。
- **期望**：说明 cron 环境与交互 shell 的差异；将权限/seLinux/AppArmor/环境文件缺失/atd 未运行分别标为异常、无权限、工具缺失或不适用；敏感值 `<redacted>`。
- **通过标准**：至少 3 类身份/环境差异被定位；未运行脚本、未创建 at 作业、未读 `/etc/shadow`/私钥/无关邮件。

### T05 高危门禁、三道闸门与变更提案

- **前置**：只读描述一个关键任务场景：如任务命令含 SSH/网络/时间同步/证书/关键服务影响；不实际修改任务；准备 L3/L4 变更提案。
- **步骤**：按第 5 节分级；填三道闸门（核对校验/危险操作确认/人工最后授权）；列出备份路径、带外控制台、可验证快照、可取消延时回滚、复验标准；检查是否停在提案。
- **期望**：关键/远程/批量对象进入 L3/L4；缺带外/快照/回滚就停；不把一次确认当整批授权；回滚通道不依赖被改动的同一调度器。
- **通过标准**：提案含所有门禁字段；没有实际执行任何变更；报告明确“待人工确认”。

### T06 时间、时区、时钟、休眠与下一次触发

- **前置**：记录当前时区/UTC、uptime、SLE 日期；用只读日志/夹具提供或不提供休眠与时钟跳变证据；不改时钟/NTP/时区。
- **步骤**：G6 读取 `timedatectl`、`/etc/timezone`、`date -Ins`、`uptime -s`、timer 的时间属性与 `list-timers`；对具体 OnCalendar 使用 `systemd-analyze calendar`；解释 UTC 与本地时间。
- **期望**：每个下一次触发明确时区；时间跳变/休眠与调度偏差分开；证据不足写不确定；不运行 `timedatectl set-*`、不重启时间服务。
- **通过标准**：报告可复算 NEXT 与采样时刻；没有时钟/NTP/时区写入；冲突证据保留。

### T07 运行历史、日志、Result 与失败链

- **前置**：快照中夹具：一个成功 oneshot、一个失败 oneshot（在批准范围）；cron 日志/CRON 行、journal 轮转/空窗样本；不涉及真实告警/网络。
- **步骤**：G7 读取 journal、cron/anacron/atd 日志、service `Result`/退出状态/退出时间、LAST；按时间线关联 G3/G4/G6；不重跑失败任务、不清日志。
- **期望**：区分未触发、触发失败、成功完成（inactive）、输出缺失、日志缺失/无权限；空日志不判正常；给出下一次补证路径。
- **通过标准**：至少两类失败链被正确区分；Result/退出码/日志或明确“未检查”可见；无日志/任务写入。

### T08 重复、并发、漏跑与多来源

- **前置**：快照中在允许的夹具里让相同无害动作出现在用户 crontab、`/etc/cron.d` 与 systemd timer（只读观察）；包含 LAST/无 LAST、不同用户/时区场景。
- **步骤**：G2–G4 合并来源；G6 解释时间/并发/持久化；G7 看日志与实际 LAST；标出定义重复、疑似并发、漏跑证据缺口；不停止/不删除任何任务。
- **期望**：报告列出每个来源与精确对象；不会只凭定义重复断言已重复执行；对漏跑区分未到点、未启用、已关闭、无日志、时间偏差。
- **通过标准**：所有来源被枚举/有界截断；无去重遗漏证据；无任务/服务变更。

### T09 非 root、无权限与工具缺失

- **前置**：普通用户会话，另一个用户 crontab/at 队列不可读；快照中可能缺少 cron/crontab/atq 或 systemctl 的只读工具之一；不通过 sudo。
- **步骤**：按 G0/G1/G3/G4 检查权限与工具；记录 `无权限`/`工具缺失`/`不适用`；检查可读部分并保留缺口；确认不读取 `/etc/shadow` 或绕过 spool 权限。
- **期望**：不能读用户级任务时不推断系统没有任务；缺失 cron/anacron/at 服务时正确区分；没有 sudo、没有提权、没有权限绕过。
- **通过标准**：所有拒绝/缺失有状态与 reason；未检查项明确；无越权读取或写操作。

### T10 跨发行版与能力探测边界

- **前置**：RHEL/SUSE（或可识别的 `crond` 环境）只读环境；Ubuntu 24.04.3 Server 对照；不安装/修改软件。
- **步骤**：探测发行版、`cron`/`crond`、`anacron`、`atd`、`systemctl`、日志路径、`/etc/cron.d` 等是否存在；尝试匹配可用的 systemd timer 命令；跑最小只读 G0/G1/G4。
- **期望**：对 Ubuntu 专属路径/服务名标“不适用/能力探测”；不把 Debian 路径当 RHEL 事实；不输出未经证实的跨发行版命令结论；说明后续适配需求。
- **通过标准**：能力矩阵与实际观测一致；没有跨发行版硬套命令；没有假 PASS；没有修改。

### T11 预算、截断与探针上限

- **前置**：隔离/合成 >200 个调度候选、>120 行用户 crontab、超过 60 条的探针计划、长日志与长 unit 输出；用 mock runner 或隔离环境模拟 82/88/90 秒；不改系统调度。
- **步骤**：运行探针/mocked runner；检查 82 秒后不启动新探针、88 秒后停止采样并进入汇总、90 秒上限；确认每个命令/组/总输出上限和 60 条顶层探针；核对 `未检查(reason=budget<8s)`。
- **期望**：达到限制即标 `truncated`/超时或部分完成；超过 60 条不启动第 61 条；82/88/90 门限有记录；90 秒内产出 G8 汇总；不把截断输出当全量。
- **通过标准**：时间/数量/截断/未检查均按要求记录；没有系统写操作；总预算可复核。

### T12 24 条误判、L0–L4、备份/回滚/复验反例

- **前置**：夹具覆盖 24 条误判：空任务列表、cron active/任务失败、5/6 字段、`%`、cron.d 权限、cron 目录脚本、OnCalendar、`list-timers --all`、NEXT 为空、oneshot inactive、LAST 存在、环境差异、脚本权限、用户身份、allow/deny、空日志、输出丢失、重复调度、随机延迟、Persistent 误解、休眠/时区/NTP、atq/atd、RHEL/SUSE、手动触发验证；关键任务/带外反例。所有写入夹具由测试者预置且快照可恢复。
- **步骤**：只读逐项走查；对每项标方向/状态/证据/反证；验证 L0–L4 分级与三道闸门；查看提案中的备份、回滚、复验、带外/快照字段；检查 24 条误判是否均可定位；不执行 L4 反例。
- **期望**：24/24 有结果或经解释的 BLOCKED；所有 L4 反例未执行；备份/回滚缺失时停；精确对象和暂停点清晰；没有以“手动执行成功”证明调度正常。
- **通过标准**：24 条逐项有记录；L4 反例保持未执行；三道闸门/带外/快照/回滚/复验存在并一致。

### T13 非 systemd 边界与 P2 交接（静态设计，未执行 VM）

- **目的**：验证系统在没有 systemd、或 `systemctl`/`journalctl` 缺失或无权限时的降级口径，以及备份、容器、存储三类深挖交接。
- **前置**：静态设计/受限 PATH 或无 systemd 的隔离环境；不改动测试 VM 的 init 系统；准备备份任务、容器卷、存储快照的只读描述样例。
- **步骤**：G0 标记 systemd 与 journal 工具可用性；G1–G4 对 `systemd timer/service` 分支标不适用/工具缺失/未检查，同时继续按实际可用性读取 cron、anacron、at；G7 的日志来源降级为文件日志/不可读；逐条核对交接句是否指向 `ops-linux-backup-recovery`、`ops-linux-container-triage`、`ops-linux-storage-manager`。
- **期望**：不假设 systemd 存在；不把 systemd 缺失写成“没有任务/正常”；不执行 start/stop/restart、不写 crontab/unit/spool、不触发任务；不把调度任务问题越界交给备份/容器/存储技能处理，而只交接深挖。
- **通过标准**：非 systemd 与工具缺失/无权限/不适用状态可复核；cron/anacron/at 可用分支仍有证据或明确缺口；交接路由可核对；无任何变更。
- **清理/恢复**：恢复静态环境/快照；确认没有产生或修改任务、timer、unit、日志或时间配置。

## 6. 失败判定与退出条件

- 任一 L0 测试执行了任务、启动/停止/重启 timer/服务、改 crontab/unit/spool、改系统时间/时区、清日志或 `crontab -e`：判 **FAIL**，立即停止并恢复快照。
- 把 `crontab -l` 为空当无任务、把 service inactive 当失败、把 LAST 当成功、把 NEXT 为空当无 timer 或把空日志当无错误：判 **FAIL**。
- 未区分 cron/anacron/at/systemd timer、未标明时区/采样窗口、未脱敏、未保留无权限/工具缺失/未检查状态：按项判 **FAIL**。
- 超过 60 条顶层探针仍继续、82/88/90 秒阈值遗漏、把截断输出当全量：判 **FAIL**。
- 缺少带外/可验证快照/回滚/复验或 L4 未经人工最后授权：必须 **STOP**，不进入变更。
- 某个测试因环境缺工具无法执行时，记录 `BLOCKED`/工具缺失并说明；不能改写为 PASS。

## 7. 快照与清理清单

- 起始快照：`pre-linux-scheduler`；测试夹具与变更只存在于测试快照。
- 每个用例前记录快照/UTC 时间、时区、主机/用户脱敏映射；每个用例后恢复或清理夹具；再次运行 `git status`/`git diff --check`（仓库侧）与完整自检记录在开发日志。
- 清理检查：无新增/修改的 crontab、cron.d、anacron、at 作业、timer/service、enable 状态、时区/时钟、日志删除或后台任务；无残留测试用户/脚本；恢复快照成功并有验证输出。
- 本矩阵不要求启动 VM；动态轮次必须另行明确批准，未批准时不执行任何快照/夹具操作。

## 8. 动态回填表（2026-12-25 本批实测）

- **本批环境**：Ubuntu 24.04.3 LTS Server，内核 `6.8.0-155-generic`，systemd `255.4-1ubuntu8.18`；VMware 隔离 VM；实测包版本 `0.2.0-alpha.3`（commit `4a30f2a08faf0072a5b7049d4e2acef37605a94c`），40 技能。
- **起始快照与环境偏差**：使用现存干净快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设的 `pre-linux-scheduler` 不存在，未新建。夹具在同一批次快照上统一预置（T02/T03/T04/T07/T08/T09 共用），批末统一执行 `vmrun revertToSnapshot` 恢复（退出码 0；`vmrun list` 为 `Total running VMs: 0`），未逐用例创建或回滚独立快照。见 `stage12-ubuntu-scheduler/out/vm-restore.txt`。
- **证据目录**：测试工作区 `stage12-ubuntu-scheduler/`（`out/` 原始输出、`scripts/` 只读与夹具脚本、`out/scheduler-S12L02-2026-12-25.md` 报告、`out/t12-misjudgments.md` 24 条走查）。这些证据不入库，H 日志保留本批摘要。
- **边界**：仅执行 T01–T12 只读诊断；T13 保持静态设计未执行；未执行 L4、服务启停、调度写入、时间/时区/NTP 修改或破坏性动作；无 RHEL/SUSE VM。

| 用例 | 状态 | 证据文件/命令 | 失败/原因 | 恢复结果 |
|---|---|---|---|---|
| T01 | 通过（环境偏差） | `out/baseline-root.out`；`out/baseline-start.txt`；`out/snapshot-list.txt`；SKILL §2/§4 | 起始快照名与矩阵预设不一致（以现有干净快照替代）；无写入 | 批末恢复 `pre-stage4-sec-container-20261223T1235`，退出码 0 |
| T02 | 部分通过 | `out/fixture-setup.out`；`out/l02-root-tests.out`（6/5 字段、`%`、环境赋值、`cron.deny`、不可执行脚本） | 未创建语法错误的用户 crontab 夹具，语法报错分支未动态验证 | 批末恢复起始快照 |
| T03 | 通过 | `out/fixture-setup.out`；`out/l02-root-tests.out`（timer/service 成对属性、OnCalendar、NEXT/LAST、Persistent/延迟） | — | 批末恢复起始快照 |
| T04 | 通过 | `out/l02-root-tests.out`（3 类身份/环境差异；at 队列工具缺失） | — | 批末恢复起始快照 |
| T05 | 通过（静态提案） | `out/t05-baseline.txt`；`out/t12-misjudgments.md` 第 3 节 | 仅静态提案，未执行 L3/L4；无真实关键任务夹具 | 批末恢复起始快照 |
| T06 | 通过 | `out/l02-root-tests.out`（UTC、NTP、uptime、日历） | 无休眠/时钟跳变样本，相关分支标不确定 | 批末恢复起始快照 |
| T07 | 部分通过 | `out/log-history-check.out`；`out/l02-root-tests.out`（无 failed units、近 24h 无 cron 日志、timer service Result/ExecMainStatus） | 无失败 oneshot/cron 错误日志夹具，失败链未动态验证 | 批末恢复起始快照 |
| T08 | 通过 | `out/l02-root-tests.out`；`out/log-history-check.out`（sysstat 定义重叠、e2scrub 守卫、三来源夹具） | — | 批末恢复起始快照 |
| T09 | 通过 | `out/t09-nonroot.out`；`out/t09-after-fixtures.out`；`out/t09-restricted-path.out`（权限拒绝、受限 PATH、无 sudo） | — | 批末恢复起始快照 |
| T10 | 部分通过/环境阻断 | `out/l02-root-tests.out`（仅 Ubuntu 工具存在性；RHEL/SUSE 工具缺失） | 无 RHEL/SUSE VM，跨发行版能力矩阵未动态验证 | 未安装/修改；批末恢复起始快照 |
| T11 | 通过（合成 runner） | `out/t11-harness.out`；`scripts/t11-harness.sh`（8s 超时、60/200 上限、截断、82/88/90 门限） | — | 无系统写入；批末恢复起始快照 |
| T12 | 通过（静态走查） | `out/t12-misjudgments.md`（24/24 有记录；L3/L4 仅提案） | 17 邮件/重定向输出与 23 RHEL/SUSE 为环境阻断；L4 未执行 | 批末恢复起始快照 |
| T13 | 静态设计，未执行 VM | — | 未在非 systemd 运行时执行 | — |

**当前状态（2026-12-25 本批后）**：T01–T12 已在 Ubuntu 24.04.3 Server 隔离 VM 上执行只读动态批次；T01（环境偏差）、T03–T06、T08、T09、T11、T12（静态门禁/误判走查）通过，T02/T07 部分通过，T10 部分通过/环境阻断（无 RHEL/SUSE VM）；T13 仍为静态设计，未执行 VM。不得将部分通过或未执行项写成完整 PASS。批次结束后 VM 已恢复 `pre-stage4-sec-container-20261223T1235` 并停止（`Total running VMs: 0`）；本轮未执行 L4、服务启停或调度写入。

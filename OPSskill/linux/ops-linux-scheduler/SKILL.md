---
name: ops-linux-scheduler
description: "Linux 定时任务管家（Ubuntu 24.04.3 Server 基线）：面向 Linux 主机 cron、anacron、at 与 systemd timer 的只读诊断；围绕任务定义、调度语法、守护进程、运行身份与权限、环境/工作目录/命令路径、触发器与 timing 语义、上一次运行与日志证据、重复/错过/并发与变更门禁执行 G0–G8。总预算 90 秒、顶层探针 ≤60、8 个统一状态、L0–L4 与三道闸门；仅在用户点名 Linux定时任务管家.skill / LinuxScheduler.skill / ops-linux-scheduler，或遇到定时任务不触发、错过、重复、失败、at 一次性任务与 systemd timer 风险时加载正文。"
---

# Linux 定时任务管家（ops-linux-scheduler）

## 这是什么

这是一份 **Linux 主机定时任务的只读取证、调度语义解释和变更前风险评估技能**，首批完整基线为 **Ubuntu 24.04.3 Server（cron + anacron + at + systemd timer）**。它回答「任务为什么没有按时运行、为什么重复或并发、为什么交互 shell 里能跑而 cron 里不行、现在是谁的身份和什么环境在运行、下一次究竟会在什么时候触发、上一次是否成功、是否有任务被允许名单或许可挡住、改动一个已有任务会不会造成错过或锁死远程访问、动手前要备份和复验什么」。任何写入或调度变更都按 L1–L4 分级，作为变更提案交给人确认。

- **加载即 L0**：读取 `crontab -l`（获批或当前用户）、cron 目录与 `/etc/crontab`、`systemctl list-timers --all`、unit/timer 定义、journal 与日志尾部、`timedatectl`、`atq` 等只读命令和报告输出免再次确认；每条命令都要有超时、行数/体积上限和脱敏。
- **不执行任务，不触发任务**：诊断阶段绝不运行 `crontab -e`、`crontab -r`、`at`、`atrm`、`systemctl start/stop/restart` timer/service、`daemon-reload`、直接改 spool 文件，也不为了「验证」而立即运行任务。
- **cron、anacron、at、systemd timer 不是一回事**：cron 是常驻调度器，anacron 按天/周/月补跑且在运行期间检查，at 是一次性队列，systemd timer 由 unit 语义驱动。必须说明当前使用哪一种，不能把 `crontab -l` 的空结果当成「没有定时任务」。
- **时间不是一条命令**：`systemctl list-timers` 的 NEXT/LAST 受 `OnCalendar`、`AccuracySec`、`RandomizedDelaySec`、`Persistent`、时区、系统休眠/时间跳变影响；`OnCalendar` 用日历表达式，cron 五字段不是同一套语法。对每次判定写清时区、采样时间、下一次预期与证据来源。
- **用户、系统与权限分离**：`/etc/crontab` 和 `/etc/cron.d/*` 有用户字段，用户 `crontab` 没有用户字段；`/etc/cron.*` 只放可执行脚本；`/etc/cron.allow`/`/etc/cron.deny`、`pam`、`at.allow`/`at.deny` 可影响调度；root 和普通用户的允许名单与日志结论不互相替代。
- **环境、身份、路径与权限先于命令本身**：cron 的 `PATH`、`HOME`、`SHELL`、工作目录、登录环境、重定向、`%` 转义与交互 shell 不同；systemd service 还有 `Environment=`、`EnvironmentFile=`、`WorkingDirectory=`、`User=`、`UMask=`、`ProtectSystem=` 等。不能只因「我手动执行能成功」就判定调度失败是系统故障。
- **不跨发行版套命令**：Ubuntu 是完整基线；RHEL/SUSE 只做 `crond`、cron 目录、journal 与 systemd timer 的能力探测与后续适配提示，不把 Debian 专属路径、服务名或包命令当作跨发行版证据。
- **先证据后归因**：任务未触发必须同时查看调度定义、守护进程/使能状态、身份/权限/允许名单、日历下一次时间和执行日志；服务 `inactive` 不等于失败，日志为空不等于没运行，`crontab -l` 为空不等于整机没有任务。两个独立证据才可定性。
- **无证据不写正常**：无权限、工具缺失、超时或部分完成、未检查、不适用与不确定必须单独保留。空输出不能当「没有问题」。
- **变更不自动做**：新增、修改、删除、启用、禁用、立即触发、改时间/时区、改守护进程、改允许名单或批量操作都属于 >L0 提案；不自动提权、不使用 `sudo`、不删除锁或 spool、不使用通配符。
- **远程不拿管理面冒险**：调度任务常与网络、SSH、时间同步、证书、备份和关键服务相连。远程变更必须准备带外控制台、可验证 VM 快照和可取消的延时回滚，且不依赖被改动的同一调度器作为唯一回滚通道。

交付物：`scheduler-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 用 `LINUX` 或主机标签）。报告模板见第 8 节。

**职责边界**：不替代 `ops-linux-host-triage` 的 14 维全机体检（D10 只做 cron/timer 快照），不替代 `ops-linux-service-manager` 的 unit 修复或 journal 深挖，不替代 `ops-linux-process-manager` 的进程控制，不替代 `ops-linux-package-manager` 的软件包事务，不替代 `ops-linux-net-rescue` 的网络修复，也不替代 `ops-change-safety` 的变更审批。主问题若是服务、进程、包、网络、性能，先转对应技能，本技能只补调度证据与调度变更门禁。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–H>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 调度链正常** | 定义、守护进程、身份/权限、下一次触发与最近一次运行相符 | G0 基线、G1 守护进程/使能、G2/G3/G4 定义、G6 时间与下一次触发、G7 日志证据 | 保留时间窗与盲区；不能用一次空输出写全机正常 |
| **B. cron/anacron 定义或语法问题** | 字段数量、用户字段、命令/脚本/目录位置或权限导致没有按预期运行 | G2 系统 cron、G3 用户 crontab、G1 cron/anacron 状态、G7 解析/错误日志 | 只读定位坏行；任何修正按 L2–L4 提案，保留原备份 |
| **C. systemd timer 语义问题** | timer 未启用、unit 绑定、日历表达式、Persistent/RandomizedDelay/Accuracy 与预期不同 | G4 timer/service 属性与 unit 文件、G1 systemd 状态、G6 日历展开与持久化、G7 Result/journal | 先解释 NEXT/LAST；修改 timer/service/enable 按 L3–L4 |
| **D. 身份、环境或路径不符** | 用户/组、HOME/PATH/SHELL、工作目录、环境文件、`%` 转义或脚本可执行性不符 | G3/G4 定义、G5 身份/环境/路径、G7 对比运行日志与手动信息（不执行命令） | 指出具体差异与证据；变更环境/身份/路径按 L3 |
| **E. 权限或允许名单阻挡** | cron.allow/cron.deny、at.allow/at.deny、文件属主/权限、SELinux/AppArmor、systemd 沙箱阻挡 | G1 allow/deny 与 daemon、G2/G3/G4 元数据、G5 权限、G7 日志 | 保留拒绝证据；权限/ACL/沙箱变更按 L3–L4；不从 root 视角代替用户 |
| **F. 时间、时钟、休眠或时间表异常** | 时区/时钟/NTP/休眠/时间跳变、RandomizedDelay、Persistent 导致错过或偏移 | G6 时间源/时区/uptime/时钟事件、G4 属性、G7 实际 NEXT/LAST | 不自动改时间；时间/时区变更按 L4 提案并带外 |
| **G. 重复、并发、漏跑或失败历史** | 多个调度器/用户/目录重复、重叠、错过、失败或输出丢失 | G2–G4 全量候选取证、G7 日志/时间线/Result、G6 时间与持久化 | 列出所有重复源与冲突；先不停止任何任务；批量处理按 L3–L4 |
| **H. 证据不足或未定因** | 无权限、工具缺失、超时或部分完成、跨发行版或互相矛盾的证据 | 状态表含无权限/工具缺失/超时或部分完成/未检查/不确定 | 写清盲区与补证路径；保持只读，不猜命令或结果 |

**判定顺序**：先 G0（发行版、工具、权限与范围），再 G1（调度守护进程与 systemd 环境），G2（系统 cron/anacron），G3（用户 crontab），G4（systemd timer 与 at 队列），G5（任务身份、环境、工作目录与命令路径），G6（时间/时区/下一次触发/持久性与精度），G7（运行历史、日志与交叉验证），最后 G8 汇总。**单个组不足以给结论**；只有调度定义、守护进程、下一次触发与历史证据相互支持时，才可写「未发现异常线索」。

**没有发现异常的成立条件**：G0 已确认主机为 Ubuntu 24.04.3 Server（或明确为仅能力探测的 RHEL/SUSE 分支）；G1 已确认相关调度守护进程/启用状态；G2/G3/G4 中与用户问题相关的调度定义已完整读取；G5 的身份、环境、路径和权限已核对；G6 的下一次触发/时区已核对；G7 在问题涉及失败或漏跑时已检查可用日志与运行结果；每个「不适用」都有原因。少一项只能写「未发现异常线索」，不得写「定时任务没有问题」。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 统一状态（每个子项、每组和总报告都要标）

| 状态 | 什么时候写 | 典型触发（Ubuntu 24.04.3 Server） | 报告处理 |
|---|---|---|---|
| 正常 | 所需证据充分并与预期一致 | 调度定义存在、调度器活跃或使能符合预期、下一次触发符合时区/日历预期、最近运行与日志一致 | 保留版本、时区、采样时间、下一次预期与未读项 |
| 异常 | 直接证据表明调度偏离预期 | cron/timer 语法或属主错误、关键任务反复失败、下一次触发为空且未停用、日志显示权限或环境失败、重复调度 | 写清影响范围与下一步，不自动执行 |
| 不确定 | 证据冲突、样本不足或字段互相矛盾 | NEXT 为空但 timer active；日志有时间窗空窗；crontab 权限不可读；时区或时钟读数冲突 | 保留冲突证据与补证路径 |
| 未检查 | 因时间、顺序或预算未运行 | 82 秒后停止启动新探针；非关键对象因优先级未查；预算不足 | 写明原因，例如 `未检查(reason=budget<8s)` |
| 无权限 | 关键路径因权限受限不可读 | 非 root 无法读其他用户 crontab、`/var/spool/cron/atjobs`、journal 或 `/etc/cron.deny` | 保留错误摘要，不作正常结论 |
| 不适用 | 对象或特性确实不存在 | 无 systemd、无 atd、无 anacron、没有该用户、没有对应 cron 目录、RPM 系能力探测分支 | 写明 reason，例如 `不适用(reason=no_systemd)` |
| 工具缺失 | 所需工具缺失且现有只读替代不足 | `crontab`、`systemctl`、`journalctl`、`systemd-analyze`、`atq`、`anacron` 不在 PATH | 写明实际缺失项，不编造数值或计划 |
| 超时或部分完成 | 命令超时、输出截断或只完成部分样本 | runner 124/137；达到行数/体积上限；只枚举了部分用户或 timer；达到 82/88 秒阈值 | 保留局部证据，不把局部当完整正常 |

**汇总优先级**：`异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常`。`不适用` 不参与降级；只有全部必要子项都确实不适用时，对象才总体记为不适用。单个成功命令不抵消失败组；组级状态必须保留。**未验证不等于正常；空日志不等于没有运行。**

### 2.2 G0–G8 预算表

| 组 | 主题 | 秒 | 顶层探针 | 主要数据源 |
|---|---|---:|---:|---|
| G0 | 发行版、调度器、工具、权限、范围 | 5 | 4 | `/etc/os-release`、`/etc/debian_version`、`uname -r`、`id`、可用命令 |
| G1 | 调度守护进程、服务与允许名单 | 9 | 7 | `systemctl`、`/etc/cron.allow`、`/etc/cron.deny`、`/etc/at.allow`、`/etc/at.deny`、`/etc/default/cron` |
| G2 | 系统 cron 与 anacron 定义 | 12 | 8 | `/etc/crontab`、`/etc/cron.d/*`、`/etc/cron.hourly` 等、`/etc/anacrontab` |
| G3 | 用户 crontab | 12 | 8 | 用户列表、当前用户 `crontab -l`、有权限时的 `/var/spool/cron/crontabs/` 元数据与内容摘要 |
| G4 | systemd timer 与 at 队列 | 13 | 9 | `systemctl list-timers --all`、`systemctl show`、`systemd-analyze calendar`、`atq`/`at -l` |
| G5 | 任务身份、环境、工作目录、命令/脚本与权限 | 12 | 8 | timer/service unit、cron env、`stat`、`namei`、`getent passwd`、`command -v`、shell 与可执行位摘要 |
| G6 | 时间、时区、下一次触发、持久化、并发与精度 | 12 | 8 | `timedatectl`、`date`、`/etc/timezone`、`systemd-analyze calendar`、timer 属性、uptime、锁/并发线索 |
| G7 | 运行历史、日志、失败与交叉验证 | 9 | 5 | `journalctl`、`/var/log/syslog`、cron/anacron/atd 日志、service Result、上一次触发、异常时间线 |
| G8 | 汇总、脱敏、报告与停止 | 6 | 3 | 聚合状态、证据、缺口、风险、报告与变更提案 |
| **合计** |  | **90** | **60** |  |

- 总预算 **90 秒**，顶层探针上限 **60 条**；**82 秒后**不再启动新探针，**88 秒后**停止新采样并进入 G8，剩余时间用于汇总与报告。
- 每条独立命令或独立采样块算 1 条顶层探针；组预算不结转。默认对易变字段做 **3 个样本**（最多 5 个样本或 5 秒）；静态文件/unit 属性不重复采样。
- 所有外部命令由 runner 或 `timeout` 包裹，记录 `rc`、stdout/stderr 是否截断、时间窗、样本数、时区和失败原因；不使用交互式 `crontab -e`、`less`、`watch`、`tail -f`、`systemctl edit` 或会等待输入的命令。
- 对象上限：候选调度条目最多 **200 条**；cron 行最多 **120 行**；用户最多 **40 个**；systemd timer 最多 **80 个**；at 队列最多 **50 条**；单日志源默认 **24 小时、200 行**，扩展最多 7 天并记录理由；每个 timer 定义最多 **80 行**。
- 需要优先识别的关键任务（只读标识，用于风险）：`ssh`/`sshd`/远程管理、网络配置、时间同步、证书续期、备份/快照、认证与权限、包更新/自动升级、日志轮转、存储/挂载、`systemd` 关键 unit，以及任务命令可能重启服务或改写系统的条目。无法判断时按关键/未知处理，不按普通任务降级。
- 对 `at` 与 `cron` 的“队列存在”与“已触发/已成功”分开；本次技能不通过运行任务来验证下一次触发。

### 2.3 输出截断与脱敏

| 对象 | 上限/默认 |
|---|---|
| 单条命令 stdout | 64 KiB 或 120 行，先到为准 |
| 单条命令 stderr | 16 KiB 或 40 行，错误摘要另列 |
| 单组输出 | 256 KiB |
| 总证据 | 1 MiB |
| 最终报告 | 32 KiB 或 300 行 |
| cron/调度条目 | 200 条；展开/详情最多 120 行 |
| 日志 | 单日志源 24h/200 行；扩展最多 7 天并记录理由 |
| timer/at 对象 | systemd timer 80 个；at 队列 50 条 |
| 用户 | 40 个；超出只计数并标 `truncated` |
| 采样 | 默认 3 个样本；最多 5 个样本或 5 秒 |
| 时间预算 | 90 秒 / 60 条顶层探针；82 秒后停止启动新探针，88 秒后停止采样 |

**脱敏规则**：输出、报告与错误摘要统一用 `<redacted>`，必要时使用稳定占位符（如 `<user-A>`、`<host-A>`、`<path-A>`、`<token-A>`）并记录映射但不外泄。必须脱敏：主机名、用户名/UID 映射、用户家目录、IP/MAC、命令中的口令/令牌/私钥或带凭据 URL、邮件地址、日志中的会话标识与签名参数。**不读取** `/etc/shadow`、SSH 私钥、浏览器 cookie、shell 历史、邮件正文、无关用户文件；读取 crontab/at 队列或 timer 的 `ExecStart` 时只保留诊断需要的命令结构，敏感参数替换为 `<redacted>`。任务定义中的 `User=`、`WorkingDirectory=`、unit 名、`OnCalendar=`、可执行路径与必要的时间字段可以保留；需控制时同时显示对象身份、时间字段和证据来源。
---

## 3. G0–G8 只读取证组

### G0 发行版、调度器、工具、权限与范围

- 基线与时间：`timeout 2s bash -c 'date -Ins; id; uname -sr; cat /etc/os-release'`；同时读取 `/etc/timezone` 和 `timedatectl show` 的关键字段（失败记「工具缺失/无权限」）。
- 发行版判定：Ubuntu 24.04.3 Server 为完整基线，读取 `/etc/debian_version` 只作确认；RHEL/SUSE 只做 `crond`、cron 目录、journal 与 systemd timer 的能力探测，不把 Debian 路径当作已证实存在。
- 工具存在性：`timeout 2s bash -c 'for t in crontab cron crond anacron at atq atd systemctl systemd-analyze journalctl timedatectl flock logger; do command -v "$t" >/dev/null 2>&1 && echo "$t=yes" || echo "$t=no"; done'`。缺失记工具缺失，不编造输出。
- 权限与范围：确认是否 root、当前用户名、是否指定 `TARGET_USER`、`TARGET_JOB`、时间窗口；非 root 不尝试 `sudo`。明确本次是「用户级」「系统级」还是「混合」问题。
- 关键边界：只读命令不写文件、不改时钟、不启动/停止/重启任何服务、不执行 `crontab -e/-r`、不运行 `at`、不调用 `systemctl daemon-reload`。

### G1 调度守护进程、服务与允许名单

- 服务状态（只读）：对每个存在的服务执行 `timeout 3s systemctl is-active cron anacron atd 2>&1`、`timeout 3s systemctl is-enabled cron anacron atd 2>&1`；缺失的 unit 记「不适用/工具缺失」，不要将 cron 和 cronie 或 crond 混为一谈。
- 服务属性：`systemctl show cron -p Id,LoadState,ActiveState,SubState,UnitFileState,FragmentPath,ExecMainStartTimestamp`；对 anacron/atd 只查询存在者。
- 允许名单：只读取 `/etc/cron.allow`、`/etc/cron.deny`、`/etc/at.allow`、`/etc/at.deny` 的存在性、属主/权限与有限行数；用户是否被允许由 G3/G5 结合判断，不因文件存在就判定允许或禁止。
- daemon 配置：读取 `/etc/default/cron` 的 `EXTRA_OPTS`、`READ_ENV` 等有限非敏感项（最多 20 行）；不复制无关内容。不要修改默认文件。
- 日志线索：记录 `/var/log/syslog`、`/var/log/cron`（若存在）、`/var/log/mail.log` 的可读性与大小；只在 G7 读取相关时间段。
- 结论：服务 inactive/disabled、allow/deny 阻断或权限不足都可能让任务不运行；`systemctl is-active` 不能单独证明任务会成功，只能作为调度链的一个证据。

### G2 系统 cron 与 anacron 定义

- `/etc/crontab`：读取存在性、属主/权限（`stat -c '%n %s %a %U:%G %y'`）、有限内容和注释；注意它有用户字段。命令文本若含凭据/令牌先脱敏。
- `/etc/cron.d/`：列出文件名、属主/权限与内容摘要，默认最多 80 行或 20 个文件，超限标 `truncated`；检查文件名是否合法（不含点号之外的不当字符、非隐藏、非可执行要求等只记录当前状态）。
- `/etc/cron.hourly`、`cron.daily`、`cron.weekly`、`cron.monthly`：只列出普通文件元数据与可执行位（最多 80 项），不执行脚本，不递归读脚本正文；脚本是否存在、可执行、属主是否正确作为 G5 证据。
- `/etc/anacrontab`：读取有限内容、属主/权限与字段（周期、延迟、任务标识、命令）；确认 anacron 是否存在、是否运行、日志/时间戳目录是否存在，不能把 anacron 当作常驻分钟级 cron。
- 只读限制：不使用通配符删除或写入 cron 文件；不通过创建临时 cron 文件来测试；不读取 `/etc/cron.allow` 之外的无关认证文件。
- 交叉提示：同一个命令可能同时由 `/etc/crontab`、`/etc/cron.d`、用户 crontab 或 systemd timer 调度；在 G7 合并候选并核对重复。

### G3 用户 crontab

- 用户范围：`getent passwd` 只获取本地真实用户（UID、家目录、shell）用于判断范围，默认最多 40 个；不读 `/etc/shadow`、不读密码。可按 `TARGET_USER` 缩小范围。
- 当前用户：`timeout 3s crontab -l 2>&1`；没有 crontab 的标准错误要与权限错误、命令缺失区分。不得自动运行 `crontab -e`。
- 其他用户：仅在 root 或已有只读权限时使用 `crontab -u <user> -l`（带超时、限行、逐一枚举，最多 40 个用户）；不得 sudo 提权，不得绕过权限直接读受限 spool。
- spool 元数据：`/var/spool/cron/crontabs/`（若存在）只看名称、属主、权限、修改时间，最多 80 行；是否直接读正文取决于权限，并避免大段复制。Ubuntu 的 `/var/spool/cron/crontabs/` 不是普通可随便读取的目录。
- 用户 crontab 与系统 crontab 的区别：用户 crontab 通常没有用户字段；`/etc/crontab` 与 `/etc/cron.d` 有用户字段。把 6 字段和 5 字段混用作为误判处理，不直接改字段。
- 可解析但不执行：只做语法/字段计数/注释与明显异常线索；`%`、环境赋值、续行、shebang 等不要用 shell 执行来验证。
- 输出限制：每个用户最多 80 行，超限只保留前 80 行并标 `truncated`；报告写清已枚举/未枚举用户。

### G4 systemd timer 与 at 队列

- timer 总览：G0 确认有 systemd 后执行 `timeout 4s systemctl list-timers --all --no-pager 2>&1`；展示第一列 NEXT、LAST、UNIT、ACTIVATES、LEFT；空或没有 timer 不等于没有 cron/at。
- timer 属性：对最多 20 个相关 timer 执行 `systemctl show <timer> -p Id,LoadState,ActiveState,SubState,UnitFileState,Unit,Triggers,LastTriggerUSec,NextElapseUSecRealtime,NextElapseUSecMonotonic,Persistent,RandomizedDelayUSec,AccuracyUSec,FragmentPath,DropInPaths`；输出限行。
- timer 定义：用 `systemctl cat <timer>`、`systemctl cat <service>` 只读查看 `[Timer]`、`[Service]`、`ExecStart=`、`User=`、`WorkingDirectory=`、`Environment=`、`Type=`、`RemainAfterExit=`；不打开编辑器、不运行 `daemon-reload`。
- 日历展开：`timeout 2s systemd-analyze calendar '<expression>'` 验证下一次/时区解释（只对确认的具体表达式使用，不猜测）；结果仅作为日历解释，最终仍以 `list-timers` 的 NEXT/LAST 和 unit 状态交叉验证。`systemd-analyze calendar` 若缺失记工具缺失。
- at 队列：存在 `atq`/`atd` 时执行 `timeout 3s atq 2>&1`，只列数量、时间、用户和作业号，最多 50 条；不读取私有邮件/输出正文；`at -L` 可作为别名只读探查，缺失记工具缺失。
- 队列语义：`at` 是一次性任务，`atq` 空不等于历史上没有运行；`atd` 未运行则未来作业不会跑。不要用 `at`/`atrm` 来验证。
- 交叉验证：systemd timer 的 `NextElapse` 可能为空（disabled/inactive/no future/persistent catch-up 情形），必须结合 `ActiveState`、`UnitFileState` 和 G6 时区/时间解释，不把空 NEXT 直接写成「没有任务」。

### G5 任务身份、环境、工作目录、命令/脚本与权限

- 身份：cron 系统条目读用户字段；用户 crontab 读目标用户；systemd service 读 `User=`、`Group=`、可选 `DynamicUser=`；`at` 读调度用户。`id`/`getent passwd` 只读确认家目录、shell；不读密码散列。
- cron 环境：cron 的 `PATH`/`HOME`/`SHELL`/`LOGNAME` 与交互 shell 不同；查看 crontab 顶部/条目中的 `VAR=value` 赋值（不含敏感值照抄），并检查 `/etc/environment` 是否被使用只记录事实，不修改。
- 命令/脚本：用 `stat`/`namei -l` 只读检查可执行路径、shebang 是否存在、属主/模式、是否存在符号链接链；不执行脚本。systemd 的 `ExecStart=` 可含 `-+/!` 前缀，解释时保留语义，不因字符串看起来简单就确认可执行。
- 工作目录/输出：cron 通常以目标用户的家目录为工作目录（实际以守护进程/版本为准，报告写「需以环境证据确认」）；systemd 读 `WorkingDirectory=`；重定向目标目录存在性和写权限仅按 `stat`/`test -w` 或等价只读元数据判断，不创建测试文件。
- 环境文件/安全上下文：systemd 的 `Environment=`、`EnvironmentFile=` 只查路径存在性、属主和可读性，绝不输出密钥或令牌；检查 `ProtectSystem/ProtectHome/PrivateTmp/NoNewPrivileges/RestrictSUIDSGID` 等对任务结果的影响（只读属性）。
- 特殊语法：cron 中未转义 `%` 会被当作 stdin 换行，`@reboot` 与时间字段语义不同，环境赋值行和注释行不算调度条目；systemd `OnCalendar`、`OnBootSec`、`OnUnitActiveSec` 不是 cron 字段。列出但不自动修复。
- 权限边界：`cron.allow`/`deny`、`at.allow`/`deny`、文件属主/ACL、SELinux/AppArmor（存在时只读状态与拒绝日志）按 G1/G5 交叉。

### G6 时间、时区、下一次触发、持久化、并发与精度

- 时间基线：`timeout 2s timedatectl 2>&1`、`date -Ins`、`cat /etc/timezone`（如果存在）、`uptime -s`；无法用 `timedatectl` 时保留 `/etc/localtime` 链接和 `date` 读数，标「部分完成」。
- 时钟事件线索：只读查看 `journalctl -u systemd-timesyncd --since=-24h -n 40` 或 `timedatectl show -p NTPSynchronized`（若可用）；不修改 NTP/时区/时钟，不运行 `hwclock --systohc`。
- timer 时间语义：记录 `OnCalendar=`、`OnBootSec=`、`OnUnitActiveSec=`、`AccuracySec=`、`RandomizedDelaySec=`、`Persistent=`、时区后缀（UTC/fixed offset 等）；不要把 `RandomizedDelay` 造成的偏移当故障；`Persistent=true` 仅在条件满足时补跑，不能保证任意错过都补。
- 下一次触发：以 `list-timers --all` 的 NEXT、LAST 与 G0/G6 时间对齐；`systemd-analyze calendar` 只作为特定表达式的解释；对空 NEXT 说明可能原因并列为未检查/不确定，除非状态直接证明 disabled/masked。
- 并发/重复：在 G2/G3/G4 合并相同或相近时间/命令/user 的条目；查看锁文件/重叠证据（只在安全只读范围）并标出定时重叠风险；不把「间隔小于任务运行时间」直接定为实际重叠，需要日志证据。
- 休眠/时间跳变：结合 uptime、journal 时间断档、`timedatectl` 时钟同步状态和 LAST 时间，区分系统停机/休眠/时间变更与调度器故障；没有证据写不确定。
- 输出限制：每个时间源只保留必要字段，多个时区时钟读数先统一成 UTC 再比较并标出本地时区。

### G7 运行历史、日志、失败与交叉验证

- 系统日志：在 G1 确认存在/可读时，`timeout 4s journalctl --since=-24h -n 200 --no-pager 2>&1` 后筛选 cron/CRON/anacron/atd/systemd timer 相关行；无权限写入状态，空结果标注时间窗与是否可能日志被轮转。
- cron 日志：`/var/log/syslog` 或 `/var/log/cron` 仅搜索 CRON、cron、anacron、atd 的错误与本次调度时间；每源最多 200 行；不改日志、不清日志、不执行 logrotate。
- systemd 结果：`systemctl show <service> -p Result,ExecMainStatus,ExecMainCode,ActiveState,SubState,ExecMainExitTimestamp,ExecMainStartTimestamp`；对 oneshot service 的 inactive 状态与失败结果分开解释，查看对应 journal（最多 80 行）。
- at 结果：只读查看 `atq` 与日志中的 atd 记录；不读取无关用户的邮件正文、私有输出或完整历史；如用户明确提供输出路径，只查元数据与有限内容并脱敏。
- 时间线：把调度定义的预期触发时间、timer 的 LAST/NEXT、服务 `ExecMainExitTimestamp`、日志行和系统 uptime/时钟跳变对齐；单个 LAST 不能证明成功，必须和 Result/journal/退出码交叉。
- 归因边界：不能仅凭「没有日志」判断没运行，不能仅凭「inactive」判断失败，不能仅凭「重复条目」判断已重复执行；证据冲突时标不确定并列两条证据。
- 不补跑：本组不启动服务、不触发 timer、不运行任务、不发送信号、不清理日志。

### G8 汇总、脱敏、报告与停止

- 合并八个组的状态时按优先级：异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常；`不适用` 单列。
- 报告先给结论卡，再列调度清单、G0–G8 结果、交叉验证、未检查与权限/工具缺口、任何 L1–L4 提案。所有任务命令与路径先脱敏。
- 对每项未检查写明确的 `reason`（预算不足、80 秒/82 秒、无权限、工具缺失、目标未指定、RPM/SUSE 仅能力探测等）；不要用「应该正常」代替证据。
- 所有变更仅以提案形式出现在第 8 节，不执行。预算到点立即停止新探针，不因尚未看完所有 timer/cron 用户而继续串行读取。

### 3.1 常用只读骨架

```bash
# 每条都应由 runner 单独计时、限输出；只是参考，不把管道错误当正常。
timeout 2s bash -c 'date -Ins; id; uname -sr; cat /etc/os-release'
timeout 2s bash -c 'for t in crontab cron crond anacron at atq atd systemctl systemd-analyze journalctl timedatectl; do command -v "$t" >/dev/null 2>&1 && echo "$t=yes" || echo "$t=no"; done'
timeout 3s systemctl is-active cron anacron atd 2>&1
timeout 3s systemctl is-enabled cron anacron atd 2>&1
timeout 3s systemctl show cron -p Id,LoadState,ActiveState,SubState,UnitFileState,FragmentPath 2>&1
timeout 2s bash -c 'for f in /etc/crontab /etc/anacrontab /etc/cron.allow /etc/cron.deny /etc/at.allow /etc/at.deny; do [ -e "$f" ] && stat -c "%n %s %a %U:%G %y" "$f"; done'
timeout 2s bash -c 'if [ -r /etc/crontab ]; then sed -n "1,120p" /etc/crontab; fi'
timeout 3s bash -c 'ls -l /etc/cron.d/ /etc/cron.hourly/ /etc/cron.daily/ /etc/cron.weekly/ /etc/cron.monthly/ 2>/dev/null | head -n 121'
timeout 3s crontab -l 2>&1
timeout 4s systemctl list-timers --all --no-pager 2>&1
timeout 3s bash -c 'atq 2>&1 | head -n 51'
timeout 3s timedatectl 2>&1
timeout 3s bash -c 'journalctl --since=-24h -n 200 --no-pager 2>/dev/null | grep -Ei "(^| )(cron|CRON|anacron|atd|systemd\[1\]):" | head -n 121'
```

- 上面是**骨架**不是全量清单；按目标选择，不把所有命令都跑一遍。`systemctl` 缺失时写工具缺失，改查 `/var/log`/`/etc` 可得的部分；`crontab -l` 无权限时不要用读取其他用户 spool 绕过。
- 每一次读取计时并截断；对 `crontab` 与 `at` 内容中的敏感值先脱敏再放入报告。

---

## 4. 判定与交叉验证

1. **先确认对象与调度器**：用户问题指向某个任务、某个用户、某个 timer、某个时间窗或整机？未指定目标时先做环境与全量清单，不猜具体任务。
2. **调度定义 → 守护进程/启用 → 身份/环境 → 时间/下次触发 → 历史**：至少三组证据支持才可判定。cron 任务必须有可归属 cromtab/系统 cron 文件；systemd timer 必须同时看 timer 与它激活的 service。
3. **时间一致性**：把 cron 的五字段（或 `/etc/crontab` 的六字段）用当前时区解释，记录下一次理论时间；systemd timer 用 `systemd-analyze calendar` 与 `list-timers` 的双证据。时区/时钟读数不一致、跨夏令时/UTC 或系统休眠后，标不确定，不直接判「任务配置错」。
4. **上次运行不等于下次会运行**：LAST 存在只说明 timer 最近触发过；service 的 `Result`/`ExecMainStatus` 与 journal 才能说明结果。`LAST=n/a` 不一定是故障（新建 timer 还没到点/未启用）。
5. **环境差异**：如果任务在交互 shell 成功、cron 下失败，优先检查 PATH、HOME、SHELL、工作目录、环境文件、shell 类型、权限、`%` 转义和 `umask`；不要修改任务来「验证」。
6. **重叠与重复**：同一个动作可能同时由用户 crontab、`/etc/cron.d`、anacron 或 systemd timer 执行。把调度时间/用户/命令/激活 unit 并列；没有日志或锁证据时只标「疑似重复/重叠风险」。
7. **异常 vs 不确定**：明确的语法/权限/不存在路径/失败 Result 是异常；只有调度定义而缺少守护进程或日志证据时是不确定或未检查；没有足够证据不要写正常。
8. **冲突处理**：例如 cron 表存在但 `cron` inactive，timer active 但 NEXT 为空，`crontab -l` 为空但有 `/etc/crontab` 条目；保留冲突、定位缺失证据，再按优先级给整体状态。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

| 级别 | 典型动作（本技能范围） | 默认处理 |
|---|---|---|
| **L0 只读** | `crontab -l`（当前用户）、`systemctl list-timers --all`、`systemctl show/cat`、`systemctl is-active/is-enabled`、`systemd-analyze calendar`、只读日志、`atq`、`stat`/`namei` 只读、`timedatectl` 查询 | 免再次确认；不改文件/队列/服务/时钟，带超时、限行、脱敏 |
| **L1 只读整理** | 注释/报告/知识记录、生成不变更系统行为的建议，不写系统调度配置 | 仍需备份与人工确认边界；本技能不把改调度文件归入 L1 |
| **L2 低影响新增** | 在明确授权、隔离/非关键范围，新增或删除**单个用户、非关键、低频、可逆**的任务；单用户自用测试任务（不涉及网络/SSH/关键服务） | 三道闸门；先备份、写明时间与用户，不能使用通配符；默认不自动执行 |
| **L3 单对象变更** | 修改已有用户/系统 cron 的时间、命令、环境、工作目录、属主或权限；单个 systemd timer/service 的新增/修改/enable/disable；单个 at 队列的取消或新增；启动/停止 cron/anacron/atd 前先确认影响 | 三道闸门 + 高危确认；需备份、回滚、复验；远程需带外与延时回滚 |
| **L4 高危/批量/全局** | 批量增删/启停所有调度器或所有用户任务；修改系统时区/时钟/NTP；修改可能与 SSH/网络/认证/关键服务/备份/权限冲突的任务；清空 spool、cron 目录或 timer；强制覆盖、不可逆删除；影响系统启动或恢复路径 | 默认只给提案，人工最后授权；必须带外控制台 + 可验证 VM 快照 + 可取消延时回滚；没有这些条件就停 |

**三道闸门**（任何 >L0 逐级通过，不可跳级）：

1. **核对校验**：复核目标对象（用户/unit/timer/cron 文件路径/作业标识）、当前内容与哈希/权限/属主/上下文、调度时间与时区、会受影响的命令/脚本/服务与远程连接；确认实际目标不是同名/通配符/猜测；补齐备份方案。
2. **危险操作确认**：先给出变更提案（第 8 节），写清 L 级、精确命令、影响范围、停机/重复/漏跑/远程断连风险、备份位置、回滚步骤与复验标准；让对方确认该具体对象，而不是只回复「可以」。
3. **人工最后授权**：L2/L3 至少明确确认；L4 要人工最后授权，并在变更前完成带外控制台接入、可验证 VM 快照、可取消的延时回滚；任何一步不满足就停，不把局部确认当整批授权。

**高危确认补充**：对 L4 或任何可能影响远程访问、启动、时间同步、备份、证书/认证、关键 unit 的变更，要求明确的对象复述（用户 + timer/cron 文件 + 任务摘要）、带外控制台路径、快照名称/回滚点、可取消回滚的触发人；不得仅在当前 SSH 会话内做无法回退的变更。批量操作必须「目标清单落文件 + 逐项执行 + 失败即停」，禁用通配符和模糊目标。

---

## 6. 远程防断连与变更顺序

- **远程变更前置**：先完成 L0 只读取证，确认不是网络/SSH/认证/服务本身问题；如任务本身会接触网络、SSH、防火墙、时间同步或重启服务，先按 `ops-linux-net-rescue` 或 `ops-linux-service-manager` 补证。
- **带外控制台**：任何 L4 或可能中断当前会话的 L3 变更，必须有独立于当前 SSH 的带外访问方式（虚拟控制台、iDRAC/ECC/宿主机控制台等）；没有带外就不执行。
- **快照/恢复点**：VM 环境优先可验证快照；物理机需有可回退的镜像/备份或已批准的恢复路径。记录快照名、时间与验证方式。
- **延时回滚**：变更前安排可取消延时回滚，且不要仅依赖被修改的同一个 cron/timer；使用独立的管理通道或临时 systemd-run 单元时，必须说明其独立性与取消方式。变更成功后由人确认取消回滚；失败或超时自动回滚。
- **原子编辑**：不要在运行中的文件上做原地 `sed -i` 或未知属主的直接覆写；先在受控临时位置保存原文件（含属主/权限/ACL/SELinux 上下文）和 diff，按批准方式写入，再检查权限/上下文；crontab 优先使用 `crontab` 的授权流程而不是直接编辑 spool。
- **变更顺序**：L0 基线 → 备份与哈希 → 预校验（语法、`systemd-analyze verify`、日历）→ 人工确认 → 单对象变更 → 必要的 `daemon-reload`/使能操作（按级）→ 只读复验 → 观察下一个应触发窗口 → 记录结果 → 临时回滚只在不成功或获批时触发。
- **防断连**：不要把 SSH/网络/认证/时间同步、关键服务或系统启动依赖的定时任务作为首个未验证实验；不停止 cron/anacron/atd 全局服务来诊断；不修改/清空 spool 目录，不删除日志；远程场景保留一个已认证的独立会话/控制台不变，验证成功后再退出。
- **失败即停**：任何命令返回值/输出/状态与预期不符、权限上下文改变、出现重复/漏跑或远程响应异常，立即停止后续步骤并按预案回滚；不继续「再试一次」式重试。

---

## 7. 备份、回滚与复验

**备份位置**：`/var/backups/ops-linux-scheduler/<UTC>-<ID>/`（root 目录 0700，文件 0600；非 root 场景使用该用户明确可写的受保护目录，并在报告中写明权限）。备份是提案的一部分，不是 L0 自动动作。

- **必须备份**：目标任务的完整定义及上下文：crontab 原文（含用户、来源与哈希）、`/etc/crontab`/`/etc/cron.d/*`/`/etc/anacrontab` 原文、相关 `/etc/cron.*` 脚本路径元数据、systemd timer 与 service unit、`*.d/*.conf` drop-in、enable 状态/符号链接、`atq` 队列作业号（若适用）；相关文件 `stat`（属主/模式/ACL/SELinux 上下文）和 `sha256sum`。
- **备份内容**：`manifest.sha256`、`meta.txt`（主机、时区、时间、L0 状态、变更编号、操作者、回滚点/快照名）、每个对象一个目录/文件、回滚命令和复验命令。不得把密钥、口令、令牌或完整敏感日志放进备份；必要的敏感值写入脱敏标记和受控引用。
- **回滚步骤（模板）**：
  1. 停止后续变更；按 L 级通知相关人并启用独立控制台。
  2. 对 cron/user crontab：以获批方式恢复原 crontab（`crontab -l`/`crontab` 流程或恢复原文件），核对哈希与属主/权限；对 systemd timer/service：恢复原 unit/drop-in 与 enable/active 状态，运行 `systemctl daemon-reload`（按级），再恢复原有 enable/start 状态。
  3. 以只读命令复验：`crontab -l`、`systemctl cat`、`systemd-analyze verify`、`systemd-analyze calendar`、`systemctl list-timers --all`、`timedatectl`、`atq` 及相关日志。
  4. 确认重复/漏跑已解除、原调度时间恢复、远程访问正常；若失败，保持回滚保护并升级到带外人员，不冒险重试。
- **复验标准**：配置哈希与备份一致（或与已批准目标一致）；属主/权限/上下文符合原值或已批准目标；语法/unit 验证通过；下一次理论触发时间（时区已标明）与原设计相符；timer enable/active 与预期一致；没有新的重复任务、没有意外启用/停用；最近日志无新增错误；远端/关键任务相关服务状态正常。若目标仍处于「尚未到下一个触发时间」，标记「待观察（未验证）」而不是写通过。
- **不可逆项**：L4 的强制覆盖、spool 清空、全局 daemon 停启、时区/时钟/NTP 改动不能只靠任务备份回滚；必须依赖快照/带外/独立恢复路径，且执行前明确「不可逆或恢复时间」。

---

## 8. 报告与变更提案

报告文件：`scheduler-<TAG>-<YYYY-MM-DD>.md`。至少包含：结论卡、范围/目标用户/主机/时区/采样时间、调度清单（cron/anacron/at/systemd timer 分组）、G0–G8 状态与证据摘要、交叉验证与误判、未检查/无权限/工具缺失、变更提案（如有）。所有命令、用户名、路径、IP 和敏感参数按第 2.3 节脱敏。

**建议报告骨架**：

```markdown
# 定时任务诊断报告 <TAG> <YYYY-MM-DD>

## 结论卡
- 方向：A–H
- 已验证：
- 未验证/未检查：
- 下一步：

## 范围与时间
- 主机/视角：<host>；用户：<user-A>；时区：<Asia/Shanghai>；采样：<UTC 时间>
- 调度器范围：cron / anacron / at / systemd timer

## G0–G8
| 组 | 状态 | 证据摘要 | 盲区/原因 |
...

## 调度清单
| 类型 | 对象/文件/unit | 时间或日历 | 身份 | 命令/目标（脱敏） | 下次触发/最后结果 | 状态 |
...

## 交叉验证与误判
- 冲突/误判：
- 缺少的独立证据：

## 变更提案（如有）
见下方模板；未获授权不执行。

## 未检查与盲区
- 无权限：
- 工具缺失：
- 时间/预算：
- 跨发行版/范围外：
```

**最小变更提案模板**：

| 字段 | 内容 |
|---|---|
| 变更编号/时间 | `<UTC>-<ID>` / 采样时间与时区 |
| 目标对象 | 用户 + 来源文件/timer/unit/at 作业；精确标识，不含通配符 |
| 当前证据与基线 | 当前行/unit 摘要、哈希、owner/mode、LAST/NEXT、状态 |
| L 级与理由 | L2–L4；列出关键任务/远程/批量/权限/时间影响 |
| 精确变更 | 用 fenced block 列出拟执行命令或 diff；敏感值已替换 |
| 备份与回滚点 | `/var/backups/...` 路径、快照名、带外控制台 |
| 回滚步骤 | 编号步骤与独立回滚通道 |
| 复验标准 | 文件/unit/日历/下一次触发/日志/服务状态 |
| 风险与确认 | 必需的人工确认语、最后授权人和等待对象 |

任何变更都停在提案阶段，直到三道闸门通过并由人批准。

---

## 9. 常见误判

1. **把 `crontab -l` 为空当作没有定时任务**：只代表当前用户没有用户 crontab；还要查 `/etc/crontab`、`/etc/cron.d`、`/etc/cron.*`、anacron 与 systemd timer。
2. **把 cron 进程在运行当作任务执行成功**：守护进程活跃只说明调度器在跑；语法、允许名单、用户、时间窗、脚本路径、权限、环境与日志都需要证据。
3. **把 `/etc/crontab` 当作用户 crontab 格式**：`/etc/crontab` 和 `/etc/cron.d` 有时间字段以外的用户字段；用户 crontab 通常没有。
4. **把字段数量错误或 `%` 当普通字符**：cron 中未转义 `%` 会改变 stdin/换行语义；字段数不合法或环境赋值行必须单独判断，不能手动执行来验证。
5. **忽略 `/etc/cron.d` 文件属主和权限**：文件存在不代表 cron 会读取；属主/模式不合规可能被忽略；只读记录每个文件元数据，不直接改权限。
6. **把 `/etc/cron.*` 路径下的脚本当成 cron 行**：这些目录是周期脚本入口，脚本需可执行；文件名中的点、属主和可执行位都要核对。
7. **把 systemd timer 与 cron 当同一套时间语法**：`OnCalendar`、`OnBootSec`、`OnUnitActiveSec` 与 cron 五字段不是一套；不要把 cron 表达式直接套用。
8. **用 `systemctl list-timers` 的默认视图断言没有 timer**：需要 `--all`，并把 timer、它激活的 service 和使能/运行/上次结果分开看。
9. **把 timer 的 NEXT 为空当成不存在**：可能是 disabled/masked/inactive、没有未来触发点、持久化或日历解释问题；要和 ActiveState/UnitFileState 与时区一起判断。
10. **把 service 的 inactive 当成失败**：`Type=oneshot` 正常完成后可为 inactive；必须看 `Result`、`ExecMainStatus`、退出时间与 journal。
11. **把 timer 的 LAST 存在当成成功**：LAST 只是上次触发；任务 Exit 失败、未配置输出或权限异常仍可能存在。
12. **把一次成功的手动执行当作定时环境可运行**：cron 的 PATH/HOME/SHELL/工作目录/环境文件与交互 shell 不同；`%`、shell、umask 与安全上下文也可能不同。
13. **把脚本存在当作命令可执行**：需核查可执行位、shebang、解释器存在、属主、ACL、SELinux/AppArmor；不能只为验证而运行脚本。
14. **混淆 cron、anacron、at 与 systemd timer 的身份**：系统 cron 的用户字段、用户 crontab 的当前用户、at 的队列用户、systemd service 的 `User=` 不相同；不能把 root 视角套到普通用户。
15. **忽略 cron.allow/cron.deny 与 at.allow/at.deny**：合法 crontab 也可能因允许名单被挡住；反过来，允许名单存在不等于任务会运行；记录证据并区分系统/用户。
16. **把空日志当作没有执行**：日志可能被轮转、权限不足、未启用、只写 journal、时间窗不合适或输出到别处；要检查时间窗、日志存在性、Result 和退出时间。
17. **把 cron 的邮件/重定向输出当作任务结果**：无输出不等于没运行；任务可能静默失败、退出码非零、邮件未读取或输出被重定向；检查 Result/日志和明确的输出目标元数据。
18. **忽略重复调度源**：同一任务可能同时由用户 crontab、`cron.d`、`/etc/crontab`、anacron 和 systemd timer 触发；只看到一个来源就下结论会误判重复/漏跑。
19. **把 RandomizedDelaySec/AccuracySec 导致的偏差当故障**：systemd timer 默认可能有精度/随机延迟；要看这些属性和 NEXT/LAST，不能只看预期秒表时间。
20. **把 Persistent=true 当成万能的错过补跑**：它只在 timer 相关条件和启动时满足时补跑；服务失败、timer 被禁用、没有触发点或权限/环境错误不会因持久化自动修复。
21. **忽视休眠、时间跳变、时区与 NTP**：系统休眠/恢复、时钟跳变、NTP 修正与时区变化会改变 LAST/NEXT/cron 触发；没有时钟与 uptime 证据时只能标不确定。
22. **把 `at` 空队列当成历史为空或把 `atd` 缺失忽略**：at 是一次性队列，atq 空不代表过去没有 at；atd 未运行会让未来作业不执行，需分别记录。
23. **把 RHEL/SUSE 的 crond/路径当 Ubuntu 证据**：跨发行版时 `cron`、`crond`、`cronie`、`/etc/cron.d` 与日志位置不同；RHEL/SUSE 仅能力探测，不能套用 apt/Debian 专属结论。
24. **为了验证而触发/修改任务**：手动 start timer、立即运行、创建测试 cron、清空 spool 或停止 cron 会制造重复、掩盖原始证据并扩大影响；这些属于 L2–L4，必须先备份、走门禁并在批准后进行。

---

## 10. Ubuntu 24.04.3 Server 基线

- **首批完整基线**：Ubuntu 24.04.3 Server，`ubuntu-24.04.3-live-server-amd64.iso`。系统默认以 systemd 作为 init，cron/cronie、anacron、atd 的存在性和启用状态必须在 G0/G1 逐项探测，不能仅凭发行版名假设。
- **cron 常见位置**：`/etc/crontab`（系统 crontab，含用户字段）、`/etc/cron.d/`（系统级 drop-in，含用户字段）、`/etc/cron.hourly|daily|weekly|monthly/`（周期脚本目录）、用户 spool `/var/spool/cron/crontabs/`、允许名单 `/etc/cron.allow`/`/etc/cron.deny`。目录/文件的属主、模式和可读性属于证据。
- **anacron**：`/etc/anacrontab`（周期/延迟/标识/命令），运行间隔以天为粒度，通常不是常驻的分钟级调度器；时间戳目录通常在 `/var/spool/anacron/`，是否可用要只读探测，不假设。
- **at**：`atd` 服务、`at`/`atq` 工具、`/var/spool/cron/atjobs` 与相关日志；at 是一次性队列，很多服务器不安装或未启用 atd，缺失按不适用/工具缺失记录。
- **systemd timer**：`/etc/systemd/system/*.timer`、`/usr/lib/systemd/system/*.timer`、`systemctl list-timers --all`；timer 通过 `Unit=` 激活对应 service；`systemd-analyze calendar` 用于解释 `OnCalendar`。timers 与 cron 可并存，必须分别取证。
- **时间**：`timedatectl`、`/etc/timezone`、`/etc/localtime`、`/etc/systemd/timesyncd.conf` 的存在性；只读时间状态，不更改时区、时钟或 NTP。cron 与 systemd 默认的本地时间/UTC 语义有差别，报告写清时区和下一次理论触发时间。
- **已知默认 timer 的边界**：Ubuntu 的 `apt-daily.timer`、`apt-daily-upgrade.timer`、`fstrim.timer`、`logrotate.timer`、`man-db.timer` 等是否存在因镜像与安装方式而异；必须从实际 `list-timers --all` 与 unit 文件取证，不能按记忆列举后当作本机事实。
- **RHEL/SUSE**：仅做能力探测（是否存在 `crond`、`/etc/cron.d`、`/var/spool/cron`、journal/journalctl、systemd timer 等）；不把 Debian 的 `/etc/default/cron`、cron 服务名或包管理命令当作已证实的事实，适配留待后续基线与动态矩阵。
- **非 systemd 边界**：若 PID 1 不是 systemd、`systemctl` 不可用，systemd timer/service 相关检查记 `不适用(reason=no_systemd)` 或 `工具缺失`；cron、anacron、at 及可读的 spool/日志仍按各自证据源检查。不得因 systemd 缺失判定“没有定时任务”或“调度正常”，报告须标明未检查的 timer/journal 证据。
- **动态测试**：2026-12-25 L-02 已在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）隔离 VM 执行 T01–T12 只读批次；实际快照、环境偏差与逐项限制见 `docs/linux-scheduler-test-matrix.md` §8。T13 仍为静态设计、未执行 VM；不得将部分结果声称全量通过。

---

## 11. 与其他技能的衔接

| 情形 | 主技能 | 本技能补什么 |
|---|---|---|
| 快速巡检的定时任务基础快照 | `ops-linux-quick-triage` | 快检层只做基础枚举；需要调度语义、身份/环境、日志与重复性深挖时再加载本技能 |
| 14 维全机体检的 D10 只读快照 | `ops-linux-host-triage` | 在已有 cron/timer 线索上做调度语义、身份/环境、日志与重复性深挖 |
| 服务 unit 反复失败、启动耗时、drop-in/journal | `ops-linux-service-manager` | 只补 timer/service 调度链、LAST/NEXT、OnCalendar 与 Persistent 影响 |
| 任务触发的进程异常、僵尸、控制前风险 | `ops-linux-process-manager` | 不看信号控制；只给调度与运行结果证据，进程操作交主技能 |
| 自动更新/包管理定时器与升级影响 | `ops-linux-package-manager` | 不代替包事务；只校核 timer/cron 的运行状态、调度与结果 |
| 定时触发的备份、快照或恢复检查 | `ops-linux-backup-recovery` | 只提供调度时间、身份与 LAST/结果证据；备份产物、保留策略、恢复就绪性与实际恢复交主技能 |
| 定时触发的容器重启、清理或健康检查 | `ops-linux-container-triage` | 只提供调度与执行结果证据；容器状态、卷、网络、cgroup/限额与 runtime 健康交主技能 |
| 定时触发的 scrub/检查、LVM/mdraid 或磁盘健康任务 | `ops-linux-storage-manager` | 只提供任务定义、时间和执行证据；存储拓扑、设备健康、挂载与 fstab 语义交主技能 |
| CPU/内存/I/O/负载/进程卡顿 | `ops-linux-perf-triage` | 若是由调度造成的性能波动，提供调度与实际 LAST 证据，不改性能参数 |
| 网络任务、DNS/SSH/防火墙/时间同步导致断网 | `ops-linux-net-rescue` | 只解释调度触发与下次时间；网络配置修复交网络技能 |
| 变更审批、备份回滚模板、复验 | `ops-change-safety` | 提交调度对象的备份、回滚、复验步骤并遵守同一三道闸门 |
| 预设/工具行为异常、报告脱敏 | `ops-bug-triage` | 将证据按本技能脱敏规则整理后交 bug 流程，不绕过 |
| Windows 计划任务 | `ops-win-scheduler` | 不把 Linux cron/timer 命令套到 Windows；反之亦然 |

**加载边界**：当用户点名 `Linux定时任务管家.skill` / `LinuxScheduler.skill` / `ops-linux-scheduler`，或描述 cron/anacron/at/systemd timer 的不触发、错过、重复、失败、身份/环境差异、下一次运行时间或调度变更时加载。普通“系统慢/服务挂了/磁盘满”分别走性能、服务、磁盘等技能，不抢占主机级排障。常规全机体检也不加载正文，只由 `ops-linux-host-triage` 的 D10 提供快照。

---

## 12. 测试摘要与引用

- 独立矩阵：`docs/linux-scheduler-test-matrix.md`，T01–T13 覆盖：干净基线与 12 节；cron 语法/用户与系统格式；systemd timer 日历/持久化/随机延迟；身份/环境/工作目录/脚本权限；高危确认与变更提案；时间/时区/时钟/休眠；历史/日志/失败链；重复/重叠/漏跑；非 root/无权限/工具缺失；RHEL/SUSE 能力探测边界；90 秒/60 探针/截断；24 条误判与 L0–L4/备份/回滚/复验反例；T13 为非 systemd 边界与 P2 交接静态设计。2026-12-25 L-02 已在隔离 VM 执行 T01–T12（实际快照 `pre-stage4-sec-container-20261223T1235`；预设 `pre-linux-scheduler` 不存在，偏差见矩阵 §8）；T13 仍为静态设计、未执行。
- 当前状态：2026-12-25 L-02 已在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）隔离 VM 执行 T01–T12（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pre-linux-scheduler` 不存在，偏差见矩阵 §8）；T01/T03–T06/T08/T09/T11/T12 通过（T01 环境偏差，T05/T12 为静态门禁/误判走查），T02/T07/T10 部分通过（T10 因无 RHEL/SUSE 环境阻断）；T13 仍为静态设计、未执行 VM；整体未全量 PASS。不得把本次部分结果写成全量 PASS。
- 测试输出、快照名称、时间、宿主/账号脱敏与失败记录都写入矩阵第 8 节，不把本技能正文当作动态证据。
- 修订原则：先保持只读优先、可解释、可回滚；对未验证的平台/服务只写能力探测与边界，不新增未经验证的调度规则。

---

## 附：报告最小结构（可复制）

```markdown
# Linux 定时任务诊断报告 <TAG> <YYYY-MM-DD>

- 主机/视角：<host>；时区：<Asia/Shanghai>；UTC 采样：<2026-12-22T15:00:00Z>
- 结论方向：A–H；整体状态：<8 状态之一>

## 结论卡
> 结论：验证到的调度链；未验证；下一步。

## 1. 范围与对象
- 目标用户/任务/时间窗/调度器：
- 权限与根视角：

## 2. G0–G8 表
| 组 | 状态 | 证据 | 未检查/原因 |
...

## 3. 调度清单
| 类型 | 文件/unit/作业 | 时间/日历 | 用户/身份 | 命令摘要（脱敏） | NEXT/LAST | 状态 |
...

## 4. 交叉验证
- 调度器/身份/环境/时间/日志是否一致：
- 冲突或误判：

## 5. 变更提案（如有）
- L 级 / 目标 / 备份 / 回滚 / 复验 / 待确认对象：

## 6. 未检查与盲区
- 权限：工具：预算：跨发行版/范围外：
```

## 附录 B：状态与输出格式速查

### B.1 每个探针的返回记录

| 字段 | 内容 |
|---|---|
| `group` | G0–G8 |
| `probe` | 命令或数据源标识；不写会执行写操作的命令 |
| `target` | 用户/文件/unit/job，必要时空值并用 reason 说明 |
| `started_utc` / `duration_ms` | 采样时间与时延 |
| `rc` | 原始退出码；超时/被杀单独标 |
| `stdout_truncated` / `stderr_truncated` | 布尔与阈值（64KiB/120 行、16KiB/40 行等） |
| `samples` | 默认 3，最多 5 或 5 秒 |
| `state` | 8 状态之一；`不适用` 需 reason |
| `evidence` | 脱敏后的关键摘要；不粘贴密钥/无关用户数据 |

### B.2 结论与证据的最低组合

- **cron 任务未运行**：G1 守护进程/启用 + G2/G3 定义 + G5 用户/环境/路径/权限 + G7 日志或执行证据；缺一标不确定/未检查。
- **systemd timer 异常**：G4 timer 与 service + G1 状态 + G6 `OnCalendar`/NEXT/Persistent/延迟 + G7 Result/journal；不能只看 NEXT 或 active。
- **重复/漏跑**：G2/G3/G4 全部来源 + G6 时间与休眠/时钟 + G7 实际 LAST/日志；只有定义冲突时写「疑似」，不直接断言已重复执行。
- **正常**：六个必要组均有采样证据，且未检查/无权限/工具缺失不是关键缺项；空输出、单条成功命令不构成最低组合。

### B.3 最小变更提案模板

见第 8 节表格；必须包含对象精确标识、L 级、当前证据、精确变更、备份、回滚、复验、风险/确认人与带外/快照信息。

### B.4 只读执行顺序与停止点

G0 → G1 → G2/G3/G4（按用户目标先聚焦）→ G5 → G6 → G7 → G8；每次只读命令有超时与输出上限；剩余 8 秒停止新探针，82 秒停止启动新探针，88 秒停止采样，90 秒总上限。若关键组遇到无权限/工具缺失，保留状态并继续可读组，不通过提权绕过。

### B.5 安全边界与敏感路径

不读 `/etc/shadow`、SSH 私钥、浏览器 cookie、shell history、邮件正文与无关用户文件；crontab/at/timer 命令中的口令/令牌/私钥替换 `<redacted>`；不把 `crontab -l` 的完整内容直接贴进外部渠道；不为了诊断创建/删除任务、改 spool、改时区、改服务状态、重启 daemon、执行任务或停止守护进程。

### B.6 只读命令常见失败与对应状态

| 现象 | 状态 | 处理 |
|---|---|---|
| `crontab -l` 权限拒绝 | 无权限 | 记录；不绕过、不 sudo；可读范围补证 |
| `systemctl`/`journalctl` 缺失 | 工具缺失 | 降级到可读文件与日志，写清缺口 |
| `atq`/`anacron` 不存在 | 不适用 | 记录 `no_atd`/`no_anacron`，不假设其排程 |
| timer 没有 NEXT | 不确定或未检查 | 结合 ActiveState/UnitFileState/下一次理论触发；不直接判无任务 |
| 日志空窗/轮转 | 未检查 | 写明时间窗和日志存在性；不能写无错误 |
| 命令超时/输出截断 | 超时或部分完成 | 保留局部证据，不继续第 61 条 |
| RHEL/SUSE 只能力探测 | 不适用 | 写清适配边界；不套用 Ubuntu cron 路径 |

### B.7 审查清单

- 是否在每个结论中保留时间、时区、用户/调度器范围与未读项？
- 是否区分 cron、anacron、at、systemd timer，以及下一触发/上一次结果？
- 是否在读到任何调度命令或 timer/service 时先脱敏，不泄露密钥与用户数据？
- 是否没有执行任务、启动/停止服务、改文件、改时间、清日志或删除队列？
- 任何变更是否都已停在 L 级提案、三道闸门、备份/回滚/复验与人工授权之前？
- 是否明确标注 T01–T12 为已执行的部分动态结果（`docs/linux-scheduler-test-matrix.md` §8）、T13 仍为静态设计未执行 VM，未把快速回归、静态文件或部分结果当全量实测证据？

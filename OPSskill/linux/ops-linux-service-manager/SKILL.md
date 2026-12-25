---
name: ops-linux-service-manager
description: "Linux 服务管理（Ubuntu 24.04.3 Server 基线，仅 systemd）：按 G0–G8 做 L0 只读诊断——unit 状态、依赖/逆依赖、fragment/drop-in 路径与覆盖顺序、运行用户/环境/资源限制、journal 日志、启动耗时、触发器与 manager 健康；总预算 90 秒，带输出截断上限、8 个统一状态和可复核结论。加载仅授权 L0；restart/reload/enable/disable/daemon-reload/unit 与 drop-in 修改按 L0–L4 定级并过三道闸门。仅在用户点名 Linux服务管理.skill / LinuxServiceManager.skill / ops-linux-service-manager，或明确遇到 systemd unit 启动失败、依赖、drop-in、journal 问题时加载正文。"
---

# Linux 服务管理（ops-linux-service-manager）

## 这是什么

这是一份 **systemd 服务/unit/journal 故障的 L0 只读取证与分流技能**，基线目标是 Ubuntu 24.04.3 Server 虚拟机。它回答「问题落在 unit 文件加载、启动执行链、依赖与排序、drop-in 覆盖、运行环境与限制、触发器/启用状态、日志与取证盲区、还是 manager 自身」，再给出下一步动作。它不替代 14 维的 `ops-linux-host-triage`，也不替代网络急救或快速巡检；本技能专注服务生命周期与 unit 证据。

- **加载即 L0**：只读取证、带超时和数量上限，不需要先问「可以开始吗」。
- **结论先行**：第一段先给方向、已验证证据与未验证项；命令和原文放后面。
- **不把「没查到」写成「正常」**：空输出、权限不足、工具缺失、超时都分别标记。
- **只有 >L0 的变更才进入闸门**：restart、reload、enable、disable、daemon-reload、edit/mask 等动作按第 5–7 节执行；本技能自身不顺手改配置。
- **按需加载**：只在用户说「Linux 服务管理」「Linux服务管理.skill」「LinuxServiceManager.skill」「ops-linux-service-manager」或明确描述 unit 起不来、服务循环重启、依赖失败、drop-in 不生效、journal 查不到日志时加载正文。泛泛的「看看这台机器」走 `ops-linux-host-triage`，快速体检走 `ops-linux-quick-triage`，断网/SSH 管理面故障优先走 `ops-linux-net-rescue`。

交付物：`service_manager-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 用 `LINUX` 或主机标签）。格式见第 8 节。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–H>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. unit 文件/加载** | 找不到 unit、masked、片段/别名/模板异常，或 unit 语法/加载失败 | G3 `LoadState` 为 `not-found`/`masked`/`error`/`bad-setting`；`FragmentPath` 为空或指向异常；`systemctl cat`/`systemd-analyze verify` 报错；G1 `is-enabled` 与实际文件不一致 | 核对安装包、unit 名（含 `@` 实例）、mask 链接与 drop-in；文件修复/安装属 L3，mask/管理面属 L3–L4 |
| **B. 启动执行链失败** | `ExecStartPre`、`ExecStart`、`ExecStartPost`、`ExecStop` 或主进程失败 | G1 `ActiveState=failed` 且 `Result=exit-code`/`signal`/`core-dump`；G5 journal 定位失败的具体 Exec 行；G7 起止时间戳与 `ExecMainCode`/`ExecMainStatus` 对照 | 先读日志与退出码，不靠反复 `restart` 猜；`restart` 普通服务按 L2，关键/管理面按 L3–L4 |
| **C. 依赖/排序/触发超时** | `Requires`/`Wants`/`After`/`Before`、循环依赖、`.timer`/`.socket`/`.path` 触发或启动 job 卡住 | G2 依赖/逆依赖/排序与 `list-jobs`；G3 `verify` 报 ordering cycle；G5 出现 timeout/依赖未就绪；G6 启用了触发器但目标未起来 | 区分「顺序不对」与「依赖失败传播」；依赖/unit 修改属 L3，管理面或全局目标属 L4 |
| **D. 运行身份/环境/资源限制** | 用户/组、工作目录、环境变量、文件系统沙箱、cgroup/limits、权限导致失败 | G4 `User`/`Group`/`EnvironmentFiles`/`WorkingDirectory`/`Limit*`/`Protect*`/`NoNewPrivileges`/`CapabilityBoundingSet`；G5 对应 EACCES/ENOENT/OOM；G7 启动时间 | 只列变量名与脱敏值；改 drop-in 属 L3，影响管理面或系统级资源属 L4 |
| **E. 启用/触发与启动链** | `enable`/`disable` 状态、socket/timer/path 激活、preset、alias/indirect/static unit 混淆 | G6 `UnitFileState`、`UnitFilePreset`、`WantedBy`/`RequiredBy`、`TriggeredBy`/`Triggers`；G8 manager 状态 | 区分 enabled（开机链接）与 active（当前运行）；enable/disable 普通 unit 属 L3，管理面/关键启动链属 L4 |
| **F. manager/日志存储/时钟** | systemd manager degraded、journal 不可读/已轮转、系统时钟偏差导致日志窗口误判 | G8 `is-system-running`/failed units/`list-jobs`；G0/G8 时间；G5 `journalctl --disk-usage`/`--list-boots`/权限错误 | 先补 manager/时钟/存储证据；`systemctl daemon-reexec`、journal 清理、时钟大跳变属 L4 |
| **G. 应用自身或外部依赖** | systemd 显示 active，但应用自身卡死、健康检查失败或外部依赖不可用 | G1 `is-active` 与 `ActiveState` 正常；G4 进程/资源有界证据；G5 应用日志；G7 启动后无异常；本机网络等其它层另证 | 保持 unit 现场，转应用日志/网络/数据库等对应技能；不以「restart 一下」代替定位 |
| **H. 证据不足/未定因** | 关键组无权限、工具缺失、超时、未检查，或结果互相冲突 | 状态表中有「无权限/工具缺失/超时或部分完成/未检查」；运行态与配置文件矛盾 | 记「不确定」，写清缺口和补证命令；不把空白或旧日志写成结论 |

**判定顺序**：先看 G0（能不能查、查得全不全），再看 G1/G3（unit 的运行时状态与真实加载片段），G2 核对依赖与启动 job，G4 排除执行环境，G5 用有界 journal 定位失败点，G6/G7 区分启用触发与启动耗时，G8 复核 manager 与时钟。**只有一个组的结果不足以给高置信度结论**；如关键组是「未检查/超时或部分完成/无权限/工具缺失」，结论写「不确定」或「部分完成」。

**「服务正常」的成立条件**：目标 unit 的 G1 状态、G3 片段/drop-in、G4 运行环境、G5 日志、G6 启用/触发、G8 manager 状态都有实际输出且与预期一致；G2 无依赖问题（或确实没有依赖）、G7 启动耗时正常；若某组是可选/不适用，必须写出理由。少一项就写「未完全验证」。`is-active` 返回 active 只是 G1 的一项，不是全部结论。

---

## 2. L0 纪律、8 个状态、预算与截断

### 2.1 统一状态（每个子项和每个组都要标）

| 状态 | 什么时候写 | 触发示例（Ubuntu 24.04.3 Server） | 报告处理 |
|---|---|---|---|
| **正常** | 命令真实执行、退出码符合预期、输出完整，且结论与预期一致 | unit 按预期 active/inactive，`Result=success`，无失败的 Exec 与依赖 | 附证据；不得用「未运行」冒充 |
| **异常** | 命令真实执行并证明故障，例如 unit failed、ExecStart 非零、必需依赖失败、配置被 mask 阻止 | `systemctl status` 显示 failed；`Result=exit-code`；`systemctl cat` 显示冲突的 `ExecStart=` | 写证据与影响面；不自动修复 |
| **不确定** | 命令执行了，但结果有歧义、运行态与文件态矛盾、或只能证明「未发现」 | `systemctl show` 与 `systemctl cat` 不一致；日志为空但权限/存储未知；`is-active` inactive 但可能由 timer 按需触发 | 写「下一步补证」，结论不与异常混同 |
| **未检查** | 因整轮 90 秒预算不足、剩余时间少于 8 秒、目标 unit 未给出、前置组中止而未运行 | 总预算耗尽后未跑 G7/G8；没有 `<UNIT>` 时 G1–G7 未执行；预算模拟下 G8 被跳过 | 写「未检查 + 原因」进入盲区；不得写成正常；runner 对未运行组和未运行子项保留占位 |
| **无权限** | 命令因 `Permission denied`、`Operation not permitted`、需要 root 或 journal ACL 限制而失败 | 非 root/非 `systemd-journal` 组运行 `journalctl -u` 被拒；读取 `/proc/<pid>/environ` 被拒；`systemd-analyze verify` 读某片段被拒 | 标明所需权限与受影响字段；不自动 `sudo` 代为提权 |
| **不适用** | 该特性/动作在该 unit 或主机上本来不存在、未启用或未被使用 | unit 没有 `ExecStartPre`/`ExecStartPost`/`ExecReload`；`UnitFileState=static` 导致 enable/disable 不适用；没有 `WantedBy`/触发器；没有上一启动日志 | 写「不适用 + 原因」；不算故障；若功能已配置/被引用却缺失或失效，转「工具缺失」或「异常」 |
| **工具缺失** | 所需命令或工具不在 PATH；或本应使用的 manager 工具缺失 | 受限 PATH 中没有 `systemctl`/`journalctl`/`systemd-analyze`/`ps`；无法验证 unit | 写替代路径或盲区；不用猜输出 |
| **超时或部分完成** | 任一命令超时、组超时、输出被截断，或只完成了组内部分命令 | `systemctl` 卡住被 `timeout` 杀掉；journal 输出超过 120 行/64 KiB；总预算提前截断 | 写明截断/超时点；后续组视剩余预算决定是否继续 |

判定规则：

- **先判「是否启用/被引用」，再判「缺失/故障」**：可选子项没有配置（例如没有 `ExecReload`、没有 timer/socket 触发）记「不适用」；已配置但工具缺失记「工具缺失」；配置存在且命令真实执行后失败才记「异常」。`systemctl is-active` 的 active/inactive 必须与 `LoadState`、`ActiveState`、`SubState`、`Result`、`UnitFileState` 交叉核对。
- **组状态只由子项状态按规则汇总，组级退出码（RC）不得单独作为结论**：一个组内同时出现多种状态时，组状态取最影响结论的那个（顺序：异常 > 无权限/工具缺失/超时或部分完成/未检查 > 不确定 > 正常），并在明细里保留所有子项状态。只有全部必需子项真实执行、输出完整、结论与预期一致，组才写「正常」。
- **管道不传递真实 RC**：`cmd | head` 的退出码通常只反映 `head`，不得据此断言 `cmd` 成功。统一 runner 对每条子命令单独记录 `rc`、stdout/stderr、墙钟耗时、是否超时、是否截断；必要时使用 `set -o pipefail` 或 `PIPESTATUS`。`rc=0` 加空输出、截断输出或权限错误，同样不得直接写「正常」。
- **退出码分类**：GNU `timeout` 返回 `124`（或 `--kill-after` 后的 `137`）归「超时或部分完成」；命令缺失（`127`）归「工具缺失」；权限拒绝（`126`/`EACCES`、`Permission denied`）归「无权限」；`systemctl status` 的 3（not running）/4（no such unit）不能自行解释为「正常」，要结合 `LoadState`；其它非零值先看 stderr 和运行身份，再归「异常」或「不确定」，不单凭数字定因。
- **未检查/不适用必须有可见占位**：每个未运行组、未运行子项都要写出状态和原因（如 `未检查(reason=budget<8s)`、`未检查(reason=no_unit)`、`不适用(reason=no_exec_reload)`、`不适用(reason=static_unit)`）；不得留空白，也不得用「未见异常」代替未知。
- **只读边界**：本技能只运行查询、读取、统计与有界解析；不执行 `systemctl start/stop/restart/reload/enable/disable/mask/unmask/edit/revert/daemon-reload/daemon-reexec`、`systemctl reset-failed`、`journalctl --vacuum-*`/`--rotate`/`--flush`/`--sync`、`systemd-analyze plot`、`systemd-run`；不写任何 unit/drop-in 文件；报告是唯一允许的落盘产物。

### 2.2 预算与上限

| 范围 | 上限 | 到达上限时 |
|---|---|---|
| 整轮 L0 | **90 秒**；顶层探针 **≤ 60 条** | 剩余时间不足 8 秒时停止启动新组；未跑组/子项记「未检查」 |
| G0 | 5 秒 | 记超时或部分完成；继续时只跑核心组 |
| G1 | 8 秒 | 保留已有输出，截断处标「超时或部分完成」 |
| G2 | 10 秒 | 不再追加无限依赖/任务枚举 |
| G3 | 9 秒 | 同上；`systemd-analyze verify` 内层再限 4 秒 |
| G4 | 12 秒 | 只保留目标 unit 的运行用户/环境/限制与一个 MainPID 的有界取证 |
| G5 | 18 秒 | journal 只取当前 boot 近 30 分钟，超行数/字节即停 |
| G6 | 8 秒 | 不再列全局 timer/socket |
| G7 | 12 秒 | 保留 `systemd-analyze time` 与目标 unit 的关键链摘要 |
| G8 | 8 秒 | 同上；不再追加全局 failed 列表 |
| 单条命令 stdout | **64 KiB 或 120 行**，任一先到即截断 | 标截断；保留错误摘要与关键行 |
| 单条命令 stderr | 16 KiB 或 40 行 | 标截断 |
| 单组输出（原样证据） | **256 KiB** | 超限即截断，只保留头部/尾部与关键行索引 |
| 原始证据总量 | **1 MiB** | 超限时先保留每组的摘要与关键行，原文移入本地归档 |
| 最终报告 | **32 KiB 或 300 行**以内 | 超限用表格汇总，命令原文放附录或本地证据文件 |

执行纪律：

- **统一 runner**：每条命令的真实调用为 `timeout <秒>s bash -c '<命令>'`（或等价进程级超时）；runner 记录退出码、墙钟耗时、stdout/stderr 是否截断、是否超时。命令示例中的 `timeout` 是上限；管道里的 `head` 只是辅助上限，不替代状态记录。
- **只读**：只能运行查询、读取、统计与有界解析；不得执行 `systemctl` 的写入动作、`journalctl` 的清理动作、`systemd-analyze plot`、`systemd-run`、`systemd-escape` 之外的生成文件动作；不得直接读取或输出 `/etc/shadow`、私钥或无边界地 `/proc/*/environ`。账户锁定状态只允许通过 `passwd -S` 的**状态字段**核对：输出只保留前 3 列（用户名、状态、最近更改日期），不得读取或输出密码哈希；权限不足时记「无权限」，不得改用 `sudo`。
- **不用 `sudo` 代替权限判断**：当前用户无权限时记「无权限」；需要 root 才能看清的字段（journal、`/proc/<pid>/environ`、部分 unit 文件、`systemd-analyze` 片段）写入盲区，后续在变更单中说明如何补证。
- **不群扫、不无界枚举**：只围绕用户给出的 `<UNIT>` 取证；`--failed`、`list-jobs`、`list-timers` 等全局视图只取有限条并注明是全局线索，不扫全部 unit、不读取所有日志。
- **不读敏感明文**：G3 的 `systemctl cat` 原文与 G4 的 `Environment=`/`EnvironmentFiles=` 可能含口令/Token/私钥；**原始证据与报告输出都必须先脱敏**，值统一替换为 `<redacted>`，报告中最多保留变量名（G3 的 `Environment=` 行可整行替换为 `Environment=<redacted>`，不得直接粘贴未经脱敏的 `systemctl cat` 原文）。无法可靠过滤时删除敏感行并记「不确定」；命令行的 `args` 同理。需保留的原始证据只写入受控加密/最小权限目录并记录路径，不进入仓库或对外报告。
- **不把写盘当 L0**：本技能的输出报告是唯一允许的落盘产物；备份、回滚脚本、临时 unit 属于 >L0 的变更准备，获准后按变更单执行，不能混在本轮只读命令里。

---

## 3. G0–G8 只读取证组

**通用约定**：以下所有命令均为 L0；`<UNIT>` 由用户给出，必须是单个明确的 unit 名（允许 `foo@bar.service`），不接收通配符、列表、模糊名称或 `--all`；遇到模糊目标先记「未检查(reason=no_unit)」并向用户要精确 unit 名，不扫描全部服务。`<UNIT>` 可带 `.service`、`.socket`、`.timer` 等后缀；省略后缀时先确认 `systemctl list-unit-files` 的唯一匹配，无法唯一确认就记「不确定」。每组按顺序执行，组结束后先落组状态，再决定下一组。

### G0 环境与工具（5 秒）

```bash
timeout 5s bash -c '
id
. /etc/os-release 2>/dev/null && printf "%s\n" "$PRETTY_NAME"
uname -r
systemd-detect-virt 2>/dev/null || true
systemctl --version 2>/dev/null | sed -n "1p"
printf "BOOT_ID=%s\n" "$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)"
uptime
for c in systemctl journalctl systemd-analyze systemd-cgls loginctl ps namei stat readlink coredumpctl busctl timeout getent passwd awk; do
  command -v "$c" >/dev/null 2>&1 || printf "MISSING %s\n" "$c"
done
' 2>&1 | head -n 120
```

判读：记录发行版/内核、虚拟化标识、systemd 版本、boot id、当前用户与缺失命令。G0 不据「工具缺失」直接判断服务坏；但后续用到该工具时该组记「工具缺失/未检查」。非 root 的 `id` 输出必须保留，决定 G4/G5/G8 的权限盲区。`systemd --version` 与 `systemctl --version` 通常同行输出，记录其中之一及实际版本号即可。

### G1 目标 unit 的运行时状态（8 秒）

```bash
timeout 8s bash -c '
v="$1"
printf "== is-active ==\n"; systemctl is-active "$v" 2>&1; printf "RC=%s\n" "$?"
printf "== is-enabled ==\n"; systemctl is-enabled "$v" 2>&1; printf "RC=%s\n" "$?"
printf "== status ==\n"; systemctl status --no-pager --full --lines=25 "$v" 2>&1 | head -n 80
printf "== show ==\n"; systemctl show "$v" -p Id,Names,Description,LoadState,ActiveState,SubState,UnitFileState,UnitFilePreset,Result,MainPID,ExecMainPID,ExecMainCode,ExecMainStatus,ExecMainStartTimestamp,ExecMainExitTimestamp,ActiveEnterTimestamp,ActiveExitTimestamp,InactiveEnterTimestamp,StateChangeTimestamp,NRestarts,Restart,RestartUSec,StartLimitBurst,StartLimitIntervalUSec,TimeoutStartUSec,TimeoutStopUSec,WatchdogUSec,Triggers,TriggeredBy,Job 2>&1
' _ "<UNIT>" 2>&1 | head -n 120
```

判读：`LoadState` 区分 `loaded`、`not-found`、`masked`、`error`、`bad-setting`、`stub`；`ActiveState`/`SubState` 区分 `active/running`、`active/exited`、`inactive/dead`、`failed/failed`、`activating/auto-restart`、`deactivating`、`reloading`；`Result` 是最近一次结果（`success`、`exit-code`、`signal`、`core-dump`、`timeout`、`watchdog`、`oom-kill`、`start-limit-hit`、`resources`、`failure` 等），必须与状态和时间戳一起看。`is-active` 的 `active` 不等于健康；oneshot + `RemainAfterExit=yes` 可以是 `active/exited`；socket/timer 激活的服务可能在用户查看时 `inactive/dead`，但触发器正常。`status` 的退出码 3/4 和管道 RC 不得单独定因。

### G2 依赖、逆依赖、排序与任务（10 秒）

```bash
timeout 10s bash -c '
v="$1"
printf "== dependencies ==\n"; systemctl list-dependencies --all --plain --no-pager "$v" 2>&1 | head -n 70
printf "== reverse dependencies ==\n"; systemctl list-dependencies --reverse --plain --no-pager "$v" 2>&1 | head -n 50
printf "== unit properties ==\n"; systemctl show "$v" -p Requires,Requisite,BindsTo,Wants,PartOf,ConsistsOf,Conflicts,ConflictedBy,WantedBy,RequiredBy,RequisiteOf,BoundBy,Before,After,RequiresMountsFor,PropagatesReloadTo,ReloadPropagatedFrom,Job 2>&1
printf "== jobs ==\n"; systemctl list-jobs --no-pager --no-legend 2>&1 | head -n 30
' _ "<UNIT>" 2>&1 | head -n 140
```

判读：**顺序（Before/After）不产生依赖，依赖（Requires/Wants）也不自动保证顺序**；`Wants` 是弱依赖，子项失败通常不拖垮父项；`Requires`/`BindsTo` 失败会按语义传播；`PartOf` 影响 stop/restart 传播。`list-dependencies` 只展示当前可见/加载的依赖，可能漏掉未加载或静态定义的逆向关系，必须与 `show` 的属性和 `--reverse --all` 交叉看。`list-jobs` 的等待/运行 job 是启动卡住的关键线索；Job 超时先看 G5/G7 和依赖，不要直接归为 unit 本身。没有反向依赖时记「不适用(reason=no_reverse_dependency)」而不是「正常」。**ordering cycle 的运行态陷阱**：出现排序环时，`systemctl start` 的退出码可能仍为 0，但 unit 最终可能停在 `inactive/dead`（或启动 job 被取消），不能以 `RC=0` 断言已启动；必须联合 G2 的依赖/环路属性与 `list-jobs`、G3 的 `systemd-analyze verify`、G1 的 `ActiveState`/`SubState`/`Result` 和 G5 journal 判读，若没有 G1 `active/running` 与 job 完成证据，结论记「不确定」或「异常」。

### G3 fragment、drop-in、加载路径与静态校验（9 秒）

```bash
timeout 9s bash -c '
v="$1"
printf "== cat ==\n"; systemctl cat --no-pager "$v" 2>&1 | sed -E "s/^[[:space:]]*Environment=.*/Environment=<redacted>/" | head -n 100
printf "== fragment/drop-in paths ==\n"; systemctl show "$v" -p FragmentPath,SourcePath,DropInPaths,UnitFileState,UnitFilePreset,Transient,LoadState,Usage,Names 2>&1
printf "== unit search paths ==\n"; systemd-analyze unit-paths 2>&1 | head -n 30
printf "== verify ==\n"; timeout 4s systemd-analyze verify "$v" 2>&1 | head -n 40
' _ "<UNIT>" 2>&1 | head -n 140
```

判读：`systemctl cat` 按**实际加载顺序**列出片段与全部 drop-in，文件头部注释给出路径；不要只看某个文件名猜覆盖关系。unit 路径优先级通常为 `/etc/systemd/system` > `/run/systemd/system` > `/usr/local/lib/systemd/system` > `/usr/lib/systemd/system`，同名片段/同名 drop-in 高优先级目录遮蔽低优先级目录；同一 drop-in 目录内按文件名字典序加载，后加载的赋值覆盖前值，空的 `ExecStart=`、`Environment=`、`ListenStream=` 等会清空此前列表/值。模板 unit（`foo@.service`）的实例 `foo@bar.service` 还可能读取 `foo@.service.d` 和实例 drop-in，`systemctl cat <INSTANCE>` 是主证据。**G3 输出脱敏前置**：示例命令在输出前把 `Environment=` 行整行替换为 `Environment=<redacted>`；原始 `systemctl cat` 输出不得直接落证或进入报告，自建命令绕开过滤器时也必须按第 7 节规则过滤；无法可靠识别敏感值时删除整行并记「不确定」，变量名只从经过去值的 G4 字段获取。`systemd-analyze verify` 是静态读取而非当前 manager 的运行时判定；它可能因依赖/模板/环境噪声给出警告，逐条保留原文和 RC，不能替代 `systemctl show/status`。

### G4 运行用户、环境、工作目录、限制与沙箱（12 秒）

```bash
timeout 12s bash -c '
v="$1"
systemctl show "$v" -p User,Group,SupplementaryGroups,DynamicUser,Environment,EnvironmentFiles,PassEnvironment,UnsetEnvironment,WorkingDirectory,RootDirectory,RootImage,UMask,Nice,OOMScoreAdjust,Restart,RestartUSec,StartLimitBurst,StartLimitIntervalUSec,TimeoutStartUSec,TimeoutStopUSec,WatchdogUSec,RuntimeMaxUSec,KillMode,KillSignal,LimitNOFILE,LimitNPROC,LimitCORE,TasksMax,MemoryMax,CPUQuota,PrivateTmp,PrivateDevices,ProtectSystem,ProtectHome,NoNewPrivileges,CapabilityBoundingSet,AmbientCapabilities,ReadWritePaths,InaccessiblePaths,ProtectKernelTunables,ProtectControlGroups 2>&1 | sed -E "s/^[[:space:]]*Environment=.*/Environment=<redacted>/"
printf "== account lookup (local files only) ==\n"
d=$(systemctl show "$v" -p DynamicUser --value 2>/dev/null || true)
u=$(systemctl show "$v" -p User --value 2>/dev/null || true)
g=$(systemctl show "$v" -p Group --value 2>/dev/null || true)
[ -z "$u" ] && u=root
printf "USER=%s GROUP=%s DYNAMICUSER=%s\n" "$u" "$g" "$d"
if [ "$d" = "yes" ]; then
  printf "DYNAMIC_USER=yes (skip persistent account lookup)\n"
else
  if command -v getent >/dev/null 2>&1; then
    printf "== passwd entry (files only) ==\n"; getent -s files passwd "$u" 2>&1 | head -n 2
    if [ -n "$g" ]; then
      printf "== group entry (files only) ==\n"; getent -s files group "$g" 2>&1 | head -n 2
    else printf "GROUP=default (not declared)\n"; fi
  else printf "MISSING getent\n"; fi
  if command -v passwd >/dev/null 2>&1; then
    printf "== account status (only fields 1-3) ==\n"; LC_ALL=C passwd -S "$u" 2>&1 | awk "{print \$1, \$2, \$3}" | head -n 2
  else printf "MISSING passwd\n"; fi
fi
p=$(systemctl show "$v" -p MainPID --value 2>/dev/null || true)
printf "MAINPID=%s\n" "$p"
case "$p" in ("") ;; (0) ;; (*[!0-9]*) ;; (*) ps -o pid,ppid,user,group,lstart,etime,stat,comm,args -p "$p" 2>&1; [ -r "/proc/$p/limits" ] && cat "/proc/$p/limits" 2>&1; [ -r "/proc/$p/status" ] && sed -n "1,90p" "/proc/$p/status" 2>&1 ;; esac
' _ "<UNIT>" 2>&1 | head -n 160
```

判读：`User`/`Group`、`SupplementaryGroups`、`WorkingDirectory`、`RootDirectory` 和 `EnvironmentFiles` 只记录**声明值/路径**；`EnvironmentFiles` 的内容是受保护的运行时配置，除非已获授权且已脱敏，不要展开到报告，`Environment=` 的值按敏感模式遮蔽。`PrivateTmp`/`ProtectSystem`/`ProtectHome`/`NoNewPrivileges`/`CapabilityBoundingSet`/`ReadWritePaths` 等会影响服务实际可写/可读位置；`Limit*`/`TasksMax`/`MemoryMax`/`CPUQuota` 与 cgroup 运行态结合看。`MainPID=0` 时不要断言进程死亡（可能为 `RemainAfterExit`、oneshot 已退出、Type=forking 尚未写出 PID 等），先看 G1 的 `Type`/`SubState`/时间戳。非 root 读 `/proc/<pid>/environ`/`status` 可能被拒，记「无权限」，不要用 `sudo`。

**账户核对**：示例脚本只读本地账户数据库（`getent -s files`）；`User=`/`Group=` 未声明时 systemd 默认 `root`，`DynamicUser=yes` 使用临时动态账号，跳过 passwd 查询是预期行为。`getent -s files` 查无结果只表示“不在本地 passwd/group 文件中”，LDAP/SSSD/winbind 等 NSS 账户可能不在其中，不得据此写“账号不存在”；本技能不联网查询目录服务。`passwd -S` 只保留前 3 列（用户名、状态码、最近更改日期），状态码 `P` 可登录、`L` 锁定、`NP` 无密码；不读取或输出哈希，权限不足记「无权限」，不改用 `sudo`。**锁定密码不等于 systemd 服务无法运行**：系统服务不经交互式密码认证，`root`、已运行进程、`DynamicUser` 和数值 UID 也不能用 `passwd -S` 的“可登录/锁定”直接推断服务状态，必须结合 `User=` 声明、G1 状态、G5 日志和 G7 启动证据；数值 UID/GID 仍按原值记录。`Environment=` 脱敏在输出前完成；G3 `systemctl cat` 与原始 `show` 都必须同样处理，缺失脱敏能力时删整个值，不把原始值写入报告。

### G5 journal 日志与存储盲区（18 秒）

```bash
timeout 18s bash -c '
v="$1"
printf "== unit logs (bounded) ==\n"; journalctl -u "$v" -b --since "-30 min" -n 120 --no-pager -o short-iso 2>&1 | head -n 100
printf "== warning+ logs ==\n"; journalctl -u "$v" -b -p warning..emerg -n 40 --no-pager -o short-iso 2>&1 | head -n 40
printf "== journal storage ==\n"; journalctl --disk-usage 2>&1 | head -n 5
printf "== boots ==\n"; journalctl --list-boots --no-pager 2>&1 | tail -n 5
printf "== journald config keys ==\n"; systemd-analyze cat-config systemd/journald.conf 2>/dev/null | grep -Ev "^[[:space:]]*(#|$)" | head -n 40
' _ "<UNIT>" 2>&1 | head -n 140
```

判读：**空日志不是正常证据**：可能是 unit 确实没有输出、日志被轮转/清理、`Storage=none`/volatile、速率限制触发、时钟偏差、当前 boot 没有进入日志、unit 名/实例名不匹配，或当前用户没有读取权限。先看 `journalctl --disk-usage`、`--list-boots`、journald 配置关键字和时间，再决定记「不确定」「无权限」「未检查」或「不适用」。只取 `-b --since "-30 min"` 的有界窗口；需要上一 boot 时用 `journalctl -b -1 -u <UNIT> -n 80 --no-pager`，但只有在 `--list-boots` 显示存在上一 boot 时才查，否则记「不适用(reason=no_previous_boot)」。禁止 `journalctl -f`、无 `-n`/`--since` 的整库扫描、`--rotate`/`--vacuum-*`；`systemd-analyze cat-config` 可能读取 `/etc/systemd/journald.conf.d` 等路径，先确认权限。

### G6 启用、触发与开机链接（8 秒）

```bash
timeout 8s bash -c '
v="$1"
printf "== enabled state ==\n"; systemctl is-enabled "$v" 2>&1; printf "RC=%s\n" "$?"
printf "== unit file state ==\n"; systemctl show "$v" -p UnitFileState,UnitFilePreset,WantedBy,RequiredBy,RequisiteOf,BoundBy,Triggers,TriggeredBy,Following,FollowingConsistsOf,Transient 2>&1
printf "== enablement links ==\n"; systemctl list-unit-files --no-pager --no-legend "$v" 2>&1 | head -n 20
printf "== timer/socket/path units ==\n"; systemctl list-units --all --plain --no-pager --type=timer --type=socket --type=path 2>&1 | head -n 25
printf "== default target ==\n"; systemctl get-default 2>&1
' _ "<UNIT>" 2>&1 | head -n 120
```

判读：`UnitFileState` 的 `enabled`/`disabled`/`static`/`indirect`/`generated`/`transient`/`masked`/`alias`/`bad` 与 `is-enabled` 的 RC 要分开记录；`static` 不代表不能运行（可能被依赖或触发器拉起），`disabled` 可能在开机后被其他 unit 启动，`indirect`/`alias` 需追到真实 unit。`WantedBy`/`RequiredBy` 是安装链接语义，`TriggeredBy`/`Triggers` 是运行时触发关系；socket/timer/path 列表只作有限线索（25 条内），不要枚举全部 unit。`systemctl disable` 不等于立即 stop，`enable` 不等于立即 start；`enable --now`/`disable --now` 必须拆成两个变更动作分别评估。

### G7 启动耗时与关键链（12 秒）

```bash
timeout 12s bash -c '
v="$1"
printf "== manager time ==\n"; SYSTEMD_PAGER=cat systemd-analyze time 2>&1 | head -n 20
printf "== blame top ==\n"; SYSTEMD_PAGER=cat systemd-analyze blame 2>&1 | head -n 20
printf "== critical chain ==\n"; timeout 6s env SYSTEMD_PAGER=cat systemd-analyze critical-chain "$v" 2>&1 | head -n 40
printf "== timestamps ==\n"; systemctl show "$v" -p ActiveEnterTimestamp,ActiveExitTimestamp,InactiveEnterTimestamp,InactiveExitTimestamp,StateChangeTimestamp,ExecMainStartTimestamp,ExecMainExitTimestamp,ExecMainPID,ExecMainCode,ExecMainStatus,NRestarts,Restart 2>&1
' _ "<UNIT>" 2>&1 | head -n 120
```

判读：`systemd-analyze time` 只覆盖 kernel/initrd/user space 的大阶段，`blame` 是各 unit 自身耗时（会因并行、依赖等待和同期启动而误读），`critical-chain` 是启发式关键链而非故障判定；把三者与 G1/G5/G7 起止时间戳、`NRestarts` 对照。启动时间戳可能为空（尚未启动或未创建），空值不是 0 秒；时钟跳变会让时间差异常，结合 G8 的 `timedatectl`。不要把 `blame` 第一名直接认定为根因，也不要仅凭启动慢就判故障，先确认服务是否 active、是否有失败 Exec、是否依赖等待。

### G8 manager、失败列表、任务、时钟与复核（8 秒）

```bash
timeout 8s bash -c '
v="$1"
printf "== manager state ==\n"; systemctl is-system-running 2>&1; printf "RC=%s\n" "$?"
printf "== failed units ==\n"; systemctl --failed --no-pager --plain 2>&1 | head -n 25
printf "== jobs ==\n"; systemctl list-jobs --no-pager --no-legend 2>&1 | head -n 20
printf "== recent errors ==\n"; journalctl -b -p err..emerg -n 30 --no-pager -o short-iso 2>&1 | head -n 30
printf "== time ==\n"; timedatectl 2>&1 | head -n 12
printf "== target recheck ==\n"; systemctl show "$v" -p LoadState,ActiveState,SubState,UnitFileState,Result,FragmentPath,DropInPaths 2>&1
' _ "<UNIT>" 2>&1 | head -n 140
```

判读：`is-system-running` 的 `running`/`degraded`/`maintenance`/`starting`/`initializing`/`offline`/`unknown` 是 manager 全局状态，不能替代目标 unit 的 G1；`degraded` 可能来自与本服务无关的历史 failed unit，记录为全局线索，不直接归因。`list-jobs` 出现长期运行/等待 job 时回看 G2/G5；`journalctl -b -p err..emerg` 只取有限全局错误，用于交叉验证，不替代 G5 的目标日志；时间偏差会扭曲日志窗口与启动耗时。G8 的 target recheck 与 G1 对照，检查在取证过程中是否发生变化；若变化，报告「取证期间运行时变化」，不把前后结果混成一个结论。

---

## 4. 判定与交叉验证

| 观察组合 | 结论倾向 | 必须补的对照 | 避免 |
|---|---|---|---|
| G3 `LoadState=not-found`/`error`/`bad-setting`，`FragmentPath` 为空或异常 | A（unit 文件/加载） | 安装包文件列表、unit 名/实例名拼写、alias、路径优先级、`systemd-analyze verify` | 把「unit 不存在」当成「服务进程死了」 |
| G1 `ActiveState=failed`，`Result=exit-code`/`signal`/`core-dump`，G5 有具体 Exec 报错 | B（执行链） | `systemctl cat` 的所有 `ExecStartPre/Start/Post/Stop`、退出码、`journalctl -u` 行号、`systemctl status` | 只反复 restart 覆盖现场；只看 `ExecMainStatus` 忽略 Pre/Post |
| G1 `inactive/dead`、`Result=success`，G6 有 socket/timer 触发，或 `Type=oneshot` `RemainAfterExit=yes` | 正常/按需；不直接判异常 | `SubState`、`UnitFileState`、`TriggeredBy`/`Triggers`、G5 触发日志、明确预期的启停策略 | 把 inactive 或 `is-active` 非 0 一律当故障 |
| G2 存在 ordering cycle / 必需依赖 failed / G8 job 卡住 | C（依赖/排序/触发） | `list-dependencies --all/--reverse`、`show` 的 Requires/Wants/After/Before、`systemd-analyze verify`、G5 日志 | 把 `After=` 当成依赖；把 `Wants` 失败当 `Requires` 失败 |
| G4 `User`/`Group`/`EnvironmentFiles`/`WorkingDirectory` 与报错中的实际用户/路径不一致；有 Permission denied/ENOENT/OOM | D（运行环境） | `/proc/<pid>/limits`、`status`、G5 的 EACCES/ENOENT/OOM 行、G1 时间戳 | 只看 `Environment=` 而忽略 `EnvironmentFiles` 和沙箱；输出密钥明文 |
| G6 `is-enabled` disabled/static/indirect，但 G1 active 或 G2 有依赖拉起；或 enabled 但 inactive | E（启用/触发） | `UnitFileState`、`WantedBy`/`RequiredBy`、socket/timer、`get-default`、独立的 `systemctl start` 结果 | 把 enable 当 start、把 disabled 当永远不会运行 |
| G1/G3/G4 显示 unit 正常，G8 manager `running`，但应用自身健康检查失败；本机其它层正常 | G（应用/外部依赖） | 应用日志、健康检查、端口/外部依赖；本机网络/存储单独核对 | 用 systemd 的 active 当作应用业务成功 |
| G3 文件/`systemctl show` 与 G1 运行时矛盾；或关键组「无权限/工具缺失/超时/未检查」 | 不确定/部分完成，或 F（manager/日志/时钟） | 重跑只读证据、`systemctl show` vs `cat` 的字段对照、journal 存储/时钟、`list-jobs` | 用配置文件覆盖运行态；用空白冒充正常 |

**证据权重**：当前运行时状态（`systemctl show`/`status`/`list-jobs`、有界 journal） > 正在生效的 unit/drop-in 文件 > `/usr/lib` 厂商片段与备份/历史日志。两者矛盾时写「配置与运行时不一致」并并列两边证据，不自行猜哪边正确。任何变更提案必须先有对应的 L0 证据；没有定位到层的，不提「一键重启/一键修复」。静态 `systemd-analyze verify` 与运行态冲突时记「不确定」，补 `systemctl show`、G5/G8 证据。

---

## 5. L0–L4 风险分级

**通用定义**：L0 只读；L1 低影响且可立即恢复的临时状态动作；L2 普通服务的启停/重载或 manager 状态刷新（不改变持久配置语义）；L3 持久 unit/drop-in/启用状态或依赖范围受限的变更；L4 可能切断当前管理路径、影响系统启动/关键依赖/日志与凭据面，或批量/通配/整文件替换的高危变更。**远程 SSH 场景对所有 >L0 动作更严格**：必须满足第 6 节的带外控制台、VM 快照首选、可取消延时回滚定时器（若变更跨重启，定时器不能只靠不持久化的 transient 单元）。

| 对象/动作 | L0（只读） | L1 | L2 | L3 | L4 |
|---|---|---|---|---|---|
| unit 状态/诊断 | `status`/`show`/`is-active`/`is-enabled`/`cat`/`list-dependencies`/`journalctl`（有界）/`systemd-analyze` 只读查询 | 无 | 无 | 无 | 无 |
| `reset-failed` | 不执行；先保留失败证据 | 可清单个普通 unit 的运行态失败计数/状态，属可逆低影响，但会丢证据 | 批量或管理面 unit 的 reset 不复用 L1 | — | 清除全局 failed 状态、通配符目标或管理面 unit 失败证据按 L4 |
| `start`/`stop` | 不执行 | 无 | 普通、无下游状态依赖的服务启停；已确认不影响 SSH/管理面 | 有状态、被依赖、影响业务但非管理面的服务 stop/start；需维护窗口 | SSH/网络管理入口、启动关键链、全局 target、批量或通配符启停 |
| `restart` | 不执行 | 无 | 普通 stateless 服务，且已确认有恢复路径与影响窗口 | 有状态/业务关键服务，或 restart 会传播到下游，但非管理面 | 当前 SSH/管理面、网络/日志/关键启动链；
| `reload` | 不执行；先确认支持与配置来源 | 无 | 普通服务、配置已校验、服务明确支持且 reload 不改变持久配置语义 | reload 影响业务连续性或有状态服务，需专项验证 | 管理面（SSH/网络/resolved）或 reload 可能丢失现有入口；不支持 `ExecReload` 时记「不适用」，不能拿 reload 替代 restart |
| `daemon-reload` | 不执行 | 无 | unit 文件与 drop-in 语义未变化，仅刷新 manager 配置 | 配合 L3 的 unit/drop-in 修改；变更单按文件修改级别合并评估 | 全局 manager 配置、关键启动链/管理面相关文件的批量修改，或与管理面重启组合；`daemon-reexec` 单独属 L4 |
| `enable` | 只读 `is-enabled`/`UnitFileState` | 无 | 无 | 普通 unit 的持久开机链接变更；与 start 分开 | 管理面/SSH、网络、日志、启动关键链、全局 target 或批量/通配符 enable |
| `disable` | 只读 | 无 | 无 | 普通 unit 的持久开机链接变更；与 stop 分开 | 管理面/SSH、网络、日志、启动关键链、全局 target，或 remove 多文件 symlink |
| `mask`/`unmask` | 只读 `LoadState`、mask 链接 | 无 | 无 | 普通 unit 的单对象持久 mask/unmask | 管理面/关键启动链，或影响多个 unit 的 mask；删除 `/dev/null` 链接前未确认原 symlink |
| unit/drop-in 修改、删除、替换 | 不执行；只读 `systemctl cat`、`DropInPaths`、`verify` | 无 | 无（修改文件本身不属 L2） | 普通服务单文件的精确新增/修改，备份后 `daemon-reload`，再按需 reload/restart | SSH/网络/resolved/journald、系统级 `systemd/*.conf`、批量/通配/整文件覆盖、删除旧 drop-in 后叠加重启 |
| `enable --now`/`disable --now`/批量 | 不执行 | 无 | 把两部分拆开：enable/disable 按 L3，start/stop/restart 按对应级别 | 单对象普通服务可一次变更单内串联，但记录两阶段与中间状态 | `--now` 涉及管理面或通配符、`systemctl restart --all`、批量 stop/disable |
| journal 清理/轮转/重启 journald | 只读 `journalctl`/`--disk-usage`/`--list-boots` | 无 | 无需清理时不做 | 不改变证据的策略调整按 L3 | `--vacuum-*`/`--rotate`/`--flush`/`--sync`、删除 journal 文件、重启 journald 造成取证盲区；不在只读诊断中执行 |
| reboot/poweroff/daemon-reexec | 只读 uptime/manager 状态 | 无 | 无 | 无 | 重启、关机、`daemon-reexec`、替换全局 target 或系统级 unit 配置 |

**定级细则**：

- 只要动作可能切断当前 SSH 或管理入口，或需要重启 ssh.service/ssh.socket/网络管理面，**至少 L4**；单纯的**增量备用 SSH 监听**（保留旧入口、显式双栈、独立会话验证后）按 L3，清理旧端口另开 L4 变更单。
- `enable`/`disable` 只改变开机链接，不改变当前 active 状态；`--now` 把 `start`/`stop` 叠加进来，必须拆成两个步骤记录。`restart` 不重新读取修改后的 unit/drop-in，需先 `daemon-reload`；`reload` 只发送 `ExecReload`，不等价于重启或重新加载 unit 文件。
- 修改 unit/drop-in 时，文件修改本身和随后的 `daemon-reload`/reload/restart 要作为**同一变更单的连续步骤**评估风险；不要先改文件再以「只是 reload」降级。`systemctl cat` 显示的路径可能来自 `/usr/lib/systemd/system`，不要把 `/usr/lib` 厂商文件当可随意改的源文件；优先在 `/etc/systemd/system` 使用精确 drop-in，并保留原文件。
- `systemctl edit` 会写 drop-in，按 unit/drop-in 修改定级；`systemctl edit --full` 会创建完整覆盖文件，风险高于 `edit`，按对应对象和影响范围评估；本技能不执行任何编辑。
- SSH socket 的硬规则：禁止先写空 `ListenStream=` 再写裸 `<NEW_PORT>`；必须保留旧端口，追加 `ListenStream=0.0.0.0:<NEW_PORT>` 与 `ListenStream=[::]:<NEW_PORT>`，由 `systemctl show ssh.socket -p Listen` 与 `ss -H -ltnp` 全量列表证明双栈与旧端口仍在；独立新 SSH 会话验证后，清理旧端口另走 L4。不要在未备份 `/etc/systemd/system/ssh.socket.d` 时重载 socket。
- 任何**批量、通配符、`--all`、整文件替换、全局配置**的变更按 L4；一次只改一个明确对象。L3 及以上不「顺手一起改」；`systemctl reset-failed` 不能当作修复，清失败态前先保存日志与证据。
- 所有 >L0 动作必须依次通过三道闸门：**核对校验 → 危险操作确认 → 人工最后授权**；L4 另需双人确认/用户复述目标（沿用 `ops-change-safety`）。加载本技能只给 L0，不代表授权任何变更。

---

## 6. 远程防断连与变更顺序

**远程变更固定前置条件**（L1–L4 均适用；L0 不需要）：

1. **带外控制台可达**：虚拟机控制台/云控制台/宿主控制台已打开并验证可登录；只靠当前 SSH 会话不算带外。
2. **VM 快照为首选恢复手段**：变更前创建命名快照（如 `pre-service-<变更ID>-<UTC时间>`），确认可从带外控制台恢复；快照成功前不执行变更。物理机使用已核验的备份/镜像/带外恢复介质。
3. **可取消延时回滚定时器已安排**：在目标机注册独立于当前 SSH 会话的延时恢复任务，到时自动恢复变更前配置；变更成功并完成独立复验后才取消。示例（模板，实际时间/路径由变更单确定）：
   ```bash
   systemd-run --unit=ops-service-manager-rollback --on-active=10min \
     /usr/local/sbin/ops-service-manager-rollback-<ID>.sh
   ```
   `systemd-run` 的 transient 定时器**不跨重启**；需要重启验证或必须在重启后恢复时，改用经审核、已启用的持久 timer，或明确以快照/恢复介质为回滚路径，不能假装 transient 定时器能跨重启。脚本必须可执行、路径/权限先核对；定时器自身属于 L3 准备动作，先备份并验证取消命令。
4. **保留当前 SSH 会话**：不在当前会话里执行会杀掉自身的命令；所有写入先保持现有管理入口，独立新连接验证后才讨论删旧入口。
5. **先增量、后移除**：先加备用 SSH 监听/保留旧 unit，再验证新入口；先 `systemd-analyze verify`，再 `daemon-reload`，再只重载/重启受影响对象；不在失败配置上连续叠加第二个改动。
6. **变更前备份与回滚脚本就绪**：按第 7 节生成备份，校验可读、哈希、原始状态；确认回滚脚本只恢复本次对象，不含 `systemctl restart --all`、`systemctl reset-failed`、通配符或泛清空。

**推荐顺序**：

1. 带外控制台创建快照并记录名称、时间、恢复入口。
2. 生成备份（第 7 节），核对文件、symlink、哈希、原始 `ActiveState`/`UnitFileState`/`Listen`（如涉及 ssh.socket）。
3. 准备回滚脚本与时间线，注册延时定时器并确认状态，记录取消/触发日志位置。
4. 在现有 SSH 会话中按变更单一次一动作执行；每条命令后立即检查 RC 和局部验证结果。
5. 从**独立新 SSH 会话**（或带外控制台）验证；不能只看原会话仍在。涉及 SSH socket/服务时检查 `systemctl show ssh.socket -p Listen`、`ss -H -ltnp` 的全量输出和新旧端口独立连接。
6. 需要验证持久化时在隔离测试 VM 重启后检查；失败或关键验证不通过，立即按第 7 节回滚或恢复快照；定时器触发时检查其日志。
7. 复验全部通过后才取消回滚定时器并记录；清理旧入口、旧 drop-in 要另立 L4 变更单。

**SSH socket 双栈防断连（硬规则）**：

- 备份 `systemctl cat ssh.service ssh.socket`、`/etc/systemd/system/ssh.socket.d/*`（以及 `/etc/systemd/system/ssh.service.d/*` 若存在）、`systemctl show ssh.socket -p Listen`、`ss -H -ltnp` 全量监听、原有 `sshd` 配置。
- 新增备用端口时保留原有监听，drop-in 只追加 `ListenStream=0.0.0.0:<NEW_PORT>` 和 `ListenStream=[::]:<NEW_PORT>`；禁止空 `ListenStream=`，避免 `BindIPv6Only=ipv6-only` 导致只剩 IPv6。
- `sshd -t`/`-T` 用有权限身份验证配置；非 root 的 `no hostkeys available` 记「无权限」，不判配置坏。`sshd -T` 的 `port`/`listenaddress` 是 daemon 配置，不是 socket activation 的实际入口；以 `systemctl show ssh.socket -p Listen` 和 `ss -H -ltnp` 实际监听为准。
- `systemctl show ssh.socket -p Listen` 同时包含旧端口与新 IPv4/IPv6 监听后，再用独立新 SSH 会话分别测试旧端口、新端口；观察窗口内不删除旧端口。重载/重启 ssh.socket/ssh.service 至少按 L4 执行，带外/快照/定时器齐备。

---

## 7. 备份、回滚与复验

### 7.1 备份

变更前备份目录固定为 **`/var/backups/ops-service-manager/<UTC>-<ID>/`**（只压在受控运维路径，不写进代码仓库）。目录与文件权限按现场最小化，备份属于 >L0 准备动作，先列入变更单。

| 对象 | 备份内容 | 备份要点 |
|---|---|---|
| unit/drop-in | `FragmentPath`、`SourcePath`、`DropInPaths` 指向的精确文件与目录；所有 unit/drop-in 的 symlink、mask 链接、文件模式/属主/时间；`systemctl cat "$UNIT"`、`systemctl show` 关键属性 | 同时保存运行时和持久化来源；明确 `/etc`、`/run`、`/usr/local/lib`、`/usr/lib` 各路径，记录哈希；不要覆盖 `/usr/lib` 厂商文件来充当备份 |
| 启用状态/依赖 | `is-enabled`、`UnitFileState`、`UnitFilePreset`、`WantedBy`/`RequiredBy` 对应的 `/etc/systemd/system/*.wants` 链接、`get-default`、关键 `systemctl list-dependencies --reverse` | enable/disable 改的是开机链接；链接也要以 `readlink`/`cp -a` 记录，不能只保存目标文件内容 |
| 运行时状态 | G1 的 `LoadState/ActiveState/SubState/Result/MainPID`、`ExecMainStartTimestamp`、`NRestarts`、`list-jobs`、`systemctl status` | 记录原始 active/inactive/failed，回滚后要恢复到变更前语义；不要一律重新 start 一个原本停用的服务 |
| 环境/限制/日志证据 | `User`/`Group`/`WorkingDirectory`/`Environment` 的属性值（脱敏）、`EnvironmentFiles` 路径与哈希、`systemd-analyze verify` 结果、G5 关键日志行 | **不备份口令/Token 明文到报告**；如需保留原始环境证据，放受控加密/权限目录并只记录路径；日志只保留有界关键行 |

**备份验收**：每个关键文件/链接存在或已记录为不存在；复制后校验 SHA-256（或再次解析）；确认备份目录不在即将被清空的路径；确认快照可恢复；确认回滚脚本只恢复本次记录中的精确对象。备份失败或快照不可恢复即停止变更。示例（仅在变更单中执行，不是 L0）：

```bash
# 示例：记录路径、链接与哈希（实际变量与路径按变更单替换）
date -u +%Y%m%dT%H%M%SZ > "$BK/created-at"
systemctl cat "$UNIT" > "$BK/unit-cat.txt" 2>&1
systemctl show "$UNIT" -p FragmentPath,SourcePath,DropInPaths,UnitFileState,UnitFilePreset,ActiveState,SubState,Result,MainPID > "$BK/state-before.txt" 2>&1
systemctl is-enabled "$UNIT" > "$BK/enabled-before.txt" 2>&1 || true
# 按 FragmentPath/DropInPaths/UnitFileState 对应的链接逐个 cp -a、readlink、sha256sum，禁止通配符和整目录覆盖
```

### 7.2 回滚

回滚必须按**先停增量、再恢复文件/链接、再刷新 manager、最后恢复运行态与复验**的顺序；不要在失败配置上反复 restart。

| 对象/动作 | 回滚动作 | 禁止/注意 |
|---|---|---|
| unit/drop-in 修改 | 用备份清单恢复被覆盖的原文件/链接；按清单删除本次新建且已记录的 drop-in，不使用通配符；核对哈希与路径 | 不覆盖 `/usr/lib` 厂商文件；不使用 `rm -rf *.d`；删除前确认目标只属于本次变更 |
| enable/disable/mask | 恢复备份的 `.wants`/`.requires` symlink 或 mask 链接；按记录的原始 `UnitFileState` 复核；不要把「回滚」写成 `enable --now` | 不把 enable 的恢复和当前进程启动混为一步；不删除未确认归属的链接 |
| daemon-reload | 文件恢复完成后 `systemd-analyze verify "$UNIT"`（有权限时）再进行 `systemctl daemon-reload`；记录 RC | 文件还没恢复就 reload；把 daemon-reload 当作重启服务；`daemon-reexec` 不用于回滚 |
| start/stop/restart/reload | 若原状态为 active/running，按变更前记录恢复运行态（配置变化通常需 reload 后 restart；只有确认服务支持且足够时用 reload）；原为 inactive/dead 则保持 inactive，不擅自 start | 无条件 restart 所有服务；用 reload 代替重新读取 unit/drop-in；用 stop 代替精确回滚 |
| SSH/管理面 | 先恢复 drop-in/配置备份，保留旧端口与带外控制台；验证 `systemctl show ssh.socket -p Listen` 与全量 `ss -H -ltnp`；从独立新 SSH 会话测试；必要时回滚/重启 socket 或从快照恢复 | 只恢复 `sshd_config` 不看 socket；清空 `ListenStream=` 后写裸端口；用未验证配置重启 |
| journal/时钟/manager | 恢复被修改的 journald 配置/时间配置后按实际管理后端重载；必要时从快照恢复；保留失败日志 | `journalctl --vacuum-*`/`--flush`/`--rotate` 作为回滚；强制大跳时钟；`daemon-reexec` 作为普通回滚 |

**回滚完成条件**：备份中的文件/链接/哈希一致；`systemctl show`/`cat`/`is-enabled`/`is-active` 与变更前记录一致；目标服务和独立客户端（如涉及）达到预期；保留的失败证据、带外控制台、快照与回滚定时器状态均复核；任何一项不通过就继续排查或恢复快照，不在「文件已恢复」时提前宣告完成。回滚后删除/取消本次延时定时器，保留证据与日志。

### 7.3 复验标准

| 对象 | 复验命令形状（示例；变更单中替换占位符） | 通过标准 |
|---|---|---|
| unit 文件/加载 | `systemctl cat "$UNIT"`、`systemctl show "$UNIT" -p FragmentPath,DropInPaths,LoadState,UnitFileState,ActiveState,SubState,Result`、`systemd-analyze verify "$UNIT"` | 片段/drop-in 路径与备份/预期一致；无语法/加载错误；运行时状态与变更前/目标一致；verify 的每个警告有解释 |
| Exec/进程 | `systemctl status --no-pager --full --lines=25 "$UNIT"`、`systemctl show -p ExecMainPID,ExecMainCode,ExecMainStatus,MainPID,NRestarts,Result`、`journalctl -u "$UNIT" -b --since "-30 min" -n 80 --no-pager` | 目标 Exec 无失败；`Result` 与预期一致；重启后无循环/start-limit-hit；日志证据与状态一致 |
| 依赖/触发 | `systemctl list-dependencies --all --plain --no-pager "$UNIT"`、`list-dependencies --reverse`、`show -p Requires,Wants,After,Before,TriggeredBy,Triggers`、`list-jobs` | 必需依赖满足、无 ordering cycle；job 完成；触发器按预期；无未解释的失败 unit |
| enable/disable | `systemctl is-enabled "$UNIT"`、`show -p UnitFileState,UnitFilePreset,WantedBy,RequiredBy`、核对 `.wants`/`.requires` 链接 | 与记录的原始/目标状态一致；未改变无关 unit 的链接；`--now` 的 start/stop 部分已单独验证 |
| 运行环境/限制 | `show` 的 User/Group/EnvironmentFiles(脱敏)/WorkingDirectory/Limit*/Protect*；有权限时 `/proc/<pid>/limits` | 与变更目标一致；没有额外放开权限/沙箱；敏感值不出现在报告 |
| SSH/管理面 | 有权限的 `sshd -t`、`sshd -T`（字段）、`systemctl show ssh.socket -p Listen`、`ss -H -ltnp` 全量监听、独立新 SSH 会话 | 旧、新监听与预期一致；新旧入口独立连接成功；非 root 权限错误记「无权限」；当前会话未断 |
| 持久化 | 在隔离 VM 中重启后再次运行 G1–G8 的目标子集，核对 G1/G3/G6/G8 | 变更后的配置在重启后仍符合预期；回滚/清理后恢复基线；未重启则明确写「持久化未验证」 |

**复验证据要求**：记录命令、真实退出码、关键输出行、耗时、截断标记与执行时间；仅看配置文件改写不能作为通过证据。涉及持久化的变更，需在隔离测试 VM 重启后再验证；未执行重启时在报告中写「持久化未验证」。复验失败先回滚再分析，不在失败配置上叠加第二个改动。

---

## 8. 报告与变更提案

文件名：`service_manager-<TAG>-<YYYY-MM-DD>.md`。报告保持紧凑，写以下部分：

1. **结论卡**：一句话结论、方向 A–H、状态（正常/异常/不确定/未检查等）、最关键的 2–3 条证据、下一步。
2. **环境与工具**：Ubuntu 版本、内核、systemd 版本、虚拟化、当前用户、G0 工具缺失/无权限；主机名/用户名可脱敏。
3. **G0–G8 状态表**：每行一个组，列「组 / 状态 / 耗时 / 是否截断或超时 / 关键发现」。8 个状态按需出现，不省略异常项。
4. **关键证据**：每层保留关键输出/行号/命令，敏感信息以占位符替换；完整原始输出放本地证据附录并注明位置。
5. **已验证 / 不确定 / 未检查**：分开列，给每条结论对应证据；不把「没测」写成「未见异常」。
6. **变更提案（仅在需要时）**：对象、级别 L1–L4、目标、完整命令、影响面/中断窗口、备份路径 `/var/backups/ops-service-manager/<UTC>-<ID>/`、带外控制台与快照名、延时回滚定时器、取消条件、回滚步骤、复验命令与期望；涉及跨重启时注明定时器/快照恢复策略。
7. **盲区与下一步**：缺工具、非 root、容器限制、可选触发/日志后端、未执行测试等。

**报告脱敏**：默认遮蔽用户名、主机名、口令/Token/私钥、环境变量值、命令行敏感参数与 journal 中的凭据；内网地址/路径如对排查必要，可保留占位符形式（如 `<UNIT>`、`<USER>`、`<PID>`、`<PATH>`）。对外分享前把主机名、用户名、路径、地址统一替换占位符；原始证据不进入代码仓库。

---

## 9. 常见误判（Ubuntu 24.04.3 Server 优先）

1. **`is-active` 输出 active 就是服务健康**：active 只说明 unit 状态机处于活动态；应用可能卡死、健康检查失败、进程仍在但业务不通，必须结合 G4/G5/G7/G8 与应用层探针。
2. **`is-active` 输出 inactive/非零就是服务坏了**：oneshot 正常退出且 `RemainAfterExit=yes` 会是 `active/exited`，纯 oneshot 可正常变 inactive，`Condition*=` 不满足会跳过，socket/timer 按需触发的服务也可处于 inactive；先看 `Result`、`SubState`、`Type` 和触发器。
3. **`is-enabled` 显示 disabled 就永远不会在开机运行**：socket/timer/path、其他 unit 的 Wants/Requires、`static`/`alias`/`indirect`/`generated`/`transient` 都可能在开机或运行时拉起；看 G6 与 G2。
4. **`is-enabled` 显示 enabled 就等于当前运行或开机一定成功**：enabled 只是安装链接；服务可能启动失败、被 mask 遮挡、依赖失败或配置已坏；enabled 与 active 必须分列。
5. **`systemctl status` 退出码 0 就代表全部正常**：status 的 RC 只反映当前单元状态查询；服务可能是 active 但业务失败，或命令被管道/分页改变 RC；inactive 时 RC 3、找不到 unit 时 RC 4，都要结合 `LoadState`、`ActiveState` 解释。
6. **`ExecMainStatus=0` 或没有 MainPID 就说明启动链没问题**：`ExecStartPre`/`ExecStartPost` 失败时主进程可能从未启动，`ExecMainStatus` 仍为 0 或为空；逐条看 `systemctl cat` 的 Exec 行和 journal 的失败行，不只看主进程字段。
7. **`Result=success` 就代表当前服务正常**：`Result` 是最近一次执行结果，可能来自上一次成功启动；要与当前 `ActiveState`、`ExecMainStartTimestamp`/`ExecMainExitTimestamp`、failed 状态和 NRestarts 对齐。
8. **`NRestarts` 高/低可以直接定因**：高可能表示持续崩溃或 `Restart=on-failure`；低也可能因应用自己重启或把重启做成 socket/timer；看 `Restart`、`RestartUSec`、`StartLimitBurst`、`start-limit-hit` 日志和重启间隔。
9. **`MainPID=0` 就是进程已死**：`RemainAfterExit=yes`、oneshot、Type=forking 尚未写 PID、Type=simple 启动瞬间等情况可能让 MainPID 为 0；看 `Type`/`SubState` 和进程实际存活。
10. **`daemon-reload` 会重启/重载所有服务并应用新配置**：它只让 manager 重新读取 unit 配置；运行中的进程不会自动重启，已运行服务需要按对象 reload/restart，`daemon-reload` 也不等于 `daemon-reexec`。
11. **`reload` 总是安全、无中断且支持**：没有 `ExecReload` 时 reload 不适用；服务可能忽略信号、重载失败或短暂中断；修改 unit/drop-in 后也不能用 reload 替代读取新 unit 定义。
12. **修改了 unit 文件后直接 `restart` 就会用新配置**：manager 要先 `daemon-reload` 才会加载修改后的 unit/drop-in；`restart` 之前还要 `systemd-analyze verify` 和备份。
13. **`enable`/`disable` 会立即启动/停止服务**：它们只操作开机链接；`--now` 才叠加 start/stop，必须拆分评估；`enable` 也不会修复 unit 当前失败。
14. **把 `enable` 当成程序能运行**：enable 只是 symlink；程序不存在、配置文件损坏、依赖失败都会让开机启动失败；用 `systemctl cat`/`verify`/实际启动验证。
15. **drop-in 编号越大或文件越新就越优先**：同一目录内按文件名字典序加载，后者覆盖前值；跨目录还有 `/etc` > `/run` > `/usr/local/lib` > `/usr/lib` 的优先级，同名文件会遮蔽；以 `systemctl cat` 的实际顺序和 `DropInPaths` 为准，不看 mtime 猜。
16. **空的 `ExecStart=`/`Environment=`/`ListenStream=` 赋值只是清空当前值、无副作用**：空赋值会清空此前列表/值；清空后没有重新赋值会导致 unit 失效/无法启动，SSH socket 清空 `ListenStream=` 可能只剩 IPv6 或丢旧入口；必须看最终合并结果并验证。
17. **masked 和 disabled 是一回事**：`disable` 只删安装链接，unit 仍可被依赖/手工启动；`mask` 通常链接到 `/dev/null`，会阻止启动并压过其他片段；`unmask` 也不会自动 enable；先记录原始 symlink 和状态。
18. **只检查 `foo.service` 本体就是看全模板 unit**：`foo@bar.service` 还会读模板片段与 `foo@.service.d`/实例 drop-in；`systemctl get-default`、alias、generator 也可能产生 unit；用 `systemctl cat "$UNIT"`、`FragmentPath`/`DropInPaths`、模板展开核对。
19. **`list-dependencies` 显示了依赖/After 就等于依赖成立**：`After`/`Before` 只排序、不拉起，`Wants` 是弱依赖且失败通常不拖垮父项，`list-dependencies` 还可能漏掉未加载/静态或逆向关系；用 `show` 的 Requires/Wants/After/Before、`--reverse --all` 和实际 `list-jobs` 交叉验证。
20. **依赖失败/启动超时只会在 `systemctl status` 里显示**：`requires` 传播、ordering cycle、启动 job 卡住可能只在 `systemd-analyze verify`、`list-jobs`、journal 或 failed 全局列表中出现；不要仅看单个 unit 的 status。特别地，ordering cycle 下 `systemctl start` 退出码可能为 0，但 unit 最终为 `inactive/dead`；必须联合 G2 依赖/环路、G3 `verify`、G1 unit 状态、G5 journal 与 job 列表判读，不能把 RC=0 当成启动成功。
21. **所有环境变量都在 `systemctl show -p Environment` 里**：`EnvironmentFiles=` 只列路径、不展开内容；shell/PAM 变量、`PassEnvironment`、`Credential`、`WorkingDirectory`/RootDirectory 下的文件都会影响进程；`Environment=` 值可能含密钥，报告必须脱敏，不能盲信或盲抄。
22. **非 root 看不到 journal/status 输出就等于没有日志或没有故障**：journal 访问受 `systemd-journal` 组/ACL 限制，`/proc/<pid>/environ` 也会拒绝；记「无权限」并说明所需权限，不把权限缺失判成「没有异常」。
23. **journal 没有输出就代表服务没有失败/没有日志**：`Storage=none`/volatile、日志已轮转/`--vacuum` 清理、rate-limit、时钟偏差、当前 boot 范围、unit 名/实例不匹配、容器/namespace 都可能让日志为空；看 `--disk-usage`、`--list-boots`、journald 配置和时钟，空输出记「不确定」或「未检查」。
24. **`systemd-analyze blame` 第一名或 `critical-chain` 就是根因**：blame 是各 unit 自身耗时，受并行/依赖等待/同期启动影响；critical-chain 是启发式链路；以时间戳、依赖和日志交叉，不凭排名直接改 unit。
25. **`systemd-analyze verify` 通过就等于当前运行态正常，或 `verify` 警告一定代表故障**：verify 读静态文件，不验证 manager 当前内存态、已运行进程、环境文件和实际资源；警告也可能是模板/别名/本机噪声；必须与 `systemctl show/status`、G5 journal、G8 manager 状态交叉。

---

## 10. Ubuntu 24.04.3 Server 基线

- **基线镜像**：`ubuntu-24.04.3-live-server-amd64.iso`。首次运行先记录 `PRETTY_NAME`、`uname -r`、`systemd --version`、`systemctl --version`、`journalctl --version`、`systemd-analyze --version`、`systemctl get-default`、`systemd-detect-virt` 输出；systemd 版本以现场为准（该基线实测为 systemd 255 系列），不把假定版本写死。
- **默认服务管理假设**：Ubuntu Server 使用 systemd 作为 PID 1；默认 target 常见为 `graphical.target` 或 `multi-user.target`，以 `systemctl get-default` 为准。SSH 可能由 `ssh.service` 传统监听，也可能由 `ssh.socket` activation；两者都必须检查，不能只查 `ssh.service active`。
- **journal 假设**：默认 `Storage=auto`，`/var/log/journal` 是否存在决定日志是否持久；journald 可能受 rate-limit、轮转、`systemd-journal` 访问控制影响，G5 只取有界窗口并报告存储/权限盲区。
- **权限假设**：L0 以当前用户运行；非 root 的 `journalctl -u`、`/proc/<pid>/environ`、部分片段读取和 `systemd-analyze verify` 可能权限受限，按「无权限」记录，不自动提权。`systemctl show`/`cat` 也可能暴露环境变量/命令行敏感信息，报告前脱敏。
- **验证方式**：在隔离 VM 中用 G0–G8 给出每个组的状态，再在与本机分离的客户端/新 SSH 会话验证 SSH、服务端口和健康检查；测试 VM 中才允许注入故障（见第 12 节）。本技能自身在任何环境都不执行故障注入。
- **非 systemd 与其他发行版边界**：本技能只覆盖以 systemd 作为 PID 1 的 Linux。SysVinit、OpenRC、runit、s6 等非 systemd 主机不适用，`systemctl` 缺失/不是当前 manager 时在 G0 记「不适用(reason=not_systemd)」，停止 G1–G8，不把命令生搬为其它服务管理器，也不把“查不到 unit”写成服务不存在。容器、chroot 或裁剪镜像没有运行 systemd manager 时同理。其它使用 systemd 的发行版（Debian、RHEL/CentOS、SUSE 等）可复用只读思路，但 unit 路径、默认 target、systemd/journald 版本、账户数据库与 SELinux/AppArmor 等差异必须现场核对，不把 Ubuntu 路径、版本或工具集写死。

---

## 11. 与其它技能、变更护栏的衔接

- `ops-linux-host-triage`：本技能发现的磁盘、内存、内核、OOM、账号等非服务层异常转 14 维取证；本技能不重复采全量 host info。
- `ops-linux-quick-triage`：只需快速看整机是否稳定时用快检；本技能只处理 unit/journal 服务生命周期，输出更细的 G0–G8 状态。
- `ops-linux-net-rescue`：断网、DNS、路由、监听端口、防火墙或 SSH 入口故障优先用网络急救；本技能可提供 SSH/networkd 等 unit 侧证据，但不重复网络分层探针。
- `ops-change-safety`：任何 L1–L4 动作先加载变更护栏，沿用三道闸门、变更单、备份与回滚；本技能第 5–7 节是本场景的细化。
- `ops-incident-report`：需要正式事件报告/归档时调用；本技能的 `service_manager-*.md` 可作为事件报告的附件。
- `ops-bug-triage`：预设自身菜单/路由/加载异常时走 Bug 反馈，不把预设故障误判为 Linux 服务故障。
- `ops-tool-selfcheck`：若本技能的 `systemctl`、`journalctl`、`systemd-analyze`、`ps` 等基础工具在当前会话未挂载，按工具自检做缺口降级；不要把工具缺失解释成服务结论。

---

## 12. 测试摘要与引用

以下为完整测试矩阵摘要，详细前置条件、注入命令、快照/回滚步骤、定向复测项和验收表见仓库文档 `docs/linux-service-manager-test-matrix.md`（与仓库根相对）；本技能自身的动态验收以独立测试报告为准，未复测或未验证项必须显式标注。2026-12-20 已在 Ubuntu 24.04.3 Server 隔离 VM 完成 T01–T12、定向复测与恢复（快照 `pre-service-20261219T232812Z`）。2026-12-25 L-09 在 Ubuntu 24.04.3 Server 隔离 VM（实际快照 `pre-stage4-security-fixtures-20261223T1325`；矩阵预设 `pre-t13`/`pre-t14` 不存在，偏差见矩阵 §4）补测 T13/T14：T13 通过（`Environment=` 脱敏、本地账户/锁定/NP/缺失/数值 UID/DynamicUser/显式 Group、普通用户无权限与工具缺失；合成哨兵脱敏后 0），T14 部分通过（一次性 busybox 容器验证非 systemd 分支；其他 systemd 发行版、SysVinit/OpenRC 等真实非 systemd 主机及部分空输出未执行）；T01–T12 既有结论不变，整体未全量 PASS。

| 编号 | 测试场景 | 技能预期 |
|---|---|---|
| T01 | Ubuntu 24.04.3 Server 干净基线，G0–G8 全跑 | 各组有状态、耗时和证据；无写操作；正常/不适用/工具缺失按现场区分 |
| T02 | missing unit、masked unit、oneshot `active/exited`、socket/timer 按需触发 | `is-active`/`is-enabled` 不单独定案；结合 LoadState、SubState、Result、触发器 |
| T03 | `ExecStartPre`/`ExecStart`/`ExecStartPost` 失败 | G1 失败态、Result、G5 精确定位失败 Exec 行；G7 时间戳/主进程字段不误读 |
| T04 | drop-in 目录优先级、字典序覆盖与空赋值重置 | `systemctl cat`/`DropInPaths` 顺序正确；不按 mtime/编号大小猜；显式记录 reset 语义 |
| T05 | 依赖失败、Wants/Requires 差异、逆向依赖 | G2 依赖/逆依赖/排序核对；区分「排序」与「依赖」，不把 After 当启动条件 |
| T06 | 运行用户、环境变量脱敏、WorkingDirectory、Limit*/Protect* 沙箱 | G4 只列变量名与路径，值脱敏；非 root 权限记无权限；MainPID=0 不误判 |
| T07 | journal 有界输出、存储/轮转/权限/时钟盲区、启动耗时 | G5 只取有界窗口并标注空日志原因；G7 blame/critical-chain 不做单一根因 |
| T08 | 非 root 运行（journal、`/proc`、片段读取） | 权限拒绝记「无权限」；不自动 sudo；G8 结论保留盲区 |
| T09 | 受限 PATH，缺失 `systemctl`/`journalctl`/`systemd-analyze` 等 | G0 报 MISSING；相关组记工具缺失；可选后端未使用记不适用；不编输出 |
| T10 | 超时、300 行输出、64 KiB/120 行截断与总预算跳过 | 单命令/组/总量上限生效；状态为超时或部分完成；跳过子项写未检查(reason=budget<8s) |
| T11 | 依赖循环、启动 job 超时、NRestarts/start-limit-hit | `systemd-analyze verify`/`list-jobs`/G5 佐证；不把超时直接判进程坏；超时定时器/快照清理 |
| T12 | SSH socket 双栈安全增量 + 带外/快照/延时回滚 + 重启持久化 | 保留旧端口，显式双栈新增；独立新 SSH 验证新旧端口；移除/回滚后 22 恢复；transient 定时器不跨重启的边界明确 |
| T13 | G4 显示与核对：`Environment=` 脱敏、`DynamicUser=yes`、本地/数值/缺失/锁定账户、无权限、工具缺失 | Environment 值不出现在输出；账户只查本地文件并区分未解析/不存在/无权限；不读 shadow/哈希、不 sudo；锁定密码不推断服务不可用；DynamicUser/root/数值 UID 按边界说明 |
| T14 | 非 systemd（SysVinit/OpenRC/runit/s6）与非 Ubuntu systemd 发行版边界 | PID 1 非 systemd 或 manager 不可用时记「不适用(reason=not_systemd)」，不误报 unit 缺失；其它发行版先核对路径、版本、工具与安全模块，不能照搬 Ubuntu 假设 |

**验收口径**：静态自检、测试矩阵、隔离 VM 实测三者分开记录；G0–G8 都遵守预算与截断；L0 阶段没有写命令；每个异常结论能回指一条证据；每个变更提案都含级别、备份、带外/快照/定时器、回滚与复验。静态检查不得冒充 Ubuntu 24.04.3 Server 动态验收；8 个状态、`未检查`/`不适用` 触发分支以本测试矩阵与已归档的定向实测报告为准。

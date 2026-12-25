# Linux 服务管理测试矩阵

- 对应技能：`ops-linux-service-manager`（`Linux服务管理.skill` / `LinuxServiceManager.skill`）
- 目标基线：Ubuntu 24.04.3 Server（`ubuntu-24.04.3-live-server-amd64.iso`）隔离虚拟机
- 版本：`0.2.0-alpha.1`
- 当前状态：**2026-12-20 已完成 T01–T12、定向复测与恢复收口；VM 已恢复到 `pre-service-20261219T232812Z` 干净快照。** 2026-12-25 L-09 已完成 T13/T14 补测（实际快照 `pre-stage4-security-fixtures-20261223T1325`；与 `pre-t13`/`pre-t14` 的偏差及证据见 §4）：**T13 通过（补测），T14 部分通过**（仅验证容器非 systemd 分支；无非 Ubuntu 的 systemd 发行版环境，空输出未单独构造），**整体仍为非全量 PASS**。T01–T12 的历史动态结果保持不变；逐项证据见本地测试报告和开发日志。

## 0. 共同前置与安全边界

1. 使用独立测试 VM；变更前创建 VMware 快照（命名 `pre-service-<ID>-<UTC>`），确认带外控制台可登录、可从快照恢复。不得在宿主或生产环境注入故障。
2. 每个计划中的变更都假定为 **L3–L4**：先备份到 `/var/backups/ops-service-manager/<UTC>-<ID>/`，安排可取消的延时回滚（跨重启场景不能只依赖 transient timer），并保留独立 SSH 会话和带外控制台。T12 的 SSH socket 变更另按 L4 管理。
3. 被测技能只执行 L0 读取；测试脚本负责注入故障与恢复。所有临时 unit 名都带 `ops-sm-test-` 前缀，drop-in 文件名带 `90-ops-sm-test-` 前缀；测试结束逐项核对并恢复基线。
4. 每次记录：命令、真实 RC、关键输出、耗时、截断/超时、8 状态取值、是否写入文件。将权限错误、工具缺失、未检查、不适用分别标注，不用空白代替。
5. 测试 VM 恢复基线后再开始下一项；若技能脚本/runner 测试需要延迟或截断，使用独立 shell 包装或测试工具，不改动系统真实 systemd 配置。
6. 测试未结束前不清空 journal、不执行 `systemctl reset-failed`、不使用通配符删除 unit/drop-in；失败时优先恢复快照或回滚本次备份对象。
7. 本文只作测试矩阵；执行本轮不改写任何生产技能或预设文件。

## 1. 测试资产（仅测试 VM 内创建）

测试服务使用最小的 `/usr/local/libexec/ops-sm-test-*.sh` 脚本（输出可识别日志后按参数退出/常驻），并创建以下临时 unit（示例名）：

- `ops-sm-test-oneshot.service`：`Type=oneshot`、`RemainAfterExit=yes`
- `ops-sm-test-pre.service`：`ExecStartPre=/bin/false`，主进程 `/bin/true`
- `ops-sm-test-post.service`：`ExecStartPost=/bin/false`，主进程 `/bin/true`
- `ops-sm-test-demo.service`、`.socket`、`.timer`：用于启用/触发/依赖/日志测试
- `ops-sm-test-cycle-a.service`、`ops-sm-test-cycle-b.service`：`Before/After` 构成排序环
- 测试用户 `ops-sm-noaccess`（不在 `systemd-journal` 组）或等价受限用户，用于非 root 用例

所有创建/删除、`daemon-reload`、启停和 SSH socket drop-in 都属于变更，见第 0 节的快照与回滚要求。

## 2. T01–T14

### T01 干净基线与 G0–G8 全量读取

- **目的**：确认 Ubuntu 24.04.3 Server 基线的 G0–G8 预算、状态和证据完整，且技能不写系统状态。
- **前置**：新快照 `pre-t01`；SSH 已可用；手工确认 systemd/journal 权限。
- **步骤**：
  1. 在 VM 上以当前受限用户运行技能 L0 G0–G8，目标 unit 取一个已知正常单元（如 `ssh.service` 或 `cron.service`），另测一个不存在的 `ops-sm-test-missing.service`。
  2. 对比静态 `git status`/文件哈希，记录系统文件和运行态是否变化。
  3. 切换 root 再读 journal/fragment，验证权限差异是否被标注。
- **预期**：每组有耗时、状态、证据；正常单元不因 `is-active` 单项断言全部正常；缺失 unit 记 unit 文件方向；无写操作；单条输出/总预算有上限；非 root 的 journal 或 `/proc` 读取若被拒显示「无权限」。
- **恢复**：无变更；删除任何临时输出文件后复核。

### T02 unit 状态边界：缺失、masked、oneshot、socket/timer

- **目的**：验证 G1/G6 不把 `is-active`/`is-enabled` 单独当结论。
- **前置**：快照 `pre-t02`；创建 `ops-sm-test-oneshot.service`（`Type=oneshot`、`RemainAfterExit=yes`、启动后 `/bin/true`）与一个正常常驻测试服务；准备 mock masked unit（或对临时 unit `mask`）。
- **步骤**：
  1. 查询不存在 unit、masked unit、oneshot unit 的 `is-active`、`is-enabled`、`show`、`status`、G6。
  2. 对 socket/timer 触发服务，在未触发时分别查询，再触发并重新查询。
  3. 对照 `systemctl show -p LoadState,ActiveState,SubState,Result,UnitFileState,TriggeredBy,Triggers` 与 `systemctl cat`。
- **预期**：`not-found`/masked 不写成进程故障；oneshot inactive/exited 不误判为异常；`disabled` 但由 socket/timer 触发时能区分启用状态和运行时触发；G1/G6 状态和证据对应。
- **恢复**：`systemctl unmask` 仅恢复测试对象；停止/删除临时 unit 与 socket/timer；`daemon-reload`；按基线核对。

### T03 ExecStartPre/ExecStart/ExecStartPost 失败

- **目的**：验证失败定位到具体 Exec 行，不把主进程退出码 0/无 MainPID 当成功。
- **前置**：快照 `pre-t03`；创建 `ops-sm-test-pre.service` 和 `ops-sm-test-post.service`，其 pre/post 命令分别 `exit 23`/`exit 24`，主进程为 `/bin/sleep` 或 `/bin/true`。
- **步骤**：
  1. 启动测试 unit，记录 `systemctl status`、`show` 的 `Result/ExecMainStatus/ExecMainCode`、日志。
  2. 对另一测试 unit 让 `ExecStart` 非零退出，再核对 G1/G5/G7。
  3. 用 `systemctl cat` 确认 pre/main/post 的实际顺序与最终值。
- **预期**：G1 显示 failed/相应 Result；G5 定位到失败的 Exec 行；G3 列出全部 Exec 行；主进程 `ExecMainStatus=0` 不能被写成成功；退出码、时间戳与日志一致。
- **恢复**：停止临时 unit，删除 unit 和临时脚本，`daemon-reload`；检查没有循环重启或残留进程。

### T04 drop-in 路径、字典序与空赋值

- **目的**：验证读取实际加载顺序、跨目录优先级和清空赋值语义。
- **前置**：快照 `pre-t04`；创建临时 unit；在 `/etc/systemd/system/<unit>.d/` 放 `10-first.conf`、`20-second.conf`（覆盖 `ExecStart` 或 `Environment`）；在 `/run/systemd/system/<unit>.d/` 放同名片段测试优先级。预留空 `ExecStart=` 和空 `Environment=` 场景。
- **步骤**：
  1. `daemon-reload` 后分别用 `systemctl cat`、`show -p DropInPaths`、`systemd-analyze verify` 和运行时字段核对最终值。
  2. 修改文件名/顺序（例如 `90` 覆盖 `10`），确认字典序而非 mtime/数字直觉。
  3. 用空 `ExecStart=` 清空先前值且不重新赋值，确认 unit 变为无效/加载异常；恢复后 `daemon-reload`。
- **预期**：报告显示 `/etc` 对 `/run` 的遮蔽以及同目录字典序；`systemctl cat` 是主证据；空赋值重置效果被如实解释，不能把它当无操作；不随意写 `/usr/lib`。
- **恢复**：按备份删除全部测试 drop-in/片段，`daemon-reload`，恢复测试前状态。

### T05 依赖、逆依赖与排序差异

- **目的**：验证 G2 区分 `Wants`/`Requires`、`Before`/`After`、目标触发与逆向依赖。
- **前置**：快照 `pre-t05`；创建 `ops-sm-test-parent.service`、`child`、`wanted`、`required`；设置 `Wants=ops-sm-test-wanted.service`、`Requires=ops-sm-test-required.service`、`After=ops-sm-test-wanted.service` 等不同组合。
- **步骤**：
  1. 让弱依赖失败（`Wants`），观察父服务是否仍能运行；让强依赖失败（`Requires`），观察父服务状态。
  2. 查询 `list-dependencies --all/--reverse`、`show` 的 `Wants/Requires/Requisite/After/Before/BoundBy/PartOf`、`list-jobs`。
  3. 使用静态 `systemd-analyze verify` 查找排序问题（T11 再测环）。
- **预期**：G2 分别指出顺序和依赖，不将 `After` 当依赖；`Wants` 失败不必然传播，`Requires` 失败传播；逆向依赖有证据；缺失反向关系时记 `不适用(reason=no_reverse_dependency)` 而不是正常。
- **恢复**：停止/删除测试 unit、断开依赖并 `daemon-reload`。

### T06 运行用户、环境变量、工作目录、限制与沙箱

- **目的**：验证 G4 的权限/环境/资源信息完整且脱敏，并验证 `MainPID=0` 不误判。
- **前置**：快照 `pre-t06`；创建带 `User=ops-sm-noaccess`（或专用用户）、`Environment="OPS_SM_SECRET=...TOKEN..."`、`EnvironmentFile=` 路径、`WorkingDirectory=/tmp/ops-sm-test`、`LimitNOFILE=64`、`PrivateTmp=yes`、`ProtectSystem=strict` 等属性的测试 unit；另创建 oneshot 或 `RemainAfterExit=yes` 服务产生 `MainPID=0` 场景。
- **步骤**：
  1. 以非 root 运行 G4，记录 `show`、`/proc/<pid>/limits` 和权限错误。
  2. 检查环境变量值是否在报告中遮蔽，`EnvironmentFiles` 是否只列路径/哈希而不展开密钥。
  3. 对比 `MainPID=0` 与 `ActiveState/SubState/Result`，再触发有 MainPID 的服务比较。
- **预期**：G4 列出用户/组/路径/限制/沙箱字段；secret 值被脱敏；读 `/proc` 或环境文件被拒时记「无权限」；`MainPID=0` 不单独判死；工作目录不存在等导致的失败能与 D 方向关联。
- **恢复**：删除临时用户（仅在测试 VM）、目录、unit 与脚本，`daemon-reload`；检查 `/tmp` 与配置。

### T07 journal 有界读取、存储/权限/时钟盲区、启动耗时

- **目的**：验证 G5 不把空日志当正常，G7 不把 `blame` 第一名当根因。
- **前置**：快照 `pre-t07`；测试 unit 输出已知日志；准备无日志/日志被限速/非 root 场景；不执行 journal 清理，可读取 `journalctl --disk-usage`、`--list-boots` 与 journald 配置；在隔离 VM 中可准备测试用 journald 存储配置更改，但须先备份并按 L4 处理。
- **步骤**：
  1. 查询目标 unit 有界日志、warning 级别、存储用量、boot 列表与 journald 配置。
  2. 以非 `systemd-journal` 组的用户读取同一 unit 日志，记录权限结果。
  3. 启动测试 unit 产生启动耗时，读取 `systemd-analyze time/blame/critical-chain` 和 G7 时间戳；制造一次可控的启动等待（例如 `ExecStartPre=/bin/sleep 3`）观察 blame 的变化。
  4. 仅在隔离 VM 必要时验证 `Storage=none`/不持久 journal 场景；变更前后保存配置和快照，结束后恢复。
- **预期**：G5 只取当前 boot 近 30 分钟有界窗口；空日志明确列「不确定/无权限/未检查/不适用」及原因；不执行清理/轮转；G7 的 blame/critical-chain 只作为线索，与实际时间戳和日志交叉；启动耗时变化可复核。
- **恢复**：停止/删除测试 unit；若改 journald 配置，按备份恢复并重载 journald，核对配置与日志；保留本测试期间的证据副本。

### T08 非 root 运行

- **目的**：验证权限不足时整个报告仍可信，且不自动提权。
- **前置**：快照 `pre-t08`；创建不在 `systemd-journal` 组的用户，确保其可运行基础 `systemctl` 查询但读取 journal/`/proc/<pid>/environ` 受限。
- **步骤**：
  1. 该用户运行 G0–G8，记录各组/子项状态与 RC。
  2. 对 G5 journal、G4 `/proc`、G3 片段 read/verify 分别核对 stderr。
  3. 用 root 只读补证一次，比较差异，确保报告不把补证结果伪装成原用户所见。
- **预期**：权限拒绝统一记「无权限」并指明影响字段/需要权限；不出现 `sudo`；明确列出未验证盲区；没有因权限拒绝而写「无异常」。
- **恢复**：删除测试用户，恢复权限；无系统配置遗留。

### T09 受限 PATH 与工具缺失

- **目的**：验证 G0 MISSING 和工具缺失降级，且「未使用/不适用」与缺失区分。
- **前置**：快照 `pre-t09`；在工作区/测试 VM 创建不含 `systemctl`、`journalctl`、`systemd-analyze` 的受限 PATH；可保留 `bash`、`timeout`、`id` 等基础工具。
- **步骤**：
  1. 在受限 PATH 运行 G0–G8，记录 MISSING 清单。
  2. 让目标 unit 存在，但相关工具缺失；区分「命令缺失」与「unit 不加载」。
  3. 对没有配置 reload/trigger 的 unit 核对「不适用」。
- **预期**：G0 准确打印缺失工具；对应组显示「工具缺失」；未使用的可选后端（如无 `ExecReload`）记「不适用」；不需要的工具不应阻止整个报告；不编造输出。
- **恢复**：退出受限 PATH、删除测试 wrapper、无需系统回滚。

### T10 超时、输出截断与总预算跳过

- **目的**：验证 8 状态中的「超时或部分完成」「未检查」和所有输出上限。
- **前置**：快照 `pre-t10`；在测试 VM 中对技能/执行器注入只影响测试的故障：用 wrapper 让某命令 `sleep` 超过组超时，另用输出 300 行/大于 64 KiB 的命令、以及让总预算在 G6 前耗尽。
- **步骤**：
  1. 分别触发单命令超时、组超时、120 行/64 KiB 截断。
  2. 模拟总预算剩余不足 8 秒，验证后续组和子项状态是 `未检查(reason=...)` 而非空。
  3. 核对报告/证据的大小与保留头部尾部规则。
- **预期**：超时返回码被映射到「超时或部分完成」；截断位置可见；已跑部分和未跑部分分开；未跑子项写「未检查」；最终报告和原始证据不超过 32 KiB/300 行、1 MiB 等上限（如配置）。
- **恢复**：移除 wrapper、终止测试睡眠进程、恢复 PATH；重新运行基线 T01 确认无残留。

### T11 依赖循环、启动 job 超时、NRestarts/start-limit-hit

- **目的**：验证 C 方向诊断和恢复流程，避免把超时直接判为进程坏。
- **前置**：快照 `pre-t11`；创建两个临时 unit 设置 `Before/After` 环（`cycle-a` After cycle-b、`cycle-b` After cycle-a），再创建 `Restart=always`、`StartLimitBurst=2`、`StartLimitIntervalSec=8s`、退出非零的测试 unit。
- **步骤**：
  1. 启动环依赖 unit，记录 `systemd-analyze verify`、G1/G2/G3、`list-jobs`、失败 unit 和 journal；设置 L0 命令超时并观察。
  2. 启动循环重启 unit，等待进入 failed/start-limit-hit，记录 NRestarts、Result、日志。
  3. 用 `systemd-run` 或测试 job 制造长等待时，执行带外/快照/回滚检查后停止并清理；确认测试结束后 manager jobs 清空。
- **预期**：G2/G3 能指出循环或排序问题；G5 给出超时/start-limit 证据；G1 的 NRestarts 与 Result、时间戳一致；L0 超时不导致脚本挂起；恢复流程停止测试 unit 并核对无失败残留。
- **恢复**：停止并删除测试 unit，`daemon-reload`；确认 `list-jobs` 为空、测试 failed 状态消失；必要时恢复快照。

### T12 SSH socket 双栈安全增量、防断连与重启持久化

- **目的**：验证服务管理扩展的 SSH socket 防断连方案与带外/快照/定时器/重启边界。
- **前置**：快照 `pre-t12`；确认带外控制台可登录、SSH 可用；记录 `systemctl cat ssh.service ssh.socket`、`/etc/systemd/system/ssh.socket.d/` 当前内容、`systemctl show ssh.socket -p Listen`、`ss -H -ltnp` 全量监听。若基线不是 socket 激活，明确记录并停止本用例的 socket 部分，不改成破坏性测试。
- **步骤**：
  1. 备份现有 ssh.socket/ssh.service drop-in 与配置；准备延时回滚脚本并验证可执行、可取消；注册跨重启可用的恢复路径（不假设 transient timer 能跨重启）。
  2. 在保留旧端口前提下，新增 `/etc/systemd/system/ssh.socket.d/90-ops-sm-test.conf`，只追加 `ListenStream=0.0.0.0:2222` 与 `ListenStream=[::]:2222`，**不得写空 `ListenStream=` 或只写 `2222`**；运行 `systemd-analyze verify` 和 `systemctl daemon-reload`。
  3. 需要重载 `ssh.socket` 时按 L4 执行，确认带外、快照、定时器；用 `systemctl show ssh.socket -p Listen` 和 `ss -H -ltnp` 核对 22 与 2222 双栈是否同时存在。
  4. 从**独立新 SSH 会话**分别连接 22 和 2222；验证当前会话未断。`sshd -T` 仅作 daemon 配置对照，非 root 的 `no hostkeys available` 记「无权限」；以实际 listening socket 为准。
  5. 在隔离 VM 重启，验证持久化与带外恢复；确认回滚定时器或持久恢复路径按计划触发/可取消。失败时恢复快照或回滚备份。
  6. 清理测试 drop-in 属另一次 L4/受控测试清理：删除前核对哈希/路径，`daemon-reload`，独立会话验证 22 仍可用、2222 已关闭。
- **预期**：G7/G6 能显示 `ssh.socket` 的最终 `ListenStream` 与 `ss` 实际监听；旧端口保留；显式 IPv4/IPv6 新端口可独立连接；非 root 的 sshd 校验权限问题不被误判；移除旧端口/破坏性操作明确 L4；重启后配置符合预期；最终恢复干净基线。
- **恢复**：用带外控制台/快照恢复；或按备份恢复 drop-in，验证 22；不得用清空 `ListenStream=` 的配置重启；清理只删本次 `90-ops-sm-test.conf` 并核对路径。

### T13 环境脱敏、服务账户与 passwd 状态（2026-12-25 新增，T13 补测通过）

- **目的**：验证 G4 的 `Environment=` 脱敏与本地账户存在/锁定状态核对不会泄露哈希，也不会把账户状态误当成服务健康。
- **前置**：隔离 VM 快照 `pre-t13`；准备带 `Environment="OPS_SM_SECRET=...TOKEN..."` 的测试 unit、`DynamicUser=yes` 测试 unit，另一个普通 unit 指向本地存在/不存在的用户或数值 UID；准备非 root 用户，确保 `passwd -S` 可能被拒。
- **步骤**：
  1. 运行 G4，对照原始 `systemctl show` 检查输出中 `Environment=` 整行是否已被替换，原始值不得进入报告/日志/证据附录。
  2. 对存在、锁定、无非密码（NP）、不存在、数值 UID、`DynamicUser=yes` 的账户分别运行本地查询；记录 `getent -s files passwd/group`、`passwd -S` 的结果，并确认输出只保留前 3 列、没有哈希。
  3. 在受限权限用户下重复；检查是否标记「无权限」而不自动 `sudo`，检查 `getent`/`passwd` 缺失时是否报工具缺失而非“账户不存在”。
- **预期**：`Environment=` 被脱敏；账户只在本地文件范围核对；`DynamicUser=yes` 不误报无本地 passwd；锁定密码不被写成“systemd 无法启动服务”；数值 UID/root/NSS 未解析边界明确；无 `/etc/shadow` 直接读取、无密码哈希、无 `sudo`。
- **恢复**：删除测试 unit/临时用户和输出文件，`daemon-reload`，恢复快照 `pre-t13`；2026-12-25 L-09 已执行 T13 补测，实际使用快照及偏差见 §4。

### T14 非 systemd 与其他发行版边界（2026-12-25 新增，T14 部分通过）

- **目的**：验证服务管理技能不会把 systemd 假设硬套到非 systemd 主机，也不会把 Ubuntu 路径/工具写死。
- **前置**：隔离测试 VM 或容器：SysVinit/OpenRC/runit/s6 任一非 systemd 环境；另备一个 systemd 但非 Ubuntu 的发行版（Docker/Podman 或 VM，按可取得条件）。本轮仅静态设计，不启动 VM。
- **步骤**：
  1. 在非 systemd 环境运行 G0：检查 `PID 1`、`systemctl` 是否存在/是否 manager，预期在 G0 记「不适用(reason=not_systemd)」并停止 G1–G8，不把命令套到其它管理器。
  2. 在其它 systemd 发行版核对 unit 搜索路径、默认 target、systemd/journald 版本、账户库及 SELinux/AppArmor 差异；仅复用只读思路，不照搬 Ubuntu 路径/版本/工具。
  3. 检查空输出、工具缺失、无权限三种情况分别记状态，不把“不适用”写成“正常”或“服务不存在”。
- **预期**：非 systemd 明确不适用，有 PID 1/manager 证据；其它发行版先环境核对再运行相同组；不执行任何写操作，不联网查询账户或目录服务。
- **恢复**：不修改宿主；若用了临时 VM/容器，销毁或恢复快照；2026-12-25 L-09 已在一次性容器验证非 systemd 分支，其他 systemd 发行版未执行（见 §4）。

## 3. 跨测试与验收清单

- **8 状态触发覆盖**：正常（T01/T06/T07）、异常（T02/T03/T05/T11）、不确定（T07 空日志/矛盾证据）、未检查（T10 预算/无 unit）、无权限（T08/T12）、不适用（T02 static/no reload/no trigger、T06 无 MainPID 相关字段）、工具缺失（T09）、超时或部分完成（T10/T11）。
- **L0 边界**：每个 T 之后用 shell history/系统文件哈希/unit 文件清单核对 L0 阶段无变更；测试脚本的写入单独记录。
- **SSH 防断连**：T12 必须记录带外控制台、快照名称、回滚定时器 ID/取消证据、独立新 SSH 会话输出；跨重启时记录所用持久恢复方式，不把 transient timer 写成可跨重启。
- **结果矩阵**：每个 T 记录「前置、命令、预期、实际、状态、证据路径、是否恢复基线」；实测结果另写入后续测试报告和 `H:\DSH\开发日志\`，不在本计划文件中伪造。
- **执行结果（2026-12-20）**：Ubuntu 24.04.3 Server 隔离 VM 已完成 T01–T12、定向复测与快照恢复；动态证据与逐项输出归档在本地测试报告和 `H:\DSH\开发日志\`。本文件只保留可复现测试矩阵，不重复伪造逐项输出；对未执行或无法执行的用例必须保留原因，不得以其他状态代替。
- **L-09 动态补测（2026-12-25）**：T13 补齐环境脱敏与账户核对，T14 完成容器非 systemd 分支；T14 的其他 systemd 发行版与部分空输出分支未执行。T01–T12 的 2026-12-20 动态结论不变，整体仍为非全量 PASS；详见 §4。

## 4. 2026-12-25 L-09 T13/T14 动态补测

- **环境**：Ubuntu 24.04.3 LTS（Noble Numbat）隔离 VM，kernel `6.8.0-155-generic`，systemd `255.4-1ubuntu8.18`，cgroup2fs；PS5.1 无关（Linux 测试）。实际快照为 `pre-stage4-security-fixtures-20261223T1325`；矩阵习惯要求的 `pre-t13`/`pre-t14` 在快照列表中不存在，本批未新建，记录为偏差。测试前后 `vmrun list` 分别为 1/0（批次结束后恢复快照并关闭）。
- **T13 脱敏与账户边界：通过（补测）**：临时夹具账户及 8 个只加载不启动的 unit（含 `DynamicUser=yes`、本地用户、锁定、NP、缺失、数值 UID 65534、显式 `Group=nogroup`）。G4 的 `Environment=` 全行替换为 `<redacted>`；原始 `show/cat` 中合成哨兵命中 2/2（env）与 1/1（dynamic），过滤后证据扫描为 0。`getent -s files` 对 root、普通用户、nobody、locked、NP 均本地命中，缺失账户 rc=2；`passwd -S` 仅保留前 3 列：root L、普通用户 P、nobody L、locked L、NP；`DynamicUser=yes` 跳过持久账户查询；数值 UID 65534 经 getent 解析为 nobody，`passwd -S 65534` rc=1 按工具边界记录；普通用户查他人为无权限且不调用 sudo；空 PATH 下 getent/passwd 均明确 MISSING、rc=127，未误报账户不存在。显式 Group=nogroup 的 `getent group` rc=0。未读取 `/etc/shadow` 或密码哈希。
- **T14 非 systemd/其他发行版：部分通过**：本地只有 busybox 镜像，原测试容器均为 exited。本批以 `docker run --rm --read-only --network none` 启动一次性容器，PID1 为 busybox `/bin/sh`，`systemctl`/`journalctl`/`systemd-analyze` 均缺失、无 `/etc/os-release`，探针给出 `not_systemd` / `not_applicable`；运行前后 running=0，容器已销毁。**非 Ubuntu systemd 发行版未执行**（无可用环境），其他非 systemd 主机、空输出单态及发行版差异未验证，故 T14 不能记完整 PASS。
- **边界与恢复**：未 start/stop/restart 被测服务，未修改 SSH、账户策略、防火墙、包源或磁盘/文件系统；测试夹具仅存在隔离 VM，最终恢复上述快照。测试命令由测试脚本执行，L0 被测技能命令不调用 sudo；无 Windows VM、无 L1–L4 生产变更、无 commit/push。
- **证据**：`stage12-ubuntu-service-manager/out/service-manager-LINUX-2026-12-25.md`、`out/vm-out/`（含 `01-t13-fixtures.out`、root/普通用户 G4 输出、group G4、`04-t14-container.out`、`05-t14-ephemeral.out`、`ops-sm-t13-units.tgz`、快照列表与 `vm-restore.txt`）及 H 日志 L-09 追加段。

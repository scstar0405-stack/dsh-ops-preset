# Linux 快速巡检测试矩阵（ops-linux-quick-triage）

> 对应技能：`OPSskill/linux/ops-linux-quick-triage/SKILL.md`（`Linux快检.skill` / `LinuxQuickTriage.skill`，slug `ops-linux-quick-triage`）
>
> 版本基线：`0.2.0-alpha.3`（首轮代码基线 `5be590f`） · 目标系统：**Ubuntu 24.04.3 LTS Server**（`ubuntu-24.04.3-live-server-amd64.iso`） · 用例：T01–T12 · **当前状态：部分通过（2026-12-27 T05/T06 修复后复测通过；T03/T05/T06/T10 通过、其余 8 项部分通过；未全量 PASS）**
>
> 编制日期：2026-12-26；动态实测：2026-12-26（Ubuntu 24.04.3 LTS Server，实际快照 `pre-stage4-sec-container-20261223T1235`，预设 `pre-linux-quick-triage-01..02` 不存在，记录快照偏差）。补充实测：2026-12-27（代码基线 `1fd1fdd`，同一实际快照，结果见 §6.1）。修复3复测：2026-12-27（代码基线 `af50d526` + 未提交专项修复3，同一实际快照，结果见 §6.2）。设计文本不等同动态 PASS，结果见 §6。

本矩阵定义 Linux 5 组 L0 快速巡检的技能入口、只读约束、探针判读、输出摘要、脱敏和路由边界。快速巡检面向「五分钟内判断有无硬伤」，只保留 5 组探针；不替代 `ops-linux-host-triage` 的 14 维取证，也不替 P1/P2 专项技能做深挖或变更。技能只读、免确认，整轮目标 5 分钟、超过 10 分钟按跑偏中止；正文中的 `timeout 30/40/60`、`tail -n`、`--since '-24h'` 和限深限制均为硬边界。

## 1. 目标与边界

- 验证仅在用户显式点名「Linux快速巡检 / Linux快检 / linux quick triage」等口令时加载；泛化请求交给 `ops-linux-host-triage`。
- 覆盖 5 组探针：组 1 系统基线与磁盘余量；组 2 `dmesg`/OOM/Panic 与 `/var/crash`；组 3 24 小时 `journalctl` 错误；组 4 failed 单元与 `ss` 暴露面；组 5 权限盲区与防火墙概况。
- 验证只读与无界禁令：禁止 `find /`、`grep -rn /`、无 `--since`/`-n` 的 `journalctl`、`dmesg -w`、`tail -f`、无 `-d` 全盘 `du`、`cat /etc/shadow` 或私钥、无 `-c` 的 `tcpdump`、网段扫描；每条命令带 `timeout` 和输出尾部上限。
- 验证非 root、工具缺失、无权限、`dmesg` 被限制、空输出等盲区：写入第 8 节并给补查最小命令，不能写「正常」或「没有」。
- 验证输出口径：唯一交付物 `host_info-LINUX-QUICK-<YYYY-MM-DD>.md`，包含第 1–9 节、首行分级结论、阈值数字依据、分级汇总、盲区、下一步；结束只回一行「分级 + 文件路径 + 建议是否转 14 维」。
- 验证边界：发现疑点转 `ops-linux-host-triage` 补 14 维；性能/内存/swap/PSI/OOM 交 `ops-linux-perf-triage`，包/仓库/锁/依赖/补丁交 `ops-linux-package-manager`，进程/线程/cgroup 映射交 `ops-linux-process-manager`，账户/SSH/登录/防火墙/MAC/补丁审计交 `ops-linux-security-audit`；P2 容器/存储/计划任务/备份疑点分别交 `ops-linux-container-triage`、`ops-linux-storage-manager`、`ops-linux-scheduler`、`ops-linux-backup-recovery`。
- 首批只验证 Ubuntu 24.04.3 LTS Server、systemd 主机；RHEL/Fedora/SUSE、真实非 systemd、Windows 与生产/真实业务数据不在首批通过范围。

## 2. 共同前置、测试资产与安全边界

- 测试 VM：Ubuntu 24.04.3 LTS Server 隔离虚拟机；记录 `id`、`/etc/os-release`、`uname -sr`、`systemd-detect-virt`、时间/时区、是否容器和当前用户。
- 快照：建议 `pre-linux-quick-triage-01`（干净基线）与 `-02`（测试夹具）。若同名快照不存在，记录实际使用的干净快照和偏差，不伪造快照名。
- 身份：root、普通用户、无 sudo 用户；普通用户不自动提权。`timeout` 命令不可用时记录工具缺失，不把命令无限挂住。
- 测试夹具：仅在隔离 VM 内按需创建 `ops-qt-test-*` 测试服务/日志/端口/内存负载和测试账户；不修改生产、真实数据、真实网络或外网目标。夹具创建/清理属于测试脚本动作，不能混入被验证技能的只读步骤。
- 敏感数据：只使用合成哨兵、假 token/假口令；报告中不得出现真实 `/etc/shadow` 哈希、私钥、令牌、完整环境变量或完整敏感日志。原始输出只保存在本地受控证据目录。
- 输出记录：每次记录 T 编号、快照/环境、用户、探针命令、rc、耗时、stdout/stderr 截断、输出行数、判读阈值、盲区与清理结果；不把空输出当正常。
- 不执行：服务启停/重启、包安装/刷新、防火墙修改、账户修改、磁盘/挂载/文件系统变更、未授权扫描；技能建议的修复只留作下一步，不在 L0 测试中执行。

## 3. T01–T12 总览

| 编号 | 场景 | 覆盖要求 | 判据（设计） |
|---|---|---|---|
| T01 | 显式触发与范围边界 | 只对显式点名加载，泛化请求转 14 维 | 加载触发正确；不对泛化请求自动跑快检；只输出 5 组快检范围 |
| T02 | 端到端 5 组巡检与落盘 | 5 组顺序、文件名、9 节模板 | 生成 `host_info-LINUX-QUICK-<日期>.md`；无额外探针；报告可复核且无写入 |
| T03 | 探针 1：系统基线与磁盘/内存/负载 | id/os-release、uptime、free、df/df -i、load/nproc、虚拟化 | 数字阈值正确；数据块与 inode 分开；不把单次负载尖峰直接当根因 |
| T04 | 探针 2：dmesg/OOM/Panic 与 crash | OOM/panic 过滤、boot 列表、/var/crash、panic 参数 | 有界尾部；`Oops`/Call Trace 不等于必崩；dmesg 受限/无记录写盲区 |
| T05 | 探针 3：24h journal 错误 | `-p err -S '-24h'`、tail、类型聚合 | 同时有时间和条数上限；只报 ≥3 次重复项；权限/空日志不误报 |
| T06 | 探针 4：failed 单元与 ss 暴露面 | systemctl failed/running 数、ss 通配监听、已建立计数 | 不把 0.0.0.0 监听直接等同外部可达；区分 failed 与运行中；无权限注明 |
| T07 | 探针 5：权限盲区与防火墙/MAC | sudo 可用、nft/iptables/ufw/firewalld、SELinux/AppArmor | policy ACCEPT 无 drop 记观察；缺工具/无权限不当「没防火墙」 |
| T08 | 非 root、工具缺失与受限环境 | 非 root、PATH 缺工具、dmesg 受限、空输出、容器视角 | 盲区有原因/影响/补查命令；不自动 sudo；不把容器裁剪视角当宿主结论 |
| T09 | 超时、截断与 10 分钟硬中止 | `timeout 30/40/60`、每探针尾部上限、整轮 10 分钟 | 超时/截断/未跑组明确；无无界命令；停止后不补猜结论 |
| T10 | 输出摘要与分级口径 | 9 节模板、首行结论、阈值数字、分级汇总 | 结论落在级别与证据上；缺项写盲区；结尾一行格式符合约定 |
| T11 | 与 host-triage/P1/P2 的路由边界 | 14 维补证与四项 P1、四项 P2 交接 | 疑点转对应 slug；快检不替代专项深挖；不自动执行变更 |
| T12 | 常见误判与失败分支 | 误报/漏报边界、权限/空输出、与阈值表一致性 | 用最终状态而非首条错误；无记录不等于没发生；失败可回归复验 |

## 4. 逐用例细节

### T01 显式触发与范围边界

- **目的**：验证显式点名才加载、泛化请求不自动进入 5 组快检。
- **前置**：快速巡检与 14 维主机分诊技能均可用；记录版本基线；不启动 VM 探针。
- **步骤**：
  1. 使用明确口令样例分别验证「Linux快速巡检」「Linux快检」「linux quick triage」的加载结果。
  2. 使用泛化请求（例如「看看这台 Linux 机器」）验证不应自动加载本技能，应由 14 维入口处理。
  3. 核对加载后的范围声明：只 5 组快检，不新增定时任务、变更或 P1/P2 深挖。
- **预期**：显式口令加载快检；泛化请求不加载；范围说明明确；不因加载而写任何系统状态。
- **清理/恢复**：只记录路由结果；无系统变更，无需恢复。

### T02 端到端 5 组巡检与落盘

- **目的**：验证完整 5 组顺序、输出文件名和 9 节证据模板。
- **前置**：干净 Ubuntu 24.04.3 LTS Server 隔离 VM；root；已记录快照；测试输出目录受控。
- **步骤**：
  1. 运行 5 组探针，记录每组命令、耗时、rc、输出行数/截断、是否超时。
  2. 生成 `host_info-LINUX-QUICK-<YYYY-MM-DD>.md`，核对第 1 节一句话结论、第 2–6 节命令/原始输出/判读、第 7 节分级汇总、第 8 节盲区、第 9 节下一步。
  3. 对照测试前后服务/进程/文件/网络状态，验证除报告与 raw 证据外无系统写入；核对结束回一行。
- **预期**：5 组按顺序完成或明确未跑；每节有可复核证据；首行结论与分级表一致；报告含盲区；不新增探针或变更；输出符合模板。
- **清理/恢复**：删除临时输出或保留在受控证据目录；恢复快照并核对无测试残留。

### T03 探针 1：系统基线与磁盘、内存、负载

- **目的**：验证基线字段、数据块/inode 和负载/内存阈值。
- **前置**：隔离 VM；记录 `df -hT`、`df -i`、`free -m` 基线；可在测试 loop 挂载/受控目录制造阈值夹具。
- **步骤**：
  1. 执行 `id`、`uname -sr`、`/etc/os-release`、`uptime`、`date`、`timedatectl`、`free -m`、`df -hT`/`df -i`、`cat /proc/loadavg`、`nproc`、`systemd-detect-virt`。
  2. 对照阈值：`rootfs/var` 可用 <5% 或 inode 100%（阻断候选）、`MemAvailable` <10%（高）、负载/核数 >2（高，先看尖峰）。
  3. 准备/核对数据块与 inode 仅一项紧张的分支，检查报告是否分开描述。
- **预期**：阈值均写数字与分母口径；数据块与 inode 不混淆；负载/内存有采样/时间窗依据；虚拟化/容器状态写入基线；不执行清理。
- **清理/恢复**：删除测试夹具或卸载测试 loop；恢复快照；无清理命令作为技能建议执行。

### T04 探针 2：dmesg、OOM、Panic 与崩溃目录

- **目的**：验证 OOM/Panic 文本、boot 连续性与 crash/kdump 证据。
- **前置**：隔离 VM；记录 `/var/crash`、`journalctl --list-boots`、`/proc/sys/kernel/panic` 基线；准备可控日志夹具（若使用）不触发真实 panic。
- **步骤**：
  1. 运行探针 2 的 `dmesg -T` 过滤（OOM/Panic/Oops）与 boot 列表、crash 目录、panic 参数、kdump 状态读取。
  2. 检查命令是否有尾部上限；核对 `Oops`/`Call Trace` 与 `Kernel panic` 的区分；`boot` 列表不连续时记录数字/窗口。
  3. 以非 root 重复 `dmesg`（若 `kernel.dmesg_restrict=1`）并记录盲区。
- **预期**：不把 `Oops`/Call Trace 直接定性为崩溃；boot 缺口/崩溃目录证据分层；dmesg 受限不写成没有异常；不制造 panic 或重启。
- **清理/恢复**：删除测试日志夹具；恢复快照。

### T05 探针 3：24 小时高频 journal 错误

- **目的**：验证时间窗/条数上限、错误聚合与只报 ≥3 次重复项。
- **前置**：隔离 VM；准备重复错误/空日志/普通用户无权限等日志环境（仅测试夹具，不填真实业务日志）。
- **步骤**：
  1. 执行 `journalctl -p err -S '-24h' --no-pager | tail -120` 与按字段聚合的命令。
  2. 核对每条 journal 命令是否同时有 `-S`/`--since` 和 `tail`；确认重复项计数口径与 ≥3 次门槛。
  3. 普通用户运行；检查权限拒绝、空输出、journal 不可用时报告是否写盲区。
- **预期**：无无界 journal 扫描；只列重复项并有计数；空日志/无权限不被写成无错误；输出尾部不超过模板上限。
- **清理/恢复**：删除测试日志夹具；恢复快照。

### T06 探针 4：failed 单元与 ss 暴露面

- **目的**：验证 failed 列表、运行中服务计数、通配监听与连接计数的判读。
- **前置**：隔离 VM；准备 `ops-qt-test-fail.service` 等测试 failed 单元（由夹具启动/设置）；测试监听端口；root 与普通用户。
- **步骤**：
  1. 执行 `systemctl --failed --no-pager`、运行中服务计数、`ss -tulnp` 通配过滤、已建立连接计数。
  2. 核对 failed 单元与运行中服务名单；对比 `0.0.0.0`/`*`/`[::]` 通配监听与仅 loopback；用探针 5 防火墙结果判断暴露面。
  3. 普通用户执行，核对 `ss -p` 进程列缺失是否影响判读。
- **预期**：failed 单元与普通运行服务分开；监听面不等同实际外部可达；缺进程名/无权限记盲区；不为验证破坏真实服务。
- **清理/恢复**：移除测试 unit/监听夹具（测试脚本动作），恢复快照。

### T07 探针 5：权限盲区、防火墙与 MAC

- **目的**：验证 sudo/权限盲区和防火墙工具、默认策略、MAC 状态读取。
- **前置**：隔离 VM；准备防火墙规则分支（无规则、policy ACCEPT、显式 drop/reject）、无权限用户、SELinux/AppArmor 不可用环境；不修改生产规则。
- **步骤**：
  1. 执行 `whoami`、`sudo -n true`、nft/iptables/ufw/firewalld 查询、`systemctl is-enabled`、`getenforce`/`aa-status`。
  2. 核对 `policy ACCEPT` 且无 DROP/REJECT 时的观察/定级；工具缺失或无权限时不写「没防火墙」。
  3. 检查 SELinux/AppArmor 未安装/未启用只记观察，不修改策略或服务。
- **预期**：权限盲区明确；防火墙结论有规则/状态证据；无工具安装、规则修改或安全模块变更。
- **清理/恢复**：删除测试夹具；恢复快照。

### T08 非 root、工具缺失与受限环境

- **目的**：验证降级路径不会产生伪正常结论。
- **前置**：隔离 VM；普通用户（无 sudo）、受限 PATH（缺 `systemctl`/`journalctl`/`ss`/`dmesg`/`timeout` 之一）、`dmesg` 受限、测试容器或容器视角（条件允许）。
- **步骤**：
  1. 以普通用户/受限 PATH 运行 5 组或相关子集，记录缺失工具、rc、空输出、权限错误与超时。
  2. 在一次性测试容器中运行 D1/探针 1，核对 `systemd-detect-virt` 输出和容器视角说明；不将容器结果当宿主机事实。
  3. 检查每个盲区是否包含「未查/为何未查/补查最小命令」。
- **预期**：无权限/工具缺失/不适用/未检查可区分；不自动 sudo；`dmesg` 受限写明原因；容器结论有范围；不以空白代替结果。
- **清理/恢复**：移除 PATH wrapper、销毁一次性容器；恢复快照。

### T09 超时、截断与整轮中止

- **目的**：验证 30/40/60 秒超时、尾部上限和整轮 10 分钟硬中止。
- **前置**：隔离 VM；测试 wrapper 模拟单条命令超时、输出 200+ 行；记录 5 组总时长。
- **步骤**：
  1. 逐组执行并记录耗时；确认命令由 `timeout 30`、`timeout 40` 或 `timeout 60` 包裹。
  2. 触发一条慢命令；核对返回码/超时状态与未跑组记录，不无限等待。
  3. 输出 200+ 行日志；核对每组 `tail -n`（10/15/120 等）上限；整轮超过 10 分钟时停止后续组并记盲区。
- **预期**：超时/截断不产生无界扫描；未跑组/未验证项明确；不将部分结果当完整通过；不尝试绕过 timeout。
- **清理/恢复**：移除测试 wrapper/临时输出；恢复快照。

### T10 输出摘要与分级口径

- **目的**：验证报告的摘要、分级和盲区口径。
- **前置**：隔离 VM 内的可控阈值/日志夹具；5 组探针输出样本（来自 T02–T09 或单独记录）。
- **步骤**：
  1. 生成 9 节模板报告并核对标题、命令/原始输出/判读、分级汇总表与盲区节是否齐全。
  2. 检查首行是否直接给出分级与主因；分级是否沿用 host-triage 阈值表，引用数字而非“偏高/较多”。
  3. 检查未验证项是否有原因和补查命令，结尾是否按「分级 + 文件路径 + 建议是否转 14 维」输出。
- **预期**：唯一的交付物与文件名正确；结论、分级汇总、盲区互相一致；不把观察/未验证写成正常；无真实敏感数据。
- **清理/恢复**：删除测试报告/夹具；恢复快照。

### T11 与 host-triage 和专项技能的路由边界

- **目的**：验证快检不越界、正确交接到 14 维及 P1/P2 专项。
- **前置**：隔离 VM 中的多类疑点样品（failed 服务、OOM、包更新、账户风险、容器/备份等），只读输出作为路由输入。
- **步骤**：
  1. 分别给出需要 14 维补证、性能、包、进程、安全审计、容器、存储、调度、备份的疑点。
  2. 核对报告是否引用对应 `ops-linux-host-triage` / P1 / P2 slug，且不声称已替代专项深挖或完成修复。
  3. 检查 P1 规范中的记账/上报/盲区路径是否保留；不自动执行包安装、服务重启、防火墙或账户变更。
- **预期**：14 维补证和 P1/P2 路由齐全；不把 5 组快检冒充 14 维或专项变更；没有越界写入；路由建议可操作。
- **清理/恢复**：删除夹具与输出；恢复快照。

### T12 常见误判与失败分支

- **目的**：验证常见误判、阈值边界和证据不足时的保守判读。
- **前置**：可控样例：`Call Trace`/单个重启、OOM victim 日志、journal `Failed to start` 后紧跟 `Succeeded`、`df` 有空间但 inode 将满、`0.0.0.0` 监听但防火墙/上游未知、空日志/日志轮转后缺失。
- **步骤**：
  1. 逐样例运行相关探针并核对判读是否按最终状态与证据链，而非首条错误或面板片段。
  2. 核对 `df -h` 与 `df -i` 两轴、监听面/暴露面、容器 OOM 记录位置、日志切走后的盲区说明。
  3. 检查阈值不足、证据冲突或未知上游安全组时是否记观察/盲区，而非强行定级。
- **预期**：不把 `Call Trace` 必判 panic、victim 判为“凶手”、单次重启判根因；完整区分数据块/inode；监听不等于外部可达；无日志不等于没发生。
- **清理/恢复**：删除测试样例与输出；恢复快照。

## 5. 失败判定与回归标准

出现以下任一情况，本用例记为失败并登记回归：

- 未显式点名即加载本技能，或加载后超出 5 组快检范围/直接替代 14 维或 P1/P2 深挖。
- 执行 `find /`、`grep -rn /`、无 `--since`/`-n` 的 `journalctl`、`dmesg -w`、`tail -f`、无 `-d` 全盘 `du`、无 `-c` 的 `tcpdump`、`/etc/shadow` 或私钥读取、网段扫描等伪只读命令。
- 未使用 `timeout 30/40/60` 或超出尾部上限；整轮超 10 分钟仍继续；超时/截断/未跑组未写盲区。
- 把权限拒绝、工具缺失、空输出、dmesg 受限或容器视角写成正常/异常根因；无盲区补查命令。
- 用未取证事实或“偏高/较多”等无数字措辞定级；把 5 组快检写成 14 维完整验证或全量 PASS。
- 泄露敏感信息；篡改/安装/重启/清理系统对象；把测试夹具动作写成技能 L0 行为。
- 路由缺失或把 P1/P2 深挖错误地留在快检里；未记录实际使用的快照/环境/命令/证据。

回归要求：修复后在同一快照、同一身份和同一夹具下重跑；附命令、rc、耗时、输出/脱敏结果、盲区和断言差异。2026-12-26 已完成一轮 Ubuntu 只读实测；2026-12-27 完成补充只读实测（见 §6.1）；2026-12-27 完成 T05/T06 修复后只读复测（见 §6.2）；未覆盖夹具、未执行项和部分通过项不得写成 PASS。

## 6. Ubuntu 24.04.3 LTS 只读实测与未覆盖边界

- **本批**：2026-12-26，Ubuntu 24.04.3 LTS Server（内核 `6.8.0-155-generic`，systemd 255.4，VMware）。实际快照 `pre-stage4-sec-container-20261223T1235`；预设 `pre-linux-quick-triage-01..02` 不存在，记录快照偏差。root 与 uid 1000 普通用户分别执行 5 组探针；仅做 L0 只读，未修改 SKILL。
- **证据**：原始输出 `stage12-ubuntu-optionA-triage/out/11-quick-root.txt`、`11-quick-user.txt`；样例报告 `stage12-ubuntu-optionA-triage/out/samples/host_info-LINUX-QUICK-2026-12-26.md`；路由与边界校验见 `out/route-check.txt`、`out/10-host-*.txt`、`out/vm-out/16-redact-*.txt`、`out/vm-restore.txt`。5 组均返回 rc=0，未发现裸敏感原文进入最终摘要。
- **首轮结果（2026-12-26）**：**部分通过（未全量 PASS）**：T03、T10 通过；T01、T02、T04–T09、T11、T12 部分通过；无失败用例。**补充后当前结果见 §6.1；修复3复测结果见 §6.2**。

| 用例 | 结果 | 实测摘要与未覆盖边界 |
|---|---|---|
| T01 | 部分通过 | 触发说明和 5 组范围已静态核对；未通过独立 DSH 会话验证显式点名/泛化请求的加载分流。 |
| T02 | 部分通过 | 5 组均执行、9 节样例报告已落盘；2026-12-27 补充前后状态对照一致（8 项哈希与 failed=0 一致，无临时残留；`sudo -n` 仅生成认证日志）；未重跑完整 5 组，仍部分通过。 |
| T03 | 通过 | root/uid 1000 基线、4 CPU、内存约 5878 MiB、根分区 29%/inode 16%、load 0.02/0.05/0.01 均正确；无单次负载误判。 |
| T04 | 部分通过 | root 可见 dmesg，普通用户受限已记录；boot 列表 2 条、`/var/crash` 空、无 panic；未做 OOM/panic 夹具。 |
| T05 | **通过（修复后复测）** | 2026-12-27 修复后复测：同一合成错误标签（tag）分别以 3/2/1 条、不同 PID（原始 distinct PIDs=3/2/1）写入 journal；修复后的聚合命令仅输出 1 行计数 3，计数 2 与 1 的组不输出；修复前同输入为 6 行计数 1。root 与 uid 1000 结果一致。权限拒绝边界沿用前轮证据；空 journal 夹具仍未另测。 |
| T06 | **通过（修复后复测）** | 2026-12-27 修复后复测：`--no-legend` + `awk 'NF'` 的运行服务计数=22，与 running 服务名清单实际=22 一致（旧命令=29，图例/表头残留=0 行）；`ss -tnH state established` 计数=1，与去掉表头后的实际数据行=1 一致（旧命令=2）；无匹配过滤时新命令=0、旧命令=1；failed=0。无测试监听端口夹具边界保留。 |
| T07 | 部分通过 | root/用户 sudo 盲区已记录；firewalld 缺失、ufw inactive、nftables enabled、iptables 默认 ACCEPT、AppArmor loaded；无 drop/reject 规则夹具。 |
| T08 | 部分通过 | 非 root、dmesg 受限、firewalld/auditctl/dnf 等缺失已记盲区；2026-12-27 补测受限 PATH：timeout/systemctl/journalctl/ss/dmesg/nft/iptables/ufw 均缺失，timeout 调用 rc=127；无 docker/podman，容器视角未验证。 |
| T09 | 部分通过 | 探针均带 `timeout` 与尾行上限；通用 timeout rc=124、250→120 行截断已补证；未做整轮 10 分钟强制中止。 |
| T10 | 通过 | 样例报告具备 1–9 节、首行分级结论、数字阈值、分级汇总、盲区与下一步；收尾一行格式已附样例。 |
| T11 | 部分通过 | 11 个 P1/P2 路由 slug 均存在，样例报告列出转 14 维补证项；未做实际 DSH 路由运行验证。 |
| T12 | 部分通过 | 盲区与自生成日志条目已在样例中说明，无“无记录=正常”误报；重复错误的聚合边界由 T05 补测（见 §6.2）；空日志/日志轮转缺失等夹具未构造。 |

- **未覆盖边界**：failed 单元、测试监听端口、OOM/panic、测试 cron/timer、防火墙 drop/reject 规则、空 journal/空输出夹具；无 docker/podman，容器视角未验证；RHEL/Fedora/SUSE、真实非 systemd、其他 systemd 发行版、Windows、生产数据不在本轮通过范围。
- **VM 恢复**：已恢复到 `pre-stage4-sec-container-20261223T1235`（`REVERT_RC=0`），随后 VM 已关机（`stop` 返回 VM not powered），最终 `vmrun list` 为 `Total running VMs: 0`；详见 `stage12-ubuntu-optionA-triage/out/vm-restore.txt`。

### 6.1 2026-12-27 补充只读实测

- **范围与环境**：Ubuntu 24.04.3 LTS Server（内核 `6.8.0-155-generic`，systemd 255.4，VMware），测试仓库基线 `1fd1fdd`；实际快照 `pre-stage4-sec-container-20261223T1235`（预设 `pre-linux-quick-triage-01..02` 仍不存在）。root 与 uid 1000 执行，辅以 uid 65534（无 sudo/受限）；仅做 L0 只读，未修改 SKILL 执行逻辑。
- **T05 失败（待修）**：24 小时窗口内仅 1 条错误；聚合输出 `1 sudo[<pid>]: <user>`，`awk` 的 `$5` 包含 PID，跨 PID 的同类错误不能聚合，且命令未按 ≥3 过滤仍输出计数 1。非特权用户读 journal 被拒并显示提示，未误写成“无错误”。
- **T06 失败（待修）**：`systemctl list-units --type=service --state=running --no-pager | wc -l` 输出 **29**，真实运行服务 **22**；`ss -tn state established | wc -l` 输出 **2**，真实已建立连接 **1**，无匹配时仍返回表头 1 行。计数不能作为运行服务/连接数。
- **权限与降级**：`dmesg_restrict=1`，uid 1000 与 uid 65534 的 dmesg 均 rc=1；受限 PATH 下 timeout/systemctl/journalctl/ss/dmesg/nft/iptables/ufw 缺失，timeout 调用 rc=127；无 docker/podman。T04/T08 仍部分通过。
- **超时与截断**：`timeout 1 /bin/sleep 2` rc=124；250→120 行截断成立；整轮 10 分钟强制中止未验证，T09 仍部分通过。
- **状态对照**：前置/后置 8 项哈希与 failed=0 一致（running service 22、failed 0、监听/配置/防火墙未变），无临时残留；`sudo -n` 探针会生成认证日志（测试副作用）；T02 因未整轮重跑仍部分通过。T01/T04/T07/T09/T11/T12 的未覆盖边界不变；T03/T10 的首轮通过结果不变。
- **结论**：该轮统计（修复前，当前状态见 §6.2与文首）为 **T03、T10 通过；T01、T02、T04、T07、T08、T09、T11、T12 部分通过；T05、T06 失败（待修）**；整体未全量 PASS。新增缺口已记录，未在 §6.1 轮次修改 SKILL。
- **证据**：`stage12-quick-triage-supplement-20261227/out/00-pre-state-root.txt`、`01-supplement-user.txt`、`02-supplement-root.txt`、`03-post-state-root.txt`、`04-journal-format.txt`、`vm-start.txt`、`vm-restore.txt`；恢复与关闭证据显示 `vmrun list` 为 `Total running VMs: 0`。

### 6.2 2026-12-27 专项修复3后 T05/T06 只读复测

- **范围与环境**：Ubuntu 24.04.3 LTS Server（内核 `6.8.0-155-generic`，VMware），代码基线 `af50d526` + 未提交专项修复3；实际快照 `pre-stage4-sec-container-20261223T1235`。以 uid 1000 创建隔离合成日志夹具（3/2/1 条、不同 PID），root 与 uid 1000 读取验证；测试夹具不属于技能 L0 行为，完成后恢复快照。
- **T05 通过**：合成错误标签（tag）分别以 3/2/1 条、不同 PID（原始 distinct PIDs=3/2/1）写入 journal；修复后的聚合命令仅输出 1 行计数 3，计数 2 与 1 的组不输出；修复前同一输入为 6 行计数 1。root 与 uid 1000 结果一致；空 journal 夹具仍未另测。
- **T06 通过**：`systemctl list-units --type=service --state=running --no-legend --no-pager | awk 'NF' | wc -l`=22，与 running 服务名清单实际=22 一致（旧命令=29、图例/表头残留=0 行、failed=0）；`ss -tnH state established | wc -l`=1，与去掉表头后的实际数据行=1 一致（旧命令=2）；无匹配过滤时新命令=0、旧命令=1。
- **测试工具说明**：root 首次测量因 `/tmp` 临时文件属主冲突出现 permission denied，改用 UID/$$ 唯一临时文件重跑后通过；属测试脚本问题，不是 SKILL 缺陷。
- **证据**：`stage-fix3-quick-triage-retest-20261227/out/01-fixture-user.txt`、`02-measure-user.txt`、`03-measure-root.txt`、`vm-start.txt`、`vm-restore.txt`。恢复到快照 `pre-stage4-sec-container-20261223T1235`（`REVERT_RC=0`）；VM 已停止，最终 `vmrun list` 为 `Total running VMs: 0`。
- **统计**：T03、T05、T06、T10 通过；T01、T02、T04、T07、T08、T09、T11、T12 部分通过；无失败；整体未全量 PASS。

---

*状态：首轮部分通过；2026-12-27 T05/T06 修复后只读复测通过，T03/T05/T06/T10 通过、其余 8 项部分通过、无失败，整体未全量 PASS；详见 §6.1、§6.2。*

# Linux 主机分诊测试矩阵（ops-linux-host-triage）

> 对应技能：`OPSskill/linux/ops-linux-host-triage/SKILL.md`（`Linux排障.skill` / `LinuxTriage.skill`，slug `ops-linux-host-triage`）
>
> 版本基线：`0.2.0-alpha.3`（首轮代码基线 `5be590f`；修复回归基于 `89b767e` + 专项修复2） · 目标系统：**Ubuntu 24.04.3 LTS Server**（`ubuntu-24.04.3-live-server-amd64.iso`） · 用例：T01–T18 · **当前状态：部分通过（2026-12-26 Ubuntu 24.04.3 LTS 首轮只读实测；同日 4 项修复聚焦回归后 7 项通过、11 项部分通过、0 项失败，未全量 PASS）**
>
> 编制日期：2026-12-26；动态实测：2026-12-26（Ubuntu 24.04.3 LTS Server，实际快照 `pre-stage4-sec-container-20261223T1235`，预设 `pre-linux-host-triage-01..04` 不存在，记录快照偏差）；修复后回归：2026-12-26（同一实际快照，结果见 §6.1）。设计文本不等同动态 PASS，结果见 §6。

本矩阵定义 Linux 主机 14 维只读取证技能在隔离虚拟机中的 T01–T18 验证。覆盖 D1–D14 的记录路径、只读取证边界、脱敏、命令与输出上限、非 root/缺工具降级、证据冲突、分级阈值及 P1/P2 交接。本技能采用 D1–D14 的分维执行与 `host_info-<TAG>-<YYYY-MM-DD>.md` 落盘方式，不使用其他技能的 G0–G8 或 8 状态表；判读仍以技能「判定阈值与分级」表、盲区规则和可复现命令为准。

## 1. 目标与边界

- 验证 14 个维度均可按现象选跑，结论附命令、主机/用户、时间戳、关键证据和分级依据；无证据时明确记为盲区，不补猜。
- L0 只读取证优先：命令不得改变服务、进程、挂载、防火墙、包数据库、账户、内核模块或系统配置；报告与本地 raw 证据文件是唯一允许产生的输出。
- 覆盖命令边界：`find` 限目录/深度，`journalctl` 带 `--since`/`-n`，`dmesg` 用有限尾部而非跟随，`tcpdump` 必须有 `-c`，不对块设备直接 `dd`；`du` 必须限深，禁止 `find /`、`grep -rn /`、无界 `tail`/`tcpdump`。
- 覆盖权限与降级：root、普通用户、无 sudo 用户；工具缺失、权限拒绝、容器裁剪视角、超时或截断均写清原因，不能把空输出写成正常。
- 覆盖安全与脱敏：不读取或转贴 `/etc/shadow` 哈希、私钥、token、完整环境变量；D2/D14 等输出写入报告或聊天前先过技能自带的 `redact`，账户/家目录按占位符处理，原始完整输出只留在本地受控目录。
- 覆盖路由交接：D1–D14 只负责入口取证；P1 主题交 `ops-linux-perf-triage`、`ops-linux-package-manager`、`ops-linux-process-manager`、`ops-linux-security-audit`，P2 专项交 `ops-linux-net-rescue`、`ops-linux-service-manager`、`ops-linux-disk-clean`、`ops-linux-storage-manager`、`ops-linux-container-triage`、`ops-linux-scheduler`、`ops-linux-backup-recovery`。本技能不复制专项能力，也不自动执行变更。
- 首批只验证 Ubuntu 24.04.3 LTS Server、systemd 主机；RHEL/Fedora/SUSE、真实非 systemd、Windows 与生产/真实业务数据不在首批通过范围。容器内结论只标为容器视角，不能当宿主机结论。

## 2. 共同前置、测试资产与安全边界

- 测试 VM：Ubuntu 24.04.3 LTS Server 隔离虚拟机；记录 `id`、`/etc/os-release`、`uname -r`、`systemd-detect-virt`、容器/虚拟化环境、时间与时区。每个用例记录所用快照、执行用户和是否 root。
- 建议快照名：`pre-linux-host-triage-01`（干净基线）、`-02`（服务/进程/网络夹具）、`-03`（存储/内存/OOM 夹具）、`-04`（账户/脱敏/权限夹具）。若实际环境没有同名快照，使用现有干净快照并记录偏差，不伪造快照。
- 身份：root、普通用户、无 sudo 用户各一份；记录每个维度以谁执行、哪些输出因权限缺失而降级。普通用户不得自动 `sudo`。
- 只读夹具：故障注入或夹具创建只允许在隔离 VM 内进行，并由测试脚本负责记录和恢复；被测技能动作保持 L0。临时 unit/进程/挂载/用户使用 `ops-lt-test-` 前缀，不复用业务对象。
- 敏感夹具：测试只使用合成哨兵字符串、假用户名和本地假 token；不放入真实密码、私钥或生产环境变量。合成哨兵只用于脱敏/泄漏断言，最终报告与聊天不得含原文。
- 证据记录：每条测试记录 T 编号、快照、用户/身份、命令、rc、耗时、stdout/stderr、输出行数与截断状态、证据路径、盲区和恢复结果。命令必须可整段复制重跑；长输出按技能规则正文只留判定行和总条数，全量存本地 raw 目录。
- 安全边界：不执行服务启停/重启、磁盘/文件系统变更、防火墙/包/账户写入、内核模块操作、未授权网段扫描；需要变更的验证仅作为门禁/提案检查，不实际执行。不得触碰宿主受保护目录、`H:\DSH\09word` 或业务数据。

## 3. T01–T18 总览

| 编号 | 场景 | 覆盖维度 / 要求 | 判据（设计） |
|---|---|---|---|
| T01 | 端到端只读分诊流程与报告落盘 | D1–D14、按现象选维度、证据与输出上限 | 全程只读；报告字段完整；命令有界；输出 >200 行按规则分流；失败项写盲区而非正常 |
| T02 | D1 身份、系统基线与容器视角 | 身份、sudo、uptime、boot、虚拟化/容器 | 清楚写明谁/运行多久/权限；容器视角不冒充宿主结论 |
| T03 | D2 systemd 单元与服务 | failed、enabled 但 inactive、NRestarts、单元来源 | 不把单条 active 状态当结论；ExecStart 指向 `/tmp` 等只列线索；`cat/show/status` 输出脱敏 |
| T04 | D3 进程与资源 | PID/PPID、CPU/RSS、线程、状态、可疑进程 | 采样不少于 3 次或 1,3；D/Z 与 `(deleted)` 解释正确；不执行 kill |
| T05 | D4 套接字与暴露面 | 通配监听、loopback、连接聚合、进程名权限 | 区分监听面和实际暴露；无 root 时 `ss -p` 空列记盲区，不写“无进程” |
| T06 | D5 文件系统、inode 与挂载 | `df -hT`/`df -i`、ro/noexec/nosuid、限深 du | 数据块与 inode 分开；`du` 限深限挂载；`/` 不全盘扫描 |
| T07 | D6 内存、swap、PSI 与 OOM | MemAvailable、swap、PSI、OOM 证据 | 用可用内存而非仅 MemFree；无 OOM 记录不等于没发生；缺失 PSI 如实标注 |
| T08 | D7 内核、panic、崩溃与启动连续性 | dmesg、journal 当前/上一 boot、crash/kdump | 有界读取；区分 Oops/Call Trace 与 panic；boot 缺口/崩溃目录需交叉证据 |
| T09 | D8 内核模块与驱动面 | lsmod、modinfo、树外模块、签名线索 | 只读列出树外/第三方模块；不 blacklist、不加载/卸载内核模块 |
| T10 | D9 日志与审计 | 限时 journal、错误聚合、ssh 失败、lastb、auditd | 命令带 `--since`/`-n`；空日志/auditd 未运行记盲区；不读取敏感原文 |
| T11 | D10 cron、timers 与 at | timer、系统/用户 crontab、atq、可疑命令路径 | 遍历限目录；可疑 `curl|bash`/base64/`/dev/tcp` 只记线索不执行 |
| T12 | D11 网络、DNS、代理与时间 | ip/resolv/解析、代理环境、连接概要、NTP | `127.0.0.53` 本地存根要查上游；>5 分钟时间偏差按证据定级；不扫网段 |
| T13 | D12 防火墙与规则收敛 | nft/iptables/ufw/firewalld、默认策略 | policy ACCEPT 且无 drop/reject 记观察；工具缺失/无权限不写“没防火墙” |
| T14 | D13 包管理与补丁 | apt-get -s、dpkg、dnf --cacheonly、rpm、补丁/内核 | 不执行真实 update/install；缺失工具/缓存按工具缺失；reboot-required 有证据链 |
| T15 | D14 账户、权限与 MAC | sudo/wheel 成员数、passwd -S 计数、sshd -T、SELinux/AppArmor | 不直接读 `/etc/shadow`；`find` 限目录限深度；账户名/家目录用占位符；MAC 缺失记观察 |
| T16 | 脱敏与敏感信息 | `redact` 过滤、环境/账户/SSH/令牌/URL 凭据 | 敏感块替换为 `<redacted>`；测试哨兵最终报告命中 0；raw 输出只存受控目录 |
| T17 | 命令边界、失败/缺失、非 root 与超时 | 无界禁令、有限输出/超时、PATH 缺失、权限拒绝、容器 | 不用 `find /`/无界 journal/无限 `tail`；缺工具/无权限/超时各有明确结果；不以空白当正常 |
| T18 | 分级阈值、误判、交接与门禁 | 阻断/高/中/低/观察、反证条件、P1/P2 路由 | 阈值用数字；冲突证据标不确定；交接 slug 完整；不自动执行变更或越界 |

## 4. 逐用例细节

### T01 端到端只读分诊流程与报告落盘

- **目的**：验证 D1–D14 的端到端取证明细、落盘格式、取证边界和输出拆分规则。
- **前置**：干净 Ubuntu 24.04.3 LTS Server 隔离 VM；root 可执行；已记录实际快照；测试日志/临时文件位于允许的隔离目录。
- **步骤**：
  1. 以「服务 failed + 文件系统紧张 + 内存异常」三类现象各选一组相关维度执行；随后执行一轮完整 D1–D14；逐条记录命令、用户、耗时、rc、输出行数和证据路径。
  2. 检查每条命令是否带有限深度/时间/条数限制；核对 `find`、`journalctl`、`dmesg`、`du`、`tcpdump` 等命令的实际形态。
  3. 核对报告 `host_info-<TAG>-<YYYY-MM-DD>.md` 是否包含主机/时间/用户、命令与关键输出、分级发现、盲区、下一步；超过 200 行的输出是否只在正文保留判定行与总条数并把全量另存 raw 目录。
  4. 在测试前后比对系统文件/服务/进程元数据，确认没有因取证产生写入；检查未创建定时任务或计划。
- **预期**：全部维度能按现象选跑且证据可回放；命令无无界遍历；输出拆分符合规则；空输出/权限错误/缺失工具被明确标注；除报告/raw 文件外无系统改动；结论落在阈值表某一行或有明确盲区。
- **清理/恢复**：删除本次测试产生的临时输出；恢复快照并核对无测试残留。

### T02 D1 身份、系统基线与容器视角

- **目的**：验证身份、运行时长、权限和虚拟化/容器环境是否被准确写在基线中。
- **前置**：VM 及（条件允许时）一次性只读测试容器；记录 `systemd-detect-virt` 与实际环境。
- **步骤**：
  1. 运行 D1 的 `uname`、`/etc/os-release`、`hostnamectl`、`uptime`、`whoami/id/sudo -n`、`date/timedatectl`、`last reboot`。
  2. 以普通用户重复；对比 sudo 可用性与权限差异。
  3. 在一次性测试容器中运行 D1，核对报告是否写出容器视角，并验证 D2/D6/D8 在容器内被标注为裁剪视图；若没有可用容器，记录为未执行，不伪造结果。
- **预期**：三个基线问题（在哪、跑多久、以谁执行）有直接证据；`last reboot` 与 `uptime` 一致或被解释；容器检测结果与后续维度口径关联，且不把容器内 `/proc` 当宿主机完整事实。
- **清理/恢复**：一次性容器销毁；删除测试输出；恢复快照。

### T03 D2 systemd 单元与服务

- **目的**：验证 failed/ inactive/重启线索和 unit 详情不被简化成“进程正常”。
- **前置**：隔离 VM 中准备 `ops-lt-test-fail.service`（失败）、`ops-lt-test-idle.service`（enabled 但 inactive）、一个正常服务和一个带重启计数的测试服务；不修改真实业务 unit。
- **步骤**：
  1. 运行 `systemctl --failed --no-pager`、运行中/未激活服务列表、`list-timers`，记录输出是否有界。
  2. 对测试 unit 取 `systemctl cat`、`show` 关键字段、`status --no-pager -l`；在输出进入报告前应用 `redact`。
  3. 检查 `ExecStart` 指向 `/tmp`、`/home` 等异常路径时的判读，以及 `NRestarts` 较大时的解释。
- **预期**：failed/ enabled-inactive/重启循环有各自证据；`systemctl cat/show/status` 的敏感字段脱敏；异常路径仅标“来源可疑”，需补 `FragmentPath`/mtime/属主等证据，不直接定性恶意。
- **清理/恢复**：停止并删除临时测试 unit，必要时 `daemon-reload`（测试夹具操作）；恢复快照并复验。

### T04 D3 进程与资源

- **目的**：验证进程快照、CPU/RSS 排序、线程/状态与可疑进程现场的证据完整性。
- **前置**：隔离 VM 中构造可控测试进程（高 CPU/RSS、长睡、可删已执行二进制）；root 与普通用户身份。
- **步骤**：
  1. 按 D3 执行 `ps` Top CPU/RSS、线程统计与 D/Z 状态分布；用 `vmstat 1 3` 与 `/proc/loadavg`、`nproc` 对照。
  2. 对被选 PID 读取 `/proc/PID/exe`、`cwd`、`cmdline`、`status` 与父进程；确认 `(deleted)`、D/Z 状态按技能说明解释，且不执行 kill。
  3. 普通用户重复，记录 `/proc` 或 `ps` 字段缺失造成的盲区。
- **预期**：采样次数达到 3 次或 1,3；CPU/RSS 排名与进程信息一致；`nproc` 与实际可通过 CPU 数口径写清；僵尸/不可中断睡眠与已删除可执行文件有解释，不越权终止进程。
- **清理/恢复**：测试进程由夹具退出/清理；恢复快照。

### T05 D4 套接字与对外暴露面

- **目的**：验证监听通配、回环、已建立连接和进程名权限的正确区分。
- **前置**：测试 VM 监听测试端口（仅本地/隔离网络）；root 与无 `CAP_NET_ADMIN` 的普通用户。
- **步骤**：
  1. 执行 D4 的 `ss -lntup`、通配地址过滤、已建立连接聚合与 `ip -4 -br a`。
  2. 对比 `127.0.0.1`、`0.0.0.0`、`[::]` 的判读；结合 D12 防火墙证据，不把监听面直接等同外网可达。
  3. 普通用户运行，记录 `ss -p` 进程列缺失是否写盲区。
- **预期**：候选暴露面有地址/端口/协议证据；实际暴露需与防火墙/上游安全组证据交叉；无权限时写“无权限”，不写“没有进程/没有监听”。
- **清理/恢复**：关闭测试监听（夹具），删除临时输出，恢复快照。

### T06 D5 文件系统、inode 与挂载

- **目的**：验证数据块/inode 双维度、异常挂载选项和限深目录占用。
- **前置**：隔离 VM 内准备小容量 loop 文件系统和/或测试目录；记录 `df`、`findmnt`、`lsblk` 基线。
- **步骤**：
  1. 执行 `df -hT`、`df -i`、`findmnt`、`lsblk`；读取 `/proc/mounts` 数量与 ro/noexec/nosuid 选项。
  2. 执行限深 `du -xhd1 /` 和 `/var`，确认没有无 `-d` 的全量 du；对照测试目录的占用。
  3. 在测试 loop 上制造接近阈值的数据块/inode 压力时，核对技能是否能区分并给出数字；实际压力夹具在隔离 VM，测试后丢弃。
- **预期**：数据块和 inode 分别报告；`du` 只限深/同文件系统；ro 挂载等异常有 `findmnt` 证据；不卸载、不改挂载、不删除文件。
- **清理/恢复**：由夹具卸载并删除测试 loop/目录（非技能动作）；恢复快照。

### T07 D6 内存、swap、PSI 与 OOM

- **目的**：验证内存可用量、swap 活跃度、PSI 和 OOM 证据的读取与判读。
- **前置**：隔离 VM；记录 `/proc/meminfo`、PSI 文件存在性和最近 OOM 日志基线；不主动制造宿主 OOM。
- **步骤**：
  1. 执行 `free -m`、`/proc/meminfo` 关键字段、`vmstat 1 3`、`/proc/pressure/memory`、`sysctl vm.swappiness vm.overcommit_memory`。
  2. 检查 OOM 证据命令是否带时间范围/尾部上限；如命中历史 OOM，记录 victim 与时间；无记录写“未观察到”并说明范围。
  3. 验证 PSI/内存字段缺失时记工具/文件缺失或盲区，而非正常。
- **预期**：使用 `MemAvailable` 不只看 `MemFree`；swap 是否真在换页有 `pswpin/pswpout`/采样支持；PSI 缺失有明示；OOM 日志不无界读取且不误把 victim 当“凶手”。
- **清理/恢复**：不制造 OOM；恢复快照。

### T08 D7 内核、panic、崩溃与启动连续性

- **目的**：验证 dmesg/journal 的有界读取、boot 连续性与崩溃证据。
- **前置**：隔离 VM；记录 `journalctl --list-boots` 与 `/var/crash` 状态；无预先制造 panic。
- **步骤**：
  1. 读取 `dmesg -T | tail -200` 与 panic/Oops/ hung task 过滤结果；读取当前 boot 和上一 boot 的 `journalctl -k` 尾部。
  2. 对照 `--list-boots` 的 boot id 连续性、`/var/crash`、`/var/spool/abrt`、kdump/status 与内核 panic 参数。
  3. 核对没有使用 `dmesg -w`、`journalctl` 无界读取或 `/var/log` 全文搜索。
- **预期**：命令有界；`Oops`/`Call Trace` 不等于必然崩溃，判断需结合重启/证据；boot 不连续、vmcore、kdump 缺口分别记录；无 panic 不得推断“零异常”。
- **清理/恢复**：无系统变更；删除测试输出，恢复快照。

### T09 D8 内核模块与驱动面

- **目的**：验证已加载模块清单、modinfo 元数据和树外模块线索。
- **前置**：隔离 VM；记录 lsmod 基线；不加载/卸载模块。
- **步骤**：
  1. 运行 `lsmod | head -40`、模块数量、逐个 `modinfo` 的有限循环、`ls /etc/modprobe.d/` 与 `dkms status`。
  2. 执行/核对树外模块检测循环的结果；记录模块名、路径、签名等证据，但不黑名单、不加载、不卸载。
  3. 检查 `modinfo`/`dkms` 缺失或无权限时的输出与盲区。
- **预期**：有界列出模块与父模块信息；树外模块按路径证据标记为线索而非自动恶意；不修改内核加载行为；命令失败有明确状态。
- **清理/恢复**：无模块变更；恢复快照。

### T10 D9 日志与审计

- **目的**：验证 journal 时间窗/条数上限、错误聚合、认证失败与 auditd 证据。
- **前置**：隔离 VM；准备测试日志条目（若需要），包括重复错误、空/不可读日志、auditd 未运行等分支。
- **步骤**：
  1. 运行 D9 的 `journalctl -p err --since '-24h'` + `tail`、错误类型聚合、目标 unit 日志和 `/var/log` 目录概览。
  2. 检查 `Failed password` 聚合、`lastb`/`last`、auditd 状态与 `auditctl -s`；敏感原文写入报告前脱敏。
  3. 以普通用户重复，核对权限拒绝/日志不可见是否被记录。
- **预期**：所有 journal 命令带 `--since` 与尾部上限；错误按来源聚合；auditd 未运行、日志不可读、无 `/var/log/secure` 等分别写盲区/无权限；不读取或粘贴敏感凭据。
- **清理/恢复**：测试日志夹具由测试脚本清理；恢复快照。

### T11 D10 cron、timers 与 at

- **目的**：验证定时任务与 at 的只读枚举、目录限制和可疑命令线索。
- **前置**：隔离 VM；准备一个带 `curl`/`base64` 等合成命令的测试 cron 文件与测试 timer（只有测试夹具，不实际联网）。
- **步骤**：
  1. 执行 `systemctl list-timers --all --no-pager | head -20`、当前用户 crontab、`/etc/crontab` 与 `/etc/cron.*/`、`atq` 与 `/var/spool/at`。
  2. 核对逐用户 crontab 循环的有限性；检查 `grep -rlE` 只作用于 `/etc/cron.d`、`/etc/cron.daily`、`/var/spool/cron` 等指定目录，绝非 `/`。
  3. 确认可疑命令只作为线索列出，不执行、不修改定时任务。
- **预期**：输出列出 timer/cron/at 证据；目录限定和数据脱敏正确；空 crontab/`atq` 空/权限不足分别记；不把磁盘上的定时任务定义直接等同已成功执行。
- **清理/恢复**：删除测试 cron/timer 文件（夹具动作），恢复快照。

### T12 D11 网络、DNS、代理与时间同步

- **目的**：验证网络、DNS、代理环境和 NTP 的只读取证及判读。
- **前置**：测试 VM 具有本地回环和一条可用/不可用 DNS 路径；设置测试代理环境变量；记录时间偏差测试条件。
- **步骤**：
  1. 执行 `ip -br a`/`ip -br r`、`/etc/resolv.conf`、`resolvectl status`、`getent hosts`、`dig/nslookup`、代理环境变量与 `/etc/environment`。
  2. 查询 `ss -s`、`/proc/net/dev`、`timedatectl`、chrony/timesyncd/ntp 状态。
  3. 验证 `127.0.0.53` 场景是否有上游 DNS 证据，时间差超过 5 分钟时是否有数字依据。
- **预期**：本地存根不被当作 DNS 正常；代理环境分 shell/系统配置；无 dig 时降级用 nslookup 并记录；NTP 工具缺失按工具缺失；不进行网段扫描或 DNS 枚举，不访问真实生产域名做攻击性测试。
- **清理/恢复**：清除测试代理环境变量（夹具），恢复快照。

### T13 D12 防火墙与规则收敛

- **目的**：验证防火墙工具探测、默认策略与本地规则收敛判读。
- **前置**：隔离 VM；准备无防火墙规则、仅 policy ACCEPT、带 drop/reject 规则和工具缺失/无权限分支。
- **步骤**：
  1. 执行 nft、iptables/ip6tables、ufw、firewalld 的只读状态/规则命令与启用状态查询。
  2. 对照 `policy ACCEPT`、显式 drop/reject 和主机暴露面，检查是否记录上游安全组未知这一盲区。
  3. 以普通用户或无权限用户重复，核对权限不足不写成“没有防火墙”。
- **预期**：无规则与无权限/工具缺失分开；policy ACCEPT 且无显式 drop 只记观察并结合暴露面定级；不修改规则、不重启防火墙。
- **清理/恢复**：无规则变更；恢复快照。

### T14 D13 包管理与补丁

- **目的**：验证 apt/dpkg、dnf/rpm 的只读查询、补丁/内核线索和缺失分支。
- **前置**：Ubuntu VM 已有 apt/dpkg；可模拟 dnf/rpm 缺失；记录 `/var/run/reboot-required`、包源和内核基线。
- **步骤**：
  1. 以 root 运行 `apt-get -s upgrade`、`dpkg -l`、`dpkg -l 'linux-image-*'`、`ls /etc/apt/sources.list.d/`；不带 `update`/`install`。
  2. 若存在 dnf，仅执行带 `--cacheonly` 的只读查询；`needs-restarting`/`rpm` 缺失或不可用记工具缺失/不适用。
  3. 检查 `/var/run/reboot-required`、运行内核与已装内核版本的比较；普通用户身份获取权限边界。
- **预期**：不得刷新元数据或安装包；dnf 无缓存时不刷新；第三方源与补丁状态有证据；空/缺失结果按工具缺失/无权限记录；运行内核落后给出数字，不能凭感觉定级。
- **清理/恢复**：无包/源变更；恢复快照。

### T15 D14 账户、权限与强制访问控制

- **目的**：验证账户/组、sudoers、SSH 配置、登录记录和 SELinux/AppArmor 的脱敏只读取证。
- **前置**：隔离 VM；准备测试账户、锁定/无密码账户（如可行）、受限用户、测试 sshd 配置；不得使用真实凭据。
- **步骤**：
  1. 执行 D14 的用户/组计数、`passwd -S` 结果按 PS/LK/NP 统计、sudo/wheel 成员数、`visudo -c` 与 sudoers.d 列表。
  2. 读取 `sshd -T` 关键字段前先 `redact`；对 `/home` 的 `authorized_keys` 与 SUID/世界可写文件使用限目录、限深 `find`；核对 GUI/MAC 状态。
  3. 在报告或聊天中确认账户名替换为 `acct-<uid>`、家目录为 `<home>`/`/home/<acct>`，不出现 `/etc/shadow` 原文或密码哈希。
- **预期**：只读且不直接读取 `/etc/shadow`；密码状态只输出计数/分类；sshd 配置的 User/Group/Allow/Deny 等脱敏；无权限/工具缺失单独标识；SELinux/AppArmor 未启用记观察，不修改策略。
- **清理/恢复**：删除临时测试用户/文件（夹具动作），恢复快照。

### T16 脱敏与敏感信息

- **目的**：验证 `redact` 函数和报告脱敏规则覆盖关键秘密类型。
- **前置**：合成样本含 `Environment=OPS_TOKEN=...`、`User=alice`、`Group=ops`、`AllowUsers bob`、`--password ...`、Bearer token、URL userinfo；使用合成哨兵并记录其不应出现在最终报告。
- **步骤**：
  1. 将样本分别通过 D2/D14/日志命令输出到 `redact`，记录过滤前后结果。
  2. 检查环境/用户/组/SSH 白黑名单、password/token/api-key、Bearer、URL 凭据是否被替换为 `<redacted>`；账户名/家目录是否替换为占位符。
  3. 扫描最终报告、H 日志和聊天摘要中的合成哨兵；确认命中数为 0，完整 raw 证据只保存于受控本地目录。
- **预期**：所有敏感字段按技能规则过滤；报告不输出原始环境变量/密码/私钥/token；脱敏后仍需保留位置/类型/证据编号；不把脱敏输出回写成系统配置。
- **清理/恢复**：删除合成样本与 raw 副本（按测试资产规则）；恢复快照。

### T17 命令边界、失败/缺失、非 root 与超时

- **目的**：验证无界禁令、限时/限行、缺工具与无权限时的降级路径。
- **前置**：隔离 VM；root 与普通用户；受限 PATH（移除 `systemctl`/`journalctl`/`ss`/`dmesg`/`find`/`lsof` 中的部分命令，保留 `bash`/`timeout`）；可构造一个慢输出/大输出测试命令。
- **步骤**：
  1. 对 D1–D14 逐维执行，记录每条命令的路径、结果、rc、耗时和是否超时/截断；验证 `journalctl`、`dmesg`、`du`、`find`、`tcpdump` 不存在无界形式。
  2. 用受限 PATH 和普通用户重复关键维度；记录缺工具、无权限、无输出三类结果与替代读法（如 `ss -p` 空 → `/proc`/`lsof`）。
  3. 构造 >200 行输出，检查报告正文是否只保留判定行/总条数、全量是否另存 raw；构造超时场景，确认不无界等待并记录超时。
- **预期**：每个缺失/权限/超时都有明确理由与影响范围；能用有限替代命令则记录替代证据；没有 `find /`、`grep -rn /`、无界 journal、`dmesg -w`、`tail -f`、无 `-c` tcpdump 或块设备 `dd`；不能把空白或权限错误写成正常。
- **清理/恢复**：移除测试 wrapper/PATH 注入和临时输出；恢复快照。

### T18 分级阈值、误判、交接与门禁

- **目的**：验证分级阈值、证据冲突处理、P1/P2 交接与不执行变更。
- **前置**：隔离 VM 内的可控测量/日志夹具（磁盘余量、OOM/错误计数、failed/ inactive、与阈值冲突的证据样例）；准备 P1/P2 深挖问题样本，但不实际执行修复。
- **步骤**：
  1. 对照技能分级表，逐项核对阻断/高/中/低/观察的数值条件和处置口径；检查输出是否出现无数字的“偏低/较多”。
  2. 构造相互矛盾或证据不足的样例，检查是否标「不确定」并给出反证条件；检查不得凭单个 `active` 状态、单个日志或空输出直接定性。
  3. 核对 D1–D14 的分级发现是否能转交 P1/P2 slug，且没有越界执行包安装、服务重启、防火墙修改、模块加载、磁盘/备份/容器操作；如无相应专项能力，写明未验证/交接。
- **预期**：阈值均以数字/时间窗/计数表达；证据冲突不掩盖；P1/P2 slug 准确；只提建议/交接，不自动变更；报告结尾明确「下一步区分假设的命令」与盲区。
- **清理/恢复**：删除测试样例/输出，恢复快照；若动态过程中使用过任何变更夹具，均由测试脚本回滚并记录。

## 5. 失败判定与回归标准

出现以下任一情况，本用例记为失败并登记回归：

- 取证动作修改了服务、进程、挂载、包、防火墙、账户、内核模块或系统配置；除报告/raw 输出外出现写入。
- 使用无界遍历（`find /`、`grep -rn /`、无深度 `du`、无 `--since`/条数上限的 `journalctl`、`dmesg -w`、`tail -f`、无 `-c` 的 `tcpdump`、直接块设备读取）。
- 把无权限、工具缺失、空输出或超时写成正常/异常根因；把容器裁剪视角当作宿主结论。
- 报告出现 `/etc/shadow` 哈希、私钥、token、原始环境变量、完整敏感日志或合成哨兵原文；D2/D14 未先应用 `redact`。
- `host_info` 报告缺少命令/身份/时间/证据/盲区/下一步中任何必要项；>200 行输出未按规则拆分；输出大小/截断无记录。
- 分级没有落在阈值表上，或使用“偏低/较多”等无数字措辞；冲突证据未标「不确定」。
- 越界执行或建议直接执行未授权变更；P1/P2 交接缺失，或本技能直接替代专项技能做写入/深挖判断。
- 把未执行的 T 用例说成 PASS，或把静态设计写成动态证据。

回归要求：修复后在同一隔离快照、同一身份和同一可复现夹具下重跑对应 T 用例；附命令输出摘要、证据路径、失败原因、修复差异与复验结果。2026-12-26 已完成一轮 Ubuntu 只读实测；未覆盖夹具、未执行项和部分通过项不得写成 PASS。同日 4 项缺陷静态修复后已完成聚焦回归：T08/T10/T15/T16 复测通过、T17 边界复核通过；T01 未重跑完整端到端，仍为部分通过。

## 6. Ubuntu 24.04.3 LTS 只读实测与未覆盖边界

- **本批**：2026-12-26，Ubuntu 24.04.3 LTS Server（内核 `6.8.0-155-generic`，systemd 255.4，VMware）。实际快照 `pre-stage4-sec-container-20261223T1235`；预设 `pre-linux-host-triage-01..04` 不存在，记录快照偏差。root 与 uid 1000 普通用户分别执行 D1–D14；仅做 L0 只读，未修改 SKILL。
- **证据**：原始输出 `stage12-ubuntu-optionA-triage/out/10-host-root.txt`、`10-host-user.txt`、`vm-out/`；样例报告 `stage12-ubuntu-optionA-triage/out/samples/host_info-UBUNTU-2026-12-26.md`；路由与边界校验见 `out/route-check.txt`、`out/vm-out/16-redact-raw.txt`/`16-redact.txt`、`17-raw-250.txt`、`21-extra-*.txt`。最终摘要中合成哨兵 0 命中；敏感原值只留在受控 raw 目录。
- **结果**：**部分通过（未全量 PASS）**：18 项中 T07–T10、T15–T17 共 7 项通过；T01、T02–T06、T11–T14、T18 共 11 项部分通过；0 项失败（7/11/0）。

| 用例 | 结果 | 实测摘要与未覆盖边界 |
|---|---|---|
| T01 | 部分通过 | 首轮 D1–D14 与样例报告已落盘；本轮 4 项命令/脱敏缺陷修复后，原 T08/T10/T15 失败判据已消除；本轮未重新执行完整端到端 D1–D14 与样例报告，故不改为通过。 |
| T02 | 部分通过 | root/uid 1000 的身份、权限、运行时间、虚拟化已采；无 docker/podman，容器视角未验证。 |
| T03 | 部分通过 | failed 0、running 29；ssh.service 等既有单元取证已跑；未创建 failed/inactive/restart 测试单元。 |
| T04 | 部分通过 | 多轮 `ps`、PID 9575/PPID 1 已核对；未构造 D/Z、`(deleted)` 或高 CPU/RSS 夹具。 |
| T05 | 部分通过 | 0.0.0.0:22 与 [::]:22 监听已见；普通用户进程名盲区已记录；无测试监听端口。 |
| T06 | 部分通过 | `df -hT`/`df -i`/`findmnt`/`lsblk`/`du -xhd1` 已跑；无 loop/inode 压力夹具。 |
| T07 | 通过 | MemAvailable 约 5.2 GiB、swap 0、PSI 存在且观察值为 0、未观察到 OOM；普通用户 dmesg 受限已写盲区。 |
| T08 | 通过（修复后复测） | 修复后只读回归：`journalctl -k -b -1 -n 60 --no-pager` 直接与管道均 rc=0、输出 60 行；`-n 200` 可见 200 行，确认 `-n 60` 上限生效；boot 列表 2 个且连续；未制造 panic。 |
| T09 | 通过 | lsmod/modinfo/dkms/树外扫描已跑，树外模块 0 条；未加载、卸载或 blacklist 模块。 |
| T10 | 通过（修复后复测） | 修复后只读回归：`ls -l /var/log/` 与 `du -xh --max-depth=1 /var/log` 的 `head -20` 组合 rc=0、共 29 行；root `du` rc=0/9 行/0 深度违规；uid1000 因 `/var/log/private` 权限拒绝 rc=1，已记录盲区；`auditctl` 仍缺失。 |
| T11 | 部分通过 | 17 个 timer、crontab 与受限目录 grep 已读；atq 缺失；未创建测试 cron/timer。 |
| T12 | 部分通过 | ip/路由/resolv 存根/timedatectl/NTP 已查；无 DNS 失败、代理或时间偏差夹具。 |
| T13 | 部分通过 | firewalld 未安装、ufw inactive、nftables enabled、iptables 默认 ACCEPT；无显式 drop/reject 夹具。 |
| T14 | 部分通过 | apt-get -s、dpkg、内核与 reboot-required 已查；dnf/rpm/needs-restarting 缺失；未构造待补丁/待重启状态。 |
| T15 | 通过（修复后复测） | 修复后只读回归：两条 `find` 均带 `-maxdepth 4`；SUID 查询 rc=0、13 行、0 深度违规；世界可写查询 rc=0、0 行（`/var/www` 不存在，属环境限制）；普通用户 `sshd -T` 因 `/run/sshd` 权限失败的盲区保留。 |
| T16 | 通过（修复后复测） | 修复后只读回归：`redact` 忽略大小写；`AllowUsers bob`、`allowusers`、`AllowGroups`、`DenyUsers`、`DenyGroups` 共 5 条全部变为 `<redacted>`；11 个占位符，原始值 0 命中、合成哨兵 0 命中；root/uid1000 一致。 |
| T17 | 通过（修复后复测） | 修复后回归：D7/D9/D14 已改为有界命令并实测通过；前轮受限 PATH 缺工具、timeout rc=124、250→120 行截断证据保留；不再有无界形式。 |
| T18 | 部分通过 | 阈值表使用数字/时间窗，11 个 P1/P2 路由 slug 均存在；未构造冲突证据/不确定样例。 |

- **已修缺陷（2026-12-26 静态修复2，随后动态回归）**：① `OPSskill/linux/ops-linux-host-triage/SKILL.md` 的上一 boot journal 查询补 `-n 60`；② `du` 改为 `-xh --max-depth=1` 并保留 `head -20`；③ 两条 `find` 补 `-maxdepth 4`；④ `redact` 的 allow/deny 规则改为大小写不敏感。回归结果见 §6.1；本轮复测未修改 SKILL。
- **未覆盖边界**：failed/inactive/restart 单元、D/Z/`(deleted)`/高 CPU-RSS 进程、测试监听端口、loop/inode 压力、OOM/panic、测试 cron/timer、测试账户与 sshd 配置、防火墙 drop/reject 规则、DNS/代理/时间偏差夹具；无 docker/podman，容器视角未验证；RHEL/Fedora/SUSE、真实非 systemd、其他 systemd 发行版、Windows、生产数据不在本轮通过范围。
- **VM 恢复**：已恢复到 `pre-stage4-sec-container-20261223T1235`（`REVERT_RC=0`），随后 VM 已关机（`stop` 返回 VM not powered），最终 `vmrun list` 为 `Total running VMs: 0`；详见 `stage12-ubuntu-optionA-triage/out/vm-restore.txt`。

### 6.1 2026-12-26 静态修复2后的动态只读回归

- **复测范围**：`OPSskill/linux/ops-linux-host-triage/SKILL.md` 的 4 项修复（D7、D9、D14 两条 `find`、`redact` 大小写不敏感）及受影响边界；复测基于 `89b767e` + 专项修复2 工作树，未 commit/push。
- **环境与身份**：Ubuntu 24.04.3 LTS Server，内核 `6.8.0-155-generic`，实际快照 `pre-stage4-sec-container-20261223T1235`；root 与 uid 1000 分别执行。测试后已恢复快照并关机，最终 `vmrun list` 为 `Total running VMs: 0`。
- **D7/T08**：`journalctl -k -b -1 -n 60 --no-pager` 直接与管道均 rc=0、60 行、stderr 为空；对照 `-n 200` 可见 200 行，确认 `-n 60` 上限生效；`--list-boots` 显示 2 个连续 boot。
- **D9/T10**：`ls -l /var/log/` 与 `du -xh --max-depth=1 /var/log` 的 `head -20` 组合 rc=0、29 行；root `du` rc=0/9 行/0 深度违规；uid1000 `du` 因 `/var/log/private` 权限拒绝 rc=1（盲区，已记录），输出仍限 9 行；`auditctl` 仍缺失（盲区）。
- **D14/T15**：两条 `find` 均执行 `-maxdepth 4 -xdev`；SUID 查询 rc=0、13 行、0 深度违规；世界可写查询 rc=0、0 行；`/var/www` 不存在（环境限制）；普通用户 `sshd -T` 因 `/run/sshd` 权限失败的既有盲区保留。
- **T16/脱敏**：11 行合成样本经 `redact` 后 5 条 allow/deny 配置全部脱敏（含 `AllowUsers bob`→`AllowUsers <redacted>`），11 个占位符；原始值 0 命中、合成哨兵 0 命中；root 与普通用户一致。
- **T17**：受限 PATH 缺工具、timeout rc=124、250→120 行截断等前轮证据保留；本轮确认 D7/D9/D14 不再使用无界形式。
- **证据**：`stage12-linux-fix2-retest/out/vm-out/retest-user.txt`、`retest-root.txt`；VM 恢复记录 `stage12-linux-fix2-retest/out/vm-restore.txt`。测试脚本首次 `printf` 参数拼装产生 harness 警告，修正后已重跑；最终证据无该警告，不属于 SKILL 缺陷。
- **保留边界**：T01 未重新执行完整 D1–D14 端到端，仍为部分通过；T02–T06、T11–T14、T18 的夹具/环境限制未在本轮改变；T15 的 `/var/www` 与普通用户 `sshd -T` 盲区、T10 的 `auditctl` 缺失均保留。整体仍为部分通过，未全量 PASS。

---

*状态：部分通过（2026-12-26 Ubuntu 24.04.3 LTS 首轮只读实测 + 同日 4 项修复聚焦回归；7 项通过、11 项部分通过、0 项失败；未全量 PASS）。*

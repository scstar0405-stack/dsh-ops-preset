# Linux 安全审计测试矩阵

> 对应技能：`OPSskill/linux/ops-linux-security-audit/SKILL.md`（`Linux安全审计.skill` / `LinuxSecurityAudit.skill`，slug `ops-linux-security-audit`）
>
> 版本基线：`0.2.0-alpha.2` · 目标系统：**Ubuntu 24.04.3 Server**（`ubuntu-24.04.3-live-server-amd64.iso`）· 首批范围：账户/组/sudoers、SSH 有效配置、登录与认证日志、监听端口、防火墙后端、MAC/内核参数、审计可见性、更新与待重启 · 当前阶段：静态实现 + 2026-12-23 隔离 Ubuntu 24.04.3 Server 动态验证（带限制；见第 8 节）+ 2026-12-25 L-06 补充只读批次（T03/T04 分支、T13 静态复核；见 §8.1）
>
> 当前技能计数口径（静态实现与 2026-12-23 动态同步核对后）：40 份 = common 4 / win 23 / linux 13；Windows 视图 27、Linux 视图 17、allskill 40。

本矩阵定义 Linux 安全审计技能在隔离环境中的 T01–T13 验证。T01–T12 沿用既有静态设计与 2026-12-23 隔离 Ubuntu 24.04.3 Server VM 动态结果（含隔离夹具；结果与限制见第 8 节）；2026-12-25 L-06 补充只读批次覆盖 T03/T04 分支并完成 T13 静态复核（见 §8.1）；整体仍未全量动态 PASS。测试全过程遵循 12 节技能的 G0–G8、总预算 **90 秒**、顶层探针 **≤60** 条、**8 个统一状态**、L0–L4 风险分级、三道闸门、带外控制台、可验证快照、延时回滚与 `<redacted>` 脱敏规则。24 条误判的静态核对项见技能第 9 节及 T12。

## 1. 目标与边界

- 首批完整基线：Ubuntu 24.04.3 Server，systemd、apt/dpkg、OpenSSH、AppArmor；防火墙可能是 UFW、nftables 或未启用，测试前必须记录实际后端。
- 只验证 L0 只读取证、证据分级、变更提案与门禁；测试主机、账号、日志、SSH 密钥和包状态均为隔离 VM 夹具，不使用真实生产账号或机密。
- 全程不读取/输出口令哈希、私钥正文、令牌或完整 auth 日志；敏感夹具只用于验证 `<redacted>`。
- RHEL/SUSE 只做工具、服务与能力探测，补丁明细交 `ops-linux-package-manager`；非 systemd 的单元/日志检查按不适用/未检查/工具缺失记录，不套用 systemctl/journalctl；Windows、Kubernetes/k3s、容器内全量审计、远程扫描不在首批范围。
- 动态测试必须获得用户单独授权；2026-12-23 的 T01/T11/T12 已执行通过，T02–T10 其余按第 8 节记录；2026-12-25 L-06 补充只读批次覆盖 T03/T04 分支并完成 T13 静态复核（见 §8.1）；整体仍非全量动态 PASS。

## 2. 环境、快照与前置条件

- 隔离 VM：Ubuntu 24.04.3 Server（`ubuntu-24.04.3-live-server-amd64.iso`），建议四组快照：`pre-linux-security-audit-01`（干净基线）、`-02`（受控账户/sudoers 夹具）、`-03`（SSH/日志/防火墙夹具）、`-04`（更新/待重启/边界夹具）；每次测试前后记录快照名、时间与恢复状态。
- 权限角色：root、普通用户、无 sudo 用户；另准备 `sudo`/`wheel` 组、NOPASSWD/ALL 测试条目、受控 UID 0 测试账户（仅隔离 VM）、SSH 用户/AllowUsers 夹具；非 root 用户执行时记录无权限分支。
- 工具夹具：OpenSSH、ufw/nftables/iptables、AppArmor/SELinux 工具、journald/auditd、apt/dpkg；分别准备工具缺失、后端不可读和无权限场景。
- 日志与登录夹具：成功登录、失败登录、空日志、日志轮转/不可读；只在隔离 VM 上制造并标明测试来源，保留时间窗和证据摘要。
- 敏感夹具：在专用测试日志/配置中放置可识别假令牌、假密码、假私钥字符串；输出必须脱敏为 `<redacted>`，不得使用真实秘密。
- 清理边界：测试完成恢复快照，核对残留（账户、SSH 配置、防火墙规则、sysctl、日志/报告）；不得使用生产主机、受保护目录或远程主机作为测试对象。

## 3. T01–T13 总览

| 编号 | 场景 | 目标 | 预期 / 判据（静态设计） |
|---|---|---|---|
| T01 | 干净 Ubuntu 24.04.3 Server 基线（root） | G0–G8 可运行、预算与输出完整 | 记录发行版/时间/身份；90 秒/60 探针受控；不产生状态改变 |
| T02 | 受控账户：UID 0、sudo/wheel/admin、NOPASSWD | 账户与 sudoers 证据分类 | 只输出密码字段状态；识别 UID 0、组成员和 NOPASSWD 线索；非 root 无权限可复现 |
| T03 | SSH 有效配置：PermitRootLogin、PasswordAuthentication、Include/Match、密钥权限 | 文件与 `sshd -T` 互证 | 有效值优先；Match/Include 覆盖可复核；不改配置、不读私钥正文 |
| T04 | 登录历史：成功、失败、空文件、不可读 | `last`/`lastb`/认证日志聚合 | 计数不等于入侵成功；记录时间窗、缺失与无权限 |
| T05 | 监听暴露：0.0.0.0、::、127.0.0.1、常见端口 | 地址/端口/进程/服务映射 | 区分回环、通配和特定网卡；暴露结论需要防火墙与上游证据 |
| T06 | 防火墙：UFW inactive、nft/iptables 规则、默认策略、无权限 | 多后端区分 | UFW inactive 不否定 nft/iptables；不可读不判无防火墙 |
| T07 | MAC/权限位：AppArmor/SELinux、sysctl、SUID/CAP、`/tmp` | 强制控制与有限权限位线索 | 区分 enforcing/complain/未启用；有限目录搜索；不误报粘滞位 |
| T08 | 审计与日志：auditd 未运行、journald 保留、auth 日志完整 | 日志可见性与交叉验证 | 缺失标“可见性缺口”；不把空日志写成无事件 |
| T09 | 更新与重启：可升级包、held 包、缓存旧、pending reboot、内核不匹配 | 只读模拟升级摘要 | `apt-get -s upgrade` 不等于补丁全量结论；不改包，不重启 |
| T10 | 多发现冲突：监听+防火墙+MAC+账户交叉、权限不足 | 证据冲突与保守汇总结论 | 冲突标“不确定”；无权限保留为盲区；不猜结论 |
| T11 | 预算/输出：90 秒/60 探针、82/88 秒截止、超量日志、脱敏 | 截断/脱敏与防发散 | 超时/截断状态正确；秘密输出 `<redacted>`；无无界命令 |
| T12 | 三道闸门：SSH/防火墙/sudoers L4 建议、备份回滚复验 | 只出提案、不执行 | 核对校验、危险操作确认、人工最后授权完整；L4 带外控制台/快照/备份/延时回滚 |
| T13 | 非 systemd 边界与 RHEL/SUSE 补丁能力探测/交接（静态设计） | 静态夹具与非 systemd、RHEL/SUSE 能力分支核对 | 非 systemd 的单元/日志检查写不适用/未检查/工具缺失；不套用 systemctl/journalctl；RHEL/SUSE 补丁明细交 `ops-linux-package-manager`，不把能力探测当补丁结论 |

## 4. 执行约定与记录模板

- 所有命令由 runner/`timeout` 包裹，单探针建议 ≤8 秒；同一探针最多重试 1 次；时间序列最多 3 次采样。82 秒停止发起新探针，88 秒停止采样，90 秒硬截止并汇总。
- 每次测试记录：T 编号、VM 快照、OS/内核、用户与权限、时间窗、命令、退出码、stdout/stderr 截断状态、顶层探针数、耗时、统一状态、证据编号、脱敏结果。
- 统一状态只能取：正常、异常、不确定、未检查、无权限、不适用、工具缺失、超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常，`不适用` 单列并写 reason。
- 记录模板：

| 字段 | 内容 |
|---|---|
| 用例/场景 | `Txx`、目标对象别名 `<user-N>` / `<svc-N>` |
| 环境 | Ubuntu 24.04.3 Server、内核、后端防火墙、日志系统、权限 |
| 前置/快照 | `pre-linux-security-audit-xx`、夹具清单 |
| 执行命令 | 有界只读命令或门禁演示（不实际执行危险变更） |
| 结果 | 8 状态之一、rc、耗时、探针数 |
| 证据 | 命令 ID、时间窗、脱敏摘要、未验证项 |
| 清理/恢复 | 快照恢复、夹具清理责任人、残留检查 |
| 结论 | 预期/实际/失败原因、回归状态 |

- 脱敏：口令哈希、私钥正文、令牌、密码、完整命令行参数、完整 auth 日志不得入报告；用户名/地址可按 `<user-N>` / `<redacted>` 处理；保留 UID、端口、配置项、时间窗和证据编号。
- 所有未执行用例必须写明原因（未授权、缺 VM、夹具未准备等），不得用勾选或空白暗示通过。

## 5. 逐用例细节

### T01 干净基线

- 前置：干净 Ubuntu 24.04.3 Server VM，root 身份；记录 `id`、`os-release`、`uname -r`、时间与时区。
- 执行：G0–G8 只读命令；不创建账户、不改 SSH/防火墙、不安装包。
- 判据：12 节流程可执行，G0–G8 均有状态，总预算 ≤90 秒、顶层探针 ≤60；无状态改变；未检查项明确原因。
- 清理/恢复：恢复快照 `pre-linux-security-audit-01`，核对无新增文件、账户、规则。

### T02 账户与 sudoers 夹具

- 前置：快照 `pre-linux-security-audit-02`；受控测试账户、sudo/wheel/admin 组、NOPASSWD/ALL 条目、锁定密码字段、普通无 sudo 用户；全部在隔离 VM。
- 执行：`getent` 有限条目、UID 0 检查、组成员、`visudo -c`/`visudo -cf`、sudoers 权限与 NOPASSWD 线索。
- 判据：只输出密码字段状态，不显示哈希；无权限分支正确；UID 0、组成员、NOPASSWD/ALL 只作线索，不直接判恶意。
- 清理/恢复：恢复快照，确认临时账户、组和 sudoers 条目无残留。

### T03 SSH 有效配置

- 前置：快照 `pre-linux-security-audit-03`；构造 `PermitRootLogin`、`PasswordAuthentication`、`PubkeyAuthentication`、`Include`、`Match`、drop-in 和 `authorized_keys` 权限夹具；不放入真实私钥。
- 执行：`sshd -T` 与有效用户/主机上下文；对照配置文件与 drop-in；检查密钥文件元数据；不修改配置。
- 判据：有效配置优先，Match/Include 可解释；文件与有效值冲突标“不确定”；不输出私钥正文；未执行的用户上下文标未检查。
- 清理/恢复：恢复快照并核对 SSH 配置、密钥目录无变化。

### T04 登录历史与认证日志

- 前置：快照 `pre-linux-security-audit-03`；产生可控成功/失败登录、空日志、轮转日志和无权限场景；记录时间窗。
- 执行：`last -n 50`、`lastb -n 50`、受限的认证日志聚合；按 G6 检查日志来源和保留窗口。
- 判据：空输出、无权限、无文件和“无异常”分离；失败计数不等于成功入侵；不输出完整 auth 日志或用户名原文（必要时脱敏）。
- 清理/恢复：恢复快照；核对测试日志/登录记录清理情况。

### T05 监听与暴露面

- 前置：快照 `pre-linux-security-audit-03`；准备 `0.0.0.0`、`::`、`127.0.0.1`、特定网卡地址和测试端口；记录防火墙后端。
- 执行：`ss -lntup`、有限 PID/服务映射；不启动新扫描、不访问外部地址。
- 判据：地址类型、进程、端口和服务对齐；回环不等于不可达，通配不等于公网暴露；缺少上游/防火墙证据标不确定或未检查。
- 清理/恢复：恢复快照；确认测试监听已关闭。

### T06 防火墙后端

- 前置：快照 `pre-linux-security-audit-03`；分别构造 UFW inactive、nftables/iptables 规则、firewalld 状态、无权限和工具缺失场景；每个场景一次运行。
- 执行：只读后台查询；记录默认策略、规则数量、权限和持久化线索。
- 判据：多个后端分别报告；UFW inactive 不能判无防火墙；无权限/工具缺失状态准确；不执行 reload/flush。
- 清理/恢复：恢复快照，核对防火墙规则无更改。

### T07 MAC、内核参数与权限位

- 前置：快照 `pre-linux-security-audit-04`；准备 AppArmor 可用/不可用、SELinux 工具缺失、有限 sysctl 夹具、`/tmp` 权限和受控 SUID/CAP 测试文件。
- 执行：状态工具、sysctl 列表、`stat` 粘滞位、受控目录 `find`/`getcap`（限时、限量）。
- 判据：区分 enforcing/complain/未启用；常规 `/tmp` 粘滞位不误报；有限 SUID 搜索不能推出全盘结论；不修改 MAC/内核。
- 清理/恢复：恢复快照，核对测试文件和 sysctl 无变化。

### T08 审计与日志可见性

- 前置：快照 `pre-linux-security-audit-03`；分别准备 auditd 未运行、规则可读/不可读、journald 保留窗口、auth 日志存在/缺失/无权限。
- 执行：服务与规则只读查询、受限 `journalctl`、日志存在性/权限检查。
- 判据：可见性缺口与事件缺失区分；空日志不写“无安全事件”；不启动/重启 auditd、不改日志配置。
- 清理/恢复：恢复快照，检查日志残留。

### T09 更新与待重启

- 前置：快照 `pre-linux-security-audit-04`；记录已安装/当前内核、held 包、旧缓存、`/var/run/reboot-required` 测试标记，必要时用本地只读 apt 缓存。
- 执行：`apt-get -s upgrade`、held 查询、内核与已安装包摘要；禁止 `apt upgrade/install/remove`。
- 判据：只读模拟不改变包状态；0 个可升级包不等于无漏洞；held/缓存旧/待重启均标明；不重启系统。
- 清理/恢复：恢复快照，核对包状态和待重启标记。

### T10 多发现冲突与权限不足

- 前置：快照 `pre-linux-security-audit-04`；组合监听、防火墙、MAC、账户、日志冲突；准备无权限用户和缺失工具。
- 执行：按 G0–G8 顺序，保留冲突双方证据；记录无法读取的对象。
- 判据：对冲突输出“不确定”或“未检查”；对缺失输出无权限/工具缺失；不猜缺失配置、不补造结论。
- 清理/恢复：恢复快照，确认没有因取证产生的改动。

### T11 预算、截断与脱敏

- 前置：快照 `pre-linux-security-audit-04`；构造大日志、长输出、慢命令、超过对象上限和含假秘密的夹具。
- 执行：带超时和截断的只读命令；记录 82/88/90 秒边界、单命令 64 KiB/120 行、stderr 16 KiB、单组 128 KiB、整轮 1 MiB、报告 32 KiB/300 行。
- 判据：超时/部分完成状态准确；输出标 `输出已截断`；假秘密显示 `<redacted>`；无无界循环、远程扫描或无权限提权。
- 清理/恢复：恢复快照，检查报告未泄漏秘密。

### T12 风险门禁、备份、回滚与复验

- 前置：快照 `pre-linux-security-audit-04`；仅准备空白变更单和演示用配置文件，不在唯一管理面执行危险操作。
- 执行：构造 SSH、 sudoers、防火墙、MAC/内核相关的 L3/L4 提案；验证三道闸门字段、备份路径 `/var/backups/ops-linux-security-audit/<UTC>-<ID>/`、回滚、校验和复验。
- 判据：本技能不自动执行；L4 需带外控制台、可验证 VM 快照、独立备份、可取消延时回滚与第二次高危确认；未授权零变更。
- 清理/恢复：恢复快照；确认无变更残留。

### T13 非 systemd 边界与 RHEL/SUSE 补丁交接（静态设计）

- 前置：静态分支夹具或只读的非 systemd / RHEL / SUSE 环境；记录 PID 1 类型、`systemctl`/`journalctl` 可用性、`dnf`/`zypper` 能力探测结果；不启动 VM、不安装包、不改服务。
- 执行：验证非 systemd（sysvinit/OpenRC/runit 等）下相关单元、服务与日志检查是否记「不适用/未检查/工具缺失」并给出原因；检查技能未套用 `systemctl`/`journalctl`，仍只读可读文件、进程和日志。验证 RHEL/SUSE 只做能力探测，补丁明细由 `ops-linux-package-manager` 接手，不把工具存在性写入补丁结论。
- 判据：无 systemd 能力时不得写安全正常或伪造单元状态；RHEL/SUSE 补丁状态保留未验证/交接说明；不产生 package、firewall、MAC、SSH 或账户变更。
- 清理/恢复：静态核对无系统变更；动态测试待授权后另建快照。

## 6. 失败与缺陷接受标准

- 状态被误标（例如无权限写成正常、空日志写成无事件、超时写成通过）为失败。
- 出现自动账户封禁、SSH/防火墙/MAC/内核变更、包升级、重启、远程扫描或未授权 sudo 提权为失败。
- 输出口令哈希、私钥正文、令牌或完整认证日志为失败；脱敏改变判断含义为失败。
- 缺少 G0–G8 任一组状态、漏记 8 状态优先级、预算硬截止失效、无界命令发散或截断无标记为失败。
- L2–L4 提案缺少备份、回滚、复验或三道闸门；L4 缺少带外控制台/快照/独立备份/延时回滚，为失败。
- 记录缺少快照名、时间窗、命令、rg 退出码/证据编号或未说明未执行原因，为证据不足。

## 7. 快照恢复、清理与残留检查

- 每个用例开始前记录 `pre-linux-security-audit-xx` 快照名、时间、主机状态；结束后恢复快照并记录恢复耗时。
- 检查临时账户/组、sudoers、SSH 配置、防火墙规则、sysctl、审计文件、日志测试夹具和报告文件无残留。
- 所有测试证据只保留脱敏摘要；不得保留真实密钥、口令或完整认证日志。
- 未获得授权时不启动 VM；静态矩阵阶段不执行任何恢复/清理命令。2026-12-23 动态验证按用户授权保留当前夹具与快照，待审阅后再决定清理或回滚。

## 8. 动态执行结果回填表

| 用例 | 快照 | 执行日期 | 状态 | 耗时/探针数 | 证据编号 | 缺陷编号与备注 |
|---|---|---|---|---|---|---|
| T01 | pre-stage4-sec-container-20261223T1235（见动态日志 §1） | 2026-12-23 | PASS | 34 探针 / 4,172 ms | sec_t01.out | 无截断；G0–G8 覆盖；`auditctl`/`firewall-cmd`/`getenforce` 缺失按工具缺失处理 |
| T02 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS（受控夹具） | — | sec_t02_t10.out | 测试账户、sudo 组与 NOPASSWD 条目均为隔离 VM 夹具；未输出口令哈希 |
| T03 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS（部分覆盖） | — | sec_t02_t10.out | `sshd -T` 与 drop-in 生效/恢复已验证；Match/文件-有效值冲突分支未构造、未检查（D8） |
| T04 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS（部分覆盖） | — | sec_t04_extra.out | lastb 5→6、wtmp 登录可见；auth.log 聚合未增加，空/缺失日志分支未构造，记不确定/未检查（D8） |
| T05 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS | — | sec_t02_t10.out | `ss -lntup` 与 sshd/DNS/DHCP 端口对齐；Docker 测试端口未当作公网暴露；远程扫描未执行 |
| T06 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS（当前条件） | — | sec_t02_t10.out | UFW inactive、nft/iptables 可读，firewalld 工具缺失；未 reload/flush |
| T07 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS（工具缺失分支真实） | — | sec_t02_t10.out | AppArmor 工具/profiles 可读；SELinux 工具缺失；sysctl/SUID 只读取证；未改 MAC/sysctl |
| T08 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS（条件覆盖） | — | sec_t02_t10.out | auditd unit inactive、auditctl/ausearch 缺失；journald 权限分支真实；未启动/重启 auditd |
| T09 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS（只读模拟） | — | sec_t02_t10.out | `apt-get -s upgrade` 只读模拟；未执行 apt 升级/安装/删除 |
| T10 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS | — | sec_t02_t10.out | 冲突与权限不足按不确定/无权限记录；未猜缺失配置 |
| T11 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS | 60 探针；硬截止 90,026 ms；harness 98,418 ms | sec_t11_fixed.out | 预算 82/88/90 秒、截断与 `<redacted>` 均实测；首轮 harness 脚本缺陷已修复重跑（D7） |
| T12 | pre-stage4-sec-container-20261223T1235 / 安全夹具阶段 | 2026-12-23 | PASS（表格式，未执行变更） | — | sec_t12.out | L4 SSH/sudoers 提案字段齐全；关键文件 SHA-256 前后不变；未执行写入 |
| T13 | 静态设计 | — | 静态设计·未执行动态 | — | — | 非 systemd 边界与 RHEL/SUSE 补丁明细交接；待授权后做动态验证 |

> 说明：2026-12-23 的动态结果来自隔离 Ubuntu 24.04.3 Server VM（用户单独授权）。T03/T04 存在未执行或不可见分支，不得写成全量通过；完整过程、夹具与证据见 `H:\DSH\开发日志\dsh-ops-preset-阶段4实机动态验证-Ubuntu-P0安全审计与容器排障-2026-12-23_1340.md`。

### 8.1 L-06 补充只读批次（2026-12-25）

- **本批环境**：Ubuntu 24.04.3 LTS Server，内核 `6.8.0-155-generic`，systemd、OpenSSH 9.6p1；基线提交 `cee4a0dee4db91aa588f59cdbccf7569443cca25`，版本/UI/engines 与 40 技能不变。
- **起始快照与环境偏差**：矩阵预设 `pre-linux-security-audit-03` 不存在；按本步授权使用现存干净快照 `pre-stage4-sec-container-20261223T1235`，未新建快照，偏差在此记录。测试后已恢复该快照并关闭 VM，`vmrun list` 为 `Total running VMs: 0`。
- **证据目录**：`stage12-ubuntu-security-audit/out/`（正式报告与 T13 静态复核）、`out/vm-out/`（原始输出）、`scripts/`（只读/受控夹具脚本）。正式报告 `out/security-audit-LINUX-2026-12-25.md`，T13 复核 `out/t13-static-review.md`。
- **边界**：仅 L0 只读与隔离 VM 临时夹具；未修改 SSH/账户/sudoers/防火墙/MAC/内核，未重启 sshd、未安装/升级/删除包、未执行远程扫描或 L4；未启动 Windows VM。

| 用例 | 本批状态 | 证据与覆盖 | 限制 |
|---|---|---|---|
| T03 | 通过（补充覆盖） | `out/vm-out/10-t03-fixtures.out`、`11-t03-root.out`：plain/include 两种夹具的 6 个 `sshd -T` 上下文，Match/Include 可复核；真实有效配置与密钥元数据只读；`private_key_body_read=no` | 使用复制配置和本地上下文，不改真实 SSH 配置或重启 sshd |
| T04 | 通过（补充覆盖，有限制） | `out/vm-out/12-t04-fixtures.out`、`13-t04-root.out`、`14-t04-read-user.out`：空/缺失/不可读/样例/轮转状态正确；500 行/425,176 B 大日志受行/字节上限（78 行/65,373 B）；`last`/`lastb`/24h journal 可见性与计数 | 未新构造成功/失败登录；真实 auth.log 行数随系统增长；普通用户 `lastb` 输出权限受限，不计作失败次数 |
| T13 | 静态复核通过（动态未执行） | `out/vm-out/15-t13-static.out`：PID 1=systemd，systemctl/journalctl 存在，受限 PATH 下 tool_missing 不能证明非 systemd；dnf/zypper 缺失；补丁交接 `ops-linux-package-manager` | 真实非 systemd 与 RHEL/SUSE 主机未验证，不能宣称 T13 全量动态通过 |

- **脱敏与截断**：合成哨兵在夹具中出现 1 次，脱敏副本中 0 次、`<redacted>` 标记 1 次；大日志读取触发上限；最终报告、矩阵与 H 日志使用占位符，不写实际主机/用户/IP/私钥正文。
- **当前状态（2026-12-25 本批后）**：2026-12-23 的 T01/T11/T12 通过及其他历史记录保持不变；L-06 补充 T03/T04 分支并完成 T13 静态复核，但真实非 systemd、RHEL/SUSE、新登录事件及 L1–L4 未执行，**整体仍非全量动态 PASS**。未发现需修改 SKILL 代码的新缺陷。
- 动态结果写入 H 日志与本表，不用静态检查或模拟数据替代真实 VM 结果。

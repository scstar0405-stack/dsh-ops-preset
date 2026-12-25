---
name: ops-linux-package-manager
description: "Linux 软件包管家（Ubuntu 24.04.3 Server 首批验证基线；RHEL/Fedora/Rocky 的 dnf/rpm 与 SUSE/openSUSE 的 zypper/rpm 只读分支为静态设计、待对应 VM 验证）：面向 Linux 主机的软件包事务锁、包数据库与半配置状态、仓库/密钥信任、依赖闭包、版本/架构/pin、更新历史、内核/重启影响与安装/升级/降级/卸载前门禁；按 G0–G8、90 秒总预算、60 条顶层探针、8 个统一状态执行；任何软件包安装/升级/降级/卸载、元数据刷新、hold/pin、仓库或密钥、锁修复与重启动作都按 L1–L4 与三道闸门处理，固定带外控制台、可验证 VM 快照与可取消延时回滚。仅在用户点名 Linux软件包管家.skill / LinuxPackageManager.skill / ops-linux-package-manager，或遇到 apt/dpkg 锁、包数据库损坏、半配置、源/签名、依赖冲突、版本/pin、更新/升级风险，或 dnf/rpm、zypper/rpm 的包状态/仓库/锁/可更新查询问题时加载正文。"
---

# Linux 软件包管家（ops-linux-package-manager）

## 这是什么

这是一份 **Linux 主机软件包事务、仓库与依赖状态的只读取证和变更前评估技能**，首批完整动态基线为 **Ubuntu 24.04.3 Server（apt + dpkg）**；DNF/RPM 与 ZYPP/RPM 的只读分支见 §3.2/§3.3（当前为静态设计，待对应发行版 VM 验证）。它回答「这次安装/升级/降级/删除为什么失败、谁持有锁、包数据库是否完整、依赖闭包会动到哪些包、候选版本和 pin 从哪里来、仓库和签名是否可信、上次事务与当前状态是否一致、是否安装了新内核但还没重启，以及动手前必须备份、回滚和复验什么」。它只把任何写入或重启作为按 L1–L4 分级的提案交给人来授权。

- **加载即 L0**：`apt-cache policy/depends/rdepends`、`dpkg-query`、`dpkg --audit`、`grep /etc/apt/sources.list*`、日志尾部、`systemctl show`、`journalctl` 等只读查询与报告生成免再次确认；所有命令都必须带超时、数量上限和脱敏。
- **`apt-get update` 不是 L0**：它刷新 `/var/lib/apt/lists` 并可能与后台自动更新竞争；本技能在诊断阶段只读取现有缓存和元数据，不改仓库索引、不清缓存、不运行真实安装。
- **以完整状态和版本为准**：`dpkg -l` 的首字母、包名或单个版本号不足以证明状态；判定使用 `Package + Architecture + Version + 完整 Status + 来源/候选（如有）`，半配置、配置保留和未安装必须分开。
- **先证据后归因**：锁文件存在不等于事务正在运行，`apt-get update` 失败不等于包损坏，未满足依赖不等于某个仓库单独损坏，安装新内核包不等于正在运行的内核已改变；至少两个独立证据交叉验证。
- **仓库与信任不自动修复**：不自动 `apt-get update`、不自动导入签名 key、不修改 `signed-by`、不执行 `rm` 删除锁、不 sudo 提权。源/密钥、pin 与 `apt.conf.d` 的变更属于 >L0，走 `ops-change-safety`。
- **不跨发行版套命令**：先按 G0 的 `ID`/`ID_LIKE` 选择 apt/dpkg、dnf/rpm 或 zypper/rpm 分支；Ubuntu/Debian 是完整动态基线，DNF/RPM 与 ZYPP/RPM 按 §3.2/§3.3 执行实际只读查询（当前为静态设计，待对应发行版 VM 验证）。RPM 系上不把 apt/dpkg 命令当证据，也不把未验证分支写成完整结论。
- **变更不自动执行**：包安装/升级/降级/卸载、批量 `autoremove`、`dpkg --configure -a`、仓库/密钥、锁修复、强制参数、系统升级和重启都只是 L2–L4 提案，默认停在待确认状态。
- **无证据不写正常**：无权限、工具缺失、超时或部分完成、未检查、不适用和不确定必须单独保留；空输出不能当作「没有问题」。

交付物：`package-manager-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 用 `LINUX` 或主机标签）。报告模板见第 8 节。

**职责边界**：本技能不替代 `ops-linux-host-triage` 的 14 维全机体检（D13 只做包管理与补丁快照），不替代 `ops-linux-disk-clean` 的容量/inode/缓存清理，不替代 `ops-linux-service-manager` 的 unit 修复，不替代 `ops-linux-net-rescue` 的仓库网络修复，也不替代 `ops-change-safety` 的变更审批。它聚焦软件包事务、仓库信任、包数据库/依赖、版本/pin、历史与变更前门禁；涉及服务器硬件、进程控制、服务配置、磁盘或网络故障时，转交对应技能后在本技能补包管理证据。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–H>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 包状态正常** | 目标包已完整安装，依赖与候选状态符合用途 | G0 环境、G3 `dpkg-query` 完整状态/`dpkg --audit`、G4 依赖/候选、G6 自动更新与重启状态 | 给出证据窗口与未读项；不因单次空输出写全机正常 |
| **B. 事务持锁或并发** | apt/dpkg 正在运行，或锁被持有导致操作失败 | G1 锁文件元数据 + 活跃进程 + 单元状态；必要时 `fuser`/日志 | 区分活跃与陈旧锁；不删锁；建议等待或按 L2/L4 门禁处理 |
| **C. 包数据库或半配置异常** | `dpkg --audit`、半配置、缺依赖、状态数据库冲突 | G3 `dpkg --audit`、完整 `Status`、`apt-get check`、G5 中断事务日志 | 只读定位损坏条目；修复/重配置按 L3/L4 提案并先备份/快照 |
| **D. 仓库、源或信任异常** | 源不可达、签名无效、密钥缺失、pin/优先级错误 | G2 源/密钥/pin 元数据、G5 `NO_PUBKEY`/`EXPKEYSIG`/Hash Sum 等日志、G4 候选来源 | 不自动换源或导入 key；网络故障转 `ops-linux-net-rescue` |
| **E. 依赖或关键包冲突** | 安装/删除会破坏依赖闭包或影响关键包 | G4 `apt-cache depends/rdepends`、`apt-get -s`、G3 Essential 包、G7 影响复核 | 给闭包和级别；关键包/批量/`--force-*` 按 L4 处理 |
| **F. 版本、架构或 hold/pin 异常** | 候选版本、架构、hold/pin 与预期不一致 | G3 已装版本/架构、G4 `apt-cache policy` 与 preferences、G6 `apt-mark showhold` | 区分有意策略与故障；不改 pin/hold，先解释候选与优先级 |
| **G. 历史、内核或重启影响** | 更新历史与当前状态矛盾，或已装新内核/库但尚未生效 | G5 dpkg/apt 日志与事务、G6 运行内核 vs 已装内核、reboot 标记与 needsrestart 线索 | 不自动重启；给影响范围和 L4/带外门禁建议 |
| **H. 证据不足或未定因** | 关键组无权限、工具缺失、超时、跨发行版或证据冲突 | 状态表含无权限/工具缺失/超时或部分完成/未检查/不确定 | 写清盲区与补证路径；保持只读，不猜命令或版本 |

**判定顺序**：先 G0（发行版、包管理器、工具和权限），再 G1（事务锁与活跃进程），G2 看源/信任/pin，G3 看包数据库和完整状态，G4 看依赖闭包/候选/关键包，G5 查历史与错误日志，G6 看自动更新、hold/pin、内核重启，G7 交叉验证和影响，最后 G8 汇总。**单个组不足以给结论**；包状态数据库与日志冲突、锁状态不清、跨发行版或关键包风险时，写「不确定」或「不适用」，不要用猜测填空。

**没有发现异常的成立条件**：G0 已确认适用发行版分支（APT/DNF/ZYPP）、对应工具与权限；G1 无活跃事务或已说明陈旧锁；G2 该分支的仓库/源与信任元数据可读且没有签名错误线索；G3 该分支的完整包状态和必要检查已读（APT 为 dpkg 状态/audit/check，RPM 系为 rpm 查询与缓存查询）；G4 对目标包的依赖/候选已核对（目标存在时）；G5 在目标涉及失败时已检查可用日志；G6 内核/重启/更新状态已核对；G7 证据无冲突；每个「不适用」都有原因（例如无该分支、无 systemd、无缓存日志）。少一项只能写「未发现异常线索」，不得写成「系统软件包没有问题」。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 统一状态（每个子项、每组和总报告都要标）

| 状态 | 什么时候写 | 典型触发（Ubuntu 24.04.3 Server） | 报告处理 |
|---|---|---|---|
| 正常 | 所需证据充分并与预期一致 | 目标包完整安装、`dpkg --audit` 空且 `apt-get check` 通过、依赖解释一致 | 保留版本、架构、来源、采样时间与未读项 |
| 异常 | 直接证据表明事务/包数据库/仓库/依赖偏离预期 | 活跃锁、半配置包、损坏的依赖、签名失败、关键包被列入移除闭包 | 写影响范围与下一步，不自动执行修复 |
| 不确定 | 证据冲突、样本不足或字段互相矛盾 | 锁文件存在但无活跃进程；候选版本与日志/已装版本不一致；日志为空而无权限 | 保留冲突证据与补证路径 |
| 未检查 | 因时间、顺序或预算未运行 | 剩余预算不足后停止新探针，或非关键组因优先级未查 | 写明原因，例如 `未检查(reason=budget<8s)` |
| 无权限 | 关键路径因权限受限不可读 | 非 root 看不到其它用户的 apt 进程、日志或锁信息；`journalctl` 拒绝访问 | 保留错误摘要，不作正常结论 |
| 不适用 | 对象或特性确实不存在 | RPM 系发行版上的 apt/dpkg 组；无 systemd；无日志文件；无可升级候选 | 写明 reason，例如 `不适用(reason=no_apt)` |
| 工具缺失 | 所需工具缺失且现有只读替代不足 | `apt-cache`/`dpkg-query`/`journalctl`/`fuser` 不在 PATH | 写明实际缺失项，不编造数值 |
| 超时或部分完成 | 命令超时、输出截断或只完成部分样本 | `timeout` 返回 124/137、达到行数上限、82 秒后停止 | 保留局部证据，不把局部当完整正常 |

**汇总优先级**：`异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常`。`不适用` 不参与降级；只有全部必要子项都确实不适用时，对象才总体记为不适用。单个成功命令不抵消失败组；组级状态必须保留。**未验证不等于正常**。

### 2.2 G0–G8 预算表

| 组 | 主题 | 秒 | 顶层探针 | 主要数据源 |
|---|---|---:|---:|---|
| G0 | 发行版、包管理器、权限、工具、范围 | 5 | 4 | `/etc/os-release`、`uname -r`、`id`、apt/dpkg/dnf/zypper 工具存在性 |
| G1 | 事务锁与活跃包管理进程 | 10 | 7 | `/var/lib/dpkg/lock*`、`/var/lib/apt/lists/lock`、`/var/cache/apt/archives/lock`、ps、systemd 单元 |
| G2 | 源、密钥、preferences、列表缓存元数据 | 12 | 8 | `/etc/apt/sources.list*`、`sources.list.d`、`preferences*`、`apt.conf.d`、`keyrings`、`/var/lib/apt/lists` |
| G3 | dpkg 数据库、完整状态、audit、依赖完整性 | 14 | 10 | `dpkg-query`、`dpkg --audit`、`apt-get check`、`/var/lib/dpkg` 元数据、Essential 状态 |
| G4 | 目标包依赖闭包、反向依赖、候选/架构/pin 解释 | 12 | 8 | `apt-cache policy/depends/rdepends`、`apt-get -s`、`dpkg-query` |
| G5 | 软件包事务历史、错误与日志时间线 | 12 | 8 | `/var/log/dpkg.log`、`/var/log/apt/history.log`、`term.log`、journal、时间窗 |
| G6 | hold/pin/自动更新、已装内核、重启与 needrestart 线索 | 10 | 7 | `apt-mark`、systemd timer、`uname -r`、`linux-image-*`、`reboot-required` |
| G7 | 交叉验证、关键包/服务影响、控制前复核 | 9 | 5 | 包身份、来源、依赖、锁/历史冲突、关键包和远程管理面复核 |
| G8 | 汇总、脱敏、报告与停止 | 6 | 3 | 聚合状态、证据、缺口、风险、报告与变更提案 |
| **合计** |  | **90** | **60** |  |

- 总预算 **90 秒**，顶层探针上限 **60 条**；**82 秒后**不再启动新探针，**88 秒后**停止新采样并进入 G8，剩余时间用于汇总与报告。
- 每条独立命令或独立采样块算 1 条顶层探针；组预算不结转，上一组省下的时间不能给下一组无限延长。默认对易变字段做 **3 个样本**（最多 5 个样本或 5 秒）；静态元数据读取不重复采样。
- 所有外部命令由 runner 或 `timeout` 包裹，记录 `rc`、stdout/stderr 是否截断、时间窗、样本数和失败原因；不使用交互式 `apt`、`less`、`watch`、`tail -f` 或任何会等待输入的包管理命令。非交互提示统一 `DEBIAN_FRONTEND=noninteractive`（只用于只读查询或明确获批的变更）。
- 对象上限：目标包最多 **20** 个；依赖/反向依赖各最多 **80 行**；源条目最多 **50** 条；包状态表最多 **200 行**或只读计数；候选版本最多 **20** 个；历史事务最多 **30** 条；单日志源默认 **24 小时、200 行**，扩展最多 7 天并记录理由。
- 关键包识别（只读、用于分级）：`apt`、`dpkg`、`libc6`、`systemd`、`udev`、`initramfs-tools`、`grub-*`、`linux-image-*`、`openssh-server`、`network-manager`、`dbus` 及 `Essential: yes` 的包。存在不确定时按关键/未知处理，不按「普通包」降级。

### 2.3 输出截断与脱敏

| 对象 | 上限/默认 |
|---|---|
| 单条命令 stdout | 64 KiB 或 120 行，先到为准 |
| 单条命令 stderr | 16 KiB 或 40 行，错误摘要另列 |
| 单组输出 | 256 KiB |
| 总证据 | 1 MiB |
| 最终报告 | 32 KiB 或 300 行 |
| 包状态/列表 | 200 行；超出用总数和 TopN 代替 |
| 依赖/反向依赖 | 各 80 行；超出标 `truncated` |
| 源/配置/日志 | 源 50 条；单日志源 24h/200 行；扩展最多 7 天 |
| 候选/历史 | 候选 20；事务 30 |
| 采样 | 默认 3 个样本；最多 5 个样本或 5 秒 |
| 时间预算 | 90 秒 / 60 条顶层探针；82 秒后停止启动新探针，88 秒后停止采样 |

**脱敏规则**：输出、报告与错误摘要使用 `<redacted>`，必要时用稳定占位符（如 `<repo-host-A>`、`<user-A>`、`<proxy-A>`）并记录映射但不外泄。需要脱敏的内容包括主机名、用户名/UID 映射、IP/MAC、带凭据的仓库 URL、代理账号/口令、完整日志中的令牌或签名参数、用户指定的敏感仓库名。**不读取** `/etc/apt/auth.conf*`、`/etc/apt/auth.conf.d/*`、私钥、`/etc/shadow`、浏览器/会话 cookie、shell history 或无关账户数据；不复制密钥环文件内容到报告。包的 `Package`/`Architecture`/`Version`/`Status`、仓库标签、`Signed-By` 路径与必要的公钥指纹可保留用于诊断；需要控制时必须同时显示包名、架构、版本和完整状态。命令行若包含账号、口令或令牌，仅保留脱敏后的必要字段。DNF/RPM 与 ZYPP/RPM 分支还须对仓库文件中的 URL userinfo、代理凭据、令牌和订阅信息脱敏；不读取 `/etc/zypp/credentials.*`、DNF 仓库认证配置或订阅令牌。

---

## 3. G0–G8 只读取证组

> 以下 G0–G8 的命令示例以 Ubuntu/Debian 的 APT 完整基线为主；DNF/RPM 与 ZYPP/RPM 分支的实际只读骨架见 §3.2/§3.3，使用同一套 8 状态、90 秒/60 探针、截断、脱敏与 L0–L4 分级。

### G0 发行版、包管理器、权限、工具、范围

- 系统与时间：`timeout 2s bash -c 'date -Ins; id; uname -sr; cat /etc/os-release'`。
- 发行版/包管理器判定：读取 `ID`、`ID_LIKE`、`VERSION_ID` 与 `uname -r`；确认 `/etc/debian_version` 是否存在；用 `command -v apt-get apt-cache dpkg dpkg-query apt-mark dnf dnf5 rpm rpmdb zypper rpm2cpio needs-restarting` 记录工具存在性。
- 按 `/etc/os-release` 选择分支：Ubuntu/Debian 走 APT（完整动态基线）；RHEL/Fedora/Rocky/Alma 等走 DNF/RPM（§3.2）；SUSE/openSUSE 走 ZYPP/RPM（§3.3）；未知发行版只记录能力探测，不运行任一包管理器命令。不要混用两个包管理器；当前 DNF/RPM 与 ZYPP/RPM 分支为静态设计，待对应发行版 VM 验证。
- 只读工具：`apt-cache`、`dpkg-query`、`dpkg --audit`、`dpkg --verify`（有界目标）、`apt-get -s`（仅模拟）、`apt-mark showauto|showmanual|showhold`、`systemctl`、`journalctl`、`timeout`、`fuser`、`lsof`、`stat`、`find`（仅限已知小目录和 `-maxdepth`）。DNF/RPM 与 ZYPP/RPM 分支只使用 §3.2/§3.3 的缓存/不刷新只读命令。工具缺失要在 G0 和最终状态中保留。
- 目标来源：确认 `TARGET_PKG` 是用户显式给出的包名；包名必须完整精确，不用通配符替代目标。若用户只说「apt 坏了」，不猜目标包，先按事务/数据库组取证并写清目标未指定。
- 只读边界：本组不写文件、不调用 `sudo`、不执行 `apt-get update`/`install`/`upgrade`/`remove`/`autoremove`/`clean`，不读仓库认证文件。

### G1 事务锁与活跃包管理进程

- 锁元数据（存在≠活跃）：`timeout 2s bash -c 'for f in /var/lib/dpkg/lock /var/lib/dpkg/lock-frontend /var/lib/dpkg/triggers/Lock /var/lib/apt/lists/lock /var/cache/apt/archives/lock; do [ -e "$f" ] && stat -c "%n %s %a %U:%G %y" "$f"; done'`。
- 活跃进程：`timeout 3s bash -c 'ps -eo pid,ppid,user,stat,etimes,comm | awk "NR==1 || \$6 ~ /^(apt|apt-get|aptitude|dpkg|dpkg-deb|unattended-upgr|packagekitd)$/" | head -n 21'`；`comm` 可能截断，必要时再按 `pid` 读 `/proc/PID/cmdline`（脱敏）。
- 锁持有者（可选，权限相关）：`timeout 3s bash -c 'fuser -v /var/lib/dpkg/lock /var/lib/dpkg/lock-frontend /var/lib/apt/lists/lock /var/cache/apt/archives/lock 2>/dev/null'`；`fuser` 权限不足时写「无权限」，不推断无锁。
- systemd 单元（如果 G0 确认 systemd 可用）：`timeout 3s systemctl show apt-daily.service -p Id,LoadState,ActiveState,SubState,UnitFileState,ExecMainStartTimestamp`；对 `apt-daily-upgrade.service`、`unattended-upgrades.service` 同样限量读取；不要用 `systemctl start/stop`。
- 判定：活跃 `apt`/`dpkg` 进程 + 锁存在 → 方向 B，记录 PID/开始时间/命令摘要；仅锁文件存在且无活跃进程 → 可能是陈旧锁但**不删锁**，写「不确定」并结合 G5；`fuser` 无权限不能证明陈锁。
- 不要等待锁、不要重试启动第二个 apt/dpkg、不要 `rm` 锁、不要用 `kill`/`pkill` 处理包管理进程。

### G2 源、密钥、preferences、列表缓存元数据

- 仓库定义（只读、脱敏）：读取 `/etc/apt/sources.list` 与 `/etc/apt/sources.list.d/*.list` 的活动行，限制 50 条/200 行；将 URL 中 userinfo、令牌或查询参数替换为 `<redacted>`。`.sources` 文件用 `grep -HnE '^(Types|URIs|Suites|Components|Signed-By|Enabled):'` 只摘取必要字段并脱敏。**不读取** `/etc/apt/auth.conf*`。
- 配置：读取 `/etc/apt/preferences`、`/etc/apt/preferences.d/*` 的 pin 规则（最多 80 行）；检查 `APT::Default-Release`、代理、是否允许不安全仓库等关键设置，但代理 URL 的用户名/口令脱敏。只读文件名/大小/修改时间，不粘贴整目录。
- 列表缓存：对 `/var/lib/apt/lists` 只做有界计数/大小与最新文件时间（`find ... -maxdepth 1 -type f | head`，`stat`），判定是否可能存在旧索引；**不运行 `apt-get update` 来刷新**，候选缺失时写「未检查/不确定」。
- 密钥环：列出 `/etc/apt/keyrings`、`/usr/share/keyrings` 的文件元数据，并结合 `Signed-By` 是否指向存在文件；不自动导入 key、不运行 `apt-key`、不修改权限、不读取私钥。公钥指纹可用 `gpg --show-keys --with-colons <file> | head`，失败记「工具缺失/无权限/不确定」。
- 第三方源与 pin：记录非官方/第三方源、`NotAutomatic`/`ButAutomaticUpgrades`、preferences 与候选关系；不要仅凭「第三方」判恶意，需要证据。
- 签名/抓取错误在 G5 的日志中核对（`NO_PUBKEY`、`EXPKEYSIG`、Hash Sum mismatch、Failed to fetch、404/403）；若日志无权限/为空，不推断源正常。

### G3 dpkg 数据库、完整状态、audit、依赖完整性

- 状态汇总：`timeout 4s bash -c 'dpkg-query -W -f="${Status}\n" 2>/dev/null | sort | uniq -c | head -n 41'`；完整状态解释为 `install ok installed` 等，不以 `dpkg -l` 首字母替代。
- 目标包：`timeout 4s dpkg-query -W -f='${Package}\t${Architecture}\t${Version}\t${Status}\n' "$PKG" 2>/dev/null`；多架构时分别查 `$PKG:amd64`/`:arm64` 或 `dpkg-query -W`；不存在的包记「不适用/未安装线索」，不编造版本。
- 异常条目：`timeout 4s bash -c 'dpkg-query -W -f="${Package}\t${Status}\n" 2>/dev/null | grep -Ev "[[:space:]]install ok installed$" | head -n 101'`；关注 `half-installed`、`unpacked`、`half-configured`、`config-files`（`rc`）等，不要把它们混为同一状态。
- 完整性与依赖：`timeout 4s dpkg --audit 2>&1 | head -n 101`；在无活跃锁/权限允许时再运行 `timeout 4s apt-get check 2>&1 | head -n 121`；若遇到锁或超时，按「异常/超时或部分完成」保留，不用更强命令硬跑。
- 数据库文件元数据：`stat -c '%n %s %a %U:%G %y' /var/lib/dpkg/status /var/lib/dpkg/status-old /var/lib/dpkg/updates`；不要整文件粘贴 `/var/lib/dpkg/status`，不修改 status/status-old/updates。
- Essential/关键包：`timeout 3s bash -c 'dpkg-query -W -f="${Essential}\t${Package}\t${Status}\n" 2>/dev/null | awk -F "\t" "\$1==\"yes\" {print}" | head -n 81'`；用于识别不能作为普通卸载对象的包。
- 包缓存：`/var/cache/apt/archives` 只做有界计数/文件列表（最多 30 行）和 `stat`；缓存中存在旧版本 `.deb` 不等于可回滚，记录用途与权限。
- 禁止 `dpkg --configure -a`、`--remove`、`--purge`、`--force-*`、`apt-get -f install` 和任何锁删除动作；本组只读。

### G4 目标包依赖闭包、反向依赖、候选/架构/pin 解释

- 候选与来源：`timeout 4s apt-cache policy "$PKG" 2>/dev/null`；对目标包和必要时一个相关关键包读取，最多 2 次（80 行上限）。记录已装版本、候选版本、各仓库/优先级来源；候选不是最高版本不自动判故障（可能 pin）。
- 依赖：`timeout 4s apt-cache depends "$PKG" 2>/dev/null | head -n 81`；反向依赖：`timeout 4s apt-cache rdepends --installed "$PKG" 2>/dev/null | head -n 81`。区分 `Depends`、`PreDepends`、`Recommends`、`Suggests`、`Replaces`、`Breaks`、`Conflicts`（如可用），不要把建议依赖当作必需。
- 候选影响模拟：`timeout 8s apt-get -s install "$PKG" 2>&1 | head -n 121`；只在 G0/G1 确认无活跃事务、无锁冲突后进行，输出作为**本地模拟**证据，不当作实际下载或真实解析。需要删除关键包、引入大量包或输出被截断时写「异常/未检查」，并按 L4 风险提示。
- 关键包/服务影响：将闭包与第 2.2 节关键包集合、`Essential: yes`、反向依赖交叉；疑似会移除 `openssh-server`/网络/系统核心包时，不从本机直接执行，转 L4 并准备带外控制台/快照。
- 多架构：记录 `$PKG:amd64`/`:arm64` 的实际架构；多架构允许/禁止与 foreign architecture 只读检查（`dpkg --print-foreign-architectures`），不要在诊断中改。
- pin/preferences：把 G2 的 `Pin-Priority`、`APT::Default-Release` 与候选解释关联；候选为空可能是 lists 未刷新、源不可达或 pin 排除，需在 G7 交叉后写不确定。
- 不安装、不下载、不执行 `apt-get download`、不改 pin、不运行 `apt-get update` 来「验证」候选。

### G5 软件包事务历史、错误与日志时间线

- 时间基：统一系统时区、时间戳和采样窗口；日志默认最近 **24 小时**，单次最多 **200 行**；扩展到 7 天要写明理由和截断情况。
- 日志元数据：`ls -lt /var/log/dpkg.log* /var/log/apt/history.log* /var/log/apt/term.log* 2>/dev/null | head -n 21`；只读取已有可读文件，不 `zgrep` 无边界地全量解压。
- 事务日志：`timeout 2s bash -c 'tail -n 120 /var/log/dpkg.log 2>/dev/null'`；`timeout 2s bash -c 'tail -n 120 /var/log/apt/history.log 2>/dev/null'`；只保留相关时间段与包摘要。
- 错误线索：`timeout 3s bash -c 'tail -n 200 /var/log/apt/term.log 2>/dev/null | grep -Ei "error|failed|NO_PUBKEY|EXPKEYSIG|Hash Sum mismatch|404|403|Could not|unmet" | tail -n 80'`；同时注意截断和轮转。
- journal：在 G0 确认可用后，`timeout 4s journalctl -u apt-daily.service -u apt-daily-upgrade.service -u unattended-upgrades.service --since=-24h -n 120 --no-pager 2>/dev/null`；无权限写「无权限」，空输出不能写「无错误」。
- 将 dpkg 事务开始/结束、日志时间与 G1 锁/进程、G3 完整状态按时间窗对齐；日志可能延迟或不完整，不能凭单条日志定因果。
- 错误信息中出现的凭据、带 token 的 URL 或代理口令一律 `<redacted>`；不读取完整 `term.log`/`history.log` 之外的无关内容，不读取客户数据。

### G6 hold/pin/自动更新、已装内核、重启与 needrestart 线索

- hold：`timeout 3s apt-mark showhold 2>/dev/null | head -n 81`；空输出表示当前无 hold 线索，不表示包策略/候选问题不存在。
- 自动/手动标记：`apt-mark showauto`、`apt-mark showmanual` 各只保留计数与最多 80 行摘要；不要在大机上全量粘贴。
- 自动更新状态：读取 `apt-daily.timer`、`apt-daily-upgrade.timer`、`unattended-upgrades.service` 的 enabled/active 状态与最近触发时间；timer 存在不等于正在安装，必须与 G1/G5 对应。
- 内核：`uname -r` 与 `timeout 3s bash -c 'dpkg-query -W -f="${Package}\t${Status}\n" "linux-image-*" 2>/dev/null | head -n 41'`；已安装 `linux-image-*` 不代表运行内核已切换，包版本与 `uname -r` 的对应需谨慎解释。
- 重启标记：`test -e /var/run/reboot-required && echo yes || echo no`；`head -n 40 /var/run/reboot-required.pkgs 2>/dev/null`；`needrestart` 存在且可只读时运行 `timeout 4s needrestart -b 2>/dev/null | head -n 81`，缺失记「工具缺失」。无标记不能证明无需重启，需结合内核/库更新与 needsrestart 线索。
- 升级候选：`timeout 4s apt list --upgradable 2>/dev/null | head -n 61` 可作本地缓存线索；标记「缓存可能过期，未运行刷新」，不得据此写全系统可升级数量为精确值。
- 只读检查 `systemctl is-enabled`/`show` 的 timer/unit；不重启、不启动更新、不运行 `unattended-upgrade`/`apt-get upgrade`。

### G7 交叉验证、关键包/服务影响、控制前复核

- 复核目标包身份：包名 + 架构 + 已装版本（或未安装）+ 完整 `Status`；变更前必须重新读取，防止同名多架构或状态在分析期间变化。
- 交叉规则：
  - 依赖异常需 `dpkg --audit` 的错误条目 + `dpkg-query` 状态/`apt-get check` 或 G4 依赖解释；
  - 锁/并发需 G1 活跃进程 + 锁元数据，必要时 G5 日志；
  - 源/信任异常需 G2 配置 + G5 签名/抓取错误；
  - 候选/版本异常需 G3 已装状态 + G4 `apt-cache policy` + G2 pin；
  - 内核/重启影响需 G6 运行内核 + 已装内核 + reboot/needsrestart 线索。
- 识别关键包、正在运行的远程管理依赖（`openssh-server`、`network-manager`、`systemd`）、内核/引导路径和可能的服务重启范围；不确定时按关键/未知处理。
- 任何证据冲突降为「不确定」并列出矛盾；**任何 >L0 只是提案**，不执行。
- 若用户在远程会话上请求 apt 修复，先说明带外控制台/快照/延时回滚要求；本组不建立替代通道、不重启服务。

### G8 汇总、脱敏、报告与停止

- 合并八个状态并按第 2 节优先级取总状态；保留每项证据的来源组、命令、时间窗、截断和限制。
- 汇总中写明已验证、未验证、无权限、工具缺失、超时或部分完成、未检查和不适用项；不启动新探针。
- 输出脱敏报告与「需要确认的变更提案」；剩余预算不足或已到 82/88 秒阈值时停止启动新探针。
- 本组保持系统状态不变，不执行安装/升级/删除/更新/锁修复/重启。

### 3.1 APT 常用只读骨架（Ubuntu/Debian 基线）

```bash
# 每行均应由 runner 单独计时与截断；仅作为参考
timeout 2s bash -c 'date -Ins; id; uname -sr; cat /etc/os-release'
timeout 2s bash -c 'command -v apt-get apt-cache dpkg dpkg-query apt-mark dnf rpm zypper timeout'
timeout 2s bash -c 'for f in /var/lib/dpkg/lock /var/lib/dpkg/lock-frontend /var/lib/apt/lists/lock /var/cache/apt/archives/lock; do [ -e "$f" ] && stat -c "%n %s %a %U:%G %y" "$f"; done'
timeout 3s bash -c 'ps -eo pid,ppid,user,stat,etimes,comm | awk "NR==1 || \$6 ~ /^(apt|apt-get|dpkg|dpkg-deb|unattended-upgr|packagekitd)$/" | head -n 21'
timeout 4s bash -c 'dpkg-query -W -f="${Status}\n" 2>/dev/null | sort | uniq -c | head -n 41'
timeout 4s bash -c 'dpkg --audit 2>&1 | head -n 101'
timeout 4s apt-cache policy "$PKG" 2>/dev/null
timeout 4s apt-cache depends "$PKG" 2>/dev/null | head -n 81
timeout 8s apt-get -s install "$PKG" 2>&1 | head -n 121
timeout 2s bash -c 'tail -n 120 /var/log/dpkg.log 2>/dev/null'
timeout 2s bash -c 'tail -n 120 /var/log/apt/history.log 2>/dev/null'
timeout 4s journalctl -u apt-daily.service -u apt-daily-upgrade.service -u unattended-upgrades.service --since=-24h -n 120 --no-pager 2>/dev/null
timeout 3s apt-mark showhold 2>/dev/null | head -n 81
timeout 3s bash -c 'dpkg-query -W -f="${Package}\t${Status}\n" "linux-image-*" 2>/dev/null | head -n 41'
```

**骨架不是保证**：需要根据 G0 的权限、发行版和工具可用性调整；输出截断、rc 和真实样本数由 runner 记录；没有 apt/dpkg/dnf/zypper、systemd、journalctl 或 `needrestart` 时按状态规则处理，不得伪造；**绝不执行 `apt-get update`、`apt-get install`、`dpkg --configure` 或任何锁删除**。

### 3.2 DNF/RPM 只读分支（静态设计，待对应发行版 VM 验证）

**适用范围与硬边界**：G0 判定为 Fedora/RHEL/CentOS/Rocky/Alma 等 RPM 系且 `rpm` 可用时按本节执行；`dnf` 或 `dnf5` 仅用于本地缓存与包状态的只读查询。所有命令带 `timeout`、行数上限并落入第 2 节 8 状态；任何安装/升级/降级/卸载、`makecache`/元数据刷新、repo/key 变更、rpmdb 修复和锁删除都不是 L0。**不得为绕过无缓存而自动刷新**。

- **G0**：`timeout 2s bash -c 'command -v dnf dnf5 rpm rpmdb; rpm --version | head -1; dnf --version 2>/dev/null | head -1'`；记录实际是 DNF4 还是 DNF5，同一台主机只用一个分支，不混写两者错误。
- **G1 锁与活跃进程（存在≠活跃）**：只读锁元数据 `timeout 2s stat -c '%n %s %a %U:%G %y' /var/cache/dnf/metadata_lock.pid /var/cache/dnf/download_lock.pid /var/lib/dnf/rpmdb_lock.pid /var/lib/rpm/.rpm.lock /var/run/yum.pid 2>/dev/null | head -n 20`；活跃进程 `timeout 3s ps -eo pid,ppid,user,stat,etimes,comm | awk 'NR==1 || $6 ~ /^(dnf|dnf5|yum|rpm|rpmkeys|packagekitd|microdnf)$/' | head -n 41`。不杀进程、不删锁；有锁但无活跃进程只写「不确定/可能陈旧」。发现活跃 dnf/rpm 事务时，G2–G5 的 dnf 查询先不启动，只保留 `rpm -q`、锁/进程/日志只读证据并写方向 B。
- **G2 仓库与缓存状态**：`timeout 8s dnf --cacheonly -q repolist --enabled 2>&1 | head -n 81`；`timeout 2s stat -c '%n %y' /var/cache/dnf /var/cache/dnf/repodata 2>/dev/null | head -n 20`。DNF5 用 `dnf5 --cacheonly -q repolist --enabled`。无缓存或缓存过期写 `未检查(reason=cache_missing_or_stale)`，继续做 `rpm -q`，不自动 `makecache`/刷新。信任只读检查：`timeout 2s bash -c "grep -HnE '^(enabled|gpgcheck|repo_gpgcheck|sslverify)=' /etc/yum.repos.d/*.repo 2>/dev/null | head -n 60"`（不输出 baseurl/凭据）与 `timeout 2s rpm -q gpg-pubkey 2>/dev/null | head -n 21`；记录配置与公钥存在，不单凭 `gpgcheck=0` 判异常，需与 G5 日志交叉。
- **G3 已装包状态**：对 `TARGET_PKG`（最多 20 个）逐一执行 `timeout 3s rpm -q --qf '%{NAME}|%{EPOCHNUM}:%{VERSION}-%{RELEASE}|%{ARCH}|%{INSTALLTIME:date}' "$PKG" 2>&1 | head -n 21`。`rpm -q` rc=1 且明确未安装时写「未安装/不适用」；rc=1 伴随权限、rpmdb 或其他错误时写「无权限/不确定」，不混同。包身份保留 `NAME+epoch:version-release+arch` 与安装时间。
- **G4 可更新查询、依赖与候选（只读缓存）**：`timeout 12s dnf --cacheonly -q check-update 2>&1 | head -n 41`；有目标包时加目标参数（最多 20 个）。`rc=100` 表示有可用更新，`rc=0` 表示无可用更新；其他 rc 按 stderr 和 G0 工具状态收敛为无权限/工具缺失/超时/不确定或缓存缺失，不能自动刷新。DNF5 用 `dnf5 --cacheonly -q check-upgrade`，不支持时写「工具/命令不支持」。依赖/候选查询：`timeout 4s bash -c 'rpm -q --requires "$PKG" 2>/dev/null | head -n 41'` 与 `timeout 8s dnf --cacheonly -q list --showduplicates "$PKG" 2>&1 | head -n 41`；缓存不可用或截断时分别记未检查/超时或部分完成，不自动刷新。
- **G5 补丁摘要、历史与日志（供安全审计交接）**：DNF4 `timeout 12s dnf --cacheonly -q updateinfo list --security 2>&1 | head -n 41`；DNF5 `timeout 12s dnf5 --cacheonly -q advisory list --available --security 2>&1 | head -n 41`。无安全元数据缓存、命令不支持或仓库未提供 updateinfo 时写「未检查/不适用」并保留原因，不把空输出写成「无漏洞」。`timeout 4s dnf --cacheonly -q history list 2>&1 | head -n 21`；DNF5 按 `dnf5 history list` 读取，不支持时记「工具/命令不支持」。日志只做有界只读尾部，例如 `timeout 2s bash -c 'tail -n 80 /var/log/dnf.log /var/log/dnf.rpm.log /var/log/yum.log 2>/dev/null'`；不存在/无权限分别记录。
- **G6 自动更新、内核与重启**：若 systemd 可用，只读 `systemctl show dnf-automatic.timer dnf-automatic-install.timer -p Id,LoadState,ActiveState,NextElapseUSecRealtime`（不存在记不适用）；`timeout 5s needs-restarting -r 2>&1 | head -n 20`（工具缺失记工具缺失）；`timeout 3s bash -c 'rpm -q "kernel*" 2>/dev/null | head -n 21'` 与 `uname -r` 交叉。
- **G7/G8**：至少用「rpm 包状态 + 缓存更新查询 + 仓库/锁/日志中的一条」交叉验证；缓存缺失/过期、包未安装、repo 未注册或订阅错误分别保留为未检查/无权限/不确定，不能据此形成「软件包系统正常」的结论。报告沿用第 8 节模板并注明 DNF/RPM 分支与静态验证状态。
- **统一收敛**：工具不存在→工具缺失；权限拒绝/非 root 读锁失败→无权限；`timeout` 124/137→超时或部分完成；cache-only 无缓存/元数据过期→未检查(reason=cache_missing_or_stale)；`rc=100` 仅是「有可用更新」的查询结果；`rc=1` 且 stderr 表明未安装→未安装/不适用；其它 stderr 不得凭 rc 猜结论。
- **变更边界**：本分支不执行 `dnf install/upgrade/remove/autoremove`、`dnf makecache`、`dnf --refresh` 或任何 repo/key/rpmdb 写操作；安装/升级/回滚门禁与 APT 相同，遵守第 5–7 节 L1–L4、三道闸门、备份/快照和精确版本回滚。仓库 URL、代理凭据、令牌与订阅信息按第 2.3 节脱敏。

### 3.3 ZYPP/RPM 只读分支（静态设计，待对应发行版 VM 验证）

**适用范围与硬边界**：G0 判定 SUSE/openSUSE（`ID`/`ID_LIKE` 含 suse）且 `zypper`、`rpm` 可用时使用；所有 zypper 查询必须带 `--no-refresh` 与 `--non-interactive`，不得执行 `zypper refresh/install/update/dup/patch/rm`。RPM 状态用 `rpm -q`；仅读本地缓存，不自动刷新，命令带 `timeout` 与行数上限。

- **G0**：`timeout 2s bash -c 'command -v zypper rpm rpmdb; zypper --version 2>/dev/null | head -1; rpm --version | head -1'`；记录 SLES、openSUSE Leap/Tumbleweed 或 MicroOS/transactional-update 变体。MicroOS/transactional-update 主机不在本分支完整范围，记「不适用/需专门事务系统验证」，不执行 zypper 写命令。
- **G1 锁与活跃进程**：`timeout 2s stat -c '%n %s %a %U:%G %y' /run/zypp.pid /var/run/zypp.pid 2>/dev/null | head -n 10`；`timeout 3s ps -eo pid,ppid,user,stat,etimes,comm | awk 'NR==1 || $6 ~ /^(zypper|zypp|yast|yast2|packagekitd|rpm|rpmkeys|transactional-update)$/' | head -n 41`。有锁无进程只写不确定，不删 `/run/zypp.pid`。
- **G2 仓库与缓存状态**：`timeout 10s zypper --no-refresh --non-interactive -q repos 2>&1 | head -n 61`；`timeout 2s stat -c '%n %y' /var/cache/zypp /var/cache/zypp/raw 2>/dev/null`。若提示缓存缺失/过期，写 `未检查(reason=cache_missing_or_stale)`，不自动 `zypper refresh`。仓库 URL、代理账号与 `/etc/zypp/repos.d/*.repo` 中的凭据按第 2.3 节脱敏；不读 `/etc/zypp/credentials.*`。信任只读检查：`timeout 2s bash -c "grep -HnE '^(enabled|autorefresh|gpgcheck|repo_gpgcheck|pkg_gpgcheck)=' /etc/zypp/repos.d/*.repo 2>/dev/null | head -n 60"` 与 `timeout 2s rpm -q gpg-pubkey 2>/dev/null | head -n 21`；配置真假不单独作异常结论。
- **G3 已装包状态**：对目标包最多 20 个执行 `timeout 3s rpm -q --qf '%{NAME}|%{EPOCHNUM}:%{VERSION}-%{RELEASE}|%{ARCH}|%{INSTALLTIME:date}' "$PKG" 2>&1 | head -n 21`；`rpm -q` rc=1 时区分明确未安装与权限/rpmdb 错误。`zypper search -i` 不作为唯一来源。
- **G4 可更新查询、依赖与候选**：`timeout 12s zypper --no-refresh --non-interactive -q list-updates 2>&1 | head -n 41`；有目标包时可加目标参数。缓存过期或仓库不可用时写未检查/不确定并保留 stderr 摘要，不用 `zypper refresh` 自动修复。依赖/候选查询：`timeout 4s bash -c 'rpm -q --requires "$PKG" 2>/dev/null | head -n 41'` 与 `timeout 8s zypper --no-refresh --non-interactive -q search --details "$PKG" 2>&1 | head -n 41`；版本不支持 `--details` 或缓存缺失时记工具/命令不支持或未检查。
- **G5 补丁摘要、历史与日志（供安全审计交接）**：`timeout 12s zypper --no-refresh --non-interactive -q list-patches --category security 2>&1 | head -n 41`；无补丁、无安全元数据或版本不支持时写不适用/未检查，不把空输出写成无安全更新。`timeout 4s zypper --no-refresh --non-interactive -q history 2>&1 | head -n 21`；日志只做有界尾部 `timeout 2s bash -c 'tail -n 80 /var/log/zypp/history /var/log/zypper.log 2>/dev/null'`。
- **G6 自动更新、内核与重启**：若 systemd 可用，按只读方式列出现有 zypper/update 相关 timer 并用 `systemctl show` 读取状态；不创建、启动或停止 timer；`uname -r` 与 `rpm -q kernel-default` 交叉核对；命令缺失记工具缺失/不适用。
- **G7/G8**：至少用「rpm 包状态 + 缓存更新/补丁查询 + 仓库/锁/日志中的一条」交叉验证；缓存缺失、工具不支持、无权限和输出截断均保留为独立状态，不能写成「系统软件包正常」。
- **统一收敛**：工具不存在→工具缺失；权限拒绝→无权限；`timeout` 124/137→超时或部分完成；无缓存/缓存过期→未检查(reason=cache_missing_or_stale)；`zypper` 查询成功但无更新是有效结果，不能用退出码单独推断；`rpm -q` rc=1 且明确未安装→未安装/不适用，其他错误不猜测。
- **变更边界**：不执行 `zypper refresh/install/update/dup/up/patch/rm/ar` 等写操作，不修改 repo、key、rpmdb 或锁；安装/升级/回滚门禁同第 5–7 节；仓库 URL、代理凭据、令牌与订阅信息按第 2.3 节脱敏。

---

## 4. 判定与交叉验证

- **包身份锚固定**：任何「这个包」的判断至少包含 `Package + Architecture + Version + 完整 Status`；未安装时明确写 `未安装/无候选/候选版本 X`。多架构分别列出，不能用 `dpkg -l | grep` 的截取行替代。
- **完整状态优先**：`dpkg -l` 的第 1 位 `i` 只表示期望/部分安装标记，完整 `Status` 才是 `install ok installed`、`half-configured`、`config-files` 等判定依据；安装过、配置残留和完全删除不可混淆。
- **至少两个独立证据**：例如「缺依赖」需 `dpkg --audit` + `dpkg-query`/`apt-get check`/依赖解释；「事务被锁」需活跃进程 + 锁元数据（必要时日志）；「签名失败」需 G2 源/keys 配置 + G5 错误日志；「新内核待生效」需运行内核 + 已装内核包 + reboot/needrestart 线索。
- **锁规则**：活跃事务期间不启动第二个 apt/dpkg；锁文件存在但无活跃进程只能写「不确定/可能陈旧」，不删锁、不杀进程、不强制解锁。
- **仓库与信任规则**：`NO_PUBKEY`/`EXPKEYSIG` 先归到密钥/信任线索，不直接归为包冲突；不自动导入未知公钥或禁用签名检查；repo URL 带凭据一律脱敏。
- **候选与版本规则**：`apt-cache policy` 的 candidate 依赖当前 lists、pin、默认发行版与架构；lists 可能过期，`apt-get -s` 是本地模拟，不等同于实际安装结果。
- **依赖规则**：`Depends`/`PreDepends`/`Recommends` 要区分；模拟显示会移除 `Essential`、`openssh-server`、`systemd`、内核或网络关键包时，直接按 L4 风险上报，不能仅当作普通依赖冲突。
- **内核/重启规则**：装了新 `linux-image-*` 不等于已切换内核；`/var/run/reboot-required` 不存在不等于无需重启；`needrestart` 不是唯一来源，结果要标注可用性和时间窗。
- **日志与时间**：dpkg.log、apt history/term、journal 的时间戳与当前状态可能异步；先对齐时区/采样窗口，再判断因果；日志为空可能是无权限、轮转、未配置或时间窗不对。
- **跨发行版规则**：先按 G0 选择 APT、DNF/RPM 或 ZYPP/RPM 分支；Ubuntu/Debian 是完整动态基线，DNF/RPM 与 ZYPP/RPM 按 §3.2/§3.3 实际执行只读查询（当前为静态设计，待对应 VM 验证）。不把 apt/dpkg 的结论套到 RPM 系，也不把尚未验证的分支写成完整覆盖。
- **证据冲突**：包状态与日志、候选与已装版本、锁与进程表不一致时降为「不确定」，列出冲突来源；选择一个有利于现状的证据掩盖冲突是禁止的。
- **控制前置**：G7 必须再次确认包身份、关键包/服务影响、管理面依赖、备份/快照与回滚；任何 `--force-*`、批量、自动更新、删除锁、修改信任根都直接进入 L4 或更高确认，不由本技能自动执行。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

| 级别 | 本技能动作示例 | 规则 |
|---|---|---|
| L0 | `apt-cache`/`apt-get -s` 查询与模拟、`dpkg-query`、`dpkg --audit`、只读源/日志/进程/锁/内核查询、报告生成 | 默认且唯一自动路径；不写包数据库/缓存/源/锁；不执行真实安装、刷新或重启 |
| L1 | 仅 `ops-change-safety` 可接受的低影响、可逆、非包集合的客户端配置调整（例如非关键 APT 客户端超时/显示项，记录原值并立即回滚）；**包事务本身不列为 L1** | 五要素变更单 + 人工授权；不自动执行 |
| L2 | 经批准的 `apt-get update` 刷新元数据、单个非关键包的 `apt-mark hold/unhold`、有限且可逆的仓库刷新重试（不删锁、不强制） | 三道闸门 + 变更窗口；保留原值/原状态 |
| L3 | 单个非关键包的安装/升级/降级/删除/重装及其依赖闭包；单个已核验非关键 `dpkg --remove`（不含 purge） | 三道闸门 + 备份/快照 + 回滚 + 复验；先模拟并公示闭包；不可逆时升级处理 |
| L4 | 关键包/引导/内核/SSH/网络核心包改动；批量安装/删除/`autoremove`；`full-upgrade`/`dist-upgrade`；`dpkg --configure -a` 或包数据库修复；`--force-*`/`--allow-*`/破坏性选项；锁文件删除/强制解锁；仓库/密钥/信任根变更；跨版本升级、重启与可能失联操作 | 二次确认 + 带外控制台 + 可验证 VM 快照/外部备份 + 可取消延时回滚 + 复验 + 停止条件 |

**三道闸门**（沿用 `ops-change-safety`）：**核对校验 → 危险操作确认（先出变更单） → 人工最后授权**。任何 L1–L4 动作都要由用户给出明确目标、版本、动作与窗口；本技能不得自动执行 `apt-get install/upgrade/remove/autoremove/clean`、`apt-get update`、`dpkg --configure`、`dpkg --remove`、`apt-mark` 修改、仓库/密钥改动、锁删除或重启。

**高危确认**：L4 必须具备带外控制台/独立联网路径、冻结或可验证的 VM 快照与外部备份，给出恢复耗时和停止条件，进行二次确认，并使用可取消延时回滚。关键包识别不确定时按 L4 处理。`apt-get -y full-upgrade`、`apt-get autoremove --purge`、`dpkg --force-all`、`rm /var/lib/dpkg/lock*`、替换 `sources.list` 或导入未知 key 都是高风险动作，直接停止自动判断。

**不可逆边界**：`purge` 可能删除配置/数据且在线无法凭版本号恢复；`autoremove` 的结果依赖当前自动/手动标记；`apt-get clean` 会删除缓存中的 `.deb`，可能破坏离线回滚；`apt-get update` 失败的列表/缓存状态需要快照或原始配置恢复；包数据库强行解锁/修复可能放大损坏。报告中必须写明哪些状态会丢失，不能把「可以重装」写成「可以回滚」。`apt-get update` 仅刷新缓存，不等于已完成升级；回滚时必须按精确版本或快照，不保证源仍有旧版本。

---

## 6. 远程防断连与变更顺序

- 可能影响远程会话的变更：`openssh-server`、`systemd`、`network-manager`/网络栈、内核/initramfs/GRUB、防火墙、PAM/认证、核心网络工具和正在提供管理面的包。先判断是否为管理面依赖；影响管理面时改用带外控制台，不依赖当前 SSH 会话执行恢复。
- 包管理器在持锁/强删/数据库修复时可能使后续登录、网络或服务不可用：先完成 G0–G8 基线、备份/快照和延时回滚，再把变更交给 `ops-change-safety`；不会自动解锁或自动重启。
- 不依赖目标包自身提供的网络/会话工具做恢复；为可能失联的操作准备带外控制台、可取消延时回滚任务和可验证快照，记录任务归属、触发时间和取消方式。
- 证据先行：先完成当前版本的完整取证与变更单，再执行经批准的变更；变更后在同一时间窗和同一来源下复验。
- 变更顺序固定：8 秒预算内完成基线 → 包/源/锁身份复核 → 五要素变更单 → 用户人工最后授权 → 备份/快照 → 只处理一个目标（包名+架构+版本） → 观测 → 复验 → 清理或回滚。
- 未获授权时只输出报告和变更提案；不执行更新索引、安装、卸载、仓库/密钥改动、锁删除或重启。
- 回滚任务要可取消、可验证；快照不是截图；没有可用恢复点时停止任何 >L0 动作。

---

## 7. 备份、回滚与复验

- 备份根建议：`/var/backups/ops-linux-package-manager/<UTC>-<ID>/`（权限不足时由用户指定目录；两者都不可用时记「无权限」并停止任何 >L0 动作）。目录建议 `0700`，文件 `0600`。
- 备份内容：`dpkg --get-selections`（复核用，含必要筛选）、`dpkg-query` 目标包的完整状态/版本/架构、原 `apt-mark` hold/auto/manual 状态、原 APT pin/preferences 与源/密钥配置（不含明文凭据；`/etc/apt/auth.conf*` 不复制）、目标 `.deb` 或缓存文件是否存在、相关事务日志索引、服务/内核/reboot 状态、证据索引。备份目录中可能含敏感元数据，不写入报告明文。
- 回滚映射：
  - `apt-mark hold/unhold` → 恢复原标记并复查 `apt-mark showhold`；
  - 源/pin/preferences/APT 配置 → 恢复原文件（逐文件 diff），复核 `apt-get check` 与 `apt-cache policy`；
  - 元数据刷新 → 不改变已安装包；必要时从备份/快照恢复 `/var/lib/apt/lists` 与配置，不能假装刷新能回滚安装结果；
  - `install`/`upgrade`/`downgrade` → 使用事先确认的精确旧版本或原 `.deb`/快照恢复，重新检查依赖闭包；记录源是否仍提供旧版本；
  - `remove` → 重新安装**精确版本**并恢复已备份配置/标记；`purge` 的配置/数据恢复需外部备份或快照，否则明示不可逆；
  - `linux-image-*`/initramfs/GRUB → 只能按已验证快照/外部回滚方案恢复，可能涉及重启和带外控制台，不能现场回滚后立即宣称为安全；
  - `apt-get clean`/缓存删除 → 不尝试凭空恢复 `.deb`，使用外部备份、重建下载或快照；不在诊断中执行；
  - 包数据库/锁 → 任何修复先快照并走 L4；不删除 lock 文件来「回滚」，不从损坏状态直接批量重配置。
- 复验：同一时间窗和来源下至少 **3 个样本**或双源；检查 `dpkg --audit`、`apt-get check`、目标 `dpkg-query` 的完整状态/版本/架构、`apt-cache policy`、服务/远程会话、已装与运行内核、reboot/needsrestart 标记、日志是否出现新错误；比对变更单的停止条件。失败或出现副作用时立即停止并按回滚方案恢复，再记录。
- 任何 >L0 动作在备份/快照或精确版本不可用时停止；不得用「先运行再说」代替恢复点。

---

## 8. 报告与变更提案

交付报告名：`package-manager-<TAG>-<YYYY-MM-DD>.md`。

建议固定节：

1. **结论卡**：方向 A–H、总状态、已验证、未验证、下一步；
2. **发行版与包管理器**：`ID`/`VERSION_ID`、运行内核、apt/dpkg 版本、工具缺失与权限范围；
3. **目标包身份**：包名/架构/已装版本/完整 Status/候选版本/来源（不存在时写清）；
4. **采样与预算**：G0–G8 时间、探针数、样本数、输出截断、超时；
5. **分组结果**：每组状态、关键证据、无权限/工具缺失/不适用原因；
6. **事务、仓库与依赖**：锁/进程、源/keys/pin、`dpkg --audit`、依赖闭包与关键包影响；
7. **历史与重启**：dpkg/apt/journal 时间线、已装 vs 运行内核、reboot/needsrestart；
8. **交叉验证与冲突**：至少两个独立证据、冲突项和不确定原因；
9. **风险与变更提案**：若有 >L0 提案则列五要素、关键包、不可逆边界、带外/回滚要求；
10. **未检查与盲区**：预算、权限、工具、时间窗；
11. **证据索引**：来源组、命令、时间窗、截断标记。

**五要素变更单**（由 `ops-change-safety` 定稿）：目标对象（包名 + 架构 + 精确版本/状态/关键包标识）、动作与级别、影响/风险（依赖闭包、服务/管理面、重启）、备份与回滚（路径/快照、不可逆说明）、复验标准与停止条件。没有人工最后授权时，报告停在「待确认」。

---

## 9. 常见误判

1. `apt-get update` 只是刷新仓库索引，不等于安装或升级任何软件包；不能在 L0 执行，也不能把刷新成功当成修复成功。
2. `apt-get -s`/`apt-cache policy` 是本地模拟和当前缓存视图，不等于实际下载、真实依赖解析或最终事务结果。
3. `dpkg -l` 首字母 `i` 不代表完整安装；应读完整 `Status`（如 `install ok installed`），`rc` 是已删除但保留配置。
4. `dpkg --audit` 无输出不等于数据库必然健康；还需 `apt-get check`、包状态、权限、截断和日志交叉。
5. 锁文件存在不等于有活跃事务；进程、`fuser` 和锁元数据要合并判断，陈旧锁也不能直接删除。
6. `apt-daily`/`unattended-upgrades` timer 存在不等于此刻正在更新；需看 unit 状态、进程和时间窗口。
7. `apt-get clean` 只是清理缓存归档，不等于修复依赖、半配置或损坏的包数据库；磁盘清理归 `ops-linux-disk-clean`。
8. `apt-get autoremove` 不是无副作用的清理；自动/手动标记和依赖闭包可能导致仍在使用的包被移除。
9. `apt-mark hold` 不一定异常；hold/pin 可能是有意的版本策略，先解释来源、候选与影响。
10. `apt-cache policy` 的 candidate 不一定是最高版本；pin、默认发行版、优先级、架构和过期的 lists 都会改变候选。
11. 依赖未满足不等于单一仓库故障；可能是 pin、架构、缓存索引、本地 `.deb`、网络或签名问题。
12. `apt-get install <pkg>` 不等于只改一个包；可能升级、删除或新增多个依赖，必须看模拟闭包。
13. 依赖关系中的移除不是普通卸载；`Essential`、`openssh-server`、`systemd`、内核/网络核心包被列入闭包时按 L4 处理。
14. `--force-*`/`dpkg --force-all`/`--allow-*` 不是通用修复；可能制造更难恢复的包数据库损坏。
15. `dpkg --verify` 的差异不自动等于篡改；合法更新、postinst、配置和权限变化也会出现差异，必须逐项解释。
16. `NO_PUBKEY`/`EXPKEYSIG` 是签名/信任线索，不等于包冲突；不能自动导入 key 或绕过签名验证。
17. 第三方源或 pin 配置错误不等于纯网络故障；需看源、优先级、签名链和日志，网络本身由网络急救验证。
18. 安装新 `linux-image-*` 包不等于当前运行内核已经改变；必须对照 `uname -r` 与重启状态。
19. 没有 `/var/run/reboot-required` 不等于无需重启；需结合内核/库更新、needsrestart 和重启标记多源。
20. snap、flatpak、手工源码编译、容器镜像不在 apt/dpkg 数据库中；不能用 dpkg 状态解释它们的版本或安全更新。
21. 日志时间与包状态可能异步；不能只凭一条 apt/dpkg 日志认定因果，需核对时间窗和最终状态。
22. 不应把 Debian/Ubuntu 的 apt/dpkg 命令套给 dnf/zypper 系统；先识别发行版，再按 §3.2/§3.3 执行 DNF/RPM 或 ZYPP/RPM 只读分支（当前为静态设计，待对应 VM 验证），不冒充完整实现。
23. 日志文件为空或不存在可能是轮转、无权限、时间窗不对或未检查；不等同于「从未安装过/从未出错」。
24. 记录了旧版本号不等于能回滚；源中可能已无旧版本、缓存也可能被清理，必须提前确认包文件/快照/恢复路径。

**共 24 条**。不得只凭一条误判方向下结论；遇到不掌握的证据，按未检查/不确定标记。

---

## 10. Ubuntu 24.04.3 Server 基线

- 首批完整验证平台：Ubuntu 24.04.3 Server（`ubuntu-24.04.3-live-server-amd64.iso`），使用 apt + dpkg 工具链、systemd、dpkg 数据库、APT 源与日志路径。
- 默认以无特权用户执行 G0–G8；读取 `/var/log`、其他用户进程或受限锁信息时，权限不足是预期结果，写「无权限」，不自动提权、不 sudo。
- `apt` CLI 可能提示不稳定的脚本接口；优先使用 `apt-cache`、`dpkg-query`、`dpkg --audit` 和 `apt-get -s` 等可记录的命令，所有命令带 `timeout` 与行数上限。
- 诊断阶段不运行 `apt-get update`、`apt-get install/upgrade/dist-upgrade/remove/autoremove/clean`、`dpkg --configure -a` 或锁删除；这些是 >L0，诊断只读取现有缓存并标记 stale。
- APT lists 缓存可能过期或部分下载；候选为空不自动代表包不存在，需结合日志/源/权限和是否可刷新（L2 提案）解释。
- Ubuntu 中 snap 与 apt/dpkg 是不同管理层；snap 包不可用 `dpkg-query` 解释，执行层边界以各自工具为准。
- 日志：`/var/log/dpkg.log`、`/var/log/apt/history.log`、`/var/log/apt/term.log` 可能被轮转、无权限或不存在；`journalctl` 受权限和配置影响；空输出不能写「没有错误」。
- 其他 Linux 发行版：Debian 可作为 APT 近亲仍需实测；DNF/RPM（Fedora/RHEL/CentOS/Rocky/Alma）与 ZYPP/RPM（SUSE/openSUSE）已按 §3.2/§3.3 提供只读分支，但当前为静态设计，待对应发行版 VM 验证，不将 Ubuntu 的实测结论外推。
- 服务端范围：目标是 Linux Server 的软件包状态与事务；不套用 Windows 的 DISM、Windows Update、PSWindowsUpdate 等命令或字段。
- 安全边界：不读取 `/etc/apt/auth.conf*`、私钥、`/etc/shadow`、会话 cookie、无关用户数据和客户数据；证据中的敏感值一律 `<redacted>`。

---

## 11. 与其他技能的衔接

- `ops-linux-host-triage`：14 维全机体检中的 D13 包管理与补丁（apt-get -s upgrade、dnf --cacheonly check-update、rpm/dpkg 版本、仓库与内核摘要）只做概览；需要事务锁、包数据库/依赖、源/密钥、history、pin、回滚门禁时转本技能。
- `ops-linux-quick-triage`：30 秒 5 组快检发现 apt/dpkg 异常后，转入本技能做专用取证。
- `ops-linux-disk-clean`：容量/inode/目录/日志缓存清理与 `apt-get clean`/缓存清理由磁盘清理主导；本技能只把包缓存与包数据库线索关联到清理，不自动清。
- `ops-linux-service-manager`：包安装/升级导致的服务配置、unit、drop-in、服务重启由服务管理主导；本技能评估包级影响并把服务变更提案转交。
- `ops-linux-net-rescue`：仓库不可达、DNS、代理、TLS 等网络层问题由网络急救验证；本技能聚焦源配置/签名/缓存证据，不修改网络。
- `ops-linux-perf-triage`：安装/升级期间的高 CPU/I/O/内存压力由性能揪凶判断；本技能只解释包事务时间和锁/进程影响。
- `ops-linux-process-manager`：持有权限的 apt/dpkg 进程身份、父子链、信号控制风险由进程管家处理；本技能只读锁/进程线索，不结束进程。
- `ops-change-safety`：任何 >L0 包操作、仓库/密钥变更、锁修复、重启使用其五要素变更单、三道闸门和回滚模板。
- `ops-incident-report`：正式复盘使用事件报告结构；本技能提供包与事务证据、时间线和未验证项。
- `ops-bug-triage`：发现技能命令、平台适配或报告格式缺陷时按预设反馈流程记录；不在包故障现场顺手修改技能。
- `ops-tool-selfcheck`：工具缺失或平台判定异常时先做工具自检，不凭猜测选择 apt/dnf/zypper 路径。
- `ops-win-update-rescue`：Windows 平台更新急救的同类流程参考；不要把 apt/dpkg 命令或证据字段混入 Windows 结论。

---

## 12. 测试摘要与引用

- **独立测试矩阵**：`docs/linux-package-manager-test-matrix.md`（T01–T14），覆盖 Ubuntu 24.04.3 Server 上的干净基线、源/信任/脱敏、锁与并发、中断/半配置、依赖与关键包、版本/架构/pin、事务历史、内核/重启、非 root 权限、工具缺失与跨发行版阻断、预算截断、24 条误判与 L0–L4 门禁/备份/回滚/复验；T13/T14 分别为 DNF/RPM 与 ZYPP/RPM 只读分支的静态设计验收。
- **当前状态**：2026-12-25 L-05 已在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）隔离 VM 执行 T01–T03、T06–T09、T11、T12 只读/受控夹具批次（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pre-linux-package-manager` 不存在，偏差见矩阵 §8）：T01/T02/T03/T06–T09/T11/T12 通过（T01 环境偏差、T08 合成内核/marker、T11 合成 runner、T12 静态走查），T04 BLOCKED/NOT-RUN（破坏性半配置注入未批准），T05/T10/T13/T14 未执行；整体未全量 PASS。DNF/RPM 与 ZYPP/RPM 分支仍为静态设计，未在对应发行版 VM 动态验证；其他发行版标后续验证。
- **测试标签**：矩阵预设 `pre-linux-package-manager`；L-05 实际使用快照 `pre-stage4-sec-container-20261223T1235`（预设不存在，偏差见矩阵 §8）；测试只在批准后的隔离 VM 进行，本技能自身不自动启动 VM、安装工具或修改包。
- **关键入口**：本技能通过 `ops-change-safety` 进入任何写操作；与 host-triage、quick-triage、disk-clean、service-manager、net-rescue、perf-triage、process-manager、incident-report 的边界见第 11 节。
- **变更台账**：所有命令阈值与采样口径以本文件第 2–4 节为准；若计划日志、测试矩阵或本文件不一致，以本文件已审阅版本为准并记录到开发日志。

---

## 附：报告最小结构（可复制）

```text
# 软件包诊断报告 <TAG> <YYYY-MM-DD>

## 结论卡
方向：<A–H>；总状态：<...>；已验证：...；未验证：...；下一步：...

## 目标包身份
Package/Architecture/Installed Version/Status/Candidate/Source（敏感值脱敏）

## G0–G8 结果
| 组 | 状态 | 证据 | 限制 |
...

## 交叉验证与误判
- 支持证据：
- 反证/冲突：
- 落入的已知误判：

## 变更提案（如有）
级别：L2/L3/L4；五要素：...

## 未检查与盲区
...
```

最后更新：0.2.0-alpha.2 基线；本技能 40 份技能中的 Linux 第 8 项（common 4 / win 23 / linux 13；Windows 视图 27、Linux 视图 17、allskill 40）。

---

## 附录 B：状态与输出格式速查

### B.1 每个探针的返回记录

| 字段 | 内容 | 示例 |
|---|---|---|
| 组/探针 | G2-01、G4-03 | `G4-03` |
| 命令 | 去掉凭证后的模板 | `apt-cache policy` |
| rc | 原始退出码 | `0`、`124`、`137` |
| 状态 | 八状态之一 | `异常`/`不确定`/`无权限` |
| 时间窗 | 采样开始与结束 | `2026-12-22T22:30:00+08:00` |
| 样本数 | 实际有效样本 | `3` |
| 截断 | stdout/stderr 是否截断 | `stdout-truncated` |
| 证据摘要 | 可复核的最小结论 | `status=half-configured; dpkg_audit=1` |
| 限制 | 权限、工具、解析偏差 | `apt lists stale; not refreshed` |

- 记录命令时保留 `timeout`、过滤条件、行数上限；不把原始输出中的敏感字段写入证据索引。
- `rc=124` 或 `137` 一律记「超时或部分完成」，不是正常；`rc=1` 若伴随权限错误原文，记「无权限」。
- 单条命令缺少 `apt-cache`/`dpkg-query`/`journalctl` 时记「工具缺失」，不补造输出；DNF/RPM 与 ZYPP/RPM 按 §3.2/§3.3 执行，仅在工具或缓存缺失时记「工具缺失/未检查」，不套 Ubuntu 命令。
- systemd 不存在或无自动更新 timer 时，按对象写「不适用」，例如 `不适用(reason=no_systemd)`；预算耗尽时写 `未检查(reason=budget<8s)`。

### B.2 结论与证据的最低组合

| 方向 | 最低证据 | 不能只凭 |
|---|---|---|
| 事务锁/并发 | 锁元数据 + 活跃进程/单元（必要时 `fuser`/日志） | 单看锁文件存在 |
| 半配置/数据库异常 | `dpkg --audit` + `dpkg-query` 完整 Status + `apt-get check`/日志 | `dpkg -l` 某一行、单个 rc |
| 源/信任异常 | G2 源/keys/pin 配置 + G5 `NO_PUBKEY`/`EXPKEYSIG`/抓取错误 | 只凭一条错误日志 |
| 依赖/关键包风险 | `apt-cache depends/rdepends` + `apt-get -s`/`dpkg --audit` + 关键包集合 | 单看 install 提示 |
| 候选/版本/pin | `dpkg-query` 已装状态 + `apt-cache policy` + G2 pin | 单看 candidate 或版本号 |
| 内核/重启影响 | `uname -r` + 已装内核包 + reboot/needsrestart 线索 | 单看 `linux-image` 已装或单看无标记 |
| 控制风险 | G7 身份/关键包/管理面复核 + 用户授权 + 备份/快照 | 目标包名或单条提案 |

### B.3 最小变更提案模板

```text
对象：Package=<name> Architecture=<arch> Installed=<ver|none> Status=<complete status>
来源：repo=<label/host> Candidate=<ver|unknown> Pin=<priority/rule>
级别：L2/L3/L4
动作：<仅写用户已明确要求的单个动作；例如 apt-get install 精确版本>
风险：<依赖闭包、可能删除的关键包、服务/管理面影响、是否可能失联或需要重启>
备份/恢复：<备份路径或快照名称；精确版本/.deb；回滚步骤；不可逆说明>
复验：<至少 3 个样本或双源、dpkg --audit / apt-get check / dpkg-query / 服务与内核状态>
人工授权：待用户确认（未确认时不执行）
```

### B.4 只读执行顺序与停止点

1. G0 先确认发行版（Ubuntu/Debian/RPM/SUSE）、包管理器、工具和权限；缺失工具时记录「工具缺失」，继续能做的只读取证。
2. G1 先看锁与活跃事务；发现活跃 apt/dpkg 时停止会冲突的命令，只保留只读证据并写方向 B。
3. G2 读取源/信任/preferences 时执行脱敏，不读取认证文件；候选缺失时不自动刷新索引。
4. G3 至少形成 `dpkg-query` 完整状态与 `dpkg --audit` 两条独立证据；权限/超时未解决时不得写正常。
5. G4/G5 只读取依赖、候选与日志；不执行真实变更，不将模拟或日志单条当因果。
6. G6 识别关键包、内核和重启状态；G7 识别管理面/关键包风险，提交前再次确认包身份。
7. 剩余预算不足 8 秒，或达到 82 秒停止启动新探针、88 秒停止采样时，写 `未检查(reason=budget<8s)` 并进入 G8；90 秒硬上限后只汇总。
8. 整个流程只产生报告和变更提案，不执行安装、升级、删除、刷新、锁修复、仓库/密钥变更或重启。

### B.5 安全边界与敏感路径

- 只读路径：`/etc/os-release`、`/etc/apt/sources.list*`、`/etc/apt/sources.list.d`、`/etc/apt/preferences*`、`/etc/apt/apt.conf.d` 的必要配置键、`/etc/apt/keyrings` 与 `/usr/share/keyrings` 元数据、`/var/lib/dpkg/status` 元数据（仅查询，不整文件粘贴）、`/var/log/dpkg.log`、`/var/log/apt/history.log`、`/var/log/apt/term.log`、`dpkg --audit`、只读查询命令；DNF/RPM 与 ZYPP/RPM 分支还包括 `/etc/yum.repos.d/*.repo`、`/etc/zypp/repos.d/*.repo`（URL/凭据脱敏）、`/var/cache/dnf` 与 `/var/cache/zypp` 元数据、`/var/log/dnf.log`、`/var/log/dnf.rpm.log`、`/var/log/yum.log`、`/var/log/zypp/history` 的有界只读尾部。
- 谨慎读取：源 URL 可能有内网主机名、用户名或令牌，脱敏后再输出；包/仓库标签可用于诊断，主机名/用户名/代理口令按需替换；密钥环只做文件存在/指纹，不导出私钥。
- 不读取：`/etc/apt/auth.conf*`、`/etc/apt/auth.conf.d/*`、私钥、`/etc/shadow`、shell history、无关账户数据、数据库/应用正文、会话 cookie。
- 不自动改变：`apt-get update/install/upgrade/remove/autoremove/clean`、`dpkg --configure/remove/purge/force-*`、`apt-mark`、`apt-key`、keyring 文件、`/var/lib/dpkg/**`、`/var/lib/apt/lists/**`、锁文件、systemd timer、服务、内核或重启。
- 绝不把删锁当作修复，不把导入 key 当作解决签名问题的默认动作，不把 `autoremove` 当作无害清理；涉及服务、磁盘或网络时转交对应技能。

### B.6 只读命令常见失败与对应状态

| 现象 | 常见原因 | 状态与下一步 |
|---|---|---|
| `dpkg --audit` 读不到/无输出 | 权限不足、无半配置还是输出被截断未确认 | 无权限/未检查；补看 `apt-get check`、rc 与日志，不写正常 |
| `dpkg-query` 目标为空 | 包未安装、名称错误、架构不匹配或权限不足 | 不适用/未检查/无权限；核对包名/架构与 `dpkg-query -W` |
| `/var/log/dpkg.log` 不存在或空 | 日志轮转、未配置、权限不足或时间窗不对 | 未检查/无权限/不适用；记录路径与窗口，不能写「无错误」 |
| `apt-cache policy` 候选为空 | lists 未刷新/过期、源不可达、pin 排除、名称/架构错误 | 不确定/未检查；读 G2/G5，不自动 `apt-get update` |
| `apt-get check` 超时或被锁阻塞 | 活跃事务持有锁、系统繁忙、权限等待 | 异常/超时或部分完成；转方向 B，不删锁、不强制重试 |
| `fuser` 不在 PATH/权限不足 | 最小化系统、非 root、procps 缺失 | 工具缺失/无权限；保留锁元数据与 ps 证据，不推断无锁 |
| `apt-get -s` 输出被截断或 rc 非零 | 依赖闭包大、lists 过期、包名不存在、锁冲突 | 超时或部分完成/不确定；不将模拟当实际，不执行真实安装 |
| `systemctl show` 失败 | 非 systemd、dbus 不可达、权限不足 | 不适用/无权限/工具缺失；只保留 APT 只读证据并注盲区 |
| `journalctl` 空输出 | 无权限、无对应 unit、时间窗/轮转问题 | 无权限/未检查/不适用；记录命令与窗口，不能写「无异常」 |
| 检测到 RPM/SUSE 系 | 非 Ubuntu/Debian、无 apt/dpkg 基线 | 不适用（apt/dpkg）；转 §3.2/§3.3 的 dnf/zypper 只读分支（当前为静态设计，待对应 VM 验证） |

### B.7 审查清单

- [ ] 报告中的每个结论都有至少一个组级状态和证据来源。
- [ ] 目标包身份包含 Package、Architecture、Version、完整 Status；未安装/候选状态写清。
- [ ] `dpkg --audit`、`apt-get check`、日志与实际包状态已交叉，未把空输出或单条日志当正常。
- [ ] 锁文件/活跃进程、候选/已装版本、源/签名、内核/重启、关键包影响均说明盲区。
- [ ] 所有敏感字段、带凭据 URL、代理口令已替换为 `<redacted>` 或稳定占位符。
- [ ] >L0 提案有三道闸门、备份/快照、精确版本回滚、复验和停止条件。
- [ ] 本技能未执行任何写入、未刷新索引、未导入 key、未删除锁、未重启，也未启动测试 VM。
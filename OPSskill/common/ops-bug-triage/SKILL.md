---
name: ops-bug-triage
description: 'Use when the ops preset itself misbehaves — a plugin row fails to load, the mode misroutes, a tool throws an error or stack trace, the skill menu is wrong, or the user says "排查并导出 Bug 反馈 / 导出诊断报告 / 帮我反馈个 Bug / 运维模式用不了 / 插件报错了". Runs a strictly read-only L0 three-step pipeline: read-only environment snapshot, root-cause triage that separates local misconfiguration from a preset defect, then a mandatory-desensitized copy-pasteable bug report addressed to xlixseek@gmail.com. Loading it grants no permission to change anything.'
---

# Bug 反馈：只读初筛 → 根因分流 → 强制脱敏导出

用户遇到异常时最怕两件事：一是排查过程把现场改坏了，二是把用户名、内网地址、Token 一起贴到公网上。这份技能的顺序就是为这两件事定的：**先保证只看不动，再保证发出去的每一个字节都过了脱敏**。

## 0. 边界（先读这段，全文有效）

- **L0 严格只读**。采样、核对、试跑 `--dump-config`、读日志、读配置、看目录权限，都是只读；**不许**改用户配置、不许清缓存、不许重启服务、不许装/卸包、不许改环境变量、不许「顺手修一下」、不许 `--force` / `--reset` / `--repair` 这类会动现场的参数。现场被改过，后面所有结论都作废。
- **写盘只有一个出口**：`reports/bug_report-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` = `WIN` / `LINUX`）。除此之外不落任何文件，不建临时目录以外的持久文件。
- **顺手修是禁止项**。初筛发现是用户本机问题，也只**给指引**：命令给完整，写入类动作仍按 `L1`–`L4` 定级、仍过三道闸门（核对校验 / 危险操作确认 / 人工最后授权）。本技能自己从不执行修复。
- **脱敏是底线，不是可选项**。报告里出现真实用户名、盘符、内网/公网 IP、域名、Token、密钥、邮箱、账号，就算没查清根因也算事故。拿不准的一律替换成占位符，宁可多脱一点。
- 不猜。读不到就写「未验证」，不许用「应该是权限问题」填空；一条结论必须能指回一条命令输出或一行配置。

## 1. 触发与路由

命中本技能的意图（任一即可，不必凑齐）：

- 明确要反馈：`排查并导出 Bug 反馈`、`导出诊断报告`、`帮我反馈个 Bug`、`生成反馈包`、`写个 issue`、`导个报告给作者`。
- 明确说坏但说不清：`运维模式用不了`、`插件报错了`、`装完没反应`、`菜单不对`、`技能加载失败`、`一开就崩`、`工具调用报错`、`这个 preset 有问题`。
- 贴了报错：堆栈、`JsonSchemaError`、`patch: entry … not found`、`ERR_MODULE_NOT_FOUND`、`plugin not found`、`isolate … leaked` 一类运行时报错原文。

要点：**只读诊断不需要先问「可以开始吗」**（L0 免授权）。先跑第 1 步，拿现象再问——提问不能替代取证。

与其它技能的分界：

| 现象 | 走哪份 |
|---|---|
| 插件行加载失败、工具报错、菜单/路由不对、`--dump-config` 异常 | **本技能** |
| 机器本身慢、卡、蓝屏、断网、盘满、服务异常 | Windows 服务起不来、循环重启、依赖或触发失败、启动类型或恢复策略异常、服务账户/事件日志异常走 `ops-win-service-manager`（`Windows服务管理.skill` / `WindowsServiceManager.skill`）；Windows 更新失败、卡在检查/下载/安装、补丁后异常、待重启异常或更新组件/更新服务异常走 `ops-win-update-rescue`（`Windows更新急救.skill` / `WindowsUpdateRescue.skill`）；Windows 本机安全态势、账户/UAC、Defender、防火墙、日志或暴露面审计走 `ops-win-security-audit`（`Windows安全审计.skill` / `WindowsSecurityAudit.skill`）；Windows 共享不可达、共享权限、NTFS ACL/属主/继承、共享路径链与重解析点、有效访问线索、凭据冲突/多会话多身份映射线索、共享暴露面或 SMB 共享安全配置审计走 `ops-win-share-acl`（`Windows共享与ACL.skill` / `WindowsShareAcl.skill`）；Windows 进程卡死、高 CPU/内存/句柄/线程、同名多实例、进程树关系不清或结束进程前风险评估走 `ops-win-process-manager`（`Windows进程管家.skill` / `WindowsProcessManager.skill`）；Windows 计划任务未触发、未按预期重复、错过执行、运行账户或触发器配置异常、动作失败或下次运行与历史不符走 `ops-win-scheduler`（`Windows计划任务管家.skill` / `WindowsScheduler.skill`）；Windows 磁盘告警、磁盘离线或只读、分区/卷异常、盘符或挂载点消失、容量异常、文件系统脏位或只读、SMART/Reliability 异常或 Storage Spaces 告警走 `ops-win-storage-manager`（`Windows存储管理.skill` / `WindowsStorageManager.skill`）；Windows Server 2022/2025 的 AD DS、DNS Server、DHCP、Group Policy、IIS、RDS 角色分支异常、复制/解析/授权/策略/站点/会话问题及 Server Core/Desktop Experience 差异走 `ops-win-server-triage`（`Windows Server 专项排障.skill` / `WindowsServerTriage.skill`）；Windows 10/11 或 Windows Server 2022/2025 的 VSS/卷影副本、备份作业、Windows Server Backup/wbadmin、系统还原/前版本、备份目标容量或恢复前核验问题走 `ops-win-backup-recovery`（`Windows备份与恢复.skill` / `WindowsBackupRecovery.skill`）；Windows Server 2022/2025 的 WSFC 故障转移群集、节点、Quorum/见证、群集网络、群集角色/资源、依赖或失败策略、群集共享卷或群集事件日志异常走 `ops-win-cluster-triage`（`Windows Server 故障转移群集排障.skill` / `WindowsFailoverClusterTriage.skill`）；Windows Server 2022/2025 的 Hyper-V 宿主机/虚拟机异常、检查点、VHDX/AVHDX、虚拟交换机/网络、Integration Services、资源限额或 Hyper-V 事件异常走 `ops-win-hyperv-triage`（`Windows Server Hyper-V 排障.skill` / `WindowsHyperVTriage.skill`）；Windows 的慢、卡、蓝屏、断网、盘满、CPU/内存/磁盘 I/O 占用异常或瓶颈关联、开机慢走 `ops-win-perf-triage` / `ops-emulator-vmm-bsod` / `ops-win-net-rescue` / `ops-win-sysdisk-clean`（`系统盘清理.skill`）；Windows 弹窗广告、捆绑推广、卸载残留、主页被改或快捷方式被劫持走 `ops-win-adware-audit`（`流氓清道夫.skill` / `AdwareAudit.skill`）；Linux 断网走 `ops-linux-net-rescue`（`Linux网络急救.skill` / `LinuxNetRescue.skill`），Linux 服务起不来、unit/依赖/drop-in/journal 异常走 `ops-linux-service-manager`（`Linux服务管理.skill` / `LinuxServiceManager.skill`），Linux 磁盘满、inode 耗尽、目录占用、日志缓存或容器卷占空间走 `ops-linux-disk-clean`（`Linux磁盘清理.skill` / `LinuxDiskClean.skill`），Linux 性能问题（CPU 高、内存/swap 压力、I/O 卡顿、load 高、进程卡死）走 `ops-linux-perf-triage`（`Linux性能揪凶.skill` / `LinuxPerfTriage.skill`），Linux 进程/线程生命周期、僵尸、孤儿、cgroup/systemd unit/容器/fd/socket 归属与信号控制前风险走 `ops-linux-process-manager`（`Linux进程管家.skill` / `LinuxProcessManager.skill`），Linux 软件包事务、apt/dpkg 锁与半配置、包数据库/源/密钥信任、依赖与关键包、版本/架构/pin/hold、更新历史和内核/重启影响走 `ops-linux-package-manager`（`Linux软件包管家.skill` / `LinuxPackageManager.skill`），Linux cron/anacron/at/systemd timer 未触发、重复或漏跑、身份环境异常、调度结果不明或下一触发时间异常走 `ops-linux-scheduler`（`Linux定时任务管家.skill` / `LinuxScheduler.skill`），Linux 磁盘/分区识别异常、挂载或 fstab 失败、UUID/PARTUUID 不符、LVM/mdraid 降级、文件系统只读或失联、swap 缺失、SMART/NVMe 告警或内核存储错误走 `ops-linux-storage-manager`（`Linux存储管理.skill` / `LinuxStorageManager.skill`），Linux Docker/Podman 容器异常退出/重启循环/不健康、镜像/卷/挂载/网络端口/DNS/日志/资源限额排障走 `ops-linux-container-triage`（`Linux容器排障.skill` / `LinuxContainerTriage.skill`），Linux 本机安全审计、账户/组/sudoers、SSH 有效配置与登录记录、监听端口/暴露面、防火墙规则、SELinux/AppArmor、审计日志、补丁与待重启检查走 `ops-linux-security-audit`（`Linux安全审计.skill` / `LinuxSecurityAudit.skill`），Linux 备份任务与调度、备份目标容量/保留、LVM/btrfs/ZFS 快照、归档/仓库与增量链、恢复就绪性、备份故障证据走 `ops-linux-backup-recovery`（`Linux备份与恢复.skill` / `LinuxBackupRecovery.skill`），其余 Linux 问题走 `ops-linux-host-triage` / `ops-linux-quick-triage` 等对应技能 |
| 已经定位到要改什么、准备动手 | `变更护栏.skill`（`ops-change-safety`） |
| 要把结论写成正式交付物 | `事件报告.skill`（`ops-incident-report`） |

## 2. 三步流水线

### 第 1 步：只读环境快照（8 项，逐项给证据）

按顺序采，每项都记「值 + 取自哪条命令」。采不到就记「未验证 + 原因」。

口径：文中的 `<pkg>` 指安装后的 `dsh-ops-preset` 包根。当前 DSH 的 `skill` 工具会返回技能基目录（位于 `OPSskill/common/<技能名>`），从基目录上溯三级即包根；旧宿主取 `<profile>\node_modules\dsh-ops-preset`。命令里的脚本路径先按包根拼成绝对路径，不依赖当前工作目录。

1. **插件版本号**：读安装副本的 `package.json` 的 `version`，并与 `CHANGELOG.md` 顶部条目比对（不一致本身就是一条 Bug）。命令：`Get-Content <pkg>\package.json -Raw | ConvertFrom-Json | Select version`（Windows）/ `node -p "require('<pkg>/package.json').version"`（两端通用）。
2. **包名与安装位置**：`name` 必须是 `dsh-ops-preset`；位置只记「相对 profile 的 `node_modules/dsh-ops-preset`」，**绝对路径一律不进报告**（只写 `<INSTALL_DIR>`）。
3. **当前沟通深度档位**：优先调 `ops_prefs_status`；工具不可用时读设置行的 `communicationLevel`（`level_1_weishi` / `level_2_shitu` / `level_3_yushu` / `level_4_tongxuan`），并换成中文 `未识 / 识途 / 驭术 / 通玄` 写进报告。读不到就写「未配置 → 兜底未识」。
4. **运行形态（标准版 vs `dsh-move` 便携版）**：看宿主可执行文件所在根是否有便携布局（同级 `resources/app`、自带 `node`/`pnpm`），以及 `DSH_HOME` 是否指到便携根；再看 profile 目录是 `%USERPROFILE%\.dsh` 还是便携根下的 `data`。判不出就写「未判定」，不要猜。
5. **OS 类型与版本**：Windows 记 `$PSVersionTable` 的 `PSVersion` + `[Environment]::OSVersion.VersionString`；Linux 记 `uname -srm` + `/etc/os-release` 的 `PRETTY_NAME`。只记版本，不记主机名。
6. **核心配置文件完整性**：`cordis.patch.yml`、`package.json`、`settings/comm-depth.json`、`settings/first-run.json`、`lib/prefs.js` 是否都在、能否解析（YAML/JSON 语法）、`package.json` 是否**误加了 `exports`**（有就是 Bug）。解析用只读方式：`ConvertFrom-Json` / `node -e` 读一遍，不写回。
7. **只读自检摘要**：`node <pkg>\tools\check-preset.mjs`、`node <pkg>\tools\plugin-selftest.mjs`、仓库根 `--patch <pkg>\cordis.patch.yml --dump-config` 三件的**退出码 + 一行结论**。这三个都是只读的；跑不动本身就是最强证据（把首行报错原文抄进报告）。
8. **宿主侧报错**：会话里的第一条报错原文、插件行是否被 `disabled` 守卫跳过、`stderr` 首行。原文照抄，不改写措辞——作者要的就是原文。

采样纪律：一次采完再判断，不要边采边猜；每类命令带超时（`-TimeoutSec` / `timeout`），海量日志只取尾部 200 行。

### 第 2 步：根因初筛（本机环境 / 误配置 vs 预设自身）

先按「最便宜的解释」排，能排除的排掉，再往预设身上推。

| 序 | 常见本机/配置原因 | 只读判据 | 结论落点 |
|---|---|---|---|
| A | 没装或装错位置 | `node_modules/dsh-ops-preset` 不存在、版本号与 CHANGELOG 不符、`name` 不是 `dsh-ops-preset` | 本机环境：重装（指引，不代做） |
| B | 前置依赖缺失 | `node` / `pnpm` 不在 PATH、版本低于 `package.json` 的 `engines`（若有） | 本机环境：装 Node 22+ |
| C | 目录权限受限 | 读 profile 目录报 `EACCES` / `EPERM`、文件所有者为他人、只读挂载 | 本机环境：改权限（L1，走闸门） |
| D | 配置语法损坏 | `cordis.patch.yml` YAML 解析失败、`*.json` 解析失败（报错带行号） | 误配置：按行号修（L1，走闸门） |
| E | 环境变量缺失/冲突 | `DSH_HOME` 指到不存在的目录、被设成相对路径、多个 profile 混用 | 误配置：明确当前 profile |
| F | 老版本残留 | 旧包名目录并存、旧 `cordis.patch.yml` 未刷新、`lib/` 缺失（阶段二功能） | 本机环境：重装刷新 |
| G | 宿主版本漂移 | 宿主 `dsh` 版本与自检基线不符，插件名在新树里改名/消失 | 预设契约：记进报告，作者修 |
| H | 预设规则冲突 | 两条 persona 规则互相压制、路由命中错技能、菜单表与实物不符 | **预设自身 Bug** → 第 3 步 |
| I | 代码缺陷 | 自检脚本失败、`apply` 抛错、`--dump-config` 缺 `ops-prefs`、`JsonSchemaError` | **预设自身 Bug** → 第 3 步 |
| J | 未知 | 以上都不成立、报错无可复现路径 | 记「根因未定 + 最可能的 2 个假设及各自验证方法」→ 第 3 步 |

分流口径：

- 命中 A–F → **本机环境/误配置**：按当前沟通深度档位直接给解决指引（命令完整、可复制），**到此结束，不导出报告**；除非用户明确说「不管是不是我的问题，我都要报一份」。
- 命中 G–J 或 A–F 全排除 → **进第 3 步**。G 要额外写清「宿主版本 vs 自检基线」两个数字。
- 边界情况（同时像 A 又像 I）→ 先把 A 的可验证项验完（重装一次、清 profile 缓存一次都算写入，**要用户自己动手**），仍不成立再判定为预设 Bug，并在报告里写「本机侧已排除：…」。

### 第 3 步：强制脱敏 + 标准化报告

顺序不能颠倒：**先脱敏，再拼报告**。先拼后脱会漏掉标题和复现步骤里的路径。

脱敏规则（逐条替换，顺序执行；左边是模式，右边是占位符）：

| # | 目标 | 模式（正则要点） | 占位符 |
|---|---|---|---|
| 1 | 本机用户名 | 运行时取 `$env:USERNAME` / `$USER` 的原值，全量替换 | `<USER>` |
| 2 | 用户主目录 | `C:\Users\<任意>\…`、`/home/<任意>/…`、`/Users/<任意>/…` | `<HOME>` |
| 3 | 其它盘符/绝对路径 | `[A-Za-z]:\…`、`\\<主机>\<共享>\…` | `<PATH>` / `<UNC>` |
| 4 | 私网 IP | `10.x`、`127.x`、`192.168.x`、`172.16–31.x` | `<PRIVATE_IP>` |
| 5 | 公网 IPv4 / IPv6 | 普通四段点分、含 `:` 的 IPv6 | `<IP>` |
| 6 | 域名 / FQDN | 至少两段点分且顶级域为字母 | `<DOMAIN>` |
| 7 | Token / 密钥 | `sk-`、`ghp_`、`xox?-`、`AKIA` 前缀串；`token\|secret\|password\|passwd\|api_key\|authorization` 后的值 | `<TOKEN>` / `<REDACTED>` |
| 8 | 邮箱 / 账号 | 邮箱整体；`user=`、`account=`、`@` 前的主机账号 | `<EMAIL>` / `<ACCOUNT>` |
| 9 | 主机名 / 计算机名 | 运行时取 `$env:COMPUTERNAME` / `hostname` 原值全量替换 | `<HOST>` |
| 10 | 会话标识 | `?token=…`、`/s/<id>`、`chat_id`、session 目录名 | `<SESSION>` |

两条硬规则：

- **作者邮箱例外**：`xlixseek@gmail.com` 是报告要发往的地址，脱敏流水线必须**保护**它（先换成内部占位符，脱敏完再还原），不能被第 8 条吃掉。
- **不允许「部分脱敏」**：同一份报告里出现 `<USER>` 的同时又露出真实用户名，比完全不脱敏更糟——那说明规则漏了变体。发现漏网就把输入重跑一遍，不要手改一处交差。

用脚本跑，不靠肉眼：`<pkg>/tools/redact-diag.ps1`（`-InFile` 原始上下文 / `-OutFile reports/bug_report-<TAG>-<YYYY-MM-DD>.md` / `-SelfTest` 自检）。脚本只读输入文件、只写输出文件，不改输入；同一行里多条命中按上表顺序替换；结束时打印每条规则命中的条数，便于核对。

报告模板（**逐字用这五段标题**，缺段就算不合格）：

````markdown
收件人：xlixseek@gmail.com
建议邮件标题：[DSH-OPS Bug] <一句话异常摘要> (v<版本号> / <未识|识途|驭术|通玄>)

## 1. 现象描述
<一两句话：看到什么、从什么时候开始、每次都能复现还是偶发。原文报错放下面代码块。>

```
<报错原文，已脱敏>
```

## 2. 触发操作
<出错前做了什么：从哪一步开始、点了什么、说了什么、装了/改了什么。按时间顺序，一行一步。>

## 3. 初步定位结果
- 判定：<本机环境|误配置|预设自身 Bug|根因未定>
- 命中项：<第 2 步表里的 A–J 编号 + 名称>
- 依据：<哪条命令的哪一行输出支撑这个判断>
- 已排除：<A–F 里已经验证不成立的项，逐条写「已排除」+ 依据>
- 最可能假设（根因未定时）：<假设 1 + 验证方法> / <假设 2 + 验证方法>

## 4. 脱敏环境快照
| 项 | 值 |
|---|---|
| 插件版本 | <version> |
| 包名 | dsh-ops-preset |
| 安装位置 | <INSTALL_DIR>（仅相对路径） |
| 沟通深度 | <档位中文名>（<枚举>） |
| 运行形态 | <标准版|dsh-move 便携版|未判定> |
| OS | <Windows xx / PowerShell x.y | Linux 内核 / 发行版> |
| 宿主版本 | <dsh 版本>（自检基线 0.2.2-rc.5） |
| 自检结论 | check-preset <exit/结论>；plugin-selftest <exit/结论>；dump-config <exit/结论> |
| 配置完整性 | cordis.patch.yml <OK/异常>；package.json <OK/有 exports=异常>；settings/*.json <OK>;lib/prefs.js <OK/缺失> |

## 5. 复现步骤
1. <最小步骤 1>
2. <最小步骤 2>
3. <期望结果 vs 实际结果>
````

导出后的收尾话术（按档位，见第 3 节）：**未识 / 识途** 要说清「已经帮你把名字、路径、IP 都换掉了，直接整段复制发到 xlixseek@gmail.com 就行」；**驭术 / 通玄** 一句话交代脱敏位点与例外项即可。

## 3. 四档沟通深度适配

同一套技术流程，四种说法。档位以 `ops_prefs_status` 的 `communicationLevel` 为准（未配置按「未识」）。

- **未识**：第一句先安神——「我在帮你安全检查原因，**不会改动你电脑上的任何文件**」。需要补充现象时给 **2~4 个大白话选择题**（「是刚装完就这样 / 还是用了一阵才这样 / 记不清」），一次只问一组。报告给出后说：「下面整段直接复制，发到 `xlixseek@gmail.com` 就行，个人路径和名字我已经帮你隐藏了。」
- **识途**：一句话交代「只读排查，不动配置」，然后「动作 + 一句话原因」；缺信息时补一组轻量选择题（OS / 安装方式 / 是否重装过）。导出后说明「脱敏位点：用户名、路径、IP、域名、Token；作者邮箱保留」。
- **驭术**：跳过客套，直接给：命中项编号 → 依据（命令 + 输出行）→ 已排除项 → 判定 → 报告。只补一句「全程只读，未改动现场」。
- **通玄**：零铺垫，按根因假设与边界推演：命中 `H`/`I` 时点明**冲突的两条规则原文**或**抛错的代码路径与入参**，给出最小复现与「为何只有这台机器命中」。报告附「脱敏位点清单 + 例外项 + 未验证项」。

四档只改表达与提问方式：只读边界、脱敏底线、三道闸门在任何档位同等生效，低档不减免脱敏，高档不跳过确认。

## 4. 脱敏前后对照（写报告时对照自查）

| 原始 | 脱敏后 |
|---|---|
| `C:\Users\alice\AppData\Roaming\npm\node_modules\dsh-ops-preset` | `<HOME>\AppData\Roaming\npm\node_modules\dsh-ops-preset` |
| `/home/alice/.dsh/profiles/web/cordis.patch.yml` | `<HOME>/.dsh/profiles/web/cordis.patch.yml` |
| `dsh web: http://127.0.0.1:11669/?token=abc123DEF` | `dsh web: http://<PRIVATE_IP>:11669/?token=<TOKEN>` |
| `ProxyServer=192.168.1.1:7890` | `ProxyServer=<PRIVATE_IP>:7890` |
| `Authorization: Bearer eyJhbGciOi…` | `Authorization: Bearer <TOKEN>` |
| `git@github.com:someone/repo.git` | `<ACCOUNT>@<DOMAIN>:<PATH>` |
| `nas01.corp.internal:5000` | `<DOMAIN>:5000` |
| `xlixseek@gmail.com` | `xlixseek@gmail.com`（**例外：原样保留**） |

自查三问：① 报告里还能不能看出这台机器是谁的？② 路径还能不能反推出用户名或部门？③ 有没有整段贴进来的日志忘了过脚本？

## 5. 常见误判与自检

- **把「本机没装好」报成预设 Bug**：版本号、包名、`node_modules` 路径三项先验；三项都对才谈代码缺陷。
- **把 `disabled` 守卫当成 Bug**：老安装副本缺 `lib/prefs.js` 时设置行会整行跳过（守卫求值为真），重装即恢复——这是设计，不是故障，报告里要写明「已识别为守卫跳过」。
- **只看 stderr 不看 stdout**：冷启动失败常只有 stdout 一行；两端都取首尾各 20 行。
- **脱敏漏在标题里**：邮件标题里的摘要最容易带主机名/路径，标题也要过一遍脚本。
- **把「未验证」写成「正常」**：读不到就写读不到，这是报告可信度的来源。
- 交付前自检：五段齐全？收件人与标题占位符填了？`<USER>` / `<HOME>` / `<IP>` / `<TOKEN>` 都换成占位符了？`xlixseek@gmail.com` 还在？报告落在 `reports/` 下了？

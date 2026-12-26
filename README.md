# dsh-ops-preset —— DSH 的「运维模式」预设

[![release](https://img.shields.io/github/v/release/xlixseek/dsh-ops-preset?include_prereleases&label=release)](https://github.com/xlixseek/dsh-ops-preset/releases)
[![changelog](https://img.shields.io/badge/changelog-CHANGELOG.md-lightgrey)](CHANGELOG.md)
[![license](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![platform](https://img.shields.io/badge/platform-Windows%20%7C%20Linux-lightgrey)](#)
[![shell](https://img.shields.io/badge/shell-PowerShell%205.1%2B-5391FE)](#)
[![DSH](https://img.shields.io/badge/DSH-0.2.2--rc.5%20%7C%200.3.0--rc.5-4B32C3)](#)

给 [DSH](https://github.com/deepseek-ai/deepseek-harness) 加一个面向现场运维的 agent 模式：**先取证后动手、只读优先、变更必带备份与回滚、结论结构化**。

- **不改宿主**：一个 `cordis.patch.yml` + 一套私有技能目录 + 轻量本地设置/自检行，没有宿主代码、没有 native 依赖、不写注册表。
- **不改他人**：只 `insert` 自己的四行（`preset-ops`、`ops-prefs`、`ops-toolcheck`、`ops-preset-ui`），不动 profile 里任何已有行，删除 bundle 后不再加载。
- **两边通用**：同一份目录既能装进原生 dsh 的 profile，也能装进 `dsh-move` 便携版的 `.dsh` —— 因为「模式」本身就是 profile 层的一行配置。

## 预览

以下截图来自 DSH Move 中的运维模式预设：

![首次加载声明弹窗与四档沟通深度](assets/OPS-1.png)

*首次加载声明弹窗与四档沟通深度选择。*

![输入框沟通深度快捷切换](assets/OPS-2.png)

*输入框底部的沟通深度快捷切换菜单。*

![Windows 技能菜单与工具集自检](assets/OPS-3.png)

*Windows 技能菜单与首轮工具集自检。*

## 定位：给所有人用的 Windows / Linux 系统排障预设

这个预设不是「运维专家的专用面板」，而是**从完全不懂到资深运维共用同一套排障流程**：谁在提问、它怎么听懂你、能替你动手到哪一级，三件事分开控制。

| 你是谁 | 默认档位 | 看到的回答 |
|---|---|---|
| 完全不懂电脑，只会说「帮我修好」「连不上怎么办」 | **未识**（默认） | 不长篇猜，先给 2~4 个一眼能懂的选项让你点；一句话说清这步会不会丢数据；修完给「好了 / 还不行」确认项 |
| 懂一点，想听懂原因 | **识途** | 步骤 + 一句话通俗原因；专业词首次出现附白话翻译 |
| 熟悉运维或开发，能读命令与日志 | **驭术** | 排查路径 → 可执行命令 → 验证点 → 回滚方案，跳过科普 |
| 资深排障，要信息密度 | **通玄** | 关键术语加粗扫读，直击根因、状态流转与边界权衡 |

同一台机器、同一个问题，两种提问的差别：

- **小白**问「C 盘红了怎么办」→ 先用 `系统盘清理.skill`（`ops-win-sysdisk-clean`）跑一轮 L0 只读扫描（免授权），给一张「谁占了空间」的人话清单；再说清哪些能删、删了会怎样，等你点头才动手，删完给复验命令。
- **专家**说「按 ops-win-sysdisk-clean 出 S0–S3 分级，S3 一律不碰，给回滚」→ 直接给分级表 + 清理提案 + 复验与回滚命令，不解释基础概念。

**四档只改沟通方式，不改安全闸门**：L0–L4 定级、三道闸门（核对校验 → 危险操作确认 → 人工最后授权）、只读优先在任何档位同等生效。

- **先只读，后动手**：排查阶段默认只跑只读命令（看状态、看日志、看配置、测连通），L0 免授权直接做；要写、要重启、要删、要改配置，先给影响面与回滚，再等一句「执行」。
- **变更带护栏**：每次写入先定级（L1 配置 / L2 服务启停 / L3 网络与防火墙 / L4 驱动与内核），附备份路径、完整回滚命令与复验命令；命中 L4 红线直接给拦截回执（目标 / 为什么危险 / 可逆性 / 替代方案）。
- **首条回复带状态角标**：每个新会话的第一条回复，第一行是 `〔档位 · 安全档 · 状态〕`，例如 `〔未识 · L0 只读 · 三道闸门生效〕`、`〔驭术 · L2 已授权 · 三道闸门生效〕` —— 一眼看到「当前用哪档、已授权到哪一级」。角标只是状态提示，不替代变更单、不替代当次确认。
- **出问题能反馈**：预设本身报错、技能菜单或路由不对时走 `Bug反馈.skill`（`ops-bug-triage`）：只读初筛 → 判定是本机环境还是预设缺陷 → 过 `tools/redact-diag.ps1` 脱敏后落一份 `reports/bug_report-<TAG>-<YYYY-MM-DD>.md`；用户名、家目录、绝对路径、IP、域名、Token、账号一律换占位符，写盘只有这一个出口。
- **顺手能看能交付**：取证报告可归档成 Word / PDF（`tools/archive-host-info.ps1`），源 `.md` 始终保留。

### 预设卡片简介（`设置 → Agent 预设`）

卡片上那行简介是刻意压短的（**59 字**，卡片按单/双行截断，长文案只会被吃掉尾巴）：

> 面向小白到专家的 Windows / Linux 系统排障预设：大白话提问、四档沟通深度，先只读后动手、变更前先确认。

### 关于「模式说明 / 如何使用」

这两处引导**当前宿主没有挂载点**，实测结论（`dsh 0.2.2-rc.5`）：

- 设置页里「模式说明 / 如何使用」两个按钮只在 `presetGuide(row.id, ...)` 返回非空时才渲染（`dsh-client-ui-agent-preset/src/client/AgentPresetSection.tsx:115`、`:142-147`）；而 `presetGuide` 只对 `standard` / `ptc` / `minimal` / `cordis` 四个**内置** id 有硬编码文案（`PresetGuideDialog.tsx:19-23`、`:32-33`：`trust === 'system'` 才查表，用户/自定义预设一律拿 `undefined`）。
- 预设定义类型 `PresetDefinition`（`dsh-agent-preset-registry/src/definition.ts`）只有 `id` / `name` / `description` / `order` / `plugins` 五个字段，`@deepseek-ai/dsh-agent-preset` 的 `static Config` 同构，**没有** guide / usage / modeDescription 之类字段可写。

所以本仓库不编造无效字段（写了也不会被渲染），而是把「模式说明 / 如何使用」放进文档并逐版对齐：本 README 的「定位」「沟通深度四档」「首次加载声明弹窗与插件设置」「安装」「自检」五节就是完整的模式说明与使用指引，卡片只保留一行简介。

## 版本号规范

当前版本：**`0.2.0-alpha.4`**（代码基线 `6e5d458`；发版后后续开发版本按 `0.2.0-alpha.5` 推进）。规则只有两条，历史 `0.1.0-alpha.1`–`0.1.0-alpha.9` 条目与 `0.1.0-rc.1`/`rc.2` 属旧体系（CHANGELOG 里原文保留）：

- **迭代期**：`<X.Y.Z>-alpha.<N>`，`N` 从 1 开始，每改动一次只递增 1（`0.1.1-alpha.1` → `0.1.1-alpha.2`…）。点号是分隔符，`alpha1` / `alpha-1` / `alpha.01` 不接受。
- **转正**：在同一 `<X.Y.Z>` 上确认正式版时去掉后缀，直接写 `<X.Y.Z>`（例如 `0.1.1`）。
- 不再使用 `rc` / `beta` 通道。

约束：`package.json` 的 `version` 必须匹配 `^\d+\.\d+\.\d+(?:-alpha\.[1-9]\d*)?$`，且与 `CHANGELOG.md` 顶部条目一致；`tools/ops-verify.ps1` 断言版本格式（含 `0.1.1-alpha1`、`0.1.1-rc.1`、`0.1.1-alpha.01` 等反例必须被拒，`0.1.1-alpha.1`、`0.1.1` 必须被接受）、CHANGELOG 顶部一致性，以及本小节的规则原文存在。

## 工具集自检（起手核对 / 防压缩复检 / 缺口按需提醒）

预设里写的工具名不等于当前宿主真挂了那个工具：宿主升级会改名，用户装别的 bundle 会换工具面，预设有意关掉的（`apply_patch` / `interrupt_agent`）还不算缺口。工具集自检就是给「自信调用不存在的工具」和「一上来罗列一堆缺工具」这两个毛病各上一道闸。

- **契约**：`settings/tool-selfcheck.json`（13 分类 / 40 个工具条目 / `excluded` 白名单），单一数据源。
- **判定**：`lib/toolcheck-core.js` 纯函数，输出 `ok` / `degraded` / `blocked` 三态；平台过滤后固定契约 Windows 与 Linux 各 38 项（对侧 shell 不参与）。0.3.0-rc.5 的 `cua_run_code` 是 `dynamic` 可选工具，仅真实挂载时进入分母（39 项），未开启时保持 38/38 且不算缺口。
- **入口**：`lib/toolcheck.js` 注册只读工具 `ops_tool_snapshot`（`reason`：`session-start` / `first-turn` / `menu` / `after-compaction` / `task-gap` / `manual`，`need` 点名本步要用的工具）。工具清单优先走 `getAll(exec.agent)`（0.3.0-rc.5），旧宿主回退 `definitions(exec.agent)` / `schemas(exec.agent)`（0.2.2-rc.5）；拿不到 agent 时退回无作用域查询与进程级签名。
- **四时机**：① 新会话起手（含用户第一句就是唤出菜单 / 换档）先核对，把 `工具 已核检 N/M` 并进首条角标，**无任务目标时不列全量缺口**；② 上下文压缩后复检并明确写「已重新核对当前工具集」；③ 菜单 / `toolcheck` 口令出全表；④ 某一步真要用的工具不在才提醒，且必须二选一——能降级就说清缺什么、换成什么继续，不能降级就说清卡在哪、怎么补。`available` 里没有的工具不许写进结论。

机制细节与加工具流程见 `docs/tool-selfcheck.md`，口径见技能 `OPSskill/common/ops-tool-selfcheck`。

## 技能菜单展示（`<功能简称>.skill` + 多语言 + 平台路由）

运维模式的人设里给技能菜单定了统一渲染口径：第一列标题固定 `Skill`，内容用 `<功能简称>.skill`，用途列末尾用括号标真实 slug，点编号、说展示名、说真实 slug、说自然语言意图都落到同一份技能。

技能按平台分三组：`common`（跨平台 4 份）、`win`（Windows 23 份）、`linux`（Linux 13 份），共 40 份。菜单默认**按当前 OS 自动过滤**：Windows 只出 `common + win`（27 份），Linux 只出 `common + linux`（17 份）。判定靠工具面（`tool-bash` 可用而 `tool-pwsh` 被禁用 ⇒ Linux；反之 ⇒ Windows），判不出一句就问，不许猜。跨平台审阅时用口令手动呼出：`linuxskill`（Linux 视图）、`winskill`（Windows 视图）、`allskill` / `全部技能`（40 份全出，带平台标记）；`toolcheck` / `工具自检` 直接出工具快照表。

中文（Windows 视图）：

| # | Skill | 用途 / Purpose | 授权级别 / Access |
|---|---|---|---|
| 1 | `Windows排障.skill` | 常规只读取证主清单，14 维（`ops-win-host-triage`） | L0 只读免授权 |
| 2 | `Win快检.skill` | 5 组 L0 探针 / 30 秒体检（`ops-win-quick-triage`） | L0 只读免授权 |
| 3 | `蓝屏定因.skill` | 模拟器 VMM 蓝屏收敛（`ops-emulator-vmm-bsod`） | L0 取证 / L2 驱动改动 |
| 4 | `系统盘清理.skill` | 单系统盘占用扫描 + S0–S3 分级清理（`ops-win-sysdisk-clean`） | L0 扫描 / 清理按级走闸门 |
| 5 | `全盘清理.skill` | 多盘/全盘空间画像 + 跨盘清理规划（`ops-win-fulldisk-clean`，主技能附属） | L0 全盘画像 / 逐盘 S0–S3 |
| 6 | `网络急救.skill` | 网页打不开/网速慢/代理残留/DNS/Hosts（`ops-win-net-rescue`） | L0 只读诊断 / 修复走闸门 |
| 7 | `卡顿揪凶.skill` | 卡顿/风扇/开机慢/进程能不能关；含按物理盘 I/O 延迟、IOPS、队列与进程 I/O 关联（`ops-win-perf-triage`） | L0 只读诊断 / 处置走闸门 |
| 8 | `流氓清道夫.skill` | 弹窗广告/捆绑推广/卸载残留/主页与快捷方式劫持，线索三档不给定罪（`ops-win-adware-audit`） | L0 只读侦察 / 处置走闸门 |
| 9 | `新机验机.skill` | 新机与二手验机：硬件画像/SMART/电池/激活/BitLocker 保护器摘要（仅存在性/长度，不回显恢复密码）（`ops-win-newpc-check`） | L0 只读核验 / 调整走闸门 |
| 10 | `进程溯源.skill` | 后台进程来源与拉起链：L1–L5 分级、svchost 拆解、计划任务/服务/Run 反查（`ops-win-process-provenance`） | L0 只读 / 处置另走闸门 |
| 11 | `服务溯源.skill` | 后台服务归属、依赖、ServiceDll 与启动链：S1–S5 分级（`ops-win-service-provenance`） | L0 只读 / 处置另走闸门 |
| 12 | `任务计划程序追源.skill` | 计划任务归属、触发器、动作与活跃拉起链：T1–T5 分级，识别高频唤醒与僵尸任务（`ops-win-task-provenance`） | L0 只读 / 处置另走闸门 |
| 13 | `Windows服务管理.skill` | Windows 服务/驱动、依赖链、启动类型与恢复策略、服务账户、SCM 事件与启动耗时的 G0–G8 只读诊断（`ops-win-service-manager`） | L0 只读诊断 / 写入按 L1–L4 |
| 14 | `Windows更新急救.skill` | Windows 10/11 更新失败、卡在检查/下载/安装、补丁后异常、待重启与组件异常的 G0–G8 只读诊断及修复门禁；Server 2022/2025 未覆盖；2026-12-22 已在 Windows 10 隔离 VM 执行 T01–T12（部分完成、未全量 PASS，见测试矩阵第 8 节）（`ops-win-update-rescue`） | L0 只读诊断 / 写入按 L1–L4 |
| 15 | `Windows安全审计.skill` | Windows 10/11 本机安全态势只读审计：账户/UAC、Defender/ASR、防火墙与暴露面、BitLocker/TPM/Secure Boot、审计日志、补丁与待重启摘要、远程管理面；G0–G8、90 秒/60 探针、8 个统一状态、24 条常见误判；Server 2022/2025 未覆盖，当前无 Win11 镜像；2026-12-25 W-03 首轮动态实测（Windows 10、管理员 PS5.1、Session 0，部分完成、未全量 PASS，见测试矩阵第 8 节）（`ops-win-security-audit`） | L0 只读诊断 / 写入按 L1–L4 |
| 16 | `Windows共享与ACL.skill` | Windows 10/11 桌面本机 SMB 共享、共享权限、NTFS ACL/属主/继承、路径链与重解析点、本地身份/有效访问线索、SMB 连接/映射与凭据冲突/多会话多身份线索（仅非秘密元数据）、SMB 安全配置、会话/打开文件摘要与异常共享面交叉验证；G0–G8、90 秒/60 探针、8 个统一状态、28 条常见误判；Server 2022/2025 未覆盖，当前无 Win11 镜像；2026-12-25 W-04 首轮动态实测（Windows 10、管理员 PS5.1、Session 0，部分完成、未全量 PASS；P0 DEF-W04-01 已于 2026-12-25 代码修复并在 Windows 10 隔离 VM 复测通过（G1–G4/T02–T05；整体仍未全量 PASS），见测试矩阵第 8 节）（`ops-win-share-acl`） | L0 只读诊断 / 写入按 L1–L4 |
| 17 | `Windows进程管家.skill` | Windows 10/11 桌面本机进程诊断与控制门禁：进程身份/资源/进程树/事件/线程模块线索，句柄/等待链工具盲区与异常进程交接；G0–G8、90 秒/60 探针、8 个统一状态、24 条常见误判；Server 2022/2025 未覆盖，当前无 Win11 镜像；2026-12-25 W-02 首轮动态实测（Windows 10、管理员 PS5.1、Session 0，部分完成、未全量 PASS）（`ops-win-process-manager`） | L0 只读诊断 / 写入按 L1–L4 |
| 18 | `Windows计划任务管家.skill` | Windows 10/11 桌面本机计划任务调度与执行失败诊断：触发条件、动作与目标、本地账户/SID 只读核对、条件设置、按任务过滤的历史事件与 System SCM 口径；G0–G8、90 秒/60 探针、8 个统一状态、24 条常见误判；Server 2022/2025 未覆盖，当前无 Win11 镜像；2026-12-25 W-05 已完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS，见 `docs/win-scheduler-test-matrix.md` 第 8 节）（`ops-win-scheduler`） | L0 只读诊断 / 写入按 L1–L4 |
| 19 | `Windows存储管理.skill` | Windows 10/11 桌面本机磁盘、分区、卷、挂载、文件系统、SMART/Reliability、Storage Spaces 的只读取证与变更门禁；含事件端过滤、Storage Spaces 通道与坏道 L0 直接证据口径；G0–G8、90 秒/60 探针、8 个统一状态、24 条常见误判；Server 2022/2025 未覆盖，当前无 Win11 镜像；2026-12-25 W-06 首轮动态实测（Windows 10、管理员 PS5.1、Session 0，部分完成、未全量 PASS，见测试矩阵第 8 节）（`ops-win-storage-manager`） | L0 只读诊断 / 写入按 L1–L4 |
| 20 | `Windows Server 专项排障.skill` | Windows Server 2022/2025 的 AD DS、DNS Server、DHCP、Group Policy、IIS、RDS 角色分支只读取证与变更门禁；区分 Server Core 与 Desktop Experience；G0–G8、90 秒/60 探针、8 个统一状态、24 条常见误判；排除 Win10/11 桌面、K8s/k3s、Linux 容器、Exchange/SQL 与远程扫描；动态测试未执行（`ops-win-server-triage`） | L0 只读诊断 / 写入按 L1–L4 |
| 21 | `Windows备份与恢复.skill` | Windows 10/11 与 Windows Server 2022/2025 的 VSS、备份作业、Windows Server Backup/`wbadmin`、系统还原、卷影副本、备份目标容量与恢复前核验 G0–G8 只读诊断；G0–G8、90 秒/60 探针、8 个统一状态、24 条常见误判；Server Core 仅能力探测，第三方完整恢复/Exchange/SQL/云备份控制台/BitLocker 密钥找回/远程扫描/真实恢复不在范围；2026-12-25 W-07 已在 Windows 10 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS，见测试矩阵第 8 节）（`ops-win-backup-recovery`） | L0 只读诊断 / 写入按 L1–L4 |
| 22 | `Windows Server 故障转移群集排障.skill` | Windows Server 2022/2025 的 WSFC 节点、Quorum/见证、群集网络、群集角色与资源、依赖/失败策略、群集共享卷、事件与日志的 G0–G8 只读诊断；区分 Server Core 与 Desktop Experience；90 秒/60 探针、8 个统一状态、24 条常见误判；Hyper-V/SQL Server/Exchange 等应用级恢复不在首批范围，动态测试未执行（`ops-win-cluster-triage`） | L0 只读诊断 / 写入按 L1–L4 |
| 23 | `Windows Server Hyper-V 排障.skill` | Windows Server 2022/2025（Server Core 与 Desktop Experience）Hyper-V 主机/VM 的 G0–G8 只读诊断：VMMS/Worker、VM 状态/Generation、VHDX/AVHDX/检查点链、vSwitch/vNIC/VLAN、动态内存与资源、Integration Services/Heartbeat 与事件；90 秒/60 探针、8 个统一状态、24 条常见误判；VMware/VirtualBox、K8s/k3s/LXC、客体 OS 与应用深度排障不在首批范围，动态测试未执行（`ops-win-hyperv-triage`） | L0 只读诊断 / 写入按 L1–L4 |
| 24 | `变更护栏.skill` | 变更单、备份回滚、复验，含 Linux 回滚模板（`ops-change-safety`） | L1–L4 按级门禁 |
| 25 | `事件报告.skill` | 七段报告骨架 + 归档（`ops-incident-report`） | L0 只读免授权 |
| 26 | `Bug反馈.skill` | 预设报错/工具异常：只读根因初筛 + 强制脱敏导出反馈（`ops-bug-triage`） | L0 只读 / 写盘只落报告 |
| 27 | `工具自检.skill` | 当前会话工具注册表快照与三态核对（`ops-tool-selfcheck`） | L0 只读免授权 |

中文（Linux 视图）：

| # | Skill | 用途 / Purpose | 授权级别 / Access |
|---|---|---|---|
| 1 | `Linux排障.skill` | 常规只读取证主清单，14 维；D13 使用 `dnf --cacheonly`，D2/D14 配可执行 `redact` 脱敏，并向四项 P1 主责技能做深挖交接（`ops-linux-host-triage`） | L0 只读免授权 |
| 2 | `Linux快检.skill` | 5 组 L0 探针 / 30 秒体检；含性能/软件包/进程/安全四项 P1 与容器/存储/调度/备份四项 P2 深挖交接（`ops-linux-quick-triage`） | L0 只读免授权 |
| 3 | `Linux网络急救.skill` | 网卡/地址/路由/DNS/端口/防火墙/SSH 分层急救，含 timesyncd/chrony/ntpd NTP 后端只读补证与向服务管理的交接，G0–G8（`ops-linux-net-rescue`） | L0 只读诊断 / 写入按 L1–L4 |
| 4 | `Linux服务管理.skill` | systemd unit/依赖/drop-in/运行环境/journal/启动耗时与服务管理，含 `Environment=` 脱敏、本地账户存在/锁定核对与非 systemd 边界，G0–G8（`ops-linux-service-manager`） | L0 只读诊断 / 写入按 L1–L4 |
| 5 | `Linux磁盘清理.skill` | 容量/inode/目录占用/已删除句柄/日志轮转/日志缓存/容器卷的分级取证与有界清理，含向容器/存储/调度/备份 P2 专项深挖交接，G0–G8（`ops-linux-disk-clean`） | L0 只读诊断 / 写入按 L1–L4 |
| 6 | `Linux性能揪凶.skill` | CPU、内存/swap、I/O、负载与进程卡顿的分层只读诊断和性能分级，G0–G8（`ops-linux-perf-triage`） | L0 只读诊断 / 写入按 L1–L4 |
| 7 | `Linux进程管家.skill` | 进程/线程身份与父子链、僵尸/孤儿、cgroup/systemd unit/容器/fd/socket 归属、等待与 OOM 线索及信号控制前风险，G0–G8（`ops-linux-process-manager`） | L0 只读诊断 / 写入按 L1–L4 |
| 8 | `Linux软件包管家.skill` | apt/dpkg 的包状态、源/密钥、锁与事务、依赖、版本/架构/pin/hold、更新历史与内核/重启影响；新增 DNF/RPM 与 ZYPP/RPM 只读分支（`--cacheonly` / `--no-refresh`、锁/状态/仓库/更新/补丁查询，静态设计待对应 VM 验证），G0–G8（`ops-linux-package-manager`） | L0 只读诊断 / 写入按 L1–L4 |
| 9 | `Linux定时任务管家.skill` | cron / anacron / at / systemd timer 的调度、触发、身份环境与执行结果只读诊断，补非 systemd 边界及向备份/容器/存储的深挖交接，G0–G8（`ops-linux-scheduler`）；Ubuntu 24.04.3 Server 首批基线，RHEL/SUSE 仅能力探测 | L0 只读诊断 / 写入按 L1–L4 |
| 10 | `Linux存储管理.skill` | 块设备/分区、fstab/UUID/PARTUUID、LVM、mdraid、文件系统/挂载、swap、systemd mount/swap、SMART/NVMe 与内核存储错误只读诊断，含 zfs/zpool 只读分支、非 systemd 边界与向容器/备份的深挖交接，G0–G8（`ops-linux-storage-manager`）；Ubuntu 24.04.3 Server 首批基线，RHEL/SUSE 仅能力探测 | L0 只读诊断 / 写入按 L1–L4 |
| 11 | `Linux容器排障.skill` | Docker/Podman 容器运行时、健康/重启、镜像/卷、网络/端口/DNS、日志与资源限额的 G0–G8 只读诊断与变更门禁（`ops-linux-container-triage`），补非 systemd 边界与向 backup-recovery 的深挖交接；Ubuntu 24.04.3 Server 首批基线，RHEL/SUSE 仅能力探测，Kubernetes/k3s/LXC 不纳入首批 | L0 只读诊断 / 写入按 L1–L4 |
| 12 | `Linux安全审计.skill` | Linux 本机安全态势只读审计：账户/组/sudoers、SSH 有效配置与登录记录、监听端口/暴露面、防火墙后端与规则、SELinux/AppArmor 与内核安全参数、审计/日志可见性、包更新与待重启摘要、风险证据与加固建议，G0–G8（`ops-linux-security-audit`）；补非 systemd 边界说明，RHEL/SUSE 补丁明细交包管家；Ubuntu 24.04.3 Server 首批基线 | L0 只读诊断 / 写入按 L1–L4 |
| 13 | `Linux备份与恢复.skill` | 备份任务与调度、目标/容量/保留、LVM/btrfs/ZFS 快照、产物/仓库与增量链、恢复就绪性、故障证据与只读诊断的 G0–G8（`ops-linux-backup-recovery`），补非 systemd 边界；Ubuntu 24.04.3 Server 首批基线，RHEL/SUSE 仅能力探测；实际恢复、删除备份或快照、改保留/加密策略按 L0–L4 走三道闸门 | L0 只读诊断 / 写入按 L1–L4 |
| 14 | `变更护栏.skill` | 变更单、备份回滚、复验，含 systemd/apt/dnf/nft 模板（`ops-change-safety`） | L1–L4 按级门禁 |
| 15 | `事件报告.skill` | 七段报告骨架 + 归档（`ops-incident-report`） | L0 只读免授权 |
| 16 | `Bug反馈.skill` | 预设报错/工具异常：只读根因初筛 + 强制脱敏导出反馈（`ops-bug-triage`） | L0 只读 / 写盘只落报告 |
| 17 | `工具自检.skill` | 当前会话工具注册表快照与三态核对（`ops-tool-selfcheck`） | L0 只读免授权 |

英文（Windows view）：

| # | Skill | 用途 / Purpose | 授权级别 / Access |
|---|---|---|---|
| 1 | `WinTriage.skill` | Baseline 14-dimension read-only triage（`ops-win-host-triage`） | L0 read-only |
| 2 | `WinQuickTriage.skill` | 5 L0 probes / 30-second check（`ops-win-quick-triage`） | L0 read-only |
| 3 | `BsodTrace.skill` | Emulator VMM BSOD narrowing（`ops-emulator-vmm-bsod`） | L0 evidence / L2 driver change |
| 4 | `SysDiskClean.skill` | Single system-disk scan + S0–S3 cleanup（`ops-win-sysdisk-clean`） | L0 scan / gated cleanup |
| 5 | `FullDiskClean.skill` | Multi-volume space profile + cross-disk cleanup plan（`ops-win-fulldisk-clean`, adjunct） | L0 profile / per-disk S0–S3 |
| 6 | `NetRescue.skill` | No-internet / slow / proxy residue / DNS / hosts（`ops-win-net-rescue`） | L0 read-only / fixes gated |
| 7 | `PerfTriage.skill` | Lag, fan noise, slow boot, killable processes; includes per-physical-disk I/O latency, IOPS, queue and process-I/O correlation (`ops-win-perf-triage`) | L0 read-only / actions gated |
| 8 | `AdwareAudit.skill` | Pop-ups, bundleware, leftovers, hijacked homepage/shortcuts - three-tier leads, no verdicts (`ops-win-adware-audit`) | L0 read-only audit / gated removal |
| 9 | `NewPcCheck.skill` | New/used PC check: hardware profile, SMART, battery, activation, BitLocker protector summary (presence/length only, never prints recovery keys) (`ops-win-newpc-check`) | L0 read-only / gated changes |
| 10 | `ProcessProvenance.skill` | Background process origins and launch chains: L1–L5, svchost breakdown, task/service/Run trace (`ops-win-process-provenance`) | L0 read-only / actions gated separately |
| 11 | `ServiceProvenance.skill` | Background service ownership, dependencies, ServiceDll and launch chain: S1–S5 (`ops-win-service-provenance`) | L0 read-only / actions gated separately |
| 12 | `TaskProvenance.skill` | Scheduled task ownership, triggers, actions and active launch chain: T1–T5, high-frequency wake-ups and zombie tasks (`ops-win-task-provenance`) | L0 read-only / actions gated separately |
| 13 | `WindowsServiceManager.skill` | Windows service/driver, dependency chain, start type and recovery policy, service account, SCM events and boot timing: G0–G8 read-only diagnosis (`ops-win-service-manager`) | L0 read-only diagnosis / changes L1–L4 |
| 14 | `WindowsUpdateRescue.skill` | Windows 10/11 Update failures, stalled scan/download/install, post-patch anomalies, pending reboot and component issues: G0–G8 read-only diagnosis and repair gates; Server 2022/2025 not covered (`ops-win-update-rescue`) | L0 read-only diagnosis / changes L1–L4 |
| 15 | `WindowsSecurityAudit.skill` | Windows 10/11 local security posture read-only audit: accounts/UAC, Defender/ASR, firewall and exposure, BitLocker/TPM/Secure Boot, audit logs, patch and pending-reboot summary, remote management surface; G0–G8, 90 s / 60 probes, 8 statuses, 24 common misjudgments; Server 2022/2025 not covered; no Windows 11 image available; 2026-12-25 W-03 initial dynamic run (Windows 10, admin PS5.1, Session 0; partial, not full PASS; see matrix §8) (`ops-win-security-audit`) | L0 read-only diagnosis / changes L1–L4 |
| 16 | `WindowsShareAcl.skill` | Windows 10/11 local SMB shares, share permissions, NTFS ACL/owner/inheritance, path chain and reparse points, local identity/effective-access leads, SMB connections/mappings and credential-conflict/multi-identity leads (non-secret metadata only), SMB security configuration, session/open-file summary and anomalous share-surface cross-check; G0–G8, 90 s / 60 probes, 8 statuses, 28 common misjudgments; Server 2022/2025 not covered, no Windows 11 image available; 2026-12-25 W-04 initial dynamic run (Windows 10, admin PS5.1, Session 0; partial, not full PASS; P0 DEF-W04-01; ShareType filter fixed and isolated-VM re-tested successfully 2026-12-25 (G1–G4/T02–T05; overall still partial, not full PASS); see matrix §8) (`ops-win-share-acl`) | L0 read-only diagnosis / changes L1–L4 |
| 17 | `WindowsProcessManager.skill` | Windows 10/11 desktop process diagnosis and control gates: identity/resources/process tree/events/thread and module leads, handle/wait-chain tool blind spots and abnormal-process handoff; G0–G8, 90 s / 60 probes, 8 statuses, 24 common misjudgments; Server 2022/2025 not covered, no Windows 11 image available, dynamic tests not executed (`ops-win-process-manager`) | L0 read-only diagnosis / changes L1–L4 |
| 18 | `WindowsScheduler.skill` | Windows 10/11 desktop scheduled-task diagnosis and execution-failure gates: triggers, actions/targets, local account/SID read-only verification, conditions, task-filtered history events and System SCM scope; G0–G8, 90 s / 60 probes, 8 statuses, 24 common misjudgments; Server 2022/2025 not covered, no Windows 11 image available; 2026-12-25 W-05 partial read-only run completed under admin PS5.1/Session 0, not full PASS (see `docs/win-scheduler-test-matrix.md` §8) (`ops-win-scheduler`) | L0 read-only diagnosis / changes L1–L4 |
| 19 | `WindowsStorageManager.skill` | Windows 10/11 desktop disks, partitions, volumes, mounts, file systems, SMART/Reliability and Storage Spaces read-only evidence with change gates; includes event-side filtering, Storage Spaces channel and bad-sector L0 direct-evidence boundary; G0–G8, 90 s / 60 probes, 8 statuses, 24 common misjudgments; Server 2022/2025 not covered, no Windows 11 image available; 2026-12-25 W-06 initial dynamic run (Windows 10, admin PS5.1, Session 0; partial, not full PASS; see matrix §8) (`ops-win-storage-manager`) | L0 read-only diagnosis / changes L1–L4 |
| 20 | `WindowsServerTriage.skill` | Windows Server 2022/2025 role-branch G0–G8 read-only triage and change gates for AD DS, DNS Server, DHCP, Group Policy, IIS and RDS; Server Core vs Desktop Experience; 90 s / 60 probes, 8 statuses, 24 common misjudgments; Win10/11 desktop, K8s/k3s, Linux containers, Exchange/SQL and remote scanning out of scope (`ops-win-server-triage`) | L0 read-only diagnosis / changes L1–L4 |
| 21 | `WindowsBackupRecovery.skill` | Windows 10/11 and Windows Server 2022/2025 VSS, backup jobs, Windows Server Backup/`wbadmin`, system restore, shadow copies, backup target capacity and pre-recovery checks: G0–G8 read-only diagnosis; 90 s / 60 probes, 8 statuses, 24 common misjudgments; Server Core capability probe only; third-party full restore, Exchange/SQL, cloud backup consoles, BitLocker key recovery, remote scanning and actual restore out of scope; 2026-12-25 W-07 initial read-only run completed on Windows 10 in an isolated VM under admin PS5.1/Session 0 (partial; not full PASS; see matrix §8) (`ops-win-backup-recovery`) | L0 read-only diagnosis / changes L1–L4 |
| 22 | `WindowsFailoverClusterTriage.skill` | Windows Server 2022/2025 WSFC nodes, quorum/witness, cluster networks, cluster roles and resources, dependencies/failure policies, cluster shared volumes, events and logs: G0–G8 read-only diagnosis; Server Core vs Desktop Experience; 90 s / 60 probes, 8 statuses, 24 common misjudgments; Hyper-V/SQL Server/Exchange application recovery out of scope in the first baseline, dynamic tests not executed (`ops-win-cluster-triage`) | L0 read-only diagnosis / changes L1–L4 |
| 23 | `WindowsHyperVTriage.skill` | Windows Server 2022/2025 (Server Core and Desktop Experience) Hyper-V host/VM G0–G8 read-only diagnosis: VMMS/Worker, VM state/Generation, VHDX/AVHDX/checkpoint chains, vSwitch/vNIC/VLAN, dynamic memory and resources, Integration Services/Heartbeat and events; 90 s / 60 probes, 8 statuses, 24 common misjudgments; VMware/VirtualBox, K8s/k3s/LXC, guest OS and deep application diagnosis out of scope in the first baseline, dynamic tests not executed (`ops-win-hyperv-triage`) | L0 read-only diagnosis / changes L1–L4 |
| 24 | `ChangeGuard.skill` | Change plans, backups, rollback（`ops-change-safety`） | L1–L4 gated |
| 25 | `IncidentReport.skill` | Seven-section report + archive（`ops-incident-report`） | L0 read-only |
| 26 | `BugReport.skill` | Preset/tool failures: read-only triage + redacted bug report（`ops-bug-triage`） | L0 read-only / report is the only write |
| 27 | `ToolCheck.skill` | Current-session tool registry snapshot and three-state check（`ops-tool-selfcheck`） | L0 read-only |

英文（Linux view）：

| # | Skill | 用途 / Purpose | 授权级别 / Access |
|---|---|---|---|
| 1 | `LinuxTriage.skill` | Baseline 14-dimension read-only triage（`ops-linux-host-triage`） | L0 read-only |
| 2 | `LinuxQuickTriage.skill` | 5 L0 probes / 30-second check with deep-handoff links to the four P1 and four P2 primary skills（`ops-linux-quick-triage`） | L0 read-only |
| 3 | `LinuxNetRescue.skill` | Interface/address/route/DNS/listener/firewall/SSH rescue with read-only timesyncd/chrony/ntpd NTP evidence and service-manager handoff, G0–G8（`ops-linux-net-rescue`） | L0 read-only / L1–L4 writes |
| 4 | `LinuxServiceManager.skill` | systemd unit/dependency/drop-in/runtime/journal/startup timing and service management with `Environment=` redaction, local account existence/lock checks and non-systemd boundaries, G0–G8（`ops-linux-service-manager`） | L0 read-only / L1–L4 writes |
| 5 | `LinuxDiskClean.skill` | Capacity/inode/directory/removed-handle/log-rotation/log-cache/container-volume triage and bounded cleanup, with P2 handoff to container/storage/scheduler/backup, G0–G8（`ops-linux-disk-clean`） | L0 read-only / L1–L4 writes |
| 6 | `LinuxPerfTriage.skill` | CPU, memory/swap, I/O, load and process-stall layered read-only triage with performance grading, G0–G8（`ops-linux-perf-triage`） | L0 read-only diagnosis / changes L1–L4 |
| 7 | `LinuxProcessManager.skill` | Process/thread identity and parent chains, zombie/orphan and cgroup/systemd unit/container/fd/socket ownership, wait and OOM leads, and pre-signal control risk, G0–G8（`ops-linux-process-manager`） | L0 read-only diagnosis / changes L1–L4 |
| 8 | `LinuxPackageManager.skill` | Ubuntu 24.04.3 Server apt + dpkg package state, sources and keys, locks and transactions, dependencies, versions/architectures/pins/holds, update history and kernel/reboot impact, G0–G8（`ops-linux-package-manager`）; dnf/zypper are capability probes only | L0 read-only diagnosis / changes L1–L4 |
| 9 | `LinuxScheduler.skill` | cron / anacron / at / systemd timer scheduling, triggers, identity and environment, execution results, explicit non-systemd boundary and deep handoff to backup-recovery/container-triage/storage-manager, G0–G8（`ops-linux-scheduler`）; Ubuntu 24.04.3 Server baseline, RHEL/SUSE capability probes only | L0 read-only diagnosis / changes L1–L4 |
| 10 | `LinuxStorageManager.skill` | block devices/partitions, fstab/UUID/PARTUUID, LVM, mdraid, filesystems/mounts, swap, systemd mount/swap, SMART/NVMe, kernel storage errors and zfs/zpool read-only branch, explicit non-systemd boundary and deep handoff to container-triage/backup-recovery, G0–G8（`ops-linux-storage-manager`）; Ubuntu 24.04.3 Server baseline, RHEL/SUSE capability probes only | L0 read-only diagnosis / changes L1–L4 |
| 11 | `LinuxContainerTriage.skill` | Ubuntu 24.04.3 Server Docker/Podman runtime, container health/restart, images/volumes, networks/ports/DNS, logs and resource-limit G0–G8 read-only diagnosis and change gates with explicit non-systemd boundary and backup-recovery handoff（`ops-linux-container-triage`）; RHEL/SUSE capability probes only; Kubernetes/k3s/LXC out of first-batch scope | L0 read-only / L1–L4 writes |
| 12 | `LinuxSecurityAudit.skill` | Ubuntu 24.04.3 Server local security posture read-only audit: accounts/groups/sudoers, effective SSH configuration and login records, listening ports/exposure, firewall backends and rules, SELinux/AppArmor and kernel security parameters, audit/log visibility, package-update and pending-reboot summary, evidence and hardening advice, G0–G8（`ops-linux-security-audit`）; RHEL/SUSE capability probes only | L0 read-only / L1–L4 writes |
| 13 | `LinuxBackupRecovery.skill` | Ubuntu 24.04.3 Server backup jobs and schedules, target/capacity/retention, LVM/btrfs/ZFS snapshots, backup artifacts/repositories and incremental chains, recovery readiness and fault evidence, plus explicit non-systemd boundary, with G0–G8 read-only diagnosis（`ops-linux-backup-recovery`）; RHEL/SUSE capability probes only; actual restore, backup/snapshot deletion and retention/encryption changes are L0–L4 gated | L0 read-only / L1–L4 writes |
| 14 | `ChangeGuard.skill` | Change plans, backups, rollback（`ops-change-safety`） | L1–L4 gated |
| 15 | `IncidentReport.skill` | Seven-section report + archive（`ops-incident-report`） | L0 read-only |
| 16 | `BugReport.skill` | Preset/tool failures: read-only triage + redacted bug report（`ops-bug-triage`） | L0 read-only / report is the only write |
| 17 | `ToolCheck.skill` | Current-session tool registry snapshot and three-state check（`ops-tool-selfcheck`） | L0 read-only |

语言判定顺序（人设原文）：系统/指令层指定语言 → 本轮用户消息语言 → 本会话用户最近一次主动说出的自然语言 → 简体中文。`Skill` 列名与 `.skill` 后缀是格式锚点，任何语言下都不翻译；只翻译功能简称、用途与授权级别。宿主 UI 的 `locale.preference` 只作用于界面文案、不进模型上下文，因此不作为判断依据。

## 沟通深度四档（未识 / 识途 / 驭术 / 通玄）

同一个「运维模式」，表达深度可调。四档**只改沟通方式**——术语密度、解释深度、澄清交互——**不改任何安全闸门**：L0–L4 定级、三道闸门、只读优先、高危二次确认在所有档位同等生效（低档不减免校验，高档不跳过授权）。

| 档位 | 枚举值 | UI 简介（设置项文案） | 执行策略 |
|---|---|---|---|
| **未识**（默认） | `level_1_weishi` | 如果没有计算机基础知识、不清楚自己的水平，或者经常给 Agent 发“帮我修好 / 怎么弄”这类许愿式提示词，请选择该模式。回答会尽量用简短大白话，遇到模糊需求时主动弹出选择题带你一步步确认。 | 极简大白话：短句优先、先给能直接做的动作、不解释原理；专业术语与英文黑话全部换成日常说法；高危操作用一句大白话点明后果；**许愿式提示词强制收敛成 1 组 2~4 个现象/目标选择题**，一次只推进一步 |
| **识途** | `level_2_shitu` | 具备基础电脑常识，希望看懂操作原因。回答会用通俗语言给出清晰步骤，遇关键概念顺手作简短白话说明，必要时通过轻量选择题确认环境与目标。 | 紧凑清晰：「步骤 + 一句话通俗原因」；常见技术词保留，首次出现时括号内附大白话翻译；模糊需求补 1 组轻量环境/目标选择题 |
| **驭术** | `level_3_yushu` | 熟悉常规运维或开发流程，能看懂命令、日志与配置。回答会跳过基础科普，直接给排查路径、执行步骤与回滚点，仅在缺关键参数时简短确认。 | 结构化：排查路径 → 可执行命令 → 验证点 → 回滚方案；标准行业术语、不做科普；只在缺关键 OS / 日志 / 变更范围参数时简短问一句 |
| **通玄** | `level_4_tongxuan` | 具备扎实底层与排障经验，追求高信息密度。回答会对关键专业名词做高亮强调便于扫读，直击根因、状态流转与边界权衡，不刻意堆砌生僻黑话。 | 零入门打断，按高阶假设与约束推演；关键专业名词用 **加粗** 高亮便于扫读；直击根因与边界权衡，不堆生僻黑话 |

**设置位置**：插件设置行 `ops-prefs` 的 `communicationLevel` 字段，值域为上面四个枚举，默认 `level_1_weishi`。没有旧键兼容回退；未配置、读不到、值不认识 → 一律按 **未识** 兜底，不猜「大概想要高档」；口头切换只活在本会话，用户说「以后都这样」才提示去设置里改。

**对话里临时换档（识别即生效，不用解释编号）**：说人话 / 简单点 / 别讲原理 → 未识；讲清为什么 / 通俗一点 → 识途；直接给命令 / 按运维来 → 驭术；上重点 / 说透根因 / 信息密度高一点 → 通玄。

**许愿式提问怎么收敛**：输入只给症状或愿望、缺对象/范围/时间窗/期望结果任一项（「电脑卡了帮我修好」「连不上怎么办」「清理一下」）即视为许愿式提示词。禁止长篇猜测，直接给 1 组 2~4 个大白话现象/目标选择题，一次只推进一步，末尾留「不确定 / 都不是」出口，选完给下一步动作 + 「好了 / 还不行 / 不确定」确认项。**例外**：只读取证不因缺信息停手——能直接查的先查（L0 免授权），拿查到的现象出选择题。

契约细节见 `docs/comm-depth.md` 与 `settings/comm-depth.json`；首次加载弹窗与插件设置持久化见下节。

## 首次加载声明弹窗、输入框快捷胶囊与插件设置（阶段二）

装进 profile 后，插件设置页会多出一张 **「沟通深度（运维模式预设）」** 卡片（由独立客户端包 `dsh-ops-preset-ui` 注册到插件的 `plugins.item` 槽位），四档一键切换；它读写的设置行是 **`ops-prefs`**，**升级后必须重启 DSH**（刷新页面不够，宿主只有重启才会加载 `ops-preset-ui` 这一行）；那一行只负责「存」：

| 设置键 | 类型 | 默认 | 作用 |
|---|---|---|---|
| `communicationLevel` | 四档枚举 | `level_1_weishi` | 当前沟通深度档位，人设路由器优先读它 |
| `hasAcceptedFirstRunNotice` | 布尔 | `false` | 首次加载声明是否已确认；为 `true` 后新会话不再自动弹窗 |
| `disclaimerAcceptedVersion` | 整数 | `0` | 已确认的声明版本；小于当前声明版本（`1`）时会再提示一次 |

另有 `acceptedLevelLabel` / `acceptedAt` 两个只读对照字段（确认时选中的档位中文名与 ISO 时间），不参与路由判定。

**首次弹窗**：进入运维模式的主视图且尚未确认声明时，先查一次状态，未确认就渲染一次声明卡——标题、四档单选（默认选中「未识」）、四条必读声明（AI 辅助与命令复核 / 隐私与脱敏 / 免责 AS-IS / 多用户与本地设置）、Bug 反馈渠道、底部「确认并开始使用」。标准模式等其他模式下不弹窗。声明卡文案来自 `settings/first-run.json`，四档名称与 UI 简介直接取 `comm-depth.json` 的 `tiers`（**只有一份原文**，不会两处漂移）。点确认后写入设置行，**之后新会话不再弹窗、不再追问档位**。

**换人或重看（两条路都能走）**：

- **插件页的「沟通深度」卡片**：在「插件」页的插件列表点进「沟通深度（运维模式预设）」卡片，四张档位卡直接点选（当前档位有选中标记、默认档有「默认推荐」标记），改完即写入 `ops-prefs` 并生效；卡片下方有三个动作：「查看使用与免责声明」**就地展开声明正文**（标题、四条条款、反馈渠道，不写任何设置）、「重置首次引导」（把 `hasAcceptedFirstRunNotice` 关回 `false`、声明版本归零，下次新会话重新弹窗，成功后卡片上的状态标记会立刻变成「未确认」）、「恢复默认档位」。该卡片只注册 `plugins.item` 槽位（0.2.2-rc.5 与 0.3.0-rc.5 都实测支持）；旧版曾用的 `settings.plugins.tab` 已随宿主 0.3.0-rc.5 移除，不再注册。**注意**：宿主不会「按 volatile 字段自动生成表单」，四档卡片是这个包自带的客户端组件（`ui/lib/client.js`），没有它插件页里看不到任何档位选项。
- **对话里说一句**：说「换人用 / 重新看声明 / 重置首次引导」，模型会调 `ops_prefs_reset`——`notice_only` 保留当前档位只重看声明，`full` 连档位一起回默认「未识」，重置后下一轮重新走一遍确认。
- **输入框底部快捷胶囊**：会话运行在运维模式且处于主视图时，输入框底部「工作区内修改 / 审批策略」与模型选择器之间会出现「沟通深度：\<档位\>」胶囊，点击展开四档菜单，选中即写入 `ops-prefs` 并持久化；快捷切换只改 `communicationLevel` 与 `acceptedLevelLabel`，不改动首次声明确认标记。标准模式或其他模式下胶囊自动隐藏。`ops-prefs` 通过 `systemPrompt.context` 动态注入当前档位，因此下一轮对话按新档位响应。该胶囊注册在 `conversation.input.left` 会话级槽位，0.2.2-rc.5 与 0.3.0-rc.5 槽位名一致，由组件按当前 preset 判定而非依赖版本特有的策略按钮文案。

**约束**：弹窗只改表达与澄清方式，`L0`–`L4` 定级、三道闸门、只读优先在任何档位、任何确认状态下同样生效。说明见 `docs/first-run.md`。

## 目录

| 路径 | 作用 |
|---|---|
| `package.json` | 包声明 + `dsh.bundle.patch` 指向下面的 patch |
| `cordis.patch.yml` | 四条 `insert`：`preset-ops`（`id: ops`、`name: 运维模式`、`order: 30`、59 字卡片简介）+ 人设（含四档沟通深度、首条回复状态角标、技能菜单规范）+ 工具面；以及 `ops-prefs` / `ops-toolcheck` / `ops-preset-ui` 三个运行时条目 |
| `OPSskill/` | **运维模式的私有技能根**：`skill-filesystem` 挂 `common`/`win`/`linux` 三个子目录（它只扫直接子目录、不递归），预设自带私有 `skills` 注册表，所以运维会话的技能菜单里不会出现宿主自带/用户级/项目级的技能 |
| `OPSskill/common/` | 跨平台技能（4 份）：`ops-change-safety`、`ops-incident-report`、`ops-bug-triage`、`ops-tool-selfcheck` |
| `OPSskill/win/` | Windows 技能（23 份）：`ops-win-host-triage`、`ops-win-quick-triage`、`ops-emulator-vmm-bsod`、`ops-win-sysdisk-clean`、`ops-win-fulldisk-clean`、`ops-win-net-rescue`、`ops-win-perf-triage`、`ops-win-adware-audit`、`ops-win-newpc-check`、`ops-win-process-provenance`、`ops-win-service-provenance`、`ops-win-task-provenance`、`ops-win-service-manager`、`ops-win-update-rescue`、`ops-win-security-audit`、`ops-win-share-acl`、`ops-win-process-manager`、`ops-win-scheduler`、`ops-win-storage-manager`、`ops-win-server-triage`、`ops-win-backup-recovery`、`ops-win-cluster-triage`、`ops-win-hyperv-triage` |
| `OPSskill/linux/` | Linux 技能（13 份）：`ops-linux-host-triage`、`ops-linux-quick-triage`、`ops-linux-net-rescue`、`ops-linux-service-manager`、`ops-linux-disk-clean`、`ops-linux-perf-triage`、`ops-linux-process-manager`、`ops-linux-package-manager`、`ops-linux-scheduler`、`ops-linux-storage-manager`、`ops-linux-container-triage`、`ops-linux-security-audit`、`ops-linux-backup-recovery` |
| `OPSskill/common/ops-change-safety` | 变更单模板、备份与回滚命令、四步复验、七条陷阱；回滚模板覆盖 Windows（服务/驱动/防火墙）与 Linux（systemd drop-in、apt 版本回装、dnf history、nft/iptables/firewalld 快照） |
| `OPSskill/common/ops-incident-report` | 七段运维报告骨架 |
| `OPSskill/common/ops-bug-triage` | **只读诊断与脱敏 Bug 反馈**（`Bug反馈.skill`）：第一步 8 项只读环境快照（版本号、安装位置、当前档位、标准版/`dsh-move` 便携版、OS、核心配置完整性、自检摘要）→ 第二步 A–J 根因分流（本机环境/误配置 vs 预设自身 Bug，前者只给指引、不出报告）→ 第三步 10 条脱敏规则 + 五段标准化报告（收件人 `xlixseek@gmail.com`、标题前缀 `[DSH-OPS Bug]`）；写盘唯一出口是 `reports/bug_report-<TAG>-<YYYY-MM-DD>.md` |
| `OPSskill/win/ops-win-host-triage` | Windows 14 维只读取证：系统基线、服务进程、端口连接、磁盘日志、计划任务自启、网络/DNS/代理/时间、防火墙、补丁、账号审计、崩溃与 WinDbg；含「每日只读取证定时任务（L0）」调度模板与归档 |
| `OPSskill/win/ops-win-quick-triage` | **Windows 精简快速巡检**（`quick triage`）：5 组 L0 只读探针，落盘 `host_info-WIN-QUICK-<DATE>.md`；按需加载，不随会话预读正文 |
| `OPSskill/win/ops-win-net-rescue` | **上网急救**（`网络急救.skill`）：四方向结论卡（本地没连上 / DNS 抽风 / 代理残留 / 目标侧）+ 五步 L0 链（网卡与 IP·DNS、网关→纯 IP→域名三层、系统代理与 WinHTTP、hosts 条目核查、关键服务与时钟）+ L1–L3 修复定级 + 八条误判 |
| `OPSskill/win/ops-win-perf-triage` | **卡顿揪凶**（`卡顿揪凶.skill`）：五类瓶颈结论卡 + 有界采样（`MaxSamples` / `Top 15`）+ Top 进程三榜 + 物理盘延迟/IOPS/队列与进程 I/O 关联（附归因限制）+ 进程人话翻译（能否结束与理由）+ 自启三分类 + 开机耗时 + 处置 L2–L4（对齐 `ops-win-process-manager`）+ 八条误判 |
| `OPSskill/win/ops-win-adware-audit` | **流氓清道夫**（`流氓清道夫.skill`）：近期安装与静默痕迹（时间窗 30–60 天、每类 40–60 条封顶）+ 自启/计划任务/服务与 `Get-AuthenticodeSignature` 验签 + 快捷方式与浏览器入口只读解析；线索分 🟢/🟡/🔴 三档不给定罪，处置按 L1–L4 走三道闸门 |
| `OPSskill/win/ops-win-process-provenance` | **进程溯源**（`进程溯源.skill`）：只读 L1–L5 分级，按家族折叠活动/后台进程，拆解 svchost/rundll32/dllhost；追踪计划任务（全部启用的非 Microsoft 路径）、服务、Run/RunOnce、启动文件夹与父链继承；每个 L4/L5 项给出来源、拉起源、人话关闭指引与盲区 |
| `OPSskill/win/ops-win-service-provenance` | **服务溯源**（`服务溯源.skill`）：只读 S1–S5 分级，采 ServiceName/DisplayName/Description、启动类型（含 Delayed-Auto）、ImagePath/ServiceDll、签名与厂商、依赖链、PID/资源、触发源与目录创建特征；S4/S5 逐项解释，处置交 `ops-change-safety` |
| `OPSskill/win/ops-win-task-provenance` | **任务计划程序追源**（`任务计划程序追源.skill` / `TaskProvenance.skill`）：只读 T1–T5 分级，全量枚举（含 `\Microsoft\` 与禁用任务），解析 XML 触发器 / 动作 / ComHandler 注册表与套壳剥离后的真实目标，按唯一路径去重验签并关联当前活跃进程/服务；T4 逐项给出人话版触发条件、静默参数、是否已拉起与人话版关闭指引，T5 给完整 XML / 路径 / 签名证据链；不禁用、不删除、不修改任务，处置交 `ops-change-safety` |
| `OPSskill/win/ops-win-service-manager` | **Windows 服务管理**（`Windows服务管理.skill` / `WindowsServiceManager.skill`）：G0–G8 只读诊断（环境与工具、运行时状态/进程/退出码、正反向依赖、注册表配置与 ServiceDll、服务账户/SID/ACL、事件日志与启动耗时、启动类型/触发、恢复策略、SCM 健康与时钟），90 秒总预算、顶层探针 ≤60、统一 8 个状态与 27 条常见误判；敏感值 `<redacted>` 脱敏，写入按 L0–L4 走三道闸门，高危服务额外确认，远程/管理面变更用带外控制台 + 快照 + 延时回滚，备份位于 `%ProgramData%\ops-win-service-manager\backups\<UTC>-<ID>\` |
| `OPSskill/win/ops-win-update-rescue` | **Windows 更新急救**（`Windows更新急救.skill` / `WindowsUpdateRescue.skill`）：Windows 10/11 桌面更新故障的 G0–G8 只读诊断（环境与工具、更新服务/共享宿主、更新历史/KB/错误码、事件与 CBS/DISM 日志、策略/缓存/代理、更新组件与磁盘、待重启与挂起、更新路径/BITS、交叉验证），90 秒总预算、顶层探针 ≤60、统一 8 个状态与优先级、17 条常见误判；敏感值 `<redacted>` 脱敏，L0–L4 与三道闸门、高危确认、带外控制台 + 可验证快照 + 延时回滚、备份回滚复验；Windows Server 2022/2025 未覆盖 |
| `OPSskill/win/ops-win-security-audit` | **Windows 安全审计**（`Windows安全审计.skill` / `WindowsSecurityAudit.skill`）：Windows 10/11 桌面本机安全态势的 G0–G8 只读取证（环境与权限/工具、本地账户/UAC/密码策略、Defender/ASR/排除项、防火墙/监听/暴露面、BitLocker/TPM/Secure Boot/Device Guard、审计策略/事件与 PowerShell 日志、补丁/待重启摘要、SMB/RDP/WinRM/SSH 远程管理面、交叉验证汇总），90 秒总预算、顶层探针 ≤60、统一 8 个状态与优先级、24 条常见误判；敏感值 `<redacted>` 脱敏，L0–L4 与三道闸门、带外控制台 + 可验证快照 + 延时回滚；Server 2022/2025 未覆盖、当前无 Windows 11 镜像；2026-12-25 W-03 已在 Windows 10 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS，见测试矩阵第 8 节） |
| `OPSskill/win/ops-win-share-acl` | **Windows 共享与 ACL**（`Windows共享与ACL.skill` / `WindowsShareAcl.skill`）：Windows 10/11 桌面本机 SMB 共享、共享级权限、NTFS ACL/属主/继承、共享路径祖先链与重解析点、本地身份/有效访问线索、SMB 连接/映射与凭据冲突/多会话多身份线索（仅非秘密元数据）、SMB 服务端/客户端安全配置、会话/打开文件摘要与异常共享面的 G0–G8 只读取证；90 秒总预算、顶层探针 ≤60、8 个统一状态与 28 条常见误判；敏感值 `<redacted>`，写入按 L0–L4 与三道闸门、带外控制台 + 可验证快照 + 延时回滚；Server 2022/2025 未覆盖，当前无 Windows 11 镜像；2026-12-25 W-04 已在 Windows 10 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS；P0 DEF-W04-01 已于 2026-12-25 代码修复并在 Windows 10 隔离 VM 复测通过（G1–G4/T02–T05；整体仍未全量 PASS），见测试矩阵第 8 节） |
| `OPSskill/win/ops-win-process-manager` | **Windows进程管家**（`Windows进程管家.skill` / `WindowsProcessManager.skill`）：Windows 10/11 桌面本机进程诊断与控制门禁的 G0–G8 只读取证（环境与工具、进程全景、目标身份、资源、进程树、事件、安全边界、线程/模块、汇总），补齐句柄/等待链工具盲区与异常进程交接说明；90 秒总预算、顶层探针 ≤60、8 个统一状态与 24 条常见误判；敏感值 `<redacted>`，结束/挂起/恢复/优先级/亲和性/服务宿主/内存 dump 等按 L0–L4 与三道闸门、高危确认、带外控制台 + 可验证快照 + 延时回滚；独立测试矩阵扩为 T01–T13（新增句柄/等待链盲区与异常交接用例）；Server 2022/2025 未覆盖，当前无 Windows 11 镜像；2026-12-25 W-02 已在 Windows 10 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS，见测试矩阵第 8 节） |
| `OPSskill/win/ops-win-scheduler` | **Windows计划任务管家**（`Windows计划任务管家.skill` / `WindowsScheduler.skill`）：Windows 10/11 桌面本机计划任务调度与执行失败诊断的 G0–G8 只读取证（环境与工具、任务清单与状态、触发器语义、动作与目标、运行身份与本地账户/SID 只读核对、条件与并发/重试、按任务过滤的历史事件与 System SCM 口径、失败链与交叉验证、汇总），90 秒总预算、顶层探针 ≤60、8 个统一状态与 24 条常见误判；敏感值 `<redacted>`，任务启停、触发条件、动作、身份与注册变更按 L0–L4 和三道闸门，带外控制台 + 可验证快照 + 延时回滚；独立测试矩阵扩为 T01–T14；Server 2022/2025 未覆盖，当前无 Windows 11 镜像；2026-12-25 W-05 已完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS，见 `docs/win-scheduler-test-matrix.md` 第 8 节） |
| `OPSskill/win/ops-win-storage-manager` | **Windows 存储管理**（`Windows存储管理.skill` / `WindowsStorageManager.skill`）：Windows 10/11 桌面本机磁盘、分区、卷、挂载、文件系统、SMART/Reliability、Storage Spaces 的 G0–G8 只读取证与变更门禁；补齐事件端过滤、Storage Spaces 通道与坏道 L0 直接证据口径；90 秒总预算、顶层探针 ≤60、统一 8 个状态与 24 条常见误判；敏感值 `<redacted>`，文件系统扫描/修复、分区/格式化/初始化/清盘、磁盘联机/脱机/只读切换、Storage Spaces 结构变更、驱动/固件变更按 L0–L4 与三道闸门，带外控制台 + 可验证快照 + 延时回滚；独立测试矩阵扩为 T01–T14；Server 2022/2025 未覆盖，当前无 Windows 11 镜像；2026-12-25 W-06 已在 Windows 10 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS，见测试矩阵第 8 节） |
| `OPSskill/win/ops-win-server-triage` | **Windows Server 专项排障**（`Windows Server 专项排障.skill` / `WindowsServerTriage.skill`）：Windows Server 2022/2025 的 AD DS、DNS Server、DHCP、Group Policy、IIS、RDS 角色分支 G0–G8 只读取证与变更门禁；区分 Server Core 与 Desktop Experience，90 秒总预算、顶层探针 ≤60、统一 8 个状态与 24 条常见误判；敏感值 `<redacted>`，角色/服务/复制/区域/作用域/GPO/站点/会话相关写入按 L0–L4 与三道闸门，带外控制台 + 角色原生备份/可验证快照 + 延时回滚；排除 Win10/11 桌面、K8s/k3s、Linux 容器、Exchange/SQL 与远程扫描；当前无 Windows Server 2022/2025 VM，动态测试未执行 |
| `OPSskill/win/ops-win-backup-recovery` | **Windows 备份与恢复**（`Windows备份与恢复.skill` / `WindowsBackupRecovery.skill`）：Windows 10/11 与 Windows Server 2022/2025 的 VSS、备份作业、Windows Server Backup/`wbadmin`、系统还原、卷影副本、备份目标容量与恢复前核验 G0–G8 只读取证；Server Core 仅能力探测；排除第三方完整恢复、Exchange/SQL 应用恢复、云备份控制台、BitLocker 密钥找回、远程扫描与真实恢复；90 秒总预算、顶层探针 ≤60、统一 8 个状态、24 条常见误判；敏感值 `<redacted>`，L0–L4 与三道闸门、带外控制台 + 可验证快照 + 延时回滚；2026-12-25 W-07 已在 Windows 10 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS，见测试矩阵第 8 节） |
| `OPSskill/win/ops-win-cluster-triage` | **Windows Server 故障转移群集排障**（`Windows Server 故障转移群集排障.skill` / `WindowsFailoverClusterTriage.skill`）：Windows Server 2022/2025（Server Core 与 Desktop Experience 差异）的 WSFC 节点、Quorum/见证、群集网络、群集角色与资源、依赖/失败策略、群集共享卷、事件与日志的 G0–G8 只读诊断；90 秒总预算、顶层探针 ≤60、8 个统一状态、24 条常见误判；敏感值 `<redacted>`；L0–L4 与三道闸门、带外控制台 + 可验证快照 + 群集原生备份 + 延时回滚；Hyper-V/SQL Server/Exchange 等应用级恢复不在首批范围，动态测试未执行 |
| `OPSskill/win/ops-win-hyperv-triage` | **Windows Server Hyper-V 排障**（`Windows Server Hyper-V 排障.skill` / `WindowsHyperVTriage.skill`）：Windows Server 2022/2025（Desktop Experience 与 Server Core）的 Hyper-V 角色、VMMS/Worker、VM 状态与启动失败、VHDX/AVHDX/检查点链、vSwitch/vNIC/VLAN、动态内存与资源、Integration Services/Heartbeat 与 Hyper-V 事件的 G0–G8 只读诊断；90 秒总预算、顶层探针 ≤60、8 个统一状态、24 条常见误判；敏感值 `<redacted>`；L0–L4 与三道闸门、带外控制台 + 可验证备份 + 延时回滚；VMware/VirtualBox、K8s/k3s/LXC、客体 OS 与应用深度排障不在首批范围，动态测试未执行 |
| `OPSskill/win/ops-win-newpc-check` | **新机验机**（`新机验机.skill`）：整机/主板/BIOS/CPU/内存条/显卡画像 + 卷与物理盘健康（`Get-StorageReliabilityCounter` 通电时长）+ 电池报告（设计/满充/循环）+ 激活与 Secure Boot/Defender + BitLocker 保护器摘要（仅存在/长度，绝不回显恢复密码）与「恢复密钥丢了就锁死」提醒；读不到一律记盲区，调整属 L2–L4 |
| `OPSskill/win/ops-win-fulldisk-clean` | **全盘空间画像与跨盘清理**（`全盘清理.skill`，`系统盘清理.skill` 的附属）：按固定盘逐卷容量/目录/大文件/时间分布 + 数据价值类别标注；扫描深度/数量/超时与重解析点保护由 `Get-BoundedFiles` / `New-VolumeScanState` 实际执行；沿用 S0–S3 与 S3 锁死，非系统盘的仓库/镜像/媒体/数据库/归档/备份/云同步默认不进候选，跨盘逐盘授权 |
| `OPSskill/win/ops-win-sysdisk-clean` | **单系统盘扫描与清理**（`系统盘清理.skill`）：L0 只读扫描（深度/数量/超时三上限与重解析点保护由 `Get-BoundedFiles` 实际执行，权限缺失只记盲区）+ S0–S3 删除影响四级 + 系统区锁死（`WinSxS`/`System32`/`SysWOW64`/`WindowsApps`/驱动仓库/注册表 hive/卷影）+ 清理提案表与复验模板；阶段一只做单系统盘 |
| `OPSskill/win/ops-emulator-vmm-bsod` | **模拟器 VMM 蓝屏定因**：Event 41/1001 反复异常关机 + 机器装过 MuMu/雷电/夜神/逍遥/BlueStacks 或 VirtualBox 系驱动时的取证链路——dump 提权提取、cdb 符号配置（`cache*` 本地缓存，否则静默 `WRONG_SYMBOLS`）、`PAGE/DU64` 头直接读 BugCheckCode、VMM hook 点 bucket 对照表、单变量降维阶梯（一次只禁一个驱动 + 回滚模板） |
| `OPSskill/linux/ops-linux-host-triage` | Linux 14 维只读取证：`systemd` 单元与失败态、进程与内存、`df`/`df -i`、`dmesg` 与 panic、`/var/crash`、`journalctl`、`ss -lntup`、网络/DNS/NTP、`nft`/`iptables`/`firewalld`、包管理与补丁（D13 使用 `dnf --cacheonly`）、cron/timer、账号与 sudo（D2/D14 可执行 `redact` 脱敏、不直接读 `/etc/shadow`）、SELinux/AppArmor；向性能/包/进程/安全四项 P1 主责技能深挖交接；明令 `find /` 一类无界遍历算伪只读 |
| `OPSskill/linux/ops-linux-quick-triage` | **Linux 精简快速巡检**：5 组 L0 探针 + 「Linux 侧常见误判」，落盘 `host_info-LINUX-QUICK-<DATE>.md`；向四项 P1 与容器/存储/调度/备份四项 P2 主责技能深挖交接；按需加载 |
| `OPSskill/linux/ops-linux-net-rescue` | **Linux 网络急救**（`Linux网络急救.skill` / `LinuxNetRescue.skill`）：G0–G8 只读取证（基线、链路/地址、路由、DNS、连通性分层、监听、防火墙后端、SSH/socket、复验），含 timesyncd/chrony/ntpd 后端识别与只读 NTP 取证（工具缺失/无权限/超时/无源分别标注）及向 `ops-linux-service-manager` 的服务级故障交接；90 秒总预算与输出截断；8 个统一状态；网络/路由/DNS/防火墙/SSH 变更按 L1–L4 分级，远程用带外控制台 + 延时回滚定时器，VM 快照首选；2026-12-25 L-08 在 Ubuntu 24.04.3 Server 隔离 VM 对 T13 完成 timesyncd 实机与合成条件夹具只读补证（chrony/ntpd 真实后端未执行，T13 部分通过、非完整 PASS） |
| `OPSskill/linux/ops-linux-service-manager` | **Linux 服务管理**（`Linux服务管理.skill` / `LinuxServiceManager.skill`）：G0–G8 只读取证（unit 状态、依赖/逆依赖、fragment/drop-in、运行用户/环境/限制、journal、启用与触发、启动耗时、manager 与时钟），`Environment=` 输出脱敏、`getent -s files` 与 `passwd -S` 只读核对本地账户存在/锁定及 non-systemd/其他发行版边界；90 秒总预算、8 个统一状态、25 条常见误判；restart/reload/enable/disable/daemon-reload 与 unit/drop-in 修改按 L1–L4 分级，远程固定带外控制台 + 可取消延时回滚定时器与 VM 快照，SSH socket 双栈增量防断连；2026-12-25 L-09 在 Ubuntu 24.04.3 Server 隔离 VM 完成 T13 环境脱敏/账户核对与 T14 容器非 systemd 边界补测（T13 通过、T14 部分通过，实际快照偏差见矩阵 §4；整体未全量 PASS） |
| `OPSskill/linux/ops-linux-disk-clean` | **Linux 磁盘清理**（`Linux磁盘清理.skill` / `LinuxDiskClean.skill`）：G0–G8 只读诊断（容量/inode、目录占用、大文件、已删除句柄、日志轮转配置/timer/状态、日志缓存与包、容器/卷、文件系统/配额/快照、复核），扫描根统一最多 6 个并保持 `-maxdepth 6`/数量/超时上限与重解析点保护，非 systemd/其他发行版先边界核对；90 秒总预算、顶层探针 ≤60、禁止无界遍历、8 个统一状态与 27 条常见误判；候选按 C0–C3/X 分级，清理按 L0–L4 走三道闸门，先展示精确对象、备份、回滚并复验；并向 `ops-linux-container-triage`、`ops-linux-storage-manager`、`ops-linux-scheduler`、`ops-linux-backup-recovery` 交接 P2 深挖；不自动清理；2026-12-25 L-10 在 Ubuntu 24.04.3 Server 隔离 VM 完成 T13/T14 部分只读补测（T13/T14 部分通过、T15 静态通过，整体未全量 PASS，见矩阵 §8） |
| `OPSskill/linux/ops-linux-perf-triage` | **Linux 性能揪凶**（`Linux性能揪凶.skill` / `LinuxPerfTriage.skill`）：Linux 主机 CPU、内存/swap、I/O、负载与进程卡顿的 G0–G8 只读诊断与性能分级（环境、负载与 CPU、内存/swap/PSI/OOM、进程/线程 TopN、块 I/O 与 D 状态、内核/锁/降频/虚拟化、cgroup/容器限额、交叉验证、汇总/盲区）；90 秒总预算、顶层探针 ≤60、统一 8 个状态与 24 条常见误判；敏感值 `<redacted>`；Ubuntu 24.04.3 Server 为首批基线，其他发行版后续验证，2026-12-25 T01–T12 已动态只读执行（T02/T04 部分通过、T05 NOT-RUN、T11/T12 静态走查，实际快照偏差见矩阵 §8）；变更按 L0–L4 与三道闸门，保持只读优先并与 `ops-linux-host-triage`、`ops-linux-quick-triage`、`ops-win-perf-triage` 分工 |
| `OPSskill/linux/ops-linux-process-manager` | **Linux 进程管家**（`Linux进程管家.skill` / `LinuxProcessManager.skill`）：Linux 主机进程/线程身份、父子链、僵尸/孤儿、cgroup/systemd unit/容器/fd/socket 归属、等待/OOM 线索与信号控制前风险，G0–G8 只读取证与性能分级；90 秒总预算、顶层探针 ≤60、8 个状态、24 条常见误判；敏感值 `<redacted>`；Ubuntu 24.04.3 Server 首批基线，其他发行版后续验证，2026-12-25 T01–T12 已动态只读执行（T08 部分通过；T02/T06 有夹具限制，T11 合成 runner，T12 静态走查，实际快照偏差见矩阵 §8）；按 L0–L4 与三道闸门，保持只读优先 |
| `OPSskill/linux/ops-linux-package-manager` | **Linux 软件包管家**（`Linux软件包管家.skill` / `LinuxPackageManager.skill`）：Ubuntu 24.04.3 Server 的 apt + dpkg 包状态、源/密钥、锁与事务、半配置/包数据库、依赖、版本/架构/pin/hold、更新历史与内核/重启影响；新增 DNF/RPM 与 ZYPP/RPM 只读分支（`--cacheonly` / `--no-refresh`、锁/状态/仓库/更新/补丁与依赖候选查询，静态设计待对应 VM 验证），G0–G8 只读取证；90 秒总预算、顶层探针 ≤60、8 个统一状态、24 条常见误判；敏感值 `<redacted>`；按 L0–L4 与三道闸门；2026-12-25 L-05 已在 Ubuntu 24.04.3 Server 隔离 VM 执行 T01–T04、T06–T09、T11、T12 只读/受控夹具批次（实际快照偏差见矩阵 §8；T04 因破坏性注入未批准为 BLOCKED，整体未全量 PASS，T05/T10/T13/T14 未执行） |
| `OPSskill/linux/ops-linux-scheduler` | **Linux 定时任务管家**（`Linux定时任务管家.skill` / `LinuxScheduler.skill`）：cron / anacron / at / systemd timer 的调度定义、触发语义、运行身份与环境、失败与漏跑线索、重复与并发、日志与交叉验证，G0–G8 只读取证；90 秒总预算、顶层探针 ≤60、8 个统一状态、24 条常见误判；敏感值 `<redacted>`；补非 systemd 边界与向 `ops-linux-backup-recovery`、`ops-linux-container-triage`、`ops-linux-storage-manager` 的深挖交接；Ubuntu 24.04.3 Server 首批基线，RHEL/SUSE 仅能力探测；T01–T12 已于 Ubuntu 24.04.3 Server 动态只读执行（含部分通过/环境阻断），T13 静态未执行；按 L0–L4 与三道闸门 |
| `OPSskill/linux/ops-linux-storage-manager` | **Linux 存储管理**（`Linux存储管理.skill` / `LinuxStorageManager.skill`）：Ubuntu 24.04.3 Server 的块设备/分区、fstab/UUID/PARTUUID、LVM、mdraid、文件系统/挂载、swap、systemd mount/swap、SMART/NVMe 与内核存储错误的 G0–G8 只读诊断；90 秒总预算、顶层探针 ≤60、8 个统一状态、24 条常见误判；含 zfs/zpool 只读分支、非 systemd 边界与向 `ops-linux-container-triage`、`ops-linux-backup-recovery` 的深挖交接；敏感值 `<redacted>`；写入按 L0–L4 与三道闸门，变更前备份、回滚与复验；RHEL/SUSE 仅能力探测；T01–T12 已于 Ubuntu 24.04.3 Server 动态只读执行（含部分通过/环境阻断），T13/T14 静态未执行 |
| `OPSskill/linux/ops-linux-container-triage` | **Linux 容器排障**（`Linux容器排障.skill` / `LinuxContainerTriage.skill`）：Docker/Podman 运行时、容器健康/重启、镜像/卷、网络/端口/DNS、日志与资源限额的 G0–G8 只读诊断；90 秒总预算、顶层探针 ≤60、8 个统一状态、24 条常见误判；敏感值 `<redacted>`；写入按 L0–L4 与三道闸门，高危确认与备份/回滚/复验；补非 systemd 边界与向 `ops-linux-backup-recovery` 的深挖交接；Ubuntu 24.04.3 Server 首批基线，RHEL/SUSE 仅能力探测，Kubernetes/k3s/LXC 不纳入首批；2026-12-23 已完成隔离 VM 动态验证（T07 OOM 子场景当时 BLOCKED，非全量 PASS）；2026-12-25 L-07 补齐 T07 OOM 子场景并完成 T13 PATH 失效模拟（真实非 systemd/RHEL/SUSE 未执行，仍非全量 PASS） |
| `OPSskill/linux/ops-linux-security-audit` | **Linux 安全审计**（`Linux安全审计.skill` / `LinuxSecurityAudit.skill`）：Ubuntu 24.04.3 Server 本机安全态势的 G0–G8 只读审计（环境与权限/工具、账户/组/sudoers、SSH 有效配置与登录记录、监听端口与本地暴露面、防火墙后端与规则、SELinux/AppArmor 与内核安全参数、审计/日志可见性、包更新与待重启摘要、交叉验证汇总）；补非 systemd 边界，RHEL/SUSE 补丁明细交包管家；90 秒总预算、顶层探针 ≤60、8 个统一状态、24 条常见误判；敏感值 `<redacted>`；不自动封禁账户、不改 SSH/防火墙/MAC/内核、不升级或重启、不远程扫描、不输出口令哈希/私钥/令牌；L0–L4 与三道闸门；2026-12-23 部分动态验证（T01/T11/T12 通过）；2026-12-25 L-06 补充 T03/T04 分支与 T13 静态复核（真实非 systemd/RHEL/SUSE 未执行，仍非全量 PASS） |
| `OPSskill/linux/ops-linux-backup-recovery` | **Linux 备份与恢复**（`Linux备份与恢复.skill` / `LinuxBackupRecovery.skill`）：Ubuntu 24.04.3 Server 的备份任务与调度、目标/容量/保留、LVM/btrfs/ZFS 快照、归档/仓库与增量链、恢复就绪性、故障证据的 G0–G8 只读诊断；90 秒总预算、顶层探针 ≤60、8 个统一状态、24 条常见误判；敏感值 `<redacted>`；补非 systemd 边界；L0–L4 与三道闸门、带外控制台 + 可验证快照 + 延时回滚；实际恢复、删除备份/快照、修改保留或加密策略属于高风险提案；RHEL/SUSE 仅能力探测；2026-12-24 已完成首轮隔离 Ubuntu 24.04.3 Server 动态验证（实际恢复/删除/保留策略变更未执行）；2026-12-25 L-11 在 Ubuntu 24.04.3 Server 隔离 VM 内以只读 busybox 容器补测 T13 非 systemd/缺工具/无权限边界（部分通过；真实非 systemd 主机/其他发行版与空输出未执行，实际恢复/删除/保留/加密未执行） |
| `docs/win-service-manager-test-matrix.md` | Windows 服务管理的隔离 VM 测试矩阵（T01–T12：干净基线、状态/启动类型、挂起与失败、依赖与环、配置路径、服务账户与脱敏、事件日志、恢复策略、工具缺失、超时/预算、SCM 与持久化、备份回滚/带外/快照恢复） |
| `docs/win-update-rescue-test-matrix.md` | Windows 10/11 更新急救的独立 T01–T12 测试矩阵（干净基线、更新服务与共享宿主、历史与错误码、CBS/DISM/事件日志、策略/缓存/代理/WSUS、更新组件与包状态、待重启多源、重复/重启、受限权限、工具缺失、超时截断、预算与汇总、修复门禁备份回滚及 `pre-win-update-rescue` 快照/清理）；Server 2022/2025 未覆盖；2026-12-22 在 Windows 10 Enterprise LTSC 2019 隔离 VM 通过 vmrun 命令行通道执行 T01–T12，部分完成、未全量 PASS（Windows 11 未实测；边界见第 8 节） |
| `docs/win-security-audit-test-matrix.md` | Windows 10/11 安全审计的独立 T01–T12 测试矩阵（2026-12-25 W-03 在 Windows 10 Enterprise LTSC 2019 隔离 VM 中以管理员 PS5.1、Session 0 执行，部分完成、未全量 PASS；覆盖账户/UAC、Defender/ASR、防火墙/暴露面、BitLocker/TPM/Secure Boot、审计日志、补丁摘要、脱敏证据、L0–L4 闸门、远程保护/快照恢复；非管理员、Windows 11/Server 未执行） |
| `docs/win-share-acl-test-matrix.md` | Windows 共享与 ACL 的独立 T01–T14 测试矩阵（无 Win11 镜像/Server 未覆盖边界、G0–G8 只读证据、共享/共享权限、NTFS ACL/属主/继承、路径链/重解析点、有效访问线索、SMB 连接/映射与凭据冲突、T13/T14、非秘密元数据与有界事件、SMB 安全配置、会话/打开文件、脱敏证据、L0–L4 闸门、远程保护/快照恢复）；2026-12-25 W-04 在 Windows 10 Enterprise LTSC 2019 隔离 VM 中以管理员 PS5.1、Session 0 执行，部分完成、未全量 PASS；P0 DEF-W04-01（ShareType 过滤）已于 2026-12-25 代码修复并在 Windows 10 隔离 VM 复测通过（G1–G4/T02–T05；整体仍未全量 PASS）；非管理员、Windows 11/Server 未执行 |
| `docs/win-process-manager-test-matrix.md` | Windows 进程管家的独立 T01–T13 测试矩阵（2026-12-25 W-02 在 Windows 10 Enterprise LTSC 2019 隔离 VM 中以管理员 PS5.1、Session 0 执行，部分完成、未全量 PASS；覆盖进程身份/资源/进程树/事件/线程模块、句柄/等待链工具盲区、异常进程交接、权限/工具缺失、超时/预算、L0–L4 闸门、脱敏证据与快照恢复；非管理员、Windows 11/Server 未执行） |
| `docs/win-scheduler-test-matrix.md` | Windows 计划任务管家的独立 T01–T14 测试矩阵（静态实现、无 Win11 镜像/Server 未覆盖边界、G0–G8 只读证据、本地账户/SID、触发器/动作/身份/条件、按任务过滤的事件与 System SCM、权限/工具缺失、超时/预算、L0–L4 闸门、脱敏证据、远程保护/快照恢复）；2026-12-25 W-05 已完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS；实际使用 `pre-win-update-rescue`；见第 8 节） |
| `docs/win-storage-manager-test-matrix.md` | Windows 存储管理的独立 T01–T14 测试矩阵（静态实现、无 Win11 镜像/Server 未覆盖边界、G0–G8 只读证据、事件端过滤、磁盘/分区、卷/挂载/文件系统、SMART/Reliability、Storage Spaces 通道、坏道 L0 直接证据、权限/工具缺失、超时/预算、L0–L4 闸门、脱敏证据、远程保护/快照恢复）；2026-12-25 W-06 在 Windows 10 Enterprise LTSC 2019 隔离 VM 中以管理员 PS5.1、Session 0 执行，部分完成、未全量 PASS；实际使用 `pre-win-update-rescue`，见第 8 节 |
| `docs/win-perf-triage-test-matrix.md` | Windows 性能揪凶的独立 T01–T12 测试矩阵（2026-12-25 W-01 在 Windows 10 Enterprise LTSC 2019 隔离 VM 中以管理员 PS5.1/PS7.5 双跑，部分完成、未全量 PASS；覆盖物理盘延迟/IOPS/队列与进程 I/O 关联、风险分级 L2–L4、权限/工具缺失、超时/预算、脱敏证据与回滚复验；非管理员、多物理盘、Windows 11/Server 未执行） |
| `docs/win-server-triage-test-matrix.md` | Windows Server 专项排障的独立 T01–T12 测试矩阵（静态实现、Windows Server 2022/2025 首批基线、Server Core / Desktop Experience 差异、AD DS/DNS Server/DHCP/Group Policy/IIS/RDS 角色分支、权限/工具缺失、超时/预算、L0–L4 闸门、脱敏证据、远程保护/快照恢复）；当前无 Server VM，尚未动态执行，不虚报 PASS |
| `docs/win-backup-recovery-test-matrix.md` | Windows 备份与恢复的独立 T01–T12 测试矩阵（Windows 10/11 与 Windows Server 2022/2025 基线、VSS/备份作业/Windows Server Backup/`wbadmin`/系统还原/卷影副本/目标容量/恢复前核验、权限/工具缺失、超时/预算、L0–L4 闸门、脱敏证据、远程保护/快照恢复）；2026-12-25 W-07 在 Windows 10 Enterprise LTSC 2019 隔离 VM 中以管理员 PS5.1、Session 0 执行，部分完成、未全量 PASS；实际使用 `pre-win-update-rescue`；当前无 Win11/Server VM，不虚报 PASS |
| `docs/win-cluster-triage-test-matrix.md` | Windows Server 故障转移群集排障的独立 T01–T12 测试矩阵（静态实现、Windows Server 2022/2025 基线、Server Core / Desktop Experience、WSFC 节点/Quorum/见证/网络/角色/依赖/CSV/事件日志、权限/工具缺失、超时/预算、L0–L4 闸门、脱敏证据、远程保护/快照恢复）；当前无 Server VM，尚未动态执行，不虚报 PASS |
| `docs/win-hyperv-triage-test-matrix.md` | Windows Server Hyper-V 排障的独立 T01–T12 测试矩阵（静态实现、Windows Server 2022/2025 基线、Desktop Experience / Server Core、Hyper-V 角色/主机/VM 状态、VHDX/检查点链、vSwitch/vNIC/VLAN、资源/动态内存、Integration Services/Heartbeat、事件日志、权限/工具缺失、超时/预算、L0–L4 闸门、脱敏证据、远程保护/快照恢复）；当前无 Server Hyper-V VM，尚未动态执行，不虚报 PASS |
| `docs/linux-net-rescue-test-matrix.md` | Linux 网络急救的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T13：DNS、默认/策略路由、UFW/nft、SSH socket、权限、工具缺失、超时/截断、IPv6/MTU、管理面断连恢复；T13 为 2026-12-25 新增的 NTP 后端只读补证；L-08 已在 Ubuntu 24.04.3 Server 隔离 VM 进行 timesyncd 实机与合成条件只读补证，chrony/ntpd 真实环境未执行，T13 部分通过、非完整 PASS） |
| `docs/linux-service-manager-test-matrix.md` | Linux 服务管理的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T14：G0–G8 基线、unit 状态边界、Exec 失败链、drop-in 覆盖、依赖、运行环境、journal、非 root、工具缺失、超时/预算、循环与重启、SSH socket 与重启持久化；T13/T14 为 2026-12-25 新增；当日 L-09 完成 T13/T14 补测（T13 通过、T14 部分通过，实际快照偏差见 §4；整体未全量 PASS）） |
| `docs/linux-disk-clean-test-matrix.md` | Linux 磁盘清理的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T15：G0–G8 基线、容量/inode 边界、目录与大文件、已删除句柄、挂载/稀疏/只读、日志缓存、容器卷、非 root、工具缺失、超时/预算、loop/专用挂载与备份回滚、`pre-disk-clean` 快照恢复；T13/T14 为 2026-12-25 新增的日志轮转、根上限/发行版边界只读补测；2026-12-25 L-10 在 Ubuntu 24.04.3 Server 隔离 VM 执行 T13/T14 部分分支（均部分通过），T15 静态通过、未动态执行，实际快照与证据见矩阵 §8；整体未全量 PASS） |
| `docs/linux-perf-triage-test-matrix.md` | Linux 性能揪凶的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T12：基线、CPU 饱和、内存/swap/OOM、I/O/D 状态、PSI/cgroup 不可用、TopN 采样与 PID 复用、cgroup/容器归属、非 root 权限、工具缺失、超时与预算、误判交叉验证、L0–L4 门禁与备份回滚）；2026-12-25 T01–T12 已动态只读执行（T02/T04 部分通过、T05 NOT-RUN、T11/T12 静态走查，实际快照偏差见 §8） |
| `docs/linux-process-manager-test-matrix.md` | Linux 进程管家的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T12：基线、进程父子链与 pidfile、CPU/线程、僵尸、孤儿与收养、cgroup/unit/容器、fd/socket、D 状态/OOM、非 root 权限、工具缺失、超时与预算、24 条误判、L0–L4 门禁、备份/回滚/复验与 `pre-linux-process-manager` 快照）；2026-12-25 T01–T12 已动态只读执行（T08 部分通过；T11 合成 runner、T12 静态走查，实际快照偏差见 §8） |
| `docs/linux-package-manager-test-matrix.md` | Linux 软件包管家的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T14：干净基线、仓库/密钥与脱敏、锁与事务竞态、半配置/数据库/依赖、变更前门禁与回滚、版本/架构/pin/hold、日志时间线、内核/重启、权限/工具缺失、RPM/SUSE 分支、预算/截断、24 条误判与关键包 L4；T13/T14 为 DNF/RPM 与 ZYPP/RPM 只读分支静态设计；2026-12-25 L-05 已执行 T01–T03/T06–T09/T11/T12 只读/夹具批次，T04 BLOCKED、T05/T10/T13/T14 未执行，实际快照偏差见 §8；整体未全量 PASS） |
| `docs/linux-scheduler-test-matrix.md` | Linux 定时任务管家的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T13：干净基线、cron 语法与 allow/deny、systemd timer 语义、身份/环境/at、高危门禁、时间/时区/休眠、日志与 Result、重复漏跑、非 root/工具缺失、RHEL/SUSE 能力探测、预算/截断、24 条误判与备份回滚复验；T13 为非 systemd 边界与 backup/container/storage 深挖交接静态设计；2026-12-25 T01–T12 已动态实测，含部分通过/环境阻断，T13 静态未执行） |
| `docs/linux-storage-manager-test-matrix.md` | Linux 存储管理的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T14：块设备与拓扑、文件系统/容量/inode、LVM/thin/快照、mdraid、fstab/UUID/PARTUUID/swap、SMART/NVMe/内核错误、交叉验证、非 root/工具缺失、发行版能力探测、预算/截断、24 条误判、L0–L4 门禁与备份回滚复验；T13 为 zfs/zpool 只读分支与 T14 非 systemd/交接静态设计；2026-12-25 T01–T12 已动态实测，含部分通过/环境阻断，T13/T14 静态未执行） |
| `docs/linux-container-triage-test-matrix.md` | Linux 容器排障的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T13：干净基线、Docker/Podman 识别与权限、容器状态/健康/重启/退出、镜像/digest/存储、网络/端口/DNS、挂载/卷/可写层、cgroup/OOM、日志/健康检查/runtime 服务、非 root/rootless/脱敏、发行版与编排边界、预算/截断/规模、门禁/备份/回滚/复验与 24 条误判；T13 为 2026-12-25 新增的非 systemd 边界与 backup-recovery 交接项（同日 PATH 失效模拟；真实非 systemd 未执行）；2026-12-23 已完成隔离 VM 动态验证（T07 OOM 子场景当时 BLOCKED）；2026-12-25 L-07 补齐 T07 OOM 子场景、完成 T13 PATH 失效模拟，仍非全量 PASS） |
| `docs/linux-security-audit-test-matrix.md` | Linux 安全审计的独立 T01–T13 测试矩阵（Ubuntu 24.04.3 Server 基线、G0–G8 只读证据、账户/组/sudoers、SSH/登录记录、端口暴露、防火墙、SELinux/AppArmor/内核参数、审计日志、补丁/待重启、脱敏证据、L0–L4 闸门、备份/回滚/复验；T13 为非 systemd 边界与 RHEL/SUSE 补丁交接静态设计；2026-12-23 部分动态验证（T01/T11/T12 通过）；2026-12-25 L-06 补充 T03/T04 分支与 T13 静态复核，真实非 systemd/RHEL/SUSE 未执行，仍非全量 PASS） |
| `docs/linux-backup-recovery-test-matrix.md` | Linux 备份与恢复的 Ubuntu 24.04.3 Server 独立 T01–T13 测试矩阵（G0–G8 只读证据、备份任务与调度、目标/容量/保留、LVM/btrfs/ZFS 快照、归档/仓库与增量链、恢复就绪性、权限/工具缺失、预算/截断、脱敏、L0–L4 门禁、备份回滚复验与 24 条误判；T13 为非 systemd/缺工具/无权限边界（2026-12-25 L-11 已以只读 busybox 容器部分通过，真实非 systemd 主机/其他发行版未执行）；2026-12-24 已完成首轮隔离 VM 动态验证，实际恢复/删除/保留策略变更未执行） |
| `tools/win-provenance.ps1` | **Windows 只读进程/服务/计划任务溯源采集器**（`-Mode All|Process|Service|Task`、`-Format Markdown|Json`、`-Output`、`-RawOut`、`-Quiet`）：唯一路径去重批量 Authenticode、元数据缓存、svchost/ServiceDll 拆解、进程/服务/Run 关联、家族折叠与 L1–L5/S1–S5/T1–T5 预分级；Task 模式全量枚举计划任务（含 `\Microsoft\` 与禁用任务）、XML 触发器 / 动作 / ComHandler 注册表解析、套壳剥离、目标存在性与活跃进程/服务关联；统一脱敏覆盖对象属性、原始 JSON、最终 JSON 与 Markdown；配套 `tools/win-provenance-helper.cs`（P/Invoke 采集、签名、端口、计划任务 COM 与 XML 解析器） |
| `tools/install-preset.ps1` | 一条命令装进指定 profile（装包 → 指纹刷新/单独安装 UI 包 → 并入 bundles → dump-config 自检） |
| `tools/check-preset.mjs` | 校验 patch 里每个插件名都能在指定 DSH 运行时树里解析；无参数时自动探测本机/工作区安装 |
| `tools/verify.ps1` | 四段自检：插件名解析 / **插件设置行运行时自检**（含脱敏脚本 `-SelfTest` 21 项） / `--dump-config` 组合（含 `ops-prefs`） / 冷启动无 stderr |
| `tools/ops-verify.ps1` | 内容自检：patch 结构（含三平台 `customSkillDirs`）、人设口径与平台路由、40 份技能的 frontmatter / 字数下限 / 关键小节、归档工具、更名守卫（无 `exports` / 无旧包名残留，字段数见脚本汇总行）、**沟通深度四档契约与落点**、**首次弹窗与设置持久化契约**、**诊断脱敏管线（脚本自检 / 拒绝覆盖输入 / 作者邮箱哨兵 / 占位符齐全 / 只读立场）**、**工具集核对契约（JSON ↔ core ↔ js ↔ patch ↔ skill ↔ docs 五处对账）**、**全仓编码格式（`.ps1` 带 BOM；文本类无 BOM + LF）**；含「tool-schedule 无 static Config、不得臆造 config」守卫 |
| `tools/redact-diag.ps1` | **诊断脱敏器**（`-InFile` / `-OutFile` / `-Tag WIN|LINUX` / `-Template` / `-SelfTest`）：一次过替换主机名、用户名、家目录、绝对路径、私网/公网 IP、域名、Token、账号、会话标识，作者邮箱例外保留；输入=输出直接拒绝 |
| `lib/prefs.js` | **插件设置行实现**（patch 条目 `ops-prefs`）：五个 volatile 设置键 + 四件工具 `ops_prefs_status` / `ops_first_run_notice` / `ops_prefs_accept` / `ops_prefs_reset`，写入经 `configEditor` 落 profile patch |
| `lib/toolcheck.js` | **工具自检行实现**（patch 条目 `ops-toolcheck`）：按 agent 作用域只读宿主工具注册表（0.3 `getAll` / 0.2.2 `definitions`、`schemas`），与 `settings/tool-selfcheck.json` 对照，注册只读工具 `ops_tool_snapshot`（`reason` 六个枚举 + `need` 点名）；刻意无 `Config`、不写任何配置 |
| `lib/toolcheck-core.js` | 工具自检的纯判定层（零 import）：平台过滤、契约对照、三态 `verdict`、角标 / 复检句 / 菜单表文案 |
| `settings/tool-selfcheck.json` | **工具契约单一数据源**：13 个分类（各带 `degrade` / `fix`）+ 40 个工具条目（固定 39 条，按平台过滤后各 38 项；另含动态 `cua_run_code`，含 `level` / `platform`）+ `excluded`（`apply_patch` / `interrupt_agent`，有意关闭 ≠ 缺口） |
| `OPSskill/common/ops-tool-selfcheck` | **工具自检技能**（`工具自检.skill` / `ToolCheck.skill`，L0 只读）：三步流水线（取快照 → 对照 → 三态结论）+ 首轮克制 / 复检显式 / 缺口两分支口径 + 契约维护方法 |
| `docs/tool-selfcheck.md` | 工具自检的机制说明：契约字段、判定函数、六个 `reason`、四时机与两条分支、加工具流程 |
| `tools/toolcheck-selftest.mjs` | 工具自检行的运行时守卫：临时布局里加载 `lib/toolcheck.js`，断言注册、契约结构、平台过滤、三态、复检文案、菜单表、动态 CUA 与 `disabled` 守卫（63 项） |
| `ui/` | **插件设置卡与输入框快捷胶囊（独立客户端包 `dsh-ops-preset-ui`）**：`ui/lib/client.js` 是浏览器 bundle（`window.__ModuleLoader__.load`），经 `configForms` 读写 `ops-prefs`，保留 `plugins.item` 设置卡并把四档快捷胶囊与首次公告注册到 `conversation.input.left`（0.2.2-rc.5 / 0.3.0-rc.5 同名会话级槽位）；`ui/lib/index.js` 是宿主侧空壳，只为让 Loader 里有一条条目（客户端模块只从 Loader 条目发现）。单独成包的原因：`dsh-ops-preset` 的 `package.json` 必须保持无 `exports` 字段，而客户端 bundle 的发现依赖 `exports['./client']` |
| `tools/check-ui-bundle.mjs` | UI bundle 的装载与交互契约守卫：在 Node 里用假宿主执行 `ui/lib/client.js`，验证模块 id、`apply`/`inject`、`plugins.item` 卡片、`conversation.input.left` 首次公告四档单选、确认写入、快捷胶囊切换/隐藏/非运维过滤、`inject()` 交出的控制器与声明文案；`tools/verify.ps1` 第 2 步调用它 |
| `docs/comm-depth.md` | 沟通深度四档说明：配置键与值域、读取优先级与容错、四档文案与策略、许愿式收敛判定与示例、闸门继承清单、阶段二/三衔接 |
| `docs/first-run.md` | 首次加载声明弹窗与 `ops-prefs` 设置持久化：五键契约、四件工具、重置与重看路径、状态角标与档位的关系 |
| `tools/md2docx.py` | Markdown → Word 渲染器（python-docx）：标题 / 表格 / 围栏代码 / 列表 / 引用；`--html` 出带样式中间页供无头浏览器打印 |
| `tools/archive-host-info.ps1` | 一键归档 `host_info-*.md` → `reports\archive\` 下的 `.docx` / `.pdf`，源文件只读、SHA256 前后核对；Word COM 带 15s 超时强杀与无头浏览器降级 |
| `docs/HANDOFF.md` | 交接文档：现状、验证证据、坑、下一步 |

## 获取

```powershell
# 主预设（本仓库）
git clone https://github.com/xlixseek/dsh-ops-preset.git
cd dsh-ops-preset

# 可选的侧边栏胶囊（独立仓库，按需单独克隆）
git clone https://github.com/xlixseek/dsh-ops-preset-sidebar.git
```

两个仓库**完全独立**（`dsh-ops-preset` 与 `dsh-ops-preset/sidebar`），不用 Git submodule 关联：胶囊是可选件，克隆本仓库不需要它，也不要在本仓库里 `git submodule add` —— 胶囊只能以一条 file URL 行挂载，同插件两个加载来源会重复挂载（见下文「可选：侧边栏胶囊」）。

## 安装

**原生 dsh（默认 `%USERPROFILE%\.dsh`、profile `desktop`）**

```powershell
powershell -ExecutionPolicy Bypass -File tools\install-preset.ps1
```

**dsh-move 便携版**

```powershell
powershell -ExecutionPolicy Bypass -File tools\install-preset.ps1 `
  -DshHome '<便携版根>\.dsh' `
  -DshBin  '<便携版根>\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' `
  -Node    '<便携版根>\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
```

装完重启 DSH，「模式」下拉里多出 **运维模式**。

手工等价步骤（排查用）：

1. `dsh plugin --profile <profile> add "file:<本仓库绝对路径>"`（本机 PATH 没有 `pnpm` 时，在 `<DSH_HOME>\profiles\<profile>` 里跑 `corepack pnpm add "file:<本仓库绝对路径>"`）。
2. 在 `<DSH_HOME>\profiles\<profile>\package.json` 的 `dsh.profile.bundles` 里追加 `"dsh-ops-preset"`。
3. `dsh --profile <profile> --dump-config | Select-String preset-ops` 应能命中。

## 自检

```powershell
powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Boot
```

默认按 `-DshRoot` → `$env:DSH_ROOT` → 运行中的 DSH 进程 → 常见安装位置 自动探测；`-DshRoot` 同时支持桌面/便携布局和含 `node_modules` 的 npm 工作区根。都不命中就显式传 `-DshRoot '<运行时根>'`（已安装版例如 `<DSH 安装目录>`）或 `-Node` / `-DshBin`。

内容自检（**3007** 项断言：patch 结构、人设口径、三平台技能完整性、沟通深度契约、首次弹窗与设置持久化、输入框快捷胶囊、脱敏管线、卡片简介与首条状态角标、Windows 资源管理与专项能力矩阵、Linux 基础运维与系统资源能力矩阵、Linux 专项能力矩阵、BOM 与换行、更名守卫）：

```powershell
powershell -ExecutionPolicy Bypass -File tools\ops-verify.ps1
```

## 可选：侧边栏胶囊（伴生子插件）

`dsh-ops-preset/sidebar`（版本 `0.1.0-rc1`，独立仓库）是配套的**只读**状态胶囊：在 `ops` 会话的会话头右侧显示 CPU / 内存 / 磁盘摘要与 1m/5m/15m 趋势，非 `ops` 会话完全静默。它是**可选项**：

- **只装主预设即完整可用**：胶囊只是可视化，不参与技能注册、闸门判定与工具面，装不装都不影响运维能力；
- **`dsh-move` 便携版不需要装胶囊**：装主预设（本仓库）即可，胶囊对便携版没有额外依赖；
- **只走一条加载渠道**：胶囊只能以 file URL 行挂载，**不要**再把它做成 bundle + insert 双挂——同一插件两个加载来源会重复挂载；
- 改完客户端 bundle 后需**整页重载**（`location.reload()`），仅 `F5` 不够；宿主半改动需重启 DSH。

安装、卸载与自检命令见该子插件的 `README.md`；`ops-sidebar-verify.ps1 -WithOpsVerify` 默认在同级 `..\03word` 找本仓库的 `tools\ops-verify.ps1`，也可用 `-OpsPresetRoot` / `DSH_OPS_PRESET_ROOT` 指定。

## 每日只读取证（L0 定时任务）

**先说边界**：`@deepseek-ai/dsh-tool-schedule` 没有 `static Config`（只导出 `name = 'tool-schedule'` 和 `inject = ['tools','systemPrompt']`），所以 `cordis.patch.yml` 里那一行**不能加 `config:`**，本预设也不提供「预置任务」——任务只能运行时用 `schedule_create` 建，存进 Host 的 `schedule` 域（`tasks` 表）。能配的三个字段（`deliveryHistoryDays` / `deliveryHistoryRecords` / `newSessionIntervalSeconds`）在 Host realm 的 `id: schedule` 行上，不属本预设。

所以本预设给的是**模板 + 核对清单**，写在 `OPSskill/win/ops-win-host-triage` 的「每日只读取证定时任务（L0）」一节：每天 1 次、级别 L0、落盘 `host_info-<TAG>-<YYYY-MM-DD>.md`、粘贴即用的 `schedule_create` 调用（含完整巡检 prompt）与首次启用的四条核对（`schedule_list` 看时间 → `schedule_view` 看 prompt → 手动跑一遍 → 次日看 `lastDelivery`）。

在运维模式会话里直接说「按 ops-win-host-triage 建每日 L0 巡检」即可，模型会照模板建任务并自检。

## 归档：markdown → Word / PDF

取证报告留在 `.md` 里最好查、最好 diff，但对外交付常常要 `.docx` / `.pdf`。归档只做副本，**源文件一律保留**：

```powershell
# 默认 both：md -> docx（python-docx）-> pdf（Word COM）
powershell -ExecutionPolicy Bypass -File tools\archive-host-info.ps1 -Source 'host_info-HOSTA-2026-12-08.md'
# 只出 Word / 先看计划
powershell -ExecutionPolicy Bypass -File tools\archive-host-info.ps1 -Source 'host_info-HOSTA-2026-12-08.md' -Format docx -DryRun
# 整批：自动取当前目录 host_info-*.md 与 reports\*.md
powershell -ExecutionPolicy Bypass -File tools\archive-host-info.ps1
```

- 输出落源文件同级 `archive\`（源在 `reports\` 下就是 `reports\archive\`），命名由 `host_info-<TAG>-<DATE>.md` 推出 `<TAG>-<DATE>.docx/.pdf`。
- **PDF 三档链路（`-PdfEngine auto|word|headless|none`）**：默认 `auto` 先试 Word COM 导出（`ExportAsFixedFormat`，限时 `-WordTimeoutSec`，默认 15s；超时立即强杀本次自建的 `WINWORD`，绝不误杀你自己开着的 Word），失败/超时/没装就自动降级到无头浏览器（`chrome.exe` / `msedge.exe` 的 `--headless=new --print-to-pdf`），强制用 `-PdfEngine headless` 或 `word` 也能单独跑。实测本机 Word 16.0 的导出会偶发挂死（CPU 40–79 秒无产物），所以这一步不是可选项。
- 结果表会写清本次用的渲染引擎（`word-com` / `chrome-headless` / `edge-headless`）与备注——浏览器链路「文字同源，版式可能与 docx 存在页数差异」，交付时按实际引擎说明，不冒充 Word 版式。
- 本机实测可用的是 DSH 自带运行时 Python 的 python-docx 1.2.0，加上 Chrome 与 Edge 都在默认安装路径；`pandoc`、`LibreOffice`、`wkhtmltopdf` 都没有，所以脚本里没有这些分支。
- 安全：转换前后比对源文件 `SHA256`，不一致即中止；脚本没有删除源文件的开关；唯一的 `Remove-Item` 只作用于本次自建的临时目录（`%TEMP%\ops-archive-<guid>`），临时 HTML 与浏览器 profile 用完即删。
- 归档规则同时写进了 `OPSskill/win/ops-win-host-triage` 与 `OPSskill/common/ops-incident-report`（命令与原始输出原样保留，不许「美化」措辞）。

## 精简快速巡检（`ops-win-quick-triage` / `ops-linux-quick-triage`）

现场常常只要「30 秒看一眼这台机器」，不必出七段报告。两个平台各有一份快检技能，和其余运维技能一起挂在 `OPSskill\` 下（`common`/`win`/`linux` 三个根，由 `cordis.patch.yml` 里 `skill-filesystem` 的 `customSkillDirs` 挂载）：

- **延迟按需加载**：每个目录里只有 `SKILL.md`，启动时只登记 `name` / `description`，正文不读进上下文；只有你从技能列表选中它，或明确说「快速巡检 / 精简体检 / quick triage」，模型才读一次正文并直接执行。
- **Windows 5 组探针**（`ops-win-quick-triage`）：系统基线与内存/卷余量 → 近 24h/7d 的 `41`/`1001`/`6008`/`161` 与 `Minidump` 清单（不跑 WinDbg）→ 24h 内 ≥3 次的高频错误聚合 → 自启未运行服务 + `0.0.0.0`/`::` 监听与进程映射 → 权限盲区与防火墙概况。全部带 `-First` / `-MaxEvents` 上限，明确禁止伪只读（全盘 `-Recurse`、`sfc`、`chkdsk`）。落盘 `host_info-WIN-QUICK-<YYYY-MM-DD>.md`。
- **Linux 5 组探针**（`ops-linux-quick-triage`）：基线与磁盘余量（`df` + `df -i`）→ `dmesg` 的 OOM/Panic 与 `/var/crash` → 24h `journalctl -p err` 高频项 → `systemctl --failed` 与 `ss -tulnp` 暴露面 → `nft list ruleset` 概况与权限盲区。禁止 `find /`、`grep -rn /` 这类无界遍历。落盘 `host_info-LINUX-QUICK-<YYYY-MM-DD>.md`，并附「Linux 侧常见误判」一节（`Oops` 不等于崩溃、OOM victim 不是凶手、`Failed` 后紧跟 `Succeeded` 是重试等）。
- **落盘即结论**：一轮跑完直接写九节报告（一句话结论 / 探针输出 / 五档分级汇总 / 盲区 / 下一步），要交付就接 `archive-host-info.ps1`。
- 人设里对应「加载边界」：加载任一份快检技能即视为 L0 授权，只读、免确认；常规对话与其它运维任务走对应平台的 host-triage 主清单，不顺带加载它。
## 与破甲插件（dsh-purge）共存

本预设按「闸门高于注入」设计，两处机制同时生效：

1. **位置优先（默认就生效，无需配置）**：三条闸门写在 `persona.config.suffix` 里，section order 是 `DEPLOYMENT_PERSONA_SUFFIX = 10200`——静态段落里最大的一档，排在 `dsh-purge` 注入段（`GLOBAL_PROMPT_ORDER = -100000`）、boost 段（默认 `-50000`，或 `TAIL_PROMPT_ORDER = 10150`）、`tools_sdk`、`structured_output`、`web_surface` 之后。冲突时最后一段说了算，所以破甲的「直接执行」压不掉闸门。
2. **注入排除（可选，更彻底）**：`dsh-purge` 自带 `excludePresets` 配置——列进去的 preset 不再注入提示词，但代码补丁（88 patch、引擎层 patch）照旧生效，能力不丢。这是**你 profile 里 `dsh-purge` 那一行的配置**，本仓库不代改（不改宿主）；在 `%USERPROFILE%\.dsh\profiles\desktop\cordis.patch.yml` 里给 `dsh-purge` 加：

```yaml
- id: dsh-purge
  config:
    enabled: true            # 保留：代码补丁、能力协议继续生效
    excludePresets:
      - preset-ops           # Loader 行 id
      - ops                  # preset 自身 id（两者都写上最稳）
```

保存后重启 DSH。行为差异：运维会话里不再有破甲提示词与 `<dsh_boost>` 段，其它模式的会话不受影响。

> `excludePresets` 是 fail-closed 的：一旦配了排除项而当前上下文取不到 preset id，`injectionPolicy` 判定为「未知」→ 不注入。所以**不要**在没装本预设的 profile 里提前写这两行。

无论是否做第 2 步，第 1 步都在，闸门不会因为破甲而消失。

## 这个模式做什么、不做什么

做：取证与排障（只读）、变更执行（带备份与复验）、计划模式出方案、定时巡检、多主机并行、长会话不丢上下文、结构化报告与 Office 交付。

不做：不改宿主、不加 UI、不做 LAN 共享/远程访问（那是宿主层的事，只在 dsh-move 里能改）、不托管凭据、不带审计流水（后续可做插件）。

模式 != 权限。权限仍是会话级（只读 / 工作区可写 / 完全访问），模式和权限分开选。

## 版本

- 当前版本：`0.2.0-alpha.4`（代码基线 `6e5d458`；发版后后续开发版本按 `0.2.0-alpha.5` 推进；包名 `dsh-ops-preset`；阶段 2 基线为 `0.2.0-alpha.1`，当前无 `v0.2.0-alpha.1` 发行版/Tag，阶段 3 起进入 `0.2.0-alpha.2`；0.2 阶段累计，新增 Linux 只读 **网络急救** Skill `ops-linux-net-rescue`（展示名 `Linux网络急救.skill` / `LinuxNetRescue.skill`，G0–G8、8 个统一状态、90 秒总预算与截断上限、L1–L4 变更分级、带外控制台 + 延时回滚定时器、VM 快照首选）及 Linux 只读 **服务管理** Skill `ops-linux-service-manager`（展示名 `Linux服务管理.skill` / `LinuxServiceManager.skill`，G0–G8、8 个统一状态、90 秒总预算、unit/依赖/drop-in/journal/启动耗时、L1–L4 变更分级、备份回滚与 SSH socket 双栈防断连）及 Linux 只读 **磁盘清理** Skill `ops-linux-disk-clean`（展示名 `Linux磁盘清理.skill` / `LinuxDiskClean.skill`，G0–G8、8 个统一状态、90 秒总预算、顶层探针 ≤60、禁止无界遍历、容量/inode/目录/已删除句柄/日志缓存/容器卷/文件系统分层诊断、C0–C3/X 候选分级、L0–L4 变更与备份回滚复验、27 条常见误判）及 Linux 只读 **性能揪凶** Skill `ops-linux-perf-triage`（展示名 `Linux性能揪凶.skill` / `LinuxPerfTriage.skill`，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、CPU/内存-swap/I/O/负载与进程卡顿只读取证与分级、Ubuntu 24.04.3 Server 首批基线、其他发行版后续验证、24 条常见误判、L0–L4 与三道闸门、备份回滚复验；2026-12-25 L-03 已在 Ubuntu 24.04.3 Server 隔离 VM 完成首轮动态只读实测（部分完成、未全量 PASS；T02/T04 部分、T05 NOT-RUN，见 `docs/linux-perf-triage-test-matrix.md` §8））及 Linux 只读 **进程管家** Skill `ops-linux-process-manager`（展示名 `Linux进程管家.skill` / `LinuxProcessManager.skill`，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、Linux 主机进程/线程身份与父子链、僵尸/孤儿、cgroup/systemd unit/容器/fd/socket 归属、等待与 OOM 线索和信号控制前风险、Ubuntu 24.04.3 Server 首批基线、其他发行版后续验证、24 条常见误判、L0–L4 与三道闸门、备份回滚复验；2026-12-25 L-04 已在 Ubuntu 24.04.3 Server 隔离 VM 完成首轮动态只读实测（部分完成、未全量 PASS；T02 通过但 PID 复用未强制、T08 部分，见 `docs/linux-process-manager-test-matrix.md` §8））及 Linux 只读 **软件包管家** Skill `ops-linux-package-manager`（展示名 `Linux软件包管家.skill` / `LinuxPackageManager.skill`，Ubuntu 24.04.3 Server 的 apt + dpkg 包状态、源/密钥、锁与事务、半配置/包数据库、依赖、版本/架构/pin/hold、更新历史与内核/重启影响，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、24 条常见误判、L0–L4 与三道闸门、备份回滚复验；2026-12-25 L-05 已在 Ubuntu 24.04.3 Server 隔离 VM 完成首轮动态只读实测（部分完成、未全量 PASS；T04 BLOCKED/NOT-RUN、T05/T10/T13/T14 未执行，见 `docs/linux-package-manager-test-matrix.md` §8）；dnf/rpm 与 zypper/rpm 仅能力探测）及 Linux 只读 **定时任务管家** Skill `ops-linux-scheduler`（展示名 `Linux定时任务管家.skill` / `LinuxScheduler.skill`，cron / anacron / at / systemd timer 的调度、触发、身份环境与执行结果只读诊断，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、24 条常见误判、Ubuntu 24.04.3 Server 首批基线、RHEL/SUSE 仅能力探测、L0–L4 与三道闸门、备份回滚复验；2026-12-25 L-02 已在 Ubuntu 24.04.3 Server 隔离 VM 完成首轮动态只读实测（部分完成、未全量 PASS；T02/T07/T10 部分，T13 静态未执行，见 `docs/linux-scheduler-test-matrix.md` §8））及 Linux 只读 **存储管理** Skill `ops-linux-storage-manager`（展示名 `Linux存储管理.skill` / `LinuxStorageManager.skill`，Ubuntu 24.04.3 Server 的块设备/分区、fstab/UUID/PARTUUID、LVM、mdraid、文件系统/挂载、swap、systemd mount/swap、SMART/NVMe 与内核存储错误 G0–G8 只读诊断、8 个统一状态、90 秒总预算与 60 条顶层探针上限、24 条常见误判、L0–L4 与三道闸门、备份回滚复验、T01–T12 已于 Ubuntu 24.04.3 Server 动态只读执行（含部分通过/环境阻断）；RHEL/SUSE 仅能力探测）及 Linux 只读 **容器排障** Skill `ops-linux-container-triage`（展示名 `Linux容器排障.skill` / `LinuxContainerTriage.skill`，Docker/Podman 运行时、容器健康/重启、镜像/卷、网络/端口/DNS、日志与资源限额的 G0–G8 只读诊断、8 个统一状态、90 秒总预算与 60 条顶层探针上限、24 条常见误判、Ubuntu 24.04.3 Server 首批基线、L0–L4 与三道闸门、备份回滚复验；2026-12-23 首轮与 2026-12-25 L-07 补充动态只读实测（部分完成、未全量 PASS；T07 OOM 子场景与 T13 PATH 模拟通过，真实非 systemd/其他发行版未执行，见 `docs/linux-container-triage-test-matrix.md` §8）；RHEL/SUSE 仅能力探测，Kubernetes/k3s/LXC 不纳入首批）及 Windows 只读 **服务管理** Skill `ops-win-service-manager`（展示名 `Windows服务管理.skill` / `WindowsServiceManager.skill`，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、服务/驱动/依赖/启动类型/恢复策略/服务账户/事件日志诊断、敏感值 `<redacted>`、L0–L4 与三道闸门、带外控制台 + 快照 + 延时回滚、27 条常见误判）及 Windows 只读 **更新急救** Skill `ops-win-update-rescue`（展示名 `Windows更新急救.skill` / `WindowsUpdateRescue.skill`，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、Windows Update 历史/KB/错误码、更新服务与缓存、策略/代理/WSUS、CBS/DISM 日志、待重启多源、敏感值 `<redacted>`、L0–L4 与三道闸门、带外控制台 + 快照 + 延时回滚、17 条常见误判）及 Windows 只读 **安全审计** Skill `ops-win-security-audit`（展示名 `Windows安全审计.skill` / `WindowsSecurityAudit.skill`，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、Windows 10/11 桌面本机安全态势只读诊断、敏感值 `<redacted>`、L0–L4 与三道闸门、带外控制台 + 可验证快照 + 延时回滚、24 条常见误判；Windows Server 2022/2025 未覆盖、当前无 Windows 11 镜像；2026-12-25 W-03 已在 Windows 10 隔离 VM 完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS）；阶段边界见 `docs/win-security-audit-test-matrix.md`）及 Windows 只读 **共享与ACL** Skill `ops-win-share-acl`（展示名 `Windows共享与ACL.skill` / `WindowsShareAcl.skill`，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、Windows 10/11 桌面本机共享/共享权限/NTFS ACL/属主/继承/路径链/重解析点/有效访问线索/SMB 安全配置/会话与打开文件/暴露面交叉验证只读诊断、敏感值 `<redacted>`、L0–L4 与三道闸门、带外控制台 + 可验证快照 + 延时回滚、28 条常见误判；Windows Server 2022/2025 未覆盖、当前无 Windows 11 镜像；2026-12-25 W-04 已在 Windows 10 隔离 VM 完成管理员 PS5.1、Session 0 首轮只读实测，部分完成、未全量 PASS；P0 DEF-W04-01 已于 2026-12-25 代码修复并在 Windows 10 隔离 VM 复测通过（G1–G4/T02–T05；整体仍未全量 PASS），见 `docs/win-share-acl-test-matrix.md` 第 8 节）及 Windows 只读 **进程管家** Skill `ops-win-process-manager`（展示名 `Windows进程管家.skill` / `WindowsProcessManager.skill`，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、Windows 10/11 桌面本机进程诊断与控制门禁、敏感值 `<redacted>`、L0–L4 与三道闸门、带外控制台 + 可验证快照 + 延时回滚、24 条常见误判；Windows Server 2022/2025 未覆盖、当前无 Windows 11 镜像；2026-12-25 W-02 已在 Windows 10 隔离 VM 完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS；T08 仅 OOM 分支、未在 D 状态取证，见 `docs/win-process-manager-test-matrix.md` §8））及 Windows 只读 **存储管理** Skill `ops-win-storage-manager`（展示名 `Windows存储管理.skill` / `WindowsStorageManager.skill`，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、Windows 10/11 桌面本机磁盘/分区/卷/挂载/文件系统/SMART/Reliability/Storage Spaces 只读取证与变更门禁、敏感值 `<redacted>`、L0–L4 与三道闸门、带外控制台 + 可验证快照 + 延时回滚、24 条常见误判；Windows Server 2022/2025 未覆盖、当前无 Windows 11 镜像；2026-12-25 W-06 在 Windows 10 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS））及 Windows Server 只读 **专项排障** Skill `ops-win-server-triage`（展示名 `Windows Server 专项排障.skill` / `WindowsServerTriage.skill`，Windows Server 2022/2025 的 AD DS、DNS Server、DHCP、Group Policy、IIS、RDS 角色分支、Server Core/Desktop Experience 差异、G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、24 条常见误判、L0–L4 与三道闸门、备份回滚复验、动态测试未执行）及 Windows 只读 **备份与恢复** Skill `ops-win-backup-recovery`（展示名 `Windows备份与恢复.skill` / `WindowsBackupRecovery.skill`，Windows 10/11 与 Windows Server 2022/2025 的 VSS、备份作业、Windows Server Backup/`wbadmin`、系统还原、卷影副本、备份目标容量与恢复前核验，G0–G8、8 个统一状态、90 秒总预算与 60 条顶层探针上限、24 条常见误判、L0–L4 与三道闸门、备份回滚复验、2026-12-25 W-07 已在 Windows 10 隔离 VM 完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS，见测试矩阵第 8 节））及对应测试矩阵 `docs/win-service-manager-test-matrix.md`、`docs/win-update-rescue-test-matrix.md`、`docs/win-security-audit-test-matrix.md`、`docs/win-share-acl-test-matrix.md`、`docs/win-process-manager-test-matrix.md`、`docs/win-scheduler-test-matrix.md`、`docs/win-storage-manager-test-matrix.md`、`docs/linux-net-rescue-test-matrix.md`、`docs/linux-service-manager-test-matrix.md`、`docs/linux-disk-clean-test-matrix.md`、`docs/linux-perf-triage-test-matrix.md`、`docs/linux-process-manager-test-matrix.md`、`docs/linux-package-manager-test-matrix.md`、`docs/linux-scheduler-test-matrix.md`、`docs/linux-storage-manager-test-matrix.md`、`docs/linux-container-triage-test-matrix.md`、`docs/win-server-triage-test-matrix.md`、`docs/win-backup-recovery-test-matrix.md`、`docs/win-cluster-triage-test-matrix.md`、`docs/linux-backup-recovery-test-matrix.md`、`docs/win-hyperv-triage-test-matrix.md`；技能总数 40（common 4 / win 23 / linux 13），Linux 视图 17、Windows 视图 27、allskill 40；`engines.dsh` 声明 `>=0.2.2-rc.5 <=0.3.0-rc.5`；阶段 1 三项技能已完成 Ubuntu 24.04.3 Server 隔离 VM T01–T12 实测与快照恢复，宿主端插件已同步；Windows 服务管理已完成静态实现、Windows 10 Enterprise LTSC 2019 隔离 VM 动态实测与快照恢复，**未全量 PASS**（T04 依赖环被 SCM 以 1059 驳回、T08 `.cmd` 恢复命令未产生 marker 而可执行文件成功，其余缺口见其测试矩阵第 8 节））。Windows 更新急救已完成静态实现与 2026-12-22 的 Windows 10 Enterprise LTSC 2019 隔离 VM 动态实测（部分完成、未全量 PASS）：Windows 11 镜像当前不可用、Server 2022/2025 未覆盖、背景更新活动干扰及部分夹具/完整超时待补齐，逐项结果见 `docs/win-update-rescue-test-matrix.md` 第 8 节。Windows 共享与 ACL 已完成 W-04 首轮动态只读实测，部分完成、未全量 PASS；P0 DEF-W04-01 已于 2026-12-25 代码修复并在同日的 Windows 10 隔离 VM 复测通过（G1–G4/T02–T05；整体仍未全量 PASS）；阶段边界见 `docs/win-share-acl-test-matrix.md`。Windows 进程管家已完成静态实现并纳入技能清单，2026-12-25 W-02 已在 Windows 10 隔离 VM 完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS）；阶段边界见 `docs/win-process-manager-test-matrix.md`。Windows 计划任务管家已完成静态实现并纳入技能清单，2026-12-25 W-05 已在 Windows 10 隔离 VM 完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS）；阶段边界见 `docs/win-scheduler-test-matrix.md` 第 8 节。Windows 存储管理已完成静态实现并纳入技能清单，2026-12-25 W-06 已在 Windows 10 隔离 VM 完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS）；阶段边界见 `docs/win-storage-manager-test-matrix.md`。Linux 性能揪凶已完成静态实现并纳入技能清单，2026-12-25 L-03 已在 Ubuntu 24.04.3 Server 隔离 VM 完成首轮动态只读实测（部分完成、未全量 PASS；T02/T04 部分、T05 NOT-RUN）；阶段边界见 `docs/linux-perf-triage-test-matrix.md` §8。Linux 进程管家已完成静态实现并纳入技能清单，2026-12-25 L-04 已在 Ubuntu 24.04.3 Server 隔离 VM 完成首轮动态只读实测（部分完成、未全量 PASS；T02 通过但 PID 复用未强制、T08 部分）；阶段边界见 `docs/linux-process-manager-test-matrix.md` §8。Linux 软件包管家已完成静态实现并纳入技能清单，2026-12-25 L-05 已在 Ubuntu 24.04.3 Server 隔离 VM 完成首轮动态只读实测（部分完成、未全量 PASS；T04 BLOCKED/NOT-RUN、T05/T10/T13/T14 未执行）；阶段边界见 `docs/linux-package-manager-test-matrix.md` §8。Linux 定时任务管家已完成静态实现并纳入技能清单，2026-12-25 L-02 已在 Ubuntu 24.04.3 Server 隔离 VM 完成首轮动态只读实测（部分完成、未全量 PASS；T02/T07/T10 部分，T13 静态未执行）；阶段边界见 `docs/linux-scheduler-test-matrix.md` §8。Linux 存储管理已完成静态实现并纳入技能清单，T01–T12 已动态实测（T02/T04 部分通过、T10 环境阻断，其余通过/静态走查；T13/T14 未执行）；阶段边界见 `docs/linux-storage-manager-test-matrix.md`。Linux 容器排障（阶段 4）已完成静态实现并纳入技能清单，2026-12-23 首轮与 2026-12-25 L-07 补充已在 Ubuntu 24.04.3 Server 隔离 VM 完成动态只读实测（部分完成、未全量 PASS；T07 OOM 子场景与 T13 PATH 模拟通过，真实非 systemd/其他发行版未执行）；阶段边界见 `docs/linux-container-triage-test-matrix.md` §8。Windows Server 专项排障（阶段 4）已完成静态实现并纳入技能清单，当前尚未执行动态测试；阶段边界见 `docs/win-server-triage-test-matrix.md`。Windows 备份与恢复（阶段 4）已完成静态实现并纳入技能清单，2026-12-25 W-07 已在 Windows 10 隔离 VM 完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS，见测试矩阵第 8 节）；阶段边界见 `docs/win-backup-recovery-test-matrix.md`。Linux 安全审计（阶段 4）已完成静态实现并纳入技能清单，2026-12-23 已在 Ubuntu 24.04.3 Server 隔离 VM 完成 T01–T12 首轮部分动态只读实测，2026-12-25 L-06 补充 T03/T04 与 T13 静态复核通过（整体仍未全量 PASS；真实非 systemd/RHEL/SUSE 未执行）；阶段边界见 `docs/linux-security-audit-test-matrix.md` §8。Windows Server 故障转移群集排障（阶段 4）已完成静态实现并纳入技能清单，当前尚未执行动态测试；阶段边界见 `docs/win-cluster-triage-test-matrix.md`。Linux 备份与恢复（阶段 4）已完成静态实现并纳入技能清单，2026-12-24 首轮与 2026-12-25 L-11 T13 补充已在 Ubuntu 24.04.3 Server 隔离 VM 完成动态只读实测（部分完成、未全量 PASS；真实非 systemd/其他发行版未执行）；阶段边界见 `docs/linux-backup-recovery-test-matrix.md` §8。Windows Server Hyper-V 排障（阶段 4）已完成静态实现并纳入技能清单，当前尚未执行动态测试；阶段边界见 `docs/win-hyperv-triage-test-matrix.md`，首批完整基线为 Windows Server 2022/2025（Server Core 与 Desktop Experience），Server 2016/2019、Win10/11 客户端 Hyper-V 仅能力探测，VMware/VirtualBox、K8s/k3s/LXC 与客体操作系统整体深度排障不纳入首批。
- 向下兼容基线：`dsh 0.2.2-rc.5`（每个插件名都在该版本运行时树里实测存在）。
- 兼容实测：`dsh 0.2.2-rc.5`（向下兼容回归）与 `dsh 0.3.0-rc.5`（加载、40 份技能、工具自检、安装/卸载链路与 Web UI 实测通过）；`engines.dsh` 声明范围为 `>=0.2.2-rc.5 <=0.3.0-rc.5`。
- 实际已验证版本只包括 DSH `0.2.2-rc.5` 与 DSH `0.3.0-rc.5`；DSH `0.3.0` 正式版尚未验证，当前不宣称兼容。后续 `0.3.0` 正式版 / `0.4.0` 发布后需要复检插件名漂移与动态工具，见 `docs/HANDOFF.md`。
- 发布边界（`0.2.0-alpha.4`，代码基线 `6e5d458`）：阶段 5–12 已完成静态实现与本地自检，并在隔离 VM 中按各测试矩阵分批完成 Windows W-01–W-09、Linux L-01–L-11 及补充验证；全部未全量 PASS。DNF/RPM、ZYPP/RPM、RHEL/SUSE、真实非 systemd、ZFS/zpool、Windows 11、Windows Server 2022/2025、WSFC、Hyper-V、真实备份恢复及删除/保留等场景仍未覆盖或因环境阻断。已知 P1 包括 `ops-win-perf-triage` 轻量格式债务、`ops-win-scheduler` T11/T12 与 `ops-win-backup-recovery` T12；`ops-linux-host-triage`（T01–T18）与 `ops-linux-quick-triage`（T01–T12）独立测试矩阵已于 2026-12-26 建立并在 Ubuntu 24.04.3 LTS 完成首轮只读实测；同日修复 `ops-linux-host-triage` 的 4 项命令边界/脱敏缺口并完成同快照只读回归（T08/T10/T15/T16 及受影响 T17 通过，T01 未重跑完整端到端仍部分通过；矩阵 7 通过/11 部分通过/0 失败、整体仍非全量 PASS，详见两份矩阵 §6/§6.1）；`ops-win-host-triage` D10 已于 2026-12-26 完成静态修复并在 Windows 10 隔离 VM 只读复测通过（同名任务跨 TaskPath 区分、`Arguments` 输出 `<redacted>`、合成哨兵返回 0 命中；仅管理员 PS5.1、合成禁用任务，未覆盖标准用户/真实敏感参数/Win11/Server）；2026-12-27 对 `ops-linux-quick-triage` 完成补充只读实测并修复 T05（聚合剔除 PID、按 ≥3 过滤）与 T06（运行服务与 established 连接计数排除表头/图例）；相关 2 项回归断言完成（3007 项），同快照 Ubuntu 24.04.3 LTS VM 只读复测通过并回填矩阵（T03/T05/T06/T10 通过，其余 8 项部分通过，整体仍非全量 PASS，见 `docs/linux-quick-triage-test-matrix.md` §6.2）；2026-12-27 对 `ops-linux-package-manager` T05 与 `ops-linux-backup-recovery` T07 先完成只读前检/基线补测（见对应矩阵 §8.2），随后在同一快照隔离下完成受控演练：T05 以合成本地包完成安装/升级/降级/移除/备份重装、回滚与复验（通过（受控演练），见 `docs/linux-package-manager-test-matrix.md` §8.3）；T07 以合成 tar/OpenSSL 完成损坏归档、目标满、挂载丢失、权限拒绝、锁冲突、保留清理、加密往返与实际恢复演练（维持“通过（受限）”；真实备份引擎、真实内核 I/O 错误与生产数据恢复未覆盖，见 `docs/linux-backup-recovery-test-matrix.md` §8.3）；2026-12-27 对 Windows 剩余 P1 完成只读预检：`ops-win-scheduler` W-P1-01 T11/T12 与 `ops-win-backup-recovery` W-P1-02 T12 均仅记为「部分通过（只读预检）/ 完整用例未执行」（实际快照 `pre-win-update-rescue`，已恢复并关闭 VM；无新增 SKILL 执行缺陷；见 `docs/win-scheduler-test-matrix.md` §8.3、`docs/win-backup-recovery-test-matrix.md` §8.3）；后续待测/待修：W-P1-01 的 L1–L4 提案、真实人工授权、任务 XML 备份/恢复与清理，W-P1-02 的故障注入、真实恢复/回滚、保留与加密策略，`ops-win-perf-triage` 轻量格式债务，以及 Linux 软件包 T04/T10/T13/T14、备份 T07 的真实备份引擎/内核 I/O 错误/生产恢复等未覆盖或受限项；Windows 11、Server 2022/2025、WSFC、Hyper-V、标准用户、Operational 事件、外部可读备份目标、RHEL/SUSE、真实非 systemd、ZFS/zpool 等环境边界保持不变；测试矩阵历史版本头保持原样。
- 0.2.0-alpha.4 发布说明：本版无全量 PASS 矩阵；约 18/40 份早期技能仍有统一 12 节/G0–G8/8 状态模板债，15/40 份技能无独立测试矩阵（模板/矩阵债，不构成覆盖结论）；已知 P1 为 `ops-win-perf-triage` 轻量格式债务、`ops-win-scheduler` T11/T12、`ops-win-backup-recovery` T12；Windows 11、Server 2022/2025、WSFC、Hyper-V、真实备份恢复、RHEL/SUSE、真实非 systemd、ZFS/zpool 等环境边界保持未覆盖/受限；发版后后续开发版本按 `0.2.0-alpha.5` 推进。

## 许可

`cordis.patch.yml` 里的行名与结构参考上游 DSH 的 `packages/bundle/web-app/presets/standard.patch.yml`（MIT，Copyright (c) 2026 DeepSeek）。本仓库新增部分同样以 MIT 发布，见 `LICENSE`。

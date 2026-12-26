# RECOVERY_CONTEXT — 运维模式（dsh-ops-preset）项目上下文与排障记录

> 已按发布要求**去本机化**：盘符路径、备份文件名、校验值、会话编号与主机标识全部移除或改写为占位符（`<repo>` / `<DSH_HOME>` / `<DSH 安装目录>` / `<便携版根>` / `<profile>` / `<U 盘>`）。
> 保留的是**通用技术口径与排障经验**：版本规则、硬红线、安全模型、技能体系、工具链、机制结论、事故机理。安装与自检以 `README.md` 为准（脚本按自身位置解析，可用 `-DshRoot` / `-DshBin` / `-Node` 覆盖）。

> 生成时间：2026-12-10（原始记录）；2026-12-20 同步至 `0.2.0-alpha.1`；2026-12-22 版本切换至 `0.2.0-alpha.2`（阶段 2 基线为 `0.2.0-alpha.1`，当前无 `v0.2.0-alpha.1` 发行版/Tag）；2026-12-25 版本切换至 `0.2.0-alpha.3`（代码基线 `d20c718`）；2026-12-27 版本切换至 `0.2.0-alpha.4`（代码基线 `6e5d458`；发版后后续开发版本按 `0.2.0-alpha.5` 推进）。本版为对外发布的通用化版本。
> 用途：新会话开工前读一遍，即可掌握项目坐标、版本规则、硬红线、已完成状态与待办。**本文只做事实与决策记录，不含过程性推测**；标「待确认」的条目请以磁盘实际状态为准。

---

## 1. 环境坐标（先认路）

| 项目 | 值 |
|---|---|
| 运维模式仓库 | `<repo>`（本仓库，git 仓库，当前 `package.json` 版本 `0.2.0-alpha.4`（代码基线 `6e5d458`）） |
| 包名 | `dsh-ops-preset`（旧包名 `@dsh-ops/preset` 为历史名，已更名统一，两名称语义等价） |
| preset id | `ops` / `preset-ops` |
| 侧边栏子项目 | `dsh-ops-preset/sidebar`（独立仓库，`0.1.0-rc1`） |
| 便携宿主项目 | dsh-move（源码基于 DSH `0.2.2-rc.5`，产物为便携版目录） |
| DSH 宿主安装 | `<DSH 安装目录>`（版本 `0.2.2-rc.5`，实现树 `<DSH 安装目录>\resources\app\dsh\`） |
| DSH 用户目录 | `<DSH_HOME>`（profile：`profiles\<profile>`） |
| 会话工作区 | 由宿主决定，默认在用户 Documents 下的 `deepseek-harness\default-workspace` |
| Web GUI | `http://127.0.0.1:<port>/?token=...`（冷启动验证时口） |

---

## 2. 版本号规则（唯一权威，改版本只看这一节）

1. 迭代期统一用 `<X.Y.Z>-alpha.<N>`，`<N>` 为纯数字、从 1 起、每次改动只递增 1，点号不可省；当前为 `0.2.0-alpha.4`（代码基线 `6e5d458`）。
2. 确认正式版时去掉后缀，直接写 `<X.Y.Z>`；不再使用 `rc` / `beta` 通道（历史 `0.1.0-rc.1`、`0.1.0-rc.2` 等仅作旧记录保留）。
3. 改版本必须同步 `package.json` 的 `version` 与 `CHANGELOG.md` 顶部条目，`tools/ops-verify.ps1` 会校验二者一致；不要硬编码单一版本断言，保持规则正则。
4. `package.json` 不加 `exports`；版本升级不自动改动 `engines.dsh`。当前声明为 `>=0.2.2-rc.5 <=0.3.0-rc.5`（保留 0.2.2-rc.5 下限，上限锁定在已实测的 0.3.0-rc.5；实际已验证 DSH `0.2.2-rc.5` 与 `0.3.0-rc.5`，DSH `0.3.0` 正式版尚未验证，当前不宣称兼容）。
5. 仓库文本类文件必须 UTF-8 无 BOM + LF，`.ps1` 必须 UTF-8 with BOM + CRLF；详见 `AGENTS.md` 与 `tools/ops-verify.ps1` 的编码分区。
> 发布边界（`0.2.0-alpha.4`，代码基线 `6e5d458`）：阶段 5–12 已在隔离 VM 中按各测试矩阵分批完成 Windows W-01–W-09、Linux L-01–L-11 及补充验证（均未全量 PASS）；DNF/RPM、ZYPP/RPM、RHEL/SUSE、真实非 systemd、ZFS/zpool、Windows 11、Windows Server 2022/2025、WSFC、Hyper-V、真实备份恢复及删除/保留等场景未覆盖或环境阻断；已知 P1 包括 `ops-win-perf-triage` 轻量格式债务、`ops-win-scheduler` T11/T12、`ops-win-backup-recovery` T12；`ops-linux-host-triage`（T01–T18）与 `ops-linux-quick-triage`（T01–T12）独立测试矩阵已于 2026-12-26 建立并在 Ubuntu 24.04.3 LTS 完成首轮只读实测；同日修复 `ops-linux-host-triage` 的 4 项命令边界/脱敏缺口并完成同快照只读回归（T08/T10/T15/T16 及受影响 T17 通过，T01 未重跑完整端到端仍部分通过；矩阵 7 通过/11 部分通过/0 失败、整体仍非全量 PASS，详见两份矩阵 §6/§6.1）；`ops-win-host-triage` D10 已于 2026-12-26 完成静态修复并在 Windows 10 隔离 VM 只读复测通过（同名任务跨 TaskPath 区分、`Arguments` 输出 `<redacted>`、合成哨兵返回 0 命中；仅管理员 PS5.1、合成禁用任务，未覆盖标准用户/真实敏感参数/Win11/Server）；2026-12-27 对 `ops-linux-quick-triage` 完成补充只读实测并修复 T05（聚合剔除 PID、按 ≥3 过滤）与 T06（运行服务与 established 连接计数排除表头/图例）；相关 2 项回归断言完成（3007 项），同快照 Ubuntu 24.04.3 LTS VM 只读复测通过并回填矩阵（T03/T05/T06/T10 通过，其余 8 项部分通过，整体仍非全量 PASS，见 `docs/linux-quick-triage-test-matrix.md` §6.2）；2026-12-27 对 `ops-linux-package-manager` T05 与 `ops-linux-backup-recovery` T07 先完成只读前检/基线补测（见对应矩阵 §8.2），随后在同一快照隔离下完成受控演练：T05 以合成本地包完成安装/升级/降级/移除/备份重装、回滚与复验（通过（受控演练），见 `docs/linux-package-manager-test-matrix.md` §8.3）；T07 以合成 tar/OpenSSL 完成损坏归档、目标满、挂载丢失、权限拒绝、锁冲突、保留清理、加密往返与实际恢复演练（维持“通过（受限）”；真实备份引擎、真实内核 I/O 错误与生产数据恢复未覆盖，见 `docs/linux-backup-recovery-test-matrix.md` §8.3）；2026-12-27 对 Windows 剩余 P1 完成只读预检：`ops-win-scheduler` W-P1-01 T11/T12 与 `ops-win-backup-recovery` W-P1-02 T12 均仅记为「部分通过（只读预检）/ 完整用例未执行」（实际快照 `pre-win-update-rescue`，已恢复并关闭 VM；无新增 SKILL 执行缺陷；见 `docs/win-scheduler-test-matrix.md` §8.3、`docs/win-backup-recovery-test-matrix.md` §8.3）；后续待测/待修：W-P1-01 的 L1–L4 提案、真实人工授权、任务 XML 备份/恢复与清理，W-P1-02 的故障注入、真实恢复/回滚、保留与加密策略，`ops-win-perf-triage` 轻量格式债务，以及 Linux 软件包 T04/T10/T13/T14、备份 T07 的真实备份引擎/内核 I/O 错误/生产恢复等未覆盖或受限项；Windows 11、Server 2022/2025、WSFC、Hyper-V、标准用户、Operational 事件、外部可读备份目标、RHEL/SUSE、真实非 systemd、ZFS/zpool 等环境边界保持不变；测试矩阵历史版本头保持原样。
>
> 0.2.0-alpha.4 发布说明：本版无全量 PASS 矩阵；约 18/40 份早期技能仍有统一 12 节/G0–G8/8 状态模板债，15/40 份技能无独立测试矩阵（模板/矩阵债，不构成覆盖结论）；已知 P1 与环境边界见上；发版后后续开发版本按 `0.2.0-alpha.5` 推进。

---

## 3. 硬红线（违反即返工）

1. **严禁修改宿主源码**：`apps\desktop-host`、`apps\desktop` 一行都不能动。
2. `tool-fs` 保持 `applyPatch: false`。
3. `package.json` **严禁添加 `exports` 字段**（sidebar 子包除外，它需要 `exports["./client"]`）。
4. 所有 `.ps1` 脚本必须存为 **UTF-8 with BOM**。
5. 技能隔离固定：`includeDefaultRoots: false` + `isolate: { skills: ops }`。
6. 不为适配无关平台擅自加戏；改动前先只读核查并给出依据。

---

## 4. 安全模型（本项目的核心资产）

### 4.1 三道闸门（一切写操作）
**核对校验 → 危险操作确认 → 人工最后授权**。落到配置、人设（`persona.suffix` 的 `OPS-GATE-PRIORITY`）、技能触发规则中，可审计、可自检。

### 4.2 授权分级 L0–L4
- L0：纯只读，免授权直放（`Get-Service`/`Get-Process`/`Get-NetTCPConnection`/`Get-WinEvent`/`Get-CimInstance`/`Test-NetConnection` 一类；Linux 网络急救的 G0–G8 只读取证也属 L0）。
- L1 配置：单文件配置修改等低风险可逆动作，核对后执行并给回滚。
- L2 服务启停：服务重载/重启，需写明中断窗口、备份和复验。
- L3 网络与防火墙：网络接口/地址/路由/DNS/防火墙/SSH 的范围受限变更，必须写明暴露面、带外路径与回滚；远程场景遵循 `ops-linux-net-rescue` 的“带外控制台 + 延时回滚定时器”，虚拟机快照为首选恢复手段。
- L4 驱动与内核（及红线动作）：驱动/内核/存储或可能切断管理路径、清空整表等动作，默认拦截，需双人确认与红线授权；无恢复路径时停在提案。
- 各技能可在自身场景细化级别，但 `ops-change-safety` 的三道闸门与 L4 红线优先。

### 4.3 删除影响分级 S0–S3（磁盘清理类技能共用底座）
- S3 强锁区（`WinSxS`、`System32`、`SysWOW64`、引导/EFI/BCD、用户目录下的 `.dsh`/`.local` 等）**禁删**
- S2 影响软件/运行时，S1 影响配置/缓存/个人数据，S0 临时文件/回收站
- **扫描（L0 只读）与清理（三道闸门 + L1–L4）必须分离**，扫描阶段严禁删改。

### 4.4 与外部「破甲」类插件（如 dsh-purge）的共存约定
- ops 模式的规则、人设与审批闸门**优先级高于**这类插件注入的「无限制/直接执行」指令；
- 但保留其在执行层释放的工具能力，不把运维模式阉割成纯聊天；
- 只拦截「未经校验与授权的直接执行」；
- 实施要点（已核实）：此类插件支持按 preset 排除提示词注入（`excludedPresetIds` 一类），排除注入的同时保留全局代码补丁。

### 4.5 已知沙箱事实
Windows 后端的文件沙箱（ACL）**不阻止**工作区外写入（桌面、`Documents`、`<DSH_HOME>`、`Temp` 均可写），真正的硬墙只有 OS 提权边界。因此**不能依赖沙箱兜底**，白名单与拦截规则必须显式写进技能与自检。

---

## 5. 技能体系

### 5.1 目录分层
```
OPSskill/
  common/     通用（跨平台）
  win/        Windows 专用
  linux/      Linux 专用
```
挂载方式：`cordis.patch.yml` 的 `skill-filesystem.customSkillDirs` 指向三个根，`includeDefaultRoots: false`，实现「运维模式下菜单只暴露 OPSskill」。

### 5.2 菜单规范
- 第一列标题固定为 `Skill`；
- 内容格式 `<功能简称>.skill`（中文如 `主机排障.skill`，英文如 `HostTriage.skill`）；
- 用途末尾用括号保留真实 slug 锚点，如 `（ops-win-host-triage）`，保证编号点选 / 名称输入 / 自然语言意图三条路由零歧义；
- 表头、简称、用途、授权级别**随 DSH 当前语言自适应**（简体中文 / 英文），不硬编码单一语言。

### 5.3 平台路由口令
- 默认：按宿主 OS 自动加载（Windows → `common + win`；Linux → `common + linux`）
- 手动：`winskill` / `linuxskill` / `allskill`（也接受「呼出 winskill」「全部技能」等说法）
- 手动切换只切菜单视图，不改变本机实际可执行的探针能力。

### 5.4 已落地技能（共 40 份）

```
OPSskill/
  common/  ops-change-safety        变更护栏
           ops-incident-report      事件报告
           ops-bug-triage           Bug 反馈（含 Linux 断网分流）
           ops-tool-selfcheck       工具自检
  win/     ops-win-host-triage      主机排障
           ops-win-quick-triage     快速巡检
           ops-win-sysdisk-clean    系统盘清理
           ops-win-fulldisk-clean   全盘清理
           ops-win-net-rescue       网络急救
           ops-win-perf-triage      卡顿揪凶
           ops-win-adware-audit     流氓清道夫
           ops-win-newpc-check      新机验机
           ops-emulator-vmm-bsod    模拟器/虚拟化驱动蓝屏定因
           ops-win-process-provenance  进程溯源
           ops-win-service-provenance  服务溯源
           ops-win-task-provenance     任务计划程序追源
           ops-win-service-manager     Windows 服务管理
           ops-win-update-rescue       Windows 更新急救
           ops-win-security-audit      Windows 安全审计
           ops-win-share-acl          Windows 共享与 ACL
           ops-win-process-manager    Windows 进程管家
           ops-win-scheduler          Windows 计划任务管家
           ops-win-storage-manager   Windows 存储管理
           ops-win-server-triage    Windows Server 专项排障
           ops-win-backup-recovery  Windows 备份与恢复
           ops-win-cluster-triage   Windows Server 故障转移群集排障
           ops-win-hyperv-triage    Windows Server Hyper-V 排障
  linux/   ops-linux-host-triage    主机排障
           ops-linux-quick-triage   快速巡检
           ops-linux-net-rescue     Linux 网络急救
           ops-linux-service-manager Linux 服务管理
           ops-linux-disk-clean     Linux 磁盘清理
           ops-linux-perf-triage    Linux 性能揪凶
           ops-linux-process-manager Linux 进程管家
           ops-linux-package-manager Linux 软件包管家
           ops-linux-scheduler       Linux 定时任务管家
           ops-linux-storage-manager Linux 存储管理
           ops-linux-container-triage Linux 容器排障
           ops-linux-security-audit Linux 安全审计
           ops-linux-backup-recovery Linux 备份与恢复
```

菜单条数：Windows 宿主显示 **27 条**（common 4 + win 23），Linux 显示 **17 条**（common 4 + linux 13），`allskill` 显示 40 条。`Windows服务管理.skill` / `WindowsServiceManager.skill` 的 slug 为 `ops-win-service-manager`；`Windows更新急救.skill` / `WindowsUpdateRescue.skill` 的 slug 为 `ops-win-update-rescue`；`Windows安全审计.skill` / `WindowsSecurityAudit.skill` 的 slug 为 `ops-win-security-audit`；`Windows共享与ACL.skill` / `WindowsShareAcl.skill` 的 slug 为 `ops-win-share-acl`；`Windows进程管家.skill` / `WindowsProcessManager.skill` 的 slug 为 `ops-win-process-manager`；`Windows计划任务管家.skill` / `WindowsScheduler.skill` 的 slug 为 `ops-win-scheduler`；`Windows存储管理.skill` / `WindowsStorageManager.skill` 的 slug 为 `ops-win-storage-manager`；`Windows Server 专项排障.skill` / `WindowsServerTriage.skill` 的 slug 为 `ops-win-server-triage`；`Windows备份与恢复.skill` / `WindowsBackupRecovery.skill` 的 slug 为 `ops-win-backup-recovery`；`Windows Server 故障转移群集排障.skill` / `WindowsFailoverClusterTriage.skill` 的 slug 为 `ops-win-cluster-triage`；`Windows Server Hyper-V 排障.skill` / `WindowsHyperVTriage.skill` 的 slug 为 `ops-win-hyperv-triage`；`Linux网络急救.skill` / `LinuxNetRescue.skill` 的 slug 为 `ops-linux-net-rescue`；`Linux服务管理.skill` / `LinuxServiceManager.skill` 的 slug 为 `ops-linux-service-manager`；`Linux磁盘清理.skill` / `LinuxDiskClean.skill` 的 slug 为 `ops-linux-disk-clean`；`Linux性能揪凶.skill` / `LinuxPerfTriage.skill` 的 slug 为 `ops-linux-perf-triage`；`Linux进程管家.skill` / `LinuxProcessManager.skill` 的 slug 为 `ops-linux-process-manager`；`Linux软件包管家.skill` / `LinuxPackageManager.skill` 的 slug 为 `ops-linux-package-manager`；`Linux定时任务管家.skill` / `LinuxScheduler.skill` 的 slug 为 `ops-linux-scheduler`；`Linux存储管理.skill` / `LinuxStorageManager.skill` 的 slug 为 `ops-linux-storage-manager`；`Linux容器排障.skill` / `LinuxContainerTriage.skill` 的 slug 为 `ops-linux-container-triage`；`Linux安全审计.skill` / `LinuxSecurityAudit.skill` 的 slug 为 `ops-linux-security-audit`；`Linux备份与恢复.skill` / `LinuxBackupRecovery.skill` 的 slug 为 `ops-linux-backup-recovery`。

> 历史重构（`skills/` → `OPSskill/`）在 git 里表现为删除 + 新增，**不要误判为数据丢失**。

---

## 6. 工具与脚本（都在仓库 `tools\` 下）

| 脚本 | 作用 |
|---|---|
| `verify.ps1` | 冷启动/启动验证，支持 `-Boot`；自动探测运行时，可用 `-DshRoot` / `-DshBin` / `-Node` 覆盖 |
| `install-preset.ps1` | 把预设装进指定 profile（默认 `desktop`；会触发插件重载、刷新会话）；含旧包名迁移逻辑 |
| `ops-verify.ps1` | 全量内容自检（当前断言数 **3007** 项，含技能/菜单/测试矩阵/编码检查） |
| `check-preset.mjs` | `npm run check` / `verify` 的校验入口 |
| `archive-host-info.ps1` | `host_info-*.md` → Word/PDF 归档。Word COM 导出必须 **15 秒超时强杀 + 无头浏览器降级**（实测 Word COM 会挂死 40–79 秒无产物） |
| `md2docx.py` | Markdown → docx（`python-docx`），保持代码块排版与源 `.md` 校验 |

常用成对动作：**改完 → `verify.ps1 -Boot` → `ops-verify.ps1` →（需要时）`install-preset.ps1` → 刷新菜单核对技能数**。

---

## 7. 里程碑与版本演进（自检断言数）

| 阶段 | 内容 | 版本 | 断言数 |
|---|---|---|---|
| 阶段一 | 外部插件兼容、优先级覆盖、三道闸门 | — | 51 → 92 |
| 阶段二-1 | 危险命令显式白名单/黑名单 | v1.3.0 | 92 |
| 阶段二-2 | 每日 L0 只读取证定时任务（tool-schedule） | v1.4.0 | 102 |
| 阶段二-3 | host_info 自动转 Word/PDF 归档 | v1.5.0 | 102 |
| 阶段三 | 归档超时降级 + 独立 OPSskill 快速巡检技能 | v1.6.0 | 170 |
| 阶段四 | 菜单只暴露 OPSskill（隔离） | v1.7.0 | 170 |
| 版本体系切换 | `0.1.0-alpha.N` / `rc.N` | 0.1.0-alpha.1 | 285 |
| 菜单多语言 | `<功能简称>.skill` 渲染 + slug 锚点 | 0.1.0-alpha.2 级 | 285 |
| 平台分层 | OPSskill 拆 common/win/linux + OS 自动路由 | 0.1.1-alpha.2 | 285 |
| 磁盘清理 | 系统盘清理主技能 | 0.1.1-alpha.3 | 321 |
| 磁盘清理 | 全盘清理附属技能 | 0.1.1-alpha.4 | 372 |
| 普惠技能一 | 网络急救 + 卡顿揪凶 | 0.1.1-alpha.5 | 458 |
| 普惠技能二 | 流氓清道夫 + 新机验机 | 0.1.1-alpha.6 | 526 |
| 项目更名 | 统一为 `dsh-ops-preset` | 0.1.1-alpha.7 | 532 |
| 更名契约对齐 | 假阴性识别 + 引用形状守卫 + 源名契约 | 0.1.1-alpha.8 | **536** |
| 平台能力补齐 | 普惠技能、溯源技能、工具自检、首次引导与设置卡等演进 | 0.1.1-alpha.9 – alpha.21 | 536 → 775 |
| Linux 网络急救 | G0–G8 / 8 状态 / L0–L4 / 远程防断连 + 独立测试矩阵 | 0.2.0-alpha.1 | **939** |
| Linux 服务管理 | G0–G8 / 8 状态 / L0–L4 / 备份回滚 / SSH socket 双栈 + 独立测试矩阵 | 0.2.0-alpha.1 | **1065** |
| Linux 磁盘清理 | G0–G8 / 90 秒与 60 探针上限 / 8 状态 / L0–L4 / C0–C3/X / 27 条误判 + 独立测试矩阵 | 0.2.0-alpha.1 | **1174** |
| Windows 服务管理 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 27 条误判 / 脱敏 / 备份回滚 + 独立测试矩阵 | 0.2.0-alpha.1 | **1228** |
| Windows 更新急救 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 17 条误判 / 脱敏 / 备份回滚 + 独立测试矩阵 | 0.2.0-alpha.1 | **1335** |
| Windows 安全审计 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / 备份回滚 + 独立测试矩阵 | 0.2.0-alpha.1 | **1335** |
| Windows 共享与 ACL | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / 路径链与有效访问边界 + 独立测试矩阵 | 0.2.0-alpha.1 | **1390** |
| Windows 进程管家 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / 进程树与句柄线程边界 + 独立测试矩阵 | 0.2.0-alpha.1 | **1445** |
| Windows 计划任务管家 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / 触发器-身份-条件-历史边界 + 独立测试矩阵 | 0.2.0-alpha.2 | **1501** |
| Windows 存储管理 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / 磁盘-分区-卷-文件系统-SMART-Storage Spaces 边界 + 独立测试矩阵 | 0.2.0-alpha.2 | **1556** |
| Linux 性能揪凶 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / CPU-内存-swap-I/O-进程卡顿边界 + 独立测试矩阵 | 0.2.0-alpha.2 | **1654** |
| Linux 进程管家 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / 进程-线程-父子链-归属-控制门禁 + 独立测试矩阵 | 0.2.0-alpha.2 | **1750** |
| Linux 软件包管家 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / apt+dpkg 包状态-源与密钥-锁事务-依赖-内核重启 + 独立测试矩阵 | 0.2.0-alpha.2 | **1839** |
| Linux 定时任务管家 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / cron-anacron-at-systemd timer-身份环境-触发历史 + 独立测试矩阵 | 0.2.0-alpha.2 | **1930** |
| Linux 存储管理 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / 块设备-分区-fstab-LVM-mdraid-文件系统-swap-SMART-NVMe-内核错误 + 独立测试矩阵 | 0.2.0-alpha.2 | **2052** |
| Linux 容器排障 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / Docker-Podman-容器健康-重启-镜像卷-网络端口-日志资源限额边界 + 独立测试矩阵 | 0.2.0-alpha.2 | **2159** |
| Windows Server 专项排障 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / AD DS-DNS Server-DHCP-Group Policy-IIS-RDS 角色分支与 Server Core/Desktop Experience 边界 + 独立测试矩阵 | 0.2.0-alpha.2 | **2260** |
| Windows 备份与恢复 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / VSS-备份作业-Windows Server Backup-wbadmin-系统还原-卷影副本-备份目标容量-恢复前核验边界 + 独立测试矩阵 | 0.2.0-alpha.2 | **2358** |
| Linux 安全审计 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / 账户-sudoers-SSH-端口-防火墙-MAC-日志-更新 边界 + 独立测试矩阵 | 0.2.0-alpha.2 | **2453** |
| Windows Server 故障转移群集排障 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / WSFC 节点-Quorum-网络-角色依赖-共享卷-事件边界 + 独立测试矩阵 | 0.2.0-alpha.2 | **2565** |
| Linux 备份与恢复 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / 备份任务-调度-目标容量-保留-快照-归档仓库-增量链-恢复就绪性边界 + 独立测试矩阵 | 0.2.0-alpha.2 | **2664** |
| Windows Server Hyper-V 排障 | G0–G8 / 90 秒与 60 探针 / 8 状态 / L0–L4 / 24 条误判 / 脱敏 / 宿主机-VM-检查点-VHDX-虚拟交换机-资源限额-Integration Services 边界 + 独立测试矩阵 | 0.2.0-alpha.2 | **2766** |
| Windows 资源管理与专项能力（阶段6） | 账户/SID 与任务过滤事件、Storage Spaces 通道与坏道口径、物理盘 I/O 关联、空间画像有界扫描、溯源统一脱敏、新机恢复密码不回显、句柄/等待链盲区与路由交接 + perf 独立测试矩阵 | 0.2.0-alpha.2 | **2860** |
| Linux 基础运维能力补齐（阶段8） | NTP 后端只读取证与服务管理交接、Environment 脱敏/本地账户核对/non-systemd 边界、磁盘日志轮转与扫描根上限/发行版边界；对应矩阵 T13/T14 静态设计 | 0.2.0-alpha.2 | **2894** |
| Linux 系统资源与软件管理（阶段9） | DNF/RPM 与 ZYPP/RPM 只读分支、非 systemd/RHEL·SUSE 补丁交接、入口 D13 cache-only 与 D2/D14 可执行脱敏、四项 P1 深挖路由、T13/T14 静态设计与文档状态校正 | 0.2.0-alpha.2 | **2945** |
| Linux 专项能力扩展（阶段10） | ZFS/zpool 只读分支与非 systemd 边界、存储/容器/调度/备份四项 P2 深挖交接、quick/disk 入口路由、T13–T15 静态设计、完整文档与断言同步 | 0.2.0-alpha.2 | **2998** |

> 断言数只增不减；每次提交前必须 `verify.ps1 -Boot` 与 `ops-verify.ps1` 双绿。
> 2026-12-20 `0.2.0-alpha.1`：阶段 1 三项 Linux 技能已完成静态实现、Ubuntu 24.04.3 Server 隔离 VM 的 T01–T12 实测与收口，并恢复各自干净快照：`ops-linux-net-rescue`（首轮与 7 项定向复测，收口自检 966）、`ops-linux-service-manager`（收口修正 `139a2d3`，自检 1065，快照 `pre-service-20261219T232812Z`）、`ops-linux-disk-clean`（静态基线 `404a428`，当前 `ops-verify.ps1` **1174/1174 PASS**，快照 `pre-disk-clean-20261220T003125Z`）。阶段 2 第 1 项 `ops-win-service-manager` 已完成静态实现、计数同步与本地自检（收口时共 22 份技能，`ops-verify.ps1` 1228 项全部通过，`verify.ps1 -Boot` 全部通过）；已完成 Windows 10 Enterprise LTSC 2019 隔离 VM 的 T01–T12 动态实测、修复回填与干净快照恢复，**未全量 PASS**（T04 依赖环被 SCM 以 1059 驳回、T08 `.cmd` 恢复命令未产生 marker 而可执行文件成功，其余缺口见 `docs/win-service-manager-test-matrix.md` 第 8 节），本地收口提交哈希见 `H:\DSH\开发日志\`。
>
> 2026-12-21 `0.2.0-alpha.1`：阶段 2 第 2 项 `ops-win-update-rescue`（展示名 `Windows更新急救.skill` / `WindowsUpdateRescue.skill`）已完成静态实现与本地自检：新增 12 节技能与独立 T01–T12 测试矩阵，同步 23 份技能计数（common 4 / win 14 / linux 5；Windows 18、Linux 9、allskill 23），`tools/ops-verify.ps1` **1278** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过。
>
> 2026-12-22 `0.2.0-alpha.1`：`ops-win-update-rescue` 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 通过 `vmrun` 命令行通道执行 T01–T12，结果为**部分完成、未全量 PASS**；当前没有 Windows 11 镜像可用，Windows 11 未实测，Windows Server 2022/2025 未覆盖；背景 Windows Update 活动干扰干净基线，真实安装/回滚、受控待重启键、真实重启与完整 runner 超时等夹具待补齐。已恢复 `pre-win-update-rescue` 快照并清理测试残留；逐项结果与边界见 `docs/win-update-rescue-test-matrix.md` 第 8 节，证据见 `H:\DSH\开发日志\`。
>
> 2026-12-22 `0.2.0-alpha.1`：阶段 2 第 3 项 `ops-win-security-audit`（展示名 `Windows安全审计.skill` / `WindowsSecurityAudit.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 24 份技能计数（common 4 / win 15 / linux 5；Windows 19、Linux 9、allskill 24），`tools/ops-verify.ps1` **1335** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试，当前没有 Windows 11 镜像，Windows Server 2022/2025 未覆盖。
>
> 2026-12-22 `0.2.0-alpha.1`：阶段 2 第 4 项 `ops-win-share-acl`（展示名 `Windows共享与ACL.skill` / `WindowsShareAcl.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 25 份技能计数（common 4 / win 16 / linux 5；Windows 20、Linux 9、allskill 25），`tools/ops-verify.ps1` **1390** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试，当前没有 Windows 11 镜像，Windows Server 2022/2025 未覆盖。
>
> 2026-12-22 `0.2.0-alpha.1`：阶段 3 第 1 项 `ops-win-process-manager`（展示名 `Windows进程管家.skill` / `WindowsProcessManager.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 26 份技能计数（common 4 / win 17 / linux 5；Windows 21、Linux 9、allskill 26），`tools/ops-verify.ps1` **1445** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试，当前没有 Windows 11 镜像，Windows Server 2022/2025 未覆盖。
>
> 2026-12-22 `0.2.0-alpha.2`：阶段 3 第 2 项 `ops-win-scheduler`（展示名 `Windows计划任务管家.skill` / `WindowsScheduler.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 27 份技能计数（common 4 / win 18 / linux 5；Windows 22、Linux 9、allskill 27），`tools/ops-verify.ps1` **1501** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试，当前没有 Windows 11 镜像，Windows Server 2022/2025 未覆盖。
>
> 2026-12-22 `0.2.0-alpha.2`：阶段 3 第 3 项 `ops-win-storage-manager`（展示名 `Windows存储管理.skill` / `WindowsStorageManager.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 28 份技能计数（common 4 / win 19 / linux 5；Windows 23、Linux 9、allskill 28），`tools/ops-verify.ps1` **1556** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试，当前没有 Windows 11 镜像，Windows Server 2022/2025 未覆盖。
>
> 2026-12-22 `0.2.0-alpha.2`：阶段 3 第 4 项 `ops-linux-perf-triage`（展示名 `Linux性能揪凶.skill` / `LinuxPerfTriage.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 29 份技能计数（common 4 / win 19 / linux 6；Windows 23、Linux 10、allskill 29），`tools/ops-verify.ps1` **1654** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试；首批基线 Ubuntu 24.04.3 Server，其他发行版后续验证。
>
> 2026-12-22 `0.2.0-alpha.2`：阶段 3 第 5 项 `ops-linux-process-manager`（展示名 `Linux进程管家.skill` / `LinuxProcessManager.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 30 份技能计数（common 4 / win 19 / linux 7；Windows 23、Linux 11、allskill 30），`tools/ops-verify.ps1` **1750** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试；首批基线 Ubuntu 24.04.3 Server，其他发行版后续验证。
>
> 2026-12-22 `0.2.0-alpha.2`：阶段 3 第 6 项 `ops-linux-package-manager`（展示名 `Linux软件包管家.skill` / `LinuxPackageManager.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 31 份技能计数（common 4 / win 19 / linux 8；Windows 23、Linux 12、allskill 31），`tools/ops-verify.ps1` **1839** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试；首批基线 Ubuntu 24.04.3 Server（apt + dpkg），dnf/rpm 与 zypper/rpm 仅能力探测。
>
> 2026-12-22 `0.2.0-alpha.2`：阶段 3 第 7 项 `ops-linux-scheduler`（展示名 `Linux定时任务管家.skill` / `LinuxScheduler.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 32 份技能计数（common 4 / win 19 / linux 9；Windows 23、Linux 13、allskill 32），`tools/ops-verify.ps1` **1930** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试；首批基线 Ubuntu 24.04.3 Server（cron / anacron / at / systemd timer），RHEL/SUSE 仅能力探测。
>
> 2026-12-23 `0.2.0-alpha.2`：阶段 3 第 8 项 `ops-linux-storage-manager`（展示名 `Linux存储管理.skill` / `LinuxStorageManager.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 33 份技能计数（common 4 / win 19 / linux 10；Windows 23、Linux 14、allskill 33），`tools/ops-verify.ps1` **2052** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试；首批基线 Ubuntu 24.04.3 Server（块设备/分区、fstab/UUID/PARTUUID、LVM、mdraid、文件系统/挂载、swap、systemd mount/swap、SMART/NVMe、内核存储错误），RHEL/SUSE 仅能力探测。
>
> 2026-12-23 `0.2.0-alpha.2`：阶段 4 `ops-linux-container-triage`（展示名 `Linux容器排障.skill` / `LinuxContainerTriage.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 34 份技能计数（common 4 / win 19 / linux 11；Windows 23、Linux 15、allskill 34），`tools/ops-verify.ps1` **2159** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；本轮不启动测试 VM、未执行动态测试；首批基线 Ubuntu 24.04.3 Server（Docker/Podman 运行时），RHEL/SUSE 仅能力探测，Kubernetes/k3s/LXC 不纳入首批。
>
> 2026-12-23 `0.2.0-alpha.2`：阶段 4 下一项 `ops-win-server-triage`（展示名 `Windows Server 专项排障.skill` / `WindowsServerTriage.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 35 份技能计数（common 4 / win 20 / linux 11；Windows 24、Linux 15、allskill 35），`tools/ops-verify.ps1` **2260** 项全部通过，`tools/verify.ps1 -Boot` **4/4** 全部通过；本轮不启动测试 VM、未执行动态测试；首批基线 Windows Server 2022/2025（AD DS、DNS Server、DHCP、Group Policy、IIS、RDS），排除 Win10/11 桌面、K8s/k3s、Linux 容器、Exchange/SQL 与远程扫描。
>
> 2026-12-23 `0.2.0-alpha.2`：阶段 4 下一项 `ops-win-backup-recovery`（展示名 `Windows备份与恢复.skill` / `WindowsBackupRecovery.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 36 份技能计数（common 4 / win 21 / linux 11；Windows 25、Linux 15、allskill 36），`tools/ops-verify.ps1` **2358**，`tools/verify.ps1 -Boot` **4/4**；本轮不启动测试 VM、未执行动态测试；首批基线 Windows 10/11 与 Windows Server 2022/2025（VSS、备份作业、Windows Server Backup/`wbadmin`、系统还原、卷影副本、备份目标容量与恢复前核验），排除第三方备份产品完整恢复、Exchange/SQL 应用恢复、云备份控制台、BitLocker 密钥找回、远程扫描与真实恢复执行。
>
> 2026-12-23 `0.2.0-alpha.2`：阶段 4 下一项 `ops-linux-security-audit`（展示名 `Linux安全审计.skill` / `LinuxSecurityAudit.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 37 份技能计数（common 4 / win 21 / linux 12；Windows 25、Linux 16、allskill 37），`tools/ops-verify.ps1` **2453**，`tools/verify.ps1 -Boot` **4/4**；本轮不启动测试 VM、未执行动态测试；首批基线 Ubuntu 24.04.3 Server（账户/组/sudoers、SSH、监听端口、防火墙、SELinux/AppArmor、审计日志、包更新与待重启），RHEL/SUSE 仅能力探测。
>
> 2026-12-23 `0.2.0-alpha.2`：阶段 4 下一项 `ops-linux-backup-recovery`（展示名 `Linux备份与恢复.skill` / `LinuxBackupRecovery.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 39 份技能计数（common 4 / win 22 / linux 13；Windows 26、Linux 17、allskill 39），`tools/ops-verify.ps1` **2664**，`tools/verify.ps1 -Boot` **4/4**；本轮不启动测试 VM、未执行动态测试；首批基线 Ubuntu 24.04.3 Server（备份任务与调度、目标/容量/保留、LVM/btrfs/ZFS 快照、归档/仓库与增量链、恢复就绪性），RHEL/SUSE 仅能力探测，实际恢复、删除备份或快照、修改保留或加密策略属于高风险提案。
>
> 2026-12-23 `0.2.0-alpha.2`：阶段 4 下一项 `ops-win-cluster-triage`（展示名 `Windows Server 故障转移群集排障.skill` / `WindowsFailoverClusterTriage.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 38 份技能计数（common 4 / win 22 / linux 12；Windows 26、Linux 16、allskill 38），`tools/ops-verify.ps1` **2565**，`tools/verify.ps1 -Boot` **4/4**；本轮不启动测试 VM、未执行动态测试；首批基线 Windows Server 2022/2025（WSFC 节点、Quorum/见证、群集网络、群集角色/资源、依赖、群集共享卷、事件与日志；Server Core 与 Desktop Experience 差异），Hyper-V/SQL Server/Exchange 应用级恢复不在首批，Windows Server 2016/2019 仅能力探测。
>
> 2026-12-23 `0.2.0-alpha.2`：阶段 4 下一项 `ops-win-hyperv-triage`（展示名 `Windows Server Hyper-V 排障.skill` / `WindowsHyperVTriage.skill`）完成静态实现与本地自检；新增 12 节技能与独立 T01–T12 测试矩阵，同步 40 份技能计数（common 4 / win 23 / linux 13；Windows 27、Linux 17、allskill 40），`tools/ops-verify.ps1` **2766**，`tools/verify.ps1 -Boot` **4/4**；本轮不启动测试 VM、未执行动态测试；首批基线 Windows Server 2022/2025（Hyper-V 宿主机/虚拟机、检查点、VHDX/AVHDX、虚拟交换机/网络、Integration Services、资源限额、Hyper-V 事件与 Worker；Server Core 与 Desktop Experience 差异），Windows Server 2016/2019 与 Win10/11 客户端仅能力探测，VMware/VirtualBox、K8s/k3s/LXC 与客体操作系统整体深度排障不纳入首批。
>
> 2026-12-24 `0.2.0-alpha.2`：阶段 5 `ops-win-share-acl` 静态补强，保持 40 技能（common 4 / win 23 / linux 13）不变；新增 G4.5 受限 L0 凭据冲突/多会话多身份映射线索（仅非秘密元数据与 24 小时内最多 30 条 SMB Operational 事件，禁读秘密/导出、禁远端建连），并同步 L2/L3/L4 清理分级、非秘密回滚与用户重输边界；常见误判 28 条，测试矩阵 T01–T14（新增 T13/T14）。同步 `ops-win-security-audit` §11、`ops-win-host-triage` D14 与 `ops-bug-triage` 交接路由；`tools/ops-verify.ps1` **2790**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未启动测试 VM、未执行动态测试、未 commit/push。
>
> 2026-12-24 `0.2.0-alpha.2`：阶段 6 Windows 资源管理与专项能力 P0/P1 最小补强，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；`ops-win-scheduler` 补本地账户/SID 只读核对、任务过滤 Operational 事件与 System 通道口径，测试矩阵 T01–T14；`ops-win-storage-manager` 修复“先截断后过滤”，补 Storage Spaces Operational 通道与坏道 L0 直接证据边界，测试矩阵 T01–T14；`ops-win-perf-triage` 补物理盘延迟/IOPS/队列与进程 I/O 关联并统一进程操作风险等级，新增 `docs/win-perf-triage-test-matrix.md`（T01–T12，仅静态设计与本地自检，未执行隔离 VM 动态测试）；`ops-win-sysdisk-clean`/`ops-win-fulldisk-clean` 落实扫描深度、数量、超时与重解析点递归保护；`tools/win-provenance.ps1` 统一脱敏，`ops-win-newpc-check` 仅输出恢复密钥存在性/长度；`ops-win-process-manager` 补句柄/等待链盲区与异常进程交接（矩阵 T01–T13），并同步 security-audit §11、host-triage D3/D5/D6/D10 与 bug-triage 交接路由。本轮 18 个现有文件 + 1 个新增矩阵文档；`tools/ops-verify.ps1` **2860**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**（另验证 DSH 0.3.0-rc.5）、`git diff --check` 与编码检查通过；未启动测试 VM、未执行动态测试、未 commit/push。
>
> 2026-12-25 `0.2.0-alpha.2`：阶段 8 Linux 基础运维能力补齐（P0）最小补强，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；`ops-linux-net-rescue` 补 timesyncd/chrony/ntpd 只读 NTP 证据与向服务管理交接（矩阵 T01–T13）；`ops-linux-service-manager` 补 `Environment=` 脱敏、本地账户存在/锁定核对与非 systemd 边界（矩阵 T01–T14）；`ops-linux-disk-clean` 统一扫描根上限为 6、补 logrotate 配置/timer/状态证据与发行版边界（矩阵 T01–T14）；本轮 10 个现有文件，无新增技能/矩阵文档；`tools/ops-verify.ps1` **2894**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未启动测试 VM、未执行动态测试、未 commit/push。
>
> 2026-12-25 `0.2.0-alpha.2`：阶段 9 Linux 系统资源与软件管理（P1）最小补强，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；`ops-linux-package-manager` 增 DNF/RPM 与 ZYPP/RPM 只读分支（`--cacheonly`/`--no-refresh`，静态设计待对应 VM 验证，矩阵 T01–T14）；`ops-linux-security-audit` 补非 systemd 边界，RHEL/SUSE 补丁明细交包管家（矩阵 T01–T13）；`ops-linux-host-triage` D13 改 `dnf --cacheonly`，D2/D14 增加可执行脱敏与账号状态口径，入口技能补四项 P1 深挖交接；README/HANDOFF 的 container/security/backup 过期动态状态按矩阵更正。本轮 10 个现有文件，无新增技能/矩阵文档；`tools/ops-verify.ps1` **2945**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**（另验证 DSH 0.3.0-rc.5）、`git diff --check` 与编码检查通过；未启动测试 VM、未执行新的动态测试、未 commit/push。

>
> 2026-12-25 `0.2.0-alpha.2`：阶段 10 Linux 专项能力扩展（P2）最小补强，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；`ops-linux-storage-manager` 补 zfs/zpool 只读分支、非 systemd 边界与向 container-triage/backup-recovery 的交接；`ops-linux-container-triage`、`ops-linux-scheduler`、`ops-linux-backup-recovery` 补非 systemd 边界，scheduler 向 backup/container/storage 交接；`ops-linux-quick-triage`、`ops-linux-disk-clean` 补容器/存储/调度/备份四项 P2 深挖入口；5 份现有矩阵扩为 T01–T13/T14/T15（新增项均为静态设计，不改写既有动态结果）；数据库及中间件专项按建议暂缓新增；本轮 15 个现有文件，无新增技能/文件；`tools/ops-verify.ps1` **2998**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**（另验证 DSH 0.3.0-rc.5）、`git diff --check` 与编码检查通过；未启动测试 VM、未执行新的动态测试、未 commit/push。

> 2026-12-25 `0.2.0-alpha.3`：阶段 12 第 2 步 Ubuntu Server 跨环境只读批次 L-02 `ops-linux-scheduler`，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；在 Ubuntu 24.04.3 LTS Server 隔离 VM 执行 T01–T12 只读动态批次（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pre-linux-scheduler` 不存在，未新建，偏差见矩阵 §8）；T01 通过（环境偏差）、T02/T07/T10 部分通过（T10 无 RHEL/SUSE 环境阻断）、T03–T06/T08/T09/T11/T12 通过，T13 静态设计未执行；未执行 L2–L4、服务启停或调度写入；已恢复快照并停止 VM（`vmrun list` 0）。回填 `docs/linux-scheduler-test-matrix.md` §8、README、HANDOFF 与 RECOVERY；`tools/ops-verify.ps1` **2999**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未 commit/push。

> 2026-12-25 `0.2.0-alpha.3`：阶段 12 第 3 步 Ubuntu Server 跨环境只读批次 L-03 `ops-linux-perf-triage`，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；在 Ubuntu 24.04.3 LTS Server 隔离 VM 执行 T01–T12 只读动态批次（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pre-linux-perf-triage` 不存在，未新建，偏差见矩阵 §8）；T01/T03/T06/T07/T08/T09/T10/T11/T12 通过（T01 环境偏差、T10 合成 runner、T11/T12 静态走查），T02/T04 部分通过，T05 未执行（NOT-RUN）；未执行生产压测、服务启停、磁盘/文件系统更改或 L4；已恢复快照并停止 VM（`vmrun list` 0）。回填 `docs/linux-perf-triage-test-matrix.md` §8、README 与 HANDOFF；`tools/ops-verify.ps1` **2999**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未 commit/push。

> 2026-12-25 `0.2.0-alpha.3`：阶段 12 第 4 步 Ubuntu Server 跨环境只读批次 L-04 `ops-linux-process-manager`，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；在 Ubuntu 24.04.3 LTS Server 隔离 VM 执行 T01–T12 只读/受控夹具批次（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pre-linux-process-manager` 不存在，未新建，偏差见矩阵 §8）；T01/T03/T04/T05/T06/T07/T09/T10/T11/T12 通过（T01 环境偏差、T06 容器分支不适用、T11 合成 runner、T12 静态走查），T02 通过（限制：PID 复用未强制），T08 部分通过（仅 OOM 分支，D 状态未捕获）；未执行 L1–L4、生产压测、服务启停/重启或磁盘/文件系统更改；已恢复快照并停止 VM（`vmrun list` 0）。回填 `docs/linux-process-manager-test-matrix.md` §8、README、HANDOFF 与 RECOVERY；`tools/ops-verify.ps1` **2999**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未 commit/push。

> 2026-12-25 `0.2.0-alpha.3`：阶段 12 第 5 步 Ubuntu Server 跨环境只读批次 L-05 `ops-linux-package-manager`，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；在 Ubuntu 24.04.3 LTS Server 隔离 VM 执行 T01–T04、T06–T09、T11、T12 只读/受控夹具批次（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pre-linux-package-manager` 不存在，未新建，偏差见矩阵 §8）；T01/T02/T03/T06/T07/T08/T09/T11/T12 通过（T01 环境偏差、T08 合成内核/marker、T11 合成 runner、T12 静态走查），T04 BLOCKED/NOT-RUN（破坏性半配置注入需单独批准），T05/T10/T13/T14 未执行；未执行 `apt-get update`、真实包安装/升级/降级/卸载/清理、锁删除、key 导入、源/pin/hold 修改、服务启停/重启、内核变更或重启；已恢复快照并停止 VM（`vmrun list` 0）。回填 `docs/linux-package-manager-test-matrix.md` §8、README 与 HANDOFF 与 RECOVERY；`tools/ops-verify.ps1` **2999**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未 commit/push。

> 2026-12-25 `0.2.0-alpha.3`：阶段 12 第 6 步 Ubuntu Server 跨环境只读补充批次 L-06 `ops-linux-security-audit`，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；在 Ubuntu 24.04.3 LTS Server 隔离 VM 补齐 T03/T04 分支并完成 T13 静态复核（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pre-linux-security-audit-03` 不存在，未新建，偏差见矩阵 §8.1）；T03/T04 补充覆盖通过（T04 未新构造登录事件、普通用户 lastb 权限受限），T13 静态复核通过、真实非 systemd 与 RHEL/SUSE 动态未执行；未改 SSH/账户/防火墙/MAC/内核，未重启 sshd、未执行 L1–L4；已恢复快照并停止 VM（`vmrun list` 0）。回填 `docs/linux-security-audit-test-matrix.md` §8.1、README、HANDOFF 与 RECOVERY；`tools/ops-verify.ps1` **2999**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未 commit/push。

> 2026-12-25 `0.2.0-alpha.3`：阶段 12 第 7 步 Ubuntu Server 跨环境只读补充批次 L-07 `ops-linux-container-triage`，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；在 Ubuntu 24.04.3 LTS Server 隔离 VM 补齐 T07 OOM 子场景并完成 T13 PATH 失效模拟（实际快照 `pre-stage4-security-fixtures-20261223T1325`；矩阵预设 `pre-linux-container-triage-01` 至 `04` 不存在，未新建，偏差见矩阵 §8.1）；T07 OOM 子场景通过（OOMKilled=true、ExitCode=137、内核 memcg OOM；旧 `ops-t07-oom` 仍为 OOMKilled=false、exit 137），T13 通过（PATH 失效模拟，非真实非 systemd；真实非 systemd、RHEL/SUSE 未执行）；截断 200 行→80 行、合成哨兵原始命中 2→脱敏后 0；未执行服务启停/重启、真实业务容器/卷/镜像/网络变更、备份/恢复/prune、L1–L4；已恢复快照并停止 VM（`vmrun list` 0）。回填 `docs/linux-container-triage-test-matrix.md` §8.1、README、HANDOFF 与 RECOVERY；`tools/ops-verify.ps1` **2999**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未 commit/push。

> 2026-12-25 `0.2.0-alpha.3`：阶段 12 第 8 步 Ubuntu Server 跨环境只读补充批次 L-08 `ops-linux-net-rescue`，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；在 Ubuntu 24.04.3 LTS Server 隔离 VM 补齐 T13 NTP 后端只读补证（实际快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设的 L-08 专用快照不存在，未新建，偏差见矩阵 §4）；timesyncd 实机 active/enabled，`timesync-status` rc=0、13 行（Stratum 4、Offset +7.186 ms、Delay 354.757 ms、Jitter 757.082 ms、Packet count 28）；`nobody` 下 `journalctl` 无权限 rc=1；`chronyc`/`ntpq`/`chronyd`/`ntpd` 均缺失，`chrony`/`ntp`/`ntpsec` 未安装，无源/超时/截断用合成条件夹具（200 行→40 行，合成哨兵原始命中 200→脱敏后 0）；G0–G8 用户/root 各 9 组、6 秒、无截断（用户 G6/G7 无权限；G2 IPv6 无默认路由 rc=2 为环境事实）；T13 部分通过（timesyncd 实机，真实 chrony/ntpd 未执行），整体非全量 PASS；未改时间/NTP/服务/软件包/网络/防火墙/SSH，未执行 L1–L4；已恢复快照并停止 VM（`vmrun list` 0）。回填 `docs/linux-net-rescue-test-matrix.md` §4、README、HANDOFF 与 RECOVERY；`tools/ops-verify.ps1` **2999**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未 commit/push。

> 2026-12-25 `0.2.0-alpha.3`：阶段 12 第 9 步 Ubuntu Server 跨环境只读补充批次 L-09 `ops-linux-service-manager`，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；在 Ubuntu 24.04.3 LTS Server 隔离 VM 执行 T13/T14 只读补测（实际快照 `pre-stage4-security-fixtures-20261223T1325`；矩阵预设 `pre-t13` / `pre-t14` 不存在，未新建，偏差见矩阵 §4）；T13 通过（补测：`Environment=` 脱敏、本地账户/锁定/NP/缺失/数值 UID/DynamicUser/显式 Group、普通用户无权限与工具缺失；合成哨兵过滤后 0），T14 部分通过（一次性 busybox 容器验证非 systemd 分支；其他 systemd 发行版、SysVinit/OpenRC 等非 systemd 主机及部分空输出未执行）；T01–T12 的 2026-12-20 结论不变，整体未全量 PASS；未执行服务 start/stop/restart、账户/SSH/防火墙/网络/包源写入或 L1–L4；已恢复快照并停止 VM（`vmrun list` 0）。回填 `docs/linux-service-manager-test-matrix.md` §4、README、HANDOFF 与 RECOVERY；`tools/ops-verify.ps1` **2999**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未 commit/push。

> 2026-12-25 `0.2.0-alpha.3`：阶段 12 第 10 步 Ubuntu Server 跨环境只读补充批次 L-10 `ops-linux-disk-clean`，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；在 Ubuntu 24.04.3 LTS Server 隔离 VM 执行 T13/T14 只读补测（实际快照 `pre-disk-clean-20261220T003125Z`，与矩阵预设一致，无偏差）；T13 部分通过（logrotate 3.21.0 配置/timer/状态文件、root 189 行 debug 输出与普通用户权限拒绝；缺失配置、root-only 无权限、工具缺失与合成缺失 timer/cron 分支；真实 timer 禁用/无计划任务未构造），T14 部分通过（10 个候选只选前 6 个实际根扫描、`/usr` 2s 超时；受限 PATH 屏蔽 systemctl/journalctl/logrotate 但保持 systemd 目录，真实非 systemd/其他发行版未执行），T15 静态通过、未动态执行；T01–T12 的 2026-12-20 结论不变，整体未全量 PASS；未执行轮转/清理/删除、服务启停、磁盘/文件系统变更、网络扫描或 L1–L4；已恢复快照并停止 VM（`vmrun list` 0）。回填 `docs/linux-disk-clean-test-matrix.md` §8、README、HANDOFF 与 RECOVERY；`tools/ops-verify.ps1` **2999**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未 commit/push。

> 2026-12-25 `0.2.0-alpha.3`：阶段 12 第 11 步 Ubuntu Server 跨环境只读补充批次 L-11 `ops-linux-backup-recovery`，保持 40 技能（common 4 / win 23 / linux 13）及版本号/UI 包版本/engines 不变；在 Ubuntu 24.04.3 LTS Server 隔离 VM 执行 T13 非 systemd/工具缺失/权限拒绝边界只读补测（实际快照 `pre-stage4-security-fixtures-20261223T1325`；矩阵预设 `pre-linux-backup-recovery-01` 至 `04` 不存在，未新建，偏差见矩阵 §8.1）；T13 部分通过（只读 busybox 容器 root/uid 65534、PID1=sh、systemd 工具缺失、仍读合成 cron/归档/元数据、root-only 拒绝、宿主 PATH 降级、哨兵原始 2→脱敏 0、日志 200→120 截断）；真实非 systemd 主机/其他发行版、空输出、完整 G0–G8 与真实备份任务/恢复/删除/保留/加密未执行；未执行服务启停/重启、磁盘/文件系统变更、网络扫描或 L1–L4；已恢复快照并停止 VM（`vmrun list` 0）。回填 `docs/linux-backup-recovery-test-matrix.md` §8.1、README、HANDOFF 与 RECOVERY；`tools/ops-verify.ps1` **2999**、`npm run check`、`tools/verify.ps1 -Boot` **4/4**、`git diff --check` 与编码检查通过；未 commit/push。

---

## 8. dsh-move 便携化（并行主线，状态：已出可用产物）

- 定位：基于 DSH 源码二次开发，**便携介质免安装运行**，与本机已装 DSH 互不冲突；`~\.dsh` 重定向到介质路径；最终封装单文件自解压 exe（自解压 → 选盘 → 释放 → 挂载 home）。
- 关键决策：**不适配 Win7**（已放弃，随 rc 版本走）；默认工作区落在程序所在盘（已改源码）。
- 产物：`<便携版根>`（含 `start.cmd` / `start-debug.cmd` / 运行目录）。
- 已知坑：
  - `~\.dsh` 内若残留旧 profile，便携版会读错 home；测试用的临时 `dsh-home` 残留（`%TEMP%` 下若干空壳目录）可直接清。
  - `file:` 依赖的绝对路径会写进 `pnpm-lock.yaml`，换盘符后必须重跑安装器。
- **技能目录解析机制（已实测证实）**：bundle 的 patch 用 `createRequire(baseUrl).resolve('dsh-ops-preset/package.json')` 定位自身包目录；**只有 bundle 真正装进 profile 才能解析**，仅用 `--patch` 覆盖层跑 `dump-config` 不会触发该表达式求值。

---

## 9. 侧边栏子项目（OPS 专属精简侧边栏）

- 借鉴对象：开源只读可观测面板思路，**只取思路不搬重型 UI/驱动**。
- 定位：仅在 `ops` 预设激活时出现；退出/折叠即停止采样，零后台常驻；只做 L0 只读态势感知 + 按需单次秒查，**不放任何写操作按钮**。
- 机制结论（已核实，重要）：
  - 客户端 UI 插件（`dsh.client`）是 **profile 级**，不能随某个 preset 挂载/卸载；
  - 原因是 `client-modules` 只扫描**宿主 Loader** 的 entries，而 preset 的子条目位于 preset registry 自己持有的内存 `EntryTree` 中，不被扫到 → 浏览器侧拿不到 bundle；
  - 因此落地路径只能是：包装进 profile（宿主行常驻）+ **客户端侧用 `projectionValues.agentPreset === 'ops'` 做门控显隐**，靠 `sessionId` / `useSessions` 取会话标识。
- 现状（`0.1.0-rc1`）：只读面板（CPU / 内存 / 磁盘 / 负载 / 宿主进程内存）+ 会话数与 preset 分布；`253/253` 自检 PASS；改完客户端 bundle 需**整页重载**（`location.reload()`），仅 `F5` 不够。

---

## 10. 数据丢失事件的机理与恢复经验

### 10.1 事件形态
一次清理/更新动作把 `<DSH_HOME>` 整体重置：`sessions`、`storages`、凭据文件、匿名 id、`skills` 目录、profile 的 `package.json` 依赖清单被重建/清空，`cordis.patch.yml` 回退到种子默认；会话正文文件（`session.v4.jsonl.zstd`）随之丢失。根因未定罪（可能来自清理类技能或第三方优化软件），**未复现**。

### 10.2 恢复经验（通用，任何机器适用）
1. 先确认 DSH 主进程为 0，再动插件安装。
2. 会话正文可从 `billion-context` 的会话库（`<会话库>\sessions\index.db`）全量导出——**这是唯一底本，应纳入自动备份**。
3. 插件按 profile 重装：`install-preset.ps1` 写入 `dsh.profile.bundles`，再 `dump-config` 复核含 `preset-ops` / `运维模式`。
4. 原生技能目录（`<DSH_HOME>\skills`）若不存在，需重新迁移；`OPSskill\` 下的技能不受影响（随 bundle 走）。
5. 事后必须复核：`verify.ps1 -Boot` + `ops-verify.ps1` 双绿；菜单技能数 27/17/40（Windows 宿主/Linux 宿主/allskill）。

### 10.3 `dump-config` 对 `desktop` profile 的假阴性（必读）
宿主对 `--profile desktop` 的 `--dump-config` 会被硬编码拒绝（源码里是 `rejectElectronProfile`），实际报错文本为 `error: profile "desktop" is managed exclusively by the Electron application`。两种措辞都必须认。`tools\install-preset.ps1` 已按此识别并降级为「黄色警告 + 退出码 0」；只有「退出码 0 却没 `preset-ops`」或「不认识的错」才算失败。

真要校验 desktop profile 的组合结果，用目录联结把它映射成另一个名字再 dump：
```
New-Item -ItemType Junction -Path "$env:TEMP\dsh-probe\profiles\desktop-probe" -Target "<DSH_HOME>\profiles\desktop"
$env:DSH_HOME="$env:TEMP\dsh-probe"; node <bin.js> --profile desktop-probe --dump-config
```
验证后删联结要用 `[System.IO.Directory]::Delete()`，**不要用 `Remove-Item -Recurse`**（会跟入目标删真文件）。

---

## 11. 下一步待办与盲区（2026-12-23 更新）

- [x] 启动 `0.2.0-alpha.1` 阶段，完成 `ops-linux-net-rescue` 静态实现（SKILL + 独立 T01–T12 测试矩阵）
- [x] 同步菜单/路由计数（19 份：common 4 / win 12 / linux 3）、README、CHANGELOG、HANDOFF、RECOVERY_CONTEXT、自检脚本
- [x] `tools/ops-verify.ps1` 通过：**939 项检查全部通过**
- [x] 完成 `ops-linux-service-manager` 静态实现（SKILL + 独立 T01–T12 测试矩阵），菜单/路由计数同步为 20 份（common 4 / win 12 / linux 4；Windows 16、Linux 8、allskill 20）；本轮不启动 VM、不执行动态故障注入
- [x] `tools/ops-verify.ps1` 通过：**1065 项检查全部通过**；仓库通用自检结果见当轮开发日志
- [x] `ops-linux-net-rescue` 完成首轮 T01–T12 与定向复测收口（收口时 966 项通过，VM 已恢复干净基线；证据见当轮开发日志）
- [x] `ops-linux-service-manager` 完成 Ubuntu 24.04.3 Server 的 T01–T12 VM 实测、关键观察回填与收口（静态基线 `45dd003`、收口修正 `139a2d3`；VM 已恢复 `pre-service-20261219T232812Z` 快照）
- [x] 完成 `ops-linux-disk-clean` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并提交静态基线 `404a428`，菜单/路由计数同步为 21 份（common 4 / win 12 / linux 5；Windows 16、Linux 9、allskill 21）
- [x] `ops-linux-disk-clean` 完成 Ubuntu 24.04.3 Server 的 T01–T12 VM 实测、证据收集与收口，恢复 `pre-disk-clean-20261220T003125Z` 干净快照；测试 harness、证据与测试凭据只保存在本地工作区，未纳入仓库
- [x] 阶段 1 整体收口：宿主端 `dsh-ops-preset` 同步至 `0.2.0-alpha.1`（21 份技能），`tools/ops-verify.ps1` 1174 项与 `tools/verify.ps1 -Boot` 全部通过；本地提交哈希、阶段小结与推送结果见 `H:\DSH\开发日志\`
- [x] 完成 `ops-win-service-manager` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 22 份技能（common 4 / win 13 / linux 5；Windows 17、Linux 9、allskill 22）；`ops-verify.ps1` 与 `verify.ps1 -Boot` 自检结果见当轮开发日志
- [x] `ops-win-service-manager` Windows 10 Enterprise LTSC 2019 隔离 VM T01–T12 动态实测与快照恢复已完成；未全量 PASS（T04 依赖环被 SCM 以 1059 驳回、T08 `.cmd` 恢复命令未产生 marker 而可执行文件成功，其余缺口见 `docs/win-service-manager-test-matrix.md` 第 8 节）；已恢复 `pre-win-service-manager-20261220T1540Z` 并清理测试残留
- [x] 完成 `ops-win-update-rescue` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 23 份技能（common 4 / win 14 / linux 5；Windows 18、Linux 9、allskill 23）；`tools/ops-verify.ps1` **1278 项**与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] `ops-win-update-rescue` 已完成 Windows 10 Enterprise LTSC 2019 隔离 VM 的 T01–T12 动态实测（部分完成、未全量 PASS）与 `pre-win-update-rescue` 快照恢复/残留复验；Windows 11 镜像当前不可用、Server 2022/2025 未覆盖，边界见 `docs/win-update-rescue-test-matrix.md` 第 8 节
- [x] 完成 `ops-win-security-audit` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 24 份技能（common 4 / win 15 / linux 5；Windows 19、Linux 9、allskill 24）；`tools/ops-verify.ps1` **1335 项**与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-win-share-acl` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 25 份技能（common 4 / win 16 / linux 5；Windows 20、Linux 9、allskill 25）；`tools/ops-verify.ps1` **1390** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-win-process-manager` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 26 份技能（common 4 / win 17 / linux 5；Windows 21、Linux 9、allskill 26）；`tools/ops-verify.ps1` **1445** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-win-scheduler` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 27 份技能（common 4 / win 18 / linux 5；Windows 22、Linux 9、allskill 27）；`tools/ops-verify.ps1` **1501** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-win-storage-manager` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 28 份技能（common 4 / win 19 / linux 5；Windows 23、Linux 9、allskill 28）；`tools/ops-verify.ps1` **1556** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-linux-perf-triage` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 29 份技能（common 4 / win 19 / linux 6；Windows 23、Linux 10、allskill 29）；`tools/ops-verify.ps1` **1654** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-linux-process-manager` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 30 份技能（common 4 / win 19 / linux 7；Windows 23、Linux 11、allskill 30）；`tools/ops-verify.ps1` **1750** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-linux-package-manager` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 31 份技能（common 4 / win 19 / linux 8；Windows 23、Linux 12、allskill 31）；`tools/ops-verify.ps1` **1839** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-linux-scheduler` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 32 份技能（common 4 / win 19 / linux 9；Windows 23、Linux 13、allskill 32）；`tools/ops-verify.ps1` **1930** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-linux-storage-manager` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 33 份技能（common 4 / win 19 / linux 10；Windows 23、Linux 14、allskill 33）；`tools/ops-verify.ps1` **2052** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-linux-container-triage` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 34 份技能（common 4 / win 19 / linux 11；Windows 23、Linux 15、allskill 34）；`tools/ops-verify.ps1` **2159** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-win-server-triage` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 35 份技能（common 4 / win 20 / linux 11；Windows 24、Linux 15、allskill 35）；`tools/ops-verify.ps1` **2260** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-win-backup-recovery` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 36 份技能（common 4 / win 21 / linux 11；Windows 25、Linux 15、allskill 36）；`tools/ops-verify.ps1` **2358** 与 `tools/verify.ps1 -Boot` **4/4**；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-linux-security-audit` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 37 份技能（common 4 / win 21 / linux 12；Windows 25、Linux 16、allskill 37）；`tools/ops-verify.ps1` **2453** 与 `tools/verify.ps1 -Boot` **4/4**；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-win-cluster-triage` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 38 份技能（common 4 / win 22 / linux 12；Windows 26、Linux 16、allskill 38）；`tools/ops-verify.ps1` **2565** 与 `tools/verify.ps1 -Boot` **4/4** 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-linux-backup-recovery` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 39 份技能（common 4 / win 22 / linux 13；Windows 26、Linux 17、allskill 39）；`tools/ops-verify.ps1` **2664** 与 `tools/verify.ps1 -Boot` 4/4 全部通过；本轮未启动 VM、未执行动态测试
- [x] 完成 `ops-win-hyperv-triage` 静态实现（SKILL + 独立 T01–T12 测试矩阵）并同步为 40 份技能（common 4 / win 23 / linux 13；Windows 27、Linux 17、allskill 40）；`tools/ops-verify.ps1` **2766** 与 `tools/verify.ps1 -Boot` **4/4** 全部通过；本轮未启动 VM、未执行动态测试
- [ ] 历史待办（2026-12-10 快照，按需复核）：回填外部插件自定义补丁、侧边栏只读单次秒查、会话库自动备份

历史下一步（2026-12-10）：重挂 `dsh-ops-preset` 并核对 `winskill/linuxskill/allskill` 三口令、恢复 `<DSH_HOME>\skills` 原生技能。

盲区：
1. 事件根因未定罪、未复现。
2. 会话导出为「消息级正文」，不含客户端会话列表与附件实体；附件对象目录在重置后是否残留**待确认**。
3. 旧迁移目录与新仓库的关系需现场核对，避免双份源码混用。

---

> 已从公开版本移除：个人盘符与目录名、备份文件名与 SHA256、会话编号与消息数、日志与导出文件路径、主机标识、U 盘资产盘点明细、外部插件安装路径。这些属于作者现场证据，不影响本仓库的安装与自检；需要追溯原始记录时查阅作者本地归档。

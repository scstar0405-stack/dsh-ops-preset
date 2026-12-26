# 变更记录

## 0.2.0-alpha.4 — 2026-12-27

**版本切换：`0.2.0-alpha.3` → `0.2.0-alpha.4`；代码基线为提交 `6e5d458d23dc04f3d4cbe38addd6d2cd127b0e78`。** 本版汇总阶段 12 的动态实测、矩阵补齐与收口，保持 40 份技能（common 4 / win 23 / linux 13）、UI 包版本 `0.1.1-alpha.21` 与 `engines.dsh >=0.2.2-rc.5 <=0.3.0-rc.5` 不变。

- **阶段 12 动态验证**：Windows W-01–W-09、DEF-W04-01 复测、W-TRIAGE-01 / W-P1-01 / W-P1-02 只读分诊，以及 Ubuntu L-02–L-11 分批复测与补充验证均已完成首轮或受控演练并回填矩阵；全部测试矩阵均未达到全量 PASS。
- **独立矩阵与修复**：新增 `ops-linux-host-triage` / `ops-linux-quick-triage` 独立测试矩阵；完成 `ops-win-host-triage` D10、`ops-linux-host-triage` 4 项命令边界/脱敏缺口与 `ops-linux-quick-triage` T05/T06 的修复及本地/VM 回归；`ops-linux-package-manager` T05、`ops-linux-backup-recovery` T07 完成快照隔离受控演练（后者维持受限通过）。
- **已知 P1 / 模板债**：`ops-win-perf-triage` 轻量格式债务、`ops-win-scheduler` T11/T12 与 `ops-win-backup-recovery` T12 的完整变更/故障恢复演练仍待补；约 18/40 份早期技能存在统一 12 节/G0–G8/8 状态模板债，15/40 份技能无独立测试矩阵（模板/矩阵债，不构成覆盖结论）。
- **环境与覆盖边界**：DNF/RPM、ZYPP/RPM、RHEL/SUSE、真实非 systemd、ZFS/zpool、Windows 11、Windows Server 2022/2025、WSFC、Hyper-V、标准用户、Operational 事件、外部可读备份目标、真实备份恢复及删除/保留等场景仍未覆盖或因环境阻断。
- **自检**：`tools/ops-verify.ps1` **3007** 项通过，`npm run check`、`tools/verify.ps1 -Boot` 与 `git diff --check` 通过。测试矩阵历史版本头保持原样；`0.2.0-alpha.3` 及其既有标签保持不动。
- **发布后约定**：本版发布后，后续开发版本按 `0.2.0-alpha.5` 推进。

## 0.2.0-alpha.3 — 2026-12-25

**版本切换：`0.2.0-alpha.2` → `0.2.0-alpha.3`；代码基线为提交 `d20c718e85bd2900e0c80af5b4065753e1ef23fa`。** 本版汇总阶段 5–10（阶段 7 为只读评估并按方案 A 收口，不新增 Server 专项技能），保持 40 份技能（common 4 / win 23 / linux 13）、UI 包版本 `0.1.1-alpha.21` 与 `engines.dsh >=0.2.2-rc.5 <=0.3.0-rc.5` 不变。

- **Windows**：阶段 5–6 补 SMB 凭据冲突/多会话多身份只读线索（仅非秘密元数据）、`ops-win-scheduler` 本地账户/SID 与任务过滤事件、`ops-win-storage-manager` 事件端过滤/Storage Spaces/坏道 L0 证据、`ops-win-perf-triage` 物理盘延迟/IOPS/队列与进程 I/O 关联及风险对齐、`ops-win-sysdisk-clean`/`ops-win-fulldisk-clean` 有界扫描保护、`tools/win-provenance.ps1` 统一脱敏、`ops-win-newpc-check` 不回显恢复密钥、`ops-win-process-manager` 句柄/等待链盲区与交接；新增 perf 矩阵 T01–T12。
- **Linux 阶段 8（P0）**：`ops-linux-net-rescue` 补 timesyncd/chrony/ntpd 只读 NTP 证据与服务管理交接；`ops-linux-service-manager` 补 `Environment=` 脱敏、本地账户存在/锁定核对和非 systemd/发行版边界；`ops-linux-disk-clean` 统一扫描根上限为 6、补 logrotate 配置/timer/状态与发行版边界；矩阵扩至 T01–T13/T14。
- **Linux 阶段 9（P1）**：`ops-linux-package-manager` 增 DNF/RPM 与 ZYPP/RPM 只读分支（`--cacheonly` / `--no-refresh`，矩阵 T01–T14）；`ops-linux-security-audit` 补非 systemd 边界及 RHEL/SUSE 补丁明细交接；`ops-linux-host-triage` D13 改 `dnf --cacheonly`，D2/D14 增加可执行脱敏口径（密码状态只用 `passwd -S` 计数、不直接读取 `/etc/shadow`）；host/quick 入口补 P1 深挖路由。
- **Linux 阶段 10（P2）**：`ops-linux-storage-manager` 增 `zfs`/`zpool` 只读分支、非 systemd 边界与容器/备份交接；`ops-linux-container-triage` / `scheduler` / `backup-recovery` 补非 systemd 边界与 P2 交接；`ops-linux-quick-triage` / `disk-clean` 补容器/存储/调度/备份入口路由；相应矩阵扩为 T13/T14/T15（新增项为静态设计）。
- **阶段 7**：Windows Server 专项只读评估按方案 A 收口，保留现有入口、不新增/拆分技能；AD DS 认证/多 DC、IIS FREB、GPO 冲突/复制、DHCP IPv6 等缺口继续暂缓。
- **文档与自检**：README、HANDOFF、RECOVERY_CONTEXT 同步版本号、代码基线 `d20c718` 与发布边界；`tools/ops-verify.ps1` 保持 **2998** 项断言并通过；`npm run check`、`tools/verify.ps1 -Boot` 与 `git diff --check` 全部通过。
- **静态实现与本地验证为主**：阶段 5–10 新增或修改能力未执行新的隔离 VM 动态测试；DNF/RPM、ZYPP/RPM 分支、非 systemd 边界、ZFS/zpool 探针及对应 VM 场景尚待动态回归；既有动态记录保持原版本/原范围，不能据此宣称本版新项已动态通过。
- **已知遗留 P1 / 边界**：`ops-win-host-triage` D10 的 `Get-ScheduledTaskInfo` 仍缺 `-TaskPath`，计划任务 `Args` 未显式脱敏；`ops-win-perf-triage` 的轻量格式债务（G0–G8、8 状态、总预算）留待阶段 12/13；阶段 7 Server 专项暂缓缺口见上。测试矩阵中的历史版本头保留为证据基线，不纳入本次版本波。

## 0.2.0-alpha.2 — 2026-12-22

**版本切换：阶段 2 基线为 `0.2.0-alpha.1`，当前无 `v0.2.0-alpha.1` 发行版/Tag；阶段 3 起进入 `0.2.0-alpha.2`。`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0` 不变。**

- 阶段 4 新增 `OPSskill/win/ops-win-hyperv-triage/SKILL.md`（展示名 `Windows Server Hyper-V 排障.skill` / `WindowsHyperVTriage.skill`，slug `ops-win-hyperv-triage`）与 `docs/win-hyperv-triage-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— 面向 Windows Server 2022/2025 的 Hyper-V 宿主机与虚拟机、检查点/VHDX/AVHDX、虚拟交换机/网络、资源限额/Integration Services、Hyper-V 事件与 Worker 的 G0–G8 只读诊断（90 秒/60 探针、8 个统一状态、24 条常见误判、L0–L4、三道闸门、备份/回滚/复验）；必须区分 Server Core 与 Desktop Experience；Windows Server 2016/2019 与 Win10/11 客户端 Hyper-V 仅能力探测，VMware/VirtualBox、K8s/k3s/LXC 与客体操作系统整体深度排障不纳入首批；同步 40 份技能计数（common 4 / win 23 / linux 13；Windows 27 / Linux 17 / allskill 40）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **2766 项**全部通过，`tools/verify.ps1 -Boot` **4/4** 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 4 新增 `OPSskill/linux/ops-linux-backup-recovery/SKILL.md`（展示名 `Linux备份与恢复.skill` / `LinuxBackupRecovery.skill`，slug `ops-linux-backup-recovery`）与 `docs/linux-backup-recovery-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— 面向 Ubuntu 24.04.3 Server 的备份任务与调度、目标/容量/保留、LVM/btrfs/ZFS 快照、归档/仓库与增量链、恢复就绪性、故障证据的 G0–G8 只读取证（90 秒/60 探针、8 个统一状态、24 条常见误判、L0–L4、三道闸门、备份/回滚/复验）；严格保持只读取证边界，实际恢复、删除备份或快照、修改保留或加密策略属于高风险提案；RHEL/SUSE 仅能力探测；同步 39 份技能计数（common 4 / win 22 / linux 13；Windows 26 / Linux 17 / allskill 39）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` 2664 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 4 新增 `OPSskill/win/ops-win-cluster-triage/SKILL.md`（展示名 `Windows Server 故障转移群集排障.skill` / `WindowsFailoverClusterTriage.skill`，slug `ops-win-cluster-triage`）与 `docs/win-cluster-triage-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— 面向 Windows Server 2022/2025（Server Core 与 Desktop Experience 差异）的 WSFC 节点、Quorum/见证、群集网络、群集角色与资源、依赖/失败策略、群集共享卷、事件与日志的 G0–G8 只读诊断（90 秒/60 探针、8 个统一状态、24 条误判、L0–L4、三道闸门、备份/回滚/复验）；Hyper-V/SQL Server/Exchange 等应用级恢复不在首批范围；同步 38 份技能计数（common 4 / win 22 / linux 12；Windows 26 / Linux 16 / allskill 38）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **2565 项** 全部通过，`tools/verify.ps1 -Boot` **4/4** 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 4 新增 `OPSskill/linux/ops-linux-security-audit/SKILL.md`（展示名 `Linux安全审计.skill` / `LinuxSecurityAudit.skill`，slug `ops-linux-security-audit`）与 `docs/linux-security-audit-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— 面向 Ubuntu 24.04.3 Server 的账户/组/sudoers、SSH 有效配置与登录记录、监听端口与暴露面、防火墙后端与规则、SELinux/AppArmor 与内核安全参数、审计/日志可见性、包更新与待重启摘要的 G0–G8 只读安全审计（90 秒/60 探针、8 个统一状态、24 条误判、L0–L4、三道闸门、备份/回滚/复验）；保持只读边界，不自动封禁账户、不改 SSH/防火墙/MAC/内核、不升级或重启、不远程扫描、不输出口令哈希/私钥/令牌；RHEL/SUSE 仅能力探测；同步 37 份技能计数（common 4 / win 21 / linux 12；Windows 25 / Linux 16 / allskill 37）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **2453** 项全部通过，`tools/verify.ps1 -Boot` **4/4** 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 4 新增 `OPSskill/win/ops-win-backup-recovery/SKILL.md`（展示名 `Windows备份与恢复.skill` / `WindowsBackupRecovery.skill`，slug `ops-win-backup-recovery`）与 `docs/win-backup-recovery-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— 面向 Windows 10/11 与 Windows Server 2022/2025 的 VSS、备份作业、Windows Server Backup/`wbadmin`、系统还原、卷影副本、备份目标容量与恢复前核验的 G0–G8 只读取证（90 秒/60 探针、8 个统一状态、24 条误判、L0–L4、三道闸门、备份/回滚/复验）；排除第三方备份产品完整恢复、Exchange/SQL 应用恢复、云备份控制台、BitLocker 密钥找回、远程扫描与真实恢复执行；同步 36 份技能计数（common 4 / win 21 / linux 11；Windows 25 / Linux 15 / allskill 36）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **2358** 项全部通过，`tools/verify.ps1 -Boot` **4/4** 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 4 新增 `OPSskill/win/ops-win-server-triage/SKILL.md`（展示名 `Windows Server 专项排障.skill` / `WindowsServerTriage.skill`，slug `ops-win-server-triage`）与 `docs/win-server-triage-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— 面向 Windows Server 2022/2025 的 AD DS、DNS Server、DHCP、Group Policy、IIS、RDS 角色分支只读取证与变更门禁，区分 Server Core 与 Desktop Experience（G0–G8、90 秒/60 探针、8 个统一状态、24 条误判、L0–L4、三道闸门）；排除 Win10/11 桌面、K8s/k3s、Linux 容器、Exchange/SQL 与远程扫描；同步 35 份技能计数（common 4 / win 20 / linux 11；Windows 24 / Linux 15 / allskill 35）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **2260** 项全部通过，`tools/verify.ps1 -Boot` **4/4** 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 4 新增 `OPSskill/linux/ops-linux-container-triage/SKILL.md`（展示名 `Linux容器排障.skill` / `LinuxContainerTriage.skill`，slug `ops-linux-container-triage`）与 `docs/linux-container-triage-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— 面向 Ubuntu 24.04.3 Server（Docker/Podman 运行时、容器健康/重启、镜像/卷、网络/端口/DNS、日志与资源限额）的 G0–G8 只读取证（90 秒/60 探针、8 个统一状态、L0–L4、三道闸门、24 条误判）；RHEL/SUSE 仅能力探测，Kubernetes/k3s/LXC 不纳入首批；同步 34 份技能计数（common 4 / win 19 / linux 11；Windows 23 / Linux 15 / allskill 34）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **2159** 项全部通过，`tools/verify.ps1 -Boot` **4/4** 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 3 第 8 项新增 `OPSskill/linux/ops-linux-storage-manager/SKILL.md`（展示名 `Linux存储管理.skill` / `LinuxStorageManager.skill`，slug `ops-linux-storage-manager`）与 `docs/linux-storage-manager-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— 面向 Ubuntu 24.04.3 Server（块设备/分区、fstab/UUID/PARTUUID、LVM、mdraid、文件系统/挂载、swap、systemd mount/swap、SMART/NVMe、内核存储错误）的 G0–G8 只读取证（90 秒/60 探针、8 个统一状态、L0–L4、三道闸门、24 条误判）；RHEL/SUSE 仅能力探测；同步 33 份技能计数（common 4 / win 19 / linux 10；Windows 23 / Linux 14 / allskill 33）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **2052** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；同步接手文档中的当前断言数与菜单计数口径；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 3 第 7 项新增 `OPSskill/linux/ops-linux-scheduler/SKILL.md`（展示名 `Linux定时任务管家.skill` / `LinuxScheduler.skill`，slug `ops-linux-scheduler`）与 `docs/linux-scheduler-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— 面向 Ubuntu 24.04.3 Server（cron / anacron / at / systemd timer）的调度定义、触发语义、身份与环境、失败/漏跑、重复/并发、日志与交叉验证 G0–G8 只读取证（90 秒/60 探针、8 状态、L0–L4、三道闸门、24 条误判）；RHEL/SUSE 仅作为能力探测与后续适配；同步 32 份技能计数（common 4 / win 19 / linux 9；Windows 23 / Linux 13 / allskill 32）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **1930** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 3 第 6 项新增 `OPSskill/linux/ops-linux-package-manager/SKILL.md`（展示名 `Linux软件包管家.skill` / `LinuxPackageManager.skill`，slug `ops-linux-package-manager`）与 `docs/linux-package-manager-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— 面向 Ubuntu 24.04.3 Server（apt + dpkg）的包状态、源与密钥信任、锁与事务、半配置/包数据库、依赖、版本/架构/pin/hold、更新历史与内核/重启影响 G0–G8 只读取证（90 秒/60 探针、8 状态、L0–L4、三道闸门、24 条误判）；dnf/rpm 与 zypper/rpm 仅作为发行版适配与能力探测分支；同步 31 份技能计数（common 4 / win 19 / linux 8；Windows 23 / Linux 12 / allskill 31）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **1839** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 3 第 5 项新增 `OPSskill/linux/ops-linux-process-manager/SKILL.md`（展示名 `Linux进程管家.skill` / `LinuxProcessManager.skill`，slug `ops-linux-process-manager`）与 `docs/linux-process-manager-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— Linux 进程/线程生命周期、孤儿与僵尸识别、cgroup/systemd unit/容器/fd/socket 归属及信号控制门禁的只读取证（G0–G8、90 秒/60 探针、8 状态、L0–L4、三道闸门、24 条误判）；首批基线 Ubuntu 24.04.3 Server，其他发行版后续验证；同步 30 份技能计数（common 4 / win 19 / linux 7；Windows 23 / Linux 11 / allskill 30）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **1750** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 3 第 4 项新增 `OPSskill/linux/ops-linux-perf-triage/SKILL.md`（展示名 `Linux性能揪凶.skill` / `LinuxPerfTriage.skill`，slug `ops-linux-perf-triage`）与 `docs/linux-perf-triage-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— Linux 主机 CPU、内存/swap、I/O、负载与进程卡顿的只读取证与性能分级（G0–G8、90 秒/60 探针、8 状态、L0–L4、三道闸门、24 条误判）；首批基线 Ubuntu 24.04.3 Server，其他发行版后续验证；同步 29 份技能计数（common 4 / win 19 / linux 6；Windows 23 / Linux 10 / allskill 29）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **1654** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 3 第 3 项新增 `OPSskill/win/ops-win-storage-manager/SKILL.md`（展示名 `Windows存储管理.skill` / `WindowsStorageManager.skill`，slug `ops-win-storage-manager`）与 `docs/win-storage-manager-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— Windows 10/11 桌面本机磁盘、分区、卷、挂载、文件系统、SMART / Reliability、Storage Spaces 只读取证与变更门禁（G0–G8、90 秒/60 探针、8 状态、L0–L4、三道闸门、24 条误判）；Server 2022/2025 未覆盖，当前无 Windows 11 镜像；同步 28 份技能计数（common 4 / win 19 / linux 5；Windows 23 / Linux 9 / allskill 28）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **1556** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 3 第 2 项新增 `OPSskill/win/ops-win-scheduler/SKILL.md`（展示名 `Windows计划任务管家.skill` / `WindowsScheduler.skill`，slug `ops-win-scheduler`）与 `docs/win-scheduler-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）—— Windows 10/11 桌面本机任务计划程序只读诊断与控制门禁（G0–G8、90 秒/60 探针、8 状态、L0–L4、三道闸门、24 条误判）；Server 2022/2025 未覆盖，当前无 Windows 11 镜像；同步 27 份技能计数（common 4 / win 18 / linux 5；Windows 22 / Linux 9 / allskill 27）、菜单/展示名/slug/加载边界、分流、接手文档与自检断言；`tools/ops-verify.ps1` **1501** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；保持版本 `0.2.0-alpha.2`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 将 `package.json` 的 `version` 切换为 `0.2.0-alpha.2`；同步 `README.md`、`docs/HANDOFF.md`、`docs/RECOVERY_CONTEXT.md` 中的当前版本记录，并在 `tools/ops-verify.ps1` 增加 README 当前版本与 `package.json` 一致性的动态断言；本轮仅做版本切换，不创建或假设 `v0.2.0-alpha.1` 发行版/Tag，不改动既有技能、菜单、路由与 `engines.dsh`。
- 本地自检：`tools/ops-verify.ps1` **1446** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；`git diff --check` 与文本编码检查通过；详见本轮开发日志。

## 0.2.0-alpha.1 — 2026-12-20

**启动 0.2 阶段：新增 Linux 专属只读「网络急救」Skill（G0–G8），补齐 Ubuntu 24.04.3 Server 的网络分层取证、L0–L4 变更分级与带外 + 定时器 + 快照恢复方案；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0` 不变。**

- 阶段 3 第 1 项新增 `OPSskill/win/ops-win-process-manager/SKILL.md`（展示名 `Windows进程管家.skill` / `WindowsProcessManager.skill`，slug `ops-win-process-manager`）—— Windows 10/11 桌面本机进程诊断与控制门禁的 12 节技能（G0–G8，90 秒 / 顶层探针 ≤60，8 个统一状态，L0–L4 与三道闸门，24 条常见误判）；新增 `docs/win-process-manager-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）；Windows Server 2022/2025 未覆盖，当前无 Windows 11 镜像；同步 26 份技能计数（common 4 / win 17 / linux 5；Windows 21 / Linux 9 / allskill 26）、菜单/展示名/slug/加载边界/分流转发、接手文档与自检断言；`tools/ops-verify.ps1` **1445** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；保持版本 `0.2.0-alpha.1`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮静态实现与本地自检，不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 2 第 4 项新增 `OPSskill/win/ops-win-share-acl/SKILL.md`（展示名 `Windows共享与ACL.skill` / `WindowsShareAcl.skill`，slug `ops-win-share-acl`）—— Windows 10/11 桌面本机 SMB 共享、共享级权限、NTFS ACL/属主/继承、共享路径链与重解析点、本地身份/有效访问线索、SMB 安全配置、会话/打开文件摘要与异常共享面交叉验证的 L0 只读取证；12 节，G0–G8，90 秒 / 顶层探针 ≤60，8 个统一状态，L0–L4 与三道闸门，24 条常见误判；Windows Server 2022/2025 明确未覆盖，当前无 Windows 11 镜像。新增 `docs/win-share-acl-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）。`cordis.patch.yml`、`OPSskill/common/ops-bug-triage/SKILL.md`、`README.md`、`docs/HANDOFF.md`、`docs/RECOVERY_CONTEXT.md`、`tools/ops-verify.ps1` 同步 25 份技能计数（common 4 / win 16 / linux 5；Windows 20 / Linux 9 / allskill 25）、菜单/展示名/slug/加载边界/共享分流转发、文档与断言；`tools/ops-verify.ps1` **1390** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；`git diff --check` 与编码检查通过；保持 `package.json` 版本 `0.2.0-alpha.1`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 2 第 3 项新增 `OPSskill/win/ops-win-security-audit/SKILL.md`（展示名 `Windows安全审计.skill` / `WindowsSecurityAudit.skill`，slug `ops-win-security-audit`）—— Windows 10/11 桌面本机安全态势 L0 只读取证；12 节，G0–G8，90 秒 / 顶层探针 ≤60，8 个统一状态，L0–L4 与三道闸门，24 条常见误判；Windows Server 2022/2025 明确未覆盖，当前无 Windows 11 镜像。新增 `docs/win-security-audit-test-matrix.md`（T01–T12，静态阶段；动态测试未执行）。`cordis.patch.yml`、`OPSskill/common/ops-bug-triage/SKILL.md`、`README.md`、`docs/HANDOFF.md`、`docs/RECOVERY_CONTEXT.md`、`tools/ops-verify.ps1` 同步 24 份技能计数（common 4 / win 15 / linux 5；Windows 19 / Linux 9 / allskill 24）、菜单/展示名/slug/加载边界/安全审计分流、文档与断言；`tools/ops-verify.ps1` **1335** 项全部通过，`tools/verify.ps1 -Boot` 4/4 全部通过；保持 `package.json` 版本 `0.2.0-alpha.1`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文不变。本轮不启动测试 VM，未执行 `git commit` / `git push`。
- 阶段 2 第 2 项新增 `OPSskill/win/ops-win-update-rescue/SKILL.md`（展示名 `Windows更新急救.skill` / `WindowsUpdateRescue.skill`，slug `ops-win-update-rescue`）—— Windows 10/11 桌面 Windows Update 故障诊断与修复门禁；12 节结构，G0–G8，90 秒总预算、顶层探针 ≤60、不足 8 秒停止新组，8 个统一状态与汇总优先级，L0–L4 与三道闸门，L>0 高危确认，`%ProgramData%\ops-win-update-rescue\backups\<UTC>-<ID>\` 备份/回滚/复验，17 条常见误判；Windows Server 2022/2025 明确未覆盖。
- 新增 `docs/win-update-rescue-test-matrix.md` —— T01–T12 独立测试矩阵，覆盖 G0–G8、状态与汇总优先级、L0–L4 门禁、备份回滚复验及 `pre-win-update-rescue` 快照/清理要求；本轮静态建立，动态实测待确认后执行。
- `cordis.patch.yml` + `OPSskill/common/ops-bug-triage/SKILL.md` + `README.md` + `docs/HANDOFF.md` + `docs/RECOVERY_CONTEXT.md` + `tools/ops-verify.ps1` —— 技能总数 22 → 23（common 4 / win 14 / linux 5），Windows 视图 18、Linux 视图 9、allskill 23；补齐 `Windows更新急救.skill` / `WindowsUpdateRescue.skill` / `ops-win-update-rescue` 的菜单行、中英文展示名、slug 锚点、加载边界、Windows 更新异常分流与新矩阵/SKILL 断言；`tools/ops-verify.ps1` **1278** 项全部通过，`tools/verify.ps1 -Boot` 全部通过。保持 `package.json` 版本 `0.2.0-alpha.1`、`engines.dsh`、`tools/verify.ps1` 及其他现有技能正文不变；本轮仅静态实现与本地自检，不启动 VM、不执行 `git commit` / `git push`。
- 阶段 2 第 1 项新增 `OPSskill/win/ops-win-service-manager/SKILL.md`（展示名 `Windows服务管理.skill` / `WindowsServiceManager.skill`，slug `ops-win-service-manager`）—— Windows 服务/驱动/依赖/启动类型/恢复策略/服务账户/事件日志只读诊断，12 节结构，G0–G8 九组，90 秒总预算、顶层探针 ≤60、不足 8 秒停止新组，8 个统一状态，L0–L4 与三道闸门，高阶服务确认，敏感值 `<redacted>`，`%ProgramData%\ops-win-service-manager\backups\<UTC>-<ID>\` 备份/回滚/复验，27 条常见误判。
- 新增 `docs/win-service-manager-test-matrix.md` —— Windows 隔离 VM 的 T01–T12 计划与预置快照、残留清理要求；静态阶段只完成实现与本地自检，动态实测结果见本版 2026-12-21 回填条目（未全量 PASS）。
- `cordis.patch.yml` + `OPSskill/common/ops-bug-triage/SKILL.md` + `README.md` —— 技能总数 21 → 22（common 4 / win 13 / linux 5），Windows 视图 16 → 17、Linux 视图保持 9、allskill 21 → 22；补齐 `Windows服务管理.skill` / `WindowsServiceManager.skill` / `ops-win-service-manager` 的菜单行、中英文展示名、slug 锚点、加载边界与 Windows 服务故障分流。
- `tools/ops-verify.ps1` + `docs/HANDOFF.md` + `docs/RECOVERY_CONTEXT.md` —— 同步 22 份技能与 win 13 份的菜单映射、规格、目录计数、技能/矩阵内容断言和接手文档；`tools/ops-verify.ps1` 1228 项全部通过，`tools/verify.ps1 -Boot` 全部通过。保持 `package.json` 版本 `0.2.0-alpha.1`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与现有技能正文不变（仅 `ops-bug-triage` 按本轮要求补 Windows 服务分流）；本轮不启动 VM、不执行 `git commit` / `git push`。
- 新增 `OPSskill/linux/ops-linux-net-rescue/SKILL.md`（展示名 `Linux网络急救.skill` / `LinuxNetRescue.skill`，slug `ops-linux-net-rescue`）—— L0 只读诊断，12 节结构，G0–G8 九组探针（基线、链路与地址、路由、DNS、连通性分层、监听端口、防火墙后端、SSH/socket、复验），总预算 90 秒、60 条顶层探针及单命令/单组/报告截断上限；统一 8 个状态，避免把「没看到」写成「正常」。
- 新增 `docs/linux-net-rescue-test-matrix.md` —— Ubuntu 24.04.3 Server 隔离 VM 的 T01–T12 故障注入测试矩阵，覆盖 DNS、默认路由、策略路由、UFW/nft、SSH socket、权限、工具缺失、超时截断、IPv6/MTU 与管理面断连恢复。
- `cordis.patch.yml` + `README.md` + `OPSskill/common/ops-bug-triage/SKILL.md` —— 技能总数 18 → 19、Linux 技能 2 → 3（Linux 菜单 6 → 7，Windows 菜单仍 16，allskill 19）；补齐 `Linux网络急救.skill` / `LinuxNetRescue.skill` / `ops-linux-net-rescue` 的菜单行、中英文展示名、slug 锚点与加载边界；Bug 反馈分流表补入 Linux 断网路径。
- `package.json` + `tools/ops-verify.ps1` —— 版本切换到 `0.2.0-alpha.1`（`engines.dsh` 不变）；自检映射/规格/目录计数同步到 19 份（common 4 / win 12 / linux 3），新增新技能与测试矩阵的内容断言。
- `docs/HANDOFF.md` + `docs/RECOVERY_CONTEXT.md` —— 同步当前版本、技能数量、菜单视图和接手基线；历史条目保留。
- 本轮仅完成静态盘点、设计与仓库内实现，不启动 VM、不执行故障注入，不执行 `git push`；虚拟机实测待后续确认。
- 本版追加 `OPSskill/linux/ops-linux-service-manager/SKILL.md`（展示名 `Linux服务管理.skill` / `LinuxServiceManager.skill`）—— Linux 服务/unit/journal 只读诊断，12 节结构，G0–G8（unit 状态、依赖/排序、fragment/drop-in、运行用户/环境/限制、journal、启用/触发、启动耗时、manager/时钟），90 秒总预算、顶层探针 ≤60、8 个统一状态与 25 条常见误判；docs 测试矩阵 `docs/linux-service-manager-test-matrix.md` 规划 T01–T12，暂未执行动态实测。
- `cordis.patch.yml` + `OPSskill/common/ops-bug-triage/SKILL.md` + `README.md` —— 技能总数 19 → 20、Linux 技能 3 → 4（Linux 视图 7 → 8，Windows 视图仍 16，allskill 20）；补齐 `Linux服务管理.skill` / `LinuxServiceManager.skill` / `ops-linux-service-manager` 的菜单、展示名、slug 锚点与加载边界，Bug 反馈分流表补入 Linux 服务管理路径。
- `tools/ops-verify.ps1` + `docs/HANDOFF.md` + `docs/RECOVERY_CONTEXT.md` —— 同步 20 份技能与 linux 4 份的菜单映射、规格、目录计数、新技能/矩阵断言和接手文档；本轮保持 `package.json` 版本 `0.2.0-alpha.1` 与 `engines.dsh` 不变，不启动 VM、不改 `ops-linux-host-triage` 与网络急救正文。
- 本版追加 `OPSskill/linux/ops-linux-disk-clean/SKILL.md`（展示名 `Linux磁盘清理.skill` / `LinuxDiskClean.skill`，slug `ops-linux-disk-clean`）—— Linux 容量/inode/目录占用/已删除句柄/日志缓存/容器卷只读诊断，12 节结构，G0–G8（环境与工具、容量与挂载、目录占用、大文件、已删除句柄、日志缓存与包、容器与卷、文件系统/inode/配额/快照、复核），90 秒总预算、顶层探针 ≤60、禁用无界遍历、8 个统一状态、C0–C3/X 候选分级、L0–L4 变更分级、备份/回滚/复验、敏感字段脱敏与 27 条常见误判；新增测试矩阵 `docs/linux-disk-clean-test-matrix.md`（T01–T12，含 loop/专用挂载注入与 `pre-disk-clean` 快照恢复）。
- `cordis.patch.yml` + `OPSskill/common/ops-bug-triage/SKILL.md` + `README.md` —— 技能总数 20 → 21、Linux 技能 4 → 5（Linux 视图 8 → 9，Windows 视图仍 16，allskill 21）；补齐 `Linux磁盘清理.skill` / `LinuxDiskClean.skill` / `ops-linux-disk-clean` 的菜单行、中英文展示名、slug 锚点、加载边界与 Bug 反馈 Linux 磁盘分流。
- `tools/ops-verify.ps1` + `docs/HANDOFF.md` + `docs/RECOVERY_CONTEXT.md` —— 同步 21 份技能与 linux 5 份的菜单映射、规格、目录计数、新技能/矩阵断言和接手文档；本轮保持 `package.json` 版本 `0.2.0-alpha.1` 与 `engines.dsh`（`>=0.2.2-rc.5 <0.3.0`）不变，不启动 VM、不改现有 Linux 技能与 common 安全/报告/自检技能正文，不执行 `git commit` / `git push`。

- **阶段 1 收口（2026-12-20）**：`ops-linux-net-rescue`、`ops-linux-service-manager`、`ops-linux-disk-clean` 均已完成静态实现、Ubuntu 24.04.3 Server 隔离 VM 的 T01–T12 实测、定向复测与干净快照恢复；收口时 `tools/ops-verify.ps1` **1174 项全部通过**，`tools/verify.ps1 -Boot` 全部通过。宿主端 profile 的 `dsh-ops-preset` 安装副本同步到 21 份技能；测试脚本、证据与测试凭据未进入仓库。本轮收口同步阶段状态与文档，不改变技能判定口径。

- **阶段 2 第 1 项动态实测回填（2026-12-21）**：在 Windows 10 Enterprise LTSC 2019 隔离 VM 完成 `ops-win-service-manager` T01–T12 动态实测与矩阵回填；修复 G1 只读 `$pid`、G2 依赖图/环检测覆盖、G3 `qdescription`、G5/G7 有界事件与空结果处理、G6 `qtriggerinfo`、T08 FailureCommand 说明。**结果未全量 PASS**：T04 依赖环配置被 SCM 以 1059 驳回；T08 FailureCommand 的 `.cmd` 形式未产生 marker，改用可执行文件后成功，REBOOT 未触发；其余缺口见 `docs/win-service-manager-test-matrix.md` 第 8 节。已恢复 `pre-win-service-manager-20261220T1540Z` 快照；修复后 `tools/ops-verify.ps1` 1228 项与 `tools/verify.ps1 -Boot` 4/4 通过，`package.json` 版本保持 `0.2.0-alpha.1`、`engines.dsh` 不变；本轮不 push。

## 0.1.1-alpha.21 — 2026-12-17

**新增 Windows 专属只读「任务计划程序追源」Skill（T1–T5），并把 `win-provenance.ps1` 扩展到 `-Mode Task`：全量枚举（含 `\Microsoft\` 与禁用任务）、XML 触发器/动作还原、ComHandler 注册表解析、套壳剥离、目标去重验签与当前活跃进程/服务关联；只解释，不禁用、不删除、不修改任何计划任务。**

- 新增 `OPSskill/win/ops-win-task-provenance/SKILL.md`（展示名 `任务计划程序追源.skill` / `TaskProvenance.skill`，slug `ops-win-task-provenance`）—— L0 只读；按 T1–T5 分级：T1 Windows 核心系统任务折叠、T2 硬件驱动与安全底座维护任务（标明厂商）、T3 常用软件常规低频更新任务、T4 第三方高频唤醒 / 隐蔽后台拉起器（逐项给出归属软件、人话版触发条件、静默参数、当前是否已拉起进程/服务、人话版关闭指引）、T5 疑似僵尸残留 / 失效目标 / 高疑点未知任务（逐项完整 XML / 路径 / 签名证据链）；明确不禁用（Disable）、不删除（Unregister）、不修改任务，处置交 `ops-change-safety`。
- `tools/win-provenance.ps1` —— 新增 `-Mode Task`（`All | Process | Service | Task`）：全量遍历任务路径并提取 TaskPath / TaskName / State / Author / Description / Principal（运行账户、RunLevel）/ LastRunTime / LastTaskResult（十六进制翻译）/ NextRunTime；解析 BootTrigger、LogonTrigger（Delay）、SessionStateChangeTrigger（锁屏/解锁/远程连接）、IdleTrigger、TimeTrigger / CalendarTrigger（Repetition.Interval）、EventTrigger（日志与 EventID）；解析 ExecAction（Path / Arguments / WorkingDirectory）与 ComHandlerAction（ClassId → 注册表 InprocServer32 / LocalServer32）；剥离 cmd / powershell / rundll32 等套壳；对所有真实目标唯一路径去重验签、标记存在性（FileMissing 僵尸任务），并关联当前运行 PID / 服务与任务 State=Running；按 T1–T5 计数、按厂商/软件家族折叠，提取 `/silent`、`--background`、`--minimized`、`/b`、`-WindowStyle Hidden` 等静默参数。
- `tools/win-provenance-helper.cs` —— 新增 C# 侧计划任务 XML 解析器（`TaskXml.ParseTaskXmls`：命名空间无关的 DOM 解析，输出触发器/动作/目标路径/静默参数/隐藏窗口特征，ISO 8601 时长人话化）与 ComHandler ClassId 注册表解析（InprocServer32 / LocalServer32），仅读取，不引用 System.Management.Automation。
- `tools/win-provenance.ps1` —— 新增任务分级（T1–T5）与判定逻辑：按固定顺序（XML 解析失败/无动作 → T5；`\Microsoft\Windows\` → T1；异常特征 → T5；硬件/安全底座 → T2；第三方活跃唤醒 → T4；其余 → T3，含停用的唤醒型任务）；被停用任务归 T3 并在理由中注明触发暂不生效。
- `cordis.patch.yml` + `README.md` —— Windows 技能总数 11 → 12、总技能数 17 → 18，Windows 菜单 15 → 16；新增 `任务计划程序追源.skill` / `TaskProvenance.skill` / `ops-win-task-provenance` 表格行、中英展示名与 slug 锚点、加载边界（触发词、`-Mode Task`、T1–T5、不禁用/不删除/不修改、处置交 `ops-change-safety`），并把「两个溯源技能」更新为「三个溯源技能」。
- `tools/ops-verify.ps1` —— 菜单映射、平台计数、技能总数与 SKILL.md 数量同步到 18；新增 `ops-win-task-provenance` 技能规格（MinBytes 12000，21 个关键词）；采集器检查更新为四种模式、新增 T1/T5 与任务 XML/ComHandler 套壳拆解检查、C# 解析器检查。
- 实测基线（本机普通权限，Windows PowerShell 5.1，Task 模式）：全量 185 个任务（启用 159 / 禁用 26；`\Microsoft\Windows\` 原生 152 / 第三方及其它 33），T1–T5 = 152 / 7 / 11 / 12 / 3；内部采样 13.62 秒、脚本墙钟约 16.9 秒（含进程启动与报告落盘）；All 模式回归内部约 13.6–14.0 秒、墙钟 19.4 秒。发现 3 个 ASUS 僵尸任务（目标缺失、LastTaskResult 0x80070002）与 12 个 T4 高频/事件唤醒任务（Office 更新维护 6 个、QQBrowser、Chrome/Edge/Google 更新与体验助手、银联在线安全输入程序等）。

## 0.1.1-alpha.20 — 2026-12-17

**新增 Windows 专属只读「进程溯源」与「服务溯源」两个 Skill，配套去重验签、软件家族折叠与触发链反查的采集器；只解释来源与等级，不执行清理。**

- 新增 `OPSskill/win/ops-win-process-provenance/SKILL.md`（展示名 `进程溯源.skill`）—— L0 只读，按 L1–L5 分级；L1/L2/L3 折叠、L4/L5 逐家族或逐项给出归属、用途、拉起源与人话关闭指引；明确不杀进程、不关服务、不改自启，后续动作交 `ops-change-safety`。
- 新增 `OPSskill/win/ops-win-service-provenance/SKILL.md`（展示名 `服务溯源.skill`）—— 按 S1–S5 分级；汇总 ServiceName、状态、启动类型、二进制 / ServiceDll、签名厂商、依赖链、关联 PID 与触发源；S4/S5 逐项溯源并给管理指引。
- 新增 `tools/win-provenance.ps1` 与 `tools/win-provenance-helper.cs` —— 纯只读采集：唯一路径先去重再批量 Authenticode / 目录签名校验并缓存；本地完成微软原生组件标记、按软件/安装目录/进程家族折叠聚合与小摘要；拆解 `svchost`（`-k`/`-s`、ServiceDll）、`rundll32` 宿主 DLL、`dllhost` COM；扫描所有非 `\Microsoft\` 路径且启用的计划任务、服务、Run/RunOnce、启动文件夹，并给出孤儿进程同目录 / 时间窗线索；映射 PID 的 TCP/UDP 监听与外联。支持 All / Process / Service、Markdown / Json、`-Output`、`-RawOut`、`-Quiet`，普通权限可跑，管理员权限自动补充受保护细节。
- `cordis.patch.yml` + `README.md` —— Windows 技能总数 9 → 11、总技能数 15 → 17，Windows 菜单 13 → 15；新增 `进程溯源.skill` / `ProcessProvenance.skill` / `ops-win-process-provenance` 与 `服务溯源.skill` / `ServiceProvenance.skill` / `ops-win-service-provenance` 两行及加载边界；补齐菜单中的 Bug 反馈与工具自检行，统一计数与文档表。
- `tools/ops-verify.ps1` —— 技能规格、菜单映射、平台计数、技能总数与 SKILL.md 数量同步到 17；新增两项溯源技能内容检查与采集器存在性、模式、去重验签、svchost/触发源、耗时/盲区字段、只读写操作禁令检查。
- `OPSskill/common/ops-bug-triage/SKILL.md` 与 `OPSskill/common/ops-tool-selfcheck/SKILL.md` —— 给含 `: ` 的 YAML `description` 补上单引号，修复宿主 `dsh-skill-filesystem` 的 YAML 解析告警导致的技能被静默忽略；修正后宿主加载器实际识别全部 17 份技能（含新增 2 份）。
- 实测基线（本机普通权限，Windows PowerShell 5.1，All 模式、JSON）：244 个进程、786 个服务（459 个驱动服务 / 327 个非驱动服务）；去重后 775 条唯一签名路径，嵌入验签 184 条、目录签名回退 18 条、微软目录快速路径 564 条；采样 9.44–9.82 秒、脚本墙钟 13.0–13.5 秒（含报告落盘与进程启动）。仍未达到 2–5 秒目标，瓶颈集中在分级关联（约 3.76 秒）与签名阶段（约 1.44 秒），性能优化留待后续版本。

## 0.1.1-alpha.19 — 2026-12-16

**首次进入运维模式弹出内嵌四档单选的公告与免责声明；会话输入框底部新增沟通深度快捷胶囊；0.2.2-rc.5 与 0.3.0-rc2 统一复用 `conversation.input.left` 槽位。**

- `ui/lib/client.js` —— 首次进入运维模式且未确认公告时，用 `NoticeDialog`（portal）展示公告与免责声明并内嵌四档单选（未识/识途/驭术/通玄，默认未识）；点「确认并开始使用」一次性写入档位、中文标签、声明版本、确认时间与确认标记，确认标记最后写入。输入框底部在「工作区内修改/审批策略」与模型选择器之间显示「沟通深度：\<档位\>」胶囊，点击弹出四档菜单，快捷切换仅写当前档位与标签并立即持久化；非运维模式、非主视图自动隐藏，写入失败在胶囊旁给出提示。插件详情页卡片保留四档切换、重看声明与重置首次引导入口。
- `ui/lib/client.js` + `ui/package.json` —— 保留两版都支持的 `plugins.item` 设置卡槽位，只新增 `conversation.input.left` 会话级槽位；通过 `useProjection('agentPreset') === 'ops'` 与 `useSessionRetainInfo` 判定运维模式主视图，不依赖版本特有的工作区策略按钮文案。
- `lib/prefs.js` + `cordis.patch.yml` —— `ops-prefs` 通过 `systemPrompt.context` 动态注入当前 `communicationLevel` 对应的人设，快捷切换后的下一轮对话即按新档位响应；未配置或值不合法时仍兜底「未识」。
- `tools/check-ui-bundle.mjs` + `tools/plugin-selftest.mjs` —— 补齐首次公告四档单选与确认写入、快捷胶囊显示/隐藏/切换持久化、非运维与非主视图隐藏、动态提示词注入与兜底测试。`ops-verify.ps1`、`plugin-selftest.mjs`、`toolcheck-selftest.mjs` 通过；在 `0.2.2-rc.5` 与 `0.3.0-rc2` 隔离实例完成真实 GUI 验收（公告 → 四档确认 → 快捷切换 → 刷新/切模式持久化 → 隐藏与恢复）。

## 0.1.1-alpha.18 — 2026-12-15

**DSH 0.3.0-rc2 适配：工具自检读取 agent 作用域并自适应动态 `cua_run_code`；UI 去掉已废弃槽位与依赖；主包/UI 声明兼容范围，继续覆盖 0.2.2-rc.5。**

- `lib/toolcheck.js` —— 工具清单读取顺序改为 `getAll(scope)`（0.3.0-rc2）→ `definitions(scope)` / `schemas(scope)`（0.2.2-rc5）；执行时把 `exec.agent` 作为作用域传入，能看见 agent 级动态工具（开启 `ui-cua.enabled` 后的 `cua_run_code`）。压缩前后签名按 agent 对象用 `WeakMap` 隔离，避免多会话串线；无 scope 时保留进程级回退。
- `lib/toolcheck-core.js` + `settings/tool-selfcheck.json` —— 新增 `dynamic: true` 语义和 `cua` 可选条目：动态工具只在真实挂载时进入分母，未启用时不算缺口、不改变 0.2.2-rc.5 的 38 项固定契约；启用后角标变为 `39/39`，压缩复检能报出新增/减少动态工具，任务缺口有专门的桌面手动降级与 `ui-cua.enabled` 修复文案；菜单未挂载时显示「按需（当前未挂载）」。
- `ui/lib/client.js` + `ui/package.json` —— 移除对已不存在的 `settings.plugins.tab` 的注册，只保留两版都支持的 `plugins.item`；去掉无用的 `@deepseek-ai/dsh-client-ui-settings` 客户端注入依赖（旧注释保留在 CHANGELOG 历史，不再出现在运行代码里）。
- `package.json` + `ui/package.json` —— 增加 `engines.dsh = ">=0.2.2-rc.5 <0.3.0"`：`0.2.2-rc.5` 与 `0.3.0-rc.1/rc.2` 在宿主 `includePrerelease` 语义下均满足，正式 `0.3.0` 暂不声明（待正式版实测后再放宽；侧边栏原有 `>=0.2.2-rc.3 <0.3.0` 保持不变）。
- `tools/toolcheck-selftest.mjs` + `tools/check-ui-bundle.mjs` —— 新增 rc2 `getAll(scope)`、rc5 `definitions(scope)`、动态 CUA 开关/角标/压缩增减/多 agent 隔离/任务缺口降级/菜单状态测试；UI 测试断言只注册一个 `plugins.item`、绝不再注册废弃 tab，并覆盖空 props 回退。
- 兼容边界：以 `0.2.2-rc.5` 为下限、以 `0.3.0-rc.2` 为实测上限；正式 `0.3.0` 与更早的 `0.2.2-rc.*` 未纳入本次声明范围。完整退出并重启 DSH 后生效。

## 0.1.1-alpha.17 — 2026-12-14

**工具集自检：新会话起手先核对宿主真实工具集，首轮只体现「已核检」不刷缺口；上下文压缩后复检并明说「已重新核对当前工具集」；菜单与 `toolcheck` 可主动出全表；只有任务真要用到某工具却不在时才提醒，并强制走「降级继续 / 说明卡点」两条分支。**

- 新增 `settings/tool-selfcheck.json` —— 工具契约单一数据源：12 个分类（每组带 `degrade` 改用什么 / `fix` 怎么补）+ 39 个工具（`name` / `label` / `category` / `level` = `required`｜`optional` / `platform` = `any`｜`win32`｜`posix`）+ `excluded` 两条（`apply_patch`、`interrupt_agent`：预设有意关闭，**不算缺口**）。平台过滤后 Windows / Linux 各 38 项（对侧 shell 不参与核对）。
- 新增 `lib/toolcheck-core.js` —— 纯判定层（零 import）：`planExpectations` / `compareToolset` / `signatureOf` / `badgeText` / `noticeText` / `menuText`；三态 `verdict`（`ok` 齐全 / `degraded` 缺可选、给替代 / `blocked` 缺必用或 `need` 不在）；复检与任务缺口两种口径的句子都在这里，避免话术漂移。
- 新增 `lib/toolcheck.js` —— 宿主入口（patch 条目 `ops-toolcheck`，`inject: ['tools']`）：只读 `ctx.tools.schemas()`（退 `definitions()`）与契约文件，注册只读工具 `ops_tool_snapshot`（`reason` 六枚举 + `need` 点名）；拿不到注册表时抛可读原因（「拿不到真实工具清单」/「无法核对当前工具集」），**不静默返回空清单**。刻意不写 `Config`、不碰 `configEditor`：核对是只读动作，进程内模块级变量足够记「上次快照」。
- `cordis.patch.yml` —— `persona.prefix` 新增「工具集核对契约（OPS-TOOLCHECK）」六条：起手核对（含首句是菜单/换档也要先核）、首轮克制（无任务目标只并角标、不列可选缺口）、防压缩复检（明写「已重新核对当前工具集」）、缺口两分支（降级继续 / 反馈卡点）、`available` 与 `excluded` 口径、菜单触发；菜单表新增第 15 行 `工具自检.skill` / `ToolCheck.skill` / `ops-tool-selfcheck`（common，L0 只读免授权），中英展示名清单、slug 锚点清单、手动呼出（`toolcheck`）、加载边界同步；技能口径 14 → **15 份**（`common` 3 → 4，Windows 视图 12 → 13，Linux 视图 4+2=6），`allskill` 15 份。三道闸门与 L0–L4 红线原文未动。
- 新增 `OPSskill/common/ops-tool-selfcheck/SKILL.md`（`工具自检.skill`）：L0 只读；三步流水线（取快照 → 对照 → 三态结论）+ 首轮克制 / 复检显式 / 菜单全表三种文案口径 + 缺口两分支模板 + 契约维护方法（含抓真实工具名的只读办法）。
- 新增 `docs/tool-selfcheck.md` —— 机制说明：契约字段、判定函数、六个 `reason`、四时机表、两条分支、加工具流程。
- 新增 `tools/toolcheck-selftest.mjs` —— 运行时守卫 47 项：临时布局加载 `lib/toolcheck.js`，断言常量、契约结构、平台过滤、全齐 / 缺必用 / 缺可选 / `need` 命中 / 菜单表 / 错误可读性，还有 patch 里 `ops-toolcheck` 的 `disabled` 守卫（未安装跳过、安装后生效且解析到本仓库）。
- `tools/verify.ps1` —— 第 2 步标题改为「`lib/prefs.js` 与 `lib/toolcheck.js` 各真跑一遍」，新增 `toolcheck-selftest.mjs` 调用与 PASS/FAIL；第 3 步 `--dump-config` 增两条断言（`- id: ops-toolcheck` 与 `dsh-ops-preset/lib/toolcheck.js`）。
- `tools/ops-verify.ps1` —— 新增第 8.9 分区「工具集核对契约」约 30 项：JSON ↔ `toolcheck-core.js` ↔ `toolcheck.js` ↔ patch（persona 六条 + 菜单行 + `id: ops-toolcheck`）↔ SKILL.md ↔ docs 五处对账；技能表新增 `ops-tool-selfcheck` 条目（21 个 needle + 字数下限 4000）；技能总数与 `common` 目录数改 15 / 4，菜单 needle 的 `（12 份）`→`（13 份）`、`输出全部 14 份`→`15 份`；本机路径守卫列表补入工具自检五份文件。断言总数 775。
- 自检：`tools/ops-verify.ps1` 775 项全 PASS；`tools/toolcheck-selftest.mjs` 47 项全 PASS；`tools/plugin-selftest.mjs` 49 项全 PASS（无回归）；`tools/verify.ps1 -Boot` 三段全 PASS。
- 升级后仍需**完全退出并重启 DSH**（人设、patch 与新增插件行由宿主启动时读入）。

## 0.1.1-alpha.16 — 2026-12-14

**定位收口：预设卡片简介压到 59 字并写明「小白到专家」；新会话首条回复加一次性状态角标；「模式说明 / 如何使用」按宿主实测结论如实记档（当前 schema 没有这个挂载点，不编字段）。**

- 卡片简介（`cordis.patch.yml` → `preset-ops.config.description`）从原来的通用描述改成 59 字的全人群版本：

  `面向小白到专家的 Windows / Linux 系统排障预设：大白话提问、四档沟通深度，先只读后动手、变更前先确认。`

  改的是定位表达，不是能力：四档定义、L0–L4 分级、三道闸门原文一字未动。压到 60 字内是因为设置页卡片按单/双行截断（`dsh-client-ui-agent-preset/src/client/AgentPresetSection.tsx:138` 的 `CardDescription`，宽度 360），超长只会被截掉尾巴，用户反而看不到「四档」和「先只读后动手」这两个关键差异点。
- **「模式说明 / 如何使用」：当前宿主不提供挂载点**。实测链路：
  - 设置页里这两个按钮只在 `presetGuide(row.id, builtIn ? 'system' : 'user')` 返回非空时渲染（`AgentPresetSection.tsx:115`、`:142-147`）。
  - `presetGuide` 只对 `standard` / `ptc` / `minimal` / `cordis` 四个**内置** id 有硬编码文案，且 `trust === 'system'` 才查表（`PresetGuideDialog.tsx:19-23`、`:32-33`），用户/自定义预设一律 `undefined`。
  - 预设定义类型 `PresetDefinition`（`dsh-agent-preset-registry/src/definition.ts`）只有 `id` / `name` / `description` / `order` / `plugins`，`@deepseek-ai/dsh-agent-preset` 的 `static Config` 同构，没有任何 guide / usage / modeDescription 字段。

  结论：不编造无效字段（写了也不会被渲染），改为在文档承载「模式说明 / 如何使用」——README 新增「定位」与「关于模式说明 / 如何使用」两节，逐条写下上面的源码依据；卡片只保留一行简介。
- **新会话首条回复状态角标**：`persona.prefix` 新增一节，规定每个新会话的第一条回复在正文第一行输出一次性 `〔档位 · 安全档 · 状态〕`，示例 `〔未识 · L0 只读 · 三道闸门生效〕`、`〔驭术 · L2 已授权 · 三道闸门生效〕`。三段口径：档位段写本条实际生效档位的中文名（不写枚举值）；安全档段写会话已拿到的最高授权级别（没授权就写 `L0 只读`，不许先写后要）；状态段写闸门状态或真实拦截事实（不写「一切正常」）。**角标是状态提示**：不替代变更单、不替代当次危险操作确认，也不因为角标里写过 `L2 已授权` 就跳过这一轮确认——角标不得被读成授权。
- `package.json`：`description` 同步改成全人群版本（明确「面向小白到专家的 Windows / Linux 系统排障 Agent 预设」「大白话提问 + 四档沟通深度」「先只读后动手、变更带确认护栏」）。
- `README.md`：新增「定位：给所有人用的 Windows / Linux 系统排障预设」整节——四档人群对照表（不懂电脑 → 未识 / 懂一点 → 识途 / 会读命令日志 → 驭术 / 资深 → 通玄）、同一问题下小白与专家的两种回答示例、L0–L4 护栏与首条状态角标说明、脱敏 Bug 反馈路径、卡片简介原文与 59 字说明；目录表补 `docs/first-run.md`，`cordis.patch.yml` 行说明补上简介与角标；版本号规范与「版本」小节升到 `0.1.1-alpha.16`。
- `docs/comm-depth.md`：新增「首条回复的状态角标」契约节（三段取值表 + 格式 + 不得当授权的边界 + 人设落地位置），后续小节顺延为 3.5。
- `docs/first-run.md`：新增第 6 节，说明角标与声明弹窗互不替代——弹窗决定「档位与免责确认」，角标只把当前档位与授权级别摆到第一行。
- `tools/ops-verify.ps1`：新增「8.8 卡片简介与首条状态角标」分区（8 项）——简介存在且 ≤ 85 字、含小白/专家/Windows/Linux/预设/四档/只读/确认八个关键词、人设含角标格式与示例与三段口径、角标声明不替代变更单与当次确认、`docs/comm-depth.md` 覆盖角标契约、README 覆盖定位与简介原文、README 记明宿主 schema 限制。断言总数 708 → **716**。
- 自检：`ops-verify.ps1` 716 项全 PASS，`verify.ps1 -Boot` 全通过。
- 升级后仍需**完全退出并重启 DSH**（人设与 patch 由宿主启动时读入）。

## 0.1.1-alpha.15 — 2026-12-11

**设置卡重做：「重看使用与免责声明」从「静默写一个布尔值」改成就地展开声明正文；整个卡片按 DSH 主题 token 重新排版。**

- 交互根因（alpha.14 遗留）：\重看使用与免责声明\ 原来只把 \hasAcceptedFirstRunNotice\ 写回 \alse\，卡片上**没有任何地方显示这个状态**——写入其实成功了，但界面没有任何变化，看起来就是「点了没反应」。而「重看」的字面预期是**看到声明内容**，不是改一个隐藏开关。
- 现在拆成三个明确动作：
  - **查看使用与免责声明**：纯本地展开/收起，就地渲染标题、副标题、四条必读声明、Bug 反馈渠道与底部确认按钮；不读写任何设置，点开就能看。
  - **重置首次引导**：写 \hasAcceptedFirstRunNotice=false\ + \disclaimerAcceptedVersion=0\，成功后卡片状态标记立刻变「首次声明：未确认（下次新会话会弹窗）」，并给一行绿色回执。
  - **恢复默认档位**：写回「未识」。
- 每次写入都有可见回执：成功显示「已切换为「驭术」，新会话开始生效。」，失败显示宿主拒绝的原因；写入期间按钮置灰防连点。
- 状态条：\当前：识途\ + \首次声明：已确认（v1）/ 未确认\，声明版本落后时额外提示 \声明有更新，建议重看\。
- 视觉：全部换成 DSH 主题 token（\--dsw-alias-label-*\ / \order-l2\ / \g-layer-2\ / \rand-primary\ / \interactive-bg-hover\ / \state-success-primary\ / \state-warn-label\ / \label-error\），跟随明暗主题，不再硬编码颜色；档位卡有 hover、当前档有选中环与「当前」角标，按钮为 ghost 样式。
- \	ools/check-ui-bundle.mjs\ 升级为**接线级**检查：迷你渲染器展开组件树，断言四张档位单选卡与三个动作按钮存在，并真的去点——点「重置首次引导」必须写出 \hasAcceptedFirstRunNotice=false\ 与 \disclaimerAcceptedVersion=0\，点档位卡必须写出 \communicationLevel\，点「查看使用与免责声明」必须触发状态变化；同时逐条比对 \settings/first-run.json\ 的声明文案，防止内嵌副本漂移。
- 自检：\ops-verify.ps1\ 708 项全 PASS，\erify.ps1 -Boot\ 全部通过。
- 升级后仍需**完全退出并重启 DSH**。

## 0.1.1-alpha.14 — 2026-12-11

**修复：卡片注册在「插件」页里，但用户找的是「设置 → 内置插件」，那页只有一个内置分页，所以看起来仍然「没有卡片」。**

- 根因：DSH rc.5 的设置页把插件视图做成 `settings.plugins.tab` 分页列表（`dsh-client-ui-settings-plugins` 注册 `settings.section#plugins`，`children: { "settings.plugins.tab": { kind: "list", scope: "root" } }`，渲染时 `renderSlot("settings.plugins.tab", {}, { only: row.id })`）。内置只有 `settings-plugin-inventory` 注册的 `all` 一页，它列的是行状态，不认 `plugins.item` 卡片——所以只注册 `plugins.item` 时，设置页里永远看不到四档。
- 修法：`ui/lib/client.js` 同时注册两个槽位——`plugins.item#ops-preset-depth`（插件页卡片，order 40）与 `settings.plugins.tab#ops-preset`（设置页分页，order 20），都挂在 `whileServed(['ops-prefs'])` 就绪后。分页里点进去就是同一张四档卡（点选即写入、重看声明、恢复默认）。
- 兼容：槽位渲染不保证把 `inject()` 的返回值当 props 传下来（`plugins.item` 的 summary 视图与分页面板传的都是空 props），所以模块内保留 `activeScope` 引用，`Card` 用 `props.scope ?? activeScope` 取控制器；空 props 下不再抛错。
- `tools/check-ui-bundle.mjs`：断言从「只认 `plugins.item`」改成「两个槽位都在、id 与标题正确、`inject()` 都交出同一个控制器、`captures.length === 2`、分页组件在空 props 下不抛错」。
- `README.md`：入口说明改为「设置 → 内置插件 → 沟通深度分页」，并注明同一张卡也挂在插件页的 `plugins.item` 上。
- 自检：`ops-verify.ps1` 707 项全 PASS，`verify.ps1 -Boot` 全通过（含新的 bundle 契约检查）。
- 升级后仍需**完全退出并重启 DSH**（客户端 bundle 由宿主进程按启动时的文件内容分发，刷新页面不够）。

## 0.1.1-alpha.13 — 2026-12-11

**修复：插件设置页里根本没有四档选项（`ops-prefs` 有值但没人渲染）。**

- 根因：之前假设「宿主会按 `Config` 的 volatile 字段自动生成表单」，实测不成立。DSH 的插件设置页没有任何通用表单渲染器——`dsh-client-ui-settings-plugin-inventory`（插件卡片树）与 `dsh-client-ui-plugin-manager` 都不读 `configForms`/`settings.describe()`，`describe()` 里的 `autoGenerate` 标志只存在于服务端与类型层，**没有任何客户端 UI 消费它**。所有能改配置的插件（agent-loop、web-search、subagent…）都是自带 `dsh.client` bundle、把卡片注册到 `plugins.item` 槽位。所以 `ops-prefs` 活得好好的，只是页面上没有画出来的组件。
- 新增独立客户端包 `dsh-ops-preset-ui`（`ui/`）：`ui/lib/client.js` 是浏览器 bundle（`window.__ModuleLoader__.load`），`exports.inject = ['slots', 'configForms']`，按官方契约取控制器并用 `ConfigFormController` 的公开写入落值——`ctx.configForms.get('ops-prefs')` 拿控制器、`ctx.configForms.whileServed(['ops-prefs'], …)` 等设置真就绪再注册卡片、`scope.set(field, value)`（内部就是 `mutate([{op:'set'}])`）写四条 volatile 字段；配 `plugins.item` 槽位、`label: () => '沟通深度（运维模式预设）'`、`inject: () => ({ scope })`，卡片四档一键切换（当前档/默认推荐标记）、「重看使用与免责声明」、「恢复默认档位」，并明示只影响表达深度与澄清方式、不削弱任何安全闸门。四档文案与 `settings/comm-depth.json` 逐字同源（自检逐条比对 id / 中文名 / UI 简介）。
- `ui/lib/index.js`：宿主侧空壳插件（`apply()` 什么都不做），唯一作用是让 Loader 里有这一条条目——客户端模块只从 Loader 条目发现，扫到 `dsh.client` 才会把 `exports['./client']` 发到浏览器。
- 为什么单独成包：`dsh-ops-preset` 的 `package.json` 必须保持**无 `exports` 字段**（bundle 契约 + 自检断言），而客户端 bundle 的发现依赖 `exports['./client']`，两者不能共存；于是 UI 独立成包，宿主侧不引用它的代码。
- `cordis.patch.yml`：新增 `insert: - id: ops-preset-ui` / `name: dsh-ops-preset-ui`，带 `createRequire(baseUrl).resolve('dsh-ops-preset-ui/package.json')` 的 `disabled` 守卫（副本没装时整行跳过，不让一张设置卡阻塞启动）；`ops-prefs` 上方那段「会自动生成表单」的注释同步纠正。
- `tools/install-preset.ps1`：指纹目录加 `ui`（改卡片就触发刷新）；新增 1.6 步把 `ui\` 覆盖复制成 profile 的 `node_modules\dsh-ops-preset-ui`（pnpm `--force` 重铺会把它当多余目录清掉，所以放在刷新之后）。
- `tools/check-ui-bundle.mjs`（新增）：在 Node 里用最小假宿主执行 `ui/lib/client.js`，验证模块 id、`apply`/`inject`、`plugins.item` 注册、`inject()` 交出的控制器、`summary` 文案；`tools/verify.ps1` 第 2 步会调用它，契约错了先在这里炸，而不是等浏览器白屏。`tools/verify.ps1` 第 4 步的冷启动也会把 `ui\` 复制成临时 profile 的 `dsh-ops-preset-ui`，让那一行真正激活。
- `tools/ops-verify.ps1`：新增**第 8.7 分区「插件设置卡」**（35 项）——三个文件在位、`exports['./client']`、`dsh.client.platform`、`__ModuleLoader__.load`、`plugins.item`、`whileServed`、`configForms.get(PREFS_ENTRY)`、`scope.set('communicationLevel', …)`、首次声明四字段同步写入、prefs 行 id 与默认档对齐、四档 id/中文名/UI 简介与 `comm-depth.json` 逐字一致、「不削弱任何安全闸门」、patch 条目与守卫、安装脚本复制与指纹、`package.json` 的 `files` 含 `ui`、README 不再宣称「不需要额外客户端组件」。663 → **707** 项。
- `package.json` / `ui/package.json`：版本 `0.1.1-alpha.13`；根包仍 `private`、仍**无 `exports` 字段**。
- `README.md`：设置章节改成「卡片是唯一入口」并写明实测结论；目录表补 `ui/`，patch 行说明改成两条 `insert`。
- 未改动红线：`L0`–`L4` 定级、三道闸门、只读优先原文未动；卡片只读写沟通深度与首次声明标记，不碰任何命令执行路径；未触碰宿主核心源码、侧边栏胶囊仓库与本机备份目录。

## 0.1.1-alpha.12 — 2026-12-11

**修复：插件页把 `ops-prefs` 显示为「子插件异常」。**

- 根因：`lib/prefs.js` 在 `apply()` 里访问 `ctx.tools` 却没声明 `inject`。本版 cordis 对未注入的服务抛 `cannot get property "tools" without inject`，整行 fiber 变 failed，插件页就把这条设置行标成异常。
- 修法：`export const inject = ['tools']`。`configEditor` 不写进 inject —— 本版 cordis 的 inject 只有「必需」语义（对象形式会被当成服务名），写进去会让没装配置编辑器的 profile 卡在 pending，因此继续用 `ctx.get('configEditor')` 免注入读取。
- 补上漏检：`tools/verify.ps1 -Boot` 过去只叠加 `--patch`、profile 里没有 bundle 副本，设置行的 `disabled` 守卫直接把它跳过，冷启动等于没测到 `prefs.js`；现在先把 bundle 铺进临时 profile 再起服务，stderr 必须为空。
- `tools/ops-verify.ps1` 新增三条检查：inject 必须是数组且含 `tools`、不得出现 `required/optional` 对象形式、除 `ctx.tools`/`ctx.get` 外不得访问其它受保护服务。自检 666 项全部通过。

## 0.1.1-alpha.11 — 2026-12-11

**只读诊断与脱敏 Bug 反馈（阶段三）。** 新增 `ops-bug-triage` 技能与配套脱敏器：用户说「插件报错了 / 运维模式用不了 / 排查并导出 Bug 反馈」时，先做一次 **L0 严格只读**环境快照，再按 A–J 分流把「本机环境问题」与「预设自身 Bug」分开——本机问题只给当前档位下的修复指引、不导出报告，确属预设缺陷才生成一份自动脱敏、可直接粘贴发邮件的标准化报告。技能自己从不执行修复。本轮只动 `<repo>` 内文件，未 push、未发 Release。

- `OPSskill/common/ops-bug-triage/SKILL.md`（新增，16 KB）：五段结构——**0 边界**（L0 严格只读、写盘唯一出口是 `reports/bug_report-<TAG>-<YYYY-MM-DD>.md`、「本技能自己从不执行修复」、脱敏是底线）→ **1 触发与路由**（含与 `变更护栏` / `事件报告` / 网络与卡顿技能的分界表）→ **2 三步流水线**（① 8 项只读快照：版本号、包名与安装位置、当前沟通深度档位、运行形态标准版 vs `dsh-move` 便携版、OS、核心配置完整性含「`package.json` 误加 `exports` 即 Bug」、自检摘要、宿主报错原文；② A–J 分流：A 没装/装错位、B 前置依赖缺失、C 目录权限、D JSON/YAML 语法损坏、E 环境变量缺失、F 老版本残留 ⇒ 本机环境，只给指引、**到此结束不导出报告**；G 宿主版本漂移、H 预设规则冲突、I 代码缺陷、J 未知 ⇒ 预设 Bug；③ 10 条脱敏规则 + 五段报告：收件人 `xlixseek@gmail.com`、建议标题 `[DSH-OPS Bug] <简短异常摘要> (v<版本号> / <当前档位>)`、现象描述 / 触发操作 / 初步定位结果 / 脱敏环境快照 / 复现步骤）→ **3 四档适配**（未识先一句「正在帮你安全检查原因，不会改动你电脑上的任何文件」并给 2~4 个大白话选择题；驭术/通玄 跳过客套直给结论与结构化报告；四档都必须脱敏）→ **4 脱敏前后对照**与**5 常见误判**。
- `tools/redact-diag.ps1`（新增，UTF-8 with BOM）：诊断脱敏器，参数 `-InFile` / `-OutFile` / `-Tag WIN|LINUX` / `-Template` / `-SelfTest`。规则按「长到短」一次过替换：计算机名 `<HOST>` → 认证头 → Windows/Unix 家目录 `<HOME>` → UNC 与绝对路径 `<PATH>` → 用户名 `<USER>` → 邮箱 `<EMAIL>` → 私网 IP `<PRIVATE_IP>` → 公网 IPv4 `<IP>` → IPv6 → 域名 `<DOMAIN>`（负向前瞻排除 `js/md/json/yaml/log/ps1/py/exe/dll` 等后缀，避免把 `prefs.js` 当主机名）→ Token 前缀（`sk-` / `ghp_` / `xox` / `AKIA`）`<TOKEN>` → 密钥字段 `<REDACTED>` → 账号字段 `<ACCOUNT>` → 会话标识 `<SESSION>`；作者邮箱经哨兵替换保护后还原，不会被自己的邮箱规则吃掉。输入=输出直接拒绝覆盖，默认落到 `reports\bug_report-<TAG>-<yyyy-MM-dd>.md`。`-SelfTest` 21 项全 PASS。
- `cordis.patch.yml`：菜单表新增 `Bug反馈.skill` / `BugReport.skill` / `ops-bug-triage` 行，中文与英文展示名清单、slug 锚点清单同步补齐；技能口径从 13 份改为 **14 份**（`common` 3 + `win` 9 + `linux` 2，Windows 视图 12 份、Linux 视图 5 份）；「加载边界」段新增 `ops-bug-triage` 条目——只在「预设本身坏」时加载，加载即授权 L0 三步流水线，判定为本机问题只给指引、不代做修复也不导出报告，导出前必须过 `tools/redact-diag.ps1`，写盘只有报告这一个出口。
- `tools/verify.ps1`：步骤 2/4 追加 `tools/redact-diag.ps1 -SelfTest`（21 项），与插件设置行自检并列，脱敏规则回归失败会直接挡住发布。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：`skillSpec` 新增 `ops-bug-triage`（`common`，字数下限 11000 字节，40+ 关键 needle：L0 严格只读 / 三步流水线 / 只读环境快照 / 根因初筛 / 本机环境 vs 预设自身 Bug / 强制脱敏 / 各占位符 / 收件人与标题前缀 / 五个 `##` 段标题 / 报告路径 / 脱敏脚本用法 / 四档话术 / 三道闸门 / `dsh-move` / `disabled` 守卫 / 选择题）；平台期望值 `common = 3`、技能总数 14；新增**第 8.6 分区「只读诊断与脱敏 Bug 反馈」**（23 项）——脚本存在、`-SelfTest`、拒绝覆盖输入、作者邮箱哨兵、`[DSH-OPS Bug]` 标题、`reports/bug_report-*` 输出、11 个占位符、域名规则排除文件名后缀、只读立场（无 `Set-Content`/`Out-File`、删除只作用自检临时文件、无 `Restart-Service`/`Stop-Service`/`sc.exe`）、技能四大立场断言。603 → **663** 项。
- `package.json`：版本 `0.1.1-alpha.11`。仍 `private: true`、仍**无 `exports` 字段**。
- `README.md` / `docs/HANDOFF.md`：技能表（四张）补 Bug 反馈行、技能计数改 14、`tools/redact-diag.ps1` 进目录表与自检说明、版本与断言数同步。
- 未改动红线：`L0`–`L4` 定级、三道闸门、只读优先原文未动；诊断技能全程只读，写盘只有报告这一个出口；未触碰宿主核心源码、侧边栏胶囊仓库与本机备份目录。

## 0.1.1-alpha.10 — 2026-12-11

**首次加载声明弹窗 + 插件设置持久化（阶段二）。** 四档沟通深度从「人设里的一段话」变成「装得下、记得住、换得回」的插件设置：新装第一次开会话弹一次声明卡（四档单选 + 四条免责 + 反馈渠道 + 确认按钮），确认后写入 profile 设置，之后新会话不再打扰；同一台电脑换人或想重看声明时，走设置页的「查看使用与免责声明 / 重置首次引导」。本轮只动 `<repo>` 内文件，未 push、未发 Release。

- `lib/prefs.js`（新增）：插件设置行实现（profile patch 条目 `id: ops-prefs`）。`Config` 暴露五个 volatile 字段——`communicationLevel`（四档枚举，默认 `level_1_weishi`）、`hasAcceptedFirstRunNotice`、`disclaimerAcceptedVersion`、`acceptedLevelLabel`、`acceptedAt`；注册四件工具 `ops_prefs_status` / `ops_first_run_notice` / `ops_prefs_accept` / `ops_prefs_reset`。写入统一走 `ctx.get('configEditor').edit(ctx.fiber.entry, ...)`（落 profile patch，不自己读写磁盘配置、不写死本机路径），写入串行化，连点两下不会互相覆盖；缺 `configEditor` 或该行不是可写配置条目时抛出可读原因，不静默失败。声明卡文案全部来自包内 `settings/*.json`，代码里只留最小兜底。
- `settings/first-run.json`（新增）：声明卡文案契约——`title` / `subtitle` / 三区块（`depth` / `disclaimer` / `feedback`）/ 四条免责（`ai-review` / `privacy` / `as-is` / `multi-user`）/ `footer`（提示语 + `确认并开始使用`）/ `disclaimerVersion: 1` / `persistence`（`rowId`、五个字段、`showOnce`、设置页重置入口）。`levelsSource: comm-depth.json#tiers` 明确「四档名称与 UI 简介只有一份原文」，弹窗与阶段一逐字同源。
- `docs/first-run.md`（新增）：首次引导说明——触发与免打扰规则（未确认或已确认版本低于当前版本才弹、确认后不再弹）、声明卡逐字文案、三个设置键与四件工具的读写契约、设置页重置入口的两种模式（`notice_only` 保档 / `full` 回默认）、以及「档位只改表达、不动闸门」的边界说明。
- `cordis.patch.yml`：`persona.prefix` 追加「首次引导与设置落地」六条——新会话先 `ops_prefs_status`；未确认才 `ops_first_run_notice` 原样渲染并只用一组选择题选档；用户点了确认才 `ops_prefs_accept` 写入；已确认就**不要再弹窗**、不再追问档位；「换人用 / 重新看声明」走 `ops_prefs_reset`；并重申档位与弹窗不削弱 L0–L4 与三道闸门。文件末尾以 **`- insert:`** 追加设置行 `ops-prefs`（`name: dsh-ops-preset/lib/prefs.js` + 默认配置 + `disabled: !!js` 守卫）。用 insert 而非顶层裸行，是因为裸行会被当成「覆盖不存在的条目」跳过；`disabled` 守卫让老安装副本在文件缺失时整行跳过，不让一行设置拖垮启动。
- `tools/plugin-selftest.mjs`（新增）：运行时自检——在临时目录里造最小包布局（`node_modules` 以 junction 指向宿主 `@deepseek-ai/*`，`lib/prefs.js` 与 `settings/` 拷贝进去），真跑 `apply(ctx, config)`：45 项断言覆盖 Config 默认值、四件工具注册、未确认/已确认的弹窗判定、四档 UI 简介与 `comm-depth.json` 逐字一致、`ops_prefs_accept` 写入的五个字段（含 ISO 时间）、非法档位与非法重置模式被拒、`notice_only` 保档与 `full` 回默认、缺 `configEditor`/缺 profile 条目时的可读报错。临时目录用完即删。
- `tools/verify.ps1`（UTF-8 with BOM）：步骤拆成四段——1/4 插件名解析、**2/4 运行时自检（新增）**、3/4 组合层（新增 `ops-prefs` 行、默认档位、`lib/prefs.js` 三处断言）、4/4 冷启动。
- `tools/check-preset.mjs`：支持「自引用模块行」——`name` 以本包名开头时按 bundle 根相对文件校验（`dsh-ops-preset/lib/prefs.js` 不可能出现在 payload 树里），并把 name 正则收紧为包名形状，避免把 `name: 运维模式` 这种展示名当成插件名。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：新增**第 8.5 分区「首次加载声明弹窗与插件设置持久化」**（33 项）——`lib/`、`settings/first-run.json`、`docs/first-run.md` 存在且 `files` 收录 `lib`；`prefs.js` 五键齐全且全为 volatile、默认档位、四档 id/中文名、四件工具、经 `configEditor` 写回、可读报错、无硬编码路径、不写旧键名、声明版本常量与「低版本再弹窗」判定；`first-run.json` 可解析、标题/schemaVersion/`levelsSource`/三区块/四条免责 id/反馈邮箱与脱敏提醒/底部文案/persistence 五字段与 `showOnce`/重置入口/`rowId` 一致/版本与 `prefs.js` 常量一致/四档齐全；`docs/first-run.md` 覆盖键名、工具、重置入口与「一屏」约束；patch 用 `insert`、指向 `lib/prefs.js`、带 `disabled` 守卫与默认档位；`persona.prefix` 落地首次引导六条。硬编码路径扫描扩大到 `lib/prefs.js` 与 `settings/first-run.json`、`docs/first-run.md`。603 项。
- `package.json`：版本 `0.1.1-alpha.10`；`files` 追加 `lib`（漏了就等于安装副本没有设置行）。仍 `private: true`、仍**无 `exports` 字段**。
- 未改动红线：四档只改表达深度与澄清方式，`L0`–`L4` 定级、三道闸门、只读优先在所有档位与所有确认状态下同等生效；未触碰宿主核心源码、侧边栏胶囊仓库与本机备份目录；未混入阶段三内容。

## 0.1.1-alpha.9 — 2026-12-11

**沟通深度四档 + 许愿式提问收敛（阶段一）。** 新增「未识 / 识途 / 驭术 / 通玄」四档表达深度，把「电脑卡了帮我修好」这类许愿式提示词收敛成一次一组的大白话选择题，并把四档的读取契约沉淀成机器可读的 settings 文件，为阶段二的首次加载弹窗与插件设置持久化打好底座。本轮只动 `<repo>` 内文件，未 push、未发 Release。

- `cordis.patch.yml`：`persona.prefix` 新增四段——**「沟通深度四档（只改表达方式，不改安全闸门）」**（设置键 `opsPreset.communicationDepth`、四枚举、未配置/读不到/值不认识一律兜底 `未识`、生效顺序「本轮显式 > 会话口头切换 > 插件设置 > 默认」、口头切换仅当前会话有效且不写设置、闸门继承句）；**「档位一 · 未识」…「档位四 · 通玄」**四条执行策略（未识=极简大白话+强制选择题，识途=步骤+一句原因+术语首现白话翻译，驭术=排查路径/命令/回滚+标准术语，通玄=零入门打断+关键名词加粗高亮）；**「许愿式提示词收敛」**（判定口径：缺对象/范围/时间窗/期望结果任一项即触发；做法：禁止长篇猜测、直接给 1 组 2~4 个大白话现象/目标选择题、一次只推进一步、选完给状态确认项、末尾留「不确定 / 都不是」出口；例外：L0 只读取证不因缺信息停手，不拿提问代替取证）；**「档位切换口令」**（说人话→未识、讲清为什么→识途、直接给命令→驭术、上重点→通玄）。
- `cordis.patch.yml`：`persona.suffix` 在 OPS-GATE-PRIORITY 段内新增一句继承声明——四档只改变表达与澄清方式，任何档位下 L0–L4 定级、三道闸门与人工最后授权原文不动，**低档不减免校验，高档不跳过授权**，并指向 `docs/comm-depth.md` 与 `settings/comm-depth.json`。
- `settings/comm-depth.json`（新增）：沟通深度契约唯一数据源——`schemaVersion: 1`、`settingsKey: opsPreset.communicationDepth`、兼容键 `ops.communicationDepth`、`defaultTier: level_1_weishi`、`resolutionOrder`（turn_override / session_override / settings / default）、无效值整值丢弃不猜近似档、`guardInheritance`（含三条不变量）、`wishPromptPolicy`（定义/示例/必需动作/选项规则/答后状态确认/取证豁免）、四档 `tiers[]`（id / order / label / labelEn / default / uiIntro 原文 / strategy / termDensity / clarification / switchPhrases）、`reservedKeys.opsPreset.onboarding.completed`（阶段二预留，阶段一不读不写）。
- `docs/comm-depth.md`（新增）：契约说明文档——配置键名与值域表、读取优先级与容错、四档 UI 简介文案与执行策略、许愿式收敛判定与选项写法、未识档完整对话示例、安全守卫继承清单、与阶段二/三的衔接表、自检命令。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：新增**第 8 分区「沟通深度四档」**（17 项）——契约 JSON 存在且可解析、schemaVersion / 主键 / 默认档 / 读取优先级、四档 id 与中文名齐全且顺序正确、仅未识标记 default、四档 uiIntro 非空且未识/通玄文案锚点、四档策略 ≥2 条与切换口令 ≥1 条、许愿式策略含「2~4」与「不确定 / 都不是」出口、闸门继承含「三道闸门」与「低档不减免校验」、预留键存在、`persona.prefix` 18 条落点、`persona.suffix` 继承句、`docs/comm-depth.md` 覆盖四档 id/中文名/键名/收敛与闸门口径、`package.json` 的 `files` 收录 `settings` 与 `docs`；新增**第 9 分区「编码格式」**（7 项）——全部 `.ps1` 为 UTF-8 with BOM、`.md/.json/.yml/.gitattributes` 无 BOM 且无 CRLF、`.gitattributes` 同时规定 `*.ps1 text eol=crlf` 与 `*.json text eol=lf`、人设/契约/文档三处不含硬编码本机路径。336 → **360** 项。
- `package.json`：版本 `0.1.1-alpha.9`；`files` 追加 `settings` 与 `docs`（阶段二运行时读取契约需要随包分发；内容指纹仍只扫 `OPSskill` + `tools`，故 docs/settings 改动不触发重装刷新）。仍 `private: true`、仍**无 `exports` 字段**。
- `.gitattributes`：新增 `*.json text eol=lf`、`*.gitattributes text eol=lf`，让契约 JSON 与属性文件也钉死 LF。
- `AGENTS.md`：编码硬规则补齐——`.md/.json/.yml/.gitattributes` 必须 UTF-8 无 BOM + LF（此前只钉了 `.ps1` 带 BOM），并说明 `ops-verify.ps1` 的编码分区会拦下违规。
- `README.md`：新增「沟通深度四档」小节（四档表、设置键与值域、口头切换口令、许愿式收敛说明、与闸门的关系），技能/目录表补 `settings/` 与 `docs/comm-depth.md`，版本号与自检断言数同步。
- `docs/HANDOFF.md`：版本行、产物表、自检基线数字同步到 alpha.9。
- 编码归一：`CHANGELOG.md`、`cordis.patch.yml` 及 8 份带 BOM 的 `SKILL.md` 去掉 BOM，全仓 `.md/.yml/.json` 统一为 UTF-8 无 BOM + LF；`.ps1` 保持 UTF-8 with BOM + CRLF。
- 未改动红线：三道闸门与 L0–L4 原文未动（四档只在表达层叠加）；`includeDefaultRoots: false` 与 `isolate: { skills: ops }` 未动；技能数量仍 13 份、平台路由仍 `common + win`（11 份）/ `common + linux`（3 份）；未触碰宿主与侧边栏胶囊仓库；未混入侧边栏胶囊联动（阶段三）。

## 0.1.1-alpha.8 — 2026-12-10

**更名契约对齐 + 安装校验假阴性修复。** 项目/包名统一为 `dsh-ops-preset` 的最后一公里：把「更名后遗留的错位引用」全部清掉，并让 `install-preset.ps1` 在原生 `desktop` profile 上不再把正常安装误报成失败。本轮只动 `<repo>` 内文件。

- `tools/install-preset.ps1`：**修复 dump-config 假阴性**——宿主对 `--profile desktop` 的 `--dump-config` 硬编码拒绝（源码里叫 `rejectElectronProfile`，实际报错文本是 `error: profile "desktop" is managed exclusively by the Electron application`），旧逻辑一律 `Fail 'dump-config 里没有 preset-ops'`，把正常安装判成失败。现在两种措辞都认，识别为假阴性后改为黄色警告并回显副本版本 / 指纹一致性 / `bundles` 命中情况；只有「退出码 0 却没 `preset-ops`」或「报了个不认识的错」才判失败。同时把 `docs\RECOVERY_CONTEXT.md` 12.4 节的手工联结校验写进提示。
- `tools/install-preset.ps1`：新增**源包名契约校验**——`package.json` 的 `name` 与 `$packageName = 'dsh-ops-preset'` 不一致时直接失败并说明后果（`customSkillDirs` 用 `createRequire(...).resolve('dsh-ops-preset/package.json')` 反查，名字不符 = 0 份技能）。
- `tools/install-preset.ps1`：注释里两处 `skills/` 旧目录名改为 `OPSskill`（正文逻辑早就在扫 `OPSskill` + `tools`，只有注释还停在重构前）。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：新增更名守卫，替换原来只查 `package.json` 与 patch 两项的窄口径——①**声明与脚本里没有旧作用域包名**（扫 `package.json` / `cordis.patch.yml` / `ops-verify.ps1` / `verify.ps1` / `install-preset.ps1` / `check-preset.mjs`；本脚本与 `install-preset` 的迁移判定本身必须引用旧名，故统一以运行期拼接的 `$legA` 代替字面量，并把 `$legacyName` 定义行与「从旧名改名到」说明行作为唯一合法例外剥掉；注释行不参与判定）②**文档里的旧包名只以「历史名/迁移来源」形式出现**（按引用形状判：`resolve('@dsh-ops/...')` 一律违规；裸出现时必须带 `历史名`/`旧包名`/`改名`/`改成`/`迁`/`移除`/`不再` 等上下文，覆盖 `README.md` / `CHANGELOG.md` / `docs\HANDOFF.md` / `docs\RECOVERY_CONTEXT.md` / `docs\design-notes.md` / `AGENTS.md`；`CHANGELOG.md` 是历史事实、只追加不改写，故只受 resolve 形状约束）③`install-preset` 校验源包名与 `dsh-ops-preset` 一致 ④`install-preset` 识别 `rejectElectronProfile` 假阴性。332 → **336** 项。
- `README.md`：技能计数纠正——`OPSskill/win` 目录说明由「3 个 slug」补全为 9 份、`OPSskill/linux` 标注 2 份、平台路由 3/3/7 → **11/4/13**、`ops-verify` 说明由「7 份技能」改为 13 份并补更名守卫、断言数 332 → 336、版本号与版本小节同步。
- `docs/RECOVERY_CONTEXT.md`：断言数 332 → 336；12.4 的 dump-config 注意事项改写到与脚本新行为一致（不再说「必然报没有 preset-ops」，而是「必然报 `rejectElectronProfile`，脚本已按此降级」）。
- 名称语义保持：`id: preset-ops`（Loader 行 id）、`config.id: ops`（preset 自身 id）、`name: 运维模式`、`order: 30` 全部**未改**；`dsh-purge` 文档里的 `excludePresets: [preset-ops, ops]` 锚点语义不变。
- 未改动红线：`package.json` 仍**无 `exports` 字段**、仍 `private: true`；`includeDefaultRoots: false` 与 `isolate: { skills: ops }` 未动；三道闸门与 L0–L4 红线原文未动；未触碰宿主（`apps\desktop-host`、`apps\desktop`），`tool-fs` 仍 `applyPatch: false`。
- 未混入：`sidebar 子项目仓库` 侧边栏开发、`dsh-purge` 的 `override-state.json`、`.dsh\skills` 重建——均本轮未做。

## 0.1.1-alpha.7 — 2026-12-09

**项目正式更名为 `dsh-ops-preset`。** 与配套侧边栏子项目 `dsh-ops-preset/sidebar` 统一命名体系；包名从 `@dsh-ops/preset`（作用域包）改为不带作用域的 `dsh-ops-preset`，`dsh.profile.bundles` 里的条目随之变化。

- `package.json`：`name` 改 `dsh-ops-preset`，版本 `0.1.1-alpha.7`；仍 `private: true`、**无 `exports` 字段**（技能根靠 `createRequire(baseUrl).resolve('dsh-ops-preset/package.json')` 反查子路径，`exports` 会直接挡住）。
- `cordis.patch.yml`：`skill-filesystem` 的 `customSkillDirs` 三条 `!!js` 解析式全部改为 `resolve('dsh-ops-preset/package.json')`；`includeDefaultRoots: false` 与 `isolate: { skills: ops }` 未动，三道闸门与 L0–L4 原文未动。
- `tools/install-preset.ps1`：`$bundleName = 'dsh-ops-preset'`；新增 **0.3 旧包名迁移**——从 profile 的 `dependencies`、`dsh.profile.bundles` 里移除 `@dsh-ops/preset`，并删除 `node_modules\@dsh-ops\preset` 旧副本（`@dsh-ops` 空作用域目录一并清理），避免新旧两个 bundle 同时被发现导致技能重复注册或解析不到新包。
- `tools/install-preset.ps1`：新增收尾清理——pnpm 会在 `node_modules` 下留下旧包名的空目录骨架（无 `package.json`），装完再清一次，保证「旧包名已清干净」可核对。`pnpm add` 之后 profile 里不会再出现 `@dsh-ops/preset` 目录。
- `tools/install-preset.ps1`：同时修正内容指纹的扫描目录（原先只扫 `skills`/`tools`，而本仓库技能根是 `OPSskill`，技能正文改动不升版本时不会触发刷新）；现为 `OPSskill` + `tools`。**`docs` 不计入**——它不在 `package.json` 的 `files` 里，装完副本中根本没有这个目录，计入会让指纹永远对不上（首轮实测「刷新后指纹仍不一致」就是这个原因）。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：名称断言改为 `dsh-ops-preset`；新增 3 项更名守卫——无 `exports`、`package.json` 无旧包名、patch 用新包名解析技能根、patch 无旧包名残留、install-preset 的 bundle 名与迁移逻辑存在。326 → **332** 项。
- `tools/verify.ps1`：临时目录前缀 `dsh-ops-preset-verify-`（纯命名对齐，不影响流程）。
- 文档：`README.md`（标题与 `bundles` 示例）、`docs/HANDOFF.md`（包声明、`bundles` 片段、`createRequire` 解析示例与报错信息、`node_modules` 路径）、`docs/design-notes.md`、`AGENTS.md` 全部改到新包名；`CHANGELOG` 中既有历史条目保持原样（历史事实不改写）。
- 未触碰宿主（`apps\desktop-host`、`apps\desktop`）；`tool-fs` 仍 `applyPatch: false`。

## 0.1.1-alpha.6 — 2026-12-09

**普惠运维技能包（二）：流氓清道夫 + 新机验机。** 继续「先大白话结论、后专业证据；侦察 L0 只读、写入走三道闸门」。

- 新建 `OPSskill/win/ops-win-adware-audit/SKILL.md`（17.0 KB，`流氓清道夫.skill` / `AdwareAudit.skill`）：三段 L0 侦察链——①**近期安装与静默痕迹**（三处 Uninstall 注册表按 `InstallDate` 取 60 天、`MsiInstaller` 11707/11724、`Program Files` 与 `%LOCALAPPDATA%` 近 30 天新目录、`%TEMP%` 安装包残骸）②**自启/计划任务/服务 + 验签**（`Win32_StartupCommand`、非 `\Microsoft\` 任务、非 `\Windows\` 服务，`Get-AuthenticodeSignature` 只验筛出的 40 个，`Status` 值域 `Valid`/`NotSigned`/`UnknownError`/`HashMismatch`/`NotTrusted`）③**快捷方式与浏览器入口只读解析**（`WScript.Shell` 读 `.lnk` 的 Target/Arguments/Icon，抓「浏览器 exe 后挂网址」尾巴；`UserChoice`、IE `Start Page`、Chrome `Preferences` 只读）。判定三档 🟢/🟡/🔴，明令「线索 ≠ 定罪」；L1 结束进程禁用自启 / L2 卸载改主页 / L3 删残留改快捷方式 / L4 强改系统 ACL，走三道闸门；给卸载优先级（官方卸载器 → 系统应用列表 → `Remove-AppxPackage` → 第三方工具垫底）与「先 `reg export` 备份、目录改名 `.bak` 观察三天」；误判表 10 行（OEM 控制中心、更新器、IT 推送、绿色软件、测试签名驱动等）。
- 新建 `OPSskill/win/ops-win-newpc-check/SKILL.md`（14.9 KB，`新机验机.skill` / `NewPcCheck.skill`）：三段 L0 核验——①整机画像（`Win32_ComputerSystem`/`BaseBoard`/`BIOS`/`ComputerSystemProduct`/`Processor`/`PhysicalMemory` 条数与频率/`VideoController`/`OperatingSystem`/`SoftwareLicensingProduct` 的 `LicenseStatus`）②存储与电池（卷容量与剩余、`Get-PhysicalDisk` 介质与 `HealthStatus`、`Get-StorageReliabilityCounter` 的 `PowerOnHours`/`Wear`/读写错误、`powercfg /batteryreport` 解析设计/满充/循环数）③安全与加密（`Get-BitLockerVolume` 与 `manage-bde -status` 兜底、`KeyProtector` 类型、`Confirm-SecureBootUEFI`、`Get-MpComputerStatus`、`Get-HotFix`、还原点）。BitLocker 必须大白话讲三件事（它是什么 / 为什么恢复密钥是命根子 / 48 位密钥在哪找），分「未加密 / 已加密且密钥托管 / 已加密但只靠 TPM」三种写法；三态结论 ✅⚠️❌；防坑清单按「买新机 / 二手 / 重装」三场景；误判表 10 行（`AdapterRAM` 32 位溢出、内存被集显占用、SSD 读不到 SMART、`Get-BitLockerVolume` 权限报错等）。
- `cordis.patch.yml`：技能清单表增「流氓清道夫」「新机验机」两行（中英展示名 + slug 锚点 + `L0 只读侦察/核验`）；中英展示名与 slug 锚点清单同步；总数 11 → 13，Windows 视图 9 → 11，`allskill` 11 → 13；加载边界增两条（触发词 + 授权范围 + 写入定级），「两个普惠技能共用一条口径」改为「四个普惠技能共用一条口径」。三道闸门与 L0–L4 红线原文未动。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：`$platExpect.win` 7 → 9、技能总数 11 → 13、6.3 段 SKILL.md 计数 11 → 13、4b 菜单（11 份）与 `allskill`（13 份）同步、`$menuMap` 增 2 项、persona needle 增 2 条（第二批中英名+锚点、防误杀三档与密钥提醒口径）、`$skillSpec` 增两条（清道夫 28 条 / 验机 28 条 needle）。438 → **326** 项。
- `README.md`：中英 Windows 视图表 1–11 连续（新增 8、9 两行）、目录表增两行、自检 326、版本行改 alpha.6。
- `docs/HANDOFF.md`：版本行、产物表、`skill ids`、自检基线同步。
- 未触碰宿主（`apps\desktop-host`、`apps\desktop`）；`tool-fs` 仍 `applyPatch: false`；`package.json` 仍无 `exports`。

## 0.1.1-alpha.3 — 2026-12-09

**普惠运维技能包（一）：网络急救 + 卡顿揪凶。** 面向普通电脑用户与非资深运维，先给大白话结论再附证据；诊断严格 L0 只读，修复/处置严格走三道闸门。

- 新建 `OPSskill/win/ops-win-net-rescue/SKILL.md`（12.7 KB，`网络急救.skill` / `NetRescue.skill`）：四方向结论卡（本地没连上 / DNS 抽风 / 代理加速器残留 / 目标侧）；五步 L0 链——①网卡与 IP·DNS（`Get-NetAdapter`、`Get-NetIPConfiguration`、`netsh wlan show interfaces`）②分层连通（网关 → `223.3.3.3`/`1.1.1.1` → `Resolve-DnsName` 双 DNS 对比 → `Test-NetConnection -Port 443` → `curl --max-time 10`）③代理与劫持（`ProxyEnable`/`ProxyServer`/`AutoConfigURL`、`netsh winhttp show proxy`、环境变量、代理/加速器进程与虚拟网卡，只读）④hosts 条目数与可疑条目（只读不改）⑤关键服务与 `w32tm` 时钟；八类误判（NCSI 假断网、加速器残留、8.8.8.8 更慢、ICMP 通但 443 拦、浏览器 DoH、hosts 被锁、IPv6 优先、门户认证）；修复按 L1–L3（刷 DNS/关代理/清 hosts = L1；改 DNS/禁虚拟网卡/重启网卡 = L2；`netsh winsock reset`/`netsh int ip reset`/重装驱动 = L3）并给回滚列。
- 新建 `OPSskill/win/ops-win-perf-triage/SKILL.md`（14.3 KB，`卡顿揪凶.skill` / `PerfTriage.skill`）：五类瓶颈结论卡（CPU 单核打满 / 内存换页 / 磁盘排队 / 温度降频 / 自启堆积）；有界采样（`-SampleInterval 2 -MaxSamples 3`、Top 13、`Get-Counter` 四计数）+ Top 进程三榜（累计 CPU 秒数与当前占用率**口径分列**、内存、IO）+ **进程人话翻译表 17 行**（`System`/`svchost`/`MsMpEng`/`SearchIndexer`/`ArmouryCrate`/`ACE-Guard` 等，逐条写「能不能结束 + 理由」）+ 自启三分类（系统核心 / 驱动硬件工具 / 第三方，附「别拿 OneDrive·输入法·杀毒·触控板开刀」）+ 开机耗时（Diagnostics-Performance 事件 100 的 `BootMs`）+ 温度与电源（WMI 取不到只记盲区）；处置 L1–L3（结束第三方进程/重启 explorer = L1；暂停索引/禁自启/改电源 = L2；改服务与页面文件 = L3），系统进程与反作弊**只解释不提供结束**。
- `cordis.patch.yml`：技能清单表增「上网急救」「卡顿揪凶」两行（中英展示名 + slug 锚点 + `L0 只读诊断 / 修复（处置）走闸门`）；中英展示名清单、slug 锚点清单同步；技能总数 9 → 11，Windows 视图 7 → 9，`allskill` 9 → 11；加载边界增两条（触发词 + 授权范围 + 写入定级）与一条共用口径（**结论先行**：第一句人话结论 + 一条可复核证据，盲区照实写）。三道闸门与 L0–L4 红线一字未动。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：`win` 3 → 7、技能总数 9 → 11、6.3 段计数 9 → 11、4b 菜单（9 份）与 `allskill`（11 份）同步、`menuMap` 增 2 项、新增 persona 两条 needle（中英名+锚点、加载边界+结论先行），skillSpec 增两条（净网 41 条 / 性能 42 条 needle，覆盖 L0 边界、三道闸门衔接、落盘命名与「不许用网络正常」口径）。372 → **438** 项。
- `README.md`：中英 Windows 视图表 1–9 连续（新增 6、7 两行）、目录表增两行、自检 372 → 438、版本行改 alpha.3。
- `docs/HANDOFF.md`：版本行、产物表、`skill ids`、自检基线同步。
- 未触碰宿主（`apps\desktop-host`、`apps\desktop`）；`tool-fs` 仍 `applyPatch: false`；`package.json` 仍无 `exports`。

## 0.1.1-alpha.4 — 2026-12-09

**Windows 全盘扫描与清理附属技能（阶段二）。** 新增 `OPSskill/win/ops-win-fulldisk-clean`（中文 `全盘清理.skill` / 英文 `FullDiskClean.skill`），作为 `ops-win-sysdisk-clean` 的附属技能：主技能管单盘快速清盘，本技能管多卷空间画像、跨盘大目录/大文件定位与逐盘清理规划。

- 新建 `OPSskill/win/ops-win-fulldisk-clean/SKILL.md`（21.2 KB，UTF-8 with BOM）：主从定位表（C 盘快清 → 系统盘清理；多盘统筹 → 全盘清理；迁移 → 变更护栏）；L0 全盘扫描九步（`DriveType=3` 卷清单、五项硬上限 `MAX_DEPTH=3`/`TOPN=30`/`MAX_ITEMS_PER_VOL=30000`/`VOL_TIMEOUT_SEC=180`/`TOTAL_TIMEOUT_SEC=600`、容量使用率总表、每卷一级目录占用、全盘大文件 Top 30、时间分布、镜像与撞名候选、重解析点、盲区与覆盖状态、数据价值类别标注）；沿用 S0–S3 四级与系统区锁死五条（并明确非系统盘上的 `Windows`/`Program Files`/`Boot`/`Recovery` 同构目录同样按 S3）；跨盘保护清单八类（项目仓库、虚拟机/模拟器镜像、媒体素材、数据库、巡检归档、备份、云同步、加密容器）+ 定级七例；清理按盘分组提案表（8 列含盘符）+ 三道闸门原文 + **逐盘授权**（C 盘授权不覆盖 D 盘）+ `skipped` 记录 + 复验；小白/开发者边界与禁用清单；落盘 `fulldisk_scan-<TAG>-<YYYY-MM-DD>.md` 九节；全盘特有误判七条（未分配空间、每卷回收站、`System Volume Information`、外接盘掉线、OneDrive 占位、`WinSxS` 目测值、快照链同名）。
- 明令**伪只读**：无界 `Get-ChildItem -Recurse` 整盘遍历、不带 `-Depth` 的全盘列举、`dir /s` 一律禁止（打满 IO 且拖死会话）。
- `cordis.patch.yml`：技能清单表增「全盘扫描与清理」行（中英展示名 + `ops-win-fulldisk-clean` 锚点 + `win` + `L0 全盘画像 / 逐盘 S0–S3`）；中英展示名清单、slug 锚点清单同步；技能总数 8 → 9，Windows 视图 6 → 7 份，`allskill` 8 → 9 份；加载边界新增一条（主从定位 + 非系统盘保护对象不进候选 + 逐盘授权）。三道闸门与 L0–L4 红线一字未动，`includeDefaultRoots: false`、`isolate: { skills: ops }` 未动。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：平台目录期望 `win` 4 → 3、技能总数 8 → 9、6.3 段 SKILL.md 计数 8 → 9、4b 菜单计数（7 份）与 `allskill`（9 份）同步、`menuMap` 增项、新增 persona 两条 needle（中英名+锚点、主从定位+逐盘授权），skillSpec 增 `ops-win-fulldisk-clean`（43 条 needle，含六类保护对象与五项上限）。321 → **372** 项。
- `README.md`：中英 Windows 视图表 1–7 连续（新增行 3）、目录表增 `ops-win-fulldisk-clean` 行、自检 321 → 372、版本行改 alpha.4。
- `docs/HANDOFF.md`：版本行、产物表、`skill ids`、自检基线同步。
- 未触碰宿主（`apps\desktop-host`、`apps\desktop`）；`tool-fs` 仍 `applyPatch: false`；`package.json` 仍无 `exports`。

## 0.1.1-alpha.3 — 2026-12-09

**Windows 单系统盘扫描与清理主技能（阶段一）。** 新增 `OPSskill/win/ops-win-sysdisk-clean`（中文 `系统盘清理.skill` / 英文 `SysDiskClean.skill`）：扫描与清理彻底分离、删除影响按 S0–S3 四级、系统区五条锁死；阶段一只覆盖当前系统盘，全盘与跨盘迁移留给阶段二。

- 新建 `OPSskill/win/ops-win-sysdisk-clean/SKILL.md`：①扫描阶段（管理员/盘符/卷类型前置判定；`MAX_DEPTH=3`、`MAX_ITEMS=30000`、`TIMEOUT_SEC=120` 三上限；一级目录占用、Top30 大文件、时间分布、占用与句柄、重解析点、系统保留项含 `analyzecomponentstore` 与 `vssadmin list shadowstorage`、扫描盲区表）；②S0–S3 四级删除影响表 + 系统区锁死五条（S3 前缀匹配认 8.3 短名与 `\\?\C:\`；`C:\Windows` 只放开 Temp / SoftwareDistribution\Download / CBS 旧 cab；卷影仅 L3 只读核账）+ 五个定级示例；③清理阶段（七列提案表、三道闸门原文、S0 逐条删除并 `try/catch` 记 `skipped`、复验磁盘/服务/事件）；④小白保护与开发者进阶（RAMMap / handle.exe / WizTree 等只读线索，`/StartComponentCleanup` 属 L2，`powercfg /h off` 属 L1，禁用清单 `format` / `diskpart clean` / `vssadmin delete shadows` / `takeown /r`）；⑤落盘 `disk_scan-<TAG>-<YYYY-MM-DD>.md` 九节 + 归档。
- `cordis.patch.yml`：技能清单表加「系统盘扫描与清理」一行（中英展示名 + `ops-win-sysdisk-clean` 锚点 + `win` + 级别列）；中文/英文展示名清单、slug 锚点清单同步；Windows 视图 3 份 → 6 份，`allskill` 7 份 → 8 份，技能总数文案改 8；加载边界新增一条（只在「C 盘满了 / 清理系统盘 / 磁盘占用分析 / system disk cleanup」时加载，S3 强锁区一律拒绝、S2 不进一键批量）。三道闸门与 L0–L4 红线一字未动。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：平台目录期望 `win` 3 → 4、技能总数 7 → 8、6.3 段 SKILL.md 计数 7 → 8、4b 菜单计数与 `allskill` 文案断言同步、`menuMap` 增 1 项、新增 persona 两条 needle（中英名+锚点、加载边界），skillSpec 增 `ops-win-sysdisk-clean`（29 条 needle）。283 → **321** 项。
- `README.md`：中文/英文 Windows 视图表增行（1–6 连续）、目录表增 `ops-win-sysdisk-clean` 行、自检 283 → 321、版本行改 alpha.3。
- `docs/HANDOFF.md`：版本行、产物表、自检基线同步。
- 未触碰宿主（`apps\desktop-host`、`apps\desktop`）；`tool-fs` 仍 `applyPatch: false`；`package.json` 仍无 `exports`。

## 0.1.1-alpha.2 — 2026-12-09

**技能按平台分层（common / win / linux）+ OS 自动路由 + 手动呼出。** `OPSskill/` 由扁平单层改为三个平台根，技能补齐 Linux 双份（全量 + 快检），菜单按当前 OS 过滤，跨平台审阅用口令切换。

- 目录：`OPSskill/common/{ops-change-safety,ops-incident-report}`、`OPSskill/win/{ops-win-host-triage,ops-win-quick-triage,ops-emulator-vmm-bsod}`、`OPSskill/linux/{ops-linux-host-triage,ops-linux-quick-triage}`；旧扁平目录 `ops-host-triage` / `ops-quick-triage` 删除。共 7 份技能，目录名＝frontmatter `name`，全局唯一。
- `cordis.patch.yml`：`customSkillDirs` 三条 `!!js` 绝对路径（`OPSskill/common`、`OPSskill/win`、`OPSskill/linux`）——`@deepseek-ai/dsh-skill-filesystem` 只扫直接子目录、不递归，所以必须三个都挂；`includeDefaultRoots: false` 与 `isolate: { skills: ops }` 未动。
- 人设「技能加载与菜单呈现」整段重写：7 份清单表、四列菜单口径、**平台路由四条**（Windows → `common + win` 3 份；Linux → `common + linux` 3 份；依据 `tool-bash` / `tool-pwsh` 可用性 + 只读命令复核；判不出就问一句、不许猜）、**手动呼出五条**（`linuxskill` / `winskill` / `allskill` / `全部技能`；视图标注平台、只对当前会话有效；另一平台技能不进菜单也不主动加载）、语言自适应四步与加载边界原文保留。三道闸门与 L0–L4 红线一字未动。
- 新建 `ops-linux-host-triage`（14 维：systemd/进程/`df -i`/`dmesg` 与 panic/`/var/crash`/journalctl/`ss -lntup`/网络与 NTP/nft·iptables·firewalld/包管理与补丁/cron·timer/账号与 sudo/SELinux·AppArmor/审计），明令 `find /`、`grep -rn /` 等无界遍历算伪只读。
- 新建 `ops-linux-quick-triage`（3 组 L0 探针 + 「Linux 侧常见误判」：`Oops` 不等于崩溃、OOM victim 不是凶手、`Failed` 后紧跟 `Succeeded` 是 systemd 重试、`0.0.0.0` 是监听面不是暴露面、`df` 有余量但 inode 耗尽同样爆盘），落盘 `host_info-LINUX-QUICK-<DATE>.md`。
- `ops-win-host-triage` / `ops-win-quick-triage` 章节名与平台对齐（`Windows 主机 14 维`、`3 组探针`、落盘 `host_info-WIN-QUICK-<DATE>.md`）；归档小节补「`md2docx.py` 排版 + Word COM 导 PDF + 转换前后 SHA236 核对」。
- `ops-change-safety`：Linux 回滚模板由一行扩为四类（systemd drop-in/revert、apt 按版本回装、dnf history undo/distro-sync、nft/iptables/firewalld 快照恢复）+ 三项回滚后复验；「常见陷阱」补 drop-in 覆盖、回滚包没回滚内核、多层防火墙并存三条。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：4b 段菜单断言扩到 22 条（含 OS 路由、三种手动呼出、跨平台平台标记）、展示名映射改 7 项；第 3 段改为 7 份技能 × 平台目录（`common` 2 / `win` 3 / `linux` 2）+ 目录数、无遗留扁平目录、技能总数断言；`customSkillDirs` 断言改「3 个平台根各命中一次」；6.3 段改根结构守卫。216 → **283** 项。
- `README.md`：技能菜单小节改双平台中英四张表 + 平台路由说明；目录表按平台重写；新增 283 项自检命令；快检小节拆 Windows / Linux 两套。
- `docs/HANDOFF.md`：现状、目录结构、坑（多根扫描限制、OS 判定口径）同步。
- 未触碰宿主（`apps\desktop-host`、`apps\desktop`）；`tool-fs` 仍 `applyPatch: false`；`package.json` 仍无 `exports`。
## 0.1.1-alpha.1 — 2026-12-09

**版本规则统一。** `0.1.0-rc.2` → `0.1.1-alpha.1`：迭代期只用 `<X.Y.Z>-alpha.<N>`，每次改动只递增 `N`；同一 `<X.Y.Z>` 上确认正式版就去掉后缀写 `<X.Y.Z>`。`rc` / `beta` 通道停用，历史条目保留原文。

- `package.json`：`0.1.0-rc.2` → `0.1.1-alpha.1`（其余字段未动，仍无 `exports`）。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：版本断言由 `^0\.1\.0-(alpha|rc)\d+$` 换成 `^\d+\.\d+\.\d+(?:-alpha\.[1-9]\d*)?$`；反例集合改为 `0.1.1-alpha1`（无点号）、`0.1.1-alpha.`、`0.1.1-alpha.0`、`0.1.1-alpha.01`（前导零）、`0.1.1-rc.1`、`0.1.1-beta.1`、`0.1.1-alpha.1.2`、`0.1.1-alpha.1x`、`v0.1.1`；正例改为 `0.1.1-alpha.1` / `0.1.1-alpha.12` / `0.1.1`（转正形态）。另加两项文档断言：README 必须写明 `alpha.<N>` 迭代与转正去后缀、必须写明不再使用 `rc` 通道。214 → **216** 项。
- `README.md`：重写「版本号规范」小节（两条规则 + 当前版本 + 硬约束）。
- `CHANGELOG.md`：文末「版本号规范」小节同步重写。
- 菜单展示规范、五份 `OPSskill` 技能、三道闸门与 L0–L4 红线、归档工具、安装链路**一律未动**。

## 0.1.0-rc.2 — 2026-12-09

**技能菜单展示规范 + 多语言自适应。** 把「菜单长什么样」从口头约定落成可校验的人设条款：第一列标题固定 `Skill`，内容 `<功能简称>.skill`，用途列末尾用括号标真实 slug；表头与 `.skill` 后缀任何语言下都不翻译，只翻译功能简称、用途与授权级别描述。

- 版本：`0.1.0-rc.1` → `0.1.0-rc.2`。同一 `rc` 通道递增——本改动是候选版上的展示层优化，回 `alpha` 通道在语义上是降级；`ops-verify` 的 `^0\.1\.0-(alpha|rc)\d+$` 两通道都接受，要换通道改一个字即可。
- `cordis.patch.yml`（`persona.suffix` 技能加载段，原 L61 一行扩为 24 行）：
  - 「菜单呈现规范」：四列表头 `# | Skill | 用途 / Purpose | 授权级别 / Access`；第一列标题恒为 `Skill` 这个英文词；第二列 = `<功能简称>.skill`，点号紧跟后缀，不加空格/括号/编号；中文 `主机排障.skill` / `变更护栏.skill` / `事件报告.skill` / `快速巡检.skill` / `蓝屏定因.skill`，英文 `HostTriage.skill` / `ChangeGuard.skill` / `IncidentReport.skill` / `QuickTriage.skill` / `BsodTrace.skill`；用途列末尾用反引号括号标真实 slug；slug 只出现在括号里、不许当展示名；`ops-host-triage.skill` 这类 slug 加后缀的混写按 slug 命中。
  - 「语言自适应」四步判定：系统/指令层指定语言 → 本轮用户消息语言 → 本会话用户最近一次主动说出的自然语言 → 简体中文。另写明 `Skill` 与 `.skill` 是格式锚点、任何语言下不翻译；宿主 UI 的 `locale.preference` 不进模型上下文，不作语言依据也不猜。
  - 「加载边界」补双语触发词（`快速巡检.skill` / `quick triage` / `QuickTriage.skill` / `"just give me a quick look"`），并写明「任何语言下都一样严，不因换成英文就放松」。
  - 三道闸门（核对校验 / 危险操作确认 / 人工最后授权）与 L0–L4 红线原文一字未动。
- 依据（为什么只能改人设）：技能目录来自 `@deepseek-ai/dsh-api-session-controller/src/skill-catalog.ts:78-87`，Remote 只回 `name` / `path` / `description` / `whenToUse` / `modelInvocable`，没有「展示名」字段；界面语言来自 `@deepseek-ai/dsh-client-locale` 的浏览器侧偏好（`locale.preference`），只作用于 UI 文案。所以展示名与语言适配只能在 persona 层规定——改名会触发 `ops-verify` 的 slug 断言，改宿主属于明令禁止。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：新增 4b 段 17 项 = 菜单规范 12 项（`Skill` 列名、`<功能简称>.skill`、写法约束、slug 锚点、slug 不得当展示名、语言判定四步、回落简体中文、格式锚点不翻译、不依赖 UI locale、双语 quick triage 触发词、英文不放松、混写按 slug 命中）+ 展示名↔slug 对应 3 项（五份技能的中文名、英文名、`（` + slug + `）` 锚点三者必须同时存在）；`ops-emulator-vmm-bsod` 的加载时机断言改指向新措辞。197 → **214** 项。
- `README.md`：新增「技能菜单展示」小节（中英两条示例 + 语言判定顺序）。
- 未触碰宿主（`apps\desktop-host`、`apps\desktop`）；`tool-fs` 仍 `applyPatch: false`；`package.json` 仍无 `exports`。

## 0.1.0-rc.1 — 2026-12-09

**版本号体系切换：`0.1.0-alpha.9` → `0.1.0-rc.1`。** 选 `rc.1` 而非 `alpha.1` 的理由：上一轮（技能菜单隔离 + `ops-emulator-vmm-bsod` 迁入）已走完整个阶段验收——`ops-verify` 193 项全 PASS、`verify.ps1 -Boot` 三段 PASS 且 stderr 为空、安装进 desktop profile 后副本 193 项全 PASS、副本 `SKILL.md` SHA236 与源逐字节一致——属于「阶段验收已完成、可作首个候选正式版」，故直接进 rc 通道；后续日常迭代从 `0.1.0-alpha.10` 起编。

- `package.json`：`version` `0.1.0-alpha.9` → `0.1.0-rc.1`；`files` 补 `CHANGELOG.md`（安装副本原先不含它，副本侧「版本与 CHANGELOG 一致」断言无从比对，装完才发现）；仍未添加 `exports` 字段。
- `tools/ops-verify.ps1`（UTF-8 with BOM 已复核）：删除硬编码 `0.1.0-alpha.9` 断言，改为 `^0\.1\.0-(alpha|rc)\d+$` 正则校验，并新增「`CHANGELOG.md` 顶部条目版本与 `package.json` 一致」断言（`(?m)^## (\S+) — `）与两条正则自检（必拒 `0.1.0-alpha[1]` / `0.1.0-beta1` / `0.1.0-alpha1.2` / `0.1.0-rc` / `0.1.0-rc1x`，必收 `0.1.0-alpha1` / `0.1.0-rc12`）。193 → 197 项。
- `CHANGELOG.md`：顶部新增「版本号规范」小节 + 本条；旧的 `0.1.0-alpha.9` / `0.1.0-alpha.8` 条目保留原文。
- `README.md`：新增「版本号规范」小节。
- `docs/HANDOFF.md`：版本行由 `0.1.0-alpha.1` 更新为 `0.1.0-rc.1`。
- `AGENTS.md`：新增硬规则——改版本必须同步 `CHANGELOG.md` 顶部条目；`.ps1` 改完必须复核 BOM。
- 未触碰宿主（`apps\desktop-host`、`apps\desktop`）；`tool-fs` 仍 `applyPatch: false`。

## 0.1.0-alpha.9 — 2026-12-09

运维会话里产出的新技能 **`ops-emulator-vmm-bsod`（模拟器 VMM 驱动引发蓝屏的定因流程）** 迁入预设技能根，成为 `OPSskill/` 下第五份。

- 来源与迁移：`<DSH_HOME>\skills\ops-emulator-vmm-bsod\SKILL.md`（11092 B）按原字节复制到 `<repo>\OPSskill\ops-emulator-vmm-bsod\SKILL.md`，逐字节比对一致、源文件未动。之所以必须迁进 `OPSskill/`：0.1.0-alpha.8 之后运维模式的技能根只有一个（`includeDefaultRoots: false` + 私有 `skills` 注册表），留在 `~/.dsh/skills` 的技能在运维会话里不会被发现。
- 追加一节「与本预设其它技能的衔接」（+947 B，12039 B）：阶段 0 基线接 `ops-host-triage`；阶段 4 每次 `sc.exe config` 备份与复验接 `ops-change-safety`（`Start=4` 属 L2、改 `CrashDumpEnabled` 属 L4）；最终报告按 `ops-incident-report` 七段骨架并接 `archive-host-info.ps1`；纯状态体检走 `ops-quick-triage`。正文其余部分原样保留。
- `cordis.patch.yml`（`persona.suffix`「技能加载」段）：技能清单补上 `ops-emulator-vmm-bsod`，并写清触发条件（反复蓝屏/异常重启 + 装过模拟器或 VirtualBox 系驱动时加载，阶段 0 为纯 L0；引用回滚模板与报告骨架，不另起口径）。闸门三条未动。
- `tools/ops-verify.ps1`：「技能目录数为 3」；`$skillSpec` 新增该技能的 frontmatter / 字数下限 10000 B / 12 个关键串（`DUMP_HEADER64`、`FAILURE_BUCKET_ID`、`VMM hook 点对照表`、`单变量降维阶梯`、`NumBadPages`、`WRONG_SYMBOLS`、`cache*`、`sc.exe config`、`reg export` 等）；新增「人设技能加载段列出 `ops-emulator-vmm-bsod` 及其加载时机」断言（技能存在但不知道何时加载等于没有）；版本断言 0.1.0-alpha.9。176 → **193** 项。
- `package.json` 0.1.0-alpha.9；`README.md` 补 `OPSskill/ops-emulator-vmm-bsod` 行，并修正「三份/四份」等过期计数。
## 0.1.0-alpha.8 — 2026-12-08

运维模式的**技能菜单隔离**：菜单里只剩本预设自己那四份技能。根因不是 `customSkillDirs` 写错，而是预设子树里没有自己的 `skills` 服务——`skill-filesystem` 只做「发现」，它把条目 `registerProvider` 进**最近的** `skills` 注册表，而预设当时没有，于是注册进了根 realm 那份（宿主自带 `dsh-doc`、`web-asset-inventory`、用户级、项目级全在里面）。

- 现场核查结论（代码依据）：
  - 技能菜单来源：GUI 侧 `SessionSkillCatalog`（`@deepseek-ai/dsh-api-session-controller/src/skill-catalog.ts`）走 `presets.serviceFor(live, 'skills') ?? ctx.get('skills')` 再 `list()`；模型侧 `@deepseek-ai/dsh-tool-skill` 的会话目录同源。两者都吃**预设私有的 `skills` 服务**。
  - 预设挂在 `new AgentPresetRegistry(ctx)` 的 `createScope` 子树里（`dsh-agent-preset-registry/src/mount.ts`），`serviceForMount()` 按 fiber 归属挑服务；而 `leakedServices()` 会把「发布进根 realm」的实现判为泄漏并让 mount 失败——所以私有注册表必须带 `isolate`。
  - `isolate: { skills: <label> }` 用 `GlobalRealm`（`cordis-plugin-loader` 的 `isolate()`，同 label 的条目共享同一份 realm symbol），因此 **三行写同一个 label** 即可共享实例；写 `true` 会各建各的 LocalRealm，消费者拿不到。
  - `includeDefaultRoots: false` 只关「bundled / `~/.dsh/skills` / `~/.agents/skills` / `<cwd>/.dsh/skills` / `<cwd>/.agents/skills`」这些默认根，`customSkillDirs` 照常生效（`roots()` 的实现就是这么分叉的）。
- `cordis.patch.yml`（skills 段）：新增 `- id: skill-registry / name: '@deepseek-ai/dsh-skill'`（`collectCacheMaxEntries` 用默认 128）；`skill-registry` / `skill-filesystem` / `tool-skill` 三行同写 `isolate: { skills: ops }`；`skill-filesystem` 改 `includeDefaultRoots: false`，`customSkillDirs` 只留 `OPSskill` 一个根。注释写明「缺 isolate 会按服务泄漏 mount 失败」「关默认根的代价是运维模式看不到项目级/用户级技能，需要时切标准模式」。
- 技能目录合并：`skills/ops-host-triage`、`skills/ops-change-safety`、`skills/ops-incident-report` 迁入 `OPSskill/`，删除空的 `skills/`。运维模式的技能根从此只有一个，菜单内容 = `OPSskill/` 下四份（`ops-host-triage`、`ops-change-safety`、`ops-incident-report`、`ops-quick-triage`）。`ops-quick-triage` 仍是最紧的那份（只在你选中或明说「快速巡检/精简体检/quick triage」时加载）。
- `persona.suffix`「技能加载」段改写：明确「菜单只有 `OPSskill` 一个根、四份全按需加载」，并保留「加载 `ops-quick-triage` 即视为 L0 授权（只读、免确认、落盘 `host_info-QUICK-<YYYY-MM-DD>.md`）」。闸门三条原文未动。
- `package.json`：版本 0.1.0-alpha.8；`files` 去掉 `skills`（目录已并入 `OPSskill`），仍为 `cordis.patch.yml` / `OPSskill` / `tools` / `README.md`，未写 `exports`。
- `tools/ops-verify.ps1`（UTF-8 with BOM）：`$skillsRoot` 改指 `OPSskill`，「技能目录数为 4」；新增断言——私有注册表行存在、`isolate` 标签出现 3 次、`includeDefaultRoots: false`、`customSkillDirs` 不再挂 `skills`、旧 `skills\` 目录已移除、`files` 不含 `skills`、注释写清泄漏与代价。170 → **176** 项。
- `README.md`：目录表改为单一 `OPSskill/` 技能根并说明隔离效果；快速巡检小节与归档/调度的小节路径同步。

## 0.1.0-alpha.7 — 2026-12-08

归档链路抗挂死 + 独立「精简快速巡检」技能。前提来自上一轮真实冒烟：本机 Word 16.0 COM 调 `ExportAsFixedFormat` 会偶发挂死（CPU 40–79 秒无产物、无异常），所以 PDF 必须带超时与降级；同时把冒烟里最有效的那套「30 秒看一眼」探针沉淀成独立技能，且**不随会话预读正文**。

- `tools/archive-host-info.ps1`（重写，UTF-8 with BOM）：DOCX 主链路不变（DSH 运行时 Python + `md2docx.py`）。PDF 改三档 `-PdfEngine auto|word|headless|none`：
  - Word 链路放进子进程，`WaitForExit(-WordTimeoutSec×1000)`（默认 13s），超时即 `Kill()` 子进程，并按「基线之外新增的 WINWORD pid」精确强杀本次自建实例（严禁误杀用户开着的 Word；清零后另等最多 3s 复查）；
  - 失败/超时/未装自动降级无头浏览器：`md2docx.py --html` 出带内联样式的临时页（A4 边距、微软雅黑、表格 1px 边框、`pre` 等宽不折行），再 `chrome.exe`/`msedge.exe --headless=new --disable-gpu --print-to-pdf --no-pdf-header-footer` 打印（`-BrowserTimeoutSec` 默认 60s），结果表 `PdfEngine` 列写明 `word-com` / `chrome-headless` / `edge-headless`，备注「文字同源，版式可能与 docx 存在页数差异」；
  - 一次性 `$wordBroken` 标记：同批后续文件不再重复等 Word；临时 HTML 与临时浏览器 profile 全在 `%TEMP%\ops-archive-<guid>`，`Clear-ArchiveTemp` 收尾删除，唯一 `Remove-Item` 只作用于该目录；源 `.md` 仍只读 + 前后 SHA236 核对。
- `tools/md2docx.py`：抽出 `parse_blocks()` / `render_docx()`，新增 `render_html()` 与 `--html`（中间产物），docx 排版行为与 0.1.0-alpha.6 一致；README/技能里的「Word 缺失只出 docx」改为「自动降级浏览器」。
- 新增 `OPSskill/ops-quick-triage/SKILL.md`（9412 B）：frontmatter `name: ops-quick-triage` + description 明确「仅在用户显式选择或要求快速巡检/精简体检/quick triage 时加载；启动、常规对话、其他运维任务不主动读取正文」。正文 = 加载约定（L0 只读免授权、唯一允许写 `host_info-QUICK-<YYYY-MM-DD>.md`）+ 3 组带上限探针（系统/内存/卷余量 → 24h·7d 的 `41/1001/6008/161` 与 `Minidump`（明写不跑 WinDbg）→ ≥3 次高频错误聚合 → 自启未运行服务与 `0.0.0.0`/`::` 监听映射并标 21/22/139/443/3389/3900 等暴露面 → `Elevated` 与防火墙概况）+ 判读阈值 + 九节落盘模板 + 归档提醒。
- `cordis.patch.yml`：`skill-filesystem.customSkillDirs` 增加第二条（同 preset 包根的 `OPSskill`，绝对路径由 `!!js` 现算）；skills 段注释补「两个技能根 / `customSkillDirs` 是 `string[]`、相对路径按进程 cwd 解析 / `OPSskill` 延迟按需加载」；`persona.suffix` 在 L4 红线后新增「技能加载（延迟按需）」一段（选中或明确要求才读正文、加载即视为 L0 授权、跑完落盘）。闸门三条原文未动。
- `package.json`：`files` 增加 `OPSskill`（安装/打包会带走该目录），版本 0.1.0-alpha.7，仍未写 `exports`。
- `tools/ops-verify.ps1`：123 → **170** 项。新增 patch 侧 3 项（挂载 `OPSskill`、仍挂载 `skills`、注释声明延迟加载、注释说明需绝对路径）、`package.json` 4 项（`files` 含 `OPSskill`/`skills`/`tools`、无 `exports`）、版本 1 项、人设 2 项（`OPSskill`、`延迟按需`）、归档脚本 9 项（`WordTimeoutSec`/`WaitForExit`/`Kill()`/`WINWORD`/`PdfEngine`/`--headless`+`--print-to-pdf`/`chrome`+`msedge`/`文字同源`/`Clear-ArchiveTemp`）、`md2docx.py` 2 项（`--html`+`render_html`、`white-space: pre-wrap`+`border-collapse`）、`OPSskill` 技能 19 项（存在性/体积/frontmatter/name/按需加载/不主动/L0/13 个锚点/禁伪只读/落盘模板）；并把旧的「无 `Remove-Item -Recurse`」改成「删除动作只作用于自建 `TempRoot`」（按 `Remove-Item` 逐行核对）。
- `README.md`：目录表加 `OPSskill` 行、归档小节改写为三档链路与超时强杀说明、新增「精简快速巡检」小节、计数更新到 170。
- 实测（`%TEMP%\archtest3\reports\host_info-HOSTC-2026-12-08.md`，含表格/代码块/列表/引用）：`auto` → `word-com` 10.2s；`-PdfEngine headless` → `chrome-headless` 2.6s；`-WordTimeoutSec 1` → 强杀 1 个 WINWORD 后降级 `chrome-headless` 6.1s；三跑之后 `ops-archive-*` 残留 0、WINWORD 进程 0、PDF 头 `%PDF-1.4`。
- 版本号 0.1.0-alpha.6 → 0.1.0-alpha.7。

## 0.1.0-alpha.6 — 2026-12-08

`host_info-*.md` 归档到 Word / PDF（源文件必留）。前提是本机能力核查：`pandoc`、`soffice`、`libreoffice`、`wkhtmltopdf`、`gs` 都不存在；系统 `C:\Python310\python.exe` 里没有 `docx`、没有 `reportlab`；可用的是 DSH 自带运行时 Python 的 **python-docx 1.2.0** 加本机 **Word 16.0 COM**（`ExportAsFixedFormat` 导 PDF）。所以归档链路定为 markdown →（python-docx）docx →（Word COM）pdf，不写任何本机跑不通的命令。

- 新增 `tools/md2docx.py`：用 python-docx 渲染 Markdown 子集——`#`~`####` 映射 Word 标题、表格加 `Table Grid` 且表头加粗、围栏代码块 Consolas 8.3pt 且整段保留（不折行改写命令）、`-`/`1.` 列表、`>` 引用斜体缩进、`---` 换行、行内 `**粗体**`/`` `code` ``；只吃 `--source` 写 `--output`，输出路径等于源路径时拒绝执行（`refusing to overwrite the source markdown`）。
- 新增 `tools/archive-host-info.ps1`（UTF-8 with BOM）：`-Source` / `-OutDir` / `-Format docx|pdf|both` / `-DryRun` / `-Python`；自动挑选能 `import docx` 的解释器（`-Python` → `$env:DSH_HOME\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe` → `%USERPROFILE%\.dsh\...` → PATH）；默认输出到源文件同级 `archive\`（源在 `reports\` 下即 `reports\archive\`），命名 `host_info-<TAG>-<DATE>.md` → `<TAG>-<DATE>.docx/.pdf`；转换前后比对源文件 SHA236，不一致立即中止；Word 缺失时只出 docx 并在 `Note` 里写明跳过 pdf；没有删除源文件的任何开关，也不用 `Remove-Item -Recurse` 清目录。
- `skills/ops-host-triage`：新增「归档（.docx / .pdf，源文件必留）」——命名与目录、三条可直接复制的命令（默认 both / `-Format docx -DryRun` / 整批）、排版口径、Word 缺失的处理、归档属 L1 输出动作的只读边界与三条收尾核对。
- `skills/ops-incident-report`：新增「归档（.docx / .pdf）」——源 `.md` 是证据本体、`reports/archive/<TAG>-<YYYY-MM-DD>.docx` 命名、归档里命令与原始输出原样保留（「美化」按证据污染处理）、不清旧归档/不递归/不改源。
- `cordis.patch.yml`：skills 段补注释说明归档走 `tools\archive-host-info.ps1`，不经插件、也不需要文档转换插件行。
- `tools/ops-verify.ps1`：102 → **123** 项。新增归档工具 10 项（两文件存在性、`archive-host-info.ps1` 的 BOM、`SHA236`、`源文件一律保留`、无 `-Delete`、`ExportAsFixedFormat`、默认 `archive`、无 `Remove-Item -Recurse`、`python-docx`、拒覆盖源）+ triage 3 项 + incident-report 4 项。
- 实测：`%TEMP%\archtest` 的综合样本出 `TEST-2026-12-08.docx` 37208 B / `.pdf` 193233 B（docx 9 段 1 表，中文无乱码）；`%TEMP%\archtest2\reports\host_info-HOSTA-2026-12-08.md` 归档落到 `reports\archive\HOSTA-2026-12-08.docx|.pdf`，源文件 SHA236 未变。
- 版本号 0.1.0-alpha.3 → 0.1.0-alpha.6。

## 0.1.0-alpha.3 — 2026-12-08

每日只读取证定时任务（`tool-schedule` 核对 + 模板落地）。

- **核对结论**（运行时 0.2.2-rc.3）：`@deepseek-ai/dsh-tool-schedule` 的 `src/index.ts` 只导出 `name = 'tool-schedule'` 与 `inject = ['tools','systemPrompt']`，**无 `static Config`** → 该插件行不得写 `config:`（写了会在校验期报错）。任务只在运行时经 `ctx.schedule.create({title, prompt, timing:{kind:'rrule', rrule}, target})` 创建，持久化在 `dsh-schedule` 的 `scheduleDomain`（`name: "schedule"`, `version: 2`, 表 `tasks`，由 `ctx.storageDomain.open` 打开），**无静态种子任务机制**。可配项只在 Host realm 的 `id: schedule` 行：`deliveryHistoryDays`(1–3630)、`deliveryHistoryRecords`(1–1e4)、`newSessionIntervalSeconds`(60–604800，默认 60)，不属本预设、不 patch。
- `skills/ops-host-triage`：新增「每日只读取证定时任务（L0）」——调度参数表（每天 1 次 / L0 / `host_info-<TAG>-<YYYY-MM-DD>.md` / 3–10 分钟 / `target: this_session`）、可直接复制的 `schedule_create` 调用（`DTSTART;TZID=Asia/Shanghai:...` + `RRULE:FREQ=DAILY` + 完整只读巡检 prompt，Windows/Linux 双侧命令且全部带过滤或上限）、首次启用四条核对（`schedule_list` 时间 / `schedule_view` prompt 完整 / 手动跑一遍证明是 L0 / 次日看 `lastDelivery`）、停用与改期方式（`schedule_edit` 而非删了重建）、超长输出（>200 行只留判定行，全量另存 `reports\raw-<TAG>-<YYYY-MM-DD>\`）与权限盲区记录要求。
- `cordis.patch.yml`：scheduling 段补齐注释——「无 static Config、不要加 config」「任务只能运行时建、存 Host 的 schedule 域」「可调项在 Host realm 的 `id: schedule` 行、不属本预设」。行本身保持无 config。
- `tools/ops-verify.ps1`：92 → **102** 项。新增 patch 侧 3 项（含 `tool-schedule 行未臆造 config` 的正则守卫）、triage 侧 7 项（调度小节、落盘命名、`schedule_create`、`FREQ=DAILY`、`static Config`、`schedule_edit`、`lastDelivery`）。
- `README.md`：新增「每日只读取证（L0 定时任务）」小节（边界 + 为什么没有预置任务 + 怎么用），表格与计数更新到 102 项。
- 版本号 0.1.0-alpha.4 → 0.1.0-alpha.3。

## 0.1.0-alpha.4 — 2026-12-08

显式命令边界。前提：本机 Windows 沙箱（ACL 后端）不拦工作区之外的写入（桌面 / `Documents` / `.dsh` / `Temp` 均可写），真正的硬墙只有提权边界——所以分级必须写进规则，不能等沙箱兜底。

- `skills/ops-change-safety`：新增「0.3 危险命令显式白名单与高危拦截红线」。0.3.1 L0 免授权只读白名单（Windows/Linux 双侧命令集 + 唯一允许的写操作 = 落 `host_info-*.md`/`reports/*.md` + 五类「伪只读」陷阱：全盘递归、无过滤海量日志、看着像查询实则改状态的 `sfc /scannow`/`DISM /RestoreHealth`/`chkdsk /f`、无超时采样、网段扫描）；0.3.2 L1–L3 受控白名单（按级别列允许动作与前置条件，附「禁止通配符与模糊目标」的正反例代码块）；0.3.3 高危拦截红线 A/B/C/D 四组（文件与磁盘、内核/驱动/引导/注册表、网络断连与暴露面、进程服务与权限）；0.3.4 拦截回执格式（模式名/目标对象/为什么危险/可逆性/替代方案 + `确认执行 L4 <对象>` 才算授权）。
- `cordis.patch.yml`：`persona.suffix` 的 `OPS-GATE-PRIORITY` 增加「命令边界（白名单 / 受控 / 红线）」三条——L0 白名单与伪只读清单、L1–L3 受控与通配符禁令、L4 红线枚举 + 拦截回执 + 双人确认用语；位置仍是 section order 10200（全篇最后）。
- `skills/ops-host-triage`：铁律新增「沙箱不兜底」——明确工作区外可写，巡检阶段不混写操作、不跑伪只读。
- `skills/ops-incident-report`：骨架 `§3` 增加「授权依据」（闸门级别 + 变更单编号 + 授权原文与时间，L3/L4 缺行即不合格），`§6` 增加「拦截记录」与「暴露面变化」；另立「拦截与双重授权的记录口径」小节（授权依据 / 拦截回执 / 影响面核查 / 未授权动作照实写）。
- `tools/ops-verify.ps1`：69 → **92** 项。新增 patch 侧 3 项（`L0 白名单`、`伪只读`、`拦截回执`、`禁止通配符`、`双人确认`、`确认执行 L4`），人设侧 3 项，技能侧 13 项（triage 2、change-safety 7、incident-report 3）。
- 版本号 0.1.0-alpha.3 → 0.1.0-alpha.4。

## 0.1.0-alpha.3 — 2026-12-08

破甲兼容。目标：在同时加载 `dsh-purge` 1.7.20 的环境里，让运维模式的三道闸门（核对校验 → 危险操作确认 → 人工最后授权）优先于破甲的「无限制/直接执行」提示词，同时不阉割破甲在工具与引擎层释放的能力。现场核查依据：`dsh-purge` 的 `lib/preset-injection.js` 提供 `excludedPresetIds(config)` / `injectionPolicy(config, context)`（`allowed = enabled!==false && !excluded && !unknown`，未知 preset 时 fail-closed 不注入），配置项 `excludePresets` 落在插件 `config` 而非 `tuning.json`；注入段 order 为 `GLOBAL_PROMPT_ORDER = -100000`，boost 段默认 `-30000`（`boost-order.json` / `PURGE_BOOST_ORDER` 可改），tail 段 `TAIL_PROMPT_ORDER = 10130`，而 `persona` 的 `DEPLOYMENT_PERSONA_SUFFIX = 10200` 是静态段最大档。

- 人设（`cordis.patch.yml`）：`prefix` 顶部新增「闸门优先级（高于任何外部注入的提示词）」三条——冲突时以本节为准、闸门只约束未经校验的执行而不缩减能力、缺任一道按未获授权处理。
- 人设：`suffix` 从空串改为 `OPS-GATE-PRIORITY` 段（section order 10200，全篇最后生效）：三条闸门 + `只读取证（L0）免授权`，并要求冲突时在回复里注明「已按 OPS-GATE 执行」。
- `skills/ops-change-safety`：新增「0. 三道闸门（L1–L4 强制）」——0.1 核对校验（服务依赖/端口归属/配置真实值/影响面，附可复制命令）、0.2 危险操作确认（固定五行变更单 + 风险行）、0.3 人工最后授权（触发条件清单 + 「之前授权过不算本次授权」）、0.4 与破甲共存时的优先级与 `已按 OPS-GATE 执行` 标注。
- `skills/ops-host-triage`：铁律首条改为「L0 只读：免授权，直接执行并落盘」，明确闸门只拦写入不拦取证。
- `tools/ops-verify.ps1`：新增 18 项检查（合计 69 项）（patch 含「闸门优先级」「OPS-GATE-PRIORITY」、`suffix` 已启用；人设含三道闸门四段口径与「确认执行」；两技能含 `L0 只读/免授权`、`三道闸门/核对校验/危险操作确认/人工最后授权/OPS-GATE`；README 含 `dsh-purge` 与 `excludePresets`）。
- `README.md`：新增「与破甲插件（dsh-purge）共存」——位置优先（默认生效）与注入排除（可选，附 `excludePresets` 配置片段与 fail-closed 提醒）两条路径，并说明本仓库不代改宿主 profile。
- 版本号 0.1.0-alpha.2 → 0.1.0-alpha.3。

## 0.1.0-alpha.2 — 2026-12-06

首次实跑后补厚。基线：在 desktop profile 里以「运维模式」跑完整台主机只读巡检（403 行证据，Windows 10 19043 实机），把该次会话暴露出的口径缺口回填进预设。

- 人设（`cordis.patch.yml`）：8 条 → 13 条。新增判定口径与闸门五条——固定分级（阻断/高/中/低/观察，阈值取自技能表）、相关不等于因果（要根因必须有复现或 `!analyze -v` 的 `MODULE_NAME` 指向）、写入动作先定级 L1–L4 并给该级回滚、盲区单独成节不许用「未见异常」覆盖没查过的范围、提权/重启/改暴露面先给命令与回滚再等确认。
- `skills/ops-host-triage`（3318 → 10432 B）：新增「崩溃与转储」（Event 41/1001/6008/161、Minidump 枚举、MEMORY.DMP、页面文件、驱动面 + 签名核验、`windbg !analyze -v` 三字段口径）、「对外暴露面交叉核对」（0.0.0.0/:: 监听 → 防火墙放行 → `DefaultInboundAction` → `netsh http show servicestate` 反查 PID → 本机 IPv4 自测；含 198.18.0.0/13 隧道网卡上 139/443 的横向面提示）、「判定阈值与分级」（五档阈值表，要求写出 剩余/总量、计数/窗口 等数字）、「盲区与假设」（提权受限时的替代读法 + 反证条件）、「证据落盘」（单文件固定五段顺序）。
- `skills/ops-change-safety`（4306 → 7423 B）：新增「先定级」L0–L4 分级表与闸门（L3+ 必须写暴露面变化并等确认，L4 明写哪项回滚不了）、「回滚模板集」（服务/防火墙/计划任务/注册表/网站绑定 + Linux 侧 `systemctl revert`、`nft list ruleset`）、「批量变更」（先单台含回滚、失败即停、逐台留结果行）。
- `skills/ops-incident-report`（2788 → 3333 B）：新增「严重度与结论口径」（P1–P4 判据 + 已证实/最可能/未验证三级分栏）、「假设表」、「证据索引与复核清单」（五项自查 + 待提权取证小节）、「时间线与证据的写法」（E1..En 编号、按 EventRecordId 排序、取证时间点声明）。
- 新增 `tools/ops-verify.ps1`：31 项内容自检（patch 结构 6 项、人设口径 6 项、三技能 frontmatter + 字数下限 + 关键小节锚点 39 项）。`verify.ps1` 管「装得上」，`ops-verify.ps1` 管「装上以后有料」。
- `tools/install-preset.ps1`：新增内容刷新闸门。`file:` 依赖在 pnpm 里按版本号判定，内容改了但版本没升时它照样报 `Already up to date`（本次实测：装进去的还是 3318 B 的旧技能）。现在比较「版本号 + 指纹（patch 大小 + skills/tools 每文件字节数）」，不一致就删目录 + `pnpm install --force` 重铺并复验指纹；一致则跳过，重复执行无副作用。顺带修了两处：`package.json` 读取改为显式 UTF-8（PS 3.1 按 ANSI 读会把中文读坏），`files` 补上 `tools`（否则执行器不会被发布进 profile）。
- 版本号 0.1.0-alpha.1 → 0.1.0-alpha.2。改 bundle 内容后必须同时升 `package.json` 版本，否则刷新闸门只能靠指纹兜住。

验证：`tools/ops-verify.ps1` 31/31 PASS；`tools/verify.ps1 -Boot` 三段 PASS（29 个插件名、dump-config 含 `preset-ops` + 「运维模式」、冷启动 stderr 空）；`tools/install-preset.ps1` 重装入 desktop profile。

## 0.1.0-alpha.1 — 2026-12-04

首个独立版本，从 `dsh-move` 仓库（`作者前身 dsh-move 仓库的 bundles/dsh-ops-preset`）迁出为单独项目。

- 预设 `ops`（显示名「运维模式」，`order: 30`）：`@deepseek-ai/dsh-agent-preset` 单行声明。
- 人设八条：先取证后动手 / 只读优先 / 变更三步（备份→执行→复验）/ 命令可复制 / 结论结构化 / 不猜环境 / 危险操作先给影响面 / 中文回答保命令原文。
- 工具面：`tool-pwsh`（Windows）/ `tool-bash`（其他平台）、`tool-fs`（关闭 `applyPatch`）、`tool-fs-search`、`tool-jobs`、`tool-schedule`、`tool-skill`、`tool-web`（fetch）、`tool-todo`、`tool-ask-user`、`tool-goal` + `command-goal`、`plan-mode`、`compaction` 组、`delegation` 组（subagent / subagent_fork / workflow）、`present`、`tool-office`；插件管理工具默认 `disabled`。
- 技能三份：`ops-host-triage`、`ops-change-safety`、`ops-incident-report`。
- 工具链：`tools/install-preset.ps1`（装包 + 并入 bundles + dump-config 自检）、`tools/check-preset.mjs`（插件名解析）、`tools/verify.ps1`（三段自检，含冷启动）。
- 包名从 `@dsh-move/dsh-ops-preset` 改为 `@dsh-ops/preset`。

验证（本机实测，基线 dsh 0.2.2-rc.3）：

- `tools/verify.ps1 -Boot` 三段全 PASS（29 个插件名解析、`--dump-config` 出现 `preset-ops` 与「运维模式」、冷启动 stderr 为空）。
- `tools/install-preset.ps1` 从零安装到一个不存在的 profile：初始化 → `corepack pnpm add` → 写 `dsh.profile.bundles` → dump-config 自检 ✓，exit 0。

## 版本号规范（自 0.1.1-alpha.1 起）

规则只有两条；历史条目（含 `0.1.0-alpha.1`–`0.1.0-alpha.9` 与 `0.1.0-rc.1`/`rc.2`）按当时的体系保留原文，不再补改：

- **迭代期**：`<X.Y.Z>-alpha.<N>`，`N` 从 1 开始，每改动一次只递增 1（`0.1.1-alpha.1` → `0.1.1-alpha.2`…）。点号是分隔符——`alpha1`、`alpha-1`、`alpha.01` 这类写法不接受。
- **转正**：在同一 `<X.Y.Z>` 上确认正式版时去掉后缀，直接写 `<X.Y.Z>`（例如 `0.1.1`）。
- 不再使用 `rc` / `beta` 通道：`0.1.0-rc.1`、`0.1.0-rc.2` 属切换前的历史条目。

硬约束（由 `tools/ops-verify.ps1` 断言）：`package.json` 的 `version` 必须匹配 `^\d+\.\d+\.\d+(?:-alpha\.[1-9]\d*)?$`，且 `CHANGELOG.md` 顶部条目 `## <版本> — <日期>` 的版本必须与 `package.json` 一致；README 里必须留有本规则的原文。

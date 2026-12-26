# 交接文档（HANDOFF）— dsh-ops-preset / 运维模式

> 本文是项目过程中的交接记录，已按发布要求**去本机化**：路径一律写作占位符（`<repo>` / `<DSH_HOME>` / `<DSH 安装目录>` / `<便携版根>` / `<profile>`）。
> 仓库内脚本一律按自身位置或环境变量解析路径（见 `README.md`「安装」「自检」两节），因此本文不构成任何“必须放在某盘某目录”的要求。

写给下一个会话：读完这一份就能接着干，不需要翻上一个会话的历史。

- 仓库根：`<repo>`（独立 git 仓库）
- 前身：作者另一个私有仓库中的初版（包名曾为 `@dsh-ops/preset`，属历史名，已改名到 `dsh-ops-preset`）
- 版本：`0.2.0-alpha.4`（代码基线 `6e5d458`；上一版 `0.2.0-alpha.3`，后续开发版本按 `0.2.0-alpha.5` 推进；阶段 2 基线为 `0.2.0-alpha.1`，当前无 `v0.2.0-alpha.1` 发行版/Tag；预发布编号，规则见 CHANGELOG 末尾「版本号规范」），自检基线 DSH `0.2.2-rc.5`，兼容实测 DSH `0.3.0-rc.5`；`engines.dsh` 声明 `>=0.2.2-rc.5 <=0.3.0-rc.5`。实际已验证版本为 DSH `0.2.2-rc.5` 与 `0.3.0-rc.5`；DSH `0.3.0` 正式版尚未验证，当前不宣称兼容
- 发布边界：阶段 5–12 已在隔离 VM 中按各测试矩阵分批完成 Windows W-01–W-09、Linux L-01–L-11 及补充验证（均未全量 PASS）；DNF/RPM、ZYPP/RPM、RHEL/SUSE、真实非 systemd、ZFS/zpool、Windows 11、Windows Server 2022/2025、WSFC、Hyper-V、真实备份恢复及删除/保留等场景未覆盖或环境阻断；已知 P1 包括 `ops-win-perf-triage` 轻量格式债务、`ops-win-scheduler` T11/T12、`ops-win-backup-recovery` T12；`ops-linux-host-triage`（T01–T18）与 `ops-linux-quick-triage`（T01–T12）独立测试矩阵已于 2026-12-26 建立并在 Ubuntu 24.04.3 LTS 完成首轮只读实测；同日修复 `ops-linux-host-triage` 的 4 项命令边界/脱敏缺口并完成同快照只读回归（T08/T10/T15/T16 及受影响 T17 通过，T01 未重跑完整端到端仍部分通过；矩阵 7 通过/11 部分通过/0 失败、整体仍非全量 PASS，详见两份矩阵 §6/§6.1）；`ops-win-host-triage` D10 已于 2026-12-26 完成静态修复并在 Windows 10 隔离 VM 只读复测通过（同名任务跨 TaskPath 区分、`Arguments` 输出 `<redacted>`、合成哨兵返回 0 命中；仅管理员 PS5.1、合成禁用任务，未覆盖标准用户/真实敏感参数/Win11/Server）；2026-12-27 对 `ops-linux-quick-triage` 完成补充只读实测并修复 T05（聚合剔除 PID、按 ≥3 过滤）与 T06（运行服务与 established 连接计数排除表头/图例）；相关 2 项回归断言完成（3007 项），同快照 Ubuntu 24.04.3 LTS VM 只读复测通过并回填矩阵（T03/T05/T06/T10 通过，其余 8 项部分通过，整体仍非全量 PASS，见 `docs/linux-quick-triage-test-matrix.md` §6.2）；2026-12-27 对 `ops-linux-package-manager` T05 与 `ops-linux-backup-recovery` T07 先完成只读前检/基线补测（见对应矩阵 §8.2），随后在同一快照隔离下完成受控演练：T05 以合成本地包完成安装/升级/降级/移除/备份重装、回滚与复验（通过（受控演练），见 `docs/linux-package-manager-test-matrix.md` §8.3）；T07 以合成 tar/OpenSSL 完成损坏归档、目标满、挂载丢失、权限拒绝、锁冲突、保留清理、加密往返与实际恢复演练（维持“通过（受限）”；真实备份引擎、真实内核 I/O 错误与生产数据恢复未覆盖，见 `docs/linux-backup-recovery-test-matrix.md` §8.3）；2026-12-27 对 Windows 剩余 P1 完成只读预检：`ops-win-scheduler` W-P1-01 T11/T12 与 `ops-win-backup-recovery` W-P1-02 T12 均仅记为「部分通过（只读预检）/ 完整用例未执行」（实际快照 `pre-win-update-rescue`，已恢复并关闭 VM；无新增 SKILL 执行缺陷；见 `docs/win-scheduler-test-matrix.md` §8.3、`docs/win-backup-recovery-test-matrix.md` §8.3）；后续待测/待修：W-P1-01 的 L1–L4 提案、真实人工授权、任务 XML 备份/恢复与清理，W-P1-02 的故障注入、真实恢复/回滚、保留与加密策略，`ops-win-perf-triage` 轻量格式债务，以及 Linux 软件包 T04/T10/T13/T14、备份 T07 的真实备份引擎/内核 I/O 错误/生产恢复等未覆盖或受限项；Windows 11、Server 2022/2025、WSFC、Hyper-V、标准用户、Operational 事件、外部可读备份目标、RHEL/SUSE、真实非 systemd、ZFS/zpool 等环境边界保持不变；测试矩阵历史版本头保持原样
- 0.2.0-alpha.4 发布说明：本版无全量 PASS 矩阵；约 18/40 份早期技能仍有统一 12 节/G0–G8/8 状态模板债，15/40 份技能无独立测试矩阵（模板/矩阵债，不构成覆盖结论）；已知 P1 与环境边界见上；发版后后续开发版本按 `0.2.0-alpha.5` 推进。
- 一句话：给 DSH 加「运维模式」的 **声明式 patch + 轻量运行时 profile bundle**，原生 dsh 与 dsh-move 便携版通用。

---

## 1. 现在有什么（可直接验收）

| 产物 | 路径（相对仓库根） | 大小 |
|---|---|---|
| 预设声明 | `cordis.patch.yml` | 26.0 KB |
| 包声明 | `package.json` | `dsh-ops-preset`，`dsh.bundle.patch → ./cordis.patch.yml` |
| 技能（common） | `OPSskill/common/ops-change-safety/SKILL.md` | 20.8 KB |
| 技能（common） | `OPSskill/common/ops-incident-report/SKILL.md` | 7.7 KB |
| 技能（common） | `OPSskill/common/ops-bug-triage/SKILL.md` | 15.7 KB（只读诊断 + 强制脱敏导出 Bug 反馈） |
| 技能（common） | `OPSskill/common/ops-tool-selfcheck/SKILL.md` | 工具自检（L0 只读：仓起手核对 / 防压缩复检 / 缺口两分支） |
| 工具契约 | `settings/tool-selfcheck.json` | 13 分类 / 40 条（39 固定 + 动态 `cua_run_code`） / `excluded` 两条（单一数据源） |
| 工具自检入口 | `lib/toolcheck.js` + `lib/toolcheck-core.js` | patch 条目 `ops-toolcheck`，注册只读工具 `ops_tool_snapshot` |
| 技能（win） | `OPSskill/win/ops-win-host-triage/SKILL.md` | 21.2 KB |
| 技能（win） | `OPSskill/win/ops-win-quick-triage/SKILL.md` | 6.0 KB |
| 技能（win） | `OPSskill/win/ops-emulator-vmm-bsod/SKILL.md` | 11.8 KB |
| 技能（win） | `OPSskill/win/ops-win-sysdisk-clean/SKILL.md` | 18.2 KB（单系统盘扫描 + S0–S3 清理，阶段一；强制深度/数量/超时上限与重解析点保护） |
| 技能（win） | `OPSskill/win/ops-win-fulldisk-clean/SKILL.md` | 21.2 KB（全盘画像 + 跨盘清理，系统盘清理的附属；强制深度/数量/超时上限与重解析点保护） |
| 技能（win） | `OPSskill/win/ops-win-adware-audit/SKILL.md` | 17.0 KB（普惠：流氓清道夫） |
| 技能（win） | `OPSskill/win/ops-win-newpc-check/SKILL.md` | 14.9 KB（普惠：新机验机；BitLocker 恢复密码仅输出存在性/长度，不回显明文） |
| 技能（win） | `OPSskill/win/ops-win-process-provenance/SKILL.md` | 进程溯源（L1–L5 只读来源分级，不结束进程） |
| 技能（win） | `OPSskill/win/ops-win-service-provenance/SKILL.md` | 服务溯源（S1–S5 只读归属与依赖，不改服务） |
| 技能（win） | `OPSskill/win/ops-win-task-provenance/SKILL.md` | 任务计划程序追源（T1–T5 只读触发链 / 活跃关联，不禁用、不删除、不修改任务） |
| 溯源采集器 | `tools/win-provenance.ps1` + `tools/win-provenance-helper.cs` | 只读进程 / 服务 / 计划任务（`-Mode Task`）/ 网络采集，唯一路径去重验签、家族折叠、任务 XML 解析与 ComHandler 解析；统一脱敏命令行、动作参数、任务 XML 与 JSON 输出 |
| 技能（win） | `OPSskill/win/ops-win-net-rescue/SKILL.md` | 12.7 KB（普惠：上网急救） |
| 技能（win） | `OPSskill/win/ops-win-perf-triage/SKILL.md` | 14.5 KB（普惠：卡顿揪凶；物理盘延迟/IOPS/队列与进程 I/O 关联；结束/重启进程风险对齐 ops-win-process-manager） |
| 测试矩阵 | `docs/win-perf-triage-test-matrix.md` | Windows 10/11 性能揪凶独立测试矩阵（T01–T12；2026-12-25 Windows 10 隔离 VM W-01 以管理员 PS5.1/PS7.5 双跑，部分完成、未全量 PASS；非管理员、多物理盘、Windows 11/Server 未执行） |
| 技能（linux） | `OPSskill/linux/ops-linux-host-triage/SKILL.md` | 20.9 KB（14 维；D13 `dnf --cacheonly`、D2/D14 可执行 `redact`、向四项 P1 主责技能深挖交接） |
| 技能（linux） | `OPSskill/linux/ops-linux-quick-triage/SKILL.md` | 7.4 KB（5 组快检；向四项 P1 与容器/存储/调度/备份四项 P2 主责技能深挖交接） |
| 技能（linux） | `OPSskill/linux/ops-linux-net-rescue/SKILL.md` | 54.3 KB（Linux 网络急救，G0–G8 / 8 状态 / L0–L4，阶段8 补 NTP 后端只读取证与服务管理交接，0.2.0-alpha.2；2026-12-25 L-08 对 T13 做 timesyncd 实机与合成条件夹具只读补证，chrony/ntpd 真实环境未执行） |
| 测试矩阵 | `docs/linux-net-rescue-test-matrix.md` | 19.4 KB（Ubuntu 24.04.3 Server 隔离 VM，T01–T13；T01–T12 既有实测、T13 为 2026-12-25 新增；L-08 完成 T13 timesyncd 实机与合成条件夹具只读补证，chrony/ntpd 真实环境未执行，T13 部分通过、非完整 PASS） |
| 技能（linux） | `OPSskill/linux/ops-linux-service-manager/SKILL.md` | 67.5 KB（Linux 服务管理，12 节 / G0–G8 / 8 状态 / L0–L4 / 25 条误判；阶段8 补环境脱敏、账户/锁定核对与非 systemd 边界，0.2.0-alpha.2）；2026-12-25 L-09 T13/T14 补测（T13 通过、T14 部分通过，实际快照偏差见矩阵 §4） |
| 测试矩阵 | `docs/linux-service-manager-test-matrix.md` | 21.2 KB（Ubuntu 24.04.3 Server 隔离 VM，T01–T14；T01–T12 既有实测；2026-12-25 L-09 完成 T13/T14 补测（T13 通过、T14 部分通过，实际快照偏差见 §4；整体未全量 PASS）） |
| 技能（linux） | `OPSskill/linux/ops-linux-disk-clean/SKILL.md` | 53.4 KB（Linux 磁盘清理，12 节 / G0–G8 / 8 状态 / L0–L4 / C0–C3/X / 27 条误判；阶段8 补日志轮转证据、根上限统一与发行版边界，阶段10 补 container/storage/scheduler/backup P2 深挖交接，0.2.0-alpha.2；2026-12-25 L-10 在 Ubuntu 24.04.3 Server 隔离 VM 完成 T13/T14 部分只读补测（均部分通过）、T15 静态通过，整体未全量 PASS，见矩阵 §8） |
| 测试矩阵 | `docs/linux-disk-clean-test-matrix.md` | 27.1 KB（Ubuntu 24.04.3 Server 隔离 VM，T01–T15；T01–T12 既有实测、T13/T14 为 2026-12-25 新增并完成部分只读补测（均部分通过），T15 静态通过、未动态执行；2026-12-25 L-10 实际快照 `pre-disk-clean-20261220T003125Z`，整体未全量 PASS，见矩阵 §8） |
| 技能（linux） | `OPSskill/linux/ops-linux-perf-triage/SKILL.md` | Linux 性能揪凶（`Linux性能揪凶.skill` / `LinuxPerfTriage.skill`，`ops-linux-perf-triage`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；T01–T12 于 Ubuntu 24.04.3 Server 动态只读执行（含部分通过/未执行/环境偏差），T11/T12 静态走查 |
| 测试矩阵 | `docs/linux-perf-triage-test-matrix.md` | Linux 性能揪凶的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T12，G0–G8、8 状态、预算/截断、脱敏、L0–L4 闸门、备份回滚/复验；2026-12-25 T01–T12 已动态实测，T02/T04 部分通过、T05 NOT-RUN、T11/T12 静态走查，实际快照偏差见 §8） |
| 技能（linux） | `OPSskill/linux/ops-linux-process-manager/SKILL.md` | Linux 进程管家（`Linux进程管家.skill` / `LinuxProcessManager.skill`，`ops-linux-process-manager`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；T01–T12 于 Ubuntu 24.04.3 Server 动态只读执行（T08 部分通过；T01/T02/T06 有环境或夹具限制，T11 合成 runner，T12 静态走查） |
| 测试矩阵 | `docs/linux-process-manager-test-matrix.md` | Linux 进程管家的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T12，G0–G8、8 状态、预算/截断、脱敏、L0–L4 闸门、备份回滚/复验；2026-12-25 T01–T12 已动态只读执行，T08 部分通过，实际快照偏差见 §8） |
| 技能（linux） | `OPSskill/linux/ops-linux-package-manager/SKILL.md` | Linux 软件包管家（`Linux软件包管家.skill` / `LinuxPackageManager.skill`，`ops-linux-package-manager`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；新增 DNF/RPM 与 ZYPP/RPM 只读分支（`--cacheonly`/`--no-refresh`、锁/包状态/仓库/更新/补丁/依赖候选，静态设计待对应 VM 验证）；2026-12-25 L-05 已在 Ubuntu 24.04.3 Server 隔离 VM 执行 T01–T04、T06–T09、T11、T12 只读/受控夹具批次（实际快照偏差见矩阵 §8；T04 BLOCKED，整体未全量 PASS；T05/T10/T13/T14 未执行） |
| 测试矩阵 | `docs/linux-package-manager-test-matrix.md` | Linux 软件包管家的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T14；2026-12-25 L-05 已执行 T01–T03/T06–T09/T11/T12 只读/夹具批次，T04 BLOCKED、T05/T10/T13/T14 未执行，实际快照偏差见 §8；T13/T14 为 DNF/RPM 与 ZYPP/RPM 只读分支静态设计） |
| 技能（linux） | `OPSskill/linux/ops-linux-scheduler/SKILL.md` | Linux 定时任务管家（`Linux定时任务管家.skill` / `LinuxScheduler.skill`，`ops-linux-scheduler`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；补非 systemd 边界及向 backup-recovery/container-triage/storage-manager 的深挖交接；T01–T12 于 Ubuntu 24.04.3 Server 动态只读执行（含部分通过/环境阻断），T13 静态未执行 |
| 测试矩阵 | `docs/linux-scheduler-test-matrix.md` | Linux 定时任务管家的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T13，G0–G8、8 状态、预算/截断、脱敏、L0–L4 闸门、备份回滚/复验；T13 为非 systemd 边界与 P2 深挖交接静态设计；2026-12-25 T01–T12 已动态实测，含部分通过/环境阻断，T13 静态未执行） |
| 技能（linux） | `OPSskill/linux/ops-linux-storage-manager/SKILL.md` | Linux 存储管理（`Linux存储管理.skill` / `LinuxStorageManager.skill`，`ops-linux-storage-manager`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；补 zfs/zpool 只读分支、非 systemd 边界及向 container-triage/backup-recovery 的深挖交接；T01–T12 于 Ubuntu 24.04.3 Server 动态只读执行（含部分通过/环境阻断），T13/T14 静态未执行 |
| 测试矩阵 | `docs/linux-storage-manager-test-matrix.md` | Linux 存储管理的 Ubuntu 24.04.3 Server 隔离 VM 测试矩阵（T01–T14，G0–G8、8 状态、预算/截断、脱敏、L0–L4 闸门、备份回滚/复验；T13 为 zfs/zpool 只读分支与 T14 非 systemd/交接静态设计；2026-12-25 T01–T12 已动态实测，含部分通过/环境阻断，T13/T14 静态未执行） |
| 技能（win） | `OPSskill/win/ops-win-service-manager/SKILL.md` | Windows 服务管理，12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 27 条误判，0.2.0-alpha.1 |
| 测试矩阵 | `docs/win-service-manager-test-matrix.md` | Windows 隔离 VM 服务管理故障注入测试矩阵（T01–T12，预置快照与残留清理，动态实测已回填、未全量 PASS） |
| 技能（win） | `OPSskill/win/ops-win-update-rescue/SKILL.md` | Windows 更新急救（`Windows更新急救.skill` / `WindowsUpdateRescue.skill`，`ops-win-update-rescue`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 17 条误判，0.2.0-alpha.1 |
| 测试矩阵 | `docs/win-update-rescue-test-matrix.md` | Windows 10/11 更新故障诊断独立测试矩阵（T01–T12，`pre-win-update-rescue` 快照与清理要求；2026-12-22 在 Windows 10 Enterprise LTSC 2019 隔离 VM 经 vmrun 执行，部分完成、未全量 PASS；Windows 11 未实测，Server 2022/2025 未覆盖） |
| 技能（win） | `OPSskill/win/ops-win-security-audit/SKILL.md` | Windows 安全审计（`Windows安全审计.skill` / `WindowsSecurityAudit.skill`，`ops-win-security-audit`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.1；2026-12-25 W-03 已在 Windows 10 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS）；无 Win11 镜像，Server 2022/2025 未覆盖 |
| 测试矩阵 | `docs/win-security-audit-test-matrix.md` | Windows 10/11 本机安全态势审计独立测试矩阵（T01–T12，G0–G8、8 状态、预算/截断、脱敏、L0–L4 闸门、远程保护/快照恢复；2026-12-25 W-03 在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 执行，部分完成、未全量 PASS；非管理员、Windows 11、Server 2022/2025 未执行） |
| 技能（win） | `OPSskill/win/ops-win-share-acl/SKILL.md` | Windows 共享与 ACL（`Windows共享与ACL.skill` / `WindowsShareAcl.skill`，`ops-win-share-acl`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 28 条误判，0.2.0-alpha.1；含 SMB 连接/映射与凭据冲突/多身份线索（仅非秘密元数据）；2026-12-25 W-04 已在 Windows 10 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS；P0 DEF-W04-01；2026-12-25 已代码修复并在 Windows 10 隔离 VM 复测通过（G1–G4/T02–T05）；整体仍未全量 PASS）；无 Win11 镜像，Server 2022/2025 未覆盖 |
| 测试矩阵 | `docs/win-share-acl-test-matrix.md` | Windows 10/11 共享与 ACL 独立测试矩阵（T01–T14，G0–G8、8 状态、预算/截断、脱敏、凭据冲突只读诊断与清理边界、L0–L4 闸门、远程/快照恢复；2026-12-25 W-04 在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 执行，部分完成、未全量 PASS；P0 DEF-W04-01 已于 2026-12-25 代码修复并在 Windows 10 隔离 VM 复测通过（G1–G4/T02–T05；整体仍未全量 PASS）；非管理员、Windows 11、Server 2022/2025 未执行） |
| 技能（win） | `OPSskill/win/ops-win-process-manager/SKILL.md` | Windows 进程管家（`Windows进程管家.skill` / `WindowsProcessManager.skill`，`ops-win-process-manager`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.1；含句柄/等待链工具盲区与异常进程交接说明；2026-12-25 W-02 已在 Windows 10 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS）；无 Win11 镜像，Server 2022/2025 未覆盖 |
| 测试矩阵 | `docs/win-process-manager-test-matrix.md` | Windows 10/11 本机进程诊断与控制门禁独立测试矩阵（T01–T13，G0–G8、8 状态、预算/截断、脱敏、句柄/等待链盲区、异常进程交接、L0–L4 闸门、远程/快照恢复；2026-12-25 W-02 在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 执行，部分完成、未全量 PASS；非管理员、Windows 11、Server 2022/2025 未执行） |
| 技能（win） | `OPSskill/win/ops-win-scheduler/SKILL.md` | Windows 计划任务管家（`Windows计划任务管家.skill` / `WindowsScheduler.skill`，`ops-win-scheduler`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；含本地账户/SID 核对、按任务过滤事件与 System 通道口径；2026-12-25 W-05 已在 Windows 10 隔离 VM 完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS，见测试矩阵第 8 节）；无 Win11 镜像，Server 2022/2025 未覆盖 |
| 测试矩阵 | `docs/win-scheduler-test-matrix.md` | Windows 10/11 计划任务程序只读诊断与控制门禁独立测试矩阵（T01–T14，G0–G8、8 状态、预算/截断、脱敏、账户/SID核对、任务过滤与 System 事件、L0–L4 闸门、远程/快照恢复；2026-12-25 W-05 已完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS；实际使用 `pre-win-update-rescue`，见测试矩阵第 8 节）；当前无 Windows 11 镜像，Server 2022/2025 未覆盖） |
| 技能（win） | `OPSskill/win/ops-win-storage-manager/SKILL.md` | Windows 存储管理（`Windows存储管理.skill` / `WindowsStorageManager.skill`，`ops-win-storage-manager`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；含事件端过滤、Storage Spaces 通道与坏道 L0 直接证据口径；2026-12-25 W-06 已在 Windows 10 隔离 VM 完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS，见测试矩阵第 8 节）；无 Win11 镜像，Server 2022/2025 未覆盖 |
| 测试矩阵 | `docs/win-storage-manager-test-matrix.md` | Windows 10/11 本机磁盘、分区、卷、挂载、文件系统、SMART / Reliability 与 Storage Spaces 只读取证及变更门禁独立测试矩阵（T01–T14，G0–G8、8 状态、预算/截断、脱敏、事件端过滤与 Storage Spaces 通道、坏道 L0 证据边界、L0–L4 闸门、远程/快照恢复；2026-12-25 W-06 已完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS；实际使用 `pre-win-update-rescue`，见测试矩阵第 8 节）；当前无 Windows 11 镜像，Server 2022/2025 未覆盖） |
| 技能（win） | `OPSskill/win/ops-win-server-triage/SKILL.md` | Windows Server 专项排障（`Windows Server 专项排障.skill` / `WindowsServerTriage.skill`，`ops-win-server-triage`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；Windows Server 2022/2025 的角色分支（AD DS、DNS Server、DHCP、Group Policy、IIS、RDS）只读取证与变更门禁；静态实现，动态测试未执行；未覆盖 Win10/11 桌面、K8s/k3s、Linux 容器、Exchange/SQL 与远程扫描 |
| 测试矩阵 | `docs/win-server-triage-test-matrix.md` | Windows Server 2022/2025 角色分支排障独立测试矩阵（T01–T12；G0–G8、8 状态、预算/截断、脱敏、L0–L4 闸门、远程/快照恢复；静态实现，未执行动态测试） |
| 技能（win） | `OPSskill/win/ops-win-backup-recovery/SKILL.md` | Windows 备份与恢复（`Windows备份与恢复.skill` / `WindowsBackupRecovery.skill`，`ops-win-backup-recovery`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；Windows 10/11 与 Windows Server 2022/2025 的 VSS、备份作业、Windows Server Backup/`wbadmin`、系统还原、卷影副本、备份目标容量与恢复前核验；2026-12-25 W-07 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1、Session 0 完成首轮只读实测（部分完成、未全量 PASS，见测试矩阵第 8 节）；当前无 Windows 11 镜像，Server 2022/2025 与真实恢复未执行 |
| 测试矩阵 | `docs/win-backup-recovery-test-matrix.md` | Windows 10/11 与 Windows Server 2022/2025 备份与恢复独立测试矩阵（T01–T12；G0–G8、8 状态、预算/截断、脱敏、L0–L4 闸门、备份/回滚/复验；2026-12-25 W-07 已完成管理员 PS5.1、Session 0 首轮只读实测（部分完成、未全量 PASS；实际使用 `pre-win-update-rescue`，见测试矩阵第 8 节）；当前无 Windows 11 镜像，Server 2022/2025 未覆盖） |
| 技能（win） | `OPSskill/win/ops-win-cluster-triage/SKILL.md` | Windows Server 故障转移群集排障（`Windows Server 故障转移群集排障.skill` / `WindowsFailoverClusterTriage.skill`，`ops-win-cluster-triage`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；Windows Server 2022/2025 的 WSFC 节点、Quorum/见证、群集网络、群集角色/资源、依赖/失败策略、群集共享卷与事件日志只读诊断，区分 Server Core/Desktop Experience；静态实现，动态测试未执行；Hyper-V/SQL Server/Exchange 应用级恢复不在首批 |
| 测试矩阵 | `docs/win-cluster-triage-test-matrix.md` | Windows Server 2022/2025 WSFC 故障转移群集排障独立测试矩阵（T01–T12；G0–G8、8 状态、预算/截断、脱敏、L0–L4 闸门、远程/快照恢复；静态实现，未执行动态测试） |
| 技能（linux） | `OPSskill/linux/ops-linux-security-audit/SKILL.md` | Linux 安全审计（`Linux安全审计.skill` / `LinuxSecurityAudit.skill`，`ops-linux-security-audit`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；Ubuntu 24.04.3 Server 的账户/组/sudoers、SSH、监听端口、防火墙、SELinux/AppArmor、审计日志、补丁与待重启只读审计；补非 systemd 边界，RHEL/SUSE 仅能力探测且补丁明细交 `ops-linux-package-manager`；2026-12-23 部分动态验证；2026-12-25 L-06 补充 T03/T04 分支并完成 T13 静态复核（真实非 systemd/RHEL/SUSE 未执行，仍非全量 PASS） |
| 测试矩阵 | `docs/linux-security-audit-test-matrix.md` | Linux 安全审计独立测试矩阵（T01–T13；T13 为非 systemd 边界与 RHEL/SUSE 补丁交接静态设计；2026-12-23 部分动态验证（T01/T11/T12 通过）；2026-12-25 L-06 补充 T03/T04 分支与 T13 静态复核（真实非 systemd/RHEL/SUSE 未执行，仍非全量 PASS） |
| 技能（linux） | `OPSskill/linux/ops-linux-backup-recovery/SKILL.md` | Linux 备份与恢复（`Linux备份与恢复.skill` / `LinuxBackupRecovery.skill`，`ops-linux-backup-recovery`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；Ubuntu 24.04.3 Server 的备份任务与调度、目标/容量/保留、LVM/btrfs/ZFS 快照、归档/仓库与增量链、恢复就绪性、故障证据只读诊断；补非 systemd 边界；2026-12-24 已完成首轮隔离 VM 动态验证（实际恢复/删除/保留策略变更未执行）；2026-12-25 L-11 在 Ubuntu 24.04.3 Server 隔离 VM 内以只读 busybox 容器补测 T13（部分通过；真实非 systemd 主机/其他发行版未执行），RHEL/SUSE 仅能力探测 |
| 测试矩阵 | `docs/linux-backup-recovery-test-matrix.md` | Linux 备份与恢复独立测试矩阵（T01–T13；T13 为非 systemd/缺工具/无权限边界（2026-12-25 L-11 已以只读 busybox 容器部分通过，真实非 systemd 主机/其他发行版与空输出未执行）；2026-12-24 已完成首轮隔离 VM 动态验证；实际恢复/删除/保留策略变更未执行） |
| 技能（win） | `OPSskill/win/ops-win-hyperv-triage/SKILL.md` | Windows Server Hyper-V 排障（`Windows Server Hyper-V 排障.skill` / `WindowsHyperVTriage.skill`，`ops-win-hyperv-triage`），12 节 / G0–G8 / 90 秒 / 60 探针 / 8 状态 / L0–L4 / 24 条误判，0.2.0-alpha.2；Windows Server 2022/2025 的 Hyper-V 宿主机/虚拟机、检查点/VHDX/AVHDX、虚拟交换机/网络、Integration Services 与资源限额只读诊断，区分 Server Core/Desktop Experience；Server 2016/2019 与 Win10/11 客户端仅能力探测，VMware/VirtualBox、K8s/k3s/LXC 与客体深度排障不纳入首批；静态实现，动态测试未执行 |
| 测试矩阵 | `docs/win-hyperv-triage-test-matrix.md` | Windows Server 2022/2025 Hyper-V 排障独立测试矩阵（T01–T12；G0–G8、8 状态、预算/截断、脱敏、L0–L4 闸门、Hyper-V 原生导出/回滚/复验；静态实现，未执行动态测试） |
| 安装器 | `tools/install-preset.ps1` | 装包 + 指纹刷新 + 单独安装 UI 包 + 并入 `dsh.profile.bundles` + dump-config 自检 |
| 名字解析检查 | `tools/check-preset.mjs` | 逐个 `resolve(<name>/package.json)`；无参数时自动探测运行时 |
| 四段自检 | `tools/verify.ps1` | 名字解析 / 插件设置行运行时自检 / 组合层 / 冷启动（`-Boot`） |
| 诊断脱敏器 | `tools/redact-diag.ps1` | 用户名 / 路径 / IP / 域名 / Token / 账号一次过替换，`-SelfTest` 21 项，拒绝覆盖输入 |
| 机制笔记 | `docs/design-notes.md` | 预设链路、加工具/加技能/加子模式的方法、版本漂移清单 |
| 沟通深度契约 | `settings/comm-depth.json` | 四档 id / 中文名 / UI 文案 / 策略 / 切换口令 / 读取优先级 / 许愿式收敛 / 闸门继承 |
| 沟通深度说明 | `docs/comm-depth.md` | 键名与值域、兜底与容错、四档示例、阶段二/三衔接 |

模式本身：`id: ops`、显示名 **运维模式**、`order: 30`（排在标准/PTC/极简/创造之后）。

**首次公告与输入框快捷胶囊（alpha.19）**：`ui/lib/client.js` 在 `conversation.input.left` 注册会话级组件（0.2.2-rc.5 与 0.3.0-rc.5 槽位名一致），仅当 `agentPreset === 'ops'` 且主视图可见时显示。未确认公告时用 portal 弹窗内嵌四档单选，确认后一次写齐 5 个设置字段（确认标记最后写）；已确认后显示「沟通深度：\<档位\>」胶囊，位于工作区策略与模型选择器之间，点击四档菜单快捷切换只写 `communicationLevel` + `acceptedLevelLabel`。`ops-prefs` 通过 `systemPrompt.context` 动态注入当前档位，下一轮对话即按新档位响应。插件详情页 `plugins.item` 卡片保留四档切换、重看声明与重置首次引导入口。

**人设八条**（`persona.config.prefix`）：先取证后动手；只读优先；变更三步（备份或记录原值 → 执行 → 复验，复验要给命令与期望输出）；命令可复制（单行、参数完整、注明主机与 shell）；结论结构化（现状 → 根因或假设+验证方法 → 已执行 → 验证结果 → 下一步）；不猜环境（盘符/服务名/端口/路径先查；跨主机用 `HOST_A`/`HOST_B` + 替换清单）；危险操作（格式化、清库、批量重启、删账号、改防火墙默认策略、注册表批量改写）先给完整命令+影响面+回滚再等「执行」；中文回答但命令/日志保原文。

**工具面（30 条行，全部在 `cordis.patch.yml` 里可数）**：`tool-pwsh`（Windows）/`tool-bash`（其他平台，用 `!!js process.platform === 'win32'` 互斥）、`tool-fs`（`applyPatch: false`，逐处 edit 可审计）、`tool-fs-search`、`tool-jobs`、`tool-schedule`、`skill-registry`（预设私有 `skills` 服务）+ `skill-filesystem`（`includeDefaultRoots: false`，`customSkillDirs` 三根：`OPSskill/common|win|linux`）+ `tool-skill`（这三行同写 `isolate: { skills: ops }`，否则注册表会按「服务泄漏」让 mount 失败）、`command-goal` + `tool-goal`、`plan-mode`、compaction 组（`compaction-basic`/`command-compact`/`tool-result-pruner` 8192-4096-1024）、delegation 组（`tool-subagent-control`(interrupt:false)/`tool-subagent`(spawn)/`tool-subagent-fork`/`workflow-ptc`/`tool-workflow`）、`tool-ask-user`、`tool-todo`(allowParallelInProgress)、`tool-web`(fetch, 60s)、`present`、`tool-office`；`tool-plugin-manager` 与 `tool-plugin-market` 显式 `disabled: true`（运维模式不负责扩展 DSH）。

---

## 2. 验收命令与实测输出（照抄即可复现）

`tools/verify.ps1` 默认按探测顺序找运行时（`-DshRoot` → `$env:DSH_ROOT` → 运行中的 DSH 进程 → 常见安装位置），也可显式指定：

```powershell
powershell -ExecutionPolicy Bypass -File <repo>\tools\verify.ps1 -Boot
# 或：-DshRoot '<DSH 安装目录 / 含 node_modules 的 npm 工作区根>'   -DshBin '<...>\dsh\lib\bin.js'   -Node '<...>\node.exe'
```

实测输出形状（版本号/大小随迭代变化，形状稳定）：

```
== 前置检查
  PASS  node.exe → <运行时>\dependencies\node\bin\node.exe
  PASS  dsh bin.js → ...\node_modules\@deepseek-ai\dsh\lib\bin.js
  PASS  dsh package dir → ...\node_modules\@deepseek-ai\dsh
  PASS  cordis.patch.yml → <repo>\cordis.patch.yml

== 1/4 插件名解析（每个 name 必须能在运行时树里找到）
checked 33 names (dsh 0.3.0-rc.5 @ <dsh 包目录>)
all plugin names resolve in the payload runtime
  PASS  全部插件名解析成功

== 2/4 运行时自检（lib/prefs.js 与 lib/toolcheck.js 各真跑一遍）
plugin-selftest: 55 项全部通过
  PASS  插件设置行运行时自检通过
  PASS  诊断脱敏脚本自检通过（21 项）
  PASS  设置卡 bundle 装载契约通过（plugins.item / configForms / summary）
toolcheck-selftest: 63 项全部通过
  PASS  工具自检行运行时自检通过（ops_tool_snapshot / 契约对照 / 缺口三态）

== 3/4 组合层（--patch 叠加后 dump-config 必须出现 preset-ops）
  PASS  dump-config 出现 preset-ops
  PASS  预设中文名「运维模式」已进入组合配置

== 4/4 冷启动（能起服务、stderr 为空说明所有行都激活成功）
  PASS  服务已就绪：dsh web: http://127.0.0.1:<port>/?token=...
  PASS  stderr 为空：所有插件行激活成功

全部通过。
```

内容自检（`tools/ops-verify.ps1`，当前断言数 **3007**）：`== 全部通过：3007 项检查`。

安装器端到端（从零，profile 不存在；`-DshHome` 指向一次性目录以免污染真实 profile）：

```powershell
powershell -ExecutionPolicy Bypass -File <repo>\tools\install-preset.ps1 `
  -DshHome '<临时 DSH_HOME>' -Profile t1 `
  -DshBin  '<...>\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' `
  -Node    '<...>\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
```

结果：初始化 profile → `corepack pnpm add "file:<repo>"` → 写入 `dsh.profile.bundles` → `✓ 组合配置里出现 preset-ops`，exit 0。profile 的 `package.json` 形如：

```json
{
  "dependencies": { "dsh-ops-preset": "file:<POSIX 形式仓库路径>" },
  "dsh": { "profile": { "bundles": ["@deepseek-ai/dsh-base", "dsh-ops-preset"] } }
}
```

### 技能目录解析（单独验过，这是「十三份技能能不能被看见」的关键）

`customSkillDirs` 用的是 `createRequire(baseUrl).resolve('dsh-ops-preset/package.json')`，而**`baseUrl` 锚在 profile 目录**（`resources\app\dsh\lib\profile-boot-*.js` 注释原话：「the Loader needs a real include root to anchor `baseUrl` at the profile」）。所以在 profile 里装了本包之后，解析结果是 **该 profile 的** `node_modules\dsh-ops-preset`：

```
base=file:///<DSH_HOME>/profiles/t1/
  resolved: <DSH_HOME>\profiles\t1\node_modules\dsh-ops-preset
  skills exists: true
  skill ids: ops-change-safety, ops-incident-report, ops-win-*, ops-emulator-vmm-bsod, ops-linux-* …
base=file:///<DSH_HOME>/profiles/none/      ← 未安装该包的 profile
  THROW: Cannot find module 'dsh-ops-preset/package.json'
```

两个推论，别踩：

1. **`verify.ps1` 的 3/4 段（`--patch` + 未装包的临时 profile）不会触发这个表达式**——`customSkillDirs` 是行实例化时才求值的，所以 dump-config 过了不代表技能路径能解析。技能路径要用「已装进 profile」的方式验（上面这段）。
2. 这也解释了为什么 `package.json` 不能写 `exports`：`exports` 会挡住 `dsh-ops-preset/package.json` 这个子路径，解析直接抛错，技能一个都加载不到。

---

## 3. 安装（两条路径）

原生 dsh（默认 `%USERPROFILE%\.dsh` / profile `desktop`）：

```powershell
powershell -ExecutionPolicy Bypass -File <repo>\tools\install-preset.ps1
```

dsh-move 便携版（把 `<便携版根>` 换成实际盘符路径）：

```powershell
powershell -ExecutionPolicy Bypass -File <repo>\tools\install-preset.ps1 `
  -DshHome '<便携版根>\.dsh' `
  -DshBin  '<便携版根>\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' `
  -Node    '<便携版根>\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
```

手工等价：`dsh plugin --profile <p> add "file:<repo>"`（PATH 无 pnpm 时在该 profile 目录里 `corepack pnpm add "file:<repo>"`）→ 把 `dsh-ops-preset` 加进 `dsh.profile.bundles` → 重启。

---

## 4. 环境事实（下一个会话直接用，别重新摸）

| 事实 | 值 |
|---|---|
| 上游源码树（读代码用） | `<dsh 源码树>\`（53 个包在 `packages/`，apps 在 `apps/`） |
| 便携运行时（跑验证用） | `<便携版根>\`（自带 node 24.x / pnpm 11.x / Python 3.12.x） |
| 原生安装版 | `<DSH 安装目录>\`（Electron 自带的 node 可兼作 node；`resources\app\dsh`、`resources\runtime`） |
| 本机 shell | `pwsh` 工具实际可能落到 **Windows PowerShell 5.1**；脚本按 5.1 语法写（无 `Join-String`、无 `??`） |
| pnpm 可用性 | PATH 里可能**没有** `pnpm`；`corepack pnpm <cmd>` 可用 |
| 编译器 | `%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe`（.NET Framework 4.8，C# 5 语法） |
| 关键源码锚点 | `packages\preset\agent-preset\src\index.ts`（预设插件）、`packages\bundle\web-app\presets\standard.patch.yml`（抄模板）、`packages\bundle\web-app\cordis.patch.yml`（注册表行）、`packages\client\ui-agent-preset\src\client\locales.ts`（内置模式中文名） |
| 桌面 Host 硬编码 | `apps\desktop-host\src\index.ts:34` `['--no-open','--host','127.0.0.1','--port','0']`；同文件回报 URL 也写 127.0.0.1（只读参考，**不要改**） |

---

## 5. 踩过的坑（照这个表躲）

| 现象 | 原因 | 修法 |
|---|---|---|
| `dsh plugin ... add` 报 `'pnpm' is not recognized` | CLI 直接调 PATH 上的 `pnpm` | 在该 profile 目录里 `corepack pnpm add "file:<repo>"`；安装器已自动回退 |
| 只初始化了默认 `~\.dsh`，没动目标 home | 子进程没继承 `DSH_HOME` | 调用前 `$env:DSH_HOME = <home>`；安装器已内置 |
| 脚本跑起中文乱码 / `Unexpected token` | PS 5.1 按 ANSI 读无 BOM 的 UTF-8 | 所有 `.ps1` 存成 **UTF-8 with BOM**（`New-Object System.Text.UTF8Encoding($true)`），`edit` 工具改完要重新加 BOM |
| `Cannot overwrite variable Home` | `$Home` 是只读自动变量 | 参数名用 `-DshHome` |
| `Split-Path : Cannot bind argument ... empty string` | `$PSScriptRoot` 在 param 默认值里为空 | 默认值写成 `''`，在 body 里再算 |
| `Join-String` 不存在 | 那是 PS 6+ | 用 `-join`，或直接 `[string]::Join` |
| `>` 重定向出来的日志是 "binary file" | PS 5.1 的 `>` 写 UTF-16LE | `\| Out-File -Encoding utf8`；读取用 `Select-String`（两种编码都能匹配） |
| Electron GUI 静默退出 / `bad option: --user-data-dir=` | 会话继承了 `ELECTRON_RUN_AS_NODE=1`（DSH Host 子进程注入） | 验 GUI 前 `Remove-Item Env:\ELECTRON_RUN_AS_NODE` |
| `exports` 字段一加，技能目录就指不到 | `createRequire(...).resolve('dsh-ops-preset/package.json')` 被 `exports` 挡住 | `package.json` **不要写 `exports`** |
| 技能加进 `OPSskill/<平台>/` 后菜单看不到 | `@deepseek-ai/dsh-skill-filesystem` 只扫 `customSkillDirs` 的**直接**子目录（`<root>/<name>/SKILL.md`），不递归 | 三个平台根全部写进 `customSkillDirs`；技能目录必须直接躺在根下一层 |
| 菜单里混进另一平台的技能 | 没按 OS 过滤，或每次输出整份清单 | persona「平台路由」四条：按 `tool-bash` / `tool-pwsh` 可用性判定 + 一条只读命令复核；判不出就问一句，不许猜；手动视图（`linuxskill` / `winskill` / `allskill`）只对当前会话有效 |
| `file:` 依赖换机器后失效 | pnpm 把绝对路径写进 `pnpm-lock.yaml`（本仓库已 gitignore 该文件） | 换机或换盘符后重跑安装器 |
| 工具自检把「预设有意关闭」报成缺口 | 把 `excluded` 当成了 `tools` 的一部分 | 契约里 `excluded` 单独一份，菜单单独一节；`apply_patch` / `interrupt_agent` 不算缺口 |
| 工具自检说的工具名和宿主真名对不上 | 凭印象写 `name`（`read_image` 与 `read` 是两个工具） | 先在运行时树里 grep `defineTool({ name:` 再写进 `settings/tool-selfcheck.json`；`tools/toolcheck-selftest.mjs` 会对照契约结构 |
| 想给 `ops-toolcheck` 加 `Config` 存「上次快照」 | 那要经 `configEditor` 写 profile patch，只读核对不该写盘 | 不写 `Config`：压缩前后同一进程，用 `WeakMap` 按 agent 对象记签名；无 agent 时退回进程级签名 |
| `plugin-selftest` 抓住的是 `ops-prefs` 的守卫 | patch 里现在有两条 `disabled: !!js` 行，正则取第一个匹配 | 已验证：`ops-prefs` 行在前，取到的就是它；`ops-toolcheck` 的守卫由 `toolcheck-selftest.mjs` 按 `id: ops-toolcheck` 锚定后单独断言 |

---

## 6. 下一个会话可以做什么（用户尚未拍板，按需挑）

按「用户价值 / 改到哪一层」排序，括号里是影响面：

0. ~~沟通深度阶段二~~（**已完成，见下「首次弹窗与设置持久化（0.1.1-alpha.10）」**）：首次加载弹窗按 `settings/comm-depth.json` 的 `tiers[].uiIntro` 展示四档并让用户选一次，选择写入 `ops-prefs` 的 `communicationLevel` 持久化；阶段三再与侧边栏胶囊联动展示当前档位。契约已在阶段一定稿（`docs/comm-depth.md`），**不要再改枚举**。
1. **真正在 GUI 里验收**（bundle）：把模式装进 `desktop` profile → 下拉出现「运维模式」→ 跑一轮真任务看人设是否生效。**最该先做，因为没有 GUI 验收就只是静态自检。**
2. **危险命令拦截**（bundle + 一个 hook 插件，`~150 行`）：在 tool 执行前匹配 `format`/`rm -rf`/`DROP TABLE`/`shutdown` 等模式，命中则要求显式确认。纯插件层可做（`packages/host/tool` 的执行钩子），与预设一起装。
3. **审计留痕**（插件，`~200 行`）：把每次工具调用写成 `audit.jsonl`（时间/主机/命令/退出码/是否只读），放 `<DSH_HOME>\ops\audit.jsonl`，再加一个 `tool-ops-audit` 查询工具。运维场景的硬需求。
4. **LAN 共享 / 远程访问**（宿主层，仅 dsh-move，`apps\desktop-host\src\index.ts` + `apps\desktop\src\main.ts`）：`--lan` 绑定具体网卡 IP + `--trusted-host` + 把 `authenticatedUrl` 写进 `<home>\ops\share-url.txt`。原生 dsh 用不上，属 dsh-move 第二阶段（未拍板）。
5. **技能扩充**（bundle）：K8s/容器排障、数据库（MySQL/PG/SQLServer）巡检、网络设备（交换机/防火墙 CLI）、Windows AD/组策略、备份恢复演练。每份都是 `OPSskill/<id>/SKILL.md`，无代码风险。
6. **子模式**（bundle）：`巡检模式`（纯只读、默认出报告）/ `值班模式`（只做分诊，不改动）——同一条 `insert` 复制、裁剪 `plugins` 即可。
7. **凭据托管**（插件 + 平台差异）：目前 `~/.dsh` 明文，运维口令不建议存。涉及 DPAPI/Keychain 封装，工作量大，优先级看用户。
8. **上游后续版本联动**（bundle）：阶段 1 已完成并实测 `0.2.2-rc.5` 与 `0.3.0-rc.5`（加载、40 份技能、工具自检、安装/卸载链路与 Web UI），`engines.dsh` 现为 `>=0.2.2-rc.5 <=0.3.0-rc.5`；DSH `0.3.0` 正式版与 `0.4.0` 发布后按 `docs/design-notes.md` §6 清单复检插件名、字段与动态工具。`apply_patch` 工具是否要在运维模式里打开需要单独决定（现在是刻意关闭）。

需要用户先回答的问题：

- 「完善」优先要哪一条：GUI 验收 → 拦截 → 审计 → 技能扩充，还是先做 LAN？
- 模式是否要拆成「巡检（只读）/运维（可写）」两个？

---

## 7. Git 状态

本仓库是独立 git 仓库（`main` 分支），基线提交见 `git log`；是否配置 remote 以仓库当前状态为准。
提交约定：语义化前缀 + 中文正文可混排，但**提交信息文件必须是 UTF-8 无 BOM**（用 `[IO.File]::WriteAllText(..., UTF8Encoding($false))` + `git commit -F`），否则主题行会带 `﻿`。

## 沟通深度四档（0.1.1-alpha.9）

四档（未识 / 识途 / 驭术 / 通玄）已在 `persona.prefix` 落地，契约在 `settings/comm-depth.json`，说明在 `docs/comm-depth.md`。要点：设置行 `ops-prefs` 的 `communicationLevel` 字段、四枚举、默认 `level_1_weishi`、未配置/读不到/值不认识一律兜底未识；口头切换只活当前会话、不写设置。四档只改表达层，L0–L4 与三道闸门原文未动。「许愿式提示词」= 缺对象/范围/时间窗/期望结果任一项，处理方式是 1 组 2~4 个大白话选择题、一次推进一步、末尾留「不确定 / 都不是」出口，L0 只读取证先查再问。`ops-verify.ps1` 第 8 分区（四档契约与落点）与第 9 分区（`.ps1` 带 BOM、文本类无 BOM + LF）会拦回归。

## 首次弹窗与设置持久化（0.1.1-alpha.10）

阶段二把阶段一的「口头档位」变成「跨会话记得住的设置」。三层落地：

1. **插件设置行 `ops-prefs`**（`lib/prefs.js`，patch 里用 `- insert:` 追加到根）：5 个 volatile 键——`communicationLevel`（四档枚举，默认 `level_1_weishi`）、`hasAcceptedFirstRunNotice`（bool，默认 false）、`disclaimerAcceptedVersion`（int，默认 0）、`acceptedLevelLabel`、`acceptedAt`（两项只读对照）。四个工具：`ops_prefs_status`（读状态 + 该不该弹）、`ops_first_run_notice`（返回整张声明卡）、`ops_prefs_accept`（写档位 + 确认标记 + 版本 + 时间）、`ops_prefs_reset`（`notice_only` 保档重看 / `full` 连档回默认）。
2. **声明卡文案唯一来源**：`settings/first-run.json` 存标题/副标题/三区块/四条免责/反馈/底部按钮，`levelsSource` 指向 `comm-depth.json#tiers`——四档名称与 UI 简介不复制第二份，`tools/plugin-selftest.mjs` 逐字比对两处，谁改漏谁掉断言。
3. **写入路径**：`ctx.get('configEditor')` → `editor.edit(entry, change)` 落 profile patch 顶层条目；缺 `configEditor` 或条目时报 `设置无法保存…`，不静默失败。

两个踩过的硬坑（别再踩）：

- **patch 顶层裸行不能新增条目**。`@deepseek-ai/dsh-app-boot` 的 `applyPatches` 只认 `insert` 新建：无 `insert` 时按 `id` 查已有条目，查不到就 `warn` + `continue`。所以设置行必须是 `- insert:` 块；而 config-editor 写回的是顶层 `{id,name,config}`，正好按 id 命中这个 insert 条目。
- **工具参数的可选字段不能写 `required: false`**。`dsh-tools` 转 JSON Schema 时只接受「存在即 true」，否则 `JsonSchemaError: parameters.mode.required must be true when present`。可选就整行省略。

自检：`tools/plugin-selftest.mjs` 49 项（临时目录造最小包布局真跑一次 `apply`：注册、读写、重置、非法输入、缺依赖报错、以及从 patch 原文抽 `disabled: !!js` 守卫表达式实测「没装→跳过、装了→生效」）；`tools/ops-verify.ps1` 第 8.5 分区 33 项；`tools/verify.ps1` 变四段。当前合计 **603** 项静态断言 + 49 项运行时自检。
## 只读诊断与脱敏 Bug 反馈（0.1.1-alpha.11）

阶段三加的是「用户遇到异常时能自助）」这条链路：`OPSskill/common/ops-bug-triage/SKILL.md` + `tools/redact-diag.ps1`。

1. **技能是 L0 严格只读**：8 项环境快照全部走只读命令（版本号、包名与安装位置、当前档位、标准版 vs `dsh-move`、OS、核心配置完整性、自检摘要、宿主报错原文），写盘只有一个出口 `reports/bug_report-<TAG>-<YYYY-MM-DD>.md`，技能自己从不执行修复。
2. **A–J 分流是这道坎的关键**：A 没装/装错位、B 前置依赖缺失、C 目录权限、D JSON/YAML 语法损坏、E 环境变量缺失、F 老版本残留 ⇒ 本机环境问题，按当前档位给指引后**到此结束、不导出报告**；G 宿主版本漂移、H 预设规则冲突、I 代码缺陷、J 未知 ⇒ 才进报告流程。少了这层分流，技能会把自己没装好的锅甩给上游。
3. **脱敏是硬底线**：`tools/redact-diag.ps1` 按长到短一次性替换主机名、用户名、家目录、绝对路径、私网/公网 IP、域名、Token、账号、会话标识；域名规则带后缀负向前瞻（否则 `prefs.js` 会被当成主机名吃掉）；作者邮箱用哨兵保护，不会被自己的邮箱规则抹掉；输入=输出直接拒绝。
4. **报告格式固定**：收件人 `xlixseek@gmail.com`、标题 `[DSH-OPS Bug] <异常摘要> (v<版本> / <档位>)`、五段正文（现象 / 触发操作 / 初步定位 / 脱敏环境快照 / 复现步骤），用户直接整段复制发信。
5. **档位适配**：未识/识途先说一句「不会改动你电脑上的任何文件」再给 2~4 个大白话选择题；驭术/通玄 直接给根因结论与结构化报告。四档都不减免脱敏。

自检：`tools/ops-verify.ps1` 第 8.6 分区 23 项 + 技能本体 40+ needle；`tools/verify.ps1` 步骤 2/4 追加 `-SelfTest` 21 项。当前合计 **663** 项静态断言。

一个编码坑（本轮踩到，已修）：批量改写 `cordis.patch.yml` 与 `tools/ops-verify.ps1` 时，行内反引号曾被误替换成字母 `c`（`\`common + win\`` → `ccommon + winc`），续行反引号被打掉后 `Check 'x' \`` 的测试表达式会变成独立语句、断言静默失效（脚本仍 exit 0）。修复方式：以 `HEAD` 版本为参照逐行比对还原，再用「反引号数量/续行孤立行/ParseFile 零错误」三条自检兜住；以后改这两个文件请用编辑器或 `write` 工具写整段文本，不要用命令行的字符串替换拼接反引号。

## Linux 网络急救（0.2.0-alpha.1，阶段 0/1 首项）

2026-12-20 启动 0.2 阶段。目标测试基线：`Ubuntu 24.04.3 Server`（`ubuntu-24.04.3-live-server-amd64.iso`）。本项已完成静态实现、首轮 T01–T12 VM 实测、7 项定向修正复测与恢复收口（见下）。

- **展示名**：`Linux网络急救.skill` / `LinuxNetRescue.skill`；slug `ops-linux-net-rescue`。
- **技能结构**（`OPSskill/linux/ops-linux-net-rescue/SKILL.md`）：12 节；G0 基线、G1 链路与地址、G2 路由/邻居/策略、G3 DNS 与配置源、G4 有界连通性、G5 监听与连接、G6 防火墙后端、G7 SSH/service+socket、G8 时间与日志复验。
- **预算与截断**：整轮 90 秒、顶层探针 ≤ 60 条；单命令 64 KiB / 120 行、stderr 16 KiB / 40 行、单组 256 KiB、原始 1 MiB、报告 32 KiB / 300 行（详见技能第 2 节）。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成。
- **变更分级**：网络接口/地址、路由、DNS、防火墙、SSH 的 L0–L4 均在技能第 5 节逐项给出；所有 >L0 走 `ops-change-safety` 与三道闸门。
- **远程防断连（固定口径）**：带外控制台 + 可取消的延时回滚定时器 + 首选 VM 快照；先备份、后变更、独立客户端/新 SSH 复验，失败或断连即回滚。
- **测试矩阵**：`docs/linux-net-rescue-test-matrix.md`，T01–T13，覆盖 DNS、默认/策略路由、UFW/nft、SSH socket、非 root、工具缺失、超时截断、IPv6/MTU、管理面断连与重启持久化。执行前需快照、带外控制台、独立客户端。2026-12-25 L-08 在 Ubuntu 24.04.3 Server 隔离 VM 补齐 T13 的 timesyncd 实机与合成条件夹具只读补证（实际快照 `pre-stage4-sec-container-20261223T1235`；chrony/ntpd 真实后端未执行，T13 部分通过、非完整 PASS；证据见独立报告与开发日志）。
- **版本与计数**：`package.json` = `0.2.0-alpha.1`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 19 份（common 4 / win 12 / linux 3），Windows 菜单 16、Linux 菜单 7、allskill 19。
- **静态自检**：`tools/ops-verify.ps1` → `== 全部通过：939 项检查`。仓库通用自检 `tools/verify.ps1 -Boot` 全部通过；VM 动态验收已完成，收口时内容自检为 966 项。
- **开发日志**：追加到 `H:\DSH\开发日志\`（本机运行期记录，不入仓库）。
- **后续收口补记（2026-12-20）**：本项已完成首轮 VM 实测、7 个误判/判读问题的定向修正与复测，VM 已恢复干净基线；收口时内容自检为 966 项。随后服务管理完成静态实现（20 份 / 1065 项自检），磁盘清理完成后当前仓库进入 21 份技能 / 1174 项自检，详见阶段开发日志。

## Linux 服务管理（0.2.0-alpha.1，阶段 1 第 2 项）

2026-12-20 在阶段 1 第 1 项网络急救完成后启动。目标测试基线仍为 `Ubuntu 24.04.3 Server`（`ubuntu-24.04.3-live-server-amd64.iso`）；本项已完成静态实现与本地自检，并完成 T01–T12 VM 实测与两条关键观察回填（见本节收口补记）。

- **展示名**：`Linux服务管理.skill` / `LinuxServiceManager.skill`；slug `ops-linux-service-manager`。
- **技能结构**（`OPSskill/linux/ops-linux-service-manager/SKILL.md`）：12 节；G0 环境与工具、G1 unit 运行时状态、G2 依赖/逆依赖/排序/任务、G3 fragment/drop-in/加载路径/静态校验、G4 运行用户/环境/资源限制、G5 journal 与轮转、G6 启用/触发与开机链接、G7 启动耗时与关键链、G8 manager/失败列表/任务/时钟与复核。
- **预算与截断**：整轮 90 秒、顶层探针 ≤ 60 条；单命令 64 KiB / 120 行、stderr 16 KiB / 40 行、单组 256 KiB、原始 1 MiB、报告 32 KiB / 300 行（详见技能第 2 节）。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；组级汇总不用退出码或单一探针替代。
- **变更分级**：`restart` / `reload` / `enable` / `disable` / `daemon-reload`、unit 与 drop-in 修改、mask/unmask、SSH socket 变更均在技能第 5 节逐项给出 L0–L4；所有 >L0 走 `ops-change-safety` 与三道闸门。
- **备份与回滚**：变更前按 `/var/backups/ops-service-manager/<UTC>-<ID>/` 保存 originalPaths、manifest、unit/drop-in 全文、mask/启用状态与哈希；回滚按「停新增单元 → 还原文件 → daemon-reload → 按原状态恢复启用/启动 → 独立会话复验」顺序执行。
- **远程防断连**：固定带外控制台 + 可取消的延时回滚定时器 + 首选 VM 快照；SSH socket 变更保留旧端口、显式双栈增量、独立会话复验后再清理，禁止清空 `ListenStream=` 仅写裸端口。
- **常见误判**：技能第 9 节列 25 条，覆盖 `is-active` 假阴性/假阳性、ExecStartPre/Post 失败、依赖循环/超时、drop-in 覆盖顺序、空赋值、模板实例、journal 缓冲/轮转盲区、非 root 限制与 `sshd -T`/socket 差异。
- **测试矩阵**：`docs/linux-service-manager-test-matrix.md`，T01–T14，覆盖干净基线、unit 状态边界、Exec 失败链、drop-in、依赖、运行环境、journal、非 root、工具缺失、超时/预算、循环与重启、SSH socket 双栈与重启持久化；2026-12-25 L-09 完成 T13/T14 只读补测（T13 通过、T14 部分通过，实际快照偏差见 §4；整体未全量 PASS）。
- **版本与计数**：`package.json` = `0.2.0-alpha.1`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 20 份（common 4 / win 12 / linux 4），Windows 菜单 16、Linux 菜单 8、allskill 20。
- **静态自检**：`tools/ops-verify.ps1` → `== 全部通过：1065 项检查`；`tools/verify.ps1 -Boot` → 全部通过（4/4 冷启动、33 个插件名解析、55 项设置自检、21 项脱敏自检、63 项工具自检）。VM 动态验收已完成（内容见本节收口补记）。
- **范围约束**：未修改 `OPSskill/linux/ops-linux-net-rescue/SKILL.md`、`OPSskill/linux/ops-linux-host-triage/SKILL.md`、`OPSskill/common/ops-tool-selfcheck/` 与 `tools/verify.ps1`。
- **开发日志**：追加到 `H:\DSH\开发日志\`（本机运行期记录，不入仓库）。
- **后续收口补记（2026-12-20）**：`ops-linux-service-manager` 已完成 Ubuntu 24.04.3 Server VM 的 T01–T12 实测；G3 原始证据/Environment 密钥脱敏与 ordering cycle 联合判读两条观察已回填技能；静态基线提交为 `45dd003`，收口修正提交为 `139a2d3`，VM 已恢复 `pre-service-20261219T232812Z` 快照，未执行 `git push`。

## Linux 磁盘清理（0.2.0-alpha.1，阶段 1 第 3 项）

2026-12-20 在阶段 1 第 2 项服务管理收口后启动。目标测试基线仍为 `Ubuntu 24.04.3 Server`（`ubuntu-24.04.3-live-server-amd64.iso`）；本项已完成静态实现、本地自检与 T01–T12 VM 实测，并已恢复测试前快照。

- **展示名**：`Linux磁盘清理.skill` / `LinuxDiskClean.skill`；slug `ops-linux-disk-clean`。
- **技能结构**（`OPSskill/linux/ops-linux-disk-clean/SKILL.md`）：12 节；G0 环境与工具、G1 容量/inode/挂载、G2 目录占用、G3 大文件与活跃度、G4 已删除仍被占用、G5 日志缓存与包、G6 容器/镜像/卷、G7 inode/文件系统/卷/配额、G8 交叉复核。
- **预算与上限**：整轮 90 秒、顶层探针 ≤ 60 条；禁用无界遍历（要求显式根、`-xdev`、`-maxdepth 6`、超时与 TopN/输出上限）；单命令/截断与报告上限见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；组级汇总由子项状态按规则得出，不单独依赖退出码。
- **分级**：L0–L4 变更分级（清理、日志 vacuum、包 clean/autoremove、容器 prune/volume 删除、挂载/配额/文件系统变更）；候选按 C0–C3/X（数据价值与可恢复性）标注，所有 >L0 动作走三道闸门（核对校验、危险操作确认、人工最后授权）。
- **备份与回滚**：默认 `/var/backups/ops-disk-clean/<UTC>-<ID>/`；变更前先展示精确对象、候选级别、备份/快照与回滚步骤，清理后复验 `df`/`df -i`/`du`/`findmnt`/句柄；远程变更固定带外控制台 + 可取消延时回滚定时器 + VM 快照，首选快照恢复。
- **常见误判**：技能第 9 节共 27 条，覆盖容量与 inode 混淆、`df`–`du` 差异、已删除句柄、非 root 盲区、挂载/绑定/cross-mount、sparse/硬链接、日志缓存、容器卷、btrfs/LVM/配额、只读/I/O、备份与删后延迟回收、通配符风险等。
- **测试矩阵**：`docs/linux-disk-clean-test-matrix.md`，T01–T15，覆盖干净基线、loop ext4 数据块/inode 耗尽、已删除句柄、挂载/稀疏/只读、日志缓存、容器卷、非 root、工具缺失、超时/预算、文件系统异常、备份回滚、`pre-disk-clean` 快照恢复，以及日志轮转证据、根上限/发行版边界与 P2 深挖交接；2026-12-25 L-10 在 Ubuntu 24.04.3 Server 隔离 VM 完成 T13/T14 部分只读补测（均部分通过）、T15 静态通过（实际快照 `pre-disk-clean-20261220T003125Z`，整体未全量 PASS，详见矩阵 §8）。
- **版本与计数**：`package.json` = `0.2.0-alpha.1`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 21 份（common 4 / win 12 / linux 5），Windows 菜单 16、Linux 菜单 9、allskill 21。
- **静态自检**：`tools/ops-verify.ps1` → `== 全部通过：1174 项检查`；`tools/verify.ps1 -Boot` → 全部通过。VM 动态验收已完成，见下文阶段 1 收口记录。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、现有四份 Linux 技能正文与 `ops-change-safety` / `ops-incident-report` / `ops-tool-selfcheck` 正文。
- **开发日志**：追加到 `H:\DSH\开发日志\`（本机运行期记录，不入仓库）。

## 工具集自检（0.1.1-alpha.17）

这一轮补的是「预设写的工具名 ≠ 宿主真挂了那个工具」这件事。以前两种错法：把没挂的工具当有（编命令、编输出），或者一上来把可选工具的缺口全列一遍（刷屏且没行动价值）。

1. **契约是单一数据源**：`settings/tool-selfcheck.json` —— 13 分类（每组带 `degrade` 改用什么 / `fix` 怎么补）、40 个工具条目（`level` = `required`｜`optional`，`platform` = `any`｜`win32`｜`posix`）、`excluded` 两条（`apply_patch`、`interrupt_agent`，**有意关闭 ≠ 缺口**）。平台过滤后固定契约 Windows / Linux 各 38 项；0.3.0-rc.5 的 `cua_run_code` 标 `dynamic: true`，仅在当前 agent 真实挂载时进入分母（39 项）。
2. **判定是纯函数**：`lib/toolcheck-core.js`（零 import）—— `planExpectations` / `compareToolset` / `signatureOf` / `badgeText` / `noticeText` / `menuText`；三态 `verdict`：`ok`（齐全）/ `degraded`（缺可选，给替代）/ `blocked`（缺必用，或 `need` 点名的工具不在）。话术全在这一个文件里，避免 persona 与技能各说一套。
3. **入口刻意不做设置**：`lib/toolcheck.js`（patch 条目 `ops-toolcheck`，`inject: ['tools']`）用 `exec.agent` 作查看作用域读取宿主工具注册表（0.3.0-rc.5 `getAll(scope)`；0.2.2-rc.5 `definitions(scope)` / `schemas(scope)`）与契约文件，注册只读工具 `ops_tool_snapshot`（`reason`：`session-start` / `first-turn` / `menu` / `after-compaction` / `task-gap` / `manual`，`need` 点名本步要用的工具）。**不给它写 `Config`**：要「记住上次快照」就得经 `configEditor` 写 profile patch，而核对本身是只读动作；压缩前后同一进程，签名按 agent 对象存入 `WeakMap`，无 agent 时退回进程级签名。拿不到注册表时抛可读原因，不静默返回空清单。
4. **四时机**：① 新会话起手（含首句就是唤出菜单 / 换档 / 换语言）先核对，把 `工具 已核检 N/M` 并进首条角标，**无任务目标时只报 `missingRequired`**；② 上下文压缩后复检，正文第一句必须写「已重新核对当前工具集」并点出增减；③ 菜单 / `toolcheck` 出全表（末尾固定「表里可用的工具才允许写进结论」）；④ 某一步真要用的工具不在才提醒。
5. **缺口只有两条分支**：能降级 → 说清缺什么、换成 `degrade` 给的替代（现有只读命令 / 换工具 / 请用户贴输出）继续；不能降级 → 说清卡在哪一步、怎么补（取 `fix`）。`available` 里没有的工具不许写进结论。

自检：`tools/toolcheck-selftest.mjs` 63 项（临时布局真跑 `apply`：契约结构、平台过滤、全齐 / 缺必用 / 缺可选 / `need` 命中、菜单表、错误可读性、动态 CUA 开关与压缩增减、多 agent 隔离、patch 里 `ops-toolcheck` 的 `disabled` 守卫）；`tools/ops-verify.ps1` 第 8.9 分区做 JSON ↔ core ↔ js ↔ patch ↔ SKILL ↔ docs 对账；当前合计 **775** 项静态断言 + 63 项运行时自检。`tools/verify.ps1` 第 2/3 步已把这条行纳入。

本轮踩到的四个小坑（都已修，记下来省下次）：

- `edit` 工具改 `.ps1` 会悄悄去掉 BOM → PS 5.1 按 ANSI 读出一片乱码并报 `Unexpected token`。改完必须重写 BOM，`ops-verify` 的编码分区会拦。
- `toolcheck.js` 注释里写了 `configEditor` 三个字，`ops-verify` 的「不写配置」断言用 `Contains` 会误伤 → 断言改成匹配 `configEditor(` 与 `writeFile`。
- 技能 needle 用了「不假装 / 无任务目标 / 按需加载」，正文里是「不假装调用 / 无任务目标时 / 本技能跟着触发词走」→ 补正文措辞，不改 needle 口径（口径比措辞重要）。
- 自检用例里以为 `office_render` 缺失，实际它在 `all` 清单里 → 造缺口必须同时从注册表里剔掉，否则 `degraded` 分支测不到。

## 更名记录（0.1.1-alpha.7）

本项目正式命名为 **`dsh-ops-preset`**，与配套侧边栏子项目 `dsh-ops-preset/sidebar` 统一命名体系。包名变化带来的三处硬点：

1. **`customSkillDirs` 的 `!!js` 解析式**：`createRequire(baseUrl).resolve('dsh-ops-preset/package.json')`——名字必须与 `package.json` 的 `name` 逐字一致，改一漏三就是「0 份技能」。
2. **profile 侧迁移**：`tools\install-preset.ps1` 会自动从 profile `package.json` 的 `dependencies`、`dsh.profile.bundles` 里移除旧包名（历史名 `@dsh-ops/preset`），并删掉对应 `node_modules\@dsh-ops\preset` 旧副本（含作用域目录），否则新旧两个 bundle 会被同时发现，技能重复注册。
3. **旧版本副本**：`0.1.1-alpha.6` 及以前的副本目录名是旧作用域名，只做 `pnpm add` 不清理的话两者并存；迁移块幂等，重复执行无副作用。

## 更名契约对齐（0.1.1-alpha.8）

`0.1.1-alpha.7` 改完包名后仍有两类遗留，本轮清完，并把这套口径固化成 `ops-verify.ps1` 的守卫：

1. **`install-preset.ps1` 的 dump-config 假阴性已修**。宿主对 `--profile desktop` 的 `--dump-config` 硬编码拒绝，源码里的名字是 `rejectElectronProfile`（`args.ts`），**但实际报错文本是** `error: profile "desktop" is managed exclusively by the Electron application`——两种措辞都必须认。修完的行为：识别为 Electron 独占 → 黄色警告 + 回显版本/指纹/`bundles`，退出码 0；只有「退出码 0 却没 `preset-ops`」或「报了个不认识的错」才 `Fail`。
2. **旧包名的判定口径改成「按引用形状」，不再按字面出现**。`CHANGELOG` 是历史事实只追加不改写，`HANDOFF` / `RECOVERY_CONTEXT` 要写迁移来源，字面出现是合理的；真正危险的是把它当现行包名去解析（`resolve('<旧作用域名>/…')`）或当成现行安装路径。`ops-verify.ps1` 现在分两条守卫：声明/脚本里一律不许留（`$legA` 运行期拼接 + `$legacyName` 定义行作唯一例外），文档里必须带「历史名 / 旧包名 / 改名 / 改成 / 迁 / 移除 / 不再」等上下文。
3. **`install-preset.ps1` 新增源包名契约校验**：`package.json` 的 `name` 与 `$packageName = 'dsh-ops-preset'` 不一致时立刻失败并说明后果。
4. **README 技能计数纠偏**：`OPSskill/win` 补全 9 份、`linux` 2 份、平台路由 5/5/7 → **11/4/13**。
5. 自检：`ops-verify.ps1` **536/536 PASS**（+4 更名守卫）；`verify.ps1 -Boot` 全绿；`install-preset.ps1` 退出码 0（dump-config 走假阴性分支）。

> 判定顺序提醒（沿用 alpha.7 结论）：技能目录解析只在 bundle 真正装进 profile 时才会求值，`--patch` 覆盖层跑 `dump-config` 不触发 `createRequire` 表达式。

## 阶段 1 收口记录（2026-12-20）

阶段 1 的三项 Linux 技能均已在 `0.2.0-alpha.1` 下完成静态实现、Ubuntu 24.04.3 Server（`ubuntu-24.04.3-live-server-amd64.iso`）隔离 VM 的 T01–T12 实测、定向修正与快照恢复：

| 技能 | 静态基线 / 收口修正 | 实测与恢复 | 恢复快照 |
|---|---|---|---|
| `ops-linux-net-rescue` | 静态基线 `d0ebdde`；定向修正 `4e382e6` | 首轮 T01–T12 + 7 项定向修正复测；收口内容自检 966 项 | `retest-clean-20261220` |
| `ops-linux-service-manager` | 静态基线 `45dd003`；收口修正 `139a2d3` | T01–T12 VM 实测；G3 原始证据脱敏与 ordering cycle 联合判读已回填；收口自检 1065 项 | `pre-service-20261219T232812Z` |
| `ops-linux-disk-clean` | 静态基线 `404a428` | T01–T12 VM 实测；八状态、C0–C3/X、27 条误判与 T12 备份回滚通过；收口自检 1174 项 | `pre-disk-clean-20261220T003125Z` |

- 共同口径：每项保留独立测试矩阵；测试 harness、证据与测试凭据只存本地工作区，不纳入 Git 仓库；测试均使用隔离 VM、带外控制台与快照恢复，未触碰 10 个受保护目录。
- 阶段 1 收口时规模：21 份技能（common 4 / win 12 / linux 5）；Windows 视图 16、Linux 视图 9、allskill 21；`package.json` = `0.2.0-alpha.1`，`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`。
- 阶段 1 收口时宿主端：profile 的 `dsh-ops-preset` 已同步到 `0.2.0-alpha.1`（21 份技能），安装副本的 `OPSskill` / `tools` / `ui` / `cordis.patch.yml` 与源仓库哈希一致；profile 中无测试脚本、证据或测试密钥残留。
- 收口自检：`tools/ops-verify.ps1` → `== 全部通过：1174 项检查`；`tools/verify.ps1 -Boot` → 全部通过。
- 本收口仅整理阶段状态、测试矩阵状态、技能第 12 节状态、README / CHANGELOG / HANDOFF / RECOVERY_CONTEXT 与宿主安装副本，不改变技能判定口径。

## Windows 服务管理（0.2.0-alpha.1，阶段 2 第 1 项）

2026-12-20 在阶段 1 收口后启动。目标测试基线为 Windows 10/11 或 Windows Server 2022/2025 隔离 VM（PowerShell 5.1）；2026-12-20 至 2026-12-21 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 完成 T01–T12 动态实测与回填，**未全量 PASS**。T04 依赖环配置被 SCM 以 1059 驳回，T08 FailureCommand 的 `.cmd` 形式未产生 marker 而可执行文件成功；其余缺口见 `docs/win-service-manager-test-matrix.md` 第 8 节。

- **展示名**：`Windows服务管理.skill` / `WindowsServiceManager.skill`；slug `ops-win-service-manager`。
- **技能结构**（`OPSskill/win/ops-win-service-manager/SKILL.md`）：12 节；G0 环境与工具、G1 服务/驱动状态与进程、G2 依赖与逆依赖、G3 注册表配置与 ServiceDll、G4 服务账户/SID/权限、G5 事件日志与启动耗时、G6 启动类型与触发、G7 恢复策略与失败动作、G8 SCM、时钟与自动启动线索。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、不足 8 秒停止新组；单命令与报告/原始输出截断上限见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；组级汇总不依赖单一退出码。
- **脱敏**：凭据、Token、口令、私钥、服务账户敏感值、连接串与失败命令参数统一以 `<redacted>` 输出；原始证据受控保存，报告只留最小必要证据。
- **变更分级**：Start/Stop/Restart-Service、sc config/failure/sidtype/privs、启动类型、恢复策略、依赖/触发、服务账户、ImagePath/ServiceDll、驱动安装/卸载与删除按第 5 节 L0–L4 定级，所有 >L0 动作走 `ops-change-safety` 三道闸门；关键系统、数据库、网络、存储和依赖链服务须额外确认。
- **备份与回滚**：变更前按 `%ProgramData%\ops-win-service-manager\backups\<UTC>-<ID>\` 备份当前服务配置、启动类型、账户、依赖、恢复动作和二进制信息，并生成 manifest；回滚按“停止新增对象 → 还原配置/二进制 → 按原启动类型恢复 → 复验依赖、账户、事件与独立管理会话”执行。
- **远程/管理面保护**：固定带外控制台 + 可验证 VM 快照 + 可取消延时回滚任务；不重启当前管理会话依赖的 SCM/RPC/网络/远程服务，保留旧入口，先增量后清理。
- **常见误判**：技能第 9 节共 27 条，覆盖 `Get-Service` Running 不等于服务健康、Stopped 不等于故障、驱动被默认查询漏掉、显示名与内部名混用、CIM 与 `sc queryex` 字段语义差异、Auto/延迟标志、Manual 可被触发、PID 0 与共享 svchost 归因、退出码 0 不等于启动成功、7036 成对事件和 7031/7034/7000/7009 失败链、恢复策略与失败动作、服务 SID/权限和受限会话盲区等。
- **测试矩阵**：`docs/win-service-manager-test-matrix.md`，T01–T12，覆盖干净基线、服务状态与启动类型、挂起/启动失败、依赖与环、配置路径、服务账户与脱敏、事件日志、恢复策略、工具缺失、超时/预算、SCM 与持久化、备份回滚和带外/快照恢复。
- **版本与计数**：`package.json` = `0.2.0-alpha.1`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 23 份（common 4 / win 14 / linux 5），Windows 菜单 18、Linux 菜单 9、allskill 23。
- **静态自检**：`tools/ops-verify.ps1` → `== 全部通过：1278 项检查`；`tools/verify.ps1 -Boot` → 4/4 通过；`git diff --check` 通过（修复后复核）。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与现有技能正文（仅 `ops-bug-triage` 按本轮要求补 Windows 服务分流）；动态实测后修复了 `ops-win-service-manager` 的 G1/G2/G3/G5/G6/G7 实现与 T08 说明，并回填测试矩阵。
- **阶段状态**：动态实测、文档/矩阵回填与本地收口提交完成；已恢复干净快照并清理测试残留；**未全量 PASS**，缺口见测试矩阵第 8 节。未执行 `git push`，宿主端插件同步待用户确认。

## Windows 更新急救（0.2.0-alpha.1，阶段 2 第 2 项）

2026-12-21 启动静态实现；2026-12-22 在 Windows 10 Enterprise LTSC 2019 隔离 VM 通过 `vmrun` 命令行通道执行 T01–T12，结果为**部分完成、未全量 PASS**。目标范围是 Windows 10/11 桌面 `Windows Update` 故障诊断与修复门禁；Windows Server 2022/2025 明确未覆盖，不冒称支持。当前没有 Windows 11 镜像可用，Windows 11 未实测；测试夹具方向为隔离测试 VM + `pre-win-update-rescue` 快照。

- **展示名**：`Windows更新急救.skill` / `WindowsUpdateRescue.skill`；slug `ops-win-update-rescue`。
- **技能结构**（`OPSskill/win/ops-win-update-rescue/SKILL.md`）：12 节；G0 环境/权限/工具/范围、G1 更新服务与共享宿主、G2 更新历史/KB/错误码、G3 事件与 CBS/DISM 日志、G4 策略/缓存/代理与 WSUS、G5 更新组件/包与磁盘线索、G6 待重启与挂起多源、G7 更新路径/BITS/边界线索、G8 交叉验证与汇总。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、不足 8 秒停止新组；单命令/单组/证据/报告的截断上限见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级见技能第 2 节。
- **脱敏**：令牌、凭据、账号、路径、代理参数、订阅/租户标识等敏感值统一以 `<redacted>` 输出，原始证据受控保存。
- **变更分级**：更新缓存清理、组件重置、更新服务/策略/代理变更、DISM /RestoreHealth、sfc /scannow、补丁卸载与重启按 L0–L4 定级，所有 >L0 动作走 `ops-change-safety` 三道闸门并执行高危确认。
- **备份与回滚**：变更前按 `%ProgramData%\ops-win-update-rescue\backups\<UTC>-<ID>\` 备份更新配置、服务状态、策略/代理与回滚所需信息，并生成 manifest；回滚与复验标准见技能第 7 节。
- **远程/管理面保护**：固定带外控制台 + 可验证 VM 快照 + 可取消延时回滚任务；修改更新路径/代理/重启策略前先确认管理面与重启影响。
- **常见误判**：技能第 9 节共 17 条，覆盖“更新历史为空不等于没更新”“KB 编号与补丁包不等价”“服务 Running 不等于更新管线健康”“错误码不等于根因”“待重启标志多源不一致”“CBS/DISM 输出需交叉验证”等。
- **测试矩阵**：`docs/win-update-rescue-test-matrix.md`，T01–T12，覆盖干净基线、更新服务与共享宿主、历史/KB/错误码、CBS/DISM 与事件日志、策略/缓存/代理/WSUS、更新组件与包、待重启多源、重复失败/重启、受限权限、工具缺失、超时/截断、预算与汇总、修复门禁/备份回滚，以及 `pre-win-update-rescue` 快照与清理要求；2026-12-22 已在 Windows 10 隔离 VM 执行 T01–T12，部分完成、未全量 PASS，逐项结果与边界见矩阵第 8 节。
- **版本与计数**：`package.json` = `0.2.0-alpha.1`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 23 份（common 4 / win 14 / linux 5），Windows 菜单 18、Linux 菜单 9、allskill 23。
- **静态自检**：`tools/ops-verify.ps1` → `== 全部通过：1278 项检查`；`tools/verify.ps1 -Boot` → 4/4 通过；`git diff --check` 通过（本轮静态实现后复核）。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 按本轮要求补 Windows 更新异常分流）；2026-12-22 仅在隔离 Windows 10 VM 执行动态测试，未执行 `git push`。

### 动态实测回填（2026-12-22）

- **环境与通道**：Windows 10 Enterprise LTSC 2019（NT 10.0.17763，PowerShell 5.1，非 Windows 11）隔离 VM；WinRM/SSH 未建立，改用 `vmrun` guest operations（`WsmLabAdmin`）经 CMD 包装执行并复制输出，最小只读探针 guest exit code `7`。
- **结果**：T01–T12 均执行到可记录结果，**部分完成、未全量 PASS**。T01 管理员/标准用户耗时 12,295 ms / 6,301 ms，34 探针，T01b 脱敏 5 处；T02 7 条热修复与 CIM 一致、事件均触发 `MaxEvents 30` 截断、4 条错误含 `0x80240438`；T03 7 更新服务只读观察；T04 真实错误事件 4 条、受控错误码夹具通过但真实安装/回滚夹具不可得；T05 无 WSUS/AU/代理配置、脱敏通过；T06 700 行与 14/30 天窗口、CBS/DISM 尾部 500 行通过；T07 修正后 WinSxS 19,787、DISM CheckHealth 0、非 Installed 包 5；T08 背景更新活动导致 CBS/WU 待重启为 True，未受控创建/清除，L4 重启未执行；T09 受限 PATH/ACL/权限失败分支部分完成；T10 截断/超时/预算模拟通过，完整 runner 超时待补；T11 闸门、备份哈希、SYSTEM 任务回滚测试文件成功；T12 快照恢复与测试残留清理通过。
- **边界**：当前没有 Windows 11 镜像可用，Windows 11 未实测；Windows Server 2022/2025 未覆盖；背景 Windows Update 自动活动（KB5122875、`0x80240438`、TrustedInstaller/TiWorker/wuauclt、CBS/WU 待重启键）干扰干净基线；真实补丁安装/卸载/回滚、受控待重启键、真实重启与完整 runner 超时待补齐；T01 修复后完整双基线未重跑。
- **恢复与清理**：已执行 `stop soft` → `revertToSnapshot pre-win-update-rescue` → `start`，退出码均为 0；测试用户、目录、服务、计划任务均不存在，管理员组保留 Administrator / WsmLabAdmin / xin，桌面仅有 `desktop.ini`；CBS 待重启键属于背景系统状态。测试证据保留在仓库外 `wu-test\`，未进入仓库。
- **静态自检**：本次文档回填后运行 `tools/ops-verify.ps1`、`tools/verify.ps1 -Boot` 与 `git diff --check`；结果记录在对应 `H:\DSH\开发日志\` 收口条目。未执行 `git push`。

## Windows 安全审计（0.2.0-alpha.1，阶段 2 第 3 项）

2026-12-22 启动静态实现，范围为 Windows 10/11 桌面本机安全态势只读取证；本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Windows安全审计.skill` / `WindowsSecurityAudit.skill`；slug `ops-win-security-audit`。
- **技能结构**（`OPSskill/win/ops-win-security-audit/SKILL.md`）：12 节；G0 环境/权限/工具/范围、G1 本地账户/UAC/密码与锁定策略、G2 Defender/ASR/排除项、G3 防火墙/监听/暴露面、G4 BitLocker/TPM/Secure Boot/Device Guard、G5 审计策略/事件与 PowerShell 日志、G6 补丁与待重启摘要、G7 SMB/RDP/WinRM/SSH 远程管理面、G8 交叉验证与汇总。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；单命令/单组/证据/报告的截断与脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；不把单条命令或退出码当结论。
- **脱敏与边界**：令牌、口令、凭据、服务账户、路径、主机/用户/租户标识等以 `<redacted>` 输出；不读取 BitLocker 恢复密钥、凭据库私密内容或用户敏感数据正文。Server 2022/2025 未覆盖，当前无 Windows 11 镜像，Windows 11 未实测。
- **变更分级**：所有修改按 L0–L4 定级并走 `ops-change-safety` 三道闸门；高危变更须人工最后授权，远程/管理面变更须带外控制台 + 可验证 VM 快照 + 可取消延时回滚任务。
- **常见误判**：技能第 9 节共 24 条，覆盖服务 Running 不等于安全健康、Defender 开启不等于全覆盖、防火墙 Profile 状态不等于有效规则、审计策略已配置不等于日志开启、vTPM 存在不等于系统盘已加密、补丁历史不等于补丁已生效、事件条数截断不等于无事件等。
- **测试矩阵**：`docs/win-security-audit-test-matrix.md`，T01–T12，覆盖基线/权限、预算/超时/截断、账户/UAC、Defender/ASR/排除项、防火墙/暴露面、远程管理面、加密与启动安全、审计日志、补丁摘要、L0–L4 闸门、脱敏证据、远程保护/快照恢复；尚未动态执行、不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.1`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 24 份（common 4 / win 15 / linux 5），Windows 菜单 19、Linux 菜单 9、allskill 24。
- **本地自检**：`tools/ops-verify.ps1` → `== 全部通过：1335 项检查`；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过。未执行 `git commit` / `git push`，宿主端插件同步待用户确认。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Windows 安全审计分流）。

---

## Windows 共享与 ACL（0.2.0-alpha.1，阶段 2 第 4 项）

2026-12-22 启动静态实现，范围为 Windows 10/11 桌面本机 SMB 共享、共享权限、NTFS ACL/属主/继承、共享路径链与重解析点、本地身份/有效访问线索、SMB 安全配置、会话/打开文件摘要与异常共享面交叉验证；本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Windows共享与ACL.skill` / `WindowsShareAcl.skill`；slug `ops-win-share-acl`。
- **技能结构**（`OPSskill/win/ops-win-share-acl/SKILL.md`）：12 节；G0 环境/范围/工具、G1 共享清单与路径、G2 共享级权限、G3 NTFS ACL/属主/继承、G4 路径链/重解析点与当前令牌/有效访问线索、G5 SMB 服务端/客户端配置、G6 服务端会话与打开文件摘要、G7 异常共享面/路径/权限/SMB 暴露交叉验证、G8 交叉验证与汇总。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；单命令/单组/证据/报告的截断、对象上限与脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：客户端名、用户名、打开文件路径、凭据、恢复密钥等以 `<redacted>` 输出；不读取文件正文、凭据库私密内容、恢复密钥、TPM owner auth 或 SAM/SECURITY 秘密；不建立远程 SMB/UNC 连接。Server 2022/2025 未覆盖，当前无 Windows 11 镜像，Windows 11 未实测。
- **变更分级**：所有修改按 L0–L4 定级并走 `ops-change-safety` 三道闸门；L3/L4 变更需精确对象、预先审批和备份/回滚/复验准备；高危变更须人工最后授权、带外控制台、可验证 VM 快照与可取消延时回滚。
- **常见误判**：技能第 9 节共 24 条，覆盖共享存在不等于可访问、共享 Allow 不等于 NTFS Allow、Everyone 不等于匿名、Deny 优先、继承/属主/管理员特权旁路、`Get-Acl` 不等于有效访问等。
- **测试矩阵**：`docs/win-share-acl-test-matrix.md`，T01–T12，覆盖基线/预算、共享清单与路径、共享权限、NTFS ACL、路径链/重解析点、身份与有效访问线索、SMB 配置、会话/打开文件隐私、权限/工具缺失、超时/截断、L0–L4 闸门、备份/回滚/复验与清理；尚未动态执行、不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.1`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 25 份（common 4 / win 16 / linux 5），Windows 菜单 20、Linux 菜单 9、allskill 25。
- **本地自检**：`tools/ops-verify.ps1` → `== 全部通过：1390 项检查`；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Windows 共享与 ACL 分流）。
- **2026-12-24 阶段5补强（静态）**：`ops-win-share-acl` 新增 G4.5 凭据冲突与多会话/多身份映射线索的受限 L0 诊断（仅 `Get-SmbConnection`、`Get-SmbMapping`、`cmdkey /list` 非秘密元数据与有界 SMB Operational 事件；禁读秘密/导出、禁远端建连），并补齐 L2/L3/L4 清理分级、非秘密备份、用户重输与回滚边界；常见误判扩为 28 条；测试矩阵扩为 T01–T14（新增 T13/T14）。`ops-win-security-audit` §11、`ops-win-host-triage` D14、`ops-bug-triage` 已补交接/路由；README、RECOVERY_CONTEXT 同步。本轮不新增/合并技能，版本号、UI 版本、engines 与 40 技能总数未变；`ops-verify.ps1` **2790 项全部通过**、`npm run check` 通过、`verify.ps1 -Boot` 4/4 通过、`git diff --check` 通过；未启动测试 VM、未执行 T01–T14 动态测试、未 commit/push。

---

## Windows 进程管家（0.2.0-alpha.1，阶段 3 第 1 项）

2026-12-22 启动静态实现，范围为 Windows 10/11 桌面本机进程诊断与控制门禁，并与 `ops-win-process-provenance`、`ops-win-perf-triage`、`ops-win-service-manager` 明确边界；本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Windows进程管家.skill` / `WindowsProcessManager.skill`；slug `ops-win-process-manager`。
- **技能结构**（`OPSskill/win/ops-win-process-manager/SKILL.md`）：12 节；G0 环境与工具、G1 进程全景、G2 目标身份、G3 资源、G4 进程树、G5 事件、G6 安全边界、G7 线程/模块、G8 汇总。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；单命令/单组/证据/报告的截断、对象上限与脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：命令行、用户名、服务账户、路径与标识等以 `<redacted>` 输出；不读取进程内存正文、私有密钥、凭据或用户文件内容；不自动结束、挂起或修改进程。Server 2022/2025 未覆盖，当前无 Windows 11 镜像，Windows 11 未实测。
- **变更分级**：结束/挂起/恢复进程、调整优先级或亲和性、重启服务宿主、生成 dump 或读取内存等按 L0–L4 定级并走 `ops-change-safety` 三道闸门；高危变更须人工最后授权、带外控制台、可验证 VM 快照与可取消延时回滚。
- **常见误判**：技能第 9 节共 24 条，覆盖高 CPU 不等于泄漏、无响应不等于可结束、同名进程不等于同实例、低占用不等于健康、受保护进程不等于异常、事件缺失不等于没有事件等。
- **测试矩阵**：`docs/win-process-manager-test-matrix.md`，T01–T12，覆盖基线/权限、预算/截断、进程身份与资源、进程树、事件、安全边界、线程/模块、远程/快照保护、脱敏证据、L0–L4 闸门、备份回滚复验与清理；尚未动态执行、不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.1`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 26 份（common 4 / win 17 / linux 5），Windows 菜单 21、Linux 菜单 9、allskill 26。
- **本地自检**：`tools/ops-verify.ps1` → `== 全部通过：1445 项检查`；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补进程管家分流）。

---

## Windows 计划任务管家（0.2.0-alpha.2，阶段 3 第 2 项）

2026-12-22 启动静态实现，范围为 Windows 10/11 桌面本机任务计划程序只读诊断与控制门禁，并与 `ops-win-task-provenance`、`ops-win-perf-triage`、`ops-win-process-manager` 明确边界；本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Windows计划任务管家.skill` / `WindowsScheduler.skill`；slug `ops-win-scheduler`。
- **技能结构**（`OPSskill/win/ops-win-scheduler/SKILL.md`）：12 节；G0 环境/权限/工具、G1 任务清单与状态、G2 触发器语义、G3 动作与目标、G4 运行身份、G5 条件/并发/重启、G6 历史与事件日志、G7 失败链与交叉验证、G8 汇总。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；单命令/单组/证据/报告的截断、对象上限与脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：任务作者/主体、账户名、参数中的口令/令牌、原始 XML 与事件消息等以 `<redacted>` 输出；不读取任务目标文件正文、凭据或用户敏感数据；不自动启用/禁用/运行/停止/修改/注册/注销任务。Server 2022/2025 未覆盖，当前无 Windows 11 镜像，Windows 11 未实测。
- **变更分级**：启用/禁用/运行/停止单个任务及触发器/动作/身份/条件/设置/路径修改按 L0–L4 定级并走 `ops-change-safety` 三道闸门；高危变更须人工最后授权、带外控制台、可验证 VM 快照与可取消延时回滚。
- **常见误判**：技能第 9 节共 24 条，覆盖 `LastTaskResult` 为 0x41301 不等于正常运行、任务名相同不代表同路径、触发器启用不等于条件满足、`NextRunTime` 缺失不等于未配置、任务历史关闭不等于未运行、事件缺失不等于没有执行等。
- **测试矩阵**：`docs/win-scheduler-test-matrix.md`，T01–T12，覆盖基线/权限、预算/截断、任务清单与状态、触发器语义、动作目标、运行身份、条件/并发/重启、历史与事件、失败链交叉、权限/工具缺失、超时/部分完成、L0–L4 闸门、备份/回滚/复验与清理；尚未动态执行、不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 27 份（common 4 / win 18 / linux 5），Windows 菜单 22、Linux 菜单 9、allskill 27。
- **本地自检**：`tools/ops-verify.ps1` → `== 全部通过：1501 项检查`；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Windows 计划任务管家分流）。

## Windows 存储管理（0.2.0-alpha.2，阶段 3 第 3 项）

2026-12-22 启动静态实现，范围为 Windows 10/11 桌面本机磁盘、分区、卷、挂载、文件系统、SMART / Reliability、Storage Spaces 的只读取证与变更门禁；本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Windows存储管理.skill` / `WindowsStorageManager.skill`；slug `ops-win-storage-manager`。
- **技能结构**（`OPSskill/win/ops-win-storage-manager/SKILL.md`）：12 节；G0 环境/权限/工具/平台边界、G1 磁盘/分区布局、G2 卷/挂载/容量/文件系统、G3 文件系统状态、G4 SMART/Reliability、G5 Storage Spaces、G6 存储事件/控制器/驱动/服务/启动链、G7 介质/文件系统/容量/布局/启动盘交叉判定、G8 汇总/风险门禁/提案/盲区。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；单命令/单组/证据/报告的截断、对象上限与脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：磁盘序列号/WWN、卷 GUID、用户目录、域/账户与事件中的敏感串以 `<redacted>` 输出；不读取文件内容、BitLocker 恢复密钥或口令、客户数据；不自动初始化/格式化/分区/清除/修复/离线/删除磁盘或卷，不修改 Storage Spaces、驱动或固件。Server 2022/2025 未覆盖，当前无 Windows 11 镜像，Windows 11 未实测。
- **变更分级**：L0 仅只读取证；L1 非系统卷标签等低影响可逆变更；L2 单卷、非系统的挂载点/盘符映射调整；L3 单卷、非系统、非启动、已备份的受控文件系统检查（非修复扫描；可能写日志或影响 I/O）；L4 初始化/格式化/清除磁盘、分区增删改、磁盘联机/脱机/只读切换、`chkdsk /f` `/r` `/spotfix`、`Repair-Volume` 修复、Storage Spaces 结构变更、驱动/固件、系统/启动盘、批量或高影响操作。`chkdsk`、`Repair-Volume`、`Optimize-Volume` 不属于 L0；修复命令和任何修复参数按 L4，均走 `ops-change-safety` 三道闸门；高危须人工最后授权、带外控制台、可验证快照/外部备份与可取消延时回滚。
- **常见误判**：技能第 9 节共 24 条，覆盖容量不足不等于盘坏、卷只读不等于介质故障、SMART 无告警不等于健康、盘符消失不等于卷丢失、Storage Spaces 降级不等于单盘故障、KB 已知问题不等于本机故障等。
- **测试矩阵**：`docs/win-storage-manager-test-matrix.md`，T01–T12，覆盖基线/权限、预算/截断、磁盘与分区、卷/挂载/容量、文件系统、SMART/Reliability、Storage Spaces、事件与控制器链、工具缺失/无权限/超时、交叉判定、L0–L4 闸门、备份/回滚/复验与清理；尚未动态执行、不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 28 份（common 4 / win 19 / linux 5），Windows 菜单 23、Linux 菜单 9、allskill 28。
- **本地自检**：`tools/ops-verify.ps1` → `== 全部通过：1556 项检查`；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Windows 存储管理分流）。

## Linux 性能揪凶（0.2.0-alpha.2，阶段 3 第 4 项）

2026-12-22 启动静态实现，范围为 Linux 主机 CPU、内存/swap、I/O、负载与进程卡顿的只读取证与性能分级，首批基线为 Ubuntu 24.04.3 Server，其他发行版后续验证；本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Linux性能揪凶.skill` / `LinuxPerfTriage.skill`；slug `ops-linux-perf-triage`。
- **技能结构**（`OPSskill/linux/ops-linux-perf-triage/SKILL.md`）：12 节；G0 环境/权限/工具/范围、G1 总体负载与 CPU、G2 内存/swap/PSI/OOM、G3 进程/线程 TopN、G4 块设备 I/O 与 D 状态、G5 内核/锁/降频/虚拟化、G6 cgroup/容器与限额、G7 交叉验证与时间线、G8 汇总/盲区/报告。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；单命令/单组/证据/报告截断、采样上限、对象上限和脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：用户名、主机名、IP、路径、命令行敏感参数、容器/进程标识与事件中的敏感串以 `<redacted>` 输出；不读取 environ、`/etc/shadow`、私钥、SSH 配置、sudoers 全文或客户数据；只读阶段不结束/挂起进程、不修改内核参数或资源限额、不做负载注入。
- **变更分级**：L0 仅只读取证；L1 单文件低影响且可回滚；L2 单进程/单服务（renice/ionice/affinity/重启）；L3 persistent cgroup/unit 限额、特权 perf/eBPF 或较大暴露面；L4 全局内核/OOM/驱动硬件、负载注入、批量或不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认 → 人工最后授权），高危须人工最后确认、带外控制台、可验证快照与可取消延时回滚；备份位于 `/var/backups/ops-perf-triage/<UTC>-<ID>/`。
- **常见误判**：技能第 9 节共 24 条，覆盖 load average 与 CPU 忙不等价、单次 top、RSS 与内存泄漏、OOM victim、ps %CPU 生命周期累计、iowait 与磁盘瓶颈、MemAvailable 与 PSI、swap 使用与换页压力、cgroup/容器归属、D 状态与远程文件系统、虚拟化 steal、进程名截断/PID 复用、zombie、NUMA、采样开销、时间线对齐等。
- **测试矩阵**：`docs/linux-perf-triage-test-matrix.md`，T01–T12，覆盖基线、CPU 饱和、内存/swap/OOM、I/O/D 状态、PSI/cgroup 不可用、TopN 采样与 PID 复用、cgroup/容器归属、非 root 权限、工具缺失、超时/预算、误判交叉验证、L0–L4 门禁与备份回滚/复验；2026-12-25 T01–T12 已动态只读执行（T02/T04 部分通过、T05 NOT-RUN、T11/T12 静态走查；实际快照偏差见 §8），不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 29 份（common 4 / win 19 / linux 6），Windows 菜单 23、Linux 菜单 10、allskill 29。
- **本地自检**：`tools/ops-verify.ps1` → `== 全部通过：1654 项检查`；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Linux 性能揪凶分流）。

## Linux 进程管家（0.2.0-alpha.2，阶段 3 第 5 项）

2026-12-22 启动静态实现，范围为 Linux 进程/线程生命周期、孤儿与僵尸识别、cgroup/systemd unit/容器/fd/socket 归属及信号控制门禁，首批基线为 Ubuntu 24.04.3 Server，其他发行版后续验证；本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Linux进程管家.skill` / `LinuxProcessManager.skill`；slug `ops-linux-process-manager`。
- **技能结构**（`OPSskill/linux/ops-linux-process-manager/SKILL.md`）：12 节；G0 环境/权限/工具/范围、G1 进程全景与目标选择、G2 目标身份/进程树/生命周期、G3 资源与线程、G4 cgroup/systemd unit/容器归属、G5 fd/文件/监听 socket、G6 状态/等待/OOM/事件与内核线索、G7 控制前置评估与交叉验证、G8 汇总/脱敏/报告与停止。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：用户名、主机名、IP、路径、命令行敏感参数、容器/进程标识与事件中的敏感串以 `<redacted>` 输出；不读取 environ、`/proc/<pid>/mem`、`/etc/shadow`、私钥、SSH 配置、sudoers 全文或客户数据；只读阶段不发送信号、不改优先级/亲和性、不改 cgroup/unit 配额、不做内核参数调整或负载注入。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆、非信号配置调整；L2 单个已核验非关键 PID 的 `SIGTERM`/`SIGSTOP`/`SIGCONT`、`renice`/`ionice`/affinity 或单个非关键服务受控重启；L3 单个已核验非关键 PID 的 `SIGKILL`、持久 cgroup/unit 限额、`oom_score_adj` 或有界跟踪；L4 关键系统进程、按名/批量、全局内核/OOM/命名空间、重启、驱动/固件、负载注入与批量不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、外部备份与可取消延时回滚；`SIGTERM`/`SIGKILL` 明示无内存状态在线回滚。备份位于 `/var/backups/ops-linux-process-manager/<UTC>-<ID>/`。
- **常见误判**：技能第 9 节共 24 条，覆盖 PID 复用、进程名截断、僵尸不等于资源消耗者、孤儿/收养链、D 状态不等于本地磁盘问题、`ps %CPU` 生命周期累计、OOM victim 不等于根因、容器内视图不等于宿主视图、systemd unit/主进程与 cgroup 归属、socket inode 与 fd、权限与空输出、`killall`/`pkill` 与单 PID、`SIGSTOP` 恢复前身份核验等。
- **测试矩阵**：`docs/linux-process-manager-test-matrix.md`，T01–T12，覆盖 Ubuntu 24.04.3 Server 上的干净基线、PID/父子链/陈旧 pidfile/僵尸/孤儿、CPU/线程、systemd/cgroup/容器归属、fd/socket、D 等待/OOM、权限、工具缺失、预算截断、24 条误判交叉验证、L1–L4 门禁/备份/回滚/复验与清理；2026-12-25 已在 Ubuntu 24.04.3 Server 隔离 VM 动态只读执行 T01–T12（T08 部分通过，T11 合成 runner，T12 静态走查；实际快照偏差见矩阵 §8），不虚报全量 PASS，未执行 L1–L4。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 30 份（common 4 / win 19 / linux 7），Windows 菜单 23、Linux 菜单 11、allskill 30。
- **本地自检**：`tools/ops-verify.ps1` → `== 全部通过：1750 项检查`；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Linux 进程管家分流）。

## Linux 软件包管家（0.2.0-alpha.2，阶段 3 第 6 项）

2026-12-22 启动静态实现，范围为 Ubuntu 24.04.3 Server 的 apt + dpkg 包状态、源与密钥信任、锁与事务、半配置/包数据库、依赖、版本/架构/pin/hold、更新历史与内核/重启影响；首批完整基线为 Ubuntu 24.04.3 Server，dnf/rpm 与 zypper/rpm 仅作为发行版适配与能力探测分支，其他发行版后续验证。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Linux软件包管家.skill` / `LinuxPackageManager.skill`；slug `ops-linux-package-manager`。
- **技能结构**（`OPSskill/linux/ops-linux-package-manager/SKILL.md`）：12 节；G0 环境/权限/工具/发行版与范围、G1 锁与事务、G2 源/密钥信任、G3 包状态与 dpkg 数据库、G4 依赖关系、G5 历史与日志、G6 版本/架构/pin/hold/自动更新与内核重启、G7 交叉验证与影响范围、G8 汇总/脱敏/报告与停止。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；82 秒停止启动新探针、88 秒停止采样并进入汇总、90 秒硬截止；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：用户名、主机名、IP、路径、源 URL、仓库凭据、代理口令、密钥与事件中的敏感串以 `<redacted>` 输出；不读取私钥、`/etc/shadow`、auth.conf 凭据、sudoers 全文或客户数据；只读阶段不执行 `apt-get update`、安装/升级/删除、`dpkg --configure`、锁删除、密钥导入、源或 pin/hold 修改、重启。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆配置调整（如单个非关键源元数据修复需按提案）；L2 单个非关键包安装/升级/卸载、单个 apt claim 的释放或配置重读；L3 依赖闭包较大或可影响多个包的安装/升级/降级/卸载、pin/hold 或源优先级调整、缓存清理与包数据库修复；L4 关键包（SSH、systemd、glibc、内核等）、`dist-upgrade`/发行版升级、批量/强制操作、删除锁、密钥/源信任、重启或不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、外部备份与可取消延时回滚；备份位于 `/var/backups/ops-linux-package-manager/<UTC>-<ID>/`。
- **常见误判**：技能第 9 节共 24 条，覆盖 `apt-get update` 不等于安装、`apt-get -s` 仅模拟、`dpkg -l` 首字母状态陷阱、`dpkg --audit` 空输出、锁文件存在、定时器/后台更新、`apt-get clean` 与依赖、`autoremove`、hold 与异常区分、候选非最高版本、未满足依赖、install 改动多包、移除关键包、`--force-all`、`dpkg --verify` 校验差、`NO_PUBKEY`、第三方源、内核包与运行内核、无重启标记、snap/flatpak、日志时间、跨发行版混用、日志空窗、旧版本回滚与重启误判。
- **测试矩阵**：`docs/linux-package-manager-test-matrix.md`，T01–T12，覆盖 Ubuntu 24.04.3 Server 上的干净基线、源/密钥/脱敏、锁与事务竞态、半配置/数据库/依赖、变更前门禁与回滚、版本/架构/pin/hold、日志时间线、内核/重启、权限/工具缺失、RPM/SUSE 能力探测、预算/截断、24 条误判与关键包 L4/带外/快照/延时回滚；2026-12-25 L-05 已在 Ubuntu 24.04.3 Server 隔离 VM 执行 T01–T03、T06–T09、T11、T12 只读/受控夹具批次（实际快照偏差见矩阵 §8；T04 BLOCKED，T05/T10/T13/T14 未执行；整体未全量 PASS）。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 31 份（common 4 / win 19 / linux 8），Windows 菜单 23、Linux 菜单 12、allskill 31。
- **本地自检**：`tools/ops-verify.ps1` → **1839** 项全部通过；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过；`.ps1` UTF-8 with BOM + CRLF、文本类无 BOM + LF 编码检查通过；未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Linux 软件包管家分流）。

## Linux 定时任务管家（0.2.0-alpha.2，阶段 3 第 7 项）

2026-12-22 启动静态实现，范围为 Ubuntu 24.04.3 Server 的 cron / anacron / at / systemd timer 调度定义、触发语义、身份环境、失败与漏跑、重复并发和日志交叉验证；RHEL/SUSE 仅作为能力探测与后续适配。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Linux定时任务管家.skill` / `LinuxScheduler.skill`；slug `ops-linux-scheduler`。
- **技能结构**（`OPSskill/linux/ops-linux-scheduler/SKILL.md`）：12 节；G0 环境/权限/工具/时间基准、G1 调度器服务与管理范围、G2 系统 cron/anacron、G3 用户 crontab 与 at 队列、G4 systemd timer/calendar、G5 目标/身份/环境/权限、G6 下一触发与时间/休眠线索、G7 运行历史/Result/日志与交叉验证、G8 汇总/脱敏/报告与停止。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；82 秒停止启动新探针、88 秒停止采样并进入汇总、90 秒硬截止；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：用户名、主机名、IP、路径、命令行敏感参数、调度输出与事件中的敏感串以 `<redacted>` 输出；不读取私钥、`/etc/shadow`、cron 邮件正文或无关用户数据；只读阶段不写 crontab、不执行 at 操作、不启停或重载调度服务、不改系统时间/时区/时钟。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆配置调整；L2 单个非关键用户/小范围任务或单个 timer 的受控定义修改、启停；L3 系统级 cron/anacron、跨用户任务、批量定义、持久化触发或时间窗口变更；L4 关键远程/SSH/网络/安全相关任务、系统时间/时钟/时区、批量删除、强制操作、重启与不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、外部备份与可取消延时回滚；备份位于 `/var/backups/ops-linux-scheduler/<UTC>-<ID>/`。
- **常见误判**：技能第 9 节共 24 条，覆盖空任务列表、cron active 与任务失败分离、5/6 字段、`%`、cron.d 权限、目录脚本、OnCalendar 与 cron 差异、`list-timers --all`、NEXT 为空、oneshot inactive、LAST 存在、环境差异、脚本权限、用户身份、allow/deny、空日志、输出丢失、重复调度、随机延迟、Persistent、休眠/时区/NTP、atq/atd、RHEL/SUSE、手动执行成功等。
- **测试矩阵**：`docs/linux-scheduler-test-matrix.md`，T01–T12，覆盖 Ubuntu 24.04.3 Server 上的干净基线、cron 语法与 allow/deny、systemd timer 语义、身份/环境/at、高危门禁、时间/时区/休眠、日志与 Result、重复漏跑、非 root/工具缺失、RHEL/SUSE 能力探测、预算/截断、24 条误判与备份回滚复验；尚未动态执行、不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 32 份（common 4 / win 19 / linux 9），Windows 菜单 23、Linux 菜单 13、allskill 32。
- **本地自检**：`tools/ops-verify.ps1` → `== 全部通过：1930 项检查`；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Linux 定时任务管家分流）。

## Linux 存储管理（0.2.0-alpha.2，阶段 3 第 8 项）

2026-12-23 启动静态实现，范围为 Ubuntu 24.04.3 Server 的块设备/分区、fstab/UUID/PARTUUID、LVM、mdraid、文件系统/挂载、swap、systemd mount/swap、SMART/NVMe 与内核存储错误；RHEL/SUSE 仅作为发行版适配与能力探测分支。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Linux存储管理.skill` / `LinuxStorageManager.skill`；slug `ops-linux-storage-manager`。
- **技能结构**（`OPSskill/linux/ops-linux-storage-manager/SKILL.md`）：12 节；G0 基线/权限/工具/虚拟化与范围、G1 块设备与分区、G2 块栈/LVM/mdraid、G3 文件系统/挂载/swap、G4 持久化意图与启动差异、G5 内核与文件系统事件、G6 SMART/NVMe 与专用能力、G7 交叉验证与定向补证、G8 汇总/脱敏/报告与停止。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；82 秒停止启动新探针、88 秒停止采样并进入汇总、90 秒硬截止；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：用户名、主机名、IP、路径、序列号、磁盘设备标识与内核日志中的敏感串以 `<redacted>` 输出；不读取私钥、`/etc/shadow`、客户数据或无关文件；诊断阶段不写分区表、不格式化、不执行会写盘的文件系统检查/修复、不激活或重配 LVM/mdraid/swap、不改 fstab 或 systemd mount/swap。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆配置调整；L2 单个非关键挂载选项或非关键盘挂载/卸载的受控试运行；L3 普通分区、文件系统、swap、LVM LV 或 mdraid 成员的受控变更；L4 系统盘/关键系统分区、格式化、修复会写盘的文件系统、分区表、PV/VG/LV 拓扑、mdraid 结构、根/关键挂载、fstab 根项、强制/批量、内核存储参数与不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、外部备份与可取消延时回滚；备份位于 `/var/backups/ops-linux-storage-manager/<UTC>-<ID>/`。
- **常见误判**：技能第 9 节共 24 条，覆盖设备名漂移、df/inode/配额/薄盘、lsblk 关系、挂载存在不等于 fstab 持久化、缺失设备的 nofail、只读挂载的保护性、对已挂载文件系统执行修复的风险、ext4/xfs/btrfs 状态、LVM thin 数据/元数据、快照与 VG、mdraid 降级、dm 名称、SMART 支持边界、虚拟磁盘、NVMe/SATA 差异、控制器共享错误、fstab UUID/PARTUUID、加密卷外观、远程文件系统、autofs/overlay/tmpfs 与备份不等于数据恢复等。
- **测试矩阵**：`docs/linux-storage-manager-test-matrix.md`，T01–T12，覆盖 Ubuntu 24.04.3 Server 上的干净基线、块设备/分区拓扑、文件系统容量/inode/只读、LVM/thin/快照、mdraid 降级、fstab/swap/UUID/PARTUUID、SMART/NVMe/内核错误与交叉验证、非 root/工具缺失、RHEL/SUSE 能力探测、预算/截断、24 条误判与 L0–L4 门禁/备份/回滚/复验；2026-12-25 已执行 T01–T12（T02/T04 部分通过、T10 环境阻断，其余通过/静态走查；T13/T14 未执行），不虚报完整 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 33 份（common 4 / win 19 / linux 10），Windows 菜单 23、Linux 菜单 14、allskill 33。
- **本地自检**：`tools/ops-verify.ps1` → `== 全部通过：2052 项检查`；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Linux 存储管理分流）。

## Linux 容器排障（0.2.0-alpha.2，阶段 4）

2026-12-23 启动静态实现，范围为 Ubuntu 24.04.3 Server 的 Docker/Podman 运行时、容器健康/重启、镜像/卷、网络/端口/DNS、日志与资源限额；RHEL/SUSE 仅能力探测，Kubernetes/k3s/LXC 不纳入首批。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Linux容器排障.skill` / `LinuxContainerTriage.skill`；slug `ops-linux-container-triage`。
- **技能结构**（`OPSskill/linux/ops-linux-container-triage/SKILL.md`）：12 节；G0 基线/权限/运行时与范围、G1 运行时与守护进程、G2 容器清单/状态/健康/重启/退出、G3 镜像/digest/层/存储、G4 网络/发布端口/IP/DNS/可达性、G5 挂载/卷/可写层/宿主路径、G6 cgroup 限额/CPU/内存/pids/OOM、G7 日志/事件/健康检查与交叉验证、G8 汇总/脱敏/报告与停止。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；82 秒停止启动新探针、88 秒停止采样并进入汇总、90 秒硬截止；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：容器名、镜像 digest、环境变量、secret、命令行、日志和 socket/peer 信息中的敏感串以 `<redacted>` 输出；不读取私钥、secret 文件、无关用户数据或宿主敏感路径；诊断阶段不启动/停止/删除容器，不执行 `exec`，不改 runtime 配置。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆配置调整；L2 单个非关键容器或用户态 runtime 配置的受控启停/试运行；L3 普通容器、镜像/卷、网络/端口或非关键 runtime 参数的受控变更；L4 生产/关键容器、批量删除、卷或数据删除、宿主 runtime/socket/网络/防火墙、资源限额与不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、外部备份与可取消延时回滚；备份位于 `/var/backups/ops-linux-container-triage/<UTC>-<ID>/`。
- **常见误判**：技能第 9 节共 24 条，覆盖容器运行即应用健康、退出码为 0 不等于无故障、重启次数与服务重启、容器视野与宿主视野、健康检查自身故障、空日志与日志驱动、latest 标签与 digest、悬挂镜像/卷仍被使用、可写层与卷、挂载/匿名卷、端口发布与监听/IPv4-IPv6、容器网络 DNS/NAT、rootless/用户命名空间、cgroup 限额与宿主指标、OOM/重启链、stats 瞬时值、daemon/socket 权限、调度器与容器编排边界、日志敏感信息等。
- **测试矩阵**：`docs/linux-container-triage-test-matrix.md`，T01–T12，覆盖 Ubuntu 24.04.3 Server 的干净基线、Docker/Podman 识别与权限、容器状态/健康/重启/退出、镜像/digest/存储、网络/端口/DNS、挂载/卷/可写层、cgroup/OOM、日志/健康检查/runtime 服务、非 root/rootless/脱敏、发行版与编排边界、预算/截断/规模、L0–L4 门禁/备份/回滚/复验；尚未动态执行、不虚报 PASS。**后续状态（2026-12-23）**：已在隔离 Ubuntu 24.04.3 Server VM 执行 T01–T12 动态验证，T07 OOM 子场景未执行/BLOCKED，非全量 PASS（见 `docs/linux-container-triage-test-matrix.md` 第 8 节）。**L-07 补充（2026-12-25）**：补齐 T07 OOM 子场景并完成 T13 PATH 失效模拟，真实非 systemd/RHEL/SUSE 未执行，仍非全量 PASS（见 §8.1）。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 34 份（common 4 / win 19 / linux 11），Windows 菜单 23、Linux 菜单 15、allskill 34。
- **本地自检**：`tools/ops-verify.ps1` → `== 全部通过：2159 项检查`；`tools/verify.ps1 -Boot` → 4/4 全部通过；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Linux 容器排障分流）。

## Windows Server 专项排障（0.2.0-alpha.2，阶段 4）

2026-12-23 启动静态实现，范围为 Windows Server 2022/2025 的 AD DS、DNS Server、DHCP、Group Policy、IIS、RDS 角色分支，区分 Server Core 与 Desktop Experience；排除 Win10/11 桌面、K8s/k3s、Linux 容器、Exchange/SQL 与远程扫描。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Windows Server 专项排障.skill` / `WindowsServerTriage.skill`；slug `ops-win-server-triage`。
- **技能结构**（`OPSskill/win/ops-win-server-triage/SKILL.md`）：12 节；G0 平台/权限/工具/角色与范围、G1 角色清单/站点/拓扑与依赖、G2 AD DS、G3 DNS Server、G4 DHCP、G5 Group Policy、G6 IIS、G7 RDS 与交叉验证、G8 汇总/脱敏/报告与停止。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；82 秒停止启动新探针、88 秒停止采样并进入汇总、90 秒硬截止；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：账号、域名、主机名、共享路径、证书/密钥标识、GPO/站点/作用域/会话信息中的敏感串以 `<redacted>` 输出；不读取口令、私钥、LDAP secret、会话内容或无关用户数据；诊断阶段不修改角色配置、不重启角色服务、不执行远程扫描。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆配置调整；L2 非关键 IIS 站点/应用池的受控停启；L3 单角色配置或普通资源变更（含 IIS 绑定/证书、DHCP 作用域选项、DNS 记录等）按角色窗口和依赖受控执行；L4 触及 AD DS/域控/FSMO/复制/信任、DNS 区域与解析、DHCP 授权/失效转移、全局 GPO、RDS 网关/连接代理/证书、角色安装删除及任何不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、角色原生备份与可取消延时回滚；备份位于 `%ProgramData%\ops-win-server-triage\backups\<UTC>-<ID>\`（AD 域控另需经批准的系统状态/权威备份，不以本地拷贝替代）。
- **常见误判**：技能第 9 节共 24 条，覆盖单台 DC 正常不等于 AD 健康、复制健康与 DNS/时间/网络耦合、DNS 缓存与权威记录、DHCP 租约与授权/失效转移、GPO 链接与安全筛选/应用差异、IIS 站点/应用池/证书/binding、RDS 会话主机/代理/网关分离、Server Core 与 Desktop Experience 差异、角色功能安装与服务运行、域控/站点/角色拓扑、事件日志时区与时间、远程管理面保护、备份不等于可恢复等。
- **测试矩阵**：`docs/win-server-triage-test-matrix.md`，T01–T12，覆盖 Windows Server 2022/2025 的干净基线、AD DS、DNS Server、DHCP、Group Policy、IIS、RDS、多角色拓扑与依赖、非管理员/工具缺失/超时、Server Core/Desktop Experience 与发行版边界、预算/截断/脱敏、L0–L4 门禁/备份/回滚/复验；尚未动态执行、不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 35 份（common 4 / win 20 / linux 11），Windows 菜单 24、Linux 菜单 15、allskill 35。
- **本地自检**：`tools/ops-verify.ps1` → **2260**；`tools/verify.ps1 -Boot` → **4/4**；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Windows Server 专项排障分流）。

## Windows 备份与恢复（0.2.0-alpha.2，阶段 4）

2026-12-23 启动静态实现，范围为 Windows 10/11 与 Windows Server 2022/2025 的 VSS、备份作业、Windows Server Backup/`wbadmin`、系统还原、卷影副本、备份目标容量与恢复前核验；排除第三方备份产品完整恢复、Exchange/SQL 应用恢复、云备份控制台、BitLocker 密钥找回、远程扫描与真实恢复执行。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Windows备份与恢复.skill` / `WindowsBackupRecovery.skill`；slug `ops-win-backup-recovery`。
- **技能结构**（`OPSskill/win/ops-win-backup-recovery/SKILL.md`）：12 节；G0 平台/权限/工具/VSS 范围、G1 VSS 服务与 writer、G2 卷影副本与存储、G3 Windows Server Backup/`wbadmin` 与备份作业、G4 系统保护/还原点与原版本、G5 备份目标与恢复前核验、G6 事件/日志与交叉验证、G7 非管理员/工具缺失/健康边界、G8 汇总/脱敏/报告与停止。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；82 秒停止启动新探针、88 秒停止采样并进入汇总、90 秒硬截止；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：账户、主机名、卷 GUID/UUID、备份作业路径、目标共享、证书/加密标识和日志中的敏感串以 `<redacted>` 输出；不读取口令、私钥、BitLocker 恢复密钥、备份内容或无关用户数据；诊断阶段不改备份配置、不删除卷影副本、不触发恢复。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆配置调整；L2 单个非关键备份计划/还原点的受控试运行；L3 普通备份目标、卷影副本存储、系统保护或非关键备份作业的受控变更；L4 系统盘/关键卷、VSS writer/存储拓扑、删除卷影副本或备份集、目标覆盖、恢复/回滚执行及不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、原生备份与可取消延时回滚；备份位于 `%ProgramData%\ops-win-backup-recovery\backups\<UTC>-<ID>\`，恢复演练须在隔离环境验证可恢复性。
- **常见误判**：技能第 9 节共 24 条，覆盖 VSS writer 稳定/失败与应用程序一致性、卷影副本存在与可恢复、备份作业成功与历史记录、Windows Server Backup 目标与容量、还原点可用性、系统保护状态、卷影存储被自动删除、备份目标可写不等于可恢复、`wbadmin` 版本与权限、计划任务与备份作业状态、远程共享/凭据边界、磁盘空间与备份链依赖、事件日志时间线、BitLocker/加密卷、非管理员、工具缺失、Server Core、第三方备份产品、云备份、恢复操作与生产影响、日志脱敏、盲区外推与备份副本误当可恢复等。
- **测试矩阵**：`docs/win-backup-recovery-test-matrix.md`，T01–T12，覆盖 Windows 10/11 与 Windows Server 2022/2025 的干净基线、VSS、卷影副本、备份作业/历史、Windows Server Backup/`wbadmin`、系统还原/原版本、备份目标容量与恢复前核验、故障注入、权限/工具缺失、平台边界、预算/截断/脱敏、L0–L4 门禁/备份/回滚/复验；尚未动态执行、不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 36 份（common 4 / win 21 / linux 11），Windows 菜单 25、Linux 菜单 15、allskill 36。
- **本地自检**：`tools/ops-verify.ps1` → **2358**；`tools/verify.ps1 -Boot` → **4/4**；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Windows 备份与恢复分流）。

## Linux 安全审计（0.2.0-alpha.2，阶段 4）

2026-12-23 启动静态实现，范围为 Ubuntu 24.04.3 Server 的本机安全审计：账户/组/sudoers、SSH 有效配置与登录记录、监听端口与本地暴露面、防火墙后端与规则、SELinux/AppArmor 与内核安全参数、审计/日志可见性、包更新与待重启摘要、风险证据与加固建议；严格保持只读审计边界，不自动封禁账户、不改 SSH/防火墙/MAC/内核、不升级或重启、不远程扫描、不输出口令哈希/私钥/令牌。RHEL/SUSE 仅做能力探测，本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Linux安全审计.skill` / `LinuxSecurityAudit.skill`；slug `ops-linux-security-audit`。
- **技能结构**（`OPSskill/linux/ops-linux-security-audit/SKILL.md`）：12 节；G0 环境/身份/权限/工具/边界、G1 账户/组/密码字段/sudoers、G2 SSH 有效配置/密钥元数据/登录记录、G3 监听端口与暴露面、G4 防火墙后端与规则收敛、G5 SELinux/AppArmor/内核安全参数/权限位线索、G6 审计日志/日志可见性/补丁与待重启、G7 交叉验证与高风险关联、G8 汇总/风险/门禁/报告。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；82 秒停止启动新探针、88 秒停止采样并进入汇总、90 秒硬截止；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：账户、主机名、IP、SSH 指纹/密钥文件元数据、sudoers 用户、规则标识和日志中的敏感串以 `<redacted>` 输出；不读取口令哈希、私钥、令牌、环境密钥或无关用户数据；诊断阶段不添加/删除账户、不改 sudoers、不改 SSH/防火墙/MAC/内核、不升级或重启、不远程扫描。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆配置调整；L2 非关键安全开关或单个非关键只读审计项的受控启用；L3 单账户/SSH/防火墙规则/服务暴露面的受控变更（按窗口与依赖执行）；L4 涉及 root/管理员组/sudoers、SSH 根登录/认证方式、防火墙后端或默认策略、SELinux/AppArmor 模式、内核安全参数、批量账户、远程管理面与任何不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、原生备份与可取消延时回滚；备份位于 `/var/backups/ops-linux-security-audit/<UTC>-<ID>/`。
- **常见误判**：技能第 9 节共 24 条，覆盖口令策略字段与有效性、SSH 配置文件与有效配置、登录失败次数与真实暴露、监听地址与可达性、防火墙后端与规则显示、UFW 激活与底层规则、SELinux/AppArmor 状态与配置文件、审计规则缺失、日志可见性与权限、补丁级别与 CVE、待重启内核与运行内核、权限位/SUID 线索、非 root 与部分可见性、容器内视图与宿主视图、服务监听与网络路径、时间线与日志时区、远程扫描边界、自动修复风险等。
- **测试矩阵**：`docs/linux-security-audit-test-matrix.md`，T01–T13，覆盖 Ubuntu 24.04.3 Server 的干净基线、账户/组/sudoers、SSH 与登录记录、监听端口与暴露面、防火墙、SELinux/AppArmor、日志/更新/重启、交叉验证、权限与工具缺失、发行版边界、预算/截断/脱敏、L0–L4 门禁/备份/回滚/复验；T13 为非 systemd 边界与 RHEL/SUSE 补丁交接静态设计。**后续状态（2026-12-23）**：已执行部分动态验证，T01/T11/T12 通过，T03/T04 有未执行/不可见分支，非全量 PASS（见 `docs/linux-security-audit-test-matrix.md` 第 8 节）。**L-06 补充（2026-12-25）**：补 T03/T04 分支与 T13 静态复核；真实非 systemd、RHEL/SUSE 与 L1–L4 未执行，仍非全量 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 37 份（common 4 / win 21 / linux 12），Windows 菜单 25、Linux 菜单 16、allskill 37。
- **本地自检**：`tools/ops-verify.ps1` → **2453**；`tools/verify.ps1 -Boot` → **4/4**；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Linux 安全审计分流）。

## Windows Server 故障转移群集排障（0.2.0-alpha.2，阶段 4）

2026-12-23 启动静态实现，范围为 Windows Server 2022/2025 的 WSFC 故障转移群集：节点、Quorum/见证、群集网络、群集角色/资源、依赖与失败策略、群集共享卷及群集事件日志的只读诊断，区分 Server Core 与 Desktop Experience；Hyper-V/SQL Server/Exchange 等应用级恢复不在首批范围。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Windows Server 故障转移群集排障.skill` / `WindowsFailoverClusterTriage.skill`；slug `ops-win-cluster-triage`。
- **技能结构**（`OPSskill/win/ops-win-cluster-triage/SKILL.md`）：12 节；G0 平台/权限/工具/边界、G1 群集与节点清单、G2 节点与 Quorum/见证、G3 群集网络、G4 群集角色/资源与依赖、G5 群集共享卷、G6 事件与日志、G7 交叉验证与依赖链、G8 汇总/脱敏/报告与停止。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；82 秒停止启动新探针、88 秒停止采样并进入汇总、90 秒硬截止；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：群集名、节点名、IP、资源 GUID、共享路径、证书/密钥材料、账户与日志中的敏感串以 `<redacted>` 输出；不输出口令、私钥、令牌；诊断阶段不切换节点、不修改群集配置、不启停群集服务、不迁移角色。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆配置调整；L2 单个非关键群集角色/资源的受控重启；L3 非关键群集网络、资源属性或失败策略的受控变更；L4 涉及节点上下线、Quorum/见证、群集网络主干、群集共享卷、核心角色、域/身份或任何不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、群集原生备份与可取消延时回滚；备份位于 `%ProgramData%\ops-win-cluster-triage\backups\<UTC>-<ID>\`。
- **常见误判**：技能第 9 节共 24 条，覆盖节点在线与群集健康、Quorum 类型与节点票数、见证盘/共享见证可访问性与仲裁、群集网络 DNS/路由/网卡绑定、角色资源归属与依赖、失败策略与重试、群集共享卷与普通卷、Server Core 与 Desktop Experience 工具差异、事件日志时区、群集服务与节点服务混淆、资源管理器与资源状态、VM 依赖、应用级恢复边界、回滚与快照边界等。
- **测试矩阵**：`docs/win-cluster-triage-test-matrix.md`，T01–T12，覆盖 Windows Server 2022/2025 的干净基线、节点与 Quorum/见证、群集网络、角色/资源/依赖、群集共享卷、事件与日志、故障注入、Server Core/Desktop Experience 边界、权限/工具缺失、预算/截断/脱敏、L0–L4 门禁/备份/回滚/复验；尚未动态执行、不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 38 份（common 4 / win 22 / linux 12），Windows 菜单 26、Linux 菜单 16、allskill 38。
- **本地自检**：`tools/ops-verify.ps1` → **2565**；`tools/verify.ps1 -Boot` → **4/4**；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Windows Server 故障转移群集排障分流）。

---

## Linux 备份与恢复（阶段 4，2026-12-23）

2026-12-23 启动静态实现，范围为 Ubuntu 24.04.3 Server 的备份任务与调度、备份目标容量与保留、LVM/btrfs/ZFS 快照、归档/仓库与增量链、恢复就绪性及故障证据只读诊断；RHEL/SUSE 仅能力探测，严格保持只读取证边界，实际恢复、删除备份或快照、修改保留或加密策略属于高风险提案。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Linux备份与恢复.skill` / `LinuxBackupRecovery.skill`；slug `ops-linux-backup-recovery`。
- **技能结构**（`OPSskill/linux/ops-linux-backup-recovery/SKILL.md`）：12 节；G0 环境/权限/工具/边界、G1 备份任务与调度配置、G2 目标/容量/保留、G3 LVM/btrfs/ZFS 快照、G4 归档/仓库与增量链、G5 恢复就绪性、G6 日志与任务失败证据、G7 交叉验证、G8 汇总/脱敏/报告与停止。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；82 秒停止启动新探针、88 秒停止采样并进入汇总、90 秒硬截止；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：备份路径、目标地址、账户、快照名称、凭据与敏感串以 `<redacted>` 输出；不输出口令、私钥、令牌；诊断阶段不执行恢复、不删除备份或快照、不改保留/加密策略。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆配置调整；L2 单个非关键备份任务的受控启停；L3 非关键保留、目标或快照元数据的受控变更；L4 涉及实际恢复、删除备份/快照、加密/保留策略、关键数据或任何不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、独立备份与可取消延时回滚；备份位于 `/var/backups/ops-linux-backup-recovery/<UTC>-<ID>/`。
- **常见误判**：技能第 9 节共 24 条，覆盖“有备份任务=可恢复”、文件存在与可读、快照存在与数据一致、增量链完整与最新备份、仓库加密与密钥可用性、权限隐藏与盲区、目标全/不可写、任务成功但无产物、保留策略与候选对象、跨文件系统、远程目标不可达、时间与时区、只读挂载、归档解包与磁盘空间、元数据恢复与数据恢复、Oracle/VM 虚拟机磁盘排除、非原生格式、日志时间线、执行身份、调度器与 backup 状态、误把快照当备份、恢复演练覆盖、权限/工具缺失、脱敏与凭据等。
- **测试矩阵**：`docs/linux-backup-recovery-test-matrix.md`，T01–T13，覆盖 Ubuntu 24.04.3 Server 的干净基线、备份任务与调度、目标容量/保留、LVM/btrfs/ZFS 快照、归档/仓库与增量链、恢复就绪性、故障注入、权限/工具缺失、预算/截断/脱敏、L0–L4 门禁/备份/回滚/复验。**后续状态（2026-12-24）**：已在隔离 Ubuntu 24.04.3 Server VM 完成首轮动态验证；实际恢复、删除备份或快照、修改保留或加密策略未执行（见 `docs/linux-backup-recovery-test-matrix.md` 第 8 节）。**后续状态（2026-12-25）**：L-11 在隔离 Ubuntu VM 内以只读 busybox 容器完成 T13 非 systemd/缺工具/无权限边界补测（部分通过；真实非 systemd 主机/其他发行版与空输出未执行；实际恢复/删除/保留/加密未执行，见矩阵 §8.1）。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 39 份（common 4 / win 22 / linux 13），Windows 菜单 26、Linux 菜单 17、allskill 39。
- **本地自检**：`tools/ops-verify.ps1` → **2664**；`tools/verify.ps1 -Boot` → **4/4**；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Linux 备份与恢复分流）。

---

## Windows Server Hyper-V 排障（阶段 4，2026-12-23）

2026-12-23 启动静态实现，范围为 Windows Server 2022/2025 的 Hyper-V 宿主机与虚拟机：Hyper-V 角色与管理服务、VM 清单与运行状态、Generation/启动失败、检查点与 VHDX/AVHDX 链、虚拟交换机与网卡、CPU/内存/NUMA 资源、Integration Services/Heartbeat、Hyper-V 事件与 Worker 的只读诊断，区分 Server Core 与 Desktop Experience；Windows Server 2016/2019 与 Win10/11 客户端 Hyper-V 仅能力探测，VMware/VirtualBox、K8s/k3s/LXC 与客体操作系统整体深度排障不在首批。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **展示名**：`Windows Server Hyper-V 排障.skill` / `WindowsHyperVTriage.skill`；slug `ops-win-hyperv-triage`。
- **技能结构**（`OPSskill/win/ops-win-hyperv-triage/SKILL.md`）：12 节；G0 操作系统/Hyper-V 角色/权限/适用性、G1 Hyper-V 角色/宿主机管理与工作进程健康、G2 VM 清单/运行状态/Generation/版本/启动失败、G3 虚拟磁盘/AVHDX/检查点链/容量、G4 虚拟交换机/VM 网卡/VLAN/端口 ACL/上行链路、G5 CPU/内存/动态内存/NUMA/宿主争用、G6 Integration Services/Heartbeat/时间同步/事件、G7 交叉验证与补证、G8 汇总/盲区/报告与停止。
- **预算与截断**：整轮 90 秒、顶层探针 ≤60 条、统一 8 个状态与优先级；82 秒停止启动新探针、88 秒停止采样并进入汇总、90 秒硬截止；单命令/单组/证据/报告截断、采样和对象上限及脱敏规则见技能第 2 节。
- **统一状态（8 个）**：正常 / 异常 / 不确定 / 未检查 / 无权限 / 不适用 / 工具缺失 / 超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常。
- **脱敏与边界**：主机名、VM 名、路径、SMB 名称、IP、GUID、VHDX 路径、事件消息载荷中的敏感串以 `<redacted>` 输出；不输出口令、私钥、令牌或磁盘内容；诊断阶段不改 VM 配置、不启停 VM、不删除/合并检查点、不改虚拟交换机、不重启 vmms。
- **变更分级**：L0 仅只读取证；L1 仅 common 可接受的低影响、可逆配置调整；L2 单个非关键 VM 的受控优雅启停/重启；L3 单 VM 配置、资源、检查点元数据或单块虚拟网卡的受控变更；L4 涉及宿主重启、vmms/vmcompute 重启、管理 vSwitch/上行链路、集群/CSV/存储池、删除 VM/VHD/检查点链、合并检查点、安装/卸载 Hyper-V 角色、批量启停、生产 VM 导出/迁移/在线重启或任何不可逆操作。所有 >L0 走 `ops-change-safety` 三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权），高危须带外控制台、可验证 VM 快照、Hyper-V 原生导出/检查点备份与可取消延时回滚；备份位于 `%ProgramData%\ops-win-hyperv-triage\backups\<UTC>-<ID>\`。
- **常见误判**：技能第 9 节共 24 条，覆盖宿主服务健康与 VM 状态、VM 运行不代表应用正常、检查点与备份的差异、检查点链与 AVHDX 影响、动态 VHDX 膨胀与磁盘容量、虚拟交换机端口与外部网络连通、VLAN/端口 ACL、Server Core 无 GUI 工具差异、Hyper-V 管理器与 PowerShell 版本差异、集成服务与心跳状态、时间同步与时区、事件日志与 Hyper-V-Worker/VMMS/VMCompute 通道、CPU/内存/动态内存/低内存线索、NUMA/宿主争用、Guest 与宿主视角、存储与 CSV、集群与独立主机边界、Win10/11 客户端 Hyper-V 限制等。
- **测试矩阵**：`docs/win-hyperv-triage-test-matrix.md`，T01–T12，覆盖 Windows Server 2022/2025 的干净基线、Hyper-V 角色与宿主服务、VM 清单/状态/启动失败、检查点/VHDX/AVHDX、虚拟交换机/网络、资源/集成服务/事件、故障注入与恢复、Server Core/Desktop Experience 边界、权限/工具缺失、预算/截断/脱敏、L0–L4 门禁/备份/回滚/复验；尚未动态执行、不虚报 PASS。
- **版本与计数**：`package.json` = `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；技能 40 份（common 4 / win 23 / linux 13），Windows 菜单 27、Linux 菜单 17、allskill 40。
- **本地自检**：`tools/ops-verify.ps1` → **2766**；`tools/verify.ps1 -Boot` → **4/4**；`git diff --check` 通过；编码检查通过（.ps1 为 UTF-8 with BOM，文本类无 BOM + LF）。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1`、`tools/win-provenance.ps1` 与其他现有技能正文（仅 `ops-bug-triage` 补 Windows Server Hyper-V 排障分流）。

---

## 阶段6：Windows 资源管理与专项能力补强（静态，2026-12-24）

2026-12-24 完成阶段6 P0/P1 最小补强；不新增/合并技能，保持 40 份（common 4 / win 23 / linux 13），Windows 菜单 27、Linux 菜单 17、allskill 40；版本号、UI 包版本与 `engines.dsh` 均未修改。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **计划任务**：`ops-win-scheduler` 新增本地账户/SID 只读核对、按任务过滤的 Operational 事件查询与 System 通道口径；测试矩阵扩为 T01–T14。
- **存储管理**：`ops-win-storage-manager` 修复事件“先截断、后过滤”，补 Storage Spaces Operational 通道与坏道 L0 直接证据边界；测试矩阵扩为 T01–T14。
- **性能揪凶**：`ops-win-perf-triage` 补按物理盘延迟/IOPS/队列及进程 I/O 关联，结束/重启进程风险对齐 `ops-win-process-manager`；新增 `docs/win-perf-triage-test-matrix.md`（T01–T12，仅静态设计与本地自检，未执行隔离 VM 动态测试）。
- **空间画像**：`ops-win-sysdisk-clean` 与 `ops-win-fulldisk-clean` 落实扫描深度、数量、超时上限及重解析点递归保护。
- **安全修复**：`tools/win-provenance.ps1` 统一脱敏命令行、动作参数、任务 XML、对象/JSON 与 Markdown 输出；`ops-win-newpc-check` 的 BitLocker 恢复密码改为仅输出存在性/长度，不回显明文。
- **路由与测试**：`ops-win-process-manager` 补句柄/等待链工具盲区与异常进程交接，测试矩阵扩为 T01–T13；`ops-win-security-audit` §11、`ops-win-host-triage` D3/D5/D6/D10 与 `ops-bug-triage` 补交接/路由。
- **断言与自检**：`tools/ops-verify.ps1` 更新并新增断言，当前 **2860** 项；`ops-verify.ps1` → `== 全部通过：2860 项检查`，`npm run check` 通过（DSH 0.3.0-rc.5），`tools/verify.ps1 -Boot` 通过（默认 DSH 0.2.2-rc.5；另以 `-DshRoot <npm 工作区根>` 验证 DSH 0.3.0-rc.5 通过），`git diff --check` 通过，编码检查通过。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1` 或其他无关技能正文；本轮 18 个现有文件 + 1 个新增矩阵文档。

---

## 阶段8：Linux 基础运维能力补齐（静态，2026-12-25）

2026-12-25 完成阶段8 P0 最小补强；不新增/合并技能，保持 40 份（common 4 / win 23 / linux 13），Windows 菜单 27、Linux 菜单 17、allskill 40；版本号、UI 包版本与 `engines.dsh` 均未修改。本轮只做静态实现与本地自检，不启动测试 VM、不执行动态测试。

- **网络急救**：`ops-linux-net-rescue` G8 增加 timesyncd/chrony/ntpd 只读 NTP 证据、工具缺失/无权限/超时状态，补向 `ops-linux-service-manager` 的交接；测试矩阵扩为 T01–T13（T13 为静态设计）。
- **服务管理**：`ops-linux-service-manager` G4 增加 `Environment=` 输出脱敏、`getent -s files` / `passwd -S` 本地账户存在与锁定核对；补非 systemd/其他发行版边界；测试矩阵扩为 T01–T14（T13/T14 为静态设计）。
- **磁盘清理**：`ops-linux-disk-clean` 统一扫描根上限为最多 6 个，G5 增补 `/etc/logrotate.conf`、`/etc/logrotate.d/`、`logrotate.timer` 与轮转状态的只读证据，补发行版/非 systemd 边界；测试矩阵扩为 T01–T14（T13/T14 为静态设计）。
- **断言与自检**：`tools/ops-verify.ps1` 更新并新增断言，当前 **2894** 项；`ops-verify.ps1` → `== 全部通过：2894 项检查`，`npm run check` 通过（DSH 0.3.0-rc.5），`tools/verify.ps1 -Boot` 通过（默认 DSH 0.2.2-rc.5；另以 `-DshRoot <npm 工作区根>` 验证 DSH 0.3.0-rc.5 通过），`git diff --check` 通过，编码检查通过。未执行 `git commit` / `git push`。
- **范围约束**：未修改 `package.json`、`engines.dsh`、`tools/verify.ps1` 或其他无关技能正文；本轮 10 个现有文件，无新增技能/矩阵文档。

---

## 阶段9：Linux 系统资源与软件管理（静态，2026-12-25）

2026-12-25 完成阶段9 P1 最小补强；不新增/合并技能，保持 40 份（common 4 / win 23 / linux 13），Windows 菜单 27、Linux 菜单 17、allskill 40；版本号、UI 包版本与 `engines.dsh` 均未修改。本轮只做静态实现与本地自检，不启动测试 VM、不执行新的动态测试。

- **软件包管理**：`ops-linux-package-manager` 新增 DNF/RPM 与 ZYPP/RPM 实际只读分支，覆盖 G0 工具/发行版识别、G1 锁与活跃进程、G2 仓库/信任/缓存、G3 `rpm -q` 包状态、G4 缓存更新/依赖/候选、G5 补丁/历史/日志、G6 自动更新/重启线索与状态收敛；DNF 使用 `--cacheonly`，ZYPP 使用 `--no-refresh --non-interactive`，静态设计待对应发行版 VM 验证；测试矩阵扩为 T01–T14（T13/T14 为静态设计）。
- **安全审计**：`ops-linux-security-audit` 补非 systemd 边界说明，RHEL/SUSE 补丁明细交 `ops-linux-package-manager`；测试矩阵扩为 T01–T13（T13 为静态设计）。
- **入口分流**：`ops-linux-host-triage` D13 的 DNF 检查改为 `dnf --cacheonly -q check-update`，D2/D14 配可执行 `redact` 过滤（账号以 `acct-<uid>` 显示、密码状态只用 `passwd -S` 计数、不直接读取 `/etc/shadow`），并补四项 P1 主责技能深挖交接；`ops-linux-quick-triage` 增加同样四项交接句。
- **文档校正**：README、HANDOFF 中 container/security/backup 的过期动态状态已按测试矩阵更正；README、RECOVERY_CONTEXT 同步当前断言数。
- **断言与自检**：`tools/ops-verify.ps1` 更新并新增断言，当前 **2945** 项；`ops-verify.ps1` → `== 全部通过：2945 项检查`，`npm run check` 通过（DSH 0.3.0-rc.5），`tools/verify.ps1 -Boot` 通过（默认 DSH 0.2.2-rc.5；另以 `-DshRoot <npm 工作区根>` 验证 DSH 0.3.0-rc.5 通过），`git diff --check` 通过，编码检查通过。未执行 `git commit` / `git push`。
- **范围约束**：10 个现有文件，无新增/删除技能或测试矩阵文件；未修改 `package.json`、`engines.dsh`、`tools/verify.ps1` 与无关技能正文。

---

## 阶段10：Linux 专项能力扩展（静态，2026-12-25）

2026-12-25 完成阶段10 P2 最小补强；不新增/合并/拆分技能，保持 40 份（common 4 / win 23 / linux 13），Windows 菜单 27、Linux 菜单 17、allskill 40；版本号、UI 包版本与 `engines.dsh` 均未修改。本轮只做静态实现与本地自检，不启动测试 VM、不执行新的动态测试；数据库及中间件专项按评估暂缓新增。

- **存储管理**：`ops-linux-storage-manager` 增加 `zfs`/`zpool` 只读探针分支、非 systemd 边界说明与向 `ops-linux-container-triage` / `ops-linux-backup-recovery` 的交接；测试矩阵扩为 T01–T14（T13/T14 为静态设计）。
- **容器/调度/备份边界**：`ops-linux-container-triage` 补非 systemd 边界及向 `ops-linux-backup-recovery` 的交接；`ops-linux-scheduler` 补非 systemd 边界及向 backup-recovery/container-triage/storage-manager 的交接；`ops-linux-backup-recovery` 补非 systemd 边界，保持只读优先与 L4 门禁不变。
- **入口分流**：`ops-linux-quick-triage` 与 `ops-linux-disk-clean` 补容器/存储/调度/备份四项 P2 深挖入口；`ops-linux-disk-clean` 对应矩阵新增 T15（仅静态设计，不改写旧动态记录）。
- **测试矩阵**：5 份现有矩阵同步更新（container T01–T13、storage T01–T14、scheduler T01–T13、backup T01–T13、disk-clean T01–T15）；新增用例均标注静态设计，既有动态测试结果保持不变。
- **断言与自检**：`tools/ops-verify.ps1` 更新并新增断言，当前 **2998** 项；`ops-verify.ps1` → `== 全部通过：2998 项检查`，`npm run check` 通过（DSH 0.3.0-rc.5，33 个插件名可解析），`tools/verify.ps1 -Boot` 通过（默认 DSH 0.2.2-rc.5；另以 `-DshRoot <npm 工作区根>` 验证 DSH 0.3.0-rc.5 通过，均 4/4），`git diff --check` 与编码检查通过。未执行 `git commit` / `git push`。
- **范围约束**：15 个现有文件，无新增/删除技能、测试矩阵或其它文件；未修改 `package.json`、`engines.dsh`、`tools/verify.ps1` 与无关技能正文；未触碰受保护目录与 `H:\DSH\09word`，未启动测试 VM。

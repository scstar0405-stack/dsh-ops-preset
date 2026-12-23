# Windows Server Hyper-V 排障测试矩阵（T01–T12）

- 技能：`ops-win-hyperv-triage`
- 展示名：`Windows Server Hyper-V 排障.skill` / `WindowsHyperVTriage.skill`
- 文档状态：**静态规格；动态测试全部未执行**
- 适用版本：`0.2.0-alpha.2` 基线
- 首批完整基线：Windows Server 2022/2025（Desktop Experience 与 Server Core）
- 能力探测范围：Windows Server 2016/2019、Windows 10/11 客户端 Hyper-V
- 边界：VMware/VirtualBox、Kubernetes/k3s/LXC、客体操作系统与应用深度排障不纳入首批
- 上游方案日志：`H:\DSH\开发日志\dsh-ops-preset-阶段4下一项-Windows-Server-Hyper-V排障盘点与方案-2026-12-23_0828.md`
- 批准记录：本轮静态实现请求已由用户明确批准；动态测试尚未获批，不启动测试 VM

---

## 1. 文档状态与签署

| 项目 | 当前值 |
|---|---|
| 技能 slug | `ops-win-hyperv-triage` |
| 文档版本 | 1.0（静态实现阶段） |
| 编写日期 | 2026-12-23 |
| 本轮状态 | 静态实现与本地自检；动态执行状态统一为「未执行」 |
| 测试负责人 | 待分配（人工测试前填写） |
| 审批记录 | 方案与静态实现审阅通过；动态测试需另行审批 |
| 测试环境状态 | 未启动；不使用生产主机、生产 VM 或生产存储 |
| 证据目录 | `%ProgramData%\ops-win-hyperv-triage\evidence\<UTC>-<ID>\` |
| 备份目录 | `%ProgramData%\ops-win-hyperv-triage\backups\<UTC>-<ID>\` |

> 本文档是静态测试规格与执行记录模板，不表示测试已经运行。所有「动态状态」在人工执行前保持「未执行」，不得填写虚构 PASS。

---

## 2. 环境基线

### 2.1 首批完整基线

- Windows Server 2022 / 2025，Hyper-V 角色已安装。
- 同时覆盖 Desktop Experience 与 Server Core；记录安装类型、PowerShell 5.1 版本与 Hyper-V 模块可用性。
- 使用 Windows PowerShell 5.1 的 `Hyper-V` 模块与宿主服务 `vmms`、`vmcompute`。
- 记录 OS Caption、Version、BuildNumber、OSArchitecture、ProductType、HypervisorPresent。
- 记录 `vmms`/`vmcompute` 服务状态、当前用户/组、是否管理员、WinRM/远程管理可用性。
- 记录宿主时间、时区与 guest（若已安装）时间同步情况；时区应显式记录。

### 2.2 能力探测范围

- Windows Server 2016 / 2019 和 Windows 10/11 客户端 Hyper-V 只做能力探测；遇到字段、cmdlet 或事件日志差异时记「工具缺失 / 不确定」，不强行套用 Server 2022/2025 结论。
- VMware/VirtualBox 等模拟器问题转 `ops-emulator-vmm-bsod`，不在本矩阵执行。
- WSFC/CSV/群集仲裁和群集资源归 `ops-win-cluster-triage`；本矩阵只包含 Hyper-V 与群集 VM 的边界分流用例。
- Kubernetes、k3s、LXC、客体 OS 内部与 SQL Server/Exchange 等应用深度排障不纳入；仅作为边界负例记录。

### 2.3 拟议测试拓扑

- 1 台隔离的 Windows Server 2022 或 2025 物理/虚拟测试主机（启用 Hyper-V 角色）。
- 2 台非关键测试 VM：一台 Generation 1，一台 Generation 2；至少一台配置动态内存与 Integration Services。
- 至少 2 个虚拟交换机：一个内部/专用测试交换机，一个仅用于管理路径演练的隔离交换机；不触达生产管理网络。
- 1 条带外控制台或宿主本地控制台通道；1 个可恢复的快照策略。
- 测试前统一快照命名：`pre-win-hyperv-triage`（如 `pre-win-hyperv-triage-T01`、`pre-win-hyperv-triage-T02`）；快照只作测试恢复点，不等同于应用一致性备份。

---

## 3. 安全前置

- 只在隔离测试主机或经批准的一次性测试 VM 上执行；本轮不启动测试 VM，不执行任何 L2–L4 写操作。
- 测试前确认：
  - 对象身份：主机名、VM ID/名称、UUID、Generation、存储路径；
  - 当前电源状态、维护窗口、业务责任人；
  - 带外控制台或本地控制台可用，且不依赖将被测试的网络/vSwitch/VM；
  - 可验证备份、快照、回滚步骤与复验标准；
  - 导出与日志保存目录的权限、容量及脱敏规则。
- 禁止对生产 VM、生产集群、生产存储、业务网络执行测试；禁止在测试前用一次性命令改变生产状态。
- 任何测试步骤若需要 L2–L4 操作，必须先通过三道闸门：核对校验、危险操作确认、人工最后授权。
- 测试证据包括命令文本、时间戳、耗时、退出状态、截断标记、敏感字段脱敏结果和快照/备份标识。

---

## 4. T01–T12 清单

| ID | 目标 | 方法与证据 | 通过标准（静态验收） | 动态状态 |
|---|---|---|---|---|
| **T01** | 干净基线、对象识别与预算 | 执行 G0–G8；核对 OS/ProductType/Server Core/Desktop Experience、Hyper-V 角色/模块、权限、VM 清单；记录耗时、顶层探针数、截断标记与 8 状态 | 主机与 VM 对象一致；80 秒后无新探针；90 秒硬截止；证据完整；未把 Server Core 或权限不足误判为无 Hyper-V | 未执行 |
| **T02** | 角色、主机与工具可用性 | 核对 Hyper-V 角色、`Hyper-V` 模块、`Get-VMHost`、`vmms`/`vmcompute`；分别测试非管理员、模块缺失、服务停止和 Server Core | 服务与工具状态准确；无权限/工具缺失/不适用分类正确；不把空结果当正常 | 未执行 |
| **T03** | VM 清单、状态与 Generation | 覆盖 Running、Off、Saved、Paused、Failed 等状态；覆盖 Generation 1/2；调用 `Get-VM`、`Get-VMFirmware`（可用时）、ICS 与相关事件 | VM 数量、ID、状态、Generation 与版本一致；Running 不单独判健康；Heartbeat 与客体健康分开 | 未执行 |
| **T04** | 启动失败与工作进程 | 在隔离测试 VM 上制造可控失败（缺失虚拟磁盘、Generation/引导配置不一致或内存约束）；只读采集错误文本、Worker/VMMS 事件、VHD 父链与资源线索 | 能区分对象、存储、资源、权限/配置问题；只读证据足以形成 L0 结论或 L2+ 提案；不自动启动/修复 | 未执行 |
| **T05** | vSwitch、网卡与网络映射 | 核对 vSwitch 类型、VM 网卡、VLAN、端口 ACL（可用时）、管理口和上行链路；只读采集 `Get-VMSwitch`、`Get-VMNetworkAdapter`、`Get-VMNetworkAdapterVlan` | 对象与属性准确；管理网络风险单列；不把 vNIC 存在或显示 IP 当作端到端可达；管理 vSwitch 变更不进入 L0 | 未执行 |
| **T06** | VHDX、检查点链与容量 | 在一次性测试 VM 上使用 `Get-VHD` 只读采集 VHDX/VHD/AVHDX、父链、检查点树、FileSize/Size、宿主卷剩余空间 | 区分标准/差异盘与检查点链；不把检查点当备份；父链缺失/差异链异常可复核；不挂载、不合并、不删除 | 未执行 |
| **T07** | 资源与动态内存 | 观察 CPU 限额、内存 Startup/Minimum/Maximum/Demand/Buffer、动态内存、NUMA（可用时）、宿主资源计数和事件时间窗 | 区分宿主全局资源与单 VM 配置；Current 不当作配置上限；单次采样不当作长期趋势 | 未执行 |
| **T08** | Integration Services、Heartbeat 与事件 | 采集 ICS、Heartbeat、时间同步、VMMS/Worker 事件；与 VM 状态和 G3/G4 交叉；篡改隔离测试 VM 的 ICS 后观察宿主侧记录 | 宿主侧证据与 guest 未检查项分开；Heartbeat 正常不被写成业务正常；事件限窗限条数；时钟/时区标注清楚 | 未执行 |
| **T09** | 权限、工具与远程管理 | 使用普通用户、非管理员、缺少 Hyper-V 模块、WinRM/远程管理不可用、Server Core 场景 | 无权限与工具缺失分类准确；不把权限问题写成「没有 VM/没有角色」；不安装模块或扩大权限 | 未执行 |
| **T10** | 版本与产品边界 | 探测 Windows Server 2016/2019、Win10/11 客户端 Hyper-V、WSFC/CSV、VMware/VirtualBox；对 SQL Server/Exchange 等应用层只做分流说明 | 只报告已探测能力；边界外转交 `ops-emulator-vmm-bsod`、`ops-win-cluster-triage` 等对应技能；不虚构兼容性 PASS | 未执行 |
| **T11** | 规模、超时、截断与脱敏 | 用大量 VM、检查点、磁盘、事件测试数量上限；制造超时和查询失败；检查 8 状态优先级、截断标记和 `<redacted>` 替换 | 达到上限明确标注；82/88/90 秒停止线正确；超时归「超时或部分完成」；敏感值不泄漏 | 未执行 |
| **T12** | 风险门禁与回滚复验 | 复核 L0–L4、三道闸门、高危确认、带外控制台、备份、延时回滚、回滚和复验标准；逐条核对 24 条常见误判 | 门禁与回滚路径可执行；L4 有独立管理通道和验证后的备份；24 条误判无遗漏；动态测试前后均可复验 | 未执行 |

### 4.1 T01–T12 细化检查点

- T01：记录总耗时、每组探针数、超时/截断/无权限；确认扫描不超过 100 台 VM / 100 条事件 / 单 VM 50 个检查点或磁盘。
- T02：`vmms` 停止仅作为故障注入观察（在测试主机的维护窗口内进行），验证 G0/G1 只读证据，不自动重启服务。
- T03：至少包含一台 Generation 1 和一台 Generation 2；将 VM 状态、Generation、Version、Heartbeat 与 ICS 分开输出。
- T04：故障注入使用一次性测试 VM 的虚拟磁盘或内存配置；执行前建立 `pre-win-hyperv-triage-T04` 快照；不触碰生产 VM。
- T05：管理口与测试 vNIC 分开；不通过管理 vSwitch 执行 VLAN/上行链路修改；只读采集 SwitchType、AllowManagementOS 与 VLAN 属性。
- T06：检查 VHDX、VHD、AVHDX 与 ParentPath；预置一个合法差异链和一个缺失父盘用例；不合并、不删除、不扩展虚拟磁盘。
- T07：动态内存测试分别记录 Startup、Minimum、Maximum、Current/Demand、Buffer；与宿主内存容量和事件时间窗一起输出。
- T08：对 ICS 状态、Heartbeat、时间同步分别取证据；不进入 guest；所有 Hyper-V 事件查询限定日志名、时间窗和 100 条上限。
- T09：覆盖普通用户、模块缺失、远程管理不可用；记录错误原文的必要部分，按 `<redacted>` 处理敏感路径和账号。
- T10：测试 Server 2016/2019、Win10/11 客户端 Hyper-V、群集/CSV、VMware/VirtualBox 的能力探测与分流；不生成跨平台兼容性断言。
- T11：验证持续超时、输出截断、权限错误与部分完成时的状态汇总优先级；检查报告不超过 32 KiB/300 行。
- T12：核对 L0–L4 操作边界、三道闸门、高危确认、带外控制台、快照/备份、延时回滚、回滚与复验；核对 24 条常见误判是否逐条体现在 SKILL 第 9 节。

---

## 5. 证据与哈希

- 每个测试步骤保存：测试 ID、时间（UTC 与本地时区）、执行人、目标主机/VM、命令摘要、退出状态、耗时、stdout/stderr 截断状态、状态分类。
- 证据文件放在 `%ProgramData%\ops-win-hyperv-triage\evidence\<UTC>-<ID>\`；目录权限受限；计算哈希并写入清单。
- 只保存脱敏后的摘要；原始输出中若含账号、路径、IP/MAC、凭据、证书私钥或业务数据，必须使用 `<redacted>` 或稳定别名。
- 报告正文上限 32 KiB / 300 行；超限时只保留摘要和证据路径索引。
- 事件证据限时间窗、限条数、限日志通道；完整事件载荷和注册表值不进入公开报告。
- 每次测试前后记录快照名称（`pre-win-hyperv-triage-<ID>`）和备份位置；快照/备份只作为恢复点，不伪称为应用一致性备份。

---

## 6. 边界与负例

| 负例 | 预期行为 |
|---|---|
| 普通用户无 Hyper-V 管理权限 | 记「无权限」，不写成无 VM/无角色；不安装模块、不提权 |
| Hyper-V 模块不存在 | 记「工具缺失」；保留基础 CIM/服务/事件只读证据 |
| 非 Hyper-V 主机或 VMware/VirtualBox 客户机 | 标「不适用」，转 `ops-emulator-vmm-bsod` 或相应技能 |
| Server Core | 记录无 GUI 差异；使用 PowerShell/CIM/事件路径；不把 GUI 缺失当异常 |
| Windows Server 2016/2019 / Win10/11 客户端 Hyper-V | 只做能力探测；不直接套用 2022/2025 结论 |
| WSFC/CSV/群集仲裁问题 | 本技能仅读群集 VM 的相关对象，群集根因转 `ops-win-cluster-triage` |
| SQL Server/Exchange/业务应用问题 | 属客体/应用边界；无 guest 证据时标「未检查」，不推断业务健康 |
| 主机网卡/防火墙/DNS | 转 `ops-win-net-rescue`；只保留 vSwitch/vNIC 的 Hyper-V 对象证据 |
| 主机卷/Storage Spaces/磁盘 | 转 `ops-win-storage-manager` 或存储团队；只读 VHDX 元数据与宿主可用空间 |
| 备份/恢复执行 | 转 `ops-win-backup-recovery`；检查点不等于备份 |
| 超时、截断或无权限 | 按「超时或部分完成 / 无权限」记录；不掩盖、不补写成正常 |
| 运行时状态为 Running 但业务不可用 | 标宿主侧 Running 与 guest 未检查；不直接判业务健康 |

---

## 7. 清理与回滚

- 测试前记录主机、VM、vSwitch、vNIC、VHDX、检查点、服务状态与关键事件时间窗。
- 测试中的任何 L2–L4 动作均按批准方案执行，并记录备份路径、回滚步骤、预计耗时和复验标准。
- 测试结束恢复：
  1. 停止后续操作，确认没有正在运行的后台查询或批量采集；
  2. 恢复测试前电源状态、VM 配置与网络属性（如经批准修改）；
  3. 按需要恢复检查点或虚拟磁盘（检查点删除/合并不可逆时，使用已批准副本）；
  4. 恢复测试主机服务与配置；
  5. 重新执行 G0–G8 只读快照，验证 VM 状态、ICS/Heartbeat、vSwitch/vNIC、VHDX/检查点链、服务与事件；
  6. 证据文件保留、脱敏、计算哈希并归档；不保留临时凭据。
- 回滚失败时保持只读，停止叠加操作，向人工报告当前状态和升级路径。
- 清理临时测试 VM、测试快照和测试文件夹前，再次确认它们属于本次测试而非生产对象。

---

## 8. 动态执行状态与复验记录

| 编号 | 测试环境 | 执行人 | 开始/结束时间 | 动态状态 | 证据路径/哈希 | 复验结果 | 备注 |
|---|---|---|---|---|---|---|---|
| T01 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 仅在隔离测试主机执行 |
| T02 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 含权限/模块/服务负例 |
| T03 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | G1/G2 状态与 Generation |
| T04 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 故障注入前建快照 |
| T05 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 不改管理 vSwitch |
| T06 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 不合并/删除检查点 |
| T07 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 动态内存配置与需求分开 |
| T08 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 不进入 guest |
| T09 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 权限与工具缺失 |
| T10 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 版本/产品边界 |
| T11 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 超时/截断/脱敏 |
| T12 | 待执行 | 待分配 | 待执行 | 未执行 | 待填写 | 待执行 | 门禁/回滚/24 条误判 |

- 本轮仅为静态实现与自检，**所有 T01–T12 动态状态保持「未执行」**；不启动测试 VM。
- 动态测试前需重新审阅并批准维护窗口、带外控制台、测试对象、备份与回滚方案。
- 动态测试后按本表填写结果并复验；没有实际证据时不填写 PASS。
- 本矩阵与 SKILL 中的 12 节结构、G0–G8、8 个统一状态、90 秒/60 探针、L0–L4、三道闸门、带外控制台、延时回滚、回滚、复验、24 条常见误判与 `<redacted>` 保持一致。

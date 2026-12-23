---
name: ops-win-hyperv-triage
description: "Windows Server 2022/2025 Hyper-V 排障（PowerShell 5.1 基线）：按 G0–G8 对 Hyper-V 角色与主机、VMMS/Worker 健康、VM 状态与启动失败、VHDX/VHD/AVHDX 与检查点链、虚拟交换机/VM 网卡/VLAN/上行链路、动态内存与资源、Integration Services/Heartbeat 和 Hyper-V 事件做 L0 只读取证；总预算 90 秒、顶层探针 ≤60，使用 8 个统一状态与 <redacted> 脱敏，交付 L0–L4 风险门禁。高危主机、vSwitch、VM 电源/配置、检查点链、虚拟磁盘与虚拟机管理服务变更须带外控制台、可验证备份和可取消延时回滚，走三道闸门。仅在用户点名 Windows Server Hyper-V 排障.skill / WindowsHyperVTriage.skill / ops-win-hyperv-triage，或询问 Hyper-V、VMMS、VM 状态、VHDX、AVHDX、虚拟交换机、VM 网卡、检查点、Integration Services、Heartbeat、动态内存时加载正文。首批基线 Windows Server 2022/2025（Desktop Experience 与 Server Core）；Server 2016/2019 与 Win10/11 客户端仅能力探测；不覆盖 VMware/VirtualBox、Kubernetes/k3s/LXC、客体 OS 与应用深度排障。当前动态测试未执行。"
---

# Windows Server Hyper-V 排障（ops-win-hyperv-triage）

## 这是什么

这是一份 **Windows Server 2022/2025 Hyper-V 主机与虚拟机 L0 只读取证与变更门禁技能**。它回答四个问题：

1. 当前主机是不是 Hyper-V 宿主，是 Server Core 还是 Desktop Experience，Hyper-V 角色、PowerShell 模块、`vmms`/`vmcompute` 服务、权限与管理入口是否具备只读诊断条件？
2. VM 是否真的健康：运行状态、Generation、版本、启动失败线索、虚拟磁盘与检查点链、vSwitch/vNIC/VLAN、资源与动态内存、Integration Services、Heartbeat、时间同步和事件时间线是否相互印证？
3. 现有证据能够证实什么：是宿主层问题、VM 对象层问题、存储/网络关联问题，还是仍属未检查的客体内部或应用问题？
4. 下一步是补齐 L0 证据、分流到服务器角色/群集/网络/存储/备份/模拟器专项，还是形成带可验证备份、回滚和复验标准的 L1–L4 变更提案？

它只读取本机或用户明确授权目标上的 Hyper-V 对象、服务、配置元数据和限窗事件；不进入 guest 执行命令，不做远程大范围扫描，不导出凭据、证书私钥或完整事件载荷。首批完整基线为 Windows Server 2022/2025（Desktop Experience 与 Server Core）；当前没有对应双机或服务器版 Hyper-V 测试 VM，动态测试尚未执行。

- **加载即授权 L0**：只读 Hyper-V cmdlet、服务与事件查询、受控证据保存和脱敏不需要重复询问；只读不等于授权变更。
- **先识别后取数**：先用 G0 确认操作系统、ProductType、Hyper-V 角色/模块、权限、Server Core/Desktop Experience 和服务状态；非 Hyper-V 宿主标“不适用”。
- **结论先行**：先给方向、已验证事实、未验证项与下一步，再给命令和字段。
- **证据带状态**：每组和关键子项使用 8 个统一状态；空结果、无权限、工具缺失、预算耗尽与未检查分开标记，不用“无异常”代替。
- **证据与变更分离**：只读证据与报告写入 `%ProgramData%\ops-win-hyperv-triage\evidence\<UTC>-<ID>\`；报告命名 `winhyperv-<HOST>-<DATE>.md`；变更前备份目录为 `%ProgramData%\ops-win-hyperv-triage\backups\<UTC>-<ID>\`。原始输出留在受控目录，公开报告只保留脱敏摘要。
- **不覆盖边界**：VMware/VirtualBox 等模拟器走 `ops-emulator-vmm-bsod`；WSFC/CSV/群集层面的仲裁与资源走 `ops-win-cluster-triage`；Kubernetes、k3s、LXC 不纳入首批；客体操作系统、数据库、业务应用不进入 guest 诊断；主机网卡/防火墙纯主机问题走 `ops-win-net-rescue`，主机磁盘/卷/备份目标问题走 `ops-win-storage-manager`；备份恢复执行走 `ops-win-backup-recovery`。
- **与其他技能分工**：Hyper-V 主机上的 AD DS/DNS/DHCP/GPO/IIS/RDS 角色内部故障走 `ops-win-server-triage`；普通服务走 `ops-win-service-manager`；更新问题走 `ops-win-update-rescue`；安全面走 `ops-win-security-audit`。本技能承担 **Hyper-V 对象层取证、Host/VM 交叉判定与 Hyper-V 变更门禁**。

---

## 1. 结论卡与分流

先写固定结论：

> **结论**：方向 `<A–H>`；目标主机/VM `<HOST / VM>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；最高风险：`<L0–L4>`；下一步：`<补 L0 证据、分流或变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. Hyper-V 角色/服务/权限** | 不是宿主、角色未安装、模块缺失、`vmms`/`vmcompute` 异常、普通用户无权访问 | G0 OS/ProductType/Hyper-V 功能/模块/权限 × G1 服务、事件 | 能读则先读服务与事件；权限/模块问题按对应状态交付 |
| **B. VM 状态与启动失败** | VM Off/Failed/Paused/Saved；启动卡住、Worker 错误、Generation 不匹配 | G0 权限 × G2 VM 状态/Generation/版本 × G3 引导盘 × G7 Worker/VMMS 事件 | 不先改电源；形成电源/配置提案并过闸门 |
| **C. 虚拟磁盘与检查点链** | VHDX/AVHDX 缺失、父链断、容量不足、检查点链异常或合并风险 | G3 Get-VHD/Get-VMHardDiskDrive/Get-VMSnapshot × G1 宿主容量 × G7 存储事件 | 只读链与容量；任何合并/删除/扩展按 L3/L4 提案 |
| **D. vSwitch/vNIC/网络** | 虚拟交换机、VM 网卡、VLAN、端口 ACL 或上行链路异常 | G4 Get-VMSwitch/Get-VMNetworkAdapter/Get-VMNetworkAdapterVlan × G6/G7 | 只读对象和拓扑；管理 vSwitch/上行链路默认 L4 |
| **E. 资源与动态内存** | 宿主争用、CPU/内存限制、动态内存 Min/Startup/Max/Demand 异常、NUMA 线索 | G5 Get-VMProcessor/Get-VMMemory/Get-VM/单次资源计数 × G7 事件 | 区分宿主全局与单 VM，只给资源提案 |
| **F. Integration Services/Heartbeat/事件** | ICS 异常、Heartbeat 失联、时间不同步、VMMS/Worker 事件异常 | G6 ICS/Heartbeat/时间同步 × G2/G1/G7 事件 | 宿主侧只读；客体内部标“未检查”或转交 |
| **G. 证据冲突与盲区** | VM Running 但心跳异常、宿主容量与 VM 需求矛盾、事件时间线不一致 | G0–G7 全量交叉，至少两类证据 | 保留原始证据，标“不确定”；补证或分流 |
| **H. 版本/边界/工具缺失** | Server Core 差异、2016/2019 或客户端 Hyper-V、模块缺失、非管理员、模拟器/容器/K8s | G0 OS/模块/权限/ProductType + 第 10、11 节 | 标“不适用/无权限/工具缺失”，不据此判断无故障 |

**分流顺序**：

1. 先确认问题属于 Hyper-V 主机/VM 对象层；纯主机服务走 `ops-win-service-manager`，纯主机网络走 `ops-win-net-rescue`，纯主机存储走 `ops-win-storage-manager`，群集/CSV 仲裁与资源走 `ops-win-cluster-triage`，备份恢复执行走 `ops-win-backup-recovery`，模拟器蓝屏走 `ops-emulator-vmm-bsod`。
2. 执行 G0，确认 OS、ProductType、Hyper-V 角色/模块、PowerShell 5.1 可用性、权限、Server Core/Desktop Experience、`vmms`/`vmcompute` 状态与管理入口。
3. 执行 G1–G2，确认宿主与 VM 清单、状态、Generation、版本，并记录查询耗时与截断。
4. 按 A–G 进入对应分支，至少用两类证据交叉；证据不足、无权限、工具缺失、超时分别保留状态。
5. 任何改变 VM 电源、配置、vNIC/VLAN、检查点、虚拟磁盘、宿主服务、Hyper-V 角色或管理网络的操作都退出 L0，按第 5 节形成变更提案并过三道闸门。

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 L0 只读白名单与禁止项

**默认允许的 L0**：

- 平台与权限：`Get-CimInstance Win32_OperatingSystem`、`Get-CimInstance Win32_ComputerSystem`、`Get-ComputerInfo`、`Get-ItemProperty`（只读 OS/功能元数据）、`Get-WindowsFeature Hyper-V`、`Get-Module -ListAvailable Hyper-V`、`Get-Command Get-VM,Get-VMHost,Get-VHD,Get-VMSwitch,Get-VMNetworkAdapter,Get-VMIntegrationService`、`whoami /user`、`whoami /groups`、`Get-TimeZone`、`w32tm /query /status`；
- 宿主与 VA 管理服务：`Get-VMHost`、`Get-Service vmms,vmcompute`、`Get-VMHost` 的只读资源/路径字段；
- VM：`Get-VM`、`Get-VMProcessor`、`Get-VMMemory`、`Get-VMHardDiskDrive`、`Get-VMSnapshot`、`Get-VMIntegrationService`、`Get-VMNetworkAdapter`、`Get-VMSwitch`、`Get-VMNetworkAdapterVlan`（可用时）；
- 虚拟磁盘与存储元数据：`Get-VHD -Path <path>` 的 Type、ParentPath、Attached、FileSize、Size、MinimumSize、FragmentationPercentage 等可用字段；`Get-Volume` 的只读容量；
- 宿主资源：单次、限次数的 `Get-Counter`（不超过 3 次采样，间隔与超时有界）；
- 事件与元数据：`Get-WinEvent` 限定 Hyper-V 相关日志、时间窗和条数；受控证据目录中的脱敏摘要、报告和哈希。

**L0 中禁止**（即使只是“检查”也不执行）：

- `Start-VM`、`Stop-VM`、`Restart-VM`、`Suspend-VM`、`Resume-VM`、`Reset-VM`、`Save-VM`、`Remove-VM`、`New-VM`、`Set-VM`；
- `Set-VMProcessor`、`Set-VMMemory`、`Set-VMHardDiskDrive`、`Add-VMHardDiskDrive`、`Remove-VMHardDiskDrive`、`Set-VMNetworkAdapter`、`Set-VMNetworkAdapterVlan`、`Add-VMNetworkAdapter`、`Remove-VMNetworkAdapter`、`Set-VMSwitch`、`New-VMSwitch`、`Remove-VMSwitch`、`Add-VMSwitchExtension`；
- `Checkpoint-VM`、`Restore-VMCheckpoint`、`Remove-VMCheckpoint`、`Move-VM`、`Export-VM`、`Import-VM`、`Merge-VHD`、`Resize-VHD`、`Convert-VHD`、`Optimize-VHD`、`Mount-VHD`、`Dismount-VHD`、`Set-VHD`；
- `Restart-Service vmms`、`Stop-Service vmms`、`Restart-Service vmcompute`、`Restart-Computer`、`Stop-Computer`、`Install-WindowsFeature Hyper-V`、`Remove-WindowsFeature Hyper-V`；
- `Enable-VMReplication`、`Set-VMReplication`、`Start-VMFailover`、`Resume-VMReplication`、`Move-VM`、`Start-VMMigration`、`Set-VMHost`、`Disable-VMConsoleSupport`；
- 修改 vSwitch、管理用上行链路、管理网卡、防火墙、RDP/WinRM；在 guest 内执行任何命令、读取 guest 凭据或业务数据；
- 自动修复、自动重启、自动合并检查点、自动迁移、自动扩展 VHDX 或自动恢复快照。

### 2.2 8 个统一状态与汇总优先级

| 状态 | 含义 |
|---|---|
| **正常** | 在已解释范围内有可用、相互印证的只读证据，且符合预期 |
| **异常** | 存在明确、可复核的异常证据，或关键健康条件不满足 |
| **不确定** | 现象存在，但证据不足、时间线缺失或因果未确认 |
| **未检查** | 未执行或某项没有可取数据，原因需要单列 |
| **无权限** | 当前身份/访问控制导致看不到目标对象或字段 |
| **不适用** | 平台、角色、功能或对象根本不适用 |
| **工具缺失** | 所需 cmdlet、模块、功能或系统工具不可用 |
| **超时或部分完成** | 超时、截断、数量上限或提前收尾导致结果不完整 |

**汇总优先级**：**异常** > **无权限** > **工具缺失** > **超时或部分完成** > **未检查** > **不确定** > **正常**；**不适用** 单独保留原因，不拉低其他结论。

### 2.3 总预算、组预算与停止线

总预算 **90 秒**，顶层探针上限 **60 条**；单条命令默认超时 **8 秒**。总耗时到 **82 秒**停止开启新探针，**88 秒**停止采样，**90 秒**硬停止并标注已执行/未完成范围。

| 组 | 秒 / 探针 | 取证主题 |
|---|---:|---|
| G0 | 5 / 4 | 操作系统、Hyper-V 角色/模块、权限、ProductType、管理入口 |
| G1 | 12 / 8 | Hyper-V 角色、`vmms`/`vmcompute`、宿主配置与 Workload 健康 |
| G2 | 12 / 8 | VM 清单、状态、Generation、版本与启动失败 |
| G3 | 12 / 8 | VHDX/VHD/AVHDX、父链、检查点树与容量 |
| G4 | 12 / 8 | 虚拟交换机、VM 网卡、VLAN、端口 ACL 与上行链路 |
| G5 | 12 / 8 | CPU、内存、动态内存、NUMA 与宿主/VMs 资源争用 |
| G6 | 12 / 8 | Integration Services、Heartbeat、时间同步与 Hyper-V 事件 |
| G7 | 8 / 5 | 交叉验证、补证与时间线 |
| G8 | 5 / 3 | 汇总、盲区、风险分级与报告 |

- 单探针成功即记录；超时后最多重试 1 次；同一指标最多采样 3 次。
- 单条命令 stdout ≤ 64 KiB / 120 行；stderr ≤ 16 KiB；单组 ≤ 256 KiB；报告正文 ≤ 32 KiB / 300 行。
- VM 清单默认最多 100 台，事件查询默认最多 100 条，单 VM 的检查点/磁盘清单默认最多 50 项；超限必须写明“截断 + 总数（若可得）”。
- 保留时间戳、查询对象、耗时、退出状态、截断标记和字段缺失标记；结果不完整时不得伪装为“无异常”。

### 2.4 脱敏、隐私与证据边界

- 账号、域名、SID、凭据、令牌、证书私钥、API Key、业务路径、业务数据全部使用 `<redacted>` 或稳定别名（如 `<host-A>`、`<vm-A>`、`<vm-B>`）。
- 事件消息中的用户名、路径和 IP/MAC 仅保留诊断所必需的部分；无法确认脱敏边界时只记录消息 ID、时间、级别与事件源。
- 不把命令错误中的整段敏感路径、注册表值或完整事件载荷复制到报告。
- 证据目录权限受限；聊天与公开报告只放脱敏摘要，原始输出留在受控目录，不进入仓库。

---

## 3. G0–G8 只读取证组（90 秒 / 60 探针上限）

### G0 操作系统、Hyper-V 角色、权限与适用性（5 秒 / 4 探针）

- 读取 OS Caption/Version/Build、ProductType、Hyper-V 角色安装状态、`Hyper-V` PowerShell 模块和常用 cmdlet 是否可用。
- 读取 `Win32_ComputerSystem` 的 ProductType/HypervisorPresent 等只读线索，判断 Windows Server 2022/2025 基线以及是否为 Hyper-V 宿主。
- 识别 Server Core 与 Desktop Experience：读取 `InstallationType` 等只读元数据；记录管理界面差异，但不改变风险边界。
- 检查 `vmms`、`vmcompute` 服务、当前用户/组、管理员或只读权限、WinRM/远程管理入口；记录查询时间与时区。
- 示例：`Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,BuildNumber,OSArchitecture; Get-CimInstance Win32_ComputerSystem | Select-Object Name,Domain,PartOfDomain,HypervisorPresent; Get-WindowsFeature Hyper-V; Get-Module -ListAvailable Hyper-V; Get-Command Get-VM,Get-VMHost,Get-VHD,Get-VMSwitch,Get-VMNetworkAdapter,Get-VMIntegrationService -ErrorAction SilentlyContinue; Get-Service vmms,vmcompute -ErrorAction SilentlyContinue`。
- 状态：正常/不适用/无权限/工具缺失；不把模块缺失或非管理员写成“没有 Hyper-V/没有 VM”。

### G1 Hyper-V 角色、宿主管理与工作进程健康（12 秒 / 8 探针）

- `Get-VMHost` 读取名称、ComputerName、LogicalProcessorCount、MemoryCapacity、VirtualHardDiskPath、VirtualMachinePath、State 等可用字段（字段名随版本变化）。
- `Get-Service vmms,vmcompute` 读取 Status/StartType；区分虚拟机管理服务、工作进程服务与普通应用服务。
- 读取限窗的 Hyper-V 相关日志，关注 VMMS、Worker、Storage、Network、Integration Services 的 Critical/Error 与警告；日志名不可用时明确写“工具缺失/不确定”。
- 记录宿主是否同时承载 WSFC/CSV、其他 VM、容器或模拟器；只做交叉边界标注，不扩展为群集/容器诊断。
- 读写操作会改变宿主管理面时立即停手并输出 L3/L4 提案。

### G2 VM 清单、运行状态、Generation、版本与启动失败（12 秒 / 8 探针）

- `Get-VM` 读取 Name、Id、State、Status、Generation、Version、Owner、Uptime、CPUUsage、MemoryAssigned、MemoryDemand、Heartbeat 等可用只读字段。
- 统计 Running/Off/Saved/Paused/Failed 等状态分布；对 Failed 或启动异常 VM 记录错误文本与关联日志。
- 区分 Generation 1（BIOS）与 Generation 2（UEFI/Secure Boot）的启动差异；读取 `Get-VMFirmware` 时仅使用只读、可用字段。
- 记录 VM 是否属于群集/CSV/副本/迁移边界（可读取相关只读标志时），但不替代 `ops-win-cluster-triage`。
- 任何 VM 启动、停止、重启、保存、恢复、检查点、导出、迁移操作均不在 L0。

### G3 虚拟磁盘、AVHDX、检查点链与容量（12 秒 / 8 探针）

- `Get-VMHardDiskDrive` 读取 ControllerType、ControllerNumber、ControllerLocation、Path、DiskNumber 等可用字段；确认引导盘与数据盘。
- `Get-VHD -Path <path>` 读取 VhdType、VhdFormat、Attached、ParentPath、FileSize、Size、MinimumSize、FragmentationPercentage 等可用字段；不要对不存在路径强行推断。
- `Get-VMSnapshot` 读取检查点 Name、Id、CreationTime、SnapshotType、ParentSnapshotName、Path；区分 Standard、Production、Differencing、Known 等可用类型与检查点树。
- 将 VHDX/AVHDX、差异链、检查点树和父盘路径关联；检查宿主卷剩余空间（`Get-Volume` 只读容量），不以“文件存在”推断可启动。
- 不挂载/卸载磁盘，不合并、删除、扩展、调整、转换、优化 VHD，不删除检查点或恢复检查点。

### G4 虚拟交换机、VM 网卡、VLAN、端口 ACL 与上行链路（12 秒 / 8 探针）

- `Get-VMSwitch` 读取 Name、Id、SwitchType、NetAdapterInterfaceDescription、AllowManagementOS 等字段；识别管理口与 uplink。
- `Get-VMNetworkAdapter` 读取 VM、Name、Id、SwitchName、Status、MacAddress、IsManagementOs、SwitchMacAddress 等可用字段。
- `Get-VMNetworkAdapterVlan` 读取 VLAN 模式、Access/Allowed VLAN、Native VLAN（可用时）；检查端口 ACL 的只读扩展可用性。
- 注意 `Get-VM`/vNIC 的 InterfaceDescription、IP 与 Host 视角；不把 VM 网卡对象存在当作端到端可达或 DNS 正常。
- 修改 vSwitch、管理用 uplink、管理网卡、VLAN、ACL 默认为 L3/L4；任何管理面路径变更须先建立带外控制台。

### G5 CPU、内存、动态内存、NUMA 与宿主争用（12 秒 / 8 探针）

- `Get-VMProcessor` 读取 Count、Reserve、Maximum、Weight、ExposeVirtualizationExtensions 等可用字段；区分配置上限与当前使用。
- `Get-VMMemory` 读取 Startup、Minimum、Maximum、DynamicMemoryEnabled、Priority、Buffer、Demand 等可用字段；不要把 Current 当作配置上限。
- `Get-VM` 与宿主资源字段同步：`MemoryAssigned`、`MemoryDemand`、`MemoryStatus`（可用时）、CPUUsage；区分宿主全局空闲与单 VM 的资源约束。
- 需要使用宿主资源计数时，单次、限时、最多 3 次采样；不做长时间连续性能采集。
- 不修改内存、CPU、NUMA、资源计量、动态内存或优先级；仅形成变更提案。

### G6 Integration Services、Heartbeat、时间同步与事件（12 秒 / 8 探针）

- `Get-VMIntegrationService` 读取 Name、Enabled、PrimaryStatusDescription、SecondaryStatusDescription 等可用字段；区分宿主侧组件状态与 guest 内部代理。
- `Get-VM` 的 Heartbeat/状态字段仅作宿主侧信号；Heartbeat 正常不代表客体业务、数据库或应用正常。
- 读取 `Get-TimeZone`、`w32tm /query /status`；比较宿主时间与事件/VM 时间线时明确时区、时钟漂移和日志轮转。
- 限窗读取 Hyper-V VMMS/Worker 等可用日志（如 `Microsoft-Windows-Hyper-V-VMMS-Admin`、`Microsoft-Windows-Hyper-V-Worker-Admin`、`Microsoft-Windows-Hyper-V-Compute-Admin`），事件数 ≤100，时间窗明确；日志不存在记“工具缺失”。
- 不在 guest 内运行命令、不读取 guest 事件、不从宿主侧推断业务健康。

### G7 交叉验证与补证（8 秒 / 5 探针）

- 把 G0–G6 的事实按时间窗对齐：VM State、Worker 事件、VMMS 事件、存储父链/父盘、vSwitch/vNIC 状态、ICS/Heartbeat。
- 至少两类独立证据支持后才把高风险判断标为异常；单条 Critical/Error 事件、单个字段或单台 VM 的读数只作为线索。
- 区分宿主视角、VM 对象视角与 guest 视角；guest 未检查时明确标记“未检查”，不写“正常”。
- 状态冲突时保留原始证据，按“不确定”或“超时或部分完成”记录，并给出最小补证步骤。
- 补证只追加 L0 只读命令，不扩大到未授权主机/VM 或远程扫描。

### G8 汇总、盲区与报告（5 秒 / 3 探针）

- 汇总各 G 组状态与计数，生成固定结论卡、8 状态分组、证据表与最高风险等级。
- 输出未检查项、无权限项、工具缺失项、截断项、版本边界与分流建议。
- 对任何 L1+ 变更给出精确命令、对象、维护窗口、备份位置、回滚步骤、复验标准与人工授权要求。
- 报告正文 ≤32 KiB / 300 行；详细原始输出保留在受控目录，公开内容脱敏。

---

## 4. 判定与交叉验证规则

- 至少由两类证据支持才把高风险判断归为“异常”：Hyper-V 对象状态、服务/配置、事件日志、Integration Services/Heartbeat。
- 单个 VM 的报告必须区分：宿主全局状态、该 VM 状态、客体内部状态（未取得的明确标注“未检查”）。
- “VM 状态为 Running”本身不等于“业务正常”；“Heartbeat 或 Integration Services 正常”本身不等于“所有业务/代理正常”。
- VM 为 Off 或 Saved 时先核对维护窗口、启动类型和最近事件，不能直接判为故障。
- 宿主 CPU/内存有空闲只说明宿主资源容量；不能据此排除单 VM 的 CPU 限额、内存 Startup/Maximum、NUMA、资源争用或存储问题。
- VHDX 存在不代表 VM 可启动；必须同时检查 Generation、引导盘、父链、检查点树和 Worker/VMMS 事件。
- 检查点不是备份；AVHDX 不能当作普通独立磁盘。删除/合并检查点或虚拟磁盘属于不可逆或恢复代价高的 L3/L4 操作。
- 宿主卷剩余空间足够不代表 VHDX 扩展、检查点合并或差异盘增长空间足够；需考虑最大增长量、临时空间和其他 VM 占用。
- 动态内存的 Current/Demand 与 Startup/Minimum/Maximum 是不同维度；单次采样不能代表长期趋势。
- vNIC 显示 IP 不代表 guest 网络、路由、DNS 和防火墙都正常；vSwitch/vNIC 存在也不代表流量可达；要区分 VLAN、端口 ACL、上行链路与管理面。
- 事件和对象的时间窗口要统一；时钟漂移、日志轮转、时区、条数截断与权限不足必须显著标注。
- `vmms` 运行不等于 VM Workload 正常；群集 VM 资源 Online 也不代表单机 Hyper-V 存储和 CSV 无问题。
- Live Migration/Hyper-V Replica 状态正常不代表业务连续性已验证；宿主侧 Integration Services 状态不代表 guest 代理。
- 结论分开记录：观察事实、可能解释、已证实根因、盲区；不把单条错误码或单个字段当根因。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

| 级别 | 操作范围 | 执行要求 |
|---|---|---|
| **L0** | 只读查询、事件读取、报告输出 | 可直接执行；受预算与脱敏约束 |
| **L1** | 只写本地证据/报告目录，不改动主机、VM 或配置 | 输出路径预先确认；保留证据映射；不得触碰主机状态 |
| **L2** | 单个非关键 VM 的优雅启动或关闭，或等价的可逆电源状态操作 | 三道闸门；核验 VM 身份、当前状态、归属与维护窗口；记录原状态与回滚 |
| **L3** | 单个非关键 VM 的配置、vNIC/VLAN/端口属性、非关键资源调整、检查点配置类操作 | 三道闸门 + 配置备份 + 演练后的回滚方案；检查点不等于数据备份 |
| **L4** | 主机级或破坏性操作：重启 `vmms`/宿主、改管理用 vSwitch/上行链路、修改集群/CSV/存储池、删除 VM/虚拟磁盘/检查点链、合并检查点、Hyper-V 角色安装卸载、批量启停、生产 VM 导出/迁移/重启 | 三道闸门 + 高危确认 + 带外管理通道 + 可验证备份 + 延时回滚；默认拒绝自动执行未知对象操作 |

**三道闸门：**

1. **核对校验**：核对主机、VM ID/名称、集群、存储路径、当前状态、目标对象与前置条件；对象不明或状态变化时停止。
2. **危险操作确认**：给出精确命令、影响范围、维护窗口、备份证据、回滚触发条件与复验计划；未通过复核时不执行。
3. **人工最后授权**：在操作前由人工明确确认本次对象与操作；授权按本次任务和时间窗绑定，对象或环境变化时重新确认。

**高危确认：** L4 需额外确认管理通道独立可用（带外控制台或 BMC/iDRAC/iLO 等）、备份可恢复性已演练、回滚窗口已预留；合并/删除检查点或虚拟磁盘属于不可逆或恢复代价高的操作，必须有独立副本或应用级备份。VM 快照不等于 VM 数据备份，检查点不等于应用一致性备份。

---

## 6. 远程/管理面保护与变更顺序

- 先确认带外控制台或主机本地控制台可用，并核验其不经过将要改动的主机网络、管理用 vSwitch 或 VM。
- 改动可能影响管理面时，停止变更并先建立带外通道；不得依赖受影响的 VM 作为唯一管理跳板。
- 只对明确指定的主机/VM 操作；一次只改变一个对象或一个非关键 VM，等待关键服务、VMMS/Worker 与目标 VM 状态稳定后再决定下一步。
- 典型顺序：只读取证 → 对象与备份核验 → 保存配置/状态 → 小步变更 → 每步复验 → 失败回滚 → 最终报告。
- 对 VMware/VirtualBox 或群集/CSV 管理面的操作保持隔离，避免把一个虚拟化层的问题扩散到另一个层。
- 管理用 vSwitch、管理网卡、上行链路、防火墙、RDP/WinRM、`vmms`/`vmcompute` 或宿主重启默认按 L4 处理；无带外控制台时不执行。

---

## 7. 备份、回滚与复验

**备份要求：**

- 备份目录拟为 `%ProgramData%\ops-win-hyperv-triage\backups\<UTC>-<ID>\`；先验证 ACL、容量与可读写性，再执行任何 L1+ 写入。
- 备份 Hyper-V 管理配置与证据：VM 清单、Generation/Version、硬件配置、磁盘路径、检查点树、vSwitch/vNIC 映射、服务与主机配置，以 JSON/文本和哈希保存。
- VM 数据备份由 `ops-win-backup-recovery` 或其他已验证的客体备份方案负责；检查点和导出配置不等于应用一致性备份。
- 运行中的 VHDX 不进行裸文件复制；L4 前需确认实际备份可恢复，必要时使用 Hyper-V 支持的备份或导出流程。
- 检查点创建/删除/合并、虚拟磁盘操作与 VM 导出需要额外核对空间、时间窗口和应用一致性；无备份时不执行 L4。

**回滚与复验：**

| 操作 | 回滚方式 | 复验标准 |
|---|---|---|
| L1 报告/证据写入 | 保留原文件或删除新文件（按人工指示） | 目标路径与内容一致；无主机配置变化 |
| L2 VM 电源状态 | 恢复到原电源状态；确认未误停其他 VM | VM 状态回到原值；管理连接正常；无新增 Critical/Error 事件 |
| L3 VM 配置或网络属性 | 重新应用配置备份或恢复检查点（按批准方案） | VM 可启动或保持原状态；Integration Services/Heartbeat 与网络属性符合预期 |
| L4 主机级/不可逆操作 | 使用已验证的带外控制台、配置备份、VM/宿主备份或克隆回滚；明确不可逆点 | 主机管理面可用；`vmms`/`vmcompute` 正常；目标 VM 与存储状态符合预期；无新增关键错误；业务方确认 |

- 回滚后必须重新执行相关 G 组检查，并记录回滚证据；回滚失败时保持只读，报告当前状态与人工升级路径。
- 变更前保存原状态：VM 电源状态、Generation/Version、内存/CPU/动态内存配置、vNIC/VLAN、磁盘/检查点路径、ICS 状态和宿主服务状态。
- 复验通过条件：目标 VM 状态、Integration Services/Heartbeat、vSwitch/vNIC、虚拟磁盘/检查点链、VMMS/Worker 事件和宿主服务均回到变更前或达到预期；超出预期立即停止后续步骤。

---

## 8. 报告与变更提案

报告固定包含：

1. 主机、VM 与范围：OS/构建号、Server Core/Desktop Experience、VM ID/名称、Generation/Version、Hyper-V 角色与权限上下文。
2. 结论卡：方向、已验证事实、未验证盲区、最高风险等级和下一步。
3. 状态汇总：G0–G8 各组的 8 状态、耗时、探针数、截断/无权限/工具缺失标记。
4. 证据表：组、命令/读取对象、结果摘要、时间窗、条数/截断、状态。
5. 交叉判定：宿主全局、VM 对象、guest（未检查）、VHDX/检查点、vSwitch/vNIC、资源/动态内存、ICS/Heartbeat 与事件。
6. 风险与影响：已证实根因、可能原因、业务/管理面影响、停止条件。
7. 变更提案：目标对象、精确命令、L0–L4 等级、受影响主机/VM、维护窗口、备份位置、回滚步骤、复验标准、人工授权要求。
8. 脱敏检查：不含口令、令牌、私钥、证书私钥、凭据及多余个人数据。

所有证据附命令/查询标识、时间、条数限制和截断状态；敏感值使用 `<redacted>`；不把“未检查”写成“正常”。

---

## 9. 常见误判清单（24 条）

1. VM 状态为 Running，误判为客体或业务健康。
2. Heartbeat 或 Integration Services 正常，误判为全部服务与业务正常。
3. VM 处于 Off 或 Saved，误判为故障；实际可能是预期停机或维护。
4. 宿主 CPU/内存有空闲，误判为单个 VM 没有资源问题。
5. VHDX 文件存在且看起来正常，误判为 VM 可启动；实际还要看 Generation、引导盘和差异链。
6. 有检查点，误判为已有可用备份。
7. 把检查点删除或合并当作普通清理；实际可能耗时、占空间或失败。
8. 把 AVHDX 当作普通独立磁盘，忽略它与父盘的关系。
9. 忽略 Generation 1（BIOS）与 Generation 2（UEFI/Secure Boot）的启动差异。
10. 只看 `Get-VM` 状态，漏看 Integration Services、Heartbeat 或时间同步。
11. vNIC 显示 IP，误判为客体网络、路由和 DNS 均正常。
12. vSwitch 或 vNIC 存在，误判为流量可达；漏看 VLAN、端口 ACL、上行链路。
13. 把修改 vSwitch 或 hosting uplink 当作局部操作，忽略管理面中断风险。
14. 把 Host 卷/存储池/CSV 问题误判为单个 VM 的故障。
15. 看到宿主剩余空间足够，误判为 VHDX 扩展或检查点合并空间足够。
16. 把动态内存的 Current 误当作 Startup/Minimum/Maximum，忽略 Demand 与 Buffer。
17. 依赖单条 Critical/Error 事件定罪，忽略时间窗和其他对象状态。
18. 忽略主机与 VM 的时间同步、时区和时钟偏移。
19. 认为 `vmms` 服务运行就代表 VM 工作进程、Heartbeat 和客体正常。
20. 群集 VM 资源显示 Online，误判为单机 Hyper-V、存储或 CSV 均无问题。
21. Live Migration 或 Hyper-V Replica 状态正常，误判为业务连续性已验证。
22. 宿主侧 Integration Services 状态正常，误判为客体侧组件与代理均正常。
23. Server Core 缺少图形界面、Hyper-V 模块或当前账户权限不足，误判为没有该角色或没有 VM。
24. 把静态只读证据或未进入 guest 的宿主侧观察，误判为生产实时结论或完整业务健康结论。

---

## 10. Windows Server 2022/2025 Hyper-V 基线

- 首批完整基线：Windows Server 2022/2025，Hyper-V 角色已安装；区分 Desktop Experience 与 Server Core 的可用命令、事件视图和远程管理路径。
- 以 Windows PowerShell 5.1 的 Hyper-V PowerShell 模块、`vmms` / `vmcompute` 服务、`Get-VM` / `Get-VMHost` / `Get-VHD` / `Get-VMSwitch` / `Get-VMNetworkAdapter` / `Get-VMIntegrationService` 等可用能力为准。
- 非管理员、WinRM/远程管理不可用、模块缺失或 Server Core 命令集不同，必须分别归类为“无权限 / 工具缺失 / 不确定 / 不适用”。
- Windows Server 2016/2019、Windows 10/11 客户端 Hyper-V 仅做能力探测与报告；VMware/VirtualBox 等模拟器、Kubernetes/k3s/LXC、客体 OS 与应用深度排障不纳入本技能首批范围。
- 不把宿主侧只读观察当作客体内部操作系统、应用、数据库或业务健康证明；需要 guest 内证据时标注“未检查”并分流。
- 当前没有对应的 Windows Server 2022/2025 Hyper-V 测试 VM；动态测试全部未执行。后续动态测试拓扑拟至少一台隔离 Hyper-V 宿主 + 两台非关键测试 VM，并为测试前状态建立命名 `pre-win-hyperv-triage` 的 VM 快照；该快照只作恢复点，不等同于应用一致性备份。

---

## 11. 与其他技能的衔接

| 场景 | 主技能 | 交接要点 |
|---|---|---|
| 通用主机异常、蓝屏之外的主机初筛 | `ops-win-host-triage` | 先做 OS/硬件/服务初筛；Hyper-V 对象证据由本技能补足 |
| 入口初筛与分流 | `ops-win-quick-triage` | 先做快速初检，再按 Hyper-V 证据缺口进入本技能；不把快检摘要当根因 |
| Windows Server 角色内部故障 | `ops-win-server-triage` | 本技能提供 Hyper-V 宿主/VM 对象证据，角色分支只读角色原生状态 |
| WSFC 群集、Quorum、CSV、群集角色 | `ops-win-cluster-triage` | 群集/CSV 根因由其负责；本技能只读取群集 VM 相关状态 |
| 主机网络、网卡、防火墙、DNS | `ops-win-net-rescue` | 纯主机网络归其负责；本技能只处理 vSwitch/vNIC 的 Hyper-V 关联 |
| 主机磁盘、卷、备份目标容量 | `ops-win-storage-manager` | 主机存储容量与卷问题归其负责；本技能只读取 VHDX 元数据与宿主够用空间 |
| 备份、VSS、恢复点、恢复执行 | `ops-win-backup-recovery` | 备份与恢复执行归其负责；本技能仅核验 Hyper-V 检查点/配置证据边界 |
| 普通服务与依赖 | `ops-win-service-manager` | `vmms`/`vmcompute` 只作 Hyper-V 证据；其他服务不重复诊断 |
| 更新、重启与维护窗口 | `ops-win-update-rescue` | 更新机制归其负责；本技能不修改更新或自动重启策略 |
| 安全策略、账户、防火墙、审计 | `ops-win-security-audit` | 主机安全面归其负责；本技能读取 Hyper-V 对象权限与事件 |
| VMware/VirtualBox 等模拟器内核蓝屏 | `ops-emulator-vmm-bsod` | 模拟器内核/VMM/驱动层问题归其负责；Hyper-V 宿主对象与 VM 管理面由本技能负责 |
| 项目/工具异常 | Common（`ops-bug-triage`、`ops-tool-selfcheck`、`ops-change-safety`、`ops-incident-report`） | 保留分流、变更单、报告、脱敏与反馈路由 |

---

## 12. 测试摘要、引用与验收计划

- 独立测试矩阵：`docs/win-hyperv-triage-test-matrix.md`，T01–T12，8 节：文档状态、环境基线、安全前置、T01–T12 清单、证据与哈希、边界与负例、清理与回滚、动态执行状态。
- T01 干净基线与预算；T02 角色/主机/工具可用性；T03 VM 清单、状态、Generation；T04 启动失败与 Worker；T05 vSwitch/vNIC/VLAN/管理网络；T06 VHDX/检查点链/容量；T07 资源与动态内存；T08 ICS/Heartbeat/事件；T09 权限/工具/远程管理；T10 版本与产品边界（含 Server 2016/2019、Win10/11 客户端、群集/CSV、VMware/VirtualBox、SQL Server/Exchange 应用边界）；T11 规模/超时/截断/脱敏；T12 风险门禁与回滚复验。
- 本阶段只产出静态规格和测试矩阵，**动态测试全部标记未执行**；不启动测试 VM，不把静态文档检查当动态验收，不虚构 PASS 或兼容性结论。
- 测试前按第 6/7 节确认带外控制台、测试对象身份、隔离环境、维护窗口、可验证备份和回滚；测试前后使用 `pre-win-hyperv-triage` 快照恢复测试 VM 状态并复验。
- 验收检查：`tools/ops-verify.ps1` 的 40 份技能计数、菜单/路由/平台期望/规格/递归计数与矩阵断言；`tools/verify.ps1 -Boot`；`git diff --check`；编码检查（`.ps1` UTF-8 with BOM + CRLF，文本无 BOM + LF）。
- 最小证据包：目标主机/VM 清单、G0–G8 状态表、关键 `Get-VM*`/`Get-VHD*`/`Get-VMSwitch*`/`Get-VMNetworkAdapter*`/`Get-VMIntegrationService*` 只读摘要、事件时间窗摘要、截断/权限/工具缺失记录、脱敏检查、必要的备份/快照路径与复验结果。
- 参考文档与日志：`docs/win-hyperv-triage-test-matrix.md`、`docs/HANDOFF.md`、`docs/RECOVERY_CONTEXT.md`、`README.md` 与 `H:\DSH\开发日志\` 中本轮记录；任何变更提案均以第 5 节三道闸门为准。

---

## 附录 A：只读取证命令速查

```powershell
# G0（只读；按可用性降级，不安装模块、不改配置）
Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,BuildNumber,OSArchitecture
Get-CimInstance Win32_ComputerSystem | Select-Object Name,Domain,PartOfDomain,HypervisorPresent
Get-WindowsFeature Hyper-V
Get-Module -ListAvailable Hyper-V
Get-Command Get-VM,Get-VMHost,Get-VHD,Get-VMSwitch,Get-VMNetworkAdapter,Get-VMIntegrationService,Get-VMProcessor,Get-VMMemory,Get-VMSnapshot -ErrorAction SilentlyContinue
Get-Service vmms,vmcompute -ErrorAction SilentlyContinue
whoami /user
whoami /groups

# G1（宿主配置与 Workload 线索）
Get-VMHost | Select-Object Name,ComputerName,LogicalProcessorCount,MemoryCapacity,VirtualHardDiskPath,VirtualMachinePath
Get-Service vmms,vmcompute

# G2（VM 清单、状态、Generation、版本；不启动/停止）
Get-VM | Select-Object Name,Id,State,Status,Generation,Version,Uptime,CPUUsage,MemoryAssigned,MemoryDemand

# G3（只读磁盘/检查点元数据；不挂载、不合并、不删除）
Get-VMHardDiskDrive -VMName '<vm-A>' | Select-Object ControllerType,ControllerNumber,ControllerLocation,Path
Get-VHD -Path '<path>' | Select-Object VhdType,VhdFormat,Attached,ParentPath,FileSize,Size,MinimumSize,FragmentationPercentage
Get-VMSnapshot -VMName '<vm-A>' | Select-Object Name,Id,CreationTime,SnapshotType,ParentSnapshotName,Path

# G4（vSwitch/vNIC/VLAN；不改交换机、不删除网卡）
Get-VMSwitch | Select-Object Name,Id,SwitchType,NetAdapterInterfaceDescription,AllowManagementOS
Get-VMNetworkAdapter -VMName '<vm-A>' | Select-Object Name,Id,SwitchName,Status,MacAddress,IsManagementOs
Get-VMNetworkAdapterVlan -VMName '<vm-A>' | Select-Object VMName,Name,OperationMode,AccessVlanId,AllowedVlanList,NativeVlanId

# G5（CPU/内存/动态内存；单次读取，不修改配置）
Get-VMProcessor -VMName '<vm-A>' | Select-Object Count,Reserve,Maximum,Weight,ExposeVirtualizationExtensions
Get-VMMemory -VMName '<vm-A>' | Select-Object Startup,Minimum,Maximum,DynamicMemoryEnabled,Priority,Buffer,Demand

# G6（Integration Services/Heartbeat/时间同步）
Get-VMIntegrationService -VMName '<vm-A>'
Get-VM -Name '<vm-A>' | Select-Object Name,State,Heartbeat
Get-TimeZone
w32tm /query /status

# G7（限窗、限条数事件；仅 Hyper-V 相关日志，不导出完整载荷）
Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-Hyper-V-VMMS-Admin'; StartTime=(Get-Date).AddHours(-24); MaxEvents=100} -ErrorAction SilentlyContinue |
  Select-Object TimeCreated,Id,LevelDisplayName,ProviderName | Format-Table -AutoSize

# 不使用（L0 禁止）：Start-VM/Stop-VM/Restart-VM/Set-VM/Checkpoint-VM/Restore-VMCheckpoint/Remove-VMCheckpoint/
# Merge-VHD/Resize-VHD/Export-VM/Move-VM/Set-VMSwitch/Set-VMNetworkAdapter/Restart-Service vmms/Restart-Computer 等
```

## 附录 B：范围边界与不做的事

- 不做：在 guest 内执行命令、读取 guest 凭据、自动修复/重启、自动合并检查点、自动删除 VM/磁盘、自动迁移/导出、Host 服务重启、管理 vSwitch/上行链路变更、角色安装/卸载、应用级恢复、远程大范围扫描或全量事件导出。
- 只做 L0 只读查看和脱敏证据；涉及任何 Hyper-V 写动作都按第 5 节三道闸门形成 L2–L4 变更提案，由人工最终授权后另行执行。
- 没有 Windows Server 2022/2025 Hyper-V 测试环境时，不虚构动态 PASS；Server Core/Desktop Experience、Server 2016/2019 与 Win10/11 客户端差异只列为待验证项。
- VMware/VirtualBox 等模拟器问题转 `ops-emulator-vmm-bsod`；Kubernetes/k3s/LXC、客体 OS、数据库和业务应用不在首批范围。

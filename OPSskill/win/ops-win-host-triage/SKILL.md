---
name: ops-win-host-triage
description: Use when triaging a Windows host as a sysadmin — a 14-dimension read-only evidence sweep (identity, services, processes, ports and exposure, disks, memory and dumps, crashes, drivers, event logs, scheduled tasks, network/DNS/proxy/time, firewall, patches, accounts and blind spots). Loading it grants no permission to modify the host; every command is L0 read-only. 中文：Windows 主机 14 维只读取证，仅在需要现场排障时加载正文。
---

# Windows 主机 14 维只读取证（ops-win-host-triage）

这是 L0 取证包：全部命令只读，不改任何状态。按现象挑维度执行，不要无脑全跑；但**结论必须能落回「判定阈值与分级」那张表**。

铁律：

- **L0 只读**：免授权，直接跑并把证据落盘（`host_info-*.md`），不用先问「可以开始吗」。三道闸门只拦写入与危险动作，不拦取证。
- **沙箱不兜底**：本机 Windows 沙箱（ACL 后端）不拦工作区之外的写入，桌面、`Documents`、`.dsh`、`Temp` 都写得进去。「能写」不是安全边界，边界只由本节与 `ops-change-safety` 的 L0 白名单决定：取证里不混入任何写操作，也不跑伪只读（全盘 `-Recurse`、无 `-MaxEvents` 的 `Get-WinEvent`、`sfc /scannow`、`DISM /RestoreHealth`、`chkdsk /f`、无超时采样、网段扫描）。
- 每段写清在哪台主机、哪个 shell 执行；输出保留原文（时间戳、错误码、PID、路径），不只给结论；D10 计划任务 `Arguments` 等敏感参数按脱敏规则输出。
- 采样类（CPU、连接数、队列）跑两三次再判断，单点无意义。
- 只读也可能慢或有副作用：`Get-WinEvent` 在大日志上很慢、`netstat -b` 要提权、`Get-ChildItem -Recurse` 在大目录会卡——一律加时间窗或条数上限。

---

## D1 身份与系统基线

```powershell
$PSVersionTable.PSVersion; [Environment]::OSVersion.Version
(Get-CimInstance Win32_OperatingSystem) | Select-Object Caption,Version,BuildNumber,InstallDate,LastBootUpTime,TotalVisibleMemorySize,FreePhysicalMemory
Get-CimInstance Win32_ComputerSystem | Select-Object Name,Domain,Manufacturer,Model,TotalPhysicalMemory,NumberOfLogicalProcessors
(Get-CimInstance Win32_Processor) | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors,LoadPercentage
whoami /priv | Select-String 'SeDebugPrivilege|SeTakeOwnership|SeLoadDriver'
```

基线三问：这台机器**是谁**（角色：域机/工作机/跳板）、**跑了多久**（`LastBootUpTime` 与事件 6008/41 对得上吗）、**你是谁**（`Elevated=True/False`，决定后面哪些维度是盲区）。

## D2 服务与自启

```powershell
Get-Service | Where-Object Status -ne 'Running' | Sort-Object Name | Select-Object Name,Status,StartType
Get-CimInstance Win32_Service | Where-Object { $_.StartMode -eq 'Auto' -and $_.State -ne 'Running' } |
  Select-Object Name,DisplayName,StartName,PathName
# 怀疑被替换时：真实路径 + 启动账号 + 进程号
Get-CimInstance Win32_Service -Filter "Name='SERVICE_NAME'" | Select-Object Name,State,StartName,PathName,ProcessId
Get-CimInstance Win32_Service | Where-Object { $_.PathName -notmatch 'C:\\Windows\\System32|Program Files' } |
  Select-Object Name,StartName,PathName | Sort-Object StartName
```

判读口径：**Auto 且未运行**是「本该有服务却没起」，属中/高；`StartName=LocalSystem` 且路径在用户目录或 `Temp` 下，按「来源不明」处理，别急着停——先取证（路径、签名、父进程、创建时间）。

## D3 进程与资源

```powershell
Get-Process | Sort-Object WS -Descending | Select-Object -First 15 Name,Id,WS,CPU,StartTime
Get-CimInstance Win32_Process -Filter "Name='PROCESS.exe'" |
  Select-Object ProcessId,ParentProcessId,ExecutablePath,CommandLine,CreationDate
# 进程树：谁拉起了谁
Get-CimInstance Win32_Process | Select-Object ProcessId,ParentProcessId,Name | Sort-Object ParentProcessId
(Get-Counter '\Processor(_Total)\% Processor Time','\Memory\Available MBytes','\System\Processor Queue Length' -SampleInterval 2 -MaxSamples 3).CounterSamples |
  Select-Object Path,CookedValue
```

`Get-Counter` 必须带 `-MaxSamples`（否则就是 `-Continuous` 伪只读）。看 `CommandLine` 而不是只看进程名：同名进程带不同参数是两件事。

**深挖交接**：可疑进程、异常来源、持续资源占用、同名多实例、句柄/线程/等待链盲区或结束进程前风险评估交 `ops-win-process-manager`，来源与启动链交 `ops-win-process-provenance`；整机 CPU/内存/磁盘 I/O 瓶颈关联交 `ops-win-perf-triage`。

## D4 端口、连接与对外暴露面

「有进程在监听」≠「外面能连」，必须交叉验证五步：

```powershell
# 1) 谁绑通配地址（0.0.0.0 / ::）——这才是候选暴露面
Get-NetTCPConnection -State Listen | Where-Object { $_.LocalAddress -in '0.0.0.0','::' } |
  Select-Object LocalAddress,LocalPort,OwningProcess,
    @{n='Proc';e={(Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).Name}}
# 2) 端口有没有放行规则（没有 = 靠默认策略兜底，属隐式安全）
Get-NetFirewallRule -Enabled True -Direction Inbound -Action Allow | Get-NetFirewallPortFilter |
  Where-Object { $_.LocalPort -in PORT_A,PORT_B } | Select-Object LocalPort,InstanceID
# 3) 默认策略（NotConfigured = 靠系统默认 Block 兜底）
Get-NetFirewallProfile | Select-Object Name,Enabled,DefaultInboundAction
# 4) 监听者真实身份：http.sys 要反查 URL 注册，PID 4 只是内核代理
netsh http show servicestate
Get-CimInstance Win32_Service | Where-Object ProcessId -eq PID | Select-Object Name,StartName,PathName
# 5) 从本机网卡地址自测，区分「本机可连」与「仅 loopback」
Test-NetConnection -ComputerName <本机IPv4> -Port PORT
```

已建立连接按对端聚合，看是谁在往外连：

```powershell
Get-NetTCPConnection -State Established | Group-Object RemoteAddress,RemotePort |
  Sort-Object Count -Descending | Select-Object -First 10 Name,Count
```

隧道/虚拟网卡单独看：`198.18.0.0/15`（Meta/Clash 隧道）、`169.254.x`（自动地址）上若绑了 139/445，SMB 走隧道，横向面取决于对端是否可信——这是「观察」级，不是「高」。

## D5 磁盘、卷与文件系统

```powershell
Get-Volume | Select-Object DriveLetter,FileSystemLabel,FileSystem,SizeRemaining,Size,
  @{n='Free%';e={[math]::Round(100*$_.SizeRemaining/$_.Size,1)}}
Get-PhysicalDisk | Select-Object FriendlyName,MediaType,HealthStatus,OperationalStatus,Size
Get-Disk | Select-Object Number,FriendlyName,PartitionStyle,HealthStatus,OperationalStatus
```

阈值写数字：`Free% = SizeRemaining/Size`。另看**写入是否还在往下掉**：同一命令隔 10 分钟再跑一次，比单点更有说服力。

**深挖交接**：SMART/Reliability、Storage Spaces、坏道 L0 直接证据、分区/卷/文件系统异常交 `ops-win-storage-manager`；整机磁盘 I/O 延迟、IOPS 与队列瓶颈关联交 `ops-win-perf-triage`。

## D6 内存、页面文件与转储配置

```powershell
Get-CimInstance Win32_OperatingSystem | Select-Object @{n='UsedMB';e={($_.TotalVisibleMemorySize-$_.FreePhysicalMemory)/1KB}},@{n='TotalMB';e={$_.TotalVisibleMemorySize/1KB}}
Get-CimInstance Win32_PageFileSetting | Select-Object Name,InitialSize,MaximumSize
Get-CimInstance Win32_ComputerSystem | Select-Object AutomaticManagedPagefile
Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl' | Select-Object CrashDumpEnabled,DumpFile,MinidumpDir,AutoReboot,Overwrite
```

`CrashDumpEnabled`：0=无、1=完整、2=内核、3=小型、7=自动。**0x9F / 0xA 这类内核崩溃要完整 dump 时，2GB 页面文件往往不够**——先记下配置，别急改（改页面文件是 L4）。

**深挖交接**：持续内存压力、分页/硬错误与进程/磁盘 I/O 的关联分析交 `ops-win-perf-triage`；可疑进程占用交 `ops-win-process-manager`；崩溃 dump/cdb 分析交 `ops-emulator-vmm-bsod`。

## D7 崩溃与蓝屏证据

```powershell
# 41=非正常关机(带 BugcheckCode), 1001=WER BugCheck, 6008=上次关机是意外的, 161=转储创建失败
Get-WinEvent -FilterHashtable @{LogName='System'; Id=41,1001,6008,161; StartTime=(Get-Date).AddDays(-7)} -MaxEvents 50 |
  Select-Object TimeCreated,Id,ProviderName,@{n='Msg';e={$_.Message -replace '\s+',' '}} | Format-Table -Wrap
Get-ChildItem C:\WINDOWS\Minidump\*.dmp -ErrorAction SilentlyContinue |
  Sort-Object LastWriteTime -Descending | Select-Object Name,LastWriteTime,Length
Test-Path C:\WINDOWS\MEMORY.DMP
Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-WER-SystemErrorReporting'; StartTime=(Get-Date).AddDays(-7)} -MaxEvents 20 |
  Select-Object TimeCreated,Id,Message
```

事件 41 的 `BugcheckCode` 是十进制，换算十六进制才能对上 stop code（`0xA`=10、`0x9F`=159、`0x50`=80、`0x124`=292、`0x1E`=30）。**无 minidump 但有 41** = 转储链路坏了（页面文件太小/被清/`CrashDumpEnabled=0`），这本身是一条发现。

要定 faulting module 必须解析 dump（需 WinDbg，提权 L1）：

```powershell
winget install Microsoft.WinDbg
windbg -z C:\WINDOWS\Minidump\<file>.dmp -c "!analyze -v; q"
# 只认三个字段：MODULE_NAME / IMAGE_NAME / FAILURE_BUCKET_ID；没有它们就别下根因结论
```

反复蓝屏 + 装过模拟器/VirtualBox 系驱动时，直接切 `ops-emulator-vmm-bsod`，不要在通用清单里硬解。

## D8 驱动与内核模块面

```powershell
Get-CimInstance Win32_SystemDriver | Where-Object State -eq 'Running' |
  Select-Object Name,DisplayName,StartMode,PathName | Sort-Object Name
# 非微软签名的运行中驱动（来源不明的第一嫌疑）
Get-CimInstance Win32_SystemDriver | Where-Object State -eq 'Running' | ForEach-Object {
  $s = Get-AuthenticodeSignature $_.PathName -ErrorAction SilentlyContinue
  if ($s.SignerCertificate.Subject -notmatch 'Microsoft') { [pscustomobject]@{Name=$_.Name;Path=$_.PathName;Subject=$s.SignerCertificate.Subject;Status=$s.Status} }
}
Get-CimInstance Win32_SystemDriver | Where-Object State -eq 'Running' | Select-Object Name,StartMode | Sort-Object Name
Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-Kernel-PnP'; StartTime=(Get-Date).AddDays(-7)} -MaxEvents 30 |
  Select-Object TimeCreated,Id,LevelDisplayName,Message
```

`StartMode` 的原值要记（`Boot/System/Auto/Manual/Disabled`），回滚靠它；改它是 L4，不是取证。

## D9 事件日志

```powershell
$since = (Get-Date).AddHours(-24)
Get-WinEvent -FilterHashtable @{LogName='System'; Level=1,2; StartTime=$since} -MaxEvents 50 |
  Select-Object TimeCreated,Id,ProviderName,@{n='Msg';e={($_.Message -replace '\s+',' ').Substring(0,[Math]::Min(160,($_.Message -replace '\s+',' ').Length))}}
Get-WinEvent -FilterHashtable @{LogName='Application'; Level=1,2; StartTime=$since} -MaxEvents 50 |
  Select-Object TimeCreated,Id,ProviderName,LevelDisplayName
# 重复项优先：24h 内同 Id 同 Provider 出现 ≥3 次
Get-WinEvent -FilterHashtable @{LogName='System'; Level=1,2; StartTime=$since} -MaxEvents 500 |
  Group-Object Id,ProviderName | Where-Object Count -ge 3 | Sort-Object Count -Descending |
  Select-Object Count,Name
Get-WinEvent -FilterHashtable @{LogName='Security'; StartTime=$since} -MaxEvents 200 |
  Group-Object Id | Sort-Object Count -Descending | Select-Object -First 10 Count,Name
```

`-MaxEvents` 必写；要全量就分时间窗拉，不要一次 `Get-WinEvent -LogName System` 全量（那是伪只读）。

## D10 计划任务与自启

```powershell
Get-ScheduledTask | Where-Object State -ne 'Disabled' | Select-Object TaskPath,TaskName,State
Get-ScheduledTask | Where-Object { $_.Actions.Execute } |
  Select-Object TaskPath,TaskName,@{n='Exec';e={$_.Actions.Execute}},@{n='Args';e={'<redacted>'}},
    @{n='User';e={$_.Principal.UserId}}
Get-CimInstance Win32_StartupCommand | Select-Object Name,Command,Location,User
Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run','HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue | Format-List
Get-ScheduledTaskInfo -TaskName TASK_NAME -TaskPath TASK_PATH | Select-Object LastRunTime,LastTaskResult,NextRunTime
```

`LastTaskResult` 非 0 就是失败；`Actions.Execute` 指向用户目录/`Temp`/脚本解释器是常见驻留点，记路径与账号，别删（删是 L3）。

`TASK_NAME` 与 `TASK_PATH` 必须取自同一条任务记录；计划任务 `Arguments` 不输出原文，统一显示 `<redacted>`，只允许在内存中统计长度/参数数量等安全摘要，避免口令、令牌或敏感参数进入报告。

动态复测（2026-12-26，Windows 10 Enterprise LTSC 2019 隔离 VM，实际快照 `pre-win-update-rescue`）：D10 的 `TaskPath` 区分与 `Arguments` 脱敏在只读复测中通过——两个不同 `TaskPath` 下的同名禁用合成任务均在清单中保留 `TaskPath`、`Args` 为 `<redacted>`，合成哨兵在清单输出中命中 0；`Get-ScheduledTaskInfo -TaskName ... -TaskPath ...` 对正确路径返回结果，对错误路径与缺失任务报错。仅管理员 PS5.1、临时合成任务；未覆盖标准用户、真实敏感参数、Windows 11、Windows Server。该结果仅表明 D10 子项复测通过，不代表本技能全量动态 PASS。

**深挖交接**：任务运行账户/SID、触发器、动作、执行历史与失败事件的核对交 `ops-win-scheduler`；任务来源与启动链交 `ops-win-task-provenance`；可疑自启、捆绑残留交 `ops-win-adware-audit`。

## D11 网络、DNS、代理与时间同步

```powershell
Get-NetIPConfiguration | Select-Object InterfaceAlias,IPv4Address,IPv4DefaultGateway,DNSServer
ipconfig /all | Select-String 'DNS Servers|Default Gateway|Description|Physical Address'
Resolve-DnsName NAME -Type A,CNAME -Server DNS_SERVER
Get-DnsClientServerAddress | Select-Object InterfaceAlias,ServerAddresses
netsh winhttp show proxy
Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' | Select-Object ProxyEnable,ProxyServer
Test-NetConnection -ComputerName TARGET -Port PORT -InformationLevel Detailed
w32tm /query /status; w32tm /query /configuration | Select-String 'NtpServer|Type'
```

时间偏差 >5 分钟会让 Kerberos/证书/TLS 一起出问题，先测再猜；`w32tm /resync` 属于 L1（改状态），取证阶段只读。

## D12 防火墙与规则收敛

```powershell
Get-NetFirewallProfile | Select-Object Name,Enabled,DefaultInboundAction,DefaultOutboundAction
Get-NetFirewallRule -Enabled True -Direction Inbound -Action Allow |
  Select-Object DisplayName,Profile,Direction,Action | Select-Object -First 40
Get-NetFirewallRule -Enabled True -Direction Inbound -Action Allow | Get-NetFirewallPortFilter |
  Where-Object { $_.LocalPort -in '139','445','3389','5900','5985','22' } |
  Select-Object Protocol,LocalPort,InstanceID
Get-NetFirewallRule -Enabled True -Direction Inbound | Where-Object { $_.DisplayName -match 'WWW|IIS|HTTP' } |
  Select-Object DisplayName,Enabled,Profile,Action
```

`0.0.0.0/::` 上放行 139/445/3389/5900 且没有来源限制 = 高；默认策略 `NotConfigured` = 靠系统默认兜底，记「观察」并写清依据。

## D13 补丁、更新与安装足迹

```powershell
Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 15 HotFixID,InstalledOn,InstalledBy
(Get-CimInstance Win32_QuickFixEngineering).Count
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending' -ErrorAction SilentlyContinue
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired' -ErrorAction SilentlyContinue
Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-WindowsUpdateClient'; StartTime=(Get-Date).AddDays(-30)} -MaxEvents 30 |
  Select-Object TimeCreated,Id,LevelDisplayName,Message
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
  Select-Object DisplayName,DisplayVersion,InstallDate,Publisher | Sort-Object InstallDate -Descending | Select-Object -First 25
```

`RebootPending` / `RebootRequired` 存在 = 补丁半装，很多「莫名其妙」的现象来源于此；先记，再排重启窗口（L1）。

## D14 账号、权限与审计盲区

```powershell
Get-LocalUser | Select-Object Name,Enabled,LastLogon,PasswordLastSet,PasswordRequired
Get-LocalGroupMember -Group Administrators | Select-Object Name,ObjectClass,PrincipalSource
net localgroup administrators; net share; net session
Get-SmbShare | Select-Object Name,Path,Description,CurrentUsers
Get-SmbSession | Select-Object ClientComputerName,ClientUserName,NumOpens
Get-CimInstance Win32_LogonSession | Group-Object LogonType | Select-Object Count,Name
query user; qwinsta
Get-WinEvent -FilterHashtable @{LogName='Security'; Id=4624,4625,4634,4648; StartTime=(Get-Date).AddHours(-24)} -MaxEvents 200 |
  Group-Object Id | Select-Object Count,Name
```

审计盲区要显式写：`Elevated=False` 时 `Security` 日志常见只读到部分事件；`SAM`/`SECURITY` 注册表键读不到属预期；`clash_verge_service` 这类第三方服务私有目录 ACL 拒绝，记「路径 + 报错原文 + 提权后补查命令」。

**共享与凭据交接**：D14 只做账号、共享和会话的整机摘要。需要深挖共享权限、NTFS ACL/属主/继承、共享路径链/重解析点，或出现多会话/多身份映射、保存凭据与当前映射不一致等凭据冲突线索时，交 `ops-win-share-acl`；需要全机安全态势、Defender/防火墙/BitLocker 或安全日志深挖时，交 `ops-win-security-audit`。

---

## 判定阈值与分级（结论必须落到这张表上）

每条发现写清「命中哪一行，实测值是多少」，不许只给形容词。

| 级别 | 触发条件（任一命中） | 处置口径 |
|---|---|---|
| 阻断 | 数据已丢或正在丢；对外暴露 + 无鉴别；磁盘余量 <5%；服务 Down 且无冗余 | 立即处置，允许打断用户 |
| 高 | 24h 内 ≥1 次非正常关机 / BugCheck 未定位；盘余量 5–10%；非微软签名的 LocalSystem 服务来源不明；`0.0.0.0` 上 139/445/3389/5900 无来源限制 | 当天定位，给最小验证命令 |
| 中 | 24h 内同 Id 同 Provider 事件 ≥3 次；盘余量 10–15%；内存常驻 >85%；转储链路失效（无 dump / 161） | 排期修，带回滚 |
| 低 | 单次出现的启动期错误；页面文件偏小；非关键服务签名/路径未校验 | 记账，下次窗口处理 |
| 观察 | 只有相关性、无直接证据；`DefaultInboundAction=NotConfigured`；隧道/虚拟网卡上的监听 | 只记录 + 给复现条件，不做变更 |

阈值都要写出数字：`盘余量 = 剩余/总量`、`24h 事件数 = 计数/窗口`、`内存 = 已用/总量`。报告里不许出现「偏低」「较多」这类无数字表述。

## 盲区与假设

- 提权受限时先声明，再给「不靠提权的替代读法」：`applicationHost.config` 读不到就 `netsh http show servicestate`；`C:\inetpub\logs` 读不到就 `Invoke-WebRequest` 本机打一次看响应头；服务私有目录读不到就记下路径与 ACL 报错原文，交给提权后复验。
- 每条推断旁边写它的反证条件：「若 X 成立，则 Y 命令应输出 Z；若输出不是 Z，此推断作废」。
- 「未验证」清单写清三件事：没查什么、为什么没查（权限/工具/风险）、补查的最小命令。

## 每日只读取证定时任务（L0）

**为什么没有「预置任务」可写进配置**（本机运行时 0.2.2-rc.5 实测）：

- `@deepseek-ai/dsh-tool-schedule` 只导出 `name = 'tool-schedule'` 与 `inject = ['tools','systemPrompt']`，**没有 `static Config`**——在 `cordis.patch.yml` 给它写 `config:` 会直接触发校验错，所以那一行必须保持无 config。
- 任务由模型在运行时经 `ctx.schedule.create({ title, prompt, timing: { kind: 'rrule', rrule }, target })` 创建，持久化在 Host 的 `schedule` 域，**没有静态种子任务机制**。
- 可配开关在服务行 `id: schedule`（`@deepseek-ai/dsh-schedule`），`static Config` 只有 `deliveryHistoryDays`、`deliveryHistoryRecords`、`newSessionIntervalSeconds`。这行属 Host realm，本预设不去 patch 它。

| 项 | 值 |
|---|---|
| 频率 | 每天 1 次，`FREQ=DAILY`；建议本地 08:30 |
| 级别 | L0 只读，免授权 |
| 落盘 | `host_info-<TAG>-<YYYY-MM-DD>.md` |
| 超时预期 | 5–10 分钟；超 15 分钟按「跑偏」中止并记原因 |
| target | `this_session` |

```
schedule_create(
  title: "每日 L0 只读取证",
  rrule: "DTSTART;TZID=Asia/Shanghai:20261210T083000\nRRULE:FREQ=DAILY",
  target: "this_session",
  prompt: """
对 TARGET_HOST 做每日 L0 只读取证，全程只读，不改任何系统状态。
按 ops-win-host-triage 的 D1–D14 挑与现象相关的维度执行，每条命令必须带过滤或上限：
  D1 基线 / D2 服务 / D4 监听与防火墙策略 / D5 卷余量 / D7 崩溃事件（41,1001,6008,161 近 7 天）/ D9 24h 错误 Top。
读不到的项目（权限受限、路径不存在、需提权）一律写进「盲区与假设」，不猜、不补推理。
产出 host_info-<TAG>-<YYYY-MM-DD>.md，顺序：结论 → 分级（引用判定阈值表某一行）→ 关键证据表 → 盲区与假设 → 建议（只提不改）。
最后只回一行：分级结论 + 文件路径。
"""
)
```

`DTSTART` 必须写**未来的、真实存在的**本地时间（时区用 `TZID`，不要写死偏移）；一次性任务用 `RRULE:FREQ=DAILY;COUNT=1`。

首次启用核对四条（缺一条就停）：① `schedule_list` 的 `scheduledAt` = 明天同一时刻；② `schedule_view` 核对 prompt 完整、`TAG` 已替换；③ 先手动跑一遍同段 prompt，确认 15 分钟内落盘且无写操作；④ 次日查 `lastDelivery` 与落盘文件名。停用用 `schedule_edit action=delete`，暂停用 `active=false`，改时间用 `rrule=...`（别删了重建，会丢投递历史）。

## 证据落盘

单文件 `host_info-<TAG>-<YYYY-MM-DD>.md`，顺序固定：① 主机与时间（含时区）② 每条命令 + 原始输出（原样贴；D10 计划任务 `Arguments` 等敏感参数按脱敏规则输出）③ 分级发现（引用上表某行）④ 盲区 ⑤ 下一步。命令与输出必须能整段复制重跑；只留结论、删掉命令行的报告视为不合格。

单条命令输出 >200 行时：正文只留判定行 + 总条数，全量另存 `reports\raw-<TAG>-<YYYY-MM-DD>\<命令序号>.txt` 并给出路径。当日无异常也要落盘。

### 归档（.docx / .pdf，源文件必留）

`.md` 是证据本体；归档只读它、只写 `reports/archive/`，命名 `<TAG>-<YYYY-MM-DD>.docx` / `.pdf`。转完不删 md、不用归档覆盖原文。

```powershell
powershell -ExecutionPolicy Bypass -File tools\archive-host-info.ps1 -Source 'host_info-<TAG>-<YYYY-MM-DD>.md'
powershell -ExecutionPolicy Bypass -File tools\archive-host-info.ps1 -Source '...' -Format docx -DryRun
```

本机实测链路：`python-docx 1.2.0`（DSH 自带运行时 Python）+ Word 16.0 COM 导 PDF；`pandoc`、`LibreOffice`、`wkhtmltopdf`、`reportlab` 均未安装，不要写这类命令。归档链路分两步：`tools\md2docx.py` 把 md 排成 docx（标题层级、表格边框、等宽代码块），Word COM 把 docx 导成 PDF；转换前后对源文件做 SHA256 核对，前后不一致直接判失败，源文件只读不写。

Word 缺失或超时会自动降级到 Chrome/Edge `--headless --print-to-pdf`，结果里会标注渲染引擎与版式差异（文字同源、分页可能不同）——报告里照实写。

## 收尾

按「主机 → 采集时间 → 命令 → 关键输出」四列整理，再给判断。判断要能回答三个问题：现象是什么、证据在哪一行、下一步用哪条命令区分假设。

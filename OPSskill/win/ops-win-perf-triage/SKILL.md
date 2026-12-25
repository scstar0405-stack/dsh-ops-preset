---
name: ops-win-perf-triage
description: "Windows 电脑卡顿揪凶技能：CPU/内存/磁盘瓶颈（含按物理盘延迟/IOPS/队列与进程 I/O 关联）、风扇狂转、开机慢、不知道哪个进程能关、哪些开机自启该禁的 L0 只读诊断。先给大白话结论再附证据：总体负载 → Top 进程（带采样上限）→ 进程人话翻译 → 自启与计划任务盘点 → 开机耗时与电源计划；结束进程等级以 ops-win-process-manager 为准（L2–L4），禁用自启/改电源为 L2、改服务/页面文件为 L3，写入必须走三道闸门并给回滚。仅在用户说「电脑卡 / 风扇很响 / 开机慢 / 能关哪个进程」时加载正文。"
---

# 卡顿揪凶（Windows）

## 这是什么

回答用户最实在的三个问题：**现在为什么卡、这个进程能不能关、开机为什么这么慢**。

出发点不是「给一堆 PID 让他自己看」，而是**先翻成人话**：`svchost.exe` 占 20% CPU 正常吗？`MsMpEng.exe` 能不能结束？`ArmouryCrate` 是驱动还是推广？——这些问题在 §三 有对照表。

诊断全程 **L0 只读**；结束进程、禁用自启、改电源计划都在 §五 定级并走闸门。结束进程的执行、句柄/等待链和风险等级以 `ops-win-process-manager` 为准，本技能只给建议与交接。默认态度：**能不动系统进程就不动，先把「用户感觉到的卡」翻译成具体的一两类瓶颈**。

**交付物**：一份 `perf_triage-<TAG>-<YYYY-MM-DD>.md`（八节）+ 一句人话结论。

## 加载与执行约定

本技能按需加载：只有被点名或用户说「卡 / 慢 / 风扇响 / 开机慢」时才读正文。

- 加载 = **只授权 L0 诊断**，不授权结束进程、不授权禁用自启、不授权改服务。
- 采样必须有界：`-SampleInterval 2 -MaxSamples 5`、进程 Top N ≤ 15、计划任务查询按状态过滤。**禁止** `Get-Counter -Continuous`、`Get-Process` 全量逐进程读 `CPU` 历史、`while` 循环常驻采样。
- 进程 `CPU` 字段是「累计 CPU 秒数」不是「当前占用率」，两者混用会得出完全错误的结论——要用就明确写清口径。
- 判不了就写「需要更长采样」，不硬下结论；扫不到（权限、WMI 不可用）写进盲区。

## 一、先给结论卡

| 现象 | 最可能瓶颈 | 一句话解释 |
|---|---|---|
| 鼠标都拖影、风扇狂转 | CPU 单核打满 | 某个进程在死循环或解码/编译 |
| 开几个网页就卡、硬盘灯常亮 | 内存不足 → 换页到磁盘 | 内存不够时系统拿硬盘当内存用 |
| 点什么都转圈、任务管理器磁盘 100% | 磁盘队列排队 | 后台在扫盘/更新/索引 |
| 游戏掉帧、频率上不去 | 温度降频 / 显卡驱动 | 撞温度墙或功耗墙 |
| 开机两分钟才可用 | 自启项与登录脚本堆积 | 开机时几十个程序抢 IO |

一句话模板：**「现在卡的主因是磁盘被 `SearchIndexer.exe` 占满（证据：PhysicalDisk 活动时间 98%、该进程 IO 读写最高），不是 CPU 不够——所以关掉浏览器标签没用，要先让索引跑完或缩小索引范围。」**

## 二、L0 诊断链

### 1. 总体负载（有界采样）

```powershell
Get-Counter -Counter '\Processor(_Total)\% Processor Time','\Memory\Available MBytes','\PhysicalDisk(_Total)\% Disk Time','\PhysicalDisk(_Total)\Current Disk Queue Length' -SampleInterval 2 -MaxSamples 5 -ErrorAction SilentlyContinue |
  ForEach-Object { $_.CounterSamples } |
  Group-Object Path | ForEach-Object {
    [pscustomobject]@{ Counter=$_.Name; Avg=[math]::Round(($_.Group | Measure-Object CookedValue -Average).Average,1) }
  }
```

```powershell
Get-CimInstance Win32_OperatingSystem | Select-Object @{n='TotalGB';e={[math]::Round($_.TotalVisibleMemorySize/1MB,1)}},
  @{n='FreeGB';e={[math]::Round($_.FreePhysicalMemory/1MB,1)}}
Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, LoadPercentage, CurrentClockSpeed, MaxClockSpeed
```

- 内存「可用」低于总量 10% 且磁盘活动时间高 → 换页瓶颈；`LoadPercentage` 只是瞬时值，别拿它代表「一直很卡」。
- 磁盘活动时间长期 > 80% + 队列 > 2 → 磁盘瓶颈，继续看 §2 的 IO 大户。

### 2. Top 进程（CPU / 内存 / IO 三张榜）

```powershell
# 2.1 累计 CPU（口径：进程启动至今的 CPU 秒数，不是当前占用率）
Get-Process | Sort-Object CPU -Descending | Select-Object -First 15 ProcessName, Id, @{n='CPUSec';e={[math]::Round($_.CPU,1)}}, @{n='WorkSetMB';e={[math]::Round($_.WorkingSet64/1MB,0)}}

# 2.2 当前 CPU 占用（按进程名聚合，3 次采样取均值）
Get-Counter '\Process(*)\% Processor Time' -SampleInterval 1 -MaxSamples 3 -ErrorAction SilentlyContinue |
  ForEach-Object { $_.CounterSamples } | Where-Object InstanceName -ne '_total' |
  Group-Object InstanceName | ForEach-Object {
    [pscustomobject]@{ Proc=$_.Name; AvgPct=[math]::Round(($_.Group | Measure-Object CookedValue -Average).Average / [Environment]::ProcessorCount,1) }
  } | Sort-Object AvgPct -Descending | Select-Object -First 15

# 2.3 内存与磁盘 IO 大户
Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 10 ProcessName, Id, @{n='WorkSetMB';e={[math]::Round($_.WorkingSet64/1MB,0)}}
Get-Counter '\Process(*)\IO Data Bytes/sec' -SampleInterval 1 -MaxSamples 2 -ErrorAction SilentlyContinue |
  ForEach-Object { $_.CounterSamples } | Where-Object InstanceName -ne '_total' |
  Sort-Object CookedValue -Descending | Select-Object -First 10 InstanceName, @{n='MBps';e={[math]::Round($_.CookedValue/1MB,2)}}
```

- 同一进程多实例（`chrome`、`msedge`、`WeChat`）要按名字合并看总量，否则会误判「每个都不高」。
- `% Processor Time` 在多核机器上单进程可超过 100%，除以逻辑核数才是任务管理器口径，报告里注明用了哪种。

### 3. 进程人话翻译（能不能关）

| 进程 | 是什么 | 能不能结束 | 说明 |
|---|---|---|---|
| `System` / `Idle` | 内核与空闲 | **不能** | 结束会直接蓝屏；CPU 高多半是驱动在忙 |
| `svchost.exe` | 多个系统服务的宿主（一台机器几十个） | **不要整组结束** | 先看在跑哪个服务：`Get-CimInstance Win32_Service \| Where ProcessId -eq <PID>` |
| `csrss` / `wininit` / `smss` / `lsass` | 会话/登录/安全核心 | **不能** | 结束 = 立即重启或登录态崩溃 |
| `explorer.exe` | 桌面与任务栏 | 可重启（会自动拉起） | 卡死时重启它比重启整机快 |
| `dwm.exe` | 桌面窗口合成 | 不建议 | 结束会黑屏闪一下，重登恢复 |
| `MsMpEng.exe` | Windows Defender 实时扫描 | **不建议** | 它扫盘时磁盘 100% 是正常行为；关它等于关杀毒 |
| `SearchIndexer.exe` | 文件索引 | 可暂停（设置里） | 索引期间磁盘忙属正常，别当病毒 |
| `RuntimeBroker` / `conhost` | UWP 权限代理 / 控制台宿主 | 可结束 | 会自动重启，影响很小 |
| `audiodg.exe` | 音频引擎 | 不能 | 结束会没声音直到重启 |
| `spoolsv.exe` | 打印后台 | 可重启 | 打印卡住时重启它 |
| `ArmouryCrate` / `iCUE` / `Synapse` / `Nahimic` / `Vantage` / `SupportAssist` | 主板/外设/整机厂工具 | **谨慎** | 多为灯效、风扇曲线、驱动更新；关了灯效会失效，但通常不影响性能 |
| `ACE-Guard` / `EasyAntiCheat` / `BattlEye` / `Vanguard` | 游戏反作弊 | **不能结束** | 结束会被踢出对局或封号 |
| `WeChat` / `QQ` / `DingTalk` / `Feishu` / `Teams` | 聊天办公 | 可关 | 常驻内存大，但关了收不到消息 |
| `chrome` / `msedge` | 浏览器（多进程） | 可关 | 标签多时内存与 CPU 都高，属正常 |
| `Thunder` / `qBittorrent` / `baidunetdisk` / `aliyundrive` | 下载/网盘 | 可关 | 上传任务会占满上行，导致「网速慢」的错觉 |
| 名字带「助手 / 管家 / 卫士 / 加速器 / 极速版」的第三方 | 推广或捆绑常驻 | 可关，建议卸载 | 先用 §4 确认来源与安装时间 |

- 结论里必须写「**为什么不能关**」，不能只说「建议保留」。用户要的是理由。

### 4. 开机自启盘点（分三类，不一律判垃圾）

```powershell
# 4.1 注册表 Run / 启动文件夹
Get-CimInstance Win32_StartupCommand | Select-Object Name, Command, Location, User
# 4.2 登录触发的计划任务（只看启用的）
Get-ScheduledTask | Where-Object { $_.State -ne 'Disabled' -and $_.Triggers.CimClass.CimClassName -match 'Logon' } |
  Select-Object TaskName, TaskPath, State
# 4.3 自动启动的服务（信息量大，只看 Automatic）
Get-Service | Where-Object StartType -eq 'Automatic' | Select-Object Name, DisplayName, Status
```

分类口径：

| 类别 | 例子 | 处理 |
|---|---|---|
| **系统核心** | `Windows 安全中心`、`Defender`、`AudioSrv`、`WinDefend`、输入法框架 | 别动 |
| **驱动/硬件工具** | 显卡控制面板、`ArmouryCrate`、`iCUE`、`Synapse`、`Realtek`、`Lenovo Vantage`、`Dell SupportAssist` | 可关，但会丢灯效/风扇曲线/一键更新；说明清楚再动 |
| **第三方自启** | 云盘、聊天、下载、游戏平台、更新器、推广驻留 | 可关；按「开机是否马上要用」决定 |

- 「禁用自启」不等于「卸载」；报告里要分别给建议：**关自启**（快，可回滚）/ **卸载**（彻底，但可能带走功能）。
- 别把 `OneDrive`、`输入法`、`杀毒`、`触控板驱动` 直接建议禁用——这是普惠场景里最容易引发投诉的一类误判。

### 5. 开机耗时与电源

```powershell
# 开机/关机耗时事件（只读，最近 5 次）
Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-Diagnostics-Performance/Operational'; Id=100} -MaxEvents 5 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, @{n='BootMs';e={($_.Properties[3].Value)}}, @{n='Degradation';e={($_.Properties[4].Value)}}
powercfg /getactivescheme
```

- 有「开机 2 分钟」投诉时，先看这条事件的 `BootMs` 是否真慢，再对照 §4 的自启数量；事件缺失就说明该日志被关，记盲区。
- 节能/平衡计划在笔记本上更省电但更卡；改计划属 L2，先给证据（是不是 `Power saver`）。

### 6. 温度与降频（能测就测，测不到就写盲区）

```powershell
Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction SilentlyContinue |
  Select-Object InstanceName, @{n='Celsius';e={[math]::Round(($_.CurrentTemperature/10)-273.15,1)}}
```

- 这条 WMI 在多数消费级主板返回「不支持」，属正常；不要因为取不到就断言「温度正常」。
- 风扇狂转 + 频率上不去 + 灰尘史 → 优先建议清灰/换硅脂（物理动作，不在软件修复范围内）。
- `Get-CimInstance Win32_Processor | Select CurrentClockSpeed, MaxClockSpeed` 只能看到瞬时频率，降频要连续采样才能看出来。

### 7. 按物理盘的 I/O 与进程关联（有界短采样）

目标：把“磁盘 100%”拆到具体物理盘，区分活动时间、延迟、IOPS 与队列压力，再与同一时间窗的进程 I/O 排行并列；不能只看 `_Total`。

```powershell
# 一次组合采样：2 秒 × 3，共约 6 秒；覆盖 PhysicalDisk(*) 与 Process(*)。
$paths = @(
  '\PhysicalDisk(*)\% Disk Time',
  '\PhysicalDisk(*)\Avg. Disk sec/Read',
  '\PhysicalDisk(*)\Avg. Disk sec/Write',
  '\PhysicalDisk(*)\Disk Reads/sec',
  '\PhysicalDisk(*)\Disk Writes/sec',
  '\PhysicalDisk(*)\Current Disk Queue Length',
  '\Process(*)\IO Data Bytes/sec'
)
$samples = Get-Counter -Counter $paths -SampleInterval 2 -MaxSamples 3 -ErrorAction SilentlyContinue
$all = @($samples | ForEach-Object { $_.CounterSamples })
$diskStats = $all | Where-Object Path -match '^\\physicaldisk\\' |
  Group-Object InstanceName, Path | ForEach-Object {
    [pscustomobject]@{
      Instance = $_.Group[0].InstanceName
      Counter  = ($_.Group[0].Path -replace '^.*\\','')
      Avg      = ($_.Group | Measure-Object CookedValue -Average).Average
    }
  }
$topProcIo = $all | Where-Object { $_.Path -match '^\\process\\' -and $_.InstanceName -ne '_total' } |
  Group-Object InstanceName | ForEach-Object {
    [pscustomobject]@{ Instance=$_.Name; AvgMBps=[math]::Round((($_.Group | Measure-Object CookedValue -Average).Average)/1MB,2) }
  } | Sort-Object AvgMBps -Descending | Select-Object -First 10
```

- 按实例合并展示 `% Disk Time`、`Avg. Disk sec/Read`/`Avg. Disk sec/Write`、`Disk Reads/sec + Disk Writes/sec`（IOPS）和 `Current Disk Queue Length`；延迟换算为毫秒（秒值 × 1000）。能映射 `Get-Disk -Number` 就标出磁盘号/友好名，映射失败保留实例名并标“未映射”。
- 判读以延迟、队列、IOPS 和时间窗交叉为主：活动时间高不等于盘坏；仅在延迟升高、队列持续偏高或 IOPS 异常且与用户卡顿时间重合时提示磁盘压力。阈值只能作线索，须与介质类型（HDD/NVMe/RAID/虚拟盘）和基线对比，不写“坏盘/坏道”。
- `IO Data Bytes/sec` 是所有 I/O（文件、网络、管道等）的进程级总量，不是“某进程对某物理盘”的实时 IOPS；`Process(*)` 也不能可靠映射 PID 或同名多实例。只能写“同一时间窗的总体 I/O 排行与磁盘压力关联线索”；要做逐进程-逐盘归因，须说明需要 ETW/Resource Monitor 等额外证据，不在本技能 L0 自动执行。
- 组合采样失败、实例缺失或采样不足时写“未检查/不确定（采样不足或工具缺失）”；不得用 `_Total` 一项代替所有物理盘，也不得改用常驻采样。

测试矩阵：`docs/win-perf-triage-test-matrix.md`（2026-12-25 W-01 已在 Windows 10 Enterprise LTSC 2019 隔离 VM 以管理员 PS5.1 + PS7.5 执行，部分完成、未全量 PASS；非管理员、多物理盘、Windows 11 与 Server 未执行；实际快照 `pre-win-update-rescue`，预设 `pre-win-perf-triage` 不存在；逐项结果见矩阵 §8）。

## 三、判定表

| 证据组合 | 结论 | 下一步 |
|---|---|---|
| CPU 总占用 > 85%，单进程占大头 | 单进程打满 | 查该进程来源；必要时按 `ops-win-process-manager` 评估（正常关闭 L2 / 强制结束 L3） |
| CPU 不高、内存可用 < 10%、磁盘忙 | 内存不足换页 | 加内存 / 关大内存程序 / 扩页面文件（L2） |
| CPU 不高、磁盘活动 100%、IO 大户是索引/更新/杀毒 | 磁盘瓶颈 | 等它跑完；缩小索引范围（L2） |
| 磁盘健康但开机慢、自启几十个 | 自启堆积 | 分批禁用（L2，记原状态） |
| 游戏掉帧、温度高、频率低于基频 | 温度墙/功耗墙 | 清灰、限帧、调电源（L2） |
| 一切正常但用户喊卡 | 感知差异/特定软件 | 让用户复现具体操作，用 §2 定时采样 |

## 四、报告结构

`perf_triage-<TAG>-<YYYY-MM-DD>.md`，八节：①一句话结论 ②总体负载（CPU/内存计数均值与按物理盘延迟/IOPS/队列）③Top 进程三榜（注明口径与同窗 I/O 关联）④进程人话翻译（只列用户问到的与 Top 15）⑤自启分类清单（系统/驱动硬件/第三方）⑥开机耗时与电源计划 ⑦盲区（WMI 不可用、权限不足、采样太短、实例未映射）⑧建议动作（按对应风险分级；结束进程按 `ops-win-process-manager` 的 L2–L4，每条带回滚/复验）。

## 五、处置动作定级与三道闸门

| 动作 | 级别 | 影响 | 回滚 |
|---|---|---|---|
| 结束单个第三方进程（用户级） | L2（正常关闭）/ L3（强制结束） | 该程序未保存内容丢失；聊天/下载中断 | 重新打开；必要时重登 |
| 重启 `explorer.exe` | L3 | 桌面闪一下，任务栏重建 | 自动恢复；按会话影响评估 |
| 暂停索引（设置里关「搜索索引」） | L2 | 文件搜索变慢 | 重新开启 |
| 禁用开机自启（任务管理器/计划任务） | L2 | 对应程序开机不自启 | 记原状态（名称+位置+命令），原样恢复 |
| 改电源计划 | L2 | 续航/噪音变化 | `powercfg /setactive` 原 GUID |
| 改服务启动类型（如 `SysMain`、`WSearch`） | L3 | 影响系统缓存/搜索行为，可能需要重启 | 记录原 `StartType`，`Set-Service` 改回；建还原点 |
| 扩/关页面文件 | L3 | 需重启；影响崩溃转储 | 记录原设置 |

**风险等级以 `ops-win-process-manager` §5 为准**：本技能不直接执行结束进程、重启桌面或服务操作，只输出分级建议并交接；正常关闭与强制结束、会话影响、系统/业务进程的边界不得降级。其他动作仍按上表 L2–L3 定级。

**三道闸门（原文）**：核对校验 → 危险操作确认 → 人工最后授权。

- 结束进程前必须提醒：**未保存的文档会丢**；浏览器多标签会一起没。
- 禁用自启前先把原状态落盘（`Win32_StartupCommand` 全量导出 + 计划任务 `Export-ScheduledTask`），否则「想恢复」时无从下手。
- 系统进程（`System`、`csrss`、`wininit`、`lsass`、`MsMpEng`、反作弊）**一律不提供结束操作**，只解释。

## 六、常见误判（普惠场景高频）

- **「内存占用 90% 就是不够用」**：Windows 会拿空闲内存做缓存（standby），任务管理器「可用」才是关键；先看 `Available MBytes` 与换页。
- **任务管理器磁盘 100% 不等于硬盘坏**：更新、索引、杀毒的连续读写在机械盘上很容易打满；先看 IO 大户是谁。
- **CPU 高先怀疑病毒是错的顺序**：先看是谁、在干什么（编译、解压、解码、扫描），再谈恶意。
- **结束 `svchost.exe` 会连带断网/掉声/蓝屏**：它是服务宿主，永远先查承载的服务。
- **「开机慢」常被自启背锅**：也可能是磁盘健康、快速启动被关、域策略登录脚本；先看 §5 的 `BootMs` 证据。
- **风扇狂转不一定是软件**：灰尘、硅脂老化、机箱风道、环境温度都算；软件侧只能看频率与负载。
- **禁用自启后「电脑更快了」需要复测**：别只凭感觉，用同一套采样再跑一遍对比。
- **游戏反作弊进程结束 = 掉线/封号**：这类进程即使占用高也不动，只解释。

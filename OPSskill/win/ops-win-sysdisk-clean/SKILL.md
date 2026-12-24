---
name: ops-win-sysdisk-clean
description: "Windows 单系统盘（默认 SystemDrive，通常是 C:）占用扫描与清理的主技能：扫描阶段 L0 只读、带深度/数量/超时上限、跳过重解析点、权限缺失只记盲区；清理阶段按 S0–S3 四级删除影响分级执行，S3 系统区默认锁死，任何删除都走三道闸门。仅在用户显式点名或明确要求「清理系统盘 / C 盘满了」时加载正文，常规对话不主动读取。"
---

# 系统盘扫描与清理（Windows，单系统盘）

## 这是什么

回答两个问题：**C 盘的空间被谁占了**，以及**哪些能安全删、哪些碰了就出事**。

本技能是阶段一：**只处理单系统盘**（默认 `$env:SystemDrive`，通常是 `C:`）。多盘/全盘扫描、迁移到其它卷、跨卷去重属阶段二，不在本技能范围。默认策略是「宁可少删，不可误删」：扫描可以放开跑，清理一次只做一层。

**唯一交付物**是一份报告（`disk_scan-<TAG>-<YYYY-MM-DD>.md`）+ 一张待确认的清理提案表。不存在「一键清理到底」的默认路径。

## 加载与执行约定

本技能按需加载：目录里只有 `SKILL.md`，启动时只登记 `name` / `description`，正文不读进上下文，只有被点名或明确要求清理系统盘时才读一次。

- 加载本技能 = **只授权扫描（L0）**，不授权删除。删除必须在用户看到提案表并明确同意后，逐项执行。
- 扫描阶段严守只读：不删、不移动、不改属性、不改 ACL、不跑 `cleanmgr`、不跑 `dism /StartComponentCleanup`（那条是 L2 写操作）。
- 清理阶段必须复述三道闸门：**核对校验 → 危险操作确认 → 人工最后授权**。缺一步就停在提案，不执行。
- 所有命令单行可复制、带路径与上限；不含 `Remove-Item -Recurse` 通配、不含 `del /s /q`、不含 `format`、`diskpart clean`、`vssadmin delete shadows`。
- 权限不足（非管理员）时照常扫描，把读不到的区域写进「扫描盲区」，报错原文照贴；**不许用「未见异常」掩盖读不到**。

## 一、扫描阶段（L0，只读）

### 0. 前置：定盘符、体积、文件系统

```powershell
$drv = $env:SystemDrive
$drv
Get-Volume -DriveLetter $drv.TrimEnd(':') | Select-Object DriveLetter,FileSystemLabel,FileSystem,HealthStatus,
  @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}},@{n='FreeGB';e={[math]::Round($_.SizeRemaining/1GB,1)}},
  @{n='FreePct';e={[math]::Round(100*$_.SizeRemaining/$_.Size,1)}}
fsutil volume diskfree "$drv\"
Get-PhysicalDisk | Select-Object FriendlyName,MediaType,BusType,HealthStatus,@{n='SizeGB';e={[math]::Round($_.Size/1GB,0)}}
([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
  [Security.Principal.WindowsBuiltInRole]::Administrator)
```

最后一行决定后面哪些探针能跑：`False` 时卷影、`WinSxS` 分析、系统还原占用、`openfiles` 都读不全，直接标进盲区。

盘符不写死：`$env:SystemDrive` 取不到才回落 `C:`，并在报告里写明实际盘符。

### 1. 扫描参数（三个上限，缺一不可）

| 参数 | 默认 | 作用 |
|---|---|---|
| 深度 | 3 层 | 超过就停，不递归到底 |
| 扫描条目 | 5 万条（每个探针累计） | 命中即截断并标注「已截断」 |
| 单探针超时 | 120 秒 | 超时记录耗时与已扫描路径，不重试到底 |

```powershell
$ErrorActionPreference = 'Continue'
$MAX_DEPTH = 3
$MAX_ITEMS = 50000
$TIMEOUT_SEC = 120

function New-ScanState {
  param([int]$TimeoutSec)
  @{
    Files = 0; Items = 0; Reparse = 0; Truncated = $false; TimedOut = $false
    Deadline = (Get-Date).AddSeconds($TimeoutSec)
    Errors = (New-Object System.Collections.ArrayList)
  }
}

function Get-BoundedFiles {
  param([string]$Root, [int]$MaxDepth = 3, [int]$MaxItems = 50000,
    [hashtable]$State, [switch]$EmitReparse)
  $stack = New-Object 'System.Collections.Generic.Stack[object]'
  $stack.Push([pscustomobject]@{ Path = $Root; Depth = 0 })
  while ($stack.Count -gt 0) {
    if ($State.TimedOut -or $State.Truncated) { break }
    if ((Get-Date) -ge $State.Deadline) { $State.TimedOut = $true; break }
    $node = $stack.Pop()
    try { $entries = @(Get-ChildItem -LiteralPath $node.Path -Force -ErrorAction Stop) }
    catch {
      [void]$State.Errors.Add(('{0}: {1}' -f $node.Path, $_.Exception.Message))
      continue
    }
    foreach ($e in $entries) {
      if ($State.TimedOut -or $State.Truncated) { break }
      if ((Get-Date) -ge $State.Deadline) { $State.TimedOut = $true; break }
      if ($State.Items -ge $MaxItems) { $State.Truncated = $true; break }
      $State.Items = $State.Items + 1
      if (($e.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        $State.Reparse = $State.Reparse + 1
        if ($EmitReparse) { $e }
        continue
      }
      if (-not $EmitReparse -and -not $e.PSIsContainer) {
        $State.Files = $State.Files + 1
        $e
      }
      if ($e.PSIsContainer -and (($node.Depth + 1) -lt $MaxDepth)) {
        $stack.Push([pscustomobject]@{ Path = $e.FullName; Depth = $node.Depth + 1 })
      }
    }
  }
}
```

- `New-ScanState` 每个探针创建一次；`Deadline` 是该探针的硬截止，超时/条目达上限后立即停止后续目录并写入报告。底层单次目录枚举若在系统中长时间阻塞，PowerShell 不能强杀该调用；返回后会检查截止时间，不再继续遍历。
- `Get-BoundedFiles` 逐层枚举，**不传 `-Recurse`**；先检查 `ReparsePoint` 再决定是否下钻。`-EmitReparse` 只登记重解析点、不进入其目标；普通文件输出，重解析文件也跳过。`$scan.Errors`、`Reparse`、`Truncated`、`TimedOut` 必须随报告保存。
- `Get-ChildItem -Recurse` 不带深度就是伪只读（可能跑几十分钟、把 IO 打满、把正在写盘的服务拖挂）。空间统计一律使用上面的有界遍历，不直接跑无界递归。

### 2. 探针 1：一级目录占用（最有用的一张表）

```powershell
$scan = New-ScanState -TimeoutSec $TIMEOUT_SEC
Get-ChildItem "$drv\" -Directory -Force -ErrorAction SilentlyContinue |
  Where-Object { ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0 } |
  ForEach-Object {
    if ($scan.Truncated -or $scan.TimedOut) { return }
    $d = $_
    $sum = 0; $n = 0
    @(Get-BoundedFiles -Root $d.FullName -MaxDepth $MAX_DEPTH -MaxItems $MAX_ITEMS -State $scan) |
      ForEach-Object { $sum += $_.Length; $n++ }
    [pscustomobject]@{ Dir = $d.Name; GB = [math]::Round($sum/1GB,2); Files = $n; Depth = $MAX_DEPTH }
  } | Sort-Object GB -Descending | Format-Table -AutoSize
[pscustomobject]@{ ScannedItems=$scan.Items; Files=$scan.Files; ReparseSkipped=$scan.Reparse;
  Truncated=$scan.Truncated; TimedOut=$scan.TimedOut; ErrorDirs=$scan.Errors.Count }
```

要点：

- `-Force` 才能看到隐藏/系统目录（`$Recycle.Bin`、`System Volume Information`），否则报告会系统性少报。
- 深度 3 的合计是**下界**，不是真值；报告里写「≥ X GB（深度 3 下界）」。
- `System Volume Information` 普通权限下必然拒绝访问 → 盲区，不重试。

### 3. 探针 2：大文件 Top 30（阈值 + 深度双限）

```powershell
$scan = New-ScanState -TimeoutSec $TIMEOUT_SEC
Get-BoundedFiles -Root "$drv\" -MaxDepth $MAX_DEPTH -MaxItems $MAX_ITEMS -State $scan |
  Where-Object { $_.Length -ge 1GB } |
  Sort-Object Length -Descending | Select-Object -First 30 |
  Select-Object @{n='GB';e={[math]::Round($_.Length/1GB,2)}},LastWriteTime,FullName
[pscustomobject]@{ ScannedItems=$scan.Items; Files=$scan.Files; ReparseSkipped=$scan.Reparse;
  Truncated=$scan.Truncated; TimedOut=$scan.TimedOut; ErrorDirs=$scan.Errors.Count }
```

大文件是「一眼能看懂」的证据：`pagefile.sys`、`hiberfil.sys`、`swapfile.sys`、`*.vhdx`（WSL/Docker/Hyper-V）、`*.vmdk`/`*.vdi`（模拟器/虚拟机）、`*.iso`、`*.bkf`、崩溃转储 `*.dmp`。这些**大部分不能删**，只能改位置或收缩——先归类，不要顺手 `Remove-Item`。

### 4. 探针 3：最近修改时间分布（判断「是不是活数据」）

```powershell
$scan = New-ScanState -TimeoutSec $TIMEOUT_SEC
$now = Get-Date
$buckets = [ordered]@{ '7d' = 7; '30d' = 30; '180d' = 180; '1y+' = 3650 }
$cuts = @{}; $counts = @{}
foreach ($k in $buckets.Keys) { $cuts[$k] = $now.AddDays(-$buckets[$k]); $counts[$k] = 0 }
Get-BoundedFiles -Root "$drv\" -MaxDepth $MAX_DEPTH -MaxItems $MAX_ITEMS -State $scan |
  ForEach-Object {
    foreach ($k in $buckets.Keys) {
      if ($_.LastWriteTime -ge $cuts[$k]) { $counts[$k] = $counts[$k] + 1 }
    }
  }
$buckets.Keys | ForEach-Object { [pscustomobject]@{ Bucket = $_; Files = $counts[$_] } }
[pscustomobject]@{ ScannedItems=$scan.Items; Files=$scan.Files; ReparseSkipped=$scan.Reparse;
  Truncated=$scan.Truncated; TimedOut=$scan.TimedOut; ErrorDirs=$scan.Errors.Count }
```

最近 7 天还在写的目录，清理前必须先确认没有进程占用（见探针 5）。**「很久没改」不等于「没人用」**：服务的数据文件常常只在写入时更新。

### 5. 探针 4：占用与句柄

```powershell
Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 15 Name,Id,
  @{n='WS_MB';e={[math]::Round($_.WorkingSet64/1MB,0)}},Path
Get-Process | Where-Object { $_.Path -like "$drv\*" } | Group-Object Path | Sort-Object Count -Descending |
  Select-Object -First 15 Count,Name
# 需要管理员 + 开启 openfiles 跟踪才有意义；未开启就跳过并记盲区
openfiles /query /fo csv 2>$null | Select-Object -First 20
```

判定「文件被占用」的可靠办法不是猜，而是删除前用 `-WhatIf` 先跑一遍（见清理阶段），或者用 `handle.exe <name>`（Sysinternals，未安装就明说没装，不要编造输出）。

### 6. 探针 5：重解析点与链接（必须跳过，必须记录）

```powershell
$scan = New-ScanState -TimeoutSec $TIMEOUT_SEC
Get-BoundedFiles -Root "$drv\" -MaxDepth $MAX_DEPTH -MaxItems $MAX_ITEMS -State $scan -EmitReparse |
  Select-Object FullName,@{n='Target';e={$_.Target}},LinkType
[pscustomobject]@{ ReparseSkipped=$scan.Reparse; Truncated=$scan.Truncated; TimedOut=$scan.TimedOut }
```

`C:\Users\<u>\AppData\Local\Application Data` 这类自指链接会把递归扫描带进死循环、把同一个目录算两遍。扫描统一使用 `Get-BoundedFiles`：先判断 `ReparsePoint`，不进入其目标；`-EmitReparse` 只登记清单。报告里写明**跳过/登记了哪些、为什么**。

### 7. 探针 6：系统保留项（只读分析，不做清理）

```powershell
# 页面文件 / 休眠文件 / 交换文件
Get-Item "$drv\pagefile.sys","$drv\hiberfil.sys","$drv\swapfile.sys" -Force -ErrorAction SilentlyContinue |
  Select-Object Name,@{n='GB';e={[math]::Round($_.Length/1GB,2)}},LastWriteTime
(Get-CimInstance Win32_PageFileUsage | Measure-Object AllocatedBaseSize -Sum).Sum

# 组件存储真实占用（只分析；/StartComponentCleanup 是写操作，不在这步跑）
# 需要管理员
dism /online /cleanup-image /analyzecomponentstore

# 卷影/系统还原占用（只读查询）
vssadmin list shadowstorage 2>$null
Get-ComputerRestorePoint -ErrorAction SilentlyContinue | Select-Object -First 10 CreationTime,Description
```

`WinSxS` 用资源管理器看动辄十几 GB，那是**硬链接口径的虚高**，真实可释放量看 `analyzecomponentstore` 的「可回收」行。报告里必须写清这一点，否则用户会以为删 `WinSxS` 能腾出十几 GB——删了只会毁系统。

### 8. 扫描盲区（独立成节，逐条写）

按这个格式记，每条都要有「为什么没读到 + 补查命令」：

| 区域 | 原因 | 补查方式 |
|---|---|---|
| `C:\System Volume Information` | 拒绝访问（需 SYSTEM/管理员） | 管理员 + `vssadmin list shadowstorage` |
| 其它用户 Profile | ACL 拒绝 | 管理员 + `Get-ChildItem` 带 `-Force`，或 `runas /user:Administrator` |
| `C:\Windows\CSC`、`C:\Windows\Prefetch` | 系统保护 | 管理员只读查询；不清理 |
| 被占用的日志/数据库 | 文件锁 | 关服务后读，或 `handle.exe` 定位持有者 |

## 二、S0–S3：删除影响四级与系统区锁死

判定先看**路径**，再看**是否被服务/进程引用**，最后看**重建成本**。三项都过才降级。

| 级别 | 含义 | 典型对象 | 默认动作 |
|---|---|---|---|
| **S3** | 强锁区，禁删 | `C:\Windows\WinSxS`、`C:\Windows\System32`、`C:\Windows\SysWOW64`、`C:\Windows\Boot`、`C:\Boot`、`C:\EFI`、`C:\Program Files\WindowsApps`、`C:\Windows\System32\config`（注册表 hive）、`C:\Windows\Fonts`、驱动仓库 `C:\Windows\System32\DriverStore`、`$WinREAgent`、卷影/还原点本体 | **拒绝**，连提案都不生成 |
| **S2** | 高危，影响软件或运行时 | `C:\Program Files`、`C:\Program Files (x86)`、模拟器/虚拟机镜像、开发环境（`anaconda3`、`node_modules` 全局、`.gradle`、`.m2`、`Android\Sdk`）、安装包缓存（`C:\Windows\Installer` 的 msi 本体） | 不进一键批量；逐项提案，写明重装/回滚成本 |
| **S1** | 中危，影响配置、缓存或工作数据 | 浏览器缓存、IDE 索引、包管理器缓存（`%LOCALAPPDATA%\pip\cache`、`npm-cache`、`NuGet`）、用户目录里的非临时文件、工作区、`Documents`/`Desktop` 下的归档 | 逐项核对，先给「影响哪个软件/哪份数据」，确认后单条执行 |
| **S0** | 低危，常规临时与回收站 | `%TEMP%`、`C:\Windows\Temp` 里 7 天前且未被占用的文件、回收站、`*.tmp`/`*.log` 过期产物、Windows 更新下载缓存 `C:\Windows\SoftwareDistribution\Download` | 汇总清单 + 总大小 + 确认后执行；仍逐条列路径 |

### 系统区锁死规则（硬约束）

1. 命中 S3 路径前缀 → 直接拒绝，并在报告里写「已锁定，原因：系统组件/引导/注册表/驱动仓库」。**不接受「用户说删就删」**，也不提供「强制删除」命令。
2. 判定用前缀匹配，大小写不敏感，覆盖 8.3 短名（`PROGRA~1`）与 `\\?\C:\` 长路径前缀。
3. `C:\Windows` 下除 S0 白名单（`Temp`、`SoftwareDistribution\Download`、`Logs\CBS` 的旧 cab）外一律视为 S2 以上，不批量。
4. 任何「移动/迁移」也按同级处理：`pagefile.sys` 迁移是 L4（改引导/内存配置），`hiberfil.sys` 关闭休眠是 L1，`WinSxS` 清理只能用 `dism /StartComponentCleanup`（L2，走变更护栏）。
5. 系统还原点、卷影副本的删除属 L3，必须单独授权；本技能只读它、不删它。

### 定级示例（照这个口径写，不要只给形容词）

- `C:\Users\a\AppData\Local\Temp\*.tmp`（30 天未改、无占用）→ **S0**，可清。
- `C:\Users\a\AppData\Local\pip\cache`（1.2 GB）→ **S1**，清了只影响下次装包变慢。
- `C:\Users\a\AppData\Local\Android\Sdk`（18 GB）→ **S2**，清了 Android 构建全废，要重新下 SDK。
- `C:\ProgramData\MuMuVMM\vms\*.vdi`（40 GB）→ **S2**，清了模拟器实例全没，用户数据一起丢。
- `C:\Windows\WinSxS`（资源管理器显示 12 GB）→ **S3 且不可删**；真实可回收以 `analyzecomponentstore` 为准。

## 三、清理阶段（三道闸门 + 逐项执行）

### 提案表（先给表，不动手）

| # | 路径 | 级别 | 预估释放 | 影响范围 | 回滚/恢复 | 验证命令 |
|---|---|---|---|---|---|---|
| 1 | `%TEMP%\*.tmp`（>7d） | S0 | 3.2 GB | 无（下次运行重建） | 无（不可恢复，但无价值） | 清理后 `Get-ChildItem $env:TEMP` 计数 |
| 2 | `...\pip\cache` | S1 | 1.2 GB | 下次 `pip install` 重新下载 | 无 | `pip cache dir` 仍存在即可 |

规则：

- **一次只提一层**。S0 单独一批；S1/S2 逐项，不合并成「一键」。
- 预估释放写区间（`2.8–3.4 GB`）并注明口径：`Sum(Length)` 还是卷上实际回收。
- 影响范围必须指名软件或数据类型，不许写「可能影响系统」这种废话。
- 回滚写清「能不能恢复、怎么恢复」；能进回收站的（用户数据）默认走回收站，不直接 `Remove-Item`。

### 三道闸门（原文复述，一步不少）

1. **核对校验**：路径、级别、大小、影响、回滚五项都在提案里，且路径逐字符与扫描结果一致（不能是通配符猜的）。
2. **危险操作确认**：把「将删除什么、多少、删了会怎样」讲成一句人话，等用户明确说「执行」。
3. **人工最后授权**：逐项确认，用户只说「清吧」时按 S0 批次处理，S1/S2 必须再要一次明确同意。

### 执行（示例：S0 批次，逐条、带 -WhatIf 预演）

```powershell
# 1) 先预演：只打印将被删除的条目
$cut = (Get-Date).AddDays(-7)
$targets = Get-ChildItem $env:TEMP -File -Force -ErrorAction SilentlyContinue |
  Where-Object { $_.LastWriteTime -lt $cut -and $_.Length -gt 0 }
$targets | Measure-Object Length -Sum | Select-Object Count,@{n='GB';e={[math]::Round($_.Sum/1GB,2)}}
$targets | Select-Object -First 20 FullName,@{n='MB';e={[math]::Round($_.Length/1MB,1)}},LastWriteTime

# 2) 逐条删除：失败（占用/权限）就记下来，不重试、不强删、不接管所有权
$freed = 0; $skipped = @()
foreach ($f in $targets) {
  try { $len = $f.Length; Remove-Item $f.FullName -Force -ErrorAction Stop; $freed += $len }
  catch { $skipped += [pscustomobject]@{ Path = $f.FullName; Reason = $_.Exception.Message } }
}
"释放约 {0} GB；跳过 {1} 项" -f [math]::Round($freed/1GB,2), $skipped.Count
$skipped | Format-Table -AutoSize
```

被占用的文件**必须跳过并如实汇报**（数量 + 原因 + 持有进程如果查得到）。不许 `takeown`/`icacls` 提权硬删，更不许重启后 `PendingFileRenameOperations` 强删。

### 复验（清理必须带复验，否则视为未完成）

```powershell
Get-Volume -DriveLetter $drv.TrimEnd(':') | Select-Object DriveLetter,
  @{n='FreeGB';e={[math]::Round($_.SizeRemaining/1GB,2)}}
Get-Service Winmgmt,EventLog,ProfSvc,Themes -ErrorAction SilentlyContinue | Select-Object Name,Status
Get-WinEvent -FilterHashtable @{LogName='System'; Level=1,2; StartTime=(Get-Date).AddMinutes(-15)} -MaxEvents 20 |
  Select-Object TimeCreated,Id,ProviderName
```

复验要回答三件事：**释放了多少（前后差值）、有没有新错误事件、关键服务是否还 Running**。差值写实际值，不写预估。

## 四、小白保护 与 开发者进阶（边界写死）

**默认（小白路径）**：只跑扫描 + 只提 S0。不碰 `Program Files`、不碰用户文档、不碰模拟器镜像、不碰任何 `C:\Windows` 下的东西（除 S0 白名单）。任何一步拿不准就停下来把不确定性写进报告，让用户决定。

**进阶（懂 Win 的开发者，仍需锁 S3）**：

- 更细的占用线索：`Sysinternals du -v`、`WizTree`（读 MFT，快）、`RAMMap`（看 standby/映射文件）、`handle.exe`（谁占着文件）、`Process Explorer`（DLL 与句柄）。
- 缓存类可安全重建的目录，例如 `%LOCALAPPDATA%\NuGet\v3-cache`、`%LOCALAPPDATA%\npm-cache`、`%LOCALAPPDATA%\Yarn\Cache`、`%LOCALAPPDATA%\pip\cache`、`.gradle\caches`、`.m2\repository`（重下）、`node_modules`（`npm ci` 重建）。这些属 S1，逐项确认后单条执行。
- 大文件迁移：WSL2 的 `ext4.vhdx`、Docker Desktop 的 `docker-desktop-data.vhdx`、Hyper-V/VMware 镜像可迁移到其它卷（阶段二范围），迁移前先 `wsl --shutdown` 或关虚拟机。
- 组件存储：`dism /online /cleanup-image /analyzecomponentstore` 只读分析；`/StartComponentCleanup` 属 L2，必须走 `ops-change-safety` 与变更窗口，且不接受「顺手跑一下」。
- 页面文件/hiberfil：`powercfg /h off` 是 L1（关了休眠，`hiberfil.sys` 消失）；页面文件改盘是 L4。两者都要先给影响面。

**任何情况下都不提供**：`format`、`diskpart clean`、`vssadmin delete shadows`、`takeown /f C:\Windows /r`、`rd /s /q C:\Windows`、注册表批量删键、`del /s /q C:\*` 这类命令；也不引导用「清理大师」类工具代劳后回来问为什么系统坏了。S3 强锁区与三道闸门底线不可绕过。

## 五、输出与落盘

单文件 `disk_scan-<TAG>-<YYYY-MM-DD>.md`（`TAG` 用主机名或用户指定标签），九节固定顺序：

1. 结论（一句话：占了多少、大头在哪、能不能清、预计可释放区间）
2. 盘与权限基线（盘符、总量/剩余/百分比、文件系统、是否管理员）
3. 一级目录占用表（含深度口径与「下界」标注）
4. 大文件 Top 30
5. 时间分布（7/30/180/3650 天）
6. 占用与重解析点清单（含跳过的链接）
7. S0–S3 分级汇总（每级条数 + 合计大小）
8. 清理提案表（未执行；含影响与回滚）
9. 扫描盲区 + 下一步

清理执行后追加「执行与复验」段：逐项结果（成功/跳过/原因）、释放前后差值、复验命令输出、新错误事件。

命令与原始输出原样贴，只留结论删掉命令行视为不合格。单条输出超过 200 行时正文留判定行，全量另存 `reports\raw-<TAG>-<YYYY-MM-DD>\<序号>.txt`。

### 归档（可选）

需要交付 Word/PDF 时用 `tools\archive-host-info.ps1 -Source 'disk_scan-<TAG>-<YYYY-MM-DD>.md'`，源文件只读、SHA256 前后核对。

## 收尾

回答三个问题：**空间被谁占了（数字）**、**哪些能清、能清多少（S0/S1 清单）**、**哪些碰不得（S2/S3 与原因）**。清理只做到用户确认过的那一层，剩下的写成「下一轮可做」，并说明还差什么信息。

---
name: ops-win-fulldisk-clean
description: "Windows 全盘/多分区空间画像与清理的附属技能（主技能是 ops-win-sysdisk-clean）：扫描阶段 L0 只读，按固定磁盘（DriveType=3）逐卷统计容量余量、目录与大文件排行、时间分布与数据价值类别，带分盘深度/数量/耗时上限，跳过重解析点、权限缺失只记盲区；清理阶段沿用 S0–S3 四级分级与 S3 系统区锁死，非系统盘的仓库、镜像、媒体、数据库与归档报告默认不进一键清理。仅在用户显式点名或明确要求「全盘扫描 / 多盘清理 / 磁盘空间画像」时加载正文，常规对话不主动读取。"
---

# 全盘扫描与清理（Windows，多分区 / 全盘）

## 这是什么

回答三个问题：**这台机器每块盘的空间被谁占了**、**哪些盘上的东西碰不得**、**跨盘清理该怎么排先后**。

这是阶段二的附属技能，主技能是 `系统盘清理.skill`（`ops-win-sysdisk-clean`）。两者是主从关系，不是替代关系：

| 诉求 | 用哪个 |
|---|---|
| C 盘红了，只想快速找出可删项 | `系统盘清理.skill`（单盘、章节更细） |
| 想看清 D:/E:/F: 各盘分布、跨盘大目录/大文件、多卷统筹 | 本技能（全盘画像 + 跨盘清理规划） |
| 想迁移软件/虚拟机到别的盘、按盘做长期治理 | 本技能先出画像，再按 `变更护栏.skill` 走迁移变更单 |

**唯一交付物**是一份报告（`fulldisk_scan-<TAG>-<YYYY-MM-DD>.md`）+ 一张按盘分组的清理提案表。不存在「全盘一键清理」的路径，也没有默认盘符清单——盘符必须由扫描结果产生，不接受口头指定后直接删。

## 加载与执行约定

本技能按需加载：目录里只有 `SKILL.md`，启动时只登记 `name` / `description`，正文不读进上下文，只有被点名或明确要求全盘扫描时才读一次。

- 加载本技能 = **只授权扫描（L0）**，不授权删除，也不授权「先清一块盘试试」。删除必须在用户看过按盘分组的提案表并逐盘明确同意后执行。
- 扫描阶段严守只读：不删、不移动、不改属性、不改 ACL、不跑 `cleanmgr`、不跑 `dism /StartComponentCleanup`、不跑 `Optimize-Volume -ReTrim`（后两条是写操作，属 L2）。
- 清理阶段必须复述三道闸门：**核对校验 → 危险操作确认 → 人工最后授权**。跨盘场景再加一条：**每块盘单独授权**，C 盘的授权不覆盖 D 盘。
- 所有命令单行可复制、带盘符与上限；不含 `Remove-Item -Recurse` 通配、不含 `del /s /q`、不含 `format`、`diskpart clean`、`vssadmin delete shadows`。
- 权限不足（非管理员）照常扫描，读不到的区域写进「扫描盲区」，报错原文照贴；**不许用「未见异常」「空间充足」掩盖读不到**。
- 单卷扫不动就停那一卷（超时/报错），其它卷继续；报告里注明哪卷未覆盖、覆盖到第几层。`-Recurse` 无界遍历整块盘、不带 `-Depth` 的全盘 `Get-ChildItem`、`dir /s C:\` 都属于**伪只读**：看着不写盘，实际把磁盘 IO 打满、把会话拖死，本技能禁止。

## 一、全盘扫描（L0 只读）

### 0. 前置判定：先列卷，再谈扫

```powershell
# 固定磁盘（DriveType=3）：全盘扫描的对象
Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' |
  Select-Object DeviceID, VolumeName, FileSystem, @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}}, @{n='FreeGB';e={[math]::Round($_.FreeSpace/1GB,1)}}

# 可移动/网络盘：只登记，默认不扫
Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=2 OR DriveType=4' | Select-Object DeviceID, DriveType, VolumeName
```

- 只对 `DriveType=3`（本地固定盘）做深度扫描；`DriveType=2`（U 盘/移动硬盘）、`DriveType=4`（网络映射）默认**只登记容量，不遍历**——它们要么慢到卡死，要么根本不是本机资产。
- 用户点名要扫移动盘时，先提醒「外接盘可能中途掉线，扫到的结果不完整」，并把该卷标为「未覆盖/部分覆盖」。
- 不是管理员：`Get-CimInstance` 仍可读容量；但 `C:\Windows` 深层、`System Volume Information`、其它用户目录会大面积权限失败，照实记盲区。

### 1. 硬上限（防卡死的第一道保险）

扫描前把上限写进报告抬头，全程按上限执行，不因「快扫完了」而放宽：

| 上限 | 默认值 | 说明 |
|---|---|---|
| `MAX_DEPTH` | 3 | 一级目录占用统计的递归深度；`C:\Windows` 这类深目录不再往下钻 |
| `TOPN` | 30 | 每卷大目录/大文件排行条数 |
| `MAX_ITEMS_PER_VOL` | 50000 | 单卷统计条目上限，达到即停该卷 |
| `VOL_TIMEOUT_SEC` | 180 | 单卷耗时上限，超时停止该卷 |
| `TOTAL_TIMEOUT_SEC` | 600 | 全盘总耗时上限，达到后剩余卷标「未覆盖」 |

- 达到任一上限都要在报告里写清「本卷只覆盖了前 N 层 / 前 N 项」。**不许把截断说成「扫描完毕」**。
- 全盘扫描比单盘慢一个量级，别用 `-Recurse` 无界遍历整个盘；按卷、按深度分批，每卷单独计时。

### 2. 容量与使用率总表（先给结论，再给明细）

```powershell
Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | ForEach-Object {
  $used = $_.Size - $_.FreeSpace
  [pscustomobject]@{
    Drive    = $_.DeviceID
    Label    = $_.VolumeName
    TotalGB  = [math]::Round($_.Size/1GB,1)
    UsedGB   = [math]::Round($used/1GB,1)
    FreeGB   = [math]::Round($_.FreeSpace/1GB,1)
    FreePct  = if ($_.Size) { [math]::Round($_.FreeSpace/$_.Size*100,1) } else { $null }
  }
} | Sort-Object FreePct
```

- 余量 < 10% 或 < 20 GB 的卷在报告里标「紧张」；系统盘另标「系统盘」。
- 分区表里的「未分配空间」不是可清理空间，是布局问题；要动它属于分区分卷变更（L3），不在本技能内。

### 3. 每卷一级目录占用（`-Depth $MAX_DEPTH`）

```powershell
$vol='D:\'
Get-ChildItem $vol -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
  $s = (Get-ChildItem $_.FullName -Recurse -File -Force -Depth 3 -ErrorAction SilentlyContinue |
        Measure-Object -Property Length -Sum)
  [pscustomobject]@{ Path=$_.FullName; GB=[math]::Round($s.Sum/1GB,2); Files=$s.Count }
} | Sort-Object GB -Descending | Select-Object -First 30
```

- 系统盘扫这层时**排除 S3 区**（`Windows\WinSxS`、`Windows\System32`、`Windows\SysWOW64`、`Program Files\WindowsApps`、`System Volume Information`），否则又慢又只能得出一堆「不可动」的数字；这些区单独按 §二 的锁死口径说明即可。
- 非系统盘一级目录往往就是业务目录（`Projects`、`VMs`、`Media`、`Backup`）——**这类目录只统计、不判定**，定级交给 §二 的跨盘数据保护规则。

### 4. 全盘大文件排行（≥ 1 GB，Top 50）

```powershell
Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | ForEach-Object {
  Get-ChildItem ($_.DeviceID + '\') -Recurse -File -Force -ErrorAction SilentlyContinue |
    Where-Object Length -ge 1GB
} | Sort-Object Length -Descending | Select-Object -First 50 FullName,
    @{n='GB';e={[math]::Round($_.Length/1GB,2)}}, LastWriteTime
```

- 全盘大文件清单是最容易引发误删的一张表：`*.vhdx`/`*.vmdk`/`*.qcow2` 是虚拟机磁盘、`*.mp4`/`*.mov` 是素材、`*.bak`/`*.zip` 可能是唯一备份。表里**只出现路径与大小，不出现「建议删除」列**。
- 排序后按卷分组呈现，不要混成一个 50 行大表让人误以为都该删。

### 5. 时间分布（判断「闲置」而非「无用」）

按卷统计最近修改时间落在 7 天 / 30 天 / 180 天 / 1 年以上 的文件数与占用：

```powershell
$cut=(Get-Date).AddDays(-180)
Get-ChildItem 'E:\' -Recurse -File -Force -Depth 3 -ErrorAction SilentlyContinue |
  Group-Object { if ($_.LastWriteTime -ge $cut) {'180d内'} else {'180d以上'} } |
  ForEach-Object { [pscustomobject]@{ 区间=$_.Name; 文件数=$_.Count } }
```

- 「一年没改」不等于「可以删」：归档、素材母版、冷备都符合这个特征。时间分布只用于排序优先级，不构成删除理由。

### 6. 镜像与重复候选（跨盘去重的前提）

```powershell
# 虚拟化镜像清单（只读）
Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | ForEach-Object {
  Get-ChildItem ($_.DeviceID + '\') -Recurse -File -Force -ErrorAction SilentlyContinue -Include *.vhdx,*.vhd,*.vmdk,*.qcow2,*.vdi,*.ova
} | Select-Object FullName, @{n='GB';e={[math]::Round($_.Length/1GB,2)}}, LastWriteTime

# 同名大文件（>=100MB）跨盘撞名，可能是重复拷贝
... | Group-Object Name | Where-Object Count -gt 1
```

- 撞名 + 同大小只说明「可能是同一份」，**不是**删除依据。去重要先确认哪份是活的（虚拟机是否注册、仓库是否在用），再走 `变更护栏.skill` 的变更单流程（移动而非删除优先）。

### 7. 重解析点与符号链接（防重复计数与死循环）

```powershell
Get-ChildItem 'D:\' -Recurse -Directory -Force -Depth 3 -ErrorAction SilentlyContinue |
  Where-Object { $_.Attributes -match 'ReparsePoint' } |
  Select-Object FullName, LinkType, Target
```

- 遍历必须跳过重解析点，否则 `C:\Users\...\AppData\Local\Application Data` 这类循环链接会把统计量翻几倍，甚至递归到超时。
- 用 `mklink /J` 迁走的目录在两处都出现，占用会被重复计算；报告里注明「目录由联接指向 X，占用不重复计入」。

### 8. 扫描盲区表（必须非空检查）

| 卷 | 路径/范围 | 原因 | 影响 |
|---|---|---|---|
| C: | `System Volume Information` | 拒绝访问（需 SYSTEM/管理员） | 卷影占用未知，容量按已知推 |
| C: | `C:\Users\*\AppData` 深层 | 深度上限 3 | 实际占用可能高于统计 |
| E: | 全卷 | 180s 超时，覆盖到第 2 层 | 该卷结论仅覆盖前两层 |

- 报告里**每块盘都要有一行覆盖状态**（完整 / 部分 / 未覆盖），不允许整份报告只写「未见异常」。

### 9. 数据价值类别标注（只标注，不判定）

扫描时就地给每个大目录打一个类别，方便后面分级：

| 类别 | 识别特征（只读判断） | 默认处理 |
|---|---|---|
| 项目仓库 | 含 `.git` / `.svn` / `package.json` / `*.sln` / `Cargo.toml` | 不进清理候选 |
| 虚拟机/模拟器镜像 | `*.vhdx`/`*.vmdk`/`*.qcow2`/`MuMu`/`Nox`/`LDPlayer` 目录 | 不进清理候选（S2） |
| 媒体素材 | 大比例 `*.mp4`/`*.mov`/`*.psd`/`*.raw`/`*.wav` | 不进清理候选 |
| 数据库 | `*.mdf`/`*.ndf`/`*.ldf`/`*.ibd`/`*.sqlite`/`*.db` | 不进清理候选 |
| 归档报告 | `host_info-*`、`archive\`、`*_report*.docx/.pdf` | 不进清理候选 |
| 备份 | `Backup`/`*.bak`/`*.wim`/`系统映像` | 不进清理候选 |
| 云同步 | `OneDrive`/`Dropbox`/`坚果云` | 不进清理候选（删本地=删云端） |
| 缓存/临时 | `Temp`/`cache`/`*.tmp`/`Installer` 旧包 | 才可进候选 |

## 二、S0–S3 分级、系统区锁死与跨盘保护

分级标准与主技能 `系统盘清理.skill` **完全一致**，不因「全盘」而放宽；下面只写全盘场景需要额外强调的部分。

### 1. 四级删除影响（沿用主技能）

| 级别 | 含义 | 典型对象 | 处理 |
|---|---|---|---|
| **S0** | 低危：常规临时与回收站 | `%TEMP%`、`C:\Windows\Temp`、各卷 `$Recycle.Bin`、明确过期的安装包/日志 | 可进候选，逐项确认后删 |
| **S1** | 中危：配置、缓存、个人/工作数据 | 浏览器/IDE/包管理器缓存、构建中间产物、用户目录非临时文件 | 逐项核对，说明影响后确认 |
| **S2** | 高危：影响软件或运行时 | `Program Files`、模拟器/虚拟机镜像、开发环境核心、安装缓存 | 不进一键批量，须说明重装/回滚成本 |
| **S3** | 强锁：系统区 | `WinSxS`、`System32`、`SysWOW64`、`WindowsApps`、引导/EFI/BCD、驱动仓库、系统还原/卷影、注册表 hive | 默认拒绝清理 |

### 2. 系统区锁死（全盘同样适用，五条不变）

1. `C:\Windows\WinSxS`、`C:\Windows\System32`、`C:\Windows\SysWOW64`、`C:\Windows\servicing`、`C:\Windows\Winsxs` 及其 8.3 短名（`WINSXS~1` 之类）与 `\\?\C:\...` 形式，一律按 S3 处理。
2. 引导相关：EFI 系统分区、`C:\Boot`、`C:\bootmgr`、`BCD` 存储、`Recovery` 分区内的 `WinRE.wim`——任何删除、移动、重建都属 L3 以上，不在本技能内。
3. `C:\Program Files\WindowsApps` 归系统应用商店管理，S3 锁死；不要用 `takeown` + `Remove-Item` 绕过。
4. `System Volume Information`（每卷各有一份）是卷影/索引存储，S3；只能 `vssadmin list shadowstorage` 只读核账，删除卷影属 L3。
5. `C:\Windows` 下只放开三处：`Temp`、`SoftwareDistribution\Download`、`Logs\CBS` 里的旧 cab；其余子目录一律 S3。

> 非系统盘（D:/E:/...）上如果出现 `Windows`、`Program Files`、`Boot`、`Recovery` 同构目录（双系统、系统迁移残留、WIM 展开目录），**按同样的 S3 口径处理**——盘符不是豁免理由。

### 3. 跨盘业务与个人数据保护（本技能的重点）

非系统盘默认按**数据盘**对待：上面放的多是项目代码、虚拟机/模拟器镜像、媒体素材、数据库、历史归档报告。以下清单**默认不纳入任何清理候选**，只能「统计 + 提示占用」，不能出现在「建议清理」列：

| 保护对象 | 典型形态 | 为什么不能清 |
|---|---|---|
| 项目仓库/工作区 | 含 `.git`、`node_modules` 之外还有未提交改动；`*.sln`、`Cargo.toml`、`go.mod` | 删缓存事小，删工作区事大；`node_modules` 可重建但也可能离线不可装 |
| 虚拟机/模拟器镜像 | `*.vhdx`、`*.vmdk`、`*.qcow2`、`MuMu`/`Nox`/`LDPlayer` 安装与镜像目录 | 镜像里是整台机器的数据，删了不可恢复（见 `蓝屏定因.skill` 对 VMM 驱动的处置口径） |
| 媒体素材库 | `*.mp4`、`*.mov`、`*.psd`、`*.raw`、`*.wav`、工程文件 | 母版常是唯一副本 |
| 数据库文件 | `*.mdf`、`*.ndf`、`*.ldf`、`*.ibd`、`*.sqlite`、`*.db` | 直接删文件＝库损坏 |
| 巡检报告与归档 | `host_info-*`、`fulldisk_scan-*`、`archive\`、`*_report*.docx/.pdf` | 是证据链，删了等于毁证 |
| 备份 | `Backup`、`*.bak`、`*.wim`、系统映像、`FileHistory` | 唯一的回滚手段 |
| 云同步目录 | `OneDrive`、`Dropbox`、坚果云、`Synology Drive` | 本地删除会同步删除云端 |
| 加密容器/虚拟磁盘 | VeraCrypt 容器、BitLocker 挂载卷、`*.iso` | 删了打开不了 |

- 判定口诀：**只有能明确说出「这是缓存/临时/过期产物，且能从公开源重建」的，才进候选**；说不清的，一律按保护对象只统计。
- 盘符不在 `DriveType=3` 名单、卷标陌生、或用户没提过的盘，**默认只读**，不产生任何删除建议。
- 用户说「这块盘随便清」时，仍然要给分级表；授权范围只放宽到 S0/S1，S2/S3 不动。

### 4. 定级示例（跨盘场景）

| 对象 | 级别 | 理由 |
|---|---|---|
| `C:\Windows\WinSxS` | S3 | 组件存储，删了系统更新/修复即废 |
| `D:\VMs\win11-dev.vhdx` | S2 | 虚拟机磁盘，含整机数据 |
| `E:\Projects\shop\.git` | S1（保护） | 版本库，未推送即唯一副本 |
| `E:\Projects\shop\node_modules` | S1 | 可重建，但离线环境不可装 |
| `F:\Downloads\*.exe`（360 天未动） | S1 | 安装包可重下，但可能是内部工具 |
| `D:\Temp\*.tmp` | S0 | 明确临时产物 |
| `E:\Backup\2025-11\*.bak` | S2（保护） | 备份，不进候选 |

## 三、清理阶段（按盘分组、逐盘授权）

### 1. 提案表（每块盘一张）

| 盘符 | 路径 | 级别 | 预估释放 | 影响范围 | 回滚/恢复 | 验证命令 | 数据类别 |
|---|---|---|---|---|---|---|---|
| C: | `C:\Windows\Temp\*.tmp` | S0 | 3.2 GB | 临时文件，进程可能重建 | 无需回滚 | `Get-ChildItem C:\Windows\Temp` | 缓存 |
| D: | `D:\Downloads\old-installers\` | S1 | 8.1 GB | 安装包，可重下 | 重下 | 目录已空 | 安装包 |

- 表里**每行必须带盘符**，禁止出现无盘符的相对路径。
- 预估释放量与扫描结果一致，不许估个大数。

### 2. 三道闸门（原文照搬，不简化）

**核对校验 → 危险操作确认 → 人工最后授权**。

- 核对校验：逐行核对路径存在、大小、级别、是否在保护清单内、是否有进程占用。
- 危险操作确认：用户明确说出「确认清理 X 盘 Y 路径」，不接受「都行」「你看着办」。
- 人工最后授权：一行一条命令执行，执行前再贴一次完整路径与盘符。

### 3. 执行与跳过记录

```powershell
# 单条执行，不带通配递归；先枚举再逐项删，失败即记 skipped
Get-ChildItem 'D:\Temp' -File -Force -ErrorAction SilentlyContinue |
  Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | ForEach-Object {
    try { Remove-Item $_.FullName -Force -ErrorAction Stop; "deleted: $($_.FullName)" }
    catch { "skipped: $($_.FullName) - $($_.Exception.Message)" }
  }
```

- 占用中的文件（`The process cannot access the file`）跳过并计入 `skipped`，报告写「跳过 N 个，原因：被进程占用，进程名见 …」。
- 跨盘执行顺序：S0 全盘 → S1 单盘逐项。**不做「全盘 S1 批量」**。

### 4. 复验

```powershell
Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Select-Object DeviceID,
  @{n='FreeGB';e={[math]::Round($_.FreeSpace/1GB,1)}}
Get-Service | Where-Object Status -ne 'Running' | Select-Object Name, Status
Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=(Get-Date).AddMinutes(-30)} -MaxEvents 30 |
  Where-Object LevelDisplayName -in 'Error','Warning' | Select-Object TimeCreated, Id, ProviderName
```

- 前后余量对比要写进报告；服务与事件日志异常要给出判断（是否由本次清理引起）。
- 清理后抽验关键路径可读：项目仓库能 `git status`、虚拟机目录能列出、报告能打开。

## 四、小白保护与开发者进阶

### 1. 默认给新手什么

- 只给 **S0 清单**（各卷 `Temp`、回收站、明确过期的安装包），并逐条写「删了会怎样、能不能恢复」。
- 明确告知：**非系统盘的数据默认不动**；要动必须一块盘一块盘确认。
- 不提供可直接粘贴的递归删除命令；`Remove-Item -Recurse -Force` 不出现。
- 提示先做备份：重要盘先 `robocopy` 到外接盘或用系统映像，再谈清理。

### 2. 给懂 Windows 的开发者/运维（受控）

- 占用定位：`WizTree` / `TreeSize Free`（只读）、资源监视器「磁盘」页、`handle.exe -p <pid>`、`RAMMap`（看 standby/working set，不产生删除）。
- 目录统计：`Get-ChildItem -Recurse -File -Depth N | Measure-Object Length -Sum`；大批量用 `robocopy /L /NJH /NJS /NC /NS /BYTES /E` 只列不拷（`/L` 是只读列举）。
- 重解析点：`Get-ChildItem -Attributes ReparsePoint`、`fsutil reparsepoint query`。
- 卷影核账（只读）：`vssadmin list shadowstorage`、`vssadmin list shadows`。
- 组件存储核账（只读）：`dism /online /cleanup-image /analyzecomponentstore`；**`/StartComponentCleanup` 属 L2 写操作**，须走变更单。
- 虚拟化镜像：确认虚拟机是否已注册/能否重建，再谈压缩（`Optimize-VHD` 属 L3）。

### 3. 禁用清单（任何身份都不提供）

`format`、`diskpart clean`、`vssadmin delete shadows`、`Get-ChildItem C:\ -Recurse | Remove-Item`、`takeown /f /r` + 删除、`cipher /w`（覆写空闲区）、对 `System Volume Information`/`WinSxS`/`WindowsApps` 的任何写操作、对非系统盘根目录的通配删除。

## 五、落盘模板

文件名：`fulldisk_scan-<TAG>-<YYYY-MM-DD>.md`，`<TAG>` 用主机名或用户给的短标识。九节固定：

1. 结论（各盘余量一句话 + 最该先动的一处）
2. 卷容量总表（含紧张标记）
3. 分盘一级目录占用 Top N
4. 全盘大文件 Top 50（按盘分组）
5. 时间分布与闲置统计
6. 镜像/重复候选与重解析点
7. S0–S3 候选清单（按盘分组，含保护清单命中项）
8. 扫描盲区与覆盖状态（每盘一行）
9. 复验命令与留痕（清理后填）

归档：`python tools\md2docx.py --source <报告>.md --output <报告>.docx`，再用 Word COM 导 PDF（转换前后核对 SHA256）。注意 `tools\archive-host-info.ps1` 只认 `host_info-<TAG>-<DATE>` 命名，本技能的 `fulldisk_scan-*` 报告要用 `md2docx.py` 手动转，或在转换前显式改名并说明。

## 六、全盘场景的常见误判

- **「未分配空间」不是可清理空间**：那是分区布局，动它属于 L3 分区变更，与清理无关。
- **回收站每卷独立**：`D:\$Recycle.Bin` 与 `C:\$Recycle.Bin` 是两份，别只清 C 盘就宣布「回收站已清空」。
- **`System Volume Information` 每卷都有**：卷影/索引存储，S3；`vssadmin` 只可只读核账。
- **外接盘可能中途掉线**：扫到一半断开就标「部分覆盖」，别拿不完整数据下结论。
- **OneDrive 占位文件删本地＝删云端**：同步目录一律按保护对象处理。
- **`WinSxS` 看着几十 GB，实际可回收量远小于目测**：`analyzecomponentstore` 的「可回收」才是参考值，且清理属 L2。
- **镜像「同名同大小」不等于重复**：虚拟机快照链里每层都可能同名，删任一层都会毁整条链。
- **深度上限截断的统计不能当总数**：报告必须写明覆盖到第几层，必要时分卷补扫（仍受上限约束）。

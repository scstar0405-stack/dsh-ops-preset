---
name: ops-win-newpc-check
description: "Windows 新机/二手整机/刚重装系统后的 L0 体检与防坑：整机画像、硬盘健康与通电线索、电池损耗、系统激活、BitLocker 加密状态与恢复密钥风险。用于「新电脑验机 / 二手值不值 / 刚重装完看看 / 硬盘是不是翻新 / 电池健康」；先给大白话结论再附参数与盲区。"
---

# 新机验机：硬件画像、健康线索与加密防坑

## 何时用

- 「刚买的电脑，帮我看看有没有问题」「二手整机值不值」
- 「刚重装完系统，看下驱动/激活/健康」
- 「硬盘通电多久了」「电池损耗多少」
- 「这机器是不是翻新的」「是不是展示机」
- 「BitLocker 是什么，会不会把我数据锁了」

## 加载与执行约定

- **验机阶段纯 L0 只读**：读 WMI/CIM、读 SMART 可靠性计数、读电池报告、读激活状态，不装软件、不改设置、不分区、不动固件。
- **按需加载**：本技能不预读正文，用户没提验机/健康时不主动加载；触发词见上方「何时用」。
- **先给三态结论**：✅ 符合预期 / ⚠️ 有要留心的地方 / ❌ 明确异常。第一句必须是人话（「这台是锐龙 7 + 32G + 1T 固态，硬盘通电 11 小时，电池几乎没损耗，激活正常」），参数与命令放后面。
- **读不到就写盲区**：WMI 字段缺失、需要管理员才能读的计数器、厂商私有接口，一律写「盲区：……」并说明原因，不许用标称值代替实测值。
- **不做代查**：序列号是否过保、是否官方翻新，只能给查询方法（官网保修页、`Get-CimInstance Win32_ComputerSystemProduct` 的 UUID 与 SN），不臆断。
- **后续若动设置/驱动/分区**：按第三节定级并走 `核对校验 → 危险操作确认 → 人工最后授权`。
- 所有命令带超时或数量上限：`Get-CimInstance` 单类查询、Top N 截断；不跑 `Get-ComputerInfo` 全量（慢且含大量无关字段）。

## 一、L0 核验链

### 1. 整机与核心硬件画像

```powershell
# 整机与主板、BIOS
Get-CimInstance Win32_ComputerSystem |
  Select-Object Manufacturer, Model, SystemFamily, TotalPhysicalMemory, NumberOfProcessors
Get-CimInstance Win32_BaseBoard | Select-Object Manufacturer, Product, SerialNumber, Version
Get-CimInstance Win32_BIOS | Select-Object Manufacturer, SMBIOSBIOSVersion, ReleaseDate, SerialNumber
Get-CimInstance Win32_ComputerSystemProduct | Select-Object Name, Vendor, Version, IdentifyingNumber, UUID

# CPU
Get-CimInstance Win32_Processor |
  Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed, L3CacheSize, SocketDesignation

# 内存（看条数与单条容量/频率，判断是否「加装/替换」）
Get-CimInstance Win32_PhysicalMemory |
  Select-Object DeviceLocator, BankLabel, Manufacturer, PartNumber, Capacity, Speed, ConfiguredClockSpeed, SerialNumber

# 显卡
Get-CimInstance Win32_VideoController |
  Select-Object Name, DriverVersion, DriverDate, VideoProcessor, AdapterRAM, CurrentHorizontalResolution, CurrentVerticalResolution

# 操作系统与激活
Get-CimInstance Win32_OperatingSystem |
  Select-Object Caption, Version, BuildNumber, OSArchitecture, InstallDate, LastBootUpTime
Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f'" |
  Select-Object Name, Description, LicenseStatus, GracePeriodRemaining
```

判读要点：

- `LicenseStatus`：`1` = 已授权（激活）；`0` = 未授权；`2`/`5` 等为宽限期/通知态。`GracePeriodRemaining` 单位为分钟，剩 0 且状态非 1 说明没激活。
- `InstallDate` 与「新机」说法冲突时，先问清楚是不是重装过；不要直接判「翻新」。
- `SerialNumber` 出现 `To be filled by O.E.M.`、`Default string`、全 `0`/`F`：主板厂商没写，属盲区，不影响判断。
- `AdapterRAM` 是 32 位字段，超过 4 GB 会显示错误值，**不能拿来判显卡容量**（见误判表）。
- `ConfiguredClockSpeed` 低于 `Speed` 属正常（未开 XMP/降频省电），不等于「内存有问题」。

### 2. 存储与电池状态

```powershell
# 卷与剩余空间
Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' |
  Select-Object DeviceID, VolumeName, FileSystem, @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}},
                @{n='FreeGB';e={[math]::Round($_.FreeSpace/1GB,1)}},
                @{n='Free%';e={ if ($_.Size) { [math]::Round($_.FreeSpace/$_.Size*100,1) } }}
Get-Volume | Select-Object DriveLetter, FileSystemLabel, FileSystem, HealthStatus, OperationalStatus

# 物理盘（介质类型 + 健康）
Get-PhysicalDisk | Select-Object DeviceId, FriendlyName, MediaType, BusType, HealthStatus,
                                  OperationalStatus, @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}}
Get-Disk | Select-Object Number, FriendlyName, PartitionStyle, BusType, HealthStatus, IsBoot, IsSystem

# SMART 可靠性（NVMe 常见，可能需管理员；读不到就记盲区）
Get-PhysicalDisk | ForEach-Object {
  $d = $_
  try {
    $r = Get-StorageReliabilityCounter -PhysicalDisk $d -ErrorAction Stop
    [pscustomobject]@{ Disk=$d.FriendlyName; Media=$d.MediaType
      PowerOnHours=$r.PowerOnHours; Wear=$r.Wear; Temperature=$r.Temperature
      ReadErrors=$r.ReadErrorsTotal; WriteErrors=$r.WriteErrorsTotal }
  } catch {
    [pscustomobject]@{ Disk=$d.FriendlyName; Media=$d.MediaType; PowerOnHours='（读不到）'
      Wear='（读不到）'; Temperature='（读不到）'; ReadErrors='盲区'; WriteErrors='盲区' }
  }
} | Format-Table -AutoSize
```

电池（笔记本）：

```powershell
# 生成 HTML 报告到当前目录（属 L0：只写一份报告文件，不改系统）
$out = Join-Path (Get-Location) "battery-report-$env:COMPUTERNAME.html"
powercfg /batteryreport /output $out 2>&1
# 从报告里提取设计容量/满充容量/循环次数（正则解析，只读 HTML）
if (Test-Path $out) {
  $h = Get-Content $out -Raw -Encoding UTF8
  [pscustomobject]@{
    DesignCapacity = ([regex]::Match($h,'DESIGN CAPACITY</span></td><td[^>]*>([^<]+)')).Groups[1].Value
    FullCharge     = ([regex]::Match($h,'FULL CHARGE CAPACITY</span></td><td[^>]*>([^<]+)')).Groups[1].Value
    CycleCount     = ([regex]::Match($h,'CYCLE COUNT</span></td><td[^>]*>([^<]+)')).Groups[1].Value
    ReportPath     = $out
  }
}
```

判读要点：

- 损耗率 = 1 − 满充容量 / 设计容量。低于 10% 属正常；20%–30% 说明用得多；超过 40% 要给「续航会明显变短」的预期。
- `PowerOnHours`（通电小时）是二手验机的核心：几百小时内算「近乎新」，上万小时要按二手价谈。台式机机械硬盘读不到属正常。
- 二手猫腻三条：通电时长与出厂日期明显不符、`InstallDate` 早于用户说的购机时间、电池循环数很高但外壳全新。
- 屏幕坏点、键盘全键、接口、摄像头、指纹属人工检查，命令测不了——写进「需要你手动确认」清单，不给假结论。

### 3. 安全与加密防坑（BitLocker 是重点）

```powershell
# BitLocker 卷状态（非管理员可能报错，用 manage-bde 兜底再看）
try {
  Get-BitLockerVolume -ErrorAction Stop |
    Select-Object MountPoint, VolumeStatus, ProtectionStatus, EncryptionPercentage,
                  EncryptionMethod, AutoUnlockEnabled
} catch {
  "Get-BitLockerVolume 失败（可能非管理员）：$($_.Exception.Message)"
  manage-bde -status 2>&1 | Select-Object -First 40
}

# 保护器类型（判断恢复密钥在哪：TPM / 数字密码 / 恢复密码 / 账户托管）
try {
  Get-BitLockerVolume | ForEach-Object {
    $v = $_
    $v.KeyProtector | ForEach-Object {
      $rpPresent = -not [string]::IsNullOrWhiteSpace($_.RecoveryPassword)
      [pscustomobject]@{ Volume=$v.MountPoint; Type=$_.KeyProtectorType; Id=$_.KeyProtectorId
        RecoveryPasswordPresent=$rpPresent
        RecoveryPasswordLength=$(if ($rpPresent) { ([string]$_.RecoveryPassword).Length } else { 0 }) }
    }
  } | Format-Table -AutoSize
} catch { "保护器读取失败：$($_.Exception.Message)" }
```

必须用大白话讲清的三件事：

1. **它是什么**：把整个硬盘加密，开机或换环境时要求「解锁」。家用机常见形态是「设备加密」——登录 Microsoft 账户后自动开启，用户往往不知道。
2. **为什么恢复密钥是命根子**：换主板/硬盘、清 TPM、升级 BIOS、系统修复失败进恢复环境，都会索要 **48 位恢复密钥**。密钥丢了，数据就真的打不开，重装也救不回来。
3. **密钥在哪找**：Microsoft 账户的设备页（`https://account.microsoft.com/devices/recoverykey`）、公司 AD/Entra（单位电脑）、用户自己打印或存的文件；本脚本只读 `RecoveryPassword` 保护器的「是否存在 / 长度」，绝不回显恢复密码原文。

结论卡写法：

- 未加密 → 「没有加密，暂时不用担心锁死；但如果这是笔记本且经常带出门，可以考虑开启（属 L2，需先确认密钥能备份成功）」。
- 已加密 + 密钥在账户里可查 → 「已加密，密钥托管在你登录的 Microsoft 账户，建议现在就去设备页确认能看到再动硬件」。
- 已加密 + 只有 TPM 保护器、账户里查不到 → 「⚠️ 高风险：密钥没托管，换硬件或清 TPM 会锁死。第一件事是把恢复密钥抄下来/打印出来，再考虑任何硬件或固件改动」。

其他安全项（只读）：

```powershell
Get-MpComputerStatus | Select-Object AntivirusEnabled, RealTimeProtectionEnabled,
                                      AntivirusSignatureVersion, AntivirusSignatureAge
try { "SecureBoot: " + (Confirm-SecureBootUEFI) } catch { "SecureBoot 查询失败（可能是 Legacy 启动）：$($_.Exception.Message)" }
Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard -ErrorAction SilentlyContinue |
  Select-Object VirtualizationBasedSecurityStatus, SecurityServicesRunning
Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 5 HotFixID, InstalledOn
Get-Service wuauserv, WinDefend, BITS -ErrorAction SilentlyContinue | Select-Object Name, Status, StartType
Get-ComputerRestorePoint -ErrorAction SilentlyContinue | Select-Object -Last 3 CreationTime, Description
```

- `AntivirusSignatureAge` 超过 7 天提示「病毒库很久没更新」；`RealTimeProtectionEnabled=False` 要问是不是装了第三方杀软。
- 系统还原点为空不是故障：很多 OEM 机器默认关闭，属「提醒项」不是「异常项」。
- 驱动过期只看日期不自动更新：`Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.DriverDate -and $_.DriverDate -lt (Get-Date).AddYears(-3) } | Select-Object DeviceName, DriverVersion, DriverDate`（Top 10，仅提示）。

## 二、防坑清单（按场景）

### 买新机

- 先用 `InstallDate` + 通电时长 + 电池循环数三件套确认「确实是新的」，再谈其他。
- 查 OEM 预装清单（只读）：`Get-AppxPackage | Where-Object { $_.Publisher -notlike '*Microsoft*' } | Select-Object Name, Publisher | Select-Object -First 40`——预装多不代表有问题，但要知道都有什么。
- 激活状态：品牌机多为数字许可证绑定主板，重装同版本自动激活；`LicenseStatus=1` 即正常。
- 别急着装「一键检测/跑分大师」，这类工具本身常带推广（呼应 `流氓清道夫.skill`）。

### 买二手整机

- 通电时长、电池循环、`InstallDate`、SN/UUID 是否被改（全 0 或全 F 需警惕）。
- 屏幕坏点、全键、接口、摄像头、指纹、Wi-Fi/蓝牙、扬声器、风扇异响——人工清单，逐项打勾。
- 硬盘 `HealthStatus` 非 `Healthy`、`ReadErrorsTotal` 明显大于 0、SMART 有 `PredictFailure`，直接劝退或大幅压价。
- 是否官方翻新/在保：给查询方法（品牌官网「保修查询」），不代查、不臆断。

### 刚重装系统

- **重装前最重要的一条**：确认原系统是否 BitLocker 加密，以及恢复密钥是否在手。加密状态下直接重装/清盘，等于把数据永久锁死。
- 分区表与启动模式：`Get-Disk | Select PartitionStyle` + `Confirm-SecureBootUEFI`，GPT+UEFI 是现代标配；MBR/Legacy 需说明限制。
- 驱动来源走厂商官网，不用第三方驱动包（同样是推广高发区）。

## 三、后续调整的分级（验机阶段不执行）

| 级别 | 动作 | 说明 |
|---|---|---|
| **L1 可逆** | 改显示缩放、电源计划、关闭自启、删除临时文件 | 随时可改回 |
| **L2 需确认** | 装官方驱动、开/关设备加密、调整虚拟内存、注册 Microsoft 账户以托管密钥 | 影响使用方式，需说明后果 |
| **L3 高风险** | 分区调整（`Resize-Partition`）、`diskpart` 相关、`bcdedit` 改启动项、BIOS 升级 | 断电/误操作可致不可启动，必须先备份与接电源 |
| **L4 锁死** | `clean` 全盘、关闭 Secure Boot/TPM、BitLocker 解密前未备份、`takeown` 强改系统分区 | 数据不可逆，必须人工最后授权并写清「无法回滚」 |

写入动作一律走三道闸门（`核对校验 → 危险操作确认 → 人工最后授权`）：先列清对象与回滚，再讲清后果，最后等用户明确说「执行」。

## 四、误判表

| 现象 | 真相 |
|---|---|
| `AdapterRAM` 显示 4095 MB | WMI 32 位字段溢出，不代表显卡只有 4 GB |
| `TotalPhysicalMemory` 小于标称（如 32G 显示 31.2G） | 集显共享 + 硬件保留，正常 |
| SSD 读不到 `PowerOnHours` | 驱动/SATA 桥不暴露 SMART，需厂商工具，属盲区 |
| `Get-BitLockerVolume` 报错 | 非管理员或服务未起，不代表没加密；换 `manage-bde -status` |
| OEM 恢复分区占几十 GB | 厂商出厂设置，删了会影响一键恢复 |
| `LastBootUpTime` 比实际开机早 | 快速启动/休眠续接，不是时钟错 |
| CPU 频率显示 2.4 GHz 而标称睿频 4.5 GHz | 显示的是基频，睿频需负载才出现 |
| 电池设计容量逐年漂移 | 固件重新校准，损耗率以满充/设计比值为准 |
| 系统还原点为 0 | OEM 常用默认，属提醒非故障 |
| `HealthStatus` 显示 `Unknown` | 虚拟盘/RAID/驱动不支持，属盲区 |

## 五、落盘：`newpc_check-<主机名>-<YYYY-MM-DD>.md`

写到 `reports\newpc_check-<TAG>-<YYYY-MM-DD>.md`，九节固定：

1. 三态结论（✅/⚠️/❌ + 一句话）
2. 整机画像（厂商/型号/SN/UUID/BIOS 版本与日期）
3. CPU / 内存 / 显卡（含条数与频率）
4. 存储（卷容量与剩余、物理盘介质与健康、通电时长、SMART 计数）
5. 电池（设计/满充/损耗率/循环数，或「台式机不适用」）
6. 激活与安全（LicenseStatus、Secure Boot、Defender、更新、还原点）
7. BitLocker 与恢复密钥（状态 + 密钥位置 + 大白话提醒原文）
8. 盲区与人工待确认清单（坏点/键盘/接口/风扇等）
9. 原始输出摘要（命令 + 关键行 + 时间）

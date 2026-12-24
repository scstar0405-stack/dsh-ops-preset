<#
.SYNOPSIS
  Windows 只读「进程溯源 / 服务溯源 / 计划任务追源」采集器（L1-L5 / S1-S5 / T1-T5 预聚合）。

.DESCRIPTION
  默认只读（L0）：不结束进程、不改服务启动类型、不删除注册表/计划任务，也绝不禁用/删除/修改计划任务。
  所有路径先去重再做 Authenticode 验签并缓存；系统基石折叠，第三方/可疑项保留证据链。
  计划任务全量枚举（含 Microsoft 路径与已禁用任务），通过 XML 还原触发器、动作与套壳参数，
  按 T1-T5 分级（T4/T5 逐项给出触发人话、静默参数、当前激活关联与关闭指引）。
  输出为 Markdown（默认）或 JSON；指定 -Output / -RawOut 时只写诊断报告文件，且不自动清理任何系统对象。

.PARAMETER Mode
  All / Process / Service / Task。默认 All。

.PARAMETER Format
  Markdown / Json。默认 Markdown。

.PARAMETER Output
  可选：把同样的报告写入此路径（UTF-8 无 BOM）。

.PARAMETER RawOut
  可选：额外写一份全量原始 JSON（包含被折叠的 L1/L2 与 S1-S3 明细）。

.PARAMETER SkipScheduledTasks
  故障定位用：跳过计划任务扫描（会在盲区中注明）。

.PARAMETER SkipNetwork
  故障定位用：跳过端口映射（会在盲区中注明）。

.PARAMETER Quiet
  与 -Output 一起使用时，只写文件、不把整份报告回显到标准输出（仍会在 stderr 给出写入路径）。
#>
[CmdletBinding()]
param(
    [ValidateSet('All', 'Process', 'Service', 'Task')]
    [string]$Mode = 'All',
    [ValidateSet('Markdown', 'Json')]
    [string]$Format = 'Markdown',
    [string]$Output,
    [string]$RawOut,
    [switch]$SkipScheduledTasks,
    [switch]$SkipNetwork,
    [switch]$Quiet,
    [int]$OrphanFileWindowSec = 600
)

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)

$script:ToolVersion = '1.1.0'
$script:StartWallClock = Get-Date
$script:SwTotal = [System.Diagnostics.Stopwatch]::StartNew()
$script:Timings = [ordered]@{}
$script:BlindSpots = New-Object System.Collections.Generic.List[string]
$script:BlindSpotSet = @{}
$script:HelperPath = Join-Path $PSScriptRoot 'win-provenance-helper.cs'
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Add-BlindSpot {
    param([string]$Message)
    if ([string]::IsNullOrWhiteSpace($Message)) { return }
    if (-not $script:BlindSpotSet.ContainsKey($Message)) {
        $script:BlindSpotSet[$Message] = $true
        $script:BlindSpots.Add($Message)
    }
}

function Format-IsoUtc {
    param($Value)
    if ($null -eq $Value) { return '' }
    try {
        if ($Value -is [datetime]) {
            if ($Value.Kind -eq [System.DateTimeKind]::Unspecified) {
                return ([datetime]::SpecifyKind($Value, [System.DateTimeKind]::Utc)).ToString('o')
            }
            return $Value.ToUniversalTime().ToString('o')
        }
        if ($Value -is [DateTimeOffset]) { return $Value.UtcDateTime.ToString('o') }
        return ([datetime]$Value).ToUniversalTime().ToString('o')
    }
    catch { return [string]$Value }
}

# 统一脱敏：覆盖常见口令、Token、密钥、Authorization/Cookie 及命令行凭据形态。
# 这是保守的凭据模式清洗，不替代用户对输出内容的复核。
function Protect-SensitiveText {
    param([AllowNull()][string]$Value)
    if ([string]::IsNullOrEmpty($Value)) { return $Value }
    $s = $Value

    # 快速路径：无敏感关键词/形态时不做后续替换。
    if ($s -notmatch '(?i)(?:pass|pwd|secret|token|api[_-]?key|apikey|access[_-]?key|private[_-]?key|bearer|basic|://|-----BEGIN|gh[pousr]_|github_pat_|AKIA|ASIA|eyJ|securestring|authorization|cookie|credential|connection[_-]?string|\bpat\b)') {
        return $s
    }

    $keys = 'passwords?|passwd|pwd|passcodes?|secrets?|tokens?|api[_-]?keys?|apikeys?|access[_-]?keys?|secret[_-]?keys?|private[_-]?keys?|client[_-]?secrets?|subscription[_-]?keys?|credentials?|pat|authorization|proxy-authorization|cookies?|set-cookie|connection[_-]?string|access[_-]?tokens?|refresh[_-]?tokens?|auth[_-]?tokens?|id[_-]?tokens?|sas[_-]?tokens?|session[_-]?tokens?|personal[_-]?access[_-]?tokens?'

    $s = [regex]::Replace($s, '(?is)-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----.*?-----END [A-Z0-9 ]*PRIVATE KEY-----', '<redacted-private-key>')
    $s = [regex]::Replace($s, '(?i)(\b[a-z][a-z0-9+.-]*://)[^/\s:@\x22\x27]+:[^/\s@\x22\x27]+@', '${1}<redacted>@')
    $s = [regex]::Replace($s, '(?i)\b(Bearer|Basic)\s+[A-Za-z0-9._~+/=-]{8,}', '${1} <redacted>')
    $s = [regex]::Replace($s, '(?i)\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|(?:AKIA|ASIA)[A-Z0-9]{16})\b', '<redacted>')
    $s = [regex]::Replace($s, '(?i)\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b', '<redacted>')
    $s = [regex]::Replace($s, '(?im)(\b(?:Authorization|Proxy-Authorization|Cookie|Set-Cookie)\s*[:=]\s*)[^\r\n]+', '${1}<redacted>')

    $quoted = '(?i)(\b(?:' + $keys + ')\b["\x27]?\s*[:=]\s*)(\\?["\x27])((?:\\.|(?!\2)[^\\\r\n])*)\2'
    $s = [regex]::Replace($s, $quoted, '${1}${2}<redacted>${2}')
    $bare = '(?i)(\b(?:' + $keys + ')\b["\x27]?\s*[:=]\s*)(?!(?:["\x27]|\\["\x27]))([^"\x27\s,;&}]+)'
    $s = [regex]::Replace($s, $bare, '${1}<redacted>')
    $cliQuoted = '(?i)((?:^|\s)[-/](?:' + $keys + ')\b\s*[:=]?\s*)(\\?["\x27])((?:\\.|(?!\2)[^\\\r\n])*)\2'
    $s = [regex]::Replace($s, $cliQuoted, '${1}${2}<redacted>${2}')
    $cliBare = '(?i)((?:^|\s)[-/](?:' + $keys + ')\b\s*[:=]?\s*)(?!(?:["\x27]|\\["\x27]))([^"\x27\s,;&}]+)'
    $s = [regex]::Replace($s, $cliBare, '${1}<redacted>')
    $xml = '(?is)(<(?=[^>]*(?:' + $keys + '))[A-Za-z0-9_.:-]+[^>]*>).*?(</[A-Za-z0-9_.:-]+>)'
    $s = [regex]::Replace($s, $xml, '${1}<redacted>${2}')
    $secure = '(?i)(ConvertTo-SecureString\s+(?:-String\s+)?)(\\?["\x27])((?:\\.|(?!\2)[^\\\r\n])*)\2'
    $s = [regex]::Replace($s, $secure, '${1}${2}<redacted>${2}')
    return $s
}

function Test-SensitivePropertyName {
    param([AllowNull()][string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return $false }
    $probe = $Name + '=x'
    return ((Protect-SensitiveText $probe) -ne $probe)
}

function Protect-ReportStrings {
    param($InputObject)
    if ($null -eq $InputObject) { return $null }
    if ($InputObject -is [string]) { return (Protect-SensitiveText $InputObject) }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $d = [ordered]@{}
        foreach ($k in @($InputObject.Keys)) {
            if (Test-SensitivePropertyName ([string]$k)) { $d[$k] = '<redacted>' }
            else { $d[$k] = Protect-ReportStrings $InputObject[$k] }
        }
        return $d
    }
    if ($InputObject -is [System.Collections.IEnumerable]) {
        $a = New-Object 'System.Collections.Generic.List[object]'
        foreach ($v in $InputObject) { $a.Add((Protect-ReportStrings $v)) | Out-Null }
        return ,([object[]]$a.ToArray())
    }
    if ($InputObject -is [System.Management.Automation.PSCustomObject]) {
        $d = [ordered]@{}
        foreach ($p in $InputObject.PSObject.Properties) {
            if (Test-SensitivePropertyName ([string]$p.Name)) { $d[$p.Name] = '<redacted>' }
            else { $d[$p.Name] = Protect-ReportStrings $p.Value }
        }
        return [pscustomobject]$d
    }
    return $InputObject
}

function Get-CleanText {
    param([string]$Value)
    if ($null -eq $Value) { return '' }
    return (Protect-SensitiveText ((($Value -replace "[\r\n\t]+", ' ') -replace '\s{2,}', ' ').Trim()))
}

function Truncate-Text {
    param([string]$Value, [int]$Max = 240)
    $s = Get-CleanText $Value
    if ($s.Length -le $Max) { return $s }
    return $s.Substring(0, $Max) + '…'
}

function Normalize-WinPath {
    param([AllowNull()][string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    $s = $Path.Trim()
    if ($s.Length -ge 2 -and $s.StartsWith('"') -and $s.EndsWith('"')) {
        $s = $s.Substring(1, $s.Length - 2).Trim()
    }
    $s = [Environment]::ExpandEnvironmentVariables($s)
    $sysRoot = $env:SystemRoot.TrimEnd('\')
    $s = $s -replace '(?i)^\\SystemRoot\\', ($sysRoot + '\')
    if ($s.StartsWith('\??\')) { $s = $s.Substring(4) }
    if ($s -notmatch '(?i)^[A-Z]:\\' -and $s -notmatch '^\\\\') {
        $rel = $s.TrimStart('\')
        if ($rel.Length -gt 0) {
            $candSys = $null
            if ($rel -match '(?i)^System32\\') { $candSys = Join-Path $sysRoot $rel }
            else { $candSys = Join-Path (Join-Path $sysRoot 'System32') $rel }
            $candRoot = Join-Path $sysRoot $rel
            if (Test-Path -LiteralPath $candSys -PathType Leaf) { $s = $candSys }
            elseif (Test-Path -LiteralPath $candRoot -PathType Leaf) { $s = $candRoot }
        }
    }
    if ($s -match '(?i)^[A-Z]:\\' -or $s -match '^\\\\') {
        try { $s = [IO.Path]::GetFullPath($s) } catch { }
    }
    return $s
}

function Get-CommandExecutablePath {
    param([string]$CommandLine)
    if ([string]::IsNullOrWhiteSpace($CommandLine)) { return $null }
    $s = [Environment]::ExpandEnvironmentVariables($CommandLine.Trim())
    if ($s.StartsWith('"')) {
        $end = $s.IndexOf('"', 1)
        if ($end -gt 1) { return Normalize-WinPath ($s.Substring(1, $end - 1)) }
    }
    $clean = $s -replace '^\\\?\?\\', ''
    if ($clean -match '(?i)^(.+?\.(?:exe|sys|dll|com|bat|cmd))(?=\s|$|,)') {
        return Normalize-WinPath ($Matches[1].Trim('"'))
    }
    $token = ($clean -split '\s+', 2)[0].Trim('"')
    return Normalize-WinPath $token
}

function Get-SignerOrg {
    param([string]$Subject)
    if ([string]::IsNullOrWhiteSpace($Subject)) { return '' }
    if ($Subject -match '(?i)(?:^|,\s*)O=([^,]+)') { return $Matches[1].Trim() }
    if ($Subject -match '(?i)(?:^|,\s*)CN=([^,]+)') { return $Matches[1].Trim() }
    return $Subject.Trim()
}

function Get-SignatureStatusFromHex {
    param([string]$Hex)
    switch ($Hex) {
        '00000000' { return 'Valid' }
        '80091007' { return 'HashMismatch' }
        '800B0100' { return 'NotSigned' }
        '800B0109' { return 'NotTrusted' }
        '800B010A' { return 'NotTrusted' }
        '800B010C' { return 'NotTrusted' }
        '800B0101' { return 'NotTrusted' }
        '800B0110' { return 'InvalidUsage' }
        '80092003' { return 'Unreadable' }
        '80070002' { return 'FileMissing' }
        default { return ('Invalid(' + $Hex + ')') }
    }
}

function Test-MicrosoftSignature {
    param($Signature)
    if ($null -eq $Signature) { return $false }
    if ($Signature.status -eq 'CatalogUnverified') { return [bool]($Signature.signerOrg -match '(?i)Microsoft') }
    if ($Signature.status -ne 'Valid') { return $false }
    return [bool]($Signature.signerOrg -match '(?i)Microsoft')
}

function Get-ProcessStartTimeUtc {
    param($WmiProcess, $DotNetProcess)
    if ($null -ne $WmiProcess -and $null -ne $WmiProcess.CreationDate) {
        return Format-IsoUtc $WmiProcess.CreationDate
    }
    if ($null -ne $DotNetProcess) {
        try { return Format-IsoUtc $DotNetProcess.StartTime } catch { }
    }
    return ''
}

$script:SecurityRegex = '(?i)(WinDefend|MsMpEng|NisSrv|SecurityHealth|SgrmBroker|WdNisSvc|smartscreen|Defender|Kaspersky|avp\.exe|ESET|ekrn|egui|Avast|AVG|Bitdefender|bdagent|vsserv|Norton|Symantec|McAfee|Trend Micro|Sophos|CrowdStrike|CSFalcon|SentinelOne|SentinelAgent|Malwarebytes|mbam|Qihoo|360安全|360安全卫士|Huorong|火绒|杀毒|反病毒|安全防护|security product|antivirus)'
$script:HardwareRegex = '(?i)(NVIDIA|NVDisplay|nvvsvc|AMD|Radeon|Adrenalin|Intel|Realtek|Rtk|Synaptics|ELAN|Alps|Logitech|LGHUB|Razer|Corsair|iCUE|Armoury|ASUS|ASUSTeK|Lenovo|Dell|Hewlett-Packard|HP Inc|Samsung|Wacom|Dolby|Waves|Nahimic|SteelSeries|Broadcom|Qualcomm|MediaTek|Killer|Rivet|Creative|Focusrite|Universal Audio|Brother|Canon|Epson|Xerox|Ricoh|Kyocera|Seagate|Western Digital|MSI|Micro-Star|GIGABYTE|ASRock|EVGA|Thermaltake|NZXT|Kingston|Crucial|SanDisk|Synology|QNAP|Huawei|Xiaomi|Honor|HyperX|AudioEndpointBuilder|Audiosrv|BthAvctpSvc|bthserv|Bluetooth|触摸板|触控板|显卡|音频|声卡|网卡|chipset|firmware|固件)'
$script:KnownVendorRegex = '(?i)(Microsoft|Google|Tencent|腾讯|ByteDance|字节跳动|Alibaba|阿里巴巴|Baidu|百度|NVIDIA|AMD|Advanced Micro Devices|Intel|Apple|Adobe|JetBrains|Valve|Electronic Arts|Ubisoft|Epic Games|Discord|Slack|Zoom|Dropbox|Mozilla|Opera|Brave Software|GitHub|Docker|Oracle|SAP|IBM|Cisco|VMware|Broadcom|Dell|Hewlett-Packard|HP Inc|Lenovo|ASUSTeK|ASUS|Realtek|Synaptics|Logitech|Razer|Corsair|Kaspersky|ESET|Avast|AVG|Bitdefender|Norton|Symantec|McAfee|Trend Micro|Sophos|Malwarebytes|Qihoo|360|Huorong|火绒|Kingsoft|金山|WPS|WeChat|微信|Sogou|搜狗|Xunlei|迅雷|NetEase|网易|Xiaomi|小米|Huawei|华为|Samsung|三星|MSI|Micro-Star|GIGABYTE|技嘉|ASRock|华擎|PostgreSQL|MySQL|MariaDB|MongoDB|Redis|Elastic|Wireshark|Blender|OBS|TeamViewer|AnyDesk|Citrix|Autodesk|MathWorks|Unity Technologies|Blizzard|Riot Games|Rockstar|Notion|Bitwarden|CCleaner|Piriform|IObit|AOMEI|EaseUS|MiniTool|Acronis|Paragon|Syncthing|Nextcloud|Clash Verge|Clash Verge Rev|BattlEye|Easy Anti-Cheat|AntiCheatExpert|PerfectWorld|完美世界|KRAFTON|Zakynthos|Douyin|抖音|MuMu|TP-LINK)'
$script:UpdateRegex = '(?i)(update|updater|selfupdate|upgrade|wuau|usocore|waketov|waasmedic|tiworker|trustedinstaller|compattelrunner|telemetry|diagtrack|adobearm|ccxprocess|googleupdate|gupdate|microsoftedgeupdate|edgeupdate)'
$script:BackgroundRegex = '(?i)(update|updater|selfupdate|crash|crashpad|crashhandler|report|tray|helper|agent|overlay|telemetry|analytics|collector|background|daemon|launcher|sync|watchdog|monitor|notifier|scheduler|service)'
$script:DevRuntimeRegex = '(?i)^(node|python|pythonw|java|javaw|dotnet|pwsh|powershell|cmd|wsl|wslhost|code|devenv|git|msbuild|cl|cmake|ninja|rustc|cargo|go|php|ruby|perl|deno|bun)\.exe$'
$script:GenericHostNames = @('svchost.exe','rundll32.exe','dllhost.exe','cmd.exe','powershell.exe','pwsh.exe','wscript.exe','cscript.exe','mshta.exe','explorer.exe','taskhostw.exe','wmiprvse.exe','conhost.exe')
$script:TempLikeRegex = '(?i)(\\AppData\\Local\\Temp\\|\\Windows\\Temp\\|\\Downloads\\|\\Users\\Public\\|\\Recycle\.Bin\\)'
$script:WinDirRegex = [regex]::new('(?i)^' + [regex]::Escape($env:SystemRoot.TrimEnd('\')) + '\\', [System.Text.RegularExpressions.RegexOptions]::Compiled)
$script:ServicePurposeRegexes = @(
    [pscustomobject]@{ Re = [regex]::new('(?i)(update|updater|selfupdate|windows update|wuauserv|自动更新)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '软件/系统自动更新服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(anticheat|anti-cheat|easy anti|battleye|反作弊)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '游戏反作弊服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(defender|antivirus|security|firewall|安全|杀毒|反病毒|protection)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '安全防护/系统安全服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(audio|sound|realtek|显卡|graphics|display|gpu|nvidia)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '显卡/音频硬件配套服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(bluetooth|蓝牙)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '蓝牙硬件配套服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(sync|cloud|onedrive|dropbox|同步|云)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '云同步服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(sql|mysql|postgres|mongo|redis|database|数据库)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '数据库/开发中间件服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(print|spooler|打印)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '打印功能服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(search|index|搜索)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '搜索索引服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(remote|rdp|teamviewer|anydesk|远程)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '远程访问/协助服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(driver|firmware|chipset|驱动|固件)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '硬件驱动/固件支撑服务' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(network|wifi|wireless|vpn|lan|网络)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '网络/加速配套服务' }
)
$script:ProcessPurposeRegexes = @(
    [pscustomobject]@{ Re = [regex]::new('(?i)(update|updater|selfupdate|upgrade)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '自动更新/升级组件' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(crash|crashpad|crashhandler|werfault)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '崩溃上报/错误处理组件' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(tray|trayicon|background)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '托盘/后台常驻组件' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(overlay)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '屏幕叠加层/悬浮组件' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(telemetry|analytics|collector|diagtrack)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '遥测/数据收集组件' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(sync|cloud|onedrive)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '云同步组件' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(agent|daemon|watchdog|monitor)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '后台代理/常驻服务组件' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(helper|crashpad)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '辅助子进程/宿主组件' }
    [pscustomobject]@{ Re = [regex]::new('(?i)(launcher|bootstrap)', [System.Text.RegularExpressions.RegexOptions]::Compiled); Text = '启动器/引导组件' }
)

$script:CoreProcessNames = @('System','Idle','System Idle Process','[System Process]','Registry','Memory Compression','Secure System','smss.exe','csrss.exe','wininit.exe','services.exe','lsass.exe','dwm.exe','winlogon.exe','fontdrvhost.exe')
$script:CoreServiceNames = @('RpcSs','DcomLaunch','RpcEptMapper','Power','gpsvc','SamSs','EventLog','Schedule','ProfSvc','UserManager','StateRepository','BrokerInfrastructure','SystemEventsBroker','CryptSvc','EventSystem','PlugPlay','DeviceInstall','Winmgmt','nsi','Dhcp','Dnscache','Netman','Wcmsvc','NlaSvc','LanmanWorkstation','LanmanServer','Netlogon','KeyIso','LSM','BFE','MpsSvc','VaultSvc','COMSysApp','SamSs')
$script:CoreDriverNames = @('disk','partmgr','volmgr','volmgrx','mountmgr','volsnap','stornvme','storahci','storport','fileinfo','FileCrypt','iorate','fvevol','luafv','pci','ACPI','msisadrv','NDIS','tcpip','ndiswan','nfconntrack','WFPLWFS','ntfs','fastfat','exfat','msfs','npfs','msrpc','null','beep','fs_rec','cdfs','udfs','refs','bindflt','wcifs','cldflt')
$script:KnownHardwareProcessRegex = '(?i)^(atieclxx|atiesrxx|amdfendrsr|nvcontainer|nvdisplay\.container|nvsphelper64|nvbroadcastcontainer|nvtelemetrycontainer|rtkaudioservice|rtkngui|rtkngsvc|razer|logi|asus|armoury|lcuda|lcuex|lgfarm|nahimic|wavesys|igfx|intelcp|dptftcs|dptfpolicy|dell|lenovo|synaptics|wacom)'
$script:OptionalServiceNames = @('wuauserv','BITS','WSearch','Spooler','TermService','SessionEnv','UmRdpService','vmms','HvHost','vmicheartbeat','vmicvss','vmicshutdown','vmicguestinterface','vmickvpexchange','vmictimesync','vmicshadowuser','vmcompute','WMPNetworkSvc','WerSvc','wercplsupport','PcaSvc','DiagTrack','dmwappushservice','MapsBroker','lfsvc','WpnService','SensrSvc','ShellHWDetection','SCardSvr','ScDeviceEnum','stisvc','dot3svc','wlansvc','WlanSvc','TabletInputService','TextInputManagementService','iphlpsvc','seclogon','SharedAccess','SSDPSRV','upnphost','WPDBusEnum','Wecsvc','WdiServiceHost','WdiSystemHost','DsmSvc','DusmSvc')
$script:ShellRuntimeNames = @('explorer.exe','sihost.exe','ctfmon.exe','RuntimeBroker.exe','SearchIndexer.exe','SearchProtocolHost.exe','SearchFilterHost.exe','SearchApp.exe','StartMenuExperienceHost.exe','ShellExperienceHost.exe','TextInputHost.exe','ApplicationFrameHost.exe','taskhostw.exe','dllhost.exe','conhost.exe','fontdrvhost.exe','UserOOBEBroker.exe','WindowsInternal.ComposableShell.Experiences.TextInput.InputApp.exe','LockApp.exe','Widgets.exe','WidgetService.exe','backgroundTaskHost.exe','RuntimeBroker.exe')
$script:ShellServiceNames = @('Themes','WpnService','CDPUserSvc','OneSyncSvc','StateRepository','BrokerInfrastructure','SystemEventsBroker','WSearch','Spooler','TermService')

function New-StringSet {
    param([string[]]$Names)
    $set = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($n in $Names) { if ($n) { [void]$set.Add([string]$n) } }
    return $set
}
$script:CoreServiceSet = New-StringSet $script:CoreServiceNames
$script:CoreDriverSet = New-StringSet $script:CoreDriverNames
$script:OptionalServiceSet = New-StringSet $script:OptionalServiceNames
$script:CoreProcessSet = New-StringSet $script:CoreProcessNames
$script:ShellRuntimeSet = New-StringSet $script:ShellRuntimeNames
$script:GenericHostSet = New-StringSet $script:GenericHostNames

function Get-UniqueStrings {
    param($Items)
    $seen = @{}
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($it in @($Items)) {
        if ($null -eq $it) { continue }
        $s = [string]$it
        if (-not $seen.ContainsKey($s)) { $seen[$s] = $true; $out.Add($s) | Out-Null }
    }
    return $out.ToArray()
}

function Get-FileMetaCached {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        return [pscustomobject]@{ exists = $false; product = ''; description = ''; company = ''; productVersion = ''; fileVersion = ''; originalFilename = ''; sizeBytes = $null; lastWriteUtc = ''; dir = ''; dirCreatedUtc = '' }
    }
    if ($script:MetaCache.ContainsKey($Path)) { return $script:MetaCache[$Path] }
    $info = [pscustomobject]@{ exists = $false; product = ''; description = ''; company = ''; productVersion = ''; fileVersion = ''; originalFilename = ''; sizeBytes = $null; lastWriteUtc = ''; dir = ''; dirCreatedUtc = '' }
    try {
        if (Test-Path -LiteralPath $Path -PathType Leaf -ErrorAction SilentlyContinue) {
            $info.exists = $true
            $fi = [IO.FileInfo]$Path
            $info.sizeBytes = $fi.Length
            $info.lastWriteUtc = Format-IsoUtc $fi.LastWriteTimeUtc
            $dir = $Path.Substring(0, $Path.LastIndexOf('\'))
            $info.dir = $dir
            if (-not $script:DirMetaCache.ContainsKey($dir)) {
                $dc = ''
                try { $dc = Format-IsoUtc ([IO.DirectoryInfo]$dir).CreationTimeUtc } catch { }
                $script:DirMetaCache[$dir] = $dc
            }
            $info.dirCreatedUtc = $script:DirMetaCache[$dir]
            try {
                $vi = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($Path)
                $info.product = Get-CleanText $vi.ProductName
                $info.description = Get-CleanText $vi.FileDescription
                $info.company = Get-CleanText $vi.CompanyName
                $info.productVersion = Get-CleanText $vi.ProductVersion
                $info.fileVersion = Get-CleanText $vi.FileVersion
                $info.originalFilename = Get-CleanText $vi.OriginalFilename
            } catch { }
        }
    } catch { }
    $script:MetaCache[$Path] = $info
    return $info
}

function Get-AuthenticodeFallbackRows {
    param([string[]]$Paths)
    $bag = [hashtable]::Synchronized(@{})
    if ($null -eq $Paths -or $Paths.Count -eq 0) { return $bag }
    $threads = [Math]::Min(16, [Math]::Max(2, [Environment]::ProcessorCount))
    if ($Paths.Count -lt 16) { $threads = [Math]::Min($threads, $Paths.Count) }
    $worker = {
        param([string[]]$WorkPaths, $Bag)
        foreach ($p in $WorkPaths) {
            $row = [pscustomobject]@{ status = 'UnknownError'; signer = ''; thumbprint = ''; timestampSigner = ''; source = 'Get-AuthenticodeSignature(Catalog/Fallback)' }
            try {
                $so = Get-AuthenticodeSignature -LiteralPath $p -ErrorAction Stop
                if ($null -ne $so) {
                    $status = [string]$so.Status
                    if ([string]::IsNullOrWhiteSpace($status)) { $status = 'UnknownError' }
                    $signer = ''; $thumb = ''; $ts = ''
                    try {
                        if ($null -ne $so.SignerCertificate) {
                            $signer = (([string]$so.SignerCertificate.Subject) -replace "[\r\n\t]+", ' ').Trim()
                            $thumb = [string]$so.SignerCertificate.Thumbprint
                        }
                    } catch { }
                    try {
                        if ($null -ne $so.TimeStamperCertificate) { $ts = (([string]$so.TimeStamperCertificate.Subject) -replace "[\r\n\t]+", ' ').Trim() }
                    } catch { }
                    $row = [pscustomobject]@{ status = $status; signer = $signer; thumbprint = $thumb; timestampSigner = $ts; source = 'Get-AuthenticodeSignature(Catalog/Fallback)' }
                }
            }
            catch { }
            $Bag[$p] = $row
        }
    }
    $pool = $null
    $jobs = New-Object System.Collections.Generic.List[object]
    try {
        $pool = [runspacefactory]::CreateRunspacePool(1, [int]$threads)
        $pool.Open()
        for ($i = 0; $i -lt $threads; $i++) {
            $chunk = New-Object System.Collections.Generic.List[string]
            for ($j = $i; $j -lt $Paths.Count; $j += $threads) { $chunk.Add($Paths[$j]) }
            if ($chunk.Count -eq 0) { continue }
            $ps = [powershell]::Create()
            $ps.RunspacePool = $pool
            [void]$ps.AddScript($worker).AddArgument([string[]]$chunk.ToArray()).AddArgument($bag)
            $jobs.Add([pscustomobject]@{ PowerShell = $ps; Async = $ps.BeginInvoke() }) | Out-Null
        }
        foreach ($job in $jobs) {
            try { [void]$job.PowerShell.EndInvoke($job.Async) }
            catch { Add-BlindSpot ('并行 Authenticode 回退线程失败：' + $_.Exception.Message) }
            finally { try { $job.PowerShell.Dispose() } catch { } }
        }
    }
    catch { Add-BlindSpot ('并行 Authenticode 回退初始化失败：' + $_.Exception.Message) }
    finally {
        if ($null -ne $pool) { try { $pool.Close() } catch { }; try { $pool.Dispose() } catch { } }
    }
    foreach ($p in $Paths) {
        if (-not $bag.ContainsKey($p)) {
            $bag[$p] = [pscustomobject]@{ status = 'UnknownError'; signer = ''; thumbprint = ''; timestampSigner = ''; source = 'Get-AuthenticodeSignature(Catalog/Fallback)' }
        }
    }
    return $bag
}

function Get-SignatureCache {
    param([string[]]$PathReferences)
    $sigSw = [System.Diagnostics.Stopwatch]::StartNew()
    $refs = @($PathReferences | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $unique = @($refs | Sort-Object -Unique)
    $cache = @{}
    $existing = New-Object System.Collections.Generic.List[string]
    $missing = @{}
    $preX509 = @{}
    $preFastPath = @{}
    $embeddedCandidates = New-Object System.Collections.Generic.List[string]
    $sysRootPrefix = $env:SystemRoot.TrimEnd('\') + '\'
    $certRows = @()
    try { $certRows = [OpsWinProvenance.Native]::ReadCertificates([string[]]$unique) }
    catch { Add-BlindSpot ('并行预读文件与证书失败，退回逐项读取：' + $_.Exception.Message) }
    if ($certRows.Count -eq $unique.Count) {
        for ($ci = 0; $ci -lt $unique.Count; $ci++) {
            $p = [string]$unique[$ci]
            $row = $certRows[$ci]
            if ($null -eq $row -or -not $row.Exists) { $missing[$p] = $true; continue }
            $existing.Add($p)
            $meta = $null
            if ($script:MetaCache.ContainsKey($p)) { $meta = $script:MetaCache[$p] }
            if ($p.StartsWith($sysRootPrefix, [StringComparison]::OrdinalIgnoreCase) -and $null -ne $meta -and $meta.exists -and [string]$meta.company -match '(?i)Microsoft') {
                $preFastPath[$p] = $true
                continue
            }
            $preX509[$p] = $row
            if ($row.HasCert) { $embeddedCandidates.Add($p) }
        }
    }
    else {
        foreach ($p in $unique) {
            $isFile = $false
            try { $isFile = Test-Path -LiteralPath $p -PathType Leaf -ErrorAction Stop } catch { }
            if (-not $isFile) { $missing[$p] = $true; continue }
            $existing.Add($p)
            $meta = $null
            if ($script:MetaCache.ContainsKey($p)) { $meta = $script:MetaCache[$p] }
            if ($p.StartsWith($sysRootPrefix, [StringComparison]::OrdinalIgnoreCase) -and $null -ne $meta -and $meta.exists -and [string]$meta.company -match '(?i)Microsoft') {
                $preFastPath[$p] = $true
                continue
            }
            $row = $null
            try {
                $x = [System.Security.Cryptography.X509Certificates.X509Certificate]::CreateFromSignedFile($p)
                if ($null -ne $x) { $row = [pscustomobject]@{ HasCert = $true; Subject = $x.Subject; Thumbprint = $x.GetCertHashString() } }
            }
            catch { }
            if ($null -eq $row) { $row = [pscustomobject]@{ HasCert = $false; Subject = ''; Thumbprint = '' } }
            $preX509[$p] = $row
            if ($row.HasCert) { $embeddedCandidates.Add($p) }
        }
    }
    foreach ($p in $missing.Keys) {
        $cache[$p] = [pscustomobject]@{ status = 'FileMissing'; signer = ''; signerOrg = ''; thumbprint = ''; embedded = $false; verifyHr = ''; source = 'filesystem'; timestampSigner = '' }
    }
    if ($existing.Count -eq 0) {
        return [pscustomobject]@{ Cache = $cache; UniquePaths = $unique.Count; ExistingPaths = 0; RefCount = $refs.Count; CacheHits = [Math]::Max(0, $refs.Count - $unique.Count); EmbeddedChecked = 0; FallbackChecked = 0; CatalogDeferred = 0; Missing = $missing.Count }
    }
    $script:Timings['sigPathsMs'] = $sigSw.ElapsedMilliseconds; $sigSw.Restart()
    $script:Timings['sigPreX509Ms'] = $sigSw.ElapsedMilliseconds; $sigSw.Restart()
    $verifyMap = $null
    if ($embeddedCandidates.Count -gt 0) {
        try { $verifyMap = [OpsWinProvenance.Native]::VerifyFiles([string[]]$embeddedCandidates.ToArray()) }
        catch { Add-BlindSpot ('WinVerifyTrust 批量校验失败：' + $_.Exception.Message) }
    }
    $script:Timings['sigVerifyMs'] = $sigSw.ElapsedMilliseconds; $sigSw.Restart()
    $fallback = New-Object System.Collections.Generic.List[string]
    $catalogDeferredCount = 0
    foreach ($p in $existing) {
        if ($preFastPath.ContainsKey($p)) {
            $cache[$p] = [pscustomobject]@{ status = 'CatalogUnverified'; signer = 'Microsoft catalog-managed Windows component'; signerOrg = 'Microsoft Corporation'; thumbprint = ''; embedded = $false; verifyHr = ''; source = 'catalog-fastpath(company+system-path, not reverified)'; timestampSigner = '' }
            $catalogDeferredCount++
            continue
        }
        if ($null -eq $preX509.ContainsKey($p)) { continue }
        $x509 = $preX509[$p]
        $hex = ''
        if ($null -ne $verifyMap -and $verifyMap.ContainsKey($p)) {
            $code = [BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$verifyMap[$p]), 0)
            $hex = '{0:X8}' -f $code
        }
        if ($null -ne $x509 -and $hex -ne '' -and $hex -ne '800B0100') {
            $subject = Get-CleanText $x509.Subject
            $cache[$p] = [pscustomobject]@{
                status = (Get-SignatureStatusFromHex $hex)
                signer = $subject
                signerOrg = (Get-SignerOrg $subject)
                thumbprint = [string]$x509.Thumbprint
                embedded = $true
                verifyHr = $hex
                source = 'WinVerifyTrust(Embedded)'
                timestampSigner = ''
            }
        }
        else {
            $fallback.Add($p)
        }
    }
    if ($fallback.Count -gt 0) {
        $verifyFallback = New-Object System.Collections.Generic.List[string]
        $sysRootPrefix = $env:SystemRoot.TrimEnd('\') + '\'
        foreach ($p in $fallback) {
            $meta = $null
            if ($script:MetaCache.ContainsKey($p)) { $meta = $script:MetaCache[$p] }
            if ($p.StartsWith($sysRootPrefix, [StringComparison]::OrdinalIgnoreCase) -and $null -ne $meta -and $meta.exists -and [string]$meta.company -match '(?i)Microsoft') {
                # 系统目录内的 Microsoft PE 通常使用目录签名；目录验签回退单文件较慢，按可核验的元数据快路径标注，绝不冒充 Embedded Valid。
                $cache[$p] = [pscustomobject]@{ status = 'CatalogUnverified'; signer = 'Microsoft catalog-managed Windows component'; signerOrg = 'Microsoft Corporation'; thumbprint = ''; embedded = $false; verifyHr = ''; source = 'catalog-fastpath(company+system-path, not reverified)'; timestampSigner = '' }
                $catalogDeferredCount++
            }
            else { $verifyFallback.Add($p) }
        }
        if ($verifyFallback.Count -gt 0) {
            $fallbackRows = Get-AuthenticodeFallbackRows ([string[]]$verifyFallback.ToArray())
            foreach ($p in $verifyFallback) {
                $row = $fallbackRows[$p]
                if ($null -eq $row) {
                    $cache[$p] = [pscustomobject]@{ status = 'UnknownError'; signer = ''; signerOrg = ''; thumbprint = ''; embedded = $false; verifyHr = ''; source = 'Get-AuthenticodeSignature(Catalog/Fallback)'; timestampSigner = '' }
                    continue
                }
                $cache[$p] = [pscustomobject]@{
                    status = $row.status
                    signer = $row.signer
                    signerOrg = (Get-SignerOrg $row.signer)
                    thumbprint = $row.thumbprint
                    embedded = $false
                    verifyHr = ''
                    source = $row.source
                    timestampSigner = $row.timestampSigner
                }
            }
        }
        $fallback = $verifyFallback
    }
    $script:Timings['sigFallbackMs'] = $sigSw.ElapsedMilliseconds
    return [pscustomobject]@{
        Cache = $cache
        UniquePaths = $unique.Count
        ExistingPaths = $existing.Count
        RefCount = $refs.Count
        CacheHits = [Math]::Max(0, $refs.Count - $unique.Count)
        EmbeddedChecked = ($existing.Count - $fallback.Count - $catalogDeferredCount)
        FallbackChecked = $fallback.Count
        CatalogDeferred = $catalogDeferredCount
        Missing = $missing.Count
    }
}

function Get-CommandBasenameKey {
    param([string]$CommandLine)
    if ([string]::IsNullOrWhiteSpace($CommandLine)) { return '' }
    $head = ''
    try {
        $expanded = [Environment]::ExpandEnvironmentVariables($CommandLine.Trim())
        if ($expanded.StartsWith('"')) {
            $end = $expanded.IndexOf('"', 1)
            if ($end -gt 1) { $head = $expanded.Substring(1, $end - 1) }
        }
        if (-not $head) {
            $clean = $expanded -replace '^\\\?\?\\', ''
            if ($clean -match '(?i)^(.+?\.(?:exe|sys|dll|com|bat|cmd))(?=\s|$|,)') { $head = $Matches[1].Trim('"') }
            else { $head = (($clean -split '\s+', 2)[0]).Trim('"') }
        }
        if ([string]::IsNullOrWhiteSpace($head)) { return '' }
        $head = $head -replace '(?i)^\\SystemRoot\\', ($env:SystemRoot.TrimEnd('\') + '\')
        $head = $head -replace '^\\\?\?\\', ''
        $n = ''
        try { $n = [IO.Path]::GetFileName($head.Replace('/', '\').Trim('"')) } catch { }
        if (-not $n) { try { $n = [IO.Path]::GetFileName($expanded.Replace('/', '\')) } catch { } }
        if ($n) { return $n.ToLowerInvariant() }
    }
    catch { }
    return ''
}

function Get-ServiceTypeText {
    param([int]$RawType, [string]$Fallback)
    if ($RawType -band 0x10) { return 'Win32OwnProcess' }
    if ($RawType -band 0x20) { return 'Win32ShareProcess' }
    if ($RawType -band 0x2) { return 'FileSystemDriver' }
    if ($RawType -band 0x1) { return 'KernelDriver' }
    if ($RawType -band 0x4) { return 'Adapter' }
    if ($RawType -band 0x8) { return 'RecognizerDriver' }
    if ($RawType -eq 0 -and $Fallback) { return $Fallback }
    return ('Type(0x{0:X})' -f $RawType)
}

function Get-ServiceStateText {
    param([int]$State)
    switch ($State) {
        1 { return 'Stopped' }
        2 { return 'StartPending' }
        3 { return 'StopPending' }
        4 { return 'Running' }
        5 { return 'ContinuePending' }
        6 { return 'PausePending' }
        7 { return 'Paused' }
        default { return 'Unknown' }
    }
}

function Get-StartModeText {
    param([int]$StartType, [bool]$Delayed)
    switch ($StartType) {
        0 { return 'Boot' }
        1 { return 'System' }
        2 { if ($Delayed) { return 'Delayed-Auto' } else { return 'Automatic' } }
        3 { return 'Manual' }
        4 { return 'Disabled' }
        default { return ('Unknown(' + $StartType + ')') }
    }
}

function Get-ServicePurpose {
    param($Service)
    $hay = "$($Service.name) $($Service.displayName) $($Service.description) $($Service.primaryPath) $($Service.company) $($Service.product)"
    foreach ($rule in $script:ServicePurposeRegexes) {
        if ($rule.Re.IsMatch($hay)) { return $rule.Text }
    }
    $d = Get-CleanText $Service.description
    if ($d -and -not $d.StartsWith('@')) { return (Truncate-Text $d 120) }
    if ($Service.product) { return $Service.product }
    return '未提供用途描述'
}

function Test-KnownVendorText {
    param([string]$Text)
    return [bool]($Text -match $script:KnownVendorRegex)
}

function Get-PathProfile {
    param([string]$Path, $Signature)
    $key = if ($Path) { 'P|' + $Path } else { 'N|' + [string]$Signature.status }
    if ($script:PathProfileCache.ContainsKey($key)) { return $script:PathProfileCache[$key] }
    $meta = if ($Path) { Get-FileMetaCached $Path } else { Get-FileMetaCached '' }
    $isValid = ($Signature.status -eq 'Valid' -or ($Signature.status -eq 'CatalogUnverified' -and $Signature.signerOrg -match '(?i)Microsoft'))
    $txt = "$($meta.company) $($meta.product) $($Signature.signerOrg)"
    $profile = [pscustomobject]@{
        signature = $Signature; meta = $meta
        isValidSignature = $isValid; isMicrosoft = (Test-MicrosoftSignature $Signature)
        isKnownVendor = (Test-KnownVendorText $txt)
        isHardware = [bool]($txt -match $script:HardwareRegex)
        isSecurity = [bool]($txt -match $script:SecurityRegex)
    }
    $script:PathProfileCache[$key] = $profile
    return $profile
}

function Get-ProcessPurpose {
    param($Process)
    $hay = "$($Process.name) $($Process.meta.description) $($Process.cmdline)"
    foreach ($rule in $script:ProcessPurposeRegexes) {
        if ($rule.Re.IsMatch($hay)) { return $rule.Text }
    }
    if ($Process.meta.description) { return $Process.meta.description }
    if ($Process.meta.product) { return $Process.meta.product }
    if ($Process.meta.company) { return ($Process.meta.company + ' 的未描述组件') }
    return '文件描述为空，用途未标注'
}

function Format-TriggerShort {
    param($Trigger)
    if ($null -eq $Trigger) { return '无' }
    switch ($Trigger.type) {
        'ScheduledTask' {
            $tt = ($Trigger.triggerTypes -join '、')
            $delay = ''
            if ($Trigger.delay) { $delay = '，延迟 ' + $Trigger.delay }
            return ('计划任务 {0}（{1}{2}）' -f $Trigger.taskPath, $tt, $delay)
        }
        'RegistryRun' { return ('登录自启 {0}\{1}' -f $Trigger.keyPath, $Trigger.name) }
        'StartupFolder' { return ('启动文件夹 {0}' -f $Trigger.name) }
        'Service' { return ('服务 {0}（{1}，{2}）' -f $Trigger.serviceName, $Trigger.displayName, $Trigger.startMode) }
        'ComActivation' { return ('COM 激活 {0}（{1}）' -f $Trigger.clsid, $Trigger.name) }
        default { return [string]$Trigger.type }
    }
}

function Get-CloseGuide {
    param($Process)
    $all = @()
    if ($Process.directTriggers) { $all += $Process.directTriggers }
    if ($Process.inheritedTriggers) { $all += $Process.inheritedTriggers }
    $task = @($all | Where-Object { $_.type -eq 'ScheduledTask' } | Select-Object -First 1)
    if ($task.Count -gt 0) {
        return ("由计划任务 {0} 拉起；关闭方法：打开「任务计划程序」找到该任务→右键禁用（只禁用该任务），或在软件设置里关闭「开机启动 / 后台驻留」。禁用自动更新前先确认不需要它的更新功能。" -f $task[0].taskPath)
    }
    $svc = @($all | Where-Object { $_.type -eq 'Service' } | Select-Object -First 1)
    if ($svc.Count -gt 0) {
        return ("由服务 {0}（{1}）承载/拉起；关闭方法：优先在软件设置中关闭「开机启动 / 后台服务」并退出软件。若要改服务启动类型，属于 L2 变更，需先记录原值并准备回滚。" -f $svc[0].serviceName, $svc[0].startMode)
    }
    $run = @($all | Where-Object { $_.type -eq 'RegistryRun' } | Select-Object -First 1)
    if ($run.Count -gt 0) {
        return ("由登录自启项 {0}\{1} 拉起；关闭方法：任务管理器→启动应用→禁用该项，或在软件设置中关闭开机启动。" -f $run[0].keyPath, $run[0].name)
    }
    $lnk = @($all | Where-Object { $_.type -eq 'StartupFolder' } | Select-Object -First 1)
    if ($lnk.Count -gt 0) {
        return ("由启动文件夹快捷方式 {0} 拉起；关闭方法：任务管理器→启动应用→禁用该项，或备份后移走该快捷方式。" -f $lnk[0].name)
    }
    $com = @($all | Where-Object { $_.type -eq 'ComActivation' } | Select-Object -First 1)
    if ($com.Count -gt 0) {
        return ("由 COM 组件 {0}（{1}）激活；关闭/卸载对应组件由所属软件管理，先确认 COM 组件归属。" -f $com[0].clsid, $com[0].name)
    }
    return '未发现计划任务/服务/Run 键等自启触发源；先看父进程链与启动时间，可能是按需拉起或由其他程序调用。'
}

function Get-ServiceCloseGuide {
    param($Service)
    if ($Service.grade -eq 'S2') {
        return '硬件/安全底层服务，禁用可能导致设备、音频、网络或安全防护失效；由厂商控制面板管理，不建议盲禁。'
    }
    if ($Service.grade -eq 'S3') {
        return 'Windows 可选功能/按需系统组件，可在「Windows 功能」「设置」或「服务」里按需管理；非必要不要关闭。'
    }
    if ($Service.grade -eq 'S5') {
        return '疑似残留或待核验：先确认所属软件与路径/签名证据，不要直接删除服务或文件；如需禁用，按 L2 变更走 ops-change-safety。'
    }
    $p = $Service.purpose
    if ($p -match '自动更新') { return '在软件设置里关闭自动更新/后台升级（若软件提供）；禁用服务属于 L2 变更，需记录原启动类型并准备回滚。' }
    if ($p -match '反作弊') { return '游戏启动器/反作弊组件；关闭会影响对应游戏启动或联机。退出游戏后通常由启动器管理。' }
    if ($p -match '云同步') { return '在软件设置里暂停/退出同步；禁用服务后本地文件不再自动同步，先确认没有未上传内容。' }
    if ($p -match '数据库|开发') { return '数据库/开发中间件，关闭会影响对应开发环境或本地服务；按需启动，不建议盲禁。' }
    if ($p -match '硬件') { return '硬件/驱动配套服务，由厂商控制面板管理；禁用可能影响设备功能。' }
    return '在所属软件的设置里关闭开机启动/后台服务；禁用系统服务属于 L2 变更，需走 ops-change-safety 并保留回滚。'
}

function Get-TcpStateText {
    param([int]$State)
    switch ($State) {
        1 { return 'CLOSED' }
        2 { return 'LISTEN' }
        3 { return 'SYN_SENT' }
        4 { return 'SYN_RCVD' }
        5 { return 'ESTABLISHED' }
        6 { return 'FIN_WAIT1' }
        7 { return 'FIN_WAIT2' }
        8 { return 'CLOSE_WAIT' }
        9 { return 'CLOSING' }
        10 { return 'LAST_ACK' }
        11 { return 'TIME_WAIT' }
        12 { return 'DELETE_TCB' }
        default { return ('STATE_' + $State) }
    }
}

function Test-LoopbackOrPrivate {
    param([string]$Address)
    if ([string]::IsNullOrWhiteSpace($Address)) { return $false }
    $a = $Address.Trim().Trim('[', ']')
    if ($a -eq '::1' -or $a -eq '::' -or $a -eq '0.0.0.0') { return $true }
    if ($a -match '^(?i)127\.' -or $a -match '^(?i)10\.' -or $a -match '^(?i)192\.168\.' -or $a -match '^(?i)169\.254\.') { return $true }
    if ($a -match '^(?i)172\.(1[6-9]|2[0-9]|3[0-1])\.') { return $true }
    if ($a -match '^(?i)(fc|fd|fe80)') { return $true }
    return $false
}

function Test-CommandMatch {
    param([string]$CommandLine, $Process)
    if ([string]::IsNullOrWhiteSpace($CommandLine) -or $null -eq $Process) { return $false }
    $expanded = [Environment]::ExpandEnvironmentVariables($CommandLine.Trim())
    $head = ''
    $tail = ''
    if ($expanded.StartsWith('"')) {
        $end = $expanded.IndexOf('"', 1)
        if ($end -gt 1) {
            $head = $expanded.Substring(1, $end - 1)
            if ($expanded.Length -gt ($end + 1)) { $tail = $expanded.Substring($end + 1) }
        }
    }
    if (-not $head) {
        $clean = $expanded -replace '^\\\?\?\\', ''
        if ($clean -match '(?i)^(.+?\.(?:exe|sys|dll|com|bat|cmd))(?=\s|$|,)') {
            $head = $Matches[1].Trim('"')
            $tail = $clean.Substring($Matches[0].Length)
        }
        else {
            $parts = $clean -split '\s+', 2
            $head = $parts[0].Trim('"')
            if ($parts.Count -gt 1) { $tail = $parts[1] }
        }
    }
    $headNorm = Normalize-WinPath $head
    if ([string]::IsNullOrWhiteSpace($headNorm)) { return $false }
    $headName = [IO.Path]::GetFileName($headNorm)
    if ([string]::IsNullOrWhiteSpace($headName)) { return $false }
    if (-not [string]::Equals($headName, [string]$Process.name, [StringComparison]::OrdinalIgnoreCase)) { return $false }
    if (($headNorm -match '(?i)^[A-Z]:\\' -or $headNorm -match '^\\\\') -and $Process.path) {
        if (-not [string]::Equals($headNorm, [string]$Process.path, [StringComparison]::OrdinalIgnoreCase)) { return $false }
    }
    if ($script:GenericHostSet.Contains($headName)) {
        $cmd = [string]$Process.cmdline
        if ([string]::IsNullOrWhiteSpace($cmd)) { return $false }
        $tokens = @([regex]::Matches($tail, '[^\s"]+') | ForEach-Object { $_.Value.Trim('"', "'", ',') })
        foreach ($t in $tokens) {
            if ($t.Length -lt 3) { continue }
            if ($t.StartsWith('-') -or $t.StartsWith('/')) { continue }
            if ($t -match '^(?i)(-|\/)?(c|k|r|n|s|p|m)$') { continue }
            $base = [IO.Path]::GetFileName($t)
            if ($cmd.IndexOf($t, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
            if ($base.Length -ge 3 -and $cmd.IndexOf($base, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
        }
        return $false
    }
    return $true
}

function Get-AuthenticodeSignatureStatusText {
    param($Signature)
    if ($null -eq $Signature) { return 'Unknown/No data' }
    return ('{0} / {1}' -f $Signature.status, $(if ($Signature.signerOrg) { $Signature.signerOrg } else { '无签发者' }))
}

function Add-TriggerUnique {
    param($List, $Trigger)
    if ($null -eq $List -or $null -eq $Trigger) { return }
    $key = ''
    switch ($Trigger.type) {
        'ScheduledTask' { $key = 'T|' + $Trigger.taskPath + '|' + $Trigger.action }
        'RegistryRun' { $key = 'R|' + $Trigger.keyPath + '|' + $Trigger.name }
        'StartupFolder' { $key = 'S|' + $Trigger.folder + '|' + $Trigger.name }
        'Service' { $key = 'V|' + $Trigger.serviceName }
        'ComActivation' { $key = 'C|' + $Trigger.clsid }
        default { $key = [string]$Trigger.type + '|' + [string]$Trigger.name + '|' + [string]$Trigger.taskPath }
    }
    foreach ($x in $List) {
        if ($x._key -eq $key) { return }
    }
    $Trigger | Add-Member -NotePropertyName '_key' -NotePropertyValue $key -Force
    $List.Add($Trigger) | Out-Null
}

function Add-InheritedTriggerUnique {
    param($List, $Trigger)
    if ($null -eq $List -or $null -eq $Trigger) { return }
    $key = [string]$Trigger._key + '|' + [string]$Trigger.viaPid
    foreach ($x in $List) {
        if ($x._inheritKey -eq $key) { return }
    }
    $Trigger | Add-Member -NotePropertyName '_inheritKey' -NotePropertyValue $key -Force
    $List.Add($Trigger) | Out-Null
}

# ---------- 输出转换与聚合辅助 ----------
function ConvertTo-SignatureOut {
    param($Signature)
    if ($null -eq $Signature) { return $null }
    return [pscustomobject]@{
        status = $Signature.status; signer = $Signature.signer; signerOrg = $Signature.signerOrg; thumbprint = $Signature.thumbprint
        source = $Signature.source; embedded = $Signature.embedded; verifyHr = $Signature.verifyHr; timestampSigner = $Signature.timestampSigner
    }
}

function ConvertTo-FileMetaOut {
    param($Meta)
    if ($null -eq $Meta) { return $null }
    return [pscustomobject]@{
        exists = $Meta.exists; product = $Meta.product; description = $Meta.description; company = $Meta.company
        fileVersion = $Meta.fileVersion; productVersion = $Meta.productVersion; originalFilename = $Meta.originalFilename
        sizeBytes = $Meta.sizeBytes; lastWriteUtc = $Meta.lastWriteUtc; dir = $Meta.dir; dirCreatedUtc = $Meta.dirCreatedUtc
    }
}

function ConvertTo-TriggerOut {
    param($Trigger)
    if ($null -eq $Trigger) { return $null }
    $h = [ordered]@{}
    foreach ($prop in $Trigger.PSObject.Properties) {
        if ($prop.Name -like '_*') { continue }
        $h[$prop.Name] = $prop.Value
    }
    $h['summary'] = Format-TriggerShort $Trigger
    return [pscustomobject]$h
}

function ConvertTo-ProcessCompact {
    param($Process)
    return [pscustomobject]@{
        pid = $Process.pid; name = $Process.name; grade = $Process.grade; gradeReasons = @($Process.gradeReasons)
        memoryMB = $Process.memoryMB; cpuSec = $Process.cpuSec; hostType = $Process.hostType
        svchostGroup = $(if ($Process.hostInfo -and $Process.hostInfo.host -eq 'svchost') { $Process.hostInfo.serviceGroup } else { '' })
        explicitService = $(if ($Process.hostInfo -and $Process.hostInfo.host -eq 'svchost') { $Process.hostInfo.explicitService } else { '' })
        hostedServices = @($Process.hostedServices | ForEach-Object { [pscustomobject]@{ name = $_.name; displayName = $_.displayName; grade = $_.grade; vendor = $_.vendor; serviceType = $_.serviceType; serviceDll = $_.serviceDll } })
        signatureStatus = $Process.signature.status; signerOrg = $Process.signature.signerOrg
    }
}

function ConvertTo-ProcessFull {
    param($Process)
    $hosted = @($Process.hostedServices | ForEach-Object { [pscustomobject]@{ name = $_.name; displayName = $_.displayName; grade = $_.grade; startMode = $_.startMode; state = $_.state; vendor = $_.vendor; signatureStatus = $_.signature.status; signerOrg = $_.signature.signerOrg; serviceDll = $_.serviceDll; serviceType = $_.serviceType; primaryPath = $_.primaryPath } })
    return [pscustomobject]@{
        pid = $Process.pid; parentPid = $Process.parentPid; name = $Process.name; path = $Process.path; commandLine = $Process.cmdline
        startTimeUtc = $Process.startUtc; cpuSeconds = $Process.cpuSec; memoryMB = $Process.memoryMB; privateMB = $Process.privateMB
        sessionId = $Process.sessionId; threads = $Process.threads; mainWindowTitle = $Process.mainWindowTitle
        hasVisibleWindow = $Process.hasVisibleWindow; isForeground = $Process.isForeground; inActiveTree = $Process.inActiveTree; familyActive = $Process.familyActive
        parentChain = @($Process.parentChain); isOrphan = $Process.orphan; orphanClues = @($Process.orphanClues)
        signatureStatus = $Process.signature.status; signer = $Process.signature.signer; signerOrg = $Process.signature.signerOrg
        signature = ConvertTo-SignatureOut $Process.signature
        fileMeta = ConvertTo-FileMetaOut $Process.meta
        hostType = $Process.hostType; hostDll = $Process.hostDll; hostDllSignature = ConvertTo-SignatureOut $Process.hostDllSignature; hostDllMeta = ConvertTo-FileMetaOut $Process.hostDllMeta
        hostInfo = $Process.hostInfo; comInfo = $Process.comInfo; hostedServices = $hosted
        network = $Process.network
        directTriggers = @($Process.directTriggers | ForEach-Object { ConvertTo-TriggerOut $_ })
        inheritedTriggers = @($Process.inheritedTriggers | ForEach-Object { ConvertTo-TriggerOut $_ })
        allTriggers = @($Process.allTriggers | ForEach-Object { ConvertTo-TriggerOut $_ })
        grade = $Process.grade; gradeLabel = $Process.gradeLabel; gradeReasons = @($Process.gradeReasons); purpose = $Process.purpose; closeGuide = $Process.closeGuide
        familyKey = $Process.familyKey; familyName = $Process.familyName; vendor = $Process.vendor; product = $Process.product
        installDir = $Process.installDir; dirCreatedUtc = $Process.dirCreatedUtc
        isMicrosoft = $Process.isMicrosoft; isValidSignature = $Process.isValidSignature; isKnownVendor = $Process.isKnownVendor
        isHardware = $Process.isHardware; isSecurity = $Process.isSecurity; isDevRuntime = $Process.isDevRuntime
    }
}

function ConvertTo-ServiceCompact {
    param($Service)
    return [pscustomobject]@{
        name = $Service.name; displayName = $Service.displayName; grade = $Service.grade; gradeReasons = @($Service.gradeReasons)
        state = $Service.state; startMode = $Service.startMode; serviceType = $Service.serviceType; pid = $Service.pid
        memoryMB = $Service.memoryMB; cpuSec = $Service.cpuSec; binaryExists = $Service.binaryExists
        signatureStatus = $Service.signature.status; signerOrg = $Service.signature.signerOrg; purpose = $Service.purpose
    }
}

function ConvertTo-ServiceFull {
    param($Service)
    return [pscustomobject]@{
        name = $Service.name; displayName = $Service.displayName; description = $Service.description; state = $Service.state
        startMode = $Service.startMode; startType = $Service.startType; delayedAutoStart = $Service.delayedAutoStart; serviceType = $Service.serviceType
        pid = $Service.pid; exitCode = $Service.exitCode; memoryMB = $Service.memoryMB; cpuSec = $Service.cpuSec
        imagePath = $Service.imagePath; exePath = $Service.exePath; serviceDll = $Service.serviceDll; primaryPath = $Service.primaryPath; binaryExists = $Service.binaryExists
        account = $Service.account; dependencies = @($Service.dependencies); dependentServices = @($Service.dependentServices)
        signatureStatus = $Service.signature.status; signer = $Service.signature.signer; signerOrg = $Service.signature.signerOrg
        signature = ConvertTo-SignatureOut $Service.signature; exeSignature = ConvertTo-SignatureOut $Service.exeSignature; fileMeta = ConvertTo-FileMetaOut $Service.meta
        familyKey = $Service.familyKey; familyName = $Service.familyName; vendor = $Service.vendor; product = $Service.product; company = $Service.company
        installDir = $Service.installDir; dirCreatedUtc = $Service.dirCreatedUtc
        isMicrosoft = $Service.isMicrosoft; isValidSignature = $Service.isValidSignature; isKnownVendor = $Service.isKnownVendor
        isHardware = $Service.isHardware; isSecurity = $Service.isSecurity
        grade = $Service.grade; gradeReasons = @($Service.gradeReasons); purpose = $Service.purpose; closeGuide = $Service.closeGuide
    }
}

function New-GroupBuckets {
    param($Items)
    $groups = @{}
    foreach ($it in $Items) {
        if (-not $it.grade) { continue }
        $key = ([string]$it.grade) + '|' + ([string]$it.familyKey)
        if (-not $groups.ContainsKey($key)) {
            $groups[$key] = [pscustomobject]@{
                grade = $it.grade; familyKey = $it.familyKey; family = $(if ($it.familyName) { $it.familyName } else { '未归类' })
                vendor = $it.vendor; product = $it.product; installDir = $it.installDir; members = (New-Object System.Collections.Generic.List[object])
            }
        }
        $groups[$key].members.Add($it) | Out-Null
    }
    return $groups
}

function Get-GroupSignatureSummary {
    param($Members)
    $sigs = New-Object System.Collections.Generic.List[string]
    foreach ($m in $Members) { $org = if ($m.signerOrg) { $m.signerOrg } else { '无签发者' }; $sigs.Add(('{0} / {1}' -f $m.signatureStatus, $org)) | Out-Null }
    return ((@($sigs | Select-Object -Unique)) -join '；')
}

function Get-ProcessMemberSummaryLine {
    param($Members, [int]$Max = 12)
    $arr = $Members
    $picked = @($Members | Select-Object -First $Max)
    $parts = @()
    foreach ($m in $picked) {
        if ($m.hostType -eq 'svchost') {
            $svcs = @($m.hostedServices | Select-Object -First 4 | ForEach-Object { $_.name })
            if ($svcs.Count -gt 0) { $parts += ('{0}(PID {1}，承载 {2})' -f $m.name, $m.pid, ($svcs -join ',')) }
            else { $parts += ('{0}(PID {1}，未解析承载服务)' -f $m.name, $m.pid) }
        }
        else { $parts += ('{0}(PID {1})' -f $m.name, $m.pid) }
    }
    $s = $parts -join '、'
    if ($arr.Count -gt $Max) { $s += (' 等，共 {0} 个' -f $arr.Count) }
    return $s
}

function Get-TriggerText {
    param($Triggers, [int]$Max = 4)
    $arr = $Triggers
    if ($arr.Count -eq 0) { return '未发现' }
    $parts = @()
    foreach ($t in @($arr | Select-Object -First $Max)) {
        $line = Format-TriggerShort $t
        if ($t.viaPid) { $line += ('（继承自 {0} PID {1}）' -f $t.viaName, $t.viaPid) }
        $parts += $line
    }
    $s = $parts -join '；'
    if ($arr.Count -gt $Max) { $s += (' 等 {0} 条' -f $arr.Count) }
    return $s
}

function Get-NetworkSummaryLine {
    param($Net)
    if ($null -eq $Net -or [int]$Net.totalSockets -eq 0) { return '未发现关联的监听/外联端口' }
    $parts = @()
    if ([int]$Net.listeningCount -gt 0) {
        $xs = @($Net.listening | Select-Object -First 6 | ForEach-Object { '{0}:{1}/{2}' -f $_.address, $_.port, $_.protocol })
        $parts += ('监听 {0} 个（{1}{2}）' -f $Net.listeningCount, ($xs -join ', '), $(if ([int]$Net.listeningCount -gt 6) { ' 等' } else { '' }))
    }
    if ([int]$Net.outboundCount -gt 0) {
        $xs = @($Net.outbound | Select-Object -First 6 | ForEach-Object { '{0}:{1}({2})' -f $_.remoteAddress, $_.remotePort, $_.state })
        $parts += ('外联 {0} 个（{1}{2}）' -f $Net.outboundCount, ($xs -join ', '), $(if ([int]$Net.outboundCount -gt 6) { ' 等' } else { '' }))
    }
    if ([int]$Net.externalOutboundCount -gt 0) {
        $xs = @($Net.externalOutbound | Select-Object -First 4 | ForEach-Object { '{0}:{1}' -f $_.remoteAddress, $_.remotePort })
        $parts += ('非私有地址外联 {0} 个（{1}{2}）' -f $Net.externalOutboundCount, ($xs -join ', '), $(if ([int]$Net.externalOutboundCount -gt 4) { ' 等' } else { '' }))
    }
    if ($parts.Count -eq 0) { return '仅本地/回环连接，未发现外部监听' }
    return ($parts -join '；')
}

function Get-ProcessParentChainText {
    param($Process)
    $parts = @()
    $parts += ('{0}(PID {1})' -f $Process.name, $Process.pid)
    foreach ($a in @($Process.parentChain)) { $parts += ('{0}(PID {1})' -f $a.name, $a.pid) }
    return ($parts -join ' ← ')
}

function Get-ProcessDetailLines {
    param($Process)
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add(('- **PID {0} · {1}** — {2}（{3}）' -f $Process.pid, $Process.name, $Process.grade, $Process.gradeLabel))
    $pathText = if ($Process.path) { '`' + (Truncate-Text $Process.path 360) + '`' } else { '（路径不可读/进程已退出）' }
    $lines.Add('  - 可执行文件：' + $pathText)
    $lines.Add('  - 父子链：' + (Get-ProcessParentChainText $Process))
    $lines.Add(('  - 创建时间（UTC）：{0}；会话：{1}；内存：{2} MB；CPU 累计：{3} 秒；线程：{4}；可见窗口：{5}；前台：{6}' -f $(if ($Process.startTimeUtc) { $Process.startTimeUtc } else { '未知' }), $(if ($null -ne $Process.sessionId) { $Process.sessionId } else { '未知' }), $(if ($null -ne $Process.memoryMB) { $Process.memoryMB } else { '未知' }), $(if ($null -ne $Process.cpuSeconds) { $Process.cpuSeconds } else { '未知' }), $Process.threads, $Process.hasVisibleWindow, $Process.isForeground))
    if ($Process.commandLine) { $lines.Add('  - 命令行：`' + (Truncate-Text $Process.commandLine 420) + '`') } else { $lines.Add('  - 命令行：（未取得）') }
    if ($Process.fileMeta) { $lines.Add(('  - 文件元数据：产品={0}；描述={1}；公司={2}；产品版本={3}；文件版本={4}' -f $(if ($Process.fileMeta.product) { $Process.fileMeta.product } else { '无' }), $(if ($Process.fileMeta.description) { $Process.fileMeta.description } else { '无' }), $(if ($Process.fileMeta.company) { $Process.fileMeta.company } else { '无' }), $(if ($Process.fileMeta.productVersion) { $Process.fileMeta.productVersion } else { '无' }), $(if ($Process.fileMeta.fileVersion) { $Process.fileMeta.fileVersion } else { '无' }))) }
    $lines.Add(('  - 数字签名：{0}；签发者：{1}；校验来源：{2}；指纹：{3}' -f $Process.signatureStatus, $(if ($Process.signerOrg) { $Process.signerOrg } else { '无' }), $(if ($Process.signature) { $Process.signature.source } else { '无' }), $(if ($Process.signature -and $Process.signature.thumbprint) { $Process.signature.thumbprint } else { '无' })))
    if ($Process.hostType -eq 'svchost') {
        $lines.Add(('  - svchost 拆解：服务组 -k {0}；显式 -s {1}；承载服务 {2} 个：{3}' -f $(if ($Process.hostInfo) { $Process.hostInfo.serviceGroup } else { '未知' }), $(if ($Process.hostInfo -and $Process.hostInfo.explicitService) { $Process.hostInfo.explicitService } else { '无' }), @($Process.hostedServices).Count, ((@($Process.hostedServices) | ForEach-Object { '{0}[{1}]' -f $_.name, $_.grade }) -join ', ')))
        if ($Process.hostInfo -and @($Process.hostInfo.serviceDlls).Count -gt 0) { $lines.Add('    - ServiceDll：' + ((@($Process.hostInfo.serviceDlls) | Select-Object -First 6 | ForEach-Object { '`' + $_ + '`' }) -join '；')) }
    }
    elseif ($Process.hostType -eq 'rundll32') {
        $lines.Add(('  - rundll32 宿主 DLL：{0}；DLL 签名={1} / {2}；DLL 公司={3}' -f $(if ($Process.hostDll) { '`' + $Process.hostDll + '`' } else { '未解析' }), $(if ($Process.hostDllSignature) { $Process.hostDllSignature.status } else { '无' }), $(if ($Process.hostDllSignature) { $Process.hostDllSignature.signerOrg } else { '无' }), $(if ($Process.hostDllMeta) { $Process.hostDllMeta.company } else { '无' })))
    }
    elseif ($Process.hostType -eq 'dllhost' -and $Process.comInfo) {
        $lines.Add(('  - COM 激活：CLSID={0}；名称={1}；服务器={2}' -f $Process.comInfo.clsid, $Process.comInfo.name, (Truncate-Text $Process.comInfo.server 240)))
    }
    $lines.Add('  - 网络端口：' + (Get-NetworkSummaryLine $Process.network))
    $lines.Add('  - 直接触发源：' + (Get-TriggerText $Process.directTriggers 6))
    $lines.Add('  - 继承触发源：' + (Get-TriggerText $Process.inheritedTriggers 6))
    if ($Process.orphanClues.Count -gt 0) { $lines.Add('  - 孤儿/时间窗线索：' + ($Process.orphanClues -join '；')) }
    elseif ($Process.isOrphan) { $lines.Add('  - 孤儿/时间窗线索：父进程已退出（未找到同时间窗线索）') }
    else { $lines.Add('  - 孤儿/时间窗线索：父进程仍在') }
    $lines.Add('  - 分级理由：' + ($Process.gradeReasons -join '；'))
    $lines.Add('  - 用途：' + $Process.purpose)
    $lines.Add('  - 关闭/排查指引：' + $Process.closeGuide)
    return $lines
}

function Get-ServiceDetailLines {
    param($Service)
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add(('- **{0}**（{1}） — {2}（{3}）' -f $Service.name, $Service.displayName, $Service.grade, $(if ($Service.grade -eq 'S5') { '疑似冗余/残留/待核验' } else { '服务' })))
    $lines.Add(('  - 状态/启动：{0} / {1}；类型：{2}；PID：{3}；内存：{4} MB；CPU 累计：{5} 秒' -f $Service.state, $Service.startMode, $Service.serviceType, $Service.pid, $(if ($null -ne $Service.memoryMB) { $Service.memoryMB } else { '未知' }), $(if ($null -ne $Service.cpuSec) { $Service.cpuSec } else { '未知' })))
    $lines.Add('  - 二进制：primary=`' + (Truncate-Text $Service.primaryPath 360) + '`；exe=`' + (Truncate-Text $Service.exePath 300) + '`；ServiceDll=`' + (Truncate-Text $Service.serviceDll 300) + '`；存在=' + $Service.binaryExists)
    $lines.Add(('  - 数字签名：{0}；签发者：{1}；校验来源：{2}' -f $Service.signatureStatus, $(if ($Service.signerOrg) { $Service.signerOrg } else { '无' }), $(if ($Service.signature) { $Service.signature.source } else { '无' })))
    $lines.Add(('  - 归属：family={0}；vendor={1}；company={2}；product={3}' -f $Service.familyName, $Service.vendor, $(if ($Service.company) { $Service.company } else { '无' }), $(if ($Service.product) { $Service.product } else { '无' })))
    $lines.Add('  - 描述：' + $(if ($Service.description) { Truncate-Text $Service.description 300 } else { '（无描述）' }))
    $lines.Add('  - 依赖：' + $(if (@($Service.dependencies).Count -gt 0) { (@($Service.dependencies) -join ', ') } else { '无' }))
    $lines.Add('  - 被依赖：' + $(if (@($Service.dependentServices).Count -gt 0) { (@($Service.dependentServices) -join ', ') } else { '无' }))
    $lines.Add(('  - 目录特征：{0}；目录创建时间（UTC）：{1}；账户：{2}' -f $(if ($Service.installDir) { $Service.installDir } else { '未知' }), $(if ($Service.dirCreatedUtc) { $Service.dirCreatedUtc } else { '未知' }), $(if ($Service.account) { $Service.account } else { '未知' })))
    $lines.Add('  - 分级理由：' + (@($Service.gradeReasons) -join '；'))
    $lines.Add('  - 用途判断：' + $Service.purpose)
    $lines.Add('  - 排查/管理建议：' + $Service.closeGuide)
    return $lines
}

function Get-ProcessGradeLabel {
    param([string]$Grade)
    switch ($Grade) {
        'L1' { return '系统内核与关键基石' }
        'L2' { return '硬件驱动与安全底座' }
        'L3' { return '当前主动使用与运行时依赖' }
        'L4' { return '后台常驻助手、自动更新与遥测组件' }
        'L5' { return '疑似冗余/孤立残留/无签名或未知来源' }
        default { return '未分级' }
    }
}

function Get-ServiceGradeLabel {
    param([string]$Grade)
    switch ($Grade) {
        'S1' { return 'Windows 核心系统服务' }
        'S2' { return '硬件与厂商底层支撑服务' }
        'S3' { return 'Windows 可选功能与按需系统组件' }
        'S4' { return '第三方已安装软件的伴生后台服务' }
        'S5' { return '疑似冗余/残留/高疑点未知第三方服务' }
        default { return '未分级' }
    }
}

# ---------- 计划任务追源（T1-T5）：状态/结果/触发/分级/展示辅助 ----------
$script:WrapperHostKinds = @('cmd.exe', 'powershell.exe', 'pwsh.exe', 'mshta.exe', 'rundll32.exe', 'wscript.exe', 'cscript.exe', 'regsvr32.exe')

function Get-TaskStateText {
    param($State)
    $n = 0
    try { $n = [int]$State } catch { return ('Unknown(' + [string]$State + ')') }
    switch ($n) {
        0 { return 'Unknown' }
        1 { return 'Disabled' }
        2 { return 'Queued' }
        3 { return 'Ready' }
        4 { return 'Running' }
        default { return ('Unknown(' + $n + ')') }
    }
}

function Get-TaskResultText {
    param($Code)
    if ($null -eq $Code) { return '无结果码' }
    $n = [int64]0
    try { $n = [int64]$Code } catch { return [string]$Code }
    $masked = $n -band ([int64]4294967295)
    $hex = ('{0:X8}' -f [uint32]$masked)
    switch ($n) {
        0 { return ('成功（0x{0}）' -f $hex) }
        267008 { return ('任务就绪（0x{0}）' -f $hex) }
        267009 { return ('正在运行（0x{0}）' -f $hex) }
        267010 { return ('任务已禁用（0x{0}）' -f $hex) }
        267011 { return ('任务尚未运行（0x{0}）' -f $hex) }
        267012 { return ('没有更多运行（0x{0}）' -f $hex) }
        267013 { return ('任务未计划（0x{0}）' -f $hex) }
        267014 { return ('任务被终止（0x{0}）' -f $hex) }
        267015 { return ('没有有效触发器（0x{0}）' -f $hex) }
        default {
            if ($n -lt 0 -or $n -gt 267000) { return ('异常/错误（0x{0}）' -f $hex) }
            return ('结果码 0x{0}' -f $hex)
        }
    }
}

function Get-TaskGradeLabel {
    param([string]$Grade)
    switch ($Grade) {
        'T1' { return 'Windows 核心系统计划任务' }
        'T2' { return '硬件驱动与安全底座维护任务' }
        'T3' { return '已知软件常规更新与维护任务' }
        'T4' { return '第三方高频唤醒/隐蔽后台拉起器' }
        'T5' { return '疑似僵尸残留/失效目标/高疑点未知计划任务' }
        default { return '未分级' }
    }
}

function Get-TaskTriggerShortName {
    param([string]$Kind)
    switch ($Kind) {
        'EventTrigger' { return '事件触发' }
        'TimeTrigger' { return '定时触发' }
        'CalendarTrigger' { return '日历触发' }
        'IdleTrigger' { return '空闲触发' }
        'RegistrationTrigger' { return '注册触发' }
        'BootTrigger' { return '启动触发' }
        'LogonTrigger' { return '登录触发' }
        'SessionStateChangeTrigger' { return '会话状态变化触发' }
        'ComHandlerAction' { return 'COM 处理程序' }
        default { return [string]$Kind }
    }
}

function Get-IsoDurationSeconds {
    param([string]$Iso)
    if ([string]::IsNullOrWhiteSpace($Iso)) { return $null }
    if ($Iso -match '(?i)^P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+(?:\.\d+)?)S)?)?$') {
        $total = 0.0
        if ($Matches[1]) { $total += [double]$Matches[1] * 604800.0 }
        if ($Matches[2]) { $total += [double]$Matches[2] * 86400.0 }
        if ($Matches[3]) { $total += [double]$Matches[3] * 3600.0 }
        if ($Matches[4]) { $total += [double]$Matches[4] * 60.0 }
        if ($Matches[5]) { $total += [double]$Matches[5] }
        return $total
    }
    return $null
}

function Test-UnusualTaskTargetPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    $p = $Path.Trim().Trim('"')
    if ($p -match '(?i)^[A-Z]:\\') {
        if ($p -notmatch '(?i)^[A-Z]:\\(Windows|Program Files|Program Files \(x86\)|ProgramData|Users)\\') { return $true }
    }
    return $false
}

function Get-TaskTriggerTraits {
    param($Triggers)
    $wake = New-Object System.Collections.Generic.List[string]
    $kinds = New-Object System.Collections.Generic.List[string]
    $minRep = $null
    $firstDelay = ''
    $enabledCount = 0
    $wakeKinds = @('LogonTrigger', 'SessionStateChangeTrigger', 'IdleTrigger', 'BootTrigger', 'EventTrigger', 'RegistrationTrigger')
    foreach ($tg in @($Triggers)) {
        if ($null -eq $tg) { continue }
        $k = [string]$tg.kind
        if ($k -and -not ($kinds -contains $k)) { $kinds.Add($k) }
        if ($null -ne $tg.enabled -and -not [bool]$tg.enabled) { continue }
        $enabledCount++
        if (-not $firstDelay -and $tg.delay) { $firstDelay = [string]$tg.delay }
        if ($wakeKinds -contains $k) {
            $txt = [string]$tg.human
            if (-not $txt) {
                if ($k -eq 'LogonTrigger') { $txt = '用户登录时拉起' }
                elseif ($k -eq 'SessionStateChangeTrigger') { $txt = '锁屏/解锁/远程连接等会话状态变化时触发' }
                elseif ($k -eq 'IdleTrigger') { $txt = '电脑空闲时唤醒' }
                elseif ($k -eq 'BootTrigger') { $txt = '开机时拉起' }
                elseif ($k -eq 'EventTrigger') { $txt = '事件触发拉起' }
                elseif ($k -eq 'RegistrationTrigger') { $txt = '任务注册时触发' }
            }
            if ($txt -and -not ($wake -contains $txt)) { $wake.Add($txt) }
        }
        $rep = [string]$tg.repetitionInterval
        if ($rep) {
            $sec = Get-IsoDurationSeconds $rep
            if ($null -ne $sec -and ($null -eq $minRep -or $sec -lt $minRep)) { $minRep = $sec }
        }
    }
    $highFreq = ($null -ne $minRep -and $minRep -gt 0 -and $minRep -le 7200.0)
    return [pscustomobject]@{
        kinds = $kinds.ToArray(); wakeReasons = $wake.ToArray(); minRepSec = $minRep; highFreq = $highFreq
        firstDelay = $firstDelay; enabledTriggerCount = $enabledCount
    }
}

function Get-TaskClassification {
    param($Task)
    $reasons = New-Object System.Collections.Generic.List[string]
    if ($Task.parseError) {
        $reasons.Add('任务 XML 解析失败：' + [string]$Task.parseError)
        return [pscustomobject]@{ grade = 'T5'; reasons = $reasons.ToArray() }
    }
    $actions = @($Task.actions)
    if ($actions.Count -eq 0) {
        $reasons.Add('任务没有任何动作（空定义/无效任务）')
        return [pscustomobject]@{ grade = 'T5'; reasons = $reasons.ToArray() }
    }
    if ($Task.isMicrosoftWindowsPath) {
        $reasons.Add('位于 \Microsoft\Windows\ 原生系统任务路径（微软随 Windows 提供的维护/更新/遥测任务，折叠汇总）')
        return [pscustomobject]@{ grade = 'T1'; reasons = $reasons.ToArray() }
    }
    $profiles = @($Task.targetProfiles)
    $existing = @($profiles | Where-Object { $_.exists })
    $missing = @($profiles | Where-Object { -not $_.exists })
    $binTargets = @($profiles | Where-Object { -not $_.isScript })
    $scriptTargets = @($profiles | Where-Object { $_.isScript })
    $invalidBin = @($binTargets | Where-Object { -not $_.isValidSignature })
    $tempTargets = @($profiles | Where-Object { [string]$_.path -match $script:TempLikeRegex })
    $wrapperActions = @($actions | Where-Object { $_.hostKind -and ($script:WrapperHostKinds -contains [string]$_.hostKind) })
    $wrapperUnresolved = @($wrapperActions | Where-Object { @($_.targets).Count -eq 0 })
    $comUnresolved = @($actions | Where-Object { $_.kind -eq 'ComHandler' -and $_.classId -and -not $_.comServer })
    $companyText = (@($Task.author, $Task.vendor, $Task.product, [string]$Task.description) + @($profiles | ForEach-Object { "$($_.company) $($_.product) $($_.signerOrg)" })) -join ' '
    $isKnown = Test-KnownVendorText $companyText
    $unusualTargets = @($profiles | Where-Object { Test-UnusualTaskTargetPath ([string]$_.path) })

    # ---- T5：失效目标 / 僵尸残留 / 高疑点未知 ----
    $t5 = New-Object System.Collections.Generic.List[string]
    if ($wrapperUnresolved.Count -gt 0) {
        $hosts = (@($wrapperActions | ForEach-Object { [string]$_.hostKind }) | Select-Object -Unique) -join ', '
        $t5.Add('使用套壳宿主（' + $hosts + '）但未能剥离出真实目标程序')
    }
    if ($comUnresolved.Count -gt 0) { $t5.Add('COM Handler 未能在注册表解析到 InprocServer32/LocalServer32 服务器') }
    if ($profiles.Count -eq 0) { $t5.Add('任务动作未解析出任何目标程序路径') }
    elseif ($existing.Count -eq 0) { $t5.Add('所有目标文件已不存在（疑似软件卸载后的僵尸残留任务）') }
    elseif ($missing.Count -gt 0) {
        $missingText = (@($missing | ForEach-Object { [string]$_.path }) -join '；')
        $t5.Add(('部分目标文件不存在（{0}/{1}）：{2}' -f $missing.Count, $profiles.Count, $missingText))
    }
    if ($tempTargets.Count -gt 0) {
        $tempText = (@($tempTargets | ForEach-Object { [string]$_.path }) -join '；')
        $t5.Add('目标位于临时/下载/公共目录：' + $tempText)
    }
    if ($wrapperActions.Count -gt 0 -and $Task.hiddenHint -and -not $isKnown) { $t5.Add('隐藏窗口套壳执行且厂商归属未知') }
    if ($invalidBin.Count -gt 0) {
        $badText = (@($invalidBin | ForEach-Object { '{0}（{1}）' -f [string]$_.path, [string]$_.signatureStatus }) -join '；')
        $t5.Add('目标二进制数字签名未通过：' + $badText)
    }
    if ($scriptTargets.Count -gt 0 -and $binTargets.Count -eq 0 -and -not $isKnown) {
        $t5.Add('脚本型目标且无法从任务/发布者确认软件归属（脚本文件本身没有 Authenticode 可执行签名）')
    }
    if ($unusualTargets.Count -gt 0 -and -not $isKnown) {
        $uText = (@($unusualTargets | ForEach-Object { [string]$_.path }) -join '；')
        $t5.Add('目标位于非常规目录且归属未知：' + $uText)
    }
    if ($t5.Count -gt 0) {
        foreach ($r in $t5) { $reasons.Add($r) }
        return [pscustomobject]@{ grade = 'T5'; reasons = $reasons.ToArray() }
    }

    # ---- T2：硬件/安全底座维护 ----
    $isHw = @($profiles | Where-Object { $_.isHardware }).Count -gt 0
    $isSec = @($profiles | Where-Object { $_.isSecurity }).Count -gt 0
    if ($isSec) {
        $reasons.Add('合法安全软件官方维护任务（厂商：' + [string]$Task.vendor + '）')
        return [pscustomobject]@{ grade = 'T2'; reasons = $reasons.ToArray() }
    }
    if ($isHw) {
        $reasons.Add('硬件/驱动/OEM 厂商官方维护任务（厂商：' + [string]$Task.vendor + '）')
        return [pscustomobject]@{ grade = 'T2'; reasons = $reasons.ToArray() }
    }

    # ---- T4：第三方高频唤醒/隐蔽后台拉起器 ----
    $traits = Get-TaskTriggerTraits $Task.triggers
    $wake = New-Object System.Collections.Generic.List[string]
    foreach ($w in @($traits.wakeReasons)) { $wake.Add([string]$w) }
    if ($traits.highFreq) {
        $wake.Add(('高频周期唤醒（最短重复间隔 {0} 秒）' -f [string]$traits.minRepSec))
    }
    if ([int]$traits.enabledTriggerCount -gt 1) { $wake.Add(('同时配置 {0} 个启用触发器' -f [int]$traits.enabledTriggerCount)) }
    if ($Task.hiddenHint) { $wake.Add('动作带隐藏窗口/后台执行参数') }
    if (@($Task.wrapperKinds).Count -gt 0) { $wake.Add('通过 ' + ((@($Task.wrapperKinds)) -join '、') + ' 套壳拉起') }
    if ($wake.Count -gt 0) {
        if (-not [bool]$Task.enabled) {
            $reasons.Add('任务当前为禁用状态（触发条件不会生效，暂不计入活跃唤醒器）；原始触发特征：' + ($wake -join '；'))
            return [pscustomobject]@{ grade = 'T3'; reasons = $reasons.ToArray() }
        }
        $reasons.Add('第三方软件触发型/高频唤醒任务：' + ($wake -join '；'))
        return [pscustomobject]@{ grade = 'T4'; reasons = $reasons.ToArray() }
    }
    $reasons.Add('未发现登录/会话/空闲/事件触发、高频重复或隐藏启动特征，按常规低频维护任务处理')
    return [pscustomobject]@{ grade = 'T3'; reasons = $reasons.ToArray() }
}

function Get-TaskCloseGuide {
    param($Task)
    $loc = '任务计划程序（taskschd.msc）→ 任务计划程序库 → ' + [string]$Task.path
    switch ($Task.grade) {
        'T1' { return 'Windows 原生系统任务，属于系统维护/更新/遥测机制；一般无需处理。仅当确认某项确实不需要时，由用户在任务计划程序中自行查看。' }
        'T2' { return '硬件/安全厂商官方维护任务；如需调整，先在对应硬件/安全软件设置中关闭自动维护或更新功能。如需定位：' + $loc + '（只读查看）。' }
        'T3' { return '软件常规更新/维护任务；可在该软件自身的设置中关闭自动更新/后台维护。如需定位：' + $loc + '（只读查看）。' }
        'T4' { return '这是会在登录/解锁/空闲/事件或周期触发时后台拉起软件的任务。请到该软件自身设置中关闭「开机自启/后台运行/自动更新/计划任务」相关开关；也可先只读确认：' + $loc + '。任何禁用、删除或修改操作都需另行确认（走 ops-change-safety 流程）。' }
        default { return '高疑点/残留任务，先保留现场并核对目标路径、签名与 XML 证据；如需禁用/删除，必须另行确认（走 ops-change-safety 流程）。' }
    }
}

function Format-TaskActionText {
    param($Action)
    if ($Action.kind -eq 'ComHandler') { return [string]$Action.command }
    $t = [string]$Action.command
    if (@($Action.targets).Count -gt 0) { $t += '  → 实际目标：' + ((@($Action.targets)) -join '、') }
    return $t
}

function Get-TaskTargetSignatureSummary {
    param($Task)
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($p in @($Task.targetProfiles)) {
        if (-not $p.path) { continue }
        $sigTxt = ''
        if ($p.isScript) { $sigTxt = '脚本文件（无 Authenticode 可执行签名）' }
        elseif ($p.signatureStatus) {
            $sigTxt = [string]$p.signatureStatus
            if ($p.signerOrg) { $sigTxt += '/' + [string]$p.signerOrg }
        }
        else { $sigTxt = '未知' }
        $parts.Add(('{0} [存在={1}；签名={2}]' -f [string]$p.path, [bool]$p.exists, $sigTxt)) | Out-Null
    }
    if ($parts.Count -eq 0) { return '（未解析出目标）' }
    return ($parts.ToArray() -join '；')
}

function ConvertTo-TaskOut {
    param($Task, [bool]$IncludeXml = $false)
    $trOut = @()
    foreach ($tg in @($Task.triggers)) {
        if ($null -eq $tg) { continue }
        $trOut += [pscustomobject]@{
            kind = [string]$tg.kind; enabled = [bool]$tg.enabled; delay = [string]$tg.delay
            startBoundary = [string]$tg.startBoundary; endBoundary = [string]$tg.endBoundary
            repetitionInterval = [string]$tg.repetitionInterval; repetitionDuration = [string]$tg.repetitionDuration
            userId = [string]$tg.userId; stateChange = [string]$tg.stateChange
            eventLog = [string]$tg.eventLog; eventId = [string]$tg.eventId; human = [string]$tg.human
        }
    }
    $acOut = @()
    foreach ($ac in @($Task.actions)) {
        if ($null -eq $ac) { continue }
        $acOut += [pscustomobject]@{
            kind = [string]$ac.kind; path = [string]$ac.path; arguments = [string]$ac.arguments
            workingDirectory = [string]$ac.workingDirectory; classId = [string]$ac.classId
            comServer = [string]$ac.comServer; command = [string]$ac.command; targets = @($ac.targets)
            hostKind = [string]$ac.hostKind; hiddenHint = [bool]$ac.hiddenHint; human = (Format-TaskActionText $ac)
        }
    }
    $tpOut = @()
    foreach ($p in @($Task.targetProfiles)) {
        if ($null -eq $p) { continue }
        $tpOut += [pscustomobject]@{
            path = [string]$p.path; exists = [bool]$p.exists; signatureStatus = [string]$p.signatureStatus
            signerOrg = [string]$p.signerOrg; company = [string]$p.company; product = [string]$p.product
            isValidSignature = [bool]$p.isValidSignature; isMicrosoft = [bool]$p.isMicrosoft
            isKnownVendor = [bool]$p.isKnownVendor; isScript = [bool]$p.isScript
        }
    }
    $principalOut = $null
    if ($null -ne $Task.principal) {
        $principalOut = [pscustomobject]@{
            userId = [string]$Task.principal.userId; groupId = [string]$Task.principal.groupId
            logonType = [string]$Task.principal.logonType; runLevel = [string]$Task.principal.runLevel
        }
    }
    return [pscustomobject]@{
        taskPath = [string]$Task.path; taskName = [string]$Task.name; state = [string]$Task.state; stateNum = [int]$Task.stateNum
        enabled = [bool]$Task.enabled; isMicrosoftPath = [bool]$Task.isMicrosoftPath; isMicrosoftWindowsPath = [bool]$Task.isMicrosoftWindowsPath
        author = [string]$Task.author; description = [string]$Task.description; principal = $principalOut
        lastRunTime = [string]$Task.lastRunTime; nextRunTime = [string]$Task.nextRunTime
        lastTaskResult = $Task.lastTaskResult; lastTaskResultText = [string]$Task.lastTaskResultText
        grade = [string]$Task.grade; gradeLabel = [string]$Task.gradeLabel; gradeReasons = @($Task.gradeReasons)
        vendor = [string]$Task.vendor; familyName = [string]$Task.familyName; familyKey = [string]$Task.familyKey
        product = [string]$Task.product; purpose = [string]$Task.purpose
        triggers = $trOut; triggerHuman = @($Task.triggerHuman); triggerKinds = @($Task.triggerKinds)
        actions = $acOut; targets = $tpOut
        silentHints = @($Task.silentHints); hiddenHint = [bool]$Task.hiddenHint; wrapperKinds = @($Task.wrapperKinds)
        activeProcesses = @($Task.activeProcesses); activeServices = @($Task.activeServices); activeSummary = [string]$Task.activeSummary
        closeGuide = [string]$Task.closeGuide; parseError = [string]$Task.parseError
        xml = $(if ($IncludeXml) { [string]$Task.xml } else { $null })
    }
}

function Get-TaskDetailLines {
    param($Task, [switch]$FullEvidence)
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add(('- **{0}** — `{1}`；状态 {2}；厂商归属 {3}' -f $Task.name, $Task.path, $Task.state, $Task.familyName))
    $lines.Add(('  - 上次运行：{0}；下次运行：{1}；上次结果：{2}' -f $(if ($Task.lastRunTime) { $Task.lastRunTime } else { '未知' }), $(if ($Task.nextRunTime) { $Task.nextRunTime } else { '未知' }), $Task.lastTaskResultText))
    $principalText = '未标注'
    if ($null -ne $Task.principal) {
        $uid = if ($Task.principal.userId) { $Task.principal.userId } elseif ($Task.principal.groupId) { $Task.principal.groupId } else { '未标注' }
        $lt = if ($Task.principal.logonType) { $Task.principal.logonType } else { '未标注' }
        $rl = if ($Task.principal.runLevel) { $Task.principal.runLevel } else { '未标注' }
        $principalText = ('账户 {0}；登录类型 {1}；运行级别 {2}' -f $uid, $lt, $rl)
    }
    $lines.Add('  - 运行身份：' + $principalText + '；作者：' + $(if ($Task.author) { [string]$Task.author } else { '未标注' }))
    $lines.Add('  - 人话触发：' + $(if (@($Task.triggerHuman).Count -gt 0) { (@($Task.triggerHuman) -join '；') } else { '无触发器（仅手动/按需运行）' }))
    $actLines = @()
    foreach ($ac in @($Task.actions)) { $actLines += (Format-TaskActionText $ac) }
    $lines.Add('  - 动作：' + $(if ($actLines.Count -gt 0) { ($actLines -join '；') } else { '无' }))
    $lines.Add('  - 原始动作参数：' + $(if (@($Task.actions).Count -gt 0) { ((@($Task.actions | ForEach-Object { '{0} {1} {2}' -f $_.path, $_.arguments, $_.workingDirectory })) -join ' | ') } else { '无' }))
    $lines.Add('  - 静默/隐藏参数：' + $(if (@($Task.silentHints).Count -gt 0) { (@($Task.silentHints) -join '、') } else { '未识别到常见静默参数' }) + $(if ($Task.hiddenHint) { '；隐藏窗口提示=True' } else { '；隐藏窗口提示=False' }))
    $lines.Add('  - 目标与签名：' + (Get-TaskTargetSignatureSummary $Task))
    $lines.Add('  - 当前激活关联：' + [string]$Task.activeSummary)
    $lines.Add('  - 分级理由：' + ((@($Task.gradeReasons)) -join '；'))
    $lines.Add('  - 人话版关闭指引：' + [string]$Task.closeGuide)
    if ($FullEvidence) {
        $lines.Add('  - 原始命令（Exec 路径+参数）：')
        foreach ($ac in @($Task.actions)) { $lines.Add('    - ' + [string]$ac.kind + '：' + [string]$ac.command) }
        $lines.Add('  - 完整任务 XML：')
        $lines.Add('    ```xml')
        $xml = [string]$Task.xml
        $xmlShow = Truncate-Text $xml 16000
        foreach ($xl in ($xmlShow -split "`r?`n")) { $lines.Add('    ' + $xl) }
        $lines.Add('    ```')
    }
    return $lines
}

# ---------- 采集：进程快照 ----------
$mainError = $null
try {
    $script:MetaCache = @{}
    $script:DirMetaCache = @{}
    $script:PathProfileCache = @{}

    if (-not (Test-Path -LiteralPath $script:HelperPath -PathType Leaf)) {
        throw "找不到原生辅助源码：$($script:HelperPath)"
    }
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        Add-Type -Path $script:HelperPath -ReferencedAssemblies 'System.Xml.dll' -ErrorAction Stop
    }
    catch {
        throw ('加载只读原生辅助失败：' + $_.Exception.Message)
    }
    $script:Timings['addTypeMs'] = $sw.ElapsedMilliseconds

    $isAdmin = $false
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch { }
    if (-not $isAdmin) { Add-BlindSpot '普通权限运行：受保护进程（尤其是系统/安全进程）的命令行、路径、签名可能不完整；管理员权限下会自动补充。' }

    $sw.Restart()
    $nativeProcesses = @([OpsWinProvenance.Native]::SnapshotProcesses())
    $script:Timings['processSnapshotMs'] = $sw.ElapsedMilliseconds

    $sw.Restart()
    $dotNetProcesses = @{}
    try {
        foreach ($gp in @(Get-Process -ErrorAction SilentlyContinue)) {
            $dotNetProcesses[[int]$gp.Id] = $gp
        }
    }
    catch { Add-BlindSpot ('Get-Process 部分失败：' + $_.Exception.Message) }

    $wmiByPid = @{}
    $wmiProcesses = @()
    try {
        $wmiProcesses = @(Get-CimInstance -ClassName Win32_Process -Property ProcessId,ParentProcessId,Name,ExecutablePath,CommandLine,CreationDate -ErrorAction Stop)
        foreach ($wp in $wmiProcesses) { $wmiByPid[[int]$wp.ProcessId] = $wp }
    }
    catch { Add-BlindSpot ('Win32_Process 查询失败（命令行/CreationDate 可能缺失）：' + $_.Exception.Message) }
    $script:Timings['processEnrichMs'] = $sw.ElapsedMilliseconds

    $foregroundPid = 0
    try { $foregroundPid = [OpsWinProvenance.Native]::GetForegroundPid() } catch { Add-BlindSpot ('无法读取前台窗口 PID：' + $_.Exception.Message) }
    $visiblePidList = @()
    try { $visiblePidList = @([OpsWinProvenance.Native]::GetVisibleWindowPids()) } catch { Add-BlindSpot ('无法枚举可见窗口：' + $_.Exception.Message) }
    $visiblePidSet = @{}
    foreach ($vp in $visiblePidList) { $visiblePidSet[[int]$vp] = $true }
    $foregroundPidSet = @{}
    if ($foregroundPid -gt 0) { $foregroundPidSet[[int]$foregroundPid] = $true }

    $processList = New-Object System.Collections.Generic.List[object]
    $processMap = @{}
    $noCommandLine = 0
    foreach ($np in $nativeProcesses) {
        $procId = [int]$np.Pid
        $wp = $null
        if ($wmiByPid.ContainsKey($procId)) { $wp = $wmiByPid[$procId] }
        $gp = $null
        if ($dotNetProcesses.ContainsKey($procId)) { $gp = $dotNetProcesses[$procId] }
        $path = ''
        if ($np.Path) { $path = Normalize-WinPath ([string]$np.Path) }
        if (-not $path -and $null -ne $wp -and $wp.ExecutablePath) { $path = Normalize-WinPath ([string]$wp.ExecutablePath) }
        if (-not $path) { $path = '' }
        $cmd = ''
        if ($null -ne $wp -and $wp.CommandLine) { $cmd = [string]$wp.CommandLine }
        if (-not $cmd) { $noCommandLine++ }
        $name = [string]$np.Name
        if (-not $name -and $null -ne $wp -and $wp.Name) { $name = [string]$wp.Name }
        if (-not $name) { $name = "(PID $procId)" }
        $parentPid = [int]$np.ParentPid
        if ($parentPid -eq 0 -and $null -ne $wp -and $wp.ParentProcessId) { $parentPid = [int]$wp.ParentProcessId }
        $cpuSec = [math]::Round([double]$np.CpuSec, 3); $memMB = $null; $privateMB = $null; $sessionId = $null; $mainWindow = ''
        if ($null -ne $gp) {
            try { if ($null -ne $gp.WorkingSet64) { $memMB = [math]::Round([double]$gp.WorkingSet64 / 1MB, 2) } } catch { }
            try { if ($null -ne $gp.PrivateMemorySize64) { $privateMB = [math]::Round([double]$gp.PrivateMemorySize64 / 1MB, 2) } } catch { }
            try { if ($null -ne $gp.SessionId) { $sessionId = [int]$gp.SessionId } } catch { }
        }
        $startUtc = Get-ProcessStartTimeUtc $wp $gp
        $proc = [pscustomobject]@{
            pid = $procId; parentPid = $parentPid; name = $name; path = $path; cmdline = $cmd; startUtc = $startUtc
            cpuSec = $cpuSec; memoryMB = $memMB; privateMB = $privateMB; sessionId = $sessionId; threads = [int]$np.Threads; mainWindowTitle = $mainWindow
            hasVisibleWindow = $visiblePidSet.ContainsKey($procId); isForeground = $foregroundPidSet.ContainsKey($procId)
            inActiveTree = $false; familyActive = $false; parentChain = @(); parentMissing = $false; orphan = $false; orphanClues = @()
            isDevRuntime = [bool]($name -match $script:DevRuntimeRegex)
            hostType = ''; hostDll = ''; hostDllPath = ''; hostInfo = $null; comInfo = $null
            signature = $null; hostDllSignature = $null; hostDllMeta = $null; meta = $null; installDir = ''; dirCreatedUtc = ''
            familyKey = ''; familyName = ''; vendor = ''; product = ''; company = ''; signerOrg = ''
            isMicrosoft = $false; isValidSignature = $false; isKnownVendor = $false; isHardware = $false; isSecurity = $false
            hostedServices = (New-Object System.Collections.Generic.List[object]); directTriggers = New-Object System.Collections.Generic.List[object]; inheritedTriggers = @(); allTriggers = @()
            network = [pscustomobject]@{ listening = @(); outbound = @(); externalOutbound = @(); listeningCount = 0; outboundCount = 0; externalOutboundCount = 0; totalSockets = 0; truncated = $false }
            grade = ''; gradeLabel = ''; gradeReasons = @(); purpose = ''; closeGuide = ''
        }
        $processList.Add($proc) | Out-Null
        $processMap[$procId] = $proc
    }
    if ($noCommandLine -gt 0) { Add-BlindSpot ("有 {0} 个进程未取得命令行（普通权限或进程已退出/受保护）。" -f $noCommandLine) }
    $script:Timings['processObjectMs'] = $sw.ElapsedMilliseconds

    # ---------- 采集：服务（注册表配置 + ServiceController 名称/显示名 + SCM PID/状态） ----------
    $sw.Restart()
    $serviceRegs = @([OpsWinProvenance.Native]::GetServiceRegistrations())
    $controllerByName = @{}
    try {
        Add-Type -AssemblyName System.ServiceProcess -ErrorAction Stop
        foreach ($c in @([System.ServiceProcess.ServiceController]::GetServices())) {
            try { $controllerByName[$c.ServiceName] = [pscustomobject]@{ displayName = (Get-CleanText $c.DisplayName); stateText = [string]$c.Status; typeText = [string]$c.ServiceType } } catch { }
            try { $c.Dispose() } catch { }
        }
        foreach ($c in @([System.ServiceProcess.ServiceController]::GetDevices())) {
            try { $controllerByName[$c.ServiceName] = [pscustomobject]@{ displayName = (Get-CleanText $c.DisplayName); stateText = [string]$c.Status; typeText = [string]$c.ServiceType } } catch { }
            try { $c.Dispose() } catch { }
        }
    }
    catch { Add-BlindSpot ('ServiceController 枚举部分失败：' + $_.Exception.Message) }
    $statusMap = @{}
    try {
        $serviceNames = @($serviceRegs | ForEach-Object { $_.Name } | Where-Object { $_ } | Sort-Object -Unique)
        foreach ($sr in @([OpsWinProvenance.Native]::GetServiceStatuses([string[]]$serviceNames))) { $statusMap[[string]$sr.Name] = $sr }
    }
    catch { Add-BlindSpot ('SCM 服务状态查询失败：' + $_.Exception.Message) }
    $script:Timings['serviceEnumerateMs'] = $sw.ElapsedMilliseconds

    $svcData = New-Object System.Collections.Generic.List[object]
    $svcByName = @{}
    $svcDllRefs = New-Object System.Collections.Generic.List[string]
    $stateFallbackMap = @{ 'Stopped'=1; 'StartPending'=2; 'StopPending'=3; 'Running'=4; 'ContinuePending'=5; 'PausePending'=6; 'Paused'=7 }
    foreach ($reg in $serviceRegs) {
        $svcName = [string]$reg.Name
        $ctl = $null
        if ($controllerByName.ContainsKey($svcName)) { $ctl = $controllerByName[$svcName] }
        $st = $null
        if ($statusMap.ContainsKey($svcName)) { $st = $statusMap[$svcName] }
        $stateNum = 0
        if ($null -ne $st -and $st.State -gt 0) { $stateNum = [int]$st.State }
        elseif ($null -ne $ctl -and $stateFallbackMap.ContainsKey([string]$ctl.stateText)) { $stateNum = [int]$stateFallbackMap[[string]$ctl.stateText] }
        $display = ''
        if ($null -ne $ctl -and $ctl.displayName) { $display = $ctl.displayName }
        if (-not $display) { $display = [string]$reg.DisplayName }
        if ($display.StartsWith('@')) { $display = [OpsWinProvenance.Native]::ResolveIndirect($display) }
        if (-not $display) { $display = $svcName }
        $rawType = [int]$reg.RawType
        if ($rawType -eq 0 -and $null -ne $st) { $rawType = [int]$st.RawType }
        if ($rawType -eq 0 -and $null -eq $st -and $null -eq $ctl) { continue }
        $typeText = Get-ServiceTypeText $rawType $(if ($ctl) { $ctl.typeText } else { '' })
        $imagePath = [string]$reg.ImagePath
        $exePath = Get-CommandExecutablePath $imagePath
        $dllPath = ''
        if ($reg.ServiceDll) { $dllPath = Normalize-WinPath ([string]$reg.ServiceDll) }
        $isHost = ($typeText -eq 'Win32ShareProcess' -or ($exePath -and ([IO.Path]::GetFileName($exePath) -ieq 'svchost.exe')))
        $primary = $exePath
        if ($isHost -and $dllPath) { $primary = $dllPath }
        $primary = Normalize-WinPath $primary
        $exists = $false
        if ($primary) { try { $exists = Test-Path -LiteralPath $primary -PathType Leaf -ErrorAction Stop } catch { $exists = $false } }
        $depArr = @($reg.Dependencies | Where-Object { $_ -and -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() } | Select-Object -Unique)
        $svc = [pscustomobject]@{
            name = $svcName; displayName = $display; description = [string]$reg.Description; imagePath = $imagePath; exePath = $exePath; serviceDll = $dllPath; primaryPath = $primary
            binaryExists = $exists; account = [string]$reg.Account; rawType = $rawType; serviceType = $typeText; startType = [int]$reg.StartType
            delayedAutoStart = [bool]$reg.DelayedAutoStart; startMode = (Get-StartModeText ([int]$reg.StartType) ([bool]$reg.DelayedAutoStart))
            state = (Get-ServiceStateText $stateNum); stateNum = $stateNum; pid = $(if ($null -ne $st) { [int]$st.Pid } else { 0 }); exitCode = $(if ($null -ne $st) { [int]$st.ExitCode } else { $null })
            dependencies = $depArr; dependentServices = @(); signature = $null; exeSignature = $null; meta = $null; company = ''; product = ''; signerOrg = ''
            isMicrosoft = $false; isValidSignature = $false; isKnownVendor = $false; isHardware = $false; isSecurity = $false; installDir = ''; dirCreatedUtc = ''; familyKey = ''; familyName = ''; vendor = ''
            grade = ''; gradeReasons = @(); purpose = ''; closeGuide = ''; memoryMB = $null; cpuSec = $null; descriptionResolved = $false
        }
        $svcData.Add($svc) | Out-Null
        $svcByName[$svcName] = $svc
        if ($exePath) { $svcDllRefs.Add($exePath) }
        if ($dllPath) { $svcDllRefs.Add($dllPath) }
    }
    $depMap = @{}
    foreach ($svc in $svcData) {
        foreach ($d in $svc.dependencies) {
            if (-not $d) { continue }
            if (-not $depMap.ContainsKey($d)) { $depMap[$d] = New-Object System.Collections.Generic.List[string] }
            if (-not $depMap[$d].Contains($svc.name)) { $depMap[$d].Add($svc.name) }
        }
    }
    foreach ($svc in $svcData) {
        $deps = @()
        if ($depMap.ContainsKey($svc.name)) { $deps = $depMap[$svc.name].ToArray() }
        $svc.dependentServices = $deps
    }

    # ---------- 采集：网络端口 ----------
    $sw.Restart()
    $netRows = @()
    if (-not $SkipNetwork) {
        try { $netRows = @([OpsWinProvenance.Native]::GetNetworkRows()) }
        catch { Add-BlindSpot ('网络端口表读取失败：' + $_.Exception.Message) }
    }
    else { Add-BlindSpot '按参数 SkipNetwork 跳过端口映射。' }
    $script:Timings['networkMs'] = $sw.ElapsedMilliseconds

    # ---------- 采集：Run/RunOnce 与启动文件夹 ----------
    $sw.Restart()
    $runTriggers = New-Object System.Collections.Generic.List[object]
    $runDefinitions = @(
        @{ Hive = 'HKLM'; View = '64-bit'; RegPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; DisplayPath = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' },
        @{ Hive = 'HKLM'; View = '64-bit'; RegPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce'; DisplayPath = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce' },
        @{ Hive = 'HKLM'; View = '32-bit'; RegPath = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; DisplayPath = 'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' },
        @{ Hive = 'HKLM'; View = '32-bit'; RegPath = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\RunOnce'; DisplayPath = 'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\RunOnce' },
        @{ Hive = 'HKCU'; View = '64-bit'; RegPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; DisplayPath = 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run' },
        @{ Hive = 'HKCU'; View = '64-bit'; RegPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'; DisplayPath = 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\RunOnce' },
        @{ Hive = 'HKCU'; View = '32-bit'; RegPath = 'HKCU:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; DisplayPath = 'HKEY_CURRENT_USER\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' },
        @{ Hive = 'HKCU'; View = '32-bit'; RegPath = 'HKCU:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\RunOnce'; DisplayPath = 'HKEY_CURRENT_USER\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\RunOnce' }
    )
    foreach ($def in $runDefinitions) {
        try {
            $key = Get-Item -LiteralPath $def.RegPath -ErrorAction SilentlyContinue
            if ($null -eq $key) { continue }
            foreach ($valueName in @($key.GetValueNames())) {
                if ([string]::IsNullOrWhiteSpace($valueName) -or $valueName -like 'PS*') { continue }
                $cmd = ''
                try { $cmd = [string]$key.GetValue($valueName, '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } catch { }
                if ([string]::IsNullOrWhiteSpace($cmd)) { continue }
                $runTriggers.Add([pscustomobject]@{ type = 'RegistryRun'; hive = $def.Hive; view = $def.View; keyPath = $def.DisplayPath; name = $valueName; command = $cmd; source = 'RegistryRun/RunOnce' }) | Out-Null
            }
        }
        catch { Add-BlindSpot ('读取 Run/RunOnce 失败：' + $def.DisplayPath + ' / ' + $_.Exception.Message) }
    }

    $startupEntries = New-Object System.Collections.Generic.List[object]
    $startupDirs = @(
        @{ Scope = 'User'; Path = (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup') },
        @{ Scope = 'AllUsers'; Path = (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Startup') }
    )
    $wsh = $null
    try { $wsh = New-Object -ComObject WScript.Shell } catch { Add-BlindSpot ('WScript.Shell 不可用，启动文件夹 .lnk 仅按文件名记录：' + $_.Exception.Message) }
    foreach ($sd in $startupDirs) {
        try {
            if (-not (Test-Path -LiteralPath $sd.Path -PathType Container)) { continue }
            foreach ($f in @(Get-ChildItem -LiteralPath $sd.Path -File -Force -ErrorAction SilentlyContinue)) {
                $target = ''; $argsText = ''; $cmd = ''
                if ($f.Extension -ieq '.lnk' -and $null -ne $wsh) {
                    try {
                        $sc = $wsh.CreateShortcut($f.FullName)
                        $target = [string]$sc.TargetPath
                        $argsText = [string]$sc.Arguments
                        if ($target) { $cmd = '"' + $target + '"' + $(if ($argsText) { ' ' + $argsText } else { '' }) }
                    }
                    catch { Add-BlindSpot ('读取启动快捷方式失败：' + $f.FullName + ' / ' + $_.Exception.Message) }
                }
                if (-not $cmd) { $cmd = $f.FullName }
                $startupEntries.Add([pscustomobject]@{ type = 'StartupFolder'; scope = $sd.Scope; folder = $sd.Path; name = $f.Name; target = $target; arguments = $argsText; command = $cmd; source = 'StartupFolder' }) | Out-Null
            }
        }
        catch { Add-BlindSpot ('读取启动文件夹失败：' + $sd.Path + ' / ' + $_.Exception.Message) }
    }
    $script:Timings['runStartupMs'] = $sw.ElapsedMilliseconds

    # ---------- 采集：全量计划任务（只读枚举 + XML 批量解析） ----------
    $taskItems = New-Object System.Collections.Generic.List[object]
    $scheduledTasks = New-Object System.Collections.Generic.List[object]
    $taskScanErrors = 0
    $taskAccessErrors = 0
    $nonMsEnabledTaskCount = 0
    if (-not $SkipScheduledTasks) {
        $sw.Restart()
        $xmlMeta = New-Object System.Collections.Generic.List[object]
        $scheduler = $null
        try {
            $scheduler = New-Object -ComObject Schedule.Service
            $scheduler.Connect()
            $script:TaskFolderStack = New-Object System.Collections.Generic.Stack[object]
            $script:TaskFolderStack.Push($scheduler.GetFolder('\'))
            while ($script:TaskFolderStack.Count -gt 0) {
                $folder = $script:TaskFolderStack.Pop()
                try {
                    $tasksInFolder = @($folder.GetTasks(1))
                    foreach ($t in $tasksInFolder) {
                        try {
                            $taskPath = [string]$t.Path
                            $xml = ''
                            try { $xml = [string]$t.Xml } catch { $taskAccessErrors++; if ($taskAccessErrors -le 3) { Add-BlindSpot ('计划任务 XML 读取失败（示例）：' + $_.Exception.Message) }; continue }
                            $stateNum = 0
                            try { $stateNum = [int]$t.State } catch { }
                            $enabled = $true
                            try { $enabled = [bool]$t.Enabled } catch { $enabled = ($stateNum -ne 1) }
                            if ($stateNum -eq 1) { $enabled = $false }
                            $lastRun = $null; $nextRun = $null; $lastResult = $null
                            try { $lastRun = $t.LastRunTime } catch { }
                            try { $nextRun = $t.NextRunTime } catch { }
                            try { $lastResult = [int64]$t.LastTaskResult } catch { }
                            $author = ''
                            try { $author = [string]$t.Author } catch { }
                            $xmlMeta.Add([pscustomobject]@{ path = $taskPath; name = [string]$t.Name; enabled = $enabled; stateNum = $stateNum; author = $author; lastRun = $lastRun; nextRun = $nextRun; lastResult = $lastResult; xml = $xml }) | Out-Null
                        }
                        catch { $taskAccessErrors++; if ($taskAccessErrors -le 3) { Add-BlindSpot ('计划任务读取失败（示例）：' + $_.Exception.Message) } }
                    }
                }
                catch { $taskScanErrors++; Add-BlindSpot ('计划任务文件夹枚举失败：' + $_.Exception.Message) }
                try {
                    foreach ($sub in @($folder.GetFolders(0))) { $script:TaskFolderStack.Push($sub) }
                }
                catch { $taskScanErrors++ }
            }
        }
        catch { Add-BlindSpot ('计划任务 COM 服务初始化失败：' + $_.Exception.Message) }
        $script:Timings['scheduledTasksEnumMs'] = $sw.ElapsedMilliseconds

        if ($xmlMeta.Count -gt 0) {
            $sw.Restart()
            $xmlArr = New-Object 'string[]' $xmlMeta.Count
            for ($xi = 0; $xi -lt $xmlMeta.Count; $xi++) { $xmlArr[$xi] = [string]$xmlMeta[$xi].xml }
            $parsed = @()
            try { $parsed = @([OpsWinProvenance.TaskXml]::ParseTaskXmls([string[]]$xmlArr)) }
            catch { Add-BlindSpot ('计划任务 XML 批量解析失败：' + $_.Exception.Message) }
            for ($xi = 0; $xi -lt $xmlMeta.Count; $xi++) {
                $m = $xmlMeta[$xi]
                $info = $null
                if ($xi -lt $parsed.Count) { $info = $parsed[$xi] }
                if ($null -eq $info) { $info = New-Object OpsWinProvenance.TaskXmlInfo; $info.ParseError = 'no parser result' }
                $trOut = New-Object System.Collections.Generic.List[object]
                $trKinds = New-Object System.Collections.Generic.List[string]
                $trHuman = New-Object System.Collections.Generic.List[string]
                foreach ($tg in @($info.Triggers)) {
                    if ($null -eq $tg) { continue }
                    $trOut.Add([pscustomobject]@{
                        kind = [string]$tg.Kind; enabled = [bool]$tg.Enabled; delay = [string]$tg.Delay
                        startBoundary = [string]$tg.StartBoundary; endBoundary = [string]$tg.EndBoundary
                        repetitionInterval = [string]$tg.RepetitionInterval; repetitionDuration = [string]$tg.RepetitionDuration
                        userId = [string]$tg.UserId; stateChange = [string]$tg.StateChange
                        eventLog = [string]$tg.LogPath; eventId = [string]$tg.EventId
                        subscription = [string]$tg.Subscription; human = [string]$tg.Human
                    }) | Out-Null
                    if ($tg.Kind -and -not ($trKinds -contains [string]$tg.Kind)) { $trKinds.Add([string]$tg.Kind) }
                    if ($tg.Human) { $trHuman.Add([string]$tg.Human) }
                }
                $actOut = New-Object System.Collections.Generic.List[object]
                $tgtList = New-Object System.Collections.Generic.List[string]
                $wrapperKinds = New-Object System.Collections.Generic.List[string]
                $silentHints = New-Object System.Collections.Generic.List[string]
                $hiddenHint = $false
                foreach ($ac in @($info.Actions)) {
                    if ($null -eq $ac) { continue }
                    $tgts = @($ac.Targets | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                    $tgtsNorm = New-Object System.Collections.Generic.List[string]
                    foreach ($x in $tgts) {
                        $xn = Normalize-WinPath ([string]$x)
                        if ($xn -and -not $tgtsNorm.Contains($xn)) { $tgtsNorm.Add($xn) }
                        if ($xn -and -not $tgtList.Contains($xn)) { $tgtList.Add($xn) }
                    }
                    if ($ac.HiddenHint) { $hiddenHint = $true }
                    if ($ac.HostKind -and -not ($wrapperKinds -contains [string]$ac.HostKind)) { $wrapperKinds.Add([string]$ac.HostKind) }
                    if ($ac.Arguments) {
                        $argText = [string]$ac.Arguments
                        foreach ($mh in [regex]::Matches($argText, '(?i)(--background|--silent|--minimized|--tray|--quiet|--hidden|-silent|-background|-minimized|-windowstyle\s+hidden|/silent|/background|/minimized|/b(?=\s|$))')) {
                            $hv = $mh.Value.ToLowerInvariant().Trim()
                            if ($hv -and -not ($silentHints -contains $hv)) { $silentHints.Add($hv) }
                        }
                    }
                    $actOut.Add([pscustomobject]@{
                        kind = [string]$ac.Kind; path = [string]$ac.Path; arguments = [string]$ac.Arguments
                        workingDirectory = [string]$ac.WorkingDirectory; classId = [string]$ac.ClassId
                        comServer = [string]$ac.ComServer; command = [string]$ac.Command
                        targets = $tgtsNorm.ToArray()
                        hostKind = [string]$ac.HostKind; hiddenHint = [bool]$ac.HiddenHint
                    }) | Out-Null
                }
                $isMsPath = ($m.path -like '\Microsoft\*' -or $m.path -ieq '\Microsoft')
                $isMsWindowsPath = ([regex]::IsMatch([string]$m.path, '(?i)^\\Microsoft\\Windows(\\|$)'))
                $trOutArr = $trOut.ToArray()
                $actOutArr = $actOut.ToArray()
                $tgtArr = $tgtList.ToArray()
                $delayFirst = ''
                foreach ($tg in $trOutArr) { if ($tg.delay) { $delayFirst = [string]$tg.delay; break } }
                # COM 的 DATE 为本地时间；1999-11-30 是计划程序的“从未运行/无下次”哨兵值
                $lastRunIso = ''
                $nextRunIso = ''
                try {
                    if ($m.lastRun -is [datetime]) {
                        if ($m.lastRun.Year -gt 1999) { $lastRunIso = $m.lastRun.ToUniversalTime().ToString('o') }
                    }
                    elseif ($m.lastRun -is [double] -or $m.lastRun -is [decimal]) {
                        $dtL = [datetime]::FromOADate([double]$m.lastRun)
                        if ($dtL.Year -gt 1999) { $lastRunIso = $dtL.ToUniversalTime().ToString('o') }
                    }
                    elseif ($m.lastRun) { $lastRunIso = Format-IsoUtc $m.lastRun }
                    if ($m.nextRun -is [datetime]) {
                        if ($m.nextRun.Year -gt 1999) { $nextRunIso = $m.nextRun.ToUniversalTime().ToString('o') }
                    }
                    elseif ($m.nextRun -is [double] -or $m.nextRun -is [decimal]) {
                        $dtN = [datetime]::FromOADate([double]$m.nextRun)
                        if ($dtN.Year -gt 1999) { $nextRunIso = $dtN.ToUniversalTime().ToString('o') }
                    }
                    elseif ($m.nextRun) { $nextRunIso = Format-IsoUtc $m.nextRun }
                }
                catch { }
                $item = [pscustomobject]@{
                    path = [string]$m.path; name = [string]$m.name
                    isMicrosoftPath = $isMsPath; isMicrosoftWindowsPath = $isMsWindowsPath
                    enabled = [bool]$m.enabled; stateNum = [int]$m.stateNum; state = (Get-TaskStateText $m.stateNum)
                    author = [string]$m.author; description = ''; principal = $null
                    triggers = $trOutArr; triggerKinds = $trKinds.ToArray(); triggerHuman = $trHuman.ToArray()
                    actions = $actOutArr; targets = $tgtArr
                    lastRunTime = $lastRunIso; nextRunTime = $nextRunIso
                    lastTaskResult = $m.lastResult; lastTaskResultText = (Get-TaskResultText $m.lastResult)
                    delay = $delayFirst
                    silentHints = $silentHints.ToArray()
                    hiddenHint = $hiddenHint; wrapperKinds = $wrapperKinds.ToArray()
                    parseError = [string]$info.ParseError
                    xml = [string]$m.xml
                    targetProfiles = @()
                    grade = ''; gradeLabel = ''; gradeReasons = @()
                    vendor = ''; familyName = ''; familyKey = ''; product = ''; purpose = ''
                    activeProcesses = @(); activeServices = @(); activeSummary = ''
                    closeGuide = ''
                }
                if ($info -and -not $info.ParseError) {
                    if ($info.Author) { $item.author = [string]$info.Author }
                    $item.description = [string]$info.Description
                    $item.principal = [pscustomobject]@{
                        userId = [string]$info.PrincipalUserId; groupId = [string]$info.PrincipalGroupId
                        logonType = [string]$info.PrincipalLogonType; runLevel = [string]$info.PrincipalRunLevel
                    }
                }
                $taskItems.Add($item) | Out-Null
                if (-not $isMsPath -and $item.enabled -and $item.stateNum -ne 1) {
                    $nonMsEnabledTaskCount++
                    $legacyActions = @()
                    foreach ($ac in $actOutArr) {
                        $legacyActions += [pscustomobject]@{ execute = [string]$ac.path; arguments = [string]$ac.arguments; workingDirectory = [string]$ac.workingDirectory; actionType = [string]$ac.kind; command = $(if ($ac.command) { [string]$ac.command } else { [string]$ac.path }) }
                    }
                    $legacyTriggers = @()
                    $legacyTypes = @()
                    foreach ($tg in $trOutArr) {
                        $tn = Get-TaskTriggerShortName ([string]$tg.kind)
                        $legacyTriggers += [pscustomobject]@{ type = $tn; enabled = $tg.enabled; delay = $tg.delay; startBoundary = $tg.startBoundary; repetitionInterval = $tg.repetitionInterval; repetitionDuration = $tg.repetitionDuration; userId = $tg.userId; subscription = $tg.subscription }
                        if (-not ($legacyTypes -contains $tn)) { $legacyTypes += $tn }
                    }
                    $scheduledTasks.Add([pscustomobject]@{
                        path = [string]$m.path; name = [string]$m.name; enabled = $true; state = $item.state; author = $item.author
                        actions = $legacyActions; triggers = $legacyTriggers; triggerTypes = @($legacyTypes); delay = $delayFirst
                        source = 'TaskScheduler'
                    }) | Out-Null
                }
            }
            $script:Timings['scheduledTasksParseMs'] = $sw.ElapsedMilliseconds
        }
        if ($taskAccessErrors -gt 0) { Add-BlindSpot ("有 {0} 个计划任务 XML 读取失败，未纳入分级。" -f $taskAccessErrors) }
        if ($taskScanErrors -gt 0) { Add-BlindSpot ("计划任务文件夹枚举出现 {0} 次错误，部分任务可能未覆盖。" -f $taskScanErrors) }
        $script:Timings['scheduledTasksMs'] = ($script:Timings['scheduledTasksEnumMs'] + $(if ($script:Timings['scheduledTasksParseMs']) { $script:Timings['scheduledTasksParseMs'] } else { 0 }))
    }
    else { Add-BlindSpot '按参数 SkipScheduledTasks 跳过计划任务扫描。' }

    # ---------- 路径引用、验签与元数据缓存（唯一路径一次） ----------
    $sw.Restart()
    $pathRefs = New-Object System.Collections.Generic.List[string]
    foreach ($p in $processList) {
        if ($p.path) { $pathRefs.Add($p.path) }
        $hostDll = ''
        if ($p.name -ieq 'rundll32.exe' -and $p.cmdline) {
            if ($p.cmdline -match '(?i)rundll32(?:\.exe)?\s+(?:"([^"]+\.dll)"|([^\s,]+\.dll))') {
                $candidate = if ($Matches[1]) { $Matches[1] } else { $Matches[2] }
                $hostDll = Normalize-WinPath $candidate
            }
        }
        if ($hostDll) { $p.hostDll = $hostDll; $pathRefs.Add($hostDll) }
    }
    foreach ($p in $svcDllRefs) { if ($p) { $pathRefs.Add($p) } }
    foreach ($t in $taskItems) { foreach ($tp in @($t.targets)) { if ($tp) { $pathRefs.Add([string]$tp) } } }
    $sw.Restart()
    $metaPaths = @($pathRefs | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
    if ($metaPaths.Count -gt 0) {
        try {
            $metaRows = [OpsWinProvenance.Native]::ReadMetadata([string[]]$metaPaths)
            for ($mi = 0; $mi -lt $metaPaths.Count; $mi++) {
                $mr = $metaRows[$mi]
                if ($null -eq $mr) { continue }
                $script:MetaCache[$metaPaths[$mi]] = [pscustomobject]@{
                    exists = [bool]$mr.Exists; product = [string]$mr.Product; description = [string]$mr.Description
                    company = [string]$mr.Company; productVersion = [string]$mr.ProductVersion; fileVersion = [string]$mr.FileVersion
                    originalFilename = [string]$mr.OriginalFilename; sizeBytes = $(if ($mr.Exists) { [long]$mr.SizeBytes } else { $null })
                    lastWriteUtc = [string]$mr.LastWriteUtc; dir = [string]$mr.Dir; dirCreatedUtc = [string]$mr.DirCreatedUtc
                }
            }
        }
        catch { Add-BlindSpot ('并行读取文件元数据失败：' + $_.Exception.Message) }
    }
    $script:Timings['metadataMs'] = $sw.ElapsedMilliseconds

    $sw.Restart()
    $sigResult = Get-SignatureCache ([string[]]$pathRefs.ToArray())
    $script:SignatureCache = $sigResult.Cache
    $script:Timings['signatureMs'] = $sw.ElapsedMilliseconds

    $sw.Restart()
    foreach ($p in $processList) {
        $sig = if ($p.path -and $script:SignatureCache.ContainsKey($p.path)) { $script:SignatureCache[$p.path] } else { [pscustomobject]@{ status = 'PathUnavailable'; signer = ''; signerOrg = ''; thumbprint = ''; embedded = $false; verifyHr = ''; source = 'none'; timestampSigner = '' } }
        $prof = Get-PathProfile $p.path $sig
        $p.signature = $prof.signature
        $p.meta = $prof.meta
        $p.isValidSignature = $prof.isValidSignature
        $p.isMicrosoft = $prof.isMicrosoft
        $p.company = $p.meta.company; $p.product = $p.meta.product; $p.signerOrg = $p.signature.signerOrg; $p.installDir = $p.meta.dir; $p.dirCreatedUtc = $p.meta.dirCreatedUtc
        if ($p.hostDll) {
            $p.hostDllSignature = if ($script:SignatureCache.ContainsKey($p.hostDll)) { $script:SignatureCache[$p.hostDll] } else { [pscustomobject]@{ status = 'FileMissing'; signer = ''; signerOrg = ''; thumbprint = ''; embedded = $false; verifyHr = ''; source = 'filesystem'; timestampSigner = '' } }
            $p.hostDllMeta = Get-FileMetaCached $p.hostDll
        }
        $nameAndDesc = "$($p.name) $($p.meta.description)"
        $p.isKnownVendor = $prof.isKnownVendor -or (Test-KnownVendorText $nameAndDesc)
        $p.isHardware = $prof.isHardware -or [bool]($nameAndDesc -match $script:HardwareRegex)
        $p.isSecurity = $prof.isSecurity -or [bool]($nameAndDesc -match $script:SecurityRegex)
    }
    foreach ($s in $svcData) {
        $sig = if ($s.primaryPath -and $script:SignatureCache.ContainsKey($s.primaryPath)) { $script:SignatureCache[$s.primaryPath] } else { [pscustomobject]@{ status = 'PathUnavailable'; signer = ''; signerOrg = ''; thumbprint = ''; embedded = $false; verifyHr = ''; source = 'none'; timestampSigner = '' } }
        $prof = Get-PathProfile $s.primaryPath $sig
        $s.signature = $prof.signature
        if ($s.exePath -and $script:SignatureCache.ContainsKey($s.exePath)) { $s.exeSignature = $script:SignatureCache[$s.exePath] }
        $s.meta = $prof.meta
        $s.isValidSignature = $prof.isValidSignature
        $s.isMicrosoft = $prof.isMicrosoft
        $s.company = $s.meta.company; $s.product = $s.meta.product; $s.signerOrg = $s.signature.signerOrg
        $s.installDir = $s.meta.dir; $s.dirCreatedUtc = $s.meta.dirCreatedUtc
        $nameText = "$($s.name) $($s.displayName)"
        $s.isKnownVendor = $prof.isKnownVendor -or (Test-KnownVendorText $nameText)
        $s.isHardware = $prof.isHardware -or [bool]($nameText -match $script:HardwareRegex)
        $s.isSecurity = $prof.isSecurity -or [bool]($nameText -match $script:SecurityRegex)
        if ($s.description -match '^\s*@') {
            if (-not $s.isMicrosoft -or -not $s.isValidSignature -or -not $s.binaryExists) {
                $s.description = [OpsWinProvenance.Native]::ResolveIndirect($s.description)
                $s.descriptionResolved = $true
            }
        }
    }
    $script:Timings['clsEnrichMs'] = $sw.ElapsedMilliseconds
    # ---------- 计划任务分级 T1-T5 与当前激活关联 ----------
    $taskGradeCounts = [ordered]@{ 'T1' = 0; 'T2' = 0; 'T3' = 0; 'T4' = 0; 'T5' = 0 }
    $procPathIndex = @{}
    $procNameIndex = @{}
    foreach ($p in $processList) {
        if ($p.path) {
            $pk = ([string]$p.path).ToLowerInvariant()
            if (-not $procPathIndex.ContainsKey($pk)) { $procPathIndex[$pk] = New-Object System.Collections.Generic.List[object] }
            $procPathIndex[$pk].Add([pscustomobject]@{ pid = $p.pid; name = $p.name })
        }
        $nk = ([string]$p.name).ToLowerInvariant()
        if ($nk) {
            if (-not $procNameIndex.ContainsKey($nk)) { $procNameIndex[$nk] = New-Object System.Collections.Generic.List[object] }
            $procNameIndex[$nk].Add([pscustomobject]@{ pid = $p.pid; name = $p.name; path = [string]$p.path })
        }
    }
    $svcPathIndex = @{}
    foreach ($s in $svcData) {
        foreach ($sp in @($s.exePath, $s.primaryPath)) {
            if ([string]::IsNullOrWhiteSpace([string]$sp)) { continue }
            $sk = ([string]$sp).ToLowerInvariant()
            if (-not $svcPathIndex.ContainsKey($sk)) { $svcPathIndex[$sk] = New-Object System.Collections.Generic.List[object] }
            if (-not (@($svcPathIndex[$sk] | Where-Object { $_.name -eq $s.name }).Count -gt 0)) {
                $svcPathIndex[$sk].Add([pscustomobject]@{ name = [string]$s.name; displayName = [string]$s.displayName; state = [string]$s.state; startMode = [string]$s.startMode }) | Out-Null
            }
        }
    }
    $script:TaskGradeCounts = $taskGradeCounts
    $scriptScriptExt = @('.ps1', '.psm1', '.vbs', '.vbe', '.js', '.jse', '.wsf', '.wsh', '.hta', '.bat', '.cmd', '.py', '.pyw', '.jar')
    $sw.Restart()
    foreach ($t in $taskItems) {
        try {
            $tpOut = New-Object System.Collections.Generic.List[object]
            $seenTp = @{}
            foreach ($tp in @($t.targets)) {
                $tpPath = [string]$tp
                if (-not $tpPath) { continue }
                $tpKey = $tpPath.ToLowerInvariant()
                if ($seenTp.ContainsKey($tpKey)) { continue }
                $seenTp[$tpKey] = $true
                $sig = $null
                if ($script:SignatureCache.ContainsKey($tpPath)) { $sig = $script:SignatureCache[$tpPath] }
                if ($null -eq $sig) { $sig = [pscustomobject]@{ status = 'PathUnavailable'; signer = ''; signerOrg = ''; thumbprint = ''; embedded = $false; verifyHr = ''; source = 'none'; timestampSigner = '' } }
                $prof = Get-PathProfile $tpPath $sig
                $meta = $prof.meta
                $desc = ''; $company = ''; $product = ''; $exists = $false
                if ($meta) {
                    if ($meta.description) { $desc = [string]$meta.description }
                    if ($meta.company) { $company = [string]$meta.company }
                    if ($meta.product) { $product = [string]$meta.product }
                    $exists = [bool]$meta.exists
                }
                $ext = ''
                try { $ext = [IO.Path]::GetExtension($tpPath).ToLowerInvariant() } catch { }
                $tpOut.Add([pscustomobject]@{
                    path = $tpPath; exists = $exists; signatureStatus = [string]$prof.signature.status
                    signerOrg = [string]$prof.signature.signerOrg; company = $company; product = $product
                    description = $desc; isValidSignature = [bool]$prof.isValidSignature; isMicrosoft = [bool]$prof.isMicrosoft
                    isKnownVendor = [bool]$prof.isKnownVendor; isHardware = [bool]$prof.isHardware; isSecurity = [bool]$prof.isSecurity
                    isScript = ($scriptScriptExt -contains $ext)
                }) | Out-Null
            }
            $t.targetProfiles = $tpOut.ToArray()
            $vendor = ''
            foreach ($p in $tpOut) { if ($p.company) { $vendor = $p.company; break } }
            if (-not $vendor) { foreach ($p in $tpOut) { if ($p.signerOrg) { $vendor = $p.signerOrg; break } } }
            if (-not $vendor -and $t.author) { $vendor = [string]$t.author }
            if (-not $vendor) { $vendor = '未知厂商' }
            $productText = ''
            foreach ($p in $tpOut) { if ($p.product) { $productText = $p.product; break } }
            if (-not $productText) { $productText = [string]$t.name }
            $t.vendor = $vendor
            $t.product = $productText
            $t.familyName = ($vendor + ' / ' + $productText)
            $t.familyKey = ($vendor + '|' + $productText).ToLowerInvariant()
            $descClean = ([string]$t.description).Trim()
            if (-not $descClean) { $descClean = $productText }
            $t.purpose = Truncate-Text $descClean 200

            $aProcs = New-Object System.Collections.Generic.List[object]
            $aSvc = New-Object System.Collections.Generic.List[object]
            $seenPids = @{}
            foreach ($p in $tpOut) {
                $lk = ([string]$p.path).ToLowerInvariant()
                if ($procPathIndex.ContainsKey($lk)) {
                    foreach ($pr in $procPathIndex[$lk]) {
                        if (-not $seenPids.ContainsKey([string]$pr.pid)) { $seenPids[[string]$pr.pid] = $true; $aProcs.Add([pscustomobject]@{ pid = $pr.pid; name = $pr.name }) | Out-Null }
                    }
                }
                if ($svcPathIndex.ContainsKey($lk)) {
                    foreach ($sv in $svcPathIndex[$lk]) {
                        if (-not (@($aSvc | Where-Object { $_.name -eq $sv.name }).Count -gt 0)) { $aSvc.Add($sv) | Out-Null }
                    }
                }
            }
            foreach ($p in $tpOut) {
                $bn = ''
                try { $bn = [IO.Path]::GetFileName([string]$p.path) } catch { }
                if (-not $bn) { continue }
                if ($procNameIndex.ContainsKey($bn.ToLowerInvariant())) {
                    foreach ($pr in $procNameIndex[$bn.ToLowerInvariant()]) {
                        if ($pr.path -and ([string]$pr.path -ine ([string]$p.path))) { continue }
                        if (-not $seenPids.ContainsKey([string]$pr.pid)) { $seenPids[[string]$pr.pid] = $true; $aProcs.Add([pscustomobject]@{ pid = $pr.pid; name = $pr.name }) | Out-Null }
                    }
                }
            }
            $t.activeProcesses = $aProcs.ToArray()
            $t.activeServices = $aSvc.ToArray()
            $activeBits = New-Object System.Collections.Generic.List[string]
            if ([int]$t.stateNum -eq 4) { $activeBits.Add('任务当前状态 Running（该任务此刻正在运行）') }
            if ($aProcs.Count -gt 0) {
                $ptext = (@($aProcs | Select-Object -First 8 | ForEach-Object { '{0}(PID {1})' -f $_.name, $_.pid })) -join '、'
                if ($aProcs.Count -gt 8) { $ptext += ' 等' }
                $activeBits.Add(('该任务目标对应的活跃进程：{0}' -f $ptext))
            }
            if ($aSvc.Count -gt 0) {
                $stext = (@($aSvc | Select-Object -First 8 | ForEach-Object { '{0}({1})' -f $_.name, $_.state })) -join '、'
                if ($aSvc.Count -gt 8) { $stext += ' 等' }
                $activeBits.Add(('该任务目标对应的服务：{0}' -f $stext))
            }
            if ($activeBits.Count -eq 0) { $t.activeSummary = '未发现由该任务直接对应的活跃进程/服务（任务可能处于待命，或拉起链有中转）' }
            else { $t.activeSummary = ($activeBits -join '；') }

            $cls = Get-TaskClassification $t
            $t.grade = [string]$cls.grade
            $t.gradeLabel = Get-TaskGradeLabel $t.grade
            $t.gradeReasons = @($cls.reasons)
            $t.closeGuide = Get-TaskCloseGuide $t
            if ($taskGradeCounts.Contains($t.grade)) { $taskGradeCounts[$t.grade] = [int]$taskGradeCounts[$t.grade] + 1 }
        }
        catch { Add-BlindSpot ('计划任务分级失败（' + [string]$t.path + '）：' + $_.Exception.Message) }
    }
    $script:Timings['taskGradeMs'] = $sw.ElapsedMilliseconds
    # ---------- 服务分级 S1-S5 ----------
    $clsMark = $sw.ElapsedMilliseconds
    foreach ($s in $svcData) {
        $reasons = New-Object System.Collections.Generic.List[string]
        $grade = ''
        $sig = $s.signature.status
        $invalidSig = ($sig -eq 'NotSigned' -or $sig -eq 'HashMismatch' -or $sig -eq 'NotTrusted' -or $sig -eq 'InvalidUsage' -or $sig -like 'Invalid(*' -or $sig -eq 'Unreadable')
        if ($script:CoreServiceSet.Contains($s.name) -or $script:CoreDriverSet.Contains($s.name)) {
            $grade = 'S1'; $reasons.Add('Windows 核心系统/网络/存储/认证基石')
        }
        elseif ($invalidSig) {
            $grade = 'S5'; $reasons.Add('数字签名未通过：' + $sig)
            if ($s.primaryPath -match $script:TempLikeRegex) { $reasons.Add('二进制位于临时/下载/公共目录') }
        }
        elseif (-not $s.primaryPath -or -not $s.binaryExists) {
            if ($s.serviceType -match 'Driver' -and $s.startMode -in @('Boot','System') -and -not $s.primaryPath) {
                $grade = 'S2'; $reasons.Add('内核/Boot 级系统驱动（注册表未提供 ImagePath，按内置驱动处理，管理员可复核）')
            }
            else {
                $grade = 'S5'; $reasons.Add('有效二进制/ServiceDll 路径不存在或为空')
            }
        }
        elseif ($s.isSecurity -and $s.isValidSignature) {
            $grade = 'S2'; $reasons.Add('安全防护组件（签名有效）')
        }
        elseif ($s.isHardware -and $s.isValidSignature) {
            $grade = 'S2'; $reasons.Add('硬件/驱动厂商底层配套服务（签名有效）')
        }
        elseif ($s.isMicrosoft) {
            if ($s.serviceType -match 'Driver') { $grade = 'S2'; $reasons.Add('Microsoft 签名驱动/固件支撑服务') }
            elseif ($script:OptionalServiceSet.Contains($s.name)) { $grade = 'S3'; $reasons.Add('Windows 可选功能/按需组件') }
            else { $grade = 'S3'; $reasons.Add('Microsoft 签名的 Windows 非核心服务') }
        }
        elseif ($s.isValidSignature) {
            $desc = Get-CleanText $s.description
            if ($s.startMode -match 'Automatic|Manual' -and -not $desc -and -not $s.isKnownVendor) {
                $grade = 'S5'; $reasons.Add('第三方有效签名，但描述为空且厂商不在已知列表，需人工确认归属')
            }
            else {
                $grade = 'S4'; $reasons.Add('第三方已安装软件的伴生服务（签名有效且二进制存在）')
            }
        }
        else {
            $grade = 'S5'; $reasons.Add('第三方服务签名状态无法确认：' + $sig)
        }
        if ($s.primaryPath -match $script:TempLikeRegex) {
            $reasons.Add('路径位于临时/下载/公共目录')
            if ($grade -ne 'S5') { $grade = 'S5' }
        }
        $s.grade = $grade; $s.gradeReasons = Get-UniqueStrings $reasons
        if ($grade -in @('S4', 'S5')) {
            $s.purpose = Get-ServicePurpose $s
            $s.closeGuide = Get-ServiceCloseGuide $s
        }
        else { $s.purpose = ''; $s.closeGuide = '' }
        if ($s.pid -gt 0) {
            $pp = $processMap[[int]$s.pid]
            if ($null -ne $pp) {
                if ($null -ne $pp.memoryMB) { $s.memoryMB = $pp.memoryMB }
                if ($null -ne $pp.cpuSec) { $s.cpuSec = $pp.cpuSec }
            }
        }
        $org = if ($s.company) { $s.company } elseif ($s.signerOrg) { $s.signerOrg } else { '' }
        if ($s.isMicrosoft -or $s.product -match '(?i)Microsoft.*Windows.*Operating System') {
            if ($s.isHardware -or $s.isSecurity) { $fam = if ($s.isSecurity) { '安全防护' } else { '硬件/驱动支撑' } } else { $fam = 'Windows 系统服务' }
            $s.familyKey = 'MicrosoftWindows|' + $fam
            $s.vendor = 'Microsoft'; $s.familyName = 'Microsoft Windows · ' + $fam
        }
        else {
            $vendor = if ($org) { $org } elseif ($s.isKnownVendor) { '已签名厂商' } else { '' }
            $prod = $s.product
            if (-not $prod -or $prod -match '(?i)^(Service|Application|Driver|Program)$') { $prod = $s.displayName }
            if (-not $vendor) { $vendor = if ($s.signerOrg) { $s.signerOrg } else { '未知厂商' } }
            $s.vendor = $vendor
            $s.familyName = if ($prod -and $prod -ine $vendor) { "$prod · $vendor" } else { $vendor }
            $s.familyKey = ($vendor + '|' + $prod)
        }
    }

    $script:Timings['clsServicesMs'] = $sw.ElapsedMilliseconds - $clsMark; $clsMark = $sw.ElapsedMilliseconds
    $trigMark = $sw.ElapsedMilliseconds
    # ---------- 进程补充：父子链、家族、触发器匹配 ----------
    foreach ($p in $processList) {
        $parentId = [int]$p.parentPid
        $p.parentMissing = ($parentId -gt 0 -and -not $processMap.ContainsKey($parentId))
        $p.orphan = $p.parentMissing
        $chain = New-Object System.Collections.Generic.List[object]
        $cur = $p
        $guard = 0
        while ($cur -and $guard -lt 48) {
            $ppid = [int]$cur.parentPid
            if ($ppid -le 0) { break }
            if ($processMap.ContainsKey($ppid)) {
                $par = $processMap[$ppid]
                $chain.Add([pscustomobject]@{ pid = [int]$par.pid; name = $par.name; path = $par.path }) | Out-Null
                $cur = $par
            }
            else {
                $chain.Add([pscustomobject]@{ pid = $ppid; name = '(已退出)'; path = '' }) | Out-Null
                break
            }
            $guard++
        }
        $p.parentChain = $chain.ToArray()
    }
    $activeRootPid = 0
    if ($foregroundPid -gt 0 -and $processMap.ContainsKey([int]$foregroundPid)) { $activeRootPid = [int]$foregroundPid }
    foreach ($p in $processList) {
        if ($activeRootPid -le 0) { $p.inActiveTree = $false; continue }
        $cur = $p
        $guard = 0
        while ($cur -and $guard -lt 64) {
            if ([int]$cur.pid -eq $activeRootPid) { $p.inActiveTree = $true; break }
            if ([int]$cur.parentPid -le 0 -or -not $processMap.ContainsKey([int]$cur.parentPid)) { break }
            $cur = $processMap[[int]$cur.parentPid]
            $guard++
        }
    }
    foreach ($s in $svcData) {
        if ($s.pid -le 0 -or -not $processMap.ContainsKey([int]$s.pid)) { continue }
        $p = $processMap[[int]$s.pid]
        $p.hostedServices.Add($s)
    }
    foreach ($p in $processList) {
        if ($p.hostedServices -isnot [object[]]) { $p.hostedServices = $p.hostedServices.ToArray() }
    }
    $script:Timings['trigChainsMs'] = $sw.ElapsedMilliseconds - $trigMark; $trigMark = $sw.ElapsedMilliseconds
    # 触发源按可执行文件名建索引，避免在每个进程上全量扫描计划任务/Run 键。
    $runTriggerIndex = @{}
    $startupIndex = @{}
    $taskActionIndex = @{}
    foreach ($r in $runTriggers) {
        $k = Get-CommandBasenameKey ([string]$r.command)
        if (-not $k) { continue }
        if (-not $runTriggerIndex.ContainsKey($k)) { $runTriggerIndex[$k] = New-Object System.Collections.Generic.List[object] }
        $runTriggerIndex[$k].Add($r) | Out-Null
    }
    foreach ($l in $startupEntries) {
        $k = Get-CommandBasenameKey ([string]$l.command)
        if (-not $k) { continue }
        if (-not $startupIndex.ContainsKey($k)) { $startupIndex[$k] = New-Object System.Collections.Generic.List[object] }
        $startupIndex[$k].Add($l) | Out-Null
    }
    foreach ($task in $scheduledTasks) {
        foreach ($a in $task.actions) {
            $k = Get-CommandBasenameKey ([string]$a.command)
            if (-not $k) { continue }
            if (-not $taskActionIndex.ContainsKey($k)) { $taskActionIndex[$k] = New-Object System.Collections.Generic.List[object] }
            $taskActionIndex[$k].Add([pscustomobject]@{ task = $task; command = [string]$a.command }) | Out-Null
        }
    }
    foreach ($p in $processList) {
        $p.hostType = ''
        if ($p.name -ieq 'svchost.exe') { $p.hostType = 'svchost' }
        elseif ($p.name -ieq 'rundll32.exe') { $p.hostType = 'rundll32' }
        elseif ($p.name -ieq 'dllhost.exe') { $p.hostType = 'dllhost' }
        if ($p.hostType -eq 'svchost') {
            $group = ''; $explicit = ''
            if ($p.cmdline -match '(?i)(?:^|\s)-k\s+("?)([^\s"]+)\1') { $group = $Matches[2] }
            if ($p.cmdline -match '(?i)(?:^|\s)-s\s+("?)([^\s"]+)\1') { $explicit = $Matches[2] }
            $hosted = @()
            if ($p.hostedServices.Count -gt 0) { $hosted = @($p.hostedServices) }
            $hostInfo = [pscustomobject]@{
                host = 'svchost'; serviceGroup = $group; explicitService = $explicit
                hostedServices = @($hosted | ForEach-Object { [pscustomobject]@{ name = $_.name; displayName = $_.displayName; grade = $_.grade; vendor = $_.vendor; signatureStatus = $_.signature.status; signerOrg = $_.signature.signerOrg; serviceDll = $_.serviceDll; serviceType = $_.serviceType } })
                serviceDlls = @($hosted | ForEach-Object { $_.serviceDll } | Where-Object { $_ } | Select-Object -Unique)
            }
            $p.hostInfo = $hostInfo
        }
        elseif ($p.hostType -eq 'rundll32') {
            $p.hostInfo = [pscustomobject]@{ host = 'rundll32'; dll = $p.hostDll; dllSignatureStatus = $(if ($p.hostDllSignature) { $p.hostDllSignature.status } else { '' }); dllSignerOrg = $(if ($p.hostDllSignature) { $p.hostDllSignature.signerOrg } else { '' }); dllCompany = $(if ($p.hostDllMeta) { $p.hostDllMeta.company } else { '' }); dllDescription = $(if ($p.hostDllMeta) { $p.hostDllMeta.description } else { '' }) }
        }
        elseif ($p.hostType -eq 'dllhost') {
            $comInfo = $null
            if ($p.cmdline -match '(?i)/Processid:\{?([0-9a-fA-F-]{36})\}?') {
                $clsid = $Matches[1].Trim('{','}').ToUpperInvariant()
                $comInfo = [pscustomobject]@{ clsid = $clsid; name = ''; server = ''; appId = ''; source = 'Win32/COM registry' }
                try {
                    $clsKey = Get-Item -LiteralPath ("Registry::HKEY_CLASSES_ROOT\CLSID\" + $clsid) -ErrorAction SilentlyContinue
                    if ($null -ne $clsKey) {
                        $nm = [string]$clsKey.GetValue('')
                        if ($nm) { $comInfo.name = Get-CleanText $nm }
                        try { $ls = $clsKey.OpenSubKey('LocalServer32'); if ($null -ne $ls) { $comInfo.server = [string]$ls.GetValue('') } } catch { }
                        try { if (-not $comInfo.server) { $ip = $clsKey.OpenSubKey('InprocServer32'); if ($null -ne $ip) { $comInfo.server = [string]$ip.GetValue('') } } } catch { }
                        try { $comInfo.appId = [string]$clsKey.GetValue('AppID') } catch { }
                    }
                }
                catch { }
                if (-not $comInfo.name) { $comInfo.name = '未解析的 COM 类名' }
            }
            $p.comInfo = $comInfo
            $p.hostInfo = [pscustomobject]@{ host = 'dllhost'; com = $comInfo }
        }
        if ($p.hostType -eq 'dllhost' -and $null -ne $p.comInfo) {
            $t = [pscustomobject]@{ type = 'ComActivation'; clsid = $p.comInfo.clsid; name = $p.comInfo.name; server = $p.comInfo.server; source = 'COM activation' }
            Add-TriggerUnique $p.directTriggers $t
        }
        $procBaseKey = ''
        if ($p.path) { try { $procBaseKey = [IO.Path]::GetFileName([string]$p.path).ToLowerInvariant() } catch { } }
        if (-not $procBaseKey) { $procBaseKey = ([string]$p.name).ToLowerInvariant() }
        if ($runTriggerIndex.ContainsKey($procBaseKey)) {
            foreach ($r in $runTriggerIndex[$procBaseKey]) {
                if (Test-CommandMatch $r.command $p) { Add-TriggerUnique $p.directTriggers $r }
            }
        }
        if ($startupIndex.ContainsKey($procBaseKey)) {
            foreach ($l in $startupIndex[$procBaseKey]) {
                if (Test-CommandMatch $l.command $p) { Add-TriggerUnique $p.directTriggers $l }
            }
        }
        if ($taskActionIndex.ContainsKey($procBaseKey)) {
            $seenTasks = @{}
            foreach ($ta in $taskActionIndex[$procBaseKey]) {
                $task = $ta.task
                $taskKey = ([string]$task.path + '\' + [string]$task.name).ToLowerInvariant()
                if ($seenTasks.ContainsKey($taskKey)) { continue }
                if (Test-CommandMatch $ta.command $p) {
                    $t = [pscustomobject]@{ type = 'ScheduledTask'; taskPath = $task.path; taskName = $task.name; triggerTypes = @($task.triggerTypes); triggers = @($task.triggers); delay = $task.delay; action = $ta.command; author = $task.author; source = 'TaskScheduler' }
                    Add-TriggerUnique $p.directTriggers $t
                    $seenTasks[$taskKey] = $true
                }
            }
        }
        foreach ($hs in $p.hostedServices) {
            $t = [pscustomobject]@{ type = 'Service'; serviceName = $hs.name; displayName = $hs.displayName; startMode = $hs.startMode; state = $hs.state; serviceGrade = $hs.grade; source = 'SCM/PID' }
            Add-TriggerUnique $p.directTriggers $t
        }
    }
    $script:Timings['trigDirectMs'] = $sw.ElapsedMilliseconds - $trigMark; $trigMark = $sw.ElapsedMilliseconds
    $inheritCloneCache = @{}
    foreach ($p in $processList) {
        # 继承最近一个有直接触发源的父进程的触发源，解释 launcher → helper 链路。
        $inherited = @()
        foreach ($anc in $p.parentChain) {
            if ($anc.name -eq '(已退出)') { break }
            if ($processMap.ContainsKey([int]$anc.pid)) {
                $ap = $processMap[[int]$anc.pid]
                if ($ap.directTriggers.Count -gt 0) {
                    $ancestorPid = [int]$ap.pid
                    if (-not $inheritCloneCache.ContainsKey($ancestorPid)) {
                        $cloned = New-Object System.Collections.Generic.List[object]
                        foreach ($dt in $ap.directTriggers) {
                            $copy = [pscustomobject]@{}
                            foreach ($prop in $dt.PSObject.Properties) { $copy | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $prop.Value -Force }
                            $copy | Add-Member -NotePropertyName viaPid -NotePropertyValue $ancestorPid -Force
                            $copy | Add-Member -NotePropertyName viaName -NotePropertyValue $ap.name -Force
                            $cloned.Add($copy) | Out-Null
                        }
                        $inheritCloneCache[$ancestorPid] = $cloned.ToArray()
                    }
                    $inherited = $inheritCloneCache[$ancestorPid]
                    break
                }
            }
        }
        $p.inheritedTriggers = $inherited
        $all = New-Object System.Collections.Generic.List[object]
        foreach ($t in $p.directTriggers) { $all.Add($t) | Out-Null }
        foreach ($t in $inherited) { $all.Add($t) | Out-Null }
        $p.allTriggers = $all.ToArray()
    }

    $script:Timings['trigInheritMs'] = $sw.ElapsedMilliseconds - $trigMark
    $script:Timings['clsTriggersMs'] = $sw.ElapsedMilliseconds - $clsMark; $clsMark = $sw.ElapsedMilliseconds
    # ---------- 进程家族归并、活动家族与端口映射 ----------
    foreach ($p in $processList) {
        if ($p.hostType -eq 'svchost' -and $p.hostedServices.Count -gt 0) {
            $third = @($p.hostedServices | Where-Object { -not $_.isMicrosoft })
            if ($third.Count -gt 0) {
                $vendor = [string]$third[0].vendor
                if (-not $vendor) { $vendor = '第三方' }
                $p.vendor = $vendor; $p.product = 'svchost 服务宿主'
                $p.familyKey = 'svchost|' + $vendor
                $p.familyName = 'svchost 服务宿主 · ' + $vendor
                continue
            }
        }
        $org = if ($p.signerOrg) { $p.signerOrg } elseif ($p.isMicrosoft) { 'Microsoft Corporation' } else { '' }
        $winOs = ($p.meta.product -match '(?i)Windows.*Operating System|Microsoft.*Windows|Windows Operating System')
        $inWinDir = ($p.path -and $script:WinDirRegex.IsMatch($p.path))
        if ($p.isMicrosoft -and ($winOs -or $inWinDir)) {
            if ($p.isSecurity) { $fam = '安全防护' }
            elseif ($p.isHardware) { $fam = '硬件/驱动支撑' }
            else { $fam = '系统组件' }
            $p.vendor = 'Microsoft'; $p.familyKey = 'MicrosoftWindows|' + $fam; $p.familyName = 'Microsoft Windows · ' + $fam
        }
        else {
            $vendor = $p.meta.company
            if (-not $vendor -or $vendor -match '(?i)unknown') { $vendor = $org }
            if (-not $vendor) { $vendor = '未知厂商' }
            if ($p.signerOrg -and -not $p.isMicrosoft) { $vendor = $p.signerOrg }
            $prod = $p.meta.product
            if (-not $prod -or $prod -eq $p.name) {
                $leaf = if ($p.installDir) { [IO.Path]::GetFileName($p.installDir) } else { '' }
                if ($leaf) { $prod = "$($p.name) · $leaf" } else { $prod = $p.name }
            }
            $p.vendor = $vendor; $p.product = $prod
            $p.familyKey = $vendor + '|' + $prod
            $p.familyName = if ($prod -and $prod -ine $vendor) { "$prod · $vendor" } else { $prod }
        }
    }
    $activeFamilies = @{}
    foreach ($p in $processList) {
        if ($p.familyKey -and ($p.inActiveTree -or $p.hasVisibleWindow -or $p.isForeground)) { $activeFamilies[$p.familyKey] = $true }
    }
    foreach ($p in $processList) {
        $p.familyActive = [bool]($p.familyKey -and $activeFamilies.ContainsKey($p.familyKey) -and $p.familyKey -notlike 'MicrosoftWindows|*')
    }

    $netByPid = @{}
    foreach ($nr in $netRows) {
        $owner = [int]$nr.Pid
        if ($owner -le 0) { continue }
        if (-not $netByPid.ContainsKey($owner)) { $netByPid[$owner] = New-Object System.Collections.Generic.List[object] }
        $netByPid[$owner].Add($nr) | Out-Null
    }
    foreach ($p in $processList) {
        $rows = @()
        if ($netByPid.ContainsKey([int]$p.pid)) { $rows = $netByPid[[int]$p.pid].ToArray() }
        $listen = New-Object System.Collections.Generic.List[object]
        $outbound = New-Object System.Collections.Generic.List[object]
        $external = New-Object System.Collections.Generic.List[object]
        $seenL = @{}; $seenO = @{}; $seenE = @{}
        foreach ($r in $rows) {
            $proto = [string]$r.Protocol
            $la = [string]$r.LocalAddress; $lp = [int]$r.LocalPort
            if ($proto -eq 'TCP') {
                if ([int]$r.State -eq 2) {
                    $key = "$proto|$la|$lp"
                    if (-not $seenL.ContainsKey($key)) {
                        $seenL[$key] = $true
                        $listen.Add([pscustomobject]@{ protocol = 'TCP'; address = $la; port = $lp; state = 'LISTEN' }) | Out-Null
                    }
                }
                elseif ([int]$r.RemotePort -gt 0 -and $r.RemoteAddress) {
                    $ra = [string]$r.RemoteAddress; $rp = [int]$r.RemotePort
                    $st = Get-TcpStateText ([int]$r.State)
                    $key = "$ra|$rp|$st"
                    if (-not $seenO.ContainsKey($key)) {
                        $seenO[$key] = $true
                        $ob = [pscustomobject]@{ protocol = 'TCP'; localAddress = $la; localPort = $lp; remoteAddress = $ra; remotePort = $rp; state = $st }
                        $outbound.Add($ob) | Out-Null
                        if (-not (Test-LoopbackOrPrivate $ra)) {
                            $keyE = "$ra|$rp|$st"
                            if (-not $seenE.ContainsKey($keyE)) { $seenE[$keyE] = $true; $external.Add($ob) | Out-Null }
                        }
                    }
                }
            }
            elseif ($proto -eq 'UDP' -and $lp -gt 0) {
                $key = "$proto|$la|$lp"
                if (-not $seenL.ContainsKey($key)) {
                    $seenL[$key] = $true
                    $listen.Add([pscustomobject]@{ protocol = 'UDP'; address = $la; port = $lp; state = 'Bound' }) | Out-Null
                }
            }
        }
        $p.network = [pscustomobject]@{
            listening = @($listen | Select-Object -First 20)
            outbound = @($outbound | Select-Object -First 20)
            externalOutbound = @($external | Select-Object -First 20)
            listeningCount = $listen.Count; outboundCount = $outbound.Count; externalOutboundCount = $external.Count
            totalSockets = $rows.Count; truncated = ($listen.Count -gt 20 -or $outbound.Count -gt 20 -or $external.Count -gt 20)
        }
    }

    $script:Timings['clsFamilyNetMs'] = $sw.ElapsedMilliseconds - $clsMark; $clsMark = $sw.ElapsedMilliseconds
    # ---------- 进程分级 L1-L5 ----------
    foreach ($p in $processList) {
        $reasons = New-Object System.Collections.Generic.List[string]
        $grade = ''
        $nameLower = $p.name.ToLowerInvariant()
        $isCore = $script:CoreProcessSet.Contains($p.name)
        $sigStatus = $p.signature.status
        $invalidSig = ($sigStatus -eq 'NotSigned' -or $sigStatus -eq 'HashMismatch' -or $sigStatus -eq 'NotTrusted' -or $sigStatus -eq 'InvalidUsage' -or $sigStatus -like 'Invalid(*' -or $sigStatus -eq 'Unreadable')
        $active = ($p.inActiveTree -or $p.hasVisibleWindow -or $p.isForeground)
        $tempPath = ($p.path -and $p.path -match $script:TempLikeRegex)
        # 1) svchost：按实际承载服务拆解，禁止笼统归入系统核心
        if ($p.hostType -eq 'svchost') {
            $hs = @($p.hostedServices)
            if ($hs.Count -eq 0) {
                if ($p.isMicrosoft -and $p.isValidSignature) {
                    $grade = 'L2'; $reasons.Add('Microsoft 签名 svchost，但未解析到承载服务（可能是普通权限盲区，管理员复核）')
                }
                else { $grade = 'L5'; $reasons.Add('svchost 未解析到承载服务且缺少可信 Microsoft 签名') }
            }
            else {
                $grades = @($hs | ForEach-Object { $_.grade })
                $svcNames = @($hs | ForEach-Object { $_.name })
                if ($grades -contains 'S5') { $grade = 'L5'; $reasons.Add('svchost 承载疑似残留/不可信服务：' + (($hs | Where-Object { $_.grade -eq 'S5' } | ForEach-Object { $_.name }) -join ', ')) }
                elseif ($grades -contains 'S4') { $grade = 'L4'; $reasons.Add('svchost 承载第三方伴生服务：' + (($hs | Where-Object { $_.grade -eq 'S4' } | ForEach-Object { $_.name }) -join ', ')) }
                elseif ($grades -contains 'S2') { $grade = 'L2'; $reasons.Add('svchost 承载硬件/安全底层服务：' + (($hs | Where-Object { $_.grade -eq 'S2' } | ForEach-Object { $_.name }) -join ', ')) }
                elseif ($grades -contains 'S3') { $grade = 'L3'; $reasons.Add('svchost 承载 Windows 非核心/按需服务：' + (($hs | Where-Object { $_.grade -eq 'S3' } | ForEach-Object { $_.name }) -join ', ')) }
                else { $grade = 'L1'; $reasons.Add('svchost 仅承载 Windows 核心系统服务：' + ($svcNames -join ', ')) }
            }
        }
        elseif ($p.hostType -eq 'rundll32') {
            $dllSig = if ($p.hostDllSignature) { $p.hostDllSignature.status } else { 'PathUnavailable' }
            $dllMs = if ($p.hostDllSignature) { Test-MicrosoftSignature $p.hostDllSignature } else { $false }
            $dllValid = ($dllSig -eq 'Valid')
            if (-not $p.hostDll -or -not (Test-Path -LiteralPath $p.hostDll -PathType Leaf)) { $grade = 'L5'; $reasons.Add('rundll32 未解析到 DLL 或 DLL 不存在，不能归为系统核心') }
            elseif (-not $dllValid) { $grade = 'L5'; $reasons.Add('rundll32 宿主 DLL 签名未通过：' + $dllSig) }
            elseif ($dllMs) { $grade = 'L2'; $reasons.Add('rundll32 宿主 DLL 为 Microsoft 签名（仍按 DLL 归属而非笼统系统核心）') }
            else { $grade = 'L4'; $reasons.Add('rundll32 宿主第三方 DLL（签名有效），需看父链/触发源') }
        }
        elseif ($p.hostType -eq 'dllhost') {
            if ($null -ne $p.comInfo -and $p.comInfo.server) { $grade = 'L4'; $reasons.Add('COM 代理宿主 dllhost，承载组件 ' + $p.comInfo.clsid + '：' + $p.comInfo.name) }
            elseif ($p.isMicrosoft -and $p.isValidSignature) { $grade = 'L2'; $reasons.Add('Microsoft 签名 COM 代理宿主 dllhost（未能解析具体 CLSID）') }
            else { $grade = 'L5'; $reasons.Add('dllhost 未解析到 COM 组件且缺少可信签名') }
        }
        elseif ($isCore) {
            $grade = 'L1'; $reasons.Add('Windows 内核/关键系统基石进程')
        }
        elseif ($tempPath -and -not $active) {
            $grade = 'L5'; $reasons.Add('可执行文件位于临时/下载/公共目录，且无前台窗口')
        }
        elseif ($p.isSecurity -and $p.isValidSignature) {
            $grade = 'L2'; $reasons.Add('合法安全防护组件（数字签名有效）')
        }
        elseif ($p.isHardware -and $p.isValidSignature) {
            $grade = 'L2'; $reasons.Add('硬件驱动/控制面板配套组件（数字签名有效）')
        }
        elseif ($p.hostedServices.Count -gt 0) {
            $grades = @($p.hostedServices | ForEach-Object { $_.grade })
            if ($grades -contains 'S5') { $grade = 'L5'; $reasons.Add('进程承载 S5 服务') }
            elseif ($grades -contains 'S4') { $grade = 'L4'; $reasons.Add('进程承载第三方伴生服务') }
            elseif ($grades -contains 'S2') { $grade = 'L2'; $reasons.Add('进程承载硬件/安全服务') }
            elseif ($grades -contains 'S3') { $grade = 'L3'; $reasons.Add('进程承载 Windows 非核心/按需服务') }
            else { $grade = 'L1'; $reasons.Add('进程仅承载 Windows 核心系统服务') }
        }
        elseif ($p.isMicrosoft -and $script:WinDirRegex.IsMatch([string]$p.path)) {
            if ($p.name -match $script:UpdateRegex -or ($p.cmdline -and $p.cmdline -match $script:UpdateRegex) -or $p.name -in @('MoUsoCoreWorker.exe','TiWorker.exe','TrustedInstaller.exe','CompatTelRunner.exe','WaaSMedicAgent.exe')) {
                if ($active) { $grade = 'L3'; $reasons.Add('Microsoft 更新/遥测组件，当前有前台窗口或属于前台进程树') }
                else { $grade = 'L4'; $reasons.Add('Microsoft 自动更新/遥测后台组件') }
            }
            elseif ($active -or $p.familyActive -or $p.isDevRuntime -or $script:ShellRuntimeSet.Contains($p.name)) {
                $grade = 'L3'; $reasons.Add('Windows Shell/运行时/当前活动进程')
            }
            elseif ($p.name -match $script:BackgroundRegex) {
                $grade = 'L4'; $reasons.Add('Microsoft 签名后台辅助组件')
            }
            else {
                $grade = 'L4'; $reasons.Add('Microsoft 签名后台系统组件（无前台窗口；非 L1 核心）')
            }
        }
        elseif ($p.isMicrosoft) {
            if ($active -or $p.familyActive -or $p.isDevRuntime) { $grade = 'L3'; $reasons.Add('Microsoft 签名的当前使用/运行时组件') }
            elseif ($p.allTriggers.Count -gt 0 -or $p.name -match $script:BackgroundRegex) { $grade = 'L4'; $reasons.Add('Microsoft 签名后台组件/升级助手') }
            else { $grade = 'L4'; $reasons.Add('Microsoft 签名常驻后台组件，未发现前台窗口') }
        }
        elseif ($p.isValidSignature) {
            if ($active -or $p.familyActive -or ($p.isDevRuntime -and $p.allTriggers.Count -eq 0)) {
                $grade = 'L3'; $reasons.Add($(if ($active -or $p.familyActive) { '当前前台/可见窗口软件家族或运行时子进程' } else { '已签名开发工具/运行时宿主（非自启）' }))
            }
            elseif ($p.allTriggers.Count -gt 0 -or $p.name -match $script:BackgroundRegex) {
                $grade = 'L4'; $reasons.Add('已签名第三方后台常驻/更新/辅助组件')
            }
            else {
                $grade = 'L4'; $reasons.Add('已签名但无前台窗口的后台常驻项（先按 L4 观察拉起链）')
            }
        }
        elseif ($p.isDevRuntime -and $active) {
            $grade = 'L3'; $reasons.Add('用户当前使用的开发工具/运行时宿主（文件签名未通过或未签名）')
        }
        elseif (-not $p.path -and $sigStatus -eq 'PathUnavailable') {
            if ($nameLower -match $script:KnownHardwareProcessRegex) {
                $grade = 'L2'; $reasons.Add('受保护进程路径不可读；可执行文件名匹配已知硬件/外设厂商组件，建议管理员复核路径与签名')
            }
            elseif ($nameLower -match $script:SecurityRegex) {
                $grade = 'L2'; $reasons.Add('受保护进程路径不可读；可执行文件名匹配安全防护组件，建议管理员复核路径与签名')
            }
            else {
                $grade = 'L4'; $reasons.Add('路径/签名不可读（受保护或权限不足），证据不足，不按 L5 推断；建议管理员复核')
            }
        }
        elseif (-not $tempPath -and $p.meta -and (Test-KnownVendorText ("$($p.meta.product) $($p.meta.company) $($p.meta.description)"))) {
            if ($active -or $p.familyActive) {
                $grade = 'L3'; $reasons.Add('已安装的已知软件（缺少有效数字签名，开源/自编译版本常见）且处于活动家族')
            }
            else {
                $grade = 'L4'; $reasons.Add('已安装的已知软件（缺少有效数字签名，开源/自编译版本常见），无前台窗口')
            }
        }
        else {
            $grade = 'L5'; $reasons.Add('缺少有效数字签名或签名未通过：' + $sigStatus)
            if ($tempPath) { $reasons.Add('路径位于临时/下载/公共目录') }
            elseif ($p.parentMissing) { $reasons.Add('父进程已退出，且无有效签名/已知厂商归属') }
        }
        $p.grade = $grade; $p.gradeReasons = Get-UniqueStrings $reasons
        $p.gradeLabel = switch ($grade) {
            'L1' { '系统内核与关键基石' } 'L2' { '硬件驱动与安全底座' } 'L3' { '当前主动使用与运行时依赖' }
            'L4' { '后台常驻助手、自动更新与遥测组件' } 'L5' { '疑似冗余/孤立残留/无签名或未知来源' } default { '未分级' }
        }
        if ($grade -in @('L3', 'L4', 'L5')) {
            $p.purpose = Get-ProcessPurpose $p
            $p.closeGuide = if ($grade -in @('L4', 'L5')) { Get-CloseGuide $p } else { '' }
        }
        else { $p.purpose = ''; $p.closeGuide = '' }
        if ($grade -eq 'L5') {
            $clues = New-Object System.Collections.Generic.List[string]
            if ($p.orphan) {
                $clues.Add('孤儿进程：父 PID ' + $p.parentPid + ' 已不在进程快照中')
                $peers = @()
                if ($p.startUtc -and $p.installDir) {
                    $pStart = $null; try { $pStart = [datetime]::Parse($p.startUtc).ToUniversalTime() } catch { }
                    if ($pStart) {
                        foreach ($op in $processList) {
                            if ([int]$op.pid -eq [int]$p.pid) { continue }
                            if ($op.installDir -and $op.installDir -ieq $p.installDir -and $op.startUtc) {
                                try {
                                    $oStart = [datetime]::Parse($op.startUtc).ToUniversalTime()
                                    $delta = [math]::Abs(($oStart - $pStart).TotalSeconds)
                                    if ($delta -le 120) { $peers += [pscustomobject]@{ pid = [int]$op.pid; name = $op.name; deltaSeconds = [math]::Round($delta,1) } }
                                } catch { }
                            }
                        }
                    }
                    if ($peers.Count -gt 0) { $clues.Add('同目录同时间窗（±120 秒）进程：' + (($peers | Select-Object -First 5 | ForEach-Object { '{0}(PID {1}, Δ{2}s)' -f $_.name, $_.pid, $_.deltaSeconds }) -join '; ')) }
                    $files = @()
                    try {
                        $dirEntries = @(Get-ChildItem -LiteralPath $p.installDir -File -Force -ErrorAction SilentlyContinue | Select-Object -First 60)
                        foreach ($fe in $dirEntries) {
                            try {
                                $delta = [math]::Abs(($fe.CreationTimeUtc - $pStart).TotalSeconds)
                                if ($delta -le $OrphanFileWindowSec) { $files += [pscustomobject]@{ name = $fe.Name; creationUtc = (Format-IsoUtc $fe.CreationTimeUtc); deltaSeconds = [math]::Round($delta,1) } }
                            } catch { }
                        }
                    }
                    catch { }
                    if ($files.Count -gt 0) { $clues.Add('同目录安装特征文件（进程启动前后 ±' + $OrphanFileWindowSec + ' 秒内创建，最多 5 个）：' + (($files | Select-Object -First 5 | ForEach-Object { $_.name }) -join ', ')) }
                }
            }
            $p.orphanClues = $clues.ToArray()
        }
        else { $p.orphanClues = @() }
    }
    $script:Timings['clsProcessMs'] = $sw.ElapsedMilliseconds - $clsMark
    $script:Timings['classifyMs'] = $sw.ElapsedMilliseconds

    # ---------- 脚本侧预聚合（折叠 L1/L2、S1-S3，保留 L3-L5、S4/S5） ----------
    $script:SwTotal.Stop()
    $sampleSeconds = [math]::Round($script:SwTotal.Elapsed.TotalSeconds, 2)
    $processGroups = New-GroupBuckets $processList
    $serviceGroups = New-GroupBuckets $svcData

    $processGradeSummary = New-Object System.Collections.Generic.List[object]
    foreach ($grade in @('L1', 'L2', 'L3', 'L4', 'L5')) {
        $items = @($processList | Where-Object { $_.grade -eq $grade })
        $mem = 0.0; $cpu = 0.0
        foreach ($it in $items) { if ($null -ne $it.memoryMB) { $mem += [double]$it.memoryMB }; if ($null -ne $it.cpuSec) { $cpu += [double]$it.cpuSec } }
        $groupCount = @($processGroups.Values | Where-Object { $_.grade -eq $grade }).Count
        $processGradeSummary.Add([pscustomobject]@{ grade = $grade; label = (Get-ProcessGradeLabel $grade); processCount = $items.Count; groupCount = $groupCount; memoryMB = [math]::Round($mem, 2); cpuSec = [math]::Round($cpu, 3) }) | Out-Null
    }
    $serviceGradeSummary = New-Object System.Collections.Generic.List[object]
    foreach ($grade in @('S1', 'S2', 'S3', 'S4', 'S5')) {
        $items = @($svcData | Where-Object { $_.grade -eq $grade })
        $mem = 0.0; $cpu = 0.0
        foreach ($it in $items) { if ($null -ne $it.memoryMB) { $mem += [double]$it.memoryMB }; if ($null -ne $it.cpuSec) { $cpu += [double]$it.cpuSec } }
        $groupCount = @($serviceGroups.Values | Where-Object { $_.grade -eq $grade }).Count
        $serviceGradeSummary.Add([pscustomobject]@{ grade = $grade; label = (Get-ServiceGradeLabel $grade); serviceCount = $items.Count; groupCount = $groupCount; memoryMB = [math]::Round($mem, 2); cpuSec = [math]::Round($cpu, 3) }) | Out-Null
    }

    $processGroupsOut = New-Object System.Collections.Generic.List[object]
    foreach ($g in @($processGroups.Values | Sort-Object grade, family)) {
        $compact = ($g.grade -in @('L1', 'L2'))
        $memberOut = New-Object System.Collections.Generic.List[object]
        $mem = 0.0; $cpu = 0.0
        foreach ($m in $g.members) {
            if ($compact) { $memberOut.Add((ConvertTo-ProcessCompact $m)) | Out-Null }
            else { $memberOut.Add((ConvertTo-ProcessFull $m)) | Out-Null }
            if ($null -ne $m.memoryMB) { $mem += [double]$m.memoryMB }
            if ($null -ne $m.cpuSec) { $cpu += [double]$m.cpuSec }
        }
        $names = @($memberOut | ForEach-Object { $_.name } | Select-Object -Unique)
        $pids = @($memberOut | ForEach-Object { $_.pid } | Select-Object -First 40)
        $signatureSummary = @(Get-GroupSignatureSummary $memberOut)
        $reasons = @($g.members | ForEach-Object { @($_.gradeReasons) } | Select-Object -Unique | Select-Object -First 6)
        $processGroupsOut.Add([pscustomobject]@{
                grade = $g.grade; gradeLabel = (Get-ProcessGradeLabel $g.grade); family = $g.family; familyKey = $g.familyKey
                vendor = $g.vendor; product = $g.product; installDir = $g.installDir
                count = $memberOut.Count; names = $names; pids = $pids; totalMemoryMB = [math]::Round($mem, 2); totalCpuSec = [math]::Round($cpu, 3)
                signatureSummary = $signatureSummary; reasons = $reasons; members = $memberOut.ToArray()
            }) | Out-Null
    }

    $serviceGroupsOut = New-Object System.Collections.Generic.List[object]
    foreach ($g in @($serviceGroups.Values | Sort-Object grade, family)) {
        $compact = ($g.grade -in @('S1', 'S2', 'S3'))
        $memberOut = New-Object System.Collections.Generic.List[object]
        $mem = 0.0; $cpu = 0.0
        foreach ($m in $g.members) {
            if ($compact) { $memberOut.Add((ConvertTo-ServiceCompact $m)) | Out-Null }
            else { $memberOut.Add((ConvertTo-ServiceFull $m)) | Out-Null }
            if ($null -ne $m.memoryMB) { $mem += [double]$m.memoryMB }
            if ($null -ne $m.cpuSec) { $cpu += [double]$m.cpuSec }
        }
        $names = @($memberOut | ForEach-Object { $_.name } | Select-Object -Unique)
        $pids = @($memberOut | ForEach-Object { $_.pid } | Where-Object { $_ -gt 0 } | Select-Object -Unique -First 40)
        $signatureSummary = @(Get-GroupSignatureSummary $memberOut)
        $reasons = @($g.members | ForEach-Object { @($_.gradeReasons) } | Select-Object -Unique | Select-Object -First 6)
        $serviceGroupsOut.Add([pscustomobject]@{
                grade = $g.grade; gradeLabel = (Get-ServiceGradeLabel $g.grade); family = $g.family; familyKey = $g.familyKey
                vendor = $g.vendor; product = $g.product; installDir = $g.installDir
                count = $memberOut.Count; names = $names; pids = $pids; totalMemoryMB = [math]::Round($mem, 2); totalCpuSec = [math]::Round($cpu, 3)
                signatureSummary = $signatureSummary; reasons = $reasons; members = $memberOut.ToArray()
            }) | Out-Null
    }

    $osName = 'Windows'; $osVersion = ''
    try {
        $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        if ($cv.ProductName) { $osName = [string]$cv.ProductName }
        $osVersion = ('{0} (build {1}.{2})' -f [string]$cv.DisplayVersion, [string]$cv.CurrentBuild, [string]$cv.UBR)
    }
    catch { }
    $driverCount = @($svcData | Where-Object { $_.serviceType -match 'Driver' }).Count
    $generatedLocal = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
    $generatedUtc = [DateTime]::UtcNow.ToString('o')
    $script:Timings['totalWallMs'] = $script:SwTotal.ElapsedMilliseconds
    $timingsOut = [ordered]@{}
    foreach ($k in $script:Timings.Keys) { $timingsOut[$k] = $script:Timings[$k] }

    if ($sigResult.CatalogDeferred -gt 0) {
        Add-BlindSpot ('有 {0} 个 Windows 目录内、公司元数据为 Microsoft 的 PE 未做目录签名回退校验（快速路径标记为 CatalogUnverified，不替代嵌入签名 Valid）。' -f $sigResult.CatalogDeferred)
    }
    $taskGradeSummary = New-Object System.Collections.Generic.List[object]
    foreach ($g in @('T1', 'T2', 'T3', 'T4', 'T5')) {
        $items = @($taskItems | Where-Object { $_.grade -eq $g })
        $taskGradeSummary.Add([pscustomobject]@{
            grade = $g; label = (Get-TaskGradeLabel $g); count = $items.Count
            enabled = @($items | Where-Object { $_.enabled }).Count; disabled = @($items | Where-Object { -not $_.enabled }).Count
        }) | Out-Null
    }
    $taskMsCount = @($taskItems | Where-Object { $_.isMicrosoftWindowsPath }).Count
    $enabledTaskCount = @($taskItems | Where-Object { $_.enabled }).Count
    $disabledTaskCount = @($taskItems | Where-Object { -not $_.enabled }).Count
    $stats = [pscustomobject]@{
        totalTasks = $taskItems.Count; enabledTasks = $enabledTaskCount; disabledTasks = $disabledTaskCount
        microsoftWindowsTasks = $taskMsCount; nonMicrosoftTasks = ($taskItems.Count - $taskMsCount)
        taskGradeCounts = [pscustomobject]$taskGradeCounts
        totalProcesses = $processList.Count; totalServices = $svcData.Count; driverServices = $driverCount
        nonDriverServices = ($svcData.Count - $driverCount); uniqueSignaturePaths = $sigResult.UniquePaths; existingSignaturePaths = $sigResult.ExistingPaths
        signatureReferences = $sigResult.RefCount; signatureCacheHits = $sigResult.CacheHits; embeddedVerified = $sigResult.EmbeddedChecked; fallbackVerified = $sigResult.FallbackChecked
        catalogUnverifiedFastPath = $sigResult.CatalogDeferred
        missingSignaturePaths = $sigResult.Missing; enabledNonMicrosoftTasks = $scheduledTasks.Count; runEntries = $runTriggers.Count; startupEntries = $startupEntries.Count
        networkRows = $netRows.Count; blindSpotCount = $script:BlindSpots.Count; sampleSeconds = $sampleSeconds
    }

    # ---------- 可选：全量原始 JSON ----------
    if ($RawOut) {
        $rawPath = [IO.Path]::GetFullPath($RawOut)
        $rawDir = [IO.Path]::GetDirectoryName($rawPath)
        if ($rawDir -and -not (Test-Path -LiteralPath $rawDir -PathType Container)) { New-Item -ItemType Directory -Path $rawDir -Force | Out-Null }
        $rawTasks = New-Object System.Collections.Generic.List[object]
        foreach ($rawIt in $taskItems) { $rawTasks.Add((ConvertTo-TaskOut $rawIt $true)) | Out-Null }
        $rawProc = New-Object System.Collections.Generic.List[object]
        foreach ($rawIt in $processList) { $rawProc.Add((ConvertTo-ProcessFull $rawIt)) | Out-Null }
        $rawSvc = New-Object System.Collections.Generic.List[object]
        foreach ($rawIt in $svcData) { $rawSvc.Add((ConvertTo-ServiceFull $rawIt)) | Out-Null }
        $rawReport = [pscustomobject]@{
            schema = 'ops-win-provenance-raw/v1'; toolVersion = $script:ToolVersion; generatedAtUtc = $generatedUtc; generatedAtLocal = $generatedLocal
            readOnly = $true; admin = $isAdmin; host = $env:COMPUTERNAME; os = $osName; osVersion = $osVersion
            stats = $stats; timingsMs = [pscustomobject]$timingsOut; blindSpots = $script:BlindSpots.ToArray()
            processes = $rawProc.ToArray()
            services = $rawSvc.ToArray()
            tasks = $rawTasks.ToArray()
            taskGradeSummary = $taskGradeSummary.ToArray()
            scheduledTasks = $scheduledTasks.ToArray(); runEntries = $runTriggers.ToArray(); startupEntries = $startupEntries.ToArray(); networkRows = @($netRows)
        }
        $rawJson = ConvertTo-Json -InputObject (Protect-ReportStrings $rawReport) -Depth 14
        [IO.File]::WriteAllText($rawPath, $rawJson, $script:Utf8NoBom)
        [Console]::Error.WriteLine('已写入全量原始 JSON：' + $rawPath)
    }

    # ---------- Markdown ----------
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('# Windows 进程溯源 / 服务溯源 / 计划任务追源报告（只读）')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine(('- 生成时间（本地）：{0} ｜ UTC：{1}' -f $generatedLocal, $generatedUtc))
    [void]$sb.AppendLine(('- 主机：{0} ｜ {1} {2} ｜ 权限：{3}' -f $env:COMPUTERNAME, $osName, $osVersion, $(if ($isAdmin) { '管理员（可补充受保护进程细节）' } else { '普通权限（部分受保护进程存在盲区）' })))
    [void]$sb.AppendLine(('- 采样耗时：{0} 秒（采集+关联+分级，不含报告格式化/写文件） ｜ 进程 {1} 个 ｜ 服务 {2} 个（其中驱动/内核类 {3} 个） ｜ 计划任务 {4} 个（启用 {5} / 禁用 {6}）' -f $sampleSeconds, $processList.Count, $svcData.Count, $driverCount, $taskItems.Count, $enabledTaskCount, $disabledTaskCount))
    [void]$sb.AppendLine('- 只读护栏：本工具默认只读；不结束进程、不修改服务启动类型、不删除注册表或计划任务、不禁用/修改任何计划任务。`-Output` / `-RawOut` 仅写诊断报告文件。')
    [void]$sb.AppendLine('- 分级说明：L1-L5（进程）、S1-S5（服务）与 T1-T5（计划任务）是“溯源级别”，不是变更风险定级。清理、禁用任务/服务/自启或结束进程属于后续变更，需走 ops-change-safety 的确认与回滚流程。')
    [void]$sb.AppendLine(('- 采集统计：唯一路径 {0}（已存在 {1}，验签引用 {2}，缓存命中节省 {3} 次重复验签；内嵌验签/回退验签/目录快路径 {4}/{5}/{6}）；计划任务 {7} 个（\Microsoft\Windows 原生 {8} 个 / 第三方及其它 {9} 个；T1-T5 = {10}/{11}/{12}/{13}/{14}）；启用非 Microsoft 计划任务 {15} 个；Run/RunOnce {16} 条；启动文件夹 {17} 项；端口记录 {18} 条。' -f $sigResult.UniquePaths, $sigResult.ExistingPaths, $sigResult.RefCount, $sigResult.CacheHits, $sigResult.EmbeddedChecked, $sigResult.FallbackChecked, $sigResult.CatalogDeferred, $taskItems.Count, $taskMsCount, ($taskItems.Count - $taskMsCount), $taskGradeCounts['T1'], $taskGradeCounts['T2'], $taskGradeCounts['T3'], $taskGradeCounts['T4'], $taskGradeCounts['T5'], $scheduledTasks.Count, $runTriggers.Count, $startupEntries.Count, $netRows.Count))

    if ($Mode -in @('All', 'Process')) {
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('## 进程溯源（L1–L5）')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('| 级别 | 含义 | 进程数 | 家族组 | 内存 MB |')
        [void]$sb.AppendLine('|---|---|---:|---:|---:|')
        foreach ($gs in $processGradeSummary) { [void]$sb.AppendLine(('| {0} | {1} | {2} | {3} | {4} |' -f $gs.grade, $gs.label, $gs.processCount, $gs.groupCount, $gs.memoryMB)) }
        foreach ($grade in @('L1', 'L2', 'L3', 'L4', 'L5')) {
            $gs = @($processGradeSummary | Where-Object { $_.grade -eq $grade })[0]
            $groups = @($processGroupsOut | Where-Object { $_.grade -eq $grade })
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine(('### {0} {1}（{2} 个进程，{3} 个家族组）' -f $grade, (Get-ProcessGradeLabel $grade), $gs.processCount, $gs.groupCount))
            if ($groups.Count -eq 0) { [void]$sb.AppendLine('（无）'); continue }
            if ($grade -in @('L1', 'L2', 'L3')) {
                foreach ($g in $groups) {
                    $memberSummary = Get-ProcessMemberSummaryLine $g.members 12
                    [void]$sb.AppendLine(('- **{0}**：{1} 个进程，约 {2} MB；签名：{3}；成员：{4}' -f $g.family, $g.count, $g.totalMemoryMB, (Get-GroupSignatureSummary $g.members), $memberSummary))
                    if ($g.reasons.Count -gt 0) { [void]$sb.AppendLine('  - 折叠理由：' + ((@($g.reasons) | Select-Object -First 3) -join '；')) }
                }
            }
            elseif ($grade -eq 'L4') {
                foreach ($g in $groups) {
                    [void]$sb.AppendLine(('- **{0}**（{1} 个进程，约 {2} MB）' -f $g.family, $g.count, $g.totalMemoryMB))
                    [void]$sb.AppendLine('  - 签名：' + (Get-GroupSignatureSummary $g.members))
                    foreach ($m in $g.members) {
                        $tr = Get-TriggerText $m.allTriggers 5
                        [void]$sb.AppendLine(('  - **PID {0} · {1}** — 用途：{2}；触发源：{3}' -f $m.pid, $m.name, $m.purpose, $tr))
                        $cmdShow = if ($m.commandLine) { Truncate-Text $m.commandLine 260 } else { '（未取得）' }
                        [void]$sb.AppendLine('    - 路径：`' + (Truncate-Text $m.path 300) + '`；命令：`' + $cmdShow + '`')
                    }
                    $guides = @($g.members | ForEach-Object { $_.closeGuide } | Where-Object { $_ } | Select-Object -Unique)
                    foreach ($guide in @($guides | Select-Object -First 3)) { [void]$sb.AppendLine('  - 人话版关闭指引：' + $guide) }
                }
            }
            else {
                foreach ($g in $groups) {
                    [void]$sb.AppendLine(('- **{0}**（{1} 个进程，约 {2} MB）' -f $g.family, $g.count, $g.totalMemoryMB))
                    [void]$sb.AppendLine('  - 签名：' + (Get-GroupSignatureSummary $g.members))
                    foreach ($m in $g.members) {
                        foreach ($line in (Get-ProcessDetailLines $m)) { [void]$sb.AppendLine('  ' + $line) }
                    }
                }
            }
        }
    }

    if ($Mode -in @('All', 'Service')) {
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('## 服务溯源（S1–S5）')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('| 级别 | 含义 | 服务数 | 家族组 | 进程内存 MB |')
        [void]$sb.AppendLine('|---|---|---:|---:|---:|')
        foreach ($gs in $serviceGradeSummary) { [void]$sb.AppendLine(('| {0} | {1} | {2} | {3} | {4} |' -f $gs.grade, $gs.label, $gs.serviceCount, $gs.groupCount, $gs.memoryMB)) }
        foreach ($grade in @('S1', 'S2', 'S3', 'S4', 'S5')) {
            $gs = @($serviceGradeSummary | Where-Object { $_.grade -eq $grade })[0]
            $groups = @($serviceGroupsOut | Where-Object { $_.grade -eq $grade })
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine(('### {0} {1}（{2} 个服务，{3} 个家族组）' -f $grade, (Get-ServiceGradeLabel $grade), $gs.serviceCount, $gs.groupCount))
            if ($groups.Count -eq 0) { [void]$sb.AppendLine('（无）'); continue }
            if ($grade -in @('S1', 'S2', 'S3')) {
                foreach ($g in $groups) {
                    $runN = @($g.members | Where-Object { $_.state -eq 'Running' }).Count
                    $stopN = @($g.members | Where-Object { $_.state -eq 'Stopped' }).Count
                    $sample = @($g.members | Select-Object -First 12 | ForEach-Object { '{0}({1}/{2})' -f $_.name, $_.state, $_.startMode })
                    [void]$sb.AppendLine(('- **{0}**：{1} 个服务（Running {2} / Stopped {3}）；签名：{4}；示例：{5}{6}' -f $g.family, $g.count, $runN, $stopN, (Get-GroupSignatureSummary $g.members), ($sample -join '、'), $(if ($g.count -gt 12) { ' 等' } else { '' })))
                    if ($g.reasons.Count -gt 0) { [void]$sb.AppendLine('  - 折叠理由：' + ((@($g.reasons) | Select-Object -First 3) -join '；')) }
                }
            }
            elseif ($grade -eq 'S4') {
                foreach ($g in $groups) {
                    [void]$sb.AppendLine(('- **{0}**（{1} 个服务；签名：{2}）' -f $g.family, $g.count, (Get-GroupSignatureSummary $g.members)))
                    foreach ($m in $g.members) {
                        [void]$sb.AppendLine(('  - **{0}**（{1}） — 状态 {2}；启动 {3}；PID {4}；内存 {5} MB' -f $m.name, $m.displayName, $m.state, $m.startMode, $m.pid, $(if ($null -ne $m.memoryMB) { $m.memoryMB } else { '未知' })))
                        [void]$sb.AppendLine('    - 归属/用途：' + $m.familyName + '；' + $m.purpose)
                        [void]$sb.AppendLine('    - 二进制：`' + (Truncate-Text $m.primaryPath 300) + '`；签名：' + (Get-AuthenticodeSignatureStatusText $m.signature))
                        [void]$sb.AppendLine('    - 依赖：' + $(if (@($m.dependencies).Count -gt 0) { (@($m.dependencies) -join ', ') } else { '无' }) + '；被依赖：' + $(if (@($m.dependentServices).Count -gt 0) { (@($m.dependentServices) -join ', ') } else { '无' }))
                        [void]$sb.AppendLine('    - 合法管理方式：' + $m.closeGuide)
                    }
                }
            }
            else {
                foreach ($g in $groups) {
                    [void]$sb.AppendLine(('- **{0}**（{1} 个服务，疑似冗余/待核验）' -f $g.family, $g.count))
                    foreach ($m in $g.members) {
                        foreach ($line in (Get-ServiceDetailLines $m)) { [void]$sb.AppendLine('  ' + $line) }
                    }
                }
            }
        }
    }

    if ($Mode -in @('All', 'Task')) {
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('## 计划任务追源（T1–T5）')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('| 级别 | 含义 | 任务数 | 启用 | 禁用 |')
        [void]$sb.AppendLine('|---|---|---:|---:|---:|')
        foreach ($gs in $taskGradeSummary) { [void]$sb.AppendLine(('| {0} | {1} | {2} | {3} | {4} |' -f $gs.grade, $gs.label, $gs.count, $gs.enabled, $gs.disabled)) }
        foreach ($grade in @('T1', 'T2', 'T3', 'T4', 'T5')) {
            $gs = @($taskGradeSummary | Where-Object { $_.grade -eq $grade })[0]
            $items = @($taskItems | Where-Object { $_.grade -eq $grade })
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine(('### {0} {1}（{2} 个任务）' -f $grade, (Get-TaskGradeLabel $grade), $gs.count))
            if ($items.Count -eq 0) { [void]$sb.AppendLine('（无）'); continue }
            if ($grade -eq 'T1') {
                $folderMap = @{}
                $folderOrder = New-Object System.Collections.Generic.List[string]
                foreach ($it in $items) {
                    $p = [string]$it.path
                    $si = $p.LastIndexOf('\')
                    $fld = if ($si -gt 0) { $p.Substring(0, $si) } else { '\' }
                    if (-not $folderMap.ContainsKey($fld)) { $folderMap[$fld] = New-Object System.Collections.Generic.List[object]; $folderOrder.Add($fld) }
                    $folderMap[$fld].Add($it)
                }
                foreach ($fld in @($folderOrder | Sort-Object)) {
                    $subList = $folderMap[$fld]
                    $sub = @($subList.ToArray())
                    $en = @($sub | Where-Object { $_.enabled }).Count
                    [void]$sb.AppendLine(('- `{0}`：{1} 个任务（启用 {2} / 禁用 {3}）' -f $fld, $sub.Count, $en, ($sub.Count - $en)))
                }
            }
            elseif ($grade -in @('T2', 'T3')) {
                $groups23 = @($items | Group-Object -Property familyKey | Sort-Object -Property @{ Expression = { $_.Count }; Descending = $true })
                foreach ($g in $groups23) {
                    $grp = @($g.Group)
                    $sampleItems = @($grp | Select-Object -First 3 | ForEach-Object { [string]$_.name })
                    $en = @($grp | Where-Object { $_.enabled }).Count
                    [void]$sb.AppendLine(('- **{0}**（厂商：{1}）：{2} 个任务（启用 {3} / 禁用 {4}）；示例：{5}' -f [string]$grp[0].familyName, [string]$grp[0].vendor, $g.Count, $en, ($g.Count - $en), ($sampleItems -join '、')))
                }
            }
            elseif ($grade -eq 'T4') {
                $groups4 = @($items | Group-Object -Property familyKey | Sort-Object -Property @{ Expression = { $_.Count }; Descending = $true })
                $shown = 0
                foreach ($g in $groups4) {
                    $grp = @($g.Group)
                    [void]$sb.AppendLine(('#### 家族组：{0}（{1} 个任务）' -f [string]$grp[0].familyName, $g.Count))
                    foreach ($it in $grp) {
                        if ($shown -ge 80) { break }
                        foreach ($line in (Get-TaskDetailLines $it)) { [void]$sb.AppendLine($line) }
                        [void]$sb.AppendLine('')
                        $shown++
                    }
                    if ($shown -ge 80) { break }
                }
                if ($items.Count -gt $shown) { [void]$sb.AppendLine(('- 其余 {0} 个 T4 任务见 JSON 输出。' -f ($items.Count - $shown))) }
            }
            else {
                $shown = 0
                foreach ($it in @($items | Sort-Object -Property path)) {
                    if ($shown -ge 30) { break }
                    foreach ($line in (Get-TaskDetailLines $it -FullEvidence)) { [void]$sb.AppendLine($line) }
                    [void]$sb.AppendLine('')
                    $shown++
                }
                if ($items.Count -gt $shown) { [void]$sb.AppendLine(('- 其余 {0} 个 T5 任务见 JSON 输出（完整 XML 在原始 JSON）。' -f ($items.Count - $shown))) }
            }
        }
    }

    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 盲区与限制')
    if ($script:BlindSpots.Count -eq 0) { [void]$sb.AppendLine('- 无已知采集盲区（管理员权限下可进一步减少受保护进程盲区）。') }
    else { foreach ($b in $script:BlindSpots) { [void]$sb.AppendLine('- ' + $b) } }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine(('- 阶段耗时（毫秒）：' + ((@($timingsOut.Keys) | ForEach-Object { '{0}={1}' -f $_, $timingsOut[$_] }) -join '；')))
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('> 再次提醒：本工具的输出是“溯源与认知”，不是清理指令。L1/L2、S1-S3 已折叠；L5/S5 仅表示需要人工核验，不等于恶意软件结论。')

    $processSection = $null
    if ($Mode -in @('All', 'Process')) {
        $processSection = [pscustomobject]@{ total = $processList.Count; gradeSummary = $processGradeSummary.ToArray(); groups = $processGroupsOut.ToArray() }
    }
    $serviceSection = $null
    if ($Mode -in @('All', 'Service')) {
        $serviceSection = [pscustomobject]@{ total = $svcData.Count; gradeSummary = $serviceGradeSummary.ToArray(); groups = $serviceGroupsOut.ToArray() }
    }
    $taskSection = $null
    if ($Mode -in @('All', 'Task')) {
        $taskOutList = @()
        foreach ($it in $taskItems) {
            $incXml = ($it.grade -in @('T4', 'T5'))
            $taskOutList += (ConvertTo-TaskOut $it $incXml)
        }
        $taskSection = [pscustomobject]@{
            total = $taskItems.Count; enabled = $enabledTaskCount; disabled = $disabledTaskCount
            microsoftWindowsTasks = $taskMsCount; nonMicrosoftTasks = ($taskItems.Count - $taskMsCount)
            gradeSummary = $taskGradeSummary.ToArray(); tasks = $taskOutList
        }
    }
    $report = [pscustomobject]@{
        schema = 'ops-win-provenance/v1'; toolVersion = $script:ToolVersion; mode = $Mode; readOnly = $true
        generatedAtLocal = $generatedLocal; generatedAtUtc = $generatedUtc; host = $env:COMPUTERNAME; os = $osName; osVersion = $osVersion
        admin = $isAdmin; sampleSeconds = $sampleSeconds; stats = $stats; timingsMs = [pscustomobject]$timingsOut
        blindSpots = @($script:BlindSpots); process = $processSection; service = $serviceSection; task = $taskSection
        provenanceScaleNote = 'L1-L5 / S1-S5 / T1-T5 是溯源级别，不是变更风险定级；清理/禁用任务、服务或自启需走 ops-change-safety。'
    }

    if ($Format -eq 'Json') { $text = ConvertTo-Json -InputObject (Protect-ReportStrings $report) -Depth 14 }
    else { $text = Protect-SensitiveText ($sb.ToString()) }

    if ($Output) {
        $outPath = [IO.Path]::GetFullPath($Output)
        $outDir = [IO.Path]::GetDirectoryName($outPath)
        if ($outDir -and -not (Test-Path -LiteralPath $outDir -PathType Container)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
        [IO.File]::WriteAllText($outPath, $text, $script:Utf8NoBom)
        [Console]::Error.WriteLine('报告已写入：' + $outPath)
        if (-not $Quiet) { Write-Output $text }
    }
    else { Write-Output $text }
}
catch {
    [Console]::Error.WriteLine('win-provenance 失败：' + $_.Exception.Message)
    [Console]::Error.WriteLine($_.ScriptStackTrace)
    if ($script:Timings) {
        $phase = @($script:Timings.Keys | ForEach-Object { '{0}={1}' -f $_, $script:Timings[$_] }) -join '; '
        [Console]::Error.WriteLine('phaseMs: ' + $phase)
    }
    exit 1
}
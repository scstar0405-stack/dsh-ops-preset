---
name: ops-win-quick-triage
description: Windows 5-组 L0 快速巡检（按需加载）：仅在用户显式点名「快速巡检 / Win快检 / quick triage」时加载正文，常规对话不主动读取。加载即视为 L0 授权，只读、免确认，跑完落盘 host_info-WIN-QUICK-<YYYY-MM-DD>.md。Use only when the user explicitly asks for a quick Windows triage.
---

# Windows 精简快速巡检（ops-win-quick-triage）

## 这是什么

五分钟内回答「这台 Windows 现在有没有硬伤」。5 组探针，每组都带过滤与条数上限，全部只读。它**不替代** `ops-win-host-triage` 的 14 维全量取证：发现疑点就转过去补证据。

## 加载与执行约定

- **只在用户显式点名时加载**：中文 `快速巡检` / `Win快检` / `精简体检` / `Win快检.skill`；英文 `quick triage` / `WinQuickTriage.skill` / "just give me a quick look"。泛泛的「帮我看看」「排查一下」不加载本技能，走 14 维。
- 加载即 **L0 授权**：只读、免确认、直接跑完落盘，不用逐条问。
- **禁止伪只读**：全盘 `Get-ChildItem -Recurse`、无 `-MaxEvents` 的 `Get-WinEvent`、`sfc /scannow`、`DISM /RestoreHealth`、`chkdsk /f`、无 `-MaxSamples` 的 `Get-Counter`、`ping -t`、网段扫描——一条都不许出现在快检里。
- 每条命令前后都记时间，整轮超 10 分钟按「跑偏」中止，剩下组记为未跑（写进盲区，不猜结论）。

## 5 组探针（按顺序，PowerShell）

### 探针 1：系统基线 + 内存/磁盘余量

```powershell
$os = Get-CimInstance Win32_OperatingSystem
[pscustomobject]@{
  Host=$env:COMPUTERNAME; User=(whoami); Boot=$os.LastBootUpTime
  Uptime=((Get-Date)-$os.LastBootUpTime).ToString('d\d\ hh\h\ mm\m')
  RAM_UsedPct=[math]::Round(100*($os.TotalVisibleMemorySize-$os.FreePhysicalMemory)/$os.TotalVisibleMemorySize,1)
  Elevated=([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
Get-Volume | Select-Object DriveLetter,FileSystem,@{n='Free%';e={[math]::Round(100*$_.SizeRemaining/$_.Size,1)}},SizeRemaining,Size
Get-CimInstance Win32_PageFileSetting | Select-Object Name,InitialSize,MaximumSize
```

### 探针 2：异常关机 / 崩溃信号（24h 与 7d）

```powershell
Get-WinEvent -FilterHashtable @{LogName='System'; Id=41,1001,6008,161; StartTime=(Get-Date).AddDays(-7)} -MaxEvents 40 |
  Select-Object TimeCreated,Id,ProviderName,@{n='Msg';e={$_.Message -replace '\s+',' '}} | Format-Table -Wrap
Get-ChildItem C:\WINDOWS\Minidump\*.dmp -ErrorAction SilentlyContinue |
  Sort-Object LastWriteTime -Descending | Select-Object -First 5 Name,LastWriteTime,Length
Test-Path C:\WINDOWS\MEMORY.DMP
```

判读：41 的 `BugcheckCode` 是十进制，换算成十六进制才能对上 stop code；**有 41 无 dump** = 转储链路坏了，也算一条发现。

### 探针 3：24h 高频错误（只留重复项）

```powershell
$since = (Get-Date).AddHours(-24)
Get-WinEvent -FilterHashtable @{LogName='System'; Level=1,2; StartTime=$since} -MaxEvents 500 |
  Group-Object Id,ProviderName | Where-Object Count -ge 3 | Sort-Object Count -Descending |
  Select-Object -First 10 Count,Name
Get-WinEvent -FilterHashtable @{LogName='Application'; Level=1,2; StartTime=$since} -MaxEvents 300 |
  Group-Object Id,ProviderName | Where-Object Count -ge 3 | Sort-Object Count -Descending |
  Select-Object -First 10 Count,Name
```

只报 ≥3 次的重复项；单次错误留给 14 维，不在快检里展开。

### 探针 4：自启未运行服务 + 通配地址监听暴露面

```powershell
Get-CimInstance Win32_Service | Where-Object { $_.StartMode -eq 'Auto' -and $_.State -ne 'Running' } |
  Select-Object Name,DisplayName,StartName,PathName
Get-NetTCPConnection -State Listen | Where-Object { $_.LocalAddress -in '0.0.0.0','::' } |
  Select-Object LocalAddress,LocalPort,OwningProcess,
    @{n='Proc';e={(Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).Name}} | Sort-Object LocalPort
Get-NetFirewallRule -Enabled True -Direction Inbound -Action Allow | Get-NetFirewallPortFilter |
  Where-Object { $_.LocalPort -in '139','445','3389','5900' } | Select-Object Protocol,LocalPort,InstanceID
```

判读：`Auto + Stopped` = 本该有服务没起（中/高）；`0.0.0.0` 上的 139/445/3389/5900 若查不到来源限制 = 高。

### 探针 5：权限盲区 + 防火墙概况

```powershell
Get-NetFirewallProfile | Select-Object Name,Enabled,DefaultInboundAction,DefaultOutboundAction
Get-WinEvent -FilterHashtable @{LogName='Security'; StartTime=(Get-Date).AddHours(-24)} -MaxEvents 1 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated,Id,ProviderName
```

`Security` 日志读不到 = 未提权，属**盲区**不是异常，照实写。`DefaultInboundAction=NotConfigured` = 靠系统默认 Block 兜底，记「观察」。

## 写盘格式（唯一交付物）

`host_info-WIN-QUICK-<YYYY-MM-DD>.md`（`<TAG>` 可选主机名后缀）。

```markdown
# 快速巡检 host_info-WIN-QUICK-<YYYY-MM-DD>

## 1. 一句话结论
<阻断/高/中/低/观察 之一>：<主因一句话>（证据见第 N 节）

## 2. 探针 1：系统基线 + 内存/磁盘余量
### 命令
### 原始输出
### 判读（命中阈值表哪一行，数字是多少）

## 3–6. 探针 2–5（同结构）

## 7. 分级汇总
| 级别 | 项 | 证据位置 |

## 8. 盲区（未验证项）
- 未查 / 为什么没查（权限、工具、耗时）/ 补查的最小命令

## 9. 下一步
- 需要 14 维补证据的维度：D?

---
分级口径沿用 ops-win-host-triage「判定阈值与分级」；本报告只据实描述，不推断未取证的事实。
```

## 收尾

- 有阻断/高项时，第一行结论就要写明，别埋在表里。
- 落盘后如果要 Word/PDF，用 `tools\archive-host-info.ps1`（源 md 必须保留，只写 `reports/archive/`）；Word 缺失会自动降级到浏览器打印，照实标注。
- 快检结束用一行回：`分级 + 文件路径 + 建议是否转 14 维`。

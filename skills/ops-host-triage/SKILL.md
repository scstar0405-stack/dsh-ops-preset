---
name: ops-host-triage
description: Use when triaging a Windows or Linux host as a sysadmin — collecting read-only evidence about services, ports, processes, disks, memory, logs, scheduled jobs, startup items, patches, firewall, connectivity, DNS, proxy and time sync before any change. Loading it grants no permission to modify the host; every command in it is read-only.
---

# 主机只读巡检清单

这一份是「先取证」的取证包：全部命令只读，不改状态。按需挑段执行，不要无脑全跑——先看清用户报的现象，再选相关段落。

铁律：

- 每段先写清在哪台主机、哪个 shell（PowerShell / cmd / bash）执行。
- 输出保留原文（时间戳、错误码、PID、路径），不要只给结论。
- 采样类命令（CPU、连接数）要跑两三次再下判断，单点无意义。
- 只读命令也可能有副作用：`Get-WinEvent` 在大日志上很慢、`netstat -b` 需要提权、`Get-ChildItem -Recurse` 在大目录上会卡。用超时或限定范围。

## Windows（PowerShell）

身份与系统基线：

```powershell
$PSVersionTable.PSVersion; [Environment]::OSVersion.Version; (Get-CimInstance Win32_OperatingSystem) | Select-Object Caption,Version,BuildNumber,LastBootUpTime,TotalVisibleMemorySize,FreePhysicalMemory
Get-CimInstance Win32_ComputerSystem | Select-Object Name,Domain,Manufacturer,Model,TotalPhysicalMemory
(Get-CimInstance Win32_Processor) | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors,LoadPercentage
Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 10 HotFixID,InstalledOn
```

服务和进程：

```powershell
Get-Service | Where-Object Status -ne 'Running' | Sort-Object Name | Select-Object Name,Status,StartType
Get-CimInstance Win32_Service | Where-Object { $_.StartMode -eq 'Auto' -and $_.State -ne 'Running' } | Select-Object Name,DisplayName,StartName,PathName
Get-Process | Sort-Object WS -Descending | Select-Object -First 15 Name,Id,WS,CPU
# 某个服务的真实可执行路径与启动账号（怀疑被替换时用）
Get-CimInstance Win32_Service -Filter "Name='SERVICE_NAME'" | Select-Object Name,State,StartName,PathName,ProcessId
```

端口与连接：

```powershell
Get-NetTCPConnection -State Listen | Sort-Object LocalPort | Select-Object LocalAddress,LocalPort,OwningProcess
Get-NetTCPConnection -State Established | Group-Object RemoteAddress | Sort-Object Count -Descending | Select-Object -First 10
# PID 反查进程
Get-Process -Id (Get-NetTCPConnection -LocalPort PORT -State Listen).OwningProcess
```

磁盘与日志：

```powershell
Get-Volume | Select-Object DriveLetter,FileSystemLabel,FileSystem,SizeRemaining,Size
Get-PhysicalDisk | Select-Object FriendlyName,MediaType,HealthStatus,OperationalStatus,Size
Get-WinEvent -FilterHashtable @{LogName='System'; Level=1,2; StartTime=(Get-Date).AddHours(-24)} -MaxEvents 50 | Select-Object TimeCreated,Id,ProviderName,Message
Get-WinEvent -FilterHashtable @{LogName='Application'; Level=1,2; StartTime=(Get-Date).AddHours(-24)} -MaxEvents 50 | Select-Object TimeCreated,Id,ProviderName,Message
```

计划任务与自启：

```powershell
Get-ScheduledTask | Where-Object State -ne 'Disabled' | Select-Object TaskPath,TaskName,State
Get-ScheduledTask | Where-Object { $_.Actions.Execute } | Select-Object TaskName,@{n='Exec';e={$_.Actions.Execute}},@{n='Args';e={$_.Actions.Arguments}}
Get-CimInstance Win32_StartupCommand | Select-Object Name,Command,Location,User
Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run','HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' | Format-List
```

网络与解析：

```powershell
Get-NetIPConfiguration | Select-Object InterfaceAlias,IPv4Address,IPv4DefaultGateway,DNSServer
Test-NetConnection -ComputerName TARGET -Port PORT -InformationLevel Detailed
Resolve-DnsName NAME -Type A,CNAME
Get-DnsClientServerAddress | Select-Object InterfaceAlias,ServerAddresses
netsh winhttp show proxy; Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' | Select-Object ProxyEnable,ProxyServer
w32tm /query /status
Get-NetFirewallProfile | Select-Object Name,Enabled,DefaultInboundAction,DefaultOutboundAction
Get-NetFirewallRule -Enabled True -Direction Inbound | Where-Object Action -eq 'Allow' | Select-Object DisplayName,Profile | Select-Object -First 40
```

## Linux（bash）

```bash
uname -a; cat /etc/os-release; uptime; who -a
systemctl --failed --no-pager; systemctl list-units --type=service --state=running --no-pager | head -40
systemctl list-timers --all --no-pager
journalctl -p err -S -24h --no-pager | tail -100
ss -lntp; ss -tnp state established | head -40
df -hT; df -i; free -m; vmstat 1 3; iostat -xz 1 3 2>/dev/null
ps -eo pid,ppid,user,pcpu,pmem,rss,etime,cmd --sort=-pcpu | head -20
lastb 2>/dev/null | head; last -n 20
grep -c 'Failed password' /var/log/auth.log 2>/dev/null || grep -c 'Failed password' /var/log/secure 2>/dev/null
ip -br a; ip r; cat /etc/resolv.conf; timedatectl
ls -la /etc/cron.* /etc/crontab 2>/dev/null; crontab -l 2>/dev/null
```

## 收尾

把证据按「主机 → 采集时间 → 命令 → 关键输出」四列整理，再给判断。判断要能回答三个问题：现象是什么、证据在哪一行、下一步用哪条命令区分假设。

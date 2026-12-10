---
name: ops-change-safety
description: Use when a change on a Windows or Linux host is about to be made — restarting services, editing configuration, changing firewall or registry, installing patches, moving data, or rolling a fleet — to force a backup point, an explicit blast radius, and a verifiable rollback before execution. Loading it grants no permission to change anything.
---

# 变更安全流程（备份 → 执行 → 复验）

任何写操作都走这四步。步骤不是形式，是出事时唯一能救命的东西。

## 1. 变更单（先写，后做）

在动手前用五行说清：

```
目标：  要解决的具体现象（一句话，不带方案）
动作：  要执行的命令或配置改动（完整、可复制）
影响面：涉及的主机/服务/端口/用户；预计中断时长；谁在用
备份：  原值备份到哪（文件路径 / 注册表导出文件名 / 快照 ID）
回滚：  回滚命令（完整、可复制）+ 回滚需要多久
复验：  验证命令 + 期望输出 + 谁确认
```

影响面写不出来，说明还没查清——回到 `ops-host-triage` 取证。

## 2. 备份（原值必须落盘）

Windows：

```powershell
# 注册表键
reg export "HKLM\SYSTEM\CurrentControlSet\Services\SERVICE_NAME" "C:\backup\SERVICE_NAME-$(Get-Date -f yyyyMMdd-HHmmss).reg" /y
# 单个配置文件（带时间戳副本）
Copy-Item 'C:\path\app.config' "C:\backup\app.config.$(Get-Date -f yyyyMMdd-HHmmss).bak"
# 服务启动配置
Get-CimInstance Win32_Service -Filter "Name='SERVICE_NAME'" | Select-Object Name,StartMode,StartName,PathName | ConvertTo-Json | Set-Content "C:\backup\SERVICE_NAME-svc.json"
# 防火墙规则快照 / 还原
netsh advfirewall export "C:\backup\fw-$(Get-Date -f yyyyMMdd-HHmmss).wfw"
netsh advfirewall import "C:\backup\fw-YYYYMMDD-HHMMSS.wfw"
# 系统还原点（有则用，无则记录无法创建的原因）
Checkpoint-Computer -Description 'before-change' -RestorePointType MODIFY_SETTINGS
```

Linux：

```bash
cp -a /etc/app/app.conf /etc/app/app.conf.$(date +%Y%m%d-%H%M%S).bak
systemctl cat SERVICE > /root/backup/SERVICE.unit.$(date +%Y%m%d-%H%M%S).txt
firewall-cmd --list-all > /root/backup/fw.$(date +%Y%m%d-%H%M%S).txt   # 或 iptables-save
tar -czf /root/backup/etc-$(date +%Y%m%d-%H%M%S).tgz /etc/app
# 数据库（按引擎替换命令，先确认是逻辑备份还是物理备份）
mysqldump --single-transaction DB > /root/backup/DB.$(date +%Y%m%d-%H%M%S).sql
```

备份完成必须验一次：文件存在、大小非零、能读回来（`Get-Content` / `head`）。

## 3. 执行

- 一次只改一个变量；批量改前先在单台验证。
- 命令带超时；交互式命令加 `-Force`/`-y` 前先想清楚它跳过了哪个确认。
- 输出全留，别用 `2> $null` 把错误吞掉。
- 长任务放后台并记 PID（`Start-Job` / `nohup ... &`），不要让会话卡在等待。

## 4. 复验（不接受「应该好了」）

复验要同时看三件事：

1. 目标现象消失（用最初复现它的那条命令）。
2. 服务/进程真实在跑：`Get-Service NAME` 为 Running 且 `StartType` 未变；`systemctl status NAME` 为 active (running)。
3. 依赖没被打破：端口在听（`Get-NetTCPConnection -LocalPort PORT -State Listen`）、上游能连通、错误日志没有新增（对比变更前后同一时间窗的 `journalctl -p err` / Event Log）。

复验失败就回滚，不要在故障态上继续叠改动。

## 常见陷阱

| 陷阱 | 后果 | 规避 |
|---|---|---|
| 服务依赖没查（`Get-Service NAME -RequiredServices`） | 重启后依赖服务起不来 | 变更前记录依赖链 |
| 改 PATH / 环境变量写进用户级而非系统级 | 服务账号看不到 | 服务用系统级环境或在服务配置里显式声明 |
| 防火墙规则顺序与默认策略 | 规则存在但被前面的 Block 命中 | `Get-NetFirewallRule` 按顺序核对，改完用真实客户端验证 |
| 文本文件编码：UTF-8 带 BOM / CRLF | 目标程序解析失败或静默退出 | 写入时显式指定无 BOM（`[IO.File]::WriteAllText($p,$t,(New-Object System.Text.UTF8Encoding($false)))`） |
| 计划任务用「仅在用户登录时运行」 | 无人登录时不执行 | 改「无论用户是否登录」并给足权限 |
| 批量脚本没做预检 | 一半成功一半失败 | 先 `-WhatIf` 或 dry-run，再单台验证，再全量 |
| 提权后当前目录/环境变化 | 相对路径失效 | 用绝对路径，先 `$PWD` / `pwd` 确认 |

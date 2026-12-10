---
name: ops-emulator-vmm-bsod
description: "Windows 主机反复蓝屏/自动重启，且机器上装过安卓模拟器（MuMu/雷电/夜神/逍遥/BlueStacks）或 VirtualBox 系虚拟化驱动时的取证与定因流程：dump 提权提取、cdb 符号配置、bucket 归因、VMM hook 点对照、单变量降维阶梯。用于把\"多种 stop code 随机崩溃\"收敛到具体驱动。"
---

# 模拟器 VMM 驱动引发蓝屏的定因流程

## 何时用

Windows 主机出现**反复的非正常关机**（Event 41 / 1001 / 6008），且满足任一条：

- 崩溃栈落在 CPU 电源/定时器/处理器调度路径（`PpmIdle*`、`KeAccumulateTicks`、`KiCheckForTimerExpiration`、`KiChooseTargetProcessor`、`ExpUpdateTimer*`）
- stop code 种类多、垮塌点互异、地址随机（看似"硬件不稳"）
- 内存测试全绿但崩溃继续
- 机器上存在 `*VMM*`、`*VBox*`、`VBoxDrv`、`MuMuVMM*`、`nt_nnndisfilter`、`ACE-*` 之类内核驱动

本流程的目标是**把"随机多因"收敛到唯一驱动**，产出可回滚的单变量变更，而不是堆一堆"建议排查"。

---

## 阶段 0 — 只读取证（L0，免授权）

```powershell
# 崩溃事件（41 含 BugcheckCode，1001 含 dump 路径，161 表示转储创建失败）
Get-WinEvent -FilterHashtable @{LogName='System'; Id=41,1001,161,6008} -MaxEvents 30 |
  Select-Object TimeCreated, Id, @{n='Msg';e={($_.Message -split "`n")[0]}} | Format-Table -AutoSize -Wrap

# 全部内核驱动：重点看 State=Running 且不是微软签名的
Get-CimInstance Win32_SystemDriver |
  Where-Object { $_.Name -match 'VMM|VBox|MuMu|Ld|Nemu|BlueStacks|nox|ACE|Tencent' } |
  Select-Object Name,State,StartMode,PathName | Format-Table -AutoSize

# 启动类型原值（回滚要用）
foreach ($n in @('LdVBoxDrv','MuMuVMMDrv','MuMuVMMNetLwf','VBoxDrv','ACE-BOOT')) {
  $k = "HKLM:\SYSTEM\CurrentControlSet\Services\$n"
  if (Test-Path $k) { $v = Get-ItemProperty $k; "{0,-16} Start={1} Type={2} {3}" -f $n,$v.Start,$v.Type,$v.ImagePath }
}

# 网卡上的第三方 LWF（NDIS 轻量过滤）
Get-NetAdapterBinding | Where-Object Enabled |
  Group-Object ComponentID | Sort-Object Name | Select-Object Name,Count

# 开机必报的驱动内部错误（Event 12），这是最强的"活体指纹"
Get-WinEvent -FilterHashtable @{LogName='System'; Id=12; StartTime=(Get-Date).AddDays(-7)} |
  Group-Object { ($_.Message -split "`n")[0] } | Select-Object Count,Name | Sort-Object Count -Descending
```

判据：**两个及以上 VirtualBox 系 VMM 同时 Running** → 直接进阶段 4 的单变量降维，不必等 dump。
典型组合：`MuMuVMMDrv`（MuMu）+ `LdVBoxDrv`（雷电残留）+ `VBoxDrv`（VirtualBox 本体）。

---

## 阶段 1 — 提权提取转储（L1，输出写盘）

`C:\WINDOWS\Minidump` 名义上 Users 有读权限，实际 `Get-Acl` / `[IO.File]::Open` / `Copy-Item` 全会被拒。必须提权。

```powershell
# tools\elevated-copy-dumps.ps1 的骨架
$dst = '<WORKSPACE>\dumps'; New-Item -ItemType Directory -Force $dst | Out-Null
Get-ChildItem 'C:\WINDOWS\Minidump\*.dmp' -ErrorAction SilentlyContinue | ForEach-Object {
  Copy-Item $_.FullName (Join-Path $dst $_.Name) -Force
  "COPY OK $($_.Name) $($_.Length)"
}
# 顺带把 cdb 从 WindowsApps 复制出来（见阶段 2）
```

提权调用方式（一次 UAC，不用每步都问）：

```powershell
Start-Process powershell.exe -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$script`"") `
  -Verb RunAs -Wait -PassThru -ErrorAction Stop
```

**要点**：脚本把结果写进日志文件，父进程读日志，避免提权窗口一闪而过看不到输出。

---

## 阶段 2 — 工具与符号（两个必踩的坑）

### 坑 1：WindowsApps 下的 cdb.exe 不能直接执行

Store 版 WinDbg 装在 `C:\Program Files\WindowsApps\Microsoft.WinDbg_*_x64__8wekyb3d8bbwe\amd64\`，非提权执行报 `Access is denied`。
**提权把整个 `amd64` 目录复制到工作区**，之后一直用副本。

```powershell
$src = (Get-ChildItem 'C:\Program Files\WindowsApps' -Filter 'Microsoft.WinDbg_*_x64__*' -Directory |
        Sort-Object Name -Descending | Select-Object -First 1).FullName + '\amd64'
Copy-Item "$src\*" '<WORKSPACE>\tools\cdb' -Recurse -Force
```

### 坑 2：符号缓存指向不存在的目录会静默失败

`-y "srv*C:\symbols*https://msdl.microsoft.com/download/symbols"` 在 `C:\symbols` 不存在时，symsrv 创建不了缓存目录就**静默放弃**，`!analyze` 退化为：

```
FAILURE_BUCKET_ID: WRONG_SYMBOLS_X64_..._nt_wrong_symbols!<TIMESTAMP>
BUGCHECK_CODE: <被误读成时间戳的垃圾值>
```

此时 `BUGCHECK_CODE` 是假的，别信。正确写法（本地缓存必须在可写目录，用 `cache*`）：

```powershell
$sym = "cache*<WORKSPACE>\symbols;srv*https://msdl.microsoft.com/download/symbols"
$env:HTTP_PROXY  = 'http://127.0.0.1:<PORT>'   # 走本地代理时才需要
$env:HTTPS_PROXY = 'http://127.0.0.1:<PORT>'
& '<WORKSPACE>\tools\cdb\cdb.exe' -y $sym -z '<DUMP>' -c "!analyze -v; q"
```

判定成功：`SYMBOL_NAME` 变成真实符号（如 `nt!KiCheckForTimerExpiration+e`），且 `BUGCHECK_CODE` 与事件日志 41 内的 `BugcheckCode` 一致。

### 坑 3：`lmv` 会卡住

符号不通时 `cdb -c "lmv; q"` 逐模块找符号会长时间阻塞。要不就别跑 `lm`，要不先确认符号能下。

### 不需要符号时：直接读 DUMP_HEADER64

内核小内存转储的头不是 `MDMP`，而是 `Signature='PAGE'(0x45474150)` + `ValidDump='DU64'(0x34365544)`。用固定偏移就能拿到 code 和四个参数，不必等符号：

| 偏移 | 字段 |
|---|---|
| `0x04` | ValidDump `DU64` |
| `0x08/0x0C` | Major/MinorVersion |
| `0x30` | MachineImageType |
| `0x34` | NumberProcessors |
| **`0x38`** | **BugCheckCode** |
| `0x40/0x48/0x50/0x58` | **BugCheckParameter1–4**（各 8 字节） |
| `0x60` | VersionUser[32] |
| `0x80` | KdDebuggerDataBlock |

先读这个，用 P1/P4 与 Event 41 的 `BugcheckCode` 交叉验证，符号链路挂了也不阻塞取证。

---

## 阶段 3 — bucket 归因：VMM hook 点对照表

VirtualBox 系 VMM（`VBoxVMM`/`SUPDRV`/各家改名版）为实现 VT-x 拦截，**必然** hook 下面这些路径。崩溃点落在表左列时，VMM 驱动是第一嫌疑人，不是内存条。

| FAILURE_BUCKET_ID / 栈位置 | VMM 为什么在这 |
|---|---|
| `AV_nt!KiCheckForTimerExpiration` / `nt!PpmIdleExecuteTransition` / `nt!KeAccumulateTicks` | 拦截 CPU 进入 C-state（HLT/MWAIT）、接管 tick 计数 |
| `AV_nt!KiChooseTargetProcessor` / `nt!KiDeferredReadySingleThread` | 重定向处理器选择（让 guest 跑在指定核） |
| `AV_nt!KiSystemServiceExit` / `nt!KiPageFault`（idle 或返回路径） | 改写了返回路径上的代码或栈 |
| `0x9F_3_IMAGE_pci.sys` / `nt!ExpUpdateTimerConfigurationWorker` | 定时器分辨率 + 电源状态转换被卡 |
| `0x139_..._ndis!_report_gsfailure` / `ndis!ndisNsiGetInterfaceInformation` | 该模拟器自带的 NDIS LWF 就挂在这条路径 |
| `0x50` / `0x0A` 地址随机、垮塌点每次不同 | 结构体被多套 VMM 互相踩 |

### 三条判据，满足两条即可锁定 VMM

1. **栈在 hook 点上**（查上表）
2. **`#GP` 出现在合法代码页**：`!analyze` 输出 `IP_IN_PAGED_CODE` 却 `KiGeneralProtectionFault` → 代码字节被改
3. **内存测试全绿**：MemTest / mdsched 在无驱动环境跑，VMM 不在场，自然测不出

### 内存测试结果怎么读（别只看"无错误"）

`Microsoft-Windows-MemoryDiagnostics-Results` 的 Event 1101 `UserData/Results` 才有实数据：

```
CompletionType=Pass  TestType=10(Standard)/11(Extended)  TestCount=12
TestDuration=<秒>    NumPagesTested=8217129  NumBadPages=0
```

- `NumBadPages > 0` → 硬件问题，直接换条/送修，别再查驱动
- `NumBadPages = 0` 且 `TestType=10` → **只证明"标准套件单轮无错"，不排除间歇性错误与 IMC 不稳**
- 1201 与 1101 的 Message 文本可能都是 "detected no errors"，**必须读 XML 里的 EventData**，不能看消息正文

---

## 阶段 4 — 单变量降维阶梯（每轮只改一项，观察 72h）

发现多个候选驱动时，**一次只禁一个**，否则归因无效。

| 轮次 | 目标 | 判定价值 |
|---|---|---|
| 1 | 已不再使用的模拟器残留 VMM（如 `LdVBoxDrv`） | 最低风险，往往一击命中 |
| 2 | 模拟器自带的 NDIS LWF（`MuMuVMMNetLwf`） | 断网数秒，验 `ndis` GS failure |
| 3 | 主 VMM（`MuMuVMMDrv` / `VBoxDrv`） | 该模拟器将无法启动 |
| 4 | 反作弊驱动（`ACE-BOOT` 等） | 只在特定游戏运行时活跃，优先级最低 |
| 5 | 全禁仍崩 | 回硬件侧：Extended 套件 / C-state / IMC / 供电 |

### 变更模板（L2，可逆）

```powershell
# 1) 备份（必须先做）
reg export "HKLM\SYSTEM\CurrentControlSet\Services\<DRV>" "<WORKSPACE>\reports\backup-<DRV>.reg" /y
# 2) 记录改前值
sc.exe qc <DRV>
# 3) 禁用（2=AUTO_START/1=SYSTEM_START  ->  4=DISABLED）
sc.exe config <DRV> start= disabled
# 4) 复核
sc.exe qc <DRV>          # 期望 START_TYPE : 4 DISABLED
# 5) 回滚
sc.exe config <DRV> start= auto    # 或 system，按备份原值
```

- 改的是 `Start`，**必须重启才真正卸载**；重启前驱动仍在内存里跑
- 重启后验证：`Get-CimInstance Win32_SystemDriver -Filter "Name='<DRV>'"` → 期望 `State=Stopped`。
  **注意**：禁用后服务记录仍在，命令**会有输出**，只是 `State=Stopped`。不要预期"无任何输出"。
- 影响面必须写清：哪个模拟器会打不开、哪个网卡会瞬断

### 观察期取证口径

- 起算时刻 = 重启时间（`(Get-CimInstance Win32_OperatingSystem).LastBootUpTime`）
- 期间每次崩溃立刻取新 minidump，走阶段 1–3 出 bucket
- **观察期前先解决转储能力**：`C:\pagefile.sys` 小于物理内存时，`0x50` 类崩溃生成不了转储。改 `CrashControl\CrashDumpEnabled=4`（自动内存转储，系统自管页面文件）比改 2（内核转储，要固定 ≥ 内存的页面文件）更省空间，且是 L4，需单独授权

---

## 反模式

- 看到多种 stop code 就先怀疑内存条，跳过驱动清单 → 白等 72 小时
- 一次禁掉全部模拟器驱动 → 崩了也不知道是谁，正确性归因全丢
- 看 Event 1101 的消息正文就下结论 "内存没问题" → 必须读 EventData 的 `NumBadPages`
- 符号用 `C:\symbols` → 静默 `WRONG_SYMBOLS`，`BUGCHECK_CODE` 变成时间戳还当真
- 只清 `Start` 不重启就去验证 → 驱动还在跑，误判"没生效"
- 用启动类型禁用代替卸载 → 若厂商有服务/计划任务重新拉起驱动，需一并查（`Get-CimInstance Win32_SystemDriver` 复查 `State` 是否又变 Running）

## 交付物

- `reports\<HOST>-bugcheck-<YYYYMMDD>.md`：按 ops-incident-report 骨架，含证据编号、假设表、盲区（带补查命令）
- `dumps\`（副本，原件不动）、`symbols\`、`tools\cdb\`
- `reports\backup-<DRV>.reg` + 变更日志（改前/改后/命令/时间/授权原文）

## 与本预设其它技能的衔接

- **先做基线**：阶段 0 的只读取证只是本条链路的入口；系统/驱动/更新/内存测试的完整底盘按 `ops-host-triage` 常规清单走，避免两套口径。
- **回滚才是交付物**：阶段 4 的每一次 `sc.exe config` 都要落 `reports\backup-<DRV>.reg` 并在变更日志里记改前值，模板与四步复验用 `ops-change-safety`；`Start=4` 属 L2（可逆、需授权），改 `CrashDumpEnabled` 属 L4（需单独授权）。
- **报告骨架**：最终产物 `reports\<HOST>-bugcheck-<YYYYMMDD>.md` 按 `ops-incident-report` 的七段骨架写，含证据编号、假设表、盲区（带补查命令）；要交付就接 `tools\archive-host-info.ps1`（源 `.md` 必留）。
- **通用快速体检**：只想知道「这台机器现在什么状态」时用 `ops-quick-triage`，别用本流程——本流程只在出现反复蓝屏/异常重启时才启用。

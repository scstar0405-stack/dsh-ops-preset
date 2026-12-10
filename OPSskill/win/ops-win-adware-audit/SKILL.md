---
name: ops-win-adware-audit
description: "Windows 主机弹窗广告、捆绑推广、卸载残留、浏览器主页/快捷方式被劫持时的排查流程：先给大白话结论，再给可复核证据；侦察一律 L0 只读（带时间与数量上限），清理与修改必须定级并走三道闸门。用于「电脑老弹广告 / 一堆没装过的软件 / 卸载卸不干净 / 主页被改 / 快捷方式变样」。"
---

# 流氓清道夫：广告、捆绑与劫持的只读侦察

## 何时用

用户说出下面任一类意思，先按本技能做侦察：

- 「电脑老弹窗」「右下角老弹广告」「浏览器自己开网页」
- 「多了好多我没装的软件」「装一个来了五个」
- 「卸载了还在」「卸载按钮是灰的」「卸载跳到网页」
- 「主页被改了」「搜索引擎变了」「桌面快捷方式图标不对」
- 「打开浏览器先跳一个导航页」

## 加载与执行约定

- **本技能默认只做 L0 只读侦察**：查注册表、查进程、查签名、读快捷方式参数，全部只读不写。侦察阶段不卸载、不禁用、不删文件、不改主页——先把证据摆出来。
- **按需加载**：本技能不预读正文，用户没提这类困扰时不主动加载；触发词见上方「何时用」。
- **线索 ≠ 定罪**：本技能产出的是「可疑清单」，不是判决书。用户自己装的冷门工具、合法软件的无签名组件、公司 IT 推送的软件，都可能是 🟡 而不是 🔴。判定三档见第一节末。
- **写入一律走三道闸门**：`核对校验 → 危险操作确认 → 人工最后授权`，并按 L1–L4 定级（见第二节）。停下等用户明确说「执行」才算授权。
- **未核查到的位置必须写成盲区**：没测的、测不了的（需要管理员、需要重启、需要联网），照实写「盲区：……」，不许用「未见异常」代替。
- **结论先行**：第一句给普通人能听懂的话（比如「广告来自三个常驻推广程序，其中两个是本月装的」），再附证据表与命令。
- 每一步都有时间与数量上限：不限时的全盘遍历、`Get-ChildItem -Recurse C:\`、把注册表全量导出，都属于无界操作，不做。

## 一、L0 只读侦察链

### 1. 近期安装与静默安装痕迹（时间窗 60 天，上限 60 条）

先回答「最近装了什么」。卸载入口是唯一可信的软件清单来源，比开始菜单可靠：

```powershell
$cut = (Get-Date).AddDays(-60)
$keys = @(
  'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
Get-ItemProperty $keys -ErrorAction SilentlyContinue |
  Where-Object { $_.DisplayName -and $_.InstallDate } |
  ForEach-Object {
    $d = $null
    [void][datetime]::TryParseExact($_.InstallDate,'yyyyMMdd',$null,'None',[ref]$d)
    [pscustomobject]@{
      Installed = $d; Name = $_.DisplayName; Publisher = $_.Publisher
      Ver = $_.DisplayVersion; Loc = $_.InstallLocation; Uninst = $_.UninstallString
      Hive = $_.PSPath -replace '^.*Uninstall\\',''
    }
  } | Where-Object { $_.Installed -and $_.Installed -ge $cut } |
  Sort-Object Installed -Descending | Select-Object -First 60 | Format-Table -AutoSize
```

静默安装的四类痕迹（每条都限量）：

```powershell
# ① 安装日志残留（近 30 天，最多 40 条）——MsiInstaller 11707 装成功 / 11724 卸成功
Get-WinEvent -FilterHashtable @{LogName='Application'; ProviderName='MsiInstaller';
  Id=11707,11724; StartTime=(Get-Date).AddDays(-30)} -MaxEvents 40 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id, @{n='Msg';e={($_.Message -split "`n")[0]}} | Format-Table -Wrap

# ② Program Files 下最近 30 天新增的目录（上限 30）
Get-ChildItem 'C:\Program Files','C:\Program Files (x86)' -Directory -ErrorAction SilentlyContinue |
  Where-Object { $_.CreationTime -gt (Get-Date).AddDays(-30) } |
  Sort-Object CreationTime -Descending | Select-Object -First 30 CreationTime, FullName

# ③ 用户目录里自建的「软件目录」（推广程序最爱这里，免管理员；上限 30）
Get-ChildItem "$env:LOCALAPPDATA","$env:APPDATA" -Directory -ErrorAction SilentlyContinue |
  Where-Object { $_.CreationTime -gt (Get-Date).AddDays(-30) } |
  Sort-Object CreationTime -Descending | Select-Object -First 30 CreationTime, FullName

# ④ 安装包残骸（%TEMP% 下 setup*/install*，上限 30）
Get-ChildItem "$env:TEMP" -File -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -match '^(setup|install|update).*\.(exe|msi|tmp)$' } |
  Sort-Object LastWriteTime -Descending | Select-Object -First 30 LastWriteTime, Name, Length
```

判定要点（写进表里，不写结论词）：

| 特征 | 含义 |
|---|---|
| 无 `Publisher`、`DisplayName` 含「安全 / 卫士 / 助手 / 加速 / 清理 / 极速浏览器」 | 推广类常见命名，需核查 |
| `UninstallString` 指向 `rundll32`、临时目录、或一个自带的 `uninst*.exe` 而非系统卸载 | 卸载链被厂商接管，常弹挽留页 |
| `InstallLocation` 在 `%LOCALAPPDATA%` 下且无版本信息 | 免管理员安装，静默推广首选位置 |
| 安装日期与用户记忆不符（用户说没装） | 最强线索之一，但仍需签名与行为佐证 |
| 同一发布者 30 天内出现 3 个以上不同名字 | 「一拖多」套路特征 |

### 2. 自启项、计划任务与服务（签名是判据，不是名字）

自启是推广程序保命的地方。先列全，再对可疑项批量验签：

```powershell
# ① 传统自启（Run/RunOnce 三处 + 启动文件夹），上限 80
Get-CimInstance Win32_StartupCommand -ErrorAction SilentlyContinue |
  Select-Object Name, Command, Location, User | Format-Table -Wrap

# ② 第三方计划任务（排除 \Microsoft\ 系统任务），上限 60
Get-ScheduledTask -ErrorAction SilentlyContinue |
  Where-Object { $_.TaskPath -notlike '\Microsoft\*' } |
  ForEach-Object {
    $a = $_.Actions | Select-Object -First 1
    [pscustomobject]@{
      Task = $_.TaskName; Path = $_.TaskPath; State = $_.State
      Author = $_.Author
      Exec = $a.Execute; Args = $a.Arguments
      Trigger = ($_.Triggers | ForEach-Object { $_.CimClass.CimClassName }) -join ','
    }
  } | Select-Object -First 60 | Format-Table -Wrap

# ③ 非 Windows 目录下的自启服务，上限 60
Get-CimInstance Win32_Service -ErrorAction SilentlyContinue |
  Where-Object { $_.PathName -notmatch '(?i)\\Windows\\' } |
  Select-Object Name, DisplayName, State, StartMode, StartName, PathName |
  Select-Object -First 60 | Format-Table -Wrap

# ④ 对上面的可疑清单批量验签（上限 40，别对全盘跑）
$exe = @('C:\path\to\a.exe','C:\path\to\b.exe')   # 填上一步筛出的路径
$exe | Where-Object { Test-Path $_ } | ForEach-Object {
  $s = Get-AuthenticodeSignature $_
  [pscustomobject]@{ File = $_; Status = $s.Status
    Signer = if ($s.SignerCertificate) { $s.SignerCertificate.Subject } else { '（无）' } }
} | Format-Table -Wrap
```

`Get-AuthenticodeSignature` 的 `Status` 只看这几个值，别自己编：`Valid`（签名有效）/ `NotSigned`（无签名）/ `UnknownError`（证书链有问题）/ `HashMismatch`（文件被改过，**最可疑**）/ `NotTrusted`（签名者不受信）。

判定三档：

- 🟢 **可解释**：路径在 `C:\Windows\`、`C:\Program Files\` 下，签名 `Valid`，签名者是知名厂商或 `Microsoft Windows`。列出来，标注「可解释」，不劝退。
- 🟡 **需人工确认**：无签名但路径正常、单一文件、用户能说出它是干什么的（冷门工具、便携软件、公司内部工具、编译器工具链）。写「需用户确认是否为本人安装」。
- 🔴 **高度可疑**：`NotSigned`/`HashMismatch` **且** 至少满足两条——路径在 `%APPDATA%`/`%TEMP%`/`C:\ProgramData\` 随机名目录、可执行文件名随机（8 位以上字母数字混排）、任务计划名为 `Update`/`SystemService` 类伪装名且作者为空、命令行带 URL 或 `-k`/`/silent` 之类静默参数。

不要按名字判罪：`svchost.exe`、`RuntimeBroker.exe` 在用户目录里是伪装的 🔴；`update.exe` 在 `C:\Program Files\WindowsApps\` 里可能完全正常。

### 3. 浏览器入口与快捷方式（只读解析，不写回）

快捷方式劫持的典型形态：`.lnk` 目标还是浏览器，但 `Arguments` 尾部多了一串推广地址；或者目标被换成一个「启动器」。解析时只读，绝不回写：

```powershell
$sh = New-Object -ComObject WScript.Shell
$roots = @("$env:USERPROFILE\Desktop", "$env:PUBLIC\Desktop",
           "$env:APPDATA\Microsoft\Windows\Start Menu\Programs",
           "$env:ProgramData\Microsoft\Windows\Start Menu\Programs")
$roots | Where-Object { Test-Path $_ } | ForEach-Object {
  Get-ChildItem $_ -Filter *.lnk -Recurse -ErrorAction SilentlyContinue | Select-Object -First 400
} | ForEach-Object {
  $l = $sh.CreateShortcut($_.FullName)
  [pscustomobject]@{
    Lnk = $_.FullName; Target = $l.TargetPath; Args = $l.Arguments
    Icon = $l.IconLocation; WorkDir = $l.WorkingDirectory
  }
} | Where-Object { $_.Args -match 'https?://|utm_|\.htm|\.cn/|\.com/' -or
                   $_.Target -notmatch '(?i)\\(chrome|msedge|firefox|iexplore|360se|QQBrowser)\.exe$' -and
                   $_.Target -match '(?i)\.exe$' } |
  Select-Object -First 40 | Format-List
```

红线特征（满足即列为疑点，仍要用户确认）：

- `Args` 里出现 `http://` / `https://` / `?utm` / 导航站域名，尤其**浏览器 exe 后面挂着网址**——这就是主页劫持最常见的写法。
- `Target` 指向 `%LOCALAPPDATA%`、`%TEMP%`、`C:\ProgramData\` 下的 exe，而不是真正的浏览器路径。
- `Icon` 指向用户目录（图标被换成「浏览器样子」以骗点击）。
- 同一浏览器在桌面/任务栏/开始菜单三个位置的 `Args` 不一致（只改了一个，说明是后加的）。

浏览器侧只读核查（读注册表与配置文件，不改）：

```powershell
# 默认浏览器与协议关联
Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\Windows\Shell\Associations\UrlAssociations\http\UserChoice' -ErrorAction SilentlyContinue |
  Select-Object ProgId, Hash
# 浏览器主页设置（以 IE/Edge 旧路径为例，Chrome 读 Preferences JSON）
Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\Internet Explorer\Main' -ErrorAction SilentlyContinue |
  Select-Object 'Start Page', 'Search Page', 'Default_Page_URL'
$p = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Preferences"
if (Test-Path $p) {
  $j = Get-Content $p -Raw -Encoding UTF8 | ConvertFrom-Json
  [pscustomobject]@{
    Homepage = $j.homepage; HomepageIsNewTab = $j.homepage_is_newtabpage
    StartupUrls = ($j.session.startup_urls -join ' | ')
    RestoreOnStartup = $j.session.restore_on_startup
  }
}
```

读到可疑 URL 只记录、不删除；改主页属于 L2，等授权。

### 4. 侦察总量上限与盲区

| 维度 | 上限 | 超限做法 |
|---|---|---|
| 时间窗 | 安装/日志/目录 30–60 天 | 用户要求更早，按「再往前 90 天」分页查，仍不许全量 |
| 条目数 | 每类 40–60 条，合计 ≤ 300 | 只留 Top N + 计数，写「另有 N 条未展开」 |
| 签名核验 | ≤ 40 个文件 | 只验筛出的疑点，不全盘验 |
| 快捷方式 | ≤ 400 个 `.lnk` | 超限只查桌面 + 开始菜单一层 |

必须写进报告的盲区：

- 非管理员会话读不到的注册表分支（`HKLM` 部分键）、`Get-BitLockerVolume` 之类需提权的调用。
- 用户级之外的安装（另一账户装的）、已经卸载但服务残留的、UWP/MSIX 包内的推广组件（`Get-AppxPackage` 只读列清单，但不判定）。
- 驱动级/内核态推广（有 `*.sys` 常驻）——本技能不分析内核驱动，转 `Windows排障.skill` 或 `蓝屏定因.skill`。
- 浏览器扩展（Chrome/Edge 扩展目录只读列名字与 ID，不逐个审代码）。

## 二、处置：定级 + 三道闸门

侦察结束后，把「建议动作」按影响分级，逐条给影响与回滚。**定级只针对写入动作，L0 侦察不在表内**。

| 级别 | 含义 | 本技能典型动作 | 回滚 |
|---|---|---|---|
| **L1 可逆** | 不删数据、可一键恢复 | 结束托盘进程、禁用（非删除）可疑自启项、`Disable-ScheduledTask`、停止非系统服务 | 重新启用任务/服务；进程重启即回 |
| **L2 需确认** | 改变软件存在状态 | 走官方卸载器卸载、`Remove-AppxPackage` 卸 UWP 推广包、把被改的主页/搜索引擎改回 | 重装该软件；主页改回原值（先记录原值） |
| **L3 高风险** | 删文件或注册表键 | 删残留目录、删 `Run` 注册表值、修复 `.lnk` 目标与参数、清浏览器配置里的推广项 | 先导出 `.reg` 备份 + 目录改名而非直删 |
| **L4 锁死** | 动系统完整性 | `takeown`/`icacls` 强改系统目录 ACL 后删除、改 `Winlogon`/`Shell` 等系统键、动组策略/`bcdedit`、删 `System32` 下任何文件 | 无通用回滚，必须系统还原点或重装 |

三道闸门（一个字都不许省）：

1. **核对校验**：把「要动的对象」逐条列出来——完整路径、注册表全键名、任务全名、要改成的值、当前值、影响范围、回滚方式。列不全就不许往下走。
2. **危险操作确认**：明确指出这条动作可能带来什么（软件打不开、开机项丢失、浏览器配置被重置、需要重登账户），并给出「不动它也行」的替代观察方案。
3. **人工最后授权**：等用户明确回答「执行 / 确认 / 做吧」。用户说「你看着办」不算授权；用户只授权了 A 项，不许顺手做 B 项。

**卸载优先级**（能低级别解决就不上高级别）：

1. 程序自带的卸载器（`UninstallString` 那条命令，原样执行，别自己拼参数）；
2. 系统「设置 → 应用 → 已安装的应用」；
3. `Get-AppxPackage <名> | Remove-AppxPackage`（仅 UWP/MSIX）；
4. 第三方卸载工具（最后手段，且它自己常是推广渠道，用前先看签名）。

**先备份再删**：任何 L3 动作前，把要删的注册表键导出（`reg export "键路径" "D:\backup\xxx.reg" /y`），把要删的目录改名成 `xxx.bak` 观察三天，确认无副作用再删。

## 三、误判表（这些「可疑」通常不是流氓软件）

| 现象 | 常见真相 |
|---|---|
| 托盘里厂商工具常驻（如主板/显卡/笔记本控制中心） | 驱动配套组件，签名有效，属 🟢，只需告知 |
| 杀毒/输入法/网盘自带更新器 | 正规软件的更新机制，签名有效 |
| 公司 IT 推送的软件、无签名的内部工具 | 组织统一部署，🟡，让用户问 IT |
| 用户自己装的冷门/开源工具（无数字签名） | 🟡，签名缺失不等于恶意 |
| 绿色免安装软件（无卸载项、无安装日期） | 清单里查不到属正常，靠目录与自启佐证 |
| Windows 自带组件（`Get Help`、`Phone Link`、OEM 预装） | 系统/OEM 预装，仅告知，不劝删 |
| 驱动附带的控制面板与遥测服务 | 属驱动，勿按推广处理 |
| 测试签名驱动/开发者模式组件 | 开发环境产物，🟡 |
| 浏览器扩展带来的新标签页 | 扩展行为，处理入口在扩展页而非系统 |
| 计划任务里名字叫 `Update` 的任务 | 大厂常用名，先验签再判 |

## 四、落盘：`adware_audit-<主机名>-<YYYY-MM-DD>.md`

写到当前工作目录 `reports\adware_audit-<TAG>-<YYYY-MM-DD>.md`，九节固定：

1. 一句话结论（广告来自哪里、几个程序、装于何时）
2. 环境与侦察范围（主机名、时间、上限参数、是否管理员）
3. 近期安装清单（表：时间 / 名称 / 发布者 / 签名 / 卸载入口 / 判定）
4. 自启与服务清单（表：类型 / 名称 / 路径 / 签名状态 / 判定三档）
5. 快捷方式与浏览器入口（表：`.lnk` 路径 / 目标 / 参数 / 图标 / 疑点）
6. 可疑项汇总（按 🔴/🟡 分组，每项一句「为什么可疑」+「需要用户确认什么」）
7. 建议处置（表：动作 / 级别 / 影响 / 回滚 / 是否已授权）
8. 盲区（逐条写没测到什么、为什么）
9. 原始输出摘要（截断到关键行，标注命令与时间）

## 五、进阶提示（只读工具，不装不明来源的「一键清理」）

- **Autoruns**（微软官方 Sysinternals）：自动运行项全景，带签名与 VirusTotal 列，只读查看最稳。
- **Process Explorer**：看进程树与签名、看谁拉起了谁。
- **Sigcheck**：批量验签与版本信息，`sigcheck -q -e -s <目录>`。
- 明确劝退：网上的「一键杀流氓」「注册表清理大师」多数本身就是推广渠道；本技能不引入任何第三方清理工具。

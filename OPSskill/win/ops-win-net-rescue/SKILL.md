---
name: ops-win-net-rescue
description: "Windows 上网急救技能：连着网却打不开网页、网速慢、代理/加速器/VPN 残留导致断网、DNS 异常、Hosts 被劫持时的 L0 只读诊断。先给大白话结论再附证据：网卡与连接 → 分层连通性（网关 / 纯 IP / 域名解析）→ 代理与 Hosts 残留 → 关键服务 → 目标侧对照；任何重置网络栈、刷新 DNS、清理代理的写入动作都按 L1–L3 定级并走三道闸门。仅在用户说「上不了网 / 打不开网页 / 网速慢 / 断网」时加载正文。"
---

# 网络急救（Windows）

## 这是什么

给普通用户的一线排查：**「图标显示连着网，但网页打不开」到底是哪一层坏了**。

默认假设用户不懂 `DNS`、`网关`、`代理`这些词，所以每一条结论先用一句人话讲清，再附命令与原始输出当证据。诊断全程 **L0 只读**；修网络要写注册表、重置栈、改 DNS，这些都在 §四 按 L1–L3 定级，逐条走三道闸门。

**不要做的事**：一上来就 `netsh winsock reset`、`ipconfig /release`、`netsh int ip reset`、卸载网卡驱动。这些是「修」不是「查」，没定位就重置等于把证据全擦掉，还会让用户重启后仍然坏。

**交付物**：一份 `net_rescue-<TAG>-<YYYY-MM-DD>.md`（七节）+ 一句人话结论。

## 加载与执行约定

本技能按需加载：目录只有 `SKILL.md`，只有被点名或用户说「上不了网 / 网页打不开 / 网速慢」时才读正文。

- 加载 = **只授权 L0 诊断**，不授权改配置。任何 `Set-*`、`New-*`、`Remove-*`、`netsh ... reset`、注册表写入都要先出提案。
- 每条探测都要带超时/次数上限：`ping -n 4`、`Test-NetConnection -InformationLevel Quiet`、`curl --max-time 10`、`Resolve-DnsName` 单次。**禁止**无界 `ping -t`、`tracert` 无限跳、全网段扫描、`Get-NetTCPConnection` 全表轮询。
- 只读核查 `hosts` 与代理配置，**不直接注释、不直接删行、不改注册表**；要改先备份并说明改了什么。
- 结论必须区分「已验证」与「没验证到」。扫不到的地方写进盲区，**不许用「网络正常」糊过去**。

## 一、先给结论卡（用户只看这一段）

按证据把问题归到四个方向之一，再给下一步：

| 方向 | 人话 | 关键证据 |
|---|---|---|
| **A. 本地没连上** | 电脑到路由器这一段就没通 | 网卡 `Disconnected` / 没有默认网关 / 网关 ping 不通 |
| **B. 网通了，DNS 抽风** | 能上 QQ 微信、打不开网页 | 纯 IP 能通，域名解析超时或解到错地址 |
| **C. 代理/加速器残留** | 关掉加速器就断网，或浏览器全部转圈 | 系统代理开着指向已卸载软件、WinHTTP 代理残留、虚拟网卡还在 |
| **D. 目标侧或链路问题** | 只有某几个网站不行，或全网都慢 | 单站点失败、TLS 报错、丢包/高延迟、时钟偏差 |

一句话模板：**「你的网络本身是通的（证据：ping 223.5.5.5 通、网关通），但域名解析失败（证据：nslookup 超时），所以网页打不开——属于 B 类。」**

## 二、L0 诊断链（按顺序，不跳步）

### 1. 网卡与连接状态

```powershell
Get-NetAdapter | Select-Object Name, InterfaceDescription, Status, LinkSpeed, MacAddress
Get-NetIPConfiguration | Select-Object InterfaceAlias, IPv4Address, IPv4DefaultGateway, DNSServer
Get-DnsClientServerAddress -AddressFamily IPv4 | Select-Object InterfaceAlias, ServerAddresses
```

- Wi-Fi 追加一条（含信号与速率，判断是不是「连上了但信号烂」）：

```powershell
netsh wlan show interfaces
```

- 判定：`Status` 为 `Disconnected`/`Media disconnected` → 方向 A；有 IP 但 `IPv4DefaultGateway` 为空 → A（DHCP 没给网关）；DNS 为空 → 走第 2 步看是否 DHCP 故障。
- 虚拟网卡噪声：`TAP-Windows`、`WireGuard Tunnel`、`Tailscale`、`OpenVPN`、`VMware`/`VirtualBox Host-Only`、加速器网卡常抢路由。它们出现在列表里是**证据**，不是故障本身，先别删。

### 2. 分层连通性（三层，逐层确认）

```powershell
# 2.1 网关（把 <GW> 换成第 1 步查到的默认网关）
ping -n 4 <GW>

# 2.2 纯 IP 外网（绕开 DNS）
ping -n 4 223.5.5.5
ping -n 4 1.1.1.1

# 2.3 域名解析：本机 DNS vs 指定公共 DNS 对比
Resolve-DnsName www.baidu.com -Type A -ErrorAction SilentlyContinue |
  Select-Object Name, IPAddress, Type
Resolve-DnsName www.baidu.com -Type A -Server 223.5.5.5 -ErrorAction SilentlyContinue |
  Select-Object Name, IPAddress, Type

# 2.4 TCP 443 与 HTTP 头（带超时）
Test-NetConnection www.baidu.com -Port 443 -InformationLevel Quiet -WarningAction SilentlyContinue
curl.exe -I --max-time 10 https://www.baidu.com
```

- 三层结果组合起来才是结论：**网关不通 = A；网关通、IP 通、域名失败 = B；IP 也不通但代理开着 = C；只有某域名/某端口失败 = D**。
- `curl` 报 `SSL certificate problem` 或证书时间异常 → 先查系统时间（见 §2.5），别急着判定「被劫持」。
- `Test-NetConnection -InformationLevel Quiet` 只回 `True/False`，适合快速判；要看细节再去掉 `Quiet`。

### 3. 代理与劫持排查（只读）

```powershell
# 3.1 系统代理（IE/WinINET，很多软件共用）
Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' |
  Select-Object ProxyEnable, ProxyServer, ProxyOverride, AutoConfigURL

# 3.2 WinHTTP 代理（服务/更新走这条，和上面不是一回事）
netsh winhttp show proxy

# 3.3 环境变量里的代理（命令行工具常读这个）
Get-ChildItem Env: | Where-Object Name -match 'PROXY' | Select-Object Name, Value

# 3.4 代理/加速器/VPN 残留网卡与进程（只看，不动）
Get-NetAdapter | Where-Object InterfaceDescription -match 'TAP|WireGuard|Tailscale|OpenVPN|Hyper-V|VMware|VirtualBox' |
  Select-Object Name, InterfaceDescription, Status
Get-Process | Where-Object ProcessName -match 'clash|v2ray|sing-box|verge|shadow|uu|xunyou|wegame|netch|surfshark|expressvpn' |
  Select-Object ProcessName, Id
```

- 常见「关掉加速器就断网」的形态：`ProxyEnable=1` 且 `ProxyServer=127.0.0.1:7890`（软件退了端口没人听）；`AutoConfigURL` 指向已不存在的 PAC；WinHTTP 代理还留着旧地址；虚拟网卡仍在且路由表默认路由指向它。
- `netsh winhttp show proxy` 显示 `Direct access (no proxy server)` 而 `ProxyEnable=1` → 两套代理不一致，浏览器转圈但系统更新正常，属典型 C 类。

### 4. Hosts 文件核查（只读，不改）

```powershell
$h = 'C:\Windows\System32\drivers\etc\hosts'
Get-Item $h -Force | Select-Object Length, LastWriteTime
Get-Content $h -ErrorAction SilentlyContinue | Where-Object { $_ -match '\S' -and $_ -notmatch '^\s*#' } |
  Measure-Object | Select-Object Count
```

- 判定三条：**条目数突然上百**（正常通常个位数到几十）；**出现指向 `127.0.0.1` / `0.0.0.0` 的非 `localhost` 域名**（典型劫持/破解屏蔽）；**单行超长**（把多个域名塞一行）。
- 只读核查，不要现场注释掉；要改必须备份原文件、逐行说明，属 L1（见 §四）。
- 文件被安全软件锁定读不到 → 记盲区，说明「hosts 未能核查，可能被安全软件保护」。

### 5. 关键服务与时钟

```powershell
Get-Service Dnscache, Dhcp, NlaSvc, netprofm, WlanSvc -ErrorAction SilentlyContinue |
  Select-Object Name, DisplayName, Status, StartType
w32tm /query /status
```

- `Dnscache` 停了 → 解析全废（B 类，但根因是服务）；`Dhcp` 停了 → 拿不到 IP（A 类）；`WlanSvc` 停了 → Wi-Fi 列表都出不来。
- 时间偏差 > 5 分钟会直接导致 HTTPS 证书校验失败，表现像「被劫持」，实际是时钟问题——先校正时间再谈其它。

## 三、判定表（对着证据下结论）

| 现象 | 最可能方向 | 复核点 | 下一步 |
|---|---|---|---|
| 网卡断开 / 无 IP / 无网关 | A | `Get-NetIPConfiguration` 是否空 | 查网线/路由器/驱动；DHCP 是否关闭 |
| 网关通，`223.5.5.5` 通，域名超时 | B | 两个 DNS 对比是否都失败 | 换 DNS / 清解析缓存（L1） |
| 网关通，IP 通，域名解析到错地址 | B/C | hosts 与代理 PAC | 查 hosts、查 DNS 劫持 |
| 全网都慢，`ping` 高延迟丢包 | A/D | 网关延迟是否也高 | 判断是内网还是上游 |
| 只有浏览器转圈，其它 App 正常 | C | 系统代理 / PAC / 扩展 | 关代理（L1） |
| 关加速器后断网 | C | 代理开关 + 虚拟网卡 + 路由 | 恢复代理或卸残留（L2） |
| 单站点打不开，其它正常 | D | 该站 IP/端口、证书 | 目标侧问题，别乱改本机 |
| HTTPS 证书报错 | 时钟/中间人 | `w32tm /query /status` | 校时；若是公司代理则属策略 |

## 四、修复动作定级与三道闸门

诊断只负责定位，修复一律先出提案：**动作 / 级别 / 影响 / 回滚 / 验证命令**。

| 动作 | 级别 | 影响 | 回滚 |
|---|---|---|---|
| `ipconfig /flushdns` | L1 | 清本地解析缓存，几秒内变慢一次 | 无需（自动重建） |
| 关闭系统代理（`ProxyEnable=0`） | L1 | 依赖代理的软件会直连，可能打不开外网 | 记下原 `ProxyServer` 值，可原样写回 |
| 清理 hosts 异常行 | L1 | 被屏蔽的域名会恢复解析 | 先复制 `hosts.bak-<日期>` |
| 改 DNS 为公共 DNS | L2 | 内网域名/公司资源可能解析不到 | 记原 DNS，改回即可 |
| 禁用/卸载加速器虚拟网卡 | L2 | 该软件功能失效，可能需要重装 | 设备管理器「启用设备」或重装 |
| `Restart-NetAdapter` | L2 | 短暂断网（几秒），远程会话会掉 | 无需；远程操作前先确认有本地通道 |
| `netsh winsock reset` | L3 | 需重启，重置 LSP 链，个别安全软件/抓包工具要重装 | 系统还原点 |
| `netsh int ip reset` | L3 | 需重启，IP 配置回到默认 | 系统还原点 + 记录静态 IP |
| 重装网卡驱动 | L3 | 可能丢自定义高级设置 | 驱动回滚 / 还原点 |

**三道闸门（原文）**：核对校验 → 危险操作确认 → 人工最后授权。

- 核对校验：逐条确认路径/键值存在、当前值、预期值、是否在盲区。
- 危险操作确认：用户明确说「确认执行第 N 条（关代理 / 刷 DNS / 重置栈）」，不接受「看着办」。
- 人工最后授权：一条一条执行，执行前再贴一次原值与预期值；L3 动作前先建还原点或说明无法建。

**L3 动作的额外要求**：先说清「要重启」「远程会断」「可能影响 XX 软件」，并给替代方案（先试 L1/L2）。远程协助场景下，改网络栈前必须留一条不依赖当前网络的回退通道（本地账号、IPMI、现场人手）。

## 五、落盘模板

`net_rescue-<TAG>-<YYYY-MM-DD>.md`，七节：

1. 一句话结论（方向 A/B/C/D + 证据）
2. 网卡与 IP/DNS 现状
3. 分层连通性结果（网关 / 纯 IP / 域名，含耗时与丢包）
4. 代理与残留（系统代理、WinHTTP、环境变量、虚拟网卡、可疑进程）
5. hosts 核查（条目数、可疑条目摘录、是否被锁）
6. 服务与时钟
7. 盲区与建议动作（按 L1–L3 排序，每条带回滚）

## 六、常见误判（普惠场景高频）

- **「已连接，无 Internet」不代表真断网**：Windows 的 NCSI 探测域名被墙/被公司网关拦时也会这么显示，先做 §2 三层测试再说。
- **关掉加速器就断网，多半不是「网卡坏了」**：是代理开关还开着、端口没人听。别急着重装驱动。
- **DNS 改成 8.8.8.8 不一定更快**：国内网络下常更慢甚至超时；换公共 DNS 要给候选并测延迟，别默认谷歌。
- **`ping` 通不代表网页能开**：ICMP 通、443 被拦很常见（公司网、校园网）。要测 `Test-NetConnection -Port 443`。
- **浏览器开了 DoH/安全 DNS**：会绕过系统 DNS，导致「系统解析正常但浏览器仍失败」。查浏览器设置，别只查 `ipconfig /all`。
- **hosts 被安全软件锁定**：读得到改不了；此时只报「疑似劫持 + 无法修改」，不要反复尝试写入。
- **IPv6 优先导致「某些网站特别慢」**：`Get-NetIPInterface -AddressFamily IPv6` 看是否启用但无实际出口；这属 L2 调整，先给证据。
- **公司/校园网要求认证**：门户没登录时表现为「全网不通」，先看是否被重定向到认证页（`curl -I http://captive.apple.com`）。

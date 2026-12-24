---
name: ops-linux-net-rescue
description: "Linux 网络急救（Ubuntu 24.04.3 Server 基线）：按 G0–G8 做 L0 只读诊断——系统与工具、链路与地址、路由/邻居/策略、DNS 与配置源、有界连通性、监听与连接、UFW/nftables/iptables/firewalld、SSH 管理面、时间与日志（systemd-timesyncd / chrony / ntpd 后端只读证据）；总预算 90 秒，带输出截断上限、8 个统一状态和可复核结论。加载仅授权 L0；网络、路由、DNS、防火墙、SSH 变更按 L0–L4 定级并过三道闸门。仅在用户点名 Linux网络急救.skill / LinuxNetRescue.skill / ops-linux-net-rescue，或明确遇到 Linux 断网时加载正文。"
---

# Linux 网络急救（ops-linux-net-rescue）

## 这是什么

这是一份**网络故障的 L0 只读取证与分流技能**，基线目标是 Ubuntu 24.04.3 Server 虚拟机，面向 systemd-networkd / systemd-resolved / netplan，同时能识别 NetworkManager 与 firewalld 是否存在。它先回答「故障落在链路边、路由边、DNS 边、监听/防火墙边、SSH 管理面，还是目标侧/尚未定因」，再给出下一步动作。它不替代 14 维的 `ops-linux-host-triage`，也不替代快速巡检；本技能专注网络一条线。

- **加载即 L0**：只读取证、带超时和数量上限，不需要先问「可以开始吗」。
- **结论先行**：第一段先给方向、已验证证据与未验证项；命令和原文放后面。
- **不把「没查到」写成「正常」**：空输出、权限不足、工具缺失、超时都分别标记。
- **只有 >L0 的变更才进入闸门**：任何写入、服务重载、防火墙/路由/DNS/SSH 调整按第 5–7 节执行；本技能自身不顺手改配置。
- **按需加载**：只在用户说「Linux 网络急救」「Linux网络急救.skill」「LinuxNetRescue.skill」「ops-linux-net-rescue」或明确描述 Linux 断网、解析失败、网关不通、SSH 连不上时加载正文。泛泛的「看看这台机器」走 `ops-linux-host-triage`，快速体检走 `ops-linux-quick-triage`。

交付物：`net_rescue-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` 用 `LINUX` 或主机标签）。格式见第 8 节。

---

## 1. 结论卡与分流

先写一句结论，格式固定：

> **结论**：方向 `<A–F>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 本地链路/地址** | 网卡没就绪/网线或 VM 虚拟网卡没起来，或地址没拿到 | G1 显示接口无 `LOWER_UP`、无 IPv4/IPv6 地址，或地址 `tentative`/`dadfailed`；G2 无可用默认路由 | 查接口与 VM 网络；缺少地址且 DHCP 失败时转 L3 排查 |
| **B. 路由/邻居/策略** | 本机有地址，但出口选错、默认路由缺失或网关邻居解析失败 | G1 有地址；G2 没有预期 `default`，或 `ip rule show`/`ip route show table all` 显示策略错误，`ip route get` 仅作辅助；邻居 `FAILED`/`INCOMPLETE`；G4 网关探测失败 | 先补证路由表/策略路由/VM 网络；路由变更为 L3，默认管理路由改动为 L4 |
| **C. DNS/解析** | 纯 IP 能通，域名解析失败、超时或结果与预期不符 | G4 网关/纯 IP 探测成功，`resolvectl query`/`getent` 失败或返回异常；G3 显示解析器或配置源异常 | 查 resolver 与 netplan/NM/networkd；DNS 变更 L3（主 DNS/后端替换 L4） |
| **D. 监听/防火墙** | 服务没在正确地址监听，或监听存在但被防火墙挡住 | G5 监听地址/端口与预期不符或缺失；G6 对应规则阻断；独立客户端连接失败 | 先核对服务；规则变更 L3，整表清空/重置 L4 |
| **E. SSH 管理面** | 网通但 SSH 新连接失败，或管理端口/监听/认证配置异常 | G7 显示 `ssh.service`/`ssh.socket` 状态、监听或 `sshd -T` 与预期不符；G5 无对应监听 | 保持现有会话与带外控制台；SSH 变更 L3，停服/删旧端口 L4 |
| **F. 目标侧/上游/不确定** | 本机关键层都有证据，但目标或上游不响应；或证据不足 | 本机 G1–G3 与网关探测有证据，目标探测失败/超时，或关键组未执行 | 标「不确定」，补测或把范围交给目标侧；不要用本机变更代替定位 |

**判定顺序**：先看 G0（能不能查、查得全不全），再看 G1/G2（有没有链路与出口），G4 用来区分「IP 通不通」与「域名通不通」，G5/G6 用来交叉核对监听与规则，G7 单独判断 SSH，G8 排除时钟偏差。**只有一个组的结果不足以给高置信度结论**；如关键组是「未检查/超时或部分完成/无权限」，结论写「不确定」。

**「网络正常」的成立条件**：G1 地址与接口、G2 默认路由/策略、G3 解析器、G4 网关与至少一个目标、G5 关键监听、G6 当前防火墙后端、G7 SSH 均有实际输出（可选后端不适用时除外），且各项与预期一致。少一项就写「未完全验证」。

---

## 2. L0 纪律、8 个状态、预算与截断

### 2.1 统一状态（每个子项和每个组都要标）

| 状态 | 什么时候写 | 触发示例（Ubuntu 24.04.3 Server） | 报告处理 |
|---|---|---|---|
| **正常** | 命令真实执行、退出码符合预期、输出完整，且结论与预期一致 | 基线地址/默认路由/SSH 22 均符合现场预期 | 附证据；不得用「未运行」冒充 |
| **异常** | 命令真实执行并证明故障，例如缺少默认路由、邻居 `FAILED`、关键监听缺失、规则阻断 | 有 IPv4 默认路由却仍 blackhole；UFW/inet 表明确阻断目标端口 | 写证据与影响面；不自动修复 |
| **不确定** | 命令执行了，但结果有歧义、需要与另一组交叉验证、或只能证明「未发现」 | `ip route get` 与 `ip rule`/`ip route show table all` 冲突；只看到监听但拿不到权限 | 写「下一步补证」，结论不与异常混同 |
| **未检查** | 因整轮 90 秒预算不足、剩余时间少于 8 秒、前置条件缺失（没有默认网关/探测目标），或前一组中止而未运行 | 总预算耗尽后未跑 G6/G7；没有 <GW> 时 G4 网关/大包探针未执行 | 写「未检查 + 原因」进入盲区；不得写成正常；runner 对未运行组和未运行子项保留占位 |
| **无权限** | 命令因 `Operation not permitted`、`Permission denied`、需要 root 而失败 | 非 root 的 `nft`/`iptables`/`ufw status`；`ss` 无 PID；`sshd -T` 报 `no hostkeys available` | 标明所需权限与受影响字段；不自动 `sudo` 代为提权 |
| **不适用** | 该功能/后端在该主机或场景本来就不存在、明确未启用或未被使用 | IPv6 只有链路本地地址且无全局/默认路由；未安装且无配置引用的 NetworkManager/firewalld；容器内没有链路字段 | 写「不适用 + 原因」；不算故障；若功能已配置/被引用却缺失或失效，转「工具缺失」或「异常」 |
| **工具缺失** | 所需命令或工具不在 PATH；或本应使用的后端命令缺失但有配置引用 | 受限 PATH 中没有 `nft`/`curl`；已安装/使用的后端命令缺失 | 写替代路径或盲区；不用猜输出 |
| **超时或部分完成** | 任一命令超时、组超时、输出被截断，或只完成了组内部分命令 | 单条 `ping` 4 秒超时；组输出超过 120 行/64 KiB；总预算提前截断 | 写明截断/超时点；后续组视剩余预算决定是否继续 |

判定规则：

- **先判“是否启用/被引用”，再判“缺失/故障”**：后端没有被使用且没有配置引用时，缺少该后端工具记「不适用」；配置或当前系统正在使用该后端、命令却缺失记「工具缺失」。IPv6 只有链路本地地址、系统没有 IPv6 默认路由时，IPv6 相关探针记「不适用」；有全局 IPv6 地址或已配置 IPv6 默认路由却缺失时才记「异常」。
- **组状态只由子项状态按规则汇总，组级退出码（RC）不得单独作为结论**：一个组内同时出现多种状态时，组状态取最影响结论的那个（顺序：异常 > 无权限/工具缺失/超时或部分完成/未检查 > 不确定 > 正常），并在明细里保留所有子项状态。只有全部必需子项真实执行、输出完整、结论与预期一致，组才写「正常」。
- **管道不传递真实 RC**：`cmd | head` 的退出码通常只反映 `head`，不得据此断言 `cmd` 成功。统一 runner 对每条子命令单独记录 `rc`、stdout/stderr、墙钟耗时、是否超时、是否截断；必要时使用 `set -o pipefail` 或 `PIPESTATUS`。`rc=0` 加空输出、截断输出或权限错误，同样不得直接写「正常」。
- **退出码分类**：GNU `timeout` 返回 `124`（或 `--kill-after` 后的 `137`）归「超时或部分完成」；命令缺失（`127`）归「工具缺失」；权限拒绝（`126`/`EACCES`、`Permission denied`）归「无权限」；`sshd -T` 的 `no hostkeys available` 也归「无权限」。其它非零值先看 stderr 和运行身份，再归「异常」或「不确定」，不单凭数字定因。
- **未检查/不适用必须有可见占位**：每个未运行组、未运行子项都要写出状态和原因（如 `未检查(reason=budget<8s)`、`不适用(reason=no_ipv6_default_route)`）；不得留空白，也不得用「未见异常」代替未知。

### 2.2 预算与上限

| 范围 | 上限 | 到达上限时 |
|---|---|---|
| 整轮 L0 | **90 秒**；顶层探针 **≤ 60 条** | 剩余时间不足 8 秒时停止启动新组；未跑组记「未检查」 |
| G0 | 5 秒 | 记超时或部分完成；继续时只跑核心组 |
| G1 | 6 秒 | 保留已有输出，截断处标「超时或部分完成」 |
| G2 | 6 秒 | 同上；不再追加无限路由表查询 |
| G3 | 8 秒 | 同上 |
| G4 | 20 秒；单次探测 4–5 秒；最多 4 个探测目标；每个目标最多小包 + 一次有界大包 | 因预算未跑的目标/包长记「未检查」；无 IPv6 能力记「不适用」；不把失败都归为目标侧 |
| G5 | 6 秒 | 同上 |
| G6 | 12 秒；先 `nft list tables` 全表，再按非 UFW 表定向，最多展开到预算/行数上限 | 任一后端超时或表规则被截断时停止追加，组标「超时或部分完成」，并写明未覆盖的表 |
| G7 | 8 秒 | 同上；保持仅查询 |
| G8 | 8 秒 | 同上 |
| 单条命令 stdout | **64 KiB 或 120 行**，任一先到即截断 | 标截断；保留错误摘要与关键行 |
| 单条命令 stderr | 16 KiB 或 40 行 | 标截断 |
| 单组输出（原样证据） | **256 KiB** | 超限即截断，只保留头部/尾部与关键行索引 |
| 原始证据总量 | **1 MiB** | 超限时先保留每组的摘要与关键截图，原文移入本地归档 |
| 最终报告 | **32 KiB 或 300 行**以内 | 超限用表格汇总，命令原文放附录或本地证据文件 |

执行纪律：

- **统一 runner**：每条命令的真实调用为 `timeout <秒>s bash -c '<命令>'`（或等价进程级超时）；runner 记录退出码、墙钟耗时、stdout/stderr 是否截断、是否超时。命令示例中的 `timeout` 是上限；管道里的 `head` 只是辅助上限，不替代状态记录。
- **只读**：只能运行查询、读取、统计与有界连通性探测；不得执行 `ip ... add/del/set/flush`、`resolvectl flush-caches`、`netplan apply/try`、`systemctl restart/reload/stop`、`ufw ...`（非 status）、`nft add/delete/flush`、`iptables -F/-X/-D/-A/-I`、`sshd` 重载、`nmcli ... modify/up/down`、`sysctl -w`、`tee` 写入系统配置。
- **不用 `sudo` 代替权限判断**：当前用户无权限时记「无权限」；需要 root 才能看清的字段（如 `ss -p` 的 PID、`nft`、`iptables`、`sshd -T`）写入盲区，后续在变更单中说明如何补证。
- **不扫网段、不做全表连接枚举**：G4 只访问明确的网关/目标；G5 只列监听与有界 established；不运行无 `-c` 的 `tcpdump`、不 ping 通配地址、不循环扫端口。
- **不读敏感明文**：配置只筛选与网络相关的键；报告前对密钥、口令、Token、Wi-Fi/PPP 凭据和私钥遮蔽。原始证据只在本机/受控目录留存。
- **不把写盘当 L0**：本技能的输出报告是唯一允许的落盘产物；备份与回滚脚本属于 >L0 的变更准备，获准后按变更单执行，不能混在本轮只读命令里。

---

## 3. G0–G8 只读取证组

**通用约定**：以下所有命令均为 L0；`<GW>`、`<IFACE>`、`<PROBE_IP>`、`<PROBE_IP6>`、`<PROBE_NAME>`、`<TCP_PORT>` 由 G0–G2 现场结果或用户给出，缺失的探测写「未检查/不确定」，不用猜。每组按顺序执行，组结束后先落组状态，再决定下一组。

### G0 环境与工具（5 秒）

```bash
timeout 5s bash -c '
id
. /etc/os-release 2>/dev/null && printf "%s\n" "$PRETTY_NAME"
uname -r
systemd-detect-virt 2>/dev/null || true
systemctl --version 2>/dev/null | head -n 1
ip -V 2>&1
ss -V 2>&1
for c in ip ss resolvectl networkctl nmcli netplan dig getent curl ufw nft iptables firewall-cmd sshd systemctl journalctl timedatectl chronyc chronyd ntpq ntpd timeout ping; do
  command -v "$c" >/dev/null 2>&1 || printf "MISSING %s\n" "$c"
done
' 2>&1 | head -n 120
```

判读：记录发行版/内核、虚拟化标识（`kvm` 等）、关键工具是否缺失。G0 不据「工具缺失」直接判断网络坏；但后续用到该工具时该组记「工具缺失/未检查」。非 root 的 `id` 输出必须保留，决定 G5/G6/G7 的无权限盲区。

### G1 链路与地址（6 秒）

```bash
timeout 6s bash -c '
ip -br link
ip -br addr
ip -s -s link
' 2>&1 | head -n 120
```

判读：看物理/虚拟接口是否有 `UP,LOWER_UP`（或 `UNKNOWN` 的隧道/环回）、是否拿到地址、是否 `tentative`/`dadfailed`/`deprecated`，MTU 是否异常。`lo`、`veth*`、`docker0`、`br-*`、`virbr*` 是可能的宿主/容器/虚拟化噪声；按默认路由对应的接口确认主线，不凭接口名猜。若接口存在但无地址，记「A 本地链路/地址」候选，仍要结合 G2 的默认路由。

### G2 路由、邻居与策略（6 秒）

```bash
timeout 6s bash -c '
printf "== default routes ==\n"
ip route show default 2>&1
ip -6 route show default 2>&1
printf "== rules ==\n"
ip rule show 2>&1 | head -n 40
printf "== v4 policy/blackhole rows ==\n"
ip route show table all 2>&1 | grep -E "blackhole|unreachable|prohibit" | head -n 30
printf "== v6 policy/blackhole rows ==\n"
ip -6 route show table all 2>&1 | grep -E "blackhole|unreachable|prohibit" | head -n 30
printf "== v4 all tables ==\n"
ip route show table all 2>&1 | head -n 70
printf "== v6 all tables ==\n"
ip -6 route show table all 2>&1 | head -n 50
printf "== neighbors ==\n"
ip neigh show 2>&1 | head -n 50
sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding 2>/dev/null
if [ -n "${PROBE_IP:-}" ]; then ip route get "$PROBE_IP" 2>&1; fi
if [ -n "${PROBE_IP6:-}" ]; then ip -6 route get "$PROBE_IP6" 2>&1; fi
' 2>&1 | head -n 120
```

**判读优先级**：`ip rule show` + `ip -4/-6 route show table all`（含 `blackhole/unreachable/prohibit`、规则优先级、表号与前缀）是策略路由的主证据；`ip -4/-6 route get` 只作辅助线索。两者冲突时（例如规则/表明确是 blackhole，而 `route get` 仍返回默认路径），子项记「不确定」，保留规则/表号/前缀并按主证据判断方向，再用 `ip route show table <ID>` 补证；不得只凭 `route get` 判正常，也不得据此提出路由修复。`default` 缺失、metric 冲突、多默认路由、`unreachable/blackhole/prohibit`、策略规则改变实际出口，都是 B 类证据；`ip neigh show` 只有 `REACHABLE/STALE/DELAY/PROBE/PERMANENT` 等可见状态，`FAILED/INCOMPLETE` 是邻居解析失败线索，不等于目标侧故障。`ip route show table all` 包含 `local`/`broadcast`，数量多时按上限截断并记「超时或部分完成」，不追加无界查询。IPv6 只有链路本地地址且无 IPv6 默认路由时，IPv6 默认路由项记「不适用」；有全局 IPv6 地址或已配置 IPv6 默认路由却缺失时记「异常」。转发开关只在做网关/桥接判断时使用，单项异常不靠它单独定因。

### G3 DNS 与配置源（8 秒）

```bash
timeout 8s bash -c '
systemctl is-active systemd-resolved systemd-networkd NetworkManager 2>&1
resolvectl status 2>&1 | head -n 60
resolvectl dns 2>&1
resolvectl domain 2>&1
readlink -f /etc/resolv.conf
sed -n "1,40p" /etc/resolv.conf
ls -l /etc/netplan 2>&1
grep -nE "dhcp4|dhcp6|addresses|routes|nameservers|search|gateway4|gateway6|renderer" /etc/netplan/*.yaml 2>/dev/null | head -n 60
nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status 2>/dev/null || echo "NM_UNAVAILABLE_OR_NO_ACTIVE"
' 2>&1 | head -n 120
```

判读：先识别谁在管解析——`systemd-resolved`、NetworkManager 还是静态 `/etc/resolv.conf`；`127.0.0.53` 是 resolved 的 stub，不等于「DNS 地址写错」。`/etc/resolv.conf` 是指针还是普通文件、`resolvectl` 显示哪些 `DNS Servers`/`DNS Domain`/`Current DNS Server`，比单看文件更可靠。netplan 文件存在不等于已应用，必须和运行时 `ip`/`resolvectl`/`networkctl` 交叉。配置筛选只输出网络键，不打印整份含口令的 YAML。

### G4 有界连通性（20 秒，单探测 4–5 秒，最多 4 个目标；同目标最多小包 + 一次大包）

```bash
# 1) 网关（<GW> 来自 G2；没有默认网关就跳过并记未检查）
timeout 5s ping -c 3 -W 2 <GW> 2>&1 | head -n 20
# 1b) 有界大包/MTU：IPv4、DF、payload 1400（IP 包约 1428 B）。没有 <GW> 时记未检查，接口基线 MTU 更低时按现场调整 payload。
timeout 4s ping -M do -s 1400 -c 2 -W 2 -i 0.2 <GW> 2>&1 | head -n 20
# 有 IPv6 默认网关 <GW6> 时，按同一上限做 IPv6 大包探测；无 IPv6 能力或无默认路由记「不适用(reason=no_ipv6_default_route)」，仅因预算未跑记「未检查」：
# timeout 4s ping -6 -c 2 -W 2 -s 1400 <GW6> 2>&1 | head -n 20
# 2) 目标纯 IP（绕开 DNS）
timeout 5s ping -c 3 -W 2 <PROBE_IP> 2>&1 | head -n 20
# 3) 域名解析：系统解析器 + NSS 两路对照
timeout 4s resolvectl query <PROBE_NAME> 2>&1 | head -n 30
timeout 4s getent ahostsv4 <PROBE_NAME> 2>&1 | head -n 12
# 4) HTTP/TCP 之一：用 HTTP HEAD 观察连接和 TLS/重定向，或用显式 TCP_PORT 做连接探测
timeout 5s curl -sS -I --connect-timeout 3 --max-time 5 "http://<PROBE_NAME>/" 2>&1 | head -n 15
if [ -n "${TCP_PORT:-}" ]; then timeout 4s bash -c 'exec 3<>/dev/tcp/<PROBE_IP>/'"$TCP_PORT" 2>&1; fi
```

判读：`ping` 失败可能只是 ICMP 被过滤；看 G2 路由与 G4 的 DNS/TCP/HTTP 组合。G4 的子项包括网关小包、有界大包/MTU、纯 IP、DNS、HTTP/TCP；任一大包探测失败都保留为独立子项，不能被其它成功项覆盖。**MTU 判读**：小包成功不代表 MTU 正常；`ping -M do -s 1400` 若返回 `message too long, mtu=...`，说明本机/路径发送尺寸受限；返回 `Frag needed and DF set (mtu=...)`，说明路径 MTU 较小；若只是超时，可能只是 ICMP 被过滤或丢包，需与 G1 的 MTU、小包结果及错误文本组合，证据不足时记「不确定」，不直接判网卡故障。接口基线 MTU 低于 1428 时，先记录现场 MTU 并把 payload 调整到 `MTU-28` 作对照，不把本来就不允许的包长当故障。IPv6 无全局地址/默认路由时，IPv6 大包项记「不适用」；有 IPv6 时按同样上限探测。DNS 两路结果不一致时，检查 `/etc/hosts`、NSS、搜索域、DoH/解析器区别，不把其中一路当唯一真相。`curl` 报证书错误先看 G8 时钟；报连接超时再区分路由、防火墙、目标端口。所有目标均为显式提供，不扫其它地址。超时但其它探测成功，该子项记「超时或部分完成」，不要掩盖为「目标侧」。

### G5 监听与连接（6 秒）

```bash
timeout 6s bash -c '
ss -lntup 2>&1 | head -n 80
ss -lunp 2>&1 | head -n 40
ss -tnp state established 2>&1 | head -n 60
ss -s 2>&1
' 2>&1 | head -n 120
```

判读：注意 `127.0.0.1`/`[::1]` 仅本机可达，`0.0.0.0`/`[::]` 才是全地址监听候选；监听不等于外部可达，要结合 G6 与独立客户端。端口 22 有监听不代表 `sshd` 新登录成功；端口 53 的 `127.0.0.53` 是 resolved stub；配置中的服务端口没有监听，优先查服务本身而非改防火墙。`ss -p` 无 PID 通常是权限，不是「没有进程」。

### G6 防火墙与转发（12 秒）

```bash
timeout 12s bash -c '
printf "== ufw ==\n"; ufw status verbose 2>&1 | head -n 70
printf "== nft tables (all) ==\n"; nft list tables 2>&1
printf "== nft non-ufw table rules ==\n"
while read -r _ fam name; do
  [ -n "${name:-}" ] || continue
  if nft list table "$fam" "$name" 2>/dev/null | grep -qE "chain ufw6?-user-input "; then
    printf "ufw-owned (table listed above): table %s %s\n" "$fam" "$name"
  else
    printf "== table %s %s ==\n" "$fam" "$name"
    nft list table "$fam" "$name" 2>&1 | head -n 60
  fi
done < <(nft list tables 2>/dev/null) 2>&1 | head -n 55
printf "== iptables ==\n"; iptables -S 2>&1 | head -n 40; iptables -t nat -S 2>&1 | head -n 20
printf "== firewalld ==\n"; firewall-cmd --state 2>&1; firewall-cmd --list-all 2>&1 | head -n 30
printf "== backend ==\n"; update-alternatives --query iptables 2>/dev/null | grep -E "^(Value|Alternative)" | head -n 8
' 2>&1 | head -n 120
```

判读：先看 **`nft list tables` 的完整表清单**（family + table 名），再按表定向读取非 UFW 表的规则；`table ip filter` 等 UFW 管理表先列名、跳过完整规则展开，不因 UFW 表很大就把后面的自定义表截掉。不得把单条 `nft list ruleset | head -n 110` 当作 L0 的唯一证据：UFW 的残留表可能占满前 110 行，导致 `table inet <TEST_TABLE>` 等独立表漏报。需要完整备份或交叉核对时仍可读取 `nft list ruleset`，但截断时组状态必须记「超时或部分完成」。`ufw status` 显示 inactive 时，Docker、libvirt、Kubernetes 或手工 nft/iptables 规则仍可能存在；`iptables -S` 与 nft 要看后端（`iptables-nft` 与原生 nft 的关系）。`firewalld` 没运行且未被配置引用时通常是「不适用」，若配置引用了它而 `firewall-cmd` 缺失则为「工具缺失」。`nft list tables` 本身被截断、超时或无权限时，分别记「超时或部分完成/无权限」并写明未覆盖的表；某张非 UFW 表在 60 行上限被截断时，该子项同样记「超时或部分完成」并写出表名，不得宣称该表无阻断规则。`ufw`/`nft`/`iptables` 的权限错误不得降级为「无规则」。

### G7 SSH 管理面（8 秒）

```bash
timeout 8s bash -c '
printf "== services ==\n"
systemctl is-active ssh.service 2>&1
systemctl is-active ssh.socket 2>&1
printf "== socket listen ==\n"
systemctl show ssh.socket -p ActiveState -p Listen 2>&1 | head -n 20
printf "== socket unit ==\n"
systemctl cat ssh.socket 2>&1 | head -n 50
printf "== sshd -t ==\n"
sshd -t 2>&1 | head -n 20
printf "== sshd -T ==\n"
sshd -T 2>&1 | grep -E "^(port|listenaddress|permitrootlogin|passwordauthentication|pubkeyauthentication|allowusers|allowgroups|strictmodes) |no hostkeys available|Could not load host key|Permission denied" | head -n 30
printf "== all listeners (ports; pids when permitted) ==\n"
ss -H -ltnp 2>&1 | head -n 80
' 2>&1 | head -n 120
```

判读：Ubuntu 24.04.3 Server 要同时识别 `ssh.service` 与 `ssh.socket`——传统 `sshd` 常驻和 socket 激活的 ListenStream 是两套入口。`ssh.service` inactive 不等于 SSH 没监听；`ssh.socket` active 时以 `systemctl show ssh.socket -p Listen` 和 `ss` 的实际监听为准。`sshd -T` 的 `port`/`listenaddress` 是 daemon 配置展开，**不代表 `ssh.socket` 的实际 Listen**：socket activation 场景下两者可能不同，需分别记录并以实际 `Listen` 为准。**非 root 权限**：`sshd -t`/`-T` 可能因读取 host key 报 `no hostkeys available`、`Could not load host key` 或 `Permission denied`，此时记「无权限」，不得判成配置语法错误；只有具备相应权限的语法失败才归「异常」。**端口覆盖**：`ss` 不得只用 `:22` 过滤，否则会漏掉自定义 SSH 端口或无 PID 的监听；先列全部 `-ltnp` 监听，再与 socket 的 `Listen` 字段逐项核对。`ss -p` 无 PID 也不等于无进程。G7 不建立登录会话、不测试口令、不改认证配置。

### G8 时间与网络日志（8 秒）

```bash
timeout 8s bash -c '
timedatectl 2>&1 | head -n 20
timedatectl timesync-status 2>&1 | head -n 20
printf "== NTP backend units ==\n"
for u in systemd-timesyncd.service chronyd.service chrony.service ntp.service ntpd.service ntpsec.service; do
  printf "%s: " "$u"; systemctl is-active "$u" 2>&1 | head -n 1
done
if command -v chronyc >/dev/null 2>&1; then
  printf "== chronyc tracking ==\n"
  timeout 2s chronyc -n tracking 2>&1 | head -n 20
  printf "== chronyc sources ==\n"
  timeout 2s chronyc -n sources -v 2>&1 | head -n 40
else printf "MISSING chronyc\n"; fi
if command -v ntpq >/dev/null 2>&1; then
  printf "== ntpq -p ==\n"
  timeout 2s ntpq -p 2>&1 | head -n 40
else printf "MISSING ntpq\n"; fi
journalctl -u systemd-networkd -u NetworkManager -u systemd-resolved --since "-30 min" -n 80 --no-pager 2>&1 | head -n 80
journalctl -k --since "-30 min" -n 60 --no-pager 2>&1 | head -n 60
' 2>&1 | head -n 120
```

判读：时间偏差可能让 HTTPS 证书、Kerberos 或日志时间线错乱；`System clock synchronized: no` 在刚启动的虚拟机里可能尚未同步，应标「不确定」而不是直接判故障。时间同步后端不能预设为 `systemd-timesyncd`：先用 `systemctl is-active` 与 G0 的工具探测识别当前后端，再按后端只读取证。`timedatectl timesync-status` 用于 systemd-timesyncd，不能把它的报错/空输出当作 chrony 或 ntpd 的健康证明；chrony 看 `chronyc -n tracking`（Stratum、Ref time、System time offset、Leap status）和 `chronyc -n sources -v`（`^*` 当前源、`^+` 候选、`^?` 不可达/未使用等）；ntpd 看 `ntpq -p`（`*` 当前源、`+` 候选、`-` 离群、`x` 等以及 reach/offset/jitter）。工具缺失、无权限、超时、无源分别记「工具缺失/无权限/超时或部分完成/不确定」，不得用空输出或「未发现异常」冒充后端已同步。日志只取最近 30 分钟并限行；没有输出、`Journal` 不可读（权限/无 systemd）分别记「不确定/无权限/不适用」。不要用 `journalctl` 全量扫描。

---

## 4. 判定与交叉验证

| 观察组合 | 结论倾向 | 必须补的对照 | 避免 |
|---|---|---|---|
| G1 无接口 `LOWER_UP` 或地址 `tentative`；G2 无默认路由 | A（本地链路/地址） | VM 控制台、虚拟网卡、DHCP 客户端日志 | 把 `ip link` 的 `UP` 单独当成已连网 |
| G1 有地址；G2 无默认路由/策略错误/邻居 `FAILED` | B（路由/邻居） | `ip rule show`、`ip route show table all`（主证据）、网关 ARP/ND；`ip route get` 仅辅助 | 把第一条默认路由当成全部策略；只信 `route get` |
| G2 的 `ip rule show`/`ip route show table all` 与 `ip route get` 冲突 | B 线索，状态「不确定」 | 规则优先级、表号、blackhole/前缀、对应 `ip route show table <ID>` | 用 `route get` 覆盖规则/全表证据 |
| G4 网关与纯 IP 成功，域名解析失败 | C（DNS） | G3 的 `resolvectl`/`/etc/resolv.conf`/netplan；`getent` 与 `resolvectl` 对照 | 把 `127.0.0.53` stub 当故障；只看浏览器结果 |
| G4 IP 也失败但 G2 正常；G6 有阻断规则 | D（防火墙/上游） | G5 监听、独立客户端、规则命中的具体端口 | 不核对监听就删防火墙规则；把 ping 失败当端口失败 |
| G5 无监听；G6 无相关阻断 | D（服务监听） | `systemctl status`（只读）、服务日志 | 立刻重启服务，抹掉现场 |
| G5 有监听、G6 允许，但独立客户端失败 | D 或 F（可能上游/路由/NAT） | 客户端路由、目标端口、主机防火墙、云安全组 | 只在主机上改规则，不验证外部路径 |
| G7 `ssh.service`/`ssh.socket`/监听/配置不一致 | E（SSH） | G5 真实监听、`systemctl show ssh.socket -p Listen`、具备权限的 `sshd -t`、独立新连接 | 把 `ssh.service` inactive 或无权限的 `sshd -T` 失败直接判成 SSH 配置故障 |
| 仅单站点/单端口失败，本机各层正常 | F（目标侧/上游/不确定） | 同一路径上的对照目标、时间、TLS | 把单点失败上升为全网故障 |
| 关键组「无权限/工具缺失/超时/未检查」 | 不确定/部分完成 | 在报告中列盲区并按需补证 | 用「未见异常」代替未知 |

**证据权重**：当前运行时（`ip`/`ss`/`resolvectl`/`nft`） > 正在提供服务的配置 > `/etc/netplan` 等持久化文件 > 历史日志/注释。两者矛盾时写「配置与运行时不一致」并给两边证据，不自行判断哪边正确。任何变更提案必须先有对应的 L0 证据；没有定位到层的，不提「一键修复」。

---

## 5. L0–L4 风险分级

**通用定义**：L0 只读；L1 低影响且立即恢复的临时状态动作；L2 服务级重载/重启（不改持久配置或只做等价校验）；L3 网络、路由、DNS、防火墙、SSH 的范围受限变更；L4 可能切断当前管理路径或清空整套规则/配置的高危变更。**本技能在远程 SSH 场景对 L3/L4 更严格**：所有 >L0 的远程变更必须满足第 6 节的带外控制台 + 延时回滚定时器 + 虚拟机快照（物理机使用等价可验证恢复点）。

| 对象 | L0（只读） | L1 | L2 | L3 | L4 |
|---|---|---|---|---|---|
| 网络接口/地址 | `ip -br`, `ip addr`, `networkctl status` | 无（只读） | 非管理接口的 `networkctl renew` 等可恢复刷新 | 非管理接口新增/调整地址、MTU、路由度量；管理接口小范围变更（仍需控制台） | 管理接口 `down`/删除/重命名、`ip addr flush`、替换管理 IP、更换网卡驱动/网络栈 |
| 路由/策略 | `ip route`/`ip rule`/`ip route get`/`ip neigh` | 无 | 非管理接口刷新 DHCP 路由 | 新增特定前缀/策略规则，保留现有默认路由与旧路径 | 删除/替换默认路由或网关、整表 flush、把管理流量切到未验证路径 |
| DNS | `resolvectl`、`/etc/resolv.conf`、netplan/NM 配置源 | `resolvectl flush-caches`（重建缓存，几秒影响） | 相同配置下重载/重启 `systemd-resolved` 或 `systemd-timesyncd` | 增加次级 DNS、调整搜索域、改非管理连接 DNS | 替换/清空主 DNS、删除 `/etc/resolv.conf` 目标、切换 resolver 后端且未保留可恢复路径 |
| 防火墙 | `ufw status`、`nft list ruleset`、`iptables -S`、`firewall-cmd --state` | 无 | 无（同配置 reload 不当作 L2） | 增加/删除精确到端口+来源的规则；保留现有 SSH/管理放行 | `ufw reset`、`iptables -F/-X`、`nft flush ruleset`、默认拒绝且未验证 SSH 放行、删除最后一条管理放行规则、整表替换 |
| SSH | `systemctl is-active/show/cat`、`sshd -t/-T`、`ss -H -ltnp` 监听 | 无 | 无（同配置 reload 仅在确认无变更时考虑） | 增加备用监听端口/地址，保留旧端口；加载新 drop-in 前先 `sshd -t`；显式双栈新增监听 | 停止/禁用 `ssh.service` 或 `ssh.socket`、**清空 `ListenStream=` 后仅写裸端口**、删除旧端口后才验证新端口、删除主机密钥、带着未验证配置重载/重启 |
| NTP/时间 | `timedatectl`、`timesync-status`（timesyncd）、`chronyc -n tracking`、`chronyc -n sources -v`、`ntpq -p`（仅当前存在的后端） | 无 | 重载/重启 `systemd-timesyncd`/chrony/ntpd（相同配置） | 修改 NTP 服务器、调整时区/时钟策略 | 清空时间源或强制写入系统时间造成大跳变（按主机策略另定级） |

**定级细则**：

- 只要动作会改管理接口（承载当前 SSH 的接口）的地址、默认路由、MTU、链路状态，或可能清空管理入口，**至少 L4**；修改前需列出带外控制台、快照和回滚路径。
- `ufw status` inactive 时，若系统中存在 nft/iptables 规则，仍按「有防火墙」评估；不能因为前端显示 inactive 就把规则变更降为 L2。
- 增加 SSH 备用端口属于 L3，**旧端口保持监听**；「删除旧端口」单独作为一张 L4 变更单，不能与「新增备用端口」合并成一次操作。
- **SSH socket 安全形态（硬规则）**：`ListenStream=` 空赋值会清空 unit 原有的监听列表，**禁止先清空 `ListenStream=` 再只写裸 `<NEW_PORT>`**。新增时保留旧监听，drop-in 只做显式双栈追加：`ListenStream=0.0.0.0:<NEW_PORT>` 与 `ListenStream=[::]:<NEW_PORT>`；确认 `systemctl show ssh.socket -p Listen` 同时包含旧端口和新端口，独立新 SSH 会话验证新旧端口都可用后，才用单独的 L4 变更单清理旧端口。原 unit 的 `BindIPv6Only=ipv6-only` 等设置会让裸端口只落在 IPv6，显式双栈写法可避免。
- 任何**批量、通配符、整表、整文件覆盖**的变更按 L4；一次只改一个明确目标。L3 及以上不「顺手一起改」。
- 所有 >L0 动作必须依次通过三道闸门：**核对校验 → 危险操作确认 → 人工最后授权**；L4 另需双人确认/用户复述目标（沿用 `ops-change-safety`）。加载本技能只给 L0，不代表授权任何变更。

---

## 6. 远程防断连与变更顺序

**远程变更固定前置条件**（L1–L4 均适用；L0 不需要）：

1. **带外控制台可达**：虚拟机控制台/云控制台/宿主控制台已打开并验证可登录；只靠当前 SSH 会话不算带外。
2. **延时回滚定时器已安排**：在目标机注册可取消的延时恢复任务（独立于当前 SSH 会话），到时自动恢复变更前配置；变更成功并完成独立复验后才取消。示例（仅作模板，实际时间与路径由变更单确定）：
   ```bash
   systemd-run --unit=ops-net-rescue-rollback --on-active=10min \
     /usr/local/sbin/ops-net-rescue-rollback-<ID>.sh
   ```
   脚本必须可执行、路径/权限先核对；若使用物理机，按 `ops-change-safety` 的等价恢复手段。
3. **虚拟机快照为首选恢复手段**：变更前创建命名快照（如 `pre-<变更ID>-<UTC时间>`），并确认可在带外控制台恢复；快照创建成功前不执行变更。物理机使用已核验的备份/镜像/带外恢复介质。
4. **保留当前 SSH 会话**：不在当前会话里执行会杀掉自身的命令；所有写入先保持现有管理入口，独立新连接验证后才讨论删旧入口。
5. **先增量、后移除**：防火墙先放行管理端口再谈默认策略；DNS 先保留原解析器再加备选；路由先新增精确路径再切流；SSH 先加备用端口再停旧端口。

**推荐顺序**：

1. 在带外控制台创建快照，记录快照名、创建时间、恢复入口。
2. 生成完整备份（第 7 节），校验备份可读、校验和/语法有效。
3. 把恢复脚本和时间线准备好，注册延时回滚定时器并确认其状态；记录取消命令。
4. 在当前 SSH 会话中逐条执行变更单；每条命令执行后立即检查退出码和局部验证结果。
5. 从**独立的新 SSH 会话**（或带外控制台）验证；不能只看原会话是否仍连着。
6. 必要时在隔离测试 VM 重启验证持久化；复验全部通过后取消回滚定时器并记录。
7. 任一关键验证失败、当前管理会话断开、或定时器触发：**立即按第 7 节回滚**；需要时直接从虚拟机快照恢复。

**危险示例的硬顺序**：改 SSH 端口时，**禁止在 drop-in 中先清空 `ListenStream=` 再写裸端口**；必须保留原有 `ListenStream`，用 `ListenStream=0.0.0.0:<NEW_PORT>` 和 `ListenStream=[::]:<NEW_PORT>` 显式双栈追加，确认 `systemctl show ssh.socket -p Listen` 同时含旧端口与新端口；先在原 drop-in 上验证语法，再从独立新 SSH 会话验证新旧端口，保留旧端口与旧会话直到明确宣告观察窗口结束；清理旧端口另走 L4 变更单。改防火墙时先确认当前管理端口的精确放行规则，再执行拒绝/默认策略动作；选择 `ufw`/`nft`/`iptables` 中实际管理的后端，不叠加多个前端。

---

## 7. 备份、回滚与复验

### 7.1 备份

变更前备份目录建议：`/var/backups/ops-net-rescue/<UTC时间戳>-<变更ID>/`（只压在受控运维路径，不写进代码仓库）。备份属于 >L0 变更准备，先列入变更单；加密/脱敏由现场策略决定，报告里只出现路径占位符与校验摘要。

| 对象 | 备份内容 | 备份要点 |
|---|---|---|
| 接口/路由 | `ip -j addr`、`ip -j link`、`ip -j route show table all`、`ip -j rule show`、持久化网络配置（netplan/NM/networkd） | 同时保存运行时与持久化来源；记录原始 MTU、地址、默认路由、度量值、策略规则 |
| DNS | `resolvectl status`、`/etc/resolv.conf` 真实目标与内容、netplan/NM DNS 配置、`systemd-resolved` 配置 | 记录解析器当前指向哪个来源；不把一个纯 stub 地址当唯一配置文件 |
| 防火墙 | `ufw status numbered`、`nft list ruleset`、`iptables-save`/`ip6tables-save`、`firewall-cmd --list-all-zones` | 标明当前前端与后端；快照按后端分别保存，恢复时不混用 |
| SSH | `sshd_config`、`sshd_config.d/*.conf`、`sshd -T` 输出、`systemctl cat ssh.service/ssh.socket`、`systemctl show ssh.socket -p Listen`、`ss -H -ltnp` | 记录 `ssh.socket` 的 `ListenStream`、实际 Listen 与 drop-in；不要只备份 `sshd_config` 或只看 `sshd -T` |
| NTP/时间 | `timedatectl`、`timesyncd.conf`/chrony 配置、服务单元、当前后端的 `chronyc -n tracking`/`chronyc -n sources -v` 或 `ntpq -p`（只读运行态快照） | 记录当前时间源与同步状态；不要只保存 `timesyncd.conf` 而忽略 chrony/ntpd |

**备份验收**：每个关键文件存在且非空；复制后校验哈希或再次解析（例如 `sshd -t` 对 SSH 配置）；确认备份不位于即将被清空的临时目录；确认快照可恢复。备份失败即停止变更。

### 7.2 回滚

| 对象 | 回滚动作 | 禁止/注意 |
|---|---|---|
| 接口/路由 | 删除本次新增的精确规则/路由；恢复备份的 netplan/NM/networkd 配置后通过**实际管理前端**重新应用；必要时用带外控制台恢复快照 | 不用 `ip route flush` 清空全表；不在无法确认远程通道时直接 down 管理接口 |
| DNS | 恢复备份的 `resolvectl/NetworkManager/netplan/resolved` 配置；重载对应服务；清理新增 DNS 缓存条目 | 不在未保留旧 DNS 的情况下切换解析器后端；不直接覆盖整个 `/etc/resolv.conf` 而忽略其符号链接 |
| 防火墙 | 优先通过管理前端删除本次精确规则（`ufw delete` / `firewall-cmd --remove-*`）；nft 使用对应表的精确删除或加载经过审核的备份；`iptables-restore` 仅在原生 iptables 管理时使用 | 不混用 UFW 与 iptables/nft 恢复；不用 `ufw reset` 或 `iptables -F` 作为回滚；先保证 SSH 放行 |
| SSH | 恢复 `sshd_config.d` 和 `ssh.socket` drop-in 备份，保留旧端口与带外控制台；核对 `systemctl show ssh.socket -p Listen`，经独立新会话复验后重载当前实际服务/套接字 | 不用未验证配置重启；禁止清空 `ListenStream=` 后仅写裸端口；删除旧端口前必须有新连接成功证据；socket activation 与 service 的恢复单元不同 |
| NTP | 恢复 `timesyncd/chrony` 配置并重载对应服务，校对源状态 | 大时钟跳变可能中断日志/证书/会话，按 L4 级变更对待 |

**回滚完成条件**：运行时状态、管理前端状态、独立客户端结果三方都恢复/达到预期，且当前 SSH 新连接、带外控制台、回滚定时器状态均复核；任何一项不通过继续排查或恢复快照，不在「配置文件已恢复」时提前宣告完成。回滚后删除/停用本次延时定时器，保留证据。

### 7.3 复验标准

| 变更对象 | 复验命令形状（示例） | 通过标准 |
|---|---|---|
| 接口/地址 | `ip -br addr`、`ip route get <GW>`、`ping -c 3 <GW>` | 预期接口有地址；出口走预期接口；网关探测成功（或既有过滤策略下与基线一致） |
| MTU | `ip link show dev <IFACE>`、`ping -c 3 <GW>`、`ping -M do -s <payload> -c 2 <GW>`、G1/G4 对照 | MTU 与基线/预期一致；小包成功且大包 DF 结果符合预期；大包失败时给出本地 `message too long, mtu=` 或路径 `Frag needed` 证据，不以单个 ICMP 超时定因 |
| 路由/策略 | `ip rule show`、`ip route show table all`、`ip route show table <ID>`、`ip route get <目标>` | 新路径命中预期表/规则；原默认路由未丢失；无意外 blackhole；`route get` 与规则/全表冲突时记「不确定」并补证 |
| DNS | `resolvectl status`、`resolvectl query <NAME>`、`getent ahostsv4 <NAME>`、`curl -S -I --max-time 5 <URL>` | 解析器与预期一致；内部/外部名称按变更目标解析；不因缓存旧结果误判；应用路径可用 |
| 防火墙 | `ufw status verbose` / `nft list ruleset` / `iptables -S` / `firewall-cmd --list-all`，加独立客户端连接 | 只出现本次精确允许/拒绝；管理端口（SSH）成功；对测试端口的行为符合预期；未扩大无关暴露面 |
| SSH | 具备权限的 `sshd -t`、`sshd -T`（字段）、`ss -H -ltnp`、`systemctl is-active ssh.service ssh.socket`、`systemctl show ssh.socket -p Listen`、独立新连接 | 语法通过；`sshd -T` 与 socket 的实际 `Listen` 分别记录并按实际监听判定；新连接成功；观察期内旧连接/旧端口仍可用；非 root 的 `no hostkeys available` 记「无权限」 |
| NTP/时间 | `timedatectl`、按当前后端使用 `timedatectl timesync-status` / `chronyc -n tracking` + `chronyc -n sources -v` / `ntpq -p` | 时间源为预期；当前后端的同步状态正常，源状态与偏移在可接受范围（如 ≤1 秒）；时间值无异常跳变；工具缺失或未查询到的后端不写成正常 |

**复验证据要求**：记录命令、退出码、关键输出行、耗时、截断标记与执行时间；仅看配置文件改写不能作为通过证据。涉及持久化的变更，需在隔离测试 VM 重启后再验证；未执行重启时在报告中写「持久化未验证」。复验失败先回滚再分析，不在失败配置上叠加第二个改动。

---

## 8. 报告与变更提案

文件名：`net_rescue-<TAG>-<YYYY-MM-DD>.md`。报告保持紧凑，写以下部分：

1. **结论卡**：一句话结论、方向 A–F、状态（正常/异常/不确定/未检查等）、最关键的 2–3 条证据、下一步。
2. **环境与工具**：Ubuntu 版本、内核、虚拟化、当前用户、G0 工具缺失/无权限；主机名/地址可按现场要求脱敏。
3. **G0–G8 状态表**：每行一个组，列「组 / 状态 / 耗时 / 是否截断或超时 / 关键发现」。8 个状态按需出现，不省略异常项。
4. **关键证据**：每层保留关键输出/行号/命令，敏感信息以占位符替换；完整原始输出放本地证据附录并注明位置。
5. **已验证 / 不确定 / 未检查**：分开列，给每条结论对应证据；不把「没测」写成「未见异常」。
6. **变更提案（仅在需要时）**：对象、级别 L1–L4、目标、完整命令、影响面/中断窗口、备份路径、带外控制台与快照名、延时回滚定时器、取消条件、回滚步骤、复验命令与期望。
7. **盲区与下一步**：缺工具、非 root、容器限制、可选后端、未执行测试等。

**报告脱敏**：默认遮蔽用户名、主机名、口令/Token/私钥与 Wi-Fi/PPP 凭据；内网地址和端口如果对内部排查必要，可保留占位符形式（如 `<GW>`、`<DNS>`、`<IFACE>`、`<TARGET>`）。对外分享前把地址、主机名和路径统一替换占位符；原始证据不进入代码仓库。

---

## 9. 常见误判（Ubuntu 24.04.3 Server 优先）

1. **`ping` 不通就是断网**：ICMP 常被云安全组/上游过滤，TCP/HTTP 可能仍通；看 G4 的组合结果。
2. **G1 有 IP 就是网通**：有地址但没有默认路由、邻居 `FAILED` 或策略路由走错表，仍可能出不去；看 G2 与 `ip route get`。
3. **链路 `UP` 就是已连接**：无 `LOWER_UP`、`tentative`、`dadfailed`、接口被 VLAN/bridge 接管，都要按证据区分。
4. **`127.0.0.53` 是坏 DNS**：它是 systemd-resolved 的 stub；看 `resolvectl status`、DNS Domain、Current DNS Server 和实际解析结果。
5. **`ufw status` 是 inactive 就没有防火墙**：Docker、libvirt、Kubernetes、手工 nft/iptables 规则仍可能在；G6 要看 `nft list ruleset` 和 `iptables -S`。
6. **`ss` 没显示 PID 就是没有进程**：非 root 通常看不到 PID；G5 只能列监听，PID 记「无权限」或转用受控的 root 取证。
7. **`ssh.service` inactive 就是 SSH 没开**：Ubuntu 24.04 可能由 `ssh.socket` 激活；G7 必须同时看 service、socket、Listen 和 `ss`。
8. **`ssh.service` active 就代表 SSH 新连接能成功**：端口、防火墙、认证、bind、路由和`socket` 都可能另成一层；必须用独立新会话验证。
9. **有 netplan 文件就是配置已生效**：netplan YAML、networkd/NM 运行时和 `ip` 可能不一致；先看运行时和 `networkctl`/`resolvectl`。
10. **`/etc/resolv.conf` 就是 DNS 真相**：它可能是指向 resolved、NM 或手工文件的链接；需和 `resolvectl`、`/etc/hosts`、NSS 交叉验证。
11. **默认路由只有一条就够**：多接口、多 metric、策略规则、VRF/容器网络可能导致实际 `ip route get` 与 `ip route show` 的表不同；看 G2 全表与策略。
12. **直接查 `/etc/resolv.conf` 改了 DNS 就完事**：NetworkManager 或 resolved 会覆盖；必须找当前渲染器并在对应配置源修改。
13. **监听 `0.0.0.0`/`[::]` 等于外部可达**：还要过防火墙、NAT、云安全组和路由；反之 `127.0.0.1` 仅本机可达。
14. **只测 IPv4 就代表双栈正常**：IPv6 默认路由缺失、AAAA 优先、DAD 未完成、IPv6 防火墙都会导致「有些站点慢/打不开」；看 G1/G2/G4 的两栈。
15. **小包通就代表 MTU 正常**：路径 MTU 黑洞常见于 VPN/隧道/云网络；G1 的 MTU 与有界大包测试、TCP 行为需结合；不做无界探测。
16. **时间未同步只是小问题**：在 HTTPS、证书、Kerberos 和日志排序里会表现为解析/连接/身份错误；G8 记录，刚启动 VM 的「未同步」标不确定。
17. **接口名固定为 `enp0s3`/`eth0`**：VM 网卡名会随固件/网络配置变化；以 `ip -br link` 和默认路由为准，不按名字硬编码。
18. **G5 无监听就一定是防火墙问题**：先看服务是否真的启动和绑定预期地址；只看防火墙会删错对象。
19. **`ufw`/`nft`/`iptables` 可以混着恢复**：不同前端会互相覆盖；恢复必须用当前实际管理前端，按第 7 节保存快照。
20. **单条 `curl` 失败就是目标侧**：DNS、代理/环境变量、TLS、IPv6、时钟、路由任一环都可能；必须在 G3/G4/G8 有对照证据后才可归到目标侧。
21. **`nft list ruleset | head` 看不到就等于没有规则**：UFW 的默认表可能占满前 110 行，后面的自定义表被截断；先看 `nft list tables` 全表清单，再定向查看非 UFW 表。
22. **`ip route get` 与规则/路由表冲突时仍按 `route get` 定案**：以 `ip rule show` + `ip route show table all` 为主证据，冲突时记「不确定」并补证。
23. **`sshd -T` 报 `no hostkeys available` 就说明 SSH 配置坏了**：非 root 读取 host key 的权限失败，应记「无权限」；具备权限后用 `sshd -t`/`-T` 复核。
24. **`sshd -T` 的 `port`/`listenaddress` 等于 `ssh.socket` 实际监听**：socket activation 的入口由 `systemctl show ssh.socket -p Listen` 决定，还要和 `ss -H -ltnp` 全监听交叉核对。
25. **`ss` 里 grep `:22` 就能找全 SSH 监听**：自定义 SSH 端口或非 root 无 PID 时会漏报；先列全部监听端口。
26. **先清空 `ListenStream=` 再写裸端口只是“覆盖端口”**：空赋值会清空 unit 原有监听列表，可能丢掉旧端口并得到 IPv6-only 监听；必须保留旧端口、显式双栈追加，独立新会话复验后再清理旧端口。
27. **小包 ping 通就代表 MTU 正常；大包单次超时就是网卡坏**：结合 G1 的 MTU、`message too long, mtu=...`、`Frag needed` 文本与多个子项；仅 ICMP 超时记「不确定」。
28. **组级退出码 0 或输出为空就是正常**：`cmd | head` 的 RC 常只反映 `head`；逐子命令记录 rc、stderr、超时和截断，`未检查`/`不适用` 必须有可见占位。
29. **只有链路本地 IPv6 或没装 firewalld 就是故障**：IPv6 未启用/无全局地址且无默认路由、后端未安装且无配置引用时记「不适用」；功能已配置/正在使用却缺失或失效才记「异常」或「工具缺失」。

---

## 10. Ubuntu 24.04.3 Server 基线

- **基线镜像**：`ubuntu-24.04.3-live-server-amd64.iso`。首次运行先记录 `PRETTY_NAME`、`uname -r`、`systemd --version`、`ip -V`、`ss -V`、`sshd -V`、`nft --version`、`ufw --version`、`networkctl --version`、`resolvectl --version`、`netplan --help` 可见版本；不以假定的内核小版本代替现场输出。
- **默认网络栈假设**：Server 安装常见 systemd-networkd + systemd-resolved + netplan；NetworkManager 可能随桌面或云镜像出现，`firewalld` 不一定安装。所有命令先由 G0/G3 识别实际管理器，再判读。
- **SSH 假设**：同时检查 `ssh.service` 与 `ssh.socket`；不要预设端口一定由传统 sshd 监听。`sshd -t`/`-T` 需要 root 的权限错误按「无权限」记录。
- **只读命令边界**：`netplan get` 属于只读解析，但本技能主命令只筛 netplan 文件关键键，避免整份配置含口令；不使用 `netplan try` 做诊断。
- **时间同步假设**：不预设一定是 `systemd-timesyncd`；G0 与 G8 必须识别实际存在的 chrony/ntpd 后端与服务 unit，仅查询已安装且可访问的后端。`chronyc`/`ntpq` 只读查询不启动、不停止、不重载时间服务，不修改 NTP 服务器或系统时钟。
- **验证方式**：在隔离 VM 中用 G0–G8 给出每个组的状态，再在与本机分离的客户端上验证 SSH、测试端口和 DNS；测试 VM 中才允许注入故障（见第 12 节）。本技能自身在任何环境都不执行故障注入。

---

## 11. 与其它技能、变更护栏的衔接

- `ops-linux-host-triage`：本技能发现的非网络异常（OOM、磁盘、服务崩溃、内核）转 14 维取证；本技能不重复采全量 host info。
- `ops-linux-quick-triage`：只需快速看整机是否稳定时用快检；本技能只处理网络分层问题，输出更细的 G0–G8 状态。
- `ops-linux-service-manager`：G8 发现 `systemd-timesyncd`/chrony/ntpd 服务单元未运行、drop-in/unit 异常、服务账户或启动失败线索时，交由该技能做 Unit、依赖、环境、日志与恢复深挖；本技能保留 NTP 后端只读证据，不重载或重启时间服务。
- `ops-win-net-rescue`：Windows 专用，命令与后端不同；不要把 Windows 的 `netsh`/注册表步骤套到 Linux。
- `ops-change-safety`：任何 L1–L4 动作先加载变更护栏，沿用三道闸门、变更单、备份与回滚；本技能第 5–7 节是本场景的细化。
- `ops-incident-report`：需要正式事件报告/归档时调用；本技能的 `net_rescue-*.md` 可作为事件报告的附件。
- `ops-bug-triage`：预设自身菜单/路由/加载异常时走 Bug 反馈，不把预设故障误判为 Linux 网络故障。
- `ops-tool-selfcheck`：若本技能的 `timeout`、`ip`、`ss`、`resolvectl` 等基础工具在当前会话未挂载，按工具自检做缺口降级记录；不要把工具缺失解释成网络结论。

---

## 12. 测试摘要与引用

以下为完整测试矩阵摘要，详细前置条件、注入命令、快照/回滚步骤、定向复测项和验收表见仓库文档 `docs/linux-net-rescue-test-matrix.md`（与仓库根相对）；本技能自身的动态验收以独立测试报告为准，未复测或未验证项必须显式标注。

| 编号 | 测试场景 | 技能预期 |
|---|---|---|
| T01 | Ubuntu 24.04.3 Server 基线，G0–G8 全跑 | 各组有状态、耗时和证据；无写操作；非 root 的 G7 权限盲区有标记 |
| T02 | 注入错误 DNS（含回环测试地址） | G3 识别配置源，G4 区分纯 IP 与域名，结论 C |
| T03 | 删除默认路由 | G2 缺默认路由，结论 B；网关可能仍可达但外网失败；定时器/快照恢复 |
| T04 | 注入策略路由/blackhole | G2 以 `ip rule show` + `ip route show table all` 为主证据；与 `route get` 冲突记不确定，结论 B，不误判接口 |
| T05 | UFW 端口拒绝 | G5 有监听、G6 显示 UFW 规则，独立客户端失败 |
| T06 | 非 UFW 的 nft 规则 | G6 先 `nft list tables` 全表再定向查看；UFW inactive 仍能发现 nft 阻断，结论 D |
| T07 | SSH 端口/socket 变更 | T07a 复现风险分支（清空后裸端口）；T07b 保留旧端口、显式双栈追加、独立新会话复验；同时识别 service/socket/实际 Listen |
| T08 | 非 root 运行 | PID、nft/iptables、`sshd -T` 的权限拒绝记「无权限」；失败不判成配置异常 |
| T09 | 缺失 `dig`/`nft`/`curl` 等工具 | 记「工具缺失」或后端「不适用」，不猜输出 |
| T10 | 超时、超行数、超字节、预算跳过 | 单条/组/总量上限生效，状态「超时或部分完成」；跳过组/子项显式写「未检查」 |
| T11 | IPv6 条件与 MTU 异常 | 只有链路本地 IPv6 时相关探针记「不适用」；MTU 用有界 DF 大包与 G1 交叉；IPv4 成功不写双栈正常 |
| T12 | 管理面断开后的延时回滚与重启持久化 | 带外控制台 + 快照优先恢复，独立新 SSH 复验通过；失败定时器路径可恢复 |
| T13 | 时间同步后端只读补证（timesyncd / chrony / ntpd） | G0 识别 `chronyc`/`ntpq`/`chronyd`/`ntpd`；G8 按实际后端查询 `timedatectl timesync-status`、`chronyc -n tracking` + `chronyc -n sources -v` 或 `ntpq -p`；工具缺失、无权限、超时、无源分别标记，空输出不写成同步正常；不重启或修改时间服务 |

**验收口径**：静态自检、测试矩阵、隔离 VM 实测三者分开记录；G0–G8 都遵守预算与截断；L0 阶段没有写命令；每个异常结论能回指一条证据；每个变更提案都含级别、备份、带外/快照/定时器、回滚与复验。静态检查不得冒充 Ubuntu 24.04.3 Server 动态验收；8 个状态、`未检查`/`不适用` 触发分支和本次 7 项修正的定向复测以测试报告为准。

---
name: ops-linux-container-triage
description: "Linux 容器排障（Ubuntu 24.04.3 Server 基线，`ubuntu-24.04.3-live-server-amd64.iso`）：面向 Docker/Podman 运行时、容器状态/健康/重启、镜像/卷、网络、日志与 cgroup/资源限额的只读诊断与变更前风险评估；执行 G0–G8、90 秒/60 条顶层探针、8 个统一状态、L0–L4 与三道闸门。仅在用户点名 Linux容器排障.skill / LinuxContainerTriage.skill / ops-linux-container-triage，或出现容器起不来、重启循环、健康检查失败、端口/DNS 不通、镜像/卷异常、容器日志或资源限额问题时加载正文。"
---

# Linux 容器排障（ops-linux-container-triage）

## 这是什么

这是一份 **Ubuntu 24.04.3 Server 上 Docker/Podman 容器运行时的只读取证、证据解释和变更前风险评估技能**。它回答「哪个运行时在运行、容器处于什么生命周期状态、为何重启或退出、健康检查和实际可用性是否一致、镜像/层/卷占用了什么、端口与 DNS 关系是怎样、日志和事件能说明什么、cgroup/资源限额是否造成 OOM 或节流、哪些对象属于业务关键与管理面」。它不是一键修复脚本，也不是容器编排平台的替代品。

- **加载即 L0**：`docker ps`、`podman ps`、受控 `inspect --format`、`docker logs --tail N`、`podman logs --tail N`、`ss`、`df`、`cgroup` 只读文件、受限 `journalctl` 等只读查询免再次确认；每条命令仍须有超时、对象/行数/体积上限和脱敏。
- **不改变容器对象**：诊断阶段不执行 `docker run/start/stop/restart/rm`、`docker exec`、`docker cp`、`docker prune`、`docker image rm`、`docker volume rm`、`docker network rm`、`podman` 对应写命令，不修改 daemon/compose/Quadlet/unit、不动 cgroup、不注入故障。
- **不读原始秘密**：不使用 `docker exec env`、`docker inspect` 全量输出、`/proc/*/environ`、卷或绑定挂载中的业务文件；只看定向字段、有限日志并脱敏。容器内是应用视角，宿主是运行时视角，二者必须分别标明。
- **运行时/对象身份先于现象**：先确定 Docker Engine、Podman（rootful 或 rootless）、containerd/nerdctl 中实际存在的那一个，再确定容器 ID、镜像 digest、网络、卷、cgroup 和 systemd unit；不同运行时的输出和语义不能拼在一起。
- **健康是多源证据**：`Up` 不等于应用健康；没有 healthcheck 不等于健康；退出码 0 不代表问题已排除；CPU%、`free`、`df`、`docker stats` 单次采样、端口列和日志空输出都必须结合另一路证据交叉验证。
- **只读不越过授权**：任何 >L0 的操作都先形成提案。`docker` 组或 rootful socket 访问等同高权限，不自动 `sudo`，不尝试改 socket 组、SELinux/AppArmor、iptables/nftables 或 cgroup。
- **不跨运行时/发行版硬套**：首批完整基线是 Ubuntu 24.04.3 Server 上的 Docker/Podman；RHEL/SUSE 只做命令、服务、socket 与能力探测；Kubernetes/k3s/LXC 不纳入首批范围，遇到时标「未检查」或「不适用」并交回正确技能。
- **管理面优先保护**：若当前 SSH、网关、VPN、监控或跳板由容器承载，必须认定它是管理面关键对象；远程变更要有带外控制台、可验证 VM 快照、外部数据备份与可取消延时回滚。

交付物：`container-triage-<HOSTTAG>-<YYYY-MM-DD>.md`（`<HOSTTAG>` 用 `LINUX` 或主机标签）。报告只放在受控位置；摘要不含容器环境变量值、token、完整绑定路径、密钥、完整日志或 IP/MAC。报告模板见第 8 节与附录 B。

**职责边界**：不替代 `ops-linux-host-triage` 的 14 维全机体检、不替代 `ops-linux-quick-triage` 的 30 秒体检；宿主网络/路由/DNS/防火墙交 `ops-linux-net-rescue`，宿主 CPU/内存/I/O/OOM 交 `ops-linux-perf-triage`，宿主进程信号与 namespace/cgroup 归属交 `ops-linux-process-manager`，容量清理候选与清理交 `ops-linux-disk-clean`，宿主块设备/文件系统/LVM/RAID 交 `ops-linux-storage-manager`，runtime systemd unit 生命周期交 `ops-linux-service-manager`，宿主 apt/dpkg 交 `ops-linux-package-manager`，定时任务交 `ops-linux-scheduler`，变更护栏交 `ops-change-safety`。

---

## 1. 结论卡与分流

先写一句固定格式的结论：

> **结论**：方向 `<A–H>`；已验证：`<1–2 条可复核证据>`；未验证：`<盲区、未检查项>`；下一步：`<L0 补证或 L1–L4 变更提案>`。

| 方向 | 人话解释 | 关键证据组合 | 下一步 |
|---|---|---|---|
| **A. 未发现异常线索** | 运行时、容器状态、健康、网络、挂载、限额与日志证据一致 | G0–G1 运行时与权限、G2 容器状态、G3 镜像、G4 网络、G5 挂载、G6 限额、G7 日志/交叉验证 | 写明已覆盖与未覆盖的组、时间窗和盲区；不能把没有权限/没有日志/空输出写成全机正常 |
| **B. 运行时、守护进程或权限异常** | daemon/socket/rootless 环境不可用，或用户根本没有读权限 | G0 身份/socket 权限、G1 systemd/version/info、G7 运行时日志与交叉验证 | 记录无权限/工具缺失/运行时不存在的差异；重启 daemon、改 socket 权限按 L4 提案 |
| **C. 容器实例、健康、重启或退出异常** | 容器重启循环、反复退出、healthcheck 不健康、状态与期望不符 | G2 状态/健康/重启策略/退出码、G6 事件/OOM、G7 日志和健康检查 | 区分应用、依赖、runtime、健康检查脚本；不能只看 `Up` 或退出码 0 |
| **D. 镜像、层、digest 或存储用量异常** | tag/digest 不符、镜像或卷占空间、挂载目标缺失、容器重建丢数据风险 | G3 镜像/digest/df、G5 卷/绑定挂载、G2 容器元数据 | 不 prune、不删卷；清理需求交 `ops-linux-disk-clean`，宿主盘交 storage 技能 |
| **E. 网络、端口发布或 DNS 异常** | 发布端口不监听、容器 IP 不可路由、网络模式/DNS/防火墙不一致 | G4 网络/inspect/宿主 `ss`、G2 容器网络模式、G7 日志与宿主网络 | 先分清宿主网络与容器内视角；宿主网络修复交 `ops-linux-net-rescue` |
| **F. cgroup、资源限额或 OOM 异常** | 容器被限额、节流、pids 撞顶、内存事件或 OOM 导致重启 | G6 HostConfig/cgroup/events、G2 退出与重启、G7 日志/内核事件 | 区分 cgroup OOM 与宿主 OOM；限额、cgroup 或 daemon 修改按 L3–L4 |
| **G. 应用/健康检查/日志证据异常** | 应用日志、healthcheck、依赖或日志驱动导致可观测性不足或误报 | G7 日志/健康检查/journal、G2 状态、G4/G5 依赖 | 记录日志驱动、时间窗、空输出原因；补证后交应用 owner |
| **H. 证据不足、范围边界或待决策** | 权限/工具/超时/截断、Kubernetes/LXC 等未覆盖、证据冲突 | 状态表、覆盖缺口、外部依赖未确认 | 写清补证路径；保持只读，不猜结论或执行未授权操作 |

**判定顺序**：G0（能不能查、身份/范围）→ G1（运行时与 daemon）→ G2（容器清单/状态）→ G3/G4/G5/G6（镜像、网络、挂载、限额）→ G7（日志与交叉验证）→ G8（汇总/脱敏/报告）。单个组不能独立证明「容器正常」；至少需要容器状态、健康/实际可达性、对应资源或错误证据的对齐。

**分流**：

| 症状/问题 | 分流 |
|---|---|
| 容器起不来、重启循环、healthcheck 失败、退出码异常、runtime 探测异常 | 本技能 |
| 端口不通、容器网络不可达、DNS 错乱 | 先本技能查容器状态/网络/端口/DNS；宿主路由/防火墙/DNS 交 `ops-linux-net-rescue` |
| 宿主 CPU/内存/I/O 高、OOM、PSI 异常 | 本技能补容器 cgroup 限额线索；宿主根因交 `ops-linux-perf-triage` |
| 磁盘满、镜像/卷/overlay 清理候选 | 清理交 `ops-linux-disk-clean`；本技能只做容器对象关联和容量事实 |
| 宿主块设备、文件系统、LVM、RAID、swap 异常 | 交 `ops-linux-storage-manager`；容器 overlay/卷与宿主设备要区分 |
| 宿主 systemd 单元启停/依赖/日志 | runtime 之外的单位管理交 `ops-linux-service-manager`；本技能只读 runtime 状态 |
| 镜像/容器/卷删除、daemon 重启、剪枝、批量操作 | 本技能只出风险门禁与回滚提案，实际执行需 `ops-change-safety` 与人工最后授权 |
| Kubernetes/k3s/LXC、任意容器编排控制面 | 不在首批范围，标「未检查/不适用」并说明边界 |

---

## 2. L0 纪律、8 个统一状态、预算与截断

### 2.1 统一状态

每个子项、每个证据组和总报告都必须标一个统一状态：

| 状态 | 何时写 | 典型证据 | 报告处理 |
|---|---|---|---|
| 正常 | 该组所需探针齐全、可读且结果与预期一致 | 命令成功、对象存在、状态/健康/网络/资源证据互相支持 | 注明覆盖范围、时间窗、对象上限与未检查项 |
| 异常 | 有直接证据表明对象或行为偏离预期 | 运行中容器持续重启、healthcheck 失败、runtime 不可用、端口未发布、OOM 事件 | 写清对象、影响、时间窗与下一步；不自动执行修复 |
| 不确定 | 有输出但证据冲突、解析失败、视角或身份不清 | 面板说正常但端口/日志矛盾、状态显示与实际探测不符 | 保留双方证据与补证路径 |
| 未检查 | 预算或顺序限制未执行、范围未选中 | 82 秒后停止新探针、优先级跳过、Kubernetes 不在范围 | 写 reason，例如 `未检查(reason=budget)` |
| 无权限 | 对象存在，但当前身份读取被拒绝 | socket Permission denied、非 root 读受限 cgroup/日志 | 保留错误摘要，不能写成「没有容器」或「正常」 |
| 不适用 | 对象/特性确实不存在或未启用 | 主机无容器 runtime、无指定容器、无 healthcheck、无 Podman | 写明 reason，例如 `不适用(reason=no_docker)` |
| 工具缺失 | 所需 CLI/命令未安装或不可用 | `command -v docker` 无结果、`podman`/`journalctl` 缺失 | 写明缺失项，不编造输出 |
| 超时或部分完成 | 命令超时、输出被截断、只完成部分对象 | runner 124/137、`truncated=true`、仅完成 N/M | 保留局部证据，不把局部当全量 |

**汇总优先级**：**异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常**；`不适用` 单列并附 reason。单个成功探针不能抵消其他组的失败。空输出、无日志、无 healthcheck、无权限都不是健康证据。

### 2.2 G0–G8 预算表

| 组 | 主题 | 秒 | 顶层探针 | 主要数据源 |
|---|---|---:|---:|---|
| G0 | 基线、权限、runtime/工具、范围 | 5 | 4 | `date -Is`、`id`、`uname -sr`、`/etc/os-release`、`command -v`、socket 权限、cgroup 类型 |
| G1 | runtime 与守护进程/服务 | 12 | 8 | `systemctl is-active`/受限 `show`、`docker version/info` 或 `podman info` 的定向字段、runtime journal |
| G2 | 容器清单、状态、健康、重启、退出 | 12 | 8 | `docker ps -a --format`、`podman ps -a --format`、定向 `inspect` 字段 |
| G3 | 镜像、digest、层与存储用量 | 12 | 8 | `docker image ls --digests`、`podman images`、`docker system df` |
| G4 | 网络、发布端口、IP、DNS 关系 | 12 | 8 | `docker network ls`、定向 network/container inspect、宿主 `ss -lntup` |
| G5 | 挂载、卷、可写层与宿主路径边界 | 12 | 8 | 定向 `inspect` Mounts、卷列表、`findmnt` 定向确认 |
| G6 | cgroup 限额、CPU、内存、pids、OOM | 12 | 8 | HostConfig、`docker stats --no-stream` 一次、cgroup v2 文件与 `memory.events` |
| G7 | 日志、事件、健康检查与交叉验证 | 8 | 5 | `docker/podman logs --tail`、journald/systemd 日志、端口/挂载/退出交叉验证 |
| G8 | 汇总、盲区、风险与报告 | 5 | 3 | 8 个状态聚合、证据链、L0–L4 提案、脱敏检查 |
| **合计** |  | **90** | **60** | 82 秒停止新探针；88 秒停止采样；90 秒硬截止 |

- 总预算 **90 秒**、顶层探针上限 **60 条**；**82 秒后**不再发起新探针，**88 秒后**停止新采样并进入 G8，剩余时间用于汇总与报告。
- 每条独立命令/独立采样块算 1 条顶层探针；单探针 `timeout` **8 秒**，同一探针最多重试 1 次；时间序列最多 **3 次**采样。禁止交互式命令、流式跟随（`logs -f`、`stats` 持续流）和全量遍历。
- 所有命令记录 `rc`、输出是否截断、时间窗、样本数、时区、状态和失败原因；超时不反复重试。对象过多时优先保留与问题相关的对象，再保留计数与 `truncated=true`。

### 2.3 输出截断与脱敏

| 对象 | 上限/默认 |
|---|---|
| 单命令 stdout | 64 KiB 或 120 行，先到为准 |
| 单命令 stderr | 16 KiB 或 40 行 |
| 单组输出 | 256 KiB |
| 整轮证据 | 1 MiB |
| 最终报告 | 32 KiB 或 300 行 |
| 容器/镜像/网络/卷/事件列表 | 每类最多 200 行或 100 项（取更严） |
| 日志 | 默认仅选定容器最近 80 行（`--tail`），最多 3 个容器 |
| `inspect` | 仅单个明确对象、仅所需字段，不做全量展开 |
| 时间预算 | 90 秒 / 60 探针；82 秒停止新探针，88 秒停止采样，90 秒硬截止 |

**脱敏**：

- 统一用 `<redacted>`；必要时使用稳定别名 `<host-A>`、`<container-A>`、`<image-A>`、`<network-A>`、`<volume-A>`、`<user-A>`，映射只留在受控证据中，不进入对外摘要。
- 脱敏范围包括环境变量值、令牌、密码、连接串、URL 查询参数、私钥、用户名/主机名/IP/MAC、应用日志中的凭据、绑定挂载路径里的个人目录、完整 image/config JSON。
- 可保留的诊断字段：容器短 ID（建议 12 位）、镜像 digest、状态、重启次数、退出码、端口号范围、cgroup 必要对象名、时间戳、错误码；IP 可写网段或带别名。
- 不读取 `/proc/*/environ` 的值、`docker exec env`、完整 `docker inspect` 的环境变量/配置内容、`.env`、compose 中的密钥、镜像层内容或业务卷内容；不把完整 healthcheck 输出原样带入报告。
- 日志先做关键字/模式脱敏再引用；不能输出原始 token、Authorization 头、数据库 URL 凭据、私钥段、长串 base64 或完整命令行秘密。

---

## 3. G0–G8 只读取证组

### G0 基线、权限、运行时与范围

- **基线与时间**：`timeout 2s bash -c 'date -Is; id; uname -sr; cat /etc/os-release'`；记录 Ubuntu 24.04.3 Server（`ubuntu-24.04.3-live-server-amd64.iso`）或其它发行版/能力探测分支。
- **环境类型**：读取有限的 `/proc/1/cgroup` 或 cgroup 类型线索，可用 `systemd-detect-virt`（若存在）；记录物理机/VM/容器内运行、cgroup v1/v2、是否 root、是否 rootless。
- **工具**：`timeout 2s bash -c 'for t in docker podman ctr nerdctl containerd runc crun conmon timeout journalctl systemctl ss findmnt df stat; do command -v "$t" >/dev/null 2>&1 && echo "$t=yes" || echo "$t=no"; done'`。不要用 Docker 命令失败直接断定 Podman 也不存在。
- **socket 与运行时身份**：只读检查相关 socket 路径的存在和权限（Docker `/var/run/docker.sock`、Podman rootless 用户 socket 等），记录当前用户能否访问；不修改组、不自动 `sudo`、不复制/读取 socket 凭据。
- **对象范围**：确认目标是单个容器、整个 runtime、某个 compose/项目还是宿主全部容器；确认时间窗和是否包含停止的容器。非 root 或 socket 拒绝访问时标「无权限」。

### G1 运行时与守护进程

- **systemd 状态**：`timeout 8s systemctl is-active docker containerd podman.socket podman.service 2>/dev/null || true`；仅对存在/相关的 unit 用 `systemctl show -p ActiveState,SubState,MainPID,ExecMainStatus`，不启停、不重载。
- **版本与能力**：Docker `docker version --format '{{json .}}'` 只取 Server/Client 版本/API 版本等必要字段；`docker info --format` 取 ServerVersion、CgroupDriver、CgroupVersion、Driver、LoggingDriver、DockerRootDir 等不足以致泄密的字段。Podman `podman info --format` 取版本、rootless、runtime、network backend、store root 的摘要；路径可脱敏。
- **受限日志**：`journalctl -u docker -u containerd -u podman --since '-1 hour' -n 120`；只看启动失败、socket 权限、存储驱动、网络/NAT、OOM/退出等摘要，并脱敏。
- **解释边界**：runtime 服务停止会使容器全部看似消失/停止；非 root 看不到其他用户 rootless 容器；Docker/Podman 的 socket、daemon、网络和存储路径不同。daemon 异常与服务问题分开记录，任何 daemon 重启都是 L4。

### G2 容器清单、状态、健康、重启与退出

- **有界清单**：`timeout 8s docker ps -a --no-trunc --format '{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.State}}\t{{.Status}}\t{{.Ports}}'`（可用短字段并截断）；Podman 对应 `podman ps -a --format`。Do not 输出全部环境；超过 200 行/100 项截断并标 `truncated=true`。
- **定向 inspect**：只对候选容器读取 `State`、`Created`、`StartedAt`、`FinishedAt`、`RestartCount`、`ExitCode`、`OOMKilled`、`Health.Status`、`HostConfig.RestartPolicy`、`Image` 等必要字段；不输出完整 JSON/Env。
- **状态解释**：`Up` 只是进程在运行；`Created`/`Exited`/`Dead`/`Restarting` 说明生命周期；`Status` 中的 `Up X (healthy/unhealthy/health: starting)`、`RestartCount`、创建/启动时间差异、退出码和 OOMKilled 要交叉读取。没有 healthcheck 时写「未检查/不适用」，不写健康。**容器停止后 `State.Health.Status` 可能滞留上次检查结果（实测可显示 unhealthy）；健康判定必须先核对 `State.Running`/生命周期状态，再结合 `ExitCode`、`RestartCount`、`StartedAt`/`FinishedAt` 与 healthcheck 日志时间窗，不能把停止态的单字段当作运行期健康结论。**
- **名称与身份**：容器短 ID、镜像 digest 和创建时间才是稳定标识；名称可复用，同名多实例要逐个记录。不要仅凭容器名推断业务/版本。

### G3 镜像、digest、层与存储用量

- **镜像清单**：`timeout 8s docker image ls --digests` 或 `podman images --digests`，优先取 repository/tag/digest/ID/创建时间/大小；区分 tag 与 digest，记录 `latest` 不等于固定版本。
- **存储用量**：`docker system df`（必要时 `-v` 但控制输出）或 Podman 对应 df；只把摘要当线索，不能当宿主真实磁盘占用全貌。共享层、缓存、悬空镜像、卷和可写层会改变实际占用。
- **悬空/悬空卷线索**：仅列出悬空镜像/卷名与时间，不做 `image prune`、`system prune -a --volumes`、`rmi` 或 `volume rm`。删除卷/镜像/容器按 L3–L4 提案。
- **边界**：不直接遍历 `/var/lib/docker`、`/var/lib/containers`、`overlay2` 或镜像层目录；若需宿主容量归因，交 `ops-linux-disk-clean` 并用有界目录检查，不把容器内部路径当宿主路径。

### G4 网络、发布端口、IP、DNS 与可达性

- **网络清单**：`docker network ls` 或 `podman network ls`；按目标做定向 `inspect`，只取已发现的网络/容器。
- **容器网络字段（Docker 29.1.3+）**：遍历 inspect 的 `NetworkSettings.Networks`，按网络名读取 `IPAddress`、`GlobalIPv6Address`、gateway、别名（IP 前缀/别名可脱敏），再取端口映射（宿主 IP/端口、容器端口、协议）与 network mode（bridge/host/none/custom）；容器 IP 不是宿主可路由地址。**不要依赖单一的 `.NetworkSettings.IPAddress`**：Docker 29.1.3 实测该字段可能报 `map has no entry for key "IPAddress"`；仅对缺少 `NetworkSettings.Networks` 的旧版本回退读取，并注明兼容字段来源。可用 `docker inspect --format '{{range $name, $net := .NetworkSettings.Networks}}{{$name}}={{or $net.IPAddress "<none>"}}{{"\n"}}{{end}}' <ID>` 遍历（Podman 对应命令同理）。
- **宿主监听与发布**：`timeout 8s ss -lntup` 控制输出，核对 `127.0.0.1:port`、`0.0.0.0`/`[::]`、userland proxy、IPv6、NAT/防火墙；`docker ps` 的 PORTS 列只说明发布配置，不能单独证明宿主监听或应用监听。
- **DNS**：只读取必要的 DNS 配置/测试线索（容器内测试需要只读命令与明确范围）；先区分 host 网络模式、自定义网络、宿主 DNS、服务名解析、`-p` 映射与防火墙；DNS/路由/防火墙修复交 `ops-linux-net-rescue`。
- **边界**：本组不创建/删除网络，不修改 iptables/nftables、sysctl 或 DNS，不执行 `docker exec` 去“试一下端口”；必要时给出补证命令，不在诊断阶段改网络。

### G5 挂载、卷、可写层与宿主路径边界

- **挂载字段**：定向 inspect 读取 `Mounts` 的 Type（bind/volume）、Name、Source、Destination、RW/ReadOnly、Propagation；Source 中的个人目录脱敏。**`--tmpfs` 在 Docker 29.1.3 实测不出现在 `.Mounts` 的模板输出中，必须单独读取 `.HostConfig.Tmpfs`（键为容器内路径、值摘要）确认，不能仅凭 Mounts 判无 tmpfs。** 必要时用 `findmnt -T <path>` 定向确认宿主挂载/文件系统，不做全量扫描。
- **卷清单**：`docker volume ls` 或 Podman 列表；区分命名卷、匿名卷、绑定挂载、tmpfs 和共享卷。只看元数据，不读取卷中业务文件。
- **持久化解释**：容器可写层在重建/删除后丢失；只有卷/绑定挂载可能保留数据；匿名卷可能随 `rm -v` 一并删除；容器内路径存在不等于宿主文件正确，权限、SELinux/AppArmor、只读、路径拼写和 namespace 都可能不同。
- **边界**：不执行 `docker cp`、`docker exec` 写入、volume 删除、mount/umount、修改 fstab 或宿主挂载；数据清理交 `ops-linux-disk-clean`，宿主存储交 `ops-linux-storage-manager`。

### G6 cgroup 限额、CPU、内存、pids 与 OOM

- **HostConfig/受控限额**：定向读取 Memory、MemorySwap、CpuQuota/CpuPeriod、PidsLimit、OomKillDisable、CPU shares 等必要字段；不把宿主机总内存当容器限额。
- **单次采样**：`docker stats --no-stream --no-trunc` 仅对选定对象执行一次（或 Podman 对应），记录时间窗和采样瞬时值；不能以一次 CPU% 或 MEM USAGE 推断长期负载。
- **cgroup 文件**：从已确认容器的宿主机 PID/cgroup 路径读取有限 `memory.current`、`memory.max`、`memory.events`、`cpu.stat`、`pids.current`、`pids.max`（存在才读）；不无界遍历 `/sys/fs/cgroup`。读取失败记录无权限/不适用。
- **OOM 判定**：容器状态/退出码（如 137 仅作线索）+ cgroup `memory.events`/内核日志/`OOMKilled` 交叉；严格区分 cgroup OOM 与宿主全局 OOM。不通过 `docker update`、`systemctl` 或 cgroup 写操作改变限额。

### G7 日志、事件、健康检查与交叉验证

- **日志**：`docker logs --tail 80 --timestamps <container>` 或 `podman logs --tail 80`；最多 3 个容器，优先与问题相关者；记录时间窗、log driver、是否为空和截断。`--since` 只在必要时限定，绝不用 `-f`/`--follow`。
- **健康检查**：读取 healthcheck 状态、最近检查结果与失败摘要（定向字段）；判断失败来自应用、依赖、网络、检查命令缺失、超时还是脚本配置，不把 `unhealthy` 自动等同应用崩溃。
- **运行时/内核事件**：受限 `journalctl -u docker -u containerd --since '-1 hour' -n 120`、`journalctl -k` 过滤 OOM/overlay/network/storage 等关键行，保留时间窗。日志驱动为 none/journald/轮转可能让 `logs` 为空。
- **交叉验证**：容器状态/restart/exit ↔ 日志与事件 ↔ healthcheck ↔ 端口/网络 ↔ 卷/挂载 ↔ cgroup 限额。至少两个独立证据支撑结论；若日志为空或权限不足记录盲区与补证路径，不猜根因。
- **管理面识别**：若容器承载 SSH/网关/VPN/监控/跳板，必须标管理面关键对象，并确认当前操作是否有带外通道；不把管理面容器当普通测试容器。

### G8 汇总、脱敏与报告

- 聚合并按优先级计算 8 个统一状态；不把局部成功写成整体正常。
- 形成证据链：runtime → 容器 ID/digest → 状态/健康 → 退出/重启 → 日志 → 网络/卷/限额 → 风险结论。
- 列出盲区：无权限、工具缺失、超时/截断、未检查、不适用及范围外 runtime/编排。
- 产出 L0–L4 提案、三道闸门、备份/回滚/复验与高危确认要求；报告中检查 `<redacted>`，不输出原始凭据/完整 inspect/环境变量。
- G8 只做汇总，不补查新对象；82/88/90 秒阈值执行后强制收尾。

---

## 4. 判定与交叉验证规则

- **至少两个独立证据**：容器「健康」需要状态 + healthcheck/实际探测；端口不通需要宿主监听 + 发布映射 + 容器网络 + 防火墙线索；OOM 需要状态/退出码 + cgroup `memory.events` 或内核证据，单看宿主 `free` 不足。
- **停止态健康字段可能滞留**：容器停止后 `State.Health.Status` 可能是上次检查的残留值（实测可滞留 unhealthy）；判定运行期健康必须同时核对 `State.Running`/生命周期状态、`ExitCode`、`RestartCount`、`StartedAt`/`FinishedAt` 与 healthcheck 日志时间窗，不能把停止态的单字段当成当前健康结论。
- **宿主视角与容器内视角必须分开**：宿主 `ss`/cgroup/`/proc`/`journalctl` 与容器内 `ps`/`ss`/`df`/`free` 不可混用；本技能 L0 不进入容器执行命令，需要容器内证据时只提出后续补证。
- **稳定标识**：使用容器短 ID、镜像 digest、卷名、网络名、创建/启动时间；名称可复用，不能只凭 `Up`/容器名判定对象。
- **运行时语义差异**：Docker Engine 与 Podman（rootful/rootless）在 daemon/socket、network backend、storage driver、cgroup、DNS 和服务命名上不同；某命令失败写「工具缺失/不适用/不确定」，不要当另一个 runtime 的结果。
- **时间与采样**：重启次数、StartedAt/FinishedAt、健康检查结果和日志时间必须同一时间窗；单次 `stats`、单个退出码或单条日志不能代表长期状态。
- **空输出不是正常**：`logs` 为空、`ps` 为空、healthcheck 不存在、journal 无内容、权限失败分别可能是驱动/轮转/不存在/无权限/未检查，按状态表处理。
- **依赖与管理面**：容器可能依赖镜像 registry、服务器、数据库、DNS、卷、网络或宿主服务；在变更前读取依赖线索并记录未验证依赖。发现管理面容器时先保护带外通道。
- **风险隔离**：只读发现与修复提案分开；本技能不自动执行任何容器/daemon/卷/网络变更；L2–L4 必须走 `ops-change-safety` 三道闸门。
- **范围边界**：Kubernetes/k3s/LXC、Windows 容器（`ops-win-*` 体系）、非 Linux 主机不在本技能首批范围；明确 `未检查`/`不适用`。RHEL/SUSE 只做能力探测。

---

## 5. L0–L4 风险分级、三道闸门与高危确认

| 级别 | 典型动作 | 要求 |
|---|---|---|
| **L0** | 全部只读查询、状态/日志/镜像/网络/卷/定向 inspect、报告生成 | 无变更授权；不 exec、不启停、不 prune、不读密钥 |
| **L1** | 将本次诊断结果写入受控本地报告/证据目录（不触业务对象） | 记录路径与清理计划，不影响容器/宿主服务；默认无其它 L1 变更 |
| **L2** | 单个已确认非关键、无业务状态持久化依赖的容器 start/stop/restart；可逆的低风险单对象操作 | 核对容器 ID、镜像 digest、restart policy、挂载/卷、依赖与维护窗口；三道闸门与回滚/复验；不得强制 kill、不得删除卷 |
| **L3** | 单个非关键容器/配置/网络对象的维护窗口重建或调整；保留卷的回滚 | 完整变更单、配置/镜像 digest/容器元数据备份、影响分析与负责人、复验；关键容器/管理面/多对象升级为 L4 |
| **L4** | 重启 Docker/Podman/containerd、改 daemon/socket/存储根/网络/cgroup；删除容器/卷/镜像、`rm -f`、批量 prune；改主机防火墙/网络；管理面容器/runtime 操作；不可逆/批量/通配操作 | 必须有带外控制台、可验证 VM 快照或原生备份、外部数据备份、可取消延时回滚、人工最后授权；任一缺失停在 L0 提案 |

**高危确认要点**：任何影响 SSH/网关/VPN/监控/跳板/manage 面、runtime 服务、daemon 配置、网络或防火墙、业务卷/持久化数据、镜像版本、批量容器、强制 kill 的动作，一律按 L4；缺少带外、快照或数据备份时只输出报告。

**三道闸门**：

1. **核对校验**：核对目标名称/短 ID/镜像 digest、宿主/容器视角、当前状态、依赖、权限、影响范围、风险级别与维护窗口。
2. **危险操作确认**：按 L2–L4 生成变更单，写明对象、命令、影响、前置证据、备份/回滚、复验和失败停手条件；L4 给出恢复证据。
3. **人工最后授权**：由负责人明确确认，不能以「继续」「看起来没问题」替代；L4 必须附上带外控制台、可验证快照/备份与延时回滚的证据。

---

## 6. 远程/管理面保护与变更顺序

- 先确认当前操作路径：SSH 是否经由容器、网关容器、代理容器或容器化 VPN；列出管理面依赖并标记为关键对象，禁止把它们当普通业务容器。
- 远程主机变更前验证第二条管理路径：带外控制台、云串口、独立管理网或本地控制台；没有带外时，不重启 runtime/daemon、不改网络/防火墙/管理面容器。
- 固定顺序：只读取证 → 变更单与备份 → 维护窗口 → 单对象最小动作 → 复验 → 留档/保留回滚；不批量并行改容器。
- 保留当前会话；不要在同一个管理会话里重启 sshd、网络、Docker/Podman 守护进程或管理面容器来“验证”；复验使用独立会话和带外通道。
- 任何 runtime 服务重启都可能停止全部容器，按 L4；必须先说明影响范围、容器恢复顺序、回滚与带外方式。
- 若当前是无带外通道的远程主机，只输出诊断与提案；不在本技能内执行高风险变更。

---

## 7. 备份、回滚与复验

- **备份位置**：`/var/backups/ops-linux-container-triage/<UTC>-<ID>/`，目录 `0700`、文件 `0600`；列出文件与校验和，敏感字段脱敏。备份只是配置/元数据备份，不等于业务数据备份。
- **至少保存**：目标容器的定向 inspect（容器 ID、镜像 digest、创建/启动时间、restart policy、healthcheck、端口、挂载/卷、网络、cgroup 限额、原状态）；相关 compose/Quadlet/unit 配置的安全副本；runtime 关键配置（仅 L4 修改时）；变更单、原始状态摘要、回滚命令和复验步骤。
- **数据备份**：命名卷、绑定挂载、应用数据库和日志需要应用 owner 做原生备份或一致性快照；容器可写层不是备份；`thin snapshot` 不能证明卷内数据安全。没有外部数据备份时不能批准 L3/L4 删除/重建。
- **回滚步骤**：停止触发 → 恢复原容器/镜像 digest/网络/卷/配置 → 只启动本次对象 → 对照原状态复验端口、健康、日志、cgroup 与依赖；失败时保留现场，使用带外控制台恢复 VM 快照并记录原因。
- **复验标准**：目标容器状态/健康/退出码与期望一致；发布端口或实际服务路径从预期视角可达；应用日志/时间窗无新增错误；挂载/卷与数据可用；宿主网络、其他容器与 runtime 服务无新增错误；回滚路径仍可执行；管理面 SSH/带外通道保持可用。
- **回滚失败处理**：立即停止后续变更，保留日志与证据，不循环重启；转人工恢复，必要时恢复快照并重新评估影响。

---

## 8. 报告与变更提案

- 报告字段：TARGET_HOST（脱敏）、宿主/容器/runtime 视角、Ubuntu 24.04.3 Server、runtime/CLI/API 版本、当前用户/权限、时间窗；每组命令摘要与证据 ID、统一状态、异常对象链（容器 ID/镜像 digest/卷/网络/cgroup）；盲区与补证；L0–L4 提案与三道闸门；备份/快照/回滚/复验；脱敏检查结果。
- 报告产物：`container-triage-<TAG>-<YYYY-MM-DD>.md`；只读报告不得包含 token、密钥、完整环境变量、完整 inspect、完整日志中的敏感值、真实业务数据和完整容器内文件。
- 变更提案单独成节：候选动作、级别、目标、前置证据、影响对象、维护窗口、备份/快照、回滚命令、复验命令、需要的人工口头授权；未获授权不书写为已执行。
- 结论卡先写「已验证 / 未验证 / 下一步」；不确定或权限受限用「不确定」「无权限」「工具缺失」「超时或部分完成」，不伪造正常。

---

## 9. 常见误判（24 条）

1. `docker ps` 显示 `Up` 或没有 healthcheck，就把容器当成应用健康；必须有 healthcheck、实际端口/探测与日志交叉验证。
2. 容器重启次数高，就等于应用代码崩溃；也可能是 OOM、健康检查、依赖不可达、runtime 重启或宿主资源问题。
3. 容器退出码 0，就说明它工作正常或没有故障；一次性任务/错误配置也可能以 0 退出。
4. 只看容器当前 `Up`，忽略创建时间与启动时间的差；重启循环可能被状态面板隐藏。
5. 把宿主 `ps` 的 PID 当成容器内 PID，或把容器内 `ps` 当成宿主；PID namespace 与 cgroup 归属要区分。
6. 把容器 IP 或 `docker network inspect` 的 IP 当作宿主可路由地址；bridge/NAT/路由/防火墙会影响可达性。
7. `-p 8080:80` 就认为宿主机一定在 8080 监听；可能只绑 127.0.0.1、仅 IPv6、由 userland proxy 处理，或被防火墙拦截。
8. 把 `docker ps` 的 PORTS 列当成应用真实监听；容器内进程可能没监听该端口。
9. 用 `latest` 标签判定实际镜像版本；标签可变，必须看 digest。
10. 把 `docker images` 中的镜像大小当作运行时实际占用；共享层、镜像缓存、卷、overlay 可写层会改变实际值。
11. 删除停止容器不会影响数据卷；`docker rm -v` 会删匿名卷，命名卷/绑定挂载需单独判断。
12. 容器重建后业务数据一定保留；可写层会消失，数据在卷/绑定挂载里才可能持久。
13. 绑定挂载路径存在就等于容器看到了正确文件；宿主权限、SELinux/AppArmor、只读挂载、路径拼写和命名空间都可能造成差异。
14. 容器内 `free` 或 `docker stats` 显示的内存就是宿主可用内存；cgroup 限额与宿主内存不是同一分母。
15. 容器 OOM 一定等于宿主 OOM；cgroup `memory.events` 与宿主内核 OOM 日志要分开。
16. `docker stats --no-stream` 的一次采样能代表长期负载；CPU% 与采样窗口相关，需要时间与宿主/cgroup 交叉。
17. 容器停着就是应用问题；也可能是 runtime 守护进程/socket/权限异常或依赖的 runtime 服务未运行。
18. 非 root 用户看到“无容器”就说明主机没有容器；可能只是 docker.sock/podman rootless socket 无权限或运行时不同。
19. 加入 docker 组只是方便查日志；docker/rootful socket 访问等同高权限，不能自动 sudo 或输出敏感 inspect。
20. Podman 是 Docker 的别名；rootless/rootful、网络后端、存储路径、socket 与容器命名空间都不同。
21. `docker logs` 为空就是应用没有日志；log driver 为 none/journald、轮转、时间范围、容器未启动、view 权限都会导致空输出。
22. 健康检查失败一定是应用故障；healthcheck 命令缺失、curl 不存在、网络/DNS、超时或检查脚本配置错误也会失败；容器停止后 `State.Health.Status` 还可能滞留异常旧值，停止态单字段不等于运行期健康。
23. 端口不通只查宿主防火墙；容器 network 模式、端口发布、容器内 DNS/监听、userland proxy、IPv4/IPv6 都要分别核对。
24. 只要没看到“异常”日志就是正常，或把 systemd/k8s 容器与 Docker/Podman 容器混为一谈；日志盲区、驱动差异、Kubernetes/k3s、LXC 等未覆盖运行时要明确标“未检查/不适用”。

---

## 10. Ubuntu 24.04.3 Server 基线

- 镜像：`ubuntu-24.04.3-live-server-amd64.iso`；默认 systemd、cgroup v2；运行时版本以现场 `docker version` / `podman version` / `containerd` 输出为准。
- 可能安装 Docker Engine + containerd + runc，或 Podman（rootless/rootful）+ conmon + crun，也可能没有容器运行时。G0/G1 必须先确定实际对象，不能把命令失败当作不存在。
- 网络后端可能为 Docker bridge/NAT 或 Podman Netavark/CNI；存储驱动、日志驱动、cgroup 线和 rootless 行为需从现场输出确认，不凭推断填写。
- Docker socket 默认由 root/指定组访问；容器内 `/proc`、`df`、`free` 、`ss` 是裁剪后的应用视角，宿主视角必须单独取证。
- 首批只在 Ubuntu 24.04.3 Server 上设计 T01–T13（T13 为 2026-12-25 新增；PATH 失效模拟已执行，真实非 systemd 主机未执行）；RHEL/SUSE 只做 `command -v`、runtime 存在性、服务/权限/能力探测；Kubernetes/k3s/LXC 不纳入首批。
- **非 systemd 边界**：若 PID 1 不是 systemd、`systemctl` 不可用，docker/containerd/podman 的 unit 检查记 `不适用(reason=no_systemd)` 或 `工具缺失`；rootless Podman 与手工启动的 runtime 仍可通过 CLI、socket、进程和 cgroup 取证。不得把 systemd 查询失败写成 runtime 不存在或容器健康，报告必须标明缺少的 unit/journal 证据。
- 记录 `os-release`、kernel、cgroup 类型、runtime/CLI 版本、`systemd-detect-virt`、是否 root、socket 权限和主题时间窗；版本号不替代功能验证。

---

## 11. 与其他技能的衔接

- `ops-linux-host-triage` / `ops-linux-quick-triage`：宿主概览和容器环境提示，不替代容器专项取证。
- `ops-linux-disk-clean`：容器/镜像/卷容量与清理候选；本技能只说明容器对象关联与容量事实，不执行 prune/删除。
- `ops-linux-perf-triage`：宿主 CPU/内存/I/O/OOM/cgroup 性能归因；本技能提供容器侧限额与对象线索。
- `ops-linux-process-manager`：宿主进程、PID/namespace/cgroup 归属和信号前风险；本技能引用其身份证据，不执行信号控制。
- `ops-linux-net-rescue`：宿主接口/路由/DNS/防火墙/SSH；本技能先查容器端口发布、网络模式、容器 DNS 与应用监听。
- `ops-linux-storage-manager`：宿主块设备、分区、文件系统、LVM、RAID、swap、SMART/NVMe；本技能区分 overlay、卷与宿主块设备。
- `ops-linux-backup-recovery`：命名卷、绑定挂载与容器数据的备份覆盖、快照和恢复就绪性；本技能只说明容器/卷事实，不执行备份、恢复、prune 或删除卷。
- `ops-linux-service-manager`：runtime systemd unit 生命周期、drop-in 与 journal；本技能只读 runtime 状态/日志。
- `ops-linux-package-manager`：宿主 apt/dpkg；不把容器内包或镜像包当宿主包。
- `ops-linux-scheduler`：定时触发运行的容器、重启策略和 systemd timer/cron 的边界；本技能只解释容器侧事实。
- `ops-change-safety`：L2–L4 变更单、三道闸门、高危确认、备份回滚复验的共同要求。
- `ops-bug-triage`：本技能接入 Linux 路由，位于存储管理之后、host-triage/quick-triage 之前；静态实现时同步该路由。

---

## 12. 测试摘要、引用与验收计划

- 测试矩阵：`docs/linux-container-triage-test-matrix.md`，沿用 8 节结构：目标与边界、资产与前置、T01–T13 总览、运行约定/记录、逐用例细节、失败判定、快照与清理、动态结果回填。
- 基线：Ubuntu 24.04.3 Server；建议隔离 VM 快照名 `pre-linux-container-triage-01` 至 `pre-linux-container-triage-04`；2026-12-23 另获授权在隔离 Ubuntu 24.04.3 Server VM 上完成动态验证（T01–T12，T07 OOM 子场景当时 **BLOCKED**；见测试矩阵第 8 节和动态验证日志）。2026-12-25 L-07 使用快照 `pre-stage4-security-fixtures-20261223T1325`（预设快照不存在，未新建，偏差见矩阵 §8.1）补测 T07 OOM（通过：OOMKilled=true、ExitCode=137、内核 memcg OOM；旧 `ops-t07-oom` 仍 OOMKilled=false、exit 137）与 T13 PATH 失效模拟（通过，非真实非 systemd）；真实非 systemd、RHEL/SUSE 未执行；整体未全量 PASS。
- T01–T13 覆盖：干净基线/无 runtime、Docker/Podman 识别与权限、容器状态/健康/重启/退出、镜像/digest/存储、网络/端口/DNS、挂载/卷/可写层、cgroup/限额/OOM、日志/健康检查/runtime 服务、非 root/凭据脱敏、可选发行版/容器范围边界、预算/超时/截断/规模、风险门禁/备份回滚/复验和 24 条误判；T13 为 2026-12-25 新增；PATH 失效模拟已执行（非真实非 systemd，RHEL/SUSE 未执行）。
- 静态验收：SKILL 12 节齐全；G0–G8 与 90 秒/60 探针表一致；8 个统一状态、L0–L4、三道闸门、带外控制台、快照、延时回滚、24 条误判齐全；测试矩阵引用与“未执行/已执行”标记及动态结果一致。
- 计数验收：40 份技能（common 4 / win 23 / linux 13；Windows 视图 27 / Linux 视图 17 / allskill 40）；`tools/ops-verify.ps1` 的菜单/`$menuMap`/`$skillSpec`/平台期望/总数/递归计数/矩阵断言及双自检通过。
- 版本：保持 `0.2.0-alpha.2`；`engines.dsh` 保持 `>=0.2.2-rc.5 <0.3.0`；不修改 `package.json`、`tools/verify.ps1`、`tools/win-provenance.ps1` 或其他既有技能正文。
- 2026-12-23 已在隔离 VM 执行容器 T01–T12 动态验证（T07 OOM 子场景当时 BLOCKED；T11 以 206 个容器实测 100 项对象截断）；2026-12-25 L-07 补测 T07 OOM 通过、T13 PATH 失效模拟通过（非真实非 systemd；真实非 systemd、RHEL/SUSE 未执行），随后已恢复快照并停止 VM；具体限制见矩阵 §8、§8.1。

---

## 附录 B. 报告与取证模板

### B.1 只读命令包（按需取用，不是全量默认命令）

- **G0**：`timeout 2s bash -c 'date -Is; id; uname -sr; cat /etc/os-release; systemd-detect-virt 2>/dev/null || true'`；`command -v docker podman ctr nerdctl containerd runc crun conmon journalctl systemctl ss findmnt df stat`。
- **G1**：`systemctl is-active docker containerd podman.socket podman.service 2>/dev/null || true`；`docker version --format '{{.Server.Version}}'`；`docker info --format '{{.ServerVersion}} {{.Driver}} {{.LoggingDriver}} {{.CgroupDriver}} {{.CgroupVersion}}'`；Podman 对应 `podman version`/`podman info --format` 的定向字段；受限 `journalctl`。
- **G2**：`docker ps -a --format '{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.State}}\t{{.Status}}\t{{.Ports}}'`（限制输出）；对确定容器执行 `docker inspect --format` 只取状态、时间、重启、退出、health、restart policy、image digest 等字段；Podman 对应。
- **G3**：`docker image ls --digests`；`docker system df`（必要时 `-v` 但限制）；Podman 对应；不用 prune。
- **G4**：`docker network ls`；定向 `docker network inspect --format` 与容器网络字段（遍历 `.NetworkSettings.Networks` 取 IP/gateway/别名；旧版本缺少 Networks 时才回退 `.NetworkSettings.IPAddress` 并标注兼容）；宿主 `ss -lntup` 限定行数；不要输出容器 IP 全集和 secrets。
- **G5**：定向 `docker inspect --format '{{json .Mounts}}'` 后只取类型/目标/只读摘要；同时读取 `.HostConfig.Tmpfs` 确认 `--tmpfs`（Docker 29.1.3 实测 `.Mounts` 不含 tmpfs）；`docker volume ls`；`findmnt -T` 定向宿主挂载。
- **G6**：定向 `HostConfig` 的 memory/cpu/pids 字段；`docker stats --no-stream --no-trunc` 一次；按已确认 cgroup 路径读取有限 `memory.current`/`memory.max`/`memory.events`/`cpu.stat`/`pids.current`/`pids.max`。
- **G7**：`docker logs --tail 80 --timestamps <ID>`（最多 3 个容器）；`journalctl -u docker -u containerd --since '-1 hour' -n 120`；`journalctl -k` 只取 OOM/overlay/network/storage 等限行摘要；只读 healthcheck 最近结果。
- **G8**：不运行新对象探针；汇总状态、证据和边界。

### B.2 统一状态与证据表模板

| 组 | 对象 | 探针/数据源 | 状态 | 证据摘要 | 覆盖/盲区 |
|---|---|---|---|---|---|
| G0 | host/runtime | OS、身份、tools、socket | `<状态>` | `<短 ID/版本摘要>` | `<无权限/工具缺失/范围>` |
| G1 | runtime | systemd、version/info、journal | `<状态>` | `<服务/版本/错误摘要>` | `<未检查项>` |
| G2 | container-A | ps、inspect 定向字段 | `<状态>` | `<state/restart/exit/health>` | `<名称复用/截断>` |
| G3 | image-A | images、digest、df | `<状态>` | `<tag→digest 摘要>` | `<共享层/未检查>` |
| G4 | network-A | network ls/inspect、ss | `<状态>` | `<network/port 摘要>` | `<宿主视角差异>` |
| G5 | volume-A | Mounts、volume ls、findmnt | `<状态>` | `<绑定/卷/ro 摘要>` | `<未读取内容>` |
| G6 | container-A | stats、cgroup、events | `<状态>` | `<limit/usage/OOM 摘要>` | `<采样限制>` |
| G7 | logs/events | logs、journal、health | `<状态>` | `<时间窗/错误摘要>` | `<日志驱动/轮转>` |
| G8 | 汇总 | 状态聚合、脱敏 | `<状态>` | `<方向/下一步>` | `<盲区>` |

### B.3 脱敏与输出规则

- 输出到报告前替换：主机名/用户名/IP/MAC/URL 凭据/Token/Authorization 头/数据库连接串/私钥/环境变量值/绑定挂载中的个人路径。
- 容器标识保留短 ID 与镜像 digest；日志只截选必要行，不能输出整段含秘密的 healthcheck 输出。
- 证据文件可以保留（受控）原始命令 ID 与别名映射；对外摘要只写别名。题目中出现了秘密也按 `<redacted>` 处理，不复述。

### B.4 报告骨架

1. 结论卡（方向、已验证、未验证、下一步）。
2. 基线与范围（版本、宿主/runtimes、权限、对象范围、时间窗）。
3. 对象与证据摘要（表 B.2、关键命令 ID、时间窗）。
4. 异常链（容器 → 镜像 digest → 网络/卷/cgroup → 日志/事件 → 影响）。
5. 差异与不确定性（视角差异、空输出、权限、工具缺失、截断、编排平台边界）。
6. 风险与三道闸门（L0–L4、候选动作、备份/回滚/复验、人工授权）。
7. 脱敏/覆盖/未检查附录。

### B.5 变更提案模板（L2–L4）

- 级别：`L2|L3|L4`；对象：容器短 ID / 镜像 digest / 卷 / 网络 / daemon 配置 / 管理面。
- 前置证据：状态、健康、限制、依赖、端口、挂载，明确未验证项。
- 影响：运行中的容器、业务数据、持久化卷、SSH/管理面、宿主网络/存储。
- 备份：`/var/backups/ops-linux-container-triage/<UTC>-<ID>/` 文件清单与校验和；数据备份来源与一致性。
- 变更命令（经过核对，不自动执行）：
- 回滚命令（停止条件、恢复顺序、带外入口、延时回滚）。
- 复验命令与通过标准（状态/健康/端口/日志/cgroup/管理面）。
- 人工最后授权：负责人、带外控制台、可验证 VM 快照、数据备份。

### B.6 证据与验收自检清单

- [ ] 已区分宿主、容器内和 runtime 视角，未混用。
- [ ] 每个容器使用短 ID/digest/时间作为身份；名称复用已核对。
- [ ] healthcheck、退出码、重启策略、日志和端口至少两源交叉。
- [ ] 空输出、无权限、工具缺失、超时/截断、未检查、不适用、不确定均已标 reason。
- [ ] 未读取环境变量/业务文件/完整 inspect/原始秘密；日志脱敏。
- [ ] 未运行 exec/启停/删除/prune/daemon 重启/网络/卷写操作。
- [ ] 高危提案具备带外控制台、VM 快照/数据备份、延时回滚、人工最后授权。
- [ ] 报告时间窗/对象上限/抓取命令可复核，未把局部成功当全局正常。

### B.7 快速判读路径

1. 先看 G0/G1：有无 runtime、能否读 socket、是否 rootless、工具存在吗？
2. 再看 G2：有没有目标容器、容器 ID 对应的状态/health/restart/exit 是什么？
3. 若是「起不来/重启」：G7 日志 + G6 OOM/限额 + G3 镜像 digest + G4/G5 依赖网络/挂载，至少两源对齐。
4. 若是「访问不通」：宿主 `ss` + 发布端口 + 容器网络 + DNS + 防火墙线索；宿主网络交 `ops-linux-net-rescue`。
5. 若是「空间/重建」：G3 镜像/卷用量、G5 绑定/命名/匿名卷、可写层；清理交 `ops-linux-disk-clean`。
6. 若是「资源」：G6 cgroup/限额/统计 + 退出/OOM/事件；宿主资源交 `ops-linux-perf-triage`。
7. 最后 G8：写状态优先级、证据链、盲区与 L0–L4 提案；不凭单一 `Up` 或单次采样下结论。

---

*本技能以 Ubuntu 24.04.3 Server 为首批完整基线；所有写入、删除、重启、cgroup/网络/卷/镜像变更均按 L1–L4 与 `ops-change-safety` 三道闸门执行。2026-12-23 已完成 T01–T12 动态验证（T07 OOM 当时 BLOCKED）；2026-12-25 L-07 补测 T07 OOM 通过、T13 PATH 失效模拟通过（非真实非 systemd；真实非 systemd、RHEL/SUSE 未执行），整体未全量 PASS；结果与限制见矩阵 §8、§8.1。*
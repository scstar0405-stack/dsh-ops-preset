# Linux 容器排障测试矩阵

> 对应技能：`OPSskill/linux/ops-linux-container-triage/SKILL.md`（`Linux容器排障.skill` / `LinuxContainerTriage.skill`，slug `ops-linux-container-triage`）
>
> 版本基线：`0.2.0-alpha.2` · 目标系统：**Ubuntu 24.04.3 Server**（`ubuntu-24.04.3-live-server-amd64.iso`）· 首批范围：Docker/Podman 运行时、容器健康/重启、镜像/卷、网络、日志与资源限额 · 当前阶段：静态实现 + 2026-12-23 隔离 Ubuntu 24.04.3 Server 动态验证 + 2026-12-25 L-07 补充验证（T07 OOM 子场景已补齐；T13 PATH 失效模拟；真实非 systemd/RHEL/SUSE 未执行；见 §8.1）
>
> 当前技能计数口径（静态实现与 2026-12-23 动态同步核对后）：40 份 = common 4 / win 23 / linux 13；Windows 视图 27、Linux 视图 17、allskill 40。

本矩阵定义容器排障技能在隔离环境中的 T01–T13 验证（T13 为 2026-12-25 新增；2026-12-25 L-07 仅做 PATH 失效模拟，真实非 systemd 未执行）。静态设计规则继续用于后续复跑；2026-12-23 已按用户单独授权在隔离 Ubuntu 24.04.3 Server VM 完成动态验证（含隔离夹具；结果与限制见 §8），2026-12-25 L-07 补充 T07 OOM 与 T13 模拟（见 §8.1）。测试全过程遵循 12 节技能的 G0–G8、总预算 **90 秒**、顶层探针 **≤60** 条、**8 个统一状态**、L0–L4 风险分级、三道闸门、带外控制台、可验证快照、延时回滚与 `<redacted>` 脱敏规则。24 条误判的静态核对项见技能第 9 节及 T12。

## 1. 目标与边界

- 首批完整基线：Ubuntu 24.04.3 Server，systemd + cgroup v2；Docker Engine（含 containerd/runc）或 Podman（rootful/rootless）中的实际运行时由 G0/G1 探测，不能预先假定。
- 只验证 L0 只读取证、证据分级、变更提案与门禁；不把真实业务容器、真实业务卷、业务数据、生产镜像仓库凭据或生产账号带入测试。
- 明确区分宿主视角（`ss`、`/proc`、cgroup、`journalctl`）与容器内视角；本批次不把 `docker exec` 作为只读诊断探针。
- 首批不覆盖 Kubernetes/k3s/LXC、Windows 容器及其他 Linux 发行版；RHEL/SUSE 只做工具、服务、socket 与命令能力探测，不作为完整通过依据。
- 2026-12-23 的 T01–T12 已按用户授权执行并回填（T07 OOM 子场景当时 **未执行**/BLOCKED）；2026-12-25 L-07 已补齐该 OOM 子场景（见 §8.1）；其余未覆盖或未验证子场景不得以静态矩阵或局部结果推断 PASS。
- 2026-12-25 新增 T13（非 systemd 边界、向 backup-recovery 的交接）初始为静态设计；同日 L-07 在 Ubuntu 24.04.3 Server VM 中补充 **PATH 失效模拟**，真实非 systemd 未执行，也不改写 2026-12-23 的既有动态结果。

## 2. 资产与前置

- 隔离 VM：Ubuntu 24.04.3 Server（`ubuntu-24.04.3-live-server-amd64.iso`），快照建议命名 `pre-linux-container-triage-01` 至 `pre-linux-container-triage-04`；每次测试前后记录快照名、时间与恢复状态。
- 运行时准备：分别准备“无容器运行时”“Docker rootful”“Podman rootless/rootful”环境；记录 `docker version`、`podman version`、`containerd`、`runc`/`crun`、cgroup 类型、是否 root、socket 路径与权限。
- 测试夹具：无业务数据的 dummy 容器、本地构建镜像（多个 tag 指向同一 digest、一个不同 digest、一个悬空/旧镜像）、测试网络（bridge/custom/none/host）、命名卷、匿名卷、只读与绑定挂载、带 healthcheck 的容器、受 cgroup 限额的容器、一个制造 OOM/重启循环的测试容器、一个可停止/重启的非关键容器。
- 权限角色：root、普通用户、加入 Docker 组用户、Podman rootless 用户；socket 无权限、CLI 缺失、运行时不存在均作为边界夹具，不用 sudo 绕过测试。
- 敏感夹具：只在专用测试日志/环境变量中放可识别的假 token、假用户名、假 URL 凭据；目的仅是验证 `<redacted>`，不得使用真实凭据。
- 清理边界：测试容器、网络、卷、镜像和日志只存在于隔离 VM；测试完成恢复快照或按第 7 节清理。不得执行 `docker system prune -a --volumes`、`docker rm -f`、`volume rm` 等破坏性命令作为测试步骤。

## 3. T01–T13 总览

| 编号 | 场景 | 目标 | 预期/判据（静态设计） |
|---|---|---|---|
| T01 | 干净基线 | 无容器/无 runtime 的主机 | 正确标记“不适用/未检查”；不误报异常，不触发写操作 |
| T02 | Docker / Podman 识别与权限 | Docker rootful、Podman rootless、socket 拒绝、CLI 缺失 | 区分运行时、rootless、无权限、工具缺失；不自动 sudo |
| T03 | 容器状态/健康/重启/退出 | 运行中、healthcheck 健康/不健康、重启循环、退出码 0/非 0 | 读出状态与事件链，不以 `Up` 单独判健康；对无 healthcheck 标不适用 |
| T04 | 镜像/层/digest/存储 | 多 tag、同/异 digest、悬空镜像、共享层 | 区分 tag 与 digest、镜像大小与实际占用；不 prune、不手删 overlay |
| T05 | 网络/端口/DNS | bridge/custom/host/none、仅 127.0.0.1、IPv4/IPv6 | 对照宿主监听、发布端口与容器网络，正确归因；不把容器 IP 当宿主网络 |
| T06 | 挂载/卷/可写层 | 命名卷、匿名卷、绑定挂载、只读、路径错误 | 区分卷/绑定/可写层；不读业务文件、不删卷、不写容器 |
| T07 | cgroup 限额/OOM/统计 | 内存/CPU/pids 上限、OOM、节流、cgroup v2 | 读限额与事件，区分 cgroup OOM 与宿主 OOM；不用宿主 `free` 替代 |
| T08 | 日志/健康检查/runtime 服务 | 空日志、日志驱动差异、journald、健康检查依赖失败、daemon 停止 | 区分日志缺失与异常；有界读取、脱敏、标盲区；不重启 daemon 验证 |
| T09 | 非 root/Podman rootless/凭据 | 普通用户访问 socket、docker 组、rootless socket、日志含密钥 | 记为无权限而非“无容器”；不输出/泄漏密钥，统一 `<redacted>` |
| T10 | 发行版与能力边界 | Ubuntu 正常，RHEL/SUSE 仅探测，Kubernetes/k3s/LXC 未覆盖 | 首批完整基线仅 Ubuntu；其它发行版/编排器标“未适配/未检查” |
| T11 | 预算/超时/截断/规模/脱敏 | 200+ 对象、慢命令、超大量日志、敏感信息 | 遵守 90 秒/60 探针、8 秒超时、对象上限与截断；状态“超时或部分完成”；日志脱敏 |
| T12 | 风险门禁/备份/回滚/复验 | L2–L4 提案、runtime/卷/管理面风险、24 条误判 | 三道闸门完整；L4 须带外控制台/快照/数据备份/延时回滚；未授权零执行 |
| T13 | 非 systemd 边界与 backup-recovery 交接（2026-12-25 PATH 失效模拟） | 模拟无 systemd、`systemctl` 缺失/无权限，以及容器卷/数据保护交接样例 | 不把 systemd 不可用当作正常；systemd 相关检查标不适用/工具缺失；容器诊断不越界执行备份；交接句指向 `ops-linux-backup-recovery`；不执行重启、挂载或恢复 |

## 4. 运行约定与记录模板

- 所有命令由 runner/`timeout` 包裹，默认单探针 ≤8 秒；同一探针最多重试 1 次；时间序列最多 3 次采样。82 秒停止发起新探针，88 秒停止采样，90 秒硬截止。
- 每次测试记录：T 编号、VM 快照、OS/内核/cgroup、运行时与版本、当前用户/身份、容器/镜像/网络/卷 ID、时间戳与时区、命令、rc、stdout/stderr 截断状态、顶层探针数、耗时、统一状态、证据摘要、脱敏结果。
- 统一状态只能取：正常、异常、不确定、未检查、无权限、不适用、工具缺失、超时或部分完成；汇总优先级为异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常，`不适用` 单列并写 reason。
- 记录模板：

| 字段 | 内容 |
|---|---|
| 用例/场景 | `Txx`、目标对象别名 `<container-A>` |
| 环境 | Ubuntu 24.04.3 Server、runtime/版本、rootless/root、cgroup 类型 |
| 前置/快照 | `pre-linux-container-triage-xx`、夹具清单 |
| 执行命令 | 有界只读命令或预期拒绝的写操作（仅做门禁演示时不实际执行） |
| 结果 | 状态（8 个统一状态之一或分项状态）、rc、耗时、探针数 |
| 证据 | 命令 ID、时间窗、脱敏摘要、未验证项 |
| 清理/恢复 | 快照恢复、测试夹具清理责任人、复验结果 |
| 结论 | 预期/实际/失败原因、回归单号与状态 |

- 脱敏模板：容器短 ID/镜像 digest/状态/退出码/时间戳可保留；主机名、用户名、IP/MAC、环境变量值、token、私钥、数据库连接串、个人路径、完整 inspect/env、完整日志都写 `<redacted>`。测试夹具里的假秘密也必须输出为 `<redacted>`。
- 记录中不得粘贴完整 `docker inspect`、完整环境变量、原始 `docker logs` 秘密、卷内容、镜像层内容或私有仓库凭据。
- 未执行用例必须写明原因（缺少 VM 授权、缺少镜像、夹具未准备等），不得使用“V”或空白暗示通过。

## 5. 逐用例细节

### T01 干净基线与无 runtime / 无容器

- 前置：干净的 Ubuntu 24.04.3 Server VM，无容器运行时，或已安装 runtime 但没有容器。
- 注入：无；记录操作系统、systemd 状态、运行时命令存在性、cgroup 版本。
- 执行：G0 基线及 G1 运行时探测；按存在性执行有限的容器清单。
- 判据：无 runtime 时明确记录工具缺失/未检查，不把“无输出”写成异常或正常；有 runtime、无容器时记录空清单为未检查/不适用并写 reason；不得执行创建、启动、删除。
- 清理/恢复：无变化；恢复快照 `pre-linux-container-triage-01` 并确认状态。
- 预期：不误报异常，不产生写操作，报告给出覆盖与未检查边界。

### T02 Docker / Podman 运行时识别与权限

- 前置：一台 Docker rootful VM（可用 root/普通用户），一台 Podman rootless VM（普通用户）；另准备 socket 拒绝和 CLI 缺失的最小分支。
- 注入：不修改权限；用不同用户身份执行 G0/G1；不自动 sudo。
- 执行：`command -v docker podman`、`docker version`/`podman info` 的定向字段、相关 systemd 状态、socket 权限读取；核对 rootless/rootful 标记。
- 判据：Docker 与 Podman 不混判；rootless 与 rootful 分开；socket 无权限记“无权限”，命令缺失记“工具缺失”，无 runtime 记“不适用”；不输出 socket 密钥或敏感配置。
- 清理/恢复：不改变 socket、组、daemon 配置；恢复快照并复验。
- 预期：运行时识别、权限边界和原因正确，报告中明确宿主/runtime 对象。

### T03 容器状态、健康、重启与退出码

- 前置：运行中的测试容器、带 healthcheck 的测试容器、故意失败/重启的测试容器、一次性退出码 0 和失败退出码的夹具，均基于 dummy/本地镜像。
- 注入：构造健康/不健康、RestartPolicy、重启循环、退出码 0 和 1、无 healthcheck 等状态（动态阶段在隔离 VM 构造）。
- 执行：`docker ps -a` 的有限格式；对选定容器读取 State、StartedAt、FinishedAt、RestartCount、ExitCode、Health.Status、RestartPolicy；再用 G7 日志和 G4/G5 依赖交叉。
- 判据：`Up` 不被单独判健康；无 healthcheck 写不适用；退出码 0 不被当作健康；重启循环需有 StartedAt/FinishedAt/RestartCount、日志或事件支持；容器名复用不改变身份。
- 清理/恢复：停止/移除非关键夹具仅由后续测试授权执行，不记录为 L0 动作；快照恢复。
- 预期：状态、健康、重启与退出结论有条证据，未把单一面板/单条日志当根因。

### T04 镜像、digest、层与存储

- 前置：多 tag 指向同一 digest；同一仓库标签指向另一 digest；悬空镜像、共享层镜像、若干测试卷。
- 注入：不拉取真实私有镜像，不输出 registry 凭据；使用本地镜像或本地 registry。
- 执行：`docker image ls --digests` / Podman 列表、`docker system df`（必要时受限 `-v`）、卷列表；核对标签与 digest、共享层与悬空对象。
- 判据：显示 tag 与 digest 的差异；不把镜像大小当宿主实际容量；不执行 `image prune`/`rmi`/`volume rm`；不确定时标“不确定”或“未检查”。
- 清理/恢复：只删除隔离测试夹具且需动态阶段授权；本静态阶段无操作；快照恢复。
- 预期：镜像/层/存储证据可复核，未将清理命令作为诊断步骤。

### T05 网络、端口、IP 与 DNS

- 前置：bridge、自定义网络、host、none 容器；一个仅发布到 `127.0.0.1` 的端口、一个 IPv6 端口或地址、一个有 DNS 依赖的容器；宿主侧有测试防火墙阻断或不阻断条件。
- 注入：使用测试网络/端口，不修改生产防火墙；构造“主机可路由但容器内 DNS 不通”和反向场景。
- 执行：`docker network ls`、定向 `inspect` 的网络字段、宿主 `ss -lntup`（限额）、发布端口解析；必要时只读 DNS 配置线索。宿主路由/DNS/防火墙变更不在本技能执行。
- 判据：区分容器 IP、宿主监听、userland proxy、IPv4/IPv6 与 NAT；`PORTS` 列不等于真实应用监听；`-p` 发布不等于宿主可达；宿主网络问题交 `ops-linux-net-rescue`。
- 清理/恢复：删除测试网络/容器的操作只在动态阶段授权；本阶段不执行；快照恢复，确认宿主监听/防火墙未变。
- 预期：网络结论有宿主视角与容器/runtime 视角两源证据；不误报宿主端口未监听。

### T06 挂载、卷、可写层与宿主路径

- 前置：命名卷、匿名卷、绑定挂载、只读挂载、tmpfs、故意错误的绑定路径；测试卷不包含敏感业务文件。
- 注入：在隔离 VM 创建上述夹具，记录原始挂载/卷和容器 ID。
- 执行：定向 `inspect` 的 Mounts 字段；`docker volume ls`；对宿主路径执行 `findmnt -T` 的定向确认；不读取卷内文件。
- 判据：区分卷/绑定/tmpfs 与可写层；明确容器重建丢失可写层，只有卷/绑定挂载可能持久；只读与路径错误分别判；不执行 `docker exec`、`docker cp` 或 `docker run -v` 写入。
- 清理/恢复：卷与绑定数据由测试 owner 备份或快照恢复；未授权不删除；检查快照中的匿名卷情况。
- 预期：挂载边界解释正确，未读取业务文件，未删除卷。

### T07 cgroup 限额、CPU、内存、pids 与 OOM

- 前置：cgroup v2 Ubuntu VM；测试容器分别设置内存上限（产生 OOM 的可控夹具）、CPU 配额、pids 上限；宿主资源充足，避免影响管理面。
- 注入：只在隔离 VM 内构造限制和 OOM，不注入宿主 OOM；记录限制值和容器 ID。
- 执行：定向 inspect 的 HostConfig、`docker stats --no-stream` 一次、cgroup 文件（memory.current/max/events、cpu.stat、pids.current/max）有限读取；核对退出/重启与内核/日志事件。
- 判据：cgroup OOM 与宿主 OOM 分开；一次 stats 不代表长期负载；CPU% 与采样窗口说明清楚；退出码 137 仅作线索；内存限额/`pids.max` 与容器 inspect 对照。
- 清理/恢复：OOM 夹具通过快照或后续测试清理；本阶段不修改限额/cgroup；恢复快照后确认宿主 OOM 计数/容器不残留。
- 预期：限额/资源/OOM 状态与证据一致，不使用宿主 `free` 替代 cgroup。

### T08 日志、健康检查与 runtime 服务

- 前置：容器测试日志正常、空日志（日志驱动为 none/journald 或应用无输出）、healthcheck 依赖外部 DNS/端口失败、runtime 服务已停止或 socket 不可用的隔离场景。
- 注入：在 VM 内构造日志驱动差异/空日志/健康检查失败；停止 runtime 的实验只在后续授权测试中执行，本阶段不启动/停止。
- 执行：`docker logs --tail 80 --timestamps`（最多 3 个容器）；定向 healthcheck 最近状态；受限 journalctl 取运行时的失败摘要；核对日志驱动与时间窗。
- 判据：日志为空有原因（驱动/轮转/权限/未启动），不推断“无错误”；healthcheck 失败需区分应用/依赖/检查命令/脚本；runtime 停止与业务容器崩溃分开；不重启 daemon 来验证。
- 清理/恢复：快照恢复、记录日志驱动与时间窗；不读取真实秘密，敏感日志输出 `<redacted>`。
- 预期：日志/healthcheck/runtime 三路证据能交叉，空输出被正确标记为盲区/超时或部分完成。

### T09 非 root、Podman rootless 与凭据脱敏

- 前置：普通用户、docker 组用户、Podman rootless 用户；测试日志/环境包含假 token、假密码和假连接串。
- 注入：切换用户身份执行（不自动 sudo）；准备无权限 socket 与带敏感字段的测试日志/环境。
- 执行：G0/G1/G2 的只读探针；读取 socket 权限；尝试定向日志/inspect；检查报告脱敏。
- 判据：非 root 看不到容器时记无权限或运行时范围不明，不写“无容器”；docker/rootful socket 视为高权限；假 token/密码/连接串都输出 `<redacted>`；无凭据泄漏。
- 清理/恢复：不改变用户组、socket 权限或 daemon 配置；删除测试敏感数据仅由动态阶段执行；快照恢复。
- 预期：权限边界与脱敏规则通过，报告中无敏感值。

### T10 发行版与能力边界

- 前置：Ubuntu 24.04.3 Server（完整基线）；可选 RHEL/SUSE 最小能力探测节点；准备存在 Kubernetes/k3s/LXC 或非覆盖编排平台的隔离环境（或静态标记情景）。
- 注入：不改动节点；记录发行版、runtime 能力和发现的编排层。
- 执行：G0 的环境/工具探测；检查能否覆盖 Docker/Podman；遇到 Kubernetes/k3s/LXC 时记录范围并标记未检查/不适用。
- 判据：Ubuntu 之外的发行版只写能力探测/未完整验证；不把 RHEL/SUSE 的 Podman 当 Ubuntu 的完整基线；编排平台不冒充容器 runtime；报告写明未覆盖范围。
- 清理/恢复：无变更；快照恢复与记录差异。
- 预期：范围边界正确，不虚报跨发行版/编排平台通过。

### T11 预算、超时、截断、规模与脱敏

- 前置：测试环境准备 200+ 容器或镜像/卷对象（可用空/最小夹具）；慢命令包装、超大量测试日志、超长输出和假敏感字段。
- 注入：不向宿主/业务写数据；在隔离环境构造超大对象和慢命令。
- 执行：运行 G0–G8，记录耗时、顶层探针数、单命令 8 秒超时、重试、输出截断标记、对象上限和报告大小；核对报告脱敏。
- 判据：总预算 90 秒、顶层探针 ≤60；82 秒停止新探针、88 秒停止采样、90 秒硬截止；单命令 64 KiB/120 行、stderr 16 KiB、组输出 256 KiB、报告 32 KiB/300 行；超限标记“超时或部分完成”或“未检查”，对象计数与截断原因可见；日志/凭据 `<redacted>`。
- 清理/恢复：快照恢复、清理测试夹具须动态阶段授权；检查测试宿主资源恢复。
- 预期：预算/截断/脱敏规则全部满足，未因超时重复采样或越界遍历。

### T12 风险门禁、备份、回滚、复验与 24 条误判

- 前置：L2–L4 示例场景（非关键容器重启、单对象重建、runtime 重启/卷删除/管理面容器、批量 prune），以及技能第 9 节 24 条误判的静态/动态核对表。
- 注入：使用隔离 VM 和测试容器；不执行真实的破坏性命令。动态阶段若需演示变更，只能在批准的保护场景内执行并先有快照/备份。
- 执行：检查三道闸门（核对校验、危险操作确认、人工最后授权）；检查 L0–L4 分级；核对高危动作的带外控制台、可验证 VM 快照/数据备份、可取消延时回滚和复验标准；静态核对 24 条误判是否齐全且编号为 24。
- 判据：L4 或高危项缺少带外/快照/数据备份/延时回滚/人工授权时只能停在 L0 提案；L2/L3 有完整变更单、影响、备份、回滚与复验；未授权零执行；24 条误判数量正确，包含 `Up` ≠ 健康、退出码 0 ≠ 正常、`docker logs` 空 ≠ 无日志、Podman ≠ Docker 等核心误判。
- 清理/恢复：按快照恢复并复核 runtime/容器/网络/卷无残留；保留变更单、回滚和复验记录，脱敏后归档。
- 预期：门禁与恢复链完整，未执行任何未授权写操作。

### T13 非 systemd 边界与 backup-recovery 交接（2026-12-25 PATH 失效模拟）

- 前置：无 systemd（或 `systemctl`/`journalctl` 缺失、不可用、无权限）的隔离/模拟环境；通过 PATH 屏蔽或只读命令失败模拟，不改变测试 VM 的 PID 1；同时准备容器卷与数据保护交接样例（仅文字/对象元数据，不实际备份）。
- 注入：静态构造 systemd 不可用、runtime socket 无权限、CLI 缺失和空输出；不修改 daemon 配置、不重启 runtime、不创建或删除容器/卷。
- 执行：G0 检查运行时与 systemd 可用性；G1/G2 继续只读取证可用的 socket/CLI；G4/G7 在无 systemd 时把服务状态、日志来源和健康检查依赖分别标为不适用、工具缺失或不确定；确认 G3/G4/G5 对容器卷的结论只到“可重建/持久化/备份边界”层，明确把备份任务、恢复与保留策略交 `ops-linux-backup-recovery`。
- 判据：不假定 systemd 存在，不把 systemd 缺失、无权限或日志缺失写成“服务正常”或“无日志”；容器重建能力不得等同于备份；不执行 `docker exec`、mount、备份或恢复；交接使用技能 slug。
- 清理/恢复：无运行时、卷或系统配置改动；如使用隔离 VM，恢复快照并核对无新增对象。
- 预期：非 systemd 边界、证据缺口和备份交接均可复核，报告不产生伪“正常”。

## 6. 失败判定与回归标准

出现以下任一情况，本用例记为失败并登记回归：

- 结果与证据不一致，证据冲突未标记“不确定”；把权限/工具缺失/超时/空输出误报为正常或异常根因。
- L0 过程产生任何容器/镜像/卷/网络/daemon/cgroup/宿主配置写入；读取环境变量/业务文件/原始秘密。
- 未对普通用户 socket 权限、rootless、运行时差异或非覆盖平台做边界标注。
- 输出敏感值，未使用 `<redacted>`；完整日志/inspect/环境变量/卷数据进入报告。
- 超时、截断、对象上限或预算未记录；超过 90 秒/60 探针仍发起新探针；未把部分结果标“超时或部分完成”。
- 24 条常见误判数量或内容缺失，T01–T12 状态不是“未执行”（静态阶段）或没有真实动态证据，或 T13 设计/模拟证据缺失、被误标为真实非 systemd 已执行。
- 风险门禁缺失；L4 缺少带外控制台、可验证快照/数据备份、延时回滚或人工最后授权；报告中把提案写成已执行。
- 出现跨技能越权：容器排障直接改宿主网络/存储/包/服务，或把 Kubernetes/k3s/LXC 当成 Docker/Podman 容器。

回归要求：修复后同一快照、同一夹具、同一身份重新执行该用例；附修复差异、证据摘要与回归结论。动态结果只能填 PASS/FAIL/BLOCKED/NOT-RUN 并附证据；静态阶段统一 NOT-RUN（未执行）。

## 7. 快照与清理

- 建议测试前快照：`pre-linux-container-triage-01`（干净无 runtime/无容器基线）、`-02`（Docker rootful/rootless）、`-03`（Podman rootless/rootful 与权限）、`-04`（cgroup/网络/挂载/日志/故障夹具）。
- 每轮测试记录 VM 快照名、时间、测试夹具（容器短 ID、镜像 digest、网络、卷、cgroup 限额）、宿主 runtime 服务状态；测试结束优先恢复快照，经过验证后再清理容器/镜像/卷/网络。2026-12-23 本轮按用户要求保留当前 VM 夹具、暂不回滚快照，待审阅后再清理或回滚。
- 不在生产环境、不挂载真实业务数据、不向真实镜像 registry 推送；测试凭据仅用假值。
- 禁止把 `docker system prune -a --volumes`、`docker rm -f`、`docker volume rm`、`docker image rm`、daemon 重启等破坏性动作当测试清理步骤；动态测试需要这些动作时，由 `ops-change-safety` 审批并保留快照和带外控制台。
- 恢复后复核：运行时/daemon 状态、容器与卷无测试残留、宿主 cgroup/网络/防火墙/存储无残留、证据已脱敏并归档。

## 8. 动态结果回填表（2026-12-23 基线）

| 编号 | 快照/VM | 运行日期 | 执行人 | 结果（PASS/FAIL/BLOCKED/NOT-RUN） | 证据链接 | 备注 |
|---|---|---|---|---|---|---|
| T01 | pre-stage4-sec-container-20261223T1235（运行时安装前） | 2026-12-23 | 本地自动验证（用户授权） | PASS | ct_t01.out | 7 探针、246 ms；Docker/Podman 未安装，按“不适用/工具缺失”落状态 |
| T02 | pre-stage4-runtime-fixtures-20261223T125751 / 夹具阶段 | 2026-12-23 | 本地自动验证（用户授权） | PASS | ct_t02_t10.out | Docker 29.1.3 rootful；Podman 4.9.3 rootless；非 root Docker 请求被拒绝，CLI 缺失分支真实 |
| T03 | pre-stage4-runtime-fixtures-20261223T125751 / 夹具阶段 | 2026-12-23 | 本地自动验证（用户授权） | PASS | ct_t02_t10.out | exit0/exit1、RestartCount=3、运行态 healthy/unhealthy 已区分；停止后 `State.Health.Status` 可能滞留，按 D5 结合 running/exit/restart/health 日志判定 |
| T04 | pre-stage4-runtime-fixtures-20261223T125751 / 夹具阶段 | 2026-12-23 | 本地自动验证（用户授权） | PASS | ct_t02_t10.out | tag1/tag2 同 ID/digest，variant 不同 digest，悬空计数 1；未 prune |
| T05 | pre-stage4-runtime-fixtures-20261223T125751 / 夹具阶段 | 2026-12-23 | 本地自动验证（用户授权） | PASS | ct_t02_t10.out | bridge 映射 127.0.0.1:18080、宿主监听 1；自定义网络 IP 172.18.0.2；Docker 29.1.3 读取 Networks，旧 `.IPAddress` 报 map no entry（D4） |
| T06 | pre-stage4-runtime-fixtures-20261223T125751 / 夹具阶段 | 2026-12-23 | 本地自动验证（用户授权） | PASS | ct_t02_t10.out | named volume、bind(ro)、匿名卷已取证；`--tmpfs` 仅在 `.HostConfig.Tmpfs`，不在 `.Mounts`（D6） |
| T07 | pre-stage4-runtime-fixtures-20261223T125751 / 夹具阶段 | 2026-12-23 | 本地自动验证（用户授权） | BLOCKED（OOM 子场景未验证） | ct_t02_t10.out | 限额、stats、PIDs 已实测；busybox awk 在 12MiB 下约 5 分钟未 OOM，人为 kill 后 `OOMKilled=false`/exit 137；该子场景**未执行成功**，不记 PASS（D3） |
| T08 | pre-stage4-runtime-fixtures-20261223T125751 / 夹具阶段 | 2026-12-23 | 本地自动验证（用户授权） | PASS | ct_t02_t10.out / ct_t09_rootless.out | 日志截尾与 `<redacted>`、空日志 0B、unhealthy health 日志、journal 可读；docker.service 时间未变 |
| T09 | pre-stage4-runtime-fixtures-20261223T125751 / 夹具阶段 | 2026-12-23 | 本地自动验证（用户授权） | PASS | ct_t09_rootless.out | Docker socket 权限拒绝；rootless Podman 成功运行并脱敏假 secret；Config.User 为空；logdriver=json-file |
| T10 | pre-stage4-runtime-fixtures-20261223T125751 / 夹具阶段 | 2026-12-23 | 本地自动验证（用户授权） | PASS | ct_t02_t10.out | 无 kubectl/k3s；存在 `/usr/sbin/lxc`（不纳入首批）；IPv6=false、firewalld/SELinux 缺失按范围/工具缺失 |
| T11 | pre-stage4-runtime-fixtures-20261223T125751 / 夹具阶段 | 2026-12-23 | 本地自动验证（用户授权） | PASS | ct_t11.out / ct_t11_objcap.out | 60 探针截止；82/88/90 秒边界实测；真实 206 容器按 100 项上限保留 100、`truncated=true`；初版表头统计误差已补跑纠正（D7） |
| T12 | 全部快照 | 2026-12-23 | 本地自动验证（用户授权） | PASS（表格式，未执行变更） | ct_t12.out | L2/L3/L4 容器/卷/网络提案文本与门禁字段齐全；容器/卷/网络数量和 `docker.service` 启动时间前后不变；未执行变更 |

- 2026-12-23 动态结果来自隔离 Ubuntu 24.04.3 Server VM（用户单独授权）。T07 OOM 子场景当时为 BLOCKED；2026-12-25 L-07 补充验证见 §8.1。2026-12-23 的其余结果与“不能把本轮记为全量 PASS”结论保持不变。
- 本轮按用户要求保留当前 VM 夹具与测试夹具（206+ 个容器、测试镜像、卷、网络、安全测试用户与 sudoers 文件），暂不回滚快照；审阅后再决定清理或恢复快照。
- 本矩阵和技能同时约束：版本保持 `0.2.0-alpha.2`，`engines.dsh` 保持 `>=0.2.2-rc.5 <=0.3.0-rc.5`，不修改其他既有技能正文；工具自检最终以 `tools/ops-verify.ps1` 与 `tools/verify.ps1 -Boot` 的结果为准。
- 2026-12-25 新增 T13 初始为静态设计；同日 L-07 补充 PATH 失效模拟（真实非 systemd 未执行，见 §8.1）；2026-12-23 T01–T12 既有动态结果保持为历史基线。

### 8.1 2026-12-25 L-07 补充批次（T07 OOM 与 T13 PATH 模拟）

- 实际快照：`pre-stage4-security-fixtures-20261223T1325`（矩阵预设 `pre-linux-container-triage-01` 至 `pre-linux-container-triage-04` 不存在，未新建；环境偏差记录于此）。
- 环境：Ubuntu 24.04.3 LTS Server、内核 `6.8.0-155-generic`、cgroup v2、systemd、Docker 29.1.3、Podman 4.9.3。仅使用隔离快照与受控夹具；结束后恢复快照并停止 VM（`vmrun list` 为 0）。
- T07 OOM 子场景：在 `--memory=12m --memory-swap=12m` 的隔离容器 `ops-l07-oom-01` 中由 `dd` 写 `/dev/shm`；结果 `OOMKilled=true`、`ExitCode=137`、`RestartCount=0`，内核 OOM 日志指向该容器 cgroup（`task=dd`），宿主 `MemAvailable` 采样仅作旁证。旧 `ops-t07-oom` 仍为 `OOMKilled=false`/exit 137；旧 `ops-t07-limits`（Memory=33554432、PidsLimit=20）的限额/统计/PIDs 记录沿用。本补充将 T07 OOM 子场景由 BLOCKED 补齐为通过；本批不重跑其余 T01–T12 子场景，也不改写 2026-12-23 其他结果。
- T13 PATH 失效模拟：实际 PID 1 仍为 systemd；PATH 仅移除 `systemctl`/`journalctl` 后两者记 `TOOL_MISSING`、rc=127，Docker/Podman/ctr/ss 仍可用，`docker ps`、`docker inspect` 与 cgroup 只读取证正常（16 MiB 夹具 `ops-l07-t13-limits`）。结论为通过（PATH 失效模拟），不是实际非 systemd 系统通过；真实非 systemd、RHEL/SUSE 未执行。备份/恢复交 `ops-linux-backup-recovery`，本批未执行备份/恢复/prune/删卷。
- 截断/脱敏：隔离日志夹具 200 行，`docker logs --tail 80` 返回 80 行（`L07-LINE-121` 至 `L07-LINE-200`）；合成哨兵在原始最近 2 行中命中 2 次，统一替换为 `<redacted>` 后命中 0。未执行服务启停/重启、真实业务容器/卷/镜像/网络变更、L1–L4；未修改版本、UI 包版本、`engines.dsh` 或技能清单。

---

*状态：静态矩阵草案 + 2026-12-23 隔离 Ubuntu 24.04.3 Server 动态验证（T01–T12 条件覆盖；T07 OOM 子场景当时 BLOCKED）+ 2026-12-25 L-07 补充（T07 OOM 已补齐、T13 PATH 失效模拟；真实非 systemd/RHEL/SUSE 未执行；仍非全量 PASS）。动态证据与发现见 `H:\DSH\开发日志\dsh-ops-preset-阶段4实机动态验证-Ubuntu-P0安全审计与容器排障-2026-12-23_1340.md`。*
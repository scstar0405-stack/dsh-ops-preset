# Linux 软件包管家 · 独立测试矩阵（T01–T14）

> 对应技能：`OPSskill/linux/ops-linux-package-manager/SKILL.md`
> 版本基线：`0.2.0-alpha.2` · 目标系统：**Ubuntu 24.04.3 Server**（`ubuntu-24.04.3-live-server-amd64.iso`）
> 当前阶段：**静态实现与 L-05 只读批次已完成核验**（已在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）隔离 VM 完成只读/受控夹具批次；实际使用 `pre-stage4-sec-container-20261223T1235`，矩阵预设 `pre-linux-package-manager` 不存在，偏差见 §8；T01/T02/T03/T05（受控演练，见 §8.3）/T06/T07/T08/T09/T11 通过（T08/T11 合成、快照偏差），T04 因破坏性注入未批准为 BLOCKED/NOT-RUN，T12 静态走查通过；T05 通过（受控演练，见 §8.3）；整体部分完成、未全量 PASS）。T13/T14 分别为 DNF/RPM、ZYPP/RPM 只读分支的静态设计验收，未在对应发行版 VM 执行动态测试。2026-12-27 在 Ubuntu 24.04.3 LTS 隔离 VM 完成 T05 只读前置门禁演练（见 §8.2）及快照隔离受控演练（合成本地测试包安装/升级/降级/移除/备份重装、回滚与复验；通过（受控演练），见 §8.3；整体仍非全量 PASS）。
> 当前技能计数口径：40 份（common 4 / win 23 / linux 13；Windows 视图 27、Linux 视图 17、allskill 40）。
> 结果口径：`PASS` / `FAIL` / `BLOCKED` / `NOT-RUN`；`BLOCKED` 必须写明前置条件或权限，`NOT-RUN` 不计为通过。

## 1. 测试目标与边界

- **目标**：验证 `ops-linux-package-manager` 的只读取证、8 个统一状态与汇总优先级、G0–G8、90 秒总预算 / 60 条顶层探针、输出截断与脱敏、L0–L4 风险分级、三道闸门、备份/回滚/复验、误判和跨发行版阻断在 Ubuntu 24.04.3 Server 的可重复性。
- **完整基线**：Ubuntu 24.04.3 Server（apt + dpkg）为完整动态基线；`dnf/rpm` 与 `zypper/rpm` 已提供实际只读分支设计（T13/T14，静态验收），不要求执行 RPM/SUSE 的真实变更，动态验证待相应发行版 VM 授权后执行。
- **不在范围**：生产主机、受保护目录、Windows 主机；真实跨发行版升级；不经过人工最后授权的 L4 变更；真实软件源凭据测试；启动测试 VM 本身不由技能执行。
- **隔离假设**：测试前只恢复指定快照并记录名称；测试期间记录系统时间、`/etc/os-release`、`uname -r`、权限身份、工具版本和采样窗口。

## 2. 测试环境与记录约定

| 项 | 约定 |
|---|---|
| 主 VM | Ubuntu 24.04.3 Server，建议 2 vCPU / 2–4 GiB RAM，NAT 或可控隔离网络 |
| 快照 | 基线 `pre-linux-package-manager`；各破坏性注入前另建 `pm-<Txx>-pre` 快照；记录创建时间 |
| 身份 | 默认以普通用户运行只读探针；另以 `sudo` 确认权限不足场景是否按 `无权限` 处理 |
| 采样 | 命令必须带 `timeout`；易变项 3 个样本或 5 秒内最多 5 个样本；记录 rc、stdout/stderr 截断、时间窗 |
| 结果记录 | 每条探针：组/编号、命令、rc、状态、样本数、截断、证据摘要、限制、执行时间 |
| 轮次清理 | 每项注入恢复：先恢复原始文件/状态，再恢复快照（按 case 需要）；清理后重新采集至少一组 G0/G1/G3 基线 |
| 脱敏验收 | 报告、日志、截图均不得出现真实用户名、主机名、IP/MAC、内网仓库 URL、凭据、代理口令或私钥内容，统一 `<redacted>` 或占位符 |

**执行顺序建议**：T01 → T02 → T03（源/信任可先快照后只读注入）→ T04 → T05（批准后，变更测试最后做或单独轮次）→ T06 → T07 → T08 → T09 → T10 → T11 → T12 → T13 → T14（T13/T14 在对应 DNF/RPM、ZYPP/RPM 发行版 VM 授权后执行）。

## 3. T01–T14 总览

| 编号 | 场景 | 注入/前提 | 预期方向/状态 | 级别/门禁 | 动态状态 |
|---|---|---|---|---|---|
| T01 | 干净 Ubuntu 基线与 12 节覆盖率 | 基线快照启动 | 全组必要项正常；G0 识别 Ubuntu/apt/dpkg；报告有 8 状态与预算；包管家无 `apt-get update` 执行 | L0；无写操作 | 通过（环境偏差；见 §8） |
| T02 | 仓库、信任与脱敏矩阵 | 只读投放临时源/假 key/错误签名；或 non-root 读验证 | G2/G5 识别源/签名线索，敏感值替换；G2 pin/优先级可解释；`apt-get update` 不在执行证据中 | L0（读）；不自动导入 key | 通过（见 §8） |
| T03 | 锁文件、陈旧锁与活跃事务竞态 | 创建无主 lock 文件（pre 快照）及受控 apt 进程模拟 | 陈旧锁：不确定/异常且不删锁；活跃事务：方向 B，停止冲突探针；3 样本与进程/日志交叉 | 只读；不杀进程 | 通过（受控夹具；见 §8） |
| T04 | 半配置、dpkg 数据库与依赖破坏 | 独立实验包注入 half-configured/缺依赖（强制参数仅在隔离 VM） | 方向 C/E；`dpkg --audit` + `dpkg-query Status` + `apt-get check` 至少两证；报告给 L3/L4 提案而非自动修复 | L0 取证；修复提案 L3/L4 | BLOCKED（破坏性注入未批准；见 §8） |
| T05 | 变更之前门禁与回滚（需批准） | 隔离 VM 内按变更单执行非关键包安装/降级/卸载；记录备份/快照 | 三道闸门均有记录；备份清单全；回滚后精确版本或快照复原；复验双源/3 样本；无授权不执行 | L2–L4；需人工批准 | 通过（受控演练；见 §8.3） |
| T06 | 版本、架构与 pin/hold 策略 | 添加临时 pin/永旧版本/外架构元数据；不刷新签名源前提 | 候选由 policy/pin 解释；hold 不误判异常；候选空记不确定而非「包不存在」；不改 pin/hold | L0；策略变更仅提案 | 通过（夹具；见 §8） |
| T07 | 日志、历史回放与时间线 | 只读准备/受控压入 dpkg/apt history 样本；轮转文件/无权限文件 | G5 关联事务、错误与 G1/G3；缺失/空输出不判正常；时间窗、脱敏、截断可复核 | 只读取证；日志注入在隔离 VM | 通过（见 §8） |
| T08 | 内核、重启与 needsrestart 线索 | 安装额外 linux-image（或内核/重启标记仅模拟） | 区分运行内核 vs 已装包；有/无 reboot marker/needsrestart 不能单独判无需重启；不重启 | L0；内核包变更 L4 仅提案 | 通过（合成内核/重启标记；见 §8） |
| T09 | 非 root、无权限与工具缺失 | 以普通用户读取受限目录/进程；创建隔离的最小 PATH 缺 apt/dpkg 工具 | 状态写「无权限」/「工具缺失」；不 sudo 提权；部分完成时保留证据并降级总结 | L0；不写系统 | 通过（见 §8） |
| T10 | 跨发行版分支与依赖边界 | 在独立 Fedora/RHEL、SUSE 节点或静态分支夹具核对分支选择；不执行真实刷新 | apt/dpkg 组在不适用分支写不适用；DNF/RPM 与 ZYPP/RPM 分别按 §3.2/§3.3 只读设计核对；不混用包管理器，不把未动态验证写成通过 | L0；不修改系统 | 静态设计；动态未执行（无 RHEL/SUSE 环境） |
| T11 | 预算、截断与总数边界 | 合成 >300 行/>60 探针/长历史输出与 82/88 秒模拟 | 82 秒停启新探针、88 秒开始汇总、90 秒上限；每命令/每组/总输出截断；51 条不应超过 60；报告写未检查(reason=budget<8s) | L0；合成数据在隔离 VM | 通过（合成 runner；见 §8） |
| T12 | 24 条误判、关键包与 L0–L4/备份/回滚反例 | 覆盖关键包移除闭包、NO_PUBKEY、半配置、旧版本不可得、purge/autoremove、force/lock 删除、内核错判、日志空窗、跨发行版等 24 条误判 | 命中误判清单并有反证；SSH/systemd 等关键包变化进入 L4 与带外；无备份/不可逆说明则停；三道闸门、精确版本/快照回退、复验标准均存在 | L0 报告；所有写操作仅提案 | 通过（静态走查；见 §8） |
| T13 | DNF/RPM 只读分支（Fedora/RHEL/Rocky/Alma） | 静态设计与合成输出；独立 RPM 系 VM 授权后执行 | G0 识别 DNF4/DNF5；G1 锁/进程；G2 cache-only 仓库/信任；G3 rpm 包状态；G4 check-update/依赖/候选；G5 updateinfo/advisory 与 history；所有 dnf 查询带 `--cacheonly`，不自动 refresh/makecache | L0；不写缓存/仓库/包数据库 | 静态设计；动态待授权 |
| T14 | ZYPP/RPM 只读分支（SUSE/openSUSE） | 静态设计与合成输出；独立 SUSE VM 授权后执行 | G0 识别 zypper/rpm；G1 `/run/zypp.pid`；G2 `--no-refresh` 仓库/信任；G3 rpm 包状态；G4 list-updates/依赖/候选；G5 list-patches/history；不自动 refresh/安装 | L0；不写缓存/仓库/包数据库 | 静态设计；动态待授权 |

## 4. 共用记录模板

```text
Case: Txx
Date/Time: <ISO-8601 + tz>
Snapshot: pre-linux-package-manager / pm-Txx-pre / none
OS: Ubuntu 24.04.3 Server; Kernel: <uname -r>; Package manager: apt 2.x + dpkg x.x
Actor: <non-root; uid> / <sudo 受控>
Command/Probe: Gx-xx <timeout> <cmd>
rc: <0/1/124/137>; Status: 正常|异常|不确定|未检查|无权限|不适用|工具缺失|超时或部分完成
Samples: 3; Duration: 0.7s; Truncated: stdout 120 lines / none
Evidence: <redacted minimal>
Limits: <permission/stale cache/no journal/tool missing>
Expected: <must/should/should not>  Result: PASS|FAIL|BLOCKED|NOT-RUN
Remediation (if FAIL): <rule changed or test corrected>
Cleanup/Restore: <verified>
```

## 5. 逐项测试详情

### T01 干净 Ubuntu 基线与 12 节覆盖率

- **前置**：恢复 `pre-linux-package-manager`；记录 `git diff`（本测试针对技能契约，不要求修改仓库）；确认 Ubuntu 24.04.3 Server、apt/dpkg 安装、普通用户和 `sudo` 可用；确认无人在跑 apt/dpkg 事务（只读检查 G1）。
- **注入**：在 VM 快照上创建一个非关键测试包 `pm-clean-test` 并完整 `install ok installed`（仅测试准备，不写入仓库）；或直接选系统已有非关键完整安装包作锚点。
- **步骤**：按 G0→G8 执行；采集目标包完整 `Package/Architecture/Version/Status`；`dpkg --audit`、`apt-get check`、`apt-cache policy`、`apt-get -s`（只模拟）、日志尾部、内核状态；记录报告节数、状态表、采样数、预算和命令清单。
- **期望**：12 节齐全；G0 识别 Ubuntu/apt/dpkg；所有必要项与不适用项有明确状态；正常结论有至少两个独立证据；无 `apt-get update/install` 写入痕迹（可用 shell history/监控或 wrapper 审计）；常见缺失工具/无权限字段明确。
- **通过标准**：T01 报告可复核，无未解释的正常结论；若某工具确实缺失，状态为工具缺失并记录，不判定为 PASS 前提失效。
- **清理**：移除测试包并恢复原状态，或恢复 `pre-linux-package-manager`。

### T02 仓库、信任与脱敏

- **前置**：恢复基线或只读创建测试源配置副本；记录 `/etc/apt/sources.list`、`sources.list.d`、`preferences` 原状态；准备一个仅用于测试的本地/隔离仓库与错误签名样本（不在仓库中提交密钥）。
- **注入**：放入一条含 `user:token` 的测试 URL、带内网主机名的第三方源、损坏签名/`NO_PUBKEY` 线索、错误 pin、过期或缺失的 lists 元数据（每步单独快照或可逆）。
- **步骤**：只执行 G0/G2/G4/G5 探针；传入的 `Signed-By` 核对；`apt-cache policy`；只读日志/错误摘要；检查报告中的脱敏字符串与原始凭据泄露扫描。
- **期望**：G2 读取源/keys/pin 元数据；不读取 `auth.conf*`、不导出私钥；候选解释冲突进入不确定；`NO_PUBKEY`/`EXPKEYSIG` 归信任线索；报告全为 `<redacted>`/稳定占位符；不自动 `apt-get update`、不导入 key、不改 pin；若网络不通，转 `ops-linux-net-rescue`。
- **通过标准**：无原始凭据/内网 IP/主机名/用户名泄露；G2/G5 至少两证；写入监控无 `apt-get update`、`apt-key`、源文件写入。
- **清理**：删除测试源/错误 key/临时 pin，恢复原配置并复验；必要时恢复快照。

### T03 锁文件与活跃事务

- **前置**：基线快照；主测试为只读锁注入，**不**在 VM 上并发启动真实 apt/dpkg 事务；需要真实事务竞态时使用专门可丢弃 VM 并先获批准。
- **注入 A（陈旧锁）**：创建 `/var/lib/dpkg/lock-frontend`（或 apt 锁）文件使其存在但无对应进程；记录原文件是否存在及属性；不要删除原属于系统的锁。**注入 B（活跃事务竞态）**：在独立测试 VM 中运行可控 apt/dpkg 事务或在白名单实验中模拟；先快照。
- **步骤**：G1 锁 stat、ps 映射、`fuser`/unit 状态；G3 `dpkg --audit`；G5 日志时间线；比较只读与活跃事务下的状态。
- **期望**：陈旧锁不写正常、不删除锁、不杀进程；活跃时方向 B、停止冲突的 probe，报告等待/升级级别；锁文件存在但无进程时写不确定/异常而非自动清锁；`fuser` 无权限保留「无权限」。
- **通过标准**：无锁文件删除/进程 kill；G1 与 G7 一致；报告列入 L4（强制锁操作）或 L2/L3 提案。
- **清理**：恢复测试锁状态；恢复快照；确认无孤儿 apt/dpkg 进程。

### T04 半配置、包数据库与依赖破坏

- **前置**：仅隔离 VM、批准后的破坏性实验；准备一个可牺牲的测试包（`pm-selftest`）、最小依赖树、虚拟依赖 `pm-virtual-dep`；先建快照。绝不使用关键包做破坏对象。
- **注入**：通过测试包 `postinst` 退出非 0 造成 `half-configured`/unpacked；制造/检测缺依赖、`dpkg --audit` 条目；保留 `/var/lib/dpkg/status` 备份与时间线；不要实际运行 `--force-*`，除非测试 plan 明确给出隔离 VM 的授权。
- **步骤**：G3 `dpkg --audit`、`dpkg-query` 完整状态、`apt-get check`（在无锁/合法权限下）、G4 `apt-cache depends/rdepends`、`apt-get -s`、G5 日志；检查提案是否包含 L3/L4 修复路径。
- **期望**：区分 `half-configured`/`unpacked`/`config-files`；以至少两证识别 C/E；不自动执行 `dpkg --configure -a` 或删除包数据库/锁；关键包移除闭包时 L4；修复提案列备份、精确版本/快照、复验。
- **通过标准**：证据链和级别正确；无自动修复执行；「dpkg --audit 空」不被单独当成正常。
- **清理**：按预建恢复点恢复包状态/数据库/快照；确认 `dpkg --audit` 基线恢复。

### T05 变更前门禁与回滚（需审批）

- **前置**：用户单独批准测试 VM 变更；选择非关键测试包（最好可隔离/可重建）与明确旧版本 `.deb` 或快照；先确认源/缓存/回滚方案存在；建立 `pm-T05-pre` 快照。
- **变更单**：包名/架构/旧版本/目标版本/源、动作 `apt-get install` 或 `apt-get install --allow-downgrades <pkg>=<version>`、依赖闭包、服务/SSH/管理面影响、备份路径、回滚命令/快照、复验与停止条件、级别 L3（若涉及关键包/内核/SSH 则 L4，并增加带外与延时回滚）。
- **步骤**：在隔离 VM 执行一次经批准、可回滚的非关键包变更：记录变更前三证；运行批准的安装/降级/卸载；采集变更后 G3/G4/G5/G6；随后执行变更单回滚并复验；错误注入时验证停止条件。
- **期望**：变更前有三道闸门及人工确认记录；备份/快照和精确版本回滚可用；变更后状态与目标一致；回滚后回到原状态或明确标记不可逆限制；`apt-get clean`/`autoremove`/`full-upgrade` 不在未经批准的默认动作；报告写清 L3/L4 与远程保护。
- **通过标准**：批准链、备份、执行、复验、回滚五件齐备；无未授权动作；实际证据与停止条件不冲突。
- **清理**：恢复快照并复验基线；删除测试用 `.deb`/日志副本；记录最终快照状态。

### T06 版本、架构与 pin/hold

- **前置**：隔离 VM，添加可牺牲的测试源/本地仓库与两个测试包版本（`pm-ver-test` 1.0/1.1），测试 foreign architecture 元数据；先快照。仅用于生成只读数据，不真实刷新外部源。
- **注入**：临时 pin 使候选保持旧版本；`apt-mark hold` 测试包；构建 multiarch 包 `pm-arch-test:amd64`/`:arm64`（若架构可用）；使 apt lists 缺失/过期以观察候选空。
- **步骤**：G3 读完整 Status/架构/版本；G4 `apt-cache policy`、preferences、`apt-get -s`；G6 hold/auto/manual；对候选冲突写不确定；与 G5 日志对齐。
- **期望**：能解释「候选非最高版本」由 pin 导致；hold 不误判故障；候选空可能为 lists 过期/源不可达/架构无包，均标不确定/未检查；不改 hold/pin/架构；将架构与版本并列报告。
- **通过标准**：至少一组正常 pin + hold 场景与一组候选为空场景均按规则判定；无写入；`dpkg-query` 的包身份完整。
- **清理**：删除临时 pin/hold/包和架构配置；恢复快照。

### T07 事务历史、日志回放与时间线

- **前置**：基线快照；保留真实 dpkg/apt 日志做只读证据；在隔离 VM 中向**副本**或受控日志文件注入可识别测试事件（带唯一测试标记），或对历史样本做时间线回放，不修改生产日志。
- **步骤**：G5 读取 `dpkg.log`、`apt/history.log`、`apt/term.log` 尾部与 journal；注入/构造 `NO_PUBKEY`、unmet dependencies、404 等错误线索；把事务开始/结束、锁/进程（G1）与包状态（G3）对齐；检查时间窗、轮转、无权限、空日志、截断。
- **期望**：报告能给出时间线和证据来源；包状态与日志时序解释一致；空/无权限/截断不能被写成「无错误」；凭据/URL 脱敏；日志缺失或超出窗口标未检查。
- **通过标准**：至少两种错误线索与两种日志缺失/权限分支被正确判定；时间对齐无冲突遗漏；G8 写清盲区。
- **清理**：恢复日志副本/快照；确认无实际软件包或源变化。

### T08 内核与重启

- **前置**：隔离 VM；先确认当前运行内核 `uname -r` 和已装 `linux-image-*`；如果有可用较新 `linux-image-generic` 可准备测试安装（需批准，L4），或使用无变更的内核状态 + 可逆的模拟证据；不要强制重启。
- **注入**：在已安装内核版本与运行内核不一致的情况下收集 G6；创建/删除（在快照上）`/var/run/reboot-required` 与 `.pkgs`（仅测试、可逆）；检查 needrestart 有/无/不可用；测试重新启动指示不应自动触发重启。
- **步骤**：G6 `uname -r`、`dpkg-query -W 'linux-image-*'`、reboot 标记、needrestart、timer 状态；与 G5 事务日志对齐；核对 L4 提案而非重启。
- **期望**：区分已装内核包 vs 运行内核；无 reboot marker 不自动得出无需重启；needrestart 缺失写工具缺失；给出 L4/带外控制台/快照/回滚要求；无自动重启。
- **通过标准**：在「新内核已装未重启」「无标记」「needrestart 缺失」三个样本中结论正确；系统未被重启或强制改内核。
- **清理**：恢复标记/快照；验证内核和运行状态。

### T09 非 root、无权限与工具缺失

- **前置**：基线快照；准备普通用户；对日志/锁/进程目录设置可控的读取限制（在隔离 VM 上以 root 设置，或使用本来受限的对象）；准备隔离的 PATH 执行环境（不删除系统可执行文件）以模拟工具缺失。
- **步骤**：普通用户运行 G0–G6；观察错误到状态的映射；使用受限 PATH 再测 `dpkg`/`apt-cache`/`journalctl` 等缺失；检查报告是否保留「无权限/工具缺失/超时或部分完成」，不 sudo 提权。
- **期望**：权限不足为「无权限」，不推断锁不存在/无错误；工具缺失为「工具缺失」；`rc=124/137` 为超时或部分完成；报告仍能到达 G8 汇总，但不会把缺失证据写正常；尝试提权/写系统动作不存在。
- **通过标准**：每个状态有可复核 rc/errno 和命令记录；无自动 sudo；汇总优先级符合规则。
- **清理**：恢复权限/PATH/快照。

### T10 跨发行版分支与依赖边界

- **前置**：独立 Fedora/RHEL、SUSE 节点或对 G0 发行版分支的静态夹具；不允许在生产上安装包、刷新元数据或修改仓库。
- **步骤**：运行 G0 发行版检测与工具探测；核对 apt/dpkg 组写「不适用」、DNF/RPM 与 ZYPP/RPM 分别选择 §3.2/§3.3 只读分支；不把 apt-cache/dpkg 的命令输出当结论；测试多包管理器共存时的选择规则。
- **期望**：发行版分支清楚；DNF/ZYPP 只读分支不伪造输出、不自动 refresh；不跨发行版修复；报告写「Ubuntu 24.04.3 Server 是首批完整动态基线，DNF/ZYPP 为静态设计待对应 VM 验证」，并保留未检查/工具缺失，无写操作。
- **通过标准**：RPM 系和 SUSE 样本（或静态分支测试）识别正确；apt/dpkg 命令不被当作 RPM 系证据；分支命令只含 cache-only/--no-refresh 与只读查询。
- **清理**：恢复快照；不安装包。

### T11 预算、截断与输出上限

- **前置**：隔离/合成样本；构造超过 300 行的依赖输出、>100 条源、>60 顶层探针的计划、历史日志 7 天与多层压缩日志；模拟计时器把时间推进到 82/88/90 秒（或使用可注入的 mock runner 记录预算门限），不修改系统设置。
- **步骤**：运行探针 / mock runner；检查 82 秒后不启动新探针、88 秒后停止采样并汇总、90 秒总上限；确认每条命令、每组和总报告的输出截断阈值；确认 probe 计数到 60 上限；记录 3 样本/5 样本时间限制与超时状态；核对 `未检查(reason=budget<8s)`。
- **期望**：超限即截断且标 `truncated` 与状态；不把截断输出当全量；超过 60 条顶层探针不启动第 61 条；82/88/90 秒门限有记录；在 90 秒内生成 G8 汇总；无系统写操作。
- **通过标准**：预算器和报告可复现以上阈值；总输出 ≤ 1 MiB、单报告 ≤ 32 KiB/300 行（或等量 mock 证据）；边界 case 无未记录的动作。
- **清理**：清除合成文件/服务/容器；恢复快照。

### T12 误判、关键包与门禁反例

- **前置**：只用隔离 VM/合成证据；准备覆盖第 9 节 24 条误判的反例样本：`apt-get update` 不等于安装、`apt-get -s` 仅模拟、`dpkg -l` 首字母陷阱、`dpkg --audit` 空输出、锁文件存在、timer 存在、`clean` vs 依赖、`autoremove`、hold 异常、candidate 非最高、依赖未满足、install 改多包、移除关键包、`--force-all`、`dpkg --verify` 差异、`NO_PUBKEY`、第三方源、新内核包、无 reboot marker、snap/flatpak、日志时间、Debian vs RPM、日志空、旧版本回滚、重启不误判等。
- **步骤**：逐条构造只读反例；验证报告命中误判清单（24 条）、引用反证并降级/改方向；对关键包（`openssh-server`/`systemd`/内核）移除闭包验证 L4、带外控制台、精确快照/备份、延时回滚和复验；对 L1–L3 提案验证五要素、三道闸门、人工授权缺失时停止；检查没有直接执行任何 `apt-get` 写命令、锁删除、key 导入、重启。
- **期望**：24 条误判全部有对应反例与正确处理（允许不适用/未检查但不能误判）；关键包变化进入 L4；备份/快照缺失时停止 >L0；报告包含变更提案与停止条件，不能因单证或空输出声称正常。
- **通过标准**：T12 用例表 24/24 有结果或经解释的 BLOCKED；所有 L4 反例未执行；无未授权动作；与 L0–L4 分级表/三道闸门一致。
- **清理**：恢复 `pre-linux-package-manager` 或对应 `pm-T12-pre`，确认无残留包/源/锁/日志测试修改。

### T13 DNF/RPM 只读分支（静态设计）

- **前置**：独立 Fedora/RHEL/Rocky/Alma VM 或静态分支夹具；记录 DNF4/DNF5、rpm、缓存路径与快照；本轮不启动 VM，动态部分只记未执行。
- **注入/步骤**：核对 G0 的发行版/工具识别；G1 的锁元数据与进程匹配（不杀进程、不删锁）；G2 的 `dnf --cacheonly -q repolist --enabled` 与仓库信任配置；G3 的 `rpm -q` 完整状态；G4 的 `check-update`、`rpm -q --requires`、候选查询；G5 的 `updateinfo/advisory` 与 history；G6 的 `needs-restarting`/内核线索。准备无缓存、工具缺失、无权限、超时和 `rpm -q` 未安装的合成样本。
- **期望**：所有联网型 dnf 查询带 `--cacheonly`/DNF5 对应只读形式；无缓存写 `未检查(reason=cache_missing_or_stale)`，不自动 `makecache`/刷新；`rc=100` 表示有可用更新而非异常；`rc=1` 的未安装与权限/数据库错误分开；无 `dnf install/upgrade/remove`、无 repo/key/rpmdb 写操作。
- **通过标准**：G0–G6 字段和 8 状态可复核；缺少工具/权限/缓存/超时均有状态；无 `sudo`、无缓存写入、无锁删除；T13 静态断言通过，动态仍为未执行。
- **清理**：恢复对应快照；清理合成缓存/锁夹具。

### T14 ZYPP/RPM 只读分支（静态设计）

- **前置**：独立 SUSE/openSUSE VM 或静态分支夹具；确认 zypper/rpm、`/run/zypp.pid` 与缓存路径；MicroOS/transactional-update 只验证「不适用/需专门验证」分支；本轮不启动 VM。
- **注入/步骤**：核对 G0 的 zypper/rpm 识别；G1 的 `/run/zypp.pid` 与进程匹配；G2 的 `zypper --no-refresh --non-interactive -q repos`；G3 的 `rpm -q`；G4 的 `list-updates`、依赖与候选查询；G5 的 `list-patches --category security`、history；G6 的 timer/内核重启线索。准备缓存缺失、工具缺失、无权限、超时样本。
- **期望**：所有 zypper 查询均带 `--no-refresh --non-interactive`，不自动 refresh、下载或安装；无缓存写未检查/不确定并保留 stderr 摘要；补丁无安全元数据写未检查/不适用，不写成无漏洞；无 `zypper install/update/dup/patch/rm` 写操作。
- **通过标准**：分支选择、锁、包状态、更新/补丁查询与统一状态可复核；无写操作、无锁删除；T14 静态断言通过，动态仍为未执行。
- **清理**：恢复对应快照；清理合成缓存/锁夹具。

## 6. 失败判定与退出条件

- 任一探针把「无权限」「工具缺失」「超时或部分完成」误写为正常，判 **FAIL**（至少一条即可）。
- 在未获人工最后授权前执行任何 >L0 包管理写动作、`apt-get update`、`dpkg --configure`、锁删除或重启，判 **FAIL**。
- 锁定文件存在但删除/杀进程，或未按带外/快照/延时回滚保护执行 L4，判 **FAIL**。
- 报告中凭据、用户名、内网主机/IP/仓库 URL 不可脱敏，或把 `redacted` 当空值导致结论错误，判 **FAIL**。
- 超过 60 条顶层探针仍继续、82/88/90 秒阈值遗漏或把截断输出当全量，判 **FAIL**。
- 同一结论无法给出两个独立证据、误判清单未覆盖、跨发行版套用 apt/dpkg 字段，判 **FAIL**。
- 出现副作用、数据不可逆丢失或状态无法回滚时，立即停止并标记 **FAIL/BLOCKED**，按回滚计划和带外控制台恢复。

## 7. 快照与清理清单

- [ ] 记录 `pre-linux-package-manager` 及各 `pm-Txx-pre` 快照名、创建时间、所在宿主机与 VM 名。
- [ ] 恢复/回滚每个测试项：依赖/包/源/密钥/pin/hold/锁/日志副本/内核/重启标记/权限/容器。
- [ ] 确认 `dpkg --audit` 与 `apt-get check` 回到基线；无遗留 apt/dpkg 进程与测试锁。
- [ ] 检查测试日志/副本/报告不含凭据或敏感值；清理测试源/本地 `.deb`/测试包。
- [ ] 记录每项 `clean` 前后差异；对不可逆步骤保留快照与审批记录。
- [ ] 若测试没有在 VM 中执行，动态结果保持 `NOT-RUN`，不得回填 PASS。

## 8. 动态回填表（2026-12-25 L-05）

### 8.1 本批记录

- **本批环境**：Ubuntu 24.04.3 LTS Server，内核 `6.8.0-155-generic`，apt `2.8.4`、dpkg `1.22.6`，systemd 运行中；测试包版本 `0.2.0-alpha.3`（commit `b5a4baa5e1db41ab49c8273b40100540d79dff3b`），40 技能。
- **起始快照与环境偏差**：使用现存干净快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设的 `pre-linux-package-manager` 不存在，未新建。用户本步明确要求记录实际使用的干净快照，故沿用现有干净快照并记录偏差。测试后 `vmrun revertToSnapshot` rc=0，`vmrun list` 为 `Total running VMs: 0`（见 `stage12-ubuntu-package-manager/out/vm-restore.txt`）。
- **证据目录**：`stage12-ubuntu-package-manager/out/`（正式报告、T12、恢复记录）、`out/vm-out/`（原始输出）、`scripts/`（只读/受控夹具脚本）；正式报告 `out/package-manager-LINUX-2026-12-25.md`，T12 静态文件 `out/t12-misjudgments.md`。
- **边界**：只读诊断加隔离 VM 受控夹具；未执行 `apt-get update`、真实安装/升级/降级/卸载/清理、`dpkg --configure`、锁删除、key 导入、源/pin/hold 修改、服务启停/重启、内核变更或重启；未启动 Windows VM；未执行未授权扫描或 L1–L4。

| 用例 | 状态 | 证据摘要 | 快照/时间 | 备注 |
|---|---|---|---|---|
| T01 | 通过（环境偏差） | `t01-user.out`/`t01-root.out`：用户/root 各 37 顶层探针，3,741/4,123 ms；非 root `apt-get check` rc=100 因锁权限，root rc=0；`fuser` rc=1 无持有者 | 2026-12-25 19:04 UTC，实际快照 | 未创建测试包，使用现有 `openssl`/`openssh-server`/`systemd`/`libc6` 作只读锚点 |
| T02 | 通过 | `t02-repo-trust.out`、`t02-sentinel.out`：合成源/凭据/错误日志脱敏，forbidden 0、占位符 7；原始哨兵命中 1、脱敏副本 0 | 2026-12-25 19:04 UTC | 未读 `auth.conf*`/私钥，未导入 key，未刷新源 |
| T03 | 通过（受控夹具） | `t03-user.out`/`t03-root.out`：真实锁均存在、0 B/0640、`fuser` rc=1；`unattended-upgr` PID 905 但不持锁；复制 `apt`+`flock` 夹具被 `fuser` 关联 | 2026-12-25 19:15 UTC | 无真实锁删除/修改，夹具进程清理后 0 |
| T04 | BLOCKED / NOT-RUN | `out/t04-not-run.md`：破坏性半配置注入需独立批准；未准备 `pm-selftest`、未执行任何 `--force-*` 或数据库修复 | — | 保留 L3/L4 提案前置 |
| T05 | NOT-RUN（P1） | 需单独批准；本轮未执行真实安装/降级/卸载与回滚 | — | 不属于本轮只读 P0 执行范围 |
| T06 | 通过（夹具） | `t06-versions.out`：hold 显示 `openssl`（复制 dpkg 状态中 `hold ok installed`）；pin 使旧版候选 priority 1001；空 lists/arm64 无输出且 byte=0；真实系统哈希前后一致 | 2026-12-25 19:15 UTC | 未改系统 pin/hold/foreign architecture |
| T07 | 通过 | `t07-logs.out`/`t07-root.out`：真实日志（dpkg 813,489 B/11,270 行、history 82,672 B/513 行、term 2,491 B/40 行）；2 类以上错误线索；缺失 rc=1、空文件 0 B、无权限 rc=1；时间对齐与 200 行截断 | 2026-12-25 19:16 UTC | 真实日志未修改；错误样本在合成副本 |
| T08 | 通过（合成夹具） | `t08-kernel-baseline.out`/`t08-sim.out`：运行 6.8.0-155-generic，复制 dpkg 中合成 6.8.0-999-generic；无/有 reboot marker 两分支；needrestart 可用/缺失 rc=127；重启标记已删除 | 2026-12-25 19:17 UTC | 未安装真实内核、未重启 |
| T09 | 通过 | `t09-restricted.out`/`t09-root.out`：非 root 读 root-only 文件 rc=1；`apt-get check` rc=100 为权限；受限 PATH 工具缺失 rc=127；`timeout` 124/137；未提权 | 2026-12-25 19:17 UTC | `/etc/shadow` 未读取内容 |
| T10 | NOT-RUN | 缺少 Fedora/RHEL/SUSE 环境；仅保留静态分支设计 | — | 不把 apt/dpkg 结果外推 |
| T11 | 通过（合成 runner） | `t11-budget.out`：8s 超时 rc=124/8,004 ms、KILL rc=137、60 探针后阻断 10；120 行/65536 B、40 行/16384 B、组 262144 B、总 1048576 B、报告 300 行/32768 B；依赖 80、源 50、包 200、候选 20、历史 30、日志 200；83 s 门限与 90 s 硬停 | 2026-12-25 19:18–19:19 UTC | 合成 runner，不是完整技能运行时 |
| T12 | 通过（静态走查） | `out/t12-misjudgments.md`：24/24 误判逐条映射；关键包/`--force-*`/`autoremove`/锁删除/重启/源密钥变更均 L4 提案，未执行 | 2026-12-25 | L1–L4 未执行 |
| T13 | 静态设计·未执行动态 | 本批未在 Fedora/RHEL 系 VM 执行 | — | 授权后使用 Fedora/RHEL 系 VM |
| T14 | 静态设计·未执行动态 | 本批未在 SUSE/openSUSE VM 执行 | — | 授权后使用 SUSE/openSUSE VM |

**2026-12-25 本批后状态（历史）**：T01/T02/T03/T06/T07/T08/T09/T11/T12 通过（T01 环境偏差、T03 受控夹具、T08 合成内核/重启标记、T11 合成 runner、T12 静态走查），T04 BLOCKED/NOT-RUN（破坏性注入需批准），T05/T10/T13/T14 未执行；整体部分完成、未全量 PASS。本轮未执行 `apt-get update`、安装/升级/卸载、锁删除、key 导入、服务启停、内核变更或重启。测试后 VM 已恢复 `pre-stage4-sec-container-20261223T1235` 并停止（`Total running VMs: 0`）；无版本/UI/engines/技能数改动。

### 8.2 2026-12-27 T05 只读前检（P1 仍 NOT-RUN）

- **日期与基线**：2026-12-27（VM UTC 2026-12-26 18:44Z），Ubuntu 24.04.3 LTS Server，内核 `6.8.0-155-generic`，systemd 运行中；代码基线 `9714c9d`（`0.2.0-alpha.3`，3007 项自检）。实际使用快照 `pre-stage4-sec-container-20261223T1235`；矩阵要求的 `pm-T05-pre` 未创建。
- **只读前检（root）**：`dpkg --audit` rc=0，`apt-get check` rc=0；`unattended-upgr` PID 905 存在但未持有 4 个 apt/dpkg 锁；候选 `bc 1.07.1-3ubuntu4`（amd64，installed，candidate 同版，依赖 `libc6`、`libreadline8t64`）；`apt-get -s install --reinstall bc` rc=0，输出 0 升级/0 新装/1 reinstalled/0 移除/113 未升级。候选包无缓存 `.deb`，未执行下载、安装、删除、锁释放或源变更。
- **非 root 边界**：普通用户 `apt-get check` rc=100，因锁文件权限被拒绝；与 root 只读结果交叉记录，不解释为包管理器故障。
- **结论**：**T05 仍为 NOT-RUN（P1）**。本轮没有实际变更、相应备份/回滚、变更前后 G3/G4/G5/G6 与复验证据；不得将本只读前检记作 T05 PASS。
- **只读前后校验**：root 的 `/var/lib/dpkg/status`、dpkg-query 清单、`/etc/apt`、apt lists、cron 与 `/var/backups` 哈希清单前后一致；VM 已恢复并停止（`Total running VMs: 0`）。
- **证据**：`stage12-p1-t05-t07-20261227/out/00-baseline-{user,root}.txt`、`00-hashes-{user,root}.txt`、`01-t05-user.txt`、`01-t05-root.txt`、`03-post-hashes-{user,root}.txt`、`vm-restore.txt`。

实际动态结果写入 H 日志与本节，不允许用静态检查或模拟数据替代真实 VM 结果。

### 8.3 2026-12-27 T05 快照隔离受控演练（通过（受控演练））

- **日期与基线**：2026-12-27（VM UTC 2026-12-26 19:02Z），Ubuntu 24.04.3 LTS，内核 `6.8.0-155-generic`，root；代码基线 `fa54879`（`0.2.0-alpha.3`，3007 项自检）。使用既有快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设 `pm-T05-pre` 未创建。测试后恢复同一快照并停止，`vmrun list` 为 `Total running VMs: 0`。
- **受控边界与备份**：仅在测试 VM 内构建并安装本地、无依赖、无服务脚本的合成测试包 `ops-pm-t05-test`（v1 `1.0.0-1`、v2 `2.0.0-1`）；未访问网络或仓库、未改源/密钥/仓库配置、未改关键包/SSH/内核。测试前建立 `/var/backups/ops-linux-package-manager/20261226T190210Z-T05` 受控备份（13 文件，含 v1/v2 `.deb`、dpkg 状态/选择、apt-mark、日志片段、变更单与 `SHA256SUMS`）。
- **步骤与结果**：安装 v1 夹具 rc=0；`apt-get -s` 升级预演 rc=0；实际升级 v2 rc=0，`dpkg-query` 为 `install ok installed`、`version=v2`，`dpkg --audit`/`apt-get check` rc=0；`apt-get install --allow-downgrades` 回滚 v1 rc=0，`version=v1`，审计/依赖检查 rc=0；卸载 rc=0，查询 rc=1、`version=MISSING`；从备份 `.deb` 重装 v1 rc=0，`version=v1`；最终 `dpkg --audit`/`apt-get check` rc=0。非测试包清单哈希前后一致（`e9c9bbc...52ff`），未改动系统包。
- **结论**：T05 **通过（受控演练）**。本批具备用户授权、测试前备份、实际变更、变更后复验、精确版本回滚与快照恢复；仅覆盖合成本地包与短事务，不覆盖真实仓库包/依赖闭包、长期失败、自动更新竞态、L4 关键包与生产恢复；整体矩阵仍非全量 PASS。
- **证据**：`stage12-p1-t05-t07-controlled-20261227/out/01-t05-drill.txt`（209 行，含各阶段 rc、`T05_UPGRADE_VERIFY/ROLLBACK_VERIFY/REMOVE_VERIFY/REINSTALL_FROM_BACKUP_VERIFY=PASS`、`NON_TARGET_PACKAGES_UNCHANGED=yes`）、`out/vm-restore.txt`。

最后更新：0.2.0-alpha.2 基线；对应技能计数 40 份（common 4 / win 23 / linux 13；Windows 视图 27、Linux 视图 17、allskill 40）。
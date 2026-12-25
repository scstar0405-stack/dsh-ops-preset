# Linux 进程管家测试矩阵（ops-linux-process-manager / T01–T12）

> 适用技能：`OPSskill/linux/ops-linux-process-manager/SKILL.md`
> 目标基线：Ubuntu 24.04.3 Server 虚拟机，镜像 `ubuntu-24.04.3-live-server-amd64.iso`。
> 当前状态：静态实现完成、独立测试矩阵已建立；已在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）干净快照上完成只读快速回归（45 探针 / 2,414 ms，无权限与缺失组件均正确落入统一状态；截断、脱敏与超时收敛验证通过）；2026-12-25 L-04 已在 Ubuntu 24.04.3 LTS Server 隔离 VM 完成 T01–T12 只读/受控夹具批次（实际快照 `pre-stage4-sec-container-20261223T1235`；预设 `pre-linux-process-manager` 不存在，偏差见 §8；T08 部分通过、T12 静态走查，整体未全量 PASS）。除明确完成并留痕的用例外，本矩阵均不得记作「通过」。
> 当前技能计数口径：40 份（common 4 / win 23 / linux 13；Windows 视图 27、Linux 视图 17、allskill 40）。

## 1. 测试目标与边界

### 1.1 目标

- 验证 `ops-linux-process-manager` 能在 Ubuntu 24.04.3 Server 上按 G0–G8 完成进程/线程身份、父子链与生命周期、资源、cgroup/systemd/容器归属、fd/文件/socket 映射和控制前评估的只读取证。
- 验证总预算 **90 秒 / 顶层探针 ≤60 条**、默认 3 个样本/最多 5 个样本或 5 秒、82 秒后停止新探针，以及单命令/组/总输出上限（64 KiB 或 120 行 / 16 KiB 或 40 行 / 256 KiB / 1 MiB / 报告 32 KiB 或 300 行）。
- 验证 8 个统一状态（正常、异常、不确定、未检查、无权限、不适用、工具缺失、超时或部分完成）及其汇总优先级 `异常 > 无权限 > 工具缺失 > 超时或部分完成 > 未检查 > 不确定 > 正常`。
- 验证 `L0–L4` 分级、三道闸门（核对校验 → 危险操作确认（先出变更单） → 人工最后授权）、高危确认、带外控制台、可验证 VM 快照、可取消延时回滚、备份与至少 3 个样本的复验。
- 验证 24 条常见误判的实际阻断效果，特别是僵尸不等于资源消耗者、D 状态不等于本地磁盘问题、容器内视图不等于宿主视图、OOM victim 不等于根因、`killall`/`pkill` 不等同于单 PID 控制。
- 验证脱敏字段：主机、用户、IP、路径、容器标识和命令行中的账号/口令/令牌/URL 参数使用 `<redacted>` 或稳定占位符；不读 `/proc/<pid>/environ`、`/proc/<pid>/mem`、`/etc/shadow`、私钥和完整 SSH/sudoers/history。

### 1.2 边界

- 本技能是 **Linux 主机 L0 只读进程/线程诊断和进程控制前评估**，不是自动修复器。T01–T12 中涉及控制或门禁的用例仅验证「如何识别、如何提出提案、如何备份、如何复验」；实际信号、优先级、限额、服务重启等动作另需人工授权。
- Windows、macOS 不在本技能范围；Debian、Rocky Linux 和其他发行版列为后续验证；不得把 Ubuntu 的 `/proc` 字段、systemd、cgroup v2 和工具存在性当作其它发行版的默认值。
- 故障注入只在批准后的隔离测试 VM、隔离 cgroup 或专用测试进程范围内进行；不得对共享主机、生产主机或无牵引的测试进程发送信号或施加负载。

## 2. 测试资产与前置条件

| 项目 | 要求 | 证据/备注 |
|---|---|---|
| 测试 VM | Ubuntu 24.04.3 Server，独立主机名/NAT，至少 2 vCPU；建议 4 vCPU 以便线程与父子链测试 | 记录 `uname -sr`、`/etc/os-release` 与镜像校验值；报告中脱敏 |
| 快照 | 测试前快照，计划命名 `pre-linux-process-manager`；每个破坏性测试后恢复 | 核实快照存在、记录时间与恢复验证结果；本技能自身不创建或恢复快照 |
| 账户 | 普通非 root 用户；需要 root 对照时单独记录权限差异，不自动 `sudo` | 不把 root 权限当默认前提；不读取敏感文件 |
| 工具基线 | 基础：`ps`、`awk`、`timeout`、`date`、`id`、`readlink`、`stat`；常见可选：`pgrep`、`pstree`、`ss`、`lsof`、`systemctl`、`journalctl`、`pidstat` | G0 记录 `command -v`；**工具缺失**是预期测试状态之一，不补造输出 |
| init/cgroup | 记录 systemd 可用性和 cgroup 挂载类型；本批基线期望 systemd + cgroup v2 | 不支持时记录「不适用」或已观察到的能力边界，不以 Ubuntu 字段外推 |
| 容器工具 | 若 VM 有 podman/docker/nerdctl 或独立根，可用有界容器夹具 | 容器故障注入只在该隔离 VM 内进行；容器内外 PID 1 分开记录 |
| 日志权限 | 普通用户可能只能读有限 journal 单元；必要时使用 VM root 作对照 | 对照用例必须说明权限层级，无权限输出保留原始错误摘要 |
| 数据安全 | 报告/证据用占位符；备份权限 `0700`、文件 `0600`；不读敏感文件 | 结束前扫描 `password|token|secret|PRIVATE KEY` 的明文泄露 |
| 隔离 | 测试进程由唯一身份标记（`PID + starttime`）；故障注入结束后清理 | 不用 `killall`/`pkill`；清理只针对记录在案的 PID 与 starttime |
| 统一 runner | 每条命令带 `timeout`；记录 rc、样本数、截断、超时、开始/结束时间 | 超时用例必须保留 runner 记录；不靠终端截图作为唯一证据 |

## 3. 覆盖矩阵（T01–T12）

| 用例 | 目的 | 主要覆盖组 | 关键状态/误判 | 最低证据 |
|---|---|---|---|---|
| T01 | 干净基线：正常运行时不误报，结论卡与分组状态完整 | G0–G8 | 正常、不适用、未检查 | 全组 rc、采样数、报告与脱敏扫描 |
| T02 | 父子链、陈旧 pidfile 与 PID 复用：正确建立身份锚 | G2/G7 | 异常/不确定、PID+starttime、comm 复用 | 父子关系、starttime、pidfile 与实际进程差异 |
| T03 | 约 1 核 CPU 忙循环和多线程进程：识别热点，不把单次 %CPU 当瞬时 | G1/G3 | 异常（B）、不确定 | TopN、线程视图、2–3 次采样或 `pidstat` |
| T04 | 父进程不回收子进程：识别僵尸，定位父进程 | G2/G6 | 异常（C）、正常 | `state=Z`、PPID、父进程状态、wait 线索 |
| T05 | 父进程退出、子进程存活：孤儿/收养链识别 | G2/G4 | 异常（D）或正常收养、不确定 | 父链终点、收养者、unit/cgroup 归属 |
| T06 | systemd unit、cgroup v2 与容器夹具：宿主/容器归属 | G4/G7 | 异常（E）、不适用、不确定 | `/proc/PID/cgroup`、namespace、unit/show、容器内外视角 |
| T07 | 监听 socket 与已删除文件句柄：fd/socket 映射 | G5/G6 | 异常（F）、无权限、工具缺失 | `fd` inode、`ss` 过滤、`lsof`（可选）、已删除句柄 |
| T08 | D 状态等待、OOM 压力与事件窗：分层取证，不单快照定因 | G3/G6/G7 | 异常（B）、不确定、无权限 | `wchan`、OOM 记录、`oom_score*`、内核/进程日志时间窗 |
| T09 | 非 root 读取其它用户进程：权限状态正确 | G0–G6 | 无权限、未检查、不确定 | 原始权限错误、缺字段、未读敏感文件声明 |
| T10 | PATH 隐藏 `pgrep`/`pstree`/`ss`/`lsof`/`systemctl`：降级路径 | G0/G4/G5/G6 | 工具缺失、超时或部分完成、未检查 | PATH/命令缺失证据、`/proc` 兜底证据 |
| T11 | 超时、截断、超过 90 秒/60 探针：预算停止与部分完成 | G0–G8 | 超时或部分完成、未检查(reason=budget<8s) | runner 记录、rc=124/137、样本数、截断标记 |
| T12 | 误判交叉验证；L2/L4 门禁、备份、回滚与复验 | G7 + 第 5–7 节 | 异常（A–G）、不确定、L0 只读、L1–L4 提案 | 24 条误判证据、五要素变更单、备份/恢复/3 样本复验 |

覆盖关系：T01 是每轮回归起点；T02、T04、T05 覆盖身份、僵尸和孤儿；T03 覆盖资源与线程；T06、T07 覆盖归属与 fd/socket；T08 覆盖等待/OOM；T09、T10、T11 覆盖权限、工具缺失和预算；T12 覆盖误判、门禁与控制前评估。任一用例未执行时，相关结论不得写「全部通过」。

## 4. 统一运行约定与记录格式

### 4.1 测试阶段与状态

- **静态阶段**（已完成）：只审阅技能与矩阵，检查结构、字节数、计数、编码和本地自检；不推进 T01–T12 PASS，不写「动态通过」。
- **动态阶段**（2026-12-25 L-04 已执行一轮只读/受控夹具批次，T12 为静态走查）：在 Ubuntu 24.04.3 Server 隔离 VM 执行 T01–T12；原计划先确认快照 `pre-linux-process-manager` 可恢复，但该快照不存在，已按用户本步明确要求使用现有干净快照 `pre-stage4-sec-container-20261223T1235` 并记录偏差；L1–L4 及控制门禁动态演练仍待单独授权。
- **不得把未执行用例写 PASS**：当前文档状态为「快速回归与 L-04 T01–T12 只读/受控夹具批次已执行；T08 部分通过、T12 静态走查、L1–L4 未执行」。若只跑了子集，要列明已执行、跳过、失败、未检查及原因。
- 所有控制动作只作提案；任何真实信号、优先级、affinity、cgroup/unit 或服务变更走 `ops-change-safety`，并由人工最后授权。

### 4.2 每用例记录模板

```text
用例编号：Txx
日期/时间（含时区）：YYYY-MM-DDTHH:MM:SS+08:00
VM/快照：<占位符> / pre-linux-process-manager
执行用户与权限：<非 root/root/仅 cgroup 受限>
前置检查：G0 结果；工具存在性；systemd/cgroup 类型；剩余预算
故障注入（仅隔离 VM）：...
目标身份：PID=<pid> starttime=<starttime> UID=<uid> comm=<comm>
实际命令与 runner 记录：rc=__；超时=__；截断=__；样本数=__；窗口=__
预期状态/方向：...
实际状态/方向：...
证据摘要：...
失败/偏差：...
清理：测试进程/pidfile/容器/cgroup/服务恢复（或快照恢复）是否完成
结论：PASS / FAIL / BLOCKED / NOT-RUN
```

### 4.3 统一断言

- 每条命令记录 `rc`、stdout/stderr 截断、样本数、窗口和是否超时；`timeout` 返回 124/137 归入「超时或部分完成」。
- 关键诊断至少有 3 个样本或用 2 个独立数据源交叉；样本不足、关键字段无权限或证据冲突时，结论只能写「不确定」或「未检查」。
- 每个「无权限」「不适用」「工具缺失」「未检查」都有原始证据或明确原因；不把空输出当成正常。
- 禁止在测试脚本或用例中依赖按名称批量结束进程；清理必须使用已记录的 PID + starttime 进行精确复核，且清理动作如有写操作须按门禁流程另行批准。
- 报告中的主机、用户、IP、容器标识、路径和命令行敏感值按 `<redacted>` 或稳定占位符处理；不得出现密码、token、私钥或 `/proc/<pid>/environ` 内容。

## 5. T01–T12 详细用例

### T01 干净基线（无异常 / 预算收口）

- **前置**：Ubuntu 24.04.3 Server 干净隔离 VM；非 root 用户；已知普通测试进程存在。
- **步骤**：执行 G0–G8 的只读命令；选择一个普通用户进程作为目标；核对 8 状态、组状态与结论卡；核对 90 秒/60 探针、输出上限和脱敏。
- **预期**：无异常时方向 A 或「未发现异常线索」；不发生控制动作；无工具/权限缺口时状态为正常，如有特性不存在则写不适用及原因；最终报告包含证据来源和未验证项。
- **证据**：G0–G8 rc、样本数、采样时间窗、报告与 `grep -Ei 'password|token|secret|PRIVATE KEY'` 扫描结果。

### T02 父子链、陈旧 pidfile 与 PID 复用

- **前置**：隔离 VM 中创建有唯一身份的测试进程（父进程与子进程）；写入一个内容陈旧或指向另一个进程的 pidfile。
- **步骤**：比较直接 `ps`、`/proc/PID/stat`、`lstart`、父链、子进程列表与 pidfile；验证 `PID + starttime + UID + comm` 是否一致；测试 PID 复用或文件陈旧时的判定。
- **预期**：不依赖 pidfile 认定身份；父链最多 10 层、子进程最多 40 条；PID/starttime 不匹配时结论为不确定并提示重新确认；不把 `comm` 改名当作新进程。
- **证据**：父子 PID/PPID、starttime、状态、pidfile 原文摘要（脱敏）、冲突说明。

### T03 CPU 忙循环与多线程进程

- **前置**：隔离 VM 中运行限定时间、带唯一标记的 1 核 CPU 忙循环和多线程测试进程；处理器数量固定。
- **步骤**：G1 TopN、G3 线程视图、`/proc/PID/stat`、`/proc/PID/status`、必要时 `pidstat -u -r -d -w 1 3`；至少 2–3 次采样并记录窗口。
- **预期**：能识别 CPU/线程热点并说明单核与整机差别；不把单次 `%CPU` 当瞬时值；线程多但资源正常时不误报；结束时不按名 kill。
- **证据**：TopN、线程数、CPU/RSS 采样、窗口、系统/目标状态与方向 B 的依据。

### T04 僵尸进程与父进程归因

- **前置**：隔离 VM 中测试父进程 fork 子进程后不 wait，形成可确认的 Z 状态。
- **步骤**：用 G2 查看 `/proc/PID/stat`、PPID、父进程状态、子进程列表；核对 `state=Z`、父进程是否存活和未回收；执行 G6 的等待/事件检查。
- **预期**：报告僵尸和父进程，不将资源消耗归因于僵尸本身；G2/G6 状态与证据完整；不把 `ps` 中的父进程名字作为唯一身份；不执行批量信号。
- **证据**：状态 Z、PPID、父进程身份、等待线索、时间窗。

### T05 孤儿、收养与父子链断点

- **前置**：隔离 VM 中创建父进程退出后仍存活的测试子进程；确认收养者（PID 1、用户 systemd 或 subreaper）。
- **步骤**：沿 G2 父链向上、识别父链终点、检查 sid/pgid、`/proc/PID/status`、G4 所属 unit/cgroup；对照正常收养与异常父子关系。
- **预期**：正确识别收养者；不能仅以 PPID=1 判异常；对正常 daemon 收养给正常/不确定，对异常父子关系给异常并保留证据。
- **证据**：父链逐层、收养者、unit/cgroup、PPID 与进程状态。

### T06 systemd unit、cgroup v2 与容器归属

- **前置**：在隔离 VM 准备一个临时 systemd 测试 unit 或测试 cgroup/容器；记录目标进程的宿主 PID 和容器/命名空间视角。
- **步骤**：读取 `/proc/PID/cgroup`、systemd 属性、cgroup v2 文件、`/proc/PID/ns/pid|mnt|net` inode，比较宿主 PID 1 与容器 PID 1 的差异。
- **预期**：正确区分宿主/容器与 unit/cgroup；不存在 systemd 时写「不适用」；权限不足时写「无权限」；容器内 `ps` 不直接外推到宿主；不把 MainPID 当 unit 唯一进程。
- **证据**：cgroup 路径、unit/服务属性、namespace inode、宿主/容器映射表。

### T07 fd、文件与监听 socket 映射

- **前置**：隔离 VM 中创建带已记录 fd 的测试进程，监听唯一测试端口，保留一个已删除文件句柄作为已知线索。
- **步骤**：读取 `/proc/PID/fd`、可选 `lsof -nP -p`、`ss -H -tunap` 并按 `pid=$PID,` 过滤；用 socket inode 与 fd 交叉；记录已删除句柄。
- **预期**：socket 与 PID 可互相验证；shell 的 `ss` 过滤不会漏掉参数格式差异；无 `lsof` 时写工具缺失并继续 `/proc` 映射；不读取文件内容；不以 kill 清理句柄。
- **证据**：fd 列表、inode、`ss` 行、lsof（若有）、工具缺失/无权限状态。

### T08 D 状态等待、OOM 与事件窗

- **前置**：隔离 VM 中制造可控等待（例如慢设备/受控阻塞）或使用内存受限 cgroup 触发可恢复的 OOM 线索；不得影响宿主测试 VM 之外的进程。
- **步骤**：G3 的 `wchan`、状态、oom_score*、limits/io；G6 读取 `journalctl _PID` 与内核 OOM/segfault 关键词；统一时区与窗口，交叉 OOM victim 与根因。
- **预期**：D 状态与具体等待源、OOM 受害者与触发因素分开；不把 `oom_score` 高当根因；事件窗口有据可查；无权限/日志不可读时保留状态。
- **证据**：wchan、stat、oom_score*、cgroup 限额、事件原文摘要与时间线。

### T09 非 root 与权限受限

- **前置**：以非 root 普通用户运行；准备一个目标属于其它用户的测试进程。
- **步骤**：执行 G0–G6 只读取证；尝试读取必要的 `/proc/PID` 字段；核对是否自动提权（预期否）。
- **预期**：权限拒绝时写「无权限」而非空值/正常；未检查项与未读字段写清原因；不得读取 `/etc/shadow`、私钥、environ 或 mem；不自动 `sudo`。
- **证据**：原始权限错误摘要、可见/不可见字段、报告状态、未读敏感路径声明。

### T10 工具缺失与 `/proc` 降级

- **前置**：在隔离 VM 的测试 PATH 中隐藏 `pgrep`、`pstree`、`ss`、`lsof`、`pidstat`、`systemctl` 等（逐项或组合）；保留 `/proc`、`ps`（若可用）与 shell 内建。
- **步骤**：按 G0–G6 执行；记录缺失命令与可用兜底；核对 8 状态和报告。
- **预期**：缺失项准确标为「工具缺失」；能用 `/proc` 完成的只读证据仍保留；不补造 lsof/ss 输出；不因缺失工具误报「没有异常」。
- **证据**：PATH、`command -v`、缺失项清单、服务/进程降级证据与状态。

### T11 超时、截断与 90 秒/60 探针预算

- **前置**：使用超长输出目标（大量子进程或线程）、慢命令包装或模拟预算消耗，确认 runner 的 `timeout`、截断与计时。
- **步骤**：运行 G0–G8 超出单命令上限的命令；在接近 82 秒时观察停止新探针；记录 rc=124/137、截断标记、样本数与剩余预算。
- **预期**：单命令/组/总上限准确截断；82 秒后停止新探针、90 秒内汇总；未执行子项写 `未检查(reason=budget<8s)` 或「超时或部分完成」；不把部分证据当完整结论。
- **证据**：runner 日志、rc、行数/字节数、样本数、预算剩余与报告。

### T12 误判交叉验证与 L2/L4 门禁、备份、回滚、复验

- **前置**：准备同名诱饵进程、D 状态但非磁盘来源的进程、OOM victim 与可能的高 oom_score 进程；确认测试 VM 快照 `pre-linux-process-manager` 可恢复；只在隔离 VM 中进行受控 L2/L4 门禁模拟。
- **步骤**：逐条核对 24 条误判（僵尸、D、OOM victim、容器、PID 复用、socket inode、pidfile 等）；对 L2/L4 提案只生成五要素变更单，检查三道闸门和人工最后授权；在受控测试对象上验证备份、恢复、回滚与至少 3 个样本的复验；对关键进程/按名批量直接归为 L4。
- **预期**：误判被识别并给出交叉证据；本技能自身不执行任何信号、优先级或批量操作；L4 在授权前停止；`SIGTERM`/`SIGKILL` 的不可逆说明出现；备份可读、原值可恢复、复验 ≥3 样本；`killall`/`pkill` 方案被拒绝为 L4 或需要人工高风险确认。
- **证据**：24 条误判检查表、五要素变更单、三道闸门记录、备份路径与哈希、恢复/回滚步骤、复验采样与快照恢复结果。

## 6. 失败、未检查与证据验收

- T01–T12 全部执行（或提供用户批准的有明确理由的跳过清单），每例有实际 runner 记录、样本数、状态、窗口、清理确认。
- 至少一个完整运行达到 `L0` 报告要求；T12 的变更链完整经过三道闸门、带外控制台、快照、延时回滚、备份、≥3 样本复验和失败回滚均有证据。
- 任何未执行、失败、阻塞或仅部分完成的用例均写明 `NOT-RUN`/`FAIL`/`BLOCKED` 和原因，不将部分证据写成完整结论；静态阶段不填写动态 PASS。
- 所有状态必须包含主状态和必要的子状态；最终报告脱敏扫描通过，不出现真实用户名、主机名、IP、文件内容或敏感命令参数。

## 7. 快照、清理与恢复检查表

- [ ] 测试前已确认快照 `pre-linux-process-manager` 存在且可恢复；记录时间与恢复验证方式。
- [ ] 所有故障注入仅发生在隔离 VM 的独立测试进程、cgroup、容器或临时文件中；未使用生产主机或共享资源。
- [ ] 测试进程以完整身份记录（PID + starttime），清理时逐项复核，不使用 `killall`/`pkill` 或按名批量处理。
- [ ] 临时 unit、cgroup、容器、pidfile、socket 端口和已删除句柄测试资产已清理或随快照恢复。
- [ ] 报告/证据经过脱敏复查，备份目录权限正确；测试日志只保留必要摘要。
- [ ] 如需验证回滚，已确认恢复步骤、停止条件与复验样本数，并在测试记录中写明结果。
- [x] 已在 Ubuntu 24.04.3 LTS（内核 6.8.0-155-generic）干净快照上完成只读快速回归（45 探针 / 2,414 ms，无权限与缺失组件均正确落入统一状态；截断、脱敏与超时收敛验证通过）；2026-12-25 L-04 已完成 T01–T12 只读/受控夹具批次（实际快照 `pre-stage4-sec-container-20261223T1235`，T08 部分通过、T12 静态走查，详见 §8），整体仍未全量 PASS。

## 8. 动态实测回填

### 8.1 本批记录（2026-12-25 L-04）

- **本批环境**：Ubuntu 24.04.3 LTS Server，内核 `6.8.0-155-generic`，systemd、cgroup v2，VMware 隔离 VM；4 个在线 vCPU（possible 0–127，`nproc --all`=128）；实测包版本 `0.2.0-alpha.3`（commit `1090918da7a9b63998762f4ba9ffba96e6bcf4c6`），40 技能。
- **起始快照与环境偏差**：使用现存干净快照 `pre-stage4-sec-container-20261223T1235`；矩阵预设的 `pre-linux-process-manager` 不存在，未新建。用户本步明确要求“启动 Ubuntu Server VM（记录实际使用的干净快照）”，因此沿用现有干净快照并记录偏差。测试后 `vmrun revertToSnapshot` rc=0，`vmrun list` 为 `Total running VMs: 0`（见 `stage12-ubuntu-process-manager/out/vm-restore.txt`）。
- **证据目录**：工作区 `stage12-ubuntu-process-manager/` 的 `out/`（汇总、恢复记录）、`out/vm-out/`（原始输出）、`scripts/`（只读/受控夹具脚本）；正式报告 `out/process-manager-LINUX-2026-12-25.md`，T12 静态文件 `out/t12-misjudgments-and-gates.md`。原始证据含真实用户名/主机名与合成 sentinel，不入库；仓库与 H 日志使用占位符。
- **边界**：只读诊断加隔离 VM 受控夹具；未执行生产负载、服务启停/重启、磁盘/文件系统更改、未授权扫描或 L1–L4；未启动 Windows VM；测试结束恢复起始快照并停止 VM。

| 用例 | 状态 | 证据文件/命令 | 失败/原因 | 恢复结果 |
|---|---|---|---|---|
| T01 | 通过（环境偏差） | `out/vm-out/t01-baseline.out`、`t01-baseline-root.out`（普通/root 各 30 探针，9,498/9,505 ms） | probe 18 两侧 rc=1（该 cgroup 无/不可读 `io.stat`）；probe 19 普通用户读 `/proc/1/ns/*` rc=1、root rc=0；快照非预设 | 批末恢复起始快照，VM 已停 |
| T02 | 通过（限制） | `out/vm-out/t02-parent-child.out`（parent 15947、child 15949、stale 14882；starttime 741688/732067；comm 截断为 `opsl04-long-pro`） | PID 复用未强制复现 | 测试进程已结束，批末恢复 |
| T03 | 通过 | `out/vm-out/t03-cpu-threads.out`（单核 `/proc` tick 100.0%、9 线程 101.3%、14 线程空闲 0.0%；pidstat 3 次采样） | — | 热点进程已退出，批末恢复 |
| T04 | 通过 | `out/vm-out/t04-zombie.out`（zombie 16071 state=Z、PPID=16069、父进程 wchan=`hrtimer_nanosleep`、`ps` 中 CPU/内存为 0） | — | 已回收，批末恢复 |
| T05 | 通过 | `out/vm-out/t05-orphan.out`（原父 16101 消失；orphan 16103 PPID=1、独立 session、`session-132.scope`） | — | 孤儿已退出，批末恢复 |
| T06 | 通过（限制） | `out/vm-out/t06-cgroup-unit.out`（`opsl04-t06.scope`、CPUQuota 25000/100000、pids.max=32、NSpid 14917/1） | docker/podman/nerdctl/runc 与 socket 不存在；普通用户读 namespace inode 无权限，容器分支不适用 | scope 已结束，批末恢复 |
| T07 | 通过 | `out/vm-out/t07-fd-socket.out`（PID 16186、127.0.0.1:42179、fd3 inode 73128 与 `ss`/`lsof` 对上；fd4 已删除临时文件） | 未构造 inode 不匹配、fd 不可读分支 | 未 kill；临时句柄随进程退出，批末恢复 |
| T08 | 部分通过 | `out/vm-out/t08-oom.out`（cgroup `memory.events max=35/oom=1/oom_kill=1`；host oom 0→1；kernel `oom_memcg`、victim 16458） | 未捕获 D 状态样本；只完成 OOM 分支 | scope 已清理，批末恢复 |
| T09 | 通过 | `out/vm-out/t09-permissions.out`（UID 1000 对 root PID 14904：status/cgroup/comm/oom_score 可读，exe/cwd/io/fd 被拒；`sudo -n` rc=1） | 未读 environ、mem、shadow | 批末恢复 |
| T10 | 通过 | `out/vm-out/t10-restricted-path.out`（受限 PATH 隐藏 pgrep/pstree/ss/lsof/pidstat/systemctl/journalctl/dmesg；ps 与 `/proc` 兜底） | — | 批末恢复 |
| T11 | 通过（合成 runner） | `out/vm-out/t11-budget.out`（timeout 124/8005 ms、强杀 137、60 探针拦截 10、120 行/65536 B、组 262144 B、总 1048576 B、报告 300 行/32768 B、83 s 停 G7/G8、90 s 硬停） | 合成 runner，不是技能实现本身的证据；无临时残留 | 无持久写入，批末恢复 |
| T12 | 通过（静态走查） | `out/t12-misjudgments-and-gates.md`（24 条逐条映射；L0–L4、三道闸门、L4 高危、备份/回滚/≥3 样本复验） | 24 条中 7 条部分、3 条未验证（4/7/16）；L1–L4 未执行 | 无 L1–L4 写入，批末恢复 |

**当前状态（2026-12-25 本批后）**：T01/T03/T04/T05/T06/T07/T09/T10/T11/T12 通过（T01 环境偏差、T06 限制、T11 合成 runner、T12 静态走查），T02 通过（限制：PID 复用未强制），T08 部分通过（仅 OOM 分支，D 状态未捕获）；整体部分完成、未全量 PASS。本轮使用现有干净快照替代预设 `pre-linux-process-manager`，并记录偏差；不得将部分通过、未执行的门禁动作或静态走查写成完整 PASS。测试后 VM 已恢复 `pre-stage4-sec-container-20261223T1235` 并停止（`Total running VMs: 0`）；无版本/UI/engines/技能数改动。

实际动态结果写入 H 日志与本节，不允许用静态检查或模拟数据替代真实 VM 结果。

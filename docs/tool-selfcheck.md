# 工具集自检（OPS-TOOLCHECK）

这份文档说明「运维模式到底有哪些工具可用」这件事在预设里怎么落地：谁提供数据、谁负责判定、什么时候说、说完怎么走。

一句话：**契约在 `settings/tool-selfcheck.json`，判定在 `lib/toolcheck-core.js`，宿主入口在 `lib/toolcheck.js`，话术在 `cordis.patch.yml` 的 persona 段。** 四处不同步，`tools/ops-verify.ps1` 的第 8.9 分区就会拦下来。

## 为什么要有这一层

预设里写的工具名，并不等于当前宿主真的挂了那个工具：

- 宿主版本升级可能改名、合并或拆出新的工具；
- 用户装了别的 bundle，工具面会随 profile 变化；
- 预设有意关掉了一些（`apply_patch`、`interrupt_agent`），它们**不是缺口**。

以前的毛病是两种：把自己没挂的工具当成有（编命令、编输出），或者反过来一上来就把所有可选工具的缺口全列一遍（刷屏且没有行动价值）。这一层就是给这两个毛病各上一道闸。

## 数据：`settings/tool-selfcheck.json`

| 字段 | 作用 |
|---|---|
| `probe` | 自检工具自己的名字 `ops_tool_snapshot`，它也在 `tools` 里以 `required` 出现（自证） |
| `categories[]` | 按用途分组（桌面自动化 / 命令执行 / 文件读写 / 检索 / 任务 / 计划任务 / 技能 / 目标 / 委派 / 交互 / 网络 / Office / 本预设）。每组带 `degrade`（缺了改用什么）与 `fix`（怎么补齐） |
| `tools[]` | 期望工具清单：`name` / `label` / `category` / `level`（`required`＝必用，`optional`＝可选）/ `platform`（`any` / `win32` / `posix`）；`dynamic: true` 表示由宿主按会话动态下发，只有真实挂载时才进入分母 |
| `excluded[]` | 预设有意关闭的工具与原因。**不算缺口**，菜单里单独一节说明 |

平台过滤：Windows 上 `bash` 不参与核对，Linux 上 `pwsh` 不参与，所以两边固定契约的 `expectedTotal` 相同（当前各 38）。分母只描述「本次核检范围」，不是「你本该有这么多工具」。

**0.3.0-rc.5 的动态 CUA**：`cua_run_code` 在契约里标为 `dynamic: true`。只有宿主开启 `ui-cua.enabled` 且当前会话不是 `ptc` 预设（`ops` 属于这种）时，agent 作用域才会真实挂载它；此时分母加一变为 39；固定契约工具全部可用时角标显示 `39/39`，宿主没有提供可选 office 工具时按真实可用数显示（例如 `36/39`），不会把可选缺口误判为必用缺口。压缩复检按 agent 签名能报出新增/减少，任务缺口使用专门的桌面手动降级与 `ui-cua.enabled` 修复文案。未挂载时不进分母、不算缺口，菜单里显示「按需（当前未挂载）」，`0.2.2-rc.5` 下仍保持 `38/38`。

## 判定：`lib/toolcheck-core.js`

纯函数、零 import，方便被 `tools/toolcheck-selftest.mjs` 直接拖进临时目录跑：

- `planExpectations(contract, platform, mountedNames = [])` —— 平台过滤后的期望清单；`dynamic` 条目仅在 `mountedNames` 里真实存在时计入 `expected`。
- `compareToolset(contract, mountedNames, { platform, need, previousSignature })` —— 输出 `available` / `missing` / `missingRequired` / `extra` / `excluded` / `verdict` / `signature` / `changes`。
- `verdict` 只有三态：`ok`（齐全）/ `degraded`（缺的是可选工具，能给替代方案）/ `blocked`（缺的是必用工具，或 `need` 点名的工具不在）。
- `badgeText` —— 角标用的 `工具 已核检 N/M`，超 48 字自动退化成短句，避免把首轮角标撑成一段话。
- `noticeText` —— 首轮 / 复检 / 任务缺口三种口径的结论句。
- `menuText` —— 菜单全表（`| 分类 | 工具 | 状态 |`），末尾固定一句：表里可用的工具才允许写进结论。

## 入口：`lib/toolcheck.js`

`inject: ['tools']`，注册唯一一个模型可见的只读工具 `ops_tool_snapshot`：

| 参数 | 取值 | 说明 |
|---|---|---|
| `reason` | `session-start` / `first-turn` / `menu` / `after-compaction` / `task-gap` / `manual` | 决定提示强度的口径 |
| `need` | `string[]` | 只在这几个工具上判定，用于「这一步要用的工具在不在」 |

工具只读两样东西：宿主注册表（`0.3.0-rc.5` 用 `getAll(scope)`；`0.2.2-rc.5` 用 `definitions(scope)` / `schemas(scope)`），以及 `settings/tool-selfcheck.json`。`execute(args, exec)` 把 `exec.agent` 传给查询；不传作用域只能看到全局工具，会漏掉 `cua_run_code` 这类 agent 级动态工具。签名用 `WeakMap` 按 agent 对象分别保存，避免多个会话互相把「与上次相比新增/减少」串线；拿不到 agent 时退回进程级签名。**不写配置**：核对不该为了记快照去写 profile patch。拿不到注册表时给可读原因，不静默返回空清单。

## 四个时机

| 时机 | reason | 说什么 |
|---|---|---|
| 新会话起手（含用户第一句就是唤出菜单 / 换档 / 换语言） | `session-start` | 只把 `badge` 并进状态角标；`missingRequired` 非空才补一句「必用缺 X，先按降级走」。**不列可选工具缺口。** |
| 上下文压缩之后 | `after-compaction` | 正文第一句必须是「已重新核对当前工具集。」，再跟 `notice`；`changes` 有增减就点名。 |
| 某一步要用的工具可能不在 | `task-gap` + `need` | `blocked` 就说清缺什么、卡在哪步、怎么补齐；`degraded` 就换替代方案继续。 |
| 用户主动问 / 点菜单「工具自检」 | `menu` / `manual` | 整段贴出 `table`，再按 `verdict` 给结论。 |

常规轮次不重复核检、不重复报缺口——首轮克制是有意的，缺口只在「真的要用了」时才值得打断。

## 两条分支（不许空转，也不许假装已调用）

1. **能降级就继续**：说清缺哪一项，换成 `degrade` 给的替代（现有只读命令、换个工具、或请用户贴出输出），把这一步推完。
2. **无法继续就反馈**：说清缺什么、卡在哪一步、`fix` 怎么补，补齐或缺的信息到位再往下走。

`available` 里没有的工具，一律不许写进结论、不许声称调用过；`extra`（契约外但宿主真挂了）可以用，但要按真实名字叫。

## 加工具 / 改契约

1. 先在运行时树里确认真实工具名（`defineTool({ name: ... })` 里长什么样就写什么样），不要凭印象。
2. 往 `tools[]` 加一行，选好 `category` / `level` / `platform`；只有宿主按会话动态下发、关闭时不应算缺口的工具才加 `"dynamic": true`；预设有意关闭的进 `excluded[]` 并写原因。
3. 跑 `node tools/toolcheck-selftest.mjs <dshPkgDir>` 与 `powershell -ExecutionPolicy Bypass -File tools/ops-verify.ps1`，两处都过再提交。

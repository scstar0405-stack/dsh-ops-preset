---
name: ops-tool-selfcheck
description: 'Use when the user asks what tools this session actually has or why a tool is missing ("工具自检 / 查工具 / toolcheck / 我这边能用哪些工具 / 工具怎么少了一个 / 这个工具调不了"), when a step needs a tool that may not be mounted, or right after a context compaction to re-confirm the toolset. Runs an L0 read-only snapshot of the host''s real tool registry and compares it with the preset''s tool contract, then takes exactly one of two paths: degrade to an available substitute, or state what is missing and how to fix it. Loading it grants no permission to change anything.'
---

# 工具自检：先看清手里有什么，再决定降级还是开口

自检的价值不在"列一堆工具名"，而在**防止自信地用不存在的工具编结论**。所以这份技能只有一条主线：**读真实注册表 → 与契约对照 → 给出三态结论（齐全 / 可降级 / 卡住）**，每一步都要能指回一次 `ops_tool_snapshot` 的返回。

## 0. 边界（先读这段，全文有效）

- **L0 严格只读**。`ops_tool_snapshot` 只读宿主注册表与 `settings/tool-selfcheck.json`，不改配置、不装插件、不碰 profile patch。整份技能不需要"可以开始吗"，直接跑。
- **不写盘**。要留证据就把快照的 `table` 贴进回复；只有用户明确要报告时才落 `reports/toolcheck-<TAG>-<YYYY-MM-DD>.md`（`<TAG>` = `WIN` / `LINUX`）。
- **不编造挂载点**。快照里 `available` 没有的工具，一律不许写进结论、不许写成"我已调用"。`missing` 与 `extra` 都按快照原文引用。
- **不假装调用**。没跑过的工具不写成"已调用"，跑过的只贴真实输出；拿不到的输出就写"没拿到"，不用记忆补。
- **不主动刷屏**。无任务目标时只引用 `badge` 一行；`missing` 里那些可选工具的缺席不是新闻，不要逐条报。
- **按需加载**。本技能跟着触发词走：命中本文第 1 节的任一条才读正文，不做预读、不常驻。
- **不拿自检当排障结论**。工具缺 ≠ 预设坏了：先给降级路径，确认降级也走不通，再转 `Bug反馈.skill`（`ops-bug-triage`）。

## 1. 触发与路由

命中任一条即加载本技能：

- 明确问工具：`工具自检`、`查工具`、`toolcheck`、`我这边能用哪些工具`、`现在挂了哪些工具`。
- 怀疑缺工具：`这个工具调不了`、`工具怎么少了一个`、`刚才还能用的`、`bash/pwsh 没了`。
- 本会话刚发生过上下文压缩，或长任务中途要换取证手段。
- 菜单第 15 行 `工具自检.skill` / `ToolCheck.skill`（`ops-tool-selfcheck`）被点到。

与相邻技能的分界：

| 现象 | 走哪份 |
|---|---|
| 想知道现在有哪些工具、某工具为什么不在 | **本技能** |
| 工具在、但一调就报错/抛栈 | `Bug反馈.skill`（`ops-bug-triage`） |
| 缺的是权限、盘满、网络不通 | `快速巡检.skill` 对应平台那份 |
| 工具齐了，要动手改东西 | `变更护栏.skill`（`ops-change-safety`） |

## 2. 三步流水线

### 第 1 步：取快照（1 次调用，按场景给 reason）

| 场景 | 调用 | 说明 |
|---|---|---|
| 新会话起手（含用户第一句就是唤出菜单/换档） | `ops_tool_snapshot({ reason: 'session-start' })` | 首轮角标顺带体现，不做缺口轰炸 |
| 菜单里的"工具自检"入口 | `ops_tool_snapshot({ reason: 'menu' })` | 用返回的 `table` 全表 |
| 上下文压缩之后 | `ops_tool_snapshot({ reason: 'after-compaction' })` | 必须明确写出"已重新核对当前工具集" |
| 某一步要用某工具 | `ops_tool_snapshot({ reason: 'task-gap', need: ['pwsh'] })` | `verdict` 直接给 ok / degraded / blocked |
| 用户主动要求 | `ops_tool_snapshot({ reason: 'manual' })` | 同 menu，可附 `changeSummary` |

只看三个字段：`badge`（一行）、`notice`（结论句）、`verdict`（三态）。`table` 只在 menu/manual 场景整段贴出。

### 第 2 步：对照（把缺口翻成人话）

- `availableCount / expectedTotal`：本次核检的分子分母，分母已按平台过滤（Windows 不算 `bash`，Linux 不算 `pwsh`）。固定契约两边各 38 项；`cua_run_code` 是 `dynamic` 可选工具，只在宿主真实挂载时进入分母（此时 39 项），未开启时既不算缺也不算额外工具，菜单标「按需（当前未挂载）」。
- `missingRequired`：**只有这一列值得在首轮点名**。`missing` 里的 `optional` 项等到真要用再说。
- `extra`：契约外但宿主真实挂载的工具（例如别的预设面板带进来的）。它们确实可用，写结论时按快照为准，不要因为契约里没有就不敢用。
- `excluded`：预设有意关闭的（`apply_patch`、`interrupt_agent`）。**这不是缺口**，不要报告成"缺工具"。

### 第 3 步：三态结论（必须落在其中一态，不许含糊）

1. **齐全（verdict: ok）**：`已核检工具：N/M 可用，必用项齐全。` 然后直接干正事，不展开清单。
2. **可降级（verdict: degraded）**：写清缺哪一项 + 换成什么继续。模板：
   > 当前没有 `X`（用途），这一步改用：`<degrade>`。我按降级方案继续，需要你贴一下输出。
3. **卡住（verdict: blocked）**：写清缺什么、卡在哪一步、怎么补。模板：
   > 这一步做不下去：缺 `X`（用途），`<卡住的步骤>` 依赖它。补齐方式：`<fix>`。补好我再继续，或者你直接把 `<需要的输出>` 贴给我，我按已有材料往下推。

三态都要带一句"以本次快照为准"，避免下一轮又被记忆带偏。

## 3. 文案口径（首轮克制 / 复检显式 / 菜单可长）

- **首轮**：角标里出现 `工具 已核检 N/M` 即可；`missingRequired` 非空时补一句缺口与降级，其余不写。
- **压缩后**：正文第一句必须是 `已重新核对当前工具集。`，再跟 `notice`；若 `changeSummary` 显示有增减，把增减点名。
- **菜单**：整段贴 `table`，末尾保留快照自带的"表里可用的工具才允许写进结论"那句提醒。
- **绝不**：拿 `expectedTotal` 当"应该有这么多工具"去质问用户；分母只用于描述本次核检范围。

## 4. 契约维护（改 `settings/tool-selfcheck.json` 时）

- 契约是**对照表**，不是断言：宿主少挂一个工具不代表预设坏了，`ops-verify.ps1` 也不会因为运行时缺工具而 FAIL。
- 新增插件行时：先在运行时树里确认真实工具名，再往 `tools[]` 加一条（`name` / `label` / `category` / `level` / `platform`）。**不要凭印象写名字**——`read_image` 与 `read` 是两个工具，宿主注册表里长什么样就写什么样。只有宿主按会话动态下发、关闭时不应算缺口的工具才加 `"dynamic": true`（例如 0.3.0-rc.5 实测的 `cua_run_code`）。
- 抓真实工具名的只读办法（不装任何东西；下文的 `<包根>` 指安装后的 `dsh-ops-preset` 包根，从技能基目录 `OPSskill/common/ops-tool-selfcheck` 上溯三级）：
  ```js
  // node <包根>/tools/toolcheck-selftest.mjs 会顺带打印；也可直接扫包：
  // 对 <payload>/node_modules/@deepseek-ai/dsh-* 的 lib/index.js 匹配 defineTool({ name: "..." })
  ```
- 被预设有意关闭的工具放 `excluded[]` 并写原因，别塞进 `tools[]` 当缺口。
- 分类级 `degrade` / `fix` 是默认文案，单个工具要特例时才在工具条目上覆盖。

## 5. 交付

- 对话里给：`badge` 一行 + `table`（menu/manual 场景）+ 三态结论。
- 用户要报告时：`reports/toolcheck-<TAG>-<YYYY-MM-DD>.md`，内容含 `generatedAt`、平台、`availableCount/expectedTotal`、缺口头两行与三态结论；**不含**用户名、内网地址、Token。
- 自检结论只描述"这次会话能做什么"，不改任何配置；要改配置走 `变更护栏.skill` 的三道闸门。

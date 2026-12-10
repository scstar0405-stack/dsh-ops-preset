# 交接文档（HANDOFF）— dsh-ops / 运维模式

写给下一个会话：读完这一份就能接着干，不需要翻上一个会话的历史。

- 项目根：`H:\DSH\03word`（本文档所在仓库，独立 git 仓库，尚未推远端）
- 前身：`H:\DSH\01word\bundles\dsh-ops-preset\`（dsh-move 仓库内的初版，包名 `@dsh-move/dsh-ops-preset`）
- 版本：`1.0.0`，自检基线 `dsh 0.2.2-rc.5`
- 一句话：给 DSH 加「运维模式」的**纯声明式 profile bundle**，原生 dsh 与 dsh-move 便携版通用。

---

## 1. 现在有什么（可直接验收）

| 产物 | 路径 | 大小 |
|---|---|---|
| 预设声明 | `H:\DSH\03word\cordis.patch.yml` | 10.5 KB / 183 行 |
| 包声明 | `H:\DSH\03word\package.json` | `@dsh-ops/preset`，`dsh.bundle.patch → ./cordis.patch.yml` |
| 技能 | `H:\DSH\03word\skills\ops-host-triage\SKILL.md` | 5.3 KB |
| 技能 | `H:\DSH\03word\skills\ops-change-safety\SKILL.md` | 4.5 KB |
| 技能 | `H:\DSH\03word\skills\ops-incident-report\SKILL.md` | 2.8 KB |
| 安装器 | `H:\DSH\03word\tools\install-preset.ps1` | 装包 + 并入 `dsh.profile.bundles` + dump-config 自检 |
| 名字解析检查 | `H:\DSH\03word\tools\check-preset.mjs` | 逐个 `resolve(<name>/package.json)` |
| 三段自检 | `H:\DSH\03word\tools\verify.ps1` | 名字解析 / 组合层 / 冷启动（`-Boot`） |
| 机制笔记 | `H:\DSH\03word\docs\design-notes.md` | 预设链路、加工具/加技能/加子模式的方法、版本漂移清单 |

模式本身：`id: ops`、显示名 **运维模式**、`order: 30`（排在标准/PTC/极简/创造之后）。

**人设八条**（`persona.config.prefix`）：先取证后动手；只读优先；变更三步（备份或记录原值 → 执行 → 复验，复验要给命令与期望输出）；命令可复制（单行、参数完整、注明主机与 shell）；结论结构化（现状 → 根因或假设+验证方法 → 已执行 → 验证结果 → 下一步）；不猜环境（盘符/服务名/端口/路径先查；跨主机用 `HOST_A`/`HOST_B` + 替换清单）；危险操作（格式化、清库、批量重启、删账号、改防火墙默认策略、注册表批量改写）先给完整命令+影响面+回滚再等「执行」；中文回答但命令/日志保原文。

**工具面（29 条行，全部在 `cordis.patch.yml` 里可数）**：`tool-pwsh`（Windows）/`tool-bash`（其他平台，用 `!!js process.platform === 'win32'` 互斥）、`tool-fs`（`applyPatch: false`，逐处 edit 可审计）、`tool-fs-search`、`tool-jobs`、`tool-schedule`、`skill-filesystem`（含 `customSkillDirs` 指向本仓库 `skills/`）+ `tool-skill`、`command-goal` + `tool-goal`、`plan-mode`、compaction 组（`compaction-basic`/`command-compact`/`tool-result-pruner` 8192-4096-1024）、delegation 组（`tool-subagent-control`(interrupt:false)/`tool-subagent`(spawn)/`tool-subagent-fork`/`workflow-ptc`/`tool-workflow`）、`tool-ask-user`、`tool-todo`(allowParallelInProgress)、`tool-web`(fetch, 60s)、`present`、`tool-office`；`tool-plugin-manager` 与 `tool-plugin-market` 显式 `disabled: true`（运维模式不负责扩展 DSH）。

---

## 2. 验收命令与实测输出（照抄即可复现）

参照运行时（推荐，自带 node，避免 Electron 干扰）：`H:\DSH\01word\build\payload\DSH-Move`

```powershell
powershell -ExecutionPolicy Bypass -File H:\DSH\03word\tools\verify.ps1 -Boot
```

实测结果（2026-12-04）：

```
== 前置检查
  PASS  node.exe → ...\resources\runtime\primary-runtime\dependencies\node\bin\node.exe
  PASS  dsh bin.js → ...\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js
  PASS  dsh package dir → ...\node_modules\@deepseek-ai\dsh
  PASS  cordis.patch.yml → H:\DSH\03word\cordis.patch.yml
== 1/3 插件名解析（每个 name 必须能在运行时树里找到）
checked 29 names
all plugin names resolve in the payload runtime
  PASS  全部插件名解析成功
== 2/3 组合层（--patch 叠加后 dump-config 必须出现 preset-ops）
  PASS  dump-config 出现 preset-ops，106450 B
  PASS  预设中文名「运维模式」已进入组合配置
== 3/3 冷启动（能起服务、stderr 为空说明所有行都激活成功）
  PASS  服务已就绪：dsh web: http://127.0.0.1:6935/?token=...
  PASS  stderr 为空：所有插件行激活成功
全部通过。exit 0
```

安装器端到端（从零，profile 不存在）：

```powershell
powershell -ExecutionPolicy Bypass -File H:\DSH\03word\tools\install-preset.ps1 `
  -DshHome 'H:\DSH\03word\.verify-home' -Profile t1 `
  -DshBin 'H:\DSH\01word\build\payload\DSH-Move\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' `
  -Node 'H:\DSH\01word\build\payload\DSH-Move\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
```

结果：初始化 profile → `corepack pnpm add "file:H:\DSH\03word"` → 写入 `dsh.profile.bundles` → `✓ 组合配置里出现 preset-ops`，exit 0。profile 的 `package.json` 形如：

```json
{
  "dependencies": { "@dsh-ops/preset": "file:H:/DSH/03word" },
  "dsh": { "profile": { "bundles": ["@deepseek-ai/dsh-base", "@dsh-ops/preset"] } }
}
```

**尚未做的一步**：把模式装进用户当前的 `C:\Users\ASUS\.dsh\profiles\desktop` 并在 GUI 里点开验证（会触发插件重载，会刷新当前会话）。用户此前未点头，下一个会话如要装，先说明会重载一次会话。

### 技能目录解析（单独验过，这是「三份技能能不能被看见」的关键）

`customSkillDirs` 用的是 `createRequire(baseUrl).resolve('@dsh-ops/preset/package.json')`，而**`baseUrl` 锚在 profile 目录**（`resources\app\dsh\lib\profile-boot-*.js:208` 注释原话：「the Loader needs a real include root to anchor `baseUrl` at the profile」）。所以在 profile 里装了本包之后，解析结果是 profile 的 `node_modules\@dsh-ops\preset`：

```
base=file:///H:/DSH/03word/.verify-home/profiles/t1/
  resolved: H:\DSH\03word\.verify-home\profiles\t1\node_modules\@dsh-ops\preset
  skills exists: true
  skill ids: ops-change-safety, ops-host-triage, ops-incident-report
base=file:///H:/DSH/03word/.verify-home/profiles/none/      ← 未安装该包的 profile
  THROW: Cannot find module '@dsh-ops/preset/package.json'
```

两个推论，别踩：

1. **`verify.ps1` 的 2/3 段（`--patch` + 未装包的临时 profile）不会触发这个表达式**——`customSkillDirs` 是行实例化时才求值的，所以 dump-config 过了不代表技能路径能解析。技能路径要用「已装进 profile」的方式验（上面这段）。
2. 这也解释了为什么 `package.json` 不能写 `exports`：`exports` 会挡住 `@dsh-ops/preset/package.json` 这个子路径，解析直接抛错，三份技能一个都加载不到。


---

## 3. 安装（两条路径）

原生 dsh（默认 `%USERPROFILE%\.dsh` / profile `desktop`）：

```powershell
powershell -ExecutionPolicy Bypass -File H:\DSH\03word\tools\install-preset.ps1
```

dsh-move 便携版（`E:\DSH-Move` 换成实际盘符）：

```powershell
powershell -ExecutionPolicy Bypass -File H:\DSH\03word\tools\install-preset.ps1 `
  -DshHome 'E:\DSH-Move\.dsh' `
  -DshBin  'E:\DSH-Move\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' `
  -Node    'E:\DSH-Move\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
```

手工等价：`dsh plugin --profile <p> add "file:<仓库路径>"`（PATH 无 pnpm 时在该 profile 目录里 `corepack pnpm add "file:<仓库路径>"`）→ 把 `@dsh-ops/preset` 加进 `dsh.profile.bundles` → 重启。

---

## 4. 环境事实（下一个会话直接用，别重新摸）

| 事实 | 值 |
|---|---|
| 上游源码树（读代码用） | `H:\DSH\01word\deepseek-harness-dsh-v0.2.2-rc.5\`（53 个包在 `packages/`，apps 在 `apps/`） |
| 便携运行时（跑验证用） | `H:\DSH\01word\build\payload\DSH-Move\`（node 24.21.0、pnpm 11.28.5、Python 3.12.14） |
| 原生安装版 | `E:\Deepseek\`（Electron 44.7.0 兼作 node；`resources\app\dsh`、`resources\runtime`） |
| 本机 shell | `pwsh` 工具实际是 **Windows PowerShell 5.1**；`pwsh.exe` 不存在 |
| pnpm 可用性 | PATH 里**没有** `pnpm`；`corepack pnpm <cmd>` 可用（11.28.5） |
| 编译器 | `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe`（.NET Framework 4.8，C# 5 语法） |
| 关键源码锚点 | `packages\preset\agent-preset\src\index.ts`（预设插件）、`packages\bundle\web-app\presets\standard.patch.yml`（抄模板）、`packages\bundle\web-app\cordis.patch.yml:617-618`（注册表行）、`packages\client\ui-agent-preset\src\client\locales.ts`（内置模式中文名） |
| 桌面 Host 硬编码 | `apps\desktop-host\src\index.ts:34` `['--no-open','--host','127.0.0.1','--port','0']`；`:135` 回报 URL 也写 127.0.0.1 |

---

## 5. 踩过的坑（照这个表躲）

| 现象 | 原因 | 修法 |
|---|---|---|
| `dsh plugin ... add` 报 `'pnpm' is not recognized` | CLI 直接调 PATH 上的 `pnpm` | 在该 profile 目录里 `corepack pnpm add "file:<仓库>"`；安装器已自动回退 |
| 只初始化了 `C:\Users\ASUS\.dsh`，没动目标 home | 子进程没继承 `DSH_HOME` | 调用前 `$env:DSH_HOME = <home>`；安装器第 26 行已内置 |
| 脚本跑起中文乱码 / `Unexpected token` | PS 5.1 按 ANSI 读无 BOM 的 UTF-8 | 所有 `.ps1` 存成 **UTF-8 with BOM**（`New-Object System.Text.UTF8Encoding($true)`），`edit` 工具改完要重新加 BOM |
| `Cannot overwrite variable Home` | `$Home` 是只读自动变量 | 参数名用 `-DshHome` |
| `Split-Path : Cannot bind argument ... empty string` | `$PSScriptRoot` 在 param 默认值里为空 | 默认值写成 `''`，在 body 里再算 |
| `Join-String` 不存在 | 那是 PS 6+ | 用 `-join`，或直接 `[string]::Join` |
| `>` 重定向出来的日志是 "binary file" | PS 5.1 的 `>` 写 UTF-16LE | `| Out-File -Encoding utf8`；读取用 `Select-String`（两种编码都能匹配） |
| Electron GUI 静默退出 / `bad option: --user-data-dir=` | 会话继承了 `ELECTRON_RUN_AS_NODE=1`（DSH Host 子进程注入） | 验 GUI 前 `Remove-Item Env:\ELECTRON_RUN_AS_NODE` |
| `export` 字段一加，技能目录就指不到 | `createRequire(...).resolve('@dsh-ops/preset/package.json')` 被 `exports` 挡住 | `package.json` **不要写 `exports`** |
| `file:` 依赖换机器后失效 | pnpm 把绝对路径写进 `pnpm-lock.yaml`（本仓库已 gitignore 该文件） | 换机或换盘符后重跑安装器 |

---

## 6. 下一个会话可以做什么（用户尚未拍板，按需挑）

按「用户价值 / 改到哪一层」排序，括号里是影响面：

1. **真正在 GUI 里验收**（bundle）：把模式装进 `desktop` profile → 下拉出现「运维模式」→ 跑一轮真任务看人设是否生效。**最该先做，因为没有 GUI 验收就只是静态自检。**
2. **危险命令拦截**（bundle + 一个 hook 插件，`~150 行`）：在 tool 执行前匹配 `format`/`rm -rf`/`DROP TABLE`/`shutdown` 等模式，命中则要求显式确认。纯插件层可做（`packages/host/tool` 的执行钩子），与预设一起装。
3. **审计留痕**（插件，`~200 行`）：把每次工具调用写成 `audit.jsonl`（时间/主机/命令/退出码/是否只读），放 `<DSH_HOME>\ops\audit.jsonl`，再加一个 `tool-ops-audit` 查询工具。运维场景的硬需求。
4. **LAN 共享 / 远程访问**（宿主层，仅 dsh-move，`apps\desktop-host\src\index.ts` + `apps\desktop\src\main.ts`）：`--lan` 绑定具体网卡 IP + `--trusted-host` + 把 `authenticatedUrl` 写进 `<home>\ops\share-url.txt`。原生 dsh 用不上，属于 dsh-move 的第二阶段（用户在上一轮已讨论过，未拍板）。
5. **技能扩充**（bundle）：K8s/容器排障、数据库（MySQL/PG/SQLServer）巡检、网络设备（交换机/防火墙 CLI）、Windows AD/组策略、备份恢复演练。每份都是 `skills/<id>/SKILL.md`，无代码风险。
6. **子模式**（bundle）：`巡检模式`（纯只读、默认出报告）/ `值班模式`（只做分诊，不改动）——同一条 `insert` 复制、裁剪 `plugins` 即可。
7. **凭据托管**（插件 + 平台差异）：目前 `~/.dsh` 明文，运维口令不建议存。涉及 DPAPI/Keychain 封装，工作量大，优先级看用户。
8. **上游 `0.2.3-rc.1` 联动**（bundle）：上游 rc.1 发布后按 `docs/design-notes.md` §6 清单复检插件名与字段；`apply_patch` 工具是否要在运维模式里打开需要单独决定（现在是刻意关闭）。

需要用户先回答的问题（问过但没答，别自己替他定）：

- 「完善」优先要哪一条：GUI 验收 → 拦截 → 审计 → 技能扩充，还是先做 LAN？
- 模式是否要拆成「巡检（只读）/运维（可写）」两个？
- 是否要把本仓库推到 GitHub（前身项目已推 `https://github.com/scstar0405-stack/dsh-move`，本仓库还没有 remote）。

---

## 7. Git 状态

本仓库 `H:\DSH\03word` 是独立 git 仓库（`main` 分支），基线提交见 `git log`。未配置 remote。
前身仓库 `H:\DSH\01word` 里对应提交是 `f2e0e296`（bundle）与 `7a840c31`（安装器），已在 `origin/main` 之后又领先 2 个提交（未推）。

提交约定（沿用前身项目习惯）：语义化前缀 + 中文正文可混排，但**提交信息文件必须是 UTF-8 无 BOM**（用 `[IO.File]::WriteAllText(..., UTF8Encoding($false))` + `git commit -F`），否则主题行会带 `﻿`。

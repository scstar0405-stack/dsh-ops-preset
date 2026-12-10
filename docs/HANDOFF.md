# 交接文档（HANDOFF）— dsh-ops-preset / 运维模式

> 本文是项目过程中的交接记录，已按发布要求**去本机化**：路径一律写作占位符（`<repo>` / `<DSH_HOME>` / `<DSH 安装目录>` / `<便携版根>` / `<profile>`）。
> 仓库内脚本一律按自身位置或环境变量解析路径（见 `README.md`「安装」「自检」两节），因此本文不构成任何“必须放在某盘某目录”的要求。

写给下一个会话：读完这一份就能接着干，不需要翻上一个会话的历史。

- 仓库根：`<repo>`（独立 git 仓库）
- 前身：作者另一个私有仓库中的初版（包名曾为 `@dsh-ops/preset`，属历史名，已改名到 `dsh-ops-preset`）
- 版本：`0.1.1-alpha.8`（预发布编号，规则见 CHANGELOG 末尾「版本号规范」），自检基线 DSH `0.2.2-rc.5`
- 一句话：给 DSH 加「运维模式」的**纯声明式 profile bundle**，原生 dsh 与 dsh-move 便携版通用。

---

## 1. 现在有什么（可直接验收）

| 产物 | 路径（相对仓库根） | 大小 |
|---|---|---|
| 预设声明 | `cordis.patch.yml` | 26.0 KB |
| 包声明 | `package.json` | `dsh-ops-preset`，`dsh.bundle.patch → ./cordis.patch.yml` |
| 技能（common） | `OPSskill/common/ops-change-safety/SKILL.md` | 20.8 KB |
| 技能（common） | `OPSskill/common/ops-incident-report/SKILL.md` | 7.7 KB |
| 技能（win） | `OPSskill/win/ops-win-host-triage/SKILL.md` | 21.2 KB |
| 技能（win） | `OPSskill/win/ops-win-quick-triage/SKILL.md` | 6.0 KB |
| 技能（win） | `OPSskill/win/ops-emulator-vmm-bsod/SKILL.md` | 11.8 KB |
| 技能（win） | `OPSskill/win/ops-win-sysdisk-clean/SKILL.md` | 18.2 KB（单系统盘扫描 + S0–S3 清理，阶段一） |
| 技能（win） | `OPSskill/win/ops-win-fulldisk-clean/SKILL.md` | 21.2 KB（全盘画像 + 跨盘清理，系统盘清理的附属） |
| 技能（win） | `OPSskill/win/ops-win-adware-audit/SKILL.md` | 17.0 KB（普惠：流氓清道夫） |
| 技能（win） | `OPSskill/win/ops-win-newpc-check/SKILL.md` | 14.9 KB（普惠：新机验机） |
| 技能（win） | `OPSskill/win/ops-win-net-rescue/SKILL.md` | 12.7 KB（普惠：上网急救） |
| 技能（win） | `OPSskill/win/ops-win-perf-triage/SKILL.md` | 14.5 KB（普惠：卡顿揪凶） |
| 技能（linux） | `OPSskill/linux/ops-linux-host-triage/SKILL.md` | 18.0 KB |
| 技能（linux） | `OPSskill/linux/ops-linux-quick-triage/SKILL.md` | 6.2 KB |
| 安装器 | `tools/install-preset.ps1` | 装包 + 并入 `dsh.profile.bundles` + dump-config 自检 |
| 名字解析检查 | `tools/check-preset.mjs` | 逐个 `resolve(<name>/package.json)` |
| 三段自检 | `tools/verify.ps1` | 名字解析 / 组合层 / 冷启动（`-Boot`） |
| 机制笔记 | `docs/design-notes.md` | 预设链路、加工具/加技能/加子模式的方法、版本漂移清单 |

模式本身：`id: ops`、显示名 **运维模式**、`order: 30`（排在标准/PTC/极简/创造之后）。

**人设八条**（`persona.config.prefix`）：先取证后动手；只读优先；变更三步（备份或记录原值 → 执行 → 复验，复验要给命令与期望输出）；命令可复制（单行、参数完整、注明主机与 shell）；结论结构化（现状 → 根因或假设+验证方法 → 已执行 → 验证结果 → 下一步）；不猜环境（盘符/服务名/端口/路径先查；跨主机用 `HOST_A`/`HOST_B` + 替换清单）；危险操作（格式化、清库、批量重启、删账号、改防火墙默认策略、注册表批量改写）先给完整命令+影响面+回滚再等「执行」；中文回答但命令/日志保原文。

**工具面（30 条行，全部在 `cordis.patch.yml` 里可数）**：`tool-pwsh`（Windows）/`tool-bash`（其他平台，用 `!!js process.platform === 'win32'` 互斥）、`tool-fs`（`applyPatch: false`，逐处 edit 可审计）、`tool-fs-search`、`tool-jobs`、`tool-schedule`、`skill-registry`（预设私有 `skills` 服务）+ `skill-filesystem`（`includeDefaultRoots: false`，`customSkillDirs` 三根：`OPSskill/common|win|linux`）+ `tool-skill`（这三行同写 `isolate: { skills: ops }`，否则注册表会按「服务泄漏」让 mount 失败）、`command-goal` + `tool-goal`、`plan-mode`、compaction 组（`compaction-basic`/`command-compact`/`tool-result-pruner` 8192-4096-1024）、delegation 组（`tool-subagent-control`(interrupt:false)/`tool-subagent`(spawn)/`tool-subagent-fork`/`workflow-ptc`/`tool-workflow`）、`tool-ask-user`、`tool-todo`(allowParallelInProgress)、`tool-web`(fetch, 60s)、`present`、`tool-office`；`tool-plugin-manager` 与 `tool-plugin-market` 显式 `disabled: true`（运维模式不负责扩展 DSH）。

---

## 2. 验收命令与实测输出（照抄即可复现）

`tools/verify.ps1` 默认按探测顺序找运行时（`-DshRoot` → `$env:DSH_ROOT` → 运行中的 DSH 进程 → 常见安装位置），也可显式指定：

```powershell
powershell -ExecutionPolicy Bypass -File <repo>\tools\verify.ps1 -Boot
# 或：-DshRoot '<DSH 安装目录>'   -DshBin '<...>\dsh\lib\bin.js'   -Node '<...>\node.exe'
```

实测输出形状（版本号/大小随迭代变化，形状稳定）：

```
== 前置检查
  PASS  node.exe → <运行时>\dependencies\node\bin\node.exe
  PASS  dsh bin.js → ...\node_modules\@deepseek-ai\dsh\lib\bin.js
  PASS  dsh package dir → ...\node_modules\@deepseek-ai\dsh
  PASS  cordis.patch.yml → <repo>\cordis.patch.yml

== 1/3 插件名解析（每个 name 必须能在运行时树里找到）
checked 30 names
all plugin names resolve in the payload runtime
  PASS  全部插件名解析成功

== 2/3 组合层（--patch 叠加后 dump-config 必须出现 preset-ops）
  PASS  dump-config 出现 preset-ops
  PASS  预设中文名「运维模式」已进入组合配置

== 3/3 冷启动（能起服务、stderr 为空说明所有行都激活成功）
  PASS  服务已就绪：dsh web: http://127.0.0.1:<port>/?token=...
  PASS  stderr 为空：所有插件行激活成功

全部通过。
```

内容自检（`tools/ops-verify.ps1`，当前断言数 **536**）：`== 全部通过：536 项检查`。

安装器端到端（从零，profile 不存在；`-DshHome` 指向一次性目录以免污染真实 profile）：

```powershell
powershell -ExecutionPolicy Bypass -File <repo>\tools\install-preset.ps1 `
  -DshHome '<临时 DSH_HOME>' -Profile t1 `
  -DshBin  '<...>\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' `
  -Node    '<...>\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
```

结果：初始化 profile → `corepack pnpm add "file:<repo>"` → 写入 `dsh.profile.bundles` → `✓ 组合配置里出现 preset-ops`，exit 0。profile 的 `package.json` 形如：

```json
{
  "dependencies": { "dsh-ops-preset": "file:<POSIX 形式仓库路径>" },
  "dsh": { "profile": { "bundles": ["@deepseek-ai/dsh-base", "dsh-ops-preset"] } }
}
```

### 技能目录解析（单独验过，这是「十三份技能能不能被看见」的关键）

`customSkillDirs` 用的是 `createRequire(baseUrl).resolve('dsh-ops-preset/package.json')`，而**`baseUrl` 锚在 profile 目录**（`resources\app\dsh\lib\profile-boot-*.js` 注释原话：「the Loader needs a real include root to anchor `baseUrl` at the profile」）。所以在 profile 里装了本包之后，解析结果是 **该 profile 的** `node_modules\dsh-ops-preset`：

```
base=file:///<DSH_HOME>/profiles/t1/
  resolved: <DSH_HOME>\profiles\t1\node_modules\dsh-ops-preset
  skills exists: true
  skill ids: ops-change-safety, ops-incident-report, ops-win-*, ops-emulator-vmm-bsod, ops-linux-* …
base=file:///<DSH_HOME>/profiles/none/      ← 未安装该包的 profile
  THROW: Cannot find module 'dsh-ops-preset/package.json'
```

两个推论，别踩：

1. **`verify.ps1` 的 2/3 段（`--patch` + 未装包的临时 profile）不会触发这个表达式**——`customSkillDirs` 是行实例化时才求值的，所以 dump-config 过了不代表技能路径能解析。技能路径要用「已装进 profile」的方式验（上面这段）。
2. 这也解释了为什么 `package.json` 不能写 `exports`：`exports` 会挡住 `dsh-ops-preset/package.json` 这个子路径，解析直接抛错，技能一个都加载不到。

---

## 3. 安装（两条路径）

原生 dsh（默认 `%USERPROFILE%\.dsh` / profile `desktop`）：

```powershell
powershell -ExecutionPolicy Bypass -File <repo>\tools\install-preset.ps1
```

dsh-move 便携版（把 `<便携版根>` 换成实际盘符路径）：

```powershell
powershell -ExecutionPolicy Bypass -File <repo>\tools\install-preset.ps1 `
  -DshHome '<便携版根>\.dsh' `
  -DshBin  '<便携版根>\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' `
  -Node    '<便携版根>\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
```

手工等价：`dsh plugin --profile <p> add "file:<repo>"`（PATH 无 pnpm 时在该 profile 目录里 `corepack pnpm add "file:<repo>"`）→ 把 `dsh-ops-preset` 加进 `dsh.profile.bundles` → 重启。

---

## 4. 环境事实（下一个会话直接用，别重新摸）

| 事实 | 值 |
|---|---|
| 上游源码树（读代码用） | `<dsh 源码树>\`（53 个包在 `packages/`，apps 在 `apps/`） |
| 便携运行时（跑验证用） | `<便携版根>\`（自带 node 24.x / pnpm 11.x / Python 3.12.x） |
| 原生安装版 | `<DSH 安装目录>\`（Electron 自带的 node 可兼作 node；`resources\app\dsh`、`resources\runtime`） |
| 本机 shell | `pwsh` 工具实际可能落到 **Windows PowerShell 5.1**；脚本按 5.1 语法写（无 `Join-String`、无 `??`） |
| pnpm 可用性 | PATH 里可能**没有** `pnpm`；`corepack pnpm <cmd>` 可用 |
| 编译器 | `%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe`（.NET Framework 4.8，C# 5 语法） |
| 关键源码锚点 | `packages\preset\agent-preset\src\index.ts`（预设插件）、`packages\bundle\web-app\presets\standard.patch.yml`（抄模板）、`packages\bundle\web-app\cordis.patch.yml`（注册表行）、`packages\client\ui-agent-preset\src\client\locales.ts`（内置模式中文名） |
| 桌面 Host 硬编码 | `apps\desktop-host\src\index.ts:34` `['--no-open','--host','127.0.0.1','--port','0']`；同文件回报 URL 也写 127.0.0.1（只读参考，**不要改**） |

---

## 5. 踩过的坑（照这个表躲）

| 现象 | 原因 | 修法 |
|---|---|---|
| `dsh plugin ... add` 报 `'pnpm' is not recognized` | CLI 直接调 PATH 上的 `pnpm` | 在该 profile 目录里 `corepack pnpm add "file:<repo>"`；安装器已自动回退 |
| 只初始化了默认 `~\.dsh`，没动目标 home | 子进程没继承 `DSH_HOME` | 调用前 `$env:DSH_HOME = <home>`；安装器已内置 |
| 脚本跑起中文乱码 / `Unexpected token` | PS 5.1 按 ANSI 读无 BOM 的 UTF-8 | 所有 `.ps1` 存成 **UTF-8 with BOM**（`New-Object System.Text.UTF8Encoding($true)`），`edit` 工具改完要重新加 BOM |
| `Cannot overwrite variable Home` | `$Home` 是只读自动变量 | 参数名用 `-DshHome` |
| `Split-Path : Cannot bind argument ... empty string` | `$PSScriptRoot` 在 param 默认值里为空 | 默认值写成 `''`，在 body 里再算 |
| `Join-String` 不存在 | 那是 PS 6+ | 用 `-join`，或直接 `[string]::Join` |
| `>` 重定向出来的日志是 "binary file" | PS 5.1 的 `>` 写 UTF-16LE | `\| Out-File -Encoding utf8`；读取用 `Select-String`（两种编码都能匹配） |
| Electron GUI 静默退出 / `bad option: --user-data-dir=` | 会话继承了 `ELECTRON_RUN_AS_NODE=1`（DSH Host 子进程注入） | 验 GUI 前 `Remove-Item Env:\ELECTRON_RUN_AS_NODE` |
| `exports` 字段一加，技能目录就指不到 | `createRequire(...).resolve('dsh-ops-preset/package.json')` 被 `exports` 挡住 | `package.json` **不要写 `exports`** |
| 技能加进 `OPSskill/<平台>/` 后菜单看不到 | `@deepseek-ai/dsh-skill-filesystem` 只扫 `customSkillDirs` 的**直接**子目录（`<root>/<name>/SKILL.md`），不递归 | 三个平台根全部写进 `customSkillDirs`；技能目录必须直接躺在根下一层 |
| 菜单里混进另一平台的技能 | 没按 OS 过滤，或每次输出整份清单 | persona「平台路由」四条：按 `tool-bash` / `tool-pwsh` 可用性判定 + 一条只读命令复核；判不出就问一句，不许猜；手动视图（`linuxskill` / `winskill` / `allskill`）只对当前会话有效 |
| `file:` 依赖换机器后失效 | pnpm 把绝对路径写进 `pnpm-lock.yaml`（本仓库已 gitignore 该文件） | 换机或换盘符后重跑安装器 |

---

## 6. 下一个会话可以做什么（用户尚未拍板，按需挑）

按「用户价值 / 改到哪一层」排序，括号里是影响面：

1. **真正在 GUI 里验收**（bundle）：把模式装进 `desktop` profile → 下拉出现「运维模式」→ 跑一轮真任务看人设是否生效。**最该先做，因为没有 GUI 验收就只是静态自检。**
2. **危险命令拦截**（bundle + 一个 hook 插件，`~150 行`）：在 tool 执行前匹配 `format`/`rm -rf`/`DROP TABLE`/`shutdown` 等模式，命中则要求显式确认。纯插件层可做（`packages/host/tool` 的执行钩子），与预设一起装。
3. **审计留痕**（插件，`~200 行`）：把每次工具调用写成 `audit.jsonl`（时间/主机/命令/退出码/是否只读），放 `<DSH_HOME>\ops\audit.jsonl`，再加一个 `tool-ops-audit` 查询工具。运维场景的硬需求。
4. **LAN 共享 / 远程访问**（宿主层，仅 dsh-move，`apps\desktop-host\src\index.ts` + `apps\desktop\src\main.ts`）：`--lan` 绑定具体网卡 IP + `--trusted-host` + 把 `authenticatedUrl` 写进 `<home>\ops\share-url.txt`。原生 dsh 用不上，属 dsh-move 第二阶段（未拍板）。
5. **技能扩充**（bundle）：K8s/容器排障、数据库（MySQL/PG/SQLServer）巡检、网络设备（交换机/防火墙 CLI）、Windows AD/组策略、备份恢复演练。每份都是 `OPSskill/<id>/SKILL.md`，无代码风险。
6. **子模式**（bundle）：`巡检模式`（纯只读、默认出报告）/ `值班模式`（只做分诊，不改动）——同一条 `insert` 复制、裁剪 `plugins` 即可。
7. **凭据托管**（插件 + 平台差异）：目前 `~/.dsh` 明文，运维口令不建议存。涉及 DPAPI/Keychain 封装，工作量大，优先级看用户。
8. **上游 `0.2.3-rc.1` 联动**（bundle）：上游 rc.1 发布后按 `docs/design-notes.md` §6 清单复检插件名与字段；`apply_patch` 工具是否要在运维模式里打开需要单独决定（现在是刻意关闭）。

需要用户先回答的问题：

- 「完善」优先要哪一条：GUI 验收 → 拦截 → 审计 → 技能扩充，还是先做 LAN？
- 模式是否要拆成「巡检（只读）/运维（可写）」两个？

---

## 7. Git 状态

本仓库是独立 git 仓库（`main` 分支），基线提交见 `git log`；是否配置 remote 以仓库当前状态为准。
提交约定：语义化前缀 + 中文正文可混排，但**提交信息文件必须是 UTF-8 无 BOM**（用 `[IO.File]::WriteAllText(..., UTF8Encoding($false))` + `git commit -F`），否则主题行会带 `﻿`。

## 更名记录（0.1.1-alpha.7）

本项目正式命名为 **`dsh-ops-preset`**，与配套侧边栏子项目 `dsh-ops-preset/sidebar` 统一命名体系。包名变化带来的三处硬点：

1. **`customSkillDirs` 的 `!!js` 解析式**：`createRequire(baseUrl).resolve('dsh-ops-preset/package.json')`——名字必须与 `package.json` 的 `name` 逐字一致，改一漏三就是「0 份技能」。
2. **profile 侧迁移**：`tools\install-preset.ps1` 会自动从 profile `package.json` 的 `dependencies`、`dsh.profile.bundles` 里移除旧包名（历史名 `@dsh-ops/preset`），并删掉对应 `node_modules\@dsh-ops\preset` 旧副本（含作用域目录），否则新旧两个 bundle 会被同时发现，技能重复注册。
3. **旧版本副本**：`0.1.1-alpha.6` 及以前的副本目录名是旧作用域名，只做 `pnpm add` 不清理的话两者并存；迁移块幂等，重复执行无副作用。

## 更名契约对齐（0.1.1-alpha.8）

`0.1.1-alpha.7` 改完包名后仍有两类遗留，本轮清完，并把这套口径固化成 `ops-verify.ps1` 的守卫：

1. **`install-preset.ps1` 的 dump-config 假阴性已修**。宿主对 `--profile desktop` 的 `--dump-config` 硬编码拒绝，源码里的名字是 `rejectElectronProfile`（`args.ts`），**但实际报错文本是** `error: profile "desktop" is managed exclusively by the Electron application`——两种措辞都必须认。修完的行为：识别为 Electron 独占 → 黄色警告 + 回显版本/指纹/`bundles`，退出码 0；只有「退出码 0 却没 `preset-ops`」或「报了个不认识的错」才 `Fail`。
2. **旧包名的判定口径改成「按引用形状」，不再按字面出现**。`CHANGELOG` 是历史事实只追加不改写，`HANDOFF` / `RECOVERY_CONTEXT` 要写迁移来源，字面出现是合理的；真正危险的是把它当现行包名去解析（`resolve('<旧作用域名>/…')`）或当成现行安装路径。`ops-verify.ps1` 现在分两条守卫：声明/脚本里一律不许留（`$legA` 运行期拼接 + `$legacyName` 定义行作唯一例外），文档里必须带「历史名 / 旧包名 / 改名 / 改成 / 迁 / 移除 / 不再」等上下文。
3. **`install-preset.ps1` 新增源包名契约校验**：`package.json` 的 `name` 与 `$packageName = 'dsh-ops-preset'` 不一致时立刻失败并说明后果。
4. **README 技能计数纠偏**：`OPSskill/win` 补全 9 份、`linux` 2 份、平台路由 5/5/7 → **11/4/13**。
5. 自检：`ops-verify.ps1` **536/536 PASS**（+4 更名守卫）；`verify.ps1 -Boot` 全绿；`install-preset.ps1` 退出码 0（dump-config 走假阴性分支）。

> 判定顺序提醒（沿用 alpha.7 结论）：技能目录解析只在 bundle 真正装进 profile 时才会求值，`--patch` 覆盖层跑 `dump-config` 不触发 `createRequire` 表达式。

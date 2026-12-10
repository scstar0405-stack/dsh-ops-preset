# 本仓库的约定（给 agent 与协作者）

## 这是什么

DSH 的「运维模式」预设：一个纯声明式 bundle（仓库根就是 bundle 本体，`dsh.bundle.patch → ./cordis.patch.yml`）。

## 改动后必须过自检

```powershell
powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Boot
```

三段全 PASS 才算改对：插件名解析（29 个）、`--dump-config` 里出现 `preset-ops` 与「运维模式」、冷启动 stderr 为空。
参照运行时按 `-DshRoot` → `$env:DSH_ROOT` → 运行中的 DSH 进程 → 常见安装位置 依次探测；探测不到就传 `-Node` / `-DshBin`。

## 硬规则

1. **`package.json` 不要写 `exports`**。技能目录靠 `createRequire(baseUrl).resolve('dsh-ops-preset/package.json')` 反查，`exports` 会挡掉这个子路径。
2. **`.ps1` 一律存成 UTF-8 with BOM**。本机是 Windows PowerShell 5.1，无 BOM 的中文会被按 ANSI 读成乱码并炸语法。用 `edit` 工具改完要补 BOM。
3. **不要用 `$Home` 当参数名**（只读自动变量），用 `-DshHome`。**不要在 param 默认值里用 `$PSScriptRoot`**（此时为空）。
4. **子进程要看到同一个 `DSH_HOME`**。否则 `dsh plugin` 会去操作 `%USERPROFILE%\.dsh`，污染本机原版数据。
5. **PATH 里没有 `pnpm`**。用 `corepack pnpm <cmd>`，或在 profile 目录里直接跑 `corepack pnpm add "file:<仓库路径>"`。
6. **验 GUI 前先 `Remove-Item Env:\ELECTRON_RUN_AS_NODE`**。DSH Host 会给子进程注入这个变量，Electron 会退化成 node 模式静默退出。
7. **改 `cordis.patch.yml` 里的插件名或 `config` 字段前，先对照运行时树里的 `static Config`**。字段名写错会直接抛校验错误，不会静默忽略。
8. **提交信息用 UTF-8 无 BOM 文件**（`[IO.File]::WriteAllText(..., UTF8Encoding($false))` + `git commit -F`），否则主题行会带 `﻿`。

- **版本号**：统一用预发布编号——迭代期 `<X.Y.Z>-alpha.<N>`（`<N>` 为纯数字，从 1 起，每次改动只递增 1，点号不可省）；确认正式版时去掉后缀直接写 `<X.Y.Z>`；不再使用 `rc` / `beta` 通道。改 `package.json` 的 `version` 必须同时改 `CHANGELOG.md` 顶部条目（`## <版本> — <日期>`），`tools/ops-verify.ps1` 会校验两者一致。`package.json` 不加 `exports`。
- **改 `.ps1` 后必须复核 BOM**：本仓库脚本是 UTF-8 with BOM（PS 5.1 否则按 ANSI 读中文直接语法错）。`edit` 类工具会悄悄去掉 BOM，改完用 `[IO.File]::WriteAllText($p,$t,(New-Object Text.UTF8Encoding($true)))` 重写并验证前三字节 `EF BB BF`。
- **文本类文件必须 UTF-8 无 BOM + LF**：`.md` / `.json` / `.yml` / `.gitattributes` 一律 `UTF8Encoding($false)` 写盘并把 CRLF 归一成 LF（`.gitattributes` 已钉 `*.md/*.yml/*.json text eol=lf`）。只有 `.ps1` / `.cmd` 用 BOM + CRLF。`tools/ops-verify.ps1` 的「编码格式」分区会对全仓逐文件校验，混用会直接 FAIL。
- **沟通深度四档的契约单一数据源是 `settings/comm-depth.json`**：改档位文案、值域、默认值或切换口令，先改 JSON，再同步 `cordis.patch.yml` 的 `persona.prefix` 与 `docs/comm-depth.md`；三处不一致 `ops-verify.ps1` 会拦。四档只改表达方式，**不得改动三道闸门与 L0–L4 原文**。
## 不要做

- 不要改宿主（`apps\desktop-host`、`apps\desktop`）。本仓库只做 profile 层预设；宿主改动无法随预设分发，也无法适配原生 dsh。
- 不要在预设里打开 `tool-plugin-manager` / `tool-plugin-market`（运维模式不负责扩展 DSH）。
- 不要把 `apply_patch` 打开（`tool-fs` 的 `applyPatch: false` 是有意的：运维场景逐处 edit 更可审计）。

## 更多

- 机制与「加工具/加技能/加子模式」的方法：`docs/design-notes.md`
- 现状、验证证据、踩坑表、下一步候选：`docs/HANDOFF.md`

# dsh-ops —— DSH 的「运维模式」预设

给 [DSH](https://github.com/deepseek-ai/deepseek-harness) 加一个面向现场运维的 agent 模式：**先取证后动手、只读优先、变更必带备份与回滚、结论结构化**。

- **纯声明式**：一个 `cordis.patch.yml` + 三份技能文档，没有宿主代码、没有 native 依赖、不写注册表。
- **不改他人**：只 `insert` 一行 `@deepseek-ai/dsh-agent-preset`，不动 profile 里任何已有行，卸载即消失。
- **两边通用**：同一份目录既能装进原生 dsh 的 profile，也能装进 `dsh-move` 便携版的 `.dsh` —— 因为「模式」本身就是 profile 层的一行配置。

## 目录

| 路径 | 作用 |
|---|---|
| `package.json` | 包声明 + `dsh.bundle.patch` 指向下面的 patch |
| `cordis.patch.yml` | 唯一一条 `insert`：`preset-ops`（`id: ops`、`name: 运维模式`、`order: 30`）+ 人设 + 工具面 |
| `skills/ops-host-triage` | 只读取证清单：系统基线、服务进程、端口连接、磁盘日志、计划任务自启、网络/DNS/代理/时间、防火墙 |
| `skills/ops-change-safety` | 变更单模板、备份与回滚命令、四步复验、七条陷阱 |
| `skills/ops-incident-report` | 七段运维报告骨架 |
| `tools/install-preset.ps1` | 一条命令装进指定 profile（装包 → 并入 bundles → dump-config 自检） |
| `tools/check-preset.mjs` | 校验 patch 里每个插件名都能在指定 DSH 运行时树里解析 |
| `tools/verify.ps1` | 三段自检：插件名解析 / `--dump-config` 组合 / 冷启动无 stderr |
| `docs/HANDOFF.md` | 交接文档：现状、验证证据、坑、下一步 |

## 安装

**原生 dsh（默认 `%USERPROFILE%\.dsh`、profile `desktop`）**

```powershell
powershell -ExecutionPolicy Bypass -File tools\install-preset.ps1
```

**dsh-move 便携版**

```powershell
powershell -ExecutionPolicy Bypass -File tools\install-preset.ps1 `
  -DshHome 'E:\DSH-Move\.dsh' `
  -DshBin  'E:\DSH-Move\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' `
  -Node    'E:\DSH-Move\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
```

装完重启 DSH，「模式」下拉里多出 **运维模式**。

手工等价步骤（排查用）：

1. `dsh plugin --profile <profile> add "file:<本仓库绝对路径>"`（本机 PATH 没有 `pnpm` 时，在 `<DSH_HOME>\profiles\<profile>` 里跑 `corepack pnpm add "file:<本仓库绝对路径>"`）。
2. 在 `<DSH_HOME>\profiles\<profile>\package.json` 的 `dsh.profile.bundles` 里追加 `"@dsh-ops/preset"`。
3. `dsh --profile <profile> --dump-config | Select-String preset-ops` 应能命中。

## 自检

```powershell
powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -Boot
```

默认拿 `H:\DSH\01word\build\payload\DSH-Move` 当参照运行时；换机器用 `-DshRoot 'E:\Deepseek'` 或直接 `-Node` / `-DshBin` 指定。

## 这个模式做什么、不做什么

做：取证与排障（只读）、变更执行（带备份与复验）、计划模式出方案、定时巡检、多主机并行、长会话不丢上下文、结构化报告与 Office 交付。

不做：不改宿主、不加 UI、不做 LAN 共享/远程访问（那是宿主层的事，只在 dsh-move 里能改）、不托管凭据、不带审计流水（后续可做插件）。

模式 != 权限。权限仍是会话级（只读 / 工作区可写 / 完全访问），模式和权限分开选。

## 版本

- 自检基线：`dsh 0.2.2-rc.5`（每个插件名都在该版本运行时树里实测存在）。
- 上游升到 `0.2.3-rc.1` 时需要复检插件名漂移，见 `docs/HANDOFF.md`。

## 许可

`cordis.patch.yml` 里的行名与结构参考上游 DSH 的 `packages/bundle/web-app/presets/standard.patch.yml`（MIT，Copyright (c) 2026 DeepSeek）。本仓库新增部分同样以 MIT 发布，见 `LICENSE`。

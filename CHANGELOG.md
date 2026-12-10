# 变更记录

## 1.0.0 — 2026-12-04

首个独立版本，从 `dsh-move` 仓库（`H:\DSH\01word\bundles\dsh-ops-preset`）迁出为单独项目。

- 预设 `ops`（显示名「运维模式」，`order: 30`）：`@deepseek-ai/dsh-agent-preset` 单行声明。
- 人设八条：先取证后动手 / 只读优先 / 变更三步（备份→执行→复验）/ 命令可复制 / 结论结构化 / 不猜环境 / 危险操作先给影响面 / 中文回答保命令原文。
- 工具面：`tool-pwsh`（Windows）/ `tool-bash`（其他平台）、`tool-fs`（关闭 `applyPatch`）、`tool-fs-search`、`tool-jobs`、`tool-schedule`、`tool-skill`、`tool-web`（fetch）、`tool-todo`、`tool-ask-user`、`tool-goal` + `command-goal`、`plan-mode`、`compaction` 组、`delegation` 组（subagent / subagent_fork / workflow）、`present`、`tool-office`；插件管理工具默认 `disabled`。
- 技能三份：`ops-host-triage`、`ops-change-safety`、`ops-incident-report`。
- 工具链：`tools/install-preset.ps1`（装包 + 并入 bundles + dump-config 自检）、`tools/check-preset.mjs`（插件名解析）、`tools/verify.ps1`（三段自检，含冷启动）。
- 包名从 `@dsh-move/dsh-ops-preset` 改为 `@dsh-ops/preset`。

验证（本机实测，基线 dsh 0.2.2-rc.5）：

- `tools/verify.ps1 -Boot` 三段全 PASS（29 个插件名解析、`--dump-config` 出现 `preset-ops` 与「运维模式」、冷启动 stderr 为空）。
- `tools/install-preset.ps1` 从零安装到一个不存在的 profile：初始化 → `corepack pnpm add` → 写 `dsh.profile.bundles` → dump-config 自检 ✓，exit 0。

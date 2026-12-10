# 机制笔记：DSH 的「模式」是怎么长出来的

这份笔记解释本仓库为什么只有一个 YAML，以及要往这个模式里加东西时该改哪里。所有路径都指向本机上的上游源码树
`H:\DSH\01word\deepseek-harness-dsh-v0.2.2-rc.5\`（版本 `0.2.2-rc.5`），以及便携运行时
`H:\DSH\01word\build\payload\DSH-Move\resources\app\dsh\`。

## 1. 一行配置 = 一个模式

```
packages/preset/agent-preset/src/index.ts       ← 预设插件本体（30 行）
```

全部内容就是：

```ts
static Config = z.object({
  id: z.string().required(),
  name: z.string(),
  description: z.string(),
  order: z.number(),
  plugins: z.array(z.any()).required(),
})
async *[Service.init]() { yield await this.ctx.agentPresets.register(this.config) }
```

也就是说：**`plugins` 数组里的每一项都是一条 Cordis 插件行**，`agentPresets.register()` 只是把它们打包成「一个模式」登记到注册表。模式下拉里看到的每一项，对应注册表里一条这样的记录。

推论（很重要）：

- 加模式 = 加一行 `@deepseek-ai/dsh-agent-preset`，**不需要写 JS**。
- 模式的能力 = 那行 config 里 `plugins` 数组声明了哪些工具。
- 模式不会加载 profile 里没有的能力。比如 profile 的 bundles 里没有 `@deepseek-ai/dsh-tool-office`，你在预设里写了也不会生效（行找不到包会报错）。

## 2. 从文件到下拉：四段

```
profile 的 package.json
  dsh.profile.bundles: ["@deepseek-ai/dsh-base", "@deepseek-ai/dsh-web-app", "@dsh-ops/preset"]
        │
        ▼  每个 bundle 的 package.json 里 dsh.bundle.patch 指向一个 cordis.patch.yml
        │
   patch 层叠加（依次 apply；本仓库只有一条 insert）
        │
        ▼  Cordis loader 得到完整的插件行树
        │
   行 `preset-ops` → 插件 `@deepseek-ai/dsh-agent-preset` 激活 → agentPresets.register(config)
        │
        ▼  客户端从 host 读注册表
   packages/client/ui-agent-preset/  ← 渲染「模式」下拉
```

内置七个模式（标准 / PTC / 极简 / 创造 / 红队 / 无限制 / 无限制·子任务）走的是同一条链路：
`packages/bundle/web-app/presets/*.patch.yml` 里各有一条 `insert`（`standard.patch.yml` 137 行，是最完整的抄写模板）。
注册表插件本体在 `packages/bundle/web-app/cordis.patch.yml:617-618`（`id: agent-preset-registry`）。

内置模式的中文名不是写死在预设里，而是客户端本地化表给的（`packages/client/ui-agent-preset/src/client/locales.ts`
里的 `presetStandardName: '标准模式'` 等）。**我们的模式自带中文名**，因为 `config.name` 直接是字符串。

## 3. 为什么不能只靠插件做「远程运维」

`apps/desktop-host/src/index.ts:34` 里，桌面 Host 启动子进程的参数是硬编码的：

```ts
args: ['--no-open', '--host', '127.0.0.1', '--port', '0']
```

`:135` 回报给 Electron 的 URL 也写着 `127.0.0.1`。所以：

- 端口不冲突（`--port 0` 让 OS 分配，这是 dsh-move 与原生 dsh 能双开的原因）。
- 但**外部机器进不来**。要 LAN 共享必须改宿主（`--host <网卡IP>`，并把回报 URL 跟着改，否则本地窗口白屏）。

这是宿主层能力，预设层做不到，也不该塞进预设。dsh-move 里改得动，原生 dsh 里改不动——这是「模式两边通用、远程访问只在小范围内可用」的边界来源。

## 4. 往模式里加东西

### 加一个工具

1. 先确认包里存在：`Test-Path <runtime>\node_modules\@deepseek-ai\<pkg>\package.json`（用 `tools/check-preset.mjs` 批量验证）。
2. 在 `cordis.patch.yml` 的 `plugins:` 里加一行 `- id: ... / name: '@deepseek-ai/<pkg>'`，需要的话带 `config:`。
3. `Config` 字段名以该包的源码为准（`packages/<area>/<pkg>/src/index.ts` 顶部的 `static Config = z.object({...})`）。字段名写错不会静默忽略，会直接抛校验错误。
4. 跑 `tools/verify.ps1`。

平台差异用 `disabled: !!js process.platform === 'win32'` 这类表达式，`!!js` 是上游 loader 支持的 JS 标签（`cordis.patch.yml` 大量使用）。

### 加一份技能

1. 建 `skills/<skill-id>/SKILL.md`，必须有 YAML front matter：

```yaml
---
name: <skill-id>
description: Use when ...
---
```

2. 技能目录是通过 `skill-filesystem` 的 `customSkillDirs` 注册的，路径用 `createRequire(baseUrl).resolve('@dsh-ops/preset/package.json')` 反查包位置——**这就是 `package.json` 里刻意不写 `exports` 字段的原因**：写了会挡住 `package.json` 子路径解析，`customSkillDirs` 就指不到目录。
3. 技能是「按需加载」：名字和 description 进系统提示的工具目录，模型判断需要才读全文。所以 description 要写清触发场景（「排查某台主机」而不是「运维文档」）。

### 加一个子模式（比如只读的「巡检模式」）

复制一条 `insert`，改 `id`（`preset-patrol`）与 `config.id`（`patrol`），`plugins` 里去掉所有写入类工具（`tool-fs` 的写能力、`tool-pwsh`），保留只读面即可。`order` 决定下拉里的排序。

### 改人设

`persona` 行的 `config.prefix`（`suffix` 留空）。人设是**模式级**的，会拼在系统提示最前面；`agent-instructions` 那行负责读项目里的 `AGENTS.md`（`maxBytes: 65536`）。

## 5. 调试三板斧

```powershell
# 1) 只看组合结果（不启动服务、不装包）：把 patch 临时叠加到任意 profile
node lib\bin.js --profile web --patch <本仓库>\cordis.patch.yml --dump-config > dump.log

# 2) 看装进 profile 后的真实组合
node lib\bin.js --profile <profile> --dump-config

# 3) 真启动一次，看有没有行激活失败（stderr 非空就是有）
node lib\bin.js --profile <profile> --no-open --host 127.0.0.1 --port 0
```

`tools/verify.ps1` 把这三步串起来了，`-Boot` 打开第三步。

## 6. 版本漂移检查清单（上游升级后照做）

上游从 `0.2.2-rc.5` 到 `0.2.3-alpha.3` 的实际变化已经查过：**预设机制本身没变**（`@deepseek-ai/dsh-agent-preset` 的 Config 与 `insert` 写法一致），需要复检的是插件名与字段：

| 检查点 | 怎么做 |
|---|---|
| 插件包改名/合并 | `tools/check-preset.mjs`（会列出解析不到的名字） |
| `Config` 字段变化 | 对照 `packages/<pkg>/src/index.ts` 的 `static Config`，或直接 `--dump-config` 看是否报校验错 |
| 工具默认开关变化 | 对照 `packages/bundle/web-app/presets/standard.patch.yml` 的 `disabled` / `config` |
| 新增能力要不要进运维模式 | 看上游 `presets/standard.patch.yml` 与 release notes，例如 `apply_patch`（我们刻意关闭） |
| Node 版本门槛 | 上游 `0.2.3-alpha.2` 起要求 Node ≥ 24.22.3 或 ≥ 26.13.1；dsh-move 便携包里的 runtime 需同步 |

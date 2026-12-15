// 运行时自检：把 lib/prefs.js 放进一个临时目录里真跑一遍。
//
// 为什么不在原地 import：本 bundle 不带 node_modules，裸导入（schemastery / dsh-tools）必须
// 借宿主的运行时树解析。所以这里在临时目录里造一个最小的包布局——
//   <tmp>/node_modules/@deepseek-ai/{schemastery,dsh-tools,...}  → 指到 payload 真目录
//   <tmp>/lib/prefs.js                                         → 拷自本 bundle
//   <tmp>/settings/*.json                                      → 拷自本 bundle
// 于是裸导入按宿主的真实现解析，而 settingsDir 的相对定位（../settings）仍然成立。
// 临时目录用完即删，不在仓库里留任何东西。
//
// 用法：node tools/plugin-selftest.mjs <dshPkgDir>
//   例：node tools/plugin-selftest.mjs <root>\resources\app\dsh\node_modules\@deepseek-ai\dsh
import { existsSync, mkdirSync, mkdtempSync, cpSync, rmSync, symlinkSync } from 'node:fs'
import { createRequire } from 'node:module'
import { tmpdir } from 'node:os'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const bundleRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const dshPkgDir = process.argv[2] ?? process.env.DSH_PKG_DIR ?? ''
if (!dshPkgDir || !existsSync(join(dshPkgDir, 'package.json'))) {
  console.error('plugin-selftest: 缺少 dsh 包目录参数（<payload>/node_modules/@deepseek-ai/dsh）')
  process.exit(2)
}

const requireFromDsh = createRequire(join(dshPkgDir, 'package.json'))

/** 需要借宿主解析的包（prefs.js 直接导入的两个 + 它们的核心依赖）。 */
const SHARED = ['@deepseek-ai/schemastery', '@deepseek-ai/dsh-tools', '@deepseek-ai/cordis']

const failures = []
let checks = 0
function check(name, ok, detail = '') {
  checks += 1
  if (ok) return
  failures.push(`${name}${detail ? ` — ${detail}` : ''}`)
}

/** 造临时运行时布局，返回 prefs.js 的文件 URL。 */
function stage() {
  const root = mkdtempSync(join(tmpdir(), 'ops-prefs-selftest-'))
  mkdirSync(join(root, 'node_modules', '@deepseek-ai'), { recursive: true })
  mkdirSync(join(root, 'lib'), { recursive: true })
  for (const name of SHARED) {
    symlinkSync(packageDir(name), join(root, 'node_modules', ...name.split('/')), 'junction')
  }
  cpSync(join(bundleRoot, 'lib', 'prefs.js'), join(root, 'lib', 'prefs.js'))
  cpSync(join(bundleRoot, 'settings'), join(root, 'settings'), { recursive: true })
  return root
}

/** 定位包目录：优先 package.json 子路径，被 exports 挡住时从主入口向上找。 */
function packageDir(name) {
  try {
    return dirname(requireFromDsh.resolve(`${name}/package.json`))
  } catch {
    let dir = dirname(requireFromDsh.resolve(name))
    while (dir && !existsSync(join(dir, 'package.json'))) {
      const parent = dirname(dir)
      if (parent === dir) break
      dir = parent
    }
    return dir
  }
}

/** 假的 configEditor：把 edit(entry, change) 的结果记下来，并当成「已写盘」（写回同一个对象）。 */
function fakeEditor(state) {
  const calls = []
  return {
    calls,
    state,
    async edit(entry, change) {
      calls.push({ entryId: entry?.options?.id, patch: change({ ...state }) })
      Object.assign(state, change({ ...state }))
    },
  }
}

/** volatile 值在 schema 解析后仍是包装对象，断言前先取出普通值。 */
function unwrap(value) {
  return value && typeof value.get === 'function' ? value.get() : value
}

/** 用 getter 包一层，模拟 volatile 值在运行期被读到最新值。 */
function liveConfig(state) {
  const view = {}
  for (const key of Object.keys(state)) {
    Object.defineProperty(view, key, { enumerable: true, get: () => state[key] })
  }
  return view
}

const root = stage()
try {
  const prefs = await import(pathToFileURL(join(root, 'lib', 'prefs.js')).href)

  // ── 1. 契约常量 ────────────────────────────────────────────────────────────
  const { readFile } = await import('node:fs/promises')
  const depth = JSON.parse(await readFile(join(root, 'settings', 'comm-depth.json'), 'utf8'))
  const firstRun = JSON.parse(await readFile(join(root, 'settings', 'first-run.json'), 'utf8'))

  check('四档 id 顺序与契约一致', prefs.LEVEL_IDS.join(',') === 'level_1_weishi,level_2_shitu,level_3_yushu,level_4_tongxuan', prefs.LEVEL_IDS.join(','))
  check('默认档位是 level_1_weishi', prefs.DEFAULT_LEVEL === 'level_1_weishi', prefs.DEFAULT_LEVEL)
  check('设置行 id 是 ops-prefs', prefs.ROW_ID === 'ops-prefs', prefs.ROW_ID)
  check('声明版本与 first-run.json 对齐', prefs.DISCLAIMER_VERSION === firstRun.disclaimerVersion, `${prefs.DISCLAIMER_VERSION} vs ${firstRun.disclaimerVersion}`)
  check('四档中文名与 comm-depth.json 对齐', depth.tiers.every((tier) => prefs.LEVEL_LABELS[tier.id] === tier.label))

  // ── 2. Config 默认值 ───────────────────────────────────────────────────────
  const defaults = prefs.Config({})
  check('Config 默认档位兜底为未识', unwrap(defaults.communicationLevel) === 'level_1_weishi', String(unwrap(defaults.communicationLevel)))
  check('Config 默认为「未确认声明」', unwrap(defaults.hasAcceptedFirstRunNotice) === false)
  check('Config 默认已确认版本为 0', unwrap(defaults.disclaimerAcceptedVersion) === 0)
  check('Config 默认空 acceptedAt', unwrap(defaults.acceptedAt) === '')

  // ── 3. 注册四件工具 ────────────────────────────────────────────────────────
  const state = { ...defaults }
  const editor = fakeEditor(state)
  const registered = []
  const ctx = {
    fiber: { entry: { options: { id: 'ops-prefs' } } },
    get: (name) => (name === 'configEditor' ? editor : undefined),
    tools: { register: (tool) => registered.push(tool) },
  }
  prefs.apply(ctx, liveConfig(state))
  const names = registered.map((tool) => tool.name).sort()
  check('注册四件工具', names.join(',') === 'ops_first_run_notice,ops_prefs_accept,ops_prefs_reset,ops_prefs_status', names.join(','))
  const byName = Object.fromEntries(registered.map((tool) => [tool.name, tool]))

  // ── 4. ops_prefs_status：未确认时要求弹窗 ──────────────────────────────────
  const status0 = await byName.ops_prefs_status.execute({}, {})
  check('未确认时 shouldShowNotice 为 true', status0.shouldShowNotice === true)
  check('status 返回档位中文名', status0.communicationLabel === '未识', String(status0.communicationLabel))
  check('status 暴露声明版本对比', status0.disclaimerVersion === 1 && status0.disclaimerAcceptedVersion === 0)

  // ── 5. ops_first_run_notice：文案完整且与阶段一逐字一致 ────────────────────
  const notice = await byName.ops_first_run_notice.execute({}, {})
  check('声明卡标题正确', notice.title === '欢迎使用运维模式预设（开源版）', notice.title)
  check('声明卡四档齐全', notice.levels.length === 4, String(notice.levels.length))
  check('默认推荐未识', notice.levels[0].recommended === true && notice.levels[0].id === 'level_1_weishi')
  check(
    '四档 UI 简介取自 comm-depth.json（与阶段一逐字一致）',
    depth.tiers.every((tier) => notice.levels.find((level) => level.id === tier.id)?.uiIntro === tier.uiIntro),
  )
  for (const block of firstRun.blocks) check(`声明卡含区块 ${block.id}`, notice.noticeText.includes(block.title))
  for (const item of firstRun.blocks.find((block) => block.id === 'disclaimer').items) {
    check(`声明卡含免责条目 ${item.id}`, notice.noticeText.includes(item.title) && notice.noticeText.includes(item.body.slice(0, 12)))
  }
  check('声明卡含反馈邮箱', notice.noticeText.includes('xlixseek@gmail.com'))
  check('声明卡底部提示与主按钮正确', notice.footerHint === firstRun.footer.hint && notice.confirmLabel === '确认并开始使用')

  // ── 6. ops_prefs_accept：写入档位 + 确认标记 ───────────────────────────────
  const accepted = await byName.ops_prefs_accept.execute({ communicationLevel: 'level_3_yushu' }, {})
  check('确认后写入了设置行', editor.calls.length === 1, String(editor.calls.length))
  const patch1 = editor.calls[0]?.patch ?? {}
  check('写入档位 level_3_yushu', patch1.communicationLevel === 'level_3_yushu', String(patch1.communicationLevel))
  check('写入已确认标记', patch1.hasAcceptedFirstRunNotice === true)
  check('写入声明版本 1', patch1.disclaimerAcceptedVersion === 1)
  check('写入档位中文名', patch1.acceptedLevelLabel === '驭术', String(patch1.acceptedLevelLabel))
  check('写入 ISO 时间', /^\d{4}-\d{2}-\d{2}T/.test(String(patch1.acceptedAt)), String(patch1.acceptedAt))
  check('确认后不再要求弹窗', accepted.shouldShowNotice === false)
  check('确认结果回显新档位', accepted.communicationLevel === 'level_3_yushu' && accepted.communicationLabel === '驭术')

  const status1 = await byName.ops_prefs_status.execute({}, {})
  check('后续新会话读到已确认状态（不重复弹窗）', status1.hasAcceptedFirstRunNotice === true && status1.shouldShowNotice === false)
  const notice2 = await byName.ops_first_run_notice.execute({}, {})
  check('已确认时不再渲染完整声明卡', notice2.shouldShowNotice === false && !notice2.noticeText.includes('必读声明与免责条款'))

  // ── 7. 非法入参拒绝 ────────────────────────────────────────────────────────
  let rejected = false
  try {
    await byName.ops_prefs_accept.execute({ communicationLevel: 'level_9_nope' }, {})
  } catch {
    rejected = true
  }
  check('未知档位被拒绝', rejected)
  rejected = false
  try {
    await byName.ops_prefs_reset.execute({ mode: 'nope' }, {})
  } catch {
    rejected = true
  }
  check('未知重置模式被拒绝', rejected)

  // ── 8. ops_prefs_reset：notice_only 保档、full 回默认 ──────────────────────
  const resetOnce = await byName.ops_prefs_reset.execute({ mode: 'notice_only' }, {})
  check('重看声明后要求再弹窗', resetOnce.shouldShowNotice === true)
  check('notice_only 保留当前档位', resetOnce.communicationLevel === 'level_3_yushu', String(resetOnce.communicationLevel))
  const status2 = await byName.ops_prefs_status.execute({}, {})
  check('notice_only 不改动已保存档位', status2.communicationLevel === 'level_3_yushu')

  const resetFull = await byName.ops_prefs_reset.execute({ mode: 'full' }, {})
  check('full 重置档位回未识', resetFull.communicationLevel === 'level_1_weishi', String(resetFull.communicationLevel))
  const status3 = await byName.ops_prefs_status.execute({}, {})
  check('full 重置后状态一致', status3.communicationLevel === 'level_1_weishi' && status3.hasAcceptedFirstRunNotice === false)

  // ── 9. 没有 configEditor 时给得出可读原因，而不是静默失败 ─────────────────
  const noEditor = []
  prefs.apply(
    {
      fiber: { entry: { options: { id: 'ops-prefs' } } },
      get: () => undefined,
      tools: { register: (tool) => noEditor.push(tool) },
    },
    liveConfig({ ...defaults }),
  )
  let message = ''
  try {
    await noEditor.find((tool) => tool.name === 'ops_prefs_accept').execute({ communicationLevel: 'level_2_shitu' }, {})
  } catch (error) {
    message = String(error?.message ?? error)
  }
  check('缺少 configEditor 时抛出可读错误', message.includes('设置无法保存'), message)

  // ── 10. 未挂到 profile 条目时同样给得出原因 ────────────────────────────────
  const noEntry = []
  prefs.apply(
    { fiber: {}, get: () => editor, tools: { register: (tool) => noEntry.push(tool) } },
    liveConfig({ ...defaults }),
  )
  message = ''
  try {
    await noEntry.find((tool) => tool.name === 'ops_prefs_accept').execute({ communicationLevel: 'level_2_shitu' }, {})
  } catch (error) {
    message = String(error?.message ?? error)
  }
  check('缺少 profile 条目时抛出可读错误', message.includes('设置无法保存'), message)

  // ── 10.5 动态系统提示词：设置页/快捷胶囊切换后下一轮立即生效 ──────────
  const promptState = {
    communicationLevel: 'level_2_shitu',
    hasAcceptedFirstRunNotice: true,
    disclaimerAcceptedVersion: 1,
    acceptedLevelLabel: '识途',
    acceptedAt: '',
  }
  const promptContexts = []
  const promptCleanups = []
  let promptDisposed = 0
  const promptCtx = {
    fiber: { entry: { options: { id: 'ops-prefs' } } },
    get: (name) =>
      name === 'systemPrompt'
        ? {
            context: (definition) => {
              promptContexts.push(definition)
              return () => {
                promptDisposed += 1
              }
            },
          }
        : undefined,
    effect: (fn) => {
      const cleanup = fn()
      if (typeof cleanup === 'function') promptCleanups.push(cleanup)
    },
    tools: { register: () => {} },
  }
  prefs.apply(promptCtx, liveConfig(promptState))
  check('有 systemPrompt 服务时注册一个动态沟通深度上下文', promptContexts.length === 1, String(promptContexts.length))
  const depthContext = promptContexts[0]
  check(
    '动态上下文名称/顺序/不插值正确',
    depthContext?.name === prefs.DEPTH_CONTEXT_NAME &&
      depthContext?.order === prefs.DEPTH_CONTEXT_ORDER &&
      depthContext?.required === true &&
      depthContext?.interpolate === false,
  )
  const depthText0 = depthContext?.text?.() ?? ''
  check('动态上下文使用当前档位（识途）', depthText0.includes('识途（level_2_shitu）'), depthText0)
  promptState.communicationLevel = 'level_4_tongxuan'
  check('动态上下文随设置实时切换到通玄', depthContext?.text?.().includes('通玄（level_4_tongxuan）'))
  promptState.communicationLevel = 'unknown-value'
  check('动态上下文对未知值兜底未识', depthContext?.text?.().includes('未识（level_1_weishi）'))
  for (const cleanup of promptCleanups) cleanup()
  check('插件卸载时释放动态上下文', promptDisposed === 1, String(promptDisposed))

  // ── 11. patch 里的 disabled 守卫：直接跑 patch 原文，不跑副本 ──────────────
  // 守卫表达式就是「装没装」的唯一判据，所以必须拿 patch 里的原文来验：
  // 未安装 → true（整行跳过，不拖垮启动）；安装好 → false（设置行生效）。
  const patchText = await readFile(join(bundleRoot, 'cordis.patch.yml'), 'utf8')
  const prefsRowMatch = patchText.match(/- id: ops-prefs[\s\S]*?(?=\n\s*\n|\n- |\n# )/)
  const guardMatch = prefsRowMatch?.[0].match(/disabled: !!js (\(\(\) => \{[\s\S]*?\}\)\(\))/)
  check('patch 的 ops-prefs 行带 !!js 守卫表达式', Boolean(guardMatch))
  if (guardMatch) {
    const evaluate = new Function('ctx', 'expr', 'with (ctx) { return eval(expr) }')
    const profileDir = mkdtempSync(join(tmpdir(), 'ops-prefs-profile-'))
    try {
      mkdirSync(join(profileDir, 'node_modules'), { recursive: true })
      await (await import('node:fs/promises')).writeFile(join(profileDir, 'package.json'), '{"name":"probe"}\n')
      const ctx = { baseUrl: pathToFileURL(join(profileDir, 'package.json')).href }
      const guard = (expr) => Boolean(evaluate(ctx, expr))
      check('未安装时守卫为 true（整行跳过，启动不受影响）', guard(guardMatch[1]) === true)
      symlinkSync(bundleRoot, join(profileDir, 'node_modules', 'dsh-ops-preset'), 'junction')
      check('安装后守卫为 false（设置行生效）', guard(guardMatch[1]) === false)
      check(
        '守卫解析到的就是本仓库的 lib/prefs.js',
        createRequire(join(profileDir, 'package.json')).resolve('dsh-ops-preset/lib/prefs.js') === join(bundleRoot, 'lib', 'prefs.js'),
      )
    } finally {
      rmSync(profileDir, { recursive: true, force: true })
    }
  }
} finally {
  rmSync(root, { recursive: true, force: true })
}

if (failures.length > 0) {
  console.error(`plugin-selftest: ${failures.length} / ${checks} 项失败`)
  for (const failure of failures) console.error(`  × ${failure}`)
  process.exit(1)
}
console.log(`plugin-selftest: ${checks} 项全部通过`)

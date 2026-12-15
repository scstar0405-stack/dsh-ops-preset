// 运行时自检：把 lib/toolcheck.js（工具自检行）放进临时目录里真跑一遍。
//
// 套路与 tools/plugin-selftest.mjs 一致：本 bundle 不带 node_modules，裸导入
// （dsh-tools / schemastery）必须借宿主的运行时树解析，所以在临时目录里造一个最小包布局：
//   <tmp>/node_modules/@deepseek-ai/{dsh-tools,schemastery,cordis}  → 指到 payload 真目录
//   <tmp>/lib/*.js                                                  → 拷自本 bundle
//   <tmp>/settings/*.json                                           → 拷自本 bundle
// 这里的关键断言只有一条：**缺口判定只认宿主真实注册的工具**，契约文件少一项不能
// 把「可用」变成「缺」，契约里多一项也不能把「缺」洗成「可用」。
//
// 用法：node tools/toolcheck-selftest.mjs <dshPkgDir>
//   例：node tools/toolcheck-selftest.mjs <root>\resources\app\dsh\node_modules\@deepseek-ai\dsh
import { existsSync, mkdirSync, mkdtempSync, cpSync, rmSync, symlinkSync } from 'node:fs'
import { createRequire } from 'node:module'
import { tmpdir } from 'node:os'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const bundleRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const dshPkgDir = process.argv[2] ?? process.env.DSH_PKG_DIR ?? ''
if (!dshPkgDir || !existsSync(join(dshPkgDir, 'package.json'))) {
  console.error('toolcheck-selftest: 缺少 dsh 包目录参数（<payload>/node_modules/@deepseek-ai/dsh）')
  process.exit(2)
}

const requireFromDsh = createRequire(join(dshPkgDir, 'package.json'))

/** 需要借宿主解析的包（toolcheck.js 直接导入的 dsh-tools + 它的核心依赖）。 */
const SHARED = ['@deepseek-ai/schemastery', '@deepseek-ai/dsh-tools', '@deepseek-ai/cordis']

const failures = []
let checks = 0
function check(name, ok, detail = '') {
  checks += 1
  if (ok) return
  failures.push(`${name}${detail ? ` — ${detail}` : ''}`)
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

/** 造临时运行时布局，返回根目录。 */
function stage() {
  const root = mkdtempSync(join(tmpdir(), 'ops-toolcheck-selftest-'))
  mkdirSync(join(root, 'node_modules', '@deepseek-ai'), { recursive: true })
  for (const name of SHARED) {
    symlinkSync(packageDir(name), join(root, 'node_modules', ...name.split('/')), 'junction')
  }
  cpSync(join(bundleRoot, 'lib'), join(root, 'lib'), { recursive: true })
  cpSync(join(bundleRoot, 'settings'), join(root, 'settings'), { recursive: true })
  return root
}

/** 假注册表：默认按 0.2.2-rc5 的 schemas() 形状；可切到 0.3.0-rc2 的 getAll(scope)。 */
function fakeCtx(names, mode = 'schemas') {
  const registered = []
  const calls = []
  const definitions = (scope) => {
    calls.push(scope)
    return names.map((name) => ({ name, description: 'fake', parameters: {} }))
  }
  const tools = mode === 'getAll'
    ? { register: (tool) => registered.push(tool), getAll: definitions }
    : mode === 'definitions'
      ? { register: (tool) => registered.push(tool), definitions }
      : { register: (tool) => registered.push(tool), schemas: definitions }
  return { registered, calls, tools }
}

const root = stage()
try {
  const toolcheck = await import(pathToFileURL(join(root, 'lib', 'toolcheck.js')).href)
  const core = await import(pathToFileURL(join(root, 'lib', 'toolcheck-core.js')).href)
  const { readFile } = await import('node:fs/promises')
  const contract = JSON.parse(await readFile(join(root, 'settings', 'tool-selfcheck.json'), 'utf8'))

  // ── 1. 常量与契约结构 ──────────────────────────────────────────────────────
  check('设置行 id 是 ops-toolcheck', toolcheck.ROW_ID === 'ops-toolcheck', toolcheck.ROW_ID)
  check('工具名是 ops_tool_snapshot', toolcheck.TOOL_NAME === 'ops_tool_snapshot', toolcheck.TOOL_NAME)
  check('声明 inject = tools（否则拿不到注册表）', Array.isArray(toolcheck.inject) && toolcheck.inject.includes('tools'))
  check('loadContract() 读到 settings/tool-selfcheck.json', toolcheck.loadContract()?.contract === 'ops-toolcheck')

  const categoryIds = new Set(contract.categories.map((category) => category.id))
  const strayCategory = contract.tools.filter((tool) => !categoryIds.has(tool.category))
  check('每个工具的分类都在 categories 里声明过', strayCategory.length === 0, strayCategory.map((tool) => tool.name).join(','))
  const excludedNames = new Set(contract.excluded.map((entry) => entry.name))
  const overlap = contract.tools.filter((tool) => excludedNames.has(tool.name))
  check('excluded 项没有同时出现在 tools 里', overlap.length === 0, overlap.map((tool) => tool.name).join(','))
  const badPlatform = contract.tools.filter((tool) => !['any', 'win32', 'posix'].includes(tool.platform))
  check('工具的 platform 只允许 any / win32 / posix', badPlatform.length === 0, badPlatform.map((tool) => tool.name).join(','))
  const selfEntry = contract.tools.find((tool) => tool.name === 'ops_tool_snapshot')
  check('契约把 ops_tool_snapshot 自己列为必用项', selfEntry?.level === 'required')
  check('契约把 apply_patch 标为有意关闭（不是缺口）', excludedNames.has('apply_patch'))
  check('分类级降级文案齐全（每类都有 degrade 与 fix）',
    contract.categories.every((category) => typeof category.degrade === 'string' && category.degrade.length > 0 && typeof category.fix === 'string' && category.fix.length > 0))

  // ── 2. 平台过滤：对侧 shell 不参与核对 ─────────────────────────────────────
  const winPlan = core.planExpectations(contract, 'win32')
  const linuxPlan = core.planExpectations(contract, 'linux')
  check('Windows 预期清单不含 bash', !winPlan.expected.some((tool) => tool.name === 'bash'))
  check('Linux 预期清单不含 pwsh', !linuxPlan.expected.some((tool) => tool.name === 'pwsh'))
  check('两侧预期数量相同（各换一个 shell）', winPlan.expected.length === linuxPlan.expected.length, `${winPlan.expected.length} vs ${linuxPlan.expected.length}`)
  check('预期清单不含 excluded 项', !winPlan.expected.some((tool) => excludedNames.has(tool.name)))

  // ── 3. 全齐：verdict ok，角标带分子分母 ────────────────────────────────────
  const all = winPlan.expected.map((tool) => tool.name)
  const ctx1 = fakeCtx(all)
  toolcheck.apply(ctx1)
  const tool = ctx1.registered.find((entry) => entry.name === 'ops_tool_snapshot')
  check('注册了 ops_tool_snapshot', Boolean(tool))
  check('工具声明了 output { schema, render }', typeof tool?.output?.render === 'function' && Boolean(tool?.output?.schema))
  const ok0 = await tool.execute({ reason: 'session-start' }, {})
  check('全齐时 verdict = ok', ok0.verdict === 'ok', ok0.verdict)
  check('全齐时 availableCount = expectedTotal', ok0.availableCount === ok0.expectedTotal, `${ok0.availableCount}/${ok0.expectedTotal}`)
  check('角标形如「工具 已核检 N/M」', /^工具 已核检 \d+\/\d+/.test(ok0.badge), ok0.badge)
  check('全齐时不报必用缺口', ok0.missingRequired.length === 0 && !ok0.notice.includes('必用缺'), ok0.notice)
  check('首轮 notice 不列可选工具缺口', !ok0.notice.includes('office_render') && !ok0.notice.includes('web_search'), ok0.notice)
  check('首轮 recheckLine 为空（不刷屏）', ok0.recheckLine === '')

  // ── 4. 压缩后复检：显式「已重新核对当前工具集」+ 与上次一致 ────────────────
  const recheck = await tool.execute({ reason: 'after-compaction' }, {})
  check('压缩后复检带「已重新核对当前工具集」', recheck.recheckLine === '已重新核对当前工具集。', recheck.recheckLine)
  check('压缩后复检写「与压缩前一致」', recheck.changeSummary === '新增 0 项、减少 0 项', recheck.changeSummary)
  check('压缩后 notice 以复检句开头', recheck.notice.startsWith('已重新核对当前工具集。'), recheck.notice)

  // ── 5. 必用缺失：点名 + 降级 + 角标收缩 ───────────────────────────────────
  // 同时去掉 pwsh（必用）与 office_render（可选），一次装好两种缺口的现场：
  // 必用缺 → blocked，可选缺 → degraded，两个分支各自断言。
  const withoutShell = all.filter((name) => name !== 'pwsh' && name !== 'office_render')
  const ctx2 = fakeCtx(withoutShell)
  toolcheck.apply(ctx2)
  const tool2 = ctx2.registered.find((entry) => entry.name === 'ops_tool_snapshot')
  const gap = await tool2.execute({ reason: 'first-turn' }, {})
  check('缺 pwsh 时 verdict = blocked', gap.verdict === 'blocked', gap.verdict)
  check('缺 pwsh 时 missingRequired 点名', gap.missingRequired.includes('pwsh'), gap.missingRequired.join(','))
  check('缺 pwsh 时 notice 给降级路径', gap.notice.includes('必用缺') && gap.notice.includes('降级'), gap.notice)
  check('缺 pwsh 时角标不超过 48 字（不刷屏）', gap.badge.length <= 48, `${gap.badge.length}: ${gap.badge}`)
  check('missing 里带 fix 文案（补齐方式）', gap.missing.find((entry) => entry.name === 'pwsh')?.fix.length > 0)

  // ── 6. 任务缺口：need 点名 → blocked / degraded 两条分支 ──────────────────
  const blocked = await tool2.execute({ reason: 'task-gap', need: ['pwsh'] }, {})
  check('need 里缺必用工具 → verdict blocked', blocked.verdict === 'blocked', blocked.verdict)
  check('blocked 文案写"做不下去"并给补齐方式', blocked.notice.includes('做不下去') && blocked.notice.includes('补齐方式'), blocked.notice)
  check('blocked 文案带复检句', blocked.recheckLine === '已重新核对当前工具集。')

  const degraded = await tool2.execute({ reason: 'task-gap', need: ['office_render'] }, {})
  check('need 里缺可选工具 → verdict degraded', degraded.verdict === 'degraded', degraded.verdict)
  check('degraded 文案给替代方案', degraded.notice.includes('替代方案'), degraded.notice)

  const satisfied = await tool2.execute({ reason: 'task-gap', need: ['read'] }, {})
  check('need 全在时 verdict ok 并允许继续', satisfied.verdict === 'ok' && satisfied.notice.includes('继续'), satisfied.notice)

  // ── 7. 菜单全表：逐项状态 + 契约外额外工具 ────────────────────────────────
  const withExtra = [...withoutShell, 'bash', 'acp_status']
  const ctx3 = fakeCtx(withExtra)
  toolcheck.apply(ctx3)
  const tool3 = ctx3.registered.find((entry) => entry.name === 'ops_tool_snapshot')
  const menu = await tool3.execute({ reason: 'menu' }, {})
  check('菜单表含表头与状态列', menu.table.includes('| 分类 | 工具 | 状态 |'))
  check('菜单表把缺失工具标成「缺」', /\| 命令执行 \| `pwsh`（必用） \| 缺 \|/.test(menu.table), menu.table.split('\n').find((line) => line.includes('pwsh')) ?? '')
  check('菜单表把额外工具单列一节', menu.extra.includes('acp_status') && menu.table.includes('契约外的额外工具'), menu.extra.join(','))
  check('菜单表声明「表里可用的工具才允许写进结论」', menu.table.includes('才允许写进结论'))
  check('菜单表说明 excluded 不算缺口', menu.table.includes('预设有意关闭') && menu.table.includes('apply_patch'))

  // ── 7.5 0.3.0-rc2 的 getAll(scope) 与动态 CUA 工具 ────────────────────────
  const agentA = { id: 'agent-a' }
  const agentB = { id: 'agent-b' }
  const rc2Ctx = fakeCtx(all, 'getAll')
  toolcheck.apply(rc2Ctx)
  const toolRc2 = rc2Ctx.registered.find((entry) => entry.name === 'ops_tool_snapshot')
  const rc2Off = await toolRc2.execute({ reason: 'session-start' }, { agent: agentA })
  check('rc2 形状 getAll(scope) 能取到契约内工具', rc2Off.availableCount === rc2Off.expectedTotal, `${rc2Off.availableCount}/${rc2Off.expectedTotal}`)
  check('取工具名时把 exec.agent 传给 getAll(scope)', rc2Ctx.calls.at(-1) === agentA)

  const withCua = [...all, 'cua_run_code']
  const cuaCtx = fakeCtx(withCua, 'getAll')
  toolcheck.apply(cuaCtx)
  const toolCua = cuaCtx.registered.find((entry) => entry.name === 'ops_tool_snapshot')
  const cuaOn = await toolCua.execute({ reason: 'session-start' }, { agent: agentA })
  check('CUA 开启时动态工具进入分母且算可用', cuaOn.expectedTotal === all.length + 1 && cuaOn.availableCount === all.length + 1, `${cuaOn.availableCount}/${cuaOn.expectedTotal}`)
  check('CUA 开启时不再被误报为契约外额外工具', !cuaOn.extra.includes('cua_run_code'), cuaOn.extra.join(','))
  check('CUA 开启时角标真实反映动态后的总数', cuaOn.badge.startsWith(`工具 已核检 ${all.length + 1}/${all.length + 1}`), cuaOn.badge)
  const cuaMenu = await toolCua.execute({ reason: 'menu' }, { agent: agentA })
  check('菜单表把已挂载的 CUA 标为可用', /\| 桌面自动化（动态） \| `cua_run_code` \| 可用 \|/.test(cuaMenu.table), cuaMenu.table.split('\n').find((line) => line.includes('cua_run_code')) ?? '')

  const cuaOffSameAgent = await toolRc2.execute({ reason: 'after-compaction' }, { agent: agentA })
  check('压缩后按同一 agent 比较能发现 CUA 动态工具减少', cuaOffSameAgent.notice.includes('减少 cua_run_code'), cuaOffSameAgent.notice)
  check('CUA 关闭后分母回到固定契约数', cuaOffSameAgent.expectedTotal === all.length, `${cuaOffSameAgent.availableCount}/${cuaOffSameAgent.expectedTotal}`)

  const cuaOnAgain = await toolCua.execute({ reason: 'after-compaction' }, { agent: agentA })
  check('同一 agent 重新开启 CUA 能发现动态工具新增', cuaOnAgain.notice.includes('新增 cua_run_code'), cuaOnAgain.notice)

  const otherAgent = await toolCua.execute({ reason: 'after-compaction' }, { agent: agentB })
  check('不同 agent 的签名互不串线', otherAgent.changeSummary === '本次未与上次比较', otherAgent.changeSummary)

  const cuaGap = await toolRc2.execute({ reason: 'task-gap', need: ['cua_run_code'] }, { agent: agentA })
  check('CUA 未挂载且任务需要时报可选缺口', cuaGap.verdict === 'degraded' && cuaGap.notice.includes('替代方案'), `${cuaGap.verdict} ${cuaGap.notice}`)
  check('CUA 缺口文案带专门的降级与修复说明', cuaGap.notice.includes('桌面手动操作') && cuaGap.need[0]?.fix.includes('ui-cua.enabled'), cuaGap.notice)
  const cuaMenuOff = await toolRc2.execute({ reason: 'menu' }, { agent: agentA })
  check('CUA 未挂载时菜单标为按需而不是缺口/不适用', /\| 桌面自动化（动态） \| `cua_run_code` \| 按需（当前未挂载） \|/.test(cuaMenuOff.table), cuaMenuOff.table.split('\n').find((line) => line.includes('cua_run_code')) ?? '')

  const rc5DefsCtx = fakeCtx(all, 'definitions')
  check('0.2.2-rc5 的 definitions(scope) 形状仍可解析', toolcheck.mountedToolNames(rc5DefsCtx, agentA).length === all.length)
  check('定义查询同样传入作用域', rc5DefsCtx.calls.at(-1) === agentA)
  const mixedCtx = {
    tools: {
      schemas: () => all.map((name) => ({ name })),
      getAll: (scope) => [...all, scope === agentA ? 'cua_run_code' : ''].filter(Boolean).map((name) => ({ name })),
    },
  }
  check('同时存在时优先用 getAll(scope) 的 agent 视图', toolcheck.mountedToolNames(mixedCtx, agentA).includes('cua_run_code'))

  // ── 8. 注册表不可用时给得出可读原因，而不是空清单 ─────────────────────────
  let message = ''
  try {
    toolcheck.mountedToolNames({ tools: {} })
  } catch (error) {
    message = String(error?.message ?? error)
  }
  check('注册表没有 schemas/definitions 时抛可读错误', message.includes('无法核对当前工具集'), message)
  message = ''
  try {
    toolcheck.mountedToolNames({})
  } catch (error) {
    message = String(error?.message ?? error)
  }
  check('完全没有 tools 服务时抛可读错误', message.includes('拿不到真实工具清单'), message)

  // ── 9. patch 里的 disabled 守卫：未安装跳过、安装后生效 ──────────────────
  const patchText = await readFile(join(bundleRoot, 'cordis.patch.yml'), 'utf8')
  const guardMatch = patchText.match(/id: ops-toolcheck[\s\S]{0,400}?disabled: !!js (\(\(\) => \{[\s\S]*?\}\)\(\))\s*$/m)
  check('patch 的 ops-toolcheck 行带 !!js 守卫表达式', Boolean(guardMatch))
  if (guardMatch) {
    const evaluate = new Function('ctx', 'expr', 'with (ctx) { return eval(expr) }')
    const profileDir = mkdtempSync(join(tmpdir(), 'ops-toolcheck-profile-'))
    try {
      mkdirSync(join(profileDir, 'node_modules'), { recursive: true })
      await (await import('node:fs/promises')).writeFile(join(profileDir, 'package.json'), '{"name":"probe"}\n')
      const ctx = { baseUrl: pathToFileURL(join(profileDir, 'package.json')).href }
      const guard = (expr) => Boolean(evaluate(ctx, expr))
      check('未安装时守卫为 true（整行跳过，启动不受影响）', guard(guardMatch[1]) === true)
      symlinkSync(bundleRoot, join(profileDir, 'node_modules', 'dsh-ops-preset'), 'junction')
      check('安装后守卫为 false（工具自检行生效）', guard(guardMatch[1]) === false)
      check('守卫解析到的就是本仓库的 lib/toolcheck.js',
        createRequire(join(profileDir, 'package.json')).resolve('dsh-ops-preset/lib/toolcheck.js') === join(bundleRoot, 'lib', 'toolcheck.js'))
    } finally {
      rmSync(profileDir, { recursive: true, force: true })
    }
  }
} finally {
  rmSync(root, { recursive: true, force: true })
}

if (failures.length > 0) {
  console.error(`toolcheck-selftest: ${failures.length} / ${checks} 项失败`)
  for (const failure of failures) console.error(`  × ${failure}`)
  process.exit(1)
}
console.log(`toolcheck-selftest: ${checks} 项全部通过`)

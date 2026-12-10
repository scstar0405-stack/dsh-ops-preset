// 在 Node 里用最小假宿主执行 ui/lib/client.js，验证插件设置卡 bundle 的装载契约与交互接线：
// 模块 id、导出的 apply/inject、两个槽位注册、inject() 交出的 configForms 控制器、
// summary 视图文案、声明文案与 settings/first-run.json 一致，以及按钮点击是否真的
// 走到「写设置 / 展开声明」这两条路径（防的是「点了没反应」这类断线）。
//
// 浏览器里的真实渲染这一步测不到，但契约和接线错了会在这里先炸。
// 用法：node tools/check-ui-bundle.mjs <bundle 根目录>
import { readFile } from 'node:fs/promises'
import { join, resolve } from 'node:path'

const root = resolve(process.argv[2] ?? '.')
const file = join(root, 'ui', 'lib', 'client.js')
const code = await readFile(file, 'utf8')

const writes = []
const scope = {
  getSnapshot: () => ({
    status: 'ready',
    writable: true,
    revision: 3,
    value: {
      communicationLevel: 'level_2_shitu',
      acceptedLevelLabel: '识途',
      hasAcceptedFirstRunNotice: true,
      disclaimerAcceptedVersion: 1,
    },
    base: {},
    user: {},
  }),
  subscribe: () => () => {},
  set: async (field, value) => {
    writes.push([field, value])
    return true
  },
  unset: async (field) => {
    writes.push([field, undefined])
    return true
  },
  mutate: async () => true,
}

// 迷你渲染器：只做一次展开（够用来拿按钮和它的 onClick）。
const hookValues = []
const hookSetters = []
let hookCursor = 0
function resetHooks() {
  hookCursor = 0
}
const React = {
  Fragment: 'fragment',
  createElement: (type, props, ...children) => ({
    type,
    props: {
      ...(props ?? {}),
      children: children.length > 0 ? (children.length === 1 ? children[0] : children) : (props?.children),
    },
  }),
  useState: (init) => {
    const index = hookCursor++
    if (!(index in hookValues)) hookValues[index] = typeof init === 'function' ? init() : init
    return [hookValues[index], (next) => hookSetters.push([index, next])]
  },
  useEffect: () => {},
}

const ctx = {
  effect: (fn) => fn(),
  configForms: {
    get: (id) => (id === 'ops-prefs' ? scope : undefined),
    whileServed: (namespaces, register) => {
      register(new Set(namespaces))
      return () => {}
    },
  },
  slots: {
    inject: (name, callback) => callback(),
    register: (options, component) => {
      captures.push({ options, component })
      return () => {}
    },
  },
}

const captures = []
let registered = null
globalThis.window = {
  __ModuleLoader__: {
    load: ({ id, factory }) => {
      registered = {
        id,
        exports: factory((specifier) => {
          if (specifier === 'react') return React
          throw new Error(`bundle 只允许 require("react")，实际要了 ${specifier}`)
        }),
      }
    },
  },
}

new Function(code)()

function text(node) {
  if (node === null || node === undefined || typeof node === 'boolean') return ''
  if (typeof node === 'string' || typeof node === 'number') return String(node)
  if (Array.isArray(node)) return node.map(text).join('')
  if (typeof node.type === 'function') return text(node.type(node.props))
  return [].concat(node.props?.children ?? []).map(text).join('')
}

// 展开成 host 节点（含 props），function 组件当场调用一次，记录它创建的元素。
function expand(node, out) {
  if (node === null || node === undefined || typeof node === 'boolean') return
  if (typeof node === 'string' || typeof node === 'number') return
  if (Array.isArray(node)) {
    for (const child of node) expand(child, out)
    return
  }
  if (typeof node.type === 'function') {
    expand(node.type(node.props), out)
    return
  }
  out.push(node)
  for (const child of [].concat(node.props?.children ?? [])) expand(child, out)
}

function buttons(node) {
  resetHooks()
  const nodes = []
  expand(node, nodes)
  return nodes
    .filter((entry) => entry.type === 'button')
    .map((entry) => ({ label: text(entry).trim(), onClick: entry.props.onClick, entry }))
}

const problems = []
if (registered === null) problems.push('bundle 没有调用 window.__ModuleLoader__.load')
if (registered?.id !== 'dsh-ops-preset-ui') problems.push(`模块 id 不是 dsh-ops-preset-ui：${registered?.id}`)
const api = registered?.exports ?? {}
if (typeof api.apply !== 'function') problems.push('没有导出 apply')
if (!Array.isArray(api.inject) || api.inject.join(',') !== 'slots,configForms') {
  problems.push(`inject 不是 slots+configForms：${JSON.stringify(api.inject)}`)
}

if (typeof api.apply === 'function') api.apply(ctx)
// 卡片的两个入口：插件页的 plugins.item，和设置里「内置插件」的 settings.plugins.tab。
const card = captures.find((entry) => entry.options.name === 'plugins.item')
const tab = captures.find((entry) => entry.options.name === 'settings.plugins.tab')
if (card === undefined) problems.push('apply 没有注册 plugins.item 卡片')
if (tab === undefined) problems.push('apply 没有注册 settings.plugins.tab 设置分页')
for (const entry of captures) {
  const label = entry.options.label?.()
  if (label !== '沟通深度（运维模式预设）') problems.push(`${entry.options.name} 标题不对：${label}`)
  const injected = entry.options.inject?.()
  if (injected?.scope !== scope) problems.push(`${entry.options.name} 的 inject() 没有交出 configForms 控制器`)
}
if (card?.options?.id !== 'ops-preset-depth') problems.push(`plugins.item 的 id 不对：${card?.options?.id}`)
if (tab?.options?.id !== 'ops-preset') problems.push(`settings.plugins.tab 的 id 不对：${tab?.options?.id}`)
if (captures.length !== 2) problems.push(`注册数量应为 2，实际 ${captures.length}`)
const summary = card?.component?.({ view: 'summary', scope })
if (summary !== '当前：识途') problems.push(`summary 文案不对：${summary}`)

// 设置分页面板拿到的是空 props，必须自己能跑起来。
resetHooks()
let panel = null
try {
  panel = tab.component({})
} catch (error) {
  problems.push(`settings.plugins.tab 组件在空 props 下抛错：${error.message}`)
}

if (panel !== null) {
  const list = buttons(panel)
  const labels = list.map((button) => button.label)
  for (const label of ['查看使用与免责声明', '恢复默认档位', '重置首次引导']) {
    if (!labels.includes(label)) problems.push(`设置卡没有「${label}」按钮：${labels.join(' / ')}`)
  }
  const radios = (() => {
    resetHooks()
    const nodes = []
    expand(panel, nodes)
    return nodes.filter((entry) => entry.props.role === 'radio')
  })()
  if (radios.length !== 4) problems.push(`四档单选卡数量应为 4，实际 ${radios.length}`)

  // 点「重置首次引导」必须真的写配置（否则就是用户看到的「点了没反应」）。
  const reset = list.find((button) => button.label === '重置首次引导')
  if (reset !== undefined) {
    writes.length = 0
    await reset.onClick()
    const fields = writes.map(([field, value]) => `${field}=${String(value)}`)
    if (!fields.includes('hasAcceptedFirstRunNotice=false')) {
      problems.push(`点「重置首次引导」没有写入 hasAcceptedFirstRunNotice=false：${fields.join(',')}`)
    }
    if (!fields.includes('disclaimerAcceptedVersion=0')) {
      problems.push(`点「重置首次引导」没有写入 disclaimerAcceptedVersion=0：${fields.join(',')}`)
    }
  }

  // 点档位卡必须写档位本身。
  const radioList = list.filter((button) => !['查看使用与免责声明', '恢复默认档位', '重置首次引导'].includes(button.label))
  if (radioList.length === 4) {
    writes.length = 0
    await radioList[0].onClick()
    const fields = writes.map(([field, value]) => `${field}=${String(value)}`)
    if (!fields.some((field) => field.startsWith('communicationLevel='))) {
      problems.push(`点档位卡没有写入 communicationLevel：${fields.join(',')}`)
    }
  } else {
    problems.push(`档位卡按钮数量应为 4，实际 ${radioList.length}`)
  }

  // 点「查看使用与免责声明」必须走本地展开分支（不写设置）。
  const view = list.find((button) => button.label === '查看使用与免责声明')
  if (view !== undefined) {
    hookSetters.length = 0
    await view.onClick()
    if (hookSetters.length === 0) problems.push('点「查看使用与免责声明」没有触发任何状态变化（界面不会展开）')
  }
}

if (problems.length === 0) {
  // 声明正文内嵌在客户端 bundle 里（浏览器侧读不到磁盘上的 settings/first-run.json），
  // 所以逐条比对，防止两边文案漂移。
  const notice = JSON.parse(await readFile(join(root, 'settings', 'first-run.json'), 'utf8'))
  const expect = [
    notice.title,
    notice.subtitle,
    // 只比对声明面板真正渲染的文案：条款块（items）与反馈块（body）。
    // 「沟通深度初选」块在设置卡里由四档卡片本身承担，不重复渲染 hint。
    ...notice.blocks.flatMap((block) => [
      ...(block.items ?? []).flatMap((item) => [item.title, item.body]),
      ...(typeof block.body === 'string' ? [block.body] : []),
    ]),
    notice.footer.confirmLabel,
  ]
  for (const content of expect) {
    if (!code.includes(content)) problems.push(`bundle 缺少 first-run.json 里的文案：${content.slice(0, 24)}…`)
  }
  for (const label of ['查看使用与免责声明', '重置首次引导', '恢复默认档位', '沟通深度']) {
    if (!code.includes(label)) problems.push(`bundle 缺少设置卡操作：${label}`)
  }
}

if (problems.length > 0) {
  console.log('ui-bundle: FAIL')
  for (const problem of problems) console.log('  ' + problem)
  process.exitCode = 1
} else {
  console.log(
    'ui-bundle: ok（装载、双槽位注册、inject 控制器、summary 文案、四档单选、写入与展开接线、声明文案与 first-run.json 一致）',
  )
}

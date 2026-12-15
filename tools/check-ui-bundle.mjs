// 在 Node 里用最小假宿主执行 ui/lib/client.js，验证插件设置卡 bundle 的装载契约与交互接线：
// 模块 id、导出的 apply/inject、唯一 plugins.item 槽位注册（不再注册已移除的 settings.plugins.tab）、
// inject() 交出的 configForms 控制器、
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
  useRef: (init) => {
    const index = hookCursor++
    if (!(index in hookValues)) hookValues[index] = { current: init }
    return hookValues[index]
  },
  useEffect: () => {},
}
const ReactDOM = { createPortal: (node) => node }

function resetAllHooks() {
  hookValues.length = 0
  hookSetters.length = 0
  hookCursor = 0
}

function flushSetters() {
  for (const [index, next] of hookSetters.splice(0)) {
    const previous = hookValues[index]
    hookValues[index] = typeof next === 'function' ? next(previous) : next
  }
}

function collect(node) {
  resetHooks()
  const nodes = []
  expand(node, nodes)
  return nodes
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
          if (specifier === 'react-dom') return ReactDOM
          throw new Error(`bundle 只允许 require("react" / "react-dom")，实际要了 ${specifier}`)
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
// 两个入口：插件页的 plugins.item（备用开关）和输入框左下工具栏的 conversation.input.left。
// settings.plugins.tab 已从宿主移除，不能再注册。
const card = captures.find((entry) => entry.options.name === 'plugins.item')
const toolbar = captures.find((entry) => entry.options.name === 'conversation.input.left')
const deprecatedTab = captures.find((entry) => entry.options.name === 'settings.plugins.tab')
if (card === undefined) problems.push('apply 没有注册 plugins.item 卡片')
if (toolbar === undefined) problems.push('apply 没有注册 conversation.input.left 胶囊')
if (deprecatedTab !== undefined) problems.push('apply 仍注册了已移除的 settings.plugins.tab')
for (const entry of captures) {
  if (entry === card) {
    const label = entry.options.label?.()
    if (label !== '沟通深度（运维模式预设）') problems.push(`${entry.options.name} 标题不对：${label}`)
  }
  const injected = entry.options.inject?.()
  if (injected?.scope !== scope) problems.push(`${entry.options.name} 的 inject() 没有交出 configForms 控制器`)
}
if (card?.options?.id !== 'ops-preset-depth') problems.push(`plugins.item 的 id 不对：${card?.options?.id}`)
if (toolbar?.options?.id !== 'ops-preset-depth-toolbar') problems.push(`conversation.input.left 的 id 不对：${toolbar?.options?.id}`)
if (captures.length !== 2) problems.push(`注册数量应为 2，实际 ${captures.length}`)
const summary = card?.component?.({ view: 'summary', scope })
if (summary !== '当前：识途') problems.push(`summary 文案不对：${summary}`)

// plugins.item 的渲染也可能拿到空 props，此时应回退到 apply() 时记下的控制器。
resetHooks()
let panel = null
try {
  panel = card.component({})
} catch (error) {
  problems.push(`plugins.item 组件在空 props 下抛错：${error.message}`)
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

function makeScope(value, writable = true) {
  const sink = []
  return {
    writes: sink,
    getSnapshot: () => ({ status: 'ready', writable, revision: 1, value, base: {}, user: {} }),
    subscribe: () => () => {},
    set: async (field, next) => {
      sink.push([field, next])
      return true
    },
    unset: async (field) => {
      sink.push([field, undefined])
      return true
    },
    mutate: async () => true,
  }
}

const toolbarProps = (targetScope, preset = 'ops', main = true) => ({
  scope: targetScope,
  useProjection: (key) => (key === 'agentPreset' ? preset : undefined),
  useSessionRetainInfo: () => main,
})

if (toolbar !== undefined) {
  // 1. 首次进入运维模式：公告免责声明弹窗出现，内嵌四档单选；选档并确认后一次写齐档位与确认标记。
  resetAllHooks()
  const firstScope = makeScope({
    communicationLevel: 'level_1_weishi',
    acceptedLevelLabel: '未识',
    hasAcceptedFirstRunNotice: false,
    disclaimerAcceptedVersion: 0,
  })
  let nodes = collect(toolbar.component(toolbarProps(firstScope)))
  const firstText = nodes.map(text).join('')
  if (!firstText.includes('欢迎使用运维模式预设（开源版）')) problems.push('首次进入运维模式没有弹出声明弹窗')
  if (!firstText.includes('沟通深度初选（决定助手如何与你对话）')) problems.push('声明弹窗缺少四档单选说明')
  let radios = nodes.filter((entry) => entry.type === 'button' && entry.props.role === 'radio')
  if (radios.length !== 4) problems.push(`声明弹窗内四档单选数量应为 4，实际 ${radios.length}`)
  const firstConfirm = nodes.find(
    (entry) => entry.type === 'button' && entry.props.role === undefined && text(entry).trim().includes('确认并开始使用'),
  )
  if (firstConfirm === undefined) problems.push('声明弹窗缺少「确认并开始使用」按钮')
  if (radios.length === 4 && firstConfirm !== undefined) {
    radios[2].props.onClick()
    flushSetters()
    nodes = collect(toolbar.component(toolbarProps(firstScope)))
    radios = nodes.filter((entry) => entry.type === 'button' && entry.props.role === 'radio')
    const selected = radios.filter((entry) => entry.props['aria-checked'] === true)
    if (selected.length !== 1 || !text(selected[0]).includes('驭术')) {
      problems.push('声明弹窗选第三档后没有保持唯一选中「驭术」')
    }
    const confirmAfterPick = nodes.find(
      (entry) => entry.type === 'button' && entry.props.role === undefined && text(entry).trim().includes('确认并开始使用'),
    )
    if (confirmAfterPick !== undefined) {
      firstScope.writes.length = 0
      await confirmAfterPick.props.onClick()
      const fields = firstScope.writes.map(([field, value]) => `${field}=${String(value)}`)
      for (const expected of [
        'communicationLevel=level_3_yushu',
        'acceptedLevelLabel=驭术',
        'disclaimerAcceptedVersion=1',
        'hasAcceptedFirstRunNotice=true',
      ]) {
        if (!fields.includes(expected)) problems.push(`声明弹窗确认后没有写入 ${expected}：${fields.join(',')}`)
      }
      if (!firstScope.writes.some(([field, value]) => field === 'acceptedAt' && typeof value === 'string' && value.length > 0)) {
        problems.push('声明弹窗确认后没有写入 acceptedAt')
      }
      if (fields[fields.length - 1] !== 'hasAcceptedFirstRunNotice=true') {
        problems.push(`声明确认标记应最后写入，避免半写入被当成已确认：${fields.join(',')}`)
      }
    }
  }

  // 2. 已确认的运维模式：胶囊存在于输入框槽位，菜单四档可切换且立即写配置。
  resetAllHooks()
  const acceptedScope = makeScope({
    communicationLevel: 'level_2_shitu',
    acceptedLevelLabel: '识途',
    hasAcceptedFirstRunNotice: true,
    disclaimerAcceptedVersion: 1,
  })
  nodes = collect(toolbar.component(toolbarProps(acceptedScope)))
  const acceptedText = nodes.map(text).join('')
  if (acceptedText.includes('欢迎使用运维模式预设（开源版）')) problems.push('已确认声明后仍然弹出声明弹窗')
  const capsule = nodes.find((entry) => entry.type === 'button' && text(entry).includes('沟通深度：识途'))
  if (capsule === undefined) problems.push('输入框槽位没有渲染当前沟通深度胶囊')
  if (capsule !== undefined) {
    capsule.props.onClick()
    flushSetters()
    nodes = collect(toolbar.component(toolbarProps(acceptedScope)))
    const items = nodes.filter((entry) => entry.type === 'button' && entry.props.role === 'menuitemradio')
    if (items.length !== 4) problems.push(`沟通深度胶囊菜单应有 4 项，实际 ${items.length}`)
    if (items.length === 4) {
      acceptedScope.writes.length = 0
      await items[3].props.onClick()
      const fields = acceptedScope.writes.map(([field, value]) => `${field}=${String(value)}`)
      if (!fields.includes('communicationLevel=level_4_tongxuan')) {
        problems.push(`快捷胶囊没有写入 communicationLevel：${fields.join(',')}`)
      }
      if (!fields.includes('acceptedLevelLabel=通玄')) {
        problems.push(`快捷胶囊没有写入 acceptedLevelLabel：${fields.join(',')}`)
      }
      if (fields.some((field) => field.startsWith('hasAcceptedFirstRunNotice='))) {
        problems.push(`快捷切换不应改写首次确认标记：${fields.join(',')}`)
      }
    }
  }

  // 3. 非运维模式与非主视图必须自动隐藏。
  resetAllHooks()
  if (toolbar.component(toolbarProps(acceptedScope, 'standard')) !== null) {
    problems.push('非运维模式的输入框仍然显示沟通深度胶囊')
  }
  resetAllHooks()
  if (toolbar.component(toolbarProps(acceptedScope, 'ops', false)) !== null) {
    problems.push('非主视图的输入框仍然显示沟通深度胶囊')
  }
}

if (problems.length === 0) {
  // 声明正文内嵌在客户端 bundle 里（浏览器侧读不到磁盘上的 settings/first-run.json），
  // 所以逐条比对，防止两边文案漂移。
  const notice = JSON.parse(await readFile(join(root, 'settings', 'first-run.json'), 'utf8'))
  const expect = [
    notice.title,
    notice.subtitle,
    // 只比对声明与首次引导真正渲染的文案：块标题、四档提示、条款（items）与反馈块（body）。
    ...notice.blocks.flatMap((block) => [
      block.title,
      ...(typeof block.hint === 'string' ? [block.hint] : []),
      ...(block.items ?? []).flatMap((item) => [item.title, item.body]),
      ...(typeof block.body === 'string' ? [block.body] : []),
    ]),
    notice.footer.hint,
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
    'ui-bundle: ok（装载、plugins.item 卡片 + conversation.input.left 胶囊、无废弃 tab、inject 控制器、summary 文案、四档单选、首次声明弹窗确认写入、快捷切换即时写入、非运维/非主视图隐藏、声明文案与 first-run.json 一致）',
  )
}

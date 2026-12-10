// 运维模式预设的插件设置卡：四档「沟通深度」选择器 + 声明查阅 / 首次引导重置。
//
// 宿主不会按 volatile 字段自动生成表单（官方做法是插件自带 client bundle 注册
// `plugins.item` / `settings.plugins.tab` 槽位），所以这张卡自己渲染四档选项，
// 写入走 configForms 暴露的 ConfigFormController：set(field, value) / unset(field)。
//
// 只依赖浏览器侧预置模块 react（模块表已内置）。样式全部使用 DSH 主题 token
// （--dsw-alias-*），跟随明暗主题，不硬编码颜色。
//
// 声明正文与 settings/first-run.json 同源：这里内嵌一份逐字副本，由
// tools/check-ui-bundle.mjs 逐条比对 first-run.json，防止两边漂移。

window.__ModuleLoader__.load({
  id: `dsh-ops-preset-ui`,
  factory: (require) => {
    const React = require('react')

const PREFS_ENTRY = 'ops-prefs'
const DEFAULT_LEVEL = 'level_1_weishi'
const DISCLAIMER_VERSION = 1

const LEVELS = [
  {
    id: 'level_1_weishi',
    label: '未识',
    tag: '默认推荐',
    intro:
      '如果没有计算机基础知识、不清楚自己的水平，或者经常给 Agent 发“帮我修好 / 怎么弄”这类许愿式提示词，请选择该模式。回答会尽量用简短大白话，遇到模糊需求时主动弹出选择题带你一步步确认。',
  },
  {
    id: 'level_2_shitu',
    label: '识途',
    tag: '',
    intro:
      '具备基础电脑常识，希望看懂操作原因。回答会用通俗语言给出清晰步骤，遇关键概念顺手作简短白话说明，必要时通过轻量选择题确认环境与目标。',
  },
  {
    id: 'level_3_yushu',
    label: '驭术',
    tag: '',
    intro:
      '熟悉常规运维或开发流程，能看懂命令、日志与配置。回答会跳过基础科普，直接给排查路径、执行步骤与回滚点，仅在缺关键参数时简短确认。',
  },
  {
    id: 'level_4_tongxuan',
    label: '通玄',
    tag: '',
    intro:
      '具备扎实底层与排障经验，追求高信息密度。回答会对关键专业名词做高亮强调便于扫读，直击根因、状态流转与边界权衡，不刻意堆砌生僻黑话。',
  },
]

// 与 settings/first-run.json 逐字一致（check-ui-bundle.mjs 会比对）。
const NOTICE_TITLE = '欢迎使用运维模式预设（开源版）'
const NOTICE_SUBTITLE =
  '本预设以开源形式发布，用于辅助日常系统排查与运维工作流；便携版可独立运行，无需依赖额外侧边栏组件。'
const NOTICE_ITEMS = [
  {
    title: 'AI 辅助与命令复核',
    body: '本预设基于大模型生成排查建议与操作步骤，AI 仍可能存在理解偏差或输出不适用于当前环境的指令。任何涉及修改配置、删除数据、重启服务或调整权限的操作，执行前请务必人工核对影响范围并做好备份。',
  },
  {
    title: '隐私与敏感信息脱敏',
    body: '向助手粘贴日志、报错或配置文件前，请自行剔除密码、Token、私钥、内网真实地址及个人隐私等敏感内容，避免在对话或外发信息中泄露。',
  },
  {
    title: '免责声明（按现状提供）',
    body: '本开源工具按“现状（AS-IS）”提供，不作任何明示或暗示的适用性、稳定性或零误差担保。因环境差异、未备份、误操作或直接执行建议导致的系统异常、数据丢失及业务中断，作者不承担相关责任；在生产或重要环境使用前请充分评估风险。',
  },
  {
    title: '多用户与本地设置',
    body: '同一台设备可能由不同使用者共用，切换使用人或技能进阶后，可随时前往插件设置调整沟通深度或重新查阅本声明。',
  },
]
const NOTICE_FEEDBACK_TITLE = 'Bug 反馈与功能建议'
const NOTICE_FEEDBACK_BODY =
  '遇到异常时，可直接对助手说“排查并导出 Bug 反馈”，系统将自动定位初步原因并生成脱敏诊断报告；请将报告或功能建议发送至作者邮箱：xlixseek@gmail.com（发送前请确认日志与截图已完成敏感信息脱敏）。'
const NOTICE_FOOTER_HINT = '点击下方按钮即表示你已知悉上述使用与免责声明'
const NOTICE_CONFIRM_LABEL = '确认并开始使用'

const LEVEL_BY_ID = new Map(LEVELS.map((level) => [level.id, level]))

const TOKEN = {
  text: 'var(--dsw-alias-label-primary, inherit)',
  sub: 'var(--dsw-alias-label-secondary, rgba(127,127,127,.9))',
  tert: 'var(--dsw-alias-label-tertiary, rgba(127,127,127,.7))',
  border: 'var(--dsw-alias-border-l2, rgba(127,127,127,.35))',
  borderSoft: 'var(--dsw-alias-border-l1, rgba(127,127,127,.22))',
  layer: 'var(--dsw-alias-bg-layer-1, transparent)',
  layer2: 'var(--dsw-alias-bg-layer-2, rgba(127,127,127,.06))',
  brand: 'var(--dsw-alias-brand-primary, #4d6bfe)',
  hover: 'var(--dsw-alias-interactive-bg-hover, rgba(127,127,127,.1))',
  ok: 'var(--dsw-alias-state-success-primary, #2ea043)',
  warn: 'var(--dsw-alias-state-warn-label, #b25e09)',
  err: 'var(--dsw-alias-label-error, #c4320a)',
}

function levelOf(value) {
  const id = typeof value?.communicationLevel === 'string' ? value.communicationLevel : DEFAULT_LEVEL
  return LEVEL_BY_ID.get(id) ?? LEVEL_BY_ID.get(DEFAULT_LEVEL)
}

function useSnapshot(scope) {
  const [snapshot, setSnapshot] = React.useState(() => scope.getSnapshot())
  React.useEffect(() => {
    setSnapshot(scope.getSnapshot())
    const off = scope.subscribe(() => setSnapshot(scope.getSnapshot()))
    return () => {
      if (typeof off === 'function') off()
    }
  }, [scope])
  return snapshot
}

// 四条 volatile 字段一次性写入：档位、档位中文名、已确认标记、声明版本。
// 任何一条返回 false 就当作宿主拒绝，卡片给出可见反馈，不回退用户的选择。
async function writeLevel(scope, level) {
  const results = []
  results.push(await scope.set('communicationLevel', level.id))
  results.push(await scope.set('acceptedLevelLabel', level.label))
  results.push(await scope.set('hasAcceptedFirstRunNotice', true))
  results.push(await scope.set('disclaimerAcceptedVersion', DISCLAIMER_VERSION))
  return results.every((result) => result !== false)
}

async function resetNotice(scope) {
  const results = []
  results.push(await scope.set('hasAcceptedFirstRunNotice', false))
  results.push(await scope.set('disclaimerAcceptedVersion', 0))
  return results.every((result) => result !== false)
}

async function restoreDefault(scope) {
  return await writeLevel(scope, LEVEL_BY_ID.get(DEFAULT_LEVEL))
}

function Badge(props) {
  const color = props.tone === 'ok' ? TOKEN.ok : props.tone === 'warn' ? TOKEN.warn : TOKEN.sub
  return React.createElement(
    'span',
    {
      style: {
        display: 'inline-flex',
        alignItems: 'center',
        gap: 6,
        padding: '2px 8px',
        borderRadius: 999,
        border: `1px solid ${TOKEN.borderSoft}`,
        background: TOKEN.layer2,
        color,
        fontSize: 12,
        lineHeight: '18px',
        whiteSpace: 'nowrap',
      },
    },
    props.tone === 'brand'
      ? React.createElement('span', {
          'aria-hidden': 'true',
          style: { width: 6, height: 6, borderRadius: 3, background: TOKEN.brand },
        })
      : null,
    props.children,
  )
}

function Option(props) {
  const { level, active, disabled, onPick } = props
  const [hover, setHover] = React.useState(false)
  return React.createElement(
    'button',
    {
      type: 'button',
      role: 'radio',
      'aria-checked': active,
      disabled,
      onClick: onPick,
      onMouseEnter: () => setHover(true),
      onMouseLeave: () => setHover(false),
      style: {
        display: 'flex',
        gap: 10,
        alignItems: 'flex-start',
        width: '100%',
        boxSizing: 'border-box',
        textAlign: 'left',
        padding: '10px 12px',
        borderRadius: 10,
        cursor: disabled ? 'not-allowed' : 'pointer',
        opacity: disabled ? 0.55 : 1,
        color: TOKEN.text,
        font: 'inherit',
        fontFamily: 'inherit',
        border: `1px solid ${active ? TOKEN.brand : TOKEN.border}`,
        background: active ? TOKEN.layer2 : hover ? TOKEN.hover : 'transparent',
        transition: 'background .12s ease, border-color .12s ease',
      },
    },
    React.createElement('span', {
      'aria-hidden': 'true',
      style: {
        flex: 'none',
        width: 14,
        height: 14,
        marginTop: 3,
        borderRadius: 7,
        boxSizing: 'border-box',
        border: `1px solid ${active ? TOKEN.brand : TOKEN.border}`,
        boxShadow: active ? `inset 0 0 0 3px ${TOKEN.brand}` : 'none',
      },
    }),
    React.createElement(
      'span',
      { style: { flex: '1 1 auto', minWidth: 0 } },
      React.createElement(
        'span',
        { style: { display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' } },
        React.createElement('span', { style: { fontWeight: 600 } }, level.label),
        level.tag
          ? React.createElement(
              'span',
              { style: { fontSize: 11, color: TOKEN.tert, border: `1px solid ${TOKEN.borderSoft}`, borderRadius: 4, padding: '0 4px' } },
              level.tag,
            )
          : null,
        active
          ? React.createElement('span', { style: { fontSize: 11, color: TOKEN.brand } }, '当前')
          : null,
      ),
      React.createElement(
        'span',
        { style: { display: 'block', marginTop: 4, fontSize: 12, lineHeight: 1.65, color: TOKEN.sub } },
        level.intro,
      ),
    ),
  )
}

function GhostButton(props) {
  const [hover, setHover] = React.useState(false)
  const disabled = props.disabled === true
  return React.createElement(
    'button',
    {
      type: 'button',
      disabled,
      onClick: props.onClick,
      onMouseEnter: () => setHover(true),
      onMouseLeave: () => setHover(false),
      style: {
        padding: '5px 12px',
        borderRadius: 8,
        border: `1px solid ${TOKEN.border}`,
        background: hover && !disabled ? TOKEN.hover : 'transparent',
        color: props.tone === 'warn' ? TOKEN.warn : TOKEN.text,
        font: 'inherit',
        fontFamily: 'inherit',
        fontSize: 12,
        lineHeight: '20px',
        cursor: disabled ? 'not-allowed' : 'pointer',
        opacity: disabled ? 0.55 : 1,
        transition: 'background .12s ease',
      },
    },
    props.children,
  )
}

function NoticePanel(props) {
  const { onConfirm } = props
  return React.createElement(
    'div',
    {
      style: {
        marginTop: 12,
        padding: '12px 14px',
        borderRadius: 10,
        border: `1px solid ${TOKEN.borderSoft}`,
        background: TOKEN.layer2,
        maxHeight: 340,
        overflow: 'auto',
      },
    },
    React.createElement('div', { style: { fontWeight: 600, fontSize: 13 } }, NOTICE_TITLE),
    React.createElement(
      'div',
      { style: { marginTop: 4, fontSize: 12, lineHeight: 1.65, color: TOKEN.sub } },
      NOTICE_SUBTITLE,
    ),
    React.createElement(
      'div',
      { style: { marginTop: 10, fontSize: 12, fontWeight: 600, color: TOKEN.sub } },
      '必读声明与免责条款',
    ),
    NOTICE_ITEMS.map((item) =>
      React.createElement(
        'div',
        { key: item.title, style: { marginTop: 8 } },
        React.createElement('div', { style: { fontSize: 12, fontWeight: 600 } }, item.title),
        React.createElement(
          'div',
          { style: { marginTop: 2, fontSize: 12, lineHeight: 1.65, color: TOKEN.sub } },
          item.body,
        ),
      ),
    ),
    React.createElement(
      'div',
      { style: { marginTop: 10 } },
      React.createElement('div', { style: { fontSize: 12, fontWeight: 600 } }, NOTICE_FEEDBACK_TITLE),
      React.createElement(
        'div',
        { style: { marginTop: 2, fontSize: 12, lineHeight: 1.65, color: TOKEN.sub } },
        NOTICE_FEEDBACK_BODY,
      ),
    ),
    React.createElement(
      'div',
      { style: { display: 'flex', alignItems: 'center', gap: 10, marginTop: 12, flexWrap: 'wrap' } },
      React.createElement('span', { style: { fontSize: 11, color: TOKEN.tert } }, NOTICE_FOOTER_HINT),
      React.createElement(GhostButton, { onClick: onConfirm }, NOTICE_CONFIRM_LABEL),
    ),
  )
}

// 槽位渲染时不一定把 `inject` 的结果当 props 传下来（`plugins.item` 的 summary 视图
// 与 `settings.plugins.tab` 的面板都是空 props），所以模块里留一份当前控制器引用。
let activeScope = null

function Card(props) {
  const scope = props.scope ?? activeScope
  if (scope === null || scope === undefined) {
    return React.createElement('div', { style: { fontSize: 13, color: TOKEN.tert } }, '正在读取当前设置…')
  }
  const snapshot = useSnapshot(scope)
  const [busy, setBusy] = React.useState(false)
  const [note, setNote] = React.useState(null)
  const [noticeOpen, setNoticeOpen] = React.useState(false)

  const value = snapshot.value
  const current = levelOf(value)
  const writable = snapshot.writable === true
  const ready = snapshot.status === 'ready'
  const accepted = value?.hasAcceptedFirstRunNotice === true
  const acceptedVersion = typeof value?.disclaimerAcceptedVersion === 'number' ? value.disclaimerAcceptedVersion : 0
  const stale = accepted && acceptedVersion < DISCLAIMER_VERSION

  if (props.view === 'summary') return `当前：${current.label}`

  const run = (action, success) => async () => {
    if (busy) return
    setBusy(true)
    setNote(null)
    try {
      const ok = await action()
      setNote(
        ok === false
          ? { tone: 'error', text: '宿主没有接受这次修改，请再试一次（设置文件可能正被其他窗口占用）。' }
          : { tone: 'ok', text: success() },
      )
    } catch (error) {
      setNote({ tone: 'error', text: `写入失败：${error instanceof Error ? error.message : String(error)}` })
    } finally {
      setBusy(false)
    }
  }

  const pick = (level) =>
    run(
      () => writeLevel(scope, level),
      () => (level.id === current.id ? `保持「${level.label}」，已同步到插件设置。` : `已切换为「${level.label}」，新会话开始生效。`),
    )

  const header = React.createElement(
    'div',
    null,
    React.createElement(
      'div',
      { style: { display: 'flex', alignItems: 'baseline', gap: 8, flexWrap: 'wrap' } },
      React.createElement('span', { style: { fontSize: 14, fontWeight: 600 } }, '沟通深度'),
      React.createElement(
        'span',
        { style: { fontSize: 12, color: TOKEN.tert } },
        '决定助手怎么和你说话；只影响表达与澄清方式，不削弱任何变更安全闸门',
      ),
    ),
    React.createElement(
      'div',
      { style: { display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap', marginTop: 8 } },
      React.createElement(Badge, { tone: 'brand' }, `当前：${current.label}`),
      React.createElement(
        Badge,
        { tone: accepted ? 'ok' : 'warn' },
        accepted ? `首次声明：已确认（v${acceptedVersion}）` : '首次声明：未确认',
      ),
      stale ? React.createElement(Badge, { tone: 'warn' }, '声明有更新，建议重看') : null,
    ),
  )

  if (!ready) {
    return React.createElement(
      'div',
      { style: { display: 'flex', flexDirection: 'column', gap: 12, fontSize: 13, color: TOKEN.text } },
      header,
      React.createElement(
        'div',
        { style: { fontSize: 12, color: TOKEN.tert } },
        snapshot.status === 'loading' ? '正在读取当前设置…' : '该插件当前未加载，暂时无法配置。',
      ),
    )
  }

  const actions = React.createElement(
    'div',
    { style: { display: 'flex', gap: 8, flexWrap: 'wrap', alignItems: 'center' } },
    React.createElement(
      GhostButton,
      { onClick: () => setNoticeOpen((open) => !open) },
      noticeOpen ? '收起使用与免责声明' : '查看使用与免责声明',
    ),
    React.createElement(
      GhostButton,
      {
        disabled: !writable || busy,
        onClick: run(
          () => restoreDefault(scope),
          () => '已恢复默认档位「未识」。',
        ),
      },
      '恢复默认档位',
    ),
    React.createElement(
      GhostButton,
      {
        tone: 'warn',
        disabled: !writable || busy,
        onClick: run(
          () => resetNotice(scope),
          () => '已重置首次引导：下次新会话会重新弹出选档声明。',
        ),
      },
      '重置首次引导',
    ),
  )

  return React.createElement(
    'div',
    { style: { display: 'flex', flexDirection: 'column', gap: 12, fontSize: 13, color: TOKEN.text } },
    header,
    React.createElement(
      'div',
      { role: 'radiogroup', 'aria-label': '沟通深度' },
      LEVELS.map((level) =>
        React.createElement(
          'div',
          { key: level.id, style: { marginBottom: 8 } },
          React.createElement(Option, {
            level,
            active: level.id === current.id,
            disabled: !writable || busy,
            onPick: pick(level),
          }),
        ),
      ),
    ),
    actions,
    writable
      ? null
      : React.createElement(
          'div',
          { style: { fontSize: 12, color: TOKEN.tert } },
          '本部署的设置是只读的，无法在这里切换档位。',
        ),
    note
      ? React.createElement(
          'div',
          {
            style: {
              fontSize: 12,
              lineHeight: '18px',
              color: note.tone === 'ok' ? TOKEN.ok : TOKEN.err,
            },
          },
          note.text,
        )
      : null,
    noticeOpen
      ? React.createElement(NoticePanel, {
          onConfirm: run(
            () => writeLevel(scope, current),
            () => `已确认声明，当前档位「${current.label}」。`,
          ),
        })
      : null,
  )
}

const inject = ['slots', 'configForms']

const LABEL = '沟通深度（运维模式预设）'

function apply(ctx) {
  const scope = ctx.configForms.get(PREFS_ENTRY)
  if (scope === undefined) return
  activeScope = scope
  // 两个入口，让用户无论从「插件」页还是「设置 → 内置插件」都能看到四档：
  // 1) plugins.item —— 插件页的卡片列表（详情页渲染完整表单）；
  // 2) settings.plugins.tab —— 设置里的插件视图分页（官方内置插件页就是这么挂的）。
  ctx.effect(
    () =>
      ctx.configForms.whileServed([PREFS_ENTRY], () =>
        ctx.slots.inject(
          'plugins.item',
          () =>
            ctx.slots.register(
              {
                name: 'plugins.item',
                id: 'ops-preset-depth',
                order: 40,
                label: () => LABEL,
                inject: () => ({ scope }),
              },
              Card,
            ),
        ),
      ),
    'ops-preset-ui: communication depth card',
  )
  ctx.effect(
    () =>
      ctx.configForms.whileServed([PREFS_ENTRY], () =>
        ctx.slots.inject(
          'settings.plugins.tab',
          () =>
            ctx.slots.register(
              {
                name: 'settings.plugins.tab',
                id: 'ops-preset',
                order: 20,
                label: () => LABEL,
                inject: () => ({ scope }),
              },
              Card,
            ),
        ),
      ),
    'ops-preset-ui: communication depth settings tab',
  )
}

    return { apply, inject }
  },
})

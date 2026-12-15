/**
 * 运维模式预设 · 插件设置行（profile patch 条目 id: ops-prefs）
 *
 * 职责只有三件，都是「跨会话要记住的东西」：
 *   1. communicationLevel —— 当前沟通深度档位（四档，默认 level_1_weishi / 未识）；
 *   2. hasAcceptedFirstRunNotice —— 首次加载声明是否已确认（确认后不再自动弹窗）；
 *   3. disclaimerAcceptedVersion —— 已确认的声明版本号（声明改版时才再次提示）。
 *
 * 为什么用 `.volatile()`：插件设置表单只显示「活动且唯一可定位的 profile 条目」里的
 * volatile 字段，写回走 profile patch，不重挂插件实例。声明里不含 schema 之外的键，
 * 所以插件设置页由系统按 Config 自动生成，不需要自带客户端 UI。
 *
 * 存档位置由 DSH 的 configEditor 决定（当前 profile 的 patch 文件），本文件不写死任何
 * 本机路径，也不直接读写磁盘配置；只解析自己包内的 settings/*.json 文案。
 *
 * @module dsh-ops-preset/lib/prefs
 */
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import z from '@deepseek-ai/schemastery'
import { defineTool } from '@deepseek-ai/dsh-tools'

/** 本行在 profile patch 里的条目 id（插件设置按这个 id 定位）。 */
export const ROW_ID = 'ops-prefs'
/** 沟通深度四档，顺序即展示顺序；第一项是默认兜底。 */
export const LEVEL_IDS = ['level_1_weishi', 'level_2_shitu', 'level_3_yushu', 'level_4_tongxuan']
/** 四档中文名，与 settings/comm-depth.json 的 label 一一对应。 */
export const LEVEL_LABELS = {
  level_1_weishi: '未识',
  level_2_shitu: '识途',
  level_3_yushu: '驭术',
  level_4_tongxuan: '通玄',
}
/** 未配置、读不到、值不认识时一律兜底为「未识」。 */
export const DEFAULT_LEVEL = 'level_1_weishi'
/** 当前声明版本；改文案时 +1，旧版本用户会再看到一次弹窗。 */
export const DISCLAIMER_VERSION = 1
/** 系统提示词里的动态沟通深度上下文名称。 */
export const DEPTH_CONTEXT_NAME = 'ops-preset.communication-depth'
/** 系统提示词里的动态沟通深度上下文排序；放在 persona 之后、最终闸门段之前。 */
export const DEPTH_CONTEXT_ORDER = 230

/**
 * 按当前插件设置生成沟通深度上下文；provider 每次组装提示词时重读 config，
 * 所以设置页或输入框快捷切换后，下一轮就会按新档位响应。
 * @param value - 配置里的 communicationLevel（volatile 包装值或普通值）。
 * @returns 供系统提示词使用的实时档位说明。
 */
export function renderDepthContext(value) {
  const level = readLevel(value)
  return [
    '【运维模式 · 当前沟通深度（插件设置实时值）】',
    `当前已保存档位：${LEVEL_LABELS[level]}（${level}）。按上方对应档位的表达策略回答。`,
    '优先级：本轮用户显式指定 > 本会话口头切换 > 插件设置 > 默认未识。',
    '四档只改变表达方式与澄清方式；三道闸门、L0–L4 定级、只读优先与人工最后授权在所有档位同等生效。',
  ].join('\n')
}

// ctx.tools 属于受 inject 保护的服务，必须在插件入口声明后才能访问。
// configEditor 故意不写进 inject：本版 cordis 的 inject 没有「可选依赖」语义，
// 写进去会让没装配置编辑器的 profile 卡在 pending；改用 ctx.get('configEditor')
// 免注入读取，缺服务时由 persist() 给出可读报错。
export const inject = ['tools']

export const Config = z.object({
  communicationLevel: z
    .union(LEVEL_IDS.map((id) => z.const(id)))
    .default(DEFAULT_LEVEL)
    .description('沟通深度档位：level_1_weishi（未识，默认）/ level_2_shitu（识途）/ level_3_yushu（驭术）/ level_4_tongxuan（通玄）。只影响表达深度与澄清方式，不削弱任何安全闸门。')
    .volatile(),
  hasAcceptedFirstRunNotice: z
    .boolean()
    .default(false)
    .description('是否已确认过首次加载声明。为 true 后新会话不再自动弹窗；换人共用同一台设备时可在此页面重置为 false 重新引导。')
    .volatile(),
  disclaimerAcceptedVersion: z
    .natural()
    .default(0)
    .description('已确认的使用与免责声明版本号；小于当前声明版本（当前 1）时会再提示一次。')
    .volatile(),
  acceptedLevelLabel: z
    .string()
    .default('')
    .description('确认声明时选中的档位中文名（只用于回看对照，不参与路由判定）。')
    .volatile(),
  acceptedAt: z
    .string()
    .default('')
    .description('确认声明的时间（ISO 8601，本地记录，仅作追溯）。')
    .volatile(),
})

// ── 文案解析：只读本包 settings/*.json，找不到就退回最小可用文案 ──────────────
const settingsDir = join(dirname(fileURLToPath(import.meta.url)), '..', 'settings')
const cache = new Map()

function readJson(file) {
  if (cache.has(file)) return cache.get(file)
  let parsed = null
  try {
    parsed = JSON.parse(readFileSync(join(settingsDir, file), 'utf8'))
  } catch {
    parsed = null
  }
  cache.set(file, parsed)
  return parsed
}

/** 四档卡片文案：优先取 comm-depth.json 的 tiers，缺失时用内置名兜底。 */
function levelCards() {
  const depth = readJson('comm-depth.json')
  const tiers = Array.isArray(depth?.tiers) ? depth.tiers : []
  if (tiers.length > 0) {
    return tiers
      .filter((tier) => LEVEL_IDS.includes(tier?.id))
      .map((tier) => ({
        id: tier.id,
        label: tier.label ?? LEVEL_LABELS[tier.id],
        uiIntro: tier.uiIntro ?? '',
        recommended: tier.default === true,
      }))
  }
  return LEVEL_IDS.map((id) => ({ id, label: LEVEL_LABELS[id], uiIntro: '', recommended: id === DEFAULT_LEVEL }))
}

/** 首次声明文案（settings/first-run.json 的结构化副本）。 */
function noticeDoc() {
  return readJson('first-run.json')
}

/** 把结构化声明渲染成对话里可整段照抄的 Markdown 卡片。 */
function renderNotice(doc) {
  const levels = levelCards()
  const lines = []
  if (!doc) {
    lines.push('### 欢迎使用运维模式预设（开源版）')
    lines.push('声明文案缺失（settings/first-run.json 读不到），请重新安装本预设后再试。')
    return lines.join('\n')
  }
  lines.push(`### ${doc.title}`)
  if (doc.subtitle) lines.push(doc.subtitle)
  const depthBlock = (doc.blocks ?? []).find((block) => block.id === 'depth')
  if (depthBlock) {
    lines.push('', `**${depthBlock.title}**`)
    if (depthBlock.hint) lines.push(depthBlock.hint)
    levels.forEach((level, index) => {
      const mark = level.recommended ? '（默认推荐）' : ''
      lines.push(`${index + 1}. **${level.label}**${mark}：${level.uiIntro}`)
    })
  }
  const disclaimerBlock = (doc.blocks ?? []).find((block) => block.id === 'disclaimer')
  if (disclaimerBlock) {
    lines.push('', `**${disclaimerBlock.title}**`)
    ;(disclaimerBlock.items ?? []).forEach((item, index) => {
      lines.push(`${index + 1}. **${item.title}**：${item.body}`)
    })
  }
  const feedbackBlock = (doc.blocks ?? []).find((block) => block.id === 'feedback')
  if (feedbackBlock) {
    lines.push('', `**${feedbackBlock.title}**`)
    if (feedbackBlock.body) lines.push(feedbackBlock.body)
  }
  if (doc.footer?.hint) lines.push('', doc.footer.hint)
  if (doc.footer?.confirmLabel) lines.push(`- 主按钮：**${doc.footer.confirmLabel}**`)
  return lines.join('\n')
}

// ── Volatile 读值：兼容「包装过的 Volatile」与「已经展开的普通值」 ─────────────
function raw(value, fallback) {
  const unwrapped = value && typeof value.get === 'function' ? value.get() : value
  return unwrapped === undefined || unwrapped === null ? fallback : unwrapped
}

function readLevel(value) {
  const level = raw(value, DEFAULT_LEVEL)
  return LEVEL_IDS.includes(level) ? level : DEFAULT_LEVEL
}

/**
 * 注册四件工具：查状态、取声明卡、写入确认、重置引导。
 * @param ctx - 带 tools 注册表的插件上下文。
 * @param config - 本行配置；volatile 字段是可在运行期读写的包装值。
 */
export function apply(ctx, config) {
  // systemPrompt 不是本插件的必需依赖：不写进 inject，缺服务的 profile 仍能加载；
  // 有该服务时注册动态 provider，让 UI 写入的档位在下一轮提示词里立即生效。
  const systemPrompt = ctx.get('systemPrompt')
  if (systemPrompt !== undefined && typeof systemPrompt.context === 'function') {
    const disposeContext = systemPrompt.context({
      name: DEPTH_CONTEXT_NAME,
      order: DEPTH_CONTEXT_ORDER,
      required: true,
      interpolate: false,
      text: () => renderDepthContext(config.communicationLevel),
    })
    if (typeof disposeContext === 'function' && typeof ctx.effect === 'function') {
      ctx.effect(() => disposeContext, 'ops-prefs: communication depth prompt')
    }
  }

  const snapshot = () => {
    const level = readLevel(config.communicationLevel)
    const accepted = raw(config.hasAcceptedFirstRunNotice, false) === true
    const acceptedVersion = Number(raw(config.disclaimerAcceptedVersion, 0)) || 0
    return {
      rowId: ROW_ID,
      communicationLevel: level,
      communicationLabel: LEVEL_LABELS[level],
      hasAcceptedFirstRunNotice: accepted,
      disclaimerAcceptedVersion: acceptedVersion,
      disclaimerVersion: DISCLAIMER_VERSION,
      shouldShowNotice: !accepted || acceptedVersion < DISCLAIMER_VERSION,
      acceptedAt: String(raw(config.acceptedAt, '')),
    }
  }

  // 写入串行：连点两下确认不会互相覆盖，也不会因为一次失败卡死后续写入。
  let queue = Promise.resolve()
  const persist = (patch) => {
    const write = async () => {
      const entry = ctx.fiber?.entry
      if (entry === undefined) {
        throw new Error('ops-prefs 这一行不是 profile 里可写的配置条目，设置无法保存')
      }
      const editor = ctx.get('configEditor')
      if (editor === undefined) {
        throw new Error('当前 profile 没有 configEditor 服务，设置无法保存')
      }
      await editor.edit(entry, (current) => ({ ...current, ...patch }))
    }
    const next = queue.then(write)
    queue = next.catch(() => {})
    return next
  }

  const statusSchema = {
    type: 'object',
    additionalProperties: false,
    properties: {
      rowId: { type: 'string', required: true },
      communicationLevel: { type: 'string', required: true, enum: [...LEVEL_IDS] },
      communicationLabel: { type: 'string', required: true },
      hasAcceptedFirstRunNotice: { type: 'boolean', required: true },
      disclaimerAcceptedVersion: { type: 'integer', required: true },
      disclaimerVersion: { type: 'integer', required: true },
      shouldShowNotice: { type: 'boolean', required: true },
      acceptedAt: { type: 'string', required: true },
    },
  }

  const statusText = (value) => {
    const tail = value.shouldShowNotice ? '本会话应渲染首次声明卡，等用户确认后调用 ops_prefs_accept。' : '声明已确认，不要再弹窗、不要再追问档位。'
    return `沟通深度：${value.communicationLabel}（${value.communicationLevel}）；首次声明确认：${value.hasAcceptedFirstRunNotice ? '已确认' : '未确认'}，声明版本 ${value.disclaimerAcceptedVersion}/${value.disclaimerVersion}。${tail}`
  }

  ctx.tools.register(
    defineTool({
      name: 'ops_prefs_status',
      description:
        '读取运维模式预设的插件设置：当前沟通深度档位、首次声明是否已确认、已确认的声明版本，并给出本会话是否还需要弹首次声明。新会话开头先调它，不要凭猜测判断用户档位。',
      parameters: {},
      output: { schema: statusSchema, render: (_args, value) => [{ type: 'text', text: statusText(value) }] },
      execute() {
        return Promise.resolve(snapshot())
      },
    }),
  )

  ctx.tools.register(
    defineTool({
      name: 'ops_first_run_notice',
      description:
        '取出首次加载声明卡的完整文案（标题、四档单选卡片、四条必读声明与免责条款、反馈渠道、底部确认按钮），供未确认时原样渲染给用户。已确认时只回一段简短说明，不重复弹窗。',
      parameters: {},
      output: {
        schema: {
          type: 'object',
          additionalProperties: false,
          properties: {
            shouldShowNotice: { type: 'boolean', required: true },
            title: { type: 'string', required: true },
            subtitle: { type: 'string', required: true },
            noticeText: { type: 'string', required: true },
            confirmLabel: { type: 'string', required: true },
            footerHint: { type: 'string', required: true },
            disclaimerVersion: { type: 'integer', required: true },
            levels: {
              type: 'array',
              required: true,
              items: {
                type: 'object',
                additionalProperties: false,
                properties: {
                  id: { type: 'string', required: true, enum: [...LEVEL_IDS] },
                  label: { type: 'string', required: true },
                  uiIntro: { type: 'string', required: true },
                  recommended: { type: 'boolean', required: true },
                },
              },
            },
          },
        },
        render: (_args, value) => [{ type: 'text', text: value.noticeText }],
      },
      execute() {
        const doc = noticeDoc()
        const status = snapshot()
        const levels = levelCards()
        const confirmLabel = doc?.footer?.confirmLabel ?? '确认并开始使用'
        const footerHint = doc?.footer?.hint ?? '点击下方按钮即表示你已知悉上述使用与免责声明'
        const noticeText = status.shouldShowNotice
          ? renderNotice(doc)
          : `首次声明已于此前确认（声明版本 ${status.disclaimerAcceptedVersion}/${DISCLAIMER_VERSION}），本次不再弹窗。需要重看或换人重置，请调用 ops_prefs_reset。`
        return Promise.resolve({
          shouldShowNotice: status.shouldShowNotice,
          title: doc?.title ?? '欢迎使用运维模式预设（开源版）',
          subtitle: doc?.subtitle ?? '',
          noticeText,
          confirmLabel,
          footerHint,
          disclaimerVersion: DISCLAIMER_VERSION,
          levels,
        })
      },
    }),
  )

  ctx.tools.register(
    defineTool({
      name: 'ops_prefs_accept',
      description:
        '把用户在首次声明卡里选中的沟通深度档位与「已确认声明」标记写入插件设置（持久化，跨会话生效）。仅在用户点了「确认并开始使用」之后调用；调用后本会话与其他新会话都不再弹窗。',
      parameters: {
        communicationLevel: {
          type: 'string',
          required: true,
          enum: [...LEVEL_IDS],
          description: '用户选中的档位：level_1_weishi（未识）/ level_2_shitu（识途）/ level_3_yushu（驭术）/ level_4_tongxuan（通玄）。',
        },
      },
      output: { schema: statusSchema, render: (_args, value) => [{ type: 'text', text: `已保存设置。${statusText(value)}` }] },
      async execute(args) {
        const level = String(args.communicationLevel ?? '')
        if (!LEVEL_IDS.includes(level)) {
          throw new Error(`未知档位 ${level}，只能是 ${LEVEL_IDS.join(' / ')}`)
        }
        await persist({
          communicationLevel: level,
          hasAcceptedFirstRunNotice: true,
          disclaimerAcceptedVersion: DISCLAIMER_VERSION,
          acceptedLevelLabel: LEVEL_LABELS[level],
          acceptedAt: new Date().toISOString(),
        })
        return {
          ...snapshot(),
          communicationLevel: level,
          communicationLabel: LEVEL_LABELS[level],
          hasAcceptedFirstRunNotice: true,
          disclaimerAcceptedVersion: DISCLAIMER_VERSION,
          shouldShowNotice: false,
        }
      },
    }),
  )

  ctx.tools.register(
    defineTool({
      name: 'ops_prefs_reset',
      description:
        '重置首次引导：让「插件设置」里的首次声明标记回到未确认，下次新会话重新弹窗选档。mode=notice_only 保留当前档位（重看声明 / 换人但不改档）；mode=full 连同档位一起回默认「未识」。用户说「换人用」「重新看声明」「重置首次引导」时调用。',
      parameters: {
        mode: {
          type: 'string',
          enum: ['notice_only', 'full'],
          description: 'notice_only（默认）只重置声明标记；full 连档位一起回默认「未识」。',
        },
      },
      output: { schema: statusSchema, render: (_args, value) => [{ type: 'text', text: `已重置首次引导。${statusText(value)}` }] },
      async execute(args) {
        const mode = String(args.mode ?? 'notice_only')
        if (mode !== 'notice_only' && mode !== 'full') {
          throw new Error(`未知模式 ${mode}，只能是 notice_only / full`)
        }
        const patch = {
          hasAcceptedFirstRunNotice: false,
          disclaimerAcceptedVersion: 0,
          acceptedAt: '',
        }
        if (mode === 'full') {
          patch.communicationLevel = DEFAULT_LEVEL
          patch.acceptedLevelLabel = ''
        }
        await persist(patch)
        const current = snapshot()
        return {
          ...current,
          communicationLevel: mode === 'full' ? DEFAULT_LEVEL : current.communicationLevel,
          communicationLabel: mode === 'full' ? LEVEL_LABELS[DEFAULT_LEVEL] : current.communicationLabel,
          hasAcceptedFirstRunNotice: false,
          disclaimerAcceptedVersion: 0,
          shouldShowNotice: true,
          acceptedAt: '',
        }
      },
    }),
  )
}

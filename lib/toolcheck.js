/**
 * 运维模式预设 · 工具自检行（profile patch 条目 id: ops-toolcheck）
 *
 * 只有一个职责：把「当前宿主实际注册了哪些工具」变成一条可被模型引用的快照，
 * 而不是让模型凭记忆声称某个工具可用。核对源是宿主自己的注册表
 * （ctx.tools.schemas()，省略 scope 即全局视图），契约来自
 * settings/tool-selfcheck.json，纯比对逻辑在 ./toolcheck-core.js。
 *
 * 为什么不在 Config 里存「上次快照」：那条路要 configEditor 写 profile patch，
 * 会把一次只读核对变成写盘动作，而且要在插件设置页多出一个没人想调的表单。
 * 压缩前后是同一个进程、同一份模块实例，所以模块级 lastSignature 足够；
 * 换会话时最多让「与上次是否一致」少一句参考，不影响可用性判定。
 *
 * @module dsh-ops-preset/lib/toolcheck
 */
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { defineTool } from '@deepseek-ai/dsh-tools'
import { REASONS, badgeText, compareToolset, menuText, noticeText } from './toolcheck-core.js'

/** 本行在 profile patch 里的条目 id。 */
export const ROW_ID = 'ops-toolcheck'
/** 模型可见的工具名。 */
export const TOOL_NAME = 'ops_tool_snapshot'

// tools 是受 inject 保护的服务：不声明就拿不到真实注册表。
export const inject = ['tools']

const settingsDir = join(dirname(fileURLToPath(import.meta.url)), '..', 'settings')

/** 契约文件读不到时的最小兜底：仍然能报「实际有哪些工具」，只是没有对照清单。 */
const EMPTY_CONTRACT = { schemaVersion: 1, contract: 'ops-toolcheck', baseline: '', categories: [], tools: [], excluded: [] }

let contractCache
/** 读 settings/tool-selfcheck.json（只读一次，解析失败就退到空契约）。 */
export function loadContract() {
  if (contractCache !== undefined) return contractCache
  try {
    const parsed = JSON.parse(readFileSync(join(settingsDir, 'tool-selfcheck.json'), 'utf8'))
    contractCache = parsed && typeof parsed === 'object' ? parsed : EMPTY_CONTRACT
  } catch {
    contractCache = EMPTY_CONTRACT
  }
  return contractCache
}

/** 上一次快照签名（同进程内有效，用于压缩后回答「和之前一样吗」）。 */
let lastSignature = ''

/**
 * 取宿主真实注册的工具名。
 * @param ctx - 带 tools 注册表的插件上下文。
 * @returns 工具名数组。
 */
export function mountedToolNames(ctx) {
  const registry = ctx?.tools
  if (registry === undefined || registry === null) {
    throw new Error('当前 profile 没有 tools 注册表，拿不到真实工具清单；先按正文里的工具集人工核对')
  }
  for (const method of ['schemas', 'definitions']) {
    if (typeof registry[method] !== 'function') continue
    const list = registry[method]()
    if (Array.isArray(list)) {
      return list.map((item) => item?.name).filter((name) => typeof name === 'string')
    }
  }
  throw new Error('tools 注册表既没有 schemas() 也没有 definitions()，无法核对当前工具集；先按正文里的工具集人工核对')
}

/**
 * 注册 ops_tool_snapshot。
 * @param ctx - 插件上下文（需要 tools 服务）。
 */
export function apply(ctx) {
  const needSchema = {
    type: 'array',
    required: true,
    items: {
      type: 'object',
      additionalProperties: false,
      properties: {
        name: { type: 'string', required: true },
        label: { type: 'string', required: true },
        available: { type: 'boolean', required: true },
        level: { type: 'string', required: true, enum: ['required', 'optional'] },
        degrade: { type: 'string', required: true },
        fix: { type: 'string', required: true },
      },
    },
  }

  const resultSchema = {
    type: 'object',
    additionalProperties: false,
    properties: {
      contract: { type: 'string', required: true },
      baseline: { type: 'string', required: true },
      platform: { type: 'string', required: true },
      reason: { type: 'string', required: true, enum: [...REASONS] },
      generatedAt: { type: 'string', required: true },
      expectedTotal: { type: 'integer', required: true },
      availableCount: { type: 'integer', required: true },
      available: { type: 'array', required: true, items: { type: 'string' } },
      missing: {
        type: 'array',
        required: true,
        items: {
          type: 'object',
          additionalProperties: false,
          properties: {
            name: { type: 'string', required: true },
            label: { type: 'string', required: true },
            category: { type: 'string', required: true },
            level: { type: 'string', required: true, enum: ['required', 'optional'] },
            degrade: { type: 'string', required: true },
            fix: { type: 'string', required: true },
          },
        },
      },
      missingRequired: { type: 'array', required: true, items: { type: 'string' } },
      extra: { type: 'array', required: true, items: { type: 'string' } },
      excluded: {
        type: 'array',
        required: true,
        items: {
          type: 'object',
          additionalProperties: false,
          properties: {
            name: { type: 'string', required: true },
            reason: { type: 'string', required: true },
          },
        },
      },
      need: needSchema,
      verdict: { type: 'string', required: true, enum: ['ok', 'degraded', 'blocked'] },
      signature: { type: 'string', required: true },
      changeSummary: { type: 'string', required: true },
      badge: { type: 'string', required: true },
      notice: { type: 'string', required: true },
      recheckLine: { type: 'string', required: true },
      table: { type: 'string', required: true },
    },
  }

  const renderText = (value) => (value.reason === 'menu' || value.reason === 'manual'
    ? value.table
    : [value.recheckLine, value.notice].filter((part) => part.length > 0).join(''))

  ctx.tools.register(
    defineTool({
      name: TOOL_NAME,
      description:
        '读出当前宿主真实注册的工具清单，并与本预设的工具契约（settings/tool-selfcheck.json）对照，返回可用 / 缺失 / 契约外额外工具、必用缺口，以及任务缺口时该降级还是该反馈。新会话起手、上下文压缩后、用户点「工具自检 / 查工具」、或某一步想用的工具可能不在时调用；没有具体任务目标时只引用 badge 那一行，不要逐条罗列可选工具的缺失。',
      parameters: {
        reason: {
          type: 'string',
          enum: [...REASONS],
          description:
            'session-start（新会话首轮核对，默认）/ first-turn（首轮角标顺带核对）/ menu（菜单里的工具自检全表）/ after-compaction（压缩后复检，会带「已重新核对当前工具集」）/ task-gap（某一步实际要用的工具可能不在）/ manual（用户主动要求）。',
        },
        need: {
          type: 'array',
          items: { type: 'string' },
          description: '当前这一步实际要用到的工具名（如 ["pwsh"]）。给了它就会直接判定该步是能降级继续、还是卡住需要补齐。',
        },
      },
      output: {
        schema: resultSchema,
        render: (_args, value) => [{ type: 'text', text: renderText(value) }],
      },
      async execute(args) {
        const reason = REASONS.includes(args?.reason) ? args.reason : 'session-start'
        const need = Array.isArray(args?.need) ? args.need.filter((name) => typeof name === 'string' && name.length > 0) : []
        const contract = loadContract()
        const names = mountedToolNames(ctx)
        const previousSignature = reason === 'after-compaction' ? lastSignature : ''
        const result = compareToolset(contract, names, { platform: process.platform, need, previousSignature })
        if (lastSignature !== result.signature) lastSignature = result.signature
        const changeSummary = result.changes.compared
          ? `新增 ${result.changes.added.length} 项、减少 ${result.changes.removed.length} 项`
          : '本次未与上次比较'
        return {
          contract: result.contract,
          baseline: result.baseline,
          platform: result.platform,
          reason,
          generatedAt: new Date().toISOString(),
          expectedTotal: result.expectedTotal,
          availableCount: result.availableCount,
          available: result.available,
          missing: result.missing.map((tool) => ({
            name: tool.name,
            label: tool.label,
            category: tool.category,
            level: tool.level,
            degrade: tool.degrade,
            fix: tool.fix,
          })),
          missingRequired: result.missingRequired,
          extra: result.extra,
          excluded: result.excluded.map((entry) => ({ name: String(entry.name), reason: String(entry.reason ?? '') })),
          need: result.need,
          verdict: result.verdict,
          signature: result.signature,
          changeSummary,
          badge: badgeText(result),
          notice: noticeText(result, { reason }),
          recheckLine: reason === 'after-compaction' || reason === 'task-gap' ? '已重新核对当前工具集。' : '',
          table: menuText(result, contract),
        }
      },
    }),
  )
}

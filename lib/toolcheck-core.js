/**
 * 运维模式预设 · 工具自检的纯逻辑（可脱离宿主单测）
 *
 * 这里只做三件事，不碰任何宿主服务、不读磁盘：
 *   1. 按当前平台把 settings/tool-selfcheck.json 的契约展开成「本次应有哪些工具」；
 *   2. 拿宿主的实际注册结果与契约对照，分出 available / missing / extra / excluded；
 *   3. 生成三种文案：首轮一行角标（克制，不刷屏）、菜单全表、任务缺口分支。
 *
 * 判定口径必须是「宿主真实注册了什么」，而不是「预设希望有什么」——所以这个模块
 * 只接收 mountedNames，绝不自己拼一份名单。
 *
 * @module dsh-ops-preset/lib/toolcheck-core
 */

/** ops_tool_snapshot 的 reason 取值；决定文案详略与是否带「已重新核对」前缀。 */
export const REASONS = ['session-start', 'first-turn', 'menu', 'after-compaction', 'task-gap', 'manual']

/** 首轮角标里允许出现的最长字符数，超过就说明在刷屏。 */
export const BADGE_MAX_CHARS = 48

/**
 * 把契约展开成当前平台的预期清单。
 * @param contract - settings/tool-selfcheck.json 解析结果。
 * @param platform - process.platform 的值（win32 / darwin / linux ...）。
 * @returns 预期工具（含分类降级/补齐文案）与被排除项。
 */
function expandContract(contract, platform) {
  const platformKey = platform === 'win32' ? 'win32' : 'posix'
  const categories = new Map()
  for (const category of Array.isArray(contract?.categories) ? contract.categories : []) {
    categories.set(category.id, category)
  }
  const excludedNames = new Set(
    (Array.isArray(contract?.excluded) ? contract.excluded : []).map((entry) => entry.name),
  )
  const catalog = []
  for (const tool of Array.isArray(contract?.tools) ? contract.tools : []) {
    if (!tool?.name) continue
    if (excludedNames.has(tool.name)) continue
    const scope = tool.platform ?? 'any'
    if (scope !== 'any' && scope !== platformKey) continue
    const category = categories.get(tool.category) ?? { id: tool.category, label: tool.category }
    catalog.push({
      name: tool.name,
      label: tool.label ?? tool.name,
      category: category.id,
      categoryLabel: category.label ?? category.id,
      level: tool.level === 'required' ? 'required' : 'optional',
      degrade: tool.degrade ?? category.degrade ?? '降级方案未在契约里声明，按现有工具手工作业',
      fix: tool.fix ?? category.fix ?? '检查 profile 里对应的插件行是否被禁用',
      dynamic: tool.dynamic === true,
    })
  }
  return {
    catalog,
    excluded: Array.isArray(contract?.excluded) ? [...contract.excluded] : [],
    categories: [...categories.values()],
    platform: platformKey,
  }
}

/**
 * 把契约展开成当前平台的预期清单。
 * dynamic 条目（例如 CUA 开启后宿主才下发的 cua_run_code）只在真实挂载时进入分母，
 * 关闭时既不算缺口，也不改变固定契约的 N/M；这样 0.2.2-rc.5 与 0.3.0-rc2 的默认角标一致。
 * @param contract - settings/tool-selfcheck.json 解析结果。
 * @param platform - process.platform 的值（win32 / darwin / linux ...）。
 * @param mountedNames - 当前作用域实际挂载的工具名；缺省时动态条目不进入预期清单。
 * @returns 预期工具（含分类降级/补齐文案）与被排除项。
 */
export function planExpectations(contract, platform, mountedNames = []) {
  const expanded = expandContract(contract, platform)
  const mounted = new Set((Array.isArray(mountedNames) ? mountedNames : []).filter((name) => typeof name === 'string'))
  const expected = expanded.catalog.filter((tool) => !tool.dynamic || mounted.has(tool.name))
  return {
    expected,
    catalog: expanded.catalog,
    excluded: expanded.excluded,
    categories: expanded.categories,
    platform: expanded.platform,
  }
}

/**
 * 对照：宿主实际挂载的工具 vs 契约。
 * @param contract - settings/tool-selfcheck.json 解析结果。
 * @param mountedNames - 宿主 ctx.tools 里真实可见的工具名。
 * @param options - { platform, need, previousSignature }
 *   need：当前任务实际要用的工具名（只判定这些，不判定全量）；
 *   previousSignature：上一次快照的签名，用来判断压缩后工具集有没有变。
 * @returns 对照结果与三条文案原料。
 */
export function compareToolset(contract, mountedNames, options = {}) {
  const mounted = new Set((Array.isArray(mountedNames) ? mountedNames : []).filter((name) => typeof name === 'string'))
  const plan = planExpectations(contract, options.platform, [...mounted])
  const expectedNames = new Set(plan.expected.map((tool) => tool.name))
  const available = []
  const missing = []
  for (const tool of plan.expected) {
    if (mounted.has(tool.name)) available.push({ name: tool.name, label: tool.label, category: tool.category })
    else missing.push(tool)
  }
  const excludedNames = new Set(plan.excluded.map((entry) => entry.name))
  const extra = [...mounted].filter((name) => !expectedNames.has(name)).sort()

  const missingRequired = missing.filter((tool) => tool.level === 'required')
  const need = (Array.isArray(options.need) ? options.need : []).filter((name) => typeof name === 'string' && name.length > 0)
  const needReport = need.map((name) => {
    const known = plan.catalog.find((tool) => tool.name === name)
    const isAvailable = mounted.has(name)
    return {
      name,
      available: isAvailable,
      level: known?.level ?? 'optional',
      label: known?.label ?? name,
      degrade: known?.degrade ?? '换一条不依赖它的取证路径继续',
      fix: known?.fix ?? '确认 profile 里对应的插件行存在且没被禁用',
    }
  })
  const unavailableNeed = needReport.filter((entry) => !entry.available)

  let verdict = 'ok'
  if (unavailableNeed.length > 0) {
    verdict = unavailableNeed.some((entry) => entry.level === 'required') ? 'blocked' : 'degraded'
  } else if (need.length === 0 && missingRequired.length > 0) {
    verdict = 'blocked'
  }

  const signature = signatureOf([...mounted])
  const previous = typeof options.previousSignature === 'string' ? options.previousSignature : ''
  const changes = {
    compared: previous.length > 0,
    added: [],
    removed: [],
  }
  if (changes.compared) {
    const before = new Set(previous.split(',').filter(Boolean))
    const after = new Set(mounted)
    changes.added = [...after].filter((name) => !before.has(name)).sort()
    changes.removed = [...before].filter((name) => !after.has(name)).sort()
  }

  return {
    contract: contract?.contract ?? 'ops-toolcheck',
    schemaVersion: contract?.schemaVersion ?? 1,
    baseline: contract?.baseline ?? '',
    platform: plan.platform,
    expectedTotal: plan.expected.length,
    available: available.map((entry) => entry.name),
    availableCount: available.length,
    missing,
    missingRequired: missingRequired.map((tool) => tool.name),
    extra,
    excluded: plan.excluded,
    need: needReport,
    verdict,
    signature,
    changes,
  }
}

/** 快照签名：排序后逗号拼接，只用于「和上次比有没有变」。 */
export function signatureOf(names) {
  return [...new Set((Array.isArray(names) ? names : []).filter((name) => typeof name === 'string'))].sort().join(',')
}

/**
 * 首轮/状态角标：一行、克制、不列全量缺口。
 * @param result - compareToolset 的返回值。
 * @returns 形如「工具 已核检 38/38」或「工具 已核检 35/38 · 必用缺 pwsh」。
 */
export function badgeText(result) {
  const head = `工具 已核检 ${result.availableCount}/${result.expectedTotal}`
  if (result.missingRequired.length === 0) return head
  const line = `${head} · 必用缺 ${result.missingRequired.slice(0, 3).join(' / ')}`
  return line.length > BADGE_MAX_CHARS ? `${head} · 必用缺 ${result.missingRequired.length} 项` : line
}

/**
 * 单行结论：首轮、压缩后复检、任务缺口都用它，详略由 reason 决定。
 * 关键：没有具体任务目标时，不把可选工具的缺失一股脑倒出来。
 * @param result - compareToolset 的返回值。
 * @param options - { reason }
 * @returns 一句话文案。
 */
export function noticeText(result, options = {}) {
  const reason = REASONS.includes(options.reason) ? options.reason : 'session-start'
  const parts = []
  if (reason === 'after-compaction' || reason === 'task-gap') parts.push('已重新核对当前工具集。')
  parts.push(`${badgeText(result)}。`)
  if (reason === 'after-compaction' && result.changes.compared) {
    if (result.changes.added.length === 0 && result.changes.removed.length === 0) {
      parts.push('与压缩前一致。')
    } else {
      if (result.changes.added.length > 0) parts.push(`新增 ${result.changes.added.join(' / ')}。`)
      if (result.changes.removed.length > 0) parts.push(`减少 ${result.changes.removed.join(' / ')}。`)
    }
  }
  if (result.missingRequired.length > 0) {
    const first = result.missing.find((tool) => tool.level === 'required')
    parts.push(`必用缺 ${result.missingRequired.join(' / ')}；先按降级走：${first?.degrade ?? ''}。`)
  }
  if (reason === 'task-gap') {
    const blocked = result.need.filter((entry) => !entry.available && entry.level === 'required')
    const degraded = result.need.filter((entry) => !entry.available && entry.level === 'optional')
    if (blocked.length > 0) {
      parts.push(`这一步做不下去：缺 ${blocked.map((entry) => `${entry.name}（${entry.label}）`).join('、')}；补齐方式：${blocked[0].fix}。`)
    } else if (degraded.length > 0) {
      parts.push(`改用替代方案继续：缺 ${degraded.map((entry) => entry.name).join('、')}，${degraded[0].degrade}。`)
    } else if (result.need.length > 0) {
      parts.push('本步要用的工具都在，继续。')
    }
  }
  return parts.join('')
}

/**
 * 菜单里的工具自检全表（主动触发时才用，允许长）。
 * @param result - compareToolset 的返回值。
 * @param contract - settings/tool-selfcheck.json 解析结果（取分类中文名）。
 * @returns Markdown 文本。
 */
export function menuText(result, contract) {
  const byCategory = new Map()
  for (const category of Array.isArray(contract?.categories) ? contract.categories : []) {
    byCategory.set(category.id, { label: category.label ?? category.id, rows: [] })
  }
  for (const tool of Array.isArray(contract?.tools) ? contract.tools : []) {
    const bucket = byCategory.get(tool.category)
    if (bucket) bucket.rows.push(tool)
  }
  const availableSet = new Set(result.available)
  const missingSet = new Set(result.missing.map((tool) => tool.name))
  const lines = [
    `工具自检｜平台 ${result.platform}｜已核检 ${result.availableCount}/${result.expectedTotal}｜基线 ${result.baseline || '未声明'}`,
    '',
    '| 分类 | 工具 | 状态 |',
    '| --- | --- | --- |',
  ]
  for (const [id, bucket] of byCategory) {
    if (bucket.rows.length === 0) continue
    for (const tool of bucket.rows) {
      const state = availableSet.has(tool.name)
        ? '可用'
        : missingSet.has(tool.name)
          ? '缺'
          : tool.dynamic === true
            ? '按需（当前未挂载）'
            : '不适用'
      lines.push(`| ${bucket.label} | \`${tool.name}\`${tool.level === 'required' ? '（必用）' : ''} | ${state} |`)
    }
  }
  if (result.missingRequired.length > 0) {
    const first = result.missing.find((tool) => tool.level === 'required')
    lines.push('', `必用缺口：${result.missingRequired.join(' / ')}。降级：${first?.degrade ?? ''}；补齐：${first?.fix ?? ''}。`)
  }
  if (result.extra.length > 0) {
    lines.push('', `契约外的额外工具（宿主实际挂载）：${result.extra.join(' / ')}。`)
  }
  if (result.excluded.length > 0) {
    lines.push('', `预设有意关闭：${result.excluded.map((entry) => `${entry.name}（${entry.reason}）`).join('；')}。`)
  }
  lines.push('', '状态以上表为准：表里「可用」的工具才允许写进结论，「缺」的工具不许假装调用过。')
  return lines.join('\n')
}

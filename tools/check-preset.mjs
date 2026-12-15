// 校验 ops preset bundle 里每个插件名都能在当前 payload 运行时树里解析到。
import { createRequire } from 'node:module'
import { existsSync, readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'

const dshPkgDir = process.argv[2] // <payload>\resources\app\dsh\node_modules\@deepseek-ai\dsh
const patchFile = process.argv[3]
const require_ = createRequire(join(dshPkgDir, 'package.json'))
const runtimeVersion = JSON.parse(readFileSync(join(dshPkgDir, 'package.json'), 'utf8')).version ?? ''
const runtimeParts = /^(\d+)\.(\d+)\./.exec(runtimeVersion)
// 0.3.0 起允许预设为被宿主移除的插件加 disabled 解析守卫；0.2.2 仍要求这些包真实存在。
const runtimeAllowsGuardedOptional = runtimeParts !== null && (Number(runtimeParts[1]) > 0 || Number(runtimeParts[2]) >= 3)

// bundle 自己的模块行（name 以自己的包名开头，例如 dsh-ops-preset/lib/prefs.js）不可能在
// payload 树里解析到——它由安装进 profile 的 bundle 副本提供，所以按 bundle 根的相对文件校验。
const bundleRoot = dirname(patchFile)
let ownPackage = ''
try {
  ownPackage = JSON.parse(readFileSync(join(bundleRoot, 'package.json'), 'utf8')).name ?? ''
} catch {
  ownPackage = ''
}

const text = readFileSync(patchFile, 'utf8')
// bundle 的附属包（ui/ 里的独立客户端包，例如 dsh-ops-preset-ui）：它不进 payload 树，
// 由安装脚本复制到 profile 的 node_modules，所以按 bundle 里的 ui/package.json 校验。
const siblingPackages = {}
for (const sub of ['ui']) {
  try {
    const pkg = JSON.parse(readFileSync(join(bundleRoot, sub, 'package.json'), 'utf8'))
    if (typeof pkg.name === 'string' && pkg.name.length > 0) siblingPackages[pkg.name] = join(bundleRoot, sub)
  } catch {
    // 老版本 bundle 没有 ui/，忽略
  }
}
// 只收「像包名/模块说明符」的值：配置里的展示名（例如 preset 的 name: 运维模式）不是插件名，
// 不能被当成要解析的目标。
const packageSpec = /^\s*-?\s*name:\s*'?((?:@[a-z0-9-]+\/)?[a-z0-9][a-z0-9._-]*(?:\/[A-Za-z0-9._-]+)*)'?\s*$/gim
const names = [...text.matchAll(packageSpec)].map((m) => m[1].trim())

const unique = [...new Set(names)]
const missing = []
const optional = []
const patchLines = text.split(/\r?\n/)
function guardedByPackageResolve(name) {
  const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
  const guard = new RegExp(`resolve\\((['"])${escaped}/package\\.json\\1\\)`)
  for (let index = 0; index < patchLines.length; index += 1) {
    const line = patchLines[index].trim()
    if (line !== `name: '${name}'` && line !== `name: ${name}`) continue
    const nearby = patchLines.slice(index + 1, index + 5).join('\n')
    if (nearby.includes('disabled: !!js') && guard.test(nearby)) return true
  }
  return false
}
for (const name of unique) {
  if (name.startsWith('cordis:')) continue
  if (ownPackage && name.startsWith(`${ownPackage}/`)) {
    const relative = name.slice(ownPackage.length + 1)
    if (!existsSync(join(bundleRoot, relative))) missing.push(`${name} :: bundle 内缺少文件 ${relative}`)
    continue
  }
  let sibling = false
  for (const [siblingName, siblingDir] of Object.entries(siblingPackages)) {
    if (name !== siblingName && !name.startsWith(`${siblingName}/`)) continue
    sibling = true
    const relative = name === siblingName ? 'package.json' : name.slice(siblingName.length + 1)
    if (!existsSync(join(siblingDir, relative))) missing.push(`${name} :: ui/ 内缺少文件 ${relative}`)
    break
  }
  if (sibling) continue
  try {
    require_.resolve(`${name}/package.json`)
  } catch (error) {
    // 有些包用 exports 挡住了 package.json 子路径，退一步解析包主入口。
    try {
      require_.resolve(name)
    } catch {
      if (runtimeAllowsGuardedOptional && guardedByPackageResolve(name)) {
        optional.push(name)
      } else {
        missing.push(`${name} :: ${error instanceof Error ? error.message.split('\n')[0] : String(error)}`)
      }
    }
  }
}

console.log(`checked ${unique.length} names (dsh ${runtimeVersion || 'unknown'})`)
if (optional.length) console.log(`optional (guarded, absent in this runtime): ${optional.join(', ')}`)
if (missing.length) {
  console.log('MISSING:')
  for (const row of missing) console.log('  ' + row)
  process.exitCode = 1
} else {
  console.log('all plugin names resolve in the payload runtime')
}

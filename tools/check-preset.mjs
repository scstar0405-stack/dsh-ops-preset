// 校验 ops preset bundle 里每个插件名都能在当前 payload 运行时树里解析到。
import { createRequire } from 'node:module'
import { existsSync, readFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const scriptRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..')

function usage() {
  console.log('用法: node tools/check-preset.mjs [<dsh 包目录>] [cordis.patch.yml]')
  console.log('      node tools/check-preset.mjs --dsh <dsh 包目录> [--patch <cordis.patch.yml>]')
  console.log('      不给参数时从 DSH_ROOT、当前目录/仓库上层的 node_modules 或常见安装布局自动探测。')
}

let dshArg = ''
let patchArg = ''
const argv = process.argv.slice(2)
for (let index = 0; index < argv.length; index += 1) {
  const arg = argv[index]
  if (arg === '--help' || arg === '-h') {
    usage()
    process.exit(0)
  }
  if (arg === '--dsh' || arg === '-d') {
    dshArg = argv[++index] ?? ''
    continue
  }
  if (arg === '--patch' || arg === '-p') {
    patchArg = argv[++index] ?? ''
    continue
  }
  if (arg.startsWith('-')) {
    console.error(`未知参数: ${arg}`)
    usage()
    process.exit(2)
  }
  if (!dshArg) dshArg = arg
  else if (!patchArg) patchArg = arg
  else {
    console.error(`多余的参数: ${arg}`)
    usage()
    process.exit(2)
  }
}

function packageNameAt(dir) {
  try {
    return JSON.parse(readFileSync(join(dir, 'package.json'), 'utf8')).name ?? ''
  } catch {
    return ''
  }
}

function dshPackageDir(candidate) {
  if (!candidate) return ''
  const root = resolve(candidate)
  const probes = [
    root,
    join(root, 'resources', 'app', 'dsh', 'node_modules', '@deepseek-ai', 'dsh'),
    join(root, 'node_modules', '@deepseek-ai', 'dsh'),
    join(root, 'resources', 'app', 'dsh'),
  ]
  for (const probe of probes) {
    if (packageNameAt(probe) === '@deepseek-ai/dsh') return probe
  }
  return ''
}

function searchUp(start) {
  let dir = resolve(start)
  for (;;) {
    for (const probe of [
      join(dir, 'node_modules', '@deepseek-ai', 'dsh'),
      join(dir, 'resources', 'app', 'dsh', 'node_modules', '@deepseek-ai', 'dsh'),
    ]) {
      if (packageNameAt(probe) === '@deepseek-ai/dsh') return probe
    }
    const parent = dirname(dir)
    if (parent === dir) return ''
    dir = parent
  }
}

function discoverDshPackageDir() {
  if (dshArg) {
    const resolved = dshPackageDir(dshArg)
    if (resolved) return resolved
    console.error(`指定的 DSH 包目录无效: ${dshArg}`)
    process.exit(2)
  }
  if (process.env.DSH_ROOT) {
    const resolved = dshPackageDir(process.env.DSH_ROOT)
    if (resolved) return resolved
    console.error(`DSH_ROOT 指向的目录里找不到 @deepseek-ai/dsh: ${process.env.DSH_ROOT}`)
    process.exit(2)
  }
  for (const start of [scriptRoot, process.cwd()]) {
    const found = searchUp(start)
    if (found) return found
  }
  const installCandidates = []
  if (process.env.LOCALAPPDATA) installCandidates.push(join(process.env.LOCALAPPDATA, 'Programs', 'DeepSeek Harness'))
  if (process.env.ProgramFiles) installCandidates.push(join(process.env.ProgramFiles, 'DeepSeek Harness'))
  for (const candidate of installCandidates) {
    const found = dshPackageDir(candidate)
    if (found) return found
  }
  return ''
}

const dshPkgDir = discoverDshPackageDir()
if (!dshPkgDir) {
  console.error('找不到 @deepseek-ai/dsh 运行时：请显式传 <dsh 包目录>，或设置 DSH_ROOT，或把 DSH 包装在当前目录的 node_modules 里。')
  usage()
  process.exit(1)
}
const patchFile = resolve(patchArg || join(scriptRoot, 'cordis.patch.yml'))
if (!existsSync(patchFile)) {
  console.error(`找不到 patch 文件: ${patchFile}`)
  process.exit(2)
}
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

console.log(`checked ${unique.length} names (dsh ${runtimeVersion || 'unknown'} @ ${dshPkgDir})`)
if (optional.length) console.log(`optional (guarded, absent in this runtime): ${optional.join(', ')}`)
if (missing.length) {
  console.log('MISSING:')
  for (const row of missing) console.log('  ' + row)
  process.exitCode = 1
} else {
  console.log('all plugin names resolve in the payload runtime')
}

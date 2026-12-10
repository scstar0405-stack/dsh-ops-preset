// 校验 ops preset bundle 里每个插件名都能在当前 payload 运行时树里解析到。
import { createRequire } from 'node:module'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const dshPkgDir = process.argv[2] // <payload>\resources\app\dsh\node_modules\@deepseek-ai\dsh
const patchFile = process.argv[3]
const require_ = createRequire(join(dshPkgDir, 'package.json'))

const text = readFileSync(patchFile, 'utf8')
const names = [...text.matchAll(/^\s*-?\s*name:\s*'([^']+)'/gm)].map((m) => m[1])

const unique = [...new Set(names)]
const missing = []
for (const name of unique) {
  if (name.startsWith('cordis:')) continue
  try {
    require_.resolve(`${name}/package.json`)
  } catch (error) {
    // 有些包用 exports 挡住了 package.json 子路径，退一步解析包主入口。
    try {
      require_.resolve(name)
    } catch {
      missing.push(`${name} :: ${error instanceof Error ? error.message.split('\n')[0] : String(error)}`)
    }
  }
}

console.log(`checked ${unique.length} names`)
if (missing.length) {
  console.log('MISSING:')
  for (const row of missing) console.log('  ' + row)
  process.exitCode = 1
} else {
  console.log('all plugin names resolve in the payload runtime')
}

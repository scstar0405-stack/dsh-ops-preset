#requires -Version 5.1
<#
  自检「运维模式」bundle 的内容厚度，而不只是「能不能解析」。

  verify.ps1 回答的是「装得上吗」（插件名解析 + dump-config + 冷启动）；
  本脚本回答的是「装上以后有料吗」：
    1. cordis.patch.yml 里人设的关键口径还在不在（分级、因果、盲区、闸门阈值）；
    2. 三份技能是否都在、frontmatter 是否完整、各自的关键小节是否被删改掉；
    3. 每份技能的字数下限（防止有人把正文删成骨架后仍然 PASS）；
    4. tools/ 与 package.json 的 bundle 声明是否齐全。

  用法：
    powershell -ExecutionPolicy Bypass -File tools\ops-verify.ps1
    powershell -ExecutionPolicy Bypass -File tools\ops-verify.ps1 -BundleRoot <bundle 根目录>
  退出码：0 全过；1 有 FAIL。
#>
[CmdletBinding()]
param(
  [string]$BundleRoot = ''
)

if ([string]::IsNullOrWhiteSpace($BundleRoot)) {
  $self = if ($PSCommandPath) { $PSCommandPath } else { $MyInvocation.MyCommand.Path }
  $dir = Split-Path -Parent $self
  if ((Split-Path -Leaf $dir) -eq 'tools') { $dir = Split-Path -Parent $dir }
  $BundleRoot = $dir
}

$ErrorActionPreference = 'Stop'
$fail = 0
$total = 0

function Check([string]$name, [bool]$ok, [string]$detail = '') {
  $script:total++
  if ($ok) {
    Write-Host ("PASS  {0}" -f $name) -ForegroundColor DarkGreen
  } else {
    $script:fail++
    Write-Host ("FAIL  {0}  {1}" -f $name, $detail) -ForegroundColor Red
  }
}

Write-Host ("== 自检 bundle：{0}" -f $BundleRoot) -ForegroundColor Cyan

# ── 1. 文件齐备 ───────────────────────────────────────────────────────────
$patchPath = Join-Path $BundleRoot 'cordis.patch.yml'
$pkgPath = Join-Path $BundleRoot 'package.json'
Check 'cordis.patch.yml 存在' (Test-Path $patchPath) $patchPath
Check 'package.json 存在' (Test-Path $pkgPath) $pkgPath
if (-not (Test-Path $patchPath) -or -not (Test-Path $pkgPath)) {
  Write-Host '关键文件缺失，后续检查跳过。' -ForegroundColor Red
  exit 1
}

$patch = [IO.File]::ReadAllText($patchPath, [Text.Encoding]::UTF8)
$pkg = [IO.File]::ReadAllText($pkgPath, [Text.Encoding]::UTF8) | ConvertFrom-Json

# ── 2. package.json 的 bundle 声明 ────────────────────────────────────────
Check 'package.json 声明 dsh.bundle.patch' ([bool]$pkg.dsh.bundle.patch)
Check 'package.json name = dsh-ops-preset' ($pkg.name -eq 'dsh-ops-preset') $pkg.name
Check 'package.json 未被误加 exports（技能目录靠子路径解析）' (-not ($pkg.PSObject.Properties.Name -contains 'exports')) 'exports 会挡住 dsh-ops-preset/package.json 的解析'
Check 'package.json 未把旧包名留在任何字段' (-not ([IO.File]::ReadAllText((Join-Path $BundleRoot 'package.json'), [Text.Encoding]::UTF8).Contains(('@dsh-ops' + '/' + 'preset')))) '旧包名会与 dsh-ops-preset 并存成两个 bundle'
$patchText0 = [IO.File]::ReadAllText((Join-Path $BundleRoot 'cordis.patch.yml'), [Text.Encoding]::UTF8)
Check 'patch 用新包名解析技能根（createRequire dsh-ops-preset/package.json）' ($patchText0.Contains("resolve('dsh-ops-preset/package.json')")) '技能根解析不到就会 0 技能'
Check 'patch 里没有旧包名残留' (-not $patchText0.Contains(('@dsh-ops' + '/' + 'preset'))) '旧包名残留会让 customSkillDirs 指向不存在的路径'

# 旧包名在声明/脚本里一律不许留；文档里允许作为「历史名」出现（CHANGELOG 是历史事实，
# HANDOFF/RECOVERY_CONTEXT 要写迁移来源），所以文档按「引用形状」判，不按字面出现判：
#   ❌ resolve('@dsh-ops/preset/...')      —— 代码式解析
#   ❌ node_modules\@dsh-ops\preset 无上下文 —— 当作现行安装路径
#   ✅ 「历史名 `@dsh-ops/preset`」「从 @dsh-ops/preset 改名到」「旧包名 @dsh-ops/preset」
#
# 自引用处理：本脚本与 install-preset.ps1 必须写下旧包名才能做搬迁判定/迁移清理，
# 所以先按「合法写法」把这几行剥掉，再扫真正可疑的出现。剥掉后若仍命中，就是真残留。
$legA = '@dsh-ops' + '/' + 'preset'          # 运行期拼出，避免本行自身被扫到
$declFiles = @('package.json', 'cordis.patch.yml', 'tools\ops-verify.ps1', 'tools\verify.ps1', 'tools\install-preset.ps1', 'tools\check-preset.mjs')
$declHits = @()
foreach ($rel in $declFiles) {
  $full = Join-Path $BundleRoot $rel
  if (-not (Test-Path $full)) { continue }
  $text = [IO.File]::ReadAllText($full, [Text.Encoding]::UTF8)
  # 注释行不算（说明性文字），只查可执行文本
  $text = ($text -split "`r?`n" | Where-Object { $_ -notmatch '^\s*#' }) -join "`n"
  if ($rel -eq 'tools\ops-verify.ps1') {
    # 本脚本第 2 节两条守卫与迁移判定本身必须引用旧包名（搬迁与否只能靠它判），
    # 统一以 $legA（运行期拼接）代替字面量，这里把历史字面量行整体剥掉再扫。
    $text = ($text -split "`r?`n" | Where-Object { $_ -notmatch '\$legacyName|从 ' + [regex]::Escape($legA) + ' 改名到' }) -join "`n"
  }
  if ($rel -eq 'tools\install-preset.ps1') {
    $text = ($text -split "`r?`n" | Where-Object { $_ -notmatch '\$legacyName|从 ' + [regex]::Escape($legA) + ' 改名到' }) -join "`n"
  }
  if ($text.Contains($legA)) { $declHits += $rel }
}
Check '声明与脚本里没有旧作用域包名（@dsh-ops/）' ($declHits.Count -eq 0) ('命中：' + ($declHits -join ', '))

$docFiles = @('README.md', 'CHANGELOG.md', 'docs\HANDOFF.md', 'docs\RECOVERY_CONTEXT.md', 'docs\design-notes.md', 'AGENTS.md')
$docBad = @()
foreach ($rel in $docFiles) {
  $full = Join-Path $BundleRoot $rel
  if (-not (Test-Path $full)) { continue }
  $text = [IO.File]::ReadAllText($full, [Text.Encoding]::UTF8)
  # 唯一硬违规：把它当「现行包名」去解析子路径
  if ($text -match "resolve\('@dsh-ops/") { $docBad += "$rel:resolve" }
  $pattern = [regex]::Escape($legA) + '(?!/)'
  # 历史线条目里出现旧名属历史事实（本文件只追加、不改写），所以 CHANGELOG 只查 resolve 形状
  if ($rel -eq 'CHANGELOG.md') { continue }
  foreach ($m in [regex]::Matches($text, '.{0,30}' + $pattern + '.{0,30}')) {
    $seg = $m.Value
    if ($seg -notmatch '历史名|旧包名|旧作用域|改名|改成|迁|以前|前身|历史事实|legacy|等价|移除|删除|不再') { $docBad += ("{0}:{1}" -f $rel, $seg.Trim()) }
  }
}
Check '文档里的旧包名只以「历史名/迁移来源」形式出现' (($docBad | Where-Object { $_ }).Count -eq 0) ((($docBad | Where-Object { $_ }) | Select-Object -Unique) -join '; ')

$installText0 = [IO.File]::ReadAllText((Join-Path $BundleRoot 'tools\install-preset.ps1'), [Text.Encoding]::UTF8)
Check 'install-preset 的 bundle 名为 dsh-ops-preset' ($installText0.Contains("`$bundleName = 'dsh-ops-preset'")) '装错名字会导致 profile 里出现两个 bundle'
Check 'install-preset 带旧包名迁移逻辑（清理 dependencies/bundles/旧副本）' ($installText0.Contains('legacyName') -and $installText0.Contains('迁移：删除旧副本')) '不清理会让新旧副本同时被发现'
Check 'install-preset 校验源 bundle 的 name 与约定包名一致' ($installText0.Contains('$srcPkg.name -ne $packageName')) '名字不符会让技能根解析失败'
Check 'install-preset 识别 dump-config 的 Electron 独占假阴性' (($installText0.Contains('rejectElectronProfile')) -and ($installText0.Contains('managed exclusively by the Electron'))) '不识别就会把 desktop profile 的正常安装判成失败'
Check 'package.json type = module' ($pkg.type -eq 'module') $pkg.type

# ── 3. patch 的结构性声明 ─────────────────────────────────────────────────
$patchNeedles = @(
  'id: preset-ops',
  "name: '@deepseek-ai/dsh-agent-preset'",
  'id: ops',
  'name: 运维模式',
  'applyPatch: false',
  'customSkillDirs',
  "includeDefaultRoots: false",
  '闸门优先级',
  'OPS-GATE-PRIORITY',
  'L0 白名单',
  '伪只读',
  '拦截回执'
)
foreach ($n in $patchNeedles) {
  Check ("patch 含「{0}」" -f $n) ($patch.Contains($n))
}
Check 'patch 的 persona.suffix 已启用（闸门段落在全篇最后生效）' ($patch -match '(?m)^\s+suffix:\s*\|\s*$')
Check 'patch 的 suffix 含通配符禁令' ($patch -match '禁止通配符')
Check 'patch 的 suffix 含双人确认红线' ($patch -match '双人确认')
Check 'patch 的 suffix 含 L4 授权用语' ($patch -match '确认执行 L4')
Check 'patch 含 tool-schedule 行' ($patch -match "(?m)^\s+- id: tool-schedule\s*$")
Check 'patch 的 tool-schedule 行未臆造 config（该插件无 static Config）' (-not ($patch -match "(?m)- id: tool-schedule\r?\n\s+name: '@deepseek-ai/dsh-tool-schedule'\r?\n\s+config:"))
Check 'patch 注释已写清调度边界（无可配静态字段）' ($patch -match '没有 static Config')
$skillRootEntries = [regex]::Matches($patch, "(?m)^\s+- !!js .*'OPSskill',\s*'(common|win|linux)'\)\s*$")
Check 'patch 的 customSkillDirs 挂载 3 个平台技能根（common/win/linux）' ($skillRootEntries.Count -eq 3) ("实际 {0} 处" -f $skillRootEntries.Count)
foreach ($plat in 'common','win','linux') {
  $hit = @($skillRootEntries | Where-Object { $_.Value -match ("'OPSskill',\s*'" + $plat + "'") }).Count
  Check ("patch 的 customSkillDirs 含 OPSskill/{0}" -f $plat) ($hit -ge 1) ("实际 {0} 处" -f $hit)
}
Check 'patch 的 customSkillDirs 不再挂载 skills 目录（已并入 OPSskill）' (-not ($patch -match "(?m)^\s+- !!js .*'skills'\)\s*$"))
Check 'patch 注释声明三个技能根/按需加载' ($patch -match '三个技能根' -and $patch -match '按需加载')
Check 'patch 注释写清单层扫描限制（不递归）' ($patch -match '只扫' -and $patch -match '不递归')
Check 'patch 注释说明 customSkillDirs 需绝对路径' ($patch -match 'customSkillDirs 是 string\[\]')
Check 'patch 挂载预设私有 skills 注册表（@deepseek-ai/dsh-skill）' ($patch -match "(?m)^\s+- id: skill-registry\s*\r?\n\s+name: '@deepseek-ai/dsh-skill'\s*$")
$isolateCount = ([regex]::Matches($patch, "(?m)^\s+skills: ops\s*$")).Count
Check 'skill-registry / skill-filesystem / tool-skill 共用 isolate 标签 ops（不泄漏进根 realm）' ($isolateCount -eq 3) ("实际 {0} 处" -f $isolateCount)
Check 'patch 注释写清 isolate 的作用（服务泄漏会让 mount 失败）' ($patch -match '服务泄漏|泄漏')
Check 'patch 注释写清 includeDefaultRoots: false 的代价' ($patch -match '看不到')

$pkgFiles = @()
if ($pkg.PSObject.Properties.Name -contains 'files') { $pkgFiles = @($pkg.files) }
Check 'package.json files 含 OPSskill（打包/安装会带走该目录）' ($pkgFiles -contains 'OPSskill') ($pkgFiles -join ',')
Check 'package.json files 不含 skills（技能已并入 OPSskill）' (-not ($pkgFiles -contains 'skills')) ($pkgFiles -join ',')
Check 'package.json files 含 tools' ($pkgFiles -contains 'tools')
Check 'package.json files 含 CHANGELOG.md（副本侧一致性断言需要它）' ($pkgFiles -contains 'CHANGELOG.md') '否则安装副本缺 CHANGELOG，版本一致性校验无从比对'
Check 'package.json 未添加 exports 字段' (-not ($pkg.PSObject.Properties.Name -contains 'exports'))

# 版本规则（自 0.1.1-alpha.1 起统一）：迭代期只递增 alpha.<N>，转正版去掉后缀。
# 不再接受 rc / beta 通道，也不接受 alpha1 这种无点号写法。
$verPattern = '^\d+\.\d+\.\d+(?:-alpha\.[1-9]\d*)?$'
Check 'version 符合版本规则 <X.Y.Z> 或 <X.Y.Z>-alpha.<N>' ($pkg.version -match $verPattern) ("实际 {0}" -f $pkg.version)
$chgPath = Join-Path $BundleRoot 'CHANGELOG.md'
$chgTop = ''
if (Test-Path $chgPath) {
  $chgText = [IO.File]::ReadAllText($chgPath, [Text.Encoding]::UTF8)
  $chgTop = ([regex]::Match($chgText, '(?m)^## (\S+) — ')).Groups[1].Value
}
$badVer = @('0.1.1-alpha1', '0.1.1-alpha.', '0.1.1-alpha.0', '0.1.1-alpha.01',
            '0.1.1-rc.1', '0.1.1-beta.1', '0.1.1-alpha.1.2', '0.1.1-alpha.1x', 'v0.1.1')
$badOk = $true
foreach ($v in $badVer) { if ($v -match $verPattern) { $badOk = $false } }
Check '正则拒绝无点号/rc/beta/前导零/多余段/v 前缀的写法' $badOk ($badVer -join ' ')
$goodVer = @('0.1.1-alpha.1', '0.1.1-alpha.12', '0.1.1')
Check '正则接受 0.1.1-alpha.1 / 0.1.1-alpha.12 / 0.1.1（转正形态）' ((($goodVer) | ForEach-Object { $_ -match $verPattern }) -notcontains $false)
Check 'CHANGELOG 顶部条目版本与 package.json 一致' ($chgTop -eq $pkg.version) ("CHANGELOG {0} / package {1}" -f $chgTop, $pkg.version)
# 规则文本必须写在文档里，否则下一个人会凭记忆发明新写法。
$readmeRulePath = Join-Path $BundleRoot 'README.md'
$readmeRuleText = ''
if (Test-Path $readmeRulePath) { $readmeRuleText = [IO.File]::ReadAllText($readmeRulePath, [Text.Encoding]::UTF8) }
Check 'README 声明版本规则（alpha.<N> 迭代、转正去后缀）' `
  ($readmeRuleText.Contains('alpha.<N>') -and $readmeRuleText.Contains('转正')) `
  'README 里没有规则文本 = 规则只存在于我脑子里'
Check 'README 声明不再使用 rc 通道' ($readmeRuleText -match '不再使用 `rc`') 'rc/beta 通道停用要写清楚，历史条目才不会被误读'

# ── 4. 人设的判定口径（这些句子丢了，模式就退化成聊天） ──────────────────
$personaNeedles = @(
  { param($t) $t -match '分级用固定口径' },
  { param($t) $t -match '阻断|高|中|低|观察' },
  { param($t) $t -match '相关不等于因果' },
  { param($t) $t -match '盲区单独成节' },
  { param($t) $t -match 'L[1-4]' },
  { param($t) $t -match '回滚' },
  { param($t) $t -match '三道闸门' },
  { param($t) $t -match '核对校验' },
  { param($t) $t -match '危险操作确认' },
  { param($t) $t -match '人工最后授权' },
  { param($t) $t -match '确认执行' },
  { param($t) $t -match 'L0 白名单' },
  { param($t) $t -match '伪只读' },
  { param($t) $t -match '通配符' },
  { param($t) $t -match '双人确认' },
  { param($t) $t -match '拦截回执' },
  { param($t) $t -match 'OPSskill' },
  { param($t) $t -match '按需加载' },
  { param($t) $t -match '挂三个技能根' }
)
$personaLabels = @(
  '人设：分级用固定口径',
  '人设：五档级别存在',
  '人设：相关不等于因果',
  '人设：盲区单独成节',
  '人设：写入动作定级 L1–L4',
  '人设：要求给回滚',
  '人设：声明三道闸门',
  '人设：第一道闸门 = 核对校验',
  '人设：第二道闸门 = 危险操作确认',
  '人设：第三道闸门 = 人工最后授权',
  '人设：授权用语「确认执行」',
  '人设：L0 免授权白名单',
  '人设：点名伪只读陷阱',
  '人设：禁止通配符写操作',
  '人设：L4 双人确认',
  '人设：命中红线出拦截回执',
  '人设：声明 OPSskill 技能根',
  '人设：技能按需加载',
  '人设：声明三个平台技能根'
)
for ($i = 0; $i -lt $personaNeedles.Count; $i++) {
  Check $personaLabels[$i] ([bool](& $personaNeedles[$i] $patch))
}

$hasEmu = $patch.Contains('`ops-emulator-vmm-bsod` 只在') -and $patch.Contains('阶段 0 是纯 L0 可直接跑')
Check '人设技能加载段列出 ops-emulator-vmm-bsod 及其加载时机' $hasEmu '技能存在但模型不知道何时加载等于没有'

# ── 4b. 技能菜单展示规范（平台路由 + <功能简称>.skill + slug 锚点） ──
# 展示层只活在 persona 里：宿主 skills Remote 只回 name/description
# （dsh-api-session-controller/src/skill-catalog.ts:80-86），UI locale
# （dsh-client-locale 的 locale.preference）不进模型上下文，所以这些规范
# 必须由人设显式规定，且不能靠改名或读 locale 实现。
$menuNeedles = @(
  @{ Label = '人设：菜单第一列标题恒为 Skill'; Test = { param($t) $t -match '第一列标题恒为 `Skill`' } },
  @{ Label = '人设：展示名列采用 <功能简称>.skill'; Test = { param($t) $t -match '第二列内容 = `<功能简称>\.skill`' } },
  @{ Label = '人设：展示名写法约束（无空格/括号/编号）'; Test = { param($t) $t -match '中间不加空格、不加括号、不加编号' } },
  @{ Label = '人设：用途列末尾标注真实 slug'; Test = { param($t) $t -match '用途列末尾用括号标注真实 slug 锚点' } },
  @{ Label = '人设：slug 不得当展示名'; Test = { param($t) $t -match '不许拿它当展示名' } },
  @{ Label = '人设：语言判定四步顺序'; Test = { param($t) ($t -match '按顺序判定，取第一个可用项') -and ($t -match '沿用本会话里用户最近一次主动说出的自然语言') } },
  @{ Label = '人设：判不出语言时回落简体中文'; Test = { param($t) $t -match '仍无 → 简体中文' } },
  @{ Label = '人设：Skill 与 .skill 是格式锚点不翻译'; Test = { param($t) $t -match '是格式锚点，任何语言下都不翻译' } },
  @{ Label = '人设：不拿宿主 UI locale 当语言依据'; Test = { param($t) $t -match 'locale\.preference' } },
  @{ Label = '人设：quick triage 双语触发词'; Test = { param($t) ($t -match 'QuickTriage\.skill') -and ($t -match 'quick triage') } },
  @{ Label = '人设：英文下加载边界不放松'; Test = { param($t) $t -match '不因换成英文就放松' } },
  @{ Label = '人设：slug+后缀混写按 slug 命中'; Test = { param($t) $t -match 'slug 加后缀的混写时，按 slug 命中' } },
  @{ Label = '人设：OS 自动路由（Windows 出 common+win）'; Test = { param($t) ($t -match 'Windows → 菜单只出 `common \+ win`') -and ($t -match '`common \+ win`（11 份）') } },
  @{ Label = '人设：OS 自动路由（Linux 出 common+linux）'; Test = { param($t) ($t -match 'Linux → 只出 `common \+ linux`') -and ($t -match '`common \+ linux`（5 份）') } },
  @{ Label = '人设：OS 判定依据含 tool-bash / tool-pwsh'; Test = { param($t) ($t -match '`tool-bash` 可用而 `tool-pwsh` 被禁用') -and ($t -match '`tool-pwsh` 可用而 `tool-bash` 被禁用') } },
  @{ Label = '人设：判不出 OS 时先问一句，不许猜'; Test = { param($t) $t -match '当前是 Windows 还是 Linux' -and $t -match '不许猜' } },
  @{ Label = '人设：手动呼出 linuxskill'; Test = { param($t) ($t -match '`linuxskill` / `呼出 linuxskill`') -and ($t -match '当前为 Linux 技能视图') } },
  @{ Label = '人设：手动呼出 winskill'; Test = { param($t) ($t -match '`winskill` / `呼出 winskill`') -and ($t -match '当前为 Windows 技能视图') } },
  @{ Label = '人设：手动呼出 allskill / 全部技能'; Test = { param($t) ($t -match '`allskill` / `全部技能`') -and ($t -match '输出全部 13 份') } },
  @{ Label = '人设：跨平台视图中同功能带平台标记'; Test = { param($t) ($t -match '`快速巡检-Windows\.skill`') -and ($t -match '`快速巡检-Linux\.skill`') } },
  @{ Label = '人设：手动视图只对当前会话有效'; Test = { param($t) $t -match '视图只对当前会话有效' } },
  @{ Label = '人设：系统盘清理技能进菜单（中英名 + 锚点）'; Test = { param($t) ($t -match '系统盘清理\.skill') -and ($t -match 'SysDiskClean\.skill') -and ($t -match 'ops-win-sysdisk-clean') } },
  @{ Label = '人设：普惠两技能进菜单（中英名 + 锚点）'; Test = { param($t) ($t -match '网络急救\.skill') -and ($t -match 'NetRescue\.skill') -and ($t -match '卡顿揪凶\.skill') -and ($t -match 'PerfTriage\.skill') } },
  @{ Label = '人设：普惠两技能的加载边界与结论先行口径'; Test = { param($t) ($t -match 'ops-win-net-rescue') -and ($t -match 'ops-win-perf-triage') -and ($t -match '结论先行') } },
  @{ Label = '人设：第二批普惠技能进菜单（中英名 + 锚点）'; Test = { param($t) ($t -match '流氓清道夫\.skill') -and ($t -match 'AdwareAudit\.skill') -and ($t -match 'ops-win-adware-audit') -and ($t -match '新机验机\.skill') -and ($t -match 'NewPcCheck\.skill') -and ($t -match 'ops-win-newpc-check') } },
  @{ Label = '人设：防误杀三档与 BitLocker 密钥提醒口径'; Test = { param($t) ($t -match '不给定罪') -and ($t -match '恢复密钥') -and ($t -match '四个普惠技能') } },
  @{ Label = '人设：全盘清理技能进菜单（中英名 + 锚点）'; Test = { param($t) ($t -match '全盘清理\.skill') -and ($t -match 'FullDiskClean\.skill') -and ($t -match 'ops-win-fulldisk-clean') } },
  @{ Label = '人设：全盘清理的主从定位与逐盘授权'; Test = { param($t) ($t -match '的附属技能') -and ($t -match 'C 盘的授权不覆盖 D 盘') } },
  @{ Label = '人设：系统盘清理的加载边界（S0–S3 + 三道闸门）'; Test = { param($t) ($t -match '只在用户说「C 盘满了') -and ($t -match 'S0–S3') } },
  @{ Label = '人设：另一平台技能不进菜单也不主动加载'; Test = { param($t) $t -match '不进菜单、也不主动加载' } }
)
foreach ($m in $menuNeedles) {
  Check $m.Label ([bool](& $m.Test $patch))
}

# 展示名↔slug 一一对应：中文名、英文名、括号锚点三处必须同时存在，缺一处就会
# 退化成裸 slug 展示或者点错技能。
$menuMap = @(
  @{ Slug = 'ops-win-host-triage';     Zh = 'Windows排障.skill'; En = 'WinTriage.skill' },
  @{ Slug = 'ops-win-quick-triage';    Zh = 'Win快检.skill';     En = 'WinQuickTriage.skill' },
  @{ Slug = 'ops-emulator-vmm-bsod';   Zh = '蓝屏定因.skill';     En = 'BsodTrace.skill' },
  @{ Slug = 'ops-linux-host-triage';   Zh = 'Linux排障.skill';   En = 'LinuxTriage.skill' },
  @{ Slug = 'ops-linux-quick-triage';  Zh = 'Linux快检.skill';   En = 'LinuxQuickTriage.skill' },
  @{ Slug = 'ops-win-sysdisk-clean';   Zh = '系统盘清理.skill';   En = 'SysDiskClean.skill' },
  @{ Slug = 'ops-win-fulldisk-clean';  Zh = '全盘清理.skill';     En = 'FullDiskClean.skill' },
  @{ Slug = 'ops-win-net-rescue';      Zh = '网络急救.skill';     En = 'NetRescue.skill' },
  @{ Slug = 'ops-win-perf-triage';     Zh = '卡顿揪凶.skill';     En = 'PerfTriage.skill' },
  @{ Slug = 'ops-win-adware-audit';    Zh = '流氓清道夫.skill';   En = 'AdwareAudit.skill' },
  @{ Slug = 'ops-win-newpc-check';     Zh = '新机验机.skill';     En = 'NewPcCheck.skill' },
  @{ Slug = 'ops-change-safety';       Zh = '变更护栏.skill';     En = 'ChangeGuard.skill' },
  @{ Slug = 'ops-incident-report';     Zh = '事件报告.skill';     En = 'IncidentReport.skill' }
)
foreach ($m in $menuMap) {
  $anchor = '（`' + $m.Slug + '`）'
  Check ('人设：展示名与 slug 锚点一一对应（' + $m.Slug + '）') `
    ($patch.Contains($m.Zh) -and $patch.Contains($m.En) -and $patch.Contains($anchor)) `
    '中文名、英文名、括号锚点缺任何一处都会让菜单路由有歧义'
}

# ── 5. 十三份技能的完整性（common 2 / win 9 / linux 2） ──────────────────
$skillSpec = @(
  @{ Name = 'ops-change-safety'; Dir = 'common'; MinBytes = 9000; Needles = @(
      '先定级', '回滚模板集', '批量变更', 'pnputil', 'nft list ruleset', 'systemctl revert',
      'apt-get install --reinstall', 'dnf history undo', 'L4', 'Get-NetFirewallRule',
      '三道闸门', '核对校验', '危险操作确认', '人工最后授权', 'OPS-GATE',
      '危险命令显式白名单', 'L0 免授权只读白名单', '高危拦截红线',
      '伪只读', '通配符', '拦截回执', '双人确认') }
  @{ Name = 'ops-incident-report'; Dir = 'common'; MinBytes = 5000; Needles = @(
      '严重度与结论口径', '假设表', '证据索引与复核清单', '待提权取证', '交付格式',
      '授权依据', '拦截记录', '暴露面变化',
      '归档（.docx / .pdf）', '源文件必须保留', 'reports/archive/', 'archive-host-info.ps1') }
  @{ Name = 'ops-win-host-triage'; Dir = 'win'; MinBytes = 12000; Needles = @(
      'Windows 主机 14 维', 'D14', '判定阈值与分级', '盲区与假设', '证据落盘', '崩溃与蓝屏证据',
      '对外暴露面', '!analyze', 'windbg', 'Minidump', 'L0 只读', '免授权', '沙箱不兜底', '伪只读',
      '每日只读取证定时任务', 'host_info-<TAG>-<YYYY-MM-DD>.md',
      'schedule_create', 'FREQ=DAILY', 'static Config', 'schedule_edit',
      '归档（.docx / .pdf，源文件必留）', 'reports/archive/',
      'archive-host-info.ps1', 'md2docx.py', 'SHA256') }
  @{ Name = 'ops-win-quick-triage'; Dir = 'win'; MinBytes = 6000; Needles = @(
      '5 组探针', 'host_info-WIN-QUICK', '41', '1001', '6008', '161', 'Minidump',
      '0.0.0.0', '3389', '445', '分级', 'Elevated', '按需加载', '不主动', 'L0',
      'archive-host-info.ps1', '伪只读') }
  @{ Name = 'ops-emulator-vmm-bsod'; Dir = 'win'; MinBytes = 10000; Needles = @(
      '模拟器 VMM 驱动引发蓝屏的定因流程', 'DUMP_HEADER64', 'FAILURE_BUCKET_ID',
      'VMM hook 点对照表', '单变量降维阶梯', 'NumBadPages', 'WRONG_SYMBOLS',
      'cache*', 'sc.exe config', 'reg export',
      'ops-incident-report', 'ops-change-safety') }
  @{ Name = 'ops-win-sysdisk-clean'; Dir = 'win'; MinBytes = 15000; Needles = @(
      '单系统盘', '只授权扫描（L0）', '扫描盲区', '重解析点', '伪只读', '深度', '超时',
      'S0', 'S1', 'S2', 'S3', 'WinSxS', 'System32', 'SysWOW64', 'WindowsApps', 'DriverStore',
      '卷影', '系统区锁死', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      'analyzecomponentstore', 'disk_scan-<TAG>-<YYYY-MM-DD>.md', '占用', '跳过',
      '按需加载', '不主动', 'diskpart clean') }
  @{ Name = 'ops-win-fulldisk-clean'; Dir = 'win'; MinBytes = 18000; Needles = @(
      '全盘', 'DriveType=3', '扫描盲区', '重解析点', '伪只读', 'MAX_DEPTH', 'TOPN',
      'VOL_TIMEOUT_SEC', 'TOTAL_TIMEOUT_SEC', '覆盖状态',
      'S0', 'S1', 'S2', 'S3', 'WinSxS', 'System32', 'SysWOW64', 'WindowsApps', 'System Volume Information',
      '系统区锁死', '三道闸门', '核对校验', '危险操作确认', '人工最后授权', '逐盘', '不覆盖',
      '仓库', '镜像', '媒体', '数据库', '归档', '备份', '云同步', '保护',
      'fulldisk_scan-<TAG>-<YYYY-MM-DD>.md', 'md2docx', 'archive-host-info',
      '占用', '跳过', '按需加载', '不主动', '附属技能', '系统盘清理.skill', 'diskpart clean') }
  @{ Name = 'ops-win-net-rescue'; Dir = 'win'; MinBytes = 11000; Needles = @(
      'L0', '结论卡', 'A. 本地没连上', 'B. 网通了', 'C. 代理/加速器残留', 'D. 目标侧',
      '网关', '223.5.5.5', 'Resolve-DnsName', 'Test-NetConnection', 'curl', '--max-time',
      'ProxyEnable', 'ProxyServer', 'netsh winhttp show proxy', 'AutoConfigURL',
      'hosts', 'drivers\etc\hosts', '127.0.0.1', 'Dnscache', 'w32tm',
      'L1', 'L2', 'L3', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '回滚', '盲区', 'net_rescue-<TAG>-<YYYY-MM-DD>.md', '不许用「网络正常」',
      'ping -n 4', '按需加载', '无界', '常见误判') }
  @{ Name = 'ops-win-perf-triage'; Dir = 'win'; MinBytes = 12500; Needles = @(
      'L0', '结论卡', 'MaxSamples', 'SampleInterval', 'Get-Counter', 'CPU 秒数', 'Top',
      'svchost.exe', 'MsMpEng.exe', 'SearchIndexer.exe', 'explorer.exe', 'ACE-Guard',
      'ArmouryCrate', '能不能结束', '人话翻译',
      'Win32_StartupCommand', 'Get-ScheduledTask', 'Logon', 'Automatic',
      '系统核心', '驱动/硬件工具', '第三方自启', 'BootMs',
      'powercfg', 'MSAcpi_ThermalZoneTemperature', '盲区',
      'L1', 'L2', 'L3', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '回滚', 'perf_triage-<TAG>-<YYYY-MM-DD>.md', '未保存', '按需加载', '常见误判') }
  @{ Name = 'ops-win-adware-audit'; Dir = 'win'; MinBytes = 16000; Needles = @(
      '弹窗广告', 'L0 只读侦察', '时间窗', '上限', 'Win32_StartupCommand', 'Get-ScheduledTask',
      'Get-AuthenticodeSignature', 'NotSigned', 'HashMismatch', 'WScript.Shell', '随机名',
      '线索 ≠ 定罪', '需人工确认', 'L1', 'L2', 'L3', 'L4',
      '三道闸门', '核对校验', '危险操作确认', '人工最后授权', '回滚', '盲区',
      'adware_audit-<TAG>-<YYYY-MM-DD>.md', '误判', '按需加载', '无界', '一键清理') }
  @{ Name = 'ops-win-newpc-check'; Dir = 'win'; MinBytes = 14000; Needles = @(
      '新机', 'L0 只读', '三态', 'AdapterRAM', 'LicenseStatus',
      'Get-StorageReliabilityCounter', 'PowerOnHours', 'batteryreport', 'FULL CHARGE CAPACITY', 'CycleCount',
      'BitLocker', '恢复密钥', '48 位', 'Confirm-SecureBootUEFI', 'Get-MpComputerStatus',
      'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '盲区', '人工待确认', 'newpc_check-<TAG>-<YYYY-MM-DD>.md', '误判', '按需加载') }
  @{ Name = 'ops-linux-host-triage'; Dir = 'linux'; MinBytes = 12000; Needles = @(
      'Linux 主机 14 维', 'D14', 'systemctl --failed', 'ss -lntup', 'journalctl', 'nft list ruleset',
      'df -i', 'oom-kill', '/var/crash', 'lsmod', '判定阈值与分级', '盲区与假设',
      'L0 只读', '免授权', '无界遍历', 'find /', '伪只读',
      'host_info-<TAG>-<YYYY-MM-DD>.md', 'schedule_create', 'FREQ=DAILY') }
  @{ Name = 'ops-linux-quick-triage'; Dir = 'linux'; MinBytes = 6000; Needles = @(
      '5 组探针', 'host_info-LINUX-QUICK', 'dmesg', 'oom-kill', '/var/crash',
      'journalctl -p err', 'systemctl --failed', 'ss -tulnp', 'nft list ruleset',
      '分级', '按需加载', '不主动', 'L0', '伪只读', 'find /') }
)

$skillsRoot = Join-Path $BundleRoot 'OPSskill'
$platExpect = @{ common = 2; win = 9; linux = 2 }
foreach ($plat in 'common','win','linux') {
  $platDir = Join-Path $skillsRoot $plat
  Check ("OPSskill/{0} 存在" -f $plat) (Test-Path $platDir) $platDir
  if (Test-Path $platDir) {
    $n = @(Get-ChildItem $platDir -Directory -ErrorAction SilentlyContinue).Count
    Check ("OPSskill/{0} 下的技能目录数为 {1}" -f $plat, $platExpect[$plat]) ($n -eq $platExpect[$plat]) ("实际 {0}" -f $n)
  }
}
$strayDirs = @(Get-ChildItem $skillsRoot -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin 'common','win','linux' })
Check 'OPSskill 根下没有遗留的扁平技能目录（只保留 common/win/linux）' ($strayDirs.Count -eq 0) (($strayDirs | ForEach-Object Name) -join ',')
Check ("技能总数 = 13（当前 {0}）" -f (@($skillSpec).Count)) (@($skillSpec).Count -eq 13)

foreach ($s in $skillSpec) {
  $name = $s.Name
  $md = Join-Path (Join-Path (Join-Path $skillsRoot $s.Dir) $name) 'SKILL.md'
  if (-not (Test-Path $md)) {
    Check ("技能 {0}/{1} 存在" -f $s.Dir, $name) $false $md
    continue
  }
  $text = [IO.File]::ReadAllText($md, [Text.Encoding]::UTF8)
  $len = (Get-Item $md).Length
  Check ("技能 {0}/{1} 存在（{2} B）" -f $s.Dir, $name, $len) $true
  Check ("技能 {0} 字数 ≥ {1}" -f $name, $s.MinBytes) ($len -ge $s.MinBytes) ("实际 {0} B" -f $len)

  $fmOk = $text.StartsWith('---') -and $text -match '(?m)^name:\s*\S+' -and $text -match '(?m)^description:\s*\S+'
  Check ("技能 {0} frontmatter 完整" -f $name) $fmOk '需要 --- 开头 + name + description'
  Check ("技能 {0} frontmatter name 与目录名一致" -f $name) ($text -match ("(?m)^name:\s*{0}\s*$" -f [regex]::Escape($name)))

  foreach ($n in $s.Needles) {
    Check ("技能 {0} 含「{1}」" -f $name, $n) ($text.Contains($n))
  }
}
# ── 6. 归档工具（md -> docx / pdf，源文件必留） ───────────────────────────
$archivePs1 = Join-Path $BundleRoot 'tools\archive-host-info.ps1'
$md2docxPy = Join-Path $BundleRoot 'tools\md2docx.py'
Check 'tools\archive-host-info.ps1 存在' (Test-Path $archivePs1) $archivePs1
Check 'tools\md2docx.py 存在' (Test-Path $md2docxPy) $md2docxPy

if (Test-Path $archivePs1) {
  $archiveText = [IO.File]::ReadAllText($archivePs1, [Text.Encoding]::UTF8)
  $archiveBytes = [IO.File]::ReadAllBytes($archivePs1)
  $hasBom = ($archiveBytes.Length -ge 3 -and $archiveBytes[0] -eq 239 -and $archiveBytes[1] -eq 187 -and $archiveBytes[2] -eq 191)
  Check 'archive-host-info.ps1 为 UTF-8 with BOM' $hasBom 'PowerShell 5.1 读中文必须带 BOM'
  Check 'archive 脚本只读源文件（含 SHA256 前后核对）' ($archiveText.Contains('SHA256'))
  Check 'archive 脚本明确「源文件保留」' ($archiveText.Contains('源文件一律保留'))
  Check 'archive 脚本不支持删除源文件（无 Delete 开关）' (-not ($archiveText -match '-Delete\b'))
  Check 'archive 脚本用 Word COM 导出 PDF' ($archiveText.Contains('ExportAsFixedFormat'))
  Check 'archive 脚本默认归档目录为 archive\' ($archiveText.Contains('''archive'''))
  Check 'archive 脚本含 Word COM 超时参数（-WordTimeoutSec）' ($archiveText -match 'WordTimeoutSec')
  Check 'archive 脚本等待子进程并带超时（WaitForExit）' ($archiveText.Contains('WaitForExit'))
  Check 'archive 脚本超时后强杀进程（Kill）' ($archiveText.Contains('Kill()'))
  Check 'archive 脚本只杀本次新建的 WINWORD' ($archiveText.Contains('WINWORD'))
  Check 'archive 脚本支持无头浏览器降级（PdfEngine）' ($archiveText -match 'PdfEngine')
  Check 'archive 脚本用 --headless 打印 PDF' ($archiveText -match '--headless' -and $archiveText.Contains('--print-to-pdf'))
  Check 'archive 脚本探测 chrome / msedge' ($archiveText.Contains('chrome') -and $archiveText.Contains('msedge'))
  Check 'archive 脚本输出渲染引擎与版式差异说明' ($archiveText.Contains('文字同源'))
  Check 'archive 脚本清理临时目录（Clear-ArchiveTemp）' ($archiveText.Contains('Clear-ArchiveTemp'))
  $removeLines = @([regex]::Matches($archiveText, '(?m)^.*Remove-Item.*$') | ForEach-Object { $_.Value })
  $tempOnly = ($removeLines.Count -gt 0) -and (@($removeLines | Where-Object { $_ -notmatch '\$script:TempRoot' }).Count -eq 0)
  Check 'archive 脚本的删除动作只作用于自建 TempRoot' $tempOnly (($removeLines | Select-Object -First 3) -join ' | ')
}

if (Test-Path $md2docxPy) {
  $pyText = [IO.File]::ReadAllText($md2docxPy, [Text.Encoding]::UTF8)
  Check 'md2docx.py 使用 python-docx' ($pyText.Contains('from docx import Document'))
  Check 'md2docx.py 拒绝覆盖源文件' ($pyText.Contains('refusing to overwrite the source markdown'))
  Check 'md2docx.py 支持 --html 中间产物（无头浏览器链路）' ($pyText.Contains('--html') -and $pyText.Contains('render_html'))
  Check 'md2docx.py 的 HTML 保留等宽代码块与表格边框' ($pyText.Contains('white-space: pre-wrap') -and $pyText.Contains('border-collapse'))
}

# ── 6.5 OPSskill 根结构（三个平台子目录，无遗留扁平目录） ──────────────────
$opsSkillRoot = Join-Path $BundleRoot 'OPSskill'
Check 'OPSskill 目录存在' (Test-Path $opsSkillRoot) $opsSkillRoot
Check '旧的 skills 目录已移除（技能只保留一处，避免重复发现）' (-not (Test-Path (Join-Path $BundleRoot 'skills')))
foreach ($legacy in 'ops-host-triage','ops-quick-triage') {
  Check ("旧的扁平技能目录 OPSskill/{0} 已移除" -f $legacy) (-not (Test-Path (Join-Path $opsSkillRoot $legacy)))
}
Check '每个平台根下都有 SKILL.md（无一漏写）' (@(Get-ChildItem $opsSkillRoot -Recurse -Filter 'SKILL.md' -File -ErrorAction SilentlyContinue).Count -eq 13)
# ── 7. 与破甲（dsh-purge）共存的文档口径 ─────────────────────────────────
$readmePath = Join-Path $BundleRoot 'README.md'
Check 'README.md 存在' (Test-Path $readmePath) $readmePath
if (Test-Path $readmePath) {
  $readme = [IO.File]::ReadAllText($readmePath, [Text.Encoding]::UTF8)
  Check 'README 含 dsh-purge 共存说明' ($readme.Contains('dsh-purge'))
  Check 'README 含 excludePresets 配置片段' ($readme.Contains('excludePresets'))
}

# ── 7. 汇总 ───────────────────────────────────────────────────────────────
Write-Host ''
if ($script:fail -eq 0) {
  Write-Host ("== 全部通过：{0} 项检查" -f $script:total) -ForegroundColor Green
  exit 0
} else {
  Write-Host ("== 失败 {0} / {1} 项" -f $script:fail, $script:total) -ForegroundColor Red
  exit 1
}

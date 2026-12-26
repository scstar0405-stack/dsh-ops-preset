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
# README 的当前版本同样要与 package.json 一致；保持动态读取，不写死单一版本。
$readmeVersion = ''
$readmeVersionMatch = [regex]::Match($readmeRuleText, '(?m)^当前版本：\*\*`([^`]+)`\*\*')
if ($readmeVersionMatch.Success) { $readmeVersion = $readmeVersionMatch.Groups[1].Value }
Check 'README 当前版本与 package.json 一致' ($readmeVersion -eq $pkg.version) ("README {0} / package {1}" -f $readmeVersion, $pkg.version)

# engines.dsh 必须与实测范围一致；下限保留 0.2.2-rc.5，上限锁在 0.3.0-rc.5。
$expectedEngines = '>=0.2.2-rc.5 <=0.3.0-rc.5'
Check 'package.json engines.dsh 已收紧为实测范围' ($pkg.engines.dsh -eq $expectedEngines) ([string]$pkg.engines.dsh)
Check 'README 当前版本段声明 engines.dsh 实测范围' ($readmeRuleText.Contains($expectedEngines)) $expectedEngines
Check 'README 明确只验证 0.2.2-rc.5 与 0.3.0-rc.5，且 0.3.0 正式版未验证' ($readmeRuleText.Contains('实际已验证版本只包括 DSH `0.2.2-rc.5` 与 DSH `0.3.0-rc.5`；DSH `0.3.0` 正式版尚未验证，当前不宣称兼容')) 'README 必须明确已验证版本，不得提前宣称 0.3.0 正式版兼容'
$legacyOpenEngines = '>=0.2.2-rc.5 ' + '<0.4.0-0'
Check 'README 不再保留旧超宽 engines 范围' (-not $readmeRuleText.Contains($legacyOpenEngines)) 'README 残留旧超宽范围'
$handoffRulePath = Join-Path $BundleRoot 'docs\HANDOFF.md'
$handoffRuleText = ''
if (Test-Path $handoffRulePath) { $handoffRuleText = [IO.File]::ReadAllText($handoffRulePath, [Text.Encoding]::UTF8) }
Check 'HANDOFF 当前版本段声明 engines.dsh 实测范围' ($handoffRuleText.Contains($expectedEngines)) $expectedEngines
Check 'HANDOFF 明确只验证 0.2.2-rc.5 与 0.3.0-rc.5，且 0.3.0 正式版未验证' ($handoffRuleText.Contains('实际已验证版本为 DSH `0.2.2-rc.5` 与 `0.3.0-rc.5`；DSH `0.3.0` 正式版尚未验证，当前不宣称兼容')) 'HANDOFF 必须明确已验证版本，不得提前宣称 0.3.0 正式版兼容'
$recoveryRulePath = Join-Path $BundleRoot 'docs\RECOVERY_CONTEXT.md'
$recoveryRuleText = ''
if (Test-Path $recoveryRulePath) { $recoveryRuleText = [IO.File]::ReadAllText($recoveryRulePath, [Text.Encoding]::UTF8) }
Check 'RECOVERY_CONTEXT 当前声明 engines.dsh 实测范围与未验证 0.3.0 正式版' ($recoveryRuleText.Contains($expectedEngines) -and $recoveryRuleText.Contains('DSH `0.3.0` 正式版尚未验证，当前不宣称兼容')) 'RECOVERY_CONTEXT 版本范围说明不完整'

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
  @{ Label = '人设：OS 自动路由（Windows 出 common+win）'; Test = { param($t) ($t -match 'Windows → 菜单只出 `common \+ win`') -and ($t -match '`common \+ win`（27 份）') } },
  @{ Label = '人设：OS 自动路由（Linux 出 common+linux）'; Test = { param($t) ($t -match 'Linux → 只出 `common \+ linux`') -and ($t -match '`common \+ linux`（17 份）') } },
  @{ Label = '人设：OS 判定依据含 tool-bash / tool-pwsh'; Test = { param($t) ($t -match '`tool-bash` 可用而 `tool-pwsh` 被禁用') -and ($t -match '`tool-pwsh` 可用而 `tool-bash` 被禁用') } },
  @{ Label = '人设：判不出 OS 时先问一句，不许猜'; Test = { param($t) $t -match '当前是 Windows 还是 Linux' -and $t -match '不许猜' } },
  @{ Label = '人设：手动呼出 linuxskill'; Test = { param($t) ($t -match '`linuxskill` / `呼出 linuxskill`') -and ($t -match '当前为 Linux 技能视图') } },
  @{ Label = '人设：手动呼出 winskill'; Test = { param($t) ($t -match '`winskill` / `呼出 winskill`') -and ($t -match '当前为 Windows 技能视图') } },
  @{ Label = '人设：手动呼出 allskill / 全部技能'; Test = { param($t) ($t -match '`allskill` / `全部技能`') -and ($t -match '输出全部 40 份') } },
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
  @{ Label = '人设：进程/服务溯源进菜单（中英名 + 锚点）'; Test = { param($t) ($t -match '进程溯源\.skill') -and ($t -match 'ProcessProvenance\.skill') -and ($t -match 'ops-win-process-provenance') -and ($t -match '服务溯源\.skill') -and ($t -match 'ServiceProvenance\.skill') -and ($t -match 'ops-win-service-provenance') } },
  @{ Label = '人设：进程/服务溯源加载边界与只读护栏'; Test = { param($t) ($t -match 'win-provenance\.ps1') -and ($t -match '进程溯源') -and ($t -match '服务溯源') -and ($t -match 'L1–L5') -and ($t -match 'S1–S5') -and ($t -match 'ops-change-safety') -and ($t -match '不主动结束') } },
  @{ Label = '人设：任务计划程序追源进菜单（中英名 + 锚点）'; Test = { param($t) ($t -match '任务计划程序追源\.skill') -and ($t -match 'TaskProvenance\.skill') -and ($t -match 'ops-win-task-provenance') } },
  @{ Label = '人设：任务计划程序追源加载边界与只读护栏（T1–T5，不禁用/删除/修改）'; Test = { param($t) ($t -match '-Mode Task') -and ($t -match 'T1–T5') -and ($t -match '不禁用、不删除、不修改') -and ($t -match 'ops-change-safety') } },
  @{ Label = '人设：Linux 网络急救的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-linux-net-rescue') -and ($t -match 'Linux网络急救\.skill') -and ($t -match '带外控制台') -and ($t -match '延时回滚定时器') -and ($t -match 'VM 快照') -and ($t -match '8 个状态') } },
  @{ Label = '人设：Linux 服务管理的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-linux-service-manager') -and ($t -match 'Linux服务管理\.skill') -and ($t -match 'LinuxServiceManager\.skill') -and ($t -match '带外控制台') -and ($t -match '延时回滚定时器') -and ($t -match 'VM 快照') -and ($t -match '8 个状态') -and ($t -match '总预算 90 秒') } },
  @{ Label = '人设：Linux 磁盘清理的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-linux-disk-clean') -and ($t -match 'Linux磁盘清理\.skill') -and ($t -match 'LinuxDiskClean\.skill') -and ($t -match '无界遍历') -and ($t -match 'C0–C3/X') -and ($t -match '8 个状态') -and ($t -match '总预算 90 秒') -and ($t -match '顶层探针 ≤60') } },
  @{ Label = '人设：Windows 服务管理的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-service-manager') -and ($t -match 'Windows服务管理\.skill') -and ($t -match 'WindowsServiceManager\.skill') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '关键系统/数据库/网络/存储/依赖链服务') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Windows 更新急救的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-update-rescue') -and ($t -match 'Windows更新急救\.skill') -and ($t -match 'WindowsUpdateRescue\.skill') -and ($t -match 'Windows Server 2022/2025 未覆盖') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Windows 安全审计的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-security-audit') -and ($t -match 'Windows安全审计\.skill') -and ($t -match 'WindowsSecurityAudit\.skill') -and ($t -match 'Windows Server 2022/2025 未覆盖') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Windows 共享与 ACL 的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-share-acl') -and ($t -match 'Windows共享与ACL\.skill') -and ($t -match 'WindowsShareAcl\.skill') -and ($t -match 'Windows 10/11') -and ($t -match 'Windows Server 2022/2025 未覆盖') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Windows 进程管家的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-process-manager') -and ($t -match 'Windows进程管家\.skill') -and ($t -match 'WindowsProcessManager\.skill') -and ($t -match 'Windows 10/11') -and ($t -match 'Windows Server 2022/2025 未覆盖') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Windows 计划任务管家的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-scheduler') -and ($t -match 'Windows计划任务管家\.skill') -and ($t -match 'WindowsScheduler\.skill') -and ($t -match 'Windows 10/11') -and ($t -match 'Windows Server 2022/2025 未覆盖') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Windows 存储管理的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-storage-manager') -and ($t -match 'Windows存储管理\.skill') -and ($t -match 'WindowsStorageManager\.skill') -and ($t -match 'Windows 10/11') -and ($t -match 'Windows Server 2022/2025 未覆盖') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Linux 性能揪凶的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-linux-perf-triage') -and ($t -match 'Linux性能揪凶\.skill') -and ($t -match 'LinuxPerfTriage\.skill') -and ($t -match 'Ubuntu 24\.04\.3 Server') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Linux 进程管家的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-linux-process-manager') -and ($t -match 'Linux进程管家\.skill') -and ($t -match 'LinuxProcessManager\.skill') -and ($t -match 'Ubuntu 24\.04\.3 Server') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Linux 软件包管家的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-linux-package-manager') -and ($t -match 'Linux软件包管家\.skill') -and ($t -match 'LinuxPackageManager\.skill') -and ($t -match 'Ubuntu 24\.04\.3 Server') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Linux 定时任务管家的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-linux-scheduler') -and ($t -match 'Linux定时任务管家\.skill') -and ($t -match 'LinuxScheduler\.skill') -and ($t -match 'Ubuntu 24\.04\.3 Server') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Linux 存储管理的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-linux-storage-manager') -and ($t -match 'Linux存储管理\.skill') -and ($t -match 'LinuxStorageManager\.skill') -and ($t -match 'Ubuntu 24\.04\.3 Server') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Linux 容器排障的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-linux-container-triage') -and ($t -match 'Linux容器排障\.skill') -and ($t -match 'LinuxContainerTriage\.skill') -and ($t -match 'Ubuntu 24\.04\.3 Server') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Windows Server 专项排障的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-server-triage') -and ($t -match 'Windows Server 专项排障\.skill') -and ($t -match 'WindowsServerTriage\.skill') -and ($t -match 'Windows Server 2022/2025') -and ($t -match 'Server Core') -and ($t -match 'Desktop Experience') -and ($t -match 'AD DS') -and ($t -match 'DNS Server') -and ($t -match 'DHCP') -and ($t -match 'Group Policy') -and ($t -match 'IIS') -and ($t -match 'RDS') -and ($t -match '总预算 90 秒') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '延时回滚') -and ($t -match 'VM 快照') } },
  @{ Label = '人设：Windows 备份与恢复的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-backup-recovery') -and ($t -match 'Windows备份与恢复\.skill') -and ($t -match 'WindowsBackupRecovery\.skill') -and ($t -match 'Windows 10/11') -and ($t -match 'Windows Server 2022/2025') -and ($t -match 'VSS') -and ($t -match 'wbadmin') -and ($t -match 'Windows Server Backup') -and ($t -match '系统还原') -and ($t -match '卷影副本') -and ($t -match '备份目标') -and ($t -match '恢复前') -and ($t -match '总预算 90 秒') -and ($t -match '顶层探针 ≤60') -and ($t -match '8 个状态') -and ($t -match '<redacted>') -and ($t -match 'L1–L4') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match 'VM 快照') -and ($t -match '延时回滚') } },
  @{ Label = '人设：Linux 安全审计的加载边界与只读口径'; Test = { param($t) ($t -match 'ops-linux-security-audit') -and ($t -match 'Linux安全审计\.skill') -and ($t -match 'LinuxSecurityAudit\.skill') -and ($t -match 'Ubuntu 24\.04\.3 Server') -and ($t -match '总预算 90 秒') -and ($t -match '顶层探针 ≤60') -and ($t -match '8 个状态') -and ($t -match '24 条常见误判') -and ($t -match '<redacted>') -and ($t -match 'L1–L4') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match 'VM 快照') -and ($t -match '延时回滚') } },
  @{ Label = '人设：Linux 备份与恢复的加载边界与只读口径'; Test = { param($t) ($t -match 'ops-linux-backup-recovery') -and ($t -match 'Linux备份与恢复\.skill') -and ($t -match 'LinuxBackupRecovery\.skill') -and ($t -match 'Ubuntu 24\.04\.3 Server') -and ($t -match 'G0–G8') -and ($t -match '总预算 90 秒') -and ($t -match '顶层探针 ≤60') -and ($t -match '8 个状态') -and ($t -match '24 条常见误判') -and ($t -match '<redacted>') -and ($t -match 'L1–L4') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match 'VM 快照') -and ($t -match '延时回滚') } },
  @{ Label = '人设：Windows Server 故障转移群集排障的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-cluster-triage') -and ($t -match 'Windows Server 故障转移群集排障\.skill') -and ($t -match 'WindowsFailoverClusterTriage\.skill') -and ($t -match 'Windows Server 2022/2025') -and ($t -match 'Server Core') -and ($t -match 'Desktop Experience') -and ($t -match 'G0–G8') -and ($t -match '总预算 90 秒') -and ($t -match '顶层探针 ≤60') -and ($t -match '统一 8 个状态') -and ($t -match '24 条常见误判') -and ($t -match '<redacted>') -and ($t -match 'L1–L4') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '可验证 VM 快照') -and ($t -match '延时回滚') } },
  @{ Label = '人设：Windows Server Hyper-V 排障的加载边界与恢复口径'; Test = { param($t) ($t -match 'ops-win-hyperv-triage') -and ($t -match 'Windows Server Hyper-V 排障\.skill') -and ($t -match 'WindowsHyperVTriage\.skill') -and ($t -match 'Hyper-V 宿主机') -and ($t -match 'Windows Server 2022/2025') -and ($t -match 'Server Core') -and ($t -match 'Desktop Experience') -and ($t -match 'G0–G8') -and ($t -match '总预算 90 秒') -and ($t -match '顶层探针 ≤60') -and ($t -match '统一 8 个状态') -and ($t -match '24 条常见误判') -and ($t -match '<redacted>') -and ($t -match 'L1–L4') -and ($t -match '三道闸门') -and ($t -match '带外控制台') -and ($t -match '可验证 VM 快照') -and ($t -match 'Hyper-V 原生导出') -and ($t -match '延时回滚') } },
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
  @{ Slug = 'ops-linux-net-rescue';    Zh = 'Linux网络急救.skill'; En = 'LinuxNetRescue.skill' },
  @{ Slug = 'ops-linux-service-manager'; Zh = 'Linux服务管理.skill'; En = 'LinuxServiceManager.skill' },
  @{ Slug = 'ops-linux-disk-clean';    Zh = 'Linux磁盘清理.skill'; En = 'LinuxDiskClean.skill' },
  @{ Slug = 'ops-linux-perf-triage';   Zh = 'Linux性能揪凶.skill'; En = 'LinuxPerfTriage.skill' },
  @{ Slug = 'ops-linux-process-manager'; Zh = 'Linux进程管家.skill'; En = 'LinuxProcessManager.skill' },
  @{ Slug = 'ops-linux-package-manager'; Zh = 'Linux软件包管家.skill'; En = 'LinuxPackageManager.skill' },
  @{ Slug = 'ops-linux-scheduler';      Zh = 'Linux定时任务管家.skill'; En = 'LinuxScheduler.skill' },
  @{ Slug = 'ops-linux-storage-manager'; Zh = 'Linux存储管理.skill'; En = 'LinuxStorageManager.skill' },
  @{ Slug = 'ops-linux-container-triage'; Zh = 'Linux容器排障.skill'; En = 'LinuxContainerTriage.skill' },
  @{ Slug = 'ops-linux-security-audit'; Zh = 'Linux安全审计.skill'; En = 'LinuxSecurityAudit.skill' },
  @{ Slug = 'ops-linux-backup-recovery'; Zh = 'Linux备份与恢复.skill'; En = 'LinuxBackupRecovery.skill' },
  @{ Slug = 'ops-win-sysdisk-clean';   Zh = '系统盘清理.skill';   En = 'SysDiskClean.skill' },
  @{ Slug = 'ops-win-fulldisk-clean';  Zh = '全盘清理.skill';     En = 'FullDiskClean.skill' },
  @{ Slug = 'ops-win-net-rescue';      Zh = '网络急救.skill';     En = 'NetRescue.skill' },
  @{ Slug = 'ops-win-perf-triage';     Zh = '卡顿揪凶.skill';     En = 'PerfTriage.skill' },
  @{ Slug = 'ops-win-adware-audit';    Zh = '流氓清道夫.skill';   En = 'AdwareAudit.skill' },
  @{ Slug = 'ops-win-newpc-check';     Zh = '新机验机.skill';     En = 'NewPcCheck.skill' },
  @{ Slug = 'ops-win-process-provenance'; Zh = '进程溯源.skill';  En = 'ProcessProvenance.skill' },
  @{ Slug = 'ops-win-service-provenance'; Zh = '服务溯源.skill';  En = 'ServiceProvenance.skill' },
  @{ Slug = 'ops-win-task-provenance'; Zh = '任务计划程序追源.skill'; En = 'TaskProvenance.skill' },
  @{ Slug = 'ops-win-service-manager'; Zh = 'Windows服务管理.skill'; En = 'WindowsServiceManager.skill' },
  @{ Slug = 'ops-win-update-rescue'; Zh = 'Windows更新急救.skill'; En = 'WindowsUpdateRescue.skill' },
  @{ Slug = 'ops-win-security-audit'; Zh = 'Windows安全审计.skill'; En = 'WindowsSecurityAudit.skill' },
  @{ Slug = 'ops-win-share-acl'; Zh = 'Windows共享与ACL.skill'; En = 'WindowsShareAcl.skill' },
  @{ Slug = 'ops-win-process-manager'; Zh = 'Windows进程管家.skill'; En = 'WindowsProcessManager.skill' },
  @{ Slug = 'ops-win-scheduler'; Zh = 'Windows计划任务管家.skill'; En = 'WindowsScheduler.skill' },
  @{ Slug = 'ops-win-storage-manager'; Zh = 'Windows存储管理.skill'; En = 'WindowsStorageManager.skill' },
  @{ Slug = 'ops-win-server-triage'; Zh = 'Windows Server 专项排障.skill'; En = 'WindowsServerTriage.skill' },
  @{ Slug = 'ops-win-backup-recovery'; Zh = 'Windows备份与恢复.skill'; En = 'WindowsBackupRecovery.skill' },
  @{ Slug = 'ops-win-cluster-triage'; Zh = 'Windows Server 故障转移群集排障.skill'; En = 'WindowsFailoverClusterTriage.skill' },
  @{ Slug = 'ops-win-hyperv-triage'; Zh = 'Windows Server Hyper-V 排障.skill'; En = 'WindowsHyperVTriage.skill' },
  @{ Slug = 'ops-change-safety';       Zh = '变更护栏.skill';     En = 'ChangeGuard.skill' },
  @{ Slug = 'ops-incident-report';     Zh = '事件报告.skill';     En = 'IncidentReport.skill' },
  @{ Slug = 'ops-bug-triage';          Zh = 'Bug反馈.skill';      En = 'BugReport.skill' },
  @{ Slug = 'ops-tool-selfcheck';      Zh = '工具自检.skill';     En = 'ToolCheck.skill' }
)
foreach ($m in $menuMap) {
  $anchor = '（`' + $m.Slug + '`）'
  Check ('人设：展示名与 slug 锚点一一对应（' + $m.Slug + '）') `
    ($patch.Contains($m.Zh) -and $patch.Contains($m.En) -and $patch.Contains($anchor)) `
    '中文名、英文名、括号锚点缺任何一处都会让菜单路由有歧义'
}

# ── 5. 四十份技能的完整性（common 4 / win 23 / linux 13） ──────────────────
$skillSpec = @(
  @{ Name = 'ops-change-safety'; Dir = 'common'; MinBytes = 9000; Needles = @(
      '先定级', '回滚模板集', '批量变更', 'pnputil', 'nft list ruleset', 'systemctl revert',
      'apt-get install --reinstall', 'dnf history undo', 'L4', 'Get-NetFirewallRule',
      '三道闸门', '核对校验', '危险操作确认', '人工最后授权', 'OPS-GATE',
      '危险命令显式白名单', 'L0 免授权只读白名单', '高危拦截红线',
      '伪只读', '通配符', '拦截回执', '双人确认') }
  @{ Name = 'ops-bug-triage'; Dir = 'common'; MinBytes = 11000; Needles = @(
      'L0 严格只读', '三步流水线', '只读环境快照', '根因初筛', '预设自身 Bug', '强制脱敏',
      '<USER>', '<HOME>', '<PRIVATE_IP>', '<TOKEN>', 'xlixseek@gmail.com', '[DSH-OPS Bug]',
      '收件人：xlixseek@gmail.com', '建议邮件标题', '## 1. 现象描述', '## 2. 触发操作',
      '## 3. 初步定位结果', '## 4. 脱敏环境快照', '## 5. 复现步骤',
      'reports/bug_report-<TAG>-<YYYY-MM-DD>.md', 'tools/redact-diag.ps1',
      '不会改动你电脑上的任何文件', '三道闸门', 'dsh-move', 'communicationLevel',
      '未识', '通玄', '现场被改过', '`disabled` 守卫', '选择题',
      'ops-linux-net-rescue', 'Linux网络急救.skill', 'LinuxNetRescue.skill',
      'ops-win-security-audit', 'Windows安全审计.skill', 'WindowsSecurityAudit.skill') }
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
      '按需加载', '不主动', 'diskpart clean',
      'Get-BoundedFiles', 'New-ScanState', 'ReparsePoint', 'MAX_ITEMS') }
  @{ Name = 'ops-win-fulldisk-clean'; Dir = 'win'; MinBytes = 18000; Needles = @(
      '全盘', 'DriveType=3', '扫描盲区', '重解析点', '伪只读', 'MAX_DEPTH', 'TOPN',
      'VOL_TIMEOUT_SEC', 'TOTAL_TIMEOUT_SEC', 'MAX_ITEMS_PER_VOL', '覆盖状态',
      'S0', 'S1', 'S2', 'S3', 'WinSxS', 'System32', 'SysWOW64', 'WindowsApps', 'System Volume Information',
      '系统区锁死', '三道闸门', '核对校验', '危险操作确认', '人工最后授权', '逐盘', '不覆盖',
      '仓库', '镜像', '媒体', '数据库', '归档', '备份', '云同步', '保护',
      'fulldisk_scan-<TAG>-<YYYY-MM-DD>.md', 'md2docx', 'archive-host-info',
      '占用', '跳过', '按需加载', '不主动', '附属技能', '系统盘清理.skill', 'diskpart clean',
      'Get-BoundedFiles', 'New-ScanState', 'New-VolumeScanState', 'ReparsePoint') }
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
      'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '回滚', 'perf_triage-<TAG>-<YYYY-MM-DD>.md', '未保存', '按需加载', '常见误判',
      '物理盘', 'Avg. Disk sec/Read', 'Disk Reads/sec', 'IO Data Bytes/sec',
      'ops-win-process-manager', 'L2–L4', 'docs/win-perf-triage-test-matrix.md') }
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
      '盲区', '人工待确认', 'newpc_check-<TAG>-<YYYY-MM-DD>.md', '误判', '按需加载',
      'RecoveryPasswordPresent', 'RecoveryPasswordLength') }
  @{ Name = 'ops-win-process-provenance'; Dir = 'win'; MinBytes = 11000; Needles = @(
      '进程溯源', 'L1–L5', 'L4', 'L5', 'svchost', 'rundll32', 'dllhost',
      '计划任务', 'Run', '启动文件夹', '孤儿', 'ServiceDll', '盲区',
      '只读', '不主动结束', 'ops-change-safety', 'win-provenance.ps1') }
  @{ Name = 'ops-win-service-provenance'; Dir = 'win'; MinBytes = 10000; Needles = @(
      '服务溯源', 'S1–S5', 'S4', 'S5', 'ServiceDll', 'Delayed-Auto',
      'DependentServices', 'ServicesDependedOn', '签名', '依赖',
      '盲区', '只读', '不启停', 'ops-change-safety', 'win-provenance.ps1') }
  @{ Name = 'ops-win-task-provenance'; Dir = 'win'; MinBytes = 12000; Needles = @(
      '任务计划程序追源', 'T1–T5', 'T4', 'T5', 'LogonTrigger', 'SessionStateChangeTrigger', 'IdleTrigger',
      'EventTrigger', 'ExecAction', 'ComHandlerAction', 'LastTaskResult', '僵尸', '静默',
      'taskschd.msc', '不禁用', '不删除', '不修改', 'ops-change-safety', 'win-provenance.ps1', '-Mode Task', 'XML') }
  @{ Name = 'ops-win-service-manager'; Dir = 'win'; MinBytes = 65000; Needles = @(
      'Windows 服务管理', 'G0–G8', '90 秒', '顶层探针 ≤60', '8 个统一状态',
      'L0–L4', '三道闸门', 'SCM', 'DependentServices', '7031', '7036', 'svchost',
      '<redacted>', '带外控制台', '延时回滚', 'VM 快照',
      '%ProgramData%\ops-win-service-manager\backups\<UTC>-<ID>\',
      '27 条', 'docs/win-service-manager-test-matrix.md', 'ops-change-safety',
      'WindowsServiceManager.skill', '服务账户') }
  @{ Name = 'ops-win-update-rescue'; Dir = 'win'; MinBytes = 40000; Needles = @(
      'Windows 更新急救', 'G0–G8', '90 秒', '顶层探针 ≤60', '8 个统一状态',
      'L0–L4', '三道闸门', '<redacted>', '带外控制台', '延时回滚', 'VM 快照',
      '17 条', 'docs/win-update-rescue-test-matrix.md', 'WindowsUpdateRescue.skill',
      'Windows 10/11', 'Server 2022/2025', 'DISM /RestoreHealth', 'ops-change-safety') }
  @{ Name = 'ops-win-security-audit'; Dir = 'win'; MinBytes = 40000; Needles = @(
      'Windows 安全审计', 'G0–G8', '90 秒', '顶层探针 ≤60', '8 个统一状态',
      'L0–L4', '三道闸门', '<redacted>', '带外控制台', '延时回滚', 'VM 快照',
      '24 条', 'docs/win-security-audit-test-matrix.md', 'WindowsSecurityAudit.skill',
      'Windows 10/11', 'Server 2022/2025', 'ops-change-safety',
      'BitLocker', 'Defender', 'UAC') }
  @{ Name = 'ops-win-share-acl'; Dir = 'win'; MinBytes = 40000; Needles = @(
      'Windows 共享与 ACL', 'G0–G8', '90 秒', '顶层探针 ≤60', '8 个统一状态',
      'L0–L4', '三道闸门', '<redacted>', '带外控制台', '延时回滚', 'VM 快照',
      '28 条', 'docs/win-share-acl-test-matrix.md', 'WindowsShareAcl.skill',
      'Windows 10/11', 'Server 2022/2025', 'ops-change-safety',
      'Get-SmbShareAccess', 'Get-Acl', '有效访问',
      'G4.5', 'Get-SmbConnection', 'Get-SmbMapping', 'cmdkey /list', '凭据冲突') }
  @{ Name = 'ops-win-process-manager'; Dir = 'win'; MinBytes = 40000; Needles = @(
      'Windows 进程管家', 'G0–G8', '90 秒', '顶层探针 ≤60', '8 个统一状态',
      'L0–L4', '三道闸门', '<redacted>', '带外控制台', '延时回滚', 'VM 快照',
      '24 条', 'docs/win-process-manager-test-matrix.md', 'WindowsProcessManager.skill',
      'Windows 10/11', 'Server 2022/2025', 'ops-change-safety',
      'Get-Process', 'Win32_Process', 'Responding',
      '工具盲区口径', '异常进程交接', 'T01–T13') }
  @{ Name = 'ops-win-scheduler'; Dir = 'win'; MinBytes = 40000; Needles = @(
      'Windows 计划任务管家', 'G0–G8', '90 秒', '顶层探针 ≤60', '8 个统一状态',
      'L0–L4', '三道闸门', '<redacted>', '带外控制台', '延时回滚', 'VM 快照',
      '24 条', 'docs/win-scheduler-test-matrix.md', 'WindowsScheduler.skill',
      'Windows 10/11', 'Server 2022/2025', 'ops-change-safety',
      'Get-ScheduledTask', 'Get-ScheduledTaskInfo', 'LastTaskResult',
      'Get-LocalUser', 'Win32_UserAccount', 'FilterXPath', 'System 通道', 'T01–T14') }
  @{ Name = 'ops-win-storage-manager'; Dir = 'win'; MinBytes = 40000; Needles = @(
      'Windows 存储管理', 'G0–G8', '90 秒', '顶层探针 ≤60', '8 个统一状态',
      'L0–L4', '三道闸门', '<redacted>', '带外控制台', '延时回滚', 'VM 快照',
      '24 条', 'docs/win-storage-manager-test-matrix.md', 'WindowsStorageManager.skill',
      'Windows 10/11', 'Server 2022/2025', 'ops-change-safety',
      'Get-Disk', 'Get-Volume', 'Get-StorageReliabilityCounter',
      'FilterXPath', 'StorageSpaces-Driver/Operational', '坏道 L0 直接证据口径', 'T01–T14') }
  @{ Name = 'ops-linux-host-triage'; Dir = 'linux'; MinBytes = 12000; Needles = @(
      'Linux 主机 14 维', 'D14', 'systemctl --failed', 'ss -lntup', 'journalctl', 'nft list ruleset',
      'df -i', 'oom-kill', '/var/crash', 'lsmod', '判定阈值与分级', '盲区与假设',
      'L0 只读', '免授权', '无界遍历', 'find /', '伪只读',
      'host_info-<TAG>-<YYYY-MM-DD>.md', 'schedule_create', 'FREQ=DAILY',
      '报告用脱敏过滤器', 'redact()', '| redact', 'dnf --cacheonly -q check-update',
      'P1 主题深挖交接', 'ops-linux-perf-triage', 'ops-linux-package-manager',
      'ops-linux-process-manager', 'ops-linux-security-audit') }
  @{ Name = 'ops-linux-quick-triage'; Dir = 'linux'; MinBytes = 6000; Needles = @(
      '5 组探针', 'host_info-LINUX-QUICK', 'dmesg', 'oom-kill', '/var/crash',
      'journalctl -p err', 'systemctl --failed', 'ss -tulnp', 'nft list ruleset',
      '分级', '按需加载', '不主动', 'L0', '伪只读', 'find /',
      'P1 深挖交接', 'ops-linux-perf-triage', 'ops-linux-package-manager',
      'ops-linux-process-manager', 'ops-linux-security-audit',
      'P2 专项深挖交接', 'ops-linux-container-triage', 'ops-linux-storage-manager',
      'ops-linux-scheduler', 'ops-linux-backup-recovery') }
  @{ Name = 'ops-linux-net-rescue'; Dir = 'linux'; MinBytes = 18000; Needles = @(
      'Linux 网络急救', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚定时器', '虚拟机快照', '回滚', '复验', '常见误判',
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'ssh.socket',
      'resolvectl', 'networkctl', 'nft list ruleset', 'ufw status',
      'nft list tables', 'ip rule show', 'ip route show table all', 'ping -M do -s',
      'ListenStream=', '显式双栈', 'ss -H -ltnp', 'no hostkeys available',
      '组级退出码', '未检查(reason=budget<8s)', '不适用(reason=no_ipv6_default_route)',
      'net_rescue-<TAG>-<YYYY-MM-DD>.md', 'docs/linux-net-rescue-test-matrix.md',
      'ops-change-safety', 'ops-linux-host-triage', 'ops-linux-quick-triage',
      'chronyc -n tracking', 'chronyc -n sources -v', 'ntpq -p', 'MISSING chronyc',
      'ops-linux-service-manager') }
  @{ Name = 'ops-linux-service-manager'; Dir = 'linux'; MinBytes = 55000; Needles = @(
      'Linux 服务管理', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚定时器', 'VM 快照', '回滚', '复验', '常见误判',
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso',
      'systemctl show', 'systemctl cat', 'list-dependencies', '--reverse', 'journalctl',
      '--disk-usage', '--list-boots', 'ExecStartPre', 'ExecStartPost', 'drop-in', 'UnitFileState',
      'NRestarts', 'daemon-reload', 'ListenStream=', '显式双栈', 'ss -H -ltnp',
      '25. **`systemd-analyze verify`', '/var/backups/ops-service-manager/<UTC>-<ID>/',
      'service_manager-<TAG>-<YYYY-MM-DD>.md', 'docs/linux-service-manager-test-matrix.md',
      '未检查(reason=budget<8s)', '不适用(reason=no_exec_reload)',
      'ops-change-safety', 'ops-linux-host-triage', 'ops-linux-net-rescue',
      'Environment=<redacted>', 'getent -s files', 'passwd -S', 'DynamicUser=yes',
      '非 systemd', '不适用(reason=not_systemd)') }
  @{ Name = 'ops-linux-disk-clean'; Dir = 'linux'; MinBytes = 40000; Needles = @(
      'Linux 磁盘清理', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚定时器', 'VM 快照', '回滚', '复验', '常见误判',
      'Ubuntu 24.04.3 Server', 'df -B1 -T', 'df -i -T', 'findmnt', 'du -x', 'lsof +L1',
      'journalctl --disk-usage', 'btrfs', 'lvs', 'quota', 'snap', 'podman',
      'C0', 'C3', '禁用无界遍历', '-xdev', '-maxdepth 6', 'pre-disk-clean',
      '/var/backups/ops-disk-clean/<UTC>-<ID>/', '27 条', '未检查(reason=budget<8s>)',
      '不适用(reason=no_btrfs)', 'docs/linux-disk-clean-test-matrix.md',
      'ops-change-safety', 'ops-linux-host-triage', 'ops-linux-net-rescue',
      'ops-linux-service-manager', 'ops-linux-container-triage', 'ops-linux-storage-manager',
      'ops-linux-backup-recovery', 'ops-linux-scheduler',
      'logrotate --debug', 'logrotate.timer', '最多 6 个',
      'SYSTEMD=no', '非 systemd', '发行版边界', 'T01–T15') }
  @{ Name = 'ops-linux-perf-triage'; Dir = 'linux'; MinBytes = 40000; Needles = @(
      'Linux 性能揪凶', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚定时器', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso',
      'vmstat', 'mpstat', 'iostat', 'pidstat', '/proc/pressure/cpu', '/proc/pressure/memory',
      '/proc/pressure/io', 'steal', 'OOM', 'cgroup v2', 'D 状态', 'PSI',
      'perf_event_paranoid', 'pre-linux-perf-triage', '未检查(reason=budget<8s>)',
      '不适用(reason=no_psi)', 'docs/linux-perf-triage-test-matrix.md',
      'ops-change-safety', 'ops-linux-host-triage', 'ops-linux-quick-triage', 'ops-linux-service-manager',
      'ops-linux-net-rescue', 'ops-linux-disk-clean', '<redacted>') }
  @{ Name = 'ops-linux-process-manager'; Dir = 'linux'; MinBytes = 40000; Needles = @(
      'Linux 进程管家', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso',
      'pidstat', 'lsof', 'ss -', '/proc', 'cgroup', 'systemd', 'OOM', 'D 状态', '僵尸', '孤儿',
      'SIGKILL', 'SIGTERM', 'pre-linux-process-manager',
      'docs/linux-process-manager-test-matrix.md', 'ops-change-safety',
      'ops-linux-host-triage', 'ops-linux-quick-triage', '<redacted>') }
  @{ Name = 'ops-linux-package-manager'; Dir = 'linux'; MinBytes = 40000; Needles = @(
      'Linux 软件包管家', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso',
      'apt-get update', 'apt-get install', 'apt-cache', 'dpkg --audit', 'dpkg-query', 'NO_PUBKEY',
      'pre-linux-package-manager', 'docs/linux-package-manager-test-matrix.md', 'ops-change-safety',
      'ops-linux-host-triage', 'ops-linux-quick-triage', '<redacted>',
      'DNF/RPM 只读分支', 'ZYPP/RPM 只读分支', '--cacheonly', '--no-refresh',
      'dnf --cacheonly -q check-update', 'dnf5', 'zypper --no-refresh',
      'updateinfo', 'advisory', 'list-patches', '静态设计', 'T01–T14') }
  @{ Name = 'ops-linux-scheduler'; Dir = 'linux'; MinBytes = 40000; Needles = @(
      'Linux 定时任务管家', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso',
      'cron', 'anacron', 'crontab', 'atq', 'systemd timer', 'OnCalendar',
      'Persistent=true', 'RandomizedDelaySec', 'systemctl list-timers --all', 'pre-linux-scheduler',
      'docs/linux-scheduler-test-matrix.md', 'T01–T13', 'ops-change-safety',
      'ops-linux-host-triage', 'ops-linux-quick-triage', '非 systemd 边界',
      'ops-linux-backup-recovery', 'ops-linux-container-triage', 'ops-linux-storage-manager',
      '<redacted>') }
  @{ Name = 'ops-linux-storage-manager'; Dir = 'linux'; MinBytes = 40000; Needles = @(
      'Linux 存储管理', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso',
      'lsblk', 'findmnt', 'df -hT', 'df -i', 'swapon', 'pvs', 'vgs', 'lvs', 'dmsetup',
      '/proc/mdstat', 'mdadm', 'LVM', 'mdraid', 'thin', 'SMART', 'NVMe', 'nvme', 'fstab',
      'UUID', 'PARTUUID', 'nofail', 'noauto', 'crypttab', 'systemd mount/swap',
      'pre-linux-storage-manager', 'docs/linux-storage-manager-test-matrix.md', 'T01–T14',
      'zfs', 'zpool', 'ZFS 只读分支', '非 systemd 边界',
      'ops-change-safety', 'ops-linux-host-triage', 'ops-linux-quick-triage',
      'ops-linux-container-triage', 'ops-linux-backup-recovery', '<redacted>') }
  @{ Name = 'ops-linux-container-triage'; Dir = 'linux'; MinBytes = 40000; Needles = @(
      'Linux 容器排障', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso',
      'docker ps', 'podman ps', 'containerd', 'Docker', 'Podman', 'cgroup', 'OOM', 'digest',
      'rootless', 'Kubernetes', 'k3s', 'LXC', 'health', 'restart', 'network', 'volume', 'bridge', 'DNS',
      'pre-linux-container-triage', 'docs/linux-container-triage-test-matrix.md', 'T01–T13',
      'ops-change-safety', 'ops-linux-host-triage', 'ops-linux-quick-triage',
      '非 systemd 边界', 'ops-linux-backup-recovery', '<redacted>') }
  @{ Name = 'ops-win-server-triage'; Dir = 'win'; MinBytes = 40000; Needles = @(
      'Windows Server 专项排障', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Windows Server 2022/2025', 'Server Core', 'Desktop Experience',
      'AD DS', 'DNS Server', 'DHCP', 'Group Policy', 'IIS', 'RDS',
      'Get-ADDomain', 'Get-DnsServerZone', 'Get-DhcpServerv4Scope', 'Get-GPO', 'Get-Website',
      'Get-RDSessionCollection', 'dcdiag', 'repadmin', 'gpresult',
      'pre-win-server-triage', 'docs/win-server-triage-test-matrix.md',
      'ops-change-safety', 'ops-win-host-triage', 'ops-win-quick-triage', '<redacted>') }
  @{ Name = 'ops-win-backup-recovery'; Dir = 'win'; MinBytes = 40000; Needles = @(
      'Windows 备份与恢复', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Windows 10/11', 'Windows Server 2022/2025', 'Server Core',
      'VSS', 'vssadmin', 'wbadmin', 'Windows Server Backup', 'Win32_ShadowCopy',
      'Get-ComputerRestorePoint', 'Get-WBSummary', '备份目标', '恢复前', '卷影副本', '系统还原',
      'pre-win-backup-recovery', 'docs/win-backup-recovery-test-matrix.md',
      'ops-change-safety', 'ops-win-host-triage', 'ops-win-quick-triage', '<redacted>') }
  @{ Name = 'ops-linux-security-audit'; Dir = 'linux'; MinBytes = 30000; Needles = @(
      'Linux 安全审计', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Ubuntu 24.04.3 Server', 'sudoers', 'SSH', 'ufw', 'nftables', 'iptables',
      'SELinux', 'AppArmor', 'auditd', 'sshd -T', 'lastb',
      'pre-linux-security-audit', 'docs/linux-security-audit-test-matrix.md',
      'ops-change-safety', 'ops-linux-host-triage', 'ops-linux-quick-triage', '<redacted>',
      '非 systemd 边界', 'RHEL/SUSE 的补丁明细', 'ops-linux-package-manager', 'T01–T13') }
  @{ Name = 'ops-linux-backup-recovery'; Dir = 'linux'; MinBytes = 30000; Needles = @(
      'Linux 备份与恢复', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Ubuntu 24.04.3 Server', 'RHEL', 'SUSE', '备份', '快照', '保留', '恢复',
      'rsync', 'btrfs', 'LVM', 'ZFS', 'pre-linux-backup-recovery',
      'docs/linux-backup-recovery-test-matrix.md', 'T13', '非 systemd 边界', 'ops-change-safety',
      'ops-linux-host-triage', 'ops-linux-quick-triage', '<redacted>') }
  @{ Name = 'ops-win-cluster-triage'; Dir = 'win'; MinBytes = 30000; Needles = @(
      'Windows Server 故障转移群集排障', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Windows Server 2022/2025', 'Server Core', 'Desktop Experience', 'WSFC', 'Failover Cluster',
      'Cluster Core Resources', 'Quorum', '见证', 'Get-Cluster', 'Get-ClusterNode', 'Get-ClusterQuorum',
      'Get-ClusterNetwork', 'Get-ClusterNetworkInterface', 'Get-ClusterGroup', 'Get-ClusterResource',
      'Get-ClusterResourceDependency', 'Get-ClusterSharedVolume', 'CSV', 'ClusSvc',
      'pre-win-cluster-triage', 'docs/win-cluster-triage-test-matrix.md',
      'ops-change-safety', 'ops-win-host-triage', 'ops-win-quick-triage',
      'Hyper-V', 'SQL Server', 'Exchange', '<redacted>') }
  @{ Name = 'ops-win-hyperv-triage'; Dir = 'win'; MinBytes = 30000; Needles = @(
      'Windows Server Hyper-V 排障', 'G0–G8', 'G0', 'G8', '正常', '异常', '不确定', '未检查',
      '无权限', '不适用', '工具缺失', '超时或部分完成', '90 秒', '60 条', '8 个统一状态',
      'L0', 'L1', 'L2', 'L3', 'L4', '三道闸门', '核对校验', '危险操作确认', '人工最后授权',
      '带外控制台', '延时回滚', 'VM 快照', '回滚', '复验', '常见误判', '24 条',
      'Windows Server 2022/2025', 'Server Core', 'Desktop Experience', 'Hyper-V', 'VMMS',
      'VHDX', 'AVHDX', 'vSwitch', 'Get-VM', 'Get-VHD', 'Get-VMSwitch', 'Get-VMNetworkAdapter',
      'Get-VMSnapshot', 'Get-VMIntegrationService', 'Heartbeat', 'Integration Services',
      'pre-win-hyperv-triage', 'docs/win-hyperv-triage-test-matrix.md',
      'ops-change-safety', 'ops-win-host-triage', 'ops-win-quick-triage', '<redacted>') }
  @{ Name = 'ops-tool-selfcheck'; Dir = 'common'; MinBytes = 4000; Needles = @(
      '工具自检', 'ops_tool_snapshot', 'settings/tool-selfcheck.json', 'L0',
      'session-start', 'menu', 'after-compaction', 'task-gap', 'manual',
      '已重新核对当前工具集', 'badge', 'verdict', 'available', 'missingRequired', 'extra', 'excluded',
      '降级', '补齐', '不假装', '不编造', '无任务目标', '首轮克制',
      '契约维护', 'table', '不写盘', '按需加载') }
)

$skillsRoot = Join-Path $BundleRoot 'OPSskill'
$platExpect = @{ common = 4; win = 23; linux = 13 }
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
Check ("技能总数 = 40（当前 {0}）" -f (@($skillSpec).Count)) (@($skillSpec).Count -eq 40)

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
$winShareAclSkillForTypes = [IO.File]::ReadAllText((Join-Path $BundleRoot 'OPSskill\win\ops-win-share-acl\SKILL.md'), [Text.Encoding]::UTF8)
Check 'Windows 共享与 ACL 文件共享类型回归：FileSystemDirectory/Disk allowlist 且移除 ShareType 单值 Disk 过滤' (($winShareAclSkillForTypes.Contains('FileSystemDirectory')) -and ($winShareAclSkillForTypes.Contains('InterprocessCommunication')) -and (-not ($winShareAclSkillForTypes -match "ShareType\s+-(?:eq|ne)\s+'Disk'")))
$newPcSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-newpc-check\SKILL.md'
if (Test-Path $newPcSkillPath) {
  $newPcSkill = [IO.File]::ReadAllText($newPcSkillPath, [Text.Encoding]::UTF8)
  Check '新机验机 BitLocker 恢复密码仅输出存在性/长度而不回显原值' (-not $newPcSkill.Contains('RecoveryPassword=$_.RecoveryPassword') -and $newPcSkill.Contains('RecoveryPasswordPresent') -and $newPcSkill.Contains('RecoveryPasswordLength'))
}
# ── 5c. Linux 网络急救测试矩阵（Ubuntu 24.04.3 Server） ──────────────────
$netRescueDocPath = Join-Path $BundleRoot 'docs\linux-net-rescue-test-matrix.md'
$netRescueSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-net-rescue\SKILL.md'
Check 'docs/linux-net-rescue-test-matrix.md 存在' (Test-Path $netRescueDocPath) $netRescueDocPath
if (Test-Path $netRescueDocPath) {
  $netRescueDoc = [IO.File]::ReadAllText($netRescueDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 网络急救测试矩阵 ≥ 8000 B' ((Get-Item $netRescueDocPath).Length -ge 8000) ("实际 {0} B" -f (Get-Item $netRescueDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'G0–G8', 'T01–T13',
      '8 个统一状态', 'L0–L4', 'T05', 'UFW', 'T06', 'nft', 'ssh.socket', 'T08', '无权限',
      'T09', '工具缺失', 'T10', '超时或部分完成', 'T11', 'MTU', 'T12', 'T13',
      '带外控制台', '延时回滚定时器', '快照', '回滚', '复验', '误判',
      'T02b', 'T03', 'T06', 'T07a', 'T07b', 'T11', '127.0.0.1', '网关仍可能',
      'nft list tables', 'ip rule show', 'ip route show table all', 'ping -M do -s',
      '显式双栈', 'ss -H -ltnp', 'no hostkeys available', '未检查(reason=budget<8s)',
      'chronyc', 'ntpq', '2026-12-25'
  )) {
    Check ("Linux 网络急救测试矩阵含「{0}」" -f $n) ($netRescueDoc.Contains($n))
  }
}
if (Test-Path $netRescueSkillPath) {
  $netRescueSkill = [IO.File]::ReadAllText($netRescueSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 网络急救 SKILL 引用独立测试矩阵' ($netRescueSkill.Contains('docs/linux-net-rescue-test-matrix.md'))
}

# ── 5d. Linux 服务管理测试矩阵（Ubuntu 24.04.3 Server） ──────────────────
$svcMgrDocPath = Join-Path $BundleRoot 'docs\linux-service-manager-test-matrix.md'
$svcMgrSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-service-manager\SKILL.md'
Check 'docs/linux-service-manager-test-matrix.md 存在' (Test-Path $svcMgrDocPath) $svcMgrDocPath
if (Test-Path $svcMgrDocPath) {
  $svcMgrDoc = [IO.File]::ReadAllText($svcMgrDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 服务管理测试矩阵 ≥ 12000 B' ((Get-Item $svcMgrDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $svcMgrDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'G0–G8', 'T01–T14',
      '8 状态', 'L0 读取', 'L3–L4', 'T01', 'T12', 'T13', 'T14', 'ExecStartPre', 'drop-in', 'journal',
      'SSH socket', '双栈', '带外控制台', '延时回滚', '快照', '回滚', '未检查', '不适用',
      '工具缺失', '无权限', '超时或部分完成', 'MainPID=0', 'is-active', 'NRestarts',
      'ListenStream=', 'ss -H -ltnp', 'T10', 'T11', '误判', '未执行',
      'Environment=', 'passwd -S', '非 systemd', '2026-12-25'
  )) {
    Check ("Linux 服务管理测试矩阵含「{0}」" -f $n) ($svcMgrDoc.Contains($n))
  }
}
if (Test-Path $svcMgrSkillPath) {
  $svcMgrSkill = [IO.File]::ReadAllText($svcMgrSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 服务管理 SKILL 引用独立测试矩阵' ($svcMgrSkill.Contains('docs/linux-service-manager-test-matrix.md'))
  $svcMgrSection9 = [regex]::Match($svcMgrSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $svcMgrMisjudgments = [regex]::Matches($svcMgrSection9, '(?m)^\d+\. ').Count
  Check 'Linux 服务管理常见误判恰为 25 条' ($svcMgrMisjudgments -eq 25) ("实际 {0} 条" -f $svcMgrMisjudgments)
}

# ── 5e. Linux 磁盘清理测试矩阵（Ubuntu 24.04.3 Server） ──────────────────
$diskCleanDocPath = Join-Path $BundleRoot 'docs\linux-disk-clean-test-matrix.md'
$diskCleanSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-disk-clean\SKILL.md'
Check 'docs/linux-disk-clean-test-matrix.md 存在' (Test-Path $diskCleanDocPath) $diskCleanDocPath
if (Test-Path $diskCleanDocPath) {
  $diskCleanDoc = [IO.File]::ReadAllText($diskCleanDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 磁盘清理测试矩阵 ≥ 12000 B' ((Get-Item $diskCleanDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $diskCleanDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'G0–G8', 'T01–T15',
      '8 个统一状态', 'L0–L4', 'C0–C3/X', 'T01', 'T12', 'T13', 'T14', 'T15', 'loop', '专用挂载', 'pre-disk-clean',
      'inode', '已删除', '句柄', '日志', '缓存', '容器', '卷', '非 root', '无权限', '不适用',
      '工具缺失', '超时或部分完成', '未检查', '回滚', '复验', '快照', '27 条误判', '误判', '未执行',
      '稀疏', '只读', '配额', 'btrfs', 'LVM', 'Docker/Podman', 'C0', 'C1', 'C2', 'C3', 'X',
      'logrotate', '非 systemd', '发行版', '最多 6 个', '2026-12-25',
      'ops-linux-container-triage', 'ops-linux-storage-manager', 'ops-linux-scheduler', 'ops-linux-backup-recovery'
  )) {
    Check ("Linux 磁盘清理测试矩阵含「{0}」" -f $n) ($diskCleanDoc.Contains($n))
  }
}
if (Test-Path $diskCleanSkillPath) {
  $diskCleanSkill = [IO.File]::ReadAllText($diskCleanSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 磁盘清理 SKILL 引用独立测试矩阵' ($diskCleanSkill.Contains('docs/linux-disk-clean-test-matrix.md'))
  $diskCleanSection9 = [regex]::Match($diskCleanSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $diskCleanMisjudgments = [regex]::Matches($diskCleanSection9, '(?m)^\d+\. ').Count
  Check 'Linux 磁盘清理常见误判恰为 27 条' ($diskCleanMisjudgments -eq 27) ("实际 {0} 条" -f $diskCleanMisjudgments)
}

# ── 5e2. Linux 性能揪凶测试矩阵（Ubuntu 24.04.3 Server） ──────────────────
$perfDocPath = Join-Path $BundleRoot 'docs\linux-perf-triage-test-matrix.md'
$perfSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-perf-triage\SKILL.md'
Check 'docs/linux-perf-triage-test-matrix.md 存在' (Test-Path $perfDocPath) $perfDocPath
if (Test-Path $perfDocPath) {
  $perfDoc = [IO.File]::ReadAllText($perfDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 性能揪凶测试矩阵 ≥ 12000 B' ((Get-Item $perfDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $perfDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'G0–G8', 'T01–T12',
      '8 个统一状态', 'L0–L4', '三道闸门', '带外控制台', '快照', '回滚', '复验',
      '24 条误判', '工具缺失', '无权限', '不适用', '未检查', '超时或部分完成',
      '<redacted>', 'T01', 'T12', 'pre-linux-perf-triage', '恢复', '脱敏', '未执行',
      'PSI', 'OOM', 'D 状态', 'cgroup', 'pidstat', 'vmstat', 'iostat'
  )) {
    Check ("Linux 性能揪凶测试矩阵含「{0}」" -f $n) ($perfDoc.Contains($n))
  }
}
if (Test-Path $perfSkillPath) {
  $perfSkill = [IO.File]::ReadAllText($perfSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 性能揪凶 SKILL 引用独立测试矩阵' ($perfSkill.Contains('docs/linux-perf-triage-test-matrix.md'))
  $perfSection9 = [regex]::Match($perfSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $perfMisjudgments = [regex]::Matches($perfSection9, '(?m)^\d+\. ').Count
  Check 'Linux 性能揪凶常见误判恰为 24 条' ($perfMisjudgments -eq 24) ("实际 {0} 条" -f $perfMisjudgments)
}

# ── 5e3. Linux 进程管家测试矩阵（Ubuntu 24.04.3 Server） ──────────────────
$processDocPath = Join-Path $BundleRoot 'docs\linux-process-manager-test-matrix.md'
$processSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-process-manager\SKILL.md'
Check 'docs/linux-process-manager-test-matrix.md 存在' (Test-Path $processDocPath) $processDocPath
if (Test-Path $processDocPath) {
  $processDoc = [IO.File]::ReadAllText($processDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 进程管家测试矩阵 ≥ 12000 B' ((Get-Item $processDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $processDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'G0–G8', 'T01–T12',
      '8 个统一状态', 'L0–L4', '三道闸门', '带外控制台', '快照', '回滚', '复验',
      '24 条', '工具缺失', '无权限', '不适用', '未检查', '超时或部分完成',
      '<redacted>', 'T01', 'T12', 'pre-linux-process-manager', '恢复', '脱敏', '未执行',
      '僵尸', '孤儿', 'cgroup', 'OOM', 'D 状态', 'systemd', 'pidstat', 'lsof', 'ss -', 'SIGKILL', 'SIGTERM'
  )) {
    Check ("Linux 进程管家测试矩阵含「{0}」" -f $n) ($processDoc.Contains($n))
  }
}
if (Test-Path $processSkillPath) {
  $processSkill = [IO.File]::ReadAllText($processSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 进程管家 SKILL 引用独立测试矩阵' ($processSkill.Contains('docs/linux-process-manager-test-matrix.md'))
  $processSection9 = [regex]::Match($processSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $processMisjudgments = [regex]::Matches($processSection9, '(?m)^\d+\. ').Count
  Check 'Linux 进程管家常见误判恰为 24 条' ($processMisjudgments -eq 24) ("实际 {0} 条" -f $processMisjudgments)
}

# ── 5e4. Linux 软件包管家测试矩阵（Ubuntu 24.04.3 Server） ──────────────────
$pkgMgrDocPath = Join-Path $BundleRoot 'docs\linux-package-manager-test-matrix.md'
$pkgMgrSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-package-manager\SKILL.md'
Check 'docs/linux-package-manager-test-matrix.md 存在' (Test-Path $pkgMgrDocPath) $pkgMgrDocPath
if (Test-Path $pkgMgrDocPath) {
  $pkgMgrDoc = [IO.File]::ReadAllText($pkgMgrDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 软件包管家测试矩阵 ≥ 12000 B' ((Get-Item $pkgMgrDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $pkgMgrDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'G0–G8', 'T01–T14',
      '8 个统一状态', 'L0–L4', '三道闸门', '带外控制台', '快照', '回滚', '复验',
      '24 条', '工具缺失', '无权限', '不适用', '未检查', '超时或部分完成',
      '<redacted>', 'T01', 'T12', 'T13', 'T14', 'pre-linux-package-manager', '恢复', '脱敏', '未执行',
      'apt-get update', 'apt-get install', 'apt-cache', 'dpkg --audit', 'dpkg-query', 'NO_PUBKEY',
      'pin', 'hold', 'autoremove', 'half-configured',
      'dnf --cacheonly', 'zypper --no-refresh', '静态设计', 'DNF/RPM', 'ZYPP/RPM'
  )) {
    Check ("Linux 软件包管家测试矩阵含「{0}」" -f $n) ($pkgMgrDoc.Contains($n))
  }
}
if (Test-Path $pkgMgrSkillPath) {
  $pkgMgrSkill = [IO.File]::ReadAllText($pkgMgrSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 软件包管家 SKILL 引用独立测试矩阵' ($pkgMgrSkill.Contains('docs/linux-package-manager-test-matrix.md'))
  $pkgMgrSection9 = [regex]::Match($pkgMgrSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $pkgMgrMisjudgments = [regex]::Matches($pkgMgrSection9, '(?m)^\d+\. ').Count
  Check 'Linux 软件包管家常见误判恰为 24 条' ($pkgMgrMisjudgments -eq 24) ("实际 {0} 条" -f $pkgMgrMisjudgments)
  Check 'Linux 软件包管家含 DNF/RPM 与 ZYPP/RPM 只读分支' ($pkgMgrSkill.Contains('DNF/RPM 只读分支') -and $pkgMgrSkill.Contains('ZYPP/RPM 只读分支'))
  Check 'Linux 软件包管家分支含 cache-only 与 no-refresh' ($pkgMgrSkill.Contains('--cacheonly') -and $pkgMgrSkill.Contains('--no-refresh') -and $pkgMgrSkill.Contains('dnf5') -and $pkgMgrSkill.Contains('rpm -q'))
  Check 'Linux 软件包管家分支限定静态设计与待 VM 验证' ($pkgMgrSkill.Contains('静态设计') -and $pkgMgrSkill.Contains('待对应发行版 VM 验证'))
}

# ── 5e4b. Linux 入口技能 P1 交接与只读脱敏修正 ──────────────────────────────
$linuxHostTriageSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-host-triage\SKILL.md'
$linuxQuickTriageSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-quick-triage\SKILL.md'
if (Test-Path $linuxHostTriageSkillPath) {
  $linuxHostTriageSkill = [IO.File]::ReadAllText($linuxHostTriageSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 主机分诊 D13 使用 cache-only dnf 查询' ($linuxHostTriageSkill.Contains('dnf --cacheonly -q check-update'))
  Check 'Linux 主机分诊不含无缓存限定的 dnf check-update' (-not [regex]::IsMatch($linuxHostTriageSkill, '(?m)^dnf\s+-q\s+check-update'))
  Check 'Linux 主机分诊 D2/D14 含可执行 redact 与 passwd -S' ($linuxHostTriageSkill.Contains('redact()') -and $linuxHostTriageSkill.Contains('| redact') -and $linuxHostTriageSkill.Contains('passwd -S'))
  Check 'Linux 主机分诊 D14 不直接读 /etc/shadow 原命令' (-not $linuxHostTriageSkill.Contains('awk -F: ''$2 ~ /^\$/ {print $1}'' /etc/shadow'))
  Check 'Linux 主机分诊含四项 P1 深挖交接' ($linuxHostTriageSkill.Contains('ops-linux-perf-triage') -and $linuxHostTriageSkill.Contains('ops-linux-package-manager') -and $linuxHostTriageSkill.Contains('ops-linux-process-manager') -and $linuxHostTriageSkill.Contains('ops-linux-security-audit'))
  Check 'Linux 主机分诊上一 boot journal 查询限行' ($linuxHostTriageSkill.Contains('journalctl -k -b -1 -n 60 --no-pager | tail -60') -and (-not $linuxHostTriageSkill.Contains('journalctl -k -b -1 --no-pager | tail -60')))
  Check 'Linux 主机分诊 D9 日志用量查询限深' ($linuxHostTriageSkill.Contains('du -xh --max-depth=1 /var/log 2>/dev/null | head -20') -and (-not $linuxHostTriageSkill.Contains('du -sh /var/log 2>/dev/null')))
  Check 'Linux 主机分诊 D14 两条 find 查询限深' ($linuxHostTriageSkill.Contains('find /usr /bin /sbin -maxdepth 4 -xdev -perm -4000 -type f 2>/dev/null | head -30') -and $linuxHostTriageSkill.Contains('find /etc /var/www -maxdepth 4 -xdev -perm -o+w -type f 2>/dev/null | head -20') -and (-not $linuxHostTriageSkill.Contains('find /usr /bin /sbin -xdev -perm -4000')) -and (-not $linuxHostTriageSkill.Contains('find /etc /var/www -xdev -perm -o+w')))
  Check 'Linux 主机分诊 redact 忽略 allow/deny 规则大小写' ($linuxHostTriageSkill.Contains("denygroups)[[:space:]].*/\1\2 <redacted>/I'") -and (-not $linuxHostTriageSkill.Contains("denygroups)[[:space:]].*/\1\2 <redacted>/'")))
}
if (Test-Path $linuxQuickTriageSkillPath) {
  $linuxQuickTriageSkill = [IO.File]::ReadAllText($linuxQuickTriageSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 快检含四项 P1 深挖交接' ($linuxQuickTriageSkill.Contains('ops-linux-perf-triage') -and $linuxQuickTriageSkill.Contains('ops-linux-package-manager') -and $linuxQuickTriageSkill.Contains('ops-linux-process-manager') -and $linuxQuickTriageSkill.Contains('ops-linux-security-audit'))
  Check 'Linux 快检 T05 聚合剔除 PID 并按 >=3 过滤' ($linuxQuickTriageSkill.Contains('sub(/\[[0-9]+\]/, \"\", tag)') -and $linuxQuickTriageSkill.Contains('awk "\$1 >= 3"') -and (-not $linuxQuickTriageSkill.Contains('"{print \$5\" \"\$6}"')))
  Check 'Linux 快检 T06 运行服务与 established 计数排除表头图例' ($linuxQuickTriageSkill.Contains('systemctl list-units --type=service --state=running --no-legend --no-pager 2>/dev/null | awk "NF" | wc -l') -and $linuxQuickTriageSkill.Contains('ss -tnH state established 2>/dev/null | wc -l') -and (-not $linuxQuickTriageSkill.Contains('systemctl list-units --type=service --state=running --no-pager 2>/dev/null | wc -l')) -and (-not $linuxQuickTriageSkill.Contains('ss -tn state established 2>/dev/null | wc -l')))
}

# ── 5e5. Linux 定时任务管家测试矩阵（Ubuntu 24.04.3 Server） ─────────────────
$schedulerDocPath = Join-Path $BundleRoot 'docs\linux-scheduler-test-matrix.md'
$schedulerSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-scheduler\SKILL.md'
Check 'docs/linux-scheduler-test-matrix.md 存在' (Test-Path $schedulerDocPath) $schedulerDocPath
if (Test-Path $schedulerDocPath) {
  $schedulerDoc = [IO.File]::ReadAllText($schedulerDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 定时任务管家测试矩阵 ≥ 12000 B' ((Get-Item $schedulerDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $schedulerDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'G0–G8', 'T01–T13',
      '8 个统一状态', 'L0–L4', '三道闸门', '带外控制台', '快照', '回滚', '复验',
      '24 条', '工具缺失', '无权限', '不适用', '未检查', '超时或部分完成',
      '<redacted>', 'T01', 'T12', 'T13', 'pre-linux-scheduler', '恢复', '脱敏', '未执行',
      'cron', 'anacron', 'crontab', 'atq', 'systemd timer', 'OnCalendar',
      'Persistent=true', 'RandomizedDelaySec', 'systemctl list-timers --all',
      '非 systemd', 'ops-linux-backup-recovery', 'ops-linux-container-triage',
      'ops-linux-storage-manager', '2026-12-25'
  )) {
    Check ("Linux 定时任务管家测试矩阵含「{0}」" -f $n) ($schedulerDoc.Contains($n))
  }
}
if (Test-Path $schedulerSkillPath) {
  $schedulerSkill = [IO.File]::ReadAllText($schedulerSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 定时任务管家 SKILL 引用独立测试矩阵' ($schedulerSkill.Contains('docs/linux-scheduler-test-matrix.md'))
  $schedulerSection9 = [regex]::Match($schedulerSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $schedulerMisjudgments = [regex]::Matches($schedulerSection9, '(?m)^\d+\. ').Count
  Check 'Linux 定时任务管家常见误判恰为 24 条' ($schedulerMisjudgments -eq 24) ("实际 {0} 条" -f $schedulerMisjudgments)
}

# ── 5e6. Linux 存储管理测试矩阵（Ubuntu 24.04.3 Server） ─────────────────────
$storageDocPath = Join-Path $BundleRoot 'docs\linux-storage-manager-test-matrix.md'
$storageSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-storage-manager\SKILL.md'
Check 'docs/linux-storage-manager-test-matrix.md 存在' (Test-Path $storageDocPath) $storageDocPath
if (Test-Path $storageDocPath) {
  $storageDoc = [IO.File]::ReadAllText($storageDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 存储管理测试矩阵 ≥ 12000 B' ((Get-Item $storageDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $storageDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'G0–G8', 'T01–T14',
      '8 个统一状态', 'L0–L4', '三道闸门', '带外控制台', '快照', '回滚', '复验',
      '24 条', '工具缺失', '无权限', '不适用', '超时或部分完成',
      '<redacted>', 'T01', 'T12', 'T13', 'T14', 'pre-linux-storage-manager', '恢复', '脱敏', '未执行',
      '块设备', '分区', 'fstab', 'UUID', 'PARTUUID', 'LVM', 'mdraid', '文件系统', 'swap',
      'SMART', 'NVMe', 'lsblk', 'findmnt', 'df -hT', 'df -i', 'swapon', 'pvs', 'vgs', 'lvs',
      '/proc/mdstat', 'mdadm', 'smartctl', 'nvme', 'nofail', 'noauto', 'crypttab',
      'ZFS', 'zpool', '非 systemd', 'ops-linux-container-triage', 'ops-linux-backup-recovery', '2026-12-25'
  )) {
    Check ("Linux 存储管理测试矩阵含「{0}」" -f $n) ($storageDoc.Contains($n))
  }
}
if (Test-Path $storageSkillPath) {
  $storageSkill = [IO.File]::ReadAllText($storageSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 存储管理 SKILL 引用独立测试矩阵' ($storageSkill.Contains('docs/linux-storage-manager-test-matrix.md'))
  $storageSection9 = [regex]::Match($storageSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $storageMisjudgments = [regex]::Matches($storageSection9, '(?m)^\d+\. ').Count
  Check 'Linux 存储管理常见误判恰为 24 条' ($storageMisjudgments -eq 24) ("实际 {0} 条" -f $storageMisjudgments)
}

# ── 5e7. Linux 容器排障测试矩阵（Ubuntu 24.04.3 Server） ─────────────────────
$containerDocPath = Join-Path $BundleRoot 'docs\linux-container-triage-test-matrix.md'
$containerSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-container-triage\SKILL.md'
Check 'docs/linux-container-triage-test-matrix.md 存在' (Test-Path $containerDocPath) $containerDocPath
if (Test-Path $containerDocPath) {
  $containerDoc = [IO.File]::ReadAllText($containerDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 容器排障测试矩阵 ≥ 12000 B' ((Get-Item $containerDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $containerDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'G0–G8', 'T01–T13',
      '8 个统一状态', 'L0–L4', '三道闸门', '带外控制台', '快照', '回滚', '复验',
      '24 条', '工具缺失', '无权限', '不适用', '超时或部分完成', '<redacted>', 'T01', 'T12', 'T13',
      'pre-linux-container-triage', '恢复', '脱敏', '未执行', '非 systemd', 'ops-linux-backup-recovery', '2026-12-25',
      'Docker', 'Podman', 'docker', 'podman', 'containerd', 'cgroup', 'OOM', 'digest', 'rootless',
      'Kubernetes', 'k3s', 'LXC', 'health', 'bridge', 'volume', 'DNS'
  )) {
    Check ("Linux 容器排障测试矩阵含「{0}」" -f $n) ($containerDoc.Contains($n))
  }
}
if (Test-Path $containerSkillPath) {
  $containerSkill = [IO.File]::ReadAllText($containerSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 容器排障 SKILL 引用独立测试矩阵' ($containerSkill.Contains('docs/linux-container-triage-test-matrix.md'))
  Check 'Linux 容器排障 SKILL 含 pre-linux-container-triage 快照标识' ($containerSkill.Contains('pre-linux-container-triage'))
  $containerSection9 = [regex]::Match($containerSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $containerMisjudgments = [regex]::Matches($containerSection9, '(?m)^\d+\. ').Count
  Check 'Linux 容器排障常见误判恰为 24 条' ($containerMisjudgments -eq 24) ("实际 {0} 条" -f $containerMisjudgments)
}

# ── 5e8. Windows Server 专项排障测试矩阵（Windows Server 2022/2025） ─────────
$winServerDocPath = Join-Path $BundleRoot 'docs\win-server-triage-test-matrix.md'
$winServerSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-server-triage\SKILL.md'
Check 'docs/win-server-triage-test-matrix.md 存在' (Test-Path $winServerDocPath) $winServerDocPath
if (Test-Path $winServerDocPath) {
  $winServerDoc = [IO.File]::ReadAllText($winServerDocPath, [Text.Encoding]::UTF8)
  Check 'Windows Server 专项排障测试矩阵 ≥ 12000 B' ((Get-Item $winServerDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winServerDocPath).Length)
  foreach ($n in @(
      'Windows Server 2022/2025', 'Server Core', 'Desktop Experience', 'AD DS', 'DNS Server', 'DHCP', 'Group Policy', 'IIS', 'RDS',
      'G0–G8', 'T01–T12', '8 个统一状态', 'L0–L4', '三道闸门', '带外控制台', '快照', '回滚', '复验',
      '24 条', '工具缺失', '无权限', '不适用', '未检查', '超时或部分完成', '<redacted>',
      'T01', 'T12', 'pre-win-server-triage', '恢复', '脱敏', '未执行',
      'Windows 10/11 桌面', 'Kubernetes/k3s', 'Linux 容器', 'Exchange', 'SQL'
  )) {
    Check ("Windows Server 专项排障测试矩阵含「{0}」" -f $n) ($winServerDoc.Contains($n))
  }
}
if (Test-Path $winServerSkillPath) {
  $winServerSkill = [IO.File]::ReadAllText($winServerSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows Server 专项排障 SKILL 引用独立测试矩阵' ($winServerSkill.Contains('docs/win-server-triage-test-matrix.md'))
  Check 'Windows Server 专项排障 SKILL 含 pre-win-server-triage 快照标识' ($winServerSkill.Contains('pre-win-server-triage'))
  $winServerSection9 = [regex]::Match($winServerSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winServerMisjudgments = [regex]::Matches($winServerSection9, '(?m)^\d+\. ').Count
  Check 'Windows Server 专项排障常见误判恰为 24 条' ($winServerMisjudgments -eq 24) ("实际 {0} 条" -f $winServerMisjudgments)
}

# ── 5e9. Windows 备份与恢复测试矩阵（Windows 10/11 / Server 2022/2025） ─────────
$winBackupDocPath = Join-Path $BundleRoot 'docs\win-backup-recovery-test-matrix.md'
$winBackupSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-backup-recovery\SKILL.md'
Check 'docs/win-backup-recovery-test-matrix.md 存在' (Test-Path $winBackupDocPath) $winBackupDocPath
if (Test-Path $winBackupDocPath) {
  $winBackupDoc = [IO.File]::ReadAllText($winBackupDocPath, [Text.Encoding]::UTF8)
  Check 'Windows 备份与恢复测试矩阵 ≥ 12000 B' ((Get-Item $winBackupDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winBackupDocPath).Length)
  foreach ($n in @(
      'Windows 10/11', 'Windows Server 2022/2025', 'Server Core', 'Windows Server Backup', 'vssadmin', 'wbadmin',
      '系统还原', '卷影副本', '备份目标', '恢复前', 'G0–G8', 'T01–T12', '8 个统一状态', 'L0–L4',
      '三道闸门', '带外控制台', '快照', '回滚', '复验', '24 条', '工具缺失', '无权限', '不适用',
      '未检查', '超时或部分完成', '<redacted>', 'T01', 'T12', 'pre-win-update-rescue',
      '恢复', '脱敏', 'W-07 已动态执行（管理员、PS5.1，Session 0），部分完成、未全量 PASS', 'Exchange/SQL', 'BitLocker'
  )) {
    Check ("Windows 备份与恢复测试矩阵含「{0}」" -f $n) ($winBackupDoc.Contains($n))
  }
}
if (Test-Path $winBackupSkillPath) {
  $winBackupSkill = [IO.File]::ReadAllText($winBackupSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows 备份与恢复 SKILL 引用独立测试矩阵' ($winBackupSkill.Contains('docs/win-backup-recovery-test-matrix.md'))
  Check 'Windows 备份与恢复 SKILL 含 pre-win-backup-recovery 快照标识' ($winBackupSkill.Contains('pre-win-backup-recovery'))
  Check 'Windows 备份与恢复 SKILL 含卷影副本术语' ($winBackupSkill.Contains('卷影副本'))
  Check 'Windows 备份与恢复 SKILL 含 ops-win-quick-triage 分流' ($winBackupSkill.Contains('ops-win-quick-triage'))
  $winBackupSection9 = [regex]::Match($winBackupSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winBackupMisjudgments = [regex]::Matches($winBackupSection9, '(?m)^\d+\. ').Count
  Check 'Windows 备份与恢复常见误判恰为 24 条' ($winBackupMisjudgments -eq 24) ("实际 {0} 条" -f $winBackupMisjudgments)
}

# ── 5e10. Linux 安全审计测试矩阵（Ubuntu 24.04.3 Server） ───────────────────
$linuxSecDocPath = Join-Path $BundleRoot 'docs\linux-security-audit-test-matrix.md'
$linuxSecSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-security-audit\SKILL.md'
Check 'docs/linux-security-audit-test-matrix.md 存在' (Test-Path $linuxSecDocPath) $linuxSecDocPath
if (Test-Path $linuxSecDocPath) {
  $linuxSecDoc = [IO.File]::ReadAllText($linuxSecDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 安全审计测试矩阵 ≥ 12000 B' ((Get-Item $linuxSecDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $linuxSecDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'sudoers', 'SSH', 'ufw', 'nftables', 'SELinux', 'AppArmor',
      'auditd', 'G0–G8', 'T01–T13', '8 个统一状态', 'L0–L4', '三道闸门', '带外控制台',
      '延时回滚', 'VM 快照', '回滚', '复验', '24 条', '工具缺失', '无权限', '不适用',
      '未检查', '超时或部分完成', '<redacted>', 'T01', 'T12', 'T13', 'pre-linux-security-audit',
      '恢复', '脱敏', '未执行', 'ss -lntup', 'sshd -T', 'lastb',
      '非 systemd', 'ops-linux-package-manager', '静态设计'
  )) {
    Check ("Linux 安全审计测试矩阵含「{0}」" -f $n) ($linuxSecDoc.Contains($n))
  }
}
if (Test-Path $linuxSecSkillPath) {
  $linuxSecSkill = [IO.File]::ReadAllText($linuxSecSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 安全审计 SKILL 引用独立测试矩阵' ($linuxSecSkill.Contains('docs/linux-security-audit-test-matrix.md'))
  Check 'Linux 安全审计 SKILL 含 pre-linux-security-audit 快照标识' ($linuxSecSkill.Contains('pre-linux-security-audit'))
  Check 'Linux 安全审计 SKILL 含只读边界' ($linuxSecSkill.Contains('不自动封禁账户'))
  Check 'Linux 安全审计 SKILL 含 ops-linux-quick-triage 分流' ($linuxSecSkill.Contains('ops-linux-quick-triage'))
  $linuxSecSection9 = [regex]::Match($linuxSecSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $linuxSecMisjudgments = [regex]::Matches($linuxSecSection9, '(?m)^\d+\. ').Count
  Check 'Linux 安全审计常见误判恰为 24 条' ($linuxSecMisjudgments -eq 24) ("实际 {0} 条" -f $linuxSecMisjudgments)
  Check 'Linux 安全审计含非 systemd 边界与 RHEL/SUSE 补丁交接' ($linuxSecSkill.Contains('非 systemd 边界') -and $linuxSecSkill.Contains('RHEL/SUSE 的补丁明细') -and $linuxSecSkill.Contains('ops-linux-package-manager'))
}

# ── 5e11. Windows Server 故障转移群集排障测试矩阵（Windows Server 2022/2025） ─
$winClusterDocPath = Join-Path $BundleRoot 'docs\win-cluster-triage-test-matrix.md'
$winClusterSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-cluster-triage\SKILL.md'
Check 'docs/win-cluster-triage-test-matrix.md 存在' (Test-Path $winClusterDocPath) $winClusterDocPath
if (Test-Path $winClusterDocPath) {
  $winClusterDoc = [IO.File]::ReadAllText($winClusterDocPath, [Text.Encoding]::UTF8)
  Check 'Windows Server 故障转移群集排障测试矩阵 ≥ 12000 B' ((Get-Item $winClusterDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winClusterDocPath).Length)
  foreach ($n in @(
      'Windows Server 2022/2025', 'Server Core', 'Desktop Experience', 'WSFC', 'Quorum', '见证', '群集网络', '群集角色', '依赖', 'CSV',
      'Get-ClusterNode', 'Get-ClusterQuorum', 'Get-ClusterGroup', 'Get-ClusterResource',
      'G0–G8', 'T01–T12', '8 个统一状态', 'L0–L4', '三道闸门', '带外控制台', '延时回滚', '快照', '回滚', '复验',
      '24 条', '工具缺失', '无权限', '不适用', '未检查', '超时或部分完成', '<redacted>',
      'T01', 'T12', 'pre-win-cluster-triage', '恢复', '脱敏', '未执行',
      'Hyper-V', 'SQL Server', 'Exchange'
  )) {
    Check ("Windows Server 故障转移群集排障测试矩阵含「{0}」" -f $n) ($winClusterDoc.Contains($n))
  }
}
if (Test-Path $winClusterSkillPath) {
  $winClusterSkill = [IO.File]::ReadAllText($winClusterSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows Server 故障转移群集排障 SKILL 引用独立测试矩阵' ($winClusterSkill.Contains('docs/win-cluster-triage-test-matrix.md'))
  Check 'Windows Server 故障转移群集排障 SKILL 含 pre-win-cluster-triage 快照标识' ($winClusterSkill.Contains('pre-win-cluster-triage'))
  Check 'Windows Server 故障转移群集排障 SKILL 含 ops-win-quick-triage 分流' ($winClusterSkill.Contains('ops-win-quick-triage'))
  Check 'Windows Server 故障转移群集排障 SKILL 含 VM 快照措辞' ($winClusterSkill.Contains('VM 快照'))
  $winClusterSection9 = [regex]::Match($winClusterSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winClusterMisjudgments = [regex]::Matches($winClusterSection9, '(?m)^\d+\. ').Count
  Check 'Windows Server 故障转移群集排障常见误判恰为 24 条' ($winClusterMisjudgments -eq 24) ("实际 {0} 条" -f $winClusterMisjudgments)
}

# ── 5e12. Linux 备份与恢复测试矩阵（Ubuntu 24.04.3 Server） ─────────────────
$linuxBackupDocPath = Join-Path $BundleRoot 'docs\linux-backup-recovery-test-matrix.md'
$linuxBackupSkillPath = Join-Path $BundleRoot 'OPSskill\linux\ops-linux-backup-recovery\SKILL.md'
Check 'docs/linux-backup-recovery-test-matrix.md 存在' (Test-Path $linuxBackupDocPath) $linuxBackupDocPath
if (Test-Path $linuxBackupDocPath) {
  $linuxBackupDoc = [IO.File]::ReadAllText($linuxBackupDocPath, [Text.Encoding]::UTF8)
  Check 'Linux 备份与恢复测试矩阵 ≥ 12000 B' ((Get-Item $linuxBackupDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $linuxBackupDocPath).Length)
  foreach ($n in @(
      'Ubuntu 24.04.3 Server', 'ubuntu-24.04.3-live-server-amd64.iso', 'RHEL', 'SUSE',
      'rsync', 'tar', 'restic', 'borg', 'duplicity', 'LVM', 'btrfs', 'ZFS', '快照', '备份', '保留', '恢复',
      'G0–G8', 'T01–T13', '8 个统一状态', 'L0–L4', '三道闸门', '带外控制台', '延时回滚', '回滚', '复验',
      '24 条', '工具缺失', '无权限', '不适用', '未检查', '超时或部分完成', '<redacted>',
      'T01', 'T12', 'T13', 'pre-linux-backup-recovery', '恢复', '脱敏', '未执行',
      '非 systemd', '2026-12-25'
  )) {
    Check ("Linux 备份与恢复测试矩阵含「{0}」" -f $n) ($linuxBackupDoc.Contains($n))
  }
}
if (Test-Path $linuxBackupSkillPath) {
  $linuxBackupSkill = [IO.File]::ReadAllText($linuxBackupSkillPath, [Text.Encoding]::UTF8)
  Check 'Linux 备份与恢复 SKILL 引用独立测试矩阵' ($linuxBackupSkill.Contains('docs/linux-backup-recovery-test-matrix.md'))
  Check 'Linux 备份与恢复 SKILL 含 pre-linux-backup-recovery 快照标识' ($linuxBackupSkill.Contains('pre-linux-backup-recovery'))
  Check 'Linux 备份与恢复 SKILL 含 ops-linux-quick-triage 分流' ($linuxBackupSkill.Contains('ops-linux-quick-triage'))
  Check 'Linux 备份与恢复 SKILL 含 VM 快照措辞' ($linuxBackupSkill.Contains('VM 快照'))
  $linuxBackupSection9 = [regex]::Match($linuxBackupSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $linuxBackupMisjudgments = [regex]::Matches($linuxBackupSection9, '(?m)^\d+\. ').Count
  Check 'Linux 备份与恢复常见误判恰为 24 条' ($linuxBackupMisjudgments -eq 24) ("实际 {0} 条" -f $linuxBackupMisjudgments)
}

# ── 5e13. Windows Server Hyper-V 排障测试矩阵（Windows Server 2022/2025） ───
$winHyperVDocPath = Join-Path $BundleRoot 'docs\win-hyperv-triage-test-matrix.md'
$winHyperVSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-hyperv-triage\SKILL.md'
Check 'docs/win-hyperv-triage-test-matrix.md 存在' (Test-Path $winHyperVDocPath) $winHyperVDocPath
if (Test-Path $winHyperVDocPath) {
  $winHyperVDoc = [IO.File]::ReadAllText($winHyperVDocPath, [Text.Encoding]::UTF8)
  Check 'Windows Server Hyper-V 排障测试矩阵 ≥ 12000 B' ((Get-Item $winHyperVDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winHyperVDocPath).Length)
  foreach ($n in @(
      'Windows Server 2022/2025', 'Server Core', 'Desktop Experience', 'Hyper-V', 'vmms', 'vmcompute',
      'VHDX', 'AVHDX', 'vSwitch', 'Get-VM', 'Get-VHD', 'Get-VMSwitch', 'Get-VMNetworkAdapter',
      'Heartbeat', 'Integration Services', 'G0–G8', 'T01–T12', '8 个统一状态', 'L0–L4', '三道闸门',
      '带外控制台', '延时回滚', '快照', '回滚', '复验', '24 条', '工具缺失', '无权限', '不适用',
      '未检查', '超时或部分完成', '<redacted>', 'T01', 'T12', 'pre-win-hyperv-triage', '未执行'
  )) {
    Check ("Windows Server Hyper-V 排障测试矩阵含「{0}」" -f $n) ($winHyperVDoc.Contains($n))
  }
}
if (Test-Path $winHyperVSkillPath) {
  $winHyperVSkill = [IO.File]::ReadAllText($winHyperVSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows Server Hyper-V 排障 SKILL 引用独立测试矩阵' ($winHyperVSkill.Contains('docs/win-hyperv-triage-test-matrix.md'))
  Check 'Windows Server Hyper-V 排障 SKILL 含 pre-win-hyperv-triage 快照标识' ($winHyperVSkill.Contains('pre-win-hyperv-triage'))
  Check 'Windows Server Hyper-V 排障 SKILL 含 ops-win-quick-triage 分流' ($winHyperVSkill.Contains('ops-win-quick-triage'))
  Check 'Windows Server Hyper-V 排障 SKILL 含 VM 快照措辞' ($winHyperVSkill.Contains('VM 快照'))
  $winHyperVSection9 = [regex]::Match($winHyperVSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winHyperVMisjudgments = [regex]::Matches($winHyperVSection9, '(?m)^\d+\. ').Count
  Check 'Windows Server Hyper-V 排障常见误判恰为 24 条' ($winHyperVMisjudgments -eq 24) ("实际 {0} 条" -f $winHyperVMisjudgments)
}

# ── 5f. Windows 服务管理测试矩阵（Windows 10/11 / Server 2022/2025 隔离 VM） ─
$winSvcDocPath = Join-Path $BundleRoot 'docs\win-service-manager-test-matrix.md'
$winSvcSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-service-manager\SKILL.md'
Check 'docs/win-service-manager-test-matrix.md 存在' (Test-Path $winSvcDocPath) $winSvcDocPath
if (Test-Path $winSvcDocPath) {
  $winSvcDoc = [IO.File]::ReadAllText($winSvcDocPath, [Text.Encoding]::UTF8)
  Check 'Windows 服务管理测试矩阵 ≥ 12000 B' ((Get-Item $winSvcDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winSvcDocPath).Length)
  foreach ($n in @(
      'Windows 10/11', 'G0–G8', 'T01–T12', '8 个统一状态', 'L0–L4', '三道闸门',
      '带外控制台', '快照', '回滚', '复验', '27 条误判', '工具缺失', '无权限',
      '不适用', '未检查', '超时或部分完成', '<redacted>', 'T01', 'T12',
      'pre-win-service-', '恢复', '脱敏'
  )) {
    Check ("Windows 服务管理测试矩阵含「{0}」" -f $n) ($winSvcDoc.Contains($n))
  }
}
if (Test-Path $winSvcSkillPath) {
  $winSvcSkill = [IO.File]::ReadAllText($winSvcSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows 服务管理 SKILL 引用独立测试矩阵' ($winSvcSkill.Contains('docs/win-service-manager-test-matrix.md'))
  $winSvcSection9 = [regex]::Match($winSvcSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winSvcMisjudgments = [regex]::Matches($winSvcSection9, '(?m)^\d+\. ').Count
  Check 'Windows 服务管理常见误判恰为 27 条' ($winSvcMisjudgments -eq 27) ("实际 {0} 条" -f $winSvcMisjudgments)
}

# ── 5g. Windows 更新急救测试矩阵（Windows 10/11；Server 未覆盖） ─────────────
$winUpdateDocPath = Join-Path $BundleRoot 'docs\win-update-rescue-test-matrix.md'
$winUpdateSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-update-rescue\SKILL.md'
Check 'docs/win-update-rescue-test-matrix.md 存在' (Test-Path $winUpdateDocPath) $winUpdateDocPath
if (Test-Path $winUpdateDocPath) {
  $winUpdateDoc = [IO.File]::ReadAllText($winUpdateDocPath, [Text.Encoding]::UTF8)
  Check 'Windows 更新急救测试矩阵 ≥ 12000 B' ((Get-Item $winUpdateDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winUpdateDocPath).Length)
  foreach ($n in @(
      'Windows 10/11', 'T01–T12', '8 个统一状态', 'L0–L4', '三道闸门',
      '带外控制台', '快照', '回滚', '复验', '工具缺失', '无权限',
      '不适用', '未检查', '超时或部分完成', '<redacted>', 'T01', 'T12',
      'pre-win-update-rescue', '恢复', '脱敏', 'Server 2022/2025', '未覆盖'
  )) {
    Check ("Windows 更新急救测试矩阵含「{0}」" -f $n) ($winUpdateDoc.Contains($n))
  }
}
if (Test-Path $winUpdateSkillPath) {
  $winUpdateSkill = [IO.File]::ReadAllText($winUpdateSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows 更新急救 SKILL 引用独立测试矩阵' ($winUpdateSkill.Contains('docs/win-update-rescue-test-matrix.md'))
  $winUpdateSection9 = [regex]::Match($winUpdateSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winUpdateMisjudgments = [regex]::Matches($winUpdateSection9, '(?m)^\d+\. ').Count
  Check 'Windows 更新急救常见误判恰为 17 条' ($winUpdateMisjudgments -eq 17) ("实际 {0} 条" -f $winUpdateMisjudgments)
}

# ── 5h. Windows 安全审计测试矩阵（Windows 10/11；Server 未覆盖） ─────────────
$winSecurityDocPath = Join-Path $BundleRoot 'docs\win-security-audit-test-matrix.md'
$winSecuritySkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-security-audit\SKILL.md'
Check 'docs/win-security-audit-test-matrix.md 存在' (Test-Path $winSecurityDocPath) $winSecurityDocPath
if (Test-Path $winSecurityDocPath) {
  $winSecurityDoc = [IO.File]::ReadAllText($winSecurityDocPath, [Text.Encoding]::UTF8)
  Check 'Windows 安全审计测试矩阵 ≥ 12000 B' ((Get-Item $winSecurityDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winSecurityDocPath).Length)
  foreach ($n in @(
      'Windows 10/11', 'T01–T12', '8 个统一状态', 'L0–L4', '三道闸门',
      '带外控制台', '快照', '回滚', '复验', '工具缺失', '无权限',
      '不适用', '未检查', '超时或部分完成', '<redacted>', 'T01', 'T12',
      'pre-win-security-audit', '恢复', '脱敏', 'Server 2022/2025', '未覆盖',
      'Windows 11 未实测', 'W-03 已动态执行（管理员、PS5.1，Session 0），部分完成、未全量 PASS'
  )) {
    Check ("Windows 安全审计测试矩阵含「{0}」" -f $n) ($winSecurityDoc.Contains($n))
  }
}
if (Test-Path $winSecuritySkillPath) {
  $winSecuritySkill = [IO.File]::ReadAllText($winSecuritySkillPath, [Text.Encoding]::UTF8)
  Check 'Windows 安全审计 SKILL 引用独立测试矩阵' ($winSecuritySkill.Contains('docs/win-security-audit-test-matrix.md'))
  $winSecuritySection9 = [regex]::Match($winSecuritySkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winSecurityMisjudgments = [regex]::Matches($winSecuritySection9, '(?m)^\d+\. ').Count
  Check 'Windows 安全审计常见误判恰为 24 条' ($winSecurityMisjudgments -eq 24) ("实际 {0} 条" -f $winSecurityMisjudgments)
  $winSecuritySection11 = [regex]::Match($winSecuritySkill, '(?ms)^## 11\..*?(?=^## 12\.)').Value
  Check 'Windows 安全审计 §11 交接共享与 ACL 凭据冲突深挖' ($winSecuritySection11.Contains('ops-win-share-acl'))
  Check 'Windows 安全审计 §11 交接进程/性能/存储/计划任务 manager 深挖' ($winSecuritySection11.Contains('ops-win-process-manager') -and $winSecuritySection11.Contains('ops-win-perf-triage') -and $winSecuritySection11.Contains('ops-win-storage-manager') -and $winSecuritySection11.Contains('ops-win-scheduler'))
}

# ── 5i. Windows 共享与 ACL 测试矩阵（Windows 10/11；Server 未覆盖） ─────────
$winShareAclDocPath = Join-Path $BundleRoot 'docs\win-share-acl-test-matrix.md'
$winShareAclSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-share-acl\SKILL.md'
Check 'docs/win-share-acl-test-matrix.md 存在' (Test-Path $winShareAclDocPath) $winShareAclDocPath
if (Test-Path $winShareAclDocPath) {
  $winShareAclDoc = [IO.File]::ReadAllText($winShareAclDocPath, [Text.Encoding]::UTF8)
  Check 'Windows 共享与 ACL 测试矩阵 ≥ 12000 B' ((Get-Item $winShareAclDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winShareAclDocPath).Length)
  foreach ($n in @(
      'Windows 10/11', 'T01–T14', '8 个统一状态', 'L0–L4', '三道闸门',
      '带外控制台', '快照', '回滚', '复验', '工具缺失', '无权限',
      '不适用', '未检查', '超时或部分完成', '<redacted>', 'T01', 'T14',
      'pre-win-share-acl', '恢复', '脱敏', 'Server 2022/2025', '未覆盖',
      'Windows 11 未实测', 'W-04 已动态执行（管理员、PS5.1，Session 0），部分完成、未全量 PASS；P0 阻塞缺陷 DEF-W04-01 已于 2026-12-25 在 Windows 10 隔离 VM 按修复后 allowlist 复测通过（G1–G4/T02–T05）；整体仍未全量 PASS', 'pre-win-update-rescue',
      'T13', 'T14', 'G4.5', 'Get-SmbConnection', 'cmdkey /list', '凭据冲突'
  )) {
    Check ("Windows 共享与 ACL 测试矩阵含「{0}」" -f $n) ($winShareAclDoc.Contains($n))
  }
}
if (Test-Path $winShareAclSkillPath) {
  $winShareAclSkill = [IO.File]::ReadAllText($winShareAclSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows 共享与 ACL SKILL 引用独立测试矩阵' ($winShareAclSkill.Contains('docs/win-share-acl-test-matrix.md'))
  $winShareAclSection9 = [regex]::Match($winShareAclSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winShareAclMisjudgments = [regex]::Matches($winShareAclSection9, '(?m)^\d+\. ').Count
  Check 'Windows 共享与 ACL 常见误判恰为 28 条' ($winShareAclMisjudgments -eq 28) ("实际 {0} 条" -f $winShareAclMisjudgments)
  $winHostTriageSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-host-triage\SKILL.md'
  if (Test-Path $winHostTriageSkillPath) {
    $winHostTriageSkill = [IO.File]::ReadAllText($winHostTriageSkillPath, [Text.Encoding]::UTF8)
    $winHostD14 = [regex]::Match($winHostTriageSkill, '(?ms)^## D14\b.*?(?=^## )').Value
    Check 'Windows 主机分诊 D14 交接共享与 ACL 凭据冲突深挖' ($winHostD14.Contains('ops-win-share-acl') -and $winHostD14.Contains('ops-win-security-audit'))
    $winHostD3 = [regex]::Match($winHostTriageSkill, '(?ms)^## D3\b.*?(?=^## )').Value
    $winHostD5 = [regex]::Match($winHostTriageSkill, '(?ms)^## D5\b.*?(?=^## )').Value
    $winHostD6 = [regex]::Match($winHostTriageSkill, '(?ms)^## D6\b.*?(?=^## )').Value
    $winHostD10 = [regex]::Match($winHostTriageSkill, '(?ms)^## D10\b.*?(?=^## )').Value
    Check 'Windows 主机分诊 D3/D5/D6/D10 交接对应 manager 深挖' ($winHostD3.Contains('ops-win-process-manager') -and $winHostD5.Contains('ops-win-storage-manager') -and $winHostD6.Contains('ops-win-perf-triage') -and $winHostD10.Contains('ops-win-scheduler'))
    Check 'Windows 主机分诊 D10 Get-ScheduledTaskInfo 显式使用 TaskPath' ($winHostD10.Contains('Get-ScheduledTaskInfo -TaskName TASK_NAME -TaskPath TASK_PATH'))
    Check 'Windows 主机分诊 D10 Arguments 不原样输出' ($winHostD10.Contains("@{n='Args';e={'<redacted>'}}") -and (-not $winHostD10.Contains('$_.Actions.Arguments')))
  }
}

# ── 5j. Windows 进程管家测试矩阵（Windows 10/11；Server 未覆盖） ─────────────
$winProcDocPath = Join-Path $BundleRoot 'docs\win-process-manager-test-matrix.md'
$winProcSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-process-manager\SKILL.md'
Check 'docs/win-process-manager-test-matrix.md 存在' (Test-Path $winProcDocPath) $winProcDocPath
if (Test-Path $winProcDocPath) {
  $winProcDoc = [IO.File]::ReadAllText($winProcDocPath, [Text.Encoding]::UTF8)
  Check 'Windows 进程管家测试矩阵 ≥ 12000 B' ((Get-Item $winProcDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winProcDocPath).Length)
  foreach ($n in @(
      'Windows 10/11', 'T01–T13', '8 个统一状态', 'L0–L4', '三道闸门',
      '带外控制台', '快照', '回滚', '复验', '工具缺失', '无权限',
      '不适用', '未检查', '超时或部分完成', '<redacted>', 'T01', 'T12', 'T13',
      'pre-win-process-manager', '恢复', '脱敏', 'Server 2022/2025', '未覆盖',
      'Windows 11 未实测', 'W-02 已动态执行（管理员、PS5.1，Session 0），部分完成、未全量 PASS', 'pre-win-update-rescue',
      '句柄', '等待链', '异常进程交接'
  )) {
    Check ("Windows 进程管家测试矩阵含「{0}」" -f $n) ($winProcDoc.Contains($n))
  }
}
if (Test-Path $winProcSkillPath) {
  $winProcSkill = [IO.File]::ReadAllText($winProcSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows 进程管家 SKILL 引用独立测试矩阵' ($winProcSkill.Contains('docs/win-process-manager-test-matrix.md'))
  $winProcSection9 = [regex]::Match($winProcSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winProcMisjudgments = [regex]::Matches($winProcSection9, '(?m)^\d+\. ').Count
  Check 'Windows 进程管家常见误判恰为 24 条' ($winProcMisjudgments -eq 24) ("实际 {0} 条" -f $winProcMisjudgments)
  Check 'Windows 进程管家补强句柄/等待链盲区与异常进程交接' ($winProcSkill.Contains('工具盲区口径') -and $winProcSkill.Contains('异常进程交接'))
  Check 'Windows 进程管家引用 T01–T13 测试矩阵' ($winProcSkill.Contains('T01–T13'))
}

# ── 5k. Windows 计划任务管家测试矩阵（Windows 10/11；Server 未覆盖） ─────────
$winSchedulerDocPath = Join-Path $BundleRoot 'docs\win-scheduler-test-matrix.md'
$winSchedulerSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-scheduler\SKILL.md'
Check 'docs/win-scheduler-test-matrix.md 存在' (Test-Path $winSchedulerDocPath) $winSchedulerDocPath
if (Test-Path $winSchedulerDocPath) {
  $winSchedulerDoc = [IO.File]::ReadAllText($winSchedulerDocPath, [Text.Encoding]::UTF8)
  Check 'Windows 计划任务管家测试矩阵 ≥ 12000 B' ((Get-Item $winSchedulerDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winSchedulerDocPath).Length)
  foreach ($n in @(
      'Windows 10/11', 'T01–T14', '8 个统一状态', 'L0–L4', '三道闸门',
      '带外控制台', '快照', '回滚', '复验', '工具缺失', '无权限',
      '不适用', '未检查', '超时或部分完成', '<redacted>', 'T01', 'T12', 'T13', 'T14',
      'pre-win-scheduler', '恢复', '脱敏', 'Server 2022/2025', '未覆盖',
      'Windows 11 未实测', 'W-05 已动态执行（管理员、PS5.1，Session 0），部分完成、未全量 PASS', 'pre-win-update-rescue',
      '本地账户/SID', '事件端过滤'
  )) {
    Check ("Windows 计划任务管家测试矩阵含「{0}」" -f $n) ($winSchedulerDoc.Contains($n))
  }
}
if (Test-Path $winSchedulerSkillPath) {
  $winSchedulerSkill = [IO.File]::ReadAllText($winSchedulerSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows 计划任务管家 SKILL 引用独立测试矩阵' ($winSchedulerSkill.Contains('docs/win-scheduler-test-matrix.md'))
  $winSchedulerSection9 = [regex]::Match($winSchedulerSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winSchedulerMisjudgments = [regex]::Matches($winSchedulerSection9, '(?m)^\d+\. ').Count
  Check 'Windows 计划任务管家常见误判恰为 24 条' ($winSchedulerMisjudgments -eq 24) ("实际 {0} 条" -f $winSchedulerMisjudgments)
  Check 'Windows 计划任务管家补强本地账户/SID 与任务过滤事件' ($winSchedulerSkill.Contains('Get-LocalUser') -and $winSchedulerSkill.Contains('Win32_UserAccount') -and $winSchedulerSkill.Contains('FilterXPath') -and $winSchedulerSkill.Contains('System 通道'))
  Check 'Windows 计划任务管家引用 T01–T14 测试矩阵' ($winSchedulerSkill.Contains('T01–T14'))
}

# ── 5l. Windows 存储管理测试矩阵（Windows 10/11；Server 未覆盖） ───────────
$winStorageDocPath = Join-Path $BundleRoot 'docs\win-storage-manager-test-matrix.md'
$winStorageSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-storage-manager\SKILL.md'
Check 'docs/win-storage-manager-test-matrix.md 存在' (Test-Path $winStorageDocPath) $winStorageDocPath
if (Test-Path $winStorageDocPath) {
  $winStorageDoc = [IO.File]::ReadAllText($winStorageDocPath, [Text.Encoding]::UTF8)
  Check 'Windows 存储管理测试矩阵 ≥ 12000 B' ((Get-Item $winStorageDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winStorageDocPath).Length)
  foreach ($n in @(
      'Windows 10/11', 'T01–T14', '8 个统一状态', 'L0–L4', '三道闸门',
      '带外控制台', '快照', '回滚', '复验', '工具缺失', '无权限',
      '不适用', '未检查', '超时或部分完成', '<redacted>', 'T01', 'T12', 'T13', 'T14',
      'pre-win-storage-manager', '恢复', '脱敏', 'Server 2022/2025', '未覆盖',
      'Windows 11 未实测', 'W-06 已动态执行（管理员、PS5.1，Session 0），部分完成、未全量 PASS', 'pre-win-update-rescue',
      'StorageSpaces', '坏道'
  )) {
    Check ("Windows 存储管理测试矩阵含「{0}」" -f $n) ($winStorageDoc.Contains($n))
  }
}
if (Test-Path $winStorageSkillPath) {
  $winStorageSkill = [IO.File]::ReadAllText($winStorageSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows 存储管理 SKILL 引用独立测试矩阵' ($winStorageSkill.Contains('docs/win-storage-manager-test-matrix.md'))
  $winStorageSection9 = [regex]::Match($winStorageSkill, '(?ms)^## 9\..*?(?=^## 10\.)').Value
  $winStorageMisjudgments = [regex]::Matches($winStorageSection9, '(?m)^\d+\. ').Count
  Check 'Windows 存储管理常见误判恰为 24 条' ($winStorageMisjudgments -eq 24) ("实际 {0} 条" -f $winStorageMisjudgments)
  Check 'Windows 存储管理补强事件端过滤与 Storage Spaces 通道' ($winStorageSkill.Contains('FilterXPath') -and $winStorageSkill.Contains('StorageSpaces-Driver/Operational'))
  Check 'Windows 存储管理明确坏道 L0 直接证据并引用 T01–T14' ($winStorageSkill.Contains('坏道 L0 直接证据口径') -and $winStorageSkill.Contains('T01–T14'))
}

# ── 5m. Windows 性能揪凶测试矩阵（Windows 10/11；Server 未覆盖） ─────────────
$winPerfDocPath = Join-Path $BundleRoot 'docs\win-perf-triage-test-matrix.md'
$winPerfSkillPath = Join-Path $BundleRoot 'OPSskill\win\ops-win-perf-triage\SKILL.md'
Check 'docs/win-perf-triage-test-matrix.md 存在' (Test-Path $winPerfDocPath) $winPerfDocPath
if (Test-Path $winPerfDocPath) {
  $winPerfDoc = [IO.File]::ReadAllText($winPerfDocPath, [Text.Encoding]::UTF8)
  Check 'Windows 性能揪凶测试矩阵 ≥ 12000 B' ((Get-Item $winPerfDocPath).Length -ge 12000) ("实际 {0} B" -f (Get-Item $winPerfDocPath).Length)
  foreach ($n in @(
      'Windows 10/11', 'T01–T12', 'W-01 已动态执行（管理员、PS5.1 + PS7.5），部分完成、未全量 PASS',
      'L0 只读', 'L1–L4', 'ops-win-process-manager', 'pre-win-perf-triage',
      'Server 2022/2025', '未覆盖', 'Windows 11 未实测', '脱敏', '恢复',
      '<redacted>', 'T01', 'T12'
  )) {
    Check ("Windows 性能揪凶测试矩阵含「{0}」" -f $n) ($winPerfDoc.Contains($n))
  }
}
if (Test-Path $winPerfSkillPath) {
  $winPerfSkill = [IO.File]::ReadAllText($winPerfSkillPath, [Text.Encoding]::UTF8)
  Check 'Windows 性能揪凶 SKILL 引用独立测试矩阵' ($winPerfSkill.Contains('docs/win-perf-triage-test-matrix.md'))
}

# ── 5b. 进程/服务溯源只读采集器 ────────────────────────────────────────────
$provPs1 = Join-Path $BundleRoot 'tools\win-provenance.ps1'
$provCs = Join-Path $BundleRoot 'tools\win-provenance-helper.cs'
Check 'tools\win-provenance.ps1 存在' (Test-Path $provPs1) $provPs1
Check 'tools\win-provenance-helper.cs 存在' (Test-Path $provCs) $provCs
if (Test-Path $provPs1) {
  $provText = [IO.File]::ReadAllText($provPs1, [Text.Encoding]::UTF8)
  Check '溯源脚本提供 All / Process / Service / Task 四种模式' ($provText.Contains("ValidateSet('All', 'Process', 'Service', 'Task')"))
  Check '溯源脚本按唯一路径去重并缓存验签' ($provText.Contains('function Get-SignatureCache') -and $provText.Contains('Get-AuthenticodeSignature'))
  Check '溯源脚本拆解 svchost / ServiceDll 与触发源' ($provText.Contains('svchost') -and $provText.Contains('ServiceDll') -and $provText.Contains('Schedule.Service'))
  Check '溯源脚本输出采样耗时与盲区并支持 -Quiet' ($provText.Contains('sampleSeconds') -and $provText.Contains('blindSpots') -and $provText.Contains('$Quiet'))
  Check '溯源脚本覆盖进程 L1–L5 / 服务 S1–S5 / 任务 T1–T5 分级' ($provText.Contains('L1') -and $provText.Contains('L5') -and $provText.Contains('S1') -and $provText.Contains('S5') -and $provText.Contains('T1') -and $provText.Contains('T5'))
  Check '溯源脚本含计划任务 XML 解析与 ComHandler 套壳拆解' ($provText.Contains('ParseTaskXmls') -and $provText.Contains('ComHandlerAction') -and $provText.Contains('taskGradeCounts'))
  Check '溯源脚本集中脱敏并覆盖对象、JSON 与 Markdown 输出' ($provText.Contains('function Protect-SensitiveText') -and $provText.Contains('function Test-SensitivePropertyName') -and $provText.Contains('function Protect-ReportStrings') -and $provText.Contains('Protect-ReportStrings $rawReport') -and $provText.Contains('Protect-ReportStrings $report') -and $provText.Contains('Protect-SensitiveText ($sb.ToString())'))
  $provMutators = '(?m)^\s*(Stop-Process|Start-Process|Stop-Service|Set-Service|Remove-Item|Remove-Service|Disable-ScheduledTask|Set-ItemProperty|New-ItemProperty)\b'
  $provHits = @([regex]::Matches($provText, $provMutators) | ForEach-Object { $_.Value.Trim() })
  Check '溯源脚本不含进程/服务/注册表/计划任务的写操作命令' ($provHits.Count -eq 0) ($provHits -join ', ')
}
if (Test-Path $provCs) {
  $provCsText = [IO.File]::ReadAllText($provCs, [Text.Encoding]::UTF8)
  Check 'C# 辅助含进程/网络快照与 WinVerifyTrust' ($provCsText.Contains('SnapshotProcesses') -and $provCsText.Contains('VerifyFile') -and $provCsText.Contains('WinVerifyTrust'))
  Check 'C# 辅助含计划任务 XML 解析器与 COM 服务器解析' ($provCsText.Contains('ParseTaskXmls') -and $provCsText.Contains('InprocServer32') -and $provCsText.Contains('LocalServer32'))
  $csMutators = 'TerminateProcess|Stop-Process|Stop-Service|Set-Service|Remove-Item|Set-ItemProperty|New-ItemProperty|Disable-ScheduledTask|\.Kill\('
  $csHits = @([regex]::Matches($provCsText, $csMutators) | ForEach-Object { $_.Value.Trim() })
  Check 'C# 辅助不含结束进程/改服务/删注册表/杀计划任务调用' ($csHits.Count -eq 0) ($csHits -join ', ')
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
Check '每个平台根下都有 SKILL.md（无一漏写）' (@(Get-ChildItem $opsSkillRoot -Recurse -Filter 'SKILL.md' -File -ErrorAction SilentlyContinue).Count -eq 40)
# ── 7. 与破甲（dsh-purge）共存的文档口径 ─────────────────────────────────
$readmePath = Join-Path $BundleRoot 'README.md'
Check 'README.md 存在' (Test-Path $readmePath) $readmePath
if (Test-Path $readmePath) {
  $readme = [IO.File]::ReadAllText($readmePath, [Text.Encoding]::UTF8)
  Check 'README 含 dsh-purge 共存说明' ($readme.Contains('dsh-purge'))
  Check 'README 含 excludePresets 配置片段' ($readme.Contains('excludePresets'))
}

# ── 8. 沟通深度四档（settings 契约 + 人设落地 + 文档） ─────────────────────
$depthJsonPath = Join-Path $BundleRoot 'settings\comm-depth.json'
$depthDocPath = Join-Path $BundleRoot 'docs\comm-depth.md'
$depthTierIds = @('level_1_weishi', 'level_2_shitu', 'level_3_yushu', 'level_4_tongxuan')
$depthTierLabels = @('未识', '识途', '驭术', '通玄')

Check 'settings/comm-depth.json 存在（沟通深度契约）' (Test-Path $depthJsonPath) $depthJsonPath
Check 'docs/comm-depth.md 存在（沟通深度说明）' (Test-Path $depthDocPath) $depthDocPath
Check 'package.json 的 files 收录 settings 目录' (@($pkg.files) -contains 'settings')
Check 'package.json 的 files 收录 docs 目录' (@($pkg.files) -contains 'docs')

if (Test-Path $depthJsonPath) {
  $depthJson = $null
  try { $depthJson = [IO.File]::ReadAllText($depthJsonPath, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { $depthJson = $null }
  Check 'comm-depth.json 可解析为 JSON' ($null -ne $depthJson)
  if ($null -ne $depthJson) {
    Check 'comm-depth.json 的 schemaVersion 为 1' ($depthJson.schemaVersion -eq 1) ([string]$depthJson.schemaVersion)
    Check 'comm-depth.json 的设置行是 ops-prefs' ($depthJson.settingsRow -eq 'ops-prefs') ([string]$depthJson.settingsRow)
    Check 'comm-depth.json 的设置字段是 communicationLevel' ($depthJson.settingsField -eq 'communicationLevel') ([string]$depthJson.settingsField)
    Check 'comm-depth.json 不再声明旧键回退' ($null -eq $depthJson.legacyKeys) ([string]$depthJson.legacyKeys)
    Check 'comm-depth.json 默认档位为 level_1_weishi' ($depthJson.defaultTier -eq 'level_1_weishi') ([string]$depthJson.defaultTier)
    Check 'comm-depth.json 读取优先级含 default 兜底' ((@($depthJson.resolutionOrder) -join ',') -eq 'turn_override,session_override,settings,default') (@($depthJson.resolutionOrder) -join ',')

    $depthTiers = @($depthJson.tiers)
    Check 'comm-depth.json 恰好定义四档' ($depthTiers.Count -eq 4) ([string]$depthTiers.Count)
    $depthIds = @($depthTiers | ForEach-Object { $_.id })
    Check 'comm-depth.json 四档 id 齐全且顺序正确' (($depthIds -join ',') -eq ($depthTierIds -join ',')) ($depthIds -join ',')
    $depthLabels = @($depthTiers | ForEach-Object { $_.label })
    Check 'comm-depth.json 四档中文名齐全且顺序正确' (($depthLabels -join '/') -eq ($depthTierLabels -join '/')) ($depthLabels -join '/')
    $depthDefaults = @($depthTiers | Where-Object { $_.default -eq $true })
    Check 'comm-depth.json 仅「未识」标记为默认档' ($depthDefaults.Count -eq 1 -and $depthDefaults[0].id -eq 'level_1_weishi')
    Check 'comm-depth.json 四档都有 uiIntro 文案' (@($depthTiers | Where-Object { [string]::IsNullOrWhiteSpace($_.uiIntro) }).Count -eq 0)
    Check 'comm-depth.json 未识档文案点明许愿式提示词' ([string]$depthTiers[0].uiIntro).Contains('许愿式提示词')
    Check 'comm-depth.json 通玄档文案点明不堆砌黑话' ([string]$depthTiers[3].uiIntro).Contains('不刻意堆砌生僻黑话')
    Check 'comm-depth.json 四档都有执行策略（各 ≥2 条）' (@($depthTiers | Where-Object { @($_.strategy).Count -lt 2 }).Count -eq 0)
    Check 'comm-depth.json 四档都有切换口令' (@($depthTiers | Where-Object { @($_.switchPhrases).Count -lt 1 }).Count -eq 0)

    $depthWish = $depthJson.wishPromptPolicy
    Check 'comm-depth.json 定义许愿式收敛策略（2~4 个选项）' ($null -ne $depthWish -and ([string]$depthWish.requiredAction).Contains('2~4'))
    Check 'comm-depth.json 许愿式选项保留「不确定 / 都不是」出口' ((@($depthWish.optionRules) -join ' ').Contains('不确定 / 都不是'))
    Check 'comm-depth.json 声明低档不减免校验' (([string]$depthJson.guardInheritance.statement).Contains('三道闸门') -and (@($depthJson.guardInheritance.invariants) -join ' ').Contains('低档不减免校验'))
    Check 'comm-depth.json 预留 opsPreset.onboarding.completed 键' ($null -ne $depthJson.reservedKeys.'opsPreset.onboarding.completed')
  }
}

$depthPatchNeedles = @(
  '沟通深度四档（只改表达方式，不改安全闸门）',
  '设置行 `ops-prefs` 的 `communicationLevel`',
  'level_1_weishi', 'level_2_shitu', 'level_3_yushu', 'level_4_tongxuan',
  '档位一 · 未识', '档位二 · 识途', '档位三 · 驭术', '档位四 · 通玄',
  '许愿式提示词收敛',
  '1 组 2~4 个大白话现象/目标选择题',
  '一次只推进一步',
  '不确定 / 都不是',
  '不拿提问代替取证',
  '生效顺序（从高到低）',
  '口头切换只对当前会话有效、不改设置',
  '兜底',
  '说人话', '上重点'
)
$depthPatchMissing = @($depthPatchNeedles | Where-Object { -not $patch.Contains($_) })
Check 'persona.prefix 落地四档定义与许愿式收敛' ($depthPatchMissing.Count -eq 0) (($depthPatchMissing | Select-Object -First 6) -join ' | ')
Check 'persona.suffix 声明四档不削弱三道闸门' ($patch.Contains('低档不减免校验，高档不跳过授权'))

if (Test-Path $depthDocPath) {
  $depthDoc = [IO.File]::ReadAllText($depthDocPath, [Text.Encoding]::UTF8)
  $depthDocNeedles = @($depthTierIds) + @($depthTierLabels) + @('ops-prefs', 'communicationLevel', '旧键回退', '许愿式', '选择题', '不写设置', '三道闸门', '阶段二')
  $depthDocMissing = @($depthDocNeedles | Where-Object { -not $depthDoc.Contains($_) })
  Check 'docs/comm-depth.md 覆盖四档 id / 中文名 / 契约键名 / 收敛与闸门口径' ($depthDocMissing.Count -eq 0) (($depthDocMissing | Select-Object -First 6) -join ' | ')
}

# ── 8.5 首次加载声明弹窗与插件设置持久化（阶段二） ─────────────────────────
$prefsJsPath = Join-Path $BundleRoot 'lib\prefs.js'
$firstRunJsonPath = Join-Path $BundleRoot 'settings\first-run.json'
$firstRunDocPath = Join-Path $BundleRoot 'docs\first-run.md'
$versionMatch = $null

Check 'lib/prefs.js 存在（插件设置行实现）' (Test-Path $prefsJsPath) $prefsJsPath
Check 'settings/first-run.json 存在（声明卡文案契约）' (Test-Path $firstRunJsonPath) $firstRunJsonPath
Check 'docs/first-run.md 存在（首次引导说明）' (Test-Path $firstRunDocPath) $firstRunDocPath
Check 'package.json 的 files 收录 lib 目录（漏了就等于安装副本没有设置行）' ($pkgFiles -contains 'lib') (($pkgFiles -join ','))

if (Test-Path $prefsJsPath) {
  $prefsJs = [IO.File]::ReadAllText($prefsJsPath, [Text.Encoding]::UTF8)
  # 设置键就是契约：五个键全部 volatile，否则不出现在插件设置表单里，写完也不生效。
  $prefsKeys = @('communicationLevel', 'hasAcceptedFirstRunNotice', 'disclaimerAcceptedVersion', 'acceptedLevelLabel', 'acceptedAt')
  $prefsKeyMissing = @($prefsKeys | Where-Object { -not $prefsJs.Contains($_) })
  Check 'lib/prefs.js 声明五个设置键' ($prefsKeyMissing.Count -eq 0) ($prefsKeyMissing -join ', ')
  $volatileCount = ([regex]::Matches($prefsJs, '\.volatile\(\)')).Count
  Check 'lib/prefs.js 五个设置键都是 volatile（设置表单只显示 volatile 字段）' ($volatileCount -ge 5) ([string]$volatileCount)
  Check 'lib/prefs.js 默认档位兜底为 level_1_weishi' ($prefsJs.Contains("DEFAULT_LEVEL = 'level_1_weishi'"))
  $prefsLevelMissing = @($depthTierIds | Where-Object { -not $prefsJs.Contains($_) })
  Check 'lib/prefs.js 内置四档 id（与 comm-depth.json 同名字段）' ($prefsLevelMissing.Count -eq 0) ($prefsLevelMissing -join ', ')
  $prefsLabelMissing = @($depthTierLabels | Where-Object { -not $prefsJs.Contains($_) })
  Check 'lib/prefs.js 内置四档中文名' ($prefsLabelMissing.Count -eq 0) ($prefsLabelMissing -join ', ')
  $prefsTools = @('ops_prefs_status', 'ops_first_run_notice', 'ops_prefs_accept', 'ops_prefs_reset')
  $prefsToolMissing = @($prefsTools | Where-Object { -not $prefsJs.Contains($_) })
  Check 'lib/prefs.js 注册四件工具（查状态 / 取声明卡 / 写入确认 / 重置引导）' ($prefsToolMissing.Count -eq 0) ($prefsToolMissing -join ', ')
  Check 'lib/prefs.js 经 configEditor 写回 profile patch（不自己读写磁盘配置）' `
    ($prefsJs.Contains("ctx.get('configEditor')") -and $prefsJs.Contains('.edit(entry,'))
  # ctx.tools 是受 inject 保护的服务：不声明 inject 会在 apply 里直接抛
  # 「cannot get property "tools" without inject」，插件行变 failed（插件页显示异常）。
  # configEditor 不能写进 inject（本版 cordis 的 inject 没有可选依赖语义，写进去没装
  # 配置编辑器的 profile 会卡在 pending），所以只能出现在 ctx.get 里。
  $injectMatch = [regex]::Match($prefsJs, "export const inject = \[([^\]]*)\]")
  $injectNames = if ($injectMatch.Success) { $injectMatch.Groups[1].Value.Trim(' ', "'", '"') } else { '' }
  Check 'lib/prefs.js 用数组声明 inject 且包含 tools' ($injectMatch.Success -and ($injectNames -split ',' | ForEach-Object { $_.Trim(' ', "'", '"') }) -contains 'tools') $injectNames
  $injectNoOptional = -not [regex]::IsMatch($prefsJs, 'required:\s*\[') -and -not $prefsJs.Contains('optional:')
  Check 'lib/prefs.js 的 inject 不写 required/optional 对象形式（本版 cordis 不支持）' $injectNoOptional
  Check 'lib/prefs.js 不直接用 ctx.tools 之外的无 inject 服务' (-not [regex]::IsMatch($prefsJs, 'ctx\.(?!tools\b|get\(|fiber\b|effect\b|on\b|logger\b|tools\b)[a-zA-Z]+\.'))
  Check 'lib/prefs.js 写不进去时给得出可读原因' ($prefsJs.Contains('设置无法保存'))
  $noLocalPath = -not ($prefsJs.Contains(('H:' + '\DSH')) -or $prefsJs.Contains(('C:' + '\Users\')) -or $prefsJs.Contains(('E:' + '\Deepseek')))
  Check 'lib/prefs.js 不硬编码本机路径（配置位置交给 configEditor）' $noLocalPath
  Check 'lib/prefs.js 不读写旧键（无 communicationDepth / legacyKeys）' (-not $prefsJs.Contains('communicationDepth') -and -not $prefsJs.Contains('legacyKeys'))
  # 声明改版后旧用户必须再看到一次弹窗：版本号要出现在文案契约里并参与比较。
  $versionMatch = [regex]::Match($prefsJs, 'DISCLAIMER_VERSION = (\d+)')
  Check 'lib/prefs.js 声明声明版本常量' $versionMatch.Success
  Check 'lib/prefs.js 用「已确认版本 < 当前版本」判定是否再弹窗' `
    ($prefsJs.Contains('acceptedVersion < DISCLAIMER_VERSION'))
}

if (Test-Path $firstRunJsonPath) {
  $firstRun = $null
  try { $firstRun = [IO.File]::ReadAllText($firstRunJsonPath, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { $firstRun = $null }
  Check 'first-run.json 可解析为 JSON' ($null -ne $firstRun)
  if ($null -ne $firstRun) {
    Check 'first-run.json 的 schemaVersion 为 1' ($firstRun.schemaVersion -eq 1) ([string]$firstRun.schemaVersion)
    Check 'first-run.json 的标题与要求逐字一致' ($firstRun.title -eq '欢迎使用运维模式预设（开源版）') ([string]$firstRun.title)
    Check 'first-run.json 声明 levelsSource 指向 comm-depth.json#tiers（档位文案单一来源）' `
      ($firstRun.levelsSource -eq 'comm-depth.json#tiers') ([string]$firstRun.levelsSource)
    $firstRunBlocks = @($firstRun.blocks | ForEach-Object { $_.id })
    Check 'first-run.json 含 depth / disclaimer / feedback 三区块' `
      (($firstRunBlocks -contains 'depth') -and ($firstRunBlocks -contains 'disclaimer') -and ($firstRunBlocks -contains 'feedback')) ($firstRunBlocks -join ',')
    $disclaimerItems = @($firstRun.blocks | Where-Object { $_.id -eq 'disclaimer' } | ForEach-Object { @($_.items) })
    Check 'first-run.json 的免责条款为四条（复核 / 脱敏 / AS-IS / 多用户）' ($disclaimerItems.Count -eq 4) ([string]$disclaimerItems.Count)
    $disclaimerIds = @($disclaimerItems | ForEach-Object { $_.id })
    $needDisclaimer = @('ai-review', 'privacy', 'as-is', 'multi-user')
    $missDisclaimer = @($needDisclaimer | Where-Object { $disclaimerIds -notcontains $_ })
    Check 'first-run.json 四条免责的 id 齐全' ($missDisclaimer.Count -eq 0) ($missDisclaimer -join ', ')
    $feedbackBody = [string](@($firstRun.blocks | Where-Object { $_.id -eq 'feedback' })[0].body)
    Check 'first-run.json 的反馈区块含作者邮箱与脱敏提醒' ($feedbackBody.Contains('xlixseek@gmail.com') -and $feedbackBody.Contains('脱敏'))
    Check 'first-run.json 底部提示与主按钮文案正确' `
      (($firstRun.footer.hint -eq '点击下方按钮即表示你已知悉上述使用与免责声明') -and ($firstRun.footer.confirmLabel -eq '确认并开始使用'))
    $persistFields = @($firstRun.persistence.fields)
    Check 'first-run.json 的 persistence 记满五个设置键' ($persistFields.Count -eq 5) ([string]$persistFields.Count)
    Check 'first-run.json 声明只弹一次（showOnce）' ($firstRun.persistence.showOnce -eq $true)
    Check 'first-run.json 写明设置页的重置入口' ([string]$firstRun.persistence.resetEntry).Contains('重置首次引导')
    Check 'first-run.json 的 rowId 与 patch 行 id 一致' ($firstRun.persistence.rowId -eq 'ops-prefs') ([string]$firstRun.persistence.rowId)
    if ($null -ne $versionMatch -and $versionMatch.Success) {
      Check 'first-run.json 的 disclaimerVersion 与 lib/prefs.js 常量一致' `
        ([int]$firstRun.disclaimerVersion -eq [int]$versionMatch.Groups[1].Value) `
        ("json {0} / js {1}" -f $firstRun.disclaimerVersion, $versionMatch.Groups[1].Value)
    }
    if ($null -ne $depthJson) {
      Check 'first-run.json 的档位文案来源与前四档 id 对齐（四档齐全）' `
        (@($depthJson.tiers | Where-Object { $depthTierIds -contains $_.id }).Count -eq 4)
    }
  }
}

if (Test-Path $firstRunDocPath) {
  $firstRunDoc = [IO.File]::ReadAllText($firstRunDocPath, [Text.Encoding]::UTF8)
  $frDocNeedles = @('communicationLevel', 'hasAcceptedFirstRunNotice', 'disclaimerAcceptedVersion') + @($prefsTools) + @('重置首次引导', '一屏')
  $frDocMissing = @($frDocNeedles | Where-Object { -not $firstRunDoc.Contains($_) })
  Check 'docs/first-run.md 覆盖三个设置键 / 四件工具 / 重置入口 / 一屏约束' ($frDocMissing.Count -eq 0) (($frDocMissing | Select-Object -First 6) -join ' | ')
}

# 设置行必须是 insert 追加（顶层裸行会被当作「覆盖不存在的条目」跳过，启动时只剩一条警告）。
Check 'patch 用 insert 追加 ops-prefs 设置行' `
  ([regex]::IsMatch($patch, '(?m)^- insert:\s*\r?\n\s+- id: ops-prefs\s*$'))
Check 'patch 的 ops-prefs 行指向 dsh-ops-preset/lib/prefs.js' ($patch.Contains('name: dsh-ops-preset/lib/prefs.js'))
Check 'patch 的设置行带 disabled 守卫（老安装副本缺文件时不拖垮启动）' `
  ([regex]::IsMatch($patch, '(?s)id: ops-prefs.{0,600}?disabled: !!js'))
Check 'patch 的设置行带默认档位（未配置时兜底未识）' ([regex]::IsMatch($patch, '(?s)id: ops-prefs.{0,600}?communicationLevel: level_1_weishi'))
# 路由器不认识弹窗边界就会每次新会话都弹一遍，或弹完不复述档位直接跑题。
$firstRunNeedles = @('ops_prefs_status', 'ops_first_run_notice', 'ops_prefs_accept', 'ops_prefs_reset', 'hasAcceptedFirstRunNotice', '不要再弹窗')
$firstRunMissing = @($firstRunNeedles | Where-Object { -not $patch.Contains($_) })
Check 'persona.prefix 落地首次引导契约（查状态 → 出卡片 → 确认写入 → 不重复弹窗）' `
  ($firstRunMissing.Count -eq 0) ($firstRunMissing -join ' | ')
# ── 8.6 Bug 反馈技能与脱敏工具（阶段三） ──────────────────────────────────
$redactPath = Join-Path $BundleRoot 'tools\redact-diag.ps1'
Check 'tools/redact-diag.ps1 存在' (Test-Path $redactPath) $redactPath

if (Test-Path $redactPath) {
  $red = [IO.File]::ReadAllText($redactPath, [Text.Encoding]::UTF8)
  Check 'redact 脚本提供 -SelfTest 自检开关' ($red.Contains('-SelfTest'))
  Check 'redact 脚本拒绝覆盖输入文件' ($red.Contains('拒绝覆盖输入文件'))
  Check 'redact 脚本保护作者收件地址（哨兵替换后还原）' ($red.Contains('xlixseek@gmail.com') -and $red.Contains('MailSentinel'))
  Check 'redact 脚本输出邮件标题前缀 [DSH-OPS Bug]' ($red.Contains('[DSH-OPS Bug]'))
  Check 'redact 脚本默认输出到 reports/bug_report-*.md' ($red.Contains('bug_report-') -and $red.Contains("'reports'"))
  foreach ($ph in '<USER>', '<HOME>', '<PATH>', '<PRIVATE_IP>', '<IP>', '<DOMAIN>', '<TOKEN>', '<EMAIL>', '<ACCOUNT>', '<SESSION>', '<HOST>') {
    Check ("redact 脚本覆盖占位符 {0}" -f $ph) ($red.Contains($ph))
  }
  Check 'redact 脚本域名规则排除文件名后缀（prefs.js 不被当成主机名）' ($red.Contains('prefs') -and $red.Contains('(?!'))
  Check 'redact 脚本只读立场：无 Set-Content / Out-File 写盘' (-not ($red.Contains('Set-Content') -or $red.Contains('Out-File')))
  $redRemove = @([regex]::Matches($red, '(?m)^.*Remove-Item.*$') | ForEach-Object { $_.Value } | Where-Object { $_ -notmatch '\$tmp' })
  Check 'redact 脚本的删除动作只作用于自检临时文件' ($redRemove.Count -eq 0) (($redRemove | Select-Object -First 3) -join ' | ')
  Check 'redact 脚本不重启服务 / 不改配置（无 Restart-Service / Stop-Service / sc.exe）' `
    (-not ($red -match 'Restart-Service|Stop-Service|sc\.exe\s+config|[Ss]et-ItemProperty'))
}

$bugSkillPath = Join-Path $BundleRoot 'OPSskill\common\ops-bug-triage\SKILL.md'
if (Test-Path $bugSkillPath) {
  $bug = [IO.File]::ReadAllText($bugSkillPath, [Text.Encoding]::UTF8)
  Check 'Bug 反馈技能声明「自己从不执行修复」（只给指引）' ($bug.Contains('本技能自己从不执行修复'))
  Check 'Bug 反馈技能规定本机问题不出报告（A–F 到此结束）' ($bug.Contains('不导出报告'))
  Check 'Bug 反馈技能登记脱敏脚本用法' ($bug.Contains('tools/redact-diag.ps1'))
  Check 'Bug 反馈技能声明四档适配不减免只读与脱敏' ($bug.Contains('低档不减免脱敏'))
  Check 'Bug 反馈技能路由含凭据冲突与多会话多身份映射线索' ($bug.Contains('凭据冲突/多会话多身份映射线索'))
}
# ── 8.7 插件设置卡（ui/，独立客户端包 dsh-ops-preset-ui） ──────────────────
# 宿主没有「按 volatile 字段自动生成表单」的渲染器，四档必须靠自带的客户端 bundle
# 注册到 plugins.item 槽位；这一节盯的就是「bundle 在、契约对、patch 里接得上」。
$uiPkgPath = Join-Path $BundleRoot 'ui\package.json'
$uiHostPath = Join-Path $BundleRoot 'ui\lib\index.js'
$uiClientPath = Join-Path $BundleRoot 'ui\lib\client.js'
Check 'ui/package.json 存在' (Test-Path $uiPkgPath) $uiPkgPath
Check 'ui/lib/index.js 存在（宿主侧空壳条目）' (Test-Path $uiHostPath) $uiHostPath
Check 'ui/lib/client.js 存在（浏览器 bundle）' (Test-Path $uiClientPath) $uiClientPath

if (Test-Path $uiPkgPath) {
  $uiPkg = [IO.File]::ReadAllText($uiPkgPath, [Text.Encoding]::UTF8)
  Check '设置卡包名是 dsh-ops-preset-ui' ($uiPkg.Contains('"dsh-ops-preset-ui"'))
  Check '设置卡包声明 exports["./client"]（客户端 bundle 发现的硬条件）' ($uiPkg.Contains('"./client"') -and $uiPkg.Contains('"./lib/client.js"'))
  Check '设置卡包声明 dsh.client.platform = web' ($uiPkg.Contains('"platform": "web"'))
  Check '设置卡包不给自己再挂 bundle 声明（它只是 UI，不是 preset）' (-not $uiPkg.Contains('"bundle"'))
  $uiPkgJson = $uiPkg | ConvertFrom-Json
  Check '设置卡 package.json engines.dsh 已收紧为实测范围' ($uiPkgJson.engines.dsh -eq $expectedEngines) ([string]$uiPkgJson.engines.dsh)
}

if (Test-Path $uiClientPath) {
  $ui = [IO.File]::ReadAllText($uiClientPath, [Text.Encoding]::UTF8)
  Check '客户端 bundle 走 window.__ModuleLoader__.load 注册' ($ui.Contains('__ModuleLoader__.load'))
  Check '客户端 bundle 的模块 id 是 dsh-ops-preset-ui' ($ui.Contains('id: `dsh-ops-preset-ui`'))
  Check '客户端 bundle 注入 slots + configForms 两个服务' ($ui.Contains("['slots', 'configForms']"))
  Check '卡片注册到 plugins.item 槽位' ($ui.Contains("'plugins.item'"))
  Check '卡片走官方 configForms.whileServed（设置未就绪时不注册半成品卡片）' ($ui.Contains('configForms.whileServed('))
  Check '卡片读写的设置行与 prefs.js 对齐（ops-prefs）' ($ui.Contains("PREFS_ENTRY = 'ops-prefs'"))
  Check '卡片默认档与 prefs.js 对齐（level_1_weishi）' ($ui.Contains("DEFAULT_LEVEL = 'level_1_weishi'"))
  Check '卡片用 configForms.get() 取表单控制器' ($ui.Contains('ctx.configForms.get(PREFS_ENTRY)'))
  Check '卡片用控制器的 set(field, value) 落值（ConfigFormController 的公开写入）' ($ui.Contains('scope.set(') -and $ui.Contains("'communicationLevel'"))
  Check '卡片同步写入首次声明确认标记（换人重看时才回退）' ($ui.Contains("'hasAcceptedFirstRunNotice'") -and $ui.Contains("'disclaimerAcceptedVersion'"))
  Check '卡片提供「查看使用与免责声明」入口（点击就地展开声明正文）' ($ui.Contains('查看使用与免责声明'))
  Check '卡片提供「重置首次引导」入口（换人使用时唤回首次弹窗）' ($ui.Contains('重置首次引导'))
  Check '卡片提供「恢复默认档位」入口' ($ui.Contains('恢复默认档位'))
  Check '卡片明示不削弱任何安全闸门' ($ui.Contains('不削弱任何'))
  Check '卡片用 React 而不是未知的 UI 组件库' ($ui.Contains("require('react')"))
  if (Test-Path $depthJsonPath) {
    $depth = [IO.File]::ReadAllText($depthJsonPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    foreach ($tier in @($depth.tiers)) {
      Check ("设置卡含档位 {0} 的 id" -f $tier.id) ($ui.Contains(("id: '{0}'" -f $tier.id)))
      Check ("设置卡含档位 {0} 的中文名" -f $tier.label) ($ui.Contains(("label: '{0}'" -f $tier.label)))
      Check ("设置卡档位 {0} 的 UI 简介与 comm-depth.json 逐字一致" -f $tier.label) ($ui.Contains($tier.uiIntro))
    }
  }
}

if (Test-Path $patchPath) {
  $uiPt = [IO.File]::ReadAllText($patchPath, [Text.Encoding]::UTF8)
  Check 'patch 有 ops-preset-ui 条目（否则浏览器拿不到 bundle）' ($uiPt.Contains('- id: ops-preset-ui') -and $uiPt.Contains('name: dsh-ops-preset-ui'))
  Check 'patch 的 ops-preset-ui 行带 resolve 守卫（副本没装时整行跳过）' ($uiPt.Contains("resolve('dsh-ops-preset-ui/package.json')"))
  Check 'patch 已纠正「不需要额外客户端组件」的旧说法' ($uiPt.Contains('并不会按 volatile 字段自动生成表单') -and -not $uiPt.Contains('不需要额外客户端组件'))
}

$installPath = Join-Path $BundleRoot 'tools\install-preset.ps1'
if (Test-Path $installPath) {
  $inst = [IO.File]::ReadAllText($installPath, [Text.Encoding]::UTF8)
  Check '安装脚本把 ui\ 复制成 profile 的 dsh-ops-preset-ui' ($inst.Contains("'dsh-ops-preset-ui'"))
  Check '安装脚本指纹包含 ui\ 目录（改了卡片就会触发刷新）' ($inst.Contains("'OPSskill', 'tools', 'ui'"))
}

$bundleJson = [IO.File]::ReadAllText((Join-Path $BundleRoot 'package.json'), [Text.Encoding]::UTF8)
Check 'package.json 的 files 含 ui（发布时不会漏卡片）' ($bundleJson.Contains('"ui"'))
$readmePath = Join-Path $BundleRoot 'README.md'
if (Test-Path $readmePath) {
  $readme = [IO.File]::ReadAllText($readmePath, [Text.Encoding]::UTF8)
  Check 'README 不再宣称「不需要额外客户端组件」' (-not $readme.Contains('不需要额外客户端组件'))
  Check 'README 说明四档由 dsh-ops-preset-ui 卡片提供' ($readme.Contains('dsh-ops-preset-ui') -and $readme.Contains('plugins.item'))
}
# ── 8.8 卡片简介与首条状态角标（全人群定位文案契约） ──────────────────────
# 设置页卡片按单/双行截断（AgentPresetSection.tsx 的 CardDescription），简介超长只会被
# 吃掉尾巴；「模式说明 / 如何使用」当前宿主不渲染（presetGuide 只认四个内置 id），所以
# 定位必须落在 README 与 docs 里，卡片只留一行 85 字以内的简介。
$descMatch = [regex]::Match($patch, '(?m)^        description: (.+)$')
$cardDesc = ''
if ($descMatch.Success) { $cardDesc = $descMatch.Groups[1].Value.Trim() }
Check 'patch 的预设卡片简介存在（preset-ops.config.description）' ($cardDesc.Length -gt 0) $cardDesc
Check '卡片简介 ≤ 85 字（卡片单/双行截断，长文案会丢尾巴）' ($cardDesc.Length -le 85) ([string]$cardDesc.Length)
$descNeedles = @('小白', '专家', 'Windows', 'Linux', '预设', '四档', '只读', '确认')
$descMissing = @($descNeedles | Where-Object { -not $cardDesc.Contains($_) })
Check '卡片简介点明全人群定位与四档 / 只读优先 / 变更确认' ($descMissing.Count -eq 0) ($descMissing -join ' | ')
$badgeNeedles = @('新会话首条回复的状态角标', '〔未识 · L0 只读 · 三道闸门生效〕', '档位 · 安全档 · 状态', '不许先写后要', '不再重复角标')
$badgeMissing = @($badgeNeedles | Where-Object { -not $patch.Contains($_) })
Check 'persona.prefix 落地首条状态角标（格式 + 示例 + 三段口径）' ($badgeMissing.Count -eq 0) ($badgeMissing -join ' | ')
Check '角标声明不替代变更单 / 当次确认（不拿角标当授权）' `
  ($patch.Contains('不替代变更单、不替代当次确认') -and $patch.Contains('不因为角标里写过')) `
  '角标被当成授权就等于自己给自己开后门'
if (Test-Path $depthDocPath) {
  $bdDoc = [IO.File]::ReadAllText($depthDocPath, [Text.Encoding]::UTF8)
  Check 'docs/comm-depth.md 覆盖首条状态角标契约' ($bdDoc.Contains('〔档位 · 安全档 · 状态〕') -and $bdDoc.Contains('不替代变更单'))
}
if (Test-Path $readmePath) {
  $bdReadme = [IO.File]::ReadAllText($readmePath, [Text.Encoding]::UTF8)
  Check 'README 覆盖全人群定位与卡片简介原文' `
    ($bdReadme.Contains('定位：给所有人用的 Windows / Linux 系统排障预设') -and $bdReadme.Contains($cardDesc))
  Check 'README 记明「模式说明 / 如何使用」的宿主 schema 限制' `
    ($bdReadme.Contains('presetGuide') -and $bdReadme.Contains('PresetDefinition') -and $bdReadme.Contains('模式说明 / 如何使用'))
}
# ── 8.9 工具集核对契约（起手核对 / 防压缩复检 / 任务缺工具按需提醒） ──────
# 这条链路有四处必须同口径：settings/tool-selfcheck.json（契约）→ lib/toolcheck-core.js
# （判定与文案）→ lib/toolcheck.js（宿主注册）→ patch 的 persona 段 + 菜单行 + skill + docs。
# 少一处就会出现「自检说齐、话术却报缺」的错位，所以这里逐处对账，不靠人眼。
$toolcheckJsonPath = Join-Path $BundleRoot 'settings/tool-selfcheck.json'
$toolcheckJsPath = Join-Path $BundleRoot 'lib/toolcheck.js'
$toolcheckCorePath = Join-Path $BundleRoot 'lib/toolcheck-core.js'
$toolcheckSkillPath = Join-Path $BundleRoot 'OPSskill/common/ops-tool-selfcheck/SKILL.md'
$toolcheckDocPath = Join-Path $BundleRoot 'docs/tool-selfcheck.md'

Check 'settings/tool-selfcheck.json 存在（工具契约单一数据源）' (Test-Path $toolcheckJsonPath) $toolcheckJsonPath
Check 'lib/toolcheck-core.js 存在（纯判定逻辑）' (Test-Path $toolcheckCorePath) $toolcheckCorePath
Check 'lib/toolcheck.js 存在（宿主注册入口）' (Test-Path $toolcheckJsPath) $toolcheckJsPath
Check 'OPSskill/common/ops-tool-selfcheck/SKILL.md 存在' (Test-Path $toolcheckSkillPath) $toolcheckSkillPath
Check 'docs/tool-selfcheck.md 存在（契约与口径说明）' (Test-Path $toolcheckDocPath) $toolcheckDocPath

if ((Test-Path $toolcheckJsonPath) -and (Test-Path $toolcheckJsPath) -and (Test-Path $toolcheckCorePath)) {
  $contract = [IO.File]::ReadAllText($toolcheckJsonPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $coreText = [IO.File]::ReadAllText($toolcheckCorePath, [Text.Encoding]::UTF8)
  $jsText = [IO.File]::ReadAllText($toolcheckJsPath, [Text.Encoding]::UTF8)

  Check '契约 schemaVersion = 1' ($contract.schemaVersion -eq 1) ([string]$contract.schemaVersion)
  Check '契约 contract = ops-toolcheck' ($contract.contract -eq 'ops-toolcheck') ([string]$contract.contract)
  Check '契约探测工具名 = ops_tool_snapshot' ($contract.probe -eq 'ops_tool_snapshot') ([string]$contract.probe)
  Check '契约工具数 ≥ 30（覆盖宿主真实集合，不是手写几个充数）' (@($contract.tools).Count -ge 30) ([string]@($contract.tools).Count)
  Check '每个工具都写全 name / label / category / level / platform' `
    (@($contract.tools | Where-Object { -not $_.name -or -not $_.label -or -not $_.category -or -not $_.level -or -not $_.platform }).Count -eq 0)
  Check 'level 只允许 required / 可选 optional' `
    (@($contract.tools | Where-Object { $_.level -notin 'required', 'optional' }).Count -eq 0)
  Check 'platform 只允许 any / win32 / posix' `
    (@($contract.tools | Where-Object { $_.platform -notin 'any', 'win32', 'posix' }).Count -eq 0)
  Check '契约把 ops_tool_snapshot 自己也列为 required（自检工具必须自证）' `
    (@($contract.tools | Where-Object { $_.name -eq 'ops_tool_snapshot' -and $_.level -eq 'required' }).Count -eq 1)
  Check 'pwsh 标 win32、bash 标 posix（平台过滤有据可依）' `
    (@($contract.tools | Where-Object { $_.name -eq 'pwsh' -and $_.platform -eq 'win32' }).Count -eq 1 -and `
     @($contract.tools | Where-Object { $_.name -eq 'bash' -and $_.platform -eq 'posix' }).Count -eq 1)
  Check 'excluded 记录 apply_patch（预设有意关闭 ≠ 缺口）' (@($contract.excluded | Where-Object { $_.name -eq 'apply_patch' }).Count -eq 1)
  Check 'excluded 记录 interrupt_agent（预设有意关闭 ≠ 缺口）' (@($contract.excluded | Where-Object { $_.name -eq 'interrupt_agent' }).Count -eq 1)
  Check '每个分类都有 degrade 与 fix 文案（缺工具时说得清下一步）' `
    (@($contract.categories | Where-Object { -not $_.degrade -or -not $_.fix }).Count -eq 0)
  Check '契约分类数 ≥ 8（按用途分组，不做一锅炖）' (@($contract.categories).Count -ge 8) ([string]@($contract.categories).Count)

  $coreNeedles = @(
    'session-start', 'after-compaction', 'task-gap', 'menu',
    '工具 已核检', '已重新核对当前工具集', '这一步做不下去', '替代方案',
    '| 分类 | 工具 | 状态 |', '才允许写进结论'
  )
  $coreMissing = @($coreNeedles | Where-Object { -not $coreText.Contains($_) })
  Check 'toolcheck-core 落地 reason 枚举 / 角标 / 复检句 / 三态文案 / 菜单表' ($coreMissing.Count -eq 0) ($coreMissing -join ' | ')
  Check 'toolcheck-core 不给「降级」留空话（必须给出替代工具或补齐方式）' `
    ($coreText.Contains('degrade') -and $coreText.Contains('fix') -and $coreText.Contains('missingRequired'))
  Check 'toolcheck.js 绑定同一份契约文件（settings/tool-selfcheck.json）' `
    ($jsText.Contains('settings/tool-selfcheck.json') -and $jsText.Contains("'ops-toolcheck'"))
  Check 'toolcheck.js 声明 inject = tools（否则读不到注册表）' ($jsText.Contains("inject = ['tools']"))
  Check 'toolcheck.js 对拿不到注册表给出可读原因（不静默返回空清单）' `
    ($jsText.Contains('拿不到真实工具清单') -and $jsText.Contains('无法核对当前工具集'))
  Check 'toolcheck.js 不写任何配置（核对是只读动作，模块级变量足够）' `
    (-not $jsText.Contains('writeFile') -and -not $jsText.Contains('configEditor(') -and -not $jsText.Contains('ops_prefs_accept'))

  $toolcheckPatchNeedles = @(
    'OPS-TOOLCHECK', 'ops_tool_snapshot', 'session-start', 'after-compaction', 'task-gap',
    '已重新核对当前工具集', '首轮克制', '不许写进结论', '能降级就继续', '无法继续就反馈',
    '| 工具自检 | `工具自检.skill` | `ToolCheck.skill` | `ops-tool-selfcheck` |',
    'id: ops-toolcheck', 'dsh-ops-preset/lib/toolcheck.js'
  )
  $toolcheckPatchMissing = @($toolcheckPatchNeedles | Where-Object { -not $patch.Contains($_) })
  Check 'patch 落地工具自检四块（起手核对 / 防压缩复检 / 菜单自检 / 缺口两分支）' `
    ($toolcheckPatchMissing.Count -eq 0) ($toolcheckPatchMissing -join ' | ')
  Check 'patch 把人设首轮口径写清「无任务目标时不列全量缺口」' `
    ($patch.Contains('没有具体任务目标时') -and $patch.Contains('不逐条罗列'))
  Check 'patch 保留「表里可用的工具才允许写进结论」这条真实性约束' ($patch.Contains('才允许写进结论'))

  if (Test-Path $toolcheckSkillPath) {
    $tcSkill = [IO.File]::ReadAllText($toolcheckSkillPath, [Text.Encoding]::UTF8)
    $tcSkillMissing = @(@('ops_tool_snapshot', 'L0', '已重新核对当前工具集', '降级', '补齐', '不编造', 'tool-selfcheck.json') | Where-Object { -not $tcSkill.Contains($_) })
    Check 'ops-tool-selfcheck/SKILL.md 与契约同口径（工具名 / 复检句 / 两分支 / 契约出处）' `
      ($tcSkillMissing.Count -eq 0) ($tcSkillMissing -join ' | ')
  }
  if (Test-Path $toolcheckDocPath) {
    $tcDoc = [IO.File]::ReadAllText($toolcheckDocPath, [Text.Encoding]::UTF8)
    $tcDocMissing = @(@('settings/tool-selfcheck.json', 'ops_tool_snapshot', 'session-start', 'after-compaction', 'task-gap', '已重新核对当前工具集', 'verdict') | Where-Object { -not $tcDoc.Contains($_) })
    Check 'docs/tool-selfcheck.md 覆盖契约、四个 reason 与三态口径' ($tcDocMissing.Count -eq 0) ($tcDocMissing -join ' | ')
  }
}

# ── 9. 编码格式（.ps1 带 BOM；文本类无 BOM + LF） ───────────────────────
function Test-HasBom([string]$path) {
  $b = [IO.File]::ReadAllBytes($path)
  return ($b.Length -ge 3 -and $b[0] -eq 239 -and $b[1] -eq 187 -and $b[2] -eq 191)
}
function Test-HasCrlf([string]$path) {
  $b = [IO.File]::ReadAllBytes($path)
  for ($i = 0; $i -lt $b.Length - 1; $i++) {
    if ($b[$i] -eq 13 -and $b[$i + 1] -eq 10) { return $true }
  }
  return $false
}

$ps1Files = @(Get-ChildItem $BundleRoot -Recurse -Filter '*.ps1' -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' })
$ps1NoBom = @($ps1Files | Where-Object { -not (Test-HasBom $_.FullName) })
Check '全部 .ps1 为 UTF-8 with BOM' ($ps1Files.Count -gt 0 -and $ps1NoBom.Count -eq 0) (($ps1NoBom | ForEach-Object { $_.Name }) -join ', ')

$textFiles = @(Get-ChildItem $BundleRoot -Recurse -File -Include '*.md', '*.json', '*.yml', '*.yaml' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' })
$gaPath = Join-Path $BundleRoot '.gitattributes'
if (Test-Path $gaPath) { $textFiles = @($textFiles) + @(Get-Item $gaPath) }
$textWithBom = @($textFiles | Where-Object { Test-HasBom $_.FullName })
Check '文本类文件（.md/.json/.yml/.gitattributes）无 BOM' ($textWithBom.Count -eq 0) (($textWithBom | Select-Object -First 6 | ForEach-Object { $_.Name }) -join ', ')
$textWithCrlf = @($textFiles | Where-Object { Test-HasCrlf $_.FullName })
Check '文本类文件统一 LF 换行（无 CRLF）' ($textWithCrlf.Count -eq 0) (($textWithCrlf | Select-Object -First 6 | ForEach-Object { $_.Name }) -join ', ')

if (Test-Path $gaPath) {
  $ga = [IO.File]::ReadAllText($gaPath, [Text.Encoding]::UTF8)
  Check '.gitattributes 规定 .ps1 用 CRLF、文本类用 LF' ($ga.Contains('*.ps1 text eol=crlf') -and $ga.Contains('*.json text eol=lf'))
}

$hostPathHits = @()
# 本机路径守卫：只匹配「真实存在过的本机绝对路径」，不写死任何用户名；
# 家里目录用运行时 USERPROFILE 代入，换台机器照样能拦住自己的路径。
$hostNeedles = @(('H:' + '\DSH'), ('E:' + '\Deepseek'), ('E:' + '\DSH-Move'))
if ($env:USERPROFILE) { $hostNeedles += $env:USERPROFILE }
if ($env:COMPUTERNAME) { $hostNeedles += ('\\' + $env:COMPUTERNAME + '\') }
foreach ($p in @($patchPath, $depthJsonPath, $depthDocPath, $prefsJsPath, $firstRunJsonPath, $firstRunDocPath, $redactPath, $bugSkillPath, $uiPkgPath, $uiHostPath, $uiClientPath, $toolcheckJsonPath, $toolcheckJsPath, $toolcheckCorePath, $toolcheckDocPath, $toolcheckSkillPath, $netRescueDocPath, $netRescueSkillPath, $winUpdateDocPath, $winUpdateSkillPath, $winSecurityDocPath, $winSecuritySkillPath, $perfDocPath, $perfSkillPath)) {
  if (-not (Test-Path $p)) { continue }
  $t = [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8)
  foreach ($bad in $hostNeedles) {
    if ($t.Contains($bad)) { $hostPathHits += ('{0} -> {1}' -f (Split-Path -Leaf $p), $bad) }
  }
}
Check '人设/契约/文档/设置行不含硬编码本机路径' ($hostPathHits.Count -eq 0) ($hostPathHits -join ' | ')

# ── 10. 汇总 ───────────────────────────────────────────────────────────────
Write-Host ''
if ($script:fail -eq 0) {
  Write-Host ("== 全部通过：{0} 项检查" -f $script:total) -ForegroundColor Green
  exit 0
} else {
  Write-Host ("== 失败 {0} / {1} 项" -f $script:fail, $script:total) -ForegroundColor Red
  exit 1
}

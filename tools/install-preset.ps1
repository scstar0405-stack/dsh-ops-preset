# 把「运维模式」bundle 装进指定 DSH profile（原生 dsh 与 dsh-move 通用）。
#
# 这个仓库本身就是那个 bundle（根目录的 package.json + cordis.patch.yml + OPSskill/），
# 所以 -PresetDir 默认就是仓库根，不需要再往子目录找。
#
# 用法示例：
#   1) 原生 dsh，默认 profile desktop
#      powershell -ExecutionPolicy Bypass -File tools\install-preset.ps1
#   2) 原生 dsh，指定 profile
#      powershell -ExecutionPolicy Bypass -File tools\install-preset.ps1 -Profile web
#   3) dsh-move 便携版
#      powershell -ExecutionPolicy Bypass -File tools\install-preset.ps1 `
#        -DshHome '<便携版根>\.dsh' `
#        -DshBin '<便携版根>\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' `
#        -Node '<便携版根>\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
#
# 脚本只做三件事：pnpm add 本地包、把包名并入 dsh.profile.bundles、用 dump-config 校验。

[CmdletBinding()]
param(
  [string]$PresetDir = '',
  [string]$DshHome = $(if ($env:DSH_HOME) { $env:DSH_HOME } else { Join-Path $env:USERPROFILE '.dsh' }),
  [string]$Profile = 'desktop',
  [string]$DshBin,
  [string]$Node
)

$ErrorActionPreference = 'Continue'
if (-not $PresetDir) { $PresetDir = Split-Path -Parent $PSScriptRoot }
# 子进程（dsh plugin / pnpm）必须看到同一个 DSH_HOME，否则会去操作 %USERPROFILE%\.dsh。
$env:DSH_HOME = $DshHome
$bundleName = 'dsh-ops-preset'
$legacyName = '@dsh-ops/preset'
$packageName = 'dsh-ops-preset'

function Fail([string]$message) {
  Write-Host "错误：$message" -ForegroundColor Red
  exit 1
}

if (-not (Test-Path (Join-Path $PresetDir 'cordis.patch.yml'))) {
  Fail "找不到 bundle：$PresetDir"
}
$PresetDir = (Resolve-Path $PresetDir).Path

$profileDir = Join-Path (Join-Path $DshHome 'profiles') $Profile
$manifest = Join-Path $profileDir 'package.json'
if (-not (Test-Path $manifest)) {
  if (-not ($DshBin -and $Node)) {
    Fail "profile 还没初始化：$profileDir`n先启动一次 DSH 生成它，或带 -DshBin/-Node 让本脚本初始化。"
  }
  Write-Host "→ 初始化 profile $Profile（从安装自带的模板）"
  # 这一步只为创建 profile 目录；后续的包安装由本脚本自己完成，故忽略它自身的退出码。
  & $Node $DshBin plugin --profile $Profile add "file:$PresetDir" 2>&1 | Select-Object -Last 3 | ForEach-Object { "  $_" }
  if (-not (Test-Path $manifest)) { Fail "profile 初始化失败：$manifest 仍不存在" }
}

# 0.5) 旧包名迁移：从 @dsh-ops/preset 改名到 dsh-ops-preset 后，profile 里会残留
#      旧依赖、旧 bundles 条目和旧 node_modules 副本，三者不清会让 loader 同时看到
#      两个 bundle（技能重复注册）或根本找不到新包。
if (Test-Path $manifest) {
  $m0 = [IO.File]::ReadAllText($manifest, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $changed = $false
  if ($m0.dependencies -and ($m0.dependencies.PSObject.Properties.Name -contains $legacyName)) {
    $m0.dependencies.PSObject.Properties.Remove($legacyName)
    $changed = $true
    Write-Host "→ 迁移：从 dependencies 移除 $legacyName"
  }
  if ($m0.dsh -and $m0.dsh.profile -and $m0.dsh.profile.bundles) {
    $before = @($m0.dsh.profile.bundles)
    $after = @($before | Where-Object { $_ -ne $legacyName })
    if ($after.Count -ne $before.Count) {
      $m0.dsh.profile.bundles = @($after)
      $changed = $true
      Write-Host "→ 迁移：从 dsh.profile.bundles 移除 $legacyName"
    }
  }
  if ($changed) {
    [IO.File]::WriteAllText($manifest, ($m0 | ConvertTo-Json -Depth 10), (New-Object System.Text.UTF8Encoding($false)))
  }
}
$legacyRoot = Join-Path (Join-Path $profileDir 'node_modules') ($legacyName -replace '/', '\')
if (Test-Path $legacyRoot) {
  Remove-Item $legacyRoot -Recurse -Force -ErrorAction SilentlyContinue
  Write-Host "→ 迁移：删除旧副本 $legacyRoot"
  $scopeDir = Split-Path -Parent $legacyRoot
  if ((Test-Path $scopeDir) -and -not (Get-ChildItem $scopeDir -Force -ErrorAction SilentlyContinue)) {
    Remove-Item $scopeDir -Force -ErrorAction SilentlyContinue
  }
}

# 1) 安装本地包。dsh plugin 直接调 PATH 上的 pnpm，这里优先复用它，否则退回 corepack。
$installed = $false
$pnpm = Get-Command pnpm -CommandType Application -ErrorAction SilentlyContinue
if ($DshBin -and $Node -and $pnpm) {
  Write-Host "→ dsh plugin add（$Profile）"
  & $Node $DshBin plugin --profile $Profile add "file:$PresetDir" 2>&1 | ForEach-Object { "  $_" }
  $installed = ($LASTEXITCODE -eq 0)
}
if (-not $installed) {
  Write-Host "→ corepack pnpm add（在 $profileDir 内）"
  Push-Location $profileDir
  try {
    corepack pnpm add "file:$PresetDir" --reporter=append-only 2>&1 | Select-Object -Last 4 | ForEach-Object { "  $_" }
    $installed = ($LASTEXITCODE -eq 0)
  } finally {
    Pop-Location
  }
}
if (-not $installed) { Fail '安装本地包失败（见上面的 pnpm 输出）' }

# 1.5) 内容刷新：file: 依赖在 pnpm 里按版本号判定，内容改了但版本没改时它照样报
#      "Already up to date"，装进去的还是旧拷贝。所以比 (版本号 + 指纹)，不一致就
#      删目录 + `pnpm install --force` 重铺。指纹 = package.json 的 files 清单中
#      每个发布文件的「相对路径:字节数:SHA256」按名排序；改 bundle 时同时升版本是更稳的做法。
function Get-FileFingerprintLine([string]$root, [System.IO.FileInfo]$file) {
  $rel = $file.FullName.Substring($root.Length).TrimStart('\', '/')
  $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
  return ("$rel=" + $file.Length + ':' + $hash)
}
function Get-BundleFingerprint([string]$root) {
  $parts = @()
  # package.json 决定安装入口与版本约束；README/CHANGELOG 也在 files 清单里。
  foreach ($name in 'package.json', 'cordis.patch.yml', 'README.md', 'CHANGELOG.md') {
    $p = Join-Path $root $name
    if (Test-Path $p) { $parts += Get-FileFingerprintLine $root (Get-Item -LiteralPath $p) }
  }
  # 只扫随包发布的目录：package.json 的 files 同时包含 lib、settings、docs 与 ui。
  foreach ($sub in 'OPSskill', 'tools', 'ui', 'lib', 'settings', 'docs') {
    $dir = Join-Path $root $sub
    if (-not (Test-Path $dir)) { continue }
    Get-ChildItem -LiteralPath $dir -Recurse -File | Sort-Object FullName | ForEach-Object {
      $parts += Get-FileFingerprintLine $root $_
    }
  }
  return ($parts -join ';')
}

$srcPkgPath = Join-Path $PresetDir 'package.json'
$instRoot = Join-Path (Join-Path $profileDir 'node_modules') ($bundleName -replace '/', '\')
$instPkgPath = Join-Path $instRoot 'package.json'
if (-not (Test-Path $srcPkgPath)) { Fail "源 bundle 缺 package.json：$srcPkgPath" }
$srcPkg = [IO.File]::ReadAllText($srcPkgPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
if ($srcPkg.name -ne $packageName) {
  Fail ("package.json 的 name 是 '{0}'，与约定包名 '{1}' 不一致——skill-filesystem 的 customSkillDirs 用 createRequire(...).resolve('{1}/package.json') 反查，名字不符会导致 0 份技能。" -f $srcPkg.name, $packageName)
}
$srcFp = Get-BundleFingerprint $PresetDir
$instPkg = $null
$needRefresh = $true
$reason = '未安装'
if (Test-Path $instPkgPath) {
  $instPkg = [IO.File]::ReadAllText($instPkgPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  if ($instPkg.version -ne $srcPkg.version) {
    $reason = "版本 $($instPkg.version) ≠ 源 $($srcPkg.version)"
  } elseif ((Get-BundleFingerprint $instRoot) -ne $srcFp) {
    $reason = '文件指纹不一致（内容改过但版本没升，或发布清单漏文件）'
  } else {
    $needRefresh = $false
  }
}
if ($needRefresh) {
  Write-Host ("→ 需要刷新：{0}" -f $reason)
  Remove-Item $instRoot -Recurse -Force -ErrorAction SilentlyContinue
  Push-Location $profileDir
  try {
    corepack pnpm install --force 2>&1 | Select-Object -Last 4 | ForEach-Object { "  $_" }
  } finally {
    Pop-Location
  }
  if (-not (Test-Path $instPkgPath)) { Fail "刷新后仍找不到 $instPkgPath" }
  $instPkg = [IO.File]::ReadAllText($instPkgPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  if ((Get-BundleFingerprint $instRoot) -ne $srcFp) {
    Fail ("刷新后指纹仍不一致。源：{0}`n装：{1}" -f $srcFp, (Get-BundleFingerprint $instRoot))
  }
  Write-Host ("✓ 已刷新到 {0}（{1} 个文件条目一致）" -f $instPkg.version, ($srcFp.Split(';').Count)) -ForegroundColor Green
} else {
  Write-Host ("→ 已安装副本版本 {0}，指纹一致，无需重装" -f $instPkg.version)
}

# 1.6) 插件设置卡（ui\）单独装一份：它是独立包 dsh-ops-preset-ui，不能塞进
#      dsh-ops-preset 的 exports 里（那边必须保持无 exports 字段）。客户端模块只从
#      Loader 条目发现，所以必须在 profile 的 node_modules 里能 resolve 到它。
#      每跑一次都覆盖一次：pnpm 的 --force 重铺会把它当多余目录清掉，放在刷新之后
#      复制就不受顺序影响。
$uiSrc = Join-Path $PresetDir 'ui'
$uiInst = Join-Path (Join-Path $profileDir 'node_modules') 'dsh-ops-preset-ui'
if (Test-Path (Join-Path $uiSrc 'package.json')) {
  Remove-Item $uiInst -Recurse -Force -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Path $uiInst -Force | Out-Null
  foreach ($sub in 'lib') {
    $from = Join-Path $uiSrc $sub
    if (Test-Path $from) { Copy-Item $from (Join-Path $uiInst $sub) -Recurse -Force }
  }
  Copy-Item (Join-Path $uiSrc 'package.json') (Join-Path $uiInst 'package.json') -Force
  Write-Host '✓ 插件设置卡已就位：dsh-ops-preset-ui（插件设置页 → 插件列表里的「沟通深度」卡片）' -ForegroundColor Green
} else {
  Write-Host '→ 源里没有 ui\package.json，跳过设置卡安装（老版本安装包）' -ForegroundColor Yellow
}

# 2) 并入 bundle 选择列表（幂等）。
$json = [IO.File]::ReadAllText($manifest, [Text.Encoding]::UTF8) | ConvertFrom-Json
if (-not $json.dsh) { $json | Add-Member -NotePropertyName dsh -NotePropertyValue ([pscustomobject]@{}) }
if (-not $json.dsh.profile) { $json.dsh | Add-Member -NotePropertyName profile -NotePropertyValue ([pscustomobject]@{}) }
$bundles = @($json.dsh.profile.bundles)
if ($bundles -contains $bundleName) {
  Write-Host "→ bundles 已包含 $bundleName"
} else {
  $json.dsh.profile.bundles = @($bundles + $bundleName)
  [IO.File]::WriteAllText($manifest, ($json | ConvertTo-Json -Depth 10), (New-Object System.Text.UTF8Encoding($false)))
  Write-Host "→ 已把 $bundleName 写入 dsh.profile.bundles"
}

# 2.5) 破甲共存提示：检测到 dsh-purge 时打印排除片段（只提示，不改宿主配置）。
$purgeMarker = Join-Path $profileDir 'node_modules\dsh-purge-community\package.json'
if (Test-Path $purgeMarker) {
  Write-Host ''
  Write-Host '→ 检测到 dsh-purge：闸门已由 persona.suffix（order 10200，全篇最后）保证优先。' -ForegroundColor Yellow
  Write-Host '  如需连破甲提示词一起排除（代码补丁仍生效），在该 profile 的 cordis.patch.yml 里加：'
  Write-Host '    - id: dsh-purge'
  Write-Host '      config:'
  Write-Host '        enabled: true'
  Write-Host '        excludePresets: [preset-ops, ops]'
  Write-Host '  然后重启 DSH。详见 README「与破甲插件（dsh-purge）共存」。'
  Write-Host ''
}

# 3) 校验：组合出的配置里必须出现 preset-ops。
#    坑（实测）：宿主对 `--profile desktop` 的 `--dump-config` 是硬编码拒绝的——源码里叫
#    rejectElectronProfile（args.ts），实际报错文本是
#    `error: profile "desktop" is managed exclusively by the Electron application`。
#    两种写法都要认，否则原生 desktop profile 上的正常安装会被判成失败（假阴性）。
#    真正判失败的只有：退出码 0 却没 preset-ops，或报了个不认识的错。
#    另外，改了 bundle 却没升版本时这里再兜一次：副本指纹必须与源一致，否则就是没刷新。
if ($DshBin -and $Node) {
  Write-Host '→ dump-config 校验'
  $dump = & $Node $DshBin --profile $Profile --dump-config 2>&1
  $dumpCode = $LASTEXITCODE
  $dumpText = ($dump | Out-String)
  $rejected = ($dumpText -match 'rejectElectronProfile') -or ($dumpText -match 'managed exclusively by the Electron')
  if ($dumpText -match 'id:\s*preset-ops') {
    Write-Host '✓ 组合配置里出现 preset-ops：重启 DSH 后「模式」下拉应能看到「运维模式」' -ForegroundColor Green
  } elseif ($rejected) {
    Write-Host '⚠ dump-config 被宿主拒绝（rejectElectronProfile：desktop profile 由 Electron 独占）——假阴性，不算安装失败' -ForegroundColor Yellow
    Write-Host ("  副本版本 {0}；指纹与源一致 {1}；bundles 含 {2}" -f $instPkg.version, ((Get-BundleFingerprint $instRoot) -eq $srcFp), ($bundles -contains $bundleName))
    Write-Host '  真实校验请把 profile 映射成别的名字再 dump（见 docs\RECOVERY_CONTEXT.md 12.4 的目录联结写法）'
  } else {
    Fail "dump-config 没给出 preset-ops，也不是 Electron 独占拒绝（exit $dumpCode），检查 $manifest"
  }
} else {
  Write-Host '（未提供 -DshBin/-Node，跳过 dump-config 校验）'
}

# 6) 收尾清残留：pnpm 会在 node_modules 下留下旧包名的空目录骨架（没有 package.json），
#    不影响解析，但会让「旧包名已清干净」的核对失真。
if (Test-Path $legacyRoot) {
  Remove-Item $legacyRoot -Recurse -Force -ErrorAction SilentlyContinue
  Write-Host "→ 收尾：清掉残留目录 $legacyRoot"
}
$legacyScope = Split-Path -Parent $legacyRoot
if ((Test-Path $legacyScope) -and -not (Get-ChildItem $legacyScope -Force -ErrorAction SilentlyContinue)) {
  Remove-Item $legacyScope -Force -ErrorAction SilentlyContinue
  Write-Host "→ 收尾：清掉空作用域目录 $legacyScope"
}

Write-Host "完成。下次启动 $Profile profile 时生效。"

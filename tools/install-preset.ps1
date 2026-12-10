# 把「运维模式」bundle 装进指定 DSH profile（原生 dsh 与 dsh-move 通用）。
#
# 这个仓库本身就是那个 bundle（根目录的 package.json + cordis.patch.yml + skills/），
# 所以 -PresetDir 默认就是仓库根，不需要再往子目录找。
#
# 用法示例：
#   1) 原生 dsh，默认 profile desktop
#      powershell -ExecutionPolicy Bypass -File tools\install-preset.ps1
#   2) 原生 dsh，指定 profile
#      powershell -ExecutionPolicy Bypass -File tools\install-preset.ps1 -Profile web
#   3) dsh-move 便携版
#      powershell -ExecutionPolicy Bypass -File tools\install-preset.ps1 `
#        -DshHome 'E:\DSH-Move\.dsh' `
#        -DshBin 'E:\DSH-Move\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' `
#        -Node 'E:\DSH-Move\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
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
$bundleName = '@dsh-ops/preset'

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

# 2) 并入 bundle 选择列表（幂等）。
$json = Get-Content $manifest -Raw | ConvertFrom-Json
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

# 3) 校验：组合出的配置里必须出现 preset-ops。
if ($DshBin -and $Node) {
  Write-Host '→ dump-config 校验'
  $dump = & $Node $DshBin --profile $Profile --dump-config 2>&1
  if ($dump -match 'id:\s*preset-ops') {
    Write-Host '✓ 组合配置里出现 preset-ops：重启 DSH 后「模式」下拉应能看到「运维模式」' -ForegroundColor Green
  } else {
    Fail "dump-config 里没有 preset-ops，检查 $manifest"
  }
} else {
  Write-Host '（未提供 -DshBin/-Node，跳过 dump-config 校验）'
}

Write-Host "完成。下次启动 $Profile profile 时生效。"

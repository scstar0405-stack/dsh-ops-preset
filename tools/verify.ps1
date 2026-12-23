# 运维模式预设的自检：静态解析 + 组合层 + 冷启动。
#
# 用法：
#   powershell -ExecutionPolicy Bypass -File tools\verify.ps1
#   powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -DshRoot '<DSH 安装目录>'
#   powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -DshRoot '<便携版根>' -Boot
#   powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -DshRoot '<npm 工作区根>' -Boot
#
# -DshRoot 指向任意一份 dsh 运行时根（便携 payload 根、已安装版根，或含 node_modules 的 npm 工作区根）。
# 不传时依次探测：$env:DSH_ROOT → 正在运行的 DSH 进程 → 常见安装位置；都不命中就用 -Node / -DshBin。
#   便携/已安装版：<root>\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js
#   npm 布局：<root>\node_modules\@deepseek-ai\dsh\lib\bin.js；node 缺省时取当前 PATH 上的 node。
# 全部通过时退出码 0，任何一步失败退出码 1。

[CmdletBinding()]
param(
  [string]$DshRoot = '',
  [string]$Node,
  [string]$DshBin,
  [switch]$Boot,
  [switch]$KeepHome
)

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
$patch = Join-Path $root 'cordis.patch.yml'
$checker = Join-Path $root 'tools\check-preset.mjs'
$failures = 0

function Step([string]$name) { Write-Host "`n== $name" -ForegroundColor Cyan }
function Pass([string]$detail) { Write-Host "  PASS  $detail" -ForegroundColor Green }
function Fail([string]$detail) { Write-Host "  FAIL  $detail" -ForegroundColor Red; $script:failures++ }

# 运行时定位：-DshRoot 显式值 > $env:DSH_ROOT > 正在运行的 DSH/DeepSeek Harness 进程 > 常见安装位置。
# 不把任何本机目录写死成默认值；都不命中时提示用 -Node / -DshBin 显式指定。
function Resolve-DshRoot {
  param([string]$Explicit)
  if ($Explicit) { return $Explicit }
  if ($env:DSH_ROOT) { return $env:DSH_ROOT }
  $probe = @()
  try {
    $probe = @(Get-Process -ErrorAction SilentlyContinue |
      Where-Object { $_.Path -and ($_.Path -match 'dsh|deepseek') } |
      Select-Object -ExpandProperty Path -Unique)
  } catch { $probe = @() }
  foreach ($p in $probe) {
    $dir = Split-Path -Parent $p
    for ($i = 0; $i -lt 4 -and $dir; $i += 1) {
      if (Test-Path (Join-Path $dir 'resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js')) { return $dir }
      $dir = Split-Path -Parent $dir
    }
  }
  foreach ($c in @(
      (Join-Path $env:LOCALAPPDATA 'Programs\DeepSeek Harness'),
      (Join-Path $env:ProgramFiles 'DeepSeek Harness')
    )) {
    if ($c -and (Test-Path $c)) { return $c }
  }
  return ''
}

$DshRoot = Resolve-DshRoot $DshRoot
# 探测根时同时接受桌面/便携布局与 npm 布局（<root>\node_modules\@deepseek-ai\dsh）。
$desktopBin = if ($DshRoot) { Join-Path $DshRoot 'resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' } else { '' }
$npmBin = if ($DshRoot) { Join-Path $DshRoot 'node_modules\@deepseek-ai\dsh\lib\bin.js' } else { '' }
if (-not $Node -and $DshRoot) {
  $desktopNode = Join-Path $DshRoot 'resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
  if (Test-Path $desktopNode) { $Node = $desktopNode }
  elseif (Get-Command node -CommandType Application -ErrorAction SilentlyContinue) { $Node = (Get-Command node -CommandType Application).Source }
}
if (-not $DshBin -and $desktopBin -and (Test-Path $desktopBin)) { $DshBin = $desktopBin }
elseif (-not $DshBin -and $npmBin -and (Test-Path $npmBin)) { $DshBin = $npmBin }
$dshPkgDir = if ($DshBin) { Split-Path -Parent (Split-Path -Parent $DshBin) } else { '' }

if (-not $DshBin) {
  Write-Host "`n找不到 dsh 运行时：传 -DshRoot <便携 payload 根 / 安装根>，或 -Node / -DshBin 显式指定。" -ForegroundColor Red
  exit 1
}

Step '前置检查'
foreach ($pair in @(@('node.exe', $Node), @('dsh bin.js', $DshBin), @('dsh package dir', $dshPkgDir), @('cordis.patch.yml', $patch))) {
  if (Test-Path $pair[1]) { Pass "$($pair[0]) → $($pair[1])" } else { Fail "缺少 $($pair[0])：$($pair[1])" }
}
if ($failures) { Write-Host "`n前置检查失败，先修路径（-DshRoot / -Node / -DshBin）。" -ForegroundColor Red; exit 1 }

# 子进程里的 Electron 若继承了 ELECTRON_RUN_AS_NODE，会以 node 模式跑；我们是显式用 node.exe，
# 但仍要清掉，避免后续 -Boot 阶段误判。
Remove-Item Env:\ELECTRON_RUN_AS_NODE -ErrorAction SilentlyContinue

Step '1/4 插件名解析（每个 name 必须能在运行时树里找到）'
& $Node $checker $dshPkgDir $patch
if ($LASTEXITCODE -eq 0) { Pass '全部插件名解析成功' } else { Fail '存在解析不到的插件名（见上）' }

Step '2/4 运行时自检（lib/prefs.js 与 lib/toolcheck.js 各真跑一遍）'
$selftest = Join-Path $root 'tools\plugin-selftest.mjs'
& $Node $selftest $dshPkgDir
if ($LASTEXITCODE -eq 0) { Pass '插件设置行运行时自检通过' } else { Fail '插件设置行运行时自检失败（见上）' }

# 脱敏工具跑一遍自带样例：这一步只读，不碰用户配置。
$redact = Join-Path $root 'tools\redact-diag.ps1'
if (Test-Path $redact) {
  $null = & powershell -NoProfile -ExecutionPolicy Bypass -File $redact -SelfTest 2>&1
  if ($LASTEXITCODE -eq 0) { Pass '诊断脱敏脚本自检通过（21 项）' } else { Fail '诊断脱敏脚本自检失败（见上）' }
} else {
  Fail 'tools/redact-diag.ps1 缺失，Bug 反馈导出无脱敏出口'
}
# 设置卡的浏览器 bundle 在假宿主里跑一遍：模块 id、apply/inject、plugins.item 注册、
# inject() 交出的 configForms 控制器、summary 文案。真实渲染测不到，但契约错了会先在这里炸。
$uiCheck = Join-Path $root 'tools\check-ui-bundle.mjs'
if (Test-Path $uiCheck) {
  $null = & $Node $uiCheck $root 2>&1
  if ($LASTEXITCODE -eq 0) { Pass '设置卡 bundle 装载契约通过（plugins.item / configForms / summary）' } else { Fail '设置卡 bundle 装载契约失败（见上）' }
} else {
  Fail 'tools/check-ui-bundle.mjs 缺失，设置卡契约没有守卫'
}
# 工具自检行（lib/toolcheck.js）同样在假宿主里真跑：注册 ops_tool_snapshot、与契约对照、
# 缺口三态（ok / degraded / blocked）、压缩后复检文案、菜单全表、disabled 守卫表达式。
# 这一步只读临时目录，不碰真实 profile。
$toolcheckSelftest = Join-Path $root 'tools\toolcheck-selftest.mjs'
if (Test-Path $toolcheckSelftest) {
  & $Node $toolcheckSelftest $dshPkgDir
  if ($LASTEXITCODE -eq 0) { Pass '工具自检行运行时自检通过（ops_tool_snapshot / 契约对照 / 缺口三态）' } else { Fail '工具自检行运行时自检失败（见上）' }
} else {
  Fail 'tools/toolcheck-selftest.mjs 缺失，工具自检（起手核对 / 防压缩复检 / 缺口提醒）没有守卫'
}
Step '3/4 组合层（--patch 叠加后 dump-config 必须出现 preset-ops 与 ops-prefs）'
$scratch = Join-Path $env:TEMP ('dsh-ops-preset-verify-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $scratch | Out-Null
$env:DSH_HOME = $scratch
$dumpFile = Join-Path $scratch 'dump.log'
& $Node $DshBin --profile web --patch $patch --dump-config *> $dumpFile
if ($LASTEXITCODE -ne 0) {
  Fail "dump-config 退出码 $LASTEXITCODE（日志 $dumpFile）"
} elseif (-not (Select-String -Path $dumpFile -Pattern 'id:\s*preset-ops' -Quiet)) {
  Fail "dump-config 里没有 preset-ops（日志 $dumpFile）"
} else {
  Pass (("dump-config 出现 preset-ops，" + [string]((Get-Item $dumpFile).Length) + " B"))
  $nameLine = Select-String -Path $dumpFile -Pattern 'name:\s*运维模式' | Select-Object -First 1
  if ($nameLine) { Pass '预设中文名「运维模式」已进入组合配置' } else { Fail '组合配置里找不到「运维模式」这个名字' }
  # 设置行必须作为 insert 追加在根上（顶层裸行会被当成「覆盖不存在的条目」直接跳过），
  # 并且 profile patch 之后才能按 id 找到它写回设置。
  $prefsRow = Select-String -Path $dumpFile -Pattern '^\s*-\s*id:\s*ops-prefs\s*$' | Select-Object -First 1
  if ($prefsRow) { Pass '插件设置行 ops-prefs 已进入组合配置' } else { Fail '组合配置里没有 ops-prefs 设置行' }
  $prefsGuard = Select-String -Path $dumpFile -Pattern 'communicationLevel:\s*level_1_weishi' | Select-Object -First 1
  if ($prefsGuard) { Pass '设置行带默认档位 level_1_weishi' } else { Fail '设置行缺少默认档位' }
  $jsGuard = Select-String -Path $dumpFile -Pattern 'dsh-ops-preset/lib/prefs\.js' | Select-Object -First 1
  if ($jsGuard) { Pass '设置行指向 dsh-ops-preset/lib/prefs.js' } else { Fail '设置行的 name 不是 lib/prefs.js' }
  # 工具自检行同理：必须是 insert 追加的顶层行，且 name 指向 lib/toolcheck.js。
  $toolCheckRow = Select-String -Path $dumpFile -Pattern '^\s*-\s*id:\s*ops-toolcheck\s*$' | Select-Object -First 1
  if ($toolCheckRow) { Pass '工具自检行 ops-toolcheck 已进入组合配置' } else { Fail '组合配置里没有 ops-toolcheck 行' }
  $toolCheckGuard = Select-String -Path $dumpFile -Pattern 'dsh-ops-preset/lib/toolcheck\.js' | Select-Object -First 1
  if ($toolCheckGuard) { Pass '工具自检行指向 dsh-ops-preset/lib/toolcheck.js' } else { Fail '工具自检行的 name 不是 lib/toolcheck.js' }
}

if ($Boot) {
  Step '4/4 冷启动（能起服务、stderr 为空说明所有行都激活成功）'
  # 只带 --patch 而 profile 里没有 bundle 副本时，设置行的 disabled 守卫会把 ops-prefs 跳过，
  # 冷启动就等于没测到 lib/prefs.js（这正是 inject 缺失这类错误能漏过去的原因）。
  # 先把 bundle 文件铺进临时 profile，让设置行和 OPSskill 目录都真实生效。
  $stageProfile = Join-Path $scratch 'profiles\web'
  $stageTarget = Join-Path $stageProfile 'node_modules\dsh-ops-preset'
  if (-not (Test-Path $stageProfile)) {
    Fail "临时 profile 目录不存在（$stageProfile），冷启动无法加载 bundle 副本"
  } else {
    New-Item -ItemType Directory -Force -Path $stageTarget | Out-Null
    foreach ($item in @('package.json', 'cordis.patch.yml', 'README.md', 'CHANGELOG.md', 'lib', 'ui', 'settings', 'OPSskill', 'tools', 'docs')) {
      $source = Join-Path $root $item
      if (Test-Path $source) { Copy-Item $source -Destination $stageTarget -Recurse -Force }
    }
    if (Test-Path (Join-Path $stageTarget 'lib\prefs.js')) {
      Pass 'bundle 副本已铺进临时 profile：冷启动会真正加载 ops-prefs'
    } else {
      Fail "bundle 副本没铺好（$stageTarget 里没有 lib\prefs.js）"
    }
    # 插件设置卡是独立包（dsh-ops-preset-ui），要单独铺一份，否则 ops-preset-ui 那行的
    # resolve 守卫会跳过它，冷启动就测不到这张卡。
    $uiStage = Join-Path $stageProfile 'node_modules\dsh-ops-preset-ui'
    $uiSource = Join-Path $root 'ui'
    if (Test-Path (Join-Path $uiSource 'package.json')) {
      Remove-Item $uiStage -Recurse -Force -ErrorAction SilentlyContinue
      New-Item -ItemType Directory -Force -Path $uiStage | Out-Null
      foreach ($item in @('package.json', 'lib')) {
        $source = Join-Path $uiSource $item
        if (Test-Path $source) { Copy-Item $source -Destination (Join-Path $uiStage $item) -Recurse -Force }
      }
      if (Test-Path (Join-Path $uiStage 'lib\client.js')) {
        Pass '设置卡副本已铺进临时 profile：冷启动会真正加载 ops-preset-ui'
      } else {
        Fail "设置卡副本没铺好（$uiStage 里没有 lib\client.js）"
      }
    } else {
      Fail "源里没有 ui\package.json，无法冷启动设置卡"
    }
  }
  $out = Join-Path $scratch 'boot.log'
  $err = Join-Path $scratch 'boot.err'
  $proc = Start-Process -FilePath $Node -PassThru -WindowStyle Hidden `
    -ArgumentList @($DshBin, '--profile', 'web', '--patch', $patch, '--no-open', '--host', '127.0.0.1', '--port', '0') `
    -RedirectStandardOutput $out -RedirectStandardError $err
  $ready = $false
  for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Seconds 2
    if ((Test-Path $out) -and (Select-String -Path $out -Pattern 'dsh web: http' -Quiet)) { $ready = $true; break }
    if ($proc.HasExited) { break }
  }
  Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
  $errSize = if (Test-Path $err) { (Get-Item $err).Length } else { -1 }
  if ($ready) { Pass ('服务已就绪：' + ((Select-String -Path $out -Pattern 'dsh web: http' | Select-Object -First 1).Line.Trim())) } else { Fail "没等到服务就绪（日志 $out）" }
  if ($errSize -eq 0) { Pass 'stderr 为空：所有插件行激活成功' } elseif ($errSize -gt 0) { Fail "stderr 非空（$errSize B，见 $err）" }
} else {
  Step '4/4 冷启动（已跳过，加 -Boot 启用）'
}

Remove-Item Env:\DSH_HOME -ErrorAction SilentlyContinue
if ($KeepHome) { Write-Host "`n临时 DSH_HOME 保留在：$scratch" } else { Remove-Item $scratch -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host ''
if ($failures -eq 0) {
  Write-Host '全部通过。' -ForegroundColor Green
  exit 0
} else {
  Write-Host "$failures 项失败。" -ForegroundColor Red
  exit 1
}

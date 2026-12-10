# 运维模式预设的自检：静态解析 + 组合层 + 冷启动。
#
# 用法：
#   powershell -ExecutionPolicy Bypass -File tools\verify.ps1
#   powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -DshRoot 'E:\Deepseek'
#   powershell -ExecutionPolicy Bypass -File tools\verify.ps1 -DshRoot 'E:\DSH-Move' -Boot
#
# -DshRoot 指向任意一份 dsh 运行时根（便携 payload 根，或已安装版根，例如 E:\Deepseek）。
#   便携 payload：<root>\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js
#   已安装版同上（安装版也是 resources\app 布局），node 则取 <root>\resources\runtime\...\node.exe。
# 全部通过时退出码 0，任何一步失败退出码 1。

[CmdletBinding()]
param(
  [string]$DshRoot = 'H:\DSH\01word\build\payload\DSH-Move',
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

if (-not $Node) { $Node = Join-Path $DshRoot 'resources\runtime\primary-runtime\dependencies\node\bin\node.exe' }
if (-not $DshBin) { $DshBin = Join-Path $DshRoot 'resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js' }
$dshPkgDir = Join-Path $DshRoot 'resources\app\dsh\node_modules\@deepseek-ai\dsh'

Step '前置检查'
foreach ($pair in @(@('node.exe', $Node), @('dsh bin.js', $DshBin), @('dsh package dir', $dshPkgDir), @('cordis.patch.yml', $patch))) {
  if (Test-Path $pair[1]) { Pass "$($pair[0]) → $($pair[1])" } else { Fail "缺少 $($pair[0])：$($pair[1])" }
}
if ($failures) { Write-Host "`n前置检查失败，先修路径（-DshRoot / -Node / -DshBin）。" -ForegroundColor Red; exit 1 }

# 子进程里的 Electron 若继承了 ELECTRON_RUN_AS_NODE，会以 node 模式跑；我们是显式用 node.exe，
# 但仍要清掉，避免后续 -Boot 阶段误判。
Remove-Item Env:\ELECTRON_RUN_AS_NODE -ErrorAction SilentlyContinue

Step '1/3 插件名解析（每个 name 必须能在运行时树里找到）'
& $Node $checker $dshPkgDir $patch
if ($LASTEXITCODE -eq 0) { Pass '全部插件名解析成功' } else { Fail '存在解析不到的插件名（见上）' }

Step '2/3 组合层（--patch 叠加后 dump-config 必须出现 preset-ops）'
$scratch = Join-Path $env:TEMP ('dsh-ops-verify-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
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
}

if ($Boot) {
  Step '3/3 冷启动（能起服务、stderr 为空说明所有行都激活成功）'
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
  Step '3/3 冷启动（已跳过，加 -Boot 启用）'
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

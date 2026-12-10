#requires -Version 5.1
<#
.SYNOPSIS
    把 host_info-*.md / reports\*.md 归档成 .docx / .pdf，源文件一律保留。

.DESCRIPTION
    只读源 Markdown，只往归档目录写新文件；不删、不覆盖、不改写源文件。
    转换链路：
      md -> docx：随仓库的 tools\md2docx.py（python-docx）
      docx -> pdf：优先 Word COM（带超时强杀），失败/超时/未装则降级无头浏览器
      md -> html -> pdf：chrome.exe / msedge.exe --headless --print-to-pdf
    两种 PDF 渲染都只是版式差异（文字同源），结果里会标明实际用的引擎，
    并注明「版式可能与 docx 存在页数差异」。

    Word COM 的坑：ExportAsFixedFormat 在本机实测会挂死（CPU 空转 40–79 秒无产物）。
    所以 Word 转换放在独立子进程里跑（$WordTimeoutSec 秒，默认 15），超时后
    只强杀本次新建的 WINWORD 进程（开始前记录 PID 基线，绝不动用户自己开着的
    Word 窗口），再降级到无头浏览器。

.PARAMETER Source
    一个或多个 Markdown 文件。省略时自动取当前目录的 host_info-*.md 与 reports\*.md。

.PARAMETER OutDir
    归档目录。省略时：源文件在 reports\ 下就放 reports\archive\，否则放源文件同级 archive\。

.PARAMETER Format
    docx / pdf / both（默认 both）。

.PARAMETER PdfEngine
    auto（默认：Word 优先，失败降级浏览器）/ word（只试 Word）/ headless（直接用浏览器）/ none（只出 docx）。

.PARAMETER WordTimeoutSec
    Word COM 导出的超时秒数，默认 15。超时即强杀本次新建的 WINWORD。

.PARAMETER BrowserTimeoutSec
    无头浏览器导出 PDF 的超时秒数，默认 60。

.PARAMETER Browser
    指定 chrome.exe / msedge.exe，省略时自动找。

.PARAMETER DryRun
    只打印将要做什么，不写任何文件。
#>
[CmdletBinding()]
param(
  [string[]]$Source,
  [string]$OutDir,
  [ValidateSet('docx', 'pdf', 'both')][string]$Format = 'both',
  [ValidateSet('auto', 'word', 'headless', 'none')][string]$PdfEngine = 'auto',
  [int]$WordTimeoutSec = 15,
  [int]$BrowserTimeoutSec = 60,
  [string]$Python,
  [string]$Browser,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$toolsDir = Split-Path -Parent $PSCommandPath
$converter = Join-Path $toolsDir 'md2docx.py'
if (-not (Test-Path $converter)) { throw "缺少转换脚本：$converter" }

$script:TempRoot = Join-Path ([IO.Path]::GetTempPath()) ('ops-archive-' + [guid]::NewGuid().ToString('N'))

function Resolve-PythonExe {
  param([string]$Explicit)
  $candidates = New-Object System.Collections.Generic.List[string]
  if ($Explicit) { $candidates.Add($Explicit) }
  if ($env:DSH_HOME) { $candidates.Add((Join-Path $env:DSH_HOME 'dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe')) }
  if ($env:USERPROFILE) { $candidates.Add((Join-Path $env:USERPROFILE '.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe')) }
  $onPath = Get-Command python -ErrorAction SilentlyContinue
  if ($onPath) { $candidates.Add($onPath.Source) }
  foreach ($candidate in $candidates) {
    if (-not $candidate) { continue }
    if (-not (Test-Path -LiteralPath $candidate)) { continue }
    & $candidate -c 'import docx' 2>$null
    if ($LASTEXITCODE -eq 0) { return $candidate }
  }
  return $null
}

function Test-WordAvailable {
  try {
    $probe = New-Object -ComObject Word.Application
    $null = $probe.Version
    $probe.Quit()
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($probe)
    return $true
  } catch {
    return $false
  }
}

function Get-WinwordPids {
  @(Get-Process -Name WINWORD -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
}

function Convert-DocxToPdfWithWord {
  <# 在独立 powershell 子进程里跑 Word COM；超时只杀本次新建的 WINWORD。 #>
  param([string]$DocxPath, [string]$PdfPath, [int]$TimeoutSec)

  if (-not (Test-Path -LiteralPath $script:TempRoot)) {
    New-Item -ItemType Directory -Path $script:TempRoot -Force | Out-Null
  }
  $workerPath = Join-Path $script:TempRoot ('word-export-' + [guid]::NewGuid().ToString('N') + '.ps1')
  $worker = @'
param([string]$Docx, [string]$Pdf)
$ErrorActionPreference = 'Stop'
$word = New-Object -ComObject Word.Application
try {
  $word.Visible = $false
  $word.DisplayAlerts = 0
  $doc = $word.Documents.Open($Docx, $false, $true)
  try { $doc.ExportAsFixedFormat($Pdf, 17) } finally { if ($doc) { $doc.Close($false) } }
} finally {
  if ($word) { try { $word.Quit() } catch { } }
}
'@
  [IO.File]::WriteAllText($workerPath, $worker, (New-Object Text.UTF8Encoding($true)))

  $baseline = Get-WinwordPids
  $proc = Start-Process -FilePath 'powershell.exe' `
    -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $workerPath, '-Docx', $DocxPath, '-Pdf', $PdfPath) `
    -PassThru -WindowStyle Hidden

  $finished = $proc.WaitForExit($TimeoutSec * 1000)
  if (-not $finished) {
    try { $proc.Kill() } catch { }
    $killed = 0
    foreach ($otherPid in (Get-WinwordPids)) {
      if ($baseline -notcontains $otherPid) {
        try { Stop-Process -Id $otherPid -Force -ErrorAction Stop; $killed++ } catch { }
      }
    }
    throw ("Word COM 超时（>{0}s，pid {1}），已强杀本次新建的 WINWORD {2} 个" -f $TimeoutSec, $proc.Id, $killed)
  }

  if ($proc.ExitCode -ne 0) { throw "Word COM 子进程退出码 $($proc.ExitCode)" }
  if (-not (Test-Path -LiteralPath $PdfPath)) { throw 'Word COM 未产出 PDF' }
  if ((Get-Item -LiteralPath $PdfPath).Length -lt 1024) { throw 'Word COM 产出的 PDF 过小（可能是空文档）' }
}

function Resolve-Browser {
  param([string]$Explicit)
  if ($Explicit) {
    if (Test-Path -LiteralPath $Explicit) { return $Explicit }
    throw "指定的浏览器不存在：$Explicit"
  }
  $candidates = New-Object System.Collections.Generic.List[string]
  if ($env:ProgramFiles) {
    $candidates.Add((Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'))
    $candidates.Add((Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'))
  }
  if (${env:ProgramFiles(x86)}) {
    $candidates.Add((Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'))
    $candidates.Add((Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'))
  }
  if ($env:LOCALAPPDATA) {
    $candidates.Add((Join-Path $env:LOCALAPPDATA 'Google\Chrome\Application\chrome.exe'))
    $candidates.Add((Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\Application\msedge.exe'))
  }
  foreach ($name in @('chrome', 'msedge')) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if ($cmd) { $candidates.Add($cmd.Source) }
  }
  foreach ($candidate in $candidates) {
    if ($candidate -and (Test-Path -LiteralPath $candidate)) { return $candidate }
  }
  return $null
}

function Get-BrowserEngineName {
  param([string]$Path)
  if ((Split-Path -Leaf $Path) -match '^(msedge)') { return 'edge-headless' }
  return 'chrome-headless'
}

function Convert-MdToPdfWithBrowser {
  <# md -> 临时 html -> 无头浏览器 --print-to-pdf。临时文件全部落自建临时目录。 #>
  param([string]$MdPath, [string]$PdfPath, [string]$HtmlPath, [string]$BrowserPath, [string]$BrowserName, [int]$TimeoutSec)

  & $script:PythonExe $converter --source $MdPath --output $HtmlPath --html | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "md2docx.py --html 退出码 $LASTEXITCODE" }
  if (-not (Test-Path -LiteralPath $HtmlPath)) { throw '没生成临时 HTML' }

  $profileDir = Join-Path $script:TempRoot ('headless-profile-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $profileDir -Force | Out-Null
  $uri = ([Uri]$HtmlPath).AbsoluteUri

  $arguments = @(
    '--headless=new',
    '--disable-gpu',
    '--no-first-run',
    '--no-default-browser-check',
    '--disable-extensions',
    '--disable-sync',
    ('--user-data-dir="{0}"' -f $profileDir),
    ('--print-to-pdf="{0}"' -f $PdfPath),
    '--no-pdf-header-footer',
    ('"{0}"' -f $uri)
  )
  $proc = Start-Process -FilePath $BrowserPath -ArgumentList $arguments -PassThru -WindowStyle Hidden
  $finished = $proc.WaitForExit($TimeoutSec * 1000)
  if (-not $finished) {
    try { $proc.Kill() } catch { }
    throw ("无头浏览器超时（>{0}s），已终止 {1}（pid {2}）" -f $TimeoutSec, $BrowserName, $proc.Id)
  }

  # 浏览器退出后文件可能还没落盘，最多再等 10 秒
  $deadline = (Get-Date).AddSeconds(10)
  while ((Get-Date) -lt $deadline) {
    if ((Test-Path -LiteralPath $PdfPath) -and (Get-Item -LiteralPath $PdfPath).Length -gt 1024) { return }
    Start-Sleep -Milliseconds 200
  }
  throw "$BrowserName 没有产出有效 PDF"
}

function Get-ArchiveBaseName {
  param([string]$Path)
  $name = [IO.Path]::GetFileNameWithoutExtension($Path)
  $match = [regex]::Match($name, '^host_info-(.+)-(\d{4}-\d{2}-\d{2})$')
  if ($match.Success) { return ('{0}-{1}' -f $match.Groups[1].Value, $match.Groups[2].Value) }
  return $name
}

function Get-FileHash256 {
  param([string]$Path)
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    $stream = [IO.File]::OpenRead($Path)
    try { return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '') }
    finally { $stream.Dispose() }
  } finally { $sha.Dispose() }
}

# ---- 收集源文件 ----------------------------------------------------------
if (-not $Source -or $Source.Count -eq 0) {
  $cwd = (Get-Location).Path
  $found = New-Object System.Collections.Generic.List[string]
  Get-ChildItem -Path $cwd -Filter 'host_info-*.md' -File -ErrorAction SilentlyContinue |
    ForEach-Object { $found.Add($_.FullName) }
  $reportsDir = Join-Path $cwd 'reports'
  if (Test-Path $reportsDir) {
    Get-ChildItem -Path $reportsDir -Filter '*.md' -File -ErrorAction SilentlyContinue |
      ForEach-Object { $found.Add($_.FullName) }
  }
  $Source = $found.ToArray()
}

$files = New-Object System.Collections.Generic.List[string]
foreach ($item in $Source) {
  $resolved = Resolve-Path -LiteralPath $item -ErrorAction SilentlyContinue
  if (-not $resolved) { Write-Warning "跳过（不存在）：$item"; continue }
  foreach ($one in $resolved) { if (-not $files.Contains($one.Path)) { $files.Add($one.Path) } }
}
if ($files.Count -eq 0) { throw '没有找到可归档的 Markdown 文件（用 -Source 指定，或先跑一次 L0 巡检）' }

$script:PythonExe = Resolve-PythonExe -Explicit $Python
if (-not $script:PythonExe) { throw '找不到带 python-docx 的 Python（用 -Python 指定解释器）' }

$wantPdf = ($Format -ne 'docx')
$wordReady = $false
$browserPath = $null
$browserName = ''
if ($wantPdf -and $PdfEngine -in @('auto', 'word')) { $wordReady = Test-WordAvailable }
if ($wantPdf -and $PdfEngine -in @('auto', 'headless')) {
  $browserPath = Resolve-Browser -Explicit $Browser
  if ($browserPath) { $browserName = Get-BrowserEngineName -Path $browserPath }
}

Write-Output ("python  : {0}" -f $script:PythonExe)
Write-Output ("word    : {0}" -f $(if ($wordReady) { "COM 可用（docx -> pdf，超时 $WordTimeoutSec s 后强杀降级）" } else { '不可用 / 未尝试（只出 docx）' }))
Write-Output ("browser : {0}" -f $(if ($browserPath) { "$browserName -> $browserPath" } else { '未找到 chrome/msedge（无法降级导出 pdf）' }))
Write-Output ''

$rows = New-Object System.Collections.Generic.List[object]
$failures = 0
$wordBroken = $false

function Clear-ArchiveTemp {
  if (Test-Path -LiteralPath $script:TempRoot) {
    Remove-Item -LiteralPath $script:TempRoot -Recurse -Force -ErrorAction SilentlyContinue
  }
}

try {
  foreach ($file in $files) {
    $hashBefore = Get-FileHash256 -Path $file
    $baseName = Get-ArchiveBaseName -Path $file
    $targetDir = $OutDir
    if (-not $targetDir) {
      $parent = Split-Path -Parent $file
      $targetDir = Join-Path $parent 'archive'
    }
    if ($DryRun) {
      Write-Output ("[dry-run] {0} -> {1}\{2}.{3}" -f (Split-Path -Leaf $file), $targetDir, $baseName, $(if ($Format -eq 'pdf') { 'pdf' } else { 'docx' }))
      continue
    }
    if (-not (Test-Path -LiteralPath $targetDir)) { New-Item -ItemType Directory -Path $targetDir -Force | Out-Null }

    $docxPath = Join-Path $targetDir ($baseName + '.docx')
    $pdfPath = Join-Path $targetDir ($baseName + '.pdf')
    $docxOk = $false
    $pdfOk = $false
    $engine = '-'
    $note = ''

    try {
      & $script:PythonExe $converter --source $file --output $docxPath | Out-Null
      if ($LASTEXITCODE -ne 0) { throw "md2docx.py 退出码 $LASTEXITCODE" }
      $docxOk = Test-Path -LiteralPath $docxPath
    } catch {
      $note = "docx 失败：$($_.Exception.Message)"
    }

    if ($docxOk -and $wantPdf) {
      $pdfDone = $false

      if ($PdfEngine -in @('auto', 'word') -and $wordReady -and -not $wordBroken) {
        try {
          Convert-DocxToPdfWithWord -DocxPath $docxPath -PdfPath $pdfPath -TimeoutSec $WordTimeoutSec
          $pdfOk = $true
          $pdfDone = $true
          $engine = 'word-com'
        } catch {
          $note = ("{0} word 失败：{1}" -f $note, $_.Exception.Message).Trim()
          if ($_.Exception.Message -match '超时|挂') { $wordBroken = $true }
        }
      } elseif ($PdfEngine -eq 'word' -and -not $wordReady) {
        $note = ("{0} 未装 Word，跳过 pdf" -f $note).Trim()
      }

      if (-not $pdfDone -and $PdfEngine -ne 'word' -and $browserPath) {
        $htmlPath = Join-Path $script:TempRoot ($baseName + '-' + [guid]::NewGuid().ToString('N') + '.html')
        try {
          Convert-MdToPdfWithBrowser -MdPath $file -PdfPath $pdfPath -HtmlPath $htmlPath `
            -BrowserPath $browserPath -BrowserName $browserName -TimeoutSec $BrowserTimeoutSec
          $pdfOk = $true
          $pdfDone = $true
          $engine = $browserName
          $note = ("{0} pdf 由 {1} 渲染：文字同源，版式可能与 docx 存在页数差异" -f $note, $browserName).Trim()
        } catch {
          $note = ("{0} {1} 失败：{2}" -f $note, $browserName, $_.Exception.Message).Trim()
        }
      }

      if (-not $pdfDone -and -not $browserPath -and $PdfEngine -ne 'word') {
        $note = ("{0} 无可用渲染器（Word 与浏览器都不行），只出 docx" -f $note).Trim()
      }
    }

    $hashAfter = Get-FileHash256 -Path $file
    if ($hashBefore -ne $hashAfter) {
      $failures++
      throw "源文件被改动，已中止：$file"
    }

    if (-not $docxOk) { $failures++ }
    if ($wantPdf -and -not $pdfOk) { $failures++ }
    $rows.Add([pscustomobject]@{
        Source          = Split-Path -Leaf $file
        Docx            = $(if ($docxOk) { Split-Path -Leaf $docxPath } else { '-' })
        Pdf             = $(if ($pdfOk) { Split-Path -Leaf $pdfPath } else { '-' })
        PdfEngine       = $engine
        SourceUnchanged = 'yes'
        Note            = $note
      })
  }
} finally {
  Clear-ArchiveTemp
}

if (-not $DryRun) {
  Write-Output ''
  $rows | Format-Table -AutoSize | Out-String -Width 220 | Write-Output
  Write-Output ("归档目录：{0}" -f $(if ($OutDir) { $OutDir } else { '（按源文件位置：同级 archive\）' }))
  Write-Output ("源文件全部保留且 SHA256 未变：{0} 个" -f $rows.Count)
  Write-Output '（临时 HTML 与无头浏览器 profile 已清理；Word 超时只强杀本次新建的 WINWORD）'
  if ($failures -gt 0) { Write-Output ("失败 {0} 个，看 Note 列" -f $failures); exit 1 }
}

Write-Output '完成。'

#Requires -Version 5.1
<#
.SYNOPSIS
  只读诊断日志的强制脱敏工具（ops-bug-triage 配套）。

.DESCRIPTION
  把一段原始诊断上下文（报错、命令输出、配置片段）里的个人与内网信息替换成占位符，
  再写成可直接贴进邮件的报告正文。行为边界：

  * 只读输入文件，只写输出文件；输入永不被覆盖（OutFile 与 InFile 相同即报错）。
  * 除 -OutFile 之外不落任何文件；不建 temp 目录；不改环境变量；不装任何依赖。
  * 作者邮箱 xlixseek@gmail.com 是报告收件地址，流水线内全程保护、最后原样还原。

.PARAMETER InFile
  原始上下文文件（UTF-8）。

.PARAMETER OutFile
  脱敏后的输出文件。省略时写到当前目录 reports\bug_report-<TAG>-<yyyy-MM-dd>.md。

.PARAMETER Tag
  平台标记，进默认文件名：WIN / LINUX。

.PARAMETER Template
  只打印报告骨架（收件人 + 建议标题 + 五段标题），不做脱敏、不读写任何文件。

.PARAMETER SelfTest
  跑内置样例自检，全通过退出 0，否则 1。

.EXAMPLE
  powershell -File redact-diag.ps1 -SelfTest

.EXAMPLE
  powershell -File redact-diag.ps1 -InFile .\raw-error.txt -OutFile .\reports\bug_report-WIN-2026-12-11.md
#>
[CmdletBinding()]
param(
    [string]$InFile,
    [string]$OutFile,
    [ValidateSet('WIN', 'LINUX')]
    [string]$Tag = 'WIN',
    [switch]$Template,
    [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'

# 报告收件地址：受保护常量，脱敏前后都必须原样存在。
$script:AuthorMail = 'xlixseek@gmail.com'
$script:MailSentinel = '@@AUTHOR_MAIL@@'

function Get-RedactionRules {
    # 顺序即优先级，按「先长后短、先具体后笼统」排：
    #   主机名 → 认证头 → 主目录/绝对路径（含正斜杠形态）→ 用户名 → 邮箱/IP → 域名 →
    #   令牌 → 密钥字段 → 账号字段 → URL 令牌 → 会话标识。
    # 路径类必须先于用户名：否则 `C:\Users\<user>\…` 会先被换成 `<PATH><USER>`，路径结构就碎了。
    # 替换串里的 $1/$2 走 [regex]::Replace 的反向引用。
    $rules = New-Object System.Collections.ArrayList

    if ($env:COMPUTERNAME) {
        [void]$rules.Add(@{ Name = '计算机名 <HOST>'; Pattern = [regex]::Escape($env:COMPUTERNAME); Repl = '<HOST>' })
    }

    [void]$rules.Add(@{ Name = '认证头 <REDACTED>'; Pattern = '(?i)\b(authorization\s*[:=]\s*)(?:bearer|basic)\s+\S+'; Repl = '$1<REDACTED>' })
    [void]$rules.Add(@{ Name = 'Windows 主目录 <HOME>'; Pattern = '(?i)[A-Za-z]:[\\/]+Users[\\/][^\s"''<>|,;]+'; Repl = '<HOME>' })
    [void]$rules.Add(@{ Name = 'Unix 主目录 <HOME>'; Pattern = '(?i)(/(?:home|Users)/)[^/\s"''<>|,;:]+'; Repl = '$1<USER>' })
    [void]$rules.Add(@{ Name = 'UNC 共享 <UNC>'; Pattern = '\\\\[A-Za-z0-9._-]+\\[^\s"''<>|,;]*'; Repl = '<UNC>' })
    [void]$rules.Add(@{ Name = '反斜杠绝对路径 <PATH>'; Pattern = '(?i)\b[A-Za-z]:\\(?:[^\\\s"''<>|:*?]+\\)*[^\\\s"''<>|:*?]*'; Repl = '<PATH>' })
    [void]$rules.Add(@{ Name = '正斜杠绝对路径 <PATH>'; Pattern = '(?i)\b[A-Za-z]:(?:/[^\s"''<>|,;]+)+'; Repl = '<PATH>' })

    if ($env:USERNAME) {
        [void]$rules.Add(@{ Name = '本机用户名 <USER>'; Pattern = [regex]::Escape($env:USERNAME); Repl = '<USER>' })
    }
    if ($env:USER) {
        [void]$rules.Add(@{ Name = 'Linux 用户名 <USER>'; Pattern = ('\b' + [regex]::Escape($env:USER) + '\b'); Repl = '<USER>' })
    }

    [void]$rules.Add(@{ Name = '邮箱 <EMAIL>'; Pattern = '[\w.+-]+@[\w-]+(?:\.[\w-]+)+'; Repl = '<EMAIL>' })
    [void]$rules.Add(@{ Name = '私网 IP <PRIVATE_IP>'; Pattern = '\b(?:10\.\d{1,3}|127\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}\b'; Repl = '<PRIVATE_IP>' })
    [void]$rules.Add(@{ Name = '公网 IPv4 <IP>'; Pattern = '\b(?:[1-9]\d{0,2}\.){3}[1-9]\d{0,2}\b'; Repl = '<IP>' })
    [void]$rules.Add(@{ Name = 'IPv6 <IP>'; Pattern = '\b(?=[0-9a-fA-F:]*:[0-9a-fA-F:]*:)[0-9a-fA-F:]{4,}\b'; Repl = '<IP>' })
    # 域名：排除常见文件名后缀，否则 prefs.js / patch.yml 会被当成主机名换掉。
    [void]$rules.Add(@{ Name = '域名 <DOMAIN>'; Pattern = '\b(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+(?!(?:js|mjs|cjs|ts|tsx|jsx|md|json|jsonc|ya?ml|txt|log|ps1|psm1|py|sh|bat|cmd|exe|dll|sys|ini|toml|conf|cfg|css|html?|zip|gz|png|jpe?g|gif|svg|tmp|bak|msi|docx?|pdf|prefs)\b)[A-Za-z]{2,24}\b'; Repl = '<DOMAIN>' })

    [void]$rules.Add(@{ Name = '令牌前缀 <TOKEN>'; Pattern = '\b(?:sk-[A-Za-z0-9_\-]{8,}|gh[pousr]_[A-Za-z0-9]{8,}|xox[baprs]-[A-Za-z0-9-]{8,}|AKIA[0-9A-Z]{12,})\b'; Repl = '<TOKEN>' })
    [void]$rules.Add(@{ Name = '密钥字段 <REDACTED>'; Pattern = '(?i)([A-Za-z0-9_.-]*(?:token|secret|password|passwd|api[_-]?key|apikey))\b(\s*[:=]\s*)([^\s,;"'']+)'; Repl = '$1$2<REDACTED>' })
    [void]$rules.Add(@{ Name = '裸认证头 <REDACTED>'; Pattern = '(?im)^(\s*(?:Bearer|Basic))\s+\S+'; Repl = '$1 <REDACTED>' })
    [void]$rules.Add(@{ Name = '账号字段 <ACCOUNT>'; Pattern = '(?i)\b(user|username|account|login)\b(\s*[:=]\s*)([^\s,;"'']+)'; Repl = '$1$2<ACCOUNT>' })
    [void]$rules.Add(@{ Name = 'URL 令牌 <TOKEN>'; Pattern = '([?&](?:token|key|sig|signature|access_token)=)[^&\s"]+'; Repl = '$1<TOKEN>' })
    [void]$rules.Add(@{ Name = '会话标识 <SESSION>'; Pattern = '\b(?:sess|session|chat|conv)[_-][0-9a-zA-Z]{8,}\b'; Repl = '<SESSION>' })

    return $rules
}
function Invoke-Redaction {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)

    $result = $Text
    # 先保护收件地址：它在邮箱规则之前，必须换成哨兵，最后再还原。
    $result = $result.Replace($script:AuthorMail, $script:MailSentinel)

    $hits = New-Object System.Collections.ArrayList
    foreach ($rule in Get-RedactionRules) {
        if (-not $rule.Pattern) { continue }
        $count = 0
        try {
            $count = [regex]::Matches($result, $rule.Pattern).Count
        } catch {
            $count = 0
        }
        if ($count -gt 0) {
            $result = [regex]::Replace($result, $rule.Pattern, $rule.Repl)
            [void]$hits.Add([pscustomobject]@{ Rule = $rule.Name; Count = $count })
        }
    }

    $result = $result.Replace($script:MailSentinel, $script:AuthorMail)
    return [pscustomobject]@{ Text = $result; Hits = $hits }
}

function Get-ReportTemplate {
    param([string]$Version = '<版本号>', [string]$Level = '<未识|识途|驭术|通玄>')
    return @"
收件人：$($script:AuthorMail)
建议邮件标题：[DSH-OPS Bug] <一句话异常摘要> (v$Version / $Level)

## 1. 现象描述
<看到什么、从什么时候开始、能否稳定复现；报错原文放代码块>

## 2. 触发操作
<出错前按时间顺序做了什么，一行一步>

## 3. 初步定位结果
- 判定：<本机环境|误配置|预设自身 Bug|根因未定>
- 命中项：<A–J 编号 + 名称>
- 依据：<命令 + 输出行>
- 已排除：<A–F 中已验证不成立的项>
- 最可能假设（根因未定时）：<假设 + 验证方法>

## 4. 脱敏环境快照
| 项 | 值 |
|---|---|
| 插件版本 | <version> |
| 包名 | dsh-ops-preset |
| 安装位置 | <INSTALL_DIR> |
| 沟通深度 | <档位中文名>（<枚举>） |
| 运行形态 | <标准版|dsh-move 便携版|未判定> |
| OS | <Windows / PowerShell 版本，或 Linux 内核 / 发行版> |
| 宿主版本 | <dsh 版本> |
| 自检结论 | check-preset / plugin-selftest / dump-config 各自退出码与一行结论 |
| 配置完整性 | cordis.patch.yml / package.json / settings/*.json / lib/prefs.js |

## 5. 复现步骤
1. <最小步骤 1>
2. <最小步骤 2>
3. <期望结果 vs 实际结果>
"@
}

function Resolve-OutputPath {
    param([string]$InFile, [string]$OutFile)

    if (-not $OutFile) {
        $stamp = (Get-Date).ToString('yyyy-MM-dd')
        $dir = Join-Path (Get-Location).Path 'reports'
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $OutFile = Join-Path $dir ("bug_report-{0}-{1}.md" -f $Tag, $stamp)
    }

    if ($InFile) {
        $inFull = [IO.Path]::GetFullPath($InFile)
        $outFull = [IO.Path]::GetFullPath($OutFile)
        if ($inFull -eq $outFull) {
            throw ('拒绝覆盖输入文件：' + $inFull)
        }
    }

    $outDir = Split-Path -Parent ([IO.Path]::GetFullPath($OutFile))
    if ($outDir -and -not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
    return $OutFile
}

function Invoke-SelfTest {
    $cases = @(
        @{ Name = 'Windows 主目录';   Input = 'C:\Users\alice\AppData\Roaming\dsh\config.yml 打不开'; Expect = '<HOME>' }
        @{ Name = 'Unix 主目录';      Input = '/home/bob/.dsh/profiles/web/patch.yml';                 Expect = '/home/<USER>/' }
        @{ Name = '其它绝对路径';     Input = 'E:\SomeApp\resources\app\lib\bin.js';              Expect = '<PATH>' }
        @{ Name = 'UNC 共享';         Input = '\\nas-01\share$\ops\logs';                              Expect = '<UNC>' }
        @{ Name = '私网 IP';          Input = 'connect 192.168.31.44:7890 timeout';                    Expect = '<PRIVATE_IP>' }
        @{ Name = '回环 IP';          Input = 'listening on 127.0.0.1:9107';                           Expect = '<PRIVATE_IP>' }
        @{ Name = '公网 IP';          Input = 'upstream 223.5.5.5 unreachable';                        Expect = '<IP>' }
        @{ Name = '域名';             Input = 'resolve registry.example.internal failed';              Expect = '<DOMAIN>' }
        @{ Name = 'sk 令牌';          Input = 'probe sk-abcdefghijklmnop1234 rejected';                Expect = '<TOKEN>' }
        @{ Name = 'GitHub 令牌';      Input = 'token ghp_abcdefghij1234567890 rejected';                Expect = '<TOKEN>' }
        @{ Name = '邮箱';             Input = 'contact ops-team@corp.example.com please';              Expect = '<EMAIL>' }
        @{ Name = 'URL 令牌';         Input = 'open http://127.0.0.1:9107/?token=s3cr3tvalue&x=1';     Expect = '<TOKEN>' }
        @{ Name = '密钥字段';         Input = 'db_password=hunter2SuperSecret';                        Expect = '<REDACTED>' }
        @{ Name = '密钥字段+令牌';    Input = 'OPENAI_API_KEY=sk-abcdefghijklmnop1234';                Expect = '<REDACTED>' }
        @{ Name = '认证头';           Input = 'Bearer eyJhbGciOiJIUzI1NiJ9';                           Expect = 'Bearer <REDACTED>' }
        @{ Name = '会话标识';         Input = 'session_9f3a2b7c8d41 closed';                          Expect = '<SESSION>' }
        @{ Name = '作者邮箱保留';     Input = 'send report to xlixseek@gmail.com only';                 Expect = 'xlixseek@gmail.com' }
    )

    $fail = 0
    foreach ($c in $cases) {
        $out = (Invoke-Redaction -Text $c.Input).Text
        if ($out.Contains($c.Expect)) {
            Write-Host ('  PASS  ' + $c.Name)
        } else {
            $fail++
            Write-Host ('  FAIL  ' + $c.Name + ' → 实际: ' + $out)
        }
    }

    # 作者邮箱不能被任何规则吃掉：与普通邮箱混排时两者各自处理。
    $probe = (Invoke-Redaction -Text 'mail xlixseek@gmail.com from alice@corp.example.com').Text
    if ($probe.Contains($script:AuthorMail) -and $probe.Contains('<EMAIL>')) {
        Write-Host '  PASS  作者邮箱与普通邮箱共存时互不影响'
    } else {
        $fail++
        Write-Host ('  FAIL  作者邮箱保护失效 → 实际: ' + $probe)
    }

    # 输入不许被覆盖：OutFile 与 InFile 相同必须拒绝。
    $same = $false
    $tmp = [IO.Path]::GetTempFileName()
    try {
        Resolve-OutputPath -InFile $tmp -OutFile $tmp | Out-Null
    } catch {
        $same = $true
    } finally {
        if (Test-Path $tmp) { Remove-Item $tmp -Force }
    }
    if ($same) { Write-Host '  PASS  拒绝覆盖输入文件' } else { $fail++; Write-Host '  FAIL  输入文件被允许覆盖' }

    # 模板必须含收件人与固定标题前缀（作者靠它分流邮件）。
    $tpl = Get-ReportTemplate
    if ($tpl.Contains($script:AuthorMail) -and $tpl.Contains('[DSH-OPS Bug]') -and $tpl.Contains('## 5. 复现步骤')) {
        Write-Host '  PASS  报告骨架含收件人 / 标题前缀 / 五段标题'
    } else {
        $fail++
        Write-Host '  FAIL  报告骨架缺件'
    }

    return $fail
}

# ── 主流程 ──────────────────────────────────────────────────────────────────
if ($SelfTest) {
    Write-Host '== redact-diag 自检'
    $fail = Invoke-SelfTest
    if ($fail -eq 0) {
        Write-Host '== 全部通过'
        exit 0
    }
    Write-Host ('== 失败 ' + $fail + ' 项')
    exit 1
}

if ($Template) {
    Write-Output (Get-ReportTemplate)
    exit 0
}

if (-not $InFile) {
    Write-Error '缺少 -InFile：需要一段原始上下文（用 -Template 只看骨架，用 -SelfTest 跑自检）。'
    exit 2
}

if (-not (Test-Path $InFile)) {
    Write-Error ('输入文件不存在：' + $InFile)
    exit 2
}

$raw = [IO.File]::ReadAllText([IO.Path]::GetFullPath($InFile), [Text.Encoding]::UTF8)
$redacted = Invoke-Redaction -Text $raw
$target = Resolve-OutputPath -InFile $InFile -OutFile $OutFile

[IO.File]::WriteAllText([IO.Path]::GetFullPath($target), $redacted.Text, (New-Object Text.UTF8Encoding $false))

Write-Host ('== 已脱敏写出：' + $target)
if ($redacted.Hits.Count -eq 0) {
    Write-Host '== 未命中任何规则：确认输入里确实没有个人信息（不是漏跑）'
} else {
    foreach ($h in $redacted.Hits) {
        Write-Host ('   ' + $h.Rule + ' × ' + $h.Count)
    }
}
Write-Host ('== 收件地址保留：' + $script:AuthorMail)
Write-Host '== 提醒：标题与正文都要过一遍脚本；日志片段逐段跑，不要整段粘完只看一遍。'
exit 0

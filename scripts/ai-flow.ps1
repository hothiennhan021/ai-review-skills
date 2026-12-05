<#
.SYNOPSIS
  Deterministic 0-token execution engine (v3) for `ai-review-skills`.
  Handles UTF-8 No-BOM I/O, PS 5.1 .NET CWD sync, handle-safe CLI invocations,
  Clean-CWD 90% KV-cache preservation, secret-safe warm git snapshots (<40ms),
  4-scope & inter-round 1-hop caller diff slicing, milestone spec packing,
  dirty-safe detached worktrees, log compression, and non-destructive skill sync.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [ValidateSet(
    "init", "snapshot", "map", "slice-diff", "pack", "verify",
    "ledger-append", "ask-claude", "ask-codex", "ask-agy", "parallel-review",
    "wave-init", "wave-merge", "sync-skills"
  )]
  [string]$Action,

  [string]$ProjectDir = ".",
  [int]$Round = 1,
  [string]$Scope = "auto",
  [string]$Base = "",
  [string]$Commit = "",
  [switch]$FullCumulative,
  [string[]]$Targets = @(),
  [string]$Header = "",
  [string]$SpecFile = "",
  [string]$Milestone = "",
  [string]$TailFile = "",
  [string]$InFile = "",
  [string]$OutFile = "",
  [string]$ClaudeOutFile = "",
  [string]$CodexOutFile = "",
  [ValidateSet("brain", "review", "write")]
  [string]$Profile = "brain",
  [ValidateSet("readonly", "write")]
  [string]$Mode = "readonly",
  [ValidateSet("low", "medium", "high")]
  [string]$Effort = "medium",
  [string]$Model = "",
  [string]$SchemaFile = "",
  [switch]$AllowMcp,
  [switch]$KeepSession,
  [switch]$ZeroTouchTemp,
  [string]$CommandLine = "",
  [string]$FindingId = "",
  [string]$Severity = "P1",
  [string]$Location = "",
  [string]$Trace = "",
  [string]$Status = "",
  [string]$WaveTask = "",
  [string[]]$OwnedFiles = @(),
  [string]$SkillsRepo = "D:\ai-review-skills",
  [string]$WebRepo = "D:\W3bPro5",
  [string]$Remove = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$u8 = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = $u8
[Console]::InputEncoding = $u8
[Console]::OutputEncoding = $u8

$rawProj = if ([System.IO.Path]::IsPathRooted($ProjectDir)) { $ProjectDir } else { Join-Path (Get-Location).ProviderPath $ProjectDir }
if (-not (Test-Path -LiteralPath $rawProj)) {
  [void][System.IO.Directory]::CreateDirectory($rawProj)
}
$ProjectDir = (Resolve-Path -LiteralPath $rawProj).ProviderPath
Set-Location -LiteralPath $ProjectDir
[System.Environment]::CurrentDirectory = $ProjectDir

$EMPTY_TREE_SHA = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

function Resolve-FullPath([string]$PathText) {
  if ([string]::IsNullOrWhiteSpace($PathText)) { return "" }
  if ($PathText.Length -gt 260 -or $PathText.IndexOfAny([System.IO.Path]::GetInvalidPathChars()) -ge 0 -or $PathText -match '[\r\n*?"<>|]') {
    return ""
  }
  try {
    if ([System.IO.Path]::IsPathRooted($PathText)) {
      return [System.IO.Path]::GetFullPath($PathText)
    }
    return [System.IO.Path]::GetFullPath((Join-Path $ProjectDir $PathText))
  } catch {
    return ""
  }
}

function Write-Utf8NoBom([string]$PathText, [string]$Content) {
  $full = Resolve-FullPath $PathText
  $dir = [System.IO.Path]::GetDirectoryName($full)
  if ($dir -and -not (Test-Path -LiteralPath $dir)) {
    [void][System.IO.Directory]::CreateDirectory($dir)
  }
  [System.IO.File]::WriteAllText($full, $Content, $u8)
}

function Read-Utf8([string]$PathText) {
  $full = Resolve-FullPath $PathText
  if ([string]::IsNullOrWhiteSpace($full) -or -not (Test-Path -LiteralPath $full)) { return "" }
  return [System.IO.File]::ReadAllText($full, $u8)
}

function Redact-Secrets([string]$Text) {
  if ([string]::IsNullOrEmpty($Text)) { return $Text }
  $r = $Text
  $r = [regex]::Replace($r, '([a-zA-Z][a-zA-Z0-9+.-]*://[^/\s:@]+:)[^@\s/]+(@)', '$1[REDACTED]$2')
  $r = [regex]::Replace($r, '(?im)^([+-]?\s*(?:export\s+)?[A-Z0-9_]*(?:PASSWORD|PASSWD|PWD|SECRET|API_KEY|APIKEY|ACCESS_TOKEN|AUTH_TOKEN|PRIVATE_KEY|CLIENT_SECRET)[A-Z0-9_]*\s*=\s*)(?!(?:your_|example|demo|<|\[REDACTED|\s*$))[^\r\n#]+', '$1[REDACTED]')
  $r = [regex]::Replace($r, '(?i)((?:;|")\s*(?:Password|Pwd|ApiKey|Api_Key|Secret|AccessToken)\s*=\s*)[^;"\r\n]+', '$1[REDACTED]')
  $r = [regex]::Replace($r, '(?i)("(?:password|appPassword|apiKey|api_key|client_secret|access_token|private_key)"\s*:\s*)"[^"]{4,}"', '$1"[REDACTED]"')
  $r = [regex]::Replace($r, 'gh[pousr]_[A-Za-z0-9_]{20,}', '[REDACTED_GH_TOKEN]')
  $r = [regex]::Replace($r, 'sk-[A-Za-z0-9_-]{20,}', '[REDACTED_SK_TOKEN]')
  $r = [regex]::Replace($r, 'AIza[0-9A-Za-z_-]{30,}', '[REDACTED_GCP_KEY]')
  $r = [regex]::Replace($r, '-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----', '[REDACTED_PRIVATE_KEY]')
  return $r
}

function Resolve-CodexExe {
  $native = Join-Path $env:APPDATA "npm\node_modules\@openai\codex\node_modules\@openai\codex-win32-x64\vendor\x86_64-pc-windows-msvc\bin\codex.exe"
  if (Test-Path -LiteralPath $native) { return $native }
  $exe = Get-Command codex.exe -ErrorAction SilentlyContinue
  if ($exe -and $exe.Source) { return $exe.Source }
  $cmd = Get-Command codex.cmd -ErrorAction SilentlyContinue
  if ($cmd -and $cmd.Source) { return $cmd.Source }
  return "codex"
}

function Resolve-ClaudeExe {
  $local = Join-Path $env:USERPROFILE ".local\bin\claude.exe"
  if (Test-Path -LiteralPath $local) { return $local }
  $cmd = Get-Command claude.exe -ErrorAction SilentlyContinue
  if ($cmd -and $cmd.Source) { return $cmd.Source }
  $fallback = Get-Command claude -ErrorAction SilentlyContinue
  if ($fallback -and $fallback.Source -and $fallback.Source -notlike "*.ps1") { return $fallback.Source }
  return "claude"
}

function Resolve-AgyExe {
  $local = Join-Path $env:LOCALAPPDATA "agy\bin\agy.exe"
  if (Test-Path -LiteralPath $local) { return $local }
  $cmd = Get-Command agy.exe -ErrorAction SilentlyContinue
  if ($cmd -and $cmd.Source) { return $cmd.Source }
  return "agy"
}

function Get-CleanCwd {
  $candidates = @()
  if ($env:PUBLIC) { $candidates += (Join-Path $env:PUBLIC "ai-flow-clean-cwd") }
  $sysDrive = if ($env:SystemDrive) { "$($env:SystemDrive)\" } else { "C:\" }
  $candidates += (Join-Path $sysDrive "ai-flow-clean-cwd")

  foreach ($cand in $candidates) {
    try {
      if (-not (Test-Path -LiteralPath $cand)) {
        New-Item -ItemType Directory -Force -Path $cand | Out-Null
      }
      $full = [System.IO.Path]::GetFullPath($cand)
      $ancClean = $true
      $cur = [System.IO.DirectoryInfo]::new($full).Parent
      while ($null -ne $cur) {
        foreach ($marker in @(".git", "CLAUDE.md", "AGENTS.md", ".claude")) {
          if (Test-Path -LiteralPath (Join-Path $cur.FullName $marker)) {
            $ancClean = $false
            break
          }
        }
        if (-not $ancClean) { break }
        $cur = $cur.Parent
      }
      if ($ancClean) {
        foreach ($stray in @(".git", "CLAUDE.md", "AGENTS.md", ".claude")) {
          $sp = Join-Path $full $stray
          if (Test-Path -LiteralPath $sp) {
            Remove-Item -LiteralPath $sp -Recurse -Force -ErrorAction SilentlyContinue
          }
        }
        return $full
      }
    } catch {
      continue
    }
  }
  return $ProjectDir
}

function Quote-GitArg([string]$ArgText) {
  if ($null -eq $ArgText) { return '""' }
  if ($ArgText.Length -gt 0 -and $ArgText -notmatch '[\s"]') { return $ArgText }
  $escaped = $ArgText -replace '(\\*)"', '$1$1\"'
  $escaped = $escaped -replace '(\\+)$', '$1$1'
  return '"' + $escaped + '"'
}

function Invoke-GitDirect {
  param(
    [string[]]$GitArgs,
    [hashtable]$ExtraEnv = @{},
    [string]$WorkDir = $ProjectDir,
    [switch]$AllowNonZero
  )
  $psi = [System.Diagnostics.ProcessStartInfo]::new()
  $psi.FileName = "git.exe"
  $psi.WorkingDirectory = $WorkDir
  $psi.UseShellExecute = $false
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.StandardOutputEncoding = $u8
  $psi.StandardErrorEncoding = $u8
  $psi.Arguments = ($GitArgs | ForEach-Object { Quote-GitArg $_ }) -join " "

  foreach ($k in $ExtraEnv.Keys) {
    $psi.EnvironmentVariables[$k] = [string]$ExtraEnv[$k]
  }

  $proc = [System.Diagnostics.Process]::Start($psi)
  $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
  $stderrTask = $proc.StandardError.ReadToEndAsync()
  $proc.WaitForExit()
  $outText = $stdoutTask.GetAwaiter().GetResult()
  $errText = $stderrTask.GetAwaiter().GetResult()

  if (-not $AllowNonZero -and $proc.ExitCode -ne 0) {
    throw "git $($GitArgs[0]) failed (exit=$($proc.ExitCode)): $($errText.Trim())"
  }
  return [pscustomobject]@{
    ExitCode = $proc.ExitCode
    Stdout   = $outText
    Stderr   = $errText
  }
}

function Get-GitContext {
  $probe = Invoke-GitDirect -GitArgs @("rev-parse", "--is-inside-work-tree") -AllowNonZero
  if ($probe.ExitCode -eq 0 -and $probe.Stdout.Trim() -eq "true") {
    $excl = (Invoke-GitDirect -GitArgs @("rev-parse", "--git-path", "info/exclude")).Stdout.Trim()
    $idx  = (Invoke-GitDirect -GitArgs @("rev-parse", "--git-path", "index")).Stdout.Trim()
    return [pscustomobject]@{
      IsRealGit   = $true
      ExcludePath = Resolve-FullPath $excl
      IndexPath   = Resolve-FullPath $idx
      ExtraEnv    = @{}
    }
  }

  # Initialize bare shadow repo so non-git folders get identical <40ms tree snapshots & diffs
  $shadowDir = Resolve-FullPath ".ai-workflow\shadow.git"
  if (-not (Test-Path -LiteralPath (Join-Path $shadowDir "HEAD"))) {
    [void][System.IO.Directory]::CreateDirectory($shadowDir)
    [void](Invoke-GitDirect -GitArgs @("init", "--bare", "-q", $shadowDir))
  }
  return [pscustomobject]@{
    IsRealGit   = $false
    ExcludePath = Join-Path $shadowDir "info\exclude"
    IndexPath   = Join-Path $shadowDir "index"
    ExtraEnv    = @{
      GIT_DIR       = $shadowDir
      GIT_WORK_TREE = $ProjectDir
    }
  }
}

function Ensure-WorkflowInit {
  $wf = Resolve-FullPath ".ai-workflow"
  foreach ($sub in @("", "logs", "snapshots")) {
    $d = if ($sub) { Join-Path $wf $sub } else { $wf }
    if (-not (Test-Path -LiteralPath $d)) {
      [void][System.IO.Directory]::CreateDirectory($d)
    }
  }

  $ledger = Join-Path $wf "ISSUES_LEDGER.md"
  if (-not (Test-Path -LiteralPath $ledger)) {
    Write-Utf8NoBom $ledger "# Immutable Issues Ledger (Append-Only EOF)`n"
  }

  $schemaPath = Join-Path $wf "strict-schema.json"
  if (-not (Test-Path -LiteralPath $schemaPath)) {
    $strictSchema = '{"type":"object","properties":{"ok":{"type":"boolean"},"items":{"type":"array","items":{"type":"object","properties":{"id":{"type":"string"},"s":{"type":"string","enum":["P0","P1","P2"]},"f":{"type":"string"},"w":{"type":"string"},"x":{"type":"string"}},"required":["id","s","f","w","x"],"additionalProperties":false}}},"required":["ok","items"],"additionalProperties":false}'
    Write-Utf8NoBom $schemaPath $strictSchema
  }

  $gctx = Get-GitContext
  if ($gctx.ExcludePath) {
    $exDir = [System.IO.Path]::GetDirectoryName($gctx.ExcludePath)
    if ($exDir -and -not (Test-Path -LiteralPath $exDir)) {
      New-Item -ItemType Directory -Force -Path $exDir | Out-Null
    }
    $existing = if (Test-Path -LiteralPath $gctx.ExcludePath) { [System.IO.File]::ReadAllText($gctx.ExcludePath, $u8) } else { "" }
    if ($existing -notmatch "(?m)^\.ai-workflow/?$") {
      $nl = if ($existing.Length -gt 0 -and -not $existing.EndsWith("`n")) { "`n" } else { "" }
      [System.IO.File]::WriteAllText($gctx.ExcludePath, "$existing$nl.ai-workflow/`n", $u8)
    }
  }
  return $gctx
}

function Get-SecretExclusions {
  $excludedRel = [System.Collections.Generic.List[string]]::new()
  $files = @(Get-ChildItem -LiteralPath $ProjectDir -Recurse -Force -File -ErrorAction SilentlyContinue)

  foreach ($f in $files) {
    $rel = $f.FullName.Substring($ProjectDir.Length).TrimStart('\', '/') -replace '\\', '/'
    if ($rel -match '(?:^|/)(?:\.git|\.ai-workflow)(?:/|$)') { continue }
    $name = $f.Name
    if ($name -eq ".env" -or $name -match '(?i)\.(pem|key|pfx|p12)$') {
      $excludedRel.Add($rel)
    } elseif ($name -like ".env.*" -and $name -notmatch '(?i)\.(example|sample|template|dist|schema)$') {
      $excludedRel.Add($rel)
    }
  }
  return [pscustomobject]@{
    ExcludedFiles = $excludedRel
  }
}

function New-WarmSnapshot([int]$SnapRound = 0, [switch]$SaveRoundSha) {
  $gctx = Ensure-WorkflowInit
  $sec = Get-SecretExclusions
  $guid = [guid]::NewGuid().ToString("N")
  $tmpIdx = Join-Path $env:TEMP "ai-flow-$PID-$guid.idx"
  $tmpExcl = Join-Path $env:TEMP "ai-flow-$PID-$guid.excl"

  try {
    if ($gctx.IndexPath -and (Test-Path -LiteralPath $gctx.IndexPath)) {
      Copy-Item -LiteralPath $gctx.IndexPath -Destination $tmpIdx -Force
    }
    $exclLines = [System.Collections.Generic.List[string]]::new()
    $userExcl = (Invoke-GitDirect -GitArgs @("config", "--get", "core.excludesFile") -ExtraEnv $gctx.ExtraEnv -AllowNonZero).Stdout.Trim()
    if ($userExcl) {
      $expandedExcl = [Environment]::ExpandEnvironmentVariables(($userExcl -replace '^~', $env:USERPROFILE))
      if (Test-Path -LiteralPath $expandedExcl) {
        foreach ($ul in [System.IO.File]::ReadAllLines($expandedExcl, $u8)) { $exclLines.Add($ul) }
      }
    }
    foreach ($rule in @(
      ".ai-workflow/",
      "*.pem",
      "*.key",
      "*.pfx",
      "*.p12",
      ".env",
      ".env.*",
      "!.env.example",
      "!.env.*.example",
      "!.env.sample",
      "!.env.*.sample",
      "!.env.template",
      "!.env.*.template",
      "!.env.dist",
      "!.env.*.dist",
      "!.env.schema",
      "!.env.*.schema"
    )) {
      $exclLines.Add($rule)
    }
    [System.IO.File]::WriteAllText($tmpExcl, (($exclLines -join "`n") + "`n"), $u8)

    $childEnv = @{}
    foreach ($k in $gctx.ExtraEnv.Keys) { $childEnv[$k] = $gctx.ExtraEnv[$k] }
    $childEnv["GIT_INDEX_FILE"] = $tmpIdx

    $baseGitCfg = @("-c", "core.autocrlf=false", "-c", "core.excludesFile=$tmpExcl")
    $addArgs = [System.Collections.Generic.List[string]]::new()
    foreach ($cfg in $baseGitCfg) { $addArgs.Add($cfg) }
    $addArgs.Add("add")
    $addArgs.Add("-A")
    $addArgs.Add("--")
    $addArgs.Add(".")

    # If .gitignore explicitly negated any secret file (!.env.local), exclude it literally so [id] brackets are safe
    foreach ($sRel in $sec.ExcludedFiles) {
      $chk = Invoke-GitDirect -GitArgs ($baseGitCfg + @("check-ignore", "-q", "--", $sRel)) -ExtraEnv $childEnv -AllowNonZero
      if ($chk.ExitCode -ne 0) {
        $addArgs.Add(":(exclude,literal)$sRel")
      }
    }

    [void](Invoke-GitDirect -GitArgs $addArgs.ToArray() -ExtraEnv $childEnv)
    $treeSha = (Invoke-GitDirect -GitArgs @("write-tree") -ExtraEnv $childEnv).Stdout.Trim()

    if ($sec.ExcludedFiles.Count -gt 0) {
      Write-Utf8NoBom ".ai-workflow\snapshots\excluded_secrets.txt" (($sec.ExcludedFiles -join "`n") + "`n")
    } else {
      Remove-Item -LiteralPath (Resolve-FullPath ".ai-workflow\snapshots\excluded_secrets.txt") -Force -ErrorAction SilentlyContinue
    }
    if ($SaveRoundSha -and $SnapRound -ge 0) {
      Write-Utf8NoBom ".ai-workflow\snapshots\r$SnapRound.sha" "$treeSha`n"
    }
    return $treeSha
  } finally {
    Remove-Item -LiteralPath $tmpIdx -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath "$tmpIdx.lock" -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $tmpExcl -Force -ErrorAction SilentlyContinue
  }
}

function Start-CmdProcess {
  param(
    [string]$ExePath,
    [string]$CliArgs,
    [string]$InputPath,
    [string]$StdoutPath,
    [string]$StderrPath,
    [string]$WorkDir = $ProjectDir
  )
  $psi = [System.Diagnostics.ProcessStartInfo]::new()
  $psi.FileName = "cmd.exe"
  $psi.WorkingDirectory = $WorkDir
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $inClause = if ($InputPath) { "< `"$InputPath`"" } else { "< NUL" }
  $psi.Arguments = "/d /s /c `"`"$ExePath`" $CliArgs $inClause > `"$StdoutPath`" 2> `"$StderrPath`"`""
  return [System.Diagnostics.Process]::Start($psi)
}

function Resolve-TreeOrEmpty([hashtable]$ExtraEnv, [string]$RevSpec) {
  $res = Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$RevSpec^{tree}") -ExtraEnv $ExtraEnv -AllowNonZero
  if ($res.ExitCode -eq 0) { return $res.Stdout.Trim() }
  return $EMPTY_TREE_SHA
}

switch ($Action) {
  "init" {
    $gctx = Ensure-WorkflowInit
    Write-Output "INIT_OK realGit=$($gctx.IsRealGit) claude=$(Resolve-ClaudeExe) codex=$(Resolve-CodexExe) agy=$(Resolve-AgyExe)"
  }

  "snapshot" {
    $sha = New-WarmSnapshot -SnapRound $Round -SaveRoundSha
    Write-Output $sha
  }

  "map" {
    [void](Ensure-WorkflowInit)
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine("# Workspace Map (Deterministic 0-Token Extract)")

    # Include compact project rules if CLAUDE.md or AGENTS.md exists in root
    foreach ($ruleFile in @("CLAUDE.md", "AGENTS.md")) {
      $rp = Join-Path $ProjectDir $ruleFile
      if (Test-Path -LiteralPath $rp) {
        $rLines = [System.IO.File]::ReadAllLines($rp, $u8) | Select-Object -First 60
        [void]$sb.AppendLine("`n## Project Guidelines ($ruleFile)")
        [void]$sb.AppendLine((Redact-Secrets ($rLines -join "`n")))
      }
    }

    [void]$sb.AppendLine("`n## Directory & File Tree")
    $allItems = @(Get-ChildItem -LiteralPath $ProjectDir -Recurse -File -ErrorAction SilentlyContinue |
      Where-Object {
        $relItem = $_.FullName.Substring($ProjectDir.Length).TrimStart('\', '/') -replace '\\', '/'
        $relItem -notmatch '(?:^|/)(?:\.git|\.ai-workflow|node_modules|bin|obj|\.vs|dist|build|target|__pycache__|\.next|coverage)(?:/|$)' -and
        ($_.Name -notmatch '(?i)\.(?:pem|key|pfx|p12|dll|exe|pdb|png|jpg|jpeg|gif|ico|woff2?|ttf|zip)$') -and
        (-not ($_.Name -eq ".env" -or ($_.Name -like ".env.*" -and $_.Name -notmatch '(?i)\.(example|sample|template|dist|schema)$')))
      } |
      Select-Object -First 160)

    foreach ($it in $allItems) {
      $rel = $it.FullName.Substring($ProjectDir.Length).TrimStart('\', '/') -replace '\\', '/'
      [void]$sb.AppendLine("- $rel")
    }
    Write-Utf8NoBom ".ai-workflow\REPO_MAP.md" $sb.ToString()

    $anyTruncated = $false
    if ($Targets -and @($Targets).Count -gt 0) {
      $tsb = [System.Text.StringBuilder]::new()
      [void]$tsb.AppendLine("# Target Code Slice")
      $budget = 600
      foreach ($t in $Targets) {
        if ($budget -le 0) { $anyTruncated = $true; break }
        $rawTarget = $t
        $startLine = 1
        $endLineReq = 0
        if ($rawTarget -match '^(.*?):(\d+)(?:-(\d+))?$' -and $Matches[1].Length -gt 1) {
          $rawTarget = $Matches[1]
          $startLine = [Math]::Max(1, [int]$Matches[2])
          if ($Matches[3]) { $endLineReq = [int]$Matches[3] }
        }
        $tp = Resolve-FullPath $rawTarget
        if ([string]::IsNullOrWhiteSpace($tp) -or -not (Test-Path -LiteralPath $tp)) { continue }
        $itemObj = Get-Item -LiteralPath $tp -Force
        if (-not $itemObj.PSIsContainer) {
          $rel = if ($tp.StartsWith($ProjectDir, [System.StringComparison]::OrdinalIgnoreCase)) {
            $tp.Substring($ProjectDir.Length).TrimStart('\', '/') -replace '\\', '/'
          } else { $itemObj.Name }
          if ($itemObj.Name -eq ".env" -or ($itemObj.Name -like ".env.*" -and $itemObj.Name -notmatch '(?i)\.(example|sample|template|dist|schema)$') -or $itemObj.Name -match '(?i)\.(?:pem|key|pfx|p12)$') { continue }
          $lines = [System.IO.File]::ReadAllLines($tp, $u8)
          $sIdx = [Math]::Min([Math]::Max(0, $startLine - 1), [Math]::Max(0, $lines.Length - 1))
          $maxAvail = $lines.Length - $sIdx
          $reqCount = if ($endLineReq -ge $startLine) { [Math]::Min($maxAvail, ($endLineReq - $startLine + 1)) } else { [Math]::Min($maxAvail, 250) }
          $take = [Math]::Min($reqCount, $budget)
          $eLine = $sIdx + $take
          if ($sIdx -gt 0 -or $eLine -lt $lines.Length) { $anyTruncated = $true }
          [void]$tsb.AppendLine("`n### $rel ($($sIdx + 1)..$eLine of $($lines.Length))")
          [void]$tsb.AppendLine('```')
          for ($idx = $sIdx; $idx -lt $eLine; $idx++) {
            [void]$tsb.AppendLine("$($idx + 1): $(Redact-Secrets $lines[$idx])")
          }
          [void]$tsb.AppendLine('```')
          if ($eLine -lt $lines.Length) {
            [void]$tsb.AppendLine("[TRUNCATED AT LINE $eLine OF $($lines.Length) -- use -Profile review (Read,Grep,Glob) or -Targets '${rel}:$($eLine + 1)-$($lines.Length)' if remaining lines are needed]")
          }
          $budget -= $take
        }
      }
      Write-Utf8NoBom ".ai-workflow\TARGET_SLICE.md" $tsb.ToString()
    }
    Write-Output "MAP_OK files=$($allItems.Count) truncated=$anyTruncated"
  }

  "slice-diff" {
    $gctx = Ensure-WorkflowInit
    $envMap = $gctx.ExtraEnv
    $currWtSha = New-WarmSnapshot -SnapRound $Round -SaveRoundSha

    $effScope = $Scope
    $r1ScopeFile = Resolve-FullPath ".ai-workflow\snapshots\r1_scope.txt"
    if ($effScope -eq "auto") {
      if (-not [string]::IsNullOrWhiteSpace($Commit)) { $effScope = "commit" }
      elseif (-not [string]::IsNullOrWhiteSpace($Base)) { $effScope = "base" }
      elseif (-not $gctx.IsRealGit) { $effScope = "uncommitted" }
      elseif ($Round -ge 2 -and (Test-Path -LiteralPath $r1ScopeFile)) {
        $savedScope = (Read-Utf8 $r1ScopeFile).Trim()
        $effScope = if ($savedScope) { $savedScope } else { "uncommitted" }
      } else {
        $porcelain = (Invoke-GitDirect -GitArgs @("status", "--porcelain") -AllowNonZero).Stdout.Trim()
        $effScope = if ($porcelain) { "uncommitted" } else { "ahead" }
        Write-Utf8NoBom $r1ScopeFile "$effScope`n"
      }
    }

    $baseTree = $EMPTY_TREE_SHA
    $targetTree = $currWtSha

    $cTree = ""
    $r0Wt = ""
    if ($effScope -eq "commit") {
      if ([string]::IsNullOrWhiteSpace($Commit)) { throw "-Commit is required when Scope is 'commit'." }
      [void](Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$Commit^{commit}") -ExtraEnv $envMap)
      $r0File = Resolve-FullPath ".ai-workflow\snapshots\r0_wt.sha"
      if ($Round -le 1 -or -not (Test-Path -LiteralPath $r0File)) {
        Write-Utf8NoBom ".ai-workflow\snapshots\r0_wt.sha" "$currWtSha`n"
      }
      $r0Wt = (Read-Utf8 ".ai-workflow\snapshots\r0_wt.sha").Trim()
      $cParent = Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$Commit~1^{tree}") -ExtraEnv $envMap -AllowNonZero
      $baseTree = if ($cParent.ExitCode -eq 0) { $cParent.Stdout.Trim() } else { $EMPTY_TREE_SHA }
      $cTree = Resolve-TreeOrEmpty $envMap $Commit
      $targetTree = if ($Round -le 1 -or $cTree -ne $r0Wt) { $cTree } else { $currWtSha }
    } elseif ($effScope -eq "base") {
      if ([string]::IsNullOrWhiteSpace($Base)) { throw "-Base is required when Scope is 'base'." }
      [void](Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$Base^{commit}") -ExtraEnv $envMap)
      $mb = Invoke-GitDirect -GitArgs @("merge-base", $Base, "HEAD") -ExtraEnv $envMap -AllowNonZero
      $baseTree = if ($mb.ExitCode -eq 0) { Resolve-TreeOrEmpty $envMap $mb.Stdout.Trim() } else { Resolve-TreeOrEmpty $envMap $Base }
    } elseif ($effScope -eq "ahead") {
      $defBranch = ""
      foreach ($candRef in @("origin/HEAD", "main", "master", "origin/main", "origin/master")) {
        if ((Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$candRef^{commit}") -ExtraEnv $envMap -AllowNonZero).ExitCode -eq 0) {
          $defBranch = $candRef
          break
        }
      }
      if ($defBranch) {
        $mb = Invoke-GitDirect -GitArgs @("merge-base", $defBranch, "HEAD") -ExtraEnv $envMap -AllowNonZero
        $baseTree = if ($mb.ExitCode -eq 0) { Resolve-TreeOrEmpty $envMap $mb.Stdout.Trim() } else { Resolve-TreeOrEmpty $envMap "HEAD" }
      } else {
        $baseTree = Resolve-TreeOrEmpty $envMap "HEAD"
      }
      if ($Round -le 1) { $targetTree = Resolve-TreeOrEmpty $envMap "HEAD" }
    } else {
      $baseTree = Resolve-TreeOrEmpty $envMap "HEAD"
    }

    $outSb = [System.Text.StringBuilder]::new()
    $exclSecFile = Resolve-FullPath ".ai-workflow\snapshots\excluded_secrets.txt"
    if (Test-Path -LiteralPath $exclSecFile) {
      foreach ($srel in ([System.IO.File]::ReadAllLines($exclSecFile, $u8) | Where-Object { $_ })) {
        [void]$outSb.AppendLine("[EXCLUDED SECRET FILE PRESENT ON DISK: $srel]")
      }
    }

    $statText = (Invoke-GitDirect -GitArgs @("diff", "--stat", "-M", $baseTree, $targetTree) -ExtraEnv $envMap).Stdout.Trim()
    [void]$outSb.AppendLine("## Modified File Stat Manifest")
    [void]$outSb.AppendLine($(if ($statText) { $statText } else { "(no changes)" }))
    if ($effScope -eq "commit" -and $Round -ge 2 -and $cTree -ne $r0Wt) {
      $fixStat = (Invoke-GitDirect -GitArgs @("diff", "--stat", "-M", $r0Wt, $currWtSha) -ExtraEnv $envMap).Stdout.Trim()
      [void]$outSb.AppendLine("## Applied Fix Stat Manifest")
      [void]$outSb.AppendLine($(if ($fixStat) { $fixStat } else { "(no fix changes)" }))
    }

    $noiseExcludes = @(
      ":(exclude,glob)**/*lock.json",
      ":(exclude,glob)**/*.lock",
      ":(exclude,glob)**/pnpm-lock.yaml",
      ":(exclude,glob)**/*.min.js",
      ":(exclude,glob)**/*.min.css",
      ":(exclude,glob)**/*.map"
    )

    # Lockfile security summary (<= 15 lines)
    $lockDiff = (Invoke-GitDirect -GitArgs @("diff", "-U0", $baseTree, $targetTree, "--", ":(glob)**/*lock*", ":(glob)**/pnpm-lock.yaml") -ExtraEnv $envMap -AllowNonZero).Stdout
    if ($lockDiff) {
      $secLines = $lockDiff -split "`r?`n" | Where-Object { $_ -match '^[+-]\s*.*(?:resolved|integrity|git\+|file:|http://)' } | Select-Object -First 15
      if ($secLines) {
        [void]$outSb.AppendLine("`n## Lockfile Integrity & Registry Summary")
        [void]$outSb.AppendLine(($secLines -join "`n"))
      }
    }

    $cumArgs = @("diff", "-M", "-U5", $baseTree, $targetTree, "--", ".") + $noiseExcludes
    $cumDiff = (Invoke-GitDirect -GitArgs $cumArgs -ExtraEnv $envMap).Stdout
    $cumLineCount = @($cumDiff -split "`r?`n").Count

    $prevRound = $Round - 1
    $prevShaPath = Resolve-FullPath ".ai-workflow\snapshots\r$prevRound.sha"

    if ($effScope -eq "commit" -and $FullCumulative) {
      $r0Wt = (Read-Utf8 ".ai-workflow\snapshots\r0_wt.sha").Trim()
      $cTree = Resolve-TreeOrEmpty $envMap $Commit
      if ($cTree -eq $r0Wt) {
        [void]$outSb.AppendLine("`n## Cumulative Commit + Fix Diff")
        [void]$outSb.AppendLine((Redact-Secrets $cumDiff))
      } else {
        $origDiff = (Invoke-GitDirect -GitArgs (@("diff", "-M", "-U5", $baseTree, $cTree, "--", ".") + $noiseExcludes) -ExtraEnv $envMap).Stdout
        $fixDiff  = (Invoke-GitDirect -GitArgs (@("diff", "-M", "-U5", $r0Wt, $currWtSha, "--", ".") + $noiseExcludes) -ExtraEnv $envMap).Stdout
        [void]$outSb.AppendLine("`n## Original Commit ($Commit)")
        [void]$outSb.AppendLine((Redact-Secrets $origDiff))
        [void]$outSb.AppendLine("`n## Applied Fix Delta")
        [void]$outSb.AppendLine((Redact-Secrets $fixDiff))
      }
    } elseif (-not $FullCumulative -and $Round -ge 2 -and ($cumLineCount -gt 300 -or ($effScope -eq "commit" -and $cTree -ne $r0Wt)) -and (Test-Path -LiteralPath $prevShaPath)) {
      $deltaFrom = if ($effScope -eq "commit" -and $Round -eq 2) { (Read-Utf8 ".ai-workflow\snapshots\r0_wt.sha").Trim() } else { (Read-Utf8 $prevShaPath).Trim() }
      $deltaArgs = @("diff", "-M", "-U15", $deltaFrom, $currWtSha, "--", ".") + $noiseExcludes
      $deltaDiff = (Invoke-GitDirect -GitArgs $deltaArgs -ExtraEnv $envMap).Stdout
      [void]$outSb.AppendLine("`n## Inter-Round Delta (R$prevRound -> R$Round)")
      [void]$outSb.AppendLine((Redact-Secrets $deltaDiff))

      # Extract changed function/type identifiers for 1-hop caller context (<= 60 lines)
      $syms = [System.Collections.Generic.HashSet[string]]::new()
      foreach ($dl in ($deltaDiff -split "`r?`n")) {
        if ($dl -match '^(?:@@.*@@\s*|[+-]\s*)(?:public|private|protected|internal|static|async|function|def|fn|class|interface|module|task)\s+.*?\b([A-Za-z_][A-Za-z0-9_]{3,})\s*(?:\(|<|\{|$)') {
          [void]$syms.Add($Matches[1])
        }
        if ($syms.Count -ge 6) { break }
      }
      if ($syms.Count -gt 0) {
        $callerLines = [System.Collections.Generic.List[string]]::new()
        foreach ($sym in $syms) {
          if ($callerLines.Count -ge 60) { break }
          $grepArgs = @("grep", "-n", "-I", "-F", "-e", $sym, $currWtSha, "--", ".") + $noiseExcludes
          $gRes = Invoke-GitDirect -GitArgs $grepArgs -ExtraEnv $envMap -AllowNonZero
          if ($gRes.ExitCode -eq 0 -and $gRes.Stdout) {
            foreach ($gl in ($gRes.Stdout -split "`r?`n" | Select-Object -First 12)) {
              if ($gl -and $callerLines.Count -lt 60) { $callerLines.Add((Redact-Secrets $gl)) }
            }
          }
        }
        if ($callerLines.Count -gt 0) {
          [void]$outSb.AppendLine("`n## 1-Hop Workspace Callers & References")
          [void]$outSb.AppendLine(($callerLines -join "`n"))
        }
      }
    } else {
      [void]$outSb.AppendLine("`n## Target Diff")
      [void]$outSb.AppendLine((Redact-Secrets $cumDiff))
    }

    if (Test-Path -LiteralPath (Join-Path $ProjectDir ".gitmodules")) {
      $subDiff = (Invoke-GitDirect -GitArgs @("diff", "--submodule=diff") -AllowNonZero).Stdout.Trim()
      if ($subDiff) {
        [void]$outSb.AppendLine("`n## Submodule Diff")
        [void]$outSb.AppendLine((Redact-Secrets $subDiff))
      }
    }

    $dest = if ($OutFile) { $OutFile } else { ".ai-workflow\DIFF_SLICE.md" }
    Write-Utf8NoBom $dest $outSb.ToString()
    Write-Output "SLICE_OK scope=$effScope cumLines=$cumLineCount out=$dest"
  }

  "pack" {
    [void](Ensure-WorkflowInit)
    $sb = [System.Text.StringBuilder]::new()

    if (-not [string]::IsNullOrWhiteSpace($Header)) {
      $hdrFull = Resolve-FullPath $Header
      $hdrText = if ($hdrFull -and (Test-Path -LiteralPath $hdrFull)) { Read-Utf8 $Header } else { $Header }
      [void]$sb.AppendLine($hdrText.Trim())
      [void]$sb.AppendLine("")
    }

    $specFull = Resolve-FullPath $SpecFile
    if (-not [string]::IsNullOrWhiteSpace($specFull) -and (Test-Path -LiteralPath $specFull)) {
      $rawSpec = Read-Utf8 $SpecFile
      if (-not [string]::IsNullOrWhiteSpace($Milestone)) {
        # Fence-aware ## section splitter so ## inside ```/~~~ code blocks never truncates a milestone
        $sections = [System.Collections.Generic.List[string]]::new()
        $curSec = [System.Text.StringBuilder]::new()
        $inFence = $false
        $fenceChar = ""
        foreach ($sLine in ($rawSpec -split "`r?`n")) {
          if ($sLine -match '^\s*(`{3,}|~{3,})') {
            $mk = $Matches[1].Substring(0, 3)
            if (-not $inFence) { $inFence = $true; $fenceChar = $mk }
            elseif ($mk -eq $fenceChar) { $inFence = $false; $fenceChar = "" }
          } elseif (-not $inFence -and $sLine -match '^##\s+' -and $curSec.Length -gt 0) {
            $sections.Add($curSec.ToString())
            [void]$curSec.Clear()
          }
          [void]$curSec.AppendLine($sLine)
        }
        if ($curSec.Length -gt 0) { $sections.Add($curSec.ToString()) }

        [void]$sb.AppendLine("## Scoped Design Specification ($Milestone)")
        $matchedMilestone = $false
        foreach ($sec in $sections) {
          if ([string]::IsNullOrWhiteSpace($sec)) { continue }
          if ($sec -match '(?im)^##\s+.*(?:Global|Shared|Invariant|Contract|Architecture|Overview|DO-NOT)' -or $sec -notmatch '(?m)^##\s+') {
            [void]$sb.AppendLine($sec.Trim())
            [void]$sb.AppendLine("")
          } elseif ($sec -match "(?im)^##\s+.*\b$([regex]::Escape($Milestone))\b") {
            [void]$sb.AppendLine($sec.Trim())
            [void]$sb.AppendLine("")
            $matchedMilestone = $true
          }
        }
        if (-not $matchedMilestone) {
          [void]$sb.AppendLine($rawSpec.Trim())
          [void]$sb.AppendLine("")
        }
      } else {
        [void]$sb.AppendLine($rawSpec.Trim())
        [void]$sb.AppendLine("")
      }
    }

    $ledgerText = Read-Utf8 ".ai-workflow\ISSUES_LEDGER.md"
    if (-not [string]::IsNullOrWhiteSpace($ledgerText)) {
      [void]$sb.AppendLine($ledgerText.Trim())
      [void]$sb.AppendLine("")
    }

    $tailFull = Resolve-FullPath $TailFile
    if (-not [string]::IsNullOrWhiteSpace($tailFull) -and (Test-Path -LiteralPath $tailFull)) {
      [void]$sb.AppendLine((Read-Utf8 $TailFile).Trim())
      [void]$sb.AppendLine("")
    }

    $dest = if ($OutFile) { $OutFile } else { ".ai-workflow\PROMPT_PACK.md" }
    Write-Utf8NoBom $dest $sb.ToString()
    Write-Output "PACK_OK bytes=$([System.Text.Encoding]::UTF8.GetByteCount($sb.ToString())) out=$dest"
  }

  "ledger-append" {
    [void](Ensure-WorkflowInit)
    $ledgerPath = Resolve-FullPath ".ai-workflow\ISSUES_LEDGER.md"
    $cleanTrace = ($Trace -replace '\r?\n', ' ').Trim()
    $cleanStatus = ($Status -replace '\r?\n', ' ').Trim()
    $entry = "R$Round | $FindingId | $Severity | $Location | $cleanTrace | $cleanStatus`n"
    $existing = [System.IO.File]::ReadAllText($ledgerPath, $u8)
    $prefixNl = if ($existing.Length -gt 0 -and -not $existing.EndsWith("`n")) { "`n" } else { "" }
    [System.IO.File]::WriteAllText($ledgerPath, "$existing$prefixNl$entry", $u8)
    Write-Output "LEDGER_APPENDED $FindingId"
  }

  "verify" {
    if ([string]::IsNullOrWhiteSpace($CommandLine)) {
      throw "-CommandLine is required for verify."
    }
    [void](Ensure-WorkflowInit)
    $rawLog = Resolve-FullPath ".ai-workflow\logs\verify-raw.log"
    $errLog = Resolve-FullPath ".ai-workflow\logs\verify-err.log"
    $combinedLog = Resolve-FullPath ".ai-workflow\logs\verify-combined.log"

    $runCmd = Resolve-FullPath ".ai-workflow\logs\verify-run.cmd"
    Write-Utf8NoBom $runCmd "@echo off`r`n$CommandLine`r`n"

    $vPsi = [System.Diagnostics.ProcessStartInfo]::new()
    $vPsi.FileName = "cmd.exe"
    $vPsi.WorkingDirectory = $ProjectDir
    $vPsi.UseShellExecute = $false
    $vPsi.CreateNoWindow = $true
    $vPsi.Arguments = "/d /s /c `"`"$runCmd`" < NUL > `"$rawLog`" 2> `"$errLog`"`""
    $proc = [System.Diagnostics.Process]::Start($vPsi)
    $proc.WaitForExit()
    $code = $proc.ExitCode

    $outStr = Read-Utf8 $rawLog
    $errStr = Read-Utf8 $errLog
    $fullText = Redact-Secrets (($outStr + "`n" + $errStr).Trim())
    Write-Utf8NoBom $combinedLog $fullText
    $lines = @(if ($fullText) { $fullText -split "`r?`n" })

    if ($code -eq 0) {
      $warns = @($lines | Where-Object { $_ -match '(?i)\bwarning\b' } | Select-Object -Unique | Select-Object -First 12)
      $tail = @($lines | Select-Object -Last 6)
      Write-Output "VERIFY_PASS exit=0 totalLines=$($lines.Count) uniqueWarnings=$($warns.Count)"
      foreach ($w in $warns) { Write-Output "  WARN: $w" }
      foreach ($t in $tail) { if ($t.Trim()) { Write-Output "  $t" } }
    } else {
      Write-Output "VERIFY_FAIL exit=$code totalLines=$($lines.Count) (raw: .ai-workflow/logs/verify-combined.log)"
      $shownHeaders = [System.Collections.Generic.HashSet[string]]::new()
      $emitted = 0
      for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($shownHeaders.Count -ge 5 -or $emitted -ge 35) { break }
        if ($lines[$i] -match '(?i)(?:\berror\b|exception:|FAIL|failed|traceback|syntaxerror)') {
          $norm = ($lines[$i] -replace '\d+', '#').Trim()
          if ($shownHeaders.Add($norm)) {
            $end = [Math]::Min($lines.Count - 1, $i + 5)
            for ($j = $i; $j -le $end; $j++) {
              Write-Output "  $($lines[$j])"
              $emitted++
            }
          }
        }
      }
      Write-Output "  --- TAIL ---"
      foreach ($t in ($lines | Select-Object -Last 20)) {
        if ($t.Trim()) { Write-Output "  $t" }
      }
      exit $code
    }
  }

  "ask-claude" {
    $inFull = Resolve-FullPath $InFile
    if ([string]::IsNullOrWhiteSpace($inFull) -or -not (Test-Path -LiteralPath $inFull)) { throw "Input file not found: '$InFile'" }

    $tempMode = $ZeroTouchTemp.IsPresent
    if (-not $tempMode) { [void](Ensure-WorkflowInit) }
    $outFull = if ($OutFile) { Resolve-FullPath $OutFile } elseif ($tempMode) { Join-Path $env:TEMP "claude-out-$PID.md" } else { Resolve-FullPath ".ai-workflow\CLAUDE_OUT.md" }
    $errFull = if ($tempMode) { Join-Path $env:TEMP "claude-err-$PID.log" } else { Resolve-FullPath ".ai-workflow\logs\claude.err" }

    $claudeExe = Resolve-ClaudeExe
    $flags = [System.Collections.Generic.List[string]]::new()
    $flags.Add("-p")
    if ($Model) { $flags.Add("--model `"$Model`"") }

    $workDir = $ProjectDir
    if ($Profile -eq "brain") {
      $flags.Add("--tools=`"`"")
      $workDir = Get-CleanCwd
    } elseif ($Profile -eq "review") {
      $flags.Add("--permission-mode plan")
      $flags.Add("--tools=`"Read,Grep,Glob`"")
    } else {
      $flags.Add("--permission-mode bypassPermissions")
    }

    $flags.Add("--disable-slash-commands")
    if (-not $AllowMcp) { $flags.Add("--strict-mcp-config") }
    $flags.Add("--no-chrome")
    $flags.Add("--exclude-dynamic-system-prompt-sections")
    if (-not $KeepSession) { $flags.Add("--no-session-persistence") }
    $flags.Add("--effort $Effort")

    try {
      $proc = Start-CmdProcess -ExePath $claudeExe -CliArgs ($flags -join " ") -InputPath $inFull -StdoutPath $outFull -StderrPath $errFull -WorkDir $workDir
      $proc.WaitForExit()
      if ($proc.ExitCode -ne 0) {
        $errMsg = Read-Utf8 $errFull
        throw "claude failed (exit=$($proc.ExitCode)): $errMsg"
      }
      if ($tempMode -and -not $OutFile) {
        Write-Output (Read-Utf8 $outFull)
      } else {
        Write-Output "CLAUDE_OK profile=$Profile out=$outFull"
      }
    } finally {
      if ($tempMode) {
        if (-not $OutFile) { Remove-Item -LiteralPath $outFull -Force -ErrorAction SilentlyContinue }
        Remove-Item -LiteralPath $errFull -Force -ErrorAction SilentlyContinue
      }
    }
  }

  "ask-codex" {
    $gctx = Ensure-WorkflowInit
    $inFull = Resolve-FullPath $InFile
    if ([string]::IsNullOrWhiteSpace($inFull) -or -not (Test-Path -LiteralPath $inFull)) { throw "Input file not found: '$InFile'" }
    $outFull = if ($OutFile) { Resolve-FullPath $OutFile } else { Resolve-FullPath ".ai-workflow\CODEX_OUT.md" }
    $stdoutLog = Resolve-FullPath ".ai-workflow\logs\codex-stdout.log"
    $errFull = Resolve-FullPath ".ai-workflow\logs\codex.err"

    $codexExe = Resolve-CodexExe
    $flags = [System.Collections.Generic.List[string]]::new()
    $flags.Add("exec")
    if ($Mode -eq "readonly") {
      $flags.Add("-s read-only")
    } else {
      $flags.Add("-s workspace-write")
      $flags.Add("-c `"approval_policy='never'`"")
    }
    $flags.Add("--ephemeral")
    $flags.Add("-c `"mcp_servers={}`"")
    $flags.Add("-c `"plugins={}`"")
    $flags.Add("-c `"notify=[]`"")
    $flags.Add("--disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation")
    if (-not $gctx.IsRealGit) { $flags.Add("--skip-git-repo-check") }
    if ($Model) { $flags.Add("-m `"$Model`"") }
    $flags.Add("-c `"model_reasoning_effort='$Effort'`"")
    if ($SchemaFile) {
      $sf = Resolve-FullPath $SchemaFile
      $flags.Add("--output-schema `"$sf`"")
    }
    $flags.Add("-o `"$outFull`"")
    $flags.Add("-")

    $proc = Start-CmdProcess -ExePath $codexExe -CliArgs ($flags -join " ") -InputPath $inFull -StdoutPath $stdoutLog -StderrPath $errFull -WorkDir $ProjectDir
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 0) {
      $errMsg = Read-Utf8 $errFull
      throw "codex failed (exit=$($proc.ExitCode)): $errMsg"
    }
    Write-Output "CODEX_OK mode=$Mode out=$outFull"
  }

  "ask-agy" {
    [void](Ensure-WorkflowInit)
    $inFull = Resolve-FullPath $InFile
    if ([string]::IsNullOrWhiteSpace($inFull) -or -not (Test-Path -LiteralPath $inFull)) {
      throw "Input file not found: '$InFile'"
    }
    $inContent = Read-Utf8 $inFull
    if ([string]::IsNullOrWhiteSpace($inContent)) {
      throw "Refusing to invoke agy with empty/whitespace stdin (prevents interactive TUI hang)."
    }
    $outFull = if ($OutFile) { Resolve-FullPath $OutFile } else { Resolve-FullPath ".ai-workflow\AGY_OUT.json" }
    $rawJson = Resolve-FullPath ".ai-workflow\logs\agy-raw.json"
    $errFull = Resolve-FullPath ".ai-workflow\logs\agy.err"
    $sf = if ($SchemaFile) { Resolve-FullPath $SchemaFile } else { Resolve-FullPath ".ai-workflow\strict-schema.json" }

    $agyExe = Resolve-AgyExe
    $cliArgs = "--mode plan --disable-slash-commands --effort $Effort --output-format json --json-schema `"$sf`""
    if ($Model) { $cliArgs = "--model `"$Model`" $cliArgs" }

    $proc = Start-CmdProcess -ExePath $agyExe -CliArgs $cliArgs -InputPath $inFull -StdoutPath $rawJson -StderrPath $errFull -WorkDir $ProjectDir
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 0) {
      throw "agy failed (exit=$($proc.ExitCode)): $(Read-Utf8 $errFull)"
    }
    $doc = (Read-Utf8 $rawJson) | ConvertFrom-Json
    $docStatus = if ($null -ne $doc -and $doc.PSObject.Properties["status"]) { [string]$doc.status } else { "" }
    if ($docStatus -ne "SUCCESS") {
      throw "agy returned non-SUCCESS status: $docStatus"
    }
    if (-not $doc.PSObject.Properties["structured_output"] -or $null -eq $doc.structured_output) {
      throw "agy response missing structured_output."
    }
    $structuredJson = $doc.structured_output | ConvertTo-Json -Depth 10 -Compress
    Write-Utf8NoBom $outFull $structuredJson
    Write-Output "AGY_OK out=$outFull"
  }

  "parallel-review" {
    $gctx = Ensure-WorkflowInit
    $inFull = Resolve-FullPath $InFile
    if ([string]::IsNullOrWhiteSpace($inFull) -or -not (Test-Path -LiteralPath $inFull)) { throw "Input file not found: '$InFile'" }

    $cOut = if ($ClaudeOutFile) { Resolve-FullPath $ClaudeOutFile } else { Resolve-FullPath ".ai-workflow\CLAUDE_REVIEW.md" }
    $xOut = if ($CodexOutFile) { Resolve-FullPath $CodexOutFile } else { Resolve-FullPath ".ai-workflow\CODEX_REVIEW.md" }
    $cErr = Resolve-FullPath ".ai-workflow\logs\claude-par.err"
    $xStdout = Resolve-FullPath ".ai-workflow\logs\codex-par-stdout.log"
    $xErr = Resolve-FullPath ".ai-workflow\logs\codex-par.err"

    $cFlags = if ($Profile -eq "brain") {
      "-p --tools=`"`" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort $Effort"
    } else {
      "-p --permission-mode plan --tools=`"Read,Grep,Glob`" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort $Effort"
    }
    $cWorkDir = if ($Profile -eq "brain") { Get-CleanCwd } else { $ProjectDir }

    $xFlags = "exec -s read-only --ephemeral -c `"mcp_servers={}`" -c `"plugins={}`" -c `"notify=[]`" --disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation -c `"model_reasoning_effort='$Effort'`""
    if (-not $gctx.IsRealGit) { $xFlags += " --skip-git-repo-check" }
    if ($SchemaFile) { $xFlags += " --output-schema `"$(Resolve-FullPath $SchemaFile)`"" }
    $xFlags += " -o `"$xOut`" -"

    $pClaude = Start-CmdProcess -ExePath (Resolve-ClaudeExe) -CliArgs $cFlags -InputPath $inFull -StdoutPath $cOut -StderrPath $cErr -WorkDir $cWorkDir
    $pCodex  = Start-CmdProcess -ExePath (Resolve-CodexExe)  -CliArgs $xFlags -InputPath $inFull -StdoutPath $xStdout -StderrPath $xErr -WorkDir $ProjectDir

    $pClaude.WaitForExit()
    $pCodex.WaitForExit()

    if ($pClaude.ExitCode -ne 0) { throw "Parallel Claude failed (exit=$($pClaude.ExitCode)): $(Read-Utf8 $cErr)" }
    if ($pCodex.ExitCode -ne 0)  { throw "Parallel Codex failed (exit=$($pCodex.ExitCode)): $(Read-Utf8 $xErr)" }
    Write-Output "PARALLEL_REVIEW_OK claude=$cOut codex=$xOut"
  }

  "wave-init" {
    $gctx = Ensure-WorkflowInit
    if (-not $gctx.IsRealGit) { throw "wave-init requires a Git repository." }
    if ([string]::IsNullOrWhiteSpace($WaveTask)) { throw "-WaveTask is required." }

    $treeSha = New-WarmSnapshot -SnapRound $Round
    $baseCommit = (Invoke-GitDirect -GitArgs @("-c", "user.name=ai-flow", "-c", "user.email=ai-flow@local", "commit-tree", $treeSha, "-m", "ai-wave-base-$WaveTask")).Stdout.Trim()
    $wtDir = Resolve-FullPath ".ai-workflow\wt\$WaveTask"
    if (Test-Path -LiteralPath $wtDir) {
      [void](Invoke-GitDirect -GitArgs @("worktree", "remove", "--force", $wtDir) -AllowNonZero)
      Remove-Item -LiteralPath $wtDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    [void](Invoke-GitDirect -GitArgs @("worktree", "add", "--detach", $wtDir, $baseCommit))
    Write-Utf8NoBom ".ai-workflow\snapshots\wave_$WaveTask.base" "$baseCommit`n"
    Write-Output $wtDir
  }

  "wave-merge" {
    $gctx = Ensure-WorkflowInit
    if ([string]::IsNullOrWhiteSpace($WaveTask)) { throw "-WaveTask is required." }
    $wtDir = Resolve-FullPath ".ai-workflow\wt\$WaveTask"
    $baseFile = Resolve-FullPath ".ai-workflow\snapshots\wave_$WaveTask.base"
    $baseCommit = (Read-Utf8 $baseFile).Trim()
    if (-not (Test-Path -LiteralPath $wtDir) -or -not $baseCommit) { throw "Worktree state missing for $WaveTask." }

    $gitTopRaw = (Invoke-GitDirect -GitArgs @("rev-parse", "--show-toplevel")).Stdout.Trim()
    $gitTop = [System.IO.Path]::GetFullPath(($gitTopRaw -replace '/', '\'))
    $subPrefix = ""
    if ($ProjectDir.Length -gt $gitTop.Length -and $ProjectDir.StartsWith($gitTop, [System.StringComparison]::OrdinalIgnoreCase)) {
      $subPrefix = ($ProjectDir.Substring($gitTop.Length).TrimStart('\', '/') -replace '\\', '/').Trim('/')
    }

    $allowAll = $false
    $normOwned = [System.Collections.Generic.List[string]]::new()
    foreach ($rawOwn in $OwnedFiles) {
      $cleanOwn = (($rawOwn -replace '\\', '/') -replace '^(?:\./)+', '').Trim('/')
      if ($cleanOwn -eq "" -or $cleanOwn -eq "." -or $cleanOwn -eq "*") {
        $allowAll = $true
      } else {
        $fullOwn = if ($subPrefix -and -not $cleanOwn.StartsWith("$subPrefix/")) { "$subPrefix/$cleanOwn" } else { $cleanOwn }
        $normOwned.Add($fullOwn)
      }
    }

    $ns = @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "diff", "--name-status", $baseCommit) -WorkDir $wtDir).Stdout -split "`r?`n" | Where-Object { $_.Trim() })
    $untracked = @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "ls-files", "--others", "--exclude-standard") -WorkDir $wtDir).Stdout -split "`r?`n" | Where-Object { $_.Trim() })

    $writes = [System.Collections.Generic.List[string]]::new()
    $deletes = [System.Collections.Generic.List[string]]::new()

    foreach ($line in $ns) {
      $parts = $line -split "`t"
      $code = $parts[0].Trim()
      if ($code -like "R*") {
        $deletes.Add(($parts[1] -replace '\\', '/'))
        $writes.Add(($parts[2] -replace '\\', '/'))
      } elseif ($code -like "C*") {
        $writes.Add(($parts[2] -replace '\\', '/'))
      } elseif ($code -eq "D") {
        $deletes.Add(($parts[1] -replace '\\', '/'))
      } else {
        $writes.Add(($parts[1] -replace '\\', '/'))
      }
    }
    foreach ($u in $untracked) { $writes.Add(($u -replace '\\', '/')) }

    $allTouched = @(@($writes) + @($deletes) | Select-Object -Unique)
    if (-not $allowAll) {
      foreach ($touched in $allTouched) {
        $allowed = $false
        foreach ($own in $normOwned) {
          if ($touched -eq $own -or $touched.StartsWith("$own/")) { $allowed = $true; break }
        }
        if (-not $allowed) {
          throw "Wave '$WaveTask' modified '$touched' outside declared OwnedFiles ($($normOwned -join ', ')). Worktree preserved at '$wtDir' for inspection."
        }
      }
    }

    foreach ($delRel in $deletes) {
      $targetDel = [System.IO.Path]::GetFullPath((Join-Path $gitTop ($delRel -replace '/', '\')))
      if (Test-Path -LiteralPath $targetDel) { Remove-Item -LiteralPath $targetDel -Force }
    }
    foreach ($wRel in ($writes | Select-Object -Unique)) {
      $srcFile = [System.IO.Path]::GetFullPath((Join-Path $wtDir ($wRel -replace '/', '\')))
      $dstFile = [System.IO.Path]::GetFullPath((Join-Path $gitTop ($wRel -replace '/', '\')))
      $dstParent = [System.IO.Path]::GetDirectoryName($dstFile)
      if ($dstParent -and -not (Test-Path -LiteralPath $dstParent)) {
        [void][System.IO.Directory]::CreateDirectory($dstParent)
      }
      Copy-Item -LiteralPath $srcFile -Destination $dstFile -Force
    }

    [void](Invoke-GitDirect -GitArgs @("worktree", "remove", "--force", $wtDir) -AllowNonZero)
    Remove-Item -LiteralPath $wtDir -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $baseFile -Force -ErrorAction SilentlyContinue
    Write-Output "WAVE_MERGED task=$WaveTask files=$($allTouched.Count)"
  }

  "sync-skills" {
    $repoRoot = (Resolve-Path -LiteralPath $SkillsRepo).ProviderPath
    $agyDest = Join-Path $env:USERPROFILE ".gemini\config\skills"
    $cfgRoot = Join-Path $env:USERPROFILE ".gemini\config"
    $claudeDest = Join-Path $env:USERPROFILE ".claude\skills"
    $agentsDest = Join-Path $env:USERPROFILE ".agents\skills"

    [void][System.IO.Directory]::CreateDirectory($agyDest)
    [void][System.IO.Directory]::CreateDirectory($claudeDest)

    if ($Remove) {
      foreach ($rRoot in @($agyDest, $claudeDest, $agentsDest)) {
        $obsolete = Join-Path $rRoot $Remove
        if (Test-Path -LiteralPath $obsolete) { Remove-Item -LiteralPath $obsolete -Recurse -Force }
      }
    }

    # Copy shared engine outside skills\ so skill scanners stay 100% clean
    $srcEngine = Join-Path $repoRoot "scripts\ai-flow.ps1"
    if (Test-Path -LiteralPath $srcEngine) {
      Copy-Item -LiteralPath $srcEngine -Destination (Join-Path $cfgRoot "ai-flow.ps1") -Force
    }

    # Non-destructively sync ONLY managed repo skill folders
    $agyManaged = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot "antigravity-skills") -Directory)
    foreach ($dir in $agyManaged) {
      Copy-Item -LiteralPath $dir.FullName -Destination $agyDest -Recurse -Force
    }
    $ccManaged = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot "claude-code-skills") -Directory)
    foreach ($dir in $ccManaged) {
      Copy-Item -LiteralPath $dir.FullName -Destination $claudeDest -Recurse -Force
      if (Test-Path -LiteralPath $agentsDest) {
        Copy-Item -LiteralPath $dir.FullName -Destination $agentsDest -Recurse -Force
      }
    }

    # Validate YAML frontmatter + CHAT_CONTEXT 1-to-1 rows + SVGs XML + W3bPro5 script.js
    $allSkills = @($agyManaged) + @($ccManaged)
    $expectedNames = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($dir in $allSkills) {
      [void]$expectedNames.Add($dir.Name)
      $sf = Join-Path $dir.FullName "SKILL.md"
      if (-not (Test-Path -LiteralPath $sf)) { throw "Missing SKILL.md in $($dir.FullName)" }
      $raw = [System.IO.File]::ReadAllText($sf, $u8)
      if ($raw -notmatch "(?s)^---\r?\nname:\s*$([regex]::Escape($dir.Name))\r?\ndescription:\s*>-?\r?\n.+?\r?\n---\r?\n") {
        throw "Invalid YAML frontmatter in $sf"
      }
    }

    $chatCtx = [System.IO.File]::ReadAllText((Join-Path $repoRoot "CHAT_CONTEXT.md"), $u8)
    $rowMatches = [regex]::Matches($chatCtx, '(?m)^\|\s*`([a-z0-9-]+)`\s*\|')
    $seenRows = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($rm in $rowMatches) {
      $rName = $rm.Groups[1].Value
      if (-not $seenRows.Add($rName)) {
        throw "Duplicate skill row '$rName' in CHAT_CONTEXT.md"
      }
      if (-not $expectedNames.Contains($rName)) {
        throw "Stale/unknown skill row '$rName' in CHAT_CONTEXT.md"
      }
    }
    foreach ($exp in $expectedNames) {
      if (-not $seenRows.Contains($exp)) {
        throw "Missing skill row '$exp' in CHAT_CONTEXT.md"
      }
    }

    $svgs = @((Join-Path $repoRoot "assets\workflows.svg"))
    if (-not [string]::IsNullOrWhiteSpace($WebRepo) -and (Test-Path -LiteralPath $WebRepo)) {
      $webAssets = Join-Path $WebRepo "assets"
      if (Test-Path -LiteralPath $webAssets) {
        $svgs += @(Get-ChildItem -LiteralPath $webAssets -Filter "skill-*.svg" | ForEach-Object { $_.FullName })
      }
      $jsFile = Join-Path $WebRepo "script.js"
      if (Test-Path -LiteralPath $jsFile) {
        $null = & node --check $jsFile
        if ($LASTEXITCODE -ne 0) { throw "node --check failed on $jsFile" }
      }
    }
    foreach ($svgPath in $svgs) {
      $svgRaw = [System.IO.File]::ReadAllText($svgPath, $u8)
      if ($svgRaw -match '(?i)<(?:script|foreignObject)\b') { throw "Forbidden tag in $svgPath" }
      $xmlDoc = [xml]::new()
      $xmlDoc.LoadXml($svgRaw)
    }

    Write-Output "SYNC_SKILLS_OK count=$($allSkills.Count) svgs=$($svgs.Count)"
  }
}

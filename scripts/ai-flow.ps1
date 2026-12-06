<#
.SYNOPSIS
  Deterministic 0-token execution engine (v4) for `ai-review-skills`.
  Embeds v1 Gold-Standard role presets, atomic 1-turn spec/audit/build/delegation pipelines,
  UTF-8 No-BOM I/O, PS 5.1 .NET CWD sync, Clean-CWD 90% KV-cache preservation,
  pruned <40ms secret-safe warm git snapshots, directory-grouped repo maps, 4-scope &
  inter-round 1-hop caller diff slicing, fence-aware milestone spec packing,
  dirty-safe detached worktrees, log compression, and non-destructive skill sync.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [ValidateSet(
    "init", "snapshot", "map", "slice-diff", "pack", "verify",
    "ledger-append", "ask-claude", "ask-codex", "ask-agy", "parallel-review",
    "spec-claude", "audit-codex", "audit-dual", "audit-claude", "audit-agy", "delegate-claude",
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
  [ValidateSet("none", "architect", "plan", "design-critique", "review", "fix-plan", "signoff", "optimize", "agy-review")]
  [string]$Preset = "none",
  [string]$Header = "",
  [string]$Prompt = "",
  [string]$PromptFile = "",
  [string]$Context = "",
  [string]$SpecFile = "",
  [string]$Milestone = "",
  [string[]]$ExtraFiles = @(),
  [string]$TailFile = "",
  [string]$InFile = "",
  [string]$OutFile = "",
  [string]$ClaudeOutFile = "",
  [string]$CodexOutFile = "",
  [ValidateSet("auto", "brain", "review", "write")]
  [string]$Profile = "auto",
  [ValidateSet("readonly", "write")]
  [string]$Mode = "readonly",
  [ValidateSet("low", "medium", "high")]
  [string]$Effort = "medium",
  [string]$Model = "",
  [string]$ClaudeModel = "",
  [string]$CodexModel = "",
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

$callerDir = (Get-Location).ProviderPath
$rawProj = if ([System.IO.Path]::IsPathRooted($ProjectDir)) { $ProjectDir } else { Join-Path $callerDir $ProjectDir }
if (-not (Test-Path -LiteralPath $rawProj)) {
  if ($Action -eq "delegate-claude" -or $ZeroTouchTemp.IsPresent) {
    throw "ProjectDir does not exist: '$rawProj'"
  }
  [void][System.IO.Directory]::CreateDirectory($rawProj)
}
$ProjectDir = (Resolve-Path -LiteralPath $rawProj).ProviderPath
Set-Location -LiteralPath $ProjectDir
[System.Environment]::CurrentDirectory = $ProjectDir

$EMPTY_TREE_SHA = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

function Resolve-FullPath([string]$PathText) {
  if ([string]::IsNullOrWhiteSpace($PathText)) { return "" }
  if ($PathText.Length -gt 1024 -or $PathText.IndexOfAny([System.IO.Path]::GetInvalidPathChars()) -ge 0 -or $PathText -match '[\r\n*?"<>|]') {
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
  if ([string]::IsNullOrWhiteSpace($full)) { throw "Invalid output path: '$PathText'" }
  $dir = [System.IO.Path]::GetDirectoryName($full)
  if ($dir -and -not (Test-Path -LiteralPath $dir)) {
    [void][System.IO.Directory]::CreateDirectory($dir)
  }
  [System.IO.File]::WriteAllText($full, $Content, $u8)
}

function Read-Utf8([string]$PathText) {
  $full = Resolve-FullPath $PathText
  if ([string]::IsNullOrWhiteSpace($full) -or -not (Test-Path -LiteralPath $full -PathType Leaf)) { return "" }
  return [System.IO.File]::ReadAllText($full, $u8)
}

function Test-IsSecretFileName([string]$LeafName) {
  if ([string]::IsNullOrWhiteSpace($LeafName)) { return $false }
  return ($LeafName -ieq ".env" -or $LeafName -match '(?i)\.(pem|key|pfx|p12)$' -or ($LeafName -ilike ".env.*" -and $LeafName -notmatch '(?i)\.(example|sample|template|dist|schema)$'))
}

function Test-IsBinaryFileName([string]$LeafName) {
  if ([string]::IsNullOrWhiteSpace($LeafName)) { return $false }
  return ($LeafName -match '(?i)\.(?:dll|exe|pdb|png|jpg|jpeg|gif|webp|ico|woff2?|ttf|eot|zip|tar|gz|7z|pdf|mp4|mp3)$')
}

function Assert-SafeCliToken([string]$Val, [string]$ParamName) {
  if (-not [string]::IsNullOrWhiteSpace($Val) -and $Val -notmatch '^[A-Za-z0-9._:/@-]+$') {
    throw "Unsafe characters in -${ParamName}: '$Val'"
  }
}

function Redact-Secrets([string]$Text) {
  if ([string]::IsNullOrEmpty($Text)) { return $Text }
  $r = $Text
  $r = [regex]::Replace($r, '([a-zA-Z][a-zA-Z0-9+.-]*://[^/\s:@]+:)[^@\s/]+(@)', '$1[REDACTED]$2')
  $r = [regex]::Replace($r, '(?im)^((?:[^\r\n:]+:\d+:\s*)?[+-]?\s*(?:export\s+)?[A-Z0-9_]*(?:PASSWORD|PASSWD|PWD|SECRET|API_KEY|APIKEY|ACCESS_TOKEN|AUTH_TOKEN|PRIVATE_KEY|CLIENT_SECRET)[A-Z0-9_]*\s*=\s*)(?!(?:your_|example|demo|<|\[REDACTED|\s*$))[^\r\n#]+', '$1[REDACTED]')
  $r = [regex]::Replace($r, '(?i)((?:;|")\s*(?:Password|Pwd|ApiKey|Api_Key|Secret|AccessToken)\s*=\s*)[^;"\r\n]+', '$1[REDACTED]')
  $r = [regex]::Replace($r, '(?i)("(?:password|appPassword|apiKey|api_key|client_secret|access_token|private_key)"\s*:\s*)"[^"]{4,}"', '$1"[REDACTED]"')
  $r = [regex]::Replace($r, 'gh[pousr]_[A-Za-z0-9_]{20,}', '[REDACTED_GH_TOKEN]')
  $r = [regex]::Replace($r, 'sk-[A-Za-z0-9_-]{20,}', '[REDACTED_SK_TOKEN]')
  $r = [regex]::Replace($r, 'AIza[0-9A-Za-z_-]{30,}', '[REDACTED_GCP_KEY]')
  $r = [regex]::Replace($r, '-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----', '[REDACTED_PRIVATE_KEY]')
  return $r
}

function Get-PrunedFiles([string]$RootDir, [bool]$IncludeBuildOutputs = $false, [int]$MaxFiles = 0, [switch]$SourceOnly, [switch]$SecretScan) {
  $res = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
  if (-not (Test-Path -LiteralPath $RootDir -PathType Container)) { return $res }

  $alwaysSkip = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  $baseSkipList = if ($SecretScan) {
    @(".git", ".ai-workflow", "node_modules", ".venv", "venv", ".vs", "__pycache__")
  } else {
    @(".git", ".ai-workflow", "node_modules", ".venv", "venv", ".vs", "__pycache__", ".next", "coverage")
  }
  foreach ($d in $baseSkipList) { [void]$alwaysSkip.Add($d) }
  if (-not $IncludeBuildOutputs -and -not $SecretScan) {
    foreach ($bd in @("bin", "obj", "dist", "build", "target")) { [void]$alwaysSkip.Add($bd) }
  }

  $stack = [System.Collections.Generic.Stack[string]]::new()
  $stack.Push($RootDir)
  while ($stack.Count -gt 0) {
    $cur = $stack.Pop()
    try {
      foreach ($fPath in [System.IO.Directory]::EnumerateFiles($cur)) {
        $fi = [System.IO.FileInfo]::new($fPath)
        if (($fi.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
        if ($SourceOnly) {
          if ((Test-IsBinaryFileName $fi.Name) -or (Test-IsSecretFileName $fi.Name)) {
            continue
          }
        }
        $res.Add($fi)
        if ($MaxFiles -gt 0 -and $res.Count -ge $MaxFiles) { return $res }
      }
      $subDirs = @([System.IO.Directory]::EnumerateDirectories($cur))
      for ($i = $subDirs.Count - 1; $i -ge 0; $i--) {
        $sdPath = $subDirs[$i]
        $sdInfo = [System.IO.DirectoryInfo]::new($sdPath)
        if (($sdInfo.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
        $sdName = $sdInfo.Name
        if (-not $alwaysSkip.Contains($sdName) -and -not (Test-Path -LiteralPath (Join-Path $sdPath ".git"))) {
          $stack.Push($sdPath)
        }
      }
    } catch {
      continue
    }
  }
  return $res
}

function Get-PresetHeader([string]$Name, [bool]$UseJsonSchema = $false, [string]$SchemaJson = "") {
  $ctxRule = "Context Discipline: Rely on the attached map/slice/diff first; open ONLY missing/truncated lines or external callers -- NEVER scan the whole repository."
  $schemaTail = if ($UseJsonSchema) {
    $sBody = if ($SchemaJson) { " Schema: $SchemaJson" } else { "" }
    "Output ONLY valid JSON matching the required schema (ok=true with empty items ONLY when zero valid issues remain; otherwise ok=false with items).$sBody"
  } else {
    ""
  }
  switch ($Name) {
    "architect" {
      return (
        "You are the Chief Architect. Do NOT edit files. $ctxRule Produce an ultra-detailed, zero-ambiguity Markdown design specification so the Worker cannot drift or improvise. Mandatory sections:`n" +
        '1. `## Global Invariants & Shared Contracts`: exact functional & non-functional requirements, explicit Non-Goals / DO-NOTs, exact file/module map, exact interfaces/signatures/ports/bit-widths/clock-reset/latency/FSM/schemas, and explicit edge-case & error-handling rules (leave zero room for guessing).' + "`n" +
        '2. Ordered, independently testable milestones (`## Milestone M1`, `## Milestone M2`, ...) annotated with `depends_on` and strictly disjoint `owned_files` where parallelizable, plus exact worker instructions per milestone.' + "`n" +
        '3. `## Acceptance Checklist`: objective acceptance criteria and exact local build/simulation/test/lint verification commands.'
      )
    }
    "plan" {
      return (
        "You are the Chief Analyst & Planner. Do NOT edit files. $ctxRule Produce a zero-ambiguity Markdown execution plan covering:`n" +
        '1. `## Global Invariants & Shared Contracts`: problem analysis, exact requirements, exact files to create/modify, interfaces/contracts, explicit edge-case rules, and explicit DO-NOTs.' + "`n" +
        '2. Step-by-step implementation order.' + "`n" +
        '3. `## Acceptance Checklist`: exact local verification commands (build, simulation, unit tests, typecheck, lint).'
      )
    }
    "design-critique" {
      $outRule = if ($UseJsonSchema) { $schemaTail } else { 'Emit ONLY DESIGN_APPROVED if solid and unambiguous, else 1-line JSONL per issue (zero prose filler): {"id":"F-01","s":"P0|P1|P2","f":"section/module","w":"concrete flaw","x":"exact adjustment"}.' }
      return "Read-only design critique against the user request and workspace map. $ctxRule Check for architectural flaws, missing edge cases, ambiguous interfaces/ports/timing/schemas that could cause worker drift, or untestable milestones. $outRule"
    }
    "review" {
      $outRule = if ($UseJsonSchema) { $schemaTail } else { 'Emit ONLY APPROVED_NO_ISSUES, or 1-line JSONL per finding (zero prose preamble): {"id":"F-01","s":"P0|P1|P2","f":"path:line","w":"exact failure trace","x":"cleanest root-cause fix"}.' }
      return "Perform a thorough, strict read-only code review of the target diff (NEVER edit files). $ctxRule Check bugs, logic/FSM/bounds/null/overflow flaws, concurrency/lock-order/re-entrancy/timing hazards, security/secret hygiene, spec deviations, missing tests, AND valid P2 dead-code/clarity/warning nits. Respect verified FIXED/REJECTED entries in the Issues Ledger (do NOT re-raise rejected items backed by valid proof and do NOT flip-flop A->B->A). $outRule"
    }
    "fix-plan" {
      return "You are the Chief Architect making the binding ruling on review findings (and any worker rebuttals). $ctxRule Evaluate each item objectively against the locked specification and cited code: drop demonstrably false positives with a 1-line proof, and emit ONLY MILESTONE_APPROVED if zero valid edits remain, or an unambiguous step-by-step FIX_PLAN specifying exact files, lines, and root-cause edits."
    }
    "signoff" {
      $outRule = if ($UseJsonSchema) { $schemaTail } else { 'Emit ONLY PROJECT_COMPLETE if 100% complete and clean, else 1-line JSONL per remaining gap: {"id":"F-01","s":"P0|P1|P2","f":"path:line","w":"missing requirement or bug","x":"exact fix"}.' }
      return "You are the Chief Architect performing final project sign-off. $ctxRule Verify every verbatim user requirement, global invariant, milestone contract, ledger resolution, and final verification output. $outRule"
    }
    "optimize" {
      $outRule = if ($UseJsonSchema) { $schemaTail } else { 'Emit ONLY PERFECT_CONVERGED if genuinely optimal across all 6 dimensions, else 1-line JSONL per finding: {"id":"F-01","s":"P0|P1|P2","f":"path:line","w":"exact defect or bottleneck","x":"exact root-cause optimization/fix"}.' }
      return "Perform an adversarial read-only audit across all 6 Perfection Dimensions: [P0] Correctness/FSM/Bounds/Concurrency/Timing, [P1] Algorithmic/Memory/Handle/Hardware Efficiency, [P1] Architecture & Zero Dead/Duplicate Code, [P1] Security & Secret Hygiene, [P1] Deterministic Tests & Reproducible Benchmarks vs BASELINE.md, [P2] Zero Warnings & Accurate Docs. $ctxRule Respect verified FIXED/REJECTED ledger items and forbid cosmetic A->B->A churn. $outRule"
    }
    "agy-review" {
      return "Read-only code review of DIFF_SLICE.md (NEVER edit files). $ctxRule Respect FIXED/REJECTED ledger items, avoid subjective style churn, and report only real [P0] critical/security/bug, [P1] logic/edge-case/perf, or concrete [P2] defects."
    }
    default { return "" }
  }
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
        [void][System.IO.Directory]::CreateDirectory($cand)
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
    throw "git $($GitArgs[0]) failed (exit=$($proc.ExitCode)): $(Redact-Secrets $errText.Trim())"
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
    Write-Utf8NoBom $ledger "# Issues Ledger (EOF Append-Only)`n"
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
      [void][System.IO.Directory]::CreateDirectory($exDir)
    }
    $existing = if (Test-Path -LiteralPath $gctx.ExcludePath -PathType Leaf) { [System.IO.File]::ReadAllText($gctx.ExcludePath, $u8) } else { "" }
    if ($existing -notmatch "(?m)^\.ai-workflow/?$") {
      $nl = if ($existing.Length -gt 0 -and -not $existing.EndsWith("`n")) { "`n" } else { "" }
      [System.IO.File]::WriteAllText($gctx.ExcludePath, "$existing$nl.ai-workflow/`n", $u8)
    }
  }
  return $gctx
}

function Get-SecretExclusions {
  $excludedRel = [System.Collections.Generic.List[string]]::new()
  $files = @(Get-PrunedFiles -RootDir $ProjectDir -IncludeBuildOutputs $true -MaxFiles 0 -SecretScan)

  foreach ($f in $files) {
    $rel = $f.FullName.Substring($ProjectDir.Length).TrimStart('\', '/') -replace '\\', '/'
    if (Test-IsSecretFileName $f.Name) {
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
    if ($gctx.IndexPath -and (Test-Path -LiteralPath $gctx.IndexPath -PathType Leaf)) {
      Copy-Item -LiteralPath $gctx.IndexPath -Destination $tmpIdx -Force
    }
    $exclLines = [System.Collections.Generic.List[string]]::new()
    $userExcl = (Invoke-GitDirect -GitArgs @("config", "--get", "core.excludesFile") -ExtraEnv $gctx.ExtraEnv -AllowNonZero).Stdout.Trim()
    if ($userExcl) {
      $expandedExcl = [Environment]::ExpandEnvironmentVariables(($userExcl -replace '^~', $env:USERPROFILE))
      if (Test-Path -LiteralPath $expandedExcl -PathType Leaf) {
        foreach ($ul in [System.IO.File]::ReadAllLines($expandedExcl, $u8)) { $exclLines.Add($ul) }
      }
    }
    foreach ($rule in @(
      ".ai-workflow/",
      "node_modules/",
      ".venv/",
      "venv/",
      "__pycache__/",
      ".next/",
      ".vs/",
      "coverage/",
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

    $baseGitCfg = if ($gctx.IsRealGit) {
      @("-c", "core.safecrlf=false", "-c", "core.excludesFile=$tmpExcl")
    } else {
      @("-c", "core.autocrlf=false", "-c", "core.safecrlf=false", "-c", "core.excludesFile=$tmpExcl")
    }

    $allSecSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($sDisk in $sec.ExcludedFiles) { [void]$allSecSet.Add($sDisk) }
    $idxTracked = @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "ls-files", "--", ".") -ExtraEnv $childEnv -AllowNonZero).Stdout -split "`r?`n" | Where-Object { $_ })
    foreach ($itp in $idxTracked) {
      if (Test-IsSecretFileName ([System.IO.Path]::GetFileName($itp))) {
        [void]$allSecSet.Add(($itp -replace '\\', '/'))
      }
    }
    $allSecrets = @($allSecSet)

    # Remove tracked/staged secrets from temporary index BEFORE git add -A so modified secret blobs are NEVER hashed into .git/objects
    if ($allSecrets.Count -gt 0) {
      $rmPreArgs = @("rm", "--cached", "-f", "-q", "--ignore-unmatch", "--") + @($allSecrets | ForEach-Object { ":(literal)$_" })
      [void](Invoke-GitDirect -GitArgs $rmPreArgs -ExtraEnv $childEnv)
    }

    $addArgs = [System.Collections.Generic.List[string]]::new()
    foreach ($cfg in $baseGitCfg) { $addArgs.Add($cfg) }
    $addArgs.Add("add")
    $addArgs.Add("-A")
    $addArgs.Add("--")
    $addArgs.Add(".")

    foreach ($sRel in $allSecrets) {
      if (Test-Path -LiteralPath (Resolve-FullPath $sRel)) {
        $chk = Invoke-GitDirect -GitArgs ($baseGitCfg + @("check-ignore", "-q", "--", $sRel)) -ExtraEnv $childEnv -AllowNonZero
        if ($chk.ExitCode -ne 0) {
          $addArgs.Add(":(exclude,literal)$sRel")
        }
      }
    }

    [void](Invoke-GitDirect -GitArgs $addArgs.ToArray() -ExtraEnv $childEnv)

    # Second-pass guard in case negated .gitignore rules inside unvisited dirs staged any secret filename
    $postTracked = @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "ls-files", "--", ".") -ExtraEnv $childEnv -AllowNonZero).Stdout -split "`r?`n" | Where-Object { $_ })
    $postSecrets = @($postTracked | Where-Object { Test-IsSecretFileName ([System.IO.Path]::GetFileName($_)) })
    if ($postSecrets.Count -gt 0) {
      foreach ($ps in $postSecrets) { [void]$allSecSet.Add(($ps -replace '\\', '/')) }
      $rmPostArgs = @("rm", "--cached", "-f", "-q", "--ignore-unmatch", "--") + @($postSecrets | ForEach-Object { ":(literal)$_" })
      [void](Invoke-GitDirect -GitArgs $rmPostArgs -ExtraEnv $childEnv)
      $allSecrets = @($allSecSet)
    }

    $treeSha = (Invoke-GitDirect -GitArgs @("write-tree") -ExtraEnv $childEnv).Stdout.Trim()

    $diskSecrets = @($allSecrets | Where-Object { Test-Path -LiteralPath (Resolve-FullPath $_) })
    if ($diskSecrets.Count -gt 0) {
      Write-Utf8NoBom ".ai-workflow\snapshots\excluded_secrets.txt" (($diskSecrets -join "`n") + "`n")
    } else {
      $exclSnap = Resolve-FullPath ".ai-workflow\snapshots\excluded_secrets.txt"
      if ($exclSnap) { Remove-Item -LiteralPath $exclSnap -Force -ErrorAction SilentlyContinue }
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
  foreach ($pOut in @($StdoutPath, $StderrPath)) {
    if (-not [string]::IsNullOrWhiteSpace($pOut)) {
      $pDir = [System.IO.Path]::GetDirectoryName($pOut)
      if ($pDir -and -not (Test-Path -LiteralPath $pDir)) {
        [void][System.IO.Directory]::CreateDirectory($pDir)
      }
    }
  }
  $psi = [System.Diagnostics.ProcessStartInfo]::new()
  $psi.FileName = "cmd.exe"
  $psi.WorkingDirectory = $WorkDir
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $inClause = if ($InputPath) { "< `"$InputPath`"" } else { "< NUL" }
  $psi.Arguments = "/d /s /c `"`"$ExePath`" $CliArgs $inClause > `"$StdoutPath`" 2> `"$StderrPath`"`""
  return [System.Diagnostics.Process]::Start($psi)
}

function Stop-ProcessSafe($ProcObj) {
  if ($null -ne $ProcObj) {
    try {
      if (-not $ProcObj.HasExited) {
        & taskkill.exe /T /F /PID $ProcObj.Id 2>$null | Out-Null
      }
    } catch {}
    try { $ProcObj.Dispose() } catch {}
  }
}

function Format-CliError([string]$ToolName, [int]$ExitCode, [string]$ErrFile, [string]$OutFile) {
  $errRaw = if ($ErrFile -and (Test-Path -LiteralPath $ErrFile -PathType Leaf)) { [System.IO.File]::ReadAllText($ErrFile, $u8) } else { "" }
  if ([string]::IsNullOrWhiteSpace($errRaw) -and $OutFile -and (Test-Path -LiteralPath $OutFile -PathType Leaf)) {
    $outLines = [System.IO.File]::ReadAllLines($OutFile, $u8) | Select-Object -Last 15
    $errRaw = ($outLines -join "`n")
  }
  return "$ToolName failed (exit=$ExitCode): $(Redact-Secrets $errRaw.Trim())"
}

function Resolve-TreeOrEmpty([hashtable]$ExtraEnv, [string]$RevSpec) {
  $res = Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$RevSpec^{tree}") -ExtraEnv $ExtraEnv -AllowNonZero
  if ($res.ExitCode -eq 0) { return $res.Stdout.Trim() }
  return $EMPTY_TREE_SHA
}

function Resolve-UserPromptText {
  if (-not [string]::IsNullOrWhiteSpace($Prompt)) { return $Prompt }
  if (-not [string]::IsNullOrWhiteSpace($PromptFile)) {
    $cands = if ([System.IO.Path]::IsPathRooted($PromptFile)) {
      @([System.IO.Path]::GetFullPath($PromptFile))
    } else {
      @(
        [System.IO.Path]::GetFullPath((Join-Path $callerDir $PromptFile)),
        [System.IO.Path]::GetFullPath((Join-Path $ProjectDir $PromptFile))
      )
    }
    $found = $cands | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (-not $found) { throw "PromptFile not found: '$PromptFile'" }
    return [System.IO.File]::ReadAllText($found, $u8)
  }
  if (-not [string]::IsNullOrWhiteSpace($InFile)) {
    $inResolved = Resolve-FullPath $InFile
    if (-not $inResolved -or -not (Test-Path -LiteralPath $inResolved -PathType Leaf)) { throw "InFile not found: '$InFile'" }
    return [System.IO.File]::ReadAllText($inResolved, $u8)
  }
  return ""
}

function Invoke-MapWorkspace([string[]]$TargetList) {
  [void](Ensure-WorkflowInit)
  $sb = [System.Text.StringBuilder]::new()
  [void]$sb.AppendLine("# Workspace Map")
  $anyTruncated = $false

  foreach ($ruleFile in @("CLAUDE.md", "AGENTS.md")) {
    $rp = Join-Path $ProjectDir $ruleFile
    if (Test-Path -LiteralPath $rp -PathType Leaf) {
      $allRuleLines = [System.IO.File]::ReadAllLines($rp, $u8)
      if ($allRuleLines.Length -gt 60) { $anyTruncated = $true }
      $rLines = $allRuleLines | Select-Object -First 60
      [void]$sb.AppendLine("`n## Project Guidelines ($ruleFile)")
      [void]$sb.AppendLine((Redact-Secrets ($rLines -join "`n")))
    }
  }

  # Embed compact root build/test manifest snippet (<= 20 lines) so architects know exact scripts/toolchains at 0 extra turns
  foreach ($mf in @("package.json", "Cargo.toml", "pyproject.toml", "Makefile", "Directory.Build.props")) {
    $mp = Join-Path $ProjectDir $mf
    if (Test-Path -LiteralPath $mp -PathType Leaf) {
      $allMLines = [System.IO.File]::ReadAllLines($mp, $u8)
      if ($allMLines.Length -gt 20) { $anyTruncated = $true }
      $mLines = $allMLines | Select-Object -First 20
      [void]$sb.AppendLine("`n## Build Manifest ($mf)")
      [void]$sb.AppendLine((Redact-Secrets ($mLines -join "`n")))
      break
    }
  }

  [void]$sb.AppendLine("`n## Directory-Grouped Tree")
  $filteredItems = @(Get-PrunedFiles -RootDir $ProjectDir -IncludeBuildOutputs $false -MaxFiles 251 -SourceOnly)
  if ($filteredItems.Count -gt 250) { $anyTruncated = $true }
  $allItems = @($filteredItems | Select-Object -First 250)
  $allRepoSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  $projPrefix = $ProjectDir.TrimEnd('\', '/') + '\'

  $grouped = [ordered]@{}
  foreach ($it in $allItems) {
    [void]$allRepoSet.Add([System.IO.Path]::GetFullPath($it.FullName))
    $rel = $it.FullName.Substring($ProjectDir.Length).TrimStart('\', '/') -replace '\\', '/'
    $lastSlash = $rel.LastIndexOf('/')
    $dirKey = if ($lastSlash -ge 0) { $rel.Substring(0, $lastSlash + 1) } else { "./" }
    $leaf = if ($lastSlash -ge 0) { $rel.Substring($lastSlash + 1) } else { $rel }
    if (-not $grouped.Contains($dirKey)) {
      $grouped[$dirKey] = [System.Collections.Generic.List[string]]::new()
    }
    $grouped[$dirKey].Add($leaf)
  }
  foreach ($dk in $grouped.Keys) {
    [void]$sb.AppendLine("- $dk $($grouped[$dk] -join ', ')")
  }
  Write-Utf8NoBom ".ai-workflow\REPO_MAP.md" $sb.ToString()

  $slicedPathsSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  $fullySlicedRepoSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  $seenSliceKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  $targetSliceFile = Resolve-FullPath ".ai-workflow\TARGET_SLICE.md"
  if ($TargetList -and @($TargetList).Count -gt 0) {
    $tsb = [System.Text.StringBuilder]::new()
    [void]$tsb.AppendLine("# Target Code Slice")
    $budget = 600

    $expandedTargets = [System.Collections.Generic.List[pscustomobject]]::new()
    foreach ($t in $TargetList) {
      if ([string]::IsNullOrWhiteSpace($t)) { continue }
      $rawTarget = $t
      $startLine = 1
      $endLineReq = 0
      if ($rawTarget -match '^(.*?):(\d+)(?:-(\d+))?$' -and $Matches[1].Length -gt 1) {
        $rawTarget = $Matches[1]
        $startLine = [Math]::Max(1, [int]$Matches[2])
        if ($Matches[3]) { $endLineReq = [int]$Matches[3] }
      }
      $tp = Resolve-FullPath $rawTarget
      if (-not [string]::IsNullOrWhiteSpace($tp) -and (Test-Path -LiteralPath $tp)) {
        $itemObj = Get-Item -LiteralPath $tp -Force
        if ($itemObj.PSIsContainer) {
          $dirFiles = @(Get-PrunedFiles -RootDir $tp -IncludeBuildOutputs $false -MaxFiles 31 -SourceOnly)
          if ($dirFiles.Count -gt 30) { $anyTruncated = $true }
          foreach ($df in ($dirFiles | Select-Object -First 30)) {
            $expandedTargets.Add([pscustomobject]@{ Full = [System.IO.Path]::GetFullPath($df.FullName); Start = 1; End = 0 })
          }
        } else {
          $expandedTargets.Add([pscustomobject]@{ Full = [System.IO.Path]::GetFullPath($tp); Start = $startLine; End = $endLineReq })
        }
      } else {
        $anyTruncated = $true
        [void]$tsb.AppendLine("`n[MISSING OR UNRESOLVED TARGET: $t -- use Read/Grep/Glob to locate]")
      }
    }

    foreach ($et in $expandedTargets) {
      $sliceKey = "$($et.Full):$($et.Start)-$($et.End)"
      if (-not $seenSliceKeys.Add($sliceKey)) { continue }
      if ($budget -le 0) { $anyTruncated = $true; break }
      $fInfo = [System.IO.FileInfo]::new($et.Full)
      if ((Test-IsSecretFileName $fInfo.Name) -or (Test-IsBinaryFileName $fInfo.Name)) { continue }
      $rel = if ($et.Full.StartsWith($projPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        $et.Full.Substring($projPrefix.Length) -replace '\\', '/'
      } else { $fInfo.Name }
      $lines = [System.IO.File]::ReadAllLines($et.Full, $u8)
      [void]$slicedPathsSet.Add($et.Full)
      if ($lines.Length -eq 0) {
        if ($allRepoSet.Contains($et.Full)) { [void]$fullySlicedRepoSet.Add($et.Full) }
        [void]$tsb.AppendLine("`n### $rel (empty file)")
        continue
      }
      $sIdx = [Math]::Min([Math]::Max(0, $et.Start - 1), $lines.Length - 1)
      $maxAvail = $lines.Length - $sIdx
      $reqCount = if ($et.End -ge $et.Start) { [Math]::Min($maxAvail, ($et.End - $et.Start + 1)) } else { [Math]::Min($maxAvail, 250) }
      $take = [Math]::Min($reqCount, $budget)
      $eLine = $sIdx + $take
      if ($sIdx -gt 0 -or $eLine -lt $lines.Length) {
        $anyTruncated = $true
      } elseif ($allRepoSet.Contains($et.Full)) {
        [void]$fullySlicedRepoSet.Add($et.Full)
      }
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
    if ($allRepoSet.Count -gt 0 -and $fullySlicedRepoSet.Count -lt $allRepoSet.Count) {
      [void]$tsb.AppendLine("`n[PARTIAL WORKSPACE SLICE: $($fullySlicedRepoSet.Count) of $($allRepoSet.Count) workspace source files fully sliced -- use Read/Grep/Glob if external callers or unsliced files are needed]")
    }
    Write-Utf8NoBom $targetSliceFile $tsb.ToString()
  } elseif (Test-Path -LiteralPath $targetSliceFile -PathType Leaf) {
    Remove-Item -LiteralPath $targetSliceFile -Force -ErrorAction SilentlyContinue
  }

  $slicedFileCount = $slicedPathsSet.Count
  if ($allRepoSet.Count -gt 0 -and $slicedFileCount -eq 0) {
    $anyTruncated = $true
  }
  $fullRepoCovered = (-not $anyTruncated -and ($allRepoSet.Count -eq 0 -or $fullySlicedRepoSet.Count -eq $allRepoSet.Count))

  return [pscustomobject]@{
    FileCount       = $allItems.Count
    SlicedFiles     = $slicedFileCount
    Truncated       = $anyTruncated
    FullRepoCovered = $fullRepoCovered
  }
}

function Invoke-SliceDiff([int]$SliceRound, [string]$SliceScope, [string]$SliceBase, [string]$SliceCommit, [bool]$IsFullCum, [string]$DestPath) {
  $gctx = Ensure-WorkflowInit
  $envMap = $gctx.ExtraEnv
  $currWtSha = New-WarmSnapshot -SnapRound $SliceRound -SaveRoundSha
  $exclSecFile = Resolve-FullPath ".ai-workflow\snapshots\excluded_secrets.txt"
  $diskSecList = if (Test-Path -LiteralPath $exclSecFile -PathType Leaf) {
    @([System.IO.File]::ReadAllLines($exclSecFile, $u8) | Where-Object { $_ })
  } else { @() }
  $diskSecSpecs = @($diskSecList | ForEach-Object { ":(exclude,literal)$_" })

  $effScope = $SliceScope
  $r1ScopeFile = Resolve-FullPath ".ai-workflow\snapshots\r1_scope.txt"
  if ($effScope -eq "auto") {
    if (-not [string]::IsNullOrWhiteSpace($SliceCommit)) {
      $effScope = "commit"
    } elseif (-not [string]::IsNullOrWhiteSpace($SliceBase)) {
      $effScope = "base"
    } elseif (-not $gctx.IsRealGit) {
      $effScope = "uncommitted"
    } elseif ($SliceRound -ge 2 -and (Test-Path -LiteralPath $r1ScopeFile -PathType Leaf)) {
      $savedScope = (Read-Utf8 $r1ScopeFile).Trim()
      if ($savedScope -match '^commit:(.+)$') {
        $effScope = "commit"
        $SliceCommit = $Matches[1].Trim()
      } elseif ($savedScope -match '^base:(.+)$') {
        $effScope = "base"
        $SliceBase = $Matches[1].Trim()
      } else {
        $effScope = if ($savedScope) { $savedScope } else { "uncommitted" }
      }
    } else {
      $headTreeProbe = Resolve-TreeOrEmpty $envMap "HEAD"
      $dirtyProbe = Invoke-GitDirect -GitArgs (@("diff", "--relative", "--quiet", $headTreeProbe, $currWtSha, "--", ".") + $diskSecSpecs) -ExtraEnv $envMap -AllowNonZero
      $effScope = if ($dirtyProbe.ExitCode -ne 0) { "uncommitted" } else { "ahead" }
    }
  }
  if ($SliceRound -le 1) {
    $scopeRecord = if ($effScope -eq "commit" -and $SliceCommit) { "commit:$SliceCommit" } elseif ($effScope -eq "base" -and $SliceBase) { "base:$SliceBase" } else { $effScope }
    Write-Utf8NoBom $r1ScopeFile "$scopeRecord`n"
  }

  $baseTree = $EMPTY_TREE_SHA
  $targetTree = $currWtSha
  $cTree = ""
  $r0Wt = ""

  if ($effScope -eq "commit") {
    if ([string]::IsNullOrWhiteSpace($SliceCommit)) { throw "-Commit is required when Scope is 'commit'." }
    [void](Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$SliceCommit^{commit}") -ExtraEnv $envMap)
    $r0File = Resolve-FullPath ".ai-workflow\snapshots\r0_wt.sha"
    if ($SliceRound -le 1 -or -not (Test-Path -LiteralPath $r0File -PathType Leaf)) {
      Write-Utf8NoBom ".ai-workflow\snapshots\r0_wt.sha" "$currWtSha`n"
    }
    $r0Wt = (Read-Utf8 ".ai-workflow\snapshots\r0_wt.sha").Trim()
    $cParent = Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$SliceCommit~1^{tree}") -ExtraEnv $envMap -AllowNonZero
    $baseTree = if ($cParent.ExitCode -eq 0) { $cParent.Stdout.Trim() } else { $EMPTY_TREE_SHA }
    $cTree = Resolve-TreeOrEmpty $envMap $SliceCommit
    $targetTree = if ($SliceRound -le 1 -or $cTree -ne $r0Wt) { $cTree } else { $currWtSha }
  } elseif ($effScope -eq "base") {
    if ([string]::IsNullOrWhiteSpace($SliceBase)) { throw "-Base is required when Scope is 'base'." }
    [void](Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$SliceBase^{commit}") -ExtraEnv $envMap)
    $mb = Invoke-GitDirect -GitArgs @("merge-base", $SliceBase, "HEAD") -ExtraEnv $envMap -AllowNonZero
    $baseTree = if ($mb.ExitCode -eq 0) { Resolve-TreeOrEmpty $envMap $mb.Stdout.Trim() } else { Resolve-TreeOrEmpty $envMap $SliceBase }
  } elseif ($effScope -eq "ahead") {
    $headShaRes = Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "HEAD^{commit}") -ExtraEnv $envMap -AllowNonZero
    $headSha = if ($headShaRes.ExitCode -eq 0) { $headShaRes.Stdout.Trim() } else { "" }
    $defBranch = ""
    foreach ($remoteRef in @("origin/HEAD", "origin/main", "origin/master")) {
      $rVerify = Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$remoteRef^{commit}") -ExtraEnv $envMap -AllowNonZero
      if ($rVerify.ExitCode -eq 0) {
        $defBranch = $remoteRef
        break
      }
    }
    if (-not $defBranch) {
      foreach ($localRef in @("main", "master", "@{upstream}")) {
        $cVerify = Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$localRef^{commit}") -ExtraEnv $envMap -AllowNonZero
        if ($cVerify.ExitCode -eq 0 -and $cVerify.Stdout.Trim() -ne $headSha) {
          $defBranch = $localRef
          break
        }
      }
    }
    if ($defBranch) {
      $mb = Invoke-GitDirect -GitArgs @("merge-base", $defBranch, "HEAD") -ExtraEnv $envMap -AllowNonZero
      $baseTree = if ($mb.ExitCode -eq 0) { Resolve-TreeOrEmpty $envMap $mb.Stdout.Trim() } else { Resolve-TreeOrEmpty $envMap "HEAD" }
    } else {
      $baseTree = Resolve-TreeOrEmpty $envMap "HEAD"
    }
    if ($SliceRound -le 1) { $targetTree = Resolve-TreeOrEmpty $envMap "HEAD" }
  } else {
    $initBaseFile = Resolve-FullPath ".ai-workflow\snapshots\init_base.sha"
    if ($Preset -eq "signoff" -and $IsFullCum -and $SliceScope -eq "auto" -and (Test-Path -LiteralPath $initBaseFile -PathType Leaf)) {
      $pinnedTree = (Read-Utf8 $initBaseFile).Trim()
      $baseTree = if ($pinnedTree) { $pinnedTree } else { Resolve-TreeOrEmpty $envMap "HEAD" }
    } else {
      $baseTree = Resolve-TreeOrEmpty $envMap "HEAD"
    }
  }

  $outSb = [System.Text.StringBuilder]::new()
  $secretExcludes = [System.Collections.Generic.List[string]]::new()
  $seenSecretRel = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  foreach ($srel in $diskSecList) {
    if ($seenSecretRel.Add($srel)) {
      [void]$outSb.AppendLine("[EXCLUDED SECRET FILE PRESENT ON DISK: $srel]")
      $secretExcludes.Add(":(exclude,literal)$srel")
    }
  }
  # Also exclude any tracked/historical/deleted secret files in baseTree..targetTree (and r0Wt..currWtSha)
  $treeNameList = @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "diff", "--relative", "--name-only", $baseTree, $targetTree, "--", ".") -ExtraEnv $envMap -AllowNonZero).Stdout -split "`r?`n" | Where-Object { $_ })
  if ($effScope -eq "commit" -and $SliceRound -ge 2 -and $cTree -ne $r0Wt) {
    $treeNameList += @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "diff", "--relative", "--name-only", $r0Wt, $currWtSha, "--", ".") -ExtraEnv $envMap -AllowNonZero).Stdout -split "`r?`n" | Where-Object { $_ })
  }
  foreach ($tn in $treeNameList) {
    $leafTn = [System.IO.Path]::GetFileName($tn)
    if ((Test-IsSecretFileName $leafTn) -and $seenSecretRel.Add($tn)) {
      [void]$outSb.AppendLine("[EXCLUDED HISTORICAL/TRACKED SECRET FILE: $tn]")
      $secretExcludes.Add(":(exclude,literal)$tn")
    }
  }

  $statText = (Invoke-GitDirect -GitArgs (@("diff", "--relative", "--stat", "-M", $baseTree, $targetTree, "--", ".") + @($secretExcludes)) -ExtraEnv $envMap).Stdout.Trim()
  $fixStat = ""
  [void]$outSb.AppendLine("## Modified File Stat Manifest")
  [void]$outSb.AppendLine($(if ($statText) { $statText } else { "(no changes)" }))
  if ($effScope -eq "commit" -and $SliceRound -ge 2 -and $cTree -ne $r0Wt) {
    $fixStat = (Invoke-GitDirect -GitArgs (@("diff", "--relative", "--stat", "-M", $r0Wt, $currWtSha, "--", ".") + @($secretExcludes)) -ExtraEnv $envMap).Stdout.Trim()
    [void]$outSb.AppendLine("## Applied Fix Stat Manifest")
    [void]$outSb.AppendLine($(if ($fixStat) { $fixStat } else { "(no fix changes)" }))
  }

  $noiseExcludes = @(
    ":(exclude,glob)**/*lock.json",
    ":(exclude,glob)**/*.lock",
    ":(exclude,glob)**/pnpm-lock.yaml",
    ":(exclude,glob)**/*.min.js",
    ":(exclude,glob)**/*.min.css",
    ":(exclude,glob)**/*.map",
    ":(exclude,glob)**/*.g.cs",
    ":(exclude,glob)**/*.g.i.cs",
    ":(exclude,glob)**/*.AssemblyInfo.cs",
    ":(exclude,glob)**/*.GeneratedMSBuildEditorConfig.editorconfig",
    ":(exclude,glob)**/.env",
    ":(exclude,glob)**/*.pem",
    ":(exclude,glob)**/*.key",
    ":(exclude,glob)**/*.pfx",
    ":(exclude,glob)**/*.p12"
  ) + @($secretExcludes)

  $lockSpecs = @(
    ":(glob)**/package-lock.json",
    ":(glob)**/npm-shrinkwrap.json",
    ":(glob)**/pnpm-lock.yaml",
    ":(glob)**/yarn.lock",
    ":(glob)**/Cargo.lock",
    ":(glob)**/poetry.lock",
    ":(glob)**/uv.lock",
    ":(glob)**/Pipfile.lock",
    ":(glob)**/composer.lock",
    ":(glob)**/Gemfile.lock",
    ":(glob)**/packages.lock.json",
    ":(glob)**/bun.lock*"
  ) + @($secretExcludes)
  $lockDiff = (Invoke-GitDirect -GitArgs (@("diff", "--relative", "-U0", $baseTree, $targetTree, "--") + $lockSpecs) -ExtraEnv $envMap -AllowNonZero).Stdout
  if ($lockDiff) {
    $secLines = $lockDiff -split "`r?`n" | Where-Object { $_ -match '^[+-]\s*.*(?:resolved|integrity|git\+|file:|http://)' } | Select-Object -First 15
    if ($secLines) {
      [void]$outSb.AppendLine("`n## Lockfile Integrity & Registry Summary")
      [void]$outSb.AppendLine((Redact-Secrets ($secLines -join "`n")))
    }
  }

  $cumArgs = @("diff", "--relative", "-M", "-U5", $baseTree, $targetTree, "--", ".") + $noiseExcludes
  $cumDiff = (Invoke-GitDirect -GitArgs $cumArgs -ExtraEnv $envMap).Stdout
  $cumLineCount = if ([string]::IsNullOrWhiteSpace($cumDiff)) { 0 } else { @($cumDiff -split "`r?`n").Count }

  $prevRound = $SliceRound - 1
  $prevShaPath = Resolve-FullPath ".ai-workflow\snapshots\r$prevRound.sha"
  $usedDelta = $false

  if ($effScope -eq "commit" -and $IsFullCum) {
    $r0Wt = (Read-Utf8 ".ai-workflow\snapshots\r0_wt.sha").Trim()
    $cTree = Resolve-TreeOrEmpty $envMap $SliceCommit
    if ($cTree -eq $r0Wt) {
      [void]$outSb.AppendLine("`n## Cumulative Commit + Fix Diff")
      [void]$outSb.AppendLine((Redact-Secrets $cumDiff))
    } else {
      $origDiff = (Invoke-GitDirect -GitArgs (@("diff", "--relative", "-M", "-U5", $baseTree, $cTree, "--", ".") + $noiseExcludes) -ExtraEnv $envMap).Stdout
      $fixDiff  = (Invoke-GitDirect -GitArgs (@("diff", "--relative", "-M", "-U5", $r0Wt, $currWtSha, "--", ".") + $noiseExcludes) -ExtraEnv $envMap).Stdout
      [void]$outSb.AppendLine("`n## Original Commit ($SliceCommit)")
      [void]$outSb.AppendLine((Redact-Secrets $origDiff))
      [void]$outSb.AppendLine("`n## Applied Fix Delta")
      [void]$outSb.AppendLine((Redact-Secrets $fixDiff))
    }
  } elseif (-not $IsFullCum -and $SliceRound -ge 2 -and ($cumLineCount -gt 300 -or ($effScope -eq "commit" -and $cTree -ne $r0Wt)) -and (Test-Path -LiteralPath $prevShaPath -PathType Leaf)) {
    $usedDelta = $true
    $deltaFrom = if ($effScope -eq "commit" -and $SliceRound -eq 2) { (Read-Utf8 ".ai-workflow\snapshots\r0_wt.sha").Trim() } else { (Read-Utf8 $prevShaPath).Trim() }
    $deltaArgs = @("diff", "--relative", "-M", "-U12", $deltaFrom, $currWtSha, "--", ".") + $noiseExcludes
    $deltaDiff = (Invoke-GitDirect -GitArgs $deltaArgs -ExtraEnv $envMap).Stdout
    [void]$outSb.AppendLine("`n## Inter-Round Delta (R$prevRound -> R$SliceRound)")
    [void]$outSb.AppendLine((Redact-Secrets $deltaDiff))

    $deltaFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $syms = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($dl in ($deltaDiff -split "`r?`n")) {
      if ($dl -match '^\+\+\+\s+b/(.+)$') { [void]$deltaFiles.Add($Matches[1].Trim()) }
      if ($syms.Count -lt 6 -and $dl -match '^(?:@@.*@@\s*|[+-]\s*)(?:public|private|protected|internal|static|async|function|def|fn|class|interface|module|task)\s+.*?\b([A-Za-z_][A-Za-z0-9_]{3,})\s*(?:\(|<|\{|$)') {
        [void]$syms.Add($Matches[1])
      }
    }
    if ($syms.Count -gt 0) {
      $seenLocs = [System.Collections.Generic.HashSet[string]]::new()
      $extCallers = [System.Collections.Generic.List[string]]::new()
      $intCallers = [System.Collections.Generic.List[string]]::new()
      foreach ($sym in $syms) {
        $grepArgs = @("grep", "-n", "-I", "-F", "-e", $sym, $currWtSha, "--", ".") + $noiseExcludes
        $gRes = Invoke-GitDirect -GitArgs $grepArgs -ExtraEnv $envMap -AllowNonZero
        if ($gRes.ExitCode -eq 0 -and $gRes.Stdout) {
          foreach ($gl in ($gRes.Stdout -split "`r?`n" | Select-Object -First 16)) {
            if (-not $gl) { continue }
            $cleanGl = $gl -replace "^$([regex]::Escape($currWtSha)):", ""
            if ($cleanGl -match '^([^:]+:\d+):') {
              $locKey = $Matches[1]
              $fOnly = ($locKey -split ':')[0]
              if ($seenLocs.Add($locKey)) {
                if ($deltaFiles.Contains($fOnly)) { $intCallers.Add((Redact-Secrets $cleanGl)) }
                else { $extCallers.Add((Redact-Secrets $cleanGl)) }
              }
            }
          }
        }
      }
      $callerLines = @(@($extCallers) + @($intCallers) | Select-Object -First 50)
      if ($callerLines.Count -gt 0) {
        [void]$outSb.AppendLine("`n## 1-Hop Workspace Callers & References")
        [void]$outSb.AppendLine(($callerLines -join "`n"))
      }
    }
  } else {
    [void]$outSb.AppendLine("`n## Target Diff")
    [void]$outSb.AppendLine((Redact-Secrets $cumDiff))
  }

  $subDiff = ""
  $isAtGitRoot = $true
  if ($gctx.IsRealGit) {
    $gitTopRaw = (Invoke-GitDirect -GitArgs @("rev-parse", "--show-toplevel")).Stdout.Trim()
    $gitTop = [System.IO.Path]::GetFullPath(($gitTopRaw -replace '/', '\'))
    $subPrefix = ""
    $gitTopNorm = $gitTop.TrimEnd('\', '/')
    if ($ProjectDir.Length -gt $gitTopNorm.Length -and $ProjectDir.StartsWith("$gitTopNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
      $subPrefix = ($ProjectDir.Substring($gitTopNorm.Length + 1) -replace '\\', '/').Trim('/')
      if ($subPrefix) { $isAtGitRoot = $false }
    }
    $gitModPath = Join-Path $gitTop ".gitmodules"
    if (Test-Path -LiteralPath $gitModPath -PathType Leaf) {
      $subCfg = Invoke-GitDirect -GitArgs @("config", "--file", $gitModPath, "--get-regexp", "^submodule\..*\.path$") -AllowNonZero
      $subPaths = @()
      if ($subCfg.ExitCode -eq 0 -and $subCfg.Stdout) {
        foreach ($sl in ($subCfg.Stdout -split "`r?`n")) {
          if ($sl -match '^\S+\s+(.+)$') {
            $spRepoRel = ($Matches[1].Trim() -replace '\\', '/').Trim('/')
            if (-not $subPrefix) {
              $subPaths += $spRepoRel
            } elseif ($spRepoRel.StartsWith("$subPrefix/", [System.StringComparison]::OrdinalIgnoreCase)) {
              $subPaths += $spRepoRel.Substring($subPrefix.Length + 1)
            }
          }
        }
      }
      if ($subPaths.Count -gt 0) {
        $subArgs = if ($targetTree -eq $currWtSha -and $effScope -ne "commit") {
          @("diff", "--relative", "--submodule=short", $baseTree, "--") + $subPaths
        } else {
          @("diff", "--relative", "--submodule=short", $baseTree, $targetTree, "--") + $subPaths
        }
        $subDiff = (Invoke-GitDirect -GitArgs $subArgs -ExtraEnv $envMap -AllowNonZero).Stdout.Trim()
        if ($subDiff) {
          [void]$outSb.AppendLine("`n## Submodule Diff")
          [void]$outSb.AppendLine((Redact-Secrets $subDiff))
        }
      }
    }
  }

  $dest = if ($DestPath) { $DestPath } else { ".ai-workflow\DIFF_SLICE.md" }
  Write-Utf8NoBom $dest $outSb.ToString()
  $noChanges = ([string]::IsNullOrWhiteSpace($statText) -and [string]::IsNullOrWhiteSpace($fixStat) -and [string]::IsNullOrWhiteSpace($subDiff))
  $filteredNames = @((Invoke-GitDirect -GitArgs (@("-c", "core.quotePath=false", "diff", "--relative", "--name-only", $baseTree, $targetTree, "--", ".") + $noiseExcludes) -ExtraEnv $envMap -AllowNonZero).Stdout -split "`r?`n" | Where-Object { $_ })
  $hasBinaryPatch = ($cumDiff -match '(?m)^Binary files ')
  $allFilesComplete = ($isAtGitRoot -and $baseTree -eq $EMPTY_TREE_SHA -and $targetTree -eq $currWtSha -and -not $usedDelta -and -not $hasBinaryPatch -and [string]::IsNullOrEmpty($lockDiff) -and $secretExcludes.Count -eq 0 -and [string]::IsNullOrEmpty($subDiff) -and $treeNameList.Count -gt 0 -and $treeNameList.Count -eq $filteredNames.Count)
  return [pscustomobject]@{
    Scope            = $effScope
    CumLines         = $cumLineCount
    NoChanges        = $noChanges
    DeltaMode        = $usedDelta
    AllFilesComplete = $allFilesComplete
    OutPath          = $dest
  }
}

function Invoke-PackPrompt {
  param(
    [string]$PresetName = "none",
    [string]$HeaderText = "",
    [string]$SpecPath = "",
    [string]$MilestoneId = "",
    [string[]]$ExtraPaths = @(),
    [string]$TailPath = "",
    [string]$DestPath = ".ai-workflow\PROMPT_PACK.md",
    [bool]$IncludeLedger = $true,
    [bool]$UseSchema = $false,
    [string]$SchemaPath = ""
  )
  [void](Ensure-WorkflowInit)
  $sb = [System.Text.StringBuilder]::new()

  $schemaJsonBody = ""
  if ($UseSchema) {
    $effSf = if ($SchemaPath) { Resolve-FullPath $SchemaPath } else { Resolve-FullPath ".ai-workflow\strict-schema.json" }
    if (-not $effSf -or -not (Test-Path -LiteralPath $effSf -PathType Leaf)) {
      throw "SchemaFile not found: '$SchemaPath'"
    }
    $schemaJsonBody = ((Read-Utf8 $effSf) -replace '\r?\n', ' ').Trim()
  }

  $presetHdr = Get-PresetHeader -Name $PresetName -UseJsonSchema $UseSchema -SchemaJson $schemaJsonBody
  if ($presetHdr) {
    [void]$sb.AppendLine($presetHdr)
    [void]$sb.AppendLine("")
  }

  if (-not [string]::IsNullOrWhiteSpace($HeaderText)) {
    $hdrFull = Resolve-FullPath $HeaderText
    $hdrVal = if ($hdrFull -and (Test-Path -LiteralPath $hdrFull -PathType Leaf)) { Read-Utf8 $HeaderText } else { $HeaderText }
    [void]$sb.AppendLine($hdrVal.Trim())
    [void]$sb.AppendLine("")
  }

  $specFull = Resolve-FullPath $SpecPath
  if (-not [string]::IsNullOrWhiteSpace($specFull) -and (Test-Path -LiteralPath $specFull -PathType Leaf)) {
    $rawSpec = Read-Utf8 $SpecPath
    if (-not [string]::IsNullOrWhiteSpace($MilestoneId)) {
      $sections = [System.Collections.Generic.List[string]]::new()
      $curSec = [System.Text.StringBuilder]::new()
      $inFence = $false
      $fenceChar = ""
      $fenceLen = 0
      foreach ($sLine in ($rawSpec -split "`r?`n")) {
        if (-not $inFence -and $sLine -match '^\s*(`{3,}|~{3,})') {
          $inFence = $true
          $fenceChar = [string]$Matches[1][0]
          $fenceLen = $Matches[1].Length
        } elseif ($inFence -and $sLine -match '^\s*(`{3,}|~{3,})\s*$' -and ([string]$Matches[1][0] -eq $fenceChar) -and $Matches[1].Length -ge $fenceLen) {
          $inFence = $false
          $fenceChar = ""
          $fenceLen = 0
        } elseif (-not $inFence -and $sLine -match '^##\s+' -and $curSec.Length -gt 0) {
          $sections.Add($curSec.ToString())
          [void]$curSec.Clear()
        }
        [void]$curSec.AppendLine($sLine)
      }
      if ($curSec.Length -gt 0) { $sections.Add($curSec.ToString()) }

      [void]$sb.AppendLine("## Scoped Design Specification ($MilestoneId)")
      $matchedMilestone = $false
      foreach ($sec in $sections) {
        if ([string]::IsNullOrWhiteSpace($sec)) { continue }
        $firstHdr = (($sec -split "`r?`n") | Where-Object { $_ -match '^##\s+' } | Select-Object -First 1)
        if ($firstHdr -and $firstHdr -match '(?i)^##\s+Milestone\b') {
          if ($firstHdr -match "(?i)\b$([regex]::Escape($MilestoneId))\b") {
            [void]$sb.AppendLine($sec.Trim())
            [void]$sb.AppendLine("")
            $matchedMilestone = $true
          }
        } elseif (-not $firstHdr -or $firstHdr -match '(?i)^##\s+.*(?:Global|Shared|Invariant|Contract|Architecture|Overview|DO-NOT|Acceptance|Checklist|Verification)') {
          [void]$sb.AppendLine($sec.Trim())
          [void]$sb.AppendLine("")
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

  $autoExtras = [System.Collections.Generic.List[string]]::new()
  if ($PresetName -eq "signoff") {
    foreach ($reqCand in @(".ai-workflow\SPEC_REQUEST.md", ".ai-workflow\PROMPT.md")) {
      if (Test-Path -LiteralPath (Resolve-FullPath $reqCand) -PathType Leaf) {
        $autoExtras.Add($reqCand)
        break
      }
    }
  }
  foreach ($ep in $ExtraPaths) {
    if (-not [string]::IsNullOrWhiteSpace($ep)) { $autoExtras.Add($ep) }
  }
  if ($PresetName -eq "fix-plan") {
    $diffCand = ".ai-workflow\DIFF_SLICE.md"
    if (Test-Path -LiteralPath (Resolve-FullPath $diffCand) -PathType Leaf) {
      $autoExtras.Add($diffCand)
    }
  }

  $packedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  if ($specFull) { [void]$packedSet.Add($specFull) }
  $tailFull = Resolve-FullPath $TailPath

  foreach ($ef in $autoExtras) {
    $efFull = Resolve-FullPath $ef
    if ($efFull -and $efFull -ne $tailFull -and $packedSet.Add($efFull) -and (Test-Path -LiteralPath $efFull -PathType Leaf)) {
      $efContent = (Read-Utf8 $ef).Trim()
      if ($efContent) {
        [void]$sb.AppendLine($efContent)
        [void]$sb.AppendLine("")
      }
    }
  }

  if ($IncludeLedger) {
    $ledgerText = Read-Utf8 ".ai-workflow\ISSUES_LEDGER.md"
    if (-not [string]::IsNullOrWhiteSpace($ledgerText)) {
      [void]$sb.AppendLine($ledgerText.Trim())
      [void]$sb.AppendLine("")
    }
  }

  if ($PresetName -eq "signoff") {
    $vLogPath = Resolve-FullPath ".ai-workflow\logs\verify-combined.log"
    if ($vLogPath -and (Test-Path -LiteralPath $vLogPath -PathType Leaf)) {
      $vTail = ([System.IO.File]::ReadAllLines($vLogPath, $u8) | Select-Object -Last 40) -join "`n"
      if ($vTail.Trim()) {
        [void]$sb.AppendLine("## Latest Verification Output (Tail)")
        [void]$sb.AppendLine((Redact-Secrets $vTail.Trim()))
        [void]$sb.AppendLine("")
      }
    }
  }

  if (-not [string]::IsNullOrWhiteSpace($tailFull) -and $packedSet.Add($tailFull) -and (Test-Path -LiteralPath $tailFull -PathType Leaf)) {
    [void]$sb.AppendLine((Read-Utf8 $TailPath).Trim())
    [void]$sb.AppendLine("")
  }

  $dest = if ($DestPath) { $DestPath } else { ".ai-workflow\PROMPT_PACK.md" }
  Write-Utf8NoBom $dest $sb.ToString()
  return [pscustomobject]@{
    OutPath = Resolve-FullPath $dest
    Bytes   = [System.Text.Encoding]::UTF8.GetByteCount($sb.ToString())
  }
}

function Resolve-OrAutoPackInput([string]$DefaultPackPath) {
  if (-not [string]::IsNullOrWhiteSpace($InFile)) { return $InFile }
  if ($Preset -ne "none" -or -not [string]::IsNullOrWhiteSpace($Header) -or -not [string]::IsNullOrWhiteSpace($SpecFile) -or @($ExtraFiles).Count -gt 0 -or -not [string]::IsNullOrWhiteSpace($TailFile) -or -not [string]::IsNullOrWhiteSpace($Prompt) -or -not [string]::IsNullOrWhiteSpace($PromptFile)) {
    $combHdr = $Header
    $pTxt = if (-not [string]::IsNullOrWhiteSpace($Prompt)) { $Prompt } elseif (-not [string]::IsNullOrWhiteSpace($PromptFile)) { Resolve-UserPromptText } else { "" }
    if ($pTxt) {
      $combHdr = if ($combHdr) { "$combHdr`n`n$pTxt" } else { $pTxt }
    }
    $pRes = Invoke-PackPrompt -PresetName $Preset -HeaderText $combHdr -SpecPath $SpecFile -MilestoneId $Milestone -ExtraPaths $ExtraFiles -TailPath $TailFile -DestPath $DefaultPackPath -UseSchema (-not [string]::IsNullOrWhiteSpace($SchemaFile)) -SchemaPath $SchemaFile
    return $pRes.OutPath
  }
  return ""
}

function Invoke-ClaudeCli([string]$InputPath, [string]$OutputPath, [string]$ExecProfile, [string]$ExecEffort, [string]$ExecModel, [bool]$IsAllowMcp, [bool]$IsKeepSession, [bool]$IsTempMode) {
  $inFull = Resolve-FullPath $InputPath
  if ([string]::IsNullOrWhiteSpace($inFull) -or -not (Test-Path -LiteralPath $inFull -PathType Leaf)) { throw "Input file not found: '$InputPath'" }
  if (-not [string]::IsNullOrWhiteSpace($SchemaFile)) {
    $sfChk = Resolve-FullPath $SchemaFile
    if (-not $sfChk -or -not (Test-Path -LiteralPath $sfChk -PathType Leaf)) { throw "SchemaFile not found: '$SchemaFile'" }
  }

  $effProf = if ($ExecProfile -eq "auto") {
    $hasRepoSources = (@(Get-PrunedFiles -RootDir $ProjectDir -IncludeBuildOutputs $false -MaxFiles 1 -SourceOnly).Count -gt 0)
    if ($hasRepoSources -or $Preset -in @("review", "fix-plan", "signoff", "optimize")) { "review" } else { "brain" }
  } else { $ExecProfile }

  if ($IsTempMode -and $OutputPath) {
    $candOut = Resolve-FullPath $OutputPath
    $projNorm = $ProjectDir.TrimEnd('\', '/')
    if ([string]::IsNullOrWhiteSpace($candOut) -or $candOut.Equals($projNorm, [System.StringComparison]::OrdinalIgnoreCase) -or $candOut.StartsWith("$projNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
      throw "Refusing to write OutFile inside ProjectDir (or invalid path) under ZeroTouchTemp mode."
    }
  }

  if (-not $IsTempMode) { [void](Ensure-WorkflowInit) }
  $outFull = if ($OutputPath) { Resolve-FullPath $OutputPath } elseif ($IsTempMode) { Join-Path $env:TEMP "claude-out-$PID-$([guid]::NewGuid().ToString('N')).md" } else { Resolve-FullPath ".ai-workflow\CLAUDE_OUT.md" }
  $errFull = if ($IsTempMode) { Join-Path $env:TEMP "claude-err-$PID-$([guid]::NewGuid().ToString('N')).log" } else { Resolve-FullPath ".ai-workflow\logs\claude.err" }

  Assert-SafeCliToken $ExecModel "Model"
  $claudeExe = Resolve-ClaudeExe
  $flags = [System.Collections.Generic.List[string]]::new()
  $flags.Add("-p")
  if ($ExecModel) { $flags.Add("--model `"$ExecModel`"") }

  $workDir = $ProjectDir
  if ($effProf -eq "brain") {
    $flags.Add("--tools=`"`"")
    $workDir = Get-CleanCwd
  } elseif ($effProf -eq "review") {
    $flags.Add("--permission-mode plan")
    $flags.Add("--tools=`"Read,Grep,Glob`"")
  } else {
    $flags.Add("--permission-mode bypassPermissions")
  }

  $flags.Add("--disable-slash-commands")
  if (-not $IsAllowMcp) { $flags.Add("--strict-mcp-config") }
  $flags.Add("--no-chrome")
  $flags.Add("--exclude-dynamic-system-prompt-sections")
  if (-not $IsKeepSession) { $flags.Add("--no-session-persistence") }
  $flags.Add("--effort $ExecEffort")

  $proc = $null
  try {
    $proc = Start-CmdProcess -ExePath $claudeExe -CliArgs ($flags -join " ") -InputPath $inFull -StdoutPath $outFull -StderrPath $errFull -WorkDir $workDir
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 0) {
      throw (Format-CliError -ToolName "claude" -ExitCode $proc.ExitCode -ErrFile $errFull -OutFile $outFull)
    }
    $text = [System.IO.File]::ReadAllText($outFull, $u8)
    return [pscustomobject]@{ Profile = $effProf; OutPath = $outFull; Content = $text }
  } finally {
    Stop-ProcessSafe $proc
    if ($IsTempMode) {
      if (-not $OutputPath) { Remove-Item -LiteralPath $outFull -Force -ErrorAction SilentlyContinue }
      Remove-Item -LiteralPath $errFull -Force -ErrorAction SilentlyContinue
    }
  }
}

function Invoke-CodexCli([string]$InputPath, [string]$OutputPath, [string]$ExecMode, [string]$ExecEffort, [string]$ExecModel, [string]$ExecSchema) {
  $gctx = Ensure-WorkflowInit
  $inFull = Resolve-FullPath $InputPath
  if ([string]::IsNullOrWhiteSpace($inFull) -or -not (Test-Path -LiteralPath $inFull -PathType Leaf)) { throw "Input file not found: '$InputPath'" }
  $outFull = if ($OutputPath) { Resolve-FullPath $OutputPath } else { Resolve-FullPath ".ai-workflow\CODEX_OUT.md" }
  if ([string]::IsNullOrWhiteSpace($outFull)) { throw "Invalid OutputPath: '$OutputPath'" }
  $outDir = [System.IO.Path]::GetDirectoryName($outFull)
  if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { [void][System.IO.Directory]::CreateDirectory($outDir) }
  $stdoutLog = Resolve-FullPath ".ai-workflow\logs\codex-stdout.log"
  $errFull = Resolve-FullPath ".ai-workflow\logs\codex.err"

  Assert-SafeCliToken $ExecModel "Model"
  $codexExe = Resolve-CodexExe
  $flags = [System.Collections.Generic.List[string]]::new()
  $flags.Add("exec")
  if ($ExecMode -eq "readonly") {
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
  if ($ExecModel) { $flags.Add("-m `"$ExecModel`"") }
  $flags.Add("-c `"model_reasoning_effort='$ExecEffort'`"")
  if ($ExecSchema) {
    $sf = Resolve-FullPath $ExecSchema
    if (-not $sf -or -not (Test-Path -LiteralPath $sf -PathType Leaf)) { throw "SchemaFile not found: '$ExecSchema'" }
    $flags.Add("--output-schema `"$sf`"")
  }
  $flags.Add("-o `"$outFull`"")
  $flags.Add("-")

  $proc = $null
  try {
    $proc = Start-CmdProcess -ExePath $codexExe -CliArgs ($flags -join " ") -InputPath $inFull -StdoutPath $stdoutLog -StderrPath $errFull -WorkDir $ProjectDir
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 0) {
      throw (Format-CliError -ToolName "codex" -ExitCode $proc.ExitCode -ErrFile $errFull -OutFile $stdoutLog)
    }
    return [pscustomobject]@{ OutPath = $outFull; Content = (Read-Utf8 $outFull) }
  } finally {
    Stop-ProcessSafe $proc
  }
}

function Invoke-AgyCli([string]$InputPath, [string]$OutputPath, [string]$ExecEffort, [string]$ExecModel, [string]$ExecSchema) {
  [void](Ensure-WorkflowInit)
  $inFull = Resolve-FullPath $InputPath
  if ([string]::IsNullOrWhiteSpace($inFull) -or -not (Test-Path -LiteralPath $inFull -PathType Leaf)) {
    throw "Input file not found: '$InputPath'"
  }
  $inContent = Read-Utf8 $inFull
  if ([string]::IsNullOrWhiteSpace($inContent)) {
    throw "Refusing to invoke agy with empty/whitespace stdin (prevents interactive TUI hang)."
  }
  $outFull = if ($OutputPath) { Resolve-FullPath $OutputPath } else { Resolve-FullPath ".ai-workflow\AGY_OUT.json" }
  $rawJson = Resolve-FullPath ".ai-workflow\logs\agy-raw.json"
  $errFull = Resolve-FullPath ".ai-workflow\logs\agy.err"
  $sf = if ($ExecSchema) { Resolve-FullPath $ExecSchema } else { Resolve-FullPath ".ai-workflow\strict-schema.json" }
  if (-not $sf -or -not (Test-Path -LiteralPath $sf -PathType Leaf)) { throw "SchemaFile not found: '$ExecSchema'" }

  Assert-SafeCliToken $ExecModel "Model"
  $agyExe = Resolve-AgyExe
  $cliArgs = "--mode plan --disable-slash-commands --effort $ExecEffort --output-format json --json-schema `"$sf`""
  if ($ExecModel) { $cliArgs = "--model `"$ExecModel`" $cliArgs" }

  $proc = $null
  try {
    $proc = Start-CmdProcess -ExePath $agyExe -CliArgs $cliArgs -InputPath $inFull -StdoutPath $rawJson -StderrPath $errFull -WorkDir $ProjectDir
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 0) {
      throw (Format-CliError -ToolName "agy" -ExitCode $proc.ExitCode -ErrFile $errFull -OutFile $rawJson)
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
    return [pscustomobject]@{ OutPath = $outFull; Content = $structuredJson }
  } finally {
    Stop-ProcessSafe $proc
  }
}

function Invoke-ParallelReviewCli([string]$InputPath, [string]$COutPath, [string]$XOutPath, [string]$ExecProfile, [string]$ExecEffort, [string]$CModel, [string]$XModel, [string]$ExecSchema) {
  $gctx = Ensure-WorkflowInit
  $inFull = Resolve-FullPath $InputPath
  if ([string]::IsNullOrWhiteSpace($inFull) -or -not (Test-Path -LiteralPath $inFull -PathType Leaf)) { throw "Input file not found: '$InputPath'" }

  $effProf = if ($ExecProfile -eq "auto") { "review" } else { $ExecProfile }
  $cOut = if ($COutPath) { Resolve-FullPath $COutPath } else { Resolve-FullPath ".ai-workflow\CLAUDE_REVIEW.md" }
  $xOut = if ($XOutPath) { Resolve-FullPath $XOutPath } else { Resolve-FullPath ".ai-workflow\CODEX_REVIEW.md" }
  foreach ($parOut in @($cOut, $xOut)) {
    if ([string]::IsNullOrWhiteSpace($parOut)) { throw "Invalid parallel review output path." }
    $parDir = [System.IO.Path]::GetDirectoryName($parOut)
    if ($parDir -and -not (Test-Path -LiteralPath $parDir)) { [void][System.IO.Directory]::CreateDirectory($parDir) }
  }
  $cErr = Resolve-FullPath ".ai-workflow\logs\claude-par.err"
  $xStdout = Resolve-FullPath ".ai-workflow\logs\codex-par-stdout.log"
  $xErr = Resolve-FullPath ".ai-workflow\logs\codex-par.err"

  if ($ExecProfile -eq "write") { throw "Parallel review is strictly read-only and forbids -Profile write." }
  Assert-SafeCliToken $CModel "ClaudeModel"
  Assert-SafeCliToken $XModel "CodexModel"
  $cModelArg = if ($CModel) { " --model `"$CModel`"" } else { "" }
  $cFlags = if ($effProf -eq "brain") {
    "-p$cModelArg --tools=`"`" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort $ExecEffort"
  } else {
    "-p$cModelArg --permission-mode plan --tools=`"Read,Grep,Glob`" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort $ExecEffort"
  }
  $cWorkDir = if ($effProf -eq "brain") { Get-CleanCwd } else { $ProjectDir }

  $xFlags = "exec -s read-only --ephemeral -c `"mcp_servers={}`" -c `"plugins={}`" -c `"notify=[]`" --disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation -c `"model_reasoning_effort='$ExecEffort'`""
  if ($XModel) { $xFlags += " -m `"$XModel`"" }
  if (-not $gctx.IsRealGit) { $xFlags += " --skip-git-repo-check" }
  if ($ExecSchema) {
    $sfPar = Resolve-FullPath $ExecSchema
    if (-not $sfPar -or -not (Test-Path -LiteralPath $sfPar -PathType Leaf)) { throw "SchemaFile not found: '$ExecSchema'" }
    $xFlags += " --output-schema `"$sfPar`""
  }
  $xFlags += " -o `"$xOut`" -"

  $pClaude = $null
  $pCodex  = $null
  try {
    $pClaude = Start-CmdProcess -ExePath (Resolve-ClaudeExe) -CliArgs $cFlags -InputPath $inFull -StdoutPath $cOut -StderrPath $cErr -WorkDir $cWorkDir
    $pCodex  = Start-CmdProcess -ExePath (Resolve-CodexExe)  -CliArgs $xFlags -InputPath $inFull -StdoutPath $xStdout -StderrPath $xErr -WorkDir $ProjectDir

    $pClaude.WaitForExit()
    $pCodex.WaitForExit()

    if ($pClaude.ExitCode -ne 0) { throw (Format-CliError -ToolName "Parallel Claude" -ExitCode $pClaude.ExitCode -ErrFile $cErr -OutFile $cOut) }
    if ($pCodex.ExitCode -ne 0)  { throw (Format-CliError -ToolName "Parallel Codex" -ExitCode $pCodex.ExitCode -ErrFile $xErr -OutFile $xStdout) }
    return [pscustomobject]@{
      ClaudePath    = $cOut
      CodexPath     = $xOut
      ClaudeContent = (Read-Utf8 $cOut)
      CodexContent  = (Read-Utf8 $xOut)
    }
  } finally {
    Stop-ProcessSafe $pClaude
    Stop-ProcessSafe $pCodex
  }
}

switch ($Action) {
  "init" {
    $gctx = Ensure-WorkflowInit
    $snapDir = Resolve-FullPath ".ai-workflow\snapshots"
    if (Test-Path -LiteralPath $snapDir -PathType Container) {
      Get-ChildItem -LiteralPath $snapDir -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^(?:r\d+\.sha|r0_wt\.sha|r1_scope\.txt)$' } |
        Remove-Item -Force -ErrorAction SilentlyContinue
    }
    $pinBase = if ($gctx.IsRealGit) { Resolve-TreeOrEmpty $gctx.ExtraEnv "HEAD" } else { New-WarmSnapshot -SnapRound -1 }
    Write-Utf8NoBom ".ai-workflow\snapshots\init_base.sha" "$pinBase`n"
    Write-Output "INIT_OK realGit=$($gctx.IsRealGit) claude=$(Resolve-ClaudeExe) codex=$(Resolve-CodexExe) agy=$(Resolve-AgyExe)"
  }

  "snapshot" {
    $sha = New-WarmSnapshot -SnapRound $Round -SaveRoundSha:($Round -ge 0)
    Write-Output $sha
  }

  "map" {
    $mRes = Invoke-MapWorkspace -TargetList $Targets
    Write-Output "MAP_OK files=$($mRes.FileCount) truncated=$($mRes.Truncated) sliced=$($mRes.SlicedFiles) fullRepo=$($mRes.FullRepoCovered)"
  }

  "slice-diff" {
    $sRes = Invoke-SliceDiff -SliceRound $Round -SliceScope $Scope -SliceBase $Base -SliceCommit $Commit -IsFullCum $FullCumulative.IsPresent -DestPath $OutFile
    Write-Output "SLICE_OK scope=$($sRes.Scope) cumLines=$($sRes.CumLines) deltaMode=$($sRes.DeltaMode) noChanges=$($sRes.NoChanges) out=$($sRes.OutPath)"
  }

  "pack" {
    $pRes = Invoke-PackPrompt -PresetName $Preset -HeaderText $Header -SpecPath $SpecFile -MilestoneId $Milestone -ExtraPaths $ExtraFiles -TailPath $TailFile -DestPath $(if ($OutFile) { $OutFile } else { ".ai-workflow\PROMPT_PACK.md" }) -UseSchema (-not [string]::IsNullOrWhiteSpace($SchemaFile)) -SchemaPath $SchemaFile
    Write-Output "PACK_OK bytes=$($pRes.Bytes) out=$($pRes.OutPath)"
  }

  "ledger-append" {
    [void](Ensure-WorkflowInit)
    $ledgerPath = Resolve-FullPath ".ai-workflow\ISSUES_LEDGER.md"
    $cleanTrace = Redact-Secrets (($Trace -replace '\r?\n', ' ').Trim())
    $cleanStatus = Redact-Secrets (($Status -replace '\r?\n', ' ').Trim())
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
    $proc = $null
    $outStr = ""
    $errStr = ""
    try {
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
    } finally {
      Stop-ProcessSafe $proc
      Remove-Item -LiteralPath $rawLog, $errLog, $runCmd -Force -ErrorAction SilentlyContinue
    }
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
    $resolvedIn = if ($ZeroTouchTemp) { $InFile } else { Resolve-OrAutoPackInput ".ai-workflow\AUTO_CLAUDE_IN.md" }
    $res = Invoke-ClaudeCli -InputPath $resolvedIn -OutputPath $OutFile -ExecProfile $Profile -ExecEffort $Effort -ExecModel $Model -IsAllowMcp $AllowMcp.IsPresent -IsKeepSession $KeepSession.IsPresent -IsTempMode $ZeroTouchTemp.IsPresent
    if ($ZeroTouchTemp -and -not $OutFile) {
      Write-Output $res.Content
    } else {
      Write-Output "CLAUDE_OK profile=$($res.Profile) out=$($res.OutPath)"
    }
  }

  "ask-codex" {
    $resolvedIn = Resolve-OrAutoPackInput ".ai-workflow\AUTO_CODEX_IN.md"
    $res = Invoke-CodexCli -InputPath $resolvedIn -OutputPath $OutFile -ExecMode $Mode -ExecEffort $Effort -ExecModel $Model -ExecSchema $SchemaFile
    Write-Output "CODEX_OK mode=$Mode out=$($res.OutPath)"
  }

  "ask-agy" {
    $resolvedIn = Resolve-OrAutoPackInput ".ai-workflow\AUTO_AGY_IN.md"
    $res = Invoke-AgyCli -InputPath $resolvedIn -OutputPath $OutFile -ExecEffort $Effort -ExecModel $Model -ExecSchema $SchemaFile
    Write-Output "AGY_OK out=$($res.OutPath)"
  }

  "parallel-review" {
    $resolvedIn = Resolve-OrAutoPackInput ".ai-workflow\AUTO_PAR_IN.md"
    $res = Invoke-ParallelReviewCli -InputPath $resolvedIn -COutPath $ClaudeOutFile -XOutPath $CodexOutFile -ExecProfile $Profile -ExecEffort $Effort -CModel $ClaudeModel -XModel $CodexModel -ExecSchema $SchemaFile
    Write-Output "PARALLEL_REVIEW_OK claude=$($res.ClaudePath) codex=$($res.CodexPath)"
  }

  "spec-claude" {
    if ($Profile -eq "write") { throw "spec-claude is strictly read-only and forbids -Profile write." }
    $mRes = Invoke-MapWorkspace -TargetList $Targets
    $reqText = Resolve-UserPromptText
    if ([string]::IsNullOrWhiteSpace($reqText)) { throw "spec-claude requires -Prompt, -PromptFile, or -InFile." }

    $reqSb = [System.Text.StringBuilder]::new()
    if (-not [string]::IsNullOrWhiteSpace($Context)) {
      [void]$reqSb.AppendLine("## Conversation Context`n$($Context.Trim())`n")
    }
    [void]$reqSb.AppendLine("## User Request (Verbatim)`n$reqText")
    Write-Utf8NoBom ".ai-workflow\SPEC_REQUEST.md" $reqSb.ToString()

    $effPreset = if ($Preset -eq "none") { "architect" } else { $Preset }
    $extras = @(".ai-workflow\SPEC_REQUEST.md", ".ai-workflow\REPO_MAP.md", ".ai-workflow\TARGET_SLICE.md") + @($ExtraFiles)
    $packRes = Invoke-PackPrompt -PresetName $effPreset -HeaderText $Header -ExtraPaths $extras -DestPath ".ai-workflow\SPEC_IN.md" -IncludeLedger $false

    $effProf = if ($Profile -eq "auto") {
      if ($mRes.Truncated -or @($ExtraFiles).Count -gt 0) { "review" } else { "brain" }
    } else { $Profile }
    $specDest = if ($OutFile) { $OutFile } else { ".ai-workflow\DESIGN_SPEC.md" }
    $cRes = Invoke-ClaudeCli -InputPath $packRes.OutPath -OutputPath $specDest -ExecProfile $effProf -ExecEffort $Effort -ExecModel $Model -IsAllowMcp $AllowMcp.IsPresent -IsKeepSession $KeepSession.IsPresent -IsTempMode $false
    Write-Output "SPEC_OK profile=$($cRes.Profile) truncated=$($mRes.Truncated) out=$($cRes.OutPath)"
  }

  "audit-codex" {
    $effPreset = if ($Preset -eq "none") { "review" } else { $Preset }
    $hasTargetContext = ($effPreset -eq "optimize" -or ($Targets -and @($Targets).Count -gt 0))
    if ($hasTargetContext) { [void](Invoke-MapWorkspace -TargetList $Targets) }

    $sRes = Invoke-SliceDiff -SliceRound $Round -SliceScope $Scope -SliceBase $Base -SliceCommit $Commit -IsFullCum $FullCumulative.IsPresent -DestPath ".ai-workflow\DIFF_SLICE.md"
    if ($Round -le 1 -and $sRes.NoChanges -and -not $hasTargetContext -and $effPreset -ne "signoff") {
      Write-Output "NO_CHANGES scope=$($sRes.Scope)"
      break
    }
    $extras = if ($hasTargetContext) { @(".ai-workflow\REPO_MAP.md", ".ai-workflow\TARGET_SLICE.md") + @($ExtraFiles) } else { @($ExtraFiles) }
    $tmpPrompt = ".ai-workflow\logs\audit-in-$PID-$([guid]::NewGuid().ToString('N').Substring(0,8)).md"
    try {
      $pRes = Invoke-PackPrompt -PresetName $effPreset -HeaderText $Header -SpecPath $SpecFile -MilestoneId $Milestone -ExtraPaths $extras -TailPath $sRes.OutPath -DestPath $tmpPrompt -UseSchema (-not [string]::IsNullOrWhiteSpace($SchemaFile)) -SchemaPath $SchemaFile
      $dest = if ($OutFile) { $OutFile } else { ".ai-workflow\CODEX_OUT.md" }
      $xRes = Invoke-CodexCli -InputPath $pRes.OutPath -OutputPath $dest -ExecMode "readonly" -ExecEffort $Effort -ExecModel $(if ($CodexModel) { $CodexModel } else { $Model }) -ExecSchema $SchemaFile
      Write-Output "AUDIT_META scope=$($sRes.Scope) deltaMode=$($sRes.DeltaMode) cumLines=$($sRes.CumLines) out=$($xRes.OutPath)"
      Write-Output $xRes.Content.Trim()
    } finally {
      Remove-Item -LiteralPath (Resolve-FullPath $tmpPrompt) -Force -ErrorAction SilentlyContinue
    }
  }

  "audit-dual" {
    if ($Profile -eq "write") { throw "audit-dual is strictly read-only and forbids -Profile write." }
    $effPreset = if ($Preset -eq "none") { "review" } else { $Preset }
    $hasTargetContext = ($effPreset -eq "optimize" -or ($Targets -and @($Targets).Count -gt 0))
    if ($hasTargetContext) { [void](Invoke-MapWorkspace -TargetList $Targets) }

    $sRes = Invoke-SliceDiff -SliceRound $Round -SliceScope $Scope -SliceBase $Base -SliceCommit $Commit -IsFullCum $FullCumulative.IsPresent -DestPath ".ai-workflow\DIFF_SLICE.md"
    if ($Round -le 1 -and $sRes.NoChanges -and -not $hasTargetContext -and $effPreset -ne "signoff") {
      Write-Output "NO_CHANGES scope=$($sRes.Scope)"
      break
    }
    $extras = if ($hasTargetContext) { @(".ai-workflow\REPO_MAP.md", ".ai-workflow\TARGET_SLICE.md") + @($ExtraFiles) } else { @($ExtraFiles) }
    $tmpPrompt = ".ai-workflow\logs\audit-in-$PID-$([guid]::NewGuid().ToString('N').Substring(0,8)).md"
    try {
      $pRes = Invoke-PackPrompt -PresetName $effPreset -HeaderText $Header -SpecPath $SpecFile -MilestoneId $Milestone -ExtraPaths $extras -TailPath $sRes.OutPath -DestPath $tmpPrompt -UseSchema (-not [string]::IsNullOrWhiteSpace($SchemaFile)) -SchemaPath $SchemaFile
      $effProf = if ($Profile -eq "auto") { "review" } else { $Profile }
      $parRes = Invoke-ParallelReviewCli -InputPath $pRes.OutPath -COutPath $ClaudeOutFile -XOutPath $CodexOutFile -ExecProfile $effProf -ExecEffort $Effort -CModel $ClaudeModel -XModel $CodexModel -ExecSchema $SchemaFile
      Write-Output "AUDIT_META scope=$($sRes.Scope) deltaMode=$($sRes.DeltaMode) cumLines=$($sRes.CumLines)"
      Write-Output "=== CLAUDE ==="
      Write-Output $parRes.ClaudeContent.Trim()
      Write-Output "=== CODEX ==="
      Write-Output $parRes.CodexContent.Trim()
    } finally {
      Remove-Item -LiteralPath (Resolve-FullPath $tmpPrompt) -Force -ErrorAction SilentlyContinue
    }
  }

  "audit-claude" {
    if ($Profile -eq "write") { throw "audit-claude is strictly read-only and forbids -Profile write." }
    $effPreset = if ($Preset -eq "none") { "review" } else { $Preset }
    $hasTargetContext = ($effPreset -eq "optimize" -or ($Targets -and @($Targets).Count -gt 0))
    $mRes = $null
    if ($hasTargetContext) { $mRes = Invoke-MapWorkspace -TargetList $Targets }

    $sRes = Invoke-SliceDiff -SliceRound $Round -SliceScope $Scope -SliceBase $Base -SliceCommit $Commit -IsFullCum $FullCumulative.IsPresent -DestPath ".ai-workflow\DIFF_SLICE.md"
    if ($Round -le 1 -and $sRes.NoChanges -and -not $hasTargetContext -and $effPreset -ne "signoff") {
      Write-Output "NO_CHANGES scope=$($sRes.Scope)"
      break
    }
    $extras = if ($hasTargetContext) { @(".ai-workflow\REPO_MAP.md", ".ai-workflow\TARGET_SLICE.md") + @($ExtraFiles) } else { @($ExtraFiles) }
    $tmpPrompt = ".ai-workflow\logs\audit-in-$PID-$([guid]::NewGuid().ToString('N').Substring(0,8)).md"
    try {
      $pRes = Invoke-PackPrompt -PresetName $effPreset -HeaderText $Header -SpecPath $SpecFile -MilestoneId $Milestone -ExtraPaths $extras -TailPath $sRes.OutPath -DestPath $tmpPrompt -UseSchema (-not [string]::IsNullOrWhiteSpace($SchemaFile)) -SchemaPath $SchemaFile
      # Select 0-tool brain ONLY when 100% of workspace files are verbatim in the prompt without truncation; otherwise preserve v1 Read/Grep visibility
      $effProf = if ($Profile -eq "auto") {
        if ($sRes.AllFilesComplete -and (-not $mRes -or $mRes.FullRepoCovered)) { "brain" } else { "review" }
      } else { $Profile }
      $dest = if ($OutFile) { $OutFile } else { ".ai-workflow\CLAUDE_OUT.md" }
      $cRes = Invoke-ClaudeCli -InputPath $pRes.OutPath -OutputPath $dest -ExecProfile $effProf -ExecEffort $Effort -ExecModel $(if ($ClaudeModel) { $ClaudeModel } else { $Model }) -IsAllowMcp $AllowMcp.IsPresent -IsKeepSession $KeepSession.IsPresent -IsTempMode $false
      Write-Output "AUDIT_META scope=$($sRes.Scope) profile=$($cRes.Profile) deltaMode=$($sRes.DeltaMode) cumLines=$($sRes.CumLines) out=$($cRes.OutPath)"
      Write-Output $cRes.Content.Trim()
    } finally {
      Remove-Item -LiteralPath (Resolve-FullPath $tmpPrompt) -Force -ErrorAction SilentlyContinue
    }
  }

  "audit-agy" {
    $effPreset = if ($Preset -eq "none") { "agy-review" } else { $Preset }
    $sRes = Invoke-SliceDiff -SliceRound $Round -SliceScope $Scope -SliceBase $Base -SliceCommit $Commit -IsFullCum $FullCumulative.IsPresent -DestPath ".ai-workflow\DIFF_SLICE.md"
    if ($Round -le 1 -and $sRes.NoChanges) {
      Write-Output "NO_CHANGES scope=$($sRes.Scope)"
      break
    }
    $pRes = Invoke-PackPrompt -PresetName $effPreset -HeaderText $Header -SpecPath $SpecFile -MilestoneId $Milestone -ExtraPaths $ExtraFiles -TailPath $sRes.OutPath -DestPath ".ai-workflow\AGY_IN.md" -UseSchema $true -SchemaPath $SchemaFile
    $dest = if ($OutFile) { $OutFile } else { ".ai-workflow\AGY_OUT.json" }
    $aRes = Invoke-AgyCli -InputPath $pRes.OutPath -OutputPath $dest -ExecEffort $Effort -ExecModel $Model -ExecSchema $SchemaFile
    Write-Output "AUDIT_META scope=$($sRes.Scope) out=$($aRes.OutPath)"
    Write-Output $aRes.Content
  }

  "delegate-claude" {
    $reqText = Resolve-UserPromptText
    if ([string]::IsNullOrWhiteSpace($reqText)) { throw "delegate-claude requires -Prompt, -PromptFile, or -InFile." }
    $tmpIn = Join-Path $env:TEMP "claude-del-in-$PID-$([guid]::NewGuid().ToString('N')).md"
    try {
      $ctxVal = if ([string]::IsNullOrWhiteSpace($Context)) { "None (fresh task)." } else { $Context.Trim() }
      $payload = "## Conversation Context (from Antigravity)`n$ctxVal`n`n## User Request (Verbatim)`n$reqText"
      [System.IO.File]::WriteAllText($tmpIn, $payload, $u8)
      $cRes = Invoke-ClaudeCli -InputPath $tmpIn -OutputPath $OutFile -ExecProfile "write" -ExecEffort $Effort -ExecModel $Model -IsAllowMcp $AllowMcp.IsPresent -IsKeepSession $KeepSession.IsPresent -IsTempMode $true
      Write-Output $cRes.Content
    } finally {
      Remove-Item -LiteralPath $tmpIn -Force -ErrorAction SilentlyContinue
    }
  }

  "wave-init" {
    $gctx = Ensure-WorkflowInit
    if (-not $gctx.IsRealGit) { throw "wave-init requires a Git repository." }
    if ([string]::IsNullOrWhiteSpace($WaveTask) -or $WaveTask -notmatch '^[A-Za-z0-9._-]+$' -or $WaveTask -in @(".", "..")) { throw "Invalid -WaveTask identifier: '$WaveTask'" }

    $gitTopRaw = (Invoke-GitDirect -GitArgs @("rev-parse", "--show-toplevel")).Stdout.Trim()
    $gitTop = [System.IO.Path]::GetFullPath(($gitTopRaw -replace '/', '\'))
    $subPrefix = ""
    $gitTopNorm = $gitTop.TrimEnd('\', '/')
    if ($ProjectDir.Length -gt $gitTopNorm.Length -and $ProjectDir.StartsWith("$gitTopNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
      $subPrefix = ($ProjectDir.Substring($gitTopNorm.Length + 1) -replace '\\', '/').Trim('/')
    }
    $treeSha = New-WarmSnapshot -SnapRound -1
    $baseCommit = (Invoke-GitDirect -GitArgs @("-c", "user.name=ai-flow", "-c", "user.email=ai-flow@local", "commit-tree", $treeSha, "-m", "ai-wave-base-$WaveTask")).Stdout.Trim()
    $wtDir = Resolve-FullPath ".ai-workflow\wt\$WaveTask"
    if (Test-Path -LiteralPath $wtDir) {
      [void](Invoke-GitDirect -GitArgs @("worktree", "remove", "--force", $wtDir) -AllowNonZero)
      Remove-Item -LiteralPath $wtDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    [void](Invoke-GitDirect -GitArgs @("worktree", "add", "--detach", $wtDir, $baseCommit))
    Write-Utf8NoBom ".ai-workflow\snapshots\wave_$WaveTask.base" "$baseCommit`n"
    $wtOutDir = if ($subPrefix) { [System.IO.Path]::GetFullPath((Join-Path $wtDir ($subPrefix -replace '/', '\'))) } else { $wtDir }
    Write-Output $wtOutDir
  }

  "wave-merge" {
    $gctx = Ensure-WorkflowInit
    if ([string]::IsNullOrWhiteSpace($WaveTask) -or $WaveTask -notmatch '^[A-Za-z0-9._-]+$' -or $WaveTask -in @(".", "..")) { throw "Invalid -WaveTask identifier: '$WaveTask'" }
    $wtDir = Resolve-FullPath ".ai-workflow\wt\$WaveTask"
    $baseFile = Resolve-FullPath ".ai-workflow\snapshots\wave_$WaveTask.base"
    $baseCommit = (Read-Utf8 $baseFile).Trim()
    if (-not (Test-Path -LiteralPath $wtDir) -or -not $baseCommit) { throw "Worktree state missing for $WaveTask." }

    $gitTopRaw = (Invoke-GitDirect -GitArgs @("rev-parse", "--show-toplevel")).Stdout.Trim()
    $gitTop = [System.IO.Path]::GetFullPath(($gitTopRaw -replace '/', '\'))
    $subPrefix = ""
    $gitTopNorm = $gitTop.TrimEnd('\', '/')
    if ($ProjectDir.Length -gt $gitTopNorm.Length -and $ProjectDir.StartsWith("$gitTopNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
      $subPrefix = ($ProjectDir.Substring($gitTopNorm.Length + 1) -replace '\\', '/').Trim('/')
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
      if (Test-Path -LiteralPath $targetDel -PathType Leaf) { Remove-Item -LiteralPath $targetDel -Force }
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
    if ($Remove -and ($Remove -notmatch '^[A-Za-z0-9._-]+$' -or $Remove -in @(".", ".."))) {
      throw "Invalid skill name for -Remove: '$Remove'"
    }

    # 1. Validate ALL YAML frontmatter + CHAT_CONTEXT 1-to-1 rows + SVGs XML + W3bPro5 script.js BEFORE modifying any global directories
    $agyManaged = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot "antigravity-skills") -Directory)
    $ccManaged = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot "claude-code-skills") -Directory)
    $allSkills = @($agyManaged) + @($ccManaged)
    $expectedNames = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($dir in $allSkills) {
      [void]$expectedNames.Add($dir.Name)
      $sf = Join-Path $dir.FullName "SKILL.md"
      if (-not (Test-Path -LiteralPath $sf -PathType Leaf)) { throw "Missing SKILL.md in $($dir.FullName)" }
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
      if (-not $seenRows.Add($rName)) { throw "Duplicate skill row '$rName' in CHAT_CONTEXT.md" }
      if (-not $expectedNames.Contains($rName)) { throw "Stale/unknown skill row '$rName' in CHAT_CONTEXT.md" }
    }
    foreach ($exp in $expectedNames) {
      if (-not $seenRows.Contains($exp)) { throw "Missing skill row '$exp' in CHAT_CONTEXT.md" }
    }

    $svgs = @((Join-Path $repoRoot "assets\workflows.svg"))
    if (-not [string]::IsNullOrWhiteSpace($WebRepo) -and (Test-Path -LiteralPath $WebRepo)) {
      $webAssets = Join-Path $WebRepo "assets"
      if (Test-Path -LiteralPath $webAssets) {
        $svgs += @(Get-ChildItem -LiteralPath $webAssets -Filter "skill-*.svg" | ForEach-Object { $_.FullName })
      }
      $jsFile = Join-Path $WebRepo "script.js"
      if (Test-Path -LiteralPath $jsFile -PathType Leaf) {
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

    # 2. Stage & atomically swap each managed skill subfolder (preserving unmanaged sibling skills)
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

    foreach ($helperName in @("ai-flow.ps1", "ai-flow-fallback.md")) {
      $srcHelper = Join-Path $repoRoot "scripts\$helperName"
      if (Test-Path -LiteralPath $srcHelper -PathType Leaf) {
        $tmpH = Join-Path $cfgRoot "$helperName.tmp.$PID"
        Copy-Item -LiteralPath $srcHelper -Destination $tmpH -Force
        Move-Item -LiteralPath $tmpH -Destination (Join-Path $cfgRoot $helperName) -Force
      }
    }

    foreach ($dir in $agyManaged) {
      $stg = Join-Path $agyDest ".$($dir.Name).staging-$PID"
      $dstSub = Join-Path $agyDest $dir.Name
      if (Test-Path -LiteralPath $stg) { Remove-Item -LiteralPath $stg -Recurse -Force }
      Copy-Item -LiteralPath $dir.FullName -Destination $stg -Recurse -Force
      if (Test-Path -LiteralPath $dstSub) { Remove-Item -LiteralPath $dstSub -Recurse -Force }
      Move-Item -LiteralPath $stg -Destination $dstSub -Force
    }
    foreach ($dir in $ccManaged) {
      foreach ($destRoot in @($claudeDest, $agentsDest)) {
        if (-not (Test-Path -LiteralPath $destRoot)) { continue }
        $stg = Join-Path $destRoot ".$($dir.Name).staging-$PID"
        $dstSub = Join-Path $destRoot $dir.Name
        if (Test-Path -LiteralPath $stg) { Remove-Item -LiteralPath $stg -Recurse -Force }
        Copy-Item -LiteralPath $dir.FullName -Destination $stg -Recurse -Force
        if (Test-Path -LiteralPath $dstSub) { Remove-Item -LiteralPath $dstSub -Recurse -Force }
        Move-Item -LiteralPath $stg -Destination $dstSub -Force
      }
    }

    Write-Output "SYNC_SKILLS_OK count=$($allSkills.Count) svgs=$($svgs.Count)"
  }
}

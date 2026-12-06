<#
.SYNOPSIS
  Overnight two-stage runner v4 for `gemini-claude-codex`.
  Features .NET CWD sync, cold-start `-Prompt` / `-PromptFile`, milestone-scoped `TURN_INPUT.md`
  (preventing `--disable-slash-commands` skill-blindness), handle-safe `cmd.exe /d /s /c` redirection,
  native plugin-stripped `codex.exe`, warm-snapshot stall detection, false-positive-free quota checks,
  and exact terminal-event usage accounting across Gemini (`agy`), OpenAI (`codex`), and Anthropic (`claude`).

.EXAMPLE
  .\overnight-runner.ps1 -ProjectDir "D:\MyProject" -Prompt "Build an AXI4-Lite UART core" -MaxGeminiTurns 10 -MaxGptTurns 8
  .\overnight-runner.ps1 -ProjectDir "D:\MyProject" -Prompt "Test" -DryRun
#>
param(
  [Parameter(Mandatory = $true)]
  [string]$ProjectDir,

  [string]$Prompt = "",
  [string]$PromptFile = "",

  [string]$GeminiModel = "gemini-4-neon",
  [string]$GptModel = "gpt-6.2-sol",
  [ValidateSet("low", "medium", "high")]
  [string]$Effort = "medium",

  [int]$MaxGeminiTurns = 10,
  [int]$MaxGptTurns = 8,
  [long]$MaxGeminiWeightedTokens = 0,
  [long]$MaxGptWeightedTokens = 0,
  [int]$MaxStallTurns = 2,

  [switch]$DryRun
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
  [void][System.IO.Directory]::CreateDirectory($rawProj)
}
$ProjectDir = (Resolve-Path -LiteralPath $rawProj).ProviderPath
Set-Location -LiteralPath $ProjectDir
[System.Environment]::CurrentDirectory = $ProjectDir

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$aiFlowCandidates = @(
  ([System.IO.Path]::GetFullPath((Join-Path $scriptDir "..\..\..\scripts\ai-flow.ps1"))),
  (Join-Path $env:USERPROFILE ".gemini\config\ai-flow.ps1")
)
$aiFlow = $aiFlowCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $aiFlow) { throw "Cannot locate shared engine ai-flow.ps1." }

$workflowDir = Join-Path $ProjectDir ".ai-workflow"
$logsDir     = Join-Path $workflowDir "logs"
$stateFile   = Join-Path $workflowDir "STATE.md"
$specFile    = Join-Path $workflowDir "DESIGN_SPEC.md"
$promptStore = Join-Path $workflowDir "PROMPT.md"
$turnInput   = Join-Path $workflowDir "TURN_INPUT.md"
$logFile     = Join-Path $workflowDir "OVERNIGHT_LOG.md"

$initOut = (& $aiFlow -Action init -ProjectDir $ProjectDir) -join "`n"
$isRealGit = ($initOut -match '\brealGit=True\b')

if (-not [string]::IsNullOrWhiteSpace($PromptFile)) {
  $pfCandidates = if ([System.IO.Path]::IsPathRooted($PromptFile)) {
    @([System.IO.Path]::GetFullPath($PromptFile))
  } else {
    @(
      [System.IO.Path]::GetFullPath((Join-Path $callerDir $PromptFile)),
      [System.IO.Path]::GetFullPath((Join-Path $ProjectDir $PromptFile))
    )
  }
  $pf = $pfCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $pf) { throw "PromptFile not found: '$PromptFile'" }
  $Prompt = [System.IO.File]::ReadAllText($pf, $u8)
}
if (-not [string]::IsNullOrWhiteSpace($Prompt)) {
  [System.IO.File]::WriteAllText($promptStore, $Prompt, $u8)
}

if (-not (Test-Path -LiteralPath $specFile) -and -not (Test-Path -LiteralPath $promptStore)) {
  throw "Pre-flight failed: .ai-workflow/DESIGN_SPEC.md does not exist and neither -Prompt nor -PromptFile was provided."
}

function Write-Log([string]$msg) {
  $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
  $line = "[$ts] $msg"
  Write-Host $line
  $prev = if (Test-Path -LiteralPath $logFile) { [System.IO.File]::ReadAllText($logFile, $u8) } else { "" }
  [System.IO.File]::WriteAllText($logFile, "$prev$line`n", $u8)
}

function Is-ProjectComplete {
  if (-not (Test-Path -LiteralPath $stateFile)) { return $false }
  $raw = [System.IO.File]::ReadAllText($stateFile, $u8)
  return ($raw -match '(?im)^(?!.*(?:\[\s\]|\bnot\b|\bpending\b|\btodo\b|\bawaiting\b|\bbefore\b|\buntil\b|\bif\b|\bwhen\b)).*\bPROJECT_COMPLETE\b')
}

function Is-QuotaText([string]$text) {
  if ([string]::IsNullOrWhiteSpace($text)) { return $false }
  return $text -match "(?i)(quota|rate.?limit|429\s+Too\s+Many|limit reached|exhausted|insufficient_quota|usage limit|credit balance)"
}

function Get-RepoProgressFingerprint {
  $stateHash = if (Test-Path -LiteralPath $stateFile -PathType Leaf) { (Get-FileHash -LiteralPath $stateFile -Algorithm SHA256).Hash } else { "NO_STATE" }
  $treeSha = (& $aiFlow -Action snapshot -ProjectDir $ProjectDir -Round -1 | Select-Object -Last 1).ToString().Trim()
  return "$stateHash::$treeSha"
}

function Resolve-NextMilestone {
  if (-not (Test-Path -LiteralPath $specFile)) { return "COLD_START" }
  $specRaw = [System.IO.File]::ReadAllText($specFile, $u8)
  $stateRaw = if (Test-Path -LiteralPath $stateFile) { [System.IO.File]::ReadAllText($stateFile, $u8) } else { "" }
  $mIds = @([regex]::Matches($specRaw, '(?im)^##\s+.*\b(M\d+)\b') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
  foreach ($m in $mIds) {
    $donePattern = "(?im)^(?!.*(?:\[\s\]|\bnot\b|\bpending\b|\btodo\b|\bin[_\s-]?progress\b|\bawaiting\b|\bbefore\b|\buntil\b)).*\b$([regex]::Escape($m))\b[^\r\n]*?\b(?:MILESTONE_APPROVED|DONE|COMPLETE)\b"
    if ($stateRaw -notmatch $donePattern) {
      return $m
    }
  }
  return "PHASE3_SIGNOFF"
}

function Pack-TurnInput([string]$StageRole) {
  $phaseTarget = Resolve-NextMilestone
  $hdr = [System.Text.StringBuilder]::new()
  [void]$hdr.AppendLine(('# Autonomous Execution Contract ({0})' -f $StageRole))
  [void]$hdr.AppendLine(('- Shared deterministic engine: "{0}" (use `-Action spec-claude|audit-codex|audit-claude|ask-claude|ask-codex|verify|ledger-append`).' -f $aiFlow))
  [void]$hdr.AppendLine('- Role Lock: Claude (`spec-claude` / `audit-claude` / `ask-claude`) is SOLE Chief Architect; never improvise architecture or unilaterally reject `[P0]`/`[P1]` review items.')
  [void]$hdr.AppendLine('- Append status events strictly at EOF of `.ai-workflow/ISSUES_LEDGER.md` and update `.ai-workflow/STATE.md` before finishing.')

  if ($phaseTarget -eq "COLD_START") {
    $rawReq = [System.IO.File]::ReadAllText($promptStore, $u8)
    [void]$hdr.AppendLine('')
    [void]$hdr.AppendLine('## Task: Phase 0+1 Grounded Spec Lock')
    [void]$hdr.AppendLine(('1. Run `& "{0}" -Action spec-claude -ProjectDir "{1}" -PromptFile "{2}"` (pass `-Targets` for relevant files/dirs; run `ask-codex -Mode readonly -Model "{3}" -Effort low` scout first only if `> 3` files have hidden cross-module dataflow).' -f $aiFlow, $ProjectDir, $promptStore, $GptModel))
    [void]$hdr.AppendLine(('2. If `> 2` files / new architecture, run `& "{0}" -Action ask-codex -Mode readonly -Model "{1}" -Preset design-critique -SpecFile .ai-workflow/DESIGN_SPEC.md` and refine via `ask-claude` if `[P0]`/`[P1]` gaps appear.' -f $aiFlow, $GptModel))
    [void]$hdr.AppendLine('3. Record locked milestones as `M1: PENDING` in `.ai-workflow/STATE.md`.')
    [void]$hdr.AppendLine(("`n## Verbatim User Request`n{0}" -f $rawReq))
    [System.IO.File]::WriteAllText($turnInput, $hdr.ToString(), $u8)
  } elseif ($phaseTarget -eq "PHASE3_SIGNOFF") {
    [void]$hdr.AppendLine('')
    [void]$hdr.AppendLine('## Task: Phase 3 Full Verification & Claude Final Sign-Off')
    [void]$hdr.AppendLine(('1. Run full build/test suite via `ai-flow.ps1 -Action verify` and run `& "{0}" -Action audit-claude -Preset signoff -FullCumulative -SpecFile "{1}"`.' -f $aiFlow, $specFile))
    [void]$hdr.AppendLine('2. Write `PROJECT_COMPLETE` on its own line in `.ai-workflow/STATE.md` ONLY when Claude outputs `PROJECT_COMPLETE`.')
    [void](& $aiFlow -Action pack -ProjectDir $ProjectDir -Header $hdr.ToString() -SpecFile $specFile -TailFile $stateFile -OutFile $turnInput)
  } else {
    [void]$hdr.AppendLine('')
    [void]$hdr.AppendLine(('## Task: Execute Milestone {0} Only' -f $phaseTarget))
    [void]$hdr.AppendLine(('1. Implement ONLY `{0}` strictly per `DESIGN_SPEC.md` and run `ai-flow.ps1 -Action verify`.' -f $phaseTarget))
    if ($StageRole -like "*Stage 1*") {
      [void]$hdr.AppendLine(('2. Run `& "{0}" -Action audit-codex -Model "{1}" -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone {2}`. Only fix unambiguous mechanical `[P2]`/guard items locally; for any `[P0]` or `[P1]` design/logic item, run `& "{0}" -Action ask-claude -Preset fix-plan -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone {2} -TailFile .ai-workflow/CODEX_OUT.md` first.' -f $aiFlow, $GptModel, $phaseTarget))
    } else {
      [void]$hdr.AppendLine(('2. Run `& "{0}" -Action audit-claude -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone {1}`, append findings via `ledger-append`, apply Claude''s required fixes strictly, and re-verify via `-Action verify`.' -f $aiFlow, $phaseTarget))
    }
    [void]$hdr.AppendLine(('3. Record `{0}: MILESTONE_APPROVED` in `.ai-workflow/STATE.md` once verified clean.' -f $phaseTarget))
    [void](& $aiFlow -Action pack -ProjectDir $ProjectDir -Header $hdr.ToString() -SpecFile $specFile -Milestone $phaseTarget -TailFile $stateFile -OutFile $turnInput)
  }
  return $phaseTarget
}

function Parse-TurnTelemetry([string]$JsonLogPath, [string]$ErrLogPath, [int]$ExitCode, [string]$Provider) {
  $score = [long]0
  $quotaHit = $false

  if ($ExitCode -ne 0 -and (Test-Path -LiteralPath $ErrLogPath)) {
    if (Is-QuotaText ([System.IO.File]::ReadAllText($ErrLogPath, $u8))) { $quotaHit = $true }
  }

  if (Test-Path -LiteralPath $JsonLogPath) {
    foreach ($line in [System.IO.File]::ReadLines($JsonLogPath, $u8)) {
      $trim = $line.Trim()
      if (-not $trim.StartsWith("{")) { continue }
      try {
        $ev = $trim | ConvertFrom-Json -ErrorAction Stop
      } catch {
        continue
      }

      if ($Provider -eq "agy") {
        $evName = if ($ev.PSObject.Properties["event"]) { [string]$ev.event } else { "" }
        if ($evName -eq "error") {
          if (Is-QuotaText ($trim)) { $quotaHit = $true }
        } elseif ($evName -eq "result" -and $ev.PSObject.Properties["result"]) {
          $res = $ev.result
          if ($res.PSObject.Properties["status"] -and [string]$res.status -ne "SUCCESS") {
            if (Is-QuotaText ($trim)) { $quotaHit = $true }
          }
          if ($res.PSObject.Properties["usage"] -and $null -ne $res.usage) {
            $u = $res.usage
            $inTok    = if ($u.PSObject.Properties["input_tokens"])      { [long]$u.input_tokens }      else { 0L }
            $cacheTok = if ($u.PSObject.Properties["cache_read_tokens"]) { [long]$u.cache_read_tokens } else { 0L }
            $outTok   = if ($u.PSObject.Properties["output_tokens"])     { [long]$u.output_tokens }     else { 0L }
            $thinkTok = if ($u.PSObject.Properties["thinking_tokens"])   { [long]$u.thinking_tokens }   else { 0L }
            $score += [long]([math]::Round($inTok + (0.1 * $cacheTok) + (4.0 * ($outTok + $thinkTok))))
          }
        }
      } elseif ($Provider -eq "codex") {
        $evType = if ($ev.PSObject.Properties["type"]) { [string]$ev.type } else { "" }
        if ($evType -in @("error", "turn.failed")) {
          if (Is-QuotaText ($trim)) { $quotaHit = $true }
        } elseif ($evType -eq "turn.completed" -and $ev.PSObject.Properties["usage"] -and $null -ne $ev.usage) {
          $u = $ev.usage
          $inTotal  = if ($u.PSObject.Properties["input_tokens"])        { [long]$u.input_tokens }        else { 0L }
          $inCached = if ($u.PSObject.Properties["cached_input_tokens"]) { [long]$u.cached_input_tokens } else { 0L }
          $outTotal = if ($u.PSObject.Properties["output_tokens"])       { [long]$u.output_tokens }       else { 0L }
          $uncached = [Math]::Max(0L, $inTotal - $inCached)
          $score += [long]([math]::Round($uncached + (0.1 * $inCached) + (4.0 * $outTotal)))
        }
      } elseif ($Provider -eq "claude") {
        $evType = if ($ev.PSObject.Properties["type"]) { [string]$ev.type } else { "" }
        if ($evType -eq "result" -and $ev.PSObject.Properties["usage"] -and $null -ne $ev.usage) {
          $u = $ev.usage
          $inTok  = if ($u.PSObject.Properties["input_tokens"])                { [long]$u.input_tokens }                else { 0L }
          $cWrite = if ($u.PSObject.Properties["cache_creation_input_tokens"]) { [long]$u.cache_creation_input_tokens } else { 0L }
          $cRead  = if ($u.PSObject.Properties["cache_read_input_tokens"])     { [long]$u.cache_read_input_tokens }     else { 0L }
          $outTok = if ($u.PSObject.Properties["output_tokens"])               { [long]$u.output_tokens }               else { 0L }
          $score += [long]([math]::Round($inTok + (1.25 * $cWrite) + (0.1 * $cRead) + (4.0 * $outTok)))
        }
      }
    }
  }
  return [pscustomobject]@{ Score = $score; QuotaHit = $quotaHit }
}

function Invoke-CmdRedirect([string]$ExePath, [string]$CliArgs, [string]$InPath, [string]$OutPath, [string]$ErrPath) {
  $psi = [System.Diagnostics.ProcessStartInfo]::new()
  $psi.FileName = "cmd.exe"
  $psi.WorkingDirectory = $ProjectDir
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $inRedirect = if ($InPath) { "< `"$InPath`"" } else { "< NUL" }
  $psi.Arguments = "/d /s /c `"`"$ExePath`" $CliArgs $inRedirect > `"$OutPath`" 2> `"$ErrPath`"`""
  $p = $null
  try {
    $p = [System.Diagnostics.Process]::Start($psi)
    $p.WaitForExit()
    return $p.ExitCode
  } finally {
    if ($null -ne $p) {
      try {
        if (-not $p.HasExited) { & taskkill.exe /T /F /PID $p.Id 2>$null | Out-Null }
      } catch {}
      try { $p.Dispose() } catch {}
    }
  }
}

function Resolve-ToolBinary([string[]]$ExplicitPaths, [string[]]$CommandNames) {
  foreach ($ep in $ExplicitPaths) {
    if ($ep -and (Test-Path -LiteralPath $ep)) { return $ep }
  }
  foreach ($cn in $CommandNames) {
    $cmd = Get-Command $cn -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and $cmd.Source -notlike "*.ps1") { return $cmd.Source }
  }
  return ""
}

$agyBin = Resolve-ToolBinary -ExplicitPaths @("$env:LOCALAPPDATA\agy\bin\agy.exe") -CommandNames @("agy.exe", "agy.cmd", "agy")
$nativeCodex = "$env:APPDATA\npm\node_modules\@openai\codex\node_modules\@openai\codex-win32-x64\vendor\x86_64-pc-windows-msvc\bin\codex.exe"
$codexBin = Resolve-ToolBinary -ExplicitPaths @($nativeCodex) -CommandNames @("codex.exe", "codex.cmd", "codex")
$claudeBin = Resolve-ToolBinary -ExplicitPaths @("$env:USERPROFILE\.local\bin\claude.exe") -CommandNames @("claude.exe", "claude.cmd", "claude")

Write-Log "=== OVERNIGHT RUNNER V4 STARTED (Project: $ProjectDir) ==="
if (-not $DryRun) {
  if (-not $agyBin -or -not (Test-Path -LiteralPath $agyBin))       { throw "Pre-flight failed: agy executable not found." }
  if (-not $codexBin -or -not (Test-Path -LiteralPath $codexBin))   { throw "Pre-flight failed: codex executable not found." }
  if (-not $claudeBin -or -not (Test-Path -LiteralPath $claudeBin)) { throw "Pre-flight failed: claude executable not found." }
  Write-Log "Pre-flight OK: agy='$agyBin', codex='$codexBin', claude='$claudeBin'"
} else {
  if (-not $agyBin)    { $agyBin = "agy.exe" }
  if (-not $codexBin)  { $codexBin = "codex.exe" }
  if (-not $claudeBin) { $claudeBin = "claude.exe" }
}

# =====================================================================
# STAGE 1: GEMINI 4 NEON -> UP TO ~70% CAP (PRESERVE ~20% BUFFER)
# =====================================================================
$geminiTurns = 0
$geminiScore = [long]0
$stallCount  = 0
$stage1Reason = "completed"

while (-not (Is-ProjectComplete)) {
  if ($geminiTurns -ge $MaxGeminiTurns) {
    $stage1Reason = "Reached MaxGeminiTurns ($MaxGeminiTurns) -- preserving ~20% Gemini buffer"
    break
  }
  if ($MaxGeminiWeightedTokens -gt 0 -and $geminiScore -ge $MaxGeminiWeightedTokens) {
    $stage1Reason = "Reached MaxGeminiWeightedTokens ($geminiScore / $MaxGeminiWeightedTokens) -- preserving ~20% Gemini buffer"
    break
  }

  $beforeFp = Get-RepoProgressFingerprint
  $targetPhase = Pack-TurnInput -StageRole "Stage 1 Primary Worker (Gemini)"
  $geminiTurns++
  Write-Log "[Stage 1 | Turn $geminiTurns/$MaxGeminiTurns | Target: $targetPhase] Starting..."

  $agyArgs = "--mode auto --disable-slash-commands --model `"$GeminiModel`" --effort $Effort --output-format stream-json -p `"Execute .ai-workflow/TURN_INPUT.md strictly.`""
  if ($DryRun) {
    Write-Log "[DRY-RUN] cmd /d /s /c `"`"$agyBin`" $agyArgs < NUL > turn.jsonl 2> turn.err`""
    $stage1Reason = "DryRun"
    break
  }

  $turnJson = Join-Path $logsDir "stage1_turn_$geminiTurns.jsonl"
  $turnErr  = Join-Path $logsDir "stage1_turn_$geminiTurns.err"
  $exitCode = Invoke-CmdRedirect -ExePath $agyBin -CliArgs $agyArgs -InPath "" -OutPath $turnJson -ErrPath $turnErr
  $tel = Parse-TurnTelemetry -JsonLogPath $turnJson -ErrLogPath $turnErr -ExitCode $exitCode -Provider "agy"
  $geminiScore += $tel.Score
  Write-Log "[Stage 1 | Turn $geminiTurns] exit=$exitCode turnScore=$($tel.Score) cumulativeScore=$geminiScore"

  if ($exitCode -ne 0 -or $tel.QuotaHit) {
    $stage1Reason = "Gemini stopped due to CLI/quota stop (exit=$exitCode, quota=$($tel.QuotaHit))"
    break
  }

  $afterFp = Get-RepoProgressFingerprint
  if ($afterFp -eq $beforeFp) {
    $stallCount++
    if ($stallCount -ge $MaxStallTurns) {
      $stage1Reason = "Zero-progress stall across $stallCount consecutive Stage 1 turns"
      break
    }
  } else {
    $stallCount = 0
  }
}

Write-Log "=== STAGE 1 ENDED: $stage1Reason ==="
if ((Is-ProjectComplete) -or $stage1Reason -eq "DryRun") {
  if (Is-ProjectComplete) { Write-Log "=== PROJECT_COMPLETE DURING STAGE 1. STOPPING CLEANLY. ===" }
  exit 0
}

# =====================================================================
# STAGE 2: GPT-6.2-SOL FALLBACK -> UP TO ~70% CAP, THEN CLEAN STOP
# =====================================================================
$gptTurns = 0
$gptScore = [long]0
$stallCount = 0
$stage2Reason = "completed"

while (-not (Is-ProjectComplete)) {
  if ($gptTurns -ge $MaxGptTurns) {
    $stage2Reason = "Reached MaxGptTurns ($MaxGptTurns) -- preserving ~20% GPT buffer"
    break
  }
  if ($MaxGptWeightedTokens -gt 0 -and $gptScore -ge $MaxGptWeightedTokens) {
    $stage2Reason = "Reached MaxGptWeightedTokens ($gptScore / $MaxGptWeightedTokens) -- preserving ~20% GPT buffer"
    break
  }

  $beforeFp = Get-RepoProgressFingerprint
  $targetPhase = Pack-TurnInput -StageRole "Stage 2 Fallback Worker ($GptModel)"
  $gptTurns++
  Write-Log "[Stage 2 | Turn $gptTurns/$MaxGptTurns | Target: $targetPhase] Taking over..."

  $turnJson = Join-Path $logsDir "stage2_turn_$gptTurns.jsonl"
  $turnLast = Join-Path $logsDir "stage2_turn_$gptTurns.last.md"
  $turnErr  = Join-Path $logsDir "stage2_turn_$gptTurns.err"
  $skipGitFlag = if (-not $isRealGit) { " --skip-git-repo-check" } else { "" }
  $codexArgs = "exec -s workspace-write -c `"approval_policy='never'`" --ephemeral --json -c `"mcp_servers={}`" -c `"plugins={}`" -c `"notify=[]`" --disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation$skipGitFlag -m `"$GptModel`" -c `"model_reasoning_effort='$Effort'`" -o `"$turnLast`" -"
  if ($DryRun) {
    Write-Log "[DRY-RUN] cmd /d /s /c `"`"$codexBin`" $codexArgs < TURN_INPUT.md > turn.jsonl 2> turn.err`""
    $stage2Reason = "DryRun"
    break
  }

  $exitCode = Invoke-CmdRedirect -ExePath $codexBin -CliArgs $codexArgs -InPath $turnInput -OutPath $turnJson -ErrPath $turnErr
  $tel = Parse-TurnTelemetry -JsonLogPath $turnJson -ErrLogPath $turnErr -ExitCode $exitCode -Provider "codex"
  $gptScore += $tel.Score
  Write-Log "[Stage 2 | Turn $gptTurns] exit=$exitCode turnScore=$($tel.Score) cumulativeScore=$gptScore"

  if ($exitCode -ne 0 -or $tel.QuotaHit) {
    $stage2Reason = "GPT stopped due to CLI/quota stop (exit=$exitCode, quota=$($tel.QuotaHit))"
    break
  }

  $afterFp = Get-RepoProgressFingerprint
  if ($afterFp -eq $beforeFp) {
    $stallCount++
    if ($stallCount -ge $MaxStallTurns) {
      $stage2Reason = "Zero-progress stall across $stallCount consecutive Stage 2 turns"
      break
    }
  } else {
    $stallCount = 0
  }
}

Write-Log "=== STAGE 2 ENDED: $stage2Reason ==="
if (Is-ProjectComplete) {
  Write-Log "=== PROJECT_COMPLETE DURING STAGE 2 (GPT). STOPPING CLEANLY. ==="
} else {
  Write-Log "=== STOPPED SAFELY WITH BUFFER PRESERVED. CHECK .ai-workflow/STATE.md TO RESUME. ==="
}

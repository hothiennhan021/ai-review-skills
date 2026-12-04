<#
.SYNOPSIS
  Overnight two-stage runner v2 for `gemini-claude-codex`.
  Includes Pre-Flight CLI health checks, closed stdin (`$null |`), `--disable-slash-commands`,
  lean Codex (`--ephemeral -c mcp_servers={}`), multi-CLI cached/reasoning token accounting,
  and a 2-turn Zero-Progress stall circuit-breaker.

.EXAMPLE
  .\overnight-runner.ps1 -ProjectDir "D:\MyProject" -MaxGeminiTurns 10 -MaxGptTurns 8
  .\overnight-runner.ps1 -ProjectDir "D:\MyProject" -DryRun
#>
param(
  [Parameter(Mandatory = $true)]
  [string]$ProjectDir,

  [string]$GeminiModel = "gemini-4-neon",
  [string]$GptModel = "gpt-6.2-sol",
  [string]$Effort = "medium",

  [int]$MaxGeminiTurns = 10,
  [int]$MaxGptTurns = 8,
  [long]$MaxGeminiWeightedTokens = 0,
  [long]$MaxGptWeightedTokens = 0,
  [int]$MaxStallTurns = 2,

  [switch]$DryRun
)

$ErrorActionPreference = "Stop"
Set-Location $ProjectDir

$workflowDir = Join-Path $ProjectDir ".ai-workflow"
$logsDir     = Join-Path $workflowDir "logs"
$stateFile   = Join-Path $workflowDir "STATE.md"
$logFile     = Join-Path $workflowDir "OVERNIGHT_LOG.md"
New-Item -ItemType Directory -Force -Path $workflowDir | Out-Null
New-Item -ItemType Directory -Force -Path $logsDir | Out-Null

# Ensure .ai-workflow/ is excluded locally in git repos so uncommitted diffs stay clean
if (Test-Path (Join-Path $ProjectDir ".git")) {
  $excludeFile = Join-Path $ProjectDir ".git\info\exclude"
  if (Test-Path $excludeFile) {
    $rawExclude = Get-Content -Path $excludeFile -Raw -ErrorAction SilentlyContinue
    if ($rawExclude -notmatch "(?m)^\.ai-workflow/?$") {
      Add-Content -Path $excludeFile -Value "`n.ai-workflow/"
    }
  }
}

function Write-Log([string]$msg) {
  $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
  $line = "[$ts] $msg"
  Write-Host $line
  Add-Content -Path $logFile -Value $line -Encoding UTF8
}

function Is-ProjectComplete {
  if (-not (Test-Path $stateFile)) { return $false }
  return [bool](Select-String -Path $stateFile -Pattern "PROJECT_COMPLETE" -Quiet)
}

function Is-QuotaError([string]$text) {
  return $text -match "(?i)(quota|rate.?limit|429|limit reached|exhausted|insufficient_quota|usage limit|credit balance)"
}

function Get-RepoProgressFingerprint {
  $stateHash = if (Test-Path $stateFile) { (Get-FileHash -Path $stateFile -Algorithm SHA256).Hash } else { "NO_STATE" }
  $gitStat = ""
  if (Test-Path (Join-Path $ProjectDir ".git")) {
    $gitStat = ($null | git status --porcelain 2>$null | Out-String).Trim()
    $headSha = ($null | git rev-parse --verify HEAD 2>$null | Out-String).Trim()
    $gitStat = "$headSha|$gitStat"
  }
  return "$stateHash::$gitStat"
}

function Get-WeightedTokens([string]$jsonText) {
  $inUncached = [long]0
  $inCached   = [long]0
  $outTok     = [long]0
  $reasonTok  = [long]0

  foreach ($m in [regex]::Matches($jsonText, '"input_tokens"\s*:\s*(\d+)')) { $inUncached += [long]$m.Groups[1].Value }
  foreach ($m in [regex]::Matches($jsonText, '"(?:cached_input_tokens|cache_read_input_tokens|cache_read_tokens)"\s*:\s*(\d+)')) { $inCached += [long]$m.Groups[1].Value }
  foreach ($m in [regex]::Matches($jsonText, '"output_tokens"\s*:\s*(\d+)')) { $outTok += [long]$m.Groups[1].Value }
  foreach ($m in [regex]::Matches($jsonText, '"reasoning_tokens"\s*:\s*(\d+)')) { $reasonTok += [long]$m.Groups[1].Value }

  return [long]([math]::Round($inUncached + (0.1 * $inCached) + (4.0 * ($outTok + $reasonTok))))
}

# =====================================================================
# PRE-FLIGHT CLI INVENTORY
# =====================================================================
$agyBin = (Get-Command agy -ErrorAction SilentlyContinue).Source
if (-not $agyBin) { $agyBin = "$env:LOCALAPPDATA\agy\bin\agy.exe" }
$codexBin  = (Get-Command codex -ErrorAction SilentlyContinue).Source
$claudeBin = (Get-Command claude -ErrorAction SilentlyContinue).Source

Write-Log "=== OVERNIGHT RUNNER V2 STARTED (Project: $ProjectDir) ==="
if (-not $DryRun) {
  if (-not (Test-Path $agyBin)) { throw "Pre-flight failed: Antigravity CLI (agy) not found at '$agyBin'." }
  if (-not $codexBin)           { throw "Pre-flight failed: Codex CLI (codex) not found on PATH." }
  if (-not $claudeBin)          { throw "Pre-flight failed: Claude CLI (claude) not found on PATH." }
  Write-Log "Pre-flight OK: agy, codex, and claude binaries verified."
}
Write-Log "Config: Gemini=$GeminiModel ($Effort, maxTurns=$MaxGeminiTurns, maxScore=$MaxGeminiWeightedTokens) | GPT=$GptModel ($Effort, maxTurns=$MaxGptTurns, maxScore=$MaxGptWeightedTokens)"

# =====================================================================
# STAGE 1: GEMINI 4 NEON -> UP TO ~70% CAP (PRESERVE ~20% BUFFER)
# =====================================================================
$geminiTurns = 0
$geminiScore = [long]0
$stallCount  = 0
$stage1Reason = "completed"

while (-not (Is-ProjectComplete)) {
  if ($geminiTurns -ge $MaxGeminiTurns) {
    $stage1Reason = "Reached MaxGeminiTurns ($MaxGeminiTurns) — preserving ~20% Gemini buffer"
    break
  }
  if ($MaxGeminiWeightedTokens -gt 0 -and $geminiScore -ge $MaxGeminiWeightedTokens) {
    $stage1Reason = "Reached MaxGeminiWeightedTokens ($geminiScore / $MaxGeminiWeightedTokens) — preserving ~20% Gemini buffer"
    break
  }

  $beforeFp = Get-RepoProgressFingerprint
  $geminiTurns++
  Write-Log "[Stage 1 | Gemini Turn $geminiTurns/$MaxGeminiTurns] Executing next milestone..."

  $geminiPrompt = "Follow the gemini-claude-codex skill v2 strictly with all token-saving flags. Read .ai-workflow/STATE.md, .ai-workflow/DESIGN_SPEC.md, and .ai-workflow/ISSUES_LEDGER.md (if present), execute the NEXT incomplete milestone/wave (including lean Codex review + 0-tool Claude FIX_PLAN + compressed local verification), and update .ai-workflow/STATE.md. Write PROJECT_COMPLETE in .ai-workflow/STATE.md only after Claude signs off all requirements."

  if ($DryRun) {
    Write-Log "[DRY-RUN] Would call: `$null | & `"$agyBin`" -p --mode auto --disable-slash-commands --model $GeminiModel --effort $Effort --output-format json ..."
    $stage1Reason = "DryRun"
    break
  }

  $out = $null | & $agyBin -p --mode auto --disable-slash-commands --model $GeminiModel --effort $Effort --output-format json $geminiPrompt 2>&1 | Out-String
  $exitCode = $LASTEXITCODE
  $turnLog = Join-Path $logsDir "stage1_turn_$geminiTurns.log"
  Set-Content -Path $turnLog -Value $out -Encoding UTF8
  $geminiScore += (Get-WeightedTokens $out)
  Write-Log "[Stage 1 | Gemini Turn $geminiTurns] exit=$exitCode, cumulativeScore=$geminiScore"

  if ($exitCode -ne 0 -or (Is-QuotaError $out)) {
    $stage1Reason = "Gemini stopped due to quota/CLI error (exit=$exitCode)"
    break
  }

  $afterFp = Get-RepoProgressFingerprint
  if ($afterFp -eq $beforeFp) {
    $stallCount++
    if ($stallCount -ge $MaxStallTurns) {
      $stage1Reason = "Zero-progress stall detected across $stallCount consecutive Stage 1 turns"
      break
    }
  } else {
    $stallCount = 0
  }
}

Write-Log "=== STAGE 1 ENDED: $stage1Reason ==="

if (Is-ProjectComplete -or $DryRun) {
  if (Is-ProjectComplete) { Write-Log "=== PROJECT_COMPLETE DURING STAGE 1 (GEMINI). STOPPING CLEANLY. ===" }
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
    $stage2Reason = "Reached MaxGptTurns ($MaxGptTurns) — preserving ~20% GPT buffer"
    break
  }
  if ($MaxGptWeightedTokens -gt 0 -and $gptScore -ge $MaxGptWeightedTokens) {
    $stage2Reason = "Reached MaxGptWeightedTokens ($gptScore / $MaxGptWeightedTokens) — preserving ~20% GPT buffer"
    break
  }

  $beforeFp = Get-RepoProgressFingerprint
  $gptTurns++
  Write-Log "[Stage 2 | GPT Turn $gptTurns/$MaxGptTurns] Taking over next milestone under Claude architecture..."

  $gptPrompt = @"
Stage 2 Fallback Worker ($GptModel). Read .ai-workflow/STATE.md, .ai-workflow/DESIGN_SPEC.md, and .ai-workflow/ISSUES_LEDGER.md (if present).
Implement ONLY the next incomplete milestone strictly per Claude's spec (zero unauthorized architectural changes).
Run local verification and write compressed results (< 60 lines) to .ai-workflow/VERIFY_LOG.md.
Then pipe Static-Prefix context + diff + VERIFY_LOG.md via stdin to read-only 0-tool Claude ('claude -p --tools "" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium'), apply Claude's exact FIX_PLAN, re-verify locally, and update .ai-workflow/STATE.md.
Write PROJECT_COMPLETE in .ai-workflow/STATE.md only when Claude signs off all requirements.
"@

  $out = $gptPrompt | & $codexBin exec -s workspace-write --ephemeral --json -c 'mcp_servers={}' -c "model=`"$GptModel`"" -c "model_reasoning_effort=`"$Effort`"" - 2>&1 | Out-String
  $exitCode = $LASTEXITCODE
  $turnLog = Join-Path $logsDir "stage2_turn_$gptTurns.log"
  Set-Content -Path $turnLog -Value $out -Encoding UTF8
  $gptScore += (Get-WeightedTokens $out)
  Write-Log "[Stage 2 | GPT Turn $gptTurns] exit=$exitCode, cumulativeScore=$gptScore"

  if ($exitCode -ne 0 -or (Is-QuotaError $out)) {
    $stage2Reason = "GPT stopped due to quota/CLI error (exit=$exitCode)"
    break
  }

  $afterFp = Get-RepoProgressFingerprint
  if ($afterFp -eq $beforeFp) {
    $stallCount++
    if ($stallCount -ge $MaxStallTurns) {
      $stage2Reason = "Zero-progress stall detected across $stallCount consecutive Stage 2 turns"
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

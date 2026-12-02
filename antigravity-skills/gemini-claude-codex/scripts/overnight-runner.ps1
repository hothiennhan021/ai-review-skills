<#
.SYNOPSIS
  Overnight two-stage runner for the `gemini-claude-codex` skill.
  Stage 1: Gemini 4 Neon (medium) via `agy -p` up to configured ~70% budget cap (preserving ~20% buffer).
  Stage 2: GPT `gpt-6.2-sol` (medium) via `codex exec` up to configured ~70% budget cap (preserving ~20% buffer), then STOP cleanly.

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

  # Conservative ~70% caps (calibrate once against your plan to keep ~20% buffer)
  [int]$MaxGeminiTurns = 10,
  [int]$MaxGptTurns = 8,
  [long]$MaxGeminiWeightedTokens = 0, # 0 = disabled (use MaxGeminiTurns only)
  [long]$MaxGptWeightedTokens = 0,    # 0 = disabled (use MaxGptTurns only)

  [switch]$DryRun
)

$ErrorActionPreference = "Stop"
Set-Location $ProjectDir

$workflowDir = Join-Path $ProjectDir ".ai-workflow"
$stateFile   = Join-Path $workflowDir "STATE.md"
$logFile     = Join-Path $workflowDir "OVERNIGHT_LOG.md"
New-Item -ItemType Directory -Force -Path $workflowDir | Out-Null

function Write-Log($msg) {
  $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
  $line = "[$ts] $msg"
  Write-Host $line
  Add-Content -Path $logFile -Value $line
}

function Is-ProjectComplete {
  if (-not (Test-Path $stateFile)) { return $false }
  return [bool](Select-String -Path $stateFile -Pattern "PROJECT_COMPLETE" -Quiet)
}

function Is-QuotaError($text) {
  return $text -match "(?i)(quota|rate.?limit|429|limit reached|exhausted|insufficient_quota|usage limit)"
}

function Get-WeightedTokens($jsonText) {
  # Best-effort extraction of input/cached/output/thinking tokens from JSON output
  $inUncached = 0; $inCached = 0; $outTok = 0
  if ($jsonText -match '"input_tokens"\s*:\s*(\d+)')  { $inUncached = [long]$Matches[1] }
  if ($jsonText -match '"cached_input_tokens"\s*:\s*(\d+)') { $inCached = [long]$Matches[1] }
  elseif ($jsonText -match '"cache_read_input_tokens"\s*:\s*(\d+)') { $inCached = [long]$Matches[1] }
  if ($jsonText -match '"output_tokens"\s*:\s*(\d+)') { $outTok = [long]$Matches[1] }
  return [long]([math]::Round($inUncached + (0.1 * $inCached) + (4.0 * $outTok)))
}

$agyBin = (Get-Command agy -ErrorAction SilentlyContinue).Source
if (-not $agyBin) { $agyBin = "$env:LOCALAPPDATA\agy\bin\agy.exe" }
$codexBin = (Get-Command codex -ErrorAction SilentlyContinue).Source

Write-Log "=== OVERNIGHT RUNNER STARTED (Project: $ProjectDir) ==="
Write-Log "Config: Gemini=$GeminiModel ($Effort, maxTurns=$MaxGeminiTurns, maxScore=$MaxGeminiWeightedTokens) | GPT=$GptModel ($Effort, maxTurns=$MaxGptTurns, maxScore=$MaxGptWeightedTokens)"

# =====================================================================
# STAGE 1: GEMINI 4 NEON (MEDIUM) -> UP TO ~70% CAP (KEEP ~20% BUFFER)
# =====================================================================
$geminiTurns = 0
$geminiScore = [long]0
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

  $geminiTurns++
  Write-Log "[Stage 1 | Gemini Turn $geminiTurns/$MaxGeminiTurns] Running next milestone step..."

  $geminiPrompt = "Follow the gemini-claude-codex skill strictly. Read .ai-workflow/STATE.md and .ai-workflow/DESIGN_SPEC.md, execute the NEXT single incomplete milestone (including 2-round codex review + Claude FIX_PLAN + local verification), and update .ai-workflow/STATE.md. If all requirements are verified complete by Claude, write PROJECT_COMPLETE in .ai-workflow/STATE.md."

  if ($DryRun) {
    Write-Log "[DRY-RUN] Would call: $agyBin -p --mode auto --model $GeminiModel --effort $Effort --output-format json ..."
    $stage1Reason = "DryRun"
    break
  }

  $out = & $agyBin -p --mode auto --model $GeminiModel --effort $Effort --output-format json $geminiPrompt 2>&1 | Out-String
  $exitCode = $LASTEXITCODE
  $geminiScore += (Get-WeightedTokens $out)
  Write-Log "[Stage 1 | Gemini Turn $geminiTurns] exit=$exitCode, cumulativeScore=$geminiScore"

  if ($exitCode -ne 0 -or (Is-QuotaError $out)) {
    $stage1Reason = "Gemini stopped due to quota/CLI error (exit=$exitCode)"
    break
  }
}

Write-Log "=== STAGE 1 ENDED: $stage1Reason ==="

if (Is-ProjectComplete) {
  Write-Log "=== PROJECT_COMPLETE DURING STAGE 1 (GEMINI). STOPPING CLEANLY. ==="
  exit 0
}

# =====================================================================
# STAGE 2: GPT-6.2-SOL (MEDIUM) FALLBACK -> UP TO ~70% CAP, THEN STOP
# =====================================================================
$gptTurns = 0
$gptScore = [long]0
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

  $gptTurns++
  Write-Log "[Stage 2 | GPT Turn $gptTurns/$MaxGptTurns] Taking over next milestone under Claude architecture..."

  $gptPrompt = "Stage 2 Fallback Worker (gpt-6.2-sol). Read .ai-workflow/STATE.md and .ai-workflow/DESIGN_SPEC.md. Implement ONLY the next incomplete milestone strictly per Claude's spec (no unauthorized architectural changes). Run local verification and write concise results to .ai-workflow/VERIFY_LOG.md. Then run read-only Claude review via 'claude -p --permission-mode plan --no-session-persistence --disallowedTools Edit,Write,NotebookEdit' on the diff + .ai-workflow/VERIFY_LOG.md, apply Claude's exact FIX_PLAN, re-verify locally, and update .ai-workflow/STATE.md. Write PROJECT_COMPLETE in .ai-workflow/STATE.md only when Claude signs off all requirements."

  if ($DryRun) {
    Write-Log "[DRY-RUN] Would call: $codexBin exec -s workspace-write -c 'model=`"$GptModel`"' -c 'model_reasoning_effort=`"$Effort`"' ..."
    $stage2Reason = "DryRun"
    break
  }

  $out = & $codexBin exec -s workspace-write -c "model=`"$GptModel`"" -c "model_reasoning_effort=`"$Effort`"" $gptPrompt 2>&1 | Out-String
  $exitCode = $LASTEXITCODE
  $gptScore += (Get-WeightedTokens $out)
  Write-Log "[Stage 2 | GPT Turn $gptTurns] exit=$exitCode, cumulativeScore=$gptScore"

  if ($exitCode -ne 0 -or (Is-QuotaError $out)) {
    $stage2Reason = "GPT stopped due to quota/CLI error (exit=$exitCode)"
    break
  }
}

Write-Log "=== STAGE 2 ENDED: $stage2Reason ==="
if (Is-ProjectComplete) {
  Write-Log "=== PROJECT_COMPLETE DURING STAGE 2 (GPT). STOPPING CLEANLY. ==="
} else {
  Write-Log "=== STOPPED SAFELY WITH BUFFER PRESERVED. CHECK .ai-workflow/STATE.md TO RESUME. ==="
}

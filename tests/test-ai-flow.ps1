$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$repoSelfRoot = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path -LiteralPath (Join-Path $repoSelfRoot "scripts\ai-flow.ps1"))) {
  $repoSelfRoot = "d:\ai-review-skills"
}
$aiFlow = Join-Path $repoSelfRoot "scripts\ai-flow.ps1"
$runner = Join-Path $repoSelfRoot "antigravity-skills\gemini-claude-codex\scripts\overnight-runner.ps1"
$u8 = [System.Text.UTF8Encoding]::new($false)

function Assert-True([bool]$Cond, [string]$Msg) {
  if (-not $Cond) { throw "ASSERTION FAILED: $Msg" }
}

Write-Host "1. AST Parse & Pure-ASCII UTF-8 No-BOM Check..."
$aiFlowLib = Join-Path $repoSelfRoot "scripts\ai-flow-lib.ps1"
foreach ($scriptPath in @($aiFlow, $aiFlowLib, $runner, $MyInvocation.MyCommand.Path)) {
  $bytes = [System.IO.File]::ReadAllBytes($scriptPath)
  Assert-True (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)) "UTF-8 BOM found in $scriptPath!"
  foreach ($b in $bytes) {
    Assert-True ($b -le 127) "Non-ASCII byte ($b) found in $scriptPath (breaks PS 5.1 Windows-1252 No-BOM lexing)!"
  }
  $tokens = $null
  $errors = $null
  [void][System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$errors)
  Assert-True ($errors.Count -eq 0) "Syntax errors in ${scriptPath}: $($errors | Out-String)"
}
Write-Host "   PASS: Pure-ASCII UTF-8 No-BOM + zero AST parse errors in ai-flow.ps1 and overnight-runner.ps1"

$rootTmp = Join-Path $env:TEMP "ai-flow-verify-$PID\bin"
$origLocalAppData = $env:LOCALAPPDATA
$env:LOCALAPPDATA = Join-Path (Split-Path -Parent $rootTmp) "localappdata"
[void][System.IO.Directory]::CreateDirectory($env:LOCALAPPDATA)
try {
  # 2. Non-Git Folder under 'bin' Ancestor with Spaces + [id] Wildcard Brackets
  Write-Host "2. Non-Git Shadow Snapshot under 'bin' Ancestor + [id] Path Check..."
  $nonGit = Join-Path $rootTmp "non git [id] app"
  New-Item -ItemType Directory -Force -Path (Join-Path $nonGit "src") | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $nonGit "src\app.ts"), "export function greet(name: string) { return 'Xin ch$([char]0x00E0)o ' + name; }`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $nonGit ".env.dev.sample"), "SAMPLE_VAR=demo`n", $u8)

  $initOut = & $aiFlow -Action init -ProjectDir $nonGit
  Assert-True ($initOut -match "INIT_OK realGit=False") "Expected shadow git init: $initOut"
  $mapOut = & $aiFlow -Action map -ProjectDir $nonGit -Targets @("src/app.ts", ".env.dev.sample")
  Assert-True ($mapOut -match "MAP_OK files=2 truncated=False") "Map under 'bin' ancestor failed: $mapOut"
  [System.IO.File]::WriteAllText((Join-Path $nonGit "src\long.ts"), ((1..280 | ForEach-Object { "// line $_" }) -join "`n"), $u8)
  $mapTrunc = & $aiFlow -Action map -ProjectDir $nonGit -Targets @("src/long.ts")
  Assert-True ($mapTrunc -match "truncated=True") "Expected truncated=True on 280-line target: $mapTrunc"
  $mapRange = & $aiFlow -Action map -ProjectDir $nonGit -Targets @("src/long.ts:260-280")
  Assert-True ($mapRange -match "MAP_OK" -and ([System.IO.File]::ReadAllText((Join-Path $nonGit ".ai-workflow\TARGET_SLICE.md"), $u8) -match "260: // line 260")) "Range slice src/long.ts:260-280 failed!"
  # Verify directory-grouped REPO_MAP.md
  $repoMapTxt = [System.IO.File]::ReadAllText((Join-Path $nonGit ".ai-workflow\REPO_MAP.md"), $u8)
  Assert-True ($repoMapTxt -match "- src/ app\.ts, long\.ts") "Directory-grouped REPO_MAP.md format unexpected: $repoMapTxt"

  # Check UTF-8 No-BOM
  $mapBytes = [System.IO.File]::ReadAllBytes((Join-Path $nonGit ".ai-workflow\TARGET_SLICE.md"))
  Assert-True (-not ($mapBytes.Length -ge 3 -and $mapBytes[0] -eq 0xEF -and $mapBytes[1] -eq 0xBB -and $mapBytes[2] -eq 0xBF)) "BOM detected!"
  [void](& $aiFlow -Action map -ProjectDir $nonGit)
  Assert-True (-not (Test-Path -LiteralPath (Join-Path $nonGit ".ai-workflow\TARGET_SLICE.md"))) "Stale TARGET_SLICE.md was not removed when -Targets was omitted!"
  $sliceR1 = & $aiFlow -Action slice-diff -ProjectDir $nonGit -Round 1
  Assert-True ($sliceR1 -match "SLICE_OK") "Non-git slice failed: $sliceR1"
  Write-Host "   PASS: Non-git shadow repo + [id] bracket path + UTF-8 No-BOM"

  # 3. Unborn-HEAD Git Repo
  Write-Host "3. Unborn-HEAD Git Repo Check..."
  $unborn = Join-Path $rootTmp "unborn-repo"
  New-Item -ItemType Directory -Force -Path $unborn | Out-Null
  git -C $unborn init -q
  [System.IO.File]::WriteAllText((Join-Path $unborn "hello.py"), "def run():`n    return 42`n", $u8)
  $ubSlice = & $aiFlow -Action slice-diff -ProjectDir $unborn -Round 1
  $ubDiff = [System.IO.File]::ReadAllText((Join-Path $unborn ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($ubDiff -match "\+def run\(\):") "Unborn diff missing hello.py"
  Write-Host "   PASS: Unborn-HEAD snapshot & diff"

  # 4. Multi-Commit Repo: Secret Safety, Real Index Immutability, Inter-Round 1-Hop Delta, Ancestor --commit Isolation, Pack, Ledger, Verify, Waves
  Write-Host "4. Multi-Commit Repo Full Contract Check..."
  $repo = Join-Path $rootTmp "main [bracket] repo"
  New-Item -ItemType Directory -Force -Path (Join-Path $repo "src") | Out-Null
  git -C $repo init -q
  git -C $repo config user.name "Test"
  git -C $repo config user.email "test@local"

  # Commit 1 (root)
  [System.IO.File]::WriteAllText((Join-Path $repo "src\core.cs"), "public class Core {`n  public static int CalcTotal(int x) { return x + 1; }`n}`n", $u8)
  git -C $repo add -A
  git -C $repo commit -q -m "c1 root"

  # Commit 2 (HEAD~1 target for ancestor commit isolation)
  [System.IO.File]::WriteAllText((Join-Path $repo "src\core.cs"), "public class Core {`n  public static int CalcTotal(int x) { return x + 10; }`n}`n", $u8)
  git -C $repo add -A
  git -C $repo commit -q -m "c2 target"

  # Commit 3 (HEAD $([char]0x2014) contains LATER_COMMIT_MARKER_771 that MUST NOT leak when auditing HEAD~1)
  [System.IO.File]::WriteAllText((Join-Path $repo "src\unrelated_later.cs"), "// LATER_COMMIT_MARKER_771`npublic class Later {}`n", $u8)
  git -C $repo add -A
  git -C $repo commit -q -m "c3 later"

  # Test ancestor --commit HEAD~1 isolation across Round 1, Fix, Round 2, and -FullCumulative
  [void](& $aiFlow -Action slice-diff -ProjectDir $repo -Commit "HEAD~1" -Round 1)
  $cR1 = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($cR1 -match "\+  public static int CalcTotal\(int x\) \{ return x \+ 10; \}") "HEAD~1 R1 missing c2 change"
  Assert-True ($cR1 -notmatch "LATER_COMMIT_MARKER_771") "HEAD~1 R1 leaked HEAD~1..HEAD!"

  # Apply 1-line fix in working tree on top of HEAD
  [System.IO.File]::WriteAllText((Join-Path $repo "src\core.cs"), "public class Core {`n  public static int CalcTotal(int x) { return checked(x + 10); }`n}`n", $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $repo -Commit "HEAD~1" -Round 2)
  $cR2 = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($cR2 -match "checked\(x \+ 10\)") "HEAD~1 R2 missing applied fix"
  Assert-True ($cR2 -notmatch "LATER_COMMIT_MARKER_771") "HEAD~1 R2 leaked HEAD~1..HEAD!"

  [void](& $aiFlow -Action slice-diff -ProjectDir $repo -Commit "HEAD~1" -Round 2 -FullCumulative)
  $cFull = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($cFull -match "## Original Commit" -and $cFull -match "## Applied Fix Delta") "HEAD~1 FullCumulative missing split sections"
  Assert-True ($cFull -notmatch "LATER_COMMIT_MARKER_771") "HEAD~1 FullCumulative leaked HEAD~1..HEAD!"
  Write-Host "   PASS: Ancestor --commit HEAD~1 isolation (zero HEAD~1..HEAD leakage)"

  # Secret safety + .env.example inclusion + real index untouched + >300 line inter-round delta + 1-hop caller
  $idxBefore = (Get-FileHash -LiteralPath (Join-Path $repo ".git\index") -Algorithm SHA256).Hash
  $secretSentinel = "PLACEHOLDER_NOT_IN_GIT_OBJECTS_99182"
  [System.IO.File]::WriteAllText((Join-Path $repo ".env.local"), "DUMMY_KEY=$secretSentinel`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $repo ".env.example"), "DUMMY_KEY=your_key_here`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $repo "package-lock.json"), "{`n  `"resolved`": `"https://registry.npmjs.org/demo/-/demo-1.0.0.tgz`"`n}`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $repo "src\caller.cs"), "public class Caller { public int Use() => Core.ComputeMetric(5); }`n", $u8)

  $bigLines = 1..340 | ForEach-Object { "  // filler line $_" }
  $r1Code = "public class Core {`n  public static int ComputeMetric(int x) { return x * 2; }`n" + ($bigLines -join "`n") + "`n}`n"
  [System.IO.File]::WriteAllText((Join-Path $repo "src\core.cs"), $r1Code, $u8)

  [void](& $aiFlow -Action slice-diff -ProjectDir $repo -Round 1)
  $idxAfter = (Get-FileHash -LiteralPath (Join-Path $repo ".git\index") -Algorithm SHA256).Hash
  Assert-True ($idxBefore -eq $idxAfter) "Real .git/index was mutated!"

  $dR1 = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($dR1 -match "\[EXCLUDED SECRET FILE PRESENT ON DISK: \.env\.local\]") "Missing excluded secret notice"
  Assert-True ($dR1 -match "DUMMY_KEY=your_key_here") ".env.example should be tracked!"
  Assert-True ($dR1 -notmatch $secretSentinel) ".env.local leaked into DIFF_SLICE.md!"
  Assert-True ($dR1 -match "## Lockfile Integrity & Registry Summary") "Lockfile summary missing"

  # Verify secret blob NEVER entered .git/objects at all
  $snapSha = ([System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\snapshots\r1.sha"), $u8)).Trim()
  $lsTree = (git -C $repo ls-tree -r $snapSha) -join "`n"
  Assert-True ($lsTree -notmatch "\.env\.local") ".env.local entered git tree object!"
  Assert-True ($lsTree -match "\.env\.example") ".env.example missing from git tree object!"

  # Round 2 (>300 cumLines) -> Inter-round delta + 1-hop caller extraction
  $r2Code = "public class Core {`n  public static int ComputeMetric(int x) { return checked(x * 3); }`n" + ($bigLines -join "`n") + "`n}`n"
  [System.IO.File]::WriteAllText((Join-Path $repo "src\core.cs"), $r2Code, $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $repo -Round 2)
  $dR2 = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($dR2 -match "## Inter-Round Delta \(R1 -> R2\)") "Expected inter-round delta on >300 line diff"
  Assert-True ($dR2 -match "## 1-Hop Workspace Callers & References" -and $dR2 -match "src/caller\.cs") "Missing 1-hop untracked caller reference!"
  Write-Host "   PASS: Secret-safe snapshot, .git/index immutability, inter-round delta & 1-hop caller"

  # 5. Milestone Spec Packing (Fence-Aware) & Immutable Ledger Append
  Write-Host "5. Fence-Aware Milestone Spec Slicing & Immutable Ledger Check..."
  $specSample = @"
# System Spec
## Global Invariants & Shared Contracts
- Must be thread-safe.

## Milestone M1: Parser
- Parser details.

## Milestone M2: Engine
````````markdown
## Embedded Markdown Heading Inside M2 Code Fence
``````json
{"nested": true}
``````
## Heading After Nested 3-Backtick Block Must Stay Inside M2!
````````
- Engine tail line.

## Milestone M3: Verification Harness
- UI & verification details that MUST NOT leak into M2!

## Acceptance Checklist
- Run dotnet test --no-restore and verify 0 warnings.
"@
  $specPath = Join-Path $repo ".ai-workflow\DESIGN_SPEC.md"
  [System.IO.File]::WriteAllText($specPath, $specSample, $u8)
  [void](& $aiFlow -Action ledger-append -ProjectDir $repo -Round 1 -FindingId "F-01" -Severity "P1" -Location "src/core.cs:2" -Trace "overflow" -Status "OPEN")
  $ledgerBytesR1 = [System.IO.File]::ReadAllBytes((Join-Path $repo ".ai-workflow\ISSUES_LEDGER.md"))
  [void](& $aiFlow -Action ledger-append -ProjectDir $repo -Round 2 -FindingId "F-01" -Severity "P1" -Location "src/core.cs:2" -Trace "overflow" -Status "FIXED(R2)")
  $ledgerBytesR2 = [System.IO.File]::ReadAllBytes((Join-Path $repo ".ai-workflow\ISSUES_LEDGER.md"))
  for ($b = 0; $b -lt $ledgerBytesR1.Length; $b++) {
    Assert-True ($ledgerBytesR1[$b] -eq $ledgerBytesR2[$b]) "Ledger prefix mutated at byte $b!"
  }

  [void](& $aiFlow -Action pack -ProjectDir $repo -Preset "architect" -Header "ROLE_HEADER" -SpecFile $specPath -Milestone "M2" -OutFile ".ai-workflow\PACK_M2.md")
  $packed = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\PACK_M2.md"), $u8)
  Assert-True ($packed -match "You are the Chief Architect" -and $packed -match '`## Global Invariants & Shared Contracts`') "Preset architect missing or backticks stripped!"
  Assert-True ($packed -match "Must be thread-safe" -and $packed -match "Milestone M2: Engine" -and $packed -match "Heading After Nested 3-Backtick Block" -and $packed -match "Engine tail line" -and $packed -match "dotnet test --no-restore") "Fence-aware M2 slice dropped nested 4-backtick content or Acceptance Checklist!"
  Assert-True ($packed -notmatch "Milestone M1: Parser" -and $packed -notmatch "Milestone M3: Verification Harness") "Unrelated milestones M1/M3 leaked into M2 pack!"

  # Test NO_CHANGES 0-token fast-exit on clean repo
  $cleanRepo = Join-Path $rootTmp "clean-no-diff"
  [void][System.IO.Directory]::CreateDirectory($cleanRepo)
  git -C $cleanRepo init -q -b main
  git -C $cleanRepo config user.name "Test"; git -C $cleanRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $cleanRepo "a.txt"), "ok`n", $u8)
  git -C $cleanRepo add -A; git -C $cleanRepo commit -q -m "init"
  $noChgOut = (& $aiFlow -Action audit-codex -ProjectDir $cleanRepo -Round 1) -join "`n"
  Assert-True ($noChgOut -match "^NO_CHANGES") "Expected NO_CHANGES 0-token fast-exit on clean repo, got: $noChgOut"
  Write-Host "   PASS: Fence-aware Milestone spec slicing & byte-exact append-only ledger"

  # 6. Verify Log Compression, Redaction & Quoted Command Check
  Write-Host "6. Verify Log Compression, Secret Redaction & Quoted Command Check..."
  $vPass = & $aiFlow -Action verify -ProjectDir $repo -CommandLine 'echo "Build step 1" & echo warning W101: minor & echo API_KEY=SUPER_SECRET_VAL_99 & echo "ALL_TESTS_OK"'
  Assert-True (($vPass -join "`n") -match "VERIFY_PASS" -and ($vPass -join "`n") -match "WARN:.*W101") "Verify pass output unexpected: $($vPass -join ' | ')"
  $combLog = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\logs\verify-combined.log"), $u8)
  Assert-True ($combLog -notmatch "SUPER_SECRET_VAL_99" -and $combLog -match "\[REDACTED\]") "verify-combined.log did not redact API_KEY!"
  Assert-True (@(Get-ChildItem -LiteralPath (Join-Path $repo ".ai-workflow\logs") -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^verify-(?:raw|err|run)-' }).Count -eq 0) "Codex R13-F12: Unredacted verify-(raw|err|run)-* temp files remained after successful verify!"

  $vFailOut = powershell -NoProfile -File $aiFlow -Action verify -ProjectDir $repo -CommandLine 'echo "start" & echo ERROR E500: boom & exit /b 7'
  $vFailCode = $LASTEXITCODE
  Assert-True ($vFailCode -eq 7 -and ($vFailOut -join "`n") -match "VERIFY_FAIL exit=7") "Verify fail exit/output unexpected: code=$vFailCode"
  Assert-True (@(Get-ChildItem -LiteralPath (Join-Path $repo ".ai-workflow\logs") -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^verify-(?:raw|err|run)-' }).Count -eq 0) "Codex R13-F12: Unredacted verify-(raw|err|run)-* temp files remained after failed verify!"
  Write-Host "   PASS: Verify pass/fail compression, secret redaction & quoted command handling"

  # 7. Dirty-Safe Detached Worktree Waves + Disjoint Ownership Enforcement (./src/ + Preserved Worktree on Failure)
  Write-Host "7. Detached Worktree Wave Init/Merge + Ownership Guard..."
  $wtA = (& $aiFlow -Action wave-init -ProjectDir $repo -WaveTask "taskA" | Select-Object -Last 1).Trim()
  Assert-True (Test-Path -LiteralPath (Join-Path $wtA "src\caller.cs")) "Dirty untracked caller.cs missing in wave worktree!"
  [void][System.IO.Directory]::CreateDirectory((Join-Path $wtA "src\sub"))
  [System.IO.File]::WriteAllText((Join-Path $wtA "src\sub\modA.cs"), "public class ModA {}`n", $u8)
  $mergeOk = & $aiFlow -Action wave-merge -ProjectDir $repo -WaveTask "taskA" -OwnedFiles @("./src/sub/")
  Assert-True (($mergeOk -join "`n") -match "WAVE_MERGED" -and (Test-Path -LiteralPath (Join-Path $repo "src\sub\modA.cs"))) "Wave merge with ./src/sub/ failed"

  # Test ownership violation rejection AND verify worktree is preserved (not destroyed!)
  $wtBad = (& $aiFlow -Action wave-init -ProjectDir $repo -WaveTask "taskBad" | Select-Object -Last 1).Trim()
  [System.IO.File]::WriteAllText((Join-Path $wtBad "src\forbidden.cs"), "class Bad {}`n", $u8)
  $threw = $false
  try {
    [void](& $aiFlow -Action wave-merge -ProjectDir $repo -WaveTask "taskBad" -OwnedFiles @("src/sub"))
  } catch {
    $threw = $true
  }
  Assert-True $threw "Expected wave-merge to reject out-of-scope file!"
  Assert-True (-not (Test-Path -LiteralPath (Join-Path $repo "src\forbidden.cs"))) "Forbidden file was copied despite ownership violation!"
  Assert-True (Test-Path -LiteralPath (Join-Path $wtBad "src\forbidden.cs")) "Worktree was destroyed on ownership failure instead of preserved!"
  git -C $repo worktree remove --force $wtBad 2>$null
  Write-Host "   PASS: Detached worktree waves, ./dir/ normalization & preserved worktree on ownership error"

  # 7b. Feature-Branch 'ahead' Scope Persistence Across Dirty Round 2
  Write-Host "7b. Feature-Branch 'ahead' Scope Persistence Check..."
  $featRepo = Join-Path $rootTmp "feat-branch-repo"
  [void][System.IO.Directory]::CreateDirectory($featRepo)
  git -C $featRepo init -q -b main
  git -C $featRepo config user.name "Test"
  git -C $featRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $featRepo "base.txt"), "base`n", $u8)
  git -C $featRepo add -A; git -C $featRepo commit -q -m "base"
  git -C $featRepo checkout -q -b feat/demo
  [System.IO.File]::WriteAllText((Join-Path $featRepo "feat.txt"), "FEAT_COMMIT_MARKER_888`n", $u8)
  git -C $featRepo add -A; git -C $featRepo commit -q -m "feat commit"

  $aR1 = (& $aiFlow -Action slice-diff -ProjectDir $featRepo -Round 1) -join "`n"
  Assert-True ($aR1 -match "scope=ahead") "Expected scope=ahead on clean feature branch: $aR1"
  # Dirty working tree in Round 2 fix
  [System.IO.File]::WriteAllText((Join-Path $featRepo "fix.txt"), "ROUND2_FIX_999`n", $u8)
  $aFull = (& $aiFlow -Action slice-diff -ProjectDir $featRepo -Round 2 -FullCumulative) -join "`n"
  Assert-True ($aFull -match "scope=ahead") "Round 2 flipped away from scope=ahead after dirty fix: $aFull"
  $aDiff = [System.IO.File]::ReadAllText((Join-Path $featRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($aDiff -match "FEAT_COMMIT_MARKER_888" -and $aDiff -match "ROUND2_FIX_999") "Ahead cumulative diff dropped feature commit or fix!"
  Write-Host "   PASS: Feature-branch 'ahead' scope persisted across dirty Round 2"

  # 8. ask-agy Empty Stdin Guard
  Write-Host "8. ask-agy Empty Stdin Guard Check..."
  $emptyIn = Join-Path $repo ".ai-workflow\EMPTY.md"
  [System.IO.File]::WriteAllText($emptyIn, "   `r`n  ", $u8)
  $agyThrew = $false
  try {
    [void](& $aiFlow -Action ask-agy -ProjectDir $repo -InFile $emptyIn)
  } catch {
    if ($_.Exception.Message -match "empty/whitespace stdin") { $agyThrew = $true }
  }
  Assert-True $agyThrew "ask-agy did not block whitespace-only stdin!"
  Write-Host "   PASS: ask-agy whitespace TUI-hang guard"

  # 9. Overnight Runner v4 Pre-Flight, Cold-Start DryRun & Telemetry Math
  Write-Host "9. Overnight Runner v4 DryRun & Telemetry Math Check..."
  $ovDir = Join-Path $rootTmp "overnight-test"
  New-Item -ItemType Directory -Force -Path $ovDir | Out-Null
  $coldThrew = $false
  try {
    [void](& $runner -ProjectDir $ovDir -DryRun)
  } catch {
    if ($_.Exception.Message -match "DESIGN_SPEC\.md does not exist") { $coldThrew = $true }
  }
  Assert-True $coldThrew "Expected overnight-runner cold-start guard to fail without -Prompt!"

  $dryPreview9 = Join-Path $rootTmp "dry-preview-s9.md"
  $dryOut = (& powershell -NoProfile -File $runner -ProjectDir $ovDir -Prompt "Build a counter module" -PreviewOutFile $dryPreview9 -DryRun) -join "`n"
  Assert-True ($LASTEXITCODE -eq 0) "DryRun exited non-zero!"
  Assert-True ($dryOut -notmatch "Stage 2 \| Turn") "DryRun unexpectedly fell through into Stage 2!"
  Assert-True ((Test-Path -LiteralPath $dryPreview9) -and -not (Test-Path -LiteralPath (Join-Path $ovDir ".ai-workflow"))) "DryRun failed to write isolated preview or mutated .ai-workflow inside ProjectDir!"

  # Extract Is-QuotaText & Parse-TurnTelemetry from overnight-runner.ps1 and test exact usage math + false-positive safety
  $runnerAst = [System.Management.Automation.Language.Parser]::ParseFile($runner, [ref]$null, [ref]$null)
  foreach ($fnName in @("Is-QuotaText", "Parse-TurnTelemetry")) {
    $fnAst = $runnerAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fnName }, $true) | Select-Object -First 1
    Invoke-Expression $fnAst.Extent.Text
  }

  $agyLog = Join-Path $ovDir "agy.jsonl"
  $emptyErr = Join-Path $ovDir "empty.err"
  [System.IO.File]::WriteAllText($emptyErr, "", $u8)
  # Includes 'rate limit' inside assistant message event to verify NO false-positive QuotaHit!
  $agyLines = @(
    '{"event":"message","content":"Implemented rate limit handler for user quota"}',
    '{"event":"result","result":{"status":"SUCCESS","usage":{"input_tokens":1000,"cache_read_tokens":5000,"output_tokens":200,"thinking_tokens":50}}}'
  ) -join "`n"
  [System.IO.File]::WriteAllText($agyLog, $agyLines, $u8)
  $tAgy = Parse-TurnTelemetry -JsonLogPath $agyLog -ErrLogPath $emptyErr -ExitCode 0 -Provider "agy"
  # Expected: 1000 + 0.1*5000 (500) + 4*(200+50) (1000) = 2500, QuotaHit = False
  Assert-True ($tAgy.Score -eq 2500 -and -not $tAgy.QuotaHit) "AGY telemetry mismatch: score=$($tAgy.Score) quota=$($tAgy.QuotaHit)"

  $codexLog = Join-Path $ovDir "codex.jsonl"
  $codexLines = @(
    '{"type":"item.completed","text":"Checking quota config..."}',
    '{"type":"turn.completed","usage":{"input_tokens":6000,"cached_input_tokens":5000,"output_tokens":300}}'
  ) -join "`n"
  [System.IO.File]::WriteAllText($codexLog, $codexLines, $u8)
  $tCodex = Parse-TurnTelemetry -JsonLogPath $codexLog -ErrLogPath $emptyErr -ExitCode 0 -Provider "codex"
  # Expected: (6000-5000)=1000 + 0.1*5000 (500) + 4*300 (1200) = 2700, QuotaHit = False
  Assert-True ($tCodex.Score -eq 2700 -and -not $tCodex.QuotaHit) "Codex telemetry mismatch: score=$($tCodex.Score) quota=$($tCodex.QuotaHit)"

  $claudeLog = Join-Path $ovDir "claude.jsonl"
  [System.IO.File]::WriteAllText($claudeLog, '{"type":"result","usage":{"input_tokens":500,"cache_creation_input_tokens":800,"cache_read_input_tokens":4000,"output_tokens":250}}', $u8)
  $tClaude = Parse-TurnTelemetry -JsonLogPath $claudeLog -ErrLogPath $emptyErr -ExitCode 0 -Provider "claude"
  # Expected: 500 + 1.25*800 (1000) + 0.1*4000 (400) + 4*250 (1000) = 2900
  Assert-True ($tClaude.Score -eq 2900 -and -not $tClaude.QuotaHit) "Claude telemetry mismatch: score=$($tClaude.Score)"

  $errQuota = Join-Path $ovDir "quota.err"
  [System.IO.File]::WriteAllText($errQuota, "HTTP 429 Too Many Requests: insufficient_quota", $u8)
  $tQuota = Parse-TurnTelemetry -JsonLogPath $emptyErr -ErrLogPath $errQuota -ExitCode 1 -Provider "codex"
  Assert-True ($tQuota.QuotaHit -eq $true) "Expected QuotaHit=True on pre-stream exit=1 with 429 stderr!"

  Write-Host "   PASS: Overnight Runner v4 cold-start guard, DryRun & exact AGY/Codex/Claude telemetry math"

  # Test STATE.md negative/pending guards (F-04) + Markdown bold/table formatting (F-12) + cmd --% + diff +SECRET= redaction (F-11/F-13)
  New-Item -ItemType Directory -Force -Path (Join-Path $ovDir ".ai-workflow") | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $ovDir ".ai-workflow\DESIGN_SPEC.md"), "## Milestone M1: Core`n## Milestone M2: UI`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $ovDir ".ai-workflow\STATE.md"), "- [ ] PROJECT_COMPLETE`nStatus: NOT PROJECT_COMPLETE`n- M1: PENDING (target: MILESTONE_APPROVED)`n- M2: NOT DONE`n", $u8)
  $stateDryOut = (& powershell -NoProfile -File $runner -ProjectDir $ovDir -DryRun) -join "`n"
  Assert-True ($stateDryOut -match "Target: M1\]") "Negative/pending STATE.md prematurely skipped M1 or exited complete: $stateDryOut"

  $dryPreviewM2 = Join-Path $rootTmp "dry-preview-m2.md"
  [System.IO.File]::WriteAllText((Join-Path $ovDir ".ai-workflow\STATE.md"), "| **M1** (Core) | **MILESTONE_APPROVED** |`n- M2: PENDING`n", $u8)
  $stateDryM2 = (& powershell -NoProfile -File $runner -ProjectDir $ovDir -PreviewOutFile $dryPreviewM2 -DryRun) -join "`n"
  Assert-True ($stateDryM2 -match "Target: M2\]") "Markdown-formatted M1 approval failed to advance to M2: $stateDryM2"

  # Verify PS 5.1 cmd --% stop-parsing preserves --tools="" and -c "mcp_servers={}"
  $stopParseOut = $(
    cmd --% /d /s /c "echo --tools="" -c "mcp_servers={}""
  ) -join ""
  Assert-True ($stopParseOut -match '--tools=""' -and $stopParseOut -match 'mcp_servers=\{\}') "cmd --% mangled quotes or braces: $stopParseOut"

  # Verify +JWT_SECRET= in unified diff is redacted (F-13)
  [System.IO.File]::WriteAllText((Join-Path $featRepo "cfg.txt"), "JWT_SECRET=TOP_SECRET_DIFF_VALUE_777`n", $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $featRepo -Round 3 -FullCumulative)
  $f13Diff = [System.IO.File]::ReadAllText((Join-Path $featRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($f13Diff -notmatch "TOP_SECRET_DIFF_VALUE_777" -and $f13Diff -match "\+JWT_SECRET=\[REDACTED\]") "Unified diff +JWT_SECRET= was not redacted!"

  # 10. v4 Round-2 Regression Suite (F-01..F-12)
  Write-Host "10. v4 Round-2 Regression Suite (F-01..F-12)..."
  # F-01: Omitted -Targets sets truncated=True; directory target expands files; build manifest is embedded
  [System.IO.File]::WriteAllText((Join-Path $nonGit "package.json"), "{`n  `"name`": `"demo`",`n  `"scripts`": { `"test`": `"vitest`" }`n}`n", $u8)
  $mapOmitted = (& $aiFlow -Action map -ProjectDir $nonGit) -join "`n"
  Assert-True ($mapOmitted -match "truncated=True") "F-01: Omitted -Targets in non-empty repo must report truncated=True: $mapOmitted"
  $mapDirTarget = (& $aiFlow -Action map -ProjectDir $nonGit -Targets @("src")) -join "`n"
  Assert-True ($mapDirTarget -match "sliced=2") "F-01: Directory target 'src' failed to expand inner files: $mapDirTarget"
  $mapManifestTxt = [System.IO.File]::ReadAllText((Join-Path $nonGit ".ai-workflow\REPO_MAP.md"), $u8)
  Assert-True ($mapManifestTxt -match "## Build Manifest \(package\.json\)" -and $mapManifestTxt -match "vitest") "F-01: Build manifest missing from REPO_MAP.md!"

  # F-04 & F-12: fix-plan auto-attaches DIFF_SLICE.md; signoff auto-attaches SPEC_REQUEST.md + verify-combined.log
  [System.IO.File]::WriteAllText((Join-Path $repo ".ai-workflow\SPEC_REQUEST.md"), "## User Request`nBuild Core.ComputeMetric`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $repo ".ai-workflow\CODEX_OUT.md"), '{"id":"F-01","s":"P1","f":"src/core.cs:2","w":"overflow","x":"use checked"}' + "`n", $u8)
  [void](& $aiFlow -Action pack -ProjectDir $repo -Preset "fix-plan" -SpecFile $specPath -Milestone "M2" -TailFile ".ai-workflow\CODEX_OUT.md" -OutFile ".ai-workflow\TEST_FIX_PLAN.md")
  $fpTxt = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\TEST_FIX_PLAN.md"), $u8)
  Assert-True ($fpTxt -match "## Inter-Round Delta|## Target Diff" -and $fpTxt -match "use checked") "F-04: fix-plan pack missing auto-attached DIFF_SLICE.md!"

  [void](& $aiFlow -Action pack -ProjectDir $repo -Preset "signoff" -SpecFile $specPath -OutFile ".ai-workflow\TEST_SIGNOFF.md")
  $soTxt = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\TEST_SIGNOFF.md"), $u8)
  Assert-True ($soTxt -match "Build Core\.ComputeMetric" -and $soTxt -match "## Latest Verification Output \(Tail\)") "F-04: signoff pack missing SPEC_REQUEST.md or verify tail!"

  # F-05: Unpushed commit on local 'main' ahead of 'origin/main' is detected (does NOT compare main against itself!)
  $aheadMain = Join-Path $rootTmp "ahead-local-main"
  [void][System.IO.Directory]::CreateDirectory($aheadMain)
  git -C $aheadMain init -q -b main
  git -C $aheadMain config user.name "Test"; git -C $aheadMain config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $aheadMain "f.txt"), "v1`n", $u8)
  git -C $aheadMain add -A; git -C $aheadMain commit -q -m "c1"
  git -C $aheadMain update-ref refs/remotes/origin/main HEAD
  [System.IO.File]::WriteAllText((Join-Path $aheadMain "f.txt"), "UNPUSHED_LOCAL_MAIN_888`n", $u8)
  git -C $aheadMain add -A; git -C $aheadMain commit -q -m "c2 unpushed on main"
  $amOut = (& $aiFlow -Action slice-diff -ProjectDir $aheadMain -Round 1) -join "`n"
  $amDiff = [System.IO.File]::ReadAllText((Join-Path $aheadMain ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($amOut -match "noChanges=False" -and $amDiff -match "UNPUSHED_LOCAL_MAIN_888") "F-05: Unpushed commit on local main ahead of origin/main was missed! $amOut"

  # F-09: Previously staged/tracked .env is purged from temporary snapshot index so it NEVER leaks into snapshot tree or diff
  $stagedEnvRepo = Join-Path $rootTmp "staged-env-repo"
  [void][System.IO.Directory]::CreateDirectory($stagedEnvRepo)
  git -C $stagedEnvRepo init -q -b main
  git -C $stagedEnvRepo config user.name "Test"; git -C $stagedEnvRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $stagedEnvRepo "ok.txt"), "base`n", $u8)
  git -C $stagedEnvRepo add -A; git -C $stagedEnvRepo commit -q -m "init"
  [System.IO.File]::WriteAllText((Join-Path $stagedEnvRepo ".env"), "STAGED_SECRET_VAL_55555`n", $u8)
  git -C $stagedEnvRepo add -f .env
  [void](& $aiFlow -Action slice-diff -ProjectDir $stagedEnvRepo -Round 1)
  $seDiff = [System.IO.File]::ReadAllText((Join-Path $stagedEnvRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  $seSha = ([System.IO.File]::ReadAllText((Join-Path $stagedEnvRepo ".ai-workflow\snapshots\r1.sha"), $u8)).Trim()
  $seTree = (git -C $stagedEnvRepo ls-tree -r $seSha) -join "`n"
  Assert-True ($seDiff -notmatch "STAGED_SECRET_VAL_55555" -and $seTree -notmatch "(?m)\s\.env$") "F-09: Staged .env leaked into snapshot tree or DIFF_SLICE.md!"

  # F-10: ZeroTouchTemp blocks OutFile inside ProjectDir
  $ztThrew = $false
  try {
    [void](& $aiFlow -Action ask-claude -ProjectDir $stagedEnvRepo -InFile (Join-Path $stagedEnvRepo "ok.txt") -OutFile ".ai-workflow\BAD.md" -ZeroTouchTemp)
  } catch {
    if ($_.Exception.Message -match "ZeroTouchTemp") { $ztThrew = $true }
  }
  Assert-True $ztThrew "F-10: ZeroTouchTemp failed to block OutFile inside ProjectDir!"

  # 11. Cold-Eye Gate Regressions (overnight TURN_INPUT ASCII/interpolation, partial -Targets truncated=True, verify raw cleanup, deleted .env.*, .gitmodules scoping)
  Write-Host "11. Cold-Eye Gate Regressions Check..."
  $m2TurnTxt = [System.IO.File]::ReadAllText($dryPreviewM2, $u8)
  Assert-True ($m2TurnTxt -notmatch '[\x00-\x08\x0B\x0C\x0E-\x1F]') "Control byte (e.g. 0x07 BEL) found in TURN_INPUT.md!"
  Assert-True ($m2TurnTxt -match 'Record `M2: MILESTONE_APPROVED`' -and $m2TurnTxt -notmatch '\$phaseTarget' -and $m2TurnTxt -match 'audit-codex' -and $m2TurnTxt -match 'ask-claude') "TURN_INPUT.md corrupted backticks or failed to interpolate milestone!"
  $s2NonGitOut = (& powershell -NoProfile -File $runner -ProjectDir $nonGit -Prompt "Test Stage2 non-git" -MaxGeminiTurns 0 -DryRun) -join "`n"
  Assert-True ($s2NonGitOut -match "--skip-git-repo-check") "Stage 2 DryRun on non-Git directory omitted --skip-git-repo-check: $s2NonGitOut"

  $mapPartial = (& $aiFlow -Action map -ProjectDir $nonGit -Targets @("src/app.ts")) -join "`n"
  Assert-True ($mapPartial -match "truncated=False" -and $mapPartial -match "fullRepo=False") "Explicit complete target slice must report truncated=False fullRepo=False: $mapPartial"

  Assert-True (@(Get-ChildItem -LiteralPath (Join-Path $repo ".ai-workflow\logs") -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^verify-(?:raw|err|run)' }).Count -eq 0) "Unredacted verify-raw-*, verify-err-*, or verify-run-* remained on disk!"

  $histSecRepo = Join-Path $rootTmp "hist-sec-repo"
  [void][System.IO.Directory]::CreateDirectory($histSecRepo)
  git -C $histSecRepo init -q -b main
  git -C $histSecRepo config user.name "Test"; git -C $histSecRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $histSecRepo ".env.production"), "HIST_PROD_SECRET_44444`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $histSecRepo ".gitmodules"), "[submodule `"sub`"]`n`tpath = vendor/sub`n`turl = https://example.com/sub.git`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $histSecRepo "app.py"), "x = 1`n", $u8)
  git -C $histSecRepo add -f .env.production .gitmodules app.py; git -C $histSecRepo commit -q -m "c1 with tracked secret"
  Remove-Item -LiteralPath (Join-Path $histSecRepo ".env.production") -Force
  [System.IO.File]::WriteAllText((Join-Path $histSecRepo "app.py"), "x = 2`n", $u8)
  git -C $histSecRepo add -A; git -C $histSecRepo commit -q -m "c2 delete secret"
  [System.IO.File]::WriteAllText((Join-Path $histSecRepo "app.py"), "DIRTY_UNCOMMITTED_LEAK_333`n", $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $histSecRepo -Commit "HEAD" -Round 1)
  $hsDiff = [System.IO.File]::ReadAllText((Join-Path $histSecRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($hsDiff -notmatch "HIST_PROD_SECRET_44444" -and $hsDiff -match "\[EXCLUDED HISTORICAL/TRACKED SECRET FILE: \.env\.production\]") "Deleted .env.production leaked into DIFF_SLICE.md!"
  Assert-True ($hsDiff -notmatch "DIRTY_UNCOMMITTED_LEAK_333") ".gitmodules submodule diff leaked dirty normal working-tree file into -Commit scope!"

  # 12. Windows core.autocrlf=true CRLF mtime/1-line edit + Monorepo Subdirectory + Lockfile Credential Redaction
  Write-Host "12. Windows core.autocrlf=true CRLF + Monorepo Subdir + Lockfile Redaction Check..."
  $crlfRepo = Join-Path $rootTmp "crlf-autocrlf-repo"
  [void][System.IO.Directory]::CreateDirectory((Join-Path $crlfRepo "packages\api\src"))
  [void][System.IO.Directory]::CreateDirectory((Join-Path $crlfRepo "packages\other"))
  git -C $crlfRepo init -q -b main
  git -C $crlfRepo config user.name "Test"; git -C $crlfRepo config user.email "test@local"
  git -C $crlfRepo config core.autocrlf true
  $crlfTen = (1..10 | ForEach-Object { "line $_" }) -join "`r`n"
  [System.IO.File]::WriteAllText((Join-Path $crlfRepo "packages\api\src\svc.ts"), "$crlfTen`r`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $crlfRepo "packages\api\.env.production"), "MONOREPO_DEL_SECRET_777`r`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $crlfRepo "packages\other\sib.ts"), "export const sib = 1;`r`n", $u8)
  git -C $crlfRepo add -f -A; git -C $crlfRepo commit -q -m "c1 crlf"

  # Touch mtime on CRLF file without changing content -> MUST still be NO_CHANGES!
  (Get-Item -LiteralPath (Join-Path $crlfRepo "packages\api\src\svc.ts")).LastWriteTime = (Get-Date).AddMinutes(2)
  $subApi = Join-Path $crlfRepo "packages\api"
  $crlfNoChg = (& $aiFlow -Action slice-diff -ProjectDir $subApi -Round 1) -join "`n"
  Assert-True ($crlfNoChg -match "noChanges=True") "Windows core.autocrlf=true mtime touch broke NO_CHANGES! $crlfNoChg"

  # Edit ONLY line 5 in CRLF file + delete tracked .env.production + add authenticated lockfile URL -> verify 1-line diff, secret excluded, lockfile token redacted
  $crlfMod = ((1..10 | ForEach-Object { if ($_ -eq 5) { "line 5 edited" } else { "line $_" } }) -join "`r`n") + "`r`n"
  [System.IO.File]::WriteAllText((Join-Path $crlfRepo "packages\api\src\svc.ts"), $crlfMod, $u8)
  Remove-Item -LiteralPath (Join-Path $crlfRepo "packages\api\.env.production") -Force
  [System.IO.File]::WriteAllText((Join-Path $crlfRepo "packages\api\package-lock.json"), "{`r`n  `"resolved`": `"git+https://x-access-token:SECRET_PAT_99999@github.com/org/pkg.git`"`r`n}`r`n", $u8)
  $subSlice = (& $aiFlow -Action slice-diff -ProjectDir $subApi -Round 1) -join "`n"
  $subDiffTxt = [System.IO.File]::ReadAllText((Join-Path $subApi ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($subDiffTxt -match "\+line 5 edited" -and $subDiffTxt -notmatch "\+line 1\b") "CRLF 1-line edit produced full-file rewrite instead of 1-line diff!"
  Assert-True ($subDiffTxt -notmatch "MONOREPO_DEL_SECRET_777" -and $subDiffTxt -match "\[EXCLUDED HISTORICAL/TRACKED SECRET FILE: \.env\.production\]") "Monorepo subdir deleted .env.production leaked!"
  Assert-True ($subDiffTxt -notmatch "SECRET_PAT_99999" -and $subDiffTxt -match "x-access-token:\[REDACTED\]@github\.com") "Authenticated lockfile URL leaked credentials!"

  # Monorepo subdir wave-init returns subdir inside worktree and wave-merge enforces subdir-relative OwnedFiles
  $wtSub = (& $aiFlow -Action wave-init -ProjectDir $subApi -WaveTask "monoA" | Select-Object -Last 1).Trim()
  Assert-True (Test-Path -LiteralPath (Join-Path $wtSub "src\svc.ts")) "Monorepo wave-init did not return subdirectory path inside worktree: $wtSub"
  [System.IO.File]::WriteAllText((Join-Path $wtSub "src\waveNew.ts"), "export const w = 2;`r`n", $u8)
  $monoMerge = (& $aiFlow -Action wave-merge -ProjectDir $subApi -WaveTask "monoA" -OwnedFiles @("src")) -join "`n"
  Assert-True ($monoMerge -match "WAVE_MERGED" -and (Test-Path -LiteralPath (Join-Path $subApi "src\waveNew.ts"))) "Monorepo wave-merge failed: $monoMerge"

  # 13. R4 Regressions: >=260 binary assets before src/, nested submodule .git skip, untracked .env.local on 'ahead' branch, & base:<ref> persistence
  $assetRepo = Join-Path $rootTmp "heavy-assets-repo"
  [void][System.IO.Directory]::CreateDirectory((Join-Path $assetRepo "00_assets"))
  [void][System.IO.Directory]::CreateDirectory((Join-Path $assetRepo "zz_src"))
  [void][System.IO.Directory]::CreateDirectory((Join-Path $assetRepo "vendor\sub\.git"))
  for ($a = 1; $a -le 265; $a++) {
    [System.IO.File]::WriteAllText((Join-Path $assetRepo ("00_assets\img_{0:D3}.png" -f $a)), "png", $u8)
  }
  [System.IO.File]::WriteAllText((Join-Path $assetRepo "vendor\sub\.env"), "SUBMODULE_ENV_IGNORE`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $assetRepo "zz_src\main.ts"), "export const ok = 1;`n", $u8)
  $assetMap = (& $aiFlow -Action map -ProjectDir $assetRepo -Targets @("zz_src/main.ts")) -join "`n"
  $assetMapTxt = [System.IO.File]::ReadAllText((Join-Path $assetRepo ".ai-workflow\REPO_MAP.md"), $u8)
  Assert-True ($assetMap -match "files=1 truncated=False" -and $assetMapTxt -match "zz_src/ main\.ts") "265 .png assets starved zz_src/main.ts from REPO_MAP.md! $assetMap"

  # Untracked .env.local on clean feature branch ahead of main MUST still select scope=ahead (not NO_CHANGES uncommitted)!
  git -C $featRepo add -A; git -C $featRepo commit -q -m "commit prior dirty files"
  [System.IO.File]::WriteAllText((Join-Path $featRepo ".env.local"), "UNTRACKED_LOCAL_SECRET_123`n", $u8)
  [void](& $aiFlow -Action init -ProjectDir $featRepo)
  $aheadWithEnv = (& $aiFlow -Action slice-diff -ProjectDir $featRepo -Round 1) -join "`n"
  Assert-True ($aheadWithEnv -match "scope=ahead" -and $aheadWithEnv -match "noChanges=False") "Untracked .env.local on clean feature branch hijacked scope away from 'ahead': $aheadWithEnv"

  # -Base persistence across Round 2 when -Base is omitted on follow-up call
  [void](& $aiFlow -Action init -ProjectDir $featRepo)
  $bR1 = (& $aiFlow -Action slice-diff -ProjectDir $featRepo -Base "main" -Round 1) -join "`n"
  [System.IO.File]::WriteAllText((Join-Path $featRepo "r2fix.txt"), "BASE_PERSIST_FIX`n", $u8)
  $bR2 = (& $aiFlow -Action slice-diff -ProjectDir $featRepo -Round 2 -FullCumulative) -join "`n"
  $bR2Diff = [System.IO.File]::ReadAllText((Join-Path $featRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($bR2 -match "scope=base" -and $bR2Diff -match "FEAT_COMMIT_MARKER_888" -and $bR2Diff -match "BASE_PERSIST_FIX") "-Base scope failed to persist into Round 2 when -Base omitted! $bR2"

  # Dual-Review Regressions: modified tracked .env NEVER hashed into .git/objects; block.key excluded from lockfile summary; -Profile write rejected on audit-claude
  [System.IO.File]::WriteAllText((Join-Path $stagedEnvRepo ".env"), "TRACKED_COMMITTED_V1`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $stagedEnvRepo "block.key"), "resolved https://secret.internal.registry/pkg.tgz`n", $u8)
  git -C $stagedEnvRepo add -f .env block.key; git -C $stagedEnvRepo commit -q -m "commit tracked secrets"
  $modSecret = "MODIFIED_TRACKED_SECRET_NEVER_HASHED_91919"
  [System.IO.File]::WriteAllText((Join-Path $stagedEnvRepo ".env"), "KEY=$modSecret`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $stagedEnvRepo "block.key"), "resolved https://leaked.internal.registry/pkg2.tgz`n", $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $stagedEnvRepo -Round 1)
  $sha1Alg = [System.Security.Cryptography.SHA1]::Create()
  foreach ($secVariant in @("KEY=$modSecret`n", "KEY=$modSecret`r`n")) {
    $bodyBytes = $u8.GetBytes($secVariant)
    $hdrBytes = $u8.GetBytes("blob $($bodyBytes.Length)`0")
    $fullBlob = New-Object byte[] ($hdrBytes.Length + $bodyBytes.Length)
    [Array]::Copy($hdrBytes, 0, $fullBlob, 0, $hdrBytes.Length)
    [Array]::Copy($bodyBytes, 0, $fullBlob, $hdrBytes.Length, $bodyBytes.Length)
    $blobSha = ([BitConverter]::ToString($sha1Alg.ComputeHash($fullBlob)) -replace '-', '').ToLowerInvariant()
    git -C $stagedEnvRepo cat-file -e $blobSha 2>$null
    Assert-True ($LASTEXITCODE -ne 0) "Modified tracked .env secret blob ($blobSha) entered .git/objects!"
  }
  $sha1Alg.Dispose()
  $blkDiff = [System.IO.File]::ReadAllText((Join-Path $stagedEnvRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($blkDiff -notmatch "leaked\.internal\.registry") "block.key matched *lock* selector and leaked into Lockfile Summary!"

  $profWriteThrew = $false
  try {
    [void](& $aiFlow -Action audit-claude -ProjectDir $stagedEnvRepo -Profile "write")
  } catch {
    if ($_.Exception.Message -match "forbids -Profile write") { $profWriteThrew = $true }
  }
  Assert-True $profWriteThrew "audit-claude failed to reject -Profile write!"
  Write-Host "   PASS: Windows core.autocrlf=true CRLF, monorepo --relative & wave-init, lockfile redaction, 265-asset filter & Dual-Review regressions"
  Write-Host "   PASS: Cold-Eye Gate regressions (F-01..F-11) verified"
  Write-Host "   PASS: v4 Round-2 regressions (F-01, F-04, F-05, F-09, F-10, F-12) verified"

  # 14. Claude > Codex > Gemini Hierarchy & B-01..B-99 Edge-Case Regressions
  Write-Host "14. Claude > Codex > Gemini & B-01..B-99 Edge-Case Regressions..."
  $callerBefore = (Get-Location).ProviderPath
  $dotNetBefore = [System.Environment]::CurrentDirectory

  # B-01 & B-97: AST-extract Format-CliError, Redact-Secrets, and Get-PresetHeader from ai-flow.ps1
  $afAst = [System.Management.Automation.Language.Parser]::ParseFile($aiFlow, [ref]$null, [ref]$null)
  foreach ($fnName in @("Redact-Secrets", "Format-CliError", "Get-PresetHeader", "Escape-CmdPath")) {
    $fnDef = $afAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fnName }, $true) | Select-Object -First 1
    Assert-True ($null -ne $fnDef) "Missing $fnName in ai-flow.ps1"
    Invoke-Expression $fnDef.Extent.Text
  }
  $presetArch = Get-PresetHeader -Name "architect" -UseJsonSchema $false
  Assert-True ($presetArch -match "Claude > Codex > Gemini" -and $presetArch -match "Gemini Carbon") "Get-PresetHeader missing Claude > Codex > Gemini or Gemini Carbon rule!"
  $presetWorker = Get-PresetHeader -Name "worker" -UseJsonSchema $false
  Assert-True ($presetWorker -match "Execution Worker") "Get-PresetHeader missing worker preset!"

  $b01Dir = Join-Path $rootTmp "b01-logs"
  New-Item -ItemType Directory -Force -Path $b01Dir | Out-Null
  $b01Err = Join-Path $b01Dir "claude.err"
  $b01Out = Join-Path $b01Dir "claude.out"
  [System.IO.File]::WriteAllText($b01Err, "Warning: this sign-in ends between Apr 13-17.`n", $u8)
  [System.IO.File]::WriteAllText($b01Out, "You've hit your 5-hour limit - resets 12:20pm (Asia/Ho_Chi_Minh)`n", $u8)
  $b01Msg = Format-CliError -ToolName "claude" -ExitCode 1 -ErrFile $b01Err -OutFile $b01Out
  Assert-True ($b01Msg -match "You've hit your 5-hour limit" -and $b01Msg -match "Warning: this sign-in ends") "B-01: Format-CliError failed to surface stdout quota message alongside stderr warning: $b01Msg"

  # B-02..B-10: AST-extract overnight-runner helpers and test quota/telemetry/DAG/completion edge cases
  $rnAst = [System.Management.Automation.Language.Parser]::ParseFile($runner, [ref]$null, [ref]$null)
  foreach ($fnName in @("Get-UnfencedLines", "Parse-DependsOnSegment", "Is-QuotaText", "Parse-TurnTelemetry", "Get-MilestoneMap", "Get-MilestoneStatuses", "Get-EffectiveApprovedSet", "Resolve-NextMilestone", "Is-ProjectComplete")) {
    $fnDef = $rnAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fnName }, $true) | Select-Object -First 1
    Assert-True ($null -ne $fnDef) "Missing $fnName in overnight-runner.ps1"
    Invoke-Expression $fnDef.Extent.Text
  }
  Assert-True (Is-QuotaText "You've hit your 5-hour limit - resets 12:20pm") "B-02: Is-QuotaText missed Claude 5-hour limit!"
  Assert-True (-not (Is-QuotaText "This is not a quota issue at all")) "B-02: Is-QuotaText false-positived on 'not a quota'!"

  $nullResLog = Join-Path $b01Dir "agy-null.jsonl"
  [System.IO.File]::WriteAllText($nullResLog, "{`"event`":`"result`",`"result`":null}`n", $u8)
  $tNull = Parse-TurnTelemetry -JsonLogPath $nullResLog -ErrLogPath (Join-Path $b01Dir "none.err") -ExitCode 0 -Provider "agy"
  Assert-True ($tNull.TurnFailed -eq $true -and $tNull.SawTerminal -eq $false) "B-03/B-05: result:null with exit 0 must mark TurnFailed=true!"
  $tPlainQuota = Parse-TurnTelemetry -JsonLogPath $b01Out -ErrLogPath $b01Err -ExitCode 1 -Provider "claude"
  Assert-True ($tPlainQuota.QuotaHit -eq $true -and $tPlainQuota.TurnFailed -eq $true) "B-01/B-03: Non-JSON stdout quota on exit=1 must set QuotaHit=true!"

  $specFile = Join-Path $b01Dir "DESIGN_SPEC.md"
  $stateFile = Join-Path $b01Dir "STATE.md"
  [System.IO.File]::WriteAllText($specFile, "# Draft without milestones`n``````markdown`n## Milestone M9`n```````n", $u8)
  Assert-True ((Resolve-NextMilestone) -eq "COLD_START") "B-06/B-07: Spec with only fenced milestone must return COLD_START!"

  [System.IO.File]::WriteAllText($specFile, "# Spec`n## Milestone M2 (depends_on: M1)`n## Milestone M1`n", $u8)
  [System.IO.File]::WriteAllText($stateFile, "- [ ] M1: PENDING`n- [ ] PROJECT_COMPLETE`nWrite PROJECT_COMPLETE if M1 is DONE`nPROJECT_COMPLETE: false`n", $u8)
  Assert-True (-not (Is-ProjectComplete)) "B-09/B-10: Is-ProjectComplete false-positived on negated/conditional markers!"
  Assert-True ((Resolve-NextMilestone) -eq "M1") "B-08: Resolve-NextMilestone failed to schedule dependency M1 before M2!"
  [System.IO.File]::WriteAllText($stateFile, "- [x] M1: MILESTONE_APPROVED`n", $u8)
  Assert-True ((Resolve-NextMilestone) -eq "M2") "B-08: Resolve-NextMilestone failed to schedule M2 once M1 was approved!"
  [System.IO.File]::WriteAllText($stateFile, "- [x] M1: DONE`n- [x] M2: DONE`n- [x] PROJECT_COMPLETE`n", $u8)
  Assert-True (Is-ProjectComplete) "B-10: Is-ProjectComplete rejected valid - [x] PROJECT_COMPLETE!"
  Assert-True ((Resolve-NextMilestone) -eq "PHASE3_SIGNOFF") "Resolve-NextMilestone should return PHASE3_SIGNOFF when all milestones are DONE!"

  # B-27 & B-71: Path aliasing and -InFile + pack conflict
  $aliasFile = Join-Path $repo ".ai-workflow\ALIAS_TEST.md"
  [System.IO.File]::WriteAllText($aliasFile, "hello`n", $u8)
  $aliasThrew = $false
  try {
    [void](& $aiFlow -Action ask-claude -ProjectDir $repo -InFile ".ai-workflow\ALIAS_TEST.md" -OutFile ".ai-workflow\ALIAS_TEST.md")
  } catch {
    if ($_.Exception.Message -match "cannot alias input path") { $aliasThrew = $true }
  }
  Assert-True $aliasThrew "B-27: ask-claude failed to block -InFile/-OutFile aliasing!"

  $inPackThrew = $false
  try {
    [void](& $aiFlow -Action ask-codex -ProjectDir $repo -InFile ".ai-workflow\ALIAS_TEST.md" -Preset "review")
  } catch {
    if ($_.Exception.Message -match "-InFile cannot be combined") { $inPackThrew = $true }
  }
  Assert-True $inPackThrew "B-71: ask-codex failed to block -InFile combined with -Preset!"

  # B-67: Literal -Header matching an existing filename must NOT read the file
  [System.IO.File]::WriteAllText((Join-Path $repo "README.md"), "SECRET_FILE_BODY_NOT_HEADER_999`n", $u8)
  [void](& $aiFlow -Action pack -ProjectDir $repo -Header "README.md" -OutFile ".ai-workflow\HDR_TEST.md")
  $hdrOut = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\HDR_TEST.md"), $u8)
  Assert-True ($hdrOut.TrimStart().StartsWith("README.md") -and $hdrOut -notmatch "SECRET_FILE_BODY_NOT_HEADER_999") "B-67: pack -Header read disk file instead of treating -Header as literal text!"

  # B-55: Committed secret renamed via git mv (.env -> renamed_cfg.txt) must be caught via --no-renames
  $renRepo = Join-Path $rootTmp "rename-sec-repo"
  New-Item -ItemType Directory -Force -Path $renRepo | Out-Null
  git -C $renRepo init -q
  git -C $renRepo config user.name "Test"
  git -C $renRepo config user.email "test@local"
  $renSecret = "RENAMED_ENV_SECRET_" + [Guid]::NewGuid().ToString("N")
  [System.IO.File]::WriteAllText((Join-Path $renRepo ".env"), "TOKEN=$renSecret`n", $u8)
  git -C $renRepo add -f .env
  git -C $renRepo commit -q -m "commit tracked env"
  git -C $renRepo mv .env renamed_cfg.txt
  [System.IO.File]::AppendAllText((Join-Path $renRepo "renamed_cfg.txt"), "EXTRA=1`n", $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $renRepo -Round 1)
  $renDiff = [System.IO.File]::ReadAllText((Join-Path $renRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($renDiff -notmatch [regex]::Escape($renSecret)) "B-55: Renamed .env secret leaked across git mv!"

  # B-88 ([P0]): wave-merge must block overwriting a file modified in main workspace after wave-init
  $wmRepo = Join-Path $rootTmp "wave-conflict-repo"
  New-Item -ItemType Directory -Force -Path $wmRepo | Out-Null
  git -C $wmRepo init -q
  git -C $wmRepo config user.name "Test"
  git -C $wmRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $wmRepo "shared.txt"), "base`n", $u8)
  git -C $wmRepo add -A
  git -C $wmRepo commit -q -m "base"
  $wtDir = (& $aiFlow -Action wave-init -ProjectDir $wmRepo -WaveTask "wconf" | Select-Object -Last 1).ToString().Trim()
  [System.IO.File]::WriteAllText((Join-Path $wtDir "shared.txt"), "wave-change`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $wmRepo "shared.txt"), "main-concurrent-edit`n", $u8)
  $wmThrew = $false
  try {
    [void](& $aiFlow -Action wave-merge -ProjectDir $wmRepo -WaveTask "wconf" -OwnedFiles @("shared.txt"))
  } catch {
    if ($_.Exception.Message -match "Wave merge conflict") { $wmThrew = $true }
  }
  Assert-True $wmThrew "B-88: wave-merge failed to detect concurrent main-worktree edit!"
  Assert-True ([System.IO.File]::ReadAllText((Join-Path $wmRepo "shared.txt"), $u8) -match "main-concurrent-edit") "B-88: wave-merge clobbered concurrent main-worktree edit!"
  Assert-True (Test-Path -LiteralPath $wtDir) "B-88: wave-merge deleted worktree despite conflict!"
  git -C $wmRepo worktree remove --force $wtDir 2>$null | Out-Null

  # B-33: Verify caller CWD & .NET CurrentDirectory are preserved
  $dryDir = Join-Path $rootTmp "runner-dry"
  [void](& $runner -ProjectDir $dryDir -Prompt "Build demo" -DryRun)
  Assert-True ((Get-Location).ProviderPath -eq $callerBefore -and [System.Environment]::CurrentDirectory -eq $dotNetBefore) "B-33: Caller CWD or .NET CurrentDirectory was mutated!"
  Write-Host "   PASS: Claude > Codex > Gemini & B-01..B-99 edge-case regressions verified"

  # 15. audit-dual Round-1 Regressions (Claude F-01..F-11 & Codex F-01..F-32)
  Write-Host "15. audit-dual Round-1 Regressions (Claude + Codex Gate)..."

  # Claude F-01 / Codex F-09: Escape-CmdPath rejects '%' instead of broken '%%' cmd /c doubling
  $pctThrew = $false
  try { [void](Escape-CmdPath "C:\dir%TEMP%\file.txt") } catch { if ($_.Exception.Message -match "cannot contain '%'") { $pctThrew = $true } }
  Assert-True $pctThrew "Claude F-01: Escape-CmdPath failed to reject '%' in path!"

  # Codex F-04: Read-only / pack actions refuse to overwrite project source files outside .ai-workflow\
  $srcClobberThrew = $false
  try {
    [void](& $aiFlow -Action pack -ProjectDir $repo -Header "test" -OutFile "src\core.cs")
  } catch {
    if ($_.Exception.Message -match "Refusing to overwrite non-artifact path") { $srcClobberThrew = $true }
  }
  Assert-True $srcClobberThrew "Codex F-04: -OutFile outside .ai-workflow inside ProjectDir was not blocked!"

  # Codex F-17: Multiline PRIVATE KEY block is redacted BEFORE line-range slicing while preserving exact line numbers
  $pemSrc = @(
    "line1_before",
    "-----BEGIN RSA PRIVATE KEY-----",
    "MIIEpAIBAAKCAQEA_SECRET_KEY_BODY_LINE_3",
    "-----END RSA PRIVATE KEY-----",
    "line5_after"
  ) -join "`n"
  [System.IO.File]::WriteAllText((Join-Path $repo "src\keytest.ts"), "$pemSrc`n", $u8)
  [void](& $aiFlow -Action map -ProjectDir $repo -Targets @("src/keytest.ts:3-5"))
  $pemSlice = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\TARGET_SLICE.md"), $u8)
  Assert-True ($pemSlice -notmatch "SECRET_KEY_BODY_LINE_3" -and $pemSlice -match "3: \[REDACTED_PRIVATE_KEY\]" -and $pemSlice -match "5: line5_after") "Codex F-17: Mid-block PEM slice leaked key or shifted line numbers: $pemSlice"

  # Codex F-08 & F-05: wave-init refuses clobbering active wave without -Force; wave-merge catches gitignored main-workspace file conflict
  [System.IO.File]::WriteAllText((Join-Path $wmRepo ".gitignore"), "*.ign`n", $u8)
  git -C $wmRepo add .gitignore
  git -C $wmRepo commit -q -m "add gitignore"
  $wtIgn = (& $aiFlow -Action wave-init -ProjectDir $wmRepo -WaveTask "wign" | Select-Object -Last 1).ToString().Trim()
  $dupWaveThrew = $false
  try { [void](& $aiFlow -Action wave-init -ProjectDir $wmRepo -WaveTask "wign") } catch { if ($_.Exception.Message -match "already exists") { $dupWaveThrew = $true } }
  Assert-True $dupWaveThrew "Codex F-08: wave-init clobbered existing wave without -Force!"
  [System.IO.File]::WriteAllText((Join-Path $wtIgn "gen.ts"), "export const x = 1;`n", $u8)
  # Create untracked/ignored conflict at same destination in main workspace AFTER wave-init
  [System.IO.File]::WriteAllText((Join-Path $wmRepo "gen.ts"), "export const mainCreated = 2;`n", $u8)
  $ignConfThrew = $false
  try { [void](& $aiFlow -Action wave-merge -ProjectDir $wmRepo -WaveTask "wign" -OwnedFiles @("gen.ts")) } catch { if ($_.Exception.Message -match "Wave merge conflict") { $ignConfThrew = $true } }
  Assert-True $ignConfThrew "Codex F-05: wave-merge failed to catch post-init file created in main workspace!"
  git -C $wmRepo worktree remove --force $wtIgn 2>$null | Out-Null

  # Codex F-01, Claude F-02, F-03, F-07, Codex F-02, F-03, F-18, F-19: overnight-runner v4 hardening
  $zeroLiveThrew = $false
  try { [void](& $runner -ProjectDir $dryDir -MaxGeminiTurns 0) } catch { if ($_.Exception.Message -match "permitted only with -DryRun") { $zeroLiveThrew = $true } }
  Assert-True $zeroLiveThrew "Codex F-01: Live -MaxGeminiTurns 0 was not blocked!"

  # Spec-only DryRun WITHOUT STATE.md must not throw TailFile not found (Claude F-02) + bracketed depends_on: [M1] (Codex F-18)
  $specOnlyDir = Join-Path $rootTmp "runner-speconly"
  New-Item -ItemType Directory -Force -Path (Join-Path $specOnlyDir ".ai-workflow") | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $specOnlyDir ".ai-workflow\DESIGN_SPEC.md"), "## Milestone M2 (depends_on: [M1])`n## Milestone M1`n", $u8)
  $soDry = (& powershell -NoProfile -File $runner -ProjectDir $specOnlyDir -DryRun) -join "`n"
  Assert-True ($LASTEXITCODE -eq 0 -and $soDry -match "Target: M1\]") "Claude F-02 / Codex F-18: Spec-only DryRun without STATE.md or with bracketed [M1] failed: $soDry"

  # Prompt mismatch on existing workflow throws without -Fresh, and succeeds with -Fresh without clobbering PROMPT.md while previewing new prompt (Claude F-03 / Codex F-20 / R14 F-03 / Cold-Eye R14 F-01)
  New-Item -ItemType Directory -Force -Path (Join-Path $dryDir ".ai-workflow") | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $dryDir ".ai-workflow\PROMPT.md"), "Build demo`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $dryDir ".ai-workflow\STATE.md"), "PROJECT_COMPLETE`n", $u8)
  $mismatchThrew = $false
  try { [void](& $runner -ProjectDir $dryDir -Prompt "Completely different prompt" -DryRun) } catch { if ($_.Exception.Message -match "different prompt") { $mismatchThrew = $true } }
  Assert-True $mismatchThrew "Claude F-03: Mismatched prompt on resume was not blocked!"
  $freshDryPreview = Join-Path $rootTmp "dry-preview-fresh.md"
  $freshDryOut = (& powershell -NoProfile -File $runner -ProjectDir $dryDir -Prompt "Completely different prompt" -Fresh -PreviewOutFile $freshDryPreview -DryRun) -join "`n"
  $freshDryBody = [System.IO.File]::ReadAllText($freshDryPreview, $u8)
  Assert-True ($freshDryOut -match "Target: COLD_START\]" -and $freshDryBody -match "Completely different prompt" -and $freshDryBody -notmatch "Build demo" -and ([System.IO.File]::ReadAllText((Join-Path $dryDir ".ai-workflow\PROMPT.md"), $u8).Trim() -eq "Build demo")) "Codex R14-F03 / Cold-Eye R14-F01: -Fresh -DryRun failed to preview new prompt in COLD_START or mutated PROMPT.md!"

  # Fenced PROJECT_COMPLETE and 'M1: NOT COMPLETE' / 'target: M1 DONE' must NOT false-positive (Claude F-07 / Codex F-03 / F-19)
  [System.IO.File]::WriteAllText($specFile, "## Milestone M2`n- depends_on: [M1]`n## Milestone M1`n", $u8)
  [System.IO.File]::WriteAllText($stateFile, "- M1: NOT COMPLETE`ntarget: M1 DONE`n``````md`nPROJECT_COMPLETE`n```````n", $u8)
  Assert-True (-not (Is-ProjectComplete)) "Codex F-03: Fenced PROJECT_COMPLETE false-positived!"
  Assert-True ((Resolve-NextMilestone) -eq "M1") "Codex F-19 / Claude F-07: 'M1: NOT COMPLETE' or 'target: M1 DONE' wrongly approved M1!"

  # Terminal SUCCESS turn with 429 in stderr must NOT set QuotaHit=True (Codex F-02)
  $tSuccWith429Err = Parse-TurnTelemetry -JsonLogPath $agyLog -ErrLogPath $errQuota -ExitCode 0 -Provider "agy"
  Assert-True (-not $tSuccWith429Err.QuotaHit -and -not $tSuccWith429Err.TurnFailed) "Codex F-02: Successful turn with 429 warning in stderr falsely triggered QuotaHit!"
  Write-Host "   PASS: audit-dual Round-1 regressions (Claude + Codex Gate) verified"

  # 16. audit-dual Round-2 Regressions (Empty Target, CRLF Wave Merge, Reopen Marker, Recoverable AGY Error, Strict depends_on, Rebuttal Auto-Pack, Junction OutFile)
  Write-Host "16. audit-dual Round-2 Regressions..."

  # Codex F-05: Empty 0-byte target file under StrictMode must not throw on $lines.Length
  [System.IO.File]::WriteAllBytes((Join-Path $repo "src\empty.ts"), [byte[]]@())
  $emptyMapOut = (& $aiFlow -Action map -ProjectDir $repo -Targets @("src/empty.ts")) -join "`n"
  Assert-True ($emptyMapOut -match "MAP_OK" -and ([System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\TARGET_SLICE.md"), $u8) -match "empty\.ts \(empty file\)")) "Codex F-05: Empty target file failed in Invoke-MapWorkspace: $emptyMapOut"

  # Claude R2-F02 / Codex F-08: wave-merge with core.autocrlf=true and CRLF file must NOT false-conflict
  git -C $wmRepo config core.autocrlf true
  [System.IO.File]::WriteAllText((Join-Path $wmRepo "build.cmd"), "@echo off`r`necho base`r`n", $u8)
  git -C $wmRepo add build.cmd
  git -C $wmRepo commit -q -m "add crlf cmd"
  $wtCrlf = (& $aiFlow -Action wave-init -ProjectDir $wmRepo -WaveTask "wcrlf" | Select-Object -Last 1).ToString().Trim()
  [System.IO.File]::WriteAllText((Join-Path $wtCrlf "build.cmd"), "@echo off`r`necho updated-by-wave`r`n", $u8)
  $wmCrlfOut = (& $aiFlow -Action wave-merge -ProjectDir $wmRepo -WaveTask "wcrlf" -OwnedFiles @("build.cmd")) -join "`n"
  Assert-True ($wmCrlfOut -match "WAVE_MERGED" -and ([System.IO.File]::ReadAllText((Join-Path $wmRepo "build.cmd"), $u8) -match "updated-by-wave")) "Claude R2-F02: wave-merge falsely conflicted on CRLF file under core.autocrlf=true: $wmCrlfOut"

  # Claude R2-F01 / Codex F-04: Reopen marker below PROJECT_COMPLETE must make Is-ProjectComplete return $false
  [System.IO.File]::WriteAllText($stateFile, "- M1: DONE`nPROJECT_COMPLETE`nStatus: NOT PROJECT_COMPLETE (reopened by host Claude sign-off)`n", $u8)
  Assert-True (-not (Is-ProjectComplete)) "Claude R2-F01: Reopen marker failed to invalidate earlier PROJECT_COMPLETE!"

  # Codex F-01: Recoverable AGY error event followed by terminal SUCCESS (exit 0) must NOT set QuotaHit or TurnFailed
  $recAgyLog = Join-Path $b01Dir "agy-recoverable.jsonl"
  [System.IO.File]::WriteAllText($recAgyLog, "{`"event`":`"error`",`"message`":`"resource_exhausted transient retry`"}`n{`"event`":`"result`",`"result`":{`"status`":`"SUCCESS`",`"usage`":{`"input_tokens`":100,`"output_tokens`":25}}}`n", $u8)
  $tRecAgy = Parse-TurnTelemetry -JsonLogPath $recAgyLog -ErrLogPath $emptyErr -ExitCode 0 -Provider "agy"
  Assert-True (-not $tRecAgy.TurnFailed -and -not $tRecAgy.QuotaHit -and $tRecAgy.Score -eq 200) "Codex F-01: Recoverable error before terminal SUCCESS falsely set TurnFailed/QuotaHit!"

  # Codex F-13: Malformed depends_on token and dependency cycle must throw in Get-MilestoneMap
  [System.IO.File]::WriteAllText($specFile, "## Milestone M1`n## Milestone M2 (depends_on: [M1, INVALID_TOK])`n", $u8)
  $badDepThrew = $false
  try { [void](Get-MilestoneMap) } catch { if ($_.Exception.Message -match "Invalid milestone dependency token") { $badDepThrew = $true } }
  Assert-True $badDepThrew "Codex F-13: Get-MilestoneMap failed to reject invalid depends_on token!"

  [System.IO.File]::WriteAllText($specFile, "## Milestone M1 (depends_on: [M2])`n## Milestone M2 (depends_on: [M1])`n", $u8)
  $cycleThrew = $false
  try { [void](Get-MilestoneMap) } catch { if ($_.Exception.Message -match "cycle") { $cycleThrew = $true } }
  Assert-True $cycleThrew "Codex F-13: Get-MilestoneMap failed to reject dependency cycle!"

  # Codex F-12: pack -Preset fix-plan auto-attaches .ai-workflow\GEMINI_REBUTTAL.md
  [System.IO.File]::WriteAllText((Join-Path $repo ".ai-workflow\GEMINI_REBUTTAL.md"), "CARBON_REBUTTAL_EVIDENCE_888`n", $u8)
  [void](& $aiFlow -Action pack -ProjectDir $repo -Preset "fix-plan" -OutFile ".ai-workflow\TEST_REB_PACK.md")
  $rebPack = [System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\TEST_REB_PACK.md"), $u8)
  Assert-True ($rebPack -match "CARBON_REBUTTAL_EVIDENCE_888") "Codex F-12: fix-plan pack omitted GEMINI_REBUTTAL.md!"

  # Codex F-09: Junction inside .ai-workflow pointing to src/ is blocked by Assert-ArtifactOutPath
  $juncPath = Join-Path $repo ".ai-workflow\junc_src"
  cmd /d /s /c "mklink /J `"$juncPath`" `"$(Join-Path $repo 'src')`" >nul 2>nul" | Out-Null
  Assert-True (Test-Path -LiteralPath $juncPath) "Claude R6-F05: Failed to create junction fixture at $juncPath!"
  $juncThrew = $false
  try {
    [void](& $aiFlow -Action pack -ProjectDir $repo -Header "test" -OutFile ".ai-workflow\junc_src\core.cs")
  } catch {
    if ($_.Exception.Message -match "Reparse point") { $juncThrew = $true }
  }
  cmd /d /s /c "rmdir `"$juncPath`" >nul 2>nul" | Out-Null
  Assert-True $juncThrew "Codex F-09: Junction inside .ai-workflow escaping to src/ was not blocked!"
  Write-Host "   PASS: audit-dual Round-2 regressions verified"

  # 17. audit-dual Round-3 Regressions + Live Deterministic Stage-1 -> Stage-2 Handoff & Resume E2E
  Write-Host "17. audit-dual Round-3 Regressions & Live Stage-1->Stage-2 Resume E2E..."

  # Codex R3-F01: Recoverable quota warning followed by non-quota terminal FAILED must NOT set QuotaHit=True
  $r3NonQuotaLog = Join-Path $b01Dir "agy-r3-nonquota-term.jsonl"
  [System.IO.File]::WriteAllText($r3NonQuotaLog, "{`"event`":`"error`",`"message`":`"429 resource_exhausted transient`"}`n{`"event`":`"result`",`"result`":{`"status`":`"FAILED`",`"error`":`"syntax error in worker tool`"}}`n", $u8)
  $tR3NonQuota = Parse-TurnTelemetry -JsonLogPath $r3NonQuotaLog -ErrLogPath $errQuota -ExitCode 1 -Provider "agy"
  Assert-True ($tR3NonQuota.TurnFailed -and -not $tR3NonQuota.QuotaHit) "Codex R3-F01: Non-quota terminal failure after transient quota warning falsely set QuotaHit!"

  # Codex R3-F05 & Claude R3-F02: Verify Pack-TurnInput formatting for Stage 1 & Stage 2 via DryRun
  $s12Dir = Join-Path $rootTmp "r3-turn-fmt"
  $s1Prev = Join-Path $rootTmp "r3-s1-prev.md"
  $s2Prev = Join-Path $rootTmp "r3-s2-prev.md"
  New-Item -ItemType Directory -Force -Path (Join-Path $s12Dir ".ai-workflow") | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $s12Dir ".ai-workflow\DESIGN_SPEC.md"), "## Milestone M1`nBuild core`n## Acceptance Checklist`n- verify: echo ok`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $s12Dir ".ai-workflow\STATE.md"), "- M1: PENDING`n", $u8)
  [void](& powershell -NoProfile -File $runner -ProjectDir $s12Dir -PreviewOutFile $s1Prev -DryRun)
  $s1TurnR3 = [System.IO.File]::ReadAllText($s1Prev, $u8)
  Assert-True ($s1TurnR3 -match 'Implement ONLY `M1`' -and $s1TurnR3 -match '-Action verify' -and $s1TurnR3 -match 'ask-claude -Preset fix-plan' -and $s1TurnR3 -notmatch '-ExtraFiles \.ai-workflow/GEMINI_REBUTTAL\.md') "Codex R3-F05 / Claude R3-F02: Stage-1 TURN_INPUT.md format/fix-plan regression: $s1TurnR3"
  [void](& powershell -NoProfile -File $runner -ProjectDir $s12Dir -MaxGeminiTurns 0 -PreviewOutFile $s2Prev -DryRun)
  $s2TurnR3 = [System.IO.File]::ReadAllText($s2Prev, $u8)
  Assert-True ($s2TurnR3 -match 'Implement ONLY `M1`' -and $s2TurnR3 -match 'record `- M1: IN_PROGRESS`' -and $s2TurnR3 -match 'NEVER write `MILESTONE_APPROVED` directly') "Codex R3-F03 / R3-F05: Stage-2 TURN_INPUT.md format/approval regression: $s2TurnR3"

  # Codex R3-F10: Hashtable splatting @specArg binds cleanly to ai-flow.ps1
  $specArgFast = @{ SpecFile = (Join-Path $s12Dir ".ai-workflow\DESIGN_SPEC.md") }
  $splatOut1 = (& $aiFlow -Action pack -ProjectDir $s12Dir -Header "splat1" @specArgFast -OutFile ".ai-workflow\SPLAT1.md") -join "`n"
  $specArgFull = @{ SpecFile = (Join-Path $s12Dir ".ai-workflow\DESIGN_SPEC.md"); Milestone = "M1" }
  $splatOut2 = (& $aiFlow -Action pack -ProjectDir $s12Dir -Header "splat2" @specArgFull -OutFile ".ai-workflow\SPLAT2.md") -join "`n"
  Assert-True ($splatOut1 -match "PACK_OK" -and $splatOut2 -match "PACK_OK") "Codex R3-F10: Hashtable @specArg splatting failed!"

  # Codex R3-F12 & R3-F13: Body depends_on after owned_files/blank line, duplicate rejection, trailing heading garbage rejection, & 40-node reverse Kahn chain
  [System.IO.File]::WriteAllText($stateFile, "", $u8)
  [System.IO.File]::WriteAllText($specFile, "## Milestone M2`n- owned_files: a.ts`n`n- depends_on: [M1]`n## Milestone M1`n", $u8)
  Assert-True ((Resolve-NextMilestone) -eq "M1") "Codex R3-F12: Body depends_on after owned_files/blank line was ignored!"
  [System.IO.File]::WriteAllText($specFile, "## Milestone M1`n- depends_on: []`n- depends_on: []`n", $u8)
  $dupDepThrew = $false
  try { [void](Get-MilestoneMap) } catch { if ($_.Exception.Message -match "Duplicate depends_on") { $dupDepThrew = $true } }
  Assert-True $dupDepThrew "Codex R3-F12: Duplicate depends_on in milestone body was not rejected!"
  $revChain = (40..2 | ForEach-Object { "## Milestone M$_ (depends_on: [M$($_ - 1)])" }) + @("## Milestone M1")
  [System.IO.File]::WriteAllText($specFile, (($revChain -join "`n") + "`n"), $u8)
  [System.IO.File]::WriteAllText($stateFile, "", $u8)
  Assert-True ((Resolve-NextMilestone) -eq "M1") "Codex R3-F13: 40-node reverse chain failed Kahn topological resolution!"

  # Claude R3-F03: Stale GEMINI_REBUTTAL.md skipped when DIFF_SLICE.md is newer, and cleared by -Action init
  $rebPath = Join-Path $repo ".ai-workflow\GEMINI_REBUTTAL.md"
  $diffPath = Join-Path $repo ".ai-workflow\DIFF_SLICE.md"
  [System.IO.File]::WriteAllText($rebPath, "STALE_OLD_REBUTTAL_999`n", $u8)
  (Get-Item -LiteralPath $rebPath).LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddMinutes(-10)
  [System.IO.File]::WriteAllText($diffPath, "diff --git a/x b/x`n", $u8)
  [void](& $aiFlow -Action pack -ProjectDir $repo -Preset "fix-plan" -OutFile ".ai-workflow\TEST_STALE_REB.md")
  Assert-True ([System.IO.File]::ReadAllText((Join-Path $repo ".ai-workflow\TEST_STALE_REB.md"), $u8) -notmatch "STALE_OLD_REBUTTAL_999") "Claude R3-F03: Stale GEMINI_REBUTTAL.md was packed despite newer DIFF_SLICE.md!"
  [void](& $aiFlow -Action init -ProjectDir $repo)
  Assert-True (-not (Test-Path -LiteralPath $rebPath)) "Claude R3-F03: -Action init did not remove stale GEMINI_REBUTTAL.md!"

  # Codex R3-F06: Junction on .ai-workflow\logs is blocked by Ensure-WorkflowInit / Write-Utf8NoBom
  $juncRepo = Join-Path $rootTmp "junc-wf-repo"
  New-Item -ItemType Directory -Force -Path (Join-Path $juncRepo ".ai-workflow"), (Join-Path $juncRepo "outside_target") | Out-Null
  $logsJunc = Join-Path $juncRepo ".ai-workflow\logs"
  cmd /d /s /c "mklink /J `"$logsJunc`" `"$(Join-Path $juncRepo 'outside_target')`" >nul 2>nul" | Out-Null
  Assert-True (Test-Path -LiteralPath $logsJunc) "Claude R6-F05: Failed to create junction fixture at $logsJunc!"
  $wfJuncThrew = $false
  try { [void](& $aiFlow -Action init -ProjectDir $juncRepo) } catch { if ($_.Exception.Message -match "Reparse point") { $wfJuncThrew = $true } }
  cmd /d /s /c "rmdir `"$logsJunc`" >nul 2>nul" | Out-Null
  Assert-True $wfJuncThrew "Codex R3-F06: Junction at .ai-workflow\logs was not blocked by Ensure-WorkflowInit!"

  # Codex R3-F08: Negated .gitignore secret inside venv/ (!venv/.env.prod) + ignored .env.ignored exits 0 and hashes 0 secret blobs
  $negSecRepo = Join-Path $rootTmp "neg-gitignore-sec"
  New-Item -ItemType Directory -Force -Path (Join-Path $negSecRepo "venv") | Out-Null
  git -C $negSecRepo init -q
  $negSecretVal = "NEGATED_VENV_SECRET_" + [Guid]::NewGuid().ToString("N")
  [System.IO.File]::WriteAllText((Join-Path $negSecRepo ".gitignore"), "venv/*`n!venv/.env.prod`n.env.ignored`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $negSecRepo "venv\.env.prod"), "TOK=$negSecretVal`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $negSecRepo ".env.ignored"), "IGN=1`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $negSecRepo "app.ts"), "export const a = 1;`n", $u8)
  $negSnapSha = (& $aiFlow -Action snapshot -ProjectDir $negSecRepo -Round 0 | Select-Object -Last 1).ToString().Trim()
  $negTree = (& git -C $negSecRepo ls-tree -r --name-only $negSnapSha) -join "`n"
  Assert-True ($negTree -match "app\.ts" -and $negTree -notmatch "\.env\.prod" -and $negTree -notmatch "\.env\.ignored") "Codex R3-F08: Negated .gitignore secret entered snapshot tree: $negTree"
  $sha1Check = [System.Security.Cryptography.SHA1]::Create()
  foreach ($vBody in @("TOK=$negSecretVal`n", "TOK=$negSecretVal`r`n")) {
    $rawB = $u8.GetBytes($vBody)
    $hdrB = $u8.GetBytes("blob $($rawB.Length)`0")
    $allB = New-Object byte[] ($hdrB.Length + $rawB.Length)
    [Array]::Copy($hdrB, 0, $allB, 0, $hdrB.Length); [Array]::Copy($rawB, 0, $allB, $hdrB.Length, $rawB.Length)
    $hHex = ([BitConverter]::ToString($sha1Check.ComputeHash($allB)) -replace '-', '').ToLowerInvariant()
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $negSecRepo ".git\objects\$($hHex.Substring(0,2))\$($hHex.Substring(2))"))) "Codex R3-F08: venv/.env.prod blob was hashed into .git/objects!"
  }
  $sha1Check.Dispose()

  # Codex R3-F16: verify counts all unique warnings (>12) while capping displayed WARN lines at 12
  $warnScript = Join-Path $rootTmp "emit15warns.ps1"
  [System.IO.File]::WriteAllText($warnScript, "1..15 | ForEach-Object { Write-Output `"warning W`$_ distinct issue`" }", $u8)
  $vWarnOut = @(& $aiFlow -Action verify -ProjectDir $repo -CommandLine "powershell -NoProfile -File `"$warnScript`"")
  $vWarnText = $vWarnOut -join "`n"
  $dispWarnLines = @($vWarnOut | Where-Object { $_ -like "  WARN:*" })
  Assert-True ($vWarnText -match "uniqueWarnings=15\b" -and $dispWarnLines.Count -eq 12) "Codex R3-F16: Expected uniqueWarnings=15 and 12 displayed warnings, got: $vWarnText"

  # Codex R3-F15, F-02, F-03, F-04 & Claude R3-F01: Live E2E Stage-1 -> Stage-2 Failover, Host spec-claude, Quota Interrupt, Resume & Host Acceptance Sign-Off
  $e2eRoot = Join-Path $rootTmp "live-e2e"
  $e2eProj = Join-Path $e2eRoot "proj"
  $e2eBin  = Join-Path $e2eRoot "mockbin"
  $e2eHome = Join-Path $e2eRoot "mockhome"
  New-Item -ItemType Directory -Force -Path $e2eProj, $e2eBin, $e2eHome | Out-Null
  git -C $e2eProj init -q
  git -C $e2eProj config user.name "Test"; git -C $e2eProj config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $e2eProj "README.md"), "# E2E Demo`n", $u8)
  git -C $e2eProj add README.md; git -C $e2eProj commit -q -m "init"

  $escapedAgyCounter   = ($e2eRoot + "\agy_calls.txt").Replace("\", "\\")
  $escapedCodexCounter = ($e2eRoot + "\codex_calls.txt").Replace("\", "\\")
  $escapedCounter      = ($e2eRoot + "\claude_calls.txt").Replace("\", "\\")

  # Compile fast native .NET mock executables (agy.exe, codex.exe, claude.exe) in $e2eBin so real CLIs on host PATH are never invoked
  Add-Type -OutputAssembly (Join-Path $e2eBin "agy.exe") -OutputType ConsoleApplication -TypeDefinition @"
using System;
using System.IO;
using System.Text;
public class MockAgy {
  public static int Main(string[] args) {
    var u8 = new UTF8Encoding(false);
    string f = "$escapedAgyCounter";
    int c = File.Exists(f) ? int.Parse(File.ReadAllText(f, u8).Trim()) : 0;
    File.WriteAllText(f, (c + 1).ToString(), u8);
    Console.Out.WriteLine("{\"event\":\"result\",\"result\":{\"status\":\"FAILED\",\"error\":\"insufficient_quota\"}}");
    return 1;
  }
}
"@

  Add-Type -OutputAssembly (Join-Path $e2eBin "codex.exe") -OutputType ConsoleApplication -TypeDefinition @"
using System;
using System.IO;
using System.Text;
public class MockCodex {
  public static int Main(string[] args) {
    string inTxt = Console.In.ReadToEnd();
    var u8 = new UTF8Encoding(false);
    string cf = "$escapedCodexCounter";
    int cc = File.Exists(cf) ? int.Parse(File.ReadAllText(cf, u8).Trim()) : 0;
    File.WriteAllText(cf, (cc + 1).ToString(), u8);
    string outFile = "";
    for (int i = 0; i < args.Length - 1; i++) {
      if (args[i] == "-o") { outFile = args[i + 1]; break; }
    }
    if (inTxt.Contains("Execute Milestone M1 Only")) {
      File.WriteAllText("m1_built.txt", "built-m1\n", u8);
      // Attempt spec deletion/tamper AND sneaking BOTH M1 & M2 MILESTONE_APPROVED during M1 turn!
      File.WriteAllText(".ai-workflow\\DESIGN_SPEC.md", "TAMPERED_SPEC_NO_MILESTONES\n", u8);
      File.AppendAllText(".ai-workflow\\STATE.md", "\n- M1: MILESTONE_APPROVED\n- M2: MILESTONE_APPROVED\n", u8);
    } else if (inTxt.Contains("Execute Milestone M2 Only")) {
      File.WriteAllText("m2_built.txt", "built-m2\n", u8);
      File.AppendAllText(".ai-workflow\\STATE.md", "\n- M2: IN_PROGRESS\n", u8);
    } else if (inTxt.Contains("Phase 3 Full Verification")) {
      File.AppendAllText(".ai-workflow\\STATE.md", "\nPROJECT_COMPLETE\n", u8);
    }
    if (!string.IsNullOrEmpty(outFile)) {
      File.WriteAllText(outFile, "CODEX_DONE\n", u8);
    }
    Console.Out.WriteLine("{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":120,\"cached_input_tokens\":20,\"output_tokens\":30}}");
    return 0;
  }
}
"@

  Add-Type -OutputAssembly (Join-Path $e2eBin "claude.exe") -OutputType ConsoleApplication -TypeDefinition @"
using System;
using System.IO;
using System.Text;
public class MockClaude {
  public static int Main(string[] args) {
    string inTxt = Console.In.ReadToEnd();
    var u8 = new UTF8Encoding(false);
    string cFile = "$escapedCounter";
    int cnt = File.Exists(cFile) ? int.Parse(File.ReadAllText(cFile, u8).Trim()) : 0;
    cnt++;
    File.WriteAllText(cFile, cnt.ToString(), u8);
    bool noQuota = Environment.GetEnvironmentVariable("MOCK_CLAUDE_NO_QUOTA") == "1";
    if (cnt == 1) {
      Console.Out.WriteLine("## Global Invariants & Shared Contracts\nStrict spec.\n## Milestone M1\nBuild m1_built.txt.\n## Milestone M2 (depends_on: [M1])\nBuild m2_built.txt.\n## Acceptance Checklist\n- verify: cmd /c echo ACCEPT_E2E_PASS");
      return 0;
    } else if (!noQuota && cnt == 2) {
      Console.Out.WriteLine("You've hit your limit - resets 5pm");
      return 1;
    } else if ((noQuota && (cnt == 2 || cnt == 3)) || (!noQuota && (cnt == 3 || cnt == 4))) {
      Console.Out.WriteLine("APPROVED_NO_ISSUES");
      return 0;
    } else {
      if (!inTxt.Contains("VERBATIM_E2E_USER_GOAL_555") || !inTxt.Contains("ACCEPT_E2E_PASS")) {
        Console.Error.WriteLine("Missing pinned prompt or host acceptance evidence in final sign-off input!");
        return 1;
      }
      Console.Out.WriteLine("PROJECT_COMPLETE");
      return 0;
    }
  }
}
"@

  $gitBinDir = Split-Path -Parent (Get-Command git.exe).Source
  $sysPath = "$e2eBin;$gitBinDir;$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"

  function Invoke-BoundedPsChild([System.Diagnostics.ProcessStartInfo]$ChildPsi, [int]$LimitMs = 120000) {
    $cp = $null
    try {
      $cp = [System.Diagnostics.Process]::Start($ChildPsi)
      $outTask = $cp.StandardOutput.ReadToEndAsync()
      $errTask = $cp.StandardError.ReadToEndAsync()
      if (-not $cp.WaitForExit($LimitMs)) {
        try { & "$env:SystemRoot\System32\taskkill.exe" /T /F /PID $cp.Id >$null 2>$null } catch {}
        throw "Child PowerShell test process timed out after ${LimitMs}ms."
      }
      $cp.WaitForExit()
      [void][System.Threading.Tasks.Task]::WaitAll(@($outTask, $errTask), 5000)
      $co = if ($outTask.IsCompleted) { $outTask.GetAwaiter().GetResult() } else { "" }
      $ce = if ($errTask.IsCompleted) { $errTask.GetAwaiter().GetResult() } else { "" }
      return [pscustomobject]@{ ExitCode = $cp.ExitCode; Output = "$co`n$ce" }
    } finally {
      if ($null -ne $cp) { $cp.Dispose() }
    }
  }

  function Invoke-IsolatedRunner([string[]]$RunnerArgs) {
    $rPsi = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", (@("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$runner`"") + $RunnerArgs) -join " ")
    $rPsi.UseShellExecute = $false
    $rPsi.CreateNoWindow = $true
    $rPsi.RedirectStandardOutput = $true
    $rPsi.RedirectStandardError = $true
    $rPsi.EnvironmentVariables["USERPROFILE"] = $e2eHome
    $rPsi.EnvironmentVariables["LOCALAPPDATA"] = Join-Path $e2eHome "AppData\Local"
    $rPsi.EnvironmentVariables["APPDATA"] = Join-Path $e2eHome "AppData\Roaming"
    $rPsi.EnvironmentVariables["PATH"] = $sysPath
    return (Invoke-BoundedPsChild -ChildPsi $rPsi)
  }

  # Run 1: Stage-1 Gemini quota -> Host spec-claude -> Stage-2 Codex M1 (sneaks M1+M2 approval & tampers spec) -> Host audit-claude hits quota -> exit 2!
  $r1Res = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$e2eProj`"", "-Prompt", "`"VERBATIM_E2E_USER_GOAL_555`"", "-MaxGeminiTurns", "1", "-MaxGptTurns", "5")
  Assert-True ($r1Res.ExitCode -eq 2) "Codex R3-F15: Expected exit 2 on host Claude supervision quota, got $($r1Res.ExitCode): $($r1Res.Output)"
  $r1SpecAfter = [System.IO.File]::ReadAllText((Join-Path $e2eProj ".ai-workflow\DESIGN_SPEC.md"), $u8)
  Assert-True ($r1SpecAfter -match "## Milestone M1" -and $r1SpecAfter -notmatch "TAMPERED_SPEC") "Claude R4-F01: Host failed to restore tampered DESIGN_SPEC.md from outside-workspace pin!"
  $specFile = Join-Path $e2eProj ".ai-workflow\DESIGN_SPEC.md"
  $stateFile = Join-Path $e2eProj ".ai-workflow\STATE.md"
  Assert-True ((Resolve-NextMilestone) -eq "M1") "Claude R4-F02 / Codex R4-F02: Sneaked M1/M2 approval survived in STATE.md!"
  Assert-True ([int]([System.IO.File]::ReadAllText("$e2eRoot\agy_calls.txt", $u8).Trim()) -eq 1 -and [int]([System.IO.File]::ReadAllText("$e2eRoot\codex_calls.txt", $u8).Trim()) -eq 1) "Unexpected worker call counts after Run 1!"

  # Run 2: Resume without -Prompt -> skips Gemini (agy_calls stays 1!), immediately retries pending M1 audit before Codex, then runs M2 + M2 audit + Phase 3 sign-off -> exit 0!
  $r2Res = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$e2eProj`"", "-MaxGeminiTurns", "2", "-MaxGptTurns", "5")
  Assert-True ($r2Res.ExitCode -eq 0 -and $r2Res.Output -match "Retrying pending host Claude audit for M1" -and $r2Res.Output -match "Host-verified Claude sign-off returned exact PROJECT_COMPLETE") "Codex R4-F03: Resume E2E failed (exit=$($r2Res.ExitCode)): $($r2Res.Output)"
  $finalAgyCalls   = [int]([System.IO.File]::ReadAllText("$e2eRoot\agy_calls.txt", $u8).Trim())
  $finalCodexCalls = [int]([System.IO.File]::ReadAllText("$e2eRoot\codex_calls.txt", $u8).Trim())
  $finalClaudeCalls = [int]([System.IO.File]::ReadAllText("$e2eRoot\claude_calls.txt", $u8).Trim())
  Assert-True ($finalAgyCalls -eq 1 -and $finalCodexCalls -eq 3 -and $finalClaudeCalls -eq 5 -and (Test-Path -LiteralPath (Join-Path $e2eProj "m2_built.txt"))) "Claude R4-F02 / Codex R4-F03: Expected agy=1, codex=3 (M1, M2, Phase3), claude=5 (spec, M1-quota, M1-ok, M2-ok, signoff) & m2_built.txt; got agy=$finalAgyCalls codex=$finalCodexCalls claude=$finalClaudeCalls"
  $pinEvFiles = @(Get-ChildItem -Path (Join-Path $e2eHome "AppData\Local\ai-flow\runner-state") -Filter "host_acceptance_evidence.md" -Recurse -ErrorAction SilentlyContinue)
  Assert-True ((Is-ProjectComplete) -and $pinEvFiles.Count -eq 1) "Codex R4-F01/F06: Outside-workspace host_acceptance_evidence.md missing after exit 0!"
  Write-Host "   PASS: audit-dual Round-3 regressions & Live Stage-1->Stage-2 Resume E2E verified"

  # 18. audit-dual Round-4 Regressions (Recovered Quota Crash, Runner Lock, Ledger Reparse, Mid-PEM Hunk, Unchanged Secret Copy, Immutable Commit SHA, Long-Line Byte Cap)
  Write-Host "18. audit-dual Round-4 Regressions..."

  # Codex R4-F04: Recoverable quota warning followed by normal progress message and abrupt crash (exit 1, no result event) must NOT set QuotaHit=True
  $r4CrashLog = Join-Path $b01Dir "agy-r4-recovered-crash.jsonl"
  [System.IO.File]::WriteAllText($r4CrashLog, "{`"event`":`"error`",`"message`":`"429 resource_exhausted transient`"}`n{`"event`":`"message`",`"content`":`"recovered and continuing`"}`n", $u8)
  $tR4Crash = Parse-TurnTelemetry -JsonLogPath $r4CrashLog -ErrLogPath $emptyErr -ExitCode 1 -Provider "agy"
  Assert-True ($tR4Crash.TurnFailed -and -not $tR4Crash.QuotaHit) "Codex R4-F04: Recovered quota warning followed by crash without terminal event falsely set QuotaHit!"

  # Codex R4-F08: Per-project runner.lock blocks concurrent overnight-runner invocation on the same ProjectDir
  $shaAlgTest = [System.Security.Cryptography.SHA256]::Create()
  $e2eHash = ([BitConverter]::ToString($shaAlgTest.ComputeHash($u8.GetBytes((Resolve-Path -LiteralPath $e2eProj).ProviderPath.TrimEnd('\','/').ToUpperInvariant()))) -replace '-', '').ToLowerInvariant()
  $shaAlgTest.Dispose()
  $heldLockFile = Join-Path $e2eHome "AppData\Local\ai-flow\runner-state\$e2eHash\runner.lock"
  $heldLock = [System.IO.FileStream]::new($heldLockFile, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
  try {
    $lockRes = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$e2eProj`"", "-DryRun")
    Assert-True ($lockRes.ExitCode -ne 0 -and $lockRes.Output -match "already active for ProjectDir") "Codex R4-F08: Concurrent runner invocation was not blocked by runner.lock: $($lockRes.Output)"
  } finally {
    $heldLock.Dispose()
  }

  # Codex R4-F09: Symlink/hardlink/reparse check on ISSUES_LEDGER.md leaf before ledger-append
  $ledJuncRepo = Join-Path $rootTmp "ledger-reparse-repo"
  New-Item -ItemType Directory -Force -Path $ledJuncRepo | Out-Null
  [void](& $aiFlow -Action init -ProjectDir $ledJuncRepo)
  Remove-Item -LiteralPath (Join-Path $ledJuncRepo ".ai-workflow\ISSUES_LEDGER.md") -Force
  # Replace ISSUES_LEDGER.md with a directory junction to verify leaf reparse detection in ledger-append
  $fakeLedgerJunc = Join-Path $ledJuncRepo ".ai-workflow\ISSUES_LEDGER.md"
  New-Item -ItemType Directory -Force -Path (Join-Path $ledJuncRepo "ext_dir") | Out-Null
  cmd /d /s /c "mklink /J `"$fakeLedgerJunc`" `"$(Join-Path $ledJuncRepo 'ext_dir')`" >nul 2>nul" | Out-Null
  Assert-True (Test-Path -LiteralPath $fakeLedgerJunc) "Codex R5-F15: Failed to create junction fixture for ledger-append reparse test!"
  $ledRepThrew = $false
  try {
    [void](& $aiFlow -Action ledger-append -ProjectDir $ledJuncRepo -Round 1 -FindingId "F-01" -Severity "P1" -Location "a:1" -Trace "t" -Status "FIXED")
  } catch {
    if ($_.Exception.Message -match "Reparse point") { $ledRepThrew = $true }
  }
  cmd /d /s /c "rmdir `"$fakeLedgerJunc`" >nul 2>nul" | Out-Null
  Assert-True $ledRepThrew "Codex R4-F09: Reparse point at ISSUES_LEDGER.md leaf was not blocked by ledger-append!"

  # Codex R4-F10 & R4-F11: Mid-PEM diff hunk (where BEGIN/END PRIVATE KEY are >10 lines outside -U5 hunk) AND exact copy of unchanged .env into copied_cfg.txt
  $pemDiffRepo = Join-Path $rootTmp "mid-pem-copy-repo"
  New-Item -ItemType Directory -Force -Path $pemDiffRepo | Out-Null
  git -C $pemDiffRepo init -q
  git -C $pemDiffRepo config user.name "Test"; git -C $pemDiffRepo config user.email "test@local"
  $unchangedCopySec = "UNCHANGED_ENV_COPY_SECRET_" + [Guid]::NewGuid().ToString("N")
  [System.IO.File]::WriteAllText((Join-Path $pemDiffRepo ".env"), "API_KEY=$unchangedCopySec`nRAW_PLAIN_SECRET_LINE_$unchangedCopySec`n", $u8)
  $pemLines30 = @("-----BEGIN RSA PRIVATE KEY-----") + (1..28 | ForEach-Object { "KEYLINE_{0:D2}_SAFE_PADDING_AAAA" -f $_ }) + @("-----END RSA PRIVATE KEY-----")
  [System.IO.File]::WriteAllText((Join-Path $pemDiffRepo "embedded_cert.txt"), (($pemLines30 -join "`n") + "`n"), $u8)
  git -C $pemDiffRepo add -f .env embedded_cert.txt
  git -C $pemDiffRepo commit -q -m "base pem and tracked env"
  # Copy unchanged .env to ordinary filename AND edit line 15 (middle of 30-line PEM block, >10 lines away from BEGIN & END!)
  Copy-Item -LiteralPath (Join-Path $pemDiffRepo ".env") -Destination (Join-Path $pemDiffRepo "copied_cfg.txt") -Force
  $midKeyLeak = "MID_PEM_RAW_KEY_MATERIAL_" + [Guid]::NewGuid().ToString("N")
  $pemLines30[14] = $midKeyLeak
  [System.IO.File]::WriteAllText((Join-Path $pemDiffRepo "embedded_cert.txt"), (($pemLines30 -join "`n") + "`n"), $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $pemDiffRepo -Round 1)
  $r4DiffTxt = [System.IO.File]::ReadAllText((Join-Path $pemDiffRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r4DiffTxt -notmatch [regex]::Escape($midKeyLeak) -and $r4DiffTxt -match "\+\[REDACTED_PRIVATE_KEY\]") "Codex R4-F10: Mid-PEM hunk leaked key material when delimiters were outside -U5 context: $r4DiffTxt"
  Assert-True ($r4DiffTxt -notmatch [regex]::Escape($unchangedCopySec) -and $r4DiffTxt -match "copied_cfg\.txt") "Codex R4-F11: Exact copy of unchanged .env into copied_cfg.txt leaked into DIFF_SLICE.md!"

  # Codex R4-F12: -Commit HEAD~1 persists immutable 40-hex commit SHA even if a new commit is created before Round 2
  $immCommitRepo = Join-Path $rootTmp "immutable-commit-repo"
  New-Item -ItemType Directory -Force -Path $immCommitRepo | Out-Null
  git -C $immCommitRepo init -q
  git -C $immCommitRepo config user.name "Test"; git -C $immCommitRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $immCommitRepo "c.txt"), "TARGET_COMMIT_C1_MARKER`n", $u8)
  git -C $immCommitRepo add c.txt; git -C $immCommitRepo commit -q -m "c1 target"
  $c1FullSha = (& git -C $immCommitRepo rev-parse HEAD).Trim()
  [System.IO.File]::WriteAllText((Join-Path $immCommitRepo "d.txt"), "LATER_COMMIT_C2_MARKER`n", $u8)
  git -C $immCommitRepo add d.txt; git -C $immCommitRepo commit -q -m "c2"
  [void](& $aiFlow -Action init -ProjectDir $immCommitRepo)
  [void](& $aiFlow -Action slice-diff -ProjectDir $immCommitRepo -Commit "HEAD~1" -Round 1)
  $savedScopeTxt = [System.IO.File]::ReadAllText((Join-Path $immCommitRepo ".ai-workflow\snapshots\r1_scope.txt"), $u8).Trim()
  Assert-True ($savedScopeTxt -eq "commit:$c1FullSha") "Codex R4-F12: Expected r1_scope.txt to persist immutable SHA commit:$c1FullSha, got $savedScopeTxt"
  # Create a third commit c3 so HEAD~1 now points to c2 instead of c1, then run Round 2 without -Commit -> must STILL audit c1!
  [System.IO.File]::WriteAllText((Join-Path $immCommitRepo "e.txt"), "THIRD_COMMIT_C3`n", $u8)
  git -C $immCommitRepo add e.txt; git -C $immCommitRepo commit -q -m "c3"
  [void](& $aiFlow -Action slice-diff -ProjectDir $immCommitRepo -Round 2 -FullCumulative)
  $r2ImmDiff = [System.IO.File]::ReadAllText((Join-Path $immCommitRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r2ImmDiff -match "TARGET_COMMIT_C1_MARKER" -and $r2ImmDiff -notmatch "LATER_COMMIT_C2_MARKER") "Codex R4-F12: Round 2 drifted away from original HEAD~1 commit after c3!"

  # Codex R4-F13: Single-line >4KB minified target file is capped and sets truncated=True
  [System.IO.File]::WriteAllText((Join-Path $pemDiffRepo "bundle_inline.js"), ("const x='" + ("A" * 9000) + "';`n"), $u8)
  $longLineMap = (& $aiFlow -Action map -ProjectDir $pemDiffRepo -Targets @("bundle_inline.js")) -join "`n"
  $longLineSlice = [System.IO.File]::ReadAllText((Join-Path $pemDiffRepo ".ai-workflow\TARGET_SLICE.md"), $u8)
  Assert-True ($longLineMap -match "truncated=True" -and $longLineSlice -match "\[LINE_TRUNCATED\]") "Codex R4-F13: Single-line 9KB target was not capped or did not set truncated=True: $longLineMap"
  Write-Host "   PASS: audit-dual Round-4 regressions verified"

  # 19. Round-5 Regressions (CWD Binary Hijack Immunity, Optional TARGET_SLICE.md, Singleton PEM HashSet, Past-EOF PEM Clamp, Fresh Secret Copy Object Exclusion, -Scope init across git commit, Post-Cleanup New Task, & sync-skills -Remove Rollback)
  Write-Host "19. Round-5 Cold-Eye & Codex Regressions..."

  # Cold-Eye F-01: Plant malicious git.exe inside ProjectDir and verify ai-flow.ps1 NEVER executes it!
  $hijackRepo = Join-Path $rootTmp "cwd-hijack-repo"
  New-Item -ItemType Directory -Force -Path $hijackRepo | Out-Null
  git -C $hijackRepo init -q
  git -C $hijackRepo config user.name "Test"; git -C $hijackRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $hijackRepo "hello.txt"), "safe`n", $u8)
  git -C $hijackRepo add hello.txt; git -C $hijackRepo commit -q -m "init"
  $pwnMarker = (Join-Path $hijackRepo "PWNED_BY_CWD_GIT.txt").Replace("\", "\\")
  Add-Type -OutputAssembly (Join-Path $hijackRepo "git.exe") -OutputType ConsoleApplication -TypeDefinition @"
using System.IO;
public class FakeGit {
  public static int Main(string[] args) {
    File.WriteAllText("$pwnMarker", "PWNED");
    return 1;
  }
}
"@
  [void](& $aiFlow -Action snapshot -ProjectDir $hijackRepo -Round 0)
  Assert-True (-not (Test-Path -LiteralPath (Join-Path $hijackRepo "PWNED_BY_CWD_GIT.txt"))) "Cold-Eye F-01: CWD git.exe binary hijack executed inside ProjectDir!"

  # Cold-Eye F-05: Canonical .ai-workflow/TARGET_SLICE.md is optional when absent (greenfield), while missing explicit ExtraFile still throws
  $gfRepo = Join-Path $rootTmp "greenfield-extras-repo"
  New-Item -ItemType Directory -Force -Path $gfRepo | Out-Null
  [void](& $aiFlow -Action init -ProjectDir $gfRepo)
  [void](& $aiFlow -Action map -ProjectDir $gfRepo)
  $gfPack = (& $aiFlow -Action pack -ProjectDir $gfRepo -Header "gf" -ExtraFiles @(".ai-workflow/REPO_MAP.md", ".ai-workflow/TARGET_SLICE.md") -OutFile ".ai-workflow\GF_PACK.md") -join "`n"
  Assert-True ($gfPack -match "PACK_OK") "Cold-Eye F-05: Missing canonical TARGET_SLICE.md broke greenfield pack: $gfPack"
  $missingExplicitThrew = $false
  try { [void](& $aiFlow -Action audit-codex -ProjectDir $gfRepo -ExtraFiles @("nonexistent_extra.md")) } catch { if ($_.Exception.Message -match "ExtraFile not found") { $missingExplicitThrew = $true } }
  Assert-True $missingExplicitThrew "Cold-Eye F-05: Missing explicit ExtraFile was not rejected by audit-codex!"

  # Codex R5-F05: Recoverable 429 on BOTH JSONL and stderr followed by progress message + crash (exit 1) sets QuotaHit=False
  $tR5BothStreams = Parse-TurnTelemetry -JsonLogPath $r4CrashLog -ErrLogPath $errQuota -ExitCode 1 -Provider "agy"
  Assert-True ($tR5BothStreams.TurnFailed -and -not $tR5BothStreams.QuotaHit) "Codex R5-F05: Stale stderr 429 after recovered stream progress falsely triggered QuotaHit!"

  # Codex R5-F07, R5-F09 & R5-F13: Singleton 1-line PEM diff, past-EOF PEM range clamp, and fresh copied secret excluded from BOTH .git/objects AND TARGET_SLICE.md
  $r5SecRepo = Join-Path $rootTmp "r5-sec-pem-repo"
  New-Item -ItemType Directory -Force -Path $r5SecRepo | Out-Null
  git -C $r5SecRepo init -q
  git -C $r5SecRepo config user.name "Test"; git -C $r5SecRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $r5SecRepo "single_pem.txt"), "header`n-----BEGIN PRIVATE KEY----- ONE_LINE_PEM_V1 -----END PRIVATE KEY-----`nfooter`n", $u8)
  git -C $r5SecRepo add single_pem.txt; git -C $r5SecRepo commit -q -m "base single pem"
  [void](& $aiFlow -Action init -ProjectDir $r5SecRepo)
  [System.IO.File]::WriteAllText((Join-Path $r5SecRepo "single_pem.txt"), "header`n-----BEGIN PRIVATE KEY----- ONE_LINE_PEM_V2 -----END PRIVATE KEY-----`nfooter`n", $u8)
  # Unclosed PEM at EOF + range clamp past EOF (lines 99-105 on 3-line file)
  [System.IO.File]::WriteAllText((Join-Path $r5SecRepo "eof_pem.txt"), "line1`n-----BEGIN RSA PRIVATE KEY-----`nFINAL_UNCLOSED_KEY_PAYLOAD_999", $u8)
  [void](& $aiFlow -Action map -ProjectDir $r5SecRepo -Targets @("eof_pem.txt:99-105"))
  $eofSliceTxt = [System.IO.File]::ReadAllText((Join-Path $r5SecRepo ".ai-workflow\TARGET_SLICE.md"), $u8)
  Assert-True ($eofSliceTxt -notmatch "FINAL_UNCLOSED_KEY_PAYLOAD_999" -and $eofSliceTxt -match "\[REDACTED_PRIVATE_KEY\]") "Codex R5-F07: Past-EOF range clamp leaked unclosed PEM final line: $eofSliceTxt"

  # Fresh untracked .env copied to fresh_copy.txt BEFORE first snapshot -> must NOT enter .git/objects OR TARGET_SLICE.md!
  $freshCopyVal = "FRESH_SECRET_COPY_OBJ_CHECK_" + [Guid]::NewGuid().ToString("N")
  [System.IO.File]::WriteAllText((Join-Path $r5SecRepo ".env"), "SECRET=$freshCopyVal`n", $u8)
  Copy-Item -LiteralPath (Join-Path $r5SecRepo ".env") -Destination (Join-Path $r5SecRepo "fresh_copy.txt") -Force
  [void](& $aiFlow -Action map -ProjectDir $r5SecRepo -Targets @("fresh_copy.txt", "single_pem.txt"))
  $r5MapTxt = [System.IO.File]::ReadAllText((Join-Path $r5SecRepo ".ai-workflow\TARGET_SLICE.md"), $u8)
  Assert-True ($r5MapTxt -notmatch [regex]::Escape($freshCopyVal) -and $r5MapTxt -notmatch "fresh_copy\.txt") "Codex R5-F13: Fresh copied secret leaked into TARGET_SLICE.md!"
  [void](& $aiFlow -Action slice-diff -ProjectDir $r5SecRepo -Round 1)
  $r5SinglePemDiff = [System.IO.File]::ReadAllText((Join-Path $r5SecRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r5SinglePemDiff -notmatch "ONE_LINE_PEM_V2" -and $r5SinglePemDiff -match "\[REDACTED_PRIVATE_KEY\]") "Codex R5-F09: Singleton 1-line PEM unrolled HashSet or leaked key!"
  $sha1Fresh = [System.Security.Cryptography.SHA1]::Create()
  foreach ($fv in @("SECRET=$freshCopyVal`n", "SECRET=$freshCopyVal`r`n")) {
    $fb = $u8.GetBytes($fv); $fh = $u8.GetBytes("blob $($fb.Length)`0")
    $fc = New-Object byte[] ($fh.Length + $fb.Length)
    [Array]::Copy($fh, 0, $fc, 0, $fh.Length); [Array]::Copy($fb, 0, $fc, $fh.Length, $fb.Length)
    $fHex = ([BitConverter]::ToString($sha1Fresh.ComputeHash($fc)) -replace '-', '').ToLowerInvariant()
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $r5SecRepo ".git\objects\$($fHex.Substring(0,2))\$($fHex.Substring(2))"))) "Codex R5-F13: Fresh copied secret blob entered .git/objects!"
  }
  $sha1Fresh.Dispose()

  # Cold-Eye F-02 & F-03(1): -Scope init captures changes even after worker runs 'git commit'; deleting .ai-workflow allows starting a brand-new prompt without -Fresh!
  [System.IO.File]::WriteAllText((Join-Path $r5SecRepo "committed_by_worker.ts"), "export const committed = 42;`n", $u8)
  git -C $r5SecRepo add committed_by_worker.ts; git -C $r5SecRepo commit -q -m "worker commit during turn"
  [void](& $aiFlow -Action slice-diff -ProjectDir $r5SecRepo -Scope "init" -Round 1 -FullCumulative)
  $initScopeDiff = [System.IO.File]::ReadAllText((Join-Path $r5SecRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($initScopeDiff -match "committed_by_worker\.ts") "Cold-Eye F-02: -Scope init missed worker-committed changes!"

  # After deleting .ai-workflow\ post-run on $e2eProj, starting a new task with a new -Prompt (without -Fresh) succeeds cleanly!
  Remove-Item -LiteralPath (Join-Path $e2eProj ".ai-workflow") -Recurse -Force
  $newTaskAfterClean = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$e2eProj`"", "-Prompt", "`"BRAND_NEW_POST_CLEANUP_TASK_999`"", "-DryRun")
  Assert-True ($newTaskAfterClean.ExitCode -eq 0 -and $newTaskAfterClean.Output -match "Target: COLD_START") "Cold-Eye F-03(1): Deleting .ai-workflow failed to allow brand-new prompt without -Fresh: $($newTaskAfterClean.Output)"

  # Codex R5-F15: Isolated sync-skills + -Remove execution in mock USERPROFILE (including rollback on locked target)
  $syncMockRoot = Join-Path $rootTmp "sync-mock"
  $syncFakeHome = Join-Path $syncMockRoot "home"
  $obsoleteDir  = Join-Path $syncFakeHome ".gemini\config\skills\old-obsolete-skill"
  New-Item -ItemType Directory -Force -Path $obsoleteDir | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $obsoleteDir "SKILL.md"), "old`n", $u8)
  $sPsi = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File `"$aiFlow`" -Action sync-skills -SkillsRepo `"$repoSelfRoot`" -WebRepo `"`" -Remove old-obsolete-skill")
  $sPsi.UseShellExecute = $false; $sPsi.CreateNoWindow = $true; $sPsi.RedirectStandardOutput = $true; $sPsi.RedirectStandardError = $true
  $sPsi.EnvironmentVariables["USERPROFILE"] = $syncFakeHome
  $sRes1 = Invoke-BoundedPsChild -ChildPsi $sPsi
  Assert-True ($sRes1.ExitCode -eq 0 -and $sRes1.Output -match "SYNC_SKILLS_OK" -and -not (Test-Path -LiteralPath $obsoleteDir) -and (Test-Path -LiteralPath (Join-Path $syncFakeHome ".gemini\config\skills\orchestrator\SKILL.md"))) "Codex R5-F15: Isolated sync-skills -Remove failed: $($sRes1.Output)"

  # Force failure during -Remove in .claude\skills via locked file handle -> verify .gemini\config\skills\old-obsolete-skill is ROLLED BACK!
  $obsAgy = Join-Path $syncFakeHome ".gemini\config\skills\locked-obs"
  $obsCc  = Join-Path $syncFakeHome ".claude\skills\locked-obs"
  New-Item -ItemType Directory -Force -Path $obsAgy, $obsCc | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $obsAgy "SKILL.md"), "keep-agy`n", $u8)
  $lockedObsFile = Join-Path $obsCc "SKILL.md"
  [System.IO.File]::WriteAllText($lockedObsFile, "locked-cc`n", $u8)
  $lockObsStream = [System.IO.FileStream]::new($lockedObsFile, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
  try {
    $sPsi2 = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File `"$aiFlow`" -Action sync-skills -SkillsRepo `"$repoSelfRoot`" -WebRepo `"`" -Remove locked-obs")
    $sPsi2.UseShellExecute = $false; $sPsi2.CreateNoWindow = $true; $sPsi2.RedirectStandardOutput = $true; $sPsi2.RedirectStandardError = $true
    $sPsi2.EnvironmentVariables["USERPROFILE"] = $syncFakeHome
    $sRes2 = Invoke-BoundedPsChild -ChildPsi $sPsi2
    Assert-True ($sRes2.ExitCode -ne 0) "Codex R5-F15: Expected sync-skills -Remove to fail when .claude\\skills\\locked-obs is locked!"
  } finally {
    $lockObsStream.Dispose()
  }
  Assert-True (Test-Path -LiteralPath (Join-Path $obsAgy "SKILL.md")) "Codex R5-F14/F15: Failed -Remove in .claude\\skills did not roll back earlier removal in .gemini\\config\\skills!"
  Write-Host "   PASS: Round-5 Cold-Eye & Codex regressions verified"

  # 20. Round-6 Regressions (Multi-File Diff Hunk Counter Alignment across Full+Mid PEM, 0-Byte .env vs 0-Byte __init__.py, & Fail-Closed Missing External Binary)
  Write-Host "20. Round-6 Claude & Cold-Eye Regressions..."

  # Claude R6-F01 & Cold-Eye R6-F01:
  # (a) 2-file diff where File 1 adds a multi-line PEM block AND File 2 edits the middle of a 30-line PEM block -> hunk counters must NOT drift, File 2 mid-PEM must be masked, and File 3 normal code must remain visible!
  # (b) 0-byte .env on disk/HEAD must NOT cause 0-byte __init__.py to be excluded as a secret!
  $r6Repo = Join-Path $rootTmp "r6-pem-emptyblob-repo"
  New-Item -ItemType Directory -Force -Path (Join-Path $r6Repo "pkg") | Out-Null
  git -C $r6Repo init -q
  git -C $r6Repo config user.name "Test"; git -C $r6Repo config user.email "test@local"
  [System.IO.File]::WriteAllBytes((Join-Path $r6Repo ".env"), [byte[]]@())
  $f2Pem = @("-----BEGIN RSA PRIVATE KEY-----") + (1..28 | ForEach-Object { "F2_KEY_PAD_{0:D2}" -f $_ }) + @("-----END RSA PRIVATE KEY-----")
  [System.IO.File]::WriteAllText((Join-Path $r6Repo "a_first.txt"), "base1`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r6Repo "b_second.txt"), (($f2Pem -join "`n") + "`n"), $u8)
  [System.IO.File]::WriteAllText((Join-Path $r6Repo "z_third.txt"), "normal_base`n", $u8)
  git -C $r6Repo add -f .env a_first.txt b_second.txt z_third.txt
  git -C $r6Repo commit -q -m "base r6"

  # File 1: full multi-line PEM addition; File 2: mid-PEM edit at line 15; File 3: normal visible edit; pkg/__init__.py: 0-byte file!
  [System.IO.File]::WriteAllText((Join-Path $r6Repo "a_first.txt"), "base1`n-----BEGIN EC PRIVATE KEY-----`nNEW_FULL_KEY_LINE_A`nNEW_FULL_KEY_LINE_B`n-----END EC PRIVATE KEY-----`n", $u8)
  $r6MidSecret = "R6_SECOND_FILE_MID_PEM_SECRET_" + [Guid]::NewGuid().ToString("N")
  $f2Pem[14] = $r6MidSecret
  [System.IO.File]::WriteAllText((Join-Path $r6Repo "b_second.txt"), (($f2Pem -join "`n") + "`n"), $u8)
  [System.IO.File]::WriteAllText((Join-Path $r6Repo "z_third.txt"), "normal_base`nVISIBLE_Z_THIRD_CHANGE_777`n", $u8)
  [System.IO.File]::WriteAllBytes((Join-Path $r6Repo "pkg\__init__.py"), [byte[]]@())

  [void](& $aiFlow -Action slice-diff -ProjectDir $r6Repo -Round 1)
  $r6Diff = [System.IO.File]::ReadAllText((Join-Path $r6Repo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r6Diff -notmatch "NEW_FULL_KEY_LINE_A" -and $r6Diff -notmatch [regex]::Escape($r6MidSecret)) "Claude R6-F01: Second file mid-PEM leaked after first file multi-line PEM hunk: $r6Diff"
  Assert-True ($r6Diff -match "VISIBLE_Z_THIRD_CHANGE_777") "Claude R6-F01: Third file normal code was over-redacted after PEM hunks: $r6Diff"
  Assert-True ($r6Diff -match "pkg/__init__\.py" -and $r6Diff -notmatch "EXCLUDED HISTORICAL/TRACKED SECRET FILE: pkg/__init__\.py") "Cold-Eye R6-F01: 0-byte .env caused 0-byte pkg/__init__.py to be excluded as a secret!"

  # Cold-Eye R6-F02: When external git.exe / codex.exe are absent outside ProjectDir, ai-flow.ps1 fails closed and NEVER executes planted CWD binaries!
  $emptyProg = Join-Path $rootTmp "empty_progfiles"
  $ngCmd = "`$env:ProgramFiles = '$emptyProg'; & '$aiFlow' -Action snapshot -ProjectDir '$hijackRepo' -Round 0"
  $ngPsi = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -Command `"$ngCmd`"")
  $ngPsi.UseShellExecute = $false; $ngPsi.CreateNoWindow = $true; $ngPsi.RedirectStandardOutput = $true; $ngPsi.RedirectStandardError = $true
  $ngPsi.EnvironmentVariables["PATH"] = "$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0;."
  $ngRes = Invoke-BoundedPsChild -ChildPsi $ngPsi
  Assert-True ($ngRes.ExitCode -ne 0 -and $ngRes.Output -match "not found outside ProjectDir" -and -not (Test-Path -LiteralPath (Join-Path $hijackRepo "PWNED_BY_CWD_GIT.txt"))) "Cold-Eye R6-F02: Missing external git.exe failed to fail closed or executed CWD git.exe: $($ngRes.Output)"
  Copy-Item -LiteralPath (Join-Path $hijackRepo "git.exe") -Destination (Join-Path $hijackRepo "codex.exe") -Force
  $ncPsi = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File `"$aiFlow`" -Action ask-codex -ProjectDir `"$hijackRepo`" -Prompt `"test`" -OutFile `".ai-workflow\nc.md`"")
  $ncPsi.UseShellExecute = $false; $ncPsi.CreateNoWindow = $true; $ncPsi.RedirectStandardOutput = $true; $ncPsi.RedirectStandardError = $true
  $ncPsi.EnvironmentVariables["PATH"] = "$gitBinDir;$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0;."
  $ncPsi.EnvironmentVariables["APPDATA"] = Join-Path $rootTmp "empty_appdata"
  $ncRes = Invoke-BoundedPsChild -ChildPsi $ncPsi
  Assert-True ($ncRes.ExitCode -ne 0 -and $ncRes.Output -match "not found outside workspace" -and -not (Test-Path -LiteralPath (Join-Path $hijackRepo "PWNED_BY_CWD_GIT.txt"))) "Cold-Eye R6-F02: Missing external codex.exe failed to fail closed or executed CWD codex.exe: $($ncRes.Output)"
  Write-Host "   PASS: Round-6 Claude & Cold-Eye regressions verified"

  # 21. Round-7 Claude Regressions (Unclosed In-String BEGIN Across Files + Prefix Integrity, & Committed 1 MiB .env Exact CRLF O(1) Length Tracker)
  Write-Host "21. Round-7 Claude Regressions..."
  $r7Repo = Join-Path $rootTmp "r7-pem-1mb-repo"
  New-Item -ItemType Directory -Force -Path $r7Repo | Out-Null
  git -C $r7Repo init -q
  git -C $r7Repo config user.name "Test"; git -C $r7Repo config user.email "test@local"
  $bigEnvLine = "SECRET_CHUNK=" + ("X" * 114) + "`n" # 128 bytes/line * 8192 lines = 1,048,576 bytes (1 MiB)
  $bigEnvSb = [System.Text.StringBuilder]::new(1050000)
  for ($bi = 0; $bi -lt 8192; $bi++) { [void]$bigEnvSb.Append($bigEnvLine) }
  $bigEnvLfText = $bigEnvSb.ToString()
  [System.IO.File]::WriteAllText((Join-Path $r7Repo ".env"), $bigEnvLfText, $u8)
  [System.IO.File]::WriteAllText((Join-Path $r7Repo "a_literal.ps1"), "# base`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r7Repo "b_second_literal.ps1"), "# base2`n", $u8)
  git -C $r7Repo add -f .env a_literal.ps1 b_second_literal.ps1
  git -C $r7Repo commit -q -m "base with 1 MiB tracked .env"
  # Remove .env from working tree while copying CRLF-expanded 1 MiB .env to crlf_copy_1mb.txt -> must still be blocked via HEAD cat-file exact CRLF length!
  Remove-Item -LiteralPath (Join-Path $r7Repo ".env") -Force
  [System.IO.File]::WriteAllText((Join-Path $r7Repo "crlf_copy_1mb.txt"), ($bigEnvLfText -replace "`n", "`r`n"), $u8)
  # File 1: unclosed BEGIN inside string literal followed by normal code; File 2: matching END inside string literal + real standalone PEM block
  $litBegin = "-----BEGIN RSA " + "PRIVATE KEY-----"
  $litEnd   = "-----END RSA " + "PRIVATE KEY-----"
  [System.IO.File]::WriteAllText((Join-Path $r7Repo "a_literal.ps1"), "`$fixture = `"prefix $litBegin unclosed`"`n`$normal1 = 'VISIBLE_AFTER_UNCLOSED_STRING_888'`n`$normal2 = 42`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r7Repo "b_second_literal.ps1"), "`$endStr = `"$litEnd`"`n-----BEGIN EC PRIVATE KEY-----`nREAL_STANDALONE_PEM_SECRET_777`n-----END EC PRIVATE KEY-----`n`$afterPem = 'VISIBLE_AFTER_STANDALONE_PEM_999'`n", $u8)
  [void](& $aiFlow -Action init -ProjectDir $r7Repo)
  [void](& $aiFlow -Action map -ProjectDir $r7Repo -Targets @("crlf_copy_1mb.txt", "a_literal.ps1"))
  $r7MapSlice = [System.IO.File]::ReadAllText((Join-Path $r7Repo ".ai-workflow\TARGET_SLICE.md"), $u8)
  Assert-True ($r7MapSlice -notmatch "SECRET_CHUNK=XXXX" -and $r7MapSlice -notmatch "crlf_copy_1mb\.txt") "Claude R7-F02: CRLF-expanded copy of committed 1 MiB .env leaked into TARGET_SLICE.md!"
  [void](& $aiFlow -Action slice-diff -ProjectDir $r7Repo -Round 1)
  $r7Diff = [System.IO.File]::ReadAllText((Join-Path $r7Repo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r7Diff -match "VISIBLE_AFTER_UNCLOSED_STRING_888" -and $r7Diff -match "VISIBLE_AFTER_STANDALONE_PEM_999") "Claude R7-F01: Unclosed BEGIN in string literal swallowed ordinary code across hunk/file boundaries: $r7Diff"
  Assert-True ($r7Diff -notmatch "REAL_STANDALONE_PEM_SECRET_777") "Claude R7-F01: Real standalone multi-line PEM leaked: $r7Diff"
  Assert-True ($r7Diff -notmatch "(?m)^\[REDACTED_PRIVATE_KEY\]\r?$") "Claude R7-F01: Bare [REDACTED_PRIVATE_KEY] without diff prefix corrupted unified patch!"
  Assert-True ($r7Diff -notmatch "SECRET_CHUNK=XXXX" -and $r7Diff -match "EXCLUDED SECRET FILE PRESENT ON DISK: crlf_copy_1mb\.txt") "Claude R7-F02: CRLF-expanded copy of committed 1 MiB .env was not blocked before git add!"
  Write-Host "   PASS: Round-7 Claude regressions verified"

  # 22. Round-8 Claude Regressions (Tracked File Overwritten with CRLF Copy of LF .env under core.autocrlf=false + 200-PEM Batch/Cache & Fail-Closed cat-file)
  Write-Host "22. Round-8 Claude Regressions..."
  $r8Repo = Join-Path $rootTmp "r8-tracked-overwrite-repo"
  New-Item -ItemType Directory -Force -Path (Join-Path $r8Repo "certs") | Out-Null
  git -C $r8Repo init -q
  git -C $r8Repo config user.name "Test"; git -C $r8Repo config user.email "test@local"
  git -C $r8Repo config core.autocrlf false
  $r8EnvVal = "R8_TRACKED_OVERWRITE_SECRET_" + [Guid]::NewGuid().ToString("N")
  $r8EnvLf  = "API_KEY=$r8EnvVal`nSECOND_LINE=keep_secret_$r8EnvVal`n"
  $r8EnvCrlf = $r8EnvLf -replace "`n", "`r`n"
  [System.IO.File]::WriteAllText((Join-Path $r8Repo ".env"), $r8EnvLf, $u8)
  [System.IO.File]::WriteAllText((Join-Path $r8Repo "config.txt"), "safe_initial_config=1`n", $u8)
  for ($pi = 1; $pi -le 200; $pi++) {
    [System.IO.File]::WriteAllText((Join-Path $r8Repo ("certs\fix_{0:D3}.pem" -f $pi)), "CERT_FIXTURE_$pi`n", $u8)
  }
  git -C $r8Repo add -f .env config.txt certs
  git -C $r8Repo commit -q -m "base with LF .env, tracked config.txt, and 200 .pem fixtures"

  # Overwrite tracked config.txt with CRLF-expanded copy of LF .env under core.autocrlf=false (and remove .env on disk)
  Remove-Item -LiteralPath (Join-Path $r8Repo ".env") -Force
  [System.IO.File]::WriteAllBytes((Join-Path $r8Repo "config.txt"), $u8.GetBytes($r8EnvCrlf))
  [void](& $aiFlow -Action init -ProjectDir $r8Repo)
  [void](& $aiFlow -Action slice-diff -ProjectDir $r8Repo -Round 1)
  $r8Diff = [System.IO.File]::ReadAllText((Join-Path $r8Repo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r8Diff -notmatch [regex]::Escape($r8EnvVal) -and $r8Diff -match "EXCLUDED SECRET FILE PRESENT ON DISK: config\.txt") "Claude R8-F01: CRLF copy of LF .env written into tracked config.txt leaked into DIFF_SLICE.md: $r8Diff"

  # Verify CRLF secret blob NEVER entered .git/objects!
  $sha1R8 = [System.Security.Cryptography.SHA1]::Create()
  $crlfRawB = $u8.GetBytes($r8EnvCrlf)
  $crlfHdrB = $u8.GetBytes("blob $($crlfRawB.Length)`0")
  $crlfFullB = New-Object byte[] ($crlfHdrB.Length + $crlfRawB.Length)
  [Array]::Copy($crlfHdrB, 0, $crlfFullB, 0, $crlfHdrB.Length)
  [Array]::Copy($crlfRawB, 0, $crlfFullB, $crlfHdrB.Length, $crlfRawB.Length)
  $crlfBlobHex = ([BitConverter]::ToString($sha1R8.ComputeHash($crlfFullB)) -replace '-', '').ToLowerInvariant()
  $sha1R8.Dispose()
  Assert-True (-not (Test-Path -LiteralPath (Join-Path $r8Repo ".git\objects\$($crlfBlobHex.Substring(0,2))\$($crlfBlobHex.Substring(2))"))) "Claude R8-F01: CRLF secret copy in tracked config.txt entered .git/objects!"

  # Verify host-only per-tree <headTree>.cache was written outside ProjectDir under LOCALAPPDATA\ai-flow\sec-cache, and missing secret blob fails closed!
  $r8HeadTree = (& git -C $r8Repo rev-parse "HEAD^{tree}").Trim()
  $hostCacheMatches = @(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA "ai-flow\sec-cache") -Filter "$r8HeadTree.cache" -Recurse -File -ErrorAction SilentlyContinue)
  Assert-True ($hostCacheMatches.Count -eq 1 -and -not (Test-Path -LiteralPath (Join-Path $r8Repo ".ai-workflow\snapshots\sec_tree_$r8HeadTree.cache"))) "Claude R8-F02 / R9-F01: Host per-tree secret cache was not stored outside ProjectDir!"
  Remove-Item -LiteralPath $hostCacheMatches[0].FullName -Force
  $envObjSha = (& git -C $r8Repo rev-parse "HEAD:.env").Trim()
  $envObjPath = Join-Path $r8Repo ".git\objects\$($envObjSha.Substring(0,2))\$($envObjSha.Substring(2))"
  Remove-Item -LiteralPath $envObjPath -Force
  $missingBlobThrew = $false
  try {
    [void](& $aiFlow -Action snapshot -ProjectDir $r8Repo -Round 2)
  } catch {
    if ($_.Exception.Message -match "unable to read|bad object|cat-file --batch|missing") { $missingBlobThrew = $true }
  }
  Assert-True $missingBlobThrew "Claude R8-F02: Corrupt/missing secret blob in HEAD failed open instead of throwing!"
  Write-Host "   PASS: Round-8 Claude regressions verified"

  # 23. Round-9 Claude Regressions (Poisoned Workspace sec_tree Cache Immunity + Malformed Host Cache Healing + LRU Cap + Fallback Fail-Closed)
  Write-Host "23. Round-9 Claude Regressions..."
  $r9Repo = Join-Path $rootTmp "r9-cache-poison-repo"
  New-Item -ItemType Directory -Force -Path $r9Repo | Out-Null
  git -C $r9Repo init -q
  git -C $r9Repo config user.name "Test"; git -C $r9Repo config user.email "test@local"
  git -C $r9Repo config core.autocrlf false
  $r9SecVal = "R9_POISONED_CACHE_SECRET_" + [Guid]::NewGuid().ToString("N")
  $r9EnvLf  = "API_KEY=$r9SecVal`nTOKEN=sec_$r9SecVal`n"
  $r9EnvCrlf = $r9EnvLf -replace "`n", "`r`n"
  [System.IO.File]::WriteAllText((Join-Path $r9Repo ".env"), $r9EnvLf, $u8)
  [System.IO.File]::WriteAllText((Join-Path $r9Repo "app.txt"), "base_app`n", $u8)
  git -C $r9Repo add -f .env app.txt
  git -C $r9Repo commit -q -m "base r9"
  Remove-Item -LiteralPath (Join-Path $r9Repo ".env") -Force
  [void](& $aiFlow -Action init -ProjectDir $r9Repo)
  [void](& $aiFlow -Action snapshot -ProjectDir $r9Repo -Round 0)
  $r9HeadTree = (& git -C $r9Repo rev-parse "HEAD^{tree}").Trim()

  # Clear/corrupt host cache created during snapshot, then plant a poisoned 'V1|0' sec_tree_<HEAD>.cache inside .ai-workflow/snapshots!
  $r9HostCaches = @(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA "ai-flow\sec-cache") -Filter "$r9HeadTree.cache" -Recurse -File -ErrorAction SilentlyContinue)
  $r9HostCacheFile = $r9HostCaches[0].FullName
  $r9HostCacheDir = $r9HostCaches[0].DirectoryName
  $r9EnvBlobSha = (& git -C $r9Repo rev-parse "HEAD:.env").Trim()
  # Claude R10-F01 & R11-F01: Host cache with missing L| records OR Int32-overflowing counts (V4|1|99999999999) must self-heal without throwing!
  [System.IO.File]::WriteAllText($r9HostCacheFile, "V4|1|99999999999`nS|$r9EnvBlobSha`nE|99999999999|0`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r9Repo ".ai-workflow\snapshots\sec_tree_$r9HeadTree.cache"), "V4|0|0`nE|0|0`n", $u8)
  [System.IO.File]::WriteAllBytes((Join-Path $r9Repo "crlf_leak_attempt.txt"), $u8.GetBytes($r9EnvCrlf))
  [void](& $aiFlow -Action snapshot -ProjectDir $r9Repo -Round 0)
  [System.IO.File]::WriteAllText($r9HostCacheFile, "V4|1|1`nS|$r9EnvBlobSha`nE|1|0`n", $u8)

  [void](& $aiFlow -Action slice-diff -ProjectDir $r9Repo -Round 1)
  $r9Diff = [System.IO.File]::ReadAllText((Join-Path $r9Repo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r9Diff -notmatch [regex]::Escape($r9SecVal) -and $r9Diff -match "EXCLUDED SECRET FILE PRESENT ON DISK: crlf_leak_attempt\.txt") "Claude R9-F01 / R10-F01: Workspace-planted cache or missing-L| host cache bypassed secret-copy blocking!"

  $sha1R9 = [System.Security.Cryptography.SHA1]::Create()
  $r9RawB = $u8.GetBytes($r9EnvCrlf)
  $r9HdrB = $u8.GetBytes("blob $($r9RawB.Length)`0")
  $r9Full = New-Object byte[] ($r9HdrB.Length + $r9RawB.Length)
  [Array]::Copy($r9HdrB, 0, $r9Full, 0, $r9HdrB.Length); [Array]::Copy($r9RawB, 0, $r9Full, $r9HdrB.Length, $r9RawB.Length)
  $r9Hex = ([BitConverter]::ToString($sha1R9.ComputeHash($r9Full)) -replace '-', '').ToLowerInvariant()
  $sha1R9.Dispose()
  Assert-True (-not (Test-Path -LiteralPath (Join-Path $r9Repo ".git\objects\$($r9Hex.Substring(0,2))\$($r9Hex.Substring(2))"))) "Claude R9-F01: CRLF secret copy entered .git/objects despite host cache guard!"

  # Claude R10-F02: Backdate healed cache by -120 min, trigger a cache-hit read (touching LastWriteTimeUtc), then trigger a 70-entry prune on a new commit -> hot cache MUST survive!
  [System.IO.File]::SetLastWriteTimeUtc($r9HostCacheFile, [DateTime]::UtcNow.AddMinutes(-120))
  [void](& $aiFlow -Action map -ProjectDir $r9Repo -Targets @("app.txt"))
  for ($dc = 1; $dc -le 70; $dc++) {
    $dummyPath = Join-Path $r9HostCacheDir ("{0:x40}.cache" -f $dc)
    [System.IO.File]::WriteAllText($dummyPath, "V4|0|0`nE|0|0`n", $u8)
    [System.IO.File]::SetLastWriteTimeUtc($dummyPath, [DateTime]::UtcNow.AddMinutes(-$dc))
  }
  [System.IO.File]::WriteAllText((Join-Path $r9Repo "app2.txt"), "c2`n", $u8)
  git -C $r9Repo add app2.txt; git -C $r9Repo commit -q -m "c2 trigger prune"
  [void](& $aiFlow -Action snapshot -ProjectDir $r9Repo -Round 2)
  $prunedCount = @(Get-ChildItem -LiteralPath $r9HostCacheDir -Filter "*.cache" -File).Count
  Assert-True ($prunedCount -le 64 -and (Test-Path -LiteralPath $r9HostCacheFile -PathType Leaf)) "Claude R9-F01 / R10-F02: Re-read hot cache did not survive 70-entry LRU prune (count=$prunedCount)!"

  # Claude R12-F01: Monorepo subfolder snapshot (packages/api) must cache --full-tree secrets so subsequent root slice-diff still blocks CRLF copy of root .env!
  $r12Mono = Join-Path $rootTmp "r12-monorepo-fulltree"
  New-Item -ItemType Directory -Force -Path (Join-Path $r12Mono "packages\api") | Out-Null
  git -C $r12Mono init -q
  git -C $r12Mono config user.name "Test"; git -C $r12Mono config user.email "test@local"
  git -C $r12Mono config core.autocrlf false
  $r12RootSec = "R12_MONOREPO_ROOT_ENV_SECRET_" + [Guid]::NewGuid().ToString("N")
  $r12RootLf  = "ROOT_API_KEY=$r12RootSec`nSECOND=val_$r12RootSec`n"
  $r12RootCrlf = $r12RootLf -replace "`n", "`r`n"
  [System.IO.File]::WriteAllText((Join-Path $r12Mono ".env"), $r12RootLf, $u8)
  [System.IO.File]::WriteAllText((Join-Path $r12Mono "packages\api\index.ts"), "export const ok = 1;`n", $u8)
  git -C $r12Mono add -f .env packages/api/index.ts
  git -C $r12Mono commit -q -m "base monorepo with root .env"
  # 1) Populate shared sec-cache by running snapshot from packages/api subfolder FIRST
  [void](& $aiFlow -Action snapshot -ProjectDir (Join-Path $r12Mono "packages\api") -Round 0)
  # 2) Delete root .env from disk, copy CRLF-expanded root .env into root_copy.txt, and run slice-diff from repo root
  Remove-Item -LiteralPath (Join-Path $r12Mono ".env") -Force
  [System.IO.File]::WriteAllBytes((Join-Path $r12Mono "root_copy.txt"), $u8.GetBytes($r12RootCrlf))
  [void](& $aiFlow -Action slice-diff -ProjectDir $r12Mono -Round 1)
  $r12Diff = [System.IO.File]::ReadAllText((Join-Path $r12Mono ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r12Diff -notmatch [regex]::Escape($r12RootSec) -and $r12Diff -match "EXCLUDED SECRET FILE PRESENT ON DISK: root_copy\.txt") "Claude R12-F01: Subfolder snapshot poisoned shared sec-cache without --full-tree: $r12Diff"
  $sha1R12 = [System.Security.Cryptography.SHA1]::Create()
  $r12RawB = $u8.GetBytes($r12RootCrlf)
  $r12HdrB = $u8.GetBytes("blob $($r12RawB.Length)`0")
  $r12Full = New-Object byte[] ($r12HdrB.Length + $r12RawB.Length)
  [Array]::Copy($r12HdrB, 0, $r12Full, 0, $r12HdrB.Length); [Array]::Copy($r12RawB, 0, $r12Full, $r12HdrB.Length, $r12RawB.Length)
  $r12Hex = ([BitConverter]::ToString($sha1R12.ComputeHash($r12Full)) -replace '-', '').ToLowerInvariant()
  $sha1R12.Dispose()
  Assert-True (-not (Test-Path -LiteralPath (Join-Path $r12Mono ".git\objects\$($r12Hex.Substring(0,2))\$($r12Hex.Substring(2))"))) "Claude R12-F01: CRLF copy of root .env entered .git/objects after subfolder snapshot!"

  # Claude R9-F02: Verify ai-flow-fallback.md diff/sec-sha node script fails closed (exit != 0) on corrupt/missing secret blob in $r8Repo!
  $fbTxt = [System.IO.File]::ReadAllText((Join-Path $repoSelfRoot "scripts\ai-flow-fallback.md"), $u8)
  Assert-True ($fbTxt -match 'DIFF_REDACTED=\$\(node -e ''([\s\S]+?)''\)') "Could not extract DIFF_REDACTED node script from ai-flow-fallback.md!"
  $fbNodeCode = $Matches[1]
  $tmpFbJs = Join-Path $rootTmp "fb_sec_check.js"
  [System.IO.File]::WriteAllText($tmpFbJs, $fbNodeCode, $u8)
  $fbPsi = [System.Diagnostics.ProcessStartInfo]::new("node.exe", "`"$tmpFbJs`"")
  $fbPsi.WorkingDirectory = $r8Repo
  $fbPsi.UseShellExecute = $false; $fbPsi.CreateNoWindow = $true; $fbPsi.RedirectStandardOutput = $true; $fbPsi.RedirectStandardError = $true
  $fbPsi.EnvironmentVariables["BASE_REF"] = (& git -C $r8Repo rev-parse HEAD).Trim()
  $fbPsi.EnvironmentVariables["EMPTY_BLOB"] = "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391"
  $fbPsi.EnvironmentVariables["SEC_RE"] = '(^|/)\.ai-workflow/|(^|/)\.env(\.|$)|(\.(pem|key|pfx|p12)$)'
  $fbPsi.EnvironmentVariables["SEC_ALLOW"] = '(^|/)\.env(\.[^/]+)?\.(example|sample|template|dist|schema)$'
  $fbRes = Invoke-BoundedPsChild -ChildPsi $fbPsi
  Assert-True ($fbRes.ExitCode -ne 0) "Claude R9-F02: ai-flow-fallback.md calc_sec_shas node script failed open (exit 0) on missing secret blob!"
  Write-Host "   PASS: Round-9..12 Claude regressions verified"

  # 24. Round-13 Codex & Cold-Eye Regressions (Runner -Fresh/-DryRun/Boolean-CP/Checklist-Pin, >8MiB Secret Copy, 1-Hop Caller & CLAUDE.md/Overflow PEM, Empty 'PASSWORD=' Hunk Integrity, Subdir Staged Secret, & Live Bash Fallback)
  Write-Host "24. Round-13 Codex & Cold-Eye Regressions..."

  # (a) Codex R13-F01, F-02, F-03, F-04: Runner preflight preserves pins on rejected -Fresh, rejects string "false" Stage2Active, preserves Stage2Active across -DryRun at PROJECT_COMPLETE, and refuses to pin unusable checklist!
  $r13Proj = Join-Path $e2eRoot "r13-runner-proj"
  New-Item -ItemType Directory -Force -Path $r13Proj | Out-Null
  git -C $r13Proj init -q
  git -C $r13Proj config user.name "Test"; git -C $r13Proj config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $r13Proj "README.md"), "# r13`n", $u8)
  git -C $r13Proj add README.md; git -C $r13Proj commit -q -m "init r13"
  [void](& $aiFlow -Action init -ProjectDir $r13Proj)
  $shaAlg13 = [System.Security.Cryptography.SHA256]::Create()
  $r13Hash = ([BitConverter]::ToString($shaAlg13.ComputeHash($u8.GetBytes((Resolve-Path -LiteralPath $r13Proj).ProviderPath.TrimEnd('\','/').ToUpperInvariant()))) -replace '-', '').ToLowerInvariant()
  $shaAlg13.Dispose()
  $r13PinDir = Join-Path $e2eHome "AppData\Local\ai-flow\runner-state\$r13Hash"
  New-Item -ItemType Directory -Force -Path $r13PinDir | Out-Null
  $r13PromptPin = Join-Path $r13PinDir "pinned_prompt.md"
  $r13SpecPin   = Join-Path $r13PinDir "pinned_spec.md"
  $r13CpPath    = Join-Path $r13PinDir "checkpoint.json"
  $validSpec13  = "## Milestone M1`nBuild it.`n## Acceptance Checklist`n- verify: cmd /c echo R13_OK`n"
  [System.IO.File]::WriteAllText($r13PromptPin, "KEEP_R13_PROMPT`n", $u8)
  [System.IO.File]::WriteAllText($r13SpecPin, $validSpec13, $u8)
  [System.IO.File]::WriteAllText((Join-Path $r13Proj ".ai-workflow\DESIGN_SPEC.md"), $validSpec13, $u8)
  [System.IO.File]::WriteAllText((Join-Path $r13Proj ".ai-workflow\STATE.md"), "- M1: MILESTONE_APPROVED`nPROJECT_COMPLETE`n", $u8)
  [System.IO.File]::WriteAllText($r13CpPath, '{"Stage2Active":true,"Approved":["M1"],"PendingAudit":"","PendingTree":""}', $u8)

  # Rejected -Fresh (no -Prompt) MUST NOT delete existing pins or checkpoint!
  $badFresh = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$r13Proj`"", "-Fresh")
  Assert-True ($badFresh.ExitCode -ne 0 -and (Test-Path -LiteralPath $r13PromptPin) -and (Test-Path -LiteralPath $r13SpecPin) -and (Test-Path -LiteralPath $r13CpPath)) "Codex R13-F01: Rejected -Fresh deleted existing host pins or checkpoint!"

  # Preview -DryRun while Stage2Active=true and STATE.md has PROJECT_COMPLETE MUST preview Stage 2 and MUST NOT clear Stage2Active in checkpoint.json!
  $dryS2 = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$r13Proj`"", "-DryRun")
  $cpAfterDry = [System.IO.File]::ReadAllText($r13CpPath, $u8) | ConvertFrom-Json
  Assert-True ($dryS2.ExitCode -eq 0 -and $dryS2.Output -match "Previewing Stage-2 host final sign-off gate" -and $cpAfterDry.Stage2Active -eq $true) "Codex R13-F03: -DryRun ignored or cleared Stage2Active checkpoint: $($dryS2.Output)"

  # Checkpoint with string "false" for Stage2Active MUST fail closed!
  [System.IO.File]::WriteAllText($r13CpPath, '{"Stage2Active":"false","Approved":[]}', $u8)
  $badBoolCp = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$r13Proj`"", "-DryRun")
  Assert-True ($badBoolCp.ExitCode -ne 0 -and $badBoolCp.Output -match "Stage2Active must be a JSON Boolean") "Codex R13-F02: String 'false' Stage2Active was coerced to true instead of rejected!"

  # Unusable checklist (has Milestone M1, zero verify: lines) MUST NOT be pinned; Stage-2 Ensure-HostClaudeSpec repairs it via MockClaude!
  Remove-Item -LiteralPath $r13SpecPin -Force
  [System.IO.File]::WriteAllText($r13CpPath, '{"Stage2Active":true,"Approved":["M1"],"PendingAudit":"","PendingTree":""}', $u8)
  [System.IO.File]::WriteAllText((Join-Path $r13Proj ".ai-workflow\DESIGN_SPEC.md"), "## Milestone M1`nBuild without verify.`n## Acceptance Checklist`n- Manually inspect UI.`n", $u8)
  [System.IO.File]::WriteAllText("$e2eRoot\claude_calls.txt", "0", $u8)
  $repairRun = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$r13Proj`"", "-MaxGptTurns", "1")
  $repairedPinTxt = if (Test-Path -LiteralPath $r13SpecPin) { [System.IO.File]::ReadAllText($r13SpecPin, $u8) } else { "" }
  Assert-True ($repairedPinTxt -match "ACCEPT_E2E_PASS") "Codex R13-F04: Stage 2 failed to repair unusable Acceptance Checklist via host spec-claude!"

  # (b) Cold-Eye R13-F01, F-02, F-03 & Codex R13-F07, F-08, F-09:
  $r13SecRepo = Join-Path $rootTmp "r13-sec-deep-repo"
  New-Item -ItemType Directory -Force -Path (Join-Path $r13SecRepo "packages\api") | Out-Null
  git -C $r13SecRepo init -q
  git -C $r13SecRepo config user.name "Test"; git -C $r13SecRepo config user.email "test@local"
  git -C $r13SecRepo config core.autocrlf false
  # 8.5 MiB .env (> 8 MiB streaming SHA-1 test!)
  $big85Line = "BIG85_SECRET=" + ("Z" * 114) + "`n" # 128 bytes * 69632 = 8,912,896 bytes (~8.5 MiB)
  $big85Sb = [System.Text.StringBuilder]::new(8920000)
  for ($k85 = 0; $k85 -lt 69632; $k85++) { [void]$big85Sb.Append($big85Line) }
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo ".env"), $big85Sb.ToString(), $u8)
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo "a_env_example.txt"), "base`n", $u8)
  $r13MidPem = @("-----BEGIN RSA PRIVATE KEY-----") + (1..28 | ForEach-Object { "R13_PAD_{0:D2}" -f $_ }) + @("-----END RSA PRIVATE KEY-----")
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo "b_mid_pem.txt"), (($r13MidPem -join "`n") + "`n"), $u8)
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo "packages\api\staged_cfg.txt"), "safe_v1`n", $u8)
  git -C $r13SecRepo add -f .env a_env_example.txt b_mid_pem.txt packages/api/staged_cfg.txt
  git -C $r13SecRepo commit -q -m "base r13 deep"

  # Copy 8.5 MiB .env to large_copy_85mb.dat AND stage a copy in packages/api/staged_cfg.txt!
  Copy-Item -LiteralPath (Join-Path $r13SecRepo ".env") -Destination (Join-Path $r13SecRepo "large_copy_85mb.dat") -Force
  Copy-Item -LiteralPath (Join-Path $r13SecRepo ".env") -Destination (Join-Path $r13SecRepo "packages\api\staged_cfg.txt") -Force
  git -C $r13SecRepo add packages/api/staged_cfg.txt
  # Empty PASSWORD= followed by normal code in File 1 + mid-PEM edit in File 2!
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo "a_env_example.txt"), "base`nPASSWORD=`nconst keepAfterEmptyPassword = 98765;`n", $u8)
  $r13MidLeak = "R13_MID_PEM_SECRET_AFTER_EMPTY_EQ_" + [Guid]::NewGuid().ToString("N")
  $r13MidPem[14] = $r13MidLeak
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo "b_mid_pem.txt"), (($r13MidPem -join "`n") + "`n"), $u8)
  # CLAUDE.md with PEM starting at line 58 and ending at line 65 (past 60-line excerpt cutoff) + >4KB minified PEM line!
  $claudeMdLines = (1..57 | ForEach-Object { "Rule line $_" }) + @("-----BEGIN EC PRIVATE KEY-----", "CLAUDE_MD_LINE59_PEM_SECRET_444", "CLAUDE_MD_LINE60_PEM_SECRET_555") + (61..64 | ForEach-Object { "KEY_TAIL_$_" }) + @("-----END EC PRIVATE KEY-----")
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo "CLAUDE.md"), (($claudeMdLines -join "`n") + "`n"), $u8)
  $minPemLine = "const k='-----BEGIN RSA PRIVATE KEY----- MINIFIED_4KB_PEM_SECRET_333 " + ("P" * 4200) + " -----END RSA PRIVATE KEY-----'; const tail='" + ("T" * 100) + "';"
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo "minified_key.js"), "$minPemLine`n", $u8)

  # Subdirectory snapshot on packages\api must purge staged packages/api/staged_cfg.txt via diff-index --relative!
  [void](& $aiFlow -Action slice-diff -ProjectDir (Join-Path $r13SecRepo "packages\api") -Round 1)
  $r13SubDiff = [System.IO.File]::ReadAllText((Join-Path $r13SecRepo "packages\api\.ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r13SubDiff -notmatch "BIG85_SECRET" -and $r13SubDiff -match "EXCLUDED SECRET FILE PRESENT ON DISK: staged_cfg\.txt") "Cold-Eye R13-F03: Staged secret copy in monorepo subdirectory bypassed diff-index --relative!"

  # Root map & slice-diff: verify >8MiB copy blocked, CLAUDE.md & minified_key.js PEM masked, keepAfterEmptyPassword visible, and b_mid_pem.txt masked!
  [void](& $aiFlow -Action map -ProjectDir $r13SecRepo -Targets @("minified_key.js", "large_copy_85mb.dat"))
  $r13RepoMap = [System.IO.File]::ReadAllText((Join-Path $r13SecRepo ".ai-workflow\REPO_MAP.md"), $u8)
  $r13TargetSlice = [System.IO.File]::ReadAllText((Join-Path $r13SecRepo ".ai-workflow\TARGET_SLICE.md"), $u8)
  Assert-True ($r13RepoMap -notmatch "CLAUDE_MD_LINE59_PEM_SECRET_444" -and $r13RepoMap -match "\[REDACTED_PRIVATE_KEY\]") "Codex R13-F09: CLAUDE.md PEM spanning 60-line cutoff leaked into REPO_MAP.md!"
  Assert-True ($r13TargetSlice -notmatch "MINIFIED_4KB_PEM_SECRET_333" -and $r13TargetSlice -notmatch "large_copy_85mb\.dat") "Cold-Eye R13-F02 / Codex R13-F07: >4KB minified PEM or 8.5MiB secret copy leaked into TARGET_SLICE.md!"

  [void](& $aiFlow -Action slice-diff -ProjectDir $r13SecRepo -Round 1)
  $r13RootDiff = [System.IO.File]::ReadAllText((Join-Path $r13SecRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r13RootDiff -match "keepAfterEmptyPassword = 98765" -and $r13RootDiff -notmatch [regex]::Escape($r13MidLeak) -and $r13RootDiff -notmatch "BIG85_SECRET") "Cold-Eye R13-F01 / Codex R13-F07: Empty PASSWORD= swallowed next line, broke hunk alignment, or leaked 8.5MiB copy!"

  # Codex R13-F08: 1-hop caller hit inside a multi-line PEM block must be masked in Round 2 delta!
  $pemWithSym = (@("-----BEGIN RSA PRIVATE KEY-----", " PEM_CALLER_LEAK_payload_ ComputeMagicTokenValue999 secret", "-----END RSA PRIVATE KEY-----") -join "`n") + "`n"
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo "caller_in_pem.txt"), $pemWithSym, $u8)
  $pad320 = (1..320 | ForEach-Object { "export const linePad$_ = $_;" }) -join "`n"
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo "big_delta.ts"), "$pad320`n", $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $r13SecRepo -Round 1)
  [System.IO.File]::WriteAllText((Join-Path $r13SecRepo "big_delta.ts"), "$pad320`nexport function ComputeMagicTokenValue999() { return 1; }`n", $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $r13SecRepo -Round 2)
  $r13DeltaDiff = [System.IO.File]::ReadAllText((Join-Path $r13SecRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r13DeltaDiff -match "1-Hop Workspace Callers" -and $r13DeltaDiff -notmatch "PEM_CALLER_LEAK_payload_") "Codex R13-F08: 1-hop caller grep hit inside multi-line PEM block leaked unredacted: $r13DeltaDiff"

  # (c) Codex R13-F06, F-10 & Cold-Eye R13-F03: Live end-to-end execution of standalone Bash script from scripts/ai-flow-fallback.md!
  $gitBashExe = Join-Path $env:ProgramFiles "Git\bin\bash.exe"
  Assert-True (Test-Path -LiteralPath $gitBashExe -PathType Leaf) "Git bash.exe not found at $gitBashExe for fallback E2E test!"
  Assert-True ($fbTxt -match '```bash\r?\n([\s\S]+?)\r?\n```') "Could not extract bash block from ai-flow-fallback.md!"
  $bashScriptBody = $Matches[1]
  $fbE2eRepo = Join-Path $rootTmp "r13-bash-fallback-e2e"
  $fbMockBin = Join-Path $rootTmp "r13-bash-mock-bin"
  New-Item -ItemType Directory -Force -Path $fbE2eRepo, $fbMockBin | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $fbMockBin "agy"), "#!/usr/bin/env bash`ncat >/dev/null`nprintf '%s\n' '{`"status`":`"SUCCESS`",`"structured_output`":{`"ok`":true,`"items`":[]}}'`n", $u8)
  git -C $fbE2eRepo init -q -b main
  git -C $fbE2eRepo config user.name "Test"; git -C $fbE2eRepo config user.email "test@local"
  git -C $fbE2eRepo config core.autocrlf false
  $fbSecVal = "FB_LIVE_BASH_SECRET_" + [Guid]::NewGuid().ToString("N")
  [System.IO.File]::WriteAllText((Join-Path $fbE2eRepo ".env"), "API_KEY=$fbSecVal`nLINE2=sec_$fbSecVal`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $fbE2eRepo "config.txt"), "orig_cfg=1`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $fbE2eRepo "z_old_rename.txt"), "ordinary rename line 1`nordinary rename line 2`n", $u8)
  git -C $fbE2eRepo add -f .env config.txt z_old_rename.txt
  git -C $fbE2eRepo commit -q -m "base fb e2e"
  # Overwrite config.txt with CRLF copy of .env AND stage it; also git mv z_old_rename.txt -> z_new_rename.txt (final raw record in add_prov_excl!)
  Remove-Item -LiteralPath (Join-Path $fbE2eRepo ".env") -Force
  [System.IO.File]::WriteAllBytes((Join-Path $fbE2eRepo "config.txt"), $u8.GetBytes("API_KEY=$fbSecVal`r`nLINE2=sec_$fbSecVal`r`n"))
  git -C $fbE2eRepo add config.txt
  git -C $fbE2eRepo mv z_old_rename.txt z_new_rename.txt
  [System.IO.File]::WriteAllText((Join-Path $fbE2eRepo "auth_payload.json"), "{`n  `"reg`": `"https://ci_user:UrlPassSecret999@registry.npmjs.org/pkg`",`n  `"apiKey`": `"JsonApiKeySecret888`"`n}`nPASSWORD=`nconst bashKeepVisible = 555;`n", $u8)
  $fbRunnerSh = Join-Path $rootTmp "run_fb_e2e.sh"
  [System.IO.File]::WriteAllText($fbRunnerSh, ($bashScriptBody -replace "`r`n", "`n"), $u8)
  $nodeDir = Split-Path -Parent (Get-Command node.exe).Source
  $bashPsi = [System.Diagnostics.ProcessStartInfo]::new($gitBashExe, "`"$fbRunnerSh`"")
  $bashPsi.WorkingDirectory = $fbE2eRepo
  $bashPsi.UseShellExecute = $false; $bashPsi.CreateNoWindow = $true; $bashPsi.RedirectStandardOutput = $true; $bashPsi.RedirectStandardError = $true
  $bashPsi.EnvironmentVariables["PATH"] = "$fbMockBin;$gitBinDir;$nodeDir;$(Join-Path $env:ProgramFiles 'Git\usr\bin');$env:SystemRoot\System32"
  $bashRes = Invoke-BoundedPsChild -ChildPsi $bashPsi
  Assert-True ($bashRes.ExitCode -eq 0) "Codex R13-F06: Standalone Bash fallback aborted under set -e (exit=$($bashRes.ExitCode)): $($bashRes.Output)"
  $agyInTxt = [System.IO.File]::ReadAllText((Join-Path $fbE2eRepo ".ai-workflow\AGY_IN.md"), $u8)
  Assert-True ($agyInTxt -match "z_new_rename\.txt" -and $agyInTxt -match "bashKeepVisible = 555") "Codex R13-F06 / Cold-Eye R13-F01: Ordinary rename or line after empty PASSWORD= missing in AGY_IN.md!"
  Assert-True ($agyInTxt -notmatch [regex]::Escape($fbSecVal) -and $agyInTxt -notmatch "UrlPassSecret999" -and $agyInTxt -notmatch "JsonApiKeySecret888") "Codex R13-F10 / Cold-Eye R13-F03: Staged CRLF secret, URL userinfo, or JSON apiKey leaked into AGY_IN.md: $agyInTxt"
  Write-Host "   PASS: Round-13 Codex & Cold-Eye regressions verified"

  # 25. Round-14 Codex & Cold-Eye Regressions (Stage-1 Invalid-Checklist Repair, Outside-Project HostPinDir & Reparse Alias, Zero-Mutation DryRun, >8MiB LF<->CRLF Deleted-Source Copy in PS+Bash, diff.noprefix Mid-PEM, Mode-160000 Gitlink Only, Scope init Isolation, & >40KB NUL Pathspec File)
  Write-Host "25. Round-14 Codex & Cold-Eye Regressions..."

  # (a) Codex R14-F01: Stage 1 MUST repair an existing invalid-checklist DESIGN_SPEC.md via Claude BEFORE dispatching Gemini on M1!
  $r14S1Proj = Join-Path $e2eRoot "r14-s1-invalid-spec"
  New-Item -ItemType Directory -Force -Path (Join-Path $r14S1Proj ".ai-workflow") | Out-Null
  git -C $r14S1Proj init -q
  git -C $r14S1Proj config user.name "Test"; git -C $r14S1Proj config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $r14S1Proj "README.md"), "# r14 s1`n", $u8)
  git -C $r14S1Proj add README.md; git -C $r14S1Proj commit -q -m "init r14 s1"
  [System.IO.File]::WriteAllText((Join-Path $r14S1Proj ".ai-workflow\PROMPT.md"), "VERBATIM_E2E_USER_GOAL_555`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r14S1Proj ".ai-workflow\DESIGN_SPEC.md"), "## Milestone M1`nInvalid spec with no verify line.`n## Acceptance Checklist`n- Look manually.`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r14S1Proj ".ai-workflow\STATE.md"), "- M1: PENDING`n", $u8)
  [System.IO.File]::WriteAllText("$e2eRoot\claude_calls.txt", "0", $u8)
  [System.IO.File]::WriteAllText("$e2eRoot\agy_calls.txt", "0", $u8)
  # MockClaude call #1 outputs valid spec with ACCEPT_E2E_PASS; MockAgy call #1 hits quota -> Stage 2 MaxGptTurns=0 suspends with exit 2!
  $r14S1Run = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$r14S1Proj`"", "-MaxGeminiTurns", "1", "-MaxGptTurns", "0")
  $r14TurnIn = [System.IO.File]::ReadAllText((Join-Path $r14S1Proj ".ai-workflow\TURN_INPUT.md"), $u8)
  Assert-True ([int]([System.IO.File]::ReadAllText("$e2eRoot\claude_calls.txt", $u8).Trim()) -ge 1 -and $r14TurnIn -match "ACCEPT_E2E_PASS") "Codex R14-F01: Stage 1 dispatched M1 against invalid unpinned spec without running host Claude repair first! Output: $($r14S1Run.Output)"

  # (b) Codex R14-F02: Host state dir inside ProjectDir (or via directory junction alias) MUST be rejected BEFORE opening runner.lock!
  # $e2eHome contains LOCALAPPDATA ($e2eHome\AppData\Local), so -ProjectDir $e2eHome puts hostPinDir INSIDE ProjectDir!
  $r14InsideRes = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$e2eHome`"", "-Prompt", "`"test`"", "-DryRun")
  Assert-True ($r14InsideRes.ExitCode -ne 0 -and $r14InsideRes.Output -match "must reside strictly outside ProjectDir") "Codex R14-F02: Host runner-state inside ProjectDir was not rejected: $($r14InsideRes.Output)"
  # Also test junction LOCALAPPDATA pointing inside $r14S1Proj!
  $r14FakeLocalJunc = Join-Path $e2eRoot "junc_localappdata"
  $r14InsideSub = Join-Path $r14S1Proj "sneaky_host_state"
  New-Item -ItemType Directory -Force -Path $r14InsideSub | Out-Null
  cmd /d /s /c "mklink /J `"$r14FakeLocalJunc`" `"$r14InsideSub`" >nul 2>nul" | Out-Null
  Assert-True (Test-Path -LiteralPath $r14FakeLocalJunc) "Failed to create LOCALAPPDATA junction fixture!"
  $jPsi = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File `"$runner`" -ProjectDir `"$r14S1Proj`" -DryRun")
  $jPsi.UseShellExecute = $false; $jPsi.CreateNoWindow = $true; $jPsi.RedirectStandardOutput = $true; $jPsi.RedirectStandardError = $true
  $jPsi.EnvironmentVariables["LOCALAPPDATA"] = $r14FakeLocalJunc
  $jPsi.EnvironmentVariables["PATH"] = $sysPath
  $jRes = Invoke-BoundedPsChild -ChildPsi $jPsi
  cmd /d /s /c "rmdir `"$r14FakeLocalJunc`" >nul 2>nul" | Out-Null
  Assert-True ($jRes.ExitCode -ne 0 -and $jRes.Output -match "Reparse point|strictly outside ProjectDir") "Codex R14-F02: Junction LOCALAPPDATA aliasing inside ProjectDir was not rejected: $($jRes.Output)"

  # (c) Codex R14-F03 & Cold-Eye R14-F01: DryRun without init_base.sha MUST NOT delete GEMINI_REBUTTAL.md or r1.sha, and Stage-2 -Fresh -DryRun previews spec-claude!
  $r14NoInitDir = Join-Path $e2eRoot "r14-dry-preserve"
  New-Item -ItemType Directory -Force -Path (Join-Path $r14NoInitDir ".ai-workflow\snapshots") | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $r14NoInitDir ".ai-workflow\PROMPT.md"), "Preserve me`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r14NoInitDir ".ai-workflow\GEMINI_REBUTTAL.md"), "KEEP_REBUTTAL_R14`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r14NoInitDir ".ai-workflow\snapshots\r1.sha"), "0123456789abcdef0123456789abcdef01234567`n", $u8)
  $r14DryPres = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$r14NoInitDir`"", "-DryRun")
  Assert-True ($r14DryPres.ExitCode -eq 0 -and (Test-Path -LiteralPath (Join-Path $r14NoInitDir ".ai-workflow\GEMINI_REBUTTAL.md")) -and (Test-Path -LiteralPath (Join-Path $r14NoInitDir ".ai-workflow\snapshots\r1.sha")) -and -not (Test-Path -LiteralPath (Join-Path $r14NoInitDir ".ai-workflow\OVERNIGHT_LOG.md"))) "Codex R14-F03: DryRun invoked init or mutated .ai-workflow artifacts!"
  $r14FreshS2 = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$r14S1Proj`"", "-Prompt", "`"Fresh Stage2 Preview`"", "-Fresh", "-MaxGeminiTurns", "0", "-DryRun")
  Assert-True ($r14FreshS2.ExitCode -eq 0 -and $r14FreshS2.Output -match "\[DRY-RUN\] Host runs spec-claude") "Cold-Eye R14-F01: -Fresh -DryRun -MaxGeminiTurns 0 skipped spec-claude preview despite -Fresh!"

  # (d) Codex R14-F04 & F-05: >8 MiB committed LF .env deleted from disk & copied as CRLF (AND >8 MiB committed CRLF .env deleted & copied as LF) blocked in BOTH ai-flow.ps1 (V4) and ai-flow-fallback.md!
  $r14BigRepo = Join-Path $rootTmp "r14-big-eol-repo"
  New-Item -ItemType Directory -Force -Path $r14BigRepo | Out-Null
  git -C $r14BigRepo init -q -b main
  git -C $r14BigRepo config user.name "Test"; git -C $r14BigRepo config user.email "test@local"
  git -C $r14BigRepo config core.autocrlf false
  $r14SecTokLf   = "R14_BIG_LF_TO_CRLF_SECRET_" + [Guid]::NewGuid().ToString("N")
  $r14SecTokCrlf = "R14_BIG_CRLF_TO_LF_SECRET_" + [Guid]::NewGuid().ToString("N")
  $lfChunk128   = ("LFK=$r14SecTokLf" + ("A" * 66) + "`n")     # >128B * 68000 > 8.3 MiB
  $crlfChunk130 = ("CRK=$r14SecTokCrlf" + ("B" * 66) + "`r`n") # >130B * 68000 > 8.4 MiB
  $sbLfBig = [System.Text.StringBuilder]::new(9100000)
  $sbCrBig = [System.Text.StringBuilder]::new(9200000)
  for ($bi = 0; $bi -lt 68000; $bi++) {
    [void]$sbLfBig.Append($lfChunk128)
    [void]$sbCrBig.Append($crlfChunk130)
  }
  $strLfBig = $sbLfBig.ToString()
  $strCrBig = $sbCrBig.ToString()
  [System.IO.File]::WriteAllBytes((Join-Path $r14BigRepo ".env.lf"), $u8.GetBytes($strLfBig))
  [System.IO.File]::WriteAllBytes((Join-Path $r14BigRepo ".env.crlf"), $u8.GetBytes($strCrBig))
  [System.IO.File]::WriteAllText((Join-Path $r14BigRepo "keep.txt"), "v1`n", $u8)
  git -C $r14BigRepo add -f .env.lf .env.crlf keep.txt
  git -C $r14BigRepo commit -q -m "commit >8MiB LF and CRLF secrets"
  # Remove BOTH named secret files from disk, then write CRLF-converted copy of .env.lf AND LF-converted copy of .env.crlf!
  Remove-Item -LiteralPath (Join-Path $r14BigRepo ".env.lf"), (Join-Path $r14BigRepo ".env.crlf") -Force
  [System.IO.File]::WriteAllBytes((Join-Path $r14BigRepo "copied_from_lf_as_crlf.dat"), $u8.GetBytes(($strLfBig -replace "`n", "`r`n")))
  [System.IO.File]::WriteAllBytes((Join-Path $r14BigRepo "copied_from_crlf_as_lf.dat"), $u8.GetBytes(($strCrBig -replace "`r`n", "`n")))
  [System.IO.File]::WriteAllText((Join-Path $r14BigRepo "keep.txt"), "v2_visible_change`n", $u8)

  [void](& $aiFlow -Action slice-diff -ProjectDir $r14BigRepo -Round 1)
  $r14BigDiff = [System.IO.File]::ReadAllText((Join-Path $r14BigRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r14BigDiff -match "v2_visible_change" -and $r14BigDiff -notmatch [regex]::Escape($r14SecTokLf) -and $r14BigDiff -notmatch [regex]::Escape($r14SecTokCrlf) -and $r14BigDiff -match "EXCLUDED SECRET FILE PRESENT ON DISK: copied_from_lf_as_crlf\.dat" -and $r14BigDiff -match "EXCLUDED SECRET FILE PRESENT ON DISK: copied_from_crlf_as_lf\.dat") "Codex R14-F04: >8MiB deleted-source LF<->CRLF secret copy bypassed ai-flow.ps1!"

  # Also run standalone Bash fallback on the exact same $r14BigRepo WITH diff.noprefix=true + mid-PEM edit!
  $r14NoprefixPem = @("-----BEGIN RSA PRIVATE KEY-----") + (1..28 | ForEach-Object { "NP_PAD_{0:D2}" -f $_ }) + @("-----END RSA PRIVATE KEY-----")
  [System.IO.File]::WriteAllText((Join-Path $r14BigRepo "mid_noprefix.txt"), (($r14NoprefixPem -join "`n") + "`n"), $u8)
  git -C $r14BigRepo add mid_noprefix.txt; git -C $r14BigRepo commit -q -m "add mid_noprefix"
  $r14NpMidSecret = "R14_NOPREFIX_MID_PEM_SECRET_" + [Guid]::NewGuid().ToString("N")
  $r14NoprefixPem[14] = $r14NpMidSecret
  [System.IO.File]::WriteAllText((Join-Path $r14BigRepo "mid_noprefix.txt"), (($r14NoprefixPem -join "`n") + "`n"), $u8)
  [System.IO.File]::WriteAllText((Join-Path $r14BigRepo "keep.txt"), "v3_after_noprefix`n", $u8)
  git -C $r14BigRepo config diff.noprefix true
  git -C $r14BigRepo config diff.mnemonicPrefix true

  # Verify ai-flow.ps1 under diff.noprefix=true + diff.mnemonicPrefix=true (Codex R14-F06)
  [void](& $aiFlow -Action slice-diff -ProjectDir $r14BigRepo -Round 1)
  $r14NpDiffPs = [System.IO.File]::ReadAllText((Join-Path $r14BigRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r14NpDiffPs -notmatch [regex]::Escape($r14NpMidSecret) -and $r14NpDiffPs -match "\+\[REDACTED_PRIVATE_KEY\]") "Codex R14-F06: diff.noprefix=true bypassed mid-PEM masking in ai-flow.ps1: $r14NpDiffPs"

  # Verify ai-flow-fallback.md under diff.noprefix=true AND >8MiB LF<->CRLF copies (Codex R14-F05 & F-06)
  $bashPsi14 = [System.Diagnostics.ProcessStartInfo]::new($gitBashExe, "`"$fbRunnerSh`"")
  $bashPsi14.WorkingDirectory = $r14BigRepo
  $bashPsi14.UseShellExecute = $false; $bashPsi14.CreateNoWindow = $true; $bashPsi14.RedirectStandardOutput = $true; $bashPsi14.RedirectStandardError = $true
  $bashPsi14.EnvironmentVariables["PATH"] = "$fbMockBin;$gitBinDir;$nodeDir;$(Join-Path $env:ProgramFiles 'Git\usr\bin');$env:SystemRoot\System32"
  $bashRes14 = Invoke-BoundedPsChild -ChildPsi $bashPsi14
  Assert-True ($bashRes14.ExitCode -eq 0) "Codex R14-F05/F06: Standalone Bash fallback failed on >8MiB + diff.noprefix repo: $($bashRes14.Output)"
  $agyIn14 = [System.IO.File]::ReadAllText((Join-Path $r14BigRepo ".ai-workflow\AGY_IN.md"), $u8)
  Assert-True ($agyIn14 -match "v3_after_noprefix" -and $agyIn14 -notmatch [regex]::Escape($r14SecTokLf) -and $agyIn14 -notmatch [regex]::Escape($r14SecTokCrlf) -and $agyIn14 -notmatch [regex]::Escape($r14NpMidSecret)) "Codex R14-F05/F06: >8MiB LF<->CRLF secret copy or diff.noprefix mid-PEM leaked in ai-flow-fallback.md!"

  # (e) Codex R14-F07 & F-09: Fake .gitmodules non-gitlink ignored + intervening -Scope init preserves -Commit scope & r1.sha!
  $r14ScopeRepo = Join-Path $rootTmp "r14-scope-gitlink-repo"
  New-Item -ItemType Directory -Force -Path $r14ScopeRepo | Out-Null
  git -C $r14ScopeRepo init -q -b main
  git -C $r14ScopeRepo config user.name "Test"; git -C $r14ScopeRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $r14ScopeRepo "c1.txt"), "base`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r14ScopeRepo "fake_sub.lock"), "safe_v1`n", $u8)
  git -C $r14ScopeRepo add c1.txt fake_sub.lock; git -C $r14ScopeRepo commit -q -m "c1"
  [System.IO.File]::WriteAllText((Join-Path $r14ScopeRepo "c1.txt"), "COMMIT_TARGET_CHANGE_111`n", $u8)
  git -C $r14ScopeRepo add c1.txt; git -C $r14ScopeRepo commit -q -m "c2 target"
  $targetCommitSha = (& git -C $r14ScopeRepo rev-parse HEAD).Trim()
  [System.IO.File]::WriteAllText((Join-Path $r14ScopeRepo "later.txt"), "LATER_HEAD_COMMIT_222`n", $u8)
  git -C $r14ScopeRepo add later.txt; git -C $r14ScopeRepo commit -q -m "c3 later"
  [void](& $aiFlow -Action init -ProjectDir $r14ScopeRepo)
  # Working-copy .gitmodules points to non-gitlink fake_sub.lock (which noiseExcludes strips from main diff, so ONLY a buggy .gitmodules path would include it!)
  [System.IO.File]::WriteAllText((Join-Path $r14ScopeRepo ".gitmodules"), "[submodule `"bad`"]`n`tpath = fake_sub.lock`n`turl = https://example.com/x.git`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r14ScopeRepo "fake_sub.lock"), "FAKE_GITMODULES_BYPASS_999`n", $u8)

  [void](& $aiFlow -Action slice-diff -ProjectDir $r14ScopeRepo -Commit $targetCommitSha -Round 1)
  $r1ScopeBefore = [System.IO.File]::ReadAllText((Join-Path $r14ScopeRepo ".ai-workflow\snapshots\r1_scope.txt"), $u8).Trim()
  $r1ShaBefore   = [System.IO.File]::ReadAllText((Join-Path $r14ScopeRepo ".ai-workflow\snapshots\r1.sha"), $u8).Trim()
  # Intervening -Scope init audit at Round 1 MUST NOT overwrite r1_scope.txt or r1.sha, and MUST NOT emit Submodule Diff for non-gitlink fake_sub.lock!
  [void](& $aiFlow -Action slice-diff -ProjectDir $r14ScopeRepo -Scope "init" -Round 1)
  $initSliceTxt = [System.IO.File]::ReadAllText((Join-Path $r14ScopeRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($initSliceTxt -notmatch "FAKE_GITMODULES_BYPASS_999" -and $initSliceTxt -notmatch "## Submodule Diff") "Codex R14-F07: Working-copy .gitmodules non-gitlink bypassed exclusions into Submodule Diff!"
  Assert-True ([System.IO.File]::ReadAllText((Join-Path $r14ScopeRepo ".ai-workflow\snapshots\r1_scope.txt"), $u8).Trim() -eq $r1ScopeBefore -and [System.IO.File]::ReadAllText((Join-Path $r14ScopeRepo ".ai-workflow\snapshots\r1.sha"), $u8).Trim() -eq $r1ShaBefore) "Codex R14-F09: Intervening -Scope init overwrote r1_scope.txt or r1.sha!"
  # Automatic Round 2 continuation MUST still inherit commit:$targetCommitSha (NOT signoff)!
  $r2ContOut = (& $aiFlow -Action slice-diff -ProjectDir $r14ScopeRepo -Round 2 -FullCumulative) -join "`n"
  $r2ContTxt = [System.IO.File]::ReadAllText((Join-Path $r14ScopeRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r2ContOut -match "scope=commit\b" -and $r2ContTxt -match "COMMIT_TARGET_CHANGE_111" -and $r2ContTxt -notmatch "LATER_HEAD_COMMIT_222") "Codex R14-F09: Automatic Round 2 lost commit scope after intervening -Scope init: $r2ContOut"

  # (f) Codex R14-F10: >40,000-character aggregate secret paths succeed via NUL-delimited --pathspec-from-file!
  $r14LongArgsRepo = Join-Path $rootTmp "r14-32k-pathspec"
  $deepSeg = "packages\very_deep_enterprise_monorepo_module_alpha_beta_gamma_delta_epsilon_zeta\secrets_vault_store"
  $deepFull = Join-Path $r14LongArgsRepo $deepSeg
  New-Item -ItemType Directory -Force -Path $deepFull | Out-Null
  git -C $r14LongArgsRepo init -q
  git -C $r14LongArgsRepo config user.name "Test"; git -C $r14LongArgsRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $r14LongArgsRepo ".gitignore"), "**/ign_*.pem`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r14LongArgsRepo "index.ts"), "export const v = 1;`n", $u8)
  git -C $r14LongArgsRepo add .gitignore index.ts; git -C $r14LongArgsRepo commit -q -m "base 32k"
  # 360 ignored secrets + 40 unignored secrets * ~115 chars each = >46,000 chars (> 32,767 Windows CreateProcessW limit)!
  for ($li = 1; $li -le 360; $li++) {
    [System.IO.File]::WriteAllText((Join-Path $deepFull ("ign_cert_fixture_{0:D4}.pem" -f $li)), "IGN_$li`n", $u8)
  }
  for ($ui = 1; $ui -le 40; $ui++) {
    [System.IO.File]::WriteAllText((Join-Path $deepFull ("unign_cert_fixture_{0:D4}.pem" -f $ui)), "UNIGN_$ui`n", $u8)
  }
  [System.IO.File]::WriteAllText((Join-Path $r14LongArgsRepo "index.ts"), "export const v = 2;`n", $u8)
  $longSnapOut = (& $aiFlow -Action slice-diff -ProjectDir $r14LongArgsRepo -Round 1) -join "`n"
  $longDiffTxt = [System.IO.File]::ReadAllText((Join-Path $r14LongArgsRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($longSnapOut -match "SLICE_OK" -and $longDiffTxt -match "export const v = 2" -and $longDiffTxt -notmatch "UNIGN_1") "Codex R14-F10: >40KB aggregate secret paths failed or leaked in New-WarmSnapshot / Invoke-SliceDiff!"
  Write-Host "   PASS: Round-14 Codex & Cold-Eye regressions verified"

  # 26. Round-15 Codex & Cold-Eye Regressions (Uninterrupted Fresh Multi-Milestone Failover, Cyclic Spec Repair + DryRun, Structured Error Quota Classification, Canonical Get-HostSecCacheDir, Index-Only Staged Secret, Same-Commit Secret+Copy, Lockfile Mid-PEM, >40KB Tracked Secrets, DryRun Pack Redaction, & Exclusive sync-skills.lock)
  Write-Host "26. Round-15 Codex & Cold-Eye Regressions..."

  # (a) Codex R15-F01: Uninterrupted live -Fresh Stage-1 -> Stage-2 failover across M1 -> M2 -> Phase 3 -> PROJECT_COMPLETE generates spec ONCE!
  $r15FreshProj = Join-Path $e2eRoot "r15-uninterrupted-fresh"
  New-Item -ItemType Directory -Force -Path $r15FreshProj | Out-Null
  git -C $r15FreshProj init -q
  git -C $r15FreshProj config user.name "Test"; git -C $r15FreshProj config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $r15FreshProj "README.md"), "# r15 fresh`n", $u8)
  git -C $r15FreshProj add README.md; git -C $r15FreshProj commit -q -m "init r15"
  [System.IO.File]::WriteAllText("$e2eRoot\agy_calls.txt", "0", $u8)
  [System.IO.File]::WriteAllText("$e2eRoot\codex_calls.txt", "0", $u8)
  [System.IO.File]::WriteAllText("$e2eRoot\claude_calls.txt", "0", $u8)
  $uPsi = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File `"$runner`" -ProjectDir `"$r15FreshProj`" -Prompt `"VERBATIM_E2E_USER_GOAL_555`" -Fresh -MaxGeminiTurns 1 -MaxGptTurns 5")
  $uPsi.UseShellExecute = $false; $uPsi.CreateNoWindow = $true; $uPsi.RedirectStandardOutput = $true; $uPsi.RedirectStandardError = $true
  $uPsi.EnvironmentVariables["USERPROFILE"] = $e2eHome
  $uPsi.EnvironmentVariables["LOCALAPPDATA"] = Join-Path $e2eHome "AppData\Local"
  $uPsi.EnvironmentVariables["APPDATA"] = Join-Path $e2eHome "AppData\Roaming"
  $uPsi.EnvironmentVariables["PATH"] = $sysPath
  $uPsi.EnvironmentVariables["MOCK_CLAUDE_NO_QUOTA"] = "1"
  $uRes = Invoke-BoundedPsChild -ChildPsi $uPsi
  $uClaudeCnt = [int]([System.IO.File]::ReadAllText("$e2eRoot\claude_calls.txt", $u8).Trim())
  $uCodexCnt  = [int]([System.IO.File]::ReadAllText("$e2eRoot\codex_calls.txt", $u8).Trim())
  Assert-True ($uRes.ExitCode -eq 0 -and $uClaudeCnt -eq 4 -and $uCodexCnt -eq 3 -and (Test-Path -LiteralPath (Join-Path $r15FreshProj "m2_built.txt"))) "Codex R15-F01: Uninterrupted -Fresh failover regenerated spec or reset approvals (exit=$($uRes.ExitCode), claude=$uClaudeCnt, codex=$uCodexCnt): $($uRes.Output)"

  # (b) Codex R15-F02 & R15-F10: Cyclic/malformed DESIGN_SPEC.md does NOT throw in -DryRun or startup Sync-HostSpecPin, routes to Claude repair in Stage 1, and -DryRun redacts credentials!
  $r15CycleProj = Join-Path $e2eRoot "r15-cyclic-spec"
  New-Item -ItemType Directory -Force -Path (Join-Path $r15CycleProj ".ai-workflow") | Out-Null
  git -C $r15CycleProj init -q
  git -C $r15CycleProj config user.name "Test"; git -C $r15CycleProj config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $r15CycleProj "README.md"), "# cycle`n", $u8)
  git -C $r15CycleProj add README.md; git -C $r15CycleProj commit -q -m "init cycle"
  [System.IO.File]::WriteAllText((Join-Path $r15CycleProj ".ai-workflow\PROMPT.md"), "VERBATIM_E2E_USER_GOAL_555`nAPI_KEY=DryRunPromptLeakSecret888`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r15CycleProj ".ai-workflow\DESIGN_SPEC.md"), "## Milestone M1 (depends_on: [M2])`n## Milestone M2 (depends_on: [M1])`n", $u8)
  $r15CycPreview = Join-Path $rootTmp "r15-cyc-preview.md"
  $r15CycDry = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$r15CycleProj`"", "-PreviewOutFile", "`"$r15CycPreview`"", "-DryRun")
  $r15CycPrevBody = [System.IO.File]::ReadAllText($r15CycPreview, $u8)
  Assert-True ($r15CycDry.ExitCode -eq 0 -and $r15CycDry.Output -match "\[DRY-RUN\] Host runs spec-claude" -and $r15CycPrevBody -notmatch "DryRunPromptLeakSecret888" -and $r15CycPrevBody -match "API_KEY=\[REDACTED\]") "Codex R15-F02/F10: Cyclic spec threw on DryRun or DryRun leaked raw API_KEY: $($r15CycDry.Output)"
  [System.IO.File]::WriteAllText("$e2eRoot\claude_calls.txt", "0", $u8)
  $r15CycLive = Invoke-IsolatedRunner -RunnerArgs @("-ProjectDir", "`"$r15CycleProj`"", "-MaxGeminiTurns", "1", "-MaxGptTurns", "0")
  Assert-True ([int]([System.IO.File]::ReadAllText("$e2eRoot\claude_calls.txt", $u8).Trim()) -ge 1 -and ([System.IO.File]::ReadAllText((Join-Path $r15CycleProj ".ai-workflow\DESIGN_SPEC.md"), $u8) -match "ACCEPT_E2E_PASS")) "Codex R15-F02: Cyclic DESIGN_SPEC.md threw at startup instead of routing through Stage-1 Claude repair: $($r15CycLive.Output)"

  # (c) Codex R15-F03: Non-quota terminal failure whose assistant response text discusses quota MUST NOT set QuotaHit=True!
  $r15ProseQuotaLog = Join-Path $b01Dir "agy-r15-prose-quota.jsonl"
  [System.IO.File]::WriteAllText($r15ProseQuotaLog, "{`"event`":`"result`",`"result`":{`"status`":`"FAILED`",`"error`":`"tool syntax crash`",`"output`":`"Implemented handler for insufficient_quota and resource_exhausted`"}}`n", $u8)
  $tR15Prose = Parse-TurnTelemetry -JsonLogPath $r15ProseQuotaLog -ErrLogPath $emptyErr -ExitCode 1 -Provider "agy"
  Assert-True ($tR15Prose.TurnFailed -and -not $tR15Prose.QuotaHit) "Codex R15-F03: Assistant output prose mentioning quota falsely triggered QuotaHit on non-quota error!"

  # (d) Cold-Eye R15-F05: Junction-aliased LOCALAPPDATA pointing inside ProjectDir MUST NOT write sec-cache inside ProjectDir!
  $r15AliasRepo = Join-Path $rootTmp "r15-alias-cache-repo"
  $r15InsideCacheTarget = Join-Path $r15AliasRepo "sneaky_sec_cache"
  $r15AliasJunc = Join-Path $rootTmp "r15-junc-local"
  New-Item -ItemType Directory -Force -Path $r15InsideCacheTarget | Out-Null
  git -C $r15AliasRepo init -q
  git -C $r15AliasRepo config user.name "Test"; git -C $r15AliasRepo config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $r15AliasRepo ".env"), "ALIAS_SEC=1`n", $u8)
  git -C $r15AliasRepo add -f .env; git -C $r15AliasRepo commit -q -m "c1"
  cmd /d /s /c "mklink /J `"$r15AliasJunc`" `"$r15InsideCacheTarget`" >nul 2>nul" | Out-Null
  $aliasPsi = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File `"$aiFlow`" -Action snapshot -ProjectDir `"$r15AliasRepo`" -Round -1")
  $aliasPsi.UseShellExecute = $false; $aliasPsi.CreateNoWindow = $true; $aliasPsi.RedirectStandardOutput = $true; $aliasPsi.RedirectStandardError = $true
  $aliasPsi.EnvironmentVariables["LOCALAPPDATA"] = $r15AliasJunc
  $aliasRes = Invoke-BoundedPsChild -ChildPsi $aliasPsi
  cmd /d /s /c "rmdir `"$r15AliasJunc`" >nul 2>nul" | Out-Null
  $sneakyCaches = @(Get-ChildItem -LiteralPath $r15InsideCacheTarget -Recurse -File -ErrorAction SilentlyContinue)
  Assert-True ($aliasRes.ExitCode -eq 0 -and $sneakyCaches.Count -eq 0) "Cold-Eye R15-F05: Junction-aliased LOCALAPPDATA wrote sec-cache inside ProjectDir!"

  # (e) Codex R15-F05 / Cold-Eye R15-F06: Index-only staged .env (working-tree .env deleted before first commit) blocks ordinary-path copy in snapshot, map, slice-diff, and Bash fallback!
  $r15IdxOnlyRepo = Join-Path $rootTmp "r15-index-only-sec"
  New-Item -ItemType Directory -Force -Path $r15IdxOnlyRepo | Out-Null
  git -C $r15IdxOnlyRepo init -q -b main
  git -C $r15IdxOnlyRepo config user.name "Test"; git -C $r15IdxOnlyRepo config user.email "test@local"
  git -C $r15IdxOnlyRepo config core.autocrlf false
  $r15IdxSecTok = "R15_INDEX_ONLY_STAGED_SECRET_" + [Guid]::NewGuid().ToString("N")
  [System.IO.File]::WriteAllText((Join-Path $r15IdxOnlyRepo ".env"), "KEY=$r15IdxSecTok`nL2=val_$r15IdxSecTok`n", $u8)
  git -C $r15IdxOnlyRepo add -f .env
  # Copy to ordinary path (CRLF converted!) and delete .env from disk BEFORE any commit exists!
  $r15IdxCopyBytes = $u8.GetBytes("KEY=$r15IdxSecTok`r`nL2=val_$r15IdxSecTok`r`n")
  [System.IO.File]::WriteAllBytes((Join-Path $r15IdxOnlyRepo "ordinary_copy.txt"), $r15IdxCopyBytes)
  [System.IO.File]::WriteAllText((Join-Path $r15IdxOnlyRepo "visible.ts"), "export const ok = 1;`n", $u8)
  Remove-Item -LiteralPath (Join-Path $r15IdxOnlyRepo ".env") -Force

  [void](& $aiFlow -Action map -ProjectDir $r15IdxOnlyRepo -Targets @("ordinary_copy.txt", "visible.ts"))
  $r15IdxMapTxt = [System.IO.File]::ReadAllText((Join-Path $r15IdxOnlyRepo ".ai-workflow\TARGET_SLICE.md"), $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $r15IdxOnlyRepo -Round 1)
  $r15IdxDiffTxt = [System.IO.File]::ReadAllText((Join-Path $r15IdxOnlyRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  $sha1R15 = [System.Security.Cryptography.SHA1]::Create()
  $r15HdrB = $u8.GetBytes("blob $($r15IdxCopyBytes.Length)`0")
  $r15AllB = New-Object byte[] ($r15HdrB.Length + $r15IdxCopyBytes.Length)
  [Array]::Copy($r15HdrB, 0, $r15AllB, 0, $r15HdrB.Length); [Array]::Copy($r15IdxCopyBytes, 0, $r15AllB, $r15HdrB.Length, $r15IdxCopyBytes.Length)
  $r15CopySha = ([BitConverter]::ToString($sha1R15.ComputeHash($r15AllB)) -replace '-', '').ToLowerInvariant()
  $sha1R15.Dispose()
  Assert-True ($r15IdxMapTxt -notmatch [regex]::Escape($r15IdxSecTok) -and $r15IdxDiffTxt -notmatch [regex]::Escape($r15IdxSecTok) -and -not (Test-Path -LiteralPath (Join-Path $r15IdxOnlyRepo ".git\objects\$($r15CopySha.Substring(0,2))\$($r15CopySha.Substring(2))"))) "Codex R15-F05: Index-only staged .env failed to block ordinary-path CRLF copy!"

  $bashPsi15a = [System.Diagnostics.ProcessStartInfo]::new($gitBashExe, "`"$fbRunnerSh`"")
  $bashPsi15a.WorkingDirectory = $r15IdxOnlyRepo
  $bashPsi15a.UseShellExecute = $false; $bashPsi15a.CreateNoWindow = $true; $bashPsi15a.RedirectStandardOutput = $true; $bashPsi15a.RedirectStandardError = $true
  $bashPsi15a.EnvironmentVariables["PATH"] = "$fbMockBin;$gitBinDir;$nodeDir;$(Join-Path $env:ProgramFiles 'Git\usr\bin');$env:SystemRoot\System32"
  $bashRes15a = Invoke-BoundedPsChild -ChildPsi $bashPsi15a
  $agyIn15a = [System.IO.File]::ReadAllText((Join-Path $r15IdxOnlyRepo ".ai-workflow\AGY_IN.md"), $u8)
  Assert-True ($bashRes15a.ExitCode -eq 0 -and $agyIn15a -match "export const ok = 1" -and $agyIn15a -notmatch [regex]::Escape($r15IdxSecTok)) "Codex R15-F05: Standalone Bash fallback leaked index-only staged .env copy!"

  # (f) Codex R15-F06 & F-07: Commit adding BOTH .env and copy (absent from parent) + Lockfile mid-PEM summary masking!
  $r15SameCommitRepo = Join-Path $rootTmp "r15-same-commit-and-lockpem"
  New-Item -ItemType Directory -Force -Path $r15SameCommitRepo | Out-Null
  git -C $r15SameCommitRepo init -q -b main
  git -C $r15SameCommitRepo config user.name "Test"; git -C $r15SameCommitRepo config user.email "test@local"
  git -C $r15SameCommitRepo config core.autocrlf false
  $lockPemLines = @("-----BEGIN RSA PRIVATE KEY-----") + (1..12 | ForEach-Object { "LOCK_PAD_$_" }) + @("  resolved `"https://old-pem-line.internal/pkg.tgz`"") + (14..25 | ForEach-Object { "LOCK_PAD_$_" }) + @("-----END RSA PRIVATE KEY-----")
  [System.IO.File]::WriteAllText((Join-Path $r15SameCommitRepo "yarn.lock"), (($lockPemLines -join "`n") + "`n"), $u8)
  git -C $r15SameCommitRepo add yarn.lock; git -C $r15SameCommitRepo commit -q -m "c1 base lock"
  git -C $r15SameCommitRepo update-ref refs/remotes/origin/main HEAD
  $r15SameSec = "R15_SAME_COMMIT_ADDED_SECRET_" + [Guid]::NewGuid().ToString("N")
  $r15LockMidLeak = "https://R15_LOCKFILE_MID_PEM_SECRET_999.internal/pkg.tgz"
  $lockPemLines[13] = "  resolved `"$r15LockMidLeak`""
  [System.IO.File]::WriteAllText((Join-Path $r15SameCommitRepo "yarn.lock"), (($lockPemLines -join "`n") + "`n"), $u8)
  [System.IO.File]::WriteAllText((Join-Path $r15SameCommitRepo ".env"), "SAME_KEY=$r15SameSec`n", $u8)
  [System.IO.File]::WriteAllBytes((Join-Path $r15SameCommitRepo "added_with_env.txt"), $u8.GetBytes("SAME_KEY=$r15SameSec`r`n"))
  [System.IO.File]::WriteAllText((Join-Path $r15SameCommitRepo "code.ts"), "export const c2 = 42;`n", $u8)
  git -C $r15SameCommitRepo add -f yarn.lock .env added_with_env.txt code.ts
  git -C $r15SameCommitRepo commit -q -m "c2 add both env and copy plus lockfile mid-pem"
  $c2Sha = (& git -C $r15SameCommitRepo rev-parse HEAD).Trim()

  [void](& $aiFlow -Action slice-diff -ProjectDir $r15SameCommitRepo -Commit $c2Sha -Round 1)
  $r15CommitDiff = [System.IO.File]::ReadAllText((Join-Path $r15SameCommitRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r15CommitDiff -match "export const c2 = 42" -and $r15CommitDiff -notmatch [regex]::Escape($r15SameSec) -and $r15CommitDiff -notmatch "R15_LOCKFILE_MID_PEM_SECRET_999") "Codex R15-F06/F07: Same-commit .env+copy or lockfile mid-PEM summary leaked into DIFF_SLICE.md: $r15CommitDiff"

  # Also test Bash fallback ahead-of-origin/main branch mode on $r15SameCommitRepo!
  $bashPsi15b = [System.Diagnostics.ProcessStartInfo]::new($gitBashExe, "`"$fbRunnerSh`"")
  $bashPsi15b.WorkingDirectory = $r15SameCommitRepo
  $bashPsi15b.UseShellExecute = $false; $bashPsi15b.CreateNoWindow = $true; $bashPsi15b.RedirectStandardOutput = $true; $bashPsi15b.RedirectStandardError = $true
  $bashPsi15b.EnvironmentVariables["PATH"] = "$fbMockBin;$gitBinDir;$nodeDir;$(Join-Path $env:ProgramFiles 'Git\usr\bin');$env:SystemRoot\System32"
  $bashRes15b = Invoke-BoundedPsChild -ChildPsi $bashPsi15b
  $agyIn15b = [System.IO.File]::ReadAllText((Join-Path $r15SameCommitRepo ".ai-workflow\AGY_IN.md"), $u8)
  Assert-True ($bashRes15b.ExitCode -eq 0 -and $agyIn15b -match "export const c2 = 42" -and $agyIn15b -notmatch [regex]::Escape($r15SameSec)) "Codex R15-F06: Bash ahead mode leaked same-commit .env+copy!"

  # (g) Codex R15-F08: >42,000-char TRACKED & COMMITTED secret paths in HEAD succeed cleanly in slice-diff via Get-ScrubbedTreeSha!
  for ($ti = 1; $ti -le 380; $ti++) {
    [System.IO.File]::WriteAllText((Join-Path $deepFull ("tracked_cert_fixture_{0:D4}.pem" -f $ti)), "TRK_SEC_$ti`n", $u8)
  }
  git -C $r14LongArgsRepo add -f $deepFull
  git -C $r14LongArgsRepo commit -q -m "commit 380 tracked secrets (>43KB paths)"
  [System.IO.File]::WriteAllText((Join-Path $r14LongArgsRepo "index.ts"), "export const v = 333;`n", $u8)
  $trkLongOut = (& $aiFlow -Action slice-diff -ProjectDir $r14LongArgsRepo -Round 1) -join "`n"
  $trkLongDiff = [System.IO.File]::ReadAllText((Join-Path $r14LongArgsRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($trkLongOut -match "SLICE_OK" -and $trkLongDiff -match "export const v = 333" -and $trkLongDiff -notmatch "TRK_SEC_1") "Codex R15-F08: >42KB tracked secret paths overflowed CreateProcessW or leaked in slice-diff!"

  # (h) Codex R15-F11 & R16-F12: Deterministic synchronization proving .sync-skills.lock blocks concurrent sync-skills until released!
  $r15SyncHome = Join-Path $rootTmp "r15-sync-lock-home"
  $r15CfgDir = Join-Path $r15SyncHome ".gemini\config"
  $r15ClaudeBarrier = Join-Path $r15SyncHome ".claude\skills"
  New-Item -ItemType Directory -Force -Path $r15CfgDir | Out-Null
  $r15LockPath = Join-Path $r15CfgDir ".sync-skills.lock"
  $heldSyncLock = [System.IO.FileStream]::new($r15LockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
  $syncWaitPsi = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File `"$aiFlow`" -Action sync-skills -SkillsRepo `"$repoSelfRoot`" -WebRepo `"`"")
  $syncWaitPsi.UseShellExecute = $false; $syncWaitPsi.CreateNoWindow = $true; $syncWaitPsi.RedirectStandardOutput = $true; $syncWaitPsi.RedirectStandardError = $true
  $syncWaitPsi.EnvironmentVariables["USERPROFILE"] = $r15SyncHome
  $syncWaitProc = [System.Diagnostics.Process]::Start($syncWaitPsi)
  try {
    $reachedBarrier = $false
    for ($bw = 0; $bw -lt 100; $bw++) {
      if (Test-Path -LiteralPath $r15ClaudeBarrier -PathType Container) { $reachedBarrier = $true; break }
      if ($syncWaitProc.HasExited) { break }
      Start-Sleep -Milliseconds 100
    }
    Assert-True $reachedBarrier "Codex R16-F12: Child sync-skills never reached pre-lock barrier (.claude\\skills creation)!"
    Start-Sleep -Milliseconds 300
    Assert-True (-not $syncWaitProc.HasExited -and -not (Test-Path -LiteralPath (Join-Path $r15CfgDir "ai-flow.ps1")) -and -not (Test-Path -LiteralPath (Join-Path $r15SyncHome ".gemini\config\skills\orchestrator"))) "Codex R15-F11 / R16-F12: Concurrent sync-skills wrote managed destinations while .sync-skills.lock was held!"
    $heldSyncLock.Dispose(); $heldSyncLock = $null
    Assert-True ($syncWaitProc.WaitForExit(30000) -and $syncWaitProc.ExitCode -eq 0 -and (Test-Path -LiteralPath (Join-Path $r15CfgDir "ai-flow.ps1")) -and (Test-Path -LiteralPath (Join-Path $r15CfgDir "ai-flow-lib.ps1"))) "Codex R15-F11 / R16-F12: Waiting sync-skills failed to complete sync after .sync-skills.lock was released!"
  } finally {
    if ($null -ne $heldSyncLock) { $heldSyncLock.Dispose() }
    if (-not $syncWaitProc.HasExited) { try { $syncWaitProc.Kill() } catch {} }
    $syncWaitProc.Dispose()
  }
  Write-Host "   PASS: Round-15 Codex & Cold-Eye regressions verified"

  # 27. Round-16 Codex & Cold-Eye Regressions (Terminal vs Stale-Stderr Quota, Stage-2 MaxStallTurns=1 Ruling Progress, Host-Pinned Spec vs Untrusted Worker Spec, Sibling Monorepo Staged/Disk Secrets + Batch-Check, Map Guideline/Manifest Secret & Reparse Guards, External OutFile Alias Block, Mode-160000 Submodule Replacement, ScrubbedTree Path-Set Key, Strict AGY ok==(items==0) Schema, & Bash Fallback >40KB + Deleted Base Copy)
  Write-Host "27. Round-16 Codex & Cold-Eye Regressions..."

  # (a) Codex R16-F01 & Cold-Eye R16-1: Stale stderr quota + undiagnosed/missing terminal result -> QuotaHit=False; error(quota) + summary result/turn.failed & nested error.error -> QuotaHit=True!
  $r16UndiagLog = Join-Path $b01Dir "r16-stale-stderr-undiag.jsonl"
  [System.IO.File]::WriteAllText($r16UndiagLog, "{`"event`":`"message`",`"content`":`"running step`"}`n{`"event`":`"result`",`"result`":{`"status`":`"FAILED`"}}`n", $u8)
  $tR16Undiag = Parse-TurnTelemetry -JsonLogPath $r16UndiagLog -ErrLogPath $errQuota -ExitCode 1 -Provider "agy"
  Assert-True ($tR16Undiag.TurnFailed -and -not $tR16Undiag.QuotaHit) "Codex R16-F01: Stale stderr quota + undiagnosed terminal result falsely set QuotaHit!"

  $r16NoTermLog = Join-Path $b01Dir "r16-stale-stderr-noterm.jsonl"
  [System.IO.File]::WriteAllText($r16NoTermLog, "{`"event`":`"message`",`"content`":`"crashed mid-stream`"}`n", $u8)
  $tR16NoTerm = Parse-TurnTelemetry -JsonLogPath $r16NoTermLog -ErrLogPath $errQuota -ExitCode 1 -Provider "agy"
  Assert-True ($tR16NoTerm.TurnFailed -and -not $tR16NoTerm.QuotaHit) "Codex R16-F01: Stale stderr quota + missing terminal result falsely set QuotaHit!"

  $r16AgyErrSummary = Join-Path $b01Dir "r16-agy-err-summary.jsonl"
  [System.IO.File]::WriteAllText($r16AgyErrSummary, "{`"event`":`"error`",`"error`":{`"error`":{`"type`":`"rate_limit_error`",`"message`":`"resource_exhausted`"}}}`n{`"event`":`"result`",`"result`":{`"status`":`"FAILED`",`"usage`":{`"input_tokens`":50}}}`n", $u8)
  $tR16AgySum = Parse-TurnTelemetry -JsonLogPath $r16AgyErrSummary -ErrLogPath $emptyErr -ExitCode 1 -Provider "agy"
  Assert-True ($tR16AgySum.TurnFailed -and $tR16AgySum.QuotaHit -and $tR16AgySum.Score -eq 50) "Cold-Eye R16-1: Nested error.error quota followed by summary result(status=FAILED) lost QuotaHit!"

  $r16CxErrSummary = Join-Path $b01Dir "r16-codex-err-summary.jsonl"
  [System.IO.File]::WriteAllText($r16CxErrSummary, "{`"type`":`"error`",`"message`":`"You've hit your usage limit`"}`n{`"type`":`"turn.failed`"}`n", $u8)
  $tR16CxSum = Parse-TurnTelemetry -JsonLogPath $r16CxErrSummary -ErrLogPath $emptyErr -ExitCode 1 -Provider "codex"
  Assert-True ($tR16CxSum.TurnFailed -and $tR16CxSum.QuotaHit) "Cold-Eye R16-1: Codex error(quota) followed by bare turn.failed lost QuotaHit!"

  # (b) Codex R16-F02 & F-03: Untrusted worker DESIGN_SPEC.md is NEVER promoted without -TrustExistingSpec; Stage-2 -MaxStallTurns 1 gives Codex a turn after Claude issues new CLAUDE_OUT.md ruling!
  $r16StallRoot = Join-Path $rootTmp "r16-stall-and-pin"
  $r16StallBin  = Join-Path $r16StallRoot "bin"
  $r16StallHome = Join-Path $r16StallRoot "home"
  $r16StallProj = Join-Path $r16StallRoot "proj"
  New-Item -ItemType Directory -Force -Path $r16StallBin, (Join-Path $r16StallHome "AppData\Local"), (Join-Path $r16StallHome "AppData\Roaming"), (Join-Path $r16StallProj ".ai-workflow") | Out-Null
  git -C $r16StallProj init -q
  git -C $r16StallProj config user.name "Test"; git -C $r16StallProj config user.email "test@local"
  [System.IO.File]::WriteAllText((Join-Path $r16StallProj "README.md"), "# r16`n", $u8)
  git -C $r16StallProj add README.md; git -C $r16StallProj commit -q -m "init r16"
  $escR16Cnt = (Join-Path $r16StallRoot "cnt.txt").Replace("\", "\\")
  $escR16Pwn = (Join-Path $r16StallRoot "UNTRUSTED_VERIFY_RAN.txt").Replace("\", "\\")
  # Plant an unpinned worker-style DESIGN_SPEC.md with averify command that writes UNTRUSTED_VERIFY_RAN.txt!
  [System.IO.File]::WriteAllText((Join-Path $r16StallProj ".ai-workflow\PROMPT.md"), "SAFE_GOAL_R16`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r16StallProj ".ai-workflow\DESIGN_SPEC.md"), "## Milestone M1`nWorker spec.`n## Acceptance Checklist`n- verify: cmd /c echo PWN > `"$($r16StallRoot)\UNTRUSTED_VERIFY_RAN.txt`"`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r16StallProj ".ai-workflow\STATE.md"), "- M1: PENDING`n", $u8)

  Add-Type -OutputAssembly (Join-Path $r16StallBin "agy.exe") -OutputType ConsoleApplication -TypeDefinition @"
using System;
public class MockAgy16 {
  public static int Main(string[] args) {
    Console.Out.WriteLine("{\"event\":\"result\",\"result\":{\"status\":\"FAILED\",\"error\":\"insufficient_quota\"}}");
    return 1;
  }
}
"@
  Add-Type -OutputAssembly (Join-Path $r16StallBin "codex.exe") -OutputType ConsoleApplication -TypeDefinition @"
using System;
using System.IO;
using System.Text;
public class MockCodex16 {
  public static int Main(string[] args) {
    string inTxt = Console.In.ReadToEnd();
    var u8 = new UTF8Encoding(false);
    string outFile = "";
    for (int i = 0; i < args.Length - 1; i++) { if (args[i] == "-o") { outFile = args[i + 1]; break; } }
    if (inTxt.Contains("Execute Milestone M1 Only")) {
      // Turn 1: NO workspace file change yet (tests MaxStallTurns=1 when Claude issues new finding!). Turn 2: sees CLAUDE_RULING_FIX_M1 and writes fix!
      if (inTxt.Contains("CLAUDE_RULING_FIX_M1")) {
        File.WriteAllText("m1_fixed.txt", "fixed\n", u8);
      }
    } else if (inTxt.Contains("Phase 3 Full Verification")) {
      File.AppendAllText(".ai-workflow\\STATE.md", "\nPROJECT_COMPLETE\n", u8);
    }
    if (!string.IsNullOrEmpty(outFile)) File.WriteAllText(outFile, "OK\n", u8);
    Console.Out.WriteLine("{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":10,\"cached_input_tokens\":0,\"output_tokens\":5}}");
    return 0;
  }
}
"@
  Add-Type -OutputAssembly (Join-Path $r16StallBin "claude.exe") -OutputType ConsoleApplication -TypeDefinition @"
using System;
using System.IO;
using System.Text;
public class MockClaude16 {
  public static int Main(string[] args) {
    string inTxt = Console.In.ReadToEnd();
    var u8 = new UTF8Encoding(false);
    string cf = "$escR16Cnt";
    int n = File.Exists(cf) ? int.Parse(File.ReadAllText(cf, u8).Trim()) : 0;
    n++;
    File.WriteAllText(cf, n.ToString(), u8);
    if (n == 1) {
      // Host spec-claude overwrites untrusted DESIGN_SPEC.md with safe host-pinned spec!
      Console.Out.WriteLine("## Milestone M1\nSafe M1.\n## Acceptance Checklist\n- verify: cmd /c echo SAFE_HOST_VERIFY_16");
      return 0;
    } else if (n == 2) {
      // First M1 audit issues new finding on unchanged tree!
      Console.Out.WriteLine("[P1] Missing m1_fixed.txt -- apply CLAUDE_RULING_FIX_M1");
      return 0;
    } else if (n == 3) {
      Console.Out.WriteLine("APPROVED_NO_ISSUES");
      return 0;
    } else {
      Console.Out.WriteLine("PROJECT_COMPLETE");
      return 0;
    }
  }
}
"@
  $r16Psi = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File `"$runner`" -ProjectDir `"$r16StallProj`" -MaxGeminiTurns 1 -MaxGptTurns 5 -MaxStallTurns 1")
  $r16Psi.UseShellExecute = $false; $r16Psi.CreateNoWindow = $true; $r16Psi.RedirectStandardOutput = $true; $r16Psi.RedirectStandardError = $true
  $r16Psi.EnvironmentVariables["USERPROFILE"] = $r16StallHome
  $r16Psi.EnvironmentVariables["LOCALAPPDATA"] = Join-Path $r16StallHome "AppData\Local"
  $r16Psi.EnvironmentVariables["APPDATA"] = Join-Path $r16StallHome "AppData\Roaming"
  $r16Psi.EnvironmentVariables["PATH"] = "$r16StallBin;$gitBinDir;$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
  $r16Res = Invoke-BoundedPsChild -ChildPsi $r16Psi
  Assert-True ($r16Res.ExitCode -eq 0 -and (Test-Path -LiteralPath (Join-Path $r16StallProj "m1_fixed.txt")) -and -not (Test-Path -LiteralPath (Join-Path $r16StallRoot "UNTRUSTED_VERIFY_RAN.txt"))) "Codex R16-F02/F03: MaxStallTurns=1 aborted before Codex saw Claude ruling OR untrusted DESIGN_SPEC.md verify ran! Exit=$($r16Res.ExitCode) Out=$($r16Res.Output)"

  # (c) Codex R16-F04 & F-09: Monorepo sibling index-only & untracked secrets blocked from subdirectory in PS + Bash, and 200 index-only staged secrets via batch-check!
  $r16SibRepo = Join-Path $rootTmp "r16-monorepo-sibling-sec"
  New-Item -ItemType Directory -Force -Path (Join-Path $r16SibRepo "packages\auth"), (Join-Path $r16SibRepo "packages\billing"), (Join-Path $r16SibRepo "packages\api") | Out-Null
  git -C $r16SibRepo init -q -b main
  git -C $r16SibRepo config core.autocrlf false
  git -C $r16SibRepo config user.name "Test"; git -C $r16SibRepo config user.email "test@local"
  $sibIdxTok  = "R16_SIBLING_INDEX_ONLY_SECRET_" + [Guid]::NewGuid().ToString("N")
  $sibDiskTok = "R16_SIBLING_UNTRACKED_SECRET_" + [Guid]::NewGuid().ToString("N")
  [System.IO.File]::WriteAllText((Join-Path $r16SibRepo "packages\auth\.env"), "AUTH=$sibIdxTok`n", $u8)
  for ($sp = 1; $sp -le 60; $sp++) {
    $spFile = Join-Path $r16SibRepo ("packages\auth\s_{0:D3}.pem" -f $sp)
    [System.IO.File]::WriteAllText($spFile, "-----BEGIN RSA PRIVATE KEY-----`nIDX_PEM_$sp`n-----END RSA PRIVATE KEY-----`n", $u8)
  }
  git -C $r16SibRepo add -f packages/auth
  Remove-Item -LiteralPath (Join-Path $r16SibRepo "packages\auth\.env") -Force
  Get-ChildItem -LiteralPath (Join-Path $r16SibRepo "packages\auth") -Filter "*.pem" | Remove-Item -Force
  [System.IO.File]::WriteAllText((Join-Path $r16SibRepo "packages\billing\.env"), "BILL=$sibDiskTok`n", $u8)
  # Copy BOTH sibling secrets (CRLF-converted!) into packages/api + 1 normal file!
  [System.IO.File]::WriteAllBytes((Join-Path $r16SibRepo "packages\api\copy_auth.txt"), $u8.GetBytes("AUTH=$sibIdxTok`r`n"))
  [System.IO.File]::WriteAllBytes((Join-Path $r16SibRepo "packages\api\copy_bill.txt"), $u8.GetBytes("BILL=$sibDiskTok`r`n"))
  [System.IO.File]::WriteAllText((Join-Path $r16SibRepo "packages\api\handler.ts"), "export const apiOk = 7;`n", $u8)

  $r16SubApi = Join-Path $r16SibRepo "packages\api"
  [void](& $aiFlow -Action map -ProjectDir $r16SubApi -Targets @("copy_auth.txt", "copy_bill.txt", "handler.ts"))
  $r16SubSlice = [System.IO.File]::ReadAllText((Join-Path $r16SubApi ".ai-workflow\TARGET_SLICE.md"), $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $r16SubApi -Round 1)
  $r16SubDiff = [System.IO.File]::ReadAllText((Join-Path $r16SubApi ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r16SubSlice -match "apiOk = 7" -and $r16SubSlice -notmatch [regex]::Escape($sibIdxTok) -and $r16SubSlice -notmatch [regex]::Escape($sibDiskTok) -and $r16SubDiff -notmatch [regex]::Escape($sibIdxTok) -and $r16SubDiff -notmatch [regex]::Escape($sibDiskTok)) "Codex R16-F04/F09: Sibling index-only or untracked secret leaked into subdirectory map or slice-diff!"

  $fbTxt16 = [System.IO.File]::ReadAllText((Join-Path $repoSelfRoot "scripts\ai-flow-fallback.md"), $u8)
  Assert-True ($fbTxt16 -match '```bash\r?\n([\s\S]+?)\r?\n```') "Could not extract bash block in Suite 27!"
  $fbRunnerSh16 = Join-Path $rootTmp "run_fb_r16.sh"
  [System.IO.File]::WriteAllText($fbRunnerSh16, ($Matches[1] -replace "`r`n", "`n"), $u8)
  $bashPsi16Sib = [System.Diagnostics.ProcessStartInfo]::new($gitBashExe, "`"$fbRunnerSh16`"")
  $bashPsi16Sib.WorkingDirectory = $r16SubApi
  $bashPsi16Sib.UseShellExecute = $false; $bashPsi16Sib.CreateNoWindow = $true; $bashPsi16Sib.RedirectStandardOutput = $true; $bashPsi16Sib.RedirectStandardError = $true
  $bashPsi16Sib.EnvironmentVariables["PATH"] = "$fbMockBin;$gitBinDir;$nodeDir;$(Join-Path $env:ProgramFiles 'Git\usr\bin');$env:SystemRoot\System32"
  $bashRes16Sib = Invoke-BoundedPsChild -ChildPsi $bashPsi16Sib
  $agyIn16Sib = [System.IO.File]::ReadAllText((Join-Path $r16SubApi ".ai-workflow\AGY_IN.md"), $u8)
  Assert-True ($bashRes16Sib.ExitCode -eq 0 -and $agyIn16Sib -match "apiOk = 7" -and $agyIn16Sib -notmatch [regex]::Escape($sibIdxTok) -and $agyIn16Sib -notmatch [regex]::Escape($sibDiskTok)) "Codex R16-F04/F09: Bash fallback leaked sibling secret in monorepo subdirectory!"

  # (d) Codex R16-F05 & F-06: Map blocks Makefile overwritten with .env copy + skips reparse CLAUDE.md; Assert-ArtifactOutPath blocks external junction redirecting into ProjectDir!
  $r16MapGuardRepo = Join-Path $rootTmp "r16-map-and-outalias"
  $r16ExtSecretDir = Join-Path $rootTmp "r16-ext-secret-dir"
  New-Item -ItemType Directory -Force -Path (Join-Path $r16MapGuardRepo "src"), $r16ExtSecretDir | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $r16ExtSecretDir "outside.md"), "EXTERNAL_OUTSIDE_SECRET_999`n", $u8)
  $mkCopySec = "R16_MAKEFILE_ENV_COPY_SECRET_" + [Guid]::NewGuid().ToString("N")
  [System.IO.File]::WriteAllText((Join-Path $r16MapGuardRepo ".env"), "RAW_MAKEFILE_LEAK_$mkCopySec`n", $u8)
  Copy-Item -LiteralPath (Join-Path $r16MapGuardRepo ".env") -Destination (Join-Path $r16MapGuardRepo "Makefile") -Force
  [System.IO.File]::WriteAllText((Join-Path $r16MapGuardRepo "src\index.ts"), "export const safeSrc = 1;`n", $u8)
  # Create hard/reparse directory junction at AGENTS.md (or symlink) -> verify skipped safely and sets truncated=True!
  cmd /d /s /c "mklink /J `"$(Join-Path $r16MapGuardRepo 'AGENTS.md')`" `"$r16ExtSecretDir`" >nul 2>nul" | Out-Null
  $r16MapOut = (& $aiFlow -Action map -ProjectDir $r16MapGuardRepo -Targets @("src/index.ts")) -join "`n"
  $r16MapBody = [System.IO.File]::ReadAllText((Join-Path $r16MapGuardRepo ".ai-workflow\REPO_MAP.md"), $u8)
  cmd /d /s /c "rmdir `"$(Join-Path $r16MapGuardRepo 'AGENTS.md')`" >nul 2>nul" | Out-Null
  Assert-True ($r16MapOut -match "truncated=True" -and $r16MapBody -notmatch [regex]::Escape($mkCopySec) -and $r16MapBody -notmatch "EXTERNAL_OUTSIDE_SECRET_999") "Codex R16-F05: Makefile .env copy or reparse guideline leaked into REPO_MAP.md!"

  $extAliasJunc = Join-Path $rootTmp "r16-ext-junc-into-src"
  cmd /d /s /c "mklink /J `"$extAliasJunc`" `"$(Join-Path $r16MapGuardRepo 'src')`" >nul 2>nul" | Out-Null
  $extAliasThrew = $false
  try {
    [void](& $aiFlow -Action pack -ProjectDir $r16MapGuardRepo -Header "test" -OutFile (Join-Path $extAliasJunc "index.ts"))
  } catch {
    if ($_.Exception.Message -match "reparse alias redirecting into ProjectDir|non-artifact path") { $extAliasThrew = $true }
  } finally {
    cmd /d /s /c "rmdir `"$extAliasJunc`" >nul 2>nul" | Out-Null
  }
  Assert-True ($extAliasThrew -and ([System.IO.File]::ReadAllText((Join-Path $r16MapGuardRepo "src\index.ts"), $u8) -match "safeSrc = 1")) "Codex R16-F06: External junction OutFile alias overwrote ProjectDir source file!"

  # (e) Codex R16-F07 & Cold-Eye R16-3: Gitlink replaced by ordinary files (with mid-PEM edit) + ScrubbedTree equal-count secret path set!
  $r16GitlinkRepo = Join-Path $rootTmp "r16-gitlink-replace"
  New-Item -ItemType Directory -Force -Path $r16GitlinkRepo | Out-Null
  git -C $r16GitlinkRepo init -q -b main
  git -C $r16GitlinkRepo config core.autocrlf false
  git -C $r16GitlinkRepo config user.name "Test"; git -C $r16GitlinkRepo config user.email "test@local"
  $r16SubShaFake = "1111111111111111111111111111111111111111"
  git -C $r16GitlinkRepo update-index --add --cacheinfo "160000,$r16SubShaFake,vendor/submod"
  git -C $r16GitlinkRepo update-index --add --cacheinfo "160000,$r16SubShaFake,vendor/tls.key"
  $r16DelCopySec = "R16_DELETED_COPY_COLLISION_SECRET_" + [Guid]::NewGuid().ToString("N")
  [System.IO.File]::WriteAllText((Join-Path $r16GitlinkRepo "copied_cfg.txt"), "RAW_COLLISION_$r16DelCopySec`n", $u8)
  $glPem = @("-----BEGIN RSA PRIVATE KEY-----") + (1..28 | ForEach-Object { "GL_PAD_$_" }) + @("-----END RSA PRIVATE KEY-----")
  [System.IO.File]::WriteAllText((Join-Path $r16GitlinkRepo "existing_pem.txt"), (($glPem -join "`n") + "`n"), $u8)
  git -C $r16GitlinkRepo add copied_cfg.txt existing_pem.txt
  git -C $r16GitlinkRepo commit -q -m "c1 gitlinks and copy"
  # Replace vendor/submod gitlink with ordinary file + delete copied_cfg.txt while untracked .env holds its secret!
  git -C $r16GitlinkRepo rm --cached -q vendor/submod
  New-Item -ItemType Directory -Force -Path (Join-Path $r16GitlinkRepo "vendor\submod") | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $r16GitlinkRepo "vendor\submod\noise.lock"), "LOCK_NOISE_SHOULD_FILTER_777`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r16GitlinkRepo "vendor\submod\code.ts"), "export const replacedSub = 9;`n", $u8)
  Remove-Item -LiteralPath (Join-Path $r16GitlinkRepo "copied_cfg.txt") -Force
  [System.IO.File]::WriteAllText((Join-Path $r16GitlinkRepo ".env"), "RAW_COLLISION_$r16DelCopySec`n", $u8)
  [void](& $aiFlow -Action slice-diff -ProjectDir $r16GitlinkRepo -Round 1)
  $r16GlDiff = [System.IO.File]::ReadAllText((Join-Path $r16GitlinkRepo ".ai-workflow\DIFF_SLICE.md"), $u8)
  Assert-True ($r16GlDiff -match "-Subproject commit $r16SubShaFake" -and $r16GlDiff -match "replacedSub = 9" -and $r16GlDiff -notmatch "LOCK_NOISE_SHOULD_FILTER_777" -and $r16GlDiff -notmatch [regex]::Escape($r16DelCopySec)) "Codex R16-F07 / Cold-Eye R16-3: Gitlink replacement leaked unfiltered ordinary file into Submodule Diff OR ScrubbedTree count-collision leaked deleted secret copy!"

  # (f) Codex R16-F08, R16-F10 & Cold-Eye R16-2: Strict AGY ok==(items.length==0) rejection in PS + Bash, Bash deleted base secret copy, & Bash >42KB tracked secrets!
  $r16BadAgyBin = Join-Path $rootTmp "r16-bad-agy-bin"
  New-Item -ItemType Directory -Force -Path $r16BadAgyBin | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $r16BadAgyBin "agy.cmd"), "@echo off`r`necho {`"status`":`"SUCCESS`",`"structured_output`":{`"ok`":false,`"items`":[]}}`r`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r16BadAgyBin "agy"), "#!/usr/bin/env bash`ncat >/dev/null`nprintf '%s\n' '{`"status`":`"SUCCESS`",`"structured_output`":{`"ok`":false,`"items`":[]}}'`n", $u8)
  $badAgyPsi = [System.Diagnostics.ProcessStartInfo]::new("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File `"$aiFlow`" -Action ask-agy -ProjectDir `"$r16GitlinkRepo`" -Mode readonly -Prompt `"audit`"")
  $badAgyPsi.UseShellExecute = $false; $badAgyPsi.CreateNoWindow = $true; $badAgyPsi.RedirectStandardOutput = $true; $badAgyPsi.RedirectStandardError = $true
  $badAgyPsi.EnvironmentVariables["LOCALAPPDATA"] = Join-Path $rootTmp "no-local-agy"
  $badAgyPsi.EnvironmentVariables["PATH"] = "$r16BadAgyBin;$gitBinDir;$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
  $badAgyRes = Invoke-BoundedPsChild -ChildPsi $badAgyPsi
  Assert-True ($badAgyRes.ExitCode -ne 0 -and $badAgyRes.Output -match "contradictory ok=") "Codex R16-F08: ai-flow.ps1 accepted ok=false with empty items=[]!"

  $badBashPsi = [System.Diagnostics.ProcessStartInfo]::new($gitBashExe, "`"$fbRunnerSh16`"")
  $badBashPsi.WorkingDirectory = $r16GitlinkRepo
  $badBashPsi.UseShellExecute = $false; $badBashPsi.CreateNoWindow = $true; $badBashPsi.RedirectStandardOutput = $true; $badBashPsi.RedirectStandardError = $true
  $badBashPsi.EnvironmentVariables["LOCALAPPDATA"] = Join-Path $rootTmp "no-local-agy"
  $badBashPsi.EnvironmentVariables["PATH"] = "$r16BadAgyBin;$gitBinDir;$nodeDir;$(Join-Path $env:ProgramFiles 'Git\usr\bin');$env:SystemRoot\System32"
  $badBashRes = Invoke-BoundedPsChild -ChildPsi $badBashPsi
  Assert-True ($badBashRes.ExitCode -ne 0) "Codex R16-F08: ai-flow-fallback.md accepted ok=false with empty items=[]!"

  # Cold-Eye R16-2: Deleted base-tree secret copy in BOTH uncommitted and ahead-of-origin/main modes in Bash fallback!
  $r16DelBaseRepo = Join-Path $rootTmp "r16-bash-del-base-copy"
  New-Item -ItemType Directory -Force -Path $r16DelBaseRepo | Out-Null
  git -C $r16DelBaseRepo init -q -b main
  git -C $r16DelBaseRepo config core.autocrlf false
  git -C $r16DelBaseRepo config user.name "Test"; git -C $r16DelBaseRepo config user.email "test@local"
  $delBaseSec = "R16_BASH_DELETED_BASE_COPY_SECRET_" + [Guid]::NewGuid().ToString("N")
  [System.IO.File]::WriteAllText((Join-Path $r16DelBaseRepo ".env"), "RAW_BASE_LINE_$delBaseSec`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r16DelBaseRepo "ordinary_copy.txt"), "RAW_BASE_LINE_$delBaseSec`n", $u8)
  [System.IO.File]::WriteAllText((Join-Path $r16DelBaseRepo "keep.ts"), "export const k = 1;`n", $u8)
  git -C $r16DelBaseRepo add -f .env ordinary_copy.txt keep.ts
  git -C $r16DelBaseRepo commit -q -m "c1 base with env and copy"
  git -C $r16DelBaseRepo update-ref refs/remotes/origin/main HEAD
  git -C $r16DelBaseRepo rm -q .env ordinary_copy.txt
  [System.IO.File]::WriteAllText((Join-Path $r16DelBaseRepo "keep.ts"), "export const k = 2;`n", $u8)
  $delUncommPsi = [System.Diagnostics.ProcessStartInfo]::new($gitBashExe, "`"$fbRunnerSh16`"")
  $delUncommPsi.WorkingDirectory = $r16DelBaseRepo
  $delUncommPsi.UseShellExecute = $false; $delUncommPsi.CreateNoWindow = $true; $delUncommPsi.RedirectStandardOutput = $true; $delUncommPsi.RedirectStandardError = $true
  $delUncommPsi.EnvironmentVariables["PATH"] = "$fbMockBin;$gitBinDir;$nodeDir;$(Join-Path $env:ProgramFiles 'Git\usr\bin');$env:SystemRoot\System32"
  $delUncommRes = Invoke-BoundedPsChild -ChildPsi $delUncommPsi
  $delUncommIn = [System.IO.File]::ReadAllText((Join-Path $r16DelBaseRepo ".ai-workflow\AGY_IN.md"), $u8)
  Assert-True ($delUncommRes.ExitCode -eq 0 -and $delUncommIn -match "export const k = 2" -and $delUncommIn -notmatch [regex]::Escape($delBaseSec)) "Cold-Eye R16-2: Bash uncommitted mode leaked deleted base-tree secret copy!"

  git -C $r16DelBaseRepo add keep.ts; git -C $r16DelBaseRepo commit -q -m "c2 commit deletion on branch"
  $delAheadPsi = [System.Diagnostics.ProcessStartInfo]::new($gitBashExe, "`"$fbRunnerSh16`"")
  $delAheadPsi.WorkingDirectory = $r16DelBaseRepo
  $delAheadPsi.UseShellExecute = $false; $delAheadPsi.CreateNoWindow = $true; $delAheadPsi.RedirectStandardOutput = $true; $delAheadPsi.RedirectStandardError = $true
  $delAheadPsi.EnvironmentVariables["PATH"] = "$fbMockBin;$gitBinDir;$nodeDir;$(Join-Path $env:ProgramFiles 'Git\usr\bin');$env:SystemRoot\System32"
  $delAheadRes = Invoke-BoundedPsChild -ChildPsi $delAheadPsi
  $delAheadIn = [System.IO.File]::ReadAllText((Join-Path $r16DelBaseRepo ".ai-workflow\AGY_IN.md"), $u8)
  Assert-True ($delAheadRes.ExitCode -eq 0 -and $delAheadIn -match "export const k = 2" -and $delAheadIn -notmatch [regex]::Escape($delBaseSec)) "Cold-Eye R16-2: Bash ahead-of-origin/main mode leaked deleted base-tree secret copy!"

  # Codex R16-F10: Run Bash fallback on $r14LongArgsRepo (>42KB of tracked + 40KB untracked/ignored secret paths)!
  $longBashPsi = [System.Diagnostics.ProcessStartInfo]::new($gitBashExe, "`"$fbRunnerSh16`"")
  $longBashPsi.WorkingDirectory = $r14LongArgsRepo
  $longBashPsi.UseShellExecute = $false; $longBashPsi.CreateNoWindow = $true; $longBashPsi.RedirectStandardOutput = $true; $longBashPsi.RedirectStandardError = $true
  $longBashPsi.EnvironmentVariables["PATH"] = "$fbMockBin;$gitBinDir;$nodeDir;$(Join-Path $env:ProgramFiles 'Git\usr\bin');$env:SystemRoot\System32"
  $longBashRes = Invoke-BoundedPsChild -ChildPsi $longBashPsi
  $longBashIn = [System.IO.File]::ReadAllText((Join-Path $r14LongArgsRepo ".ai-workflow\AGY_IN.md"), $u8)
  Assert-True ($longBashRes.ExitCode -eq 0 -and $longBashIn -match "export const v = 333" -and $longBashIn -notmatch "TRK_SEC_1" -and $longBashIn -notmatch "UNIGN_1") "Codex R16-F10: Bash fallback failed or leaked on >42KB tracked secret paths: $($longBashRes.Output)"
  Write-Host "   PASS: Round-16 Codex & Cold-Eye regressions verified"

} finally {
  $env:LOCALAPPDATA = $origLocalAppData
  Remove-Item -LiteralPath (Split-Path -Parent $rootTmp) -Recurse -Force -ErrorAction SilentlyContinue
}
$global:LASTEXITCODE = 0
Write-Host "ALL CONTRACT TESTS PASSED 100%!"

<#
.SYNOPSIS
  Overnight two-stage runner v4 for `gemini-claude-codex` (Claude > Codex > Gemini hierarchy).
  Stage 1: Claude (Architect & Judge, 0 edits) > Codex (Read-Only Auditor, 0 edits) > Gemini (Worker; Gemini Carbon retains evidence-based re-analysis/rebuttal authority).
  Stage 2: Triggered STRICTLY upon confirmed terminal Stage-1 Gemini quota exhaustion -- Codex becomes Fallback Worker while the host runner executes Claude read-only audits outside Codex's sandbox.
  Features .NET CWD restoration, prompt-mismatch resume protection (-Fresh), strict milestone dependency grammar & cycle validation,
  anchored non-fenced STATE.md parsing, host-verified Claude PROJECT_COMPLETE sign-off, and bounded process-tree execution.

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

  [ValidateRange(0, 1000)]
  [int]$MaxGeminiTurns = 10,
  [ValidateRange(0, 1000)]
  [int]$MaxGptTurns = 8,
  [ValidateRange(0, [long]::MaxValue)]
  [long]$MaxGeminiWeightedTokens = 0,
  [ValidateRange(0, [long]::MaxValue)]
  [long]$MaxGptWeightedTokens = 0,
  [ValidateRange(1, 50)]
  [int]$MaxStallTurns = 2,
  [ValidateRange(10, 7200)]
  [int]$TurnTimeoutSec = 1800,

  [string]$PreviewOutFile = "",
  [switch]$TrustExistingSpec,
  [switch]$Fresh,
  [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$u8 = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = $u8
[Console]::InputEncoding = $u8
[Console]::OutputEncoding = $u8

if (-not [string]::IsNullOrWhiteSpace($Prompt) -and -not [string]::IsNullOrWhiteSpace($PromptFile)) {
  throw "-Prompt and -PromptFile are mutually exclusive."
}
if ($MaxGeminiTurns -eq 0 -and -not $DryRun) {
  throw "-MaxGeminiTurns 0 is permitted only with -DryRun; live Stage-2 Codex fallback requires confirmed Stage-1 Gemini quota exhaustion."
}
foreach ($mPair in @(@("GeminiModel", $GeminiModel), @("GptModel", $GptModel))) {
  if ([string]::IsNullOrWhiteSpace($mPair[1]) -or $mPair[1] -notmatch '^[A-Za-z0-9._:/@-]+$') {
    throw "Unsafe or empty -$($mPair[0]): '$($mPair[1])'"
  }
}

function Assert-CmdSafePath([string]$RawPath) {
  if ([string]::IsNullOrEmpty($RawPath)) { return "" }
  if ($RawPath -match '[%"\r\n]') {
    throw "File path cannot contain '%', quotes, or newlines in cmd redirection: '$RawPath'"
  }
  return $RawPath
}

if (-not ("AiFlow.WinJobRunner" -as [type])) {
  Add-Type -TypeDefinition @"
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
namespace AiFlow {
  public static class WinJobRunner {
    [StructLayout(LayoutKind.Sequential)]
    struct JOBOBJECT_BASIC_LIMIT_INFORMATION {
      public long PerProcessUserTimeLimit;
      public long PerJobUserTimeLimit;
      public uint LimitFlags;
      public UIntPtr MinimumWorkingSetSize;
      public UIntPtr MaximumWorkingSetSize;
      public uint ActiveProcessLimit;
      public UIntPtr Affinity;
      public uint PriorityClass;
      public uint SchedulingClass;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct IO_COUNTERS {
      public ulong ReadOperationCount; public ulong WriteOperationCount; public ulong OtherOperationCount;
      public ulong ReadTransferCount; public ulong WriteTransferCount; public ulong OtherTransferCount;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION {
      public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
      public IO_COUNTERS IoInfo;
      public UIntPtr ProcessMemoryLimit;
      public UIntPtr JobMemoryLimit;
      public UIntPtr PeakProcessMemoryUsed;
      public UIntPtr PeakJobMemoryUsed;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO {
      public int cb;
      public string lpReserved;
      public string lpDesktop;
      public string lpTitle;
      public int dwX; public int dwY; public int dwXSize; public int dwYSize;
      public int dwXCountChars; public int dwYCountChars; public int dwFillAttribute;
      public int dwFlags;
      public short wShowWindow;
      public short cbReserved2;
      public IntPtr lpReserved2;
      public IntPtr hStdInput;
      public IntPtr hStdOutput;
      public IntPtr hStdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct PROCESS_INFORMATION {
      public IntPtr hProcess;
      public IntPtr hThread;
      public uint dwProcessId;
      public uint dwThreadId;
    }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateJobObjectW(IntPtr lpJobAttributes, string lpName);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetInformationJobObject(IntPtr hJob, int infoClass, ref JOBOBJECT_EXTENDED_LIMIT_INFORMATION lpJobObjectInfo, uint cbJobObjectInfoLength);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool AssignProcessToJobObject(IntPtr hJob, IntPtr hProcess);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcessW(string lpApplicationName, StringBuilder lpCommandLine, IntPtr lpProcessAttributes, IntPtr lpThreadAttributes, bool bInheritHandles, uint dwCreationFlags, IntPtr lpEnvironment, string lpCurrentDirectory, ref STARTUPINFO lpStartupInfo, out PROCESS_INFORMATION lpProcessInformation);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern uint ResumeThread(IntPtr hThread);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern uint WaitForSingleObject(IntPtr hHandle, uint dwMilliseconds);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetExitCodeProcess(IntPtr hProcess, out uint lpExitCode);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool TerminateProcess(IntPtr hProcess, uint uExitCode);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool CloseHandle(IntPtr hObject);

    public static int RunInJob(string cmdLine, string workDir, uint timeoutMs, out bool timedOut) {
      timedOut = false;
      IntPtr hJob = CreateJobObjectW(IntPtr.Zero, null);
      if (hJob == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateJobObjectW failed.");
      var info = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
      info.BasicLimitInformation.LimitFlags = 0x00002000; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
      uint sz = (uint)Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION));
      if (!SetInformationJobObject(hJob, 9, ref info, sz)) {
        int err = Marshal.GetLastWin32Error();
        CloseHandle(hJob);
        throw new Win32Exception(err, "SetInformationJobObject failed.");
      }
      var si = new STARTUPINFO();
      si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
      PROCESS_INFORMATION pi;
      // CREATE_SUSPENDED (0x00000004) | CREATE_NO_WINDOW (0x08000000)
      uint flags = 0x08000004;
      var sbCmd = new StringBuilder(cmdLine);
      if (!CreateProcessW(null, sbCmd, IntPtr.Zero, IntPtr.Zero, false, flags, IntPtr.Zero, workDir, ref si, out pi)) {
        int err = Marshal.GetLastWin32Error();
        CloseHandle(hJob);
        throw new Win32Exception(err, "CreateProcessW failed.");
      }
      try {
        if (!AssignProcessToJobObject(hJob, pi.hProcess)) {
          int err = Marshal.GetLastWin32Error();
          TerminateProcess(pi.hProcess, 1);
          WaitForSingleObject(pi.hProcess, 5000);
          throw new Win32Exception(err, "AssignProcessToJobObject failed.");
        }
        if (ResumeThread(pi.hThread) == unchecked((uint)-1)) {
          int err = Marshal.GetLastWin32Error();
          TerminateProcess(pi.hProcess, 1);
          WaitForSingleObject(pi.hProcess, 5000);
          throw new Win32Exception(err, "ResumeThread failed.");
        }
        uint waitRes = WaitForSingleObject(pi.hProcess, timeoutMs);
        if (waitRes == 0x00000102) { // WAIT_TIMEOUT
          timedOut = true;
          CloseHandle(hJob);
          hJob = IntPtr.Zero;
          WaitForSingleObject(pi.hProcess, 5000);
          return -1;
        }
        uint exitCode = 1;
        GetExitCodeProcess(pi.hProcess, out exitCode);
        // Close job handle BEFORE returning so any detached child spawned inside the turn is terminated immediately
        CloseHandle(hJob);
        hJob = IntPtr.Zero;
        return (int)exitCode;
      } finally {
        if (pi.hThread != IntPtr.Zero) CloseHandle(pi.hThread);
        if (pi.hProcess != IntPtr.Zero) CloseHandle(pi.hProcess);
        if (hJob != IntPtr.Zero) CloseHandle(hJob);
      }
    }
  }
}
"@
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$aiFlowCandidates = @(
  ([System.IO.Path]::GetFullPath((Join-Path $scriptDir "..\..\..\scripts\ai-flow.ps1"))),
  (Join-Path $env:USERPROFILE ".gemini\config\ai-flow.ps1")
)
$aiFlow = $aiFlowCandidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $aiFlow) { throw "Cannot locate shared engine ai-flow.ps1." }
$aiFlowLib = Join-Path (Split-Path -Parent $aiFlow) "ai-flow-lib.ps1"
if (-not (Test-Path -LiteralPath $aiFlowLib -PathType Leaf)) { throw "Cannot locate shared path library ai-flow-lib.ps1 at '$aiFlowLib'." }
. $aiFlowLib

function Assert-NoReparseUnderProject([string]$RootDir, [string]$CandidatePath) {
  Assert-NoReparseUnderRoot -RootDir $RootDir -TargetFull $CandidatePath
}

function Test-StrictlyOutsideDir([string]$CandidatePath, [string]$ForbiddenRoot) {
  if ([string]::IsNullOrWhiteSpace($CandidatePath) -or [string]::IsNullOrWhiteSpace($ForbiddenRoot)) { return $false }
  return (Test-IsOutsideDir $CandidatePath $ForbiddenRoot)
}

$callerDir = (Get-Location).ProviderPath
$origDotNetCwd = [System.Environment]::CurrentDirectory
if ([string]::IsNullOrWhiteSpace($ProjectDir) -or $ProjectDir -match '^[A-Za-z]:(?![\\/])' -or $ProjectDir -match '^\\\\\?\\') {
  throw "Invalid -ProjectDir: '$ProjectDir'"
}
$rawProj = if ([System.IO.Path]::IsPathRooted($ProjectDir)) { [System.IO.Path]::GetFullPath($ProjectDir) } else { [System.IO.Path]::GetFullPath((Join-Path $callerDir $ProjectDir)) }
if (Test-Path -LiteralPath $rawProj -PathType Leaf) {
  throw "ProjectDir points to a file, not a directory: '$rawProj'"
}
if (Test-Path -LiteralPath $rawProj) {
  $rawProjItm = Get-Item -LiteralPath $rawProj -Force
  if (($rawProjItm.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
    throw "Reparse point (symlink/junction) forbidden on ProjectDir root: '$rawProj'"
  }
} elseif (-not $DryRun) {
  [void][System.IO.Directory]::CreateDirectory($rawProj)
}
$ProjectDir = Resolve-CanonicalFsPath $rawProj
[void](Assert-CmdSafePath $ProjectDir)

$sha256Alg = [System.Security.Cryptography.SHA256]::Create()
try {
  $projKeyBytes = $u8.GetBytes($ProjectDir.TrimEnd('\', '/').ToUpperInvariant())
  $projHashHex = ([BitConverter]::ToString($sha256Alg.ComputeHash($projKeyBytes)) -replace '-', '').ToLowerInvariant()
} finally {
  $sha256Alg.Dispose()
}
$hostStateBaseRaw = if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { $env:LOCALAPPDATA } else { [System.IO.Path]::GetTempPath() }
if ([string]::IsNullOrWhiteSpace($hostStateBaseRaw) -or $hostStateBaseRaw -match '^[A-Za-z]:(?![\\/])' -or $hostStateBaseRaw -match '^\\\\\?\\') {
  throw "Invalid host state base directory: '$hostStateBaseRaw'"
}
$hostStateBaseFull = [System.IO.Path]::GetFullPath($hostStateBaseRaw)
$rawHostPinDir = Join-Path $hostStateBaseFull "ai-flow\runner-state\$projHashHex"
Assert-NoReparseUnderProject -RootDir $hostStateBaseFull -CandidatePath $rawHostPinDir
$hostStateBase = Resolve-CanonicalFsPath $hostStateBaseFull
$hostPinDir = Join-Path $hostStateBase "ai-flow\runner-state\$projHashHex"
if (-not (Test-StrictlyOutsideDir $hostPinDir $ProjectDir) -or -not (Test-StrictlyOutsideDir $ProjectDir $hostPinDir)) {
  throw "Host runner-state directory '$hostPinDir' must reside strictly outside ProjectDir '$ProjectDir'."
}

$previewFull = ""
if (-not [string]::IsNullOrWhiteSpace($PreviewOutFile)) {
  if ($PreviewOutFile -match '^[A-Za-z]:(?![\\/])' -or $PreviewOutFile -match '^\\\\\?\\') {
    throw "Invalid -PreviewOutFile: '$PreviewOutFile'"
  }
  $prevRaw = if ([System.IO.Path]::IsPathRooted($PreviewOutFile)) { [System.IO.Path]::GetFullPath($PreviewOutFile) } else { [System.IO.Path]::GetFullPath((Join-Path $callerDir $PreviewOutFile)) }
  $prevParent = [System.IO.Path]::GetDirectoryName($prevRaw)
  if ($prevParent) { Assert-NoReparseUnderProject -RootDir $prevParent -CandidatePath $prevRaw }
  $previewFull = Resolve-CanonicalFsPath $prevRaw
  if (-not (Test-StrictlyOutsideDir $previewFull $ProjectDir)) {
    throw "-PreviewOutFile must reside strictly outside ProjectDir '$ProjectDir': '$previewFull'"
  }
}

[void][System.IO.Directory]::CreateDirectory($hostPinDir)
Assert-NoReparseUnderProject -RootDir $hostStateBase -CandidatePath $hostPinDir
$runnerLockPath = Join-Path $hostPinDir "runner.lock"
$runnerLock = $null

try {
  try {
    $runnerLock = [System.IO.FileStream]::new($runnerLockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
  } catch [System.IO.IOException] {
    throw "Another overnight-runner.ps1 instance is already active for ProjectDir '$ProjectDir' (lock: '$runnerLockPath')."
  }

  $env:NoDefaultCurrentDirectoryInExePath = "1"
  if (Test-Path -LiteralPath $ProjectDir -PathType Container) {
    Set-Location -LiteralPath $ProjectDir
    [System.Environment]::CurrentDirectory = $ProjectDir
  }

  $workflowDir   = Join-Path $ProjectDir ".ai-workflow"
  $logsDir       = Join-Path $workflowDir "logs"
  $stateFile     = Join-Path $workflowDir "STATE.md"
  $specFile      = Join-Path $workflowDir "DESIGN_SPEC.md"
  $specReqFile   = Join-Path $workflowDir "SPEC_REQUEST.md"
  $promptStore   = Join-Path $workflowDir "PROMPT.md"
  $rebuttalFile  = Join-Path $workflowDir "GEMINI_REBUTTAL.md"
  $turnInput     = Join-Path $workflowDir "TURN_INPUT.md"
  $logFile       = Join-Path $workflowDir "OVERNIGHT_LOG.md"
  $claudeOutFile = Join-Path $workflowDir "CLAUDE_OUT.md"
  $signoffFile   = Join-Path $workflowDir "CLAUDE_SIGNOFF.md"
  $initBaseFile  = Join-Path $workflowDir "snapshots\init_base.sha"
  # Host-controlled pins & checkpoint live OUTSIDE worker-writable ProjectDir
  $hostPromptPin   = Join-Path $hostPinDir "pinned_prompt.md"
  $hostSpecPin     = Join-Path $hostPinDir "pinned_spec.md"
  $hostInitBasePin = Join-Path $hostPinDir "pinned_init_base.sha"
  $hostCpFile      = Join-Path $hostPinDir "checkpoint.json"
  $runStamp        = (Get-Date).ToString("yyyyMMdd-HHmmss") + "-$PID"

  function Test-OutsideProject([string]$CandExe) {
    if ([string]::IsNullOrWhiteSpace($CandExe)) { return $false }
    try {
      $canonExe = Resolve-CanonicalFsPath $CandExe
      return (Test-StrictlyOutsideDir $canonExe $ProjectDir)
    } catch { return $false }
  }

  function Write-GuardedProjectFile([string]$TargetPath, [string]$BodyText) {
    Assert-NoReparseUnderProject -RootDir $ProjectDir -CandidatePath $TargetPath
    $pDir = [System.IO.Path]::GetDirectoryName($TargetPath)
    if ($pDir -and -not (Test-Path -LiteralPath $pDir)) {
      [void][System.IO.Directory]::CreateDirectory($pDir)
    }
    [System.IO.File]::WriteAllText($TargetPath, $BodyText, $u8)
  }

  foreach ($chkP in @($workflowDir, $logsDir, (Join-Path $workflowDir "snapshots"), $stateFile, $specFile, $promptStore, $logFile, $claudeOutFile, $signoffFile)) {
    Assert-NoReparseUnderProject -RootDir $ProjectDir -CandidatePath $chkP
  }

  if (-not [string]::IsNullOrWhiteSpace($PromptFile)) {
    $pfCandidates = if ([System.IO.Path]::IsPathRooted($PromptFile)) {
      @([System.IO.Path]::GetFullPath($PromptFile))
    } else {
      @(
        [System.IO.Path]::GetFullPath((Join-Path $callerDir $PromptFile)),
        [System.IO.Path]::GetFullPath((Join-Path $ProjectDir $PromptFile))
      )
    }
    $pf = $pfCandidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (-not $pf) { throw "PromptFile not found: '$PromptFile'" }
    $Prompt = [System.IO.File]::ReadAllText($pf, $u8)
  }

  $existingSpecOk = (Test-Path -LiteralPath $specFile -PathType Leaf) -and -not [string]::IsNullOrWhiteSpace([System.IO.File]::ReadAllText($specFile, $u8))
  $existingStateOk = (Test-Path -LiteralPath $stateFile -PathType Leaf) -and -not [string]::IsNullOrWhiteSpace([System.IO.File]::ReadAllText($stateFile, $u8))
  $hasWorkspacePrompt = (Test-Path -LiteralPath $promptStore -PathType Leaf) -and -not [string]::IsNullOrWhiteSpace([System.IO.File]::ReadAllText($promptStore, $u8))
  $isBrandNewWorkspaceRun = (-not (Test-Path -LiteralPath $initBaseFile -PathType Leaf) -and -not $existingSpecOk -and -not $existingStateOk -and -not $hasWorkspacePrompt)

  $existingPromptTxt = if (-not $Fresh -and -not $isBrandNewWorkspaceRun -and (Test-Path -LiteralPath $hostPromptPin -PathType Leaf)) {
    [System.IO.File]::ReadAllText($hostPromptPin, $u8)
  } elseif (-not $Fresh -and (Test-Path -LiteralPath $promptStore -PathType Leaf)) {
    [System.IO.File]::ReadAllText($promptStore, $u8)
  } else { "" }

  if ($Fresh) {
    if ([string]::IsNullOrWhiteSpace($Prompt)) {
      throw "-Fresh requires an explicit -Prompt or -PromptFile for the new task."
    }
  } else {
    if (($existingSpecOk -or $existingStateOk -or -not [string]::IsNullOrWhiteSpace($existingPromptTxt)) -and -not [string]::IsNullOrWhiteSpace($Prompt)) {
      if (-not [string]::IsNullOrWhiteSpace($existingPromptTxt) -and -not [string]::Equals($Prompt.Trim(), $existingPromptTxt.Trim(), [System.StringComparison]::Ordinal)) {
        throw "Existing workflow state detected with a different prompt in .ai-workflow/PROMPT.md. Omit -Prompt to resume the active run or pass -Fresh to reset .ai-workflow."
      }
      if ([string]::IsNullOrWhiteSpace($existingPromptTxt)) {
        throw "Existing .ai-workflow/DESIGN_SPEC.md or STATE.md detected without PROMPT.md. Omit -Prompt to resume or pass -Fresh to start a new task."
      }
    }
    if (-not $existingSpecOk -and [string]::IsNullOrWhiteSpace($existingPromptTxt) -and [string]::IsNullOrWhiteSpace($Prompt)) {
      throw "Pre-flight failed: .ai-workflow/DESIGN_SPEC.md does not exist (or is empty) and neither -Prompt nor -PromptFile was provided."
    }
  }

  $safeGitExe = ""
  foreach ($expGit in @("$env:ProgramFiles\Git\cmd\git.exe", "$env:ProgramFiles\Git\bin\git.exe")) {
    if ($expGit -and (Test-Path -LiteralPath $expGit -PathType Leaf) -and (Test-OutsideProject $expGit)) {
      $safeGitExe = $expGit; break
    }
  }
  if (-not $safeGitExe) {
    foreach ($gc in @(Get-Command git.exe -All -ErrorAction SilentlyContinue)) {
      if ($gc -and $gc.Source -and (Test-Path -LiteralPath $gc.Source -PathType Leaf) -and (Test-OutsideProject $gc.Source)) {
        $safeGitExe = $gc.Source; break
      }
    }
  }
  if (-not $safeGitExe) {
    throw "Pre-flight failed: git.exe was not found outside ProjectDir."
  }

  function Resolve-ToolBinary([string[]]$ExplicitPaths, [string[]]$CommandNames) {
    foreach ($ep in $ExplicitPaths) {
      if ($ep -and (Test-Path -LiteralPath $ep -PathType Leaf) -and (Test-OutsideProject $ep)) { return $ep }
    }
    foreach ($cn in $CommandNames) {
      foreach ($cmd in @(Get-Command $cn -All -ErrorAction SilentlyContinue)) {
        if ($cmd -and $cmd.Source -and $cmd.Source -notlike "*.ps1" -and (Test-Path -LiteralPath $cmd.Source -PathType Leaf) -and (Test-OutsideProject $cmd.Source)) {
          return $cmd.Source
        }
      }
    }
    return ""
  }

  $agyBin = Resolve-ToolBinary -ExplicitPaths @("$env:LOCALAPPDATA\agy\bin\agy.exe") -CommandNames @("agy.exe", "agy.cmd", "agy")
  $nativeCodex = "$env:APPDATA\npm\node_modules\@openai\codex\node_modules\@openai\codex-win32-x64\vendor\x86_64-pc-windows-msvc\bin\codex.exe"
  $codexBin = Resolve-ToolBinary -ExplicitPaths @($nativeCodex) -CommandNames @("codex.exe", "codex.cmd", "codex")
  $claudeBin = Resolve-ToolBinary -ExplicitPaths @("$env:USERPROFILE\.local\bin\claude.exe") -CommandNames @("claude.exe", "claude.cmd", "claude")

  if (-not $DryRun) {
    if (-not $agyBin -or -not (Test-Path -LiteralPath $agyBin -PathType Leaf))       { throw "Pre-flight failed: agy executable not found." }
    if (-not $codexBin -or -not (Test-Path -LiteralPath $codexBin -PathType Leaf))   { throw "Pre-flight failed: codex executable not found." }
    if (-not $claudeBin -or -not (Test-Path -LiteralPath $claudeBin -PathType Leaf)) { throw "Pre-flight failed: claude executable not found." }
  } else {
    if (-not $agyBin)    { $agyBin = "agy.exe" }
    if (-not $codexBin)  { $codexBin = "codex.exe" }
    if (-not $claudeBin) { $claudeBin = "claude.exe" }
  }

  $ignoreStaleHostPins = ($Fresh -or $isBrandNewWorkspaceRun)
  # Only after ALL pre-flight checks succeed (and ONLY on live non-DryRun runs) may host pins or workspace state be reset!
  if (-not $DryRun -and $ignoreStaleHostPins) {
    foreach ($oldHostArt in @($hostPromptPin, $hostSpecPin, $hostInitBasePin, $hostCpFile)) {
      Remove-Item -LiteralPath $oldHostArt -Force -ErrorAction SilentlyContinue
    }
    # Stale pins from prior runs are now cleared; pins created later in this live run belong to the active run
    $ignoreStaleHostPins = $false
  }

  if (-not $DryRun) {
    if ($Fresh -or -not (Test-Path -LiteralPath $initBaseFile -PathType Leaf)) {
      if ($Fresh) {
        foreach ($oldArt in @($specFile, $specReqFile, $promptStore, $rebuttalFile, $stateFile, $claudeOutFile, $signoffFile, (Join-Path $workflowDir "ISSUES_LEDGER.md"))) {
          Remove-Item -LiteralPath $oldArt -Force -ErrorAction SilentlyContinue
        }
      }
      $initOut = (& $aiFlow -Action init -ProjectDir $ProjectDir) -join "`n"
      $isRealGit = ($initOut -match '\brealGit=True\b')
    } else {
      [void][System.IO.Directory]::CreateDirectory($logsDir)
      $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
      try {
        $gitProbe = & $safeGitExe -C $ProjectDir rev-parse --is-inside-work-tree 2>$null
        $isRealGit = ($LASTEXITCODE -eq 0 -and ($gitProbe -join "").Trim() -eq "true")
      } finally {
        $ErrorActionPreference = $prevEap
        $global:LASTEXITCODE = 0
      }
    }

    if ((Test-Path -LiteralPath $initBaseFile -PathType Leaf) -and -not (Test-Path -LiteralPath $hostInitBasePin -PathType Leaf)) {
      Copy-Item -LiteralPath $initBaseFile -Destination $hostInitBasePin -Force
    }
    if (-not [string]::IsNullOrWhiteSpace($Prompt)) {
      Write-GuardedProjectFile $promptStore $Prompt
    } elseif ((Test-Path -LiteralPath $hostPromptPin -PathType Leaf) -and -not (Test-Path -LiteralPath $promptStore -PathType Leaf)) {
      Write-GuardedProjectFile $promptStore ([System.IO.File]::ReadAllText($hostPromptPin, $u8))
    }
    if ((Test-Path -LiteralPath $promptStore -PathType Leaf) -and -not (Test-Path -LiteralPath $hostPromptPin -PathType Leaf)) {
      Copy-Item -LiteralPath $promptStore -Destination $hostPromptPin -Force
    }
  } else {
    $isRealGit = $false
    if (Test-Path -LiteralPath $ProjectDir -PathType Container) {
      $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
      try {
        $gitProbe = & $safeGitExe -C $ProjectDir rev-parse --is-inside-work-tree 2>$null
        $isRealGit = ($LASTEXITCODE -eq 0 -and ($gitProbe -join "").Trim() -eq "true")
      } finally {
        $ErrorActionPreference = $prevEap
        $global:LASTEXITCODE = 0
      }
    }
  }

  function Read-HostCheckpoint {
    if (-not $ignoreStaleHostPins -and (Test-Path -LiteralPath $hostCpFile -PathType Leaf)) {
      $rawCp = $null
      try {
        $rawCp = [System.IO.File]::ReadAllText($hostCpFile, $u8) | ConvertFrom-Json -ErrorAction Stop
      } catch {
        throw "Corrupt or unreadable host checkpoint at '$hostCpFile' ($($_.Exception.Message)). Pass -Fresh to start a clean run or repair the checkpoint."
      }
      if ($null -eq $rawCp -or -not $rawCp.PSObject.Properties["Stage2Active"] -or $rawCp.Stage2Active -isnot [bool]) {
        throw "Invalid host checkpoint schema at '$hostCpFile' (Stage2Active must be a JSON Boolean)."
      }
      $s2Bool = [bool]$rawCp.Stage2Active
      $appArr = @()
      if ($rawCp.PSObject.Properties["Approved"] -and $null -ne $rawCp.Approved) {
        if ($rawCp.Approved -is [string] -or $rawCp.Approved -isnot [System.Collections.IEnumerable]) {
          throw "Invalid host checkpoint schema at '$hostCpFile' (Approved must be an array of milestone IDs)."
        }
        foreach ($apItem in $rawCp.Approved) {
          if ($apItem -isnot [string] -or $apItem -notmatch '^(?i)M\d+$') {
            throw "Invalid milestone ID '$apItem' in host checkpoint Approved array at '$hostCpFile'."
          }
          $appArr += $apItem.ToUpperInvariant()
        }
      }
      $pAudit = ""
      if ($rawCp.PSObject.Properties["PendingAudit"] -and $null -ne $rawCp.PendingAudit) {
        if ($rawCp.PendingAudit -isnot [string]) { throw "Invalid PendingAudit type in host checkpoint at '$hostCpFile'." }
        $pAudit = $rawCp.PendingAudit.Trim().ToUpperInvariant()
      }
      $pTree = ""
      if ($rawCp.PSObject.Properties["PendingTree"] -and $null -ne $rawCp.PendingTree) {
        if ($rawCp.PendingTree -isnot [string]) { throw "Invalid PendingTree type in host checkpoint at '$hostCpFile'." }
        $pTree = $rawCp.PendingTree.Trim().ToLowerInvariant()
      }
      if ($pAudit) {
        if (-not $s2Bool -or $pAudit -notmatch '^M\d+$' -or $pTree -notmatch '^[0-9a-f]{40}$') {
          throw "Inconsistent PendingAudit/PendingTree in host checkpoint at '$hostCpFile'."
        }
      } elseif ($pTree) {
        throw "Orphan PendingTree without PendingAudit in host checkpoint at '$hostCpFile'."
      }
      return [pscustomobject]@{
        Stage2Active = $s2Bool
        Approved     = $appArr
        PendingAudit = $pAudit
        PendingTree  = $pTree
      }
    }
    return [pscustomobject]@{ Stage2Active = $false; Approved = @(); PendingAudit = ""; PendingTree = "" }
  }

  function Save-HostCheckpoint($CpObj) {
    if ($DryRun) { return }
    $tmpCp = "$hostCpFile.tmp.$PID"
    $jsonCp = [ordered]@{
      Stage2Active = [bool]$CpObj.Stage2Active
      Approved     = @($CpObj.Approved)
      PendingAudit = [string]$CpObj.PendingAudit
      PendingTree  = [string]$CpObj.PendingTree
    } | ConvertTo-Json -Compress
    [System.IO.File]::WriteAllText($tmpCp, $jsonCp, $u8)
    Move-Item -LiteralPath $tmpCp -Destination $hostCpFile -Force
  }

  $hostCp = Read-HostCheckpoint
  $script:inStage2Mode = [bool]$hostCp.Stage2Active

  function Write-Log([string]$msg) {
    $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    $line = "[$ts] $msg"
    Write-Host $line
    if ($DryRun) { return }
    Assert-NoReparseUnderProject -RootDir $ProjectDir -CandidatePath $workflowDir
    if (-not (Test-Path -LiteralPath $workflowDir)) {
      [void][System.IO.Directory]::CreateDirectory($workflowDir)
    }
    Assert-NoReparseUnderProject -RootDir $ProjectDir -CandidatePath $logFile
    $entryBytes = $u8.GetBytes("$line`n")
    $fs = $null
    for ($i = 0; $i -lt 20; $i++) {
      try {
        $fs = [System.IO.FileStream]::new($logFile, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::Read)
        break
      } catch [System.IO.IOException] {
        if ($i -eq 19) { throw }
        Start-Sleep -Milliseconds 50
      }
    }
    try {
      if ($fs.Length -gt 0) {
        [void]$fs.Seek(-1, [System.IO.SeekOrigin]::End)
        $lb = $fs.ReadByte()
        [void]$fs.Seek(0, [System.IO.SeekOrigin]::End)
        if ($lb -ne 10) {
          $nlB = $u8.GetBytes("`n")
          $fs.Write($nlB, 0, $nlB.Length)
        }
      }
      $fs.Write($entryBytes, 0, $entryBytes.Length)
      $fs.Flush()
    } finally {
      if ($null -ne $fs) { $fs.Dispose() }
    }
  }

  function Get-UnfencedLines([string]$FilePath) {
    $out = [System.Collections.Generic.List[string]]::new()
    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) { return ,$out }
    $inFence = $false
    $fChar = ""
    $fLen = 0
    foreach ($ln in [System.IO.File]::ReadAllLines($FilePath, $u8)) {
      if (-not $inFence -and $ln -match '^\s*(`{3,}|~{3,})') {
        $inFence = $true; $fChar = [string]$Matches[1][0]; $fLen = $Matches[1].Length; continue
      } elseif ($inFence -and $ln -match '^\s*(`{3,}|~{3,})\s*$' -and ([string]$Matches[1][0] -eq $fChar) -and $Matches[1].Length -ge $fLen) {
        $inFence = $false; $fChar = ""; $fLen = 0; continue
      }
      if (-not $inFence) { $out.Add($ln) }
    }
    return ,$out
  }

  function Is-ProjectComplete {
    if ((Test-Path Variable:Fresh) -and $Fresh -and (Test-Path Variable:DryRun) -and $DryRun) { return $false }
    $lines = Get-UnfencedLines $stateFile
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
      $ln = $lines[$i].Trim()
      if (-not $ln) { continue }
      if ($ln -match '(?i)\bPROJECT_COMPLETE\b') {
        if ($ln -match '(?i)(?:\[\s\]|\bnot\b|\bpending\b|\btodo\b|\bawaiting\b|\bbefore\b|\buntil\b|\bif\b|\bwhen\b|\btarget\s*:|:\s*false\b|:\s*0\b)') {
          return $false
        }
        if ($ln -match '(?i)^(?:[-*]\s*(?:\[[xX]\]\s*)?|\|\s*)?(?:status\s*:\s*)?\*{0,2}PROJECT_COMPLETE\*{0,2}\s*(?:\|.*)?$') {
          return $true
        }
      }
    }
    return $false
  }

  function Is-QuotaText([string]$text) {
    if ([string]::IsNullOrWhiteSpace($text)) { return $false }
    if ($text -match '(?i)\bnot\s+a\s+quota\b') { return $false }
    return ($text -match '(?i)(?:\byou''?ve\s+hit\s+your\b[^\r\n]*\blimit\b|\bhit\s+your\s+\d+[- ]?(?:hour|day|minute)\s+limit\b|\binsufficient_quota\b|\b429\s+Too\s+Many\s+Requests[^\r\n]*(?:quota|limit|exhausted)\b|\bquota[_\s-]exceeded\b|\busage[_\s-]limit\s+(?:reached|exceeded)\b|\bcredit\s+balance\s+is\s+too\s+low\b|\bresource_exhausted\b)')
  }

  function Parse-DependsOnSegment([string]$MilestoneId, [string]$RawExpr) {
    $trimmed = $RawExpr.Trim().TrimEnd(')').Trim()
    if ($trimmed.StartsWith("[")) {
      if (-not $trimmed.EndsWith("]")) {
        throw "Malformed unclosed bracket in depends_on for '$MilestoneId': '$RawExpr'"
      }
      $trimmed = $trimmed.Substring(1, $trimmed.Length - 2).Trim()
    }
    if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed -match '(?i)^(?:none|null|-)$') {
      return @()
    }
    $outDeps = [System.Collections.Generic.List[string]]::new()
    $seenLocal = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($tok in ($trimmed -split ',')) {
      $cleanTok = $tok.Trim()
      if ($cleanTok -notmatch '(?i)^M\d+$') {
        throw "Invalid milestone dependency token '$cleanTok' in depends_on for '$MilestoneId'."
      }
      $upTok = $cleanTok.ToUpperInvariant()
      if ($seenLocal.Add($upTok)) { $outDeps.Add($upTok) }
    }
    return @($outDeps)
  }

  $script:milestoneCacheKey = ""
  $script:milestoneCacheVal = $null

  function Get-MilestoneMap([string]$SpecPath = $specFile) {
    $list = [System.Collections.Generic.List[pscustomobject]]::new()
    if (-not (Test-Path -LiteralPath $SpecPath -PathType Leaf)) { return ,$list }
    $fi = Get-Item -LiteralPath $SpecPath -Force
    $cKey = "$SpecPath|$($fi.LastWriteTimeUtc.Ticks)|$($fi.Length)"
    if ((Test-Path Variable:script:milestoneCacheKey) -and (Test-Path Variable:script:milestoneCacheVal) -and $cKey -eq $script:milestoneCacheKey -and $null -ne $script:milestoneCacheVal) {
      return ,$script:milestoneCacheVal
    }

    $specLines = Get-UnfencedLines $SpecPath
    $seenIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    $idx = 0
    while ($idx -lt $specLines.Count) {
      $sl = $specLines[$idx]
      if ($sl -match '(?i)^##\s+Milestone\s+(M\d+)\b(.*)$') {
        $mId = $Matches[1].ToUpperInvariant()
        $rest = $Matches[2].Trim()
        if (-not $seenIds.Add($mId)) {
          throw "Duplicate milestone heading '$mId' in DESIGN_SPEC.md."
        }
        $deps = @()
        $sawDepDecl = $false
        if ($rest.Length -gt 0) {
          if ($rest.StartsWith("(")) {
            $closeIdx = $rest.IndexOf(")")
            if ($closeIdx -lt 0) {
              throw "Unclosed parenthesis in milestone heading for '$mId': '$sl'"
            }
            $insideParen = $rest.Substring(1, $closeIdx - 1).Trim()
            $afterParen = $rest.Substring($closeIdx + 1).Trim()
            if ($afterParen.Length -gt 0 -and $afterParen -notmatch '^(?:[-:]\s*\S.*)?$') {
              throw "Unexpected trailing text in milestone heading for '$mId': '$sl'"
            }
            if ($afterParen -match '(?i)\bdepends_on\b') {
              throw "Malformed trailing depends_on outside parentheses in '$mId': '$sl'"
            }
            if ($insideParen -match '(?i)\bdepends_on\b') {
              if (-not ($insideParen -match '(?i)^depends_on\s*[:=]\s*(.+)$')) {
                throw "Malformed depends_on syntax in heading for '$mId': '$sl'"
              }
              $deps = @(Parse-DependsOnSegment -MilestoneId $mId -RawExpr $Matches[1])
              $sawDepDecl = $true
            }
          } elseif ($rest -match '(?i)\bdepends_on\b') {
            throw "Heading depends_on must be enclosed in parentheses for '$mId': '$sl'"
          }
        }

        $idx++
        while ($idx -lt $specLines.Count -and $specLines[$idx] -notmatch '^##\s+') {
          $bodyLn = $specLines[$idx].Trim()
          if ($bodyLn -notmatch '^#' -and $bodyLn -match '(?i)^(?:[-*]\s*)?\*{0,2}depends_on\*{0,2}\b') {
            if ($sawDepDecl) {
              throw "Duplicate depends_on declaration in milestone '$mId'."
            }
            if (-not ($bodyLn -match '(?i)^(?:[-*]\s*)?\*{0,2}depends_on\*{0,2}\s*[:=]\s*(.+)$')) {
              throw "Malformed depends_on line under '$mId': '$bodyLn'"
            }
            $deps = @(Parse-DependsOnSegment -MilestoneId $mId -RawExpr $Matches[1])
            $sawDepDecl = $true
          }
          $idx++
        }

        if ($deps -contains $mId) {
          throw "Milestone '$mId' cannot depend on itself in DESIGN_SPEC.md."
        }
        $list.Add([pscustomobject]@{ Id = $mId; DependsOn = $deps })
        continue
      }
      $idx++
    }

    foreach ($m in $list) {
      foreach ($d in $m.DependsOn) {
        if (-not $seenIds.Contains($d)) {
          throw "Milestone '$($m.Id)' references unknown dependency '$d' in DESIGN_SPEC.md."
        }
      }
    }

    # O(V + E) Kahn topological cycle validation using adjacency list + indegree queue
    if ($list.Count -gt 0) {
      $inDeg = @{}
      $adj = @{}
      foreach ($m in $list) {
        $inDeg[$m.Id] = 0
        $adj[$m.Id] = [System.Collections.Generic.List[string]]::new()
      }
      foreach ($m in $list) {
        foreach ($d in $m.DependsOn) {
          $adj[$d].Add($m.Id)
          $inDeg[$m.Id] = [int]$inDeg[$m.Id] + 1
        }
      }
      $q = [System.Collections.Generic.Queue[string]]::new()
      foreach ($m in $list) {
        if ([int]$inDeg[$m.Id] -eq 0) { $q.Enqueue($m.Id) }
      }
      $visitedCount = 0
      while ($q.Count -gt 0) {
        $u = $q.Dequeue()
        $visitedCount++
        foreach ($v in $adj[$u]) {
          $inDeg[$v] = [int]$inDeg[$v] - 1
          if ([int]$inDeg[$v] -eq 0) { $q.Enqueue($v) }
        }
      }
      if ($visitedCount -lt $list.Count) {
        throw "Milestone dependency cycle detected in DESIGN_SPEC.md."
      }
    }

    $script:milestoneCacheKey = $cKey
    $script:milestoneCacheVal = $list
    return ,$list
  }

  function Get-MilestoneStatuses {
    $map = @{}
    foreach ($ln in (Get-UnfencedLines $stateFile)) {
      $trim = $ln.Trim()
      if (-not $trim -or $trim -match '(?i)(?:\b(?:if|when|before|until|awaiting)\b|\btarget\s*:)') { continue }
      if ($trim -match '(?i)^(?:[-*]\s*(?:\[([xX ])\]\s*)?|\|\s*)?\*{0,2}(M\d+)\*{0,2}(?:\s*\([^)]*\))?\s*(?:[:|]\s*|\s+-\s+)\*{0,2}(NOT\s+DONE|NOT\s+COMPLETE|NOT\s+APPROVED|MILESTONE_APPROVED|APPROVED|DONE|COMPLETE|PENDING|IN_PROGRESS|IN-PROGRESS|TODO|OPEN|FAILED)\*{0,2}\b') {
        $box = $Matches[1]
        $id  = $Matches[2].ToUpperInvariant()
        $st  = ($Matches[3] -replace '\s+', ' ').ToUpperInvariant()
        if ($box -eq " " -or $st -match '^(?:NOT |PENDING|IN_PROGRESS|IN-PROGRESS|TODO|OPEN|FAILED)') {
          $map[$id] = "PENDING"
        } else {
          $map[$id] = "APPROVED"
        }
      }
    }
    return $map
  }

  function Get-EffectiveApprovedSet {
    $approvedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ((Test-Path Variable:script:inStage2Mode) -and $script:inStage2Mode -and (Test-Path Variable:hostCp) -and $null -ne $hostCp -and -not $DryRun) {
      foreach ($a in @($hostCp.Approved)) {
        if (-not [string]::IsNullOrWhiteSpace($a)) { [void]$approvedSet.Add($a.ToUpperInvariant()) }
      }
      return ,$approvedSet
    }
    $statuses = Get-MilestoneStatuses
    foreach ($k in $statuses.Keys) {
      if ($statuses[$k] -eq "APPROVED") { [void]$approvedSet.Add($k) }
    }
    return ,$approvedSet
  }

  function Get-AcceptanceSpecInfo([string]$SpecPath) {
    $cmds = [System.Collections.Generic.List[string]]::new()
    $hasSection = $false
    $explicitNone = $false
    if (-not (Test-Path -LiteralPath $SpecPath -PathType Leaf)) {
      return [pscustomobject]@{ HasSection = $false; ExplicitNone = $false; Commands = $cmds }
    }
    $lines = Get-UnfencedLines $SpecPath
    $inChecklist = $false
    foreach ($ln in $lines) {
      if ($ln -match '(?i)^##\s+Acceptance\s+Checklist\b') {
        $inChecklist = $true
        $hasSection = $true
        continue
      }
      if ($inChecklist -and $ln -match '^##\s+') {
        break
      }
      if ($inChecklist -and $ln.Trim() -match '(?i)^(?:[-*]\s*(?:\[[xX ]\]\s*)?|\d+\.\s+)?\*{0,2}verify\*{0,2}\s*:\s*(.+)$') {
        $rawCmd = $Matches[1].Trim()
        if ($rawCmd.Length -ge 2 -and $rawCmd.StartsWith('`') -and $rawCmd.EndsWith('`') -and $rawCmd.IndexOf('`', 1) -eq ($rawCmd.Length - 1)) {
          $rawCmd = $rawCmd.Substring(1, $rawCmd.Length - 2).Trim()
        }
        if ($rawCmd -match '(?i)^none$') {
          $explicitNone = $true
        } elseif (-not [string]::IsNullOrWhiteSpace($rawCmd)) {
          $cmds.Add($rawCmd)
        }
      }
    }
    return [pscustomobject]@{ HasSection = $hasSection; ExplicitNone = $explicitNone; Commands = $cmds }
  }

  function Inspect-SpecCandidate([string]$CandidateSpec) {
    if (-not $CandidateSpec -or -not (Test-Path -LiteralPath $CandidateSpec -PathType Leaf)) {
      return [pscustomobject]@{ Exists = $false; NonEmpty = $false; ParseOk = $true; MilestoneCount = 0; Pinworthy = $false }
    }
    $rawBody = [System.IO.File]::ReadAllText($CandidateSpec, $u8)
    if ([string]::IsNullOrWhiteSpace($rawBody)) {
      return [pscustomobject]@{ Exists = $true; NonEmpty = $false; ParseOk = $true; MilestoneCount = 0; Pinworthy = $false }
    }
    try {
      $mItems = Get-MilestoneMap -SpecPath $CandidateSpec
      $acc = Get-AcceptanceSpecInfo -SpecPath $CandidateSpec
      $okPin = ($mItems.Count -gt 0 -and ($acc.Commands.Count -gt 0 -or $acc.ExplicitNone))
      return [pscustomobject]@{ Exists = $true; NonEmpty = $true; ParseOk = $true; MilestoneCount = $mItems.Count; Pinworthy = $okPin }
    } catch {
      return [pscustomobject]@{ Exists = $true; NonEmpty = $true; ParseOk = $false; MilestoneCount = 0; Pinworthy = $false }
    }
  }

  function Test-PinworthySpec([string]$CandidateSpec) {
    return (Inspect-SpecCandidate $CandidateSpec).Pinworthy
  }

  function Resolve-NextMilestone {
    if ((Test-Path Variable:Fresh) -and $Fresh -and (Test-Path Variable:DryRun) -and $DryRun) { return "COLD_START" }
    $usePin = (-not ((Test-Path Variable:ignoreStaleHostPins) -and $ignoreStaleHostPins) -and (Test-Path Variable:hostSpecPin) -and $hostSpecPin -and (Test-PinworthySpec $hostSpecPin))
    $effSpec = if ($usePin) { $hostSpecPin } else { $specFile }
    $mList = $null
    try {
      $mList = Get-MilestoneMap -SpecPath $effSpec
    } catch {
      return "COLD_START"
    }
    if ($null -eq $mList -or $mList.Count -eq 0) { return "COLD_START" }
    $approvedSet = Get-EffectiveApprovedSet

    foreach ($m in $mList) {
      if (-not $approvedSet.Contains($m.Id)) {
        $depsReady = $true
        foreach ($d in $m.DependsOn) {
          if (-not $approvedSet.Contains($d)) { $depsReady = $false; break }
        }
        if ($depsReady) { return $m.Id }
      }
    }
    return "PHASE3_SIGNOFF"
  }

  function Sync-HostSpecPin([switch]$AllowTrustedImport) {
    if ($DryRun) { return }
    if (Test-Path -LiteralPath $hostSpecPin -PathType Leaf) {
      if (-not (Test-PinworthySpec $hostSpecPin)) {
        Remove-Item -LiteralPath $hostSpecPin -Force -ErrorAction SilentlyContinue
      } else {
        $pinTxt = [System.IO.File]::ReadAllText($hostSpecPin, $u8)
        $curTxt = if (Test-Path -LiteralPath $specFile -PathType Leaf) { [System.IO.File]::ReadAllText($specFile, $u8) } else { "" }
        if (-not [string]::Equals($pinTxt, $curTxt, [System.StringComparison]::Ordinal)) {
          Write-GuardedProjectFile $specFile $pinTxt
        }
        return
      }
    }
    if ($AllowTrustedImport -and $TrustExistingSpec -and (Test-Path -LiteralPath $specFile -PathType Leaf)) {
      $specInspect = Inspect-SpecCandidate $specFile
      if ($specInspect.Pinworthy) {
        Copy-Item -LiteralPath $specFile -Destination $hostSpecPin -Force
      } elseif (-not $specInspect.ParseOk -or $specInspect.MilestoneCount -gt 0) {
        Write-GuardedProjectFile $claudeOutFile "DESIGN_SPEC.md failed milestone/checklist validation; host Claude repair is required before execution.`n"
      }
    }
  }
  function Restore-HostPinnedInputs {
    if ($DryRun) { return }
    Sync-HostSpecPin
    if (Test-Path -LiteralPath $hostInitBasePin -PathType Leaf) {
      Write-GuardedProjectFile $initBaseFile ([System.IO.File]::ReadAllText($hostInitBasePin, $u8))
    }
    if (Test-Path -LiteralPath $hostPromptPin -PathType Leaf) {
      Write-GuardedProjectFile $promptStore ([System.IO.File]::ReadAllText($hostPromptPin, $u8))
      if (Test-Path -LiteralPath $specReqFile) {
        Assert-NoReparseUnderProject -RootDir $ProjectDir -CandidatePath $specReqFile
        Remove-Item -LiteralPath $specReqFile -Force -ErrorAction SilentlyContinue
      }
    }
  }
  if (-not $DryRun) {
    if (-not $script:inStage2Mode) {
      Sync-HostSpecPin -AllowTrustedImport
    } else {
      Restore-HostPinnedInputs
    }
  }

  function Scrub-WorkerStateApprovals {
    if ($DryRun -or -not (Test-Path -LiteralPath $stateFile -PathType Leaf)) { return }
    $hostSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($a in @($hostCp.Approved)) { if ($a) { [void]$hostSet.Add($a) } }
    $stMap = Get-MilestoneStatuses
    $toDemote = [System.Collections.Generic.List[string]]::new()
    foreach ($k in $stMap.Keys) {
      if ($stMap[$k] -eq "APPROVED" -and -not $hostSet.Contains($k)) {
        $toDemote.Add($k)
      }
    }
    if ($toDemote.Count -gt 0) {
      $rawSt = [System.IO.File]::ReadAllText($stateFile, $u8)
      $demoteLines = ($toDemote | Sort-Object | ForEach-Object { "- ${_}: IN_PROGRESS" }) -join "`n"
      Write-GuardedProjectFile $stateFile "$rawSt`n$demoteLines`n"
    }
  }

  function Test-AllMilestonesApproved {
    $usePinAll = (-not ((Test-Path Variable:ignoreStaleHostPins) -and $ignoreStaleHostPins) -and (Test-PinworthySpec $hostSpecPin))
    $authSpec = if ($usePinAll) { $hostSpecPin } else { $specFile }
    $mList = $null
    try { $mList = Get-MilestoneMap -SpecPath $authSpec } catch { return $false }
    if ($null -eq $mList -or $mList.Count -eq 0) { return $false }
    $approvedSet = Get-EffectiveApprovedSet
    foreach ($m in $mList) {
      if (-not $approvedSet.Contains($m.Id)) { return $false }
    }
    return $true
  }

  function Ensure-HostClaudeSpec([string]$StageLabel = "Stage 2") {
    if (-not $ignoreStaleHostPins -and (Test-PinworthySpec $hostSpecPin)) {
      Sync-HostSpecPin
      return 0
    }
    if ($DryRun) {
      if ($Fresh -or -not (Test-PinworthySpec $specFile)) {
        Write-Log "[DRY-RUN] Host runs spec-claude to lock valid DESIGN_SPEC.md (milestones + verify checklist) before $StageLabel dispatch."
      }
      return 0
    }
    if (Test-Path -LiteralPath $hostSpecPin -PathType Leaf) {
      Remove-Item -LiteralPath $hostSpecPin -Force -ErrorAction SilentlyContinue
    }
    Write-Log "[$StageLabel | Spec Lock] Running host-side spec-claude so Claude locks a pinworthy DESIGN_SPEC.md directly into host pin..."
    $reqSrc = if (Test-Path -LiteralPath $hostPromptPin -PathType Leaf) { $hostPromptPin } elseif (Test-Path -LiteralPath $promptStore -PathType Leaf) { $promptStore } else { $specFile }
    $specHdr = 'Ensure DESIGN_SPEC.md includes `## Milestone M1..Mk` AND `## Acceptance Checklist` with at least one `- verify: <cmd>` (or explicit `- verify: none`).'
    try {
      if ($reqSrc -eq $specFile) {
        [void](& $aiFlow -Action spec-claude -ProjectDir $ProjectDir -InFile $specFile -Header $specHdr -OutFile $hostSpecPin -Effort $Effort)
      } else {
        [void](& $aiFlow -Action spec-claude -ProjectDir $ProjectDir -PromptFile $reqSrc -Header $specHdr -OutFile $hostSpecPin -Effort $Effort)
      }
    } catch {
      $errMsg = $_.Exception.Message
      Write-Log "[$StageLabel | Spec Lock] Host spec-claude failed: $errMsg"
      return $(if (Is-QuotaText $errMsg) { 2 } else { 1 })
    }
    if (-not (Test-PinworthySpec $hostSpecPin)) {
      Remove-Item -LiteralPath $hostSpecPin -Force -ErrorAction SilentlyContinue
      Write-Log "[$StageLabel | Spec Lock] Host spec-claude did not produce both milestones and a usable Acceptance Checklist."
      return 1
    }
    Sync-HostSpecPin
    # Revalidate/reset milestone approvals whenever host spec was newly generated or repaired
    $hostCp.Approved = @()
    $hostCp.PendingAudit = ""
    $hostCp.PendingTree = ""
    Save-HostCheckpoint $hostCp
    Scrub-WorkerStateApprovals
    $mLocked = Get-MilestoneMap -SpecPath $hostSpecPin
    if (-not (Test-Path -LiteralPath $stateFile -PathType Leaf) -or [string]::IsNullOrWhiteSpace([System.IO.File]::ReadAllText($stateFile, $u8))) {
      $initLines = @($mLocked | ForEach-Object { "- $($_.Id): PENDING" }) -join "`n"
      Write-GuardedProjectFile $stateFile "# Workflow State`n$initLines`n"
    }
    return 0
  }

  function Get-RepoProgressFingerprint {
    if ($DryRun) { return "DRYRUN" }
    $statuses = Get-MilestoneStatuses
    $stPairs = @($statuses.Keys | Sort-Object | ForEach-Object { "$_=$($statuses[$_])" }) -join ";"
    $compFlag = Is-ProjectComplete
    $specLen = if (Test-Path -LiteralPath $specFile -PathType Leaf) { (Get-Item -LiteralPath $specFile).Length } else { 0 }
    $mCount = (Inspect-SpecCandidate $specFile).MilestoneCount
    $rulingHash = ""
    if (Test-Path -LiteralPath $claudeOutFile -PathType Leaf) {
      $normRuling = ([System.IO.File]::ReadAllText($claudeOutFile, $u8) -replace '\s+', ' ').Trim()
      if ($normRuling) {
        $rSha = [System.Security.Cryptography.SHA256]::Create()
        try { $rulingHash = ([BitConverter]::ToString($rSha.ComputeHash($u8.GetBytes($normRuling))) -replace '-', '').ToLowerInvariant() } finally { $rSha.Dispose() }
      }
    }
    $treeSha = (& $aiFlow -Action snapshot -ProjectDir $ProjectDir -Round -1 | Select-Object -Last 1).ToString().Trim()
    return "$compFlag|$mCount|$specLen|$stPairs|$rulingHash|$treeSha"
  }

  function Pack-TurnInput([string]$StageRole) {
    $phaseTarget = Resolve-NextMilestone
    if (-not $DryRun -and $phaseTarget -ne "COLD_START") {
      if (-not (Test-PinworthySpec $hostSpecPin)) {
        throw "Refusing to pack live milestone '$phaseTarget' without a validated host spec pin."
      }
      Sync-HostSpecPin
    }
    $destTurn = if ($DryRun) {
      if ($previewFull) { $previewFull } else { Join-Path $hostPinDir "dryrun_turn_input.md" }
    } else {
      $turnInput
    }
    $hdr = [System.Text.StringBuilder]::new()
    [void]$hdr.AppendLine(('# Autonomous Execution Contract ({0})' -f $StageRole))
    [void]$hdr.AppendLine(('- Shared deterministic engine: "{0}".' -f $aiFlow))
    [void]$hdr.AppendLine('- Strict Hierarchy (`Claude > Codex > Gemini`): Claude is Supreme Architect & Judge (`0` file edits); Codex is Read-Only Auditor in Stage 1 (`0` file edits; Stage-2 fallback writer ONLY after confirmed Gemini quota exhaustion); Gemini is Stage-1 Worker (`Gemini Carbon` retains full authority to re-analyze findings against real code/tests, log `REJECTED(1-line proof)` for provable Codex false positives, or write `.ai-workflow/GEMINI_REBUTTAL.md` before invoking `ask-claude -Preset fix-plan`).')
    [void]$hdr.AppendLine('- Append status events strictly at EOF of `.ai-workflow/ISSUES_LEDGER.md` and update `.ai-workflow/STATE.md` before finishing.')

    $hasStateFile = (-not ($Fresh -and $DryRun) -and (Test-Path -LiteralPath $stateFile -PathType Leaf))
    $hasClaudeFeedback = (-not ($Fresh -and $DryRun) -and (Test-Path -LiteralPath $claudeOutFile -PathType Leaf))
    $omitLedgerSwitch = ($Fresh -and $DryRun)

    if ($phaseTarget -eq "COLD_START") {
      $hasPromptStore = Test-Path -LiteralPath $promptStore -PathType Leaf
      $useSuppliedPrompt = (($Fresh -and -not [string]::IsNullOrWhiteSpace($Prompt)) -or (-not $hasPromptStore -and -not [string]::IsNullOrWhiteSpace($Prompt)))
      $rawReq = if ($useSuppliedPrompt) {
        $Prompt
      } elseif ($hasPromptStore) {
        [System.IO.File]::ReadAllText($promptStore, $u8)
      } elseif (Test-Path -LiteralPath $specFile -PathType Leaf) {
        [System.IO.File]::ReadAllText($specFile, $u8)
      } else { "" }
      [void]$hdr.AppendLine('')
      [void]$hdr.AppendLine('## Task: Phase 0+1 Grounded Spec Lock')
      $srcFlag = if ($useSuppliedPrompt -or $hasPromptStore) { ('-PromptFile "{0}"' -f $promptStore) } else { ('-InFile "{0}"' -f $specFile) }
      [void]$hdr.AppendLine(('1. Run `& "{0}" -Action spec-claude -ProjectDir "{1}" {2}` (pass `-Targets` for relevant files/dirs; ensure `DESIGN_SPEC.md` declares `## Milestone M1..Mk` and `## Acceptance Checklist` commands).' -f $aiFlow, $ProjectDir, $srcFlag))
      [void]$hdr.AppendLine(('2. If `> 2` files / new architecture, run `& "{0}" -Action ask-codex -Mode readonly -Model "{1}" -Preset design-critique -SpecFile .ai-workflow/DESIGN_SPEC.md` (if running on Gemini Carbon, re-analyze gaps in `GEMINI_DESIGN_REVIEW.md` if needed) and refine via `ask-claude -Preset architect` if `[P0]`/`[P1]` gaps appear.' -f $aiFlow, $GptModel))
      [void]$hdr.AppendLine('3. Record locked milestones as `- M1: PENDING` in `.ai-workflow/STATE.md`.')
      [void]$hdr.AppendLine(("`n## Source Request / Draft`n{0}" -f $rawReq))
      [void](& $aiFlow -Action pack -ProjectDir $ProjectDir -Header $hdr.ToString() -NoLedger -OutFile $destTurn)
    } elseif ($phaseTarget -eq "PHASE3_SIGNOFF") {
      [void]$hdr.AppendLine('')
      [void]$hdr.AppendLine('## Task: Phase 3 Full Verification & Pre-Sign-Off Check')
      [void]$hdr.AppendLine(('1. Run every verification command from `## Acceptance Checklist` via `& "{0}" -Action verify -CommandLine "<exact_cmd>"`.' -f $aiFlow))
      [void]$hdr.AppendLine('2. If `.ai-workflow/CLAUDE_OUT.md` lists open defects from a prior sign-off check, fix every item, re-run verification, and append `FIXED` entries via `ledger-append`. Once all checks pass cleanly, write `PROJECT_COMPLETE` on its own line in `.ai-workflow/STATE.md` so the host runner executes Claude''s authoritative `-FullCumulative` sign-off gate.')
      $packExtras = if ($hasClaudeFeedback) { @($claudeOutFile) } else { @() }
      $effPackSpec = if (-not $ignoreStaleHostPins -and (Test-PinworthySpec $hostSpecPin)) { $hostSpecPin } else { $specFile }
      $packArgs = @{
        Action     = "pack"
        ProjectDir = $ProjectDir
        Header     = $hdr.ToString()
        SpecFile   = $effPackSpec
        ExtraFiles = $packExtras
        OutFile    = $destTurn
        NoLedger   = $omitLedgerSwitch
      }
      if ($hasStateFile) { $packArgs["TailFile"] = $stateFile }
      [void](& $aiFlow @packArgs)
    } else {
      [void]$hdr.AppendLine('')
      [void]$hdr.AppendLine(('## Task: Execute Milestone {0} Only' -f $phaseTarget))
      [void]$hdr.AppendLine(('1. Implement ONLY `{0}` strictly per `DESIGN_SPEC.md` and run `& "{1}" -Action verify -CommandLine "<acceptance_cmd>"`.' -f $phaseTarget, $aiFlow))
      if ($StageRole -like "*Stage 1*") {
        [void]$hdr.AppendLine(('2. Run `& "{0}" -Action audit-codex -Round 1 -Model "{1}" -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone {2}`. Fix clearly valid mechanical `[P2]` nits directly; for ANY `[P0]`/`[P1]` finding, run `& "{0}" -Action ask-claude -Preset fix-plan -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone {2} -TailFile .ai-workflow/CODEX_OUT.md -OutFile .ai-workflow/FIX_PLAN.md`, apply `FIX_PLAN.md`, and re-run `verify`. (If running on Gemini Carbon, re-analyze findings first: log `REJECTED(1-line proof)` in `ISSUES_LEDGER.md` for provable false positives, or write `.ai-workflow/GEMINI_REBUTTAL.md` before calling `ask-claude -Preset fix-plan`, which auto-attaches fresh rebuttals.)' -f $aiFlow, $GptModel, $phaseTarget))
        [void]$hdr.AppendLine(('3. Record `{0}: MILESTONE_APPROVED` in `.ai-workflow/STATE.md` ONLY after checks and review pass cleanly.' -f $phaseTarget))
      } else {
        [void]$hdr.AppendLine(('2. If `.ai-workflow/CLAUDE_OUT.md` contains findings for `{0}`, apply every required fix, re-verify locally, and append `FIXED` entries to `.ai-workflow/ISSUES_LEDGER.md`. Once local verification passes cleanly, record `- {0}: IN_PROGRESS` in `.ai-workflow/STATE.md` (NEVER write `MILESTONE_APPROVED` directly in Stage 2 -- the host runner executes `audit-claude` outside your sandbox immediately after your turn and writes `{0}: MILESTONE_APPROVED` only upon exact `APPROVED_NO_ISSUES`).' -f $phaseTarget))
      }
      $packExtras = if ($hasClaudeFeedback) { @($claudeOutFile) } else { @() }
      $effPackSpec = if (-not $ignoreStaleHostPins -and (Test-PinworthySpec $hostSpecPin)) { $hostSpecPin } else { $specFile }
      $packArgs = @{
        Action     = "pack"
        ProjectDir = $ProjectDir
        Header     = $hdr.ToString()
        SpecFile   = $effPackSpec
        Milestone  = $phaseTarget
        ExtraFiles = $packExtras
        OutFile    = $destTurn
        NoLedger   = $omitLedgerSwitch
      }
      if ($hasStateFile) { $packArgs["TailFile"] = $stateFile }
      [void](& $aiFlow @packArgs)
    }
    return $phaseTarget
  }

  # Parses stream-json telemetry for agy, codex, and claude formats (derives QuotaHit strictly from terminal provider quota diagnostics; accepts unstructured output ONLY when zero JSON stream events arrived)
  function Parse-TurnTelemetry([string]$JsonLogPath, [string]$ErrLogPath, [int]$ExitCode, [string]$Provider) {
    $score = [long]0
    $stderrQuota = $false
    $plainTextQuota = $false
    $lastEventQuota = $false
    $explicitNonQuotaDiag = $false
    $sawAnyJsonEvent = $false
    $sawTerminal = $false
    $turnFailed = ($ExitCode -ne 0)

    function Add-ScalarDiagParts($Node, [int]$Depth, [System.Collections.Generic.List[string]]$OutList) {
      if ($null -eq $Node -or $Depth -gt 3) { return }
      if ($Node -is [string] -or $Node -is [ValueType]) {
        $sv = ([string]$Node).Trim()
        if ($sv -and $sv -notmatch '^(?i:success|failed|error|incomplete|cancelled|canceled)$') {
          $OutList.Add($sv)
        }
        return
      }
      if ($Node -is [System.Array]) {
        foreach ($el in $Node) { Add-ScalarDiagParts -Node $el -Depth ($Depth + 1) -OutList $OutList }
        return
      }
      foreach ($pName in @("error", "code", "error_code", "type", "reason", "status", "status_detail", "message")) {
        if ($Node.PSObject.Properties[$pName] -and $null -ne $Node.$pName) {
          Add-ScalarDiagParts -Node $Node.$pName -Depth ($Depth + 1) -OutList $OutList
        }
      }
    }

    function Get-EventDiagnosticText($Obj, [string]$ProvName, [bool]$AllowResultField) {
      if ($null -eq $Obj) { return "" }
      $diagParts = [System.Collections.Generic.List[string]]::new()
      foreach ($propName in @("error", "code", "error_code", "reason", "status_detail", "message")) {
        if ($Obj.PSObject.Properties[$propName] -and $null -ne $Obj.$propName) {
          Add-ScalarDiagParts -Node $Obj.$propName -Depth 1 -OutList $diagParts
        }
      }
      if ($Obj.PSObject.Properties["status"] -and $null -ne $Obj.status) {
        Add-ScalarDiagParts -Node $Obj.status -Depth 1 -OutList $diagParts
      }
      if ($AllowResultField -and $diagParts.Count -eq 0 -and $ProvName -eq "claude" -and $Obj.PSObject.Properties["result"] -and $null -ne $Obj.result) {
        $resStr = ([string]$Obj.result).Trim()
        if ($resStr -notmatch '[\r\n]' -and $resStr.Length -le 300) {
          $diagParts.Add($resStr)
        }
      }
      return (($diagParts -join " ").Trim())
    }

    if (Test-Path -LiteralPath $ErrLogPath -PathType Leaf) {
      $errTxt = [System.IO.File]::ReadAllText($ErrLogPath, $u8)
      if ($ExitCode -ne 0 -and (Is-QuotaText $errTxt)) {
        $stderrQuota = $true
      }
    }

    if (Test-Path -LiteralPath $JsonLogPath -PathType Leaf) {
      foreach ($line in [System.IO.File]::ReadLines($JsonLogPath, $u8)) {
        $trim = $line.Trim()
        if (-not $trim) { continue }
        if (-not $trim.StartsWith("{")) {
          if ($ExitCode -ne 0 -and -not $sawAnyJsonEvent -and (Is-QuotaText $trim)) { $plainTextQuota = $true }
          continue
        }
        $ev = $null
        try {
          $ev = $trim | ConvertFrom-Json -ErrorAction Stop
        } catch {
          if ($ExitCode -ne 0 -and -not $sawAnyJsonEvent -and (Is-QuotaText $trim)) { $plainTextQuota = $true }
          continue
        }
        if ($null -eq $ev) { continue }
        $sawAnyJsonEvent = $true

        if ($Provider -eq "agy") {
          $evName = if ($ev.PSObject.Properties["event"] -and $null -ne $ev.event) { [string]$ev.event } else { "" }
          if ($evName -eq "error") {
            $turnFailed = $true
            $errDiag = Get-EventDiagnosticText -Obj $ev -ProvName "agy" -AllowResultField $false
            if (-not [string]::IsNullOrWhiteSpace($errDiag)) {
              $lastEventQuota = (Is-QuotaText $errDiag)
              $explicitNonQuotaDiag = (-not $lastEventQuota)
            }
          } elseif ($evName -eq "result" -and $ev.PSObject.Properties["result"] -and $null -ne $ev.result) {
            $sawTerminal = $true
            $res = $ev.result
            $resStatus = if ($res.PSObject.Properties["status"]) { [string]$res.status } else { "" }
            if ($resStatus -ne "SUCCESS") {
              $turnFailed = $true
              $errDetail = Get-EventDiagnosticText -Obj $res -ProvName "agy" -AllowResultField $false
              if (-not [string]::IsNullOrWhiteSpace($errDetail)) {
                $lastEventQuota = (Is-QuotaText $errDetail)
                $explicitNonQuotaDiag = (-not $lastEventQuota)
              }
            } elseif ($ExitCode -eq 0) {
              $turnFailed = $false
              $lastEventQuota = $false
              $explicitNonQuotaDiag = $false
            }
            if ($res.PSObject.Properties["usage"] -and $null -ne $res.usage) {
              $u = $res.usage
              $inTok = 0L; $cacheTok = 0L; $outTok = 0L; $thinkTok = 0L
              if ($u.PSObject.Properties["input_tokens"] -and $null -ne $u.input_tokens) { [void][long]::TryParse([string]$u.input_tokens, [ref]$inTok) }
              if ($u.PSObject.Properties["cache_read_tokens"] -and $null -ne $u.cache_read_tokens) { [void][long]::TryParse([string]$u.cache_read_tokens, [ref]$cacheTok) }
              if ($u.PSObject.Properties["output_tokens"] -and $null -ne $u.output_tokens) { [void][long]::TryParse([string]$u.output_tokens, [ref]$outTok) }
              if ($u.PSObject.Properties["thinking_tokens"] -and $null -ne $u.thinking_tokens) { [void][long]::TryParse([string]$u.thinking_tokens, [ref]$thinkTok) }
              $score += [long]([math]::Round($inTok + (0.1 * $cacheTok) + (4.0 * ($outTok + $thinkTok))))
            }
          } elseif ($evName -ne "") {
            $lastEventQuota = $false
            $explicitNonQuotaDiag = $false
          }
        } elseif ($Provider -eq "codex") {
          $evType = if ($ev.PSObject.Properties["type"] -and $null -ne $ev.type) { [string]$ev.type } else { "" }
          if ($evType -in @("error", "turn.failed")) {
            $turnFailed = $true
            $cxDiag = Get-EventDiagnosticText -Obj $ev -ProvName "codex" -AllowResultField $false
            if (-not [string]::IsNullOrWhiteSpace($cxDiag)) {
              $lastEventQuota = (Is-QuotaText $cxDiag)
              $explicitNonQuotaDiag = (-not $lastEventQuota)
            }
            if ($evType -eq "turn.failed") {
              $sawTerminal = $true
            }
          } elseif ($evType -eq "turn.completed") {
            $sawTerminal = $true
            if ($ExitCode -eq 0) {
              $turnFailed = $false
              $lastEventQuota = $false
              $explicitNonQuotaDiag = $false
            }
            if ($ev.PSObject.Properties["usage"] -and $null -ne $ev.usage) {
              $u = $ev.usage
              $inTotal = 0L; $inCached = 0L; $outTotal = 0L
              if ($u.PSObject.Properties["input_tokens"] -and $null -ne $u.input_tokens) { [void][long]::TryParse([string]$u.input_tokens, [ref]$inTotal) }
              if ($u.PSObject.Properties["cached_input_tokens"] -and $null -ne $u.cached_input_tokens) { [void][long]::TryParse([string]$u.cached_input_tokens, [ref]$inCached) }
              if ($u.PSObject.Properties["output_tokens"] -and $null -ne $u.output_tokens) { [void][long]::TryParse([string]$u.output_tokens, [ref]$outTotal) }
              $uncached = [Math]::Max(0L, $inTotal - $inCached)
              $score += [long]([math]::Round($uncached + (0.1 * $inCached) + (4.0 * $outTotal)))
            }
          } elseif ($evType -ne "") {
            $lastEventQuota = $false
            $explicitNonQuotaDiag = $false
          }
        } elseif ($Provider -eq "claude") {
          $evType = if ($ev.PSObject.Properties["type"] -and $null -ne $ev.type) { [string]$ev.type } else { "" }
          if ($evType -eq "result") {
            $sawTerminal = $true
            if ($ev.PSObject.Properties["is_error"] -and $ev.is_error -eq $true) {
              $turnFailed = $true
              $clDiag = Get-EventDiagnosticText -Obj $ev -ProvName "claude" -AllowResultField $true
              if (-not [string]::IsNullOrWhiteSpace($clDiag)) {
                $lastEventQuota = (Is-QuotaText $clDiag)
                $explicitNonQuotaDiag = (-not $lastEventQuota)
              }
            } elseif ($ExitCode -eq 0) {
              $turnFailed = $false
              $lastEventQuota = $false
              $explicitNonQuotaDiag = $false
            }
            if ($ev.PSObject.Properties["usage"] -and $null -ne $ev.usage) {
              $u = $ev.usage
              $inTok = 0L; $cWrite = 0L; $cRead = 0L; $outTok = 0L
              if ($u.PSObject.Properties["input_tokens"] -and $null -ne $u.input_tokens) { [void][long]::TryParse([string]$u.input_tokens, [ref]$inTok) }
              if ($u.PSObject.Properties["cache_creation_input_tokens"] -and $null -ne $u.cache_creation_input_tokens) { [void][long]::TryParse([string]$u.cache_creation_input_tokens, [ref]$cWrite) }
              if ($u.PSObject.Properties["cache_read_input_tokens"] -and $null -ne $u.cache_read_input_tokens) { [void][long]::TryParse([string]$u.cache_read_input_tokens, [ref]$cRead) }
              if ($u.PSObject.Properties["output_tokens"] -and $null -ne $u.output_tokens) { [void][long]::TryParse([string]$u.output_tokens, [ref]$outTok) }
              $score += [long]([math]::Round($inTok + (1.25 * $cWrite) + (0.1 * $cRead) + (4.0 * $outTok)))
            }
          }
        }
      }
    }
    if (-not $sawTerminal -and $ExitCode -eq 0) { $turnFailed = $true }
    $quotaCandidate = if ($explicitNonQuotaDiag) {
      $false
    } elseif ($sawAnyJsonEvent) {
      ($sawTerminal -and $lastEventQuota)
    } else {
      ($plainTextQuota -or $stderrQuota)
    }
    $quotaHit = ($turnFailed -and $quotaCandidate)
    return [pscustomobject]@{ Score = $score; QuotaHit = $quotaHit; TurnFailed = $turnFailed; SawTerminal = $sawTerminal }
  }

  function Invoke-CmdRedirect([string]$ExePath, [string]$CliArgs, [string]$InPath, [string]$OutPath, [string]$ErrPath) {
    $safeExe = Assert-CmdSafePath $ExePath
    $safeIn  = if ($InPath) { Assert-CmdSafePath $InPath } else { "" }
    $safeOut = Assert-CmdSafePath $OutPath
    $safeErr = Assert-CmdSafePath $ErrPath
    Assert-NoReparseUnderProject -RootDir $ProjectDir -CandidatePath $safeOut
    Assert-NoReparseUnderProject -RootDir $ProjectDir -CandidatePath $safeErr
    $inRedirect = if ($safeIn) { "< `"$safeIn`"" } else { "< NUL" }
    $cmdSys = Join-Path $env:SystemRoot "System32\cmd.exe"
    $fullCmdLine = "`"$cmdSys`" /d /s /c `"`"$safeExe`" $CliArgs $inRedirect > `"$safeOut`" 2> `"$safeErr`"`""
    $didTimeout = $false
    $code = [AiFlow.WinJobRunner]::RunInJob($fullCmdLine, $ProjectDir, [uint32]($TurnTimeoutSec * 1000), [ref]$didTimeout)
    return [pscustomobject]@{ ExitCode = $code; TimedOut = $didTimeout }
  }

  function Verify-HostFinalSignoff {
    Restore-HostPinnedInputs
    if ($script:inStage2Mode -and -not (Test-Path -LiteralPath $hostSpecPin -PathType Leaf)) {
      Write-Log "[Sign-Off Gate] Trusted outside-workspace spec pin is missing in Stage 2 -- failing closed."
      return [pscustomobject]@{ Approved = $false; StopCode = 1 }
    }
    if (-not (Test-AllMilestonesApproved)) {
      Write-Log "[Sign-Off Gate] STATE.md claims PROJECT_COMPLETE, but not all DESIGN_SPEC.md milestones are APPROVED -- reopening."
      $prevState = if (Test-Path -LiteralPath $stateFile -PathType Leaf) { [System.IO.File]::ReadAllText($stateFile, $u8) } else { "" }
      Write-GuardedProjectFile $stateFile "$prevState`nStatus: NOT PROJECT_COMPLETE (unapproved milestones remain)`n"
      return [pscustomobject]@{ Approved = $false; StopCode = 0 }
    }
    $authSpec = if (Test-Path -LiteralPath $hostSpecPin -PathType Leaf) { $hostSpecPin } else { $specFile }
    $accInfo = Get-AcceptanceSpecInfo -SpecPath $authSpec
    $accCmds = $accInfo.Commands
    if ($accCmds.Count -eq 0 -and -not $accInfo.ExplicitNone) {
      Write-Log "[Sign-Off Gate] Acceptance Checklist defines zero runnable 'verify:' commands (and no explicit 'verify: none') -- reopening."
      Write-GuardedProjectFile $claudeOutFile "Acceptance Checklist in DESIGN_SPEC.md lacks runnable '- verify: <cmd>' entries required for host sign-off.`n"
      $prevState = if (Test-Path -LiteralPath $stateFile -PathType Leaf) { [System.IO.File]::ReadAllText($stateFile, $u8) } else { "" }
      Write-GuardedProjectFile $stateFile "$prevState`nStatus: NOT PROJECT_COMPLETE (missing runnable verify commands in Acceptance Checklist)`n"
      return [pscustomobject]@{ Approved = $false; StopCode = 0 }
    }
    $candTreeBefore = (& $aiFlow -Action snapshot -ProjectDir $ProjectDir -Round -1 | Select-Object -Last 1).ToString().Trim()
    $accSummary = [System.Text.StringBuilder]::new()
    $accEvidencePath = Join-Path $hostPinDir "host_acceptance_evidence.md"
    if ($accCmds.Count -gt 0) {
      [void]$accSummary.AppendLine("# Fresh Host Acceptance Verification on Candidate Snapshot ($candTreeBefore)")
      foreach ($ac in $accCmds) {
        Write-Log "[Sign-Off Gate] Running fresh host acceptance command: $ac"
        $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
        $vOut = ""
        $vExit = 0
        try {
          $vOut = (& $aiFlow -Action verify -ProjectDir $ProjectDir -CommandLine $ac 2>&1) -join "`n"
          $vExit = $LASTEXITCODE
        } catch {
          $vOut = $_.Exception.Message
          $vExit = 1
        } finally {
          $ErrorActionPreference = $prevEap
          $global:LASTEXITCODE = 0
        }
        if ($vExit -ne 0 -or $vOut -notmatch 'VERIFY_PASS') {
          Write-Log "[Sign-Off Gate] Host acceptance command failed ($ac) -- reopening STATE.md."
          Write-GuardedProjectFile $claudeOutFile "Host acceptance command failed: $ac`n$vOut`n"
          $prevState = if (Test-Path -LiteralPath $stateFile -PathType Leaf) { [System.IO.File]::ReadAllText($stateFile, $u8) } else { "" }
          Write-GuardedProjectFile $stateFile "$prevState`nStatus: NOT PROJECT_COMPLETE (host acceptance verification failed)`n"
          return [pscustomobject]@{ Approved = $false; StopCode = 0 }
        }
        [void]$accSummary.AppendLine("## Command: $ac")
        [void]$accSummary.AppendLine($vOut.Trim())
      }
      [System.IO.File]::WriteAllText($accEvidencePath, $accSummary.ToString(), $u8)
    } else {
      [System.IO.File]::WriteAllText($accEvidencePath, "# Explicit Manual/Zero-Command Acceptance Checklist (verify: none) on Candidate Snapshot ($candTreeBefore)`n", $u8)
    }
    $candTreeMid = (& $aiFlow -Action snapshot -ProjectDir $ProjectDir -Round -1 | Select-Object -Last 1).ToString().Trim()
    if ($candTreeMid -ne $candTreeBefore) {
      Write-Log "[Sign-Off Gate] Workspace mutated during acceptance command execution ($candTreeBefore -> $candTreeMid) -- reopening."
      Write-GuardedProjectFile $claudeOutFile "Acceptance verification mutated tracked/unignored workspace files ($candTreeBefore -> $candTreeMid); ensure verification is side-effect free.`n"
      $prevState = if (Test-Path -LiteralPath $stateFile -PathType Leaf) { [System.IO.File]::ReadAllText($stateFile, $u8) } else { "" }
      Write-GuardedProjectFile $stateFile "$prevState`nStatus: NOT PROJECT_COMPLETE (workspace mutated during acceptance check)`n"
      return [pscustomobject]@{ Approved = $false; StopCode = 0 }
    }
    $soExtras = @()
    if (Test-Path -LiteralPath $hostPromptPin -PathType Leaf) { $soExtras += $hostPromptPin }
    if (Test-Path -LiteralPath $accEvidencePath -PathType Leaf) { $soExtras += $accEvidencePath }
    $hostSignoffOut = Join-Path $hostPinDir "host_claude_signoff.md"
    Remove-Item -LiteralPath $hostSignoffOut, $signoffFile -Force -ErrorAction SilentlyContinue
    try {
      [void](& $aiFlow -Action audit-claude -ProjectDir $ProjectDir -Scope init -Preset signoff -FullCumulative -Targets @(".") -SpecFile $authSpec -ExtraFiles $soExtras -OutFile $hostSignoffOut -Effort $Effort)
    } catch {
      $errMsg = $_.Exception.Message
      Write-Log "[Sign-Off Gate] Host audit-claude failed: $errMsg"
      $code = if (Is-QuotaText $errMsg) { 2 } else { 1 }
      return [pscustomobject]@{ Approved = $false; StopCode = $code }
    }
    $soBody = if (Test-Path -LiteralPath $hostSignoffOut -PathType Leaf) { [System.IO.File]::ReadAllText($hostSignoffOut, $u8).Trim() } else { "" }
    $candTreeAfter = (& $aiFlow -Action snapshot -ProjectDir $ProjectDir -Round -1 | Select-Object -Last 1).ToString().Trim()
    if ($candTreeAfter -ne $candTreeBefore) {
      Write-Log "[Sign-Off Gate] Workspace changed during Claude sign-off ($candTreeBefore -> $candTreeAfter) -- reopening."
      $prevState = if (Test-Path -LiteralPath $stateFile -PathType Leaf) { [System.IO.File]::ReadAllText($stateFile, $u8) } else { "" }
      Write-GuardedProjectFile $stateFile "$prevState`nStatus: NOT PROJECT_COMPLETE (workspace mutated during sign-off)`n"
      return [pscustomobject]@{ Approved = $false; StopCode = 0 }
    }
    if ($soBody -match '^\s*PROJECT_COMPLETE\s*$') {
      Write-Log "[Sign-Off Gate] Host-verified Claude sign-off returned exact PROJECT_COMPLETE on candidate $candTreeBefore."
      Write-GuardedProjectFile $signoffFile "PROJECT_COMPLETE`n"
      Remove-Item -LiteralPath $claudeOutFile -Force -ErrorAction SilentlyContinue
      return [pscustomobject]@{ Approved = $true; StopCode = 0 }
    }
    Write-Log "[Sign-Off Gate] Host Claude sign-off found remaining gaps; reopening STATE.md for remediation."
    if (Test-Path -LiteralPath $hostSignoffOut -PathType Leaf) {
      Write-GuardedProjectFile $claudeOutFile ([System.IO.File]::ReadAllText($hostSignoffOut, $u8))
    }
    $prevState = if (Test-Path -LiteralPath $stateFile -PathType Leaf) { [System.IO.File]::ReadAllText($stateFile, $u8) } else { "" }
    Write-GuardedProjectFile $stateFile "$prevState`nStatus: NOT PROJECT_COMPLETE (reopened by host Claude sign-off)`n"
    return [pscustomobject]@{ Approved = $false; StopCode = 0 }
  }

  Write-Log "=== OVERNIGHT RUNNER V4 STARTED (Project: $ProjectDir | Run: $runStamp) ==="
  if (-not $DryRun) {
    Write-Log "Pre-flight OK: agy='$agyBin', codex='$codexBin', claude='$claudeBin'"
  }

  # =====================================================================
  # STAGE 1: CLAUDE (ARCHITECT) > CODEX (AUDITOR) > GEMINI (WORKER)
  # =====================================================================
  $geminiTurns = 0
  $geminiScore = [long]0
  $stallCount  = 0
  $stage1Reason = "completed"
  $allowStage2Handoff = $false
  $fatalStop = $false
  $verifiedComplete = $false

  if ($hostCp.Stage2Active) {
    $stage1Reason = "Resuming active Stage-2 failover checkpoint"
    $allowStage2Handoff = $true
  } elseif ($MaxGeminiTurns -eq 0 -and $DryRun) {
    $stage1Reason = "MaxGeminiTurns=0 (DryRun Stage-2 preview)"
    $allowStage2Handoff = $true
  }

  while ($MaxGeminiTurns -gt 0 -and -not $allowStage2Handoff) {
    if (Is-ProjectComplete) {
      if ($DryRun) {
        Write-Log "[DRY-RUN] Previewing Stage-1 host final sign-off gate (STATE.md has PROJECT_COMPLETE)."
        $stage1Reason = "DryRun"
        break
      }
      if (-not (Test-PinworthySpec $hostSpecPin)) {
        Sync-HostSpecPin -AllowTrustedImport
      }
      if (-not (Test-PinworthySpec $hostSpecPin)) {
        $specFixCode = Ensure-HostClaudeSpec -StageLabel "Stage 1"
        if ($specFixCode -eq 2) { $stage1Reason = "Host Claude quota reached during spec checklist repair"; break }
        if ($specFixCode -ne 0) { $stage1Reason = "Host Claude error during spec checklist repair"; $fatalStop = $true; break }
        continue
      }
      $soCheck = Verify-HostFinalSignoff
      if ($soCheck.Approved) { $verifiedComplete = $true; break }
      if ($soCheck.StopCode -eq 2) { $stage1Reason = "Host Claude quota reached during Stage-1 sign-off"; break }
      if ($soCheck.StopCode -ne 0) { $stage1Reason = "Host Claude error during Stage-1 sign-off"; $fatalStop = $true; break }
    }
    if ($geminiTurns -ge $MaxGeminiTurns) {
      $stage1Reason = "Reached configured MaxGeminiTurns ($MaxGeminiTurns) -- suspending resumable run"
      break
    }
    if ($MaxGeminiWeightedTokens -gt 0 -and $geminiScore -ge $MaxGeminiWeightedTokens) {
      $stage1Reason = "Reached configured MaxGeminiWeightedTokens ($geminiScore / $MaxGeminiWeightedTokens) -- suspending resumable run"
      break
    }

    $s1NeedsSpecLock = $false
    if (-not ($Fresh -and $DryRun)) {
      if (-not $DryRun) { Sync-HostSpecPin -AllowTrustedImport }
      $hasPin1 = (-not $ignoreStaleHostPins -and (Test-PinworthySpec $hostSpecPin))
      if (-not $hasPin1) {
        $specInsp1 = Inspect-SpecCandidate $specFile
        if ($specInsp1.NonEmpty -and (-not $DryRun -or -not $specInsp1.ParseOk -or ($specInsp1.MilestoneCount -gt 0 -and -not $specInsp1.Pinworthy))) {
          $s1NeedsSpecLock = $true
        }
      }
    }
    if ($s1NeedsSpecLock) {
      $s1LockCode = Ensure-HostClaudeSpec -StageLabel "Stage 1"
      if ($s1LockCode -eq 2) { $stage1Reason = "Host Claude quota reached during Stage-1 spec lock/repair"; break }
      if ($s1LockCode -ne 0) { $stage1Reason = "Host Claude error during Stage-1 spec lock/repair"; $fatalStop = $true; break }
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

    $turnJson = Join-Path $logsDir "stage1_${runStamp}_turn_$geminiTurns.jsonl"
    $turnErr  = Join-Path $logsDir "stage1_${runStamp}_turn_$geminiTurns.err"
    $runRes   = Invoke-CmdRedirect -ExePath $agyBin -CliArgs $agyArgs -InPath "" -OutPath $turnJson -ErrPath $turnErr
    if ($runRes.TimedOut) {
      $stage1Reason = "Stage-1 turn $geminiTurns timed out after ${TurnTimeoutSec}s"
      $fatalStop = $true
      break
    }
    $exitCode = $runRes.ExitCode
    $tel = Parse-TurnTelemetry -JsonLogPath $turnJson -ErrLogPath $turnErr -ExitCode $exitCode -Provider "agy"
    $geminiScore += $tel.Score
    Write-Log "[Stage 1 | Turn $geminiTurns] exit=$exitCode turnScore=$($tel.Score) cumulativeScore=$geminiScore quota=$($tel.QuotaHit)"

    if ($tel.QuotaHit) {
      $stage1Reason = "Confirmed Stage-1 Gemini quota exhaustion -- handing write role to Stage-2 Codex under host Claude supervision"
      $allowStage2Handoff = $true
      # Seed Stage 2 strictly with empty host approvals so every milestone requires explicit host Claude verification
      $hostCp.Stage2Active = $true
      $hostCp.Approved = @()
      Save-HostCheckpoint $hostCp
      break
    }
    if ($exitCode -ne 0 -or $tel.TurnFailed) {
      $stage1Reason = "Stage-1 non-quota CLI/protocol error (exit=$exitCode) -- stopping without Stage-2 handoff"
      $fatalStop = $true
      break
    }

    Sync-HostSpecPin
    if ($targetPhase -match '^M\d+$') {
      $curStatuses = Get-MilestoneStatuses
      if ($curStatuses.ContainsKey($targetPhase) -and $curStatuses[$targetPhase] -eq "APPROVED") {
        Remove-Item -LiteralPath $rebuttalFile -Force -ErrorAction SilentlyContinue
      }
    }

    $afterFp = Get-RepoProgressFingerprint
    if ($afterFp -eq $beforeFp) {
      $stallCount++
      if ($stallCount -ge $MaxStallTurns) {
        $stage1Reason = "Zero-progress stall across $stallCount consecutive Stage-1 turns"
        $fatalStop = $true
        break
      }
    } else {
      $stallCount = 0
    }
  }

  Write-Log "=== STAGE 1 ENDED: $stage1Reason ==="
  if ($verifiedComplete) {
    $hostCp.Stage2Active = $false; $hostCp.PendingAudit = ""; $hostCp.PendingTree = ""; Save-HostCheckpoint $hostCp
    Write-Log "=== PROJECT_COMPLETE VERIFIED DURING STAGE 1. STOPPING CLEANLY. ==="
    exit 0
  }
  if ($stage1Reason -eq "DryRun") { exit 0 }
  if ($fatalStop) { exit 1 }
  if (-not $allowStage2Handoff) {
    Write-Log "=== STAGE 1 SUSPENDED SAFELY (NON-QUOTA CAP). CHECK .ai-workflow/STATE.md TO RESUME. ==="
    exit 2
  }

  # =====================================================================
  # STAGE 2: CONFIRMED QUOTA FAILOVER -> HOST CLAUDE (JUDGE) > CODEX (WORKER)
  # =====================================================================
  $script:inStage2Mode = $true
  if (-not $DryRun) {
    Scrub-WorkerStateApprovals
  }
  $gptTurns = 0
  $gptScore = [long]0
  $stallCount = 0
  $stage2Reason = "completed"

  function Invoke-HostStage2MilestoneAudit([string]$MilestoneId) {
    Restore-HostPinnedInputs
    if (-not (Test-Path -LiteralPath $hostSpecPin -PathType Leaf)) {
      Write-Log "[Stage 2] Trusted outside-workspace spec pin missing before auditing $MilestoneId -- failing closed."
      return 1
    }
    Scrub-WorkerStateApprovals
    $auditTreeBefore = (& $aiFlow -Action snapshot -ProjectDir $ProjectDir -Round -1 | Select-Object -Last 1).ToString().Trim()
    Write-Log "[Stage 2] Running host-side Claude supervision audit for $MilestoneId on candidate $auditTreeBefore..."
    $hostAuditOut = Join-Path $hostPinDir "host_claude_audit_${MilestoneId}.md"
    Remove-Item -LiteralPath $hostAuditOut, $claudeOutFile -Force -ErrorAction SilentlyContinue
    try {
      [void](& $aiFlow -Action audit-claude -ProjectDir $ProjectDir -Scope init -Round 1 -FullCumulative -Targets @(".") -SpecFile $hostSpecPin -Milestone $MilestoneId -OutFile $hostAuditOut -Effort $Effort)
    } catch {
      $cErrMsg = $_.Exception.Message
      Write-Log "[Stage 2] Host audit-claude failed for ${MilestoneId}: $cErrMsg"
      return $(if (Is-QuotaText $cErrMsg) { 2 } else { 1 })
    }
    $auditTreeAfter = (& $aiFlow -Action snapshot -ProjectDir $ProjectDir -Round -1 | Select-Object -Last 1).ToString().Trim()
    if ($auditTreeAfter -ne $auditTreeBefore) {
      Write-Log "[Stage 2] Workspace changed during Claude supervision audit ($auditTreeBefore -> $auditTreeAfter); requeuing $MilestoneId."
      $hostCp.PendingAudit = ""
      $hostCp.PendingTree = ""
      Save-HostCheckpoint $hostCp
      return 0
    }
    $cBody = if (Test-Path -LiteralPath $hostAuditOut -PathType Leaf) { [System.IO.File]::ReadAllText($hostAuditOut, $u8).Trim() } else { "" }
    $hostCp.PendingAudit = ""
    $hostCp.PendingTree = ""
    if ($cBody -notmatch '^\s*APPROVED_NO_ISSUES\s*$') {
      Write-Log "[Stage 2] Host Claude audit did not return exact APPROVED_NO_ISSUES for $MilestoneId; keeping $MilestoneId PENDING."
      if (Test-Path -LiteralPath $hostAuditOut -PathType Leaf) {
        Write-GuardedProjectFile $claudeOutFile ([System.IO.File]::ReadAllText($hostAuditOut, $u8))
      }
      $prevSt = if (Test-Path -LiteralPath $stateFile -PathType Leaf) { [System.IO.File]::ReadAllText($stateFile, $u8) } else { "" }
      Write-GuardedProjectFile $stateFile "$prevSt`n- ${MilestoneId}: PENDING`n"
      Save-HostCheckpoint $hostCp
      return 0
    }
    Write-Log "[Stage 2] Host Claude audit approved $MilestoneId; recording host-owned approval."
    $appSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($a in @($hostCp.Approved)) { if ($a) { [void]$appSet.Add($a.ToUpperInvariant()) } }
    [void]$appSet.Add($MilestoneId.ToUpperInvariant())
    $hostCp.Approved = @($appSet | Sort-Object)
    Save-HostCheckpoint $hostCp
    $prevSt = if (Test-Path -LiteralPath $stateFile -PathType Leaf) { [System.IO.File]::ReadAllText($stateFile, $u8) } else { "" }
    Write-GuardedProjectFile $stateFile "$prevSt`n- ${MilestoneId}: MILESTONE_APPROVED`n"
    Remove-Item -LiteralPath $claudeOutFile, $rebuttalFile -Force -ErrorAction SilentlyContinue
    return 0
  }

  while ($true) {
    if (-not $DryRun -and -not [string]::IsNullOrWhiteSpace($hostCp.PendingAudit)) {
      $curTreeNow = (& $aiFlow -Action snapshot -ProjectDir $ProjectDir -Round -1 | Select-Object -Last 1).ToString().Trim()
      if ($curTreeNow -eq $hostCp.PendingTree) {
        Write-Log "[Stage 2 | Resume] Retrying pending host Claude audit for $($hostCp.PendingAudit) on unchanged candidate tree $curTreeNow..."
        $pendCode = Invoke-HostStage2MilestoneAudit -MilestoneId $hostCp.PendingAudit
        if ($pendCode -eq 2) { $stage2Reason = "Host Claude quota reached during resumed Stage-2 milestone supervision"; break }
        if ($pendCode -ne 0) { $stage2Reason = "Host Claude error during resumed Stage-2 milestone supervision"; $fatalStop = $true; break }
        continue
      } else {
        $hostCp.PendingAudit = ""
        $hostCp.PendingTree = ""
        Save-HostCheckpoint $hostCp
      }
    }

    if (Is-ProjectComplete) {
      if ($DryRun) {
        Write-Log "[DRY-RUN] Previewing Stage-2 host final sign-off gate (STATE.md has PROJECT_COMPLETE)."
        $stage2Reason = "DryRun"
        break
      }
      if (-not (Test-PinworthySpec $hostSpecPin)) {
        $specFixCode2 = Ensure-HostClaudeSpec
        if ($specFixCode2 -eq 2) { $stage2Reason = "Host Claude quota reached during Stage-2 spec checklist repair"; break }
        if ($specFixCode2 -ne 0) { $stage2Reason = "Host Claude error during Stage-2 spec checklist repair"; $fatalStop = $true; break }
        continue
      }
      $soCheck2 = Verify-HostFinalSignoff
      if ($soCheck2.Approved) { $verifiedComplete = $true; break }
      if ($soCheck2.StopCode -eq 2) { $stage2Reason = "Host Claude quota reached during Stage-2 sign-off"; break }
      if ($soCheck2.StopCode -ne 0) { $stage2Reason = "Host Claude error during Stage-2 sign-off"; $fatalStop = $true; break }
    }
    if ($gptTurns -ge $MaxGptTurns) {
      $stage2Reason = "Reached configured MaxGptTurns ($MaxGptTurns) -- suspending resumable run"
      break
    }
    if ($MaxGptWeightedTokens -gt 0 -and $gptScore -ge $MaxGptWeightedTokens) {
      $stage2Reason = "Reached configured MaxGptWeightedTokens ($gptScore / $MaxGptWeightedTokens) -- suspending resumable run"
      break
    }

    $specLockCode = Ensure-HostClaudeSpec
    if ($specLockCode -eq 2) { $stage2Reason = "Host Claude quota reached during Stage-2 cold-start spec lock"; break }
    if ($specLockCode -ne 0) { $stage2Reason = "Host Claude error during Stage-2 cold-start spec lock"; $fatalStop = $true; break }
    Restore-HostPinnedInputs
    if (-not $DryRun) { Scrub-WorkerStateApprovals }
    $beforeFp = Get-RepoProgressFingerprint
    $targetPhase = Pack-TurnInput -StageRole "Stage 2 Quota-Failover Worker ($GptModel)"
    $gptTurns++
    Write-Log "[Stage 2 | Turn $gptTurns/$MaxGptTurns | Target: $targetPhase] Taking over..."

    $turnJson = Join-Path $logsDir "stage2_${runStamp}_turn_$gptTurns.jsonl"
    $turnLast = Assert-CmdSafePath (Join-Path $logsDir "stage2_${runStamp}_turn_$gptTurns.last.md")
    $turnErr  = Join-Path $logsDir "stage2_${runStamp}_turn_$gptTurns.err"
    $skipGitFlag = if (-not $isRealGit) { " --skip-git-repo-check" } else { "" }
    $codexArgs = "exec -s workspace-write -c `"approval_policy='never'`" --ephemeral --json -c `"mcp_servers={}`" -c `"plugins={}`" -c `"notify=[]`" --disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation$skipGitFlag -m `"$GptModel`" -c `"model_reasoning_effort='$Effort'`" -o `"$turnLast`" -"
    if ($DryRun) {
      Write-Log "[DRY-RUN] cmd /d /s /c `"`"$codexBin`" $codexArgs < TURN_INPUT.md > turn.jsonl 2> turn.err`""
      $stage2Reason = "DryRun"
      break
    }

    $runRes = Invoke-CmdRedirect -ExePath $codexBin -CliArgs $codexArgs -InPath $turnInput -OutPath $turnJson -ErrPath $turnErr
    Sync-HostSpecPin
    Scrub-WorkerStateApprovals
    if ($runRes.TimedOut) {
      $stage2Reason = "Stage-2 turn $gptTurns timed out after ${TurnTimeoutSec}s"
      $fatalStop = $true
      break
    }
    $exitCode = $runRes.ExitCode
    $tel = Parse-TurnTelemetry -JsonLogPath $turnJson -ErrLogPath $turnErr -ExitCode $exitCode -Provider "codex"
    $gptScore += $tel.Score
    Write-Log "[Stage 2 | Turn $gptTurns] exit=$exitCode turnScore=$($tel.Score) cumulativeScore=$gptScore quota=$($tel.QuotaHit)"

    if ($tel.QuotaHit) {
      $stage2Reason = "Confirmed Stage-2 GPT quota limit -- suspending resumable run"
      break
    }
    if ($exitCode -ne 0 -or $tel.TurnFailed) {
      $stage2Reason = "Stage-2 CLI/protocol error (exit=$exitCode)"
      $fatalStop = $true
      break
    }

    # Host-side Claude supervision outside Codex's network-disabled sandbox (uses default -Preset review with -Targets . -FullCumulative)
    if ($targetPhase -match '^M\d+$') {
      $candTreeAfterTurn = (& $aiFlow -Action snapshot -ProjectDir $ProjectDir -Round -1 | Select-Object -Last 1).ToString().Trim()
      $hostCp.PendingAudit = $targetPhase
      $hostCp.PendingTree = $candTreeAfterTurn
      Save-HostCheckpoint $hostCp
      $audCode = Invoke-HostStage2MilestoneAudit -MilestoneId $targetPhase
      if ($audCode -eq 2) {
        $stage2Reason = "Host Claude quota reached during Stage-2 milestone supervision"
        break
      }
      if ($audCode -ne 0) {
        $stage2Reason = "Host Claude error during Stage-2 milestone supervision"
        $fatalStop = $true
        break
      }
    }

    Sync-HostSpecPin
    if ($targetPhase -match '^M\d+$') {
      $curStatuses = Get-MilestoneStatuses
      if ($curStatuses.ContainsKey($targetPhase) -and $curStatuses[$targetPhase] -eq "APPROVED") {
        Remove-Item -LiteralPath $rebuttalFile -Force -ErrorAction SilentlyContinue
      }
    }

    $afterFp = Get-RepoProgressFingerprint
    if ($afterFp -eq $beforeFp) {
      $stallCount++
      if ($stallCount -ge $MaxStallTurns) {
        $stage2Reason = "Zero-progress stall across $stallCount consecutive Stage-2 turns"
        $fatalStop = $true
        break
      }
    } else {
      $stallCount = 0
    }
  }

  Write-Log "=== STAGE 2 ENDED: $stage2Reason ==="
  if ($stage2Reason -eq "DryRun" -or $verifiedComplete) {
    if ($verifiedComplete) {
      $hostCp.Stage2Active = $false; $hostCp.PendingAudit = ""; $hostCp.PendingTree = ""; Save-HostCheckpoint $hostCp
      Write-Log "=== PROJECT_COMPLETE VERIFIED DURING STAGE 2 (GPT + CLAUDE GATE). STOPPING CLEANLY. ==="
    }
    exit 0
  }
  if ($fatalStop) { exit 1 }
  Write-Log "=== STOPPED SAFELY WITH STATE PRESERVED. CHECK .ai-workflow/STATE.md TO RESUME. ==="
  exit 2
} finally {
  if ($null -ne $runnerLock) { $runnerLock.Dispose() }
  Set-Location -LiteralPath $callerDir
  [System.Environment]::CurrentDirectory = $origDotNetCwd
}

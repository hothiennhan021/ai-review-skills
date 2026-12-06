<#
.SYNOPSIS
  Deterministic 0-token execution engine (v4) for `ai-review-skills`.
  Embeds v1 Gold-Standard role presets, atomic 1-turn spec/audit/build/delegation pipelines,
  UTF-8 No-BOM I/O, PS 5.1 .NET CWD sync, Clean-CWD static-prefix KV-cache preservation,
  pruned sub-second secret-safe warm git snapshots, directory-grouped repo maps, 4-scope &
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
  [ValidateRange(-1, 1000)]
  [int]$Round = 1,
  [ValidateSet("auto", "init", "uncommitted", "ahead", "base", "commit")]
  [string]$Scope = "auto",
  [string]$Base = "",
  [string]$Commit = "",
  [switch]$FullCumulative,
  [string[]]$Targets = @(),
  [ValidateSet("none", "architect", "plan", "design-critique", "review", "fix-plan", "signoff", "optimize", "agy-review", "worker")]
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
  [switch]$NoLedger,
  [string]$CommandLine = "",
  [string]$FindingId = "",
  [ValidateSet("P0", "P1", "P2", "INFO")]
  [string]$Severity = "P1",
  [string]$Location = "",
  [string]$Trace = "",
  [string]$Status = "",
  [string]$WaveTask = "",
  [string[]]$OwnedFiles = @(),
  [switch]$Force,
  [string]$SkillsRepo = "D:\ai-review-skills",
  [string]$WebRepo = "D:\W3bPro5",
  [string]$Remove = "",
  [ValidateRange(5, 7200)]
  [int]$TimeoutSec = 900
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$u8 = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = $u8
[Console]::InputEncoding = $u8
[Console]::OutputEncoding = $u8

$pathLib = Join-Path $PSScriptRoot "ai-flow-lib.ps1"
if (-not (Test-Path -LiteralPath $pathLib -PathType Leaf)) {
  throw "Missing shared path library: '$pathLib'"
}
. $pathLib

if (-not ("AiFlow.SecretStreamHasher" -as [type])) {
  Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Security.Cryptography;
using System.Text;
namespace AiFlow {
  public sealed class BoundedPipeStream : Stream {
    readonly Stream _inner;
    readonly Stopwatch _sw;
    readonly long _limitMs;
    public BoundedPipeStream(Stream inner, Stopwatch sw, long limitMs) {
      _inner = inner; _sw = sw; _limitMs = limitMs;
    }
    public int GetRemainingMs() {
      long rem = _limitMs - _sw.ElapsedMilliseconds;
      if (rem <= 0) throw new TimeoutException("git cat-file blob stream timed out.");
      return (int)Math.Min((long)int.MaxValue, rem);
    }
    public override int Read(byte[] buffer, int offset, int count) {
      var task = _inner.ReadAsync(buffer, offset, count);
      if (!task.Wait(GetRemainingMs())) {
        throw new TimeoutException("git cat-file blob read timed out.");
      }
      return task.GetAwaiter().GetResult();
    }
    public override int ReadByte() {
      byte[] one = new byte[1];
      int n = Read(one, 0, 1);
      return n <= 0 ? -1 : (int)one[0];
    }
    public override bool CanRead { get { return true; } }
    public override bool CanSeek { get { return false; } }
    public override bool CanWrite { get { return false; } }
    public override long Length { get { throw new NotSupportedException(); } }
    public override long Position { get { throw new NotSupportedException(); } set { throw new NotSupportedException(); } }
    public override void Flush() { }
    public override long Seek(long offset, SeekOrigin origin) { throw new NotSupportedException(); }
    public override void SetLength(long value) { throw new NotSupportedException(); }
    public override void Write(byte[] buffer, int offset, int count) { throw new NotSupportedException(); }
  }

  public static class SecretStreamHasher {
    static string ToLowerHex(byte[] hash) {
      var sb = new StringBuilder(hash.Length * 2);
      for (int i = 0; i < hash.Length; i++) sb.Append(hash[i].ToString("x2"));
      return sb.ToString();
    }
    public static int CountRemainingReaderLines(TextReader sr, bool sawCr, bool partialLineOpen) {
      char[] buf = new char[16384];
      int extra = 0;
      bool hasOpen = partialLineOpen;
      int nr;
      while ((nr = sr.Read(buf, 0, buf.Length)) > 0) {
        for (int i = 0; i < nr; i++) {
          char ch = buf[i];
          if (sawCr) {
            sawCr = false;
            if (ch == '\n') continue;
          }
          if (ch == '\r' || ch == '\n') {
            if (ch == '\r') sawCr = true;
            extra++;
            hasOpen = false;
          } else {
            hasOpen = true;
          }
        }
      }
      if (hasOpen) extra++;
      return extra;
    }
    public static void CountAndHashRaw(Stream s, long exactLen, out string rawHex, out long lfs, out long crlfs) {
      lfs = 0; crlfs = 0;
      byte[] buf = new byte[65536];
      bool prevCr = false;
      long rem = exactLen;
      using (SHA1 sha = SHA1.Create()) {
        byte[] hdr = Encoding.ASCII.GetBytes("blob " + exactLen.ToString() + "\0");
        sha.TransformBlock(hdr, 0, hdr.Length, null, 0);
        while (rem > 0) {
          int ask = (int)Math.Min((long)buf.Length, rem);
          int nr = s.Read(buf, 0, ask);
          if (nr <= 0) throw new EndOfStreamException("Truncated secret stream during pass 1.");
          sha.TransformBlock(buf, 0, nr, null, 0);
          for (int i = 0; i < nr; i++) {
            byte b = buf[i];
            if (b == 10) {
              lfs++;
              if (prevCr) crlfs++;
            }
            prevCr = (b == 13);
          }
          rem -= nr;
        }
        sha.TransformFinalBlock(buf, 0, 0);
        rawHex = ToLowerHex(sha.Hash);
      }
    }
    public static void HashNormalizedPass2(Stream s, long exactLen, long lfLen, long crlfLen, bool wantLf, bool wantCrlf, out string lfHex, out string crlfHex) {
      lfHex = ""; crlfHex = "";
      if (!wantLf && !wantCrlf) return;
      byte[] buf = new byte[65536];
      byte[] lfOut = new byte[65536];
      byte[] crOut = new byte[131072];
      SHA1 shaLf = wantLf ? SHA1.Create() : null;
      SHA1 shaCr = wantCrlf ? SHA1.Create() : null;
      try {
        if (shaLf != null) {
          byte[] h1 = Encoding.ASCII.GetBytes("blob " + lfLen.ToString() + "\0");
          shaLf.TransformBlock(h1, 0, h1.Length, null, 0);
        }
        if (shaCr != null) {
          byte[] h2 = Encoding.ASCII.GetBytes("blob " + crlfLen.ToString() + "\0");
          shaCr.TransformBlock(h2, 0, h2.Length, null, 0);
        }
        bool hold = false;
        long emLf = 0, emCr = 0, rem = exactLen;
        while (rem > 0) {
          int ask = (int)Math.Min((long)buf.Length, rem);
          int nr = s.Read(buf, 0, ask);
          if (nr <= 0) throw new EndOfStreamException("Truncated secret stream during pass 2.");
          int li = 0, ci = 0;
          for (int i = 0; i < nr; i++) {
            byte b = buf[i];
            if (hold) {
              if (b != 10) { lfOut[li++] = 13; crOut[ci++] = 13; }
              hold = false;
            }
            if (b == 13) {
              hold = true;
            } else {
              lfOut[li++] = b;
              if (b == 10) { crOut[ci++] = 13; crOut[ci++] = 10; }
              else { crOut[ci++] = b; }
            }
            if (li >= 65500 || ci >= 131000) {
              if (li > 0) { if (shaLf != null) shaLf.TransformBlock(lfOut, 0, li, null, 0); emLf += li; li = 0; }
              if (ci > 0) { if (shaCr != null) shaCr.TransformBlock(crOut, 0, ci, null, 0); emCr += ci; ci = 0; }
            }
          }
          if (li > 0) { if (shaLf != null) shaLf.TransformBlock(lfOut, 0, li, null, 0); emLf += li; }
          if (ci > 0) { if (shaCr != null) shaCr.TransformBlock(crOut, 0, ci, null, 0); emCr += ci; }
          rem -= nr;
        }
        if (hold) {
          lfOut[0] = 13; crOut[0] = 13;
          if (shaLf != null) shaLf.TransformBlock(lfOut, 0, 1, null, 0);
          if (shaCr != null) shaCr.TransformBlock(crOut, 0, 1, null, 0);
          emLf++; emCr++;
        }
        if (shaLf != null) {
          if (emLf != lfLen) throw new InvalidDataException("LF normalized length mismatch.");
          shaLf.TransformFinalBlock(buf, 0, 0);
          lfHex = ToLowerHex(shaLf.Hash);
        }
        if (shaCr != null) {
          if (emCr != crlfLen) throw new InvalidDataException("CRLF expanded length mismatch.");
          shaCr.TransformFinalBlock(buf, 0, 0);
          crlfHex = ToLowerHex(shaCr.Hash);
        }
      } finally {
        if (shaLf != null) shaLf.Dispose();
        if (shaCr != null) shaCr.Dispose();
      }
    }
    public static void AddSeekableStreamVariants(Stream s, string emptySha, HashSet<string> shas, HashSet<long> lens) {
      long sz = s.Length;
      if (sz <= 0) return;
      s.Position = 0;
      string rawHex; long lfs, crlfs;
      CountAndHashRaw(s, sz, out rawHex, out lfs, out crlfs);
      if (!string.Equals(rawHex, emptySha, StringComparison.OrdinalIgnoreCase)) shas.Add(rawHex);
      long lfLen = sz - crlfs;
      long crlfLen = lfLen + lfs;
      if (lens != null) {
        lens.Add(sz);
        if (lfLen > 0) lens.Add(lfLen);
        if (lfs > 0 && crlfLen > 0) lens.Add(crlfLen);
      }
      bool wantLf = (crlfs > 0 && lfLen > 0);
      bool wantCrlf = (lfs > 0 && crlfLen != sz && crlfLen > 0);
      if (wantLf || wantCrlf) {
        s.Position = 0;
        string lfHex, crlfHex;
        HashNormalizedPass2(s, sz, lfLen, crlfLen, wantLf, wantCrlf, out lfHex, out crlfHex);
        if (wantLf && !string.Equals(lfHex, emptySha, StringComparison.OrdinalIgnoreCase)) shas.Add(lfHex);
        if (wantCrlf && !string.Equals(crlfHex, emptySha, StringComparison.OrdinalIgnoreCase)) shas.Add(crlfHex);
      }
    }
  }
}
"@
}

$callerDir = (Get-Location).ProviderPath
$origDotNetCwd = [System.Environment]::CurrentDirectory
if ([string]::IsNullOrWhiteSpace($ProjectDir) -or $ProjectDir -match '^[A-Za-z]:(?![\\/])' -or $ProjectDir -match '^\\\\\?\\') {
  throw "Invalid -ProjectDir (drive-relative or device paths are forbidden): '$ProjectDir'"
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
} else {
  $allowMissingProj = ($Action -eq "pack" -and -not [string]::IsNullOrWhiteSpace($OutFile) -and [System.IO.Path]::IsPathRooted($OutFile))
  if (-not $allowMissingProj) {
    if ($Action -ne "init" -or $ZeroTouchTemp.IsPresent) {
      throw "ProjectDir does not exist: '$rawProj'"
    }
    [void][System.IO.Directory]::CreateDirectory($rawProj)
  }
}
$ProjectDir = Resolve-CanonicalFsPath $rawProj
$env:NoDefaultCurrentDirectoryInExePath = "1"
$sysCmdExe = Join-Path $env:SystemRoot "System32\cmd.exe"
$sysTaskkillExe = Join-Path $env:SystemRoot "System32\taskkill.exe"
if (Test-Path -LiteralPath $ProjectDir -PathType Container) {
  Set-Location -LiteralPath $ProjectDir
  [System.Environment]::CurrentDirectory = $ProjectDir
}

$EMPTY_TREE_SHA = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"
$EMPTY_BLOB_SHA = "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391"

function Resolve-FullPath([string]$PathText) {
  if ([string]::IsNullOrWhiteSpace($PathText)) { return "" }
  if ($PathText.Length -gt 1024 -or $PathText -match '^[A-Za-z]:(?![\\/])' -or $PathText.IndexOfAny([System.IO.Path]::GetInvalidPathChars()) -ge 0 -or $PathText -match '[\r\n*?"<>|]') {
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
  $lexFull = Resolve-FullPath $PathText
  if ([string]::IsNullOrWhiteSpace($lexFull)) { throw "Invalid output path: '$PathText'" }
  $projNorm = $ProjectDir.TrimEnd('\', '/')
  $lexInside = ($lexFull.Equals($projNorm, [System.StringComparison]::OrdinalIgnoreCase) -or $lexFull.StartsWith("$projNorm\", [System.StringComparison]::OrdinalIgnoreCase))
  if ($lexInside) {
    Assert-NoReparseUnderRoot -RootDir $projNorm -TargetFull $lexFull
  }
  $canon = Resolve-CanonicalFsPath $lexFull
  $canonInside = ($canon.Equals($projNorm, [System.StringComparison]::OrdinalIgnoreCase) -or $canon.StartsWith("$projNorm\", [System.StringComparison]::OrdinalIgnoreCase))
  if ($canonInside) {
    if (-not $lexInside) {
      throw "Refusing external reparse alias redirecting into ProjectDir: '$PathText' -> '$canon'"
    }
    Assert-NoReparseUnderRoot -RootDir $projNorm -TargetFull $canon
  }
  $dir = [System.IO.Path]::GetDirectoryName($canon)
  if ($dir -and -not (Test-Path -LiteralPath $dir)) {
    [void][System.IO.Directory]::CreateDirectory($dir)
  }
  [System.IO.File]::WriteAllText($canon, $Content, $u8)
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
  $r = [regex]::Replace($r, '(?im)^((?:[^\r\n:]+:\d+:[ \t]*)?[+-]?[ \t]*(?:export[ \t]+)?[A-Z0-9_]*(?:PASSWORD|PASSWD|PWD|SECRET|API_KEY|APIKEY|ACCESS_TOKEN|AUTH_TOKEN|PRIVATE_KEY|CLIENT_SECRET)[A-Z0-9_]*[ \t]*=[ \t]*)(?!(?:your_|example|demo|<|\[REDACTED|[ \t]*\r?$))[^\r\n#]+', '$1[REDACTED]')
  $r = [regex]::Replace($r, '(?i)((?:;|")[ \t]*(?:Password|Pwd|ApiKey|Api_Key|Secret|AccessToken)[ \t]*=[ \t]*)[^;"\r\n]+', '$1[REDACTED]')
  $r = [regex]::Replace($r, '(?i)("(?:password|appPassword|apiKey|api_key|client_secret|access_token|private_key)"[ \t]*:[ \t]*)"[^"]{4,}"', '$1"[REDACTED]"')
  $r = [regex]::Replace($r, 'gh[pousr]_[A-Za-z0-9_]{20,}', '[REDACTED_GH_TOKEN]')
  $r = [regex]::Replace($r, 'sk-[A-Za-z0-9_-]{20,}', '[REDACTED_SK_TOKEN]')
  $r = [regex]::Replace($r, 'AIza[0-9A-Za-z_-]{30,}', '[REDACTED_GCP_KEY]')
  $r = [regex]::Replace($r, '-----BEGIN [A-Z ]*PRIVATE KEY-----[^\r\n]*?-----END [A-Z ]*PRIVATE KEY-----', '[REDACTED_PRIVATE_KEY]')
  $r = [regex]::Replace($r, '(?m)^[+\- ]?[ \t]*-----BEGIN [A-Z ]*PRIVATE KEY-----[ \t]*\r?$(?:(?!^(?:diff --git |@@ |\+\+\+ |--- ))[\s\S])*?^[+\- ]?[ \t]*-----END [A-Z ]*PRIVATE KEY-----[ \t]*\r?$', {
    param($m)
    $lines = @($m.Value -split "\r?\n")
    $keepDiffPrefix = ($lines.Count -gt 0 -and $lines[0] -match '^[+\- ]')
    ($lines | ForEach-Object {
      $ln = $_
      if ($keepDiffPrefix -and $ln -match '^([+\- ])') {
        "$($Matches[1])[REDACTED_PRIVATE_KEY]"
      } else {
        "[REDACTED_PRIVATE_KEY]"
      }
    }) -join "`n"
  })
  return $r
}

function Assert-ArtifactOutPath([string]$FullOutPath, [bool]$IsTempMode = $false) {
  if ([string]::IsNullOrWhiteSpace($FullOutPath)) { throw "Invalid empty output path." }
  $lexFull = [System.IO.Path]::GetFullPath($FullOutPath)
  $canonOut = Resolve-CanonicalFsPath $lexFull
  $projNorm = $ProjectDir.TrimEnd('\', '/')
  $wfNorm   = (Join-Path $projNorm ".ai-workflow")
  if ($IsTempMode) {
    if ($canonOut.Equals($projNorm, [System.StringComparison]::OrdinalIgnoreCase) -or $canonOut.StartsWith("$projNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
      throw "Refusing to write OutFile inside ProjectDir under ZeroTouchTemp mode: '$FullOutPath' -> '$canonOut'"
    }
    $probe = $lexFull
    while (-not [string]::IsNullOrWhiteSpace($probe)) {
      if (Test-Path -LiteralPath $probe) {
        $itm = Get-Item -LiteralPath $probe -Force
        if (($itm.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
          throw "Reparse point forbidden in ZeroTouchTemp OutFile path: '$FullOutPath' (at '$probe')."
        }
      }
      $par = [System.IO.Path]::GetDirectoryName($probe)
      if ([string]::IsNullOrWhiteSpace($par) -or $par -eq $probe) { break }
      $probe = $par
    }
    return $canonOut
  }
  $lexInside = ($lexFull.Equals($projNorm, [System.StringComparison]::OrdinalIgnoreCase) -or $lexFull.StartsWith("$projNorm\", [System.StringComparison]::OrdinalIgnoreCase))
  $canonInside = ($canonOut.Equals($projNorm, [System.StringComparison]::OrdinalIgnoreCase) -or $canonOut.StartsWith("$projNorm\", [System.StringComparison]::OrdinalIgnoreCase))
  if ($lexInside) {
    Assert-NoReparseUnderRoot -RootDir $projNorm -TargetFull $lexFull
  }
  if ($canonInside) {
    if (-not $lexInside) {
      throw "Refusing external reparse alias redirecting into ProjectDir via -OutFile: '$FullOutPath' -> '$canonOut'"
    }
    if (-not $canonOut.StartsWith("$wfNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
      throw "Refusing to overwrite non-artifact path inside ProjectDir via -OutFile: '$canonOut' (must reside under .ai-workflow\ or outside ProjectDir)."
    }
    Assert-NoReparseUnderRoot -RootDir $projNorm -TargetFull $canonOut
  }
  return $canonOut
}

function Enter-WaveLock {
  $waveLockPath = Resolve-FullPath ".ai-workflow\snapshots\wave.lock"
  for ($lTry = 0; $lTry -lt 40; $lTry++) {
    try {
      return [System.IO.FileStream]::new($waveLockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
    } catch [System.IO.IOException] {
      if ($lTry -eq 39) { throw "Timed out acquiring wave lock '$waveLockPath'." }
      Start-Sleep -Milliseconds 100
    }
  }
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
        if ($SecretScan) {
          if (-not (Test-IsSecretFileName $fi.Name)) { continue }
        } elseif ($SourceOnly) {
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
  $hierRule = "Hierarchy Law (Claude > Codex > Gemini): Higher-ranked models never edit source files directly -- they strictly architect, audit, rule, and verify; the lowest-ranked active model executes edits (Gemini Carbon retains full evidence-based re-analysis/rebuttal authority)."
  $schemaTail = if ($UseJsonSchema) {
    $sBody = if ($SchemaJson) { " Schema: $SchemaJson" } else { "" }
    "Output ONLY valid JSON matching the required schema (ok=true with empty items ONLY when zero valid issues remain; otherwise ok=false with items).$sBody"
  } else {
    ""
  }
  switch ($Name) {
    "architect" {
      return (
        "You are the Chief Architect ($hierRule). Do NOT edit files. $ctxRule Produce an ultra-detailed, zero-ambiguity Markdown design specification so the Worker cannot drift or improvise. Mandatory sections:`n" +
        '1. `## Global Invariants & Shared Contracts`: exact functional & non-functional requirements, explicit Non-Goals / DO-NOTs, exact file/module map, exact interfaces/signatures/ports/bit-widths/clock-reset/latency/FSM/schemas, and explicit edge-case & error-handling rules (leave zero room for guessing).' + "`n" +
        '2. Ordered, independently testable milestones (`## Milestone M1`, `## Milestone M2`, `## Milestone M3 (depends_on: [M1, M2])`, ...) with strictly disjoint `owned_files` where parallelizable, plus exact worker instructions per milestone.' + "`n" +
        '3. `## Acceptance Checklist`: objective acceptance criteria and exact runnable local build/simulation/test/lint verification commands formatted as `- verify: <exact_command>`.'
      )
    }
    "plan" {
      return (
        "You are the Chief Analyst & Planner ($hierRule). Do NOT edit files. $ctxRule Produce a zero-ambiguity Markdown execution plan covering:`n" +
        '1. `## Global Invariants & Shared Contracts`: problem analysis, exact requirements, exact files to create/modify, interfaces/contracts, explicit edge-case rules, and explicit DO-NOTs.' + "`n" +
        '2. Step-by-step implementation order.' + "`n" +
        '3. `## Acceptance Checklist`: exact local verification commands (build, simulation, unit tests, typecheck, lint).'
      )
    }
    "design-critique" {
      $outRule = if ($UseJsonSchema) { $schemaTail } else { 'Emit ONLY DESIGN_APPROVED if solid and unambiguous, else 1-line JSONL per issue (zero prose filler): {"id":"F-01","s":"P0|P1|P2","f":"section/module","w":"concrete flaw","x":"exact adjustment"}.' }
      return "Read-only design critique against the user request and workspace map (NEVER edit files; $hierRule). $ctxRule Check for architectural flaws, missing edge cases, ambiguous interfaces/ports/timing/schemas that could cause worker drift, or untestable milestones. $outRule"
    }
    "review" {
      $outRule = if ($UseJsonSchema) { $schemaTail } else { 'Emit ONLY APPROVED_NO_ISSUES, or 1-line JSONL per finding (zero prose preamble): {"id":"F-01","s":"P0|P1|P2","f":"path:line","w":"exact failure trace","x":"cleanest root-cause fix"}.' }
      return "Perform a thorough, strict read-only code review of the target diff (NEVER edit files; $hierRule). $ctxRule Check bugs, logic/FSM/bounds/null/overflow flaws, concurrency/lock-order/re-entrancy/timing hazards, security/secret hygiene, spec deviations, missing tests, AND valid P2 dead-code/clarity/warning nits. Respect verified FIXED/REJECTED entries in the Issues Ledger (do NOT re-raise rejected items backed by valid line/test proof and do NOT flip-flop A->B->A). $outRule"
    }
    "fix-plan" {
      return "You are the Chief Architect making the binding ruling on review findings and any Gemini Carbon / worker evidence-backed rebuttals ($hierRule). Do NOT edit files. $ctxRule Evaluate each item objectively against the locked specification and cited code: drop demonstrably false positives with a 1-line proof, and emit ONLY MILESTONE_APPROVED if zero valid edits remain, or an unambiguous step-by-step FIX_PLAN specifying exact files, lines, and root-cause edits for the designated Worker."
    }
    "signoff" {
      $outRule = if ($UseJsonSchema) { $schemaTail } else { 'Emit ONLY PROJECT_COMPLETE if 100% complete and clean, else 1-line JSONL per remaining gap: {"id":"F-01","s":"P0|P1|P2","f":"path:line","w":"missing requirement or bug","x":"exact fix"}.' }
      return "You are the Chief Architect performing final project sign-off (NEVER edit files; $hierRule). $ctxRule Verify every verbatim user requirement, global invariant, milestone contract, ledger resolution, and final verification output. $outRule"
    }
    "optimize" {
      $outRule = if ($UseJsonSchema) { $schemaTail } else { 'Emit ONLY PERFECT_CONVERGED if genuinely optimal across all 6 dimensions, else 1-line JSONL per finding: {"id":"F-01","s":"P0|P1|P2","f":"path:line","w":"exact defect or bottleneck","x":"exact root-cause optimization/fix"}.' }
      return "Perform an adversarial read-only audit across all 6 Perfection Dimensions (NEVER edit files; $hierRule): [P0] Correctness/FSM/Bounds/Concurrency/Timing, [P1] Algorithmic/Memory/Handle/Hardware Efficiency, [P1] Architecture & Zero Dead/Duplicate Code, [P1] Security & Secret Hygiene, [P1] Deterministic Tests & Reproducible Benchmarks vs BASELINE.md, [P2] Zero Warnings & Accurate Docs. $ctxRule Respect verified FIXED/REJECTED ledger items and forbid cosmetic A->B->A churn. $outRule"
    }
    "agy-review" {
      return "Read-only code review of DIFF_SLICE.md (NEVER edit files; $hierRule). $ctxRule Respect FIXED/REJECTED ledger items, avoid subjective style churn, and report only real [P0] critical/security/bug, [P1] logic/edge-case/perf, or concrete [P2] defects."
    }
    "worker" {
      return "You are the designated Execution Worker ($hierRule). Implement ONLY the locked specification / FIX_PLAN within authorized files without architectural improvisation, run the exact verification commands, and report modified files + verification results."
    }
    default { return "" }
  }
}

function Test-PemHeaderFlags([string]$Line) {
  if ([string]::IsNullOrEmpty($Line) -or $Line.IndexOf("PRIVATE KEY-----", [System.StringComparison]::Ordinal) -lt 0) {
    return [pscustomobject]@{ Starts = $false; Ends = $false }
  }
  $single = ($Line -match '-----BEGIN [A-Z ]*PRIVATE KEY-----.*-----END [A-Z ]*PRIVATE KEY-----')
  if ($single) { return [pscustomobject]@{ Starts = $true; Ends = $true } }
  return [pscustomobject]@{
    Starts = ($Line -match '^\s*[+\- ]?\s*-----BEGIN [A-Z ]*PRIVATE KEY-----\s*$')
    Ends   = ($Line -match '^\s*[+\- ]?\s*-----END [A-Z ]*PRIVATE KEY-----\s*$')
  }
}

function Resolve-SafeBinary([string[]]$ExplicitPaths, [string[]]$CommandNames, [string]$ExtraForbidDir = "") {
  foreach ($ep in $ExplicitPaths) {
    if ($ep -and (Test-Path -LiteralPath $ep -PathType Leaf) -and (Test-IsOutsideDir $ep $ProjectDir) -and (Test-IsOutsideDir $ep $ExtraForbidDir)) { return $ep }
  }
  foreach ($cn in $CommandNames) {
    foreach ($cmd in @(Get-Command $cn -All -ErrorAction SilentlyContinue)) {
      if ($cmd -and $cmd.Source -and $cmd.Source -notlike "*.ps1" -and (Test-Path -LiteralPath $cmd.Source -PathType Leaf) -and (Test-IsOutsideDir $cmd.Source $ProjectDir) -and (Test-IsOutsideDir $cmd.Source $ExtraForbidDir)) {
        return $cmd.Source
      }
    }
  }
  return ""
}

function Resolve-GitExe {
  return (Resolve-SafeBinary -ExplicitPaths @("$env:ProgramFiles\Git\cmd\git.exe", "$env:ProgramFiles\Git\bin\git.exe") -CommandNames @("git.exe", "git"))
}
$script:resolvedGitExe = Resolve-GitExe

function Resolve-CodexExe {
  $native = Join-Path $env:APPDATA "npm\node_modules\@openai\codex\node_modules\@openai\codex-win32-x64\vendor\x86_64-pc-windows-msvc\bin\codex.exe"
  return (Resolve-SafeBinary -ExplicitPaths @($native) -CommandNames @("codex.exe", "codex.cmd", "codex"))
}

function Resolve-ClaudeExe {
  $local = Join-Path $env:USERPROFILE ".local\bin\claude.exe"
  return (Resolve-SafeBinary -ExplicitPaths @($local) -CommandNames @("claude.exe", "claude.cmd", "claude"))
}

function Resolve-AgyExe {
  $local = Join-Path $env:LOCALAPPDATA "agy\bin\agy.exe"
  return (Resolve-SafeBinary -ExplicitPaths @($local) -CommandNames @("agy.exe", "agy.cmd", "agy"))
}

function Get-CleanCwd {
  $candidates = @()
  if ($env:PUBLIC) { $candidates += (Join-Path $env:PUBLIC "ai-flow-clean-cwd\empty") }
  $sysDrive = if ($env:SystemDrive) { "$($env:SystemDrive)\" } else { "C:\" }
  $candidates += (Join-Path $sysDrive "ai-flow-clean-cwd\empty")

  foreach ($cand in $candidates) {
    try {
      if (-not (Test-Path -LiteralPath $cand -PathType Container)) {
        [void][System.IO.Directory]::CreateDirectory($cand)
      }
      $dInfo = [System.IO.DirectoryInfo]::new($cand)
      if (($dInfo.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
      $full = $dInfo.FullName
      $ancClean = $true
      $cur = $dInfo
      while ($null -ne $cur) {
        if (($cur.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { $ancClean = $false; break }
        foreach ($marker in @(".git", "CLAUDE.md", "AGENTS.md", ".claude")) {
          if (Test-Path -LiteralPath (Join-Path $cur.FullName $marker)) {
            $ancClean = $false
            break
          }
        }
        if (-not $ancClean) { break }
        $cur = $cur.Parent
      }
      if ($ancClean) { return $full }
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
  if ([string]::IsNullOrWhiteSpace($script:resolvedGitExe) -or -not (Test-Path -LiteralPath $script:resolvedGitExe -PathType Leaf)) {
    throw "Required external tool 'git.exe' was not found outside ProjectDir."
  }
  $psi = [System.Diagnostics.ProcessStartInfo]::new()
  $psi.FileName = $script:resolvedGitExe
  $psi.WorkingDirectory = $WorkDir
  $psi.UseShellExecute = $false
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.StandardOutputEncoding = $u8
  $psi.StandardErrorEncoding = $u8
  $psi.Arguments = ($GitArgs | ForEach-Object { Quote-GitArg $_ }) -join " "

  foreach ($gitVar in @("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CEILING_DIRECTORIES")) {
    if ($psi.EnvironmentVariables.ContainsKey($gitVar) -and -not $ExtraEnv.ContainsKey($gitVar)) {
      $psi.EnvironmentVariables.Remove($gitVar)
    }
  }
  foreach ($k in $ExtraEnv.Keys) {
    $psi.EnvironmentVariables[$k] = [string]$ExtraEnv[$k]
  }

  $proc = $null
  try {
    $proc = [System.Diagnostics.Process]::Start($psi)
    $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
    $stderrTask = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit(120000)) {
      Stop-ProcessSafe $proc
      throw "git $($GitArgs[0]) timed out after 120s."
    }
    $proc.WaitForExit()
    if (-not [System.Threading.Tasks.Task]::WaitAll(@($stdoutTask, $stderrTask), 5000)) {
      Stop-ProcessSafe $proc
      throw "git $($GitArgs[0]) stream drain timed out (descendant process held stdout/stderr open)."
    }
    $outText = $stdoutTask.GetAwaiter().GetResult()
    $errText = $stderrTask.GetAwaiter().GetResult()
    $exitCode = $proc.ExitCode
  } finally {
    Stop-ProcessSafe $proc
  }

  if (-not $AllowNonZero -and $exitCode -ne 0) {
    throw "git $($GitArgs[0]) failed (exit=$exitCode): $(Redact-Secrets $errText.Trim())"
  }
  return [pscustomobject]@{
    ExitCode = $exitCode
    Stdout   = $outText
    Stderr   = $errText
  }
}

function Get-GitContext {
  $probe = Invoke-GitDirect -GitArgs @("rev-parse", "--is-inside-work-tree", "--git-path", "info/exclude", "--git-path", "index", "--show-toplevel", "--show-prefix", "--git-common-dir") -AllowNonZero
  if ($probe.ExitCode -eq 0) {
    $pLines = @($probe.Stdout -split "`r?`n")
    if ($pLines.Count -ge 6 -and $pLines[0].Trim() -eq "true") {
      $topDir = if ($pLines[3].Trim()) { [System.IO.Path]::GetFullPath(($pLines[3].Trim() -replace '/', '\')) } else { $ProjectDir }
      $subPfx = if ($pLines[4].Trim()) { ($pLines[4].Trim() -replace '\\', '/').Trim('/') + "/" } else { "" }
      $comDir = Resolve-FullPath ($pLines[5].Trim() -replace '/', '\')
      return [pscustomobject]@{
        IsRealGit   = $true
        ExcludePath = Resolve-FullPath $pLines[1].Trim()
        IndexPath   = Resolve-FullPath $pLines[2].Trim()
        TopLevel    = $topDir
        SubPrefix   = $subPfx
        CommonDir   = $(if ($comDir) { $comDir } else { $ProjectDir })
        ExtraEnv    = @{}
      }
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
    TopLevel    = $ProjectDir
    SubPrefix   = ""
    CommonDir   = $ProjectDir
    ExtraEnv    = @{
      GIT_DIR       = $shadowDir
      GIT_WORK_TREE = $ProjectDir
    }
  }
}

function Ensure-WorkflowInit {
  $projNorm = $ProjectDir.TrimEnd('\', '/')
  if (Test-Path -LiteralPath $projNorm) {
    $rootItem = Get-Item -LiteralPath $projNorm -Force
    if (($rootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
      throw "Reparse point (symlink/junction) forbidden on ProjectDir root: '$projNorm'"
    }
  }
  $wf = Resolve-FullPath ".ai-workflow"
  foreach ($sub in @("", "logs", "snapshots")) {
    $d = if ($sub) { Join-Path $wf $sub } else { $wf }
    Assert-NoReparseUnderRoot -RootDir $projNorm -TargetFull $d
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
    $exFull = [System.IO.Path]::GetFullPath($gctx.ExcludePath)
    if ($exFull.StartsWith("$projNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
      Assert-NoReparseUnderRoot -RootDir $projNorm -TargetFull $exFull
    }
    $exDir = [System.IO.Path]::GetDirectoryName($exFull)
    if ($exDir -and -not (Test-Path -LiteralPath $exDir)) {
      [void][System.IO.Directory]::CreateDirectory($exDir)
    }
    $existing = if (Test-Path -LiteralPath $exFull -PathType Leaf) { [System.IO.File]::ReadAllText($exFull, $u8) } else { "" }
    if ($existing -notmatch "(?m)^\.ai-workflow/?\r?$") {
      $nl = if ($existing.Length -gt 0 -and -not $existing.EndsWith("`n")) { "`n" } else { "" }
      [System.IO.File]::WriteAllText($exFull, "$existing$nl.ai-workflow/`n", $u8)
    }
  }
  return $gctx
}

function New-SecretBlobTracker {
  return [pscustomobject]@{
    Shas           = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    AllowedLengths = [System.Collections.Generic.HashSet[long]]::new()
  }
}

function Add-FileBlobVariantsToSet([string]$FullFilePath, [System.Collections.Generic.HashSet[string]]$DestSet, [System.Collections.Generic.HashSet[long]]$LenSet = $null) {
  if (-not $FullFilePath -or -not (Test-Path -LiteralPath $FullFilePath -PathType Leaf)) { return }
  $fi = [System.IO.FileInfo]::new($FullFilePath)
  if ($fi.Length -le 0) { return }
  $fs = [System.IO.FileStream]::new($FullFilePath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
  try {
    [AiFlow.SecretStreamHasher]::AddSeekableStreamVariants($fs, $EMPTY_BLOB_SHA, $DestSet, $LenSet)
  } finally {
    $fs.Dispose()
  }
}

function Invoke-GitCatFileSingleLarge([string]$BlobSha, [long]$ExpectedLen, [hashtable]$ExtraEnv, $DestTracker) {
  if ($ExpectedLen -le 0) { return }
  if ([string]::IsNullOrWhiteSpace($script:resolvedGitExe) -or -not (Test-Path -LiteralPath $script:resolvedGitExe -PathType Leaf)) {
    throw "Required external tool 'git.exe' was not found outside ProjectDir."
  }
  $deadlineSw = [System.Diagnostics.Stopwatch]::StartNew()
  $limitMs = 120000L
  function Start-CatSingle([string]$TargetOid) {
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $script:resolvedGitExe
    $psi.WorkingDirectory = $ProjectDir
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.Arguments = "cat-file blob $TargetOid"
    foreach ($gitVar in @("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CEILING_DIRECTORIES")) {
      if ($psi.EnvironmentVariables.ContainsKey($gitVar) -and -not $ExtraEnv.ContainsKey($gitVar)) {
        $psi.EnvironmentVariables.Remove($gitVar)
      }
    }
    foreach ($k in $ExtraEnv.Keys) { $psi.EnvironmentVariables[$k] = [string]$ExtraEnv[$k] }
    return [System.Diagnostics.Process]::Start($psi)
  }
  $rawHex = ""; $lfs = [long]0; $crlfs = [long]0
  $p1 = $null
  try {
    $p1 = Start-CatSingle $BlobSha
    $e1 = $p1.StandardError.ReadToEndAsync()
    $bs1 = [AiFlow.BoundedPipeStream]::new($p1.StandardOutput.BaseStream, $deadlineSw, $limitMs)
    [AiFlow.SecretStreamHasher]::CountAndHashRaw($bs1, $ExpectedLen, [ref]$rawHex, [ref]$lfs, [ref]$crlfs)
    if ($bs1.ReadByte() -ne -1) { throw "Trailing bytes in git cat-file blob $BlobSha." }
    if (-not $e1.Wait($bs1.GetRemainingMs()) -or -not $p1.WaitForExit($bs1.GetRemainingMs())) {
      Stop-ProcessSafe $p1
      throw "git cat-file blob exit wait timed out."
    }
    if ($p1.ExitCode -ne 0) { throw "git cat-file blob $BlobSha failed (exit=$($p1.ExitCode)): $(Redact-Secrets $e1.GetAwaiter().GetResult().Trim())" }
  } catch {
    Stop-ProcessSafe $p1
    throw
  } finally {
    Stop-ProcessSafe $p1
  }
  if ($rawHex -ne $EMPTY_BLOB_SHA) { [void]$DestTracker.Shas.Add($rawHex) }
  $lfLen = $ExpectedLen - $crlfs
  $crlfLen = $lfLen + $lfs
  [void]$DestTracker.AllowedLengths.Add($ExpectedLen)
  if ($lfLen -gt 0) { [void]$DestTracker.AllowedLengths.Add($lfLen) }
  if ($lfs -gt 0 -and $crlfLen -gt 0) { [void]$DestTracker.AllowedLengths.Add($crlfLen) }
  $wantLf = ($crlfs -gt 0 -and $lfLen -gt 0)
  $wantCrlf = ($lfs -gt 0 -and $crlfLen -ne $ExpectedLen -and $crlfLen -gt 0)
  if ($wantLf -or $wantCrlf) {
    $lfHex = ""; $crlfHex = ""
    $p2 = $null
    try {
      $p2 = Start-CatSingle $BlobSha
      $e2 = $p2.StandardError.ReadToEndAsync()
      $bs2 = [AiFlow.BoundedPipeStream]::new($p2.StandardOutput.BaseStream, $deadlineSw, $limitMs)
      [AiFlow.SecretStreamHasher]::HashNormalizedPass2($bs2, $ExpectedLen, $lfLen, $crlfLen, $wantLf, $wantCrlf, [ref]$lfHex, [ref]$crlfHex)
      if ($bs2.ReadByte() -ne -1) { throw "Trailing bytes in git cat-file blob pass 2 for $BlobSha." }
      if (-not $e2.Wait($bs2.GetRemainingMs()) -or -not $p2.WaitForExit($bs2.GetRemainingMs())) {
        Stop-ProcessSafe $p2
        throw "git cat-file blob pass 2 exit wait timed out."
      }
      if ($p2.ExitCode -ne 0) { throw "git cat-file blob pass 2 failed (exit=$($p2.ExitCode)): $(Redact-Secrets $e2.GetAwaiter().GetResult().Trim())" }
    } catch {
      Stop-ProcessSafe $p2
      throw
    } finally {
      Stop-ProcessSafe $p2
    }
    if ($wantLf -and $lfHex -and $lfHex -ne $EMPTY_BLOB_SHA) { [void]$DestTracker.Shas.Add($lfHex) }
    if ($wantCrlf -and $crlfHex -and $crlfHex -ne $EMPTY_BLOB_SHA) { [void]$DestTracker.Shas.Add($crlfHex) }
  }
}

function Add-StagedSecretOidsToTracker([string[]]$CandidateOids, [hashtable]$ExtraEnv, $DestTracker, [string]$WorkDir = $ProjectDir) {
  $uniqueOids = [System.Collections.Generic.List[string]]::new()
  $seenLocal = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  foreach ($oid in $CandidateOids) {
    if ($oid -and $oid -ne $EMPTY_BLOB_SHA -and -not $DestTracker.Shas.Contains($oid) -and $seenLocal.Add($oid)) {
      $uniqueOids.Add($oid.ToLowerInvariant())
    }
  }
  if ($uniqueOids.Count -eq 0) { return }
  if ([string]::IsNullOrWhiteSpace($script:resolvedGitExe) -or -not (Test-Path -LiteralPath $script:resolvedGitExe -PathType Leaf)) {
    throw "Required external tool 'git.exe' was not found outside ProjectDir."
  }
  $tmpChkIn = Join-Path $env:TEMP "ai-flow-catchk-$PID-$([guid]::NewGuid().ToString('N')).oids"
  $chkProc = $null
  $chkLines = @()
  try {
    [System.IO.File]::WriteAllBytes($tmpChkIn, [System.Text.Encoding]::ASCII.GetBytes((($uniqueOids -join "`n") + "`n")))
    $safeGit = Escape-CmdPath $script:resolvedGitExe
    $safeChk = Escape-CmdPath $tmpChkIn
    $cPsi = [System.Diagnostics.ProcessStartInfo]::new()
    $cPsi.FileName = $sysCmdExe
    $cPsi.WorkingDirectory = $WorkDir
    $cPsi.UseShellExecute = $false
    $cPsi.CreateNoWindow = $true
    $cPsi.RedirectStandardOutput = $true
    $cPsi.RedirectStandardError = $true
    $cPsi.Arguments = "/d /s /c `"`"$safeGit`" cat-file --batch-check < `"$safeChk`"`""
    foreach ($gitVar in @("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CEILING_DIRECTORIES")) {
      if ($cPsi.EnvironmentVariables.ContainsKey($gitVar) -and -not $ExtraEnv.ContainsKey($gitVar)) {
        $cPsi.EnvironmentVariables.Remove($gitVar)
      }
    }
    foreach ($k in $ExtraEnv.Keys) { $cPsi.EnvironmentVariables[$k] = [string]$ExtraEnv[$k] }
    $chkProc = [System.Diagnostics.Process]::Start($cPsi)
    $chkOutTask = $chkProc.StandardOutput.ReadToEndAsync()
    $chkErrTask = $chkProc.StandardError.ReadToEndAsync()
    if (-not $chkProc.WaitForExit(120000) -or -not [System.Threading.Tasks.Task]::WaitAll(@($chkOutTask, $chkErrTask), 5000)) {
      Stop-ProcessSafe $chkProc
      throw "git cat-file --batch-check timed out."
    }
    if ($chkProc.ExitCode -ne 0) {
      throw "git cat-file --batch-check failed (exit=$($chkProc.ExitCode)): $(Redact-Secrets $chkErrTask.GetAwaiter().GetResult().Trim())"
    }
    $chkLines = @($chkOutTask.GetAwaiter().GetResult() -split "`r?`n" | Where-Object { $_ })
  } finally {
    Stop-ProcessSafe $chkProc
    Remove-Item -LiteralPath $tmpChkIn -Force -ErrorAction SilentlyContinue
  }
  if ($chkLines.Count -ne $uniqueOids.Count) {
    throw "git cat-file --batch-check returned $($chkLines.Count) lines for $($uniqueOids.Count) staged secret OIDs."
  }
  $smallBatch = [System.Collections.Generic.List[string]]::new()
  $largeBatch = [System.Collections.Generic.List[pscustomobject]]::new()
  foreach ($cl in $chkLines) {
    $bLen = [long]0
    if ($cl -notmatch '^([0-9a-f]{40})\s+blob\s+(\d+)$' -or -not [long]::TryParse($Matches[2], [ref]$bLen)) {
      throw "Invalid or missing staged secret blob in git cat-file --batch-check: '$cl'"
    }
    $uOid = $Matches[1].ToLowerInvariant()
    if ($bLen -gt 0) {
      [void]$DestTracker.Shas.Add($uOid)
      [void]$DestTracker.AllowedLengths.Add($bLen)
      if ($bLen -le 8388608) { $smallBatch.Add($uOid) }
      else { $largeBatch.Add([pscustomobject]@{ Sha = $uOid; Len = $bLen }) }
    }
  }
  if ($smallBatch.Count -gt 0) {
    Invoke-GitCatFileBatch -BlobShas $smallBatch.ToArray() -ExtraEnv $ExtraEnv -DestTracker $DestTracker
  }
  foreach ($lgItem in $largeBatch) {
    Invoke-GitCatFileSingleLarge -BlobSha $lgItem.Sha -ExpectedLen $lgItem.Len -ExtraEnv $ExtraEnv -DestTracker $DestTracker
  }
}

function Invoke-GitCatFileBatch([string[]]$BlobShas, [hashtable]$ExtraEnv, $DestTracker) {
  if (-not $BlobShas -or $BlobShas.Count -eq 0) { return }
  if ([string]::IsNullOrWhiteSpace($script:resolvedGitExe) -or -not (Test-Path -LiteralPath $script:resolvedGitExe -PathType Leaf)) {
    throw "Required external tool 'git.exe' was not found outside ProjectDir."
  }
  $tmpShaIn = Join-Path $env:TEMP "ai-flow-catbatch-$PID-$([guid]::NewGuid().ToString('N')).oids"
  $proc = $null
  $deadlineSw = [System.Diagnostics.Stopwatch]::StartNew()
  $limitMs = 120000L
  try {
    [System.IO.File]::WriteAllBytes($tmpShaIn, [System.Text.Encoding]::ASCII.GetBytes((($BlobShas -join "`n") + "`n")))
    $safeGit = Escape-CmdPath $script:resolvedGitExe
    $safeOids = Escape-CmdPath $tmpShaIn
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $sysCmdExe
    $psi.WorkingDirectory = $ProjectDir
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.Arguments = "/d /s /c `"`"$safeGit`" cat-file --batch < `"$safeOids`"`""
    foreach ($gitVar in @("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CEILING_DIRECTORIES")) {
      if ($psi.EnvironmentVariables.ContainsKey($gitVar) -and -not $ExtraEnv.ContainsKey($gitVar)) {
        $psi.EnvironmentVariables.Remove($gitVar)
      }
    }
    foreach ($k in $ExtraEnv.Keys) { $psi.EnvironmentVariables[$k] = [string]$ExtraEnv[$k] }

    $proc = [System.Diagnostics.Process]::Start($psi)
    $errTask = $proc.StandardError.ReadToEndAsync()
    $outStream = $proc.StandardOutput.BaseStream
    $ioBuf = New-Object byte[] 65536
    $bState = [pscustomobject]@{ Pos = 0; Len = 0 }

    function Get-RemainingBatchMs {
      $rem = $limitMs - $deadlineSw.ElapsedMilliseconds
      if ($rem -le 0) {
        Stop-ProcessSafe $proc
        throw "git cat-file --batch timed out after 120s."
      }
      return [int][Math]::Min([long][int]::MaxValue, $rem)
    }

    function Fill-BatchIoBuf {
      $rTask = $outStream.ReadAsync($ioBuf, 0, $ioBuf.Length)
      if (-not $rTask.Wait((Get-RemainingBatchMs))) {
        Stop-ProcessSafe $proc
        throw "git cat-file --batch read timed out after 120s."
      }
      $bState.Pos = 0
      $bState.Len = $rTask.GetAwaiter().GetResult()
      return $bState.Len
    }

    $hdrBuf = New-Object byte[] 128
    for ($recIdx = 0; $recIdx -lt $BlobShas.Count; $recIdx++) {
      $hdrLen = 0
      $sawLf = $false
      while ($hdrLen -lt $hdrBuf.Length) {
        if ($bState.Pos -ge $bState.Len -and (Fill-BatchIoBuf) -le 0) {
          throw "Truncated git cat-file --batch header stream at record $recIdx."
        }
        $b = $ioBuf[$bState.Pos++]
        if ($b -eq 10) { $sawLf = $true; break }
        $hdrBuf[$hdrLen++] = $b
      }
      if (-not $sawLf) { throw "Malformed git cat-file --batch output (missing or oversized header newline)." }
      $hdrStr = [System.Text.Encoding]::ASCII.GetString($hdrBuf, 0, $hdrLen).TrimEnd("`r")
      if ($hdrStr -notmatch '^([0-9a-f]{40})\s+blob\s+(\d+)$') {
        throw "git cat-file --batch returned invalid or missing blob header: '$hdrStr'"
      }
      $objLen = 0
      if (-not [int]::TryParse($Matches[2], [ref]$objLen) -or $objLen -lt 0 -or $objLen -gt 8388608) {
        throw "git cat-file --batch returned out-of-range blob size: '$hdrStr'"
      }
      $objBytes = New-Object byte[] $objLen
      $copied = 0
      while ($copied -lt $objLen) {
        if ($bState.Pos -ge $bState.Len -and (Fill-BatchIoBuf) -le 0) {
          throw "Truncated git cat-file --batch payload for $($Matches[1]) ($copied of $objLen bytes)."
        }
        $takeN = [Math]::Min(($objLen - $copied), ($bState.Len - $bState.Pos))
        [Array]::Copy($ioBuf, $bState.Pos, $objBytes, $copied, $takeN)
        $bState.Pos += $takeN
        $copied += $takeN
      }
      if ($bState.Pos -ge $bState.Len -and (Fill-BatchIoBuf) -le 0) {
        throw "Missing git cat-file --batch record terminator for $($Matches[1])."
      }
      if ($ioBuf[$bState.Pos++] -ne 10) {
        throw "Misaligned git cat-file --batch record terminator for $($Matches[1])."
      }
      $memObj = [System.IO.MemoryStream]::new($objBytes, $false)
      try {
        [AiFlow.SecretStreamHasher]::AddSeekableStreamVariants($memObj, $EMPTY_BLOB_SHA, $DestTracker.Shas, $DestTracker.AllowedLengths)
      } finally {
        $memObj.Dispose()
      }
    }

    if ($bState.Pos -lt $bState.Len -or (Fill-BatchIoBuf) -gt 0) {
      throw "git cat-file --batch emitted trailing bytes beyond $($BlobShas.Count) records."
    }
    if (-not $errTask.Wait((Get-RemainingBatchMs)) -or -not $proc.WaitForExit((Get-RemainingBatchMs))) {
      Stop-ProcessSafe $proc
      throw "git cat-file --batch exit wait timed out."
    }
    $errText = $errTask.GetAwaiter().GetResult()
    if ($proc.ExitCode -ne 0) {
      throw "git cat-file --batch failed (exit=$($proc.ExitCode)): $(Redact-Secrets $errText.Trim())"
    }
  } finally {
    Stop-ProcessSafe $proc
    Remove-Item -LiteralPath $tmpShaIn -Force -ErrorAction SilentlyContinue
  }
}

function Get-HostSecCacheDir([hashtable]$EnvMap, [string]$PreResolvedCommon = "") {
  $localBaseRaw = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } elseif ($env:USERPROFILE) { Join-Path $env:USERPROFILE "AppData\Local" } else { "" }
  if ([string]::IsNullOrWhiteSpace($localBaseRaw) -or $localBaseRaw -match '^[A-Za-z]:(?![\\/])' -or $localBaseRaw -match '^\\\\\?\\') { return "" }
  $localBaseLex = [System.IO.Path]::GetFullPath($localBaseRaw)
  if (Test-Path -LiteralPath $localBaseLex) {
    $lbItem = Get-Item -LiteralPath $localBaseLex -Force
    if (($lbItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { return "" }
  }
  $localBase = Resolve-CanonicalFsPath $localBaseLex
  if (-not (Test-IsOutsideDir $localBase $ProjectDir) -or -not (Test-IsOutsideDir $ProjectDir $localBase)) { return "" }

  $keyBasis = if ($PreResolvedCommon) {
    $PreResolvedCommon
  } else {
    $commonProbe = Invoke-GitDirect -GitArgs @("rev-parse", "--git-common-dir") -ExtraEnv $EnvMap -AllowNonZero
    $commonRaw = if ($commonProbe.ExitCode -eq 0) { $commonProbe.Stdout.Trim() } else { "" }
    if ($commonRaw) {
      $resolvedCommon = Resolve-FullPath ($commonRaw -replace '/', '\')
      if ($resolvedCommon) { $resolvedCommon } else { $ProjectDir }
    } else {
      $ProjectDir
    }
  }
  $sha256 = [System.Security.Cryptography.SHA256]::Create()
  try {
    $normKey = (Resolve-CanonicalFsPath $keyBasis).TrimEnd('\', '/').ToUpperInvariant()
    $repoHash = ([BitConverter]::ToString($sha256.ComputeHash($u8.GetBytes($normKey))) -replace '-', '').ToLowerInvariant()
  } finally {
    $sha256.Dispose()
  }
  $rawSecDir = [System.IO.Path]::GetFullPath((Join-Path $localBase "ai-flow\sec-cache\$repoHash"))
  Assert-NoReparseUnderRoot -RootDir $localBase -TargetFull $rawSecDir
  $secDir = Resolve-CanonicalFsPath $rawSecDir
  if (-not (Test-IsOutsideDir $secDir $ProjectDir) -or -not (Test-IsOutsideDir $ProjectDir $secDir)) { return "" }
  if (-not (Test-Path -LiteralPath $localBase -PathType Container)) {
    [void][System.IO.Directory]::CreateDirectory($localBase)
  }
  Assert-NoReparseUnderRoot -RootDir $localBase -TargetFull $secDir
  if (-not (Test-Path -LiteralPath $secDir -PathType Container)) {
    [void][System.IO.Directory]::CreateDirectory($secDir)
  }
  return $secDir
}

function Add-HeadTreeSecretsToTracker($Tracker, [string]$TreeRef, [hashtable]$EnvMap, [string]$CommonDirHint = "") {
  if (-not $TreeRef -or $TreeRef -eq $EMPTY_TREE_SHA) { return $false }
  $treeSha = if ($TreeRef -match '^[0-9a-f]{40}$') { $TreeRef.ToLowerInvariant() } else { Resolve-TreeOrEmpty $EnvMap $TreeRef }
  if (-not $treeSha -or $treeSha -eq $EMPTY_TREE_SHA) { return $false }

  $secCacheDir = Get-HostSecCacheDir -EnvMap $EnvMap -PreResolvedCommon $CommonDirHint
  $cacheFull = if ($secCacheDir) { Join-Path $secCacheDir "$treeSha.cache" } else { "" }
  if ($cacheFull -and (Test-Path -LiteralPath $cacheFull -PathType Leaf)) {
    Assert-NoReparseUnderRoot -RootDir $secCacheDir -TargetFull $cacheFull
    $neLines = @([System.IO.File]::ReadAllLines($cacheFull, $u8) | Where-Object { -not [string]::IsNullOrEmpty($_) })
    $smallCnt = 0; $expSCnt = 0; $expLCnt = 0
    if ($neLines.Count -ge 2 -and $neLines[0] -match '^V4\|([01])\|(\d+)$') {
      $cachedHas = ($Matches[1] -eq "1")
      $hdrCntOk = ([int]::TryParse($Matches[2], [ref]$smallCnt) -and $smallCnt -ge 0 -and $smallCnt -le 1000000)
      if ($hdrCntOk -and $neLines[$neLines.Count - 1] -match '^E\|(\d+)\|(\d+)$') {
        $trlCntOk = ([int]::TryParse($Matches[1], [ref]$expSCnt) -and [int]::TryParse($Matches[2], [ref]$expLCnt) -and $expSCnt -ge 0 -and $expSCnt -le 1000000 -and $expLCnt -ge 0 -and $expLCnt -le 3000000)
        $tmpShas = [System.Collections.Generic.List[string]]::new()
        $tmpLens = [System.Collections.Generic.List[long]]::new()
        $validCache = $trlCntOk
        for ($ci = 1; $validCache -and $ci -lt ($neLines.Count - 1); $ci++) {
          $cl = $neLines[$ci]
          if ($cl -match '^S\|([0-9a-f]{40})$') {
            $tmpShas.Add($Matches[1])
          } elseif ($cl -match '^L\|(\d+)$') {
            $parsedL = [long]0
            if ([long]::TryParse($Matches[1], [ref]$parsedL) -and $parsedL -gt 0) {
              $tmpLens.Add($parsedL)
            } else {
              $validCache = $false; break
            }
          } else {
            $validCache = $false; break
          }
        }
        $countsOk = ($tmpShas.Count -eq $expSCnt -and $tmpLens.Count -eq $expLCnt)
        $shapeOk = if ($cachedHas) {
          ($tmpShas.Count -gt 0 -and $tmpLens.Count -gt 0)
        } else {
          ($smallCnt -eq 0 -and $tmpShas.Count -eq 0 -and $tmpLens.Count -eq 0)
        }
        if ($validCache -and $countsOk -and $shapeOk) {
          try { [System.IO.File]::SetLastWriteTimeUtc($cacheFull, [DateTime]::UtcNow) } catch {}
          foreach ($cs in $tmpShas) { [void]$Tracker.Shas.Add($cs) }
          foreach ($clen in $tmpLens) { [void]$Tracker.AllowedLengths.Add($clen) }
          return $cachedHas
        }
      }
    }
  }

  $lsOut = Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "ls-tree", "--full-tree", "-r", "-l", $treeSha) -ExtraEnv $EnvMap
  $treeTracker = New-SecretBlobTracker
  $batchList = [System.Collections.Generic.List[string]]::new()
  $largeList = [System.Collections.Generic.List[pscustomobject]]::new()
  $seenBatch = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  if ($lsOut.Stdout) {
    foreach ($ln in ($lsOut.Stdout -split "`r?`n" | Where-Object { $_ })) {
      if ($ln -match '^\S+\s+blob\s+([0-9a-f]{40})\s+(\S+)\t(.+)$') {
        $bSha = $Matches[1]; $bSizeRaw = $Matches[2]; $bPath = $Matches[3]
        if (Test-IsSecretFileName ([System.IO.Path]::GetFileName($bPath))) {
          $bLen = [long]0
          if (-not [long]::TryParse($bSizeRaw, [ref]$bLen)) {
            throw "Missing or unreadable git blob object $bSha for secret file '$bPath' (size='$bSizeRaw')."
          }
          if ($bLen -gt 0 -and $bSha -ne $EMPTY_BLOB_SHA) {
            [void]$treeTracker.Shas.Add($bSha)
            [void]$treeTracker.AllowedLengths.Add($bLen)
            if ($seenBatch.Add($bSha)) {
              if ($bLen -le 8388608) {
                $batchList.Add($bSha)
              } else {
                $largeList.Add([pscustomobject]@{ Sha = $bSha; Len = $bLen })
              }
            }
          }
        }
      }
    }
  }
  if ($batchList.Count -gt 0) {
    Invoke-GitCatFileBatch -BlobShas $batchList.ToArray() -ExtraEnv $EnvMap -DestTracker $treeTracker
  }
  foreach ($lg in $largeList) {
    Invoke-GitCatFileSingleLarge -BlobSha $lg.Sha -ExpectedLen $lg.Len -ExtraEnv $EnvMap -DestTracker $treeTracker
  }
  $hasAny = ($treeTracker.Shas.Count -gt 0)
  if ($cacheFull) {
    Assert-NoReparseUnderRoot -RootDir $secCacheDir -TargetFull $cacheFull
    $cacheSb = [System.Text.StringBuilder]::new()
    [void]$cacheSb.AppendLine("V4|" + $(if ($hasAny) { "1" } else { "0" }) + "|$($batchList.Count + $largeList.Count)")
    foreach ($sItem in $treeTracker.Shas) { [void]$cacheSb.AppendLine("S|$sItem") }
    foreach ($lItem in $treeTracker.AllowedLengths) { [void]$cacheSb.AppendLine("L|$lItem") }
    [void]$cacheSb.AppendLine("E|$($treeTracker.Shas.Count)|$($treeTracker.AllowedLengths.Count)")
    $tmpCache = "$cacheFull.$PID.$([guid]::NewGuid().ToString('N')).tmp"
    try {
      [System.IO.File]::WriteAllText($tmpCache, $cacheSb.ToString(), $u8)
      Move-Item -LiteralPath $tmpCache -Destination $cacheFull -Force
    } finally {
      if (Test-Path -LiteralPath $tmpCache) { Remove-Item -LiteralPath $tmpCache -Force -ErrorAction SilentlyContinue }
    }
    $existingCaches = @(Get-ChildItem -LiteralPath $secCacheDir -Filter "*.cache" -File -ErrorAction SilentlyContinue)
    if ($existingCaches.Count -gt 64) {
      foreach ($oldCache in ($existingCaches | Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip 48)) {
        Remove-Item -LiteralPath $oldCache.FullName -Force -ErrorAction SilentlyContinue
      }
    }
  }

  foreach ($sItem in $treeTracker.Shas) { [void]$Tracker.Shas.Add($sItem) }
  foreach ($lItem in $treeTracker.AllowedLengths) { [void]$Tracker.AllowedLengths.Add($lItem) }
  return $hasAny
}

function Test-MatchesSecretBlobTracker([string]$FullFilePath, $Tracker) {
  if ($null -eq $Tracker -or $Tracker.Shas.Count -eq 0 -or -not $FullFilePath -or -not (Test-Path -LiteralPath $FullFilePath -PathType Leaf)) { return $false }
  $fi = [System.IO.FileInfo]::new($FullFilePath)
  if ($fi.Length -le 0 -or -not $Tracker.AllowedLengths.Contains($fi.Length)) { return $false }
  $probeSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  Add-FileBlobVariantsToSet -FullFilePath $FullFilePath -DestSet $probeSet
  foreach ($h in $probeSet) {
    if ($Tracker.Shas.Contains($h)) { return $true }
  }
  return $false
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

$script:cachedUserExclLoaded = $false
$script:cachedUserExclLines = @()

function New-WarmSnapshot([int]$SnapRound = 0, [switch]$SaveRoundSha) {
  $gctx = Ensure-WorkflowInit
  $sec = Get-SecretExclusions
  $guid = [guid]::NewGuid().ToString("N")
  $tmpIdx = Join-Path $env:TEMP "ai-flow-$PID-$guid.idx"
  $tmpExcl = Join-Path $env:TEMP "ai-flow-$PID-$guid.excl"
  $tmpSpec = Join-Path $env:TEMP "ai-flow-$PID-$guid.pspec"

  function Write-NulPathspecFile([string]$SpecFile, [string[]]$Pathspecs) {
    [System.IO.File]::WriteAllText($SpecFile, (($Pathspecs -join "`0") + "`0"), $u8)
  }

  try {
    if ($gctx.IndexPath -and (Test-Path -LiteralPath $gctx.IndexPath -PathType Leaf)) {
      Copy-Item -LiteralPath $gctx.IndexPath -Destination $tmpIdx -Force
    }
    $exclLines = [System.Collections.Generic.List[string]]::new()
    if (-not $script:cachedUserExclLoaded) {
      $uExcl = (Invoke-GitDirect -GitArgs @("config", "--get", "core.excludesFile") -ExtraEnv $gctx.ExtraEnv -AllowNonZero).Stdout.Trim()
      if ($uExcl) {
        $expExcl = [Environment]::ExpandEnvironmentVariables(($uExcl -replace '^~', $env:USERPROFILE))
        if (Test-Path -LiteralPath $expExcl -PathType Leaf) {
          $script:cachedUserExclLines = @([System.IO.File]::ReadAllLines($expExcl, $u8))
        }
      }
      $script:cachedUserExclLoaded = $true
    }
    foreach ($ul in $script:cachedUserExclLines) { $exclLines.Add($ul) }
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
    $idxTracked = [System.Collections.Generic.List[string]]::new()
    $stagedSecOids = [System.Collections.Generic.List[string]]::new()
    $subPfxSnap = $gctx.SubPrefix
    foreach ($stgRec in @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "ls-files", "--stage", "-z") -ExtraEnv $childEnv -WorkDir $gctx.TopLevel -AllowNonZero).Stdout -split "`0" | Where-Object { $_ })) {
      if ($stgRec -match '^(\S+)\s+([0-9a-f]{40})\s+\d+\t(.+)$') {
        $sMode = $Matches[1]; $sOid = $Matches[2]; $topRel = ($Matches[3] -replace '\\', '/')
        $isInSub = ([string]::IsNullOrEmpty($subPfxSnap) -or $topRel.StartsWith($subPfxSnap, [System.StringComparison]::OrdinalIgnoreCase))
        $localRel = if ($isInSub -and $subPfxSnap) { $topRel.Substring($subPfxSnap.Length) } else { $topRel }
        if ($isInSub) { $idxTracked.Add($localRel) }
        if (Test-IsSecretFileName ([System.IO.Path]::GetFileName($topRel))) {
          if ($isInSub) { [void]$allSecSet.Add($localRel) }
          if ($sMode -ne "160000" -and $sOid -ne $EMPTY_BLOB_SHA) { $stagedSecOids.Add($sOid) }
        }
      }
    }

    # Build known secret blob tracker (with O(1) byte-length filter) BEFORE git add -A so copied secrets in modified tracked, staged index-only, OR untracked files never enter .git/objects
    $addableSecSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $preAddTracker = New-SecretBlobTracker
    foreach ($sRelKnown in $allSecSet) {
      Add-FileBlobVariantsToSet -FullFilePath (Resolve-FullPath $sRelKnown) -DestSet $preAddTracker.Shas -LenSet $preAddTracker.AllowedLengths
    }
    if ($gctx.IsRealGit -and -not [string]::IsNullOrEmpty($subPfxSnap)) {
      foreach ($sibSecFi in (Get-PrunedFiles -RootDir $gctx.TopLevel -SecretScan)) {
        Add-FileBlobVariantsToSet -FullFilePath $sibSecFi.FullName -DestSet $preAddTracker.Shas -LenSet $preAddTracker.AllowedLengths
      }
    }
    $headTreePre = if ($gctx.IsRealGit) { Resolve-TreeOrEmpty $gctx.ExtraEnv "HEAD" } else { $EMPTY_TREE_SHA }
    if ($gctx.IsRealGit -and $headTreePre -ne $EMPTY_TREE_SHA) {
      [void](Add-HeadTreeSecretsToTracker -Tracker $preAddTracker -TreeRef $headTreePre -EnvMap $gctx.ExtraEnv -CommonDirHint $gctx.CommonDir)
    }
    if ($stagedSecOids.Count -gt 0) {
      Add-StagedSecretOidsToTracker -CandidateOids $stagedSecOids.ToArray() -ExtraEnv $childEnv -DestTracker $preAddTracker -WorkDir $gctx.TopLevel
    }

    # Check modified/staged tracked files ONLY when secret blobs exist to match (secret filenames in index are already in $allSecSet via $idxTracked)
    if ($preAddTracker.Shas.Count -gt 0) {
      $changedTracked = if ($gctx.IsRealGit -and $headTreePre -ne $EMPTY_TREE_SHA) {
        @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "diff-index", "-z", "--relative", "--name-only", $headTreePre, "--", ".") -ExtraEnv $childEnv -AllowNonZero).Stdout -split "`0" | Where-Object { $_ })
      } else {
        @($idxTracked)
      }
      foreach ($mp in $changedTracked) {
        $normMp = ($mp -replace '\\', '/')
        if (-not $allSecSet.Contains($normMp) -and (Test-MatchesSecretBlobTracker -FullFilePath (Resolve-FullPath $normMp) -Tracker $preAddTracker)) {
          [void]$allSecSet.Add($normMp)
        }
      }
    }

    $rmWorkDir = $gctx.TopLevel
    $rmSubPrefix = $gctx.SubPrefix

    # Remove tracked/staged secrets (including tracked files overwritten with secret copies) via NUL-delimited pathspec file from repo root to avoid Windows 32K arg limit & subdir prefix bug
    if ($allSecSet.Count -gt 0) {
      Write-NulPathspecFile -SpecFile $tmpSpec -Pathspecs @($allSecSet | ForEach-Object { ":(literal)${rmSubPrefix}$_" })
      [void](Invoke-GitDirect -GitArgs @("rm", "--cached", "-f", "-q", "--ignore-unmatch", "--pathspec-from-file=$tmpSpec", "--pathspec-file-nul") -ExtraEnv $childEnv -WorkDir $rmWorkDir)
    }

    # Query exact unignored untracked candidates (now including any unignored tracked files removed from temp index above)
    $candArgs = [System.Collections.Generic.List[string]]::new()
    $candArgs.Add("-c")
    $candArgs.Add("core.quotePath=false")
    foreach ($cfg in $baseGitCfg) { $candArgs.Add($cfg) }
    foreach ($la in @("ls-files", "-z", "--others", "--exclude-standard", "--", ".")) { $candArgs.Add($la) }
    $candPaths = @((Invoke-GitDirect -GitArgs $candArgs.ToArray() -ExtraEnv $childEnv -AllowNonZero).Stdout -split "`0" | Where-Object { $_ })
    foreach ($cp in $candPaths) {
      $normCp = ($cp -replace '\\', '/')
      if ((Test-IsSecretFileName ([System.IO.Path]::GetFileName($cp))) -or (Test-MatchesSecretBlobTracker -FullFilePath (Resolve-FullPath $normCp) -Tracker $preAddTracker)) {
        [void]$allSecSet.Add($normCp)
        [void]$addableSecSet.Add($normCp)
      }
    }
    $allSecrets = @($allSecSet)

    $addArgs = [System.Collections.Generic.List[string]]::new()
    foreach ($cfg in $baseGitCfg) { $addArgs.Add($cfg) }
    $addArgs.Add("add")
    $addArgs.Add("-A")
    if ($addableSecSet.Count -gt 0) {
      $addSpecs = [System.Collections.Generic.List[string]]::new()
      $addSpecs.Add(".")
      foreach ($sRel in $addableSecSet) {
        if (Test-Path -LiteralPath (Resolve-FullPath $sRel)) {
          $addSpecs.Add(":(exclude,literal)$sRel")
        }
      }
      Write-NulPathspecFile -SpecFile $tmpSpec -Pathspecs $addSpecs.ToArray()
      $addArgs.Add("--pathspec-from-file=$tmpSpec")
      $addArgs.Add("--pathspec-file-nul")
    } else {
      $addArgs.Add("--")
      $addArgs.Add(".")
    }
    [void](Invoke-GitDirect -GitArgs $addArgs.ToArray() -ExtraEnv $childEnv)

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
    Remove-Item -LiteralPath $tmpSpec -Force -ErrorAction SilentlyContinue
  }
}

function Escape-CmdPath([string]$RawPath) {
  if ([string]::IsNullOrEmpty($RawPath)) { return "" }
  if ($RawPath -match '[%"\r\n]') {
    throw "File path cannot contain '%', quotes, or newlines in cmd redirection: '$RawPath'"
  }
  return $RawPath
}

function Assert-NoPathAlias([string]$InputPath, [string[]]$OutputPaths) {
  if ([string]::IsNullOrWhiteSpace($InputPath)) { return }
  foreach ($op in $OutputPaths) {
    if (-not [string]::IsNullOrWhiteSpace($op) -and $InputPath.Equals($op, [System.StringComparison]::OrdinalIgnoreCase)) {
      throw "Output path '$op' cannot alias input path '$InputPath'."
    }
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
  if ([string]::IsNullOrWhiteSpace($ExePath) -or -not (Test-Path -LiteralPath $ExePath -PathType Leaf)) {
    throw "Required external CLI binary was not found outside workspace: '$ExePath'"
  }
  Assert-NoPathAlias -InputPath $InputPath -OutputPaths @($StdoutPath, $StderrPath)
  if (-not [string]::IsNullOrWhiteSpace($StdoutPath) -and -not [string]::IsNullOrWhiteSpace($StderrPath) -and $StdoutPath.Equals($StderrPath, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "StdoutPath and StderrPath must be distinct: '$StdoutPath'"
  }
  $projNorm = $ProjectDir.TrimEnd('\', '/')
  foreach ($redirOut in @($StdoutPath, $StderrPath)) {
    if (-not [string]::IsNullOrWhiteSpace($redirOut)) {
      $fullRedir = [System.IO.Path]::GetFullPath($redirOut)
      if ($fullRedir.Equals($projNorm, [System.StringComparison]::OrdinalIgnoreCase) -or $fullRedir.StartsWith("$projNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
        Assert-NoReparseUnderRoot -RootDir $projNorm -TargetFull $fullRedir
      }
    }
  }
  foreach ($pOut in @($StdoutPath, $StderrPath)) {
    if (-not [string]::IsNullOrWhiteSpace($pOut)) {
      $pDir = [System.IO.Path]::GetDirectoryName($pOut)
      if ($pDir -and -not (Test-Path -LiteralPath $pDir)) {
        [void][System.IO.Directory]::CreateDirectory($pDir)
      }
    }
  }
  $safeExe = Escape-CmdPath $ExePath
  $safeIn  = Escape-CmdPath $InputPath
  $safeOut = Escape-CmdPath $StdoutPath
  $safeErr = Escape-CmdPath $StderrPath
  $psi = [System.Diagnostics.ProcessStartInfo]::new()
  $psi.FileName = $sysCmdExe
  $psi.WorkingDirectory = $WorkDir
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $inClause = if ($safeIn) { "< `"$safeIn`"" } else { "< NUL" }
  $psi.Arguments = "/d /s /c `"`"$safeExe`" $CliArgs $inClause > `"$safeOut`" 2> `"$safeErr`"`""
  return [System.Diagnostics.Process]::Start($psi)
}

function Wait-ProcessBounded($ProcObj, [string]$Label, [int]$LimitSec = $TimeoutSec) {
  if ($null -eq $ProcObj) { return }
  $ms = [Math]::Max(5000, $LimitSec * 1000)
  if (-not $ProcObj.WaitForExit($ms)) {
    Stop-ProcessSafe $ProcObj
    throw "$Label timed out after ${LimitSec}s."
  }
  $ProcObj.WaitForExit()
}

function Stop-ProcessSafe($ProcObj) {
  if ($null -ne $ProcObj) {
    try {
      if (-not $ProcObj.HasExited) {
        $tkPsi = [System.Diagnostics.ProcessStartInfo]::new($sysTaskkillExe, "/T /F /PID $($ProcObj.Id)")
        $tkPsi.UseShellExecute = $false
        $tkPsi.CreateNoWindow = $true
        $tkProc = [System.Diagnostics.Process]::Start($tkPsi)
        if ($null -ne $tkProc) {
          try { [void]$tkProc.WaitForExit(5000) } finally { $tkProc.Dispose() }
        }
      }
    } catch {}
    try { $ProcObj.Dispose() } catch {}
  }
}

function Format-CliError([string]$ToolName, [int]$ExitCode, [string]$ErrFile, [string]$OutFile) {
  $errTail = if ($ErrFile -and (Test-Path -LiteralPath $ErrFile -PathType Leaf)) {
    (([System.IO.File]::ReadAllLines($ErrFile, $u8) | Where-Object { $_.Trim() } | Select-Object -Last 12) -join "`n").Trim()
  } else { "" }
  $outTail = if ($OutFile -and (Test-Path -LiteralPath $OutFile -PathType Leaf)) {
    (([System.IO.File]::ReadAllLines($OutFile, $u8) | Where-Object { $_.Trim() } | Select-Object -Last 12) -join "`n").Trim()
  } else { "" }

  $parts = [System.Collections.Generic.List[string]]::new()
  if ($outTail -and (-not $errTail -or $errTail -match '(?i)^warning:' -or $outTail -match '(?i)(?:hit your .* limit|quota|rate.?limit|429|error|unauthorized|authentication|denied|failed|"status"\s*:\s*"ERROR")')) {
    $parts.Add("stdout: $outTail")
  }
  if ($errTail) { $parts.Add("stderr: $errTail") }
  $combined = ($parts -join " | ").Trim()
  return "$ToolName failed (exit=$ExitCode): $(Redact-Secrets $combined)"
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

function Read-SafeStreamedWindow([string]$FullPath, [int]$StartIdx0, [int]$MaxTake, [int]$MaxSliceBytes = 32768, [bool]$NeedExactTotal = $true) {
  $winLines = [System.Collections.Generic.List[string]]::new()
  $windowEndExcl = $StartIdx0 + $MaxTake
  $st = [pscustomobject]@{
    TotalLines      = 0
    InPem           = $false
    HitByteCap      = $false
    SliceBytes      = 0
    LastRawHead     = ""
    LastRawOverflow = $false
    LastWasPem      = $false
    AnyTrunc        = $false
    StopEarly       = $false
  }

  function Format-SafeWindowLine([string]$HeadS, [bool]$DidOverflow, [bool]$WasPem) {
    if ($WasPem) { return "[REDACTED_PRIVATE_KEY]" }
    $rh = Redact-Secrets $HeadS
    if ($DidOverflow) {
      $rh = [regex]::Replace($rh, '-----BEGIN [A-Z ]*PRIVATE KEY-----.*$', '[REDACTED_PRIVATE_KEY]')
      return "$rh ... [LINE_TRUNCATED]"
    }
    return $rh
  }

  function Flush-StreamedSliceLine([string]$HeadS, [string]$TailS, [bool]$DidOverflow) {
    $curLineIdx = $st.TotalLines
    $st.TotalLines++
    $probePem = if ($DidOverflow) { "$HeadS $TailS" } else { $HeadS }
    $pFlags = Test-PemHeaderFlags $probePem
    $wasPem = ($st.InPem -or $pFlags.Starts)
    if ($pFlags.Starts -and -not $pFlags.Ends) { $st.InPem = $true }
    elseif ($pFlags.Ends) { $st.InPem = $false }

    $st.LastRawHead = $HeadS
    $st.LastRawOverflow = $DidOverflow
    $st.LastWasPem = $wasPem

    if ($curLineIdx -ge $StartIdx0 -and $curLineIdx -lt $windowEndExcl -and -not $st.HitByteCap) {
      $cleanL = Format-SafeWindowLine -HeadS $HeadS -DidOverflow $DidOverflow -WasPem $wasPem
      if ($DidOverflow -and -not $wasPem) { $st.AnyTrunc = $true }
      $bCnt = $u8.GetByteCount($cleanL)
      if (($st.SliceBytes + $bCnt) -gt $MaxSliceBytes -and $winLines.Count -gt 0) {
        $st.HitByteCap = $true
        $st.AnyTrunc = $true
      } else {
        $winLines.Add($cleanL)
        $st.SliceBytes += $bCnt
      }
    }
    if (($st.TotalLines -gt $windowEndExcl -or $st.HitByteCap) -and $StartIdx0 -lt $st.TotalLines) {
      $st.StopEarly = $true
    }
  }

  $fsRead = [System.IO.FileStream]::new($FullPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
  $sr = [System.IO.StreamReader]::new($fsRead, $u8, $true, 4096)
  try {
    $charBuf = New-Object char[] 4096
    $lineSb = [System.Text.StringBuilder]::new()
    $lineBytes = 0
    $lineOverflow = $false
    $tailProbeSb = [System.Text.StringBuilder]::new(64)
    $sawCr = $false

    while (-not $st.StopEarly -and ($nRead = $sr.Read($charBuf, 0, $charBuf.Length)) -gt 0) {
      for ($ci = 0; $ci -lt $nRead; $ci++) {
        $ch = $charBuf[$ci]
        if ($sawCr) {
          $sawCr = $false
          if ($ch -eq "`n") { continue }
        }
        if ($ch -eq "`r" -or $ch -eq "`n") {
          if ($ch -eq "`r") { $sawCr = $true }
          Flush-StreamedSliceLine -HeadS $lineSb.ToString() -TailS $tailProbeSb.ToString() -DidOverflow $lineOverflow
          [void]$lineSb.Clear(); [void]$tailProbeSb.Clear()
          $lineBytes = 0; $lineOverflow = $false
          if ($st.StopEarly) {
            if ($NeedExactTotal) {
              # Process any remaining buffered chars in $charBuf[($ci+1)..($nRead-1)] then fast-count via C#
              $remOpen = $false
              for ($ri = $ci + 1; $ri -lt $nRead; $ri++) {
                $rch = $charBuf[$ri]
                if ($sawCr) {
                  $sawCr = $false
                  if ($rch -eq "`n") { continue }
                }
                if ($rch -eq "`r" -or $rch -eq "`n") {
                  if ($rch -eq "`r") { $sawCr = $true }
                  $st.TotalLines++
                  $remOpen = $false
                } else {
                  $remOpen = $true
                }
              }
              $st.TotalLines += [AiFlow.SecretStreamHasher]::CountRemainingReaderLines($sr, $sawCr, $remOpen)
            }
            break
          }
          continue
        }
        $chBytes = if ([int]$ch -le 0x7F) { 1 } elseif ([int]$ch -le 0x7FF) { 2 } elseif ([char]::IsSurrogate($ch)) { 2 } else { 3 }
        if (-not $lineOverflow -and ($lineBytes + $chBytes) -le 4096) {
          [void]$lineSb.Append($ch)
          $lineBytes += $chBytes
        } else {
          $lineOverflow = $true
          if ($tailProbeSb.Length -ge 64) { [void]$tailProbeSb.Remove(0, 1) }
          [void]$tailProbeSb.Append($ch)
        }
      }
    }
    if (-not $st.StopEarly -and ($lineSb.Length -gt 0 -or $lineOverflow)) {
      Flush-StreamedSliceLine -HeadS $lineSb.ToString() -TailS $tailProbeSb.ToString() -DidOverflow $lineOverflow
    }
  } finally {
    $sr.Dispose()
    $fsRead.Dispose()
  }

  $lastCleanVal = if ($st.TotalLines -gt 0 -and $StartIdx0 -ge $st.TotalLines) {
    Format-SafeWindowLine -HeadS $st.LastRawHead -DidOverflow $st.LastRawOverflow -WasPem $st.LastWasPem
  } else { "" }

  return [pscustomobject]@{
    Lines        = $winLines
    TotalLines   = $st.TotalLines
    HitByteCap   = $st.HitByteCap
    AnyTrunc     = $st.AnyTrunc
    LastClean    = $lastCleanVal
    LastOverflow = ($st.LastRawOverflow -and -not $st.LastWasPem)
  }
}

function Invoke-MapWorkspace([string[]]$TargetList) {
  $gctx = Ensure-WorkflowInit
  $sb = [System.Text.StringBuilder]::new()
  [void]$sb.AppendLine("# Workspace Map")
  $anyTruncated = $false
  $projNormMap = $ProjectDir.TrimEnd('\', '/')

  # Lazy-initialized full-repository secret fingerprint tracker (built at most once, strictly before opening any non-empty guideline, manifest, or target file)
  $script:lazyMapTracker = $null
  function Get-ReadyMapTracker {
    if ($null -ne $script:lazyMapTracker) { return $script:lazyMapTracker }
    $trk = New-SecretBlobTracker
    foreach ($sfDisk in (Get-SecretExclusions).ExcludedFiles) {
      Add-FileBlobVariantsToSet -FullFilePath (Resolve-FullPath $sfDisk) -DestSet $trk.Shas -LenSet $trk.AllowedLengths
    }
    if ($gctx.IsRealGit) {
      if (-not [string]::IsNullOrEmpty($gctx.SubPrefix)) {
        foreach ($sibSecMap in (Get-PrunedFiles -RootDir $gctx.TopLevel -SecretScan)) {
          Add-FileBlobVariantsToSet -FullFilePath $sibSecMap.FullName -DestSet $trk.Shas -LenSet $trk.AllowedLengths
        }
      }
      [void](Add-HeadTreeSecretsToTracker -Tracker $trk -TreeRef "HEAD" -EnvMap $gctx.ExtraEnv -CommonDirHint $gctx.CommonDir)
      $mapStagedSecOids = [System.Collections.Generic.List[string]]::new()
      foreach ($mStg in @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "ls-files", "--stage", "-z") -ExtraEnv $gctx.ExtraEnv -WorkDir $gctx.TopLevel -AllowNonZero).Stdout -split "`0" | Where-Object { $_ })) {
        if ($mStg -match '^(\S+)\s+([0-9a-f]{40})\s+\d+\t(.+)$') {
          if ($Matches[1] -ne "160000" -and (Test-IsSecretFileName ([System.IO.Path]::GetFileName($Matches[3]))) -and $Matches[2] -ne $EMPTY_BLOB_SHA) {
            $mapStagedSecOids.Add($Matches[2])
          }
        }
      }
      if ($mapStagedSecOids.Count -gt 0) {
        Add-StagedSecretOidsToTracker -CandidateOids $mapStagedSecOids.ToArray() -ExtraEnv $gctx.ExtraEnv -DestTracker $trk -WorkDir $gctx.TopLevel
      }
    }
    $script:lazyMapTracker = $trk
    return $trk
  }

  function Test-SafeMapFile([string]$CandFull) {
    if ([string]::IsNullOrWhiteSpace($CandFull) -or -not (Test-Path -LiteralPath $CandFull -PathType Leaf)) { return $false }
    $canonCand = ""
    try {
      Assert-NoReparseUnderRoot -RootDir $projNormMap -TargetFull $CandFull
      $canonCand = Resolve-CanonicalFsPath $CandFull
    } catch {
      return $false
    }
    if (-not $canonCand.StartsWith("$projNormMap\", [System.StringComparison]::OrdinalIgnoreCase)) { return $false }
    $leafCand = [System.IO.Path]::GetFileName($canonCand)
    if ((Test-IsSecretFileName $leafCand) -or (Test-IsBinaryFileName $leafCand)) { return $false }
    $candFi = [System.IO.FileInfo]::new($canonCand)
    if ($candFi.Length -gt 0 -and (Test-MatchesSecretBlobTracker -FullFilePath $canonCand -Tracker (Get-ReadyMapTracker))) { return $false }
    return $true
  }

  foreach ($ruleFile in @("CLAUDE.md", "AGENTS.md")) {
    $rp = Join-Path $ProjectDir $ruleFile
    if (Test-Path -LiteralPath $rp) {
      if (-not (Test-SafeMapFile $rp)) {
        $anyTruncated = $true
        continue
      }
      $rWin = Read-SafeStreamedWindow -FullPath $rp -StartIdx0 0 -MaxTake 60 -MaxSliceBytes 32768 -NeedExactTotal $false
      if ($rWin.TotalLines -gt 60 -or $rWin.AnyTrunc -or $rWin.HitByteCap) { $anyTruncated = $true }
      [void]$sb.AppendLine("`n## Project Guidelines ($ruleFile)")
      if ($rWin.Lines.Count -gt 0) { [void]$sb.AppendLine(($rWin.Lines -join "`n")) }
    }
  }

  # Embed compact root build/test manifest snippet (<= 20 lines) so architects know exact scripts/toolchains at 0 extra turns
  foreach ($mf in @("package.json", "Cargo.toml", "pyproject.toml", "Makefile", "Directory.Build.props")) {
    $mp = Join-Path $ProjectDir $mf
    if (Test-Path -LiteralPath $mp) {
      if (-not (Test-SafeMapFile $mp)) {
        $anyTruncated = $true
        continue
      }
      $mWin = Read-SafeStreamedWindow -FullPath $mp -StartIdx0 0 -MaxTake 20 -MaxSliceBytes 16384 -NeedExactTotal $false
      if ($mWin.TotalLines -gt 20 -or $mWin.AnyTrunc -or $mWin.HitByteCap) { $anyTruncated = $true }
      [void]$sb.AppendLine("`n## Build Manifest ($mf)")
      if ($mWin.Lines.Count -gt 0) { [void]$sb.AppendLine(($mWin.Lines -join "`n")) }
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
      $hasRange = $false
      if ($rawTarget -match '^(.*?):(\d+)(?:-(\d+))?$' -and $Matches[1].Length -gt 1) {
        $rawTarget = $Matches[1]
        $hasRange = $true
        $parsedStart = 0
        if (-not [int]::TryParse($Matches[2], [ref]$parsedStart) -or $parsedStart -lt 1) {
          throw "Invalid start line in target '$t'."
        }
        $startLine = $parsedStart
        if ($Matches[3]) {
          $parsedEnd = 0
          if (-not [int]::TryParse($Matches[3], [ref]$parsedEnd) -or $parsedEnd -lt $startLine) {
            throw "Invalid or reversed line range in target '$t'."
          }
          $endLineReq = $parsedEnd
        }
      }
      $tp = Resolve-FullPath $rawTarget
      if (-not [string]::IsNullOrWhiteSpace($tp) -and (Test-Path -LiteralPath $tp)) {
        $itemObj = Get-Item -LiteralPath $tp -Force
        if (($itemObj.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
          $anyTruncated = $true
          continue
        }
        if ($itemObj.PSIsContainer) {
          if ($hasRange) { throw "Line range cannot be applied to directory target '$t'." }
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
      if (-not (Test-SafeMapFile $et.Full)) { continue }
      $fInfo = [System.IO.FileInfo]::new($et.Full)
      $rel = if ($et.Full.StartsWith($projPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        $et.Full.Substring($projPrefix.Length) -replace '\\', '/'
      } else { $fInfo.Name }
      [void]$slicedPathsSet.Add($et.Full)
      if ($fInfo.Length -eq 0) {
        if ($allRepoSet.Contains($et.Full)) { [void]$fullySlicedRepoSet.Add($et.Full) }
        [void]$tsb.AppendLine("`n### $rel (empty file)")
        continue
      }
      $sIdx = [Math]::Max(0, $et.Start - 1)
      $maxTake = if ($et.End -ge $et.Start) { [Math]::Min(($et.End - $et.Start + 1), $budget) } else { [Math]::Min(250, $budget) }
      $sWin = Read-SafeStreamedWindow -FullPath $et.Full -StartIdx0 $sIdx -MaxTake $maxTake -MaxSliceBytes 32768
      $winLines = $sWin.Lines
      if ($sWin.AnyTrunc) { $anyTruncated = $true }
      $totalLineCount = $sWin.TotalLines
      if ($totalLineCount -eq 0) {
        if ($allRepoSet.Contains($et.Full)) { [void]$fullySlicedRepoSet.Add($et.Full) }
        [void]$tsb.AppendLine("`n### $rel (empty file)")
        continue
      }
      if ($sIdx -ge $totalLineCount) {
        $sIdx = $totalLineCount - 1
        if ($sWin.LastOverflow) { $anyTruncated = $true }
        $winLines.Clear()
        $winLines.Add($sWin.LastClean)
      }
      $take = $winLines.Count
      $eLine = $sIdx + $take
      if ($sIdx -gt 0 -or $eLine -lt $totalLineCount -or $sWin.HitByteCap) {
        $anyTruncated = $true
      } elseif ($allRepoSet.Contains($et.Full)) {
        [void]$fullySlicedRepoSet.Add($et.Full)
      }
      $sliceFence = '```'
      for ($fIdx = 0; $fIdx -lt $winLines.Count; $fIdx++) {
        if ($winLines[$fIdx] -match '(`{3,})' -and $Matches[1].Length -ge $sliceFence.Length) {
          $sliceFence = ('`' * ($Matches[1].Length + 1))
        }
      }
      [void]$tsb.AppendLine("`n### $rel ($($sIdx + 1)..$eLine of $totalLineCount)")
      [void]$tsb.AppendLine($sliceFence)
      for ($idx = 0; $idx -lt $winLines.Count; $idx++) {
        [void]$tsb.AppendLine("$($sIdx + $idx + 1): $($winLines[$idx])")
      }
      [void]$tsb.AppendLine($sliceFence)
      if ($eLine -lt $totalLineCount -or $sWin.HitByteCap) {
        [void]$tsb.AppendLine("[TRUNCATED AT LINE $eLine OF $totalLineCount -- use -Profile review (Read,Grep,Glob) or -Targets '${rel}:$($eLine + 1)-$totalLineCount' if remaining lines are needed]")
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
  if (-not [string]::IsNullOrWhiteSpace($SliceBase) -and -not [string]::IsNullOrWhiteSpace($SliceCommit)) {
    throw "-Base and -Commit are mutually exclusive."
  }
  $gctx = Ensure-WorkflowInit
  $envMap = $gctx.ExtraEnv
  $diffBaseCfg = @("-c", "core.quotePath=false", "-c", "diff.noprefix=false", "-c", "diff.mnemonicPrefix=false")

  $r1ScopeFile  = Resolve-FullPath ".ai-workflow\snapshots\r1_scope.txt"
  $r1BaseFile   = Resolve-FullPath ".ai-workflow\snapshots\r1_base_tree.sha"
  $initBaseFile = Resolve-FullPath ".ai-workflow\snapshots\init_base.sha"
  $isPinnedSignoff = ($Preset -eq "signoff" -and $IsFullCum -and $SliceScope -eq "auto" -and [string]::IsNullOrWhiteSpace($SliceBase) -and [string]::IsNullOrWhiteSpace($SliceCommit) -and (Test-Path -LiteralPath $initBaseFile -PathType Leaf))
  $isIsolatedSignoff = ($SliceScope -eq "init" -or $isPinnedSignoff)

  $currWtSha = if ($isIsolatedSignoff) {
    New-WarmSnapshot -SnapRound -1
  } else {
    New-WarmSnapshot -SnapRound $SliceRound -SaveRoundSha
  }
  $exclSecFile = Resolve-FullPath ".ai-workflow\snapshots\excluded_secrets.txt"
  $diskSecList = @(if (Test-Path -LiteralPath $exclSecFile -PathType Leaf) {
    [System.IO.File]::ReadAllLines($exclSecFile, $u8) | Where-Object { $_ }
  })

  $scrubbedTreeCache = @{}
  function Get-ScrubbedTreeSha([string]$OrigTreeSha, [string[]]$RelSecretsToStrip) {
    if (-not $OrigTreeSha -or $OrigTreeSha -eq $EMPTY_TREE_SHA -or -not $RelSecretsToStrip -or $RelSecretsToStrip.Count -eq 0) {
      return $OrigTreeSha
    }
    $nulBody = (@($RelSecretsToStrip | Sort-Object | ForEach-Object { ":(literal)$($gctx.SubPrefix)$_" }) -join "`0") + "`0"
    $scKey = "$OrigTreeSha|$nulBody"
    if ($scrubbedTreeCache.ContainsKey($scKey)) { return $scrubbedTreeCache[$scKey] }
    $scGuid = [guid]::NewGuid().ToString("N")
    $scIdx  = Join-Path $env:TEMP "ai-flow-scrub-$PID-$scGuid.idx"
    $scSpec = Join-Path $env:TEMP "ai-flow-scrub-$PID-$scGuid.pspec"
    try {
      $scEnv = @{}
      foreach ($ek in $envMap.Keys) { $scEnv[$ek] = $envMap[$ek] }
      $scEnv["GIT_INDEX_FILE"] = $scIdx
      [void](Invoke-GitDirect -GitArgs @("read-tree", $OrigTreeSha) -ExtraEnv $scEnv)
      [System.IO.File]::WriteAllText($scSpec, $nulBody, $u8)
      [void](Invoke-GitDirect -GitArgs @("rm", "--cached", "-f", "-q", "--ignore-unmatch", "--pathspec-from-file=$scSpec", "--pathspec-file-nul") -ExtraEnv $scEnv -WorkDir $gctx.TopLevel)
      $cleanSha = (Invoke-GitDirect -GitArgs @("write-tree") -ExtraEnv $scEnv).Stdout.Trim()
      $scrubbedTreeCache[$scKey] = $cleanSha
      return $cleanSha
    } finally {
      Remove-Item -LiteralPath $scIdx, "$scIdx.lock", $scSpec -Force -ErrorAction SilentlyContinue
    }
  }

  $effScope = $SliceScope
  if ($isIsolatedSignoff) {
    $effScope = "signoff"
  } elseif ($effScope -eq "auto") {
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
      $headCommitProbe = Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "HEAD^{commit}") -ExtraEnv $envMap -AllowNonZero
      if ($headCommitProbe.ExitCode -ne 0) {
        $effScope = "uncommitted"
      } else {
        $headTreeProbe = Resolve-TreeOrEmpty $envMap "HEAD"
        $headSecRels = @(if ($headTreeProbe -ne $EMPTY_TREE_SHA) {
          foreach ($htLine in @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "ls-tree", "-r", "--name-only", $headTreeProbe, "--", ".") -ExtraEnv $envMap -AllowNonZero).Stdout -split "`r?`n" | Where-Object { $_ })) {
            if (Test-IsSecretFileName ([System.IO.Path]::GetFileName($htLine))) { $htLine }
          }
        })
        $cleanHeadProbe = if ($headSecRels.Count -gt 0) { Get-ScrubbedTreeSha -OrigTreeSha $headTreeProbe -RelSecretsToStrip $headSecRels } else { $headTreeProbe }
        $dirtyProbe = Invoke-GitDirect -GitArgs (@($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--relative", "--quiet", $cleanHeadProbe, $currWtSha, "--", ".")) -ExtraEnv $envMap -AllowNonZero
        if ($dirtyProbe.ExitCode -gt 1) { throw "git diff --quiet failed (exit=$($dirtyProbe.ExitCode)): $($dirtyProbe.Stderr.Trim())" }
        $effScope = if ($dirtyProbe.ExitCode -eq 1) { "uncommitted" } else { "ahead" }
      }
    }
  }
  if ($effScope -eq "commit" -and -not [string]::IsNullOrWhiteSpace($SliceCommit)) {
    $SliceCommit = (Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$SliceCommit^{commit}") -ExtraEnv $envMap).Stdout.Trim()
  }
  $curScopeRecord = if ($effScope -eq "commit" -and $SliceCommit) { "commit:$SliceCommit" } elseif ($effScope -eq "base" -and $SliceBase) { "base:$SliceBase" } else { $effScope }
  $prevScopeRecord = if (Test-Path -LiteralPath $r1ScopeFile -PathType Leaf) { (Read-Utf8 $r1ScopeFile).Trim() } else { "" }
  $sameScopeAsR1 = ($SliceRound -ge 2 -and -not $isIsolatedSignoff -and $curScopeRecord -eq $prevScopeRecord)

  $baseTree = $EMPTY_TREE_SHA
  $targetTree = $currWtSha
  $cTree = ""
  $r0Wt = ""

  if ($effScope -eq "signoff") {
    $pinnedTree = (Read-Utf8 $initBaseFile).Trim()
    if (-not $pinnedTree) {
      if ($SliceScope -eq "init") { throw "-Scope init requires .ai-workflow/snapshots/init_base.sha (run -Action init first)." }
      $baseTree = Resolve-TreeOrEmpty $envMap "HEAD"
    } else {
      $baseTree = $pinnedTree
    }
  } elseif ($effScope -eq "commit") {
    if ([string]::IsNullOrWhiteSpace($SliceCommit)) { throw "-Commit is required when Scope is 'commit'." }
    [void](Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$SliceCommit^{commit}") -ExtraEnv $envMap)
    $r0File = Resolve-FullPath ".ai-workflow\snapshots\r0_wt.sha"
    if (-not $sameScopeAsR1 -or -not (Test-Path -LiteralPath $r0File -PathType Leaf)) {
      Write-Utf8NoBom ".ai-workflow\snapshots\r0_wt.sha" "$currWtSha`n"
    }
    $r0Wt = (Read-Utf8 ".ai-workflow\snapshots\r0_wt.sha").Trim()
    $cParent = Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$SliceCommit~1^{tree}") -ExtraEnv $envMap -AllowNonZero
    $baseTree = if ($cParent.ExitCode -eq 0) { $cParent.Stdout.Trim() } else { $EMPTY_TREE_SHA }
    $cTree = Resolve-TreeOrEmpty $envMap $SliceCommit
    $targetTree = if (-not $sameScopeAsR1 -or $cTree -ne $r0Wt) { $cTree } else { $currWtSha }
  } elseif ($effScope -eq "base") {
    if ([string]::IsNullOrWhiteSpace($SliceBase)) { throw "-Base is required when Scope is 'base'." }
    [void](Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "$SliceBase^{commit}") -ExtraEnv $envMap)
    if ($sameScopeAsR1 -and (Test-Path -LiteralPath $r1BaseFile -PathType Leaf)) {
      $baseTree = (Read-Utf8 $r1BaseFile).Trim()
    } else {
      $mb = Invoke-GitDirect -GitArgs @("merge-base", $SliceBase, "HEAD") -ExtraEnv $envMap -AllowNonZero
      if ($mb.ExitCode -ne 0) { throw "Cannot compute merge-base between '$SliceBase' and HEAD." }
      $baseTree = Resolve-TreeOrEmpty $envMap $mb.Stdout.Trim()
    }
  } elseif ($effScope -eq "ahead") {
    if ($sameScopeAsR1 -and (Test-Path -LiteralPath $r1BaseFile -PathType Leaf)) {
      $baseTree = (Read-Utf8 $r1BaseFile).Trim()
    } else {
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
    }
    if (-not $sameScopeAsR1) { $targetTree = Resolve-TreeOrEmpty $envMap "HEAD" }
  } else {
    $baseTree = if ($sameScopeAsR1 -and (Test-Path -LiteralPath $r1BaseFile -PathType Leaf)) { (Read-Utf8 $r1BaseFile).Trim() } else { Resolve-TreeOrEmpty $envMap "HEAD" }
  }
  if (-not $isIsolatedSignoff -and -not $sameScopeAsR1) {
    Write-Utf8NoBom $r1ScopeFile "$curScopeRecord`n"
    Write-Utf8NoBom $r1BaseFile "$baseTree`n"
  }

  $outSb = [System.Text.StringBuilder]::new()
  $seenSecretRel = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  foreach ($srel in $diskSecList) {
    if ($seenSecretRel.Add($srel)) {
      [void]$outSb.AppendLine("[EXCLUDED SECRET FILE PRESENT ON DISK: $srel]")
    }
  }
  # Also exclude any tracked/historical/deleted/renamed/copied secret files across baseTree..targetTree, r0Wt..currWtSha, and prevRound..currWtSha
  $prevRoundProbe = $SliceRound - 1
  $prevShaProbe = Resolve-FullPath ".ai-workflow\snapshots\r$prevRoundProbe.sha"
  $treeNameList = @((Invoke-GitDirect -GitArgs (@($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--no-renames", "--relative", "--name-only", $baseTree, $targetTree, "--", ".")) -ExtraEnv $envMap -AllowNonZero).Stdout -split "`r?`n" | Where-Object { $_ })
  $allSecretCandidateNames = [System.Collections.Generic.List[string]]::new()
  foreach ($tn0 in $treeNameList) {
    if (Test-IsSecretFileName ([System.IO.Path]::GetFileName($tn0))) { $allSecretCandidateNames.Add($tn0) }
  }
  # Detect copies of non-empty tracked or disk secret files (raw, LF, and CRLF variants) across ALL endpoint trees via cached cat-file --batch tracker + similarity check
  $pShaVal = ""
  if ($SliceRound -ge 2 -and -not $isIsolatedSignoff -and (Test-Path -LiteralPath $prevShaProbe -PathType Leaf)) {
    $pShaVal = (Read-Utf8 $prevShaProbe).Trim()
  }
  $sliceSecTracker = New-SecretBlobTracker
  $hasTrackedBaseSecrets = $false
  $seenTrackerTrees = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  foreach ($epTree in @($baseTree, $targetTree, $currWtSha, $r0Wt, $cTree, $pShaVal)) {
    if ($epTree -and $epTree -ne $EMPTY_TREE_SHA -and $seenTrackerTrees.Add($epTree)) {
      if (Add-HeadTreeSecretsToTracker -Tracker $sliceSecTracker -TreeRef $epTree -EnvMap $envMap -CommonDirHint $gctx.CommonDir) {
        $hasTrackedBaseSecrets = $true
      }
    }
  }
  foreach ($dsRel in $diskSecList) {
    Add-FileBlobVariantsToSet -FullFilePath (Resolve-FullPath $dsRel) -DestSet $sliceSecTracker.Shas -LenSet $sliceSecTracker.AllowedLengths
  }
  if ($gctx.IsRealGit) {
    if (-not [string]::IsNullOrEmpty($gctx.SubPrefix)) {
      foreach ($sibSecSlice in (Get-PrunedFiles -RootDir $gctx.TopLevel -SecretScan)) {
        Add-FileBlobVariantsToSet -FullFilePath $sibSecSlice.FullName -DestSet $sliceSecTracker.Shas -LenSet $sliceSecTracker.AllowedLengths
      }
    }
    $sliceStagedSecOids = [System.Collections.Generic.List[string]]::new()
    foreach ($slStg in @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "ls-files", "--stage", "-z") -ExtraEnv $envMap -WorkDir $gctx.TopLevel -AllowNonZero).Stdout -split "`0" | Where-Object { $_ })) {
      if ($slStg -match '^(\S+)\s+([0-9a-f]{40})\s+\d+\t(.+)$') {
        if ($Matches[1] -ne "160000" -and (Test-IsSecretFileName ([System.IO.Path]::GetFileName($Matches[3]))) -and $Matches[2] -ne $EMPTY_BLOB_SHA) {
          $sliceStagedSecOids.Add($Matches[2])
        }
      }
    }
    if ($sliceStagedSecOids.Count -gt 0) {
      Add-StagedSecretOidsToTracker -CandidateOids $sliceStagedSecOids.ToArray() -ExtraEnv $envMap -DestTracker $sliceSecTracker -WorkDir $gctx.TopLevel
    }
  }
  $secBlobShas = $sliceSecTracker.Shas

  $treePathOidCache = @{}
  $treePathSets = @{}
  $gitlinkSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  foreach ($chkTree in @($baseTree, $targetTree, $currWtSha, $r0Wt, $cTree, $pShaVal)) {
    if (-not $chkTree -or $chkTree -eq $EMPTY_TREE_SHA -or $treePathSets.ContainsKey($chkTree)) { continue }
    $tSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($ctLine in @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "ls-tree", "-r", $chkTree, "--", ".") -ExtraEnv $envMap -AllowNonZero).Stdout -split "`r?`n" | Where-Object { $_ })) {
      if ($ctLine -match '^(\S+)\s+(blob|commit)\s+([0-9a-f]{40})\t(.+)$') {
        $eMode = $Matches[1]; $eKind = $Matches[2]; $entrySha = $Matches[3]; $entryPath = $Matches[4]
        if ($eKind -eq "commit" -and $eMode -eq "160000") {
          if ($chkTree -eq $baseTree -or $chkTree -eq $targetTree) { [void]$gitlinkSet.Add($entryPath) }
          continue
        }
        [void]$tSet.Add($entryPath)
        $treePathOidCache["$chkTree|$entryPath"] = $entrySha
        if ((Test-IsSecretFileName ([System.IO.Path]::GetFileName($entryPath))) -or ($secBlobShas.Count -gt 0 -and $secBlobShas.Contains($entrySha))) {
          $allSecretCandidateNames.Add($entryPath)
        }
      }
    }
    $treePathSets[$chkTree] = $tSet
  }

  $treePairs = [System.Collections.Generic.List[object]]::new()
  $treePairs.Add(@($baseTree, $targetTree))
  if ($effScope -eq "commit" -and $SliceRound -ge 2 -and $cTree -ne $r0Wt) {
    $treePairs.Add(@($r0Wt, $currWtSha))
  }
  if ($pShaVal) {
    $treePairs.Add(@($pShaVal, $currWtSha))
  }
  foreach ($pair in $treePairs) {
    $provGitArgs = [System.Collections.Generic.List[string]]::new()
    foreach ($pa in (@($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--raw", "--no-abbrev", "-M25%", "-C25%"))) { $provGitArgs.Add($pa) }
    if ($hasTrackedBaseSecrets) { $provGitArgs.Add("--find-copies-harder") }
    foreach ($pa2 in @("--relative", $pair[0], $pair[1], "--", ".")) { $provGitArgs.Add($pa2) }
    foreach ($nsLine in @((Invoke-GitDirect -GitArgs $provGitArgs.ToArray() -ExtraEnv $envMap -AllowNonZero).Stdout -split "`r?`n" | Where-Object { $_ })) {
      $cols = $nsLine -split "`t"
      $metaParts = $cols[0].TrimStart(':') -split '\s+'
      $shaOld = if ($metaParts.Count -ge 4) { $metaParts[2] } else { "" }
      $shaNew = if ($metaParts.Count -ge 4) { $metaParts[3] } else { "" }
      $nonEmptyPair = ($shaOld -and $shaNew -and $shaOld -ne $EMPTY_BLOB_SHA -and $shaNew -ne $EMPTY_BLOB_SHA)
      if ($cols.Count -ge 3) {
        $pOld = $cols[1]; $pNew = $cols[2]
        $oldIsSec = Test-IsSecretFileName ([System.IO.Path]::GetFileName($pOld))
        $newIsSec = Test-IsSecretFileName ([System.IO.Path]::GetFileName($pNew))
        if ($oldIsSec) {
          $allSecretCandidateNames.Add($pOld)
          if ($nonEmptyPair) { $allSecretCandidateNames.Add($pNew) }
        }
        if ($newIsSec) {
          $allSecretCandidateNames.Add($pNew)
          if ($nonEmptyPair) { $allSecretCandidateNames.Add($pOld) }
        }
      } elseif ($cols.Count -ge 2) {
        $pSingle = $cols[1]
        if (Test-IsSecretFileName ([System.IO.Path]::GetFileName($pSingle))) {
          $allSecretCandidateNames.Add($pSingle)
        }
      }
    }
  }
  foreach ($tn in $allSecretCandidateNames) {
    if ($seenSecretRel.Add($tn)) {
      [void]$outSb.AppendLine("[EXCLUDED HISTORICAL/TRACKED SECRET FILE: $tn]")
    }
  }

  function Get-CleanEndpointTree([string]$TreeSha) {
    if (-not $TreeSha -or $TreeSha -eq $EMPTY_TREE_SHA -or $seenSecretRel.Count -eq 0) { return $TreeSha }
    $presentSecs = [System.Collections.Generic.List[string]]::new()
    if ($treePathSets.ContainsKey($TreeSha)) {
      $pset = $treePathSets[$TreeSha]
      foreach ($sr in $seenSecretRel) {
        if ($pset.Contains($sr)) { $presentSecs.Add($sr) }
      }
    } else {
      foreach ($sr in $seenSecretRel) { $presentSecs.Add($sr) }
    }
    if ($presentSecs.Count -eq 0) { return $TreeSha }
    return (Get-ScrubbedTreeSha -OrigTreeSha $TreeSha -RelSecretsToStrip $presentSecs.ToArray())
  }

  $cleanBaseTree   = Get-CleanEndpointTree $baseTree
  $cleanTargetTree = Get-CleanEndpointTree $targetTree
  $cleanCurrWtSha  = Get-CleanEndpointTree $currWtSha
  $cleanR0Wt       = if ($r0Wt) { Get-CleanEndpointTree $r0Wt } else { "" }

  function Unquote-DiffHeaderPath([string]$RawHdr, [string]$ExpectedPrefix) {
    $s = $RawHdr.Trim()
    if ($s -eq "/dev/null") { return "/dev/null" }
    if ($s.Length -ge 2 -and $s.StartsWith('"') -and $s.EndsWith('"')) {
      $s = $s.Substring(1, $s.Length - 2)
      $s = $s -replace '\\"', '"' -replace '\\\\', '\' -replace '\\t', "`t" -replace '\\n', "`n"
    }
    if ($s.StartsWith($ExpectedPrefix)) {
      return $s.Substring($ExpectedPrefix.Length)
    }
    return ""
  }

  $blobPemLineCache = @{}
  function Get-BlobPemLineSet([string]$TreeId, [string]$RelFile) {
    $emptySet = [System.Collections.Generic.HashSet[int]]::new()
    if (-not $TreeId -or $TreeId -eq $EMPTY_TREE_SHA -or -not $RelFile -or $RelFile -eq "/dev/null") {
      return ,$emptySet
    }
    $tpKey = "$TreeId|$RelFile"
    $blobOid = ""
    if ($treePathOidCache.ContainsKey($tpKey)) {
      $blobOid = $treePathOidCache[$tpKey]
    } else {
      $oidRes = Invoke-GitDirect -GitArgs @("rev-parse", "-q", "--verify", "${TreeId}:./$RelFile") -ExtraEnv $envMap -AllowNonZero
      if ($oidRes.ExitCode -ne 0) {
        $oidRes = Invoke-GitDirect -GitArgs @("rev-parse", "-q", "--verify", "${TreeId}:$RelFile") -ExtraEnv $envMap -AllowNonZero
      }
      if ($oidRes.ExitCode -eq 0 -and $oidRes.Stdout) {
        $blobOid = $oidRes.Stdout.Trim().ToLowerInvariant()
      }
      $treePathOidCache[$tpKey] = $blobOid
    }
    if (-not $blobOid -or $blobOid -eq $EMPTY_BLOB_SHA) { return ,$emptySet }
    if ($blobPemLineCache.ContainsKey($blobOid)) { return ,$blobPemLineCache[$blobOid] }

    $set = [System.Collections.Generic.HashSet[int]]::new()
    $showRes = Invoke-GitDirect -GitArgs @("cat-file", "blob", $blobOid) -ExtraEnv $envMap -AllowNonZero
    if ($showRes.ExitCode -ne 0 -or -not $showRes.Stdout -or -not $showRes.Stdout.Contains("PRIVATE KEY-----")) {
      $blobPemLineCache[$blobOid] = $set
      return ,$set
    }
    $inP = $false
    $lnNo = 0
    foreach ($bl in ($showRes.Stdout -split "`r?`n")) {
      $lnNo++
      $pFlags = Test-PemHeaderFlags $bl
      if ($inP -or $pFlags.Starts) { [void]$set.Add($lnNo) }
      if ($pFlags.Starts -and -not $pFlags.Ends) { $inP = $true }
      elseif ($pFlags.Ends) { $inP = $false }
    }
    $blobPemLineCache[$blobOid] = $set
    return ,$set
  }

  function Redact-PatchMidPem([string]$PatchText, [string]$OldTreeSha, [string]$NewTreeSha) {
    if ([string]::IsNullOrEmpty($PatchText)) { return $PatchText }
    $red = Redact-Secrets $PatchText

    $curOldSet = $null; $curNewSet = $null
    $oldNo = 0; $newNo = 0; $remOld = 0; $remNew = 0
    $outPatch = [System.Text.StringBuilder]::new($red.Length)
    foreach ($pl in ($red -split "`r?`n")) {
      if ($pl.StartsWith("diff --git ")) {
        $remOld = 0; $remNew = 0; $curOldSet = $null; $curNewSet = $null
        [void]$outPatch.AppendLine($pl); continue
      }
      $insideActiveHunk = ($remOld -gt 0 -or $remNew -gt 0)
      if (-not $insideActiveHunk -and $pl -match '^---\s+(.+)$') {
        $op = Unquote-DiffHeaderPath $Matches[1] "a/"
        $curOldSet = if ($op -and $op -ne "/dev/null") { Get-BlobPemLineSet $OldTreeSha $op } else { $null }
        if ($null -ne $curOldSet -and $curOldSet.Count -eq 0) { $curOldSet = $null }
        [void]$outPatch.AppendLine($pl); continue
      }
      if (-not $insideActiveHunk -and $pl -match '^\+\+\+\s+(.+)$') {
        $np = Unquote-DiffHeaderPath $Matches[1] "b/"
        $curNewSet = if ($np -and $np -ne "/dev/null") { Get-BlobPemLineSet $NewTreeSha $np } else { $null }
        if ($null -ne $curNewSet -and $curNewSet.Count -eq 0) { $curNewSet = $null }
        [void]$outPatch.AppendLine($pl); continue
      }
      if (-not $insideActiveHunk -and $pl -match '^@@\s+-(\d+)(?:,(\d+))?\s+\+(\d+)(?:,(\d+))?\s+@@') {
        $oldNo = [int]$Matches[1]
        $remOld = if ($Matches[2] -ne $null -and $Matches[2] -ne "") { [int]$Matches[2] } else { 1 }
        $newNo = [int]$Matches[3]
        $remNew = if ($Matches[4] -ne $null -and $Matches[4] -ne "") { [int]$Matches[4] } else { 1 }
        [void]$outPatch.AppendLine($pl); continue
      }
      if ($insideActiveHunk) {
        if ($pl.StartsWith("-") -and $remOld -gt 0) {
          $masked = if ($null -ne $curOldSet -and $curOldSet.Contains($oldNo)) { "-[REDACTED_PRIVATE_KEY]" } else { $pl }
          $oldNo++; $remOld--; [void]$outPatch.AppendLine($masked); continue
        } elseif ($pl.StartsWith("+") -and $remNew -gt 0) {
          $masked = if ($null -ne $curNewSet -and $curNewSet.Contains($newNo)) { "+[REDACTED_PRIVATE_KEY]" } else { $pl }
          $newNo++; $remNew--; [void]$outPatch.AppendLine($masked); continue
        } elseif ($pl.StartsWith(" ") -and $remOld -gt 0 -and $remNew -gt 0) {
          $isPemCtx = (($null -ne $curOldSet -and $curOldSet.Contains($oldNo)) -or ($null -ne $curNewSet -and $curNewSet.Contains($newNo)))
          $masked = if ($isPemCtx) { " [REDACTED_PRIVATE_KEY]" } else { $pl }
          $oldNo++; $newNo++; $remOld--; $remNew--; [void]$outPatch.AppendLine($masked); continue
        }
      }
      [void]$outPatch.AppendLine($pl)
    }
    return $outPatch.ToString().TrimEnd("`r", "`n")
  }

  $statText = (Invoke-GitDirect -GitArgs (@($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--relative", "--stat", "-M", $cleanBaseTree, $cleanTargetTree, "--", ".")) -ExtraEnv $envMap).Stdout.Trim()
  $fixStat = ""
  [void]$outSb.AppendLine("## Modified File Stat Manifest")
  [void]$outSb.AppendLine($(if ($statText) { $statText } else { "(no changes)" }))
  if ($effScope -eq "commit" -and $SliceRound -ge 2 -and $cTree -ne $r0Wt) {
    $fixStat = (Invoke-GitDirect -GitArgs (@($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--relative", "--stat", "-M", $cleanR0Wt, $cleanCurrWtSha, "--", ".")) -ExtraEnv $envMap).Stdout.Trim()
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
  )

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
  )
  $lockDiff = (Invoke-GitDirect -GitArgs (@($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--relative", "-U0", $cleanBaseTree, $cleanTargetTree, "--") + $lockSpecs) -ExtraEnv $envMap -AllowNonZero).Stdout
  if ($lockDiff) {
    $redLockDiff = Redact-PatchMidPem $lockDiff $cleanBaseTree $cleanTargetTree
    $secLines = $redLockDiff -split "`r?`n" | Where-Object { $_ -match '^[+-]\s*.*(?:resolved|integrity|git\+|file:|http://)' } | Select-Object -First 15
    if ($secLines) {
      [void]$outSb.AppendLine("`n## Lockfile Integrity & Registry Summary")
      [void]$outSb.AppendLine(($secLines -join "`n"))
    }
  }

  $cumArgs = @($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--relative", "-M", "-U5", $cleanBaseTree, $cleanTargetTree, "--", ".") + $noiseExcludes
  $cumDiff = (Invoke-GitDirect -GitArgs $cumArgs -ExtraEnv $envMap).Stdout
  $cumLineCount = if ([string]::IsNullOrWhiteSpace($cumDiff)) { 0 } else { @($cumDiff -split "`r?`n").Count }

  $prevRound = $SliceRound - 1
  $prevShaPath = Resolve-FullPath ".ai-workflow\snapshots\r$prevRound.sha"
  $usedDelta = $false

  if ($effScope -eq "commit" -and $IsFullCum) {
    $r0Wt = (Read-Utf8 ".ai-workflow\snapshots\r0_wt.sha").Trim()
    $cTree = Resolve-TreeOrEmpty $envMap $SliceCommit
    $cleanCTree = Get-CleanEndpointTree $cTree
    if ($cTree -eq $r0Wt -or $SliceRound -le 1) {
      [void]$outSb.AppendLine("`n## Cumulative Commit + Fix Diff")
      [void]$outSb.AppendLine((Redact-PatchMidPem $cumDiff $cleanBaseTree $cleanTargetTree))
    } else {
      $origDiff = (Invoke-GitDirect -GitArgs (@($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--relative", "-M", "-U5", $cleanBaseTree, $cleanCTree, "--", ".") + $noiseExcludes) -ExtraEnv $envMap).Stdout
      $fixDiff  = (Invoke-GitDirect -GitArgs (@($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--relative", "-M", "-U5", $cleanR0Wt, $cleanCurrWtSha, "--", ".") + $noiseExcludes) -ExtraEnv $envMap).Stdout
      [void]$outSb.AppendLine("`n## Original Commit ($SliceCommit)")
      [void]$outSb.AppendLine((Redact-PatchMidPem $origDiff $cleanBaseTree $cleanCTree))
      [void]$outSb.AppendLine("`n## Applied Fix Delta")
      [void]$outSb.AppendLine((Redact-PatchMidPem $fixDiff $cleanR0Wt $cleanCurrWtSha))
    }
  } elseif (-not $IsFullCum -and $sameScopeAsR1 -and ($cumLineCount -gt 300 -or ($effScope -eq "commit" -and $cTree -ne $r0Wt)) -and (Test-Path -LiteralPath $prevShaPath -PathType Leaf)) {
    $usedDelta = $true
    $deltaFromRaw = if ($effScope -eq "commit" -and $SliceRound -eq 2) { (Read-Utf8 ".ai-workflow\snapshots\r0_wt.sha").Trim() } else { (Read-Utf8 $prevShaPath).Trim() }
    $cleanDeltaFrom = Get-CleanEndpointTree $deltaFromRaw
    $deltaArgs = @($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--relative", "-M", "-U12", $cleanDeltaFrom, $cleanCurrWtSha, "--", ".") + $noiseExcludes
    $deltaDiff = (Invoke-GitDirect -GitArgs $deltaArgs -ExtraEnv $envMap).Stdout
    [void]$outSb.AppendLine("`n## Inter-Round Delta (R$prevRound -> R$SliceRound)")
    [void]$outSb.AppendLine((Redact-PatchMidPem $deltaDiff $cleanDeltaFrom $cleanCurrWtSha))

    $deltaFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $syms = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($dl in ($deltaDiff -split "`r?`n")) {
      if ($dl -match '^\+\+\+\s+(.+)$') {
        $dp = Unquote-DiffHeaderPath $Matches[1] "b/"
        if ($dp -and $dp -ne "/dev/null") { [void]$deltaFiles.Add($dp) }
      }
      if ($syms.Count -lt 6 -and $dl -match '^(?:@@.*@@\s*|[+-]\s*)(?:export|public|private|protected|internal|static|async|function|def|fn|class|interface|module|task)\s+.*?\b([A-Za-z_][A-Za-z0-9_]{3,})\s*(?:\(|<|\{|$)') {
        [void]$syms.Add($Matches[1])
      }
    }
    if ($syms.Count -gt 0) {
      $seenLocs = [System.Collections.Generic.HashSet[string]]::new()
      $extCallers = [System.Collections.Generic.List[string]]::new()
      $intCallers = [System.Collections.Generic.List[string]]::new()
      foreach ($sym in $syms) {
        $grepArgs = @("-c", "core.quotePath=false", "grep", "-n", "-I", "-F", "-e", $sym, $cleanCurrWtSha, "--", ".") + $noiseExcludes
        $gRes = Invoke-GitDirect -GitArgs $grepArgs -ExtraEnv $envMap -AllowNonZero
        if ($gRes.ExitCode -eq 0 -and $gRes.Stdout) {
          foreach ($gl in ($gRes.Stdout -split "`r?`n" | Select-Object -First 16)) {
            if (-not $gl) { continue }
            $cleanGl = $gl -replace "^$([regex]::Escape($cleanCurrWtSha)):", ""
            if ($cleanGl -match '^(([^:]+):(\d+)):') {
              $locKey = $Matches[1]
              $fOnly = $Matches[2]
              if ($seenSecretRel.Contains($fOnly)) { continue }
              $hitLn = 0
              [void][int]::TryParse($Matches[3], [ref]$hitLn)
              if ($seenLocs.Add($locKey)) {
                $renderedHit = if ($hitLn -gt 0 -and (Get-BlobPemLineSet $cleanCurrWtSha $fOnly).Contains($hitLn)) {
                  "${locKey}: [REDACTED_PRIVATE_KEY]"
                } else {
                  Redact-Secrets $cleanGl
                }
                if ($deltaFiles.Contains($fOnly)) { $intCallers.Add($renderedHit) }
                else { $extCallers.Add($renderedHit) }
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
    [void]$outSb.AppendLine((Redact-PatchMidPem $cumDiff $cleanBaseTree $cleanTargetTree))
  }

  $subDiff = ""
  $isAtGitRoot = ($gctx.SubPrefix -eq "")
  if ($gctx.IsRealGit) {
    $subRawArgs = if ($targetTree -eq $currWtSha -and $effScope -ne "commit") {
      @($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--raw", "--no-abbrev", "--no-renames", "--relative", "-z", $cleanBaseTree, "--", ".")
    } else {
      @($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--raw", "--no-abbrev", "--no-renames", "--relative", "-z", $cleanBaseTree, $cleanTargetTree, "--", ".")
    }
    $subRawToks = @((Invoke-GitDirect -GitArgs $subRawArgs -ExtraEnv $envMap -AllowNonZero).Stdout -split "`0")
    $subBlocks = [System.Collections.Generic.List[string]]::new()
    for ($si = 0; $si -lt $subRawToks.Count; ) {
      $sMeta = $subRawToks[$si++]
      if (-not $sMeta) { continue }
      $sPath = if ($si -lt $subRawToks.Count) { $subRawToks[$si++] } else { "" }
      if (-not $sPath -or $seenSecretRel.Contains($sPath) -or (Test-IsSecretFileName ([System.IO.Path]::GetFileName($sPath)))) { continue }
      $smParts = $sMeta.TrimStart(':') -split '\s+'
      if ($smParts.Count -lt 5) { continue }
      $mOld = $smParts[0]; $mNew = $smParts[1]; $shOld = $smParts[2]; $shNew = $smParts[3]
      if ($mOld -ne "160000" -and $mNew -ne "160000") { continue }
      $effNewSub = $shNew
      if ($mNew -eq "160000" -and $shNew -match '^0+$') {
        $subFullDir = Resolve-FullPath $sPath
        $subHeadRes = if ($subFullDir -and (Test-Path -LiteralPath $subFullDir -PathType Container)) {
          Invoke-GitDirect -GitArgs @("-C", $subFullDir, "rev-parse", "--verify", "HEAD") -AllowNonZero
        } else { $null }
        $effNewSub = if ($subHeadRes -and $subHeadRes.ExitCode -eq 0 -and $subHeadRes.Stdout.Trim()) { $subHeadRes.Stdout.Trim() } else { $shOld }
        if ($subFullDir -and (Test-Path -LiteralPath $subFullDir -PathType Container)) {
          $subPorc = Invoke-GitDirect -GitArgs @("-C", $subFullDir, "status", "--porcelain") -AllowNonZero
          if ($subPorc.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($subPorc.Stdout)) {
            $effNewSub = "$effNewSub-dirty"
          }
        }
      }
      if ($mOld -eq "160000" -and $mNew -eq "160000" -and $effNewSub -eq $shOld) { continue }
      $blk = [System.Text.StringBuilder]::new()
      [void]$blk.AppendLine("diff --git a/$sPath b/$sPath")
      if ($mOld -eq "160000") { [void]$blk.AppendLine("-Subproject commit $shOld") }
      if ($mNew -eq "160000") { [void]$blk.AppendLine("+Subproject commit $effNewSub") }
      $subBlocks.Add($blk.ToString().TrimEnd("`r", "`n"))
    }
    if ($subBlocks.Count -gt 0) {
      $subDiff = ($subBlocks -join "`n")
      [void]$outSb.AppendLine("`n## Submodule Diff")
      [void]$outSb.AppendLine((Redact-Secrets $subDiff))
    }
  }

  $dest = if ($DestPath) { $DestPath } else { ".ai-workflow\DIFF_SLICE.md" }
  $destFull = Assert-ArtifactOutPath -FullOutPath (Resolve-FullPath $dest)
  Write-Utf8NoBom $destFull $outSb.ToString()
  $noChanges = ([string]::IsNullOrWhiteSpace($statText) -and [string]::IsNullOrWhiteSpace($fixStat) -and [string]::IsNullOrWhiteSpace($subDiff))
  $filteredNames = @((Invoke-GitDirect -GitArgs (@($diffBaseCfg) + @("diff", "--no-ext-diff", "--no-textconv", "--relative", "--name-only", $cleanBaseTree, $cleanTargetTree, "--", ".") + $noiseExcludes) -ExtraEnv $envMap -AllowNonZero).Stdout -split "`r?`n" | Where-Object { $_ })
  $hasBinaryPatch = ($cumDiff -match '(?m)^Binary files ')
  $allFilesComplete = ($isAtGitRoot -and $baseTree -eq $EMPTY_TREE_SHA -and $targetTree -eq $currWtSha -and -not $usedDelta -and -not $hasBinaryPatch -and [string]::IsNullOrEmpty($lockDiff) -and $seenSecretRel.Count -eq 0 -and [string]::IsNullOrEmpty($subDiff) -and $treeNameList.Count -gt 0 -and $treeNameList.Count -eq $filteredNames.Count)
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
  $destFullPack = Resolve-FullPath $DestPath
  if (-not (Test-IsOutsideDir $destFullPack $ProjectDir)) {
    [void](Ensure-WorkflowInit)
  }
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
    [void]$sb.AppendLine((Redact-Secrets $HeaderText.Trim()))
    [void]$sb.AppendLine("")
  }

  $specFull = ""
  if (-not [string]::IsNullOrWhiteSpace($SpecPath)) {
    $specFull = Resolve-FullPath $SpecPath
    if ([string]::IsNullOrWhiteSpace($specFull) -or -not (Test-Path -LiteralPath $specFull -PathType Leaf)) {
      throw "SpecFile not found: '$SpecPath'"
    }
    if (Test-IsSecretFileName ([System.IO.Path]::GetFileName($specFull))) {
      throw "Refusing to pack secret file as SpecFile: '$SpecPath'"
    }
  }
  if (-not [string]::IsNullOrWhiteSpace($specFull)) {
    $rawSpec = Redact-Secrets (Read-Utf8 $specFull)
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
          if ($firstHdr -match "(?i)^##\s+Milestone\s+$([regex]::Escape($MilestoneId))\b") {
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
        throw "Milestone '$MilestoneId' not found in '$SpecPath'."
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
    $rebFull = Resolve-FullPath ".ai-workflow\GEMINI_REBUTTAL.md"
    $diffFull = Resolve-FullPath ".ai-workflow\DIFF_SLICE.md"
    if ($rebFull -and (Test-Path -LiteralPath $rebFull -PathType Leaf)) {
      $rebTime = (Get-Item -LiteralPath $rebFull).LastWriteTimeUtc
      $isFreshReb = $true
      foreach ($refCand in @($diffFull, (Resolve-FullPath $TailPath))) {
        if ($refCand -and (Test-Path -LiteralPath $refCand -PathType Leaf)) {
          if ($rebTime -lt (Get-Item -LiteralPath $refCand).LastWriteTimeUtc) { $isFreshReb = $false; break }
        }
      }
      if ($isFreshReb) { $autoExtras.Add(".ai-workflow\GEMINI_REBUTTAL.md") }
    }
    if ($diffFull -and (Test-Path -LiteralPath $diffFull -PathType Leaf)) {
      $autoExtras.Add(".ai-workflow\DIFF_SLICE.md")
    }
  }

  $packedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  if ($specFull) { [void]$packedSet.Add($specFull) }
  $tailFull = ""
  if (-not [string]::IsNullOrWhiteSpace($TailPath)) {
    $tailFull = Resolve-FullPath $TailPath
    if ([string]::IsNullOrWhiteSpace($tailFull) -or -not (Test-Path -LiteralPath $tailFull -PathType Leaf)) {
      throw "TailFile not found: '$TailPath'"
    }
    if (Test-IsSecretFileName ([System.IO.Path]::GetFileName($tailFull))) {
      throw "Refusing to pack secret file as TailFile: '$TailPath'"
    }
  }

  foreach ($ef in $autoExtras) {
    $efFull = Resolve-FullPath $ef
    if (-not $efFull -or -not (Test-Path -LiteralPath $efFull -PathType Leaf)) { continue }
    if (Test-IsSecretFileName ([System.IO.Path]::GetFileName($efFull))) {
      throw "Refusing to pack secret file in ExtraFiles: '$ef'"
    }
    if ($efFull -ne $tailFull -and $packedSet.Add($efFull)) {
      $efContent = (Redact-Secrets (Read-Utf8 $efFull)).Trim()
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
    [void]$sb.AppendLine((Redact-Secrets (Read-Utf8 $tailFull)).Trim())
    [void]$sb.AppendLine("")
  }

  $dest = if ($DestPath) { $DestPath } else { ".ai-workflow\PROMPT_PACK.md" }
  $destCanonPack = Assert-ArtifactOutPath -FullOutPath (Resolve-FullPath $dest) -IsTempMode $ZeroTouchTemp.IsPresent
  Write-Utf8NoBom $destCanonPack $sb.ToString()
  return [pscustomobject]@{
    OutPath = $destCanonPack
    Bytes   = [System.Text.Encoding]::UTF8.GetByteCount($sb.ToString())
  }
}

function Assert-ValidCallerExtras([string[]]$CallerExtras) {
  $optTargetSlice = Resolve-FullPath ".ai-workflow\TARGET_SLICE.md"
  foreach ($explicitEf in $CallerExtras) {
    if (-not [string]::IsNullOrWhiteSpace($explicitEf)) {
      $efChk = Resolve-FullPath $explicitEf
      if ($optTargetSlice -and $efChk -and $efChk.Equals($optTargetSlice, [System.StringComparison]::OrdinalIgnoreCase)) {
        continue
      }
      if ([string]::IsNullOrWhiteSpace($efChk) -or -not (Test-Path -LiteralPath $efChk -PathType Leaf)) {
        throw "ExtraFile not found: '$explicitEf'"
      }
    }
  }
}

function Merge-HeaderAndValidateExtras {
  Assert-ValidCallerExtras $ExtraFiles
  $combHdr = $Header
  $pTxt = if (-not [string]::IsNullOrWhiteSpace($Prompt)) { $Prompt } elseif (-not [string]::IsNullOrWhiteSpace($PromptFile)) { Resolve-UserPromptText } else { "" }
  if ($pTxt) {
    $combHdr = if ($combHdr) { "$combHdr`n`n$pTxt" } else { $pTxt }
  }
  return $combHdr
}

function Resolve-OrAutoPackInput([string]$DefaultPackPath) {
  $hasPackOpts = ($Preset -ne "none" -or -not [string]::IsNullOrWhiteSpace($Header) -or -not [string]::IsNullOrWhiteSpace($SpecFile) -or @($ExtraFiles).Count -gt 0 -or -not [string]::IsNullOrWhiteSpace($TailFile) -or -not [string]::IsNullOrWhiteSpace($Prompt) -or -not [string]::IsNullOrWhiteSpace($PromptFile))
  if (-not [string]::IsNullOrWhiteSpace($InFile)) {
    if ($hasPackOpts) {
      throw "-InFile cannot be combined with packing flags (-Preset, -Header, -SpecFile, -ExtraFiles, -TailFile, -Prompt, -PromptFile)."
    }
    return $InFile
  }
  if ($hasPackOpts) {
    $combHdr = Merge-HeaderAndValidateExtras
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

  if ($IsTempMode) {
    $projNorm = $ProjectDir.TrimEnd('\', '/')
    $tempNorm = ([System.IO.Path]::GetFullPath($env:TEMP)).TrimEnd('\', '/')
    if ($tempNorm.Equals($projNorm, [System.StringComparison]::OrdinalIgnoreCase) -or $tempNorm.StartsWith("$projNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
      throw "TEMP directory '$tempNorm' resides inside ProjectDir under ZeroTouchTemp mode."
    }
  }

  if (-not $IsTempMode) { [void](Ensure-WorkflowInit) }
  $outFull = if ($OutputPath) { Resolve-FullPath $OutputPath } elseif ($IsTempMode) { Join-Path $env:TEMP "claude-out-$PID-$([guid]::NewGuid().ToString('N')).md" } else { Resolve-FullPath ".ai-workflow\CLAUDE_OUT.md" }
  $outFull = Assert-ArtifactOutPath -FullOutPath $outFull -IsTempMode $IsTempMode
  $outParentCl = [System.IO.Path]::GetDirectoryName($outFull)
  if ($outParentCl -and -not (Test-Path -LiteralPath $outParentCl)) { [void][System.IO.Directory]::CreateDirectory($outParentCl) }
  Assert-NoPathAlias -InputPath $inFull -OutputPaths @($outFull)
  $stageOut = "$outFull.tmp.$PID.$([guid]::NewGuid().ToString('N').Substring(0,8))"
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
    $proc = Start-CmdProcess -ExePath $claudeExe -CliArgs ($flags -join " ") -InputPath $inFull -StdoutPath $stageOut -StderrPath $errFull -WorkDir $workDir
    Wait-ProcessBounded -ProcObj $proc -Label "claude"
    if ($proc.ExitCode -ne 0) {
      throw (Format-CliError -ToolName "claude" -ExitCode $proc.ExitCode -ErrFile $errFull -OutFile $stageOut)
    }
    $text = [System.IO.File]::ReadAllText($stageOut, $u8)
    Move-Item -LiteralPath $stageOut -Destination $outFull -Force
    return [pscustomobject]@{ Profile = $effProf; OutPath = $outFull; Content = $text }
  } finally {
    Stop-ProcessSafe $proc
    Remove-Item -LiteralPath $stageOut -Force -ErrorAction SilentlyContinue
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
  $outFull = Assert-ArtifactOutPath -FullOutPath $outFull
  Assert-NoPathAlias -InputPath $inFull -OutputPaths @($outFull)
  $outDir = [System.IO.Path]::GetDirectoryName($outFull)
  if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { [void][System.IO.Directory]::CreateDirectory($outDir) }
  $stageOut = "$outFull.tmp.$PID.$([guid]::NewGuid().ToString('N').Substring(0,8))"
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
    $flags.Add("--output-schema `"$(Escape-CmdPath $sf)`"")
  }
  $flags.Add("-o `"$(Escape-CmdPath $stageOut)`"")
  $flags.Add("-")

  $proc = $null
  try {
    $proc = Start-CmdProcess -ExePath $codexExe -CliArgs ($flags -join " ") -InputPath $inFull -StdoutPath $stdoutLog -StderrPath $errFull -WorkDir $ProjectDir
    Wait-ProcessBounded -ProcObj $proc -Label "codex"
    if ($proc.ExitCode -ne 0) {
      throw (Format-CliError -ToolName "codex" -ExitCode $proc.ExitCode -ErrFile $errFull -OutFile $stdoutLog)
    }
    if (-not (Test-Path -LiteralPath $stageOut -PathType Leaf)) {
      throw "codex exited 0 without producing output file."
    }
    Move-Item -LiteralPath $stageOut -Destination $outFull -Force
    return [pscustomobject]@{ OutPath = $outFull; Content = (Read-Utf8 $outFull) }
  } finally {
    Stop-ProcessSafe $proc
    Remove-Item -LiteralPath $stageOut -Force -ErrorAction SilentlyContinue
  }
}

function Invoke-AgyCli([string]$InputPath, [string]$OutputPath, [string]$ExecMode, [string]$ExecEffort, [string]$ExecModel, [string]$ExecSchema) {
  [void](Ensure-WorkflowInit)
  $inFull = Resolve-FullPath $InputPath
  if ([string]::IsNullOrWhiteSpace($inFull) -or -not (Test-Path -LiteralPath $inFull -PathType Leaf)) {
    throw "Input file not found: '$InputPath'"
  }
  $inContent = Read-Utf8 $inFull
  if ([string]::IsNullOrWhiteSpace($inContent)) {
    throw "Refusing to invoke agy with empty/whitespace stdin (prevents interactive TUI hang)."
  }
  $defaultDest = if ($ExecMode -eq "write") { ".ai-workflow\AGY_WORKER_OUT.md" } else { ".ai-workflow\AGY_OUT.json" }
  $outFull = if ($OutputPath) { Resolve-FullPath $OutputPath } else { Resolve-FullPath $defaultDest }
  if ([string]::IsNullOrWhiteSpace($outFull)) { throw "Invalid OutputPath: '$OutputPath'" }
  $outFull = Assert-ArtifactOutPath -FullOutPath $outFull
  Assert-NoPathAlias -InputPath $inFull -OutputPaths @($outFull)
  $outParent = [System.IO.Path]::GetDirectoryName($outFull)
  if ($outParent -and -not (Test-Path -LiteralPath $outParent)) { [void][System.IO.Directory]::CreateDirectory($outParent) }
  $stageOut = "$outFull.tmp.$PID.$([guid]::NewGuid().ToString('N').Substring(0,8))"
  $rawJson = Resolve-FullPath ".ai-workflow\logs\agy-raw-$PID-$([guid]::NewGuid().ToString('N').Substring(0,8)).json"
  $errFull = Resolve-FullPath ".ai-workflow\logs\agy.err"
  $sf = ""
  if ($ExecMode -eq "readonly" -or $ExecSchema) {
    $sf = if ($ExecSchema) { Resolve-FullPath $ExecSchema } else { Resolve-FullPath ".ai-workflow\strict-schema.json" }
    if (-not $sf -or -not (Test-Path -LiteralPath $sf -PathType Leaf)) { throw "SchemaFile not found: '$ExecSchema'" }
  }

  Assert-SafeCliToken $ExecModel "Model"
  $agyExe = Resolve-AgyExe
  $cliArgs = if ($ExecMode -eq "write") {
    "--mode auto --disable-slash-commands --effort $ExecEffort --output-format json"
  } else {
    "--mode plan --disable-slash-commands --effort $ExecEffort --output-format json --json-schema `"$(Escape-CmdPath $sf)`""
  }
  if ($ExecModel) { $cliArgs = "--model `"$ExecModel`" $cliArgs" }

  $proc = $null
  try {
    $proc = Start-CmdProcess -ExePath $agyExe -CliArgs $cliArgs -InputPath $inFull -StdoutPath $rawJson -StderrPath $errFull -WorkDir $ProjectDir
    Wait-ProcessBounded -ProcObj $proc -Label "agy"
    if ($proc.ExitCode -ne 0) {
      throw (Format-CliError -ToolName "agy" -ExitCode $proc.ExitCode -ErrFile $errFull -OutFile $rawJson)
    }
    $doc = $null
    try {
      $doc = (Read-Utf8 $rawJson) | ConvertFrom-Json -ErrorAction Stop
    } catch {
      throw (Format-CliError -ToolName "agy (invalid JSON)" -ExitCode 1 -ErrFile $errFull -OutFile $rawJson)
    }
    $docStatus = if ($null -ne $doc -and $doc.PSObject.Properties["status"]) { [string]$doc.status } else { "" }
    if ($docStatus -ne "SUCCESS") {
      throw (Format-CliError -ToolName "agy (status=$docStatus)" -ExitCode 1 -ErrFile $errFull -OutFile $rawJson)
    }
    if ($ExecMode -eq "write") {
      $respText = if ($doc.PSObject.Properties["response"] -and $null -ne $doc.response) { [string]$doc.response } elseif ($doc.PSObject.Properties["result"] -and $null -ne $doc.result) { ($doc.result | ConvertTo-Json -Depth 10 -Compress) } else { (Read-Utf8 $rawJson) }
      [System.IO.File]::WriteAllText($stageOut, $respText, $u8)
      Move-Item -LiteralPath $stageOut -Destination $outFull -Force
      return [pscustomobject]@{ Mode = $ExecMode; OutPath = $outFull; Content = $respText }
    }
    if (-not $doc.PSObject.Properties["structured_output"] -or $null -eq $doc.structured_output) {
      throw "agy response missing structured_output."
    }
    $so = $doc.structured_output
    if (-not $so.PSObject.Properties["ok"] -or -not ($so.ok -is [bool]) -or -not $so.PSObject.Properties["items"] -or $null -eq $so.items -or -not ($so.items -is [System.Array])) {
      throw "agy structured_output violated required {ok:bool, items:array} contract."
    }
    $itemArr = @($so.items)
    if ([bool]$so.ok -ne ($itemArr.Count -eq 0)) {
      throw "agy structured_output returned contradictory ok=$($so.ok) with items.Count=$($itemArr.Count) (ok must equal items.Count == 0)."
    }
    foreach ($itObj in $itemArr) {
      if ($null -eq $itObj -or $itObj -is [string] -or $itObj -is [ValueType] -or $itObj -is [System.Array]) {
        throw "agy structured_output item must be an object."
      }
      $propNames = @($itObj.PSObject.Properties | ForEach-Object { $_.Name })
      if ($propNames.Count -ne 5) {
        throw "agy structured_output item must contain exact keys {id,s,f,w,x}."
      }
      foreach ($reqKey in @("id", "s", "f", "w", "x")) {
        if (-not $itObj.PSObject.Properties[$reqKey] -or -not ($itObj.$reqKey -is [string]) -or [string]::IsNullOrWhiteSpace($itObj.$reqKey)) {
          throw "agy structured_output item missing non-empty string field '$reqKey'."
        }
      }
      if ($itObj.s -cnotin @("P0", "P1", "P2")) {
        throw "agy structured_output item severity '$($itObj.s)' must be P0, P1, or P2."
      }
    }
    $structuredJson = $so | ConvertTo-Json -Depth 10 -Compress
    [System.IO.File]::WriteAllText($stageOut, $structuredJson, $u8)
    Move-Item -LiteralPath $stageOut -Destination $outFull -Force
    return [pscustomobject]@{ Mode = $ExecMode; OutPath = $outFull; Content = $structuredJson }
  } finally {
    Stop-ProcessSafe $proc
    Remove-Item -LiteralPath $rawJson, $stageOut -Force -ErrorAction SilentlyContinue
  }
}

function Invoke-ParallelReviewCli([string]$InputPath, [string]$COutPath, [string]$XOutPath, [string]$ExecProfile, [string]$ExecEffort, [string]$CModel, [string]$XModel, [string]$ExecSchema) {
  $gctx = Ensure-WorkflowInit
  $inFull = Resolve-FullPath $InputPath
  if ([string]::IsNullOrWhiteSpace($inFull) -or -not (Test-Path -LiteralPath $inFull -PathType Leaf)) { throw "Input file not found: '$InputPath'" }

  $effProf = if ($ExecProfile -eq "auto") { "review" } else { $ExecProfile }
  $cOut = if ($COutPath) { Resolve-FullPath $COutPath } else { Resolve-FullPath ".ai-workflow\CLAUDE_REVIEW.md" }
  $xOut = if ($XOutPath) { Resolve-FullPath $XOutPath } else { Resolve-FullPath ".ai-workflow\CODEX_REVIEW.md" }
  $cOut = Assert-ArtifactOutPath -FullOutPath $cOut
  $xOut = Assert-ArtifactOutPath -FullOutPath $xOut
  if ($cOut.Equals($xOut, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "ClaudeOutFile and CodexOutFile must be distinct paths."
  }
  Assert-NoPathAlias -InputPath $inFull -OutputPaths @($cOut, $xOut)
  foreach ($parOut in @($cOut, $xOut)) {
    $parDir = [System.IO.Path]::GetDirectoryName($parOut)
    if ($parDir -and -not (Test-Path -LiteralPath $parDir)) { [void][System.IO.Directory]::CreateDirectory($parDir) }
  }
  $cStage = "$cOut.tmp.$PID.$([guid]::NewGuid().ToString('N').Substring(0,8))"
  $xStage = "$xOut.tmp.$PID.$([guid]::NewGuid().ToString('N').Substring(0,8))"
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
    $xFlags += " --output-schema `"$(Escape-CmdPath $sfPar)`""
  }
  $xFlags += " -o `"$(Escape-CmdPath $xStage)`" -"

  $pClaude = $null
  $pCodex  = $null
  try {
    $swPar = [System.Diagnostics.Stopwatch]::StartNew()
    $limitMs = [long]$TimeoutSec * 1000L
    $pClaude = Start-CmdProcess -ExePath (Resolve-ClaudeExe) -CliArgs $cFlags -InputPath $inFull -StdoutPath $cStage -StderrPath $cErr -WorkDir $cWorkDir
    $pCodex  = Start-CmdProcess -ExePath (Resolve-CodexExe)  -CliArgs $xFlags -InputPath $inFull -StdoutPath $xStdout -StderrPath $xErr -WorkDir $ProjectDir

    foreach ($pairWait in @(@($pClaude, "Parallel Claude"), @($pCodex, "Parallel Codex"))) {
      $pCur = $pairWait[0]; $lblCur = $pairWait[1]
      $remMs = [int][Math]::Max(0L, [Math]::Min([long][int]::MaxValue, ($limitMs - $swPar.ElapsedMilliseconds)))
      if (-not $pCur.HasExited -and ($remMs -le 0 -or -not $pCur.WaitForExit($remMs))) {
        Stop-ProcessSafe $pCur
        Stop-ProcessSafe $pClaude
        Stop-ProcessSafe $pCodex
        throw "$lblCur timed out after ${TimeoutSec}s."
      }
      $pCur.WaitForExit()
    }

    $errs = [System.Collections.Generic.List[string]]::new()
    if ($pClaude.ExitCode -ne 0) { $errs.Add((Format-CliError -ToolName "Parallel Claude" -ExitCode $pClaude.ExitCode -ErrFile $cErr -OutFile $cStage)) }
    if ($pCodex.ExitCode -ne 0)  { $errs.Add((Format-CliError -ToolName "Parallel Codex" -ExitCode $pCodex.ExitCode -ErrFile $xErr -OutFile $xStdout)) }
    if ($errs.Count -gt 0) { throw ($errs -join " ;; ") }
    if (-not (Test-Path -LiteralPath $xStage -PathType Leaf)) { throw "Parallel Codex exited 0 without producing output file." }
    Move-Item -LiteralPath $cStage -Destination $cOut -Force
    Move-Item -LiteralPath $xStage -Destination $xOut -Force
    return [pscustomobject]@{
      ClaudePath    = $cOut
      CodexPath     = $xOut
      ClaudeContent = (Read-Utf8 $cOut)
      CodexContent  = (Read-Utf8 $xOut)
    }
  } finally {
    Stop-ProcessSafe $pClaude
    Stop-ProcessSafe $pCodex
    Remove-Item -LiteralPath $cStage, $xStage -Force -ErrorAction SilentlyContinue
  }
}

try {
switch ($Action) {
  "init" {
    $gctx = Ensure-WorkflowInit
    $snapDir = Resolve-FullPath ".ai-workflow\snapshots"
    if (Test-Path -LiteralPath $snapDir -PathType Container) {
      Get-ChildItem -LiteralPath $snapDir -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^(?:r\d+\.sha|r0_wt\.sha|r1_scope\.txt|r1_base_tree\.sha)$' } |
        Remove-Item -Force -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath (Resolve-FullPath ".ai-workflow\GEMINI_REBUTTAL.md") -Force -ErrorAction SilentlyContinue
    $pinBase = if ($gctx.IsRealGit) { Resolve-TreeOrEmpty $gctx.ExtraEnv "HEAD" } else { New-WarmSnapshot -SnapRound -1 }
    Write-Utf8NoBom ".ai-workflow\snapshots\init_base.sha" "$pinBase`n"
    $cDisp = Resolve-ClaudeExe; if (-not $cDisp) { $cDisp = "NOT_FOUND" }
    $xDisp = Resolve-CodexExe;  if (-not $xDisp) { $xDisp = "NOT_FOUND" }
    $aDisp = Resolve-AgyExe;    if (-not $aDisp) { $aDisp = "NOT_FOUND" }
    Write-Output "INIT_OK realGit=$($gctx.IsRealGit) claude=$cDisp codex=$xDisp agy=$aDisp"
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
    $packDest = if ($OutFile) { $OutFile } else { ".ai-workflow\PROMPT_PACK.md" }
    Assert-ArtifactOutPath -FullOutPath (Resolve-FullPath $packDest) -IsTempMode $ZeroTouchTemp.IsPresent
    $combHdr = Merge-HeaderAndValidateExtras
    $pRes = Invoke-PackPrompt -PresetName $Preset -HeaderText $combHdr -SpecPath $SpecFile -MilestoneId $Milestone -ExtraPaths $ExtraFiles -TailPath $TailFile -DestPath $packDest -IncludeLedger (-not $NoLedger.IsPresent) -UseSchema (-not [string]::IsNullOrWhiteSpace($SchemaFile)) -SchemaPath $SchemaFile
    Write-Output "PACK_OK bytes=$($pRes.Bytes) out=$($pRes.OutPath)"
  }

  "ledger-append" {
    [void](Ensure-WorkflowInit)
    if ([string]::IsNullOrWhiteSpace($FindingId) -or $FindingId -match '[\r\n|]') { throw "Invalid -FindingId: '$FindingId'" }
    $ledgerPath = Resolve-FullPath ".ai-workflow\ISSUES_LEDGER.md"
    Assert-NoReparseUnderRoot -RootDir ($ProjectDir.TrimEnd('\', '/')) -TargetFull $ledgerPath
    $cleanLoc = ((Redact-Secrets $Location) -replace '\r?\n', ' ' -replace '\|', '/').Trim()
    $cleanTrace = (((Redact-Secrets $Trace) -replace '\r?\n', ' ') -replace '\|', '/').Trim()
    $cleanStatus = (((Redact-Secrets $Status) -replace '\r?\n', ' ') -replace '\|', '/').Trim()
    $entryBytes = $u8.GetBytes("R$Round | $FindingId | $Severity | $cleanLoc | $cleanTrace | $cleanStatus`n")
    $fs = $null
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
      try {
        $fs = [System.IO.FileStream]::new($ledgerPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        break
      } catch [System.IO.IOException] {
        if ($attempt -eq 19) { throw }
        Start-Sleep -Milliseconds 50
      }
    }
    try {
      if ($fs.Length -gt 0) {
        [void]$fs.Seek(-1, [System.IO.SeekOrigin]::End)
        $lastByte = $fs.ReadByte()
        [void]$fs.Seek(0, [System.IO.SeekOrigin]::End)
        if ($lastByte -ne 10) {
          $nlByte = $u8.GetBytes("`n")
          $fs.Write($nlByte, 0, $nlByte.Length)
        }
      }
      $fs.Write($entryBytes, 0, $entryBytes.Length)
      $fs.Flush()
    } finally {
      if ($null -ne $fs) { $fs.Dispose() }
    }
    Write-Output "LEDGER_APPENDED $FindingId"
  }

  "verify" {
    if ([string]::IsNullOrWhiteSpace($CommandLine)) {
      throw "-CommandLine is required for verify."
    }
    [void](Ensure-WorkflowInit)
    $vTag = "$PID-$([guid]::NewGuid().ToString('N').Substring(0,8))"
    $rawLog = Resolve-FullPath ".ai-workflow\logs\verify-raw-$vTag.log"
    $errLog = Resolve-FullPath ".ai-workflow\logs\verify-err-$vTag.log"
    $combinedLog = Resolve-FullPath ".ai-workflow\logs\verify-combined.log"

    $runCmd = Resolve-FullPath ".ai-workflow\logs\verify-run-$vTag.cmd"
    $proc = $null
    $outStr = ""
    $errStr = ""
    try {
      Write-Utf8NoBom $runCmd "@echo off`r`n@chcp 65001 >nul`r`n$CommandLine`r`n"
      $vPsi = [System.Diagnostics.ProcessStartInfo]::new()
      $vPsi.FileName = $sysCmdExe
      $vPsi.WorkingDirectory = $ProjectDir
      $vPsi.UseShellExecute = $false
      $vPsi.CreateNoWindow = $true
      $vPsi.Arguments = "/d /s /c `"`"$(Escape-CmdPath $runCmd)`" < NUL > `"$(Escape-CmdPath $rawLog)`" 2> `"$(Escape-CmdPath $errLog)`"`""
      $proc = [System.Diagnostics.Process]::Start($vPsi)
      Wait-ProcessBounded -ProcObj $proc -Label "verify"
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
      $allWarns = @($lines | Where-Object { $_ -match '(?i)\bwarning\b' } | Select-Object -Unique)
      $warns = @($allWarns | Select-Object -First 12)
      $tail = @($lines | Select-Object -Last 6)
      Write-Output "VERIFY_PASS exit=0 totalLines=$($lines.Count) uniqueWarnings=$($allWarns.Count)"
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
    $res = Invoke-AgyCli -InputPath $resolvedIn -OutputPath $OutFile -ExecMode $Mode -ExecEffort $Effort -ExecModel $Model -ExecSchema $SchemaFile
    Write-Output "AGY_OK mode=$($res.Mode) out=$($res.OutPath)"
  }

  "parallel-review" {
    $resolvedIn = Resolve-OrAutoPackInput ".ai-workflow\AUTO_PAR_IN.md"
    $res = Invoke-ParallelReviewCli -InputPath $resolvedIn -COutPath $ClaudeOutFile -XOutPath $CodexOutFile -ExecProfile $Profile -ExecEffort $Effort -CModel $ClaudeModel -XModel $CodexModel -ExecSchema $SchemaFile
    Write-Output "PARALLEL_REVIEW_OK claude=$($res.ClaudePath) codex=$($res.CodexPath)"
  }

  "spec-claude" {
    if ($Profile -eq "write") { throw "spec-claude is strictly read-only and forbids -Profile write." }
    Assert-ValidCallerExtras $ExtraFiles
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
    Assert-ValidCallerExtras $ExtraFiles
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
    Assert-ValidCallerExtras $ExtraFiles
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
    Assert-ValidCallerExtras $ExtraFiles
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
    Assert-ValidCallerExtras $ExtraFiles
    $effPreset = if ($Preset -eq "none") { "agy-review" } else { $Preset }
    $hasTargetContext = ($effPreset -eq "optimize" -or ($Targets -and @($Targets).Count -gt 0))
    if ($hasTargetContext) { [void](Invoke-MapWorkspace -TargetList $Targets) }
    $sRes = Invoke-SliceDiff -SliceRound $Round -SliceScope $Scope -SliceBase $Base -SliceCommit $Commit -IsFullCum $FullCumulative.IsPresent -DestPath ".ai-workflow\DIFF_SLICE.md"
    if ($Round -le 1 -and $sRes.NoChanges -and -not $hasTargetContext -and $effPreset -ne "signoff") {
      Write-Output "NO_CHANGES scope=$($sRes.Scope)"
      break
    }
    $extras = if ($hasTargetContext) { @(".ai-workflow\REPO_MAP.md", ".ai-workflow\TARGET_SLICE.md") + @($ExtraFiles) } else { @($ExtraFiles) }
    $tmpPrompt = ".ai-workflow\logs\agy-in-$PID-$([guid]::NewGuid().ToString('N').Substring(0,8)).md"
    try {
      $pRes = Invoke-PackPrompt -PresetName $effPreset -HeaderText $Header -SpecPath $SpecFile -MilestoneId $Milestone -ExtraPaths $extras -TailPath $sRes.OutPath -DestPath $tmpPrompt -UseSchema $true -SchemaPath $SchemaFile
      $dest = if ($OutFile) { $OutFile } else { ".ai-workflow\AGY_OUT.json" }
      $aRes = Invoke-AgyCli -InputPath $pRes.OutPath -OutputPath $dest -ExecMode "readonly" -ExecEffort $Effort -ExecModel $Model -ExecSchema $SchemaFile
      Write-Output "AUDIT_META scope=$($sRes.Scope) out=$($aRes.OutPath)"
      Write-Output $aRes.Content
    } finally {
      Remove-Item -LiteralPath (Resolve-FullPath $tmpPrompt) -Force -ErrorAction SilentlyContinue
    }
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

    $waveLock = Enter-WaveLock
    try {
      $gitTopRaw = (Invoke-GitDirect -GitArgs @("rev-parse", "--show-toplevel")).Stdout.Trim()
      $gitTop = [System.IO.Path]::GetFullPath(($gitTopRaw -replace '/', '\'))
      $subPrefix = ""
      $gitTopNorm = $gitTop.TrimEnd('\', '/')
      if ($ProjectDir.Length -gt $gitTopNorm.Length -and $ProjectDir.StartsWith("$gitTopNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
        $subPrefix = ($ProjectDir.Substring($gitTopNorm.Length + 1) -replace '\\', '/').Trim('/')
      }
      $wtDir = Resolve-FullPath ".ai-workflow\wt\$WaveTask"
      if (Test-Path -LiteralPath $wtDir) {
        if (-not $Force) {
          throw "Wave worktree '$WaveTask' already exists at '$wtDir' (pass -Force to discard and recreate)."
        }
        [void](Invoke-GitDirect -GitArgs @("worktree", "remove", "--force", $wtDir) -AllowNonZero)
        Remove-Item -LiteralPath $wtDir -Recurse -Force -ErrorAction SilentlyContinue
      }
      $treeSha = New-WarmSnapshot -SnapRound -1
      $baseCommit = (Invoke-GitDirect -GitArgs @("-c", "user.name=ai-flow", "-c", "user.email=ai-flow@local", "commit-tree", $treeSha, "-m", "ai-wave-base-$WaveTask")).Stdout.Trim()
      [void](Invoke-GitDirect -GitArgs @("worktree", "add", "--detach", $wtDir, $baseCommit))
      Write-Utf8NoBom ".ai-workflow\snapshots\wave_$WaveTask.base" "$baseCommit`n"
      $wtOutDir = if ($subPrefix) { [System.IO.Path]::GetFullPath((Join-Path $wtDir ($subPrefix -replace '/', '\'))) } else { $wtDir }
      Write-Output $wtOutDir
    } finally {
      if ($null -ne $waveLock) { $waveLock.Dispose() }
    }
  }

  "wave-merge" {
    $gctx = Ensure-WorkflowInit
    if ([string]::IsNullOrWhiteSpace($WaveTask) -or $WaveTask -notmatch '^[A-Za-z0-9._-]+$' -or $WaveTask -in @(".", "..")) { throw "Invalid -WaveTask identifier: '$WaveTask'" }

    $waveLock = Enter-WaveLock
    try {
      $wtDir = Resolve-FullPath ".ai-workflow\wt\$WaveTask"
      $baseFile = Resolve-FullPath ".ai-workflow\snapshots\wave_$WaveTask.base"
      $baseCommit = (Read-Utf8 $baseFile).Trim()
      if (-not (Test-Path -LiteralPath $wtDir) -or -not $baseCommit) { throw "Worktree state missing for $WaveTask." }

      $gitTopRaw = (Invoke-GitDirect -GitArgs @("rev-parse", "--show-toplevel")).Stdout.Trim()
      $gitTop = [System.IO.Path]::GetFullPath(($gitTopRaw -replace '/', '\'))
      $subPrefix = ""
      $gitTopNorm = $gitTop.TrimEnd('\', '/')
      $wtNorm = ([System.IO.Path]::GetFullPath($wtDir)).TrimEnd('\', '/')
      if ($ProjectDir.Length -gt $gitTopNorm.Length -and $ProjectDir.StartsWith("$gitTopNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
        $subPrefix = ($ProjectDir.Substring($gitTopNorm.Length + 1) -replace '\\', '/').Trim('/')
      }

      if (-not $OwnedFiles -or @($OwnedFiles).Count -eq 0) {
        throw "-OwnedFiles is required for wave-merge (explicit relative file or directory paths)."
      }
      $normOwned = [System.Collections.Generic.List[string]]::new()
      foreach ($rawOwn in $OwnedFiles) {
        $cleanOwn = (($rawOwn -replace '\\', '/') -replace '^(?:\./)+', '').Trim('/')
        if ($cleanOwn -eq "" -or $cleanOwn -eq "." -or $cleanOwn -eq "*" -or $cleanOwn -match '(^|/)\.\.(/|$)') {
          throw "Wildcard, root, or parent-traversal OwnedFiles entry '$rawOwn' is forbidden in wave-merge."
        }
        $fullOwn = if ($subPrefix -and -not $cleanOwn.StartsWith("$subPrefix/", [System.StringComparison]::OrdinalIgnoreCase)) { "$subPrefix/$cleanOwn" } else { $cleanOwn }
        $normOwned.Add($fullOwn)
      }

      $ns = @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "diff", "--no-ext-diff", "--name-status", $baseCommit) -WorkDir $wtDir).Stdout -split "`r?`n" | Where-Object { $_.Trim() })
      $untracked = @((Invoke-GitDirect -GitArgs @("-c", "core.quotePath=false", "ls-files", "--others", "--exclude-standard") -WorkDir $wtDir).Stdout -split "`r?`n" | Where-Object { $_.Trim() })

      $writes = [System.Collections.Generic.List[string]]::new()
      $deletes = [System.Collections.Generic.List[string]]::new()

      foreach ($line in $ns) {
        $parts = $line -split "`t"
        $code = $parts[0].Trim()
        if ($code -like "R*" -and $parts.Count -ge 3) {
          $deletes.Add(($parts[1] -replace '\\', '/'))
          $writes.Add(($parts[2] -replace '\\', '/'))
        } elseif ($code -like "C*" -and $parts.Count -ge 3) {
          $writes.Add(($parts[2] -replace '\\', '/'))
        } elseif ($code -eq "D" -and $parts.Count -ge 2) {
          $deletes.Add(($parts[1] -replace '\\', '/'))
        } elseif ($parts.Count -ge 2) {
          $writes.Add(($parts[1] -replace '\\', '/'))
        }
      }
      foreach ($u in $untracked) { $writes.Add(($u -replace '\\', '/')) }

      $allTouched = @(@($writes) + @($deletes) | Select-Object -Unique)
      foreach ($touched in $allTouched) {
        if ($touched -match '(^|/)\.\.(/|$)') {
          throw "Wave '$WaveTask' path '$touched' contains parent traversal."
        }
        $leafTouched = [System.IO.Path]::GetFileName($touched)
        if ((Test-IsSecretFileName $leafTouched) -or $touched -match '(?i)(^|/)\.ai-workflow(/|$)') {
          throw "Wave '$WaveTask' attempted to merge forbidden secret or workflow artifact '$touched'. Worktree preserved at '$wtDir'."
        }
        $allowed = $false
        foreach ($own in $normOwned) {
          if ($touched.Equals($own, [System.StringComparison]::OrdinalIgnoreCase) -or $touched.StartsWith("$own/", [System.StringComparison]::OrdinalIgnoreCase)) { $allowed = $true; break }
        }
        if (-not $allowed) {
          throw "Wave '$WaveTask' modified '$touched' outside declared OwnedFiles ($($normOwned -join ', ')). Worktree preserved at '$wtDir' for inspection."
        }
        $dstProbe = [System.IO.Path]::GetFullPath((Join-Path $gitTop ($touched -replace '/', '\')))
        Assert-NoReparseUnderRoot -RootDir $gitTopNorm -TargetFull $dstProbe

        # Direct blob-level conflict guard against $baseCommit (catches both tracked AND gitignored files created/modified in main workspace)
        $baseBlobRes = Invoke-GitDirect -GitArgs @("rev-parse", "--verify", "${baseCommit}:$touched") -WorkDir $gitTop -AllowNonZero
        $existedAtInit = ($baseBlobRes.ExitCode -eq 0)
        $existsNow = (Test-Path -LiteralPath $dstProbe -PathType Leaf)
        $dirExistsNow = (Test-Path -LiteralPath $dstProbe -PathType Container)
        if ($dirExistsNow) {
          throw "Wave merge conflict: destination '$touched' is a directory in main workspace. Worktree preserved at '$wtDir'."
        }
        if ($existedAtInit -ne $existsNow) {
          throw "Wave merge conflict: main workspace created or deleted '$touched' after wave-init '$WaveTask'. Worktree preserved at '$wtDir'."
        }
        if ($existedAtInit -and $existsNow) {
          # Filter-aware Git blob hash (matches git add's exact autocrlf/eol/clean normalization)
          $diskSha = (Invoke-GitDirect -GitArgs @("-c", "core.safecrlf=false", "hash-object", "--path=$touched", "--", $dstProbe) -WorkDir $gitTop).Stdout.Trim().ToLowerInvariant()
          if ($diskSha -ne $baseBlobRes.Stdout.Trim().ToLowerInvariant()) {
            throw "Wave merge conflict: main workspace modified '$touched' after wave-init '$WaveTask'. Worktree preserved at '$wtDir'."
          }
        }
      }

      # Preflight all write sources (including full ancestor reparse check) before mutating main workspace
      $uniqueWrites = @($writes | Select-Object -Unique)
      foreach ($wRel in $uniqueWrites) {
        $srcFile = [System.IO.Path]::GetFullPath((Join-Path $wtDir ($wRel -replace '/', '\')))
        Assert-NoReparseUnderRoot -RootDir $wtNorm -TargetFull $srcFile
        if (-not (Test-Path -LiteralPath $srcFile -PathType Leaf)) {
          throw "Wave '$WaveTask' write source is missing or not a regular file: '$wRel'"
        }
      }

      # Transactional apply with rollback backup (preserves backup folder if any restore fails)
      $bakRoot = Resolve-FullPath ".ai-workflow\snapshots\wave_bak_${WaveTask}_$PID"
      $rollbackEntries = [System.Collections.Generic.List[pscustomobject]]::new()
      $restoreFailed = $false
      try {
        [void][System.IO.Directory]::CreateDirectory($bakRoot)
        $idxBak = 0
        foreach ($touched in $allTouched) {
          $idxBak++
          $dstFile = [System.IO.Path]::GetFullPath((Join-Path $gitTop ($touched -replace '/', '\')))
          if (Test-Path -LiteralPath $dstFile -PathType Leaf) {
            $bakFile = Join-Path $bakRoot "f_$idxBak.bak"
            Copy-Item -LiteralPath $dstFile -Destination $bakFile -Force
            $rollbackEntries.Add([pscustomobject]@{ Dst = $dstFile; HadOrig = $true; Bak = $bakFile })
          } else {
            $rollbackEntries.Add([pscustomobject]@{ Dst = $dstFile; HadOrig = $false; Bak = "" })
          }
        }

        foreach ($delRel in $deletes) {
          if ($uniqueWrites -contains $delRel) { continue }
          $targetDel = [System.IO.Path]::GetFullPath((Join-Path $gitTop ($delRel -replace '/', '\')))
          Assert-NoReparseUnderRoot -RootDir $gitTopNorm -TargetFull $targetDel
          if (Test-Path -LiteralPath $targetDel -PathType Leaf) {
            Remove-Item -LiteralPath $targetDel -Force
          }
        }
        foreach ($wRel in $uniqueWrites) {
          $srcFile = [System.IO.Path]::GetFullPath((Join-Path $wtDir ($wRel -replace '/', '\')))
          $dstFile = [System.IO.Path]::GetFullPath((Join-Path $gitTop ($wRel -replace '/', '\')))
          Assert-NoReparseUnderRoot -RootDir $wtNorm -TargetFull $srcFile
          Assert-NoReparseUnderRoot -RootDir $gitTopNorm -TargetFull $dstFile
          $dstParent = [System.IO.Path]::GetDirectoryName($dstFile)
          if ($dstParent -and -not (Test-Path -LiteralPath $dstParent)) {
            [void][System.IO.Directory]::CreateDirectory($dstParent)
          }
          Copy-Item -LiteralPath $srcFile -Destination $dstFile -Force
        }
      } catch {
        $origErr = $_
        for ($rIdx = $rollbackEntries.Count - 1; $rIdx -ge 0; $rIdx--) {
          $rb = $rollbackEntries[$rIdx]
          try {
            Assert-NoReparseUnderRoot -RootDir $gitTopNorm -TargetFull $rb.Dst
            if ($rb.HadOrig -and (Test-Path -LiteralPath $rb.Bak -PathType Leaf)) {
              $pDir = [System.IO.Path]::GetDirectoryName($rb.Dst)
              if ($pDir -and -not (Test-Path -LiteralPath $pDir)) { [void][System.IO.Directory]::CreateDirectory($pDir) }
              Copy-Item -LiteralPath $rb.Bak -Destination $rb.Dst -Force
            } elseif (-not $rb.HadOrig -and (Test-Path -LiteralPath $rb.Dst -PathType Leaf)) {
              Remove-Item -LiteralPath $rb.Dst -Force
            }
          } catch {
            $restoreFailed = $true
          }
        }
        if ($restoreFailed) {
          throw "Wave merge failed ($($origErr.Exception.Message)) AND rollback encountered an error; recovery backups preserved at '$bakRoot'."
        }
        throw
      } finally {
        if (-not $restoreFailed) {
          Remove-Item -LiteralPath $bakRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
      }

      [void](Invoke-GitDirect -GitArgs @("worktree", "remove", "--force", $wtDir) -AllowNonZero)
      Remove-Item -LiteralPath $wtDir -Recurse -Force -ErrorAction SilentlyContinue
      Remove-Item -LiteralPath $baseFile -Force -ErrorAction SilentlyContinue
      Write-Output "WAVE_MERGED task=$WaveTask files=$($allTouched.Count)"
    } finally {
      if ($null -ne $waveLock) { $waveLock.Dispose() }
    }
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
        $nodeExe = Resolve-SafeBinary -ExplicitPaths @("$env:ProgramFiles\nodejs\node.exe") -CommandNames @("node.exe", "node") -ExtraForbidDir $WebRepo
        if ([string]::IsNullOrWhiteSpace($nodeExe)) { throw "Required external tool 'node.exe' was not found outside workspace/WebRepo." }
        $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
        try {
          $nodeOut = & $nodeExe --check $jsFile 2>&1
          $nodeExit = $LASTEXITCODE
        } finally { $ErrorActionPreference = $prevEap }
        if ($nodeExit -ne 0) { throw "node --check failed on ${jsFile}: $($nodeOut -join ' ')" }
      }
    }
    foreach ($svgPath in $svgs) {
      $svgRaw = [System.IO.File]::ReadAllText($svgPath, $u8)
      if ($svgRaw -match '(?i)<(?:script|foreignObject)\b' -or $svgRaw -match '(?i)\bon[a-z]+\s*=') { throw "Forbidden tag or event attribute in $svgPath" }
      $xmlDoc = [xml]::new()
      $xmlDoc.LoadXml($svgRaw)
      if ($null -eq $xmlDoc.DocumentElement -or $xmlDoc.DocumentElement.LocalName -ne "svg") {
        throw "Root element is not <svg> in $svgPath"
      }
      if (-not $xmlDoc.DocumentElement.GetAttribute("viewBox") -or -not $xmlDoc.DocumentElement.GetAttribute("width") -or -not $xmlDoc.DocumentElement.GetAttribute("height")) {
        throw "Missing viewBox/width/height attributes in $svgPath"
      }
    }

    if ($Remove -and $expectedNames.Contains($Remove)) {
      throw "Cannot pass -Remove '$Remove' while skill folder still exists in repository."
    }
    foreach ($reqHelper in @("ai-flow.ps1", "ai-flow-lib.ps1", "ai-flow-fallback.md")) {
      if (-not (Test-Path -LiteralPath (Join-Path $repoRoot "scripts\$reqHelper") -PathType Leaf)) {
        throw "Missing required helper in repository: scripts\$reqHelper"
      }
    }

    # 2. Stage & atomically swap each managed skill subfolder with exclusive lock & backup-and-rollback safety
    $agyDest = Join-Path $env:USERPROFILE ".gemini\config\skills"
    $cfgRoot = Join-Path $env:USERPROFILE ".gemini\config"
    $claudeDest = Join-Path $env:USERPROFILE ".claude\skills"
    $agentsDest = Join-Path $env:USERPROFILE ".agents\skills"

    [void][System.IO.Directory]::CreateDirectory($cfgRoot)
    [void][System.IO.Directory]::CreateDirectory($agyDest)
    [void][System.IO.Directory]::CreateDirectory($claudeDest)

    $syncLockPath = Join-Path (Resolve-CanonicalFsPath $cfgRoot) ".sync-skills.lock"
    $syncLock = $null
    for ($sTry = 0; $sTry -lt 150; $sTry++) {
      try {
        $syncLock = [System.IO.FileStream]::new($syncLockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        break
      } catch [System.IO.IOException] {
        if ($sTry -eq 149) { throw "Timed out acquiring exclusive sync-skills lock '$syncLockPath'." }
        Start-Sleep -Milliseconds 100
      }
    }

    $txBackups = [System.Collections.Generic.List[pscustomobject]]::new()
    $txRestoreFailed = $false

    function Swap-SkillDirTx([string]$SrcDir, [string]$DestRoot, [string]$SkillName) {
      $dstSub = Join-Path $DestRoot $SkillName
      $stg = Join-Path $DestRoot ".$SkillName.staging-$PID"
      $bak = Join-Path $DestRoot ".$SkillName.bak-$PID"
      try {
        if (Test-Path -LiteralPath $stg) { Remove-Item -LiteralPath $stg -Recurse -Force }
        if (Test-Path -LiteralPath $bak) { Remove-Item -LiteralPath $bak -Recurse -Force }
        Copy-Item -LiteralPath $SrcDir -Destination $stg -Recurse -Force
        $strayGit = Join-Path $stg ".git"
        if (Test-Path -LiteralPath $strayGit) { Remove-Item -LiteralPath $strayGit -Recurse -Force }
        $hadSub = Test-Path -LiteralPath $dstSub
        # Record rollback entry BEFORE moving live directory so failure between the two moves restores $bak -> $dstSub
        $txBackups.Add([pscustomobject]@{ Kind = "Dir"; Dst = $dstSub; HadOrig = $hadSub; Bak = $bak })
        if ($hadSub) { Move-Item -LiteralPath $dstSub -Destination $bak -Force }
        Move-Item -LiteralPath $stg -Destination $dstSub -Force
      } finally {
        if (Test-Path -LiteralPath $stg) { Remove-Item -LiteralPath $stg -Recurse -Force -ErrorAction SilentlyContinue }
      }
    }

    try {
      foreach ($helperName in @("ai-flow.ps1", "ai-flow-lib.ps1", "ai-flow-fallback.md")) {
        $srcHelper = Join-Path $repoRoot "scripts\$helperName"
        $dstHelper = Join-Path $cfgRoot $helperName
        $tmpH = Join-Path $cfgRoot "$helperName.tmp.$PID"
        $bakH = Join-Path $cfgRoot "$helperName.bak.$PID"
        try {
          Copy-Item -LiteralPath $srcHelper -Destination $tmpH -Force
          $hadHelper = Test-Path -LiteralPath $dstHelper -PathType Leaf
          if ($hadHelper) { Copy-Item -LiteralPath $dstHelper -Destination $bakH -Force }
          $txBackups.Add([pscustomobject]@{ Kind = "File"; Dst = $dstHelper; HadOrig = $hadHelper; Bak = $bakH })
          Move-Item -LiteralPath $tmpH -Destination $dstHelper -Force
        } finally {
          Remove-Item -LiteralPath $tmpH -Force -ErrorAction SilentlyContinue
        }
      }

      foreach ($dir in $agyManaged) {
        Swap-SkillDirTx -SrcDir $dir.FullName -DestRoot $agyDest -SkillName $dir.Name
      }
      foreach ($dir in $ccManaged) {
        foreach ($destRoot in @($claudeDest, $agentsDest)) {
          if (-not (Test-Path -LiteralPath $destRoot -PathType Container)) { continue }
          Swap-SkillDirTx -SrcDir $dir.FullName -DestRoot $destRoot -SkillName $dir.Name
        }
      }
      if ($Remove) {
        foreach ($rRoot in @($agyDest, $claudeDest, $agentsDest)) {
          $obsolete = Join-Path $rRoot $Remove
          if (Test-Path -LiteralPath $obsolete) {
            $rmBak = Join-Path $rRoot ".$Remove.rm-bak-$PID"
            if (Test-Path -LiteralPath $rmBak) { Remove-Item -LiteralPath $rmBak -Recurse -Force }
            $txBackups.Add([pscustomobject]@{ Kind = "Dir"; Dst = $obsolete; HadOrig = $true; Bak = $rmBak })
            Move-Item -LiteralPath $obsolete -Destination $rmBak -Force
          }
        }
      }
    } catch {
      $syncErr = $_
      for ($rIdx = $txBackups.Count - 1; $rIdx -ge 0; $rIdx--) {
        $tx = $txBackups[$rIdx]
        try {
          if ($tx.HadOrig -and (Test-Path -LiteralPath $tx.Bak)) {
            if (Test-Path -LiteralPath $tx.Dst) { Remove-Item -LiteralPath $tx.Dst -Recurse -Force }
            Move-Item -LiteralPath $tx.Bak -Destination $tx.Dst -Force
          } elseif (-not $tx.HadOrig -and (Test-Path -LiteralPath $tx.Dst)) {
            Remove-Item -LiteralPath $tx.Dst -Recurse -Force
          }
        } catch {
          $txRestoreFailed = $true
        }
      }
      if ($txRestoreFailed) {
        throw "sync-skills failed ($($syncErr.Exception.Message)) AND rollback encountered an error; .bak backups preserved for recovery."
      }
      throw
    } finally {
      try {
        if (-not $txRestoreFailed) {
          foreach ($tx in $txBackups) {
            if ($tx.Bak -and (Test-Path -LiteralPath $tx.Bak)) {
              Remove-Item -LiteralPath $tx.Bak -Recurse -Force -ErrorAction SilentlyContinue
            }
          }
        }
      } finally {
        if ($null -ne $syncLock) { $syncLock.Dispose() }
      }
    }

    Write-Output "SYNC_SKILLS_OK count=$($allSkills.Count) svgs=$($svgs.Count)"
  }
}
$global:LASTEXITCODE = 0
} finally {
  Set-Location -LiteralPath $callerDir
  [System.Environment]::CurrentDirectory = $origDotNetCwd
}

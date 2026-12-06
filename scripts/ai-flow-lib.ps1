# Shared Win32 canonical path, containment, and reparse-point guards for ai-flow.ps1 and overnight-runner.ps1.
if (-not ("AiFlow.PathNative" -as [type])) {
  Add-Type -TypeDefinition @"
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
namespace AiFlow {
  public static class PathNative {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateFileW(string lpFileName, uint dwDesiredAccess, uint dwShareMode, IntPtr lpSecurityAttributes, uint dwCreationDisposition, uint dwFlagsAndAttributes, IntPtr hTemplateFile);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern uint GetFinalPathNameByHandleW(IntPtr hFile, StringBuilder lpszFilePath, uint cchFilePath, uint dwFlags);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool CloseHandle(IntPtr hObject);

    public static string ResolveFinalPath(string path) {
      IntPtr h = CreateFileW(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero);
      if (h == new IntPtr(-1) || h == IntPtr.Zero) {
        throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateFileW failed for path: " + path);
      }
      try {
        var sb = new StringBuilder(1024);
        uint n = GetFinalPathNameByHandleW(h, sb, (uint)sb.Capacity, 0);
        if (n >= sb.Capacity) {
          sb = new StringBuilder((int)n + 4);
          n = GetFinalPathNameByHandleW(h, sb, (uint)sb.Capacity, 0);
        }
        if (n == 0) throw new Win32Exception(Marshal.GetLastWin32Error(), "GetFinalPathNameByHandleW failed.");
        string s = sb.ToString();
        if (s.StartsWith(@"\\?\UNC\", StringComparison.OrdinalIgnoreCase)) return @"\\" + s.Substring(8);
        if (s.StartsWith(@"\\?\", StringComparison.OrdinalIgnoreCase)) return s.Substring(4);
        return s;
      } finally {
        CloseHandle(h);
      }
    }
  }
}
"@
}

function Resolve-CanonicalFsPath([string]$CandidatePath) {
  $full = [System.IO.Path]::GetFullPath($CandidatePath)
  $tailParts = [System.Collections.Generic.List[string]]::new()
  $cur = $full
  while (-not (Test-Path -LiteralPath $cur)) {
    $leaf = [System.IO.Path]::GetFileName($cur)
    $par = [System.IO.Path]::GetDirectoryName($cur)
    if ([string]::IsNullOrWhiteSpace($par) -or $par -eq $cur) { break }
    if ($leaf) { $tailParts.Add($leaf) }
    $cur = $par
  }
  $canon = if (Test-Path -LiteralPath $cur) { [AiFlow.PathNative]::ResolveFinalPath($cur) } else { $cur }
  for ($ti = $tailParts.Count - 1; $ti -ge 0; $ti--) {
    $canon = Join-Path $canon $tailParts[$ti]
  }
  return [System.IO.Path]::GetFullPath($canon)
}

function Assert-NoReparseUnderRoot([string]$RootDir, [string]$TargetFull) {
  $rootNorm = ([System.IO.Path]::GetFullPath($RootDir)).TrimEnd('\', '/')
  if (Test-Path -LiteralPath $rootNorm) {
    $rItm = Get-Item -LiteralPath $rootNorm -Force
    if (($rItm.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
      throw "Reparse point (symlink/junction) forbidden on root directory: '$rootNorm'"
    }
  }
  $targNorm = [System.IO.Path]::GetFullPath($TargetFull)
  if (-not $targNorm.Equals($rootNorm, [System.StringComparison]::OrdinalIgnoreCase) -and -not $targNorm.StartsWith("$rootNorm\", [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Path '$targNorm' escapes root '$rootNorm'."
  }
  $cur = $targNorm
  while ($cur.Length -ge $rootNorm.Length) {
    if (Test-Path -LiteralPath $cur) {
      $item = Get-Item -LiteralPath $cur -Force
      if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Reparse point (symlink/junction) forbidden along path '$targNorm' (at '$cur')."
      }
    }
    if ($cur.Equals($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) { break }
    $parent = [System.IO.Path]::GetDirectoryName($cur)
    if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $cur) { break }
    $cur = $parent
  }
}

function Test-IsOutsideDir([string]$CandidatePath, [string]$ForbiddenRoot) {
  if ([string]::IsNullOrWhiteSpace($CandidatePath)) { return $false }
  if ([string]::IsNullOrWhiteSpace($ForbiddenRoot)) { return $true }
  try {
    $fullCand = (Resolve-CanonicalFsPath $CandidatePath).TrimEnd('\', '/')
    $rootNorm = (Resolve-CanonicalFsPath $ForbiddenRoot).TrimEnd('\', '/')
    return (-not $fullCand.Equals($rootNorm, [System.StringComparison]::OrdinalIgnoreCase) -and -not $fullCand.StartsWith("$rootNorm\", [System.StringComparison]::OrdinalIgnoreCase))
  } catch {
    return $false
  }
}

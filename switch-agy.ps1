param([Parameter(Mandatory=$true)][string]$Email)

. "$PSScriptRoot\credential-check.ps1"

if (-not ([System.Management.Automation.PSTypeName]'Cred').Type) {
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Cred {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
  public struct CREDENTIAL {
    public uint Flags; public uint Type; public string TargetName; public string Comment;
    public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
    public uint CredentialBlobSize; public IntPtr CredentialBlob;
    public uint Persist; public uint AttributeCount; public IntPtr Attributes;
    public string TargetAlias; public string UserName;
  }
  [DllImport("advapi32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  public static extern bool CredRead(string target, uint type, uint flags, out IntPtr cred);
  [DllImport("advapi32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  public static extern bool CredWrite(ref CREDENTIAL cred, uint flags);
  [DllImport("advapi32.dll")] public static extern void CredFree(IntPtr cred);
}
"@
}

function Read-CredBytes($target) {
  $ptr = [IntPtr]::Zero
  if (-not [Cred]::CredRead($target, 1, 0, [ref]$ptr)) { return $null }
  $c = [Runtime.InteropServices.Marshal]::PtrToStructure($ptr, [type][Cred+CREDENTIAL])
  $bytes = New-Object byte[] $c.CredentialBlobSize
  [Runtime.InteropServices.Marshal]::Copy($c.CredentialBlob, $bytes, 0, $c.CredentialBlobSize)
  [Cred]::CredFree($ptr)
  return $bytes
}

function Write-CredBytes($target, $user, $bytes) {
  $cred = New-Object Cred+CREDENTIAL
  $cred.Type = 1; $cred.TargetName = $target; $cred.UserName = $user; $cred.Persist = 2
  $cred.CredentialBlobSize = $bytes.Length
  $cred.CredentialBlob = [Runtime.InteropServices.Marshal]::AllocHGlobal($bytes.Length)
  [Runtime.InteropServices.Marshal]::Copy($bytes, 0, $cred.CredentialBlob, $bytes.Length)
  $ok = [Cred]::CredWrite([ref]$cred, 0)
  [Runtime.InteropServices.Marshal]::FreeHGlobal($cred.CredentialBlob)
  if (-not $ok) { throw "CredWrite failed for $target" }
}

function Read-CredString($target) {
  $bytes = Read-CredBytes $target
  if (-not $bytes) { return $null }
  if ($bytes.Length -gt 1 -and $bytes[1] -eq 0) { [Text.Encoding]::Unicode.GetString($bytes) }
  else { [Text.Encoding]::UTF8.GetString($bytes) }
}

# Close Antigravity so it can't write its current account back
Get-Process | Where-Object { $_.ProcessName -match "antigravity" } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2

# Re-save outgoing account's unified credential if a capture exists for it
# (refresh tokens can rotate during use; only a verified genuine credential may overwrite a capture)
$current = Read-CredBytes "gemini:antigravity-unified"
if ($current) {
  try {
    $curJson = [Text.Encoding]::UTF8.GetString($current) | ConvertFrom-Json
    $curEmail = $curJson.id_token_email
    if ($curEmail -and (Read-CredBytes "gemini:antigravity-unified-$curEmail")) {
      if ((Get-CredentialOrigin $curJson) -eq 'genuine') {
        Write-CredBytes "gemini:antigravity-unified-$curEmail" "antigravity-unified" $current
        "Re-saved outgoing credential for $curEmail"
      } else {
        "Kept the existing capture for $curEmail (the active credential is not a verified genuine one)"
      }
    }
  } catch {}
}

# Switch legacy credential + CLI token via AntiGravity Switch
$agySwitch = "$env:LOCALAPPDATA\agy-switch\agy-switch.exe"
if (-not (Test-Path $agySwitch)) { throw "agy-switch.exe not found at $agySwitch - install AntiGravity Switch first" }
& $agySwitch switch $Email
if ($LASTEXITCODE -ne 0) { throw "agy-switch switch failed" }

# Prefer captured genuine unified credential; fall back to transforming legacy
$captured = Read-CredBytes "gemini:antigravity-unified-$Email"
if ($captured) {
  Write-CredBytes "gemini:antigravity-unified" "antigravity-unified" $captured
  "Restored captured unified credential for $Email"
} else {
  $legacy = Read-CredString "gemini:antigravity"
  if (-not $legacy) { throw "Legacy credential gemini:antigravity not found" }
  if ($legacy.StartsWith("go-keyring-base64:")) {
    $legacy = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($legacy.Substring(18)))
  }
  $obj = $legacy | ConvertFrom-Json
  $authMethod = "consumer"
  $existing = Read-CredString "gemini:antigravity-unified"
  if ($existing) {
    try { $ex = $existing | ConvertFrom-Json; if ($ex.auth_method) { $authMethod = $ex.auth_method } } catch {}
  }
  $unified = [ordered]@{
    token = $obj.token; auth_method = $authMethod
    unified = $true; id_token_email = $Email
  }
  if ($obj.id_token) { $unified.id_token = $obj.id_token }
  $blob = [Text.Encoding]::UTF8.GetBytes(($unified | ConvertTo-Json -Depth 5 -Compress))
  Write-CredBytes "gemini:antigravity-unified" "antigravity-unified" $blob
  "Transformed legacy credential for $Email (no capture yet - will expire; log in + capture)"
}

# Relaunch Antigravity, detached
$exe = @(
  "$env:LOCALAPPDATA\Programs\Antigravity\Antigravity.exe",
  "$env:LOCALAPPDATA\Antigravity\Antigravity.exe",
  "$env:ProgramFiles\Antigravity\Antigravity.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($exe) {
  Start-Process $exe -RedirectStandardOutput "$env:TEMP\antigravity.log" -RedirectStandardError "$env:TEMP\antigravity-err.log"
  "Antigravity relaunched as $Email"
} else {
  "Switched to $Email - Antigravity.exe not found in usual paths, launch manually"
}

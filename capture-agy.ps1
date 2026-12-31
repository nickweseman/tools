# Saves the active Antigravity credential so switch-agy.ps1 can restore it later. Run it after a real
# "Continue with Google" login. Refuses anything Antigravity did not write itself (see credential-check.ps1).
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

$bytes = Read-CredBytes "gemini:antigravity-unified"
if (-not $bytes) { throw "No unified credential found - log in manually first" }
$json = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
if ($json.id_token_email -ne $Email) {
  throw "Current unified credential is for $($json.id_token_email), not $Email - aborting"
}
$origin = Get-CredentialOrigin $json
if ($origin -eq 'transformed') {
  throw "Nothing was saved. The current credential for $Email is a temporary TRANSFORMED one, not Antigravity's own, and stops working within about an hour. In Antigravity, sign in for real first (Continue with Google / Log back in), then run this again."
}
if ($origin -ne 'genuine') {
  throw "Nothing was saved. Could not verify that Antigravity itself issued the current credential for $Email. In Antigravity, sign in for real first (Continue with Google / Log back in), then run this again."
}
Write-CredBytes "gemini:antigravity-unified-$Email" "antigravity-unified" $bytes
"Captured genuine unified credential for $Email"

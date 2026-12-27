# Quota readers for switch-agy-ui.ps1. Dot-source this file; it only defines functions.
# Both readers return: Rows (Label, Window, Left, Reset), AsOf, Error. Left is percent remaining.

function Invoke-QuotaTool($Exe, $Arguments, $TimeoutMs) {
  $info = New-Object Diagnostics.ProcessStartInfo $Exe, $Arguments
  $info.UseShellExecute = $false
  $info.CreateNoWindow = $true
  $info.WorkingDirectory = $env:TEMP
  $info.RedirectStandardInput = $true
  $info.RedirectStandardOutput = $true
  $info.RedirectStandardError = $true
  $info.StandardOutputEncoding = [Text.Encoding]::UTF8
  $proc = [Diagnostics.Process]::Start($info)
  try {
    $proc.StandardInput.Close()
    $out = $proc.StandardOutput.ReadToEndAsync()
    $err = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit($TimeoutMs)) {
      try { $proc.Kill() } catch {}
      throw "Timed out"
    }
    [void]$err.Result
    return $out.Result
  } finally { $proc.Dispose() }
}

function New-QuotaResult($Rows, $AsOf, $ErrorText) {
  [pscustomobject]@{ Rows = @($Rows); AsOf = $AsOf; Error = $ErrorText }
}

function ConvertFrom-AgyQuota($Text) {
  $json = $Text | ConvertFrom-Json
  if ($json.error) { throw $json.error.message }
  if ($json.quota.is_forbidden) { throw "Google denied quota access for this account" }
  $rows = foreach ($group in $json.quota.quota_groups) {
    foreach ($bucket in $group.buckets) {
      $left = $null
      if ($bucket.remaining_fraction_known) {
        # Round down so a nearly empty quota never looks better than it is
        $left = [int][Math]::Floor(100 * [double]$bucket.remaining_fraction)
      }
      $reset = ""
      if ($bucket.reset_time) {
        $reset = [DateTimeOffset]::Parse($bucket.reset_time, [Globalization.CultureInfo]::InvariantCulture).LocalDateTime.ToString("ddd h:mm tt")
      }
      [pscustomobject]@{ Label = $group.display_name; Window = $bucket.window; Left = $left; Reset = $reset }
    }
  }
  if (-not $rows) { throw "No quota figures returned" }
  $asOf = [DateTimeOffset]::FromUnixTimeSeconds([long]$json.quota.last_updated).LocalDateTime
  New-QuotaResult $rows $asOf $null
}

# Uses agy-switch's own refresh, so this never handles Google tokens itself.
function Get-AgyQuota($Email) {
  $exe = "$env:LOCALAPPDATA\agy-switch\agy-switch.exe"
  $problem = $null
  try {
    $refresh = Invoke-QuotaTool $exe "refresh `"$Email`" --json" 20000 | ConvertFrom-Json
    if ($refresh.error) { $problem = $refresh.error.message }
    elseif (-not $refresh.refreshed) { $problem = "Refresh failed" }
  } catch { $problem = $_.Exception.Message }
  try {
    $result = ConvertFrom-AgyQuota (Invoke-QuotaTool $exe "quota `"$Email`" --json" 10000)
    $result.Error = $problem
    return $result
  } catch {
    if (-not $problem) { $problem = $_.Exception.Message }
    return New-QuotaResult @() $null $problem
  }
}

function Find-ClaudeExe {
  $cmd = Get-Command claude.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cmd) { return $cmd.Source }
  $local = "$env:USERPROFILE\.local\bin\claude.exe"
  if (Test-Path $local) { return $local }
  # Copy bundled with the Claude desktop app; the folder name changes with each update
  Get-ChildItem "$env:LOCALAPPDATA\Claude-Data\*\claude-code\*\*\claude.exe" -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
}

function ConvertFrom-ClaudeUsage($Text) {
  $json = $Text | ConvertFrom-Json
  if ($json.is_error) {
    if ($json.api_error -eq "no_credential") { throw "Not signed in to Claude Code" }
    throw ([string]$json.result)
  }
  # /usage is answered locally. Model output would mean it was treated as a chat message.
  if ($json.usage.output_tokens -gt 0) { throw "This Claude version can't report usage here" }
  $rows = foreach ($line in ([string]$json.result -split "`r?`n")) {
    if ($line -match '^\W*(?<label>[^:]+):\s*(?<used>\d+(\.\d+)?)% used\b(?<rest>.*)$') {
      $label = $Matches.label.Trim()
      $left = [int][Math]::Max(0, [Math]::Floor(100 - [double]$Matches.used))
      $reset = ""
      if ($Matches.rest -match 'resets\s+(?<at>.+?)\s*(\([^)]*\))?\s*$') { $reset = $Matches.at }
      [pscustomobject]@{ Label = $label; Window = ""; Left = $left; Reset = $reset }
    }
  }
  if (-not $rows) {
    # Without a plan sign-in, /usage prints only this run's (zero) cost
    if ($json.result -match 'Estimated cost') { throw "Claude Code isn't signed in to a plan here" }
    throw "Claude returned no usage figures"
  }
  New-QuotaResult $rows (Get-Date) $null
}

# Asks Claude Code itself, so this never reads Claude's sign-in token.
function Get-ClaudeQuota {
  try {
    $exe = Find-ClaudeExe
    if (-not $exe) { throw "Claude Code not found" }
    ConvertFrom-ClaudeUsage (Invoke-QuotaTool $exe '-p "/usage" --output-format json --no-session-persistence --strict-mcp-config' 30000)
  } catch { New-QuotaResult @() $null $_.Exception.Message }
}

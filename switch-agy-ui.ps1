Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# One email per line, in button order (git-ignored; see accounts.example.txt)
$accountsFile = Join-Path $PSScriptRoot "accounts.txt"
$accounts = @()
if (Test-Path $accountsFile) {
  $accounts = @(Get-Content $accountsFile | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}
if ($accounts.Count -eq 0) {
  [void][System.Windows.Forms.MessageBox]::Show("No accounts found. Copy accounts.example.txt to accounts.txt and list one email per line.", "Antigravity Switch")
  exit 1
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "Antigravity Switch"
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false

$smallFont = New-Object System.Drawing.Font("Segoe UI", 9)
$boldFont = New-Object System.Drawing.Font("Segoe UI", 11, [System.Drawing.FontStyle]::Bold)

function Add-Text($parent, $text, $x, $y, $width, $color) {
  $label = New-Object System.Windows.Forms.Label
  $label.Text = $text
  $label.Font = $smallFont
  $label.AutoEllipsis = $true
  $label.UseMnemonic = $false
  $label.Location = New-Object System.Drawing.Point($x, $y)
  $label.Size = New-Object System.Drawing.Size($width, 18)
  if ($color) { $label.ForeColor = $color }
  $parent.Controls.Add($label)
}

function Add-QuotaPanel($y, $height) {
  $panel = New-Object System.Windows.Forms.Panel
  $panel.Location = New-Object System.Drawing.Point(15, $y)
  $panel.Size = New-Object System.Drawing.Size(520, $height)
  $form.Controls.Add($panel)
  return $panel
}

function Clear-Panel($panel) {
  foreach ($control in @($panel.Controls)) { $control.Dispose() }
}

function Format-Left($row) {
  if ($null -eq $row -or $null -eq $row.Left) { return "unknown" }
  $text = "$($row.Left)% left"
  if ($row.Reset -and $row.Left -lt 100) { $text += ", resets $($row.Reset)" }
  return $text
}

function Get-LeftColor($row) {
  if ($null -eq $row -or $null -eq $row.Left) { return [System.Drawing.Color]::DimGray }
  if ($row.Left -le 10) { return [System.Drawing.Color]::Firebrick }
  if ($row.Left -le 30) { return [System.Drawing.Color]::DarkOrange }
  return [System.Drawing.Color]::DarkGreen
}

# Shows a failed or old reading as such, never as a current number
function Add-Problem($panel, $result, $y) {
  if (-not $result.Error) { return }
  $text = "Unavailable: $($result.Error)"
  if ($result.Rows.Count -gt 0) { $text = "Old figures from $($result.AsOf.ToString('MMM d, h:mm tt')): $($result.Error)" }
  Add-Text $panel $text 4 $y 510 ([System.Drawing.Color]::Firebrick)
}

function Show-AgyQuota($panel, $result) {
  Clear-Panel $panel
  $y = 0
  foreach ($group in @($result.Rows | Group-Object Label)) {
    $fiveHour = $group.Group | Where-Object { $_.Window -eq "5h" } | Select-Object -First 1
    $weekly = $group.Group | Where-Object { $_.Window -eq "weekly" } | Select-Object -First 1
    Add-Text $panel ($group.Name -replace ' models$', '') 4 $y 100
    Add-Text $panel "5h: $(Format-Left $fiveHour)" 106 $y 200 (Get-LeftColor $fiveHour)
    Add-Text $panel "Week: $(Format-Left $weekly)" 308 $y 210 (Get-LeftColor $weekly)
    $y += 18
  }
  Add-Problem $panel $result $y
}

function Show-ClaudeQuota($panel, $result) {
  Clear-Panel $panel
  $y = 0
  foreach ($row in $result.Rows) {
    Add-Text $panel $row.Label 4 $y 200
    Add-Text $panel (Format-Left $row) 206 $y 310 (Get-LeftColor $row)
    $y += 18
  }
  Add-Problem $panel $result $y
}

function Show-Loading($panel) {
  Clear-Panel $panel
  Add-Text $panel "Loading quota..." 4 0 510 ([System.Drawing.Color]::DimGray)
}

# Quotas load on background threads so the buttons stay usable. Results arrive in $state.Results.
$state = [hashtable]::Synchronized(@{ Cancel = $false; Results = $null })
$jobs = New-Object System.Collections.ArrayList

function Start-QuotaJob($kind, $code) {
  $ps = [PowerShell]::Create()
  [void]$ps.AddScript($code).AddArgument("$PSScriptRoot\quota.ps1").AddArgument($accounts).AddArgument($state)
  [void]$jobs.Add(@{ Kind = $kind; PS = $ps; Handle = $ps.BeginInvoke() })
}

function Start-QuotaLoad {
  $refreshBtn.Enabled = $false
  $state.Cancel = $false
  $state.Results = [System.Collections.Queue]::Synchronized((New-Object System.Collections.Queue))
  foreach ($panel in $panels.Values) { Show-Loading $panel }
  Start-QuotaJob "agy" {
    param($lib, $accounts, $state)
    . $lib
    foreach ($email in $accounts) {
      if ($state.Cancel) { break }
      $state.Results.Enqueue(@{ Key = $email; Result = (Get-AgyQuota $email) })
    }
  }
  Start-QuotaJob "claude" {
    param($lib, $accounts, $state)
    . $lib
    $state.Results.Enqueue(@{ Key = "claude"; Result = (Get-ClaudeQuota) })
  }
  $timer.Start()
}

function Update-QuotaView {
  # Check for finished jobs first, so nothing they queued can be missed
  foreach ($job in @($jobs | Where-Object { $_.Handle.IsCompleted })) {
    try { [void]$job.PS.EndInvoke($job.Handle) } catch {}
    $job.PS.Dispose()
    $jobs.Remove($job)
  }
  while ($state.Results.Count -gt 0) {
    $item = $state.Results.Dequeue()
    if ($item.Key -eq "claude") { Show-ClaudeQuota $panels["claude"] $item.Result }
    else { Show-AgyQuota $panels[$item.Key] $item.Result }
  }
  if ($jobs.Count -eq 0) {
    $timer.Stop()
    $refreshBtn.Enabled = $true
  }
}

$status = New-Object System.Windows.Forms.Label
$status.Text = "Pick an account (save work first)"
$status.Location = New-Object System.Drawing.Point(15, 14)
$status.Size = New-Object System.Drawing.Size(425, 20)
$form.Controls.Add($status)

$refreshBtn = New-Object System.Windows.Forms.Button
$refreshBtn.Text = "Refresh"
$refreshBtn.Location = New-Object System.Drawing.Point(455, 8)
$refreshBtn.Size = New-Object System.Drawing.Size(80, 26)
$refreshBtn.Add_Click({ Start-QuotaLoad })
$form.Controls.Add($refreshBtn)

$panels = @{}
$y = 42
foreach ($email in $accounts) {
  $btn = New-Object System.Windows.Forms.Button
  $btn.Text = $email
  $btn.Tag = $email
  $btn.Location = New-Object System.Drawing.Point(15, $y)
  $btn.Size = New-Object System.Drawing.Size(520, 42)
  $btn.Font = New-Object System.Drawing.Font("Segoe UI", 11)
  $btn.Add_Click({
    $target = $this.Tag
    $status.Text = "Switching to $target..."
    $form.Refresh()
    try {
      # agy-switch must not refresh one account while it switches another
      $state.Cancel = $true
      foreach ($job in @($jobs | Where-Object { $_.Kind -eq "agy" })) {
        if (-not $job.Handle.AsyncWaitHandle.WaitOne(35000)) { throw "Quota check is still running, try again" }
      }
      & "$PSScriptRoot\switch-agy.ps1" $target | Out-Null
      $status.Text = "Now on $target"
    } catch {
      $status.Text = "Failed: $($_.Exception.Message)"
    }
    # Accounts skipped by the cancel still need their figures
    Update-QuotaView
    if ($jobs.Count -eq 0) { Start-QuotaLoad } else { $state.Reload = $true }
  })
  $form.Controls.Add($btn)
  $panels[$email] = Add-QuotaPanel ($y + 46) 56
  $y += 110
}

$claudeTitle = New-Object System.Windows.Forms.Label
$claudeTitle.Text = "Claude account"
$claudeTitle.Font = $boldFont
$claudeTitle.Location = New-Object System.Drawing.Point(15, $y)
$claudeTitle.Size = New-Object System.Drawing.Size(520, 24)
$form.Controls.Add($claudeTitle)
$panels["claude"] = Add-QuotaPanel ($y + 26) 92
$form.ClientSize = New-Object System.Drawing.Size(550, ($y + 124))

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 200
$timer.Add_Tick({
  Update-QuotaView
  if ($jobs.Count -eq 0 -and $state.Reload) {
    $state.Reload = $false
    Start-QuotaLoad
  }
})
$form.Add_Shown({ Start-QuotaLoad })
$form.Add_FormClosing({ $state.Cancel = $true; $timer.Stop() })

[void]$form.ShowDialog()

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
$form.Size = New-Object System.Drawing.Size(340, 230)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false

$status = New-Object System.Windows.Forms.Label
$status.Text = "Pick an account (save work first)"
$status.Location = New-Object System.Drawing.Point(15, 12)
$status.Size = New-Object System.Drawing.Size(300, 20)
$form.Controls.Add($status)

$y = 42
foreach ($email in $accounts) {
  $btn = New-Object System.Windows.Forms.Button
  $btn.Text = $email
  $btn.Location = New-Object System.Drawing.Point(15, $y)
  $btn.Size = New-Object System.Drawing.Size(295, 42)
  $btn.Font = New-Object System.Drawing.Font("Segoe UI", 11)
  $btn.Add_Click({
    $status.Text = "Switching to $email..."
    $form.Refresh()
    try {
      & "$PSScriptRoot\switch-agy.ps1" $email | Out-Null
      $status.Text = "Now on $email"
    } catch {
      $status.Text = "Failed: $($_.Exception.Message)"
    }
  }.GetNewClosure())
  $form.Controls.Add($btn)
  $y += 52
}

[void]$form.ShowDialog()

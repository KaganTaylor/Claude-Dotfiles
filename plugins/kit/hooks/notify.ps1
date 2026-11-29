# Notification hook: shows a Windows tray balloon. -Text is the message.
param([string]$Text = "Claude Code needs you")

$null = [Console]::In.ReadToEnd()   # drain the hook payload
try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $n = New-Object System.Windows.Forms.NotifyIcon
    $n.Icon = [System.Drawing.SystemIcons]::Information
    $n.Visible = $true
    $n.ShowBalloonTip(5000, 'Claude Code', $Text, [System.Windows.Forms.ToolTipIcon]::Info)
    Start-Sleep -Seconds 6
    $n.Dispose()
} catch { }
exit 0

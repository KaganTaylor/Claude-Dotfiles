<#
.SYNOPSIS
  Optional Windows Terminal tweak: Ctrl+Shift+T opens a new tab in the current tab's folder.
  install.ps1 -Profile personal runs this; anyone can run it on its own.

  Two halves: the shell reports its folder to Windows Terminal on every prompt (OSC 9;9,
  terminal/powershell-profile.ps1, dot-sourced from both PowerShell profiles), and
  Ctrl+Shift+T runs duplicateTab instead of newTab.
#>
param([string]$BackupDir = (Join-Path $HOME '.claude\kit\backups'))

$ErrorActionPreference = 'Stop'
$Repo = Split-Path $PSScriptRoot -Parent
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

# The profile lives in (often OneDrive-synced) Documents, so it must not hold a
# machine-specific path: the repo location goes in a per-user environment variable.
[Environment]::SetEnvironmentVariable('CLAUDE_DOTFILES', $Repo, 'User')
$env:CLAUDE_DOTFILES = $Repo
Write-Host "  CLAUDE_DOTFILES=$Repo (user environment variable)"

$line = 'if ($env:CLAUDE_DOTFILES -and (Test-Path "$env:CLAUDE_DOTFILES\terminal\powershell-profile.ps1")) { . "$env:CLAUDE_DOTFILES\terminal\powershell-profile.ps1" }  # Claude-Dotfiles: cwd for Windows Terminal'
$docs = [Environment]::GetFolderPath('MyDocuments')   # follows OneDrive redirection
foreach ($shellDir in @('WindowsPowerShell', 'PowerShell')) {   # 5.1 and 7+
    $profilePath = Join-Path $docs "$shellDir\profile.ps1"
    if (-not (Test-Path $profilePath)) { New-Item -ItemType File -Path $profilePath -Force | Out-Null }
    $lines = @(Get-Content $profilePath | Where-Object { $_ -notmatch '# Claude-Dotfiles: cwd for Windows Terminal$' })
    $before = @(Get-Content $profilePath) -join "`n"
    $after  = ($lines + $line) -join "`n"
    if ($after -ne $before) {
        Set-Content -Path $profilePath -Value ($lines + $line)
        Write-Host "  Updated $profilePath"
    }
}

# Windows PowerShell defaults to Restricted on client Windows, which silently skips profiles.
# RemoteSigned still only runs local scripts.
$policy = & powershell -NoProfile -Command 'Get-ExecutionPolicy'
if ($policy -match 'Restricted|AllSigned|Undefined') {
    & powershell -NoProfile -Command 'Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force'
    Write-Host "  Set the PowerShell execution policy to RemoteSigned for you (was $policy)"
}

$wtFiles = @(
    "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
    "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json",
    "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json"
) | Where-Object { Test-Path $_ }
if (-not $wtFiles) { Write-Host '  Windows Terminal settings not found: skipped (open Terminal once, then re-run).' }
foreach ($wtPath in $wtFiles) {
    # Windows PowerShell 5.1 can't parse the comments Terminal writes; PowerShell 7 can.
    try { $wt = Get-Content $wtPath -Raw | ConvertFrom-Json } catch {
        Write-Warning "  Couldn't read $wtPath (run this from PowerShell 7 / pwsh to set Ctrl+Shift+T): skipped."
        continue
    }
    $id = 'User.duplicateTabHere'
    $changed = $false
    if (-not $wt.actions) { $wt | Add-Member -NotePropertyName actions -NotePropertyValue @() -Force }
    if (-not ($wt.actions | Where-Object { $_.id -eq $id })) {
        $wt.actions = @($wt.actions) + [pscustomobject]@{ command = 'duplicateTab'; id = $id }
        $changed = $true
    }
    if (-not $wt.keybindings) { $wt | Add-Member -NotePropertyName keybindings -NotePropertyValue @() -Force }
    $binding = $wt.keybindings | Where-Object { $_.keys -eq 'ctrl+shift+t' }
    if (-not $binding -or $binding.id -ne $id) {
        $wt.keybindings = @($wt.keybindings | Where-Object { $_.keys -ne 'ctrl+shift+t' }) + [pscustomobject]@{ id = $id; keys = 'ctrl+shift+t' }
        $changed = $true
    }
    if ($changed) {
        New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
        Copy-Item $wtPath (Join-Path $BackupDir "windows-terminal-$stamp.json") -Force
        [IO.File]::WriteAllText($wtPath, ($wt | ConvertTo-Json -Depth 32), (New-Object Text.UTF8Encoding($false)))
        Write-Host "  Bound Ctrl+Shift+T in $wtPath"
    } else {
        Write-Host '  Ctrl+Shift+T already set up.'
    }
}

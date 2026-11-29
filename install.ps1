<#
.SYNOPSIS
  Installs the kit plugin for Claude Code on this Windows machine, or repairs it.

  Most people don't need a clone or this script: the two `claude plugin` commands in the
  README are enough, and the plugin keeps itself up to date. Use this script when you want it
  to do everything for you, or (the repo's owner) to set up a machine you push from.

.USAGE
  ./install.ps1                       # install / repair, shared settings only
  ./install.ps1 -Profile personal     # the owner's machines: also the personal settings
                                      # layer, push reminders, and the terminal tweaks
  ./install.ps1 -Profile personal -NoTerminal

  Safe to re-run. Everything it changes or removes is backed up to ~/.claude/kit/backups first.
#>
param(
    [ValidateSet('shared', 'personal')][string]$Profile = 'shared',
    [switch]$NoTerminal,
    # Where to install the marketplace from: owner/repo on GitHub, or a local folder (for testing).
    [string]$Source = 'KaganTaylor/Claude-Dotfiles'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'plugins\kit\lib\kit.ps1')

function Step([string]$t) { Write-Host "== $t ==" -ForegroundColor Cyan }
function Fail([string]$t) { Write-Host $t -ForegroundColor Red; exit 1 }

function Invoke-Claude {
    # claude writes progress to stderr; under "Stop", Windows PowerShell turns that into an error.
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = & claude @args 2>&1 | ForEach-Object { "$_" }; $code = $LASTEXITCODE }
    finally { $ErrorActionPreference = $prev }
    return @{ Code = $code; Out = ($out -join "`n") }
}

# --- Requirements -------------------------------------------------------------------------
Step 'Checking requirements'
if ($env:OS -ne 'Windows_NT') {
    Fail "This kit's hooks and statusline are Windows-only. On macOS/Linux you can still add the plugin for its skills and agents: see the README."
}
if (-not (Get-Command claude -ErrorAction SilentlyContinue)) {
    Fail "Claude Code ('claude') isn't on PATH. Install it from https://code.claude.com, open a new terminal, and run this again."
}
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Fail "git isn't installed. Claude Code needs it to download plugins: install Git for Windows (https://git-scm.com), open a new terminal, and run this again."
}
Write-Host '  Windows, claude and git found.'

# --- Plugin ---------------------------------------------------------------------------------
Step 'Installing the kit plugin'
$mk = Invoke-Claude plugin marketplace list
if ($mk.Out -notmatch [regex]::Escape($KitMarketplace)) {
    $r = Invoke-Claude plugin marketplace add $Source
    if ($r.Code -ne 0) { Fail "Couldn't add the marketplace from ${Source}:`n$($r.Out)" }
    Write-Host "  Added marketplace $KitMarketplace ($Source)"
} else {
    $null = Invoke-Claude plugin marketplace update $KitMarketplace
    Write-Host "  Marketplace $KitMarketplace already added (refreshed)"
}
$pl = Invoke-Claude plugin list
if ($pl.Out -notmatch [regex]::Escape($KitPluginId)) {
    $r = Invoke-Claude plugin install $KitPluginId --scope user
    if ($r.Code -ne 0) { Fail "Couldn't install ${KitPluginId}:`n$($r.Out)" }
    Write-Host "  Installed $KitPluginId"
} else {
    $null = Invoke-Claude plugin update $KitPluginId
    Write-Host "  $KitPluginId already installed (updated)"
}

$state = Get-KitState
$state.profile = $Profile
$state.repo = if ($Profile -eq 'personal') { $PSScriptRoot } else { $state.repo }
Save-KitState $state

# --- Tidy an older copy-based setup -----------------------------------------------------
Step 'Tidying files from the old copy-based setup'
Sync-KitFiles   # carries statusline preferences over before anything is removed
$leftovers = @()
$changed = $false
foreach ($rel in $KitOldItems) { if (Test-Path (Join-Path $KitClaudeDir $rel)) { $leftovers += $rel } }
$backupRoot = Join-Path $KitDir ("backups\migration-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
foreach ($rel in $leftovers) {
    $src = Join-Path $KitClaudeDir $rel
    $dst = Join-Path $backupRoot $rel
    New-Item -ItemType Directory -Path (Split-Path $dst -Parent) -Force | Out-Null
    Copy-Item $src $dst -Recurse -Force
    Remove-Item $src -Recurse -Force
    Write-Host "  Moved $rel to the backup (the plugin provides it now)"
}
if (Test-Path $KitSettings) {
    $settings = Read-KitJson $KitSettings
    if (Test-KitObject $settings.hooks) {
        foreach ($event in @($settings.hooks.PSObject.Properties)) {
            $kept = @($event.Value | Where-Object { (ConvertTo-KitJson $_ -Compact) -notmatch 'plan-subagents\.ps1|System\.Windows\.Forms|notify-(attention|stop)\.ps1' })
            if ($kept.Count -ne @($event.Value).Count) {
                $changed = $true
                if ($kept.Count) { $event.Value = $kept } else { $settings.hooks.PSObject.Properties.Remove($event.Name) }
                Write-Host "  Removed the old $($event.Name) hook from settings.json (the plugin provides it now)"
            }
        }
        if (-not @($settings.hooks.PSObject.Properties).Count) { $settings.PSObject.Properties.Remove('hooks') }
    }
    $sl = Get-KitPath $settings 'statusLine.command'
    if ($sl.Found -and $sl.Value -match '\.claude/scripts/statusline\.ps1') {
        $settings.PSObject.Properties.Remove('statusLine')
        $changed = $true
        Write-Host '  Replaced the old statusline command'
    }
    if ($changed) {
        $b = Backup-KitFile $KitSettings 'settings'
        Write-KitText $KitSettings ((ConvertTo-KitJson $settings) + "`n")
        Write-Host "  settings.json backed up to $b"
    }
}
if (-not $leftovers.Count -and -not $changed) { Write-Host '  Nothing to tidy.' }

# --- Settings -------------------------------------------------------------------------------
Step "Applying the $Profile settings"
$merge = Invoke-KitMerge -State $state -Force:($Profile -eq 'personal')
Save-KitState $state
if ($merge.Error) { Fail $merge.Error }
if ($merge.Changed.Count) { Write-Host "  Set: $($merge.Changed -join ', ')"; if ($merge.Backup) { Write-Host "  Backup: $($merge.Backup)" } }
else { Write-Host '  Already up to date.' }
foreach ($k in $merge.Kept) { Write-Host "  Kept your own '$k'." -ForegroundColor Yellow }

# --- Terminal (owner's machines) ------------------------------------------------------------
if ($Profile -eq 'personal' -and -not $NoTerminal) {
    Step 'Terminal tweaks'
    & (Join-Path $PSScriptRoot 'terminal\setup-terminal.ps1') -BackupDir (Join-Path $KitDir 'backups')
}

Write-Host ''
Write-Host 'Done. Restart Claude Code to load the plugin, then run /kit:doctor to check everything.' -ForegroundColor Green
if ($Profile -eq 'personal') {
    Write-Host "Edit the kit in $PSScriptRoot and share changes with: & '$PSScriptRoot\push.ps1'"
}
if (-not (Get-KitPath (Read-KitJson $KitSettings) 'voice.enabled').Value) {
    Write-Host "Optional: speech-to-text (/voice) on this machine: & '$PSScriptRoot\enable-voice.ps1'"
}

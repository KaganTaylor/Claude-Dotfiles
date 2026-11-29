<#
.SYNOPSIS
  For the repo's owner: shares your changes with your other machines (and everyone else
  using kt). Validates the plugin, commits, pulls (rebase), pushes, then updates this
  machine's installed copy straight away. Other machines pick it up by themselves.

  Without push access to the GitHub repo the push simply fails: to make your own version,
  fork the repo and change KtRepoSlug in plugins/kt/lib/kt.ps1 and the repo in
  plugins/kt/layers/shared.json.

.USAGE
  ./push.ps1                         # commit everything changed in this repo, and push
  ./push.ps1 -Message "Add a skill"
  ./push.ps1 -Adopt my-skill         # move ~/.claude/skills/my-skill (or agents/rules/<name>.md)
                                     # into kt first. It becomes /kt:my-skill.
  ./push.ps1 -NoPush                 # commit only
#>
param(
    [string]$Message,
    [string[]]$Adopt,
    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'plugins\kt\lib\kt.ps1')
$Repo = $PSScriptRoot

function Invoke-Native {
    param([string]$Exe, [string[]]$ArgList, [switch]$Quiet)
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = & $Exe @ArgList 2>&1 | ForEach-Object { "$_" }; $code = $LASTEXITCODE }
    finally { $ErrorActionPreference = $prev }
    if (-not $Quiet -and $out) { $out | ForEach-Object { Write-Host "  $_" } }
    return @{ Code = $code; Out = ($out -join "`n") }
}
function Invoke-RepoGit { Invoke-Native git (@('-C', $Repo) + $args) }

# --- Adopt live-only items ------------------------------------------------------------------
foreach ($name in $Adopt) {
    $found = $null
    foreach ($cand in @("skills\$name", "agents\$name.md", "rules\$name.md", "agents\$name", "rules\$name")) {
        $p = Join-Path $KtClaudeDir $cand
        if (Test-Path $p) { $found = $cand; break }
    }
    if (-not $found) { throw "Nothing called '$name' in $KtClaudeDir\skills, agents or rules." }
    $group = $found.Split('\')[0]
    $dest = Join-Path $Repo "plugins\kt\$found"
    if (Test-Path $dest) { throw "kt already has $found. Merge it by hand, then delete the copy in $KtClaudeDir." }
    Copy-Item (Join-Path $KtClaudeDir $found) $dest -Recurse
    $backup = Join-Path $KtDir ("backups\adopted-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + "\$found")
    New-Item -ItemType Directory -Path (Split-Path $backup -Parent) -Force | Out-Null
    Move-Item (Join-Path $KtClaudeDir $found) $backup
    $hint = switch ($group) { 'skills' { "/kt:$name" } 'agents' { "agent kt:$($name -replace '\.md$','')" } default { 'a kt rule' } }
    Write-Host "Adopted $found into kt (now $hint). The old copy is in $backup."
}

# --- Validate ------------------------------------------------------------------------------
Write-Host '== Validating the plugin ==' -ForegroundColor Cyan
foreach ($target in @($Repo, (Join-Path $Repo 'plugins\kt'))) {
    $v = Invoke-Native claude @('plugin', 'validate', $target)
    if ($v.Code -ne 0) { throw "claude plugin validate failed for $target. Fix the problems above and run push.ps1 again." }
}

# --- Commit --------------------------------------------------------------------------------
Write-Host '== Committing ==' -ForegroundColor Cyan
$null = Invoke-RepoGit add -A
$staged = Invoke-Native git @('-C', $Repo, 'diff', '--cached', '--quiet') -Quiet
if ($staged.Code -eq 0) {
    Write-Host '  Nothing new to commit.'
} else {
    $null = Invoke-RepoGit status --short
    if (-not $Message) { $Message = "Update kt ($(Get-Date -Format 'yyyy-MM-dd HH:mm'))" }
    $c = Invoke-RepoGit commit -q -m $Message
    if ($c.Code -ne 0) { throw 'git commit failed.' }
}

if ($NoPush) { Write-Host 'Committed, not pushed.'; return }

# --- Push ------------------------------------------------------------------------------------
Write-Host '== Pushing ==' -ForegroundColor Cyan
$branch = (Invoke-Native git @('-C', $Repo, 'rev-parse', '--abbrev-ref', 'HEAD') -Quiet).Out.Trim()
$p = Invoke-RepoGit pull --rebase -q origin $branch
if ($p.Code -ne 0) { throw "git pull --rebase failed (a conflict?). Sort it out in $Repo, then run push.ps1 again." }
$p = Invoke-RepoGit push -q origin $branch
if ($p.Code -ne 0) {
    Write-Host ''
    Write-Host "The push was refused. Only the repo's owner can push to $KtRepoSlug; everyone else gets" -ForegroundColor Yellow
    Write-Host 'updates automatically. To keep your own changes, fork the repo (see the README).' -ForegroundColor Yellow
    exit 1
}

# --- Update this machine now ---------------------------------------------------------------
Write-Host '== Updating this machine ==' -ForegroundColor Cyan
$null = Invoke-Native claude @('plugin', 'marketplace', 'update', $KtMarketplace)
$null = Invoke-Native claude @('plugin', 'update', $KtPluginId)
Write-Host ''
Write-Host "Pushed to origin/$branch. In open sessions run /reload-plugins; other machines update by themselves." -ForegroundColor Green

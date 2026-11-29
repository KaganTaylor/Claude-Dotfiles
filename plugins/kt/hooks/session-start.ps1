<#
.SYNOPSIS
  SessionStart hook for the kt plugin.
  - Gives Claude kt's rules (rules/*.md) as session context, every time.
  - On a new session: keeps ~/.claude/kt up to date, merges the settings layers, and tells
    the user (systemMessage) only when something changed or needs doing.
  -Report prints a full human-readable check instead (used by /kt:doctor).
#>
param([switch]$Report)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)

$source = 'startup'
if (-not $Report) {
    try {
        $payload = [Console]::In.ReadToEnd() | ConvertFrom-Json
        if ($payload.source) { $source = [string]$payload.source }
    } catch { }
}

$notes  = New-Object Collections.Generic.List[string]   # shown to the user
$lines  = New-Object Collections.Generic.List[string]   # -Report output
$rules  = ''

try {
    . (Join-Path $PSScriptRoot '..\lib\kt.ps1')

    $ruleFiles = Get-ChildItem (Join-Path $KtPluginRoot 'rules') -Filter *.md | Sort-Object Name
    $rules = "Standing instructions from the kt plugin (they apply in every project):`n`n" +
             (($ruleFiles | ForEach-Object { [IO.File]::ReadAllText($_.FullName).Trim() }) -join "`n`n")

    if ($Report -or $source -eq 'startup') {
        $state = Get-KtState
        Sync-KtFiles
        if ($env:KT_MANAGE_SETTINGS -eq '0') {
            # Opt-out: kt never writes settings.json (the statusline then needs setting by hand).
            $merge = @{ Changed = @(); Kept = @(); Backup = $null; Error = $null }
            $lines.Add('KT_MANAGE_SETTINGS=0: settings.json is left alone.')
        } else {
            $merge = Invoke-KtMerge -State $state
            Save-KtState $state
        }

        $lines.Add("kt plugin: $KtPluginRoot")
        $lines.Add("Profile: $($state.profile)$(if ($state.repo) { " (repo: $($state.repo))" })")
        $lines.Add("Claude config: $KtClaudeDir")

        if ($merge.Error) { $notes.Add($merge.Error) }
        if ($merge.Changed.Count) {
            $bk = if ($merge.Backup) { " (backup: $($merge.Backup))" } else { "" }
            $restart = if ($merge.Changed -contains 'statusLine') { " kt's statusline appears after a restart of Claude Code." } else { '' }
            $notes.Add("Updated settings.json: $($merge.Changed -join ', ')$bk.$restart")
        }
        foreach ($k in $merge.Kept) {
            $notes.Add("Kept your own '$k' in settings.json instead of kt's. /kt:doctor shows kt's value if you want it.")
        }

        $settings = $null
        try { $settings = Read-KtJson $KtSettings } catch { }
        foreach ($entry in (Get-KtLayers $state).GetEnumerator()) {
            $cur = Get-KtPath $settings $entry.Key
            $want = ConvertTo-KtJson $entry.Value -Compact
            $have = if ($cur.Found) { ConvertTo-KtJson $cur.Value -Compact } else { '(not set)' }
            if ($have -eq $want) { $lines.Add("OK   $($entry.Key)") }
            else { $lines.Add("YOURS $($entry.Key) = $have   (kt: $want)") }
        }

        $leftovers = @(Get-KtLeftovers)
        if ($leftovers.Count) {
            $lines.Add("OLD  $($leftovers -join ', ')")
            $repoHint = if ($state.repo) { $state.repo } else { 'your Claude-Dotfiles clone' }
            $notes.Add("$($leftovers.Count) item(s) in $KtClaudeDir are old copies from the copy-based setup and duplicate the plugin (e.g. double notifications). To tidy them (backed up first), run install.ps1 from $repoHint. /kt:doctor lists them.")
        }

        if ($state.profile -eq 'personal') {
            $repo = Get-KtRepoStatus $state.repo
            if ($null -eq $repo) {
                $notes.Add("Can't find your Claude-Dotfiles clone at '$($state.repo)'. Clone it again and run install.ps1 -Profile personal from it.")
            } elseif ($repo.Dirty -or $repo.Ahead) {
                $notes.Add("Your Claude-Dotfiles clone has $($repo.Dirty) uncommitted change(s) and $($repo.Ahead) unpushed commit(s), so your other machines don't have them yet. Run: & '$($state.repo)\push.ps1'")
            } else { $lines.Add("OK   Claude-Dotfiles clone is clean and pushed") }

            $unshared = @(Get-KtUnshared $state)
            if ($unshared.Count) {
                $first = ($unshared[0] -split '/')[-1] -replace '\.md$', ''
                $notes.Add("Only on this machine (not in kt): $($unshared -join ', '). To share one: & '$($state.repo)\push.ps1' -Adopt $first   (or add it to `"ignore`" in $KtStateFile)")
            }
        }

        if (-not $notes.Count) { $lines.Add('Nothing needs doing.') }
    }
} catch {
    $notes.Add("kt's session check failed: $($_.Exception.Message). Run /kt:doctor for details.")
}

if ($Report) {
    $lines | ForEach-Object { Write-Output $_ }
    if ($notes.Count) { Write-Output ''; Write-Output 'Needs attention:'; $notes | ForEach-Object { Write-Output "- $_" } }
    exit 0
}

$out = [ordered]@{}
if ($notes.Count) { $out['systemMessage'] = 'kt: ' + ($notes -join "`n") }
if ($rules) { $out['hookSpecificOutput'] = [ordered]@{ hookEventName = 'SessionStart'; additionalContext = $rules } }
if ($out.Count) {
    if (-not (Get-Command ConvertTo-KtJson -ErrorAction SilentlyContinue)) {
        # lib failed to load: fall back to the built-in serializer for the error message.
        Write-Output ($out | ConvertTo-Json -Depth 5 -Compress)
    } else {
        Write-Output (ConvertTo-KtJson $out -Compact)
    }
}
exit 0

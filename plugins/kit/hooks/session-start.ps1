<#
.SYNOPSIS
  SessionStart hook for the kit plugin.
  - Gives Claude the kit's rules (rules/*.md) as session context, every time.
  - On a new session: keeps ~/.claude/kit up to date, merges the settings layers, and tells
    the user (systemMessage) only when something changed or needs doing.
  -Report prints a full human-readable check instead (used by /kit:doctor).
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
    . (Join-Path $PSScriptRoot '..\lib\kit.ps1')

    $ruleFiles = Get-ChildItem (Join-Path $KitPluginRoot 'rules') -Filter *.md | Sort-Object Name
    $rules = "Standing instructions from the kit plugin (they apply in every project):`n`n" +
             (($ruleFiles | ForEach-Object { [IO.File]::ReadAllText($_.FullName).Trim() }) -join "`n`n")

    if ($Report -or $source -eq 'startup') {
        $state = Get-KitState
        Sync-KitFiles
        if ($env:KIT_MANAGE_SETTINGS -eq '0') {
            # Opt-out: the kit never writes settings.json (the statusline then needs setting by hand).
            $merge = @{ Changed = @(); Kept = @(); Backup = $null; Error = $null }
            $lines.Add('KIT_MANAGE_SETTINGS=0: settings.json is left alone.')
        } else {
            $merge = Invoke-KitMerge -State $state
            Save-KitState $state
        }

        $lines.Add("Kit plugin: $KitPluginRoot")
        $lines.Add("Profile: $($state.profile)$(if ($state.repo) { " (repo: $($state.repo))" })")
        $lines.Add("Claude config: $KitClaudeDir")

        if ($merge.Error) { $notes.Add($merge.Error) }
        if ($merge.Changed.Count) {
            $bk = if ($merge.Backup) { " (backup: $($merge.Backup))" } else { "" }
            $restart = if ($merge.Changed -contains 'statusLine') { " The kit's statusline appears after a restart of Claude Code." } else { '' }
            $notes.Add("Updated settings.json: $($merge.Changed -join ', ')$bk.$restart")
        }
        foreach ($k in $merge.Kept) {
            $notes.Add("Kept your own '$k' in settings.json instead of the kit's. /kit:doctor shows the kit's value if you want it.")
        }

        $settings = $null
        try { $settings = Read-KitJson $KitSettings } catch { }
        foreach ($entry in (Get-KitLayers $state).GetEnumerator()) {
            $cur = Get-KitPath $settings $entry.Key
            $want = ConvertTo-KitJson $entry.Value -Compact
            $have = if ($cur.Found) { ConvertTo-KitJson $cur.Value -Compact } else { '(not set)' }
            if ($have -eq $want) { $lines.Add("OK   $($entry.Key)") }
            else { $lines.Add("YOURS $($entry.Key) = $have   (kit: $want)") }
        }

        $leftovers = @(Get-KitLeftovers)
        if ($leftovers.Count) {
            $lines.Add("OLD  $($leftovers -join ', ')")
            $repoHint = if ($state.repo) { $state.repo } else { 'your Claude-Dotfiles clone' }
            $notes.Add("$($leftovers.Count) item(s) in $KitClaudeDir are old copies from the copy-based setup and duplicate the plugin (e.g. double notifications). To tidy them (backed up first), run install.ps1 from $repoHint. /kit:doctor lists them.")
        }

        if ($state.profile -eq 'personal') {
            $repo = Get-KitRepoStatus $state.repo
            if ($null -eq $repo) {
                $notes.Add("Can't find your kit repo at '$($state.repo)'. Clone it again and run install.ps1 -Profile personal from it.")
            } elseif ($repo.Dirty -or $repo.Ahead) {
                $notes.Add("Your kit repo has $($repo.Dirty) uncommitted change(s) and $($repo.Ahead) unpushed commit(s), so your other machines don't have them yet. Run: & '$($state.repo)\push.ps1'")
            } else { $lines.Add("OK   kit repo is clean and pushed") }

            $unshared = @(Get-KitUnshared $state)
            if ($unshared.Count) {
                $first = ($unshared[0] -split '/')[-1] -replace '\.md$', ''
                $notes.Add("Only on this machine (not in your kit): $($unshared -join ', '). To share one: & '$($state.repo)\push.ps1' -Adopt $first   (or add it to `"ignore`" in $KitStateFile)")
            }
        }

        if (-not $notes.Count) { $lines.Add('Nothing needs doing.') }
    }
} catch {
    $notes.Add("The kit's session check failed: $($_.Exception.Message). Run /kit:doctor for details.")
}

if ($Report) {
    $lines | ForEach-Object { Write-Output $_ }
    if ($notes.Count) { Write-Output ''; Write-Output 'Needs attention:'; $notes | ForEach-Object { Write-Output "- $_" } }
    exit 0
}

$out = [ordered]@{}
if ($notes.Count) { $out['systemMessage'] = 'kit: ' + ($notes -join "`n") }
if ($rules) { $out['hookSpecificOutput'] = [ordered]@{ hookEventName = 'SessionStart'; additionalContext = $rules } }
if ($out.Count) {
    if (-not (Get-Command ConvertTo-KitJson -ErrorAction SilentlyContinue)) {
        # lib failed to load: fall back to the built-in serializer for the error message.
        Write-Output ($out | ConvertTo-Json -Depth 5 -Compress)
    } else {
        Write-Output (ConvertTo-KitJson $out -Compact)
    }
}
exit 0

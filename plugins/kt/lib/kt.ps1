# Shared code for kt's hooks and the repo's install/push scripts. Dot-source it.
#
# What it does on this machine:
#   - merges the settings layers (layers/shared.json, plus layers/personal.json on the
#     owner's machines) into settings.json, key by key, never touching other keys;
#   - keeps a stable copy of the statusline under ~/.claude/kt (plugin files move on every
#     update, but settings.json needs a fixed path);
#   - works out what, if anything, the user needs to do (Get-KtNotices).
#
# Merge rule for a layer key: it is written when it is missing, or when the layer changed it
# since the last run and the user has not changed it themselves. A user's own value is never
# overwritten by the hook. install.ps1 -Profile personal passes -Force to take the layer's values.

$ErrorActionPreference = 'Stop'

$KtPluginRoot  = Split-Path $PSScriptRoot -Parent
$KtClaudeDir   = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }
$KtDir         = Join-Path $KtClaudeDir 'kt'
$KtStateFile   = Join-Path $KtDir 'state.json'
$KtSettings    = Join-Path $KtClaudeDir 'settings.json'
$KtMarketplace = 'claude-dotfiles'
$KtPluginId    = 'kt@claude-dotfiles'
$KtRepoSlug    = 'KaganTaylor/Claude-Dotfiles'

# Skills/agents/rules that other tools manage, or that an older version of this repo copied
# into ~/.claude by hand. The first list is never reported; the second is reported as leftovers.
$KtForeignSkills = @('synced', 'unity-cli', 'hf-cli')
$KtOldItems = @(
    'skills/orchestrate', 'skills/statusline-color', 'skills/statusline-config', 'skills/context7-mcp',
    'agents/fable-high.md', 'agents/haiku-high.md', 'agents/haiku-low.md', 'agents/haiku-medium.md',
    'agents/opus-high.md', 'agents/opus-medium.md', 'agents/opus-xhigh.md',
    'agents/sonnet-high.md', 'agents/sonnet-low.md', 'agents/sonnet-medium.md',
    'rules/context7.md', 'rules/subagent-presets.md', 'rules/subagent-model-label.md',
    'scripts/statusline.ps1', 'scripts/plan-subagents.ps1', 'scripts/subagent-statusline.ps1',
    'hooks/notify-attention.ps1', 'hooks/notify-stop.ps1'
)
# Settings values (compact JSON, matched as regex) that the old copy-based setup wrote.
$KtLegacyValues = @{ 'statusLine' = '\.claude/scripts/statusline\.ps1' }

# --- JSON ------------------------------------------------------------------------------

function Read-KtJson([string]$Path) {
    $raw = [IO.File]::ReadAllText($Path)
    if (-not $raw.Trim()) { return [pscustomobject]@{} }
    if ($PSVersionTable.PSEdition -eq 'Core') {
        # PowerShell 7 turns date-like strings into DateTime unless told not to.
        if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
            return $raw | ConvertFrom-Json -DateKind String
        }
        throw 'Run this with Windows PowerShell (powershell.exe), or PowerShell 7.5+.'
    }
    return $raw | ConvertFrom-Json
}

function Format-KtString([string]$s) {
    $sb = New-Object Text.StringBuilder
    [void]$sb.Append('"')
    foreach ($c in $s.ToCharArray()) {
        switch ($c) {
            '"'  { [void]$sb.Append('\"') }
            '\'  { [void]$sb.Append('\\') }
            "`n" { [void]$sb.Append('\n') }
            "`r" { [void]$sb.Append('\r') }
            "`t" { [void]$sb.Append('\t') }
            default {
                if ([int]$c -lt 0x20) { [void]$sb.AppendFormat('\u{0:x4}', [int]$c) }
                else { [void]$sb.Append($c) }
            }
        }
    }
    [void]$sb.Append('"')
    $sb.ToString()
}

function Test-KtObject($v) {
    $null -ne $v -and $v.GetType().FullName -eq 'System.Management.Automation.PSCustomObject'
}

# Two-space indented JSON, keeping key order (Windows PowerShell's ConvertTo-Json reindents
# oddly and escapes quotes, which would make every write a noisy diff).
function ConvertTo-KtJson($Value, [int]$Depth = 0, [switch]$Compact) {
    $nl   = if ($Compact) { '' } else { "`n" }
    $pad  = if ($Compact) { '' } else { '  ' * $Depth }
    $pad1 = if ($Compact) { '' } else { '  ' * ($Depth + 1) }
    $colon = if ($Compact) { ':' } else { ': ' }
    if ($null -eq $Value) { return 'null' }
    if ($Value -is [bool]) { return $(if ($Value) { 'true' } else { 'false' }) }
    if ($Value -is [string] -or $Value -is [char]) { return Format-KtString ([string]$Value) }
    if ($Value -is [double] -or $Value -is [single]) { return $Value.ToString('R', [Globalization.CultureInfo]::InvariantCulture) }
    if ($Value -is [ValueType] -and $Value -isnot [datetime]) { return ([IFormattable]$Value).ToString($null, [Globalization.CultureInfo]::InvariantCulture) }
    if ($Value -is [datetime]) { return Format-KtString ($Value.ToString('o')) }
    if ($Value -is [Collections.IDictionary]) {
        $keys = @($Value.Keys)
        if (-not $keys.Count) { return '{}' }
        $parts = foreach ($k in $keys) { $pad1 + (Format-KtString ([string]$k)) + $colon + (ConvertTo-KtJson $Value[$k] ($Depth + 1) -Compact:$Compact) }
        return '{' + $nl + ($parts -join (',' + $nl)) + $nl + $pad + '}'
    }
    if (Test-KtObject $Value) {
        $props = @($Value.PSObject.Properties)
        if (-not $props.Count) { return '{}' }
        $parts = foreach ($p in $props) { $pad1 + (Format-KtString $p.Name) + $colon + (ConvertTo-KtJson $p.Value ($Depth + 1) -Compact:$Compact) }
        return '{' + $nl + ($parts -join (',' + $nl)) + $nl + $pad + '}'
    }
    if ($Value -is [Collections.IEnumerable]) {
        $items = @($Value)
        if (-not $items.Count) { return '[]' }
        $parts = foreach ($i in $items) { $pad1 + (ConvertTo-KtJson $i ($Depth + 1) -Compact:$Compact) }
        return '[' + $nl + ($parts -join (',' + $nl)) + $nl + $pad + ']'
    }
    return Format-KtString ([string]$Value)
}

function Write-KtText([string]$Path, [string]$Text) {
    $dir = Split-Path $Path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}

# --- Dotted paths into a parsed settings object ------------------------------------------

function Get-KtPath($Obj, [string]$Path) {
    $cur = $Obj
    foreach ($part in $Path.Split('.')) {
        if (-not (Test-KtObject $cur)) { return @{ Found = $false } }
        $p = $cur.PSObject.Properties[$part]
        if ($null -eq $p) { return @{ Found = $false } }
        $cur = $p.Value
    }
    return @{ Found = $true; Value = $cur }
}

function Set-KtPath($Obj, [string]$Path, $Value) {
    $parts = $Path.Split('.')
    $cur = $Obj
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
        $p = $cur.PSObject.Properties[$parts[$i]]
        if ($null -eq $p -or -not (Test-KtObject $p.Value)) {
            $cur | Add-Member -NotePropertyName $parts[$i] -NotePropertyValue ([pscustomobject]@{}) -Force
            $p = $cur.PSObject.Properties[$parts[$i]]
        }
        $cur = $p.Value
    }
    $cur | Add-Member -NotePropertyName $parts[-1] -NotePropertyValue $Value -Force
}

function Remove-KtPath($Obj, [string]$Path) {
    $parts = $Path.Split('.')
    $parent = if ($parts.Count -gt 1) { (Get-KtPath $Obj ($parts[0..($parts.Count - 2)] -join '.')).Value } else { $Obj }
    if (Test-KtObject $parent) { $parent.PSObject.Properties.Remove($parts[-1]) }
}

# --- State ------------------------------------------------------------------------------

function Get-KtState {
    $s = $null
    if (Test-Path $KtStateFile) { try { $s = Read-KtJson $KtStateFile } catch { $s = $null } }
    if (-not (Test-KtObject $s)) { $s = [pscustomobject]@{} }
    foreach ($d in @(@('profile', 'shared'), @('repo', $null), @('applied', [pscustomobject]@{}), @('ignore', @()))) {
        if ($null -eq $s.PSObject.Properties[$d[0]]) { $s | Add-Member -NotePropertyName $d[0] -NotePropertyValue $d[1] }
    }
    if (-not (Test-KtObject $s.applied)) { $s.applied = [pscustomobject]@{} }
    return $s
}

function Save-KtState($State) { Write-KtText $KtStateFile ((ConvertTo-KtJson $State) + "`n") }

function Get-KtLayers($State) {
    $ktDirFwd = $KtDir.Replace('\', '/')
    $names = @('shared')
    if ($State.profile -eq 'personal') { $names += 'personal' }
    $merged = [ordered]@{}
    foreach ($n in $names) {
        $text = [IO.File]::ReadAllText((Join-Path $KtPluginRoot "layers\$n.json")).Replace('{{KT_DIR}}', $ktDirFwd)
        $layer = $text | ConvertFrom-Json
        foreach ($p in $layer.PSObject.Properties) {
            if ($p.Name -ne '_comment') { $merged[$p.Name] = $p.Value }
        }
    }
    return $merged
}

# --- Settings merge ---------------------------------------------------------------------

function Backup-KtFile([string]$Path, [string]$Label) {
    $dir = Join-Path $KtDir 'backups'
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $ext = [IO.Path]::GetExtension($Path)
    $dest = Join-Path $dir "$Label-$stamp$ext"
    for ($i = 2; Test-Path $dest; $i++) { $dest = Join-Path $dir "$Label-$stamp-$i$ext" }   # never overwrite a backup
    Copy-Item $Path $dest
    # Keep the newest 20 backups.
    Get-ChildItem $dir -File | Sort-Object LastWriteTime -Descending | Select-Object -Skip 20 | Remove-Item -Force
    return $dest
}

# Returns @{ Changed = keys written; Kept = keys where the user's own value was kept (first
# time only); Backup = path; Error = message }.
function Invoke-KtMerge {
    param($State, [switch]$Force)
    $result = @{ Changed = @(); Kept = @(); Backup = $null; Error = $null }
    $settings = [pscustomobject]@{}
    if (Test-Path $KtSettings) {
        try { $settings = Read-KtJson $KtSettings } catch {
            $result.Error = "settings.json is not valid JSON ($KtSettings), so kt left it alone. Fix or delete it, then start a new session."
            return $result
        }
        if (-not (Test-KtObject $settings)) { $settings = [pscustomobject]@{} }
    }
    $applied = $State.applied
    foreach ($entry in (Get-KtLayers $State).GetEnumerator()) {
        $key = $entry.Key
        $want = ConvertTo-KtJson $entry.Value -Compact
        $cur = Get-KtPath $settings $key
        $have = if ($cur.Found) { ConvertTo-KtJson $cur.Value -Compact } else { $null }
        $baseProp = $applied.PSObject.Properties[$key]
        $base = if ($baseProp) { [string]$baseProp.Value } else { $null }
        # A value an older version of this repo wrote counts as kt's, not the user's.
        if ($null -ne $have -and $KtLegacyValues.ContainsKey($key) -and $have -match $KtLegacyValues[$key]) { $base = $have }

        if ($have -ne $want) {
            if ($Force -or -not $cur.Found -or ($null -ne $base -and $have -eq $base)) {
                Set-KtPath $settings $key $entry.Value
                $result.Changed += $key
            } elseif ($base -ne $want) {
                $result.Kept += $key
            }
        }
        $applied | Add-Member -NotePropertyName $key -NotePropertyValue $want -Force
    }
    if ($result.Changed.Count) {
        if (Test-Path $KtSettings) { $result.Backup = Backup-KtFile $KtSettings 'settings' }
        Write-KtText $KtSettings ((ConvertTo-KtJson $settings) + "`n")
    }
    return $result
}

# --- Stable files under ~/.claude/kt ----------------------------------------------------

function Sync-KtFiles {
    if (-not (Test-Path $KtDir)) { New-Item -ItemType Directory -Path $KtDir -Force | Out-Null }
    $src = Join-Path $KtPluginRoot 'statusline'
    # The script is kt code: always the plugin's current version.
    $dst = Join-Path $KtDir 'statusline.ps1'
    $srcScript = Join-Path $src 'statusline.ps1'
    if (-not (Test-Path $dst) -or (Get-FileHash $dst).Hash -ne (Get-FileHash $srcScript).Hash) {
        Copy-Item $srcScript $dst -Force
    }
    # Preferences are the user's: carried over from the old location, else kt's defaults.
    foreach ($f in @('statusline-color.txt', 'statusline-config.json')) {
        $d = Join-Path $KtDir $f
        if (Test-Path $d) { continue }
        $old = Join-Path $KtClaudeDir "scripts\$f"
        if (Test-Path $old) { Copy-Item $old $d } else { Copy-Item (Join-Path $src $f) $d }
    }
    # /kt:doctor runs this; it points at wherever the plugin currently lives.
    $doctor = "# Written by the kt plugin. Runs kt's checks and prints a report.`n" +
              "& '$((Join-Path $KtPluginRoot 'hooks\session-start.ps1').Replace("'", "''"))' -Report`n"
    $doctorPath = Join-Path $KtDir 'doctor.ps1'
    if (-not (Test-Path $doctorPath) -or [IO.File]::ReadAllText($doctorPath) -ne $doctor) { Write-KtText $doctorPath $doctor }
}

# --- What needs doing ----------------------------------------------------------------------

function Get-KtLeftovers {
    $found = @()
    foreach ($rel in $KtOldItems) {
        if (Test-Path (Join-Path $KtClaudeDir $rel)) { $found += $rel }
    }
    if (Test-Path $KtSettings) {
        $raw = [IO.File]::ReadAllText($KtSettings)
        if ($raw -match 'plan-subagents\.ps1|System\.Windows\.Forms') { $found += 'settings.json hooks (notifications / plan reminder)' }
    }
    return $found
}

# Skills, agents and rules that exist only in this machine's ~/.claude (owner only).
function Get-KtUnshared($State) {
    $out = @()
    $ignore = @($KtForeignSkills) + @($State.ignore)
    foreach ($group in @('skills', 'agents', 'rules')) {
        $dir = Join-Path $KtClaudeDir $group
        if (-not (Test-Path $dir)) { continue }
        foreach ($item in Get-ChildItem $dir -Force) {
            $rel = "$group/$($item.Name)"
            if ($KtOldItems -contains $rel) { continue }
            if ($item.Name.StartsWith('.')) { continue }   # .trash and other hidden folders aren't skills
            if ($ignore -contains $item.Name -or $ignore -contains $rel) { continue }
            if ($group -eq 'skills' -and -not $item.PSIsContainer) { continue }
            $out += $rel
        }
    }
    return $out
}

function Get-KtRepoStatus([string]$Repo) {
    if (-not $Repo -or -not (Test-Path (Join-Path $Repo '.git'))) { return $null }
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        $dirty = @(& git -C $Repo status --porcelain 2>$null).Count
        $ahead = 0
        $n = (& git -C $Repo rev-list --count '@{u}..HEAD' 2>$null)
        if ($LASTEXITCODE -eq 0 -and $n) { $ahead = [int]$n }
    } finally { $ErrorActionPreference = $prev }
    return @{ Dirty = $dirty; Ahead = $ahead }
}

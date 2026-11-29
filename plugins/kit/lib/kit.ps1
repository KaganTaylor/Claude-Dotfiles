# Shared code for the kit's hooks and the repo's install/push scripts. Dot-source it.
#
# What it does on this machine:
#   - merges the settings layers (layers/shared.json, plus layers/personal.json on the
#     owner's machines) into settings.json, key by key, never touching other keys;
#   - keeps a stable copy of the statusline under ~/.claude/kit (plugin files move on every
#     update, but settings.json needs a fixed path);
#   - works out what, if anything, the user needs to do (Get-KitNotices).
#
# Merge rule for a layer key: it is written when it is missing, or when the layer changed it
# since the last run and the user has not changed it themselves. A user's own value is never
# overwritten by the hook. install.ps1 -Profile personal passes -Force to take the layer's values.

$ErrorActionPreference = 'Stop'

$KitPluginRoot  = Split-Path $PSScriptRoot -Parent
$KitClaudeDir   = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }
$KitDir         = Join-Path $KitClaudeDir 'kit'
$KitStateFile   = Join-Path $KitDir 'state.json'
$KitSettings    = Join-Path $KitClaudeDir 'settings.json'
$KitMarketplace = 'claude-dotfiles'
$KitPluginId    = 'kit@claude-dotfiles'
$KitRepoSlug    = 'KaganTaylor/Claude-Dotfiles'

# Skills/agents/rules that other tools manage, or that an older version of this repo copied
# into ~/.claude by hand. The first list is never reported; the second is reported as leftovers.
$KitForeignSkills = @('synced', 'unity-cli', 'hf-cli')
$KitOldItems = @(
    'skills/orchestrate', 'skills/statusline-color', 'skills/statusline-config', 'skills/context7-mcp',
    'agents/fable-high.md', 'agents/haiku-high.md', 'agents/haiku-low.md', 'agents/haiku-medium.md',
    'agents/opus-high.md', 'agents/opus-medium.md', 'agents/opus-xhigh.md',
    'agents/sonnet-high.md', 'agents/sonnet-low.md', 'agents/sonnet-medium.md',
    'rules/context7.md', 'rules/subagent-presets.md', 'rules/subagent-model-label.md',
    'scripts/statusline.ps1', 'scripts/plan-subagents.ps1', 'scripts/subagent-statusline.ps1',
    'hooks/notify-attention.ps1', 'hooks/notify-stop.ps1'
)
# Settings values (compact JSON, matched as regex) that the old copy-based setup wrote.
$KitLegacyValues = @{ 'statusLine' = '\.claude/scripts/statusline\.ps1' }

# --- JSON ------------------------------------------------------------------------------

function Read-KitJson([string]$Path) {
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

function Format-KitString([string]$s) {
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

function Test-KitObject($v) {
    $null -ne $v -and $v.GetType().FullName -eq 'System.Management.Automation.PSCustomObject'
}

# Two-space indented JSON, keeping key order (Windows PowerShell's ConvertTo-Json reindents
# oddly and escapes quotes, which would make every write a noisy diff).
function ConvertTo-KitJson($Value, [int]$Depth = 0, [switch]$Compact) {
    $nl   = if ($Compact) { '' } else { "`n" }
    $pad  = if ($Compact) { '' } else { '  ' * $Depth }
    $pad1 = if ($Compact) { '' } else { '  ' * ($Depth + 1) }
    $colon = if ($Compact) { ':' } else { ': ' }
    if ($null -eq $Value) { return 'null' }
    if ($Value -is [bool]) { return $(if ($Value) { 'true' } else { 'false' }) }
    if ($Value -is [string] -or $Value -is [char]) { return Format-KitString ([string]$Value) }
    if ($Value -is [double] -or $Value -is [single]) { return $Value.ToString('R', [Globalization.CultureInfo]::InvariantCulture) }
    if ($Value -is [ValueType] -and $Value -isnot [datetime]) { return ([IFormattable]$Value).ToString($null, [Globalization.CultureInfo]::InvariantCulture) }
    if ($Value -is [datetime]) { return Format-KitString ($Value.ToString('o')) }
    if ($Value -is [Collections.IDictionary]) {
        $keys = @($Value.Keys)
        if (-not $keys.Count) { return '{}' }
        $parts = foreach ($k in $keys) { $pad1 + (Format-KitString ([string]$k)) + $colon + (ConvertTo-KitJson $Value[$k] ($Depth + 1) -Compact:$Compact) }
        return '{' + $nl + ($parts -join (',' + $nl)) + $nl + $pad + '}'
    }
    if (Test-KitObject $Value) {
        $props = @($Value.PSObject.Properties)
        if (-not $props.Count) { return '{}' }
        $parts = foreach ($p in $props) { $pad1 + (Format-KitString $p.Name) + $colon + (ConvertTo-KitJson $p.Value ($Depth + 1) -Compact:$Compact) }
        return '{' + $nl + ($parts -join (',' + $nl)) + $nl + $pad + '}'
    }
    if ($Value -is [Collections.IEnumerable]) {
        $items = @($Value)
        if (-not $items.Count) { return '[]' }
        $parts = foreach ($i in $items) { $pad1 + (ConvertTo-KitJson $i ($Depth + 1) -Compact:$Compact) }
        return '[' + $nl + ($parts -join (',' + $nl)) + $nl + $pad + ']'
    }
    return Format-KitString ([string]$Value)
}

function Write-KitText([string]$Path, [string]$Text) {
    $dir = Split-Path $Path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}

# --- Dotted paths into a parsed settings object ------------------------------------------

function Get-KitPath($Obj, [string]$Path) {
    $cur = $Obj
    foreach ($part in $Path.Split('.')) {
        if (-not (Test-KitObject $cur)) { return @{ Found = $false } }
        $p = $cur.PSObject.Properties[$part]
        if ($null -eq $p) { return @{ Found = $false } }
        $cur = $p.Value
    }
    return @{ Found = $true; Value = $cur }
}

function Set-KitPath($Obj, [string]$Path, $Value) {
    $parts = $Path.Split('.')
    $cur = $Obj
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
        $p = $cur.PSObject.Properties[$parts[$i]]
        if ($null -eq $p -or -not (Test-KitObject $p.Value)) {
            $cur | Add-Member -NotePropertyName $parts[$i] -NotePropertyValue ([pscustomobject]@{}) -Force
            $p = $cur.PSObject.Properties[$parts[$i]]
        }
        $cur = $p.Value
    }
    $cur | Add-Member -NotePropertyName $parts[-1] -NotePropertyValue $Value -Force
}

function Remove-KitPath($Obj, [string]$Path) {
    $parts = $Path.Split('.')
    $parent = if ($parts.Count -gt 1) { (Get-KitPath $Obj ($parts[0..($parts.Count - 2)] -join '.')).Value } else { $Obj }
    if (Test-KitObject $parent) { $parent.PSObject.Properties.Remove($parts[-1]) }
}

# --- State ------------------------------------------------------------------------------

function Get-KitState {
    $s = $null
    if (Test-Path $KitStateFile) { try { $s = Read-KitJson $KitStateFile } catch { $s = $null } }
    if (-not (Test-KitObject $s)) { $s = [pscustomobject]@{} }
    foreach ($d in @(@('profile', 'shared'), @('repo', $null), @('applied', [pscustomobject]@{}), @('ignore', @()))) {
        if ($null -eq $s.PSObject.Properties[$d[0]]) { $s | Add-Member -NotePropertyName $d[0] -NotePropertyValue $d[1] }
    }
    if (-not (Test-KitObject $s.applied)) { $s.applied = [pscustomobject]@{} }
    return $s
}

function Save-KitState($State) { Write-KitText $KitStateFile ((ConvertTo-KitJson $State) + "`n") }

function Get-KitLayers($State) {
    $kitDirFwd = $KitDir.Replace('\', '/')
    $names = @('shared')
    if ($State.profile -eq 'personal') { $names += 'personal' }
    $merged = [ordered]@{}
    foreach ($n in $names) {
        $text = [IO.File]::ReadAllText((Join-Path $KitPluginRoot "layers\$n.json")).Replace('{{KIT_DIR}}', $kitDirFwd)
        $layer = $text | ConvertFrom-Json
        foreach ($p in $layer.PSObject.Properties) {
            if ($p.Name -ne '_comment') { $merged[$p.Name] = $p.Value }
        }
    }
    return $merged
}

# --- Settings merge ---------------------------------------------------------------------

function Backup-KitFile([string]$Path, [string]$Label) {
    $dir = Join-Path $KitDir 'backups'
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
function Invoke-KitMerge {
    param($State, [switch]$Force)
    $result = @{ Changed = @(); Kept = @(); Backup = $null; Error = $null }
    $settings = [pscustomobject]@{}
    if (Test-Path $KitSettings) {
        try { $settings = Read-KitJson $KitSettings } catch {
            $result.Error = "settings.json is not valid JSON ($KitSettings), so the kit left it alone. Fix or delete it, then start a new session."
            return $result
        }
        if (-not (Test-KitObject $settings)) { $settings = [pscustomobject]@{} }
    }
    $applied = $State.applied
    foreach ($entry in (Get-KitLayers $State).GetEnumerator()) {
        $key = $entry.Key
        $want = ConvertTo-KitJson $entry.Value -Compact
        $cur = Get-KitPath $settings $key
        $have = if ($cur.Found) { ConvertTo-KitJson $cur.Value -Compact } else { $null }
        $baseProp = $applied.PSObject.Properties[$key]
        $base = if ($baseProp) { [string]$baseProp.Value } else { $null }
        # A value an older version of this repo wrote counts as the kit's, not the user's.
        if ($null -ne $have -and $KitLegacyValues.ContainsKey($key) -and $have -match $KitLegacyValues[$key]) { $base = $have }

        if ($have -ne $want) {
            if ($Force -or -not $cur.Found -or ($null -ne $base -and $have -eq $base)) {
                Set-KitPath $settings $key $entry.Value
                $result.Changed += $key
            } elseif ($base -ne $want) {
                $result.Kept += $key
            }
        }
        $applied | Add-Member -NotePropertyName $key -NotePropertyValue $want -Force
    }
    if ($result.Changed.Count) {
        if (Test-Path $KitSettings) { $result.Backup = Backup-KitFile $KitSettings 'settings' }
        Write-KitText $KitSettings ((ConvertTo-KitJson $settings) + "`n")
    }
    return $result
}

# --- Stable files under ~/.claude/kit ----------------------------------------------------

function Sync-KitFiles {
    if (-not (Test-Path $KitDir)) { New-Item -ItemType Directory -Path $KitDir -Force | Out-Null }
    $src = Join-Path $KitPluginRoot 'statusline'
    # The script is kit code: always the plugin's current version.
    $dst = Join-Path $KitDir 'statusline.ps1'
    $srcScript = Join-Path $src 'statusline.ps1'
    if (-not (Test-Path $dst) -or (Get-FileHash $dst).Hash -ne (Get-FileHash $srcScript).Hash) {
        Copy-Item $srcScript $dst -Force
    }
    # Preferences are the user's: carried over from the old location, else the kit's defaults.
    foreach ($f in @('statusline-color.txt', 'statusline-config.json')) {
        $d = Join-Path $KitDir $f
        if (Test-Path $d) { continue }
        $old = Join-Path $KitClaudeDir "scripts\$f"
        if (Test-Path $old) { Copy-Item $old $d } else { Copy-Item (Join-Path $src $f) $d }
    }
    # /kit:doctor runs this; it points at wherever the plugin currently lives.
    $doctor = "# Written by the kit plugin. Runs the kit's checks and prints a report.`n" +
              "& '$((Join-Path $KitPluginRoot 'hooks\session-start.ps1').Replace("'", "''"))' -Report`n"
    $doctorPath = Join-Path $KitDir 'doctor.ps1'
    if (-not (Test-Path $doctorPath) -or [IO.File]::ReadAllText($doctorPath) -ne $doctor) { Write-KitText $doctorPath $doctor }
}

# --- What needs doing ----------------------------------------------------------------------

function Get-KitLeftovers {
    $found = @()
    foreach ($rel in $KitOldItems) {
        if (Test-Path (Join-Path $KitClaudeDir $rel)) { $found += $rel }
    }
    if (Test-Path $KitSettings) {
        $raw = [IO.File]::ReadAllText($KitSettings)
        if ($raw -match 'plan-subagents\.ps1|System\.Windows\.Forms') { $found += 'settings.json hooks (notifications / plan reminder)' }
    }
    return $found
}

# Skills, agents and rules that exist only in this machine's ~/.claude (owner only).
function Get-KitUnshared($State) {
    $out = @()
    $ignore = @($KitForeignSkills) + @($State.ignore)
    foreach ($group in @('skills', 'agents', 'rules')) {
        $dir = Join-Path $KitClaudeDir $group
        if (-not (Test-Path $dir)) { continue }
        foreach ($item in Get-ChildItem $dir -Force) {
            $rel = "$group/$($item.Name)"
            if ($KitOldItems -contains $rel) { continue }
            if ($ignore -contains $item.Name -or $ignore -contains $rel) { continue }
            if ($group -eq 'skills' -and -not $item.PSIsContainer) { continue }
            $out += $rel
        }
    }
    return $out
}

function Get-KitRepoStatus([string]$Repo) {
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

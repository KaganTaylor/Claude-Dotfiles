<#
.SYNOPSIS
  Claude Code status line: Model | Folder | Context | Session | Weekly, with
  colored progress bars. Reads the hook JSON payload from stdin.
  Color theme is read from statusline-color.txt (next to this script);
  change it with /kit:statusline-color. Falls back to "orange".
  Which segments/fields are shown is read from statusline-config.json
  (next to this script); change it with /kit:statusline-config.
#>

$ErrorActionPreference = "SilentlyContinue"

# Force UTF-8 output so block-drawing chars (bar cells) don't come out as
# U+FFFD replacement diamonds when the console codepage isn't UTF-8.
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = [Console]::OutputEncoding

$Esc = [char]27
$Reset = "$Esc[0m"
$Gray  = "$Esc[38;5;245m"
$BarEmpty = "$Esc[38;5;238m"

$Palette = @{
    gray     = $Gray
    orange   = "$Esc[38;5;173m"
    blue     = "$Esc[38;5;74m"
    teal     = "$Esc[38;5;66m"
    green    = "$Esc[38;5;71m"
    lavender = "$Esc[38;5;139m"
    rose     = "$Esc[38;5;132m"
    gold     = "$Esc[38;5;136m"
    slate    = "$Esc[38;5;60m"
    cyan     = "$Esc[38;5;37m"
}

$colorFile = Join-Path $PSScriptRoot "statusline-color.txt"
$colorName = "orange"
if (Test-Path $colorFile) {
    $stored = (Get-Content $colorFile -Raw -ErrorAction SilentlyContinue)
    if ($stored) { $stored = $stored.Trim().ToLower() }
    if ($stored -and $Palette.ContainsKey($stored)) { $colorName = $stored }
}
$Accent = $Palette[$colorName]

# --- Display config: which segments/fields to show ---
function Get-ConfigBool($obj, [string]$name, [bool]$default) {
    if ($null -eq $obj) { return $default }
    $prop = $obj.PSObject.Properties[$name]
    if ($null -eq $prop) { return $default }
    return [bool]$prop.Value
}

$configFile = Join-Path $PSScriptRoot "statusline-config.json"
$config = $null
if (Test-Path $configFile) {
    $configRaw = Get-Content $configFile -Raw -ErrorAction SilentlyContinue
    if ($configRaw) { $config = $configRaw | ConvertFrom-Json -ErrorAction SilentlyContinue }
}

# --- Layout presets (config key "layout"; see the statusline preview page) ---
# labels: text before each bar group; br: wrap reset times in (); week: weekly
# reset format (24h = "Mon 10:00", 12h = "Mon 10am", 12hnoday = "10am");
# sep: segment separator; lines: 1 = single line, 2 = model on its own line.
$Layouts = @{
    classic    = @{ labels = @("Context: ","Session: ","Week: "); week = "24h";      br = $true;  sep = " | "; lines = 1 }
    nolabels   = @{ labels = @("","","");                         week = "24h";      br = $true;  sep = " | "; lines = 1 }
    week12     = @{ labels = @("Context: ","Session: ","Week: "); week = "12h";      br = $true;  sep = " | "; lines = 1 }
    combo      = @{ labels = @("","","");                         week = "12h";      br = $true;  sep = " | "; lines = 1 }
    tight      = @{ labels = @("","","");                         week = "12hnoday"; br = $true;  sep = " | "; lines = 1 }
    tiny       = @{ labels = @("ctx ","5h ","7d ");               week = "12h";      br = $true;  sep = " | "; lines = 1 }
    nobrackets = @{ labels = @("","","");                         week = "12h";      br = $false; sep = " | "; lines = 1 }
    dot        = @{ labels = @("","","");                         week = "24hrev";      br = $false; dot = $true; sep = " | "; lines = 1 }
    bare       = @{ labels = @("","","");                         week = "12hnoday"; br = $false; sep = " | "; lines = 1 }
    twoline    = @{ labels = @("Context: ","Session: ","Week: "); week = "12h";      br = $true;  sep = " | "; lines = 2 }
}
$layoutName = "classic"
if ($config -and $config.layout -and $Layouts.ContainsKey([string]$config.layout)) { $layoutName = [string]$config.layout }
$Layout = $Layouts[$layoutName]

$ShowFolder  = Get-ConfigBool $config "folder" $false
$ShowModel   = Get-ConfigBool $config "model" $true
$ShowEffort  = Get-ConfigBool $config "effort" $true

$ShowContextBar     = Get-ConfigBool $config.context "bar" $true
$ShowContextTokens  = Get-ConfigBool $config.context "tokens" $true
$ShowContextPercent = Get-ConfigBool $config.context "percent" $true

$ShowSessionBar     = Get-ConfigBool $config.session "bar" $true
$ShowSessionPercent = Get-ConfigBool $config.session "percent" $true
$ShowSessionReset   = Get-ConfigBool $config.session "reset" $true

$ShowWeekBar     = Get-ConfigBool $config.week "bar" $true
$ShowWeekPercent = Get-ConfigBool $config.week "percent" $true
$ShowWeekReset   = Get-ConfigBool $config.week "reset" $true

$raw = [Console]::In.ReadToEnd()
$input_json = $raw | ConvertFrom-Json

$model = $input_json.model.display_name
if (-not $model) { $model = $input_json.model.id }
if (-not $model) { $model = "?" }

$effortLevel = $input_json.effort.level
if ($ShowEffort -and $effortLevel) { $model = "$model ($effortLevel)" }

$cwd = $input_json.cwd
$dir = if ($cwd) { Split-Path $cwd -Leaf } else { "?" }

# Rounds to $decimals places then strips trailing zeros (and a trailing "." if
# nothing survives after it), so "9.0" -> "9" and "9.76" stays "9.76".
function Format-Trimmed($n, $decimals) {
    $s = "{0:N$decimals}" -f $n
    if ($s -match '\.') { $s = $s.TrimEnd('0').TrimEnd('.') }
    return $s
}

function Format-Tokens($n) {
    if ($n -ge 1000000) { return "$(Format-Trimmed ($n / 1000000) 2)M" }
    if ($n -ge 1000)    { return "$(Format-Trimmed ($n / 1000) 1)k" }
    return "$n"
}

# 10-cell block bar; filled cells use the accent color, empty stay gray.
function Get-Bar($pct) {
    $barWidth = 10
    $cell = 100.0 / $barWidth
    $bar = ""
    for ($i = 0; $i -lt $barWidth; $i++) {
        $frac = ($pct - $i * $cell) / $cell
        if ($frac -ge 0.8) {
            $bar += "$Accent$([char]0x2588)$Reset"
        } elseif ($frac -ge 0.3) {
            $bar += "$Accent$([char]0x2584)$Reset"
        } else {
            $bar += "$BarEmpty$([char]0x2591)$Reset"
        }
    }
    return $bar
}

function Get-EmptyBar {
    return ($BarEmpty + ([string][char]0x2591 * 10) + $Reset)
}

function Wrap-Reset([string]$t) { if ($Layout.dot) { return "$([char]0xB7) $t" }; if ($Layout.br) { return "($t)" } else { return $t } }

# "10am" / "10:30am" style (minutes only when non-zero).
function Format-12h($dt) {
    $t = $dt.ToString("%h", [Globalization.CultureInfo]::InvariantCulture)
    if ($dt.Minute -ne 0) { $t += $dt.ToString(":mm") }
    return $t + $(if ($dt.Hour -ge 12) { "pm" } else { "am" })
}

# --- Context window: real token counts from context_window.total_input_tokens /
# context_window.context_window_size (per https://code.claude.com/docs/en/statusline).
# used_percentage in that same object is derived from input tokens only, so it
# agrees with this ratio - no baseline/estimate is assumed anywhere here.
$ctxWindow = $input_json.context_window
$ctxUsed   = $ctxWindow.total_input_tokens
$ctxSize   = $ctxWindow.context_window_size

$ctxParts = New-Object System.Collections.Generic.List[string]
if ($ctxUsed -ne $null -and $ctxSize) {
    $pct = ($ctxUsed / $ctxSize) * 100
    if ($ShowContextBar) { $ctxParts.Add("$(Get-Bar $pct)") }
    if ($ShowContextTokens) { $ctxParts.Add("$Gray$(Format-Tokens $ctxUsed)/$(Format-Tokens $ctxSize)$Reset") }
    if ($ShowContextPercent) { $ctxParts.Add("$Gray($(Format-Trimmed $pct 2)%)$Reset") }
} else {
    # total_input_tokens is genuinely null before the first API response in the
    # session (and again right after /compact) - a real "not yet", not a guess.
    $sizeStr = if ($ctxSize) { Format-Tokens $ctxSize } else { "?" }
    if ($ShowContextBar) { $ctxParts.Add("$(Get-EmptyBar)") }
    if ($ShowContextTokens) { $ctxParts.Add("${Gray}0/$sizeStr$Reset") }
    if ($ShowContextPercent) { $ctxParts.Add("${Gray}(0%)$Reset") }
}
$ctxStr = "$Gray$($Layout.labels[0])$Reset" + ($ctxParts -join " ")

# --- Session (5h) / Weekly (7d) rate limits ---
$rateLimits = $input_json.rate_limits

function Get-RateLimitPct($obj, [string[]]$keyHints) {
    if (-not $obj) { return $null }
    foreach ($prop in $obj.PSObject.Properties) {
        foreach ($hint in $keyHints) {
            if ($prop.Name -match $hint) {
                return $prop.Value.used_percentage
            }
        }
    }
    return $null
}

function Get-RateLimitResetsAt($obj, [string[]]$keyHints) {
    if (-not $obj) { return $null }
    foreach ($prop in $obj.PSObject.Properties) {
        foreach ($hint in $keyHints) {
            if ($prop.Name -match $hint) {
                return $prop.Value.resets_at
            }
        }
    }
    return $null
}

$sessionPct = Get-RateLimitPct $rateLimits @('5h', 'five_hour', 'session')
$weeklyPct  = Get-RateLimitPct $rateLimits @('7d', 'seven_day', 'week')
$sessionResetsAt = Get-RateLimitResetsAt $rateLimits @('5h', 'five_hour', 'session')
$weeklyResetsAt  = Get-RateLimitResetsAt $rateLimits @('7d', 'seven_day', 'week')

$sessionResetStr = if ($sessionResetsAt) { ([DateTimeOffset]::FromUnixTimeSeconds($sessionResetsAt).ToLocalTime().ToString("HH:mm")) } else { $null }
$weeklyResetStr = $null
if ($weeklyResetsAt) {
    $wdt = [DateTimeOffset]::FromUnixTimeSeconds($weeklyResetsAt).ToLocalTime()
    $day = $wdt.ToString("ddd", [Globalization.CultureInfo]::InvariantCulture)
    $weeklyResetStr = switch ($Layout.week) {
        "12h"      { "$day $(Format-12h $wdt)" }
        "12hnoday" { Format-12h $wdt }
        "24hrev"   { "$($wdt.ToString("HH:mm")) $day" }
        default    { $wdt.ToString("ddd HH:mm", [Globalization.CultureInfo]::InvariantCulture) }
    }
}

$sessionParts = New-Object System.Collections.Generic.List[string]
if ($sessionPct -ne $null) {
    if ($ShowSessionBar) { $sessionParts.Add("$(Get-Bar $sessionPct)") }
    if ($ShowSessionPercent) { $sessionParts.Add("$Gray$(Format-Trimmed $sessionPct 1)%$Reset") }
    if ($ShowSessionReset -and $sessionResetStr) { $sessionParts.Add("$Gray$(Wrap-Reset $sessionResetStr)$Reset") }
} else {
    if ($ShowSessionBar) { $sessionParts.Add("$(Get-EmptyBar)") }
    $sessionParts.Add("${Gray}-${Reset}")
}
$sessionStr = "$Gray$($Layout.labels[1])$Reset" + ($sessionParts -join " ")

$weeklyParts = New-Object System.Collections.Generic.List[string]
if ($weeklyPct -ne $null) {
    if ($ShowWeekBar) { $weeklyParts.Add("$(Get-Bar $weeklyPct)") }
    if ($ShowWeekPercent) { $weeklyParts.Add("$Gray$(Format-Trimmed $weeklyPct 1)%$Reset") }
    if ($ShowWeekReset -and $weeklyResetStr) { $weeklyParts.Add("$Gray$(Wrap-Reset $weeklyResetStr)$Reset") }
} else {
    if ($ShowWeekBar) { $weeklyParts.Add("$(Get-EmptyBar)") }
    $weeklyParts.Add("${Gray}-${Reset}")
}
$weeklyStr = "$Gray$($Layout.labels[2])$Reset" + ($weeklyParts -join " ")

$segments = New-Object System.Collections.Generic.List[string]
$head = New-Object System.Collections.Generic.List[string]
if ($ShowModel) { $head.Add("$Accent$model$Reset") }
if ($ShowFolder) { $head.Add("$Gray$dir$Reset") }
$sep = "$Gray$($Layout.sep)$Reset"
$body = @($ctxStr, $sessionStr, $weeklyStr)
if ($Layout.lines -eq 2) {
    if ($head.Count -gt 0) { Write-Host ($head -join $sep) }
    Write-Host ($body -join $sep)
} else {
    Write-Host ((@($head) + $body) -join $sep)
}

# Dot-sourced from the PowerShell profiles by setup.ps1 (Windows PowerShell 5.1 and 7+).
#
# Reports the current directory to Windows Terminal (OSC 9;9) on every prompt, so
# duplicateTab - bound to Ctrl+Shift+T by setup.ps1 - opens the new tab in this
# tab's directory instead of the profile's starting directory. While Claude Code is
# running in the tab, the last reported directory is the one Claude was started in.
#
# Wraps whatever prompt is already defined (e.g. oh-my-posh), so dot-source it last.

# Guard: dot-sourcing twice would make the prompt wrap (and call) itself forever.
if (-not $global:DotfilesInnerPrompt) {
    $global:DotfilesInnerPrompt = $function:prompt

    function global:prompt {
        $loc = $executionContext.SessionState.Path.CurrentLocation
        $osc = ""
        if ($loc.Provider.Name -eq "FileSystem") {
            $osc = "$([char]27)]9;9;`"$($loc.ProviderPath)`"$([char]27)\"
        }
        $inner = if ($global:DotfilesInnerPrompt) { & $global:DotfilesInnerPrompt } else { "PS $loc$('>' * ($nestedPromptLevel + 1)) " }
        "$osc$inner"
    }
}

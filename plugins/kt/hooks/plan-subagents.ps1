# UserPromptSubmit hook: in plan mode, remind the model to put the subagent breakdown
# (task -> subagent -> model/effort) into the plan. Prints nothing in any other mode, so
# normal prompts cost no tokens.
$raw = [Console]::In.ReadToEnd()
try { $mode = ($raw | ConvertFrom-Json).permission_mode } catch { exit 0 }
if ($mode -eq 'plan') {
    Write-Output 'When writing a plan, write which subagents you will use for what task(s) into the plan, noting the model/effort level of each (set via the `model` and `effort` parameters). Use the appropriate model/effort level for the assigned task(s), rather than spending tokens wastefully.'
}
exit 0

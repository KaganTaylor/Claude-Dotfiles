<#
.SYNOPSIS
  Turns Claude Code's built-in speech-to-text (/voice, hold Space to dictate) on or off on
  THIS machine only. kt never sets "voice", so shared or public machines stay without it.

  Audio is sent to Anthropic for transcription (nothing runs locally) and needs a claude.ai
  login, not an API key, Bedrock, Vertex or Foundry.

.USAGE
  ./enable-voice.ps1
  ./enable-voice.ps1 -Disable
#>
param([switch]$Disable)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'plugins\kt\lib\kt.ps1')

$settings = if (Test-Path $KtSettings) { Read-KtJson $KtSettings } else { [pscustomobject]@{} }
$on = [bool](Get-KtPath $settings 'voice.enabled').Value

if ($Disable) {
    if (-not $on) { Write-Host 'Voice dictation was not enabled.'; return }
    $null = Backup-KtFile $KtSettings 'settings'
    Remove-KtPath $settings 'voice'
    Remove-KtPath $settings 'voiceEnabled'
    Write-KtText $KtSettings ((ConvertTo-KtJson $settings) + "`n")
    Write-Host "Voice dictation disabled in $KtSettings"
    return
}

if ($on) { Write-Host "Voice dictation is already enabled in $KtSettings"; return }
if (Test-Path $KtSettings) { $null = Backup-KtFile $KtSettings 'settings' }
Set-KtPath $settings 'voice.enabled' $true
Write-KtText $KtSettings ((ConvertTo-KtJson $settings) + "`n")
Write-Host "Voice dictation enabled in $KtSettings"
Write-Host @"

Next:
  1. Allow microphone access: Settings > Privacy & security > Microphone > let desktop apps use it.
  2. Restart Claude Code, then hold Space to dictate. /voice toggles it.
"@

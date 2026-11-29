<#
.SYNOPSIS
  Turns Claude Code's built-in speech-to-text (/voice, hold Space to dictate) on or off on
  THIS machine only. The kit never sets "voice", so shared or public machines stay without it.

  Audio is sent to Anthropic for transcription (nothing runs locally) and needs a claude.ai
  login, not an API key, Bedrock, Vertex or Foundry.

.USAGE
  ./enable-voice.ps1
  ./enable-voice.ps1 -Disable
#>
param([switch]$Disable)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'plugins\kit\lib\kit.ps1')

$settings = if (Test-Path $KitSettings) { Read-KitJson $KitSettings } else { [pscustomobject]@{} }
$on = [bool](Get-KitPath $settings 'voice.enabled').Value

if ($Disable) {
    if (-not $on) { Write-Host 'Voice dictation was not enabled.'; return }
    $null = Backup-KitFile $KitSettings 'settings'
    Remove-KitPath $settings 'voice'
    Remove-KitPath $settings 'voiceEnabled'
    Write-KitText $KitSettings ((ConvertTo-KitJson $settings) + "`n")
    Write-Host "Voice dictation disabled in $KitSettings"
    return
}

if ($on) { Write-Host "Voice dictation is already enabled in $KitSettings"; return }
if (Test-Path $KitSettings) { $null = Backup-KitFile $KitSettings 'settings' }
Set-KitPath $settings 'voice.enabled' $true
Write-KitText $KitSettings ((ConvertTo-KitJson $settings) + "`n")
Write-Host "Voice dictation enabled in $KitSettings"
Write-Host @"

Next:
  1. Allow microphone access: Settings > Privacy & security > Microphone > let desktop apps use it.
  2. Restart Claude Code, then hold Space to dictate. /voice toggles it.
"@

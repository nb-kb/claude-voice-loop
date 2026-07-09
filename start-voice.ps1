# start-voice.ps1
# Launches the hands-free voice loop for Claude Code.
#
# Usage:  right-click > Run with PowerShell, or from a terminal:
#           powershell -ExecutionPolicy Bypass -File C:\Users\disco\.claude\voice\start-voice.ps1
#
# IMPORTANT: after it says READY, click back onto the Claude Code terminal
# window and keep it focused. The loop pastes your transcribed speech into
# whatever window is focused, so it must be Claude Code's window.
#
# Model accuracy vs speed: set VOICE_MODEL before launching.
#   tiny.en  = fastest, least accurate
#   base.en  = default, good balance
#   small.en = slower, most accurate
$ErrorActionPreference = 'Stop'

$venvPy = 'C:\Users\disco\.claude\voice\.venv\Scripts\python.exe'
$script = 'C:\Users\disco\.claude\voice\voice-loop.py'

if (-not (Test-Path $venvPy)) {
    Write-Host "Voice venv not found at $venvPy. Run the install step first." -ForegroundColor Red
    exit 1
}
if (-not $env:VOICE_MODEL) { $env:VOICE_MODEL = 'base.en' }
# Seconds of silence that close one CHUNK of speech. Pausing no longer sends
# the message -- say the end word ("over" by default, see VOICE_END_WORD) to
# send -- so this can be short for a snappy handoff after you say it.
if (-not $env:VOICE_PAUSE) { $env:VOICE_PAUSE = '1.5' }

Write-Host "Starting voice loop (model: $env:VOICE_MODEL). Ctrl+C to stop." -ForegroundColor Cyan
& $venvPy $script

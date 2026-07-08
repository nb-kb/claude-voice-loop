# speak-response.ps1
# Claude Code "Stop" hook: speaks Claude's last reply aloud via Windows TTS,
# then signals the hands-free voice loop (voice-loop.py) that it's the user's
# turn to talk.
#
# Turn-taking + feedback protection uses two files the loop watches:
#   speaking.lock  - present WHILE this script is speaking. The loop refuses to
#                    listen while it exists, and discards any capture that
#                    overlapped it. This stops the mic from hearing Claude's own
#                    TTS -- even across back-to-back replies.
#   turn.trigger   - written when speaking finishes: "your turn". Fired on EVERY
#                    exit path (even with nothing to speak) so the loop never
#                    stalls.
$ErrorActionPreference = 'SilentlyContinue'

$TriggerFile  = 'C:\Users\disco\.claude\voice\turn.trigger'
$SpeakingLock = 'C:\Users\disco\.claude\voice\speaking.lock'

function Ensure-Dir {
    $dir = Split-Path $TriggerFile
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
}

function Begin-Speaking {
    # Raise the lock right before TTS starts.
    try { Ensure-Dir; Set-Content -LiteralPath $SpeakingLock -Value '1' -Encoding ascii } catch { }
}

function Fire-Trigger {
    # Speaking is over: drop the lock, then hand the turn to the mic. Always
    # clears the lock so a crash mid-speech can't wedge the loop shut.
    try { if (Test-Path $SpeakingLock) { Remove-Item -LiteralPath $SpeakingLock -Force } } catch { }
    try {
        Ensure-Dir
        Set-Content -LiteralPath $TriggerFile -Value ([string](Get-Date).Ticks) -Encoding ascii
    } catch { }
}

$raw = [Console]::In.ReadToEnd()
if (-not $raw) { Fire-Trigger; exit 0 }
try { $data = $raw | ConvertFrom-Json } catch { Fire-Trigger; exit 0 }
$tp = $data.transcript_path
if (-not $tp -or -not (Test-Path $tp)) { Fire-Trigger; exit 0 }

# Walk the transcript backwards to find the most recent assistant text.
$text = $null
$lines = Get-Content -LiteralPath $tp
for ($i = $lines.Count - 1; $i -ge 0; $i--) {
  try { $obj = $lines[$i] | ConvertFrom-Json } catch { continue }
  $role = if ($obj.message) { $obj.message.role } else { $obj.role }
  if ($role -ne 'assistant') { continue }
  $content = if ($obj.message) { $obj.message.content } else { $obj.content }
  if ($content -is [string]) { $text = $content }
  else {
    $parts = @()
    foreach ($c in $content) { if ($c.type -eq 'text' -and $c.text) { $parts += $c.text } }
    if ($parts.Count) { $text = ($parts -join "`n") }
  }
  if ($text) { break }
}
if (-not $text) { Fire-Trigger; exit 0 }

# Clean the markdown into something pleasant to hear.
$t = $text
$t = [regex]::Replace($t, '(?s)```.*?```', ' . ')            # strip code blocks
$t = [regex]::Replace($t, '`[^`]*`', ' ')                     # strip inline code
$t = [regex]::Replace($t, 'https?://\S+', ' a link ')         # collapse URLs
$t = [regex]::Replace($t, '(?m)^\s*\|.*\|\s*$', ' ')          # strip table rows
$t = [regex]::Replace($t, '[#*_>`~|]+', ' ')                  # strip md symbols
$t = [regex]::Replace($t, '[^\x20-\x7E\r\n]', ' ')            # strip emoji / non-ascii
$t = [regex]::Replace($t, '\s+', ' ').Trim()
if ($t.Length -gt 700) { $t = $t.Substring(0, 700) + '. And there is more on screen.' }
if (-not $t) { Fire-Trigger; exit 0 }

Begin-Speaking
Add-Type -AssemblyName System.Speech
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$s.Rate = 1
$s.Speak($t)
$s.Dispose()

# Speaking is done -> drop the lock and hand the turn back to the user's mic.
Fire-Trigger
exit 0

# Hands-free voice loop for Claude Code

Talk to Claude Code and hear it talk back — with **no clicks between turns**.
Everything runs locally on this PC. No cloud, no API keys, no per-use cost.

## How it works

There are two halves, tied together by a tiny signal file so they take turns:

```
  You speak ─▶ voice-loop.py ─▶ pastes text + Enter into the focused
                (mic + whisper)   Claude Code terminal
                                        │
                                        ▼
                                 Claude replies
                                        │
                                        ▼
        speak-response.ps1  ◀── Claude Code "Stop" hook fires
        (Windows TTS reads the reply aloud)
                                        │
                 writes turn.trigger  ─┘   ← "your turn"
                                        │
                                        ▼
                 voice-loop.py sees the trigger and listens again
```

- **`voice-loop.py`** — listens to the mic and transcribes with a local
  [faster-whisper](https://github.com/SYSTRAN/faster-whisper) model. Pausing
  does **not** send — speech is buffered across pauses, and saying **"over"**
  at the end of a phrase stops listening and sends (the word is stripped from
  the message). It then pastes the text into whatever window is focused and
  presses Enter. If you forget to say "over", the buffered text is sent after
  30 s of silence anyway. After each turn it *waits* for the trigger file
  before listening again, so it never records while Claude is speaking.
- **`speak-response.ps1`** — the Claude Code `Stop` hook. Speaks Claude's reply
  via Windows TTS, then writes `turn.trigger` to hand the turn back to the mic.
- **`turn.trigger`** — the one-byte handoff. Written by the speak script,
  deleted by the loop. Not committed (see `.gitignore`).

Because Claude Code's built-in dictation cannot be started programmatically
(no CLI, SDK, socket, or hook can trigger it), this loop supplies its **own**
speech-to-text so it can re-arm listening on its own — which is what makes it
truly hands-free.

## Requirements / setup

Dependencies live in an isolated venv at `.venv/` (not committed). Recreate it
with [uv](https://docs.astral.sh/uv/):

```powershell
uv venv --python 3.12 C:\Users\disco\.claude\voice\.venv
uv pip install --python C:\Users\disco\.claude\voice\.venv\Scripts\python.exe `
    faster-whisper SpeechRecognition pyaudio pyautogui pyperclip
```

The `Stop` hook is registered in `C:\Users\disco\.claude\settings.json`:

```json
"hooks": { "Stop": [ { "hooks": [ { "type": "command",
  "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"C:\\Users\\disco\\.claude\\voice\\speak-response.ps1\"",
  "async": true } ] } ] }
```

## Usage

1. Start Claude Code in a terminal.
2. In a **second** window, launch the loop:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\Users\disco\.claude\voice\start-voice.ps1
   ```
3. When it prints `READY`, click back onto the **Claude Code** terminal and
   keep it focused. Speak — pause and think as long as you like — then say
   **"over"** to send. It types everything you said (minus the "over") and
   submits.
4. Claude answers out loud, then listening resumes automatically.
5. Stop the loop with `Ctrl+C` (or close its window).

## Tuning (environment variables)

| Variable            | Default   | Meaning                                                          |
|---------------------|-----------|------------------------------------------------------------------|
| `VOICE_MODEL`       | `base.en` | Whisper model: `tiny.en` / `base.en` / `small.en`.               |
| `VOICE_END_WORD`    | `over`    | Word that ends your turn and sends (stripped from the message).  |
| `VOICE_PAUSE`       | `1.0`     | Seconds of silence that close one chunk of speech (not a send).  |
| `VOICE_SEND_TIMEOUT`| `30`      | Silence seconds after which buffered speech sends without "over".|
| `VOICE_MAX_PHRASE`  | `45`      | Max seconds of one uninterrupted chunk.                          |

Example — more accurate model:
```powershell
$env:VOICE_MODEL = 'small.en'; .\start-voice.ps1
```

## Known limitations

- **Focus required.** The loop types into the focused window. If Claude Code
  isn't focused, text lands elsewhere. (Windows terminals reject background
  keystroke injection, so focus is the reliable path.)
- **First run downloads the model** (~140 MB for `base.en`) from Hugging Face.
- Whisper can hallucinate short filler on silence; common cases are filtered in
  `voice-loop.py` (`HALLUCINATIONS`).

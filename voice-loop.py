"""
Hands-free voice loop for Claude Code.

Flow (turn-taking):
  1. Listen to the mic until you stop talking (silence endpointing).
  2. Transcribe locally with faster-whisper (no cloud, no cost).
  3. Paste the text into the focused Claude Code terminal and press Enter.
  4. Wait for the "your turn" trigger file that speak-response.ps1 writes the
     instant it finishes speaking Claude's reply, then listen again.

Keep the Claude Code terminal window focused so the paste lands in the prompt.
Stop this loop with Ctrl+C or by closing its window.
"""

import os
import sys
import time
import tempfile

TRIGGER = r"C:\Users\disco\.claude\voice\turn.trigger"
MODEL_SIZE = os.environ.get("VOICE_MODEL", "base.en")  # tiny.en/base.en/small.en
PAUSE_SECONDS = float(os.environ.get("VOICE_PAUSE", "1.0"))
MAX_PHRASE = float(os.environ.get("VOICE_MAX_PHRASE", "45"))

# Whisper commonly hallucinates these on silence/noise. Drop them.
HALLUCINATIONS = {
    "", "you", "thank you.", "thank you", "thanks for watching!",
    "thanks for watching.", "bye.", "bye", ".", "so", "okay.", "okay",
    "please subscribe.", "subtitles by the amara.org community",
}


def log(msg):
    print(msg, flush=True)


def main():
    import speech_recognition as sr
    from faster_whisper import WhisperModel
    import pyautogui
    import pyperclip

    pyautogui.PAUSE = 0.03

    log(f"[voice] loading whisper model '{MODEL_SIZE}' (first run downloads it)...")
    model = WhisperModel(MODEL_SIZE, device="cpu", compute_type="int8")

    r = sr.Recognizer()
    r.pause_threshold = PAUSE_SECONDS
    r.dynamic_energy_threshold = True
    mic = sr.Microphone()
    log("[voice] calibrating for background noise (stay quiet a sec)...")
    with mic as source:
        r.adjust_for_ambient_noise(source, duration=1.0)

    def listen_once():
        with mic as source:
            audio = r.listen(source, phrase_time_limit=MAX_PHRASE)
        wav_bytes = audio.get_wav_data()
        tmp = os.path.join(tempfile.gettempdir(), "voice_turn.wav")
        with open(tmp, "wb") as f:
            f.write(wav_bytes)
        segments, _info = model.transcribe(
            tmp, language="en", vad_filter=True, beam_size=1
        )
        parts = [s.text.strip() for s in segments if s.no_speech_prob < 0.6]
        return " ".join(parts).strip()

    def send_text(text):
        prev = ""
        try:
            prev = pyperclip.paste()
        except Exception:
            pass
        pyperclip.copy(text)
        time.sleep(0.05)
        pyautogui.hotkey("ctrl", "v")
        time.sleep(0.15)
        pyautogui.press("enter")
        time.sleep(0.1)
        try:
            pyperclip.copy(prev)
        except Exception:
            pass

    def clear_trigger():
        try:
            os.remove(TRIGGER)
        except OSError:
            pass

    def wait_for_trigger():
        # Block until speak-response.ps1 signals Claude finished talking.
        while not os.path.exists(TRIGGER):
            time.sleep(0.15)
        clear_trigger()
        time.sleep(0.3)  # small breath so we don't clip your first word

    clear_trigger()
    log("[voice] READY. Waiting for Claude to finish speaking, then I'll listen.")

    # Always wait for the "your turn" trigger before listening, INCLUDING the
    # first turn. speak-response.ps1 fires the trigger when TTS finishes, so the
    # mic is only ever live while Claude is silent -- this prevents the loop from
    # hearing (and re-submitting) Claude's own spoken reply.
    prime = False
    while True:
        try:
            if not prime:
                wait_for_trigger()
            prime = False

            text = listen_once()
            low = text.lower().strip()
            if not low or low in HALLUCINATIONS or len(low) < 2:
                log(f"[voice] (ignored: {text!r})")
                prime = True  # listen again right away
                continue

            log(f"[voice] you said: {text}")
            send_text(text)
        except KeyboardInterrupt:
            log("\n[voice] stopped.")
            break
        except Exception as e:
            log(f"[voice] error: {e!r} -- re-listening")
            prime = True
            time.sleep(0.5)


if __name__ == "__main__":
    main()

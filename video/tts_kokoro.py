#!/usr/bin/env python3
"""Offline neural voice for the promo's voice-over, using Kokoro (open source, Apache-2.0).

Runs fully on your Mac — no account, no API, no cost. One-time setup:

    python3 -m venv .tts && .tts/bin/pip install kokoro-onnx soundfile
    curl -LO https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/kokoro-v1.0.onnx
    curl -LO https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/voices-v1.0.bin

Then:  KOKORO_DIR=<folder with those two files> .tts/bin/python video/tts_kokoro.py lines.json
where lines.json is [{"text": ..., "out": "line00.wav"}, ...]. Writes 24 kHz mono 16-bit WAVs.
"""
import json, os, sys
import soundfile as sf
from kokoro_onnx import Kokoro

d = os.environ.get("KOKORO_DIR", ".")
voice = os.environ.get("KOKORO_VOICE", "af_heart")
speed = float(os.environ.get("KOKORO_SPEED", "1.08"))
k = Kokoro(os.path.join(d, "kokoro-v1.0.onnx"), os.path.join(d, "voices-v1.0.bin"))
for job in json.load(open(sys.argv[1])):
    samples, sr = k.create(job["text"], voice=voice, speed=speed, lang="en-us")
    sf.write(job["out"], samples, sr, subtype="PCM_16")
    print("  tts", job["out"], "%.2fs" % (len(samples) / sr))

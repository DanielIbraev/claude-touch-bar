#!/usr/bin/env python3
"""Soundtrack for the ClaudeBar promo, made from scratch with the Python standard library:

  * a chill lo-fi chiptune bed (soft triangle bass, mellow pulse chords, gentle drums, vinyl crackle),
  * soft retro sound effects synced to the video (hammer clinks, clicks, blips),
  * a voice-over spoken by macOS's built-in voice (`say`), with the music ducking under it.

    python3 video/music.py build/video/timeline.json out.wav [video/narration.txt]
"""
import json, math, os, random, struct, subprocess, sys, wave

tl = json.load(open(sys.argv[1]))
OUT = sys.argv[2] if len(sys.argv) > 2 else "soundtrack.wav"
NARR = sys.argv[3] if len(sys.argv) > 3 else os.path.join(os.path.dirname(__file__), "narration.txt")
SR = 44100
LEN = tl["total"]
N = int(SR * LEN)
music = [0.0] * N
sfx = [0.0] * N
voice = [0.0] * N
random.seed(7)
scenes = tl["scenes"]
S = {}
for s in scenes: S.setdefault(s["kind"], s)


def freq(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def add(buf, start, dur, note, vol, w="square", duty=0.25, attack=0.004, release=0.06, vib=0.0, slide=0.0):
    f0 = freq(note); i0 = int(start * SR); phase = 0.0
    for k in range(int((dur + release) * SR)):
        i = i0 + k
        if i < 0: continue
        if i >= N: break
        t = k / SR
        f = f0 * (1 + vib * math.sin(2 * math.pi * 5 * t)) * (2 ** (slide * t))
        phase = (phase + f / SR) % 1.0
        if w == "square": s = 1.0 if phase < duty else -1.0
        elif w == "triangle": s = 4 * abs(phase - 0.5) - 1
        else: s = math.sin(2 * math.pi * phase)
        env = t / attack if t < attack else (1.0 if t < dur else max(0.0, 1 - (t - dur) / release))
        buf[i] += s * env * vol


def noise(buf, start, dur, vol, decay=30.0):
    i0 = int(start * SR)
    for k in range(int(dur * SR)):
        i = i0 + k
        if 0 <= i < N: buf[i] += (random.random() * 2 - 1) * vol * math.exp(-decay * k / SR)


# ---------------------------------------------------------------- music bed: lo-fi, 84 BPM, swung
BPM = 84
BEAT = 60 / BPM
# Fmaj7 · Em7 · Dm7 · Cmaj7 (a lazy descending loop)
CHORDS = [(41, [57, 60, 64, 65]), (40, [55, 59, 62, 64]), (38, [53, 57, 60, 62]), (36, [52, 55, 59, 60])]
MELODY = [76, None, 74, 72, None, 69, 72, None, 74, None, 72, 69, 67, None, 69, None]   # one note per 8th, gentle


def bed(t0, t1, drums=True, melody=True, level=1.0):
    bar = BEAT * 4
    t = t0
    while t < t1 - 1e-6:
        ci = int(round((t - t0) / bar)) % 4
        root, tones = CHORDS[ci]
        span = min(bar, t1 - t)
        # soft chord pad: low-duty pulses, slow attack
        for n in tones:
            add(music, t, span * 0.92, n, 0.018 * level, "square", duty=0.125, attack=0.08, release=0.35)
        # triangle bass on 1 and the "and" of 3
        add(music, t, BEAT * 1.6, root, 0.13 * level, "triangle", attack=0.01, release=0.12)
        if span > BEAT * 2.5: add(music, t + BEAT * 2.5, BEAT * 1.2, root + 7, 0.09 * level, "triangle", release=0.1)
        for b in range(4):
            bt = t + b * BEAT
            if bt >= t1: break
            if drums:
                if b in (0, 2): add(music, bt, 0.09, 33, 0.16 * level, "sine", attack=0.002, release=0.08, slide=-2.5)   # warm kick
                if b in (1, 3): noise(music, bt, 0.10, 0.035 * level, decay=40)                                         # brushed snare
                for h in (0, 1):                                                                                        # swung hats
                    noise(music, bt + h * BEAT * 0.62, 0.03, 0.012 * level, decay=160)
            if melody:
                for h in (0, 1):
                    n = MELODY[(int(round((bt - t0) / BEAT)) * 2 + h) % len(MELODY)]
                    if n: add(music, bt + h * BEAT * 0.62, BEAT * 0.5, n, 0.022 * level, "triangle", attack=0.02, release=0.25, vib=0.004)
        t += bar


def blip(t, n=84, v=0.03): add(sfx, t, 0.035, n, v, "square", duty=0.5, release=0.02)
def chime(t, ns, step=0.08, v=0.035):
    for j, n in enumerate(ns): add(sfx, t + j * step, step * 1.4, n, v, "triangle", release=0.25)


hook, before = scenes[0], scenes[1]
build = scenes[2]
end = S["end"]

# ---- hook + before: just a warm pad and soft typing; a little "meh" ----
add(music, 0.0, before["end"] - 0.2, 53, 0.04, "triangle", attack=0.6, release=0.6)
add(music, 0.0, before["end"] - 0.2, 60, 0.02, "triangle", attack=0.8, release=0.6)
for j in range(len("Got a MacBook?")): blip(0.15 + j / 22, 88 + (j % 3) * 2, 0.014)
for j in range(len("Use Claude?")): blip(1.15 + j / 22, 91 + (j % 3) * 2, 0.014)
b = before["start"]
add(sfx, b + 1.1, 0.4, 55, 0.025, "square", duty=0.5, vib=0.02, slide=-0.35)
for k in range(5): noise(sfx, b + 1.6 + k * 0.05, 0.03, 0.025, decay=70)

# ---- the bed runs from Clawd's build to the end card ----
bed(build["start"], end["start"] + 0.2, drums=True, melody=False, level=0.8)

# ---- build: soft wooden clinks, a glow shimmer, a little boing on landing ----
for t in tl["impacts"]:
    add(sfx, t, 0.02, 91, 0.028, "triangle", release=0.06); noise(sfx, t, 0.03, 0.03, decay=110)
for j, n in enumerate([72, 76, 79, 84, 88]): add(sfx, tl["glow"] + j * 0.07, 0.1, n, 0.022, "sine", release=0.3)
add(sfx, tl["land"], 0.1, 62, 0.035, "triangle", slide=2.0)
chime(tl["land"] + 0.12, [72, 79, 84], step=0.08, v=0.03)

# ---- montage (scenes 3–7) + tap-to-expand (8–10): melody joins; one gentle chime per beat ----
beats = [s for s in scenes if s["kind"] == "bar"][1:]
bed(beats[0]["start"], beats[-1]["end"], drums=False, melody=True, level=0.9)
for s in beats: blip(s["start"], 88, 0.018)
done = beats[0]["start"] + (beats[0]["end"] - beats[0]["start"]) / 2
chime(done, [72, 76, 79, 84])                                   # ✓ done
chime(beats[4]["start"] + 0.5, [67, 72, 76, 79, 84], step=0.06)  # focus done 🎉

# ---- editor: mouse clicks ----
for t in tl["clicks"]:
    noise(sfx, t, 0.015, 0.06, decay=320); add(sfx, t + 0.015, 0.04, 84, 0.018, "sine", release=0.05)

# ---- 48 widgets: a soft rising ripple ----
c = S["carousel"]
for k in range(24): blip(c["start"] + k * 1.6 / 24, 72 + k, 0.012)

# ---- notch: a soft whoosh + ding ----
isl = S["island"]
for k in range(int(0.45 * SR)):
    i = int(isl["start"] * SR) + k
    if i < N: sfx[i] += (random.random() * 2 - 1) * 0.03 * math.sin(math.pi * k / SR / 0.45)
chime(isl["start"] + 0.9, [79, 84, 88], step=0.08, v=0.03)

# ---- end: a held Fmaj7 and Clawd's little sign-off ----
en = end["start"]
for nn in [41, 53, 57, 60, 64]: add(music, en + 0.05, 2.6, nn, 0.05 if nn < 50 else 0.022, "triangle", attack=0.05, release=1.2)
chime(en + 0.15, [69, 72, 76, 81], step=0.11, v=0.03)

# ---- vinyl crackle under everything after the intro ----
for i in range(int(build["start"] * SR), N):
    if random.random() < 0.0009: music[i] += (random.random() * 2 - 1) * 0.05
    music[i] += (random.random() * 2 - 1) * 0.0025

# ---- lo-fi: gentle low-pass on the music bus ----
a = 1 - math.exp(-2 * math.pi * 2400 / SR)
y = 0.0
for i in range(N):
    y += a * (music[i] - y); music[i] = y

# ---------------------------------------------------------------- voice-over
def say_line(text, path):
    for _ in range(3):
        try:
            subprocess.run(["say", "-v", "Samantha", "-r", "192", "-o", path, "--file-format=WAVE", "--data-format=LEI16@22050", text],
                           timeout=25, check=True)
            return True
        except Exception as e:
            print("  say retry:", e)
    return False


def load_wav(path):
    with wave.open(path) as w:
        sr, n = w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    xs = [v / 32768 for v in struct.unpack("<%dh" % n, raw)]
    if sr == SR: return xs
    ratio = sr / SR                                   # linear resample to 44.1 kHz
    return [xs[min(len(xs) - 1, int(j * ratio))] * (1 - (j * ratio) % 1) + xs[min(len(xs) - 1, int(j * ratio) + 1)] * ((j * ratio) % 1)
            for j in range(int(len(xs) / ratio))]


VGAIN = 1.0
vo_dir = os.path.join(os.path.dirname(OUT) or ".", "vo")
os.makedirs(vo_dir, exist_ok=True)
lines = []
if os.path.exists(NARR) and "--no-voice" not in sys.argv:
    for raw in open(NARR):
        raw = raw.strip()
        if not raw or raw.startswith("#"): continue
        head, text = raw.split("|", 1)
        si, off = head.split()
        lines.append((scenes[int(si)]["start"] + float(off), text.strip()))

# Voice: Kokoro (offline neural TTS, see video/tts_kokoro.py) when KOKORO_PY + KOKORO_DIR are set, else macOS `say`.
KPY, KDIR = os.environ.get("KOKORO_PY"), os.environ.get("KOKORO_DIR")
engine = ("kokoro:" + os.environ.get("KOKORO_VOICE", "af_heart") + ":" + os.environ.get("KOKORO_SPEED", "1.08")) if KPY and KDIR else "say:Samantha"
paths = [os.path.join(vo_dir, "line%02d.wav" % k) for k in range(len(lines))]
tag = lambda text: engine + "|" + text
stale = [k for k, (_, text) in enumerate(lines)
         if not (os.path.exists(paths[k]) and os.path.exists(paths[k] + ".txt") and open(paths[k] + ".txt").read() == tag(text))]
if stale and engine.startswith("kokoro"):
    jobs = os.path.join(vo_dir, "jobs.json")
    json.dump([{"text": lines[k][1], "out": paths[k]} for k in stale], open(jobs, "w"))
    subprocess.run([KPY, os.path.join(os.path.dirname(os.path.abspath(__file__)), "tts_kokoro.py"), jobs], check=True, timeout=600)
    for k in stale: open(paths[k] + ".txt", "w").write(tag(lines[k][1]))
    stale = []
for k in stale:
    if say_line(lines[k][1], paths[k]): open(paths[k] + ".txt", "w").write(tag(lines[k][1]))

cursor = 0.0
spans = []
for k, (t, text) in enumerate(lines):
    path = paths[k]
    if not os.path.exists(path): continue
    xs = load_wav(path)
    while xs and abs(xs[0]) < 0.004: xs.pop(0)          # trim leading silence so lines land on cue
    pk = max((abs(v) for v in xs), default=0)
    if pk > 0: xs = [v * 0.85 / pk for v in xs]          # every line at the same level
    t = max(t, cursor + 0.12)                        # never talk over the previous line
    i0 = int(t * SR)
    for j, v in enumerate(xs):
        if i0 + j < N: voice[i0 + j] += v * VGAIN
    cursor = t + len(xs) / SR
    spans.append((t, cursor))
    print("  vo %5.2f–%5.2f  %s" % (t, cursor, text))
    if cursor > LEN: print("  ! line runs past the end of the video")

# ---------------------------------------------------------------- mix: duck the music under the voice
duck = [1.0] * N
for (a0, a1) in spans:
    for i in range(max(0, int((a0 - 0.25) * SR)), min(N, int((a1 + 0.35) * SR))): duck[i] = 0.42
g = 1.0
for i in range(N):                                    # smooth the ducking (≈80 ms)
    g += (duck[i] - g) * 0.0003
    duck[i] = g

out = []
for i in range(N):
    t = i / SR
    fade = min(1.0, (LEN - t) / 1.0) if t > LEN - 1.0 else 1.0
    m = math.tanh((music[i] * duck[i] * 1.6 + sfx[i] * 1.2)) * 0.8
    out.append(max(-1, min(1, (m + voice[i]) * fade)))
with wave.open(OUT, "w") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in out))
print("wrote", OUT)

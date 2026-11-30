#!/usr/bin/env python3
"""Original 8-bit soundtrack + sound effects for the ClaudeBar promo, synthesised from scratch
(square/triangle/sine waves + noise, Python standard library only). Every effect is synced to the
video through the timeline the renderer exports (scene starts, hammer hits, clicks…).

    python3 video/music.py build/video/timeline.json out.wav
"""
import json, math, random, struct, sys, wave

tl = json.load(open(sys.argv[1]))
OUT = sys.argv[2] if len(sys.argv) > 2 else "soundtrack.wav"
SR = 44100
LEN = tl["total"]
N = int(SR * LEN)
mix = [0.0] * N
random.seed(11)
S = {s["kind"]: s for s in tl["scenes"]}
bars = [s for s in tl["scenes"] if s["kind"] == "bar"]          # build, then the montage beats
build, montage = bars[0], bars[1:]


def freq(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def add(start, dur, note, vol, w="square", duty=0.25, attack=0.004, release=0.06, vib=0.0, slide=0.0):
    f0 = freq(note); i0 = int(start * SR); phase = 0.0
    for k in range(int((dur + release) * SR)):
        i = i0 + k
        if i < 0: continue
        if i >= N: break
        t = k / SR
        f = f0 * (1 + vib * math.sin(2 * math.pi * 6 * t)) * (2 ** (slide * t))
        phase = (phase + f / SR) % 1.0
        s = (1.0 if phase < duty else -1.0) if w == "square" else (4 * abs(phase - 0.5) - 1 if w == "triangle" else math.sin(2 * math.pi * phase))
        env = min(1.0, t / attack) if t < attack else (1.0 if t < dur else max(0.0, 1 - (t - dur) / release))
        mix[i] += s * env * vol


def noise(start, dur, vol, decay=30.0):
    i0 = int(start * SR)
    for k in range(int(dur * SR)):
        i = i0 + k
        if 0 <= i < N:
            mix[i] += (random.random() * 2 - 1) * vol * math.exp(-decay * k / SR)


BEAT = 60 / 128
CHORDS = [(45, [57, 60, 64, 69]), (41, [53, 57, 60, 65]), (48, [60, 64, 67, 72]), (43, [55, 59, 62, 67])]   # Am F C G


def groove(t0, t1, bass=True, drums=True, arp=0.045, lead=False):
    step, t, i = BEAT / 2, t0, 0
    while t < t1 - 1e-6:
        root, tones = CHORDS[int((t - t0) / (BEAT * 4)) % 4]
        add(t, step * 0.7, tones[i % 4] + 12, arp, "square", duty=0.125, release=0.025)
        if bass and i % 2 == 0: add(t, step * 1.5, root, 0.12, "triangle", release=0.03)
        if drums:
            if i % 4 == 0: noise(t, 0.14, 0.09, decay=22); add(t, 0.06, 36, 0.12, "sine", slide=-3)   # kick
            if i % 4 == 2: noise(t, 0.12, 0.06, decay=35)                                           # snare-ish
            if i % 2 == 1: noise(t, 0.04, 0.025, decay=120)                                         # hat
        if lead and i % 2 == 0:
            mel = [76, 79, 81, 84, 81, 79, 76, 72]
            add(t, step * 0.9, mel[(i // 2) % 8], 0.04, "square", duty=0.5, vib=0.005)
        t += step; i += 1


def blip(t, n=84, v=0.06): add(t, 0.04, n, v, "square", duty=0.5, release=0.015)
def jingle(t, ns, step=0.08, v=0.08):
    for j, n in enumerate(ns): add(t + j * step, step * 0.9, n, v, "square", duty=0.25, release=0.05)


# ---- hook: typing blips + a soft pad ----
for j in range(len("Got a MacBook?")): blip(0.15 + j / 22, 88 + (j % 3) * 2, 0.035)
for j in range(len("Use Claude?")): blip(1.15 + j / 22, 91 + (j % 3) * 2, 0.035)
add(0.0, 2.3, 57, 0.03, "triangle", release=0.3)

# ---- before: a deflated "meh", then glitch ----
b = S["before"]["start"]
add(b + 0.9, 0.22, 55, 0.06, "square", duty=0.5, vib=0.03); add(b + 1.15, 0.45, 53, 0.06, "square", duty=0.5, vib=0.03, slide=-0.4)
for k in range(10): noise(b + 1.55 + k * 0.045, 0.04, 0.08, decay=60); blip(b + 1.55 + k * 0.045, random.choice([40, 52, 64, 76, 88]), 0.04)

# ---- build: groove kicks in; hammer clinks; glow shimmer; landing boing ----
groove(build["start"], build["end"], arp=0.035)
for t in tl["impacts"]:
    add(t, 0.03, 96, 0.07, "square", duty=0.5, release=0.04); noise(t, 0.05, 0.07, decay=80)      # clink
for j, n in enumerate([72, 76, 79, 84, 88, 91]): add(tl["glow"] + j * 0.06, 0.12, n, 0.05, "sine", release=0.2)
add(tl["land"], 0.12, 60, 0.08, "square", duty=0.5, slide=2.5)                                    # boing
jingle(tl["land"] + 0.12, [72, 79, 84], step=0.07, v=0.06)

# ---- montage: full groove + lead; one sting per beat ----
groove(montage[0]["start"], montage[-1]["end"], lead=True, arp=0.05)
for s in montage: blip(s["start"], 88, 0.045); blip(s["start"] + 0.05, 91, 0.04)                 # clock flip
done = montage[0]["start"] + (montage[0]["end"] - montage[0]["start"]) / 2
jingle(done, [72, 76, 79, 84])                                                                    # ✓ done
for k in range(3): add(montage[2]["start"] + 0.1 + k * 0.16, 0.08, 81, 0.06, "square", duty=0.5)   # needs you
for k in range(6): add(montage[3]["start"] + 0.1 + k * 0.045, 0.04, 72 + k * 2, 0.045, "square")  # charging
jingle(montage[4]["start"] + 0.45, [67, 72, 76, 79, 84], step=0.06)                               # focus done

# ---- editor: lighter groove, mouse clicks ----
e = S["editor"]
groove(e["start"], e["end"], drums=False, arp=0.04)
for t in tl["clicks"]:
    noise(t, 0.02, 0.12, decay=300); add(t + 0.02, 0.05, 84, 0.04, "sine", release=0.05)

# ---- 48 widgets: rising ticks ----
c = S["carousel"]
n = 47
for k in range(n): blip(c["start"] + k * 1.75 / n, 72 + int(k * 24 / n), 0.035)
noise(c["start"], c["end"] - c["start"], 0.015, decay=0.5)

# ---- notch: whoosh + ding ----
isl = S["island"]
groove(isl["start"], isl["end"], drums=False, bass=True, arp=0.03)
for k in range(int(0.45 * SR)):
    i = int(isl["start"] * SR) + k
    if i < N: mix[i] += (random.random() * 2 - 1) * 0.06 * math.sin(math.pi * k / SR / 0.45)
jingle(isl["start"] + 0.9, [79, 84, 88], step=0.07, v=0.07)

# ---- end: final chord + Clawd's jingle ----
en = S["end"]["start"]
for nn in [45, 57, 60, 64, 69]: add(en + 0.05, 2.4, nn, 0.045, "triangle" if nn < 57 else "square", duty=0.25, release=1.0)
jingle(en + 0.1, [69, 72, 76, 81], step=0.1, v=0.07)

# ---- master ----
for i in range(N):
    t = i / SR
    g = min(1.0, (LEN - t) / 0.9) if t > LEN - 0.9 else 1.0
    mix[i] = math.tanh(mix[i] * g * 1.5) * 0.85
with wave.open(OUT, "w") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, v)) * 32767)) for v in mix))
print("wrote", OUT)

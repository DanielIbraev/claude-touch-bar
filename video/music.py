#!/usr/bin/env python3
"""Original 8-bit soundtrack + sound effects for "A Day with Clawd", synthesised from scratch
(square/triangle/sine waves + noise, Python standard library only). Timings match DayWithClawd.swift.

    python3 video/music.py out.wav
"""
import math, random, struct, sys, wave

SR = 44100
LEN = 37.5
N = int(SR * LEN)
mix = [0.0] * N
random.seed(7)


def freq(note):  # MIDI note -> Hz
    return 440.0 * 2 ** ((note - 69) / 12)


def add(start, dur, note, vol, wave_="square", duty=0.25, attack=0.004, release=0.08, vibrato=0.0, slide=0.0):
    f0 = freq(note)
    i0 = int(start * SR)
    n = int((dur + release) * SR)
    phase = 0.0
    for k in range(n):
        i = i0 + k
        if i >= N:
            break
        t = k / SR
        f = f0 * (1 + vibrato * math.sin(2 * math.pi * 5.5 * t)) * (2 ** (slide * t))
        phase = (phase + f / SR) % 1.0
        if wave_ == "square":
            s = 1.0 if phase < duty else -1.0
        elif wave_ == "triangle":
            s = 4 * abs(phase - 0.5) - 1
        else:
            s = math.sin(2 * math.pi * phase)
        env = min(1.0, t / attack) if t < attack else (1.0 if t < dur else max(0.0, 1 - (t - dur) / release))
        mix[i] += s * env * vol


def noise(start, dur, vol, decay=30.0):
    i0 = int(start * SR)
    for k in range(int(dur * SR)):
        i = i0 + k
        if i >= N:
            break
        t = k / SR
        mix[i] += (random.random() * 2 - 1) * vol * math.exp(-decay * t)


BPM = 112
BEAT = 60 / BPM
# C – Am – F – G
CHORDS = [(48, [60, 64, 67, 72]), (45, [57, 60, 64, 69]), (41, [53, 57, 60, 65]), (43, [55, 59, 62, 67])]


def groove(t0, t1, bass=True, hats=True, arp_vol=0.05, lead=False):
    t = t0
    step = BEAT / 2  # eighth notes
    i = 0
    while t < t1 - 1e-6:
        bar = int((t - 0) / (BEAT * 4)) % 4
        root, tones = CHORDS[bar]
        add(t, step * 0.8, tones[i % 4] + 12, arp_vol, "square", duty=0.125, release=0.03)
        if bass and i % 2 == 0:
            add(t, step * 1.6, root, 0.11, "triangle", release=0.04)
        if hats and i % 2 == 1:
            noise(t, 0.05, 0.035, decay=90)
        if hats and i % 4 == 0:
            noise(t, 0.12, 0.05, decay=25)  # soft kick-ish thump
        if lead and i % 4 == 0:
            melody = [76, 79, 81, 79, 76, 74, 72, 74]
            add(t, step * 1.7, melody[(i // 4) % len(melody)], 0.045, "square", duty=0.5, vibrato=0.006, release=0.06)
        t += step
        i += 1


# ---- music bed -------------------------------------------------------------
groove(1.0, 6.0, bass=False, hats=False, arp_vol=0.035)           # morning: gentle arpeggio as the bar builds
groove(6.0, 11.4)                                                  # working
groove(11.4, 15.0, lead=True, arp_vol=0.055)                       # lunch: add a melody
groove(15.0, 24.2)                                                 # afternoon
groove(24.2, 26.8, bass=False, hats=False, arp_vol=0.03)           # night: hush
for j, n in enumerate([84, 79, 76, 72, 67, 64, 60]):               # lullaby as Clawd falls asleep
    add(26.9 + j * 0.42, 0.35, n, 0.05, "sine", release=0.5)
groove(30.0, 33.2, hats=False, arp_vol=0.04)                       # the notch

# ---- sound effects ---------------------------------------------------------
def blip(t, note=84, vol=0.07):
    add(t, 0.05, note, vol, "square", duty=0.5, release=0.02)

def jingle(t, notes, step=0.09, vol=0.09):
    for j, n in enumerate(notes):
        add(t + j * step, step * 0.9, n, vol, "square", duty=0.25, release=0.05)

for j, n in enumerate([60, 67, 72, 76, 79, 84]):                   # power-on chime
    add(1.0 + j * 0.06, 0.5 - j * 0.04, n, 0.06, "sine", release=0.4)
for t in [6.0, 11.4, 15.0, 17.6, 21.6, 24.2, 26.8]:                # clock flips
    blip(t, 88, 0.05); blip(t + 0.06, 91, 0.04)
jingle(9.0, [72, 76, 79, 84, 79, 84])                              # ✓ done
for t in [15.1, 15.45, 16.2, 16.55]:                               # needs you
    add(t, 0.12, 81, 0.07, "square", duty=0.5, release=0.02)
add(17.7, 0.5, 64, 0.05, "square", duty=0.5, vibrato=0.03, slide=-0.6)   # low battery droop
noise(19.6, 0.04, 0.12, decay=200)                                 # plug-in click
for j in range(6):                                                 # charging rise
    add(19.65 + j * 0.05, 0.05, 72 + j * 2, 0.05, "square", duty=0.25, release=0.02)
for j in range(6):                                                 # focus tick-tock
    blip(21.7 + j * 0.27, 96 if j % 2 == 0 else 91, 0.03)
jingle(23.2, [67, 72, 76, 79, 84], step=0.08)                      # focus done
for k in range(int(0.45 * SR)):                                    # notch whoosh
    i = int(30.0 * SR) + k
    t = k / SR
    mix[i] += (random.random() * 2 - 1) * 0.06 * math.sin(math.pi * t / 0.45)
jingle(31.1, [79, 84, 88], step=0.07, vol=0.08)                    # island ding
for n in [48, 60, 64, 67, 72]:                                     # final chord
    add(33.25, 2.6, n, 0.045, "triangle" if n < 60 else "square", duty=0.25, release=1.2)
jingle(33.3, [72, 76, 79, 84], step=0.11, vol=0.07)

# ---- master: fade in/out, soft limit, write --------------------------------
for i in range(N):
    t = i / SR
    g = 1.0
    if t > LEN - 1.2:
        g *= max(0.0, (LEN - t) / 1.2)
    v = mix[i] * g * 1.6
    mix[i] = math.tanh(v) * 0.85

out = sys.argv[1] if len(sys.argv) > 1 else "soundtrack.wav"
with wave.open(out, "w") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in mix))
print("wrote", out)

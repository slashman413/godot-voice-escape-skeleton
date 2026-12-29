#!/usr/bin/env python3
"""Procedural horror BGM layers + random one-shots (no licensed samples).

Per pack, three seamless 48s loops the AudioManager crossfades by sanity:
  bgm_<pack>_drone    30-80Hz slow-drifting drone + 200-1000Hz audible body
  bgm_<pack>_strings  dissonant cluster (minor 2nd / tritone), never resolves
  bgm_<pack>_musicbox detuned sparse music-box fragments, some reversed-feel
Plus one-shot events for the random pool: knock / steps_up / breath / drip /
scrape. Everything is synthesized with numpy and encoded to ogg via ffmpeg.
Seamless loops: every LFO completes an integer number of cycles in 48s and
note tails are wrapped circularly.
"""
import subprocess, os, math
import numpy as np

SR = 44100
DUR = 48.0
N = int(SR * DUR)
t = np.arange(N) / SR
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
rng = np.random.default_rng(413)


def save(name, stereo, q="3", rms_db=None):
    if rms_db is not None:  # normalize so mix levels in AudioManager are predictable
        rms = np.sqrt((stereo ** 2).mean()) + 1e-12
        stereo = stereo * (10 ** (rms_db / 20.0) / rms)
    stereo = np.clip(stereo, -0.95, 0.95)
    raw = (stereo * 32767).astype("<i2").tobytes()
    path = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(SR),
                    "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", q, path],
                   input=raw, check=True)
    print(name, os.path.getsize(path) // 1024, "KB")


def lfo(cycles, phase=0.0):
    return 0.5 + 0.5 * np.sin(2 * np.pi * cycles * t / DUR + phase)


def lowpass(x, alpha):
    y = np.empty_like(x); acc = 0.0
    for i, v in enumerate(x):
        acc += alpha * (v - acc); y[i] = acc
    return y


def wrap_add(buf, sig, start):
    idx = (start + np.arange(len(sig))) % len(buf)
    np.add.at(buf, idx, sig)


# ---------------- drone layer ----------------
def drone(root, flavour):
    # sub pressure 30-80Hz, slow detune drift (integer LFO cycles = seamless)
    f = root * (1 + 0.01 * np.sin(2 * np.pi * 3 * t / DUR))
    phase = 2 * np.pi * np.cumsum(f) / SR
    sub = np.sin(phase) * 0.30 + np.sin(2 * phase) * 0.10
    # audible mid chord 200-600Hz (laptop/phone speakers): root harmonics
    # plus a tritone partial that never resolves, breathing on slow cycles
    body = (np.sin(2 * np.pi * root * 6 * t) * 0.34 * (0.55 + 0.45 * lfo(2))
            + np.sin(2 * np.pi * root * 8.01 * t) * 0.26 * (0.5 + 0.5 * lfo(3, 1.7))
            + np.sin(2 * np.pi * root * 8.49 * t) * 0.13 * lfo(2, 3.1)   # tritone
            + np.sin(2 * np.pi * root * 12.02 * t) * 0.10 * lfo(4, 0.6))
    # flavour texture
    if flavour == "taiwan":      # wood creak groans: slow filtered noise swells
        noise = lowpass(rng.standard_normal(N), 0.002)
        tex = noise / (np.abs(noise).max() + 1e-9) * 0.10 * lfo(2, 2.2)
    elif flavour == "hospital":  # mains hum + metallic ring partials
        tex = (np.sin(2 * np.pi * 120 * t) * 0.05
               + np.sin(2 * np.pi * 1244 * t) * 0.015 * lfo(5))
    else:                        # manor: organ-ish reed partials
        tex = sum(np.sin(2 * np.pi * root * k * t) * a
                  for k, a in [(3, .07), (5, .04), (7, .025)]) * lfo(2, 0.9)
    pulse = 0.72 + 0.28 * (0.5 + 0.5 * np.sin(2 * np.pi * 24 * t / DUR)) ** 3
    mono = (sub * pulse * (0.8 + 0.2 * lfo(2, 0.4)) + body + tex) * 0.9
    # slight stereo width from a phase-shifted body
    right = np.roll(mono, int(SR * 0.011)) * 0.92
    return np.stack([mono, right], axis=1)


# ---------------- dissonant string cluster ----------------
def strings(root, flavour):
    # cluster around root*4: minor 2nd + tritone neighbours, bowed-saw partials
    base = root * 4
    ratios = [1.0, 16/15, 1.0595, 1.1892, 1.2599, 1.4142, 1.5, 1.6818, 2.0, 2.118, 2.2449]  # dense m2/tritone cluster
    mono = np.zeros(N)
    for i, r in enumerate(ratios):
        f = base * r
        drift = 1 + 0.004 * np.sin(2 * np.pi * (2 + i) * t / DUR + i)
        ph = 2 * np.pi * np.cumsum(f * drift) / SR
        saw = sum(np.sin(k * ph) / k for k in range(1, 7))
        swell = lfo(2 + (i % 3), i * 1.3) ** 2          # slow bowing swells
        mono += saw * swell * (0.085 if i < 7 else 0.045)
    mono = lowpass(mono, 0.08 if flavour != "hospital" else 0.14)
    mono *= 2.2
    right = np.roll(mono, int(SR * 0.017)) * 0.9
    return np.stack([mono, right], axis=1)


# ---------------- detuned music box ----------------
def musicbox(scale, flavour):
    mono = np.zeros(N)
    # sparse fragments: a few notes every ~8s, pitch slightly off, one
    # fragment played with reversed envelope (swell-in) for uncanniness
    starts = [1.5, 6.5, 11.0, 16.5, 21.5, 26.5, 31.0, 36.5, 41.5, 45.5]
    for si, s in enumerate(starts):
        notes = rng.choice(scale, size=int(rng.integers(2, 5)), replace=False)
        for j, f in enumerate(notes):
            detune = 1 + rng.uniform(-0.035, 0.035)
            if rng.random() < 0.22:  # wrong note: semitone off
                detune *= 2 ** (rng.choice([-1, 1]) / 12)
            dur = 2.8
            tt = np.arange(int(SR * dur)) / SR
            tone = (np.sin(2 * np.pi * f * detune * tt)
                    + 0.35 * np.sin(2 * np.pi * f * 3.01 * detune * tt)
                    + 0.12 * np.sin(2 * np.pi * f * 5.4 * detune * tt))
            if si in (3, 7):  # reversed-feel fragments
                env = np.exp(-((dur - tt) ** 2) / 0.35) * np.exp(-tt / 3.0)
            else:
                env = np.exp(-tt / 0.85) * (1 - np.exp(-tt / 0.004))
            wrap_add(mono, tone * env * 0.30,
                     int((s + j * rng.uniform(0.45, 0.8)) * SR))
    if flavour == "hospital":  # faint ECG blip an octave up, irregular
        for s in [5.0, 21.0, 38.0]:
            tt = np.arange(int(SR * 0.3)) / SR
            wrap_add(mono, np.sin(2 * np.pi * 1568 * tt) * np.exp(-tt / 0.06) * 0.05,
                     int(s * SR))
    right = np.roll(mono, int(SR * 0.023)) * 0.85
    return np.stack([mono, right], axis=1)


PACKS = {  # pack: (drone root Hz, music-box scale)
    "taiwan":   (41.2, [659.3, 783.99, 880.0, 1046.5, 1174.7]),   # E
    "hospital": (36.7, [622.25, 739.99, 830.61, 932.33, 1108.7]),  # Eb
    "manor":    (43.65, [698.46, 830.61, 987.77, 1046.5, 1244.5]), # F
}
for pack, (root, scale) in PACKS.items():
    save(f"bgm_{pack}_drone", drone(root, pack), rms_db=-15.0)
    save(f"bgm_{pack}_strings", strings(root, pack), rms_db=-16.0)
    save(f"bgm_{pack}_musicbox", musicbox(scale, pack), rms_db=-22.0)

# ---------------- random one-shots ----------------
def knock():
    out = np.zeros(int(SR * 1.6))
    for s, a in [(0.0, 1.0), (0.42, 0.8), (0.84, 0.55)]:
        tt = np.arange(int(SR * 0.35)) / SR
        thump = (np.sin(2 * np.pi * 72 * tt) * np.exp(-tt / 0.07)
                 + lowpass(rng.standard_normal(len(tt)), 0.25) * np.exp(-tt / 0.02) * 0.7)
        out[int(s*SR):int(s*SR)+len(tt)] += thump * a * 0.7
    return np.stack([out, out * 0.9], axis=1)

def steps_up():
    out = np.zeros(int(SR * 4.2))
    for i in range(5):  # muffled upstairs footsteps, slowing
        s = i * (0.62 + i * 0.05)
        tt = np.arange(int(SR * 0.4)) / SR
        step = lowpass(rng.standard_normal(len(tt)), 0.03)
        step = step / (np.abs(step).max() + 1e-9) * np.exp(-tt / 0.09) * 0.55
        out[int(s*SR):int(s*SR)+len(tt)] += step
    return np.stack([out, np.roll(out, 300)], axis=1)

def breath():
    dur = 2.6; tt = np.arange(int(SR * dur)) / SR
    noise = lowpass(rng.standard_normal(len(tt)), 0.06)
    noise /= np.abs(noise).max() + 1e-9
    env = np.sin(np.pi * tt / dur) ** 2
    mono = noise * env * 0.5
    return np.stack([mono, np.roll(mono, 500) * 0.9], axis=1)

def drip():
    out = np.zeros(int(SR * 2.2))
    for s in [0.0, 0.9, 1.7]:
        tt = np.arange(int(SR * 0.4)) / SR
        f = 1400 - 700 * tt / 0.4
        plink = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / 0.09) * 0.35
        out[int(s*SR):int(s*SR)+len(tt)] += plink
    return np.stack([out, out * 0.85], axis=1)

def scrape():
    dur = 1.8; tt = np.arange(int(SR * dur)) / SR
    noise = rng.standard_normal(len(tt))
    bp = lowpass(noise, 0.5) - lowpass(noise, 0.05)  # crude bandpass
    bp /= np.abs(bp).max() + 1e-9
    env = np.sin(np.pi * tt / dur) * (0.7 + 0.3 * np.sin(2 * np.pi * 23 * tt))
    mono = bp * env * 0.4
    return np.stack([mono, np.roll(mono, 800)], axis=1)

for name, fn in [("evt_knock", knock), ("evt_steps_up", steps_up),
                 ("evt_breath", breath), ("evt_drip", drip), ("evt_scrape", scrape)]:
    save(name, fn(), q="2")
print("done")

# ---------------- intense scare SFX ----------------
def _scream(dur, f0, f1, rough_hz=70.0):
    """Scream layer: formant-ish harmonic stack gliding up, amplitude
    roughness 30-150Hz (the band that makes screams alarming)."""
    tt = np.arange(int(SR * dur)) / SR
    f = f0 * (f1 / f0) ** (tt / dur)
    ph = 2 * np.pi * np.cumsum(f) / SR
    sig = sum(np.sin(k * ph + 0.3 * np.sin(2 * np.pi * 13 * tt)) / k ** 0.8
              for k in range(1, 9))
    rough = 0.55 + 0.45 * np.sin(2 * np.pi * rough_hz * tt)
    env = (1 - np.exp(-tt / 0.012)) * np.exp(-tt / (dur * 0.55))
    return sig * rough * env


def _sub_drop(dur, f0=68.0, f1=29.0):
    tt = np.arange(int(SR * dur)) / SR
    f = f0 * (f1 / f0) ** (tt / dur)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / (dur * 0.5))


def _rev_whisper(dur=1.6):
    """Reversed-feel whisper: breathy formant sweeps swelling backwards."""
    tt = np.arange(int(SR * dur)) / SR
    noise = rng.standard_normal(len(tt))
    out = np.zeros(len(tt))
    for fc in (420, 900, 1500, 2300):
        band = lowpass(noise, fc / SR * 2) - lowpass(noise, fc / SR)
        sweep = 0.5 + 0.5 * np.sin(2 * np.pi * (1.7 + fc / 900) * tt + fc)
        out += band * sweep
    out /= np.abs(out).max() + 1e-9
    env = (tt / dur) ** 2 * np.exp(-((dur - tt) ** 2) / 0.08)  # swell-in, cut off
    return out * env


def sting():
    dur = 1.9; tt = np.arange(int(SR * dur)) / SR
    mono = (_scream(dur, 820, 1750) * 0.85
            + _scream(dur, 1244, 2210, 97.0) * 0.4      # dissonant second voice
            + _sub_drop(dur) * 0.9
            + rng.standard_normal(len(tt)) * np.exp(-tt / 0.05) * 0.5)  # attack
    tail = _rev_whisper(1.2)
    mono[int(SR * 0.55):int(SR * 0.55) + len(tail)] += tail * 0.35
    mono = np.tanh(mono * 1.4) * 0.62  # soft-clip, loud but no clipping
    return np.stack([mono, np.roll(mono, 260) * 0.94], axis=1)


def scare_cue():
    dur = 1.3; tt = np.arange(int(SR * dur)) / SR
    mono = (_scream(dur, 660, 1480, 83.0) * 0.8 + _sub_drop(dur, 60, 27) * 0.85
            + rng.standard_normal(len(tt)) * np.exp(-tt / 0.04) * 0.45)
    mono = np.tanh(mono * 1.4) * 0.62
    return np.stack([mono, np.roll(mono, 200) * 0.94], axis=1)


def taboo():
    dur = 1.25; tt = np.arange(int(SR * dur)) / SR
    # piercing minor-2nd cluster + roughness + metallic scrape + sub pulse
    cluster = sum(np.sin(2 * np.pi * f * tt) / (1 + i * 0.4)
                  for i, f in enumerate([466.2, 493.9, 932.3, 987.8, 1398.0]))
    rough = 0.5 + 0.5 * np.sin(2 * np.pi * 53 * tt)
    noise = rng.standard_normal(len(tt))
    scrape = (lowpass(noise, 0.6) - lowpass(noise, 0.08))
    scrape /= np.abs(scrape).max() + 1e-9
    env = (1 - np.exp(-tt / 0.008)) * np.exp(-tt / 0.42)
    mono = (cluster * rough * 0.5 + scrape * 0.30) * env + _sub_drop(dur, 74, 33) * 0.7
    mono = np.tanh(mono * 1.5) * 0.62
    return np.stack([mono, np.roll(mono, 180) * 0.94], axis=1)


def whisper():
    mono = _rev_whisper(1.9) * 0.8
    return np.stack([mono, np.roll(mono, 900) * 0.85], axis=1)


def evt_scream_far():
    dur = 2.8
    sig = _scream(dur, 740, 1320, 61.0)
    sig = lowpass(sig, 0.10)  # distant: highs gone
    out = np.zeros(int(SR * dur))
    out += sig * 0.5
    echo = int(SR * 0.34)
    out[echo:] += sig[:-echo] * 0.22
    out[2 * echo:] += sig[:-2 * echo] * 0.10
    return np.stack([out, np.roll(out, 1200) * 0.9], axis=1)


def evt_cry():
    dur = 3.2; tt = np.arange(int(SR * dur)) / SR
    # sobbing: pitch bends down in pulses, breathy harmonics
    sob = 0.5 + 0.5 * np.sin(2 * np.pi * 0.85 * tt - 1.2)
    f = 620 - 190 * sob + 24 * np.sin(2 * np.pi * 5.5 * tt)
    ph = 2 * np.pi * np.cumsum(f) / SR
    sig = np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.15 * np.sin(3 * ph)
    env = (np.sin(np.pi * tt / dur) ** 1.5) * (0.35 + 0.65 * sob)
    mono = lowpass(sig * env, 0.22) * 0.55
    return np.stack([mono, np.roll(mono, 700) * 0.9], axis=1)


for name, fn in [("sting", sting), ("scare", scare_cue), ("taboo", taboo),
                 ("whisper", whisper), ("evt_scream_far", evt_scream_far),
                 ("evt_cry", evt_cry)]:
    save(name, fn(), q="3")
print("intense sfx done")

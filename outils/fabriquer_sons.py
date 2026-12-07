"""Fabrique tous les sons du jeu à partir de rien (synthèse), sans aucun
fichier extérieur : pas de droits d'auteur à gérer.

Usage : python outils/fabriquer_sons.py   (depuis le dossier du projet)
Besoin : numpy, et ffmpeg pour la musique (.ogg).
"""
import os
import subprocess
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sons")
rng = np.random.default_rng(666)


def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def noise(dur):
    return rng.standard_normal(int(dur * SR))


def band(x, lo, hi):
    """Filtre passe-bande par FFT (garde les fréquences entre lo et hi)."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    mask = ((f >= lo) & (f <= hi)).astype(float)
    # bords adoucis
    w = max(1.0, (hi - lo) * 0.15)
    mask = np.clip(np.minimum((f - lo + w) / w, (hi + w - f) / w), 0, 1)
    return np.fft.irfft(spec * mask, len(x))


def env(t, attack, decay):
    return np.minimum(t / max(attack, 1e-4), 1.0) * np.exp(-np.maximum(t - attack, 0) / decay)


def norm(x, peak=0.9):
    m = np.max(np.abs(x))
    return x / m * peak if m > 0 else x


def fade(x, fin=0.005, fout=0.02):
    n_in, n_out = int(fin * SR), int(fout * SR)
    x = x.copy()
    if n_in:
        x[:n_in] *= np.linspace(0, 1, n_in)
    if n_out:
        x[-n_out:] *= np.linspace(1, 0, n_out)
    return x


def save(name, x, peak=0.9):
    x = norm(x, peak)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("ok", path)
    return path


def growl_voice(dur, f0, rough, seed):
    """Voix rauque : train d'impulsions irrégulier passé dans des formants."""
    r = np.random.default_rng(seed)
    t = t_axis(dur)
    jitter = 1 + rough * np.cumsum(r.standard_normal(len(t))) / np.sqrt(len(t)) * 3
    wob = 1 + 0.15 * np.sin(2 * np.pi * r.uniform(2, 5) * t) + 0.25 * np.sin(2 * np.pi * 0.7 * t + r.uniform(0, 6))
    f = f0 * wob * jitter
    phase = np.cumsum(f) / SR
    saw = 2 * (phase % 1.0) - 1
    pulses = np.sign(saw) * np.abs(saw) ** 0.5
    src = pulses + rough * band(r.standard_normal(len(t)), 200, 3000)
    out = np.zeros_like(t)
    for lo, hi, g in ((300, 800, 1.0), (900, 1500, 0.6), (2200, 3000, 0.25)):
        out += g * band(src, lo, hi)
    out += 0.5 * band(src, 40, 250)
    shape = env(t, 0.15, dur * 0.5) * (1 + 0.3 * np.sin(2 * np.pi * 1.3 * t))
    return np.tanh(out * shape * 2.5)


def make_sfx():
    # Tir : claquement + coup sourd + queue de réverbération du couloir.
    t = t_axis(0.9)
    crack = band(noise(0.9), 800, 9000) * env(t, 0.001, 0.025)
    thump = np.sin(2 * np.pi * (45 + 80 * np.exp(-t / 0.03)) * t) * env(t, 0.001, 0.09)
    tail = band(noise(0.9), 150, 2500) * env(t, 0.01, 0.25) * 0.25
    save("tir", fade(np.tanh(2.5 * (crack * 1.2 + thump * 1.4 + tail))))

    # Impacts dans la chair (3 variantes) : bruit mouillé grave.
    for i in range(3):
        d = 0.35
        t = t_axis(d)
        wet = band(noise(d), 120, 1400 + 300 * i) * env(t, 0.002, 0.07 + 0.02 * i)
        squish = np.sin(2 * np.pi * (180 - 120 * t / d) * t) * env(t, 0.005, 0.06)
        drip = band(noise(d), 2000, 5000) * env(np.maximum(t - 0.08, 0), 0.001, 0.03) * 0.2
        save(f"chair_{i + 1}", fade(wet + 0.8 * squish + drip))

    # Ricochet sur un mur.
    t = t_axis(0.5)
    click = band(noise(0.5), 1500, 8000) * env(t, 0.0005, 0.012)
    whine = np.sin(2 * np.pi * (3200 - 1800 * t) * t) * env(t, 0.003, 0.12) * 0.35
    dust = band(noise(0.5), 300, 3000) * env(t, 0.002, 0.08) * 0.4
    save("ricochet", fade(click + whine + dust), 0.7)

    # Grognements de zombies (4 variantes) et cri de mort.
    for i, (d, f0) in enumerate(((1.4, 85), (1.8, 70), (1.1, 110), (2.2, 62))):
        save(f"grogne_{i + 1}", fade(growl_voice(d, f0, 0.5 + 0.1 * i, 10 + i), 0.05, 0.2), 0.8)
    t = t_axis(2.4)
    death = growl_voice(2.4, 95, 0.8, 99) * np.exp(-t / 1.2)
    death = death * (1 + 0.0 * t)
    t2 = t_axis(2.4)
    gurgle = band(noise(2.4), 100, 900) * env(np.maximum(t2 - 0.6, 0), 0.05, 0.5) * 0.5
    save("mort", fade(death + gurgle, 0.02, 0.3), 0.85)

    # Coup reçu par le joueur.
    t = t_axis(0.6)
    hit = np.sin(2 * np.pi * (70 + 60 * np.exp(-t / 0.04)) * t) * env(t, 0.002, 0.15)
    hit += band(noise(0.6), 200, 2000) * env(t, 0.001, 0.05) * 0.6
    save("coup", fade(np.tanh(hit * 2)))

    # Pas sur le béton sale (4 variantes).
    for i in range(4):
        d = 0.3
        t = t_axis(d)
        heel = np.sin(2 * np.pi * (90 + 15 * i) * t) * env(t, 0.002, 0.03)
        grit = band(noise(d), 800 + 200 * i, 6000) * env(t, 0.004, 0.05) * 0.5
        save(f"pas_{i + 1}", fade(heel + grit), 0.5)

    # Hache qui fend l'air : souffle qui monte puis retombe.
    t = t_axis(0.45)
    swish = band(noise(0.45), 500, 4000) * np.sin(np.pi * np.clip(t / 0.3, 0, 1)) ** 2
    swish += band(noise(0.45), 150, 600) * np.sin(np.pi * np.clip(t / 0.3, 0, 1)) ** 3 * 0.6
    save("hache", fade(swish), 0.6)

    # Chien zombie : grognement aigu et baveux (2 variantes).
    for i, (d, f0) in enumerate(((0.9, 190), (1.3, 160))):
        snarl = growl_voice(d, f0, 0.9, 40 + i)
        t = t_axis(d)
        drool = band(noise(d), 1500, 6000) * env(t, 0.02, d * 0.4) * 0.25
        save(f"chien_{i + 1}", fade(snarl + drool, 0.02, 0.15), 0.8)

    # Néon qui grésille (boucle parfaite de 2 s : 100 Hz x 200 cycles).
    t = t_axis(2.0)
    hum = sum(np.sin(2 * np.pi * 100 * k * t) / k for k in range(1, 8))
    crackle = band(noise(2.0), 2000, 9000) * (rng.random(len(t)) < 0.002).astype(float).cumsum() % 2 * 0.3
    buzz = np.tanh(hum * 1.5) * 0.6 + crackle
    save("neon", buzz, 0.5)


def make_music():
    """Nappe flippante de 64 s qui tourne en boucle."""
    sr = 22050
    dur = 64.0
    t = np.arange(int(dur * sr)) / sr
    out = np.zeros_like(t)
    # Bourdon grave, légèrement désaccordé (ré et la bémol : triton = malaise).
    for f, g in ((36.7, 1.0), (36.9, 0.8), (51.9, 0.5), (73.4, 0.35), (103.8, 0.2)):
        lfo = 0.6 + 0.4 * np.sin(2 * np.pi * t / dur * 3 + f)
        out += g * np.sin(2 * np.pi * f * t + 0.3 * np.sin(2 * np.pi * 0.07 * t)) * lfo
    # Vent / souffle dans les couloirs.
    r = np.random.default_rng(3)
    wn = r.standard_normal(len(t))
    spec = np.fft.rfft(wn)
    fr = np.fft.rfftfreq(len(t), 1 / sr)
    spec *= np.exp(-((fr - 400) / 300) ** 2)
    wind = np.fft.irfft(spec, len(t))
    wind = wind / np.max(np.abs(wind)) * (0.5 + 0.5 * np.sin(2 * np.pi * t / 16)) * 0.35
    out += wind
    # Cloches métalliques lointaines (partiels inharmoniques), irrégulières.
    for start in (5.0, 13.5, 22.0, 29.0, 38.5, 45.0, 53.0, 59.0):
        tt = np.maximum(t - start, 0)
        on = (t >= start).astype(float)
        base = r.choice([220.0, 233.1, 311.1, 155.6])
        bell = sum(np.sin(2 * np.pi * base * m * tt) / (i + 1) for i, m in enumerate((1.0, 2.76, 5.4, 8.93)))
        out += on * bell * np.exp(-tt / 3.5) * 0.12
    # Grincement de métal raclé, deux fois.
    for start in (18.0, 48.0):
        tt = t - start
        m = (tt > 0) & (tt < 3.0)
        f = 600 + 250 * np.sin(2 * np.pi * 0.4 * np.clip(tt, 0, 3))
        ph = np.cumsum(np.where(m, f, 0)) / sr
        out += np.where(m, np.sin(2 * np.pi * ph) * np.sin(np.pi * np.clip(tt, 0, 3) / 3) ** 2 * 0.08, 0)
    # Battement sourd, comme un cœur derrière les murs.
    for k in np.arange(2.0, dur, 2.4):
        for off in (0.0, 0.28):
            tt = t - k - off
            m = tt > 0
            out += np.where(m, np.sin(2 * np.pi * 48 * tt) * np.exp(-np.maximum(tt, 0) / 0.12), 0) * 0.35
    # Boucle sans couture : fondu enchaîné fin -> début.
    xf = int(3.0 * sr)
    head = out[:xf].copy()
    out[:xf] = head * np.linspace(0, 1, xf) + out[-xf:] * np.linspace(1, 0, xf)
    out = out[:-xf]
    out = norm(np.tanh(out * 0.9), 0.8)
    wav = os.path.join(OUT, "_musique_tmp.wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes((out * 32767).astype(np.int16).tobytes())
    ogg = os.path.join(OUT, "musique_ambiance.ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", ogg], check=True)
    os.remove(wav)
    print("ok", ogg)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    make_sfx()
    make_music()

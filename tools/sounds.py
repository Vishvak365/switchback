#!/usr/bin/env python3
"""Cuts the app's recorded sounds out of free field recordings.

    python3 tools/sounds.py FOLDER_WITH_DOWNLOADS [Assets/sounds]

Needs ffmpeg, numpy and scipy. Every source below is in the public domain or CC0 and is listed in docs/CREDITS.md. Files are fetched by hand
or by any downloader into FOLDER under the names given here. Calls (one bird, one bleat) are cleaned of hiss and saved one phrase per file;
beds (wind, water, crowds) are saved as they are, and the app joins their ends while it plays."""
import glob, os, subprocess, sys
import numpy as np
from scipy import signal
RATE = 44100
# name, source file, lowest and highest pitch that belongs to it (Hz), how many phrases to keep, longest phrase (s), pause that splits phrases (s)
CALLS = [
    ("robin", "yell-YELLAMRO20160506SM3.mp3", 1400, 9000, 4, 4.5, .55), ("thrush", "nri-HermitThrushYOSE.mp3", 1500, 11000, 2, 3.0, .5), ("meadowlark", "yell-YELLWEME20150425ms.mp3", 1300, 9000, 3, 2.6, .6),
    ("savannah", "yell-YELLSavannahSparrow20150617T22.mp3", 2500, 14000, 3, 4.0, .6), ("whitecrown", "nri-SparrowGRTE.mp3", 2000, 11000, 2, 3.5, .6), ("vireo", "yell-YELLWarblingVireoMammoth20150614T29ms.mp3", 1700, 10000, 3, 4.0, .5),
    ("yellowthroat", "yell-YELLCOYE20160712T08.mp3", 1800, 11000, 3, 3.0, .35), ("solitaire", "yell-YELLTSOL20160506SM3.mp3", 1500, 9000, 3, 1.2, .3), ("flycatcher", "nri-Olivesidedflycatcher1.mp3", 1400, 9000, 3, 1.6, .5),
    ("warbler", "nri-YellowRumpedWarblerGRTE.mp3", 1800, 9000, 1, 2.6, .8), ("blackbird", "C_Turdus_merula_2_*", 1300, 11000, 4, 3.6, .6), ("blackbird", "C_Common_blackbird_*", 1200, 12000, 1, 4.2, 2.),
    ("raven", "yell-RavenBlackSandBasin.mp3", 250, 9000, 5, 1.0, .28), ("raven", "nri-CommonRavenGRTE.mp3", 350, 5000, 3, 1.0, .3), ("jay", "nri-StellerJay2.mp3", 1200, 8000, 1, 3.2, .9), ("flicker", "nri-NorthernFlickerYOSE.mp3", 1200, 9000, 1, 4.0, 1.),
    ("osprey", "nri-OspreyGRTE.mp3", 2000, 9000, 1, 4.0, 1.), ("nutcracker", "nri-ClarksNutcrackerYOSE.mp3", 1000, 9000, 1, 2.9, 1.), ("loon", "yell-YELLCOLO20160913T18ms.mp3", 500, 4000, 3, 5.0, 1.2), ("poorwill", "nri-CommonPoorwillGRBA.mp3", 900, 9000, 3, 1.0, .5),
    ("crane", "yell-YELLFLBCSACR20075171.mp3", 500, 7000, 2, 4.0, .9), ("elk", "yell-ElkBugle2.mp3", 350, 9000, 2, 4.2, .8), ("sheep", "C_Corner_of_a_sheep_*", 250, 9000, 4, 1.8, .4), ("sheep", "C_Sheep_bleating_*", 250, 9000, 2, 2.0, .4), ("thunder", "nri-Thunder.mp3", 25, 6000, 1, 14.0, 9.)]
# name, source file, start and length (s), low cut (Hz), channels
BEDS = [
    ("wind-trees", "yell-040201LowerGeyserBasinWindInTreesBinaural01011.mp3", 96, 62, 90, 2), ("dawn", "yell-YELLDawnChorus.mp3", 2, 57, 700, 1), ("frogs", "yell-ChorusFrogs.mp3", 2, 36, 500, 1), ("marsh", "yell-20150427T13BorealfrogSACRWISN.mp3", 4, 46, 400, 2),
    ("crickets", "C_Country_night_noise_*", 9, 24, 900, 1), ("cicadas", "C__ogg479*", 2, 22, 1500, 1), ("stream", "C_433589_*", 3, 40, 140, 2), ("waves", "C_On_a_pebble_beach_*", 0, 39, 45, 2),
    ("crowd-talk", "C_442697_*", 6, 46, 160, 2), ("crowd-loud", "C_360703_*", 3, 46, 120, 2), ("crowd-street", "C_211146_*", 3, 46, 150, 2)]

def read(path, ch):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", str(ch), "-ar", str(RATE), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, ch).astype(np.float64)
def write(path, x, kind):
    x = np.clip(x, -1, 1).astype(np.float32)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ac", str(x.shape[1]), "-ar", str(RATE), "-i", "-", *kind, "-map_metadata", "-1", path], input=x.tobytes(), check=True)
def band(x, lo, hi):
    x = signal.sosfiltfilt(signal.butter(3, lo, "high", fs=RATE, output="sos"), x, axis=0)
    return signal.sosfiltfilt(signal.butter(3, hi, "low", fs=RATE, output="sos"), x, axis=0) if hi < RATE * .45 else x
def clean(x):
    """Takes the steady hiss out: what is there all the time, in each band, is not the bird."""
    f, t, Z = signal.stft(x, RATE, nperseg=1024, noverlap=768); m = np.abs(Z); floor = np.percentile(m, 25, axis=1, keepdims=True)
    k = np.clip((m / (floor + 1e-9) - 2.2) / 3.5, 0.03, 1); k = signal.convolve2d(k, np.outer([.25, .5, .25], [.2, .2, .2, .2, .2]), "same"); return signal.istft(Z * k, RATE, nperseg=1024, noverlap=768)[1][:len(x)]
def phrases(x, count, longest, gap):
    h = 441; e = np.sqrt(np.convolve(x ** 2, np.ones(h) / h, "same"))[::h]; on = e > max(e.max() * .055, np.percentile(e, 30) * 3); out, i = [], 0; g = int(gap * RATE / h)
    while i < len(on):
        if on[i]:
            j = last = i
            while j < len(on) and j - last <= g and (j - i) * h < longest * RATE: last = j if on[j] else last; j += 1
            if (last - i) * h > .07 * RATE: out.append((e[i:last + 1].max(), i * h, min((last + 1) * h, len(x))))
            i = j
        else: i += 1
    return [(a, b) for _, a, b in sorted(sorted(out, reverse=True)[:count], key=lambda p: p[1])]
def main():
    src = sys.argv[1]; dst = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(__file__), "..", "Assets", "sounds"); os.makedirs(dst, exist_ok=True); n = {}; find = lambda p: sorted(glob.glob(os.path.join(src, p)))[0]
    for name, file, lo, hi, count, longest, gap in CALLS:
        x = band(read(find(file), 1)[:, 0], lo, hi); y = x if name == "thunder" else clean(x)
        for a, b in phrases(y, count, longest, gap):
            a = max(0, a - 900); p = y[a:b + 2600].copy(); k = min(500, len(p) // 4); p[:k] *= np.linspace(0, 1, k) ** 2; q = min(2400, len(p) // 3); p[-q:] *= np.linspace(1, 0, q) ** 2; p *= .8 / np.abs(p).max(); n[name] = n.get(name, 0) + 1
            write(os.path.join(dst, f"{name}-{n[name]}.m4a"), p[:, None], ["-c:a", "aac", "-b:a", "72k"])
        print(name, n.get(name))
    for name, file, at, long, lo, ch in BEDS:
        x = read(find(file), ch)[int(at * RATE):int((at + long) * RATE)]; x = signal.sosfiltfilt(signal.butter(2, lo, "high", fs=RATE, output="sos"), x, axis=0)
        # Level: loud moments pulled down a little, then all beds to the same loudness, so that the app alone decides how loud each is.
        if ch == 2 and np.corrcoef(x[:, 0], x[:, 1])[0, 1] < -.3: x[:, 1] *= -1  # One microphone was wired the wrong way round.
        w = int(.5 * RATE); e = np.sqrt(signal.fftconvolve(np.pad((x ** 2).mean(1), w, "reflect"), np.ones(w) / w, "same")[w:-w]); e = e.clip(np.median(e) * .4); x = x * ((np.median(e) / e) ** .45)[:, None]; x *= .09 / np.sqrt((x ** 2).mean()); x = np.tanh(x * 1.1) / 1.1
        write(os.path.join(dst, f"bed-{name}.m4a"), x, ["-c:a", "aac", "-b:a", "128k" if ch == 2 else "80k"]); print("bed", name, round(len(x) / RATE), "s")
if __name__ == "__main__": main()

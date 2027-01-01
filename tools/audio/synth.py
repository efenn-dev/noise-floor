"""Make the game's machine, ambience and impact sounds from scratch (no samples, deterministic).

Loops are built by shaping noise in the frequency domain over exactly one loop length, which makes
them wrap around without a click; every periodic part has a whole number of cycles per loop. Loop
points are written into the WAV ("smpl" chunk), so Godot's importer loops them by itself.
Zombie voices are CC0 recordings instead (assets/CREDITS.md): made-up moans sound fake.

Usage:
    python tools/audio/synth.py            -> assets/sounds/*.wav
    python tools/audio/synth.py --only shot_pistol reload   -> just those (M14 added the guns this way)
"""

import argparse
import logging
import struct
import zlib
from pathlib import Path

import numpy as np

log = logging.getLogger("synth")
SR = 32000
OUT = Path(__file__).resolve().parents[2] / "assets" / "sounds"
rng = np.random.default_rng(7)  # reseeded per sound in main(), so adding a sound never changes the others


# ---------- building blocks ----------

def seconds(n: float) -> int:
    """Sample count for a duration."""
    return int(round(n * SR))


def t_axis(n: int) -> np.ndarray:
    """Time in seconds for n samples."""
    return np.arange(n) / SR


def noise(n: int) -> np.ndarray:
    """White noise, deterministic across runs."""
    return rng.standard_normal(n)


def shape(x: np.ndarray, gain) -> np.ndarray:
    """Filter by multiplying the spectrum by gain(freqs). Circular, so a loop-length input stays loopable."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    f[0] = 1e-3
    return np.fft.irfft(spec * gain(f), len(x))


def lp(fc: float, order: int = 2):
    """Low-pass gain curve."""
    return lambda f: 1 / np.sqrt(1 + (f / fc) ** (2 * order))


def hp(fc: float, order: int = 2):
    """High-pass gain curve."""
    return lambda f: (f / fc) ** order / np.sqrt(1 + (f / fc) ** (2 * order))


def bp(fc: float, octaves: float):
    """Band-pass gain curve: a bell `octaves` wide around fc."""
    return lambda f: np.exp(-0.5 * (np.log2(f / fc) / octaves) ** 2)


def pink(f: np.ndarray) -> np.ndarray:
    """1/f power (pink) tilt."""
    return 1 / np.sqrt(f)


def oneshot_noise(n: int, gain) -> np.ndarray:
    """Filtered noise for a one-shot: padded so the circular filter can't wrap the tail onto the head."""
    return shape(noise(n * 2), gain)[:n]


def decay(n: int, tau: float, attack: float = 0.002) -> np.ndarray:
    """Exponential decay envelope with a short linear attack."""
    t = t_axis(n)
    return np.minimum(t / attack, 1.0) * np.exp(-t / tau)


def place(buf: np.ndarray, sound: np.ndarray, at: float, wrap: bool = True) -> None:
    """Add `sound` into `buf` starting at `at` seconds, wrapping past the end (loops) or cutting it off."""
    i = seconds(at)
    for k in range(len(sound)):
        j = i + k
        if j >= len(buf):
            if not wrap:
                break
            j %= len(buf)
        buf[j] += sound[k]


def thump(length: float, f0: float, f1: float, tau: float) -> np.ndarray:
    """A low hit: a sine sliding from f0 to f1 under a fast decay."""
    n = seconds(length)
    t = t_axis(n)
    freq = f1 + (f0 - f1) * np.exp(-t / (tau * 0.6))
    return np.sin(2 * np.pi * np.cumsum(freq) / SR) * decay(n, tau)


def clank(length: float, partials: list[tuple[float, float, float]]) -> np.ndarray:
    """A metal or wood knock from inharmonic partials: (frequency, level, decay seconds)."""
    n = seconds(length)
    t = t_axis(n)
    out = sum(a * np.sin(2 * np.pi * f * t) * decay(n, d) for f, a, d in partials)
    return out + 0.3 * oneshot_noise(n, bp(2500, 1.2)) * decay(n, 0.01)


def periodic_wobble(n: int, cycles: list[tuple[int, float]]) -> np.ndarray:
    """Slow amplitude movement that repeats exactly once per loop: (cycles per loop, depth)."""
    t = np.arange(n) / n
    return 1 + sum(d * np.sin(2 * np.pi * c * t + c) for c, d in cycles)


def tone(n: int, harmonics: list[tuple[float, float]]) -> np.ndarray:
    """Sum of sines (frequency, level); pick frequencies with whole cycles per loop."""
    t = t_axis(n)
    return sum(a * np.sin(2 * np.pi * f * t) for f, a in harmonics)


def normalize(x: np.ndarray, peak_db: float = -3.0) -> np.ndarray:
    """Scale to a peak level in dBFS."""
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)


def fade_edges(x: np.ndarray, ms: float = 4.0) -> np.ndarray:
    """Short fades on a one-shot so it never starts or stops with a click."""
    k = min(len(x) // 2, int(SR * ms / 1000))
    x = x.copy()
    x[:k] *= np.linspace(0, 1, k)
    x[-k:] *= np.linspace(1, 0, k)
    return x


def write_wav(name: str, x: np.ndarray, loop: bool) -> None:
    """16-bit mono WAV; loops get a "smpl" chunk spanning the whole file."""
    pcm = np.clip(x * 32767, -32768, 32767).astype("<i2").tobytes()
    fmt = struct.pack("<4sIHHIIHH", b"fmt ", 16, 1, 1, SR, SR * 2, 2, 16)
    data = struct.pack("<4sI", b"data", len(pcm)) + pcm
    smpl = b""
    if loop:
        body = struct.pack("<9I", 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0)
        body += struct.pack("<6I", 0, 0, 0, len(x) - 1, 0, 0)
        smpl = struct.pack("<4sI", b"smpl", len(body)) + body
    chunks = fmt + data + smpl
    path = OUT / f"{name}.wav"
    path.write_bytes(struct.pack("<4sI4s", b"RIFF", 4 + len(chunks), b"WAVE") + chunks)
    log.info("%-18s %5.2f s %s %4d KiB", name, len(x) / SR, "loop" if loop else "    ", path.stat().st_size // 1024)


# ---------- the sounds ----------

def smelter() -> np.ndarray:
    """Furnace roar: dark rumbling noise that breathes, mains hum, and crackles."""
    n = seconds(6)
    roar = shape(noise(n), lambda f: pink(f) * lp(700, 2)(f) * (1 + 1.5 * bp(250, 0.8)(f)))
    roar = normalize(roar, 0) * periodic_wobble(n, [(3, 0.18), (7, 0.07)])
    hum = tone(n, [(50, 0.10), (100, 0.07), (150, 0.03)])
    crackle = np.zeros(n)
    pop = oneshot_noise(seconds(0.03), hp(1800)) * decay(seconds(0.03), 0.006)
    for at in rng.uniform(0, 6, 40):
        place(crackle, pop * rng.uniform(0.2, 0.7), at)
    return normalize(roar * 0.8 + hum + crackle * 0.5, -4)


def press() -> np.ndarray:
    """Hydraulic press: motor drone, then two strokes per loop (hiss, slam, ring)."""
    n = seconds(2.4)
    motor = tone(n, [(120, 0.12), (240, 0.06), (360, 0.03), (480, 0.015)])
    motor += 0.04 * normalize(shape(noise(n), bp(900, 1.5)), 0)
    out = motor * periodic_wobble(n, [(2, 0.1)])
    hiss_n = seconds(0.35)
    hiss = oneshot_noise(hiss_n, bp(4000, 1.0)) * np.sin(np.linspace(0, np.pi, hiss_n)) ** 2
    for start in (0.25, 1.45):
        place(out, 0.25 * normalize(hiss, 0), start)
        place(out, 0.9 * thump(0.4, 110, 45, 0.12), start + 0.36)
        place(out, 0.35 * clank(0.5, [(523, 1.0, 0.12), (1310, 0.6, 0.08), (2270, 0.4, 0.05)]), start + 0.36)
    return normalize(out, -4)


def purifier() -> np.ndarray:
    """Water pump: a low pulsing thrum, a faint motor whine and bubbling water."""
    n = seconds(3)
    t = t_axis(n)
    pulse = (0.5 + 0.5 * np.sin(2 * np.pi * 8 * t)) ** 4  # 8 pump strokes a second
    thrum = normalize(shape(noise(n), lp(160, 3)), 0) * pulse * 0.7
    whine = tone(n, [(440, 0.02), (880, 0.008)])
    bubbles_env = normalize(np.abs(shape(noise(n), lp(9, 2))), 0)
    water = normalize(shape(noise(n), bp(1200, 1.2)), 0) * bubbles_env * 0.35
    return normalize(thrum + whine + water, -5)


def canner() -> np.ndarray:
    """Canning line: a motor bed under a rhythm of tin clinks and one sealing thunk per loop."""
    n = seconds(2)
    out = tone(n, [(90, 0.08), (180, 0.04)]) + 0.03 * normalize(shape(noise(n), bp(700, 1.5)), 0)
    tins = [[(1800, 1.0, 0.08), (2950, 0.7, 0.05), (4100, 0.4, 0.03)],
            [(1650, 1.0, 0.08), (2700, 0.6, 0.06), (3900, 0.4, 0.03)]]
    for i, at in enumerate((0.0, 0.5, 1.0, 1.5)):
        place(out, 0.4 * clank(0.25, tins[i % 2]), at)
    place(out, 0.7 * thump(0.3, 150, 70, 0.07), 1.02)
    return normalize(out, -5)


def generator() -> np.ndarray:
    """Small petrol engine: 25 firing pops a second through a boxy resonance, with valve clatter."""
    n = seconds(2)
    out = np.zeros(n)
    pop_n = seconds(0.05)
    for k in range(50):
        pop = oneshot_noise(pop_n, lambda f: lp(900, 2)(f) * (1 + 3 * bp(170, 0.5)(f))) * decay(pop_n, 0.012)
        place(out, pop * (0.8 + 0.3 * np.sin(k * 1.7)), k / 25 + 0.002 * np.sin(k * 2.3))
    out = normalize(out, 0)
    clatter = normalize(shape(noise(n), hp(2500)), 0) * 0.05
    rumble = tone(n, [(25, 0.25), (50, 0.15)])
    return normalize(out + clatter + rumble, -3)


def car_engine() -> np.ndarray:
    """A worn four-cylinder at idle: 26 smooth firing pulses a second through a low exhaust resonance.
    The game raises its pitch with speed."""
    n = seconds(2)
    out = np.zeros(n)
    pop_n = seconds(0.06)
    for k in range(52):
        pop = oneshot_noise(pop_n, lambda f: lp(500, 2)(f) * (1 + 4 * bp(120, 0.45)(f))) * decay(pop_n, 0.02, attack=0.004)
        place(out, pop * (0.85 + 0.15 * np.sin(k * 0.9)), k / 26 + 0.0015 * np.sin(k * 1.7))
    out = normalize(out, 0)
    rumble = tone(n, [(26, 0.3), (52, 0.18), (78, 0.08)])
    hiss = 0.03 * normalize(shape(noise(n), bp(1800, 1.2)), 0)
    return normalize(out + rumble + hiss, -4)


def rail_roll() -> np.ndarray:
    """An iron cart on its rails at 6 m/s: a low rolling rumble and hiss, and the clack-clack of its two axles over each
    2 m joint. The game slows it with the cart."""
    n = seconds(2)
    rumble = normalize(shape(noise(n), lambda f: lp(170, 2)(f) * (1 + 2 * bp(75, 0.8)(f))), 0) * 0.55
    hiss = normalize(shape(noise(n), bp(2600, 1.1)), 0) * 0.07
    out = rumble + hiss
    clack_n = seconds(0.12)
    for k in range(6):  # three joints a second
        for late, loud in ((0.0, 1.0), (0.1667, 0.8)):  # the axles are 1 m apart
            ring = np.sin(2 * np.pi * 640 * t_axis(clack_n)) * decay(clack_n, 0.018, attack=0.001) * 0.35
            knock = oneshot_noise(clack_n, bp(950, 0.8)) * decay(clack_n, 0.014, attack=0.001)
            place(out, (normalize(knock, 0) + ring) * 0.55 * loud, k / 3 + late)
    return normalize(out, -4)


def horn() -> np.ndarray:
    """A car horn: two buzzy tones a little under a minor third apart, through a tinny resonance."""
    n = seconds(0.75)
    t_ = t_axis(n)
    buzz = sum(np.sign(np.sin(2 * np.pi * f * t_)) * a for f, a in ((415, 1.0), (494, 0.8)))
    out = np.concatenate([buzz, np.zeros(n)])
    out = shape(out, lambda f: bp(1400, 1.3)(f) + 0.4 * lp(900, 2)(f))[:n]
    env = np.minimum(t_ / 0.012, 1.0) * np.minimum((t_[-1] - t_) / 0.04, 1.0)
    return fade_edges(normalize(out * env, -3))


def wind(night: bool) -> np.ndarray:
    """Wind bed. Night is colder: whistling bands that swell in turn over a low rumble."""
    n = seconds(10 if night else 8)
    base = normalize(shape(noise(n), lambda f: pink(f) * lp(500 if night else 700, 2)(f)), 0)
    out = base * periodic_wobble(n, [(2, 0.35), (3, 0.2)]) * 0.6
    if night:
        for fc, c in ((310, 3), (430, 4), (585, 5)):
            band = normalize(shape(noise(n), bp(fc, 0.08)), 0)
            out += 0.22 * band * np.clip(periodic_wobble(n, [(c, 0.9)]) - 0.6, 0, None)
        out += 0.4 * normalize(shape(noise(n), lp(90, 3)), 0)
    else:
        rustle = normalize(shape(noise(n), bp(4500, 0.6)), 0)
        out += 0.08 * rustle * np.clip(periodic_wobble(n, [(5, 0.8)]) - 0.5, 0, None)
    return normalize(out, -8)


def footstep(variant: int) -> np.ndarray:
    """A step on grit and asphalt: a soft, dull heel thud, then a gentle scuff. Nothing sharp or clicky
    (the first version's bright grit crackle read as a click, not a step)."""
    n = seconds(0.34)
    heel = oneshot_noise(n, lp(130 + 15 * variant, 2)) * decay(n, 0.03, attack=0.007)
    thud = thump(0.34, 90 + 6 * variant, 55, 0.035)
    lag = seconds(0.03 + 0.006 * variant)  # the scuff comes as the foot rolls
    scuff_env = np.concatenate([np.zeros(lag), decay(n - lag, 0.06, attack=0.025)])
    scuff = oneshot_noise(n, bp(650 + 70 * variant, 1.1)) * scuff_env
    out = 0.7 * normalize(heel, 0) + 0.45 * thud + 0.16 * normalize(scuff, 0)
    out = np.concatenate([out, np.zeros(n)])
    out = shape(out, lp(2500, 2))[:n]  # dull it: nothing bright left
    return fade_edges(normalize(out, -12))


def swing() -> np.ndarray:
    """Pipe swing whoosh: a noise band that rises and swells."""
    n = seconds(0.32)
    t = np.linspace(0, 1, n)
    low = oneshot_noise(n, bp(450, 0.7)) * np.sin(np.pi * np.clip(t * 1.6, 0, 1)) ** 2
    high = oneshot_noise(n, bp(1400, 0.7)) * np.sin(np.pi * np.clip(t * 1.6 - 0.5, 0, 1)) ** 2
    return fade_edges(normalize(low + high, -8))


def hit_body() -> np.ndarray:
    """Pipe hitting a zombie: a heavy dull thud with a wet slap. V4: a deeper body thump and a short
    crunch underneath, so it lands with weight."""
    n = seconds(0.36)
    slap = oneshot_noise(n, bp(1100, 0.8)) * decay(n, 0.018)
    crunch = oneshot_noise(n, bp(320, 1.0)) * decay(n, 0.03, attack=0.003)
    out = thump(0.36, 140, 55, 0.08) + 0.7 * thump(0.36, 75, 38, 0.12) + 0.5 * normalize(slap, 0)         + 0.35 * normalize(crunch, 0)
    return fade_edges(normalize(out, -2))


def bash() -> np.ndarray:
    """Something heavy hitting a wall or barricade: wood knock, rattle and a low boom."""
    knock = clank(0.5, [(185, 1.0, 0.09), (410, 0.7, 0.06), (690, 0.4, 0.04), (1250, 0.2, 0.03)])
    n = len(knock)
    rattle = oneshot_noise(n, bp(3000, 1.0)) * decay(n, 0.06, attack=0.01)
    return fade_edges(normalize(knock + 0.8 * thump(0.5, 90, 40, 0.15) + 0.2 * normalize(rattle, 0), -3))


def turret_shot() -> np.ndarray:
    """Pneumatic nail gun: a sharp clack, a burst of air and a thunk."""
    n = seconds(0.3)
    clack = oneshot_noise(n, hp(2000)) * decay(n, 0.004)
    air = oneshot_noise(n, bp(5000, 1.0)) * decay(n, 0.04, attack=0.003)
    return fade_edges(normalize(normalize(clack, 0) + 0.5 * normalize(air, 0) + 0.6 * thump(0.3, 220, 90, 0.04), -3))


def door() -> np.ndarray:
    """A scrap door: a short hinge creak, then the latch clacks shut."""
    n = seconds(0.7)
    t = t_axis(n)
    rate = 55 + 25 * np.sin(2 * np.pi * 1.3 * t) + 8 * shape(noise(n), lp(20, 2)) / 0.02
    phase = np.cumsum(np.clip(rate, 20, 140)) / SR
    creak = shape(((phase % 1.0) < 0.08).astype(float) - 0.08, bp(1500, 0.7))
    creak *= np.sin(np.pi * np.clip(t / 0.5, 0, 1)) ** 2
    out = 0.6 * normalize(creak, 0)
    place(out, clank(0.2, [(900, 1.0, 0.03), (2300, 0.6, 0.02)]), 0.5, wrap=False)
    return fade_edges(normalize(out, -5))


def build_place() -> np.ndarray:
    """A piece set down: a woody clunk."""
    knock = clank(0.3, [(240, 1.0, 0.06), (530, 0.5, 0.04), (960, 0.25, 0.02)])
    return fade_edges(normalize(knock + 0.6 * thump(0.3, 120, 60, 0.06), -6))


def click() -> np.ndarray:
    """Flashlight switch."""
    n = seconds(0.05)
    return fade_edges(normalize(oneshot_noise(n, bp(3500, 0.8)) * decay(n, 0.003), -10), ms=1)


def gunshot(rifle: bool, suppressed: bool) -> np.ndarray:
    """A gunshot (M14). Open: a hard crack, a low boom and a long rolling tail off the houses (the rifle
    deeper and longer). Suppressed: no crack, a muffled thump and a short puff of gas with the action's clack."""
    length = 1.6 if rifle else 1.1
    n = seconds(length)
    if suppressed:
        puff = oneshot_noise(n, bp(900 if rifle else 1300, 1.2)) * decay(n, 0.05 if rifle else 0.035, attack=0.002)
        clack = clank(length, [(2400, 1.0, 0.012), (3900, 0.6, 0.008)])
        out = normalize(puff, 0) + 0.8 * thump(length, 160 if rifle else 220, 60, 0.05) + 0.35 * normalize(clack, 0)
        return fade_edges(normalize(out, -6))
    crack = oneshot_noise(n, hp(1800)) * decay(n, 0.006, attack=0.0005)
    boom = thump(length, 110 if rifle else 150, 38 if rifle else 50, 0.16 if rifle else 0.1)
    sub = thump(length, 62 if rifle else 75, 30, 0.22 if rifle else 0.14)  # V4: chest-thump weight
    tail = oneshot_noise(n, lp(700 if rifle else 1000, 2)) * decay(n, 0.45 if rifle else 0.3, attack=0.02)
    out = normalize(crack, 0) + 1.2 * boom + 0.8 * sub + 0.45 * normalize(tail, 0)
    # V4: two dull slaps back off the houses across the street, a beat after the shot
    for delay_s, gain in ((0.11, 0.3), (0.26, 0.16)):
        echo = shape(np.concatenate([np.zeros(seconds(delay_s)), out])[:n], lp(1200, 2))
        out = out + gain * echo
    return fade_edges(normalize(out, -1))


def shotgun_shot() -> np.ndarray:
    """V30: a huge close shotgun report: hard muzzle crack, deep pressure wave and outdoor slap."""
    n = seconds(1.9)
    crack = oneshot_noise(n, hp(1500)) * decay(n, 0.009, attack=0.0005)
    boom = thump(1.9, 125, 31, 0.25)
    body = oneshot_noise(n, lp(520, 2)) * decay(n, 0.55, attack=0.012)
    out = normalize(crack, 0) + 1.7 * boom + 0.9 * normalize(body, 0)
    for delay_s, gain in ((0.10, 0.38), (0.24, 0.24), (0.46, 0.12)):
        echo = shape(np.concatenate([np.zeros(seconds(delay_s)), out])[:n], lp(950, 2))
        out += gain * echo
    return fade_edges(normalize(out, -0.5))


def crossbow_shot() -> np.ndarray:
    """V30: taut string snap, flexing limbs and a short wooden mechanism click."""
    n = seconds(0.55)
    t = t_axis(n)
    string = np.sin(2 * np.pi * (235 * t + 75 * t * t)) * decay(n, 0.055, attack=0.001)
    snap = oneshot_noise(n, bp(2700, 1.0)) * decay(n, 0.008, attack=0.0005)
    limb = np.sin(2 * np.pi * 92 * t) * decay(n, 0.13, attack=0.002)
    return fade_edges(normalize(string + 0.65 * normalize(snap, 0) + 0.7 * limb, -6))


def shell_in() -> np.ndarray:
    """V30: brass-and-plastic shell pushed past the loading gate."""
    n = seconds(0.19)
    scrape = oneshot_noise(n, bp(1050, 1.0)) * decay(n, 0.045, attack=0.015)
    gate = clank(0.13, [(1450, 1.0, 0.020), (3300, 0.42, 0.009)])
    out = 0.34 * normalize(scrape, 0)
    place(out, gate, 0.052, wrap=False)
    return fade_edges(normalize(out, -8))


def pump(back: bool) -> np.ndarray:
    """V30: ribbed fore-end scraping on twin action bars and stopping hard."""
    n = seconds(0.30)
    t = t_axis(n)
    rasp = oneshot_noise(n, bp(1350 if back else 1650, 1.1))
    rasp *= np.sin(np.pi * np.clip(t / 0.23, 0.0, 1.0)) ** 1.4
    out = 0.5 * normalize(rasp, 0)
    stop = clank(0.10, [(820 if back else 1080, 1.0, 0.025), (2400, 0.45, 0.010)])
    place(out, stop, 0.19, wrap=False)
    return fade_edges(normalize(out, -6))


def draw_string() -> np.ndarray:
    """V30: crossbow cord creaks under rising tension, then catches."""
    n = seconds(0.62)
    t = t_axis(n)
    creak_ = oneshot_noise(n, bp(780, 0.7)) * np.sin(np.pi * np.clip(t / 0.54, 0, 1)) ** 2
    rising = np.sin(2 * np.pi * (70 * t + 115 * t * t)) * np.clip(t / 0.45, 0, 1) * 0.18
    out = 0.42 * normalize(creak_, 0) + rising
    place(out, click(), 0.51, wrap=False)
    return fade_edges(normalize(out, -10))


def bolt_in_sound() -> np.ndarray:
    """V30: wood shaft slides down the rail and the nock taps the string."""
    n = seconds(0.28)
    t = t_axis(n)
    slide = oneshot_noise(n, bp(1200, 0.9)) * np.sin(np.pi * np.clip(t / 0.23, 0, 1)) ** 2
    out = 0.35 * normalize(slide, 0)
    place(out, clank(0.07, [(2500, 1.0, 0.012), (4600, 0.3, 0.006)]), 0.20, wrap=False)
    return fade_edges(normalize(out, -11))


def bottle_break_sound() -> np.ndarray:
    """V30: a thrown bottle's single sharp smash and a short spray of glass."""
    return fade_edges(normalize(glass_break()[:seconds(0.92)], -2))


def pipe_bomb_sound() -> np.ndarray:
    """V30: violent improvised explosive boom with debris crack and a long low tail."""
    n = seconds(2.6)
    blast = oneshot_noise(n, lambda f: hp(650, 2)(f) * lp(9000, 2)(f)) * decay(n, 0.018, attack=0.0004)
    pressure = thump(2.6, 105, 24, 0.42)
    tail = oneshot_noise(n, lp(650, 2)) * decay(n, 0.85, attack=0.018)
    debris = np.zeros(n)
    for at in rng.uniform(0.05, 0.55, 18):
        place(debris, rng.uniform(0.08, 0.25) * clank(0.20, [(rng.uniform(600, 2600), 1.0, 0.035)]), at, wrap=False)
    return fade_edges(normalize(normalize(blast, 0) + 1.8 * pressure + 0.7 * normalize(tail, 0) + debris, -0.2))


def creak() -> np.ndarray:
    """V4 ambience: an old house settling, a slow low wooden creak with a wobble."""
    n = seconds(1.4)
    t = t_axis(n)
    rate = 28 + 14 * np.sin(2 * np.pi * 0.7 * t) + 6 * shape(noise(n), lp(8, 2)) / 0.02
    phase = np.cumsum(np.clip(rate, 10, 80)) / SR
    grain = shape(((phase % 1.0) < 0.12).astype(float) - 0.12, bp(700, 0.8))
    grain *= np.sin(np.pi * np.clip(t / 1.3, 0, 1)) ** 2
    body = shape(grain, lp(1800, 2))
    return fade_edges(normalize(body, -10))


def clang_far() -> np.ndarray:
    """V4 ambience: something metal falling over far away, a dull clang that rings out through the haze."""
    ring = clank(2.4, [(310, 1.0, 0.5), (742, 0.6, 0.35), (1290, 0.35, 0.22), (2210, 0.15, 0.12)])
    n = len(ring)
    knock = thump(2.4, 120, 50, 0.08)
    out = shape(ring + 0.6 * knock, lp(1500, 2))  # distance takes the top off
    pre = np.zeros(seconds(0.05))
    return fade_edges(normalize(np.concatenate([pre, out])[:n], -9))


def headshot() -> np.ndarray:
    """V7: a head hit: a sharp crack of bone, a wet splat and a low knock, so it reads over the gunshot."""
    n = seconds(0.4)
    crack = oneshot_noise(n, bp(2800, 0.9)) * decay(n, 0.006, attack=0.0005)
    splat = oneshot_noise(n, bp(700, 1.2)) * decay(n, 0.05, attack=0.004)
    out = normalize(crack, 0) + 0.8 * normalize(splat, 0) + 0.7 * thump(0.4, 120, 50, 0.06)
    return fade_edges(normalize(out, -2))


def weapon_break() -> np.ndarray:
    """V9: a weapon giving out: a sharp crack and a splintering rattle, then a dull clatter."""
    n = seconds(0.6)
    crack = oneshot_noise(n, bp(2200, 1.0)) * decay(n, 0.01, attack=0.0005)
    splinter = oneshot_noise(n, bp(4200, 1.2)) * decay(n, 0.08, attack=0.003)
    out = normalize(crack, 0) + 0.5 * normalize(splinter, 0)
    place(out, clank(0.3, [(420, 1.0, 0.05), (980, 0.5, 0.03)]), 0.22, wrap=False)
    return fade_edges(normalize(out, -3))


def glass_break() -> np.ndarray:
    """W2: a window going: a bright crash, then pieces tinkling down for a second."""
    n = seconds(1.3)
    crash = oneshot_noise(n, hp(2500)) * decay(n, 0.05, attack=0.001)
    body = oneshot_noise(n, bp(1800, 1.2)) * decay(n, 0.12, attack=0.002)
    out = normalize(crash, 0) + 0.6 * normalize(body, 0)
    t = t_axis(n)
    for i in range(18):  # shards landing: short high pings at random moments
        at = 0.08 + rng.uniform(0, 1.0)
        f = rng.uniform(3500, 8000)
        start = seconds(at)
        if start >= n:
            continue
        m = n - start
        ping = np.sin(2 * np.pi * f * t[:m]) * decay(m, rng.uniform(0.01, 0.04), attack=0.0005)
        out[start:] += rng.uniform(0.08, 0.25) * ping
    return fade_edges(normalize(out, -2))


def wood_break() -> np.ndarray:
    """W2: a door giving way: a heavy crack, splintering, and the boards falling."""
    knock = clank(0.8, [(160, 1.0, 0.1), (370, 0.6, 0.06), (720, 0.3, 0.04)])
    n = len(knock)
    crack = oneshot_noise(n, bp(1500, 1.0)) * decay(n, 0.02, attack=0.001)
    splinter = oneshot_noise(n, bp(3800, 1.2)) * decay(n, 0.15, attack=0.01)
    out = knock + 0.9 * normalize(crack, 0) + 0.4 * normalize(splinter, 0) + 0.7 * thump(0.8, 90, 40, 0.2)
    return fade_edges(normalize(out, -2))


def chop() -> np.ndarray:
    """P11: an axe biting into a trunk: a hollow wooden knock, a short bite of splinters, a low body thud."""
    knock = clank(0.45, [(220, 1.0, 0.07), (520, 0.6, 0.05), (980, 0.3, 0.03)])
    n = len(knock)
    bite = oneshot_noise(n, bp(2200, 1.0)) * decay(n, 0.012, attack=0.0005)
    out = knock + 0.7 * normalize(bite, 0) + 0.6 * thump(0.45, 120, 60, 0.07)
    return fade_edges(normalize(out, -3))


def tree_fall() -> np.ndarray:
    """P11: a tree going over: a long creaking crack, the rush of branches, and the trunk hitting the ground."""
    n = seconds(2.2)
    out = np.zeros(n)
    t = t_axis(n)
    creak_n = seconds(1.1)
    ct = t_axis(creak_n)
    creak = np.sin(2 * np.pi * np.cumsum(140 + 60 * np.sin(2 * np.pi * 3.0 * ct)) / SR) * np.minimum(1.0, ct / 0.3)
    creak *= np.exp(-ct / 0.9) * (0.6 + 0.4 * oneshot_noise(creak_n, bp(600, 1.0)))
    place(out, 0.5 * creak, 0.0, wrap=False)
    rush = oneshot_noise(n, bp(1800, 2.0)) * np.clip((t - 0.5) / 0.7, 0.0, 1.0) * np.exp(-np.clip(t - 1.35, 0.0, None) / 0.12)
    out += 0.45 * normalize(rush, 0)
    landing = thump(0.8, 70, 32, 0.25) + 0.6 * clank(0.8, [(130, 1.0, 0.12), (300, 0.5, 0.08)])
    place(out, landing, 1.35, wrap=False)
    return fade_edges(normalize(out, -2))


def metal_strip() -> np.ndarray:
    """P11: prying a panel off a wreck: a loud dented clank, a rattle of loose metal, a short screech."""
    hit = clank(0.6, [(310, 1.0, 0.12), (787, 0.7, 0.09), (1460, 0.45, 0.07), (2390, 0.25, 0.05)])
    n = len(hit)
    t = t_axis(n)
    rattle = oneshot_noise(n, bp(4200, 1.0)) * decay(n, 0.08, attack=0.01)
    screech = np.sin(2 * np.pi * np.cumsum(1900 - 500 * t) / SR) * np.exp(-np.abs(t - 0.22) / 0.05) * 0.25
    out = hit + 0.35 * normalize(rattle, 0) + screech + 0.5 * thump(0.6, 110, 50, 0.08)
    return fade_edges(normalize(out, -3))


def sweet_hit() -> np.ndarray:
    """A swing meeting a deposit's glowing spot: a clean, bright double ring, so you hear you got it."""
    n = seconds(0.55)
    out = np.zeros(n)
    place(out, clank(0.4, [(1568, 1.0, 0.09), (3136, 0.35, 0.05)]), 0.0, wrap=False)
    place(out, clank(0.45, [(2349, 1.0, 0.13), (4698, 0.25, 0.06)]), 0.07, wrap=False)
    return fade_edges(normalize(out, -5))


def reload_click() -> np.ndarray:
    """A magazine going in and the slide racking: two metal clicks."""
    n = seconds(0.45)
    out = np.zeros(n)
    place(out, clank(0.12, [(1800, 1.0, 0.015), (3100, 0.5, 0.01)]), 0.02, wrap=False)
    place(out, clank(0.15, [(1200, 1.0, 0.02), (2600, 0.7, 0.012)]) + 0.4 * thump(0.15, 300, 150, 0.02), 0.27, wrap=False)
    return fade_edges(normalize(out, -8))


def mag_out() -> np.ndarray:
    """V16: a magazine-release click followed by the polymer magazine sliding out of the well."""
    n = seconds(0.30)
    t = t_axis(n)
    out = np.zeros(n)
    release = clank(0.08, [(2300, 1.0, 0.009), (4100, 0.45, 0.006)])
    place(out, release, 0.012, wrap=False)
    slide_env = np.sin(np.pi * np.clip((t - 0.055) / 0.20, 0.0, 1.0)) ** 2
    slide = oneshot_noise(n, lambda f: bp(1300, 1.2)(f) * hp(260, 2)(f)) * slide_env
    out += 0.34 * normalize(slide, 0)
    return fade_edges(normalize(out, -8))


def mag_in() -> np.ndarray:
    """V16: a firm polymer body-clack and metal catch as a magazine seats."""
    n = seconds(0.20)
    out = 0.42 * thump(0.20, 260, 105, 0.025)
    body = oneshot_noise(n, bp(720, 1.0)) * decay(n, 0.018, attack=0.002)
    out += 0.50 * normalize(body, 0)
    catch = clank(0.12, [(1450, 1.0, 0.018), (2950, 0.65, 0.010), (4800, 0.22, 0.006)])
    place(out, catch, 0.045, wrap=False)
    out -= np.mean(out)
    return fade_edges(normalize(out, -5))


def slide_rack() -> np.ndarray:
    """V16: a pistol slide drawn back and slammed forward, two tight metallic shlicks."""
    n = seconds(0.36)
    out = np.zeros(n)
    for at, direction in ((0.015, 1.0), (0.175, -1.0)):
        m = seconds(0.15)
        tt = np.linspace(0.0, 1.0, m)
        rasp = oneshot_noise(m, bp(2100 if direction > 0 else 2500, 1.0))
        rasp *= np.sin(np.pi * tt) ** 1.5 * (0.78 + 0.22 * np.sin(2 * np.pi * (18 * tt + direction * tt * tt)))
        place(out, 0.46 * normalize(rasp, 0), at, wrap=False)
        stop = clank(0.09, [(1750, 1.0, 0.012), (3600, 0.55, 0.007)])
        place(out, stop, at + 0.09, wrap=False)
    return fade_edges(normalize(out, -5))


def bolt_open() -> np.ndarray:
    """V16: a bolt handle lifted with a click, then the steel bolt scraped back."""
    n = seconds(0.36)
    t = t_axis(n)
    out = np.zeros(n)
    place(out, clank(0.09, [(1250, 1.0, 0.014), (2750, 0.55, 0.009)]), 0.012, wrap=False)
    scrape_env = np.sin(np.pi * np.clip((t - 0.075) / 0.25, 0.0, 1.0)) ** 1.4
    scrape = oneshot_noise(n, bp(1050, 1.1)) * scrape_env
    scrape *= 0.78 + 0.22 * np.sin(2 * np.pi * 31 * t)
    out += 0.42 * normalize(scrape, 0)
    return fade_edges(normalize(out, -7))


def bolt_close() -> np.ndarray:
    """V16: the bolt scraped forward, then locked down with a solid steel click."""
    n = seconds(0.34)
    t = t_axis(n)
    scrape_env = np.sin(np.pi * np.clip((t - 0.012) / 0.23, 0.0, 1.0)) ** 1.5
    scrape = oneshot_noise(n, bp(950, 1.1)) * scrape_env
    scrape *= 0.8 + 0.2 * np.sin(2 * np.pi * 27 * t)
    out = 0.40 * normalize(scrape, 0)
    lock = clank(0.11, [(1050, 1.0, 0.022), (2350, 0.65, 0.012), (3900, 0.25, 0.007)])
    lock += 0.35 * thump(0.11, 240, 105, 0.025)
    place(out, lock, 0.225, wrap=False)
    return fade_edges(normalize(out, -5))


def round_in() -> np.ndarray:
    """V16: one brass cartridge pressed past a rifle magazine's feed lips."""
    n = seconds(0.13)
    scrape = oneshot_noise(n, bp(2400, 0.8)) * decay(n, 0.018, attack=0.006)
    click_ = clank(0.10, [(2850, 1.0, 0.016), (5100, 0.42, 0.009), (6900, 0.18, 0.005)])
    out = 0.28 * normalize(scrape, 0)
    place(out, click_, 0.025, wrap=False)
    return fade_edges(normalize(out, -9), ms=2)


def gun_handle() -> np.ndarray:
    """V16: subdued cloth movement and small metal contact while turning a gun over."""
    n = seconds(0.48)
    t = t_axis(n)
    cloth_env = np.sin(np.pi * np.clip(t / 0.22, 0.0, 1.0)) ** 2
    cloth_env += 0.7 * np.sin(np.pi * np.clip((t - 0.22) / 0.22, 0.0, 1.0)) ** 2
    cloth = oneshot_noise(n, lambda f: bp(750, 1.3)(f) * lp(2600, 2)(f)) * cloth_env
    out = 0.42 * normalize(cloth, 0)
    place(out, 0.18 * clank(0.11, [(1350, 1.0, 0.018), (2750, 0.35, 0.010)]), 0.16, wrap=False)
    return fade_edges(normalize(out, -14), ms=7)


def blade_handle() -> np.ndarray:
    """V16: a quiet grip shift, with a soft leather-and-wood creak."""
    n = seconds(0.40)
    t = t_axis(n)
    rate = 38 + 18 * np.sin(2 * np.pi * 1.8 * t)
    phase = np.cumsum(rate) / SR
    creak = pad_shape(((phase % 1.0) < 0.12).astype(float) - 0.12, bp(820, 0.8))
    creak *= np.sin(np.pi * np.clip((t - 0.025) / 0.33, 0.0, 1.0)) ** 2
    grip = oneshot_noise(n, bp(420, 1.1)) * np.sin(np.pi * np.clip(t / 0.30, 0.0, 1.0)) ** 2
    return fade_edges(normalize(creak + 0.32 * normalize(grip, 0), -15), ms=7)


def pad_shape(x: np.ndarray, gain) -> np.ndarray:
    """shape() for a one-shot: padded so the circular filter can't wrap the tail onto the head."""
    return shape(np.concatenate([x, np.zeros(len(x))]), gain)[: len(x)]


def saw_sweep(n: int, f_of_t: np.ndarray) -> np.ndarray:
    """A sawtooth following a frequency curve (Hz per sample)."""
    phase = np.cumsum(f_of_t) / SR
    return 2.0 * (phase % 1.0) - 1.0


def sting_close() -> np.ndarray:
    """S4 jumpscare sting: a sharp noise slap, a dissonant two-voice stab that falls away, and a low thud."""
    n = seconds(0.75)
    t = t_axis(n)
    slap = oneshot_noise(n, bp(2600, 1.6)) * decay(n, 0.03, attack=0.001)
    f = 470.0 * 2.0 ** (-t * 1.4)
    stab = saw_sweep(n, f) + 0.8 * saw_sweep(n, f * 1.0595 * 1.3)  # a minor second over, up a bit: never a chord
    stab = pad_shape(stab * decay(n, 0.2, attack=0.004), lp(3200, 2))
    thud = thump(0.75, 160, 42, 0.13)
    out = normalize(slap, 0) + 0.9 * normalize(stab, 0) + 1.1 * thud
    return fade_edges(normalize(out, -2))


def sting_horde() -> np.ndarray:
    """S4 horde sting: a cluster of detuned tones rising for a second over a rumble, a hit, then a long dark
    tail (a mob has turned on you)."""
    n = seconds(2.6)
    t = t_axis(n)
    rise_len = 1.15
    cluster = np.zeros(n)
    for k, ratio in enumerate([1.0, 1.02, 1.5, 1.53, 2.03]):
        f = 95.0 * ratio * 2.0 ** (np.clip(t / rise_len, 0, 1) * 1.0)
        cluster += (0.8 ** k) * saw_sweep(n, f)
    swell = np.clip(t / rise_len, 0, 1) ** 1.5 * (t < rise_len)
    cluster = pad_shape(cluster * swell, lp(1800, 2))
    rumble = oneshot_noise(n, lp(90, 2)) * np.clip(t / 0.3, 0, 1) * (t < rise_len + 0.1)
    hit = np.zeros(n)
    place(hit, normalize(oneshot_noise(seconds(0.3), bp(1800, 1.5)) * decay(seconds(0.3), 0.025, attack=0.001), 0), rise_len, wrap=False)
    place(hit, 1.3 * thump(0.8, 140, 36, 0.18), rise_len, wrap=False)
    tail = oneshot_noise(n, lp(600, 2)) * decay(n, 0.5, attack=0.01)
    tail = np.roll(tail, seconds(rise_len)) * (t >= rise_len)
    out = 0.9 * normalize(cluster, 0) + 0.7 * normalize(rumble, 0) + normalize(hit, 0) + 0.5 * normalize(tail, 0)
    return fade_edges(normalize(out, -1))


def impact(surface: str) -> np.ndarray:
    """A hard leading edge, then the particular object ringing or shedding chips."""
    n = seconds({"steel": 0.92, "timber": 0.31, "stone": 0.43, "ground": 0.23}[surface])
    t = t_axis(n)
    x = oneshot_noise(n, bp(3200, 1.2)) * decay(n, 0.009, 0.0004)
    if surface == "steel":
        for hz, amp, tail in [(327, .32, .15), (576, .34, .22), (1313, .24, .16),
                              (1871, .17, .081), (3347, .11, .074)]:
            x += amp * np.sin(2 * np.pi * hz * t) * decay(n, tail)
        x += .36 * oneshot_noise(n, bp(605, .45)) * decay(n, .075)
    elif surface == "timber":
        x += 3.8 * oneshot_noise(n, bp(225, .7)) * decay(n, .043)
        x += .67 * np.sin(2 * np.pi * (182 * t - 230 * t**2)) * decay(n, .036)
        place(x, .36 * oneshot_noise(n, bp(1800, 1.0)) * decay(n, .02), .026, wrap=False)
    elif surface == "stone":
        x += 1.6 * oneshot_noise(n, bp(880, .88)) * decay(n, .028)
        for offset in (.024, .061, .11, .143, .235, .29):
            place(x, oneshot_noise(n, bp(rng.uniform(1800, 4800), .57)) *
                  decay(n, .007) * (.37 - offset), offset, wrap=False)
    else:
        x = oneshot_noise(n, lp(940)) * decay(n, .045) + .14 * x
    return fade_edges(x, 1.0) * (.86 / np.max(np.abs(x)))


def pass_by(bolt: bool) -> np.ndarray:
    """A narrow rush of air or a sharper crack crossing the listener."""
    n = seconds(.21 if bolt else .115)
    t = t_axis(n)
    u = t / t[-1]
    x = oneshot_noise(n, bp(840 if bolt else 3200, 1.1))
    x += .27 * np.sin(2 * np.pi * (810 if bolt else 2740) * t * (1 - .35 * u))
    x *= np.exp(-32 * (u - .41)**2)
    if not bolt:
        x += noise(n) * decay(n, .008)
    return fade_edges(x, 1.0) * (.73 / np.max(np.abs(x)))


def locator(relay: bool) -> np.ndarray:
    """Wayline range transducer or the same pulse through an ageing PA horn."""
    x = np.zeros(seconds(1.65 if relay else 0.57))
    t = t_axis(seconds(0.58 if relay else 0.36))
    f = 563 if relay else 1420
    phase = 2 * np.pi * (f * t + 1.8 * (1 - np.exp(-100 * t)) + 0.28 * t * np.sin(52 * t))
    ping = np.sin(phase) + .24 * np.sin(2 * phase) + .13 * np.sin(phase * 2.68)
    ping *= decay(len(t), .168 if relay else .084)
    if relay:
        ping = np.tanh(2.15 * ping) + .025 * noise(len(t)) * decay(len(t), .22)
    for at in ([.04, .45, .86] if relay else [.015]):
        place(x, ping, at)
        place(x, ping * .15, at + .091)
    place(x, clank(.07, [(670, .48, .014), (3100, .3, .01)]), 0.0)
    return normalize(fade_edges(x))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--only", nargs="*", default=None, help="make only these sounds (by file name)")
    only = parser.parse_args().only
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    OUT.mkdir(parents=True, exist_ok=True)
    loops = {"hum_smelter": smelter, "hum_press": press, "hum_purifier": purifier, "hum_canner": canner,
             "engine_generator": generator, "engine_car": car_engine, "rail_roll": rail_roll, "wind_day": lambda: wind(False),
             "wind_night": lambda: wind(True)}
    shots = {"swing": swing, "hit_body": hit_body, "bash": bash, "turret_shot": turret_shot, "door": door,
             "build_place": build_place, "click": click, "horn": horn,
             "shot_pistol": lambda: gunshot(False, False), "shot_rifle": lambda: gunshot(True, False),
             "shot_shotgun": shotgun_shot, "shot_crossbow": crossbow_shot,
             "shot_pistol_suppressed": lambda: gunshot(False, True), "shot_rifle_suppressed": lambda: gunshot(True, True),
             "reload": reload_click,
             # V16: reload choreography and weapon inspection handling
             "mag_out": mag_out, "mag_in": mag_in, "slide_rack": slide_rack,
             "bolt_open": bolt_open, "bolt_close": bolt_close, "round_in": round_in,
             "shell_in": shell_in, "pump_back": lambda: pump(True), "pump_forward": lambda: pump(False),
             "draw_string": draw_string, "bolt_in": bolt_in_sound,
             "bottle_break": bottle_break_sound, "pipe_bomb": pipe_bomb_sound,
             "gun_handle": gun_handle, "blade_handle": blade_handle,
             "sting_close": sting_close, "sting_horde": sting_horde,  # S4: jumpscares
             "creak": creak, "clang_far": clang_far,  # V4: ambience
             "headshot": headshot,  # V7
             "weapon_break": weapon_break,  # V9
             "glass_break": glass_break, "wood_break": wood_break,  # W2
             "chop": chop, "tree_fall": tree_fall, "metal_strip": metal_strip,  # P11
             **{"strike_" + s: lambda s=s: impact(s) for s in ("steel", "timber", "ground", "stone")},
             "bolt_pass": lambda: pass_by(True), "round_pass": lambda: pass_by(False),
             "wayline_ping": lambda: locator(False), "homeward_pa": lambda: locator(True),
             "sweet_hit": sweet_hit}  # a deposit's glowing spot
    global rng
    for name, make in loops.items():
        if only is not None and name not in only:
            continue
        rng = np.random.default_rng(zlib.crc32(name.encode()))
        write_wav(name, make(), loop=True)
    for i in range(4):
        if only is not None and f"step_{i + 1}" not in only:
            continue
        rng = np.random.default_rng(zlib.crc32(f"step_{i + 1}".encode()))
        write_wav(f"step_{i + 1}", footstep(i), loop=False)
    for name, make in shots.items():
        if only is not None and name not in only:
            continue
        rng = np.random.default_rng(zlib.crc32(name.encode()))
        write_wav(name, make(), loop=False)


if __name__ == "__main__":
    main()

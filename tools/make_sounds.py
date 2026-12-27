"""Makes every sound in the game from scratch. Run: python3 tools/make_sounds.py"""
import wave, os
import numpy as np
SR = 22050
OUT = os.path.join(os.path.dirname(__file__), '../Ruly/Sounds')
rng = np.random.default_rng(7)
BEAT = SR // 2                      # 120 bpm
N = BEAT * 32                       # 8 bars, 16 s
hz = lambda m: 440 * 2 ** ((m - 69) / 12)

def save(name, x, peak):
    x = x / np.abs(x).max() * peak
    with wave.open(f'{OUT}/{name}.wav', 'wb') as f:
        f.setparams((1, 2, SR, 0, 'NONE', ''))
        f.writeframes((x * 32767).astype('<i2'))

def env(n, a, d):
    t = np.arange(n) / SR
    e = np.minimum(1, t / a) * np.exp(-t / d)
    e[-64:] *= np.linspace(1, 0, 64)
    return e
def tone(m, secs, d, harm, a=.004):
    n = int(secs * SR); t = np.arange(n) / SR
    return sum(g * np.sin(2 * np.pi * hz(m) * k * t) for k, g in harm) * env(n, a, d)
def lowpass(x, k):
    return np.convolve(x, np.hanning(k) / np.hanning(k).sum(), 'same')
def put(buf, beat, s, g=1):         # tails wrap round, so the loop is seamless
    i = (int(beat * BEAT) + np.arange(len(s))) % N
    np.add.at(buf, i, s * g)

chords = [(57, 60, 64), (53, 57, 60), (48, 52, 55), (55, 59, 62)] * 2   # Am F C G
t = np.arange(int(.22 * SR)) / SR
kick = np.sin(2 * np.pi * (48 * t + 95 * .035 * (1 - np.exp(-t / .035)))) * env(len(t), .001, .08)
noise = lambda s: rng.standard_normal(int(s * SR))
hat = np.diff(noise(.05), prepend=0) * env(int(.05 * SR), .001, .014)
clap = (lambda n: n - lowpass(n, 25))(noise(.16)) * env(int(.16 * SR), .001, .045)

base, l1, l2, l3, l4 = (np.zeros(N) for _ in range(5))
for b in range(32):
    put(base, b, kick, .9)
    put(base, b + .5, hat, .16)
pluck = [(1, 1), (2, .35), (3, .12)]
for bar, ch in enumerate(chords):
    for k, step in enumerate([0, 1.5, 3]):
        for m in ch: put(base, bar * 4 + step, tone(m + 12, .5, .13, pluck), .13)
    root = ch[0] - 24 if ch[0] > 52 else ch[0] - 12
    for k, step in enumerate([0, .75, 1.5, 2, 2.75, 3.5]):        # bass
        put(l1, bar * 4 + step, tone(root + (12 if k in (2, 5) else 0), .35, .16, [(1, 1), (2, .5), (3, .25), (4, .1)]), .5)
    for b in (1, 3): put(l2, bar * 4 + b, clap, .5)                # claps and busy hats
    for s in range(16): put(l2, bar * 4 + s / 4, hat, .22 if s % 4 == 2 else .1)
    notes = [ch[0], ch[1], ch[2], ch[0] + 12, ch[2], ch[1] + 12, ch[2], ch[0] + 12]
    for s in range(16): put(l3, bar * 4 + s / 4, tone(notes[s % 8] + 12, .25, .07, [(1, 1), (3, .3), (5, .12)]), .2)
tune = [(0, 76), (1, 72), (1.5, 74), (2.5, 76), (4, 77), (5, 72), (6.5, 69), (8, 72), (9, 76), (9.5, 79), (10.5, 76), (12, 74), (13.5, 71), (14.5, 74), (15, 79)]
for rep in (0, 16):
    for s, m in tune: put(l4, rep + s, tone(m + 12, .6, .2, [(1, 1), (2, .25), (4, .08)]), .3)
for name, x, p in [('layer0', base, .6), ('layer1', l1, .42), ('layer2', l2, .3), ('layer3', l3, .24), ('layer4', l4, .28)]: save(name, x, p)

n = int(.32 * SR); u = np.linspace(0, 1, n)
save('whoosh', (lowpass(noise(.33)[:n], 9) - lowpass(noise(.33)[:n], 60)) * np.sin(np.pi * u) ** 2, .35)
w = np.zeros(int(.8 * SR))
for i, m in enumerate((72, 76, 79, 84)):
    s = tone(m, .45, .13, [(1, 1), (2, .3)]); a = int(i * .075 * SR); w[a:a + len(s)] += s
save('warning', w, .5)
n = int(.4 * SR); u = np.arange(n) / SR
save('rule', np.sin(2 * np.pi * (160 * u + 900 * u ** 2)) * env(n, .004, .13) + .5 * np.sin(2 * np.pi * 55 * u) * env(n, .002, .15), .6)
n = int(.9 * SR); u = np.arange(n) / SR
save('impact', np.sin(2 * np.pi * (45 * u + 14 * (1 - np.exp(-u / .1)))) * env(n, .001, .25) + .5 * lowpass(noise(.9)[:n], 5) * env(n, .001, .09), .85)
save('start', np.concatenate([tone(76, .08, .06, pluck), tone(83, .3, .1, pluck)]), .4)

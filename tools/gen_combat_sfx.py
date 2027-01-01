"""G174: deterministic mono one-shots. Run with Python 3, no sample inputs."""
from math import exp, sin, tau
from pathlib import Path
from random import Random
import struct
import wave

OUT = Path(__file__).resolve().parents[1] / 'client/godot/assets/audio'
RATE = 44100


def tone(t, freq, decay, sweep=0, attack=.002):
    if t <= 0:
        return 0
    phase = freq*t + sweep*.036*(1-exp(-t/.036))
    return sin(tau*phase)*min(1, t/attack)*exp(-t/decay)


def ping(t, f, d):
    return tone(t, f, d) + .34*tone(t, f*2.02, d*.6) + .12*tone(t, f*3.8, d*.24)


def render(name, duration, sound):
    noise = Random(174)
    samples = []
    low = mid = 0
    for i in range(int(duration*RATE)):
        t = i/RATE
        white = noise.uniform(-1, 1)
        mid += .35*(white-mid)
        low += .055*(white-low)
        samples.append(sound(t, mid-low, low)*min(1, t/.001, (duration-t)/.028))
    gain = 23500/max(map(abs, samples))
    with wave.open(str(OUT / (name+'.wav')), 'wb') as wav:
        wav.setparams((1, 2, RATE, 0, 'NONE', ''))
        wav.writeframes(b''.join(struct.pack('<h', round(x*gain)) for x in samples))


if __name__ == '__main__':
    # Crack, falling body and two slightly detuned metallic partials.
    render('crit', .38, lambda t, n, b: n*1.7*exp(-t/.022) + tone(t, 90, .075, 290)
           + .42*ping(t-.012, 1580, .082) + .26*tone(t-.016, 1611, .085))
    render('loot', .34, lambda t, n, b: .62*ping(t, 1330, .046) + ping(t-.052, 2020, .061)
           + .65*n*exp(-t/.009))
    render('spell_hit', .43, lambda t, n, b: tone(t, 137, .088, 440) + 3*b*exp(-t/.092)
           + .35*tone(t, 860, .071, -510) + n*exp(-t/.075))
    render('collapse', .55, lambda t, n, b: tone(t, 68, .12, 138) + 4*b*exp(-t/.106)
           + 1.6*n*exp(-abs(t-.118)/.037))
    render('level_up', 1.48, lambda t, n, b: 2.8*b*exp(-abs(t-.16)/.089)
           + sum(ping(t-delay, freq, .24) for delay, freq in
                 [(0, 660), (.082, 830.61), (.165, 987.77), (.26, 1320), (.28, 1975.54)]))

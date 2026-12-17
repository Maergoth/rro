"""Offline car and bicycle stems. Deterministic original sounds at 32 kHz.
The repeating sources use whole cycles and periodic filtered noise so neither
a change of pitch nor a loop wrap adds a click. No runtime waveform building.
"""
from pathlib import Path
import numpy as np
import soundfile as sf

OUT = Path(__file__).resolve().parents[2]/"apps"/"client-godot"/"assets"/"sound"/"road"
OUT.mkdir(exist_ok=True, parents=True)
SR = 32000
tau = 2*np.pi
t = np.arange(2*SR)/SR
bins = np.fft.rfftfreq(t.size,1/SR)
rng = np.random.default_rng(312443)


def band(center,width):
    freq = np.exp(-.5*((bins-center)/width)**2)
    freq[0] = 0
    y = np.fft.irfft(freq*np.exp(1j*rng.uniform(-np.pi,np.pi,len(bins))))
    return y/y.std()


def save(name,y,loop=True):
    y -= y.mean()
    a = np.tanh(.63*y/y.std())*.79
    file = OUT/(name+".ogg")
    with sf.SoundFile(file,"w",SR,1,subtype="VORBIS",compression_level=.32) as stream:
        for i in range(0,len(y),4096):stream.write(a[i:i+4096])
    wave,sr = sf.read(file)
    assert len(a)==len(wave) and sr==SR and np.max(np.abs(wave))<1.
    if loop:assert abs(wave[0]-wave[-1]) < np.max(np.abs(np.diff(wave)))
    print(f"{name:12} {len(wave)/SR:4.2f}s {wave.std():.3f} RMS")


# Two crank turns per firing sequence. Unequal pulse strengths and timing
# shape a different exhaust note for fours, sixes and cross-plane eights.
crank = 20*t+.0023*band(3,1.6)+.0007*band(11,5)
for name, cylinders in {
    "four":[1,.84,.94,.76],
    "six":[1,.83,.88,.78,.86,.79],
    "eight":[1,.51,.9,1,.46,.98,.48,.65],
}.items():
    motor = np.zeros_like(t)
    for i,amp in enumerate(cylinders):
        phase = (crank-i/len(cylinders)-rng.uniform(-.004,.004))%1
        pulse = phase*len(cylinders)
        motor += amp*np.exp(-2.43*pulse)*(np.sin(tau*(pulse+.1*(1-np.exp(-14*pulse))))
                                        +.36*np.sin(tau*1.92*pulse))
    save(name,motor*(1+.11*band(6,3))+.043*band(195,104)+.019*band(435,153))
save("intake",(.4+.18*np.sin(crank*tau*4))*band(395,160)+.24*band(864,296)+.12*band(1680,492))
save("electric",np.sin(tau*165*t)+.33*np.sin(tau*330*t)+.12*np.sin(tau*990*t)+.34*band(290,65))
save("tire",band(113,51)+.67*band(252,127)+.28*band(688,253)+.17*band(1564,601))
save("wind",band(171,64)*(.78+.15*band(2,1.25))+.57*band(621,325)+.3*band(2013,654))
save("brake",.37*band(933,381)+.17*band(2583,437)+.26*np.sin(tau*1026*t+.63*band(3,1.2))+.77*band(301,145))

# Each link and pawl impact excites two damped modes. The driven chain
# pulses twice per turn of the pedals, the hub ticks as the rider coasts.
for name,ticks,decay,hz in [("chain",44,367,763),("hub",40,411,1570)]:
    phase = t*ticks % 1 / ticks
    click = (np.sin(tau*hz*phase)+.44*np.sin(tau*hz*2.51*phase)+.42*band(1304,695))
    save(name,click*np.exp(-decay*phase)*(.68+.31*np.sin(tau*2*t))+.048*band(863,525))

for name,hz,ring in [("dent",68,182),("spokes",215,876)]:
    body = np.zeros_like(t)
    for delay,gain,pitch,duration in [(0.,1.,hz,.127),(.027,.91,ring,.051),(.085,.43,hz*1.22,.064),
                                      (.142,.14,ring*2.54,.049),(.199,.13,ring*1.46,.12)]:
        u = np.maximum(t-delay,0.)
        clang = np.sin(tau*pitch*u)+.37*np.sin(tau*pitch*2.14*u)+.89*band(1047,788)*np.exp(-39*u)
        body += gain*(1-np.exp(-2300*u))*np.exp(-u/duration)*clang
    save(name,body[:SR],False)

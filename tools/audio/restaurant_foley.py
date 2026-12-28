"""Render the original shift effects. Run with py -3.12 tools/audio/restaurant_foley.py."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "apps/client-godot/assets/sound"
sys.path.insert(0, str(ROOT / "run/voice/py"))
import numpy as np
import soundfile as sf

SR = 32000
TAU = 2 * np.pi
rng = np.random.default_rng(16436)


def span(duration):
    return np.arange(round(duration * SR)) / SR


def grain(t, low, high):
    f = np.fft.rfftfreq(len(t), 1 / SR)
    band = (f / low) ** 2 / (1 + (f / low) ** 2) / (1 + (f / high) ** 4)
    s = np.fft.irfft(np.fft.rfft(rng.normal(size=len(t))) * band, n=len(t))
    return s / np.std(s)


class Sound:
    def __init__(self, length):
        self.mix = np.zeros_like(span(length))

    def add(self, at, s):
        start = round(at * SR)
        if start >= len(self.mix):
            return
        end = min(start + len(s), len(self.mix))
        self.mix[start:end] += s[:end-start]

    def scrape(self, at, seconds, low, high, volume):
        t = span(seconds)
        friction = (.58 + .22 * np.sin(67*t + 2*np.sin(41*t)) +
                    .17 * np.sin(109*t) + .13 * grain(t, 10, 93))
        self.add(at, volume * grain(t, low, high) * friction * np.sin(np.pi*t/seconds)**1.25)

    def knock(self, at, pitch, volume, decay=.043, hardness=1):
        t = span(decay*7)
        body = sum(np.sin(TAU*pitch*k*t) * np.exp(-t*np.sqrt(k)/decay) / k**.9
                   for k in (1, 1.52, 2.61, 4.16))
        body += .94 * grain(t, pitch*.7, pitch*3.6)*np.exp(-1.5*t/decay)
        body += hardness * grain(t, 830, 6400)*np.exp(-250*t)
        self.add(at, volume * body * (1 - np.exp(-1350*t)))

    def clink(self, at, pitch, volume, seconds=.115):
        t = span(seconds*7)
        body = sum(np.sin(TAU*pitch*k*t)*np.exp(-k*t/seconds)/k
                   for k in (1, 1.78, 2.83, 3.36))
        body += grain(t, 930, 4800)*np.exp(-150*t)
        self.add(at, volume*body*(1-np.exp(-2800*t)))

    def beads(self, at, duration, volume, count):
        for _ in range(count):
            t = span(.057)
            pitch = rng.uniform(350, 2100)
            drop = np.sin(TAU*pitch*(t + 5*t*t)) * np.exp(-101*t)*(1-np.exp(-3000*t))
            self.add(at+rng.uniform(0,duration), volume*rng.uniform(.35,1.)*drop)

    def save(self, name):
        # Short, irregular early reflections let the scattered little hits
        # share a room. Fade off the last reflection before encoding.
        result = self.mix.copy()
        for delay, amount in [(.014,.15),(.021,-.08),(.047,.06),(.074,.038)]:
            n = round(delay * SR)
            result[n:] += amount*self.mix[:-n]
        result = np.tanh(result*2.0/abs(result).max())*.81
        result[-680:] *= np.linspace(1,0,680)
        path = OUT / (name+".ogg")
        sf.write(path, result, SR, subtype="VORBIS", compression_level=.36)
        data, rate = sf.read(path)
        assert rate == SR and len(data) == len(result) and np.std(data)>.01 and np.max(abs(data)) < 1, name
        print(f"{name:16} {len(data)/SR:.2f}s  {20*np.log10(np.std(data)):.1f} dB RMS")


def impacts():
    for kind in ["bump","fall","slip"]:
        fall = kind != "bump"
        s = Sound(1.41 if fall else .64)
        # Two fabrics catch. Rubber scrapes sideways, followed by hands,
        # hip, clothing settling and the light rattle of a belt buckle.
        s.scrape(0,.19,230,3450,.43)
        s.knock(.057,138,.49,.03,.3)
        s.scrape(.094,.235,420,1600,.48)
        if kind == "slip":
            s.scrape(.023,.45,1250,7350,.57)
            s.beads(.025,.53,.22,68)
        if fall:
            s.scrape(.167,.27,130,4200,.84)
            s.knock(.327,224,.46,.029,1.6)
            s.knock(.39,91,.71,.063,.29)
            s.knock(.448,69,1.26,.087,.14)
            s.knock(.533,121,.54,.055,.36)
            s.clink(.546,1850,.105,.065)
            s.clink(.587,1976,.07,.053)
            s.scrape(.448,.47,106,1630,.51)
            s.scrape(.796,.36,300,2650,.21)
        else:
            s.knock(.146,91,.46,.05,.2)
            s.scrape(.195,.32,120,1950,.18)
        s.save(kind)
    for lost in ["drink_drop","tray_drop"]:
        s = Sound(1.48)
        s.scrape(.068,.29,90,790,.14)
        s.knock(.278,191,.7,.037,1.4)
        s.clink(.284,1082,.57)
        if lost == "drink_drop":
            s.clink(.415,1680,.32)
            s.scrape(.28,.63,515,6250,.76)
            s.beads(.328,.785,.34,184)
            for i in range(16):
                s.knock(rng.uniform(.35,.86),rng.uniform(870,1550),.109,.012)
        else:
            s.knock(.43,123,.53,.09)
            for i in range(28):
                s.clink(.32+.72*(i/28)**1.65,rng.uniform(920,3140),.52*(1-i/29),.053)
            s.scrape(.47,.69,230,2940,.25)
        s.save(lost)


def handling():
    for kind in ["glass_load","plate_load","rack_slide"]:
        rack = kind == "rack_slide"
        s = Sound(1.21 if rack else .81)
        s.scrape(.001,.69 if rack else .185,204,2120,.13)
        s.knock(.63 if rack else .12,172,.36)
        glass = kind == "glass_load"
        for i in range(12 if rack else 5):
            at = rng.uniform(.04,.74) if rack else rng.uniform(.1,.36)
            s.clink(at,rng.uniform(1480,2400) if glass else rng.uniform(880,1280),
                    .21 if i<2 else .13,.088 if glass else .055)
            s.knock(at+.003,350,.13,.015)
        if glass:
            s.beads(.04,.26,.072,19)
        if rack:
            s.knock(.687,233,.25,.06)
        s.save(kind)
    s = Sound(1.18)
    s.knock(.02,185,.36)
    s.scrape(.054,.28,500,3350,.33)
    s.knock(.265,357,.27,.02)
    s.scrape(.239,.54,160,1040,.17)
    s.knock(.67,124,.43,.08,.27)
    s.clink(.72,712,.093)
    s.save("door_leaf")
    s = Sound(.66)
    s.knock(.003,380,.38,.036)
    s.scrape(.073,.21,831,3900,.24)
    s.knock(.234,285,.74,.027)
    s.knock(.29,117,.54,.068)
    s.clink(.3,1724,.105)
    s.save("deadbolt")
    s = Sound(.95)
    s.scrape(.002,.55,150,830,.46)
    for i in range(4):
        s.knock(.053+i*.114,146+i*8,.19,.027,.28)
    s.knock(.537,104,.48,.04)
    s.save("chair")
    s = Sound(.94)
    s.knock(.01,216,.47,.052)
    s.knock(.19,136,.72,.065)
    s.scrape(.073,.62,283,1830,.275)
    s.clink(.223,1010,.12)
    s.beads(.18,.43,.147,48)
    s.save("bucket")
    s = Sound(.84)
    s.knock(.016,253,.44,.048)
    s.scrape(.14,.42,115,1170,.41)
    s.knock(.471,193,.57,.043)
    s.clink(.509,1634,.094)
    s.save("tool")
    s = Sound(4.47)
    s.knock(.007,481,.36)
    s.scrape(.031,.336,325,3200,.26)
    t = span(3.89)
    water = .142*grain(t,570,5700)+.057*grain(t,124,395)
    s.add(.12,water*(1-np.exp(-8*t))*np.clip((3.89-t)*4,0,1))
    for i in range(8):
        s.scrape(.56+i*.362,.368,985,6730,.21)
    s.beads(.24,3.85,.209,469)
    s.knock(3.87,527,.235)
    s.save("handwash")
    s = Sound(.215)
    s.knock(.001,935,.28,.012)
    s.knock(.052,762,.22,.016)
    s.save("wind")
    s = Sound(1.32)
    for at in [.03,.132,.234,.547,.649,.751]:
        t = span(.064)
        wave = np.sin(1930*TAU*t)+.22*np.sin(3860*TAU*t)
        s.add(at,wave*np.sin(np.pi*t/.064)**.34)
    s.save("timer")
    # The restroom has two compact sliding leaves, not the front door's latch.
    s = Sound(.52)
    s.knock(.004,256,.17,.024,.38)
    s.scrape(.012,.218,120,1080,.41)
    s.scrape(.052,.16,520,2950,.115)
    s.knock(.214,137,.32,.035,.17)
    s.knock(.24,159,.13,.032,.09)
    s.save("panel_slide")


def ticket_printer():
    # Short thermal feed, a pause, then the roller clutch and paper cut.
    rng.bit_generator.state = np.random.default_rng(2579).bit_generator.state
    s = Sound(.89)
    for at,duration in [(.026,.101),(.168,.302)]:
        t = span(duration)
        motor = np.sin(TAU*(643*t + 36*t*t)) + .38*np.sin(TAU*1256*t)
        feed = grain(t,750,4600)*(.64+.3*np.cos(87*TAU*t))
        s.add(at, (.073*motor+.122*feed)*np.sin(np.pi*t/duration)**.26)
        for i in range(int(duration/.023)):
            s.knock(at+.023*i,319,.093,.009,.2)
    s.knock(.491,280,.24,.019,.7)
    s.scrape(.503,.113,1470,6300,.31)
    s.knock(.603,235,.42,.031,.55)
    s.knock(.646,379,.18,.017,.38)
    s.save("ticket_print")


def cleaning():
    # A dry push and a short steel-pad stroke, with different friction
    # bands from the soft sponge and water effects.
    rng.bit_generator.state = np.random.default_rng(73012).bit_generator.state
    s = Sound(.35)
    s.scrape(.008,.26,460,3470,.44)
    for i in range(8):
        s.scrape(.014+.019*i,.125,1380,6010,.08)
    s.save("sweep")

    s = Sound(.23)
    s.scrape(.012,.151,770,6200,.42)
    s.scrape(.025,.166,310,1700,.32)
    for i in range(8):
        s.clink(.03+.014*i,1030+71*i,.029,.018)
    s.save("scour")

    # The brush motor sits under a wider rush of air. Give the edges a
    # short crossfade when a long stroke triggers another pass.
    s = Sound(.77)
    t = span(.77)
    phase = TAU*(153*t+.051*np.sin(12*t))
    motor = .30*np.sin(phase)+.41*np.sin(2*phase)+.13*np.sin(4*phase)
    rush = .65*grain(t,135,1140)+.24*grain(t,1130,4800)
    envelope = np.clip(np.minimum(t,.77-t)/.15,0,1)
    s.add(0,(motor+rush)*np.sin(.5*np.pi*envelope)**2)
    s.save("vacuum")


def bar_foley():
    # Keep these reproducible without rerendering the rest of the sound bank.
    rng.bit_generator.state = np.random.default_rng(7071).bit_generator.state
    for soda in (False, True):
        s = Sound(5.5)
        t = span(5.5)
        if soda:
            s.knock(.002, 580, .48, .012, .67)
            # The valve opens quickly. Fine, irregular carbonation breaks up the jet.
            s.add(.018, (.042*grain(t, 3700, 6600)+.058*grain(t, 450, 1480))
                  * (1-np.exp(-80*t))*(.84+.10*grain(t, 3, 27)))
            s.beads(.042, 5.44, .135, 1530)
            for at in rng.uniform(.018, 5.49, 1300):
                s.clink(at, rng.uniform(2000, 5600), rng.uniform(.01,.085), .0014)
        else:
            # Neck gulp followed by a cluster of distinct splashes on glass.
            at = .003
            while at < 5.48:
                gap = rng.uniform(.135, .29)
                w = span(.14)
                hz = rng.uniform(205, 340)
                gulp = np.sin(TAU*hz*(w+1.6*w*w))+.28*np.sin(TAU*hz*2.1*w)
                s.add(at, gulp*(1-np.exp(-120*w))*np.exp(-48*w)*rng.uniform(.13,.34))
                s.beads(at+.017, gap*.90, .14, int(gap*205))
                s.scrape(at, gap, 340, 1730, .162)
                at += gap
            s.add(.015, .027*grain(t, 350, 2550))
        s.save("soda_pour" if soda else "bottle_pour")
    for ice in (True, False):
        s = Sound(.52 if ice else .23)
        s.scrape(0, .17 if ice else .105, 740, 3200, .39)
        for i in range(12 if ice else 6):
            at = rng.uniform(.045, .29 if ice else .09)
            s.knock(at, rng.uniform(450, 1100), .31, .009)
            s.clink(at, rng.uniform(2050, 3250) if ice else rng.uniform(1000, 1450), .33, .031 if ice else .011)
        s.save("ice_drop" if ice else "shaker")


if __name__ == "__main__":
    impacts()
    handling()
    ticket_printer()
    cleaning()
    bar_foley()

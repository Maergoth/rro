"""Render original street, home and dining effects with the shift sound tools."""
from restaurant_foley import Sound, span, grain, rng, np, TAU


def soles():
    # Heel and forefoot are separate contacts. Pavers click, the wood
    # floor resonates underneath, and on grass the sole brushes through.
    for ground, pitch, snap in [('paving', 146, .68), ('floor', 103, .32), ('grass', 93, .035)]:
        for i in range(2):
            step = Sound(.36)
            hz = pitch * rng.uniform(.92, 1.08)
            step.knock(.016, hz, .36, .027, snap)
            step.knock(.081 + .014*i, hz * 1.46, .17, .016, snap*.43)
            step.scrape(.043, .176 + .025*i, 270, 2700, .083)
            if ground == 'grass':
                step.scrape(0., .281, 940, 5400, .39)
                for j in range(10):
                    step.knock(rng.uniform(.03, .204), rng.uniform(500, 1250), .036, .006, .11)
            if ground == 'floor':
                step.knock(.038, 71, .17, .049, .02)
            step.save(f'{ground}_step{i}')


def linen():
    fabric = Sound(.68)
    fabric.scrape(.006, .27, 160, 1490, .33)
    fabric.knock(.131, 83, .23, .06, .025)
    fabric.scrape(.132, .43, 330, 2710, .18)
    fabric.save('linen')


def plumbing():
    for shower in (False, True):
        n = 3. if shower else 4.
        water = Sound(n)
        t = span(n)
        if not shower:
            water.knock(.01, 647, .13, .02, .61)
            water.knock(.066, 219, .18, .04, .2)
        envelope = 1. if shower else np.clip(t*4, 0, 1)*np.clip((n-t)*12, 0, 1)
        splash = grain(t, 1160 if shower else 220, 6100 if shower else 1920)
        water.add(0, envelope*splash*(.074 + .011*grain(t, 6, 29)))
        water.beads(.07, n-.18, .16, 300 if shower else 196)
        water.save('shower' if shower else 'bath_fill')
    drain = Sound(2.4)
    drain.knock(.015, 242, .27, .032, .58)
    for i in range(39):
        t = span(.145)
        pitch = rng.uniform(97, 280)
        drop = np.sin(TAU*pitch*(t+1.4*t*t))*np.exp(-23*t)*(1-np.exp(-846*t))
        drain.add(.06+i*.053+rng.uniform(0, .049), rng.uniform(.06, .23)*drop)
    drain.scrape(.08, 2.19, 150, 1560, .135)
    drain.save('bath_drain')


def place_setting():
    dish = Sound(.77)
    dish.scrape(.011, .3, 470, 2430, .12)
    dish.clink(.147, 2233, .2, .077)
    dish.knock(.158, 462, .13, .025, .28)
    dish.clink(.337, 3170, .1, .068)
    dish.clink(.373, 1893, .17, .084)
    dish.save("cutlery")


if __name__ == '__main__':
    soles()
    linen()
    plumbing()
    place_setting()

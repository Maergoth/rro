"""The edition shoes share the trouser cuff and foot joint, not a single mesh.

All dimensions below are millimetres in the foot's bind frame. The longitudinal
stations define a last. Straps, laces and piping are swept over its actual
cross-section, so a change in toe shape carries through to the ornament.
"""

from math import cos, pi, sin

from studies import loft, shell, tube


INK = "ed_ink"
WHITE = "ed_white"

# Welt height, toe end, half-width at the ball, toe crown, heel width.
LASTS = {
    "rush_hour": (25, 198, 65, 68, 56),
    "carbon_copy": (27, 194, 67, 64, 57),
    "the_regular": (33, 185, 69, 77, 64),
    "nightcap": (31, 181, 70, 76, 65),
    "aurora": (37, 190, 71, 81, 67),
    "high_tide": (40, 189, 72, 91, 65),
    "tasting_flight": (24, 191, 65, 66, 55),
    "on_the_line": (38, 188, 69, 82, 66),
    "gilt_welcome": (22, 197, 64, 65, 56),
    "clover": (36, 185, 69, 81, 64),
    "founder": (27, 199, 64, 66, 55),
    "orbit": (40, 188, 68, 80, 66),
    "turbine": (41, 187, 69, 85, 66),
    "penny": (29, 191, 68, 73, 58),
    "streak": (36, 196, 68, 79, 65),
    "cloud": (46, 186, 70, 86, 67),
}

# Horizontal radius as a fraction of maximum width, normalized height.
ARC = [(0, 1), (.47, .96), (.78, .83), (.95, .59), (1, .28), (.985, 0)]
SECTION = [(-q, h) for q, h in ARC[:0:-1]] + ARC


def _sample(rows, t):
    for (a, *u), (b, *v) in zip(rows, rows[1:]):
        if t <= b:
            k = max(0, (t-a)/(b-a))
            return tuple(l+(r-l)*k for l, r in zip(u, v))
    return rows[-1][1:]


def _circle(r, count=12, phase=0):
    return [(r*cos(phase+i*2*pi/count), r*sin(phase+i*2*pi/count)) for i in range(count)]


def shoes(theme, side, p):
    """Append one shoe to a studies.begin/done batch, weighted to Foot_L or Foot_R."""
    base, accent, light, metal, gem = p
    sole, tip, ball, crown, heel = LASTS[theme]
    dress = sole < 30
    tall = theme in ("on_the_line", "streak")
    collar = 119 if tall else 102 if not dress else 93
    # The toe taper, forefoot roll and arch vary independently.
    toe = .74 if theme in ("carbon_copy", "penny", "high_tide", "cloud") else .52 if dress else .67
    arch = heel-4 if dress else heel-1.5
    stations = [
        (-100, 21, collar-23), (-91, heel*.77, collar), (-67, heel, collar+8),
        (-28, heel, 142), (22, arch, 141), (59, ball-6, 116),
        (88, ball-2, crown+25), (118, ball, crown+9),
        (145, ball-2, crown), (tip-14, ball*toe, crown-8), (tip, 14, crown-22),
    ]
    # Local x points outwards on both feet. Lift the front lip of the sole.
    def pos(x, y, z):
        return ((102+x)*side*.001, ((47 if side < 0 else -46)+y)*.001, z*.001)

    def roll(y):
        return max(0, y-138)*(.11 if dress else .19)

    def upper(q, h, y, off=0):
        w, cap = _sample(stations, y)
        lo = sole+roll(y)-1
        return q*(w+off), y, lo+h*(cap-lo+off)

    def line(points, r, color, n=5):
        tube([pos(*xyz) for xyz in points], r*.001, color, n, True)

    def top(q, y, off=0):
        h, = _sample(ARC[:5], abs(q))
        return upper(q, h, y, off)

    def flank(y, z, off=0):
        w, cap = _sample(stations, y)
        h = (z-sole+1) / (cap-sole+1)
        q, = _sample([(v, u) for u, v in reversed(ARC)], h)
        return w*q+off, y, z

    def band(y, width, color, lift=2, bend=0, extent=4):
        # Arched leather or fabric spanning the tongue, closed at the edges.
        rows = []
        for q, h in SECTION[5-extent:6+extent]:
            center = y+bend*abs(q)
            rows.append([pos(*upper(q, h, center+d, l)) for d, l in
                         [(-width/2, -1), (-width/2, lift), (width/2, lift), (width/2, -1)]])
        shell(rows, color)

    def laces(n, start, pitch, color, radius=3):
        for i in range(n):
            y = start+pitch*i
            line([top(q, y+(1 if i%2 else -1)*q*5, 2.7)
                  for q in (-.8, -.44, 0, .44, .8)], radius, color)

    def welt(z0, z1, d0, d1, color):
        rows = []
        for z, d in [(z0, d0), (z1, d1)]:
            rows.append([pos(s*(w+d), y+(d if y>130 else -d if y<0 else 0), z+roll(y))
                         for s, stations_ in [(1, stations), (-1, stations[::-1])]
                         for y, w, _ in stations_])
        shell(rows, color)

    def side_stripe(points, color, lift=3):
        # Each station specifies the lower and upper edges of a leather panel.
        rows = [[pos(*flank(y, z, d)) for z, d in [(a, -2), (a, lift), (b, lift), (b, -2)]]
                for y, a, b in points]
        shell(rows, color)

    def star(x, y, r, n=5, inner=.45):
        return [(x+u*(inner if i%2 else 1), y+v*(inner if i%2 else 1))
                for i, (u, v) in enumerate(_circle(r, 2*n, pi/2))]

    def badge(y, height=None):
        # A little tangent plane for die-cut shapes, filigree and cut stones.
        # Its depth axis is the visible normal, either up or outwards.
        if height is None:
            z = top(0, y)[2]
            slope = (top(0, y+15)[2]-top(0, y-15)[2])/30

            def xyz(u, v, d):
                return pos(u, y-v, z-v*slope+d)
        else:
            x = flank(y, height)[0]

            def xyz(u, v, d):
                return pos(x-.28*v+d, y+u, height+v)

        def plate(shape, color, rise=3, depth=-4, taper=1):
            cx = sum(u for u, _ in shape)/len(shape)
            cy = sum(v for _, v in shape)/len(shape)
            shell([[xyz(cx+(u-cx)*s, cy+(v-cy)*s, d) for u, v in shape]
                   for s, d in [(1, depth), (taper, rise)]], color)

        def stone(r, count=4, d=5):
            # Separate bezel, pavilion and table so the jewel reads even
            # when the outline shader is disabled. Add a cut glint at the table.
            plate(_circle(r+4, count, pi/2), metal, d+1, -6)
            plate(_circle(r, count, pi/2), gem, d+8, d, .56)
            plate([(-.58*r, 0), (0, .58*r), (-.15*r, .02*r)], WHITE, d+8.5, d+6)

        return plate, stone

    # A split block heel on formal shoes. Trainers use a full outsole.
    if dress:
        loft([(h*.001, *pos(0, -51, 0)[:2], w*.001, d*.001)
              for h, w, d in [(1, heel-4, 45), (14, heel+1, 49)]], INK, 12, .64, False)
        loft([(h*.001, *pos(0, 121, 0)[:2], w*.001, d*.001)
              for h, w, d in [(1, ball-7, 53), (12, ball, 57)]], INK, 14, .78, False)
        welt(10, sole-5, 0, 3, base)
        welt(sole-5, sole, 4, 2, metal)
    else:
        welt(15 if theme=="cloud" else 1, sole-15, -1, 5, INK)
        welt(sole-15, sole-5, 5, 5, light)
        welt(sole-5, sole, 6, 2, accent)
    shell([[pos(*upper(q, h, y)) for q, h in SECTION] for y, _, _ in stations], base, True)

    if tall:
        # Oversized tongues sit in front of the cuff. A close-fitting normal
        # tongue would disappear inside the trouser skin during heel strike.
        loft([(z*.001, *pos(0, 0, 0)[:2], w*.001, d*.001)
              for z, w, d in [(87, 70, 88), (147, 77, 93), (157, 73, 89)]],
             base, 16, .73, True)
        loft([(z*.001, *pos(0, 0, 0)[:2], .078, .094) for z in (134, 149)],
             accent, 16, .73, False)

    if theme == "rush_hour":
        # A wingtip with a swept transit-wheel insignia on the quarter.
        band(140, 15, accent, 3, -33)
        laces(3, 76, 14, light)
        for j in range(3):
            h = 88-13*j
            side_stripe([(-76+11*j, h+11, h+14), (-31, h-2, h+10), (19, h-9, h+1)], metal)
        plate, stone = badge(22, 69)
        plate(_circle(26), accent, 4)
        stone(18, 8)

    elif theme == "carbon_copy":
        # Layered rhombi and a double row of punched brogue vents.
        band(149, 16, accent, 3, -20)
        for y in (138, 153):
            for q in (-.69, -.44, -.22, 0, .22, .44, .69):
                x, v, z = top(q, y-abs(q)*20, 3)
                line([(x, v, z-3), (x, v, z+2)], 2.7, INK, 6)
        laces(3, 70, 15, metal)
        plate, stone = badge(6, 68)
        for i, color in enumerate((accent, light, metal)):
            x = -24+i*23
            plate([(x-27, 0), (x, 24), (x+27, 0), (x, -24)], color, i*2+3)
        stone(17, 4, 8)

    elif theme == "nightcap":
        band(145,22,accent,2,-32)
        laces(3,75,16,metal)
        side_stripe([(-88,45,50),(-27,58,64),(0,47,52),(58,56,61),(105,42,48)],metal)
        plate,stone=badge(-3,76)
        plate([(-32,22),(32,22),(0,-12)],metal,5)
        plate([(-22,17),(22,17),(0,-7)],light,6)
        stone(10,6,9)

    elif theme == "aurora":
        band(141,21,light,3,-34)
        laces(4,75,14,accent,5)
        for i,color in enumerate([accent,metal,light]):
            h=48+11*i
            side_stripe([(-84,h,h+7),(-48,h+16,h+22),(11,h,h+10),(60,h+10,h+16),(92,h-3,h+5)],color)
        plate,stone=badge(1,75)
        plate(star(0,0,33,4),light,6)
        stone(14,7,9)

    elif theme == "the_regular":
        band(157, 39, light, 2)
        band(139, 6, metal, 3)
        laces(4, 74, 16, light, 4)
        side_stripe([(-85, 43, 74), (-37, 47, 68), (17, 56, 76), (89, 67, 72)], accent)
        plate, stone = badge(7, 72)
        heart = [(-33, 9), (-25, 22), (-12, 24), (0, 15), (12, 24), (25, 22),
                 (33, 9), (29, -5), (0, -33), (-29, -5)]
        plate(heart, light, 5)
        plate([(x*.83, z*.83) for x, z in heart], accent, 7, 4)
        stone(15, 4, 8)

    elif theme == "high_tide":
        band(88, 25, light, 5, -54)
        for y in (120, 141, 162):
            for q in (-.58, -.3, 0, .3, .58):
                x, v, z = top(q, y, 1)
                line([(x, v, z-5), (x, v, z+2)], 5.2, INK, 7)
        side_stripe([(-89, 48, 54), (-51, 47, 72), (-10, 56, 66), (34, 45, 60),
                     (72, 43, 62), (119, 62, 75), (151, 59, 61)], accent)
        plate, stone = badge(30, 71)
        plate(_circle(27), metal, 4)
        stone(18, 6)

    elif theme == "tasting_flight":
        band(84, 54, light, 2.5, -27)
        laces(3, 72, 14, base, 3)
        band(151, 6, metal, 2, -14)
        plate, stone = badge(4, 61)
        for a in (.34, 1.07, 1.79):
            feather = [(-7, 1), (-14, 20), (-8, 36), (0, 48), (10, 29), (9, 13), (4, 0)]
            plate([(x*cos(a)+z*sin(a), z*cos(a)-x*sin(a)) for x, z in feather],
                  metal if a!=1.07 else accent, 5)
        stone(16, 4)

    elif theme == "on_the_line":
        laces(3, 97, 15, light, 4)
        band(153, 17, accent, 3, -7)
        for i in range(6):
            for j in range(2):
                y, z = -65+i*21, 42+j*21
                side_stripe([(y, z, z+21), (y+21, z, z+21)], light if (i+j)%2 else INK, 4)
        plate, stone = badge(8, 102)
        plate([(0, 34), (23, 6), (27, -10), (16, -24), (-10, -28), (-26, -13),
               (-27, 4), (-17, -4), (-11, 24), (-3, 10)], accent, 19)
        stone(18, 4, 20)

    elif theme == "gilt_welcome":
        band(102, 23, accent, 3, -24)
        band(116, 6, metal, 4, -24)
        plate, stone = badge(116)
        plate(star(0, 0, 37, 10, .62), metal, 7)
        stone(19, 6, 8)
        plate, _ = badge(7, 64)
        plate([(-38, 6), (30, 6), (30, -14), (21, -14), (21, -4), (14, -4),
               (14, -13), (5, -13), (5, -4), (-38, -4)], metal, 4)
        plate([(x-31, z) for x, z in _circle(18)], metal, 5)
        plate([(x-31, z) for x, z in _circle(9)], base, 6)

    elif theme == "clover":
        side_stripe([(-83, 47, 85), (-36, 52, 86), (0, 54, 76), (74, 40, 58), (143, 51, 53)], accent)
        laces(3, 73, 14, light, 4)
        plate, stone = badge(125)
        for j in range(4):
            a = j*pi/2
            leaf = [(0, 0), (-16, 24), (-14, 34), (-6, 39), (0, 33), (6, 39), (14, 34), (16, 24)]
            plate([(x*cos(a)+y*sin(a), y*cos(a)-x*sin(a)) for x, y in leaf], metal, 6)
            plate([(.84*(x*cos(a)+y*sin(a)), .84*(y*cos(a)-x*sin(a))) for x, y in leaf], accent, 8)
        stone(16, 6, 9)

    elif theme == "founder":
        band(159, 37, metal, 3, -16)
        for y in (77, 104):
            band(y, 20, accent, 4, -17)
            line([top(q, y-abs(q)*17, 6) for q in (.12, .45, .68)], 3.7, metal)
        plate, stone = badge(9, 64)
        plate([(-20, -29), (-33, 34), (33, 34), (20, -29), (0, -38)], metal, 4)
        plate([(-12, -21), (-12, 26), (20, 26), (20, 17), (-2, 17), (-2, 9),
               (14, 9), (14, 0), (-2, 0), (-2, -21)], INK, 6)
        _, stone = badge(118)
        stone(21, 4, 6)

    elif theme == "orbit":
        side_stripe([(-87, 44, 91), (-30, 49, 96), (15, 54, 86), (106, 46, 49)], accent)
        band(128, 18, metal, 2, -37)
        laces(3, 72, 15, light, 3)
        plate, stone = badge(-10, 76)
        plate(_circle(34, 14), base, 5)
        stone(25, 8, 7)
        # Ellipse dives into the upper at the back and clears the gemstone.
        line([(80+14*sin(a), -10+62*cos(a), 74+24*cos(a)+16*sin(a))
              for a in [i*pi/11 for i in range(23)]], 5, light, 6)
        plate, _ = badge(109, 66)
        plate(star(0, 0, 18, 4), metal, 4)

    elif theme == "turbine":
        for k in range(3):
            band(82+k*23, 15, light if k==1 else accent, 3, -40)
        plate, stone = badge(-31, 70)
        plate(_circle(43, 16), INK, 5)
        for j in range(8):
            a = j*pi/4
            plate([(x*cos(a)+y*sin(a), y*cos(a)-x*sin(a))
                   for x, y in [(-6, 13), (-19, 32), (-7, 39), (7, 16)]], metal if j%2 else light, 10, 3)
        stone(18, 8, 10)

    elif theme == "penny":
        band(99, 29, accent, 4, -16)
        line([top(q, y, 3) for q, y in [(-.79, 101), (-.76, 146), (-.64, 162), (0, 174),
              (.64, 162), (.76, 146), (.79, 101)]], 3.5, light)
        plate, stone = badge(101)
        plate(_circle(26, 14), metal, 8)
        stone(17, 8, 9)
        plate, _ = badge(-30, 63)
        plate(_circle(29, 14), metal, 5)
        plate(_circle(23, 14), accent, 7)
        plate(star(0, 0, 19), metal, 9)

    elif theme == "streak":
        laces(3, 96, 17, light, 4)
        # Two curved fins run behind the high collar like tails of fire.
        for i in range(2):
            d = 39*i
            plate, _ = badge(8, 94)
            plate([(-95+d, 4), (-133+d, 62), (-85+d, 47), (-101+d, 81),
                   (-53+d, 49), (-13+d, -9), (-25+d, -23), (-71+d, -22)],
                  accent if i==0 else metal, 23+i*6, 10+i*6)
        plate, stone = badge(40, 76)
        plate([(108, -22), (25, -24), (-22, -15), (-35, 31), (25, 4),
               (48, 15), (74, -9)], accent, 16)
        stone(21, 4, 17)

    elif theme == "cloud":
        for j in range(5):
            y = -68+j*56
            w = _sample(stations, y)[0]
            loft([((z+roll(y))*.001, *pos(0, y, 0)[:2], (w+4)*s*.001, .036*s)
                  for z, s in [(1, .78), (9, 1), (21, 1.04), (31, .82)]],
                 light if j%2==0 else WHITE, 10, .77, True)
        laces(4, 74, 15, metal, 4)
        plate, stone = badge(-3, 70)
        for i in range(3):
            d = 20*i
            plate([(-107+d, 72-17*i), (-76+d, 17-15*i), (-46+d, -5-12*i),
                   (16, -10), (-4, 31-i*12)], light if i%2 else WHITE, 5+i*4, -2)
        stone(22, 6, 15)

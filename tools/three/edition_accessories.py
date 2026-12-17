"""Fitted Epic accessories. The exporter owns transforms, weights and objects.

All dimensions here are in millimetres. The decorated face looks along +Y.
The same die stamps a clip finial and an emblem at different sizes.
"""
from math import cos, pi, sin

from studies import loft, mesh, shell, tube

INK = "ed_ink"
WHITE = "ed_white"


def face(points, y, thickness, colour, bevel=0):
    """Cast an XZ outline with its front at y and optional cut shoulders."""
    cx = sum(x for x, _ in points) / len(points)
    cz = sum(z for _, z in points) / len(points)
    levels = [(y-thickness, 1)]
    if bevel:
        levels.append((y-min(.45*thickness, 1.5), 1))
    levels.append((y, 1-bevel))
    shell([[((cx+(x-cx)*scale)/1000, h/1000, (cz+(z-cz)*scale)/1000)
            for x, z in points] for h, scale in levels], colour)


def rectangle(x, z, w, h, cut=0):
    l, r, b, t = x-w/2, x+w/2, z-h/2, z+h/2
    if not cut:
        return [(l, b), (r, b), (r, t), (l, t)]
    return [(l+cut,b), (r-cut,b), (r,b+cut), (r,t-cut),
            (r-cut,t), (l+cut,t), (l,t-cut), (l,b+cut)]


def circle(x, z, rx, rz, count=16):
    return [(x+rx*cos(2*pi*i/count), z+rz*sin(2*pi*i/count)) for i in range(count)]


def rod(points, radius, colour, sides=6):
    tube([(x/1000, y/1000, z/1000) for x, y, z in points],
         radius/1000, colour, sides, False)


def gem(x, y, z, w, h, depth, metal, violet):
    """A beveled collet around a faceted kite with a ceramic catchlight."""
    face([(x,z+h*1.19), (x+w*1.22,z), (x,z-h*1.19), (x-w*1.22,z)],
         y, depth*1.5, metal)
    girdle = [(x,z+h), (x+w,z), (x,z-h), (x-w,z)]
    shell([[((x+(u-x)*s)/1000, (y+d*depth)/1000, (z+(v-z)*s)/1000)
            for u,v in girdle] for s,d in [(1,-.1), (1,.15), (.53,.87)]], violet)
    mesh([((x+u*w)/1000, (y+d*depth)/1000, (z+v*h)/1000)
          for u,v,d in [(-.39,.04,.92), (-.02,.40,.92), (-.12,.04,.92),
                        (-.17,.15,.86)]],
         [(0,1,2), (0,3,1), (1,3,2), (2,3,0)], WHITE)


def crest(theme, p, x, y, z, scale):
    """Forty mm half-width artwork, with relief kept legible even on a pen."""
    base, accent, light, metal, violet = p
    step = .48 + .26*scale

    def stamp(points, level, colour):
        face([(x+u*scale, z+v*scale) for u,v in points], y+level*step, step*(level+.15), colour)

    def jewel(u, v, w, h):
        gem(x+u*scale, y+4.35*step, z+v*scale, w*scale, h*scale, 2.4*step, metal, violet)

    if theme == "rush_hour":
        # The stepped wings sit behind the train wheel.
        for side in (-1, 1):
            for i in range(3):
                a, b = 38-5*i, 19-10*i
                stamp([(side*12,b-3), (side*a,b), (side*(a-5),b-8), (side*12,b-10)],
                      1, light if i == 1 else metal)
        stamp(circle(0,0,21,21), 2, metal)
        stamp(circle(0,0,17,17), 3, base)
        for side in (-1, 1):
            stamp([(2*side,0), (14*side,7), (17*side,0), (14*side,-7)], 4, accent)
        jewel(0,0,9,15)
    elif theme == "carbon_copy":
        for i, colour in enumerate([metal, accent, base]):
            dx, dz = -8+8*i, -6+6*i
            stamp([(dx,dz+28), (dx+28,dz), (dx,dz-28), (dx-28,dz)], i+1, colour)
        stamp([(8,31), (30,6), (23,6), (8,21), (-8,6), (-15,6)], 4, light)
        jewel(8,3,10,13)
    elif theme == "nightcap":
        stamp([(-38,24),(38,24),(3,-11),(3,-24),(21,-29),(21,-32),(-21,-32),(-21,-29),(-3,-24),(-3,-11)],1,metal)
        stamp([(-30,21),(30,21),(0,-8)],2,light)
        stamp([(-23,14),(23,14),(0,-7)],3,accent)
        stamp([(24,36),(27,36),(8,9),(6,11)],4,metal)
        jewel(15,20,8,9)
    elif theme == "the_regular":
        heart = [(0,16), (9,25), (23,25), (33,19), (37,7), (33,-4),
                 (0,-34), (-33,-4), (-37,7), (-33,19), (-23,25), (-9,25)]
        for i, colour in enumerate([metal, light, accent]):
            stamp([(u*(1-.13*i), v*(1-.13*i)) for u,v in heart], i+1, colour)
        stamp([(-21,8),(-16,15),(-9,13),(-17,10),(-21,1)], 4, WHITE)
        jewel(0,-3,9,13)
    elif theme == "high_tide":
        # Japanese woodcut-like crest with a foam lip and separate spray.
        stamp([(-37,-8),(-23,-24),(-2,-30),(22,-23),(37,-10),(21,-13),
               (8,-7),(7,4),(16,10),(28,7),(34,0),(32,13),(18,25),
               (3,28),(-11,22),(-21,10),(-27,-6)], 1, accent)
        stamp([(-22,9),(-11,23),(3,30),(20,26),(32,16),(36,1),(28,7),
               (24,3),(18,8),(9,4),(14,14),(6,20),(-6,19)], 2, light)
        stamp([(-35,-9),(-18,-13),(-3,-20),(16,-20),(-3,-25),(-20,-21)], 2, WHITE)
        stamp(circle(-27,23,5,5,7), 1, light)
        stamp(circle(33,-20,3,3,6), 1, light)
        jewel(-6,-1,9,14)
    elif theme == "tasting_flight":
        for side in (-1,1):
            stamp([(0,-21),(side*5,0),(side*23,18),(side*36,22),
                   (side*34,6),(side*21,-1),(side*30,-1),(side*20,-12)], 1, metal)
            stamp([(side*9,-10),(side*28,15),(side*20,-3)], 2, light)
        stamp([(0,-25),(12,5),(10,24),(0,37),(-10,24),(-12,5)], 3, light)
        stamp([(-1,31),(-5,7),(0,0),(5,7)], 4, accent)
        jewel(0,-15,10,14)
    elif theme == "on_the_line":
        stamp([(-4,36),(15,21),(20,5),(28,14),(32,-6),(23,-25),(6,-34),
               (-15,-31),(-30,-15),(-29,11),(-17,3),(-16,19),(-3,23)], 1, accent)
        stamp([(-18,-20),(-20,-4),(-11,-10),(2,21),(9,-3),(18,1),(19,-16),
               (8,-28),(-8,-27)], 2, light)
        jewel(0,-13,8,11)
    else:
        # A pierced sun key with a stepped bit.
        for i in range(7):
            a = i*pi/6
            stamp([(r*cos(a+d), 10+r*sin(a+d))
                   for d,r in [(-.18,18),(0,33 if i%2 == 0 else 29),(.18,18)]], 1, light)
        stamp([(-5,1),(5,1),(5,-17),(18,-17),(18,-34),(10,-34),(10,-27),
               (5,-27),(5,-37),(-5,-37)], 1, metal)
        stamp(circle(0,10,20,20,12), 2, metal)
        stamp(circle(0,10,16,16,12), 3, base)
        jewel(0,10,10,12)


def pen(theme, p):
    base, accent, light, metal, violet = p

    def turn(colour, *zr, n=10):
        loft([(z/1000,0,0,r/1000,r/1000) for z,r in zr], colour, n, 1, False)

    def band(z, r, width, colour):
        turn(colour, (z-width/2,r), (z+width/2,r))

    if theme in ("carbon_copy","gilt_welcome"):
        # Flattened fountain nib with a slit and a vent.
        face([(-2,-76),(2,-76),(7,-60),(5,-50),(-5,-50),(-7,-60)],3,6,metal,.08)
        face(rectangle(0,-69,1.4,16),3.5,1,INK)
        face(circle(0,-61,2,2,8),3.6,1,INK)
        turn(base, (-54,7),(-48,8),(-34,7),(-28,10),(18,10),(25,11),(58,11),(67,7))
        band(-31,10,4,metal)
        band(14,11,5,metal)
        if theme=="carbon_copy":
            turn(accent, (20,11),(56,11),(68,6),n=6)
            face([(-5,49),(5,49),(5,11),(0,3),(-5,11)],13,5,metal)
            face([(0,31),(3,19),(0,11),(-3,19)],14,2,base)
        else:
            for i in range(6):
                a=i*pi/3
                rod([(10*cos(a),10*sin(a),z) for z in (19,58)],1.35,metal)
            face(rectangle(0,31,8,59,3),14,5,metal,.08)
            face(rectangle(0,17,4,23,1),15,2,accent)
    elif theme == "rush_hour":
        turn(metal, (-77,1),(-58,8),(-52,8),(8,10),(17,10),(22,11),(65,11),(70,6))
        band(-45,9,6,base)
        band(34,11.2,34,base)
        band(10,10.5,9,accent)
        band(73,7,9,accent)
        face(rectangle(0,30,9,49,2),13,4,metal)
        for i in range(3):
            face(rectangle(0,13+6*i,6,2),14,2,base)
    elif theme == "the_regular":
        turn(metal, (-77,1),(-60,7),(-55,8))
        turn(base, (-57,7),(-38,9),(4,9),(12,11),(21,11),(46,9),(58,8))
        turn(accent, (-32,9.5),(-26,10),(0,9.5))
        for z in (-29,-24,-7,-2):
            band(z,10.3,1.5,light)
        band(15,12,6,metal)
        face(rectangle(0,30,6,49,2),13,5,light)
        # An engraved coffee cup on the ferrule.
        face([(-5,27),(5,27),(3,20),(-3,20)],14,3,metal)
        face(rectangle(0,18,12,1.7),14,2,metal)
    elif theme == "high_tide":
        turn(accent, (-77,1),(-66,4),(-57,9),(-30,10),(13,10),(26,12),(57,12),(67,7))
        turn(base, (-56,10),(-34,11),(-29,10))
        for z in (-50,-44,-38):
            band(z,11,2,light)
        band(17,12,6,metal)
        # Faceted sea-glass panels around the gel reservoir.
        for i in range(5):
            a = 2*pi*i/5
            rod([(11.6*cos(a),11.6*sin(a),z) for z in (22,55)],1.4,light)
        face([(0,57),(4,36),(3,24),(-1,13),(-6,10),(-3,31),(-6,48)],14,4,base)
    elif theme == "tasting_flight":
        turn(metal,(-78,1),(-68,2),(-62,4),(-48,8))
        turn(base,(-49,8),(-18,10),(0,8),(29,8),(51,10),(61,7))
        for z in (-46,-41,-36):
            band(z,9.5,2,metal)
        band(24,10,8,accent)
        face([(0,57),(7,39),(6,23),(3,12),(0,3),(-4,23),(-5,39)],12,5,metal)
        face([(0,41),(3,32),(0,10),(-2,19)],13,3,light)
    else:
        turn(metal,(-76,1),(-58,8))
        turn(base,(-59,9),(-52,11),(29,11),(32,12),(60,12),(63,7),n=8)
        band(65,8,10,accent)
        for z in (-51,-44,1,7):
            band(z,11.5,3,accent)
        face(rectangle(0,30,12,47,2),14,5,light)
        for i in range(6):
            face(rectangle(3 if i%2 else -3,10+6*i,6,6),15,2,base)

    # Broad metal finials are intentionally legible above the breast pocket.
    if theme=="the_regular":
        outline = [(0,70),(6,76),(14,76),(19,71),(19,61),(0,42),
                   (-19,61),(-19,71),(-14,76),(-6,76)]
    elif theme=="rush_hour":
        outline = [(-23,72),(23,72),(17,54),(0,44),(-17,54)]
    elif theme=="carbon_copy":
        outline = [(0,79),(19,59),(0,39),(-19,59)]
    elif theme=="tasting_flight":
        outline = [(0,79),(13,73),(20,65),(17,51),(0,38),(-17,51),(-20,65),(-13,73)]
    elif theme=="high_tide":
        outline = circle(0,58,19,18,14)
    else:
        outline = rectangle(0,58,35,38,9 if theme=="gilt_welcome" else 5)
    face(outline,12.5,17,metal,.08)
    face([(x*.88,58+(z-58)*.88) for x,z in outline],13.5,2,base)
    crest(theme,p,0,13.5,59,.44 if theme=="the_regular" else .42)


def charm(theme, p):
    base, accent, light, metal, violet = p
    # Closed top loop overlaps the cast case rather than floating above it.
    rod([(11*cos(i*pi/6),0,40+12*sin(i*pi/6)) for i in range(13)],3.5,metal)
    face(rectangle(0,33,24,11,3),9,18,base,.08)
    x,z,s = 0,-7,.89
    if theme=="rush_hour":
        face(circle(0,z,43,43,16),8,21,base,.09)
        face(circle(0,z,40,40,16),10,4,metal,.04)
        face(circle(0,z,35,35,16),11,3,accent)
        face(circle(0,z,30,30,16),12,2,base)
        for i in range(4):
            for side in (-1,1):
                a = .92+i*.43
                face(circle(33*cos(a),z+side*33*sin(a),1.7,1.7,6),12,2,light)
        rod([(-44,1,-17),(-44,1,3)],4,metal)
    elif theme=="carbon_copy":
        face(rectangle(0,z,86,88,18),9,21,metal,.06)
        face(rectangle(0,z,76,78,15),10,3,base)
        wax = [(34*(1+.10*cos(7*a))*cos(a),z+34*(1+.10*cos(7*a))*sin(a))
               for a in (i*pi/14 for i in range(28))]
        face(wax,11,3,accent,.055)
        face(circle(0,z,27,27),12,2,base)
        s=.71
    elif theme=="nightcap":
        for radius,depth,tint in [(46,8,metal),(42,9,base),(39,10,accent),(34,11,base)]:
            face(circle(0,z,radius,radius,12),depth,depth+9,tint)
        s=.85
    elif theme=="the_regular":
        heart = [(0,23),(10,34),(28,34),(43,21),(45,3),
                 (38,-13),(0,-53),(-38,-13),(-45,3),(-43,21),(-28,34),(-10,34)]
        face(heart,8,21,base,.045)
        face([(u*.88,v*.88) for u,v in heart],9,3,accent)
        face(circle(0,z,26,26),11,6,metal,.08)
        face(circle(0,z,22,22),12,3,base)
        s=.61
    elif theme=="high_tide":
        shell_edge=[(r*cos(a),z+r*sin(a)) for i in range(28)
                    for a in [i*pi/14] for r in [40+3*cos(7*a)]]
        face(shell_edge,8,20,base,.08)
        face(circle(0,z,37,37),9,3,accent)
        face(circle(0,z,32,32),10,2,base)
        # A shell spiral picks up the curl of the enamel wave.
        rod([((33-1.2*i)*cos(i*.31),11,z+(33-1.2*i)*sin(i*.31))
             for i in range(20)],2.4,light)
        face(circle(0,z,21,21),12,3,base)
        s=.58
    elif theme=="tasting_flight":
        for side in (-1,1):
            face([(side*u,v) for u,v in [(1,-4),(29,16),(36,48),(10,48),(0,19)]],
                 4,11,accent,.07)
            face([(side*u,v) for u,v in [(14,12),(19,14),(27,46),(22,46)]],5,3,light)
        z = -14
        face(circle(0,z,40,40,12),8,20,metal,.09)
        face(circle(0,z,34,34,12),10,4,base)
        face(circle(0,z,31,31,12),11,3,accent)
        face(circle(0,z,28,28,12),12,3,base)
        s=.74
    elif theme=="on_the_line":
        face(rectangle(0,z,79,91,6),8,20,metal,.06)
        for i in range(5):
            face(rectangle(-26+i*13,34,10,13,4),11,12,accent)
        face(rectangle(0,-11,73,76,4),10,4,base)
        face(rectangle(0,-40,70,16),11,3,light)
        for i in range(7):
            face(rectangle(-30+i*10,-44+8*(i%2),10,8),12,2,INK)
        face(rectangle(0,-3,68,54,4),12,4,base)
        z,s = -4,.75
    else:
        face(rectangle(0,z,69,94,16),8,20,metal,.07)
        face(rectangle(0,z,61,85,14),9,4,base)
        face(rectangle(0,z,53,77,13),10,4,accent)
        face(rectangle(0,z,48,72,12),12,4,base)
        for a,b in [(-32,-12),(-5,15)]:
            rod([(-34,0,a),(-34,0,b)],5,metal)
        face(rectangle(33,z,13,22,4),11,21,metal,.08)
        s=.79
    crest(theme,p,x,12,z,s)


def accessory(theme, slot, p):
    """Emit a single item into the caller's current studies mesh."""
    if theme not in ("rush_hour","carbon_copy","the_regular","nightcap","high_tide",
                     "tasting_flight","on_the_line","gilt_welcome"):
        raise ValueError("Unknown edition theme "+theme)
    {"pen":pen, "charm":charm}[slot](theme, p)

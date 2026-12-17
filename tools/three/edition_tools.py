"""Restaurant-owned Epic tools. Dimensions in mm, decorated face along +Y."""

from edition_accessories import INK, WHITE, circle, crest, face, rectangle, rod
from studies import loft


def plate(x, z, w, h, front, depth, color, corner=0, bevel=0):
    face(rectangle(x, z, w, h, corner), front, depth, color, bevel)


def knob(x, sections, color):
    loft([(z/1000, x/1000, 0, r/1000, r/1000) for z, r in sections],
         color, 12, 1, False)


def radio(theme, p):
    base, accent, light, metal, violet = p
    plate(0,-29,92,148,18,38,base,13,.05)
    plate(0,-92,92,22,19,40,INK,8,.06)
    plate(0,-86,90,6,20,42,accent)
    # Antenna, stepped volume dial, and raised push-to-talk switch.
    knob(-27, [(41,12),(53,12),(61,8)], metal)
    knob(-27, [(57,8),(97,6),(104,4)], INK)
    knob(-27, [(86,7),(91,7)], accent)
    knob(23, [(41,15),(55,15),(59,11)], accent)
    knob(23, [(58,12),(65,12)], metal)
    plate(23,62,4,7,13,4,INK)
    plate(-46,2,10,43,12,25,accent,3,.08)
    plate(0,18,78,33,21,6,metal,5,.04)
    plate(0,18,69,24,22,3,INK,3)
    for i in range(4):
        h=5+3*i
        plate(i*7-26,11+h/2,4,h,23,2,light)
    plate(21,18,13,12,23,2,accent,3)
    for i in range(5):
        plate(0,-9-i*8,68-i*4,5,20,4,INK,2)
    crest(theme,p,0,18,-64,.85)


def calculator(theme, p):
    base, accent, light, metal, violet = p
    plate(0,0,116,200,11,25,metal,12,.045)
    plate(0,0,110,192,14,6,base,9)
    plate(0,57,98,40,17,5,INK,5)
    # Segmented LCD and the staggered, double-height tally key.
    segments=[(0,11,11,3),(6,6,3,9),(6,-6,3,9),(0,-11,11,3),
              (-6,-6,3,9),(-6,6,3,9),(0,0,11,3)]
    for i,lit in enumerate(["1256","012345","012345","012345"]):
        for code in lit:
            x,z,w,h=segments[int(code)]
            plate(x+19*i-24,z+57,w,h,18,2,accent)
    for i in range(4):
        for j in range(5):
            if i==3 and j==4:
                continue
            tall=i==3 and j==3
            x,z=i*25-37.5,20-24*j-(12 if tall else 0)
            c=violet if tall else accent if i==3 or j==0 else light
            plate(x,z,21,44 if tall else 20,20,8,c,4,.14)
            if tall:
                for dz in (-4,4):
                    plate(x,z+dz,11,3,21,2,WHITE)
            elif i==3 or j==0:
                plate(x,z,11,3,21,2,base)
                if j==1:
                    plate(x,z,3,11,21.1,2,base)
    crest(theme,p,0,14,86,.31)


def drinks(theme, p):
    base, accent, light, metal, violet = p
    plate(0,0,120,199,5,18,base,9,.045)
    plate(0,-5,103,173,11,9,light,3)
    plate(0,-4,102,168,13,3,WHITE,3)
    plate(0,86,73,26,16,18,metal,7,.07)
    plate(0,88,60,9,19,6,base,3)
    crest(theme,p,0,19,87,.52)
    # Cocktail sketch with a cherry, a straw, and a handwritten tab.
    face([(-34,58),(34,58),(0,23)],15,3,base)
    face([(-26,55),(26,55),(0,29)],16,2,accent)
    plate(0,16,5,18,15,3,base)
    plate(0,7,32,4,15,3,base,1)
    rod([(-26,17,67),(-18,17,65),(-10,17,47)],1.8,metal)
    face(circle(23,57,9,9,10),18,5,base)
    for i in range(4):
        z=-12-19*i
        plate(-37,z,10,10,15,3,accent,2)
        plate(-6,z,38-i*5,4,15,3,base)
        plate(32,z,15,4,15,3,metal)
        if i<2:
            rod([(-43,16,z),(-38,16,z-5),(-30,16,z+6)],2,base)


def sprayer(theme, p):
    base, accent, light, metal, violet = p
    # Quick coupling, rubber grip, long squeeze lever and flared shower rose.
    knob(0,[(-104,11),(-76,14),(-68,18)],metal)
    knob(0,[(-93,15),(-86,15)],INK)
    knob(0,[(-76,18),(-68,23),(-49,20),(12,20),(25,25),(61,24)],base)
    for z in range(-58,3,13):
        knob(0,[(z,21),(z+5,21)],accent)
    knob(0,[(19,25),(26,25)],metal)
    knob(0,[(56,24),(72,23),(84,13)],metal)
    knob(0,[(82,13),(91,13),(97,8)],accent)
    face([(11,41),(32,35),(51,-28),(43,-58),(34,-56),(37,-28),(20,9),(10,13)],9,18,metal)
    face([(28,21),(40,-25),(43,-19),(35,18)],10,3,light)
    rod([(0,0,60),(-33,0,65),(-44,0,57)],18,metal,12)
    knob(-43,[(22,24),(38,25),(50,17),(63,16)],base)
    knob(-43,[(22,25),(30,25)],accent)
    knob(-43,[(18,22),(22,22)],metal)
    for x in (-57,-45,-33):
        rod([(x,6,19),(x,6,13)],3,INK)
    face(circle(0,43,23,23),26,9,metal,.06)
    face(circle(0,43,20,20),27,3,base)
    crest(theme,p,0,27,43,.5)


def tweezers(theme, p):
    base, accent, light, metal, violet = p
    # Offset tips and knurled grips. Preserve the open space between the arms.
    for side in (-1,1):
        def jaw(outline,y,d,c):
            face([(side*x,z) for x,z in outline],y,d,c)
        jaw([(0,99),(17,90),(35,-21),(33,-48),(15,-75),(7,-103),
             (3,-103),(7,-71),(22,-42),(18,-19),(1,71)],7,15,metal)
        jaw([(24,-40),(31,-44),(13,-74),(6,-97),(9,-72)],8,3,light)
        jaw([(8,58),(26,52),(37,-17),(33,-32),(20,-27)],11,23,base)
        jaw([(11,48),(17,48),(27,-16),(23,-23)],12,3,accent)
        for i in range(6):
            x=13+1.55*i
            z=38-10*i
            jaw([(x,z),(x+15,z-4),(x+15,z-7),(x,z-3)],13,3,metal)
    face(circle(0,79,24,24),13,28,metal,.07)
    face(circle(0,79,21,21),14,4,base)
    crest(theme,p,0,14,79,.53)


def turner(theme, p):
    base, accent, light, metal, violet = p
    # Thin bent blade with five real through-slots between the ribs.
    face([(-49,-88),(49,-88),(47,-105),(-47,-105)],13,7,metal)
    plate(0,-102,94,5,14,4,light)
    for i in range(6):
        x=i*17.6-44
        face([(x-5,-90),(x+5,-90),(.69*x+5,-27),(.69*x-5,-27)],13,7,metal)
    face([(-36,-29),(36,-29),(11,-6),(-11,-6)],13,7,metal)
    rod([(0,10,-17),(0,0,0),(0,0,29)],9,metal,8)
    plate(0,57,38,96,12,25,base,10,.11)
    plate(0,14,35,12,13,27,accent,4)
    for i in range(3):
        plate(0,29+i*8,32,4,14,4,accent,1)
    face(circle(0,76,24,24),14,27,metal,.1)
    face(circle(0,76,20,20),15,3,base)
    crest(theme,p,0,15,76,.52)


def tablet(theme, p):
    base, accent, light, metal, violet = p
    plate(0,0,130,198,10,23,metal,13,.03)
    plate(0,0,121,190,12,6,base,11)
    plate(0,5,107,155,14,4,INK,5)
    plate(0,63,101,31,15,2,accent,3)
    plate(-18,63,50,5,16,2,light)
    for i in range(3):
        plate(22+9*i,63,5,6+i*5,16,2,base)
    # Plan view of open and occupied tables, with a central aisle.
    for index in range(6):
        x,z=28 if index%2 else -28,27-37*(index//2)
        c=metal if index in (1,4) else accent
        if index in (0,2):
            plate(x,z,32,18,16,3,c,3)
        else:
            face(circle(x,z,12,11,10),16,3,c)
        for side in (-1,1):
            plate(x,z+side*14,13,4,16,3,light,1)
    crest(theme,p,0,12,-82,.44)


def corkscrew(theme,p):
    from math import cos,sin,pi
    base,accent,light,metal,violet=p
    plate(0,32,106,47,15,31,metal,10,.05)
    plate(0,32,98,39,16,32,base,8)
    for side in (-1,1):
        for x in (30,40):
            plate(side*x,32,4,33,17,3,accent)
    crest(theme,p,0,16,32,.50)
    knob(0, [(-15,10),(10,10),(14,13)],metal)
    rod([(11*cos(i*pi/6),11*sin(i*pi/6),-13-i*1.58) for i in range(49)],4,metal)
    rod([(11,0,-89),(6,3,-100)],2,light)


def tool(theme,p):
    # A spring clip sits on the rear of the casing at the waistline.
    plate(0,55,32,13,-2,30,p[3],3,.08)
    plate(0,36,30,49,-25,7,p[0],5,.08)
    plate(0,16,28,9,-20,10,p[3],3)
    {"rush_hour":radio, "carbon_copy":calculator, "the_regular":drinks,
     "high_tide":sprayer, "tasting_flight":tweezers, "on_the_line":turner,
     "gilt_welcome":tablet, "nightcap":corkscrew}[theme](theme,p)

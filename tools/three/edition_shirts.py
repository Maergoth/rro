"""Seven cut-and-sewn set tops. One replacement torso and two cuffed sleeves.

The wardrobe supplies the same waist, neck and sleeve rings as the stock
tops. All coordinates below are metres, with positive Y towards the wearer’s
front. The numbered panels wrap clockwise around the 64-column shirt block.
"""
from math import ceil, cos, pi, sin

from mathutils import Matrix, Vector as V

import studies as g
from edition_accessories import crest


def shirt(theme, p, part, block, key=None):
    chest, upper, sleeve_strip = block
    key = key or "ed_shirt_"+theme
    base, accent, light, metal, jewel = p
    ink = "ed_ink"
    levels = [row[0] for row in chest]

    def pt(i,z,depth=0):
        _,_,y,w,d = g.interp(chest,z)
        angle = i*pi/32
        return V(((w+depth)*g.sp(sin(angle),.865),
                  y+(d+depth)*g.sp(cos(angle),.865),z))

    def field(rows,colour,depth=.0025,columns=8):
        # A diagonal cut across several radial columns needs intermediate
        # rows too, or the straight edge sinks through the curved shoulder.
        grid = []
        for (a,l,r),(b,u,v) in zip(rows,rows[1:]):
            assert b > a
            breaks = [a]+[k for k in levels if a<k<b]+[b]
            for low,high in zip(breaks,breaks[1:]):
                span = max(abs(l-u),abs(r-v))*(high-low)/(b-a)
                steps = max(1,ceil(span/.75))
                for j in range(steps):
                    z = low+(high-low)*j/steps
                    t = (z-a)/(b-a)
                    grid.append((z,l+(u-l)*t,r+(v-r)*t))
        grid.append(rows[-1])
        vertices = [pt(l+(r-l)*j/columns,z,depth)
                    for z,l,r in grid for j in range(columns+1)]
        faces = []
        for row in range(len(grid)-1):
            for i in range(columns):
                k = row*(columns+1)+i
                faces.append((k,k+1,k+columns+2,k+columns+1))
        g.mesh(vertices,faces,colour,True)

    def welt(path,colour=metal,r=.002,depth=.004):
        pts = []
        for (i,z),(j,h) in zip(path,path[1:]):
            steps = max(1,round(abs(h-z)/.016),round(abs(i-j)/.7))
            pts.extend(pt(i+(j-i)*t/steps,z+(h-z)*t/steps,depth) for t in range(steps))
        g.tube(pts+[pt(*path[-1],depth)],r,colour,6)

    def stud(i,z,colour=metal,r=.006,depth=.005):
        pos = pt(i,z,depth)
        g.orb(*pos,r,r*.75,r,colour,8,False)

    def high_collar(face,edge):
        # A rolled edge at the neck, kept inside the stock neckline.
        field([(1.432,-32,32),(1.449,-32,32),(1.464,-32,32)],face,.004,64)
        welt([(i,1.458) for i in range(0,65,4)],edge,.003,.006)

    def flap(s,colour,edge):
        field([(1.362,s*3.55,s*3.9),(1.409,s*.78,s*5.6),
               (1.435,s*.66,s*6),(1.457,s*1.9,s*7)],colour,.006)
        welt([(s*.78,1.409),(s*3.55,1.362),(s*5.6,1.409),(s*6,1.435)],edge,.0017,.008)

    def pocket():
        # Same angle and centre as the removable clip pen. Side gussets
        # reach from the face of the pocket into the sloping shirt front.
        turn = Matrix.Rotation(-.33,3,'Z') @ Matrix.Rotation(.14,3,'Y')
        center = V((.069,.134,1.263))
        old = g.transform
        g.transform = lambda v: center+turn@v
        try:
            cloth = light if theme=="tasting_flight" else base
            row = [(-.09,.014),(-.078,.030),(-.027,.030),(-.019,.029)]
            g.shell([[(-w,-.039,z),(w,-.039,z),(w,.008,z),
                      (w-.006,.012,z),(-w+.006,.012,z),(-w,.008,z)] for z,w in row],cloth)
            g.box(0,.012,-.023,.060,.006,.010,accent)
            g.box(0,.015,-.018,.059,.003,.003,metal)
            g.tube([(-.027,.010,-.035),(-.027,.010,-.076),(-.012,.013,-.086),
                    (.012,.013,-.086),(.027,.010,-.076),(.027,.010,-.035)],.0015,metal,5)
        finally:
            g.transform = old

    def badge_back():
        # Embroider the same motif used on the enamel fob on the back.
        # Project the relief onto the rear half of the actual block.
        old = g.transform
        def project(v):
            x,y,z = -v.x,v.y,1.294+v.z
            _,_,cy,w,d = g.interp(chest,z)
            return V((x,cy-d*(1-abs(x/w)**(2/.865))**(.865/2)-.003-y,z))
        g.transform = project
        try:
            crest(theme,p,0,0,0,1.65)
        finally:
            g.transform = old

    g.begin(key)
    fabric = light if theme=="tasting_flight" else base
    field([(z,-32,32) for z in levels],fabric,0,64)
    # Open the base with a distinct front for each duty. A large silhouette
    # breaks up the shoulder line even at the normal isometric zoom level.
    if theme=="rush_hour":
        # Stationmaster's jacket, orange shoulders and brass rank bars.
        high_collar(base,metal)
        for s in (-1,1):
            field([(1.307,10*s,18*s),(1.379,3*s,23*s),(1.415,3.4*s,28*s),
                   (1.435,4*s,27*s),(1.452,8*s,24*s)],accent,.004,30)
            welt([(3*s,1.379),(10*s,1.307),(18*s,1.307),(23*s,1.379),(28*s,1.415)],light,.0035,.006)
            field([(1.412,5*s,12*s),(1.435,5*s,14*s),(1.446,7*s,14*s)],base,.009,12)
            stud(6*s,1.431,metal,.0055,.012)
        for i,c in enumerate([metal,light,metal]):
            welt([(-6+i*.22,1.312-i*.014),(-2,1.292-i*.014)],c,.004)
        welt([(0,1.064),(0,1.451)],metal,.003)
        for z in [1.117,1.184,1.251,1.318,1.385]:
            stud(-.7,z)
    elif theme=="carbon_copy":
        # Pinstriped waistcoat, icy notched lapels and a knotted tie.
        for i in range(-28,29,2):
            if 22<=abs(i)<=28 or 2<=abs(i)<=14:
                end = {2:1.258,4:1.316,6:1.374}.get(abs(i),1.427)
                welt([(i,1.067),(i,end)],metal,.00085,.001)
        field([(1.212,-.1,.1),(1.372,-3.6,3.6),(1.456,-5,5)],light,.003)
        for s in (-1,1):
            field([(1.199,.10*s,.25*s),(1.33,2.1*s,4.8*s),
                   (1.381,2.8*s,6*s),(1.40,3*s,4.9*s),(1.408,3.1*s,6.9*s),
                   (1.435,3.6*s,6.1*s),(1.455,4*s,6.7*s)],accent,.005)
            welt([(.2*s,1.199),(4.8*s,1.33),(6*s,1.381),(4.9*s,1.4),
                  (6.9*s,1.408),(6.1*s,1.435)],metal,.002,.007)
        field([(1.226,-.08,.08),(1.29,-.88,.88),(1.382,-.5,.5),
               (1.406,-.9,.9),(1.416,-.5,.5)],base,.009)
        welt([(-.58,1.321),(.58,1.321)],metal,.003,.011)
        for z in [1.09,1.145,1.2]:
            stud(0,z)
        welt([(-7,1.222),(-6,1.18),(-4,1.16),(-2,1.17),(0,1.20)],metal,.002)
    elif theme=="nightcap":
        # Satin lapels over the buttoned plum vest.
        for s in (-1,1):
            field([(1.193,s*.2,s*.5),(1.30,s*1.4,s*4.2),(1.435,s*4,s*7.8)],accent)
            welt([(s*.5,1.193),(s*4.2,1.30),(s*7.8,1.435)],metal,.003)
            flap(s,base,metal)
        for z in [1.09,1.145,1.20,1.255,1.31,1.365]:
            stud(0,z,metal)
    elif theme=="the_regular":
        # A soda fountain uniform with milk-white insets and a bow tie.
        for s in (-1,1):
            field([(1.065,s*2,s*5.5),(1.206,s*1.5,s*6),
                   (1.305,s*1.45,s*6.3),(1.435,s*2,s*7.5)],light)
            welt([(s*5.5,1.065),(s*6,1.206),(s*6.3,1.305),(s*7.5,1.435)],accent,.004)
            flap(s,light,metal)
            g.shell([[(s*x,y+d,z+h) for d,h in [(0,r),(.017,r*.70),(.018,-r*.70),(0,-r)]]
                     for x,y,z,r in [(.007,.107,1.39,.009),(.041,.106,1.395,.023),
                                     (.048,.102,1.395,.019)]],base)
        g.orb(0,.124,1.39,.014,.011,.014,metal,8,False)
        for z in [1.107,1.168,1.229,1.29,1.351]:
            stud(0,z,light)
    elif theme=="high_tide":
        # Sprayproof zip top. The foam line sweeps all the way around.
        high_collar(accent,light)
        def wave(i):
            return 1.334+.028*sin(i*pi/8)+.007*cos(i*pi/4)
        for i in range(-32,32):
            za,zb = wave(i),wave(i+1)
            for offset,thickness,c in [(0,.033,accent),(.033,.012,light),(-.019,.008,accent)]:
                g.mesh([pt(i,za+offset,.003),pt(i+1,zb+offset,.003),
                        pt(i+1,zb+offset+thickness,.003),pt(i,za+offset+thickness,.003)],
                       [(0,1,2,3)],c,True)
        for s in (-1,1):
            field([(1.065,6*s,23*s),(1.22,9*s,20*s),(1.32,13*s,17*s)],accent)
        welt([(-1,1.067),(-1,1.39),(0,1.458)],ink,.007,.007)
        welt([(-1,1.067),(-1,1.39),(0,1.458)],metal,.002,.013)
        g.box(*pt(-1,1.387,.017),.016,.010,.036,light)
    elif theme=="tasting_flight":
        # Double-breasted chef whites with a wine red side fastening.
        high_collar(base,metal)
        for s in (-1,1):
            field([(1.063,s*7,s*22),(1.306,s*10,s*20),(1.398,s*13,s*16)],base)
            for z in [1.104,1.175,1.246,1.317,1.388]:
                stud(s*1.38,z,base,.009)
                stud(s*1.38,z,metal,.005,.011)
        welt([(-3,1.064),(-3.3,1.264),(-3.3,1.383),(-2.3,1.413),(0,1.44)],base,.005)
        welt([(-3,1.064),(-3.3,1.264),(-3.3,1.383),(-2.3,1.413),(0,1.44)],metal,.0017,.009)
    elif theme=="on_the_line":
        # A black pit jacket with an off-centre closure and hot racing chevrons.
        high_collar(base,accent)
        for s in (-1,1):
            field([(1.065,7*s,20*s),(1.31,9*s,21*s),
                   (1.394,6*s,26*s),(1.435,5*s,24*s)],accent,.003,20)
            welt([(7*s,1.065),(9*s,1.31),(6*s,1.394),(5*s,1.435)],metal,.003,.005)
            for n in range(3):
                z = 1.166+n*.041
                field([(z,3.9*s,4.1*s),(z+.027,6*s,7.1*s),(z+.072,8.8*s,9*s)],accent,.005)
        welt([(-1.45,1.064),(-1.45,1.337),(1.2,1.433)],accent,.005)
        for z in [1.114,1.176,1.238,1.30,1.362]:
            stud(-2.25,z)
    else:
        # A grand hotel tunic with a braided gold placket and toggle closures.
        assert theme=="gilt_welcome"
        high_collar(accent,metal)
        field([(1.064,-5,-3.5),(1.319,-4.8,-3.3),(1.389,-4.3,-2.2),
               (1.419,-2.6,-.8),(1.434,-.2,1.8)],accent)
        welt([(-5,1.064),(-4.8,1.319),(-4.3,1.389),(-2.6,1.419),(-.2,1.434)],metal,.0035)
        for z in [1.123,1.201,1.279,1.357]:
            for s in (-1,1):
                welt([(-4.6,z),(-3.6,z+s*.01),(-2.6,z)],metal,.002)
            stud(-4.6,z,metal,.007,.008)
            stud(-2.6,z,metal,.007,.008)
        for s in (-1,1):
            welt([(5*s,1.438),(7*s,1.413),(11*s,1.395)],metal,.006,.006)
            welt([(5*s,1.422),(7*s,1.397),(11*s,1.379)],accent,.003,.006)
    pocket()
    badge_back()
    part(key,upper)

    # A close-fitting sleeve through the armband leaves both reward cuffs
    # visible. The endpoint is the identical upper arm / skin seam.
    cap,cuff,trim = {
        "rush_hour":(accent,base,metal),
        "carbon_copy":(light,base,accent),
        "the_regular":(base,light,accent),
        "nightcap":(base,accent,metal),
        "high_tide":(base,accent,light),
        "tasting_flight":(light,base,metal),
        "on_the_line":(base,accent,metal),
        "gilt_welcome":(base,base,metal)
    }[theme]
    for s,side in [(-1,"_R"),(1,"_L")]:
        g.begin(key)
        sleeve_strip(s,[(-.09,0.),(-.064,.048),(.034,.068),(.15,.074),(.22,.071)],cap)
        sleeve_strip(s,[(.22,.071),(.235,.072),(.252,.071)],trim)
        sleeve_strip(s,[(.252,.071),(.34,.065),(.42,.067),(.5,.065),(.595,.059)],cap)
        sleeve_strip(s,[(.595,.059),(.61,.066),(.631,.067)],cuff)
        sleeve_strip(s,[(.631,.067),(.65,.066)],trim)
        sleeve_strip(s,[(.65,.066),(.67,.063),(.686,.046)],cuff)
        part(key,"UpperArm"+side)

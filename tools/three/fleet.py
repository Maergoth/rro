"""Working vehicles and display cars. Nose +X, one unit between bumper skins.
Columns are Patchwork, Service and Signature, with Line before Arc in each.
"""
from math import cos, sin, tau, pi
from coachwork import (Coach, span, tint, INK, TRIM, STEEL, SILVER, AMBER,
                       FROST, METAL, GLASS, PAINT, HEAD, TAIL, RED)

# Build different bodies on compatible running gear. These are not colour
# variations of the personal garage. Measurements use Coach's eleven stations.
FLEET = {
    "coupe": (
        ("speedster",(.290,.202,.076,.047,.197,.164,-.22,-.155,.021,.134,.307)),
        ("mini",     (.302,.212,.080,.046,.202,.172,-.282,-.189,.048,.175,.346)),
        ("tuner",    (.320,.224,.090,.045,.209,.168,-.355,-.189,.022,.255,.301)),
        ("speedster",(.329,.217,.081,.039,.182,.145,-.246,-.166,.078,.249,.276)),
        ("gt",       (.310,.205,.083,.038,.187,.142,-.421,-.142,-.012,.152,.278)),
        ("speedster",(.312,.232,.086,.034,.178,.144,-.22,-.136,.051,.277,.252))),
    "sedan": (
        ("muscle", (.307,.201,.073,.053,.221,.185,-.311,-.237,.088,.204,.355)),
        ("tailfin",(.316,.183,.071,.044,.184,.166,-.293,-.168,.014,.158,.287)),
        ("rally",  (.330,.213,.084,.063,.223,.184,-.373,-.268,.102,.248,.342)),
        ("comet",  (.312,.212,.081,.043,.202,.152,-.408,-.207,.044,.292,.306)),
        ("trail",  (.343,.184,.071,.048,.197,.176,-.36,-.263,.027,.181,.298)),
        ("comet",  (.322,.225,.087,.035,.190,.152,-.452,-.135,.070,.282,.270))),
    "wagon": (
        ("woody", (.302,.191,.076,.059,.205,.177,-.460,-.434,.072,.209,.343)),
        ("mini",  (.312,.223,.082,.049,.220,.189,-.455,-.371,.089,.243,.382)),
        ("trail", (.323,.211,.095,.074,.241,.202,-.463,-.356,.077,.215,.367)),
        ("woody", (.319,.192,.072,.047,.182,.159,-.476,-.402,.068,.255,.300)),
        ("rally", (.343,.194,.078,.042,.215,.163,-.451,-.397,.045,.221,.331)),
        ("woody", (.310,.218,.083,.048,.195,.173,-.456,-.290,.011,.192,.303))),
    "hatch": (
        ("mini",  (.313,.231,.087,.054,.228,.197,-.426,-.377,.093,.284,.391)),
        ("rally", (.292,.239,.092,.060,.253,.212,-.459,-.319,.052,.236,.416)),
        ("tuner", (.325,.221,.087,.047,.208,.174,-.405,-.240,.056,.223,.330)),
        ("mini",  (.308,.214,.084,.050,.211,.166,-.420,-.337,.108,.255,.351)),
        ("trail", (.319,.227,.100,.079,.264,.226,-.459,-.370,.093,.214,.407)),
        ("comet", (.336,.223,.080,.047,.206,.157,-.469,-.256,.037,.331,.302))),
    "pickup": (
        ("trail",(.329,.201,.086,.078,.225,.211,-.022,-.007,.136,.248,.366)),
        ("mini", (.308,.217,.087,.062,.224,.182,-.079,-.054,.118,.256,.412)),
        ("rally",(.340,.217,.096,.078,.259,.216,-.117,-.085,.096,.255,.391)),
        ("trail",(.327,.195,.081,.065,.216,.179,-.06,-.012,.128,.278,.356)),
        ("trail",(.333,.224,.103,.086,.257,.225,-.139,-.088,.060,.259,.418)),
        ("comet",(.326,.217,.086,.048,.209,.161,-.166,-.100,.066,.286,.332)))
}
# Chassis for short bonnet, cab over, step van, sloped nose, long bonnet
# and high-roof forward control. The sliding divider sets the actual box length.
CHASSIS = (
    ("trail",(.323,.181,.073,.075,.205,.182, .074,.093,.201,.304,.363)),
    ("mini", (.339,.202,.077,.059,.211,.181, .108,.129,.301,.409,.432)),
    ("rally",(.355,.182,.070,.069,.201,.175, .012,.026,.240,.355,.397)),
    ("comet",(.332,.193,.072,.061,.188,.152, .062,.079,.194,.380,.360)),
    ("muscle",(.304,.189,.075,.071,.213,.192,-.015,.003,.163,.273,.361)),
    ("trail",(.351,.209,.080,.066,.219,.185, .133,.150,.290,.422,.456)))
for kind,offset in (("truck",0.),("reefer",-.036),("van",-.125)):
    FLEET[kind]=tuple((name,tuple(v+offset if j in (6,7,8,9) else v
        for j,v in enumerate(plan))) for name,plan in CHASSIS)

# Paired exterior enamel and secondary paint. Keep high-value brights
# against dark seals. The second colour carries large areas on work bodies.
LIVERIES={
    "truck":"cd4026/ffac29 24bfbd/fff4ce ffc129/125fc9 fc6440/fff1b3 173e54/f0af4b c92862/47dfba",
    "coupe":"1fae89/fff4d1 ed5342/ffdcca 2b76ef/f7faff ffad18/2b3850 a82647/e8ce8c 22cadd/192e50",
    "sedan":"ef8b2e/ffefcd 2eaaa7/faf4d1 f8bc20/283d5c 2464dc/e2f9ff 78234c/fbd897 c4f1f5/183c61",
    "wagon":"d34929/f9c661 56d3bd/fff6c8 1875b7/ffc72a f59726/faf3d6 117054/bef1d5 aa3659/ffd894",
    "hatch":"ffaf28/fff0c3 19b492/ffe5ae eb3d36/fff5cf 4f83ed/fff9da ff7d26/213448 612db1/70e6db",
    "pickup":"258ec6/ffde86 f04f36/ffeacb 14a78c/efffec ffad21/34425f 313e57/fb7f29 ab2a42/ffcc69",
    "van":"3d75ca/fcf0cc f59d2b/fff1d6 14b3a9/f6f3d5 f05257/24365b 184573/f8c139 7932aa/fff3cb",
    "reefer":"f27826/ffe4ac 348bd8/c9f6ff 0c8f8d/f1fbf0 6551c4/81e8fc c32454/ffcf62 3065c7/f1edc8"
}

class Fleet(Coach):
    def __init__(self,kind,index):
        self.kind,self.design=kind,index
        paint,self.accent=LIVERIES[kind].split()[index].split("/")
        key,plan=FLEET[kind][index]
        super().__init__(key,index,plan,paint)

    def equipment(self):
        b,i=self.body,self.design
        if self.kind in ("hatch","pickup","truck","reefer","van"):
            for s in (-1,1):
                x=min(.127,self.back+.036)
                for j in range(2):
                    b.surface([[self.flank(x+j*.027+u+.026*v,.30+v*.36,s,.002) for u in (0,.017)]
                               for v in span(0,1,5)],self.accent,PAINT,(0,s,0))
        if self.kind in ("truck","reefer","van"): self.box_body()
        elif self.kind=="pickup": self.bed()
        elif self.kind=="coupe": self.roadster()
        elif self.kind=="sedan": self.saloon()
        else: self.carrier()

    def roadster(self):
        b,i,h,w=self.body,self.design,self.h,self.w
        if self.key=="speedster": super().equipment()
        if i==0:
            # Open British-style tourer with leather trunk and luggage rail.
            self.trunk(-.356,h+.003,.211,.246,.069)
            for s in (-1,1):
                b.lathe((.478,s*.07,self.nose+.006),(1,0,0),20,[(.029,0),(.028,.032)],self.trim,METAL)
                b.lathe((.478,s*.07,self.nose+.006),(1,0,0),20,[(.024,.032),(.019,.039)],FROST,HEAD,True)
        elif i==1:
            # Detachable hard top, contrasting sills and rear quarter gills.
            for s in (-1,1):
                b.bead([self.flank(x,.68,s,.004) for x in span(-.46,.46,35)],.006,self.accent,PAINT)
                for j in range(4):
                    x=.095+j*.024
                    b.bead([self.flank(x-.029*u,.32+.24*u,s,.004) for u in (0,.5,1)],.005,TRIM)
        elif i==2:
            # Track coupe. Inset duct, chin splitter, deck lip and racing stripe.
            b.pad(.458,0,self.base-.009,.126,.413,.018,INK)
            b.pad(-.457,0,h+.004,.068,.331,.019,self.paint,PAINT,-.009)
            for s in (-1,1):
                b.pad(.344,s*.073,h-.009,.119,.049,.017,TRIM,shear=-.014)
                b.bead([self.flank(x,.21,s,.005) for x in span(-.195,.195,16)],.009,self.accent,PAINT)
        elif i==3:
            # A single swept targa arch and quarter buttresses.
            for s in (-1,1):
                b.bead([(-.323,s*.144,h),(-.231,s*.131,h+.069),(-.181,s*.123,h+.132)],.022,self.paint,PAINT,10)
            b.bead([(-.19,.133*cos(a),h+.018+.119*sin(a)) for a in span(0,pi,18)],.023,self.paint,PAINT,12)
        elif i==4:
            b.pad(.257,0,h+.008,.188,.103,.029,self.paint,PAINT,-.036,.69)
            for s in (-1,1):
                b.bead([self.flank(x,.79,s,.003) for x in span(-.458,.451,28)],.003,self.accent,METAL)
                for j in range(5):
                    b.pad(-.351+j*.035,0,h+.041+j*.014,.018,.243,.009,INK)
        else:
            # Twin speed humps taper into the rear deck.
            for s in (-1,1):
                b.surface([[(x,s*.083+r*cos(a),h+.005+v*sin(a)) for a in span(0,pi,14)]
                           for x,r,v in [(-.464,.021,.004),(-.361,.055,.039),(-.251,.072,.125),
                                         (-.186,.071,.144),(-.164,.062,.132)]],self.paint,PAINT,(0,0,1))
                b.pad(-.117,s*w*.982,h-.048,.101,.014,.038,INK,shear=.012,rounding=.57)
        for s in (-1,1):
            offset=(.135,.435,.052,.66,.32,.25)[i]
            if i not in (1,5):
                b.surface([[(x,y,z+.002) for x,y,z in (self.deck(px,s*u) for u in (offset,offset+(.095 if i==2 else .039)))]
                           for px in span(self.front+.032,.475,14)],self.accent,PAINT,(0,0,1))

    def trunk(self,x,base,length,width,height):
        b=self.body
        b.pad(x,0,base+.008,length+.017,width+.02,.017,TRIM)
        b.pad(x,0,base+.012+height/2,length,width,height,"ac572c",rounding=.3)
        for s in (-1,1):
            b.pad(x+s*length*.29,0,base+.014+height/2,.021,width+.006,height+.004,"512c25")
            b.pad(x+s*length*.29,-width*.5-.004,base+.012+height/2,.019,.009,.017,"ffc55c",METAL)

    def saloon(self):
        b,i,w,h=self.body,self.design,self.w,self.h
        if i==1:super().equipment()
        if i==2:
            b.pad(-.051,0,self.roof+.023,.114,.191,.054,AMBER,HEAD,-.008,.35)
            for j in range(6):
                b.pad(.002,(j-2.5)*.024,self.roof+.022,.009,.014,.021,TRIM)
        if i==4:
            # Padded limousine roof and coach lamps.
            b.pad(-.124,0,self.roof,.29,.302,.029,"252838",rounding=.25)
            for s in (-1,1):
                b.bead([(-.343,s*w*.871,h),(-.254,s*w*.77,self.roof)],.011,self.accent,METAL)
                b.pad(-.326,s*w*.86,h+.038,.019,.016,.044,AMBER,HEAD)
            b.lathe((.454,0,self.belt(.454)+.02),(1,0,0),18,[(.014,0),(.014,.006),(.009,.006)],SILVER,METAL)
        if i in (0,3,5):
            b.pad(-.422,0,self.belt(-.422)+.012,.109,w*1.56,.022,self.paint,PAINT)
            if i==5:
                b.pad(-.03,0,self.roof,.181,.275,.021,"294763",GLASS)
        for s in (-1,1):
            if i==2:
                for j in range(16):
                    b.pad(*self.flank((j-7.5)*.024,.5+.12*(j%2),s,.003),.024,.009,.022,INK)
            else:
                for t in ((.45,.78) if i in (0,4) else (.22,)):
                    b.bead([self.flank(x,t,s,.002) for x in span(-.37 if t>.7 else -.196,.20,18)],.0037,self.accent,METAL)

    def carrier(self):
        b,i,h=self.body,self.design,self.roof
        wagon=self.kind=="wagon"
        if wagon:
            for s in (-1,1):
                a,bottom=(.80,.50) if i in (0,1,3,5) else (.56,.31)
                b.surface([[self.flank(x,u,s,.002) for u in [bottom,(a+bottom)/2,a]]
                          for x in span(-.21,.195,20)],lambda j,k:("894826","c57b3e","eaaf69")[j],PAINT,(0,s,0))
                for u in (bottom,a):b.bead([self.flank(x,u,s,.004) for x in span(-.21,.196,20)],.003,self.trim,METAL)
        if i in (0,4) or (i in (2,3) and not wagon):
            for x in (self.c+.063,self.a-.042):
                for s in (-1,1):b.pad(x,s*.121,h+.007,.041,.028,.031,TRIM)
                b.bead([(x,y,h+.023) for y in (-.144,.144)],.006,SILVER,METAL)
        if i==0:
            self.trunk((self.c+self.a)*.5,h+.024,.26 if wagon else .216,.251,.087)
        elif i==1:
            b.pad(-.141,0,h+.029,.233,.232,.064,self.accent,PAINT,.015,.85)
            for s in (-1,1):
                for j in range(3): b.pad(-.174+j*.037,s*.114,h+.023,.018,.009,.026,self.paint)
        elif i==2:
            if wagon:super().equipment()
            else:
                b.pad(-.121,0,h+.041,.258,.263,.037,INK)
                for x in (-.198,-.104):
                    b.pad(x,0,h+.105,.083,.234,.121,self.accent,PAINT)
                    b.pad(x,0,h+.111,.022,.242,.126,"d69a55")
        elif i==3:
            if wagon:super().equipment()
            else:
                b.pad(-.093,0,h+.067,.344,.266,.093,self.accent,PAINT,.021,.74)
                b.pad(-.093,0,h+.063,.351,.272,.014,TRIM,rounding=.74)
        elif i==4:
            for s in (-1,1):
                b.bead([(self.c+.019,s*.121,h),(self.c+.065,s*.121,h+.054),(self.a-.063,s*.121,h+.054),(self.a-.009,s*.121,h)],.011,self.accent,METAL)
            if not wagon:
                for j in range(5):
                    b.lathe((.052,(j-2)*.047,h+.05),(1,0,0),12,[(.021,0),(.019,.024)],FROST,HEAD,True)
        else:
            b.pad(self.c-.01,0,h-.005,.103,self.w*1.51,.022,self.paint,PAINT)
            b.pad((self.c+self.a)/2,0,h,.204,.222,.022,"233855",GLASS)

    def bed(self):
        b,i,w,h=self.body,self.design,self.w,self.h
        front=self.back-.021
        length=front+.482
        x=front-length/2
        b.pad(x,0,h+.008,length,w*1.64,.024,INK)
        for j in range(-5,6):b.pad(x,j*.028,h+.019,length-.02,.013,.008,TRIM)
        for s in (-1,1):
            b.pad(x,s*w*.835,h+.029,length,.037,.088,self.paint,PAINT)
            b.pad(x,s*w*.835,h+.076,length,.04,.01,TRIM)
        b.pad(-.478,0,h+.026,.037,w*1.59,.088,self.paint,PAINT)
        b.pad(-.498,0,h+.035,.009,.094,.025,INK)
        b.pad(-.504,0,h+.039,.005,.072,.009,SILVER,METAL)
        if i in (0,2):
            for s in (-1,1):
                for px in (-.446,front-.042):
                    b.pad(px,s*.157,h+.127,.018,.021,.146,STEEL)
                for j in range(3):
                    b.pad(x,s*.16,h+.103+.046*j,length,.018,.032,("cb7e39" if i==0 else self.accent),PAINT)
        if i in (1,4):
            top=self.roof+(.031 if i==1 else .012)
            # Curved canvas canopy or flush glazed utility cap.
            profile=[(-.95,0),(-1,.59),(-.93,.81),(-.71,.94),(0,1),(.71,.94),(.93,.81),(1,.59),(.95,0)]
            def arch(u):
                return [(x+length*.5*u,y*w*.85,h+.073+v*(top-h-.073)) for y,v in profile]
            b.surface([arch(u) for u in (-1,1)],self.accent if i==1 else self.paint,PAINT,(0,-1,0))
            for u in (-1,1):b.face(arch(u),self.accent if i==1 else "26445b",out=(u,0,0))
            if i==1:
                for u in (-.93,-.37,.37,.93):b.bead(arch(u),.005,"ad6531")
            else:
                for s in (-1,1):
                    b.pad(x,w*.85*s,h+.117,length*.84,.011,.059,"233750",GLASS)
        if i==5:
            b.pad(x,0,h+.079,length,w*1.75,.022,TRIM)
            for u in range(11):b.pad(x+(u-5)*length*.084,0,h+.092,.007,w*1.59,.006,STEEL)
        if i in (3,5):
            for s in (-1,1):
                b.bead([(front-.144,s*.158,h+.071),(front-.082,s*.149,h+.161),
                        (front-.028,s*.142,h+.16),(front-.025,s*.142,h+.077)],.012,self.trim,METAL,10)
            b.bead([(front-.032,y,h+.16) for y in (-.142,.142)],.012,self.trim,METAL,10)
        if i in (0,2,3):
            for s in (-1,1):
                for j in range(2 if i==0 else 1):
                    px=-.361+j*.179
                    py=s*.071
                    b.pad(px,py,h+.071,.161,.122,.088,"874529")
                    for k in range(3):b.pad(px,py,h+.041+.031*k,.169,.134,.024,"e9a04f")
                    for row in range(2):
                        for k in range(3):
                            b.pad(px+(k-1)*.047,py+.049*(row-.5),h+.123,.046,.047,.051,
                                  ("ff9932","93c53e","ed5331")[(row+k+i)%3],rounding=.9)

    def box_body(self):
        b,w,h,i=self.body,self.w,self.h,self.design
        van=self.kind=="van"
        kitchen=self.kind=="truck"
        left,right=-.492,self.back-.021
        cx=(left+right)/2
        length=right-left
        top=((.363,.415,.511,.384,.476,.492) if van else
             (.437,.482,.553,.454,.504,.566) if kitchen else (.491,.446,.513,.412,.544,.493))[i]
        depth=w*(.94 if van else 1.045)
        shell=self.paint if van or i in (2,4) else self.accent
        edge=self.accent if shell==self.paint else self.paint
        b.pad(cx,0,h-.005,length,depth*2,.037,TRIM)
        radius=(.042,.26,.071,.31,.106,.23)[i]
        perimeter=[(-1,-1+radius),(-1+radius*.7,-1),(1-radius*.7,-1),(1,-1+radius),
                   (1,1-radius),(1-radius*.7,1),(-1+radius*.7,1),(-1,1-radius)]
        def section(z,q):
            return [(cx+u*length*.5*q,v*depth*q,z) for u,v in perimeter]
        rows=[section(z,q) for z,q in [(h,.97),(h+.019,1),(top-.015,1),(top,.967)]]
        b.surface(rows,shell,PAINT,loop=True)
        b.face(rows[-1],shell,PAINT)
        for z in (h+.029,top-.016):
            rim=section(z,1)
            b.bead(rim+[rim[0]],.004,self.trim,METAL)
        if self.arc:
            # Formed roof, rolled drip edge and two-tone curved eaves.
            roof=[section(top-.014,.995),section(top+.012,.98),section(top+.035,.86),section(top+.046,.68)]
            b.surface(roof,edge,PAINT,loop=True)
            b.face(roof[-1],edge,PAINT)
        for s in (-1,1):
            y=s*depth
            b.pad(cx,y,h+.052,length*.85,.009,.031,edge,PAINT)
            for x in (left+length*.122,right-length*.122):
                b.pad(x,y,top-.037,.022,.013,.011,AMBER,HEAD)
            if kitchen and s==-1:self.service_window(cx,y,top,length)
            elif van:
                # Separate cargo door seams with portlights, long windows or
                # blank panels according to the carrier's rear-body type.
                height=top-h-.046
                mid=(top+h)/2
                b.pad(cx,y,mid,length*.802,.009,height,self.dark)
                b.pad(cx,y+s*.005,mid,length*.774,.009,height-.009,self.paint,PAINT)
                if i==1:
                    for j in (-1,0,1):
                        for r,d,hue in [(.044,.013,self.trim),(.037,.018,"234660")]:
                            b.lathe((cx+j*length*.22,y,mid+.018),(0,s,0),18,[(r,.005),(r,d)],hue,GLASS if d>.015 else METAL,True)
                elif i in (0,3,5):
                    b.pad(cx,y+s*.011,mid+.019,length*.704,.009,height*.42,"25465f",GLASS)
                elif i==4:
                    for j in range(6):
                        b.pad(cx+length*(j-2.5)*.104,y+s*.012,mid,.014,.009,height*.689,edge,PAINT)
                else:
                    for j in (-1,0,1):
                        b.pad(cx,y+s*.012,mid+j*.033,length*(.57-.11*j),.007,.013,edge,PAINT)
                b.pad(right-length*.18,y+s*.014,mid-.031,.038,.013,.011,self.trim,METAL)
            else:
                for j in range(7):
                    b.pad(cx+length*(j-3)*.11,y,(top+h)/2,.007,.008,(top-h)*.594,tint(shell,.84))
                if kitchen:
                    for j in range(5):b.pad(cx,y+.005,.314+j*.018,.235,.012,.008,TRIM)
                else:
                    z=(h+top)/2+.014
                    b.pad(cx,y+s*.006,z,.155,.012,.129,edge,PAINT)
                    for j in range(6):
                        a=tau*j/6
                        b.bead([(cx+u*cos(a),y+s*.014,z+u*sin(a)) for u in (0,.047)],.0034,FROST)
                        for d in [-1,1]:
                            b.bead([(cx+.025*cos(a),y+s*.014,z+.025*sin(a)),
                                    (cx+.025*cos(a)+.016*cos(a+d*.88),y+s*.014,z+.025*sin(a)+.016*sin(a+d*.88))],.002,FROST)
            mid=(top+h)*.5
            b.pad(left,s*depth*.412,mid,.017,depth*.81,top-h-.028,TRIM)
            b.pad(left-.009,s*depth*.412,mid,.012,depth*.766,top-h-.038,shell,PAINT)
            b.pad(left-.017,s*.026,mid,.009,.009,top-h-.048,self.trim,METAL)
            for z in (h+.061,top-.063):b.pad(left-.018,s*depth*.756,z,.014,.039,.015,STEEL,METAL)
            b.pad(left-.026,s*.041,mid-.023,.009,.044,.009,INK)
            b.pad(left-.011,s*depth*.826,mid,.02,.019,.069,RED,TAIL)
        if kitchen:self.kitchen_roof(cx,top,length)
        elif van:
            if i in (0,2,4):
                for s in (-1,1):
                    b.bead([(cx+length*u,s*depth*.64,z) for u,z in ((-.409,top),(-.36,top+.024),(.36,top+.024),(.41,top))],.007,TRIM)
                if i==0:self.trunk(cx,top+.02,.258,.225,.082)
            elif i==3:
                b.pad(cx,0,top+.045,length*.55,depth*1.23,.02,"283b5a",GLASS)
        else:
            x=cx+length*(.25 if i in (0,3,4) else 0)
            z=top+(.045 if self.arc else 0)
            length=(.155,.249,.285,.208,.193,.301)[i]
            tall=(.059,.08,.038,.046,.083,.058)[i]
            b.pad(x,0,z+.42*tall,length,.244,tall,SILVER,METAL,rounding=.47)
            for j in range(9):b.pad(x+length*.499,(j-4)*.02,z+tall*.45,.008,.011,tall*.43,TRIM)
            for s in (-1,1):
                for j in range(6):b.pad(x+(j-2.5)*length*.101,s*.052,z+tall*.91,.009,.071,.006,STEEL)

    def kitchen_roof(self,x,top,length):
        b,i=self.body,self.design
        z=top+(.046 if self.arc else 0)
        if i==0:
            # Wood-fired kitchen with spark arrestors.
            for u in (-.14,-.046):
                b.pad(x+u,0,z+.068,.063,.064,.171,TRIM)
                b.pad(x+u,0,z+.134,.071,.073,.021,SILVER,METAL)
                b.pad(x+u,0,z+.162,.087,.094,.016,INK)
        elif i==1:
            # Sculpted wafer cone, pistachio, vanilla and cherry.
            b.surface([[(x+r*cos(a),r*sin(a),z+h) for a in span(0,tau,16)[:-1]]
                       for r,h in ((.036,-.01),(.071,.107),(.078,.127))],"f4a649",PAINT,loop=True)
            for dx,h,r,c in ((-.034,.136,.061,"ff9e89"),(.029,.144,.064,FROST),(0,.193,.053,"79e9bc"),(.01,.242,.019,"eb3151")):
                b.surface([[(x+dx+r*cos(a)*cos(v),r*sin(a)*cos(v),z+h+r*sin(v)) for a in span(0,tau,16)[:-1]]
                           for v in span(-1.565,1.565,10)],c,PAINT,loop=True)
        elif i==2:
            b.pad(x,0,z+.02,length*.88,.32,.044,SILVER,METAL)
            for u in (-.11,.11):
                b.pad(x+u,0,z+.046,.155,.199,.018,TRIM)
                for j in range(6):b.pad(x+u+(j-2.5)*.022,0,z+.059,.013,.17,.009,STEEL)
        elif i==3:
            # Curved diner marquee with a ring of lamps.
            for s in (-1,1):b.pad(x+.116*s,0,z+.039,.017,.042,.092,STEEL)
            b.pad(x,0,z+.101,.381,.043,.117,self.paint,PAINT,rounding=.87)
            for s in (-1,1):
                for j in range(9):b.pad(x+.037*(j-4),s*.022,z+.106,.018,.009,.018,AMBER,HEAD)
        elif i==4:
            for u in (-1,1):
                b.pad(x+.131*u,0,z+.035,.139,.25,.086,TRIM)
                for j in range(5):b.pad(x+.131*u+.021*(j-2),0,z+.078,.008,.189,.009,self.accent,METAL)
        else:
            # Roof lantern with two sets of swept eaves.
            for j,d in enumerate((.25,.155)):
                level=z+j*.071
                b.pad(x,0,level+.026,d*1.44,d,.064,self.accent,PAINT)
                for s in (-1,1):
                    rows=[[(x+u*d,s*v*d,level+.094-.052*v+.032*(u**4)) for u in span(-1,1,16)] for v in (0,.4,.76)]
                    b.surface(rows,TRIM,PAINT,(0,0,1))
                    b.bead(rows[-1],.008,"ffc34c",METAL)

    def service_window(self,x,y,top,length):
        b,i=self.body,self.design
        width=length*(.72,.65,.82,.74,.79,.70)[i]
        sill=self.h+.077
        height=top-sill-.036
        mid=sill+height/2
        b.pad(x,y,mid,width+.023,.022,height+.021,TRIM)
        b.pad(x,y-.012,mid,width,.009,height,"183650",GLASS)
        for j in range((2,3,4,2,3,5)[i]):
            u=j/((2,3,4,2,3,5)[i]-1)-.5
            b.pad(x+u*width,y-.019,mid,.011,.014,height,SILVER,METAL)
        ledge=top-.04
        reach=(.093,.126,.078,.124,.141,.106)[i]
        n=(1,9,1,6,1,11)[i]
        for j in range(n):
            x0=x+width*(j/n-.5)*1.09
            shade=self.paint if j%2==0 else FROST
            if i==2:shade=self.accent
            if i==4:shade="e4ab49"
            roof=[[(u,y-v*reach,ledge+(.029*sin(v*pi*.79) if i in (1,3) else v*(.032 if i==4 else -.02)))
                   for u in (x0,x0+width*1.09/n)] for v in span(0,1,7)]
            b.surface(roof,shade,PAINT,(0,0,1))
            b.surface([row[::-1] for row in [[(a,c,d-.006) for a,c,d in r] for r in roof]],shade,PAINT,(0,0,-1))
            a,c,d=roof[-1][0]
            b.pad(a+width*.545/n,c,d-.011,width*1.096/n,.013,.024,shade,PAINT)
        b.pad(x,y-.049,sill,width+.052,.113,.016,self.trim,METAL)
        for u in (-width*.45,width*.45):
            b.bead([(x+u,y-.016,ledge-.057),(x+u,y-reach*.82,roof[5][0][2])],.004,STEEL,METAL)
            b.bead([(x+u,y-.015,sill-.064),(x+u,y-.092,sill)],.004,STEEL,METAL)
        for j,c in enumerate((RED,AMBER,SILVER)):
            u=x-width*.391+j*.024
            b.pad(u,y-.047,sill+.029,.018,.018,.042,c)
            b.pad(u,y-.047,sill+.054,.009,.009,.012,FROST)

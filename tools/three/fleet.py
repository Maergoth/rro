"""Working vehicles share the garage coach builder. Nose +X, one unit long."""
from math import cos, sin, tau
from coachwork import (Coach, span, tint, INK, TRIM, STEEL, SILVER, AMBER,
                       FROST, METAL, GLASS, PAINT, HEAD, TAIL, RUBBER, RED)

# Cab and axle stations use the same measurements as coachwork.PLANS.
FLEET = {
    "hatch":  ("rally",     (.308,.226,.089,.056,.229,.185,-.439,-.342,.063,.255,.376)),
    "van":    ("trail",     (.333,.195,.074,.067,.224,.197,-.063,-.055,.163,.312,.408)),
    "reefer": ("trail",     (.332,.185,.067,.069,.190,.166, .068, .081,.228,.354,.367)),
    "truck":  ("trail",     (.335,.174,.062,.059,.188,.164, .099, .107,.244,.374,.350)),
    "pickup": ("trail",     (.324,.219,.089,.084,.245,.226,-.083,-.069,.112,.254,.404)),
    "coupe":  ("speedster", (.309,.218,.083,.046,.184,.145,-.215,-.136,.050,.185,.305)),
    "sedan":  ("comet",     (.315,.206,.078,.051,.202,.171,-.314,-.179,.068,.246,.326)),
    "wagon":  ("woody",     (.314,.212,.081,.058,.221,.190,-.446,-.402,.066,.224,.369)),
}

class Fleet(Coach):
    def __init__(self,kind,index,paint,accent):
        self.kind=kind
        self.accent=accent
        key,plan=FLEET[kind]
        super().__init__(key,index,plan,paint)

    def equipment(self):
        b,w,h=self.body,self.w,self.h
        # Put the courier insignia on the curved door skin instead of
        # floating a flat label over the waist. Tier zero has a repair strip.
        for s in (-1,1):
            if self.kind not in ("sedan","wagon","coupe"):
                x0=max(-.135,self.back+.04)
                for i in range(3):
                    x=x0+i*.022
                    b.surface([[self.flank(x+u+.022*v,.34+v*.30,s,.002) for u in [0,.013]]
                               for v in span(0,1,6)],self.accent,PAINT,(0,s,0))
            if self.tier==0:
                b.bead([self.flank(x,.26,s,.001) for x in span(-.177,.179,12)],.004,STEEL)
            if self.tier==2:
                b.bead([self.flank(x,.81,s,.001) for x in span(-.40,.40,24)],.0021,self.piping,METAL)
        if self.kind=="coupe":
            super().equipment()
            for s in (-1,1):
                b.bead([self.deck(x,.162*s) for x in span(.22,.475,10)],.006,self.accent,PAINT)
        elif self.kind=="sedan":
            b.pad(-.407,0,h+.011,.119,.30,.013,self.paint,PAINT)
            b.bead([(-.462,y,h+.015-.007*(y/.15)**2) for y in span(-.15,.15,12)],.004,self.trim,METAL)
            for s in (-1,1):
                b.bead([self.flank(x,.47,s,.002) for x in span(-.201,.202,14)],.0021,self.trim,METAL)
        elif self.kind=="wagon":
            for s in (-1,1):
                b.surface([[self.flank(x,u,s,.002) for u in [.52,.68,.82]]
                           for x in span(-.209,.204,20)],lambda i,j:("78422d","b77443","d69454")[i],PAINT,(0,s,0))
                for u in (.52,.82):
                    b.bead([self.flank(x,u,s,.003) for x in span(-.21,.205,20)],.0034,self.trim,METAL)
            for x in (-.334,-.021):
                for s in (-1,1):b.pad(x,s*.122,self.roof+.007,.043,.028,.031,TRIM)
                b.bead([(x,y,self.roof+.023) for y in [-.146,.146]],.0056,SILVER,METAL)
            for i in (-1,1):
                b.pad(-.176,i*.099,self.roof+.031,.408,.016,.012,"965732")
        elif self.kind=="hatch":
            z=self.roof+.012
            b.pad(-.123,0,z,.203,.205,.029,TRIM)
            b.pad(-.123,0,z+.029,.159,.182,.052,self.accent,PAINT,.014,.52)
            for s in (-1,1):
                for i in range(3):
                    b.pad(-.154+i*.033,s*.09,z+.028,.019,.007,.021,self.paint,PAINT,.007)
            b.pad(-.377,0,self.roof-.009,.071,w*1.51,.018,self.paint,PAINT)
        elif self.kind=="pickup":
            self.bed()
        else:
            self.box_body()

    def bed(self):
        b,w,h=self.body,self.w,self.h
        b.pad(-.290,0,h+.006,.395,w*1.62,.024,INK)
        for j in range(-5,6):b.pad(-.290,j*.029,h+.020,.362,.016,.009,TRIM)
        for s in (-1,1):
            b.pad(-.286,s*w*.839,h+.029,.41,.038,.088,self.paint,PAINT)
            b.pad(-.286,s*w*.837,h+.074,.411,.042,.012,TRIM)
            b.bead([(-.228,s*.161,h+.073),(-.178,s*.161,h+.149),
                    (-.139,s*.161,h+.149),(-.119,s*.161,h+.07)],.011,self.trim,METAL,10)
        b.bead([(-.139,y,h+.149) for y in [-.161,.161]],.011,self.trim,METAL,10)
        b.pad(-.478,0,h+.026,.037,w*1.59,.088,self.paint,PAINT)
        b.pad(-.498,0,h+.035,.009,.094,.025,INK)
        b.pad(-.504,0,h+.039,.005,.072,.009,SILVER,METAL)
        for j in range(1+self.arc):
            y=.136*j-.068*self.arc
            b.pad(-.343,y,h+.069,.159,.122,.081,"814628")
            for i in range(3):b.pad(-.343,y,h+.037+.031*i,.167,.13,.022,"d0924c")
            for row in range(2):
                for i in range(3):
                    b.pad(-.391+i*.047,y+.049*(row-.5),h+.112,.046,.047,.046,
                          "e59642" if (row+i)%2 else "a6bc5a",rounding=.9)

    def box_body(self):
        b,w,h=self.body,self.w,self.h
        van=self.kind=="van"
        kitchen=self.kind=="truck"
        left,right=-.492,self.back-.021
        center=(left+right)/2
        length=right-left
        top=.414 if van else .488 if kitchen else .467
        depth=w*(.94 if van else 1.045)
        # Rounded corners stay tight to the cab. Keep the compartment clear
        # of both rear wheel arches and wrap a separate sill around its base.
        shell=self.paint if van else self.accent
        b.pad(center,0,h-.005,length,depth*2,.037,TRIM)
        # The pad helper tapers at both ends. A continuous extrusion keeps
        # the flat field aligned with the door gaskets and latches.
        perimeter=[(-1,-.90),(-.94,-1),(.94,-1),(1,-.9),(1,.9),(.94,1),(-.94,1),(-1,.9)]
        rows=[[(center+u*length*.5*q,v*depth*q,z) for u,v in perimeter]
              for z,q in [(h,.97),(h+.019,1),(top-.014,1),(top,.965)]]
        b.surface(rows,shell,PAINT,loop=True)
        b.face(rows[-1],shell,PAINT)
        for z in (h+.028,top-.012):
            b.bead([(center+u*length*.50,v*depth,z) for u,v in perimeter+[perimeter[0]]],.004,self.trim,METAL)
        for s in (-1,1):
            y=s*depth
            b.pad(center,y,h+.052,length*.94,.009,.033,self.paint if not van else self.accent,PAINT)
            for x in (left+.036,right-.036):
                b.pad(x,y,top-.037,.022,.013,.011,AMBER,HEAD)
            if kitchen and s==-1:self.service_window(center,y,top)
            elif van:
                b.pad(center,y,.317,length*.824,.009,.144,self.dark)
                b.pad(center,y+s*.005,.317,length*.798,.009,.134,self.paint,PAINT)
                b.pad(center,y+s*.011,.353,length*.72,.007,.048,"31485e",GLASS)
                b.pad(right-.076,y+s*.012,.288,.038,.013,.011,self.trim,METAL)
                b.pad(center-.043,y+s*.012,.303,.257,.008,.008,self.trim,METAL)
            else:
                for i in range(7):
                    b.pad(center+length*(i-3)*.126,y,.345,.007,.008,.142,tint(shell,.855))
                if kitchen:
                    for i in range(5):
                        b.pad(center,y+.005,.34+i*.018,.235,.012,.008,TRIM)
                else:
                    # A raised snowflake emblem on each insulated panel.
                    b.pad(center,y+s*.006,.354,.15,.012,.123,self.paint,PAINT)
                    for i in range(6):
                        a=tau*i/6
                        b.bead([(center+u*cos(a),y+s*.014,.354+u*sin(a)) for u in (0,.046)],.0034,FROST)
                        for d in [-1,1]:
                            b.bead([(center+.025*cos(a),y+s*.014,.354+.025*sin(a)),
                                    (center+.025*cos(a)+.016*cos(a+d*.88),y+s*.014,.354+.025*sin(a)+.016*sin(a+d*.88))],.002,FROST)
            mid=(top+h)*.5
            b.pad(left,s*depth*.439,mid,.017,depth*.85,top-h-.028,TRIM)
            b.pad(left-.009,s*depth*.439,mid,.012,depth*.813,top-h-.038,shell,PAINT)
            b.pad(left-.017,s*.026,mid,.009,.009,top-h-.048,self.trim,METAL)
            for z in (h+.061,top-.063):
                b.pad(left-.018,s*depth*.813,z,.014,.039,.015,STEEL,METAL)
            b.pad(left-.026,s*.041,mid-.023,.009,.044,.009,INK)
            b.pad(left-.018,s*depth*.912,mid,.02,.019,.069,RED,TAIL)
        if not van:
            # Condenser housing with intake slots and return louvers.
            x=right-.07
            b.pad(x,0,top+.021,.148,.246,.051,SILVER,METAL,rounding=.45)
            for i in range(9):b.pad(x+.074,(i-4)*.021,top+.02,.009,.011,.028,TRIM)
            for s in (-1,1):
                for i in range(6):b.pad(x+(i-2.5)*.016,s*.052,top+.047,.009,.071,.005,STEEL)
        else:
            for s in [-1,1]:
                b.bead([(x,s*depth*.69,z) for x,z in ((-.45,top),(-.433,top+.016),(-.124,top+.016),(-.112,top))],.005,TRIM)

    def service_window(self,x,y,top):
        b=self.body
        b.pad(x,y,.361,.458,.021,.177,TRIM)
        b.pad(x,y-.012,.361,.439,.009,.161,"293d4c",GLASS)
        for u in (-.21,-.105,.105,.21):
            b.pad(x+u,y-.02,.361,.008,.012,.158,SILVER,METAL)
        for i in range(9):
            b.pad(x+(i-4)*.054,y-.064,top-.035,.054,.136,.015,self.paint if i%2==0 else FROST,PAINT)
            b.pad(x+(i-4)*.054,y-.129,top-.047,.054,.011,.024,self.paint if i%2==0 else FROST)
        b.pad(x,y-.049,.277,.484,.116,.016,self.trim,METAL)
        for u in [-.202,.202]:
            b.bead([(x+u,y-.015,.389),(x+u,y-.116,top-.041)],.004,STEEL,METAL)
            b.bead([(x+u,y-.015,.212),(x+u,y-.092,.274)],.004,STEEL,METAL)
        for i,c in enumerate((RED,AMBER,SILVER)):
            u=x-.171+i*.024
            b.pad(u,y-.047,.307,.018,.018,.042,c)
            b.pad(u,y-.047,.332,.009,.009,.012,FROST)

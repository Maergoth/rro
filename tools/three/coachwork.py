"""Original motor bodies for the personal garage. Bake in operations.py.

Dimensions are fractions of overall length, nose +X, Z up. Each curved
patch shares normals internally. Split at a crease or a change of finish.
The body and four wheels each stay one material and one draw surface.
"""
from math import sin, cos, pi, tau, exp
from mathutils import Vector

# axle half-span, half width, wheel radius, sill, belt, front lip height,
# rear glass foot, back and front of roof, windscreen foot, crown
PLANS = {
    "mini":      (.318,.249,.096,.054,.252,.205,-.445,-.371,.105,.286,.430),
    "woody":     (.316,.191,.071,.048,.199,.174,-.461,-.407,.066,.219,.316),
    "trail":     (.319,.219,.095,.079,.262,.231,-.459,-.399,.081,.223,.397),
    "tailfin":   (.314,.186,.068,.041,.173,.160,-.318,-.173,.046,.167,.276),
    "comet":     (.323,.206,.078,.046,.195,.143,-.425,-.184,.090,.281,.308),
    "muscle":    (.298,.205,.078,.046,.200,.177,-.352,-.170,.017,.158,.299),
    "tuner":     (.301,.208,.080,.038,.189,.148,-.323,-.155,.044,.197,.292),
    "rally":     (.313,.222,.086,.050,.219,.172,-.428,-.319,.051,.234,.347),
    "speedster": (.308,.222,.084,.040,.191,.151,-.232,-.156,.044,.179,.304),
    "gt":        (.303,.204,.078,.041,.190,.143,-.364,-.175,.005,.168,.288),
    "wedge":     (.311,.224,.083,.033,.181,.118,-.329,-.148,.069,.238,.264),
    "hyper":     (.324,.222,.082,.032,.180,.108,-.356,-.135,.089,.246,.250)
}
PAINTS={
    "wedge":["c63f32","629197","f9b522","a742c3","e32838","22cbbc"],
    "gt":["325d79","a5574d","276c59","94203b","17426c","eee2cb"],
    "speedster":["b4644c","52a39a","ed5351","3987ae","ffc555","113c36"],
    "muscle":["a05533","526171","ec6324","2e60a4","1b2131","a52139"],
    "hyper":["784f93","ae3d41","eb451d","55bcff","1a2237","8ad427"],
    "rally":["597076","af4a34","3357c6","ffba22","eeede3","1f3357"],
    "tuner":["557783","97568b","2db9ad","c2425d","6537af","fd6746"],
    "comet":["a6b7ba","41685c","2265ad","e9e7ee","29263a","ce8998"],
    "mini":["cf8951","82a177","dc3e38","ffd44b","55c2b6","fc8151"],
    "woody":["a94c42","477686","22877a","f6c65a","324348","d6ede8"],
    "trail":["737557","897265","f29627","385138","2d3846","d9c9a1"],
    "tailfin":["76869f","a7544a","3fbaba","d3455b","942c43","3c4aa5"]}

MATTE, PAINT, GLASS, METAL, HEAD, TAIL, RUBBER = range(7)
INK, TRIM, STEEL, SILVER = "111827","303849","718295","cad9df"
FROST, RED, AMBER = "e8fbff","ff2738","ff9f29"
UP=(0,0,1)

def span(a,b,n):
    return [a+(b-a)*i/n for i in range(n+1)]

def mix(a,b,t):
    return a+(b-a)*t

def tint(h,level):
    return bytes(min(255,round(c*level)) for c in bytes.fromhex(h)).hex()

def ramp(x):
    u=max(0,min(x,1))
    return u*u*(3-2*u)

class Panel:
    def __init__(self):
        self.vertices,self.faces,self.colors=[],[],[]

    def surface(self,rows,color,finish=MATTE,out=None,loop=False):
        n=len(rows[0])
        base=len(self.vertices)
        for j,row in enumerate(rows):
            for i,v in enumerate(row):
                rgb=color(i,j) if callable(color) else color
                self.vertices.append(v)
                self.colors.append((*bytes.fromhex(rgb),finish))
        reverse=False
        if out is not None:
            a=Vector(rows[0][0])
            reverse=(Vector(rows[0][1])-a).cross(Vector(rows[1][0])-a).dot(Vector(out))<0
        for j in range(len(rows)-1):
            for i in range(n if loop else n-1):
                k=base+j*n
                a,b=k+i,k+(i+1)%n
                q=(a,b,b+n,a+n)
                self.faces.append(q[::-1] if reverse else q)

    def face(self,points,color,finish=MATTE,out=None):
        # Convex face. Duplicate its rim so it doesn't soften a rolled edge.
        n=len(self.vertices)
        self.vertices.extend(points)
        self.colors.extend([(*bytes.fromhex(color),finish)]*len(points))
        ids=tuple(range(n,n+len(points)))
        a=Vector(points[0])
        if out and (Vector(points[1])-a).cross(Vector(points[2])-a).dot(Vector(out))<0:
            ids=ids[::-1]
        self.faces.append(ids)

    def bead(self,pts,r,color,finish=MATTE,sides=5):
        # One continuous extrusion; follow the bend without overlapping caps.
        rings=[]
        hint=Vector((0,1,0))
        for i,p in enumerate(pts):
            d=(Vector(pts[min(i+1,len(pts)-1)])-Vector(pts[max(i-1,0)])).normalized()
            if abs(hint.dot(d))>.985:hint=d.orthogonal().normalized()
            u=d.cross(hint).normalized()
            hint=u.cross(d)
            rings.append([tuple(Vector(p)+r*(hint*cos(j*tau/sides)+u*sin(j*tau/sides))) for j in range(sides)])
        self.surface(rings,color,finish,loop=True)
        self.face(rings[0][::-1],color,finish)
        self.face(rings[-1],color,finish)

    def pad(self,x,y,z,w,d,h,color,finish=MATTE,shear=0,rounding=.18):
        rows=[]
        for t,scale in [(-1,.82),(-.66,1),(.56,1),(1,.81)]:
            a,b=w*scale/2,d*scale/2
            c=min(a,b)*rounding
            rows.append([(x+u+t*shear,y+v,z+t*h/2) for u,v in
                [(-a+c,-b),(a-c,-b),(a,-b+c),(a,b-c),(a-c,b),(-a+c,b),(-a,b-c),(-a,-b+c)]])
        self.surface(rows,color,finish,loop=True)
        self.face(rows[0][::-1],color,finish)
        self.face(rows[-1],color,finish)

    def lathe(self,center,axis,steps,profile,color,finish=MATTE,cap=False):
        # Radius/depth profile. The front face points along the axle.
        a=Vector(axis)
        u=Vector((0,0,1))
        v=a.cross(u)
        circle=[u*cos(t)+v*sin(t) for t in span(0,tau,steps)[:-1]]
        rows=[[tuple(Vector(center)+a*d+p*r) for p in circle] for r,d in profile]
        self.surface(rows,color,finish,loop=True)
        if cap:self.face(rows[-1],color,finish,axis)

class Coach:
    def __init__(self,key,index,plan=None,paint=None):
        self.key=key
        self.tier,self.arc=divmod(index,2)
        (self.ax,self.w,self.r,self.base,self.h,self.nose,self.back,self.c,self.a,self.front,self.roof)=plan or PLANS[key]
        self.race=key in ("hyper","wedge")
        self.retro=key in ("tailfin","woody","mini","speedster")
        self.tall=key in ("trail","woody","rally","mini")
        self.paint=paint or PAINTS[key][index]
        self.dark=tint(self.paint,.62)
        self.trim=(STEEL,"c2ced2","ffdfab" if self.retro else "d6dce7")[self.tier]
        self.piping=("b1c5d0","e7eee4","ffb537","f1f6eb","dfb66e","ffd966")[index]
        if key=="hyper":self.piping="d2ff55" if index!=5 else "f2fcd4"
        self.body=Panel()
        self.parts={"body":self.body}
        self.pivots={"body":(0,0,0)}
        self.hull()
        self.cabin()
        self.aprons()
        self.equipment()
        for side in (-1,1):
            for j,x in enumerate((-self.ax,self.ax)):
                self.wheel(x,side,"wheel"+str(2*j+int(side>0)))

    def width(self,x):
        swell=exp(-((abs(x)-self.ax)/.116)**2)
        return self.w*(.963+.044*swell-.109*ramp((abs(x)-.392)/.111))

    def belt(self,x):
        return self.h+.007*ramp(-x/.32)-.016*ramp((-x-.41)/.085)-(self.h-self.nose)*ramp((x-.15)/.345)

    def shoulder(self,x):
        f=exp(-((abs(x)-self.ax)/.103)**2)
        # Keep the fender crown above the arch even on the low, raked noses.
        return self.belt(x)+(.013 if self.tall else .049 if self.race else .018)*f

    def flank(self,x,t,s,offset=0):
        # A rolled sill, a concave door skin and a high, sharp character line.
        y=self.width(x)*(.943+.045*ramp(t/.22)-.019*ramp((t-.22)/.27)+.031*ramp((t-.47)/.31)-.074*ramp((t-.83)/.17))
        return (x,s*(y+offset),mix(self.base,self.shoulder(x),t))

    def deck(self,x,t):
        # On the low noses, roll up to the crown before the inner liner.
        # A narrow bonnet fold otherwise cuts through the wheel well.
        roll=ramp((abs(t)-.42)/.32) if self.race and x>0 else ramp((abs(t)-.45)/.45)
        z=mix(self.belt(x)+.003,self.shoulder(x),roll)
        return (x,t*self.width(x)*.926,z+.003*(1-t*t))

    def hull(self):
        b,w,r,h,sill=self.body,self.w,self.r,self.h,self.base
        arch=r*1.075
        angles=span(pi,0,16)
        xs=[-.495,-.478,-.45,-.428,-.16,-.095,0,.12,.164,.429,.451,.478,.495]
        xs=[x for x in xs if abs(abs(x)-self.ax)>arch+.001]
        for ax in (-self.ax,self.ax):xs.extend(ax+arch*cos(a) for a in angles)
        for ax in (-self.ax,self.ax):xs.extend((ax-arch-.001,ax+arch+.001))
        xs.sort()
        self.bonnet=[x for x in xs if self.front+.035<x<.465]
        def arch_floor(x):
            d=abs(abs(x)-self.ax)
            if d>arch+1e-6:return 0
            top=r+(max(0,arch*arch-d*d))**.5
            return (top-sill)/(self.shoulder(x)-sill)
        # Leave the front and rear wheelhouses open through the skin.
        b.surface([[self.deck(x,t) for t in (-1,-.88,-.73,-.57,-.42,0,.42,.57,.73,.88,1)] for x in xs],self.paint,PAINT,UP)
        for s in (-1,1):
            side=(0,s,0)
            rows=[]
            for x in xs:
                low=arch_floor(x)
                rows.append([self.flank(x,mix(low,1,t),s) for t in (0,.09,.23,.48,.69,.80,.89,.955,1)])
            b.surface(rows,lambda i,j:tint(self.paint,.68+.32*ramp(arch_floor(xs[j])/.4+i/3)),PAINT,side)
            for ax in (-self.ax,self.ax):
                path=[(ax-arch,sill)]+[(ax+arch*cos(a),r+arch*sin(a)) for a in angles]+[(ax+arch,sill)]
                rim=[]
                for x,z in path:
                    d=Vector((x-ax,0,max(0,z-r))).normalized()
                    p=Vector(self.flank(x,(z-sill)/(self.shoulder(x)-sill),s))
                    rim.append([tuple(p+Vector(side)*off+d*rise) for off,rise in
                                [(w*.006,0),(.007,.002),(.006,.006),(-.001,.011)]])
                b.surface(rim,TRIM if self.key in ("trail","rally") else self.paint,PAINT,side)
                b.surface([[(x,s*w*.60,z),p[0]] for (x,z),p in zip(path,rim)],INK)
                b.face([(x,s*w*.60,z) for x,z in path],INK,out=side)
            # Painted drop sill with a thin polished kick plate.
            edge=self.ax-arch
            b.pad(0,s*w*.946,sill+.007,2*edge,.034,.023,TRIM if not self.retro else self.trim,METAL)
            b.bead([(-edge,s*w*.996,sill+.011),(-.10,s*w*.993,sill+.008),(edge,s*w*.998,sill+.01)],.0022,self.piping,METAL)
        b.pad(0,0,sill,.923,w*1.34,.021,INK)
        for s in (-1,1):
            x=.495*s
            z=self.shoulder(x)
            pts=[self.flank(x,t,-1) for t in (0,.23,.48,.8,.955,1)]
            pts+=[self.deck(x,t) for t in (-.73,0,.73)]
            pts+=[self.flank(x,t,1) for t in (1,.955,.8,.48,.23,0)]
            # Fan from inside the fascia, keeping the corners slightly recessed.
            middle=(s*.504,0,mix(sill,z,.55))
            for a,c in zip(pts,pts[1:]+pts[:1]):b.face([a,c,middle],self.paint,PAINT,(s,0,0))

    def cabin(self):
        b,w,h,k=self.body,self.w,self.h,self.key
        rear,front=self.back,self.front
        rear_top,front_top=self.c,self.a
        roof=self.roof-.008*self.arc*(not self.tall)
        def side(t,u,s,off=0):
            # u measures height up the inclined A/C pillars.
            x=mix(mix(rear,front,t),mix(rear_top,front_top,t),u)
            z=mix(self.belt(x)-.003,roof-.009,u)+.009*sin(pi*t)*u
            y=mix(w*.87,w*(.774 if self.tall else .707),u)+.006*sin(pi*u)
            return (x,s*(y+off),z)
        def screen(front_end,u,t):
            x,y,z=side(front_end,u,t)
            return (x+(.024 if front_end else -.019)*(1-t*t),y,z+(.009*u+.002)*(1-t*t))
        across=span(-1,1,12)
        vertical=[0,.12,.31,.52,.8,.96,1]
        for f in ([1] if k=="speedster" else [0,1]):
            outward=(1 if f else -1,0,.2)
            b.surface([[screen(f,u,t) for t in across] for u in vertical],
                      lambda i,j:("111827","223647","324c62","243952","172738","142637","111622")[j],GLASS,outward)
            for u in (0,1):b.bead([screen(f,u,t) for t in across],.004,self.trim if self.retro else INK,METAL)
            if f==1:
                for s in (-1,1):
                    b.bead([screen(f,.12,t+s*.01) for t in span(.48*s,-.1*s,4)],.002,INK)
        if k!="speedster":
            def canopy(t,u):
                x,y,z=side(t,1,u)
                return (x+mix(-.019,.024,t)*(1-u*u),y,z+.011*(1-u*u))
            b.surface([[canopy(t,u) for u in across] for t in span(0,1,8)],
                      "eadfca" if self.retro and (self.arc or k=="mini") else self.paint,PAINT,UP)
        for s in (-1,1):
            out=(0,s,0)
            for f in ([1] if k=="speedster" else [0,1]):
                b.bead([side(f,u,s) for u in vertical],.006 if f else .011,self.trim if self.retro else self.paint,PAINT)
            short_cab=rear>-.1
            many=k in ("woody","trail","rally","comet") and not short_cab
            split=.54 if many else .34
            if k!="speedster":
                for u in (0,1):
                    b.bead([side(t,u,s) for t in span(0,1,12)],.005,self.trim if self.retro else self.paint,METAL if self.retro else PAINT)
                # Glazing and pillars are adjacent strips on the same curved panel.
                cuts=[(0,.065 if self.tall else .16,self.paint,PAINT)]
                if k in ("woody","trail") and not short_cab:cuts.append((.255,.279,INK,MATTE))
                cuts.extend([(split-.019,split+.019,INK,MATTE),(.975,1,self.paint,PAINT)])
                prev=0
                for lo,hi,col,finish in cuts:
                    if lo>prev:
                        def window(i,j):
                            return ("131a24","223246","2d455e","1c3044","152635","24384a","14222e")[j]
                        b.surface([[side(t,u,s) for t in span(prev,lo,6)] for u in vertical],window,GLASS,out)
                    b.surface([[side(t,u,s) for t in [lo,hi]] for u in vertical],col,finish,out)
                    prev=hi
                b.bead([side(t,.082,s,.002) for t in span(.047,.977,12)],.0023,self.trim,METAL)
            # Wrap handles, recessed door shuts and rocker return around the skin.
            start=rear+.018 if short_cab else -.18 if many else max(-.18,mix(rear,front,split))
            stop=min(.185,front-.021)
            joints=[start,stop]
            if many:joints.insert(1,mix(rear,front,split))
            for x in joints:
                path=[self.flank(x-.012*(1-t),t,s,.0009) for t in (.13,.22,.34,.48,.57,.70,.8,.89,.94,1)]
                b.bead(path,.0016,self.dark)
            for x in joints[:-1]:
                p=self.flank(x+.042,.762,s)
                b.pad(*p,.05,.009,.012,self.dark)
                b.pad(p[0],p[1]+s*.004,p[2]+.002,.04,.01,.007,self.trim,METAL)
            if self.race:
                b.face([self.flank(x,t,s,.007) for x,t in [(-.214,.22),(-.163,.26),(-.071,.78),(-.193,.79)]],INK,out=out)
                b.bead([self.flank(x,t,s,.011) for x,t in [(-.208,.19),(-.157,.25),(-.069,.79)]],.0032,self.piping,METAL)
            x=front-.058
            z=h+.025
            b.bead([(x+.018,s*w*.823,h+.01),(x,s*w*1.056,z)],.006,TRIM)
            b.pad(x,s*w*1.064,z+.006,.043,.054,.028,self.paint,PAINT,.006,.76)
            b.pad(x-.02,s*w*1.073,z+.005,.009,.042,.021,INK,MATTE,.003,.72)
            b.pad(x-.025,s*w*1.073,z+.005,.003,.036,.016,"81b0c2",GLASS,.002,.8)

    def wheel(self,x,s,key):
        wheel=Panel()
        self.parts[key]=wheel
        r=self.r
        y=s*(self.w-.30*r)
        self.pivots[key]=(x,y,r)
        axle=(0,s,0)
        rim=(.57 if self.key=="trail" else .62 if self.retro else .70)+self.tier*.021
        def turn(profile,color,finish=METAL,cap=False,steps=28):
            wheel.lathe((x,y,r),axle,steps,[(u*r,v*r) for u,v in profile],color,finish,cap)
        turn([(.82,-.34),(.959,-.316),(1,-.238),(1,.226),(.978,.292),(.916,.337),(.83,.365),(rim,.349)],"222435",RUBBER)
        turn([(.82,-.34),(.80,-.345)],INK,MATTE,True)
        turn([(.93,.335),(.925,.347),(.91,.35)],"39394a",RUBBER)
        if self.key=="tailfin":turn([(.87,.359),(.77,.37),(rim,.361)],"f2ead7",RUBBER)
        alloy=self.trim if self.tier<2 or self.retro else ("cc9661" if self.arc else "a1b3c2")
        turn([(rim+.012,.351),(rim,.371),(rim-.045,.378),(rim-.069,.349)],alloy)
        turn([(rim-.069,.349),(rim-.04,.17)],INK,MATTE,True)
        turn([(rim-.12,.192),(rim-.16,.219),(.25,.219)],STEEL,cap=True)
        turn([(.26,.222),(.225,.34),(.152,.391)],TRIM,cap=True,steps=14)
        turn([(.12,.393),(.088,.413)],alloy,cap=True,steps=12)
        n=(5,6,7)[self.tier] if not self.retro else (8,10,12)[self.tier]
        def spoke(a,d,u,v):
            return (x+r*(u*cos(a)-v*sin(a)),y+s*d*r,r+r*(u*sin(a)+v*cos(a)))
        for j in range(n):
            a=tau*j/n
            bend=.095 if self.arc else -.041
            wheel.surface([[spoke(a,d-abs(v)*.43,u,v+offset) for v in (-width,0,width)]
                           for u,d,width,offset in [(.13,.371,.067,0),(.37,.32,.074,bend*.27),(rim-.046,.368,.052,bend)]],
                          alloy,METAL,axle)
        if self.retro:turn([(.49,.376),(.43,.402),(.28,.463),(.115,.48)],alloy,cap=True,steps=20)
        for a in span(0,tau,5)[:-1]:
            wheel.lathe(spoke(a,.391,.181 if not self.retro else .53,0),axle,6,[(.024*r,0),(.021*r,r*.019)],SILVER,METAL,True)

    def aprons(self):
        b,w,k=self.body,self.w,self.key
        low=self.base
        z=self.nose
        # Set the radiator into a rolled bezel. Side intakes echo the shape
        # of the light above them without using a full-width bumper block.
        def inlet(x,y,z,width,height,lip,skew=0):
            sign=1 if x>0 else -1
            rows=[]
            for depth,scale in [(0,1),(.007,.947),(.005,.826)]:
                row=[]
                for u,v in [(-.84,-1),(.84,-1),(1,-.58),(1,.65),(.84,1),(-.84,1),(-1,.65),(-1,-.58)]:
                    row.append((x+sign*depth,y+scale*(u*width+.5*v*skew),z+height*scale*v))
                rows.append(row)
            b.surface(rows,lip,METAL,(sign,0,0),True)
            b.face(rows[-1],INK,out=(sign,0,0))
        club=k in ("muscle","tailfin","trail")
        compact=k in ("mini","speedster")
        mid=low+(z-low)*(.56 if club else .41)
        grille=.45 if club else .52 if compact else .42
        if k=="comet":mid=low+.019
        rh=(z-low)*(.17 if k=="comet" else .264)
        inlet(.504,0,mid,w*grille,rh,self.trim if self.retro else TRIM)
        for j in (-1,0,1):
            b.bead([(.511,v*w*grille,mid+j*rh*.42) for v in (-.8,.8)],.0018,STEEL if self.retro or club else TRIM,METAL)
        b.pad(.478,0,low,.071,w*1.77,.017,TRIM if not self.retro else self.trim,METAL,0,.61)
        b.pad(-.48,0,low+.009,.063,w*1.74,.033,TRIM if not self.retro else self.trim,METAL,0,.47)
        rear=self.belt(-.495)
        inlet(-.504,0,rear-.039,w*.79,.027,TRIM)
        # Enamel rear plate with two studs and a pressed keyline.
        plate_z=mix(low,rear,.301)
        b.pad(-.507,0,plate_z,.008,.111,.036,INK)
        b.pad(-.512,0,plate_z,.004,.099,.027,"ffdf96")
        for j in range(6):
            b.pad(-.515,(j-2.5)*.012,plate_z,.003,.006,.013,TRIM)
        for s in (-1,1):
            if self.retro or k in ("muscle","trail"):
                twin=k in ("tailfin","muscle")
                size=min(.026,w*.126) if not twin else .018
                for i in range(2 if twin else 1):
                    pos=(.492,s*w*(.742-i*.195 if twin else .656),z-size-.012)
                    b.lathe(pos,(1,0,0),18,[(size*1.18,0),(size*1.11,.015),(size*.94,.019),(size*.89,.014)],self.trim,METAL)
                    b.lathe(pos,(1,0,0),18,[(size*.89,.014),(size*.74,.019),(size*.38,.021)],"ffefcf",HEAD,True)
                b.bead([(.501,s*w*t,low+.023) for t in (.592,.78)],.005,AMBER,HEAD)
            else:
                y=s*w*.637
                inlet(.499,y,mix(low,z,.344),w*.153,(z-low)*.229,TRIM,.015*s)
                # Blades sweep around the corner, returning up onto the hood.
                hp=[(.506,s*w*.365,z-.018),(.505,s*w*.572,z-.016),(.498,s*w*.77,z-.011),
                    (.476,s*w*.829,self.shoulder(.476)+.001),(.433,s*w*.868,self.shoulder(.433)+.001)]
                b.bead(hp,.011,INK,MATTE,7)
                b.bead([(x+.009*smooth,y,v+.008*(1-smooth)+.004) for (x,y,v),smooth in zip(hp,[1,1,1,0,0])],.0035,FROST,HEAD)
                for u in (.51,.603,.696):
                    b.bead([(.514,s*w*u,z-.021),(.514,s*w*(u+.055),z-.021)],.004,"b0eeff",HEAD)
            if k in ("tailfin","tuner","gt"):
                for j in (0,1):
                    b.lathe((-.512,s*w*(.4+j*.208),rear-.039),(-1,0,0),16,[(.017,0),(.016,.005),(.011,.006)],RED,TAIL,True)
            else:
                for j in (0,1):
                    path=[(-.513,s*w*u,rear-.036-j*.012+.009*ramp(u)) for u in (.21,.54,.745)]
                    b.bead(path,.0045,RED,TAIL)
            if k!="comet":
                pos=(-.492,s*w*.625,low+.013)
                b.lathe(pos,(-1,0,0),12,[(.016,0),(.016,.026),(.012,.027)],self.trim,METAL)
                b.lathe(pos,(-1,0,0),12,[(.012,.026),(.011,.022)],INK,MATTE,True)
            # Twin bonnet folds.
            fold=([self.deck(x,s*.57) for x in self.bonnet] if self.race else
                  [self.deck(x,s*(.54+.11*i/8)) for i,x in enumerate(span(min(self.front+.04,.334),.463,8))])
            b.bead(fold,.0016,self.dark,PAINT)
        b.face([(.514,y,mid+dz) for y,dz in [(0,-.009),(.017,.007),(0,.003),(-.017,.007)]],SILVER,METAL,(1,0,0))

    def equipment(self):
        b,k,w,h=self.body,self.key,self.w,self.h
        if k=="speedster":
            b.pad(-.045,0,h+.014,.34,.346,.035,"352731",rounding=.65)
            for s in (-1,1):
                y=.081*s
                b.pad(-.137,y,h+.064,.046,.124,.112,"a35638",shear=-.018,rounding=.67)
                b.pad(-.122,y,h+.066,.036,.084,.094,"dc915a",shear=-.018)
                b.pad(-.161,y,h+.125,.038,.079,.044,"b36c44",rounding=.71)
                b.bead([(-.197,y+.055*cos(a),h+.068+.066*sin(a)) for a in span(0,pi,12)],.009,SILVER,METAL)
                b.bead([(-.198,y+s*u,h+v) for u,v in ((.055,.068),(.061,.008))],.009,SILVER,METAL)
                b.bead([(-.198,y-s*u,h+v) for u,v in ((.055,.068),(.061,.008))],.009,SILVER,METAL)
            b.pad(.091,0,h+.028,.069,.328,.057,TRIM)
            b.bead([(.038-.021*sin(a),-.079+.042*cos(a),h+.046+.033*sin(a)) for a in span(0,tau,16)],.005,"9e623e")
        if k=="tailfin":
            for s in (-1,1):
                b.surface([[(x,s*(self.width(x)*.89+d),self.shoulder(x)+height*v) for d,v in
                            [(-.025,-.12),(-.006,.97),(.003,1),(.016,-.3)]]
                           for x,height in [(-.499,.058),(-.437,.055),(-.353,.032),(-.213,.004)]],self.paint,PAINT,UP)
                b.lathe((-.5,s*w*.787,.199),(-1,0,0),16,[(.016,0),(.015,.012),(.006,.018)],RED,TAIL,True)
                b.bead([self.flank(x,.78,s,.003) for x in span(-.487,.474,32)],.003,self.trim,METAL)
        if k=="woody":
            for s in (-1,1):
                xs=span(-.404,.2,24)
                b.surface([[self.flank(x,t,s,.002) for x in xs] for t in (.77,.80,.85,.9,.93)],
                          lambda i,j:("9b532e","af6337","c07c46","a35b34","c27742")[j],out=(0,s,0))
                for t in (.77,.93):b.bead([self.flank(x,t,s,.004) for x in xs],.003,"ffd58c")
        if k in ("mini","woody","trail"):
            top=self.roof
            for x in (self.c+.084,self.a-.059):
                for s in (-1,1):b.pad(x,s*w*.59,top+.003,.036,.021,.035,INK)
                b.bead([(x,y,top+.022) for y in (-w*.77,w*.77)],.007,STEEL,METAL)
            if k=="woody":
                for j in range(1+self.arc):
                    y=.065*j-.04
                    b.surface([[(x,y+.056*cos(t)*sin(pi*u)**.5,top+.043+.012*sin(t)+.029*(2*u-1)**6)
                                for t in span(0,tau,12)[:-1]] for u in span(.004,.996,20)
                               for x in [-.49+u*.711]],self.piping if j else self.paint,PAINT,loop=True)
                    b.bead([(x,y,top+.055+.029*(2*u-1)**6) for u in span(.01,.99,19) for x in [-.49+u*.711]],.003,SILVER)
            elif k=="trail":
                # Hard cargo basket and a rear-mounted spare.
                b.pad(-.15,0,top+.035,.38,.303,.023,TRIM)
                for s in (-1,1):
                    for j in range(4):b.bead([(-.31+j*.106,s*.143,top+t) for t in (.039,.084)],.005,TRIM)
                    b.bead([(-.336,s*.141,top+.081),(.031,s*.141,top+.081)],.006,STEEL,METAL)
                b.pad(-.142,0,top+.076,.295,.22,.073,"735940",rounding=.42)
                for j in (-.22,-.066):b.pad(j,0,top+.079,.016,.225,.077,INK)
                pos=(-.489,0,.238)
                b.lathe(pos,(-1,0,0),24,[(.089,0),(.094,.011),(.094,.053),(.083,.06),(.052,.061)],TRIM,RUBBER,True)
                b.lathe(pos,(-1,0,0),16,[(.05,.06),(.047,.063),(.029,.068)],STEEL,METAL,True)
            else:
                b.pad(-.104,0,top+.064,.297,.253,.078,"b56837",rounding=.39)
                for x in (-.203,-.012):
                    b.pad(x,0,top+.065,.017,.255,.081,"62342c")
                    for s in (-1,1):b.pad(x,s*.128,top+.067,.023,.008,.021,"f3c075",METAL)
        if k=="muscle":
            b.pad(.275,0,.208,.155,.115,.027,self.dark,PAINT,.016)
            b.pad(.364,0,.208,.009,.097,.016,INK)
        if k in ("muscle","rally","wedge","tuner","hyper") and (self.arc or k=="muscle"):
            for s in (-1,1):
                for a,d,c in ((.167,.301,INK if self.arc else self.trim),(.324,.349,self.piping)):
                    b.surface([[(x,y,z+.0017) for x,y,z in [self.deck(x,t*s) for t in (a,d)]]
                               for x in span(self.front+.025,.49,16)],c,PAINT,UP)
        if k=="rally":
            for x in [-.092,-.032,.032,.092]:
                b.lathe((.505,x,.118),(1,0,0),14,[(.026,0),(.025,.018),(.021,.022)],TRIM)
                b.lathe((.505,x,.118),(1,0,0),14,[(.021,.021),(.016,.025)],"ffd570",HEAD,True)
            # Bonded hatch lip. Follow the roof and C pillars, with a recessed
            # center brake strip under the trailing edge. No glass-mounted struts.
            def lip(t,x,dz):
                return (self.c-.019*(1-t*t)+x,t*w*.775,self.roof+.002-.011*t*t+dz)
            b.surface([[lip(t,x,dz) for x,dz in [(-.072,.002),(-.067,-.006),(-.008,-.016),
                        (.026,-.006),(.019,.003),(-.011,.007),(-.066,.008)]]
                       for t in span(-1,1,12)],self.paint,PAINT,loop=True)
            for t in (-1,1):
                b.pad(self.c-.025,w*.744*t,self.roof-.016,.092,.019,.024,self.dark,PAINT,-.004)
            b.bead([lip(t,-.069,-.004) for t in span(-.41,.41,8)],.003,RED,TAIL)
        if k in ("hyper","tuner") or (k=="wedge" and self.tier):
            height=self.h+.072+.01*self.tier
            for s in (-1,1):
                b.pad(-.416,s*w*.52,(h+height)/2,.029,.012,height-h,TRIM,MATTE,-.021)
                b.pad(-.44,s*w*.906,height,.094,.009,.037,self.paint,PAINT,-.013)
            b.surface([[(x,y,height+dz+.009*(y/w)**2) for x,dz in
                        [(-.483,.008),(-.469,-.004),(-.398,-.008),(-.396,0),(-.43,.004),(-.483,.014)]]
                       for y in span(-w*.907,w*.907,8)],TRIM,METAL,loop=True)
            b.bead([(-.483,y,height+.012+.009*(y/w)**2) for y in span(-w*.91,w*.91,8)],.0028,self.piping,METAL)
        if k in ("hyper","wedge","gt"):
            for j in range(6):
                x=-.373-j*.014
                b.pad(x,0,self.belt(x)+.008,.009,.217-j*.008,.009,TRIM,METAL)
        if k=="comet":
            b.bead([(.507,y,self.nose-.018) for y in (-w*.41,w*.41)],.003,"9ef7ff",HEAD)

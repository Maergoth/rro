"""Tailored modules in the Fine Contour bind pose. Run via wardrobe.py -- --tailoring-only."""
from math import pi, sin, cos, ceil
from pathlib import Path
import json
import bpy
from mathutils import Vector as V, Matrix
import studies as g

catalog = json.loads(Path("packages/game-data/core/tailoring.json").read_text(encoding="utf-8"))
pieces = {}
for field,items in catalog.items():
    for index,item in enumerate(items,1):
        name = 'cut_'+item['model']
        pieces[field+'-'+str(index)] = [name]+[name+s for s in dict(top=['_front'],legs=['_upper','_belt'],shoes=[])[field]]
        for code,value in zip('abcde',item['palette']):
            g.paint[name+'_'+code] = value
        g.paint[name+'_band'] = item['palette'][1]


def sample(profile,i,z,h=0):
    _,x,y,w,d=g.interp(profile,z)
    angle=i*pi/32
    return V((x+(w+h)*g.sp(sin(angle),.865),y+(d+h)*g.sp(cos(angle),.865),z))


class Pattern:
    """Wrap a strip between two outlines, subdividing at all girth changes."""
    def __init__(self,profile):
        self.profile=profile

    def mark(self,points,color,depth=.006,r=.00135,dash=False):
        trace=[]
        for (a,z),(b,h) in zip(points,points[1:]):
            n=max(1,ceil(max(abs(b-a)/.9,abs(h-z)/.02)))
            for j in range(n):
                trace.append(sample(self.profile,a+(b-a)*j/n,z+(h-z)*j/n,depth))
        trace.append(sample(self.profile,*points[-1],depth))
        if dash:
            for p,q in zip(trace,trace[1:]):
                n=max(1,round((q-p).length/.010))
                for j in range(n):
                    g.tube([p.lerp(q,j/n),p.lerp(q,(j+.61)/n)],r,color,4,False)
        else:
            g.tube(trace,r,color,5)

    def panel(self,outline,color,depth=.003):
        grid=[]
        for (z,a,b),(h,u,v) in zip(outline,outline[1:]):
            levels=[z]+[row[0] for row in self.profile if z<row[0]<h]+[h]
            for low,high in zip(levels,levels[1:]):
                steps=max(1,ceil(max(abs(u-a),abs(v-b))*(high-low)/(h-z)))
                for j in range(steps):
                    level=low+(high-low)*j/steps
                    t=(level-z)/(h-z)
                    grid.append((level,a+(u-a)*t,b+(v-b)*t))
        grid.append(outline[-1])
        n=max(1,ceil(max(abs(b-a) for z,a,b in grid)))
        pts=[sample(self.profile,a+(b-a)*i/n,z,depth) for z,a,b in grid for i in range(n+1)]
        faces=[]
        for j in range(len(grid)-1):
            for i in range(n):
                k=j*(n+1)+i
                f=[k,k+1,k+n+2,k+n+1]
                faces.append(f if grid[j][1]<grid[j][2] else f[::-1])
        g.mesh(pts,faces,color,True)

    def band(self,z,h,color,depth=.003,a=-32,b=32):
        self.panel([(z,a,b),(h,a,b)],color,depth)

    def snap(self,i,z,metal,dark,depth=.011,r=.0067):
        p=sample(self.profile,i,z,depth)
        g.orb(*p,r*1.18,r*.9,r*1.18,dark,8)
        g.orb(*sample(self.profile,i,z,depth+.002),r,r,r,metal,9)


def shirt(item,chest,part,upper,sleeve):
    mode=item['model']
    key='cut_'+mode
    cloth,dark,trim,light,metal=[key+'_'+c for c in 'abcde']
    vest=mode in ('pinstripe','oxblood')
    camp=mode in ('diner','bowling')
    knit=mode in ('breton','henley','rugby','regatta')
    stiff=mode in ('indigo','ranch','utility','flannel')
    wide=mode in ('varsity','utility','rugby','pit')
    volume=.015 if wide else .007 if stiff else .004 if camp else .001
    profile=[]
    for z,x,y,w,d in chest:
        amt=min(1,(z-1.062)/.037,max(0,(1.435-z)/.07))*volume
        profile.append((z,x,y,w+amt,d+amt*.72))
    pat=Pattern(profile)
    band,panel,stitch,snap=pat.band,pat.panel,pat.mark,pat.snap

    def pocket(s,flap=True):
        def q(points):
            return [(i*s,z) for i,z in points]
        panel([(1.202,3.64*s,4.83*s),(1.222,1.73*s,6.61*s),(1.32,1.73*s,6.61*s)],dark,.004)
        panel([(1.206,3.83*s,4.65*s),(1.224,1.85*s,6.49*s),(1.318,1.85*s,6.49*s)],light if stiff else cloth,.006)
        stitch(q([(2,1.307),(2,1.227),(4.19,1.211),(6.26,1.227),(6.26,1.307)]),trim,.008,.0012,True)
        if not flap:
            band(1.301,1.317,trim,.009,1.76*s,6.57*s)
            return
        for f,col,dep in [(0,dark,.010),(.004,cloth,.012)]:
            panel([(1.269+f,3.94*s,4.54*s),(1.281+f,1.58*s,6.81*s),
                   (1.32,1.58*s,6.81*s)],col,dep)
        stitch(q([(1.8,1.312),(1.8,1.288),(4.24,1.277),(6.61,1.288),(6.61,1.312)]),trim,.014,.00115,True)
        snap(s*4.16,1.294,metal,dark,.015,.0074)

    def placket(lo,hi,front):
        if mode=='breton':return
        if knit:lo=max(lo,1.318)
        if vest:hi=min(hi,1.305)
        if hi<=lo:return
        band(lo,hi,dark,.003,-.89,.89)
        band(lo,hi,light if mode in ('indigo','regatta') else cloth,.005,-.74,.74)
        if stiff:
            for s in (-1,1):
                stitch([(.64*s,lo),(.64*s,hi)],trim,.007,.0011,True)
        if mode=='pit':
            band(lo,hi,metal,.008,-.19,.19)
            if not front:g.box(*sample(profile,0,1.404,.012),.014,.009,.034,metal)
        else:
            for i in range(7):
                z=1.088+i*.055
                if lo<=z<hi:snap(0,z,metal,dark,.008,.0075 if mode=='indigo' else .0062)

    # All print panels are part of the surface itself. Exactly one layer
    # touches the bib seam. An apron replaces the centre panel.
    def yardage(a,b,low,high):
        heights={low,high}
        if mode in ('flannel','gingham'):
            heights.update(1.062+i*.024 for i in range(1,17) if low<1.062+i*.024<high)
        if mode in ('rugby','breton'):
            pitch=.086 if mode=='rugby' else .039
            for i in range(11):
                z=1.078+i*pitch
                heights.update(h for h in (z,z+pitch*.48) if low<h<high)
        heights=sorted(heights)
        for lo,hi in zip(heights,heights[1:]):
            z=(lo+hi)*.5
            if mode in ('flannel','gingham'):
                for j in range(a,b,2):
                    color=[trim if mode=='gingham' else cloth,light,dark][((j+32)//2)%2+int((z-1.062)/.024)%2]
                    band(lo,hi,color,0,j,j+2)
            else:
                color=cloth
                if mode in ('breton','rugby') and (z-1.078)%pitch < pitch*.48:
                    color=dark if mode=='breton' else trim
                band(lo,hi,color,0,a,b)

    g.begin(key)
    yardage(8,56,1.062,1.337)
    yardage(-32,32,1.337,1.465)
    placket(1.337,1.444,False)
    if mode in ('breton','henley','varsity','pit','silk'):
        band(1.432,1.451,dark,.004)
        band(1.451,1.464,trim if mode!='henley' else light,.004)
        if mode=='varsity':
            band(1.438,1.443,trim,.006)
        if mode=='silk':
            for s in [-1,1]:
                panel([(1.368,.45*s,2.9*s),(1.422,.15*s,1.18*s),(1.447,1.1*s,1.9*s)],trim,.013)
            snap(0,1.426,metal,dark,.018,.012)
    else:
        facing=trim if vest or mode in ('regatta','rugby','diner') else light if mode=='indigo' else dark
        if vest:
            panel([(1.337,-1.5,1.5),(1.411,-4.2,4.2),(1.46,-7,7)],trim,.006)
        for s in [-1,1]:
            tip=1.362 if not camp else 1.345
            panel([(tip,3.48*s,3.72*s),(1.406,.27*s,5.7*s),(1.438,1.24*s,6.5*s),
                   (1.46,2.4*s,8.5*s)],dark,.011)
            panel([(tip+.007,3.5*s,3.68*s),(1.407,.55*s,5.42*s),(1.438,1.32*s,6.3*s),
                   (1.46,2.4*s,8.4*s)],facing,.014)
            if stiff or camp:
                stitch([(s*.85,1.406),(s*3.55,tip+.013),(s*5.23,1.409),(s*6.2,1.439)],trim,.016,.0013,stiff)
        if vest:
            if mode=='oxblood':
                for s in (-1,1):
                    panel([(1.39,1.58*s,2.56*s),(1.404,.2*s,2.72*s),(1.427,1.5*s,2.55*s)],dark,.018)
                snap(0,1.407,cloth,dark,.021,.0125)
            else:
                panel([(1.337,-.86,.86),(1.398,-.42,.42),(1.421,-.95,.95)],dark,.017)
    for s in (-1,1):
        if stiff or mode=='pit':
            panel([(1.341,5*s,5.17*s),(1.378,2*s,11*s),(1.40,4.5*s,13*s),(1.437,6.8*s,13*s)],light,.0035)
            stitch([(2*s,1.378),(5*s,1.341),(11*s,1.378)],trim,.006,.0015,mode=='indigo')
            if mode=='utility':
                band(1.406,1.432,dark,.006,s*6,s*14)
                snap(s*7,1.418,metal,dark)
        if camp:
            band(1.337,1.386,trim,.004,s*3.4,s*6.1)
        if mode=='pit':band(1.337,1.362,trim,.007,s*4,s*13)
    if mode in ('indigo','utility','ranch'):
        panel([(1.31,31.9,32.1),(1.366,19,45),(1.414,17,47)],light,.003)
        stitch([(19,1.366),(32,1.31),(45,1.366)],trim,.006,.0016,True)
    if mode=='varsity':
        for h,col in [(1.063,dark),(1.074,trim),(1.085,dark)]:
            band(h,h+.011,col,.002,8,56)
    part(key,upper)

    g.begin(key+'_front')
    yardage(-8,8,1.062,1.337)
    placket(1.062,1.337,True)
    if stiff or mode=='gingham':
        pocket(1,stiff)
        if stiff:pocket(-1,True)
    if mode=='henley':
        for i in range(-7,8):
            stitch([(i,1.075),(i,1.301)],light,.001,.0006)
    if mode=='varsity':
        for h,col in [(1.063,dark),(1.074,trim),(1.085,dark)]:
            band(h,h+.011,col,.002,-8,8)
        for s in [-1,1]:
            stitch([(s*3.6,1.119),(s*7.3,1.171)],trim,.005,.007)
        for shift,col,rd in [(0,dark,.012),(.006,trim,.008)]:
            stitch([(2.6,1.25),(2.6,1.314),(4.8,1.314),(5.5,1.303),(5.5,1.292),
                    (4.6,1.282),(2.65,1.282),(4.5,1.282),(5.85,1.248)],col,.012+shift,rd)
    for s in (-1,1):
        if vest:
            if mode=='pinstripe':
                for i in range(2,8):stitch([(i*s,1.064),(i*s,1.336)],light,.002,.00095)
            if s==1:panel([(1.296,-.01,.01),(1.337,-1.5,1.5)],trim,.006)
            stitch([(1.9*s,1.158),(6*s,1.182)],dark,.005,.007)
            stitch([(1.9*s,1.165),(6*s,1.189)],light,.006,.002)
        if camp:
            band(1.065,1.337,trim,.004,s*3.4,s*6.1)
            stitch([(s*3.05,1.066),(s*3.05,1.336)],light,.006,.0025)
        if mode=='pit':
            panel([(1.24,s*6.5,s*7.97),(1.317,s*3.1,s*7.97),(1.337,s*3.1,s*7.97)],trim,.005)
            stitch([(s*4.15,1.314),(s*7.6,1.314)],dark,.008,.005)
        if mode=='silk' and s==1:
            stitch([(1.9,1.156),(4.4,1.222),(4.85,1.279),(3.89,1.307)],trim,.005,.0017)
            for j in range(5):
                z=1.19+j*.022
                i=3.48+sin(j*.77)
                side=(-1)**j
                panel([(z,i,i+.1),(z+.016,i+.51*side,i+1.6*side),(z+.025,i+1.84*side,i+1.95*side)],trim,.006)
    if mode in ('regatta','diner','bowling'):
        snap(4.6,1.29,dark,trim,.008,.014)
        snap(4.6,1.29,metal,trim,.019,.006)
    if mode=='pinstripe':
        panel([(1.28,2.63,5.7),(1.31,3.31,4.2)],trim,.008)
        band(1.267,1.281,dark,.011,2.3,6.3)
    part(key+'_front',upper)
    for s in [-1,1]:
        g.begin(key)
        main=trim if vest or mode=='varsity' else cloth
        cuff=light if stiff else dark if not camp and not vest else trim
        rad=.079 if wide else .067 if knit else .073
        rows=[(-.124,0.),(-.097,.037),(-.041,.058),(.06,rad*.96),(.18,rad),
              (.345,rad-.008),(.412,rad-.005),(.46,rad-.012),(.514,rad-.006),(.555,rad-.013)]
        if mode in ('regatta','breton','pit','rugby','varsity','flannel','gingham'):
            for n,(a,b) in enumerate(zip(rows,rows[1:])):
                color=main
                if mode in ('flannel','gingham'):color=[main,light,dark,light][n%4]
                elif n in [4,6]:color=dark if mode=='breton' else trim if mode!='varsity' else cloth
                sleeve(s,[a,b],color)
        else:sleeve(s,rows,main)
        sleeve(s,[rows[-1],(.56,rad+.002),(.582,rad+.003),(.65,rad-.005),(.675,.057),(.686,.046)],cuff)
        if mode not in ['silk','henley']:
            sleeve(s,[(.583,rad+.004),(.599,rad+.002)],trim if not vest else light)
        if stiff or mode=='varsity':
            sleeve(s,[(.62,rad),(.636,rad-.002)],dark if mode!='varsity' else trim)
        part(key,'UpperArm_R' if s<0 else 'UpperArm_L')

def trousers(item,hips,part,leg):
    mode=item['model']
    key='cut_'+mode
    cloth,dark,trim,light,metal=[key+'_'+c for c in 'abcde']
    width=dict(sand=.061,fatigue=.069,jeans=.058,herringbone=.074,track=.055,check=.068,gala=.075,painter=.073)[mode]
    for side in (-1,1):
        g.begin(key)
        x=.102*side
        y=.047 if side<0 else -.046
        profile=[(.113,x,y,width,.082),(.127,x,y,width+.003,.082),(.157,x,y,width,.078),
                 (.215,x,y,width+(.012 if mode=='track' else -.003),.074),
                 (.34,.098*side,y*.57,(width+.066)/2,.077),(.435,.093*side,y*.48+.023,.062,.074),
                 (.462,.093*side,y*.45+.026,.066,.078),(.513,.091*side,y*.45+.022,.064,.077),
                 (.608,.09*side,y*.16,.072,.082),(.699,.088*side,0,.074,.085)]
        pat=Pattern(profile)
        if mode=='check':
            for j in range(16):
                for i in range(16):
                    pat.band(.113+j*.036625,.113+(j+1)*.036625,cloth if (i+j)%2 else dark,0,i*4,i*4+4)
        else:pat.band(.113,.699,cloth,0)
        if mode in ('jeans','sand','painter','track'):
            pat.band(.114,.17 if mode=='jeans' else .15,light if mode!='track' else dark,.003)
            pat.band(.122,.129,trim,.005)
        if mode in ('herringbone','gala','sand'):
            for a in [0,32]:
                pat.mark([(a,.117),(a,.698)],light,.001,.0015)
            if mode=='herringbone':
                for i in range(2,64,4):
                    pat.mark([(i,.12),(i,.69)],dark,.001,.00095)
        if mode in ('track','gala'):
            pat.band(.116,.699,trim if mode=='track' else light,.003,13*side,19*side)
            pat.band(.116,.699,light if mode=='track' else dark,.005,15*side,17*side)
        else:
            for j in [15.4,16.6]:
                pat.mark([(side*j,.116),(side*j,.697)],trim if mode in ('jeans','fatigue') else dark,.002,.001)
        if mode in ('fatigue','painter'):
            # Two expandable thigh pockets, folded corners and brass press studs.
            pat.panel([(.524,4*side,15*side),(.542,2*side,18*side),(.674,2*side,18*side)],dark,.006)
            pat.panel([(.53,4*side,15*side),(.545,2*side,18*side),(.676,2*side,18*side)],light,.012)
            pat.band(.535,.635,cloth,.015,8*side,12*side)
            pat.band(.632,.685,dark,.017,2*side,18*side)
            pat.band(.64,.684,cloth,.018,2*side,18*side)
            pat.snap(8*side,.658,metal,dark,.021,.007)
            if mode=='painter':
                pat.mark([(15*side,.583),(20*side,.572),(25*side,.574),(27*side,.646)],trim,.021,.008)
        part(key,leg)
        g.begin(key+'_upper')
        bottom=[sample(profile,i*side,.699) for i in range(64)]
        top=[sample(hips,i*side,.847) for i in range(33)]
        top.extend(V((0,-.114*cos(i*pi/32),.847-.078*sin(i*pi/32))) for i in range(1,32))
        rows=[bottom,[a.lerp(b,.54) for a,b in zip(bottom,top)],top]
        if mode=='check':
            for j in range(4):
                for i in range(0,64,4):
                    grid=[[bottom[k%64].lerp(top[k%64],f/4) for k in range(i,i+5)] for f in [j,j+1]]
                    g.mesh(sum(grid,[]),[(a,a+1,a+6,a+5) for a in range(4)],dark if (i//4+j)%2 else cloth,True)
        else:
            g.mesh(sum(rows,[]),[(k*64+i,k*64+(i+1)%64,(k+1)*64+(i+1)%64,(k+1)*64+i)
                for k in [0,1] for i in range(64)],cloth,True)
        part(key+'_upper',leg)
    g.begin(key+'_belt')
    pat=Pattern(hips)
    if mode=='check':
        for j in range(5):
            for i in range(0,64,2):
                pat.band(.847+j*.0346,.847+(j+1)*.0346,dark if (i//2+j)%2 else cloth,0,i,i+2)
    else:pat.band(.847,1.02,cloth,0)
    pat.band(1.02,1.062,key+'_band',0)
    pat.band(1.016,1.022,dark,.001)
    if mode!='track':
        for i in [5,-5,15,-15,26,-26]:
            pat.panel([(1.011,i-.56,i+.56),(1.014,i-.56,i+.56),(1.058,i-.56,i+.56),(1.061,i-.56,i+.56)],light,.0016)
        pat.mark([(0,.861),(.78,.886),(.82,1.02)],dark,.002)
    for s in [-1,1]:
        pat.mark([(5*s,1.016),(9*s,.95),(15*s,.926)],dark,.002,.0025)
        pat.mark([(21*s,.986),(21*s,.899),(25*s,.88),(28*s,.899),(28*s,.986)],trim if mode=='jeans' else dark,.002,.0016)
        pat.band(.974,.988,light,.004,s*21,s*28)
        if mode=='jeans':pat.snap(5*s,1.,metal,dark,.004,.005)
    part(key+'_belt','Pelvis')


def shoes(item,part):
    mode=item['model']
    key='cut_'+mode
    cloth,dark,trim,light,metal=[key+'_'+c for c in 'abcde']
    high=mode in ('boots','high')
    leather=mode in ('loafer','saddle')
    thickness=.024 if leather else .043 if mode=='boots' else .038 if mode=='runner' else .032
    for s in (-1,1):
        g.begin(key)
        x,y=s*.102,.047 if s<0 else -.046
        t=thickness
        if mode in ('boots','runner'):
            for i in range(8):
                g.box(x,y-.075+i*.033,.008,.12 if 0<i<7 else .105,.024,.015,dark)
        elif leather:
            g.box(x,y-.04,.008,.115,.097,.016,dark)
        bottom=.012 if mode in ('boots','runner') else .005
        g.loft([(bottom,x,y+.04,.061,.14),(.018,x,y+.041,.067,.146),(t,x,y+.041,.065,.143)],
               dark if leather or mode=='boots' else light,24,.68)
        g.loft([(t-.008,x,y+.041,.067,.145),(t-.002,x,y+.041,.067,.145)],trim if mode!='saddle' else dark,24,.68)
        g.loft([(t-.002,x,y+.042,.064,.14),(t+.017,x,y+.041,.063,.137),
                (t+.034,x,y+.035,.059,.126),(.087,x,y+.019,.057,.106),(.11,x,y+.004,.05,.075),
                (.139,x,y,.046,.059)],cloth,24,.75)
        g.loft([(.105,x,y,.051,.067),(.128,x,y,.052,.063),(.162 if high else .14,x,y,.046,.057)],cloth if leather else dark,24,.76)
        g.loft([(.135,x,y,.044,.055),(.142,x,y,.04,.049)],dark,24,.78)
        if mode in ('boots','high'):
            g.loft([(.12,x,y,.053,.067),(.137,x,y,.052,.064),(.149,x,y,.051,.062)],light,24,.76)
        if mode in ('boots','high','saddle'):
            g.loft([(t,x,y+.134,.061,.047),(t+.021,x,y+.134,.06,.047),
                    (t+.036,x,y+.128,.052,.041),(t+.043,x,y+.12,.036,.027)],light if mode=='high' else dark,22,.71)
        if mode=='loafer':
            g.path([(x-.047,y+.067,.081),(x-.043,y+.139,.068),(x,y+.156,.063),
                    (x+.043,y+.139,.068),(x+.047,y+.067,.081)],.0026,trim,6)
            g.path([(x-.052,y+.084,.07),(x-.039,y+.085,.092),(x,y+.085,.103),
                    (x+.039,y+.085,.092),(x+.052,y+.084,.07)],.011,dark,8,True,.6)
            g.box(x,y+.088,.111,.036,.015,.006,metal)
        else:
            if mode=='saddle':
                g.loft([(.043,x,y+.067,.064,.04),(.073,x,y+.067,.06,.04),(.106,x,y+.063,.038,.02)],dark,20,.72)
            for i in range(5 if high else 3):
                y1=y+.117-i*.013
                z=.084-i*-.006+(.005 if high else 0)
                for a in [-1,1]:
                    if high:g.orb(x+a*.025,y1,z,.004,.004,.004,metal,7)
                    g.tube([(x+a*.026,y1,z),(x,y1+.005,z+.004),(x-a*.026,y1+.011,z-.004)],.0026,
                          trim if mode!='saddle' else light,5)
        if mode in ('runner','court'):
            for a in (-1,1):
                for i in range(2 if mode=='court' else 1):
                    p=y+.011+i*.027
                    g.path([(x+a*.056,p-.036,.082),(x+a*.063,p+.031,.057),
                            (x+a*.062,p+.072,.073)],.006 if mode=='court' else .01,trim,6)
        part(key,'Foot_R' if s<0 else 'Foot_L')


def build(part,chest,upper,sleeve,hips,leg):
    for row in catalog['top']:shirt(row,chest,part,upper,sleeve)
    for row in catalog['legs']:trousers(row,hips,part,leg)
    for row in catalog['shoes']:shoes(row,part)
    return pieces

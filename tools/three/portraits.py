"""Original modular adult portrait sculpts for the Fine contour fitting rig.
Local measurements here are millimetres, in the same head socket for each face.
"""
import math
from math import sin,cos,pi,exp,sqrt
from mathutils import Vector as V
import studies as g
from facepaint import Paint

# The landmarks are authored independently of skin, hair, clothing and frame.
# key, form, jaw width, chin lift, bridge, nose wing, cheek projection, eye
# position, width, tilt, aperture, brow height, arch, mouth Y, width, smile,
# asymmetry, lower lip and local character detail.
FEATURES=[
 ("ines",0,-1.2,5,.83,8.2,5.8,30.3,15.7,2.35,5.62,19.1,6,-49,23.1,4.9,2.8,6.45,""),
 ("mara",1,3.3,7,.65,7.1,6.7,29.5,15.9,.05,6.45,23.6,2.2,-48,26.1,6.3,-.95,9.3,"freckles grin"),
 ("cleo",2,5.5,0,.96,10.4,7.6,32.3,15.6,1.4,5.45,19.9,1.6,-53,24.8,1.4,.32,7.85,"mole"),
 ("lin",0,1.4,6,.54,8.4,8.3,32.6,16.4,2.9,4.2,23.2,2.6,-46,23.5,3.8,.2,6.1,""),
 ("nora",1,6.2,4,.71,12.4,5.3,31.2,16.9,-.65,6.05,22.8,5,-48,27.3,2.9,1.2,9.5,"dimples"),
 ("zoya",2,-2.7,-2,1.04,8.3,7.3,29.2,14.7,1.9,4.8,17.7,4.3,-54,22.6,.9,-1.4,5.1,"lines"),
 ("eva",1,-1.7,3,.77,8.4,4.4,32.4,14.9,-.7,6.9,24.7,3,-48,21.5,2.4,.66,6.8,"freckles"),
 ("sade",0,2.6,1,.6,11.7,8.1,33.1,15.9,2.6,5.7,21.5,6.3,-51,26.8,4.5,-1.2,10.3,"grin"),
 ("pia",2,6.7,-1,.86,9.7,5.2,31.3,15.,.1,5.2,18.5,6.7,-51,24.,3.1,2.9,6.3,"lines dimples"),
 ("hana",1,.3,5,.78,7.6,6.9,30.4,17.2,1.6,4.6,19.,1.6,-47,24.4,5.6,-.9,7.4,"mole"),
 ("luca",0,7.6,-2,1.06,9.2,5.6,31.5,15.,1.15,5.2,17.7,3.6,-52,25.3,4.9,2.3,5.9,""),
 ("dev",2,10.5,-3,.97,11.6,6.2,31.,14.6,.05,5.3,17.,2.,-54,26.2,2.4,-.92,7.4,"lines"),
 ("raf",1,10.9,4,.81,12.5,7.3,30.7,15.8,-.8,5.96,21.9,2.6,-49,28.5,7.1,.1,9.75,"grin dimples"),
 ("ken",0,5.7,0,.8,8.9,8.4,33.5,15.7,2.4,4.,18.6,1.5,-50,23.7,2.,-.8,5.3,""),
 ("emil",1,3.4,-3,1.1,7.9,4.3,30.2,14.6,-.6,5.7,21.5,4.4,-54,22.4,2.7,.46,6.3,"freckles"),
 ("malik",2,8.5,-1,.73,13.8,7.2,33.4,15.5,1.2,5.6,18.7,4.4,-51,27.,4.5,-2.4,9.4,"mole"),
 ("hugo",2,12.,0,1.09,12.7,5.,30.,13.8,-1.2,4.6,17.2,2.1,-53,26.7,.4,1.,5.6,"lines dimples"),
 ("joel",1,5.7,3,.85,8.,6.,30.5,15.8,1.6,6.2,19.,5.,-48,25.,6.3,1.8,8.5,"freckles grin"),
 ("noel",0,2.7,-4,1.,10.,8.5,32.7,15.4,.4,4.9,18.2,3.5,-54,25.,1.8,2.8,6.7,"lines"),
 ("ash",2,9.6,3,.69,10.5,7.9,32.5,16.2,2.4,4.6,20.,2.2,-48,25.5,4.8,-1.,7.3,"dimples")]
HEADS=[f[0] for f in FEATURES]
HAIR=["hair","taper","quiff","coils","bob","pixie","puff","part","waves","twists"]
HEAD_SCALE=1.16
def local(p):
    return V((0,.009,1.618))+.001*HEAD_SCALE*p

def bell(v):
    return exp(-v*v)

def curve(xs,ys,x):
    # Hermite sections through the facial landmarks.
    if x<=xs[0]:return ys[0]
    if x>=xs[-1]:return ys[-1]
    i=next(i for i in range(len(xs)-1) if xs[i+1]>=x)
    a=max(i-1,0);b=min(i+2,len(xs)-1)
    dx=xs[i+1]-xs[i]
    t=(x-xs[i])/dx
    m=(ys[i+1]-ys[a])/(xs[i+1]-xs[a])*dx
    n=(ys[b]-ys[i])/(xs[b]-xs[i])*dx
    return ys[i]+t*(m+t*(3*(ys[i+1]-ys[i])-2*m-n+t*(2*(ys[i]-ys[i+1])+m+n)))

def sweep(pts,widths,color,ratio=1,n=8):
    g.path(pts,widths,color,n,True,ratio,4)

def sculpt(index,part):
    g.transform=local
    g.begin("Face")
    key,k,jaw,chin,nose,wing,cheek,eyex,radius,rise,height,brow,brow_arc,lip,width,smile,tilt,fullness,detail=FEATURES[index]
    male=index>=10
    ink=Paint(key,lip,width)
    arch=[0,2.2,-1.7][k]
    # Sections at the jaw angle, cheek, temples, brow and cranium.
    levels=[-93+chin,-89+chin,-81+chin,-70,-57,-44,-31,-17,-6,9,23,42,63,83,99,111,115]
    widths=[3,16+jaw*.52,29+jaw*.85,41+jaw,51+jaw,56+jaw*.70,60+jaw*.55,
            66+jaw*.5,69+jaw*.28,68,68,69,67,58,44,24,2]
    centers=[65,60,52,32,14,5,-3,-7,-8,-8,-9,-10,-11,-12,-13,-14,-14]
    front=[66,71,74,75,80,82,82,82,82,83,85,85,79,64,44,18,-12]
    back=[61,44,21,-3,-30,-56,-74,-86,-93,-99,-101,-100,-92,-80,-64,-43,-16]
    if male:
        # Broad gonial angle, flat chin, straighter cheek wall, lower orbital
        # margin and a continuous bridge. Keep the temple and ear sockets.
        widths[1]+=9; widths[2]+=11; widths[3]+=8
        widths[4]+=3; widths[5]+=2
        centers[2]-=4; centers[3]-=7
        for i in range(1,6):front[i]+=7.5-i*.85
        for i in [11,12,13]:front[i]-=3
        radius*=.94
        height*=.8
        rise*=.69
        brow-=2.7
        smile*=.81
        brow_arc*=.74
        tilt*=.65
    def section(z):
        return tuple(curve(levels,p,z) for p in (widths,centers,front,back))
    def surface(x,z,profile=None):
        w,c,f,_=profile or section(z)
        u=abs(x)
        a=min(1.,u/w)
        y=c+(f-c)*sqrt(max(0,1-a*a))
        side=1-a**8
        # Continuous brow, recessed orbital rim, cheekbone, muzzle and chin.
        shape=(7.2 if male else 3.6)*bell((u-31)/24)*bell((z-18)/9)
        shape-=5.7*bell((u-30)/20)*bell((z-6)/11)
        shape+=3.2*bell((u-31)/14)*bell((z-4)/6)
        shape+=cheek*bell((u-39)/22)*bell((z+13)/20)
        shape-=[1.5,.5,1.85][k]*bell((u-45)/16)*bell((z+37)/14)
        shape+=2.4*bell((u-16)/13)*bell((z+39)/15)
        shape-=(3.1 if "dimples" in detail else 1.6)*bell((u-width)/4)*bell((z-lip-3)/4)
        shape-=1.4*bell(x/14)*bell((z-lip+12)/4.8)
        shape+=1.4*bell(x/16)*bell((z+76-chin)/8)
        # Carve the bridge, tip, columella and both wings from the same skin.
        shape+=nose*bell(x/(7.9+1.6*bell((z-8)/16)))*(8.5*bell((z+4)/20)+13*bell((z+17)/15)+10*bell((z+23)/6))
        shape+=wing*bell((u-8.1-wing*.2)/(3.7+wing*.2))*bell((z+27)/4.9)
        shape+=5*bell(x/3.75)*bell((z+29)/4.2)
        shape+=1.2*bell((u-3.4)/2.1)*bell((z+36)/5.2)
        # Smooth lip volumes belong to the head. The edge, pigment and all
        # other facial details live on the UV surface.
        shape+=bell(x/19)*(1.95*bell((z-lip)/8)+1.78*bell((z-lip-2.65)/2.6)+1.69*bell((z-lip+3.7)/2.9))
        if male:
            shape+=2.6*bell(x/12)*bell((z+4)/21)
            shape+=2.8*bell((u-19)/24)*bell((z+73)/11)
            shape-=3.2*bell((u-47)/17)*bell((z+32)/17)
        return y+shape*side

    def p(x,z,d=0):
        return V((x,0,z))
    def line(pts,r,c,d=.95):
        # Project a tapered stroke to the curved face, including the temples.
        coords=[];radii=[]
        for i in range(len(pts)-1):
            p0,p1,p2,p3=[V((*pts[j],r[j])) for j in (max(0,i-1),i,i+1,min(i+2,len(pts)-1))]
            for j in range(5):
                t=j/5
                x,z,w=.5*((2*p1)+(-p0+p2)*t+(2*p0-5*p1+4*p2-p3)*t*t+(-p0+3*p1-3*p2+p3)*t*t*t)
                coords.append(p(x,z,d));radii.append(max(.02,w))
        ink.stroke(coords+[p(*pts[-1],d)],radii+[r[-1]],c)
    def ribbon(samples,c,soft=True):
        ink.ribbon(samples,c)
    rows=[]
    for z in sorted(set(levels+list(range(-83,-64,3))+list(range(-64,-12))+list(range(-12,40,2))+[50,70,92])):
        info=section(z)
        w,c,f,b=info
        row=[]
        for i in range(-48,49):
            t=i*pi/96
            x=w*g.sp(sin(t),1.28)
            row.append((x,surface(x,z,info),z))
        for i in range(1,32):
            t=i*pi/32
            row.append((w*cos(t),c+(b-c)*sin(t),z))
        rows.append(row)
    g.shell(rows,"skin",True)
    g.mnames.append(ink.mat)
    for j in range(len(rows)-1):
        for col in range(96):g.ids[128*j+col]=g.mnames.index(ink.mat)
    for s in (-1,1):
        g.orb(69*s,-.8,-8,11,15,25,"skin",16)
        g.orb(73*s,6,-8,6,9,17,"ear",16)
        sweep([(68*s,9,-19),(75*s,11,-7),(77*s,7,7),(71*s,5,11)],[1.8,2.4,2.2,.2],"skin")
        sweep([(71*s,15,-16),(71*s,16,-9),(74*s,15,-4),(72*s,14,2)],[.3,1.6,1.3,.1],"skin")
    ob=part(key,"Head")
    for s in (-1,1):
        # Lens and iris terminate at the same upper and lower lids.
        centre=eyex
        def lid(t):
            edge=max(0,1-t*t)
            z=3.5+rise*t
            return z+height*edge**.86*(1-.2*t),z-.79*height*edge**.92*(1+.14*t)
        def eye(q,z,d):
            t=(q-centre)/radius
            lo=lid(t)
            f=max(0,1-((z-(lo[0]+lo[1])*.5)/max(.01,.5*(lo[0]-lo[1])))**2)
            return p(s*q,z,d+.88*f*(1-t*t))
        samples=[]
        for i in range(41):
            t=i/20-1
            q=centre+radius*t
            z0,z1=lid(t)
            samples.append([eye(q,z0,.73),eye(q,z1,.73)])
        ribbon(samples,"eye")
        q0=centre-.85+s*[-1.46,.04,.85][k]
        zc=4.24
        for radius2,col,d in [(6.48,"outline",1.05),(5.63,"iris",1.28),(3.9,"outline",1.56)]:
            samples=[]
            for i in range(33):
                a=pi*(i/32-.5)
                q=q0+sin(a)*radius2
                z0,z1=lid((q-centre)/radius)
                samples.append([eye(q,min(z0,zc+radius2*cos(a)),d),eye(q,max(z1,zc-radius2*cos(a)),d)])
            ribbon(samples,col)
        ink.dot(eye(q0-1.65*s,5.9,2.45),.92,"glint")
        # Shaped upper lash, broken lower lash and a crease below the brow.
        def along(t,up=True):
            return (s*(centre+t*radius),lid(t)[0 if up else 1])
        if male:
            line([along(t) for t in [-1,-.66,-.28,.16,.61,.9,1]],
                 [.21,.63,.85,1.1,1.12,.87,.35],"outline",2.18)
        else:
            line([along(t) for t in [-1,-.66,-.28,.16,.61,.9]]+[(s*(centre+radius+1.2),6+rise),(s*(centre+radius+6.7),8+rise)],
                 [.25,.74,1.1,1.38,1.63,1.4,1.14,.04],"outline",2.18)
            line([along(.68),((centre+radius+1.8)*s,10.2+rise)],[.71,.06],"outline",2.2)
        line([along(t,False) for t in [1,.76,.41,.02,-.47,-.9]],[.82,.75,.42,.25,.14,.02],"stroke",1.49)
        if not male:
            line([(15*s,10.6),(23*s,14.7+arch),(34*s,15.5+arch),(45*s,13.2+rise),(53*s,9.6+rise)],
                 [.08,.38,.62,.42,.04],"ear",.91)
        else:
            line([(15*s,11.),(26*s,11.6),(41*s,10.8),(48*s,9.)],[.11,.9,.81,.13],"ear")
        line([(36*s,-2.9),(43*s,-2.5),(48*s,.5)],[.03,.39,.02],"ear",.92)
        # Varied brows have a deliberate arch and tapered ends.
        h=brow+s*tilt*.52
        line([(10*s,h-.2),(16*s,h),(26*s,h+brow_arc*.35),(37*s,h+brow_arc),(46*s,h+brow_arc*.73),(55*s,h-1.4)],
            [1.87,3.56,3.74+.3*k,3.83,2.98,.39] if male else [.13,1.48,2.+.26*k,1.73+.28*k,1.18,.07],"brow",1.69)
        if "lines" in detail:
            line([(38*s,-4),(46*s,-5),(54*s,-2)],[.18,.62,.05],"ear",1.4)
            line([(20*s,-32),(29*s,-41),(32*s,-51)],[.16,.64,.05],"ear",1.35)
            line([(48*s,4),(54*s,4.5),(57*s,5.8)],[.39,.52,.04],"ear",1.2)
        line([(16*s,h-1.85),(23*s,h-.85),(32*s,h+1.5)],[.07,.48,.07],"stroke",1.15)
        # Small nostril and alar contour, no detached nose meshes.
        line([(3.3*s,-30.6),(6.8*s,-29.1),(10.5*s,-28.65),(12*s,-28.9)],
             [.05,.88,.6,.12],"stroke",1.14)
        line([(13.6*s,-29.3),(15*s,-26.5),(13.95*s,-23.1)],[.12,.53,.03],"ear",.97)
    line([(-1.7,-13),(-1.6,-18),(-2.4,-21),(-4.8,-22.6)],[.09,.64,.8,.04],"nose",.92)
    line([(-3,-30.6),(.25,-31.45),(2.65,-30.95)],[.05,.53,.05],"ear",1.06)
    # Lip volumes are swept from the smile line to a separate cupid's bow.
    if "freckles" in detail:
        for s in [-1,1]:
            for j,(x,z) in enumerate([(16,-15),(21,-14),(30,-16),(44,-12),(41,-17),(35,-12),(26,-12),(19,-18),(48,-15),(32,-21)]):
                ink.dot(p(s*(x+cos(j)*s),z+1.6*sin(x*s),.62),.46+.32*abs(cos(j)),"ear")
    if "mole" in detail:ink.dot(p(40,-29,.86),1.03,"stroke")
    def lips(t):
        v=abs(t)
        slope=smile*v*v+tilt*t
        mid=lip+slope+.65*bell((v-.62)/.27)-.36*bell(t/.16)
        top=mid+(1-v**1.8)*((3.1 if male else [4.55,3.65,5.3][k])+1.33*bell((v-.31)/.18)-.9*bell(t/.14))
        low=mid-(1-v*v)**1.6*fullness
        return top,mid,low
    for j,col in enumerate(["mouth","mouth","lowerlip","mouth"] if male else ["lips","lips","liplight","lips"]):
        samples=[]
        for i in range(49):
            t=i/24-1
            a,b,c=lips(t)
            z=[a,.44*a+.56*b,b,.27*b+.73*c,c]
            bulge=[0.,2.25,1.75,2.15,0.]
            samples.append([p(t*width,z[m],.9+(1-t*t)*bulge[m]) for m in (j,j+1)])
        ribbon(samples,col)
    line([(t*width,lips(t)[1]) for t in [-1,-.83,-.48,-.12,.13,.51,.87,1]],
         [.42,.84,.62,.84,.8,.55,.84,.32],"stroke",3.02)
    if "grin" in detail:
        for color,h,d in [("stroke",5.1,3.56),("eye",3.55,3.94)]:
            samples=[]
            for j in range(41):
                t=(j/20.-1)*(.87 if color=="stroke" else .73)
                a,b,c=lips(t)
                samples.append([p(t*width,b-.26,d),p(t*width,b-.26-h*(1-(j/20.-1)**2),d)])
            ribbon(samples,color)
    elif not male:line([(-8,lip-3.6),(-4.7,lip-4.1),(-1.5,lip-4.3)],[.05,.53,.03],"nose",3.58)
    for s in [-1,1]:
        z=lips(s)[1]
        line([((width+.45)*s,z-2.35),(s*width,z),((width-1.8)*s,z+1.6)],[.06,.72,.05],"ear",1.67)
    line([(-9,lip-11.3),(-1.4,lip-12.7),(8.5,lip-11.4)],[.02,.54,.04],"ear",.9)
    ink.attach(ob,HEAD_SCALE)
    g.transform=g.identity

def finish(part):
    g.transform=local
    g.begin("Gold drop earrings")
    for s in (-1,1):
        g.orb(72*s,7,-28,3.4,4,3.8,"gold")
        g.hoop(72*s,7,-35,3.6,5.4,1.18,"gold")
        g.loft([(-51,72*s,7,.4,.4),(-47,72*s,7,3.5,3.5),(-44,72*s,7,3.4,3.4),(-39,72*s,7,.8,.8)],"gold",8)
    part("earrings","Head")
    g.begin("Side part with loose waves and chignon")
    rows=[]
    for t in [0,.07,.19,.35,.51,.66,.79,.9,.98,1]:
        row=[]
        for j in range(72):
            a=j*pi/36
            degrees=abs(math.degrees(a+pi) % 360-180)
            low=curve([0,29,50,64,77,90,104,112,137,180],[67,56,39,19,22,23,8,-27,-62,-74],degrees)-4*sin(a*3)
            lat=math.asin(low/132)
            phi=(1-t)*lat+t*pi*.499
            row.append((82*cos(phi)*sin(a),-11+115*cos(phi)*cos(a),130*sin(phi)))
        rows.append(row)
    g.mesh(sum(rows,[]),[(72*i+j,72*i+(j+1)%72,72*(i+1)+(j+1)%72,72*(i+1)+j) for i in range(len(rows)-1) for j in range(72)],"hair",True)
    g.orb(0,-107,-48,62,62,52,"hair",28)
    for j in range(7):
        a=j*pi*2/7
        pts=[(44*cos(a+t),-153+32*t,-50+40*sin(a+t)) for t in [0,.42,.88,1.27]]
        sweep(pts,[11,18,22,8],"curl" if j%3 else "hair",.81,10)
    for s in (-1,1):
        for j in range(5):
            sweep([(33,34,112-j*5),(62*s,9,94-j*10),(78*s,-21,64-j*11),
                  (69*s,-60,33-j*13),(54*s,-94,-17-j*9),(12*s,-120,-49)],
                  [5,16,14,15,11,4],"hair" if j%2==0 else "curl",.88,12)
        for j in [0,1,2]:
            sweep([(53*s,10,106-j*20),(79*s,-11,71-j*22),(80*s,-49,48-j*19),
                   (60*s,-90,11-j*17),(31*s,-108,-19-j*9)],
                   [.12,1.35,2.4,1.8,.1],"lock",1.,6)
        sweep([(50*s,53,76),(66*s,52,45),(70*s,27,20),(65*s,22,-8)],
              [8,13,9,1],"hair",.72)
    # Wide swept lock from the right parting over the opposite temple.
    for i in reversed(range(4)):
        pts=[(32,57,76+i*6),(13,82,76+i*9),(-15,94,66+i*12),
             (-49,83,54+i*13),(-72,59,40+i*12),(-79,34,24+i*8),(-68,16,5)]
        sweep(pts,[6,11,12,13,12,7,.85],"curl" if i==2 else "hair",.72,12)
    for j in range(3):
        sweep([(33,75,89+j*4),(12,97,90+j*7),(-15,107,86+j*9),(-48,97,72+j*10),(-74,65,51+j*8)],
             [.03,1.3 if j!=1 else 2,2 if j!=1 else 3,1.4,.01],"lock" if j!=1 else "curl",.64)
    sweep([(28,77,82),(43,78,93),(67,67,82),(79,48,53),(78,42,27),(67,32,7)],
         [7,14,14,12,8,.42],"hair",.84,12)
    sweep([(32,76,88),(43,91,96),(67,78,88),(81,57,62)],
         [.05,1.3,1.5,.02],"lock",.63)
    # Follow the actual ellipsoid at the crown so the small bands stay flush.
    for j in range(4):
        locks=[]
        for u in range(14):
            phi=(u/13.)*1.68-.32
            angle=.38-.092*j-.5*u/13.
            locks.append((-82*cos(angle)*sin(phi),-11+115*sin(angle),130*cos(angle)*cos(phi)))
        sweep(locks,[.08]+[2.45+1.7*sin(i*pi/12) for i in range(12)]+[.1],
              "curl" if j%2==0 else "hair",.66,9)
    # Taper down to wisps, clear of the shirt collar and earrings.
    sweep([(-39,95,62),(-72,75,39),(-77,60,13),(-65,54,-9),(-60,54,-29),(-72,55,-49),(-65,58,-65)],
          [4,7.6,5.6,3.8,2.5,1.44,.12],"hair",.68)
    sweep([(60,77,67),(73,71,46),(81,65,17),(77,64,0),(67,67,-10),(68,69,-22)],
          [4.5,6,3.4,2.5,1.4,.1],"hair",.62)
    part("hair","Head")
    g.transform=g.identity

def hairstyles(part):
    # Every cut shares the cranial cap and the head joint. The front of the
    # cap is split into temple, sideburn and ear sections. No head-specific cuts.
    g.transform=local
    for key in HAIR[1:10]:
        g.begin(key)
        short=key in ["part","taper","quiff","pixie","puff","twists"]
        rows=[]
        for i in range(14):
            row=[]
            for j in range(72):
                a=j*pi/36
                degrees=abs(math.degrees(a+pi)%360-180)
                low=curve([0,30,50,63,68,74,84,98,105,114,137,180],
                          [61,58,42,30,1,8,20,22,10,-18,-50,-57],degrees)
                if key=="taper":low+=4*cos(5*a)
                phi=math.asin(low/131.)
                phi+=(pi*.499-phi)*i/13.
                r=1+(0 if short else .046)+(.016*sin(a*11)*sin(phi*4) if not short else 0)
                row.append((r*82*cos(phi)*sin(a),-10+r*115*cos(phi)*cos(a),131*r*sin(phi)))
            rows.append(row)
        g.mesh(sum(rows,[]),[(72*i+j,72*i+(j+1)%72,72*(i+1)+(j+1)%72,72*(i+1)+j) for i in range(len(rows)-1) for j in range(72)],"hair",True)
        # Turn the hairline back into the scalp to close the edge in profile.
        edge=rows[0]
        g.mesh(edge+[(x*.88,y*.88,z-2) for x,y,z in edge],[(j,(j+1)%72,(j+1)%72+72,j+72) for j in range(72)],"hair")
        for s in [-1,1]:
            for i in range(3):
                sweep([(59*s,54,46+i*7),(74*s,18,29+i*7),(73*s,-28,18+i*7),(52*s,-74,-23+i*10)],
                     [.3,1.8,2,.1],"curl",.86)
        if key=="taper":
            for i in range(-4,5):
                x=i*12
                sweep([(x,74-abs(i)*3,63-abs(i)*4),(x,72-abs(i)*4,89-abs(i)*3),
                       (x,23,117-abs(i)*4),(x,-26,116-abs(i)*5)],
                      [1.3,10,12,2],"hair" if i%3 else "curl",.83,9)
            sweep([(-56,61,44),(-59,43,61),(-61,22,69)],[1.4,1.28,.08],"ear")
        elif key in ["part","quiff","pixie"]:
            # Comb over a side part, a lifted crest or a short jagged fringe.
            for i in range(7):
                v=i/6.
                if key=="part":
                    points=[(41,61-v*62,73+35*v),(16,82-v*85,82+42*v),(-28,85-v*97,82+41*v),
                           (-62,55-v*89,66+24*v),(-76,21-v*78,42+17*v),(-58,-53-v*31,19)]
                    radii=[6,16,17,15,10,1]
                elif key=="quiff":
                    x=i*18-54
                    points=[(x,65,64),(x-5,85-abs(x)*.33,89),(x+4,69-abs(x)*.24,135-abs(x)*.44),
                            (x+10,28,140-abs(x)*.43),(x+5,-33,112-abs(x)*.34),(x,-71,65)]
                    radii=[4,14,18,17,13,1]
                else:
                    x=i*18-60
                    points=[(x*.65,-23,112),(x*.75,30,118-abs(x)*.12),(x,75-abs(x)*.28,96-abs(x)*.31),
                            (x-8,89-abs(x)*.42,65-abs(x)*.22),(x-15,94-abs(x)*.5,33+12*sin(i*1.81))]
                    radii=[6,17,19,14,.16]
                sweep(points,radii,"hair" if i%3 else "curl",.74,10)
            if key=="part":
                for i in range(3):
                    sweep([(38,64-21*i,83+8*i),(10,99-27*i,84+13*i),(-31,95-27*i,87+11*i),(-64,68-25*i,69+5*i)],
                         [.15,1.66,1.4,.05],"lock",.7)
                sweep([(37,61,77),(56,56,75),(73,24,45),(72,-22,28)],[6,13,13,.4],"curl")
            if key=="quiff":
                sweep([(-24,87,94),(-17,86,119),(-16,54,147),(-9,22,143)],[.07,2.3,2,.05],"lock")
            if key=="pixie":
                for s in (-1,1):
                    sweep([(42*s,33,83),(68*s,35,51),(66*s,30,-4)],[5,14,.1],"hair")
        elif key=="coils":
            # Nested clusters around the head. A deterministic variation keeps
            # adjacent curls from repeating the same outline.
            for r,(count,rx,ry,z,size) in enumerate([(16,75,95,33,28),(15,76,93,65,27),(12,59,76,98,27),(8,34,42,119,25),(3,12,13,130,20)]):
                for j in range(count):
                    a=2*pi*(j+r*.44)/count
                    h=z+5*sin(7*a+r)+max(0,cos(a))*(44 if r==0 else 12 if r==1 else 0)
                    if r==0 and cos(a)<-.35:h-=32
                    radius=size+3*sin(j*2.52)
                    g.orb(rx*sin(a),-12+ry*cos(a),h,radius,radius*.92,radius*1.04,"curl" if (j+r)%4==2 else "hair",10)
        elif key=="puff":
            for s in [-1,1]:
                g.orb(s*67,-64,87,61,63,62,"hair",18)
                for j in range(12):
                    a=j*pi/6
                    g.orb(s*(67+45*cos(a)),-66+18*cos(3*a),88+44*sin(a),22,31,21+4*sin(a),"hair" if j%3 else "curl",10)
                for j in range(4):
                    sweep([(s*(9+j*14),88-j*6,55-j*6),(s*(16+j*14),67-j*7,86-j*6),
                           (s*(35+j*11),28-j*9,103-j*9),(s*64,-43,85)],[1,5,6,.9],"curl",.8)
        elif key in ["waves","bob","twists"]:
            for s in (-1,1):
                for j in range(10):
                    a=(j/9.)*1.94+.98
                    x=s*83*sin(a)
                    y=-11+110*cos(a)
                    if key=="bob":
                        sweep([(x*.4,y*.47,108),(x*.89,y*.92,71),(x,y,27),(x*1.03,y,-45),
                            (x*.96,y+8,-88+5*sin(a*4)),(x*.87,y+10,-91+6*sin(a*4))],
                            [11,23,24,24,15,3],"hair" if j%4 else "curl",.84,10)
                    elif key=="twists":
                        for twist in [-1,1]:
                            pts=[]
                            for h in range(19):
                                u=h/18.
                                z=113-u*(180+13*cos(j*6.95))
                                pts.append((x*min(1.,.43+u*1.31)+4*twist*cos(h*1.8),y*min(1.,.46+u*1.1)+4*twist*sin(h*1.8),z))
                            g.tube(pts,[6.5]*17+[6,3.8],"hair" if twist<0 else "curl",7)
                        if j in [0,2,6]:g.orb(x,y,z+16,10,10,5,"gold")
                    else:
                        sweep([(x*.46,y*.4,93),(x*.91,y*.91,71),(x*1.1,y,34),(x*.96,y,-6),
                               (x*1.17,y+6,-48),(x*.99,y+8,-76),(x*1.12,y+15,-94+6*cos(j))],
                              [9,23,18,16,22,13,.48],"hair" if j%3 else "curl",.82,10)
                sweep([(0,51,103),(35*s,78,84),(66*s,68,57),(76*s,47,14),(81*s,53,-34)],
                     [7,15,16,10,.1],"curl" if key=="waves" else "hair",.77)
            if key=="bob":
                for j in range(-4,5):
                    x=j*13
                    sweep([(x*.51,38,107),(x*.88,80-abs(x)*.22,82),(x,94-abs(x)*.38,52),(x,92-abs(x)*.37,34+3*cos(j))],
                         [8,14,12,6],"hair",.81)
        part(key,"Head")
    g.transform=g.identity

BARBER=["buzz","crew","caesar","curlytop","slick","undercut","flow","locs","hightop","topknot"]
HAIR.extend(BARBER)
def barber(part):
    g.transform=local
    g.paint.update({"fade":"795249","temple":"513a37","short":"332931"})
    for key in BARBER:
        g.begin(key)
        n=72
        grid=[]
        for t in [0,.035,.077,.14,.22,.31,.42,.54,.64,.74,.82,.89,.94,.98,1]:
            row=[]
            for j in range(n):
                a=2*pi*j/n
                d=abs(math.degrees(a+pi)%360-180)
                low=curve([0,22,35,46,54,62,67,72,79,95,101,111,124,150,180],
                          [57,59,53,49,39,23,-8,-6,15,22,15,-26,-43,-49,-52],d)
                if key=="buzz":low+=5*bell((d-30)/12.)
                if key in ["flow","slick"]:low-=8*max(0,-cos(a))
                if key in ["caesar","crew","hightop"]:low-=5*max(0,cos(a))
                z=low+(121-low)*t
                levels=[-65,-32,-8,15,42,63,83,99,112,118,121]
                w=curve(levels,[61,72,76,74,75,73,64,50,32,17,.1],z)
                f=curve(levels,[74,82,87,92,91,86,72,53,29,9,-11],z)
                b=curve(levels,[-34,-82,-103,-107,-106,-99,-88,-71,-51,-37,-12],z)
                c=-11
                edge=(1-min(1.,t*7))*(max(0,cos(a))**2)
                row.append(((w-1.7*edge)*sin(a),c+cos(a)*((f-4*edge-c) if cos(a)>0 else (c-b)),z))
            grid.append(row)
        for j in range(len(grid)-1):
            tone=["fade","temple","short"][j] if j<3 and key not in ["flow","slick"] else "hair"
            if key=="buzz" and j>2:tone="short"
            g.mesh(grid[j]+grid[j+1],[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],tone,True)
        g.mesh(grid[0]+[(x*.89,y*.87,z) for x,y,z in grid[0]],
               [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],"fade" if key!="flow" else "hair",True)
        if key in ["crew","caesar"]:
            for i in range(-5,6):
                x=i*11.5
                h=abs(i)*3.5
                if key=="crew":
                    sweep([(x,66-h,60),(x*.98,75-h*1.52,88-h),(x*.86,49,111-h),
                           (x*.71,3,121-h*.65),(x*.6,-50,102-h)],
                          [6,11,13,11,3],"hair" if i%4 else "curl",.79,9)
                else:
                    sweep([(x*.72,-20,113-h),(x*.87,23,117-h),(x,71-h*1.75,91-h),
                           (x,88-h*1.9,60-h*.34),(x-5,93-h*2.2,43+6*cos(i*2.1))],
                          [5,14,15,12,1.75],"hair" if i%3 else "curl",.79,9)
            if key=="crew":
                sweep([(-54,59,44),(-60,39,59),(-61,15,70),(-56,-20,76)],[1.3,1.3,1,.04],"fade")
        if key=="curlytop":
            for j in range(5):
                size=[16,19,17,14,11][j]
                count=[17,15,13,9,6][j]
                for i in range(count):
                    a=2*pi*(i+j*.45)/count
                    r=[1,.95,.79,.56,.28][j]
                    x=62*r*sin(a)
                    y=-3+86*r*cos(a)
                    h=[75,91,109,121,129][j]-[22,12,8,6,0][j]*sin(a)**2+4*cos(6*a)
                    radius=size+3*sin(3.52*i+j)
                    g.orb(x,y,h,radius,radius,radius,"curl" if (j+i)%5==2 else "hair",10)
                    if j<2 and i%3==0:
                        sweep([(x-6,y+6,h-8),(x-11,y+12,h+4),(x-2,y+17,h+8),(x+6,y+15,h+3)],
                              [.2,2.2,1.6,.16],"lock")
        if key in ["slick","topknot"]:
            for i in range(-6,7):
                x=i*10.
                h=abs(i)*3.7
                points=[(x,76-h*1.66,55-h*.53),(x,78-h*1.59,85-h*.9),(x,44-h*.42,114-h),
                        (x*.95,-12,128-h*1.5),(x*.67,-67,103-h*.67),(x*.4,-95,53)]
                if key=="topknot":
                    points[-2]=(x*.39,-65,104)
                    points[-1]=(x*.27,-96,97)
                sweep(points,[1,10,12,10,9,2],"curl" if i%3==0 else "hair",.88,10)
                if i%3==1:
                    sweep([(a,b+4,c+8) for a,b,c in points[1:5]],[.12,1.7,1.35,.02],"lock")
            if key=="topknot":
                g.orb(0,-95,100,44,40,40,"hair",16)
                for j in range(5):
                    a=2*pi*j/5
                    sweep([(17*sin(a),-71,104+13*cos(a)),(33*sin(a),-106,104+32*cos(a)),
                           (25*sin(a+.45),-126,96+22*cos(a+.45)),(0,-123,93)],
                          [3,12,15,2],"curl" if j%2 else "hair",.91,10)
        if key=="undercut":
            for i in range(6):
                f=i/5
                sweep([(-49,41-101*f,65),(-30,77-145*f,89),(9,78-155*f,109),(53,54-126*f,102),
                       (72,30-98*f,82),(75,20-89*f,55)],
                      [4,12,18,19,14,.45],"curl" if i%3==1 else "hair",.93,10)
            sweep([(-54,55,54),(-58,20,73),(-60,-22,72),(-55,-48,68)],[2.5,2.4,1.5,.3],"fade")
            sweep([(-41,74,81),(-24,90,101),(8,92,118),(57,69,106)],[.06,1.9,2.48,.04],"lock")
        if key=="flow":
            for s in [-1,1]:
                for j in range(6):
                    h=j*11.
                    sweep([(s*6,55-h,91+j*3),(s*36,80-h,96+h*.29),(s*73,52-h,71-h*.15),
                           (s*81,-3-h,26-j*3),(s*73,-64-h*.42,11-h*.59),(s*83,-92-h*.26,-15-h*.7)],
                          [4,17,19,19,13,.45],"hair" if j%2==0 else "curl",.81,12)
                sweep([(s*15,78,86),(s*48,91,81),(s*76,56,61),(s*83,4,32)],
                      [.02,2,1.4,.22],"lock")
                sweep([(s*13,79,86),(s*44,95,62),(s*66,75,37),(s*62,70,14)],
                      [3,7,5,.13],"hair")
            for j in range(-4,5):
                x=j*16
                sweep([(x*.72,-61,69),(x,-91,23),(x,-97,-37),(x*.92,-114,-68)],
                      [9,22,15,.7],"hair" if j%2==0 else "curl",.87,10)
        if key=="locs":
            for j in range(18):
                a=2*pi*j/18
                x,y=sin(a),cos(a)
                h=48 if y>.54 else 37
                sweep([(13*x,-8+12*y,120),(46*x,-7+61*y,106),(69*x,83*y,77),
                       (78*x,96*y,h),(80*x+9*cos(j),94*y+9,h-16-12*sin(j*4))],
                      [6,14,11,9,7],"curl" if j%3==0 else "hair",.93,10)
                if j in [3,13,16]:g.orb(78*x,96*y,h,10,10,4,"gold")
        if key=="hightop":
            g.loft([(48,0,-9,70,84),(73,0,-10,79,100),(128,0,-9,76,95),
                    (140,0,-9,68,87),(144,0,-9,53,78)],"hair",36,.78,True,.016)
            for j in range(30):
                a=pi*j/15
                g.orb(67*g.sp(sin(a),.8),-9+86*g.sp(cos(a),.8),132+2*sin(j),10,11,10,"curl" if j%7==0 else "hair",9)
        part(key,"Head")
    g.transform=g.identity

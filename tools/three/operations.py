"""Build editable Blender meshes and a six-option GLB per supplier family.
Run Blender in background and factory mode from the repository root.
All coordinates are metres. Front faces -Y, vehicle noses +X.
"""
import bpy, json, math, hashlib, struct, sys
from math import sin, cos, pi, tau
from pathlib import Path
from mathutils import Vector, Quaternion
from collections import defaultdict
assert bpy.app.background and not bpy.data.filepath
sys.path.insert(0,str(Path(__file__).resolve().parent))
from coachwork import Coach
from fleet import Fleet, FLEET
import casework
from supplier_finishes import finish
sys.path.pop(0)
bpy.ops.wm.read_factory_settings(use_empty=True)
out=Path("artwork/3d/operations")
out.mkdir(parents=True,exist_ok=True)
(out/".gdignore").touch()
catalog=json.loads(Path("packages/game-data/operations.json").read_text())
sc=bpy.context.scene
mat=bpy.data.materials.new("Enamel and brass")
if bpy.app.version < (5,0,0):
    mat.use_nodes=True
tree=mat.node_tree
vc=tree.nodes.new("ShaderNodeVertexColor")
vc.layer_name="Pigment"
tree.links.new(vc.outputs[0],tree.nodes.get("Principled BSDF").inputs["Base Color"])
def rgb(h):return tuple(bytes.fromhex(h))
K="222937"; D="384450"; S="8296a0"; M="d4dcda"; W="fff1d7"; Y="f9b349"; R="cd4936"; G="4c9970"; B="448b9f"; H="683e30"; O="b97946"; L="93cede"; I="243e50"; P="ec8271"
def piece(v,f,color,axis=None,loc=(0,0,0)):
    vs,fs,cs=parts[current]
    start=len(vs)
    if axis is None:vs.extend([(x+loc[0],y+loc[1],z+loc[2]) for x,y,z in v])
    else:vs.extend([tuple(axis@Vector(pt)+Vector(loc)) for pt in v])
    cs.extend([rgb(color)]*len(v))
    fs.extend([tuple(start+i for i in face) for face in f])
def rings(layers,c,loc,q=None,open_ends=False):
    n=len(layers[0])
    faces=[] if open_ends else [tuple(reversed(range(n)))]
    for k in range(len(layers)-1):
        for j in range(n):
            i=k*n+j; h=k*n+(j+1)%n
            faces.append((i,h,h+n,i+n))
    if not open_ends:faces.append(tuple(range((len(layers)-1)*n,len(layers)*n)))
    piece(sum(layers,[]),faces,c,q,loc)
def rect(w,d,z,k):
    a,b=w*.5,d*.5
    if k<=0:return [(-a,-b,z),(a,-b,z),(a,b,z),(-a,b,z)]
    k=min(a*.85,b*.85,k)
    return [(-a+k,-b,z),(a-k,-b,z),(a,-b+k,z),(a,b-k,z),(a-k,b,z),(-a+k,b,z),(-a,b-k,z),(-a,-b+k,z)]
def box(x,y,z,w,d,h,c,r=0,q=None,scale=1,shift=0):
    top=[(a+shift,b,v) for a,b,v in rect(w*scale,d*scale,h/2,r)]
    rings([rect(w,d,-h/2,r),top],c,(x,y,z),q)
def cyl(x,y,z,r,h,c,b=None,n=14,q=None,ratio=1):
    if b is None:b=r
    rings([[(u*cos(i*tau/n),u*ratio*sin(i*tau/n),j) for i in range(n)] for u,j in [(r,-h/2),(b,h/2)]],c,(x,y,z),q)
def rod(a,b,r,c,n=8,b2=None):
    a,b=Vector(a),Vector(b)
    if (b-a).length<1e-6:return
    cyl(*((a+b)*.5),r,(b-a).length,c,b2,n,(b-a).to_track_quat("Z","Y"))
def line(points,r,c):
    for a,b in zip(points,points[1:]):rod(a,b,r,c)
def oval(x,y,z,a,b,h,c):
    rings([[(a*u*cos(i*tau/12),b*u*sin(i*tau/12),h*v) for i in range(12)] for u,v in [(.08,-1),(.8,-.62),(1,0),(.8,.62),(.08,1)]],c,(x,y,z))
def disk(x,y,z,r,d,c):cyl(x,y,z,r,d,c,n=18,q=Quaternion((1,0,0),pi/2))
def seg(x,y,z,w,h,c):box(x,y,z,w,.012,h,c)
def part(key="body",pivot=(0,0,0)):
    global current
    current=key
    pivots[key]=pivot
def tread(x,y,z,r,i):
    part("wheel"+str(i),(x,y,z))
    side=1 if y>0 else -1
    disk(x,y,z,r,r*.64,K)
    disk(x,y+side*r*.33,z,r*.67,.017,S if t==0 else T)
    disk(x,y+side*r*.37,z,r*.46,.02,D)
    for j in range(3+t):
        box(x,y+side*r*.405,z,r*1.18,.019,r*.085,T,q=Quaternion((0,1,0),pi*j/(3+t)))
    disk(x,y+side*r*.46,z,r*.192,.02,A)
    part()
def label(x,y,z,w,h):
    seg(x,y,z,w,h,K if t!=2 else T)
    seg(x,y-.008,z,w*.88,h*.8,A if t!=2 else K)
    if not t:
        for side in [-1,1]:box(x+side*w*.32,y-.018,z,w*.14,.014,h*.72,"dcb77e",q=Quaternion((0,1,0),.38))
    elif t==1:
        for j in range(3):seg(x+w*(j-1)*.19,y-.018,z,w*.1,h*(.31+.11*j),W)
    else:
        box(x,y-.018,z,h*.4,.012,h*.4,T,q=Quaternion((0,1,0),pi/4))
        for a in [-1,1]:seg(x+a*w*.28,y-.018,z,w*.225,h*.086,T)
def motor_car(index,personal):
    car=Coach(k,index) if personal else Fleet(k,index)
    for key,mesh in car.parts.items():
        parts[key]=(mesh.vertices,mesh.faces,mesh.colors)
        pivots[key]=car.pivots[key]

def cycle():
    for i,x in enumerate([-.33,.33]):
        tread(x,-.014,.152,.152,i)
        rod((x,0,.152),(x-.068,0,.438),.02,T)
    line([(-.33,0,.15),(-.05,0,.143),(.22,0,.385),(-.145,0,.38),(-.33,0,.15)],.018,C)
    rod((-.05,0,.143),(-.145,0,.46),.02,C)
    rod((.33,0,.152),(.211,0,.597),.019,M)
    rod((.211,-.161,.597),(.211,.161,.597),.016,K)
    box(-.133,0,.464,.18,.112,.039,K,E)
    if k=="scooter":
        box(-.181,0,.295,.416,.208,.193,C,.08,scale=.8)
        box(.202,0,.374,.135,.235,.26,C,.032,shift=-.07)
        rod((.247,0,.55),(.297,0,.55),.049,W)
    else:
        disk(-.046,-.023,.149,.057,.056,D)
        rod((-.126,-.064,.119),(.029,-.064,.18),.011,T)
    box(-.366,0,.475,.263,.258,.249,A,E)
    box(-.366,0,.609,.278,.27,.045,T,E)
    label(-.366,-.134,.478,.2,.116)
    if t==2:box(-.36,0,.37,.26,.29,.046,C,E)

def recycling():
    design=2*t+s
    if k in ("barrel","ash"):
        ash=k=="ash"
        radius=((.215,.287,.182,.211,.283,.175) if ash else (.328,.268,.361,.291,.397,.317))[design]
        n=(12,28,8,24,16,32)[design]
        profile=((.008,.949),(.087,1),(.151,.943),(.622,1),(.699,.975),(.756,1))
        if s:profile=((.009,1),(.088,1.06),(.164,.95),(.399,.79),(.683,1.04),(.748,1.04))
        rings([[(radius*r*cos(j*tau/n),radius*r*sin(j*tau/n),z) for j in range(n)] for z,r in profile],C,(0,0,0))
        for z,r in (profile[1],profile[-1]):cyl(0,0,z,radius*r+.012,.031,T,n=n)
        if not s:
            for j in range(n):
                a=j*tau/n
                rod((radius*.929*cos(a),radius*.929*sin(a),.13),(radius*cos(a),radius*sin(a),.634),.009,A)
        if ash:
            rings([[(radius*r*cos(j*tau/24),radius*r*sin(j*tau/24),z) for j in range(24)]
                for z,r in ((.754,1),(.781,1),(.803,.782),(.756,.514))],S,(0,0,0))
            cyl(0,0,.762,.491*radius,.011,K,n=20)
            for j in range(7):
                x=radius*(j-3)*.121
                rod((x,-radius*.412,.779),(x,radius*.412,.779),.006,D)
            if design in (1,2,5):
                for u in (-1,1):rod((radius*.855*u,0,.739),(radius*.855*u,0,.91),.016,T)
                cyl(0,0,.934,radius*1.092,.068,A,.044 if s else radius,n=n)
                cyl(0,0,.903,radius*1.11,.013,D,n=n)
            if design==4:
                for j in range(14):
                    a=j*tau/14
                    rod((radius*cos(a),radius*sin(a),.189),(radius*1.044*cos(a),radius*1.044*sin(a),.7),.021,O)
        else:
            cyl(0,0,.782,radius,.043,A,n=n)
            for x in (-.57*radius,.57*radius):
                cyl(x,0,.811,.054,.022,S,n=16)
                cyl(x,0,.828,.036,.025,T,n=6)
                box(x,0,.841,.058,.016,.009,D,.005)
            if design in (1,3,4):
                line([(-radius*.57,0,.826),(-radius*.57,0,.974),(.117,0,.974),(.117,-.133,.974),(.117,-.133,.932)],.016,S)
                cyl(-radius*.57,0,.913,.037,.114,D,n=16)
            if design in (2,5):
                for a in (-1,1):
                    line([(a*radius,.045,.601),(a*(radius+.058),.064,.751),(a*(radius+.058),-.087,.75),(a*radius,-.077,.613)],.02,T)
        # Painted enamel badge follows the curved drum rather than floating.
        for j in range(9):
            a=(j-4)*.096
            r=radius*(.818 if s else 1.)+.006
            box(r*sin(a),-r*cos(a),.396,.103*radius,.011,.167 if j not in (0,8) else .129,D,.002,Quaternion((0,0,1),a))
        disk(0,-r-.004,.401,.057,.022,Y if not ash else M)
        return
    trap=k=="trap"
    h=(.389,.526,.434,.315,.568,.488)[design] if trap else (.468,.536,.408,.479,.611,.563)[design]
    d=(.547,.674,.648,.492,.598,.735)[design]
    z=.015 if trap else .126
    top=z+h
    box(0,0,z+h*.5,.859,d-.079,h,C,.047 if s else .014,scale=1.13)
    box(0,0,top,1,d,.056,T,.016)
    box(0,0,top+.031,.911,d-.045,.017,D,.012)
    part("lid",(0,d/2,top+.044))
    rise=(.049,.118,.074,.063,.113,.082)[design]
    if s:
        rings([rect(1-u*.094,d-u*.115,top+.043+rise*v,.039) for u,v in ((0,0),(.119,.5),(.724,.899),(1.,1))],A,(0,0,0))
    else:box(0,0,top+.041+rise/2,1,d+.012,rise,A,.017)
    if trap:
        for x in (-.412,.412):
            for y in (-.171,0,.171):cyl(x,y,top+.05+rise,.026,.031,D,n=6)
        for x in ([-.216,.216] if t==2 else [0]):
            line([(x+u,0,top+.044+rise+v) for u,v in ((-.097,0),(-.097,.069),(.097,.069),(.097,0))],.015,T)
    else:
        for j in range(6):
            box(.133*(j-2.5),0,top+.046+rise,.039,d*.651,.024,C,.008,scale=.81)
        for x in ([-.279,.279] if s else [0]):box(x,-d*.438,top+.063+rise,.209,.069,.044,T,.009)
    for x in (-.361,.361):rod((x-.071,d/2,top+.044),(x+.071,d/2,top+.044),.026,D,12)
    part()
    if trap:
        for a in (-1,1):
            for j in range(2 if t==1 else 1):
                y=(j-.5)*.23 if t==1 else 0
                rod((a*.433,y,h*.594),(a*.572,y,h*.594),.082,S,18)
                rod((a*.557,y,h*.594),(a*.594,y,h*.594),.104,T,18)
                rod((a*.591,y,h*.594),(a*.596,y,h*.594),.074,K,18)
    else:
        for a in (-1,1):
            if design in (2,4):
                box(.489*a,0,z+h*.601,.091,d*.89,.106,T,.013)
                box(.496*a,-d*.45,z+h*.601,.063,.009,.078,K)
            else:
                for y in (-.129,.129):box(.457*a,y,z+h*.5,.079,.109,h*.891,T,.013,shift=.04*a)
            for b in (-1,1):
                box(.366*a,b*(d-.065)*.5,z+h*.5,.041,.076,h*.944,C,.007,shift=.044*a)
        for j in range(4):tread((j%2-.5)*.68,(-1 if j<2 else 1)*(d/2-.074),.077,.077,j)
    label(0,-d*.5+.021,z+h*.56,.399,h*.316)

def cleaning():
    if k in ("ash","barrel","trap","dumpster"):return recycling()
    if k in ("mop","flatmop","broom","vacuum","scrubber","duster","squeegee","canister"):
        mech=k in ("vacuum","scrubber","canister")
        width=.34 if mech else .55 if k=="squeegee" else .252
        if k=="flatmop":width=(.249,.309,.376,.263,.418,.339)[2*t+s]
        if k=="mop":
            if s:
                cyl(0,0,.114,.095,.051,T,.056)
                rod((0,0,.111),(0,0,.176),.037,A)
            if t==2:
                cyl(0,0,.189,.045,.071,T,.021)
                cyl(0,0,.164,.059,.021,A)
            for i in range(19+6*t):
                a=i*2.4; d=.106 if i<16 else .07
                line([(.018*cos(a),.018*sin(a),.15),(d*.68*cos(a+.28),d*.68*sin(a+.28),.053),(d*cos(a),d*sin(a),.011)],.013,[W,M,A][i%3])
            cyl(0,0,.146,.056,.045,C,.029)
        elif k=="duster":
            for i in range(11):oval(.018*cos(i*2),.018*sin(i*2),.05+i*.023,.044,.045,.046,A if i%3 else C)
        elif k=="scrubber":
            cyl(0,0,.046,.195,.088,K)
            cyl(0,0,.114,.18,.066,C,.145)
            part("spin",(0,0,.021))
            for i in range(10):box(.172*cos(i*.628),.172*sin(i*.628),.035,.045,.045,.052,W)
            part()
        else:
            box(0,0,.036,width,.155 if mech else .087,.062 if mech else .046,C,E)
            box(0,-.01,.015,width+.028,.161 if mech else .094,.025,K if k!="flatmop" else M,E)
            if k=="broom":
                for i in range(15):rod((-.114+i*.016,0,.04),(-.143+i*.02,-.045,.007),.012,A if i%2 else O)
            if k=="flatmop":
                # Stitch the washable pad below the rotating yoke. Keep the
                # shaft pivot and floor contact independent of the fringe.
                rod((-.054,0,.058),(.054,0,.058),.019,T,12)
                for sign in (-1,1):
                    box(sign*.048,0,.046,.019,.049,.038,C,.006)
                    box(sign*width*.424,0,.059,.033,.068,.012,T,.004)
                    for j in range(17):
                        x=(j-8)*width*.059
                        box(x,.048*sign,.015,.009,.014,.016,A if j%2 else W,.002)
                if s:
                    for sign in (-1,1):
                        cyl(sign*width*.477,0,.031,.054,.044,C,n=16)
                        cyl(sign*width*.477,0,.014,.061,.026,M,n=18)
                if t==1:
                    for sign in (-1,1):rod((0,0,.123),(sign*width*.391,0,.061),.008,D)
                elif t==2:
                    cyl(0,.027,.176,.041,.182,C,.033,18,q=Quaternion((1,0,0),-.188))
                    cyl(0,.047,.281,.032,.046,D,.017,n=14)
                    disk(0,-.022,.181,.023,.022,L)
                if s or t==2:
                    line([(-.047,.169,.88),(-.077,.185,.968),(0,.194,.99),(.077,.185,.968),(.047,.169,.88),(0,.169,.861),(-.047,.169,.88)],.012,A)
            if mech:
                for j,a in enumerate([-1,1]):tread(.0,a*.088,.055,.052,j)
                box(0,-.085,.045,width*.72,.015,.014,T)
        base=.143 if k=="mop" else .052
        rod((0,0,base),(0,.194,.99),.018 if mech else .012,M if t else O)
        rod((0,.155,.818),(0,.194,.99),.023 if mech else .017,C)
        if mech:
            if k=="canister":
                cyl(0,.24,.21,.17,.328,C,.19)
                cyl(0,.24,.399,.194,.071,D,.134)
                line([(0,.24,.42),(.137,.242,.698),(.1,.167,.731),(0,.096,.482)],.027,K)
            else:
                box(0,.091,.395,.201,.136,.522,D,E,shift=0,q=Quaternion((1,0,0),-.18))
                cyl(0,.015,.391,.083,.342,C,.091,q=Quaternion((1,0,0),-.18))
                label(0,-.083,.373,.154,.103)
            box(0,.175,.937,.167,.057,.048,T,E)
            if t==0:
                box(0,-.031,.358,.202,.145,.056,O,E)
                for j in [-1,1]:disk(j*.072,-.108,.357,.015,.015,D)
                line([(.076,.103,.618),(.152,.092,.307),(.15,.065,.215),(.123,.078,.12)],.013,K)
            if s:
                line([(.077,.143,.693),(.155,.16,.756),(.16,.101,.228),(.102,.066,.163)],.024,T)
            if t==2:
                seg(0,-.093,.512,.083,.017,L)
                box(0,0,.125,.302,.136,.071,T,.031,scale=.81)
                for a in [-1,1]:
                    box(a*.145,-.019,.091,.076,.165,.079,A,.018)
                    box(a*.144,-.107,.092,.052,.014,.025,L)
                disk(0,-.076,.62,.072,.045,T)
                disk(0,-.104,.62,.047,.021,I)
                disk(0,-.117,.62,.024,.011,L)
        if s:
            rod((-.069,.192,.989),(.069,.192,.989),.018,A)
            rod((0,.091,.465),(0,.118,.609),.022,T)
        if t==0:
            for i in range(3):rod((0,.132+i*.01,.691+i*.044),(0,.137+i*.01,.719+i*.044),.02,"eac694")
        else:
            for i in range(t+1):rod((0,.066+i*.007,.338+i*.03),(0,.068+i*.007,.35+i*.03),.022,T)
    elif k in ("sponge","pad","cloth","glove","stack"):
        n=4 if k=="stack" else 1
        for j in range(n):
            h=.145 if k in ("stack","cloth") else .27
            box(0,0,j*h+h*.5,1,.62,h,[C,A,W,C][j],E*2)
            box(0,0,(j+1)*h,.99,.615,.068,T if k!="sponge" else G,E*2)
        if k=="glove":
            for i in range(4):box(.58,-.24+i*.16,.12,.39,.14,.24,C,.054)
        if k=="sponge" or k=="pad":
            for j in range(21):
                cyl(.38*sin(j*7),.245*cos(j*4),.309,.017+.011*(j%3),.013,"356146",n=7)
            for j in range(9):disk(.383*sin(j*7),-.315,.079+.077*(1+cos(j*3)),.022,.013,O)
            if s:box(0,0,.149,1.024,.641,.053,T,.088)
            if t==2:
                for j in range(7):box((j-3)*.114,0,.336,.027,.525,.051,"65ab87",.009)
            elif t==0:
                for j in range(4):box(.336+j*.035,.136,.311,.036,.153,.028,O,.013)
        if k=="cloth":box(.28,0,.164,.087,.63,.148,A)
        label(0,-.32,.09,.32,.1)
    elif k=="spray":
        cyl(0,0,.317,.201,.626,C,.163,ratio=.74)
        cyl(0,0,.678,.163,.124,C,.084)
        cyl(0,0,.759,.094,.073,T)
        box(-.04,0,.866,.397,.133,.148,A,E,scale=.76)
        box(-.278,0,.895,.159,.088,.067,T)
        rod((-.138,0,.82),(-.194,0,.668),.026,K)
        label(0,-.151,.35,.31,.224)
    elif k in ("bucket","bucketplain","bin","wheelbin","hamper","tub","bagbin"):
        wide=k=="tub"
        w=1 if wide else .711
        h=.51 if wide else .76
        if k in ("bucketplain","bagbin"):
            cyl(0,0,.42,.296,.834,C,.363)
            for z in [.14,.655,.849]:cyl(0,0,z,.367 if z>.5 else .325,.053,T)
            cyl(0,0,.886,.315,.02,K)
            if k=="bucketplain":line([(-.32,0,.76),(-.24,0,1.),(.24,0,1.),(.32,0,.76)],.019,S)
            if k=="bagbin":cyl(0,0,.97,.133,.17,K,.062)
            label(0,-.365,.405,.376,.243)
            return
        wheels=k in ("bucket","wheelbin","hamper")
        z=.128 if wheels else .005
        box(0,0,z+h*.5,w*.86,.524,h,C,E,scale=1.13)
        box(0,0,z+h,w,.625,.079,T,E)
        box(0,0,z+h+.045,w*.87,.53,.023,D,E)
        if k=="bucket":
            box(.159,0,.893,.269,.577,.189,A,E)
            rod((.219,0,.918),(.326,0,1.251),.026,K)
            rod((.326,-.144,1.25),(.326,.144,1.25),.034,C)
        elif k not in ("hamper","tub"):
            part("lid",(0,.316,z+h+.047))
            box(0,0,z+h+.08,w,.635,.065,A,E)
            box(0,-.297,z+h+.136,.286,.071,.063,T,E)
            part()
        if wheels:
            for j in range(4):tread((j%2-.5)*w*.68,(-1 if j<2 else 1)*.254,.077,.077,j)
        label(0,-.298,z+h*.51,w*.53,h*.33)

def dock_ramp():
    # Continuous fluted deck with raised guide channels. Both the approach lip
    # and the flat loading end retain their original handling and floor contact.
    def channel(y,d,profile,c):
        n=len(profile)
        v=[(x,y+side*d*.5,z) for side in (-1,1) for x,z in profile]
        fs=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
        fs.extend((i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n))
        piece(v,fs,c)
    channel(0,.673,[(-.5,.007),(.501,.007),(.501,.19),(.427,.19),(-.5,.02)],D)
    channel(0,.672,[(-.5,.02),(.427,.19),(.427,.197),(-.5,.027)],S)
    box(.464,0,.1935,.074,.672,.007,M)
    pitch=Quaternion((0,1,0),-math.atan2(.17,.927))
    count=10+t*2
    for j in range(count):
        a=(j+.55)/count
        x=-.5+.927*a
        z=.028+.17*a
        for side in (-1,1):
            box(x,.168*side,z,.022,.301,.006,D,.004,q=pitch)
            box(x+.005,.168*side,z+.004,.006,.298,.003,M,q=pitch)
    for side in (-1,1):
        y=side*.3495
        channel(y,.028,[(-.497,.007),(.501,.007),(.501,.211),(.433,.211),(-.479,.046)],C)
        # Inlaid reflectors follow the incline, with a bolt at either end.
        for j in range(7):
            x=-.406+j*.129
            z=.0447+(x+.479)*.181
            box(x,y,z,.12,.024,.004,Y if not j%2 else K,q=pitch)
        for j in range(4):
            x=-.244+j*.188
            disk(x,.363*side,.037+j*.012,.011,.004,T)
        for x in (.45,.484):cyl(x,y,.209,.01,.004,T,n=8)
    for i in range(t+1):
        box(.452+i*.013,0,.198,.008,.125,.002,K)

def parking_arm():
    # The housing sits behind the boom so it can swing freely from its
    # original live hinge, all the way to the nearly vertical stop.
    cyl(0,0,.022,.155,.044,D,.143)
    box(0,0,.055,.255,.221,.032,T,.025)
    box(0,0,.216,.203,.177,.302,C,.026 if s else .012,scale=.91)
    box(0,0,.366,.197,.171,.024,D,.012)
    box(0,.058,.411,.173,.051,.116,C,.014)
    box(0,-.087,.214,.146,.012,.229,D,.005)
    box(0,-.095,.214,.131,.009,.211,C,.004)
    for i in range(4):box(0,-.101,.133+i*.014,.085,.006,.007,K)
    disk(.041,-.101,.244,.011,.008,T)
    box(0,-.101,.286,.098,.009,.033,K)
    for i in range(t+1):box(-.032+.031*i,-.107,.286,.015,.005,.014,G)
    for x in [-.109,.109]:
        for y in [-.087,.087]:cyl(x,y,.074,.01,.008,S,n=6)
    design=2*t+s
    rise=(.714,.613,.841,.561,.767,.679)[design]
    cyl(-.045,.076,(rise+.425)/2,.026,rise-.425,D,.02,n=16)
    for z in [.49,.811]:cyl(-.045,.076,z,.039,.023,T,n=16)
    cyl(-.045,.076,rise+.046,.035,.071,Y,.028,n=16)
    cyl(-.045,.076,rise+.0845,.031,.007,K,.021,n=16)
    # Reinforced access hatch, reader, lock cylinder and service raceway.
    for side in (-1,1):
        x=.101*side
        box(x,0,.212,.013,.119,.194,D,.005)
        box(x*1.064,0,.225,.009,.109,.148,S,.004)
        for i in range(7):
            box(x*1.124,.0,.172+i*.017,.009,.094,.009,K,.004)
        for z in (.129,.302):
            for y in (-.041,.041):rod((x,y,z),(x*1.12,y,z),.006,T,6)
        rod((x*.74,.071,.082),(x*.74,.071,.365),.012,S,12)
        for z in (.11,.316):cyl(x*.74,.071,z,.016,.021,T,n=12)
    for side in (-1,1):
        for z in (.126,.305):disk(.055*side,-.103,z,.006,.008,M)
    disk(.041,-.108,.244,.007,.009,K)
    box(-.023,-.104,.232,.055,.028,.052,C,.009)
    box(-.023,-.119,.233,.046,.009,.037,K,.004)
    for i in range(3):
        box(-.023,-.125,.229+i*.007,.013+i*.007,.004,.003,L)
    for j in range(6):
        a=j*tau/6
        rod((-.045+.034*cos(a),.076+.034*sin(a),rise+.008),(-.045+.03*cos(a),.076+.03*sin(a),rise+.083),.003,D,6)
    for z in (rise+.024,rise+.066):cyl(-.045,.076,z,.036,.005,T,n=20)
    if design in (1,3):
        box(-.028,.072,.489,.173,.084,.102,C,.016)
        disk(-.041,.018,.502,.038,.026,K)
        disk(-.041,.002,.502,.022,.009,L)
    part("gate",(0,0,.433))
    if design in (1,4):
        rod((.045,0,.284),(.811,0,.284),.012,T)
        for i in range(5 if not t else 9):
            x=.059+i*.741/(4 if not t else 8)
            rod((x,0,.282),(x,0,.42),.009,D)
    elif design in (2,5):
        disk(.398,-.029,.419,.104 if s else .078,.022,C)
        box(.398,-.044,.419,.123,.012,.033,W,.008)
        if s:
            line([(.05,0,.448),(.458,0,.521),(.825,0,.448)],.012,T)
    elif t==1:
        for i in range(4):
            box(.201+i*.171,0,.352,.111,.022,.137,C,.016,scale=.66)
    box(.42,0,.433,.933,.042,.059,W,.006)
    box(.445,0,.406,.867,.046,.008,D,.004)
    box(.88,0,.433,.013,.05,.061,K,.003)
    for i in range(6):
        x=.095+.137*i
        box(x,0,.435,.071,.046,.055,R,.002,shift=.018 if s else 0.)
        box(x,0,.443,.025,.049,.011,"ffb283")
    disk(0,.003,.433,.035,.053,T)
    disk(0,-.024,.433,.024,.006,D)
    disk(0,-.027,.433,.013,.005,M)
    for j in range(6):
        a=tau*j/6
        disk(cos(a)*.018,-.031,.433+sin(a)*.018,.003,.006,S)
    for side in (-1,1):
        for j in range(6):
            x=.095+.137*j
            box(x,.024*side,.423,.049,.004,.007,W,.002)
        box(.046,.023*side,.434,.073,.009,.067,D,.006)
    part()

def parking_lantern():
    # Tiered plinth, tapered fluted column, glazed cage and rolled eaves.
    cyl(0,0,.024,.155,.048,D,.15,n=24)
    cyl(0,0,.056,.142,.023,T,.118,n=24)
    cyl(0,0,.097,.117,.063,C,.071,n=24)
    cyl(0,0,.155,.067,.058,D,.056,n=20)
    cyl(0,0,.439,.048,.527,C,.026,n=20)
    for i in range(8):
        a=tau*i/8
        rod((.047*cos(a),.047*sin(a),.19),(.028*cos(a),.028*sin(a),.667),.0035,A,6)
    for j in range(t+1):cyl(0,0,.184+j*.017,.052,.008,T,n=20)
    for j in range(4):
        a=pi*.25+pi*.5*j
        cyl(.12*cos(a),.12*sin(a),.055,.011,.014,S,n=6)
    cyl(0,0,.696,.042,.031,D,.057,n=24)
    cyl(0,0,.727,.055,.032,C,.12,n=24)
    cyl(0,0,.751,.126,.019,T,n=28)
    cyl(0,0,.835,.099,.153,"ffdb92",.127,n=32)
    for i in range(8 if s else 6):
        a=tau*i/(8 if s else 6)
        rod((.104*cos(a),.104*sin(a),.758),(.134*cos(a),.134*sin(a),.911),.008,C)
    for z,r in ((.772,.108),(.897,.132)):cyl(0,0,z,r,.009,D,n=32)
    cyl(0,0,.914,.142,.019,C,.16,n=28)
    cyl(0,0,.926,.17,.009,T)
    cyl(0,0,.945,.163,.03,C,.099,n=28)
    cyl(0,0,.964,.104,.011,D,.061,n=24)
    cyl(0,0,.979,.046,.02,T,.023,n=20)

def patio_canopy():
    design=2*t+s
    panels=(8,12,4,10,8,16)[design]
    width=(.487,.414,.592,.483,.503,.443)[design]
    edge=(.821,.764,.895,.712,.846,.818)[design]
    slope=(.134,.204,.078,.265,.123,.137)[design]
    offset=(-.365 if design==4 else 0)
    cyl(offset,0,.024,.149,.048,D,.144,n=24)
    cyl(offset,0,.06,.14,.026,C,.069,n=24)
    cyl(offset,0,.097,.057,.055,T,.039,n=20)
    if offset:
        line([(offset,0,.095),(offset,0,.663),(-.212,0,.793),(0,0,.761),(0,0,.989)],.021,D)
        rod((offset,0,.472),(-.171,0,.787),.012,T)
    else:
        cyl(0,0,.538,.022,.864,D,.016,n=20)
        for z in [.162,.559,.632,.89]:cyl(0,0,z,.034,.024,T,n=20)
    # The folding ribs meet a sliding runner with a separate latch collar.
    runner=.786 if offset else .613
    cyl(0,0,runner,.044,.028,T,.04,n=20)
    cyl(0,0,runner-.024,.031,.021,D,n=18)
    disk(offset,-.026,.593,.027,.036,T)
    rod((offset,-.047,.593),(offset+.061,-.047,.564),.007,S)
    disk(offset+.061,-.061,.564,.012,.044,H)
    cyl(0,0,.984,.025,.054,T,.012,n=20)
    def strip(a,b,c):
        n=len(a)
        piece(a+b,[(j,n+j,n+j+1,j+1) for j in range(n-1)],c)
    for panel in range(panels):
        a=tau*panel/panels+(pi/4 if design==2 else 0)
        b=a+tau/panels
        def gore(u,z,drape=0):
            row=[]
            for j in range(7):
                f=j/6
                p=width*u
                row.append((p*((1-f)*cos(a)+f*cos(b)),p*((1-f)*sin(a)+f*sin(b)),z+drape*sin(pi*f)))
            return row
        tint=C if panel%(3 if design==5 else 2)==0 or design in (0,4) else A
        levels=[gore(.022,edge+slope),gore(.31,edge+slope*(.91 if s else .64),.004),
                gore(.65,edge+slope*(.67 if design in (1,3) else .317),.013),gore(1,edge,.009)]
        drop=(.021,.093,.026,.015,.064,.066)[design]
        levels.extend((gore(1,edge-.009,.009),gore(1,edge-drop,-.026 if s else 0),gore(1,edge-drop-.005,-.026 if s else 0)))
        for lo,hi,hue in zip(levels,levels[1:],[tint,tint,tint,T,tint,A]):strip(lo,hi,hue)
        line([row[0] for row in levels[:4]],.004,T)
        rod((0,0,edge-.019),levels[3][0],.005,D)
        rod((0,0,runner),levels[2][0],.005,S)
        line(levels[-1],.0027,T)
        cyl(width*cos(a),width*sin(a),edge-.006,.006,.018,T,n=8)
    if design in (4,5):
        cyl(0,0,.959,.183,.062,C,.051,n=panels)
        cyl(0,0,.935,.185,.012,T,n=panels)

def cloche(x,y,z,r,metal):
    # Covered dish crest repeated on the projecting sign, menu and fabric banner.
    line([(x+r*cos(a*pi/12),y,z+r*.84*sin(a*pi/12)) for a in range(13)],r*.084,metal)
    rod((x-r*1.25,y,z-r*.13),(x+r*1.25,y,z-r*.13),r*.094,metal)
    disk(x,y,z+r*.96,r*.148,r*.17,metal)

def shop_sign(pickup):
    design=2*t+s
    blade=k=="blade"
    marquee=k=="marquee"
    if k=="board":
        # Leaning easel, swinging pavement frame, cafe menu case,
        # sandwich board, twin-post lectern and hanging slate.
        w=(.475,.58,.616,.512,.647,.491)[design]
        height=(.705,.591,.664,.797,.502,.641)[design]
        z=(.557,.52,.617,.496,.622,.538)[design]
        angle=(-.184,0,-.109,-.274,-.328,0)[design]
        tilt=Quaternion((1,0,0),angle)
        def slate(x,y,u,width,d,h,hue,r=.005):
            p=tilt@Vector((x,y,u))+Vector((0,0,z))
            box(*p,width,d,h,hue,r,tilt)
        slate(0,0,0,w+.065,.052,height+.073,C,.017)
        slate(0,-.028,0,w+.021,.018,height+.025,T)
        slate(0,-.042,0,w,.014,height,"17383f")
        for j in range(5):
            u=(.12-j*.105)*height
            slate(-.103*w,-.056,u,w*(.49+.106*sin(13*j)),.009,.012,W)
            slate(.34*w,-.056,u,.059,.012,.018,T if not s else A)
        cloche(0,-.081+sin(-angle)*.31*height,z+.304*height,.069,T)
        slate(0,-.063,-height*.487,w+.054,.123,.033,C)
        slate(.06,-.084,-height*.442,.101,.016,.014,W)
        for a in (-1,1):
            x=(w/2+.066)*a
            if design in (0,3):
                for sign in (-1,1):
                    rod((x,sign*.226,.015),(x,.084,.912),.023,H if t==0 else C,10)
                    box(x,sign*.226,.026,.061,.069,.052,D,.014)
                rod((x,-.128,.242),(x,.167,.242),.01,T)
                disk(x,.075,.885,.031,.061,T)
            else:
                top=(.91 if s else .693)
                box(x,0,.024,.089,.419,.044,D,.017)
                rod((x,0,.03),(x,0,top),.018,T)
                rod((x,0,z),(x*.79,0,z),.021,T)
                if design==4:
                    rod((x,-.162,.051),(x,0,.306),.015,C)
                    rod((x,.162,.051),(x,0,.306),.015,C)
            if design==5:rod((x*.62,0,.855),(x*.62,0,.984),.011,T)
        if design==1:box(0,0,.904,w+.219,.091,.049,C,.017)
        if design==5:
            line([((w*.5+.066)*cos(a*pi/20),0,.903+.115*sin(a*pi/20)) for a in range(21)],.019,C)
        if design in (2,4):
            box(0,.034,z+.5*height+.071,w+.117,.184,.049,C,.015)
            for a in (-1,1):rod((a*.199,.064,z+.5*height),(a*.199,.064,z+.5*height+.071),.014,D)
        return
    if blade:
        box(.451,0,.367,.073,.193,.733,D,.015)
        box(-.011,0,.724,1,.064,.049,T,.014)
        rod((.412,0,.431),(.188,0,.725),.018,S)
        for x in (-.302,.182):cyl(x,0,.554,.012,.339,D,n=14)
    else:
        if design in (2,4) and k!="banner":
            for a in (-1,1):
                x=a*(.212 if design==2 else .158)
                box(x,0,.025,.164,.236,.049,D,.02)
                box(x,0,.344,.059,.067,.646,T,.013)
                box(x,0,.322,.079,.094,.51 if t==2 else .279,C,.024)
                if k=="sign":
                    # Flanged sockets and captive anchor bolts, visible at curb height.
                    cyl(x,0,.058,.069,.024,S,.051,n=16)
                    cyl(x,0,.079,.049,.019,T,n=16)
                    for side in (-1,1):
                        cyl(x,side*.086,.051,.017,.008,S,n=12)
                        cyl(x,side*.086,.061,.012,.013,T,n=6)
        else:
            cyl(0,0,.029,.153,.058,D,.145,n=24)
            cyl(0,0,.062,.139,.026,C,.091,n=24)
            cyl(0,0,.088,.069,.041,T,.04,n=20)
            for i in range(4):
                cyl(.114*cos(i*pi/2),.114*sin(i*pi/2),.07,.008,.012,S,n=6)
            rod((0,0,.09),(0,0,.971 if k=="banner" else .697),.023,D,16)
            for z in (.131,.435,.476):cyl(0,0,z,.032,.023,T,n=16)
    if k=="banner":
        def fabric(u,v,d=0):
            width=(.291,.354-.326*v**5,.413,.299+.109*sin(pi*v),.308,.219+.147*v)[design]
            high=(.976,.986,.966,.9+.085*sin(u*pi),.964,.975)[design]
            low=(.139,.296-.143*u,.322+.112*(1-abs(2*u-1)),.247-.129*sin(u*pi),.266-.181*(1-abs(2*u-1)),.219+.068*sin(u*pi*3))[design]
            return (.02+u*width,-.019+u*(.033*sin(7*v+3*u)+.009*u)-d,low+(high-low)*v)
        for j,hue in enumerate([C,T,C,A,C,T,C]):
            u1,u2=(0,.047,.078,.19,.77,.925,.956)[j],(.047,.078,.19,.77,.925,.956,1)[j]
            rows=[[fabric(u,v/22) for u in (u1,(u1+u2)/2,u2)] for v in range(23)]
            piece(sum(rows,[]),[(p,p+1,p+4,p+3) for p in range(66) if p%3!=2],hue)
        for v in (0,1):line([fabric(j/12,v) for j in range(13)],.004,T)
        for z in (.326,.551,.883):cyl(0,0,z,.026,.036,T,n=12)
        for v in (.213,.27,.327,.696,.753):
            line([fabric(u,v+.036*(1-abs(u-.48)*4),.007) for u in (.245,.48,.718)],.008,C)
        line([fabric(.484+.169*cos(j*pi/8),.49+.071*sin(j*pi/8),.007) for j in range(17)],.007,C)
        cyl(0,0,.976,.027,.025,T,n=16)
        return
    w=(.541,.493,.709,.424,.624,.659)[design]*(1.24 if blade else 1.19 if marquee else 1.)
    h=(.331,.489,.36,.561,.431,.346)[design]*(1.24 if marquee else 1.)
    if k=="sign" and not pickup:
        w*=1.123
        h*=.79 if design!=3 else .904
    x=-.056 if blade else 0.
    z=.339 if blade else .689
    y=.0 if blade else -.052
    # Build the bezel and its inlay from a shared profile. Direction signs
    # use a pointed blade, while marquees have a roof and exposed lamps.
    def fascia(scale,depth,color):
        if design in (1,5):
            cyl(x,y,z,w*.5*scale,depth,color,n=32,q=Quaternion((1,0,0),pi/2),ratio=h/w)
        else:
            rim=([(-.5,-.5),(-.5,.5),(.5,.5),(.5,-.5)] if design==0 else
                 [(-.5,-.5),(-.5,.5),(.279,.5),(.5,0),(.279,-.5)] if design==2 and k=="sign" else
                 [(-.5,-.5),(-.5,.215),(0,.5),(.5,.215),(.5,-.5)] if design==2 else
                 [(-.5,-.5)]+[(.5*cos(a*pi/18),.16+.34*sin(a*pi/18)) for a in range(18,-1,-1)]+[(.5,-.5)] if design==3 else
                 [(-.5,-.28),(-.5,.28),(-.33,.5),(.33,.5),(.5,.28),(.5,-.28),(.33,-.5),(-.33,-.5)])
            rings([[(x+u*w*scale,Y,z+v*h*scale) for u,v in rim] for Y in (y-depth/2,y+depth/2)],color,(0,0,0))
    fascia(1,.081,C)
    fascia(.922,.096,T)
    fascia(.848,.108,I if design in (0,3) else C)
    for a in (-1,1):
        f=y+a*.061
        if marquee:
            cloche(x,f,z+.018,.091,I if design==1 else W)
            for j in range(3):box(x,f,z-.047-j*.027,.192+.048*(j%2),.012,.011,A)
            for j in range(16):
                ang=j*pi/8
                disk(x+.387*w*cos(ang),f,z+.36*h*sin(ang),.011,.017,Y)
        elif blade:cloche(x,f,z-.037,.118,W)
        elif pickup:
            box(-.087,f,z-.012,.093,.008,.109,T if design in (0,3,4) else A,.014)
            line([(-.117,f,z+.039),(-.116,f,z+.086),(-.059,f,z+.086),(-.057,f,z+.039)],.009,W)
        if k=="sign":
            if design==2:
                for side in (-1,1):
                    disk(-w*.355,f-a*.003,z+side*h*.29,.011,.014,S)
            if not pickup and design in (0,4):
                for dx in (-.068,.068):
                    for dy in (-.074,.074):rod((dx+.043,f,z),(dx-.039,f,z+dy),.018,W)
            else:
                x0=.056 if pickup else 0.
                rod((x0-(.061 if pickup else .131),f,z),(x0+.079,f,z),.015,W)
                for direction in [-1,1]:rod((x0+.089,f,z),(x0+.017,f,z+direction*.072),.014,W)
    if marquee and not s:
        for a in (-1,1):rod((a*w*.481,y,z),(a*w*.481,y,z+h*.616),.017,T)
        box(x,y,z+h*.6,w*1.136,.158,.045,C,.016,scale=.915)
    if not blade and (s or not t):
        for a in (-1,1):
            line([(0,0,.39),(a*.095,0,z-h*.466),(a*.095,y,z-h*.37)],.012,S)

def veranda():
    design=2*t+s
    if k=="awning":
        reach=(.306,.365,.443,.29,.386,.426)[design]
        top=(.224,.341,.166,.316,.202,.373)[design]
        count=(7,12,4,9,1,14)[design]
        rod((-.5,0,top),(.5,0,top),.023,D,14)
        rod((-.493,-reach,.108),(.493,-reach,.108),.012,T,12)
        for a in (-1,1):
            x=a*.428
            box(x,.006,top*.5,.056,.039,top,S,.007)
            line([(x,0,.047),(x*.82,-reach*.493,.072),(x,-reach,.108)],.011,T)
            disk(x*.82,-reach*.493,.072,.018,.028,D)
            rod((x,0,top*.614),(x*.82,-reach*.493,.072),.007,M)
            for z in (.047,top-.039):disk(x,-.016,z,.007,.009,K)
        def point(x,f):
            depth=sin(f*pi*.5) if s else f
            z=cos(f*pi*.5) if s else 1-f
            return (x,-reach*depth,.121+(top-.121)*z)
        for i in range(count):
            hue=A if i%2 else C
            x0=.976*(i/count-.5)
            x1=.976*((i+1)/count-.5)
            levels=[[point(x,j/9) for x in (x0,x1)] for j in range(10)]
            piece(sum(levels,[]),[(j,j+2,j+3,j+1) for j in range(0,18,2)],hue)
            line([row[0] for row in levels],.003,T)
            drop=(.048,.067,.029,.099,.077,.033)[design]
            def seam(j):
                u=j/8
                return (x0+(x1-x0)*u,-reach,.12-drop-(.027*sin(pi*u) if s else 0))
            v=[(seam(j)[0],-reach,.121) for j in range(9)]+[seam(j) for j in range(9)]
            piece(v,[(j+9,j+10,j+1,j) for j in range(8)],hue)
            line(v[9:],.0037,T)
        for x in (-.488,.488):
            if design not in (0,2):
                path=[point(x,j/12) for j in range(13)]
                piece([(x,0,.103)]+path,[(0,j,j+1) for j in range(1,13)],C)
                line(path,.006,T)
        if design==4:
            for i in range(21):disk((i-10)*.043,-reach-.005,.081,.009,.008,Y)
        return
    if k=="heater":
        cyl(0,0,.027,.157,.054,D,.143,24)
        height=(.273,.204,.358,.322,.439,.175)[design]
        cyl(0,0,(height+.05)/2,.123,height-.05,C,.111 if not s else .077,24)
        for z in (.077,height):cyl(0,0,z,.124 if z<.18 else .113,.023,T,n=24)
        cyl(0,0,height+.019,.106,.04,T,.046,n=24)
        if design in (2,5):
            for j in range(4):
                a=j*pi/2+pi/4
                rod((.132*cos(a),.132*sin(a),.04),(.086*cos(a),.086*sin(a),.909),.012,D)
            cyl(0,0,(.905+height)/2,.043,.905-height,Y,.028,n=18)
            for j in range(12):cyl(0,0,height+.061+j*(.828-height)/11,.079,.006,T,n=16)
            disk(0,-.111,height*.59,.026,.026,K)
        else:
            neck=.548 if design==4 else .722
            cyl(0,0,(height+neck)/2,.032,neck-height,S,.027,20)
            if design==4:
                for a in (-1,1):
                    line([(0,0,.529),(a*.17,0,.633),(a*.17,0,.733)],.022,T)
                    box(a*.17,0,.782,.164,.138,.221,C,.019)
                    for j in range(6):box(a*.17,-.069,.719+.025*j,.141,.017,.011,Y)
                box(0,0,.911,.589,.224,.057,T,.026)
                disk(0,-.116,.334,.044,.021,K)
                disk(0,-.13,.334,.032,.016,S)
                box(0,-.14,.35,.008,.006,.018,W)
                for a in (-1,1):
                    box(a*.17,0,.943,.181,.144,.012,D,.013)
                    for j in range(5):box(a*.17+.031*(j-2),0,.951,.014,.123,.009,S,.004)
                return
            cyl(0,0,.737,.107,.088,C,.125,24)
            disk(0,-.123,.744,.021,.018,K)
            cyl(0,0,.838,.089,.14,Y,n=24)
            for z in (.782,.811,.846,.879,.912):cyl(0,0,z,.103,.009,T,n=24)
            for j in range(12):
                a=j*tau/12
                cyl(.102*cos(a),.102*sin(a),.848,.005,.129,D,n=6)
        r=(.214,.148,.175,.276,.214,.117)[design]
        cyl(0,0,.918,r,.025,T,n=32 if s else 8)
        cyl(0,0,.953,r,.056,S,.076,32 if s else 8)
        cyl(0,0,.989,.073,.017,T,.05,20)
        return
    if k=="tree":
        cyl(0,0,.028,.208,.053,D,.18,22)
        cyl(0,0,.059,.153,.033,C,.061,22)
        if design in (2,4):
            w=.269 if design==2 else .196
            for a in (-1,1):
                rod((a*.112,0,.041),(a*w,0,.909),.023,C)
                for j in range(3):
                    x=a*(w-.018*j)
                    rod((x,0,.831-.107*j),(x,-.093,.881-.107*j),.012,T)
                    oval(x,-.093,.881-.107*j,.021,.021,.021,A)
            for z in (.22,.879):rod((-w,0,z),(w,0,z),.018,T)
            if design==4:
                for j in range(5):box(0,(j-2)*.056,.917,.547,.044,.028,O,.004)
            return
        cyl(0,0,.45,.038,.761,O,.027,18)
        for z in (.091,.481,.715,.827):cyl(0,0,z,.048,.022,T,n=16)
        n=(4,6,4,9,4,5)[design]
        for i in range(n):
            a=i*tau/n
            def p(r,z):return (r*cos(a),r*sin(a),z)
            z=.468+.049*i if design==3 else .675
            width=(.184,.235,.179,.151,.22,.261)[design]
            line([p(.02,z),p(.6*width,z+.105),p(width,z+.134),p(width,z+.192)],.015,H)
            oval(*p(width,z+.192),.024,.024,.023,T)
            if design in (1,5):
                line([p(.02,.824),p(.089,.871),p(.125,.961)],.016,C)
                oval(*p(.125,.961),.024,.024,.023,T)
        oval(0,0,.851,.038,.038,.072,C)
        if design==5:
            for i in range(4):
                x=.137*cos(i*pi/2)
                y=.137*sin(i*pi/2)
                rod((x,y,.028),(x,y,.33),.009,T)
            cyl(0,0,.334,.164,.028,C,n=24)
        return
    if k=="rail":
        for a in (-1,1):
            for z in (.123,.562):cyl(.448*a,0,z,.042,.037,C,n=16)
            for x in (-.043,.043):cyl(.448*a+x,0,.055,.009,.018,T,n=6)
        if design in (0,4):
            for i in range(7):
                x=.104*(i-3)
                rod((x,0,.267),(x,0,.586),.012,D)
                box(x,0,.48,.044,.028,.044,T,.004,Quaternion((0,1,0),pi/4))
            box(0,0,.659,.984,.088,.038,O,.017)
            if design==4:
                box(0,0,.728,.988,.175,.119,C,.019,scale=1.08)
                for j in range(15):
                    x=(j-7)*.064
                    oval(x,.033*sin(j),.812,.054,.063,.061+.021*cos(j),G if j%2 else "86be52")
        elif design in (1,5):
            for j in range(3):
                x=(j-1)*.277
                line([(x+.131*cos(i*pi/16),0,.453+.174*sin(i*pi/16)) for i in range(33)],.011,C)
            if design==5:
                line([(.441*cos(i*pi/24),0,.645+.167*sin(i*pi/24)) for i in range(25)],.017,T)
        else:
            if design==2:
                for a in (-1,1):rod((-.412,0,.423+.175*a),(.412,0,.423-.175*a),.019,C)
            else:
                for j in (-1,1):box(.21*j,0,.43,.393,.029,.352,B,.012)
                rod((0,0,.222),(0,0,.641),.014,T)

def street(item):
    if k=="ramp":return dock_ramp()
    if k in ("marquee","sign","board","blade","banner"):return shop_sign(item["id"]=="pickup-zone-sign")
    if k in ("tree","awning","heater"):return veranda()
    if item["id"]=="patio-rail":veranda()
    if k=="kiosk":
        design=2*t+s
        if s:
            cyl(0,0,.035,.181,.07,D,.164,n=24,ratio=.762)
            if t==2:
                for a in (-1,1):
                    line([(a*.087,0,.043),(a*.143,0,.211),(a*.131,.031,.475)],.026,C)
            else:
                cyl(0,.023,.262,.073 if t else .12,.416,C,.114 if t else .072,24)
                for u in (.165,.228,.29):cyl(0,.023,u,.109,.014,A,n=24)
        else:
            box(0,0,.035,.398,.281,.07,D,.043,scale=.89)
            if t==1:
                box(0,0,.291,.337,.253,.472,C,.023)
                for j in range(4):box(0,-.13,.182+.025*j,.216,.015,.013,D,.006)
            else:
                box(0,.032,.269,.194,.134,.443,C,.023,scale=.72)
                box(0,-.035,.26,.148,.013,.308,A,.009)
        box(0,0,.522,.316,.266,.132,C,.022)
        box(0,-.138,.54,.251,.036,.052,K,.007)
        box(-.031,-.181,.523,.131,.084,.006,W,q=Quaternion((1,0,0),.522))
        disk(.089,-.157,.54,.009,.009,G)
        box(0,-.085,.463,.324,.213,.029,T,.009)
        tilt=Quaternion((1,0,0),(-.134,-.439,-.212,-.277,-.421,-.131)[design])
        w=(.318,.463,.365,.279,.548,.391)[design]
        h=(.442,.31,.381,.493,.292,.446)[design]
        def screen(x,y,z,width,d,height,hue):
            center=tilt@Vector((x*w/.318,y,z*h/.442))+Vector((0,.018,.557+h/2))
            box(*center,width*w/.318,d,height*h/.442,hue,.017 if s else .008,tilt)
        screen(0,0,0,.318,.078,.442,T)
        screen(0,-.041,0,.299,.022,.419,K)
        screen(0,-.053,0,.269,.007,.362,I)
        screen(0,-.059,.128,.221,.007,.046,A)
        for j in range(3):
            screen(-.079,-.059,.057-.056*j,.032,.005,.032,L)
            screen(.025,-.059,.057-.056*j,.133,.005,.012,W)
        screen(0,-.059,-.128,.177,.006,.038,G)
        if design in (2,5):
            screen(0,-.049,.225,.349,.14,.022,C)
            for a in (-1,1):screen(a*.155,-.048,.176,.014,.128,.093,C)
        if design==4:
            box(.216,-.023,.529,.106,.192,.073,D,.014)
            box(.216,-.061,.569,.075,.088,.012,L)
        return
    if k=="gate":return parking_arm()
    if k=="lamp":return parking_lantern()
    if k=="parasol":return patio_canopy()
    if k in ("stripe","access","curb","pallet","drain"):
        design=2*t+s
        if k=="pallet":
            n=(6,5,9,7,4,8)[design]
            depth=(.824,.711,.908,.674,.802,.98)[design]
            height=(.128,.179,.114,.156,.214,.143)[design]
            for x in [-.397,0,.397]:
                box(x,0,.012,.125,depth,.024,H if not t else D,.006)
                for y in [-.411*depth,0,.411*depth]:box(x,y,height*.48,.111,.109,height-.035,C,.009)
                box(x,0,height-.022,.125,depth,.023,H if not s else T,.004)
            for j in range(n):
                y=depth*((j+.5)/n-.5)
                box(0,y,height,1,depth*(.787 if s else .887)/n,.035,O if not t and not j%2 else C,.005)
                for x in (-.397,0,.397):
                    for i in (-1,1):cyl(x+.029*i,y,height+.018,.007,.004,D,n=7)
            if t==1:
                for a in (-1,1):
                    box(0,a*depth*.496,height,.992,.02,.078,A,.004)
            if t==2:
                for a in (-1,1):
                    for b in (-1,1):
                        box(a*.456,b*depth*.43,height+.041,.077,.092,.121,A,.013)
                if s:
                    for a in (-1,1):box(.477*a,0,height+.058,.036,depth,.052,T,.007)
        elif k=="curb":
            depth=(.171,.222,.138,.186,.197,.167)[design]
            h=(.123,.139,.109,.085,.156,.171)[design]
            n=1 if design in (0,3,4) else 2 if design in (1,5) else 3
            for j in range(n):
                x=(j+.5)/n-.5
                length=(1-.066*(n-1))/n
                profile=[(0,1,1),(.33,1,1),(.91,.89,.59),(1,.816,.531)] if not s else [(0,1,1)]+[(.192+.808*sin(a*pi/16),.998-.242*(a/8)**2,.193+.807*cos(a*pi/16)) for a in range(9)]
                rings([rect(length*u,depth*v,h*z,.018) for z,u,v in profile],C if t else D,(x,0,0))
                for a in (-1,1):
                    for p in (-1,1):
                        box(x+length*.259*p,a*depth*.42,h*.537,length*.269,.024,h*.614,Y if not t else A,.005,q=Quaternion((1,0,0),.451*a))
                    cyl(x+length*.219*a,0,h,.018,.012,K,n=12)
                    cyl(x+length*.219*a,0,h+.008,.011,.009,S,n=6)
            if n>1:
                box(0,0,.019,.94,depth*.41,.038,D,.013)
            elif t==2:
                for u in (-.316,.316):
                    line([(u-.075,0,h),(u-.069,0,h+.065),(u+.069,0,h+.065),(u+.075,0,h)],.012,T)
        else:
            box(0,0,.006,1,.538,.012,D if k!="access" else B)
            for j in [-1,1]:box(0,j*.257,.015,1,.022,.008,W)
            if k=="drain":
                for i in range(11):box(0,-.25+i*.05,.03,.9,.022,.02,T)
            elif k=="access":
                for i in range(15):rod((.09*cos(i*.4),.09*sin(i*.4),.02),(.09*cos((i+1)*.4),.09*sin((i+1)*.4),.02),.009,W)
                cyl(-.088,0,.02,.027,.02,W)
                line([(-.076,0,.02),(.02,0,.02),(.07,.096,.02)],.009,W)
        if k not in ("pallet","curb"):
            for j in range(t+1):box(-.432+j*.056,0,.032,.025,.206,.014,T)
    elif k in ("open","exit","warning","frame","calendar","menu","binder","clipboard","panel"):
        tall=k=="warning"
        w=.58 if tall else 1.
        if k in ("menu","binder","clipboard","frame","panel"):w=.735
        h=.48 if k in ("exit","open") else .791 if tall else .922
        z=1.-.5*h if tall else .5*h+.016
        if tall:
            for j in [-1,1]:
                for a in [-1,1]:rod((a*w*.46,j*.234,0),(a*w*.46,0,.987),.029,T)
                rod((-w*.46,j*.215,.094),(w*.46,j*.215,.094),.028,T)
        front=-.224 if tall else -.063
        box(0,front+.044,z,w,.083,h,C,E)
        seg(0,front-.003,z,w*.887,h*.88,Y if k=="warning" else W if k in ("calendar","clipboard","menu","binder","frame") else G if k=="exit" else I)
        if k=="exit":
            seg(0,front-.012,z,w*.51,.044,W)
            for a in [-1,1]:rod((.266*w,front-.015,z),(.05*w,front-.015,z+a*.106),.021,W)
        elif k=="warning":
            line([(-.192,front-.025,z-.141),(0,front-.025,z+.183),(.192,front-.025,z-.141),(-.192,front-.025,z-.141)],.017,K)
            seg(0,front-.037,z+.015,.023,.098,K)
            disk(0,front-.038,z-.071,.019,.023,K)
        elif k=="open":
            for x in [-.283,-.096,.094,.284]:seg(x-.065,front-.02,z,.022,.236,Y)
            for a in [-1,1]:
                for x in [-.283,.094]:seg(x,front-.022,z+a*.109,.135,.021,Y)
            for x in [-.283,.284]:seg(x+.065,front-.02,z,.022,.236,Y)
            for j in [0,.106]:seg(-.096,front-.02,z+j,.126,.021,Y)
            seg(-.033,front-.02,z+.055,.022,.112,Y)
            seg(.094,front-.02,z,.133,.021,Y)
            rod((.219,front-.022,z+.103),(.349,front-.022,z-.103),.011,Y)
        else:
            label(0,front-.017,z+h*.21,w*.71,h*.26)
            for i in range(3+t):seg(-.028,front-.014,z-h*(i*.065+.026),w*(.46+.15*(i%2)),.017,D)
        if t==2:
            for j in [-1,1]:
                for i in range(8):disk((i/7-.5)*w*.85,front-.012,z+j*h*.46,.011,.012,Y)
        elif not t:box(-w*.342,front-.038,z-h*.313,.073,.02,.177,O,q=Quaternion((0,1,0),-.46))
        if s:box(0,front,z+h*.49,w*1.04,.118,.049,T,.018)
    elif k in ("post","stand","meter","charger","punch","barrier","rack","rail","ladder"):
        if k in ("barrier","rail","rack","ladder"):
            a=.258 if k=="ladder" else .448
            h=.98 if k=="ladder" else .655
            for j in [-1,1]:
                rod((j*a,0,0),(j*a,0,h),.026,T)
                cyl(j*a,0,.025,.069,.041,D)
                oval(j*a,0,h,.041,.041,.041,C)
            for i in range(6 if k=="ladder" else 1 if k=="barrier" else 2):
                y=h-.043-i*(.151 if k=="ladder" else .37)
                line([(-a,0,y),(0,0,y-(.178 if k=="barrier" else 0)),(a,0,y)],.023,C)
            if k=="rack":
                for x in [-.28,-.14,0,.14,.28]:rod((x,0,.19),(x,0,.612),.019,T)
            return
        if k=="charger":
            design=2*t+s
            w=(.358,.305,.49,.298,.433,.343)[design]
            base=(.512,.377,.26,.41,.301,.477)[design]
            top=(.972,.923,.899,.979,.923,.938)[design]
            if design in (1,5):
                cyl(0,0,.042,.169,.08,D,.152,28)
                cyl(0,0,.226,.111,.357,C,.077,24)
                cyl(0,0,base-.037,.08,.156,T,.137,24)
            else:
                box(0,0,.032,w*.977,.215,.061,D,.024)
                for a in (-1,1):
                    box(a*w*.31,0,base*.56,.059,.126,base,T,.013)
            box(0,0,(base+top)/2,w,.181,top-base,C,.038 if s else .013)
            if s:
                cyl(0,0,top,w*.5,.177,C,n=26,q=Quaternion((1,0,0),pi/2),ratio=.476)
            else:
                box(0,-.037,top,w+.038,.284,.043,T,.015)
            seg(0,-.095,top-.134,w*.794,.187,I)
            # Lightning glyph and charge segments.
            line([(-.009,-.112,top-.067),(-.048,-.112,top-.132),(.018,-.112,top-.132),(-.016,-.112,top-.191)],.011,Y)
            for j in range(3):seg(.067,-.118,top-.171+j*.032,.026,.017,"60f4c4" if j!=2 else S)
            box(0,-.098,base+.071,w*.78,.038,.084,D,.012)
            for j in range(3):disk(.03*j+.034,-.119,base+.071,.011,.014,G if j==1 else M)
            box(-.051,-.119,base+.071,.074,.019,.019,K,.004)
            if design in (2,4):
                for j in range(5):seg(0,-.097,base+.152+j*.022,w*.69,.01,D)
            for sign in ((-1,1) if design in (2,5) else (1,)):
                r=sign*w*.5
                line([(r,0,top-.084),(r*1.332,0,top-.123),(r*1.47,0,.364),(r*1.51,0,.196),
                      (r*1.38,0,.121),(r*1.139,0,.082),(r*.927,-.126,.114),(r*.924,-.148,.192),
                      (r*1.14,-.142,base+.066)],.014,K)
                rod((r*1.14,-.142,base+.066),(r,-.118,base+.188),.024,T)
                rod((r,-.118,base+.188),(r*.875,-.072,base+.194),.031,D,12)
            return
        r=.067 if k in ("post","meter") else .029
        cyl(0,0,.036,.155,.072,D,.123)
        cyl(0,0,.465,r,.868,C,r*.675)
        for j in range(t+1):cyl(0,0,.205+j*.054,r+.019,.023,T)
        if k=="post":
            cyl(0,0,.843,.11,.183,Y,.125)
            cyl(0,0,.953,.17,.072,T,.063)
        else:
            box(0,0,.753,.449,.14,.493,C,E)
            seg(0,-.075,.795,.371,.238,I)
            label(0,-.091,.796,.284,.104)
    elif k=="lights":
        rod((-.5,0,.23),(.5,0,.23),.021,D)
        for i in range(11):
            x=-.45+i*.09
            rod((x,0,.23),(x,0,.1+.042*(i%2)),.005,K)
            oval(x,0,.083+.042*(i%2),.024,.024,.038,Y if i%2 else C)

def small():
    if k in ("fork","spoon","ladle","whisk","peeler","brush","pin","scoop","scraper","scanner","panbrush","stamp","thermo","iron"):
        rod((-.48,0,.067),(.104,0,.067),.042,C,10,.051)
        for j in range(1+t):rod((-.415+.068*j,0,.067),(-.38+.068*j,0,.067),.05,T)
        rod((.034,0,.067),(.285,0,.067),.021,M)
        if k=="fork":
            box(.275,0,.067,.106,.191,.03,T)
            for j in range(4):rod((.297,(j-1.5)*.056,.065),(.524,(j-1.5)*.056,.092),.014,T)
        elif k=="whisk":
            for j in range(6):
                y=.16*cos(j*pi/3); z=.107*sin(j*pi/3)
                line([(.11,0,.105),(.337,y,.112+z),(.51,0,.117)],.012,M)
        elif k=="brush":
            box(.248,0,.15,.411,.208,.054,T,E)
            for i in range(8):
                for j in [-1,0,1]:rod((.065+i*.053,j*.066,.147),(.061+i*.053,j*.079,.009),.026,A)
        elif k=="pin":rod((-.33,0,.103),(.319,0,.103),.105,O,16)
        elif k=="peeler":line([(.093,0,.07),(.268,-.114,.07),(.477,-.123,.07),(.477,.123,.07),(.268,.114,.07),(.093,0,.07)],.021,T)
        elif k in ("scanner","thermo","stamp","iron"):
            box(.22,0,.127,.496,.313,.242,C,E,scale=.86)
            label(.22,-.156,.12,.347,.124)
        elif k in ("panbrush","scraper"):box(.287,0,.075,.4,.487,.056,T,E,scale=.75)
        else:oval(.335,0,.075,.199,.122,.069,T)
    elif k in ("bowl","plate","pot","pan","wok","sheet","sieve","rackpan","bath","basket","cup","kettle","pitcher","mug","jug","presspot","cake","dish","salad"):
        r=.293 if k in ("pan","wok") else .488
        h=.092 if k in ("plate","sheet","dish") else .29 if k in ("pan","wok","salad","bowl","sieve","cake","basket","bath") else .763
        if k in ("sheet","rackpan","basket","bath"):
            box(0,0,.028,1,.65,.055,T,E)
            for a in [-1,1]:
                box(0,a*.324,h*.5,1,.025,h,C)
                box(a*.488,0,h*.5,.024,.637,h,C)
            if k in ("rackpan","basket"):
                for j in range(11):box(-.443+j*.09,0,h+.014,.019,.648,.024,S)
            return
        cyl(0,0,h*.5,r*.664,h,C,r,n=16 if s else 12)
        cyl(0,0,h,r,.058,T)
        cyl(0,0,h+.031,r*.88,.012,W if k in ("bowl","plate","dish","cake") else D)
        if k in ("pan","wok"):rod((.23,0,h*.76),(.741,0,h+.078),.046,A)
        if k in ("cup","mug","jug","pitcher","pot","kettle","presspot"):
            line([(.369,0,.582),(.66,0,.628),(.615,0,.197),(.33,0,.186)],.054,T)
            if k in ("kettle","jug","pitcher"):rod((-.32,0,.386),(-.673,0,.828),.122,T)
        if k in ("kettle","pot","presspot"):
            cyl(0,0,h+.068,r,.088,A,r*.71)
            cyl(0,0,h+.157,.088,.088,K)
        if k in ("salad","dish","cake"):
            if k=="cake":
                cyl(0,0,.469,.342,.258,W)
                cyl(0,0,.603,.354,.035,P)
            if k=="dish":oval(-.066,0,.185,.243,.165,.071,H)
            for i in range(10):oval(.295*cos(i*.63),.261*sin(i*.63),h+(.352 if k=="cake" else .112),.079,.067,.062,R if k=="cake" or i%3==1 else G)
        if t==2:cyl(0,0,h*.895,r*.99,.024,T)
    else:
        stem=k in ("stem","vase","candle","bulb")
        h=.68 if k in ("bottle","soap","ext","vase","bulb","stem") else .85
        glass=k in ("stem","glass","vase","bulb")
        r=.179 if k in ("bottle","ext","strip","candle","vase") else .33
        if k=="pair":r=.195
        for x in ([-.263,.263] if k=="pair" else [0]):
            if stem:
                cyl(x,0,.033,.234,.066,T)
                cyl(x,0,.244,.042,.42,T)
            base=.375 if stem else 0
            cyl(x,0,base+(h-base)*.5,r*.828,h-base,L if glass else C,r,n=18 if s else 10)
            cyl(x,0,h+.04,r,.08,T,.069 if k in ("bottle","vase","soap","ext","bulb") else r*.96)
            if k in ("bottle","vase","soap","ext","bulb"):
                cyl(x,0,.865,.063,.236,T)
                cyl(x,0,.986,.082,.062,A)
            if not glass and not stem:label(x,-r,.385,r*1.468,.226)
            if k=="soap":box(-.1,0,1.02,.326,.087,.083,D)
            if k=="ext":line([(0,0,.96),(.24,0,.9),(.273,0,.319)],.029,K)
            if k=="vase":
                for j in range(3):
                    rod((0,0,.973),((j-1)*.165,0,1.221+j*.052),.012,G)
                    oval((j-1)*.165,0,1.22+j*.052,.089,.069,.091,P if j%2 else R)
            if k in ("candle","lantern"):oval(0,0,.994,.067,.074,.124,Y)
            if k=="roll":cyl(0,0,.94,.116,.024,K)
            if k=="bell":cyl(0,0,.97,.116,.091,T,.064)
            if k=="water":cyl(0,0,1.111,.239,.411,L)
            if k=="shaker":cyl(0,0,.956,.237,.162,S,.126)

def packaged():
    if k in ("carton","bag","hotbag","sack","bread"):
        if k=="bread":
            oval(0,0,.195,.5,.248,.195,O)
            for x in [-.224,-.04,.144,.287]:rod((x-.093,-.131,.321),(x+.047,.127,.334),.022,W)
        else:
            box(0,0,.366,.683,.411,.728,C,E,scale=.825 if k=="sack" else .984)
            box(0,0,.786,.687,.418,.149,A,E,scale=.62 if k in ("carton","sack") else .987)
            if k=="carton":cyl(.125,0,.892,.075,.061,T)
            else:
                for a in [-1,1]:line([(-.154,a*.122,.859),(-.125,a*.122,1),(.125,a*.122,1),(.154,a*.122,.859)],.022,T)
            label(0,-.218,.401,.472,.259)
        return
    h=.174 if k in ("eggs","fish","meat") else .54 if k in ("kit","toolbox","cooler","box","case") else .36
    box(0,0,.022,1,.66,.044,D,E)
    for a in [-1,1]:
        box(.468*a,0,h*.5,.065,.65,h,C)
        if k in ("crate","case","greens","fish","meat"):
            for j in range(3):box(0,.323*a,h*(.201+j*.31),.974,.031,h*.227,O if j%2 else C)
        else:box(0,.323*a,h*.5,.95,.044,h,C)
    if k in ("case","crate","greens","fish","meat","eggs","caddy"):
        if k=="fish":
            for j in range(3):
                y=(j-1)*.19
                oval(0,y,.217,.31,.083,.079,S)
                rod((.214,y,.22),(.416,y,.22),.014,L,5,.081)
                cyl(-.227,y,.28,.016,.013,K)
        elif k=="meat":
            for j in [-1,1]:oval(.18*j,0,.213,.198,.278,.079,P)
        elif k=="caddy":
            for j in [-1,0,1]:
                cyl(j*.264,0,.346,.098,.654,[Y,R,G][j+1])
                cyl(j*.264,0,.736,.1,.149,W,.009)
        else:
            for i in range(5):
                for j in range(3):
                    oval(.181*(i-2),.195*(j-1),h,.097,.1,.125,W if k=="eggs" else [G,"86b751"][i%2] if k=="greens" else [Y,R,G][(i+j)%3])
    else:
        part("lid",(0,.315,h))
        box(0,0,h+.046,1,.698,.095,A,E)
        box(0,-.349,h,.18,.053,.08,T,E)
        if k in ("kit","toolbox","cooler"):line([(-.158,0,h+.09),(-.158,0,h+.218),(.158,0,h+.218),(.158,0,h+.09)],.027,T)
        part()
    label(0,-.354,h*.5,.342,h*.53)
    if k=="kit":
        seg(0,-.394,.282,.128,.184,W)
        seg(0,-.397,.278,.203,.087,W)
    if k=="grate":
        for j in range(4):
            for l in range(11):disk(-.394+l*.081,-.359,.058+j*.08,.024,.016,D)

def break_sofa():
    # Smooth upholstered corners and welt seams, keeping a firm frame.
    def pad(x,y,z,w,d,h,cloth,trim,back=False):
        def contour(spread,lift):
            a,b=spread*w*.5,spread*d*.5
            r=min(a,b)*(.3 if s else .18)
            row=[]
            for j,(sx,sy) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
                for i in range(4):
                    angle=j*pi*.5+i*pi/6
                    row.append((sx*(a-r)+r*cos(angle),sy*(b-r)+r*sin(angle),lift*h))
            return row
        q=Quaternion((1,0,0),pi*.5-.11) if back else None
        rings([contour(w,z) for w,z in ((.86,-.5),(.97,-.38),(1,-.17),(1,.21),(.96,.4),(.84,.5))],cloth,(x,y,z),q)
        rings([contour(1,.185),contour(1.008,.214),contour(1,.248)],trim,(x,y,z),q)
    # Capped feet meet the floor on the same plane as the old angled legs.
    for side in (-1,1):
        for end in (-1,1):
            x,y=side*.437,end*.186
            foot=-.00660298764705658
            cyl(x,y,foot+.01,.036,.02,D,n=16)
            cyl(x,y,.064,.027,.105,H,.045,n=12)
            cyl(x,y,.1,.046,.016,T,n=16)
    box(0,0,.131,.949,.462,.061,H,.026)
    box(0,0,.166,.96,.463,.024,T,.014)
    box(0,0,.203,.984,.495,.067,C,.032)
    box(0,.213,.436,.949,.099,.514,C,.037,scale=.986)
    for side in (-1,1):
        box(side*.448,-.009,.302,.104,.454,.268,C,.026)
        pad(side*.441,-.012,.434,.113,.445,.095,A,T)
        if t>0:box(side*.446,-.239,.32,.052,.012,.164,A,.005)
    count=3 if s else 2
    w=.78/count
    for i in range(count):
        x=(i-(count-1)*.5)*w
        pad(x,-.041,.281,w-.006,.409,.115,C,A)
        pad(x,.128,.505,w-.004,.35,.116,C,A,True)
        if t:
            for j in range(t):
                disk(x+(j-(t-1)*.5)*.104,.069,.501,.013,.011,T)
    if t==2:
        for side in (-1,1):
            pad(.286*side,-.021,.429,.176,.172,.083,A,C,True)
            disk(.286*side,-.064,.429,.011,.008,C)

def furniture():
    if k=="sofa":return break_sofa()
    if k=="bench":
        style=2*t+s
        arm=style in (0,3,4,5)
        depth=(.148,.171,.151,.181,.172,.193)[style]
        back=(.539,0,.479,.611,.552,.467)[style]
        for x in (-.391,.391):
            if style in (0,3):
                for sign in (-1,1):
                    rod((x,sign*.149,.02),(x,sign*.105,.231),.023,D,10)
                    cyl(x,sign*.149,.016,.035,.032,T,n=12)
            elif style in (2,4):
                box(x,0,.122,.092,depth*1.88,.24,C,.017,scale=.884)
                box(x,0,.022,.102,depth*2,.041,T,.008)
            else:
                line([(x,.143,.221),(x,-.106,.222),(x,-.146,.193),(x,-.135,.042),
                      (x,-.107,.028),(x,.171,.028)],.024,T)
            box(x,0,.206,.05,.344,.036,T,.008)
            if back:rod((x,depth*.773,.22),(x,depth+.048,back-.021),.019,D,10)
            if arm:
                line([(x,-.114,.227),(x,-.121,.324),(x,-.091,.359),(x,depth+.02,.368)],.015,T)
                box(x,.016,.367,.054,.242,.026,H if style==0 else C,.013)
        rod((-.39,0,.145),(.39,0,.145),.016,D)
        for i in range(5):
            y=(i-2)*depth*.412
            box(0,y,.249+.49*y*y,1,depth*.39,.042,O if i%2 and not t else C,.007)
            for x in (-.391,.391):cyl(x,y,.271+.49*y*y,.006,.006,T,n=8)
        if style in (0,2):
            for i in range(3):
                box(0,depth*.88+i*.022,.317+i*(back-.366)/2,.99,.041,.065,C if i!=1 else O,.009,q=Quaternion((1,0,0),-.178))
        if style in (3,4):
            for j in range(13):
                x=(j-6)*.069
                h=back-.29+(.045*cos(x*pi*2) if s else 0)
                box(x,depth+.011,.271+h*.5,.061,.045,h,A,.008,Quaternion((1,0,0),-.182))
            line([((j-10)*.047,depth+.045,back+(.045*cos((j-10)*.047*pi*2) if s else 0)) for j in range(21)],.023,T)
        if style in (4,5):
            for u in (-1,1):
                box(u*.182,0,.294,.348,.293,.073,A,.032,scale=.94)
                if s:box(u*.182,depth,.394,.35,.091,.191,A,.027,q=Quaternion((1,0,0),-.17))
            box(0,0,.331,.037,.322,.132,T,.009)
        if back and style not in (3,4):box(0,depth+.041,back-.013,1,.056,.035,T,.011)
        return
    if k in ("booster","highchair"):
        h=.607 if k=="highchair" else .276
        design=2*t+s
        if k=="highchair" and design in (1,4):
            if s:
                cyl(0,0,.043,.475,.078,C,.371,20,ratio=.636)
                cyl(0,0,.329,.102,.566,T,.138,n=20)
            else:
                for a in (-1,1):
                    box(a*.388,0,h/2,.092,.394,h,C,.019,scale=.762)
                    box(a*.388,0,.037,.123,.621,.073,T,.015)
        else:
            for j in [-1,1]:
                for i in [-1,1]:
                    spread=(.192,.23,.319,.271,.273,.379)[design] if k=="highchair" else .186
                    rod((.437*i,spread*j,0),(.386*i,.162*j,h),.033,T)
            if k=="highchair" and s:
                for a in (-1,1):rod((.437*a,-spread,.034),(.437*a,spread,.034),.029,C)
        box(0,0,h,1,.495,.122,C,E)
        if k=="highchair" and design==2:
            for j in range(7):box((j-3)*.142,.206,h+.241,.069,.06,.444,C,.015)
            box(0,.206,h+.466,.974,.081,.082,A,.021)
        elif k=="highchair" and s:
            cyl(0,.205,h+.202,.486,.128,C,n=26,q=Quaternion((1,0,0),pi/2),ratio=.712 if t else .521)
        else:box(0,.206,h+.193,.975,.113,.448,C,E)
        for j in [-1,1]:box(j*.431,0,h+.093,.098,.435,.176,A,E)
        if k=="highchair":
            box(0,-.241,h+.216,.855 if not s else 1.141,.222 if not t else .313,.055,T,E)
            box(0,-.241,h+.244,.791,.189,.012,W,.016)
            box(0,-.213,h+.135,.072,.068,.154,D,.018)
            box(0,-.185,h*.49,.824,.161,.042,H,.015)
            if design==1:
                rod((0,0,.27),(0,-.21,.27),.027,S)
                rod((-.362,-.21,.27),(.362,-.21,.27),.02,S)
            else:
                depth=.161 if design==4 else .162+.56*(spread-.162)
                for a in (-1,1):
                    rod((a*.402,-depth,.27),(a*.402,depth,.27),.021,S)
            for x in (-.416,.416):
                disk(x,-.222,h+.093,.037,.019,T)
            box(0,.134,h+.243,.627,.078,.241,A,.033)
            for a in (-1,1):
                line([(a*.22,.107,h+.3),(a*.159,.062,h+.205),(0,.013,h+.081)],.018,D)
            box(0,.009,h+.091,.085,.053,.048,T,.008)
        if t==2:
            for i in range(5):disk((i-2)*.187,.128,h+.272,.018,.03,T)
    elif k in ("jack","cart","shelf","trolley"):
        for j in range(2 if k=="trolley" else 4):tread((j%2-.5)*.639,(-1 if j<2 else 1)*.236,.072,.072,j)
        if k=="jack":
            for j in [-1,1]:box(0,j*.176,.118,1,.123,.083,C,E)
            rod((-.392,0,.116),(-.537,0,.837),.038,K)
            box(-.537,0,.846,.053,.391,.063,T)
        elif k=="trolley":
            box(0,0,.111,.78,.487,.074,T)
            for j in [-1,1]:rod((j*.287,.122,.11),(j*.287,.211,.971),.034,C)
            rod((-.298,.211,.967),(.298,.211,.967),.037,T)
        else:
            for a in [-1,1]:
                for b in [-1,1]:rod((a*.41,b*.218,.116),(a*.41,b*.218,1.),.02,T)
            for j in range(3+(k=="shelf")):box(0,0,.172+j*(.26 if k=="shelf" else .357),.891,.528,.061,A if j%2 else C,E)
            label(0,-.271,.179,.298,.061)
    elif k in ("clock","timer","vent","fan","alarm","bulb"):
        if k=="fan":
            cyl(0,0,.045,.265,.082,D)
            cyl(0,0,.38,.046,.704,T)
        r=.329 if k=="fan" else .46
        z=1.-r
        disk(0,0,z,r,.17,C)
        disk(0,-.096,z,r*.914,.036,T)
        disk(0,-.121,z,r*.808,.031,W if k in ("timer","clock") else I)
        part("rotor",(0,0,z))
        if k in ("clock","timer"):
            for a in [.5,2.69]:rod((0,-.15,z),(.226*cos(a),-.15,z+.292*sin(a)),.017,K)
        else:
            for i in range(3+t):
                a=tau*i/(3+t)
                box(cos(a)*r*.411,-.158,z+sin(a)*r*.411,r*.736,.038,r*.319,A,E,q=Quaternion((0,1,0),-a))
        disk(0,-.181,z,.064,.053,C)
        part()
    elif k in ("sink","tap","draft","fountain","dispenser","brew","mix","processor","grinder","blender","press","slice","hob","grill","sealer","toaster","warm","hood"):
        box(0,0,.062,.877,.637,.107,D,E)
        if k in ("sink","tap","draft","fountain","dispenser","brew"):
            box(0,0,.185,.907,.661,.172,M,E)
            box(0,0,.275,.723,.511,.033,I,E)
            if k in ("tap","sink","draft"):
                line([(0,.254,.258),(0,.254,.853),(0,.027,.962),(0,-.124,.879),(0,-.124,.776)],.036,T)
                for a in [-1,1]:cyl(a*.217,.234,.31,.058,.093,R if a==1 else B)
            else:
                box(0,.247,.583,.813,.141,.764,C,E)
                box(0,0,.792,.88,.634,.292,C,E)
                for j in range(2+t):cyl(.195*(j-.5-t*.5),-.133,.586,.058,.17,T,.024)
                label(0,-.328,.796,.586,.144)
                if k=="brew":cyl(0,-.088,.428,.149,.266,H,.104)
        elif k in ("hob","grill","sealer","toaster","warm","hood"):
            box(0,0,.203,.974,.702,.237,C,E)
            if k in ("warm","hood"):
                for a in [-1,1]:rod((a*.427,.147,.314),(a*.427,.147,.886),.033,T)
                box(0,0,.873,1,.646,.197,D,E,scale=.698)
                for i in range(4):cyl((i-1.5)*.221,0,.716,.098,.109,Y if k=="warm" else S,.069)
            elif k=="hob":
                for x in [-.207,.207]:cyl(x,0,.337,.18,.036,K)
            elif k=="toaster":
                for j in range(2+s):box(0,(j-.5-s*.5)*.205,.333,.711,.097,.033,K)
            else:
                for i in range(13):box((i-6)*.069,0,.351,.037,.633,.059,K)
                if k=="sealer":box(0,.142,.424,.86,.352,.126,A,E)
            for j in range(2+t):disk(-.342+.139*j,-.377,.207,.044,.037,T)
        else:
            box(-.241,0,.477,.247,.481,.753,C,E)
            if k in ("mix","press"):
                box(0,0,.846,.813,.508,.198,C,E)
                cyl(.186,0,.335,.176,.419,S,.287)
                cyl(.186,0,.688,.047,.303,T)
            elif k=="slice":disk(.064,-.113,.547,.334,.124,S)
            else:
                cyl(0,0,.237,.32,.249,C,.22)
                cyl(0,0,.624,.21,.552,L if k!="grinder" else H,.31,n=10)
                cyl(0,0,.926,.33,.062,T)
                for j in range(4):seg(0,-.243-j*.016,.458+.083*j,.066,.014,W)
            label(-.226,-.269,.652,.189,.135)
    else:
        # Refrigeration, line cabinets, office electronics and wall units.
        tall=k in ("fridge","freezer","ice","locker","boiler")
        h=.988 if tall else .444 if k in ("drawer","chest","icebox","microwave","oven","unit","caseglass","scale","printer","router") else .776
        w=.56 if tall else 1.
        d=.57 if tall else .666
        if k in ("screen","computer","card","phone","speaker","pager","radio","lampwall","exit","paper","handdryer","punch"):d=.228
        if k in ("screen","computer"):
            box(0,0,.051,.59,.375,.082,D,E)
            cyl(0,0,.209,.064,.331,T)
            h=.586
        base=.263 if k in ("screen","computer") else .057
        box(0,0,base+h*.5,w,d,h,C,E)
        box(0,0,base+.013,w*.98,d+.024,.067,K,E)
        box(0,0,base+h,w+.022,d+.032,.045,T,E)
        y=-d*.5-.009
        if k in ("washer","dryer","safe","speaker"):
            disk(0,y,base+h*.489,h*.376,.065,T)
            disk(0,y-.046,base+h*.489,h*.303,.054,I)
            part("rotor",(0,y,base+h*.489))
            disk(0,y-.088,base+h*.489,h*.132,.045,A)
            if k=="safe":
                for angle in [0,1,2]:box(0,y-.107,base+h*.489,.351,.038,.025,S,q=Quaternion((0,1,0),angle))
            else:disk(.108,y-.088,base+h*.54,.047,.014,L)
            part()
        elif k in ("fridge","freezer","locker","chest","microwave","oven","drawer","changer","caseglass","icebox","ice"):
            part("door",(-w*.47,y,base))
            box(0,y,base+h*.477,w*.935,.045,h*.773,A,E)
            if k in ("microwave","oven","caseglass","fridge"):
                seg(0,y-.031,base+h*.483,w*.757,h*.611,I)
                for j in range(2+t):seg(0,y-.046,base+h*(.242+j*.139),w*.741,.012,L)
            elif k=="locker":
                for j in range(3):seg(0,y-.043,base+h*(.614+j*.054),w*.498,.026,K)
            box(w*.367,y-.059,base+h*.553,.038,.054,h*.299,T,.01)
            part()
        elif k=="unit":
            for j in range(7):seg(0,y,base+.091+j*.038,.88,.022,K)
        elif k in ("printer","ticket","paper","handdryer","scale","router"):
            seg(0,y,base+h*.451,w*.74,h*.188,D)
            if k in ("printer","ticket","paper"):box(0,y-.146,base+h*.455,w*.52,.298,.031,W)
            if k=="router":
                for a in [-1,1]:rod((a*.388,0,.331),(a*.469,0,.792),.015,K)
            if k=="scale":cyl(0,0,base+h+.036,.331,.055,M)
        else:
            seg(0,y,base+h*.507,w*.856,h*.71,I)
            for j in range(4):seg(-.094,y-.012,base+h*(.331+j*.117),w*(.37+.18*(j%2)),.029,L if j%2 else A)
            if k in ("phone","card"):
                for j in range(9):disk(-.158+j%3*.169,y-.018,.17+.074*(j//3),.029,.038,T)
        label(-w*.219,y-.036,base+h*.928,w*.283,h*.106)
        for j in range(1+t):disk(w*.349-j*.069,y-.035,base+h*.933,.019,.027,G if j else Y)

# Preserve both footprints in the editor. The server reserves a 2.0, 1.5 or
# 1.25 m square respectively. The fourth pigment byte matches OutdoorSurfaces.
LAND_SIZE={
    "Tree":((1.5625,1.5414,2.88),(1.4549,1.5689,2.88)),
    "Rock":((1.45,1.1971,.7924),(1.45,1.2713,.844)),
    "Debris":((1.1578,1.16,.5986),(1.0902,1.16,.6003))
}
def surface(h,kind):return h+f"{(kind+1)*8:02x}"

def strata(at,span,turn,profile,kind,n=10,ruffle=0):
    # Build contiguous rings with matching strata even where a face slopes.
    # The varying outline is shared vertically for deliberate plane breaks.
    layers=[];tones=[]
    u,v=cos(turn),sin(turn)
    for height,width,lean,color in profile:
        loop=[]
        for j in range(n):
            a=tau*j/n
            r=width*(1+.084*sin(3*a+turn)+.056*cos(4*a-turn))
            x=r*cos(a)*span[0];y=r*sin(a)*span[1]
            z=height+lean*(r*cos(a-.29)+.32*sin(3*a+turn))
            if ruffle:z+=ruffle*width*(j%2)*sin(pi*height)
            loop.append((x*u-y*v,x*v+y*u,z*span[2]))
            tones.append(rgb(surface(color,kind)))
        layers.append(loop)
    rings(layers,profile[0][3],at)
    parts[current][2][-len(tones):]=tones

def outcrop():
    # Cool limestone and iron-rich sandstone, each with a narrow mineral seam.
    dark,mid,light,vein=(("575462","807d82","c2b4a4","d4c2a1"),
                         ("6c5755","aa8265","d9b37e","efcc96"))[s]
    field=([(0,.12,.43,.42,.80,2.44),(-.42,-.10,.30,.23,.52,-.72),
            (.35,-.22,.31,.26,.38,.82),(-.04,-.37,.22,.15,.18,2.53)],
           [(-.22,-.03,.44,.45,.77,-.35),(.28,.18,.40,.31,.53,2.13),
            (.18,-.26,.32,.24,.32,1.04),(-.37,.31,.19,.14,.21,.14)])[s]
    for i,(x,y,w,d,h,angle) in enumerate(field):
        seam=.405+.108*sin(3.6*i+s)
        tilt=.077*cos(angle)
        strata((x,y,0),(w,d,h),angle,[(0,.79,0,dark),(.12,.98,.026,mid),
            (seam,.98,tilt,mid),(seam+.009,.963,tilt,dark),(seam+.013,.98,tilt,vein),
            (seam+.026,.997,tilt,vein),(seam+.031,.997,tilt,mid),
            (.77,.92,-.089,mid),(.89,.87,-.142,light),(1,.52-.05*(i%2),-.20,light)],6,9)
    # Small chips on the perimeter break up the footprint.
    for j in range(9):
        a=2.4*j+s
        r=.036+.01*(j%4)
        strata((.54*cos(a),.44*sin(a),0),(r*1.48,r,r*1.29),a*.73,
               [(0,.86,0,dark),(.51,1,.09,mid),(1,.53,.14,light)],6,6)

def bough(at,span,angle,hues):
    a,b,c=hues
    strata(at,span,angle,[(0,.47,0,a),(.23,.91,-.11,a),(.45,1,.08,b),
            (.82,.78,-.04,b),(1,.33,.05,c)],0,10,.18)

def sapling():
    # Flared roots and an off-axis fork under either a deciduous crown or a fir.
    bark=surface("79503d",4)
    strata((0,0,0),(.17,.155,2.20),.75,[(0,1.35,0,"4c3432"),(.08,.94,.018,"704633"),
        (.29,.74,.04,"916342"),(.43,.81,.01,"7b4f33"),(.47,.72,.008,"9b7149"),
        (.65,.56,-.03,"66402e"),(1,.20,.01,"68412f")],4,11)
    for j in range(6):
        a=j*2.39
        u,v=cos(a),sin(a)
        tip=(.38*u,.38*v,.026)
        rod(tip,(.07*u,.07*v,.19),.026,bark,7,.089)
        rod(tip,(.46*u,.44*v,.012),.026,bark,6,.01)
        p=(.025*u,.025*v,.95-.28*s+.11*j)
        elbow=(.22*u,.22*v,p[2]+.23)
        rod(p,elbow,.074,bark,8,.047)
        rod(elbow,(.45*u,.45*v,elbow[2]+.27),.047,bark,7,.022)
        rod(elbow,(.31*u-.13*v,.31*v+.13*u,elbow[2]+.32),.038,bark,6,.014)
    # Vary the bark around its axis. Two healed branch collars sit outside
    # the contour, facing different directions around the trunk.
    for a,h in [(-1.8,.68),(.83,.45)]:
        u,v=cos(a),sin(a)
        rod((0,0,h-.1),(.147*u,.147*v,h),.075,bark,9,.052)
        rod((.143*u,.143*v,h-.004),(.152*u,.152*v,h+.004),.045,surface("ae7946",4),9,.041)
        rod((.151*u,.151*v,h+.002),(.154*u,.154*v,h+.005),.027,surface("694232",4),8,.026)
    if s:
        # Discrete sweeps of low, pendant sprays. Stagger tiers to keep
        # negative space between branch tips from a pedestrian's viewpoint.
        for j,(h,r,hues) in enumerate([
            (.85,.77,("184a44","29725a","67944e")),(1.31,.62,("1f5b4f","3b8364","7fa44f")),
            (1.73,.48,("255f4c","57965a","9ab94e")),(2.12,.33,("337457","73a54e","b7c961"))]):
            a,b,c=hues
            strata((0,0,h),(r*.76,r*.76,1.-.08*j),j*1.51,
                   [(0,.56,0,a),(.21,1,.06,b),(.7,.48,.08,b),(1,.08,0,c)],0,14,.21)
            for i in range(7-j):
                angle=tau*i/(7-j)+.33+j*.92
                # Broad at the eaves, tapering inwards towards the next tier.
                layers=[(0,.22,0,a),(.16,.87,.09,a),(.35,1,.18,b),(.58,.69,.12,c),(1,.15,.02,c)]
                strata((r*.56*cos(angle),r*.56*sin(angle),h-.12+.083*cos(i*3.1)),
                        (r*.41,r*.29,.62-.095*j),angle,layers,0,7,.16)
    else:
        for i in range(7):
            a=i*2.39
            bough((.435*cos(a),.43*sin(a),1.36+.076*i),(.418,.362,.79),a,
                  [("265747","478150","99ac4b"),("335f44","679143","b0bf5e")][i%2])
        bough((-.08,.06,1.87),(.57,.54,1.02),1.36,("467042","8eac43","c5d164"))
        for j in range(8):
            a=j*1.58
            bough((.63*cos(a),.565*sin(a),1.56+.09*j),(.16,.19,.32),a,
                  ("41714b","699847","bed062"))
    # Low shoots around the roots, leaving a clear view of the fork.
    for j in range(5):
        a=j*2.32+.6
        for n in range(3):
            turn=a+.68*(n-1)
            u,v=cos(turn),sin(turn)
            d=.105 if n!=1 else .065
            piece([(0,0,0),(u*d-v*.045,v*d+u*.045,.08),(u*d,v*d,.11),
                   (u*d+v*.045,v*d-u*.045,.08),(u*d*1.5,v*d*1.5,.26-.051*abs(n-1))],
                  [(0,2,1),(0,3,2),(1,2,4),(2,3,4),(0,1,4),(0,4,3)],
                  surface(["548145","93ab4e","78a14a"][n],0),loc=(.23*cos(a),.23*sin(a),0))

def landform():
    if k=="Tree":return sapling()
    if k=="Rock":return outcrop()
    flip=-1 if s else 1
    for j,(x,y,a) in enumerate([(-.24,.005,.77),(.04,-.10,.17),(.3,-.1,-.86),(-.08,-.31,-.65),
                                 (.265,.187,.31),(.072,.02,1.43),(-.32,-.24,-.83)]):
        box(x,y*flip,.06,.246,.146,.12,surface(["8e4935","b76649","ab9a8a"][j%3],6),.016,q=Quaternion((0,0,1),a*flip))
    for j,angle in enumerate([.16,-.41,.095,.51]):
        turn=angle*flip
        box(.012,.005,.15+j*.060,.91,.124,.06,surface([O,H,"dfb980",D][j],4),.01,q=Quaternion((0,0,1),turn))
        for d in (-.39,.39):
            cyl(.012+d*cos(turn),.005+d*sin(turn),.18+j*.060,.009,.005,surface(S,9),n=8)
    # A scuffed paint tin on the ground with a rolled lip and hinged bail.
    x,y=-.26,.323*flip
    cyl(x,y,.12,.099,.234,surface(R if s else Y,5),.119,16)
    cyl(x,y,.11,.114,.071,surface("f4dbab",5),.115,16)
    for z,r in ((.006,.103),(.224,.122),(.238,.119)):
        cyl(x,y,z,r,.012,surface(S,9),n=16)
    cyl(x,y,.24,.11,.013,surface(D,9),n=16)
    line([(x+.123*cos(i*pi/12),y,.194+.133*sin(i*pi/12)) for i in range(13)],.005,surface(M,9))

def build(item,index):
    global parts,current,pivots,t,s,C,A,T,E,k
    parts=defaultdict(lambda:([],[],[]))
    pivots={}
    part()
    k=item["recipe"]
    t,s=divmod(index,2)
    C,A,T=finish(item,index)
    E=.008 if not s else .045
    if k in ("Tree","Rock","Debris"):landform()
    elif item["id"] in casework.CASEWORK:
        casework.build(item["id"],index,(C,A,T),(box,cyl,disk,rod,line,part,rings,rect))
    elif item["bay"]=="personal" or k in FLEET:motor_car(index,item["bay"]=="personal")
    elif k in ("bike","scooter"):cycle()
    elif k in "mop flatmop broom vacuum scrubber duster squeegee canister sponge cloth stack glove pad spray bucket bucketplain bin barrel wheelbin hamper dumpster tub ash trap bagbin".split():cleaning()
    elif k in "stripe access ramp curb pallet drain sign marquee blade open exit banner warning board frame calendar mirror menu binder clipboard panel gate lamp post heater parasol stand tree meter charger punch kiosk barrier rack rail ladder awning lights".split():street(item)
    elif k in "fork spoon ladle whisk peeler brush pin scoop scraper scanner panbrush stamp thermo iron bowl plate pot pan wok sheet sieve rackpan bath basket cup kettle pitcher mug jug presspot cake dish salad bottle jar can spice strip candle bulb stem glass vase water bell soap ext pair roll lantern shaker".split():small()
    elif k in "carton bag hotbag sack bread eggs fish meat kit toolbox cooler box case crate greens caddy grate".split():packaged()
    else:furniture()
    part()
    # Side variations also change aspect, edge profile and base construction.
    if item["bay"]!="personal" and k not in FLEET and k not in ("bike","scooter") and item["id"] not in casework.CASEWORK:
        if k in "rack rail barrier ladder shelf cart trolley jack pallet ramp mop flatmop broom squeegee vacuum canister scrubber bucket bucketplain warning board spray brush duster pin whisk fork spoon".split():
            pass
        elif k in "bottle jar can strip candle bulb stem glass vase water bell soap ext pair roll lantern shaker mug bowl plate sieve pot pan wok cup kettle jug pitcher presspot salad dish cake".split():
            r=.162 if k in "bottle strip candle ext vase".split() else .24 if k in "pan wok".split() else .312
            if k in ("stem","vase","candle","bulb"):r=.216
            if k=="pair":r=.158
            for x in ([-.263,.263] if k=="pair" else [0]):
                for j in range(1+t):cyl(x,0,.024+.021*j,r*(1.05 if s else 1),.02,T if j%2==0 else A,n=18 if s else 8)
        elif k in "sponge pad stack cloth glove".split():
            for j in range(1+t):box(.214+j*.064,0,.099,.028,.646,.182,T)
        elif k in "carton bag hotbag sack kit toolbox cooler box case crate greens caddy grate eggs fish meat".split():
            for a in [-1,1]:
                for j in range(1+t):
                    x=a*(.274-.034*j if k in "carton bag hotbag sack".split() else .422-.044*j)
                    box(x,0,.058,.023,.46 if abs(x)<.3 else .717,.096,T)
    low=[min(p[j] for vs,_,_ in parts.values() for p in vs) for j in range(3)]
    high=[max(p[j] for vs,_,_ in parts.values() for p in vs) for j in range(3)]
    aspect=(1.,1.,1.) if not s or item["bay"]=="personal" or k in FLEET else (.984,1.045,1.048)
    if k=="highchair":aspect=((.577,.524,.69,.556,.657,.6)[index]*aspect[0],aspect[1],aspect[2])
    if k in LAND_SIZE:aspect=tuple(dim/(b-a) for a,b,dim in zip(low,high,LAND_SIZE[k][s]))
    scale=item["metres"]/max((b-a)*u for a,b,u in zip(low,high,aspect))
    origin=[(a+b)/2 for a,b in zip(low,high)]
    origin[2]=low[2]
    def world(v):return tuple((v[j]-origin[j])*aspect[j]*scale for j in range(3))
    return {name:([world(p) for p in vs],fs,cs,world(pivots[name])) for name,(vs,fs,cs) in parts.items()}

def gltf(p):return (p[0],p[2],-p[1])
def glb(item):
    automotive=item["bay"]=="personal" or item["recipe"] in FLEET
    data=bytearray()
    meshes=[];nodes=[];views=[];attrs=[];roots=[]
    def accessor(blob,kind,count,typ,**more):
        views.append(dict(buffer=0,byteOffset=len(data),byteLength=len(blob)))
        data.extend(blob)
        data.extend(b"\x00"*((-len(data))%4))
        attrs.append(dict(bufferView=len(views)-1,componentType=kind,count=count,type=typ,**more))
        return len(attrs)-1
    coll=bpy.data.collections.new(item["code"]+" "+item["name"])
    sc.collection.children.link(coll)
    for index,variant in enumerate(item["variants"]):
        key="V"+str(index)
        roots.append(len(nodes))
        group=dict(name=key,children=[])
        nodes.append(group)
        elements=build(item,index)
        dims=[[] for _ in range(3)]
        for name,(vs,fs,cs,pivot) in elements.items():
            for j in range(3):dims[j].extend(v[j] for v in vs)
            v=[tuple(v[j]-pivot[j] for j in range(3)) for v in vs]
            points=list(map(gltf,v))
            # Retain the sharp planes of broken stone and timber in the
            # exported mesh. The Blender original keeps editable rings.
            solids=item["recipe"] in ("Rock","Debris")
            if solids:
                normals=[];corners=[]
                for face in fs:
                    a,b,c=(Vector(points[i]) for i in face[:3])
                    normal=tuple((b-a).cross(c-a).normalized())
                    normals.extend([normal]*len(face))
                    corners.append(tuple(range(len(normals)-len(face),len(normals))))
                points=[points[i] for face in fs for i in face]
            # The opaque automotive shader decodes the finish from the fourth byte.
            col=[tuple(round(255*((u/255)/12.92 if u<=10 else ((u/255+.055)/1.055)**2.4)) for u in rgb[:3])+(rgb[3] if len(rgb)>3 else 255,) for rgb in cs]
            if solids:col=[col[i] for face in fs for i in face]
            positions=accessor(b"".join(struct.pack("<3f",*p) for p in points),5126,len(points),"VEC3",min=list(map(min,zip(*points))),max=list(map(max,zip(*points))))
            colors=accessor(b"".join(bytes(rgba) for rgba in col),5121,len(col),"VEC4",normalized=True)
            tri=[x for face in (corners if solids else fs) for j in range(2,len(face)) for x in (face[0],face[j-1],face[j])]
            indices=accessor(struct.pack("<%dH"%len(tri),*tri),5123,len(tri),"SCALAR")
            group["children"].append(len(nodes))
            nodes.append(dict(name=name,mesh=len(meshes),translation=gltf(pivot)))
            meshes.append(dict(primitives=[dict(attributes=dict(POSITION=positions,COLOR_0=colors),indices=indices,material=0)]))
            if solids:
                blob=b"".join(struct.pack("<3f",*p) for p in normals)
                meshes[-1]["primitives"][0]["attributes"]["NORMAL"]=accessor(blob,5126,len(normals),"VEC3")
            if preview and not automotive:continue
            mesh=bpy.data.meshes.new(item["code"]+"_"+key+"_"+name)
            mesh.from_pydata(v,[],fs)
            mesh.update()
            if automotive:
                mesh.shade_smooth()
                blob=b"".join(struct.pack("<3f",*gltf(p.normal)) for p in mesh.vertices)
                meshes[-1]["primitives"][0]["attributes"]["NORMAL"]=accessor(blob,5126,len(v),"VEC3")
                if preview:continue
            attr=mesh.color_attributes.new(name="Pigment",type="BYTE_COLOR",domain="POINT")
            attr.data.foreach_set("color_srgb",[ch/255 for c in cs for ch in (*c[:3],255)])
            mesh.materials.append(mat)
            ob=bpy.data.objects.new(mesh.name,mesh)
            coll.objects.link(ob)
            ob.location=(pivot[0]+(index//2-1)*item["metres"]*1.3,pivot[1]+(index%2-.5)*item["metres"]*1.27,pivot[2])
            ob["sku"]=variant["key"]
            ob["motion"]=item["motion"]
        if item["recipe"] in ("vacuum","mop","broom","flatmop"):
            # Exact shaft endpoints, model local metres. Ground contact stays
            # separate from the two moving palm targets in the game.
            vs=[p for mesh in elements.values() for p in mesh[0]]
            base=elements["body"][3]
            top=max(v[2] for v in vs)
            end=1.007
            variant["shaft"]=[round(-base[1],6),round(.194*(top-base[2])/end,6),round(base[2],6)]
        variant["size"]=[round(max(a)-min(a),4) for a in dims]
        variant["pivots"]=list(elements)
    doc=dict(asset=dict(version="2.0",generator="RRO Operations"),scene=0,scenes=[dict(nodes=roots)],nodes=nodes,meshes=meshes,
        materials=[dict(name="Coachwork" if automotive else "Enamel",pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.65))],
        buffers=[dict(byteLength=len(data))],bufferViews=views,accessors=attrs)
    blob=json.dumps(doc,separators=(",",":")).encode()
    blob+=b" "*((-len(blob))%4)
    raw=struct.pack("<4s4I",b"glTF",2,28+len(blob)+len(data),len(blob),0x4e4f534a)+blob+struct.pack("<II",len(data),0x004e4942)+data
    (out/(item["code"]+".glb")).write_bytes(raw)
    item["sha256"]=hashlib.sha256(raw).hexdigest()
    coll.hide_viewport=coll.hide_render=item["recipe"] not in ("van","wedge")

if "--land" in sys.argv:
    preview=False
    out=Path("artwork/3d/land")
    out.mkdir(parents=True,exist_ok=True)
    (out/".gdignore").touch()
    shapes=[]
    for name,span in (("Tree",2.88),("Rock",1.45),("Debris",1.16)):
        item=dict(name=name,recipe=name,code=name,bay=None,motion="clear",metres=span,
                  variants=[dict(key=name+"-"+str(j)) for j in range(2)])
        glb(item)
        shapes.append(item)
        coll=bpy.data.collections[name+" "+name]
        coll.hide_viewport=coll.hide_render=False
        for ob in coll.objects:ob.location.x+=(-1,0,1)[len(shapes)-1]*3.3
    (out/"index.json").write_text(json.dumps(shapes,indent=2)+"\n")
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(Path("artwork/source/RRO-Land.blend").resolve()),compress=True)
    print("Land obstacles ready")
    bpy.ops.wm.quit_blender()
    sys.exit(0)

preview="--preview" in sys.argv
garage="--garage" in sys.argv
existing={i["code"]:i for i in json.loads((out/"index.json").read_text())["items"]} if (out/"index.json").exists() else {}
for i,item in enumerate(catalog["items"]):
    if (item["bay"]=="personal")!=garage:
        if item["code"] in existing:catalog["items"][i]=existing[item["code"]]
        continue
    glb(item)
    if i%50==0:print(item["code"],item["name"],flush=True)
(out/"index.json").write_text(json.dumps(catalog,separators=(",",":"))+"\n")
if not preview:
    for screen in bpy.data.screens:
        for a in screen.areas:
            if a.type=="VIEW_3D":
                space=a.spaces.active
                space.overlay.show_overlays=False
                space.shading.color_type="VERTEX"
                space.shading.show_cavity=True
                space.region_3d.view_distance=18
                space.region_3d.view_perspective="ORTHO"
                space.region_3d.view_rotation=Vector((-7,10,-7)).to_track_quat("-Z","Y")
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(Path("artwork/source/RRO-Garage.blend" if garage else "artwork/source/RRO-Operations.blend").resolve()),compress=True)
print(len(catalog["items"]),"supplier families")

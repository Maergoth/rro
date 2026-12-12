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
bpy.ops.wm.read_factory_settings(use_empty=True)
out=Path("artwork/3d/operations")
out.mkdir(parents=True,exist_ok=True)
(out/".gdignore").touch()
catalog=json.loads(Path("packages/game-data/operations.json").read_text())
sc=bpy.context.scene
mat=bpy.data.materials.new("Enamel and brass")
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
def rings(layers,c,loc,q=None):
    n=len(layers[0])
    faces=[tuple(reversed(range(n)))]
    for k in range(len(layers)-1):
        for j in range(n):
            i=k*n+j; h=k*n+(j+1)%n
            faces.append((i,h,h+n,i+n))
    faces.append(tuple(range((len(layers)-1)*n,len(layers)*n)))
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
def vehicle():
    # Four wheels sit on a common street plane. All measurements here are
    # relative to the wheelbase and project to a single family length.
    truck=k in ("reefer","truck","van")
    cargo=k in ("truck","reefer")
    width=.37 if truck else .435
    r=.071 if truck else .079
    x1=-.32 if truck else -.314
    for i,x in enumerate([x1,.317]):
        for j,side in enumerate([-1,1]):tread(x,side*(width*.5-.005),r,r,2*i+j)
    box(0,0,.105,.95,width-.048,.074,K,.026)
    box(0,0,.172,1,width,.122,C,E)
    box(-.005,0,.118,1.015,width+.004,.029,T,.02)
    box(.329,0,.229,.313,width*.974,.032,C,E)
    if cargo:
        box(-.173,0,.334,.639,width+.01,.35,A,.016)
        box(-.173,0,.51,.655,width+.021,.025,T,.01)
        box(-.173,0,.276,.642,width+.02,.042,C)
        for sign in [-1,1]:
            if k=="truck":
                box(-.184,sign*(width*.5+.011),.387,.474,.017,.174,I)
                box(-.184,sign*(width*.5+.045),.479,.518,.118,.017,C)
                for j in range(7):box(-.41+j*.075,sign*(width*.5+.046),.485,.04,.122,.009,W)
                box(-.184,sign*(width*.5+.038),.297,.48,.089,.014,T)
                for x in [-.39,-.24,-.08,.04]:box(x,sign*(width*.5+.02),.38,.01,.01,.17,T)
            else:
                for i in range(7):box(-.431+i*.077,sign*(width*.5+.012),.379,.01,.013,.209,T)
        if k=="reefer":
            label(-.17,-width*.5-.025,.39,.27,.14)
            box(.065,0,.539,.135,.32,.05,M,.012)
    elif k=="pickup":
        box(-.271,0,.246,.437,width,.085,C,.024)
        box(-.27,0,.284,.394,width-.044,.022,K)
        for j in range(4):box(-.389+j*.079,0,.305,.028,width-.075,.025,H)
    length,start=(.251,.174) if cargo else (.812,-.45) if k=="van" else (.326,-.052) if k=="pickup" else (.563,-.328) if k=="hatch" else (.641,-.406) if k=="wagon" else (.505,-.244)
    h=.195 if truck else .105 if k=="coupe" else .155 if s else .134
    slope=.85 if truck else .71 if s else .64
    center=start+length*.5
    box(center,0,.229+h*.5,length,width*.974,h,C,E,scale=slope,shift=-.024)
    box(center,0,.248+h*.44,length+.005,width*.99,h*.83,I,.014,scale=slope,shift=-.024)
    for side in [-1,1]:
        y=side*width*.5
        for j in range(3 if length>.4 else 2):
            off=length*(j/(2 if length>.4 else 1)-.5)
            rod((center+off,y,.245),(center-.024+off*slope,y*slope,.232+h),.009,C)
        for j in range(1 if length<.4 else 2):
            box(center-length*.395+j*length*.49,y,.216,.053,.011,.009,T)
        box(center+length*.43,y*1.11,.259,.044,.055,.03,T,.01)
        if k=="van":box(center-.123,y*.937,.323,.424,.045,.17,C,.013)
        if t==0:
            for i in range(3):box(-.12+i*.038,y*1.02,.179,.028,.01,.073,"d6b883",q=Quaternion((0,1,0),.36))
        else:
            box(0,y*1.02,.153,.922,.009,.018 if s else .01,T)
            if t==2:box(0,y*1.02,.176,.922,.009,.006,W)
    box(center-.024,0,.234+h,length*slope+.022,width*slope+.036,.022,A if s or t==2 else C,E)
    if k=="wagon" or s and truck:
        for i in range(3):box(center-.125+i*.092,0,.253+h,.016,width*slope,.018,T)
    for sign in [-1,1]:
        if s:
            rod((.479,.149*sign,.192),(.51,.149*sign,.192),.032,W,14)
        else:box(.499,.139*sign,.191,.02,.073,.043,W,.006)
        box(-.499,.136*sign,.183,.018,.052,.067,R)
    box(.501,0,.17,.013,.198,.077,D)
    for i in range(3+t):box(.51,0,.144+i*.013,.008,.17,.005,T)
    box(.52,0,.114,.01,.092,.035,W)
    if t==2:
        for j in [-1,1]:box(.377,j*.052,.248,.18,.022,.007,T)
        if k=="coupe":box(-.44,0,.282,.09,width,.017,K,.012)
    # Mismatched repair panels, working fleet roof pods and coach-built details.
    if t==0:
        box(.407,0,.249,.136,width*.86,.011,"897864" if s else "917566",.008)
        for side in [-1,1]:
            y=side*(width*.5+.009)
            box(-.344,y,.188,.128,.012,.064,"745345",.002)
            for u in [-.046,.046]:
                for v in [-.017,.017]:disk(-.344+u,y+side*.008,.188+v,.005,.007,M)
            box(.12,y,.19,.054,.012,.052,A,q=Quaternion((0,1,0),.18))
        box(.52,-.058,.103,.015,.088,.038,"d4cabb",q=Quaternion((1,0,0),-.253))
        if not cargo:
            top=.27+h
            box(center-.04,0,top,length*.55,width*.66,.05,H,.012)
            for x in [-1,1]:box(center-.04+x*.16*length,0,top+.01,.023,width*.68,.059,D)
    elif t==1 and k in ("van","hatch","pickup","sedan"):
        box(center-.022,0,.27+h,.15,width*.47,.063,A,.019,scale=.83)
        for a in [-1,1]:box(center-.018,a*width*.234,.269+h,.086,.012,.024,C)
    elif t==2:
        for a in [-1,1]:
            y=a*width*.511
            box(0,y,.091,.429,.065,.014,T,.006)
            for x in [x1,.317]:
                line([(x-.088,y,.112),(x-.06,y,.154),(x+.052,y,.154),(x+.087,y,.112)],.009,T)
            box(.032,y,.191,.057,.014,.059,T,q=Quaternion((0,1,0),.785))
            disk(.032,y+a*.009,.192,.018,.007,K)
        if not cargo:box(center-.024,0,.249+h,length*slope*.711,width*slope*.72,.012,I,.023)
        for j in [-1,1]:
            box(.498,j*.124,.225,.039,.086,.014,T,.006)
            box(-.497,j*.131,.192,.03,.027,.067,T)
    if k in ("hatch","van","sedan"):label(-.02,-width*.5-.012,.19,.137,.064)

def personal_car():
    # Longitudinal sections form the shoulders, rocker, fenders and cockpit.
    # Body plans list axle half span, track, tyre, deck, glass bounds and roof.
    plans={
        "wedge":(.318,.438,.079,.174,-.29,.289,.277),
        "gt":(.307,.414,.077,.19,-.335,.182,.307),
        "speedster":(.314,.423,.078,.177,-.21,.162,.283),
        "muscle":(.302,.418,.08,.209,-.34,.15,.315),
        "hyper":(.326,.445,.086,.166,-.292,.296,.261),
        "rally":(.325,.431,.09,.225,-.433,.22,.368),
        "tuner":(.309,.413,.085,.188,-.307,.188,.304),
        "comet":(.325,.421,.079,.189,-.401,.294,.315),
        "mini":(.31,.466,.087,.232,-.422,.279,.423),
        "woody":(.315,.397,.075,.207,-.441,.209,.337),
        "trail":(.328,.426,.106,.27,-.431,.201,.421),
        "tailfin":(.316,.39,.071,.182,-.294,.159,.296)}
    axle,width,r,h,back,nose,roof=plans[k]
    wide=k in ("hyper","wedge","tuner","rally")
    race=k in ("hyper","wedge","tuner")
    utility=k in ("trail","woody","mini","rally")
    vintage=k in ("tailfin","speedster","woody","mini")
    w=width*.5
    base=r*.68 if k!="trail" else .114
    colorways={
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
    paint=colorways[k][2*t+s]
    trim=[S,M,"eabe69"][t] if not vintage else ["9a9f9e","eaf4e9","fff2cc"][t]
    accent=["fec340","40e2ee","fe472e","d2ec75","ecba54","ede1cf"][2*t+s]
    if k=="hyper":accent="23cced" if not s else "ebda61"
    if k=="wedge":accent="e7eced" if not s else "f3b747"
    glass="274256" if not s else "20354a"
    def shell(cuts,c):
        # Looking toward +X the rings wind from the sill to the roof.
        layers=[]
        for x,side,z,topw,bottom in cuts:
            layers.append([(x,-side,bottom),(x,-side,z-(z-bottom)*.36),
                           (x,-topw,z),(x,topw,z),(x,side,z-(z-bottom)*.36),(x,side,bottom)])
        layers=[list(reversed(ring)) for ring in layers]
        rings(layers,c,(0,0,0))
    tail=.99 if k in ("tailfin","muscle","woody","trail") else .92
    f=.93 if utility or k in ("tailfin","muscle") else .69 if race else .78
    lip=.033 if utility else .013
    box(0,0,base+.013,.926,width*.919,.053,K,.023)
    shell([(-.495,w*.916,h*tail,w*.874,base),(-axle,w*1.014,h*1.088,w*.879,base),
        (-.097,w*.97,h,w*.91,base),(.13,w*(.931 if wide else .995),h*.965,w*.87,base),
        (axle,w*1.012,h*1.024,w*.852,base),(.488,w*.922,h*f,w*.821,base+lip)],paint)
    if race:
        box(.409,0,base+.003,.194,width*1.042,.019,K,.032)
        box(-.434,0,base+.008,.135,width*.942,.021,K,.017)
        for i in range(6):box(-.468,(i-2.5)*.044,base+.016,.077,.009,.067,K)
    for side in [-1,1]:
        y=w*side
        for j,x in enumerate([-axle,axle]):
            tread(x,y,r,r,2*j+int(side>0))
            part("wheel"+str(2*j+int(side>0)),(x,y,r))
            # Concentric rims, brake calipers and flares.
            disk(x,y+side*r*.442,r,r*.402,.011,trim)
            disk(x,y+side*r*.506,r,r*.329,.007,K)
            for i in range(4+t):
                a=i*pi/(4+t)
                box(x,y+side*r*.561,r,r*.77,.006,r*.061,trim,q=Quaternion((0,1,0),a))
            disk(x,y+side*r*.597,r,r*.112,.008,paint if t else S)
            part()
            path=[(x+r*1.057*cos(a*pi/8),y*1.059,r+r*1.076*sin(a*pi/8)) for a in range(9)]
            line(path,.013 if utility else .009,D if k=="trail" or (not t and not s) else paint)
        box(0,y*.995,base+.017,.449,.026,.038 if s else .023,K if wide else trim,.008)
        if t==2 or race:
            rod((-.248,y*1.065,base+.014),(.236,y*1.064,base+.014),.005,accent)
        if race:
            # A wedge-shaped air intake below the side glass.
            poly=[(-.234,y*1.024,h*.493),(-.118,y*1.021,h*.51),(-.043,y*1.021,h*.913),(-.19,y*1.024,h*1.01)]
            piece(poly,[(0,1,2,3) if side<0 else (3,2,1,0)],K)
            rod(poly[0],poly[3],.008,accent)
            for p in range(3):rod((-.191+p*.017,y*1.04,h*.561),(-.158+p*.018,y*1.04,h*.88),.004,S)
        else:
            rod((-.214,y*1.011,h*.685),(.223,y*1.011,h*.745),.005,trim)
        box(-.096,y*1.016,h*.894,.047,.009,.008,trim)
        rod((nose-.062,y*.82,h+.023),(nose-.094,y*1.123,h+.046),.007,K)
        box(nose-.092,y*1.103,h+.05,.043,.04,.026,paint,.013)
    if k=="speedster":
        box(-.059,0,h+.006,.314,width*.769,.041,"432f30",.038)
        for side in [-1,1]:
            box(-.137,side*.076,h+.046,.064,.106,.119,"b3623b",.021,shift=-.023)
            box(-.168,side*.076,h+.108,.05,.065,.055,H,.018)
            line([(-.192,side*.117,h),(-.192,side*.107,roof+.031),(-.192,side*.043,roof+.031),(-.192,side*.029,h)],.009,trim)
        shell([(.057,.154,roof,.143,roof-.021),(.157,.172,h+.039,.167,h+.015)],glass)
        for y in [-.15,.15]:rod((.057,y,roof),(.156,y,h+.028),.009,trim)
    else:
        a=back+(.044 if utility else .152 if k in ("gt","comet") else .108)
        b=nose-(.108 if utility else .206 if race else .134)
        raised=.012*s if utility else -.011*s
        peak=roof+raised
        cab=w*(.741 if race else .839 if utility else .793)
        shell([(back,.84*w,h+.024,.774*w,h-.009),(a,.904*w,peak,cab,h-.006),
               (b,.895*w,peak+.002,cab*.985,h-.008),(nose,.832*w,h+.015,.787*w,h-.012)],glass)
        box((a+b)*.5,0,peak+.006,b-a+.016,cab*2+.014,.015,paint if not vintage and not s else trim,.014)
        for side in [-1,1]:
            y=side*cab
            rod((back,y*1.077,h+.006),(a,y,peak),.012,paint)
            rod((b,y,peak),(nose,y*1.057,h+.01),.008,paint)
            rod((a+.053,y*1.135,h+.01),(a+.048,y,peak),.009,paint if utility else K)
            if utility:rod((b-.106,y*1.066,h+.01),(b-.106,y,peak),.008,paint)
        if t==2 and not utility:box((a+b)*.5,0,peak+.016,(b-a)*.818,cab*1.61,.006,I,.012)
    # Front and rear fascia. Each vehicle has a unique lamp and grille treatment.
    box(.487,0,base+.034,.027,width*.853,.052,K,.011)
    box(-.495,0,h*.746,.014,width*.86,.048,D,.006)
    for side in [-1,1]:
        y=side*w
        box(-.506,y*.588,h*.783,.014,.099,.023,R,.004)
        if vintage or k=="muscle":
            for u in range(2 if k in ("muscle","tailfin") else 1):
                rod((.477,y*.689-side*u*.049,h*f-.024),(.514,y*.689-side*u*.049,h*f-.024),.027,trim,16)
                rod((.515,y*.689-side*u*.049,h*f-.024),(.52,y*.689-side*u*.049,h*f-.024),.021,W,16)
        elif race or k=="comet":
            line([(.457,y*.876,h*f),(.493,y*.69,h*f-.01),(.498,y*.404,h*f-.014)],.009,W)
            rod((.494,y*.804,base+.019),(.5,y*.42,base+.019),.005,accent)
        else:
            box(.488,y*.681,h*f-.022,.033,.087,.04,W,.008)
        if not utility:
            rod((-.496,y*.612,base+.025),(-.529,y*.612,base+.025),.016,trim)
            rod((-.526,y*.612,base+.025),(-.533,y*.612,base+.025),.012,K)
    for j in range(4):box(.505,0,base+.017+.01*j,.008,.149,.004,trim if not race else D)
    if k=="tailfin":
        for sign in [-1,1]:
            box(-.327,sign*.18,.211,.309,.027,.069,paint,.009,scale=.22,shift=-.118)
            rod((-.494,sign*.179,.148),(.462,sign*.183,.147),.007,trim)
            rod((-.493,sign*.177,.204),(-.519,sign*.177,.204),.023,R)
        box(.49,0,.108,.048,width,.022,M,.011)
    if k=="muscle" or k=="wedge" or k=="tuner":
        for side in [-1,1]:
            line([(.487,side*.034,h*f+.004),(.312,side*.034,h*1.026+.002),(.126,side*.034,h+.003)],.014,K if s else trim)
        if k=="muscle":
            box(.236,0,.222,.138,.127,.052,K,.016,scale=.674)
            box(.307,0,.233,.009,.089,.018,K)
    if k=="woody":
        for side in [-1,1]:
            box(0,side*w,.157,.502,.015,.079,O,.012)
            for j in [-1,1]:rod((-.25,side*w*1.06,.157+.032*j),(.25,side*w*1.06,.157+.032*j),.006,W)
        for x in [-.282,.011]:box(x,0,.376,.029,.366,.025,D)
        for j in range(1+s):oval(-.097,.083*j-.043,.403+j*.021,.339,.063,.019,accent if j else paint)
    if k=="trail":
        rod((-.458,0,.25),(-.55,0,.25),.106,K,16)
        rod((-.556,0,.25),(-.565,0,.25),.064,T,14)
        for x in [-.341,.039]:box(x,0,.461,.036,.367,.05,D)
        box(-.143,0,.493,.408,.346,.055,H,.025)
        line([(.533,-.169,.12),(.532,-.163,.23),(.532,.163,.23),(.533,.169,.12)],.014,M)
    if k=="rally" or k=="trail":
        for j in range(4):rod((.479,(j-1.5)*.062,h-.03),(.533,(j-1.5)*.062,h-.03),.026,Y,14)
        for j in [-1,1]:
            disk(0,j*(w+.01),h*.674,.065,.014,W)
            box(0,j*(w+.02),h*.674,.019,.014,.086,K,q=Quaternion((0,1,0),.246))
    if k=="mini":
        box(-.145,0,.465,.274,.299,.071,O,.023)
        for x in [-.24,-.065]:box(x,0,.476,.015,.304,.067,H)
    if k in ("hyper","tuner","rally") or (race and (s or t)) or (k=="gt" and t==2):
        wing=h+.08+t*.022
        for side in [-1,1]:
            rod((-.398,side*.127,h),(-.446,side*.135,wing),.009,D)
            box(-.45,side*.213,wing,.102,.011,.054,paint)
        box(-.449,0,wing,.092,.429,.019,K,.008,q=Quaternion((0,1,0),.119))
        rod((-.492,-.219,wing+.011),(-.492,.219,wing+.011),.006,accent)
    if t==0:
        for side in [-1,1]:
            for i in range(2):box(-.04+i*.032,side*w*1.034,h*.776,.019,.007,.073,"ceb582",q=Quaternion((0,1,0),.397))
        box(-.491,0,.114,.031,.152,.065,S,q=Quaternion((1,0,0),.093))
    elif t==2:
        for side in [-1,1]:
            rod((-.234,side*w*1.078,base+.002),(.224,side*w*1.078,base+.002),.007,accent)
            for x in [-.294,.303]:
                for i in range(3):box(x-.043+i*.032,side*w*.697,h*1.065,.017,.054,.006,K)
            if wide:box(.349,side*w*.885,.061,.179,.071,.019,K,.009)
    if s:
        for j in range(3):
            box(-.073-j*.034,-w*1.051,h*.71,.015,.013,.048,trim,q=Quaternion((0,1,0),.28))
            box(-.073-j*.034,w*1.051,h*.71,.015,.013,.048,trim,q=Quaternion((0,1,0),.28))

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

def cleaning():
    if k in ("mop","flatmop","broom","vacuum","scrubber","duster","squeegee","canister"):
        mech=k in ("vacuum","scrubber","canister")
        width=.34 if mech else .55 if k=="squeegee" else .252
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
    elif k in ("bucket","bucketplain","bin","barrel","wheelbin","hamper","dumpster","tub","ash","trap","bagbin"):
        wide=k in ("dumpster","trap","tub")
        w=1 if wide else .711
        h=.51 if wide else .76
        if k in ("bucketplain","barrel","ash","bagbin"):
            cyl(0,0,.42,.296,.834,C,.363)
            for z in [.14,.655,.849]:cyl(0,0,z,.367 if z>.5 else .325,.053,T)
            cyl(0,0,.886,.315,.02,K)
            if k=="bucketplain":line([(-.32,0,.76),(-.24,0,1.),(.24,0,1.),(.32,0,.76)],.019,S)
            if k=="bagbin":cyl(0,0,.97,.133,.17,K,.062)
            label(0,-.365,.405,.376,.243)
            return
        wheels=k in ("bucket","wheelbin","hamper","dumpster")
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

def street():
    if k in ("stripe","access","ramp","curb","pallet","drain"):
        if k=="pallet":
            for x in [-.397,0,.397]:box(x,0,.066,.109,.8,.094,H)
            for j in range(6):box(0,-.357+j*.143,.13,1,.114,.044,O if not j%2 else C)
        elif k=="ramp":box(0,0,.109,1,.73,.204,S,.01,scale=.03,shift=.486)
        elif k=="curb":
            box(0,0,.066,1,.135,.132,D,.03,scale=.92)
            for j in [-1,0,1]:seg(.319*j,-.071,.06,.16,.07,Y)
        else:
            box(0,0,.006,1,.538,.012,D if k!="access" else B)
            for j in [-1,1]:box(0,j*.257,.015,1,.022,.008,W)
            if k=="drain":
                for i in range(11):box(0,-.25+i*.05,.03,.9,.022,.02,T)
            elif k=="access":
                for i in range(15):rod((.09*cos(i*.4),.09*sin(i*.4),.02),(.09*cos((i+1)*.4),.09*sin((i+1)*.4),.02),.009,W)
                cyl(-.088,0,.02,.027,.02,W)
                line([(-.076,0,.02),(.02,0,.02),(.07,.096,.02)],.009,W)
        for j in range(t+1):box(-.432+j*.056,0,.168 if k=="pallet" else .032,.025,.206,.014,T)
    elif k in ("sign","marquee","blade","open","exit","banner","warning","board","frame","calendar","mirror","menu","binder","clipboard","panel"):
        tall=k in ("sign","marquee","banner","warning","board")
        w=.58 if tall else 1.
        if k=="banner":w=.32
        if k in ("menu","binder","clipboard","frame","panel"):w=.735
        h=.48 if k in ("sign","marquee","exit","blade","open") else .791 if tall else .922
        z=1.-.5*h if tall else .5*h+.016
        if k in ("warning","board"):
            for j in [-1,1]:
                for a in [-1,1]:rod((a*w*.46,j*.234,0),(a*w*.46,0,.987),.029,T)
                rod((-w*.46,j*.215,.094),(w*.46,j*.215,.094),.028,T)
        elif tall:
            cyl(0,0,.027,.14,.054,D)
            cyl(0,0,.464,.032,.91,T)
        elif k=="blade":
            box(.444,0,.266,.087,.25,.537,D)
        front=-.224 if k in ("warning","board") else -.063
        box(0,front+.044,z,w,.083,h,C,E)
        seg(0,front-.003,z,w*.887,h*.88,Y if k=="warning" else L if k=="mirror" else W if k in ("calendar","clipboard","menu","binder","frame") else G if k=="exit" else I)
        if k in ("sign","exit","blade"):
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
        elif k!="mirror":
            label(0,front-.017,z+h*.21,w*.71,h*.26)
            for i in range(3+t):seg(-.028,front-.014,z-h*(i*.065+.026),w*(.46+.15*(i%2)),.017,T if k in ("board","marquee","banner") else D)
        if t==2:
            for j in [-1,1]:
                for i in range(8):disk((i/7-.5)*w*.85,front-.012,z+j*h*.46,.011,.012,Y)
        elif not t:box(-w*.342,front-.038,z-h*.313,.073,.02,.177,O,q=Quaternion((0,1,0),-.46))
        if s:box(0,front,z+h*.49,w*1.04,.118,.049,T,.018)
    elif k in ("gate","lamp","post","heater","parasol","stand","tree","meter","charger","punch","kiosk","barrier","rack","rail","ladder"):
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
        r=.067 if k in ("heater","post","meter") else .029
        cyl(0,0,.036,.155,.072,D,.123)
        cyl(0,0,.465,r,.868,C,r*.675)
        for j in range(t+1):cyl(0,0,.205+j*.054,r+.019,.023,T)
        if k=="gate":
            box(0,0,.224,.165,.165,.448,C,E)
            part("gate",(0,0,.433))
            box(.42,0,.433,.933,.056,.067,W)
            for i in range(6):box(.084+.143*i,0,.433,.072,.059,.07,R)
            part()
        elif k=="parasol":
            cyl(0,0,.895,.5,.199,C,.037,10 if s else 8)
            cyl(0,0,.773,.501,.066,T,n=10 if s else 8)
            for j in range(8):rod((0,0,1),(.473*sin(j*pi/4),.473*cos(j*pi/4),.796),.007,A)
        elif k in ("heater","lamp","post"):
            cyl(0,0,.843,.11,.183,Y,.125)
            cyl(0,0,.953,.17,.072,T,.063)
        elif k=="tree":
            for a in range(6):rod((0,0,.715),(.242*sin(a),.242*cos(a),.952),.017,T)
        else:
            box(0,0,.753,.449,.14,.493,C,E)
            seg(0,-.075,.795,.371,.238,I)
            label(0,-.091,.796,.284,.104)
            if k=="charger":line([(.231,0,.72),(.345,0,.343),(.3,0,.202),(.18,0,.275),(.187,0,.601)],.018,K)
    elif k in ("awning","lights"):
        rod((-.5,0,.23),(.5,0,.23),.021,D)
        for i in range(11):
            x=-.45+i*.09
            if k=="awning":
                box(x,-.16,.156,.09,.357,.022,C if i%2 else A,q=Quaternion((1,0,0),.388))
                box(x,-.32,.066,.09,.026,.088,C if i%2 else A)
            else:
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

def furniture():
    if k in ("bench","sofa","booster","highchair","wc"):
        if k=="wc":
            box(0,.219,.619,.567,.259,.611,C,E)
            cyl(0,-.058,.214,.21,.428,W,.324,ratio=1.195)
            cyl(0,-.062,.47,.343,.074,T,ratio=1.191)
            cyl(0,-.062,.51,.249,.017,I,ratio=1.187)
            return
        h=.607 if k=="highchair" else .276
        for j in [-1,1]:
            for i in [-1,1]:rod((.437*i,.186*j,0),(.386*i,.162*j,h),.033,T)
        box(0,0,h,1,.495,.122,C,E)
        box(0,.206,h+.193,.975,.113,.448,C,E)
        if k=="bench":
            for j in range(4):box(0,.135,h+.069+j*.091,.97,.046,.073,A,E)
        else:
            for j in [-1,1]:box(j*.431,0,h+.093,.098,.435,.176,A,E)
        if k=="highchair":box(0,-.241,h+.216,.855,.222,.055,T,E)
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

def landform():
    if k=="Tree":
        rod((0,0,.07),(.056,0,1.82),.137,H,8,.075)
        for j in range(6):
            a=j*1.77
            u,v=cos(a),sin(a)
            rod((u*.29,v*.29,.025),(0,0,.28),.041,"674130",6,.088)
            rod((0,0,.92+.118*j),(.46*u,.46*v,1.69+.118*j),.071,O,7,.032)
        if s:
            for j in range(4):
                cyl(0,0,1.27+.44*j,.895-.115*j,1.27,["23574a","338163","539751","93b04b"][j],.02,9)
        else:
            for j in range(7):
                a=j*1.77
                oval(.44*cos(a),.44*sin(a),1.68+.10*j,.5,.49,.97,["427953","588f48","98aa48"][j//3])
            oval(.04,0,2.36,.57,.57,1.04,"aac052")
    elif k=="Rock":
        for j,(x,y,z,r) in enumerate([(0,0,.3,.56),(.48,-.17,.15,.26),(-.44,.28,.11,.18),(-.27,-.45,.08,.115)]):
            cyl(x,y,z,r,z*2,["656574","928278"][s],r*.76,7)
            cyl(x,y,z*2.22,r*.76,z*.45,["a39b9c","bda782"][s],r*.48,7)
    else:
        for j in range(7):
            a=j*1.59
            box(.29*cos(a),.28*sin(a),.064,.246,.146,.12,["8e4935","b76649","ab9a8a"][j%3],.016,q=Quaternion((0,0,1),a))
        for j in range(4):
            box(.012,.05,.135+j*.056,.91,.124,.06,[O,H,"dfb980",D][j],.01,q=Quaternion((0,0,1),(.18+j*.51)*(-1 if s else 1)))
        cyl(-.19,-.16,.36,.1,.21,R if s else Y,.12,9)
        cyl(-.19,-.16,.466,.123,.021,D,n=9)

def build(item,index):
    global parts,current,pivots,t,s,C,A,T,E,k
    parts=defaultdict(lambda:([],[],[]))
    pivots={}
    part()
    k=item["recipe"]
    t,s=divmod(index,2)
    C,A,T=[
        ("937453","ba6547","505458"),("708776","ccaa72","454d51"),
        ("bd4b38","eee4cb","cedbd4"),("29726e","bbd0c7","c2d1db"),
        ("202f49","d4ae6d","f3bd69"),("722944","ffdfad","e8ac52")][index]
    E=.008 if not s else .045
    if k in ("Tree","Rock","Debris"):landform()
    elif item["bay"]=="personal":personal_car()
    elif k in ("bike","scooter"):cycle()
    elif k in ("coupe","sedan","wagon","van","hatch","pickup","truck","reefer"):vehicle()
    elif k in "mop flatmop broom vacuum scrubber duster squeegee canister sponge cloth stack glove pad spray bucket bucketplain bin barrel wheelbin hamper dumpster tub ash trap bagbin".split():cleaning()
    elif k in "stripe access ramp curb pallet drain sign marquee blade open exit banner warning board frame calendar mirror menu binder clipboard panel gate lamp post heater parasol stand tree meter charger punch kiosk barrier rack rail ladder awning lights".split():street()
    elif k in "fork spoon ladle whisk peeler brush pin scoop scraper scanner panbrush stamp thermo iron bowl plate pot pan wok sheet sieve rackpan bath basket cup kettle pitcher mug jug presspot cake dish salad bottle jar can spice strip candle bulb stem glass vase water bell soap ext pair roll lantern shaker".split():small()
    elif k in "carton bag hotbag sack bread eggs fish meat kit toolbox cooler box case crate greens caddy grate".split():packaged()
    else:furniture()
    part()
    # Side variations also change aspect, edge profile and base construction.
    if item["bay"]!="personal" and k not in ("bike","scooter","coupe","sedan","wagon","van","hatch","pickup","truck","reefer"):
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
    aspect=(1.,1.,1.) if not s else (.984,1.045,1.048)
    scale=item["metres"]/max((b-a)*u for a,b,u in zip(low,high,aspect))
    origin=[(a+b)/2 for a,b in zip(low,high)]
    origin[2]=low[2]
    def world(v):return tuple((v[j]-origin[j])*aspect[j]*scale for j in range(3))
    return {name:([world(p) for p in vs],fs,cs,world(pivots[name])) for name,(vs,fs,cs) in parts.items()}

def gltf(p):return (p[0],p[2],-p[1])
def glb(item):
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
            col=[tuple(round(255*((u/255)/12.92 if u<=10 else ((u/255+.055)/1.055)**2.4)) for u in rgb)+(255,) for rgb in cs]
            positions=accessor(b"".join(struct.pack("<3f",*p) for p in points),5126,len(v),"VEC3",min=list(map(min,zip(*points))),max=list(map(max,zip(*points))))
            colors=accessor(b"".join(bytes(rgba) for rgba in col),5121,len(v),"VEC4",normalized=True)
            tri=[x for face in fs for j in range(2,len(face)) for x in (face[0],face[j-1],face[j])]
            indices=accessor(struct.pack("<%dH"%len(tri),*tri),5123,len(tri),"SCALAR")
            group["children"].append(len(nodes))
            nodes.append(dict(name=name,mesh=len(meshes),translation=gltf(pivot)))
            meshes.append(dict(primitives=[dict(attributes=dict(POSITION=positions,COLOR_0=colors),indices=indices,material=0)]))
            if preview:continue
            mesh=bpy.data.meshes.new(item["code"]+"_"+key+"_"+name)
            mesh.from_pydata(v,[],fs)
            mesh.update()
            attr=mesh.color_attributes.new(name="Pigment",type="BYTE_COLOR",domain="POINT")
            attr.data.foreach_set("color_srgb",[ch/255 for c in cs for ch in (*c,255)])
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
        materials=[dict(name="Enamel",pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.65))],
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

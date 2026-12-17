"""Fine contour fitting rig. Export one file per reusable garment and contact region."""
from pathlib import Path
from math import sin,cos,pi
from mathutils import Vector as V
import bpy,json,sys,hashlib
assert bpy.app.background and not bpy.data.filepath
sys.path.insert(0,str(Path(__file__).parent.resolve()))
import studies as g
import portraits
from studies import tube,loft,orb,patch,box,begin,done,mesh,sp,interp,path
g.ver=0
g.count=24
g.head_scale=.925
g.polish=True
g.new_model("Fine contour • individual pattern pieces")
g.scene.name="01 • Working wardrobe"
g.paint.update({"brow":"29232a","mouth":"9f5948","lowerlip":"bb725f",
    "navy":"273e53","denim":"3b536b","trouser":"403b43","chalk":"f1eee7","charcoal":"242938",
    "binding":"29483d","bistro":"874a40","selvedge":"a06652","inkblue":"243746","tea":"b99762","plum":"71354d"})
output=Path("artwork/3d/wardrobe").resolve()
output.mkdir(exist_ok=True,parents=True)
(output/".gdignore").touch()
modules={}
def module(name,ob,weights):
    ob.name=name+"__"+str(len(modules.get(name,[]))+1)
    ob.data.name=ob.name
    ob.parent=None
    modules.setdefault(name,[]).append((ob,weights))
    return ob
def part(name,weights="Spine"):
    return module(name,done(),weights)
def scaled(z,a,b):
    t=max(0,min(1,(z-a)/(b-a)))
    return t*t*(3-2*t)
def upper(p):
    return {"Pelvis":1-scaled(p.z,1.065,1.235),"Spine":scaled(p.z,1.065,1.235)}
def leg(p):
    s="_R" if p.x<0 else "_L"
    b=scaled(p.z,.404,.545)
    a=scaled(p.z,.736,.844)
    # Keep the hem and cuff clear of the shoe during heel strike and toe off.
    ankle=1-scaled(p.z,.163,.3)
    return {"Pelvis":a,"Thigh"+s:b*(1-a),"Shin"+s:1-b-ankle,"Foot"+s:ankle}
def drape(p):
    # Move the skirt and its pocket together clear of each passing thigh.
    a=.66*(1-scaled(p.z,.68,.917))*scaled(abs(p.x),0,.085)
    return {"Pelvis":1-a,("Thigh_R" if p.x<0 else "Thigh_L"):a}
def neck(p):
    a=scaled(p.z,1.465,1.557)
    return {"Spine":1-a,"Head":a}
# One cut per boundary and a shared rest space. No torso mesh lives under a shirt.
N=64
waist=(1.062,0,0,.133,.105)
chest=[waist,(1.1,0,0,.127,.095),(1.142,0,0,.128,.092),(1.206,0,.005,.143,.108),
       (1.264,0,.014,.16,.121),(1.305,0,.012,.163,.121),(1.337,0,.008,.166,.111),
       (1.383,0,0,.178,.093),(1.415,0,0,.177,.084),(1.435,0,0,.144,.072),
       (1.458,0,.003,.075,.06),(1.465,0,.003,.046,.046)]
wrap=[(.661,0,.006,.22,.16),(.71,0,.004,.208,.151),(.829,0,.002,.19,.139),
      (.922,0,0,.18,.13),(.987,0,0,.157,.116),(1.02,0,0,.14,.112),waist]
pants=[(.677,0,0,.166,.095),(.766,0,0,.165,.095),(.847,0,0,.178,.114),(.921,0,0,.168,.117),(1.02,0,0,.138,.11),waist]
def point(profile,i,z,off=0):
    _,x,y,w,d=interp(profile,z)
    a=i*2*pi/N
    return V((x+(w+off)*sp(sin(a),.865),y+(d+off)*sp(cos(a),.865),z))
def panel(profile,ids,heights,color,offset=0):
    grid=[[point(profile,i,z,offset) for i in ids] for z in heights]
    n=len(ids)
    faces=[]
    for j in range(len(heights)-1):
        for i in range(n-1):
            k=j*n+i
            faces.append((k,k+1,k+n+1,k+n))
    mesh([v for row in grid for v in row],faces,color,True)
def seam(prof,points,c,offset=.0025,r=.00175):
    tube([point(prof,i,z,offset) for i,z in points],r,c,6)
def belt(prof,z,c,r=.0025):
    seam(prof,[(i,z) for i in range(N+1)],c,.001,r)
def obj_start():begin("part")
def button(profile,i,z):
    x,y,h=point(profile,i,z,.002)
    orb(x,y,h,.005,.004,.005,"gold")
def strap_line(points,width,c):
    pairs=[]
    for i,p in enumerate(points):
        tangent=points[min(i+1,len(points)-1)]-points[max(0,i-1)]
        axis=V((1,0,0))
        axis=(axis-tangent.normalized()*tangent.normalized().dot(axis)).normalized()
        pairs.extend([p-axis*width,p+axis*width])
    mesh(pairs,[(i,i+1,i+3,i+2) for i in range(0,len(pairs)-2,2)],c,True)
    for t in (0,1):tube(pairs[t::2],.00135,"stroke",5)
def shoulder_strap(s):
    pts=[]
    for z,i in [(1.305,4.2),(1.337,4.5),(1.383,4.5),(1.415,4.5),(1.435,5.6),(1.447,7.5),(1.455,10.2)]:
        pts.append(point(chest,i*s,z,.014 if z>1.43 else .009))
    pts+= [V((.085*s,.025,1.464)),V((.083*s,0,1.466)),V((.085*s,-.025,1.464))]
    for z,i in [(1.455,10.2),(1.447,7.5),(1.435,5.6),(1.415,4.5),(1.383,3.7),(1.337,2.6),
                (1.305,1.7),(1.264,.7),(1.246,0),(1.206,-1.2),(1.142,-3.4),(1.1,-5),(1.064,-6)]:
        pts.append(point(chest,32-s*i,z,.014 if (s>0 and z>1.1) or z>1.43 else .009))
    strap_line(pts,.0115,"strap")
    p=point(chest,s*4.5,1.337,.014)
    box(*p,.032,.011,.022,"gold")
    box(p.x,p.y+.005,p.z,.021,.009,.009,"leather")
    p=point(chest,s*4.2,1.317,.018)
    orb(*p,.004,.004,.004,"gold")

# All heads share one neck socket and separate hair and jewellery.
for i in range(len(portraits.HEADS)):portraits.sculpt(i,part)
portraits.finish(part)
portraits.hairstyles(part)
portraits.barber(part)
obj_start()
panel([chest[-1],(1.49,0,-.004,.039,.042),(1.552,0,-.009,.038,.045),(1.602,0,-.005,.044,.052)],
      range(N+1),[1.465,1.49,1.552,1.602],"skin")
part("person",neck)
g.arms(False)
for ob in list(g.coll.objects):
    if ob.type!="MESH":continue
    suffix="_R" if "-1" in ob.name else "_L"
    if ob.name.startswith("06"):
        bpy.data.objects.remove(ob,do_unlink=True)
        continue
    if ob.name.startswith("07"):
        def weight(p,side=suffix):
            wrist=V((-.424,-.222,1.293)) if side=="_R" else V((.313,-.036,.81))
            direction=(wrist-V((-.267,-.047,1.089) if side=="_R" else (.267,.018,1.089))).normalized()
            hand=scaled((p-wrist).dot(direction),-.024,.029)
            return {"Hand"+side:hand,"Forearm"+side:1-hand}
        # A separate finger curl keeps the palm open under a serving tray.
        ob.shape_key_add(name="Basis")
        curled=ob.shape_key_add(name="Grip")
        wrist=V((-.424,-.222,1.293)) if suffix=="_R" else V((.313,-.036,.81))
        palm=V((-.946,-.321,.259) if suffix=="_R" else (-.032,-.182,-.983)).normalized()
        flex=V((.25,.05,.97) if suffix=="_R" else (-1.,0.,0.))
        flex=(flex-palm*palm.dot(flex)).normalized()
        for v in curled.data:
            distance=(v.co-wrist).dot(palm)
            arc=max(0,distance-.069)
            if arc>0:
                angle=min(3.5,arc/.024)
                v.co+=palm*(.024*sin(angle)-arc)+flex*(.024*(1-cos(angle)))
        module("person",ob,weight)
    if ob.name.startswith("08"):module("tray",ob,"Hand_R")

def upper_ring(s,t,r):
    top=V((s*.168,.002,1.395))
    axis=V((s*.267,.047 if s<0 else -.018,1.089))-top
    v=axis.cross(V((1,0,0))).normalized()
    u=v.cross(axis).normalized()
    return [top+axis*t+r*(u*cos(i*pi/10)+v*sin(i*pi/10)) for i in range(20)]

def sleeve_strip(s,rows,color):
    grid=[upper_ring(s,*row) for row in rows]
    faces=[(k*20+i,k*20+(i+1)%20,(k+1)*20+(i+1)%20,(k+1)*20+i) for k in range(len(rows)-1) for i in range(20)]
    mesh(sum(grid,[]),faces,color,True)

# Terminate the sleeve above the swept volume of the bent forearm.
# Identical points and upper arm weights on both sides of this seam.
cuff=(.686,.046)
for s,side in [(-1,"_R"),(1,"_L")]:
    obj_start()
    sleeve_strip(s,[cuff,(.765,.043),(.88,.041),(.987,.043),(1.05,.037),(1.107,.022),(1.123,0.)],"skin")
    part("person","UpperArm"+side)

# Adjacent panel edges are generated from the identical grid in the identical space.
lower=[row[0] for row in chest[:7]]
higher=[row[0] for row in chest[6:]]
for idx,(style,base,trim) in enumerate([("oxford","linen","cuff"),("chef","chalk","chalk"),("denim","denim","inkblue")]):
    obj_start()
    panel(chest,range(8,57),lower,base)
    if style=="chef":
        panel(chest,range(N+1),higher[:-2],base)
        panel(chest,range(N+1),higher[-3:],"navy")
        for s in (-1,1):
            seam(chest,[(s*2,1.343),(s*2,1.383),(s*2,1.415),(s*2,1.435)],"inkblue")
            for z in [1.36,1.411]:button(chest,1.5*s,z)
    else:
        # Cut a V and two collar folds into the surface. There is no shirt
        # behind the exposed neckline and no underlying lapel to z-fight.
        panel(chest,range(7,58),higher,base)
        panel(chest,range(-7,8),higher[:2],base)
        for s in (-1,1):
            inside=[0,1,2,3,4]
            outside=[2,4,5,6,7]
            for j,(a,b) in enumerate(zip(higher[1:],higher[2:])):
                for i in range(7):
                    v=[point(chest,s*u,z) for u,z in [(i,a),(i+1,a),(i+1,b),(i,b)]]
                    for f,k in [((0,1,2),j),((0,2,3),j+1)]:
                        mat="skin" if i<inside[k] else trim if i<outside[k] else base
                        mesh(v,[f],mat,True)
            for edge in (inside,outside):
                seam(chest,[(i*s,z) for i,z in zip(edge,higher[1:])],"stroke",.001,.00135)
            seam(chest,[(s*i,1.383) for i in range(3)],"stroke",.001,.00135)
        button(chest,0,1.359)
    part(style,upper)
    obj_start()
    panel(chest,range(-8,9),lower,base)
    for j in [-1,1] if style=="chef" else [0]:
        seam(chest,[(j*4,max(1.065,z)) for z in lower],"inkblue" if style!="oxford" else "fold",.0022,.0012)
        for z in [1.09,1.154,1.218,1.282]:button(chest,j*3,z)
    if style=="denim":
        panel(chest,range(2,7),[1.21,1.264,1.305,1.32],"inkblue",.004)
        seam(chest,[(i,1.312) for i in range(2,7)],"tea",.006,.001)
    part(style+"_front",upper)
    for s,side in [(-1,"_R"),(1,"_L")]:
        obj_start()
        sleeve_strip(s,[(-.09,0.),(-.064,.048),(.034,.068),(.15,.074),(.31,.066),(.405,.072),
                      (.446,.063),(.512,.074),(.542,.063),(.569,.059)],base)
        sleeve_strip(s,[(.569,.059),(.575,.071),(.592,.073),(.66,.066),(.68,.061),cuff],trim)
        part(style,"UpperArm"+side)
obj_start()
panel(chest,range(-8,9),lower,"apron")
for s in (-1,1):
    seam(chest,[(8*s,z) for z in lower],"deep")
    shoulder_strap(s)
seam(chest,[(i,1.337) for i in range(-8,9)],"deep")
seam(chest,[(i,1.326) for i in range(-8,9)],"pocket",.002,.001)
part("bib",upper)

# Wrap replaces the seat and upper thighs. This avoids double surfaces across
# the waist and gets rid of trousers that could poke through the hem.
for key,col,border,profile in [("waist","bistro","selvedge",wrap),("wrap","apron","pocket",wrap),("slacks_belt","pants","strap",pants),("chinos_belt","tea","strap",pants)]:
    obj_start()
    levels=[r[0] for r in profile]
    if key.endswith("_belt"):levels=levels[2:]
    panel(profile,range(N+1),levels[:-1],col)
    panel(profile,range(N+1),levels[-2:],border)
    belt(profile,levels[-2],"stroke")
    belt(profile,1.058,"deep")
    if not key.endswith("_belt"):
        belt(profile,.672,border,.0021)
        panel(profile,range(-10,-1),[.742,.829,.92],border,.003)
        for i in (-10,-2):seam(profile,[(i,z) for z in [.742,.829,.92]],"stroke",.005,.0015)
        for z in [.742,.92]:seam(profile,[(i,z) for i in range(-10,-1)],"stroke",.005,.0015)
        for s in [-1,1]:
            seam(profile,[(s*12,z) for z in levels],border,.002,.002)
            path([(0,-.125,1.044),(.057*s,-.148,1.067),(.107*s,-.152,1.049),(.078*s,-.153,1.012),(.01*s,-.152,1.04)],
                 .022,border,9,True,.4)
            path([(0,-.154,1.044),(.044*s,-.15,.983),(.057*s,-.143,.897)],.014,col,9,True,.28)
        path([(0,-.105,1.04),(0,-.13,1.04),(0,-.158,1.04)],.02,border,10)
        orb(0,-.158,1.04,.022,.018,.024,border)
    else:
        box(0,.114,1.042,.067,.014,.037,"gold")
        box(0,.12,1.042,.052,.011,.024,"leather")
    part(key,"Pelvis" if key.endswith("_belt") else drape)
obj_start()
for i in range(8):
    def towel(j,z):
        return point(wrap,4.8+.67*j,z,.015+.005*cos(pi*j))
    for a,b in zip([1.057,1.02,.987,.922,.849,.835,.821,.81,.79],[1.02,.987,.922,.849,.835,.821,.81,.79,.77]):
        mesh([towel(i,a),towel(i+1,a),towel(i+1,b),towel(i,b)],[(0,1,2,3)],"stripe" if a in [.849,.821] else "fold" if i%4==1 else "towel")
for j in (0,8):tube([towel(j,v) for v in [1.057,1.02,.987,.922,.79,.77]],.0012,"crease")
part("towel",drape)

# A shared trouser seam below the apron hem. The two inside legs join along
# one inseam when the apron comes off. The wrap replaces the upper piece.
for key,col,border in [("slacks","pants","press"),("chinos","tea","selvedge")]:
    for s in (-1,1):
        obj_start()
        x=.102*s
        y=.047 if s<0 else -.046
        h=.068 if key=="slacks" else .058
        profile=[(.113,x,y,h,.082),(.13,x,y,h+.001,.081),(.16,x,y,h-.002,.078),(.219,x,y,h-.005,.073),
                 (.34,.098*s,y*.57,.063,.077),(.435,.093*s,y*.48+.023,.06,.074),
                 (.462,.093*s,y*.45+.026,.064,.078),(.513,.091*s,y*.45+.022,.061,.077),
                 (.608,.09*s,y*.16,.068,.082),(.699,.088*s,0,.074,.085)]
        panel(profile,range(N+1),[r[0] for r in profile],col)
        seam(profile,[(i,.124) for i in range(N+1)],border,.0015,.001)
        seam(profile,[(s*16,min(.695,r[0])) for r in profile],border,.002,.0012)
        if key=="slacks":
            seam(profile,[(0,r[0]) for r in profile[1:-3]],"edge",.001,.001)
        else:
            panel(profile,range(N+1),[.114,.13,.153],col,.003)
        part(key,leg)
        obj_start()
        apron_cut=[point(profile,i*s,.699) for i in range(N)]
        hip=[point(pants,s*i,.847) for i in range(33)]
        for i in range(1,32):
            hip.append(V((0,-.114*cos(i*pi/32),.847-.078*sin(i*pi/32))))
        rows=[apron_cut,[a.lerp(b,.54) for a,b in zip(apron_cut,hip)],hip]
        mesh(sum(rows,[]),[(j*N+i,j*N+(i+1)%N,(j+1)*N+(i+1)%N,(j+1)*N+i) for j in [0,1] for i in range(N)],col,True)
        part(key+"_upper",leg)
for name,body,base in [("derby","shoe","sole"),("trainers","chalk","rim")]:
    for s in (-1,1):
        obj_start()
        x,y=.102*s,.047 if s<0 else -.046
        lift=.008 if name=="trainers" else 0.
        loft([(.003,x,y+.041,.062,.14),(.02+lift,x,y+.04,.065,.143),(.031+lift,x,y+.04,.063,.138)],base,24,.64,True)
        loft([(.03+lift,x,y+.04,.062,.136),(.048+lift,x,y+.04,.062,.134),(.065+lift,x,y+.034,.059,.124),
              (.08+lift,x,y+.017,.056,.109),(.099,x,y+.002,.052,.076),(.11,x,y,.049,.057),(.149,x,y,.042,.053)],body,24,.8,True)
        for j in range(3):
            Y=y+.077+j*.012
            Z=.103-j*.006+lift*.5
            tube([(x-.024,Y-.005,Z),(x+.024,Y+.003,Z-.005)],.0026,"lace" if name=="derby" else "rim",6)
        if name=="trainers":
            for j in range(2):
                tube([(x+s*.061,y+.06+j*.018,.043),(x+s*.055,y+.023+j*.018,.083)],.004,"rim")
        part(name,"Foot_R" if s<0 else "Foot_L")

# Personal kit uses the same bones and rest matrices in the studio, wardrobe and live floor.
g.paint.update({"grip":"29242b","mucky":"534338","rubber":"332e30","duct":"aaa9a5","fray":"ddd8c8",
                "faded":"977354","vent":"130f17","sport":"183948","mint":"57dec1",
                "laceup":"e8efea","clover":"23b56f","waffle":"f2e0bb","ruby":"c04939"})
for s in (-1,1):
    foot="Foot_R" if s<0 else "Foot_L"
    x,y=.102*s,.047 if s<0 else -.046
    for shoe in ["clogs","work_sneakers"]:
        obj_start()
        clogs=shoe=="clogs"
        upper_paint="mucky" if clogs else "sport"
        for j in range(8):
            box(x,y-.073+.033*j,.008,.108 if j in (0,7) else .125,.023,.014,"grip")
        loft([(.009,x,y+.041,.064,.139),(.022,x,y+.041,.071,.149),(.039,x,y+.041,.069,.148)],
              "rubber" if clogs else "laceup",24,.70,False)
        loft([(.036,x,y+.041,.068,.146),(.052,x,y+.041,.069,.143),(.069,x,y+.038,.064,.132),
              (.08,x,y+.031,.061,.117),(.095,x,y+.007,.056,.076),(.109,x,y,.051,.058),(.146,x,y,.042,.052)],upper_paint,24,.75)
        if clogs:
            for u in [-1,1]:
                orb(x+u*.059,y+.012,.075,.009,.012,.012,"faded")
                orb(x+u*.065,y+.012,.076,.005,.008,.008,"vent")
            for j in range(3):
                for i in range(-2,3):
                    orb(x+i*.018,y+.056+j*.020,.099-j*.005-abs(i)*.003,.005,.006,.003,"vent",8)
            # Mismatched strips with bent ends. Leave the perforations and toe exposed.
            for j in range(1 if s==1 else 2):
                z=.001*j
                a=.116+j*.019
                def band(t,c):
                    line=[(x+u*.069,y+a+t+u*s*(.012 if j==0 else -.017),h+z) for u,h in
                          [(-1,.039),(-.94,.065),(-.61,.081),(0,.088),(.64,.08),(.94,.062),(1,.039)]]
                    tube(line,.003,c,5,False)
                for k in range(-4,5):band(k*.004,"fray" if k in [-4,3] else "duct")
            for j in range(5):
                orb(x+.037*sin(j*3+s),y+.182-.003*j,.043+.004*j,.009,.005,.003,"faded",7)
            orb(x+s*.023,y+.180,.051,.018,.008,.012,"vent")
        else:
            for u in [-1,1]:
                for j in range(3):
                    tube([(x+u*.069,y+.042+.021*j,.042),(x+u*.059,y+.009+.021*j,.084)],.005,"mint")
            for j in range(4):
                a=.05+.019*j
                tube([(x-.033,y+a,.099-.005*j),(x,y+a-.006,.105-.005*j),
                      (x+.033,y+a,.099-.005*j)],.003,"laceup")
        part(shoe,foot)
    for name,base,stripe in [("socks","waffle","ruby"),("compression_socks","sport","mint")]:
        obj_start()
        loft([(.091,x,y,.056,.076),(.124,x,y,.053,.069),(.15,x,y,.051,.062)],base,24)
        for h in [.101,.109]:
            loft([(h,x,y,.056,.075),(h+.004,x,y,.056,.075)],stripe,24)
        part(name,foot)
obj_start()
# The left wrist is in a neutral pose at bind time.
for z in [.831,.839]:
    tube([(.311+.036*cos(i*pi/12),.032+.036*sin(i*pi/12),z+.005*cos(i*pi/12)) for i in range(25)],.0045,"gold")
for i in range(4):
    orb(.349,.035+.010*cos(i*pi/2),.817+.010*sin(i*pi/2),.005,.009,.009,"clover")
orb(.35,.035,.817,.006,.006,.006,"gold")
part("bracelet","Forearm_L")
for key,X in [("pocket_timer",-.071),("memo",-.114),("crosswords",.013)]:
    obj_start()
    Y=.123 if key!="memo" else .096
    if key=="pocket_timer":
        box(X,Y,.99,.055,.027,.067,"grip")
        box(X,Y+.014,1.001,.044,.005,.026,"mint")
        for i in [-1,0,1]:orb(X+i*.012,Y+.016,.974,.004,.003,.004,"ruby" if i==0 else "fray")
    else:
        box(X,Y,.983,.075,.025,.112,"ruby" if key=="memo" else "sport")
        box(X,Y+.012,.99,.061,.007,.084,"waffle")
        for j in range(5):
            if key=="memo":box(X,Y+.017,1.016-.014*j,.048,.002,.002,"grip")
            else:
                for i in range(4):
                    if (i+j*2)%3==0:box(X-.018+.012*i,Y+.017,1.016-.013*j,.011,.002,.011,"sport")
        box(X,Y+.02,.949,.08,.012,.035,"rubber")
    part(key,"Pelvis")

# All exports use identical inverse bind transforms, names, order and units.
arm=bpy.data.armatures.new("Fine contour • v1")
rig=bpy.data.objects.new("RRO_Fine_01",arm)
g.coll.objects.link(rig)
bpy.context.view_layer.objects.active=rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
def joint(name,p,q,parent=None):
    b=arm.edit_bones.new(name)
    b.head=g.pt(p);b.tail=g.pt(q)
    if parent:b.parent=arm.edit_bones[parent]
joint("Pelvis",(0,0,.9),(0,0,1.062))
joint("Spine",(0,0,1.062),(0,0,1.465),"Pelvis")
joint("Head",(0,0,1.465),(0,0,1.721),"Spine")
for s in (-1,1):
    suffix="_R" if s<0 else "_L"
    elbow=(s*.267,.047 if s<0 else -.018,1.089)
    wrist=(-.424,.222,1.293) if s<0 else (.313,.036,.81)
    palm=(-.523,.269,1.321) if s<0 else (.31,.055,.694)
    joint("UpperArm"+suffix,(s*.168,.002,1.395),elbow,"Spine")
    joint("Forearm"+suffix,elbow,wrist,"UpperArm"+suffix)
    joint("Hand"+suffix,wrist,palm,"Forearm"+suffix)
    y=.047 if s<0 else -.046
    knee=(.093*s,y*.45+.026,.462)
    joint("Thigh"+suffix,(.086*s,0,.896),knee,"Pelvis")
    joint("Shin"+suffix,knee,(.102*s,y,.106),"Thigh"+suffix)
    joint("Foot"+suffix,(.102*s,y,.106),(.102*s,y+.15,.055),"Shin"+suffix)
bpy.ops.object.mode_set(mode="OBJECT")
arm.display_type="STICK"
rig.show_in_front=False
default=["person","ines","hair","earrings","oxford","bib","wrap","towel","slacks","derby","tray"]
index={"rig":"RRO_Fine_01","default":default,"bones":[b.name for b in arm.bones],"parts":{}}
index.update({"heads":portraits.HEADS,"hair":portraits.HAIR,"headScale":portraits.HEAD_SCALE})

def add_frame(ob):
    # One matched shape key across torso, sleeve, shirt front and bib. Keep
    # the shared cuff, neck and waist rings fixed in both silhouettes.
    ob.shape_key_add(name="Basis")
    broad=ob.shape_key_add(name="Broad")
    for v in broad.data:
        x,y,z=v.co
        amount=scaled(z,1.064,1.29)*(1-scaled(z,1.421,1.465))
        if abs(x)>.168:amount*=scaled(z,1.222,1.315)
        v.co.x=x*(1+.147*amount)
        v.co.y=y*(1-.145*amount*(1-scaled(abs(x),.134,.19)))
        if z>1.465 and abs(x)<.062:
            v.co.x=x*(1+.35*scaled(z,1.465,1.511))

edition_role=sys.argv[sys.argv.index("--edition-role")+1] if "--edition-role" in sys.argv else None
rare_only="--rare-only" in sys.argv or bool(edition_role)
personal_only="--personal-only" in sys.argv
tailoring_only="--tailoring-only" in sys.argv
personal={"clogs","work_sneakers","socks","compression_socks","bracelet","pocket_timer","memo","crosswords"}
if personal_only or rare_only or tailoring_only:index=json.loads((output/"index.json").read_text(encoding="utf-8"))
if not personal_only and not rare_only:
    import tailoring
    index["tailoring"]=tailoring.build(part,chest,upper,sleeve_strip,pants,leg)
if not personal_only and not tailoring_only:
    import edition_build
    if not edition_role:
        index["parts"]={k:v for k,v in index["parts"].items() if not k.startswith(("ed_","band_"))}
        index["editions"]={}
    pieces=edition_build.build(part,sleeve_strip,chest,upper,edition_role)
    assert pieces, "No matching editions"
    index["editions"].update(pieces)
rest=None
for key,objects in modules.items():
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for ob,weights in objects:
        if key in ["oxford","chef","denim","oxford_front","chef_front","denim_front","bib"] or (key=="person" and weights==neck) or key.startswith(("band_","ed_shirt_")) or (key.startswith("ed_") and weights=="Spine") or (key.startswith("cut_") and (weights==upper or str(weights).startswith("UpperArm"))):
            add_frame(ob)
        if key.startswith("cut_"):
            # Rest-space coordinates keep the weave attached while the body bends.
            uv=ob.data.uv_layers.new(name="Cloth")
            for corner in ob.data.loops:
                x,y,z=ob.data.vertices[corner.vertex_index].co
                uv.data[corner.index].uv=(x+.49*y,z+.16*y)
        ob.select_set(True)
        ob.parent=rig
        mod=ob.modifiers.new("Skinned to RRO_Fine_01","ARMATURE")
        mod.object=rig
        groups={b.name:ob.vertex_groups.new(name=b.name) for b in arm.bones}
        if isinstance(weights,str):
            groups[weights].add(list(range(len(ob.data.vertices))),1,"REPLACE")
        else:
            for v in ob.data.vertices:
                entries=weights(v.co)
                assert abs(sum(entries.values())-1)<.00001
                for b,w in entries.items():
                    if w>0:groups[b].add([v.index],w,"REPLACE")
    if rare_only and not key.startswith(("ed_","band_")):continue
    if tailoring_only and not key.startswith("cut_"):continue
    if personal_only and key not in personal:continue
    target=output/(key+".glb")
    res=bpy.ops.export_scene.gltf(filepath=str(target),export_format="GLB",use_selection=True,
        export_skins=True,export_def_bones=False,export_animations=False,export_morph=True)
    assert "FINISHED" in res
    raw=target.read_bytes()
    doc=json.loads(raw[20:20+int.from_bytes(raw[12:16],"little")])
    skin=doc["skins"][0]
    names=[doc["nodes"][i]["name"] for i in skin["joints"]]
    assert set(names)==set(index["bones"]) and all("skin" in n for n in doc["nodes"] if "mesh" in n)
    view=doc["bufferViews"][doc["accessors"][skin["inverseBindMatrices"]]["bufferView"]]
    start=28+int.from_bytes(raw[12:16],"little")+view.get("byteOffset",0)
    binds=(names,raw[start:start+view["byteLength"]])
    if rest is not None:assert rest==binds
    rest=binds
    index["parts"][key]={"meshes":len(objects),"sha256":hashlib.sha256(raw).hexdigest()}
(output/"index.json").write_text(json.dumps(index,indent=2)+"\n",encoding="utf-8")
bpy.ops.object.select_all(action="DESELECT")
for name,objects in modules.items():
    folder=bpy.data.collections.new(name)
    g.coll.children.link(folder)
    for ob,_ in objects:
        folder.objects.link(ob);g.coll.objects.unlink(ob)
    folder.hide_viewport=folder.hide_render=name not in default
bpy.data.objects.remove(g.root,do_unlink=True)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=="VIEW_3D":
            view=area.spaces.active
            view.region_3d.view_rotation=(V((0,0,.92))-V((-.4,-8,1.76))).to_track_quat("-Z","Y")
            view.region_3d.view_distance=2.66
            view.region_3d.view_location=(0,0,.92)
            view.region_3d.view_perspective="ORTHO"
            view.overlay.show_overlays=False
            view.shading.type="SOLID"
            view.shading.color_type="MATERIAL"
            view.shading.show_object_outline=True
            view.shading.show_cavity=True
g.scene.frame_set(1)
rig.pose.bones["Head"].scale=(1.50/portraits.HEAD_SCALE,)*3
g.scene["Head scale"]="Locked to 150% in the creator and during play."
g.scene["Build"]="Use Broad on the neck, shirt, sleeve, chest insert and bib together."
Path("release").mkdir(exist_ok=True)
bpy.context.preferences.filepaths.save_version=0
blend="release/RRO-Fine-Contour-Kit.blend" if personal_only else "release/RRO-Fine-Contour.blend"
if rare_only and not edition_role:
    edition_build.arrange(index["editions"],modules)
    blend="release/RRO-Rare-Gear.blend"
if tailoring_only:
    import tailoring_display
    tailoring_display.arrange(modules,tailoring)
    blend="release/RRO-Clothing-Studio.blend"
if not edition_role:bpy.ops.wm.save_as_mainfile(filepath=str(Path(blend).resolve()),compress=True)
if tailoring_only and "--icons" in sys.argv:
    tailoring_display.icons(modules,tailoring,output)
print("Exported",len(modules),"independent parts •",len(arm.bones),"common bones")

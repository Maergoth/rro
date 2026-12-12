"""Three original, editable 3D silhouette studies. Run only in a fresh Blender background process."""
import math, bpy, bmesh, os
from math import pi, cos, sin, sqrt, atan2
from mathutils import Vector as V, Matrix
from pathlib import Path
assert bpy.app.background and not bpy.data.filepath
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system="METRIC"
scene.name="Service • silhouette studies"
dst=Path("artwork/3d/studies").resolve()
dst.mkdir(exist_ok=True,parents=True)
(dst/".gdignore").touch()
paint={
 "outline":"201c28","stroke":"34212a","skin":"c97f57","ear":"9e513e","cheek":"b15c43","nose":"e8a678",
 "lips":"9e3740","liplight":"de7160","eye":"fbecd8","iris":"67432d","glint":"fffaf2",
 "hair":"29232a","curl":"3b2c31","lock":"6a453b","shine":"a76c4a",
 "linen":"f6eadd","cuff":"e7dccc","fold":"bcab9f","crease":"695856",
 "apron":"315746","pocket":"3e6453","pleat":"203e38","deep":"182a2b","stitch":"b8b183",
 "strap":"774537","leather":"9c5d39","towel":"fbf2dd","stripe":"b33938",
 "pants":"3c3840","press":"272532","edge":"645961","shoe":"533932","sole":"221e25","lace":"b68e69",
 "gold":"d59748","glaze":"fff3dc","coffee":"48261d","rim":"274642","cupband":"bd8848",
 "tray":"45302b","umber":"875032","oak":"b17a46","walnut":"693c2c","mint":"4d796b","wine":"843c40",
 "metal":"5d6666","deepwood":"4c3025","marble":"eee2c9","pad":"c55b45","tape":"9a9989"
}
def linear(v):return v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4
mats={}
def mat(name):
    if name not in mats:
        c=tuple(linear(c/255) for c in bytes.fromhex(paint[name]))+(1,)
        m=bpy.data.materials.new(name)
        m.use_nodes=True
        m.diffuse_color=c
        sh=m.node_tree.nodes.get('Principled BSDF')
        sh.inputs["Base Color"].default_value=c
        sh.inputs["Roughness"].default_value=.79
        mats[name]=m
    return mats[name]

# Work in artist coordinates, X across the page, Y toward the viewer, Z up.
def pt(p):
    x,y,z=transform(V(p))
    return (x,-y,z)
def identity(p):return p
transform=identity
def begin(name):
    global vs,fs,ids,smooth,mnames,group
    vs=[];fs=[];ids=[];smooth=[];mnames=[];group=name
def mesh(verts,faces,color,soft=False):
    offset=len(vs)
    vs.extend([pt(p) for p in verts])
    if color not in mnames:mnames.append(color)
    for f in faces:
        fs.append([i+offset for i in f]); ids.append(mnames.index(color)); smooth.append(soft)
def done():
    me=bpy.data.meshes.new(group)
    me.from_pydata(vs,[],fs)
    for c in mnames:me.materials.append(mat(c))
    me.polygons.foreach_set("material_index",ids)
    me.polygons.foreach_set("use_smooth",smooth)
    b=bmesh.new()
    b.from_mesh(me)
    bmesh.ops.recalc_face_normals(b,faces=list(b.faces))
    b.to_mesh(me);b.free()
    me.update()
    ob=bpy.data.objects.new(group,me)
    coll.objects.link(ob);ob.parent=root
    return ob

def sp(v,p):return math.copysign(abs(v)**p,v)
def shell(rows,c,soft=False):
    n=len(rows[0])
    faces=[]
    for j in range(len(rows)-1):
        for i in range(n):
            a=j*n+i; b=j*n+(i+1)%n
            faces.append([a,b,b+n,a+n])
    faces.extend([list(reversed(range(n))),list(range(n*(len(rows)-1),n*len(rows)))])
    mesh([v for row in rows for v in row],faces,c,soft)
def loft(profile,c,segments=None,exp=1,soft=None,wave=0):
    seg=segments or count
    rows=[]
    for i,(z,x,y,w,d) in enumerate(profile):
        row=[]
        for j in range(seg):
            a=j*2*pi/seg
            r=1+wave*sin(5*a+i*.92)
            row.append((x+w*r*sp(sin(a),exp),y+d*r*sp(cos(a),exp),z))
        rows.append(row)
    shell(rows,c,polish if soft==None else soft)
def orb(x,y,z,rx,ry,rz,c,n=12,soft=True):
    loft([(z+rz*sin(t),x,y,rx*max(.025,cos(t)),ry*max(.025,cos(t))) for t in [-pi/2,-1.06,-.54,0,.54,1.06,pi/2]],c,n,1,soft)
def tube(points,rd,c,n=8,soft=True,aspect=1,axis=None):
    path=list(map(V,points))
    radii=rd if type(rd) in (list,tuple) else [rd]*len(path)
    rings=[]
    u=V(axis or (1,0,0))
    for i,p in enumerate(path):
        t=(path[min(i+1,len(path)-1)]-path[max(0,i-1)]).normalized()
        if abs(t.dot(u))>.98:u=V((0,0,1)) if abs(t.z)<.95 else V((0,1,0))
        u=(u-t*t.dot(u)).normalized()
        v=t.cross(u)
        rings.append([p+radii[i]*(sin(2*pi*k/n)*u+cos(2*pi*k/n)*v*aspect) for k in range(n)])
    shell(rings,c,soft)
def path(points,r,c,n=7,soft=True,aspect=1,steps=3):
    # A tapered Catmull-Rom sweep with transported cross sections.
    a=[V((*p,float(r[i] if isinstance(r,(list,tuple)) else r))) for i,p in enumerate(points)]
    vals=[]
    for i in range(len(a)-1):
        p0,p1,p2,p3=a[max(i-1,0)],a[i],a[i+1],a[min(i+2,len(a)-1)]
        for j in range(steps):
            u=j/steps
            vals.append(.5*((2*p1)+(-p0+p2)*u+(2*p0-5*p1+4*p2-p3)*u*u+(-p0+3*p1-3*p2+p3)*u*u*u))
    vals.append(a[-1])
    tube([v.xyz for v in vals],[max(.00015,v.w) for v in vals],c,n,soft,aspect)
def patch(points,c,thick=.001):
    # Sewn-on appliques, angular fabric shadows and ink details.
    pts=list(map(V,points))
    center=sum(pts,V((0,0,0)))/len(pts)
    verts=pts+[center,center-V((0,thick,0))]
    N=len(pts)
    faces=[]
    for k in range(N):
        faces.extend([(k,(k+1)%N,N),((k+1)%N,k,N+1)])
    mesh(verts,faces,c)
def box(x,y,z,w,d,h,c,b=.002):
    b=min(b,min(w,d,h)*.39)
    p=[]
    for Z,r in [(z-h/2,b),(z-h/2+b,0),(z+h/2-b,0),(z+h/2,b)]:
        X=w/2-r;Y=d/2-r
        p.append([(x+i*X,y+j*Y,Z) for i,j in [(-1,1),(1,1),(1,-1),(-1,-1)]])
    shell(p,c)
def hoop(x,y,z,w,h,r,c,axis='xz'):
    tube([(x+cos(a)*w,y+sin(a)*h,z) if axis=='xy' else (x+cos(a)*w,y,z+sin(a)*h) for a in [i*pi/12 for i in range(25)]],r,c,6)
def disk(x,y,z,r,h,c,taper=1):
    loft([(z-h/2,x,y,r,r),(z+h/2,x,y,r*taper,r*taper)],c,28,1,True)
def interp(profile,z):
    for i in range(1,len(profile)):
        if profile[i][0]>=z:
            f=min(1,max(0,(z-profile[i-1][0])/(profile[i][0]-profile[i-1][0])))
            return tuple(a+(b-a)*f for a,b in zip(profile[i-1],profile[i]))
    return profile[-1]
def surface_y(profile,x,z,e=1):
    _,X,Y,W,D=interp(profile,z)
    return Y+D*max(0,1-min(1,abs((x-X)/W))**(2/e))**(e*.5)
def mark(profile,coords,c,d=.002,e=1):
    patch([(x,surface_y(profile,x,z,e)+d,z) for x,z in coords],c)
def line(profile,coords,c,r,d=.003,e=1):
    tube([(x,surface_y(profile,x,z,e)+d,z) for x,z in coords],r,c,6)

def head(earrings=True):
    global transform
    def local(p):
        return V((-.01,.007,1.615))+Matrix.Rotation(.08,3,'Z')@Matrix.Rotation(-.064,3,'X')@(p*head_scale)
    transform=local
    begin("01 • Face and neck")
    fp=[(-.108,0,.057,.016,.022),(-.102,0,.042,.031,.046),(-.089,0,.027,.046,.064),
        (-.068,0,.006,[.059,.057,.063][ver],.083),(-.044,0,.003,.07,.089),(-.017,0,.002,.078,.091),
        (.001,0,.001,.079,.091),(.016,0,0,.077,.088),(.034,0,-.003,.079,.096),
        (.058,0,-.006,.08,.098),(.086,0,-.009,.074,.091),(.105,0,-.01,.055,.073),(.121,0,-.01,.021,.039)]
    e=[.99,.88,.78][ver]
    loft(fp,"skin",[32,26,18][ver],e,True)
    for s in (-1,1):
        orb(.077*s,-.004,-.009,.013,.018,.029,"skin")
        orb(.084*s,.004,-.011,.006,.012,.016,"ear")
        if earrings:
            orb(.083*s,.002,-.033,.006,.006,.006,"gold")
            hoop(.083*s,.002,-.05,.009,.016,.00215,"gold")
    # Tapered, planar nose and nostril planes.
    loft([(-.029,0,.098,.006,.004),(-.023,0,.101,.013,.011),(-.017,0,.101,.012,.016),
          (-.008,0,.096,.009,.016),(.013,0,.086,.008,.011),(.035,0,.086,.01,.006)],"skin",8,1,ver==0)
    for s in (-1,1):
        orb(.011*s,.097,-.022,.0075,.008,.005,"skin",9)
        tube([(.015*s,.101,-.024),(.012*s,.104,-.025),(.008*s,.104,-.026)],[.0003,.0014,.00045],"stroke")
    tube([(0,.099,.009),(-.002,.112,-.009),(-.002,.117,-.016)],[.0001,.00155,.0003],"nose")
    done()
    begin("02 • Expression and ink")
    for s in (-1,1):
        def rim(coords,c,d=.003):
            mark(fp,[(x*s,z) for x,z in coords],c,d,e)
        def draw(coords,c,r,d):
            line(fp,[(x*s,z) for x,z in coords],c,r,d,e)
        rim([(.012,.017),(.03,.027),(.049,.028),(.065,.018),(.046,.008),(.018,.008)],"ear",.00125)
        rim([(.012,.009),(.021,.014),(.033,.017),(.046,.015),(.054,.012),(.042,.005),(.028,.004),(.017,.006)],"eye",.0032)
        x=s*.032;z=.0105;y=surface_y(fp,x,z,e)
        orb(x,y+.004,z,.0076,.0039,.0075,"iris",12)
        orb(x-.001,y+.007,z,.0049,.0026,.0057,"outline",12)
        orb(x-.0028,y+.0095,z+.0028,.00155,.0009,.00155,"glint",8)
        draw([(.012,.008),(.022,.015),(.032,.0175),(.043,.0166),(.051,.014),(.06,.019)],"outline",
             [.0003,.00147,.00172,.0024,.00254,.00022],.0062)
        draw([(.053,.012),(.045,.0058),(.034,.0035),(.022,.0049)],"stroke",[.0017,.001,.00068,.0001],.0052)
        draw([(.014,.018),(.029,.024),(.047,.022)],"stroke",[.0001,.0009,.0001],.0025)
        draw([(.012,[.034,.029,.03][ver]),(.024,.034),(.043,[.037,.042,.04][ver]),(.052,.038),(.065,.029)],"hair",[.0013,.0041,.00445,.0035,.0003],.004)
        rim([(.063,-.008),(.038,-.017),(.033,-.023),(.049,-.016)],"cheek",.0013)
        draw([(.036,-.027),(.049,-.023),(.058,-.02)],"ear",[.0001,.0005,.0001],.0014)
        draw([(.063,-.067),(.047,-.087),(.024,-.104),(.009,-.108)],"stroke",[.00025,.001,.00145,.0002],.0011)
    mark(fp,[(-.029,-.046),(-.009,-.043),(-.002,-.046),(.006,-.043),(.027,-.04),(.014,-.049),(.005,-.053),(-.008,-.053)],"lips",.003,e)
    mark(fp,[(-.021,-.049),(.002,-.053),(.022,-.045),(.007,-.059),(-.009,-.059)],"liplight",.0026,e)
    line(fp,[(-.03,-.046),(-.015,-.048),(-.003,-.05),(.01,-.048),(.026,-.041)],"stroke",[.0002,.0011,.00145,.00115,.0004],.005,e)
    line(fp,[(-.012,-.063),(0,-.065),(.009,-.062)],"ear",[.0001,.0012,.0001],.002,e)
    done()
    begin("03 • Swept hair and low bun")
    # A sculpted cap curves from the temple down to the nape.
    n=[36,30,20][ver]
    rows=[]
    for i,(r,h) in enumerate([(1,-1), (1.04,-.36),(1.01,0),(.84,.60),(.54,.88),(.16,1.0)]):
        row=[]
        for j in range(n):
            t=j*2*pi/n
            low=-.082+.157*max(0,cos(t))**.65
            if cos(t)>.01:low+=.008*cos(t*5)
            z=low+(.087-low)*(h+1) if h<0 else .087+.052*h
            row.append((.087*r*sin(t),-.014+.118*r*cos(t),z))
        rows.append(row)
    shell(rows,"hair",polish)
    orb(.02,-.119,-.061,.074,.071,.064,"hair",18,polish)
    for i in range(6):
        a=i*pi/3
        path([(.017,-.163,-.074),(.02+.048*sin(a),-.177,-.062+.041*cos(a)),(.02+.063*sin(a),-.142,-.061+.058*cos(a)),(.01,-.082,-.04)],
             [.006,.021,.017,.006],"curl" if i%2 else "hair",8,polish)
    for s in [-1,1]:
        for i in range(4):
            sign=s*(.052+.012*i)
            path([(.032,.066,.121),(sign,.043,.13-.013*i),(.087*s,.006,.096-.017*i),
                  (s*.085,-.057,.062-.02*i),(.045*s,-.111,-.024)],
                 [.005,.016,.02,.019,.009],"curl" if i%2==1 else "hair",8,polish)
        path([(.025,.073,.108),(.075*s,.061,.092),(.091*s,-.01,.051),(.071*s,-.082,.006)],
             [.00025,.0025,.0016,.0001],"lock",5)
    for j in range(3):
        path([(.04,.046,.113),(.022,.079,.117-j*.011),(-.022,.089,.127-j*.016),
              (-.068,.083,.099-j*.017),(-.091,.045,.055-j*.013),(-.085,.02,-.013)],
             [.012,.021,.027,.023,.018,.003],"hair" if j!=1 else "curl",9,polish)
    path([(.041,.092,.089),(-.002,.116,.105),(-.052,.11,.091),(-.091,.061,.044)],
         [.0003,.0022,.0029,.0002],"lock",5)
    path([(-.064,.082,.073),(-.082,.075,.034),(-.093,.077,.002),(-.079,.08,-.032),(-.091,.076,-.064)],
         [.013,.008,.0065,.004,.00024],"hair",7,polish)
    path([(.047,.073,.09),(.071,.072,.062),(.078,.058,.015),(.074,.047,-.019)],
         [.014,.015,.006,.00025],"hair",8,polish)
    for i in range(3):
        path([(.039,.1,.107-i*.009),(.006,.118,.125-i*.012),(-.034,.117,.122-i*.013),(-.069,.105,.096-i*.01),(-.084,.075,.07-i*.009)],
             [.0002,.0012,.0019 if i==1 else .001,.001,.0001],"lock" if i!=1 else "shine",5)
    done()
    transform=identity

def torso():
    begin("04 • Shirt and collar")
    loft([(1.293,0,0,.076,.061),(1.405,0,.006,.062,.055),(1.472,0,.009,.051,.052),(1.572,0,0,.056,.054)],"skin",16,.96,True)
    fp=[(.83,0,0,.172,.105),(.98,.013,0,.149,.092),(1.092,.014,.01,.116,.084),
        (1.15,.014,.002,.14,.105),(1.26,.006,.013,.165,.132),(1.31,.004,.014,.174,.133),
        (1.394,0,.001,.187,.101),(1.426,0,-.005,.173,.081),(1.46,0,.002,.077,.064)]
    loft(fp,"linen",count,.77,polish,.018)
    loft([(1.336,0,.146,.004,.008),(1.391,0,.116,.032,.016),(1.43,0,.087,.045,.017),
          (1.456,0,.067,.051,.022),(1.483,0,.029,.046,.035),(1.51,0,.017,.046,.033)],"skin",20,.84,True)
    for s in [-1,1]:
        patch([(s*.048,.082,1.481),(s*.099,.078,1.437),(s*.12,.109,1.374),(s*.057,.132,1.398),(s*.002,.158,1.336)],"cuff",.006)
        tube([(s*.048,.083,1.482),(s*.099,.081,1.437),(s*.12,.112,1.374),(s*.057,.135,1.398),(s*.002,.162,1.336)],[.001,.002,.0017,.0018,.00042],"stroke")
        tube([(s*.048,.084,1.481),(s*.04,.12,1.421),(s*.002,.163,1.336)],[.0005,.002,.002],"stroke")
        for j in range(3):
            mark(fp,[(s*.164,1.356-j*.064),(s*.114,1.322-j*.059),(s*.163,1.34-j*.06)],"fold",.002,.77)
    done()
    begin("05 • Apron and waist ties")
    bib=[(1.067,.012,.084,.112,.039),(1.135,.013,.096,.127,.039),(1.239,.006,.119,.144,.041),
         (1.308,0,.124,.126,.035),(1.333,0,.114,.105,.021)]
    def fabric(x,z):return surface_y(fp,x,z,.77)+.013
    # The bib is a shaped sheet over the front of the shirt.
    def cloth(profile,col):
        seg=16 if ver<2 else 10
        rows=[]
        for z,x,y,w,d in profile:
            row=[]
            for j in range(seg+1):
                a=2*j/seg-1
                row.append((x+w*a,fabric(x+w*a,z),z))
            row+=[(X,Y-.008,Z) for X,Y,Z in row[::-1]]
            rows.append(row)
        shell(rows,col,polish)
    cloth(bib,"apron")
    for s in [-1,1]:
        path([(s*.085,.156,1.305),(s*.085,.137,1.359),(s*.091,.116,1.412),(s*.097,.061,1.451),
              (s*.101,-.015,1.452),(s*.093,-.108,1.403),(-s*.116,-.104,1.106)],
             [.014,.014,.014,.013,.014,.014,.012],"strap",8,True,.34)
        box(s*.085,.146,1.341,.035,.016,.022,"gold")
        box(s*.085,.155,1.341,.023,.012,.009,"strap")
        orb(s*.085,.16,1.315,.005,.004,.005,"gold")
        path([(s*.093,-.108,1.403),(s*.053,-.131,1.33),(s*.012,-.131,1.275),(-s*.057,-.121,1.191),(-s*.112,-.091,1.092)],.012,"strap",8,True,.32)
        line(fp,[(s*.104,1.332),(s*.125,1.308),(s*.142,1.239),(s*.123,1.14),(s*.107,1.09)],"deep",.0026,.016,.77)
    skirt=[(.648,.003,.009,.219,.16),(.683,.006,.013,.207,.15),(.858,.013,.004,.196,.134),
            (.949,.024,.004,.18,.124),(1.06,.014,.009,.129,.099),(1.103,.01,.006,.124,.096)]
    loft(skirt,"apron",count,.83,polish,.025)
    belt=[(1.05,.013,.018,.136,.114),(1.067,.012,.017,.132,.114),(1.095,.015,.016,.132,.118),(1.108,.014,.015,.127,.114)]
    loft(belt,"pocket",count,.85,polish,.018)
    line(skirt,[(-.183,.654),(-.121,.66),(0,.655),(.126,.657),(.18,.661)],"deep",.0028,.007,.83)
    for coords in [
        [(-.104,1.336),(-.058,1.256),(-.1,1.283)],
        [(.109,1.31),(.097,1.21),(.065,1.25)],
        [(-.103,1.205),(-.029,1.163),(.053,1.158),(-.059,1.182)],
        [(.109,1.239),(.06,1.143),(.02,1.122),(.067,1.187)]]:
        patch([(x,fabric(x,z)+.005,z) for x,z in coords],"pleat")
    for pts in [[(-.076,1.05),(-.125,.903),(-.069,.991)],[(.045,1.051),(-.027,.961),(-.054,.911),(.001,.951)],
        [(.123,1.041),(-.024,.893),(.02,.921)],[(.079,.843),(-.015,.687),(.054,.778)],
        [(-.181,.766),(-.155,.653),(-.19,.687)],[(.024,1.057),(-.067,.931),(-.033,1.013)]]:
        mark(skirt,pts,"pleat",.008,.83)
    pocket=[(-.165,.902),(-.045,.912),(-.05,.752),(-.174,.752)]
    mark(skirt,pocket,"pocket",.012,.83)
    line(skirt,pocket+pocket[:1],"deep",.0024,.016,.83)
    line(skirt,[(-.161,.884),(-.11,.892),(-.052,.897)],"stitch",.00125,.017,.83)
    for s in [-1,1]:
        patch([(s*.022,-.107,1.077),(s*.126,-.146,1.119),(s*.151,-.135,1.042),(s*.022,-.113,1.044)],"apron")
        tube([(0,-.088,1.063),(s*.044,-.139,1.034),(s*.078,-.145,.892)],[.021,.018,.014],"pocket",6,False,.23)
    # Side towel with two woven stripes. Give every rib its own fold.
    for j in range(6):
        def towel(u,v):
            return (.113+.085*u-.03*v+.05*v*u,.111+.046*v-.036*u+.009*cos(u*pi*6),1.079-.268*v+.035*(1-u)*v)
        a=j/6;b=(j+1)/6
        for lo,hi,c in [(0,.74,"towel"),(.74,.781,"stripe"),(.781,.835,"towel"),(.835,.869,"stripe"),(.869,1,"towel")]:
            patch([towel(a,lo),towel(a,hi),towel(b,hi),towel(b,lo)],"fold" if j==2 and c=="towel" else c,.005)
        if j in (1,4):
            tube([towel(a,0),towel(a,.21),towel(a,.59)], [.0001,.0016,.0002],"crease")
    if ver==1:
        for e in [-1,1]:
            line(skirt,[(e*.1,1.05),(e*.074,1.016),(e*.004,.944)],"deep",[.0007,.007,.0001],.009,.83)
            tube([(e*.092,.137,1.3),(e*.082,.157,1.25),(e*.044,.167,1.223)],[.0005,.005,.0001],"deep")
    orb(.129,.116,1.071,.021,.017,.021,"towel")
    done()

def arms(folds=True):
    for s in [-1,1]:
        begin("06 • Rolled sleeve "+str(s))
        raised=s<0
        elbow=V((s*.267,.047 if raised else -.018,1.089))
        top=V((s*.168,.002,1.395))
        arm=elbow-top
        fullness=[.93,1,1.1][ver]
        tube([top+arm*t for t in [-.081,-.025,.12,.31,.51,.61,.684,.724,.79,.83,.9]],
             [r*fullness for r in [.039,.065,.079,.078,.067,.076,.068,.08,.058,.068,.054]],"linen",
             [14,11,8][ver],polish)
        tube([top+arm*t for t in [.814,.843,.957,.978]],[.061,.078,.071,.06],"cuff",12,polish)
        for a in [.59,.72,.83,.95] if folds else []:
            p=top+arm*a
            patch([p+V((s*.047,.056,.018)),p+V((-s*.031,.078,-.013)),p+V((s*.015,.079,.011))],"fold")
            if ver==1:
                tube([p+V((s*.048,.058,.018)),p+V((s*.023,.079,.006)),p+V((-s*.037,.08,-.015))],[.0001,.004,.0002],"stroke",5)
        done()
        begin("07 • Hand "+str(s))
        if raised:
            wrist=V((-.424,.222,1.293))
        else:
            wrist=V((.313,.036,.81))
        fore=wrist-elbow
        tube([elbow+fore*t for t in [-.055,.01,.14,.35,.64,.93,1.045]],[.034,.048,.051,.045,.032,.026,.024],"skin",12,polish,.91)
        if raised:
            tube([wrist,(-.452,.245,1.308),(-.495,.261,1.319),(-.523,.269,1.321)],[.024,.034,.038,.031],"skin",12,True,.52,(0,1,0))
            for j in range(4):
                y=.239+j*.018
                tube([(-.505,y,1.32),(-.54,y+.009,1.323),(-.571+abs(j-2)*.01,y+.011,1.327)],[.011,.009,.006],"skin")
            tube([(-.449,.261,1.305),(-.459,.291,1.317),(-.491,.309,1.332)],[.016,.014,.008],"skin")
        else:
            tube([wrist,(.315,.047,.783),(.317,.052,.744),(.311,.055,.732)],[.025,.035,.038,.03],"skin",10,polish,.57,(0,1,0))
            for j in range(4):
                y=.024+j*.017
                h=.654+abs(j-2)*.011
                tube([(.314,y,.749),(.307,y+.004,.709),(.297,y+.005,h+.014),(.29,y+.004,h)],[.0105,.009,.0075,.004],"skin",8,True)
            tube([(.307,.071,.788),(.298,.09,.761),(.29,.097,.733),(.289,.095,.719)],[.015,.013,.01,.006],"skin")
        done()
    begin("08 • Coffee service")
    disk(-.515,.256,1.345,.196,.017,"tray",1.045)
    disk(-.515,.256,1.356,.207,.01,"gold")
    disk(-.515,.256,1.362,.194,.004,"rim")
    for s in [-1,1]:
        x=-.515+s*.083;y=.257+s*.023
        disk(x,y,1.367,.063,.01,"glaze",1.16)
        disk(x,y,1.376,.027,.015,"glaze")
        loft([(1.376,x,y,.025,.025),(1.387,x,y,.038,.038),(1.42,x,y,.046,.046),
              (1.447,x,y,.048,.048),(1.447,x,y,.044,.044),(1.437,x,y,.041,.041)],"glaze",20,1,True)
        disk(x,y,1.441,.042,.002,"coffee")
        hoop(x,y,1.444,.047,.047,.00165,"cupband","xy")
        hoop(x+.048*s,y,1.417,.018,.017,.0052,"glaze")
    done()

def legs():
    for s in [-1,1]:
        begin("09 • Tailored trouser "+str(s))
        x=s*(.083 if s<0 else .107)
        y=.206 if s<0 else -.136
        hem=[.068,.078,.091][ver]
        pants=[(.102,x,y,hem,.088),(.127,x,y,hem*.98,.09),(.206,x*.97,y*.98,hem*.81,.074),
            (.355,x*.95,y*.73,.067,.078),(.448,x*.92,y*.55+.031,.06,.077),
            (.472,x*.94,y*.56+.035,.063,.08),(.505,x*.95,y*.55+.04,.067,.081),
            (.653,.087*s,y*.23,.069,.078),(.816,.079*s,.001,.074,.087),(.934,.078*s,.002,.068,.081)]
        loft(pants,"pants",count,.8,polish,.025)
        for j in [0,.063]:
            mark(pants,[(x-.051,.505+j),(x+.042,.429+j),(x-.022,.466+j)],"press",.004,.8)
        mark(pants,[(x+.034,.359),(x+.028,.112),(x+.014,.134)],"press",.006,.8)
        line(pants,[(x-.015,.157),(x-.012,.264),(x-.018,.409)],"edge",[.0022,.0015,.0002],.005,.8)
        loft([(.05,x,y,.046,.044),(.165,x,y,.046,.044)],"press")
        done()
        begin("10 • Laced derby "+str(s))
        loft([(.006,x,y+.041,.066,.14),(.023,x,y+.04,.067,.143),(.032,x,y+.04,.064,.138)],"sole",16,.64,True)
        loft([(.031,x,y+.04,.063,.137),(.048,x,y+.04,.062,.133),(.065,x,y+.034,.059,.124),
              (.076,x,y+.017,.056,.109),(.097,x,y+.002,.054,.078),(.119,x,y,.052,.062)],"shoe",16,.79,polish)
        for i in range(4):
            Y=y+.062+i*.014;Z=.112-i*.009
            tube([(x-.027,Y-.009,Z),(x+.025,Y+.006,Z-.008)],.003,"lace",6)
            tube([(x+.027,Y-.009,Z),(x-.025,Y+.006,Z-.008)],.003,"lace",6)
        done()

def new_model(name):
    global coll,root
    coll=bpy.data.collections.new(name)
    scene.collection.children.link(coll)
    root=bpy.data.objects.new(name,None)
    coll.objects.link(root)
    root.empty_display_size=.03
    coll.asset_mark()
def export(key):
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='DESELECT')
    for o in coll.objects:o.select_set(True)
    bpy.context.view_layer.objects.active=root
    status=bpy.ops.export_scene.gltf(filepath=str(dst/(key+".glb")),export_format="GLB",use_selection=True,export_animations=False)
    assert "FINISHED" in status
    coll.instance_offset=root.location

if __name__ == '__main__':
    for ver in range(3):
        count=[24,16,10][ver]
        polish=ver!=2
        head_scale=[.925,1.0,1.085][ver]
        new_model(["01 • Fine contour","02 • Brush ink","03 • Cut planes"][ver])
        head()
        torso()
        arms()
        legs()
        # The three poses keep identical world height, handoff and floor points.
        for ob in list(coll.objects):
            if ob.type!="MESH":continue
            for v in ob.data.vertices:
                x,y,z=v.co
                section=ob.name[:2]
                if section in ["04","05","06","07","09","10"]:
                    spread=[.91,1,1.13][ver]
                    f=max(0,min(1,(.365-abs(x))/.135))
                    if section in ["04","05"] and ver==1:
                        spread*=1-.105*max(0,1-abs(z-1.08)*3.6)
                    v.co.x*=1+(spread-1)*f
                    v.co.y*=1+(spread-1)*.77*f
                    if section=="09" and z<.58:
                        v.co.x+=(-1 if x<0 else 1)*[.021,0,.037][ver]*((.58-z)/.58)
                    if section=="10":v.co.x+=(-1 if x<0 else 1)*[.021,0,.037][ver]
                if section in ["01","02","03"] and ver==2:v.co.x*=1.03
                if section in ["09","10"] and ver==1:
                    v.co.x+=.038*min(1,max(0,(.65-z)/.54))
                if section=="09" and z<.55:
                    v.co.z+=.014*x
        export("server"+str(ver+1))
        root.location.x=1.35*(ver-1)
        coll.instance_offset=root.location
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                view=area.spaces.active
                view.region_3d.view_rotation=(V((0,0,.92))-V((.4,-8,1.76))).to_track_quat("-Z","Y")
                view.region_3d.view_distance=3.48
                view.region_3d.view_location=(0,0,.92)
                view.region_3d.view_perspective="ORTHO"
                view.overlay.show_overlays=False
                view.shading.type="SOLID"
                view.shading.color_type="MATERIAL"
                view.shading.show_object_outline=True
                view.shading.show_cavity=True
    bpy.ops.object.select_all(action="DESELECT")
    scene.frame_set(1)
    Path("release").mkdir(exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(Path("release/RRO-Style-Studies.blend").resolve()),compress=True)

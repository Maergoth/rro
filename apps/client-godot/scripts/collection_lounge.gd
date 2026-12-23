extends RefCounted
## Pieces use the same vertex-colour surface as the rest of the home. Bake
## once per design, including all fabric, joinery and hardware.
const OAK:="d8a36b"
const NAVY:="214b66"
const IVORY:="fff0d4"
const HONEY:="ba7339"
const SAGE:="719973"
const WALNUT:="764534"
const TEAL:="196969"
const OCHRE:="e4a23d"
const IRON:="26343d"
const SADDLE:="ac5839"
const INK:="383142"
const PINK:="e9a8ac"
const ASH:="e9c492"
const PLUM:="552b58"
const GOLD:="e5b456"
const STEEL:="c0deea"
const INDIGO:="354a84"
const ICE:="83dce8"
const CLAY:="b6503e"
const AQUA:="128683"
const BRASS:="cf8c40"
const CHERRY:="843735"
const CHROME:="9dbcc6"
const X_AXIS:=Vector3(0,0,PI*.5)
const Z_AXIS:=Vector3(PI*.5,0,0)
const SIDES:=[-1.,1.]

# Beds use a reclining viewpoint above the pillow. For seats use the
# upholstered surface and fore/aft offset, independent of the backrest.
const PILLOWS:={
	"harbor-cot":Vector2(.77,-.54), "orchard-bed":Vector2(.95,-.6),
	"metro-bed":Vector2(.88,-.48), "foundry-bed":Vector2(.91,-.5),
	"sakura-bed":Vector2(.62,-.52), "royale-bed":Vector2(.94,-.46),
	"glacier-bed":Vector2(.97,-.69), "solstice-bed":Vector2(.9,-.53),
	"cherry-sleigh-bed":Vector2(.96,-.59)
}
const SEATS:={
	"harbor-daybed":Vector2(.438,0), "metro-settee":Vector2(.48,.08),
	"sakura-sofa":Vector2(.289,.04), "royale-chaise":Vector2(.483,.08),
	"glacier-sofa":Vector2(.453,.08), "solstice-sofa":Vector2(.434,-.18),
	"tufted-sofa":Vector2(.472,.08), "corner-sectional":Vector2(.479,-.17),
	"harbor-sling":Vector2(.33,.02), "orchard-rocker":Vector2(.482,.05),
	"foundry-club":Vector2(.474,.08), "royale-wingback":Vector2(.477,.08),
	"glacier-orbit":Vector2(.484,.06), "solstice-nest":Vector2(.513,.04),
	"corded-pouf":Vector2(.32,0), "orchard-bench":Vector2(.47,0),
	"metro-wishbone":Vector2(.48,.02), "foundry-stool":Vector2(.68,0),
	"sakura-chair":Vector2(.48,.02), "bentwood-chair":Vector2(.477,0),
	"cantilever-chair":Vector2(.483,.03), "saddle-stool":Vector2(.45,0),
	"soda-stool":Vector2(.70,0), "ladderback-chair":Vector2(.454,.02),
	"tulip-chair":Vector2(.498,.02), "channel-bench":Vector2(.479,.05)
}

static func mount(_art,model:MeshInstance3D,id:String,_w:float,_d:float) -> void:
	if PILLOWS.has(id):
		model.set_meta("eye_height",PILLOWS[id].x)
		model.set_meta("eye_z",PILLOWS[id].y)
	elif SEATS.has(id):
		model.set_meta("seat_height",SEATS[id].x)
		model.set_meta("eye_z",SEATS[id].y)

static func build(art,id:String,w:float,d:float,_reverse:bool) -> void:
	match id:
		"harbor-cot":_cot(art,w,d)
		"orchard-bed":_shelf_bed(art,w,d)
		"metro-bed":_platform(art,w,d)
		"foundry-bed":_iron_bed(art,w,d)
		"sakura-bed":_tatami(art,w,d)
		"royale-bed":_fan_bed(art,w,d)
		"glacier-bed":_canopy(art,w,d)
		"solstice-bed":_round_bed(art,w)
		"cherry-sleigh-bed":_sleigh(art,w,d)
		"harbor-daybed":_daybed(art,w,d)
		"metro-settee":_settee(art,w,d)
		"sakura-sofa":_low_sofa(art,w,d)
		"royale-chaise":_chaise(art,w,d)
		"glacier-sofa":_glacier(art,w,d)
		"solstice-sofa":_arc_sofa(art,w)
		"tufted-sofa":_leather(art,w,d)
		"corner-sectional":_sectional(art,w,d)
		"harbor-sling":_sling(art)
		"orchard-rocker":_rocker(art)
		"foundry-club":_club(art)
		"royale-wingback":_wingback(art)
		"glacier-orbit":_orbit(art)
		"solstice-nest":_nest(art)
		"corded-pouf":_pouf(art)
		"orchard-bench":_bench(art,w)
		"metro-wishbone":_wishbone(art)
		"foundry-stool":_foundry_stool(art)
		"sakura-chair":_lattice_chair(art)
		"bentwood-chair":_bentwood(art)
		"cantilever-chair":_cantilever(art)
		"saddle-stool":_saddle(art)
		"soda-stool":_soda(art)
		"ladderback-chair":_ladderback(art)
		"tulip-chair":_tulip(art)
		"channel-bench":_banquette(art,w)

# Cushions have flat centres for seams, throws and appliqué. The smaller
# rounded details share this topology with a single vertex at each pole.
static func _round(a,shape:String,p:Vector3,radii:Vector3,tint:String,tilt:=Vector3.ZERO) -> void:
	if not a.parts.has(shape):
		var pad:=shape=="upholstery"
		var rows:=3 if shape=="bead" else 5
		var n:=8 if shape=="bead" else 12
		var points:=PackedVector3Array([Vector3.DOWN,Vector3.UP])
		var normals:=PackedVector3Array([Vector3.DOWN,Vector3.UP])
		var indices:=PackedInt32Array()
		for row in rows:
			var theta:=(row-2)*PI*.25 if pad else (row+1)*PI/(rows+1)-PI*.5
			for i in n:
				var angle:=(floori(i/3.)+(i%3)*.5)*PI*.5 if pad else TAU*i/n
				var side:=Vector3(cos(angle),0,sin(angle))
				var corner:=Vector3(1 if i<3 or i>=9 else -1,0,1 if i<6 else -1)
				var normal:=side*cos(theta)+Vector3.UP*sin(theta)
				normals.append(normal)
				points.append(corner*.61+side*.2+normal*Vector3(.19,1,.19) if pad else normal)
				var j:=2+row*n+i
				var k:=2+row*n+(i+1)%n
				if row==0:indices.append_array([0,k,j])
				if row==rows-1:indices.append_array([1,j,k])
				else:indices.append_array([j,k,j+n,k,k+n,j+n])
		var arrays:=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=points
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_INDEX]=indices
		a.parts[shape]=arrays
	a._part(shape,p,radii,tint,tilt)

static func _pad(a,p:Vector3,size:Vector3,tint:String,tilt:=Vector3.ZERO) -> void:
	_round(a,"upholstery",p,size*.5,tint,tilt)

static func _rod(a,p:Vector3,q:Vector3,r:float,tint:String) -> void:
	var delta:=q-p
	a._part("button",(p+q)*.5,Vector3(r,delta.length()*.5,r),tint,Basis(Quaternion(Vector3.UP,delta.normalized())).get_euler())

static func _rail(a,p:Vector3,q:Vector3,width:float,thick:float,tint:String) -> void:
	var delta:=q-p
	a._box((p+q)*.5,Vector3(width,delta.length(),thick),tint,Basis(Quaternion(Vector3.UP,delta.normalized())).get_euler())

static func _quad(s:SurfaceTool,p:Vector3,q:Vector3,r:Vector3,t:Vector3) -> void:
	s.set_normal((r-p).cross(q-p).normalized())
	for v in [p,q,r,p,r,t]:s.add_vertex(v)

# Sweep a solid board, fabric sling or bent metal strap along its centre
# line. Adjacent sections meet at one joint, even around a tight roll.
static func _band(a,path:PackedVector3Array,span:Vector3,thick:float,tint:String,trim:String) -> void:
	var s:SurfaceTool=a.surface
	var prev:=PackedVector3Array()
	var half:=span*.5
	for i in path.size():
		var p:=path[i]
		var dir:=path[mini(i+1,path.size()-1)]-path[maxi(0,i-1)]
		var n:=span.cross(dir).normalized()*(thick*.5)
		var row:=PackedVector3Array([p-half-n,p+half-n,p+half+n,p-half+n])
		s.set_color(Color(trim))
		if i==0:_quad(s,row[0],row[3],row[2],row[1])
		else:
			if i==path.size()-1:_quad(s,row[0],row[1],row[2],row[3])
			for j in 4:
				var k:=(j+1)%4
				s.set_color(Color(trim if j%2 else tint))
				_quad(s,prev[j],prev[k],row[k],row[j])
		prev=row

static func _legs(a,x:float,z:float,h:float,spread:float,tint:String,cap:String,cz:=0.) -> void:
	for sx:float in SIDES:
		for sz:float in SIDES:
			var base:=Vector3(sx*x,.018,cz+sz*z)
			var top:=Vector3(sx*(x-spread),h,cz+sz*(z-spread))
			var r:=.022 if x<.22 else .037
			a._part("bowl",(base+top)*.5,Vector3(r,base.distance_to(top)*.5,r),tint,Basis(Quaternion(Vector3.UP,base.direction_to(top))).get_euler())
			a._part("button",Vector3(base.x,.014,base.z),Vector3(r*.75,.014,r*.75),cap)

static func _stud(a,p:Vector3,r:float,tint:String) -> void:
	a._part("button",p,Vector3(r,.007,r),tint,Z_AXIS)

static func _bolster(a,p:Vector3,r:float,length:float,cloth:String,trim:String) -> void:
	a._part("disk",p,Vector3(r,length*.5,r),cloth,Z_AXIS)
	for side:float in SIDES:
		var tip:=p+Vector3.BACK*side*length*.5
		_stud(a,tip,r*.73,trim)
		_stud(a,tip+Vector3.BACK*side*.008,r*.24,cloth)
		a._part("disk",tip-Vector3.BACK*side*.052,Vector3(r+.003,.015,r+.003),trim,Z_AXIS)

static func _pillow(a,p:Vector3,side:float,cloth:String,trim:String) -> void:
	var tilt:=Vector3(-.32,-side*.39,-side*.27)
	var frame:=Basis.from_euler(tilt)
	_pad(a,p,Vector3(.34,.157,.348),cloth,(frame*Basis(Vector3.RIGHT,PI*.5)).get_euler())
	a._box(p+frame.z*.079,Vector3(.105,.105,.005),trim,(frame*Basis(Vector3.BACK,PI*.25)).get_euler())
	_round(a,"bead",p+frame.z*.089,Vector3(.031,.031,.015),cloth,tilt)


# Linens are fitted to the free space between the end rails. Return the flat
# area near the foot so embroidery always follows the top of the duvet.
static func _linens(a,w:float,head:float,foot:float,y:float,cloth:String,cuff:String,pillow:String,thick:=.21) -> Vector3:
	var depth:=foot-head
	var quilt:=depth-.436
	_pad(a,Vector3(0,y-thick*.5,(head+foot)*.5),Vector3(w-.024,thick,depth),IVORY)
	_pad(a,Vector3(0,y+.018,foot-quilt*.5),Vector3(w,.118,quilt),cloth)
	_pad(a,Vector3(0,y+.057,head+.525),Vector3(w-.012,.112,.197),cuff)
	var count:=2 if w>1.1 else 1
	for i in count:
		var x:=(i-(count-1)*.5)*w/count
		_pad(a,Vector3(x,y+.07,head+.225),Vector3(w/count-.079,.179,.394),pillow,Vector3(.19,0,0))
	return Vector3(0,y+.077,foot-.44)

static func _stripes(a,p:Vector3,w:float,tint:String) -> void:
	for side:float in SIDES:
		a._box(p+Vector3(0,.002,side*.127),Vector3(w,.005,.03),tint)
		a._box(p+Vector3(0,.002,side*.165),Vector3(w,.005,.012),tint)

static func _blossom(a,p:Vector3,r:float) -> void:
	for i in 5:
		var angle:=TAU*i/5.
		_round(a,"bead",p+Vector3(sin(angle),0,cos(angle))*r*.54,Vector3(.29*r,.006,.48*r),"fff8ec",Vector3(0,angle,0))
	a._part("button",p+Vector3.UP*.004,Vector3(.2*r,.006,.2*r),"c15a62")

static func _lattice(a,p:Vector3,w:float,h:float,bays:int) -> void:
	for i in bays+1:
		a._box(p+Vector3(w*(float(i)/bays-.5),0,0),Vector3(.022,h,.028),ASH)
	for dy in [-.5,-.17,.17,.5]:
		a._box(p+Vector3(0,h*dy,.011),Vector3(w+.024,.02,.024),INK)

static func _cot(a,w:float,d:float) -> void:
	for side:float in SIDES:
		var z:=(d*.5-.129)*side
		for sx:float in SIDES:
			_rail(a,Vector3(sx*.355,.0215,z+.024*sx),Vector3(-sx*.406,.32,z+.024*sx),.046,.046,OAK)
		_stud(a,Vector3(0,.16,z+side*.048),.034,NAVY)
		a._part("disk",Vector3(side*(w*.5-.031),.322,0),Vector3(.031,d*.5,.031),OAK,Z_AXIS)
		_stud(a,Vector3(side*(w*.5-.031),.322,d*.5-.007),.026,NAVY)
	a._box(Vector3(0,.306,0),Vector3(w-.088,.039,d-.034),NAVY)
	var seam:=_linens(a,w-.11,-d*.5+.042,d*.5-.042,.437,NAVY,IVORY,"96c4c9",.13)
	_stripes(a,seam,w-.205,IVORY)
	a._part("rim",seam,Vector3(.094,.124,.094),IVORY)
	for i in 4:
		var angle:=i*PI*.5
		a._box(seam+Vector3(sin(angle)*.087,.005,cos(angle)*.087),Vector3(.06,.012,.019),"de684b",Vector3(0,angle,0))

static func _shelf_bed(a,w:float,d:float) -> void:
	var rear:=-d*.5
	a._box(Vector3(0,.159,0),Vector3(w-.15,.318,d-.142),"854c30")
	a._box(Vector3(0,.301,0),Vector3(w,.112,d),HONEY)
	a._box(Vector3(0,.699,rear+.022),Vector3(w,1.012,.044),"825237")
	for i in 13:
		a._box(Vector3((i-6)*w/13.,.732,rear+.051),Vector3(w/13.-.008,.894,.03),SAGE)
	for side:float in SIDES:
		a._box(Vector3(side*(w*.5-.03),.58,rear+.17),Vector3(.06,1.16,.34),HONEY)
	for y in [.857,1.197]:
		a._box(Vector3(0,y,rear+.166),Vector3(w,.052,.332),OAK)
	a._box(Vector3(-.104,1.022,rear+.166),Vector3(.033,.29,.29),HONEY)
	for i in 7:
		var h:=.183+.068*absf(cos(i*2.2))
		var x:=-.619+i*.072
		a._box(Vector3(x,.883+h*.5,rear+.176),Vector3(.065,h,.198),[IVORY,CHERRY,NAVY,HONEY][i%4])
		a._box(Vector3(x,.932,rear+.276),Vector3(.054,.013,.005),GOLD)
	for i in 3:a._volume(Vector3(.318,.884+i*.04,rear+.174),.124*(i-1),i)
	var seam:=_linens(a,w-.082,rear+.35,d*.5-.038,.551,SAGE,"bad09d",IVORY)
	_stripes(a,seam,w-.234,IVORY)
	for i in 7:
		a._box(seam+Vector3((i-3)*.169,.003,0),Vector3(.096,.006,.096),IVORY,Vector3(0,.785,0))

static func _platform(a,w:float,d:float) -> void:
	_legs(a,w*.5-.061,d*.5-.055,.253,.11,WALNUT,OCHRE)
	a._box(Vector3(0,.242,0),Vector3(w,.108,d),WALNUT)
	a._box(Vector3(0,.304,0),Vector3(w-.039,.016,d-.039),OCHRE)
	for side:float in SIDES:
		_rail(a,Vector3(.47*side,.259,-d*.5+.189),Vector3(.47*side,1.032,-d*.5+.052),.089,.053,WALNUT)
		_pad(a,Vector3((w*.25-.014)*side,.837,-d*.5+.132),Vector3(w*.5-.033,.093,.513),TEAL,Vector3(1.397,0,0))
		for j in 3:_stud(a,Vector3((w*.25+(j-1)*.142)*side,.874,-d*.5+.172),.017,OCHRE)
	var seam:=_linens(a,w-.125,-d*.5+.232,d*.5-.063,.503,OCHRE,IVORY,"ffe8ad")
	for i in 5:
		for side:float in SIDES:
			a._box(seam+Vector3((i-2)*.209+side*.052,.003,0),Vector3(.146,.006,.072),TEAL,Vector3(0,side*.785,0))

static func _iron_bed(a,w:float,d:float) -> void:
	a._box(Vector3(0,.332,0),Vector3(w-.042,.089,d-.08),IRON)
	for end:float in SIDES:
		var z:=(d*.5-.043)*end
		var h:=.813 if end<0 else .526
		for side:float in SIDES:
			var x:=(w*.5-.047)*side
			_rod(a,Vector3(x,0,z),Vector3(x,h+.1,z),.028,IRON)
			_round(a,"orb",Vector3(x,h+.124,z),Vector3.ONE*.041,BRASS)
			for y in [.089,.34,h+.057]:
				a._part("button",Vector3(x,y,z),Vector3(.037,.024,.037),BRASS)
		var path:=PackedVector3Array()
		for i in 9:
			var x:=(i-4)*(w-.094)/8.
			var top:=h+.183*sin(PI*i/8.)
			path.append(Vector3(x,top,z))
			if i>0 and i<8:
				_rod(a,Vector3(x,.353,z),Vector3(x,top,z),.011,IRON)
				_round(a,"bead",Vector3(x,top-.062,z),Vector3(.022,.032,.022),BRASS)
		_band(a,path,Vector3.BACK*.044,.032,IRON,BRASS)
	var seam:=_linens(a,w-.101,-d*.5+.082,d*.5-.082,.562,SADDLE,"783a2c",IVORY)
	_stripes(a,seam,w-.221,IRON)
	for i in 13:
		a._box(seam+Vector3((i-6)*.054,.002,0),Vector3(.035,.005,.012),IVORY)

static func _tatami(a,w:float,d:float) -> void:
	a._box(Vector3(0,.047,0),Vector3(w-.114,.094,d-.145),INK)
	a._box(Vector3(0,.102,0),Vector3(w,.054,d),ASH)
	for side:float in SIDES:
		a._box(Vector3(side*(w*.5-.036),.131,0),Vector3(.072,.028,d),INK)
		for i in 3:
			a._box(Vector3(side*(w*.5-.066),.153,d*.32+.031*i),Vector3(.128,.017,.013),ASH)
	_lattice(a,Vector3(0,.443,-d*.5+.031),w-.09,.657,8)
	var seam:=_linens(a,w-.219,-d*.5+.086,d*.5-.037,.257,PINK,INK,IVORY,.147)
	_rail(a,seam+Vector3(-.464,.004,.113),seam+Vector3(.394,.004,-.2),.022,.022,INK)
	for i in 4:
		_blossom(a,seam+Vector3(-.307+i*.181,.01,.055-i*.066),.074 if i%2 else .058)

# Fluted upholstery fans out above a gold medallion. The seam of each
# successive panel lies slightly behind the one closer to the centre.
static func _fan(a,p:Vector3,w:float,h:float) -> void:
	for i:int in range(-3,4):
		var angle:=-float(i)*minf(.172,.122*w/h)
		var offset:=Vector3(i*w*.11,h*(.49-.015*i*i),-.012*absf(i))
		var length:=h*(1.-.009*i*i)
		var tilt:=Basis(Vector3.BACK,angle)*Basis(Vector3.RIGHT,PI*.5)
		_pad(a,p+offset,Vector3(w*.191,.122,length),"77406f" if i%2 else PLUM,tilt.get_euler())
		var axis:=Vector3(-sin(angle),cos(angle),0)
		var skew:=Vector3(-cos(angle),-sin(angle),0)*signf(i)*w*.061
		if i:
			var middle:=p+offset+skew+Vector3.BACK*.063
			_rod(a,middle-axis*length*.33,middle+axis*length*.36,.007,GOLD)
	_stud(a,p+Vector3(0,h*.348,.066),w*.084,GOLD)
	_stud(a,p+Vector3(0,h*.348,.079),w*.059,PLUM)

static func _fan_bed(a,w:float,d:float) -> void:
	_legs(a,w*.5-.118,d*.5-.107,.254,.028,WALNUT,GOLD)
	_pad(a,Vector3(0,.284,0),Vector3(w,.199,d),PLUM)
	_pad(a,Vector3(0,.236,0),Vector3(w,.016,d),GOLD)
	_fan(a,Vector3(0,.28,-d*.5+.114),w*.823,1.158)
	var seam:=_linens(a,w-.12,-d*.5+.193,d*.5-.053,.58,"7f426e",GOLD,"f4dacd")
	_stripes(a,seam,w-.34,GOLD)
	for i in 9:
		var p:=seam+Vector3((i-4)*.16,.003,0)
		a._box(p,Vector3(.11,.006,.11),GOLD,Vector3(0,.785,0))
		a._box(p+Vector3.UP*.004,Vector3(.076,.005,.076),PLUM,Vector3(0,.785,0))


static func _crystal(a,p:Vector3,r:float) -> void:
	var s:SurfaceTool=a.surface
	var girdle:=[Vector3.RIGHT,Vector3.BACK,Vector3.LEFT,Vector3.FORWARD]
	for i in 4:
		var b:Vector3=girdle[i]
		var c:Vector3=girdle[(i+1)%4]
		for tip in [Vector3.UP,Vector3.DOWN]:
			s.set_color(Color(STEEL if tip==Vector3.UP else ICE))
			s.set_normal((b+c+tip).normalized())
			s.add_vertex(p+tip*r)
			s.add_vertex(p+(b if tip==Vector3.UP else c)*r)
			s.add_vertex(p+(c if tip==Vector3.UP else b)*r)

static func _canopy(a,w:float,d:float) -> void:
	_pad(a,Vector3(0,.291,0),Vector3(w-.055,.212,d-.056),INDIGO)
	_pad(a,Vector3(0,.339,0),Vector3(w-.051,.029,d-.052),STEEL)
	for side:float in SIDES:
		var x:=side*(w*.5-.069)
		var z:=side*(d*.5-.073)
		a._box(Vector3(x,2.17,0),Vector3(.052,.066,d-.104),STEEL)
		a._box(Vector3(0,2.17,z),Vector3(w-.11,.064,.053),STEEL)
		for end:float in SIDES:
			var post:=Vector3(x,0,z*end)
			a._box(post+Vector3.UP*1.099,Vector3(.071,2.198,.071),STEEL,Vector3(0,.785,0))
			_crystal(a,post+Vector3.UP*2.25,.061)
			for y in [.14,1.107,2.13]:
				a._box(post+Vector3.UP*y,Vector3(.106,.064,.106),INDIGO)
		# Draw each pleat into a common tie, then let it fan out at the
		# hem. Keep clear of the pillow and the walkable sides of the bed.
		for i in 6:
			var p:=Vector3(x-side*(.018+.038*(i%2)),0,-d*.5+.122)
			var draw:=Vector3.BACK*i*.064
			var drape:=PackedVector3Array()
			for j in 11:
				var t:=j*.1
				var fall:=absf(t-.45)/(.55 if t>.45 else .45)
				var hem:=.26+.013*cos(i*PI*.66)
				var sweep:=side*.015*sin(PI*t*2.+i*.41)
				drape.append(p+draw*(.36+.64*pow(fall,.65))+Vector3(sweep,lerpf(hem,2.174,t),.012*sin(TAU*t)))
			_band(a,drape,Vector3.BACK*.082,.021,ICE if i%2 else "def3f2",STEEL)
			a._part("rim",p+draw+Vector3.UP*2.154,Vector3(.043,.074,.043),CHROME,Z_AXIS)
		a._joint(Vector3(x-side*.036,1.104,-d*.5+.175),Vector3(.118,.068,.255),INDIGO,.016)
		for y in [1.079,1.129]:
			a._joint(Vector3(x-side*.036,y,-d*.5+.175),Vector3(.121,.008,.26),STEEL,.003)
		var clasp:=Vector3(x-side*.036,1.104,-d*.5+.311)
		_crystal(a,clasp,.034)
		_rod(a,clasp,clasp-Vector3.UP*.12,.004,CHROME)
		_crystal(a,clasp-Vector3.UP*.149,.026)
	for y in [.692,.918]:
		a._box(Vector3(0,y,-d*.5+.063),Vector3(w-.126,.047,.059),STEEL)
	for i in 7:
		var h:=.559-.053*absf(i-3)
		var p:=Vector3((i-3)*.226,.626+h*.5,-d*.5+.102)
		_pad(a,p,Vector3(.232,.104,h),INDIGO,Z_AXIS)
		_crystal(a,p+Vector3(0,h*.25,.054),.052)
	var seam:=_linens(a,w-.246,-d*.5+.18,d*.5-.115,.594,INDIGO,STEEL,ICE)
	for i in 7:
		var x:=(i-3)*.186
		a._box(seam+Vector3(x,.003,0),Vector3(.139,.006,.139),ICE if i%2 else STEEL,Vector3(0,.785,0))

static func _sun(a,p:Vector3,r:float) -> void:
	a._part("disk",p,Vector3(r*.53,.005,r*.53),BRASS)
	a._part("rim",p,Vector3(r*.98,.09,r*.98),BRASS)
	for i in 16:
		var angle:=i*PI*.125
		var radial:=Vector3(sin(angle),0,cos(angle))
		a._box(p+radial*r*.715,Vector3(.099*r,.009,.422*r),IVORY if i%2 else BRASS,Vector3(0,angle,0))

static func _round_bed(a,w:float) -> void:
	var r:=w*.5
	a._part("tumbler",Vector3(0,.136,0),Vector3(r-.107,.136,r-.107),CLAY)
	a._part("disk",Vector3(0,.263,0),Vector3(r-.064,.019,r-.064),BRASS)
	a._part("disk",Vector3(0,.378,0),Vector3(r-.122,.108,r-.122),IVORY)
	a._part("disk",Vector3(0,.504,0),Vector3(r-.106,.069,r-.106),AQUA)
	a._part("rim",Vector3(0,.567,0),Vector3(r-.112,.158,r-.112),"63bcb1")
	for i:int in range(-6,7):
		var angle:=i*.141
		var radial:=Vector3(-sin(angle),0,-cos(angle))
		var h:=.468+.451*cos(angle*1.78)
		var p:=radial*(r-.106)+Vector3.UP*(.287+h*.5)
		_pad(a,p,Vector3(.183,.147,h),CLAY if i%2 else "cf6644",Vector3(PI*.5,angle,0))
		_rod(a,p-radial*.073,p-radial*.073+Vector3.UP*h*.392,.009,BRASS)
	for side:float in SIDES:
		_pad(a,Vector3(side*.34,.617,-.624),Vector3(.651,.19,.379),IVORY,Vector3(.204,-side*.249,0))
	_sun(a,Vector3(0,.575,.285),.411)

static func _sleigh(a,w:float,d:float) -> void:
	_legs(a,w*.5-.135,d*.5-.138,.249,.061,CHERRY,BRASS)
	a._box(Vector3(0,.298,0),Vector3(w-.051,.164,d-.35),CHERRY)
	for side:float in SIDES:
		var z:=side*(d*.5-.072)
		var h:=1.091 if side<0 else .742
		var path:=PackedVector3Array([Vector3(0,.142,z-.031*side),Vector3(0,.279,z-.128*side),
			Vector3(0,.419,z-.16*side),Vector3(0,h-.173,z-.131*side),Vector3(0,h-.067,z-.072*side),Vector3(0,h,z)])
		_band(a,path,Vector3.RIGHT*(w-.045),.078,CHERRY,"ad6140")
		a._part("disk",Vector3(0,h,z),Vector3(.071,w*.5-.012,.071),CHERRY,X_AXIS)
		for sx:float in SIDES:
			var p:=Vector3(sx*(w*.5-.013),h,z)
			a._part("button",p,Vector3(.047,.011,.047),BRASS,X_AXIS)
			a._part("button",p+Vector3.RIGHT*sx*.009,Vector3(.023,.004,.023),WALNUT,X_AXIS)
	var seam:=_linens(a,w-.115,-d*.5+.253,d*.5-.264,.562,"356462",IVORY,"ffeed4")
	for i in 11:
		a._box(seam+Vector3((i-5)*.146,.001,0),Vector3(.076,.005,.371),CHERRY)
	_stripes(a,seam+Vector3.UP*.004,w-.205,GOLD)

static func _daybed(a,w:float,d:float) -> void:
	_legs(a,w*.5-.101,d*.5-.118,.194,.036,OAK,NAVY)
	for i in 12:
		a._box(Vector3((i-5.5)*w/12.,.205,0),Vector3(w/12.-.009,.082,d),OAK)
	for side:float in SIDES:
		a._box(Vector3(0,.167,side*.305),Vector3(w-.073,.061,.061),NAVY)
	_pad(a,Vector3(0,.338,0),Vector3(w-.06,.2,d-.054),NAVY)
	for side:float in SIDES:
		var x:=side*(w*.5-.105)
		a._box(Vector3(x,.396,0),Vector3(.057,.343,d-.112),OAK)
		_bolster(a,Vector3(x-side*.128,.526,0),.126,d-.121,IVORY,NAVY)
		for j in 2:
			_stud(a,Vector3(x,.416+j*.079,(d-.112)*.5),.014,NAVY)
		_stripes(a,Vector3(0,.438,side*.116),w-.802,IVORY)

static func _settee(a,w:float,d:float) -> void:
	_legs(a,w*.5-.089,d*.5-.071,.322,.124,WALNUT,OCHRE)
	a._box(Vector3(0,.302,.033),Vector3(w-.052,.088,d-.166),WALNUT)
	for j in 8:
		_rail(a,Vector3((j-3.5)*.159,.288,-.297),Vector3((j-3.5)*.159,.878,-.442),.098,.036,WALNUT)
	for side:float in SIDES:
		var x:=side*(w*.5-.068)
		_rail(a,Vector3(x,.298,.219),Vector3(x,.612,.338),.059,.069,WALNUT)
		_rail(a,Vector3(x,.299,-.241),Vector3(x,.644,-.315),.059,.066,WALNUT)
		_pad(a,Vector3(x,.623,.033),Vector3(.12,.058,d-.136),WALNUT,Vector3(.043,0,0))
		_pad(a,Vector3(side*.304,.4,.08),Vector3(.6,.16,.706),TEAL)
		_pad(a,Vector3(side*.304,.685,-.262),Vector3(.6,.177,.558),OCHRE,Vector3(1.372,0,0))
		for j in 3:_stud(a,Vector3(side*.304+(j-1)*.132,.708,-.18),.016,WALNUT)

static func _low_sofa(a,w:float,d:float) -> void:
	a._box(Vector3(0,.055,0),Vector3(w-.18,.11,d-.214),INK)
	a._box(Vector3(0,.134,0),Vector3(w,.074,d),ASH)
	_lattice(a,Vector3(0,.457,-d*.5+.057),w-.052,.629,12)
	_pad(a,Vector3(0,.221,.026),Vector3(w-.224,.135,.853),PINK)
	for side:float in SIDES:
		var x:=side*(w*.5-.046)
		for z in [-.4,.373]:
			a._box(Vector3(x,.285,z),Vector3(.056,.334,.073),INK)
		a._box(Vector3(x,.46,0),Vector3(.09,.063,d-.062),ASH)
		_pad(a,Vector3(side*.436,.476,-.242),Vector3(.853,.179,.476),INK,Vector3(1.256,0,0))
		_pillow(a,Vector3(side*.656,.44,.009),side,IVORY,PINK)
		_blossom(a,Vector3(side*.265,.288,.251),.078)

static func _chaise(a,w:float,d:float) -> void:
	_legs(a,w*.5-.113,d*.5-.097,.269,.045,WALNUT,GOLD)
	_pad(a,Vector3(0,.25,0),Vector3(w,.121,d),PLUM)
	_pad(a,Vector3(0,.224,0),Vector3(w,.026,d),GOLD)
	_pad(a,Vector3(.053,.388,.034),Vector3(w-.14,.189,d-.093),"824378")
	for i in 11:
		var x:=-.79+.153*i
		var h:=.279+.558*smoothstep(.54,-.761,x)
		_pad(a,Vector3(x,.258+h*.5,-.391),Vector3(.175,.151,h),PLUM if i%2 else "6e3568",Z_AXIS)
		_stud(a,Vector3(x,.258+h-.077,-.314),.014,GOLD)
	_pad(a,Vector3(-.852,.504,0),Vector3(.202,.487,d-.115),PLUM)
	_bolster(a,Vector3(-.821,.73,.014),.151,d-.068,PLUM,GOLD)
	_fan(a,Vector3(-.518,.447,-.26),.559,.525)
	_pillow(a,Vector3(-.596,.608,.09),-1,IVORY,GOLD)


static func _glacier(a,w:float,d:float) -> void:
	a._box(Vector3(0,.133,.002),Vector3(w-.304,.266,d-.175),"486190")
	a._box(Vector3(0,.229,.002),Vector3(w-.076,.088,d-.044),STEEL)
	for i in 3:
		_pad(a,Vector3((i-1)*.732,.352,.062),Vector3(.723,.201,.758),INDIGO)
	for i:int in range(-4,5):
		var x:=i*.246
		var h:=.593+.128*cos(i*2.4)
		_pad(a,Vector3(x,.277+h*.5,-.32),Vector3(.253,.196,h),INDIGO if i%2 else "536eae",Vector3(1.45,0,0))
		var p:=Vector3(x,.277+h-.174,-.213-.007*cos(i*2.4))
		a._box(p,Vector3(.149,.149,.062),ICE if i%2 else STEEL,Vector3(-.12,0,.785))
		_crystal(a,p+Vector3.BACK*.037,.052)
	for side:float in SIDES:
		var x:=side*(w*.5-.075)
		var path:=PackedVector3Array([Vector3(x,.287,.361),Vector3(x,.529,.361),Vector3(x,.718,.136),Vector3(x,.718,-.328),Vector3(x,.288,-.328)])
		_band(a,path,Vector3.RIGHT*.137,.09,ICE,STEEL)
		_pillow(a,Vector3(side*.86,.618,.081),side,STEEL,INDIGO)

static func _arc(radius:float,cy:float,cz:float,start:float,end:float,n:int) -> PackedVector3Array:
	var points:=PackedVector3Array()
	for i in n+1:
		var theta:=lerpf(start,end,float(i)/n)
		points.append(Vector3(sin(theta)*radius,cy,cz-cos(theta)*radius))
	return points

static func _arc_sofa(a,w:float) -> void:
	var radius:=w*.57
	var cz:=radius-.225
	_band(a,_arc(radius,.11,cz,-.68,.68,18),Vector3.UP*.22,.604,CLAY,CLAY)
	_band(a,_arc(radius,.236,cz,-.718,.718,20),Vector3.UP*.048,.765,BRASS,BRASS)
	for i:int in range(-2,3):
		var angle:=i*.286
		var path:=_arc(radius,.345,cz,angle-.14,angle+.14,4)
		_band(a,path,Vector3.UP*.178,.82,CLAY,"dc7650")
		var back:=_arc(radius+.309,.665,cz,angle-.142,angle+.142,4)
		_band(a,back,Vector3.UP*.489,.202,AQUA,"5db2a1")
		var radial:=Vector3(-sin(angle),0,cos(angle))
		a._part("button",back[2]+radial*.105,Vector3(.033,.009,.033),BRASS,Vector3(PI*.5,-angle,0))
		for j in [-.4,0.,.4]:
			var p:=back[2]+radial*.105+Vector3.UP*.127
			a._box(p,Vector3(.013,.097,.013),BRASS,Vector3(0,-angle,j))
	for side:float in SIDES:
		_round(a,"orb",Vector3(side*.83,.582,.034),Vector3(.186,.186,.186),IVORY)
		_stud(a,Vector3(side*.83,.582,.216),.027,BRASS)

static func _leather(a,w:float,d:float) -> void:
	const LEATHER:="713345"
	_legs(a,w*.5-.128,d*.5-.11,.16,.014,WALNUT,BRASS)
	_pad(a,Vector3(0,.223,0),Vector3(w-.082,.21,d-.017),LEATHER)
	_pad(a,Vector3(0,.552,-.342),Vector3(w-.104,.23,.634),LEATHER,Z_AXIS)
	a._part("disk",Vector3(0,.848,-.341),Vector3(.121,w*.5-.103,.121),"843c48",X_AXIS)
	for i in 3:
		_pad(a,Vector3((i-1)*.616,.388,.096),Vector3(.614,.168,.729),"924451")
		for j in 11:
			var p:=Vector3((j-5)*.164+.071*(i%2),.526+i*.091,-.222)
			a._box(p,Vector3(.06,.06,.016),"5a2a3d",Vector3(0,0,.785))
			_stud(a,p+Vector3.BACK*.011,.014,BRASS)
	for side:float in SIDES:
		var x:=side*(w*.5-.154)
		_pad(a,Vector3(x,.446,0),Vector3(.214,.517,d-.054),LEATHER)
		_bolster(a,Vector3(x,.679,0),.151,d-.032,"843c48",LEATHER)
		for i in 6:_stud(a,Vector3(x,.385+i*.034,d*.5-.033),.011,BRASS)

static func _sectional(a,w:float,d:float) -> void:
	const SLATE:="465b73"
	const SALT:="a1bbbe"
	for i in 3:
		var x:=(i-1)*.72
		var depth:=d if i==0 else d-.455
		var z:=(depth-d)*.5
		a._box(Vector3(x,.103,z),Vector3(.65,.206,depth-.127),SLATE)
		_pad(a,Vector3(x,.215,z),Vector3(.726,.147,depth),SLATE)
		_pad(a,Vector3(x,.375,z+.089),Vector3(.71,.207,depth-.207),SALT)
		_pad(a,Vector3(x,.621,-.559),Vector3(.731,.231,.696),"66849a",Vector3(1.424,0,0))
		_pad(a,Vector3(x,.537,-.364),Vector3(.681,.159,.217),SALT,Vector3(-.32,0,0))
	for side:float in SIDES:
		_pad(a,Vector3(side*(w*.5-.077),.448,-.251),Vector3(.154,.519,.926),SLATE)
		_pillow(a,Vector3(side*.834,.637,-.123),side,OCHRE if side<0 else IVORY,SLATE)
	_pad(a,Vector3(-.72,.483,.415),Vector3(.674,.029,.442),OCHRE)
	_stripes(a,Vector3(-.72,.498,.415),.545,IVORY)

static func _sling(a) -> void:
	for side:float in SIDES:
		var x:=side*.356
		_rail(a,Vector3(x,.0273,-.415),Vector3(x,.434,.327),.044,.062,OAK)
		_rail(a,Vector3(x+side*.046,.0188,.422),Vector3(x+side*.046,.976,-.304),.048,.062,OAK)
		a._part("button",Vector3(side*.433,.324,.186),Vector3(.027,.012,.027),NAVY,X_AXIS)
	for p in [Vector3(0,.428,.315),Vector3(0,.941,-.28),Vector3(0,.124,-.22)]:
		a._part("disk",p,Vector3(.032,.416,.032),OAK,X_AXIS)
	for i in 9:
		var x:=(i-4)*.074
		var path:=PackedVector3Array([Vector3(x,.965,-.294),Vector3(x,.551,-.201),Vector3(x,.353,-.096),
			Vector3(x,.322,.026),Vector3(x,.356,.167),Vector3(x,.452,.302),Vector3(x,.442,.348)])
		var tint:=NAVY if i%2==0 else IVORY
		_band(a,path,Vector3.RIGHT*.074,.017,tint,tint)
	_pad(a,Vector3(0,.839,-.228),Vector3(.534,.086,.152),NAVY,Vector3(1.355,0,0))
	for side:float in SIDES:_stud(a,Vector3(side*.172,.839,-.182),.019,IVORY)

static func _rocker(a) -> void:
	for side:float in SIDES:
		var x:=side*.318
		var path:=PackedVector3Array()
		for i:int in range(-6,7):
			path.append(Vector3(x,.024+.0031*i*i,i*.075))
		_band(a,path,Vector3.RIGHT*.063,.048,HONEY,OAK)
		_rod(a,Vector3(x,.055,.225),Vector3(x,.658,.194),.027,HONEY)
		_rod(a,Vector3(x,.048,-.195),Vector3(x,1.144,-.355),.029,HONEY)
		_pad(a,Vector3(x,.653,-.003),Vector3(.104,.06,.661),HONEY)
		_round(a,"bead",Vector3(x,1.154,-.355),Vector3(.041,.048,.041),HONEY)
	for i:int in range(-4,5):
		var x:=i*.065
		_rod(a,Vector3(x,.361,-.238),Vector3(x,1.097,-.346),.012,OAK)
		a._part("button",Vector3(x,.856,-.311),Vector3(.021,.051,.021),HONEY,Vector3(-.15,0,0))
	_pad(a,Vector3(0,1.076,-.354),Vector3(.693,.086,.149),HONEY,Z_AXIS)
	_pad(a,Vector3(0,.368,.027),Vector3(.715,.084,.618),HONEY)
	_pad(a,Vector3(0,.422,.052),Vector3(.611,.119,.574),SAGE)
	_pad(a,Vector3(0,.938,-.252),Vector3(.504,.113,.188),IVORY,Vector3(1.411,0,0))
	_rod(a,Vector3(-.314,.198,.219),Vector3(.314,.198,.219),.017,HONEY)

static func _club(a) -> void:
	_legs(a,.273,.265,.212,.027,IRON,BRASS)
	a._part("disk",Vector3(0,.227,0),Vector3(.425,.08,.423),IRON)
	a._part("disk",Vector3(0,.302,.013),Vector3(.411,.015,.412),BRASS)
	a._part("tumbler",Vector3(0,.388,.088),Vector3(.35,.086,.361),SADDLE)
	var path:=_arc(.405,.467,0,-2.087,2.087,20)
	_band(a,path,Vector3.UP*.436,.104,SADDLE,IRON)
	for i:int in range(-5,6):
		var angle:=i*.308
		var p:=Vector3(.355*sin(angle),.625,-.355*cos(angle))
		var h:=.598-.011*i*i
		_pad(a,p,Vector3(.128,.15,h),"c2754b",Vector3(PI*.5,angle,0))
		var rivet:=Vector3(.461*sin(angle),.612,-.461*cos(angle))
		a._part("button",rivet,Vector3(.016,.009,.016),BRASS,Vector3(PI*.5,-angle,0))
	for side:float in SIDES:
		_pad(a,Vector3(side*.358,.665,.118),Vector3(.143,.091,.39),IRON)


static func _wingback(a) -> void:
	_legs(a,.341,.342,.284,.051,WALNUT,GOLD)
	_pad(a,Vector3(0,.281,0),Vector3(.792,.17,.871),PLUM)
	_pad(a,Vector3(0,.397,.084),Vector3(.632,.16,.732),"814176")
	_fan(a,Vector3(0,.353,-.333),.796,.956)
	for side:float in SIDES:
		var x:=side*.364
		var path:=PackedVector3Array([Vector3(x,.453,-.158),Vector3(x,.884,-.123),
			Vector3(x,1.076,-.153),Vector3(x,1.164,-.325)])
		_band(a,path,Vector3.RIGHT*.131,.135,PLUM,"8b4277")
		_pad(a,Vector3(x,.473,.08),Vector3(.159,.413,.694),PLUM)
		_pad(a,Vector3(x,.663,.083),Vector3(.18,.097,.718),"87477d")
		for j in 5:_stud(a,Vector3(x,.403+j*.038,.422),.012,GOLD)
	_pad(a,Vector3(0,.546,-.122),Vector3(.546,.147,.193),GOLD,Vector3(1.29,0,0))

static func _pedestal(a,r:float,h:float,tint:String,trim:String) -> void:
	a._part("bowl",Vector3(0,.026,0),Vector3(r,.026,r),tint,Vector3(PI,0,0))
	a._part("disk",Vector3(0,.057,0),Vector3(r*.624,.008,r*.624),trim)
	a._part("cone",Vector3(0,.118,0),Vector3(r*.57,.066,r*.57),tint,Vector3(PI,0,0))
	a._part("disk",Vector3(0,h*.5+.031,0),Vector3(.042,h*.5-.031,.042),tint)
	a._part("cone",Vector3(0,h-.057,0),Vector3(r*.61,.061,r*.61),tint)

static func _orbit(a) -> void:
	_pedestal(a,.291,.304,STEEL,INDIGO)
	# A silver shell rises from the stem, splitting into angled fins.
	a._part("bowl",Vector3(0,.345,.016),Vector3(.416,.092,.408),STEEL)
	a._part("disk",Vector3(0,.431,.056),Vector3(.357,.053,.354),INDIGO)
	for i:int in range(-3,4):
		var angle:=i*.449
		var dir:=Vector3(sin(angle),0,-cos(angle))
		var h:=.786-.048*i*i
		var shell:=PackedVector3Array([dir*.281+Vector3.UP*.301,dir*.426+Vector3.UP*.515,dir*.378+Vector3.UP*(.324+h)])
		_band(a,shell,Vector3(cos(angle),0,sin(angle))*.173,.056,ICE if i%2 else STEEL,STEEL)
		var p:=dir*.325+Vector3.UP*(.355+h*.5)
		_pad(a,p,Vector3(.17,.124,h-.066),INDIGO,Vector3(PI*.5,-angle,0))
		_crystal(a,p+dir*.107,.045)

static func _nest(a) -> void:
	a._part("rim",Vector3(0,.029,0),Vector3(.444,.55,.439),BRASS)
	var spine:=PackedVector3Array([Vector3(0,.03,-.403),Vector3(0,1.29,-.441),Vector3(0,1.629,-.348),
		Vector3(0,1.747,-.192),Vector3(0,1.752,.005)])
	_band(a,spine,Vector3.RIGHT*.067,.064,BRASS,CLAY)
	a._part("rim",Vector3(0,1.671,0),Vector3(.052,.143,.088),CLAY,Z_AXIS)
	for i:int in range(-5,6):
		var angle:=i*.356
		var dir:=Vector3(sin(angle),0,-cos(angle)*.89)
		var rib:=PackedVector3Array()
		for j in 13:
			var t:=j*PI/12.
			rib.append(dir*(.441*sin(t))+Vector3.UP*(.919-.675*cos(t)))
		_band(a,rib,Vector3(cos(angle),0,sin(angle))*.036,.025,BRASS,CLAY)
	for y in [.319,1.559]:
		a._part("button",Vector3(0,y,0),Vector3(.122,.039,.119),CLAY)
	_pad(a,Vector3(0,.421,.033),Vector3(.72,.183,.688),AQUA)
	_pad(a,Vector3(0,.708,-.211),Vector3(.593,.172,.561),CLAY,Vector3(1.351,0,0))
	_pillow(a,Vector3(-.173,.641,-.006),-1,IVORY,BRASS)

static func _pouf(a) -> void:
	const FABRIC:="cc6849"
	a._part("disk",Vector3(0,.136,0),Vector3(.18,.136,.18),FABRIC)
	for i in 12:
		var angle:=i*PI/6.
		var p:=Vector3(sin(angle),0,cos(angle))*.114+Vector3.UP*.163
		_round(a,"orb",p,Vector3(.059,.156,.109),FABRIC if i%2 else "e58356",Vector3(0,angle,0))
	for j in 3:
		a._part("rim",Vector3(0,.132+j*.029,0),Vector3(.225,.18,.225),IVORY if j%2 else OCHRE)
	a._part("button",Vector3(0,.291,0),Vector3(.051,.013,.051),WALNUT)

static func _bench(a,w:float) -> void:
	for side:float in SIDES:
		var x:=side*(w*.5-.196)
		for sz:float in SIDES:
			_rail(a,Vector3(x,.022,.195*sz),Vector3(x,.427,-.136*sz),.083,.065,SAGE)
		a._box(Vector3(x,.396,0),Vector3(.105,.054,.423),HONEY)
		a._box(Vector3(x,.032,0),Vector3(.107,.062,.444),HONEY)
		a._box(Vector3(x+.073*side,.225,0),Vector3(.029,.128,.04),HONEY)
	a._box(Vector3(0,.227,0),Vector3(w-.195,.068,.066),OAK)
	for i:int in range(-1,2):
		a._box(Vector3(0,.44,i*.153),Vector3(w,.058,.146),HONEY if i else OAK)
		for side:float in SIDES:
			a._part("button",Vector3((w*.5-.197)*side,.469,i*.153),Vector3(.012,.002,.012),WALNUT)

static func _wishbone(a) -> void:
	_legs(a,.202,.192,.433,.042,WALNUT,OCHRE)
	_pad(a,Vector3(0,.42,.014),Vector3(.427,.062,.406),OCHRE)
	_pad(a,Vector3(0,.456,.019),Vector3(.385,.047,.363),TEAL)
	_band(a,_arc(.201,.824,0,-1.611,1.611,16),Vector3.UP*.061,.037,WALNUT,OCHRE)
	_rod(a,Vector3(0,.443,-.164),Vector3(0,.635,-.181),.022,WALNUT)
	for side:float in SIDES:
		_rod(a,Vector3(0,.625,-.18),Vector3(side*.134,.825,-.145),.015,WALNUT)
		_rod(a,Vector3(side*.176,.412,.123),Vector3(side*.201,.823,0),.015,WALNUT)
		_rod(a,Vector3(side*.185,.202,-.173),Vector3(side*.185,.202,.173),.011,WALNUT)

static func _foundry_stool(a) -> void:
	for i in 4:
		var dir:=Vector3(sin(i*PI*.5),0,cos(i*PI*.5))
		_rod(a,dir*.201+Vector3.UP*.012,dir*.107+Vector3.UP*.548,.017,IRON)
		a._part("button",dir*.201+Vector3.UP*.013,Vector3(.026,.013,.026),SADDLE)
	a._part("rim",Vector3(0,.184,0),Vector3(.194,.211,.194),IRON)
	a._part("disk",Vector3(0,.534,0),Vector3(.137,.021,.137),IRON)
	a._part("disk",Vector3(0,.576,0),Vector3(.043,.044,.043),CHROME)
	for j in 4:
		a._part("button",Vector3(0,.552+j*.013,0),Vector3(.049,.004,.049),IRON)
	a._part("disk",Vector3(0,.612,0),Vector3(.192,.024,.192),IRON)
	a._part("tumbler",Vector3(0,.649,0),Vector3(.192,.03,.192),SADDLE)
	for i in 12:
		var angle:=i*TAU/12.
		_round(a,"bead",Vector3(.19*sin(angle),.608,.19*cos(angle)),Vector3.ONE*.009,BRASS)

static func _lattice_chair(a) -> void:
	for side:float in SIDES:
		for end:float in SIDES:
			var h:=.942 if end<0 else .423
			a._box(Vector3(side*.191,h*.5,.188*end),Vector3(.04,h,.04),INK)
		a._box(Vector3(.19*side,.217,0),Vector3(.026,.024,.394),ASH)
	a._box(Vector3(0,.921,-.186),Vector3(.455,.042,.056),ASH)
	a._box(Vector3(0,.409,0),Vector3(.437,.041,.435),INK)
	_lattice(a,Vector3(0,.706,-.189),.349,.361,4)
	_pad(a,Vector3(0,.452,.026),Vector3(.399,.056,.38),PINK)
	_blossom(a,Vector3(.089,.48,.098),.054)


static func _bentwood(a) -> void:
	_legs(a,.159,.151,.415,.048,WALNUT,BRASS)
	a._part("rim",Vector3(0,.251,0),Vector3(.189,.216,.185),WALNUT)
	a._part("disk",Vector3(0,.414,0),Vector3(.22,.035,.215),WALNUT)
	a._part("tumbler",Vector3(0,.451,0),Vector3(.191,.026,.191),CHERRY)
	var arch:=PackedVector3Array([Vector3(-.141,.412,-.139)])
	for i in 17:
		var angle:=(i-8)*PI/16.
		arch.append(Vector3(.189*sin(angle),.721+.208*cos(angle),-.192))
	arch.append(Vector3(.141,.412,-.139))
	_band(a,arch,Vector3.BACK*.033,.032,WALNUT,OAK)
	a._part("rim",Vector3(0,.692,-.18),Vector3(.122,.205,.207),WALNUT,Vector3(1.459,0,0))
	_rod(a,Vector3(0,.434,-.155),Vector3(0,.506,-.158),.015,WALNUT)
	_stud(a,Vector3(0,.906,-.17),.021,BRASS)

static func _cantilever(a) -> void:
	const HIDE:="334452"
	for side:float in SIDES:
		var x:=side*.197
		var path:=PackedVector3Array([Vector3(x,.016,-.192),Vector3(x,.016,.144),Vector3(x,.04,.179),
			Vector3(x,.401,.179),Vector3(x,.433,.146),Vector3(x,.433,-.138),
			Vector3(x,.46,-.163),Vector3(x,.837,-.201)])
		_band(a,path,Vector3.RIGHT*.03,.032,CHROME,"d9e6df")
		for y in [.627,.787]:_stud(a,Vector3(x,y,-.145),.012,CHROME)
	_rod(a,Vector3(-.201,.017,-.191),Vector3(.201,.017,-.191),.016,CHROME)
	_pad(a,Vector3(0,.443,.027),Vector3(.408,.079,.389),HIDE)
	_pad(a,Vector3(0,.713,-.171),Vector3(.441,.065,.252),HIDE,Vector3(1.463,0,0))
	for j in 4:
		_pad(a,Vector3(0,.646+j*.045,-.134-j*.005),Vector3(.354,.02,.041),"476276",Z_AXIS)

static func _saddle(a) -> void:
	for side:float in SIDES:
		for end:float in SIDES:
			_rail(a,Vector3(side*.193,.006,end*.161),Vector3(side*.131,.46,end*.099),.038,.041,HONEY)
		_rod(a,Vector3(side*.175,.161,-.141),Vector3(side*.175,.161,.141),.016,CHERRY)
	_rod(a,Vector3(-.173,.161,0),Vector3(.173,.161,0),.018,HONEY)
	var path:=PackedVector3Array()
	for i:int in range(-6,7):
		path.append(Vector3(i*.035,.432+i*i*.0013,0))
	_band(a,path,Vector3.BACK*.318,.053,OAK,HONEY)
	for side:float in SIDES:
		_stud(a,Vector3(side*.145,.453,.159),.012,CHERRY)

static func _soda(a) -> void:
	const RED:="cd4338"
	_pedestal(a,.217,.556,CHROME,RED)
	a._part("rim",Vector3(0,.189,0),Vector3(.189,.206,.189),CHROME)
	for i in 3:
		var angle:=i*TAU/3.
		_rod(a,Vector3(0,.187,0),Vector3(sin(angle)*.18,.187,cos(angle)*.18),.01,CHROME)
	a._part("disk",Vector3(0,.564,0),Vector3(.195,.035,.195),CHROME)
	a._part("disk",Vector3(0,.625,0),Vector3(.215,.051,.215),RED)
	a._part("disk",Vector3(0,.614,0),Vector3(.218,.011,.218),IVORY)
	_round(a,"orb",Vector3(0,.664,0),Vector3(.214,.039,.214),RED)

static func _ladderback(a) -> void:
	const PAINT:="276367"
	for side:float in SIDES:
		var x:=side*.191
		_rod(a,Vector3(x,0,.191),Vector3(x,.429,.191),.022,PAINT)
		_rod(a,Vector3(x,.001,-.165),Vector3(x,.941,-.201),.021,PAINT)
		_rod(a,Vector3(x,.163,-.171),Vector3(x,.163,.191),.014,PAINT)
		_round(a,"bead",Vector3(x,.936,-.201),Vector3(.024,.03,.024),OAK)
	for y in [.13,.32]:_rod(a,Vector3(-.191,y,.191),Vector3(.191,y,.191),.013,OAK)
	for i in 3:
		_pad(a,Vector3(0,.584+.14*i,-.186-.005*i),Vector3(.374,.036,.077),PAINT,Z_AXIS)
	a._box(Vector3(0,.415,.002),Vector3(.437,.048,.43),PAINT)
	for i in 12:
		a._box(Vector3((i-5.5)*.033,.444,.023),Vector3(.032,.02,.341),OAK if i%2 else "ecbd7c")
	for side:float in SIDES:
		a._box(Vector3(0,.451,.023+side*.125),Vector3(.394,.009,.013),HONEY)

static func _tulip(a) -> void:
	const SHELL:="f3e8d2"
	_pedestal(a,.211,.397,SHELL,CLAY)
	a._part("bowl",Vector3(0,.413,0),Vector3(.22,.035,.217),SHELL)
	_round(a,"orb",Vector3(0,.447,.023),Vector3(.194,.051,.191),CLAY)
	for i:int in range(-3,4):
		var angle:=i*.481
		var dir:=Vector3(sin(angle),0,-cos(angle))
		var h:=.489-.037*i*i
		_pad(a,dir*.183+Vector3.UP*(.403+h*.5),Vector3(.113,.052,h),SHELL,Vector3(1.514,-angle,0))

static func _banquette(a,w:float) -> void:
	const BERRY:="8c3a54"
	a._box(Vector3(0,.073,0),Vector3(w-.142,.146,.329),WALNUT)
	a._box(Vector3(0,.247,0),Vector3(w-.048,.249,.409),BERRY)
	a._box(Vector3(0,.154,0),Vector3(w-.041,.029,.415),GOLD)
	a._box(Vector3(0,.64,-.194),Vector3(w-.029,.751,.061),WALNUT)
	for i in 10:
		var x:=(i-4.5)*w*.1
		_pad(a,Vector3(x,.711,-.146),Vector3(w*.097,.134,.599),"b8515e",Z_AXIS)
		_stud(a,Vector3(x,.752,-.079),.014,IVORY)
	_pad(a,Vector3(0,1.014,-.153),Vector3(w,.049,.121),IVORY)
	for side:float in SIDES:
		_pad(a,Vector3(side*w*.249,.415,.048),Vector3(w*.49,.127,.352),BERRY)

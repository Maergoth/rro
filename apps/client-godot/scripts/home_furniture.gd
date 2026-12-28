extends "res://scripts/service_props.gd"
## Furnishings share a baked opaque mesh across the room, catalog and cursor.
## Only lamps need an extra translucent shell. Local +Z is the front, in metres.
const OAK:="c78650"
const WALNUT:="794333"
const EDGE:="522c2b"
const LINEN:="fff0cf"
const INK:="203744"
const SEA:="177378"
const GOLD:="fbc15f"
const RUST:="cc583e"
const BOOKS:=[SEA,"92bfb5",RUST,LINEN,"4c5476",GOLD,"914259"]
const Water=preload("res://scripts/home_water.gd")
const Relief=preload("res://runtime3d/surface_relief.gd")
const Finish=preload("res://scripts/home_finish.gd")
const Shade=preload("res://scripts/lamp_shade.gd")
var shades:={}
var _housing:SurfaceTool
var _diffuser:SurfaceTool
var _stand_bulb:Vector3
const HARDWARE:=[GOLD,"e5b456","cf8c40","9dbcc6","dca05b","26343d","a9c1c8","c0deea","d08250","a7c1cd",
	"e7b056","a4c3d0","edb756","bc6941","adbfcb","a9bbc2","d5e2e5","425564","e9af56","ffc75e","ba6141"]
const TIMBER:=[OAK,WALNUT,EDGE,"d8a36b","764534","e9c492","e5ba83","77432f","edd3a9","edc58f","bc7842",
	"804632","422536","eac696","714032","d39550","935435","5c3630","e1b472","c88547","78402c"]
var finish:=Finish.WOOD
var paint:ShaderMaterial
var snapshot_only:=false
const COLLECTIONS={
	"arcade":preload("res://scripts/collection_arcade.gd"),
	"tub":preload("res://scripts/collection_tub.gd"),
	"bathroom":preload("res://scripts/collection_bathroom.gd"),
	"appliance":preload("res://scripts/collection_appliance.gd"),
	"interior":preload("res://scripts/collection_interior.gd"),
	"lounge":preload("res://scripts/collection_lounge.gd"),
	"decor":preload("res://scripts/collection_decor.gd"),
	"kitchen":preload("res://scripts/collection_kitchen.gd")
}

func _init(prepared:Dictionary={}) -> void:
	if prepared:
		snapshot_only=true
		parts=prepared.duplicate()
		return
	# Keep the box's hard, planar centre and round only the seams. Mapping
	# its subdivided shell once also gives every cushion smooth corner normals.
	var cube:=BoxMesh.new()
	cube.size=Vector3.ONE*2.
	cube.subdivide_depth=5
	cube.subdivide_width=5
	cube.subdivide_height=5
	var arrays:=cube.get_mesh_arrays()
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	for i in vertices.size():
		var v:=vertices[i]
		var inside:=v.clampf(-.61,.61)
		normals[i]=(v-inside).normalized()
		vertices[i]=inside+normals[i]*.39
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	parts.soft=arrays
	# A separate edge profile for joinery. A 6 mm bevel stays 6 mm on
	# both edges of a wide slab. Share the topology with street workers.
	cube.subdivide_depth=2
	cube.subdivide_width=2
	cube.subdivide_height=2
	var frame:=cube.get_mesh_arrays()
	var corners:=PackedVector3Array()
	var bevels:=PackedVector3Array()
	for point:Vector3 in frame[Mesh.ARRAY_VERTEX]:
		corners.append(point.sign())
		bevels.append((point-point.clampf(-.5,.5)).normalized())
	parts.joint=[corners,bevels,frame[Mesh.ARRAY_INDEX]]

# The room owns the relief cache. A standalone auction preview can borrow
# the same four pages for the lifetime of its material. Street geometry is
# produced in a worker that overrides _finish and never touches materials.
func refresh_surfaces(relief:Relief) -> void:
	paint=Finish.bind_pages(paint,relief)
	for shade:Shade in shades.values():shade.refresh(paint)

# Keep one transparent batch across every globe on a fitting. Distant,
# unoccupied street snapshots retain a single batch including the shade.
func _begin_shade() -> void:
	if snapshot_only:return
	_housing=surface
	if not _diffuser:
		_diffuser=SurfaceTool.new()
		_diffuser.begin(Mesh.PRIMITIVE_TRIANGLES)
		_diffuser.set_uv(Vector2.ZERO)
	surface=_diffuser

func _end_shade() -> void:
	if snapshot_only:return
	surface=_housing
	_housing=null

func _finish(key:String) -> ArrayMesh:
	if snapshot_only:return super._finish(key)
	if not paint:paint=Finish.bind_pages(paint)
	var mesh:=super._finish(key)
	mesh.surface_set_material(0,paint)
	if _diffuser:
		var light:Array=COLLECTIONS.decor.LIGHTS.get(key,COLLECTIONS.interior.LIGHTS.get(key,[_stand_bulb,"ffd782"]))
		_diffuser.index()
		var shade:=Shade.new(_diffuser.commit(),light[0],Color(light[1]),key in ["nightstand","floor-lamp","orchard-lamp","sakura-lantern","royale-arc"])
		_diffuser=null
		shade.refresh(paint)
		shades[key]=shade
	return mesh

func _start(serving_mesh:=false) -> void:
	super._start(serving_mesh)
	if not snapshot_only:surface.set_uv(Vector2(finish,0))

func _coat(shape:String,radii:Vector3,tint:String) -> void:
	var kind:=finish
	if tint in ["0e1a23","101721"]:kind=Finish.PLAIN
	elif shape=="upholstery":kind=Finish.CLOTH
	elif tint in HARDWARE:kind=Finish.ALLOY
	elif tint in TIMBER:kind=Finish.WOOD
	elif finish==Finish.WOOD and shape=="soft":kind=Finish.CLOTH
	elif finish in [Finish.WOOD,Finish.ENAMEL] and tint in ["e0e5cc","514654","f5e4d0","def5f8","eed2a0","e6f9fd"]:kind=Finish.STONE
	surface.set_uv(Vector2(kind,1. if radii.y>maxf(radii.x,radii.z) else 0.))

func _part(shape:String,at:Vector3,radii:Vector3,tint:String,angles:=Vector3.ZERO) -> void:
	if not snapshot_only:_coat(shape,radii,tint)
	super._part(shape,at,radii,tint,angles)
	if not snapshot_only:surface.set_uv(Vector2(finish,0))

func _joint(at:Vector3,size:Vector3,tint:String,radius:=.008) -> void:
	var corners:PackedVector3Array=parts.joint[0]
	var bevels:PackedVector3Array=parts.joint[1]
	var r:=minf(radius,size[size.min_axis_index()]*.45)
	var inset:=size*.5-Vector3.ONE*r
	if not snapshot_only:_coat("joint",size,tint)
	surface.set_color(Color(tint))
	for i:int in parts.joint[2]:
		surface.set_normal(bevels[i])
		surface.add_vertex(at+inset*corners[i]+bevels[i]*r)
	if not snapshot_only:surface.set_uv(Vector2(finish,0))

func _box(at:Vector3,size:Vector3,tint:String,tilt:=Vector3.ZERO) -> void:
	_part("box",at,size*.5,tint,tilt)

func _soft(at:Vector3,size:Vector3,tint:String,tilt:=Vector3.ZERO) -> void:
	_part("soft",at,size*.5,tint,tilt)

func _feet(x:float,z:float,h:float) -> void:
	for i in [-1.,1.]:
		for j in [-1.,1.]:
			var p:=Vector3(x*i,h*.5,z*j)
			_part("bowl",p,Vector3(.047,h*.5,.047),WALNUT,Vector3(-.08*j,0,.08*i))
			_part("disk",p-Vector3.UP*(h*.5-.015),Vector3(.033,.015,.033),GOLD)

func _bed(w:float,d:float) -> void:
	_feet(w*.5-.12,d*.5-.12,.21)
	_box(Vector3(0,.235,0),Vector3(w,.19,d),WALNUT)
	_box(Vector3(0,.31,0),Vector3(w+.008,.047,d+.008),OAK)
	_soft(Vector3(0,.48,0),Vector3(w-.035,.362,d-.035),LINEN)
	_box(Vector3(0,.63,-d*.5+.045),Vector3(w,1.06,.09),WALNUT)
	_soft(Vector3(0,.93,-d*.5+.091),Vector3(w-.052,.404,.082),SEA)
	for i in 5:
		_part("button",Vector3((i-2)*w*.17,.93,-d*.5+.139),Vector3(.018,.009,.018),GOLD,Vector3(PI*.5,0,0))
	var n:=2 if w>1.15 else 1
	for i in n:
		var x:=(i-(n-1)*.5)*w/n
		_soft(Vector3(x,.703,-d*.5+.342),Vector3(w/n-.11,.202,.405),"fff8ed",Vector3(.24,0,0))
	_soft(Vector3(0,.618,d*.138),Vector3(w+.025,.208,d*.718),"519e9e")
	_soft(Vector3(0,.702,-d*.168),Vector3(w+.03,.116,.217),"98d3c7")
	_soft(Vector3(0,.719,d*.302),Vector3(w+.037,.036,.428),RUST)
	for j in [-.172,-.146,.146,.172]:
		_box(Vector3(0,.738,d*.302+j),Vector3(w-.06,.005,.013),GOLD)

func _sofa(w:float,d:float,single:bool) -> void:
	_feet(w*.5-.097,d*.5-.133,.19)
	var trim:=RUST if single else SEA
	var fabric:="eb8559" if single else "439f9c"
	_soft(Vector3(0,.21,0),Vector3(w,.187,d),trim)
	_soft(Vector3(0,.58,-d*.395),Vector3(w,.835,d*.21),trim)
	var n:=1 if single else 3 if w>2 else 2
	var width:=(w-.286)/n
	for i in n:
		var x:=(i-(n-1)*.5)*width
		_soft(Vector3(x,.36,d*.081),Vector3(width-.01,.193,d*.819),fabric)
		_soft(Vector3(x,.712,-d*.263),Vector3(width-.01,.595,d*.249),fabric,Vector3(-.144,0,0))
		for j in [-.25,.25]:
			_part("button",Vector3(x+width*j,.747,-d*.14),Vector3(.018,.01,.018),trim,Vector3(PI*.5,0,0))
	for side in [-1.,1.]:
		_soft(Vector3(side*(w*.5-.072),.459,.032),Vector3(.144,.47,d-.088),trim)
		var p:=Vector3(side*(w*.5-.329),.622,d*.021)
		if single and side<0:continue
		var tilt:=Vector3(-.214,-side*.388,-side*.19)
		_soft(p,Vector3(.354,.379,.167),LINEN if side<0 else GOLD,tilt)
		_part("ball",p+Basis.from_euler(tilt).z*.081,Vector3(.028,.028,.018),RUST,tilt)

func _cabinet(id:String,w:float,d:float) -> void:
	var height:float={"wardrobe":1.88,"bookcase":1.63,"nightstand":.544,"dresser":.922,"tv":.457}[id]
	_feet(w*.5-.08,d*.5-.084,.137)
	if id in ["nightstand","wardrobe","dresser"]:
		_box(Vector3(0,height*.5+.054,-d*.5+.024),Vector3(w-.028,height-.12,.021),EDGE)
		for s in [-1.,1.]:
			_box(Vector3((w*.5-.029)*s,height*.5+.05,0),Vector3(.034,height-.123,d-.032),WALNUT)
			_box(Vector3((w*.5-.029)*s,height*.5+.05,d*.5-.013),Vector3(.017,height-.145,.01),"cf8752")
		_box(Vector3(0,.121,0),Vector3(w-.015,.044,d-.022),EDGE)
		_box(Vector3(0,height-.029,0),Vector3(w-.011,.018,d-.012),EDGE)
		_box(Vector3(0,height+.002,0),Vector3(w,.039,d),OAK)
		_box(Vector3(0,height+.024,0),Vector3(w-.012,.008,d-.011),"d8975f")
	else:
		_box(Vector3(0,height*.5+.054,0),Vector3(w-.024,height-.12,d-.042),WALNUT)
		_box(Vector3(0,height,0),Vector3(w,.052,d),OAK)
	var face:=d*.5-.017
	match id:
		"bookcase":
			# A dark, recessed backboard behind the spines.
			_box(Vector3(0,.869,face),Vector3(w-.092,1.468,.006),EDGE)
			for i in 5:
				var x:=-w*.5+.063
				var y:=.16+i*.284
				for j in 13:
					var h:=.214+.05*sin(i*5+j*26)
					var depth:=.029+.006*cos(i*6+j*16)
					var width:=.051+.022*(j%3)
					if x+width>w*.5-.061:break
					_box(Vector3(x+width*.5,y+h*.5,face+depth*.5),Vector3(width-.003,h,depth),BOOKS[(i*3+j)%BOOKS.size()])
					if j%3!=1:_box(Vector3(x+width*.5,y+h*.28,face+depth),Vector3(width-.014,.011,.003),LINEN)
					x+=width
				_box(Vector3(0,y-.014,face),Vector3(w-.06,.028,.048),OAK)
		"wardrobe":
			_box(Vector3(0,1.53,0),Vector3(w-.08,.042,d-.06),OAK)
			_part("disk",Vector3(0,1.43,0),Vector3(.012,w*.46,.012),GOLD,Vector3(0,0,PI*.5))
			for s in [-1.,1.]:
				# Pocket tracks keep the doors out of the aisle.
				for y in [.313,1.813]:
					_box(Vector3(s*.396,y,0),Vector3(.052,.012,d-.029),GOLD)
				_part("disk",Vector3(s*.385,1.43,0),Vector3(.021,.02,.021),WALNUT,Vector3(0,0,PI*.5))
			# Linen storage boxes on the high shelf, with brass label pulls.
			for s in [-1.,1.]:
				_soft(Vector3(.166*s,1.66,0),Vector3(.309,.207,.331),SEA if s>0 else RUST)
				_soft(Vector3(.166*s,1.759,0),Vector3(.322,.055,.347),LINEN)
				_box(Vector3(.166*s,1.665,.166),Vector3(.115,.052,.008),GOLD)
				_box(Vector3(.166*s,1.665,.171),Vector3(.102,.036,.004),LINEN)
				_box(Vector3(.166*s,1.666,.174),Vector3(.073,.006,.004),WALNUT)
			_box(Vector3(0,.22,0),Vector3(w-.074,.16,d-.07),OAK)
			_box(Vector3(0,.212,d*.5-.026),Vector3(.64,.133,.011),GOLD)
			_box(Vector3(0,.212,d*.5-.019),Vector3(.62,.117,.009),INK)
		_:
			var n:=3 if id=="dresser" else 2 if id=="nightstand" else 1
			var step:=(height-.176)/n
			for i in n:
				var y:=.145+(i+.5)*step
				_box(Vector3(0,y-step*.5,0),Vector3(w-.043,.017,d-.045),EDGE)
				if id!="dresser" or i<n-1:_drawer_front(w,face,y,step)
	if id=="tv":
		_box(Vector3(0,.51,0),Vector3(.418,.032,.244),INK)
		_box(Vector3(0,.63,0),Vector3(.119,.265,.08),INK)
		_soft(Vector3(0,.995,0),Vector3(1.32,.755,.073),INK)
		_box(Vector3(0,.995,.037),Vector3(1.235,.701,.008),"0e1a23")
		_box(Vector3(0,.634,.039),Vector3(.082,.007,.006),"90a4a6")
		for s in [-1.,1.]:
			for i in 3:
				_box(Vector3(.41*s,.627+i*.006,.038),Vector3(.30,.003,.004),"101721")
	if id=="nightstand":_lamp(.57,.42)
	if id=="dresser":
		for i in 3:_volume(Vector3(-.19,.949+.039*i,.016),[.14,-.087,.205][i],i)
		_ceramic(Vector3(.241,.948,-.02))

func _volume(at:Vector3,yaw:float,index:int) -> void:
	var t:=Vector3(0,yaw,0)
	var basis:=Basis(Vector3.UP,yaw)
	var cover:String=[SEA,"a5443b","354461"][index]
	_box(at+basis*Vector3(0,.019,0),Vector3(.269,.029,.196),"f6dbb2",t)
	_box(at+basis*Vector3(0,.014,.098),Vector3(.26,.002,.002),"c08f66",t)
	for y in [.003,.035]:
		_box(at+Vector3.UP*y,Vector3(.283,.006,.206),cover,t)
	_soft(at+basis*Vector3(-.135,.019,0),Vector3(.023,.039,.207),cover,t)
	for x in [-.109,.109]:
		_box(at+basis*Vector3(x,.0385,0),Vector3(.003,.001,.157),GOLD,t)
	for z in [-.078,.078]:
		_box(at+basis*Vector3(0,.0385,z),Vector3(.218,.001,.003),GOLD,t)
	_part("rim",at+Vector3.UP*.039,Vector3(.04,.013,.04),GOLD)
	_box(at+Vector3.UP*.039,Vector3(.033,.002,.033),GOLD,Vector3(0,yaw+.785,0))
	_box(at+basis*Vector3(.072,.019,.104),Vector3(.019,.002,.058),RUST,t)

func _ceramic(p:Vector3,prepare_only:=false) -> void:
	# Wheel-thrown shoulder, narrow neck and a dark, recessed mouth.
	var profile:=[Vector2(.066,0),Vector2(.062,.017),Vector2(.09,.04),Vector2(.111,.102),
		Vector2(.108,.146),Vector2(.09,.18),Vector2(.051,.22),Vector2(.038,.247),Vector2(.042,.28),Vector2(.05,.295)]
	for j in profile.size()-1:
		var a:Vector2=profile[j]
		var b:Vector2=profile[j+1]
		var key:="ceramic"+str(j)
		if not parts.has(key):
			var ring:=CylinderMesh.new()
			ring.radial_segments=32
			ring.rings=0
			ring.bottom_radius=a.x
			ring.top_radius=b.x
			ring.height=b.y-a.y
			ring.cap_bottom=false
			ring.cap_top=false
			parts[key]=ring.get_mesh_arrays()
		if prepare_only:continue
		_part(key,p+Vector3.UP*(a.y+b.y)*.5,Vector3.ONE,["bf803c","145261",SEA,"237d80","298887","268783",SEA,"115367","dba854"][j])
	if prepare_only:return
	_part("disk",p+Vector3.UP*.27,Vector3(.04,.002,.04),"142333")
	for band in [Vector2(.11,.112),Vector2(.141,.11),Vector2(.181,.091),Vector2(.295,.051)]:
		_part("rim",p+Vector3.UP*band.x,Vector3(band.y,.057,band.y),GOLD)
	for j in 18:
		var a:=TAU*j/18.
		var offset:=Vector3(sin(a)*.11,.126,cos(a)*.11)
		_box(p+offset,Vector3(.014,.014,.002),LINEN if j%2 else GOLD,Vector3(0,a,PI*.25))
	# Splayed stems with paired leaves and clustered petals.
	for i in 5:
		var end:=Vector3(.11*cos(2.4*i),.454+.058*cos(i*3.8),.096*sin(2.4*i))
		var stem:=end-Vector3.UP*.245
		_part("disk",p+end-stem*.5,Vector3(.003,stem.length()*.5,.003),"557447",Basis(Quaternion(Vector3.UP,stem.normalized())).get_euler())
		for s in [-1.,1.]:
			_part("pearl",p+end-stem*.38+Vector3(.031*s,0,.012*s),Vector3(.049,.011,.021),"79a65d",Vector3(.4,-.51,s*.61))
		for j in 6:
			var a:=TAU*j/6.
			_part("pearl",p+end+Vector3(.023*cos(a),.006,.023*sin(a)),Vector3(.023,.011,.017),"ff9769" if i%2 else LINEN,Vector3(0,-a,.42))
		_part("pearl",p+end+Vector3.UP*.011,Vector3(.018,.013,.018),GOLD)

func _drawer_front(w:float,face:float,y:float,h:float) -> void:
	_box(Vector3(0,y,face),Vector3(w-.077,h-.016,.026),"99542f")
	_box(Vector3(0,y,face+.015),Vector3(w-.127,h-.051,.008),EDGE)
	_box(Vector3(0,y,face+.02),Vector3(w-.137,h-.062,.011),OAK)
	for s in [-1.,1.]:
		var p:=Vector3(s*w*.107,y,face+.032)
		_part("disk",p,Vector3(.018,.008,.018),"9e5a31",Vector3(PI*.5,0,0))
		_part("disk",p+Vector3(0,0,.013),Vector3(.01,.019,.01),GOLD,Vector3(PI*.5,0,0))
	_part("disk",Vector3(0,y,face+.06),Vector3(.009,w*.118,.009),GOLD,Vector3(0,0,PI*.5))

func _folded(at:Vector3,w:float,i:int) -> void:
	var fabric:String=[SEA,"dd714a","415b89",LINEN][i%4]
	_soft(at,Vector3(w,.056,.273),fabric)
	for j in 2:
		_soft(at+Vector3(0,.005+j*.022,.133),Vector3(w*.945,.012,.013),fabric)
	for side in [-1.,1.]:
		_soft(at+Vector3(w*.29*side,.027,0),Vector3(.106,.014,.194),fabric,Vector3(0,.32*side,0))
	_part("rim",at+Vector3(0,.032,.067),Vector3(.054,.049,.039),LINEN if i%4!=3 else RUST)

func _moving_panel(id:String,w:float,d:float,side:int) -> ArrayMesh:
	var key:=id+"-moving"+str(side)
	if meshes.has(key):return meshes[key]
	_start()
	if id=="dresser":
		_drawer_front(w,d*.5-.017,.145+2.5*(.922-.176)/3.,(.922-.176)/3.)
		_box(Vector3(0,.667,0),Vector3(w-.116,.017,d-.073),"ad6941")
		for s in [-1.,1.]:
			_box(Vector3(s*(w*.5-.067),.736,0),Vector3(.018,.144,d-.061),"c17c4d")
			for j in 3:_folded(Vector3(.198*s,.702+j*.06,.009),.355,j+int(s+1))
		_box(Vector3(0,.729,-d*.5+.05),Vector3(w-.135,.133,.018),WALNUT)
	else:
		var x:=-w*.229*side
		_box(Vector3(x,1.01,0),Vector3(w*.449,1.74,.027),OAK)
		for y in [.53,1.38]:
			_box(Vector3(x,y,.015),Vector3(w*.392,.762,.012),EDGE)
			_box(Vector3(x,y,.022),Vector3(w*.378,.746,.016),"b96e3f")
		_part("disk",Vector3(x*1.715,1.,.048),Vector3(.014,.105,.014),GOLD)
		for h in [.902,1.098]:_box(Vector3(x*1.715,h,.023),Vector3(.025,.022,.047),GOLD)
	return _finish(key)

func _lamp(y:float,h:float) -> void:
	var r:=minf(.198,h*.297)
	_part("disk",Vector3(0,y+.02,0),Vector3(r*.84,.02,r*.84),INK)
	_part("disk",Vector3(0,y+.044,0),Vector3(r*.73,.006,r*.73),GOLD)
	var center:=Vector3(0,y+h-r*.724,0)
	_stand_bulb=center
	var stem:=center.y-r*.32-y
	_part("disk",Vector3(0,y+stem*.5,0),Vector3(.016,stem*.5,.016),INK)
	for j in 3:
		_part("tumbler",Vector3(0,y+.067+j*.039,0),Vector3(.049-j*.009,.021,.049-j*.009),SEA)
		_part("rim",Vector3(0,y+.084+j*.039,0),Vector3(.051-j*.009,.034,.051-j*.009),GOLD)
	_part("disk",center-Vector3.UP*r*.34,Vector3(.029,.024,.029),GOLD)
	_part("ball",center,Vector3(r*.23,r*.34,r*.23),"fff8e3")
	_begin_shade()
	_part("bowl",center,Vector3(r,r*.724,r),LINEN,Vector3(PI,0,0))
	_end_shade()
	_part("rim",Vector3(0,y+h-r*1.441,0),Vector3(r,r,r),GOLD)
	_part("rim",Vector3(0,y+h,0),Vector3(r*.686,r*.62,r*.686),GOLD)
	for j in 2:_box(Vector3(0,y+h-.004,0),Vector3(r*1.32,.004,.005),GOLD,Vector3(0,j*PI*.5,0))
	for j in 16:
		var a:=TAU*j/16.
		_part("disk",Vector3(r*.834*sin(a),y+h-r*.724,r*.834*cos(a)),Vector3(.0017,r*.734,.0017),"dfb67b",Vector3(-.222,a,0))
	_part("ball",Vector3(0,y+h+.006,0),Vector3(.022,.022,.022),GOLD)

func _counter_frame(y:float,outer:Vector2,hole:Vector2,h:float,tint:String) -> void:
	var strip:=(outer-hole)*.5
	for side in [-1.,1.]:
		_box(Vector3(0,y,side*(outer.y-strip.y)*.5),Vector3(outer.x,h,strip.y),tint)
		_box(Vector3(side*(outer.x-strip.x)*.5,y,0),Vector3(strip.x,h,hole.y),tint)

# Flush worktops meet at tile boundaries. Doors, recessed toe kicks and pulls
# stay inside their allotted depth, even when installed back to back.
func _worktop(id:String,w:float,d:float) -> void:
	var sink:=id in ["counter-sink","vanity"]
	var vanity:=id=="vanity"
	var island:=id=="island"
	var lacquer:="486983" if vanity else "176561" if island else "a25436"
	var rail:="6d8999" if vanity else "2e8176" if island else "c97a4c"
	var top:="e1e5de" if vanity else "dca369"
	_box(Vector3(0,.054,0),Vector3(w-.13,.108,d-.14),INK)
	_box(Vector3(0,.405,-.01),Vector3(w-.044,.622,d-.088),lacquer)
	var size:=w/(3 if island else 2)
	for col in (3 if island else 2):
		var x:=-w*.5+(col+.5)*size
		for side:float in ([-1.,1.] if island else [1.]):
			var z:=(d*.5-.051)*side
			_box(Vector3(x,.46,z),Vector3(size-.031,.672,.021),rail)
			_box(Vector3(x,.436,z+.012*side),Vector3(size-.091,.55,.009),lacquer)
			for dx in [-.068,.068]:
				_part("disk",Vector3(x+dx,.728,z+.026*side),Vector3(.009,.013,.009),GOLD,Vector3(PI*.5,0,0))
			_soft(Vector3(x,.728,z+.04*side),Vector3(.165,.014,.014),GOLD)
	if not sink:
		_box(Vector3(0,.763,-.01),Vector3(w-.044,.095,d-.088),lacquer)
		_soft(Vector3(0,.815,0),Vector3(w,.046,d),EDGE)
		var count:=12 if island else 6
		for i in count:
			var color:String=["dc995c","e7b574","e3a366","ce8754","e6b273"][i%5]
			_box(Vector3(0,.856,d*((i+.5)/count-.5)),Vector3(w,.038,d/count),color)
		return
	# The stream and drain share a fixture-local origin with HomeWater.
	var opening:=Vector2(.598,.27)
	var well:=Vector2(.561,.24)
	var inner:="f6f1e2" if vanity else "93adb9"
	_counter_frame(.769,Vector2(w-.044,d-.088),opening,.112,lacquer)
	_counter_frame(.85,Vector2(w,d),opening,.05,top)
	_counter_frame(.801,opening,well,.15,inner)
	_counter_frame(.877,opening+Vector2(.032,.024),well,.012,inner)
	_box(Vector3(0,.728,0),Vector3(opening.x,.009,opening.y),"e7d9be" if vanity else "607e8c")
	_part("disk",Vector3(0,.734,.027),Vector3(.037,.002,.037),INK)
	_part("rim",Vector3(0,.738,.027),Vector3(.037,.008,.037),inner)
	_part("disk",Vector3(0,.996,-.173),Vector3(.017,.126,.017),INK)
	_soft(Vector3(0,1.134,-.07),Vector3(.043,.04,.241),INK)
	_part("disk",Water.TAP+Vector3.UP*.021,Vector3(.021,.021,.021),GOLD)
	for side in [-1.,1.]:
		_part("disk",Vector3(side*.105,.89,-.174),Vector3(.023,.018,.023),GOLD)
		_soft(Vector3(side*.127,.913,-.174),Vector3(.078,.013,.021),INK)
	if vanity:
		_part("tumbler",Vector3(.378,.937,-.128),Vector3(.044,.062,.044),SEA)
		_part("disk",Vector3(.378,1.012,-.128),Vector3(.018,.014,.018),GOLD)
		_box(Vector3(.362,1.033,-.128),Vector3(.061,.012,.014),GOLD)

func carpet_mesh(id:String,w:float,d:float,reverse:bool) -> ArrayMesh:
	var key:=id+"-reverse" if reverse else id
	if meshes.has(key):return meshes[key]
	finish=Finish.CLOTH
	_start()
	var colors:Array={"rug":["164360","c56e41","ecccc0"],"runner":["bb692b","11484e","f9d781"],
		"kilim":["8d3633","1d5c63","ffd696"]}[id]
	if reverse:colors.reverse()
	# Flat layers above the floor, two narrow woven borders and tied fringe.
	for i in 4:
		var inset:float=[.001,.016,.027,.054][i]
		_box(Vector3(0,.003+i*.001,0),Vector3(w-2*inset,.004,d-.088-2*inset),colors[[0,2,1,0][i]])
	var ties:=ceili(w/.039)
	for side in [-1.,1.]:
		for i in ties:
			var x:=w*((i+.5)/ties-.5)
			_box(Vector3(x,.004,(d*.5-.029)*side),Vector3(.016,.003,.054),LINEN if i%3 else colors[2],Vector3(0,.08*sin(i*3.),0))
	var count:=5 if id=="runner" else 3 if id=="kilim" else 1
	var size:=minf(w-.142,(d-.209)/count)*.641
	for i in count:
		var z:=(d-.209)*((i+.5)/count-.5)
		for j in 5:
			var side:=size*(1.-j*.19)
			_box(Vector3(0,.009+j*.001,z),Vector3(side,.001,side),colors[[1,2,0,1,2][j]],Vector3(0,PI*.25,0))
	if id!="runner":
		for side in [-1.,1.]:
			for i in 11:
				var z:=(d-.35)*(i*.1-.5)
				_box(Vector3(side*(w*.5-.148),.009,z),Vector3(.073,.001,.073),colors[1+i%2],Vector3(0,PI*.25,0))
	return _finish(key)

func _kitchen(id:String,w:float,d:float) -> void:
	_box(Vector3(0,.067,0),Vector3(w-.105,.134,d-.105),INK)
	var front:=d*.5-.054
	if id=="fridge":
		_soft(Vector3(0,.934,-.063),Vector3(w,1.751,d-.126),SEA)
		for i in 2:
			var h:=1.147 if i==0 else .554
			var y:=.648 if i==0 else 1.516
			_soft(Vector3(0,y,front-.056),Vector3(w-.017,h,.181),"68bcaf")
			_soft(Vector3(-.363,y+.286 if i==0 else y,front+.051),Vector3(.048,.393,.058),LINEN)
		_box(Vector3(.18,1.377,front+.039),Vector3(.208,.231,.008),LINEN,Vector3(0,0,-.136))
		_part("button",Vector3(.19,1.471,front+.057),Vector3(.032,.017,.032),RUST,Vector3(PI*.5,0,0))
	else:
		var cutout:=Vector2(w*.72,d*.54)
		var basin:=cutout-Vector2(.024,.024)
		_box(Vector3(0,.393,0),Vector3(w-.04,.602,d-.077),INK)
		_counter_frame(.754,Vector2(w-.04,d-.077),cutout,.12,INK)
		_counter_frame(.844,Vector2(w,d),cutout,.062,LINEN)
		_counter_frame(.799,cutout,basin,.14,"7797a6")
		_counter_frame(.877,cutout+Vector2(.048,.048),basin,.016,"adc4cb")
		_box(Vector3(0,.705,0),Vector3(cutout.x,.05,cutout.y),"436076")
		for side in [-1.,1.]:
			_box(Vector3(w*.23*side,.452,front+.022),Vector3(w*.45,.698,.041),SEA)
			_box(Vector3(.063*side,.643,front+.042),Vector3(.024,.184,.025),GOLD)
		_part("disk",Vector3(0,1.014,-.354),Vector3(.023,.15,.023),INK)
		_soft(Vector3(0,1.148,-.16),Vector3(.052,.045,.438),INK)
		_part("disk",Water.TAP+Vector3.UP*.035,Vector3(.025,.035,.025),GOLD)
		_part("disk",Vector3(0,.732,.12),Vector3(.042,.003,.042),INK)
		_part("rim",Vector3(0,.735,.12),Vector3(.045,.031,.045),"b4cad1")

# Sweep the ceramic shell up, over the seat, and down into the well.
# A solid cylinder would hide the falling water line and drain.
func _bowl_shell() -> void:
	const PROFILE:=[
		# radius, height, colour of the band starting here
		[.115,.189,"b4cad1"],[.165,.224,"e0e8e6"],[.193,.281,"f7f7ed"],
		[.211,.382,"f7f7ed"],[.211,.403,"b4cad1"],[.201,.414,"859da4"],
		[.193,.42,"e0e8e6"],[.211,.43,"f7f7ed"],[.209,.449,"f7f7ed"],
		[.2,.458,"f7f7ed"],[.149,.458,"f7f7ed"],[.139,.448,"e3ebec"],
		[.139,.427,"9dafba"],[.151,.416,"c0d6df"],[.151,.394,"ebf2f4"],
		[.14,.385,"dfecee"],[.045,.236,"748f9a"],[.035,.216,"203744"]
	]
	const STEPS:=36
	const STRETCH:=1.4
	for j in PROFILE.size()-1:
		var a:=Vector2(PROFILE[j][0],PROFILE[j][1])
		var b:=Vector2(PROFILE[j+1][0],PROFILE[j+1][1])
		var slope:=b-a
		surface.set_color(Color(PROFILE[j][2]))
		for i in STEPS:
			var angle:=TAU*i/STEPS
			var next_angle:=TAU*(i+1)/STEPS
			for k in [0,1,3,0,3,2]:
				var theta:=next_angle if k%2 else angle
				var p:=b if k>=2 else a
				surface.set_normal(Vector3(cos(theta)*slope.y,-slope.x,sin(theta)*slope.y/STRETCH).normalized())
				surface.add_vertex(Vector3(p.x*cos(theta),p.y,p.x*sin(theta)*STRETCH+Water.BOWL_Z))
	_part("disk",Vector3(0,.214,Water.BOWL_Z),Vector3(.04,.003,.056),INK)

func _bath(id:String) -> void:
	const WHITE_ENAMEL:="f7f7ed"
	const STEEL:="b4cad1"
	const FRONT:=Vector3(PI*.5,0,0)
	match id:
		"toilet":
			_soft(Vector3(0,.462,-.302),Vector3(.409,.729,.195),WHITE_ENAMEL)
			_soft(Vector3(0,.826,-.302),Vector3(.438,.058,.224),STEEL)
			_part("disk",Vector3(0,.859,-.302),Vector3(.037,.006,.037),INK)
			_part("disk",Vector3(0,.103,Water.BOWL_Z),Vector3(.139,.103,.19),WHITE_ENAMEL)
			_bowl_shell()
		"shower":
			_soft(Vector3(0,.059,0),Vector3(.947,.118,.947),WHITE_ENAMEL)
			_box(Vector3(0,.117,0),Vector3(.859,.009,.859),"b6dcdd")
			_part("disk",Vector3(0,.125,0),Vector3(.07,.005,.07),INK)
			_box(Vector3(0,1.097,-.45),Vector3(.933,2.19,.04),SEA)
			for i in 7:
				for j in 3:
					_box(Vector3(.306*(j-1),.262+i*.294,-.425),Vector3(.296,.283,.017),"80cec4" if i!=4 else LINEN)
			for side in [-1.,1.]:
				_box(Vector3(.449*side,1.102,0),Vector3(.044,2.194,.903),STEEL)
				_box(Vector3(.45*side,1.134,.46),Vector3(.05,2.136,.036),INK)
				_box(Vector3(.445*side,1.126,.464),Vector3(.02,2.054,.044),GOLD)
			_box(Vector3(0,2.178,.455),Vector3(.931,.045,.04),INK)
			_box(Vector3(0,2.025,-.211),Vector3(.033,.037,.437),INK)
			_part("disk",Vector3(0,1.539,-.362),Vector3(.016,.482,.016),INK)
			_part("disk",Vector3(0,1.971,0),Vector3(.025,.056,.025),GOLD)
			_part("disk",Vector3(0,1.9,0),Vector3(.157,.026,.157),INK)
			_part("disk",Vector3(0,1.875,0),Vector3(.146,.006,.146),GOLD)
			for i in Water.NOZZLES:
				_part("disk",Water.nozzle(i),Vector3(.008,.003,.008),INK)
			for side in [-.118,.118]:
				_part("disk",Vector3(side,1.025,-.37),Vector3(.041,.052,.041),GOLD,FRONT)
			_soft(Vector3(0,1.027,-.366),Vector3(.415,.057,.06),INK)
		"washer":
			_box(Vector3(0,.048,0),Vector3(.84,.096,.79),INK)
			_soft(Vector3(0,.501,-.05),Vector3(.91,.906,.826),WHITE_ENAMEL)
			_box(Vector3(0,.819,.365),Vector3(.859,.16,.029),SEA)
			_box(Vector3(-.228,.821,.387),Vector3(.292,.08,.021),INK)
			_box(Vector3(-.227,.821,.403),Vector3(.25,.053,.017),"0d212d")
			for i in 3:
				var x:=.101+i*.122
				_part("disk",Vector3(x,.816,.398),Vector3(.043,.022,.043),INK,FRONT)
				_box(Vector3(x,.835,.421),Vector3(.008,.032,.008),GOLD)
			_part("disk",Vector3(0,.417,.38),Vector3(.291,.041,.291),STEEL,FRONT)
			_part("disk",Vector3(0,.417,.424),Vector3(.241,.024,.241),INK,FRONT)
			_part("rim",Vector3(0,.417,.452),Vector3(.227,.127,.227),"7997a0",FRONT)
			_soft(Vector3(.242,.417,.444),Vector3(.047,.144,.037),STEEL)
			for s in [-1.,1.]:
				_box(Vector3(-.24,.417+s*.092,.439),Vector3(.072,.064,.032),INK)
				_part("disk",Vector3(-.241,.417+s*.092,.454),Vector3(.017,.042,.017),STEEL)
			# Detergent jug with an offset spout, ribbed grip and measuring cap.
			_soft(Vector3(-.258,1.058,-.027),Vector3(.171,.21,.141),SEA)
			_soft(Vector3(-.278,1.154,-.027),Vector3(.131,.079,.129),SEA)
			_part("disk",Vector3(-.293,1.207,-.027),Vector3(.042,.033,.042),GOLD)
			_part("rim",Vector3(-.293,1.23,-.027),Vector3(.044,.051,.044),RUST)
			_part("rim",Vector3(-.163,1.105,-.027),Vector3(.056,.207,.062),SEA,FRONT)
			_soft(Vector3(-.258,1.046,.044),Vector3(.133,.087,.012),LINEN)
			for i in 3:_part("button",Vector3(-.285+i*.022,1.035+i*.013,.049),Vector3(.016,.003,.016),SEA if i%2 else RUST,FRONT)

func _wash_load() -> ArrayMesh:
	if meshes.has("linens"):return meshes.linens
	finish=Finish.CLOTH
	_start()
	for i in 3:
		var p:=Vector3(.15,.99+i*.071,-.024)
		var color:String=[GOLD,SEA,RUST][i]
		_soft(p,Vector3(.418,.072,.487),color)
		for offset in [-.043,.043]:
			_soft(p+Vector3(offset,.011,.236),Vector3(.307,.023,.025),color)
			_box(p+Vector3(0,.036,.156+offset*.33),Vector3(.354,.002,.009),LINEN)
	return _finish("linens")

func collection_mesh(def:Dictionary,reverse:=false) -> ArrayMesh:
	var key:String=def.id+("-reverse" if reverse else "")
	if meshes.has(key):return meshes[key]
	finish=Finish.WOOD
	if def.get("carpet",false) or def.family=="lounge":finish=Finish.CLOTH
	elif def.family in ["appliance","bathroom","tub"]:finish=Finish.ENAMEL
	elif def.id=="glacier-facet":finish=Finish.STONE
	elif def.family=="kitchen" and def.id.begins_with("glacier-"):finish=Finish.ENAMEL
	_start()
	COLLECTIONS[def.family].build(self,def.id,float(def.width)*.5-.044,float(def.height)*.5-.044,reverse)
	return _finish(key)

var worktops:=preload("res://scripts/worktop_base.gd").new()
const PREFABS:={"chair":"premium-chair","desk":"office-desk","range":"range","plants":"plants","table-two":"table-two"}

func place(view,parent:Node3D,def:Dictionary,still:=false) -> Node3D:
	var id:String=def.id
	var w:=float(def.width)*.5-.044
	var d:=float(def.height)*.5-.044
	if def.get("family","") in COLLECTIONS:
		var piece:=MeshInstance3D.new()
		piece.mesh=collection_mesh(def)
		if not still:piece.set_meta("top",piece.get_aabb().end.y)
		# A street snapshot needs the actual closet doors and drawer fronts,
		# but has no occupants, running water, appliance motors or interactions.
		if def.family=="interior" or (not still and def.family not in ["kitchen","arcade"]):
			COLLECTIONS[def.family].mount(self,piece,id,w,d)
		if shades.has(id):shades[id].mount(piece)
		parent.add_child(piece)
		return piece
	if id in view.parlor_art.SIZES:return view.place_furniture(parent,id,Vector3.ZERO,{})
	if id in PREFABS:
		var model:Node3D=view.place_furniture(parent,PREFABS[id],Vector3.ZERO,{})
		var entry:Dictionary=view.library.index[model.get_meta("model_key")]
		if id in ["table-two","desk"]:
			# The restaurant models include chairs. A home places its own
			# movable seats with their own collision and sitting direction.
			for seat in entry.seats:
				var chair:=model.find_child(entry.key+"_"+seat.tag,true,false)
				if chair:chair.free()
			var body:=model.find_child(entry.key+"_Mesh",true,false) as MeshInstance3D
			var bounds:=body.get_aabb()
			if id=="desk":
				# The monitor is on the back edge (-Z). Centre the worktop
				# without the embedded seat so the keyboard faces the aisle.
				body.position.z-=bounds.get_center().z
				model.scale=Vector3(minf(1.,w/bounds.size.x),1.,minf(1.,d/bounds.size.z))
				model.set_meta("top",entry.max[2])
			else:
				model.scale=Vector3(w/bounds.size.x,1.,d/bounds.size.z)
				model.set_meta("top",.748)
			return model
		model.scale=Vector3(minf(1.,w/(entry.max[0]-entry.min[0])),1.,minf(1.,d/(entry.max[1]-entry.min[1])))
		if id=="chair" and not still:model.set_meta("seat_height",float(entry.seats[0].surface)*.5)
		if id=="range":
			# The home builder, street snapshot and breakfast skillet share a
			# floor pivot. Keep only the appliance on the raised support.
			var unit:=Node3D.new()
			parent.add_child(unit)
			model.reparent(unit,false)
			worktops.mount(model,entry)
			unit.set_meta("model_key",entry.key)
			unit.set_meta("top",float(entry.max[2])+model.position.y)
			return unit
		model.set_meta("top",entry.max[2])
		return model
	_basic_mesh(def,w,d)
	var model:=MeshInstance3D.new()
	model.mesh=meshes[id]
	if id=="dresser" or id=="wardrobe":
		for side:int in ([0] if id=="dresser" else [-1,1]):
			var panel:=MeshInstance3D.new()
			panel.name="Drawer" if not side else "Hinge"+str(side)
			panel.mesh=_moving_panel(id,w,d,side)
			if side:panel.position=Vector3(side*(w*.5-.04),0,d*.5-.017)
			model.add_child(panel)
	if not still:model.set_meta("top",model.get_aabb().end.y)
	if shades.has(id):shades[id].mount(model)
	if not still and id in ["sofa","armchair"]:model.set_meta("seat_height",.456)
	if not still and id=="toilet":Water.mount_pool(model)
	if not still and id=="washer":preload("res://scripts/home_laundry.gd").mount(model,_wash_load())
	parent.add_child(model)
	return model

func _basic_mesh(def:Dictionary,w:float,d:float) -> void:
	var id:String=def.id
	if meshes.has(id):return
	if def.get("carpet",false):
		carpet_mesh(id,w,d,false)
		return
	finish=Finish.ENAMEL if id in ["fridge","toilet","shower","washer","sink"] else Finish.WOOD
	_start()
	match id:
		"bed":_bed(w,d)
		"armchair","sofa":_sofa(w,d,id=="armchair")
		"wardrobe","bookcase","nightstand","dresser","tv":_cabinet(id,w,d)
		"floor-lamp":_lamp(0.,1.637)
		"fridge","sink":_kitchen(id,w,d)
		"counter","counter-sink","island","vanity":_worktop(id,float(def.width)*.5-.001,d)
		"toilet","shower","washer":_bath(id)
		"coffee-table":
			_feet(w*.5-.095,d*.5-.088,.423)
			_soft(Vector3(0,.416,0),Vector3(w,.062,d),OAK)
			_box(Vector3(0,.145,0),Vector3(w-.12,.034,d-.11),WALNUT)
			_volume(Vector3(-.08,.162,0),.18,2)
			_volume(Vector3(-.06,.202,0),-.13,0)
	_finish(id)

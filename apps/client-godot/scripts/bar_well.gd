extends "res://scripts/service_props.gd"
## Both faces of a working bar. All the cabinetry and trim share one mesh.
## Bottles and the jar keep pivots for the player's pour and blend gestures.
var dispenser:=preload("res://scripts/dispenser_art.gd").new()
const Optics=preload("res://scripts/bar_optics.gd")
const JUG:=Vector3(.68,1.18,.10)
const Glass=preload("res://scripts/table_glass.gd")
const Orders=preload("res://scripts/bar_tickets.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
const NAVY:="173442"
const ENAMEL:="22636a"
const BRASS:="e8b05b"
const OAK:="9f5334"
const WOOD:="62382d"
const STEEL:="a1b8bf"
const GLINT:="d0eaeb"
const DARK:="102632"
const CREAM:="fff0c8"
# Coplanar rubber mats must not overlap even at a grazing camera angle.
const BOTTLE_PAD:=AABB(Vector3(-.9125,.94,-.1875),Vector3(.951,.02,.135))
const MIX_PAD:=AABB(Vector3(-.31,.94,-.04),Vector3(.654,.02,.43))
const SINK:=Vector3(.447,.94,0.)
const BASIN:=AABB(SINK+Vector3(-.084,.001,-.136),Vector3(.168,.012,.272))
const DRAIN:=SINK+Vector3(0,-.111,-.023)
const SCOOP:=Vector3(-.359,1.034,.160)
const SHAKER:=Vector3(.277,1.083,.161)
const ICE_BIN:=Vector3(-.65,.94,.21)
const BOTTLES:=["174d49","953b31","bb7428","366893","663f69","2f7060","d5844f"]
const LABELS:=["fdf0c9","ffd987","68342b","cedecb","faead6","eea461","6b2e23"]
var stations:={}
var displayed:={}
var orders:Orders
var training:={}
# Only the fixed, optically finished parts are identical across venues.
# Pivots, liquid, rail slots, dispenser hose and tickets stay per well.
static var _millwork:={}
static var _pan:Array=[]
const CHIPS:=36
var prepared_parts:={}

# Only the private CPU builder calls this method. Neither the static mesh
# cache nor any material or scene is touched on a worker.
func bake_part(key:String) -> Array:
	if key=="clear_glass":_build_glassware(true)
	else:_build_counter(key=="bar-display")
	surface.index()
	var arrays:=surface.commit_to_arrays()
	surface=null
	return arrays

func missing_parts(rank:int) -> Array[String]:
	var keys:Array[String]=[]
	for key:String in ["bar-display" if rank>=2 else "bar","clear_glass"]:
		if not _millwork.has(key) and not meshes.has(key):keys.append(key)
	return keys

func _mount_part(key:String) -> ArrayMesh:
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,prepared_parts[key])
	if key=="clear_glass":mesh.surface_set_material(0,Optics.glass())
	else:mesh.surface_set_material(0,Optics.coat())
	prepared_parts.erase(key)
	meshes[key]=mesh
	_millwork[key]=mesh
	return mesh

func prepare(rank:int,until:int) -> bool:
	# Every step is a cache hit on the next slice. A cancelled approach
	# retains no partially built nodes and a direct entry can call place().
	meshes.merge(_millwork)
	var start:=Time.get_ticks_usec()
	_counter(rank>=2)
	start=Hitches.record(&"well_counter",start)
	if Time.get_ticks_usec()>=until:return false
	for i in 7:
		_bottle(i)
		start=Hitches.record(&"well_bottles",start)
		if Time.get_ticks_usec()>=until:return false
	_glassware()
	start=Hitches.record(&"well_glassware",start)
	if Time.get_ticks_usec()>=until:return false
	_cubes(CHIPS)
	start=Hitches.record(&"well_bin",start)
	if Time.get_ticks_usec()>=until:return false
	_shaker()
	scoop_mesh()
	start=Hitches.record(&"well_tools",start)
	if Time.get_ticks_usec()>=until:return false
	_jar(true)
	_jar(false)
	Hitches.record(&"well_jar",start)
	return Time.get_ticks_usec()<until

func reconnect() -> void:
	if is_instance_valid(orders):orders.silence()

func _block(p:Vector3,size:Vector3,paint:String) -> void:
	_part("box",p,size*.5,paint)

func _disc(p:Vector3,r:float,h:float,paint:String) -> void:
	_part("disk",p,Vector3(r,h*.5,r),paint)

func _slot(i:int) -> Vector3:
	# Number along the runner-facing lip. Alternate depths without moving a pad.
	return Vector3(.8-.211*(i>>1)-.076*(i%2),1.052,-.406 if i%2==0 else -.278)

func _rail() -> void:
	surface.set_uv(Optics.WOOD)
	_block(Vector3(.445,.965,-.342),Vector3(.91,.05,.277),WOOD)
	surface.set_uv(Optics.ENAMEL)
	_block(Vector3(.445,1.007,-.342),Vector3(.93,.062,.282),ENAMEL)
	surface.set_uv(Optics.METAL)
	_block(Vector3(.445,1.04,-.342),Vector3(.94,.008,.29),BRASS)
	surface.set_uv(Optics.RUBBER)
	_block(Vector3(.445,1.045,-.342),Vector3(.912,.002,.262),DARK)
	for i in 8:
		var p:=_slot(i)
		surface.set_uv(Optics.METAL)
		_disc(p-Vector3.UP*.003,.061,.004,BRASS)
		surface.set_uv(Optics.RUBBER)
		_disc(p,.056,.002,NAVY)
		# Inlaid brass numerals face out from the lip of the rail.
		var marks:String=["bc","abdeg","abcdg","bcfg","acdfg","acdefg","abc","abcdefg"][i]
		for j in marks.length():
			var s:Vector2=[Vector2(0,1),Vector2(-1,.5),Vector2(-1,-.5),Vector2(0,-1),Vector2(1,-.5),Vector2(1,.5),Vector2.ZERO]["abcdefg".find(marks[j])]
			_block(Vector3(p.x+s.x*.013,1.006+s.y*.021,-.484),
				Vector3(.029,.005,.003) if s.x==0 else Vector3(.005,.024,.003),CREAM)

func _glass_rack() -> void:
	surface.set_uv(Optics.ENAMEL)
	_block(Vector3(-.51,.966,-.329),Vector3(.84,.05,.23),NAVY)
	for i in 21:
		_block(Vector3(-.9+i*.039, .993,-.329),Vector3(.007,.004,.202),DARK)
	surface.set_uv(Optics.METAL)
	for z in [-.44,-.215]:
		_block(Vector3(-.51,1.024,z),Vector3(.842,.014,.017),BRASS)
	surface.set_uv(Optics.ENAMEL)
	for x in [-.92,-.096]:
		_block(Vector3(x,1.,-.329),Vector3(.017,.06,.24),ENAMEL)

func _glassware(include_pitcher:=true) -> ArrayMesh:
	var key:="clear_glass" if include_pitcher else "rack_glass"
	if meshes.has(key):return meshes[key]
	if prepared_parts.has(key):return _mount_part(key)
	_build_glassware(include_pitcher)
	var mesh:=_finish(key)
	mesh.surface_set_material(0,Optics.glass())
	_millwork[key]=mesh
	return mesh

func _build_glassware(include_pitcher:bool) -> void:
	_start()
	# Stagger pressed highballs behind short rocks glasses. Keep the mouth
	# open, thicken the heel and recess the punt in the upturned base.
	for j in 2:
		var h:=128. if j==0 else 97.
		var r:=37. if j==0 else 42.
		for i in 7:
			var p:=Vector3(-.85+i*.112,.995,-.38+.103*j)
			Optics.turn(surface,p,[Vector3(0,r-2,.61),Vector3(1,r,.79),
				Vector3(4,r,.24),Vector3(h-15,r-5,.14),Vector3(h-12,r-5,.46),
				Vector3(h-4,r-5,.33),Vector3(h,r-8,.75),Vector3(h,r-12,.6),
				Vector3(h-2,r-14,.29),Vector3(h-2,0,.17)],Color("b8ecff66"),Optics.GLASS,16,.036 if j else 0.)
	# All empty glass shares one translucent draw including the jug.
	# Graduations, drive, blade and lid stay on the opaque hardware.
	if include_pitcher:_jug_wall(JUG)

func _jug_wall(origin:Vector3) -> void:
	Optics.turn(surface,origin,[Vector3(-84,64,.74),Vector3(-78,72,.56),
		Vector3(-70,74,.23),Vector3(76,88,.18),Vector3(84,89,.45),
		Vector3(89,92,.72),Vector3(93,90,.65),Vector3(93,85,.6)],
		Color("a7e0fa66"),Optics.GLASS,24,.023)

func jug_shell() -> ArrayMesh:
	if meshes.has("jug_shell"):return meshes.jug_shell
	_start()
	_jug_wall(Vector3.ZERO)
	var mesh:=_finish("jug_shell")
	mesh.surface_set_material(0,Optics.glass())
	return mesh

func _cold_well() -> void:
	var base:=ICE_BIN
	surface.set_uv(Optics.METAL)
	_block(base+Vector3.UP*.009,Vector3(.491,.018,.391),STEEL)
	_block(base+Vector3.UP*.017,Vector3(.455,.008,.352),GLINT)
	# Keep the frosted liner diffuse. A polished edge in the opaque
	# pass would streak straight across the clear chips above it.
	surface.set_uv(Vector2(1.,.10))
	_block(base+Vector3.UP*.021,Vector3(.433,.003,.335),"24465b")
	_disc(base+Vector3(0.,.024,0.),.045,.004,"809ba4")
	for i in 7:
		var angle:=TAU*i/7.
		_disc(base+Vector3(.026*cos(angle),.027,.026*sin(angle)),.006,.003,DARK)
	for x in [-.221,.221]:
		_block(base+Vector3(x,.034,0.),Vector3(.011,.032,.355),STEEL)
	for z in [-.172,.172]:
		_block(base+Vector3(0.,.034,z),Vector3(.433,.032,.011),STEEL)
	surface.set_uv(Optics.METAL)
	for x in [-.221,.221]:
		_block(base+Vector3(x,.052,0.),Vector3(.013,.004,.355),GLINT)
	for z in [-.172,.172]:
		_block(base+Vector3(0.,.052,z),Vector3(.434,.004,.013),GLINT)
	# The scoop hangs beside the bin where the ticket rail cannot cover it.
	surface.set_uv(Optics.ENAMEL)
	_block(SCOOP+Vector3(0,-.063,.008),Vector3(.074,.062,.088),NAVY)
	_disc(SCOOP+Vector3.DOWN*.034,.043,.006,STEEL)
	_disc(SCOOP+Vector3.DOWN*.03,.037,.004,DARK)

func scoop_mesh() -> ArrayMesh:
	if meshes.has("scoop"):return meshes.scoop
	_start()
	# A drawn metal bowl, rolled lip, inset interior and rubberised grip.
	Optics.turn(surface,Vector3.ZERO,[Vector3(-28,0,.69),Vector3(-28,24,.8),
		Vector3(-24,32,.87),Vector3(-16,38,.95),Vector3(-4,42,1.),
		Vector3(6,43,1.07),Vector3(8,44,1.14),Vector3(10,42,1.09),
		Vector3(9,40,.98),Vector3(-4,39,.85),Vector3(-14,35,.8),
		Vector3(-22,28,.74),Vector3(-24,22,.66),Vector3(-24,0,.58)],Color(GLINT),Optics.METAL)
	var axis:=Vector3(PI*.5-.17,0.,0.)
	_part("button",Vector3(0,.004,.059),Vector3(.008,.025,.008),STEEL,axis)
	surface.set_uv(Optics.RUBBER)
	_part("button",Vector3(0,.017,.133),Vector3(.014,.056,.014),ENAMEL,axis)
	surface.set_uv(Optics.METAL)
	for distance in [-.053,.053]:
		_part("button",Vector3(0,.017+.169*distance,.133+distance),Vector3(.015,.004,.015),BRASS,axis)
	return _finish_gloss("scoop")

func _shaker() -> ArrayMesh:
	if meshes.has("shaker"):return meshes.shaker
	_start()
	# Classic three-piece shaker with a rubber foot, steel body, strainer
	# shoulder and cap. The hand pivots around the grip at local zero.
	surface.set_uv(Optics.RUBBER)
	_disc(Vector3.DOWN*.118,.033,.006,NAVY)
	Optics.turn(surface,Vector3.ZERO,[Vector3(-115,31,.74),Vector3(-112,35,1.),
		Vector3(-104,36,.98),Vector3(35,46,1.),Vector3(38,47,1.12),
		Vector3(42,47,1.),Vector3(43,45,.78),Vector3(46,47,.92),
		Vector3(53,47,1.),Vector3(62,45,1.05),Vector3(72,40,1.02),
		Vector3(84,27,.93),Vector3(88,23,.86),Vector3(91,22,.73),
		Vector3(93,22,1.),Vector3(95,0,.71)],Color(GLINT),Optics.METAL,24)
	Optics.turn(surface,Vector3.ZERO,[Vector3(-71,39,.94),Vector3(-70,40,1.),
		Vector3(-19,44,1.),Vector3(-17,43,.93)],Color(ENAMEL),Optics.ENAMEL)
	surface.set_uv(Optics.METAL)
	for y in [-.069,-.024,-.017,.046]:
		_disc(Vector3.UP*y,.0475 if y>0 else .04+(y+.07)*.08,.003,BRASS)
	_disc(Vector3.UP*.101,.025,.020,BRASS)
	surface.set_uv(Optics.RUBBER)
	_disc(Vector3.UP*.112,.024,.005,NAVY)
	_disc(Vector3.UP*.115,.017,.003,ENAMEL)
	return _finish_gloss("shaker")

static func _fill_pan() -> void:
	# A scoop always takes the last pieces. Transform the whole pan once
	# instead of reading a mesh back from the GPU for every remaining chip.
	var chip:=Optics.ice_chip().surface_get_arrays(0)
	var corners:PackedVector3Array=chip[Mesh.ARRAY_VERTEX]
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	for i in CHIPS:
		var cell:=(13*i)%CHIPS
		var p:=Vector3((cell%6-2.5)*.065,.024,(floorf(cell/6.)-2.5)*.05)
		p+=Vector3(.013*sin(7.2*i),0.,.008*cos(1.8*i))
		var angle:=Vector3(.48*sin(i*2.4),i*1.46,.53*cos(i*1.37))
		var basis:=Basis.from_euler(angle)*Basis.from_scale(Vector3(.026,.019,.021)*(1.+.13*cos(i*2.3)))
		var height:=0.
		for v in corners:height=maxf(height,-(basis*v).y)
		p.y+=height
		var offset:=vertices.size()
		vertices.append_array(Transform3D(basis,p)*corners)
		var normal_basis:=basis.inverse().transposed()
		for normal:Vector3 in chip[Mesh.ARRAY_NORMAL]:
			normals.append((normal_basis*normal).normalized())
		colors.append_array(chip[Mesh.ARRAY_COLOR])
		for index:int in chip[Mesh.ARRAY_INDEX]:indices.append(offset+index)
	_pan.resize(Mesh.ARRAY_MAX)
	_pan[Mesh.ARRAY_VERTEX]=vertices
	_pan[Mesh.ARRAY_NORMAL]=normals
	_pan[Mesh.ARRAY_COLOR]=colors
	_pan[Mesh.ARRAY_INDEX]=indices

func _cubes(count:int) -> ArrayMesh:
	var key:="ice%d"%count
	if meshes.has(key):return meshes[key]
	if _pan.is_empty():_fill_pan()
	var arrays:=_pan.duplicate()
	if count<CHIPS:
		for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_INDEX]:
			arrays[slot]=_pan[slot].slice(0,_pan[slot].size()*count/CHIPS)
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,Optics.ice())
	meshes[key]=mesh
	if count==CHIPS:_millwork[key]=mesh
	return mesh

func _glass_fragments() -> ArrayMesh:
	if meshes.has("fragments"):return meshes.fragments
	_start()
	for i in 9:
		var p:=Vector3((i%3-1)*.128+sin(i*2.4)*.029,.063,(floorf(i/3.)-1.)*.098)
		var tilt:=Vector3(1.02+i*.24,i*.711,-.21*i)
		var length:=.048+.008*(i%3)
		_part("wedge",p,Vector3(.034,.008,length),["126978","0a5553","b64834"][i%3],tilt)
		_part("wedge",p+Basis.from_euler(tilt).y*.009,Vector3(.03,.001,length*.86),"8ce9df" if i%3!=2 else "ff9a69",tilt)
	var end:=Vector3(-.037,.076,.082)
	_part("rim",end,Vector3(.036,.06,.036),"176564",Vector3(1.19,0.,.37))
	_part("tumbler",end+Vector3(.009,-.006,-.026),Vector3(.033,.028,.033),"149080",Vector3(1.19,0.,.37))
	return _finish("fragments")

func _hazard() -> ArrayMesh:
	if meshes.has("hazard"):return meshes.hazard
	_start()
	# A camera-facing skull with stepped cheekbones, inset eye sockets
	# and a coral outline. It stays above this well through every refill.
	_part("ball",Vector3(0,.026,-.026),Vector3(.136,.123,.042),"d94233")
	_part("ball",Vector3(0,.031,.005),Vector3(.111,.097,.028),CREAM)
	_block(Vector3(0,-.058,-.018),Vector3(.157,.084,.034),"d94233")
	_block(Vector3(0,-.042,.011),Vector3(.127,.067,.027),CREAM)
	for side:float in [-1.,1.]:
		_part("ball",Vector3(side*.05,.026,.032),Vector3(.034,.037,.012),DARK)
		_part("ball",Vector3(side*.066,-.014,.019),Vector3(.034,.022,.008),CREAM)
		_part("box",Vector3(side*.008,-.014,.031),Vector3(.007,.012,.006),DARK,Vector3(0.,0.,side*.33))
	for i in 3:_block(Vector3((i-1)*.035,-.066,.027),Vector3(.009,.031,.006),DARK)
	for i in 2:
		for side:float in [-1.,1.]:
			_part("box",Vector3(side*.021,-.137+i*.027,0.),Vector3(.03,.009,.009),"ff634b",Vector3(0.,0.,side*.57))
	var marker:=_finish("hazard")
	var mat:=marker.surface_get_material(0) as StandardMaterial3D
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	return marker

func _ice_state(model:Node3D,state:Dictionary) -> void:
	var broken:bool=state.get("crackedAt",0)>0
	var hot:=clampi(int(state.get("hotLeft",0)),0,3) if broken else 0
	var count:=clampi(roundi(36.*state.get("remaining",36)/maxf(1.,state.get("capacity",36))),0,36)
	# Contaminated ice is no longer usable stock. Each hot bucket melts
	# another third, then the empty drain is visible until the first refill.
	if hot:count=hot*12
	var stamp:=Vector3i(count,hot,int(broken))
	if model.get_meta("well_ice",Vector3i(-1,-1,-1))==stamp:return
	model.set_meta("well_ice",stamp)
	var pan:=model.get_node_or_null("IceCubes") as MeshInstance3D
	if not pan:pan=_piece(model,"IceCubes",ICE_BIN,_cubes(maxi(1,count)))
	pan.visible=count>0
	if count:pan.mesh=_cubes(count)
	var pieces:=model.get_node_or_null("GlassShards") as MeshInstance3D
	if hot and not pieces:pieces=_piece(model,"GlassShards",ICE_BIN,_glass_fragments())
	if pieces:pieces.visible=hot>0
	var warning:=model.get_node_or_null("GlassHazard") as MeshInstance3D
	if broken and not warning:
		warning=_piece(model,"GlassHazard",ICE_BIN+Vector3.UP*.422,_hazard())
		warning.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if warning:warning.visible=broken

# The casing, cutter, controls and mounting hardware are all part of the
# existing counter draw. Only the moving paper and screen need extra meshes.
func _printer() -> void:
	var p:Vector3=Orders.SLOT
	_block(p+Vector3(0,-.15,.011),Vector3(.17,.021,.192),DARK)
	_block(p+Vector3(0,-.088,.011),Vector3(.192,.114,.203),NAVY)
	_block(p+Vector3(0,-.086,.011),Vector3(.194,.095,.206),ENAMEL)
	_block(p+Vector3(0,-.036,.011),Vector3(.193,.006,.202),BRASS)
	_block(p+Vector3(0,-.023,.011),Vector3(.191,.022,.2),DARK)
	_block(p+Vector3(0,-.012,-.044),Vector3(.183,.019,.076),NAVY)
	_block(p+Vector3(0,-.012,.05),Vector3(.183,.019,.084),NAVY)
	_block(p+Vector3(0,-.008,.01),Vector3(.153,.016,.006),STEEL)
	# Feed button, paper roll release and status lens.
	_block(p+Vector3(-.05,-.002,.055),Vector3(.054,.006,.025),BRASS)
	for i in 3:_block(p+Vector3(-.063+.013*i,.001,.055),Vector3(.003,.002,.016),WOOD)
	_block(p+Vector3(0,-.082,.117),Vector3(.105,.028,.009),DARK)
	_block(p+Vector3(0,-.078,.122),Vector3(.082,.006,.006),BRASS)
	_disc(p+Vector3(.06,-.002,.054),.012,.006,DARK)
	_disc(p+Vector3(.06,.001,.054),.007,.004,"79efd2")
	for side in [-1.,1.]:
		for i in 6:_block(p+Vector3(side*.097,-.09,-.06+i*.016),Vector3(.003,.04,.006),DARK)

func _display() -> void:
	var p:Vector3=Orders.SCREEN
	var tilt:=Vector3(Orders.TILT,0,0)
	var post:=Vector3(-.967,0,-.359)
	_disc(post+Vector3.UP*.953,.032,.026,BRASS)
	_disc(post+Vector3.UP*1.227,.019,.524,NAVY)
	_disc(post+Vector3.UP*1.475,.024,.018,BRASS)
	_block(Vector3(-.82,1.494,-.395),Vector3(.32,.032,.044),NAVY)
	_part("button",Vector3(p.x,1.494,-.39),Vector3(.048,.037,.048),STEEL,Vector3(PI/2,0,0))
	var normal:=Basis.from_euler(tilt).z
	_part("box",p-normal*.043,Vector3(.274,.147,.019),NAVY,tilt)
	_part("box",p-normal*.025,Vector3(.29,.166,.014),BRASS,tilt)
	_part("box",p-normal*.012,Vector3(.292,.168,.011),DARK,tilt)
	for i in 10:
		_part("box",p+Basis.from_euler(tilt)*Vector3(.148+i*.011,.07,-.062),
			Vector3(.002,.036,.002),DARK,tilt)

func _counter(digital:bool) -> ArrayMesh:
	var key:="bar-display" if digital else "bar"
	if meshes.has(key):return meshes[key]
	if prepared_parts.has(key):return _mount_part(key)
	_build_counter(digital)
	return _finish_gloss(key)

func _build_counter(digital:bool) -> void:
	_start()
	surface.set_uv(Optics.RUBBER)
	for x in [-.83,.83]:
		for z in [-.345,.345]:_disc(Vector3(x,.06,z),.044,.12,DARK)
	surface.set_uv(Optics.WOOD)
	_block(Vector3(0,.447,0),Vector3(1.91,.704,.88),WOOD)
	_deck(.842,Vector3(1.91,.086,.88),WOOD)
	_block(Vector3(0,.16,0),Vector3(1.926,.081,.893),OAK)
	surface.set_uv(Optics.METAL)
	_block(Vector3(0,.205,0),Vector3(1.93,.012,.896),BRASS)
	# Runner side, walnut panels and a brass foot rail.
	for i in 5:
		var x:=(i-2)*.37
		surface.set_uv(Optics.WOOD)
		_block(Vector3(x,.548,-.447),Vector3(.335,.579,.026),OAK)
		_block(Vector3(x,.548,-.462),Vector3(.303,.55,.009),WOOD)
		surface.set_uv(Optics.ENAMEL)
		_block(Vector3(x,.548,-.47),Vector3(.285,.53,.012),ENAMEL)
	surface.set_uv(Optics.METAL)
	_block(Vector3(0,.18,-.477),Vector3(1.86,.023,.021),BRASS)
	# Cold storage, drawers and a vent on the staff side.
	for i in 2:
		var x:=-.596+i*.57
		surface.set_uv(Optics.ENAMEL)
		_block(Vector3(x,.542,.45),Vector3(.551,.633,.042),NAVY)
		_block(Vector3(x,.542,.473),Vector3(.493,.566,.012),ENAMEL)
		surface.set_uv(Optics.METAL)
		_block(Vector3(x+(.171 if i==0 else -.171),.637,.487),Vector3(.021,.237,.017),BRASS)
	for i in 3:
		var y:=.338+i*.205
		surface.set_uv(Optics.WOOD)
		_block(Vector3(.507,y,.46),Vector3(.768,.187,.048),OAK)
		surface.set_uv(Optics.METAL)
		_block(Vector3(.507,y+.028,.492),Vector3(.208,.022,.012),BRASS)
	for i in 8:_block(Vector3(-.957,.33+.035*i,.0),Vector3(.008,.015,.53),DARK)
	surface.set_uv(Optics.METAL)
	_deck(.877,Vector3(1.984,.035,.975),BRASS)
	surface.set_uv(Vector2(.42,.54))
	_deck(.916,Vector3(2.,.048,1.),STEEL)
	_sink()
	surface.set_uv(Optics.RUBBER)
	_block(BOTTLE_PAD.get_center(),BOTTLE_PAD.size,DARK)
	_block(MIX_PAD.get_center(),MIX_PAD.size,NAVY)
	for i in 12:
		_block(Vector3(-.238+i*.05,.961,MIX_PAD.get_center().z),Vector3(.004,.002,.38),DARK)
	surface.set_uv(Optics.ENAMEL)
	_rail()
	_glass_rack()
	_cold_well()
	# Motor base, dial and lights sit below a removable blender jar.
	_block(Vector3(.68,.999,.10),Vector3(.247,.118,.266),DARK)
	_block(Vector3(.68,1.006,.10),Vector3(.255,.075,.273),ENAMEL)
	_disc(Vector3(.68,1.069,.1),.099,.022,NAVY)
	_part("button",Vector3(.66,1.006,.247),Vector3(.027,.013,.027),BRASS,Vector3(PI/2,0,0))
	for i in 3:_block(Vector3(.72+i*.019,1.006,.238),Vector3(.01,.016,.005),"83e2d3" if i==0 else GLINT)
	_printer()
	if digital:_display()

# The worktop, band and cabinet leave the same opening. Build the whole
# inset, including the strainer and tap, into the counter's cached mesh.
func _deck(y:float,dims:Vector3,paint:String) -> void:
	for side in [-1.,1.]:
		var edge:float=SINK.x+side*BASIN.size.x*.5
		var outer:float=side*dims.x*.5
		_block(Vector3((edge+outer)*.5,y,0),Vector3(absf(edge-outer),dims.y,dims.z),paint)
		var d:=(dims.z-BASIN.size.z)*.5
		_block(Vector3(SINK.x,y,side*(dims.z-d)*.5),Vector3(BASIN.size.x,dims.y,d),paint)

func _sink() -> void:
	# Rounded, rolled lip and pressed basin in millimetres. Each course
	# specifies the X half-width, height above the worktop and corner radius.
	var rings:=[Vector3(96,0,7),Vector3(95,6,8),Vector3(92,9,9),
		Vector3(84,9,16),Vector3(80,6,18),Vector3(78,1,19),Vector3(72,-97,20),
		Vector3(69,-104,22),Vector3(61,-110,22),Vector3(54,-112,23)]
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var tones:=PackedColorArray()
	for i in rings.size():
		var p:Vector3=rings[i]
		var tangent:Vector3=rings[mini(i+1,rings.size()-1)]-rings[maxi(i-1,0)]
		for corner in 4:
			var sx:=1. if corner<2 else -1.
			var sz:=1. if corner==0 or corner==3 else -1.
			var base:=Vector3((p.x-p.z)*sx,p.y,(p.x+52.-p.z)*sz)
			for step in 5:
				var a:=(corner+step*.25)*PI*.5
				var axis:=Vector3(sin(a),0,cos(a))
				vertices.append(SINK+(base+axis*p.z)*.001)
				normals.append((axis*tangent.y-Vector3.UP*tangent.x).normalized())
				tones.append(Color(GLINT).lerp(Color("547887"),clampf(-p.y*.008,0.,1.)))
	surface.set_uv(Vector2(.31,.61))
	for i in rings.size():
		for j in 20:
			var a:=i*20+j
			var b:=i*20+(j+1)%20
			var indices:=[a,a+20,b+20,a,b+20,b] if i<rings.size()-1 else [a,-1,b]
			for index in indices:
				surface.set_color(tones[a] if index<0 else tones[index])
				surface.set_normal(Vector3.UP if index<0 else normals[index])
				surface.add_vertex(SINK-Vector3.UP*.112 if index<0 else vertices[index])
	Optics.turn(surface,DRAIN,[Vector3(-1,31,.6),Vector3(2,28,1.1),
		Vector3(2,25,.91),Vector3(0,22,.63),Vector3(0,0,.7)],Color(GLINT),Optics.METAL)
	for hole in 9:
		var angle:=TAU*hole/9.
		_disc(DRAIN+Vector3(sin(angle)*.015,.0004,cos(angle)*.015),.0036,.0007,DARK)
	_disc(DRAIN+Vector3.UP*.0008,.006,.002,BRASS)
	var tap:=SINK+Vector3(-.056,0,-.173)
	Optics.turn(surface,tap,[Vector3(0,19,.69),Vector3(4,19,1.),Vector3(7,14,1.),
		Vector3(36,14,.9),Vector3(38,11,1.),Vector3(40,8,.88),Vector3(132,8,1.)],Color(GLINT),Optics.METAL)
	_part("button",tap+Vector3(.018,.025,0),Vector3(.009,.009,.009),BRASS,Vector3(0.,0.,PI*.5))
	_block(tap+Vector3(.032,.046,0),Vector3(.011,.057,.012),ENAMEL)
	# A swept half-circle keeps continuous highlights over the gooseneck.
	var forward:=Vector3(.48,0,.877).normalized()
	var across:=Vector3.UP.cross(forward)
	for section in 12:
		for side in 10:
			for pair:Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				var a:=PI*(section+pair.x)/12.
				var radial:=Vector3.UP*sin(a)-forward*cos(a)
				var center:=tap+Vector3.UP*.132+forward*.055+radial*.055
				var b:=TAU*(side+pair.y)/10.
				var normal:=radial*cos(b)-across*sin(b)
				surface.set_normal(normal)
				surface.set_color(Color(GLINT))
				surface.add_vertex(center+normal*.008)
	var spout:=tap+Vector3.UP*.132+forward*.11
	Optics.turn(surface,spout,[Vector3(-26,6,.65),Vector3(-26,10,1.),
		Vector3(-17,10,1.),Vector3(-15,8,.83),Vector3(0,8,1.)],Color(GLINT),Optics.METAL)
	_disc(spout-Vector3.UP*.026,.006,.002,DARK)

func _finish_gloss(key:String) -> ArrayMesh:
	var mesh:=_finish(key)
	mesh.surface_set_material(0,Optics.coat())
	_millwork[key]=mesh
	return mesh

func _jar(closed:bool) -> ArrayMesh:
	var key:="jar" if closed else "jar_open"
	if meshes.has(key):return meshes[key]
	_start()
	Optics.turn(surface,Vector3.ZERO,[Vector3(-100,67,.59),Vector3(-97,77,.84),
		Vector3(-86,77,1.),Vector3(-82,73,1.),Vector3(-81,0,.85)],Color(STEEL),Optics.METAL)
	_disc(Vector3(0,-.071,0),.017,.02,STEEL)
	for i in 4:
		var t:=PI*.5*i
		_part("box",Vector3(.033*sin(t),-.068,.033*cos(t)),Vector3(.012,.002,.023),GLINT,Vector3(.22,t,.1))
	surface.set_uv(Optics.RUBBER)
	# Molded D grip with ferrules on the blade collar and pouring lip.
	_block(Vector3(.128,.004,0.),Vector3(.025,.124,.035),NAVY)
	for sign_y in [-1.,1.]:
		_part("box",Vector3(.1,.004+sign_y*.059,0.),Vector3(.037,.011,.017),ENAMEL,Vector3(0,0,-sign_y*.19))
	surface.set_uv(Optics.METAL)
	for i in 7:
		_block(Vector3(-.01,-.048+.019*i,.079+.0018*i),Vector3(.032 if i%2==0 else .016,.0028,.003),GLINT)
	if closed:
		Optics.turn(surface,Vector3.ZERO,[Vector3(86,91,.88),Vector3(91,96,1.),
			Vector3(98,96,.97),Vector3(102,91,1.03),Vector3(104,66,.91),
			Vector3(105,54,1.),Vector3(102,46,.89),Vector3(102,0,.8)],Color(NAVY),Optics.RUBBER)
		surface.set_uv(Optics.METAL)
		_disc(Vector3(0,.105,0),.046,.006,BRASS)
		surface.set_uv(Optics.ENAMEL)
		_disc(Vector3(0,.11,0),.039,.009,ENAMEL)
		_block(Vector3(0,.118,0),Vector3(.058,.012,.012),NAVY)
	return _finish_gloss(key)

func _bottle(i:int) -> ArrayMesh:
	var key:="bottle%d"%i
	if meshes.has(key):return meshes[key]
	_start()
	# Distinct proportions inside the two common collision capsules.
	# Keep the mouth at 310 mm, directly over the calibrated pour target.
	var r:float=[41.,39.,42.,38.,42.,40.,41.][i]
	var start:float=[156.,132.,166.,137.,146.,159.,132.][i]
	var neck:float=[14.,15.,17.,13.,16.,15.,16.][i]
	var flutes:float=[.0,.018,.046,.0,.035,.0,.046][i]
	var tone:=Color(BOTTLES[i])
	Optics.turn(surface,Vector3.ZERO,[Vector3(0,0,.58),Vector3(0,r-6,.58),
		Vector3(3,r-2,.8),Vector3(8,r,1.15),Vector3(14,r,.76),
		Vector3(21,r-.5,.91),Vector3(start-8.,r-.5,1.),Vector3(start,r,1.06),
		Vector3(lerpf(start,191.,.43),lerpf(r,neck,.27),1.1),
		Vector3(191.,neck+3.,.96),Vector3(197.,neck,.83),
		Vector3(213.,neck,1.08),Vector3(254.,neck-1,1.16),
		Vector3(262.,neck+1.,.96),Vector3(266.,neck,1.1)],tone,Optics.GLASS,24,flutes)
	var label_y:=.085+.004*(i%3)
	var half:=.029+.005*(i%3)
	var radius:=r*.001+.0006
	surface.set_uv(Optics.PAPER)
	_disc(Vector3(0,label_y,0),radius,half*2,LABELS[i])
	surface.set_uv(Optics.METAL)
	for edge in [-1.,1.]:
		_disc(Vector3(0,label_y+edge*half,0),radius+.0004,.0027,BRASS)
		_disc(Vector3(0,label_y+edge*(half-.005),0),radius+.0004,.0011,BOTTLES[i])
	# Gilt seal and cutout rosette, repeated on the back for the guest.
	for face in [-1.,1.]:
		var badge:=Vector3(0,label_y,face*radius)
		_part("disk",badge,Vector3(.019,.002,.019),BRASS,Vector3(PI/2,0,0))
		surface.set_uv(Optics.ENAMEL)
		_part("disk",badge+Vector3(0,0,face*.002),Vector3(.016,.001,.016),BOTTLES[i],Vector3(PI/2,0,0))
		surface.set_uv(Optics.METAL)
		var petals:=3+i
		for j in petals:
			var a:=TAU*j/petals
			_part("box",badge+Vector3(.008*sin(a),.008*cos(a),face*.003),Vector3(.0015,.004,.0005),BRASS,Vector3(0,0,-a))
		_part("button",badge+Vector3(0,0,face*.003),Vector3(.003,.001,.003),CREAM,Vector3(PI/2,0,0))
	Optics.turn(surface,Vector3.ZERO,[Vector3(253,16,.73),Vector3(254,19,1.),
		Vector3(258,19,1.14),Vector3(260,18,.9),Vector3(274,18,1.),
		Vector3(276,19,1.07),Vector3(279,19,1.),Vector3(280,0,.77)],Color(BRASS),Optics.METAL,16)
	surface.set_uv(Optics.RUBBER)
	_disc(Vector3(0,.284,0),.016,.01,DARK)
	Optics.turn(surface,Vector3.ZERO,[Vector3(288,15,.79),Vector3(291,15,1.1),
		Vector3(296,7,1.),Vector3(307,6,1.04),Vector3(309,7,1.),Vector3(310,6,1.09),
		Vector3(310,4,1.),Vector3(305,4,.34)],Color(STEEL),Optics.METAL,12)
	surface.set_uv(Optics.RUBBER)
	_disc(Vector3(0,.305,0),.004,.002,DARK)
	return _finish_gloss(key)

func _piece(parent:Node3D,key:String,at:Vector3,mesh:ArrayMesh) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.name=key
	parent.add_child(part)
	part.position=at
	part.mesh=mesh
	return part

func place(parent:Node3D,at:Vector3,rank:=1) -> Node3D:
	meshes.merge(_millwork)
	var digital:=rank>=2
	var model:=_piece(parent,"BarWell",at,_counter(digital))
	dispenser.mount(model,10 if rank>=5 else 4)
	_piece(model,"IceScoop",SCOOP,scoop_mesh())
	_piece(model,"CocktailShaker",SHAKER,_shaker())
	_ice_state(model,{})
	if not meshes.has("receipt"):meshes.receipt=Orders.strip()
	_piece(model,"Receipt",Orders.SLOT,meshes.receipt).hide()
	if digital:
		var panel:=MeshInstance3D.new()
		panel.name="OrderDisplay"
		var glass:=QuadMesh.new()
		glass.size=Orders.SIZE
		panel.mesh=glass
		panel.position=Orders.SCREEN
		panel.rotation.x=Orders.TILT
		panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(panel)
		panel.hide()
	for i in 7:_piece(model,"Bottle%d"%i,Vector3(-.84+i*.135,.96,-.12),_bottle(i))
	var glassware:=_piece(model,"WellGlass",Vector3.ZERO,_glassware())
	glassware.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var jug:=_piece(model,"BlenderJar",JUG,_jar(true))
	jug.set_meta("open_jar",_jar(false))
	jug.set_meta("closed_jar",jug.mesh)
	var pad:=Marker3D.new()
	pad.name="MixGlass"
	pad.position=Vector3(.04,.96,.16)
	model.add_child(pad)
	var rail:=[]
	for i in 8:
		var cup:=Glass.new()
		cup.name="Pickup%d"%(i+1)
		model.add_child(cup)
		cup.position=_slot(i)
		cup.hide()
		rail.append(cup)
	model.set_meta("rail",rail)
	return model

# One folded ticket per coaster, angled toward the runner. The same
# lettering and glass identity drive the in-world label and the pickup.
func pass_ticket(cup:Node3D,title:String,where:String,offset:Vector3,front:float) -> void:
	var label:=cup.get_node_or_null("PassSlip/Seat") as Label3D
	if not label:
		if not meshes.has("pass_slip"):
			_start()
			_block(Vector3.ZERO,Vector3(.103,.002,.073),"fff4d9")
			_block(Vector3(0,.0014,-.031),Vector3(.093,.0005,.005),ENAMEL)
			for i in 13:
				_block(Vector3(-.042+i*.007,.0014,.029),Vector3(.002 if i%3 else .004,.0005,.008),DARK)
			meshes.pass_slip=_textured("pass_slip","paper")
		var paper:=_piece(cup,"PassSlip",offset,meshes.pass_slip)
		paper.rotation=Vector3(.78,PI if front<0 else 0.,0.)
		label=Label3D.new()
		label.name="Seat"
		label.font=preload("res://scripts/atlas_ui.gd").font(790)
		label.font_size=42
		label.outline_size=0
		label.modulate=Color("172734")
		label.rotation.x=-PI*.5
		label.position=Vector3(0,.002,-.001)
		label.double_sided=false
		paper.add_child(label)
	var caption:=title+"\n"+where
	if caption!=label.text:
		label.text=caption
		var bounds:=label.font.get_multiline_string_size(caption,HORIZONTAL_ALIGNMENT_CENTER,-1.,42)
		label.pixel_size=minf(.092/bounds.x,.049/bounds.y)
	cup.set_meta("ticket",title+"  ·  "+where)

func sync(view,data:Dictionary) -> void:
	if not stations:
		displayed.clear()
		if is_instance_valid(orders):
			orders.queue_free()
			orders=null
		return
	var occupied:={}
	var before:=Time.get_ticks_usec()
	var bar:Dictionary=data.get("bar",{})
	for id in stations:
		if stations[id]:_ice_state(stations[id][0].get_parent(),bar.get("ice",{}).get(id,{}))
	before=Hitches.record(&"bar_ice",before)
	if bar.has("tickets") and not is_instance_valid(orders):
		orders=Orders.new()
		view.add_child(orders)
	if is_instance_valid(orders):
		orders.training=training
		orders.sync(view,data,stations)
	before=Hitches.record(&"bar_tickets",before)
	for drink in bar.get("ready",[]):
		var well:String=drink.wellId
		var slot:=int(drink.slot)-1
		if not stations.has(well) or slot<0 or slot>=stations[well].size():continue
		var cup=stations[well][slot]
		occupied[cup]=true
		# The printer and ice run independently of the ready drinks. Compare
		# the actual presentation and pickup identity, even for a reused slot.
		if displayed.get(cup)==drink:continue
		displayed[cup]=drink.duplicate(true)
		cup.fill_bar(drink,6,view.serving_trays)
		var destination:="Open pour" if not drink.get("seat",1) else "%s · Seat %d"%[drink.get("tableLabel","Bar"),int(drink.get("seat",1))]
		pass_ticket(cup,drink.get("label",str(drink.drinkId).capitalize()),destination,Vector3(-.105 if slot%2==0 else .105,.03,0.),-1.)
		cup.set_meta("glass_id",drink.get("id",""))
	for cup in displayed.keys():
		if not occupied.has(cup):displayed.erase(cup)
	for cups in stations.values():
		for cup in cups:
			var show_cup:=occupied.has(cup)
			if cup.visible!=show_cup:cup.visible=show_cup
			if not show_cup and cup.has_meta("glass_id"):cup.remove_meta("glass_id")
	Hitches.record(&"bar_glasses",before)

extends Node3D
## Decorative district outside the parcel. All geometry is render-only. The
## server lot, editor bounds and shift collision never include this node.
const CITY := "City"
const RURAL := "Rural"
const FLEET := ["puddlejumper-city-car","courier-hatchback","vintage-station-wagon",
	"boardwalk-surf-wagon","highpass-trail-suv","redline-muscle-coupe"]
const BRICK := ["b4765c","c79063","d4b993","b5c7bb","a6634c","dcb884"]
const AWNING := ["b14946","327167","366987","de9746"]
const LEAVES := ["699753","60956f","97aa54","588466","76a655"]
const INK := "374953"
const STONE := "c7c4ad"
const CREAM := "fff0c4"
const WOOD := "926244"
const Surfaces=preload("res://scripts/outdoor_surfaces.gd")
const Radiance=preload("res://scripts/street_radiance.gd")
const FINISHES:={"96b96c":0,"6e8e55":0,"6d9c56":0,"72a45b":0,"71894b":0,"658349":0,
	"85a856":0,"96ae5c":0,"90aa4e":0,"c7c4ad":1,"b8bda7":1,"a8a38c":1,"c8bda4":1,
	"545d67":2,"59616a":2,"926244":4,"d6c399":7,
	"644638":14,"715543":14,"74523d":14,"57463b":14,"86523e":4,
	"263c46":9,"e3ac5b":9,"374953":9,"bf6043":5,"405066":6,
	"ad5c49":8,"b56c50":8,"40606c":-2,"4d7181":-2,"557987":-2,"4c626e":-2}

static func surface_kind(tone:String,foliage:bool,index:int) -> int:
	if tone=="ffda81" or (tone in ["4d7181","557987","4c626e"] and index%5<3):return Surfaces.CLEAR
	if foliage:return 0 if tone=="698d5c" else Surfaces.LEAVES
	if tone in BRICK:return Surfaces.FLOOR.brick
	if tone in AWNING:return Surfaces.FABRIC
	return FINISHES.get(tone,-1)

# A block can use the same trim hundreds of times. Encode each colour
# once per batch, preserving the two window lighting phases.
static func instance_color(hex:String,foliage:bool,index:int,palettes:Array) -> Color:
	var palette:Dictionary=palettes[int(index%5<3)]
	if not palette.has(hex):
		var tone:=Color(hex).srgb_to_linear()
		var kind:=surface_kind(hex,foliage,index)
		if kind==Surfaces.CLEAR:tone.a=0.
		elif kind!=-1:tone=Surfaces.tagged(tone,kind)
		palette[hex]=tone
	return palette[hex]

var _seed:=-1
var curb_view:RefCounted
var _rng:=RandomNumberGenerator.new()
var _width:=0.
var _depth:=0.
var _area:=""
var _paint: ShaderMaterial
var _paving:Dictionary={}
var _exterior_materials:Array[ShaderMaterial]=[]
var _boxes:=[]
var _foliage:=[]
var _skyline: Node3D
var _traffic:=[]
var _walkers:=[]
var _cows:=[]
var _time:=0.
var _preview:=false

func _ready() -> void:
	if not _preview:set_process(false)

func paving(tone:Color) -> StandardMaterial3D:
	if not _paving.has(tone):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=tone
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_paving[tone]=mat
	return _paving[tone]

func track_frontage(host) -> void:
	# Cars, pedestrians and outdoor fittings use the cel shader. Collect
	# their overrides only when the parcel changes, never during sky updates.
	_exterior_materials.clear()
	for parent:Node3D in [self,host.lot]:
		for model:MeshInstance3D in parent.find_children("*","MeshInstance3D",true,false):
			for i in model.get_surface_override_material_count():
				var paint:=model.get_surface_override_material(i) as ShaderMaterial
				if paint and paint.shader==host.renderer.fills:
					paint.set_shader_parameter("outside",true)
					_exterior_materials.append(paint)

func illuminate(weather) -> void:
	var day:float=weather.daylight
	var gray:float=weather.cloud
	var fill:=Color("354773").lerp(Color("becbe2"),day)
	fill=fill.lerp(weather.horizon,.30).darkened(weather.rain*.2)
	var key:=Color("fff1cc").lerp(weather.horizon,.52)
	var beam:Color=key*(day*(1.-gray)*.45)
	if _paint:
		_paint.set_shader_parameter("fill",fill)
		_paint.set_shader_parameter("direct",beam)
		_paint.set_shader_parameter("sun",weather.sun)
		_paint.set_shader_parameter("lamps",1.-smoothstep(.05,.78,day))
		_paint.set_shader_parameter("wet",weather.rain)
	var exposure:=Color(fill+beam*.74,1.)
	for tone:Color in _paving:_paving[tone].albedo_color=tone*exposure
	for paint in _exterior_materials:paint.set_shader_parameter("outdoor_tint",exposure)

func rebuild(host,site: Dictionary,span: Vector2) -> void:
	var key:=hash([site.get("id",""),site.get("area",""),span])
	if key==_seed:return
	_seed=key
	for child in get_children():child.free()
	_traffic.clear()
	_walkers.clear()
	_cows.clear()
	set_process(false)
	_preview=not host.playable and site.has("area")
	_skyline=null
	if site.is_empty() or span.x<=0. or span.y<=0.:return
	_rng.seed=key
	_width=span.x
	_depth=span.y
	_area=site.get("area","Suburbs")
	_paint=ShaderMaterial.new()
	_paint.shader=preload("res://scripts/streetscape.gdshader")
	_street()
	if _area==RURAL:_farmland()
	else:_neighborhood()
	_bake(self)
	_skyline=Node3D.new()
	add_child(_skyline)
	if _area==RURAL:_barn()
	else:
		for i in range(-8,11):
			var x: float=i*9.2+3.
			_building(x,-10.,_area==CITY)
			if _area==CITY:_building(x,-26.,true)
	_bake(_skyline)
	if curb_view:curb_view.mount(self,host,_width,_depth)
	# Traffic belongs to the overhead property preview. A shift gets no
	# second fleet or pedestrian rigs, even while looking out the window.
	if _preview:
		_cars(host)
		if _area==CITY:_pedestrians(host)
		preview_activity(not host.eye_view)
	host.renderer.contours.clear()

func preview_activity(overhead:bool) -> void:
	if not _preview:return
	set_process(overhead)
	for car in _traffic:car[0].visible=overhead
	for walker in _walkers:walker[0].visible=overhead
	for head in _cows:head.rotation.z=-.87

func view(back: Vector3) -> void:
	# A rotated view must never put the tall row between chef and camera.
	if is_instance_valid(_skyline):_skyline.visible=back.z>=0.

# The small Options room has no parcel. Show the same street furniture
# through the west window without loading traffic or pedestrian rigs.
func preview_street(host) -> void:
	if get_child_count():return
	_rng.seed=713
	_paint=ShaderMaterial.new()
	_paint.shader=preload("res://scripts/streetscape.gdshader")
	illuminate(host.weather)
	rotation.y=PI*.5
	_box(1.,-.11,-5.,80.,.15,10.,"c8bda4")
	_box(1.,-.01,-4.,80.,.04,3.2,"59616a")
	for i in range(-2,4):_building(i*9.4+1.,-10.,true)
	_tree(-.3,-2.,.85)
	_tree(3.8,-2.,1.1)
	_bake(self)

func _pick(options: Array) -> String:
	return options[_rng.randi_range(0,options.size()-1)]

func _box(x: float,y: float,z: float,w: float,h: float,d: float,tone: String,tilt:=0.) -> void:
	var axes:=Basis(Vector3.FORWARD,tilt)*Basis.from_scale(Vector3(w,h,d))
	_boxes.append([Transform3D(axes,Vector3(x,y,z)),tone])

func _crown(x: float,y: float,z: float,w: float,h: float,d: float,tone: String) -> void:
	_foliage.append([Transform3D(Basis.from_scale(Vector3(w,h,d)),Vector3(x,y,z)),tone])

func _foliage_mesh() -> Mesh:
	return preload("res://scripts/street_grove.gd").cluster()

# The colour, transform and finish live on each MultiMesh instance. Keep
# one immutable unit cube across streamed blocks, traffic and scenery.
# The compatibility renderer uses mesh identities to order opaque draws.
# Sharing changed 46 edge pixels in the fixed GL rooftop comparison.
static var _unit_cube:BoxMesh
static var _share_cube:=RenderingServer.get_current_rendering_method()=="forward_plus"

# Each group costs at most two draw calls, regardless of street length.
func _bake(root: Node3D) -> void:
	Surfaces.bind(_paint)
	for rows in [_boxes,_foliage]:
		if rows.is_empty():continue
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_colors=true
		var foliage:=is_same(rows,_foliage)
		if foliage:batch.mesh=_foliage_mesh()
		elif not _share_cube:batch.mesh=BoxMesh.new()
		else:
			if not _unit_cube:_unit_cube=BoxMesh.new()
			batch.mesh=_unit_cube
		batch.instance_count=rows.size()
		var palettes:=[{},{}]
		for i in rows.size():
			batch.set_instance_transform(i,rows[i][0])
			batch.set_instance_color(i,instance_color(rows[i][1],foliage,i,palettes))
		var display:=MultiMeshInstance3D.new()
		display.multimesh=batch
		display.material_override=_paint
		if _paint.get_shader_parameter("district_sun"):Radiance.register(display,rows,foliage)
		else:display.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(display)
		rows.clear()

func _street() -> void:
	var mid:=_width*.5
	var road:=_depth+6.1
	var urban:=_area==CITY
	_box(mid,-.23,_depth*.5,420,.24,420,"b8bda7" if urban else "96b96c")
	_box(mid,-.098,road,420,.06,7.4,"545d67")
	for side: int in [-1,1]:
		_box(mid,-.06,road+side*3.4,420,.012,.09,CREAM)
		_box(mid,-.056,road+side*.105,420,.012,.07,"e4b660")
	for z in [-1.25,_depth+1.25,road+4.95]:
		_box(mid,-.08,z,420,.1,2.5,STONE if _area!=RURAL else "d6c399")
		for i in range(-54,56):_box(mid+i*2,-.027,z,.022,.008,2.44,"a49f92")
	# Continuous dark curb with mint survey dashes outside the legal lot.
	for z in [-.075,_depth+.075]:
		_box(mid,-.008,z,_width+.32,.056,.15,"285954")
		for i in ceili(_width):_box(i+.5,.024,z,.64,.012,.098,"a7ffda")
	for x in [-.075,_width+.075]:
		_box(x,-.008,_depth*.5,.15,.056,_depth,"285954")
		for i in ceili(_depth):_box(x,.024,i+.5,.098,.012,.64,"a7ffda")
		for z in [-.075,_depth+.075]:_box(x,.044,z,.29,.06,.29,CREAM)
	if _area==RURAL:return
	for x in [-3.5,_width+3.5]:
		for i in 12:_box(x,-.043,road-3.3+i*.6,2.6,.016,.31,"e6dfcd")
	for i in range(-9,11):
		var x: float=mid+i*11.
		var z:=road+4.08
		_box(x,.18,z,.27,.55,.27,INK)
		_box(x,1.65,z,.092,3.4,.092,INK)
		_box(x,3.38,z-.39,.13,.12,.9,INK)
		_box(x,3.27,z-.8,.38,.12,.54,"ffda81")

func _tree(x: float,z: float,s: float) -> void:
	_crown(x+.32*s,-.087,z+.17*s,3.3*s,.02,2.2*s,"698d5c")
	_box(x,.94*s,z,.31*s,2.15*s,.31*s,"644638")
	_crown(x,2.32*s,z,2.72*s,2.5*s,2.54*s,_pick(LEAVES))
	_crown(x-.42*s,3.19*s,z-.23*s,1.92*s,1.95*s,1.92*s,_pick(LEAVES))
	_crown(x+.82*s,2.15*s,z+.47*s,1.71*s,1.87*s,1.71*s,_pick(LEAVES))

func _neighborhood() -> void:
	var urban:=_area==CITY
	for side: int in [-1,1]:
		var edge:=0. if side<0 else _width
		var path:=edge+side*2.4
		_box(path,-.08,_depth*.5,4.8,.1,_depth,STONE)
		for i in ceili(_depth/2.):_box(path,-.025,i*2,4.8,.01,.03,"a49f92")
		var other:=edge+side*9.2
		_box(other,-.091,_depth*.5-78.,7.1,.06,_depth+160.,"64696e")
		for i in range(-28,5):_box(other,-.054,i*5.,.1,.012,2.6,CREAM)
		for i in range(0,floori(_depth/6.)):
			var z: float=3.+6.*i
			_box(path,-.015,z,2.3,.25,2.4,"f4debe")
			_box(path,.118,z,2.,.08,2.13,"677c49")
			_tree(path,z,_rng.randf_range(.62,.84))
			# A slatted bench between sidewalk planters.
			for plank in 3:_box(path-.24+plank*.21,.48,z+2.75,.17,.08,1.8,WOOD)
			for foot in [-1,1]:_box(path,.23,z+2.75+foot*.68,.41,.45,.09,INK)
		for i in range(-7,9):
			var z: float=i*8.+2.
			if z>_depth and z<_depth+15:continue
			for j in 4:
				var x:=edge+side*(16.+j*13.+_rng.randf_range(0.,4.))
				_tree(x,z,_rng.randf_range(.8,1.45))
				if urban and z>0 and z<_depth:_building(x+side*5.8,z,false)
	for i in range(-14,14):
		var x: float=i*7.+1.2
		if not curb_view or curb_view.row.is_empty() or absf(x-_width*.5)>65.:
			_tree(x,_depth+13.,_rng.randf_range(.72,1.08))
		if i%2==0:_building(x,_depth+24.,false)
		_tree(x,_depth+33.,_rng.randf_range(1.,1.7))
		_tree(x,_depth+48.,_rng.randf_range(1.,1.7))

func _building(x: float,z: float,urban: bool) -> void:
	var floors:=_rng.randi_range(2,4) if urban else 1
	var height:=floors*2.82
	var facade:=_pick(BRICK)
	var fabric:=_pick(AWNING)
	var glass:=_pick(["4d7181","557987","4c626e"])
	var width:=8.85 if urban else 7.15
	_box(x,height*.5-.1,z,width,height,6.9,facade)
	_box(x,.14,z,width+.1,.5,7.,INK)
	_box(x,height,z,width+.32,.28,7.23,CREAM)
	_box(x,height+.14,z,width-.1,.18,6.8,INK)
	if urban:
		_box(x+1.9,height+.51,z-1.,1.8,.64,1.42,STONE)
		_box(x+1.9,height+.84,z-1.,1.56,.05,1.18,INK)
	else:
		for side: int in [-1,1]:
			_box(x+1.91*side,height+.72,z,4.18,.24,7.44,fabric,side*.37)
		_box(x+1.9,height+.73,z-1.8,.65,2.,.71,facade)
		_box(x+1.9,height+1.74,z-1.8,.85,.17,.88,CREAM)
		for i in 8:
			for side: int in [-1,1]:_box(x,height+.16+i*.17,z+side*3.4,7.04-i*.85,.18,.1,facade)
	for side: int in [-1,1]:
		for row in floors:
			var y:=1.51+row*2.8
			for column: int in [-1,0,1]:
				var wx:=x+column*width*.30
				var door:=row==0 and column==0
				_box(wx,y-(.34 if door else 0.),z+side*3.475,1.51,2.41 if door else 1.65,.11,CREAM)
				_box(wx,y-(.34 if door else 0.),z+side*3.54,1.32,2.24 if door else 1.46,.09,fabric if door else glass)
				_box(wx,y,z+side*3.6,.08,1.56,.08,CREAM)
				_box(wx,y+.21,z+side*3.6,1.45,.07,.08,CREAM)
				if not door:_box(wx,y-.83,z+side*3.6,1.67,.13,.25,CREAM)
			for p in [-1,1]:
				_box(x+width*.5*side,y,z+p*1.46,.11,1.61,1.47,CREAM)
				_box(x+(width*.5+.06)*side,y,z+p*1.46,.09,1.41,1.28,glass)
		if urban:
			for i in 17:
				_box(x+(i-8)*.48,2.48,z+side*3.99,.48,.3,1.21,fabric if i%2==0 else CREAM)

func _farmland() -> void:
	for side: int in [-1,1]:
		var edge:=0. if side<0 else _width
		var x:=edge+side*1.65
		for rail in [.35,.84]:
			_box(x,rail,_depth*.5,.14,.12,_depth,WOOD)
			for z in [.8,_depth-1.]:
				_box(x+side*7.,rail,z,14.,.12,.14,WOOD)
		for i in floori(_depth/2.):_box(x,.53,i*2+.78,.24,1.29,.24,"b78751")
		for z in [.8,_depth-1.]:
			for i in range(1,8):_box(x+side*2.*i,.53,z,.24,1.29,.24,"b78751")
		for i in 26:
			var furrow:=edge+side*(18.+i*1.28)
			_box(furrow,-.053,0.,1.31,.12,2*_depth-2.,"a27846")
			_box(furrow,.047,0.,.92,.26,2*_depth-2.,_pick(["c6b45a","aaad4a","d2b052"]))
		for i in 52:
			var z:=_rng.randf_range(1.,_depth-1.)
			var tx:=edge+side*_rng.randf_range(2.,14.)
			_crown(tx,-.092,z,_rng.randf_range(.5,2.8),.031,.67,_pick(["a1bf68","7fa659"]))
		_tree(edge+side*11.,4.,1.54)
		_tree(edge+side*12.7,_depth-4.,1.27)
	for i in range(-11,12):
		var x: float=i*7.
		_tree(x,_depth+_rng.randf_range(14.,17.),_rng.randf_range(.74,1.35))
		_tree(x,-_rng.randf_range(22.,33.),_rng.randf_range(.9,1.72))
		_box(x,-.04,_depth+34.,6.98,.2,27.,_pick(["d3b459","bcac53","b7ab4d"]))
		for j in 3:_box(x+j*2.,.09,_depth+34.,.31,.07,27.,"ab964d")
	_bake(self)
	_cow(-5.7,_depth*.36,.9)
	_cow(_width+5.6,_depth*.66,-1.32)
	_cow(_width+8.,_depth*.30,2.2)

func _barn() -> void:
	var x:=_width*.49
	_box(x,2.,-11.,10.,4.1,8.,"ac4937")
	for side: int in [-1,1]:
		_box(x+side*2.59,5.06,-11.,5.8,.33,8.76,"405461",side*.41)
		_box(x+side*4.88,2.,-6.94,.28,4.19,.22,CREAM)
		_box(x+side*1.1,1.52,-6.97,2.12,3.18,.2,"723937")
		for slope in [-1,1]:_box(x+side*1.1,1.55,-6.83,.16,3.54,.1,CREAM,slope*.56)
	for i in 9:_box(x,4.12+i*.22,-7.,9.68-i*1.12,.23,.24,"ac4937")
	_box(x,3.14,-6.74,4.53,.23,.18,CREAM)
	for i in 5:
		var level:=1.1 if i==4 else .34
		_box(x+6.7+i%2*1.8,level,-9.+floori(i/2.)*.95,1.71,.78,1.12,"eca744")

func _cow(x: float,z: float,yaw: float) -> void:
	var body:=Node3D.new()
	add_child(body)
	body.position=Vector3(x,-.1,z)
	body.rotation.y=yaw
	_box(0,1.02,0,1.69,.81,.77,"f6e8ca")
	_box(-.43,1.11,0,.57,.68,.79,"363334")
	_box(.33,1.18,0,.37,.54,.791,"363334")
	_box(-.92,.87,0,.094,.98,.094,"363334",.16)
	for leg in [-1,1]:
		for foot in [-1,1]:
			_box(leg*.62,.38,foot*.25,.18,.76,.16,"e7dbb8")
			_box(leg*.62,.08,foot*.25,.19,.16,.17,"433c3c")
	_bake(body)
	var head:=Node3D.new()
	body.add_child(head)
	head.position=Vector3(.71,1.25,0)
	_box(.32,.05,0,.76,.56,.5,"393537")
	_box(.58,-.15,0,.45,.32,.5,"dfa28b")
	for side: int in [-1,1]:
		_box(.16,.22,side*.31,.23,.13,.25,"393537")
		_box(.49,.12,side*.253,.092,.095,.03,"ffefc8")
		_box(.81,-.14,side*.12,.024,.065,.075,INK)
	_bake(head)
	head.rotation.z=-.87
	if _preview:_cows.append(head)

func _cars(host) -> void:
	var count:=4 if _area==CITY else (1 if _area==RURAL else 2)
	for direction: int in [-1,1]:
		var speed:=_rng.randf_range(5.,8.)*direction
		for i in count:
			var sku:=_pick(FLEET)+"-"+str(_rng.randi_range(0,2))+str(_rng.randi_range(0,1))
			if not host.supply_index.has(sku):continue
			var x:=_width*.5+direction*(i*180./count+_rng.randf_range(-6.,6.))
			var car: Node3D=host.mounted_art(self,sku,Vector3(x,-.043,_depth+6.1+1.8*direction))
			car.rotation.y=PI if direction<0 else 0.
			_traffic.append([car,speed])

func _pedestrians(host) -> void:
	# Casual character rigs share the live walk cycle, without a player badge,
	# collider, selection target or any entries in the staff/guest dictionaries.
	for i in 5:
		var walker=host.wardrobe.new()
		add_child(walker)
		walker.setup(host.renderer.load_art)
		var outfit: Dictionary=host.appearance.visitor("street-%d/%d"%[_rng.seed,i],i)
		walker.equip(host.wardrobe.outfit(outfit))
		walker.style(outfit)
		walker.scale=Vector3.ONE*host.ACTOR_SCALE
		var direction:=1 if i%2==1 else -1
		walker.rotation.y=direction*PI*.5
		# Reserve the inner pavement for arrivals waiting along the storefront.
		walker.position=Vector3(_width*.5+(i-2)*10.,-.027,_depth+1.82+direction*.36 if i<3 else -1.82+direction*.36)
		_walkers.append([walker,direction*(.94 if direction<0 else 1.14),_rng.randf(),host.wardrobe.STRIDE*host.ACTOR_SCALE])

func _process(delta: float) -> void:
	if not is_processing() or not is_visible_in_tree():return
	_time+=delta
	for car in _traffic:
		car[0].position.x=fposmod(car[0].position.x+car[1]*delta+90.-_width*.5,180.)-90.+_width*.5
	for walker in _walkers:
		var person: Node3D=walker[0]
		person.position.x=fposmod(person.position.x+walker[1]*delta+60.-_width*.5,120.)-60.+_width*.5
		walker[2]=fposmod(walker[2]+absf(walker[1])*delta/walker[3],1.)
		person.pose(1,walker[2]*TAU,1.,sin(_time*2.))
	for i in _cows.size():
		_cows[i].rotation.z=-.58+.59*sin(_time*.88+2.1*i)+.058*sin(_time*5.3)

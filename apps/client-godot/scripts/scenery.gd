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
const Surfaces=preload("res://scripts/outdoor_surfaces.gd")
const Tag=Surfaces.Tag
const INK := "374953"+Tag.METAL
const STONE := "c7c4ad"+Tag.PAVING
const CREAM := "fff0c4"
const WOOD := "926244"+Tag.WOOD
const Radiance=preload("res://scripts/street_radiance.gd")
const WINDOWS:=["4d7181","557987","4c626e"]

# An explicit finish is part of the cache key. A pane keeps its lighting
# when a tree or another house changes the order of the instances.
static func instance_color(hex:String,foliage:bool,palettes:Array) -> Color:
	return Upload.instance_color(hex,foliage,palettes)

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
var branches:=[]
var _grove:=false
var _skyline: Node3D
var _traffic:=[]
var _walkers:=[]
var _cows:=[]
var _time:=0.
var _preview:=false
var _stairs:Array[Rect2]=[]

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
	if _paint and _paint.shader==preload("res://scripts/streetscape.gdshader"):
		_paint.set_shader_parameter("fill",fill)
		_paint.set_shader_parameter("direct",beam)
		_paint.set_shader_parameter("sun",weather.sun)
		_paint.set_shader_parameter("lamps",1.-smoothstep(.05,.78,day))
		_paint.set_shader_parameter("wet",weather.rain)
	var exposure:=Color(fill+beam*.74,1.)
	for tone:Color in _paving:_paving[tone].albedo_color=tone*exposure
	for paint in _exterior_materials:paint.set_shader_parameter("outdoor_tint",exposure)

func rebuild(host,site: Dictionary,span: Vector2) -> void:
	_stairs.clear()
	_grove=host.commercial!=null
	if _grove and host.commercial.level:
		for flight:Dictionary in host.commercial.stairs:
			if flight.level==host.commercial.level-1:
				_stairs.append(Rect2(flight.x*.5,flight.y*.5+.5,1.5,3.))
	var key:=hash([site.get("id",""),site.get("area",""),span,_grove,_stairs])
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
	_box(1.,-.11,-5.,80.,.15,10.,"c8bda4"+Tag.PAVING)
	_box(1.,-.01,-4.,80.,.04,3.2,"59616a"+Tag.ASPHALT)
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
	if _grove:return preload("res://scripts/street_grove.gd").canopy()
	return preload("res://scripts/street_grove.gd").cluster()

# The colour, transform and finish live on each MultiMesh instance. Keep
# one immutable unit cube across streamed blocks, traffic and scenery.
# The compatibility renderer uses mesh identities to order opaque draws.
# Sharing changed 46 edge pixels in the fixed GL rooftop comparison.
static var _unit_cube:BoxMesh
static var _share_cube:=RenderingServer.get_current_rendering_method()=="forward_plus"

# A staged tower can have thousands of treads, rails, panes and panels.
# Give the worker sole ownership of the finished rows. Only the main
# thread creates the two draws and publishes their lighting metadata.
class Upload:
	var task:=-1
	var groups:Array[Array]=[]
	var lighting:=false
	var streams:Array[PackedFloat32Array]=[]
	var reflectors:Array[Array]=[]

	static func instance_color(hex:String,foliage:bool,palettes:Array) -> Color:
		var palette:Dictionary=palettes[int(foliage)]
		if not palette.has(hex):
			var tone:=Color(hex).srgb_to_linear()
			if foliage:tone=Surfaces.tagged(tone,Surfaces.LEAVES)
			palette[hex]=tone
		return palette[hex]

	func run() -> void:
		var palettes:=[{},{}]
		for slot in groups.size():
			var foliage:=slot==1
			var rows:Array=groups[slot]
			var stream:=PackedFloat32Array()
			stream.resize(rows.size()*16)
			var at:=0
			for row:Array in rows:
				var pose:Transform3D=row[0]
				var axes:=pose.basis
				var p:=pose.origin
				var tone:=instance_color(row[1],foliage,palettes)
				# MultiMesh expects three rows of the 3x4 transform followed
				# by linear RGB and the shader's exact surface finish byte.
				stream[at]=axes.x.x
				stream[at+1]=axes.y.x
				stream[at+2]=axes.z.x
				stream[at+3]=p.x
				stream[at+4]=axes.x.y
				stream[at+5]=axes.y.y
				stream[at+6]=axes.z.y
				stream[at+7]=p.y
				stream[at+8]=axes.x.z
				stream[at+9]=axes.y.z
				stream[at+10]=axes.z.z
				stream[at+11]=p.z
				stream[at+12]=tone.r
				stream[at+13]=tone.g
				stream[at+14]=tone.b
				stream[at+15]=tone.a
				at+=16
			streams.append(stream)
			reflectors.append(Radiance.sources(rows,foliage) if lighting else [])
		groups.clear()

var _upload:Upload

func prepare_upload(foreground:=false) -> bool:
	if _boxes.size()+_foliage.size()<256:return false
	_upload=Upload.new()
	_upload.groups=[_boxes,_foliage]
	_boxes=[]
	_foliage=[]
	_upload.lighting=_paint.get_shader_parameter("district_sun")==true
	_upload.task=WorkerThreadPool.add_task(_upload.run,foreground,"Street instances")
	tree_exiting.connect(cancel_upload,CONNECT_ONE_SHOT)
	return true

func cancel_upload() -> void:
	if not _upload:return
	if tree_exiting.is_connected(cancel_upload):tree_exiting.disconnect(cancel_upload)
	if _upload.task>=0:preload("res://scripts/worker_retirement.gd").submit(_upload,_upload.task)
	_upload=null

func upload_ready(immediate:=false) -> bool:
	if not _upload or _upload.task<0:return true
	if not immediate and not WorkerThreadPool.is_task_completed(_upload.task):return false
	WorkerThreadPool.wait_for_task_completion(_upload.task)
	_upload.task=-1
	tree_exiting.disconnect(cancel_upload)
	return true

# Each group costs at most two draw calls, regardless of street length.
func _bake(root: Node3D) -> void:
	Surfaces.bind(_paint)
	var palettes:=[{},{}]
	for slot in 2:
		var foliage:=slot==1
		var rows:=_foliage if foliage else _boxes
		var count:=(_upload.streams[slot].size()>>4) if _upload else rows.size()
		if not count:continue
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_colors=true
		if foliage:batch.mesh=_foliage_mesh()
		elif not _share_cube:batch.mesh=BoxMesh.new()
		else:
			if not _unit_cube:_unit_cube=BoxMesh.new()
			batch.mesh=_unit_cube
		batch.instance_count=count
		if _upload:batch.buffer=_upload.streams[slot]
		else:
			for i in count:
				batch.set_instance_transform(i,rows[i][0])
				batch.set_instance_color(i,Upload.instance_color(rows[i][1],foliage,palettes))
		var display:=MultiMeshInstance3D.new()
		display.multimesh=batch
		display.material_override=_paint
		if _upload and _upload.lighting:Radiance.register_sources(display,_upload.reflectors[slot])
		elif not _upload and _paint.get_shader_parameter("district_sun"):Radiance.register(display,rows,foliage)
		else:display.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(display)
		rows.clear()
	_upload=null
	if branches:preload("res://scripts/street_grove.gd").bake(root,_paint,branches)

func _street() -> void:
	var mid:=_width*.5
	var road:=_depth+6.1
	var urban:=_area==CITY
	var cover:=("b8bda7"+Tag.PAVING if urban else "96b96c"+Tag.LAWN)
	if _stairs:
		# The editing plane is always at zero. Preserve the view down the
		# actual stairs through both its support diagram and the scenery.
		var patches:=[Rect2(-210.,-210.,_width+420.,_depth+420.)]
		for hole in _stairs:
			var remaining:=[]
			for patch:Rect2 in patches:
				var cut:=patch.intersection(hole)
				if not cut.has_area():
					remaining.append(patch)
					continue
				remaining.append(Rect2(patch.position,Vector2(patch.size.x,cut.position.y-patch.position.y)))
				remaining.append(Rect2(patch.position.x,cut.end.y,patch.size.x,patch.end.y-cut.end.y))
				remaining.append(Rect2(patch.position.x,cut.position.y,cut.position.x-patch.position.x,cut.size.y))
				remaining.append(Rect2(cut.end.x,cut.position.y,patch.end.x-cut.end.x,cut.size.y))
			patches=remaining
			_box(hole.get_center().x,-3.127,hole.get_center().y,1.5,.24,3.,WOOD)
		for patch:Rect2 in patches:
			if patch.has_area():_box(patch.get_center().x,-.23,patch.get_center().y,patch.size.x,.24,patch.size.y,cover)
	else:_box(mid,-.23,_depth*.5,420,.24,420,cover)
	_box(mid,-.098,road,420,.06,7.4,"545d67"+Tag.ASPHALT)
	for side: int in [-1,1]:
		_box(mid,-.06,road+side*3.4,420,.012,.09,CREAM)
		_box(mid,-.056,road+side*.105,420,.012,.07,"e4b660")
	for z in [-1.25,_depth+1.25,road+4.95]:
		_box(mid,-.08,z,420,.1,2.5,STONE if _area!=RURAL else "d6c399"+Tag.SAND)
		for i in range(-54,56):_box(mid+i*2,-.027,z,.022,.008,2.44,"a49f92"+Tag.PAVING)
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
		_box(x,3.27,z-.8,.38,.12,.54,"ffda81"+Tag.LAMP)

# The city already owns its sky and streets. In an isolated shift, rebuild()
# supplies the same surface pages. One yard batch follows the whole parcel.
func commercial_ground(parent:Node3D,span:Vector2,bays:Array) -> void:
	if not _paint:
		_paint=ShaderMaterial.new()
		_paint.shader=preload("res://scripts/streetscape.gdshader")
	_box(span.x*.5,-.098,span.y*.5,span.x,.114,span.y,"90ab71"+Tag.LAWN)
	for bay:Dictionary in bays:
		if not bay.space or bay.get("blocked",false):continue
		var size:=Vector2(8.5,4.) if int(bay.rotation)%180 else Vector2(4.,8.5)
		var mid:=(Vector2(bay.x,bay.y)+size)*.5
		_box(mid.x,-.041,mid.y,size.x-.008,.066,size.y-.008,"636873"+Tag.ASPHALT)
	_bake(parent)

func _tree(x: float,z: float,s: float) -> void:
	if _grove and x>-16. and x<_width+16. and z>-16. and z<_depth+16.:
		preload("res://scripts/street_grove.gd").tree(self,x,z,s*.845,_area)
		return
	_box(x,.94*s,z,.31*s,2.15*s,.31*s,"644638"+Tag.BARK)
	_crown(x,2.32*s,z,2.72*s,2.5*s,2.54*s,_pick(LEAVES))
	_crown(x-.42*s,3.19*s,z-.23*s,1.92*s,1.95*s,1.92*s,_pick(LEAVES))
	_crown(x+.82*s,2.15*s,z+.47*s,1.71*s,1.87*s,1.71*s,_pick(LEAVES))

func _neighborhood() -> void:
	var urban:=_area==CITY
	for side: int in [-1,1]:
		var edge:=0. if side<0 else _width
		var path:=edge+side*2.4
		_box(path,-.08,_depth*.5,4.8,.1,_depth,STONE)
		for i in ceili(_depth/2.):_box(path,-.025,i*2,4.8,.01,.03,"a49f92"+Tag.PAVING)
		var other:=edge+side*9.2
		_box(other,-.091,_depth*.5-78.,7.1,.06,_depth+160.,"64696e"+Tag.ASPHALT)
		for i in range(-28,5):_box(other,-.054,i*5.,.1,.012,2.6,CREAM)
		for i in range(0,floori(_depth/6.)):
			var z: float=3.+6.*i
			_box(path,-.015,z,2.3,.25,2.4,"f4debe"+Tag.PAVING)
			_box(path,.118,z,2.,.08,2.13,"677c49"+Tag.LAWN)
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
	var facade:=Surfaces.swatch(_pick(BRICK),Surfaces.FLOOR.brick)
	var accent:=_pick(AWNING)
	var fabric:=Surfaces.swatch(accent,Surfaces.FABRIC)
	var tint:=_pick(WINDOWS)
	var panes:=[Surfaces.swatch(tint,Surfaces.CLEAR),Surfaces.swatch(tint,Surfaces.LAMP)]
	var phase:=posmod(roundi(x*10.)*3+roundi(z*10.)*7,5)
	var painted_door:=Surfaces.swatch(accent,Surfaces.WOOD)
	var width:=8.85 if urban else 7.15
	_box(x,height*.5-.1,z,width,height,6.9,facade)
	_box(x,.14,z,width+.1,.5,7.,INK)
	_box(x,height,z,width+.32,.28,7.23,CREAM)
	_box(x,height+.14,z,width-.1,.18,6.8,INK)
	if urban:
		_box(x+1.9,height+.51,z-1.,1.8,.64,1.42,STONE)
		_box(x+1.9,height+.84,z-1.,1.56,.05,1.18,INK)
	else:
		var roof:=Surfaces.swatch(accent,Surfaces.ROCK)
		for side: int in [-1,1]:
			_box(x+1.91*side,height+.72,z,4.18,.24,7.44,roof,side*.37)
		_box(x+1.9,height+.73,z-1.8,.65,2.,.71,facade)
		_box(x+1.9,height+1.74,z-1.8,.85,.17,.88,CREAM)
		for i in 8:
			for side: int in [-1,1]:_box(x,height+.16+i*.17,z+side*3.4,7.04-i*.85,.18,.1,facade)
	for side: int in [-1,1]:
		for row in floors:
			var y:=1.51+row*2.8
			var room:=phase+row*3+side*2
			for column: int in [-1,0,1]:
				var wx:=x+column*width*.30
				var door:=row==0 and column==0
				var glass:String=panes[int(posmod(room+column,5)<3)]
				_box(wx,y-(.34 if door else 0.),z+side*3.475,1.51,2.41 if door else 1.65,.11,CREAM)
				_box(wx,y-(.34 if door else 0.),z+side*3.54,1.32,2.24 if door else 1.46,.09,painted_door if door else glass)
				_box(wx,y,z+side*3.6,.08,1.56,.08,CREAM)
				_box(wx,y+.21,z+side*3.6,1.45,.07,.08,CREAM)
				if not door:_box(wx,y-.83,z+side*3.6,1.67,.13,.25,CREAM)
			for p in [-1,1]:
				var glass:String=panes[int(posmod(room+p*2,5)<3)]
				_box(x+width*.5*side,y,z+p*1.46,.11,1.61,1.47,CREAM)
				_box(x+(width*.5+.06)*side,y,z+p*1.46,.09,1.41,1.28,glass)
		if urban:
			for i in 17:
				_box(x+(i-8)*.48,2.48,z+side*3.99,.48,.3,1.21,fabric if i%2==0 else CREAM+Tag.FABRIC)

func _farmland() -> void:
	for side: int in [-1,1]:
		var edge:=0. if side<0 else _width
		var x:=edge+side*1.65
		for rail in [.35,.84]:
			_box(x,rail,_depth*.5,.14,.12,_depth,WOOD)
			for z in [.8,_depth-1.]:
				_box(x+side*7.,rail,z,14.,.12,.14,WOOD)
		for i in floori(_depth/2.):_box(x,.53,i*2+.78,.24,1.29,.24,"b78751"+Tag.WOOD)
		for z in [.8,_depth-1.]:
			for i in range(1,8):_box(x+side*2.*i,.53,z,.24,1.29,.24,"b78751"+Tag.WOOD)
		for i in 26:
			var furrow:=edge+side*(18.+i*1.28)
			_box(furrow,-.053,0.,1.31,.12,2*_depth-2.,"a27846"+Tag.GRAVEL)
			_box(furrow,.047,0.,.92,.26,2*_depth-2.,_pick(["c6b45a","aaad4a","d2b052"])+Tag.LAWN)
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
		_box(x,-.04,_depth+34.,6.98,.2,27.,_pick(["d3b459","bcac53","b7ab4d"])+Tag.LAWN)
		for j in 3:_box(x+j*2.,.09,_depth+34.,.31,.07,27.,"ab964d")
	_bake(self)
	_cow(-5.7,_depth*.36,.9)
	_cow(_width+5.6,_depth*.66,-1.32)
	_cow(_width+8.,_depth*.30,2.2)

func _barn() -> void:
	var x:=_width*.49
	_box(x,2.,-11.,10.,4.1,8.,"ac4937"+Tag.WOOD)
	for side: int in [-1,1]:
		_box(x+side*2.59,5.06,-11.,5.8,.33,8.76,"405461"+Tag.METAL,side*.41)
		_box(x+side*4.88,2.,-6.94,.28,4.19,.22,CREAM)
		_box(x+side*1.1,1.52,-6.97,2.12,3.18,.2,"723937"+Tag.WOOD)
		for slope in [-1,1]:_box(x+side*1.1,1.55,-6.83,.16,3.54,.1,CREAM,slope*.56)
	for i in 9:_box(x,4.12+i*.22,-7.,9.68-i*1.12,.23,.24,"ac4937"+Tag.WOOD)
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
		_box(.81,-.14,side*.12,.024,.065,.075,"374953")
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

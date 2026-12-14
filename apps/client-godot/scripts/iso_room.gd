extends "res://scripts/preview_surface.gd"
## Shared orthographic restaurant. In a live shift the snapshot owns every position.
signal camera_changed
# Floor only. The creator's 150% heads, outfits and bone attachments stay
# in their native proportions. Walkers of every kind share one stride scale.
const ACTOR_SCALE:=.91*.85
const OPENINGS:=["door","service-door","arch"]
const WALL_HEIGHT:=2.65
const MODEL_ROOT := "res://runtime3d/data/"
const LIBRARY := "res://runtime3d/library.gd"
const BusTub=preload("res://scripts/bus_tub.gd")
const Facilities=preload("res://scripts/restroom.gd")
var washroom:=Facilities.new()
var breaks:=preload("res://scripts/break_areas.gd").new()
var grill:=preload("res://scripts/world_grill.gd").new()
const GuestView=preload("res://scripts/guest_view.gd")
const Walk=preload("res://scripts/movement.gd")
var library
var renderer
var wardrobe
var gear
var appearance
var room := Node3D.new()
var dressing := Node3D.new()
var lens := Camera3D.new()
var viewport_3d := SubViewport.new()
var ids: Dictionary = {}
var walls: Array = []
var passages: Array = []
var cutaway:=StandardMaterial3D.new()
var lot:=Node3D.new()
var scenery:=preload("res://scripts/scenery.gd").new()
var zoom_limit:=1.65
var playable:=false
var parked:={}
var mounts:={}
var supply_index:={}
var site_width:=0.
var site_depth:=0.
var street:=0.
var outside:={}
var obstacles:={}
var supply_goods:={}
var frontage_hash:=-1
var placed: Dictionary = {}
var actors: Dictionary = {}
var guest_view
var diners:=preload("res://scripts/live_diners.gd").new()
var chatter:=preload("res://scripts/table_chatter.gd").new()
var foley:=preload("res://scripts/room_foley.gd").new()
var interiors:=preload("res://scripts/room_interiors.gd").new()
var coworkers:=preload("res://scripts/live_coworkers.gd").new()
var alerts: Dictionary = {}
var events:=preload("res://scripts/floor_events.gd").new()
var serving_trays:=preload("res://scripts/carried_tray.gd").new()
var map_hash: int = -1
var angle := PI*.25
var zoom := 1.0
var pan := Vector3.ZERO
var focus := Vector3.ZERO
var map_size := Vector2.ZERO
var elapsed := 0.0
var is_panning := false
var sunlight: DirectionalLight3D
var overhead: Array[OmniLight3D] = []
var overview_background: Color
var eye_view:=false

func _update_eye_fixtures() -> void:
	if is_instance_valid(interiors.high):interiors.high.visible=eye_view
	for span in walls:
		var wall:Node3D=span[0]
		if eye_view:wall.visible=true
		if wall.has_meta("cut_height"):
			wall.scale.y=float(wall.get_meta("cut_height"))*(WALL_HEIGHT/.98 if eye_view else 1.)

func eye_level(on:bool) -> void:
	if eye_view==on:return
	eye_view=on
	_update_eye_fixtures()
	if on:
		overview_background=lens.environment.background_color
		lens.environment.background_color=Color("b5dfed")
		# The skyline may have been hidden for the last overhead angle.
		scenery.view(Vector3.BACK)
	else:
		lens.environment.background_color=overview_background

static func available() -> bool:
	return FileAccess.file_exists(MODEL_ROOT+"catalog.json") and ResourceLoader.exists(LIBRARY) and ResourceLoader.exists("res://runtime3d/wardrobe.gd") and FileAccess.file_exists(MODEL_ROOT+"wear-person.bin")

func refresh_quality() -> void:
	super.refresh_quality()
	if is_instance_valid(surface):Video.configure_room(surface)

func _ready() -> void:
	cutaway.vertex_color_use_as_albedo=true
	cutaway.albedo_color=Color(1,1,1,.18)
	cutaway.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	viewport_3d.own_world_3d=true
	viewport_3d.audio_listener_enable_3d=true
	mount(viewport_3d)
	viewport_3d.add_child(room)
	room.add_child(dressing)
	room.add_child(lot)
	room.add_child(scenery)
	room.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	lens.near=.05
	lens.far=140
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#102e2b")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#f6f9ff")
	env.ambient_light_energy=.54
	lens.environment=env
	for i in 2:
		var sun:=DirectionalLight3D.new()
		sun.rotation_degrees=Vector3(-54,-28,0) if i==0 else Vector3(-32,134,0)
		sun.light_energy=.16 if i==0 else .15
		sun.light_color=Color("#ffefdc") if i==0 else Color("#dce9ff")
		sun.shadow_enabled=i==0
		if i==0:sunlight=sun
		sun.directional_shadow_max_distance=76
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
		room.add_child(sun)
	add_to_group("room_lights")
	refresh_lighting()
	library=load(LIBRARY).new(MODEL_ROOT)
	wardrobe=load("res://runtime3d/wardrobe.gd")
	appearance=load("res://runtime3d/appearance.gd")
	gear=load("res://runtime3d/outfit_gear.gd").new(library)
	renderer=load("res://runtime3d/look_render.gd").new()
	room.add_child(renderer)
	renderer.shaders()
	renderer.strokes.set_shader_parameter("enabled",true)
	for m in library.data.models:
		if m.key==m.code:ids[m.id]=m.key
	resized.connect(refresh_camera)

func refresh_lighting() -> void:
	if library:library.refresh_surfaces()
	var quality := int(Video.values.get("sun",2))
	sunlight.shadow_enabled = quality > 0
	sunlight.shadow_bias = .045
	sunlight.shadow_normal_bias = .6
	var lights := int(Video.values.get("lamps",2))
	# In Compatibility, shadow-casting lights accumulate in additive passes.
	# Reserve headroom for those passes instead of washing out light surfaces.
	lens.environment.ambient_light_energy = .61 - (.14 if quality>0 else 0.) - (.07 if lights==2 else 0.)
	viewport_3d.positional_shadow_atlas_size = 2048 if lights == 2 else 0
	for lamp in overhead:
		lamp.visible = lights > 0
		lamp.shadow_enabled = lights == 2

func place_lights(layout: Dictionary) -> void:
	for lamp in overhead:lamp.free()
	overhead.clear()
	var centers: Array[Vector3] = []
	for obj in layout.objects:
		if obj.definitionId in ["pendant-light","pendants"] and centers.size()<4:
			centers.append(placed[obj.id].position)
	if centers.is_empty():
		centers.append(Vector3(map_size.x*.35,0,map_size.y*.54))
		if map_size.x > 6.0:centers.append(Vector3(map_size.x*.73,0,map_size.y*.46))
	for spot in centers:
		var light := OmniLight3D.new()
		light.position = spot + Vector3.UP*2.29
		light.omni_range = 4.8
		light.omni_attenuation = 1.3
		light.light_energy = .064/sqrt(float(centers.size()))
		light.light_color = Color("ffdda7")
		light.shadow_bias = .05
		light.shadow_normal_bias = .6
		room.add_child(light)
		overhead.append(light)
	refresh_lighting()

func place(parent: Node3D, key: String, point: Vector3, yaw:=0.0) -> Node3D:
	var model: Node3D=library.instantiate(key)
	parent.add_child(model)
	model.position=point
	model.rotation.y=yaw
	return model

func place_walls(edges: Array) -> void:
	# Work in quarter-metres so opposite edge labels share a centre. The
	# server's half-metre cells mark traversable centre lines, not jambs.
	var spans:={}
	for edge in edges:
		if edge.get("walkIn"):continue
		var normal: Vector3={"north":Vector3.FORWARD,"south":Vector3.BACK,"west":Vector3.LEFT,"east":Vector3.RIGHT}[edge.edge]
		var at:=Vector2i(2*edge.x+1+normal.x,2*edge.y+1+normal.z)
		var key: String=ids.get("wall-"+str(edge.wallStyleId)+"-"+str(edge.openingType),"")
		if key.is_empty():continue
		spans[at]={"key":key,"normal":normal,"open":edge.openingType in OPENINGS,
			"axis":Vector2i(2,0) if normal.x==0. else Vector2i(0,2)}
	# An isolated door needs space on both sides of its centre for shoulders.
	# Recess neighbouring panels by exactly what the frame takes. Merge
	# consecutive passage cells so there is never a post in the walking path.
	for at: Vector2i in spans:
		var span: Dictionary=spans[at]
		var step: Vector2i=span.axis
		if span.open and spans.get(at-step,{}).get("open",false):continue
		var end:=at
		while span.open and spans.get(end+step,{}).get("open",false):end+=step
		var first:=_edge_offset(spans,at,-step)
		var last:=_edge_offset(spans,end,step)
		var middle:=Vector2(at+end)*.125+Vector2(step)*.25*(last-first)
		var normal: Vector3=span.normal
		var wall:=place(dressing,span.key,Vector3(middle.x,0,middle.y),atan2(-normal.x,-normal.z))
		var inner:=middle.x>.01 and middle.x<map_size.x-.01 and middle.y>.01 and middle.y<map_size.y-.01
		var width:=.5+Vector2(end-at).length()*.25+first+last
		# Only cut down opaque dividers. The actual service lintel has to
		# clear hair, and kitchen staff must remain visible across the wall.
		var height:=.98 if inner and not span.open else WALL_HEIGHT
		wall.scale=Vector3(width/.5,height/float(library.index[span.key].max[2]),1.)
		if height<WALL_HEIGHT:wall.set_meta("cut_height",wall.scale.y)
		walls.append([wall,normal,inner])
		if inner and span.open:
			passages.append({"at":wall.position,"normal":normal,"across":wall.basis.x.normalized(),
				"half":width*.5,"meshes":wall.find_children("*","MeshInstance3D",true,false),"faded":false})

# A full-height header can hide a cook several steps behind the pass. Only
# fade a frame when the ray from a crew member's head intersects it.
func _see_through() -> void:
	if passages.is_empty():return
	var team: Array=actors.values()+coworkers.crew.values()
	var back:=lens.basis.z
	for frame in passages:
		var dot: float=frame.normal.dot(back)
		var blocked:=false
		if absf(dot)>.01 and not eye_view:
			for worker in team:
				var delta: Vector3=worker.actor.to_global(Vector3.UP*1.7)-frame.at
				var depth: float=-delta.dot(frame.normal)/dot
				if depth<=0.:continue
				var strike:=delta+back*depth
				var x:=absf(strike.dot(frame.across))
				if x<frame.half+.08 and strike.y<WALL_HEIGHT+.12 and (strike.y>2.04 or x>frame.half*.71-.08):
					blocked=true
					break
		if blocked==frame.faded:continue
		for mesh in frame.meshes:mesh.material_override=cutaway if blocked else null
		frame.faded=blocked

func _edge_offset(spans: Dictionary,at: Vector2i,step: Vector2i) -> float:
	var opening: bool=spans[at].open
	if not spans.has(at+step):
		if not opening:return 0.
		var next:=at+step
		if next.x<0 or next.y<0 or next.x>map_size.x*4 or next.y>map_size.y*4:return 0.
	elif opening==spans[at+step].open:return 0.
	# Leave a narrow pier if two frames share one panel.
	var beyond:=at+step*2 if opening else at-step
	var offset:=.2 if spans.get(beyond,{}).get("open",false) else .3
	return offset if opening else -offset

func stage(layout: Dictionary) -> void:
	if layout.is_empty():return
	var signature:=hash([layout.width,layout.height,layout.cells,layout.walls,layout.objects,layout.get("restroom"),layout.get("janitorDock"),layout.get("walkIn"),layout.get("dumpster")])
	if signature==map_hash:return
	map_hash=signature
	walls.clear()
	passages.clear()
	placed.clear()
	for old in dressing.get_children():old.free()
	map_size=Vector2(layout.width,layout.height)*.5
	focus=Vector3(map_size.x*.5,1.27,map_size.y*.5)
	if map_size==Vector2.ZERO:return
	var base:=MeshInstance3D.new()
	var box:=BoxMesh.new()
	box.size=Vector3(map_size.x+.035,.158,map_size.y+.035)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("#ad814a")
	box.material=mat
	base.mesh=box
	dressing.add_child(base)
	base.position=Vector3(focus.x,-.119,focus.z)
	for c in layout.cells:
		place(dressing,ids.get(c.surfaceId,"B001"),Vector3(c.x+.5,0,c.y+.5)*.5)
	place_walls(layout.walls)
	for obj in layout.objects:
		var code: String=ids.get(obj.definitionId,"")
		if code.is_empty():continue
		var key:=code+("-alt" if obj.get("variant","")=="alternate" else "")
		var footprint: Array=library.index[key].footprint
		var size_cells:=Vector2(footprint[0],footprint[1])
		if int(obj.rotation)%180==90:size_cells=Vector2(size_cells.y,size_cells.x)
		var center:=Vector3(obj.x+size_cells.x*.5,0,obj.y+size_cells.y*.5)*.5
		var model:=place(dressing,key,center,-deg_to_rad(obj.rotation))
		model.set_meta("model_key",key)
		placed[obj.id]=model
		if obj.has("tabletop"):
			var socket: Dictionary=obj.tabletop
			if socket.sku and supply_index.has(socket.sku):
				var part:=mounted_art(model,socket.sku,Vector3.UP*float(socket.height))
				part.name="Tabletop"
		if not playable and obj.get("state","operational") not in ["placed","operational"]:badge(model,"Repair",library.index[key].max[2]+.21,Color("#ffcc6e"))
	washroom.place(self,layout)
	breaks.place(self,layout)
	if playable:
		interiors.build(self,layout)
		_update_eye_fixtures()
	place_lights(layout)
	refresh_camera()

func refresh_camera() -> void:
	if not is_inside_tree() or (map_size==Vector2.ZERO and site_width==0.):return
	if eye_view:
		# The player's eye or the guest's chair owns this lens, even on resize.
		if is_instance_valid(guest_view):guest_view.camera()
		return
	var w:=maxf(size.x,1)
	var h:=maxf(size.y,1)
	var width:=absf(cos(angle))*maxf(map_size.x,site_width)+absf(sin(angle))*(map_size.y+lot_depth())
	var depth:=absf(sin(angle))*maxf(map_size.x,site_width)+absf(cos(angle))*(map_size.y+lot_depth())
	var fitted:=maxf(width+1.25,(depth*.5+3.24)*w/h)
	var back:=Vector3(sin(angle)*cos(PI/6),.5,cos(angle)*cos(PI/6))
	var center:=focus
	if site_width>0 and site_depth>0:
		# At the far stop the restaurant spans about 30% of the limiting
		# screen dimension. Frame the lot instead while it is still vacant.
		var projected:=absf(cos(angle))*map_size.x+absf(sin(angle))*map_size.y
		var high:=(.5*(absf(sin(angle))*map_size.x+absf(cos(angle))*map_size.y)+2.6)*w/h
		var subject:=maxf(projected,high) if map_size!=Vector2.ZERO else fitted
		if playable and map_size!=Vector2.ZERO:
			fitted=subject/.81
			var interior:=Vector3(map_size.x*.5,focus.y,map_size.y*.5)
			center=interior.lerp(focus,smoothstep(1.,.81/.30,zoom))
		zoom_limit=clampf(subject/(fitted*.30),1.55,3.34)
		zoom=minf(zoom,zoom_limit)
		pan.x=clampf(pan.x,-center.x,site_width-center.x)
		pan.z=clampf(pan.z,-center.z,site_depth-center.z)
		scenery.view(back)
	lens.size=fitted*zoom
	var distance:=maxf(55.,lens.size*h/w+24.)
	lens.far=maxf(140.,distance*2.1)
	lens.position=center+pan+back*distance
	lens.look_at(center+pan,Vector3.UP)
	# Keep short screen-space shadows aligned with the sun during rotation.
	renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*sunlight.basis.z)
	for segment in walls:segment[0].visible=segment[2] or segment[1].dot(back)<.01
	camera_changed.emit()

func grid_to_screen(point: Vector2, elevation: float) -> Vector2:
	# A grid cell spans half a metre in the furnished room.
	return project_to_floor(Vector3(point.x * .5, elevation, point.y * .5))

func project_to_floor(point: Vector3) -> Vector2:
	var pixel := lens.unproject_position(point)
	return pixel * size / Vector2(viewport_3d.size).max(Vector2.ONE)

func on_floor(pixel: Vector2) -> Vector3:
	pixel *= Vector2(viewport_3d.size) / size.max(Vector2.ONE)
	var origin:=lens.project_ray_origin(pixel)
	var dir:=lens.project_ray_normal(pixel)
	return origin-dir*origin.y/dir.y

func camera_input(event: InputEvent) -> bool:
	if eye_view:return false
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_MIDDLE:
			is_panning=event.pressed
			return true
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var old:=on_floor(event.position)
			zoom=clampf(zoom*(.87 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.15),.24,zoom_limit)
			refresh_camera()
			pan+=old-on_floor(event.position)
			refresh_camera()
			return true
	if event is InputEventMouseMotion and is_panning and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		pan+=on_floor(event.position-event.relative)-on_floor(event.position)
		refresh_camera()
		return true
	return false

func key_input(code: int) -> void:
	if eye_view:return
	if code==KEY_Q:angle-=PI/2
	elif code==KEY_E:angle+=PI/2
	elif code==KEY_HOME:
		pan=Vector3.ZERO
		angle=PI/4
		zoom=1
	else:return
	refresh_camera()

func badge(parent: Node3D, text: String, height: float, color: Color) -> Label3D:
	var tag:=Label3D.new()
	tag.text=text
	tag.position.y=height
	tag.pixel_size=.0036
	tag.font_size=41
	tag.outline_size=13
	tag.modulate=color
	tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test=true
	parent.add_child(tag)
	return tag

func staff(p: Dictionary, kit: Array) -> Node3D:
	var actor=wardrobe.new()
	room.add_child(actor)
	actor.position=Vector3(p.x,0,p.y)*.5
	actor.scale=Vector3.ONE*ACTOR_SCALE
	actor.setup(renderer.load_art)
	var data: Dictionary=appearance.account(p)
	gear.prepare(data,kit)
	actor.equip(wardrobe.outfit(data))
	actor.style(data)
	gear.fit(actor,kit)
	actor.pose(0,0.)
	renderer.contours.clear()
	var epic:=false
	var legendary:=false
	for item in kit:
		if not gear.editions.has(item):continue
		if gear.editions[item].set:epic=true
		else:legendary=true
	var mark:=("★ " if legendary else "")+("◆ " if epic else "")
	var tint:=Color("#ffb658") if legendary else Color("#e5baff") if epic else Color("#fff4ca")
	badge(actor,mark+str(p.name),2.04,tint)
	return actor

func lot_block(span: Vector3,origin: Vector3,tone: Color) -> void:
	var piece:=MeshInstance3D.new()
	var box:=BoxMesh.new()
	box.size=span
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=tone
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material=mat
	piece.mesh=box
	piece.position=origin
	lot.add_child(piece)

func mounted_art(parent: Node3D,sku: String,origin: Vector3,turn:=false) -> Node3D:
	var entry: Dictionary=supply_index[sku]
	var model: Node3D=renderer.load_art(MODEL_ROOT+"supply-"+entry.code+".bin",0)
	parent.add_child(model)
	for n in 6:
		if n!=entry.index:model.get_node("V"+str(n)).free()
	model.position=origin
	if turn:model.rotation.y=PI*.5
	return model

func load_supplies() -> void:
	if supply_index.is_empty():
		var cfg: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(MODEL_ROOT+"supply.json"))
		for item in cfg.items:
			supply_goods[item.code]=item
			for v in item.variants.size():
				supply_index[item.variants[v].key]={"code":item.code,"index":v,"size":item.variants[v].size,"recipe":item.recipe}

func set_frontage(items: Dictionary,bays: Array,props: Array,site: Dictionary) -> void:
	var signature:=hash([map_size,items,bays,props,site])
	site_width=float(site.get("width",map_size.x*2))*.5
	site_depth=float(site.get("height",map_size.y*2))*.5
	street=float(site.get("street",map_size.y))
	focus.x=maxf(map_size.x,site_width)*.5
	if signature==frontage_hash:
		focus.z=(map_size.y+lot_depth())*.5
		return
	frontage_hash=signature
	scenery.rebuild(self,site,Vector2(site_width,site_depth))
	for previous in lot.get_children():previous.free()
	parked.clear()
	mounts.clear()
	outside.clear()
	obstacles.clear()
	if not bays.is_empty():
		lot_block(Vector3(site_width,.15,site_depth),Vector3(site_width*.5,-.112,site_depth*.5),Color("897864"))
		for ob in site.get("obstacles",[]):
			var obstacle: Node3D=renderer.load_art(MODEL_ROOT+"land-"+ob.kind+".bin",0)
			lot.add_child(obstacle)
			obstacle.get_node("V"+str(int(ob.x*2+ob.z*2)%2)).free()
			obstacle.position=Vector3(ob.x,-.028,ob.z)
			obstacles[ob.id]=obstacle
		for i in ceili(site_width):
			lot_block(Vector3(.018,.008,site_depth),Vector3(i,-.034,site_depth*.5),Color("746354"))
		for i in ceili(site_depth):
			lot_block(Vector3(site_width,.008,.018),Vector3(site_width*.5,-.034,i),Color("746354"))
		lot_block(Vector3(site_width,.08,.38),Vector3(site_width*.5,-.049,site_depth+.19),Color("ccbf9e"))
		if map_size.x>0:lot_block(Vector3(map_size.x,.09,.91),Vector3(map_size.x*.5,.017,map_size.y+.46),Color("b6b2a7"))
		for p in props:
			if not supply_index.has(p.sku):continue
			var prop:=mounted_art(lot,p.sku,Vector3(p.x,-.029,p.z))
			prop.rotation.y=-deg_to_rad(p.rotation)
			outside[p.id]=prop
		for bay in bays:
			var x:=float(bay.x)
			var z:=street
			var idx:=int(bay.index)
			var key:=str(idx)+"/"
			if not supply_index.has(bay.space):continue
			lot_block(Vector3(3.985,.07,8.6),Vector3(x,-.046,z+4.3),Color("59616a"))
			var marking:=mounted_art(lot,bay.space,Vector3(x,0,z+4.65),true)
			marking.scale=Vector3(1.40,.1,1.36)
			mounts[key+"space"]=marking
			if supply_index.has(bay.front):
				mounts[key+"front"]=mounted_art(lot,bay.front,Vector3(x,.01,z+bay.frontZ))
			if supply_index.has(bay.side):
				mounts[key+"side"]=mounted_art(lot,bay.side,Vector3(bay.sideX,.01,z+bay.frontZ),true)
			var occupant: String=bay.vehicle if bay.vehicle else "driver"+str(int(bay.index))
			var sku: String=items.get(occupant,"")
			if supply_index.has(sku):
				var front: float=z+bay.noseZ+supply_index[sku].size[0]*.5
				parked[occupant]=mounted_art(lot,sku,Vector3(x,.015,front),true)
		if map_size.x>0 and items.has("sign") and supply_index.has(items.sign):
			var sign_node:=mounted_art(lot,items.sign,Vector3(minf(map_size.x,site_width)*.5,.075,map_size.y+.46))
			if supply_index[items.sign].recipe in ["open","blade"]:
				sign_node.position.y+=1.38
				lot_block(Vector3(.06,1.40,.06),sign_node.position-Vector3(0,.69,.03),Color("41484f"))
			parked.sign=sign_node
		renderer.contours.clear()
	focus.z=(map_size.y+lot_depth())*.5
	refresh_camera()

func lot_depth() -> float:
	return maxf(0.,site_depth-map_size.y)

func update_snapshot(data: Dictionary,local_id:="") -> void:
	if data.get("layout",{}).is_empty():return
	# Only orient a new shift once. A queue at the usual north door would
	# otherwise be hidden behind a full-height wall throughout prep.
	var shift: Dictionary=data.get("shift",{})
	if playable and map_hash==-1 and (shift.get("prepUntil") or shift.get("openingQueue")):
		var edge: String=data.layout.get("entrance",{}).get("edge","north")
		if edge=="north" or edge=="west":angle=-PI*.75
	load_supplies()
	stage(data.layout)
	if playable:interiors.service(data)
	washroom.restock_state(data)
	set_frontage(data.get("restaurant",{}).get("frontage",{}),data.layout.get("parking",[]),data.layout.get("outside",[]),data.layout.get("lot",{}))
	diners.sync(self,data)
	events.sync(self,data)
	grill.sync(self,data)
	var seen: Dictionary={}
	var loads:={}
	var trays:=serving_trays.loads(data)
	for tub in data.get("busTubs",[]):loads[tub.workerId]=int(loads.get(tub.workerId,0))+int(tub.pieces)
	for p in data.get("presences",[]):
		var id: String=p.characterId
		seen[id]=true
		var kit: Array=p.get("equippedItemIds",[])
		var signature:=hash([p.get("creator"),p.get("accessories",[]),p.outfit,p.primaryColor,p.secondaryColor,p.name,kit,p.get("skinTone"),p.get("hairColor"),p.get("hairStyle")])
		if actors.has(id) and signature!=actors[id].signature:
			GuestView.unseat(self,actors[id])
			serving_trays.clear(actors[id])
			actors[id].actor.free()
			actors.erase(id)
		var point:=Vector3(p.x,0,p.y)*.5
		if not actors.has(id):
			actors[id]={"actor":staff(p,kit),"signature":signature,"goal":point,"path":[],"stride":0.0,"weight":0.,"coast":0.,"yaw":atan2(p.directionX,p.directionY)}
		BusTub.sync(self,actors[id],int(loads.get(id,0)))
		serving_trays.sync(self,actors[id],{} if loads.has(id) else trays.get(id,{}))
		Walk.track_player(actors[id],p,int(data.get("serverTime",0)),id==local_id)
		for hit in data.layout.get("impacts",[]):
			if hit.id==id:
				actors[id].stumble={"until":Time.get_ticks_msec()+int(hit.until-data.serverTime),"fall":hit.fall}
		if Vector2(p.directionX,p.directionY).length()>.05:
			actors[id].yaw=atan2(p.directionX,p.directionY)
	for id in actors.keys():
		if not seen.has(id):
			GuestView.unseat(self,actors[id])
			serving_trays.clear(actors[id])
			actors[id].actor.free()
			actors.erase(id)
	coworkers.sync(self,data)
	GuestView.seat_players(self,data)
	seen.clear()
	for incident in data.get("incidents",[]):
		# Spills have a footprint and an exact ticket hit area in floor_events.
		if "spill" in str(incident.type):continue
		var id: String=incident.id
		seen[id]=true
		if not alerts.has(id):
			var alert:=place(room,"P023",Vector3.ZERO)
			badge(alert,"!  "+str(incident.type).capitalize(),.46,Color("#ffcc6e")).name="IncidentLabel"
			alerts[id]=alert
		alerts[id].get_node("IncidentLabel").visible=data.get("floorHints",{}).get("incidents",false)
		alerts[id].position=Vector3(incident.x,.004,incident.y)*.5
	for id in alerts.keys():
		if not seen.has(id):
			alerts[id].free()
			alerts.erase(id)

func predict(worker: String,point: Vector2,direction: Vector2) -> void:
	if not actors.has(worker):return
	var entry: Dictionary=actors[worker]
	entry.goal=Vector3(point.x,0,point.y)*.5
	if direction.length()>.05:entry.yaw=atan2(direction.x,direction.y)

func _process(delta: float) -> void:
	if not is_visible_in_tree():return
	elapsed+=delta
	diners.animate(self,delta)
	if playable:chatter.update(self,delta)
	if is_instance_valid(guest_view):guest_view.hide_floor_markers()
	coworkers.animate(self,delta)
	for entry in actors.values():
		var actor=entry.actor
		if entry.has("seat"):
			if actor.visible:
				entry.seat.clock=elapsed
				diners._pose(entry.seat,1.,ACTOR_SCALE)
			continue
		var facing:=Walk.advance_walk(entry,delta)
		var moving:bool=entry.travelled>0.
		actor.rotation.y=lerp_angle(actor.rotation.y,facing,1.-exp(-delta*17.))
		entry.coast=.075 if moving else maxf(0.,entry.coast-delta)
		entry.weight=move_toward(entry.weight,1. if entry.coast>0. else 0.,delta*(8. if moving else 5.))
		entry.stride=fposmod(entry.stride+entry.travelled/(wardrobe.STRIDE*ACTOR_SCALE),1.0)
		actor.pose(1,entry.stride*TAU,smoothstep(0.,1.,entry.weight),sin(elapsed*2.6))
		if entry.has("tub"):BusTub.pose(entry,ACTOR_SCALE)
		elif entry.has("serving"):serving_trays.pose(self,entry)
		if entry.has("stumble"):_stumble(entry)
	washroom.animate(self,delta)
	breaks.animate(self,delta)
	grill.animate(delta)
	_see_through()

func _stumble(entry: Dictionary) -> void:
	var left:=float(entry.stumble.until-Time.get_ticks_msec())
	if left<=0.:
		entry.erase("stumble")
		return
	var fall:=bool(entry.stumble.fall)
	var duration:=2100. if fall else 800.
	var k:=smoothstep(0.,190.,duration-left)*smoothstep(0.,800. if fall else 420.,left)
	var actor=entry.actor
	# Let the knees take the fall and brace forward. Short checks just break stride.
	var bend:=k*(1.13 if fall else .42)
	var hip:Vector3=actor.rests.Pelvis.origin
	actor.rig.set_bone_pose_position(actor.bind.Pelvis[0],hip+Vector3(0.,-.85*(1.-cos(bend)),0.))
	actor.swing_joint("Pelvis",Basis.IDENTITY)
	actor.orient("Spine",Basis(Vector3.RIGHT,bend*.84))
	actor.orient("Head",Basis(Vector3.RIGHT,-bend*.32))
	for side in ["_R","_L"]:
		actor.orient("Thigh"+side,Basis(Vector3.RIGHT,-bend))
		actor.orient("Shin"+side,Basis(Vector3.RIGHT,bend))
		actor.orient("Foot"+side,Basis.IDENTITY)
		if not entry.has("tub") and not entry.has("serving"):
			actor.orient("UpperArm"+side,Basis(Vector3.RIGHT,-1.1*k))

extends SubViewportContainer
## Shared orthographic restaurant. In a live shift the snapshot owns every position.
const MODEL_ROOT := "res://runtime3d/data/"
const LIBRARY := "res://runtime3d/library.gd"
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
var lot:=Node3D.new()
var parked:={}
var frontage_hash:=-1
var placed: Dictionary = {}
var actors: Dictionary = {}
var alerts: Dictionary = {}
var map_hash: int = -1
var angle := PI*.25
var zoom := 1.0
var pan := Vector3.ZERO
var focus := Vector3.ZERO
var map_size := Vector2.ZERO
var elapsed := 0.0
var is_panning := false

static func available() -> bool:
	return FileAccess.file_exists(MODEL_ROOT+"catalog.json") and ResourceLoader.exists(LIBRARY) and ResourceLoader.exists("res://runtime3d/wardrobe.gd") and FileAccess.file_exists(MODEL_ROOT+"wear-person.bin")

func _ready() -> void:
	stretch=true
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	viewport_3d.own_world_3d=true
	viewport_3d.msaa_3d=Viewport.MSAA_2X
	viewport_3d.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport_3d)
	viewport_3d.add_child(room)
	room.add_child(dressing)
	room.add_child(lot)
	room.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	lens.near=.05
	lens.far=140
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#102e2b")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#fff8f7")
	env.ambient_light_energy=.61
	lens.environment=env
	for i in 2:
		var sun:=DirectionalLight3D.new()
		sun.rotation_degrees=Vector3(-54,-28,0) if i==0 else Vector3(-32,134,0)
		sun.light_energy=.36 if i==0 else .21
		sun.light_color=Color("#ffefdc") if i==0 else Color("#dce9ff")
		sun.shadow_enabled=i==0
		sun.directional_shadow_max_distance=100
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
		room.add_child(sun)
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

func place(parent: Node3D, key: String, point: Vector3, yaw:=0.0) -> Node3D:
	var model: Node3D=library.instantiate(key)
	parent.add_child(model)
	model.position=point
	model.rotation.y=yaw
	return model

func stage(layout: Dictionary) -> void:
	if layout.is_empty():return
	var signature:=hash([layout.width,layout.height,layout.cells,layout.walls,layout.objects])
	if signature==map_hash:return
	map_hash=signature
	walls.clear()
	placed.clear()
	for old in dressing.get_children():old.free()
	map_size=Vector2(layout.width,layout.height)*.5
	focus=Vector3(map_size.x*.5,1.27,map_size.y*.5)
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
	for w in layout.walls:
		var normal: Vector3={"north":Vector3.FORWARD,"south":Vector3.BACK,"west":Vector3.LEFT,"east":Vector3.RIGHT}[w.edge]
		var pos:=Vector3(w.x+.5,0,w.y+.5)*.5+normal*.25
		var key: String=ids.get("wall-"+str(w.wallStyleId)+"-"+str(w.openingType),"")
		if key.is_empty():continue
		var wall:=place(dressing,key,pos,atan2(-normal.x,-normal.z))
		walls.append([wall,normal])
	for obj in layout.objects:
		var code: String=ids.get(obj.definitionId,"")
		if code.is_empty():continue
		var key:=code+("-alt" if obj.get("variant","")=="alternate" else "")
		var footprint: Array=library.index[key].footprint
		var size_cells:=Vector2(footprint[0],footprint[1])
		if int(obj.rotation)%180==90:size_cells=Vector2(size_cells.y,size_cells.x)
		var center:=Vector3(obj.x+size_cells.x*.5,0,obj.y+size_cells.y*.5)*.5
		var model:=place(dressing,key,center,-deg_to_rad(obj.rotation))
		placed[obj.id]=model
		if obj.get("state","operational")!="operational":badge(model,"Repair",library.index[key].max[2]+.21,Color("#ffcc6e"))
	refresh_camera()

func refresh_camera() -> void:
	if not is_inside_tree() or map_size==Vector2.ZERO:return
	var w:=maxf(size.x,1)
	var h:=maxf(size.y,1)
	var width:=absf(cos(angle))*map_size.x+absf(sin(angle))*(map_size.y+lot_depth())
	var depth:=absf(sin(angle))*map_size.x+absf(cos(angle))*(map_size.y+lot_depth())
	lens.size=maxf(width+1.25,(depth*.5+3.24)*w/h)*zoom
	var back:=Vector3(sin(angle)*cos(PI/6),.5,cos(angle)*cos(PI/6))
	lens.position=focus+pan+back*55
	lens.look_at(focus+pan,Vector3.UP)
	for segment in walls:segment[0].visible=segment[1].dot(back)<.01

func on_floor(pixel: Vector2) -> Vector3:
	var origin:=lens.project_ray_origin(pixel)
	var dir:=lens.project_ray_normal(pixel)
	return origin-dir*origin.y/dir.y

func camera_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_MIDDLE:
			is_panning=event.pressed
			return true
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var old:=on_floor(event.position)
			zoom=clampf(zoom*(.87 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.15),.24,1.65)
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
	actor.setup(renderer.load_art)
	var data: Dictionary=appearance.account(p)
	gear.prepare(data,kit)
	actor.equip(wardrobe.outfit(data))
	actor.style(data)
	gear.fit(actor,kit)
	actor.pose(0,0.)
	renderer.contours.clear()
	badge(actor,str(p.name),2.04,Color("#fff4ca"))
	return actor

func set_frontage(items: Dictionary) -> void:
	var signature:=hash([map_size,items])
	if signature==frontage_hash:return
	frontage_hash=signature
	for previous in lot.get_children():previous.free()
	parked.clear()
	if not items.is_empty():
		var cfg: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(MODEL_ROOT+"supply.json"))
		var pad:=MeshInstance3D.new()
		var asphalt:=BoxMesh.new()
		asphalt.size=Vector3(map_size.x,.1,3.55)
		var tarmac:=StandardMaterial3D.new()
		tarmac.albedo_color=Color("59616a")
		asphalt.material=tarmac
		pad.mesh=asphalt
		pad.position=Vector3(map_size.x*.5,-.056,map_size.y+1.78)
		lot.add_child(pad)
		for i in [0.,.55,1.]:
			var stripe:=MeshInstance3D.new()
			var paint:=BoxMesh.new()
			paint.size=Vector3(.065,.014,3.41)
			stripe.mesh=paint
			stripe.position=Vector3(map_size.x*i,-.004,map_size.y+1.78)
			lot.add_child(stripe)
		for item in cfg.items:
			for v in item.variants.size():
				var slot: Variant=items.find_key(item.variants[v].key)
				if slot==null:continue
				var model: Node3D=renderer.load_art(MODEL_ROOT+"supply-"+item.code+".bin",0)
				lot.add_child(model)
				for n in 6:
					if n!=v:model.get_node("V"+str(n)).free()
				model.position=Vector3(map_size.x*(.275 if slot=="fleet" else .775),0,map_size.y+1.86)
				if slot=="sign":
					model.position=Vector3(map_size.x*.56,0,map_size.y+.32)
					if item.recipe in ["open","blade"]:
						model.position.y=1.38
						var support:=MeshInstance3D.new()
						var pole:=BoxMesh.new()
						pole.size=Vector3(.06,1.46,.06)
						support.mesh=pole
						support.position=Vector3(0,-.67,-.03)
						model.add_child(support)
				parked[slot]=model
		renderer.contours.clear()
	focus.z=(map_size.y+lot_depth())*.5
	refresh_camera()

func lot_depth() -> float:
	return 3.55 if lot.get_child_count() else 0.

func update_snapshot(data: Dictionary) -> void:
	if data.get("layout",{}).is_empty():return
	stage(data.layout)
	set_frontage(data.get("restaurant",{}).get("frontage",{}))
	var seen: Dictionary={}
	for p in data.get("presences",[]):
		var id: String=p.characterId
		seen[id]=true
		var kit: Array=p.get("equippedItemIds",[])
		var signature:=hash([p.get("creator"),p.outfit,p.primaryColor,p.secondaryColor,p.name,kit,p.get("skinTone"),p.get("hairColor"),p.get("hairStyle")])
		if actors.has(id) and signature!=actors[id].signature:
			actors[id].actor.free()
			actors.erase(id)
		var point:=Vector3(p.x,0,p.y)*.5
		if not actors.has(id):
			actors[id]={"actor":staff(p,kit),"signature":signature,"goal":point,"stride":0.0,"weight":0.,"coast":0.,"yaw":atan2(p.directionX,p.directionY)}
		actors[id].goal=point
		if Vector2(p.directionX,p.directionY).length()>.05:
			actors[id].yaw=atan2(p.directionX,p.directionY)
	for id in actors.keys():
		if not seen.has(id):
			actors[id].actor.free()
			actors.erase(id)
	seen.clear()
	for incident in data.get("incidents",[]):
		var id: String=incident.id
		seen[id]=true
		if not alerts.has(id):
			var alert:=place(room,"P024" if "spill" in str(incident.type) else "P023",Vector3.ZERO)
			badge(alert,"!  "+str(incident.type).capitalize(),.46,Color("#ffcc6e"))
			alerts[id]=alert
		alerts[id].position=Vector3(incident.x,.004,incident.y)*.5
	for id in alerts.keys():
		if not seen.has(id):
			alerts[id].free()
			alerts.erase(id)

func _process(delta: float) -> void:
	if not is_visible_in_tree():return
	elapsed+=delta
	for entry in actors.values():
		var actor=entry.actor
		var dist: float=actor.position.distance_to(entry.goal)
		var moving:=dist>.002
		actor.rotation.y=lerp_angle(actor.rotation.y,entry.yaw,1.-exp(-delta*17.))
		entry.coast=.075 if moving else maxf(0.,entry.coast-delta)
		entry.weight=move_toward(entry.weight,1. if entry.coast>0. else 0.,delta*(8. if moving else 5.))
		if moving:
			var next: Vector3=actor.position.move_toward(entry.goal,maxf(1.,dist*4.5)*delta)
			entry.stride=fposmod(entry.stride+next.distance_to(actor.position)/wardrobe.STRIDE,1.0)
			actor.position=next
		else:actor.position=entry.goal
		actor.pose(1,entry.stride*TAU,smoothstep(0.,1.,entry.weight),sin(elapsed*2.6))

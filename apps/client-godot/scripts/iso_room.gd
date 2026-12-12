extends SubViewportContainer
## Shared orthographic restaurant. In a live shift the snapshot owns every position.
const MODEL_ROOT := "res://runtime3d/data/"
const LIBRARY := "res://runtime3d/library.gd"
var library
var room := Node3D.new()
var dressing := Node3D.new()
var lens := Camera3D.new()
var viewport_3d := SubViewport.new()
var ids: Dictionary = {}
var walls: Array = []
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
	return FileAccess.file_exists(MODEL_ROOT+"catalog.json") and ResourceLoader.exists(LIBRARY)

func _ready() -> void:
	stretch=true
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	viewport_3d.own_world_3d=true
	viewport_3d.msaa_3d=Viewport.MSAA_2X
	viewport_3d.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport_3d)
	viewport_3d.add_child(room)
	room.add_child(dressing)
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
	var width:=absf(cos(angle))*map_size.x+absf(sin(angle))*map_size.y
	var depth:=absf(sin(angle))*map_size.x+absf(cos(angle))*map_size.y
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
	var style:=str(p.get("outfit","classic"))
	var look:=absi(str(p.characterId).hash())%4
	var code: String=ids.get(style+"-"+str(look),"C%03d"%(1+look))
	var actor:=place(room,code,Vector3(p.x,0,p.y)*.5)
	library.dye(actor,Color.from_string(str(p.primaryColor),Color("#27776d")),Color.from_string(str(p.secondaryColor),Color("#f6c363")))
	for item_id in kit:
		var key: String=ids.get(item_id,"")
		if not key.is_empty() and library.index[key].get("wearable",false) and not library.index[key].get("stationTool",false):
			library.attach(actor,key)
	badge(actor,str(p.name),1.88,Color("#fff4ca"))
	return actor

func update_snapshot(data: Dictionary) -> void:
	if data.get("layout",{}).is_empty():return
	stage(data.layout)
	var seen: Dictionary={}
	for p in data.get("presences",[]):
		var id: String=p.characterId
		seen[id]=true
		var kit: Array=p.get("equippedItemIds",[])
		var signature:=hash([p.outfit,p.primaryColor,p.secondaryColor,p.name,kit])
		if actors.has(id) and signature!=actors[id].signature:
			actors[id].actor.free()
			actors.erase(id)
		var point:=Vector3(p.x,0,p.y)*.5
		if not actors.has(id):
			actors[id]={"actor":staff(p,kit),"signature":signature,"goal":point,"stride":0.0}
		actors[id].goal=point
		if Vector2(p.directionX,p.directionY).length()>.05:
			actors[id].actor.rotation.y=atan2(p.directionX,p.directionY)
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
		var actor: Node3D=entry.actor
		var dist:=actor.position.distance_to(entry.goal)
		if dist>.002:
			var next:=actor.position.move_toward(entry.goal,maxf(1.7,dist*8)*delta)
			entry.stride=fposmod(entry.stride+next.distance_to(actor.position)/.916,1.0)
			actor.position=next
			library.sample(actor,"Walk",entry.stride)
		else:
			actor.position=entry.goal
			library.sample(actor,"Idle",fposmod(elapsed,2.0))

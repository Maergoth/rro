extends RefCounted
## The studio uses the same half-metre movement grid as service. The lot
## extends the grid so the camera can also reach the patio and parking.
const Walk=preload("res://scripts/movement.gd")
const Room=preload("res://scripts/iso_room.gd")
const REACH:=5.5
const EDGES:=["north","east","south","west"]
const NORMALS:=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
var iso:Room
var motion:=Walk.new()
var walls:Array[AABB]=[]
var targets:Array[Dictionary]=[]
var ceiling:MeshInstance3D
var yaw:=0.
var pitch:=-.48
var remainder:=0.
var looking:=false
var aim_issue:=""
var hidden:Node3D

func capture(on:bool) -> void:
	if looking==on:return
	if on:
		var focus:=iso.get_viewport().gui_get_focus_owner()
		if focus:focus.release_focus()
		if DisplayServer.get_name()!="headless":
			var window:=iso.get_window()
			var area:=Rect2i(DisplayServer.screen_get_position(window.current_screen),DisplayServer.screen_get_size(window.current_screen))
			if not window.has_focus() or not area.has_point(window.position+window.size/2):return
	looking=on
	if DisplayServer.get_name()=="headless":return
	if on:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	elif Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func perspective(site,first:bool) -> void:
	iso=site.iso
	iso.eye_level(first)
	var lens:=iso.lens
	if first:
		lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		lens.keep_aspect=Camera3D.KEEP_HEIGHT
		lens.near=.035
		lens.fov=73.
		rebuild(site)
		capture(true)
	else:
		capture(false)
		if ceiling:ceiling.hide()
		lens.projection=Camera3D.PROJECTION_ORTHOGONAL
		lens.keep_aspect=Camera3D.KEEP_WIDTH
		lens.near=.05
		site.frame()

func _block(area:Rect2) -> void:
	var box:=area.grow(.33)
	motion.map.boxes.append([box.position.x,box.position.y,box.end.x,box.end.y])

func _piece(area:Rect2,height:float,entry:Dictionary,slot:String,sku:String) -> void:
	_block(area)
	var box:=AABB(Vector3(area.position.x*.5,0,area.position.y*.5),Vector3(area.size.x*.5,maxf(height,.16),area.size.y*.5))
	targets.append({"box":box,"slot":slot,"sku":sku,"ref":entry.id,"entry":entry})

func rebuild(site) -> void:
	var plan:Dictionary=site.plan
	var extent:=Vector2i(plan.lot.width,plan.lot.height)
	var bounds:=Rect2i(Vector2i.ZERO,extent)
	var cells:=PackedInt32Array()
	cells.resize(bounds.get_area())
	walls.clear()
	targets.clear()
	for tile in plan.cells:
		if not tile.get("walkable",true):cells[int(tile.x)+int(tile.y)*extent.x]|=16
	for wall in plan.walls:
		if wall.openingType in Room.OPENINGS:continue
		var side:=EDGES.find(wall.edge)
		var a:=Vector2i(wall.x,wall.y)
		var b:Vector2i=a+NORMALS[side]
		cells[a.x+a.y*extent.x]|=1<<side
		if bounds.has_point(b):cells[b.x+b.y*extent.x]|=1<<((side+2)%4)
		var corner:=a.max(b)
		var span:=Vector3(.5,Room.WALL_HEIGHT,0) if side%2==0 else Vector3(0,Room.WALL_HEIGHT,.5)
		walls.append(AABB(Vector3(corner.x*.5,0,corner.y*.5),span).grow(.015))
	motion.map={"width":extent.x,"height":extent.y,"speed":4.8,"cells":cells,"boxes":[]}
	for obj in plan.objects:
		if not iso.placed.has(obj.id):continue
		var node:Node3D=iso.placed[obj.id]
		var size:Vector2=site.floor_span(obj.definitionId,int(obj.rotation),obj)
		var model:Dictionary=iso.library.index[node.get_meta("model_key")]
		_piece(Rect2(Vector2(obj.x,obj.y),size),float(model.max[2]),obj,"indoor",obj.definitionId)
	for obj in plan.outside:
		if not iso.outside.has(obj.id):continue
		var area:Rect2=site.outdoor_rect(obj)
		_piece(Rect2(area.position*2.,area.size*2.),iso.supply_index[obj.sku].size[2],obj,"outdoor",obj.sku)
	for ob in plan.lot.obstacles:
		_block(Rect2(Vector2(ob.x,ob.z)*2.-Vector2.ONE*ob.span,Vector2.ONE*ob.span*2.))
	for bay in plan.parking:
		if bay.space:_block(Rect2(bay.index*8.,iso.street*2.,8.,17.2))
	iso._update_eye_fixtures()
	if not ceiling:
		ceiling=MeshInstance3D.new()
		ceiling.mesh=BoxMesh.new()
		ceiling.material_override=iso.scenery.paving(Color("e3daca"))
		iso.room.add_child(ceiling)
	ceiling.visible=plan.width>0
	if ceiling.visible:
		ceiling.mesh.size=Vector3(iso.map_size.x,.06,iso.map_size.y)
		ceiling.position=Vector3(iso.map_size.x*.5,Room.WALL_HEIGHT+.03,iso.map_size.y*.5)
	if not open_space(motion.position):
		if not jump(plan,not plan.width):jump(plan,true)
	camera()

func open_space(point:Vector2) -> bool:
	if point.x<.35 or point.y<.35 or point.x>motion.map.width-.35 or point.y>motion.map.height-.35:return false
	if motion.cell(Vector2i(point.floor()))&16:return false
	for box in motion.map.boxes:
		if point.x>box[0] and point.y>box[1] and point.x<box[2] and point.y<box[3]:return false
	return true

func indoors() -> bool:
	return Rect2(Vector2.ZERO,iso.map_size*2.).has_point(motion.position)

# Some restaurants open onto the north edge of the parcel. Make both
# work areas reachable even if there is no walkable route around the shell.
func jump(plan:Dictionary,patio:bool) -> bool:
	var entrance:Dictionary=plan.get("entrance",{})
	var start:=Vector2(entrance.get("x",plan.width*.5),entrance.get("y",plan.height-.5))
	var centre:=Vector2(plan.width,plan.height)*.5
	if patio:
		centre=Vector2(plan.lot.width*.5,(plan.height+plan.lot.height)*.5)
		start=Vector2(centre.x,plan.lot.height-1.5)
	var best:=INF
	var chosen:=Vector2.ZERO
	for x in int(plan.lot.width if patio else plan.width):
		for y in int(plan.lot.height if patio else plan.height):
			if patio and x<plan.width and y<plan.height:continue
			var point:=Vector2(x+.5,y+.5)
			var distance:=start.distance_squared_to(point)
			if distance>=best or not open_space(point):continue
			best=distance
			chosen=point
	if best==INF:return false
	motion.position=chosen
	yaw=atan2(chosen.x-centre.x,chosen.y-centre.y)
	pitch=-.48
	camera()
	return true

func camera() -> void:
	iso.lens.position=Vector3(motion.position.x*.5,1.31,motion.position.y*.5)
	iso.lens.rotation=Vector3(pitch,yaw,0)
	iso.renderer.strokes.set_shader_parameter("key_direction",iso.lens.basis.inverse()*iso.sunlight.basis.z)

func look(delta:Vector2) -> void:
	yaw-=delta.x*.0026
	pitch=clampf(pitch-delta.y*.0026,-1.42,1.23)
	camera()

func advance(dt:float) -> bool:
	var direction:=Input.get_vector("move_left","move_right","move_up","move_down").rotated(-yaw)
	if direction.is_zero_approx():return false
	remainder+=minf(dt,.1)
	var before:Vector2=motion.position
	while remainder>=1./Walk.HZ:
		motion.step(direction)
		remainder-=1./Walk.HZ
	if before==motion.position:return false
	camera()
	return true

func barrier() -> float:
	var best:=INF
	for wall in walls:
		var hit:Variant=wall.intersects_ray(iso.lens.position,-iso.lens.basis.z)
		if hit!=null:best=minf(best,iso.lens.position.distance_to(hit))
	return best

func pick() -> Dictionary:
	var nearest:Dictionary={}
	var distance:=minf(REACH,barrier())
	for hit in targets:
		var point:Variant=hit.box.intersects_ray(iso.lens.position,-iso.lens.basis.z)
		if point==null:continue
		var gap:=iso.lens.position.distance_to(point)
		if gap>=distance:continue
		distance=gap
		nearest=hit
	return nearest

func lift(hit:Dictionary) -> void:
	if hit.ref=="":return
	hidden=iso.placed.get(hit.ref) if hit.slot=="indoor" else iso.outside.get(hit.ref)
	if hidden:hidden.hide()

func restore() -> void:
	if is_instance_valid(hidden):hidden.show()
	hidden=null

func aim() -> Vector3:
	var origin:=iso.lens.position
	var direction:=-iso.lens.basis.z
	var distance:=origin.y/maxf(.001,-direction.y)
	aim_issue=""
	if distance>REACH:aim_issue="Aim at the floor within reach"
	var stop:=barrier()
	if stop<minf(REACH,distance)-.02:
		aim_issue="Blocked by a wall"
		distance=maxf(.25,stop-.25)
	return origin+direction*minf(REACH,distance)

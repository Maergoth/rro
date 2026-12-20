extends "res://scripts/iso_room.gd"
## Use the restaurant's tile batches, wall cutaways, movement and camera.
## The room shell is independent of the furnishing layer so moving a piece
## never rebuilds the walls, lighting or the meshes for the other pieces.
const Draft=preload("res://scripts/home_draft.gd")
var art:=preload("res://scripts/home_furniture.gd").new()
var stairs:=preload("res://scripts/home_stairs.gd").new()
var spiral:MeshInstance3D
var stair_target:AABB
var current_level:=-1
var live_address:=false
var motion:=Walk.new()
var furnishings:=Node3D.new()
var canopy:=Node3D.new()
var yaw:=0.
var pitch:=-.35
var seated_eye:=Vector3.ZERO
var remainder:=0.
var draft:Draft
var ghost:Node3D
var moving:=""
var scale_held:=Vector3.ONE
var green:=tint(Color("37ff82"))
var red:=tint(Color("ff4131"))
var targets:={}
var barriers:Array[AABB]=[]
var nearby:={}
var parents:Array[Dictionary]=[]

static func tint(color:Color) -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(color,.59)
	return mat

func setup(data:Draft) -> void:
	draft=data
	room.add_child(furnishings)
	room.add_child(canopy)
	lens.environment.background_color=Color("12354a")
	for relative in data.state.home.get("parents",[]):
		var index:=parents.size()
		var look:Dictionary=appearance.visitor(str(data.state.home.get("siteId","family")),index)
		look.merge({"broad":index==1,"head":3 if index==0 else 14,"hair":0 if index==0 else 7,
			"hair_primary":"735448" if index==0 else "695c54","hair_secondary":"b9a39a",
			"earrings":index==0,"beard":0 if index==0 else 2},true)
		parents.append(relative.merged({"id":"parent-%d"%index,"displayName":relative.name,"kind":"parent",
			"appearance":{"creator":look}}))
	return_to_door()
	refresh()
	if parents:occupants([],"")

func return_to_door() -> void:
	motion.position=Vector2(draft.entry)+Vector2(.5,.5)
	yaw=PI if draft.level else 0.
	pitch=-.35
	if eye_view:eye_camera()

func aiming_at_exit() -> bool:
	if draft.level or not eye_view or pitch<-.93 or pitch>.87:return false
	var to_door:Vector2=Vector2(draft.entry)+Vector2(.5,1.)-motion.position
	var look_direction:=Vector2.UP.rotated(-yaw)
	return to_door.length()<=2.8 and look_direction.y>.35 and absf(look_direction.cross(to_door))<.55 and look_direction.dot(to_door)>0. and wall_distance()>to_door.length()*.5

func occupants(people:Array,local_id:String) -> void:
	# Share the restaurant's rig, gait interpolation and head-led turns.
	# Home camera yaw faces -Z, while the wardrobe's forward axis is +Z.
	nearby.clear()
	var stamp:=Time.get_ticks_msec()
	for person in people+parents:
		if person.id==local_id or int(person.get("floor",0))!=draft.level:continue
		var id:String=person.id
		nearby[id]=Vector2(person.x,person.y)
		var face:=wrapf(float(person.yaw)+PI,-PI,PI)
		var activity:String=person.get("activity","")
		# Rebuild only on a costume transition. Motion packets otherwise keep
		# their live skeleton and never decode a new garment.
		if actors.has(id) and (actors[id].activity!=activity or (not activity and actors[id].appearance!=person.appearance)):
			actors[id].actor.free()
			actors.erase(id)
		if not actors.has(id):
			var model:=staff(person.appearance.merged({"name":person.displayName,"x":person.x,"y":person.y},true),[])
			for child in model.get_children():
				if child is Label3D:
					child.no_depth_test=false
					child.visible=person.get("kind")!="parent"
			model.rotation.y=face
			actors[id]={"actor":model,"goal":model.position,"path":[],"stride":0.,"weight":0.,"coast":0.,"walk_at":stamp}
			actors[id].appearance=person.appearance
			actors[id].activity=activity
			if activity:
				var private_pose:=preload("res://scripts/home_privacy.gd").new()
				private_pose.begin(self,model,person.appearance,activity=="shower")
				actors[id].private_pose=private_pose
				if activity=="shower":
					model.position.y=.126
					var jets:=Node3D.new()
					model.add_child(jets)
					jets.scale=Vector3.ONE/ACTOR_SCALE
					jets.position.y=-.126/ACTOR_SCALE
					preload("res://scripts/home_water.gd").mount(jets,true)
		var entry:Dictionary=actors[id]
		entry.yaw=face
		entry.look=Vector2(face,0.)
		Walk.track_player(entry,person,stamp,false)
	for id in actors.keys():
		if not nearby.has(id):
			actors[id].actor.free()
			actors.erase(id)

func _process(delta:float) -> void:
	if not is_visible_in_tree():return
	for person in parents:
		var entry:Dictionary=actors[person.id]
		var to_player:Vector2=motion.position-Vector2(person.x,person.y)
		var offset:=sin(elapsed*.86+person.y)*.24
		var face:float=entry.yaw+offset
		if eye_view and to_player.length_squared()<18.:
			var toward:=atan2(to_player.x,to_player.y)
			face=entry.yaw+clampf(wrapf(toward-entry.yaw,-PI,PI),-.69,.69)
		entry.look=Vector2(face,offset*.19)
	for entry in actors.values():
		# Several people can arrive at the same front door. Avoid rendering
		# the inside of a friend's head when their camera overlaps ours.
		var point:Vector3=entry.actor.position
		entry.actor.visible=not eye_view or motion.position.distance_to(Vector2(point.x,point.z)*2.)>.63
	super._process(delta)
	for entry in actors.values():
		if entry.has("private_pose") and entry.actor.visible:
			if entry.activity=="shower":entry.actor.position.y=.126
			entry.private_pose.animate(lens,delta)

func floor_base() -> Mesh:
	if not draft.level:return super.floor_base()
	return stairs.slab(map_size,Rect2(Vector2(draft.steps.position)*.5,Vector2(draft.steps.size)*.5))

func refresh() -> void:
	if current_level!=draft.level:
		if current_level>=0:
			occupants([],"")
			motion.position=Vector2(draft.landing)+Vector2(.5,.5)
			yaw=PI
			pitch=-.3
		current_level=draft.level
		scenery.position.y=-WALL_HEIGHT*current_level
	var shell:=draft.plan.merged({"objects":[]},true)
	if draft.level:
		shell.cells=shell.cells.filter(func(cell):return not draft.steps.has_point(Vector2i(cell.x,cell.y)))
	var previous:=map_hash
	stage(shell)
	if previous!=map_hash:
		if draft.steps.has_area():
			spiral=MeshInstance3D.new()
			spiral.mesh=stairs.spiral(draft.level>0,WALL_HEIGHT,not eye_view)
			var corner:=Vector3(draft.steps.position.x,0,draft.steps.position.y)*.5
			spiral.position=corner+Vector3(.5,0,.5)
			dressing.add_child(spiral)
			stair_target=AABB(corner,Vector3(1.,.98 if draft.level else WALL_HEIGHT,1.))
		barriers.clear()
		for wall in draft.plan.walls:
			var start:=Vector3(wall.x+int(wall.edge=="east"),0,wall.y+int(wall.edge=="south"))*.5
			var span:=Vector3(.5,WALL_HEIGHT,0) if wall.edge in ["north","south"] else Vector3(0,WALL_HEIGHT,.5)
			if wall.openingType!="door":barriers.append(AABB(start,span).grow(.008))
		_update_eye_fixtures()
		refresh_camera()
	var seen:={}
	targets.clear()
	for obj in draft.plan.objects:
		seen[obj.id]=true
		var model:Node3D=furnishings.get_node_or_null(str(obj.id))
		if not model:
			model=art.place(self,furnishings,draft.catalog[obj.definitionId])
			model.name=obj.id
		model.visible=obj.id!=moving
		var r:=draft.footprint(obj)
		position_piece(model,r,obj.rotation)
		targets[obj.id]=AABB(Vector3(r.position.x*.5,0,r.position.y*.5),
			Vector3(r.size.x*.5,model.get_meta("top"),r.size.y*.5))
	for model in furnishings.get_children():
		if not seen.has(str(model.name)):model.free()
	motion.map=draft.collision()
	for person in parents:
		motion.map.boxes.append([person.x-.65,person.y-.65,person.x+.65,person.y+.65])
	# Undoing a move after walking into the vacated space must never leave
	# the player embedded in the restored object.
	for box in motion.map.boxes:
		var p:Vector2=motion.position
		if p.x>box[0] and p.y>box[1] and p.x<box[2] and p.y<box[3]:
			return_to_door()
			break
	if eye_view:eye_camera()

func place_lights(_layout:Dictionary) -> void:
	super.place_lights({"objects":[]})
	if not canopy.get_child_count():
		var lid:=MeshInstance3D.new()
		var ceiling:=BoxMesh.new()
		ceiling.size=Vector3(map_size.x,.06,map_size.y)
		ceiling.material=scenery.paving(Color("e2d6bf"))
		lid.mesh=ceiling
		lid.position=Vector3(map_size.x*.5,WALL_HEIGHT+.026,map_size.y*.5)
		canopy.add_child(lid)
		canopy.hide()
	# Ceiling and diffusers are only visible at eye level.
	var grid:=Vector2i((map_size/3.65).ceil())
	for x in grid.x:
		for y in grid.y:
			var point:=Vector3((x+.5)*map_size.x/grid.x,WALL_HEIGHT-.038,(y+.5)*map_size.y/grid.y)
			_downlight(point,Color("ffeccf"),1.76,4.1,53.)
			if canopy.get_child_count()<=1+x*grid.y+y:
				var lamp:=MeshInstance3D.new()
				var diffuser:=CylinderMesh.new()
				diffuser.top_radius=.183
				diffuser.bottom_radius=.152
				diffuser.height=.038
				diffuser.material=scenery.paving(Color("fff2c9"))
				lamp.mesh=diffuser
				lamp.position=point+Vector3.UP*.018
				canopy.add_child(lamp)
	_configure_fixtures()

func _configure_fixtures() -> void:
	super._configure_fixtures()
	if not eye_view:
		# Direct sun reaches the whole cutaway already.
		for lamp in overhead:lamp.hide()

func perspective(first:bool) -> void:
	if is_instance_valid(spiral):spiral.mesh=stairs.spiral(draft.level>0,WALL_HEIGHT,not first)
	if first and not live_address and not scenery.get_child_count():
		load_supplies()
		scenery.rebuild(self,{"id":draft.state.home.listingId},map_size)
		scenery.illuminate(weather)
	canopy.visible=first
	scenery.visible=first
	eye_level(first)
	if first:
		lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		lens.keep_aspect=Camera3D.KEEP_HEIGHT
		lens.fov=73.
		lens.near=.035
		eye_camera()
	else:
		lens.projection=Camera3D.PROJECTION_ORTHOGONAL
		lens.keep_aspect=Camera3D.KEEP_WIDTH
		lens.near=.05
		refresh_camera()

func eye_camera() -> void:
	lens.position=seated_eye if seated_eye else Vector3(motion.position.x*.5,1.31,motion.position.y*.5)
	lens.rotation=Vector3(pitch,yaw,0)
	renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*sunlight.basis.z)

func advance(delta:float) -> bool:
	var direction:=Input.get_vector("move_left","move_right","move_up","move_down").rotated(-yaw)
	if direction.is_zero_approx():return false
	remainder+=minf(delta,.1)
	while remainder>=1./Walk.HZ:
		motion.step(direction)
		remainder-=1./Walk.HZ
	eye_camera()
	# The motion model clamps the player's center just inside the building.
	var door_x:=float(draft.entry.x)+.5
	return draft.level==0 and direction.y>.3 and motion.position.y>=draft.limit.size.y-.36 and absf(motion.position.x-door_x)<.47

func look(delta:Vector2) -> void:
	yaw-=delta.x*.0026
	pitch=clampf(pitch-delta.y*.0026,-1.42,1.23)
	eye_camera()

func grid(pixel:Vector2) -> Vector2:
	if eye_view and pitch>=-.045:return Vector2(-100,-100)
	var p:=on_floor(pixel)
	return Vector2(p.x,p.z)*2.

func wall_distance() -> float:
	if not eye_view:return INF
	return _obstruction(lens.position,-lens.basis.z)

func _obstruction(origin:Vector3,ray:Vector3) -> float:
	var end:=INF
	for wall in barriers:
		var hit:Variant=wall.intersects_ray(origin,ray)
		if hit!=null:end=minf(end,origin.distance_to(hit))
	return end

func stair_distance(origin:Vector3,ray:Vector3) -> float:
	if not draft.steps.has_area():return INF
	var hit:Variant=stair_target.intersects_ray(origin,ray)
	return origin.distance_to(hit) if hit!=null else INF

func pick(pixel:Vector2) -> Dictionary:
	var uv:=pixel*Vector2(viewport_3d.size)/size.max(Vector2.ONE)
	var origin:Vector3=lens.project_ray_origin(uv)
	var ray:Vector3=lens.project_ray_normal(uv)
	var best:=minf(wall_distance(),stair_distance(origin,ray) if eye_view else INF)
	var picked:Dictionary={}
	for obj in draft.plan.objects:
		var bounds:AABB=targets[obj.id]
		var hit:Variant=bounds.intersects_ray(origin,ray)
		if hit==null:continue
		var dist:float=origin.distance_to(hit)
		if dist<best:
			picked=obj
			best=dist
	return picked

func target_at(pixel:Vector2,seat:="") -> Dictionary:
	if not eye_view:return {}
	var uv:=pixel*Vector2(viewport_3d.size)/size.max(Vector2.ONE)
	var origin:Vector3=lens.project_ray_origin(uv)
	var ray:Vector3=lens.project_ray_normal(uv)
	# Only the TV remote is available while seated.
	var best:=minf(8. if seat else 2.65,wall_distance())
	var selected:Dictionary={}
	var distance:=stair_distance(origin,ray)
	if distance<best:
		best=distance
		selected={"kind":"stairs","name":"Go downstairs" if draft.level else "Go upstairs","destination":1-draft.level}
	for obj in draft.plan.objects:
		if obj.id==seat:continue
		var hit:Variant=targets[obj.id].intersects_ray(origin,ray)
		if hit!=null and origin.distance_to(hit)<best:
			best=origin.distance_to(hit)
			selected=obj
		if obj.definitionId=="dresser":
			# Follow the moving pull without enlarging the placement footprint
			# or blocking the empty space below the open drawer.
			var drawer:=furnishings.get_node(str(obj.id)+"/Drawer") as MeshInstance3D
			var bounds:=drawer.global_transform*drawer.get_aabb()
			hit=bounds.intersects_ray(origin,ray)
			if hit!=null and origin.distance_to(hit)<best:
				best=origin.distance_to(hit)
				selected=obj
	for person in parents:
		var corner:=Vector3(person.x*.5-.23,0,person.y*.5-.23)
		var hit:Variant=AABB(corner,Vector3(.46,1.72,.46)).intersects_ray(origin,ray)
		if hit!=null and origin.distance_to(hit)<best:
			best=origin.distance_to(hit)
			selected=person
	if selected and not selected.has("kind"):
		return selected.merged({"kind":"furniture","name":draft.catalog[selected.definitionId].name})
	return selected

func position_piece(model:Node3D,r:Rect2,turn:int) -> void:
	var centre:=r.get_center()*.5
	model.position=Vector3(centre.x,0,centre.y)
	model.rotation.y=-deg_to_rad(turn)

func hold(piece:Dictionary) -> void:
	clear_ghost()
	moving=piece.id
	var original:=furnishings.get_node_or_null(moving)
	if original:original.hide()
	ghost=art.place(self,room,draft.catalog[piece.definitionId])
	scale_held=ghost.scale

func preview(piece:Dictionary,aim:Vector2) -> String:
	var span:=Vector2(draft.span(piece.definitionId,piece.rotation))
	var start:=(aim-span*.5).snapped(Vector2.ONE*.5)
	piece.x=start.x
	piece.y=start.y
	ghost.scale=scale_held
	position_piece(ghost,Rect2(start,span),piece.rotation)
	var issue:=draft.placement_issue(piece,motion.position if eye_view else Vector2.INF)
	if not issue and nearby and not draft.carpet(piece):
		var spot:=Rect2(start,span).grow(.35)
		for point in nearby.values():
			if spot.has_point(point):
				issue="Someone is standing there."
				break
	if eye_view:
		var distance:=aim.distance_to(motion.position)
		var obstruction:=minf(wall_distance(),stair_distance(lens.position,-lens.basis.z))
		var blocked:=lens.position.distance_to(Vector3(aim.x*.5,0,aim.y*.5))>obstruction+.025
		if pitch>=-.045 or distance>11.:
			issue="Aim at the floor within reach."
		elif blocked:
			issue="Move to the other side of the wall."
		# Keep the invalid preview legible if it would surround the lens
		# or disappear behind a wall. Its grid coordinates stay unchanged.
		if issue and (distance<maxf(span.x,span.y)*.65 or distance>11. or blocked):
			var reach:=minf(1.9,minf(obstruction,.88/maxf(.01,absf(sin(pitch))))*.68)
			var height:=float(ghost.get_meta("top"))
			var factor:=minf(1.,reach*.57/maxf(height,maxf(span.x,span.y)*.5))
			ghost.scale=scale_held*factor
			ghost.position=lens.position-lens.basis.z*reach-Vector3.UP*height*factor*.5
	var paint:=green if issue.is_empty() else red
	if ghost is MeshInstance3D:ghost.material_overlay=paint
	for part in ghost.find_children("*","MeshInstance3D",true,false):part.material_overlay=paint
	return issue

func clear_ghost() -> void:
	if is_instance_valid(ghost):ghost.free()
	if moving:
		var original:=furnishings.get_node_or_null(moving)
		if original:original.show()
	moving=""

# Render the same models once into an atlas. All item cards share one
# viewport and its single set of lights, even on a long storage list.
func thumbnails(definitions:Array) -> Dictionary:
	var atlas:=SubViewport.new()
	atlas.own_world_3d=true
	atlas.transparent_bg=true
	atlas.render_target_update_mode=SubViewport.UPDATE_ONCE
	atlas.gui_disable_input=true
	atlas.msaa_3d=Viewport.MSAA_2X
	var cols:=5
	var rows:=ceili(definitions.size()/float(cols))
	var side:=160
	atlas.size=Vector2i(cols,rows)*side
	add_child(atlas)
	var cam:=Camera3D.new()
	atlas.add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=rows
	cam.position=Vector3(cols*.5,-rows*.5,7)
	cam.environment=Environment.new()
	cam.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_color=Color("fffbf4")
	cam.environment.ambient_light_energy=.67
	var light:=DirectionalLight3D.new()
	atlas.add_child(light)
	light.rotation_degrees=Vector3(-53,24,0)
	light.light_energy=.78
	var icons:={}
	for i in definitions.size():
		var def:Dictionary=definitions[i]
		var pivot:=Node3D.new()
		atlas.add_child(pivot)
		var point:=Vector2(i%cols,floori(i/float(cols)))
		pivot.position=Vector3(point.x+.5,-point.y-.5,0)
		var model:Node3D
		var dimensions:Vector3
		if def.has("width"):
			model=art.place(self,pivot,def)
			dimensions=Vector3(def.width*.5,model.get_meta("top"),def.height*.5)
		else:
			model=place(pivot,ids[def.id],Vector3.ZERO)
			dimensions=Vector3(.5,.04,.5)
		pivot.basis=Basis(Vector3.RIGHT,.49 if def.has("width") else .91)*Basis(Vector3.UP,-.52)
		model.position.y=-dimensions.y*.5
		var bounds:=Transform3D(pivot.basis,Vector3.ZERO)*AABB(-dimensions*.5,dimensions)
		pivot.scale=Vector3.ONE*(.91/maxf(bounds.size.x,bounds.size.y))
		var texture:=AtlasTexture.new()
		texture.atlas=atlas.get_texture()
		texture.region=Rect2(point*side,Vector2.ONE*side)
		icons[def.id]=texture
	return icons

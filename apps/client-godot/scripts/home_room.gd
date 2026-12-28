extends "res://scripts/iso_room.gd"
## Use the restaurant's tile batches, wall cutaways, movement and camera.
## The room shell is independent of the furnishing layer so moving a piece
## never rebuilds the walls, lighting or the meshes for the other pieces.
const Draft=preload("res://scripts/home_draft.gd")
const HomeArt=preload("res://scripts/home_furniture.gd")
var art:HomeArt
signal floor_crossed(index:int)
var stairs:=preload("res://scripts/home_stairs.gd").new()
var spiral:MeshInstance3D
var stair_target:AABB
var built_steps:=Rect2i()
var through_stairs:=false
var current_level:=-1
var _landing:Node3D
var _landing_index:=-1
var landing_views:={}
const FloorTiles=preload("res://scripts/floor_tiles.gd")
var live_address:=false
var suspended_floor:=false
var stacked_address:=false
var player_visit:=false
const Walking=preload("res://scripts/local_walk.gd")
var motion:=Walking.new()
var walk_scale:=1.
var furnishings:=Node3D.new()
# Keep saved coordinates by value. The editor can replace an entire row,
# mutate coordinates in place or reuse the same ID on a different floor.
class Placement:
	var model:Node3D
	var level:int
	var definition:String
	var dimensions:Vector2i
	var at:=Vector3.INF
	var pose:Transform3D
	var basin:=false

var placements:={}
enum Approach { NONE, SHELL, COLLISION, CAMERA, SHADOWS, READY }
var approach:=Approach.NONE
var _ground_key:int
var _walk_speed:float
var _static_boxes:int

# Only file names from the material library cross the thread boundary.
# Keep two decoded pages at most. Texture creation stays on this thread.
const Relief=preload("res://runtime3d/surface_relief.gd")
class Page:
	var name:String
	var task:int
	var image:Image

	func decode(path:String) -> void:
		var decoded:=Image.new()
		if FileAccess.file_exists(path) and decoded.load_webp_from_buffer(FileAccess.get_file_as_bytes(path))==OK:
			decoded.generate_mipmaps()
			image=decoded

var _waiting_pages:Array[String]=[]
var _reading:Array[Page]=[]
var _wall_keys:Array[String]=[]
var _wall_cursor:=0
var _wall_pieces:={}
var canopy:=Node3D.new()
var switches:=preload("res://scripts/home_switches.gd").new()
var dark_floors:={}
var ray_lights:Array[Light3D]=[]
# Two atlas slots for a bulb, one for a window or a ceiling spot.
const SHADOW_SLOTS:=[0,2,4,Raster.ACTIVE]
const SHADOW_ATLAS:=[0,1024,2048,Raster.SIZE]
const SHADOW_REACH:=[0.,7.,10.,14.]
const LAMP_HOUSING:=1<<16
var shadow_lights:Array[Light3D]=[]
var shadow_focus:=Vector3.INF
var shadow_fade_eye:=Vector3.INF
var shadow_gaze:=Vector3.ZERO
var shadow_choices:Array[Light3D]=[]
var shadow_targets:={}
var shadow_fading:=false
var shadow_slots:=0
var ray_layout:=0
var light_revision:=0
var yaw:=0.
var pitch:=-.35
var seated_eye:=Vector3.ZERO
var draft:Draft
var ghost:Node3D
var moving:=""
var scale_held:=Vector3.ONE
var green:=tint(Color("37ff82"))
var red:=tint(Color("ff4131"))
var targets:={}
var barriers:Array[AABB]=[]
# Only spans shortened for a door need fractional collision. The normal
# tile mask handles every other wall, even on large parcels.
var wall_shape:Dictionary={}
# Ground-floor exterior openings use the same (side, tile) as the street.
const Door=preload("res://scripts/home_door.gd")
var front_leaf:Door
var entry_paint:Dictionary={}
var walking_out:=false

func match_site(fit:float) -> void:
	if is_equal_approx(doorway_fit,fit):return
	doorway_fit=fit
	map_hash=-1
	if draft:refresh_shell()

var open_site:=false
const Envelope=preload("res://scripts/home_envelope.gd")
const Garage=preload("res://scripts/home_garage.gd")
var covered_tiles:Dictionary={}
var cached_structure:=-1
var exits:={}
var exit_door:=Vector2i(-1,-1)
var nearby:={}
var basins:={}
var occupied_baths:={}
var parents:Array[Dictionary]=[]
var ceiling_on:=true
var diffusers:=StandardMaterial3D.new()
var unlit:=StandardMaterial3D.new()
var conditions:={}
var lowered:={}

func _init(shared:HomeArt=null) -> void:
	art=shared if shared else HomeArt.new()
	residential=true
	diffusers.albedo_color=Color("f6eddc")
	diffusers.emission_enabled=true
	diffusers.emission=Color("ffe5ba")
	unlit.albedo_color=Color("c8c4be")

static func tint(color:Color) -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(color,.59)
	return mat

func setup(data:Draft,staging:=false,sliced:=false) -> void:
	# A direct arrival can adopt a partially staged floor. Finish only
	# the missing shell work before reconciling its committed furniture.
	_cancel_approach_art()
	if prepared_room:furnish_slice(0)
	var reuse:=not staging and _same_ground(data)
	approach=Approach.NONE
	draft=data
	if not furnishings.get_parent():
		room.add_child(furnishings)
		room.add_child(canopy)
		room.add_child(switches)
	lens.environment.background_color=Color("12354a")
	if staging:
		# The street stages static meshes only. No NPCs, input, visits or simulation.
		if sliced:
			approach=Approach.SHELL
			_plan_pages()
		else:refresh_shell()
		return
	parents=family_members(data.state.home)
	return_to_door()
	if reuse:_sync_walk(false)
	else:refresh()
	if parents:occupants([],"")

func family_members(home:Dictionary) -> Array[Dictionary]:
	var family:Array[Dictionary]=[]
	for relative in home.get("parents",[]):
		var index:=family.size()
		var look:Dictionary=appearance.visitor(str(home.get("siteId","family")),index)
		look.merge({"broad":index==1,"head":3 if index==0 else 14,"hair":0 if index==0 else 7,
			"hair_primary":"735448" if index==0 else "695c54","hair_secondary":"b9a39a",
			"earrings":index==0,"beard":0 if index==0 else 2},true)
		family.append(relative.merged({"id":"parent-%d"%index,"displayName":relative.name,"kind":"parent",
			"appearance":{"creator":look}}))
	return family

func _plan_pages() -> void:
	var level:int=library.relief.level
	var names:={}
	var ids_used:={}
	for wall in draft.plan.walls:
		ids_used[wall.wallStyleId]=true
		var label:String="wall-"+wall.wallStyleId+"-"+wall.openingType
		if ids.has(label):_wall_keys.append(ids[label])
	for tile in draft.plan.cells:ids_used["site-earth" if tile.get("unfinished",false) else tile.surfaceId]=true
	for id:String in ids_used:
		var source:=id
		var style:Array=finishes.STYLES.get(id,finishes.SHELL.get(id,[]))
		if style:
			source=style[0]
			if level>0:names[finishes._detail(id)]=true
			if level>=2 and style[1] in finishes.JOINTS:names["joint-"+style[1]]=true
		var key:="wall-"+source+"-"
		if level>0 and Relief.WALL.has(key):names[Relief.WALL[key][0]]=true
		if not Relief.FLOOR.has(source):continue
		if level>0:names[Relief.FLOOR[source][0]]=true
		if level>1:names[source]=true
		if source in ["oak-plank","walnut-plank","slate-tile"]:names[source+"-color"]=true
	if level>0:
		for page in ["timber","steel","woven","glazed","honed"]:names[page]=true
	_waiting_pages.assign(names.keys())
	_start_pages()

func _start_pages() -> void:
	while _waiting_pages and _reading.size()<2:
		var page:=Page.new()
		page.name=_waiting_pages.pop_front()
		var path:String=library.relief.root+"relief-"+page.name+".bin"
		if Relief._shared.has(path) and Relief._shared[path].get_ref():continue
		page.task=WorkerThreadPool.add_task(page.decode.bind(path),false,"Home surface")
		_reading.append(page)

func start_approach(until:int) -> bool:
	if approach!=Approach.SHELL:return true
	while _reading:
		var page:Page=_reading.front()
		if not WorkerThreadPool.is_task_completed(page.task):return false
		WorkerThreadPool.wait_for_task_completion(page.task)
		_reading.pop_front()
		if page.image and (library.relief.level>0 or page.name.ends_with("-color")):
			library.relief.load_map(page.name,page.image)
		_start_pages()
		if Time.get_ticks_usec()>=until:return false
	# Construct the real wall pieces off the scene tree in plan order.
	# The shared wall pass still determines openings, joins and placement.
	while _wall_cursor<_wall_keys.size():
		var key:=_wall_keys[_wall_cursor]
		_wall_cursor+=1
		var part:Node3D=finishes.instantiate(library,key)
		if part:
			if not _wall_pieces.has(key):_wall_pieces[key]=[]
			_wall_pieces[key].append(part)
		if Time.get_ticks_usec()>=until:return false
	refresh_shell(true)
	_cancel_approach_art()
	approach=Approach.COLLISION
	return Time.get_ticks_usec()<until

func place(parent:Node3D,key:String,point:Vector3,turn:=0.) -> Node3D:
	if not _wall_pieces.has(key) or not _wall_pieces[key]:return super.place(parent,key,point,turn)
	var wall:Node3D=_wall_pieces[key].pop_front()
	parent.add_child(wall)
	wall.position=point
	wall.rotation.y=turn
	return wall

func _cancel_approach_art() -> void:
	for page in _reading:preload("res://scripts/worker_retirement.gd").submit(page,page.task)
	_reading.clear()
	_waiting_pages.clear()
	# Merged doors and unfinished exteriors can consume fewer original
	# panels. Detached pieces have no parent to dispose of them for us.
	for pieces in _wall_pieces.values():
		for node in pieces:node.free()
	_wall_keys.clear()
	_wall_cursor=0
	_wall_pieces.clear()

func _exit_tree() -> void:
	_cancel_approach_art()
	super._exit_tree()

func _same_ground(data:Draft) -> bool:
	if approach!=Approach.READY or current_level!=0 or data.level!=0 or moving or parents:return false
	if data.state.home.get("siteId")!=draft.state.home.get("siteId") or data.state.version!=draft.state.version:return false
	if data.steps!=built_steps or data.limit!=draft.limit or data.plan!=draft.plan or hash(data.plan)!=_ground_key:return false
	# Approach sends only definitions used downstairs. Admission can
	# expand this catalogue, but must not change any existing component.
	for id in draft.catalog:
		if draft.catalog[id]!=data.catalog.get(id):return false
	return true

func finish_approach(until:int) -> bool:
	# All objects already went through furnish in budgeted slices. The
	# pristine floor has no deletions to reconcile, visitors or edits.
	if approach==Approach.COLLISION:
		_sync_walk()
		approach=Approach.CAMERA
		if Time.get_ticks_usec()>=until:return false
	if approach==Approach.CAMERA:
		perspective(true)
		approach=Approach.SHADOWS
		if Time.get_ticks_usec()>=until:return false
	if approach==Approach.SHADOWS:
		if Video.values.get("shadows",2)==3 and not fixed_shadows.ensure(self,until):return false
		approach=Approach.READY
	return approach==Approach.READY

var saved_shades:Dictionary={}

func stow(actions) -> void:
	_clear_landing()
	player_visit=false
	leave_stairs()
	walking_out=false
	# Preserve the actual collision grid and furniture when the street
	# retains a completed floor. Parent blockers belong to one visit only.
	# _same_ground still checks the committed plan and catalogue on return.
	if current_level==0 and not moving and not prepared_room:
		motion.map.boxes.resize(_static_boxes)
		approach=Approach.READY
	parents.clear()
	occupants([],"")
	saved_shades=actions.shades
	actions.shades={}
	seated_eye=Vector3.ZERO
	clear_ghost()
	for model in furnishings.get_children():
		var use:=model.get_node_or_null("InUse")
		if use and not use.has_node("Bulb"):use.free()
	process_mode=PROCESS_MODE_DISABLED
	hide()
	viewport_3d.render_target_update_mode=SubViewport.UPDATE_DISABLED
	viewport_3d.size=Vector2i(2,2)

func return_to_door() -> void:
	stairs.leave()
	motion.position=Vector2(draft.entry)+Vector2(.5,.5)
	motion.snap()
	yaw=PI if draft.level else 0.
	pitch=-.35
	if eye_view:eye_camera()

func aiming_at_exit() -> bool:
	exit_door=Vector2i(-1,-1)
	if stairs.walking() or draft.level or not eye_view or pitch<-.93 or pitch>.87:return false
	var look_direction:=Vector2.UP.rotated(-yaw)
	var best:float=.94/doorway_fit
	for key:Vector2i in exits:
		var to_door:Vector2=exits[key]-motion.position
		if to_door.length_squared()>2.8*2.8 or look_direction.dot(Vector2(Draft.SIDES[key.x]))<=.35:continue
		var miss:=absf(look_direction.cross(to_door))
		if miss>=best or look_direction.dot(to_door)<=0. or wall_distance()<=to_door.length()*.5:continue
		exit_door=key
		best=miss
	return exit_door.x>=0

func occupants(people:Array,local_id:String) -> void:
	# Share the restaurant's rig, gait interpolation and head-led turns.
	# Home camera yaw faces -Z, while the wardrobe's forward axis is +Z.
	nearby.clear()
	occupied_baths.clear()
	var stamp:=Time.get_ticks_msec()
	for person in people+parents:
		if person.id==local_id:continue
		var level:=int(person.get("floor",0))
		var point:=Vector2(person.x,person.y)
		var here:=stairs.visitor(point,draft.steps,level,draft.floors.size(),WALL_HEIGHT)
		var elevation:float=(here.x-draft.level)*WALL_HEIGHT+here.y
		if level!=draft.level:
			if not eye_view or here.y<=0. or here.y>=WALL_HEIGHT or draft.level not in [int(here.x),int(here.x)+1]:continue
		var id:String=person.id
		nearby[id]=point
		var face:=wrapf(float(person.yaw)+PI,-PI,PI)
		var activity:String=person.get("activity","")
		var tub:Node3D
		if activity=="bath":
			tub=basins.get(nearby[id])
			# A layout edit can overtake a presence packet. Never pose a
			# bather without the matching fixture on this floor.
			if not is_instance_valid(tub) or tub.has_node("InUse") or occupied_baths.has(str(tub.name)):
				nearby.erase(id)
				continue
			occupied_baths[str(tub.name)]=id
			face=tub.rotation.y+PI*.5
		# Rebuild only on a costume transition. Motion packets otherwise keep
		# their live skeleton and never decode a new garment.
		if actors.has(id) and (actors[id].activity!=activity or actors[id].get("basin")!=tub or (not activity and actors[id].appearance!=person.appearance)):
			actors[id].actor.free()
			actors.erase(id)
		if not actors.has(id):
			var model:=staff(person.appearance.merged({"name":person.displayName,"x":person.x,"y":person.y},true),[])
			for child in model.get_children():
				if child is Label3D:
					child.no_depth_test=false
					child.visible=person.get("kind")!="parent"
			model.rotation.y=face
			model.position.y=elevation
			actors[id]={"actor":model,"goal":model.position,"path":[],"stride":0.,"weight":0.,"coast":0.,"walk_at":stamp}
			actors[id].appearance=person.appearance
			actors[id].activity=activity
			if activity:
				var private_pose:=preload("res://scripts/home_privacy.gd").new()
				private_pose.begin(self,model,person.appearance,activity=="shower")
				actors[id].private_pose=private_pose
				if tub:
					actors[id].basin=tub
					private_pose.soak(tub.get_meta("basin"),ACTOR_SCALE)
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
		if not is_zero_approx(elevation):
			var target:=Vector3(point.x*.5,elevation,point.y*.5)
			Walk.queue_walk(entry,[] if target.is_equal_approx(entry.goal) else [target],stamp)
		else:Walk.track_player(entry,person,stamp,false)
	for id in actors.keys():
		if not nearby.has(id):
			actors[id].actor.free()
			actors.erase(id)

func _process(delta:float) -> void:
	if not is_visible_in_tree():return
	var sample:=Time.get_ticks_usec()
	if eye_view and shadow_fading:_update_shadows(false,null,delta)
	if eye_view and is_instance_valid(front_leaf):
		var gap:float=motion.position.distance_squared_to(Vector2(draft.entry)+Vector2(.5,1.))
		front_leaf.swing(walking_out or (gap<2.25 and (cos(yaw)<-.3 or front_leaf.angle>.0)),delta)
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
	Hitches.record(&"home_light_and_motion",sample)
	super._process(delta)
	for entry in actors.values():
		if entry.has("private_pose") and entry.actor.visible:
			if entry.activity=="shower":entry.actor.position.y=.126
			entry.private_pose.animate(lens,delta)
	if hardware.effect:
		sample=Time.get_ticks_usec()
		hardware.update(self,delta)
		Hitches.record(&"rt_scene",sample)

func player_camera() -> bool:
	return player_visit and eye_view

func home_stats() -> Dictionary:
	return {"zone":"home","level":current_level+1,"first_person":eye_view,"visible":is_visible_in_tree(),
		"furniture":placements.size(),"occupants":actors.size(),"lights":ray_lights.size(),
		"shadow_atlas":viewport_3d.positional_shadow_atlas_size,"rt_mask":Video.rt_mask() if hardware.effect else 0}

func floor_base() -> Mesh:
	# Only the ground floor needs the thick foundation. In a stack it
	# would cover the ceiling and lamps of the room immediately below.
	if suspended_floor:return null
	if draft.plan.get("sparse",false):
		# The street provides the earth. Never stretch a wooden base or
		# an upstairs slab across the whole deed between detached rooms.
		if live_address or draft.level:return null
		var soil:=BoxMesh.new()
		soil.size=Vector3(map_size.x,.158,map_size.y)
		var surface:=StandardMaterial3D.new()
		surface.albedo_color=Color("53684e")
		surface.roughness=1.
		soil.material=surface
		return soil
	if not draft.level:return super.floor_base()
	return stairs.slab(map_size,Rect2(Vector2(draft.steps.position)*.5,Vector2(draft.steps.size)*.5))

# The saved substrate carries the construction charge and light circuit.
# Substitute only the visible skin, once per rebuild of this storey.
func surface_finishes(layout:Dictionary,_venue:Dictionary) -> Dictionary:
	return _skins(layout,current_level,false)

func _skins(layout:Dictionary,storey:int,preview:bool) -> Dictionary:
	var raw:={}
	var tiles:Array=layout.cells.duplicate()
	for index in tiles.size():
		var cell:Dictionary=tiles[index]
		if not cell.get("unfinished",false):continue
		raw[Vector2i(cell.x,cell.y)]=true
		tiles[index]=cell.merged({"surfaceId":"site-slab" if storey else "site-earth"},true)
	if not raw:return layout
	if not ids.has("site-earth"):finishes.register_shell(ids,library.index)
	var sides:Array=layout.walls.duplicate()
	for index in sides.size():
		var panel:Dictionary=sides[index]
		var tile:=Vector2i(panel.x,panel.y)
		var other:Vector2i=tile+Draft.SIDES[Draft.EDGES.find(panel.edge)]
		if not draft.limit.has_point(other) and raw.has(tile) and panel.wallStyleId=="painted-plaster":
			sides[index]=panel.merged({"wallStyleId":"site-plaster"},true)
	if not preview and not storey:_scrub()
	return {"cells":tiles,"walls":sides}

const Grove:=preload("res://scripts/street_grove.gd")

func ground_cover(colors:PackedColorArray) -> Array[Transform3D]:
	# A site's plants stay put as nearby cells are finished. Each crown
	# fits inside its own half-metre tile. Keep paths and the landing clear.
	var doors:={draft.entry:true}
	for panel in draft.plan.walls:
		if panel.openingType!="door":continue
		var tile:=Vector2i(panel.x,panel.y)
		doors[tile]=true
		doors[tile+Draft.SIDES[Draft.EDGES.find(panel.edge)]]=true
	var rng:=RandomNumberGenerator.new()
	var tufts:Array[Transform3D]=[]
	for tile in draft.plan.cells:
		if not tile.get("unfinished",false):continue
		var cell:=Vector2i(tile.x,tile.y)
		if doors.has(cell) or draft.stairwell.has_point(cell):continue
		rng.seed=hash(Vector3i(cell.x,cell.y,881))
		var margin:=cell.x==0 or cell.y==0 or cell.x==draft.limit.size.x-1 or cell.y==draft.limit.size.y-1
		if rng.randf()>(.43 if margin else .068):continue
		var patch:=Vector3(cell.x+.5,0.,cell.y+.5)*.5
		var palette:Array=Grove.PALETTES[rng.randi_range(0,2)]
		var turn:=rng.randf()*TAU
		for i in 3:
			var angle:=turn+i*2.31
			var radius:=rng.randf_range(.12,.18) if i else .22
			var height:=radius*rng.randf_range(.58,1.03)
			var at:=patch+Vector3(cos(angle)*.082 if i else 0.,height*.32,sin(angle)*.082 if i else 0.)
			tufts.append(Transform3D(Basis(Vector3.UP,angle).scaled(Vector3(radius,height,radius)),at))
			colors.append(Color(palette[3 if not i else rng.randi_range(1,4)]))
	return tufts

func _scrub() -> void:
	var colors:=PackedColorArray()
	var tufts:=ground_cover(colors)
	if not tufts:return
	var foliage:=MultiMesh.new()
	foliage.mesh=Grove.cluster()
	foliage.transform_format=MultiMesh.TRANSFORM_3D
	foliage.use_colors=true
	foliage.instance_count=tufts.size()
	for i in tufts.size():
		foliage.set_instance_transform(i,tufts[i])
		foliage.set_instance_color(i,colors[i])
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.roughness=1.
	mat.metallic_specular=0.
	var patch:=MultiMeshInstance3D.new()
	patch.name="GroundCover"
	patch.multimesh=foliage
	patch.material_override=mat
	dressing.add_child(patch)

func has_ceiling() -> bool:
	# When streaming just the ground floor, the stair opening is the
	# evidence that another slab exists overhead even without side walls.
	return not open_site or not covered_tiles.is_empty() or through_stairs or (draft.level==0 and draft.steps.has_area())

func refresh_shell(sliced:=false) -> void:
	# Moving furniture on this floor should not rebuild the flights and
	# previews on either side. Compare only on a plan refresh, never per step.
	for index:int in landing_views:
		if index>=draft.floors.size() or current_level!=draft.level or landing_views[index].get_meta("landing_plan")!=_landing_plan(index):
			_clear_landing()
			break
	var through:=draft.level>0 and draft.level+1<draft.floors.size()
	if stairs.walking() and (stairs.opening!=draft.steps or stairs.lower+1>=draft.floors.size() or stairs.storey(WALL_HEIGHT)!=draft.level):
		leave_stairs()
	if current_level!=draft.level:
		if current_level>=0:
			occupants([],"")
			# Only a direct floor selection in the editor or a restored visit
			# needs a new pose. A walk across the slab keeps its world pose.
			if not stairs.walking():
				motion.position=Vector2(draft.landing if draft.steps.has_area() else draft.entry)+Vector2(.5,.5)
				yaw=0. if through or not draft.steps.has_area() else PI
				pitch=-.25
			if dark_floors.get(current_level,{})!=dark_floors.get(draft.level,{}):map_hash=-1
		current_level=draft.level
		scenery.position.y=-WALL_HEIGHT*current_level
	var shell:=draft.plan.merged({"objects":[]},true)
	# The shared room cache hashes cells and walls. Moving only the stairs
	# also changes the lower ceiling, upper slab and spiral hit volume.
	if built_steps!=draft.steps or through_stairs!=through:
		through_stairs=through
		built_steps=draft.steps
		map_hash=-1
	if draft.level:
		shell.cells=shell.cells.filter(func(cell):return not draft.steps.has_point(Vector2i(cell.x,cell.y)))
	var structure:=hash([draft.plan.width,draft.plan.height,draft.plan.get("buildSite",false),draft.plan.walls,draft.plan.get("garage")])
	if cached_structure!=structure:
		cached_structure=structure
		map_hash=-1
		covered_tiles=Envelope.covered(draft.plan) if draft.plan.get("buildSite",false) else {}
	var previous:=map_hash
	if draft.plan.get("buildSite",false):
		var edges:=0
		for wall in draft.plan.walls:
			var next:Vector2i=Vector2i(wall.x,wall.y)+Draft.SIDES[Draft.EDGES.find(wall.edge)]
			if not draft.limit.has_point(next):edges+=1
		open_site=edges<2*(draft.limit.size.x+draft.limit.size.y)
	else:open_site=false
	stage(shell,{},sliced)
	if previous!=map_hash:
		if draft.plan.get("garage"):
			dressing.add_child(Garage.new(draft.plan.garage,true))
		if draft.steps.has_area():
			spiral=MeshInstance3D.new()
			spiral.mesh=stairs.spiral(draft.level>0,WALL_HEIGHT,not eye_view,false,through_stairs)
			spiral.material_override=art.paint
			var corner:=Vector3(draft.steps.position.x,0,draft.steps.position.y)*.5
			spiral.position=corner+Vector3(.5,0,.5)
			dressing.add_child(spiral)
			stair_target=AABB(corner,Vector3(1.,.98 if draft.level and not through_stairs else WALL_HEIGHT,1.))
		barriers.clear()
		wall_shape=draft.wall_sections(wall_cuts)
		for section:Rect2 in wall_shape.segments:
			var base:=Vector3(section.position.x,0.,section.position.y)
			barriers.append(AABB(base,Vector3(section.size.x,WALL_HEIGHT,section.size.y)).grow(.008))
		exits.clear()
		exit_door=Vector2i(-1,-1)
		front_leaf=null
		canopy.visible=eye_view and has_ceiling()
		for wall in draft.plan.walls:
			var start:=Vector3(wall.x+int(wall.edge=="east"),0,wall.y+int(wall.edge=="south"))*.5
			var span:=Vector3(.5,WALL_HEIGHT,0) if wall.edge in ["north","south"] else Vector3(0,WALL_HEIGHT,.5)
			if wall.openingType!="door":
				if not wall_shape.panels.has(Draft.wall_key(wall)):barriers.append(AABB(start,span).grow(.008))
			elif not draft.level:
				var side:int=Draft.EDGES.find(wall.edge)
				var tile:=Vector2i(wall.x,wall.y)
				var normal:Vector2i=Draft.SIDES[side]
				if not draft.limit.has_point(tile+normal):
					exits[Vector2i(side,tile.y if side%2 else tile.x)]=Vector2(tile)+Vector2(.5,.5)+Vector2(normal)*.5
				elif open_site and covered_tiles.has(tile)!=covered_tiles.has(tile+normal):
					var before:=covered_tiles.has(tile)
					var key:=Envelope.inset_key(draft.limit.size.x,tile if before else tile+normal,normal if before else -normal)
					exits[key]=Vector2(tile)+Vector2(.5,.5)+Vector2(normal)*.5
		if not draft.level:
			var key:=Vector2i(2,draft.entry.x)
			if exits.has(key):
				front_leaf=Door.new()
				if entry_paint:front_leaf.paint(entry_paint)
				dressing.add_child(front_leaf)
				front_leaf.position=Vector3(exits[key].x,0.,exits[key].y)*.5
				front_leaf.visible=eye_view
				var at:=Vector2i(draft.entry.x*2+1,draft.limit.size.y*2)
				var left:=_edge_offset({},at,Vector2i.LEFT*2)
				var right:=_edge_offset({},at,Vector2i.RIGHT*2)
				front_leaf.position.x+=(right-left)*.5
				front_leaf.scale.x=(.5+left+right)/Door.FRAME
			elif open_site and exits.is_empty():
				exits[key]=Vector2(draft.entry)+Vector2(.5,1.)
		_update_eye_fixtures()
		refresh_camera()

func furnish(obj:Dictionary) -> Node3D:
	var piece:Placement=placements.get(obj.id)
	var def:Dictionary=draft.catalog[obj.definitionId]
	var dimensions:=Vector2i(def.width,def.height)
	if not piece or not is_instance_valid(piece.model) or piece.level!=draft.level or piece.definition!=obj.definitionId or piece.dimensions!=dimensions:
		if piece and is_instance_valid(piece.model):piece.model.free()
		piece=Placement.new()
		piece.level=draft.level
		piece.definition=obj.definitionId
		piece.dimensions=dimensions
		piece.model=art.place(self,furnishings,def)
		if def.get("action","") in ["nightstand","floor-lamp"] or def.id in ["nightstand","floor-lamp"]:
			piece.model.layers=LAMP_HOUSING
		piece.model.name=obj.id
		piece.basin=piece.model.has_meta("basin")
		placements[obj.id]=piece
	var model:=piece.model
	var show_piece:bool=obj.id!=moving
	if model.visible!=show_piece:model.visible=show_piece
	# The street also calls furnish in slices. Complete the transform and
	# picking bounds in that slice so handoff needn't place each item again.
	var at:=Vector3(obj.x,obj.y,obj.rotation)
	if piece.at!=at or piece.pose!=model.transform:
		var r:=draft.footprint(obj)
		position_piece(model,r,obj.rotation)
		piece.at=at
		piece.pose=model.transform
		targets[obj.id]=AABB(Vector3(r.position.x*.5,0,r.position.y*.5),
			Vector3(r.size.x*.5,model.get_meta("top"),r.size.y*.5))
	if piece.basin:basins[Vector2(model.position.x,model.position.z)*2.]=model
	return model

func refresh() -> void:
	approach=Approach.NONE
	refresh_shell()
	var seen:={}
	basins.clear()
	for obj in draft.plan.objects:
		seen[obj.id]=true
		furnish(obj)
	if placements.size()!=seen.size():
		for id in placements.keys():
			if seen.has(id):continue
			var piece:Placement=placements[id]
			if is_instance_valid(piece.model):piece.model.free()
			placements.erase(id)
			targets.erase(id)
	_sync_walk()

func _sync_walk(rebuild:=true) -> void:
	# Collision stays immediate, including undo into the player's feet.
	if rebuild:
		motion.map=draft.collision(wall_shape)
		_walk_speed=motion.map.speed
		_static_boxes=motion.map.boxes.size()
		if current_level==0:_ground_key=hash(draft.plan)
	motion.map.speed=_walk_speed*walk_scale
	motion.snap()
	if rebuild:
		ray_layout+=1
		if eye_view:rebound()
	for person in parents:
		motion.map.boxes.append([person.x-.65,person.y-.65,person.x+.65,person.y+.65])
	# Undoing a move after walking into the vacated space must never leave
	# the player embedded in the restored object.
	for box in motion.map.boxes:
		if stairs.walking():break
		var p:Vector2=motion.position
		if p.x>box[0] and p.y>box[1] and p.x<box[2] and p.y<box[3]:
			return_to_door()
			break
	if eye_view:eye_camera()

func refresh_lighting() -> void:
	super.refresh_lighting()
	if library:art.refresh_surfaces(library.relief)
	if is_instance_valid(spiral):spiral.material_override=art.paint
	# Stage clears the old lights before the new shell and furniture are ready.
	if not camera_active() or not Video.rt_mask():hardware.stop(self)
	elif overhead:hardware.configure(self)

func _ceiling(lid:MeshInstance3D,layout:Dictionary,covered:Dictionary,opening:bool) -> bool:
	if layout.get("sparse",false):
		var ceiling_tiles:=covered.duplicate()
		if opening:
			for y in range(draft.steps.position.y,draft.steps.end.y):
				for x in range(draft.steps.position.x,draft.steps.end.x):ceiling_tiles.erase(Vector2i(x,y))
		lid.mesh=Envelope.ceiling(ceiling_tiles,Vector2i(layout.width,layout.height),WALL_HEIGHT+.026) if ceiling_tiles else null
		lid.position=Vector3.ZERO
		return not ceiling_tiles.is_empty()
	if opening or not covered.is_empty():
		var tiles:=covered.duplicate()
		# A full storey overhead supplies the ceiling of an open building
		# site as well, minus the exact same four cells as the upper floor.
		if opening:
			for y in int(layout.height):
				for x in int(layout.width):
					var cell:=Vector2i(x,y)
					if draft.steps.has_point(cell):tiles.erase(cell)
					else:tiles[cell]=true
		lid.mesh=Envelope.ceiling(tiles,Vector2i(layout.width,layout.height),WALL_HEIGHT+.026)
		lid.position=Vector3.ZERO
	elif layout.get("buildSite",false) and layout.walls.is_empty():
		lid.mesh=null
		return false
	elif not lid.mesh is BoxMesh or lid.mesh.size!=Vector3(map_size.x,.06,map_size.y):
		var ceiling:=BoxMesh.new()
		ceiling.size=Vector3(map_size.x,.06,map_size.y)
		var plaster:=StandardMaterial3D.new()
		plaster.albedo_color=Color("e2d6bf")
		plaster.roughness=.94
		ceiling.material=plaster
		lid.mesh=ceiling
		lid.position=Vector3(map_size.x*.5,WALL_HEIGHT+.026,map_size.y*.5)
	return true

func place_lights(layout:Dictionary) -> void:
	super.place_lights({"objects":[]})
	switches.build(layout)
	switches.visible=eye_view
	for finish in dark_floors.get(current_level,{}):
		var tile:Variant=switches.circuits.find_key(finish)
		if tile!=null:switches.set_on(tile,false)
	if not canopy.get_child_count():canopy.add_child(MeshInstance3D.new())
	var lid:=canopy.get_child(0) as MeshInstance3D
	var has_upper:=through_stairs or (draft.level==0 and draft.steps.has_area())
	_ceiling(lid,layout,covered_tiles,has_upper)
	# A standalone ceiling ends 56 mm above the wall. Leave 44 mm
	# below the shared datum for the upstairs finish and move the
	# diffusers and their lights by the same amount as the plaster.
	var drop:=.10 if suspended_floor or (live_address and has_upper) else 0.
	canopy.position.y=-drop
	var lit_tiles:Dictionary=switches.circuits
	if open_site:
		lit_tiles={}
		for tile in covered_tiles:
			if switches.circuits.has(tile):lit_tiles[tile]=switches.circuits[tile]
	var lighting:=switches.ceiling_layout(Vector2i(layout.width,layout.height),draft.steps,lit_tiles,switches.controls)
	var points:Array[Vector2i]=lighting.points
	var regular:int=lighting.regular
	while canopy.get_child_count()>1+points.size():canopy.get_child(-1).free()
	for i in points.size():
		var tile:=points[i]
		var point:Vector3=Vector3(tile.x+.5,0,tile.y+.5)*.5+Vector3.UP*(WALL_HEIGHT-.038)
		_downlight(point-Vector3.UP*drop,Color("ffeccf"),1.76 if i<regular else 1.,4.1 if i<regular else 3.4,53. if i<regular else 37.)
		overhead.back().set_meta("tile",tile)
		if canopy.get_child_count()<=i+1:
			var lamp:=MeshInstance3D.new()
			var diffuser:=CylinderMesh.new()
			diffuser.top_radius=.183
			diffuser.bottom_radius=.152
			diffuser.height=.038
			diffuser.material=diffusers
			lamp.mesh=diffuser
			canopy.add_child(lamp)
		canopy.get_child(i+1).position=point+Vector3.UP*.018
	_configure_fixtures()

func _configure_fixtures() -> void:
	super._configure_fixtures()
	var quality:=int(Video.values.get("shadows",2)) if eye_view else 0
	shadow_slots=SHADOW_SLOTS[quality]
	if quality!=3:fixed_shadows.clear()
	Raster.configure(viewport_3d,SHADOW_ATLAS[quality])
	if not eye_view:
		# Direct sun reaches the whole cutaway already.
		for lamp in overhead:lamp.hide()
		_update_shadows(true)
		if renderer:renderer.strokes.set_shader_parameter("rim_gain",1.)
	else:rebound()

# Rank the lit part of a room. A window can be several metres behind the
# stairs it lights. Stepping back from the stairs mustn't cost it its map.
func _pool(light:Light3D) -> Vector3:
	var source:=light.global_position
	if light is SpotLight3D:
		var axis:Vector3=-light.global_basis.z.normalized()
		# Stop at worktop height or the end of a short fixture's beam.
		return source+axis*clampf((source.y-.45)/maxf(.01,-axis.y),0.,light.spot_range*.83)
	return source

func _update_shadows(force:=false,observer:Camera3D=null,delta:=0.) -> void:
	if not shadow_slots:
		Raster.clear(shadow_lights)
		shadow_choices.clear()
		shadow_targets.clear()
		shadow_focus=Vector3.INF
		shadow_fading=false
		return
	var camera:Camera3D=observer if observer else lens
	# Door handoff can briefly detach the entire block during a resize.
	if not camera.is_inside_tree():return
	var eye:Vector3=camera.global_position
	var gaze:Vector3=-camera.global_basis.z
	var first:=not shadow_focus.is_finite()
	var quality:=int(Video.values.get("shadows",2))
	if quality==3 and not prepared_room and approach not in [Approach.CAMERA,Approach.SHADOWS]:fixed_shadows.ensure(self)
	var reach:float=SHADOW_REACH[quality]
	if force or shadow_focus.distance_squared_to(eye)>.4*.4 or shadow_gaze.dot(gaze)<.985:
		shadow_focus=eye
		shadow_gaze=gaze
		shadow_choices.clear()
		var scores:Array[float]=[]
		for light in ray_lights:
			if not light.visible or light.light_energy<=0.:continue
			var offset:Vector3=_pool(light)-eye
			var distance:float=offset.length()
			if distance>=reach:continue
			# Keep close work surfaces, then prefer shadows ahead of the
			# camera. Retain the incumbent when two fixtures nearly tie.
			var facing:=gaze.dot(offset)/maxf(.01,distance)
			var keep:=shadow_lights.has(light)
			if distance>5.5 and facing<(.36 if keep else .42):continue
			var weight:=lerpf(1.,.18,smoothstep(-.2,.84,facing))
			var score:float=(offset.length_squared()+.25)*weight*(.67 if keep else 1.)/minf(light.light_energy,1.)
			var slot:=scores.bsearch(score)
			if slot>=shadow_slots:continue
			scores.insert(slot,score)
			shadow_choices.insert(slot,light)
			if scores.size()>shadow_slots:
				scores.pop_back()
				shadow_choices.pop_back()
		var remaining:=shadow_slots
		var i:=0
		while i<shadow_choices.size():
			var cost:=Raster.cost(shadow_choices[i])
			if cost>remaining:shadow_choices.remove_at(i)
			else:
				remaining-=cost
				i+=1
	elif not shadow_fading and shadow_fade_eye==eye:return
	shadow_fade_eye=eye
	shadow_targets.clear()
	for light in shadow_choices:
		shadow_targets[light]=1.-smoothstep(reach*.8,reach,_pool(light).distance_to(eye))
	var limit:int=shadow_slots+(Raster.OVERLAP if quality==3 else 0)
	shadow_fading=Raster.advance(shadow_lights,shadow_choices,shadow_targets,limit,delta,force or first)
	if quality==3:
		if force:fixed_shadows.refresh()
		fixed_shadows.follow(shadow_lights)

func outdoor_light(service:Dictionary) -> void:
	conditions=service
	rebound()

func switch_lights(on:bool,blinds:Dictionary) -> void:
	switches.set_all(on)
	dark_floors[current_level]={}
	if not on:
		for finish in switches.circuits.values():dark_floors[current_level][finish]=true
	shades_changed(blinds)

func toggle_lights(tile:Vector2i) -> bool:
	var on:=not switches.is_on(tile)
	switches.set_on(tile,on)
	var finish:String=switches.circuits[tile]
	if not dark_floors.has(current_level):dark_floors[current_level]={}
	if on:dark_floors[current_level].erase(finish)
	else:dark_floors[current_level][finish]=true
	rebound()
	return on

func shades_changed(blinds:Dictionary) -> void:
	lowered.clear()
	for blind in blinds.values():
		if is_instance_valid(blind):lowered[blind.get_meta("bay")]=true
	rebound()

# Recompute only on a switch, blind, lamp, quality or room change. Window
# light belongs to the street's time and weather, independent of the circuit.
func rebound() -> void:
	if not eye_view:return
	weather._sample(conditions)
	var glazing:=0.
	for light in weather.windows:
		var bays:Array=light.get_meta("bays",[])
		if bays.is_empty():continue
		var open:=float(bays.size())
		for bay in bays:
			if lowered.has(bay):open-=.94
		glazing+=open
		light.light_energy*=open/bays.size()
		light.visible=light.light_energy>.003
	var high:=int(Video.values.get("lighting",2))>0
	var trace:=camera_active() and (Video.rt_mask()&1)!=0
	ray_lights.clear()
	var lit:=0
	for i in overhead.size():
		var light:SpotLight3D=overhead[i]
		var on:bool=switches.is_on(light.get_meta("tile"))
		light.visible=on and high
		if on:lit+=1
		canopy.get_child(i+1).material_override=null if on else unlit
		if light.visible:ray_lights.append(light)
	ceiling_on=lit>0
	for light in weather.windows:
		if light.visible:ray_lights.append(light)
	# Retain sky and a little room fill alongside the hardware bounce. Low
	# quality has no ceiling spots, so ambient supplies their entire share.
	var coverage:=float(lit)/maxi(1,overhead.size())
	var electric:=(.115 if trace else .147 if high else .31)*coverage
	var local:=0.
	for model in furnishings.get_children():
		var bulb:=model.get_node_or_null("InUse/Bulb") as OmniLight3D
		if model.has_meta("shade_lit"):
			model.get_node("Shade").material_override=model.get_meta("shade_lit") if bulb and bulb.visible else null
		if bulb and model.visible and bulb.visible:
			ray_lights.append(bulb)
			local+=.009 if trace else .013
	var daylight:float=weather.daylight*(1.-.46*weather.cloud-.26*weather.rain)
	var fill:float=.009+.032*daylight*clampf(glazing*2.4/maxf(map_size.x*map_size.y,1.),0.,1.)
	if open_site and not covered_tiles:fill=.066+.47*daylight
	var warm:=electric+minf(local,.045)
	lens.environment.ambient_light_color=weather.bounce.lerp(Color("ffe5c5"),.78*warm/(warm+fill))
	lens.environment.ambient_light_energy=fill+warm
	# The screen-space glint has no surface lighting of its own. Keep the
	# ink dark when the room is dark. A bedside lamp mustn't add a bright
	# outline on every piece of furniture at the far end of the room.
	renderer.strokes.set_shader_parameter("rim_gain",smoothstep(.03,.129,fill+.12*coverage))
	light_revision+=1
	_update_shadows(true)

func perspective(first:bool) -> void:
	if not first:
		_clear_landing()
		leave_stairs()
	if is_instance_valid(spiral):spiral.mesh=stairs.spiral(draft.level>0,WALL_HEIGHT,not first,false,through_stairs)
	if first and not live_address and not scenery.get_child_count():
		load_supplies()
		scenery.rebuild(self,{"id":draft.state.home.listingId},map_size)
		scenery.illuminate(weather)
	canopy.visible=first and has_ceiling()
	if is_instance_valid(front_leaf):front_leaf.visible=first
	switches.visible=first
	scenery.visible=first
	if first and eye_view and player_visit:rebound()
	eye_level(first)
	if first:
		Walking.standing_lens(lens)
		motion.snap()
		eye_camera()
	else:
		lens.projection=Camera3D.PROJECTION_ORTHOGONAL
		lens.keep_aspect=Camera3D.KEEP_WIDTH
		lens.near=.05
		refresh_camera()
	# A staged room can retain its projection and its screen dimensions.
	# Re-evaluate camera ownership even without a resize or projection change.
	_camera_visibility()

func eye_camera() -> void:
	var point:=motion.camera_point()
	lens.position=seated_eye if seated_eye else Vector3(point.x*.5,Walking.EYE,point.y*.5)
	if stairs.walking():lens.position.y+=stairs.elevation(draft.level,WALL_HEIGHT)
	if eye_view and not stacked_address and draft.steps.has_area():_near_landing(point)
	# Camera3D drops inherited scale. Keep pitch identical through a
	# compressed legacy frame, including the first frame across the door.
	lens.basis=room.basis.inverse()*room.basis.orthonormalized()*Basis.from_euler(Vector3(pitch,yaw,0))
	_update_shadows()
	renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*sunlight.basis.z)

func _clear_landing() -> void:
	for preview in landing_views.values():
		if is_instance_valid(preview):preview.free()
	landing_views.clear()
	_landing=null
	_landing_index=-1

func _near_landing(point:Vector2) -> void:
	# At a through landing both flights can be seen. Crossing the centre
	# of a tread must not destroy the level the player just came from.
	var offset:=point-Vector2(draft.steps.get_center())
	if not stairs.walking() and offset.length_squared()>(36. if _landing_index>=0 else 25.):
		if _landing_index>=0:_clear_landing()
		return
	var next:=current_level+1 if current_level==0 else current_level-1
	if stairs.walking():next=stairs.lower+int(current_level==stairs.lower)
	elif through_stairs and offset.x>=(-.16 if _landing_index>current_level else .16):next=current_level+1
	if next==_landing_index or next<0 or next>=draft.floors.size():return
	_landing_index=next
	if not landing_views.has(next):landing_views[next]=landing_view(next)
	_landing=landing_views[next]
	if through_stairs:
		var opposite:=2*current_level-next
		if not landing_views.has(opposite):landing_views[opposite]=landing_view(opposite)

func _landing_plan(index:int) -> int:
	return hash([draft.floors[index],draft.steps,draft.floors.size(),doorway_fit])

func landing_view(next:int) -> Node3D:
	var preview:=Node3D.new()
	preview.set_meta("landing_plan",_landing_plan(next))
	preview.name="NextLanding" if next>current_level else "PreviousLanding"
	preview.position.y=(next-current_level)*WALL_HEIGHT
	room.add_child(preview)
	var plan:Dictionary=draft.floors[next]
	var skins:=_skins(plan,next,true)
	place_walls(skins.walls,{},null,preview)
	var cells:Array=skins.cells
	if next:cells=cells.filter(func(cell):return not draft.steps.has_point(Vector2i(cell.x,cell.y)))
	FloorTiles.new().advance(self,cells,0,preview)
	var shaft:=Vector2(draft.steps.get_center())
	for obj in plan.objects:
		var r:=draft.footprint(obj)
		if r.get_center().distance_squared_to(shaft)>144.:continue
		var model:=art.place(self,preview,draft.catalog[obj.definitionId],true)
		position_piece(model,r,obj.rotation)
	if next>0:
		var continuation:=MeshInstance3D.new()
		continuation.mesh=stairs.spiral(next==draft.floors.size()-1,WALL_HEIGHT,false,true,false)
		continuation.material_override=art.paint
		continuation.position=Vector3(shaft.x*.5,-WALL_HEIGHT if next<current_level else 0.,shaft.y*.5)
		preview.add_child(continuation)
	if next>current_level:
		var lid:=MeshInstance3D.new()
		var covered:=Envelope.covered(plan) if plan.get("buildSite",false) else {}
		if (not plan.get("buildSite",false) or covered or next<draft.floors.size()-1) and _ceiling(lid,plan,covered,next<draft.floors.size()-1):preview.add_child(lid)
		else:lid.free()
	return preview

func leave_stairs() -> void:
	if not stairs.walking():return
	stairs.leave()
	motion.position=Vector2(draft.landing if draft.steps.has_area() else draft.entry)+Vector2(.5,.5)
	motion.snap()
	if eye_view:eye_camera()

func _climb(delta:float,walk:Vector2) -> void:
	# Use the tangent of the rail as the forward axis. Holding forward
	# follows the bend. Letting go stops, walking back retraces each tread.
	var push:=-walk.rotated(stairs.facing-yaw).y
	if absf(push)<.001:return
	var travel:float=clampf(delta,0.,.1)*float(motion.map.speed)*.35/stairs.LENGTH
	var previous:float=stairs.progress
	stairs.progress=clampf(previous+push*travel,0.,1.)
	var next:=stairs.storey(WALL_HEIGHT)
	var heading:=stairs.turn()
	motion.position=stairs.point()
	motion.snap()
	yaw+=heading-stairs.facing
	stairs.facing=heading
	if next!=draft.level:
		if floor_crossed.has_connections():floor_crossed.emit(next)
		else:
			draft.select_level(next)
			refresh()
		# A modal save or conflicting edit may have preempted this frame.
		if next!=draft.level:
			leave_stairs()
			return
	if stairs.progress<=0. or stairs.progress>=1.:stairs.leave()
	eye_camera()

func advance(delta:float,walk:=Input.get_vector("move_left","move_right","move_up","move_down"),allow_stairs:=true) -> bool:
	if stairs.walking():
		_climb(delta,walk)
		return false
	var direction:=walk.rotated(-yaw)
	if motion.advance(direction,delta):eye_camera()
	if direction.is_zero_approx():return false
	# Approach only through the reserved landing. Side and back walls keep
	# their ordinary collision, including when moving along the shaft.
	var reach:float=float(motion.map.speed)/motion.HZ
	if allow_stairs and eye_view and not seated_eye and stairs.start(draft.steps,draft.level,draft.floors.size(),motion.position,-direction.y,.3301+reach):
		exit_door=Vector2i(-1,-1)
		motion.snap()
		eye_camera()
		return false
	if draft.level:return false
	reach+=.3501
	for key:Vector2i in exits:
		var normal:=Vector2(Draft.SIDES[key.x])
		var offset:Vector2=exits[key]-motion.position
		if direction.dot(normal)>.3 and absf(offset.dot(normal))<=reach and absf(offset.cross(normal))<.84/doorway_fit:
			exit_door=key
			return true
	return false

func look(delta:Vector2) -> void:
	yaw-=delta.x*Walking.LOOK
	pitch=clampf(pitch-delta.y*Walking.LOOK,-1.42,1.23)
	eye_camera()

func grid(pixel:Vector2) -> Vector2:
	if eye_view and pitch>=-.045:return Vector2(-100,-100)
	var p:=on_floor(pixel)
	return Vector2(p.x,p.z)*2.

func wall_distance() -> float:
	if not eye_view:return INF
	return _obstruction(lens.position,-lens.basis.z.normalized())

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

func points_at_stairs(pixel:Vector2) -> bool:
	if not draft.steps.has_area() or eye_view:return false
	var uv:=pixel*Vector2(viewport_3d.size)/size.max(Vector2.ONE)
	return stair_distance(lens.project_ray_origin(uv),lens.project_ray_normal(uv))<INF

func preview_stairs(at:Vector2i,paint:Material=null) -> void:
	if not is_instance_valid(spiral):return
	spiral.position=Vector3(at.x+1,0,at.y+1)*.5
	spiral.material_overlay=paint

func pick(pixel:Vector2) -> Dictionary:
	var uv:=pixel*Vector2(viewport_3d.size)/size.max(Vector2.ONE)
	var origin:Vector3=room.to_local(lens.project_ray_origin(uv))
	var ray:Vector3=(room.global_basis.inverse()*lens.project_ray_normal(uv)).normalized()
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
	var origin:Vector3=room.to_local(lens.project_ray_origin(uv))
	var ray:Vector3=(room.global_basis.inverse()*lens.project_ray_normal(uv)).normalized()
	return target_from(origin,ray,wall_distance(),seat)

func target_from(origin:Vector3,ray:Vector3,wall:float,seat:="") -> Dictionary:
	# Only the TV remote is available while seated.
	var best:=minf(8. if seat else 2.65,wall)
	var selected:Dictionary={}
	var distance:=stair_distance(origin,ray)
	if not seat:best=minf(best,distance)
	for obj in draft.plan.objects:
		if obj.id==seat:continue
		var hit:Variant=targets[obj.id].intersects_ray(origin,ray)
		if hit!=null and origin.distance_to(hit)<best:
			best=origin.distance_to(hit)
			selected=obj
		if draft.catalog[obj.definitionId].category=="dresser":
			# Follow the moving pull without enlarging the placement footprint
			# or blocking the empty space below the open drawer.
			var drawer:=furnishings.get_node(str(obj.id)+"/Drawer") as MeshInstance3D
			var bounds:AABB=room.global_transform.affine_inverse()*drawer.global_transform*drawer.get_aabb()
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
	if original:
		original.hide()
		ray_layout+=1
		if original.has_node("InUse/Bulb"):rebound()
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
		if original:
			original.show()
			ray_layout+=1
			if original.has_node("InUse/Bulb"):rebound()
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
	var cols:=mini(5,definitions.size())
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

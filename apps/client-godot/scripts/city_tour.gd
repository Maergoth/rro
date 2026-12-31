extends RefCounted
## A furnished address shares the city camera, world and physical threshold.
## Floor views supply their real meshes and collision, without editors, local
## camera rendering, simulation ticks or a scene swap at the entrance.
const Block=preload("res://scripts/commute_block.gd")
const Room=preload("res://scripts/home_room.gd")
const Interactions=preload("res://scripts/home_interactions.gd")
const Facade=Block.Facade
const HEIGHT:=Facade.STOREY
const HALF_OPEN:=.32
const SHOULDER:=.31
var rooms:Array[Room]=[]
var frame:Transform3D
var inverse:Transform3D
var bounds:Rect2
var door:Vector2
var side:float
var lateral:=false
var base:float
var height:float
var turn_delta:=0.
var open_ground:=false
var occupied_site:=""
var resident:Dictionary={}
var site_levels:Array=[]

func locate(block:Block,place:Dictionary) -> Vector2i:
	var span:=Facade.plot_size(place)
	# Each tower flat is a replaceable child of the permanent stair core.
	if block.get_parent() is Block:block=block.get_parent()
	site_levels=place.snapshot.levels if place.has("foundation") else []
	side=place.facing
	lateral=block.basis.z.x>.5
	frame=block.transform*Facade.to_street(place,span,0,Block.door_offset(place),place.exterior)
	inverse=frame.affine_inverse()
	base=frame.origin.y
	open_ground=not place.has("apartmentFloor")
	height=base
	door=point(Vector2(floori(span.x*.5)+.5,span.y))
	bounds=Rect2(point(Vector2.ZERO),Vector2.ZERO).expand(point(span))
	return span

func contains(p:Vector2,level:float) -> bool:
	if site_levels:
		var floor_index:=roundi((level-base)/HEIGHT)
		if floor_index<0 or floor_index>=site_levels.size() or not bounds.has_point(p):return false
		var info:Dictionary=site_levels[floor_index]
		if not info.has("gaps"):return true
		var tile:=local(p)
		for r in info.get("cover",[]):
			if Rect2(r[0],r[1],r[2],r[3]).has_point(tile):return true
		return false
	return bounds.grow(.05).has_point(p) and level>=base-.24 and level<=base+HEIGHT*maxi(0,rooms.size()-1)+.24

# A streamed approach builds one floor at a time in a private viewport.
# Only complete rooms join the shared world and the walking solver.
var room_span:Vector2i
var state:Dictionary
const Furnishing=preload("res://scripts/home_furnishing_batch.gd")
var partial:Room
var batch:Furnishing
var cursor:=0
var count:=0

func begin(block:Block,place:Dictionary,home:Dictionary) -> void:
	room_span=locate(block,place)
	occupied_site=home.get("siteId","")
	if occupied_site and home.get("ownerId"):
		resident={"ownerId":home.ownerId,"siteId":occupied_site,"version":home.version,"street":true}
	state={"exterior":place.exterior,"home":{"layout":home.layout,"tenure":"preview","siteId":place.id},
		"version":1,"inventory":[],"furniture":home.furniture}
	# Replace the first floor's window proxy once. For manors the upper
	# storey was also reserved at facade creation. Other flats stay opaque.
	block.reveal(place.id,true)
	count=home.snapshot.levels.size()

func mount(city,block:Block,place:Dictionary,home:Dictionary) -> void:
	begin(block,place,home)
	while rooms.size()<count:advance(city,block,0)
	publish(city)

func publish(city) -> void:
	for view in rooms:
		# Keep the old scenario alive until Godot removes the viewport mask.
		var previous:World3D=view.viewport_3d.world_3d
		if previous!=city.get_world_3d():view.viewport_3d.world_3d=city.get_world_3d()

# The staged block is freed at the end of the frame. Release any outstanding
# CPU work while the tour still owns the worker receivers. The exit signal
# also covers a district leaving the scene during the approach.
func close_batch() -> void:
	if batch:
		if is_instance_valid(partial) and partial.tree_exiting.is_connected(batch.cancel):
			partial.tree_exiting.disconnect(batch.cancel)
		batch.cancel()
		batch=null
	partial=null

func advance(city,block:Block,until:int) -> bool:
	var i:=rooms.size()
	var view:=partial
	if not view:
		view=Room.new(city.parcels.furnishing_art)
		view.live_address=true
		view.suspended_floor=not open_ground or i>0
		view.stacked_address=true
		view.entry_paint=state.exterior
		view.weather.own_sky=false
		view.process_mode=Node.PROCESS_MODE_DISABLED
		view.hide()
		# Prepare the street sample count before adding any surfaces. The
		# private room never draws, but its meshes will join that viewport.
		view.viewport_3d.msaa_3d=city.get_viewport().msaa_3d
		block.add_child(view)
		view.viewport_3d.render_target_update_mode=SubViewport.UPDATE_DISABLED
		view.viewport_3d.size=Vector2i(2,2)
		view.match_site(frame.basis.x.length())
		view.library.prepared_geometry=city.parcels.shell_models.take
		view.library.relief.share_programs(city.parcels.shell_models.programs)
		# A viewport and its material library can spend the entire slice.
		# Keep ownership in the staged block even before any workers start.
		if until:
			partial=view
			cursor=0
			if Time.get_ticks_usec()>=until:return false
	if not view.draft:
		var started:=Time.get_ticks_usec()
		var draft:=Room.Draft.new()
		draft.setup(state)
		draft.select_level(i)
		if until:
			view.setup(draft,true,true)
			Room.Hitches.record(&"home_plan",started)
			if Time.get_ticks_usec()>=until:return false
		else:
			view.setup(draft)
			view.perspective(true)
	if until:
		if not batch:
			var started:=Time.get_ticks_usec()
			batch=Furnishing.new()
			batch.prepare(view,city.parcels.shell_models)
			Room.Hitches.record(&"home_prefetch",started)
			view.tree_exiting.connect(batch.cancel,CONNECT_ONE_SHOT)
			return false
		if not batch.models.load_shell(batch.cache,until):
			# A model worker can still be reading the next panel. Spend
			# the rest of this slice advancing the two texture jobs.
			if Time.get_ticks_usec()<until:view._surfaces.advance(view.library.relief,until)
			return false
		if not view.start_approach(until):return false
		if view.prepared_room:
			if not view.furnish_slice(maxi(1,until-Time.get_ticks_usec())):return false
			if Time.get_ticks_usec()>=until:return false
		if not batch.install(view,until):return false
		var items:Array=view.draft.plan.objects
		while cursor<items.size():
			if not batch.place(view,items[cursor],until):return false
			cursor+=1
			if Time.get_ticks_usec()>=until:return false
		if not view.finish_approach(until):return false
		close_batch()
	view.library.prepared_geometry=Callable()
	# Continue the normal wall and furniture solver over the edge of a
	# deed. An unfinished yard or a side door has no invisible boundary.
	if i==0 and open_ground:
		view.motion.map.pad=[[-1.,-1.,room_span.x+1.,room_span.y+1.]]
	# A complete adjacent room owns its ceiling, furniture and stairs,
	# so the single-floor editor's temporary landing is unnecessary.
	view._clear_landing()
	if view.spiral:
		# One ascending flight per physical storey. Only the roof level
		# ends with just the guard rail and cap.
		view.spiral.mesh=view.stairs.spiral(i>0,HEIGHT,false,true,view.through_stairs)
	view.room.transform=frame.translated(Vector3.UP*(HEIGHT*i))
	view.lens.environment.sky=city.exterior.sky
	view.lens.environment.background_mode=Environment.BG_SKY
	view.outdoor_light(city.clock)
	view.renderer.hide()
	for piece in view.walls:
		piece[0].visible=true
		if not piece[2]:Block.Radiance.caster(piece[0])
	rooms.append(view)
	if rooms.size()==count:state={}
	return rooms.size()==count

# Pick through the same walkable floor, furniture bounds and wall blockers as
# the home editor. Public tours may inspect the room, never use a resident’s rail.
func furnishing(camera:Camera3D,level:float,seat:="") -> Dictionary:
	if not resident:return {}
	var floor_index:=roundi((level-base)/HEIGHT)
	if floor_index<0 or floor_index>=rooms.size() or absf(level-base-floor_index*HEIGHT)>.24:return {}
	var view:=rooms[floor_index]
	if not is_instance_valid(view) or view.is_queued_for_deletion():return {}
	var origin:=view.room.to_local(camera.global_position)
	var ray:Vector3=(view.room.global_basis.inverse()*-camera.global_basis.z).normalized()
	var piece:=view.target_from(origin,ray,view._obstruction(origin,ray),seat)
	if piece.get("kind")!="furniture":return {}
	var def:Dictionary=view.draft.catalog[piece.definitionId]
	var kind:String=def.category
	var model:Node3D=view.placements[piece.id].model
	if kind not in ["wardrobe","bed","chair","sofa","armchair"]:
		kind=Interactions.action_for(piece.definitionId,def)
		if kind not in ["tv","dresser","washer","sink","toilet","floor-lamp","nightstand","shower","bath",
				"fridge","range","table-two","coffee-table","plants"] and kind not in Interactions.ParlorArt.SIZES:return {}
		if kind=="toilet" and model.has_node("InUse"):return {}
	if seat and kind not in ["table-two","coffee-table"] and (kind!="tv" or not model.has_node("InUse/Screen")):return {}
	return {"kind":kind,"model":model,"room":view,"visit":resident,"item":piece}

func point(cell:Vector2) -> Vector2:
	var p:=frame*Vector3(cell.x*.5,0.,cell.y*.5)
	return Vector2(p.x,p.z)

func local(p:Vector2) -> Vector2:
	var q:=inverse*Vector3(p.x,base,p.y)
	return Vector2(q.x,q.z)*2.

func aligned(delta:Vector2) -> Vector2:
	return Vector2(-delta.y,delta.x) if lateral else delta

func tick(p:Vector2,level:float,dt:float,camera:Camera3D) -> void:
	var offset:=aligned(p-door)*side
	var near:=absf(level-base)<.28 and absf(offset.x)<.8 and absf(offset.y)<1.55
	var leaf:=rooms[0].front_leaf
	if leaf and (near or leaf.angle>0.):leaf.swing(near,dt)
	if camera and bounds.grow(42.).has_point(p):
		for view in rooms:view._update_shadows(false,camera,dt)

# null lets the normal street solver handle outdoor steps. The ordinary
# building solid remains active for vehicles and at every other wall.
func walk(p:Vector2,step:Vector2,previous:float) -> Variant:
	turn_delta=0.
	var next:=p+step
	var shaft:=rooms[0].stairs
	var inside:=bounds.has_point(p)
	if not inside and not bounds.grow(SHOULDER).has_point(next):
		if shaft.walking():shaft.leave()
		return null
	if shaft.walking():return climb(step)
	var i:=roundi((previous-base)/HEIGHT)
	if i<0 or i>=rooms.size() or absf(previous-base-i*HEIGHT)>.24:return null
	height=previous
	var ahead:=aligned(next-door)*side
	var offset:=aligned(p-door)*side
	if not inside or offset.y>-.2 or ahead.y>-.2:
		# Test the widened physical doorway instead of the original
		# half-metre tile gap at the ends of the adjacent wall segments.
		if i==0 and rooms[0].front_leaf and maxf(absf(ahead.x),absf(offset.x))<=HALF_OPEN and ahead.y<SHOULDER and minf(offset.y,ahead.y)>-.4 and offset.y<.52:
			if rooms[0].front_leaf.angle<.8:return p
			# Follow the sill from the street or apartment landing instead
			# of snapping the eye up to the indoor slab at the collision line.
			height=base-Facade.FLOOR*smoothstep(0.,SHOULDER,ahead.y)
			return next
		if i!=0 or not open_ground:
			if not inside:return null
			if ahead.y>-.2:return p
	var view:=rooms[i]
	var solver:=view.motion
	solver.position=local(p)
	var target:=local(next)
	var delta:=target-solver.position
	if shaft.start(view.draft.steps,i,rooms.size(),solver.position,-delta.normalized().y,.331+delta.length()):
		return climb(step)
	if i and site_levels:
		var cell:=Vector2i(target.floor())
		if not view.draft.limit.has_point(cell) or view.draft.cell_at(view.draft.plan,cell.x,cell.y).get("unfinished",false):return p
	if not solver.allowed(target):return p
	height=base+i*HEIGHT
	if i==0 and open_ground:
		var distance:=next.distance_to(next.clamp(bounds.position,bounds.end))
		height-=Facade.FLOOR*smoothstep(0.,SHOULDER,distance)
	return next

func climb(step:Vector2) -> Vector2:
	var shaft:=rooms[0].stairs
	var push:=-aligned(step).rotated(shaft.facing).y*side
	shaft.progress=clampf(shaft.progress+push/shaft.LENGTH,0.,1.)
	height=base+shaft.elevation(0,HEIGHT)
	turn_delta=shaft.turn()-shaft.facing
	shaft.facing=shaft.turn()
	var p:=point(shaft.point())
	if shaft.progress<=0. or shaft.progress>=1.:shaft.leave()
	return p

extends RefCounted
## A physical address and each occupied apartment have separate identities.
## Sign, path, shell and room all read the same surveyed front door.
const Block=preload("res://scripts/commute_block.gd")
const Garden=preload("res://scripts/city_garden.gd")
const Frontage=preload("res://scripts/city_frontage.gd")
const Tour=preload("res://scripts/city_tour.gd")
const Tower=preload("res://scripts/city_tower.gd")
const Realty=preload("res://scripts/street_realty.gd")
const Art=preload("res://scripts/scenery.gd")
var realty:=Realty.new()
# Furniture meshes are shared by catalogue ID within this district. Each
# room retains its own instances, lighting, door state and collision.
var furnishing_art:=Tour.Furnishing.district_art()
var shell_models:=Tour.Furnishing.Shells.new()
var tenants:={}
var tours:={}
var exits:={}
var refits:={}
var previews:={}
var requested_tour:=""
var built:={}
var landings:={}
var tower_layers:={}
var shell_revision:=0
var last_height:=INF
var boards:={}
var parcels:={}
var large:Array=[]
var commercial:Array=[]
var riding:=false
var sliced:=false
var staging:Dictionary={}
var last_position:=Vector2.INF
var queued:Array[Dictionary]=[]
var pending_boards:Array[Dictionary]=[]
var retired:Array[String]=[]
const SLICE_US:=1100
# Keep room to start an indivisible facade or mesh upload. Let the
# survey, signs and retiring blocks use this tick when already busy.
const DRIVE_RESERVE_US:=800
var window:Survey
var preparing:Survey

# A start away from home can leave these programs untouched until the
# first furnished floor joins the street. Submit the real meshes in the
# district's existing one-shot preview. The preview owns no address,
# lights or interactions. Its nightstand mesh is reused at the first home.
func prime_home(city,preview:Camera3D,venue:Node) -> void:
	if city.tours or not city.houses.has("studio"):return
	for fixture:Dictionary in city.houses.studio.furniture:
		if fixture.id!="nightstand":continue
		furnishing_art.refresh_surfaces(venue.library.relief)
		var lamp:=furnishing_art.place(venue,preview,fixture,true)
		lamp.scale=Vector3.ONE*.22
		lamp.position=Vector3(-.28,-.08,-.67)
		break
	var ceiling:=MeshInstance3D.new()
	ceiling.mesh=Block.Facade.Switches.diffuser()
	ceiling.position=Vector3(.23,.12,-.72)
	preview.add_child(ceiling)
	var basin:=Node3D.new()
	Tour.Room.HomeArt.Water.mount_pool(basin)
	basin.rotation.x=PI*.5
	basin.position=Vector3(.15,-.08,-1.1)
	preview.add_child(basin)
	preview.add_child(Block.Facade.sample_pane())

# Only the static survey is prefetched. Ownership, tour state, proximity,
# floors and cancellation still use the current position on the main thread.
# Keep one complete window while preparing at most one replacement.
class Survey:
	const MARGIN:=32.
	const RETAIN:=42.
	const HOME:=185.
	const MANOR:=520.
	const BOARD:=82.
	var center:Vector2
	var lots:Array[Dictionary]=[]
	var signs:Array[Dictionary]=[]
	var pages:Array[Array]=[]
	var cursor:=0

	func _init(origins:Dictionary,large:Array,at:Vector2) -> void:
		center=at
		# Ordinary deeds are indexed by their minimum corner, up to 100m
		# from the opposite edge. Estates and the outer belt are separate.
		var reach:Vector2=Vector2.ONE*(HOME+RETAIN+MARGIN)
		var low:=Vector2i(((at-reach-Vector2.ONE*100.)/160.).floor())
		var high:=Vector2i(((at+reach)/160.).floor())
		pages.append(large)
		for z in range(high.y,low.y-1,-1):
			for x in range(high.x,low.x-1,-1):
				var page:Array=origins.get(Vector2i(x,z),[])
				if page:pages.append(page)

	func advance(until:int) -> bool:
		while pages:
			var page:Array=pages.back()
			while cursor<page.size():
				var lot:Dictionary=page[cursor]
				cursor+=1
				# Use the entire yard, even on an empty plot. A newly built
				# foundation may put the closest wall well away from its centre.
				var corner:=Vector2(lot.x,lot.z)
				var edge:=center.clamp(corner,corner+Vector2(lot.width,lot.depth))
				var radius:float=(MANOR if lot.model=="manor" else HOME)+RETAIN+MARGIN
				if center.distance_squared_to(edge)<=radius*radius:lots.append(lot)
				if center.distance_squared_to(Vector2(lot.sign[0],lot.sign[1]))<=(BOARD+MARGIN)*(BOARD+MARGIN):signs.append(lot)
				if until and cursor%16==0 and Time.get_ticks_usec()>=until:return false
			pages.pop_back()
			cursor=0
		return true

func prefetch(city,at:Vector2,until:int) -> void:
	if not preparing:
		if at.distance_squared_to(window.center)<12.*12.:return
		preparing=Survey.new(city.origins,large,at)
	if preparing.advance(until):
		if at.distance_squared_to(preparing.center)<at.distance_squared_to(window.center):window=preparing
		preparing=null

func setup(city) -> void:
	window=null
	preparing=null
	var apartment:Dictionary=city.trip.unit
	var key:=Vector2i(floori(apartment.x/160.),floori(apartment.z/160.))
	if not city.origins.has(key):city.origins[key]=[]
	city.origins[key].append(apartment)
	large=city.project.lots+city.project.belt.lots
	for lot:Dictionary in city.project.ordinary:parcels[int(lot.lot)]=lot
	for lot:Dictionary in large:parcels[int(lot.lot)]=lot

func sync_homes(city,list:Array,player:=Vector2.INF) -> void:
	var fresh:={}
	for home:Dictionary in list:
		var number:=int(home.lot)
		if not parcels.has(number):continue
		if not fresh.has(number):fresh[number]={}
		var floor_index:=int(home.get("apartmentFloor",0))
		fresh[number][floor_index]=home
		if previews.get(number,{}).get("floor")==floor_index:previews.erase(number)
	for number in tenants.merged(fresh):
		if fresh.get(number)==tenants.get(number):continue
		var id:String=parcels[number].id
		remove_board(id)
		city.focus=Vector2.INF
		# A tower's permanent stairwell and closed-floor batch don't
		# depend on who lives upstairs. Only invalidate the published
		# or incoming floors that actually use the changed record.
		var before:Dictionary=tenants.get(number,{})
		var after:Dictionary=fresh.get(number,{})
		if tower_layers.has(id) and not exits.has(id):
			var affected:=false
			for index in before.merged(after):
				if before.get(index)==after.get(index):continue
				var key:=id if index<=1 else id+"/"+str(index)
				if tower_layers[id].has(key):affected=true
				elif staging.get("id")==id and staging.layers.has(key):cancel_stage()
			if not affected:continue
		if parcels[number].get("model","") in ["house","studio"] and not parcels[number].get("tower",false):
			city.low_roofs.invalidate(parcels[number])
		if staging.get("id")==id:cancel_stage()
		# While a visitor is in a unit that just changed locks, retain the
		# last room they saw until both feet clear the threshold. Subsequent
		# responses contain the public shell only.
		exits.erase(id)
		for floor_index in fresh.get(number,{}):
			if fresh[number][floor_index].accessible:continue
			var key:=id if floor_index<=1 else id+"/"+str(floor_index)
			var tour:Tour=city.tours.get(key)
			if tour and tour.contains(player,city.gallery):
				exits[id]=tour
				break
		if exits.has(id):refits.erase(id)
		elif not retain_occupied(city,id,player,before,after):clear(city,id)
	tenants=fresh

# An editor or nearby owner can change a furnished room while someone
# stands in it. Keep the old floor and collision until the complete new
# version is ready. Ownership and key changes still take effect at once.
func retain_occupied(city,id:String,player:Vector2,before:Dictionary,after:Dictionary) -> bool:
	if not player.is_finite() or not built.get(id,false):return false
	# A player on the public stairs occupies the building too. Keep the
	# full flight visible while swapping the edited flat into its layer.
	var occupied:bool=tower_layers.has(id) and city.active[id].city_bounds.has_point(player)
	var changed:Dictionary=refits.get(id,{})
	for index in before.merged(after):
		var key:=id if index<=1 else id+"/"+str(index)
		if tower_layers.has(id) and not tower_layers[id].has(key):continue
		var room:Tour=city.tours.get(key)
		if room and room.contains(player,city.gallery):occupied=true
		if before.get(index)==after.get(index):continue
		if not before.has(index) or not after.has(index):return false
		var old:Dictionary=before[index]
		var latest:Dictionary=after[index]
		if not old.accessible or not latest.accessible or old.ownerId!=latest.ownerId or old.siteId!=latest.siteId:return false
		changed[key]=true
	if not occupied:return false
	refits[id]=changed
	return true

# Only on a cold return. A saved pose can belong to a unit that changed
# hands while this character was away. Use the actual room frame so other
# landings, unlocked homes and outdoor checkpoints retain their position.
func resume(city,p:Vector2) -> Vector2:
	for number in tenants:
		var lot:Dictionary=parcels[number]
		if not built.get(lot.id,false):continue
		var block:Block=city.active[lot.id]
		for index in tenants[number]:
			var unit:Dictionary=tenants[number][index]
			if unit.accessible:continue
			var room:=Tour.new()
			room.locate(block,make_place(city,lot,unit,index,false))
			if not room.bounds.grow(Tour.SHOULDER).has_point(p):continue
			if unit.has("foundation") and not room.contains(p,city.gallery):continue
			if index>0:
				if absf(city.gallery-room.base)>.24:continue
				var stair=block.apartments_by_id[lot.id]
				city.gallery=block.position.y+index*Tour.HEIGHT
				var landing_point:Vector2=stair.point(0.,.85)
				return Vector2(landing_point.y,-landing_point.x) if lot.get("lateral",false) else landing_point
			# On large freeform builds the public sign can be hundreds of
			# metres away. Step onto the nearest clear edge of the yard.
			var edges:=room.bounds.grow(.75)
			var result:=Vector2.INF
			for edge in [edges.position,edges.end]:
				for q:Vector2 in [Vector2(edge.x,p.y),Vector2(p.x,edge.y)]:
					if q.distance_squared_to(p)<result.distance_squared_to(p) and city.clear_at(q,p):result=q
			if result.is_finite():
				city.gallery=city.ground.height_at(result)
				return result
	# Only mounted, accessible homes have a private stair solver. Leaving
	# the shared public switchbacks to floor_at() preserves their landings.
	for room:Tour in city.tours.values():
		if resume_stair(room,p,city.gallery):break
	return p

func resume_stair(room:Tour,p:Vector2,height:float) -> bool:
	if room.rooms.size()<2 or not room.bounds.has_point(p):return false
	var first:=room.rooms[0]
	return first.stairs.resume_flight(first.draft.steps,room.rooms.size(),room.local(p),(height-room.base)/Tour.HEIGHT)

func start_tour(city,data:Dictionary) -> void:
	var home:Dictionary=data.get("home",{})
	var number:=int(home.get("parcel",{}).get("lot",-1))
	if not parcels.has(number) or not data.get("tourSite"):return
	var floor_index:=int(home.get("apartmentFloor",0))
	if tenants.get(number,{}).has(floor_index):return
	previews[number]={"floor":floor_index,"snapshot":data.tourSite.snapshot,"layout":home.layout,
		"furniture":data.furniture,"exterior":data.tourSite.exterior,"accessible":true}
	requested_tour=parcels[number].id
	clear(city,parcels[number].id)
	city.focus=Vector2.INF

func remove_board(id:String) -> void:
	if boards.has(id):
		boards[id].queue_free()
		boards.erase(id)

func sign_at(city,lot:Dictionary,at:Vector2) -> void:
	var point:Vector2=city.point(lot.sign)
	if point.distance_to(at)>Survey.BOARD or boards.has(lot.id):return
	var leases:Dictionary=tenants.get(int(lot.lot),{})
	if leases.size()>=(int(lot.stories)-1 if lot.model=="studio" else 1):return
	var board:=Art.new()
	city.add_child(board)
	board.set_process(false)
	board._paint=city.paint
	board.position=city.world(point,city.ground.height_at(point))
	if lot.get("lateral",false) or lot.get("side","") in ["east","west"]:board.rotation.y=PI*.5
	var title:String={"restaurant":lot.address,"studio":"Apartments","plot":"Land","house":"House","manor":"Manor"}[lot.model]
	realty.post(board,{"point":Vector2.ZERO,"listingId":lot.model,"title":lot.get("title",title),"address":lot.address})
	board._bake(board)
	boards[lot.id]=board
	city.ground.register_block(board)

func cancel_stage() -> void:
	if not staging:return
	for tour:Tour in staging.rooms.values():tour.close_batch()
	staging.block.cancel_upload()
	staging.block.queue_free()
	staging={}

# Only a published shell covers its distant silhouette. Queued uploads
# and swaps of furnished floors leave the skyline untouched.
func publish_shell(city,id:String,block:Block) -> void:
	city.active[id]=block
	shell_revision+=1

func clear(city,id:String) -> void:
	if staging.get("id")==id:cancel_stage()
	exits.erase(id)
	refits.erase(id)
	if not city.active.has(id):return
	for key in tours.get(id,[]):city.tours.erase(key)
	tours.erase(id)
	built.erase(id)
	landings.erase(id)
	tower_layers.erase(id)
	city.retire(city.active,id)
	shell_revision+=1

func listings(city,list:Array) -> void:
	if commercial==list:return
	for lot:Dictionary in commercial:remove_board(lot.id)
	commercial=list
	city.focus=Vector2.INF

# Schedule from the latest survey, never from an old route after a turn,
# a property edit or a tow. Keep the near collision ring synchronous.
func pump(city,at:Vector2,until:int) -> void:
	if Time.get_ticks_usec()>=until:return
	if staging and staging.layers and tower_layers.has(staging.id):
		advance(city,until)
		return
	if pending_boards:sign_at(city,pending_boards.pop_back(),at)
	if Time.get_ticks_usec()>=until:return
	if retired:clear(city,retired.pop_back())
	if Time.get_ticks_usec()+(DRIVE_RESERVE_US if riding else 0)>=until:return
	if staging:
		advance(city,until)
		return
	if queued:
		var job:Dictionary=queued.pop_back()
		build(city,job.lot,job.close,true)

func advance(city,until:int) -> void:
	var shell:Block=staging.block
	if not shell.upload_ready():return
	# When driving, a single storey, frontage or batch can use a full
	# slice. Don't stack the next build on that frame simply because
	# there were a few microseconds left. Coalesce the cheap steps.
	if riding:until-=DRIVE_RESERVE_US
	while shell.parts:
		shell.assemble()
		# The full street batch upload follows the yard or tower build.
		# Even a cheap frontage can produce hundreds of instances.
		if shell.parts and shell.parts.front().get_method()==&"_bake":
			# Only the current walk-up is ahead of background packing. Outer
			# shells and all driving jobs stay at normal priority.
			if shell.parts.front().get_object()==shell and shell.prepare_upload(staging.close and not riding):return
			if riding:return
		if Time.get_ticks_usec()>=until:return
	if staging.remaining:
		if staging.get("catalogue"):
			if not staging.catalogue.ready(shell):return
			staging.erase("catalogue")
		var row:Array=staging.remaining.back()
		var key:String=row[0].id
		var layer:Block=row[3]
		if not staging.rooms.has(key):
			var tour:=Tour.new()
			tour.begin(layer,row[0],row[1])
			staging.rooms[key]=tour
		if staging.rooms[key].advance(city,layer,until):
			staging.remaining.pop_back()
		return
	var ready:=staging
	staging={}
	var id:String=ready.id
	if ready.get("recheck",false):city.focus=Vector2.INF
	if ready.layers and tower_layers.has(id):
		swap_flats(city,ready)
		refits.erase(id)
		return
	if refits.has(id):
		for key in ready.rooms:
			var prior:Tour=city.tours.get(key)
			if prior and prior.rooms[0].stairs.walking():
				resume_stair(ready.rooms[key],last_position,city.gallery)
	clear(city,id)
	var block:Block=ready.block
	city.buildings.append(block)
	city.ground.register_block(block)
	for key in ready.rooms:
		ready.rooms[key].publish(city)
		city.tours[key]=ready.rooms[key]
	tours[id]=ready.rooms.keys()
	publish_shell(city,id,block)
	built[id]=ready.close
	landings[id]=ready.landing
	if ready.layers:tower_layers[id]=ready.layers
	block.show()

# Keep the stair core, its collision, lights and the rooms on overlapping
# floors intact. Only the incoming unit and the closed-door batch are new.
# The old set stays complete, even if the player reverses during the build.
func swap_flats(city,ready:Dictionary) -> void:
	var id:String=ready.id
	var block:Block=city.active[id]
	var previous:Dictionary=tower_layers[id]
	var keys:Array=tours[id]
	for key in previous:
		if ready.layers.get(key)==previous[key]:continue
		previous[key].hide()
		previous[key].queue_free()
		if key:
			city.tours.erase(key)
			keys.erase(key)
	for key in ready.layers:
		var layer:Block=ready.layers[key]
		if layer.get_parent()==block:continue
		layer.reparent(block,false)
		if ready.rooms.has(key):
			ready.rooms[key].publish(city)
			city.tours[key]=ready.rooms[key]
			keys.append(key)
	tower_layers[id]=ready.layers
	landings[id]=ready.landing
	ready.block.queue_free()

func flat_layer(shell:Block) -> Block:
	var layer:=Block.new()
	shell.add_child(layer)
	layer.set_process(false)
	layer._paint=shell._paint
	return layer

func closed_flats(layer:Block,core:Block,id:String,floors:Array) -> void:
	Tower.closed(layer,core.apartments_by_id[id],floors)
	layer._bake(layer)

func collect_sign(city,at:Vector2,lot:Dictionary) -> void:
	var gap:=at.distance_squared_to(city.point(lot.sign))
	if gap<=Survey.BOARD*Survey.BOARD and not boards.has(lot.id):
		if sliced and gap>28.*28.:pending_boards.append(lot)
		else:sign_at(city,lot,at)

# Only a long recovery starts a street in the middle of a stream. Move
# its first row of visible exteriors ahead of unobserved rooms and yards.
# Keep the original distance order within both groups. No new geometry
# or synchronous uploads are requested during the camera cut.
func return_view(city,at:Vector2,yaw:float) -> PackedStringArray:
	var front:Array[Dictionary]=[]
	var rest:Array[Dictionary]=[]
	var visible:=PackedStringArray()
	var facing:=Vector2.UP.rotated(-yaw)
	if staging and not city.active.has(staging.id) and staging.block.city_bounds.grow(48.).has_point(at):
		visible.append(staging.id)
	for job:Dictionary in queued:
		var lot:Dictionary=job.lot
		if job.distance<=78. and lot.model!="plot" and not city.active.has(lot.id):
			var delta:=Vector2(lot.centerX,lot.centerZ)-at
			if job.distance<=43. or delta.dot(facing)>.43*delta.length():
				visible.append(lot.id)
				front.append(job)
				continue
		rest.append(job)
	if front:
		queued=rest
		queued.append_array(front)
	return visible

func stream(city,at:Vector2,rolling:=false,incremental:=false) -> void:
	var until:=Time.get_ticks_usec()+SLICE_US
	var cold:=not last_position.is_finite() or last_position.distance_squared_to(at)>100.*100.
	last_position=at
	if cold or (rolling and not riding):cancel_stage()
	# A tow or venue change invalidates the old survey, not the frame
	# budget. Only an explicit full load fills the whole street at once.
	sliced=incremental or rolling
	for id in exits.keys():
		var room:Tour=exits[id]
		if room.bounds.grow(Tour.SHOULDER).has_point(at):continue
		clear(city,id)
		city.focus=Vector2.INF
	if window and not cold and rolling==riding and at.distance_squared_to(city.focus)<16. and absf(city.gallery-last_height)<.8:
		prefetch(city,at,until-900)
		pump(city,at,until)
		return
	riding=rolling
	last_height=city.gallery
	queued.clear()
	pending_boards.clear()
	retired.clear()
	city.focus=at
	var nearby:={}
	if not window or at.distance_squared_to(window.center)>Survey.MARGIN*Survey.MARGIN:
		# A tow, fast reposition or missed prefetch may outrun the guard.
		# Never defer the collision set or near-door decisions in that case.
		preparing=null
		window=Survey.new(city.origins,large,at)
		window.advance(0)
	for lot:Dictionary in window.signs:collect_sign(city,at,lot)
	for lot:Dictionary in window.lots:consider(city,at,lot,nearby,cold)
	requested_tour=""
	for lot:Dictionary in commercial:collect_sign(city,at,lot)
	for id in city.active.keys():
		if not nearby.has(id):
			if sliced:retired.append(id)
			else:clear(city,id)
	for id in boards.keys():
		if at.distance_to(city.flat(boards[id].position))>96.:remove_board(id)

	if staging and (not nearby.has(staging.id) or at.distance_to(staging.at)>75.):cancel_stage()
	queued.sort_custom(func(a,b):return a.distance>b.distance)
	pump(city,at,until)

# Keep adjacent floors ready before reaching the landing. An elevated
# street beside a tower must not request the top floors of the whole block.
func landing(city,lot:Dictionary,close:bool) -> int:
	if not close or not lot.get("tower",false):return 0
	if last_position.distance_squared_to(Vector2(lot.centerX,lot.centerZ))>64.:return 1
	return clampi(roundi((city.gallery-lot.padCm*.01)/Block.Facade.STOREY),1,int(lot.stories)-1)

func consider(city,at:Vector2,lot:Dictionary,nearby:Dictionary,cold:=false) -> void:
	var number:=int(lot.lot)
	var p:=Vector2(lot.centerX,lot.centerZ)
	if tenants.has(number) and tenants[number].get(0,{}).get("foundation"):
		p=at.clamp(Vector2(lot.x,lot.z),Vector2(lot.x+lot.width,lot.z+lot.depth))
	var distance:=at.distance_to(p)
	var manor:bool=lot.model=="manor"
	var radius:=Survey.MANOR if manor else Survey.HOME
	if distance>radius+(Survey.RETAIN if city.active.has(lot.id) else 0.):return
	var vacant:bool=lot.model=="plot" and not tenants.has(number)
	if vacant and lot.width>100.:return
	nearby[lot.id]=true
	if exits.has(lot.id):return
	var loaded:bool=built.get(lot.id,false)
	# Preserve an already open room along the block. A passing vehicle
	# needs its facade, glazing, stairs and solids, not three home editors.
	# Compact blocks now have up to a dozen houses inside the old 43 m
	# radius. Allow a sprint to the doorway while avoiding a whole block of
	# furnished apartments behind the driver. Large deeds use the plot edge.
	var entry_radius:=35. if manor else 22.
	var close:bool=not vacant and (distance<entry_radius+20. if loaded else not riding and distance<entry_radius)
	var level:=landing(city,lot,close)
	if staging.get("id")==lot.id:
		# Always have solid geometry before a turn, tow or fast approach
		# reaches the near ring, even with a partially queued outer shell.
		if staging.close==close and staging.landing==level and (distance>32. or city.active.has(lot.id)):return
		# An early sprint can change floors before the shell is complete.
		# Always finish the permanent stairwell first. An incoming adjacent
		# floor also remains useful while running in the same direction.
		if level and staging.landing and (not tower_layers.has(lot.id) or
				(level!=landings[lot.id] and absi(level-staging.landing)==1)):
			staging.recheck=true
			return
		cancel_stage()
	if city.active.has(lot.id) and not refits.has(lot.id) and (vacant or (loaded==close and landings.get(lot.id,0)==level)):return
	if sliced:
		# Restoring an indoor pose needs the actual floor and door locks
		# now, before resume() or the first step. A just-requested tour
		# can start at a public sign outside the deed.
		if close and not riding and (requested_tour==lot.id or
				(cold and Rect2(lot.x,lot.z,lot.width,lot.depth).has_point(at))):
			build(city,lot,true)
			return
		# Newly discovered lots need a solid street shell before their tour.
		if close and not city.active.has(lot.id):build(city,lot,false)
		if close or distance>32.:
			var priority:=-1. if level and distance<8. else distance
			if refits.has(lot.id):priority=-2.
			queued.append({"distance":priority,"lot":lot,"close":close})
			return
	build(city,lot,close)

func build(city,lot:Dictionary,close:bool,stage:=false) -> void:
	var number:=int(lot.lot)
	var foundation:Dictionary=tenants.get(number,{}).get(0,{}).get("foundation",{})
	var manor:bool=lot.model=="manor"
	if lot.model=="plot" and not tenants.has(number):
		if city.active.has(lot.id):return
		var grove:Block=city.make_block(lot.padCm*.01,lot.id)
		grove.city_bounds=Rect2(lot.x,lot.z,lot.width,lot.depth)
		if stage:
			grove.hide()
			city.buildings.erase(grove)
			grove.parts.append(Frontage.plant_vacant.bind(grove,city.region,lot,city.ground))
			grove.parts.append(grove._bake.bind(grove))
			staging={"id":lot.id,"landing":0,"close":false,"block":grove,"remaining":[],"rooms":{},"layers":{},"at":last_position}
			return
		Frontage.plant_vacant(grove,city.region,lot,city.ground)
		grove._bake(grove)
		city.ground.register_block(grove)
		publish_shell(city,lot.id,grove)
		return
	if not stage and city.active.has(lot.id):clear(city,lot.id)
	var block:Block=city.make_block(lot.padCm*.01,lot.id)
	block.city_bounds=Rect2(lot.x,lot.z,lot.width,lot.depth)
	if lot.get("lateral",false):block.basis=Basis(Vector3(0.,0.,-1.),Vector3.UP,Vector3.RIGHT)
	if stage:
		block.hide()
		city.buildings.erase(block)
	var occupants:Dictionary=tenants.get(number,{})
	var model:Dictionary=city.houses.manors[lot.variant] if manor else city.houses.get(lot.get("homePlan","studio"),city.houses.studio)
	var level:=landing(city,lot,close)
	var units:=occupants.duplicate()
	var tower:bool=lot.get("tower",false)
	var apartments:bool=lot.model=="studio"
	if previews.has(number):
		var requested:Dictionary=previews[number]
		units[requested.floor]=requested
	if tower:
		# The envelope owns the stairs and solids. Instantiate at most
		# three separate, interactive flats and no rooms for a drive-by.
		var around:={}
		if level:
			for i in range(maxi(1,level-1),mini(int(lot.stories),level+2)):
				around[i]=units.get(i,model)
		units=around
	elif apartments:
		for floor_index in range(1,int(lot.stories)):
			if not units.has(floor_index) and (close or not units):units[floor_index]=model
	elif not units:units[0]=model
	var floors:=units.keys()
	floors.sort()
	var places:=[]
	var layers:={}
	var previous:Dictionary=tower_layers.get(lot.id,{})
	for i in floors:
		var unit:Dictionary=units[i]
		var visit:bool=close and unit.get("accessible",true) and unit.has("layout")
		var place:=make_place(city,lot,unit,i,visit)
		place.sharedFloors=floors
		place.flatOnly=tower or not places.is_empty()
		if i>1 and place.flatOnly:place.id=lot.id+"/"+str(i)
		var layer:=block
		if level:
			if previous.has(place.id) and not refits.get(lot.id,{}).has(place.id):
				layers[place.id]=previous[place.id]
				continue
			layer=flat_layer(block)
			layers[place.id]=layer
		if stage:
			layer.custom_property(place,block.parts)
			if level:
				block.parts.append(layer._bake.bind(layer))
				block.parts.append(layer.window_detail.bind(true))
		else:
			layer.facade(place,city.region)
			if level:
				layer._bake(layer)
				layer.window_detail(true)
		places.append([place,unit,visit,layer])
		if not close and not occupants:break
	if tower:
		var core:=make_place(city,lot,model,1,false)
		core.sharedFloors=floors
		core.landing=level
		core.separateFlats=level>0
		if not level or not previous:
			if stage:block.parts.append(Frontage.approach.bind(block,city.ground,Frontage.local_lot(lot),core))
			else:Frontage.approach(block,city.ground,Frontage.local_lot(lot),core)
		if level:
			layers[""]=flat_layer(block)
			var shell:Block=city.active[lot.id] if previous else block
			if stage:block.parts.append(closed_flats.bind(layers[""],shell,lot.id,floors))
			else:closed_flats(layers[""],shell,lot.id,floors)
	elif manor and not foundation:
		Garden.plant(block,city.region,int(lot.variant),Vector2(lot.x+250.,lot.z+250.),lot.facing,places.front()[0],block.parts if stage else null)
	elif lot.width<=100. and not foundation:
		if stage:block.parts.append(Frontage.approach.bind(block,city.ground,Frontage.local_lot(lot),places.front()[0]))
		else:Frontage.approach(block,city.ground,Frontage.local_lot(lot),places.front()[0])
	if stage:
		block.parts.append(block._bake.bind(block))
		block.parts.append(block.window_detail.bind(close))
		var remaining:=places.filter(func(row):return row[2])
		remaining.reverse()
		staging={"id":lot.id,"landing":level,"close":close,"block":block,"remaining":remaining,"rooms":{},"layers":layers,"at":last_position}
		if remaining:staging.catalogue=Tour.Furnishing.Catalogue.start(block)
		return
	block._bake(block)
	block.window_detail(close)
	city.ground.register_block(block)
	tours[lot.id]=[]
	for row in places:
		if not row[2]:continue
		var key:String=row[0].id
		var tour:=Tour.new()
		tour.mount(city,row[3],row[0],row[1])
		city.tours[key]=tour
		tours[lot.id].append(key)
	publish_shell(city,lot.id,block)
	built[lot.id]=close
	landings[lot.id]=level
	if layers:tower_layers[lot.id]=layers

# Shared with the server's default exterior so a purchase or an updated
# door lock never repaints the house. Every apartment shares one palette.
const STOCK_FINISHES:=[
	["cream","gable","pine"],["terracotta","hip","slate"],["sky","gable","ocean"],
	["white","hip","chestnut"],["sand","gable","slate"],["sage","hip","pine"],
	["cream","hip","ocean"],["sand","gable","chestnut"],["sage","gable","slate"],
	["white","hip","slate"],["sky","hip","slate"],["cream","gable","chestnut"]]

static func stock_exterior(lot:Dictionary) -> Dictionary:
	return preload("res://scripts/city_residence.gd").stock(lot,STOCK_FINISHES)

func make_place(city,lot:Dictionary,unit:Dictionary,index:int,visit:bool) -> Dictionary:
	var lateral:bool=lot.get("lateral",false)
	if lateral:lot=Frontage.local_lot(lot)
	var place:={"id":lot.id,"kind":"home","name":lot.address,"x":lot.centerX,"z":lot.centerZ,
		"facing":lot.facing,"style":posmod(hash(lot.id),Block.PAINT.size()),"cityLot":true,
		"mine":unit.get("mine",false),"lit":true,"accessible":unit.get("accessible",true),
		"residential":true,"stories":unit.snapshot.levels.size(),
		"hasGarage":lot.model=="house" and lot.width>=21.1 and lot.get("hasGarage",true) and unit.get("hasGarage",true),
		"snapshot":unit.snapshot,"exterior":unit.get("exterior",{}),"walkAllFloors":visit,"parcelShape":"single"}
	if not place.exterior and lot.model in ["house","studio"]:place.exterior=stock_exterior(lot)
	if unit.has("foundation"):
		place.foundation=unit.foundation
		place.x=-unit.foundation.z if lateral else unit.foundation.x
		place.z=(unit.foundation.x if lateral else unit.foundation.z)+lot.facing*(float(unit.snapshot.height)*.25-Block.Facade.front_z(place))
	if lot.model=="studio":
		place.tower=lot.get("tower",false)
		place.apartmentStories=int(lot.stories)
		place.apartmentFloor=index
	if lot.model=="manor" and not unit.has("foundation"):
		var garden:=Garden.address(city.houses.manors[lot.variant],lot.id,lot.variant,Vector2(lot.x+250.,lot.z+250.),lot.facing)
		place.parcelShape=garden.parcelShape
		place.exterior=garden.exterior.merged(place.exterior,true)
		place.style=garden.style
		place.hasGarage=unit.get("hasGarage",true)
	return place

extends Node
## A block streams its nearest permitted ground floor into the street World3D.
## Door admission changes who can interact, never who can preview a private lot.
const Room=preload("res://scripts/home_room.gd")
const Jobs=preload("res://scripts/frame_jobs.gd")
const Outfit=preload("res://scripts/guest_meshes.gd").OutfitImport
const PATH:="/v1/housing/visits"
const REACH:=30.
var trip
var staged:Room
var candidate:Dictionary
var pending:=false
var retry_at:=0
var retry_after_report:=-1.
var clock:=0.
var cursor:=0
var doorway:Dictionary={}
var handle:Transform2D
var unlocked:Dictionary={}
var landing:Vector2
var clothing:Outfit

# A deliberate reach for the handle (E or walking straight at the door)
# opens one visit. While locked, stop short of the leaf. Once it swings,
# the rest of the stride and the handoff are entirely local.
func reach(place:Dictionary,key:Vector2i) -> void:
	doorway=place
	handle=trip.street.house_entrances(place).get(key,Transform2D.IDENTITY)

func unlock(session:Dictionary) -> void:
	# Fast arrivals can beat streaming, or the host can change the plan
	# mid-approach. Prepare the committed room behind the still-closed door.
	if not matches(session):
		discard()
		prepare(doorway,session.data)
	var floor_index:=0
	landing=Vector2(staged.draft.entry)+Vector2(.5,.5)
	for person in session.people:
		if person.id==trip.game.bootstrap.character.id:
			landing=Vector2(person.x,person.y)
			floor_index=int(person.get("floor",0))
			break
	unlocked=session
	# Admission supplies the actual occupants. Warm their exact cuts while
	# the door swings, without spawning anyone or delaying a fast crossing.
	var parts:=PackedStringArray()
	for person in staged.family_members(session.data.home)+session.people:
		if person.id==trip.game.bootstrap.character.id or int(person.get("floor",0))!=floor_index:continue
		var look:Dictionary=staged.appearance.account(person.appearance)
		staged.gear.prepare(look,[])
		parts.append_array(staged.wardrobe.outfit(look))
	if parts:
		clothing=Outfit.new(parts)
		clothing.prefetch(staged.renderer)

func matches(session:Dictionary) -> bool:
	return staged and candidate.ownerId==session.ownerId and candidate.id==session.data.home.siteId and staged.draft.state.version==session.version

func step(dt:float) -> void:
	if handle==Transform2D.IDENTITY:return
	var street=trip.street
	var lens:Camera3D=street.lens
	if staged and cursor>=0 and candidate.id==doorway.id:build_more(true)
	if clothing and staged:
		var start:=Jobs.start(&"home_wardrobe")
		if start:
			if clothing.advance(staged.renderer):clothing=null
			Jobs.finish(&"home_wardrobe",start)
	var allowed:=not unlocked.is_empty() and cursor<0
	var clear:=allowed
	if staged and candidate.id==doorway.id and street.entering_door==Vector2i(2,staged.draft.entry.x) and is_instance_valid(staged.front_leaf):
		staged.front_leaf.swing(allowed,dt)
		clear=allowed and staged.front_leaf.angle>=.62
	var depth:float=(street.position_2d-handle.origin).dot(handle.y)
	var p:=handle.origin+handle.y*minf(depth,.42)
	var target:=Vector3(p.x,Room.Walking.EYE+street.ground_height(),p.y)
	if clear:
		# Use the admitted person's actual landing point in the same World3D.
		# Cross the jamb before turning to an offset free tile on a busy landing.
		var goal:=staged.room.transform*Vector3(landing.x*.5,Room.Walking.EYE,landing.y*.5)
		var sill:=handle.origin-handle.y*.06
		target=Vector3(sill.x,goal.y,sill.y) if depth>-.055 else goal
	var next:=lens.position.move_toward(target,dt*3.55*street.walk_scale)
	lens.position=next
	street.position_2d=Vector2(next.x,next.z)
	if clear and depth<=-.055 and next.is_equal_approx(target):
		handle=Transform2D.IDENTITY
		trip.cross_door(unlocked)

func _ready() -> void:
	var street=trip.street
	if not is_instance_valid(street.retained_room):return
	staged=street.retained_room
	street.retained_room=null
	staged.reparent(self,false)
	for lot in street.places:
		if lot.id==street.ground_id and lot.get("accessible",false):
			candidate=lot
			cursor=-1
			return
	street.ground_id=""
	street.lens.environment=street.street_sky
	staged.queue_free()
	staged=null

func discard() -> void:
	clothing=null
	if staged:
		if cursor<0:
			trip.street.show_room(candidate,null)
			staged.room.hide()
		staged.queue_free()
	staged=null
	candidate={}
	cursor=0
	retry_at=0
	retry_after_report=-1.

func nearest() -> Dictionary:
	var street=trip.street
	if not street.is_visible_in_tree() or (street.ride and street.ride.rider):return {}
	if street.tour_place:return street.tour_place
	# Let the owner stage while parking. Passing other dwellings never loads their rooms.
	var best:=REACH
	var found:Dictionary={}
	for x in range(-1,2):
		for z in range(-1,2):
			var block:Vector2i=street.last_block+Vector2i(x,z)
			if not street.batches.has(block):continue
			for lot in street.map_blocks.get(block,[]):
				if street.driving and not lot.get("mine",false):continue
				if lot.get("kind")!="home" or not lot.get("ownerId") or not lot.get("accessible",false):continue
				var distance:float=street.position_2d.distance_to(street.point(lot))
				if distance>=REACH:continue
				if lot.has("apartmentFloor") and not street.driving:
					distance+=absf(street.ground_height()-lot.apartmentFloor*street.Block.Facade.STOREY)
				if lot.id==candidate.get("id"):distance-=2. # Avoid thrashing at a midpoint.
				if distance<best:
					best=distance
					found=lot
	if not found:return {}
	# Places can lose a key before the next frontage refresh.
	for place in street.places:
		if place.id==found.id and place.get("ownerId")==found.ownerId and place.accessible:return found
	return {}

# Bind the exact committed payload for this doorway to the request. Never
# claim an edited draft or another property's cached furniture as current.
func cached_entry(place:Dictionary,request:Dictionary) -> Dictionary:
	if not staged or candidate.get("id")!=place.id or candidate.get("ownerId")!=place.ownerId:return {}
	var data:=staged.draft.state
	request.stagedVersion=data.version
	request.hasCatalog=data.has("storageLimit")
	return data

func can_approach(walker) -> bool:
	if walker.waiting or walker.last_report<=retry_after_report or Time.get_ticks_msec()<retry_at:return false
	# A successful park removes the driver's presence immediately. Wait for
	# the first walking report instead of presenting that stale car position.
	if not walker.last_on_foot and not (candidate.get("mine",false) and trip.street.driving and not trip.street.arrival):return false
	return walker.last_point.distance_to(trip.street.point(candidate))<=39. and Time.get_ticks_msec()*.001-walker.last_report<=3.

func _process(dt:float) -> void:
	if trip.leaving or not is_instance_valid(trip.street):return
	if trip.loading:
		step(dt)
		return
	clock-=dt
	if clock<=0.:
		clock=.25
		var place:=nearest()
		if candidate.get("id")!=place.get("id") or candidate.get("ownerId")!=place.get("ownerId"):
			discard()
			candidate=place
		if not candidate or trip.street.frozen:return
		var walker=trip.players
		if not candidate.get("tour",false) and not staged and not pending and can_approach(walker):
			pending=true
			trip.game.api.request_json(PATH,HTTPClient.METHOD_POST,{"action":"approach",
				"siteId":candidate.id,"ownerId":candidate.ownerId},received.bind(candidate,walker.last_report),true)
	if not staged or trip.street.frozen:return
	if cursor<0:
		if is_instance_valid(staged.front_leaf):
			staged.front_leaf.swing(false,dt)
		if trip.street.stage.positional_shadow_atlas_size!=staged.viewport_3d.positional_shadow_atlas_size:
			staged.Raster.configure(trip.street.stage,staged.viewport_3d.positional_shadow_atlas_size)
		staged._update_shadows(false,trip.street.lens,dt)
		return
	build_more()

func build_more(at_handle:=false) -> void:
	if not staged or cursor<0:return
	var started:=Jobs.start(&"home_furnish",at_handle)
	if not started:return
	# Account for street work first. Once the player reaches for the
	# handle, keep making progress even on an otherwise full frame.
	var budget:=maxi(1200,Jobs.slice_us(2000)) if at_handle else Jobs.slice_us(1000)
	var complete:=_furnish_until(started+budget)
	if complete:
		trip.street.show_room(candidate,staged)
		cursor=-1
	Jobs.finish(&"home_furnish",started)

func _furnish_until(until:int) -> bool:
	if not staged.start_approach(until):return false
	if staged.prepared_room:
		if not staged.furnish_slice(maxi(1,until-Time.get_ticks_usec())):return false
		if Time.get_ticks_usec()>=until:return false
	var objects:Array=staged.draft.plan.objects
	while cursor<objects.size():
		staged.furnish(objects[cursor])
		cursor+=1
		if Time.get_ticks_usec()>=until:return false
	return staged.finish_approach(until)

func received(ok:bool,data:Dictionary,code:int,place:Dictionary,report:float) -> void:
	pending=false
	if not is_inside_tree() or trip.leaving or trip.loading or not is_instance_valid(trip.street):return
	var current:=nearest()
	if not candidate or not current or current.id!=place.id or current.ownerId!=place.ownerId or candidate.id!=place.id or candidate.ownerId!=place.ownerId:return
	if not ok or not data.get("home",{}).has("layout"):
		# A park can still overtake an in-flight request. A position conflict
		# clears with the next ordinary report, without another network poll.
		if code==409:retry_after_report=report
		else:retry_at=Time.get_ticks_msec()+15000
		return
	prepare(place,data)

func prepare(place:Dictionary,data:Dictionary) -> void:
	candidate=place
	var draft:=Room.Draft.new()
	draft.setup(data)
	# Only the ground floor crosses the network here. Keep its stair cutout.
	if draft.plan.has("stairs"):
		var stairs:Dictionary=draft.plan.stairs
		draft.set_stairwell(Rect2i(stairs.x,stairs.y,stairs.width,stairs.height))
	staged=Room.new()
	if place.get("mine",false):
		var bootstrap=trip.game.get("bootstrap")
		if bootstrap is Dictionary:
			staged.fixed_shadows.bind_home(str(place.get("ownerId","")),str(bootstrap.get("character",{}).get("id","")),str(place.id),0)
	staged.live_address=true
	staged.weather.own_sky=false
	staged.process_mode=PROCESS_MODE_DISABLED
	staged.hide()
	add_child(staged)
	staged.viewport_3d.render_target_update_mode=SubViewport.UPDATE_DISABLED
	staged.viewport_3d.size=Vector2i(2,2)
	staged.dark_floors=trip.street.light_states.get(place.id,{}).duplicate(true)
	staged.match_site(trip.street.room_frame(place,draft.limit.size).basis.x.length())
	staged.setup(draft,true,true)

func take(session:Dictionary) -> Room:
	if not staged:return null
	if not (session.get("tour",false) and candidate.get("tour",false)) and not matches(session):
		discard()
		return null
	var view:=staged
	# An adjacent restaurant and this frontage can both be visible on
	# approach. Restore the restaurant shell before the street transfers.
	if is_instance_valid(trip.get("dining")) and trip.dining.place:trip.dining.discard()
	if cursor<0:
		trip.street.ground_id=""
		trip.street.lens.environment=trip.street.street_sky
		trip.street.stage.positional_shadow_atlas_size=trip.street.street_atlas
		view.room.transform=Transform3D.IDENTITY
		view.renderer.show()
	clothing=null
	staged=null
	return view

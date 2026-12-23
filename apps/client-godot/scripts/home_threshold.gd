extends Node
## A block streams its nearest permitted ground floor into the street World3D.
## Door admission changes who can interact, never who can preview a private lot.
const Room=preload("res://scripts/home_room.gd")
const PATH:="/v1/housing/visits"
const REACH:=30.
var trip
var staged:Room
var candidate:Dictionary
var pending:=false
var retry_at:=0
var clock:=0.
var cursor:=0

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
	if staged:
		if cursor<0:
			trip.street.show_room(candidate,null)
			staged.room.hide()
		staged.queue_free()
	staged=null
	candidate={}
	cursor=0

func nearest() -> Dictionary:
	var street=trip.street
	if not street.is_visible_in_tree() or (street.ride and street.ride.rider):return {}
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

func _process(dt:float) -> void:
	if trip.leaving or not is_instance_valid(trip.street):return
	if trip.loading:
		# While the visit is being admitted the existing block stays live.
		# Follow the hinge up to the sill without granting early access.
		var street=trip.street
		if staged and street.entering_door==Vector2i(2,staged.draft.entry.x) and is_instance_valid(staged.front_leaf):
			staged.front_leaf.swing(true,dt)
			var frame:Transform2D=street.house_entrances(candidate).get(street.entering_door,Transform2D.IDENTITY)
			if cursor<0 and frame!=Transform2D.IDENTITY:
				var p:Vector2=frame.origin+frame.y*.10
				var lens:Camera3D=street.lens
				lens.position=lens.position.move_toward(Vector3(p.x,lens.position.y,p.y),dt*2.4)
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
		var at_home:bool=candidate.get("mine",false)
		if (at_home or walker.last_on_foot) and not staged and not pending and not walker.waiting and Time.get_ticks_msec()>=retry_at:
			if walker.last_point.distance_to(trip.street.point(candidate))>39. or Time.get_ticks_msec()*.001-walker.last_report>3.:return
			pending=true
			trip.game.api.request_json(PATH,HTTPClient.METHOD_POST,{"action":"approach",
				"siteId":candidate.id,"ownerId":candidate.ownerId},received.bind(candidate),true)
	if not staged or trip.street.frozen:return
	if cursor<0:
		if is_instance_valid(staged.front_leaf):
			var door:=Vector2i(2,staged.draft.entry.x)
			var street=trip.street
			var on_porch:bool=street.nearby_door==door and street.nearby.get("id")==candidate.id
			if on_porch:
				var frame:Transform2D=street.house_entrances(candidate).get(door,Transform2D.IDENTITY)
				on_porch=street.position_2d.distance_squared_to(frame.origin)<1.35
			staged.front_leaf.swing(on_porch,dt)
		staged._update_shadows(false,trip.street.lens)
		return
	var objects:Array=staged.draft.plan.objects
	var until:=Time.get_ticks_usec()+1000
	while cursor<objects.size() and Time.get_ticks_usec()<until:
		staged.furnish(objects[cursor])
		cursor+=1
	if cursor==objects.size():
		staged.refresh()
		staged.perspective(true)
		trip.street.show_room(candidate,staged)
		cursor=-1

func received(ok:bool,data:Dictionary,_code:int,place:Dictionary) -> void:
	pending=false
	if not is_inside_tree() or trip.leaving or trip.loading or not is_instance_valid(trip.street):return
	var current:=nearest()
	if not candidate or not current or current.id!=place.id or current.ownerId!=place.ownerId or candidate.id!=place.id or candidate.ownerId!=place.ownerId:return
	if not ok or not data.get("home",{}).has("layout"):
		retry_at=Time.get_ticks_msec()+15000
		return
	var draft:=Room.Draft.new()
	draft.setup(data)
	# Only the ground floor crosses the network here. Keep its stair cutout.
	if draft.plan.has("stairs"):
		var stairs:Dictionary=draft.plan.stairs
		draft.set_stairwell(Rect2i(stairs.x,stairs.y,stairs.width,stairs.height))
	staged=Room.new()
	staged.live_address=true
	staged.weather.own_sky=false
	staged.process_mode=PROCESS_MODE_DISABLED
	staged.hide()
	add_child(staged)
	staged.viewport_3d.render_target_update_mode=SubViewport.UPDATE_DISABLED
	staged.viewport_3d.size=Vector2i(2,2)
	staged.dark_floors=trip.street.light_states.get(place.id,{}).duplicate(true)
	staged.setup(draft,true)

func take(session:Dictionary) -> Room:
	if not staged:return null
	if candidate.ownerId!=session.ownerId or candidate.id!=session.data.home.siteId or staged.draft.state.version!=session.version:
		discard()
		return null
	var view:=staged
	if cursor<0:
		trip.street.ground_id=""
		trip.street.lens.environment=trip.street.street_sky
		trip.street.stage.positional_shadow_atlas_size=trip.street.street_atlas
		view.room.transform=Transform3D.IDENTITY
		view.renderer.show()
	staged=null
	return view

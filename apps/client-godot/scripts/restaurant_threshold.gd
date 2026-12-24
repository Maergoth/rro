extends Node
## One static public room at walking distance. It cannot subscribe to service,
## create a party or start a shift. A committed join adopts these same meshes.
const Room=preload("res://scripts/iso_room.gd")
const Front=preload("res://scripts/restaurant_front.gd")
const REACH:=32.
var trip
var street
var place:Dictionary={}
var staged:Room
var visible_shop:Front
var cooldown:=0.
var pending:=false
var ready_room:=false
var waiting_at_door:=false
var generation:=0
var handed_off:=false

func setup(owner_trip) -> void:
	trip=owner_trip
	street=trip.street
	trip.add_child(self)

func shop(p:Dictionary) -> Front:
	if not p:return null
	var block=street.batches.get(street.Preparation.cell(p))
	return block.shops.get(p.id) if block else null

func nearest() -> Dictionary:
	if street.ride and street.ride.rider:return {}
	if street.driving and absf(street.speed)>11.:return {}
	var best:=REACH
	var closest:Dictionary={}
	for dx in range(-1,2):
		for dz in range(-1,2):
			var key:Vector2i=street.last_block+Vector2i(dx,dz)
			if not street.batches.has(key):continue
			for p in street.map_blocks.get(key,[]):
				if p.kind!="restaurant":continue
				var front:=shop(p)
				if not front:continue
				var point:Vector2=street.position_2d
				var gap:=point.distance_to(point.clamp(front.bounds.position,front.bounds.end))
				if gap>=REACH:continue
				if p.id==place.get("id"):gap-=2.
				if gap<best:
					best=gap
					closest=p
	if not closest:return {}
	var house:Dictionary=trip.threshold.nearest()
	if house and street.position_2d.distance_to(street.point(house))<best:return {}
	return closest

func _process(dt:float) -> void:
	if handed_off or not is_instance_valid(trip) or trip.leaving:return
	if not is_instance_valid(street) or not street.is_visible_in_tree():return
	cooldown-=dt
	if cooldown<=0. and not waiting_at_door and not trip.loading and not street.frozen:
		cooldown=.3
		var target:=nearest()
		if target.get("id")!=place.get("id") or (target and shop(target)!=visible_shop):
			discard()
			place=target
			visible_shop=shop(target)
		if place and not pending and not staged and Room.available():
			pending=true
			trip.threshold.discard()
			trip.game.api.request_json("/v1/restaurants/%s/front-room"%place.id,HTTPClient.METHOD_GET,{},received.bind(generation),true)
	if not staged:return
	if not ready_room and staged.furnish_slice(1500):reveal()
	if ready_room and is_instance_valid(visible_shop):
		# The staged room's own camera is suspended until the shift starts.
		if street.stage.positional_shadow_atlas_size!=staged.viewport_3d.positional_shadow_atlas_size:
			street.stage.positional_shadow_atlas_size=staged.viewport_3d.positional_shadow_atlas_size
		staged.fixture_shadows.update(staged,street.lens,dt)
		var angle:float=-1.36 if waiting_at_door else 0.
		visible_shop.leaf.rotation.y=move_toward(visible_shop.leaf.rotation.y,angle,dt*5.8)

func received(ok:bool,data:Dictionary,_code:int,version:int) -> void:
	if generation!=version or not is_inside_tree() or handed_off:return
	pending=false
	if not ok or data.get("restaurant",{}).get("id")!=place.get("id"):
		cooldown=4.
		return
	if not is_instance_valid(visible_shop) or not is_instance_valid(trip) or trip.leaving:return
	if not waiting_at_door and nearest().get("id")!=place.id:
		discard()
		return
	prepare_room(data.layout,data.restaurant,int(data.get("lightLevel",2)))

func prepare_room(layout:Dictionary,venue:Dictionary,brightness:int) -> void:
	staged=Room.new()
	staged.playable=true
	staged.street_room=true
	staged.process_mode=PROCESS_MODE_DISABLED
	staged.hide()
	add_child(staged)
	staged.viewport_3d.render_target_update_mode=SubViewport.UPDATE_DISABLED
	staged.viewport_3d.size=Vector2i(2,2)
	staged.eye_level(true)
	staged.light_level=brightness
	staged.load_supplies()
	staged.stage(layout,venue,true)

func reveal() -> void:
	visible_shop=shop(place)
	if not visible_shop:
		discard()
		return
	staged.room.transform=visible_shop.placement
	staged.weather.update(staged,street.sky_conditions)
	staged.interiors.service({"shift":{"service":street.sky_conditions,"lightLevel":staged.light_level}})
	staged.lens.environment.sky=street.street_sky.sky
	staged.lens.environment.background_mode=Environment.BG_SKY
	staged.renderer.hide()
	street.bind_world(staged)
	street.lens.environment=staged.lens.environment
	street.stage.positional_shadow_atlas_size=staged.viewport_3d.positional_shadow_atlas_size
	visible_shop.reveal(true)
	ready_room=true

func discard() -> void:
	generation+=1
	if ready_room and is_instance_valid(street):
		street.lens.environment=street.street_sky
		street.stage.positional_shadow_atlas_size=street.street_atlas
	if is_instance_valid(visible_shop):visible_shop.reveal(false)
	if is_instance_valid(staged):
		staged.room.hide()
		staged.queue_free()
	staged=null
	ready_room=false
	place={}
	visible_shop=null
	pending=false
	waiting_at_door=false

func ensure_front(p:Dictionary) -> Front:
	var front:=shop(p)
	if front or not p.get("buildWidth") or not p.get("buildHeight"):return front
	# A fast arrival can beat the surrounding chunk. The authoritative
	# destination already includes the shop and its reserved parcel.
	var key:Vector2i=street.Preparation.cell(p)
	if street.batches.has(key):return null
	if not street.map_blocks.has(key):street.map_blocks[key]=[p]
	street.pending.erase(key)
	street.pending.push_front(key)
	street.build_more(1)
	return shop(p)

func reach(p:Dictionary) -> void:
	var front:=ensure_front(p)
	if not front:return
	if place.get("id")!=p.id or visible_shop!=front:
		discard()
		place=p
		visible_shop=shop(p)
	trip.threshold.discard()
	waiting_at_door=true

# Keep a single district for the duty selector or a confirmed visit. Never
# keep another traveller, network subscription, driving peer or walking HUD.
func retain(game) -> void:
	if handed_off or not waiting_at_door:return
	visible_shop=ensure_front(place)
	if not visible_shop:return
	if ready_room:visible_shop.reveal(true)
	if is_instance_valid(game.restaurant_block):game.restaurant_block.queue_free()
	handed_off=true
	game.restaurant_block=self
	set_process(false)
	trip.players.depart()
	street.release()
	street.frozen=true
	street.hide()
	street.hud.hide()
	street.process_mode=Node.PROCESS_MODE_DISABLED
	street.stage.render_target_update_mode=SubViewport.UPDATE_DISABLED
	street.reparent(self,false)
	reparent(game.api,false)
	trip=null

func matches(id:String) -> bool:
	return place.get("id")==id and is_instance_valid(visible_shop)

func take(state:Dictionary) -> Room:
	generation+=1
	if not staged:prepare_room(state.layout,state.restaurant,int(state.shift.get("lightLevel",2)))
	if not ready_room:
		staged.furnish_slice(0)
		reveal()
	var frame:=visible_shop.placement
	staged.room.transform=Transform3D.IDENTITY
	street.align_district(frame.affine_inverse())
	visible_shop.leaf.rotation.y=-1.36
	staged.lobby.bind(visible_shop.leaf)
	staged.renderer.show()
	staged.viewport_3d.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	staged.process_mode=PROCESS_MODE_INHERIT
	return staged

func depart():
	if not is_instance_valid(street):return null
	var outside=street
	var visible_address:=place
	if is_instance_valid(staged):
		staged.room.hide()
		staged=null
	street.align_district(Transform3D.IDENTITY)
	street.district.show()
	discard()
	street.hud.show()
	street.veil.hide()
	street.frozen=false
	street.door_blocked=true
	street.process_mode=PROCESS_MODE_INHERIT
	street.stage.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	street.set_destination({})
	street.position_2d=street.door(visible_address)
	street.yaw=0. if visible_address.facing<0 else PI
	street.pitch=0.
	street.nearest()
	street.show()
	street.update_camera()
	street.get_parent().remove_child(street)
	street=null
	queue_free()
	return outside

extends Node
## One walkable room shares the street lens, world and presence clock.
## Only a deliberate request inside can create a party or start duty.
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
var floor_plan:Dictionary={}
var solver:=preload("res://scripts/movement.gd").new()
var to_floor:=Transform3D.IDENTITY
var bounds:=Rect2()
var opening:=Vector2.ZERO
var host_stands:Array[Transform2D]=[]
var occupants:Dictionary={}
var actor_time:=0.
var actor_limit:=0
var actor_age:=0.

func setup(owner_trip) -> void:
	trip=owner_trip
	street=trip.street
	trip.add_child(self)

func shop(p:Dictionary) -> Front:
	if not p:return null
	var block=street.batches.get(street.Preparation.cell(p))
	return block.shops.get(p.id) if block else null

func inside() -> bool:
	return ready_room and place and bounds.has_point(street.position_2d)

func current_place() -> Dictionary:
	if street.job_search and not (place.mine or place.roleId or place.get("crew")):
		return place.merged({"seeking":true})
	return place

func staff(p:Dictionary) -> bool:
	return p.get("mine",false) or p.get("roleId","") or p.get("crew",false)

func unlocked(p:Dictionary) -> bool:
	return staff(p) or p.get("seeking") or p.get("accepting",p.get("serving") or (p.get("isNpc") and not p.get("shiftId")))

func can_interact(p:Dictionary) -> bool:
	return inside() and place.id==p.id and facing_stand() and (staff(p) or p.get("seeking") or (p.get("accessible") and unlocked(p)))

# Use the entrance-facing side of the real counter. A wall between the
# camera and counter must block the interaction even at arm's length.
func facing_stand() -> bool:
	var eye:Vector2=street.position_2d
	var aim:Vector2=street.forward(street.yaw)
	for stand in host_stands:
		var delta:=stand.origin-eye
		if delta.length_squared()>1.75*1.75 or delta.dot(stand.y)>-.14:continue
		if aim.dot(delta.normalized())<.82 or street.pitch>.38 or street.pitch< -1.32:continue
		var start:=cell_point(eye)
		var end:=cell_point(stand.origin)
		var blocked:=false
		for w in floor_plan.walls:
			if w.openingType=="door":continue
			var a:=Vector2(w.x+int(w.edge=="east"),w.y+int(w.edge=="south"))
			var b:=a+(Vector2.RIGHT if w.edge in ["north","south"] else Vector2.DOWN)
			if Geometry2D.segment_intersects_segment(start,end,a,b)!=null:
				blocked=true
				break
		if not blocked:return true
	return false

func prompt(p:Dictionary) -> String:
	if place and p.id==place.id:p=current_place()
	if not unlocked(p):return str(p.name)+"   ·   Closed"
	if not ready_room or p.id!=place.id:return "Preparing "+str(p.name)+"…"
	if not inside():return "Walk in   ·   "+str(p.name)
	if not facing_stand():return "Walk up to the front of the host stand"
	if p.get("seeking"):return "E    Ask about jobs at "+str(p.name)
	if staff(p):return "E    Clock in at "+str(p.name)
	if not p.accessible:return "Find work in this district to dine"
	return "E    Ask for a table at "+str(p.name)

func door_opening() -> bool:
	if waiting_at_door:return true
	if not place or street.driving:return false
	var offset:Vector2=street.position_2d-opening
	return absf(offset.x)<.85 and absf(offset.y)<1.6 and (inside() or absf(offset.y)<street.WALK_RADIUS or unlocked(current_place()))

func cell_point(p:Vector2) -> Vector2:
	var local:=to_floor*Vector3(p.x,0.,p.y)
	return Vector2(local.x,local.z)*2.

func allows(solid:Rect2,p:Vector2) -> bool:
	if not ready_room or solid!=bounds or not solver.map:return false
	var offset:=p-opening
	var depth:float=offset.y*place.facing
	# The actual one-metre leaf replaces just the matching segment of
	# the perimeter wall. All other edges and all fixtures stay solid.
	if depth>=-.2:
		if absf(offset.x)>=.32 or not is_instance_valid(visible_shop) or visible_shop.leaf.rotation.y>=-.97:return false
		# Last seating can pass mid-stride. Never lock a visitor in the jamb.
		var before:float=(street.position_2d.y-opening.y)*place.facing
		return inside() or depth>=before or unlocked(current_place())
	if not bounds.has_point(p) or not inside():return false
	var target:=cell_point(p)
	if staged.interiors.spaces.get(Vector2i(target.floor()))=="kitchen":return false
	solver.position=cell_point(street.position_2d)
	return solver.allowed(target)

func near_room() -> bool:
	return ready_room and place and not handed_off and not street.driving and street.position_2d.distance_squared_to(street.point(place))<20.*20.

func activity(data:Dictionary,stamp:int) -> void:
	if not near_room() or data.id!=place.id:return
	place.serving=data.serving
	place.accepting=data.accepting
	place.shiftId=data.shiftId
	place.accessible=staff(place) or data.canDine
	if data.has("lightLevel") and data.lightLevel!=staged.light_level:
		staged.light_level=int(data.lightLevel)
		staged._configure_fixtures()
		staged.interiors.service({"shift":{"service":street.sky_conditions,"lightLevel":staged.light_level}})
	actor_age=0.
	if data==occupants.get("data"):return
	occupants={"data":data,"stamp":stamp,"dirty":true}

func animate_room(dt:float) -> void:
	if not occupants:return
	actor_age+=dt
	if actor_age>5. or not near_room():
		clear_activity()
		return
	actor_time+=dt
	if actor_time<.05:return
	if occupants.dirty:
		# Spread wardrobe/rig creation across frames at a busy restaurant.
		var data:Dictionary=occupants.data
		var total:int=data.crew.size()
		for group in data.parties:total+=int(group.size)
		actor_limit=mini(total,actor_limit+2)
		occupants.dirty=actor_limit<total
		var layout:=floor_plan.duplicate()
		layout.crewPositions=data.crew.slice(0,actor_limit)
		var frame:={"layout":layout,"restaurant":place,"serverTime":occupants.stamp,"dutySlots":[],"parties":[]}
		for worker in layout.crewPositions:
			var npc:Dictionary=worker.get("npc",{"name":worker.id,"level":1})
			frame.dutySlots.append(worker.merged({"staffing":"npc","npc":npc},true))
		var left:=actor_limit-int(layout.crewPositions.size())
		for group in data.parties:
			if left<=0:break
			frame.parties.append(group.merged({"size":mini(left,int(group.size))},true))
			left-=int(group.size)
		staged.coworkers.sync(staged,frame)
		staged.diners.sync(staged,frame)
		staged.lobby.sync(staged,frame)
	staged.coworkers.animate(staged,actor_time)
	staged.diners.animate(staged,actor_time)
	actor_time=0.

func clear_activity() -> void:
	if not occupants:return
	occupants={}
	actor_limit=0
	actor_time=0.
	staged.coworkers.sync(staged,{"layout":floor_plan})
	for guest in staged.diners.guests.values():staged.diners._remove(guest)
	staged.diners.guests.clear()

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
	# Employment and access can change without rebuilding this street batch.
	for address in street.places:
		if address.id==closest.id and address.kind=="restaurant":return address
	return closest

func _process(dt:float) -> void:
	if handed_off:
		if is_instance_valid(staged) and staged.is_visible_in_tree():street.activity.advance(dt,true)
		return
	if not is_instance_valid(trip) or trip.leaving:return
	if not is_instance_valid(street) or not street.is_visible_in_tree():return
	cooldown-=dt
	if cooldown<=0. and not waiting_at_door and not trip.loading and not street.frozen:
		cooldown=.3
		var target:=nearest()
		# A parking reservation can replace the street batch under a
		# visitor. Keep their floor and rebind the new door in place.
		if inside() and target.get("id")!=place.id:return
		if ready_room and target and target.id==place.id and shop(target)!=visible_shop:
			place=target
			reveal()
		elif target.get("id")!=place.get("id") or (target and shop(target)!=visible_shop):
			discard()
			place=target
			visible_shop=shop(target)
		elif target:place=target
		if place and not pending and not staged and Room.available():
			pending=true
			trip.threshold.discard()
			trip.game.api.request_json("/v1/restaurants/%s/front-room"%place.id,HTTPClient.METHOD_GET,{},received.bind(generation),true)
	if not staged:return
	if not ready_room:
		var started:=preload("res://scripts/frame_jobs.gd").start(&"room_furnish",door_opening())
		if started:
			var complete:bool=staged.furnish_slice(preload("res://scripts/frame_jobs.gd").slice_us(1500))
			preload("res://scripts/frame_jobs.gd").finish(&"room_furnish",started)
			if complete:reveal()
	if ready_room and is_instance_valid(visible_shop):
		# The staged room's own camera is suspended until the shift starts.
		if street.stage.positional_shadow_atlas_size!=staged.viewport_3d.positional_shadow_atlas_size:
			staged.Raster.configure(street.stage,staged.viewport_3d.positional_shadow_atlas_size)
		staged.fixture_shadows.update(staged,street.lens,dt)
		animate_room(dt)
		if door_opening():staged.lobby.hold=maxf(staged.lobby.hold,.15)
		staged.lobby.tick(staged,dt)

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
	floor_plan=layout
	solver.map=layout.get("collision",{}).duplicate()
	solver.map.erase("pad")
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
	to_floor=visible_shop.placement.affine_inverse()
	bounds=visible_shop.bounds
	opening=visible_shop.entrance
	host_stands.clear()
	for item in floor_plan.objects:
		if item.definitionId not in ["host-stand","host-stand-pro"] or not staged.placed.has(item.id):continue
		var pose:Transform3D=visible_shop.placement*staged.placed[item.id].transform
		var point:=Vector2(pose.origin.x,pose.origin.z)
		var front:=Vector2(pose.basis.z.x,pose.basis.z.z).normalized()
		if (opening-point).dot(front)<0.:front=-front
		host_stands.append(Transform2D(front.orthogonal(),front,point))
	staged.lobby.bind(visible_shop.leaf)
	staged.lobby.hold=0.
	staged.lobby.sync(staged,{"layout":floor_plan})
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
	occupants={}
	actor_limit=0
	actor_time=0.
	floor_plan={}
	host_stands.clear()
	solver.map={}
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
	clear_activity()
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
	set_process(true)
	return staged

func depart():
	if not is_instance_valid(street):return null
	set_process(false)
	var outside=street
	var visible_address:=place
	# Cancelling the duty picker leaves the public room untouched. Only
	# a confirmed service floor has adopted the room and changed frames.
	var cancelled:=is_instance_valid(staged) and staged.get_parent()==self and ready_room
	if not cancelled:
		street.align_district(Transform3D.IDENTITY)
		street.district.show()
		if is_instance_valid(staged) and ready_room and is_instance_valid(visible_shop):
			# Return the actual furnished room to the street. Retire the
			# private player, tasks and equipment before the next public tick.
			staged.process_mode=PROCESS_MODE_DISABLED
			staged.viewport_3d.render_target_update_mode=SubViewport.UPDATE_DISABLED
			staged.hide()
			staged.eye_level(true)
			staged.guest_view=null
			for guest in staged.diners.guests.values():staged.diners._remove(guest)
			staged.diners.guests.clear()
			staged.update_snapshot({"layout":floor_plan,"restaurant":place,"serverTime":0,"shift":{"service":street.sky_conditions,"lightLevel":staged.light_level}})
			staged.reparent(self,false)
			reveal()
			street.position_2d=opening+Vector2(0.,visible_address.facing*.72)
			visible_shop.leaf.rotation.y=-1.36
			staged.lobby.hold=.6
		else:
			discard()
			street.position_2d=street.door(visible_address)
		street.yaw=0. if visible_address.facing<0 else PI
		street.pitch=0.
	waiting_at_door=false
	handed_off=false
	street.hud.show()
	street.veil.hide()
	street.frozen=false
	street.door_blocked=true
	street.process_mode=PROCESS_MODE_INHERIT
	street.stage.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	street.set_destination({})
	street.nearest()
	street.show()
	street.update_camera()
	street.get_parent().remove_child(street)
	reparent(street,false)
	return outside

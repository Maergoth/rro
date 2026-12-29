extends Node
## One walkable room shares the street lens, world and presence clock.
## Only a deliberate request inside can create a party or start duty.
const Room=preload("res://scripts/iso_room.gd")
const Front=preload("res://scripts/restaurant_front.gd")
# Keep one public floor in the blocks already resident on the street.
# Measure from its walls, so the end windows work just like the entrance.
const PRELOAD_DISTANCE:=76.
const RETAIN_DISTANCE:=100.
const REPORT_RANGE:=127.
const Jobs=preload("res://scripts/frame_jobs.gd")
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
var arrivals:=preload("res://scripts/service_arrivals.gd").new()
const Outfit=preload("res://scripts/guest_meshes.gd").OutfitImport
var preparing:Outfit
var loading_identity:=""
var loading_signature:=0
var spawn_frame:=-1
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
		if stand_in_reach(eye,aim,street.pitch,stand,to_floor,floor_plan.walls):return true
	return false

static func stand_in_reach(eye:Vector2,aim:Vector2,pitch:float,stand:Transform2D,inverse:Transform3D,walls:Array) -> bool:
	var delta:=stand.origin-eye
	if delta.length_squared()>1.75*1.75 or delta.dot(stand.y)>-.14:return false
	if aim.dot(delta.normalized())<.82 or pitch>.38 or pitch< -1.32:return false
	var start:=floor_cell(inverse,eye)
	var end:=floor_cell(inverse,stand.origin)
	for w in walls:
		if w.openingType=="door":continue
		var a:=Vector2(w.x+int(w.edge=="east"),w.y+int(w.edge=="south"))
		var b:=a+(Vector2.RIGHT if w.edge in ["north","south"] else Vector2.DOWN)
		if Geometry2D.segment_intersects_segment(start,end,a,b)!=null:return false
	return true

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
	return floor_cell(to_floor,p)

static func floor_cell(inverse:Transform3D,p:Vector2) -> Vector2:
	var local:=inverse*Vector3(p.x,0.,p.y)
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
	return ready_room and place and not handed_off and street.position_2d.distance_squared_to(street.point(place))<REPORT_RANGE*REPORT_RANGE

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
	var layout:=floor_plan.duplicate()
	layout.crewPositions=data.crew
	var frame:={"layout":layout,"restaurant":place,"serverTime":stamp,"dutySlots":[],"parties":data.parties,"presences":data.get("presences",[])}
	var employees:={}
	for person in frame.presences:
		if person.kind=="employee":employees[person.characterId]=true
	for worker in data.crew:
		if employees.has(worker.id):continue
		var npc:Dictionary=worker.get("npc",{"name":worker.id,"level":1})
		frame.dutySlots.append(worker.merged({"staffing":"npc","npc":npc},true))
	staged.diners.prioritize_outfits(frame)
	occupants={"data":data,"frame":frame,"dirty":true,"refresh":true}

func _passers_by(frame:Dictionary,incoming:="") -> void:
	var people:Array=frame.get("presences",[])
	if not people and not staged.actors and not staged.diners.visitor_places:return
	var admitted_frame:=frame.duplicate()
	admitted_frame.presences=people.filter(func(p):
		return p.characterId==incoming or (staged.actors.has(p.characterId) and staged.actors[p.characterId].signature==staged.player_signature(p)))
	staged._sync_players(admitted_frame,"")
	staged.GuestView.seat_players(staged,admitted_frame)

# Reconcile each distinct packet once. On later frames service just the
# missing identity, without replaying already seated guests' food, gestures,
# crew routes and player equipment for every other person in the room.
func _advance_cast(until:int) -> void:
	var frame:Dictionary=occupants.frame
	if occupants.refresh:
		var admit:=arrivals.begin(true)
		staged.coworkers.sync(staged,frame,admit)
		staged.diners.sync(staged,frame,admit)
		arrivals.refresh(frame)
		_passers_by(frame)
		staged.lobby.sync(staged,frame)
		occupants.players=frame.presences.filter(func(p):return not staged.actors.has(p.characterId))
		if not occupants.players or occupants.players.front().characterId!=loading_identity or staged.player_signature(occupants.players.front())!=loading_signature:
			preparing=null
			loading_identity=""
		occupants.refresh=false
		if Time.get_ticks_usec()>=until:
			occupants.dirty=not occupants.players.is_empty() or not arrivals.pending.is_empty()
			return
	if (occupants.players or arrivals.pending) and not staged.diners.outfits.prepare_pages(until):return
	if occupants.players:
		var player:Dictionary=occupants.players.front()
		if not preparing:
			var uniform:Dictionary=staged.appearance.account(player)
			staged.gear.prepare(uniform,player.get("equippedItemIds",[]))
			preparing=Outfit.new(staged.wardrobe.outfit(uniform))
			preparing.prefetch(staged.renderer)
			loading_identity=player.characterId
			loading_signature=staged.player_signature(player)
		if preparing.advance(staged.renderer):
			_passers_by(frame,loading_identity)
			occupants.players.pop_front()
			preparing=null
			loading_identity=""
	elif arrivals.pending:arrivals.advance_one(staged,until)
	occupants.dirty=not occupants.players.is_empty() or not arrivals.pending.is_empty()

func animate_room(dt:float) -> void:
	if not occupants:return
	actor_age+=dt
	# Keep the last public actors through delayed packets or a newly
	# rebuilt shop. A confirmed empty room still takes effect immediately.
	if actor_age>20.:
		clear_activity()
		return
	actor_time+=dt
	if occupants.dirty and spawn_frame!=Engine.get_process_frames():
		var started:=Jobs.start(&"front_room_actors")
		if started:
			spawn_frame=Engine.get_process_frames()
			_advance_cast(started+Jobs.slice_us(1500))
			Jobs.finish(&"front_room_actors",started)
	var gap:float=street.position_2d.distance_squared_to(street.position_2d.clamp(bounds.position,bounds.end))
	if actor_time<(.05 if gap<32.*32. else .125):return
	staged.coworkers.animate(staged,actor_time,street.lens)
	staged.diners.animate(staged,actor_time,street.lens,not occupants.dirty)
	if staged.actors:
		staged.elapsed+=actor_time
		staged._animate_players(actor_time)
	actor_time=0.

func _reset_arrivals() -> void:
	arrivals.begin(false)
	arrivals.refresh({})
	preparing=null
	loading_identity=""
	actor_time=0.
	actor_age=0.

func release_activity() -> void:
	# Disposing the entire room also frees its actors. Don't dismantle a
	# busy dining room into a reuse rack which will itself be freed now.
	occupants={}
	_reset_arrivals()

func clear_activity() -> void:
	if not occupants:return
	release_activity()
	staged.coworkers.sync(staged,{"layout":floor_plan})
	_passers_by({"layout":floor_plan})
	for guest in staged.diners.guests.values():staged.diners._remove(guest)
	staged.diners.guests.clear()

func nearest() -> Dictionary:
	if street.tour_place:return {}
	var best:=PRELOAD_DISTANCE
	var closest:Dictionary={}
	var point:Vector2=street.position_2d
	for dx in range(-3,4):
		for dz in range(-3,4):
			var key:Vector2i=street.last_block+Vector2i(dx,dz)
			if not street.batches.has(key):continue
			for p in street.map_blocks.get(key,[]):
				if p.kind!="restaurant":continue
				var front:=shop(p)
				if not front:continue
				var gap:=point.distance_to(point.clamp(front.bounds.position,front.bounds.end))
				if p.id==place.get("id"):
					if gap>=RETAIN_DISTANCE:continue
					# Keep a busy room across a street or a block midpoint.
					# A closer door still wins on its actual approach.
					gap=maxf(gap*.44,gap-25.) if gap>8. else gap-1.
				elif gap>=PRELOAD_DISTANCE:continue
				if gap<best:
					best=gap
					closest=p
	if not closest:return {}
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
		if not street.ground_id and street.lens.environment!=staged.lens.environment:
			street.lens.environment=staged.lens.environment
		if not street.ground_id and street.stage.positional_shadow_atlas_size!=staged.viewport_3d.positional_shadow_atlas_size:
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
	# reveal() binds the street sky after furnishing has finished.
	staged.weather.own_sky=false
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
	staged.street_canopy=visible_shop.canopy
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
	if not street.ground_id:
		street.lens.environment=staged.lens.environment
		street.stage.positional_shadow_atlas_size=staged.viewport_3d.positional_shadow_atlas_size
	visible_shop.reveal(true)
	ready_room=true

func discard() -> void:
	generation+=1
	release_activity()
	floor_plan={}
	host_stands.clear()
	solver.map={}
	if ready_room and is_instance_valid(street) and not street.ground_id:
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

func _window_parking(spaces:Array) -> void:
	if handed_off and is_instance_valid(street):
		street.activity.customers.sync(street,spaces,false)

# A role change swaps the keys used for service, never the people sitting
# in the chairs. Match the initial shift roster to the last street reply.
func _transfer_cast(arriving:bool,state:Dictionary={}) -> void:
	var groups:={}
	var player_tables:={}
	var positions:={}
	if arriving:
		for party in state.get("parties",[]):
			if party.get("kind","npc")=="npc":
				groups[staged.appearance.public_party(party.id)]=party.id
			else:player_tables[staged.appearance.public_party(party.id)]=party.id
		for slot in state.get("dutySlots",[]):
			positions[str(slot.roleId)+"-"+str(int(slot.slotIndex))]=slot.id
	var seats:={}
	for g in staged.diners.guests.values():
		var party:String=groups.get(g.party,"") if arriving else staged.appearance.public_party(g.party)
		if not party or g.get("queued") or g.leaving:
			staged.diners._remove(g)
			continue
		# g.seat is local to the furniture. The last part of the key
		# counts everyone, including guests at joined tables.
		var i:=int(str(g.identity).get_file())
		g.identity=party+"/"+str(i)
		g.party=party
		g.neighbor=party+"/"+str(i ^ 1)
		seats[g.identity]=g
	staged.diners.guests=seats
	var crew:={}
	for g in staged.coworkers.crew.values():
		var key:String=positions.get(g.street_slot,"") if arriving else g.street_slot
		if key:crew[key]=g
		else:g.actor.queue_free()
	staged.coworkers.crew=crew
	var players:={}
	var ids:={}
	if arriving:
		var public_ids:=staged._street_ids(state)
		for id in public_ids:ids[public_ids[id]]=id
	for id in staged.actors:
		var actor:Dictionary=staged.actors[id]
		var key:String=ids.get(id,"") if arriving else actor.get("street_key","")
		if key:
			players[key]=actor
		else:
			staged.GuestView.unseat(staged,actor)
			staged.serving_trays.clear(actor)
			actor.actor.queue_free()
	staged.actors=players
	var places:={}
	for id in staged.diners.visitor_places:
		var props:Dictionary=staged.diners.visitor_places[id]
		var party:String=str(id).get_base_dir()
		party=player_tables.get(party,"") if arriving else staged.appearance.public_party(party)
		if party:places[party+"/"+str(id).get_file()]=props
		else:staged.GuestView._clear_place(props)
	staged.diners.visitor_places=places
	_reset_arrivals()
	occupants={} if arriving else {"dirty":false}

func take(state:Dictionary) -> Room:
	generation+=1
	if staged:_transfer_cast(true,state)
	if not staged:prepare_room(state.layout,state.restaurant,int(state.shift.get("lightLevel",2)))
	if not ready_room:
		staged.furnish_slice(0)
		reveal()
	var frame:=visible_shop.placement
	staged.room.transform=Transform3D.IDENTITY
	street.align_district(frame.affine_inverse())
	if not staged.guest_parking_changed.is_connected(_window_parking):
		staged.guest_parking_changed.connect(_window_parking)
	if state.restaurant.has("guestParking"):_window_parking(state.restaurant.guestParking)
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
			_transfer_cast(false)
			staged.update_snapshot({"layout":floor_plan,"restaurant":place,"serverTime":0,"shift":{"service":street.sky_conditions,"lightLevel":staged.light_level}},"",true)
			staged.reparent(self,false)
			reveal()
			# Match the saved sidewalk position used on reconnect, including
			# an off-centre or rotated custom entrance.
			street.position_2d=street.door(visible_address)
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

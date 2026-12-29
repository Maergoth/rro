extends "check-city-studio.gd"
## Headless street observer with real furniture and crowd meshes. Delay API
## replies to force reversals and a superseded roster at deterministic steps.
var city:=preload("res://scripts/city_play.gd").new()
var game:=Client.new()
const Hitches=preload("res://scripts/frame_hitches.gd")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	create_timer(70.).timeout.connect(quit.bind(1))
	run.call_deferred()

func roster(round_id:String) -> Dictionary:
	var observer=city.service.observer
	var room=observer.staged
	var reply:={"id":observer.place.id,"serving":true,"accepting":true,"shiftId":"busy","canDine":true,
		"parties":[],"crew":[{"id":"host-busser-0","roleId":"host-busser","slotIndex":0,"x":2.5,"y":3.5}]}
	var seats:=0
	for id in room.diners.tables:
		var count:int=room.diners.tables[id].entry.seats.size()
		reply.parties.append({"id":round_id+str(id),"size":count,"state":"dining","tableObjectId":id,"platesOnTable":count})
		seats+=count
	assert(seats>=12)
	return reply

func crowd(round_id:String) -> void:
	var observer=city.service.observer
	var room=observer.staged
	var reply:=roster(round_id)
	var seats:=0
	for party in reply.parties:seats+=int(party.size)
	observer.activity(reply,100)
	var count:int=room.coworkers.crew.size()
	var steps:=0
	var peak:=0
	var maxima:={}
	Hitches.watch(room)
	while observer.occupants.dirty:
		await process_frame
		city.traffic.tick(.005)
		city.walkers.step(.005)
		Hitches.stages.clear()
		var start:=Time.get_ticks_usec()
		observer.animate_room(.005)
		observer.animate_room(.005)
		peak=maxi(peak,Time.get_ticks_usec()-start)
		for stage in [&"guest_decode",&"guest_merge",&"guest_upload",&"service_page",&"crew_spawn",&"guest_plate"]:
			maxima[stage]=maxi(maxima.get(stage,0),Hitches.stages.get(stage,0))
		var residents:int=room.coworkers.crew.size()
		for id:String in room.diners.guests:
			assert(not id.begins_with("obsolete"))
			if id.begins_with(round_id):residents+=1
		assert(residents-count<=1)
		count=residents
		steps+=1
		assert(steps<800)
	Hitches.stop(room)
	assert(count==seats+1)
	assert(room.diners.outfits.service_pages.has("tailoring"))
	assert(room.diners.outfits.service_pages.has("meal"))
	for id:String in room.diners.guests:
		if id.begins_with(round_id):assert(room.diners.guests[id].plate.visible)
	print(round_id," ",seats," diners and one host over ",steps," ticks with traffic, peak actor work ",peak," us, stages ",maxima)

func check_industrial_cooler() -> void:
	# The street fixture has a compact cooler. A larger kitchen has separate
	# stock bins for each restaurant, even when both use identical shelving.
	var layout:={"walkIn":{"width":8,"height":6,"x":0,"y":0,"door":{"edge":"south","x":4.5,"y":5.5}}}
	var view:={"dressing":Node3D.new()}
	var original=preload("res://scripts/break_areas.gd").new()
	var copy=preload("res://scripts/break_areas.gd").new()
	assert(not original.prepare(layout,Time.get_ticks_usec()))
	assert(not original.racks and view.dressing.get_child_count()==0)
	assert(original.prepare(layout,Time.get_ticks_usec()+1000000))
	var prepared:Dictionary=original.pending_racks.meshes.duplicate()
	original.place(view,layout)
	assert(not original.pending_racks)
	assert(original.racks.meshes==prepared)
	copy.reuse_models(original)
	copy.place(view,layout)
	assert(original.racks.bins.size()==4)
	for key in original.racks.bins:
		assert(copy.racks.bins[key]!=original.racks.bins[key])
		assert(copy.racks.bins[key].mesh==original.racks.bins[key].mesh)
	for key in original.racks.active_models:
		assert(copy.racks.meshes[key]==original.racks.meshes[key])
	var shifted=preload("res://scripts/break_areas.gd").new()
	shifted.reuse_models(copy)
	layout.walkIn.door.x=2.5
	shifted.place(view,layout)
	assert(shifted.cabinet!=copy.cabinet and shifted.meshes[shifted.cabinet]!=copy.meshes[copy.cabinet])
	var compact=preload("res://scripts/break_areas.gd").new()
	compact.reuse_models(shifted)
	compact.place(view,{"walkIn":{"width":3,"height":3,"x":0,"y":0,"door":{"x":1.5,"y":2.5,"edge":"south"}}})
	var back=preload("res://scripts/break_areas.gd").new()
	back.reuse_models(compact)
	back.place(view,layout)
	assert(not back.meshes.has(copy.cabinet))
	assert(back.meshes[back.cabinet]==shifted.meshes[shifted.cabinet])
	for key in shifted.racks.active_models:
		assert(back.racks.meshes[key]==shifted.racks.meshes[key])
	view.dressing.free()

func run() -> void:
	check_industrial_cooler()
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_CITY_ACCESS")))
	root.add_child(game)
	game.add_child(city)
	city.set_process(false)
	var gate:Array=data.trip.access.path[-1]
	var first:={"restaurantId":data.trip.restaurantId,"venue":data.trip.venue,"name":data.trip.name,"access":data.trip.access,"built":true}
	var other:Dictionary=data.project.walks.filter(func(w):return w.venue.cell!=data.trip.venue.cell).front()
	other.merge({"restaurantId":"nearby","name":"Neighbour","built":true})
	data.project.walks=[first,other]
	data.revision=data.project.revision
	data.spawn={"x":gate[0],"z":gate[1],"y":first.access.padCm*.01,"yaw":0.}
	city.setup(game,data.project.region)
	game.reply(city.PATH,data)
	var district=city.district
	var service=city.service
	var observer=service.observer
	var room=district.dining
	var original:Vector2=city.player
	var obsolete:={"id":first.restaurantId,"serving":true,"accepting":true,"shiftId":"busy","canDine":true,
		"parties":[{"id":"obsolete","size":8,"state":"waiting"}],"crew":[]}
	observer.activity(obsolete,10)
	observer._advance_cast(0)
	assert(observer.arrivals.guests.size()==8)
	await crowd("lunch")
	var guest=room.diners.guests.values().front().actor
	var worker=room.coworkers.crew.values().front().actor
	# Deliberately put another entrance just over the midpoint. Walking
	# to the opposite pavement shouldn't cancel the room or request a swap.
	var saved:Array=other.access.path[-1]
	var middle:Vector2=original+district.front*112.
	other.access.path[-1]=[middle.x,middle.y]
	for distance in [12.,32.,54.,64.,59.,64.,21.,0.]:
		city.player=original+district.front*distance
		service.sync({})
		assert(not game.requests and observer.near_room())
		assert(room==district.dining and guest.is_visible_in_tree() and worker.is_visible_in_tree())
		assert(room.diners.guests.values().front().actor==guest and room.coworkers.crew.values().front().actor==worker)
	city.player=middle
	assert(service.nearest()==other)
	other.access.path[-1]=saved
	city.player=original
	await crowd("supper")
	var reply:Dictionary=data.trip.room.duplicate(true)
	reply.restaurant.id=other.restaurantId
	reply.restaurant.name=other.name
	var old_count:int=room.placed.size()
	var cache_count:int=room.diners.outfits.meshes.size()
	# A different POS finish must keep its own shell and the same display.
	var kiosk=room.interiors.service_terminal(room.room,Vector3.ZERO,0.)
	var screen=kiosk.get_node("OrderScreen").mesh
	var shell=kiosk.mesh
	kiosk.free()
	var tailoring:WeakRef=weakref(room.diners.outfits.service_pages.tailoring)
	var dish=room.diners.guests["supper"+str(room.diners.tables.keys().front())+"/0"].plate.mesh
	assert(cache_count>0)
	for cancel in ["node","stage","exterior",""]:
		city.player=district.point(saved)
		service.sync({})
		game.reply("/v1/restaurants/nearby/front-room",reply)
		assert(service.next_walk and not service.preparing and district.dining==room)
		await process_frame
		service.prepare_step()
		var next=service.preparing
		assert(next and not next.prepared_room and service.awaiting_stage and next.viewport_3d.world_3d!=district.get_world_3d())
		assert(next.street_catalog and is_same(next.street_catalog,room.street_catalog))
		assert(next.street_catalog.models.is_read_only() and next.street_catalog.terminals.size()==2)
		assert(not is_same(next.library.index,room.library.index) and next.library.index.size()==room.library.index.size())
		for terminal:Dictionary in next.street_catalog.terminals:
			assert(not next.street_catalog.models.has(terminal.key))
			assert(next.library.index[terminal.key]==terminal)
			assert(not is_same(next.library.index[terminal.key].max,terminal.max))
			assert(not is_same(next.library.index[terminal.key].max,room.library.index[terminal.key].max))
		assert(next.supply_index.is_read_only() and is_same(next.supply_index,room.supply_index))
		assert(next.supply_goods.is_read_only() and is_same(next.supply_goods,room.supply_goods))
		assert(next.ids==room.ids and not is_same(next.ids,room.ids))
		assert(next.finishes._aliases==room.finishes._aliases and not is_same(next.finishes._aliases,room.finishes._aliases))
		var register_key:String=next.ids["pos-terminal"]
		assert(not is_same(next.library.index[register_key].max,room.library.index[register_key].max))
		if cancel!="node":
			var polls:=0
			while service.awaiting_stage:
				await process_frame
				service.prepare_step()
				polls+=1
				assert(polls<240 and district.dining==room)
			assert(next.prepared_room and not service.awaiting_stage and district.dining==room)
			assert(next.map_hash==next.layout_signature(reply.layout,reply.restaurant))
			assert(next.prepared_room.finishes==next.surface_finishes(reply.layout,reply.restaurant))
			var walls:Dictionary=next.prepared_room.walls
			assert(walls.cuts==next.DoorCuts.for_spans(walls.spans,Vector2i((next.map_size*2.).round()),next.doorway_fit))
		assert(next.diners.outfits.meshes.size()==cache_count)
		assert(next.interiors.meshes.OrderScreen==screen)
		assert(next.interiors.meshes["ServicePOS"+room.interiors.ENAMEL]==shell)
		assert(not next.interiors.meshes.has("CofferedCeiling"))
		assert(next.interiors.dining_lens!=room.interiors.dining_lens)
		var alternate=next.interiors.service_terminal(next.room,Vector3.ZERO,0.,true)
		assert(alternate.mesh!=shell and alternate.get_node("OrderScreen").mesh==screen)
		alternate.free()
		if cancel=="exterior":
			var current_blocks:Array=district.buildings.duplicate()
			var terrain_revision:int=district.ground.terrain_revision
			var remaining:=1000
			while not service.next_front:
				await process_frame
				service.prepare_step()
				remaining-=1
				assert(remaining>0 and district.dining==room and observer.staged==room)
			var lot=service.next_lot
			var building=service.next_front
			assert(not lot.is_visible_in_tree() and not building.is_visible_in_tree())
			assert(current_blocks==district.buildings and terrain_revision==district.ground.terrain_revision)
			city.player=original
			service.prepare_step()
			await process_frame
			assert(not is_instance_valid(lot) and not is_instance_valid(building))
			assert(not is_instance_valid(next) and not service.next_plan and not service.pending)
			assert(district.dining==room and district.cafe.is_visible_in_tree() and district.carpark.is_visible_in_tree())
			continue
		if cancel:
			city.player=original
			service.prepare_step()
			await process_frame
			assert(not service.pending and not service.awaiting_stage and not is_instance_valid(next) and district.dining==room)
			continue
		var slices:=2
		while service.next_walk:
			await process_frame
			assert(district.dining==room and room.room.is_visible_in_tree())
			assert(district.trip.restaurantId==first.restaurantId and service.observer.staged==room)
			service.prepare_step()
			slices+=1
			assert(slices<1000)
		assert(slices>5 and district.dining==next and observer.staged==next and not next.prepared_room)
		assert(district.carpark.is_visible_in_tree() and district.cafe.is_visible_in_tree())
		assert(not service.next_lot and not service.next_front and not service.next_plan)
		assert(next.placed.size()==old_count and next.viewport_3d.world_3d==district.get_world_3d())
		assert(district.trip.restaurantId=="nearby" and not observer.occupants and not next.diners.guests)
		assert(district.retiring==room and not room.room.is_visible_in_tree())
		assert(room.breaks.cabinet and room.ice_machine.unit)
		assert(next.breaks.door!=room.breaks.door and next.ice_machine.unit!=room.ice_machine.unit)
		assert(next.ice_machine.meshes.cabinet==room.ice_machine.meshes.cabinet)
		assert(next.breaks.meshes[room.breaks.cabinet]==room.breaks.meshes[room.breaks.cabinet])
		assert(next.washroom.cabinet!=room.washroom.cabinet and next.washroom.paper!=room.washroom.paper)
		assert(next.washroom.paper.mesh==room.washroom.paper.mesh)
		assert(next.washroom.paper.material_override==next.washroom.cabinet.paint)
		assert(next.washroom.cabinet.paint!=room.washroom.cabinet.paint)
		assert(next.washroom.cabinet.millwork()==room.washroom.cabinet.millwork())
		assert(room.process_mode==Node.PROCESS_MODE_DISABLED and not room.is_in_group("room_lights"))
		for i in 300:
			await process_frame
			if not is_instance_valid(room):break
		assert(not is_instance_valid(room))
		print("Three cancelled replacements, one completed in ",slices," slices with ",cache_count," reused cuts")
	await crowd("return")
	assert(district.dining.diners.outfits.service_pages.tailoring==tailoring.get_ref())
	assert(district.dining.diners.guests.values().front().plate.mesh==dish)
	# A diner may enter without any crew or other available skeleton.
	observer.clear_activity()
	var alone:=obsolete.duplicate(true)
	alone.id=other.restaurantId
	alone.parties=[{"id":"solo","size":1,"state":"waiting"}]
	observer.activity(alone,200)
	while observer.occupants.dirty:
		await process_frame
		observer.animate_room(.005)
	assert(district.dining.diners.guests.has("solo/0") and not district.dining.coworkers.crew)
	city.connected=false
	game.free()
	await process_frame
	print("City dining return passed")
	quit()

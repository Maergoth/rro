extends "check-home-pair.gd"
## Real clients, ordinary first-person fixture interactions and a hard disconnect.

func run() -> void:
	await boot_pair()
	var city=game.city
	var tour=city.district.tours[lot_id]
	assert(city.visiting()==tour.resident.siteId)
	if not again:
		signal_peer(role+"-ready")
		await wait_for("guest-ready" if role=="host" else "host-ready")
	match OS.get_environment("PAIR_CHECK"):
		"shower":await wash(city,tour,"shower",Vector2(8.55,3.35))
		"bath":await wash(city,tour,"brook-bath",Vector2(9.5,3.5))
		"breakfast","studio":await breakfast(city,tour)
		"lounge":await lounge(city,tour)
		"laundry":await laundry(city,tour)
		_:assert(false)
	print(role," complete")
	await finish()

func focus_item(city,tour,id:String,allowed:=true,level:=0) -> Node3D:
	# Step along the kitchenette. The tap blocks a diagonal line from
	# the fridge to the single burner at the far end.
	if id=="mini-range":assert(walk(city,tour.point(Vector2(9.,5.5))))
	if id=="counter":assert(walk(city,tour.point(Vector2(5.5,5.5))))
	var model:=aim_item(city,tour.rooms[level],id)
	var target:Dictionary=tour.furnishing(city.camera,city.district.gallery)
	assert(target.get("model")==model,"Cannot reach %s from %s, aimed at %s"%[id,tour.local(city.player),target.get("kind")])
	assert(not city.furniture.target().is_empty()==allowed,"Incorrect access for %s to %s"%[role,id])
	return model

func use_item(city,tour,id:String,level:=0) -> Node3D:
	while city.reporting:await process_frame
	var model:=focus_item(city,tour,id,true,level)
	key(KEY_E)
	while city.pending or city.furniture.kitchen.ordering:await process_frame
	return model

func drop() -> void:
	print("HOME_DROP_NOW")
	while true:await process_frame

func wash(city,tour,id:String,point:Vector2) -> void:
	var f=city.furniture
	assert(tour.local(city.player).distance_to(point)<.03)
	var dropped:=OS.get_environment("PAIR_OFFLINE")
	if dropped:
		await interrupted_wash(city,tour,id,dropped)
		return
	if role=="guest":
		if again:
			assert(not f.active() and not focus_item(city,tour,id).has_node("InUse"))
			await send_pose(city)
			signal_peer("rejoined")
			await wait_for("claimed")
			return
		await start_wash(city,tour,id)
		await send_pose(city)
		signal_peer("washing")
		await wait_for("observed")
		await drop()
	else:
		await wait_for("washing")
		var seen:=await observe_wash(city,tour,id,guest)
		await create_timer(.55).timeout
		await send_pose(city)
		assert(not city.peers.others[guest].tag.visible,"Displayed the name tag over a private fixture")
		signal_peer("observed")
		await wait_for("rejoined")
		while is_instance_valid(seen.actor):await process_frame
		await start_wash(city,tour,id)
		f.close()
		await send_pose(city)
		signal_peer("claimed")
		print("Guest wash, observer privacy, exclusion and release after disconnect")

func observe_wash(city,tour,id:String,other:String) -> Dictionary:
	while not city.peers.others.get(other,{}).has("washing"):await process_frame
	var peer:Dictionary=city.peers.others[other]
	var model:=focus_item(city,tour,id)
	var wash_state:Dictionary=peer.washing
	assert(model==wash_state.model and city.furniture.washing_here(model))
	assert(wash_state.cover.water==(id=="shower") and wash_state.cover.bars.size()==2)
	assert(wash_state.actor.is_visible_in_tree() and not peer.body.visible and not peer.tag.visible)
	assert(city.furniture.hint().contains("in use"),city.furniture.hint())
	await use_item(city,tour,id)
	assert(not city.furniture.active() and not model.has_node("InUse"),"Second use under another bather")
	return wash_state

func interrupted_wash(city,tour,id:String,dropped:String) -> void:
	var other:=host if role=="guest" else guest
	var f=city.furniture
	if role==dropped:
		if not again:
			await start_wash(city,tour,id)
			await send_pose(city)
			signal_peer("washing")
			await wait_for("observed")
			await drop()
		# A new process has the same saved foot position, but the other
		# player claimed the fixture while this one was absent.
		assert(not f.active())
		var current:=await observe_wash(city,tour,id,other)
		signal_peer("rejoined")
		await wait_for("vacated")
		# An authoritative standing pose must supersede the quiet timeout.
		await send_pose(city)
		var peer:Dictionary=city.peers.others[other]
		assert(not peer.has("home_pose"))
		await process_frame
		await process_frame
		assert(not is_instance_valid(current.actor) and not f.washing_here(current.model))
		assert(peer.body.visible and not peer.tag.visible and not peer.has("washing"))
		signal_peer("clear")
		return
	await wait_for("washing")
	var previous:=await observe_wash(city,tour,id,other)
	signal_peer("observed")
	await wait_for("offline")
	var start:=Time.get_ticks_msec()
	var hidden_frames:=0
	var tried_during_grace:=false
	while city.peers.others.has(other):
		var peer:Dictionary=city.peers.others[other]
		assert(peer.has("washing") and peer.washing.actor==previous.actor)
		assert(not peer.body.visible and not peer.tag.visible,"Private actor or label leaked after disconnect")
		for band:Node3D in previous.cover.bars:assert(band.is_visible_in_tree(),"A privacy panel disappeared early")
		if not tried_during_grace and Time.get_ticks_msec()*.001-float(peer.heard)>6.25:
			# The regular walker timeout has passed. The server still
			# reserves the fixture and the tap must stay blocked.
			assert(f.hint().contains("in use"))
			await use_item(city,tour,id)
			assert(not f.active() and not previous.model.has_node("InUse"))
			tried_during_grace=true
		hidden_frames+=1
		await process_frame
	await process_frame
	assert(tried_during_grace,"Lost the bather while the server still holds the fixture")
	assert(hidden_frames>0 and not is_instance_valid(previous.actor),"Temporary bather survived peer removal")
	for band in previous.cover.bars:assert(not is_instance_valid(band),"Privacy panel survived peer removal")
	assert(not f.washing_here(previous.model) and not previous.model.has_node("InUse"),"Water persisted after a disconnect")
	assert(not f.hint().contains("in use"))
	print(id," observer ",role," covered frames ",hidden_frames," released after ",Time.get_ticks_msec()-start," ms")
	await start_wash(city,tour,id)
	await send_pose(city)
	signal_peer("reclaimed")
	await wait_for("rejoined")
	assert(f.active() and f.valid(),"Rejoining bather replaced the current occupant")
	f.close()
	await send_pose(city)
	signal_peer("vacated")
	await wait_for("clear")
	print("Reclaimed before reconnect, previous occupant excluded, normal release observed")

func start_wash(city,tour,id:String) -> void:
	var f=city.furniture
	var model:=await use_item(city,tour,id)
	if id=="shower":
		assert(f.closet.activity=="shower" and f.valid(),city.notice.text)
		assert(f.closet.cover.bars.size()==2)
	else:
		var basin=model.get_node("InUse")
		await basin.changed
		assert(basin.full)
		await use_item(city,tour,id)
		assert(f.seated and f.valid() and model==f.seat,city.notice.text)

func breakfast(city,tour) -> void:
	var kitchen=city.furniture.kitchen
	var studio:bool=city.homes[0].get("tower",false)
	var fridge:="mini-fridge" if studio else "fridge"
	var range_id:="mini-range" if studio else "range"
	var surface:="counter" if studio else "table-two"
	assert(tour.local(city.player).distance_to(Vector2(6.5,5.5) if studio else Vector2(14.5,3.5))<.03)
	if role=="guest":
		for id in [fridge,range_id,surface]:focus_item(city,tour,id,false)
		signal_peer("restricted")
		await wait_for("served")
		assert(not kitchen.pantry and not kitchen.cooked)
		signal_peer("seen")
		return
	if not again:await wait_for("restricted")
	if not again or studio:
		await use_item(city,tour,fridge)
		assert(kitchen.pantry.lots[0].portions==2,city.notice.text)
		await use_item(city,tour,fridge)
		assert(kitchen.eggs,city.notice.text)
		if studio and not again:
			await send_pose(city)
			await drop()
		var stove:=await use_item(city,tour,range_id)
		assert(kitchen.cooked.get("id")=="omelet" and stove.has_node("InUse"),city.notice.text)
		if not again:
			await send_pose(city)
			await drop()
		await use_item(city,tour,range_id)
	else:
		await use_item(city,tour,surface)
	assert(kitchen.pantry.lots[0].portions==1 and kitchen.meal==kitchen.cooked.name)
	var table:=await use_item(city,tour,surface)
	assert(table.has_node("InUse") and kitchen.meal=="")
	await use_item(city,tour,surface)
	assert(not kitchen.cooked and kitchen.pantry.lots[0].portions==1 and kitchen.pantry.earned>0)
	signal_peer("served")
	await wait_for("seen")
	print("Owner-only ingredients, cooking and single serving on ",surface)

func lounge(city,tour) -> void:
	var f=city.furniture
	assert(tour.local(city.player).distance_to(Vector2(14.5,13.75))<.03)
	if role=="guest":
		if again:
			assert(not f.active())
			for id in ["tv","floor-lamp"]:assert(not focus_item(city,tour,id).has_node("InUse"))
			await send_pose(city)
			signal_peer("rejoined")
			await wait_for("claimed")
			return
		var lamp:=await use_item(city,tour,"floor-lamp")
		assert(lamp.get_node("InUse/Bulb").light_energy>0.)
		var tv:=await use_item(city,tour,"tv")
		var screen=tv.get_node("InUse/Screen")
		await create_timer(.4).timeout
		assert(screen.visible and screen.feed)
		var station:int=screen.station
		assert(f.tune(1) and screen.station!=station)
		await use_item(city,tour,"sofa")
		assert(f.seated,city.notice.text)
		await send_pose(city)
		signal_peer("sat")
		await wait_for("observed")
		await drop()
	else:
		await wait_for("sat")
		while city.peers.others.get(guest,{}).get("home_pose",{}).get("kind")!="sit":await process_frame
		for id in ["tv","floor-lamp"]:assert(not focus_item(city,tour,id).has_node("InUse"))
		await use_item(city,tour,"sofa")
		assert(not f.seated,"Two players using one seat")
		signal_peer("observed")
		await wait_for("rejoined")
		await use_item(city,tour,"sofa")
		assert(f.seated,city.notice.text)
		f.close()
		await send_pose(city)
		signal_peer("claimed")
		print("Guest lamp and TV local, occupied sofa shared, cleared on reconnect")

func laundry(city,tour) -> void:
	assert(absf(city.district.gallery-tour.base-tour.HEIGHT)<.02)
	if role=="guest":
		if again:
			assert(tour.local(city.player).distance_to(Vector2(4.5,6.5))<.03)
			var cabinet:=focus_item(city,tour,"dresser",true,1)
			assert(not cabinet.has_node("InUse") and absf(cabinet.get_node("Drawer").position.z)<.001)
			for p in [Vector2(12.5,6.5),Vector2(12.5,3.5)]:assert(walk(city,tour.point(p)))
			var idle:=focus_item(city,tour,"washer",true,1)
			assert(not idle.has_node("InUse") and idle.get_node("Towels").visible)
			signal_peer("rejoined")
			return
		var washer:=await use_item(city,tour,"washer",1)
		var cycle=washer.get_node("InUse/Cycle")
		await create_timer(.3).timeout
		assert(cycle.time>.1 and not washer.get_node("Towels").visible)
		await use_item(city,tour,"washer",1)
		assert(cycle.paused)
		for p in [Vector2(12.5,6.5),Vector2(4.5,6.5)]:assert(walk(city,tour.point(p)))
		var dresser:=await use_item(city,tour,"dresser",1)
		await create_timer(.4).timeout
		assert(dresser.get_node("Drawer").position.z>.3)
		await send_pose(city)
		signal_peer("opened")
		await wait_for("observed")
		await drop()
	else:
		await wait_for("opened")
		assert(not focus_item(city,tour,"washer",true,1).has_node("InUse"))
		for p in [Vector2(12.5,6.5),Vector2(4.5,6.5)]:assert(walk(city,tour.point(p)))
		assert(not focus_item(city,tour,"dresser",true,1).has_node("InUse"))
		signal_peer("observed")
		await wait_for("rejoined")
		print("Upstairs washer and dresser local, saved position and closed drawer on reconnect")

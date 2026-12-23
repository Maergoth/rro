extends "check-shared-ride.gd"
## Run node tools/three/check-shared-ride.mjs --directory [image-output-dir].
class Local extends "res://scripts/main.gd":
	func _ready() -> void:
		api=RroApiClient.new()
		add_child(api)
		api.server_url="http://127.0.0.1:"+OS.get_environment("RIDE_PORT")
		api.session_token=OS.get_environment("RIDE_B")
		theme=make_theme()

var game:Local
var resumed:=0
var visit:Dictionary
var room:=preload("check-home-builder.gd").Offline.new()

func resume() -> void:
	resumed+=1

func open(channel:String,venue:Dictionary={}) -> bool:
	game.read_local(channel,resume,venue)
	return await until(func():return not game.directory_view.busy,channel+" loaded")

func button(prefix:String) -> Button:
	for b in game.directory_view.page.find_children("*","Button",true,false):
		if b.text.begins_with(prefix):return b
	return null

func choose(prefix:String) -> bool:
	var b:=button(prefix)
	if not b or b.disabled:
		check(false,prefix+" missing or disabled")
		return false
	b.pressed.emit()
	return await until(func():return not is_instance_valid(game.directory_view) or not game.directory_view.busy,prefix+" completed")

func tap(prefix:String) -> void:
	var surface=game.directory_view.phone
	var b:=button(prefix)
	check(is_instance_valid(b),"phone has "+prefix)
	if not b:return
	var pixel:Vector2=surface.to_screen(b.get_global_rect().get_center())
	check(surface._hit(pixel).distance_to(b.get_global_rect().get_center())<.1,"project "+prefix)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.pressed=down
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=pixel
		e.global_position=pixel
		root.push_input(e,true)
		await process_frame

func escape_menu() -> void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=down
		e.keycode=KEY_ESCAPE
		root.push_input(e,true)
		await process_frame

func market_ready() -> bool:
	return await until(func():
		var panel=game.directory_view
		return panel and panel.market and not panel.market.loading and panel.market.controls.has("tour"),"housing market")

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game=Local.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.api.get_json("/v1/bootstrap",func(ok,data,_status):
		if ok:game.bootstrap=data)
	if not await until(func():return not game.bootstrap.is_empty(),"initial session"):
		quit(1)
		return
	if not await open("paper"):
		quit(1)
		return
	var panel=game.directory_view
	await shot("local-paper")
	await choose("Homes")
	if not await market_ready():
		quit(1)
		return
	await escape_menu()
	check(not panel.market and panel.page.visible,"paper opens and closes housing")
	var vacancy:Dictionary={}
	for house in panel.listings:
		if house.name=="Lantern Cafe":vacancy=house
	check(not vacancy.is_empty(),"hiring notice")
	var balance:int=game.bootstrap.inventory.cashCents
	await choose("Phones & tablets")
	check(panel.tab=="devices" and panel.supplies.devices.size()==4,"paper lists devices")
	panel.page.find_child("tide",true,false).pressed.emit()
	check(button("Buy Tide Mini")!=null and game.bootstrap.inventory.cashCents==balance,"preview has no charge")
	panel.page.find_child("ridge",true,false).pressed.emit()
	balance-=int(panel.supplies.devices[2].price)
	await choose("Buy Ridge Pro")
	check(panel.supplies.phone and game.bootstrap.character.phoneModel=="ridge","phone activated")
	check(panel.page.find_child("ridge",true,false).disabled and balance==game.bootstrap.inventory.cashCents,"no duplicate charge")
	await choose("Groceries")
	check(button("Order").disabled,"no empty orders")
	panel.supplies.revision-=1
	await choose("+")
	await choose("Order")
	check(panel.notice.text.contains("pantry changed") and panel.supplies.cash==balance,"stale quote refresh with explanation")
	await choose("+")
	await choose("+")
	await choose("−")
	check(panel.basket.size()==1,"adjust order")
	balance-=int(panel.supplies.catalog[0].price)
	await shot("local-cart")
	await choose("Order")
	check(panel.basket.is_empty() and panel.supplies.lots.size()==2 and balance==game.bootstrap.character.cashCents,"delivery and cash")
	await shot("local-delivery")
	var key:=InputEventKey.new()
	key.keycode=KEY_ESCAPE
	key.pressed=true
	panel._input(key)
	check(resumed==1 and game.directory_view==null,"escape returns to street")
	await open("phone")
	check(game.directory_view.phone.model=="ridge","selected phone is held")
	check(game.directory_view.supplies.phone and game.directory_view.supplies.lots.size()==2,"phone shares pantry")
	if not await until(func():return game.directory_view.phone.lift==1.,"raise phone"):
		quit(1)
		return
	await shot("local-phone")
	await tap("Friends")
	await until(func():return not game.directory_view.busy,"read social contacts")
	check(game.directory_view.tab=="people" and game.directory_view.notice.text.contains("friends"),"phone contacts")
	await tap("Arcade")
	var ranked=game.directory_view.page.get_child(-1)
	await tap("Play")
	if not await until(func():return ranked.phase=="ready","ranked phone run"):
		quit(1)
		return
	# One lift uses the starting shield and clears the first gate, then
	# the next crash should submit the tape to the real local server.
	await tap("Lift")
	if not await until(func():return ranked.phase=="board","ranked phone result"):
		quit(1)
		return
	check(ranked.run.points>0,"scoring gate")
	var persisted:=false
	for label in ranked.find_children("*","Label",true,false):
		if label.text=="Your best   %d pts"%ranked.run.points:persisted=true
	check(persisted,"verified score in serverwide leaderboard")
	await tap("‹ Games")
	await tap("Classics")
	var arcade=game.directory_view.page.get_child(-1)
	check(arcade.buttons.size()==16,"memory board")
	for mode in [0,1,2]:
		arcade.start(mode)
		arcade.tap(arcade.selected if mode==2 else 0)
	check(arcade.solved==1 and arcade.deadline>0,"timed arcade")
	await tap("Photos")
	await until(func():return not game.directory_view.busy,"read feed")
	check(game.directory_view.tab=="feed" and button("Open camera")!=null,"empty feed")
	await tap("Groceries")
	check(game.directory_view.tab=="food","phone navigation")
	await tap("+")
	await shot("local-phone-cart")
	await tap("Homes")
	if not await market_ready():
		quit(1)
		return
	check(not game.directory_view.phone.visible,"put phone away while browsing")
	var remote=game.directory_view.market
	remote.controls.tour.pressed.emit()
	if not await until(func():return is_instance_valid(remote.builder),"walk through home"):
		quit(1)
		return
	await shot("local-home-tour")
	check(remote.builder.touring and not remote.builder.can_move,"read only tour")
	if remote.builder.looking:await escape_menu()
	await escape_menu()
	check(not remote.builder and remote.page.visible,"leave tour to listings")
	await escape_menu()
	check(game.directory_view.phone.visible and game.directory_view.basket.size()==1,"resume phone and retain cart")
	# The active home or its cabinet count may have changed since sign-in.
	game.bootstrap.character.styleShop.wardrobe={"capacity":0,"used":0,"free":0}
	await tap("Clothes & gear")
	if not await until(func():return is_instance_valid(game.current_editor) and is_instance_valid(game.current_editor.guide.loadout),"studio on phone"):
		quit(1)
		return
	var gear=game.current_editor.guide.loadout
	check(game.current_editor.guide.back_to_title.text.contains("Close"),"contextual exit")
	var storage:Dictionary=game.bootstrap.character.styleShop.wardrobe.duplicate()
	check(storage.free>0 and storage.used==0,"shop uses current wardrobe capacity")
	gear.open_gear("All")
	gear.shop_pick("top-1")
	await shot("local-shopping")
	balance-=int(gear.catalog["top-1"].priceCents)
	gear.send({"action":"buy","itemId":"top-1"})
	gear.controls.save_gear.pressed.emit()
	if not await until(func():return resumed==2,"gear checkout returns to street"):
		quit(1)
		return
	check(game.directory_view==null and game.current_editor==null,"shop cleaned up")
	check("top-1" in game.bootstrap.character.styleShop.owned and balance==game.bootstrap.inventory.cashCents,"clothing purchased")
	var refreshed:Dictionary=game.bootstrap.character.styleShop
	check(refreshed.wardrobe.used==1 and refreshed.wardrobe.free==storage.free-1,"clothes use a hanger at checkout")
	var current_outfit=game.bootstrap.character.appearance.creator
	check(not "top-1" in refreshed.equipped and (not current_outfit or current_outfit.top==0),"purchase stored without changing clothes")
	await open("desk")
	check(game.directory_view.supplies.cash==balance,"desk matches phone")
	await choose("Devices")
	game.directory_view.page.find_child("harbor",true,false).pressed.emit()
	balance-=int(game.directory_view.supplies.devices[3].price)
	await choose("Replace your device with Harbor Tab")
	check(game.bootstrap.character.phoneModel=="harbor" and game.bootstrap.character.cashCents==balance,"desk replaces phone with personal tablet")
	await choose("Homes")
	if not await market_ready():
		quit(1)
		return
	await escape_menu()
	await choose("Clothes & gear")
	game.current_editor.guide.back_to_title.pressed.emit()
	if not await until(func():return resumed==3,"shop exit"):
		quit(1)
		return
	if vacancy:
		await open("door",vacancy)
		await shot("local-hiring")
		await choose("Apply for")
		check(game.bootstrap.employment and game.bootstrap.employment.restaurantId==vacancy.id,"application accepted")
		await shot("local-hired")
		await choose("Back to the door")
	check(resumed==4 and game.directory_view==null,"returned once per visit")
	await home_visit()
	await shop_on_street()
	game.free()
	for i in 12:await process_frame
	print("Local directory checks ",errors)
	quit(1 if errors else 0)

func shop_on_street() -> void:
	var region:String=game.bootstrap.character.homeRegionId
	var old:String=game.bootstrap.housing.siteId
	game.step_outside(old,region)
	var trip=game.travel
	if not await until(func():return trip.street and is_instance_valid(trip.street.car),"street setup"):return
	var street=trip.street
	street.focused=true
	street.position_2d=street.boarding_point()
	street.take_seat()
	if not await until(func():return trip.choice and trip.choice.buttons.has("homes"),"shop homes on GPS"):return
	push(trip,"back")
	street.hud.open_phone()
	if not await until(func():return game.directory_view and not game.directory_view.busy and game.directory_view.phone.lift==1.,"tablet in vehicle"):return
	check(game.directory_view.phone.model=="harbor","purchased tablet is held")
	await tap("Directions")
	check(not game.directory_view and trip.choice and trip.choice.buttons.has("homes"),"tablet hands off to driver directions")
	var parked:Dictionary=street.parking.duplicate()
	var paper:int=street.doorstep.get_instance_id()
	await shot("local-gps")
	push(trip,"homes")
	check(street.driving and street.free_roam and not trip.choice and not game.directory_view,"looking for homes keeps control of the car")
	if not await until(func():return not street.realty.parcels.is_empty(),"nearby properties"):return
	check(street.parking==parked,"shopping kept parking")
	street.disembark()
	if street.exit_motion:street.arrival.custom_step(2.)
	# Inspect both kinds in a residential neighborhood. Aiming the other
	# way, or approaching in a vehicle, must not open a remote quote.
	street.position_2d=Vector2(640.,960.)
	street.stream()
	var request:int=trip.request_number
	if not await until(func():return not street.pending and street.realty.shown,"neighborhood signs"):return
	var home:Dictionary={}
	var plot:Dictionary={}
	for block in street.realty.parcels:
		if block not in street.map_blocks:continue
		for offer in street.realty.parcels[block]:
			if offer.listingId=="plot":
				if not plot or plot.shape=="single":plot=offer
			elif not home or offer.listingId=="studio":home=offer
	check(home and plot,"street includes homes and vacant parcels")
	if not home or not plot:return
	var expected:=0
	for offer:Dictionary in [plot,home]:
		var side:=-1. if fposmod(offer.point.y,40.)<20. else 1.
		street.position_2d=offer.point+Vector2(0,1.6*side)
		street.stream()
		street.yaw=PI if side>0 else 0.
		street.pitch=-.21
		street.nearest()
		check(not street.realty.target,"sign is behind player")
		street.yaw+=PI
		if not await until(func():
			street.nearest()
			return street.realty.target.get("lot")==offer.lot,"aim at "+offer.title):return
		check(street.realty.shown.size()<=9,"only nearby signs are built")
		street.interact()
		if not await market_ready():return
		var market=game.directory_view.market
		check(market.parcel.lot==offer.lot and market.parcel.shape==offer.shape and market.selected==offer.listingId,"offer matches board")
		check(not market.controls.has("parcel") and not market.controls.has("visits"),"quote tied to its physical lot")
		if offer==plot:
			await escape_menu()
			check(not game.directory_view and not street.driving and not street.frozen,"back at sign")
			continue
		await shot("local-homes")
		market.controls.rent.pressed.emit()
		await escape_menu()
		check(not market.prompt and not trip.choice,"escape closes quote only")
		var terms:Dictionary=market.state.listings.filter(func(row):return row.id==home.listingId)[0]
		expected=int(market.state.cashCents-terms.rentCents)
		market.controls.rent.pressed.emit()
		market.controls.confirm.pressed.emit()
	if not await until(func():return not game.directory_view and game.bootstrap.housing.siteId!=old,"lease signed"):return
	check(not street.driving and not street.frozen and not trip.choice,"stayed on foot")
	check(game.bootstrap.inventory.cashCents==expected and game.bootstrap.housing.tenure=="rent","lease charged once")
	if not await until(func():
		return not street.realty.parcels.values().any(func(group):return group.any(func(o):return o.lot==home.lot)),"occupied parcel removed"):return
	check(trip.request_number>request,"refreshed chunk after move")
	var new_id:String=game.bootstrap.housing.siteId
	check(old!=new_id and street.places.any(func(p):return p.mine and p.id==new_id),"new home available on GPS")
	check(street.doorstep and street.doorstep.get_instance_id()!=paper,"paper delivered to new address")
	game.enter_residence()
	if not await until(func():return game.career_view.housing_window.builder,"enter new home"):return
	var renter=game.career_view.housing_window.builder
	var old_room:int=renter.get_instance_id()
	renter.read_local("phone")
	if not await until(func():return game.directory_view and not game.directory_view.busy,"phone in new home"):return
	await choose("Homes")
	if not await until(func():
		var m=game.directory_view.market
		return m and not m.loading and m.controls.has("leave"),"current rental on phone"):return
	var rental=game.directory_view.market
	rental.controls.leave.pressed.emit()
	rental.controls.confirm.pressed.emit()
	if not await until(func():return not rental.busy and rental.state.home==null,"lease ended"):return
	await escape_menu()
	if not await until(func():
		return not is_instance_id_valid(old_room) and not game.directory_view and game.career_view.housing_window.builder,"enter family home"):return
	check(game.bootstrap.housing.tenure=="family","no stale home session after moving")

func use_item(id:String,from:Vector2,target_height:float) -> void:
	var furniture:Dictionary=room.draft.plan.objects.filter(func(item):return item.definitionId==id)[0]
	var point:Vector3=room.view.targets[furniture.id].get_center()
	room.view.motion.position=from
	var delta:=Vector2(point.x,point.z)-from*.5
	room.view.yaw=atan2(-delta.x,-delta.y)
	room.view.pitch=atan2(target_height-preload("res://scripts/local_walk.gd").EYE,delta.length())
	room.view.eye_camera()
	room.aim()
	check(room.interactions.current.get("definitionId","")==id,"line of sight to "+id)
	room.click(true)

func drag_camera(distance:Vector2) -> void:
	var panel=game.directory_view
	var center:Vector2=panel.apps.preview.get_global_rect().get_center()
	var down:=InputEventMouseButton.new()
	down.button_index=MOUSE_BUTTON_LEFT
	down.pressed=true
	down.button_mask=MOUSE_BUTTON_MASK_LEFT
	down.position=panel.phone.to_screen(center)
	down.global_position=down.position
	root.push_input(down,true)
	await process_frame
	var motion:=InputEventMouseMotion.new()
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	motion.position=panel.phone.to_screen(center+distance)
	motion.global_position=motion.position
	motion.relative=motion.position-down.position
	root.push_input(motion,true)
	await process_frame
	down.pressed=false
	down.button_mask=0
	down.position=motion.position
	down.global_position=down.position
	root.push_input(down,true)
	await process_frame

func try_camera() -> void:
	var panel=game.directory_view
	if not await until(func():return panel.phone.lift==1.,"phone at eye level"):return
	await tap("Camera")
	check(panel.apps.framing(),"live preview")
	var angle:float=room.view.yaw
	var tilt:float=room.view.pitch
	await drag_camera(Vector2(100,30))
	check(absf(room.view.yaw-angle+.26)<.01 and room.view.pitch<tilt,"drag on projected view turns both axes")
	check(not panel.apps.dragging,"camera drag released")
	await tap("2×")
	await drag_camera(Vector2(-100,-30))
	check(absf(room.view.yaw-angle+.13)<.01,"zoom halves turning speed")
	var start:Vector2=room.view.motion.position
	Input.action_press("move_up")
	await create_timer(.21).timeout
	Input.action_release("move_up")
	check(room.view.motion.position.distance_to(start)>.1,"walk with camera up")
	check(not room.looking and panel.phone.visible,"camera retains pointer")
	# Focus loss and a different app must stop WASD even if the key is held.
	panel.apps.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var stopped:Vector2=room.view.motion.position
	Input.action_press("move_right")
	await create_timer(.15).timeout
	check(room.view.motion.position==stopped,"camera suspended on focus loss")
	await tap("Groceries")
	panel.apps.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await create_timer(.15).timeout
	Input.action_release("move_right")
	check(panel.tab=="food" and room.view.motion.position==stopped,"shopping blocks movement")
	await tap("Camera")
	check(panel.apps.framing() and panel.apps.zoom==1.,"reopen camera")

func home_visit() -> void:
	var request:={"action":"enter","ownerId":game.bootstrap.character.id}
	game.api.post_json("/v1/housing/visits",request,func(ok,data,_status):
		if ok:visit=data)
	if not await until(func():return not visit.is_empty(),"front door"):return
	game.add_child(room)
	room.setup(game,visit.data,false,false,visit)
	var kitchen=room.interactions
	if not await until(func():return not kitchen.ordering,"kitchen loaded"):return
	check(kitchen.pantry.lots.size()==2,"stock at home")
	room.read_local("phone")
	await until(func():return not game.directory_view.busy,"phone from kitchen")
	await try_camera()
	if DisplayServer.get_name()!="headless":
		await create_timer(.48).timeout
		await shot("camera-preview")
		await choose("1.5")
		await choose("Take photo")
		check(game.directory_view.apps.shot!=null,"captured a photo")
		game.directory_view.apps.caption.text="Kitchen test"
		await choose("Share photo")
		check(button("Delete photo")!=null,"photo in feed")
		await shot("camera-feed")
		await choose("Delete photo")
		await choose("Confirm deletion")
		check(button("Open camera")!=null,"deleted photo")
	await choose("Close")
	await until(func():return not kitchen.ordering,"kitchen refreshed")
	check(room.looking and not room.hud.visible,"phone returns to free look")
	use_item("wardrobe",Vector2(7,2.7),1.)
	var rack=room.closet
	if not await until(func():return rack.active and not rack.pending,"wardrobe opened"):return
	check("top-1" in rack.wardrobe.slots and not "top-1" in rack.wardrobe.packed,"store purchase arrived on rack")
	await create_timer(.46).timeout
	await shot("local-closet")
	var use:=InputEventMouseButton.new()
	use.button_index=MOUSE_BUTTON_LEFT
	use.pressed=true
	room._input(use)
	if not await until(func():return rack.activity=="change","wear purchase"):return
	check(game.bootstrap.character.appearance.creator.top==1,"wearing shirt")
	await create_timer(.4).timeout
	await shot("local-changing")
	if not await until(func():return rack.activity=="","return to wardrobe"):return
	room._input(use)
	if not await until(func():return not rack.pending and rack.activity=="","take off shirt"):return
	check(game.bootstrap.character.appearance.creator.top==0,"take off at wardrobe")
	var wallet:int=game.bootstrap.character.cashCents
	var price:int=game.bootstrap.character.styleShop.resaleCents["top-1"]
	var sell:=InputEventKey.new()
	sell.keycode=KEY_X
	sell.pressed=true
	room._input(sell)
	check(rack.sale_key=="top-1" and not rack.pending,"review resale at wardrobe")
	room._input(use)
	if not await until(func():return not rack.pending,"sell at wardrobe"):return
	check(rack.active and not rack.items and game.bootstrap.character.styleShop.wardrobe.used==0,"sale freed hanger")
	check(game.bootstrap.character.cashCents==wallet+price and game.bootstrap.inventory.cashCents==wallet+price and room.draft.state.cashCents==wallet+price,"sale credited resident")
	rack.close()
	use_item("plants",Vector2(7.5,10.5),.28)
	use_item("fridge",Vector2(11,7),.9)
	check(kitchen.eggs and kitchen.herbs,"fresh ingredients")
	use_item("range",Vector2(11.5,2.58),.77)
	await until(func():return not kitchen.ordering,"cooking")
	await shot("local-omelet")
	check(kitchen.cooked.get("name")=="Herb omelet","pan ready")
	use_item("range",Vector2(11.5,2.58),.77)
	await process_frame
	use_item("table-two",Vector2(8,6.95),.67)
	await shot("local-plate")
	use_item("table-two",Vector2(8,6.95),.67)
	await until(func():return not kitchen.ordering,"ate breakfast")
	check(kitchen.pantry.earned==75 and not kitchen.meal and not kitchen.cooked,"bonus and consumed plate")
	await shot("local-finished")
	await television()
	room.free()
	for i in 8:await process_frame

func television() -> void:
	var frontage:=preload("res://scripts/home_frontage.gd").new()
	room.add_child(frontage)
	frontage.setup(room,null)
	if not await until(func():return is_instance_valid(room.interactions.district),"frontage"):return
	use_item("tv",Vector2(13.5,10.5),.98)
	var item:Dictionary=room.draft.plan.objects.filter(func(obj):return obj.definitionId=="tv")[0]
	var tv:Node3D=room.view.furnishings.get_node(item.id)
	var channel=tv.get_node_or_null("InUse/Screen")
	if not channel:
		check(false,"screen off")
		return
	check(channel.channels==["Weather","Dining","Breakfast","Reef"],"district and pantry guides")
	var nearest:=INF
	for place in frontage.street.places:
		if place.kind=="restaurant":nearest=minf(nearest,channel.offset(place).length())
	check(channel.center==Vector2(frontage.origin.x,frontage.origin.z),"guide centered on home")
	check(is_equal_approx(channel.offset(channel.spots[0]).length(),nearest),"nearest real restaurant first")
	var wheel:=InputEventMouseButton.new()
	wheel.pressed=true
	wheel.button_index=MOUSE_BUTTON_WHEEL_UP
	for i in channel.channels.size():
		check(channel.station==i,"channel "+str(i))
		await shot("local-"+channel.channels[i].to_lower())
		if channel.channels[i]=="Breakfast":
			for n in 3:
				channel._process(6.)
				await shot("local-dish"+str(n))
		room._input(wheel)
	check(channel.station==0,"channel rotation")
	use_item("sofa",Vector2(15.,10.5),.96)
	check(room.interactions.seated!="","sit on sofa")
	var delta:Vector3=channel.global_position-room.view.lens.global_position
	room.view.yaw=atan2(-delta.x,-delta.z)
	room.view.pitch=asin(delta.normalized().y)
	room.view.eye_camera()
	room.aim()
	check(room.action_hint.contains("channel"),"seated remote available")
	wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
	room._input(wheel)
	check(channel.station==3,"seated remote changes channel")
	await shot("local-sofa")
	room.click(true)
	check(not room.interactions.seated,"stood up")
	room.view.yaw=0.
	room.view.eye_camera()
	for i in 10:channel._process(.3)
	check(not channel.feed and not channel.visible,"inactive TV released renderer")
	use_item("tv",Vector2(13.5,10.5),.98)
	check(not tv.has_node("InUse"),"TV switched off")

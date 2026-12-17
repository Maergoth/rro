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
	var vacancy:Dictionary={}
	for house in panel.listings:
		if house.name=="Lantern Cafe":vacancy=house
	check(not vacancy.is_empty(),"hiring notice")
	var balance:int=game.bootstrap.inventory.cashCents
	balance-=int(panel.supplies.device)
	await choose("Buy cellphone")
	check(panel.supplies.phone and game.bootstrap.character.phone,"phone activated")
	check(not button("Buy cellphone") and balance==game.bootstrap.inventory.cashCents,"no duplicate charge")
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
	check(game.directory_view.supplies.phone and game.directory_view.supplies.lots.size()==2,"phone shares pantry")
	await shot("local-phone")
	await choose("Clothes & gear")
	if not await until(func():return is_instance_valid(game.current_editor) and is_instance_valid(game.current_editor.guide.loadout),"studio on phone"):
		quit(1)
		return
	var gear=game.current_editor.guide.loadout
	check(game.current_editor.guide.back_to_title.text.contains("Close"),"contextual exit")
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
	await open("desk")
	check(game.directory_view.supplies.cash==balance,"desk matches phone")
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
	game.free()
	for i in 12:await process_frame
	print("Local directory checks ",errors)
	quit(1 if errors else 0)

func use_item(id:String,from:Vector2,target_height:float) -> void:
	var furniture:Dictionary=room.draft.plan.objects.filter(func(item):return item.definitionId==id)[0]
	var point:Vector3=room.view.targets[furniture.id].get_center()
	room.view.motion.position=from
	var delta:=Vector2(point.x,point.z)-from*.5
	room.view.yaw=atan2(-delta.x,-delta.y)
	room.view.pitch=atan2(target_height-1.31,delta.length())
	room.view.eye_camera()
	room.aim()
	check(room.interactions.current.get("definitionId","")==id,"line of sight to "+id)
	room.click(true)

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
	await choose("Close")
	await until(func():return not kitchen.ordering,"kitchen refreshed")
	check(room.looking and not room.hud.visible,"phone returns to free look")
	use_item("wardrobe",Vector2(7,2.7),1.)
	var rack=room.closet
	if not await until(func():return rack.active and not rack.pending,"wardrobe opened"):return
	check("top-1" in rack.items,"store purchase arrived on rack")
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

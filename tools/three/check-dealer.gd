extends "check-car-cabin.gd"
## Run with a staged catalog. This test never touches a real garage.
const Lot=preload("res://scripts/dealer_lot.gd")
const Menu=preload("res://scripts/dealer_menu.gd")

func inventory(d,rotation:=0) -> Dictionary:
	d.load_stock()
	var offers:=[]
	for i:int in d.stock.size():
		var j:=(i+rotation)%6
		var v:Dictionary=d.stock[i].variants[j]
		offers.append({"sku":v.key,"paintSeed":1+i+17*rotation,"priceCents":v.priceCents-11,"monthlyCents":v.stats.monthlyCents-2,
			"maxMph":v.stats.maxMph,"xpPercent":v.stats.xpPercent+1,
			"rarity":["Standard","Standard","Rare","Rare","Epic","Legendary"][j],
			"perk":"+1% commute XP · 5% less upkeep" if j>1 else ""})
	return {"cash":100000000,"items":[],"offers":offers,"revision":4199+rotation,
		"refreshAt":int(Time.get_unix_time_from_system()*1000.)+9321000}

func own(sku:String,active:=true) -> Dictionary:
	return {"sku":sku,"paintSeed":44,"baseCents":2500,"paymentCents":61000,"payoffCents":610000,
		"tradeCents":-120010,"monthlyCents":64250,"wearCents":750,"damage":30,
		"bay":"personal" if active else null,"repairCents":11355,"xpPercent":12,"maxMph":75,"rarity":"Rare"}

func verify_offer(d,i:int) -> void:
	var v:Dictionary=d.offer(i)
	var terms:Dictionary=d.offers[v.key]
	var names:=[]
	for label:Label in d.sheet.table.find_children("*","Label",true,false):
		names.append(label.text)
		if "Rainbow Sheen" in label.text or "Matte" in label.text:
			var font:=label.get_theme_font("font")
			var width:=font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
			check(width<=label.size.x,"Full finish label fits "+label.text)
	check(d.stock[i].name in names and Menu.UI.money(terms.priceCents) in names,"Model and price agree with quote "+v.key)
	check(names.has(Menu.Coach.color_name(terms.paintSeed)+"  ·  "+d.catalog[v.key].finish),"Color and finish agree with quote "+v.key)
	var expected:="Rainbow Sheen" if i==11 else "Matte" if i==10 else "Satin" if i==0 else ""
	if expected:
		check(names.any(func(t):return t.ends_with("·  "+expected)),"Inspection finish "+v.key)
	if i==0:check(terms.priceCents<50000 and "25 yr" in names,"Entry Pip price in cents and age")

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var shop:={"id":"car-shop-3","kind":"dealer","name":"Car shop · Northeast Motors","branchName":"Northeast Motors","accessible":true,
		"x":220,"z":250,"facing":-1,"mine":false}
	var data:=fixture(14.)
	var original:=shop.merged({"id":"car-shop","branchName":"Motor Row","x":820,"z":810},true)
	data.places.append(original)
	data.places.append(shop)
	data.destination=shop
	data.vehicle="bike"
	data.automatic=true
	var b:=make(data)
	var d=b.dealer
	var calls:=[]
	var quote:=inventory(d)
	b.garage_request.connect(func(body):
		calls.append(body)
		if body.action=="view":d.received(true,quote.duplicate(true),body)
	)
	b.enter.connect(func(place):
		if place.id==shop.id:d.arrive(place)
	)
	play_route(b,true)
	var display_ms:=[]
	var deadline:=Time.get_ticks_msec()+5000
	while d.lot().built.size()<12 and Time.get_ticks_msec()<deadline:
		var start:=Time.get_ticks_usec()
		var before:int=d.lot().built.size()
		d.stream()
		if d.lot().built.size()>before:display_ms.append((Time.get_ticks_usec()-start)*.001)
		await process_frame
	print("Display main thread work in ms ",display_ms)
	check(d.at_shop() and d.menu_open() and not b.driving,"Arriving opens directory on the lot sidewalk")
	check(d.lot().built.size()==12 and d.stock.size()==12,"All display bays prepared")
	check(not d.sheet.buttons.has("buy"),"No remote purchase from directory")
	await shot("shop-directory")
	var old_spot:Dictionary=b.parking.duplicate()
	var bike=b.car
	var entrance:Vector2=d.entrance
	var sidewalk:=b.position_2d
	var trims:={}
	b.focused=true
	d.sheet.buttons.bay11.pressed.emit()
	d.sheet.buttons.locate.pressed.emit()
	check(d.target==11 and not d.menu_open(),"Find bay B6 on foot")
	d.sit()
	check(not d.seated,"Need to walk to the car")
	for i in 12:
		var p:=entrance+Lot.location(i)
		b.position_2d=sidewalk
		d.chosen=i
		d.locate()
		var spot:=p-Vector2(3.46*Lot.side(i),0.)
		for n in 400:
			if b.position_2d.distance_to(spot)<.09:break
			b.walk(Vector2.UP,.02)
		check(b.position_2d.distance_to(spot)<.1,"Unobstructed walk to "+Lot.number(i))
		d.face(p,-.14)
		check(b.walkable(b.position_2d) and not b.walkable(p),"Clear aisle and solid display "+Lot.number(i))
		check(d.near()==i,"Target "+Lot.number(i))
		press(b,KEY_E)
		check(d.sheet.inspecting and d.chosen==i and not is_instance_valid(d.marker),"Inspect "+Lot.number(i))
		verify_offer(d,i)
		var j:=i%6
		var offer:Dictionary=d.offer(i)
		trims[offer.key]=true
		var body:Node3D=d.lot().bodies[i]
		check(not d.sheet.buttons.has("trim0") and offer.key==quote.offers[i].sku,"Limited selection")
		check(body.get_meta("paint_seed",0)==quote.offers[i].paintSeed,"Lot paint "+offer.key)
		check(body.has_node("V"+str(j)) and body.visible and d.lot().built[i]==j,"Show "+offer.key)
		check(d.lot().bounds[i].size==Vector2(offer.size[0],offer.size[1]),"Dimensions "+offer.key)
		check(d.within_reach(i) and b.walkable(b.position_2d),"Safe to approach "+offer.key)
		if i==11:await shot("shop-touring")
		press(b,KEY_ESCAPE)
		check(not b.frozen and not d.menu_open(),"Back to walking")
		await process_frame
	check(trims.size()==12,"Unique SKUs in stock")
	check(calls.size()==1,"Browsing reuses the garage quote")
	press(b,KEY_E)
	var original_speed:int=b.max_mph
	d.sheet.buttons.seat.pressed.emit()
	check(b.exterior_model.get_meta("paint_seed",0)==quote.offers[11].paintSeed,"Test drive matches the lot")
	check(b.max_mph==quote.offers[11].maxMph,"Preview speed")
	check(d.seated and not b.bicycle and b.hud.car_icon.visible,"Preview from bike")
	check(not d.lot().bodies[d.chosen].visible and not b.exterior_model.visible and b.cockpit.visible,"Only one interior in preview")
	b.energy.consume(100.)
	check(not b.energy.owned and b.energy.meters==0.,"A dealership preview never consumes personal fuel")
	press(b,KEY_E)
	b.update_camera(.55)
	b.drive(Vector2.LEFT,.01)
	check(b.exit_motion!=null and not b.veil.visible,"Walk out of a stationary preview")
	if b.arrival:b.arrival.custom_step(2.)
	check(not d.seated and d.sheet.inspecting and b.car==bike,"Stepping out returns to the same bay")
	d.sheet.buttons.test.pressed.emit()
	for key in [KEY_G,KEY_SPACE,KEY_F]:press(b,key)
	check(d.testing and b.driving and not b.automatic and not b.arrival,"Demo cannot park, skip or auto-drive")
	var far:=Vector2(808,806)
	b.position_2d=far
	b.stream()
	b.update_chunks({"chunks":[]})
	check(d.shop.id==shop.id,"Another shop cannot take over an active test drive")
	check(not d.lot() and not b.map_blocks.has(d.block),"Long drive unloads the dealership")
	press(b,KEY_ESCAPE)
	check(d.menu_open() and d.sheet.inspecting and d.near()==11 and d.lot().built[11]==5,"Back to chosen display and trim after unloading")
	check(b.parking==old_spot and b.car==bike and b.bicycle and b.hud.bike_icon.visible,"Restore owned bicycle")
	check(b.max_mph==original_speed,"Restore original speed")
	check(b.energy.kind=="none","Restore bicycle after test drive")
	check(events.count("street")==1 and not events.has("skip") and calls.size()==1,"Test never saves demo parking or sends purchases")
	d.sheet.buttons.buy.pressed.emit()
	d.sheet.buttons.confirm.pressed.emit()
	d.sheet.buttons.confirm.pressed.emit()
	press(b,KEY_ESCAPE)
	check(calls.size()==2 and d.pending=="buy" and d.menu_open(),"One pending transaction")
	check(calls.back().pickupShop==shop.id,"Checkout uses the branch where the car was inspected")
	check(calls.back().revision==quote.revision and calls.back().priceCents==quote.offers[11].priceCents and calls.back().financing=="cash","Exact cash quote")
	d.received(false,{"error":{"message":"Price changed"}},calls.back())
	check(d.sheet.buttons.has("retry") and not d.sheet.confirming and b.car==bike,"Rejected purchase preserves the old vehicle")
	var sku:String=d.stock[1].variants[2].key
	quote.items=[own(sku,false)]
	for i in 6:quote.items.append(own(d.stock[i+2].variants[(i+3)%6].key,false))
	d.sheet.buttons.retry.pressed.emit()
	press(b,KEY_ESCAPE)
	press(b,KEY_TAB)
	check(d.menu_open() and not d.sheet.inspecting,"Tab opens the plan from the aisle")
	d.sheet.buttons.garage.pressed.emit()
	d.sheet.buttons.next.pressed.emit()
	check(d.sheet.selected==quote.items[6].sku,"Owned car outside current stock")
	d.sheet.buttons.prev.pressed.emit()
	d.sheet.buttons.car0.pressed.emit()
	d.sheet.buttons.collect.pressed.emit()
	d.sheet.buttons.confirm.pressed.emit()
	check(calls.back().action=="select" and calls.back().sku==sku,"Collect owned trim")
	var spot:={"kind":"street","x":entrance.x+6,"z":entrance.y+2.8,"yaw":-PI*.5}
	quote.items[0].bay="personal"
	d.received(true,quote.merged({"pickup":spot},true),calls.back())
	check(b.exterior_model.get_meta("paint_seed",0)==44,"Collect paint from garage")
	check(b.vehicle_id==sku and b.max_mph==75,"Current ride and speed")
	press(b,KEY_TAB)
	d.sheet.buttons.garage.pressed.emit()
	await shot("shop-service")
	d.sheet.buttons.repair.pressed.emit()
	d.sheet.buttons.confirm.pressed.emit()
	check(calls.back().action=="repair" and calls.back().repairCents==11355,"Repair quote")
	quote.items[0].merge({"wearCents":0,"damage":0,"repairCents":0,"monthlyCents":63500},true)
	d.received(true,quote.duplicate(true),calls.back())
	check(d.sheet.garage and not d.sheet.buttons.has("repair") and b.vehicle_id==sku,"Repaired without changing cars")
	press(b,KEY_ESCAPE)
	press(b,KEY_ESCAPE)
	d.face(entrance+Lot.location(11),-.14)
	press(b,KEY_E)
	d.sheet.buttons.buy.pressed.emit()
	d.sheet.buttons.loan.pressed.emit()
	d.sheet.buttons.trade.pressed.emit()
	await shot("shop-loan")
	var p:=Menu.payments(101007,-109,true)
	check(p.net==101116 and p.due==10112 and p.payment==4096,"Loan rounding with negative equity")
	d.sheet.buttons.confirm.pressed.emit()
	check(calls.back().financing=="loan" and calls.back().tradeSku==sku and calls.back().tradeCents==-120010,"Trade with payoff")
	check(calls.back().monthlyCents==quote.offers[11].monthlyCents,"Send quoted upkeep")
	quote.items[0]=own(quote.offers[11].sku)
	quote.items[0].paintSeed=quote.offers[11].paintSeed
	d.received(true,quote.merged({"pickup":spot},true),calls.back())
	check(b.vehicle_id==quote.offers[11].sku and not d.menu_open(),"Purchased car")
	var purchased:ShaderMaterial=b.exterior_model.get_child(0).get_child(0).get_active_material(0)
	check(purchased.get_shader_parameter("rainbow"),"Collected the inspected Zenith finish")
	check(b.exterior_model.get_meta("paint_seed",0)==12,"Pickup uses actual offer paint")
	d.show_car(11)
	quote.offers=quote.offers.duplicate(true)
	quote.offers[11].paintSeed=1
	var player_pos:=b.position_2d
	check(d.apply_stock(quote.duplicate(true)) and not d.lot().built.has(11),"New paint on the same trim invalidates the display")
	d.show_car(11)
	check(b.position_2d==player_pos and d.lot().bodies[11].get_meta("paint_seed",0)==1,"Same trim repainted without moving player")
	var original_paint:=Menu.Coach.color(12).srgb_to_linear()
	check(b.exterior_model.get_meta("paint_seed",0)==12 and purchased.get_shader_parameter("body_rgb")==Vector3(original_paint.r,original_paint.g,original_paint.b),"No repaint on owned car")
	quote.merge(inventory(d,1),true)
	d.stock_due=Time.get_ticks_msec()
	d.stream()
	check(d.offer(11).key==quote.offers[11].sku and not d.lot().built.has(11),"Stock refresh")
	check(purchased.get_shader_parameter("rainbow") and d.catalog[b.vehicle_id].finish=="Rainbow Sheen","Garage finish survives refresh")
	press(b,KEY_TAB)
	press(b,KEY_ESCAPE)
	b.position_2d=entrance-Vector2(1.,5.)
	press(b,KEY_TAB)
	check(not d.menu_open(),"No shop UI across the road")
	b.position_2d=Street.door(original)
	b.stream()
	check(d.shop.id==original.id and d.branch_name()=="Motor Row" and not d.lot(),"Select the nearest dealership without loading it remotely")
	b.update_chunks({"chunks":[{"x":5,"z":5,"buildings":[]}]})
	b.build_more(5)
	check(d.at_shop() and d.lot().origin==Vector2(820,800),"Second shop uses its own streamed display and entrance")
	check(not d.parked_here(),"A car at another shop is unavailable for repairs")
	press(b,KEY_TAB)
	check(d.menu_open(),"Walk-in directory at another dealership")
	press(b,KEY_ESCAPE)
	b.free()
	await process_frame
	print("Dealership checks ",trims.size()," variants, errors ",errors)
	quit(1 if errors else 0)

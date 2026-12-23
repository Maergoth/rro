extends RefCounted
const Bindings=preload("res://scripts/control_bindings.gd")
## Street-local inventory and test drives. The player's parked scene stays
## where it is. Only a successful garage transaction ever changes its keys.
const Coach=preload("res://runtime3d/coach_finish.gd")
const Lot=preload("res://scripts/dealer_lot.gd")
const Menu=preload("res://scripts/dealer_menu.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
const VEHICLE_FIELDS=["car","cockpit","lamps","driver","building_cabin","exterior_model",
	"bicycle","car_width","car_length","vehicle_recipe","vehicle_sku","base_price","catalog_price",
	"parking","position_2d","yaw","pitch","orbit","destination","free_roam","max_mph"]
var street
var shop:Dictionary
var block:Vector2i
var stock:Array=[]
var trims:=PackedInt32Array()
var sheet:Menu
var ledger:Dictionary={}
var quoted_at:=0
var pending:=""
var error:=""
var chosen:=0
var target:=-1
var seated:=false
var testing:=false
var original:Dictionary={}
var cached_blocks:Dictionary={}
var entrance:Vector2
var marker:Label3D
var send:Callable
var first_visit:=false
var offers:Dictionary={}
var catalog:Dictionary={}
var stock_due:=0

# The six quoted cars stay in row A. Row B is a test-drive preview.
func welcome(choices:Array,cash:int) -> void:
	first_visit=true
	load_stock()
	ledger={"cash":cash,"items":[]}
	for row in choices:
		var i:=offers.size()
		var at:=stock.find_custom(func(item):return item.variants.any(func(v):return v.key==row.sku))
		if at<0:continue
		var model:Dictionary=stock.pop_at(at)
		stock.insert(i,model)
		trims[i]=model.variants.find_custom(func(v):return v.key==row.sku)
		offer(i).priceCents=row.priceCents
		offers[row.sku]=row

func _init(view,place:Dictionary,request_garage:Callable) -> void:
	street=view
	send=request_garage
	select_shop(place)

# Offers are shared across the district. Only the current, streamed lot
# needs displays. A test drive must always return to its original bay.
func select_shop(place:Dictionary) -> void:
	if shop==place or first_visit or seated or menu_open() or committing():return
	if target>=0:guide(-1)
	shop=place
	entrance=Vector2(shop.x,shop.z-10.)
	block=Vector2i((entrance/40.).floor())

func branch_name() -> String:
	return shop.get("branchName","Motor Row")

func lot() -> Lot:
	if not street.batches.has(block):return null
	return street.batches[block].dealer_lot

func load_stock() -> void:
	if stock:return
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime3d/data/vehicles.bin"))
	for item in data.items:
		if item.get("bay")=="personal":stock.append(item)
	stock.sort_custom(func(a,b):return a.variants[0].priceCents<b.variants[0].priceCents)
	trims.resize(stock.size())
	for model in stock:
		for v in model.variants:catalog[v.key]={"name":model.name,"variant":v,"finish":Coach.for_car(v.key).name}

static func money(cents:int) -> String:
	return Lot.UI.money(cents)

func offer(i:int) -> Dictionary:
	return stock[i].variants[trims[i]]

func display_seed(i:int) -> int:
	var key:String=offer(i).key
	if offers.has(key):return int(offers[key].get("paintSeed",0))
	# The back row of the starter lot is only there for test drives.
	if first_visit and offers:return 1+posmod(hash([int(offers.values()[0].get("paintSeed",0)),key]),65535)
	return 0

func owned(key:String) -> Dictionary:
	for item in ledger.get("items",[]):
		if item.sku==key:return item
	return {}

func current_car() -> Dictionary:
	for item in ledger.get("items",[]):
		if item.bay and item.sku==street.vehicle_id:return item
	return {}

func parked_here() -> bool:
	return not street.parking.is_empty() and street.point(street.parking).distance_to(entrance+Vector2(6.,2.8))<=36.

func committing() -> bool:
	return pending!="" and pending!="view"

func at_shop() -> bool:
	var yard:=lot()
	return not street.driving and yard!=null and yard.contains(street.position_2d)

func service_driver() -> bool:
	return street.driving and not street.bicycle and not first_visit and not seated and not street.arrival \
		and not street.automatic and not street.recovering and not (street.ride and street.ride.rider) \
		and street.vehicle_id and street.vehicle_sku==street.vehicle_id

func at_lift() -> bool:
	var yard:=lot()
	return yard!=null and yard.in_bay(street.position_2d,street.yaw) and service_driver() and absf(street.speed)<=.05

func open_service() -> bool:
	if not at_lift() or street.doors_open() or menu_open():return false
	street.speed=0.
	error=""
	# A recent collision, tow or bill can change both totals independently
	# of the six-hour offer rotation. Refresh once on entering the work order.
	if not pending:request("view")
	open_sheet(false,true)
	return true

func near() -> int:
	if not at_shop():return -1
	return lot().reach(street.position_2d,street.forward(street.yaw))

func within_reach(i:int) -> bool:
	if not at_shop():return false
	var box:Rect2=lot().bounds[i]
	var p:Vector2=street.position_2d
	return p.distance_to(p.clamp(box.position,box.end))<=2.5

func menu_open() -> bool:
	return is_instance_valid(sheet)

func stream() -> void:
	if menu_open() and not lot() and street.map_blocks.has(block):street.build_more(1)
	var yard:=lot()
	var p:Vector2=street.position_2d
	if p.distance_squared_to(entrance+Vector2(0.,20.))>81.*81.:
		if target>=0:guide(-1)
		return
	if not yard:return
	load_stock()
	# Only a live, nearby street requests stock. A sale or the six-hour
	# rotation can invalidate a quote. No requests per render tick.
	if not first_visit:
		if not pending and not seated and not menu_open() and Time.get_ticks_msec()>=stock_due and street.garage_request.has_connections():
			request("view")
		if not offers:return
	# Discard work that lost a race with a stock change or an inspection.
	if yard.task>=0:
		var ready:=yard.ready_bay()
		if ready<0:return
		if not yard.built.has(ready) and yard.pending_trim==trims[ready]:show_car(ready)
		yard.parsed=null
	if yard.built.size()<stock.size():
		var next:=-1
		var best:=INF
		for i in stock.size():
			if yard.built.has(i):continue
			var dist:=p.distance_squared_to(entrance+Lot.location(i))
			if i==target:dist=-1.
			if dist<best:
				best=dist
				next=i
		if next>=0:yard.prepare(next,stock[next],trims[next])
	if target>=0 and not seated and not is_instance_valid(marker):guide(target)

func show_car(i:int) -> void:
	var yard:=lot()
	if not yard:return
	var started:=Time.get_ticks_usec()
	yard.display(street.vehicle_renderer,stock[i],trims[i],i,street.paint.get_shader_parameter("day"),display_seed(i))
	yard.bodies[i].visible=not seated or i!=chosen
	var v:=offer(i)
	var listing:Dictionary=offers.get(v.key,{})
	var terms:=money(listing.priceCents) if listing else "Preview"
	var rarity:String=listing.get("rarity","Standard")
	yard.tags[i].modulate=Menu.RARITIES.get(rarity,Color(Lot.MILK))
	yard.tags[i].text=stock[i].name.split(" - ")[-1]+"\n"+terms
	Hitches.street_event(street,&"show_car",started)

func apply_stock(result:Dictionary) -> bool:
	load_stock()
	var quotes:={}
	for item in result.get("offers",[]):quotes[item.sku]=item
	var lineup:=PackedInt32Array()
	for i in stock.size():
		var trim:int=stock[i].variants.find_custom(func(v):return quotes.has(v.key))
		if trim<0:return false
		lineup.append(trim)
	# Match the displayed bodies, collision and boards to the accepted quote.
	# Keep the player just outside a wider replacement after a rotation.
	var yard:=lot()
	if yard:
		for i in lineup.size():
			if trims[i]==lineup[i] and offers:
				# A new shipment can repeat the trim with a different color.
				# Keep the same collision bounds and player position.
				if display_seed(i)!=int(quotes[offer(i).key].get("paintSeed",0)):
					yard.built.erase(i)
					if yard.bodies.has(i):yard.bodies[i].hide()
					yard.tags[i].text=""
				continue
			var variant:Dictionary=stock[i].variants[lineup[i]]
			var size:=Vector2(variant.size[0],variant.size[1])
			var box:=Rect2(entrance+Lot.location(i)-size*.5,size)
			var p:Vector2=street.position_2d
			if box.grow(street.WALK_RADIUS).has_point(p) and not street.driving:
				var gap:=box.grow(street.WALK_RADIUS+.025)
				var choices:=[Vector2(gap.position.x,p.y),Vector2(gap.end.x,p.y),Vector2(p.x,gap.position.y),Vector2(p.x,gap.end.y)]
				choices.sort_custom(func(a,b):return p.distance_squared_to(a)<p.distance_squared_to(b))
				for point in choices:
					if street.walkable(point):
						street.position_2d=point
						break
			yard.bounds[i]=box
			yard.built.erase(i)
			if yard.bodies.has(i):yard.bodies[i].hide()
			yard.tags[i].text=""
	trims=lineup
	offers=quotes
	quoted_at=Time.get_ticks_msec()
	stock_due=quoted_at+maxi(1000,int(result.refreshAt)-roundi(Time.get_unix_time_from_system()*1000.))
	ledger=result
	if menu_open() and sheet.inspecting:show_car(chosen)
	return true

func guide(i:int) -> void:
	if is_instance_valid(marker):marker.free()
	target=i
	if i<0 or not lot():return
	var bay:=Lot.location(i)+Vector2(-Lot.side(i)*1.24,0.)
	marker=Lot.label_3d(lot(),Vector3(entrance.x+bay.x,2.12,entrance.y+bay.y),0.,"▼","c4fc60",.46,.47)
	marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED

func locate() -> void:
	guide(chosen)
	close()
	# Aim down the aisle so the shortest walk won't hit an earlier car.
	face(entrance+Lot.location(chosen)-Vector2(3.46*Lot.side(chosen),0.),-.09)

func face(p:Vector2,pitch:float) -> void:
	street.yaw=-Vector2.UP.angle_to(p-street.position_2d)
	street.pitch=pitch
	street.update_camera()
	street.hud.refresh(1.)

func arrive(place:Dictionary={}) -> void:
	if place:select_shop(place)
	street.manual()
	# The driver's door can open on the traffic side of the car. Finish
	# automatic arrivals on the dealership sidewalk before browsing.
	var sidewalk:Vector2=street.door(shop)
	if not at_shop() and sidewalk.distance_to(street.position_2d)<8. and (not lot() or street.walkable(sidewalk)):
		street.position_2d=sidewalk
	street.frozen=false
	street.free_roam=true
	street.destination={}
	street.hud.close_map()
	street.nearest()
	face(entrance+Vector2(0.,20.),-.065)
	browse()

func browse(i:=-1) -> void:
	if first_visit and not offers:return
	if seated or street.driving or menu_open():return
	load_stock()
	if i>=0:
		chosen=i
		guide(-1)
		if first_visit or offers:show_car(i)
	elif target>=0:chosen=target
	error=""
	open_sheet(i>=0,false)
	# Only checkout spends money. Browsing several bays uses the same quote.
	if not first_visit and not pending and (not ledger or Time.get_ticks_msec()-quoted_at>30000 or Time.get_ticks_msec()>=stock_due):request("view")

func open_sheet(inspect:bool,drive_in:bool) -> void:
	street.frozen=true
	street.release()
	street.hud.card.hide()
	sheet=Menu.new()
	street.add_child(sheet)
	sheet.setup(self,inspect,drive_in)

func close() -> void:
	if committing():return
	if menu_open():
		sheet.hide()
		sheet.queue_free()
		sheet=null
	street.frozen=false
	street.hud.card.show()
	street.update_camera()
	street.capture()
	street.hud.refresh(1.)

func request(action:String) -> void:
	if pending:return
	var body:={"action":action}
	if action=="bike":
		if not first_visit or not offers or not menu_open() or not sheet.bike_choice:return
	elif action=="service":
		if not menu_open() or not sheet.drive_in or not at_lift():return
		var current:=current_car()
		if not current or not current.damage or not current.has("repairAt") or ledger.cash<current.repairCents:return
		body.merge({"pickupRegion":street.region,"pickupShop":shop.id,"sku":current.sku,
			"repairCents":current.repairCents,"repairAt":current.repairAt})
	elif action!="view":
		if not menu_open() or not sheet.confirming or not at_shop():return
		body.pickupRegion=street.region
		body.pickupShop=shop.id
		if action=="buy":
			var key:String=offer(chosen).key
			if not within_reach(chosen) or not offers.has(key):return
			var quote:Dictionary=offers[key]
			body.merge({"sku":key,"priceCents":quote.priceCents,"monthlyCents":quote.monthlyCents})
			body.financing="loan" if sheet.loan else "cash"
			if not first_visit:
				body.revision=ledger.revision
				if sheet.trade:
					var old:=current_car()
					if not old or not parked_here():return
					body.tradeSku=old.sku
					body.tradeCents=old.tradeCents
		elif action in ["repair","select"] and not first_visit:
			var vehicle:=owned(sheet.selected)
			if not vehicle:return
			body.sku=vehicle.sku
			if action=="repair":
				if not vehicle.bay or not parked_here():return
				body.repairCents=vehicle.repairCents
		else:return
	pending=action
	error=""
	if menu_open():sheet.redraw()
	send.call(body)

func received(ok:bool,result:Dictionary,body:Dictionary) -> void:
	pending=""
	if not ok or not apply_stock(result):
		error=result.get("error",{}).get("message","Couldn’t update the lot. Refresh the quote.")
		ledger={}
		stock_due=Time.get_ticks_msec()+30000
		if menu_open():sheet.reset()
	elif body.action in ["buy","select"]:
		collect(body.sku,result.pickup)
		street.max_mph=int(owned(body.sku).maxMph)
		return
	elif body.action in ["repair","service"]:
		var current:=current_car()
		if current and current.sku==body.sku:Lot.Art.damage(street.exterior_model,int(current.damage))
		if body.action=="service":
			close()
			street.hud.tell("Repaired   ·   "+money(body.repairCents)+" paid   ·   0% damage")
			return
		if menu_open():
			sheet.reset()
			sheet.garage=true
			sheet.selected=body.sku
			sheet.note="Repaired   ·   Upkeep reset"
	if menu_open():sheet.redraw()

func collect(key:String,slot:Dictionary) -> void:
	close()
	guide(-1)
	release_car()
	street.vehicle_id=key
	street.parking=slot
	var car:Dictionary=offers.get(key,{}) if first_visit else owned(key)
	street.spawn_vehicle(key,street.character_style,null,int(car.get("paintSeed",0)))
	Lot.Art.damage(street.exterior_model,int(car.get("damage",0)))
	street.destination={}
	street.nearest()
	face(street.point(slot),-.09)
	street.hud.tell("Pick up your bike at the front curb" if key=="bike" else "Keys collected   ·   Parked at the front curb")

func release_car() -> void:
	# The dashboard button may still be handling this click.
	for node in [street.lamps,street.car]:
		if node:
			node.hide()
			node.queue_free()
	street.lamps=null
	street.car=null
	street.cockpit=null
	street.driver=null
	street.building_cabin=false

func sit(drive_now:=false) -> void:
	if seated or not within_reach(chosen) or pending:return
	close()
	guide(-1)
	street.manual()
	for field in VEHICLE_FIELDS:original[field]=street.get(field)
	street.lamps=null
	street.driver=null
	street.building_cabin=false
	seated=true
	street.free_roam=false
	street.destination=shop
	street.nearby={}
	street.garage={}
	var p:=entrance+Lot.location(chosen)
	street.parking={"kind":"display","x":p.x,"z":p.y,"yaw":Lot.angle(chosen)}
	if lot().bodies.has(chosen):lot().bodies[chosen].hide()
	street.spawn_vehicle(offer(chosen).key,street.character_style,null,display_seed(chosen))
	street.max_mph=int(offers.get(offer(chosen).key,{}).get("maxMph",street.max_mph))
	street.board(true)
	street.pitch=-.37
	street.orbit=-.12
	if drive_now:launch()
	else:
		street.cockpit.cabin_view.move_door(0,.96)
		street.update_camera()
	street.hud.refresh(1.)

func launch() -> void:
	if not seated or testing or not street.safe_departure():return
	# Pick a westbound gap on the same block, with braking space at both
	# bumpers. A paused preview stays in the bay if the lane is full.
	var start:=Vector2.INF
	for offset in [8.,5.,11.,2.,-1.,-4.,-7.,-10.,-13.]:
		var candidate:=entrance+Vector2(offset,-street.Route.LANE)
		if street.contacts.contact(street,candidate,PI*.5,true):continue
		if street.contacts.contact(street,candidate+Vector2.LEFT*1.8,PI*.5,true):continue
		if street.contacts.contact(street,candidate+Vector2.RIGHT*1.8,PI*.5,true):continue
		start=candidate
		break
	if not start.is_finite():
		street.hud.tell("Wait for a gap in traffic")
		return
	cached_blocks=street.map_blocks.duplicate()
	testing=true
	street.camera_cut()
	street.position_2d=start
	street.yaw=PI*.5
	street.orbit=0.
	street.pitch=-.14
	street.car.position=Vector3(street.position_2d.x,0.,street.position_2d.y)
	street.car.rotation.y=street.yaw
	street.update_camera()
	street.hud.refresh(1.)

func finish() -> void:
	if not seated or street.exit_motion:return
	street.hud.close_map()
	street.driving=false
	street.speed=0.
	street.steering=0.
	if not testing:
		# Stay in the same display bay while stepping out of a preview.
		# Only the explicit return from a remote test drive changes streets.
		street.position_2d=original.position_2d
		street.yaw=-Vector2.UP.angle_to(entrance+Lot.location(chosen)-street.position_2d)
		street.pitch=-.16
		street.play_exit(preload("res://scripts/car_exit.gd").new(street))
		street.arrival.tween_callback(return_to_bay)
		return
	street.camera_cut()
	return_to_bay()

func return_to_bay() -> void:
	seated=false
	release_car()
	for field in VEHICLE_FIELDS:street.set(field,original[field])
	original.clear()
	if testing:
		testing=false
		street.map_blocks=cached_blocks
		cached_blocks={}
		street.stream()
		if not lot():street.build_more(4)
	if lot():show_car(chosen)
	street.nearest()
	face(entrance+Lot.location(chosen),-.16)
	browse(chosen)

func interact() -> bool:
	if seated:
		finish()
		return true
	if street.driving:return false
	if first_visit:
		if not offers:return false
		if street.can_board():
			browse()
			sheet.bike()
			return true
	var i:=near()
	if i<0:return false
	browse(i)
	return true

func handle(event:InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo:return false
	if menu_open():
		if event.keycode in [KEY_ESCAPE,KEY_TAB]:
			sheet.back()
			return true
		return false
	if street.frozen or street.choosing or street.arrival:return false
	if first_visit and not seated:
		if not offers:return Bindings.code(event) in [KEY_TAB,KEY_M]
		if Bindings.code(event) in [KEY_B,KEY_TAB,KEY_M]:
			browse()
			if Bindings.code(event)==KEY_B:sheet.bike()
			return true
	if seated:
		if street.hud.map_open:
			if Bindings.code(event) in [KEY_ESCAPE,KEY_M]:street.hud.close_map()
			return Bindings.code(event) in [KEY_ESCAPE,KEY_M,KEY_SPACE,KEY_G,KEY_F,KEY_T]
		match Bindings.code(event):
			KEY_ESCAPE:finish()
			KEY_E:street.interact()
			KEY_T:launch()
			KEY_G,KEY_SPACE,KEY_F:pass
			_:return false
		return true
	if event.keycode==KEY_TAB and at_shop() and not street.hud.map_open:
		browse()
		return true
	return false

func update_hud(hud) -> void:
	if seated:
		hud.header.text=stock[chosen].name
		hud.caption.text=("Test drive" if testing else "Preview")+"   ·   "+offer(chosen).tier+" "+offer(chosen).style
		hud.look_command.text="Esc   Return"
		hud.hint.text=Bindings.hint("WASD   Drive     ·     Esc   End test drive") if testing else Bindings.hint("Click   Controls     ·     T   Test drive     ·     E   Door")
		if hud.timer<=0. and not hud.cursor.visible:
			hud.action.visible=street.doors_open()
			hud.action.text="Walk left to step out" if street.cockpit.cabin_view.open[0] else "Close the passenger door"
		return
	if first_visit and not offers:
		hud.header.text="Your new ride"
		hud.caption.text="Get on your bike to find a home" if street.bicycle else "Get in your car to find a home"
		hud.hint.text=Bindings.hint("E   Board     ·     Esc   Pause")
		hud.look_command.text="Esc   Pause"
		return
	var yard:=lot()
	if yard:
		var active:=service_driver()
		var stopped:bool=absf(street.speed)<=.05
		yard.guide_driver(street.position_2d,street.yaw,active,stopped)
		if active and hud.timer<=0 and not street.doors_open() and yard.in_bay(street.position_2d,street.yaw):
			hud.action.text=Bindings.hint("E    Review repair") if stopped else "Stop here for repairs"
			hud.action.show()
			return
	if not at_shop() and not first_visit:return
	var i:=near()
	hud.header.text=branch_name()
	hud.caption.text="Car shop" if target<0 else "Bay "+Lot.number(target)+"   ·   "+stock[target].name
	hud.hint.text=Bindings.hint("WASD   Walk     ·     Tab   Lot directory     ·     E   Interact")
	if first_visit:
		if target<0:hud.caption.text="First cars   ·   Row A"
		hud.hint.text=Bindings.hint("WASD   Walk     ·     Tab   Directory     ·     B   Free bike     ·     E   Interact")
	if hud.timer>0:return
	if i>=0:
		load_stock()
		hud.action.text=Bindings.hint("E    Inspect ")+stock[i].name
	elif first_visit and street.can_board():hud.action.text=Bindings.hint("E    Free bicycle")
	elif street.nearby and street.nearby.kind=="dealer":hud.action.text=Bindings.hint("E    Lot directory")
	elif street.can_board():return
	elif target>=0:
		var distance:float=street.position_2d.distance_to(entrance+Lot.location(target))
		hud.action.text="Bay "+Lot.number(target)+"    ·    "+hud.meters(distance)
	elif first_visit:hud.action.text="Walk up to a car or press Tab to browse"
	elif street.car:return
	else:hud.action.text=""
	hud.compass.hide()
	hud.action.visible=not hud.action.text.is_empty()

func sketch(canvas:Control) -> void:
	var center:=canvas.size*.5
	canvas.draw_rect(Rect2(Vector2.ZERO,canvas.size),Color("0e293b"))
	var scale_px:=5.7
	for i in 12:
		var p:=center-(Lot.location(i)-Vector2(0.,19.))*scale_px
		var tint:Color=street.hud.LIME if i==target else street.hud.MINT if i<6 else street.hud.GOLD
		canvas.draw_rect(Rect2(p-Vector2(26.,10.),Vector2(52.,20.)),tint if target==i else Color("204455"))
		canvas.draw_string(street.hud.font,p+Vector2(-24,5),Lot.number(i),HORIZONTAL_ALIGNMENT_CENTER,48,14,street.hud.INK if i==target else tint)
	var you:Vector2=center-(street.position_2d-entrance-Vector2(0.,19.))*scale_px
	you=you.clamp(Vector2(10.,10.),canvas.size-Vector2(10.,10.))
	var dir:Vector2=-street.forward(street.yaw)
	canvas.draw_circle(you,10.,Color("0d1b29"))
	canvas.draw_colored_polygon([you+dir*9.,you-dir*5.+dir.orthogonal()*5.,you-dir*5.-dir.orthogonal()*5.],Color.WHITE)

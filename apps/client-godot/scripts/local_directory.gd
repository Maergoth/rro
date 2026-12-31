extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## The street, GPS and desk share one source of current hiring information.
const UI=preload("res://scripts/atlas_ui.gd")
const Devices=preload("res://scripts/personal_devices.gd")
const GearBag=preload("res://scripts/gear_bag.gd")
const District=preload("res://scripts/district_explorer.gd")
const PATH:="/v1/character/household"
const INK:=Color("112f3a")
const GREEN:=Color("006657")
const PAPER:=Color("fff8e6")
const TAN:=Color("eee6d1")
const RUST:=Color("903c27")
var game
var channel:String
var employer:Dictionary
var done:Callable
var page:Control
var notice:Label
var busy:=false
var tab:="jobs"
var supplies:Dictionary
var basket:Array=[]
var listings:Array=[]
var job_scores:Dictionary={}
var application:Dictionary={}
var studio:Control
var before:Dictionary
var bounds:=Control.new()
var phone
var apps
var launcher
var at_work:=false
var lens:Camera3D
var camera_controls:Callable
var market
var market_bounds
var prior_status:Label
var address_before:=""

func setup(host,source:String,resume:Callable,venue:Dictionary,eye:Camera3D=null) -> void:
	game=host
	lens=eye
	done=resume
	employer=venue
	channel=source
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	var shade:=ColorRect.new()
	shade.color=Color("031b2699")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if channel=="phone":
		phone=preload("res://scripts/personal_phone.gd").new()
		add_child(phone)
		phone.present(bounds,game.bootstrap.character.get("appearance",{}),game.bootstrap.character.get("phoneModel","slate"))
		apps=preload("res://scripts/phone_apps.gd").new()
		add_child(apps)
		apps.host=self
		at_work=is_instance_valid(game.get("current_floor"))
	else:
		add_child(bounds)
		bounds.size=Vector2(1600,900)
	resized.connect(fit)
	fit()
	game.sound.play_effect("page" if channel=="paper" else "tap")
	if phone:
		launcher=preload("res://scripts/phone_launcher.gd").new()
		add_child(launcher)
		launcher.setup(self)
	elif channel=="host":host_stand()
	elif channel=="sign" and employer.has("cell"):restaurant_site()
	elif channel in ["gps","sign"]:homes()
	elif employer:jobs()
	else:request({"action":"view"})

func host_stand() -> void:
	page=Panel.new()
	UI.place(bounds,page,Rect2(461,251,678,398))
	page.add_theme_stylebox_override("panel",UI.box(PAPER,INK,18))
	UI.block(page,Rect2(30,96,618,2),Color("c2b596"))
	UI.text(page,Rect2(34,20,610,66),employer.name,36,INK,820,HORIZONTAL_ALIGNMENT_CENTER,true)
	UI.text(page,Rect2(26,113,626,52),"Welcome. How can we help?",26,INK,680,HORIZONTAL_ALIGNMENT_CENTER)
	var seats:=action(page,Rect2(34,184,294,76),"Be seated",take_table,true,24)
	seats.name="BeSeated"
	seats.disabled=not employer.seating
	var work:=action(page,Rect2(350,184,294,76),"Work here",open_jobs,false,24)
	work.name="WorkHere"
	var line:="Table for %d"%int(employer.partySize) if employer.seating else "Seating is closed"
	UI.text(page,Rect2(24,268,314,36),line,18,GREEN if employer.seating else RUST,670,HORIZONTAL_ALIGNMENT_CENTER)
	UI.text(page,Rect2(340,268,314,36),"View roles and openings",18,INK,630,HORIZONTAL_ALIGNMENT_CENTER)
	action(page,Rect2(245,323,188,48),"Maybe later",close)

func take_table() -> void:
	if busy or is_queued_for_deletion() or not employer.seating:return
	var city=game.get("city")
	close()
	if is_instance_valid(city):city.service.check_in(employer.id)

func open_jobs() -> void:
	if busy or is_queued_for_deletion():return
	channel="door"
	jobs()

func fit() -> void:
	var k:=minf(size.x/1600.,size.y/900.)
	for layer in [bounds if not phone else null,market_bounds]:
		if not is_instance_valid(layer):continue
		layer.scale=Vector2.ONE*k
		layer.position=(size-layer.size*k)*.5

func _input(event:InputEvent) -> void:
	if is_instance_valid(studio) or not visible or is_queued_for_deletion():return
	if phone and event is InputEventKey and event.keycode in [KEY_F9,KEY_F10] and game.phone_comms.call_state:return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if is_instance_valid(market):market.back()
		elif launcher:launcher.back()
		elif not busy:close()
	elif is_instance_valid(market):return
	elif phone:
		if event is InputEventMouse:
			get_viewport().set_input_as_handled()
			phone.device_input(make_input_local(event))
		elif event is InputEventKey:
			get_viewport().set_input_as_handled()
			if event.pressed and not event.echo and Bindings.code(event)==KEY_P and not phone.is_editing():close()
			else:
				phone.surface.push_input(event.duplicate(),true)
				phone.refresh()

func close() -> void:
	if busy or is_queued_for_deletion():return
	if apps:apps.leave()
	if channel=="sign" and employer.has("cell"):
		game.property_market=null
		game.status_label=prior_status if is_instance_valid(prior_status) else null
	game.directory_view=null
	queue_free()
	if done.is_valid():done.call()

func action(parent:Control,r:Rect2,title:String,fn:Callable,accent:=false,pt:=18) -> Button:
	var b:=UI.button(parent,r,title,fn,pt)
	UI.skin(b,GREEN if accent else TAN,Color.TRANSPARENT,Color("117969") if accent else Color("ded7c4"),8)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,PAPER if accent else INK)
	return b

func can_navigate() -> bool:
	var trip=game.get("travel")
	return not at_work and is_instance_valid(trip) and is_instance_valid(trip.street) and trip.street.is_visible_in_tree() and trip.street.hud.route_allowed()

func navigate_restaurant(place:Dictionary) -> void:
	if busy or not place.get("id"):return
	var route_region:String=place.get("regionId",launcher.region())
	if is_instance_valid(game.get("city")) and game.city.region==route_region and game.city.connected:
		game.city.route_to(place)
		close()
		return
	if is_instance_valid(game.travel) and not can_navigate():
		notice.text="Only the driver can set a route. Finish a test drive before changing stops."
		phone.refresh()
		return
	game.phone_services.plan(place,route_region)
	if can_navigate():
		var street=game.travel.street
		close()
		game.phone_services.apply_route(street)
	else:
		notice.text="GPS saved for your next walk outside   ·   "+place.name
		game.sound.play_effect("select")
		phone.refresh()

func shell() -> void:
	if launcher:
		launcher.shell()
		return
	if page:
		page.hide()
		page.queue_free()
	page=Panel.new()
	UI.place(bounds,page,Rect2(310,64,980,772))
	page.add_theme_stylebox_override("panel",UI.box(PAPER,INK,6 if channel=="paper" else 28))
	var title:String={"door":"Help wanted","paper":"The District Daily","desk":"Home office"}[channel]
	UI.text(page,Rect2(48,25,735,62),title,44,INK,850,HORIZONTAL_ALIGNMENT_LEFT,true)
	action(page,Rect2(814,34,122,46),"Close",close)
	UI.block(page,Rect2(44,98,892,3),INK)
	notice=UI.text(page,Rect2(48,690,888,58),"",18,RUST,690)
	if employer:
		UI.text(page,Rect2(48,119,860,45),employer.name,26,GREEN,780)
	else:
		action(page,Rect2(44,119,102,50),"Jobs",jobs,tab=="jobs")
		action(page,Rect2(156,119,109,50),"Homes",homes)
		action(page,Rect2(275,119,141,50),"Groceries",groceries,tab=="food")
		action(page,Rect2(426,119,174,50),"Clothes & gear",clothes)
		if supplies:
			if supplies.get("devices",[]):action(page,Rect2(610,119,108,50),"Devices",devices,tab=="devices")
			var savings:String="   ·   %d%% off"%supplies.discount if supplies.discount else ""
			UI.text(page,Rect2(722,120,212,48),UI.money(supplies.cash)+savings,17,GREEN,730,HORIZONTAL_ALIGNMENT_RIGHT)

func devices() -> void:
	if busy or employer or not supplies.get("devices",[]):return
	tab="devices"
	shell()
	var picker:=Devices.new()
	UI.place(page,picker,Rect2(47,192,886,465))
	picker.setup(supplies.devices,supplies.cash,supplies.phoneModel,buy_device)
	notice.text="Your contacts and photos carry over." if supplies.phone else "Buy a phone or tablet to set GPS routes from the road."

func buy_device(offer:Dictionary) -> void:
	if busy or tab!="devices":return
	request({"action":"phone","price":offer.price,"model":offer.id,"replace":supplies.phoneModel})

func request(body:Dictionary,conflict:="") -> void:
	if busy:return
	busy=true
	if not page:shell()
	var viewing:bool=body.action=="view"
	notice.text="Opening…" if viewing else "Placing order…"
	body.source=channel
	body.revision=supplies.get("revision",0)
	game.api.post_json(PATH,body,func(ok:bool,data:Dictionary,_code:int):
		if phone:phone.refresh()
		busy=false
		if not ok:
			notice.text=data.get("error",{}).get("message","Please try again.")
			if _code==409 and not viewing:
				basket.clear()
				request({"action":"view"},notice.text)
			return
		supplies=data
		game.bootstrap.character.phone=data.phone
		game.bootstrap.character.phoneModel=data.get("phoneModel","slate" if data.phone else "")
		game.bootstrap.character.cashCents=data.cash
		game.bootstrap.inventory.cashCents=data.cash
		basket.clear()
		if not viewing:game.sound.play_effect("credit")
		if tab=="gear":
			clothes()
		elif tab=="devices":
			if launcher:launcher.basic=data.phoneModel=="basic"
			devices()
			if conflict:notice.text=conflict
			elif not viewing:notice.text=Bindings.hint("Device ready. Press P for your phone or M for Maps.")
		elif tab=="food":
			groceries()
			if conflict:notice.text=conflict
			elif not viewing:notice.text="Delivered to your kitchen."
			elif data.expired:notice.text="%d expired portions discarded."%data.expired
		else:jobs(conflict))

func jobs(conflict:="") -> void:
	if busy:return
	tab="jobs"
	if phone:
		employer={}
		var city=game.get("city")
		if is_instance_valid(city) and city.connected and not city.driving() and city.region==game.bootstrap.character.homeRegionId and city.district.at_host(city.player,city.aim,city.tilt):
			var venue:Dictionary=city.district.trip
			employer={"id":venue.restaurantId,"name":venue.name}
	shell()
	busy=true
	notice.text="Checking openings…"
	var region:String=employer.get("regionId",game.bootstrap.character.homeRegionId)
	game.api.get_json("/v1/regions/%s/restaurants"%region,func(ok:bool,data:Dictionary,_code:int):
		if phone:phone.refresh()
		busy=false
		if not ok:
			notice.text="Couldn’t reach local employers."
			return
		listings=data.restaurants
		if data.has("employment"):game.bootstrap.employment=data.employment
		job_scores=data.get("jobScores",{})
		application=data.application if data.get("application") else {}
		show_jobs()
		if conflict:notice.text=conflict)

func show_jobs() -> void:
	var count:=0
	var viewport:=ScrollContainer.new()
	UI.place(page,viewport,Rect2(42,185,899,488 if employer or supplies.get("phone",false) else 414))
	var list:=VBoxContainer.new()
	viewport.add_child(list)
	list.size_flags_horizontal=SIZE_EXPAND_FILL
	var job=game.bootstrap.get("employment")
	if job:
		var job_label:=Label.new()
		list.add_child(job_label)
		job_label.text="Hired at %s   ·   %s"%[job.restaurantName,District.ROLES.get(job.roleId,job.roleId)]
		job_label.add_theme_color_override("font_color",GREEN)
		if phone and not employer:
			var to_job:={"id":job.restaurantId,"regionId":job.regionId,"name":job.restaurantName,"kind":"work","role":job.roleId}
			action(list,Rect2(),"Directions to work",navigate_restaurant.bind(to_job),true).custom_minimum_size=Vector2(790,58)
		if employer:
			notice.text="Return to the host stand to clock in." if job.restaurantId==employer.id else "You already have a job."
			action(list,Rect2(),"Back to the door",close,true).custom_minimum_size=Vector2(790,58)
			return
	if application:
		var status:=Control.new()
		status.custom_minimum_size.y=94
		list.add_child(status)
		var label:String="%s   ·   %s"%[application.restaurantName,District.ROLES[application.roleId]]
		UI.text(status,Rect2(4,2,654,36),label,21,INK,800)
		var rank:String="Waitlist #%d of %d   ·   "%[application.position,application.total]
		UI.text(status,Rect2(4,40,660,40),rank+District.job_rating(job_scores,application.roleId),17,GREEN,680)
		action(status,Rect2(671,13,166,54),"Withdraw",withdraw_request)
		UI.block(status,Rect2(4,88,838,1),TAN)
	for house in listings:
		if employer and house.id!=employer.id:continue
		if game.bootstrap.ownedRestaurants.any(func(h):return h.id==house.id):continue
		var roles:=District.advertised_roles(house)
		if employer:
			for key in roles+house.get("waitingRoles",[]):
				if application.get("restaurantId")==house.id and application.get("roleId")==key:continue
				var open:bool=key in roles
				var title:String=("Apply for " if open else "Waitlist   ·   ")+District.ROLES[key]
				var wage:String=UI.money(int(house.get("hourlyCents",{}).get(key,0))).trim_suffix(".00")
				title+="   ·   "+wage+"/hr   ·   "+District.job_rating(job_scores,key)
				var b:=action(list,Rect2(),title,apply.bind(key,not open),open,18)
				b.custom_minimum_size=Vector2(790,58)
				count+=1
		else:
			if not roles and not (phone and house.get("waitingRoles",[])):continue
			var row:=Control.new()
			row.custom_minimum_size.y=92
			list.add_child(row)
			UI.text(row,Rect2(4,2,660,38),house.name,23,INK,800)
			if phone:
				var place:={"id":house.id,"name":house.name,"regionId":game.bootstrap.character.homeRegionId,"kind":"apply"}
				var link:=action(row,Rect2(646,1,189,40),"Directions",navigate_restaurant.bind(place),true,17)
				link.tooltip_text="Directions to "+house.name
			else:
				UI.text(row,Rect2(637,2,204,38),"%d seats"%int(house.get("seats",house.get("capacity",0))) if house.get("seats",house.get("capacity",0)) else "Now hiring",16,RUST,690,HORIZONTAL_ALIGNMENT_RIGHT)
			var summary:="   ·   ".join(roles.map(func(key):return District.ROLES[key]))
			if not summary:summary="Waitlist   ·   "+"   ·   ".join(house.waitingRoles.map(func(key):return District.ROLES[key]))
			UI.text(row,Rect2(4,42,853,37),summary,17,GREEN,640)
			UI.block(row,Rect2(4,87,838,1),TAN)
			count+=1
	notice.text=("Open jobs hire now. Waitlists automatically hire the highest 30-day score for that role when a spot opens." if employer else "Visit the host stand and open Jobs to apply.") if count else "No openings at the moment."
	if application:notice.text="The highest 30-day score in that role gets the next opening. Taking another job withdraws your application."
	if not phone and not employer and not supplies.get("phone",false):
		if supplies.get("devices",[]):action(page,Rect2(44,620,868,52),"Phones & tablets   ·   from "+UI.money(supplies.device),devices,true)
		if count:notice.text="Walk inside the restaurant to apply. A phone or tablet can guide you there."
		if supplies.cash<supplies.device:notice.text="Save "+UI.money(supplies.device-supplies.cash)+" more to buy a phone."
	elif phone and count and not employer and not application:notice.text="Choose Directions and apply at the host stand." if not job else "Choose Directions to work and check in at the host stand."
	elif not employer and count:notice.text=Bindings.hint("P   Open your device at home, on foot or in a stopped vehicle.")

func withdraw_request() -> void:
	if busy or not application:return
	busy=true
	game.api.post_json("/v1/character/withdraw-application",{"id":application.id},func(ok:bool,data:Dictionary,_code:int):
		busy=false
		jobs("Application withdrawn." if ok else data.get("error",{}).get("message","Check your application.")))

func apply(role:String,wait:=false) -> void:
	if busy:return
	busy=true
	notice.text="Applying…"
	game.api.post_json("/v1/restaurants/%s/apply"%employer.id,{"roleId":role,"wait":wait},func(ok:bool,data:Dictionary,_c:int):
		busy=false
		if not ok:
			jobs(data.get("error",{}).get("message","Please try again."))
			return
		if data.get("application") and not data.get("employment"):
			jobs("On the waitlist. Check Jobs to see your rank or withdraw.")
			return
		game.bootstrap.employment=data.employment
		game.sound.play_effect("complete")
		shell()
		UI.text(page,Rect2(48,219,880,58),"Hired as "+District.ROLES[role],31,INK,810)
		UI.text(page,Rect2(48,285,855,55),"Check in at the host stand to start your first shift.",21,GREEN,610)
		action(page,Rect2(48,375,263,55),"Back to the door",close,true))

func quantity(sku:String,delta:int) -> void:
	if busy:return
	if delta<0:basket.erase(sku)
	elif basket.size()<12 and supplies.lots.size()+basket.size()<24:basket.append(sku)
	groceries()

func groceries() -> void:
	if busy:return
	tab="food"
	if not supplies:
		request({"action":"view"})
		return
	shell()
	var total:=0
	var y:=191.
	for item in supplies.catalog:
		var n:=0
		var days:=0
		for lot in supplies.lots:
			if lot.key==item.key:
				n+=int(lot.portions)
				if not days:days=ceili((lot.until-supplies.now)/86400000.)
		var amount:=basket.count(item.sku)
		total+=amount*int(item.price)
		UI.text(page,Rect2(49,y,217,48),item.name,19,INK,750)
		UI.text(page,Rect2(268,y,195,48),"%d left  ·  %dd fresh"%[n,days] if n else "None at home",15,GREEN if n else RUST,620)
		UI.text(page,Rect2(464,y,244,48),"%d servings    %s"%[item.portions,UI.money(item.price)],17,INK,670)
		action(page,Rect2(711,y,54,46),"−",quantity.bind(item.sku,-1)).disabled=amount==0
		UI.text(page,Rect2(770,y,54,46),str(amount),19,INK,730,HORIZONTAL_ALIGNMENT_CENTER)
		action(page,Rect2(829,y,54,46),"+",quantity.bind(item.sku,1),true).disabled=basket.size()>=12 or supplies.lots.size()+basket.size()>=24
		y+=54
	UI.block(page,Rect2(46,633,860,2),INK)
	UI.text(page,Rect2(46,642,378,54),"Pantry    %d / 24 packs"%(supplies.lots.size()+basket.size()),19,INK,710)
	action(page,Rect2(553,652,354,61),"Order   ·   "+UI.money(total),request.bind({"action":"order","items":basket.duplicate(),"price":total}),true).disabled=not total or supplies.cash<total
	if total>supplies.cash:notice.text="You need "+UI.money(total-supplies.cash)+" more."
	elif basket.size()==12:notice.text="Order up to 12 packs at a time."
	elif supplies.lots.size()+basket.size()>=24:notice.text="Your pantry is full."

func restaurant_site() -> void:
	prior_status=game.status_label
	UI.block(bounds,Rect2(0,0,1600,900),INK)
	var back:=UI.back_button(bounds,Rect2(40,30,145,54),close)
	back.grab_focus()
	UI.text(bounds,Rect2(220,18,1030,74),employer.title,33,PAPER,820)
	notice=UI.text(bounds,Rect2(48,820,1504,56),"Checking the listing…",20,PAPER,710,HORIZONTAL_ALIGNMENT_CENTER)
	game.status_label=notice
	game.api.get_json("/v1/world",func(ok:bool,result:Dictionary,_code:int):
		if not is_inside_tree() or is_queued_for_deletion() or (not is_instance_valid(game.travel) and not is_instance_valid(game.city)):return
		if not ok:
			notice.text="Couldn’t check the listing. Inspect the sign again to retry."
			return
		for country in result.countries:
			for entry in country.regions:
				if entry.id!=(game.city.region if is_instance_valid(game.city) else game.travel.region):continue
				if not preload("res://scripts/district.gd").is_listed(entry,employer.cell):
					notice.text="This site is no longer for sale."
					if is_instance_valid(game.city):return
					game.travel.street.realty.selected={}
					game.travel.stream(game.travel.street.position_2d.x,game.travel.street.position_2d.y)
					return
				var property:=preload("res://scripts/property_market.gd").new()
				game.property_market=property
				property.http=game.api
				UI.place(bounds,property,Rect2(64,108,1472,691))
				property.prepare(game.bootstrap,entry,employer.cell)
				notice.text=""
				property.purchase.connect(sign_restaurant)
				return
		notice.text="This district is no longer available.")

func sign_restaurant(payload:Dictionary) -> void:
	if busy:return
	var trip=game.travel
	var valid:=false
	if is_instance_valid(game.city):
		valid=game.city.nearest_sign().get("id","")==employer.get("id")
	elif is_instance_valid(trip):
		valid=not trip.street.driving and trip.street.realty.target==employer
	if not valid:
		notice.text="Walk back to the sign to complete your purchase."
		return
	busy=true
	notice.text="Signing the deed…"
	game.api.post_json("/v1/restaurants",payload,func(ok:bool,result:Dictionary,_code:int):
		if not is_inside_tree():return
		if ok:
			game.open_new_site=true
			game.load_bootstrap()
			return
		busy=false
		notice.text=result.get("error",{}).get("message","Couldn’t complete the purchase.")
		game.property_market.signing=false
		game.property_market.consent.button_pressed=false
		game.property_market.quote())

func homes() -> void:
	if busy or is_instance_valid(market):return
	# Share the real listing, tour and transaction screens without creating
	# a second career dashboard or interrupting the current street session.
	(phone if phone else bounds).hide()
	prior_status=game.status_label
	address_before=game.bootstrap.housing.siteId if game.bootstrap.get("housing") else ""
	market_bounds=load("res://scripts/career_view.gd").new()
	market_bounds.game=game
	market_bounds.data=game.bootstrap
	market_bounds.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(self,market_bounds,Rect2(0,0,1600,900))
	market_bounds.set_process(false)
	fit()
	market=load("res://scripts/housing_market.gd").new()
	UI.place(market_bounds,market,Rect2(0,0,1600,900))
	market.remote_shop=true
	if channel=="sign":
		market.street_offer=employer
		market.tour_requested.connect(walk_tour)
	market.route_requested.connect(route_to_address)
	market.closed.connect(leave_market)
	var region:String=launcher.region() if launcher else game.city.region if is_instance_valid(game.get("city")) else game.bootstrap.character.homeRegionId
	market.setup(market_bounds,region)

func walk_tour(data:Dictionary) -> void:
	if is_instance_valid(game.get("city")):
		if busy:return
		game.status_label=prior_status if is_instance_valid(prior_status) else null
		close()
		game.city.start_tour(data)
		return
	var trip=game.travel
	if busy or not is_instance_valid(trip) or not is_instance_valid(trip.street) or trip.street.driving:return
	employer.listingId=data.home.listingId
	game.status_label=prior_status if is_instance_valid(prior_status) else null
	close()
	trip.start_tour(data)

func route_to_address(place:Dictionary,region:String) -> void:
	var trip=game.travel
	if place.get("revision"):
		if is_instance_valid(game.get("city")) and game.city.region==region:
			var site:Dictionary=game.city.parcels.get(int(place.lot),{})
			if site.get("id")!=place.id or game.city.revision!=place.revision:
				market.status.text="This address changed. Refresh the listing in Homes."
				return
			game.city.destination=place
			game.status_label=prior_status if is_instance_valid(prior_status) else null
			close()
			return
		if at_work:
			game.phone_services.plan(place,region)
			market.status.text="Directions saved for when you step outside."
			return
		if (is_instance_valid(trip) and is_instance_valid(trip.street) and trip.street.driving) or (is_instance_valid(game.get("city")) and game.city.driving()):
			market.status.text="Park before changing regions."
			return
		game.status_label=prior_status if is_instance_valid(prior_status) else null
		close()
		game.open_city(region,{"lot":int(place.lot)})
		return
	if is_instance_valid(trip):
		if not is_instance_valid(trip.street) or trip.region!=region or (trip.ride and trip.ride.rider) or (trip.street.dealer and trip.street.dealer.seated):
			market.status.text="Leave the passenger seat or test drive to set the route."
			return
		game.phone_services.plan(place,region)
		game.status_label=prior_status if is_instance_valid(prior_status) else null
		close()
		game.phone_services.apply_route(trip.street)
	else:
		game.phone_services.plan(place,region)
		market.status.text="Saved for your next walk outside   ·   "+str(place.name)+"   ·   Inspect the For Sale sign to move in."

func leave_market(changed:bool) -> void:
	if changed:
		game.api.get_json("/v1/bootstrap",market_saved)
	else:resume_market(false)

func market_saved(ok:bool,data:Dictionary,_code:int) -> void:
	if not is_inside_tree():return
	if not ok:
		market.busy=false
		market.controls.back.disabled=false
		market.refresh("Couldn’t refresh your account. Check Activity before buying again.")
		return
	game.bootstrap=data
	game.character_draft=preload("res://scripts/character_draft.gd").new(game)
	var address:String=data.housing.siteId if data.get("housing") else ""
	if is_instance_valid(game.get("city")):
		game.city.refresh_homes()
		resume_market(true)
		return
	if address!=address_before:
		if game.current_home_id==data.character.id:
			# Moving cancels the old home visit on the server, including
			# any old household keys. Re-enter through the new front door.
			game.enter_residence()
			return
		if is_instance_valid(game.travel):
			game.travel.refresh_homes(homes_refreshed)
			return
	resume_market(true)

func homes_refreshed(ok:bool) -> void:
	if ok:
		resume_market(true)
		return
	market.busy=false
	market.controls.back.disabled=false
	market.refresh("Couldn’t update your GPS. Choose Back to retry.")

func resume_market(changed:bool) -> void:
	game.status_label=prior_status if is_instance_valid(prior_status) else null
	market_bounds.hide()
	market_bounds.queue_free()
	market=null
	market_bounds=null
	if channel in ["gps","sign"]:
		if channel=="sign" and is_instance_valid(game.travel):
			var trip=game.travel
			if changed and game.bootstrap.get("housing") and game.bootstrap.housing.siteId!=address_before:
				trip.street.realty.selected={}
				trip.street.hud.tell("Moved to "+str(game.bootstrap.housing.address))
			elif trip.street.shopping_homes:
				trip.stream(trip.street.position_2d.x,trip.street.position_2d.y)
		close()
		return
	(phone if phone else bounds).show()
	if not changed:return
	if supplies:supplies.cash=game.bootstrap.character.cashCents
	if launcher:
		launcher.open_app("store",false)
		return
	if tab=="food":groceries()
	elif tab=="devices":devices()
	else:
		shell()
		if supplies:show_jobs()

func clothes() -> void:
	if busy:return
	if phone and not supplies:
		tab="gear"
		request({"action":"view"})
		return
	if not supplies:
		request({"action":"view"})
		return
	if not game.can_open_work_shop():
		notice.text="Finish setting up your character and clock out to shop."
		return
	# A move, a changed spawn or a roommate's build can alter the storage
	# limit without reopening the directory. Refresh only when entering shop.
	busy=true
	notice.text="Checking wardrobe…"
	if phone:phone.refresh()
	game.api.get_json("/v1/character/inventory?gear=1",open_clothes)

func open_clothes(ok:bool,data:Dictionary,_code:int) -> void:
	if is_queued_for_deletion():return
	busy=false
	if not ok or not GearBag.apply_state(game.bootstrap.character,data):
		notice.text=data.get("error",{}).get("message","Couldn’t check your wardrobe. Try again.")
		if phone:phone.refresh()
		return
	game.bootstrap.character.cashCents=data.cashCents
	for key in ["characterId","draftRevision","styleShop","appearance"]:data.erase(key)
	game.bootstrap.inventory=data
	if not game.can_open_work_shop():
		notice.text="Finish setting up your character and clock out to shop."
		if phone:phone.refresh()
		return
	notice.text=""
	before=game.bootstrap.duplicate(true)
	game.character_draft=preload("res://scripts/character_draft.gd").new(game)
	(phone if phone else bounds).hide()
	studio=Control.new()
	add_child(studio)
	studio.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	game.mount_studio(studio,game.CREATOR_PATH,false,true)
	var guide=game.current_editor.guide
	guide.back_to_title.text="      Close"
	guide.leave_dialog.title="Leave the shop?"

func end_shop() -> void:
	if busy:return
	busy=true
	game.api.get_json("/v1/bootstrap",func(ok:bool,data:Dictionary,_code:int):
		game.bootstrap=data if ok else before
		game.character_draft=preload("res://scripts/character_draft.gd").new(game)
		game.current_editor=null
		studio.queue_free()
		studio=null
		busy=false
		close())

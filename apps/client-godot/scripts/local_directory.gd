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
var studio:Control
var before:Dictionary
var bounds:=Control.new()
var phone
var apps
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
	if at_work:apps.open("people")
	elif channel in ["gps","sign"]:homes()
	elif employer:jobs()
	else:request({"action":"view"})

func fit() -> void:
	var k:=minf(size.x/1600.,size.y/900.)
	for layer in [bounds if not phone else null,market_bounds]:
		if not is_instance_valid(layer):continue
		layer.scale=Vector2.ONE*k
		layer.position=(size-layer.size*k)*.5

func _input(event:InputEvent) -> void:
	if is_instance_valid(studio):return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if is_instance_valid(market):market.back()
		elif apps and apps.back():return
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
	if apps:apps.stop_camera()
	game.directory_view=null
	queue_free()
	if done.is_valid():done.call()

func action(parent:Control,r:Rect2,title:String,fn:Callable,accent:=false,pt:=18) -> Button:
	var b:=UI.button(parent,r,title,fn,pt)
	UI.skin(b,GREEN if accent else TAN,Color.TRANSPARENT,Color("117969") if accent else Color("ded7c4"),8)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,PAPER if accent else INK)
	return b

func navigator() -> void:
	UI.block(page,Rect2(-340,0,340,772),INK)
	var mint:=Color("92edd4")
	UI.mark(page,"home", -303,50,38,mint)
	UI.text(page,Rect2(-250,41,235,52),"District",33,PAPER,830)
	var links:=[["Jobs","crew",jobs,tab=="jobs"],["Homes","home",homes,false],
		["Groceries","cart",groceries,tab=="food"],["Clothes & gear","bag",clothes,false]]
	if at_work:links.clear()
	elif can_navigate():links.push_front(["Directions","locate",directions,false])
	for entry in [["Friends","chat","people"],["Photos","earth","feed"],["Camera","locate","camera"],["Arcade","play","games"]]:
		links.append([entry[0],entry[1],apps.open.bind(entry[2]),tab==entry[2]])
	for i in links.size():
		var link:Array=links[i]
		var height:=58 if links.size()>8 else 65
		var b:=UI.button(page,Rect2(-315,109+height*i,290,height-7),link[0],link[2],21)
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		var fg:Color=INK if link[3] else PAPER
		UI.skin(b,mint if link[3] else Color("1e4250"),Color.TRANSPARENT,Color("bff7e9") if link[3] else Color("28596a"),18)
		for mode in ["normal","hover","pressed","disabled"]:
			b.get_theme_stylebox(mode).content_margin_left=73
		for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			b.add_theme_color_override(key,fg)
		UI.mark(b,link[1],20,(height-38)*.5,31,fg if link[3] else mint)
	if at_work:
		UI.text(page,Rect2(-304,638,272,76),"On shift\nP   Put device away",19,mint,720)
	if supplies:
		UI.block(page,Rect2(-303,641,260,2),Color("36616b"))
		UI.text(page,Rect2(-303,652,282,54),UI.money(supplies.cash),31,PAPER,820)
		UI.text(page,Rect2(-302,708,273,36),"%d%% off local orders"%supplies.discount if supplies.discount else "Available cash",17,mint,670)
	phone.refresh()

func can_navigate() -> bool:
	var trip=game.get("travel")
	return not at_work and is_instance_valid(trip) and is_instance_valid(trip.street) and trip.street.is_visible_in_tree() and trip.street.hud.route_allowed()

func directions() -> void:
	if busy or not can_navigate():return
	var trip=game.travel
	close()
	if trip.street.driving:trip.choose_destination()
	else:trip.street.hud.show_map()

func shell() -> void:
	if apps:apps.stop_camera()
	if page:
		page.hide()
		page.queue_free()
	page=Panel.new()
	UI.place(bounds,page,Rect2(340,0,980,772) if phone else Rect2(310,64,980,772))
	page.add_theme_stylebox_override("panel",UI.box(PAPER,INK,0 if phone else 6 if channel=="paper" else 28))
	var title:String={"door":"Help wanted","paper":"The District Daily","phone":"Groceries" if tab=="food" else "Local jobs","desk":"Home office"}[channel]
	title={"people":"Friends & players","feed":"Friends’ photos","camera":"Camera","games":"Pocket arcade"}.get(tab,title)
	UI.text(page,Rect2(48,25,735,62),title,44,INK,850,HORIZONTAL_ALIGNMENT_LEFT,true)
	action(page,Rect2(814,34,122,46),"Close",close)
	UI.block(page,Rect2(44,98,892,3),INK)
	notice=UI.text(page,Rect2(48,690,888,58),"",18,RUST,690)
	if employer:
		UI.text(page,Rect2(48,119,860,45),employer.name,26,GREEN,780)
	elif phone:
		navigator()
		if tab in ["jobs","food"]:UI.text(page,Rect2(48,115,865,49),"Stock your kitchen" if tab=="food" else "Now hiring",23,GREEN,780)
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
	if busy or employer or phone or not supplies.get("devices",[]):return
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
		if tab=="devices":
			devices()
			if conflict:notice.text=conflict
			elif not viewing:notice.text=Bindings.hint("Device ready. Press P to open it or V to choose a destination while stopped.")
		elif tab=="food":
			groceries()
			if conflict:notice.text=conflict
			elif not viewing:notice.text="Delivered to your kitchen."
			elif data.expired:notice.text="%d expired portions discarded."%data.expired
		else:jobs(conflict))

func jobs(conflict:="") -> void:
	if busy:return
	tab="jobs"
	shell()
	busy=true
	notice.text="Checking openings…"
	game.api.get_json("/v1/regions/%s/restaurants"%game.bootstrap.character.homeRegionId,func(ok:bool,data:Dictionary,_code:int):
		if phone:phone.refresh()
		busy=false
		if not ok:
			notice.text="Couldn’t reach local employers."
			return
		listings=data.restaurants
		show_jobs()
		if conflict:notice.text=conflict)

func show_jobs() -> void:
	var count:=0
	var viewport:=ScrollContainer.new()
	UI.place(page,viewport,Rect2(42,185,899,488 if employer or supplies.get("phone",false) else 414))
	var list:=VBoxContainer.new()
	viewport.add_child(list)
	list.size_flags_horizontal=SIZE_EXPAND_FILL
	for house in listings:
		if employer and house.id!=employer.id:continue
		if game.bootstrap.ownedRestaurants.any(func(h):return h.id==house.id):continue
		var roles:=District.advertised_roles(house)
		if not roles:continue
		if employer:
			for key in roles:
				var b:=action(list,Rect2(),"Apply for "+District.ROLES[key],apply.bind(key),true,21)
				b.custom_minimum_size=Vector2(790,58)
				count+=1
		else:
			var row:=Control.new()
			row.custom_minimum_size.y=92
			list.add_child(row)
			UI.text(row,Rect2(4,2,660,38),house.name,23,INK,800)
			UI.text(row,Rect2(637,2,204,38),"%d seats"%int(house.get("seats",house.get("capacity",0))) if house.get("seats",house.get("capacity",0)) else "Now hiring",16,RUST,690,HORIZONTAL_ALIGNMENT_RIGHT)
			UI.text(row,Rect2(4,42,853,37),"   ·   ".join(roles.map(func(key):return District.ROLES[key])),17,GREEN,640)
			UI.block(row,Rect2(4,87,838,1),TAN)
			count+=1
	notice.text=("Apply here to take a position." if employer else "Choose Look for job on your GPS and apply when you arrive.") if count else "No openings at the moment."
	if not employer and not supplies.get("phone",false):
		if supplies.get("devices",[]):action(page,Rect2(44,620,868,52),"Phones & tablets   ·   from "+UI.money(supplies.device),devices,true)
		if count:notice.text="Visit a restaurant’s front door to apply. A phone or tablet can guide you there."
		if supplies.cash<supplies.device:notice.text="Save "+UI.money(supplies.device-supplies.cash)+" more to buy a phone."
	elif phone and count:notice.text="Choose Look for job on your GPS to apply in person." if not game.bootstrap.get("employment") else ""
	elif not employer and count:notice.text=Bindings.hint("P   Open your device at home, on foot or in a stopped vehicle.")

func apply(role:String) -> void:
	if busy:return
	busy=true
	notice.text="Applying…"
	game.api.post_json("/v1/restaurants/%s/apply"%employer.id,{"roleId":role},func(ok:bool,data:Dictionary,_c:int):
		busy=false
		if not ok:
			notice.text=data.get("error",{}).get("message","Please try again.")
			return
		game.bootstrap.employment=data.employment
		game.sound.play_effect("complete")
		shell()
		UI.text(page,Rect2(48,219,880,58),"Hired as "+District.ROLES[role],31,INK,810)
		UI.text(page,Rect2(48,285,855,55),"Use the front door to start your first shift.",21,GREEN,610)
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
	if channel=="sign":market.street_offer=employer
	market.closed.connect(leave_market)
	var region:String=game.travel.region if is_instance_valid(game.travel) else game.bootstrap.character.homeRegionId
	market.setup(market_bounds,region)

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
				trip.street.hud.tell("Moved to "+str(game.bootstrap.housing.address))
			elif trip.street.shopping_homes:
				trip.stream(trip.street.position_2d.x,trip.street.position_2d.y)
		close()
		return
	(phone if phone else bounds).show()
	if not changed:return
	if supplies:supplies.cash=game.bootstrap.character.cashCents
	if tab=="food":groceries()
	elif tab=="devices":devices()
	else:
		shell()
		if supplies:show_jobs()

func clothes() -> void:
	if busy:return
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

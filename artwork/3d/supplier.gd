extends "res://atelier.gd"
## Owner supplier and offline model review share geometry, prices and motion.
const Store=preload("res://shop.gd")
const INDEX="res://operations/index.json"
const PATH="res://operations/%s.glb"
const RAIL=358.
signal finished
var api
var garage:=false
var travel: Button
var session: Dictionary={}
var catalog: Dictionary
var zone:=OptionButton.new()
var search:=LineEdit.new()
var names:=ItemList.new()
var by_zone:=["All departments"]
var matches: Array=[]
var chosen: Dictionary={}
var variation:=0
var card_buttons: Array=[]
var pickers: Array=[]
var note: Label
var price: Label
var info: Label
var funds: Label
var order: Label
var buy: Button
var tablets: Button
var tablet_note: Label
var tablet_plan: Button
var task: Button
var routes:=OptionButton.new()
var initial_setup:=false
var shipments:=OptionButton.new()
var next_arrival:=0
var ledger: Dictionary={}
var received:=0
var pending:=false
var restored:=false
var current_id: String
var pivot: Node3D
var actors: Array=[]
var clock:=0.
var single:=false
var paused:=false
var tilt:=PI/6
const Actor=preload("res://wardrobe.gd")
const Look=preload("res://appearance.gd")
var worker: Actor
var counter: MeshInstance3D
var rehearsal:=false
var error_metres:=0.
var comparing: Button
var stop: Button

# Scope Restaurant Supply to the open venue. Permissions and shipping time
# come from the server, including when setup ends with this panel still open.
func setup(api_client,restaurant_id: String,opening: bool) -> void:
	api=api_client
	garage=false
	current_id=restaurant_id
	initial_setup=opening

func in_catalog(item: Dictionary) -> bool:
	if garage:return item.bay=="personal"
	if api:return item.bay in ["clean","display","sign","fleet"]
	return true

func line(group: Node,txt: String,pt:=14,tone:=MUTE) -> Label:
	var l:=label(group,txt,pt,tone)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return l

func _ready() -> void:
	garage=garage or (not api and "--garage" in OS.get_cmdline_user_args())
	if not api:get_window().title="Rush & Revenue   •   Personal garage" if garage else "Rush & Revenue   •   Restaurant suppliers"
	catalog=JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	shaders()
	strokes.set_shader_parameter("enabled",true)
	strokes.set_shader_parameter("choice",0)
	add_child(lens)
	add_child(root)
	add_child(overlay)
	overlay.add_child(strip)
	overlay.add_child(top)
	overlay.add_child(bottom)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	lens.environment=Environment.new()
	lens.environment.background_mode=Environment.BG_COLOR
	lens.environment.background_color=PAPER
	lens.far=60
	angle=-.68
	strip.color=Color("e3dfd6")
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	strip.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left=20
	scroll.offset_right=-5
	scroll.offset_bottom=-12
	scroll.offset_top=15
	var rail:=VBoxContainer.new()
	rail.custom_minimum_size.x=RAIL-45
	rail.add_theme_constant_override("separation",7)
	scroll.add_child(rail)
	line(rail,"R U S H   &   R E V E N U E",13,TEAL)
	heading=label(rail,"Personal garage" if garage else "Restaurant supply",28,INK,true)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	funds=line(rail,"Design preview   ·   Prices in game dollars",14,TEAL)
	if api:funds.text="Checking available funds…"
	tablet_note=line(rail,"",14,INK)
	tablets=button(rail,"Buy handheld POS",request.bind("buyTablets"))
	tablet_plan=button(rail,"Manage handheld POS",manage_tablets)
	tablets.hide()
	tablet_plan.hide()
	tablet_note.hide()
	rail.add_child(shipments)
	tint(shipments,false)
	shipments.visible=false
	shipments.item_selected.connect(show_shipment)
	for item in catalog.items:
		if not in_catalog(item):continue
		if item.zone not in by_zone:by_zone.append(item.zone)
	for region in by_zone:zone.add_item(region)
	rail.add_child(zone)
	zone.visible=not garage
	tint(zone,false)
	zone.item_selected.connect(func(_i):filter())
	search.placeholder_text="Find a car" if garage else "Find a tool, vehicle or code"
	search.clear_button_enabled=true
	search.add_theme_stylebox_override("normal",color_style(INK))
	search.add_theme_color_override("font_color",PAPER)
	search.add_theme_color_override("caret_color",PAPER)
	search.text_changed.connect(func(_text):filter())
	rail.add_child(search)
	names.custom_minimum_size.y=164 if garage else 224
	names.add_theme_font_size_override("font_size",15)
	names.add_theme_constant_override("v_separation",5)
	names.add_theme_stylebox_override("panel",color_style(INK))
	names.add_theme_stylebox_override("selected",color_style(TEAL))
	names.add_theme_stylebox_override("selected_focus",color_style(TEAL))
	names.add_theme_color_override("font_color",PAPER)
	names.item_selected.connect(pick)
	rail.add_child(names)
	price=line(rail,"",19,INK)
	info=line(rail,"",14)
	buy=button(rail,"Buy",purchase)
	travel=button(rail,"Store vehicle  ·  Free this bay",travel_to)
	routes.item_selected.connect(func(_i):describe())
	tint(routes,false)
	rail.add_child(routes)
	task=button(rail,"Dispatch",work)
	order=line(rail,"",14,TEAL)
	note=line(rail,"",13,MUTE)
	top.add_theme_constant_override("separation",6)
	comparing=button(top,"Compare tiers",func():single=not single;refresh())
	button(top,"↶  90°",func():angle-=PI/2;refresh())
	button(top,"90°  ↷",func():angle+=PI/2;refresh())
	stop=button(top,"Pause action",func():paused=not paused;refresh())
	spin=button(top,"Turntable",turntable)
	button(top,"Reset",reset)
	var spacer:=Control.new()
	spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	button(top,"Back" if api else "Studio",leave)
	for i in 6:
		var b:=button(overlay,"",select_variant.bind(i))
		b.add_theme_font_size_override("font_size",14)
		card_buttons.append(b)
	for i in 3:pickers.append(label(overlay,"",23,INK,true))
	var msg:=label(bottom,"Click a price to select     ·     Drag to rotate     ·     Wheel to zoom     ·     Double-click a name for detail",14,MUTE)
	msg.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	names.item_activated.connect(func(_i):single=true;refresh())
	get_viewport().size_changed.connect(refresh)
	worker=Actor.new()
	root.add_child(worker)
	worker.setup(load_art)
	var uniform:=Look.account(session.character.appearance) if api and session.has("character") else Look.DEFAULT.duplicate()
	uniform.tray=false
	worker.equip(Actor.outfit(uniform))
	worker.style(uniform)
	counter=MeshInstance3D.new()
	var block:=BoxMesh.new()
	block.size=Vector3(.82,.975,.46)
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color=Color("8b9c9c")
	block.material=material
	counter.mesh=block
	root.add_child(counter)
	for y in [.45,.482,-.392]:
		var edge:=MeshInstance3D.new()
		var trim:=BoxMesh.new()
		trim.size=Vector3(.842,.014,.478)
		var highlight:=material.duplicate() as StandardMaterial3D
		highlight.albedo_color=Color("d9e6de") if y>.46 else Color("444d54")
		trim.material=highlight
		edge.mesh=trim
		counter.add_child(edge)
		edge.position.y=y
	filter()
	if not garage and not api:
		names.select(3)
		pick(3)
	if api:request("view")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--supplier="):proof(arg.trim_prefix("--supplier="))

func leave() -> void:
	if pending:return
	if api:finished.emit()
	else:get_tree().change_scene_to_file("res://studio.tscn")

func filter() -> void:
	var query:=search.text.strip_edges().to_lower()
	matches=[]
	names.clear()
	for item in catalog.items:
		if not in_catalog(item):continue
		if zone.selected>0 and item.zone!=by_zone[zone.selected]:continue
		if not query.is_empty() and not query in (item.code+" "+item.name+" "+item.zone+" "+item.motion).to_lower():continue
		names.add_item(item.name if garage or api else item.code+"    "+item.name)
		matches.append(item)
	if matches.is_empty():
		note.text="No matches. Clear your search or change department."
		return
	names.select(0)
	pick(0)

func pick(i: int) -> void:
	chosen=matches[i]
	if pivot:pivot.free()
	contours.clear()
	actors.clear()
	pivot=load_art(PATH%chosen.code,0)
	root.add_child(pivot)
	for j in 6:
		var obj:=pivot.get_node("V"+str(j)) as Node3D
		if current_id and chosen.bay in ["display","fleet"]:
			var seed_value:=Coach.business_seed(current_id,chosen.variants[j].key)
			Coach.apply_color(obj.get_child(0).get_active_material(0),chosen.code+"-V"+str(j),seed_value)
		# GLTFDocument may suffix duplicate names across sibling variants.
		for index in obj.get_child_count():
			obj.get_child(index).name=chosen.variants[j].pivots[index]
		obj.scale=Vector3.ONE/chosen.metres
		var pose:=Node3D.new()
		pivot.add_child(pose)
		obj.reparent(pose,false)
		actors.append([pose,obj])
	clock=0.
	zoom=1.
	describe()
	refresh()

func select_variant(i: int) -> void:
	if variation==i:single=not single
	variation=i
	describe()
	refresh()

func manage_tablets() -> void:
	var kit:Dictionary=ledger.get("pos",{})
	if not kit.get("canManage",false) or not kit.get("owned",false):return
	if not kit.tablets:request("renewTablets")
	else:request("disableTablets" if kit.autoRenew else "enableTablets")

func describe_tablets() -> void:
	var kit:Dictionary=ledger.get("pos",{})
	tablets.visible=not garage and kit.get("canBuy",false)
	tablet_plan.visible=not garage and kit.get("canManage",false) and kit.get("owned",false)
	tablet_note.visible=not garage and (tablets.visible or kit.get("owned",false))
	if not tablet_note.visible:return
	var rate:String=Store.money(kit.monthlyCents)+"/month"
	if tablets.visible:
		tablet_note.text="Handheld POS for the whole crew\nEnter orders and split checks at tables. First month included, then "+rate+" from restaurant funds until canceled."
		tablets.text="Buy & subscribe  ·  "+Store.money(kit.priceCents)
		tablets.disabled=pending or kit.priceCents>ledger.cash
	elif kit.tablets:
		tablet_note.text="Handheld POS  ·  Active for all staff\n"
		tablet_note.text+=("Renews " if kit.autoRenew else "Ends ")+str(kit.renewalDate)+"  ·  "+rate
		tablet_plan.text="Turn off auto-renewal" if kit.autoRenew else "Turn on auto-renewal"
		tablet_plan.disabled=pending
	else:
		tablet_note.text="Handheld POS  ·  Inactive\nUse the fixed terminals. Restart for "+rate+" without buying new devices."
		tablet_plan.text="Restart subscription  ·  "+Store.money(kit.monthlyCents)
		tablet_plan.disabled=pending or kit.monthlyCents>ledger.cash

func describe() -> void:
	describe_tablets()
	if chosen.is_empty():return
	var v: Dictionary=chosen.variants[variation]
	var stats: Dictionary=v.stats
	var active:=false
	var owned:=false
	var car: Dictionary={}
	for item in ledger.get("items",[]):
		if item.sku==v.key:
			owned=true
			car=item
			active=item.bay!=null
	var personal: bool=chosen.bay=="personal"
	var fleet: bool=chosen.bay=="fleet"
	var clean: bool=chosen.bay=="clean"
	var sign: bool=chosen.bay=="sign"
	var display: bool=chosen.bay=="display"
	var live: bool=not ledger.is_empty() and chosen.bay!=null
	var delivery: Variant=ledger.get("order")
	var away: bool=delivery is Dictionary and delivery.vehicle!=null
	price.text=chosen.name+"   ·   "+Store.money(v.priceCents)
	if personal:
		if owned:price.text=chosen.name+"   ·   Owned"
		info.text="+%d%% XP bonus   ·   First hour each shift\nMonthly upkeep   %s"%[stats.xpPercent,Store.money(car.get("monthlyCents",stats.monthlyCents))]
	elif stats.has("form"):
		info.text="Form  %d / 10     ·     Function  %d / 10\nUpkeep  %s / month"%[stats.form,stats.function,Store.money(stats.get("monthlyCents",stats.get("upkeepCents",0)))]
		var access: String="Chilled, weddings, office & lunch" if stats.function==10 else "Weddings, office & lunch" if stats.function>=7 else "Office & lunch" if stats.function>=4 else "Lunch" if stats.function else "Display only"
		if chosen.has("ground"):info.text+="\nOutdoor ambience and service"
		elif chosen.get("socket")=="tabletop":info.text+="\nAmbience and service at one four-top"
		elif display:info.text+="\n+%d%% to delivery fees while displayed"%stats.form
		elif fleet:info.text+="\n"+access
	elif chosen.has("socket"):
		info.text="%s   /   %s    ·    %.2f m\nOne per marked space   ·   %s"%[v.tier,v.style,chosen.metres,str(chosen.socket).capitalize()]
	else:
		info.text="%s   /   %s    ·    %.2f m\n%s  +%d    ·    %s  +%d\nDurability  %d"%[v.tier,v.style,chosen.metres,str(chosen.benefit).capitalize(),stats[chosen.benefit],str(chosen.cost).capitalize(),stats[chosen.cost],stats.durability]
	if sign:info.text+="\n+%d%% on deliveries while displayed"%stats[chosen.benefit]
	if clean:info.text+="\n+%d sanitation per pass"%stats[chosen.benefit]
	if not personal and not stats.has("form"):info.text+="\n"+str(catalog.actions[chosen.motion])
	note.text="Restaurant equipment   ·   Buy in game" if chosen.bay!=null else "Preview only   ·   Proposed game stats"
	if live:
		if car.get("arrivesAt")!=null:
			note.text="On the way. Set this item active after it arrives."
		elif owned:
			note.text="In use" if active else "In storage. Set active to use it."
		elif initial_setup:
			note.text="Available immediately before your first shift."
		else:
			note.text="Pay now. Arrives in storage in %d hour. Upkeep starts at purchase."%roundi(ledger.get("shippingMs",0)/3600000.)
	if chosen.has("socket"):
		note.text="Select a four-top in Restaurant studio" if chosen.socket=="tabletop" else "Select a parking anchor in Restaurant studio"
	if chosen.has("ground"):note.text="Drag from the outdoor tray in Restaurant studio"
	if personal:note.text="Your selected car sets your XP bonus at clock-in. You pay upkeep on every car you own."
	if chosen.contact and not single:note.text+="\nInspect selection to see the grip."
	buy.visible=live and not active and not (away and fleet) and car.get("arrivesAt")==null
	buy.text="Set active" if owned else "Buy for "+Store.money(v.priceCents)
	if owned and personal:buy.text="Use next shift"
	if not owned and not personal and not initial_setup:buy.text="Order for "+Store.money(v.priceCents)
	buy.disabled=pending or (not owned and v.priceCents>ledger.get("cash",0))
	travel.visible=live and active and (not away or display) and (display or fleet)
	travel.disabled=pending
	task.visible=live and ((active and (fleet or clean)) or away)
	routes.visible=live and active and fleet and not away
	task.disabled=pending
	if away:
		task.text="Collect "+Store.money(delivery.payoutCents)
	elif fleet and routes.item_count:
		var route: Dictionary=ledger.routes[routes.selected]
		var valid: bool=stats.function>=route.required
		task.disabled=pending or not valid
		var seconds:=roundi(route.seconds*(105.-stats.function*5.)/100.)
		task.text="Send  ·  %s net  ·  %d s"%[Store.money(route.payout),seconds] if valid else "Requires Function %d"%route.required
	else:task.text="Clean"
	order.text="" if not active else "Active   ·   "+v.tier+" "+v.style

	if personal and active:order.text="Selected for your next shift"
	if car.get("arrivesAt")!=null:order.text="Shipping   ·   "+remaining(car.arrivesAt)

func travel_to() -> void:
	request("store")

func remaining(arrival: int) -> String:
	var seconds:=maxi(0,ceili((arrival-int(ledger.now)-Time.get_ticks_msec()+received)/1000.))
	return "%02d∶%02d left"%[floori(seconds/60.),seconds%60]

func update_shipments() -> void:
	shipments.clear()
	shipments.add_item("Orders in transit")
	next_arrival=0
	for entry in ledger.items:
		if entry.get("arrivesAt")==null:continue
		if next_arrival==0 or entry.arrivesAt<next_arrival:next_arrival=int(entry.arrivesAt)
		for item in catalog.items:
			for v in item.variants:
				if v.key==entry.sku:
					shipments.add_item(item.name+"  ·  "+v.tier+" "+v.style)
					shipments.set_item_metadata(shipments.item_count-1,entry.sku)
	shipments.visible=shipments.item_count>1
	shipments.set_item_text(0,"Orders in transit   ·   %d"%(shipments.item_count-1))

func show_shipment(index: int) -> void:
	if index==0:return
	var sku: String=shipments.get_item_metadata(index)
	shipments.select(0)
	search.clear()
	zone.select(0)
	filter()
	focus_sku(sku)

func focus_sku(sku: String) -> void:
	for i in matches.size():
		for j in 6:
			if matches[i].variants[j].key==sku:
				variation=j
				names.select(i)
				names.ensure_current_is_visible()
				pick(i)
				return

func purchase() -> void:
	var sku: String=chosen.variants[variation].key
	request("select" if ledger.items.any(func(item):return item.sku==sku) else "buy")

func work() -> void:
	var o: Variant=ledger.get("order")
	request("collect" if o is Dictionary and o.vehicle!=null else "send" if chosen.zone=="Fleet" else "clean")

func request(action: String) -> void:
	if pending:return
	pending=true
	describe()
	var body:={"action":action}
	if not action.ends_with("Tablets"):body.sku=chosen.variants[variation].key
	if not garage:
		body.restaurantId=current_id
		body.initialSetup=initial_setup
	if action=="send":body.route=ledger.routes[routes.selected].id
	api.post_json("/v1/character/garage" if garage else "/v1/restaurant/supplier",body,reply)

func reply(ok: bool,data: Dictionary,_code: int) -> void:
	pending=false
	if ok:
		received=Time.get_ticks_msec()
		ledger=data
		if garage:
			funds.text="Personal cash   ·   "+Store.money(data.cash)
			refresh()
		else:
			initial_setup=data.initialSetup
			funds.text="%s\n%s   ·   Sanitation %d"%[data.name,Store.money(data.cash),data.sanitation]
			update_shipments()
		if not garage and not routes.item_count:
			for r in data.routes:routes.add_item("%s   ·   Function %d"%[r.name,r.required])
		if not restored:
			restored=true
			for entry in ledger.items:
				if entry.bay!=("personal" if garage else "fleet"):continue
				focus_sku(entry.sku)
	elif _code==403:
		ledger={}
		next_arrival=0
		shipments.hide()
		funds.text="Supply access ended"
	else:
		next_arrival=0
	describe()
	if not ok:note.text=data.get("error",{}).get("message","Check connection and try again")

func refresh() -> void:
	if actors.is_empty():return
	var size:=get_viewport().get_visible_rect().size
	var room:=size.x-RAIL
	strip.size=Vector2(RAIL,size.y)
	top.position=Vector2(RAIL+20,18)
	top.size=Vector2(room-40,45)
	bottom.position=Vector2(RAIL+20,size.y-48)
	bottom.size=Vector2(room-40,34)
	var cw:=room/(1 if single else 3)
	var ch:=(size.y-188)/(1 if single else 2)
	rehearsal=single and chosen.contact
	worker.visible=rehearsal
	counter.visible=rehearsal and not chosen.variants[variation].has("shaft")
	var ppm: float=minf(cw*.776,ch*.69)/zoom
	if rehearsal:ppm=minf(cw*.49,ch*.407)/zoom
	lens.size=size.x/ppm
	lens.rotation.x=-tilt
	lens.position=lens.basis.z*12+Vector3.LEFT*RAIL*.5/ppm
	comparing.text="All six" if single else "Inspect selection"
	stop.text="Play action" if paused else "Pause action"
	for j in 3:
		pickers[j].visible=not single or j==floori(variation/2.)
		pickers[j].text=catalog.tiers[j]
		pickers[j].size=Vector2(cw,42)
		pickers[j].position=Vector2(RAIL+(0 if single else j*cw),77)
	for i in 6:
		var v: Dictionary=chosen.variants[i]
		var col:=0 if single else floori(i/2.)
		var row:=0 if single else i%2
		var shown:=not single or variation==i
		var group: Node3D=actors[i][0]
		group.visible=shown
		var cx:=RAIL+(col+.5)*cw
		var cy:=121.+(row+.5)*ch-23.
		group.position=lens.basis.x*((cx-RAIL-room*.5)/ppm)+lens.basis.y*((size.y*.5-cy)/ppm)-Vector3.UP*v.size[2]*.5/chosen.metres
		group.rotation.y=angle
		var model: Node3D=actors[i][1]
		model.position=Vector3.ZERO
		model.rotation=Vector3.ZERO
		model.scale=Vector3.ONE/chosen.metres
		if rehearsal and shown:
			group.position-=Vector3.UP*(.97-.5*v.size[2]/chosen.metres)
			group.position-=group.basis.z*.204
			worker.transform=group.transform
			counter.transform=group.transform*Transform3D(Basis.IDENTITY,Vector3(.038,.4875,.53))
			model.scale=Vector3.ONE
			contact(model)
		var b: Button=card_buttons[i]
		b.visible=shown
		b.text=v.style+"     "+Store.money(v.priceCents)
		b.add_theme_font_size_override("font_size",14)
		b.tooltip_text=""
		if chosen.bay=="personal":
			var monthly: int=v.stats.monthlyCents
			for car in ledger.get("items",[]):
				if car.sku==v.key:
					monthly=car.monthlyCents
					b.text=v.style+"     "+("Selected" if car.bay else "Owned")
			b.text+="\n+%d%% XP   ·   %s / month"%[v.stats.xpPercent,Store.money(monthly)]
			b.add_theme_font_size_override("font_size",12)
			b.tooltip_text="XP bonus for your first hour each shift"
		elif v.stats.has("form"):
			b.text+="\nForm %d  ·  Function %d  ·  Upkeep %s"%[v.stats.form,v.stats.function,Store.money(v.stats.get("monthlyCents",v.stats.get("upkeepCents",0)))]
			b.add_theme_font_size_override("font_size",12)
			b.tooltip_text="Monthly upkeep, prorated for time owned"
		elif not chosen.has("socket"):b.text+="     +%d"%v.stats[chosen.benefit]
		tint(b,i==variation)
		b.size=Vector2(minf(cw-32,247),40)
		b.position=Vector2(cx-b.size.x*.5,cy+ch*.5-19)

func reset() -> void:
	angle=-.68
	tilt=PI/6
	zoom=1.
	single=false
	refresh()

func contact(tool: Node3D) -> void:
	var pace:=sin(clock*2.7)
	var sweep:=cos(clock*2.7)
	worker.pose(0,0.)
	worker.hold(0. if counter.visible else .98)
	worker.swing_joint("Spine",Basis(Vector3.UP,pace*.138)*Basis(Vector3.RIGHT,.092+.053*pace))
	worker.orient("Head",Basis(Vector3.RIGHT,.235+.022*pace))
	error_metres=0.
	if counter.visible:
		tool.position=Vector3(.14+.126*pace,.978,.437+.046*sweep)
		tool.rotation.y=.24*pace
		var palm:=tool.position+Vector3.UP*float(chosen.variants[variation].size[2])
		error_metres=worker.grip("_L",palm,Vector3(-.04,-.023,.09))
		return
	var shaft: Array=chosen.variants[variation].shaft
	var head:=Vector3(.019+.069*sweep,0.,.566+.111*pace)
	var lean:=atan2(.297-head.z,1.154)+.19
	tool.rotation=Vector3(lean,0.,-.054*sweep)
	tool.position=head-tool.basis*Vector3(0.,0.,shaft[0])
	for side in ["_R","_L"]:
		var y:=minf(chosen.metres*.874,1.257) if side=="_R" else minf(chosen.metres*.765,1.026)
		var aim:=tool.transform*Vector3(0,y,shaft[0]-.194*(y-shaft[2]))
		var inward:=Vector3(.063,.012,.066) if side=="_R" else Vector3(-.057,-.013,.063)
		error_metres=maxf(error_metres,worker.grip(side,aim,inward))

func _process(dt: float) -> void:
	if next_arrival and not pending:
		var now:=int(ledger.now)+Time.get_ticks_msec()-received
		if now>=next_arrival:
			request("view")
		elif not chosen.is_empty():
			for item in ledger.items:
				if item.sku==chosen.variants[variation].key and item.get("arrivesAt")!=null:
					order.text="Shipping   ·   "+remaining(item.arrivesAt)
					break
	var delivery: Variant=ledger.get("order")
	if delivery is Dictionary and delivery.vehicle!=null:
		var seconds:=maxi(0,ceili((float(delivery.returnsAt)-ledger.now-Time.get_ticks_msec()+received)/1000.))
		order.text="Delivery    %02d∶%02d"%[floori(seconds/60.),seconds%60] if seconds else "Delivery complete"
		task.disabled=pending or seconds>0
	if auto:
		angle+=dt*.6
		refresh()
	if paused:return
	clock+=dt
	var u:=sin(clock*2.6)
	var v:=.5-.5*cos(clock*2.6)
	for entry in actors:
		if not entry[0].visible:continue
		var model: Node3D=entry[1]
		if rehearsal:
			contact(model)
			continue
		var action: String=chosen.motion
		model.position=Vector3.ZERO
		model.rotation=Vector3.ZERO
		match action:
			"mop","sweep","vacuum":
				model.position.z=.137*u
				model.rotation.x=-.17*u
				model.rotation.z=.079*u
			"scrub","wipe","slice","write","wash":model.position=Vector3(.116*u,.017*v,.072*cos(clock*2.6))
			"ride","drive","roll":model.position.x=.098*u
			"stir","spin":model.rotation.y=.27*u
			"pour","saute","empty","read":model.rotation.z=.42*v;model.position.y=.232*v
			"lift","serve","spray","scan","plug":model.position.y=.149*v
			"shake","sway":model.rotation.z=.081*sin(clock*5.2)
			"tap","press","drop","weigh","dispense","print","flush":model.position.y=-.034*v
			"extend":model.scale.z=(.865+.135*v)/chosen.metres
			"glow":model.rotation.y=.055*u
		for part in model.get_children():
			match str(part.name):
				"lid":part.rotation.x=-.98*v
				"drop":part.rotation.x=1.48*v
				"door":part.rotation.y=-1.14*v
				"gate":part.rotation.z=1.42*v
				"rotor":part.rotation.z=clock*(-.59 if chosen.motion=="tick" else 3.2)
				"spin":part.rotation.y=clock*3.8
				_:
					if part.name.begins_with("wheel") and action!="park":part.rotation.z=-1.35*u

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:dragging=event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(.9 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.11),.58,1.86)
			refresh()
	if event is InputEventMouseMotion and dragging:
		angle+=event.relative.x*.008
		tilt=clampf(tilt+event.relative.y*.007,.02,1.49)
		refresh()
	if event is InputEventKey and event.pressed:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			leave()
		if event.keycode==KEY_SPACE:paused=not paused;refresh()
		if event.keycode in [KEY_Q,KEY_E]:angle+=PI*.5*(-1 if event.keycode==KEY_Q else 1);refresh()

func proof(folder: String) -> void:
	paused=true
	for id in ["vesper-wedge-supercar","riviera-open-speedster","zenith-track-special","boardwalk-surf-wagon","catering-van","string-mop","scrub-sponge","upright-vacuum","street-marquee","insulated-delivery-scooter","display-roadster","open-sign","mobile-food-truck","reach-in-refrigerator","stand-mixer","produce-crate","use-string-mop","use-upright-vacuum","use-scrub-sponge"]:
		for i in matches.size():
			if matches[i].id==id.trim_prefix("use-"):
				single=id.begins_with("use-")
				if single:
					variation=2
					angle=-.98
					tilt=.23
				names.select(i)
				names.ensure_current_is_visible()
				pick(i)
				break
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder+"/"+id+".png")
	get_tree().quit()

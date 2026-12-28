extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const Town=preload("res://scripts/neighborhood.gd")
const Backdrop=preload("res://scripts/career_sky.gd")
const Portrait=preload("res://scripts/career_portrait.gd")
const Auction=preload("res://scripts/world_shop.gd")
const AuctionArt=preload("res://scripts/work_gear.gd")

const TITLES={"us":"USA","ca":"Canada","mx":"Mexico","gb":"UK","fr":"France","jp":"Japan"}
const MONTHS=["January","February","March","April","May","June","July","August","September","October","November","December"]
const BLUE=Color("114565")
const SEA=Color("007f92")
const MID=Color("466d81")
const PALE=Color("eaf6fa")
const WHITE=Color("fbfeff")
const LIME=Color("beef69")
const DEEP=Color("103957")
const AMBER=Color("ffe3a1")
const CORAL=Color("bd4a30")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
var game
var data: Dictionary
var sky: Control
var status: Label
var globe: WorldGlobe
var board
var market: Dictionary
var nation: Dictionary
var flags: Dictionary={}
var details: Control
var pick: Button
var map_button: Button
var first_home:=false
var controls: Dictionary={}
var home: Dictionary
const ServiceClock=preload("res://scripts/regional_clock.gd")
var sheet: Control
var sheet_back: Callable
var loot_card
var auction_window
var housing_window
var management:Control
var auction_until:=0
var auction_seconds:=-1
var training_view
var team_room
var must_train:=false
var region_rows: Dictionary={}
var refreshing:=false
var elapsed:=0.

func panel(parent: Control,rect: Rect2,color: Color,rad:=30,shadow:=false) -> Panel:
	var box:=Panel.new()
	var style:=UI.box(color,Color.TRANSPARENT,rad)
	style.corner_detail=16
	if shadow:
		style.shadow_size=19
		style.shadow_offset=Vector2(0,9)
		style.shadow_color=Color("07598435")
		style.border_color=Color("ffffffba")
		style.set_border_width_all(2)
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel",style)
	UI.place(parent,box,rect)
	return box

func label(parent: Control,rect: Rect2,s: String,pt:=20,color:=BLUE,weight:=660,align:=HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	return UI.text(parent,rect,s,pt,color,weight,align)

func button(parent: Control,rect: Rect2,s: String,action: Callable,fill:=WHITE,fg:=BLUE,pt:=18,icon:="",radius:=32) -> Button:
	var b:=UI.button(parent,rect,s,action,pt)
	var hover:=fill.lerp(Color("c3effc"),.39) if fill!=LIME else Color("d5ff83")
	UI.skin(b,fill,Color.TRANSPARENT,hover,radius)
	var normal:=UI.box(fill,Color.TRANSPARENT,radius)
	normal.corner_detail=14
	normal.shadow_color=Color("116d9421")
	normal.shadow_offset=Vector2(0,4)
	normal.shadow_size=5
	b.add_theme_stylebox_override("normal",normal)
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,Color("00a4c3"),radius,3))
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:b.add_theme_color_override(key,fg)
	if icon!="":
		var w:=minf(28,rect.size.y*.5)
		UI.mark(b,icon,(rect.size.x-w)*.5 if s.is_empty() and rect.size.x<100 else 20,(rect.size.y-w)*.5,w,fg)
	b.pivot_offset=rect.size*.5
	b.mouse_entered.connect(bounce.bind(b,1.025))
	b.mouse_exited.connect(bounce.bind(b,1.0))
	return b

func bounce(b: Button,amount: float) -> void:
	if b.disabled:return
	b.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(b,"scale",Vector2.ONE*amount,.13)

func mark(parent: Control,x: int,y: int,w: int,icon: String,fill: Color,tint: Color) -> void:
	panel(parent,Rect2(x,y,w,w),fill,w)
	UI.mark(parent,icon,x+w*.23,y+w*.23,w*.54,tint)

var entered_from_street:=false
var curb_report:Dictionary={}
var report_revision:=0
var resume_walk:Callable

func show_curb_report(owner_game,record:Dictionary,done:Callable) -> void:
	game=owner_game
	data=game.bootstrap
	curb_report=record
	resume_walk=done
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)
	show_recap(record)

func setup(owner_game,screen: String,arriving:=false,doorway:=false) -> void:
	entered_from_street=arriving
	game=owner_game
	data=game.bootstrap
	first_home=screen=="home_region"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var clock: Dictionary=data.world.calendar
	for c in data.world.countries:
		for r in c.regions:
			if r.id==data.character.homeRegionId:
				home=r
				nation=c
	# A walk-in uses the housing sheet as its entire screen. Don't build
	# the dashboard, character preview and controls behind the street.
	if doorway:return
	sky=Backdrop.new()
	sky.winter=clock.season=="Winter"
	sky.stage=screen=="home"
	add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls.back=UI.back_button(self,Rect2(43,35,120,54),back)
	controls.back.tooltip_text="Back to dashboard" if screen=="world" else "Back to characters"
	mark(self,179,35,54,"logo",LIME,DEEP)
	var word:=label(self,Rect2(246,29,312,64),"Rush & Revenue",35,WHITE,900)
	word.add_theme_constant_override("shadow_offset_y",3)
	word.add_theme_color_override("font_shadow_color",Color("07669566"))
	var date:="%s %d, %d"%[MONTHS[int(clock.month)-1],clock.day,clock.year]
	var event: String=clock.season
	if data.world.activeEvents.size():event=data.world.activeEvents[0].label
	if event.length()>17:event="Street Fair"
	controls.calendar=button(self,Rect2(832,35,413,54),"      "+date+"   ·   "+event,calendar,Color("155d86"),WHITE,17,"clock")
	controls.calendar.tooltip_text="Finances, weekly checks and monthly statement"
	if data.world.activeEvents.size():
		var id: String=data.world.activeEvents[0].id
		if id in ["winter-lights","spring-garden","street-fair-week","autumn-harvest"]:
			var path:="res://runtime3d/data/event-"+id+".bin"
			if FileAccess.file_exists(path):
				var icon:=Image.new()
				if icon.load_png_from_buffer(FileAccess.get_file_as_bytes(path))==OK:
					var emblem:=TextureRect.new()
					emblem.texture=ImageTexture.create_from_image(icon)
					emblem.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
					emblem.mouse_filter=Control.MOUSE_FILTER_IGNORE
					for child in controls.calendar.get_children():child.hide()
					UI.place(controls.calendar,emblem,Rect2(12,5,44,44))
	controls.style=button(self,Rect2(1262,35,218,54),"      "+str(data.character.name),game.show_character,WHITE,BLUE,18,"hanger")
	controls.style.clip_text=true
	controls.style.tooltip_text="Appearance and wardrobe"
	if screen!="world":
		var close:=button(self,Rect2(1498,35,54,54),"",game.quit_game,WHITE,BLUE,18,"exit")
		close.tooltip_text="Exit and save"
	if screen=="home":
		dashboard()

	else:world()
	status=label(self,Rect2(80,104,700,32),"",17,DEEP,800,CENTER)
	game.status_label=status
	if not arriving and data.career.notice!="":call_deferred("calendar")
	modulate.a=0
	create_tween().tween_property(self,"modulate:a",1.,.23)

func back(from_escape:=false) -> void:
	if is_instance_valid(sheet):
		if sheet_back.is_valid():sheet_back.call()
		else:dismiss()
	elif must_train:
		if not refreshing:game.show_title()
	elif controls.has("destinations") and management.visible:
		controls.destinations.pressed.emit()
	elif controls.has("destinations") and game.get("car_context"):
		game.choose_trip({"kind":"roam","regionId":game.car_context.regionId},Callable())
	elif is_instance_valid(globe) and not first_home:game.navigate_back()
	elif from_escape:
		# The career dashboard sits above normal play. Escape resumes it.
		if controls.has("go_home"):game.enter_residence()
	else:confirm_switch()

func _process(delta: float) -> void:
	# A calendar rollover must not discard a home layout or a pending sale.
	if is_instance_valid(housing_window):return
	if auction_until>0:tick_auction()
	elapsed+=delta
	if elapsed<30 or refreshing or not is_inside_tree():return
	elapsed=0
	refreshing=true
	game.api.get_json("/v1/world",func(ok: bool,result: Dictionary,_code: int):
		refreshing=false
		if not ok or is_instance_valid(housing_window):return
		if result.calendar!=data.world.calendar:
			game.load_bootstrap()
			return
		var clocks:={}
		for country in result.countries:
			for r in country.regions:clocks[r.id]=r
		var service_changed:=false
		for country in data.world.countries:
			for r in country.regions:
				if not clocks.has(r.id):continue
				var updated: Dictionary=clocks[r.id]
				# The local economy can close a venue while the worker is home.
				# Only react to its disappearance so a missing listing cannot loop.
				var job=data.get("employment")
				if job and controls.has("work") and not sheet and r.id==job.regionId and r.sites!=updated.sites:
					var employer:=func(site):return site.id==job.restaurantId
					if r.sites.any(employer) and not updated.sites.any(employer):
						game.refresh_employer()
						return
				if updated.get("service",{})!=r.get("service",{}) or updated.sites!=r.sites:
					r.service=updated.get("service",{})
					r.sites=updated.sites
					r.market=updated.market
					service_changed=true
		if not service_changed:return
		if is_instance_valid(details):choose(market)
		if is_instance_valid(controls.get("local_clock")):show_local_clock()
		if is_instance_valid(team_room):team_room.refresh_forecast())

func show_local_clock() -> void:
	var service: Dictionary=home.get("service",{})
	controls.local_clock.text=ServiceClock.headline(service) if service else "MY CAREER"
	controls.local_clock.mouse_filter=Control.MOUSE_FILTER_STOP
	controls.local_clock.tooltip_text=ServiceClock.details(service)

func world() -> void:
	globe=WorldGlobe.new()
	globe.set_countries(data.world.countries)
	globe.country_selected.connect(show_nation)
	globe.region_selected.connect(choose)
	UI.place(self,globe,Rect2(0,100,885,676))
	for i in 2:
		var zoom:=button(self,Rect2(42,526+i*62,50,50),"",globe.magnify.bind(1.22 if i==0 else .82),WHITE,SEA,18,["plus","minus"][i])
		zoom.tooltip_text=["Zoom in","Zoom out"][i]
	var strip:=panel(self,Rect2(53,781,787,77),WHITE,39,true)
	var left:=12
	for id in WorldGlobe.ORDER:
		var found: Array=data.world.countries.filter(func(c):return c.id==id and not c.regions.is_empty())
		if found.is_empty():continue
		var width:=107 if id in ["us","gb"] else 134
		var tab:=button(strip,Rect2(left,10,width,56),"",show_nation.bind(found[0]))
		UI.flag(tab,id,15,18)
		label(tab,Rect2(54,0,width-54,56),TITLES[id],16,BLUE,770)
		flags[id]=tab
		left+=width+2
	panel(self,Rect2(884,126,662,730),WHITE,48,true)
	label(self,Rect2(931,156,545,32),"YOUR FIRST ADDRESS" if first_home else "REGIONAL MAP",15,SEA,900)
	label(self,Rect2(928,189,593,68),"Choose your region" if first_home else "Regional directory",46,BLUE,900)

	map_button=button(self,Rect2(1300,270,201,46),"     District map",toggle,PALE,SEA,17,"owner")
	pick=button(self,Rect2(927,743,573 if first_home else 349,78),"",commit,LIME,DEEP,23 if first_home else 20,"check")
	controls.pick=pick
	if not first_home:
		controls.Homes=button(self,Rect2(1292,743,208,78),"      Shop homes",open_housing,AMBER,DEEP,20,"home")
		controls.Homes.tooltip_text="Compare homes for rent or sale in the selected region"
	if nation.is_empty():
		for entry in data.world.countries:
			if entry.id=="us":nation=entry
	show_nation(nation)
	if not home.is_empty():choose(home)

func show_nation(entry: Dictionary) -> void:
	nation=entry
	for id in flags:
		UI.skin(flags[id],Color("c3f3dc") if nation.id==id else WHITE,Color.TRANSPARENT,Color("daf2fa"),30)
	var selection: Dictionary=entry.regions[0]
	for r in entry.regions:
		if r.id==data.character.homeRegionId:selection=r
	globe.show_country(nation.id,selection.id)
	choose(selection)

func toggle() -> void:
	if is_instance_valid(sheet):
		dismiss()
		return
	open_district(market,"World map")

func open_district(region: Dictionary,back_label: String) -> void:
	var parent:=overlay()
	board=preload("res://scripts/district_explorer.gd").new()
	UI.place(parent,board,Rect2(0,0,1600,900))
	board.setup(self,region,back_label)
	sheet_back=board.go_back

func open_housing(region:="",owner_id:="",directory:=false,crossing:Dictionary={}) -> void:
	if first_home or is_instance_valid(sheet):return
	var parent:=overlay()
	# Keep Tab and gamepad navigation inside the active screen.
	var underneath:Array[Control]=[]
	for child in get_children():
		if child is Control and child!=parent and child.visible:
			underneath.append(child)
			child.hide()
	housing_window=preload("res://scripts/housing_market.gd").new()
	UI.place(parent,housing_window,Rect2(0,0,1600,900))
	sheet_back=housing_window.back
	housing_window.closed.connect(func(refresh:bool):
		if refresh or (controls.has("destinations") and not game.get("car_context")):
			game.load_bootstrap(false,{},market.id if is_instance_valid(globe) else "")
			return
		if not controls.has("back"):
			game.show_home()
			return
		housing_window=null
		for child in underneath:
			if is_instance_valid(child):child.show()
		if controls.Homes.is_visible_in_tree():controls.Homes.grab_focus()
		elif controls.has("go_home"):controls.go_home.grab_focus()
		dismiss())
	var region_id:String=market.id if is_instance_valid(globe) else home.id
	if not is_instance_valid(globe) and data.get("housing"):region_id=data.housing.regionId
	housing_window.setup(self,region if region else region_id,crossing)
	if crossing:return
	if owner_id:housing_window.enter_address(owner_id)
	elif directory:housing_window.open_directory()

func choose(entry: Dictionary) -> void:
	market=entry
	globe.region_id=entry.id
	globe.queue_redraw()

	# A clock refresh can arrive while the district map or another sheet is
	# open. Preserve this layer's draw and mouse order across every refresh.
	if not is_instance_valid(details):
		details=Control.new()
		details.mouse_filter=Control.MOUSE_FILTER_IGNORE
		UI.place(self,details,Rect2(927,265,573,470))
	else:
		for child in details.get_children():
			details.remove_child(child)
			child.queue_free()
	UI.flag(details,nation.id,6,14,39)
	label(details,Rect2(61,1,300,53),nation.name,25,BLUE,790)
	for col in [["Region",22,220],["Traffic",240,89],["Expenses",330,99],["For sale",430,94]]:
		label(details,Rect2(col[1],70,col[2],27),col[0],16,MID,700,HORIZONTAL_ALIGNMENT_LEFT if col[0]=="Region" else CENTER)
	region_rows.clear()
	var y:=106
	for r in nation.regions:
		var on: bool=r.id==market.id
		var tile:=button(details,Rect2(0,y,573,63),"",choose.bind(r))
		region_rows[r.id]=tile
		UI.skin(tile,Color("d7f7ee") if on else PALE,Color("21b597") if on else Color.TRANSPARENT,Color("c3efe9"),23)
		var service: Dictionary=r.get("service",{})
		label(tile,Rect2(22,3,221,32),r.name,20,BLUE,800)
		label(tile,Rect2(22,33,221,24),str(service.get("localTime",""))+"   ·   "+str(service.get("label","")),15,SEA,700)
		tile.tooltip_text=ServiceClock.details(service)
		for col in [[Town.level(int(r.demand),80,93),240,89],[Town.level(int(r.costIndex),65,82),330,99],[Town.listings(r).size(),430,94]]:
			label(tile,Rect2(col[1],0,col[2],63),str(col[0]),17,SEA if on else BLUE,780,CENTER)
		if on:UI.mark(tile,"check",528,19,24,SEA)
		y+=74
	var count:int=entry.sites.filter(func(h):return h.npc).size()
	var foot:=panel(details,Rect2(0,338,573,118),Color("edf6fe"),25)
	label(foot,Rect2(21,9,535,38),"%d NPC rivals   ·   %d restaurants open"%[count,entry.sites.filter(func(h):return h.serving).size()],19,BLUE,800)
	var hint:=label(foot,Rect2(21,47,535,58),ServiceClock.forecast(entry.get("service",{})),17,MID,550)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	pick.text="    "+("Settle in "+market.name if first_home else "Browse restaurants")

func commit() -> void:
	if first_home:game.set_home_region(market.id)
	else:toggle()

func money(cents: float) -> String:
	var whole:=str(floori(absf(cents)/100.))
	for pos in range(whole.length()-3,0,-3):whole=whole.insert(pos,",")
	return ("−" if cents<0 else "")+"$"+whole+".%02d"%(int(absf(cents))%100)

func open_stock(house: String) -> void:
	if is_instance_valid(game.menu_window):return
	var supplier := preload("res://scripts/protein_orders.gd").new()
	game.menu_window = supplier
	game.add_child(supplier)
	supplier.setup(game,house)

func refresh_treasury() -> void:
	if is_instance_valid(controls.get("treasury")):
		controls.treasury.text = "Treasury %s   ·   Loan %s"%[money(data.ownedRestaurants[0].treasuryCents),money(data.career.debtCents)]

func refresh_loot() -> void:
	if curb_report:return
	var pending: Array=data.get("lootOffers",[])
	if pending.is_empty():
		if controls.has("loot"):controls.loot.hide()
		return
	if not controls.has("loot"):
		controls.loot=button(self,Rect2(570,35,238,54),"",show_loot,LIME,DEEP,19,"bag")
	controls.loot.text="     Shift loot   ·   %d"%pending.size()
	controls.loot.tooltip_text="Review offers from your last shift"

func show_auction_offer(offer: Dictionary) -> void:
	if not is_inside_tree() or not offer.get("item"):return
	data.worldShop=offer
	auction_until=Time.get_ticks_msec()+maxi(0,int(offer.endsAt)-int(offer.serverTime))
	auction_seconds=-1
	if not controls.has("auction"):
		var tile:=panel(management,Rect2(43,246,253,319),WHITE,32,true)
		label(tile,Rect2(10,11,233,30),"AUCTION  ·  GEAR & HOME",14,Color("7435ac"),870,CENTER)
		panel(tile,Rect2(16,46,221,116),Color("f3ebfc"),22)
		controls.prize=AuctionArt.icon(tile,offer.item,Rect2(58,46,137,116))
		controls.prize_name=label(tile,Rect2(12,166,229,51),"",18,DEEP,830,CENTER)
		controls.prize_name.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		controls.auction_time=label(tile,Rect2(10,215,233,30),"",17,MID,710,CENTER)
		controls.auction=button(tile,Rect2(16,253,221,49),"",open_auction,AMBER,DEEP,17)
	controls.prize.texture=AuctionArt.thumbnail(offer.item)
	controls.prize_name.text=offer.item.name
	controls.auction.text="View   ·   Bid at Lv %d"%offer.levelRequired if offer.level<offer.levelRequired else ("Your bid   "+money(offer.bidCents) if offer.bidCents else "View & bid")
	tick_auction()

func tick_auction() -> void:
	var seconds:=maxi(0,ceili((auction_until-Time.get_ticks_msec())/1000.0))
	if auction_seconds==seconds:return
	auction_seconds=seconds
	controls.auction_time.text=Auction.countdown(seconds) if seconds else "Refreshing…"
	if seconds>0:return
	auction_until=0
	game.api.get_json(Auction.PATH,func(ok: bool,result: Dictionary,_code: int):
		if not is_inside_tree():return
		if ok and result.get("item"):show_auction_offer(result)
		else:
			controls.auction_time.text="Auction unavailable"
			get_tree().create_timer(30.).timeout.connect(tick_auction)
			auction_seconds=-1)

func open_auction() -> void:
	if is_instance_valid(sheet):return
	var parent:=overlay()
	auction_window=Auction.new()
	UI.place(parent,auction_window,Rect2(0,0,1600,900))
	auction_window.refreshed.connect(show_auction_offer)
	auction_window.setup(game.api,data.inventory,data.character.activeRoleId,money,dismiss)

func dashboard() -> void:
	management=Control.new()
	management.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(self,management,Rect2(0,0,1600,900))
	refresh_loot()
	var chara: Dictionary=data.character
	var job=data.employment
	var business=data.ownedRestaurants[0] if data.ownedRestaurants.size() else null
	var has_business: bool=business!=null
	if ResourceLoader.exists("res://runtime3d/wardrobe.gd"):
		var figure:=Portrait.new()
		UI.place(self,figure,Rect2(188,96,481,620))
		figure.setup(chara.appearance)
	move_child(management,-1)
	if data.get("worldShop"):show_auction_offer(data.worldShop)
	var tag:=panel(self,Rect2(217,676,424,103),WHITE,38,true)
	mark(tag,13,23,56,"player",LIME,BLUE)
	label(tag,Rect2(81,5,301,38),chara.name,26,BLUE,840)
	label(tag,Rect2(82,39,309,28),"%s   ·   Lv %d"%[chara.training.classLabel,chara.level],16,SEA)
	var upkeep: Dictionary=chara.get("personalUpkeep",{})
	var monthly:=money(upkeep.get("totalCents",0))
	controls.upkeep=label(tag,Rect2(82,65,322,27),"Upkeep   "+monthly+" / month",16,BLUE,740)
	controls.upkeep.mouse_filter=Control.MOUSE_FILTER_PASS
	controls.upkeep.tooltip_text="Includes owned cars, clothing and items in inventory. Charged at month-end for time owned."
	if upkeep.has("projectedCents"):
		controls.upkeep.tooltip_text+="\nEstimated for this month    "+money(upkeep.projectedCents)
	var right:=panel(management,Rect2(819,196,699,622),WHITE,42,true)
	right.scale=Vector2(1.,.934)
	controls.local_clock=label(right,Rect2(44,28,355,31),"",16,SEA,830)
	show_local_clock()
	label(right,Rect2(42,61,354,54),home.name,34,DEEP,850)
	label(right,Rect2(410,28,246,31),"SHARED CASH",16,SEA,830,HORIZONTAL_ALIGNMENT_RIGHT)
	controls.shared_cash=label(right,Rect2(393,61,263,54),money(chara.cashCents),31,DEEP,840,HORIZONTAL_ALIGNMENT_RIGHT)
	var work:=panel(right,Rect2(34,135,631,168),Color("e0f8f3"),32)
	mark(work,26,26,66,"chef" if job==null else str(job.roleId),Color("a3ebdd"),BLUE)
	var closure=data.get("employerClosure") if not job else null
	var heading:String=job.restaurantName if job else "Work with friends"
	var job_info: String="Start a crew, join one or find a job" if not job else str(job.roleId).capitalize()+"   ·   %.1f rating"%job.rating
	if closure:
		heading=closure.restaurantName+" closed"
		job_info=closure.reason
	var width:=UI.font(850).get_string_size(heading,HORIZONTAL_ALIGNMENT_LEFT,-1,27).x
	var size_pt:=clampi(floori(27*493/maxf(width,1.)),18,27)
	controls.job_title=label(work,Rect2(108,15,493,43),heading,size_pt,BLUE,850)
	if job and job.roleId=="host-busser":job_info=job_info.replace("Host Busser","Host / Busser")
	controls.job_info=label(work,Rect2(109,55,500,30),job_info,17,MID,590)
	if job:
		var can_order: bool = job.roleId=="chef" and (not has_business or job.restaurantId!=business.id)
		controls.work=button(work,Rect2(22,97,135 if can_order else 215,52),"Go to work",game.clock_in_to_job.bind(job),LIME,BLUE,18)
		controls.team=button(work,Rect2(168,97,149,52) if can_order else Rect2(248,97,225,52),"Group up",open_team)
		if can_order:
			controls.chef_stock=button(work,Rect2(328,97,145,52),"Kitchen stock",open_stock.bind(job.restaurantId),WHITE,SEA,17)
		button(work,Rect2(484,97,124,52),"Quit job",confirm_quit,WHITE,CORAL)
	else:
		controls.team=button(work,Rect2(25,98,284,51),"Group up",open_team,LIME,BLUE,19,"player")
		controls.work=button(work,Rect2(320,98,285,51),"Find work",game.show_find_work,WHITE,BLUE,19,"arrow")
	var shop:=panel(right,Rect2(34,320,631,170),Color("fff3da"),32)
	mark(shop,26,26,66,"owner",AMBER,BLUE)
	label(shop,Rect2(108,15,493,43),business.name if has_business else "Open a restaurant",27,BLUE,850)
	var caption:="%d available sites   ·   %.1f%% annual loan rate"%[int(home.capacity)-int(home.restaurantCount),data.career.aprBps/100.]
	if has_business:caption="Treasury %s   ·   Loan %s"%[money(business.treasuryCents),money(data.career.debtCents)]
	controls.treasury=label(shop,Rect2(108,55,506,30),caption,17,MID,600)
	if has_business:
		controls.owner=button(shop,Rect2(19,98,161,53),"My restaurant",game.navigate_to.bind(game.show_my_restaurant),AMBER,BLUE,17)
		controls.edit_menu=button(shop,Rect2(189,98,119,53),"Edit menu",game.open_menu.bind(business.id),WHITE,SEA,17)
		controls.stock=button(shop,Rect2(317,98,144,53),"Kitchen stock",open_stock.bind(business.id),WHITE,SEA,17)
		controls.hours=button(shop,Rect2(470,98,141,53),"Open today" if data.opening.open else "Closed today",hours,WHITE,BLUE,17)
		controls.hours.tooltip_text="Edit opening days and date overrides"
	else:
		controls.owner=button(shop,Rect2(25,98,580,53),"Browse properties",game.navigate_to.bind(game.show_found_restaurant),AMBER,BLUE,19,"arrow")
	var weeks:=int(data.career.streak)
	var limit:=int(data.career.get("limit",12))
	var risk:="No restrictions"
	if weeks:risk="Account   ·   %d/%d weeks without funds"%[weeks,limit]
	if weeks>=limit:risk="Account   ·   Bankruptcy"
	controls.finance=button(right,Rect2(35,508,630,80),"",calendar,Color("ffefe3") if weeks else PALE,BLUE,18,"manager")
	label(controls.finance,Rect2(68,9,136,32),"Finances",19,BLUE,790)
	label(controls.finance,Rect2(206,9,352,32),risk,16,CORAL if weeks else MID,730,HORIZONTAL_ALIGNMENT_RIGHT)
	var clock:Dictionary=data.world.calendar
	var detail:="Monthly statement   ·   %s %d"%[MONTHS[int(clock.month)-1],clock.year]
	if weeks:detail="Earn money with any character to clear penalties."
	label(controls.finance,Rect2(68,41,492,27),detail,16,MID,620)
	controls.finance.tooltip_text="View current restrictions, next weekly check and monthly statement"
	UI.mark(controls.finance,"right",575,26,28,SEA)
	var tray:=panel(management,Rect2(38,795,1524,83),WHITE,42,true)
	var entries: Array=[
		["World","earth",game.navigate_to.bind(game.show_market_screen)],
		["Homes","home",open_housing],
		["Skills","player",game.show_skills],
		["Settings","info",settings]]
	if data.get("lastShiftReport"):
		entries.insert(1,["Last shift","clock",show_last_shift])
	var stride:=1500.0/entries.size()
	for i in entries.size():
		var item: Array=entries[i]
		var title: String="Inventory" if item[0]=="Gear" else item[0]
		controls[item[0]]=button(tray,Rect2(16+i*stride,11,stride-10,60),"    "+title,item[2],PALE,BLUE,18,item[1])
	if data.get("housing"):
		controls.Homes.text="     My home"
		var tenure:={"rent":"Renting","own":"Owned","family":"Living with parents"}
		controls.Homes.tooltip_text="%s in %s   ·   %s"%[data.housing.name,data.housing.regionName,tenure.get(data.housing.tenure,"")]
	else:controls.Homes.tooltip_text="Compare nearby rentals and homes for sale"
	if game.get("car_context"):
		var routes:=preload("res://scripts/destinations.gd").new()
		UI.place(self,routes,Rect2(0,0,1600,900))
		routes.setup(self,management)
	elif game.has_method("enter_residence"):
		controls.go_home=button(management,Rect2(819,113,338,66),"      Enter home",game.enter_residence,WHITE,BLUE,21,"home")
		controls.outside=button(management,Rect2(1170,113,348,66),"      Step outside",game.leave_residence,LIME,BLUE,21,"car")

func crew(id: String) -> void:
	var b:=preload("res://scripts/crew_board.gd").new()
	add_child(b)
	b.open_board(game.api,id)

func modal(title: String,dimensions:=Vector2(728,664),on_back:=Callable()) -> Panel:
	dismiss()
	if controls.has("back"):controls.back.hide()
	sheet_back=on_back
	sheet=Control.new()
	UI.place(self,sheet,Rect2(0,0,1600,900))
	var shade:=button(sheet,Rect2(0,0,1600,900),"",back)
	shade.focus_mode=FOCUS_NONE
	shade.mouse_default_cursor_shape=Control.CURSOR_ARROW
	UI.skin(shade,Color("092b4a94"),Color.TRANSPARENT,Color("092b4a94"),0)
	var pad:=panel(sheet,Rect2((Vector2(1600,900)-dimensions)*.5,dimensions),WHITE,42,true)
	pad.mouse_filter=Control.MOUSE_FILTER_STOP
	controls.dismiss=UI.back_button(pad,Rect2(35,30,120,52),back)
	label(pad,Rect2(172,25,dimensions.x-204,62),title,34,DEEP,870)
	return pad

func dismiss(open_gear:=false) -> void:
	if is_instance_valid(housing_window):return
	if must_train and is_instance_valid(sheet):return
	if is_instance_valid(auction_window) and auction_window.busy:return
	auction_window=null
	var was_offer:=is_instance_valid(loot_card)
	if was_offer:
		if loot_card.busy:return
		if loot_card.results and not curb_report:
			# Reload the draft revision, upkeep and account wallet together.
			var focus: Dictionary={}
			if open_gear and loot_card.result=="buy":
				focus={"role":loot_card.offer.roleId,"item":loot_card.item.id,"character":data.character.id}
			game.load_bootstrap(false,focus)
		loot_card=null
	if is_instance_valid(sheet):
		remove_child(sheet)
		sheet.queue_free()
		sheet=null
		sheet_back=Callable()
		if curb_report:
			report_revision+=1
			_resume_report.call_deferred(was_offer,report_revision)
		if controls.has("back"):controls.back.show()
		if entered_from_street:
			entered_from_street=false
			if game.recap or data.career.notice:game.show_home.call_deferred()
		if is_instance_valid(status):game.status_label=status

func _resume_report(was_offer:bool,revision:int) -> void:
	# Switching to offers also dismisses the previous sheet. Wait for the
	# replacement before deciding whether to give the street back its input.
	if revision!=report_revision or is_instance_valid(sheet) or not is_inside_tree():return
	if was_offer:show_recap(curb_report)
	elif resume_walk.is_valid():resume_walk.call()

func paragraph(parent: Control,y: int,s: String,h:=65,fg:=MID) -> Label:
	var l:=label(parent,Rect2(44,y,640,h),s,18,fg,580)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return l

func _weekly_finances(box:Panel,info:Dictionary) -> void:
	var funds:=int(info.get("accountCents",data.character.cashCents))
	var weeks:=int(info.streak)
	var limit:=int(info.get("limit",12))
	var capped:=weeks>=limit
	var state:Dictionary=info.get("hardship",{})
	label(box,Rect2(44,102,386,41),"Shared cash   "+money(funds),23,BLUE,810)
	var duration:="%d weeks without funds"%limit if capped else "%d / %d weeks without funds"%[weeks,limit]
	label(box,Rect2(420,102,403,41),duration,19,CORAL if weeks else SEA,780,HORIZONTAL_ALIGNMENT_RIGHT)
	var step:=780./limit
	for i in limit:panel(box,Rect2(44+i*step,150,step-6,13),CORAL if i<weeks else Color("d2e6ef"),7)
	label(box,Rect2(44,169,480,34),"Every character can spend the full balance.",17,MID,680)
	if not capped and info.get("nextWeekAt"):
		# Server checkpoints fall at New York midnight, on the same UTC date.
		var day:=Time.get_date_dict_from_unix_time(floori(info.nextWeekAt/1000.))
		var check:="Next check   %s %d, %d"%[MONTHS[int(day.month)-1],day.day,day.year]
		label(box,Rect2(520,169,303,34),check,17,MID,680,HORIZONTAL_ALIGNMENT_RIGHT)
	var restrictions:Array=state.get("active",[]).duplicate()
	restrictions.erase("Bankruptcy")
	var active:="   ·   ".join(restrictions)
	var effects:=panel(box,Rect2(39,210,792,143),Color("fff1df") if weeks else Color("e0f8f3"),23)
	var heading:="Account restrictions" if active else "No current restrictions"
	if capped:heading="Bankruptcy   ·   Maximum restrictions"
	label(effects,Rect2(23,9,741,31),heading,19,BLUE,800)
	var current:=active if active else "Keep shared cash above $0 to avoid penalties."
	var description:=label(effects,Rect2(23,41,744,57),current,17,MID,610)
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var upcoming:="Earn money with any character to lift restrictions for everyone."
	if not capped:upcoming="Week %d   ·   %s"%[weeks+1,state.get("next","Weekly balance check")]
	label(effects,Rect2(23,100,742,33),upcoming,18,CORAL if weeks else SEA,780)
	var policy:="Restaurant funds are separate. Penalties increase each week the account stays at $0. Earnings from any character clear restrictions for everyone. You keep all characters, gear, progress and restaurants."
	if capped:policy="Keep playing with all your characters, gear, progress and restaurants intact. Restaurant funds are separate from shared cash."
	var rules:=label(box,Rect2(44,358,778,91),policy,17,BLUE,620)
	rules.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func calendar() -> void:
	var clock: Dictionary=data.world.calendar
	var info: Dictionary=data.career
	var box:=modal("Finances   ·   "+MONTHS[int(clock.month)-1]+" "+str(int(clock.year)),Vector2(870,720))
	_weekly_finances(box,info)
	var title: String=clock.season
	var detail: String="Regional demand follows the local market."
	if data.world.activeEvents.size():
		var event: Dictionary=data.world.activeEvents[0]
		title=event.label+"   ·   +%d demand"%event.modifiers.demand
		detail=event.description
	var notice: String=info.notice
	if data.opening and data.opening.recent.size() and not notice:
		var report: Dictionary=data.opening.recent[0]
		var flavor: String={"npc":"NPC service","crew":"Team shift","closed":"Closed"}[report.source]
		title=report.date+"   ·   "+flavor+"   ·   "+money(report.revenue-report.expenses-report.passive)
		detail="%d guests   ·   Sales %s   ·   Operating %s   ·   Upkeep %s"%[report.covers,money(report.revenue),money(report.expenses),money(report.passive)]
	label(box,Rect2(44,452,352,30),"Debt   %s   ·   %.2f%% APR"%[money(info.debtCents),info.aprBps/100.],16,SEA,710)
	label(box,Rect2(405,452,418,30),"Statement closes %s %d, New York time"%[MONTHS[int(clock.month)-1],clock.monthDays],16,MID,620,HORIZONTAL_ALIGNMENT_RIGHT)
	var strip:=panel(box,Rect2(39,491,792,113),PALE if not notice else AMBER,24)
	label(strip,Rect2(22,8,746,33),title if not notice else "Career update",20,BLUE,820)
	var body:=label(strip,Rect2(22,38,746,67),detail if not notice else notice,16,MID,630)
	body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	controls.done=button(box,Rect2(43,627,784,58),"Got it",func():
		if notice:
			game.api.post_json("/v1/career/acknowledge",{},func(ok: bool,_d: Dictionary,_code: int):
				if ok:info.notice="")
		dismiss()
	,LIME)

func confirm_quit() -> void:
	var box:=modal("Leave your job?")
	paragraph(box,123,"You will leave "+str(data.employment.restaurantName)+". You keep your earnings, gear and skills.")
	button(box,Rect2(44,277,639,60),"Keep job",dismiss,LIME)
	button(box,Rect2(44,358,639,60),"Leave job",func():
		game.api.post_json("/v1/character/quit-job",{},func(ok: bool,_d: Dictionary,_code: int):
			if ok:game.load_bootstrap())
	,PALE,CORAL)

func settings() -> void:
	var box:=modal("Career settings",Vector2(728,541))
	paragraph(box,91,"Character edits save on confirmation. Service progress saves automatically.",61)
	controls.graphics=button(box,Rect2(44,147,310,54),"Graphics & sound",show_graphics,PALE)
	controls.characters=button(box,Rect2(372,147,310,54),"Switch character",confirm_switch.bind(settings),PALE)
	controls.title=button(box,Rect2(44,211,638 if game.desktop_career else 310,58),"Return to title",game.show_title,PALE)
	if not game.desktop_career:button(box,Rect2(372,211,310,58),"Log out",game.log_out,PALE)
	paragraph(box,288,"Starting over clears this character’s business, home, furniture, job, skills, gear and vehicles. Other characters keep the account balance.",120,CORAL)
	controls.reset=button(box,Rect2(44,440,638,58),"Start from scratch…",confirm_reset,PALE,CORAL)

func show_graphics() -> void:
	# Uncover the live character portrait while adjusting its appearance.
	var previous:=sheet
	previous.hide()
	game.show_graphics()
	game.video_panel.dismissed.connect(func():
		if is_instance_valid(previous) and sheet==previous:
			previous.show()
			controls.graphics.grab_focus(),CONNECT_ONE_SHOT)

func confirm_switch(previous:=Callable()) -> void:
	var box:=modal("Switch character?",Vector2(660,204),previous)
	controls.keep_playing=button(box,Rect2(39,113,284,56),"Cancel" if previous.is_valid() else "Keep playing",back,LIME)
	controls.confirm_switch=button(box,Rect2(337,113,284,56),"Switch character",game.show_roster,PALE)
	controls.keep_playing.grab_focus()

func confirm_reset() -> void:
	var box:=modal("Reset this career?",Vector2(728,664),settings)
	paragraph(box,113,"You’ll permanently lose this character’s home, furniture, restaurant and progress. Type START OVER to confirm.",114,CORAL)
	var name_entry:=LineEdit.new()
	name_entry.placeholder_text="START OVER"
	UI.place(box,name_entry,Rect2(44,247,639,62))
	var notice:=paragraph(box,330,"",100,CORAL)
	var confirm:=button(box,Rect2(44,459,639,57),"Erase this career and restart",func():
		game.api.post_json("/v1/career/reset",{"generation":data.career.generation,"confirm":name_entry.text},func(ok: bool,_d: Dictionary,_code: int):
			if ok:game.load_bootstrap()
			else:notice.text=game.status_label.text)
	,Color("ffdbcb"),CORAL)
	confirm.disabled=true
	name_entry.text_changed.connect(func(value: String):confirm.disabled=value!="START OVER")
	button(box,Rect2(44,535,639,57),"Keep my career",settings,LIME)

var week_mask:=127
var custom_days: Dictionary={}
var month_offset:=0
var planner: Panel
var grid: Control
var schedule_error: Label
var day_buttons: Dictionary={}
var week_buttons: Array[Button]=[]

func hours() -> void:
	week_mask=int(data.opening.week)
	custom_days=data.opening.exceptions.duplicate()
	month_offset=0
	planner=modal("Opening days")
	schedule_error=paragraph(planner,80,"",54)
	schedule_error.add_theme_font_size_override("font_size",16)
	controls.save_hours=button(planner,Rect2(43,584,641,56),"Save opening days",save_hours,LIME)
	render_calendar()

func switch_week(day: int) -> void:
	week_mask=week_mask^(1<<day)
	for key in custom_days.keys():
		if (int(key)+3)%7==day:custom_days.erase(key)
	render_calendar()

func switch_date(day: int,enabled: bool) -> void:
	if custom_days.has(str(day)):custom_days.erase(str(day))
	else:custom_days[str(day)]=not enabled
	render_calendar()

func render_calendar() -> void:
	if is_instance_valid(grid):
		grid.get_parent().remove_child(grid)
		grid.queue_free()
	grid=Control.new()
	UI.place(planner,grid,Rect2(43,137,642,444))
	schedule_error.text="Pick weekly days or change a date. NPCs run one hour on open days you miss. Closed days pay only fixed costs."
	week_buttons.clear()
	day_buttons.clear()
	for i in 7:
		var on: bool=bool(week_mask&(1<<i))
		var title: String=["Mon","Tue","Wed","Thu","Fri","Sat","Sun"][i]
		var b:=button(grid,Rect2(i*93,0,83,44),title,switch_week.bind(i),LIME if on else PALE,BLUE,17)
		b.tooltip_text=("Open" if on else "Closed")+" every "+title
		week_buttons.append(b)
	var clock: Dictionary=data.world.calendar
	var m:=int(clock.period)+month_offset
	var month:=m%12+1
	var year:=floori(m/12.0)
	var start:=floori(Time.get_unix_time_from_datetime_dict({"year":year,"month":month,"day":1})/86400.)
	var first: int=(start+3)%7
	if month_offset>0:button(grid,Rect2(4,63,66,43),"‹",func():month_offset-=1;render_calendar(),PALE,BLUE,24)
	if month_offset<12:button(grid,Rect2(571,63,66,43),"›",func():month_offset+=1;render_calendar(),PALE,BLUE,24)
	label(grid,Rect2(85,58,474,53),MONTHS[month-1]+" "+str(year),23,DEEP,830,CENTER)
	for i in 31:
		var day:=start+i
		if Time.get_date_dict_from_unix_time(day*86400).month!=month:break
		var slot:=first+i
		var on: bool=custom_days.get(str(day),bool(week_mask&(1<<((day+3)%7))))
		var locked: bool=day<int(clock.ordinal) or day>int(clock.ordinal)+365
		var rect:=Rect2((slot%7)*93,120+floori(slot/7.)*47,83,40)
		if locked:
			label(grid,rect,str(i+1),16,Color("8aa2b0"),600,CENTER)
			continue
		var text:=str(i+1)+(" *" if custom_days.has(str(day)) else "")
		var day_button:=button(grid,rect,text,switch_date.bind(day,on),Color("b5efd8") if on else Color("e3eaf1"),BLUE if on else MID,17)
		day_buttons[day]=day_button
		if day==int(clock.ordinal):
			day_button.get_theme_stylebox("normal").border_color=SEA
			day_button.get_theme_stylebox("normal").set_border_width_all(3)
		day_button.tooltip_text="Open" if on else "Closed"
	label(grid,Rect2(0,406,640,32),"Green   Open       •       Gray   Closed       •       *   Date override",16,MID,690,CENTER)

func save_hours() -> void:
	var route: String="/v1/restaurants/%s/schedule"%data.ownedRestaurants[0].id
	controls.save_hours.disabled=true
	game.api.put_json(route,{"week":week_mask,"today":data.opening.today,"exceptions":custom_days},func(ok: bool,result: Dictionary,_c: int):
		if ok:
			data.opening=result
			game.show_home()
		elif is_instance_valid(schedule_error):
			schedule_error.text=game.status_label.text
			controls.save_hours.disabled=false)

func show_loot(reveal:=false) -> void:
	if not data.get("lootOffers"):return
	overlay()
	loot_card=preload("res://scripts/loot_card.gd").new()
	UI.place(sheet,loot_card,Rect2(467,118,666,664))
	loot_card.setup(self,reveal)

func _report_total(box: Panel,x: int,width: int,caption: String,amount: String,tint: Color) -> Panel:
	var tile:=panel(box,Rect2(x,202,width,121),tint,24)
	label(tile,Rect2(8,13,width-16,32),caption,17,MID,700,CENTER)
	label(tile,Rect2(8,43,width-16,63),amount,32 if amount.length()<13 else 25,DEEP,860,CENTER)
	return tile

func _performance(box: Panel,report: Dictionary) -> void:
	if not report.steps and report.get("recoveries"):
		_report_total(box,43,204,"Guest care",str(report.recoveries.size()),AMBER)
		return
	var score:=_report_total(box,43,204,"Your task quality","%d%%"%report.score,AMBER)
	label(score,Rect2(8,89,188,25),"1 scored step" if report.steps==1 else "%d scored steps"%report.steps,15,MID,700,CENTER)
	score.mouse_filter=Control.MOUSE_FILTER_PASS
	score.tooltip_text="Your average across individual steps, including work in other roles. Idle time and teammates’ actions are excluded."

func _guest_reviews(box: Panel,x: int,y: int,reviews: Array) -> void:
	label(box,Rect2(x,y,530,40),"Guest care & reviews" if reviews[0].has("choice") else "Guest reviews",25,DEEP,840)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(box,scroll,Rect2(x,y+55,551,box.size.y-y-94))
	var content:=Control.new()
	content.custom_minimum_size=Vector2(526,reviews.size()*152-12)
	scroll.add_child(content)
	for i in reviews.size():
		var review: Dictionary=reviews[i]
		var card:=panel(content,Rect2(0,i*152,526,140),PALE,20)
		var table:=str(review.table)
		label(card,Rect2(20,8,340,28),table if table else "Guest",17,BLUE,840)
		if review.has("choice"):
			var offer:String={"dish":"House credit","comp":"Partial comp","apology":"Apology"}.get(review.choice,"Guest care")
			label(card,Rect2(348,8,158,28),money(review.costCents),17,SEA,840,HORIZONTAL_ALIGNMENT_RIGHT)
			label(card,Rect2(20,41,486,42),offer+"   ·   "+str(review.dimension).capitalize(),20,DEEP,760)
			label(card,Rect2(20,84,486,42),"Paid by the restaurant" if review.costCents else "Offered at no cost",16,MID)
			continue
		label(card,Rect2(370,8,136,28),"%.1f / 5"%review.rating,17,SEA,840,HORIZONTAL_ALIGNMENT_RIGHT)
		var note:=str(review.get("detail",""))
		var summary:=str(review.summary)
		if summary.contains(note):note=""
		var main:=label(card,Rect2(20,36,486,46 if note else 90),note if note else summary,17,DEEP,700)
		main.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		if note:
			var sub:=label(card,Rect2(20,83,486,47),summary,16,MID,550)
			sub.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		card.mouse_filter=Control.MOUSE_FILTER_PASS
		card.tooltip_text=summary

func show_last_shift() -> void:
	var report: Dictionary=data.lastShiftReport
	var reviews:Array=report.get("recoveries",[])+report.reviews
	var box:=modal("Last shift",Vector2(728,802 if reviews else 370))
	mark(box,44,103,73,report.roleId,LIME,DEEP)
	label(box,Rect2(137,96,547,45),report.restaurant,27,BLUE,850)
	label(box,Rect2(138,140,540,34),AuctionArt.role(report.roleId),19,SEA,710)
	_performance(box,report)
	label(box,Rect2(271,201,405,118),"Average across your work this shift" if report.steps else "Offers made this shift",19,MID,630)
	if reviews:_guest_reviews(box,89,350,reviews)

func _paid_time(ms: int) -> String:
	var seconds:=floori(ms/1000.)
	return "%d:%02d:%02d"%[floori(seconds/3600.),floori(seconds/60.)%60,seconds%60]

func _pay_lines(rows: Array,pay: Dictionary,start_cash: int) -> void:
	var rates:Array=pay.get("rates",[])
	var total_ms:=int(pay.workedMs)
	var contribution:=int(pay.get("familyContributionCents",0))
	var paid:=int(pay.wagesCents)+int(pay.tipCents)+int(pay.get("barCommissionCents",0))-contribution
	var caption:="Wages   ·   "+_paid_time(total_ms)
	if rates.size()==1 and int(rates[0].workedMs)==total_ms:
		caption+="   ·   "+money(rates[0].hourlyCents).trim_suffix(".00")+"/hr"
	elif rates:
		var known_ms:=0
		var different_rates:=false
		for rate in rates:
			var job:String=preload("res://scripts/work_gear.gd").role(rate.roleId)
			rows.append([job+"   ·   "+_paid_time(rate.workedMs),money(rate.hourlyCents).trim_suffix(".00")+"/hr"])
			known_ms+=int(rate.workedMs)
			if rate.hourlyCents!=rates[0].hourlyCents:different_rates=true
		if known_ms<total_ms:rows.append(["Earlier duty   ·   "+_paid_time(total_ms-known_ms),"Rate unavailable"])
		if different_rates:caption+="   ·   Multiple rates"
	rows.append([caption,money(pay.wagesCents)])
	if pay.has("barCommissionCents"):
		rows.append(["Bar share   ·   %s%% of %s"%[String.num(pay.barShareBp*.01,2),money(pay.barSalesCents)],money(pay.barCommissionCents)])
	rows.append(["Tips paid",money(pay.tipCents)])
	if contribution:rows.append(["Family contribution","-"+money(contribution)])
	# Keep this receipt fixed if another table tipped after clock-out.
	var balance:=int(pay.get("balanceCents",data.character.cashCents))
	var change:=balance-start_cash
	if change!=paid:rows.append(["Shared cash change",("+" if change>0 else "")+money(change)])
	rows.append(["Shared cash at clock-out" if pay.has("balanceCents") else "Shared cash now",money(balance)])

func show_recap(record: Dictionary) -> void:
	# Show personal results first. Offers, rarity odds and buying decisions
	# stay in the carousel, which is also reachable later from home.
	var guest: bool=record.role=="guest"
	var report: Dictionary={}
	if not guest and data.get("lastShiftReport") and data.lastShiftReport.shiftId==record.shiftId:
		report=data.lastShiftReport
	var reviews: Array=report.get("recoveries",[])+report.get("reviews",[])
	var title: String="Visit complete" if guest else ("Shift complete" if record.finished else "Clocked out")
	if record.get("training"):title="Training report"
	var box:=modal(title,Vector2(1320 if reviews else 728,664))
	var offers: Array=data.get("lootOffers",[]).filter(func(item):return item.shiftId==record.shiftId)
	if guest:offers=[]
	var duty: String=preload("res://scripts/work_gear.gd").role(record.role)
	mark(box,44,103,73,record.role,LIME,DEEP)
	var place:=label(box,Rect2(137,96,547,45),record.restaurant,27,BLUE,850)
	place.tooltip_text=record.restaurant
	place.mouse_filter=MOUSE_FILTER_PASS
	label(box,Rect2(138,140,540,34),duty,19,SEA,710)
	var cash:=int(data.character.cashCents)-int(record.cash)
	var xp:=int(data.character.get("xp",0))-int(record.xp)
	var separate_xp:=not guest or xp!=0
	var pay:Dictionary=record.get("pay",{}) if not guest else {}
	var receipt:=pay.has("workedMs") and pay.has("wagesCents") and pay.has("tipCents")
	var amount:=int(pay.wagesCents)+int(pay.tipCents)+int(pay.get("barCommissionCents",0))-int(pay.get("familyContributionCents",0)) if receipt else cash
	if report:_performance(box,report)
	var w:=204 if report else (313 if separate_xp else 642)
	_report_total(box,262 if report else 43,w,"Paid at clock-out" if receipt else "Shared cash change",("+" if amount>0 else "")+money(amount),Color("d8f6ef") if amount>=0 else Color("ffeadb"))
	if separate_xp:_report_total(box,685-w,w,"Character XP",("%+d"%xp) if xp else "0",PALE)
	var rows: Array=[]
	if guest:
		if record.get("review"):rows.append(["Your table’s review","%.1f / 5"%record.review.rating])
	else:
		if receipt:_pay_lines(rows,pay,int(record.cash))
		var tasks:=str(int(record.tasks))
		var progress: Dictionary=record.get("progress",{})
		if progress.is_empty() and offers:progress=offers.back()
		if offers and progress.get("basis")=="tips" and int(offers.back().tables)>int(progress.get("tables",0)):progress=offers.back()
		if not report and (record.get("average")!=null or (progress.has("quality") and (record.tasks or offers))):
			tasks+="   ·   %d%% average"%int(progress.get("quality",record.get("average")))
		if record.tasks or not receipt:rows.append(["Tasks completed",tasks])
		var merit:Dictionary=data.get("furnitureRewards",{})
		if merit and merit.shiftId==record.get("shiftId") and merit.recent:
			for prize in merit.recent:rows.append(["Legendary sent to storage",prize])
		if merit.get("pending",0):
			rows.append(["Reward waiting · Free a storage slot",merit.next])
		elif merit.get("next"):
			rows.append(["Next Legendary · "+str(merit.next),"%d / %d hours"%[int(merit.hours)%int(merit.interval),merit.interval]])
			rows.append(["Each hour needs 3 completed tasks","80% avg. quality"])
		for venue in data.get("ownedRestaurants",[]):
			if venue.id==record.get("restaurantId"):
				rows.append(["Restaurant treasury",money(venue.treasuryCents)])
				break
		if record.get("closing") and record.cleanup.get("overtimeCents"):
			rows.append(["Restaurant overtime at clock-out",money(record.cleanup.overtimeCents)])
	var y:=341
	var height:=mini(50,floori(400.0/maxi(1,rows.size())))
	for row in rows:
		label(box,Rect2(50,y,385,height-2),row[0],18 if height>=32 else 16,MID)
		label(box,Rect2(436,y,243,height-2),row[1],20 if height>=32 else 16,DEEP,820,HORIZONTAL_ALIGNMENT_RIGHT)
		UI.block(box,Rect2(50,y+height-2,629,1),Color("d9ecf1"))
		y+=height
	y+=21
	if reviews:y=maxi(560,y)
	box.size.y=y+(96 if offers else 18)
	box.position.y=roundf((900.-box.size.y)*.5)
	if reviews:
		UI.block(box,Rect2(704,104,1,box.size.y-144),Color("d9ecf1"))
		_guest_reviews(box,730,104,reviews)
	controls.done=controls.dismiss
	if curb_report:controls.done.text="Done"
	if offers:
		var caption:="View %d offer%s"%[offers.size(),"" if offers.size()==1 else "s"]
		controls.rewards=button(box,Rect2(43,y,642,59),caption,show_loot.bind(true),LIME)
		controls.rewards.tooltip_text="You can also open these from home until new offers replace them."

func overlay() -> Control:
	dismiss()
	if controls.has("back"):controls.back.hide()
	sheet=Control.new()
	UI.place(self,sheet,Rect2(0,0,1600,900))
	var shade:=UI.block(sheet,Rect2(0,0,1600,900),Color("092b4a94"))
	shade.mouse_filter=Control.MOUSE_FILTER_STOP
	return sheet

func open_training() -> void:
	var parent:=overlay()
	training_view=preload("res://scripts/training.gd").new() if data.character.training.starter else preload("res://scripts/mastery.gd").new()
	UI.place(parent,training_view,Rect2(0,0,1600,900))
	training_view.setup(self)
	sheet_back=training_view.go_back

func open_team(house:="",initial:="server",duration:=1,arrived:="") -> void:
	if house and house!=arrived:
		game.travel_to_work(house,initial)
		return
	var parent:=overlay()
	team_room=preload("res://scripts/team_room.gd").new()
	UI.place(parent,team_room,Rect2(0,0,1600,900))
	team_room.arrived=arrived
	team_room.setup(self,house,initial,duration)
	sheet_back=team_room.close

func start_steps(parent) -> void:
	game=parent
	data=parent.bootstrap
	must_train=true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky=Backdrop.new()
	add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if data.character.training.starter:
		open_training()
		controls.title=button(sheet,Rect2(1305,10,183,46),"     Exit to title",leave_training,WHITE,BLUE,18,"exit")
		return
	var box:=panel(self,Rect2(141,117,1318,666),WHITE,51,true)
	controls.title=UI.back_button(box,Rect2(51,29,183,47),back,"Back to title")
	label(box,Rect2(256,35,710,40),"8   /   CREW",17,SEA,870)
	label(box,Rect2(52,79,1209,72),"Who are you opening with?",43,DEEP,880)
	label(box,Rect2(56,154,1193,46),data.character.training.classLabel+"    ·    Shared cash "+money(data.character.cashCents)+"    ·    You can change crews later.",20,MID)
	var entries: Array=[
		["create","owner","Start a crew","Invite friends with G at home. Buy a property when you’re ready. You take the loan and keep owner controls on any job.","Create crew",LIME],
		["solo","chef","Start on your own",Bindings.hint("Find work, buy a restaurant or meet at someone’s place and press G to join their crew."),"Continue",AMBER]]
	for i in entries.size():
		var entry: Array=entries[i]
		var tile:=panel(box,Rect2(51+618*i,227,598,349),PALE,34)
		mark(tile,26,25,62,entry[1],entry[5],BLUE)
		label(tile,Rect2(108,29,461,55),entry[2],27,BLUE,850)
		var line:=label(tile,Rect2(29,112,537,131),entry[3],19,MID,610)
		line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		line.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		controls[entry[0]]=button(tile,Rect2(25,265,548,60),entry[4],choose_path.bind(entry[0]),entry[5],BLUE,19)
	status=label(box,Rect2(55,592,1208,51),"Next, choose your home region." if not data.character.homeRegionId else "You’ll start at home.",19,SEA,700,CENTER)
	game.status_label=status

func leave_training() -> void:
	if training_view.saving:return
	if training_view.direction=="" and not game.character_draft.changed():
		game.show_title()
		return
	game.character_draft.leave_setup()

func choose_path(action: String) -> void:
	if refreshing:return
	refreshing=true
	game.api.post_json("/v1/crew",{"action":action},func(ok: bool,result: Dictionary,_code: int):
		refreshing=false
		if ok:
			game.open_team_after_home=action!="solo"
			game.load_bootstrap()
		else:status.text=result.error.message)

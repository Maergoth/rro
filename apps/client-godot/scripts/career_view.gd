extends Control
const UI=preload("res://scripts/atlas_ui.gd")
const Town=preload("res://scripts/neighborhood.gd")
const Backdrop=preload("res://scripts/career_sky.gd")
const Portrait=preload("res://scripts/career_portrait.gd")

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
var loot_card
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

func setup(owner_game,screen: String) -> void:
	game=owner_game
	data=game.bootstrap
	first_home=screen=="home_region"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var clock: Dictionary=data.world.calendar
	sky=Backdrop.new()
	sky.winter=clock.season=="Winter"
	sky.stage=screen=="home"
	add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for c in data.world.countries:
		for r in c.regions:
			if r.id==data.character.homeRegionId:
				home=r
				nation=c
	mark(self,43,31,64,"logo",LIME,DEEP)
	var word:=label(self,Rect2(122,29,427,64),"Rush & Revenue",38,WHITE,900)
	word.add_theme_constant_override("shadow_offset_y",3)
	word.add_theme_color_override("font_shadow_color",Color("07669566"))
	var date:="%s %d, %d"%[MONTHS[int(clock.month)-1],clock.day,clock.year]
	var event: String=clock.season
	if data.world.activeEvents.size():event=data.world.activeEvents[0].label
	if event.length()>17:event="Street Fair"
	controls.calendar=button(self,Rect2(832,35,413,54),"      "+date+"   ·   "+event,calendar,Color("155d86"),WHITE,17,"clock")
	controls.calendar.tooltip_text="World calendar and monthly statement"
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
	var back: Callable=game.get_tree().quit if screen!="work" else game.navigate_back
	var close:=button(self,Rect2(1498,35,54,54),"",back,WHITE,BLUE,18,"exit" if screen!="work" else "close")
	close.tooltip_text="Exit and save" if screen!="work" else "Back"
	if screen=="home":
		dashboard()

	else:world()
	status=label(self,Rect2(80,104,700,32),"",17,DEEP,800,CENTER)
	game.status_label=status
	if data.career.notice!="":call_deferred("calendar")
	modulate.a=0
	create_tween().tween_property(self,"modulate:a",1.,.23)

func _process(delta: float) -> void:
	elapsed+=delta
	if elapsed<30 or refreshing or not is_inside_tree():return
	elapsed=0
	refreshing=true
	game.api.get_json("/v1/world",func(ok: bool,result: Dictionary,_code: int):
		refreshing=false
		if not ok:return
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
	label(self,Rect2(928,189,593,68),"Choose your home" if first_home else "Explore restaurants",46,BLUE,900)

	map_button=button(self,Rect2(1300,270,201,46),"     District map",toggle,PALE,SEA,17,"owner")
	pick=button(self,Rect2(927,743,573,78),"",commit,LIME,DEEP,23,"check")
	controls.pick=pick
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
	var parent:=overlay()
	board=preload("res://scripts/district_explorer.gd").new()
	UI.place(parent,board,Rect2(0,0,1600,900))
	board.setup(self,market)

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
	pick.text="    "+("Settle in " if first_home else "Explore ")+market.name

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
	var pending: Array=data.get("lootOffers",[])
	if pending.is_empty():
		if controls.has("loot"):controls.loot.hide()
		return
	if not controls.has("loot"):
		controls.loot=button(self,Rect2(570,35,238,54),"",show_loot,LIME,DEEP,19,"bag")
	controls.loot.text="     Shift loot   ·   %d"%pending.size()
	controls.loot.tooltip_text="Review offers from your last shift"

func dashboard() -> void:
	refresh_loot()
	var chara: Dictionary=data.character
	var job=data.employment
	var business=data.ownedRestaurants[0] if data.ownedRestaurants.size() else null
	var has_business: bool=business!=null
	if ResourceLoader.exists("res://runtime3d/wardrobe.gd"):
		var figure:=Portrait.new()
		UI.place(self,figure,Rect2(188,96,481,620))
		figure.setup(chara.appearance)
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
	var right:=panel(self,Rect2(819,134,699,622),WHITE,48,true)
	controls.local_clock=label(right,Rect2(44,28,355,31),"",16,SEA,830)
	show_local_clock()
	label(right,Rect2(42,61,354,54),home.name,34,DEEP,850)
	label(right,Rect2(410,28,246,31),"WALLET",16,SEA,830,HORIZONTAL_ALIGNMENT_RIGHT)
	controls.shared_cash=label(right,Rect2(393,61,263,54),money(chara.cashCents),31,DEEP,840,HORIZONTAL_ALIGNMENT_RIGHT)
	var work:=panel(right,Rect2(34,135,631,168),Color("e0f8f3"),32)
	mark(work,26,26,66,"chef" if job==null else str(job.roleId),Color("a3ebdd"),BLUE)
	label(work,Rect2(108,15,493,43),"Work with friends" if not job else job.restaurantName,27,BLUE,850)
	var job_info: String="Start a crew, join one or find a job" if not job else str(job.roleId).capitalize()+"   ·   %.1f rating"%job.rating
	if job and job.roleId=="host-busser":job_info=job_info.replace("Host Busser","Host / Busser")
	label(work,Rect2(109,55,500,30),job_info,17,MID,590)
	if job:
		var can_order: bool = job.roleId=="chef" and (not has_business or job.restaurantId!=business.id)
		controls.work=button(work,Rect2(22,97,135 if can_order else 215,52),"Clock in",game.clock_in_to_job.bind(job),LIME,BLUE,19)
		controls.team=button(work,Rect2(168,97,149,52) if can_order else Rect2(248,97,225,52),"Group up",open_team)
		if can_order:
			controls.chef_stock=button(work,Rect2(328,97,145,52),"Kitchen stock",open_stock.bind(job.restaurantId),WHITE,SEA,17)
		button(work,Rect2(484,97,124,52),"Quit job",confirm_quit,WHITE,CORAL)
	else:
		controls.team=button(work,Rect2(25,98,284,51),"Group up",open_team,LIME,BLUE,19,"player")
		controls.work=button(work,Rect2(320,98,285,51),"Find work",game.navigate_to.bind(game.show_find_work),WHITE,BLUE,19,"arrow")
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
		controls.owner=button(shop,Rect2(25,98,580,53),"Explore properties",game.navigate_to.bind(game.show_found_restaurant),AMBER,BLUE,19,"arrow")
	controls.finance=button(right,Rect2(35,508,630,80),"",calendar,PALE,BLUE,18,"manager")
	label(controls.finance,Rect2(68,9,470,32),"Monthly finances",19,BLUE,790)
	label(controls.finance,Rect2(68,41,462,27),"%s   ·   %d of 12 months without funds"%[data.career.balance,data.career.streak],16,CORAL if data.career.streak>0 else MID,600)
	UI.mark(controls.finance,"right",575,26,28,SEA)
	var tray:=panel(self,Rect2(38,795,1524,83),WHITE,42,true)
	var entries: Array=[
		["World","earth",game.navigate_to.bind(game.show_find_work)],
		["Skills","player",game.show_skills],
		["Gear","bag",game.navigate_to.bind(game.show_inventory)],
		["Shop","cart",game.open_work_shop],
		["Garage","car",game.open_studio.bind(game.SUPPLY_PATH,true)],
		["Settings","info",settings]]
	for i in entries.size():
		var item: Array=entries[i]
		var title: String="Inventory" if item[0]=="Gear" else item[0]
		controls[item[0]]=button(tray,Rect2(16+i*250,11,240,60),"    "+title,item[2],PALE,BLUE,18,item[1])
	controls.Shop.disabled=not game.can_open_work_shop()
	controls.Shop.tooltip_text="Clock out to shop for personal work gear" if controls.Shop.disabled else "Shop for personal items"
	controls.Gear.tooltip_text="Equip or remove items from your inventory"

func crew(id: String) -> void:
	var b:=preload("res://scripts/crew_board.gd").new()
	add_child(b)
	b.open_board(game.api,id)

func modal(title: String) -> Panel:
	dismiss()
	sheet=Control.new()
	UI.place(self,sheet,Rect2(0,0,1600,900))
	var shade:=button(sheet,Rect2(0,0,1600,900),"",dismiss)
	shade.mouse_default_cursor_shape=Control.CURSOR_ARROW
	UI.skin(shade,Color("092b4a94"),Color.TRANSPARENT,Color("092b4a94"),0)
	var pad:=panel(sheet,Rect2(436,118,728,664),WHITE,42,true)
	pad.mouse_filter=Control.MOUSE_FILTER_STOP
	label(pad,Rect2(42,25,554,62),title,34,DEEP,870)
	controls.dismiss=button(pad,Rect2(632,30,53,53),"",dismiss,PALE,BLUE,16,"close")
	return pad

func dismiss(open_gear:=false) -> void:
	if must_train and is_instance_valid(sheet):return
	if is_instance_valid(loot_card):
		if loot_card.busy:return
		if loot_card.results:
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
		if is_instance_valid(status):game.status_label=status

func paragraph(parent: Control,y: int,s: String,h:=65,fg:=MID) -> Label:
	var l:=label(parent,Rect2(44,y,640,h),s,18,fg,580)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return l

func calendar() -> void:
	var clock: Dictionary=data.world.calendar
	var info: Dictionary=data.career
	var box:=modal(MONTHS[int(clock.month)-1]+" "+str(int(clock.year)))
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
	var strip:=panel(box,Rect2(39,102,650,122),Color("e0f8f3") if not notice else AMBER,24)
	label(strip,Rect2(21,9,612,39),title if not notice else "A fresh start",23,BLUE,820)
	var body:=label(strip,Rect2(21,47,606,66),detail if not notice else notice,17,MID,630)
	body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var balance: float=data.ownedRestaurants[0].treasuryCents if data.ownedRestaurants else data.character.cashCents
	label(box,Rect2(43,238,638,40),info.balance+"   "+money(balance),24,BLUE,800)
	for i in 12:panel(box,Rect2(44+i*54,291,46,14),CORAL if i<info.streak else Color("d2e6ef"),7)
	paragraph(box,316,"%d / 12 consecutive month-ends without funds. A positive balance at month-end clears the count."%info.streak,63)
	paragraph(box,385,"At twelve, you lose your business or job and get a fresh wallet. Each failed business adds 1 percentage point to future loans.",80)
	paragraph(box,469,"Current debt   %s      •      Annual interest   %.2f%%"%[money(info.debtCents),info.aprBps/100.],37,SEA)
	paragraph(box,511,"Next statement closes %s %d, New York time."%[MONTHS[int(clock.month)-1],clock.monthDays],44)
	controls.done=button(box,Rect2(43,577,642,58),"Got it",func():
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
	var box:=modal("Career settings")
	paragraph(box,91,"Character edits save on confirmation. Service progress saves automatically.",61)
	controls.graphics=button(box,Rect2(44,147,310,54),"Graphics & sound",game.show_graphics,PALE)
	controls.characters=button(box,Rect2(372,147,310,54),"Switch character",game.show_roster,PALE)
	controls.title=button(box,Rect2(44,211,638 if game.desktop_career else 310,58),"Return to title",game.show_title,PALE)
	if not game.desktop_career:button(box,Rect2(372,211,310,58),"Log out",game.log_out,PALE)
	paragraph(box,288,"Starting over closes this business and clears this character’s job, skills, equipment and cars. Your account keeps its cash if you have other characters.",120,CORAL)
	controls.reset=button(box,Rect2(44,440,638,58),"Start from scratch…",confirm_reset,PALE,CORAL)
	button(box,Rect2(44,548,638,60),"Return to career",dismiss,LIME)

func confirm_reset() -> void:
	var box:=modal("Reset this career?")
	paragraph(box,113,"This permanently gives up your restaurant and character progress. Other players' characters stay in the world. Type START OVER to confirm.",114,CORAL)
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
	button(box,Rect2(44,535,639,57),"Keep my career",dismiss,LIME)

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

func _report_total(box: Panel,x: int,width: int,caption: String,amount: String,tint: Color) -> void:
	var tile:=panel(box,Rect2(x,202,width,121),tint,24)
	label(tile,Rect2(8,13,width-16,32),caption,17,MID,700,CENTER)
	label(tile,Rect2(8,43,width-16,63),amount,32 if amount.length()<13 else 25,DEEP,860,CENTER)

func show_recap(record: Dictionary) -> void:
	# Show personal results first. Offers, rarity odds and buying decisions
	# stay in the carousel, which is also reachable later from home.
	var guest: bool=record.role=="guest"
	var title: String="Visit complete" if guest else ("Shift complete" if record.finished else "Clocked out")
	if record.get("training"):title="Training report"
	var box:=modal(title)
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
	_report_total(box,43,313 if separate_xp else 642,"Wallet change",("+" if cash>0 else "")+money(cash),Color("d8f6ef") if cash>=0 else Color("ffeadb"))
	if separate_xp:_report_total(box,372,313,"Character XP",("%+d"%xp) if xp else "0",PALE)
	var rows: Array=[]
	if guest:
		if record.get("review"):rows.append(["Your table’s review","%.1f / 5"%record.review.rating])
	else:
		rows.append(["Tasks completed",str(int(record.tasks))])
		var progress: Dictionary=record.get("progress",{})
		if progress.is_empty() and offers:progress=offers.back()
		if offers and progress.get("basis")=="tips" and int(offers.back().tables)>int(progress.get("tables",0)):progress=offers.back()
		var pay: Dictionary=record.get("pay",{})
		if pay.has("workedMs"):
			var seconds:=int(pay.workedMs/1000.)
			rows.append(["Wages  ·  %d:%02d:%02d"%[seconds/3600,(seconds/60)%60,seconds%60],money(pay.wagesCents)])
		if pay.get("tipCents",0)>0:
			rows.append(["Tips",money(pay.tipCents)])
		elif record.get("average")!=null or (progress.has("quality") and (record.tasks or offers)):
			rows.append(["Average action score","%d%%"%int(progress.get("quality",record.get("average")))])
		for venue in data.get("ownedRestaurants",[]):
			if venue.id==record.get("restaurantId"):
				rows.append(["Restaurant treasury",money(venue.treasuryCents)])
				break
		if record.get("closing") and record.cleanup.get("overtimeCents"):
			rows.append(["Restaurant overtime at clock-out",money(record.cleanup.overtimeCents)])
	var y:=341
	for row in rows:
		label(box,Rect2(50,y,370,48),row[0],19,MID)
		label(box,Rect2(421,y,258,48),row[1],21,DEEP,820,HORIZONTAL_ALIGNMENT_RIGHT)
		UI.block(box,Rect2(50,y+48,629,1),Color("d9ecf1"))
		y+=50
	y+=21
	box.size.y=y+96
	box.position.y=roundf((900.-box.size.y)*.5)
	controls.done=button(box,Rect2(43,y,258 if offers else 642,59),"Back home",dismiss,PALE if offers else LIME)
	if offers:
		var caption:="View %d offer%s"%[offers.size(),"" if offers.size()==1 else "s"]
		controls.rewards=button(box,Rect2(319,y,366,59),caption,show_loot.bind(true),LIME)
		controls.rewards.tooltip_text="You can also open these from home until new offers replace them."

func overlay() -> Control:
	dismiss()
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

func open_team(house:="",initial:="server",duration:=1) -> void:
	var parent:=overlay()
	team_room=preload("res://scripts/team_room.gd").new()
	UI.place(parent,team_room,Rect2(0,0,1600,900))
	team_room.setup(self,house,initial,duration)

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
		controls.title=button(sheet,Rect2(112,10,183,46),"     Back to title",leave_training,WHITE,BLUE,18,"left")
		return
	var box:=panel(self,Rect2(141,117,1318,666),WHITE,51,true)
	controls.title=button(box,Rect2(1086,34,183,46),"     Back to title",func():
		if not refreshing:game.show_title()
	,PALE,BLUE,18,"left")
	label(box,Rect2(55,35,710,40),"8   /   CREW",17,SEA,870)
	label(box,Rect2(52,79,1209,72),"Who are you opening with?",43,DEEP,880)
	label(box,Rect2(56,154,1193,46),data.character.training.classLabel+"    ·    "+money(data.character.cashCents)+" in your wallet    ·    You can change crews later.",20,MID)
	var entries: Array=[
		["create","owner","Start a crew","Invite friends and buy a property. You take the loan and keep owner controls on any job.","Create crew",LIME],
		["join","player","Join friends","Join a crew in this world. You keep your own wallet and skills.","Join crew",TEAL_START],
		["solo","chef","Play solo","Find work or buy a restaurant. NPCs cover duties you leave open.","Continue solo",AMBER]]
	for i in entries.size():
		var entry: Array=entries[i]
		var tile:=panel(box,Rect2(51+411*i,227,392,349),PALE,34)
		mark(tile,26,25,62,entry[1],entry[5],BLUE)
		label(tile,Rect2(108,29,268,55),entry[2],27,BLUE,850)
		var line:=label(tile,Rect2(29,95,333,113),entry[3],19,MID,610)
		line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		line.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		if i==1:
			var code:=LineEdit.new()
			code.placeholder_text="10-character crew code"
			code.alignment=HORIZONTAL_ALIGNMENT_CENTER
			code.max_length=10
			UI.place(tile,code,Rect2(27,194,338,53))
			controls.code=code
		controls[entry[0]]=button(tile,Rect2(25,265,342,60),entry[4],choose_path.bind(entry[0]),entry[5],BLUE,19)
	status=label(box,Rect2(55,592,1208,51),"Next, choose your home region." if not data.character.homeRegionId else "You already have a home region. Next stop, your career dashboard.",19,SEA,700,CENTER)
	game.status_label=status

const TEAL_START=Color("a6ebd8")
func leave_training() -> void:
	if training_view.saving:return
	if training_view.direction=="" and not game.character_draft.changed():
		game.show_title()
		return
	game.character_draft.leave_setup()

func choose_path(action: String) -> void:
	if refreshing:return
	refreshing=true
	game.api.post_json("/v1/crew",{"action":action,"invite":controls.code.text},func(ok: bool,result: Dictionary,_code: int):
		refreshing=false
		if ok:
			game.open_team_after_home=action!="solo"
			game.load_bootstrap()
		else:status.text=result.error.message)

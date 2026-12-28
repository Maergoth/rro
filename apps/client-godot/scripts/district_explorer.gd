extends Control
## One storefront per occupied address. The regional snapshot owns the roster.
const UI = preload("res://scripts/atlas_ui.gd")
const Town = preload("res://scripts/neighborhood.gd")
const Address = preload("res://scripts/district.gd")
const ServiceClock = preload("res://scripts/regional_clock.gd")
const Face = preload("res://scripts/creator_tile.gd")
const INK = Color("103e5d")
const SEA = Color("007c84")
const MID = Color("496c80")
const WHITE = Color("fbfeff")
const PALE = Color("e6f3f7")
const LIME = Color("beef69")
const GOLD = Color("ffde98")
const CENTER = HORIZONTAL_ALIGNMENT_CENTER
const ROLES = {"server":"Server","host-busser":"Host / Busser","cook":"Cook","chef":"Chef","dishwasher":"Dishwasher","manager":"Manager","bartender":"Bartender"}

var ui
var game
var region: Dictionary
var places := {}
var current := -1
var venue: Dictionary
var town
var sidebar: Panel
var notice: Label
var back: Button
var controls := {}
var party_size:=2
var roles := {}
var role := ""
var job_scores:Dictionary={}
var application:Dictionary={}
var role_sheet: Panel
var conflict_cell:=-1
var conflict_text:=""
var applying := false
var refreshing := false
var ready_for_input := false
var since_refresh := 0.0
var report: Label
var _entries := {}
var large_list: ScrollContainer
var shortcuts: Dictionary = {}

func walk_ins(house: Dictionary) -> bool:
	return house.isNpc and not house.get("liveShift")

func setup(host, entry: Dictionary, back_label: String) -> void:
	ui=host
	game=ui.game
	region=entry
	var panel: Panel=ui.panel(self,Rect2(38,49,944,802),WHITE,40,true)
	back=UI.back_button(panel,Rect2(24,18,120,50),go_back)
	back.tooltip_text=back_label
	ui.mark(panel,166,14,58,"owner",LIME,INK)
	ui.label(panel,Rect2(240,4,680,48),Town.city(entry)+"   ·   "+str(region.name),30,INK,860)
	report=ui.label(panel,Rect2(241,46,679,30),"Finding restaurants…",16,SEA,710)
	notice=ui.label(panel,Rect2(20,750,904,40),"",15,MID,670,CENTER)
	notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	game.status_label=notice
	ui.panel(self,Rect2(1002,49,560,802),WHITE,40,true)
	town=Town.new()
	town.quotes=game.bootstrap.get("plots",[])
	UI.place(self,town,Rect2(60,184,900,609))
	town.toolbar(panel,Vector2(24,83),896)
	town.picked.connect(select_site)
	large_list=ScrollContainer.new()
	large_list.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(panel,large_list,Rect2(184,686,737,64))
	refresh()

func go_back() -> void:
	if applying:return
	if is_instance_valid(role_sheet):select_site(current)
	else:ui.dismiss()

func _process(delta: float) -> void:
	since_refresh+=delta
	if since_refresh>15.0 and not refreshing and not applying and not is_instance_valid(role_sheet):refresh()

func refresh() -> void:
	refreshing=true
	since_refresh=0.0
	game.api.get_json("/v1/world",receive_market)

func receive_market(ok: bool, result: Dictionary, _code: int) -> void:
	if not is_inside_tree():return
	if ok:
		for country in result.countries:
			for entry in country.regions:
				if entry.id==region.id:
					region.merge(entry,true)
					break
	elif ready_for_input:
		refreshing=false
		notice.text="Could not refresh the listings. Retrying in 15 seconds."
		return
	game.api.get_json("/v1/regions/%s/restaurants"%region.id,receive)

func receive(ok: bool, data: Dictionary, _code: int) -> void:
	refreshing=false
	if not is_inside_tree():return
	if not ok:
		notice.text="District unavailable. Retrying in 15 seconds."
		return
	var previous: Dictionary=venue
	if data.has("employment"):game.bootstrap.employment=data.employment
	job_scores=data.get("jobScores",{})
	application=data.application if data.get("application") else {}
	places={}
	region.sites=[]
	var open_count:=0
	var first:=-1
	for house in data.restaurants:
		var cell:=int(house.cell)
		if cell<0:continue
		if first<0:first=cell
		places[cell]=house
		open_count+=int(house.serving or walk_ins(house))
		region.sites.append({"cell":cell,"id":house.id,"name":house.name,"address":house.get("address",""),"npc":house.isNpc,
			"rating":house.rating,"concept":house.concept,"serving":house.serving and not walk_ins(house),
			"seats":int(house.get("seats",0)),"location":house.location,"barWells":int(house.get("barWells",0))})
		if house.has("burners"):region.sites.back().burners=int(house.burners)
	region.sites.sort_custom(func(a,b):return a.cell<b.cell)
	if not places.has(current) and not Address.is_listed(region,current):
		current=first if first>=0 else Address.first_free(region)
	var state:={"market":region.market,"sites":region.sites}
	var changed:=state!=_entries
	if changed:
		_entries=state.duplicate(true)
		if large_list:_large_restaurants()
		town.setup(region,current)
	var service: Dictionary=region.get("service",{})
	report.text="%s   ·   %d open   ·   %d for sale"%[ServiceClock.headline(service),open_count,Town.listings(region).size()]
	report.mouse_filter=Control.MOUSE_FILTER_STOP
	report.tooltip_text=(ServiceClock.details(service)+"\n"+Town.next_sale(region)).strip_edges()
	notice.text="Gold   For sale      •      Green light   Serving      •      Teal   Player-owned      •      Scroll to zoom, drag to pan"
	if not ready_for_input or (not is_instance_valid(role_sheet) and (changed or previous!=places.get(current,{}) or current==conflict_cell)):
		select_site(current)
	if current==conflict_cell and conflict_text:notice.text=conflict_text
	conflict_cell=-1
	conflict_text=""
	ready_for_input=true

func _large_restaurants() -> void:
	var large:Array=region.sites.filter(func(site):return site.seats>=Town.LARGE_SEATS)
	large.sort_custom(func(a,b):return a.seats>b.seats if a.seats!=b.seats else a.name<b.name)
	for old in large_list.get_children():old.free()
	shortcuts.clear()
	large_list.visible=not large.is_empty()
	town.size.y=541 if large_list.visible else 609
	var panel:=large_list.get_parent()
	var heading:Control=panel.get_node_or_null("LargeRestaurants")
	if not heading:
		heading=Control.new()
		heading.name="LargeRestaurants"
		UI.place(panel,heading,Rect2(23,685,160,53))
		ui.label(heading,Rect2(0,0,160,28),"Large restaurants",17,INK,850)
		ui.label(heading,Rect2(0,26,160,23),"%d+ seats"%Town.LARGE_SEATS,15,SEA,710)
	heading.visible=large_list.visible
	if not large:return
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	large_list.add_child(row)
	var width:=floorf((large_list.size.x+8)/mini(large.size(),3))-8
	for shop in large:
		var button:=UI.button(row,Rect2(0,0,width,48),"",_jump_to.bind(shop.cell))
		button.custom_minimum_size=Vector2(width,48)
		button.tooltip_text="%s   ·   %s   ·   %d seats"%[Address.address(shop.cell,region),shop.name,shop.seats]
		button.focus_entered.connect(large_list.ensure_control_visible.bind(button))
		var badge:Panel=ui.panel(button,Rect2(6,6,52,36),LIME if shop.seats>=Town.FLAGSHIP_SEATS else INK,13)
		ui.label(badge,Rect2(0,0,52,36),str(shop.seats),18,INK if shop.seats>=Town.FLAGSHIP_SEATS else WHITE,870,CENTER)
		var has_bar:bool=shop.barWells>0
		if has_bar:
			ui.mark(button,width-32,12,24,"bartender",PALE,SEA)
			button.tooltip_text+="   ·   Bar service"
		ui.label(button,Rect2(66,0,width-(102 if has_bar else 73),48),shop.name,16,INK,780)
		shortcuts[shop.cell]=button
	_mark_selection()

func _jump_to(cell:int) -> void:
	if applying or not places.has(cell):return
	town.reveal(cell)
	select_site(cell)

func _mark_selection() -> void:
	for cell in shortcuts:
		var chosen:bool=cell==current
		var button:Button=shortcuts[cell]
		UI.skin(button,Color("d6f7eb") if chosen else PALE,SEA if chosen else Color.TRANSPARENT,Color("cbf1f4"),15)
		button.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,15,2))

func select_site(cell: int) -> void:
	if applying:return
	if not places.has(cell) and not Address.is_listed(region,cell):return
	current=cell
	venue=places.get(current,{})
	town.select(cell)
	_mark_selection()
	if is_instance_valid(sidebar):
		sidebar.hide()
		sidebar.queue_free()
	controls.clear()
	roles.clear()
	role=""
	role_sheet=null
	sidebar=ui.panel(self,Rect2(1002,49,560,802),WHITE,40,true)
	if venue.is_empty():
		show_listing(town.cells[cell])
		return
	ui.label(sidebar,Rect2(32,24,191,44),"NPC" if venue.isNpc else "PLAYER-OWNED",16,SEA,840)
	var seats:=int(venue.get("seats",0))
	if seats>0:
		var badge:Panel=ui.panel(sidebar,Rect2(223,25,127,42),LIME if seats>=Town.FLAGSHIP_SEATS else INK if seats>=Town.LARGE_SEATS else PALE,22)
		ui.label(badge,Rect2(0,0,127,42),"%d seats"%seats,18,WHITE if seats>=Town.LARGE_SEATS and seats<Town.FLAGSHIP_SEATS else INK,850,CENTER)
	var idle:=walk_ins(venue)
	var pill: Panel=ui.panel(sidebar,Rect2(364,25,163,42),Color("cef5df") if venue.serving and not idle else PALE,22)
	ui.label(pill,Rect2(0,0,163,42),"Walk-ins" if idle else "Serving" if venue.serving else "Closed",17,SEA if venue.serving or idle else MID,800,CENTER)
	var title: Label=ui.label(sidebar,Rect2(30,64,502,45),venue.name,31 if venue.name.length()<27 else 24,INK,890)
	title.tooltip_text=venue.name
	var address:Label=ui.label(sidebar,Rect2(32,106,496,31),Address.address(cell,region),17,SEA,710)
	address.mouse_filter=Control.MOUSE_FILTER_STOP
	address.tooltip_text=address.text
	var description:String=venue.concept+"   ·   "+venue.style
	if venue.has("burners") and venue.has("areaSqFt"):
		description="%s   ·   %d burners   ·   %d sq ft"%[venue.concept,venue.burners,venue.areaSqFt]
	var details_line:Label=ui.label(sidebar,Rect2(32,134,496,33),description,16 if description.length()>44 else 18,MID,610)
	details_line.tooltip_text=venue.style
	var spot: Dictionary=venue.location
	var figures: Array=[
		["Reputation",spot.get("reputationGrade","—"),"Guest reviews average %.2f out of 5."%venue.rating],
		["Est. buyout",Town.buyout(spot),Town.VALUE_HINT],
		["Menu price",Town.money(int(spot.get("priceCents",0))),Town.PRICE_HINT]
	]
	for i in figures.size():
		var stat: Panel=ui.panel(sidebar,Rect2(31+i*170,177,157,91),PALE,22)
		ui.label(stat,Rect2(2,8,153,32),figures[i][0],16,MID,660,CENTER)
		ui.label(stat,Rect2(2,36,153,45),figures[i][1],19 if figures[i][1].length()>9 else 23,INK,830,CENTER)
		stat.mouse_filter=Control.MOUSE_FILTER_STOP
		stat.tooltip_text=figures[i][2]
	# Use the server's current draw. A clean inspection can clear the
	# warning before the 24 hours expire, even on a different shift.
	var offset:=0
	if int(venue.get("inspectionWarningUntil",0))>0 and float(venue.get("attraction",1.))<1.:
		var warning: Panel=ui.panel(sidebar,Rect2(31,274,497,52),Color("ffebd5"),15)
		warning.name="InspectionWarning"
		ui.mark(warning,10,8,36,"manager",Color("ffd59e"),Color("7c3924"))
		ui.label(warning,Rect2(56,2,437,24),"Failed inspection   ·   Appeal halved",17,Color("802e20"),840)
		ui.label(warning,Rect2(56,25,437,23),"Up to 24 h. Pass with guests present to recover.",16,Color("733b27"),660)
		offset=48
	var estimate:=int(venue.market.get("estimatedCovers",0)) if idle else 0
	var traffic:="%d guests estimated"%estimate if estimate else "%d guests here"%venue.market.covers
	ui.label(sidebar,Rect2(32,281+offset,493,39),"%s    ·    %d of %d left in the district"%[traffic,venue.market.remaining,venue.market.budget],17,MID,660)
	ui.label(sidebar,Rect2(32,330+offset,153,45),"Staff    ·    %d"%venue.staff.size(),22,INK,840)
	var details: Label=ui.label(sidebar,Rect2(167,330+offset,360,45),"Competition  %s    ·    Sanitation  %d%%"%[spot.get("competitionBand","—"),venue.sanitation],15,SEA,740,HORIZONTAL_ALIGNMENT_RIGHT)
	details.mouse_filter=Control.MOUSE_FILTER_STOP
	details.tooltip_text=Town.TIPS.competition
	show_staff(offset)
	if venue.isNpc and in_home_region():
		var labels:=PackedStringArray()
		for id in vacancies():labels.append(ROLES[id])
		var hiring: Panel=ui.panel(sidebar,Rect2(31,635,498,49),Color("d7f7e9") if labels else PALE,18)
		hiring.name="Hiring"
		ui.mark(hiring,10,6,37,"crew",WHITE,SEA)
		ui.label(hiring,Rect2(58,3,432,43),"Hiring    ·    "+"  or  ".join(labels) if labels else "No openings",18,SEA if labels else MID,790)
	if ui.first_home:settle()
	else:actions()

func show_listing(point: Dictionary) -> void:
	ui.mark(sidebar,30,29,63,"owner",GOLD,INK)
	var address:Label=ui.label(sidebar,Rect2(114,12,402,62),Address.address(current,region),21,INK,880)
	address.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	address.mouse_filter=Control.MOUSE_FILTER_STOP
	address.tooltip_text=address.text
	ui.label(sidebar,Rect2(115,74,402,33),"For sale   ·   "+Town.next_sale(region),17,MID,650)
	var parcel:=Town.feature(point,game.bootstrap.get("plots",[]))
	var nameplate:=str(parcel.get("name","Available lot"))
	ui.label(sidebar,Rect2(32,123,496,55),nameplate,28,INK,850)
	if parcel:
		ui.label(sidebar,Rect2(32,174,496,36),"%s    ·    %s    ·    %d × %d m"%[parcel.area,parcel.structure,parcel.width*.5,parcel.height*.5],19,MID,670)
	for i in 2:
		var stat: Panel=ui.panel(sidebar,Rect2(31+i*255,240,241,111),PALE,22)
		ui.label(stat,Rect2(2,12,237,33),["Price","Lot score"][i],17,MID,700,CENTER)
		ui.label(stat,Rect2(2,46,237,52),[Town.money(int(parcel.get("priceCents",0))),"%d / 100"%int(point.get("lotScore",0))][i],28,INK,870,CENTER)
	var hint: Label=ui.label(sidebar,Rect2(34,353,493,91),Town.LOT_HINT,17,MID,590)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if ui.first_home:settle()
	elif game.bootstrap.ownedRestaurants.is_empty():
		controls.property=ui.button(sidebar,Rect2(33,703,494,65),"Route to the sale sign",explore_site,LIME,INK,20)
	else:ui.label(sidebar,Rect2(30,700,500,64),"You already own a restaurant.",18,MID,700,CENTER)

func settle() -> void:
	controls.settle=ui.button(sidebar,Rect2(33,703,494,65),"Settle in "+str(region.name),game.set_home_region.bind(region.id),LIME,INK,21)

func explore_site() -> void:
	if applying or not Address.is_listed(region,current):return
	var cell:=current
	var district_id:String=region.id
	controls.property.disabled=true
	notice.text="Locating the For Sale sign…"
	game.api.get_json("/v1/commute/parcel?regionId=%s&cell=%d"%[district_id.uri_encode(),cell],func(ok:bool,result:Dictionary,_code:int):
		if not is_inside_tree() or region.id!=district_id or current!=cell or not controls.has("property"):return
		controls.property.disabled=false
		if not ok or not result.has("lot") or not Address.is_listed(region,current):
			notice.text=result.get("error",{}).get("message","This address is no longer listed.")
			return
		var pin:={"id":district_id+"/commercial/"+str(cell),"kind":"commercial","name":"Restaurant site","address":Address.address(cell,region)}
		game.phone_services.plan(pin,district_id)
		game.step_outside("",district_id))

func show_staff(offset: int) -> void:
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(sidebar,scroll,Rect2(28,387+offset,512,(238 if venue.isNpc else 285)-offset))
	var members:=VBoxContainer.new()
	scroll.add_child(members)
	for worker in venue.staff:
		var row:=Control.new()
		row.custom_minimum_size=Vector2(485,65)
		members.add_child(row)
		if worker.npc and ResourceLoader.exists("res://runtime3d/appearance.gd"):
			portrait(row,worker.name,worker.roleId)
		else:ui.mark(row,2,4,54,worker.roleId,LIME,INK)
		ui.label(row,Rect2(71,3,191,54),worker.name,18,INK,740)
		ui.label(row,Rect2(264,3,130,54),ROLES.get(worker.roleId,"Staff"),17,SEA,700)
		var rank:="NPC" if worker.npc else "Owner" if worker.get("isOwner",false) else "Player"
		if worker.npc and worker.get("level"):rank="NPC · Lv %d"%worker.level
		ui.label(row,Rect2(395,3,89,54),rank,15,MID,670,HORIZONTAL_ALIGNMENT_RIGHT)
		UI.block(row,Rect2(70,62,414,1),Color("d6e7ed"))
	if venue.staff.is_empty():ui.label(sidebar,Rect2(33,407+offset,494,54),"No employees yet.",19,MID,640)

func portrait(row: Control, worker: String,role: String) -> void:
	var look=load("res://runtime3d/appearance.gd")
	var avatar: Dictionary=look.employee(str(venue.id)+worker,role)
	ui.panel(row,Rect2(1,1,59,59),PALE,19)
	var face:=Face.new()
	UI.place(row,face,Rect2(3,3,55,55))
	face.setup(avatar,"head")

func in_home_region() -> bool:
	return region.id==game.bootstrap.character.homeRegionId

func vacancies() -> Array:
	if not in_home_region():return []
	return advertised_roles(venue)

static func advertised_roles(venue:Dictionary) -> Array:
	var options: Array=[]
	var offered: Array=venue.get("jobOpenings",[]) if venue.isNpc else ROLES.keys()
	for id in offered:
		if id in venue.get("waitingRoles",[]):continue
		if id=="bartender" and not venue.get("barWells",0):continue
		if ROLES.has(id) and id not in options:options.append(id)
	return options

static func job_rating(scores:Dictionary,id:String) -> String:
	var grade:Dictionary=scores.get(id,{})
	if not grade:return "No score in the last 30 days"
	return "30-day average   %.1f%%"%float(grade.average)

func job_choices() -> Array:
	if not in_home_region():return []
	return vacancies()+venue.get("waitingRoles",[])

func actions() -> void:
	var job=game.bootstrap.employment
	var owned: bool=game.bootstrap.ownedRestaurants.any(func(h):return h.id==venue.id)
	if owned:
		controls.work=ui.button(sidebar,Rect2(31,701,249,63),"My restaurant",game.navigate_to.bind(game.show_my_restaurant),LIME,INK,19)
	elif job and job.restaurantId==venue.id:
		controls.work=ui.button(sidebar,Rect2(31,701,249,63),"Go to work",game.clock_in_to_job.bind(job),LIME,INK,20)
	elif not in_home_region():
		ui.label(sidebar,Rect2(31,701,249,63),"Jobs in home region only",17,MID,650,CENTER)
	elif job:
		ui.label(sidebar,Rect2(31,701,249,63),"Already employed",18,MID,650,CENTER)
	elif job_choices().is_empty():
		ui.label(sidebar,Rect2(31,701,249,63),"Fully staffed",18,MID,650,CENTER)
	else:
		controls.work=ui.button(sidebar,Rect2(31,701,249,63),"Choose a job",jobs,LIME,INK,20)
	if (walk_ins(venue) or venue.get("serving",false)) and (not job or job.get("regionId")!=region.id):
		ui.label(sidebar,Rect2(293,701,236,63),"Local job needed to dine",17,MID,650,CENTER)
	elif walk_ins(venue):
		controls.visit=ui.button(sidebar,Rect2(293,701,236,63),"Visit as guest",visit_options,GOLD,INK,19)
	elif venue.get("lastSeatingReached",false):
		ui.label(sidebar,Rect2(293,701,236,63),"Last seating passed",17,MID,650,CENTER)
	elif venue.serving and venue.get("liveShift"):
		controls.visit=ui.button(sidebar,Rect2(293,701,236,63),"Visit as guest",visit_options,GOLD,INK,19)
	else:
		ui.label(sidebar,Rect2(293,701,236,63),"Closed to guests",17,MID,650,CENTER)

func visit_options() -> void:
	if applying or is_instance_valid(role_sheet):return
	role_sheet=ui.panel(sidebar,Rect2(16,367,528,413),WHITE,27)
	role_sheet.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(role_sheet,Rect2(19,7,484,53),"How many guests?",26,INK,820)
	ui.label(role_sheet,Rect2(19,61,484,39),"Large groups need nearby tables that can join.",17,MID,640)
	controls.sizes=[]
	for i in 16:
		var pick:Button=ui.button(role_sheet,Rect2(17+62*(i%8),117+77*floori(i/8.),55,64),str(i+1),pick_size.bind(i+1),PALE,INK,19)
		controls.sizes.append(pick)
	controls.cancel=ui.button(role_sheet,Rect2(17,316,159,63),"Cancel",go_back,PALE)
	controls.confirm=ui.button(role_sheet,Rect2(187,316,324,63),"Visit as guest",confirm_visit,GOLD,INK,19)
	pick_size(1)

func pick_size(count:int) -> void:
	party_size=count
	for i in controls.sizes.size():
		var b:Button=controls.sizes[i]
		UI.skin(b,LIME if i+1==count else PALE,LIME,PALE,17)
	controls.confirm.text="Find a table for %d"%count

func confirm_visit() -> void:
	if applying or not is_instance_valid(role_sheet):return
	role_sheet.hide()
	role_sheet.queue_free()
	role_sheet=null
	var proceed:=arrive_dining.bind(venue.duplicate(true),party_size)
	if game.has_method("choose_trip"):
		game.choose_trip({"kind":"dining","regionId":region.id,"id":venue.id,"name":venue.name,"partySize":party_size},proceed)
	else:proceed.call()

func arrive_dining(destination:Dictionary,count:int) -> void:
	if destination.id!=venue.get("id"):
		notice.text="The listing changed. Select the restaurant again."
		return
	party_size=count
	if walk_ins(destination):visit_npc()
	elif destination.serving and destination.get("liveShift"):game.join_shift(destination.liveShift.id,"guest","",count)

func visit_npc() -> void:
	if applying or not walk_ins(venue) or is_instance_valid(role_sheet):return
	applying=true
	controls.visit.disabled=true
	if controls.has("work"):controls.work.disabled=true
	notice.text="Checking for a table for %d…"%party_size
	game.api.post_json("/v1/restaurants/%s/visit"%venue.id,{"partySize":party_size},func(ok: bool,data: Dictionary,code: int):
		applying=false
		if not is_inside_tree():return
		controls.visit.disabled=false
		if controls.has("work"):controls.work.disabled=false
		if ok:
			game.join_shift(data.id,"guest","",party_size)
			return
		var reason: String=data.get("error",{}).get("message","No table is available.")
		if code==409:
			listing_changed(reason)
			return
		notice.text=reason)

func listing_changed(reason: String) -> void:
	conflict_cell=current
	conflict_text=reason
	notice.text=reason
	if is_instance_valid(role_sheet):
		role_sheet.hide()
		role_sheet.queue_free()
		role_sheet=null
		roles.clear()
	if controls.has("work"):controls.work.disabled=true
	if controls.has("visit"):controls.visit.disabled=true
	refresh()

func jobs() -> void:
	if applying or is_instance_valid(role_sheet) or job_choices().is_empty():return
	roles.clear()
	role_sheet=ui.panel(sidebar,Rect2(16,322,528,458),WHITE,27)
	role_sheet.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(role_sheet,Rect2(15,6,483,58),"Job applications",27,INK,820)
	controls.rating=ui.label(role_sheet,Rect2(16,63,500,39),"",17,MID,640)
	var i:=0
	for id in job_choices():
		var b: Button=ui.button(role_sheet,Rect2(15+253*(i%2),103+69*floori(i/2.),241,61),"",choose_role.bind(id),PALE,INK,18)
		ui.mark(b,11,10,45,id,WHITE,INK)
		var wage:int=int(venue.get("hourlyCents",{}).get(id,0))
		ui.label(b,Rect2(63,2,173,29 if wage else 56),ROLES[id],18,INK,760)
		if id in venue.get("waitingRoles",[]):
			ui.label(b,Rect2(63,30,173,26),"Waitlist",16,MID,730)
			b.tooltip_text="Wait for the next vacancy   ·   "+ui.money(wage)+"/hr"
		elif wage:
			var amount:String=ui.money(wage).trim_suffix(".00")
			ui.label(b,Rect2(63,30,173,26),amount+"/hr"+(" + tips" if id=="server" else ""),16,SEA,730)
		roles[id]=b
		i+=1
	if venue.isNpc:
		var growth: Panel=ui.panel(role_sheet,Rect2(15,218,494,137),PALE,19)
		ui.label(growth,Rect2(17,7,461,35),"Changing jobs here",19,INK,810)
		var guide: Label=ui.label(growth,Rect2(17,44,460,81),"Earn 200 XP here and average 80% on your last 10 tickets. If you’ve done fewer, all of them count.",17,MID,640)
		guide.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	controls.cancel=ui.button(role_sheet,Rect2(14,382,159,61),"Cancel",go_back,PALE)
	controls.hire=ui.button(role_sheet,Rect2(185,382,324,61),"Accept job",hire,LIME,INK,19)
	var active: String=game.bootstrap.character.activeRoleId
	choose_role(active if roles.has(active) else roles.keys()[0])

func choose_role(id: String) -> void:
	if applying or not roles.has(id):return
	role=id
	for key in roles:
		UI.skin(roles[key],Color("c4f4de") if key==id else PALE,SEA if key==id else Color.TRANSPARENT,Color("d9f7e6"),28)
	var pending:bool=application.get("restaurantId")==venue.id and application.get("roleId")==id
	var full:bool=id in venue.get("waitingRoles",[])
	controls.rating.text=job_rating(job_scores,id)
	if pending:
		controls.rating.text+="   ·   #%d of %d"%[application.position,application.total]
		controls.hire.text="Withdraw application"
	elif full:
		controls.rating.text+="   ·   Best score hired next"
		controls.hire.text="Join auto-hire waitlist"
	else:controls.hire.text="Accept   ·   "+ROLES[id]

func hire() -> void:
	if applying or not roles.has(role) or role not in job_choices():return
	applying=true
	controls.hire.disabled=true
	if application.get("restaurantId")==venue.id and application.get("roleId")==role:
		game.api.post_json("/v1/character/withdraw-application",{"id":application.id},func(ok:bool,data:Dictionary,_code:int):
			applying=false
			listing_changed("Application withdrawn." if ok else data.get("error",{}).get("message","Check your application.")))
		return
	if role in venue.get("waitingRoles",[]):
		game.api.post_json("/v1/restaurants/%s/apply"%venue.id,{"roleId":role,"wait":true},func(ok:bool,data:Dictionary,_code:int):
			applying=false
			if ok and data.get("employment"):game.load_bootstrap()
			else:listing_changed("Application saved. Check your rank in Jobs." if ok else data.get("error",{}).get("message","Check your application.")))
		return
	notice.text="Taking the job…"
	game.api.post_json("/v1/restaurants/%s/apply"%venue.id,{"roleId":role},func(ok: bool,data: Dictionary,code: int):
		applying=false
		if ok:game.load_bootstrap()
		elif code==409 and venue.isNpc:
			listing_changed(data.get("error",{}).get("message","This job is no longer available."))
		else:
			controls.hire.disabled=false
			notice.text=data.get("error",{}).get("message","Unable to accept this job."))

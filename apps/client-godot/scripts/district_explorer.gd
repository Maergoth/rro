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
const ROLES = {"server":"Server","host-busser":"Host / Busser","cook":"Cook","chef":"Chef","dishwasher":"Dishwasher","manager":"Manager"}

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
var role_sheet: Panel
var conflict_cell:=-1
var conflict_text:=""
var applying := false
var refreshing := false
var ready_for_input := false
var since_refresh := 0.0
var report: Label
var _entries := {}

func walk_ins(house: Dictionary) -> bool:
	return house.isNpc and not house.get("liveShift")

func setup(host, entry: Dictionary) -> void:
	ui=host
	game=ui.game
	region=entry
	var panel: Panel=ui.panel(self,Rect2(38,49,944,802),WHITE,40,true)
	ui.mark(panel,24,17,58,"owner",LIME,INK)
	ui.label(panel,Rect2(99,4,600,48),Town.city(entry)+"   ·   "+str(region.name),30,INK,860)
	back=ui.button(panel,Rect2(717,18,201,47),"World map",ui.dismiss,PALE,INK,18)
	report=ui.label(panel,Rect2(100,46,611,30),"Finding restaurants…",16,SEA,710)
	notice=ui.label(panel,Rect2(20,750,904,40),"",15,MID,670,CENTER)
	notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	game.status_label=notice
	ui.panel(self,Rect2(1002,49,560,802),WHITE,40,true)
	town=Town.new()
	town.quotes=game.bootstrap.get("plots",[])
	UI.place(self,town,Rect2(60,184,900,609))
	town.toolbar(panel,Vector2(24,83),896)
	town.picked.connect(select_site)
	refresh()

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
		region.sites.append({"cell":cell,"id":house.id,"name":house.name,"npc":house.isNpc,
			"rating":house.rating,"concept":house.concept,"serving":house.serving and not walk_ins(house),"location":house.location})
	region.sites.sort_custom(func(a,b):return a.cell<b.cell)
	if not places.has(current) and not Address.is_listed(region,current):
		current=first if first>=0 else Address.first_free(region)
	var state:={"market":region.market,"sites":region.sites}
	var changed:=state!=_entries
	if changed:
		_entries=state.duplicate(true)
		town.setup(region,current)
	var service: Dictionary=region.get("service",{})
	report.text="%s    ·    %d open    ·    %d for sale    ·    %s"%[ServiceClock.headline(service),open_count,Town.listings(region).size(),Town.next_sale(region)]
	report.mouse_filter=Control.MOUSE_FILTER_STOP
	report.tooltip_text=ServiceClock.details(service)
	notice.text="Gold   For sale      •      Green light   Serving      •      Teal   Player-owned      •      Scroll to zoom, drag to pan"
	if not ready_for_input or (not is_instance_valid(role_sheet) and (changed or previous!=places.get(current,{}) or current==conflict_cell)):
		select_site(current)
	if current==conflict_cell and conflict_text:notice.text=conflict_text
	conflict_cell=-1
	conflict_text=""
	ready_for_input=true

func select_site(cell: int) -> void:
	if applying:return
	if not places.has(cell) and not Address.is_listed(region,cell):return
	current=cell
	venue=places.get(current,{})
	town.select(cell)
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
	var tag:=Address.address(cell)+"    /    "+("NPC" if venue.isNpc else "PLAYER-OWNED")
	ui.label(sidebar,Rect2(32,22,320,44),tag,16,SEA,840)
	var idle:=walk_ins(venue)
	var pill: Panel=ui.panel(sidebar,Rect2(364,25,163,42),Color("cef5df") if venue.serving and not idle else PALE,22)
	ui.label(pill,Rect2(0,0,163,42),"Walk-ins" if idle else "Serving" if venue.serving else "Closed",17,SEA if venue.serving or idle else MID,800,CENTER)
	var title: Label=ui.label(sidebar,Rect2(30,68,502,58),venue.name,31 if venue.name.length()<27 else 24,INK,890)
	title.tooltip_text=venue.name
	ui.label(sidebar,Rect2(32,124,490,36),venue.concept+"   ·   "+venue.style,18,MID,610)
	var spot: Dictionary=venue.location
	var figures: Array=[
		["Reputation",spot.get("reputationGrade","—"),"Guest reviews average %.2f out of 5."%venue.rating],
		["Property value","%d pts"%int(spot.get("propertyValue",0)),Town.VALUE_HINT],
		["Price",Town.money(int(spot.get("priceCents",0))),Town.PRICE_HINT]
	]
	for i in figures.size():
		var stat: Panel=ui.panel(sidebar,Rect2(31+i*170,177,157,91),PALE,22)
		ui.label(stat,Rect2(2,8,153,32),figures[i][0],16,MID,660,CENTER)
		ui.label(stat,Rect2(2,36,153,45),figures[i][1],23,INK,830,CENTER)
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
	if venue.isNpc:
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
	ui.label(sidebar,Rect2(114,20,395,49),"Site "+Address.address(current)+"   ·   For sale",30,INK,880)
	ui.label(sidebar,Rect2(115,66,402,33),Town.next_sale(region),17,MID,650)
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
		controls.property=ui.button(sidebar,Rect2(33,703,494,65),"Compare plots at "+Address.address(current),explore_site,LIME,INK,20)
	else:ui.label(sidebar,Rect2(30,700,500,64),"You already own a restaurant.",18,MID,700,CENTER)

func settle() -> void:
	controls.settle=ui.button(sidebar,Rect2(33,703,494,65),"Settle in "+str(region.name),game.set_home_region.bind(region.id),LIME,INK,21)

func explore_site() -> void:
	game.navigate_to(game.show_found_restaurant)
	if is_instance_valid(game.property_market):game.property_market.choose_location(region,current)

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
			portrait(row,worker.name)
		else:ui.mark(row,2,4,54,worker.roleId,LIME,INK)
		ui.label(row,Rect2(71,3,191,54),worker.name,18,INK,740)
		ui.label(row,Rect2(264,3,130,54),ROLES.get(worker.roleId,"Staff"),17,SEA,700)
		var rank:="NPC" if worker.npc else "Owner" if worker.get("isOwner",false) else "Player"
		if worker.npc and worker.get("level"):rank="NPC · Lv %d"%worker.level
		ui.label(row,Rect2(395,3,89,54),rank,15,MID,670,HORIZONTAL_ALIGNMENT_RIGHT)
		UI.block(row,Rect2(70,62,414,1),Color("d6e7ed"))
	if venue.staff.is_empty():ui.label(sidebar,Rect2(33,407+offset,494,54),"No employees yet.",19,MID,640)

func portrait(row: Control, worker: String) -> void:
	# The face follows the generated employee when the list order changes.
	var seed_value:=absi((str(venue.id)+worker).hash())
	var look=load("res://runtime3d/appearance.gd")
	var avatar: Dictionary=look.account({})
	avatar.head=seed_value%20
	avatar.hair=(seed_value>>5)%21
	avatar.tone=(seed_value>>10)%14
	avatar.hair_primary=look.HAIR[(seed_value>>14)%8]
	avatar.hair_secondary=Color(avatar.hair_primary).lightened(.16).to_html(false)
	avatar.primary=look.DYES[(seed_value>>18)%6][0]
	ui.panel(row,Rect2(1,1,59,59),PALE,19)
	var face:=Face.new()
	UI.place(row,face,Rect2(3,3,55,55))
	face.setup(avatar,"head")

func vacancies() -> Array:
	var options: Array=[]
	var offered: Array=venue.get("jobOpenings",[]) if venue.isNpc else ROLES.keys()
	for id in offered:
		if ROLES.has(id) and id not in options:options.append(id)
	return options

func actions() -> void:
	var job=game.bootstrap.employment
	var owned: bool=game.bootstrap.ownedRestaurants.any(func(h):return h.id==venue.id)
	if owned:
		controls.work=ui.button(sidebar,Rect2(31,701,249,63),"My restaurant",game.navigate_to.bind(game.show_my_restaurant),LIME,INK,19)
	elif job and job.restaurantId==venue.id:
		controls.work=ui.button(sidebar,Rect2(31,701,249,63),"Clock in",game.clock_in_to_job.bind(job),LIME,INK,20)
	elif job:
		ui.label(sidebar,Rect2(31,701,249,63),"Already employed",18,MID,650,CENTER)
	elif venue.isNpc and vacancies().is_empty():
		ui.label(sidebar,Rect2(31,701,249,63),"Fully staffed",18,MID,650,CENTER)
	else:
		controls.work=ui.button(sidebar,Rect2(31,701,249,63),"Choose a job",jobs,LIME,INK,20)
	if walk_ins(venue):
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
	controls.cancel=ui.button(role_sheet,Rect2(17,316,159,63),"Back",select_site.bind(current),PALE)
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
	if walk_ins(venue):visit_npc()
	elif venue.serving and venue.get("liveShift"):game.join_shift(venue.liveShift.id,"guest","",party_size)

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
	if applying or is_instance_valid(role_sheet) or vacancies().is_empty():return
	roles.clear()
	role_sheet=ui.panel(sidebar,Rect2(16,322,528,458),WHITE,27)
	role_sheet.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(role_sheet,Rect2(15,6,483,58),"Open positions" if venue.isNpc else "Pick your duty",27,INK,820)
	ui.label(role_sheet,Rect2(16,63,500,39),"Accepting starts a job here immediately.",18,MID,640)
	var i:=0
	for id in vacancies():
		var b: Button=ui.button(role_sheet,Rect2(15+253*(i%2),127+82*floori(i/2.),241,65),"",choose_role.bind(id),PALE,INK,18)
		ui.mark(b,11,10,45,id,WHITE,INK)
		ui.label(b,Rect2(63,4,173,56),ROLES[id],18,INK,760)
		roles[id]=b
		i+=1
	if venue.isNpc:
		var growth: Panel=ui.panel(role_sheet,Rect2(15,218,494,137),PALE,19)
		ui.label(growth,Rect2(17,7,461,35),"Changing jobs here",19,INK,810)
		var guide: Label=ui.label(growth,Rect2(17,44,460,81),"Earn 200 job XP and average at least 80% on your last 10 tickets in this role here. If you’ve done fewer, we use those.",17,MID,640)
		guide.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	controls.cancel=ui.button(role_sheet,Rect2(14,382,159,61),"Back",select_site.bind(current),PALE)
	controls.hire=ui.button(role_sheet,Rect2(185,382,324,61),"Accept job",hire,LIME,INK,19)
	var active: String=game.bootstrap.character.activeRoleId
	choose_role(active if roles.has(active) else roles.keys()[0])

func choose_role(id: String) -> void:
	if applying or not roles.has(id):return
	role=id
	for key in roles:
		UI.skin(roles[key],Color("c4f4de") if key==id else PALE,SEA if key==id else Color.TRANSPARENT,Color("d9f7e6"),28)
	controls.hire.text="Accept   ·   "+ROLES[id]

func hire() -> void:
	if applying or not roles.has(role) or role not in vacancies():return
	applying=true
	controls.hire.disabled=true
	notice.text="Taking the job…"
	game.api.post_json("/v1/restaurants/%s/apply"%venue.id,{"roleId":role},func(ok: bool,data: Dictionary,code: int):
		applying=false
		if ok:game.load_bootstrap()
		elif code==409 and venue.isNpc:
			listing_changed(data.get("error",{}).get("message","This job is no longer available."))
		else:
			controls.hire.disabled=false
			notice.text=data.get("error",{}).get("message","Unable to accept this job."))

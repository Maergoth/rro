extends Control
## One storefront per occupied address. The regional snapshot owns the roster.
const UI = preload("res://scripts/atlas_ui.gd")
const Town = preload("res://scripts/neighborhood.gd")
const Address = preload("res://scripts/district.gd")
const Face = preload("res://scripts/creator_tile.gd")
const INK = Color("103e5d")
const SEA = Color("007c84")
const MID = Color("496c80")
const WHITE = Color("fbfeff")
const PALE = Color("e6f3f7")
const LIME = Color("beef69")
const GOLD = Color("ffde98")
const CENTER = HORIZONTAL_ALIGNMENT_CENTER
const ROLES = {"server":"Server","host-busser":"Host / Busser","cook":"Cook","chef":"Chef","dishwasher":"Dishwasher","manager":"Manager","owner":"Owner"}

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
var roles := {}
var role := ""
var role_sheet: Panel
var applying := false
var refreshing := false
var ready_for_input := false
var since_refresh := 0.0
var report: Label

func setup(host, entry: Dictionary) -> void:
	ui=host
	game=ui.game
	region=entry.duplicate(true)
	var panel: Panel=ui.panel(self,Rect2(38,49,944,802),WHITE,40,true)
	ui.mark(panel,24,23,61,"owner",LIME,INK)
	ui.label(panel,Rect2(104,16,600,66),region.name,37,INK,860)
	back=ui.button(panel,Rect2(704,25,212,53),"World map",ui.dismiss,PALE,INK,19)
	report=ui.label(panel,Rect2(105,72,786,31),"Finding restaurants…",17,SEA,710)
	notice=ui.label(panel,Rect2(28,744,887,50),"",17,MID,670,CENTER)
	notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	game.status_label=notice
	ui.panel(self,Rect2(1002,49,560,802),WHITE,40,true)
	refresh()

func _process(delta: float) -> void:
	since_refresh+=delta
	if since_refresh>15.0 and not refreshing and not applying and not is_instance_valid(role_sheet):refresh()

func refresh() -> void:
	refreshing=true
	since_refresh=0.0
	game.api.get_json("/v1/regions/%s/restaurants"%region.id,receive)

func receive(ok: bool, data: Dictionary, _code: int) -> void:
	refreshing=false
	if not is_inside_tree():return
	if not ok:
		notice.text="District unavailable. Retrying in 15 seconds."
		return
	var previous: Dictionary=venue
	var old_sites: Array=region.sites
	places={}
	region.sites=[]
	var open_count:=0
	var first:=-1
	for house in data.restaurants:
		var cell:=int(house.cell)
		if cell<0:continue
		if first<0:first=cell
		places[cell]=house
		open_count+=int(house.serving)
		region.sites.append({"cell":cell,"id":house.id,"name":house.name,"npc":house.isNpc,
			"rating":house.rating,"concept":house.concept,"serving":house.serving})
	region.sites.sort_custom(func(a,b):return a.cell<b.cell)
	if current<0:current=first if first>=0 else 0
	if not is_instance_valid(town) or region.sites!=old_sites:
		if is_instance_valid(town):
			town.hide()
			town.queue_free()
		town=Town.new()
		UI.place(self,town,Rect2(60,163,900,624))
		town.picked.connect(select_site)
		town.setup(region,current)
	report.text="%d restaurants    ·    %d serving now    ·    %d free sites"%[places.size(),open_count,int(region.capacity)-places.size()]
	notice.text="Select a storefront     •     Green light   Serving     •     Teal flag   Player-owned"
	if not ready_for_input or (not is_instance_valid(role_sheet) and previous!=places.get(current,{})):
		select_site(current)
	ready_for_input=true

func select_site(cell: int) -> void:
	if applying:return
	current=cell
	venue=places.get(current,{})
	town.select(cell)
	if is_instance_valid(sidebar):
		sidebar.hide()
		sidebar.queue_free()
	controls.clear()
	roles.clear()
	sidebar=ui.panel(self,Rect2(1002,49,560,802),WHITE,40,true)
	if venue.is_empty():
		ui.mark(sidebar,205,162,150,"owner",LIME,INK)
		ui.label(sidebar,Rect2(22,342,516,68),Address.address(cell)+"   ·   Vacant site",32,INK,820,CENTER)
		var hint: Label=ui.label(sidebar,Rect2(60,425,440,110),"Find this address in Explore properties when you’re ready to open a restaurant.",21,MID,600,CENTER)
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		if ui.first_home:settle()
		elif game.bootstrap.ownedRestaurants.is_empty() and region.id==game.bootstrap.character.homeRegionId:
			controls.property=ui.button(sidebar,Rect2(33,703,494,65),"Explore this site",explore_site,LIME,INK,20)
		return
	var tag:=Address.address(cell)+"    /    "+("NPC" if venue.isNpc else "PLAYER-OWNED")
	ui.label(sidebar,Rect2(32,22,320,44),tag,16,SEA,840)
	var pill: Panel=ui.panel(sidebar,Rect2(364,25,163,42),Color("cef5df") if venue.serving else PALE,22)
	ui.label(pill,Rect2(0,0,163,42),"Serving" if venue.serving else "Closed",17,SEA if venue.serving else MID,800,CENTER)
	var title: Label=ui.label(sidebar,Rect2(30,68,502,58),venue.name,31 if venue.name.length()<27 else 24,INK,890)
	title.tooltip_text=venue.name
	ui.label(sidebar,Rect2(32,124,490,36),venue.concept+"   ·   "+venue.style,18,MID,610)
	var figures: Array=[["Rating","%.2f / 5"%venue.rating],["Sanitation","%d%%"%venue.sanitation],["Guest draw","%.1f%%"%venue.market.share]]
	for i in figures.size():
		var stat: Panel=ui.panel(sidebar,Rect2(31+i*170,177,157,91),PALE,22)
		ui.label(stat,Rect2(2,8,153,32),figures[i][0],16,MID,660,CENTER)
		ui.label(stat,Rect2(2,36,153,45),figures[i][1],23,INK,830,CENTER)
	ui.label(sidebar,Rect2(32,281,493,39),"%d guests here    ·    %d of %d left in the district"%[venue.market.covers,venue.market.remaining,venue.market.budget],17,MID,660)
	ui.label(sidebar,Rect2(32,330,485,45),"Staff    ·    %d"%venue.staff.size(),24,INK,840)
	show_staff()
	if ui.first_home:settle()
	else:actions()

func settle() -> void:
	controls.settle=ui.button(sidebar,Rect2(33,703,494,65),"Settle in "+str(region.name),game.set_home_region.bind(region.id),LIME,INK,21)

func explore_site() -> void:
	game.navigate_to(game.show_found_restaurant)
	if is_instance_valid(game.property_market) and game.property_market.site_region.id==region.id:
		game.property_market.set_address(current)

func show_staff() -> void:
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(sidebar,scroll,Rect2(28,387,512,285))
	var members:=VBoxContainer.new()
	scroll.add_child(members)
	for worker in venue.staff:
		var row:=Control.new()
		row.custom_minimum_size=Vector2(485,65)
		members.add_child(row)
		if worker.npc and ResourceLoader.exists("res://runtime3d/appearance.gd"):
			portrait(row,worker.name)
		else:ui.mark(row,2,4,54,worker.roleId,LIME,INK)
		ui.label(row,Rect2(71,3,222,54),worker.name,18,INK,740)
		ui.label(row,Rect2(298,3,130,54),ROLES.get(worker.roleId,"Staff"),17,SEA,700)
		ui.label(row,Rect2(428,3,56,54),"NPC" if worker.npc else "Player",15,MID,670,HORIZONTAL_ALIGNMENT_RIGHT)
		UI.block(row,Rect2(70,62,414,1),Color("d6e7ed"))
	if venue.staff.is_empty():ui.label(sidebar,Rect2(33,407,494,54),"No employees yet.",19,MID,640)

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

func actions() -> void:
	var job=game.bootstrap.employment
	var owned: bool=game.bootstrap.ownedRestaurants.any(func(h):return h.id==venue.id)
	if owned:
		controls.work=ui.button(sidebar,Rect2(31,701,249,63),"My restaurant",game.navigate_to.bind(game.show_my_restaurant),LIME,INK,19)
	elif job and job.restaurantId==venue.id:
		controls.work=ui.button(sidebar,Rect2(31,701,249,63),"Clock in",game.clock_in_to_job.bind(job),LIME,INK,20)
	elif job:
		ui.label(sidebar,Rect2(31,701,249,63),"Already employed",18,MID,650,CENTER)
	else:
		controls.work=ui.button(sidebar,Rect2(31,701,249,63),"Choose a job",jobs,LIME,INK,20)
	if venue.serving and venue.liveShift:
		controls.visit=ui.button(sidebar,Rect2(293,701,236,63),"Visit as guest",game.join_shift.bind(venue.liveShift.id,"guest",""),GOLD,INK,19)
	else:
		ui.label(sidebar,Rect2(293,701,236,63),"Closed to guests",17,MID,650,CENTER)

func jobs() -> void:
	role_sheet=ui.panel(sidebar,Rect2(16,322,528,458),WHITE,27)
	role_sheet.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(role_sheet,Rect2(15,6,483,58),"Pick your duty",27,INK,820)
	ui.label(role_sheet,Rect2(16,63,500,39),"Accepting starts a job here immediately.",18,MID,640)
	var i:=0
	for id in ROLES:
		if id=="owner":continue
		var b: Button=ui.button(role_sheet,Rect2(15+253*(i%2),127+82*floori(i/2.),241,65),"",choose_role.bind(id),PALE,INK,18)
		ui.mark(b,11,10,45,id,WHITE,INK)
		ui.label(b,Rect2(63,4,173,56),ROLES[id],18,INK,760)
		roles[id]=b
		i+=1
	controls.cancel=ui.button(role_sheet,Rect2(14,382,159,61),"Back",select_site.bind(current),PALE)
	controls.hire=ui.button(role_sheet,Rect2(185,382,324,61),"Accept job",hire,LIME,INK,19)
	var active: String=game.bootstrap.character.activeRoleId
	choose_role(active if roles.has(active) else "server")

func choose_role(id: String) -> void:
	if applying:return
	role=id
	for key in roles:
		UI.skin(roles[key],Color("c4f4de") if key==id else PALE,SEA if key==id else Color.TRANSPARENT,Color("d9f7e6"),28)
	controls.hire.text="Accept   ·   "+ROLES[id]

func hire() -> void:
	if applying:return
	applying=true
	controls.hire.disabled=true
	notice.text="Taking the job…"
	game.api.post_json("/v1/restaurants/%s/apply"%venue.id,{"roleId":role},func(ok: bool,data: Dictionary,_code: int):
		applying=false
		if ok:game.load_bootstrap()
		else:
			controls.hire.disabled=false
			notice.text=data.get("error",{}).get("message","Unable to accept this job."))

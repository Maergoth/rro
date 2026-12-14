extends Control
# Shared by the dinner lobby, debrief and career job browser. Coordinates use
# project.godot's 1600x900 logical canvas. The host owns all gameplay state.

const UI = preload("res://scripts/atlas_ui.gd")
const District = preload("res://scripts/district.gd")
const Town = preload("res://scripts/neighborhood.gd")
var district: District
var toggle: Button
var local_entry: Dictionary = {}
var local_plan: Dictionary = {}
const SKY = preload("res://assets/atlas/sky.gdshader")
const COUNTRY_NAMES = {"us":"USA","ca":"Canada","mx":"Mexico","gb":"UK","fr":"France","jp":"Japan"}

signal pick_country(country: Dictionary)
signal pick_region(region: Dictionary)
var globe: WorldGlobe
var tabs: Dictionary = {}
var country: Dictionary = {}
var countries: Array = []
var side: Control
var status: Label
var active_region := ""
var career_region: Dictionary = {}
var choose_home := false

class Stars:
	extends Control
	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 724575
		for i in 520:
			var p := Vector2(rng.randf_range(0,900),rng.randf_range(0,900))
			if p.x<355 and p.y<158:continue
			var bright := rng.randf_range(.1,.65)
			var tint := Color("c9e7ff",bright)
			if i%45==0:
				draw_line(p-Vector2(0,4),p+Vector2(0,4),tint,.85,true)
				draw_line(p-Vector2(3,0),p+Vector2(3,0),tint,.85,true)
			draw_circle(p,rng.randf_range(.35,1.4),tint,true,-1,true)

func build(data: Array, selected: String, profile: String, back: Callable, shop: Callable, lobby := true, report := false) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	countries = data
	active_region = selected
	var bg := UI.block(self,Rect2(0,0,1600,900),Color.WHITE)
	bg.material = ShaderMaterial.new()
	bg.material.shader = SKY
	var stars := Stars.new()
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(self,stars,Rect2(0,0,900,900))
	globe = WorldGlobe.new()
	globe.controls_enabled = not report
	globe.set_countries(countries)
	globe.country_selected.connect(browse)
	globe.region_selected.connect(func(region: Dictionary):pick_region.emit(region))
	UI.place(self,globe,Rect2(0,85,900,704 if not report else 790))
	side = Control.new()
	UI.place(self,side,Rect2(900,84,700,816))
	UI.block(side,Rect2(0,0,700,816),Color("101f2e"))
	UI.block(side,Rect2(0,0,1,816),Color("394753"))
	UI.block(self,Rect2(0,0,1600,84),Color("0c1928"))
	UI.block(self,Rect2(0,83,1600,1),Color("394753"))
	UI.mark(self,"logo",43,16,49)
	UI.text(self,Rect2(111,15,365,52),"Rush & Revenue",34,UI.PAPER,700,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.block(self,Rect2(443,26,1,32),UI.RULE)
	var section := "CREW LOBBY" if lobby else ("HOME REGION" if choose_home else "FIND WORK")
	UI.text(self,Rect2(466,27,340,31),"SHIFT REPORT" if report else section,15,UI.GOLD,760,HORIZONTAL_ALIGNMENT_LEFT,false,2)
	var profile_name := UI.text(self,Rect2(776,21,381 if shop.is_valid() else 636,42),profile,18,UI.PAPER,620,HORIZONTAL_ALIGNMENT_RIGHT)
	profile_name.tooltip_text = profile
	if shop.is_valid():
		var outfit := UI.button(self,Rect2(1185,19,235,46),"      Customize & shop",shop)
		UI.mark(outfit,"hanger",20,10,25,UI.GOLD)
	var exit_btn := UI.button(self,Rect2(1439,19,120,46),"     Exit" if lobby or choose_home else "      Back",back)
	UI.skin(exit_btn,UI.CLEAR,UI.CLEAR,UI.TILE)
	UI.mark(exit_btn,"exit",18,12,22,UI.DIM)
	status = UI.text(self,Rect2(44,760,802,30),"",16,Color("ffa885"),700,HORIZONTAL_ALIGNMENT_CENTER)
	if not report:
		UI.text(self,Rect2(44,106,282,28),"Gray areas are locked",16,UI.DIM)
		globe.tooltip_text = "Drag to rotate, scroll to zoom"
		var controls := [
			["plus","Zoom in",globe.magnify.bind(1.25)],
			["minus","Zoom out",globe.magnify.bind(0.8)],
			["locate","Center market  ·  Right click",globe.recenter]
		]
		for i in controls.size():
			var btn := UI.button(self,Rect2(44,583+i*54,44,44),"",controls[i][2])
			btn.tooltip_text = controls[i][1]
			UI.skin(btn,Color("112234ea"),Color("425462"),Color("314e66"))
			UI.mark(btn,controls[i][0],10,10,24,UI.PAPER)
		var start := 42.0
		for code in WorldGlobe.ORDER:
			var entry := lookup(code)
			if entry.is_empty() or entry.regions.is_empty():continue
			var w := 114 if code in ["us","gb"] else 137
			var tab := UI.button(self,Rect2(start,799,w,60),"",browse.bind(entry))
			tab.tooltip_text = entry.name
			UI.flag(tab,code,18,20)
			UI.text(tab,Rect2(59,7,w-62,46),COUNTRY_NAMES[code],17,UI.PAPER,700)
			tabs[code] = tab
			start += w+8
		district = District.new()
		district.hide()
		UI.place(self,district,Rect2(0,85,900,703))
		if not lobby:district.http = get_parent().api
		toggle = UI.button(self,Rect2(666,106,190,46),"District map",toggle_map)
		toggle.tooltip_text = "Inspect restaurant locations in the selected region"
	if not selected.is_empty():
		locate(selected)
	elif not countries.is_empty():
		for code in WorldGlobe.ORDER:
			if tabs.has(code):
				browse(lookup(code))
				break

func show_district(entry: Dictionary,plan: Dictionary = {}) -> void:
	if not is_instance_valid(district):return
	var changed := local_entry!=entry or local_plan!=plan
	local_entry = entry
	local_plan = plan
	district.placing = plan.get("canPlace",false)
	if district.visible and (changed or district.data.is_empty() or district.data.id!=entry.id):
		district.update(local_entry,int(plan.get("site",-1)),plan.get("nearby",[]))

func toggle_map() -> void:
	if local_entry.is_empty():return
	district.visible = not district.visible
	globe.visible = not district.visible
	toggle.text = "World map" if district.visible else "District map"
	if district.visible:
		district.interval = 0.0
		district.update(local_entry,int(local_plan.get("site",-1)),local_plan.get("nearby",[]))

func lookup(id: String) -> Dictionary:
	for item in countries:
		if item.id==id:return item
	return {}

func locate(id: String) -> void:
	active_region = id
	for entry in countries:
		for region in entry.regions:
			if region.id==id:
				browse(entry)
				return

func browse(entry: Dictionary) -> void:
	country = entry
	var code: String = entry.id
	globe.show_country(code,active_region)
	for id in tabs:
		var tab: Button = tabs[id]
		if id==code:
			UI.skin(tab,Color("40352c"),UI.GOLD,Color("4d4135"))
			tab.get_child(1).add_theme_color_override("font_color",UI.GOLD)
		else:
			UI.skin(tab,UI.CLEAR,UI.CLEAR,Color("273c50"))
			tab.get_child(1).add_theme_color_override("font_color",UI.PAPER)
	pick_country.emit(country)

func setup_career(data: Array, home: String, profile: String, back: Callable, action: Callable) -> void:
	choose_home = home.is_empty()
	build(data,home,profile,back,Callable(),false)
	pick_country.connect(_career_country)
	pick_region.connect(_career_select)
	_career_country(country)
	var caption := "Set home region" if choose_home else "Browse jobs"
	var confirm := UI.button(side,Rect2(45,724,610,62),caption,func():
		if not career_region.is_empty():action.call(career_region)
	,21)
	UI.primary(confirm)
	confirm.name = "ConfirmRegion"

func _career_country(entry: Dictionary) -> void:
	for item in entry.regions:
		if item.id==active_region:
			_career_select(item)
			return
	if not entry.regions.is_empty():_career_select(entry.regions[0])

func _career_select(entry: Dictionary) -> void:
	career_region = entry
	show_district(entry)
	globe.region_id = entry.id
	globe.queue_redraw()
	var prior := side.get_node_or_null("Details")
	if prior:
		side.remove_child(prior)
		prior.queue_free()
	var panel := Control.new()
	panel.name = "Details"
	UI.place(side,panel,Rect2(45,25,610,686))
	UI.text(panel,Rect2(0,0,610,75),"Choose a home" if choose_home else "Find work",45,UI.PAPER,700,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.flag(panel,country.id,0,98,33)
	UI.text(panel,Rect2(51,83,550,48),country.name,24,UI.PAPER,700)
	for col in [["REGION",21,225],["TRAFFIC",246,100],["EXPENSES",363,90],["LICENSES",458,144]]:
		UI.text(panel,Rect2(col[1],158,col[2],28),col[0],13,UI.DIM,710,HORIZONTAL_ALIGNMENT_LEFT if col[0]=="REGION" else HORIZONTAL_ALIGNMENT_CENTER,false,2)
	var y := 196
	for district in country.regions:
		var row := UI.button(panel,Rect2(0,y,610,53),"",_career_select.bind(district))
		var tint: Color = UI.GOLD if district.id==entry.id else UI.PAPER
		if district.id==entry.id:UI.skin(row,Color("41372c"),UI.GOLD,Color("514334"))
		UI.text(row,Rect2(20,0,227,53),district.name,18,tint,670)
		for col in [[Town.level(int(district.demand),80,93),246,100],[Town.level(int(district.costIndex),65,82),363,90],["%d / %d"%[district.restaurantCount,district.capacity],458,144]]:
			UI.text(row,Rect2(col[1],0,col[2],53),col[0],18,tint,610,HORIZONTAL_ALIGNMENT_CENTER)
		y += 61
	UI.block(panel,Rect2(0,400,610,1),UI.RULE)
	UI.text(panel,Rect2(0,420,610,45),entry.name+" supplies",24,UI.PAPER,700)
	var x := 0
	for key in entry.resources:
		var score := int(entry.resources[key])
		UI.text(panel,Rect2(x,477,114,28),str(key).capitalize(),16,UI.DIM)
		UI.text(panel,Rect2(x,507,114,35),str(score),21,UI.MINT if score>=70 else UI.PAPER,700)
		UI.block(panel,Rect2(x,553,99,5),UI.RULE)
		UI.block(panel,Rect2(x,553,clampi(score,0,100)*0.99,5),UI.MINT if score>=70 else UI.GOLD)
		x += 126
	var caption := "Choose where to live and work. Busy regions draw more diners. Licenses show how many restaurants have opened against the region’s limit." if choose_home else "Choose a region to browse its restaurants. Visiting as a rival guest requires employment in the same region."
	var hint := UI.text(panel,Rect2(0,582,610,91),caption,18,UI.DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

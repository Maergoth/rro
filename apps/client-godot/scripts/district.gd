extends Control
# Shared addresses in the district map and property market.
const UI = preload("res://scripts/atlas_ui.gd")
signal selected(cell: int)
var tiles: Dictionary = {}
var data: Dictionary = {}
var chosen := -1
var buying := false
var placing := false
var caption: Label
var detail: Label
var owner_choice: Button
var legend: Label
var occupied: Dictionary = {}
var opponents: Array = []
var cells: Control
var info: Label
var http
var interval := 0.0
var pending := false

static func address(n: int) -> String:
	return char(65+n%10)+str(1+floori(n/10.0)) if n>=0 else "Full"

static func first_free(entry: Dictionary) -> int:
	var occupied_ids: Array = entry.sites.map(func(h):return int(h.cell))
	for i in int(entry.capacity):
		if not i in occupied_ids:return i
	return -1

static func distance(a: int,b: int) -> int:
	return absi(a%10-b%10)+absi(floori(a/10.0)-floori(b/10.0))

func _ready() -> void:
	var panel:=Panel.new()
	panel.add_theme_stylebox_override("panel",UI.box(Color("fbfeff"),Color.TRANSPARENT,46))
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(self,panel,Rect2(0,0,900,703))
	caption = UI.text(self,Rect2(43,16,605,53),"",35,Color("0c385b"),700,HORIZONTAL_ALIGNMENT_LEFT,false)
	info = UI.text(self,Rect2(44,72,815,30),"",16,Color("426f8c"))
	cells = Control.new()
	var scroll:=ScrollContainer.new()
	UI.place(self,scroll,Rect2(35,114,847,438))
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(cells)
	detail = UI.text(self,Rect2(47,558,805,41),"",20,Color("0c385b"),660)
	owner_choice = UI.button(self,Rect2(580,614,267,56),"Confirm location",commit)
	UI.primary(owner_choice)
	legend = UI.text(self,Rect2(48,620,800,42),"",16,Color("426f8c"),620)

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not http or pending or data.is_empty():return
	interval -= delta
	if interval>0:return
	pending = true
	interval = 8.0
	http.get_json("/v1/world",func(ok: bool,result: Dictionary,_status: int):
		pending = false
		if not ok:return
		for country in result.countries:
			for region in country.regions:
				if region.id==data.id:
					if region.sites!=data.sites or region.capacity!=data.capacity:
						data.sites=region.sites
						data.capacity=region.capacity
						update(data,chosen,[],buying)
					return)

func update(entry: Dictionary, at := -1, nearby: Array = [], pick := false) -> void:
	buying = pick
	data = entry
	occupied.clear()
	for site in entry.sites:occupied[int(site.cell)] = site
	chosen = at
	if buying and (chosen<0 or occupied.has(chosen)):chosen = first_free(data)
	opponents = nearby.map(func(h):return int(h.cell))
	if chosen>=0 and opponents.is_empty():
		var local: Array = occupied.keys().filter(func(k):return occupied[k].npc)
		local.sort_custom(func(a,b):return distance(a,chosen)<distance(b,chosen) if distance(a,chosen)!=distance(b,chosen) else a<b)
		opponents = local.slice(0,3)
	caption.text = entry.name
	var hint := "Select a building to inspect it"
	if buying:hint = "Pick an empty address"
	elif placing:hint = "Choose a starting site before the first shift"
	info.text = "%d restaurants    ·    %d free sites    ·    %s"%[occupied.size(),int(data.capacity)-occupied.size(),hint]
	owner_choice.visible = buying
	legend.size.x = 520 if buying else 800
	legend.text = "Gold   Nearby NPCs      •      Blue   Other NPCs      •      Mint   Players"
	if placing:legend.text = "1–3   Local rivals in order       •       Blue   Other NPCs       •       Mint   Starting site"
	owner_choice.disabled = chosen<0
	owner_choice.text = "Select "+address(chosen) if chosen>=0 else "Region full"
	tiles.clear()
	for node in cells.get_children():
		cells.remove_child(node)
		node.queue_free()
	var rows := ceili(data.capacity/10.0)
	var step := clampf(405.0/rows,50.0,61.0)
	var top := maxf(23,13.0+(413-step*rows)*0.5)
	cells.custom_minimum_size=Vector2(821,maxf(433,top+rows*step+4))
	for column in 10:
		UI.text(cells,Rect2(30+column*79,top-21,73,21),char(65+column),14,Color("426f8c"),700,HORIZONTAL_ALIGNMENT_CENTER)
	for row in rows:
		UI.text(cells,Rect2(0,top+step*row,28,step),str(row+1),15,Color("426f8c"),680,HORIZONTAL_ALIGNMENT_CENTER)
	for i in int(data.capacity):
		var x := 31+79*(i%10)
		var y := top+step*floori(i/10.0)+5
		var btn := UI.button(cells,Rect2(x,y,71,step-11),"",inspect.bind(i,true))
		btn.mouse_entered.connect(inspect.bind(i,false))
		btn.focus_entered.connect(inspect.bind(i,false))
		tiles[i] = btn
		var tint: Color = Color("bbdbe6")
		var fill := Color("e2f2f7")
		if i==chosen or occupied.has(i):
			var npc: bool = occupied.has(i) and bool(occupied[i].npc)
			tint = Color("008072") if not npc else (Color("b56a05") if opponents.has(i) else Color("1577ae"))
			fill = tint.lerp(Color.WHITE,.82)
			if i in opponents:
				UI.mark(btn,"owner",11,(step-37)*.5,26,tint)
				UI.text(btn,Rect2(38,0,25,step-11),str(opponents.find(i)+1),15,tint,700,HORIZONTAL_ALIGNMENT_CENTER)
			else:
				UI.mark(btn,"owner" if npc else "logo",21,(step-40)*.5,29,tint)
		elif buying or placing:
			UI.mark(btn,"plus",25,(step-32)*.5,20,Color("426f8c"))
		UI.skin(btn,fill,tint,Color("c3f4e4"),16)
	inspect(chosen if chosen>=0 else int(occupied.keys().front()) if occupied.size()>0 else 0,false)

func inspect(i: int, pressed: bool) -> void:
	if occupied.has(i):
		var r: Dictionary = occupied[i]
		detail.text = "%s    %s    ·    %s    ·    %.2f rating    ·    %s"%[address(i),r.name,"NPC" if r.npc else "Player",r.rating,"Serving" if r.serving else "Closed"]
	elif pressed and placing and chosen!=i:
		selected.emit(i)
	elif pressed and buying:
		update(data,i,[],true)
	else:
		detail.text = address(i)+"    "+(("Starting site" if placing else "Your site") if chosen==i else "Available")
	if (buying or placing) and chosen>=0 and i==chosen:
		var names: Array[String] = []
		for slot in opponents:names.append(occupied[slot].name)
		detail.text = "%s    %s"%[address(chosen),"   /   ".join(names)]

func commit() -> void:
	if buying and chosen>=0 and not occupied.has(chosen):selected.emit(chosen)

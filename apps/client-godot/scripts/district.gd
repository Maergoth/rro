extends Control
## Property picker uses the same streets, market data and camera as the job map.
const UI = preload("res://scripts/atlas_ui.gd")
const Town = preload("res://scripts/neighborhood.gd")
signal selected(cell: int)
var town := Town.new()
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
var info: Label
var http
var interval := 0.0
var pending := false

static func address(cell:int,entry:Dictionary={}) -> String:
	var points:Array=entry.get("market",{}).get("cells",[])
	var point:Dictionary=points[cell] if cell>=0 and cell<points.size() else {}
	if not point.get("address"):
		for shop:Dictionary in entry.get("sites",[]):
			if int(shop.cell)==cell:return Town.address(cell,point,shop)
	return Town.address(cell,point)

static func first_free(entry: Dictionary) -> int:
	var available:=Town.listings(entry)
	return int(available[0].cell) if not available.is_empty() else -1

static func is_listed(entry: Dictionary, cell: int) -> bool:
	var points: Array=entry.get("market",{}).get("cells",[])
	return cell>=0 and cell<points.size() and bool(points[cell].forSale) and not entry.sites.any(func(r):return int(r.cell)==cell)

func _ready() -> void:
	var panel:=Panel.new()
	panel.add_theme_stylebox_override("panel",UI.box(Color("fbfeff"),Color.TRANSPARENT,24))
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(self,panel,Rect2(0,0,900,703))
	caption=UI.text(self,Rect2(29,4,400,44),"",25,Town.INK,860)
	info=UI.text(self,Rect2(403,6,466,41),"",15,Town.TEAL,710,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.place(self,town,Rect2(43,99,814,491))
	town.toolbar(self,Vector2(27,50),846)
	town.picked.connect(inspect)
	detail=UI.text(self,Rect2(30,594,631,45),"",17,Town.INK,760)
	legend=UI.text(self,Rect2(30,638,626,49),"",14,Color("426f8c"),650)
	legend.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	owner_choice=UI.button(self,Rect2(673,615,199,56),"Select location",commit)
	UI.primary(owner_choice)

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not http or pending or data.is_empty():return
	interval-=delta
	if interval>0:return
	pending=true
	interval=12.0
	http.get_json("/v1/world",_received)

func _received(ok: bool,result: Dictionary,_status: int) -> void:
	pending=false
	if not ok or not is_inside_tree():return
	for country in result.countries:
		for entry in country.regions:
			if entry.id!=data.id:continue
			if entry.market!=data.market or entry.sites!=data.sites:
				var lost:=buying and not is_listed(entry,chosen)
				data.merge(entry,true)
				update(data,chosen,[],buying)
				if lost:
					chosen=-1
					town.select(-1)
					detail.text="That listing changed. Choose another gold address."
					owner_choice.disabled=true
					owner_choice.text="Pick a site"
			return

func update(entry: Dictionary, at := -1, nearby: Array = [], pick := false) -> void:
	buying=pick
	data=entry
	occupied.clear()
	for site in entry.sites:occupied[int(site.cell)]=site
	chosen=at
	if buying and not is_listed(entry,at):chosen=first_free(entry)
	opponents=nearby.map(func(h):return int(h.cell))
	town.setup(entry,chosen)
	tiles=town.tiles
	caption.text=Town.city(entry)+"   ·   "+str(entry.name)
	info.text="%d for sale   ·   %s"%[Town.listings(entry).size(),Town.next_sale(entry)]
	owner_choice.visible=buying
	owner_choice.disabled=not is_listed(entry,chosen)
	legend.text="Gold addresses are for sale. Select a storefront to inspect a rival. Drag to pan and scroll to zoom."
	if chosen>=0 and tiles.has(chosen):inspect(chosen)
	elif buying:detail.text="No sites currently listed."
	elif not occupied.is_empty():inspect(occupied.keys().front())

func _distance(cell: int) -> float:
	var a: Dictionary=town.cells[chosen]
	var b: Dictionary=town.cells[cell]
	return Vector2((a.x-b.x)*12.0,(a.y-b.y)*9.0).length_squared()

func inspect(i: int) -> void:
	if occupied.has(i):
		var r: Dictionary=occupied[i]
		town.select(i)
		detail.text="%s    %s    ·    %s"%[address(i,data),r.name,"NPC" if r.npc else "Player"]
		legend.text="\n".join(Town.shop_summary(town.cells[i]))
		legend.tooltip_text=Town.VALUE_HINT+"\n"+Town.PRICE_HINT
		legend.mouse_filter=Control.MOUSE_FILTER_STOP
		owner_choice.disabled=true
		owner_choice.text="Pick a site"
		owner_choice.tooltip_text=""
		return
	if not is_listed(data,i):return
	if placing and chosen!=i:
		selected.emit(i)
		return
	chosen=i
	town.select(i)
	var local: Array=occupied.keys().filter(func(k):return occupied[k].npc)
	local.sort_custom(func(a,b):return _distance(a)<_distance(b))
	opponents=local.slice(0,3)
	var c: Dictionary=town.cells[i]
	detail.text="%s   ·   %s   ·   %s"%[address(i,data),Town.feature(c,town.quotes).get("name","For sale"),Town.lot_summary(c,town.quotes)]
	legend.text=Town.LOT_HINT
	legend.tooltip_text=""
	owner_choice.disabled=false
	owner_choice.text="Select location"
	owner_choice.tooltip_text=address(i,data)

func commit() -> void:
	if buying and not owner_choice.disabled and is_listed(data,chosen):selected.emit(chosen)

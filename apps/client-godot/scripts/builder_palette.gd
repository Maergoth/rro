class_name BuilderPalette
extends VBoxContainer
## A single searchable catalog stays next to the 3D property during every edit.
const UI=preload("res://scripts/atlas_ui.gd")
const GROUPS=["Dining","Kitchen","Service","Decor","Storage","Utility","Office","Floors","Walls","Patio"]
const OPENINGS={"door":"Door","service-door":"Service door","window":"Window","arch":"Dining arch"}
signal tool_selected(tool: String, catalog_id: String)
var content: Dictionary={}
var layout: Dictionary={}
var group:="Dining"
var search:=LineEdit.new()
var scroll:=ScrollContainer.new()
var cards:=VBoxContainer.new()
var group_buttons: Dictionary={}
var summary:=Label.new()
var site
var choices: Array=[]
var selected: Dictionary={}
var selected_card: Button
var tiles: Dictionary={}
var armed: Dictionary={}

func _ready() -> void:
	add_theme_constant_override("separation",8)
	custom_minimum_size.x=314
	var top:=Label.new()
	top.text="Build & furnish"
	top.add_theme_font_override("font",UI.font(760,true))
	top.add_theme_font_size_override("font_size",25)
	top.add_theme_color_override("font_color",UI.PAPER)
	add_child(top)
	search.placeholder_text="Search all items"
	search.clear_button_enabled=true
	search.text_changed.connect(func(_term: String):refresh())
	search.text_submitted.connect(func(_term: String):search.release_focus())
	search.gui_input.connect(func(ev: InputEvent):
		if ev.is_action_pressed("ui_cancel"):
			search.clear()
			search.release_focus()
			refresh()
			search.accept_event())
	add_child(search)
	var groups:=GridContainer.new()
	groups.columns=5
	add_child(groups)
	for category in GROUPS:
		var b:=UI.button(groups,Rect2(),category,choose_group.bind(category),13)
		b.custom_minimum_size=Vector2(59,32)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		group_buttons[category]=b
	summary.add_theme_font_size_override("font_size",14)
	summary.add_theme_color_override("font_color",UI.MINT)
	add_child(summary)
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	cards.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation",6)
	scroll.add_child(cards)
	var clear:=UI.button(self,Rect2(),"Pointer    ·    Esc",select_catalog.bind("select",""),15)
	clear.custom_minimum_size.y=36
	site.tool_changed.connect(highlight)
	rebuild()

func choose_group(key: String) -> void:
	group=key
	search.clear()
	select_catalog("select","")
	refresh()

func highlight(tool: String, id: String) -> void:
	selected={"tool":tool,"id":id}
	if is_instance_valid(selected_card):UI.skin(selected_card,Color("173954"),Color("2b526b"),Color("245377"),12)
	selected_card=tiles.get(tool+"/"+id)
	if is_instance_valid(selected_card):UI.skin(selected_card,Color("225966"),UI.MINT,Color("245377"),12)

func select_catalog(tool: String, id: String) -> void:
	search.release_focus()
	tool_selected.emit(tool,id)

func set_layout(data: Dictionary) -> void:
	var first:=layout.is_empty()
	layout=data
	if first and not data.width:choose_group("Patio")
	for tile in cards.get_children():
		if tile is Button:tile.disabled=tile.get_meta("price",0)>layout.treasuryCents or (not layout.width and tile.get_meta("interior",true))

func rebuild() -> void:
	choices=[]
	for item in content.furniture:
		var item_id: String=item.id
		add_entry("object",item_id,item.category,item.name,item,select_catalog.bind("object", item_id))
	var build: Dictionary=content.construction
	for item in build.surfaces:
		add_entry("floor",item.id,"Floors",item.label,item,select_catalog.bind("floor",item.id))
	for opening in OPENINGS:
		var base: Dictionary=build.wallStyles.filter(func(item):return item.id=="painted-plaster")[0]
		add_entry(opening,base.id,"Walls",OPENINGS[opening],base,select_catalog.bind(opening,base.id))
	for item in build.wallStyles:
		add_entry("wall",item.id,"Walls",item.label,item,select_catalog.bind("wall",item.id))
	for item in site.tray:
		add_entry("prop",item.id,"Patio",item.name,item,select_catalog.bind("prop",item.id))
	refresh()

func add_entry(tool: String,id: String,category: String,caption: String,item: Dictionary,callback: Callable) -> void:
	choices.append({"tool":tool,"id":id,"category":category,"caption":caption,"item":item,"callback":callback})

func refresh() -> void:
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	tiles={}
	var query:=search.text.strip_edges().to_lower()
	for tag in group_buttons:
		var b: Button=group_buttons[tag]
		if query.is_empty() and tag==group:UI.primary(b)
		else:
			UI.skin(b,Color("13334c"),Color("386481"),Color("225275"))
			for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:b.add_theme_color_override(state,UI.PAPER)
	for entry in choices:
		if query.is_empty():
			if entry.category!=group:continue
		elif not (entry.caption+" "+entry.category+" "+entry.id+" "+str(entry.item.get("tier",""))).to_lower().contains(query):continue
		add_card(entry)
	scroll.scroll_vertical=0
	summary.text="%d items    ·    Click or drag into place"%tiles.size()
	if tiles.is_empty():summary.text="No matches. Try a shorter search."
	elif query=="" and group=="Walls":summary.text="Drag along a grid edge to draw a wall"
	elif query=="" and group=="Floors":summary.text="Drag a rectangle to replace the tiles"
	elif query=="" and group=="Patio":summary.text="Click for styles or drag for the base style"
	if selected:highlight(selected.tool,selected.id)
	if layout:set_layout(layout)

func get_icon(item: Dictionary) -> Texture2D:
	var id: String=item.id
	for path in ["res://assets/objects/generated/%s.png"%item.get("assetId",id),"res://assets/objects/generated/%s.png"%id,
		"res://assets/objects/%s.svg"%{"prep":"prep-table","plants":"plant"}.get(id,id)]:
		if ResourceLoader.exists(path):return load(path)
	if item.has("code") and site.thumbs.has(item.code):
		var atlas:=AtlasTexture.new()
		atlas.atlas=site.thumbs[item.code]
		atlas.region=Rect2(Vector2.ZERO,atlas.atlas.get_size()/Vector2(3,2))
		return atlas
	return null

func add_card(entry: Dictionary) -> void:
	var item: Dictionary=entry.item
	var patio: bool=entry.tool=="prop"
	var price: int=item.variants[0].priceCents if patio else item.costCents
	var scores: Dictionary=item.variants[0].stats if patio else item.get("ratings",{})
	var stats: String="Form %d    ·    Function %d"%[scores.get("form",0),scores.get("function",0)]
	if entry.category=="Walls":stats="Click an edge for an opening" if entry.tool!="wall" else "Drag along an edge"
	if item.get("burners"):stats+="    ·    %d burners"%item.burners
	var pit: Dictionary=item.get("dishPit",{})
	var suffix: String=" / tile" if entry.tool=="floor" else " / edge" if entry.category=="Walls" else ""
	var upkeep: int=scores.get("upkeepCents",item.get("upkeepCents",0))
	var detail: String=("From " if patio else "")+site.cash(price)+suffix
	if upkeep>0:detail+="    ·    "+site.cash(upkeep)+" / month"
	var tile:=UI.button(cards,Rect2(),"",entry.callback)
	tiles[entry.tool+"/"+entry.id]=tile
	tile.set_meta("price",price)
	tile.set_meta("interior",not patio)
	tile.custom_minimum_size.y=98 if pit else 78
	UI.skin(tile,Color("173954"),Color("2b526b"),Color("245377"),12)
	var icon:=get_icon(item)
	if icon:
		var bg:=Panel.new()
		bg.mouse_filter=MOUSE_FILTER_IGNORE
		bg.add_theme_stylebox_override("panel",UI.box(Color("f9f2e3"),Color.TRANSPARENT,9))
		UI.place(tile,bg,Rect2(9,11,56,56))
		var img:=TextureRect.new()
		img.mouse_filter=MOUSE_FILTER_IGNORE
		img.texture=icon
		img.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		UI.place(tile,img,Rect2(12,14,50,50))
	var x:=74 if icon else 12
	var caption: String=entry.caption
	if pit:caption=caption.replace("High-Temperature","High-Temp")
	UI.text(tile,Rect2(x,5,292-x,23),caption,16,UI.PAPER,750)
	UI.text(tile,Rect2(x,29,292-x,19),detail,14,UI.GOLD,700)
	UI.text(tile,Rect2(x,50,292-x,20),stats,13,Color("b2d6e7"))
	tile.tooltip_text=entry.caption+"\n"+detail+"\n"+stats
	if pit:
		var capacity: String="Holds %d dirty   ·   %d clean"%[pit.dirtyCapacity,pit.cleanCapacity]
		UI.text(tile,Rect2(x,70,292-x,20),capacity,14,UI.MINT,730)
		tile.tooltip_text+="\n"+capacity
	if entry.tool in ["object","prop"]:
		tile.gui_input.connect(arm.bind(entry.tool,entry.id))

func arm(event: InputEvent,tool: String,id: String) -> void:
	if site.pending:return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		armed={"tool":tool,"id":id,"origin":event.global_position}

func _input(event: InputEvent) -> void:
	if armed.is_empty():return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		if event.position.distance_to(armed.origin)>8:
			search.release_focus()
			site.start_drag(armed.tool,armed.id,event.position)
			armed={}
	elif event is InputEventMouseButton or event is InputEventKey:armed={}

extends Panel
## Shared catalog for the overhead and first-person tools.
const UI=preload("res://scripts/atlas_ui.gd")
const Draft=preload("res://scripts/home_draft.gd")
const WHITE:=Color("fbfeff")
const INK:=Color("103957")
const SEA:=Color("007c80")
const MID:=Color("466d81")
const PALE:=Color("eaf6fa")
const LIME:=Color("beef69")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const Finishes=preload("res://scripts/finishes.gd")
const FLOORS:Dictionary=Finishes.FLOORS
const WALLS:Dictionary=Finishes.WALLS
const TOOLS:={"solid":"Wall","door":"Door","window":"Window","erase":"Erase"}
signal selected(tool:String,id:String,serial:String)
var draft:Draft
var icons:={}
var tab:="Furniture"
var tabs:={}
var cards:={}
var categories:={}
var category:="Walls"
var departments:Array[String]=["All furniture"]
var department:=0
var browse:Control
var section:Label
var displayed:=""
var wall:="painted-plaster"
var kind:="solid"
var scroll:ScrollContainer
var grid:GridContainer
var note:Label
var total:Label
var title:Label
var counts:={}

static func button(parent:Control,rect:Rect2,caption:String,callback:Callable,fill:=PALE,pt:=17) -> Button:
	var b:=UI.button(parent,rect,caption,callback,pt)
	skin(b,fill)
	return b

static func skin(b:Button,fill:Color,selected:=false) -> void:
	UI.skin(b,fill,SEA if selected else Color.TRANSPARENT,fill.lerp(Color("bdebf1"),.48),16)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:b.add_theme_color_override(key,INK)
	b.add_theme_color_override("font_disabled_color",Color("557387"))
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,16,2))

func setup(data:Draft,room) -> void:
	draft=data
	add_theme_stylebox_override("panel",UI.box(WHITE,Color.TRANSPARENT,24))
	title=UI.text(self,Rect2(22,10,218,43),"Build & furnish",25,INK,780,HORIZONTAL_ALIGNMENT_LEFT,true)
	total=UI.text(self,Rect2(231,12,145,40),"",16,SEA,800,HORIZONTAL_ALIGNMENT_RIGHT)
	var i:=0
	for label in ["Furniture","Storage","Build"]:
		tabs[label]=button(self,Rect2(16+i*124,61,118,43),label,switch.bind(label))
		i+=1
	note=UI.text(self,Rect2(22,110,352,53),"",15,MID,640)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	browse=Control.new()
	UI.place(self,browse,Rect2(16,115,365,42))
	button(browse,Rect2(0,0,48,42),"‹",browse_by.bind(-1),PALE,24)
	button(browse,Rect2(317,0,48,42),"›",browse_by.bind(1),PALE,24)
	section=UI.text(browse,Rect2(48,0,269,42),"",17,SEA,780,CENTER)
	for def in draft.state.furniture:
		var group:String=def.get("department","")
		if group and not departments.has(group):departments.append(group)
	scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(self,scroll,Rect2(14,171,381,542))
	grid=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",9)
	grid.add_theme_constant_override("v_separation",9)
	scroll.add_child(grid)
	var definitions:Array=draft.state.furniture.duplicate()
	for id in FLOORS:
		if not Finishes.STYLES.has(id):definitions.append({"id":id})
	if draft.state.home.tenure=="rent":
		category="Floors"
	else:
		categories.Walls=button(self,Rect2(16,115,176,42),"Walls & doors",show_category.bind("Walls"))
		categories.Floors=button(self,Rect2(199,115,182,42),"Floors",show_category.bind("Floors"))
	icons=room.thumbnails(definitions)
	switch(tab)

func browse_by(step:int) -> void:
	department=posmod(department+step,departments.size())
	switch("Furniture")

func show_category(next:String) -> void:
	category=next
	switch("Build")

func switch(next:String) -> void:
	tab=next
	scroll.scroll_vertical=0
	selected.emit("","","")
	refresh()

func refresh() -> void:
	total.text="%d / %d placed"%[draft.placed,draft.state.home.objectLimit]
	for key in tabs:skin(tabs[key],LIME if key==tab else PALE)
	for key in categories:
		categories[key].visible=tab=="Build"
		skin(categories[key],Color("c8f0e3") if key==category else PALE,key==category)
	browse.visible=tab=="Furniture" and departments.size()>1
	section.text="%s   ·   %d / %d"%[departments[department],department+1,departments.size()]
	note.visible=not browse.visible and (tab!="Build" or not categories)
	# Finish swatches depend on the active category only. Keep the palette
	# and its scroll position intact through long runs of brush strokes.
	if tab=="Build" and displayed==category:return
	displayed=category if tab=="Build" else ""
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	cards.clear()
	counts.clear()
	for item in Draft.pieces(draft.floors):
		var group:String=draft.catalog[item.definitionId].category
		counts[group]=counts.get(group,0)+1
	if tab=="Build":
		build_tab()
		return
	var inventory:={}
	for serial in draft.stored:
		var id:String=draft.stored[serial]
		if not inventory.has(id):inventory[id]=[]
		inventory[id].append(serial)
	var stored:=tab=="Storage"
	if stored:
		note.text="%d stored  ·  %d / %d total pieces\nPlace a stored piece for free."%[draft.stored.size(),draft.owned.size()+draft.purchases,draft.state.storageLimit]
		if inventory.is_empty():note.text="Storage is empty. Select an owned piece in the room and press X to store it."
	else:
		note.text="Buy on save. The first %d of each kind add their stat bonus."%draft.state.home.bonusSlots
	for def in draft.state.furniture:
		var stock:Array=inventory.get(def.id,[])
		if stored and stock.is_empty():continue
		if not stored and department and def.get("department")!=departments[department]:continue
		var serial:String=stock[0] if stored else ""
		var issue:=draft.purchase_issue(def.id,stored)
		var card:=make_card(def.id,choose.bind("piece",def.id,serial),172)
		card.disabled=not issue.is_empty()
		card.tooltip_text=issue if issue else "%s  ·  %d × %d tiles\nBuy on save. The first %d of each kind add bonuses."%[def.name,def.width,def.height,draft.state.home.bonusSlots]
		if not issue and def.get("carpet",false):card.tooltip_text+="\nWalk on it or layer furniture over it."
		var heading:="%d stored"%stock.size() if stored else UI.money(def.priceCents)
		UI.text(card,Rect2(11,4,93,26),heading,15,SEA,850)
		UI.text(card,Rect2(104,4,60,26),"%d × %d"%[def.width,def.height],14,MID,730,HORIZONTAL_ALIGNMENT_RIGHT)
		picture(card,def.id,Rect2(33,22,108,87))
		UI.text(card,Rect2(4,107,167,27),def.name,14 if len(def.name)>16 else 17,INK,790,CENTER)
		var bonus:="+%.1f %s"%[def.bonus,str(def.stat).capitalize()]
		if counts.get(def.category,0)>=draft.state.home.bonusSlots:bonus="Bonus at limit"
		if not stored and stock:bonus="%d in storage"%stock.size()
		if issue:bonus="Limit reached" if not issue.begins_with("You need") else "Short on cash"
		UI.text(card,Rect2(4,133,167,27),bonus,15,Color("ac452b") if issue else SEA,690,CENTER)

func picture(card:Button,id:String,rect:Rect2) -> void:
	var image:=TextureRect.new()
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter=MOUSE_FILTER_IGNORE
	image.texture=icons[id]
	UI.place(card,image,rect)

func make_card(id:String,callback:Callable,h:int) -> Button:
	var card:=button(grid,Rect2(),"",callback)
	card.custom_minimum_size=Vector2(175,h)
	cards[id]=card
	return card

func build_tab() -> void:
	note.text="Price per changed tile. Rental walls and openings stay fixed."
	if category=="Walls":
		for tool in TOOLS:
			var b:=make_card(tool,choose.bind(tool,wall,""),44)
			b.text=TOOLS[tool]
			if draft.rates and tool in ["door","window"]:b.text+=" +"+UI.money(draft.rates.openings[tool])
		for id in WALLS:
			var b:=make_card(id,finish.bind(id),56)
			swatch(b,id,Rect2(10,8,40,40),Color(WALLS[id][1]))
			UI.text(b,Rect2(57,4,115,24),WALLS[id][0],15,INK,710)
			if draft.rates:UI.text(b,Rect2(57,27,115,24),UI.money(draft.rates.walls[id])+" / edge",14,SEA,700)
		return
	for id in FLOORS:
		var card:=make_card(id,choose.bind("floor",id,""),109)
		if Finishes.STYLES.has(id):
			swatch(card,id,Rect2(50,7,75,48),Color.WHITE)
		else:
			picture(card,id,Rect2(48,0,80,59))
		UI.text(card,Rect2(5,54,164,30),FLOORS[id],16,INK,730,CENTER)
		if draft.rates:
			var price:=UI.money(draft.rates.floors[id])+" / tile"
			if draft.state.home.get("listingId")=="plot":price+=" + "+UI.money(draft.rates.framingCents)+" bare"
			UI.text(card,Rect2(3,80,169,24),price,14,SEA,740,CENTER)

func swatch(card:Button,id:String,rect:Rect2,fallback:Color) -> void:
	var sample:=ColorRect.new()
	sample.mouse_filter=MOUSE_FILTER_IGNORE
	sample.color=fallback
	sample.material=Finishes.sample(id)
	UI.place(card,sample,rect)

func finish(id:String) -> void:
	wall=id
	choose("solid" if kind=="erase" else kind,id,"")

func choose(tool:String,id:String,serial:String) -> void:
	if tool in TOOLS:
		kind=tool
		id=wall
	selected.emit(tool,id,serial)

func highlight(tool:String,id:String) -> void:
	for key in cards:
		var active:bool=key==id or key==tool
		skin(cards[key],Color("d4f6e0") if active else PALE,active)

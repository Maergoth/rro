extends Panel
const Bindings=preload("res://scripts/control_bindings.gd")
## Shared catalog for the overhead and first-person tools.
const UI=preload("res://scripts/atlas_ui.gd")
const Draft=preload("res://scripts/home_draft.gd")
const Grade=preload("res://scripts/work_gear.gd")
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
var parcel_tools:=[]
var icons:={}
var room_view
var pending:={}
var collections:Array[String]=[]
var series:=0
var tab:="Furniture"
var previous_tab:="Furniture"
var tabs:={}
var cards:={}
var categories:={}
var category:="Walls"
var by_room:Array[Dictionary]=[]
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

func setup(data:Draft,room,has_garden:=false) -> void:
	draft=data
	room_view=room
	add_theme_stylebox_override("panel",UI.box(WHITE,Color.TRANSPARENT,24))
	var can_build:bool=draft.state.home.tenure=="own"
	title=UI.text(self,Rect2(22,10,218,43),"Build & furnish" if can_build else "Furnish rental",25,INK,780,HORIZONTAL_ALIGNMENT_LEFT,true)
	total=UI.text(self,Rect2(231,12,145,40),"",16,SEA,800,HORIZONTAL_ALIGNMENT_RIGHT)
	var widths:={"Furniture":110,"Sets":64,"Storage":96,"Build":77,"Rugs":77}
	if has_garden:widths={"Furniture":89,"Sets":53,"Storage":75,"Build":59,"Rugs":59,"Garden":73}
	var i:=0
	for label in widths:
		if label==("Rugs" if can_build else "Build"):continue
		tabs[label]=button(self,Rect2(16+i,61,widths[label],43),label,switch.bind(label),PALE,15 if has_garden else 16)
		i+=widths[label]+(4 if has_garden else 6)
	if has_garden:tabs.Garden.tooltip_text=Bindings.hint("Garden and paving   ·   G")
	note=UI.text(self,Rect2(22,110,352,53),"",15,MID,640)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	browse=Control.new()
	UI.place(self,browse,Rect2(16,115,365,42))
	button(browse,Rect2(0,0,48,42),"‹",browse_by.bind(-1),PALE,24)
	button(browse,Rect2(317,0,48,42),"›",browse_by.bind(1),PALE,24)
	section=UI.text(browse,Rect2(48,0,269,42),"",17,SEA,780,CENTER)
	# Group across collections and price tiers. Keep the authored room,
	# type and variant order without mutating the shared catalogue.
	var rooms:={}
	for def in draft.state.furniture:
		var group:String=def.get("department","")
		if group and not departments.has(group):departments.append(group)
		if not rooms.has(group):rooms[group]={}
		var fixture_group:String=def.category
		if not rooms[group].has(fixture_group):rooms[group][fixture_group]=[]
		rooms[group][fixture_group].append(def)
		var slug:String=def.get("collection","")
		if slug and slug not in collections:collections.append(slug)
	by_room.clear()
	for groups:Dictionary in rooms.values():
		for variants:Array in groups.values():by_room.append_array(variants)
	tabs.Sets.disabled=collections.is_empty()
	scroll=ScrollContainer.new()
	scroll.get_v_scroll_bar().value_changed.connect(func(_value):set_process(not pending.is_empty()))
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(self,scroll,Rect2(14,171,381,542))
	grid=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",9)
	grid.add_theme_constant_override("v_separation",9)
	scroll.add_child(grid)
	if can_build:
		categories.Walls=button(self,Rect2(16,115,142,42),"Walls & doors",show_category.bind("Walls"),PALE,16)
		categories.Floors=button(self,Rect2(164,115,94,42),"Floors",show_category.bind("Floors"),PALE,16)
		categories.Switches=button(self,Rect2(264,115,117,42),"Switches",show_category.bind("Switches"),PALE,16)
	switch(tab)

func browse_by(step:int) -> void:
	if tab=="Sets":
		series=posmod(series+step,collections.size())
		switch(tab)
		return
	department=posmod(department+step,departments.size())
	switch("Furniture")

func show_category(next:String) -> void:
	if not categories.has(next):return
	category=next
	switch("Build")

func switch(next:String) -> void:
	if not tabs.has(next):return
	if tab!="Garden":previous_tab=tab
	tab=next
	scroll.scroll_vertical=0
	selected.emit("","","")
	refresh()
	if tab=="Build" and category=="Switches":choose("switch","","")

func refresh() -> void:
	for key in tabs:skin(tabs[key],LIME if key==tab else PALE)
	for key in categories:
		categories[key].visible=tab=="Build"
		skin(categories[key],Color("c8f0e3") if key==category else PALE,key==category)
	browse.visible=tab=="Sets" or (tab=="Furniture" and departments.size()>1)
	section.text="%s   ·   %d / %d"%[departments[department],department+1,departments.size()]
	scroll.visible=tab!="Garden"
	note.visible=scroll.visible and not browse.visible and (tab!="Build" or not categories)
	if tab=="Garden":
		total.tooltip_text="Decorations placed in your garden"
		set_process(false)
		return
	total.text="%d/%d total"%[draft.collection_size(),draft.state.storageLimit]
	total.tooltip_text="%d placed across all floors, %d in storage"%[draft.placed,draft.stored.size()]
	# Finish swatches depend on the active category only. Keep the palette
	# and its scroll position intact through long runs of brush strokes.
	var parcel:=[draft.level,draft.plan.get("buildSite",false),draft.plan.has("garage")]
	if tab=="Build" and displayed==category and category!="Switches" and parcel_tools==parcel:
		if category!="Walls":return
		var next_level:=draft.floors.size()+1 if draft.can_add_level() else 0
		if (cards.add_level.get_meta("target_floor") if cards.has("add_level") else 0)==next_level:return
	parcel_tools=parcel
	displayed=category if tab=="Build" else ""
	grid.columns=1 if displayed=="Switches" else 2
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	cards.clear()
	pending.clear()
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
	var set_size:=0
	var collected:=0
	var owned:=draft.owned.values()
	for id in draft.sales:owned.erase(draft.owned[id])
	if stored:
		note.text="%d stored  ·  %d placed across all floors\nPlace a stored piece for free."%[draft.stored.size(),draft.placed]
		if inventory.is_empty():note.text=Bindings.hint("Storage is empty. Select an owned piece in the room and press X to store it.")
	elif tab=="Rugs":
		note.text="Rental floors stay fixed. Lay a rug over the floor and arrange furniture on top."
	else:
		note.text="Buy on save. The first %d of each kind add their stat bonus."%draft.state.home.bonusSlots
	for def in by_room:
		var stock:Array=inventory.get(def.id,[])
		if stored and stock.is_empty():continue
		if tab=="Rugs" and not def.get("carpet",false):continue
		if tab=="Furniture" and department and def.get("department")!=departments[department]:continue
		if tab=="Sets":
			if def.get("collection","")!=collections[series]:continue
			set_size+=1
			if def.id in owned:collected+=1
		var reward:bool=def.get("rewardOnly",false)
		var exclusive:bool=def.get("auctionOnly",false) or reward
		var serial:String=stock[0] if stock and (stored or exclusive) else ""
		var issue:=draft.purchase_issue(def.id,not serial.is_empty())
		var card:=make_card(def.id,choose.bind("piece",def.id,serial),172)
		card.disabled=not issue.is_empty()
		card.tooltip_text="%s  ·  %d × %d tiles\n"%[def.name,def.width,def.height]
		card.tooltip_text+=issue if issue else ("Place from storage." if serial else "Buy on save.")
		card.tooltip_text+="\nThe first %d of each kind add bonuses."%draft.state.home.bonusSlots
		if def.get("compact",false):card.tooltip_text+="\nHalf the stat bonus. Shares the full-size appliance limit."
		if not issue and def.get("carpet",false):card.tooltip_text+="\nWalk on it or layer furniture over it."
		var heading:="%d stored"%stock.size() if serial else ("Earned" if reward else ("Auction" if exclusive else UI.money(def.priceCents)))
		UI.text(card,Rect2(10,4,85,26),heading,14,SEA,850)
		UI.text(card,Rect2(78,4,87,26),Grade.grade(def),14,Grade.tint(def),790,HORIZONTAL_ALIGNMENT_RIGHT)
		picture(card,def.id,Rect2(33,26,108,82))
		UI.text(card,Rect2(4,107,167,27),def.name,14 if len(def.name)>16 else 17,INK,790,CENTER)
		var bonus:="+%s %s"%[def.bonus,str(def.stat).capitalize()]
		if counts.get(def.category,0)>=draft.state.home.bonusSlots:bonus="Bonus at limit"
		if not stored and stock:bonus="%d in storage"%stock.size()
		if issue and exclusive and not serial:bonus="Already placed" if def.id in owned else ("Shift reward" if reward else "Auction only")
		elif issue:bonus="Short on cash" if issue.begins_with("You need") else "Limit reached"
		var tint:=Grade.tint(def) if exclusive else (Color("ac452b") if issue else SEA)
		UI.text(card,Rect2(4,133,167,27),bonus,15,tint,690,CENTER)
	if tab=="Sets":section.text="%s   ·   %d / %d owned"%[collections[series].capitalize(),collected,set_size]

# Bake visible thumbnails and one row ahead. Hidden rooms do no catalog work.
func _process(_delta:float) -> void:
	if not pending or not is_visible_in_tree():return
	var batch:=[]
	for id in pending:
		var y:float=cards[id].position.y-scroll.scroll_vertical
		if y < -200 or y > scroll.size.y+140:continue
		batch.append(draft.catalog.get(id,{"id":id}))
		if batch.size()==10:break
	if batch.is_empty():
		set_process(false)
		return
	icons.merge(room_view.thumbnails(batch))
	for def in batch:
		pending[def.id].texture=icons[def.id]
		pending.erase(def.id)
	set_process(not pending.is_empty())

func picture(card:Button,id:String,rect:Rect2) -> void:
	var image:=TextureRect.new()
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter=MOUSE_FILTER_IGNORE
	if id in icons:image.texture=icons[id]
	else:
		pending[id]=image
		set_process(true)
	UI.place(card,image,rect)

func make_card(id:String,callback:Callable,h:int) -> Button:
	var card:=button(grid,Rect2(),"",callback)
	card.custom_minimum_size=Vector2(175,h)
	cards[id]=card
	return card

func build_tab() -> void:
	if category=="Switches":
		switch_tab()
		return
	if category=="Walls":
		for tool in TOOLS:
			var b:=make_card(tool,choose.bind(tool,wall,""),44)
			b.text=TOOLS[tool]
			if draft.rates and tool in ["door","window"]:b.text+=" +"+UI.money(draft.rates.openings[tool])
		if not draft.floors[0].get("buildSite",false) and not draft.apartment():
			var expand:=make_card("expand",choose.bind("expand","",""),44)
			expand.text="Build on full lot"
			expand.tooltip_text="Keep your house and open the surrounding land for building."
		elif draft.level==0 and not draft.apartment():
			var door:=make_card("garage",choose.bind("garage","",""),44)
			door.text="Move garage door" if draft.plan.has("garage") else "Garage door"
			door.tooltip_text="4 m wide. Place toward the street with 7 m of clear space behind it. Bare tiles receive a concrete floor."
			if draft.plan.has("garage"):
				var remove:=make_card("remove_garage",choose.bind("remove_garage","",""),44)
				remove.text="Remove bay"
				remove.tooltip_text="Keep the floor and walls. Switch home parking to the curb."
		if draft.can_add_level():
			var upper:=make_card("add_level",choose.bind("add_level","",""),44)
			var target:=draft.floors.size()+1
			upper.set_meta("target_floor",target)
			upper.text="Stairs to %d   %s"%[target,UI.money(draft.flight_price())]
			upper.tooltip_text="Install one flight to open floor %d for building. The stairs line up on every level."%target
		if draft.stairwell.has_area():
			var stairs:=make_card("stairs",choose.bind("stairs","",""),44)
			stairs.text="Move stairs"
			stairs.tooltip_text="Move every flight and landing together for free."
		if cards.has("add_level")!=cards.has("stairs"):
			var scope:=UI.text(grid,Rect2(),"2 × 3 tiles" if draft.can_add_level() else "Top floor reached",15,SEA,680,CENTER)
			scope.custom_minimum_size=Vector2(175,44)
		for id in WALLS:
			var b:=make_card(id,finish.bind(id),56)
			swatch(b,id,Rect2(10,8,40,40),Color(WALLS[id][1]))
			UI.text(b,Rect2(57,4,115,24),WALLS[id][0],15,INK,710)
			if draft.rates:UI.text(b,Rect2(57,27,115,24),UI.money(draft.rates.walls[id])+" / edge",14,SEA,700)
		return
	if draft.plan.get("buildSite",false):
		var bare:=make_card("bare",choose.bind("floor","bare",""),109)
		bare.text="Remove floor"
		bare.tooltip_text="Return tiles to bare ground or bare slab. Demolition gives no refund."
	for id in FLOORS:
		var card:=make_card(id,choose.bind("floor",id,""),109)
		if Finishes.STYLES.has(id):
			swatch(card,id,Rect2(50,7,75,48),Color.WHITE)
		else:
			picture(card,id,Rect2(48,0,80,59))
		UI.text(card,Rect2(5,54,164,30),FLOORS[id],16,INK,730,CENTER)
		if draft.rates:
			var price:=UI.money(draft.rates.floors[id])+" / tile"
			if draft.state.home.get("listingId")=="plot" and draft.rates.framingCents>0:price+=" + "+UI.money(draft.rates.framingCents)+" bare"
			UI.text(card,Rect2(3,80,169,24),price,14,SEA,740,CENTER)

func switch_tab() -> void:
	var b:=make_card("switch",choose.bind("switch","",""),52)
	b.custom_minimum_size.x=358
	b.text="Place or remove a light switch"
	var help:=UI.text(grid,Rect2(),"Click a solid wall to add a switch for free. Click it again to remove it.\n\nSwitches control all ceiling lights above the same floor finish on this level. Lamps have their own controls.",16,MID,640)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size=Vector2(358,150)
	var count:={}
	for tile in draft.plan.cells:
		if not draft.level or not draft.steps.has_point(Vector2i(tile.x,tile.y)):count[tile.surfaceId]=0
	for wall in draft.plan.switches:
		var id:String=draft.cell_at(draft.plan,int(wall.x),int(wall.y)).surfaceId
		count[id]=count.get(id,0)+1
	var heading:=UI.text(grid,Rect2(),"Floor %d    ·    Switches by finish"%(draft.level+1),18,INK,790)
	heading.custom_minimum_size=Vector2(358,42)
	for id in count:
		var row:=Panel.new()
		row.custom_minimum_size=Vector2(358,44)
		row.add_theme_stylebox_override("panel",UI.box(PALE,Color.TRANSPARENT,12))
		grid.add_child(row)
		UI.text(row,Rect2(13,0,198,44),FLOORS.get(id,id),16,INK,690)
		var amount:int=count[id]
		UI.text(row,Rect2(210,0,134,44),"1 switch" if amount==1 else "%d switches"%amount,15,SEA if amount else MID,720,HORIZONTAL_ALIGNMENT_RIGHT)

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
	if tool!="piece" and draft.state.home.tenure!="own":return
	if tool in TOOLS:
		kind=tool
		id=wall
	selected.emit(tool,id,serial)

func highlight(tool:String,id:String) -> void:
	for key in cards:
		var active:bool=key==id or key==tool
		skin(cards[key],Color("d4f6e0") if active else PALE,active)

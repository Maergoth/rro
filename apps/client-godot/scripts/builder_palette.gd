class_name BuilderPalette
extends VBoxContainer
const Bindings=preload("res://scripts/control_bindings.gd")
## A single searchable catalog stays next to the 3D property during every edit.
const UI=preload("res://scripts/atlas_ui.gd")
const Offer=preload("res://scripts/builder_offer.gd")
const Finishes=preload("res://scripts/finishes.gd")
const CHECKLIST:="Opening checklist"
const ROTATION:="Rotation"
const LEVELS:={"required":"Required to open","recommended":"Recommended","optional":"Optional"}
const GROUPS=["Dining","Kitchen","Service","Decor","Storage","Utility","Office","Floors","Walls","Patio"]
const OPENINGS={"door":"Door","service-door":"Service door","window":"Window","arch":"Dining arch","erase":"Remove a partition"}
const WALL_TOOLS={"wall":"Solid","door":"Door","service-door":"Service","window":"Window","arch":"Arch","erase":"Erase"}
const SPACES={"":"All","dining":"Dining","bar":"Bar","kitchen":"Kitchen","bathroom":"Bathroom","outdoor":"Outdoor"}
var filters:=GridContainer.new()
var wall_tool:="wall"
var space:=""
signal tool_selected(tool: String, catalog_id: String)
signal open_supplies
signal refresh_shop
var content: Dictionary={}
var layout: Dictionary={}
var group:="Dining"
var search:=LineEdit.new()
var scroll:=ScrollContainer.new()
var cards:=VBoxContainer.new()
var group_buttons: Dictionary={}
var summary:=Label.new()
var limits:Label
var perspective:Button
var turn_left:Button
var turn_right:Button
var site
var choices: Array=[]
var selected: Dictionary={}
var selected_card: Button
var tiles: Dictionary={}
var armed: Dictionary={}
var checklist:Button
var specials:Button
var reload_shop:Button
var offers:Dictionary={}
var ranks:Dictionary={}
var section:String=""
var at_rotation:float=0.
var refreshed:=false
var storeys:=HBoxContainer.new()
var previous:Button
var following:Button
var storey:Label
var add_storey:Button
const UPPER_GROUPS:=["Lot","Floors","Walls","Decor"]

func _ready() -> void:
	add_theme_constant_override("separation",8)
	custom_minimum_size.x=314
	var header:=HBoxContainer.new()
	add_child(header)
	var top:=Label.new()
	top.text="Build & furnish"
	top.add_theme_font_override("font",UI.font(760,true))
	top.add_theme_font_size_override("font_size",25)
	top.add_theme_color_override("font_color",UI.PAPER)
	top.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(top)
	reload_shop=UI.button(header,Rect2(),"Refresh",_refresh_shop,14)
	reload_shop.custom_minimum_size=Vector2(95,31)
	reload_shop.tooltip_text="Refresh stock. The timer shows when the selection changes."
	reload_shop.hide()
	var nav:=HBoxContainer.new()
	add_child(nav)
	checklist=UI.button(nav,Rect2(),CHECKLIST,choose_group.bind(CHECKLIST),15)
	checklist.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	checklist.custom_minimum_size=Vector2(194,38)
	checklist.hide()
	specials=UI.button(nav,Rect2(),ROTATION,choose_group.bind(ROTATION),15)
	specials.custom_minimum_size=Vector2(106,38)
	specials.hide()
	var timer:=Timer.new()
	add_child(timer)
	timer.timeout.connect(_update_time)
	timer.start(15.)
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
	add_child(storeys)
	storeys.hide()
	var land:=UI.button(storeys,Rect2(),"Lot tools",choose_group.bind("Lot"),15)
	land.custom_minimum_size=Vector2(89,34)
	group_buttons["Lot"]=land
	previous=UI.button(storeys,Rect2(),"−",_change_floor.bind(-1),18)
	previous.tooltip_text="View one floor below"
	storey=Label.new()
	storey.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	storey.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	storey.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	storeys.add_child(storey)
	following=UI.button(storeys,Rect2(),"+",_change_floor.bind(1),18)
	following.tooltip_text="View one floor above"
	for arrow in [previous,following]:arrow.custom_minimum_size=Vector2(33,34)
	add_storey=UI.button(storeys,Rect2(),"Add floor",_new_floor,14)
	add_storey.custom_minimum_size=Vector2(83,34)
	add_storey.tooltip_text="Start an empty floor over the top level"
	add_child(filters)
	summary.add_theme_font_size_override("font_size",14)
	summary.add_theme_color_override("font_color",UI.MINT)
	summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	summary.custom_minimum_size.x=300
	add_child(summary)
	limits=UI.text(self,Rect2(),"",14,UI.PAPER,700,HORIZONTAL_ALIGNMENT_CENTER)
	limits.custom_minimum_size.y=22
	limits.hide()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	cards.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation",6)
	scroll.add_child(cards)
	var turns:=HBoxContainer.new()
	add_child(turns)
	turn_left=UI.button(turns,Rect2(),"Turn −90°",site.rotate_held.bind(-1),15)
	turn_right=UI.button(turns,Rect2(),"Turn +90°",site.rotate_held.bind(1),15)
	for button in [turn_left,turn_right]:
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y=36
	turns.hide()
	site.holding_piece.connect(func(active:bool):turns.visible=active and site.iso.eye_view)
	var tools:=HBoxContainer.new()
	add_child(tools)
	perspective=UI.button(tools,Rect2(),"First person   ·   V",site.toggle_view,15)
	perspective.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	perspective.custom_minimum_size=Vector2(162,44)
	perspective.tooltip_text=Bindings.hint("Walk with WASD, aim with the mouse and click to pick up or place a piece. Tab returns to the catalog.")
	UI.primary(perspective)
	site.view_changed.connect(_view_changed)
	var clear:=UI.button(tools,Rect2(),"Cancel   ·   Esc",select_catalog.bind("select",""),15)
	clear.custom_minimum_size=Vector2(128,44)
	site.tool_changed.connect(highlight)
	rebuild()

func _change_floor(step:int) -> void:
	if site.pending:return
	if site.iso.eye_view:site.toggle_view()
	site.go_level(site.draft.level+step)

func _new_floor() -> void:
	select_catalog("add-storey","")
	choose_group("Floors")

func _levels() -> void:
	storeys.visible=layout.has("site")
	if not storeys.visible:return
	var level:int=layout.level
	storey.text="Floor %d"%(level+1)
	previous.disabled=level==0
	following.disabled=level>=layout.site.upper.size()
	add_storey.disabled=not following.disabled or level>=3
	for key in group_buttons:
		group_buttons[key].disabled=level>0 and key not in UPPER_GROUPS
		group_buttons[key].tooltip_text="Available on the ground floor" if group_buttons[key].disabled else ""
		group_buttons[key].add_theme_color_override("font_disabled_color",Color("7893a8"))
	if level and group not in UPPER_GROUPS:group="Floors"

func _lot_card(tool:String,id:String,title:String,detail:String) -> void:
	var card:=UI.button(cards,Rect2(),"",select_catalog.bind(tool,id),15)
	card.custom_minimum_size.y=58
	card.tooltip_text=title+"\n"+detail
	tiles[tool+"/"+id]=card
	UI.skin(card,Color("173954"),Color("2b526b"),Color("245377"),12)
	UI.text(card,Rect2(12,6,270,22),title,16,UI.PAPER,750)
	UI.text(card,Rect2(12,29,270,21),detail,13,UI.GOLD,680)

func _lot_cards() -> void:
	var level:int=layout.level
	summary.text="Lay floors and walls anywhere on the lot." if not level else "Build over the shaded floor below. Add stairs from the lower floor."
	if level<3:_lot_card("stairs","","Build stairs","3 × 8 tiles   ·   $1,000 plus landing")
	if layout.site.stairs:_lot_card("remove-stairs","","Remove stairs","Select the flight on either floor")
	_lot_card("strip","","Remove flooring","Drag a rectangle   ·   No refund")
	if level and level==layout.site.upper.size():_lot_card("remove-storey","","Remove this floor","Includes its stairs   ·   Undo available")
	if not level:
		for opt in layout.get("parkingOptions",[]):
			if opt.slot!="space":continue
			_lot_card("bay",opt.sku,opt.name,site.cash(opt.priceCents)+"   ·   4 × 8.5 m   ·   Q / E turns")
	if selected:highlight(selected.tool,selected.id)

func _view_changed(first:bool) -> void:
	perspective.text="Plan view   ·   V" if first else "First person   ·   V"
	if layout:refresh()

func choose_group(key: String) -> void:
	group=key
	section=""
	space=""
	wall_tool="wall"
	search.clear()
	select_catalog("select","")
	refresh()

func highlight(tool: String, id: String) -> void:
	selected={"tool":tool,"id":id}
	if is_instance_valid(selected_card):UI.skin(selected_card,Color("173954"),Color("2b526b"),Color("245377"),12)
	selected_card=tiles.get(tool+"/"+id)
	if not selected_card and tool in OPENINGS:selected_card=tiles.get("wall/"+id)
	if is_instance_valid(selected_card):UI.skin(selected_card,Color("225966"),UI.MINT,Color("245377"),12)

func select_catalog(tool: String, id: String) -> void:
	search.release_focus()
	if group=="Walls" and search.text.strip_edges().is_empty():
		if tool=="wall":tool=wall_tool
		elif tool in OPENINGS:wall_tool=tool
	tool_selected.emit(tool,id)

func _filter(key:String) -> void:
	if site.pending:return
	if group=="Walls":
		wall_tool=key
		var style:String=selected.id if selected.get("tool","") in WALL_TOOLS else "painted-plaster"
		select_catalog(wall_tool,style)
		var offset:=scroll.scroll_vertical
		refresh()
		scroll.set_deferred("scroll_vertical",offset)
	else:
		space=key
		select_catalog("select","")
		refresh()

func _filters(enabled:bool) -> void:
	for b in filters.get_children():
		filters.remove_child(b)
		b.queue_free()
	filters.visible=enabled and group in ["Floors","Walls"]
	if not filters.visible:return
	var wall:=group=="Walls"
	filters.columns=3
	var labels:=WALL_TOOLS if wall else SPACES
	for key:String in labels:
		var b:=UI.button(filters,Rect2(),labels[key],_filter.bind(key),13)
		b.custom_minimum_size.y=29
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if key in OPENINGS:b.tooltip_text=OPENINGS[key]
		if key==(wall_tool if wall else space):UI.skin(b,Color("146f73"),UI.MINT,Color("23506a"),9)

func _refresh_shop() -> void:
	if site.pending or (site.plan and site.draft.dirty()):return
	refreshed=true
	refresh_shop.emit()

func _update_time() -> void:
	if not at_rotation:return
	var mins:=ceili((at_rotation-Time.get_unix_time_from_system())/60.)
	reload_shop.text="↻   %dh %02dm"%[floori(mins/60.),mins%60] if mins>0 else "↻   Refresh"
	if mins<=0 and not refreshed and not site.drag and not site.brush:_refresh_shop()

func set_layout(data: Dictionary) -> void:
	var first:=layout.is_empty()
	var last_rotation:=at_rotation
	layout=data
	_levels()
	site.fit.prepare(data)
	limits.visible=data.has("objectLimit") and data.has("outdoorLimit")
	if limits.visible:
		limits.text="Decor  %d / %d"%[data.objects.size(),data.objectLimit] if data.get("level",0) else "Indoor  %d / %d     ·     Patio  %d / %d"%[data.objects.size(),data.objectLimit,data.outside.size(),data.outdoorLimit]
		limits.add_theme_color_override("font_color",UI.GOLD if data.objects.size()>=data.objectLimit or data.outside.size()>=data.outdoorLimit else UI.PAPER)
	var opening:Dictionary=data.get("openingChecklist",{})
	var shop:Dictionary=data.get("equipmentShop",{})
	checklist.visible=not opening.is_empty()
	specials.visible=not shop.is_empty()
	reload_shop.visible=not shop.is_empty()
	at_rotation=float(shop.get("refreshAt",0))*.001
	if at_rotation!=last_rotation:refreshed=false
	_update_time()
	if opening:
		var required:Array=opening.items.filter(func(row):return row.level=="required")
		var count:=required.filter(func(row):return row.have>=row.need).size()
		checklist.text="Opening   ·   Ready" if opening.ready else "Opening checklist   %d/%d"%[count,required.size()]
		checklist.tooltip_text="Review required, recommended and optional purchases."
		if first and not opening.ready:group=CHECKLIST
	if first and not data.width and not opening:group="Patio"
	if data.has("site") and not data.cells and (first or group==CHECKLIST):group="Floors"
	offers.clear()
	var rewards:=0
	for offer in shop.get("offers",[]):
		if not offers.has(offer.definitionId):offers[offer.definitionId]=[]
		offers[offer.definitionId].append(offer)
		rewards+=int(offer.get("owned",0))
	specials.text="Rewards  %d"%rewards if rewards else ROTATION
	specials.tooltip_text="Rotating offers and earned equipment"
	var offset:=scroll.scroll_vertical
	refresh()
	if offset:scroll.set_deferred("scroll_vertical",offset)

func _budget() -> void:
	if not layout:return
	var net_pricing:bool=layout.has("draftVersion") and site.draft.dirty()
	for tile in cards.get_children():
		if tile is Offer:tile.set_budget(layout.treasuryCents,layout.width>0)
		elif tile.has_meta("price"):
			# Repainting a pending finish can lower the total even with no cash left.
			var revisit:bool=net_pricing and tile.get_meta("finish",false)
			tile.disabled=(not revisit and tile.get_meta("price")>layout.treasuryCents) or (not layout.width and tile.get_meta("interior",true))

func _open_need(row:Dictionary) -> void:
	if site.pending:return
	select_catalog("select","")
	if row.has("fix"):
		if site.iso.eye_view:site.toggle_view()
		for item in layout.objects:
			if item.id!=row.fix.id:continue
			var point:Vector2=site.size*.5
			if site.iso.placed.has(item.id):point=site.at(site.iso.placed[item.id].position)
			site.place_ring({"slot":"indoor","sku":item.definitionId,"ref":item.id,"point":point,"entry":item})
			return
	match row.get("action",""):
		"supplies":open_supplies.emit()
		"floor":
			if layout.width:choose_group("Floors")
			else:
				if site.iso.eye_view:site.toggle_view()
				site.place_ring({"slot":"build","sku":"","ref":0,"point":site.size*.5})
		"door":
			choose_group("Walls")
			if layout.width:_filter("door")
		_:
			section=row.id
			refresh()

func _minimum_price(row:Dictionary) -> int:
	if row.have>=row.need or row.has("fix") or row.id=="pos":return -1
	var cheapest:=-1
	for sku in row.definitionIds:
		for offer in offers.get(sku,[]):
			if offer.stock!=null and offer.stock<=0:continue
			if layout.has("objectLimit") and layout.objects.size()>=layout.objectLimit:return -2
			if not site.fit.has_space(offer):
				if cheapest==-1:cheapest=-2
				continue
			if cheapest<0 or offer.costCents<cheapest:cheapest=int(offer.costCents)
	return cheapest

func _opening() -> void:
	var opening:Dictionary=layout.get("openingChecklist",{})
	if not opening:return
	var estimate:=0
	var fixes:=0
	var cramped:=false
	for level in LEVELS:
		var items:Array=opening.items.filter(func(row):return row.level==level)
		if not items:continue
		items.sort_custom(func(a,b):return a.have<a.need and b.have>=b.need)
		var heading:=UI.text(cards,Rect2(),LEVELS[level],16,UI.GOLD if level=="required" else UI.PAPER,770)
		heading.custom_minimum_size.y=28
		for row in items:
			var done:bool=row.have>=row.need
			var price:=_minimum_price(row)
			if level=="required":
				estimate+=maxi(price,0)
				if price==-2:cramped=true
				if row.has("fix"):fixes+=1
			var button:=UI.button(cards,Rect2(),"",_open_need.bind(row))
			button.set_meta("requirement",row.id)
			UI.skin(button,Color("173954"),Color("2b526b"),Color("245377"),12)
			var tint:Color=UI.MINT if done else UI.GOLD if level=="required" else UI.DIM
			UI.text(button,Rect2(11,6,180,24),row.label,16,UI.PAPER,750)
			var action:String=("✓  " if done else "")+"%d / %d"%[row.have,row.need]
			if row.has("fix"):action="Repair" if row.fix.issue=="repair" else "Move"
			elif price==-2:action="No space"
			elif price>=0:action=site.cash(price) if price else "Owned"
			UI.text(button,Rect2(192,6,93,24),action+"   ›",15,tint,760,HORIZONTAL_ALIGNMENT_RIGHT)
			var detail:=UI.text(button,Rect2(11,32,273,0),row.detail,14,Color("bad6df"),550)
			detail.clip_text=false
			detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			detail.size.y=detail.get_minimum_size().y
			button.custom_minimum_size.y=detail.size.y+42
			button.tooltip_text=row.label+"\n"+row.detail
	summary.text="Required gear from "+site.cash(estimate) if estimate else "Ready to open" if opening.ready else "Finish setup"
	if cramped:summary.text="Make space for required gear"
	if fixes:summary.text+="   ·   %d to fix"%fixes
	summary.tooltip_text="Cheapest in-stock models with a clear footprint, checked individually. Preview access before placing. Excludes construction, repairs, supplies and the point of sale."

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
	armed={}
	summary.tooltip_text=""
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	tiles={}
	var query:=search.text.strip_edges().to_lower()
	_filters(query.is_empty())
	if query:section=""
	for pair in [[checklist,CHECKLIST],[specials,ROTATION]]:
		var active:bool=group==pair[1] and query.is_empty()
		UI.skin(pair[0],Color("146f73") if active else UI.TILE,UI.MINT if active else UI.RULE,Color("23506a"),11)
	for tag in group_buttons:
		var b: Button=group_buttons[tag]
		if query.is_empty() and tag==group:UI.primary(b)
		else:
			UI.skin(b,Color("13334c"),Color("386481"),Color("225275"))
			for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:b.add_theme_color_override(state,UI.PAPER)
			if b.disabled:b.add_theme_color_override("font_disabled_color",Color("7893a8"))
	scroll.scroll_vertical=0
	if query.is_empty() and group=="Lot":
		_lot_cards()
		return
	var need:Dictionary={}
	if query.is_empty() and group==CHECKLIST:
		for row in layout.get("openingChecklist",{}).get("items",[]):
			if row.id==section:need=row
		if not need:
			_opening()
			return
	var rotating:=query.is_empty() and group==ROTATION
	var subset:=choices.filter(func(entry):
		if layout.get("level",0) and entry.category not in UPPER_GROUPS:return false
		if query:
			var terms:String=entry.caption+" "+entry.category+" "+entry.id+" "+str(entry.item.get("tier",""))
			if entry.tool=="floor":terms+=" "+str(entry.item.get("spaceType",""))
			if entry.tool=="wall":terms+=" "+Finishes.wall_label(entry.id)
			return terms.to_lower().contains(query)
		if need:return entry.tool=="object" and entry.id in need.definitionIds
		if rotating:return entry.tool=="object" and offers.get(entry.id,[]).size()>1
		if group=="Walls":return entry.tool==("erase" if wall_tool=="erase" else "wall")
		if group=="Floors" and space:return entry.tool=="floor" and entry.item.get("spaceType")==space
		return entry.category==group)
	if rotating:
		subset.sort_custom(func(a,b):return offers[a.id].back().rank>offers[b.id].back().rank)
	elif need:subset.sort_custom(func(a,b):return a.item.costCents<b.item.costCents)
	for entry in subset:
		add_card(entry)
	summary.text="%d items    ·    Click or drag into place"%tiles.size()
	if site.iso.eye_view:summary.text="Click an item to place it in first person"
	if tiles.is_empty():summary.text="No matches. Try a shorter search."
	elif need:
		summary.text="%s   ·   %d / %d   ·   %s"%[need.label,need.have,need.need,LEVELS[need.level]]
	elif rotating:
		summary.text="New offers every 8 hours. One of each Epic per rotation. Legendary gear comes from shift rewards."
	elif query=="" and group=="Walls":summary.text="Drag over a partition to erase it" if wall_tool=="erase" else "Click an edge for an opening" if wall_tool in OPENINGS else "Shift-click to paint a room"
	elif query=="" and group=="Floors":
		summary.text="Drag a rectangle or Shift-click a room"
		if layout.has("site"):summary.text+=". New tiles add "+site.cash(layout.lot.buildRate)+" each."
	elif query=="" and group=="Patio":summary.text="Click to choose a style" if site.iso.eye_view else "Click for styles or drag for the base style"
	if query=="" and group=="Decor" and layout.get("level",0):summary.text="Upstairs decor   ·   Standard pieces only"
	if selected:highlight(selected.tool,selected.id)
	_budget()

func _rank(id:String,offer_id:String) -> void:
	ranks[id]=offer_id
	select_catalog("select","")

func _pick_offer(id:String) -> void:
	var tile:Button=tiles["object/"+id]
	if tile.disabled:return
	search.release_focus()
	site.pick_tool("object",id,tile.get_meta("offer"))

func get_icon(item: Dictionary) -> Texture2D:
	var id: String=item.id
	if id.begins_with("table-round-") or id.begins_with("table-square-"):
		return preload("res://scripts/dining_tables.gd").catalog_icon(id)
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
	if entry.tool=="object" and offers.has(entry.id):
		var options:Array=offers[entry.id]
		var rotating:=group==ROTATION and search.text.strip_edges().is_empty()
		var key:String=("rotation/" if rotating else "catalog/")+entry.id
		var offer:=Offer.new()
		offer.fit=site.fit
		var default_id:String=options.back().offerId if rotating else options.front().offerId
		var chosen:String=ranks.get(key,default_id)
		if not options.any(func(o):return o.offerId==chosen):chosen=default_id
		cards.add_child(offer)
		tiles[entry.tool+"/"+entry.id]=offer
		offer.setup(entry.caption,get_icon(item),options,chosen)
		offer.pressed.connect(_pick_offer.bind(entry.id))
		offer.gui_input.connect(arm.bind(entry.tool,entry.id))
		offer.rank_changed.connect(func(id):_rank(key,id))
		return
	var patio: bool=entry.tool=="prop"
	var price: int=item.variants[0].priceCents if patio else item.costCents
	var scores: Dictionary=item.variants[0].stats if patio else item.get("ratings",{})
	var stats: String="Form %d    ·    Function %d"%[scores.get("form",0),scores.get("function",0)]
	if entry.tool=="floor" and item.has("spaceType"):
		stats=item.spaceType.capitalize()+"    ·    "+stats
	if entry.category=="Walls":
		stats="Click an edge for an opening" if entry.tool!="wall" else "Drag along an edge"
		if entry.tool=="wall" and entry.id in Finishes.STYLES:stats=Finishes.wall_label(entry.id)
		elif entry.tool=="wall" and group=="Walls" and filters.visible:stats=OPENINGS.get(wall_tool,stats)
	if item.get("burners"):stats+="    ·    %d burners"%item.burners
	var pit: Dictionary=item.get("dishPit",{})
	var suffix: String=" / tile" if entry.tool=="floor" else " / edge" if entry.category=="Walls" else ""
	var upkeep: int=scores.get("upkeepCents",item.get("upkeepCents",0))
	var detail: String=("From " if patio else "")+site.cash(price)+suffix
	if upkeep>0:detail+="    ·    "+site.cash(upkeep)+" / month"
	if entry.tool=="erase":
		price=0
		detail="Free removal"
		stats="Drag along an interior wall"
	var tile:=UI.button(cards,Rect2(),"",entry.callback)
	tiles[entry.tool+"/"+entry.id]=tile
	tile.set_meta("price",price)
	tile.set_meta("finish",entry.category in ["Walls","Floors"])
	tile.set_meta("interior",not patio)
	tile.custom_minimum_size.y=98 if pit else 78
	UI.skin(tile,Color("173954"),Color("2b526b"),Color("245377"),12)
	var swatch:=Finishes.sample(item.id) if entry.tool in ["floor","wall"] else null
	var icon:=get_icon(item) if not swatch else null
	if swatch or icon:
		var bg:=Panel.new()
		bg.mouse_filter=MOUSE_FILTER_IGNORE
		bg.add_theme_stylebox_override("panel",UI.box(Color("f9f2e3"),Color.TRANSPARENT,9))
		UI.place(tile,bg,Rect2(9,11,56,56))
		if swatch:
			UI.block(tile,Rect2(12,14,50,50),Color.WHITE).material=swatch
		else:
			var img:=TextureRect.new()
			img.mouse_filter=MOUSE_FILTER_IGNORE
			img.texture=icon
			img.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			img.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			UI.place(tile,img,Rect2(12,14,50,50))
	var x:=74 if swatch or icon else 12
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
	if site.pending or site.iso.eye_view:return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		var tile:Button=tiles[tool+"/"+id]
		if tile.disabled:return
		armed={"tool":tool,"id":id,"origin":event.global_position,"offer":tile.get_meta("offer",{})}

func _input(event: InputEvent) -> void:
	if armed.is_empty():return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		if event.position.distance_to(armed.origin)>8:
			search.release_focus()
			site.start_drag(armed.tool,armed.id,event.position,armed.offer)
			armed={}
	elif event is InputEventMouseButton or event is InputEventKey:armed={}

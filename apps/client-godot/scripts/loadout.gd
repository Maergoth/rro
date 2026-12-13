extends Control
## Owned equipment and carry bonuses have separate slots and server receipts.
const UI = preload("res://scripts/atlas_ui.gd")
const Gear = preload("res://scripts/work_gear.gd")
const Grid = preload("res://scripts/carry_grid.gd")
const Tile = preload("res://scripts/creator_tile.gd")
const INK := Color("103e5d")
const SEA := Color("007c84")
const MUTED := Color("496c80")
const PAPER := Color("fbfeff")
const ICE := Color("e6f3f7")
const LIME := Color("beef69")
const GOLD := Color("ffde98")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER

var guide
var edit
var shop
var profile: Dictionary
var state: Dictionary
var base: Dictionary
var catalog := {}
var accessories := []
var section := ""
var route := ""
var chosen := ""
var preview := ""
var layer: Control
var card: Panel
var notice: Label
var wallet: Button
var ledger: Control
var pending := false
var busy := false
var controls := {}
var grid
var department := ""
var selected_item := ""
var gear_index := 0
var list_offset := 0
var buttons := {}
var top_label: Label
var active_item: Dictionary
var current_action: Button
var hover_card: Panel
var hover_source: Control
var hover_id := ""
var edition_panel: Panel

func setup(host, initial: String) -> void:
	guide = host
	edit = guide.edit
	shop = edit.shop
	base = edit.look.duplicate()
	mouse_filter = MOUSE_FILTER_IGNORE
	load_profile()
	pending = state.pending
	route = initial
	guide.heading.text = "Starting gear" if pending else "Equipment" if route == "bag" else "Try it on"
	card = guide.box(self, Rect2(659, 37, 888, 826), PAPER, 40, true)
	wallet = guide.button(card, Rect2(549, 29, 302, 65), "", toggle_ledger, Color("d6f4ea"), 19)
	wallet.tooltip_text = "Open monthly personal expenses"
	notice = UI.text(card, Rect2(31, 689, 826, 43), "", 17, SEA, 690, CENTER)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var turn: Panel = guide.box(self, Rect2(193, 787, 289, 70), Color("103e5def"), 35)
	for i in 2:
		var b: Button = guide.button(turn, Rect2(11 + i * 217, 10, 50, 50), "", guide.rotate_by.bind(-1 if i == 0 else 1), PAPER)
		UI.mark(b, "left" if i == 0 else "right", 13, 13, 24, INK)
	UI.text(turn, Rect2(62, 0, 165, 70), "Drag to turn", 18, PAPER, 650, CENTER)
	show_section(initial)

func load_profile() -> void:
	profile = edit.session.character
	state = profile.styleShop
	catalog.clear()
	accessories.clear()
	for item in state.catalog:
		catalog[item.id] = item
		if item.kind == "accessory":accessories.append(item)

func dollars(cents: int) -> String:
	return shop.money(cents)

func text(parent: Control, rect: Rect2, value: String, pt := 18, color := INK, weight := 690, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	return UI.text(parent, rect, value, pt, color, weight, align)

func btn(parent: Control, rect: Rect2, value: String, action: Callable, color := ICE, pt := 18) -> Button:
	return guide.button(parent, rect, value, action, color, pt)

func locked() -> bool:
	return busy or shop.busy or is_instance_valid(ledger)

func inform(value: String, problem := false) -> void:
	notice.text = value
	notice.add_theme_color_override("font_color", Color("b24029") if problem else SEA)

func update_wallet() -> void:
	wallet.text = dollars(shop.wallet.cashCents) + "   ·   " + dollars(profile.personalUpkeep.totalCents) + " / mo"
	wallet.disabled = edit.first_setup

func toggle_ledger() -> void:
	hide_box()
	if is_instance_valid(ledger):
		ledger.queue_free()
		ledger = null
		return
	if locked():return
	ledger = Control.new()
	UI.place(self, ledger, Rect2(0, 0, 1600, 900))
	UI.block(ledger, Rect2(0, 0, 1600, 900),Color("082f4e94"))
	var panel: Panel = guide.box(ledger,Rect2(425, 95, 750, 710), PAPER, 38, true)
	text(panel, Rect2(42, 26, 650, 68), "Personal upkeep", 35, INK, 800)
	text(panel, Rect2(42, 99, 674, 42), "Prorated at month-end. Stored items count too.", 19, MUTED)
	var scroll := ScrollContainer.new()
	UI.place(panel,scroll,Rect2(40, 159, 668, 351))
	var lines := VBoxContainer.new()
	scroll.add_child(lines)
	for item in profile.personalUpkeep.items:
		var line := Control.new()
		line.custom_minimum_size = Vector2(636, 46)
		lines.add_child(line)
		var copies: String="   × %d"%item.quantity if item.get("quantity",1)>1 else ""
		text(line,Rect2(0,0,470,45),item.label+copies,18)
		text(line,Rect2(475,0,156,45),dollars(item.monthlyCents),18,SEA,730,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.block(panel,Rect2(42,518,662,1),Color("abc9d5"))
	text(panel,Rect2(42,529,640,55),"Monthly total    "+dollars(profile.personalUpkeep.totalCents),24)
	btn(panel, Rect2(42,610,662,62),"Back",toggle_ledger,LIME,21)

func show_section(kind: String) -> void:
	if locked():return
	if edit.first_setup:return
	hide_box()
	notice.position = Vector2(31,689)
	notice.size = Vector2(826,43)
	section = "bag" if kind=="bag" else "gear"
	preview = ""
	guide.target = 0.0
	edit.angle = -.32
	edit.look = base.duplicate()
	edit.dress()
	inform("")
	if is_instance_valid(layer):
		layer.hide()
		layer.queue_free()
	layer = Control.new()
	edition_panel=null
	layer.mouse_filter = MOUSE_FILTER_IGNORE
	UI.place(card, layer,Rect2(0, 0, 888, 826))
	controls.clear()
	buttons.clear()
	update_wallet()
	if section == "bag":
		bag()
	else:
		equipment()
	controls.back = btn(layer, Rect2(36, 743, 233, 58), "Back" if section != "bag" else "Shop", back if section != "bag" else open_gear.bind(""), ICE,19)
	if section == "bag":
		controls.continue_button = btn(layer,Rect2(285,743,566,58),"Create character   ·   Save & continue" if pending else "Save gear" if guide.inventory_entry else "Review changes",finish,LIME,21)
	controls.active = section

func back() -> void:
	if is_instance_valid(ledger):
		toggle_ledger()
		return
	if locked():return
	if section != "bag":
		show_section("bag")
	elif pending:
		inform("Choose Create character to save. Your remaining cash stays in your wallet.")
	else:
		finish()

func finish() -> void:
	if locked():return
	if pending or guide.inventory_entry:
		guide.checkout.finish(guide,base)
	else:
		edit.look = base.duplicate()
		guide.close_store()

func header(tag: String, title: String) -> void:
	text(layer, Rect2(38, 22, 505, 33), tag.to_upper(), 15, SEA, 850)
	UI.text(layer, Rect2(36, 47, 508, 65), title, 38, INK, 760, HORIZONTAL_ALIGNMENT_LEFT, true)

func bag() -> void:
	header("7   /   "+role_label(shop.role) if pending else role_label(shop.role),"Personal equipment")
	var x := 36
	var slots: Array=["top","legs"] + shop.stock.roleSlots[shop.role].filter(func(key):return shop.goods.any(func(product):return key in product.equipSlots))
	var width:=mini(195,floori(826./slots.size())-9)
	var effects:={}
	for slot_id in slots:
		var outfit: bool=slot_id in ["top","legs"]
		var shoes: bool=shop.goods.any(func(product):return product.category=="footwear" and slot_id in product.equipSlots)
		var slot_name: String={"top":"Base shirt","legs":"Trousers"}.get(slot_id,"Shoes" if shoes else "Pocket")
		var equipped := {}
		if outfit:
			for item in state.catalog:
				if item.get("field","")==slot_id and base[slot_id]==item.value:equipped=item
		else:
			for entry in shop.wallet.loadouts:
				if entry.roleId == shop.role and entry.slotId == slot_id:
					for item in shop.goods:
						if item.id == entry.itemId:equipped = item
		var tab:="Clothing" if outfit else "Footwear" if shoes else "Pocket"
		if equipped and not outfit:
			tab=category(equipped)
			slot_name=equipped.edition.slotLabel if equipped.get("edition") else "Shoes" if tab=="Footwear" else "Pocket"
		var pick:=shop_pick.bind(equipped.id) if equipped.get("edition") else open_gear.bind(tab)
		var tile := btn(layer, Rect2(x,119,width,113),"",pick,Color("e2f5ec") if equipped else ICE)
		buttons[slot_id] = tile
		text(tile,Rect2(5,4,width-10,25),slot_name,15,MUTED,730,CENTER)
		if equipped:
			item_mark(tile,equipped,Rect2((width-44)*.5,28,44,44))
			inspect_item(tile,equipped)
			if equipped.get("edition"):
				var edition: Dictionary=equipped.edition
				var label: String=edition.setName if edition.setId else equipped.name
				var progress:=Gear.progress(equipped,shop.role,shop.wallet)
				effects[label]="%d / 4"%progress.count if edition.setId else "Active"
		else:UI.mark(tile,"player" if outfit else "plus",(width-37)*.5,32,37,SEA)
		var caption:=item_name(equipped) if equipped else "Basic" if outfit else "Equip"
		var tint:=Gear.tint(equipped) if equipped.get("edition") else INK
		var words:=caption.split(" ")
		if words.size()>1 and UI.font(720).get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x>width-10:
			var split:=ceili(words.size()*.5)
			Gear._line(tile,Rect2(4,71,width-8,19)," ".join(words.slice(0,split)),14,tint,720,CENTER)
			Gear._line(tile,Rect2(4,90,width-8,19)," ".join(words.slice(split)),14,tint,720,CENTER)
		else:Gear._line(tile,Rect2(5,71,width-10,39),caption,14,tint,720,CENTER)
		x += width+9
	var used := 0
	for key in state.equipped:
		used += int(catalog[key].w) * int(catalog[key].h)
	text(layer,Rect2(37,244,334,44),"Bag   ·   %d / 12" % used,24,INK,820)
	grid = Grid.new()
	UI.place(layer,grid,Rect2(36,293,332,249))
	grid.setup(accessories,state.carried,chosen,state.owned)
	grid.selected.connect(select_bonus)
	grid.place.connect(place_bonus)
	grid.mouse_exited.connect(hide_box.bind(grid))
	grid.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseMotion and not event.button_mask:
			var id: String = grid.occupying(grid.cell_at(event.position))
			if id.is_empty():hide_box(grid)
			else:show_box(grid,catalog[id])
		else:hide_box(grid))
	var hint := text(layer,Rect2(40,548,331,58),"Drag to rearrange. Pack accessories here to activate their bonuses.",17,MUTED,600)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not effects.is_empty():
		var i:=0
		for title in effects:
			var status: String=effects[title]
			var color:=MUTED if status=="1 / 4" else SEA
			if status!="Active":status+="   ·   Inactive" if status=="1 / 4" else "   ·   Active"
			Gear._line(layer,Rect2(40,607+i*18,191,18),title,15,color,720)
			Gear._line(layer,Rect2(236,607+i*18,130,18),status,15,color,750,HORIZONTAL_ALIGNMENT_RIGHT)
			i+=1

	text(layer,Rect2(402,245,453,43),"Your accessories",24,INK,820)
	var scroll:=ScrollContainer.new()
	UI.place(layer,scroll,Rect2(399,293,454,324))
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var lines:=VBoxContainer.new()
	scroll.add_child(lines)
	for item in accessories:
		if item.id not in state.owned:continue
		var active: bool = item.id in state.equipped
		var row:=btn(lines,Rect2(0,0,431,52),"",select_bonus.bind(item.id),ICE)
		row.custom_minimum_size=Vector2(431,52)
		buttons[item.id] = row
		guide.paint(row,ICE,chosen == item.id)
		Grid.symbol(row,item.id,Rect2(13,10,31,31),SEA)
		text(row,Rect2(54,0,198,52),item.label,17)
		text(row,Rect2(254,0,56,52),"%d×%d" % [item.w,item.h],16,MUTED,680,CENTER)
		text(row,Rect2(312,0,100,52),"In bag" if active else "Stored",16,SEA,760,HORIZONTAL_ALIGNMENT_RIGHT)
		inspect_item(row,item)
	if not lines.get_child_count():
		btn(layer,Rect2(400,293,450,69),"Browse accessories",open_gear.bind("Jewelry"),ICE,19)
		return
	if chosen.is_empty():
		text(layer,Rect2(400,628,450,52),"Select an item to see its bonus.",18,MUTED,600)
		inform("This is a draft. You only pay when you save. Tap your wallet for monthly costs.")
		return
	var item: Dictionary = catalog[chosen]
	var packed: bool = chosen in state.equipped
	var own: bool = chosen in state.owned
	text(layer,Rect2(400,632,451,38),item.effect,18,SEA,710)
	var verb := "Store" if packed else "Pack" if own else "Add   ·   " + dollars(item.priceCents)
	current_action = btn(layer,Rect2(400,673,450,55),verb,bonus_action,LIME,20)
	current_action.disabled = not own and (shop.wallet.get("clockedIn",false) or shop.wallet.cashCents < item.priceCents)
	if not own and shop.wallet.get("clockedIn",false):current_action.text="Clock out to buy"
	inform(dollars(item.monthlyCents)+" / mo   ·   "+("In your bag" if packed else "Select an empty cell or use Pack" if own else "Purchase puts this item in storage"))
	notice.position = Vector2(19,678)
	notice.size = Vector2(367,54)

func select_bonus(id: String) -> void:
	if locked():return
	chosen = id
	show_section("bag")
	if id in ["earring-single","earring-pair","nose-ring","towel"]:
		var ids: Array = state.equipped.duplicate()
		if id.begins_with("earring-"):
			ids.erase("earring-single")
			ids.erase("earring-pair")
		if id not in ids:ids.append(id)
		edit.Look.apply_accessories(edit.look,ids)
		edit.dress()
		if id != "towel":
			guide.target = .94
			edit.angle = .49 if id=="earring-single" else -.25
		if id not in state.equipped:guide.celebrate("Preview")

func place_bonus(id: String, x: int, y: int) -> void:
	if locked():return
	chosen = id
	send({"action":"equip","itemId":id,"x":x,"y":y})

func bonus_action() -> void:
	var action := "unequip" if chosen in state.equipped else "equip" if chosen in state.owned else "buy"
	send({"action":action,"itemId":chosen})

func icon(parent: Control, item: Dictionary, rect: Rect2) -> void:
	Gear.icon(parent,item,rect)

func open_gear(slot_id: String) -> void:
	if locked():return
	department=slot_id
	selected_item=""
	list_offset=0
	show_section("gear")

func change_role(index: int) -> void:
	if locked():return
	shop.roles.select(index)
	shop.select_role(index)
	open_gear("")

func reveal_item(role_id: String,item_id: String) -> void:
	for i in shop.roles.item_count:
		if shop.roles.get_item_metadata(i)==role_id:
			shop.roles.select(i)
			shop.select_role(i)
			break
	department=""
	selected_item=item_id
	list_offset=0
	show_section("gear")

func category(item: Dictionary) -> String:
	if item.kind=="clothes":return "Footwear" if item.field=="shoes" else "Clothing"
	if item.kind=="accessory":
		if item.slot in ["nose","ears","bracelet"]:return "Jewelry"
		if item.slot=="socks":return "Footwear"
		if item.slot in ["cream","scent"]:return "Grooming"
		return "Accessories"
	if item.category=="shirt":return "Clothing"
	return "Footwear" if item.category=="footwear" else "Pocket"

func item_name(item: Dictionary) -> String:
	return item.get("label",item.get("name",""))

func item_mark(parent: Control,item: Dictionary,area: Rect2) -> void:
	if item.kind=="accessory":Grid.symbol(parent,item.id,area,SEA)
	elif item.kind=="clothes":UI.mark(parent,"player",area.position.x,area.position.y,area.size.x,SEA)
	else:icon(parent,item,area)

func shop_pick(id: String) -> void:
	if locked():return
	if section=="bag":department=""
	selected_item=id
	show_section("gear")

func cycle_duty(direction: int) -> void:
	if locked():return
	var index:=posmod(shop.roles.selected+direction,shop.roles.item_count)
	shop.roles.select(index)
	shop.select_role(index)
	show_section("gear")

func equipment() -> void:
	# Keep the same packing rules in the shop when the bag page is unmounted.
	grid=Grid.new()
	layer.add_child(grid)
	grid.hide()
	grid.setup(accessories,state.carried,chosen,state.owned)
	header("Personal   /   "+role_label(shop.role),"Shop")
	if not pending and shop.goods.any(func(product):return product.get("edition")!=null):
		for i in 2:
			var side: String="left" if i==0 else "right"
			var shift:=btn(layer,Rect2(152+59*i,54,49,49),"",cycle_duty.bind(-1 if i==0 else 1))
			shift.tooltip_text="Previous duty" if i==0 else "Next duty"
			UI.mark(shift,side,12,12,25,INK)
			controls[side+"_duty"]=shift
	if not pending and guide.inventory_entry:controls.save_gear=btn(layer,Rect2(305,54,225,49),"Save gear",finish,LIME,18)
	var filters:=["All","Clothing","Footwear","Jewelry","Grooming","Accessories","Pocket"]
	var x:=34
	for key in filters:
		var width:=int({"All":65,"Clothing":116,"Footwear":124,"Jewelry":108,"Grooming":129,"Accessories":148,"Pocket":91}[key])
		var filter_id: String="" if key=="All" else str(key)
		var tab:=btn(layer,Rect2(x,118,width,48),key,open_gear.bind(filter_id),SEA if department==filter_id else ICE,16)
		if department==filter_id:tab.add_theme_color_override("font_color",PAPER)
		controls[key]=tab
		x+=width+6
	var items: Array=[]
	var editions: Array=[]
	for item in state.catalog+shop.goods:
		if item.get("restaurantOnly",false):continue
		if department and category(item)!=department:continue
		if item.get("edition"):editions.append(item)
		else:items.append(item)
	items=editions+items
	var scroll:=ScrollContainer.new()
	UI.place(layer,scroll,Rect2(33,185,402,488))
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var lines:=VBoxContainer.new()
	lines.add_theme_constant_override("separation",7)
	scroll.add_child(lines)
	if items.is_empty():
		inform("No items here for this role.")
		return
	var index:=items.find_custom(func(row):return row.id==selected_item)
	if index<0:index=0
	active_item=items[index]
	selected_item=active_item.id
	for item in items:
		var b:=btn(lines,Rect2(0,0,379,68),"",shop_pick.bind(item.id))
		buttons[item.id]=b
		b.custom_minimum_size=Vector2(379,68)
		guide.paint(b,ICE,item.id==selected_item)
		inspect_item(b,item)
		item_mark(b,item,Rect2(13,10,48,48))
		text(b,Rect2(73,3,301,32),item_name(item),17,Gear.tint(item) if item.has("rarity") else INK,775)
		var own: bool=item.id in state.owned or shop.owned(item.id)>0
		var mark: String="Owned" if own else dollars(item.priceCents)
		if item.id in state.equipped or item.id in shop.equipment() or (item.kind=="clothes" and base[item.field]==item.value):mark="Equipped"
		var context:=category(item)
		if item.get("edition"):
			context=item.edition.slotLabel
			if item.edition.setId:context+="   ·   %d/4"%Gear.progress(item,shop.role,shop.wallet).count
		text(b,Rect2(73,32,294,30),context+"   ·   "+mark,15,MUTED)
	# Keep the current selection in sight after a purchase or a keyboard pick.
	if index*75<list_offset or index*75+68>list_offset+485:list_offset=maxi(0,index-2)*75
	scroll.set_deferred("scroll_vertical",list_offset)
	scroll.get_v_scroll_bar().value_changed.connect(func(v: float):list_offset=int(v))
	var item:=active_item
	var personal: bool=catalog.has(selected_item)
	var tile: Panel=guide.box(layer,Rect2(449,186,403,485),ICE,30)
	if item.get("edition"):
		item_mark(tile,item,Rect2(13,21,88,88))
		text(tile,Rect2(112,12,277,28),Gear.grade(item)+"   ·   "+slot_for(item)+"   ·   "+roles_for(item),15,MUTED,750)
		Gear._line(tile,Rect2(111,39,280,39),item_name(item),22,Gear.tint(item),840)
		Gear._line(tile,Rect2(112,79,279,30),bonus(item),17,SEA,790)
		edition_panel=Gear.effects(tile,Rect2(11,124,381,271),item,shop.role,shop.wallet)
		edition_panel.mouse_filter=MOUSE_FILTER_STOP
		edition_panel.tooltip_text=Gear.members_tip(item,shop.role,shop.wallet)
	elif item.kind=="clothes":
		preview=selected_item
		edit.look[item.field]=int(item.value)
		edit.dress()
		var art:=Tile.new()
		UI.place(tile,art,Rect2(54,15,295,143))
		art.setup(edit.look,item.field)
	else:
		if item.kind=="accessory":
			var ids: Array=state.equipped.duplicate()
			if selected_item.begins_with("earring"):
				ids.erase("earring-single")
				ids.erase("earring-pair")
			ids.append(selected_item)
			edit.Look.apply_accessories(edit.look,ids)
			edit.dress()
			if selected_item in ["earring-single","earring-pair","nose-ring"]:guide.target=.94
		item_mark(tile,item,Rect2(141,27,121,121))
	if not item.get("edition"):
		text(tile,Rect2(12,164,379,38),item_name(item),21,Gear.tint(item) if not personal else INK,820,CENTER)
		text(tile,Rect2(13,207,377,31),slot_for(item)+"   ·   "+roles_for(item),16,MUTED,700,CENTER)
		var desc:=text(tile,Rect2(16,243,371,73),bonus(item),18,SEA,770,CENTER)
		desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		var details:=text(tile,Rect2(18,310,367,82),item.get("description",gear_usage(item)),16,MUTED,600,CENTER)
		details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.block(tile,Rect2(36,404,331,1),Color("b6d5dc"))
	text(tile,Rect2(12,415,379,52),dollars(item.monthlyCents)+" / month",18,INK,760,CENTER)
	if personal:
		var own: bool=selected_item in state.owned
		var worn: bool=selected_item in state.equipped if item.kind=="accessory" else base[item.field]==item.value
		var verb: String=("Store" if worn else "Pack") if item.kind=="accessory" else ("Remove" if worn else "Wear")
		current_action=btn(layer,Rect2(285,743,566,58),verb if own else "Add   ·   "+dollars(item.priceCents),style_action,LIME,20)
		current_action.disabled=not own and (shop.wallet.get("clockedIn",false) or shop.wallet.cashCents<item.priceCents)
		if not own and shop.wallet.get("clockedIn",false):current_action.text="Clock out to buy"
		return
	gear_index=shop.goods.find_custom(func(row):return row.id==selected_item)
	shop.show_item(gear_index)
	if item.get("edition"):
		inform("Previewing "+role_label(shop.role)+" gear. Save gear to apply changes.")
	if shop.wear.visible:
		var verb: String=shop.wear.text
		if item.get("edition") and verb=="Replace":
			for link in shop.wallet.loadouts:
				if link.roleId==shop.role and link.slotId==shop.slot:
					for other in shop.goods:
						if other.id==link.itemId:verb+=" "+item_name(other)
		controls.equip=btn(layer,Rect2(285,743,566 if item.lootOnly else 235,58),verb,transact_gear.bind("unequip" if shop.worn else "equip"),GOLD,18)
		controls.equip.disabled=shop.wear.disabled
	controls.buy=btn(layer,Rect2(534,743,317,58),shop.buy.text,transact_gear.bind("purchase"),LIME,19)
	controls.buy.disabled=shop.buy.disabled or shop.wallet.get("clockedIn",false)
	controls.buy.visible=not item.lootOnly

func transact_gear(action: String) -> void:
	if locked():return
	var error: String=guide.checkout.gear(shop,action)
	if error:
		inform(error,true)
		return
	shop.refresh()
	show_section("gear")

func style_action() -> void:
	if locked() or edit.first_setup:return
	var action:="buy"
	if selected_item in state.owned:
		var worn: bool=selected_item in state.equipped if active_item.kind=="accessory" else base[active_item.field]==active_item.value
		action="unequip" if worn else "equip"
	send({"action":action,"itemId":selected_item})

func send(request: Dictionary) -> void:
	if locked() or edit.first_setup:return
	var error: String=guide.checkout.style(self,request)
	if error:
		inform(error,true)
		return
	var item: Dictionary=catalog[request.itemId]
	if item.kind=="accessory":
		edit.Look.apply_accessories(base,state.equipped)
		chosen=item.id
	show_section(section)
	if request.action=="buy":inform("Added to your draft. "+("Pack to activate." if item.kind=="accessory" else "Wear to activate."))
	elif request.action=="equip":guide.celebrate(item.label)



func role_label(id: String) -> String:
	return Gear.role(id)

func roles_for(item: Dictionary) -> String:
	return Gear.roles(item,shop.stock)

func slot_for(item: Dictionary) -> String:
	if item.kind=="accessory":return "Bag   ·   %d × %d cells" % [item.w,item.h]
	if item.kind=="clothes":return {"top":"Shirt","legs":"Trousers","shoes":"Shoes"}[item.field]
	return Gear.slot(item,shop.stock,shop.role)

func bonus(item: Dictionary) -> String:
	if item.has("effect"):return item.effect
	return Gear.bonus(item,shop.role)

func gear_usage(item: Dictionary) -> String:
	if item.kind=="consumable":return "Use to boost your next " + role_label(shop.role) + " action."
	if item.kind=="accessory":return "Pack in your bag to activate."
	if item.kind=="clothes":return "Wear to activate. One item per slot."
	return "While equipped"

func inspect_item(b: Button, item: Dictionary) -> void:
	b.mouse_entered.connect(show_box.bind(b,item))
	b.focus_entered.connect(show_box.bind(b,item))
	b.mouse_exited.connect(hide_box.bind(b))
	b.focus_exited.connect(hide_box.bind(b))

func hide_box(source: Control=null) -> void:
	if source and source!=hover_source:return
	if is_instance_valid(hover_card):
		hover_card.hide()
		hover_card.queue_free()
	hover_card=null
	hover_source=null
	hover_id=""

func show_box(source: Control, item: Dictionary) -> void:
	if locked() or not source.is_visible_in_tree():return
	if hover_source==source and hover_id==item.id:return
	hide_box()
	hover_id=item.id
	hover_source=source
	hover_card=Panel.new()
	hover_card.mouse_filter=MOUSE_FILTER_IGNORE
	var style:=UI.box(Color("0e243dfb"),Color("ccac73"),23,2)
	style.shadow_size=15
	style.shadow_offset=Vector2(0,7)
	style.shadow_color=Color("06234170")
	hover_card.add_theme_stylebox_override("panel",style)
	var special: bool=item.get("edition")!=null
	UI.place(self,hover_card,Rect2(59,258,540,483) if special else Rect2(59,403,540,338))
	var name_text: String=item.get("name",item.get("label",""))
	var quality: String=Gear.grade(item) if item.has("rarity") else "Personal"
	var tint: Color=Gear.tint(item,true) if item.has("rarity") else PAPER
	var kind: String="Casual" if item.kind=="clothes" else item.kind.capitalize()
	text(hover_card,Rect2(26,16,413,33),quality.to_upper()+"   /   "+kind.to_upper(),15,GOLD,820)
	text(hover_card,Rect2(25,45,439,45),name_text,23,tint,820)
	if item.kind=="accessory":Grid.symbol(hover_card,item.id,Rect2(454,26,56,56),GOLD)
	elif item.kind=="clothes":UI.mark(hover_card,"player",454,26,56,GOLD)
	else:icon(hover_card,item,Rect2(451,17,70,70))
	UI.block(hover_card,Rect2(26,100,488,1),Color("786a53"))
	text(hover_card,Rect2(26,110,485,40),bonus(item),21,Color("94efae"),780)
	if special:
		text(hover_card,Rect2(26,149,490,30),slot_for(item)+"    ·    "+roles_for(item)+"    ·    Level %d"%item.requiredRoleLevel,17,PAPER,660)
		Gear.effects(hover_card,Rect2(24,187,492,236),item,shop.role,shop.wallet,true)
		text(hover_card,Rect2(26,425,490,43),"Limited edition    ·    "+dollars(item.monthlyCents)+" / month",18,GOLD,780)
		return
	text(hover_card,Rect2(26,148,495,34),gear_usage(item),17,Color("cce5ff"),590)
	text(hover_card,Rect2(26,192,490,35),"Slot     " + slot_for(item),18,PAPER)
	text(hover_card,Rect2(26,228,490,35),"Roles   " + roles_for(item),18,PAPER)
	if item.has("requiredRoleLevel"):
		text(hover_card,Rect2(350,192,162,35),"Level %d"%item.requiredRoleLevel,18,GOLD,710,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.block(hover_card,Rect2(26,278,488,1),Color("786a53"))
	var price: String="Limited edition" if item.get("lootOnly",false) else dollars(item.priceCents)
	text(hover_card,Rect2(26,284,490,42),price+"    ·    "+dollars(item.monthlyCents)+" / month",19,GOLD,780)

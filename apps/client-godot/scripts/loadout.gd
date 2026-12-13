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
var gear_slot := ""
var gear_index := 0
var list_offset := 0
var buttons := {}
var top_label: Label
var active_item: Dictionary
var current_action: Button
var hover_card: Panel
var hover_source: Control
var hover_id := ""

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
	text(panel, Rect2(42, 99, 674, 42), "Billed to your wallet each month, including stored items.", 19, MUTED)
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
	section = kind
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
	layer.mouse_filter = MOUSE_FILTER_IGNORE
	UI.place(card, layer,Rect2(0, 0, 888, 826))
	controls.clear()
	buttons.clear()
	update_wallet()
	if section == "bag":
		bag()
	elif section == "gear":
		equipment()
	else:
		boutique()
	controls.back = btn(layer, Rect2(36, 743, 233, 58), "Back" if section != "bag" else "Work gear", back if section != "bag" else open_gear.bind(""), ICE,19)
	if section == "bag":
		controls.continue_button = btn(layer,Rect2(285,743,566,58),"Create character   ·   Save & continue" if pending else "Save gear" if guide.inventory_entry else "Review changes",finish,LIME,21)
	controls.active = section

func back() -> void:
	if is_instance_valid(ledger):
		toggle_ledger()
		return
	if locked():return
	if section != route:
		show_section(route)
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
	var role: String = role_label(shop.role)
	header("7   /   Your starting role" if pending else "Personal equipment", role + "  ·  Primary slots")
	var x := 36
	for slot_id in shop.stock.roleSlots[shop.role]:
		var slot_name: String = slot_id
		for slot in shop.stock.slots:
			if slot.id == slot_id:slot_name = slot.label
		var equipped := {}
		for entry in shop.wallet.loadouts:
			if entry.roleId == shop.role and entry.slotId == slot_id:
				for item in shop.goods:
					if item.id == entry.itemId:equipped = item
		var tile := btn(layer, Rect2(x, 119,195,113),"",open_gear.bind(slot_id),Color("e2f5ec") if equipped else ICE)
		buttons[slot_id] = tile
		text(tile,Rect2(5, 6, 185, 27),slot_name,15,MUTED,730,CENTER)
		if equipped:
			icon(tile, equipped, Rect2(75,32,45,45))
			inspect_item(tile,equipped)
		else:UI.mark(tile,"plus", 79,36,37, SEA)
		text(tile,Rect2(6, 78,183,26),equipped.name if equipped else "Equip",15,INK,720,CENTER)
		x += 207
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
	var hint := text(layer,Rect2(40,548,331,63),"Drag to rearrange. Only items in the bag grant bonuses.",17,MUTED,600)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	controls.clothes = btn(layer, Rect2(36,620,332,56),"Casual clothes",show_section.bind("clothes"),GOLD,19)
	text(layer,Rect2(402,245,453,43),"Accessories",24,INK,820)
	var y := 293
	for item in accessories:
		var owned: bool = item.id in state.owned
		var active: bool = item.id in state.equipped
		var row := btn(layer,Rect2(400,y,451,43),"",select_bonus.bind(item.id),ICE)
		buttons[item.id] = row
		guide.paint(row,ICE,chosen == item.id)
		Grid.symbol(row,item.id,Rect2(13,6,31,31),SEA)
		text(row,Rect2(54,0,199,43),item.label,17)
		text(row,Rect2(260,0,56,43),"%d×%d" % [item.w,item.h],16,MUTED,680,CENTER)
		text(row,Rect2(314,0,118,43),"In bag" if active else "Stored" if owned else dollars(item.priceCents),16,SEA,760,HORIZONTAL_ALIGNMENT_RIGHT)
		inspect_item(row,item)
		y += 48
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
	gear_slot = slot_id
	gear_index = -1
	list_offset = 0
	show_section("gear")

func change_role(role_index: int) -> void:
	if locked():return
	shop.roles.select(role_index)
	shop.select_role(role_index)
	open_gear("")

func select_gear(i: int) -> void:
	if locked():return
	gear_index = i
	show_section("gear")

func reveal_item(role_id: String,item_id: String) -> void:
	for i in shop.roles.item_count:
		if shop.roles.get_item_metadata(i)==role_id:
			shop.roles.select(i)
			shop.select_role(i)
			break
	if item_id.is_empty():
		open_gear("")
		return
	var index: int=shop.goods.find_custom(func(item):return item.id==item_id)
	if index<0:return
	gear_slot=""
	gear_index=index
	list_offset=maxi(0,(index-2)*81)
	show_section("gear")

func equipment() -> void:
	header("", "Work gear")
	if not pending and guide.inventory_entry:
		controls.save_gear=btn(layer,Rect2(303,54,225,49),"Save gear",finish,LIME,18)
	var x:=38
	for key in Gear.GRADES:
		var grade: Array=Gear.GRADES[key]
		var l:=text(layer,Rect2(x,22,131,33),grade[0],16,grade[1],800)
		x+=ceili(l.get_theme_font("font").get_string_size(grade[0],HORIZONTAL_ALIGNMENT_LEFT,-1,16).x)+19
	for i in shop.roles.item_count:
		var id: String = shop.roles.get_item_metadata(i)
		var name_text := role_label(id) if id!="host-busser" else "Host"
		var pick := btn(layer,Rect2(36+i*117,115,111,47),name_text,change_role.bind(i),ICE,15)
		guide.paint(pick,ICE,id == shop.role)
	var available: Array = []
	for i in shop.goods.size():
		if gear_slot=="" or gear_slot in shop.goods[i].equipSlots:available.append(i)
	if gear_index not in available:gear_index = available[0] if available else -1
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(layer,scroll,Rect2(36,185,401,487))
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation",7)
	scroll.add_child(lines)
	for i in available:
		var item: Dictionary = shop.goods[i]
		var b := btn(lines,Rect2(0,0,379,74),"",select_gear.bind(i))
		buttons[item.id] = b
		inspect_item(b,item)
		b.custom_minimum_size = Vector2(379,74)
		guide.paint(b,ICE,i==gear_index)
		icon(b,item,Rect2(10,8,58,58))
		text(b,Rect2(77,3,293,37),item.name,17,Gear.tint(item),760)
		var mark: String = "Equipped" if item.id in shop.equipment() else "Owned" if shop.owned(item.id) else dollars(item.priceCents)
		if shop.owned(item.id)>1:mark+=" ×%d"%shop.owned(item.id)
		text(b,Rect2(77,36,295,28),Gear.grade(item) + "   ·   " + mark + "   ·   Lv %d" % item.requiredRoleLevel,15,MUTED)
	if gear_index < 0:
		inform("No items fit this slot. Select a role to see its full catalog.")
		return
	scroll.set_deferred("scroll_vertical",list_offset)
	scroll.get_v_scroll_bar().value_changed.connect(func(v: float):list_offset=int(v))
	shop.show_item(gear_index)
	var gear: Dictionary = shop.goods[gear_index]
	icon(layer,gear,Rect2(582,189,142,142))
	text(layer,Rect2(449,336,397,45),gear.name,20,Gear.tint(gear),780,CENTER)
	var grade: String=Gear.grade(gear)+("   ·   Limited edition" if gear.lootOnly else "   ·   "+gear.kind.capitalize())
	text(layer,Rect2(451,378,395,32),grade,17,Gear.tint(gear),760,CENTER)
	var details := text(layer,Rect2(452,411,392,100),gear.description,17,MUTED,590,CENTER)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var mods := text(layer,Rect2(451,515,395,95),bonus(gear) + "\nRoles   ·   " + roles_for(gear) + "\n" + gear_usage(gear),16,SEA,680,CENTER)
	mods.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var copies: int=shop.owned(gear.id)
	var cost: String=dollars(gear.monthlyCents) + " per month"
	if copies>1:cost="%d × %s   ·   %s per month"%[copies,dollars(gear.monthlyCents),dollars(copies*gear.monthlyCents)]
	text(layer,Rect2(449,616,397,43),cost,18,INK,710,CENTER)
	if shop.wear.visible:
		controls.equip = btn(layer,Rect2(285,743,235,58),shop.wear.text,transact_gear.bind("unequip" if shop.worn else "equip"),GOLD,18)
		controls.equip.disabled = shop.wear.disabled
	controls.buy = btn(layer,Rect2(534,743,317,58),shop.buy.text,transact_gear.bind("purchase"),LIME,19)
	controls.buy.disabled = shop.buy.disabled
	controls.buy.visible = not gear.lootOnly
	inform("Limited edition. Save your gear to apply changes." if gear.lootOnly else "Epic and Legendary gear comes from shift loot and the World shop. Save to pay for purchases.")
	if copies>1 and gear.kind=="equipment":inform("Spare copies add monthly upkeep. Only one equipped copy grants a bonus.")
	if shop.wallet.get("clockedIn",false):
		controls.buy.disabled=true
		controls.buy.text="Clock out to buy"
		inform("You can use your own gear now. The shop opens when you clock out.")
	for use in shop.wallet.get("queuedBoosts",[]):
		if use.roleId==shop.role:
			for item in shop.goods:
				if item.id==use.itemId:
					inform("Next " + role_label(shop.role) + " action    ·    " + item.name + "    ·    " + bonus(item))
			break

func transact_gear(action: String) -> void:
	if locked():return
	var error: String=guide.checkout.gear(shop,action)
	if error:
		inform(error,true)
		return
	shop.refresh()
	show_section("gear")
	inform("Added to your draft. Save to apply your changes.")

func boutique() -> void:
	header("Personal wardrobe   /   All roles", "Casual clothes")
	var options: Array = state.catalog.filter(func(entry):return entry.kind=="clothes")
	var col_count := 2
	var width := 400
	for i in options.size():
		var item: Dictionary = options[i]
		var row := floori(float(i) / col_count)
		var tile := btn(layer,Rect2(36+(i%col_count)*(width+11),128+row*249,width,237),"",try_style.bind(item.id))
		buttons[item.id] = tile
		var data := base.duplicate()
		data[item.field] = int(item.value)
		var art := Tile.new()
		UI.place(tile,art,Rect2(10,8,width-20,148))
		art.setup(data,item.field)
		inspect_item(tile,item)
		text(tile,Rect2(3,160,width-6,35),item.label,19,INK,760,CENTER)
		text(tile,Rect2(3,196,width-6,29),"Owned" if item.id in state.owned else dollars(item.priceCents),17,SEA,720,CENTER)

	active_item = {}
	top_label = text(layer,Rect2(36,631,812,48),"Select a style to try it on.",21,INK,710,CENTER)
	current_action = btn(layer,Rect2(285,743,566,58),"Choose a style",style_action,LIME,20)
	current_action.disabled = true
	inform("Wear an item to activate its bonus. Your colors carry over to every outfit.")

func try_style(id: String) -> void:
	if locked():return
	preview = id
	active_item = catalog[id]
	for key in buttons:guide.paint(buttons[key],ICE,key==id)
	edit.look = base.duplicate()
	edit.look[active_item.field] = int(active_item.value)
	edit.dress()
	guide.celebrate(active_item.label)
	top_label.text = active_item.effect + "    ·    " + dollars(active_item.monthlyCents) + " / month"
	if edit.first_setup:return
	hide_box()
	var own: bool = id in state.owned
	var worn: bool = base[active_item.field]==active_item.value
	current_action.text = ("Remove style" if worn else "Wear now") if own else "Add   ·   " + dollars(active_item.priceCents)
	current_action.disabled = not own and (shop.wallet.get("clockedIn",false) or active_item.priceCents > shop.wallet.cashCents)
	if not own and shop.wallet.get("clockedIn",false):current_action.text="Clock out to buy"
	inform("Currently worn" if worn else "In your wardrobe" if own else "Add to your draft, then choose Wear now.")

func style_action() -> void:
	if locked() or edit.first_setup or preview.is_empty():return
	var action := "buy"
	if preview in state.owned:
		action = "unequip" if base[active_item.field]==active_item.value else "equip"
	send({"action":action,"itemId":preview})

func send(request: Dictionary) -> void:
	if locked() or edit.first_setup:return
	var error: String=guide.checkout.style(self,request)
	if error:
		inform(error,true)
		return
	var item: Dictionary = catalog[request.itemId]
	if item.kind=="accessory":
		edit.Look.apply_accessories(base,state.equipped)
		show_section("bag")
		guide.celebrate("Stored" if request.action!="equip" else "In bag")
		if request.action=="buy":inform("Added to draft. Pack to activate the bonus.")
	else:
		show_section(item.kind)
		if request.action!="unequip":try_style(item.id)
		inform("Added to draft. Choose Wear now to equip." if request.action=="buy" else "Wardrobe updated.")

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
	return "While equipped" + ("   ·   " + dollars(item.upkeepCents) + " per task" if item.get("upkeepCents",0)>0 else "")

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
	UI.place(self,hover_card,Rect2(59,403,540,338))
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
	text(hover_card,Rect2(26,148,495,34),gear_usage(item),17,Color("cce5ff"),590)
	text(hover_card,Rect2(26,192,490,35),"Slot     " + slot_for(item),18,PAPER)
	text(hover_card,Rect2(26,228,490,35),"Roles   " + roles_for(item),18,PAPER)
	if item.has("requiredRoleLevel"):
		text(hover_card,Rect2(350,192,162,35),"Level %d"%item.requiredRoleLevel,18,GOLD,710,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.block(hover_card,Rect2(26,278,488,1),Color("786a53"))
	var price: String="Limited edition" if item.get("lootOnly",false) else dollars(item.priceCents)
	text(hover_card,Rect2(26,284,490,42),price+"    ·    "+dollars(item.monthlyCents)+" / month",19,GOLD,780)

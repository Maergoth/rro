extends Control
## Owned equipment and carry bonuses have separate slots and server receipts.
const UI = preload("res://scripts/atlas_ui.gd")
const Gear = preload("res://scripts/work_gear.gd")
const Grid = preload("res://scripts/carry_grid.gd")
const Art = preload("res://scripts/style_art.gd")
const INK := Color("103e5d")
const SEA := Color("007c84")
const MUTED := Color("496c80")
const PAPER := Color("fbfeff")
const ICE := Color("e6f3f7")
const LIME := Color("beef69")
const GOLD := Color("ffde98")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const DEPARTMENTS := ["Shirt","Pants","Belt","Shoes","Jewelry","Grooming","Accessories"]
const BODY_SLOTS := {"belt":"Belt","ears":"Ears","nose":"Nose","bracelet":"Wrist","socks":"Socks","scent":"Fragrance","cream":"Hand care"}

var guide
var edit
var shop
var profile: Dictionary
var state: Dictionary
var base: Dictionary
var catalog := {}
var accessories := []
var section := ""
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
var stat_filter := ""
var role_filter := ""
var selected_item := ""
var last_shop_id := ""
var role_stock := {}
var gear_index := 0
var list_offset := 0
var buttons := {}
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
	guide.heading.text = "Starting gear" if pending else "Personal items"
	card = guide.box(self, Rect2(659, 37, 888, 826), PAPER, 40, true)
	wallet = guide.button(card, Rect2(534, 25, 318, 76), "", toggle_ledger, Color("d6f4ea"), 18)
	wallet.tooltip_text = "Open monthly personal expenses"
	notice = UI.text(card, Rect2(31, 689, 826, 43), "", 17, SEA, 690, CENTER)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var turn: Panel = guide.box(self, Rect2(193, 787, 289, 70), Color("103e5def"), 35)
	for i in 2:
		var b: Button = guide.button(turn, Rect2(11 + i * 217, 10, 50, 50), "", guide.rotate_by.bind(-1 if i == 0 else 1), PAPER)
		UI.mark(b, "left" if i == 0 else "right", 13, 13, 24, INK)
	UI.text(turn, Rect2(62, 0, 165, 70), "Drag to turn", 18, PAPER, 650, CENTER)
	show_section("gear" if pending and state.owned.is_empty() and shop.wallet.ownedItems.is_empty() else initial)

func load_profile() -> void:
	profile = edit.session.character
	state = profile.styleShop
	catalog.clear()
	accessories.clear()
	for item in state.catalog:
		catalog[item.id] = item
		if is_misc(item):accessories.append(item)
	for item in shop.stock.items:
		if not item.get("restaurantOnly",false):role_stock[item.id]=item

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
	wallet.text = "Cash   "+dollars(shop.wallet.cashCents)+"\nUpkeep   "+dollars(profile.personalUpkeep.totalCents)+" / month"
	wallet.disabled = edit.first_setup

func toggle_ledger() -> void:
	hide_box()
	if is_instance_valid(ledger):
		if ledger.has_method("close_auction") and ledger.busy:return
		ledger.queue_free()
		ledger = null
		guide.previous.show()
		return
	if locked():return
	guide.previous.hide()
	ledger = Control.new()
	UI.place(self, ledger, Rect2(0, 0, 1600, 900))
	UI.block(ledger, Rect2(0, 0, 1600, 900),Color("082f4e94"))
	var panel: Panel = guide.box(ledger,Rect2(425, 95, 750, 710), PAPER, 38, true)
	UI.back_button(panel,Rect2(40,34,120,51),toggle_ledger)
	text(panel, Rect2(180, 26, 510, 68), "Personal upkeep", 35, INK, 800)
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
	text(panel,Rect2(42,529,640,55),"Total upkeep    "+dollars(profile.personalUpkeep.totalCents)+" / month",24)

func is_misc(item: Dictionary) -> bool:
	return item.get("kind")=="accessory" and not item.get("worn",false)

func category(item: Dictionary) -> String:
	if not item:return ""
	if item.kind=="clothes":return {"top":"Shirt","legs":"Pants","shoes":"Shoes"}[item.field]
	if item.kind=="accessory":
		if item.slot=="belt":return "Belt"
		if item.slot in ["nose","ears","bracelet"]:return "Jewelry"
		if item.slot=="socks":return "Shoes"
		if item.slot in ["cream","scent"]:return "Grooming"
		return "Accessories"
	return {"shirt":"Shirt","footwear":"Shoes"}.get(item.category,"Accessories")

func item_name(item: Dictionary) -> String:
	return item.get("label",item.get("name",""))

func role_label(id: String) -> String:
	return Gear.role(id)

func roles_for(item: Dictionary) -> String:
	return Gear.roles(item,shop.stock)

func suggested_roles(item: Dictionary) -> String:
	var names:=PackedStringArray()
	for role in item.get("preferredRoleIds",[]):names.append(role_label(role))
	if names.size()==0 or names.size()==shop.roles.item_count:return "All roles"
	return ", ".join(names)

func allowed(item: Dictionary) -> bool:
	return not item.has("allowedRoleIds") or shop.role in item.allowedRoleIds

func slot_for(item: Dictionary) -> String:
	if is_misc(item):return "Misc   ·   %d × %d" % [item.w,item.h]
	if item.kind=="accessory":return BODY_SLOTS.get(item.slot,"Accessories")
	if item.kind=="clothes":return category(item)
	if item.kind=="consumable":return "Single use"
	return item.edition.slotLabel if item.get("edition") else category(item)

func bonus(item: Dictionary) -> String:
	if item.has("effect"):return item.effect
	var duty:=item_role(item)
	if section=="gear":
		# Role filters are recommendations. Don't imply that an all-duty
		# bonus depends on the duty currently selected in Inventory.
		if role_filter in item.roleStats:duty=role_filter
		var benefits: Dictionary=item.roleStats[duty]
		if item.roleStats.values().all(func(stats):return stats==benefits):
			return Gear.bonus(item,duty,false)
	return Gear.bonus(item,duty)

func item_mark(parent: Control,item: Dictionary,area: Rect2) -> void:
	if item.kind in ["clothes","accessory"]:Art.icon(parent,item.id,area)
	else:Gear.icon(parent,item,area)

func equipped(item: Dictionary) -> bool:
	if item.kind=="clothes":return base[item.field]==item.value
	if item.kind=="accessory":return item.id in state.equipped
	return item.id in shop.equipment()

func owned(item: Dictionary) -> bool:
	return item.id in state.owned or shop.owned(item.id)>0

func inventory() -> Array:
	var items: Array=[]
	for key in state.owned:
		if key in catalog:items.append(catalog[key])
	for row in shop.wallet.ownedItems:
		if row.quantity>0 and row.itemId in role_stock:items.append(role_stock[row.itemId])
	return items

func show_section(kind: String) -> void:
	if locked() or edit.first_setup:return
	hide_box()
	section="bag" if kind=="bag" else "gear"
	preview=""
	guide.message.hide()
	active_item={}
	current_action=null
	edition_panel=null
	guide.target=0.
	edit.angle=-.32
	edit.look=base.duplicate()
	edit.dress()
	inform("")
	if is_instance_valid(layer):
		layer.hide()
		layer.queue_free()
	layer=Control.new()
	layer.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(card,layer,Rect2(0,0,888,826))
	controls.clear()
	buttons.clear()
	update_wallet()
	var items:=inventory()
	var buying:=section=="gear"
	# One destination for anything the character owns, regardless of which
	# catalog it came from. The list is independent of the fitted duty.
	var context: String="PERSONAL ITEMS" if buying else "EQUIPMENT"
	if pending and guide.checkout.fee:
		context+="   ·   "+dollars(guide.checkout.fee)+" creation fee"
	text(layer,Rect2(38,12,465,30),("7   /   " if pending else "")+context,15,SEA,850)
	controls.shop=tab("Shop",Rect2(35,47,131,53),buying,open_gear.bind(""))
	controls.inventory=tab("Inventory   "+str(items.size()),Rect2(174,47,190,53),not buying,open_inventory.bind(""))
	if not pending:
		controls.auction=btn(layer,Rect2(372,47,150,53),"World auction",open_auction,GOLD,17)
	controls.active=section
	controls.back=controls.inventory if buying else controls.shop
	if buying:
		equipment()
	else:
		bag(items)
	var save_label: String="Create character" if pending else "Save gear" if guide.inventory_entry else "Review changes"
	if pending:
		var total: int=guide.checkout.account_cash-int(shop.wallet.cashCents)
		if total>0:save_label+="   ·   Total "+dollars(total)
	controls.continue_button=btn(layer,Rect2(34,743,390 if buying else 820,59),save_label,finish,LIME if not buying else ICE,20)
	controls.save_gear=controls.continue_button

func tab(caption: String,rect: Rect2,active: bool,action: Callable) -> Button:
	var b:=btn(layer,rect,caption,action,SEA if active else ICE,18 if rect.size.y>50 else 16)
	if active:
		UI.skin(b,SEA,SEA,Color("00696f"),25)
		for key in ["font_color","font_focus_color","font_hover_color","font_pressed_color"]:b.add_theme_color_override(key,PAPER)
	return b

func back() -> void:
	if is_instance_valid(ledger):
		toggle_ledger()
		return
	if locked():return
	if section=="gear":open_inventory("")
	elif pending:guide.request_title()
	elif guide.inventory_entry:
		# Back must never commit a purchase. Save gear is the checkout action.
		guide.returning_to_title=false
		if guide.checkout.changed():guide.leave_dialog.popup_centered()
		else:guide.exit_creator()
	else:finish()

func finish() -> void:
	if locked():return
	if pending or guide.inventory_entry:
		guide.checkout.finish(guide,base)
	else:
		edit.look=base.duplicate()
		guide.close_store()

func open_inventory(id: String) -> void:
	if locked():return
	selected_item=id
	list_offset=0
	show_section("bag")

func open_gear(key: String) -> void:
	if locked():return
	if key in DEPARTMENTS or key=="All":
		if section=="bag":
			role_filter=""
			stat_filter=""
		department="" if key=="All" else key
		selected_item=""
	else:selected_item=last_shop_id
	list_offset=0
	show_section("gear")

func shop_pick(id: String) -> void:
	if locked():return
	selected_item=id
	show_section(section)

func select_duty(role_id: String) -> void:
	for i in shop.roles.item_count:
		if shop.roles.get_item_metadata(i)==role_id:
			shop.roles.select(i)
			shop.select_role(i)
			return

func reveal_item(role_id: String,item_id: String) -> void:
	select_duty(role_id)
	if item_id:open_inventory(item_id)
	else:open_gear("")

func cycle_duty(direction: int) -> void:
	if locked():return
	var index:=posmod(shop.roles.selected+direction,shop.roles.item_count)
	shop.roles.select(index)
	shop.select_role(index)
	show_section(section)

func draw_list(items: Array,area: Rect2) -> void:
	if items.is_empty():return
	var index:=maxi(0,items.find_custom(func(it):return it.id==selected_item))
	active_item=items[index]
	selected_item=active_item.id
	if selected_item in role_stock and allowed(active_item):
		gear_index=shop.goods.find_custom(func(it):return it.id==selected_item)
		if gear_index>=0:shop.show_item(gear_index)
	var scroll:=ScrollContainer.new()
	UI.place(layer,scroll,area)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var lines:=VBoxContainer.new()
	var height:=66 if section=="gear" else 64
	var gap:=7 if section=="gear" else 6
	lines.add_theme_constant_override("separation",gap)
	scroll.add_child(lines)
	for item in items:
		var row:=btn(lines,Rect2(0,0,379,height),"",shop_pick.bind(item.id))
		buttons[item.id]=row
		row.custom_minimum_size=Vector2(379,height)
		guide.paint(row,ICE,item.id==selected_item)
		inspect_item(row,item)
		item_mark(row,item,Rect2(11,7,50,50))
		var n: int=shop.owned(item.id)
		var title:=item_name(item)+("  ×%d"%n if n>1 else "")
		Gear._line(row,Rect2(69,2,295,32),title,17,Gear.tint(item) if item.has("rarity") else INK,775)
		var status: String="Equipped" if equipped(item) else "Owned" if owned(item) else dollars(item.priceCents)
		var context:=slot_for(item)
		if item.get("edition") and item.edition.setId:context+="   ·   %d/4"%Gear.progress(item,shop.role,shop.wallet).count
		if not allowed(item) and section=="bag":status=roles_for(item)
		text(row,Rect2(69,30,294,29),context+"   ·   "+status,15,SEA if equipped(item) else MUTED)
	var pitch:=height+gap
	if index*pitch<list_offset or index*pitch+height>list_offset+area.size.y:list_offset=maxi(0,index-2)*pitch
	scroll.set_deferred("scroll_vertical",list_offset)
	scroll.get_v_scroll_bar().value_changed.connect(func(v: float):
		if scroll.is_visible_in_tree():list_offset=int(v))

func choose_slot(key: String,ids: Array) -> void:
	if ids.is_empty():open_gear(key)
	else:shop_pick(ids[(ids.find(selected_item)+1)%ids.size()])

func bag(items: Array) -> void:
	# Slot shortcuts select equipped pieces in the single owned list. Empty
	# slots lead directly to that department, even on an empty character.
	var x:=34
	for key in DEPARTMENTS:
		var width:=int({"Shirt":93,"Pants":97,"Belt":83,"Shoes":98,"Jewelry":115,"Grooming":133,"Accessories":149}[key])
		var ids:=items.filter(func(it):return category(it)==key and equipped(it)).map(func(it):return it.id)
		var tile:=btn(layer,Rect2(x,119,width,76),"",choose_slot.bind(key,ids),Color("d9f5ec") if ids else ICE)
		text(tile,Rect2(2,7,width-4,28),key,16,INK,800,CENTER)
		var caption: String="Shop" if ids.is_empty() else "%d on"%ids.size() if ids.size()>1 else "Equipped"
		text(tile,Rect2(2,34,width-4,28),caption,14,SEA,740,CENTER)
		tile.tooltip_text="Shop "+str(key).to_lower() if not ids else "\n".join(ids.map(func(id):return item_name(catalog.get(id,role_stock.get(id)))))
		x+=width+8
	text(layer,Rect2(37,211,155,39),"Owned items",22,INK,800)
	if not pending:
		text(layer,Rect2(185,211,125,39),role_label(shop.role),16,SEA,770,HORIZONTAL_ALIGNMENT_RIGHT)
		for i in 2:
			var side: String="left" if i==0 else "right"
			var arrow:=btn(layer,Rect2(321+53*i,210,42,41),"",cycle_duty.bind(-1 if i==0 else 1))
			arrow.tooltip_text="Previous duty" if i==0 else "Next duty"
			UI.mark(arrow,side,11,10,20,INK)
			controls[side+"_duty"]=arrow
	draw_list(items,Rect2(35,259,401,414))
	if items.is_empty():
		var empty: Panel=guide.box(layer,Rect2(35,260,380,414),ICE,28)
		UI.mark(empty,"bag",151,70,78,SEA)
		text(empty,Rect2(12,168,356,44),"Your inventory is empty",22,INK,800,CENTER)
		var body:=text(empty,Rect2(28,211,324,69),"Choose a slot above to shop." if pending else "Choose a slot above to shop, then equip your purchase here.",17,MUTED,650,CENTER)
		body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		btn(empty,Rect2(41,306,298,58),"Browse shop",open_gear.bind(""),LIME)
	if active_item.get("edition"):edition_detail(active_item)
	else:misc_detail(active_item)
	if active_item:inventory_action(active_item)

func inventory_action(item: Dictionary) -> void:
	var wearing:=equipped(item)
	var verb:="Unequip" if wearing else "Equip"
	var action: Callable
	if item.id in catalog:
		action=send.bind({"action":"unequip" if wearing else "equip","itemId":item.id})
	elif not allowed(item):
		verb="Switch to "+role_label(item.allowedRoleIds[0])
		action=reveal_item.bind(item.allowedRoleIds[0],item.id)
	else:
		if item.kind=="consumable":verb="Use one"
		action=transact_gear.bind("unequip" if wearing else "equip")
	current_action=btn(layer,Rect2(449,617 if item.get("edition") else 357,404,54),verb,action,ICE if wearing else GOLD,20)
	controls.equip=current_action
	if item.id in role_stock and allowed(item):
		current_action.disabled=shop.wear.disabled or not shop.wear.visible
		if shop.wear.disabled:current_action.text="Requires level %d"%item.requiredRoleLevel
	var other:=replacement(item)
	if other and not wearing:inform("Equipping "+item_name(item)+" replaces "+item_name(other)+".")

func misc_detail(item: Dictionary) -> void:
	if item:
		var tile: Panel=guide.box(layer,Rect2(449,212,404,138),ICE,25)
		Gear._line(tile,Rect2(11,5,382,36),item_name(item),21,Gear.tint(item) if item.has("rarity") else INK,810,CENTER)
		text(tile,Rect2(6,38,392,29),slot_for(item)+"   ·   Upkeep "+dollars(item.monthlyCents)+" / month",16,MUTED,700,CENTER)
		var desc:=text(tile,Rect2(12,68,380,58),bonus(item),18,SEA,770,CENTER)
		desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var used:=0
	for row in state.carried:
		var it: Dictionary=catalog[row.itemId]
		used+=int(it.w)*int(it.h)
	var y:=424 if item else 221
	text(layer,Rect2(451,y,254,36),"Misc   ·   %d / 12"%used,21,INK,810)
	var pick:=btn(layer,Rect2(714,y,138,36),"Shop Misc",open_gear.bind("Accessories"),ICE,15)
	pick.tooltip_text="Browse accessories, including items that use bag space"
	grid=Grid.new()
	var width:=268 if item else 380
	UI.place(layer,grid,Rect2(449+(404-width)*.5,y+43,width,width*.75))
	grid.setup(accessories,state.carried,selected_item if is_misc(item) else "",state.owned)
	grid.selected.connect(shop_pick)
	grid.place.connect(place_bonus)
	grid.mouse_exited.connect(hide_box.bind(grid))
	grid.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseMotion and not event.button_mask:
			var id: String=grid.occupying(grid.cell_at(event.position))
			if id:show_box(grid,catalog[id])
			else:hide_box(grid)
		else:hide_box(grid))
	if not item:
		text(layer,Rect2(448,569,404,76),"Equip Misc items here for their bonuses.\nDrag to rearrange them.",17,MUTED,660,CENTER)
	elif is_misc(item):
		inform("Drag to rearrange Misc items." if equipped(item) else "Equip uses the first free space. You can also choose a spot in Misc.")

func edition_detail(item: Dictionary) -> void:
	var tile: Panel=guide.box(layer,Rect2(449,211,404,395),ICE,25)
	item_mark(tile,item,Rect2(13,11,79,79))
	text(tile,Rect2(99,5,292,28),Gear.grade(item)+"   ·   "+slot_for(item)+"   ·   "+roles_for(item),15,MUTED,750)
	Gear._line(tile,Rect2(99,32,290,34),item_name(item),22,Gear.tint(item),840)
	Gear._line(tile,Rect2(99,66,290,26),bonus(item)+"   ·   Upkeep "+dollars(item.monthlyCents)+"/mo",16,SEA,790)
	edition_panel=Gear.effects(tile,Rect2(11,103,382,280),item,shop.role,shop.wallet)

func filter_picker(field: String,values: Array,current: String,x: int) -> void:
	var picker:=OptionButton.new()
	picker.fit_to_longest_item=false
	picker.alignment=CENTER
	picker.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	UI.place(layer,picker,Rect2(x,184,188,44))
	picker.add_theme_font_override("font",UI.font(720))
	picker.add_theme_font_size_override("font_size",16)
	UI.skin(picker,ICE,Color("abd7e1"),Color("c9f2ed"),20)
	for key in ["font_color","font_focus_color","font_hover_color","font_pressed_color"]:picker.add_theme_color_override(key,INK)
	picker.add_theme_constant_override("modulate_arrow",1)
	picker.add_item("All "+field)
	picker.set_item_metadata(0,"")
	for value in values:
		picker.add_item(role_label(value) if field=="roles" else str(value).capitalize())
		picker.set_item_metadata(picker.item_count-1,value)
	picker.select(values.find(current)+1)
	picker.item_selected.connect(func(index: int):
		if field=="roles":role_filter=picker.get_item_metadata(index)
		else:stat_filter=picker.get_item_metadata(index)
		selected_item=""
		list_offset=0
		show_section("gear"))
	controls[field]=picker

func matches(item: Dictionary) -> bool:
	if item.get("restaurantOnly",false) or item.get("lootOnly",false):return false
	if department and category(item)!=department:return false
	if role_filter and role_filter not in item.get("preferredRoleIds",item.get("allowedRoleIds",shop.stock.roleSlots.keys())):return false
	if stat_filter:
		if item.get("rating",{}).get("stat")==stat_filter:return true
		for duty in item.get("roleStats",{}):
			if role_filter and duty!=role_filter:continue
			if item.roleStats[duty].get(stat_filter,0)>0:return true
		return false
	return true

func clear_filters() -> void:
	role_filter=""
	stat_filter=""
	open_gear("All")

func equipment() -> void:
	var x:=34
	for key in ["All"]+DEPARTMENTS:
		var width:=int({"All":57,"Shirt":84,"Pants":87,"Belt":73,"Shoes":93,"Jewelry":100,"Grooming":122,"Accessories":148}[key])
		controls[key]=tab(key,Rect2(x,118,width,48),department==key or (key=="All" and not department),open_gear.bind(key))
		x+=width+8
	filter_picker("roles",shop.stock.roleSlots.keys(),role_filter,35)
	filter_picker("stats",["stamina","intellect","dexterity","charisma","luck"],stat_filter,227)
	var available: Array=state.catalog+role_stock.values()
	var items:=available.filter(matches)
	if items.is_empty():
		text(layer,Rect2(36,352,816,63),"No items match these filters",24,INK,760,CENTER)
		btn(layer,Rect2(287,428,310,58),"Clear filters",clear_filters,LIME,19)
		return
	draw_list(items,Rect2(34,242,402,431))
	last_shop_id=selected_item
	var item:=active_item
	var tile: Panel=guide.box(layer,Rect2(449,186,404,485),ICE,30)
	if not equipped(item):preview_item(item)
	if item.kind=="accessory":
		match item.slot:
			"ears","nose":
				guide.target=.94
				edit.angle=-.78 if item.id=="earring-single" else .37 if item.slot=="ears" else .12
			"bracelet":edit.angle=.76 if item.id=="opal-cuff" else 1.22
			"timer","notebook":edit.angle=-.4
			"book","belt":edit.angle=.1
			"towel":edit.angle=.55
	item_mark(tile,item,Rect2(125,9,154,154))
	Gear._line(tile,Rect2(12,164,379,38),item_name(item),21,Gear.tint(item) if item.has("rarity") else INK,820,CENTER)
	text(tile,Rect2(13,207,377,31),slot_for(item)+"   ·   "+roles_for(item),16,MUTED,700,CENTER)
	var desc:=text(tile,Rect2(16,243,371,55),bonus(item),18,SEA,770,CENTER)
	desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var details:=text(tile,Rect2(18,318,367,74),suggested_roles(item),16,MUTED,650,CENTER)
	text(tile,Rect2(18,298,367,30),"RECOMMENDED FOR",14,SEA,820,CENTER)
	details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.block(tile,Rect2(36,404,331,1),Color("b6d5dc"))
	text(tile,Rect2(12,415,379,52),"Upkeep   "+dollars(item.monthlyCents)+" / month",18,INK,760,CENTER)
	if owned(item) and (item.id in catalog or shop.owned(item.id)>=item.stackLimit):
		current_action=btn(layer,Rect2(449,743,404,59),"View in Inventory",open_inventory.bind(item.id),LIME,20)
	else:
		var purchase:=send.bind({"action":"buy","itemId":item.id}) if item.id in catalog else transact_gear.bind("purchase")
		var verb:="Buy & equip" if pending and item.kind!="consumable" else "Buy"
		current_action=btn(layer,Rect2(449,743,404,59),verb+"   ·   "+dollars(item.priceCents),purchase,LIME,20)
		controls.buy=current_action
		if shop.wallet.get("clockedIn",false):
			current_action.disabled=true
			current_action.text="Clock out to buy"
		elif shop.wallet.cashCents<item.priceCents:
			current_action.disabled=true
			inform("You need "+dollars(item.priceCents-shop.wallet.cashCents)+" more.",true)
		elif item.id in role_stock and int(shop.levels.get(item_role(item),1))<int(item.requiredRoleLevel):
			current_action.disabled=true
			current_action.text="Requires level %d"%item.requiredRoleLevel
	if not notice.text:
		if pending and not owned(item):
			var other:=replacement(item)
			if other:inform("Replaces "+item_name(other)+".")
		elif preview:inform("Preview only   ·   "+("Equip in Inventory." if owned(item) else "Buy to keep this item in Inventory."))
		elif not owned(item):inform("Purchases go to Inventory. Equip them when you’re ready.")

func preview_item(item: Dictionary) -> void:
	if item.kind=="consumable" or item.get("slot") in ["scent","cream","coin"]:return
	preview=item.id
	var kit: Array=shop.equipped_art()
	var other:=replacement(item)
	if other:kit.erase(other.id)
	if item.kind=="clothes":
		edit.look[item.field]=int(item.value)
	elif item.kind=="accessory":
		var ids: Array=state.equipped.filter(func(key):return catalog[key].slot!=item.slot)
		ids.append(item.id)
		edit.Look.apply_accessories(edit.look,ids)
	else:
		kit.append(item.id)
	edit.dress(kit)

func replacement(item: Dictionary) -> Dictionary:
	if not allowed(item) or equipped(item):return {}
	if item.kind=="accessory":
		for key in state.equipped:
			if catalog[key].slot==item.slot:return catalog[key]
		return {}
	if item.id in role_stock:
		for row in shop.wallet.loadouts:
			if row.roleId==shop.role and row.slotId in item.equipSlots:return role_stock.get(row.itemId,{})
	if category(item) not in ["Shoes","Shirt"]:return {}
	for other in inventory():
		if other.kind!="accessory" and equipped(other) and category(other)==category(item):return other
	return {}

# The base outfit and role equipment both use a shirt and shoes. Explicitly
# remove a conflicting layer through the normal draft, including its bonus.
func remove_other_layer(item: Dictionary) -> String:
	if category(item) not in ["Shoes","Shirt"] or item.kind=="accessory":return ""
	var other:=replacement(item)
	if not other or catalog.has(other.id)==catalog.has(item.id):return ""
	if guide.checkout.order.changes.size()>508:return "Save your current changes first."
	if other.kind=="clothes":
		return guide.checkout.style(self,{"action":"unequip","itemId":other.id})
	var index: int=shop.goods.find_custom(func(it):return it.id==other.id)
	if index<0:return "Change to the duty with this item first."
	shop.show_item(index)
	return guide.checkout.gear(shop,"unequip")

func place_bonus(id: String,x: int,y: int) -> void:
	if not catalog.has(id) or not is_misc(catalog[id]):return
	send({"action":"equip","itemId":id,"x":x,"y":y})

func item_role(item: Dictionary) -> String:
	return shop.role if allowed(item) else item.allowedRoleIds[0]

func transact_gear(action: String) -> void:
	if locked() or edit.first_setup:return
	var item:=active_item
	if item.id not in role_stock:return
	if action=="purchase" and item_role(item)!=shop.role:
		select_duty(item_role(item))
		gear_index=shop.goods.find_custom(func(it):return it.id==item.id)
		if gear_index<0:return
		shop.show_item(gear_index)
	var error: String=remove_other_layer(item) if action=="equip" else ""
	if not error:error=guide.checkout.gear(shop,action)
	if error:
		inform(error,true)
		return
	shop.refresh()
	show_section("bag")
	if action=="purchase":purchased(item)

func purchased(item: Dictionary) -> void:
	# At creation the new purchase is selected in the bag. Use the normal
	# equip path so replacements, mixed clothing layers and Misc all agree.
	if pending and item.kind!="consumable":
		if not equipped(item):
			if item.id in catalog:send({"action":"equip","itemId":item.id})
			elif not current_action.disabled:transact_gear("equip")
		if equipped(item):inform(item_name(item)+" equipped.")
		elif is_misc(item):inform("Stored in Inventory. Make room in Misc to equip it.",true)
		return
	inform(item_name(item)+" is in Inventory. "+("Use it when you’re ready." if item.kind=="consumable" else "Choose Equip to use it."))

func send(request: Dictionary) -> void:
	if locked() or edit.first_setup:return
	var item: Dictionary=catalog[request.itemId]
	var error: String=remove_other_layer(item) if request.action=="equip" else ""
	if not error:error=guide.checkout.style(self,request)
	if error:
		inform(error,true)
		return
	if item.kind=="accessory":edit.Look.apply_accessories(base,state.equipped)
	selected_item=item.id
	show_section("bag")
	if request.action=="buy":purchased(item)
	elif request.action=="equip":guide.celebrate(item.label)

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
	UI.place(self,hover_card,Rect2(59,258,540,483) if special else Rect2(59,512,540,229))
	var name_text: String=item.get("name",item.get("label",""))
	var quality: String=Gear.grade(item) if item.has("rarity") else "Personal"
	var tint: Color=Gear.tint(item,true) if item.has("rarity") else PAPER
	var kind:=slot_for(item)
	text(hover_card,Rect2(26,16,413,33),quality.to_upper()+"   /   "+kind.to_upper(),15,GOLD,820)
	text(hover_card,Rect2(25,45,439,45),name_text,23,tint,820)
	item_mark(hover_card,item,Rect2(451,17,70,70))
	UI.block(hover_card,Rect2(26,100,488,1),Color("786a53"))
	text(hover_card,Rect2(26,110,485,40),bonus(item),21,Color("94efae"),780)
	if special:
		text(hover_card,Rect2(26,149,490,30),slot_for(item)+"    ·    "+roles_for(item)+"    ·    Level %d"%item.requiredRoleLevel,17,PAPER,660)
		Gear.effects(hover_card,Rect2(24,187,492,236),item,shop.role,shop.wallet,true)
		text(hover_card,Rect2(26,425,490,43),"Limited edition    ·    Upkeep "+dollars(item.monthlyCents)+" / month",18,GOLD,780)
		return
	Gear._line(hover_card,Rect2(26,145,490,30),"Roles   "+suggested_roles(item),17,PAPER,650)
	var price: String="Limited edition" if item.get("lootOnly",false) else dollars(item.priceCents)
	text(hover_card,Rect2(26,176,490,40),price+"    ·    Upkeep "+dollars(item.monthlyCents)+" / month",18,GOLD,780)

func open_auction() -> void:
	if pending or locked():return
	hide_box()
	guide.previous.hide()
	ledger=preload("res://scripts/world_shop.gd").new()
	UI.place(self,ledger,Rect2(0,0,1600,900))
	ledger.setup(edit.api,shop.wallet,shop.role,dollars,toggle_ledger)

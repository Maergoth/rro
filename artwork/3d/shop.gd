extends VBoxContainer
## Inventory is owned by the server in game. Studio transactions stay local.
const STOCK="res://shop.json"
const SAVE="user://fine-contour-shop-v1.json"
var ui
var api
var stock: Dictionary
var wallet: Dictionary
var levels:={}
var roles:=OptionButton.new()
var role: String
var goods: Array=[]
var listing:=ItemList.new()
var balance: Label
var title: Label
var details: Label
var stats: Label
var buy: Button
var wear: Button
var slot: String
var worn:=false
var busy:=false
var active:=0

func setup(host, session: Dictionary, connection) -> void:
	ui=host
	api=connection
	if api:
		stock=session.content.roleEquipment
		var discount:int=session.character.get("styleShop",{}).get("discount",0)
		if discount:
			stock=stock.duplicate(true)
			for item in stock.items:item.priceCents=roundi(float(item.priceCents)*(100-discount)/100.)
		wallet=session.inventory
		for p in session.character.roleProgress:levels[p.roleId]=int(p.level)
	else:
		stock=JSON.parse_string(FileAccess.get_file_as_string(STOCK))
		wallet={"cashCents":stock.startingCashCents,"activeRoleId":"server","ownedItems":[],"loadouts":[]}
		if FileAccess.file_exists(SAVE):
			var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(SAVE))
			if saved is Dictionary and saved.get("ownedItems") is Array and saved.get("loadouts") is Array and saved.has("cashCents"):wallet=saved
	balance=ui.tag(self,"",22,ui.TEAL)
	ui.tag(self,"Personal funds   ·   Purchases are immediate" if api else "Studio funds   ·   Local practice only",13)
	for id in stock.roleSlots:
		roles.add_item("%s   ·   Lv %d"%[str(id).capitalize(),levels.get(id,1)])
		roles.set_item_metadata(roles.item_count-1,id)
		if id==wallet.get("activeRoleId","server"):roles.select(roles.item_count-1)
	add_child(roles)
	ui.tint(roles,false)
	roles.item_selected.connect(select_role)
	listing.custom_minimum_size=Vector2(0,290)
	listing.add_theme_font_size_override("font_size",14)
	listing.add_theme_constant_override("v_separation",5)
	listing.fixed_icon_size=Vector2i(28,28)
	listing.add_theme_stylebox_override("panel",ui.color_style(ui.INK))
	listing.add_theme_stylebox_override("selected",ui.color_style(ui.TEAL))
	listing.add_theme_stylebox_override("selected_focus",ui.color_style(ui.TEAL))
	listing.add_theme_color_override("font_color",ui.PAPER)
	listing.item_selected.connect(show_item)
	add_child(listing)
	title=ui.tag(self,"",17,ui.INK)
	details=ui.tag(self,"",14)
	stats=ui.tag(self,"",14,ui.TEAL)
	for l in [title,details,stats]:l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var buttons: HBoxContainer=ui.row(self)
	buy=ui.action_button(buttons,"Buy",transact.bind("purchase"))
	wear=ui.action_button(buttons,"Equip",func():transact("unequip" if worn else "equip"))
	for b in [buy,wear]:
		b.add_theme_stylebox_override("disabled",ui.color_style(Color("#c5c3b9")))
		b.add_theme_color_override("font_disabled_color",ui.MUTE)
	select_role(roles.selected)

func select_role(index: int) -> void:
	role=roles.get_item_metadata(index)
	goods=stock.items.filter(func(item):return not item.get("restaurantOnly",false) and role in item.allowedRoleIds and (not item.get("lootOnly",false) or owned(item.id)>0))
	active=0
	refresh()
	if not ui.bodies.is_empty():ui.dress()

func equipment() -> Array:
	var selected: Array=[]
	for link in wallet.loadouts:
		if link.roleId==role:selected.append(link.itemId)
	return selected

func equipped_art() -> Array:
	return equipment()

func owned(id: String) -> int:
	for row in wallet.ownedItems:
		if row.itemId==id:return int(row.quantity)
	return 0

static func money(cents: int) -> String:
	var whole:=str(floori(cents/100.))
	var pos:=whole.length()-3
	while pos>0:
		whole=whole.insert(pos,",")
		pos-=3
	return "$"+whole+(".%02d"%(cents%100) if cents%100 else "")

func refresh() -> void:
	balance.text=money(wallet.cashCents)+"   available"
	listing.clear()
	for item in goods:
		var icon: Texture2D
		var path: String="res://assets/items/"+item.iconId.replace(".","-")+".png"
		if api and ResourceLoader.exists(path):icon=load(path)
		var row:=listing.add_item(item.name,icon)
		var n:=owned(item.id)
		listing.set_item_tooltip(row,"%s   ·   %s   ·   Level %d"%[item.qualityTier.capitalize(),money(item.priceCents),item.requiredRoleLevel])
		if item.id in equipment():listing.set_item_custom_fg_color(row,ui.GOLD)
		elif n>0:listing.set_item_custom_fg_color(row,Color("#94e2bf"))
		elif levels.get(role,1)<item.requiredRoleLevel:listing.set_item_custom_fg_color(row,Color("#abb7bf"))
	listing.select(active)
	show_item(active)

func show_item(i: int) -> void:
	active=i
	var item: Dictionary=goods[i]
	slot=""
	for option in item.equipSlots:
		if option in stock.roleSlots[role]:slot=option
	worn=item.id in equipment()
	var count:=owned(item.id)
	title.text=item.name
	details.text="%s   ·   %s   ·   Own %d\n%s"%[item.qualityTier.capitalize(),item.kind.capitalize(),count,item.description]
	var effects: Dictionary=item.get("useEffects",item.modifiers)
	var lines:=PackedStringArray()
	for key in effects:lines.append("%s  %+d"%[str(key).capitalize(),effects[key]])
	if item.get("monthlyCents",0)>0:lines.append("Upkeep  "+money(item.monthlyCents)+" / month")
	stats.text="   ·   ".join(lines)
	var locked: bool=levels.get(role,1)<item.requiredRoleLevel
	buy.visible=not item.get("lootOnly",false)
	buy.disabled=not buy.visible or busy or locked or count>=item.stackLimit or wallet.cashCents<item.priceCents
	buy.text="Level %d  ·  %s"%[item.requiredRoleLevel,money(item.priceCents)] if locked else "Owned" if count>=item.stackLimit else "Buy  "+money(item.priceCents)
	var consumable: bool=api!=null and item.kind=="consumable" and count>0
	wear.visible=slot!="" or consumable
	wear.text="Unequip" if worn else "Equip"
	if consumable:wear.text="Use one"
	wear.disabled=busy or locked or count<1
	if wear.visible:
		for link in wallet.loadouts:
			if link.roleId==role and link.slotId==slot and not worn:
				wear.text="Replace"
				for old in stock.items:
					if old.id==link.itemId:stats.text+="\nReplaces "+old.name

func transact(action: String) -> void:
	if busy or (buy.disabled if action=="purchase" else wear.disabled):return
	var item: Dictionary=goods[active]
	if action=="equip" and item.kind=="consumable":action="use"
	var payload:={"itemId":item.id,"roleId":role,"slotId":slot}
	if api:
		if action in ["purchase","use"]:payload.expectedQuantity=owned(item.id)
		if action=="purchase":payload.expectedPriceCents=item.priceCents
		busy=true
		ui.status.text="Updating inventory…"
		roles.disabled=true
		show_item(active)
		api.post_json("/v1/character/inventory/"+action,payload,receipt)
		return
	var old:=wallet.duplicate(true)
	if action=="purchase":
		wallet.cashCents-=item.priceCents
		if not owned(item.id):wallet.ownedItems.append({"itemId":item.id,"quantity":0})
		for entry in wallet.ownedItems:
			if entry.itemId==item.id:entry.quantity+=1
	else:
		wallet.loadouts=wallet.loadouts.filter(func(link):return link.slotId!=slot or link.roleId!=role)
		if action=="equip":wallet.loadouts.append(payload)
	var file:=FileAccess.open(SAVE,FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(wallet))
		file.close()
	else:wallet=old
	finish("Studio inventory updated" if file else "Unable to save practice purchase")

func receipt(ok: bool, data: Dictionary, _code: int) -> void:
	if _code==409:
		api.get_json("/v1/character/inventory",sync_wallet.bind(data.get("error",{}).get("message","Review your inventory")))
		return
	if not ok:
		finish(data.get("error",{}).get("message","Check your connection and reopen the shop"))
		return
	api.get_json("/v1/character/inventory",sync_wallet)

func sync_wallet(ok: bool, data: Dictionary, _code: int, message:="Inventory updated") -> void:
	if ok:
		wallet=data
		ui.session.inventory=data
		ui.session.character.cashCents=data.cashCents
	finish(message if ok else "Reopen to confirm the balance")

func finish(message: String) -> void:
	busy=false
	roles.disabled=false
	refresh()
	ui.dress()
	ui.status.text=message

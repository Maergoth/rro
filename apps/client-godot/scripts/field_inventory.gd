extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Live, owner-only inventory. The same sheet opens in each setting. Street
## fishing actions only exist while the player is actually walking outside.
const UI=preload("res://scripts/atlas_ui.gd")
const Layout=preload("res://scripts/ui_layout.gd")
const Gear=preload("res://scripts/work_gear.gd")
const PAPER=UI.PAPER
const GOLD=UI.GOLD
const DIM=UI.DIM
const MINT=UI.MINT
const SKY=Color("8cdcf2")
var game
var angler
var data:Dictionary={}
var bag:Dictionary={}
var tab:="Items"
var info:Label
var busy:=false
var message:=""
var sequence:=0
var scroll:=0
var inventory_panel:Panel

func _ready() -> void:
	add_to_group("ui_scale_views")
	resized.connect(refresh_ui_scale)

func refresh_ui_scale() -> void:
	if not is_instance_valid(inventory_panel) or not size.x or not size.y:return
	var area:=size
	var k:=minf(Layout.factor(),minf((area.x-32.)/842.,(area.y-32.)/736.))
	inventory_panel.scale=Vector2.ONE*k
	inventory_panel.position=Vector2(maxf(16.,area.x-k*924.),(area.y-k*736.)*.5)
	Layout.place(inventory_panel,"inventory",area)

func setup(host) -> void:
	game=host
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index=60
	fetch()

func fetch() -> void:
	if busy:return
	if angler and tab!="Items":
		angler.request_fishing()
		return
	busy=true
	sequence+=1
	message="Opening inventory…"
	rebuild()
	var path:="/v1/character/inventory" if angler else "/v1/character/inventory?fishing=1"
	game.api.request_json(path,HTTPClient.METHOD_GET,{},items_received.bind(sequence),true)

func items_received(ok:bool,state:Dictionary,_code:int,stamp:int) -> void:
	if stamp!=sequence or not visible or is_queued_for_deletion():return
	busy=false
	message=""
	if ok:
		bag=state
		if not angler:data=bag.get("fishing",{})
	else:message=state.get("error",{}).get("message","Could not load your items.")
	rebuild()

func _input(event:InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:return
	get_viewport().set_input_as_handled()
	if Bindings.code(event) in [KEY_ESCAPE,KEY_I]:close()

func close() -> void:
	hide()
	queue_free()

func clear() -> void:
	for child in get_children():
		child.hide()
		child.set_process(false)
		child.queue_free()

func page(name_:String) -> void:
	if busy or name_==tab:return
	tab=name_
	message=""
	scroll=0
	if loaded():rebuild()
	else:fetch()

func loaded() -> bool:
	return not bag.is_empty() if tab=="Items" else not data.is_empty()

func rebuild() -> void:
	clear()
	var panel:=Panel.new()
	UI.place(self,panel,Rect2(676,82,842,736))
	inventory_panel=panel
	refresh_ui_scale()
	panel.add_theme_stylebox_override("panel",UI.box(Color("0a2437f8"),Color("568597"),24,2))
	UI.text(panel,Rect2(32,16,474,57),"Tide & Timber" if tab=="Shop" else "Inventory",37,PAPER,800,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.button(panel,Rect2(715,23,97,42),"Close",close)
	info=UI.text(panel,Rect2(32,595,776,62),message,18,MINT,650)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var wallet:Dictionary=bag if tab=="Items" else data
	if wallet:UI.text(panel,Rect2(515,22,175,45),UI.money(wallet.get("cashCents",bag.get("cashCents",0))),24,GOLD,750,HORIZONTAL_ALIGNMENT_RIGHT)
	var names:=["Items","Fishing","Catch"]
	if angler and data.get("shop",false):names.push_front("Shop")
	if angler and angler.target and data.has("map"):names.append("Map")
	for i in names.size():
		var b:=UI.button(panel,Rect2(30+i*156,88,145,42),names[i],page.bind(names[i]))
		if names[i]==tab:UI.primary(b)
	if not loaded():
		UI.button(panel,Rect2(32,668,188,43),"Refresh",fetch)
		return
	if tab=="Map":angler.treasure(panel)
	else:list_items(panel)
	if tab=="Items":
		UI.text(panel,Rect2(32,662,774,50),"Change your loadout off the clock. Manage personal items from home.",18,PAPER)
	elif angler:angler.fishing_actions(panel)
	else:
		UI.text(panel,Rect2(32,662,774,50),"Step outside on foot to equip fishing gear. Sell your catch at Tide & Timber.",18,PAPER)

func personal_items(stack:VBoxContainer) -> void:
	var profile:Dictionary=game.bootstrap.get("character",{})
	var styles:Dictionary=profile.get("styleShop",{})
	var outfit=profile.get("appearance",{}).get("creator")
	var contents:Dictionary=game.bootstrap.get("content",{}).get("roleEquipment",{})
	var catalog:Dictionary={}
	for item in contents.get("items",[])+styles.get("catalog",[]):catalog[item.id]=item
	var owned:Dictionary={}
	var slots:Dictionary={}
	for entry in bag.get("ownedItems",[]):
		if entry.quantity>0:owned[entry.itemId]=int(entry.quantity)
	for id in styles.get("owned",[]):
		owned[id]=1
		var piece:Dictionary=catalog.get(id,{})
		if piece.get("kind")=="clothes" and outfit is Dictionary and outfit.get(piece.field)==piece.value:slots[id]="Worn"
	for id in styles.get("equipped",[]):slots[id]="Equipped"
	for carry in styles.get("carried",[]):slots[carry.itemId]="Carried"
	for entry in bag.get("loadouts",[]):slots[entry.itemId]=str(entry.roleId).capitalize()
	if bag.get("borrowedTool"):
		owned[bag.borrowedTool.itemId]=1
		slots[bag.borrowedTool.itemId]="On loan"
	for id in owned:
		var item:Dictionary=catalog.get(id,{})
		var label:String=item.get("label",item.get("name",str(id).capitalize()))
		if owned[id]>1:label+="   × %d"%owned[id]
		var benefit:String=item.get("effect",item.get("description",""))
		if not benefit and item.get("roleStats"):benefit=Gear.bonus(item,bag.activeRoleId,false)
		row(stack,label,benefit,slots.get(id,"Owned"),Callable(),MINT if slots.has(id) else SKY)

func list_items(panel:Control) -> void:
	var area:=ScrollContainer.new()
	UI.place(panel,area,Rect2(29,150,789,435))
	area.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var stack:=VBoxContainer.new()
	stack.custom_minimum_size.x=758
	area.add_child(stack)
	if tab=="Items":
		personal_items(stack)
	elif tab=="Catch":
		for name_ in data.basket:
			var fish:Dictionary=data.basket[name_]
			row(stack,name_,"Personal best %.2f kg   ·   %d in basket"%[fish.largest*.001,fish.count],UI.money(fish.value),Callable(),SKY)
	else:
		for item in data.catalog+data.charms:
			var bait:bool=item.kind=="bait"
			var qty:=int(data.bait.get(item.id,0))
			var owned:bool=qty>0 if bait else data.owned.has(item.id)
			var active:bool=data.equipped.get(item.kind)==item.id
			var label:String=item.name+("   × %d"%qty if bait and qty else "")
			var text:String=item.get("detail","")
			if item.kind=="trinket":text="%s   ·   +%d %s rating at work"%[item.grade.capitalize(),item.value,item.stat]
			if tab=="Shop" and angler:
				if item.kind=="trinket":continue
				var available:bool=(bait and qty<=240 or not owned) and data.cashCents>=item.cents
				var buy:Callable=angler.send.bind("buy",{"item":item.id,"cents":item.cents}) if available else Callable()
				row(stack,label,text,("Owned" if owned and not bait else "Full" if qty>240 else "Buy   "+UI.money(item.cents)),buy,GOLD)
			elif owned:
				var action:Callable=angler.send.bind("equip",{"item":item.id}) if angler and not data.has("cast") else Callable()
				var status:="Equipped" if active else "In bag"
				if action.is_valid():status="Unequip" if active else "Equip"
				row(stack,label,text,status,action,MINT if active else GOLD)
	if tab=="Items" and not stack.get_child_count():
		row(stack,"Your bag is empty","Personal items and work gear will appear here.","",Callable(),SKY)
	elif not stack.get_child_count():
		var hint:="Stand at the railing and choose Cast line under Fishing." if data.equipped.has("rod") else "Visit Tide & Timber for a rod. Bait and line upgrades are optional."
		row(stack,"No fish yet" if tab=="Catch" else "Your first cast",hint,"",Callable(),SKY)
	area.scroll_vertical=scroll
	area.set_deferred("scroll_vertical",scroll)
	area.get_v_scroll_bar().value_changed.connect(func(v):scroll=int(v))

func row(parent:Control,title:String,detail:String,caption:String,handler:Callable,tint:Color) -> void:
	var line:=Panel.new()
	line.custom_minimum_size=Vector2(755,79)
	line.add_theme_stylebox_override("panel",UI.box(Color("15364a"),UI.CLEAR,12))
	parent.add_child(line)
	UI.block(line,Rect2(8,13,4,53),tint)
	UI.text(line,Rect2(26,3,515,39),title,21,PAPER,740)
	var detail_text:=UI.text(line,Rect2(26,37,524,38),detail,15,DIM)
	detail_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	line.tooltip_text=detail
	if handler.is_valid():
		var button:=UI.button(line,Rect2(565,16,176,46),caption,handler,17)
		button.add_theme_color_override("font_color",tint)
	else:UI.text(line,Rect2(553,15,180,48),caption,18,tint,720,HORIZONTAL_ALIGNMENT_RIGHT)

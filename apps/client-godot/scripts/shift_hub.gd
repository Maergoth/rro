extends "res://scripts/career_view.gd"
## Employee tools and paid training share the shift clock and restaurant funds.
const Gear=preload("res://scripts/work_gear.gd")
var drills
var role_id: String
var stock: Dictionary={}
var shelf: Control
var busy:=false
var tabs: Dictionary={}
var actions: Dictionary={}
var menu_button: Button
var info: Label
var balance: Label
var scroll_y:=0

func start_hub(host,school: bool) -> void:
	game=host
	data=game.bootstrap
	set_process(false)
	role_id=game.current_role_id
	UI.block(self,Rect2(0,0,1600,900),Color("0c2e46cb"))
	sheet=panel(self,Rect2(190,75,1220,750),WHITE,42,true)
	sheet.mouse_filter=MOUSE_FILTER_STOP
	label(sheet,Rect2(44,19,560,65),"Training" if school else "Supply closet",40,BLUE,830)
	button(sheet,Rect2(967,31,203,55),"Back to shift",close_hub,PALE)
	info=label(sheet,Rect2(47,87,1120,47),"",20,MID)
	if school:
		info.text="Service continues during training. The restaurant pays labor and supplies for each drill."
		var venue: String=game.latest_snapshot.restaurant.name
		menu_button=button(sheet,Rect2(45,161,1128,103),"Learn the menu   ·   "+venue,learn_menu,LIME,BLUE,24)
		label(sheet,Rect2(47,282,1100,49),"Or train at a station",24,BLUE,830)
		var i:=0
		for role in data.character.training.roles:
			var b:=button(sheet,Rect2(45+285*(i%4),352+165*floori(i/4.),270,147),"",practice_role.bind(role.id),PALE)
			mark(b,106,16,58,role.id,AMBER if role.id==role_id else WHITE,SEA)
			label(b,Rect2(5,84,260,41),Gear.role(role.id),21,BLUE,820,CENTER)
			tabs[role.id]=b
			i+=1
	else:
		balance=label(sheet,Rect2(520,26,422,54),"",20,SEA,790,HORIZONTAL_ALIGNMENT_RIGHT)
		var i:=0
		for role in data.character.training.roles:
			tabs[role.id]=button(sheet,Rect2(43+i*163,145,154,50),Gear.role(role.id),list_duty.bind(role.id),PALE,BLUE,16)
			i+=1
		request("list","")

func go_back() -> void:
	if is_instance_valid(drills):drills.leave()
	else:close_hub()

func close_hub() -> void:
	if busy:return
	if is_instance_valid(game.current_floor):
		game.current_floor.set_process(true)
		game.current_floor.visits_blocked=false
	game.staff_hub=null
	queue_free()

func learn_menu() -> void:
	if is_instance_valid(drills):return
	drills=preload("res://scripts/menu_training.gd").new()
	open_drill()
	drills.setup_menu(self,game.current_restaurant_id,game.latest_snapshot.restaurant.name)

func practice_role(id: String) -> void:
	if is_instance_valid(drills):return
	drills=preload("res://scripts/practice.gd").new()
	open_drill()
	drills.setup(self,id)

func open_drill() -> void:
	sheet.hide()
	UI.place(self,drills,Rect2(0,0,1600,900))
	drills.tree_exited.connect(sheet.show)

func request(action: String,id: String) -> void:
	if busy:return
	busy=true
	info.text="Checking supplies…"
	game.api.post_json("/v1/shift/closet",{"action":action,"shiftId":game.current_shift_id,"itemId":id},received)

func received(ok: bool,result: Dictionary,_code: int) -> void:
	busy=false
	if not ok:
		info.text=result.get("error",{}).get("message","Couldn’t open this closet.")
		return
	stock=result
	refresh_stock()

func list_duty(id: String) -> void:
	if busy or not stock:return
	role_id=id
	scroll_y=0
	refresh_stock()

func refresh_stock() -> void:
	if is_instance_valid(shelf):
		shelf.hide()
		shelf.queue_free()
	var rows:=ScrollContainer.new()
	shelf=rows
	UI.place(sheet,rows,Rect2(43,217,1145,493))
	rows.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var list:=VBoxContainer.new()
	rows.add_child(list)
	list.add_theme_constant_override("separation",10)
	actions.clear()
	for key in tabs:UI.skin(tabs[key],LIME if key==role_id else PALE,Color.TRANSPARENT,AMBER,24)
	if stock.manage:balance.text="Restaurant funds    "+money(stock.treasuryCents)
	var held:=""
	for item in data.content.roleEquipment.items:
		if not item.get("restaurantOnly",false):continue
		var index: int=stock.stock.find_custom(func(entry):return entry.id==item.id)
		if index<0:continue
		var copies: Dictionary=stock.stock[index]
		if copies.mine:held=item.name
		if role_id not in item.allowedRoleIds:continue
		var tile:=panel(list,Rect2(0,0,1114,108),Color("dbf6e9") if copies.mine else PALE,22)
		tile.custom_minimum_size=Vector2(1114,108)
		Gear.icon(tile,item,Rect2(15,12,84,84))
		label(tile,Rect2(113,12,438,40),item.name,20,BLUE,820)
		var use: String="   ·   Single use" if item.kind=="consumable" else ""
		label(tile,Rect2(113,52,429,42),Gear.bonus(item,role_id)+use,16,SEA,730)
		label(tile,Rect2(553,12,185,39),"%d / %d available"%[copies.available,copies.total],17,BLUE)
		var who:=label(tile,Rect2(553,51,190,41),", ".join(copies.holders) if copies.holders else "On shelf" if copies.total else "Out of stock",16,MID)
		who.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		var take:=button(tile,Rect2(745,25,147,58),"Return" if copies.mine else "Equip",request.bind("return" if copies.mine else "borrow",item.id),AMBER if copies.mine else LIME)
		take.disabled=not copies.mine and copies.available==0
		actions[item.id]=take
		if stock.manage:
			var buy:=button(tile,Rect2(907,12,192,50),"Buy   "+money(item.priceCents),request.bind("buy",item.id),WHITE,BLUE,17)
			buy.disabled=stock.treasuryCents<item.priceCents
			label(tile,Rect2(905,65,196,31),"$%.2f / month"%(item.monthlyCents/100.),15,MID,650,CENTER)
			actions["buy-"+item.id]=buy
	info.text=("Equipped   ·   "+held+"     /     Choose another to swap." if held else "Equip one tool. It helps while you work that duty and returns when you clock out.")
	rows.set_deferred("scroll_vertical",scroll_y)
	rows.get_v_scroll_bar().value_changed.connect(func(v: float):scroll_y=int(v))

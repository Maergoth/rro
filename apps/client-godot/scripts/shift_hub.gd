extends "res://scripts/career_view.gd"
## Training holds one table across retries and station switches.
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
var held_tool:=false
var training_shift:=""
var training_table:=""
var rested_claimed:=false
var rested_xp:=0

func start_hub(host,school: bool) -> void:
	game=host
	data=game.bootstrap
	set_process(false)
	role_id=game.current_role_id
	UI.block(self,Rect2(0,0,1600,900),Color("0c2e46cb"))
	sheet=panel(self,Rect2(190,75,1220,750),WHITE,42,true)
	sheet.mouse_filter=MOUSE_FILTER_STOP
	UI.back_button(sheet,Rect2(43,24,181,55),close_hub,"Back to shift")
	label(sheet,Rect2(247,19,391,65),"Training" if school else "Supply closet",40,BLUE,830)
	info=label(sheet,Rect2(47,87,1120,47),"",20,MID)
	if school:
		training_shift=game.current_shift_id
		for seat in game.latest_snapshot.get("trainingTables",[]):
			if seat.characterId==game.bootstrap.character.id:training_table=seat.tableLabel
		update_training(game.latest_snapshot)
		var venue: String=game.latest_snapshot.restaurant.name
		menu_button=button(sheet,Rect2(45,161,654,103),"Learn the menu   ·   "+venue,learn_menu,LIME,BLUE,22)
		menu_button.clip_text=true
		menu_button.tooltip_text=venue
		button(sheet,Rect2(716,161,457,103),"Run a table   ·   Pickup to payment",practice_role.bind("server",true),PALE,BLUE,20)
		label(sheet,Rect2(47,282,1100,49),"Practice by role",24,BLUE,830)
		label(sheet,Rect2(356,282,815,49),"Sample orders use no stock and won’t affect your guests.",18,MID,650,HORIZONTAL_ALIGNMENT_RIGHT)
		var i:=0
		for role in data.character.training.roles:
			if role.id=="owner":continue
			var b:=button(sheet,Rect2(45+286*(i%4)+(143 if i>=4 else 0),352+165*floori(i/4.),270,147),"",practice_role.bind(role.id),PALE)
			mark(b,106,16,58,role.id,AMBER if role.id==role_id else WHITE,SEA)
			label(b,Rect2(5,75,260,35),Gear.role(role.id),21,BLUE,820,CENTER)
			var topics:String={
				"host-busser":"Seating and table resets","server":"Greeting through payment",
				"dishwasher":"Dishes, pans and repairs","cook":"Prep and grill timing",
				"chef":"Prep and plating","bartender":"Glasses and mixed drinks",
				"manager":"Lineup and cross-training"
			}.get(role.id,"")
			label(b,Rect2(5,108,260,27),topics,16,MID,660,CENTER)
			tabs[role.id]=b
			i+=1
	else:
		balance=label(sheet,Rect2(650,26,520,54),"",20,SEA,790,HORIZONTAL_ALIGNMENT_RIGHT)
		var i:=0
		for role in data.character.training.roles:
			if role.id=="owner":continue
			tabs[role.id]=button(sheet,Rect2(43+i*163,145,155,50),Gear.role(role.id),list_duty.bind(role.id),PALE,BLUE,16)
			i+=1
		request("list","")

func update_training(result: Dictionary) -> void:
	if result.has("tableLabel"):training_table=str(result.tableLabel) if result.tableLabel else ""
	rested_xp=int(result.get("restedXp",rested_xp))
	rested_claimed=result.get("restedClaimed",rested_claimed)
	info.text=training_status()

func training_status() -> String:
	var place:="Seated at "+training_table+"   ·   "+Bindings.hint("Close training, then press E to stand.")
	if training_table.is_empty():place="Starting a drill reserves an open table."
	if rested_claimed:
		return place+("   ·   %d rested XP left for live tickets."%rested_xp if rested_xp else "   ·   Rested XP used this shift.")
	return place+"   ·   Pass a drill to refill rested XP to 1,000."

func go_back() -> void:
	if is_instance_valid(drills):drills.leave()
	else:close_hub()

func close_hub() -> void:
	if busy:return
	finish_close()

func finish_close() -> void:
	if game.staff_hub!=self:return
	if is_instance_valid(game.current_floor):
		game.current_floor.set_process(true)
		game.current_floor.visits_blocked=false
	game.staff_hub=null
	queue_free()

func learn_menu() -> void:
	if busy or is_instance_valid(drills):return
	drills=preload("res://scripts/menu_training.gd").new()
	open_drill()
	drills.setup_menu(self,game.current_restaurant_id,game.latest_snapshot.restaurant.name)

func practice_role(id: String,tableside:=false) -> void:
	if busy or is_instance_valid(drills):return
	drills=preload("res://scripts/practice.gd").new()
	open_drill()
	drills.setup(self,id,tableside)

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


# A single checked-out tool goes in the temporary work bag. Show the
# restaurant's stock separately from this worker's actual set progress.
func edition_row(list: VBoxContainer,item: Dictionary,copies: Dictionary) -> void:
	var ed: Dictionary=item.edition
	var tint:=Gear.tint(item)
	var tile:=panel(list,Rect2(0,0,1114,167),Color("f3edfc"),22)
	tile.custom_minimum_size=Vector2(1114,167)
	var count:=int(copies.setPieces)
	var effect: String="Set active" if copies.setActive else ("Borrow to activate" if count==1 and not copies.mine else "Match any two")
	Gear.icon(tile,item,Rect2(13,18,116,116))
	label(tile,Rect2(144,7,552,35),item.name+"   ·   Epic",22,tint,810)
	Gear._line(tile,Rect2(144,44,552,26),Gear.bonus(item,role_id),17,SEA,720)
	label(tile,Rect2(144,79,568,25),"%s   ·   %d / 4   ·   %s"%[ed.setName,count,effect],17,tint,800)
	label(tile,Rect2(144,106,551,23),ed.special,16,BLUE,650)
	label(tile,Rect2(144,130,551,23),ed.specialty,16,BLUE,650)
	var state: String="In your work bag" if copies.mine else "%d / %d available"%[copies.available,copies.total]
	label(tile,Rect2(708,10,197,35),state,17,BLUE,770,CENTER)
	var take:=button(tile,Rect2(723,52,167,54),"Return" if copies.mine else "Swap" if held_tool else "Borrow",request.bind("return" if copies.mine else "borrow",item.id),AMBER if copies.mine else LIME)
	take.disabled=not copies.mine and copies.available==0
	take.tooltip_text="Uses your one work bag slot. Returns to the closet when you clock out."
	actions[item.id]=take
	var who:=label(tile,Rect2(710,111,192,36),", ".join(copies.holders) if copies.holders else "On shelf" if copies.total else "Out of stock",16,MID,630,CENTER)
	who.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if stock.manage:
		var buy:=button(tile,Rect2(909,52,188,54),"Buy   "+money(item.priceCents),request.bind("buy",item.id),WHITE,BLUE,17)
		buy.disabled=stock.treasuryCents<item.priceCents
		buy.tooltip_text="Buy a copy for the restaurant with restaurant funds."
		label(tile,Rect2(902,110,200,35),"$%.2f / month"%(item.monthlyCents/100.),15,MID,650,CENTER)
		actions["buy-"+item.id]=buy
	else:
		label(tile,Rect2(900,41,206,86),"Supplied by the\nowner or manager",16,MID,700,CENTER)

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
	held_tool=stock.stock.any(func(row):return row.mine)
	var held:=""
	var ordinary: Array=[]
	for item in data.content.roleEquipment.items:
		if not item.get("restaurantOnly",false):continue
		var index: int=stock.stock.find_custom(func(entry):return entry.id==item.id)
		if index<0:continue
		var copies: Dictionary=stock.stock[index]
		if copies.mine:held=item.name
		if role_id not in item.allowedRoleIds:continue
		if item.get("edition"):edition_row(list,item,copies)
		else:ordinary.append([item,copies])
	for entry in ordinary:
		var item: Dictionary=entry[0]
		var copies: Dictionary=entry[1]
		var tile:=panel(list,Rect2(0,0,1114,108),Color("dbf6e9") if copies.mine else PALE,22)
		tile.custom_minimum_size=Vector2(1114,108)
		Gear.icon(tile,item,Rect2(15,12,84,84))
		label(tile,Rect2(113,12,438,40),item.name,20,BLUE,820)
		var use: String="   ·   Single use" if item.kind=="consumable" else ""
		Gear._line(tile,Rect2(113,52,429,42),Gear.bonus(item,role_id)+use,16,SEA,730)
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
	info.text=("Work bag   ·   1 / 1     ·     "+held+"     ·     Returns at clock-out" if held else "Work bag   ·   0 / 1     ·     Borrow one tool for your shift. It returns at clock-out.")
	rows.set_deferred("scroll_vertical",scroll_y)
	rows.get_v_scroll_bar().value_changed.connect(func(v: float):scroll_y=int(v))

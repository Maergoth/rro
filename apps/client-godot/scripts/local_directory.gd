extends Control
## The street, GPS and desk share one source of current hiring information.
const UI=preload("res://scripts/atlas_ui.gd")
const District=preload("res://scripts/district_explorer.gd")
const PATH:="/v1/character/household"
const INK:=Color("112f3a")
const GREEN:=Color("006657")
const PAPER:=Color("fff8e6")
const TAN:=Color("eee6d1")
const RUST:=Color("903c27")
var game
var channel:String
var employer:Dictionary
var done:Callable
var page:Control
var notice:Label
var busy:=false
var tab:="jobs"
var supplies:Dictionary
var basket:Array=[]
var listings:Array=[]
var studio:Control
var before:Dictionary
var bounds:=Control.new()

func setup(host,source:String,resume:Callable,venue:Dictionary) -> void:
	game=host
	done=resume
	employer=venue
	channel=source
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	var shade:=ColorRect.new()
	shade.color=Color("031b2699")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bounds)
	bounds.size=Vector2(1600,900)
	resized.connect(fit)
	fit()
	game.sound.play_effect("page" if channel=="paper" else "tap")
	if employer:jobs()
	else:request({"action":"view"})

func fit() -> void:
	var k:=minf(size.x/1600.,size.y/900.)
	bounds.scale=Vector2.ONE*k
	bounds.position=(size-bounds.size*k)*.5

func _input(event:InputEvent) -> void:
	if is_instance_valid(studio):return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not busy:close()

func close() -> void:
	if busy or is_queued_for_deletion():return
	game.directory_view=null
	queue_free()
	if done.is_valid():done.call()

func action(parent:Control,r:Rect2,title:String,fn:Callable,accent:=false,pt:=18) -> Button:
	var b:=UI.button(parent,r,title,fn,pt)
	UI.skin(b,GREEN if accent else TAN,Color.TRANSPARENT,Color("117969") if accent else Color("ded7c4"),8)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,PAPER if accent else INK)
	return b

func shell() -> void:
	if page:
		page.hide()
		page.queue_free()
	page=Panel.new()
	UI.place(bounds,page,Rect2(310,64,980,772))
	page.add_theme_stylebox_override("panel",UI.box(PAPER,INK,6 if channel=="paper" else 28))
	var title:String={"door":"Help wanted","paper":"The District Daily","phone":"My phone","desk":"Home office"}[channel]
	UI.text(page,Rect2(48,25,735,62),title,44,INK,850,HORIZONTAL_ALIGNMENT_LEFT,true)
	action(page,Rect2(814,34,122,46),"Close",close)
	UI.block(page,Rect2(44,98,892,3),INK)
	notice=UI.text(page,Rect2(48,690,888,58),"",18,RUST,690)
	if employer:
		UI.text(page,Rect2(48,119,860,45),employer.name,26,GREEN,780)
	else:
		action(page,Rect2(44,119,137,50),"Jobs",jobs,tab=="jobs")
		action(page,Rect2(190,119,194,50),"Groceries",groceries,tab=="food")
		action(page,Rect2(393,119,209,50),"Clothes & gear",clothes)
		if supplies:
			var savings:String="   ·   %d%% off"%supplies.discount if supplies.discount else ""
			UI.text(page,Rect2(613,120,320,48),UI.money(supplies.cash)+savings,20,GREEN,730,HORIZONTAL_ALIGNMENT_RIGHT)

func request(body:Dictionary,conflict:="") -> void:
	if busy:return
	busy=true
	if not page:shell()
	var viewing:bool=body.action=="view"
	notice.text="Opening…" if viewing else "Placing order…"
	body.source=channel
	body.revision=supplies.get("revision",0)
	game.api.post_json(PATH,body,func(ok:bool,data:Dictionary,_code:int):
		busy=false
		if not ok:
			notice.text=data.get("error",{}).get("message","Please try again.")
			if _code==409 and not viewing:
				basket.clear()
				request({"action":"view"},notice.text)
			return
		supplies=data
		game.bootstrap.character.phone=data.phone
		game.bootstrap.character.cashCents=data.cash
		game.bootstrap.inventory.cashCents=data.cash
		basket.clear()
		if not viewing:game.sound.play_effect("credit")
		if tab=="food":
			groceries()
			if conflict:notice.text=conflict
			elif not viewing:notice.text="Delivered to your kitchen."
			elif data.expired:notice.text="%d expired portions discarded."%data.expired
		else:jobs(conflict))

func jobs(conflict:="") -> void:
	if busy:return
	tab="jobs"
	shell()
	busy=true
	notice.text="Checking openings…"
	game.api.get_json("/v1/regions/%s/restaurants"%game.bootstrap.character.homeRegionId,func(ok:bool,data:Dictionary,_code:int):
		busy=false
		if not ok:
			notice.text="Couldn’t reach local employers."
			return
		listings=data.restaurants
		show_jobs()
		if conflict:notice.text=conflict)

func show_jobs() -> void:
	var count:=0
	var viewport:=ScrollContainer.new()
	UI.place(page,viewport,Rect2(42,185,899,488 if employer or supplies.get("phone",false) else 414))
	var list:=VBoxContainer.new()
	viewport.add_child(list)
	list.size_flags_horizontal=SIZE_EXPAND_FILL
	for house in listings:
		if employer and house.id!=employer.id:continue
		if game.bootstrap.ownedRestaurants.any(func(h):return h.id==house.id):continue
		var roles:=District.advertised_roles(house)
		if not roles:continue
		if employer:
			for key in roles:
				var b:=action(list,Rect2(),"Apply for "+District.ROLES[key],apply.bind(key),true,21)
				b.custom_minimum_size=Vector2(790,58)
				count+=1
		else:
			var row:=Control.new()
			row.custom_minimum_size.y=92
			list.add_child(row)
			UI.text(row,Rect2(4,2,660,38),house.name,23,INK,800)
			UI.text(row,Rect2(637,2,204,38),"%d seats"%int(house.get("seats",house.get("capacity",0))) if house.get("seats",house.get("capacity",0)) else "Now hiring",16,RUST,690,HORIZONTAL_ALIGNMENT_RIGHT)
			UI.text(row,Rect2(4,42,853,37),"   ·   ".join(roles.map(func(key):return District.ROLES[key])),17,GREEN,640)
			UI.block(row,Rect2(4,87,838,1),TAN)
			count+=1
	notice.text=("Apply here to take a position." if employer else "Choose Look for job on your GPS and apply when you arrive.") if count else "No openings at the moment."
	if not employer and not supplies.get("phone",false):
		action(page,Rect2(44,620,868,52),"Buy cellphone   ·   "+UI.money(supplies.device),request.bind({"action":"phone","price":supplies.device}),true).disabled=supplies.cash<supplies.device
		if supplies.cash<supplies.device:notice.text="Save "+UI.money(supplies.device-supplies.cash)+" more to buy a phone."
	elif not employer and not game.bootstrap.get("employment") and count:notice.text+="     P   Phone"
	elif not employer and count:notice.text="P   Open your phone from home or on foot."

func apply(role:String) -> void:
	if busy:return
	busy=true
	notice.text="Applying…"
	game.api.post_json("/v1/restaurants/%s/apply"%employer.id,{"roleId":role},func(ok:bool,data:Dictionary,_c:int):
		busy=false
		if not ok:
			notice.text=data.get("error",{}).get("message","Please try again.")
			return
		game.bootstrap.employment=data.employment
		game.sound.play_effect("complete")
		shell()
		UI.text(page,Rect2(48,219,880,58),"Hired as "+District.ROLES[role],31,INK,810)
		UI.text(page,Rect2(48,285,855,55),"Use the front door to start your first shift.",21,GREEN,610)
		action(page,Rect2(48,375,263,55),"Back to the door",close,true))

func quantity(sku:String,delta:int) -> void:
	if busy:return
	if delta<0:basket.erase(sku)
	elif basket.size()<12 and supplies.lots.size()+basket.size()<24:basket.append(sku)
	groceries()

func groceries() -> void:
	if busy:return
	tab="food"
	if not supplies:
		request({"action":"view"})
		return
	shell()
	var total:=0
	var y:=191.
	for item in supplies.catalog:
		var n:=0
		var days:=0
		for lot in supplies.lots:
			if lot.key==item.key:
				n+=int(lot.portions)
				if not days:days=ceili((lot.until-supplies.now)/86400000.)
		var amount:=basket.count(item.sku)
		total+=amount*int(item.price)
		UI.text(page,Rect2(49,y,217,48),item.name,19,INK,750)
		UI.text(page,Rect2(268,y,195,48),"%d left  ·  %dd fresh"%[n,days] if n else "None at home",15,GREEN if n else RUST,620)
		UI.text(page,Rect2(464,y,244,48),"%d servings    %s"%[item.portions,UI.money(item.price)],17,INK,670)
		action(page,Rect2(711,y,54,46),"−",quantity.bind(item.sku,-1)).disabled=amount==0
		UI.text(page,Rect2(770,y,54,46),str(amount),19,INK,730,HORIZONTAL_ALIGNMENT_CENTER)
		action(page,Rect2(829,y,54,46),"+",quantity.bind(item.sku,1),true).disabled=basket.size()>=12 or supplies.lots.size()+basket.size()>=24
		y+=54
	UI.block(page,Rect2(46,633,860,2),INK)
	UI.text(page,Rect2(46,642,378,54),"Pantry    %d / 24 packs"%(supplies.lots.size()+basket.size()),19,INK,710)
	action(page,Rect2(553,652,354,61),"Order   ·   "+UI.money(total),request.bind({"action":"order","items":basket.duplicate(),"price":total}),true).disabled=not total or supplies.cash<total
	if total>supplies.cash:notice.text="You need "+UI.money(total-supplies.cash)+" more."
	elif basket.size()==12:notice.text="Order up to 12 packs at a time."
	elif supplies.lots.size()+basket.size()>=24:notice.text="Your pantry is full."

func clothes() -> void:
	if busy:return
	if not supplies:
		request({"action":"view"})
		return
	if not game.can_open_work_shop():
		notice.text="Finish setting up your character and clock out to shop."
		return
	before=game.bootstrap.duplicate(true)
	game.character_draft=preload("res://scripts/character_draft.gd").new(game)
	bounds.hide()
	studio=Control.new()
	add_child(studio)
	studio.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	game.mount_studio(studio,game.CREATOR_PATH,false,true)
	var guide=game.current_editor.guide
	guide.back_to_title.text="      Close"
	guide.leave_dialog.title="Leave the shop?"

func end_shop() -> void:
	if busy:return
	busy=true
	game.api.get_json("/v1/bootstrap",func(ok:bool,data:Dictionary,_code:int):
		game.bootstrap=data if ok else before
		game.character_draft=preload("res://scripts/character_draft.gd").new(game)
		game.current_editor=null
		studio.queue_free()
		studio=null
		busy=false
		close())

extends Control
## One tackle box per active street. Casts use local input with a single
## settlement at the server. Nearby players see the same buried chest.
const UI=preload("res://scripts/atlas_ui.gd")
const Cast=preload("res://scripts/fishing_cast.gd")
const Chest=preload("res://scripts/buried_chest.gd")
const PAPER=UI.PAPER
const GOLD=UI.GOLD
const INK=UI.INK
const DIM=UI.DIM
const MINT=UI.MINT
const SKY=Color("8cdcf2")
var trip
var street
var data:Dictionary={}
var chests:Dictionary={}
var piers:Dictionary={}
var target:Dictionary={}
var tab:="Tackle"
var info:Label
var busy:=false
var round_view:Cast
var heading:=Vector2.ZERO
var message:=""
var wanted:=""
var sequence:=0
var scroll:=0

func setup(owner_trip) -> void:
	trip=owner_trip
	street=trip.street
	for place in street.places:
		if place.kind=="fishing":piers[block_at(street.point(place))]=place
	hide()
	trip.add_child(self)
	size=Vector2(1600,900)
	trip.resized.connect(layout)
	layout()

func layout() -> void:
	var k:=minf(trip.size.x/1600.,trip.size.y/900.)
	scale=Vector2.ONE*k
	position=(trip.size-size*k)*.5

func _exit_tree() -> void:
	sync_chests([])
	if is_instance_valid(street) and street.angling==self:street.angling=null

static func block_at(p:Vector2) -> Vector2i:
	return Vector2i((p/40.).floor())

func at_pier() -> bool:
	return piers.has(block_at(street.position_2d))

func set_chart(chart:Dictionary) -> void:
	target={}
	for place in piers.values():
		if place.pier==chart.get("pier",-1):
			target=place
			break

func shop() -> bool:
	var place:Dictionary=piers.get(block_at(street.position_2d),{})
	return place.get("pier",-1)==0 and street.position_2d.distance_to(street.point(place))<4.9

func water() -> bool:
	var at:Vector2=street.position_2d
	var block:=block_at(at)
	if not piers.has(block) and street.roads.at(block)!="W":return false
	var d:=(at-Vector2(block)*40.-Vector2(20,20)).abs()-Vector2(7.17,13.29)
	return maxf(d.x,d.y)>=0. and d.max(Vector2.ZERO).length()<=1.95

func sync_chests(rows:Array) -> void:
	var keep:={}
	for row in rows:
		if street.driving or (street.ride and street.ride.rider) or not at_pier():break
		var p:=Vector2(row.x,row.z)
		if block_at(p)!=block_at(street.position_2d) or p.distance_to(street.position_2d)>=15.:continue
		keep[row.id]=true
		if chests.has(row.id):continue
		var mound:=Chest.new()
		mound.build(street.district,street.paint,row)
		chests[row.id]=mound
	for id in chests.keys():
		if not keep.has(id):remove_mound(id)

func remove_mound(id:String) -> void:
	if is_instance_valid(chests.get(id)):chests[id].queue_free()
	chests.erase(id)

func chest_at() -> String:
	for id in chests:
		var p:Vector3=chests[id].position
		if street.position_2d.distance_to(Vector2(p.x,p.z))<=2.15:return id
	return ""

func prompt() -> String:
	if chest_at():return "Dig up the buried chest"
	if shop():return "Tide & Timber   ·   Buy tackle or sell fish"
	if water():return "Fish at the railing"
	return ""

func mark_map(canvas:Control,base:Vector2,scale_px:float) -> void:
	if not target:return
	var center:Vector2=base+(street.point(target)+Vector2(10,10))*scale_px
	var radius:=maxf(15.,18.*scale_px)
	if not Rect2(Vector2.ZERO,canvas.size).grow(radius).has_point(center):return
	canvas.draw_circle(center,radius,Color("b1532d4c"))
	for dir in [Vector2(.7,.7),Vector2(-.7,.7)]:
		canvas.draw_line(center-radius*dir,center+radius*dir,INK,7.,true)
		canvas.draw_line(center-radius*dir,center+radius*dir,Color("ff8656"),4.,true)

func open_box(context:=true) -> void:
	if visible or street.driving or street.frozen or street.choosing:return
	heading=Vector2(street.yaw,street.pitch)
	street.release()
	street.hud.hide()
	wanted=chest_at() if context else ""
	tab="Shop" if context and shop() else "Tackle"
	message="Checking the counter…" if tab=="Shop" else "Opening your tackle box…"
	data={}
	scroll=0
	show()
	rebuild()
	var stamp:=sequence
	busy=true
	await trip.players.confirm_walk()
	if stamp!=sequence or not visible:return
	busy=false
	send("view")

func close() -> void:
	if not visible:return
	if round_view and not busy:cancel_cast()
	sequence+=1
	busy=false
	clear()
	hide()
	street.yaw=heading.x
	street.pitch=heading.y
	street.update_camera()
	street.hud.show()
	street.hud.refresh(1.)
	street.capture()

func clear() -> void:
	for child in get_children():
		child.hide()
		child.set_process(false)
		child.queue_free()
	round_view=null

func send(action:String,extra:Dictionary={}) -> void:
	if busy or not visible:return
	busy=true
	sequence+=1
	var body:={"action":action,"regionId":trip.region,"version":data.get("version",0)}
	body.merge(extra)
	if is_instance_valid(info):info.text="Waiting for the pier…"
	trip.game.api.request_json("/v1/fishing",HTTPClient.METHOD_POST,body,received.bind(action,sequence),true)

func received(ok:bool,state:Dictionary,_code:int,action:String,stamp:int) -> void:
	if stamp!=sequence or not visible:return
	busy=false
	if not ok:
		message=state.get("error",{}).get("message","Could not reach the pier.")
		data={}
		wanted=""
		rebuild()
		return
	data=state
	if trip.game.bootstrap.has("character"):trip.game.bootstrap.character.cashCents=data.cashCents
	if trip.game.bootstrap.has("inventory"):trip.game.bootstrap.inventory.cashCents=data.cashCents
	set_chart(data.get("map",{}))
	if action=="cast":
		play_cast()
		return
	if action=="view" and wanted and not data.has("cast"):
		var chest:=wanted
		wanted=""
		send("dig",{"chest":chest})
		return
	if not data.shop and tab=="Shop":tab="Tackle"
	var result:Dictionary=data.result
	message=result.get("message","")
	if result.get("escaped"):message="The fish slipped off the line. Strike once per green ring."
	if result.has("grams"):
		message="%s   ·   %.2f kg   ·   %s"%[result.name,result.grams*.001,UI.money(result.value)]
		if result.get("record"):message+="   ·   Personal best"
		if result.get("level"):message+="   ·   Fishing level %d!"%result.level
		if result.get("map"):
			tab="Map"
			message+="   ·   Treasure map!"
	if action=="dig":
		tab="Tackle"
		message="Found "+UI.money(result.cash)
		if result.item:message+="   ·   "+result.grade.capitalize()+" "+result.item
		if result.quantity:message+="   ·   %d %s"%[result.quantity,result.bait]
		remove_mound(result.chest)
	if action=="sell":message="Catch sold for "+UI.money(result.cash)
	if data.has("cast"):message="A previous line is still out. Reel in before casting again."
	if action=="cancel":message="Line reeled in."
	if tab=="Map" and not target:tab="Tackle"
	rebuild()

func play_cast() -> void:
	clear()
	var middle:=Vector2(block_at(street.position_2d))*40.+Vector2(20,20)
	street.yaw=-Vector2.UP.angle_to(middle-street.position_2d)
	street.pitch=-.31
	street.update_camera()
	round_view=Cast.new()
	add_child(round_view)
	round_view.reeled.connect(finish_cast)
	round_view.start(data.cast)

func finish_cast(times:Array) -> void:
	send("finish",{"taps":times,"token":data.cast.token})

func cancel_cast() -> void:
	if round_view:round_view.set_process(false)
	send("cancel",{"token":data.cast.token})

func _input(event:InputEvent) -> void:
	if not visible or not street.focused:return
	var key:bool=event is InputEventKey and event.pressed and not event.echo
	if key and event.keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if round_view and not busy:cancel_cast()
		else:close()
	elif round_view and not busy and ((key and event.keycode==KEY_SPACE) or (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT)):
		get_viewport().set_input_as_handled()
		var good:=round_view.strike(Time.get_ticks_msec()-round_view.started)
		if is_instance_valid(trip.game.get("sound")):trip.game.sound.play_effect("splash" if good else "miss")

func page(name_:String) -> void:
	if busy:return
	tab=name_
	message=""
	scroll=0
	rebuild()

func locate() -> void:
	if not target:return
	street.set_destination(target)
	close()
	street.hud.show_map()
	street.hud.factor=4.
	street.hud.recenter(street.point(target)+Vector2(10,10))

func rebuild() -> void:
	clear()
	var panel:=Panel.new()
	UI.place(self,panel,Rect2(676,82,842,736))
	panel.add_theme_stylebox_override("panel",UI.box(Color("0a2437f8"),Color("568597"),24,2))
	UI.text(panel,Rect2(32,16,535,57),"Tide & Timber" if tab=="Shop" else "Tackle box",37,PAPER,800,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.button(panel,Rect2(715,23,97,42),"Close",close)
	info=UI.text(panel,Rect2(32,595,776,62),message,18,MINT,650)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if not data:
		UI.button(panel,Rect2(32,668,188,43),"Refresh",send.bind("view"))
		return
	UI.text(panel,Rect2(515,22,175,45),UI.money(data.cashCents),24,GOLD,750,HORIZONTAL_ALIGNMENT_RIGHT)
	var names:=["Tackle","Catch"]
	if data.shop:names.push_front("Shop")
	if target:names.append("Map")
	for i in names.size():
		var b:=UI.button(panel,Rect2(30+i*156,88,145,42),names[i],page.bind(names[i]))
		if names[i]==tab:UI.primary(b)
	if tab=="Map":treasure(panel)
	else:list_items(panel)
	if data.has("cast"):
		UI.primary(UI.button(panel,Rect2(30,665,254,46),"Reel in",cancel_cast))
		return
	if data.water and (not data.shop or tab=="Tackle"):
		var has_rod:bool=data.equipped.has("rod")
		var cast:=UI.button(panel,Rect2(30,665,246,46),"Cast line" if has_rod else "Rod required",send.bind("cast"))
		UI.primary(cast)
		cast.disabled=not has_rod
		UI.text(panel,Rect2(290,662,520,50),"Strike once when the float rings turn green." if has_rod else "Buy a rod at Tide & Timber on the map.",18,PAPER)
	elif data.shop:
		var amount:=0
		for row in data.basket.values():amount+=int(row.value)
		var sell:=UI.button(panel,Rect2(30,664,310,47),"Sell catch   +"+UI.money(amount),send.bind("sell",{"cents":amount}))
		UI.primary(sell)
		sell.disabled=amount==0
		UI.text(panel,Rect2(355,662,457,50),"New gear equips on purchase.",18,PAPER)
	else:UI.text(panel,Rect2(32,662,774,50),"Find Tide & Timber on the map. Press E by a waterside railing to cast.",18,PAPER)

func list_items(panel:Control) -> void:
	var area:=ScrollContainer.new()
	UI.place(panel,area,Rect2(29,150,789,435))
	area.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var stack:=VBoxContainer.new()
	stack.custom_minimum_size.x=758
	area.add_child(stack)
	if tab=="Catch":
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
			if tab=="Shop":
				if item.kind=="trinket":continue
				var available:bool=(bait and qty<=240 or not owned) and data.cashCents>=item.cents
				var buy:=send.bind("buy",{"item":item.id,"cents":item.cents}) if available else Callable()
				row(stack,label,text,("Owned" if owned and not bait else "Full" if qty>240 else "Buy   "+UI.money(item.cents)),buy,GOLD)
			elif owned:row(stack,label,text,"Unequip" if active else "Equip",send.bind("equip",{"item":item.id}),MINT if active else GOLD)
	if not stack.get_child_count():
		var hint:="Stand at the railing and choose Cast line under Tackle." if data.equipped.has("rod") else "Visit Tide & Timber for a rod. Bait and line upgrades are optional."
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
	UI.text(line,Rect2(26,39,544,32),detail,16,DIM)
	if handler.is_valid():
		var button:=UI.button(line,Rect2(565,16,176,46),caption,handler,17)
		button.add_theme_color_override("font_color",tint)
	else:UI.text(line,Rect2(553,15,180,48),caption,18,tint,720,HORIZONTAL_ALIGNMENT_RIGHT)

func treasure(panel:Control) -> void:
	UI.text(panel,Rect2(32,144,767,62),target.name+"    ·    "+target.address,25,GOLD,750)
	var note:=UI.text(panel,Rect2(32,226,741,137),"Search both banks inside the marked circle for a wooden lid poking out of the dirt. Walk up and press E to dig. Anyone can claim the chest first.",23,PAPER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var hours:=maxi(0,ceili((float(data.map.expires)*.001-Time.get_unix_time_from_system())/3600.))
	UI.text(panel,Rect2(32,399,740,42),"Up to %d hours left   ·   Public treasure"%hours,20,SKY)
	UI.primary(UI.button(panel,Rect2(32,481,388,54),"Mark search area on map",locate))

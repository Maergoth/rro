extends "res://scripts/field_inventory.gd"
## One tackle box per active street. Casts use local input with a single
## settlement at the server. Nearby players see the same buried chest.
const Cast=preload("res://scripts/fishing_cast.gd")
const Trophy=preload("res://scripts/fishing_trophy.gd")
const Chest=preload("res://scripts/buried_chest.gd")
var trip
var street
var chests:Dictionary={}
var piers:Dictionary={}
var target:Dictionary={}
var round_view:Cast
var reel_buttons:={}
var heading:=Vector2.ZERO
var wanted:=""

func setup(owner_trip) -> void:
	trip=owner_trip
	game=trip.game
	angler=self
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
	if not piers.has(block):
		if street.roads.banks:return street.roads.shore(at)
		if street.roads.at(block)!="W":return false
	# Match commute_block.quays() and the server. Measure from the rail
	# itself, including the corner, not the outer face of the stone curb.
	var offset:=(at-Vector2(block)*40.-Vector2(20,20)).abs()
	if offset.x<7.17 and offset.y<13.29:return false
	return (offset-Vector2(7.03,13.12)).max(Vector2.ZERO).length_squared()<=1.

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
	if water():return "Fish at the railing" if at_pier() or not street.roads.banks else "Fish from the bank"
	return ""

func mark_map(canvas:Control,base:Vector2,scale_px:float) -> void:
	if not target:return
	var center:Vector2=base+(street.point(target)+Vector2(10,10))*scale_px
	var radius:=maxf(15.,18.*scale_px)
	if not Rect2(Vector2.ZERO,canvas.size).grow(radius).has_point(center):return
	canvas.draw_circle(center,radius,Color("b1532d4c"))
	for dir in [Vector2(.7,.7),Vector2(-.7,.7)]:
		canvas.draw_line(center-radius*dir,center+radius*dir,UI.INK,7.,true)
		canvas.draw_line(center-radius*dir,center+radius*dir,Color("ff8656"),4.,true)

func open_box(context:=true) -> void:
	if visible or street.driving or street.frozen or street.choosing:return
	heading=Vector2(street.yaw,street.pitch)
	street.hud.release_menu()
	street.release()
	street.hud.hide()
	wanted=chest_at() if context else ""
	tab=("Shop" if shop() else "Fishing") if context else "Items"
	data={}
	bag={}
	scroll=0
	show()
	fetch()

func request_fishing() -> void:
	message="Checking the counter…" if tab=="Shop" else "Checking fishing gear…"
	rebuild()
	var stamp:int=sequence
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
	super.clear()
	round_view=null
	reel_buttons.clear()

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
	if bag:bag.cashCents=data.cashCents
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
	if not data.shop and tab=="Shop":tab="Fishing"
	var result:Dictionary=data.result
	message=result.get("message","")
	if result.get("escaped"):
		message={"miss":"The fish slipped away. Strike when the bobber plunges.",
			"early":"Too early! Wait for the bobber to plunge.",
			"line":"The line snapped. Release when the fish runs.",
			"rod":"The rod buckled. Release when the line gets tight.",
			"slack":"The hook slipped loose. Hold to reel when the line goes slack.",
			"escape":"The fish got away. Reel between runs to bring it closer."}.get(result.get("reason",""),"The fish slipped away.")
	if result.has("grams"):
		message="%s   ·   %.2f kg   ·   %s"%[result.name,result.grams*.001,UI.money(result.value)]
		if result.get("record"):message+="   ·   Personal best"
		if result.get("level"):message+="   ·   Fishing level %d!"%result.level
		if result.get("map"):
			tab="Map"
			message+="   ·   Treasure map!"
	if action=="dig":
		tab="Fishing"
		message="Found "+UI.money(result.cash)
		if result.item:message+="   ·   "+result.grade.capitalize()+" "+result.item
		if result.quantity:message+="   ·   %d %s"%[result.quantity,result.bait]
		remove_mound(result.chest)
	if action=="sell":message="Catch sold for "+UI.money(result.cash)
	if data.has("cast"):message="A previous line is still out. Reel in before casting again."
	if action=="cancel":message="Line reeled in."
	if tab=="Map" and not target:tab="Fishing"
	rebuild()
	if action=="finish" and result.has("grams"):
		if is_instance_valid(trip.game.get("sound")):trip.game.sound.play_effect("fish_caught")
		var card:=Trophy.new()
		add_child(card)
		card.present(result)

func play_cast() -> void:
	clear()
	var middle:=Vector2(block_at(street.position_2d))*40.+Vector2(20,20)
	if not at_pier() and street.roads.banks:
		var water_point:Vector2=street.roads.shore_point(street.position_2d)
		if water_point.is_finite():middle=water_point
	street.yaw=-Vector2.UP.angle_to(middle-street.position_2d)
	street.pitch=-.31
	street.update_camera()
	round_view=Cast.new()
	add_child(round_view)
	round_view.reeled.connect(finish_cast)
	round_view.start(data.cast)

func finish_cast(inputs:Dictionary) -> void:
	send("finish",inputs.merged({"token":data.cast.token}))

func cancel_cast() -> void:
	if round_view:round_view.set_process(false)
	send("cancel",{"token":data.cast.token})

func _notification(what:int) -> void:
	# The OS can swallow a button-up when switching away mid-fight.
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and round_view and not busy and reel_buttons:
		reel_buttons.clear()
		round_view.reel(false,Time.get_ticks_msec()-round_view.started)

func _input(event:InputEvent) -> void:
	if not visible or not street.focused:return
	var key:bool=event is InputEventKey and event.pressed and not event.echo
	if key and Bindings.code(event) in [KEY_ESCAPE,KEY_I]:
		get_viewport().set_input_as_handled()
		if round_view and not busy:cancel_cast()
		else:close()
	elif round_view and not busy and ((event is InputEventKey and not event.echo and event.keycode==KEY_SPACE) or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT)):
		get_viewport().set_input_as_handled()
		var button:=event is InputEventKey
		if event.pressed:reel_buttons[button]=true
		else:reel_buttons.erase(button)
		var hooked:=round_view.reel(not reel_buttons.is_empty(),Time.get_ticks_msec()-round_view.started)
		if hooked and is_instance_valid(trip.game.get("sound")):trip.game.sound.play_effect("splash")

func locate() -> void:
	if not target:return
	if street.hud.route_allowed():street.set_destination(target)
	close()
	street.hud.show_map()
	street.hud.factor=4.
	street.hud.recenter(street.point(target)+Vector2(10,10))

func fishing_actions(panel:Control) -> void:
	if data.has("cast"):
		UI.primary(UI.button(panel,Rect2(30,665,254,46),"Reel in",cancel_cast))
		return
	if data.water and water() and (not data.shop or tab=="Fishing"):
		var has_rod:bool=data.equipped.has("rod")
		var cast:=UI.button(panel,Rect2(30,665,246,46),"Cast line" if has_rod else "Rod required",send.bind("cast"))
		UI.primary(cast)
		cast.disabled=not has_rod
		UI.text(panel,Rect2(290,662,520,50),"Hook on the dip. Hold to reel, release on runs." if has_rod else "Buy a rod at Tide & Timber on the map.",18,PAPER)
	elif data.shop:
		var amount:=0
		for row in data.basket.values():amount+=int(row.value)
		var sell:=UI.button(panel,Rect2(30,664,310,47),"Sell catch   +"+UI.money(amount),send.bind("sell",{"cents":amount}))
		UI.primary(sell)
		sell.disabled=amount==0
		UI.text(panel,Rect2(355,662,457,50),"New gear equips on purchase.",18,PAPER)
	else:UI.text(panel,Rect2(32,662,774,50),Bindings.hint("Find Tide & Timber on the map. Press E at a pier rail or riverbank to cast."),18,PAPER)

func treasure(panel:Control) -> void:
	UI.text(panel,Rect2(32,144,767,62),target.name+"    ·    "+target.address,25,GOLD,750)
	var note:=UI.text(panel,Rect2(32,226,741,137),Bindings.hint("Search both banks inside the marked circle for a wooden lid poking out of the dirt. Walk up and press E to dig. Anyone can claim the chest first."),23,PAPER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var hours:=maxi(0,ceili((float(data.map.expires)*.001-Time.get_unix_time_from_system())/3600.))
	UI.text(panel,Rect2(32,399,740,42),"Up to %d hours left   ·   Public treasure"%hours,20,SKY)
	UI.primary(UI.button(panel,Rect2(32,481,388,54),"Mark search area on map",locate))

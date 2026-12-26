extends "check-commute-street.gd"
## Headless street, real controls, deferred transport. Replay callbacks in
## arbitrary order without moving the mouse, waiting on a cast or using a save.
const Fishing=preload("res://scripts/fishing.gd")
const Travel=preload("res://scripts/travel.gd")
const Layout=preload("res://scripts/ui_layout.gd")
const SHOP:=Vector2(170,210)
const PIER:=Vector2(210,210)
const RAIL:=Vector2(228,220)
const CHEST:={"id":"first","x":232.55,"z":223.1}
const OTHER:={"id":"second","x":232.55,"z":216.9}
const CAST:={"token":"line-7","bite":2400,"window":700,"rod":106,"line":112,"stamina":250,"distance":138,"pulls":[[32,12],[53,84],[84,19],[105,91],[640,12]]}
const CATALOG:=[
	{"kind":"rod","id":"willow","name":"Willow creek rod","detail":"Light tackle for your first cast","cents":800},
	{"kind":"rod","id":"surf","name":"Drift surf rod","detail":"+45 ms on every strike","cents":4200},
	{"kind":"line","id":"braid","name":"Braided line","detail":"126 line strength, up from 112","cents":1800},
	{"kind":"bait","id":"worms","name":"Worms","detail":"10 casts","cents":125},
	{"kind":"bait","id":"shrimp","name":"River shrimp","detail":"10 casts","cents":270}]
const TRINKET:={"id":"gull","kind":"trinket","name":"Sea glass gull","grade":"rare","stat":"dexterity","value":10}

class PierApi:
	var requests:Array=[]
	func request_json(path:String,method:int,body:Dictionary,callback:Callable,quiet:bool) -> void:
		requests.append({"path":path,"method":method,"body":body.duplicate(true),"callback":callback,"quiet":quiet})

class Cues:
	var effects:Array=[]
	func play_effect(cue:String) -> void:effects.append(cue)

class Session:
	var api:=PierApi.new()
	var sound:=Cues.new()
	var bootstrap:={"character":{"id":"angler","cashCents":0},"inventory":{"cashCents":0},"content":{"roleEquipment":{
		"items":[{"id":"test-tool","name":"Test Tool","description":"Kitchen equipment","kind":"equipment","iconId":"role-equipment.server.server-click-pen"}]}}}

class PierStreet extends Offline:
	var captures:=0
	var releases:=0
	func capture() -> void:captures+=1
	func release() -> void:releases+=1

var trip:=Travel.new()
var session:=Session.new()
var view:=PierStreet.new()
var box:Fishing
var presence:StreetPlayers
var requests:Array=session.api.requests
var fixtures:Array=[]

func pier(index:int,p:Vector2) -> Dictionary:
	return {"kind":"fishing","id":"pier-"+str(index),"name":["Tide & Timber · Tackle","Heron Quay","Lantern Basin"][index],
		"address":"100 Dock Street","x":p.x,"z":p.y,"facing":-1,"pier":index,"lit":true,
		"mine":false,"accessible":true,"stories":1,"style":0,"area":"city"}

func state(changes:Dictionary={}) -> Dictionary:
	var data:={"catalog":CATALOG,"charms":[TRINKET],"owned":["willow"],"equipped":{"rod":"willow"},"bait":{},
		"version":4,"water":box.water(),"shop":box.shop(),"cashCents":3200,"basket":{},"result":{}}
	return data.merged(changes,true)

func take(action:String) -> Dictionary:
	check(not requests.is_empty(),"Missing "+action)
	if not requests:return {"callback":Callable(),"body":{}}
	var request:Dictionary=requests.pop_front()
	var body:Dictionary=request.body
	check(request.method==HTTPClient.METHOD_POST and request.quiet,"Quiet POST for "+action)
	check(body.action==action,"Expected "+action+" got "+str(body))
	if action in ["presence","places"]:check(request.path=="/v1/commute","Street endpoints")
	else:
		check(request.path=="/v1/fishing" and body.regionId==trip.region,"Fishing uses active region")
		check(body.version==box.data.get("version",0),"Version on "+action)
	return request

func deliver(request:Dictionary,data:Dictionary,ok:=true) -> void:
	# Match request_json's decoded types, including JSON floats.
	if request.callback.is_valid():request.callback.call(ok,JSON.parse_string(JSON.stringify(data)),200 if ok else 409)

func reply(action:String,changes:Dictionary={}) -> void:
	deliver(take(action),state(changes))

func inventory() -> void:
	var character:Dictionary=trip.game.bootstrap.character
	character.appearance={"creator":{"top":2}}
	character.styleShop={
		"catalog":[{"id":"top-2","kind":"clothes","field":"top","value":2,"label":"Linen shirt","effect":"+0.4 Charisma"},
			{"id":"canvas-belt","kind":"accessory","slot":"belt","worn":true,"label":"Canvas belt"},
			{"id":"puzzle-book","kind":"accessory","w":1,"h":2,"label":"Pocket book"}],
		"owned":["top-2","canvas-belt","puzzle-book"],"equipped":["canvas-belt","puzzle-book"],"carried":[{"itemId":"puzzle-book","x":1,"y":0}]
	}
	key(KEY_I)
	check(requests.size()==1 and requests[0].method==HTTPClient.METHOD_GET and requests[0].path=="/v1/character/inventory?gear=1","One private read when opening inventory")
	if not requests:return
	deliver(requests.pop_front(),{"cashCents":3200,"ownedItems":[{"itemId":"test-tool","quantity":2}]})
	var tiles=box.items.rows
	check(box.tab=="Items" and tiles["test-tool"].tooltip_text.contains("Test Tool") and has_text("×2"),"Inventory lists work gear before opening Fishing")
	check(tiles["top-2"].tooltip_text.contains("Worn") and tiles["canvas-belt"].tooltip_text.contains("Equipped") and tiles["puzzle-book"].tooltip_text.contains("Carried"),"Outfit, accessories and bag items reflect their actual slots")
	tiles["top-2"].pressed.emit()
	check(has_text("+0.4 Charisma") and not box.items.action.visible and box.items.hint.text.contains("wardrobe"),"Clothes are inspectable but only changed at a wardrobe")
	click("Fishing")

func find_button(prefix:String) -> Button:
	for button:Button in box.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and button.text.begins_with(prefix):return button
	return null

func click(prefix:String) -> void:
	var button:=find_button(prefix)
	check(button!=null and not button.disabled,"Enabled "+prefix)
	if button and not button.disabled:button.pressed.emit()

func has_text(fragment:String) -> bool:
	for label:Label in box.find_children("*","Label",true,false):
		if label.is_visible_in_tree() and label.text.contains(fragment):return true
	return false

func key(code:Key) -> void:
	var event:=InputEventKey.new()
	event.pressed=true
	event.keycode=code
	root.push_input(event,true)
	event=event.duplicate()
	event.pressed=false
	root.push_input(event,true)

func visit(p:Vector2) -> void:
	view.focused=true
	view.position_2d=p
	# Most scenarios start after the existing walking report has settled.
	presence.last_point=p
	presence.last_report=Time.get_ticks_msec()*.001
	presence.last_on_foot=true
	view.nearest()
	view.update_camera()
	view.hud.interval=0.
	view.hud.refresh(1.)

func route() -> void:
	check(box.piers.size()==3,"Pier directory")
	trip.choose_destination()
	deliver(take("places"),{"regionId":trip.region,"places":view.places})
	check(trip.choice.buttons.has("fishing"),"Fishing appears in the trip directory")
	trip.choice.buttons.fishing.pressed.emit()
	check(trip.choice.buttons.size()==4,"Three pier destinations and back")
	trip.choice.buttons["pier-1"].pressed.emit()
	trip.choice.buttons.manual.pressed.emit()
	check(not view.choosing and view.destination.id=="pier-1","Set a real pier route")
	for destination in fixtures:
		var center:=Street.point(destination)+Vector2(10.,10.)
		check(view.roads.at(Fishing.block_at(center))=="W","Quay overrides ordinary lots")
		check(not view.walkable(center),"Cannot walk on the water")
		check(view.walkable(center+Vector2(8.,0.)),"Reachable east bank")
	visit(PIER+Vector2(10,10))
	check(not box.water(),"No casting from inside water")
	visit(PIER+Vector2(19.3,10))
	check(not box.water(),"No casting beyond the railing")
	visit(PIER+Vector2(18.95,24.45))
	check(not box.water(),"Corner uses radial reach")
	visit(RAIL)
	check(box.water() and view.hud.action.text.contains("Fish"),"On-foot waterside prompt")
	check(view.nearby.is_empty(),"Pier never opens as a restaurant")
	view.arrive()
	check(view.free_roam and not view.destination and view.hud.toast.contains("fish"),"GPS hands back control at a pier")
	visit(Street.door(fixtures[0]))
	view.set_destination(fixtures[0])
	view.arrive()
	check(view.hud.toast.contains("shop") and view.walkable(view.position_2d),"Shop route ends on land")
	check(box.shop() and box.prompt().contains("Tide"),"Shop entrance")
	view.driving=true
	key(KEY_I)
	view.driving=false
	view.frozen=true
	box.open_box()
	view.frozen=false
	check(not requests and not box.visible,"No fishing in a vehicle or during a transition")

func fishing_range() -> void:
	var center:=PIER+Vector2(10,10)
	for side:float in [-1.,1.]:
		for offset:Vector2 in [Vector2(side*8.02,0),Vector2(0,side*14.11),Vector2(side*7.7,13.75)]:
			visit(center+offset)
			check(box.water() and box.prompt()=="Fish at the railing","Within one metre of the physical rail at "+str(offset))
		for offset:Vector2 in [Vector2(side*8.04,0),Vector2(0,side*14.13),Vector2(side*7.9,13.85)]:
			visit(center+offset)
			check(not box.water() and not box.prompt() and not view.hud.action.text.contains("Fish"),"No long-range or diagonal reach at "+str(offset))
	# The atlas includes a river under the road just north of this bridge.
	# Only its outer sidewalk is close enough. Check the no-survey fallback
	# too, since protected quays still have physical rails in legacy streets.
	visit(Vector2(220,241.45))
	check(not box.water() and not box.prompt(),"Water hidden under a bridge lane has no prompt")
	visit(Vector2(220,245.2))
	check(not box.water(),"No casting back from the edge of a bridge")
	visit(Vector2(220,245.67))
	check(box.water() and box.prompt()=="Fish from the bank","Exposed water off the side of the bridge")
	var banks:=view.roads.banks
	view.roads.banks=PackedByteArray()
	visit(RAIL)
	check(box.water() and box.prompt()=="Fish at the railing","Legacy street rail remains usable")
	visit(RAIL+Vector2(.5,0))
	check(not box.water(),"Legacy street rail uses the shorter reach")
	view.roads.banks=banks
	visit(Vector2(934.55,60))
	check(not box.water(),"Outside natural bank reach")
	visit(Vector2(932.75,60))
	check(view.roads.water(view.position_2d) and not box.water(),"Cannot cast standing in open water")
	visit(Vector2(933.85,60))
	check(box.water() and box.prompt()=="Fish from the bank","Surveyed bank has its own prompt")
	key(KEY_E)
	reply("view")
	click("Cast line")
	reply("cast",{"cast":CAST,"version":5})
	check(box.round_view!=null and Street.forward(view.yaw).dot(Vector2.LEFT)>.999,"Face exposed water on the bank, even when the block centre is inland")
	key(KEY_ESCAPE)
	reply("cancel",{"version":6})
	key(KEY_ESCAPE)
	visit(RAIL)

func parked_at_pier() -> void:
	# Already here. A GPS selection should get the rider out by the shop,
	# without trying to transfer into a building or closing this trip.
	view.parking={"kind":"street","x":170.,"z":203.,"yaw":PI*.5}
	view.position_2d=Street.point(view.parking)
	view.bicycle=true
	view.driving=true
	check(view.parked_address()=="pier-0","Parked beside the tackle shop")
	trip.choose_destination()
	deliver(take("places"),{"regionId":trip.region,"places":view.places})
	trip.choice.buttons.fishing.pressed.emit()
	view.enter.disconnect(trip.arrive)
	var entered:=func(place):events.append(place.id)
	view.enter.connect(entered)
	trip.choice.buttons["pier-0"].pressed.emit()
	check(not events and not view.driving and not view.frozen and not view.choosing,"Exit at a parked pier remains outdoors")
	view.enter.disconnect(entered)
	view.enter.connect(trip.arrive)
	view.frozen=false
	view.bicycle=false
	view.parking={}

func shop() -> void:
	var before:=view.releases
	presence.last_point=RAIL
	key(KEY_E)
	var position_update:=take("presence")
	check(not requests and box.busy and Street.point(position_update.body)==view.position_2d,"Reaching the counter before the next broadcast resyncs first")
	deliver(position_update,{"players":[]})
	check(box.visible and not view.hud.visible and view.releases>before,"E opens the counter and releases street input")
	check(box.tab=="Shop" and box.busy,"Shop context")
	click("Refresh")
	check(requests.size()==1,"Concurrent requests suppressed")
	reply("view",{"owned":[],"equipped":{},"cashCents":4000,"bait":{"shrimp":250}})
	check(has_text("Willow creek rod") and not has_text("Sea glass gull"),"Catalog excludes treasure")
	check(not find_button("Buy   $42") and has_text("Full"),"Unaffordable tackle and capped bait unavailable")
	var sell:=find_button("Sell catch")
	check(sell!=null and sell.disabled,"Empty basket disables sale")
	click("Buy   $8")
	click("Buy   $8")
	var buy:=take("buy")
	check(buy.body.get("item")=="willow" and buy.body.get("cents")==800 and not requests,"One purchase at quoted price")
	deliver(buy,state({"version":5,"result":{"message":"Equipped Willow creek rod"}}))
	check(has_text("Owned") and box.info.text.contains("Equipped"),"Owned rod and purchase feedback")
	check(trip.game.bootstrap.character.cashCents==3200 and trip.game.bootstrap.inventory.cashCents==3200,"Confirmed wallet refresh")
	click("Buy   $1.25")
	var bait:=take("buy")
	check(bait.body.get("item")=="worms","Bait purchase")
	deliver(bait,state({"version":6,"cashCents":3075,"bait":{"worms":10},"equipped":{"rod":"willow","bait":"worms"}}))
	click("Fishing")
	check(has_text("Worms   × 10") and not has_text("Drift surf"),"Tackle only lists owned items")
	click("Unequip")
	var equip:=take("equip")
	check(equip.body.get("item")=="willow","Toggle selected rod")
	deliver(equip,state({"version":7,"equipped":{}}))
	click("Equip")
	reply("equip",{"version":8})
	click("Catch")
	check(has_text("No fish yet"),"Empty catch page")
	click("Close")
	visit(RAIL)
	key(KEY_E)
	reply("view",{"owned":[],"equipped":{}})
	var locked:=find_button("Rod required")
	check(locked!=null and locked.disabled,"A rod is required at the rail")
	key(KEY_ESCAPE)
	check(not box.visible and view.hud.visible,"Escape returns to street")

func header_check() -> void:
	# A single doorway can offer both the threshold and the newspaper.
	var hud:=view.hud
	var bar:=hud.bar
	visit(Street.door(home))
	view.nearby=home
	view.nearby_door=Vector2i(1,1)
	view.reading_distance=false
	hud.timer=0.
	hud.refresh(1.)
	await process_frame
	check(hud.action.text.contains("Enter home") and hud.action.text.contains("paper") and hud.action.get_visible_line_count()>=2,"Doorway and paper fit without clipping")
	check(bar.inventory_button.is_visible_in_tree() and bar.character_button.is_visible_in_tree(),"Shared street actions on foot")
	await shot("street-header")
	key(KEY_TAB)
	await process_frame
	check(hud.menu_open and hud.hint.visible,"Tab releases the street cursor and shows shortcuts")
	await shot("street-commands")
	bar.inventory_button.pressed.emit()
	check(not hud.menu_open and box.visible and requests.size()==1,"Header opens the same inventory as I")
	if not requests:return
	deliver(requests.pop_front(),{"cashCents":3200,"ownedItems":[{"itemId":"test-tool","quantity":1}]})
	click("Fishing")
	reply("view",{"bait":{"worms":12,"shrimp":4},"owned":["willow","braid","gull"]})
	await shot("inventory-fishing")
	Layout.restore({"zoom":150,"panels":{"inventory":{"scale":150,"center":[.1,.9]},"header":{"scale":150,"center":[.5,.5]}}})
	call_group("ui_scale_views","refresh_ui_scale")
	await process_frame
	check(Rect2(-1,-1,1602,902).encloses(box.inventory_panel.get_global_rect()),"Inventory remains fully on screen")
	key(KEY_I)
	key(KEY_TAB)
	await process_frame
	check(not box.visible and hud.menu_open,"I dismisses, Tab reopens cursor")
	check(Rect2(-1,-1,1602,902).encloses(bar.get_global_rect()) and bar.position.y>300 and bar.toggle.get_global_rect().end.x<=1601,"Repositioned, enlarged header fits")
	key(KEY_ESCAPE)
	check(not hud.menu_open and not view.frozen,"Escape returns street control")
	Layout.restore({})
	call_group("ui_scale_views","refresh_ui_scale")
	await process_frame
	check(bar.position==Vector2.ZERO and bar.scale==Vector2.ONE,"Header reset")

func waterfront() -> void:
	var old_pos:=view.position_2d
	var old_yaw:=view.yaw
	var center:=PIER+Vector2(10.,10.)
	var block:Street.Block=view.batches[Fishing.block_at(center)]
	view.hud.refresh(5.) # Let the destination advice expire.
	check(block.seats.size()==4,"Two seats per public quay bench")
	for seat in block.seats:
		var place:=Vector2(seat.x,seat.y)
		var approach:=place+Vector2(seat.z*1.15,0.)
		view.yaw=seat.z*PI*.5
		visit(approach)
		check(view.bench_target==seat and view.hud.action.text.contains("Sit"),"Target %s from the front, saw %s"%[seat,view.hud.action.text])
		key(KEY_E)
		check(view.seated==seat and not view.can_board() and view.lens.position.y<1.25,"Sit at bench height")
		check(view.bench_at(view.position_2d)==seat and not view.walkable(place),"Seated pose is recoverable from normal street presence")
		if seat.z>0.:
			key(KEY_E)
			check(view.position_2d==approach,"E returns to the point of approach")
		else:
			Input.action_press("move_up")
			view._process(.016)
			Input.action_release("move_up")
		check(not view.seated and view.walkable(view.position_2d),"Stand on clear ground")
		view.yaw=-seat.z*PI*.5
		visit(place-Vector2(seat.z*1.15,0.))
		check(not view.bench_target,"Cannot sit through a backrest")
	check(not requests,"Bench interaction does not require extra network calls")
	view.yaw=old_yaw
	visit(old_pos)
	var curve:=Curve2D.new()
	curve.add_point(center+Vector2(10.,-5.))
	curve.add_point(center+Vector2(10.,5.))
	var walker:={"node":Node3D.new(),"itinerary":curve,"speed":1.5,"progress":8.99,"lateral":0.,
		"point":curve.sample_baked(8.99),"dir":Vector2.DOWN,"crossings":[4.],"junctions":[]}
	for i in 240:
		var before:Vector2=walker.point
		walker.speed=1.5
		view.activity.follow(walker,true,.05)
		check(walker.node.visible and before.distance_to(walker.point)<.17,"Walker disappears or jumps at the water")
		if i==0:check(walker.returning and walker.junctions==[6.],"Turn back on the same sidewalk with signals reversed")
	walker.node.free()

func run() -> void:
	if not configure_benchmark():return
	var data:=fixture(14.)
	data.vehicle=""
	cafe.roleId=""
	cafe.serving=true
	cafe.isNpc=true
	fixtures=[pier(0,SHOP),pier(1,PIER),pier(2,Vector2(170,130))]
	data.places.append_array(fixtures)
	root.add_child(trip)
	trip.size=Vector2(1600.,900.)
	trip.region=data.regionId
	trip.game=session
	trip.add_child(view)
	view.setup(data)
	view.build_more(100)
	view.set_process(false)
	trip.attach(view)
	view.has_phone=true
	box=view.angling
	presence=trip.players
	presence.set_process(false)
	await process_frame
	await header_check()
	route()
	fishing_range()
	waterfront()
	parked_at_pier()
	visit(Street.door(fixtures[0]))
	shop()
	await process_frame
	catch_fish()
	await process_frame
	warnings()
	await process_frame
	sell()
	await process_frame
	await treasures()
	await process_frame
	interruptions()
	await process_frame
	await cleanup()
	trip.free()
	await process_frame
	print("Fishing checks ",errors)
	quit(1 if errors else 0)

func cast_line():
	visit(RAIL)
	view.yaw=.92
	view.pitch=.18
	view.update_camera()
	key(KEY_E)
	reply("view")
	click("Cast line")
	check(requests.size()==1 and not box.round_view,"Local cast waits for approval")
	reply("cast",{"cast":CAST,"version":5})
	var line:=box.round_view
	check(line!=null and not box.busy,"A server challenge starts the float")
	if not line:return null
	line.set_process(false)
	check(is_equal_approx(view.pitch,-.31) and Street.forward(view.yaw).dot(Vector2.LEFT)>.999,"Aim camera at the water")
	return line

func catch_fish() -> void:
	var line=cast_line()
	if not line:return
	line.started=Time.get_ticks_msec()-CAST.bite-100
	key(KEY_SPACE)
	check(line.hook_ms>=CAST.bite and line.changes==[0],"One Space click sets the hook and releases the reel")
	var mouse:=InputEventMouseButton.new()
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.position=Vector2(803,498)
	mouse.pressed=true
	root.push_input(mouse,true)
	check(line.held and not line.changes and trip.game.sound.effects==["splash"],"A mouse hold starts reeling without striking twice")
	var loads:={34:78,56:46,85:81,108:51}
	for t in loads:
		line.tick(line.hook_ms+t*50)
		check(line.tension==loads[t],"Tension matches the server replay at "+str(t))
		line.reel(not line.held,line.elapsed)
		check(not requests,"A run or release must not make a network request")
	line.tick(line.hook_ms+131*50)
	line.tick(line.hook_ms+150*50)
	check(line.submitted and not line.stamina and not line.distance and requests.size()==1,"One finish after tiring and landing")
	var submitted:=take("finish")
	var payload:Dictionary=submitted.body
	check(payload.token==CAST.token and payload.frames==131 and payload.changes==[34,56,85,108],"Send only the live token, hook time and hold transitions")
	check(not payload.has("grams") and not payload.has("value") and not payload.has("hits"),"No client-declared rewards")
	var loot:={"name":"Yellow perch","grams":750,"size":620,"rarity":"common","value":29,"record":true,"level":2,"map":true}
	var chart:={"pier":1,"expires":roundi(Time.get_unix_time_from_system()*1000.)+48*3600000}
	deliver(submitted,state({"version":6,"map":chart,"result":loot}))
	check(box.has_node("CatchReveal") and trip.game.sound.effects==["splash","fish_caught"],"Only an awarded catch shows the model and plays the fanfare")
	var trophy=box.get_node("CatchReveal")
	check(trophy.specimen.mesh.get_surface_count()==1 and has_text("Yellow perch"),"Catch portrait and label are present")
	var silhouettes:={}
	for kind:String in Fishing.Trophy.SPECIES:
		var mesh:ArrayMesh=trophy.model(kind)
		var bounds:=mesh.get_aabb()
		check(bounds.size.x>1. and bounds.size.z>.08 and bounds.size.y<.47,kind+" 3D portrait bounds")
		silhouettes[bounds]=true
	check(silhouettes.size()==8,"Fish types have unique profiles")
	check(box.tab=="Map" and box.target==fixtures[1] and has_text("Heron Quay"),"Treasure points at the correct public pier")
	check(box.info.text.contains("0.75 kg") and box.info.text.contains("Personal best") and box.info.text.contains("level 2"),"Catch record and progression")
	click("Mark search area")
	deliver(take("places"),{"regionId":trip.region,"places":view.places,"treasureMap":chart})
	check(box.target==fixtures[1],"GPS keeps unclaimed marker")
	check(not box.visible and view.hud.visible and view.hud.map_open,"Mark opens street map")
	check(view.destination==fixtures[1] and view.hud.map_center.is_equal_approx(PIER+Vector2(10,10)),"Map frames the search area")
	check(is_equal_approx(view.yaw,.92) and is_equal_approx(view.pitch,.18),"Leaving tackle restores camera")
	key(KEY_M)
	check(not view.hud.map_open,"Return from map")
	trip.refresh_places()
	deliver(take("places"),{"regionId":trip.region,"places":view.places})
	check(not box.target,"GPS removes a marker claimed by another player")
	view.set_destination({})

func warnings() -> void:
	# Same deterministic challenge as tests/fishing.test.mjs. Test a
	# mistaken hold and a dropped reel both with and without recovery.
	for tight in [true,false]:
		for save in [true,false]:
			var line=cast_line()
			if not line:return
			line.reel(true,CAST.bite)
			if not tight:line.reel(false,CAST.bite)
			var edge:=42 if tight else 5
			line.tick(CAST.bite+edge*50)
			check(line.tension==(line.limit if tight else 25),"Enter red at the start of the warning zone")
			check(line.guidance().contains("Release" if tight else "Hold"),"Show the corrective input")
			for i in range(1,25):
				line.tick(CAST.bite+(edge+i)*50)
				check(not requests and not line.submitted and line.tension==(line.limit+i if tight else 25-i),"Wrong input advances gradually through red")
			var end:=edge+25
			var changes:=[] if tight else [0]
			if save:
				for frame in ([66,75,85,108] if tight else [29,45,56,85,108]):
					line.reel(not line.held,CAST.bite+frame*50)
					changes.append(frame)
					if frame==edge+24:
						line.tick(CAST.bite+(frame+1)*50)
						check(not line.submitted and (line.tension<line.limit+24 if tight else line.tension>1),"Last safe correction immediately reverses the marker")
				end=137 if tight else 169
			line.tick(CAST.bite+end*50)
			check(line.submitted and requests.size()==1,"One settlement per fight")
			var result:=take("finish")
			check(result.body.frames==end and result.body.changes==changes,"Warning and recovery input matches server replay")
			if save:check(not line.distance and not line.stamina,"Recovered fish actually lands")
			deliver(result,state({"version":6,"result":{} if save else {"escaped":true,"reason":"rod" if tight else "slack"}}))
			if not save:check(box.info.text.contains("Release" if tight else "Hold"),"Loss explains the correction")
			key(KEY_ESCAPE)

func sell() -> void:
	visit(Street.door(fixtures[0]))
	key(KEY_E)
	var basket:={"Yellow perch":{"count":2,"largest":750,"value":53},"Brook trout":{"count":1,"largest":1060,"value":50}}
	reply("view",{"version":6,"basket":basket})
	click("Catch")
	check(has_text("Yellow perch") and has_text("0.75 kg") and has_text("2 in basket"),"Species record in basket")
	click("Sell catch")
	var offer:=take("sell")
	check(offer.body.get("cents")==103,"Quote totals the basket once")
	deliver(offer,state({"version":7,"cashCents":3303,"result":{"cash":103}}))
	check(box.info.text.contains("$1.03") and trip.game.bootstrap.inventory.cashCents==3303,"Confirmed sale and wallet")
	key(KEY_ESCAPE)
	# The shop range overlaps the western railing.
	visit(SHOP+Vector2(2.15,2.))
	check(view.walkable(view.position_2d) and box.shop() and box.water(),"Shop and rail are both reachable from the side walk")
	key(KEY_E)
	reply("view",{"basket":basket})
	check(box.tab=="Shop" and find_button("Sell catch")!=null,"Counter can sell even near water")
	click("Fishing")
	check(find_button("Cast line")!=null,"Tackle can cast even near the shop")
	key(KEY_ESCAPE)

func sightings(rows:Array) -> void:
	presence.report()
	var report:=take("presence")
	check(report.body.get("quay",false) and report.body.mode=="foot","Only request treasure on approach")
	deliver(report,{"players":[],"chests":rows})

func treasures() -> void:
	visit(Street.point(CHEST)+Vector2(2.16,0))
	sightings([CHEST,OTHER])
	var chest=box.chests.get(CHEST.id)
	check(is_instance_valid(chest) and chest.get_parent()==view.district and not chest.is_processing(),"Streamed static chest")
	check(box.chest_at().is_empty(),"Out of dig range")
	sightings([CHEST,OTHER])
	check(chest==box.chests.get(CHEST.id),"Unchanged report reuses the mound")
	visit(Street.point(CHEST)+Vector2(1.,0))
	check(box.prompt().contains("Dig") and view.hud.action.text.contains("Dig"),"Press E near a chest")
	key(KEY_E)
	check(requests.size()==1,"Opening a chest first reads current tackle")
	reply("view",{"version":8})
	var dig:=take("dig")
	check(dig.body.get("chest")==CHEST.id and dig.body.get("version")==8,"Dig the selected chest at the current version")
	var reward:={"chest":CHEST.id,"cash":12945,"item":"Sea glass gull","grade":"rare","quantity":20,"bait":"Worms"}
	deliver(dig,state({"cashCents":16248,"version":9,"result":reward,"owned":["gull","willow"],"bait":{"worms":20}}))
	check(not box.chests.has(CHEST.id) and box.chests.has(OTHER.id),"Dig removes only the opened mound")
	check(not box.target and not find_button("Map") and box.info.text.contains("20 Worms") and has_text("Sea glass gull"),"Map clears and reward is equipable")
	check(has_text("+10 dexterity") and trip.game.bootstrap.character.cashCents==16248,"Charm effect and confirmed money")
	for b:Button in box.find_children("*","Button",true,false):
		if not b.is_visible_in_tree() or b.text!="Equip":continue
		if b.get_parent().find_children("*","Label",false,false).any(func(child):return child.text=="Sea glass gull"):
			b.pressed.emit()
			break
	var equip:=take("equip")
	check(equip.body.get("item")=="gull","Equip the treasure charm")
	deliver(equip,state({"version":10,"owned":["gull","willow"],"equipped":{"rod":"willow","trinket":"gull"}}))
	key(KEY_ESCAPE)
	await process_frame
	check(not is_instance_valid(chest),"Old mound released")
	visit(Street.point(OTHER))
	sightings([OTHER])
	key(KEY_E)
	reply("view")
	deliver(take("dig"),{"error":{"message":"That chest was claimed."}},false)
	check(box.info.text.contains("claimed") and find_button("Refresh")!=null,"Concurrent dig surfaces server refusal")
	click("Refresh")
	reply("view")
	check(not requests,"Refresh does not auto-dig twice")
	key(KEY_ESCAPE)
	presence.report()
	var late:=take("presence")
	visit(Vector2(123,123))
	deliver(late,{"players":[],"chests":[CHEST]})
	check(not box.chests,"Late report cannot repopulate a distant pier")
	presence.report()
	var out:=take("presence")
	check(not out.body.get("quay",false) and not box.chests,"No treasure subscriptions off the quay")
	deliver(out,{"players":[]})

func interruptions() -> void:
	visit(Vector2(123,123))
	presence.last_on_foot=false
	key(KEY_T)
	check(not box.visible and not requests,"No separate Tackle shortcut")
	inventory()
	var step:=take("presence")
	key(KEY_ESCAPE)
	deliver(step,{"players":[]})
	check(not requests and not box.visible,"Closing during position confirmation cancels opening")
	inventory()
	var stale:=take("view")
	check(box.tab=="Fishing","Inventory opens fishing on foot away from a pier")
	key(KEY_ESCAPE)
	inventory()
	reply("view",{"version":11,"cashCents":1358})
	deliver(stale,state({"version":2,"cashCents":2}))
	check(box.data.version==11 and trip.game.bootstrap.inventory.cashCents==1358,"Late reply cannot overwrite a newer box or wallet")
	key(KEY_ESCAPE)
	inventory()
	reply("view",{"cast":CAST})
	check(find_button("Reel in")!=null and not box.round_view and box.info.text.contains("previous"),"Interrupted cast offers recovery")
	click("Reel in")
	check(take("cancel").body.get("token")==CAST.token,"Recover only the matching line")
	key(KEY_ESCAPE)
	var line=cast_line()
	if not line:return
	var attempted:=view.position_2d
	view._process(.016)
	key(KEY_M)
	check(view.position_2d==attempted and not view.hud.map_open,"Street controls are suspended while fishing")
	line.started=Time.get_ticks_msec()-100
	key(KEY_SPACE)
	check(line.submitted and line.hook_ms<CAST.bite,"Reeling prematurely scares the fish")
	var prior:int=trip.game.sound.effects.size()
	reply("finish",{"result":{"escaped":true,"reason":"early"}})
	check(box.info.text.contains("early") and trip.game.sound.effects.size()==prior,"Escapes never play the success cue")
	key(KEY_ESCAPE)
	line=cast_line()
	if not line:return
	line.tick(CAST.bite+CAST.window+1)
	var missed:=take("finish")
	check(missed.body.hookMs==-1 and not missed.body.frames,"No bite response settles once")
	deliver(missed,state({"result":{"escaped":true,"reason":"miss"}}))
	key(KEY_ESCAPE)
	line=cast_line()
	if not line:return
	line.started=Time.get_ticks_msec()-CAST.bite-100
	var down:=InputEventKey.new()
	down.pressed=true
	down.keycode=KEY_SPACE
	root.push_input(down,true)
	check(line.held and box.reel_buttons,"Hold Space to reel")
	box.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not line.held and not box.reel_buttons and not requests,"Losing focus releases a held reel")
	key(KEY_ESCAPE)
	var cancel:=take("cancel")
	check(cancel.body.get("token")==CAST.token and box.busy and not line.is_processing(),"Esc reels in without leaving the box")
	deliver(cancel,state({"version":6}))
	check(box.visible and not box.round_view and box.info.text.contains("reeled"),"Cancel settles before a new cast")
	var captures:=view.captures
	key(KEY_ESCAPE)
	check(view.captures>captures and view.hud.visible and not box.visible,"Camera and input ownership restored")
	line=cast_line()
	if not line:return
	box.close()
	var after:=take("cancel")
	var cash:int=trip.game.bootstrap.character.cashCents
	deliver(after,state({"cashCents":1}))
	check(not box.visible and not box.busy and trip.game.bootstrap.character.cashCents==cash,"Late cancellation after exit is inert")

func cleanup() -> void:
	visit(Street.point(CHEST))
	sightings([CHEST])
	var mound=box.chests.get(CHEST.id)
	inventory()
	var pending:=take("view")
	box.free()
	await process_frame
	check(not is_instance_valid(mound) and view.angling==null,"Leaving releases mounds and detaches the street")
	check(not pending.callback.is_valid(),"Pending response cannot target a destroyed overlay")
	presence.free()
	var goodbye:=take("presence")
	check(goodbye.body.get("leave",false) and not requests,"Leaving stops presence")

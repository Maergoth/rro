extends SceneTree

const Batches=preload("res://scripts/side_batches.gd")
const Activity=preload("res://scripts/activity_round.gd")
const Stove=preload("res://scripts/stove_controls.gd")
const World=preload("res://scripts/world_grill.gd")
var sent:=[]
var snapshot:={"version":1,"serverTime":56000,"kitchen":{
	"appliances":[{"id":"range","count":6}],"burners":[],"sidePans":[],
	"sideStores":[{"id":"well","capacity":8,"used":0,"wells":4}],
	"sideOrders":[{"sideId":"mash","label":"Mashed potatoes","needed":2,"hot":true,"cooking":0,"ready":0},
		{"sideId":"slaw","label":"Creamy coleslaw","needed":1,"hot":false,"cooking":0,"ready":0,
		"prep":{"turns":3,"ingredients":[{"label":"Cabbage","grams":80,"shape":"shred","color":"b6d685"},
			{"label":"Carrot","grams":25,"shape":"shred","color":"ff922d"},
			{"label":"Cream","grams":20,"shape":"dressing","color":"fff4ce"}]}}],
	"heldMains":[{"name":"Sirloin","table":"T3","score":87}]}}

func _initialize() -> void:
	run.call_deferred()

func rail(kind:String,appliance:String,worker:="") -> Panel:
	var panel:=Batches.new()
	panel.worker=worker
	panel.size=Vector2(248,798) if kind=="start" else Vector2(380,700)
	root.add_child(panel)
	panel.setup(kind,appliance)
	panel.requested.connect(func(p):sent.append(p))
	panel.refresh(snapshot)
	return panel

func press_at(p:Vector2,down:bool) -> void:
	var button:=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_LEFT
	button.pressed=down
	button.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	button.position=p
	root.push_input(button,true)

func mix_cold(prep) -> void:
	prep.position=Vector2(360,65)
	await process_frame
	prep.choices[0].pressed.emit()
	assert(sent.is_empty() and prep.bowl.send.disabled)
	prep.bowl.cancelled.emit()
	assert(sent.is_empty() and prep.bowl==null and prep.choices.size()==4)
	prep.choices[1].pressed.emit()
	var bowl=prep.bowl
	await process_frame
	assert(bowl.target==4 and bowl.goals==[160,50,40])
	for i in 3:
		var at:Vector2=bowl.choices[i].get_global_rect().get_center()
		press_at(at,true)
		assert(bowl.held==i)
		for j in 250:
			bowl._process(.01)
			if roundi(bowl.amounts[i])>=bowl.goals[i]:break
		press_at(at,false)
		assert(bowl.held==-1 and bowl.send.disabled)
		snapshot.version+=1
		prep.refresh(snapshot.duplicate(true))
		assert(prep.bowl==bowl and sent.is_empty())
	var center:Vector2=bowl.global_position+bowl.CENTER
	press_at(center+Vector2.RIGHT*103.,true)
	for step in 97:
		var move:=InputEventMouseMotion.new()
		move.position=center+Vector2.from_angle(step*TAU/24.)*103.
		move.button_mask=MOUSE_BUTTON_MASK_LEFT
		root.push_input(move,true)
	press_at(center+Vector2.RIGHT*103.,false)
	assert(not bowl.send.disabled and is_equal_approx(bowl.turns,4.) and sent.is_empty())
	await process_frame
	bowl.send.pressed.emit()
	assert(sent.size()==1 and prep.bowl==null and prep.size==Vector2(380,700))
	var payload:Dictionary=sent.pop_front()
	assert(payload.sideId=="slaw" and payload.count==2 and payload.action=="prep")
	assert(payload.grams==[160,50,40] and is_equal_approx(payload.turns,4.))

func capture_prep() -> void:
	# Capture at logical resolution even on a small or scaled test desktop.
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(860,540)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	snapshot.kitchen.sideOrders=[{"sideId":"caesar-side","label":"Side Caesar","needed":1,"hot":false,"cooking":0,"ready":0,
		"prep":{"turns":3,"ingredients":[{"label":"Romaine","grams":75,"shape":"leaf","color":"80bd49"},
			{"label":"Croutons","grams":18,"shape":"dice","color":"da973b"},
			{"label":"Parmesan","grams":12,"shape":"shred","color":"ffeab1"},
			{"label":"Caesar","grams":20,"shape":"dressing","color":"f6d399"}]}}]
	var prep:=rail("prep","")
	prep.reparent(viewport,false)
	prep.position=(Vector2(viewport.size)-prep.size)*.5
	prep.choices[0].pressed.emit()
	var bowl=prep.bowl
	bowl.amounts.assign([73.,18.,13.,20.])
	bowl.turns=1.65
	bowl.rotation_offset=TAU*bowl.turns
	bowl.dragging=true
	bowl.cursor=Vector2(76,34)
	bowl.send.disabled=false
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var path:=ProjectSettings.globalize_path("res://").path_join("../../run/models/cold-prep.png").simplify_path()
	print("Cold prep preview ",path)
	quit(viewport.get_texture().get_image().save_png(path))

func run() -> void:
	create_timer(9.).timeout.connect(quit.bind(1))
	if "--render" in OS.get_cmdline_user_args():
		await capture_prep()
		return
	var line:Dictionary=snapshot.kitchen
	var hot:=rail("start","range")
	hot.refresh(snapshot,false,1) # Keep a portion in the chef's selected pan.
	assert(hot.choices.size()==4)
	hot.choices[3].pressed.emit()
	assert(sent.pop_front()=={"action":"start","sideId":"mash","count":4,"applianceId":"range","position":2})
	snapshot.version+=1
	var pan:={"id":"sideA","state":"cooking","sideId":"mash","label":"Mashed potatoes","position":2,
		"amount":4,"remaining":4,"hot":true,"applianceId":"range","storageId":"","readyAt":58000,"quality":100}
	line.sidePans=[pan]
	line.burners=[{"taskId":"sideA","sideId":"mash","label":"Mashed potatoes","applianceId":"range",
		"position":2,"workerName":"Alex","workerId":"a","attended":false}]
	var model:=Node3D.new()
	root.add_child(model)
	model.set_meta("model_key","F008")
	var view:={"map_hash":1,"placed":{"range":model}}
	var world:=World.new()
	world.sync(view,snapshot)
	assert(world.live.sideA.food.mesh==world._side_pan("mash",4))
	var stove:=Stove.new()
	root.add_child(stove)
	stove.setup({"kind":"sear","seed":0,"variant":0},0)
	stove.room=model
	stove.live_grill=true
	stove.appliance_id="range"
	stove.side_selected.connect(func(id):sent.append(id))
	stove.sync_grill(line,[],"self","",{})
	stove.select_food(1)
	assert(sent.pop_front()=="sideA")
	hot.refresh(snapshot)
	var finish:Button=hot.choices[0]
	assert(finish.disabled and finish.text=="2s")
	snapshot.serverTime=58000
	hot.refresh(snapshot)
	assert(not finish.disabled and finish.text=="Finish")
	finish.pressed.emit()
	assert(sent.pop_front()=={"action":"finish","applianceId":"range","id":"sideA"})
	line.burners=[]
	pan.state="holding"
	world.sync(view,snapshot)
	assert(world.live.is_empty())
	hot.refresh(snapshot)
	assert(hot.icons.sideA.modulate==Color.WHITE)
	pan.quality=50
	hot.refresh(snapshot)
	assert(hot.icons.sideA.modulate.b<hot.icons.sideA.modulate.r)
	var prep:=rail("prep","")
	await mix_cold(prep)
	prep.refresh(snapshot,true)
	assert(prep.choices.all(func(b):return b.disabled))
	# The live client waits for a bench reservation before starting the
	# actual bowl. Leaving it transfers relief exactly once.
	var station:=rail("prep","bench","Alex")
	station.choices[1].pressed.emit()
	assert(sent.pop_front()=={"action":"begin","applianceId":"bench","sideId":"slaw","count":2})
	assert(station.bowl==null)
	line.sidePans.append(pan.merged({"id":"mixA","sideId":"slaw","state":"cooking","applianceId":"bench",
		"mixing":true,"amount":2,"workerId":"Alex","hot":false},true))
	snapshot.version+=1
	station.refresh(snapshot)
	assert(station.bowl!=null and station.mixing_id=="mixA")
	station.leave_bowl()
	station.leave_bowl()
	assert(sent.pop_front()=={"action":"relief","id":"mixA"} and sent.is_empty())
	line.sidePans.pop_back()
	var pickup:=rail("start","range","Alex")
	var well:=rail("store","well","Alex")
	assert(well.choices.is_empty() and pickup.choices[0].text=="Carry")
	pickup.choices[0].pressed.emit()
	assert(sent.pop_front()=={"action":"pickup","id":"sideA"})
	pan.carrier="Alex"
	snapshot.version+=1
	pickup.refresh(snapshot)
	well.refresh(snapshot)
	assert(pickup.choices[0].text=="Return" and well.choices[0].text=="Store")
	assert(rail("store","well","Ivan").choices.is_empty())
	well.choices[0].pressed.emit()
	assert(sent.pop_front()=={"action":"store","id":"sideA","applianceId":"well"})
	pan.erase("carrier")
	var store:=rail("store","well")
	assert(store.choices.size()==1 and not store.choices[0].disabled)
	store.choices[0].pressed.emit()
	assert(sent.pop_front()=={"action":"store","id":"sideA","applianceId":"well"})
	pan.storageId="well"
	line.sideStores[0].used=4
	var incoming:Dictionary=pan.merged({"id":"sideB","storageId":""},true)
	line.sidePans.append(incoming)
	line.sideStores[0].wells=1
	store.refresh(snapshot)
	assert(store.choices.size()==1 and not store.choices[0].disabled)
	incoming.sideId="rice"
	line.sidePans[1]=incoming.merged({"id":"sideC"},true)
	store.refresh(snapshot)
	assert(store.choices[0].disabled)
	var needs:=[{"sideId":"mash","label":"Mash","hot":true,"needed":2}]
	var mash:Dictionary=line.sideOrders[0]
	assert(Batches.shortfall(mash)==2)
	mash.cooking=1
	mash.bakeable=true
	assert(Batches.shortfall(mash)==1)
	assert(Batches.missing(needs,line.sideOrders)==["1 × Mash · Cooking","1 × Mash · Grill or oven"])
	mash.cooking=4
	assert(Batches.shortfall(mash)==0)
	assert(Batches.missing(needs,line.sideOrders)==["2 × Mash · Cooking"])
	mash.finishGrill=1
	assert(Batches.missing(needs,line.sideOrders)==["1 × Mash · Finish at grill","1 × Mash · Cooking"])
	mash.finishOven=3
	assert(Batches.missing(needs,line.sideOrders)==["1 × Mash · Finish at grill","1 × Mash · Take out of oven"])
	mash.erase("finishOven")
	mash.erase("finishGrill")
	mash.bakeable=false
	mash.cooking=0
	var ticket:={"activityId":"chef-plate-inspection","id":"A","challengeKind":"inspect","context":{"sideOrders":needs}}
	var next:Dictionary=ticket.merged({"id":"B"},true)
	assert(Activity.next_at_station(ticket,[next],line.sideOrders).is_empty())
	line.sideOrders[0].ready=4
	assert(Activity.next_at_station(ticket,[next],line.sideOrders)==next)
	line.ovens=[{"id":"oven","count":2},{"id":"other","count":2}]
	line.sideOrders.append({"sideId":"wedges","label":"Potato wedges","hot":true,"bakeable":true,"seconds":195,"needed":1,"cooking":0,"ready":0})
	var tray:Dictionary=pan.merged({"id":"tray","oven":true,"position":1,"applianceId":"oven","sideId":"wedges","label":"Potato wedges",
		"state":"cooking","storageId":"","readyAt":59000},true)
	line.sidePans=[tray,tray.merged({"id":"away","applianceId":"other","position":2},true)]
	var oven:=rail("bake","oven")
	assert(oven.choices.size()==5 and oven.summary.text=="1 of 2 racks free")
	assert(oven.choices[0].disabled and oven.choices[0].text=="1s")
	oven.choices[4].pressed.emit()
	assert(sent.pop_front()=={"action":"bake","applianceId":"oven","position":2,"count":4,"sideId":"wedges"})
	snapshot.version+=1
	line.sidePans.append(tray.merged({"id":"tray2","position":2},true))
	oven.refresh(snapshot)
	assert(oven.summary.text=="0 of 2 racks free" and oven.choices.all(func(b):return b.disabled))
	snapshot.serverTime=59000
	oven.refresh(snapshot)
	assert(not oven.choices[0].disabled and oven.choices[0].text=="Take out")
	oven.choices[0].pressed.emit()
	assert(sent.pop_front()=={"action":"finish","applianceId":"oven","id":"tray"})
	tray.state="holding"
	oven.refresh(snapshot)
	assert(oven.summary.text=="1 of 2 racks free" and oven.icons.has("tray"))
	line.ovens=[]
	oven.refresh(snapshot)
	assert(oven.summary.text=="Oven unavailable" and oven.choices.is_empty())
	for node in [hot,prep,store,stove,model,oven]:node.free()
	print("PASS hot and cold batches, oven racks, physical burner, finish, tint, bain-marie limits and plating.")
	quit()

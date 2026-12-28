extends "check-floor-events.gd"
## Live stations, worker, lens, authority handoff and real mouse input.
const Main=preload("res://scripts/main.gd")
const Activity=preload("res://scripts/activity_round.gd")
const Balance=preload("res://scripts/tray_balance.gd")
const HUD=preload("res://scripts/floor_hud.gd")
var current_floor:=preload("res://scripts/restaurant_floor.gd").new()
var current_task_panel
var activity_window
var bootstrap:={"character":{"id":"worker"}}
var current_shift_id:="serving"
var latest_snapshot:Dictionary
var realtime
var authenticated:=false
var commands:=[]
var status:=""
var worker:={"characterId":"worker","x":6.5,"y":6.1,"roleId":"server","kind":"employee","name":"Sid",
	"outfit":"casual","skinTone":"#a9683f","primaryColor":"#487a78","secondaryColor":"#f7c586","directionX":0.,"directionY":-1.}

func send_command(action:String,_shift:String,body:Dictionary) -> String:
	commands.append({"action":action,"body":body})
	return str(commands.size())

func show_status(text:String) -> void:status=text
func send_movement(_axis:Vector2) -> void:pass

func _refresh() -> void:
	view.update_snapshot(latest_snapshot,"worker")
	view.actors.worker.actor.hide()
	if view.actors.worker.has("serving"):view.serving_trays.pose(view,view.actors.worker)

func _check_stacks() -> bool:
	var hud:=HUD.new()
	hud.game=self
	hud.room=current_floor
	hud.data=latest_snapshot
	hud.add_child(hud.face_name)
	hud.add_child(hud.crew_caption)
	var ok:=true
	var lens:Camera3D=view.lens
	for id in ["pass","fountain"]:
		var stack:Dictionary=view.serving_trays.stacks[id]
		var base:Node3D=view.placed[id]
		var point:=base.position+Vector3.UP*.91
		hud.events=[{"key":"pass" if id=="pass" else "service-station","objectId":id,"point":point,"jobs":[],"reach":3.35,
			"bounds":base.transform*AABB(Vector3(-.5,0,-.25),Vector3(1,1,.5))}]
		for tray_size in ["large" if id=="pass" else "small"]:
			if stack.stock!=tray_size or stack.node.get_child_count()!=2:ok=false;break
			lens.global_position=base.to_global(Vector3(0,0,.97))
			lens.position.y=preload("res://scripts/local_walk.gd").EYE
			current_floor.motion.position=Vector2(lens.position.x,lens.position.z)*2.
			lens.look_at(stack.node.to_global(stack.bounds.get_center()))
			var event:=hud._hover()
			if event.get("key")!="tray-stack" or event.size!=tray_size:ok=false;break
			hud._select(event)
			if commands.back().action!="floor.tray" or commands.back().body.operation!="take":ok=false;break
			worker.traySize=tray_size
			_refresh()
			if not view.actors.worker.has("serving") or view.actors.worker.serving.get_child_count()!=0:ok=false;break
			if hud._tray_capacity()!=(8 if tray_size=="large" else 4):ok=false;break
			if tray_size=="small" and (hud._require_tray(5) or not hud._require_tray(4) or not hud._require_tray(2,true)):ok=false;break
			event=hud._hover()
			if event.get("operation")!="return":ok=false;break
			hud._select(event)
			worker.erase("traySize")
			_refresh()
			if view.actors.worker.has("serving") or hud._require_tray(2) or not hud._require_tray(1):ok=false;break
		if not ok:break
	hud.free()
	commands.clear()
	return ok

func _task(count:int,plates:=0) -> Dictionary:
	var parts:=[]
	var radii:=[]
	var weights:=[]
	var drinks:=[]
	for i in count:
		if i<plates:
			parts.append({"kind":"plate","plate":i+1,"label":"Dinner"})
			radii.append(70)
			weights.append(4-i)
		else:
			var art:={"id":"orange" if i%2==0 else "lime"}
			drinks.append(art)
			parts.append({"kind":"drink","plate":i+1,"drinkArt":art,"label":"Glass"})
			radii.append(36)
			weights.append(1)
	var challenge:={"kind":"tray","parts":parts,"recipe":{"drink":"Orange"},"assist":"Balance the tray",
		"balance":{"radii":radii,"weights":weights,"radius":176,"center":[540,252],"safe":18,"dirty":0}}
	return {"id":"test-tray","activityId":"server-delivery-seat-match","challengeKind":"tray","label":"Drinks",
		"ownerRoleId":"server","partyId":null,"rivalry":false,"phaseCount":2,"phaseIndex":0,"phase":{"actions":["controlled"]},
		"state":"claimed","claimedByCharacterId":"worker","context":{"quantity":plates,"drinkOnly":not plates,"freePour":true,
		"drinkLabel":"Orange","drinks":drinks,"drinkTray":drinks.size(),"includeDrink":not drinks.is_empty()},"challenge":challenge}

func _open(task:Dictionary) -> void:
	latest_snapshot.tasks=[task]
	activity_window=Activity.new()
	root.add_child(activity_window)
	activity_window.setup(self,task)

func _drag(board:Balance,i:int,to:Vector2,interrupted:=false) -> bool:
	var mouse:=InputEventMouseButton.new()
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=true
	mouse.position=board._screen(board.positions[i])
	board._gui_input(mouse)
	if board.held!=i:return false
	var move:=InputEventMouseMotion.new()
	move.position=board._screen(to)
	board._gui_input(move)
	if interrupted:board._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	mouse.pressed=false
	mouse.position=move.position
	board._gui_input(mouse)
	return board.held<0

func run() -> void:
	root.unfocusable=true
	create_timer(18.).timeout.connect(quit.bind(1))
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	realtime=self
	root.add_child(current_floor)
	current_floor.size=Vector2(1600,900)
	current_floor.local_id="worker"
	current_floor.iso=view
	current_floor.add_child(view)
	view.size=current_floor.size
	view.playable=true
	latest_snapshot=snapshot()
	latest_snapshot.layout.objects.append({"id":"fountain","definitionId":"service-station","x":10,"y":6,"rotation":90})
	latest_snapshot.layout.walkToWork=true
	latest_snapshot.presences=[worker]
	latest_snapshot.tasks=[]
	latest_snapshot["pass"]=[]
	latest_snapshot.incidents=[]
	_refresh()
	var lens:Camera3D=view.lens
	lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	lens.near=.035
	lens.fov=73.
	if not _check_stacks():return fail("Rotated tray shelf, worker or capacity mismatch")
	worker.traySize="large"
	current_floor.motion.position=Vector2(worker.x,worker.y)
	lens.position=Vector3(worker.x*.5,preload("res://scripts/local_walk.gd").EYE,worker.y*.5)
	lens.rotation=Vector3(-.28,.12,0.)
	_refresh()
	var home:=lens.global_transform
	view.street_canopy=Node3D.new()
	view.viewport_3d.add_child(view.street_canopy)
	for n in range(1,9):
		# A roof already hidden by another cutaway stays hidden afterwards.
		var was_visible:=n!=3
		view.street_canopy.visible=was_visible
		_open(_task(n))
		var board:Balance=activity_window.workspace
		if not is_instance_valid(board) or board.bare or board.pieces.size()!=n:return fail("Wrong load %d"%n)
		if activity_window.panel.visible or activity_window.shade.visible:return fail("Popup still covers physical tray")
		board._process(.5)
		if not lens.basis.z.is_equal_approx(Vector3.UP):return fail("Camera didn't pivot above tray")
		if view.street_canopy.visible:return fail("Retained restaurant roof above tray")
		for i in n:
			if not board._valid(i):return fail("Invalid starting grid for %d"%n)
		activity_window.close()
		if view.street_canopy.visible!=was_visible:return fail("Roof state changed after tray")
		if not lens.global_transform.is_equal_approx(home) or current_floor.has_meta("overhead_grill"):return fail("Camera not restored")
		if not view.actors.worker.serving.visible:return fail("Normal carry not restored")
	for plates in [1,2]:
		_open(_task(plates+1,plates))
		var board:Balance=activity_window.workspace
		board._process(.5)
		for i in plates+1:
			if not board._valid(i):return fail("Plate and drink placement")
		activity_window.return_ticket()
		if commands.back().action!="task.release":return fail("Cancel didn't release the order")
	# Load two drinks after a double. The command order is drinks first.
	var mixed:=_task(2)
	mixed.challenge.parts.append_array([{"kind":"plate","index":0,"meal":{"id":"house"},"label":"Lunch"},
		{"kind":"plate","index":1,"meal":{"id":"special"},"label":"Special"}])
	mixed.challenge.balance.weights=[1,1,2,2]
	mixed.challenge.balance.radii=[36,36,70,70]
	mixed.challenge.sequence=[294*1024+576,294*1024+650,168*1024+540,294*1024+467]
	_open(mixed)
	var work:Balance=activity_window.workspace
	work._process(.5)
	if work.pieces.size()!=4 or work.pieces[3].mesh!=view.serving_trays.serving({"id":"special"}):return fail("Mixed tray order")
	for i in 4:
		if not work._valid(i):return fail("Mixed tray overlaps")
	activity_window.close()
	var meal:=_task(2,2)
	meal.context.meals=[{"id":"house"},{"id":"special"}]
	meal.id="meals"
	mixed.id="beverages"
	mixed.context.drinkCarried=true
	for ticket in [meal,mixed]:
		ticket.phaseIndex=1
		ticket.context.drinkRun="meal-run"
		ticket.context.traySize="large"
	meal.context.trayPositions=mixed.challenge.sequence.slice(2)
	mixed.context.trayPositions=mixed.challenge.sequence.slice(0,2)
	latest_snapshot.tasks=[meal,mixed]
	_refresh()
	var loadout:MeshInstance3D=view.actors.worker.serving
	if loadout.get_child_count()!=4 or loadout.get_child(1).get_meta("task_id")!="meals":return fail("Lost mixed meal")
	if loadout.get_child(3).get_meta("task_id")!="beverages" or loadout.get_child(3).get_meta("ticket_index")!=1:return fail("Wrong drink ticket")
	meal.context.handedOut=[1,0]
	_refresh()
	loadout=view.actors.worker.serving
	if loadout.get_child_count()!=3 or loadout.get_child(0).get_meta("ticket_index")!=1:return fail("Wrong plate after handoff")
	commands.clear()
	worker.traySize="small"
	latest_snapshot.tasks=[]
	_refresh()
	var task:=_task(2)
	_open(task)
	var board:Balance=activity_window.workspace
	board._process(.5)
	await process_frame
	if board.r!=.169 or board._accuracy()>=90:return fail("Small tray size/weight")
	var prior:=board.positions.duplicate()
	if not _drag(board,0,board.positions[1]) or board.positions!=prior:return fail("Allowed overlapping glasses")
	if not _drag(board,0,Vector2(480,303),true) or board.positions!=prior:return fail("Focus loss left a glass in the air")
	if not _drag(board,0,Vector2(470,252)) or not _drag(board,1,Vector2(610,252)):return fail("Missed real drag")
	if board._accuracy()!=100:return fail("Mass didn't follow the real glasses")
	board.carry.pressed.emit()
	board.carry.pressed.emit()
	if commands.size()!=1 or commands[0].body.inputs!=[252*1024+470,252*1024+610]:return fail("Wrong or duplicated placement command")
	activity_window.acknowledge("1",{"score":100,"completed":false})
	if activity_window!=null or not lens.global_transform.is_equal_approx(home):return fail("Acknowledgement did not restore view")
	task.phaseIndex=1
	task.context.drinkRun="first"
	task.context.drinkCarried=true
	task.context.traySize="small"
	task.context.trayPositions=commands[0].body.inputs
	_refresh()
	var placed:Vector3=view.actors.worker.serving.get_child(0).position
	if not placed.is_equal_approx(view.serving_trays.on_tray(Vector2(470,252),.169)):return fail("Saved positions weren't carried")
	worker.trayAt="pass"
	_refresh()
	var stack:Dictionary=view.serving_trays.stacks.pass
	if view.actors.worker.has("serving") or stack.loaded.get_child_count()!=2:return fail("Parked tray duplicated or lost")
	worker.erase("trayAt")
	_refresh()
	if is_instance_valid(stack.loaded) or not view.actors.worker.has("serving"):return fail("Lifted tray stayed on shelf")
	var next:=_task(3)
	next.id="extra"
	next.claimedByCharacterId=null
	next.steps=[{"actions":["controlled"],"challenge":_task(1).challenge}]
	_open(next)
	latest_snapshot.tasks=[task,next]
	if activity_window.workspace!=null or commands.back().action!="task.claim":return fail("A partial preview became playable")
	activity_window.acknowledge(str(commands.size()),{"claimed":true,"phaseIndex":0,"challenge":next.challenge})
	if activity_window.workspace.positions.slice(1)!=[Vector2(470,252),Vector2(610,252)]:return fail("A new order moved earlier glasses")
	activity_window.snapshot([])
	if activity_window!=null or not lens.global_transform.is_equal_approx(home):return fail("Expired order kept camera")
	worker.erase("traySize")
	commands.clear()
	_open(_task(1))
	await process_frame
	if commands.size()!=1 or commands[0].body.inputs!=[252*1024+540]:return fail("Hand carry didn't load the single glass")
	activity_window.close()
	print("PASS Physical tray stacks, pickup, putdown, capacity, meals, 1–8 glasses, gravity, drag, interruptions, carry and hand pickup")
	quit()

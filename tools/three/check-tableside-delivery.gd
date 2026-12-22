extends SceneTree
## Drive the live activity with a real SubViewport, tray meshes, and chair
## transforms. This exercises picking and camera state without a renderer.
const Main=preload("res://scripts/main.gd")
const Activity=preload("res://scripts/activity_round.gd")
const Table=preload("res://scripts/tableside_delivery.gd")
const Glass=preload("res://scripts/table_glass.gd")
const Trays=preload("res://scripts/carried_tray.gd")

class View extends Control:
	var lens:=Camera3D.new()
	var viewport_3d:=SubViewport.new()
	var room:=Node3D.new()
	var walls:=[]
	var interiors:={"high":Node3D.new()}
	var actors:={}
	var diners:={"guests":{}}
	var serving_trays:=Trays.new()
	var renderer
	var sunlight
	func project_to_floor(p:Vector3) -> Vector2:
		return lens.unproject_position(p)*size/Vector2(viewport_3d.size)

class Floor extends Control:
	var iso:=View.new()
	var local_id:="worker"
	var visits_blocked:=false
	var floor_hud

class Board extends Control:
	var selected_task:={}
	var table_names:={}
	func drink_name(_ctx):return "Orange"
	func show_empty_detail():pass
	func highlight_ticket():pass

var current_floor:=Floor.new()
var current_task_panel:=Board.new()
var view:=current_floor.iso
var activity_window
var bootstrap:={"character":{"id":"worker"}}
var current_shift_id:="floor"
var status:=""
var realtime
var authenticated:=false
var latest_snapshot:={"layout":{"walkToWork":true},"parties":[{"id":"party","kind":"npc","size":16}]}
var sent:=[]
var start:Transform3D

func send_movement(_v:Vector2) -> void:pass
func show_status(line:String) -> void:status=line
func send_command(action:String,_shift:String,payload:Dictionary) -> String:
	assert(action=="task.action")
	sent.append(payload)
	return str(sent.size())

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func build() -> void:
	realtime=self
	root.add_child(current_floor)
	root.add_child(current_task_panel)
	current_floor.add_child(view)
	view.size=Vector2(1600,900)
	view.add_child(view.viewport_3d)
	view.viewport_3d.size=Vector2i(1920,1080)
	view.viewport_3d.add_child(view.room)
	view.room.add_child(view.lens)
	view.room.add_child(view.interiors.high)
	var worker:={"actor":Node3D.new(),"serving":Node3D.new()}
	for part in worker.values():view.room.add_child(part)
	worker.actor.hide()
	view.actors.worker=worker
	var wall:=Node3D.new()
	view.room.add_child(wall)
	view.walls=[[wall]]
	view.lens.position=Vector3(3,1.34,4)
	view.lens.rotation=Vector3(-.2,PI/2,0)
	view.lens.near=.035
	view.lens.fov=73.
	start=view.lens.global_transform
	for i in 16:
		var g:={"plate":MeshInstance3D.new(),"cup":Glass.new()}
		view.room.add_child(g.plate)
		view.room.add_child(g.cup)
		var aim:=Transform3D(Basis(Vector3.UP,PI if i%2 else 0.),Vector3((i>>1)*.62,0,.75 if i%2 else -.75))
		g.aim=aim
		g.plate.transform=aim*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.76),Vector3(0,.755,.425))
		g.cup.rest=aim*Transform3D(Basis.IDENTITY,Vector3(.17,.755,.465))
		g.cup.transform=g.cup.rest
		view.diners.guests["party/"+str(i)]=g

func ticket(meal:bool,count:int,people:=2) -> Dictionary:
	var seats:=[]
	for i in people:seats.append({"seat":i+1})
	var parts:=[]
	var positions:=[]
	var rows:=[]
	var columns:=ceili(sqrt(count))
	var stride:=144 if meal else 66 if count>9 else 84
	for i in count:
		parts.append({"kind":"plate" if meal else "drink","label":"House burger" if meal else "Orange"})
		rows.append({"id":"house" if meal else "orange"})
		var x:=540+roundi((i%columns-(columns-1)*.5)*stride)
		var z:=252+roundi((floorf(float(i)/columns)-(ceili(float(count)/columns)-1)*.5)*stride)
		positions.append(z*1024+x)
	var context:={"trayPositions":positions,"traySize":"large"}
	if meal:context.meals=rows
	else:
		context.drinks=rows
		context.drinkOnly=true
		context.drinkCarried=true
		context.drinkRun="round"
	return {"id":"serve","challengeKind":"tray","activityId":"server-delivery-seat-match","partyId":"party",
		"ownerRoleId":"server","label":"Table service","phaseIndex":1,"phaseCount":2,"rivalry":false,
		"state":"claimed","claimedByCharacterId":"worker","phase":{"actions":["controlled"]},"context":context,
		"challenge":{"kind":"tray","parts":parts,"assist":"Serve each guest.","recipe":{"serving":{"seats":seats}}}}

func open(task:Dictionary,more:=[]) -> Table:
	latest_snapshot.tasks=[task]+more
	activity_window=Activity.new()
	root.add_child(activity_window)
	activity_window.setup(self,task)
	assert(activity_window.workspace is Table and not activity_window.panel.visible and not activity_window.shade.visible)
	var board:Table=activity_window.workspace
	board._process(.4)
	assert(board.camera.settled and board.platter.is_visible_in_tree())
	assert(view.lens.global_basis.z.is_equal_approx(Vector3.UP))
	assert(not view.actors.worker.serving.visible and not view.interiors.high.visible and not view.walls[0][0].visible)
	assert(current_floor.get_meta("placing_menus"))
	return board

func restored() -> void:
	assert(not activity_window and not current_floor.has_meta("placing_menus"))
	assert(view.actors.worker.serving.visible and not view.actors.worker.actor.visible and view.walls[0][0].visible)
	assert(view.interiors.high.visible and view.lens.global_transform.is_equal_approx(start))
	assert(is_equal_approx(view.lens.near,.035) and is_equal_approx(view.lens.fov,73.))
	for guest in view.diners.guests.values():assert(guest.plate.layers==1 and guest.cup.layers==1)

func click_at(board:Table,point:Vector2,pressed:bool) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=pressed
	event.position=point
	board._gui_input(event)

func hand(board:Table,i:int,target:Vector2) -> void:
	click_at(board,board.source_at(i),true)
	assert(board.source==i)
	var event:=InputEventMouseMotion.new()
	event.position=target
	board._gui_input(event)
	assert(board.source_at(i).distance_to(target)<.1)
	click_at(board,target,false)
	assert(board.source<0)

func run() -> void:
	build()
	var task:=ticket(true,2)
	task.context.handedOut=[0,0]
	var board:=open(task)
	assert(board.items[0].node.mesh==view.serving_trays.serving(task.context,0))
	var first:=board.source_at(0)
	hand(board,0,Vector2(8,8))
	assert(not sent and board.source_at(0).distance_to(first)<.1)
	click_at(board,first,true)
	board.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	board._process(0.)
	assert(board.source<0 and not sent)
	click_at(board,first,true)
	activity_window.go_back()
	assert(board.source<0 and activity_window and not sent)
	board.carry.pressed.emit()
	restored()
	board=open(task)
	hand(board,0,board._screen(board.by_seat[2].face))
	assert(sent.size()==1 and sent[0].inputs==[2,0] and sent[0].continueServing)
	assert(board.items[0].node.global_transform.is_equal_approx(view.diners.guests["party/1"].plate.global_transform))
	hand(board,1,board.mat(2))
	assert(sent.size()==1 and board.placements==[2,0])
	var receipt:={"servingSaved":true,"served":1,"accuracy":0,"completed":false}
	activity_window.acknowledge("1",receipt)
	assert(not board.prompt.text.contains("accuracy"))
	board.carry.pressed.emit()
	assert(sent[1].inputs==[2,0] and sent[1].continueServing)
	activity_window.acknowledge("2",receipt)
	restored()
	task.context.handedOut=[2,0]
	board=open(task)
	assert(board.placements==[2,0] and board._pick_item(board.source_at(0))==-1)
	hand(board,1,board.mat(1))
	assert(sent[2].inputs==[2,1] and not sent[2].has("continueServing"))
	activity_window.acknowledge("3",{"score":50,"completed":true,"servingCorrection":{"seats":[1,2],"seconds":.12}})
	assert(board.correcting==[1,2] and activity_window.footer.is_visible_in_tree())
	await create_timer(.23).timeout
	board._process(0.)
	assert(board.placements==[1,2] and board.items[0].node.global_transform.is_equal_approx(view.diners.guests["party/0"].plate.global_transform))
	assert(activity_window.continue_button.is_visible_in_tree())
	activity_window.dismiss_result()
	restored()
	await process_frame
	sent.clear()
	var combo:=ticket(true,1)
	combo.context.includeDrink=true
	combo.context.drinks=[{"id":"water"}]
	combo.context.trayPositions.append(135*1024+540)
	combo.challenge.parts.append({"kind":"drink","label":"Water"})
	board=open(combo)
	hand(board,0,board.mat(1))
	hand(board,1,board.mat(1))
	assert(sent[1].inputs==[1,1])
	assert(board.items[0].node.global_position.distance_to(board.items[1].node.global_position)>.15)
	activity_window.acknowledge("2",{"score":95,"completed":true})
	activity_window.dismiss_result()
	restored()
	sent.clear()
	var drink:=ticket(false,1)
	# A free pour has a live challenge even before the matching table
	# arrives in a snapshot. Do not open a station with no guests.
	var game:=Main.new()
	game.bootstrap=bootstrap
	game.drink_ticket=drink.id
	game.latest_snapshot={"tasks":[drink.merged({"partyId":null},true)]}
	game._open_drink()
	assert(game.drink_ticket==drink.id)
	game.latest_snapshot.tasks=[drink]
	game._open_drink()
	assert(game.drink_ticket=="")
	game.sound.free() # Normally parented when Main enters the scene.
	game.free()
	drink.context.traySize="small"
	drink.context.trayPositions=[252*1024+487]
	var other:=drink.duplicate(true)
	other.id="earlier"
	other.partyId="elsewhere"
	other.context.trayPositions=[252*1024+593]
	board=open(drink,[other])
	assert(board.others.size()==1 and board.items.size()==1)
	assert(board.items[0].node.position.is_equal_approx(Trays.on_tray(Vector2(487,252),Trays.SMALL)))
	click_at(board,board._item_center(board.others[0]),true)
	assert(board.source<0 and not sent)
	var cup:Transform3D=view.diners.guests["party/1"].cup.rest
	hand(board,0,board._screen(cup.origin))
	assert(board.items[0].node.global_transform.is_equal_approx(cup))
	assert(sent.size()==1 and sent[0].inputs==[2] and sent[0].taskId==drink.id)
	activity_window.acknowledge("1",{"score":90,"completed":true})
	activity_window.dismiss_result()
	restored()
	sent.clear()
	var round16:=ticket(false,16,16)
	board=open(round16)
	view.size=Vector2(1410,810)
	view.position=Vector2(84,10)
	view.viewport_3d.size=Vector2i(2176,1250)
	board._process(.1)
	for i in 16:
		assert(board._pick_item(board.source_at(i))==i)
		var glass:MeshInstance3D=board.items[i].node
		var rim:=glass.get_aabb().get_center()+Vector3.UP*glass.get_aabb().size.y*.5
		assert(board._pick_item(board._screen(glass.to_global(rim)))==i)
		assert(board._at(board.mat(i+1))==i+1 and board._at(board._screen(board.by_seat[i+1].face))==i+1)
		assert(Rect2(480,30,1015,760).has_point(board.mat(i+1)))
	click_at(board,board.source_at(15),true)
	var started:=Time.get_ticks_usec()
	for i in 180:
		board.cursor=board.mat(i%16+1)
		board._process(1./60.)
	print("16-seat drag, headless script time per update %.3f ms"%((Time.get_ticks_usec()-started)/180000.))
	view.actors.worker.serving.show()
	activity_window.snapshot([round16])
	board._process(.1)
	assert(board.source==15 and not view.actors.worker.serving.visible)
	activity_window.snapshot([])
	assert(status.contains("no longer") and not sent)
	restored()
	round16.context.handedOut=[1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,0]
	board=open(round16,[other])
	assert(board.items.size()==16 and board.others.size()==1)
	assert(board.placements==round16.context.handedOut)
	assert(board.items[10].node.global_transform.is_equal_approx(view.diners.guests["party/10"].cup.rest))
	activity_window.close()
	restored()
	task=ticket(true,1,1)
	task.context.traySize=""
	latest_snapshot.parties=[{"id":"party","kind":"player","guestCharacterId":"visitor"}]
	view.diners.guests.erase("party/0")
	view.actors.visitor={"seat":{"model":view.room,"aim":Transform3D.IDENTITY,"reach":.47}}
	board=open(task)
	assert(board.platter.mesh==null and board.by_seat[1].plate.origin.is_equal_approx(Vector3(0,.755,.47)))
	hand(board,0,board.mat(1))
	activity_window.reject_input("1")
	restored()
	task.context.practice=true
	assert(not Table.can_open(self,task))
	task.context.erase("practice")
	task.context.guestChallenge=true
	assert(not Table.can_open(self,task))
	await process_frame
	print("Physical delivery passed for meals, mixed drink tickets, 16 joined seats, a visitor, partial saves, correction, expiry and camera restoration.")
	quit()

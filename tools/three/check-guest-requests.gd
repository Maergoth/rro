extends SceneTree

const Requests=preload("res://scripts/guest_requests.gd")
class Hud:
	extends Control
	var blocked:=false
	func input_blocked() -> bool:return blocked

class Wire:
	extends RroRealtimeClient
	var sent:Array=[]
	func send_command(kind:String,shift:String,payload:Dictionary) -> String:
		assert(kind=="table.resolve" and shift=="shift")
		sent.append(payload)
		return "sent"

class Game:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		realtime=Wire.new()
		add_child(realtime)
		current_shift_id="shift"
		latest_snapshot={"parties":[
			{"id":"a","size":2,"tableLabel":"T3","kind":"npc","state":"dining","servicePhase":"server-two-bite-check","tableObjectId":"t",
			 "checkInRequest":{"tableLabel":"T3","partyId":"a","dish":"Salad","kind":"remake","seat":2}},
			{"checkInRequest":{"tableLabel":"T4","partyId":"b","dish":"Soda","kind":"credit","seat":1,"creditCents":350}}]}

func _initialize() -> void:
	run.call_deferred()

func press(code:Key,echo:=false) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	event.echo=echo
	root.push_input(event,true)

func speak(game:Game) -> bool:
	var room:=RestaurantFloor.new()
	game.current_floor=room
	game.add_child(room)
	room.set_process(false)
	room.size=Vector2(1600,900)
	room.iso=preload("res://scripts/iso_room.gd").new()
	room.add_child(room.iso)
	room.iso.size=room.size
	room.iso.set_process(false)
	room.floor_hud=Hud.new()
	room.add_child(room.floor_hud)
	room.floor_hud.size=room.size
	var cells:=[]
	var flags:=[]
	for i in 64:
		cells.append({"x":i%8,"y":i>>3,"surfaceId":"oak-plank"})
		flags.append(0)
	room.layout={"width":8,"height":8,"cells":cells,"walls":[],
		"objects":[{"id":"t","definitionId":"table-two","x":3,"y":4,"rotation":0}],
		"collision":{"width":8,"height":8,"cells":flags,"boxes":[[2.8,3.8,5.2,7.2]]},
		"entrance":{"x":2.5,"y":.5,"edge":"north"},"lot":{"area":"City","width":8,"height":8}}
	room.iso.update_snapshot({"layout":room.layout,"parties":[game.latest_snapshot.parties[0]]})
	var guest:Dictionary=room.iso.diners.guests["a/1"]
	var lens:=room.iso.lens
	var face=preload("res://scripts/face_hint.gd")
	var point:Vector3=face.head_pose(guest.actor)*face.SKULL
	lens.global_position=point+Vector3(0,.34,1.1)
	lens.look_at(point)
	var pose:=lens.global_transform
	var first:={"partyId":"a","seat":2,"text":"My food came out cold. Could you have them make it again?"}
	game.on_command_ack("manager",{"checkedIn":true,"guestReply":first,"checkInRequest":game.latest_snapshot.parties[0].checkInRequest})
	var speech=room.floor_hud.get_node("GuestReply")
	assert(speech.connected and speech.speaker.guest_key=="a/1" and guest.address.speaking)
	assert("T3" in speech.tag.text and "POS" in speech.tag.text and first.text in speech.words.text)
	assert(not game.has_node("GuestRequests") and speech.mouse_filter==Control.MOUSE_FILTER_IGNORE)
	assert(lens.global_transform==pose and not root.gui_get_focus_owner())
	speech._process(3.)
	assert(guest.address.active and speech.visible)
	var second:={"partyId":"a","seat":1,"text":"Everything tastes good, thanks for asking."}
	game.on_command_ack("next",{"checkedIn":true,"guestReply":second})
	speech=room.floor_hud.get_node("GuestReply")
	assert(not guest.address.active and second.text in speech.words.text and "POS" not in speech.tag.text)
	room.floor_hud.blocked=true
	speech._process(.1)
	assert(not speech.visible and not room.iso.diners.guests["a/0"].address.active)
	var task:=preload("res://scripts/activity_round.gd").new()
	var board:=preload("res://scripts/table_service.gd").new()
	task.workspace=board
	root.add_child(board)
	board.set_meta("party_id","a")
	board.setup({"recipe":{"name":"Salad"},"service":{"stage":"checkback","seats":[],"guests":2},"sequence":[3]},0)
	task.last_seen={"partyId":"a"}
	task.claim_pending="two-bite"
	task.acknowledge("two-bite",{"guestReply":first})
	assert("SEAT 2" in board.heading and first.text in board.message)
	board.free()
	task.free()
	room.queue_free()
	return true

func run() -> void:
	create_timer(12.).timeout.connect(quit.bind(1))
	var game:=Game.new()
	root.add_child(game)
	Requests.open(game,"pos")
	await process_frame
	assert(root.gui_get_focus_owner().text=="Send remake")
	press(KEY_DOWN)
	await process_frame
	assert(root.gui_get_focus_owner().text=="Remove $3.50")
	press(KEY_ESCAPE)
	await process_frame
	assert(not game.has_node("GuestRequests") and not game.realtime.sent)
	Requests.open(game,"pos")
	await process_frame
	press(KEY_DOWN)
	press(KEY_E,true)
	assert(not game.realtime.sent)
	press(KEY_E)
	press(KEY_E)
	await process_frame
	assert(game.realtime.sent==[{"partyId":"b","objectId":"pos"}])
	assert(not game.has_node("GuestRequests"))
	assert(speak(game))
	await process_frame
	assert(not game.has_node("GuestRequests") and game.realtime.sent.size()==1)
	print("PASS live seat speech, uninterrupted camera, two-bite reply, POS arrows, E, Escape and single submission")
	quit()

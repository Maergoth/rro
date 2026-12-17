extends SceneTree

const Requests=preload("res://scripts/guest_requests.gd")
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
			{"checkInRequest":{"tableLabel":"T3","partyId":"a","dish":"Salad","kind":"remake","seat":2}},
			{"checkInRequest":{"tableLabel":"T4","partyId":"b","dish":"Soda","kind":"credit","seat":1,"creditCents":350}}]}

func _initialize() -> void:
	run.call_deferred()

func press(code:Key,echo:=false) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	event.echo=echo
	root.push_input(event,true)

func run() -> void:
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
	Requests.open(game,"",game.latest_snapshot.parties[0].checkInRequest)
	press(KEY_E)
	await process_frame
	assert(not game.has_node("GuestRequests") and game.realtime.sent.size()==1)
	print("Guest requests support arrows, E, Escape and single submission.")
	quit()

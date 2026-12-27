extends SceneTree
## Exercise the real desktop confirmation independently of a server or save.
class LeaveApi:
	extends RroApiClient
	var mode:String
	var calls:=0
	func request_json(path:String,method:int,_payload:Dictionary,callback:Callable,quiet:=false) -> void:
		assert(path=="/v1/shifts/test/leave" and method==HTTPClient.METHOD_POST and quiet)
		calls+=1
		if mode=="hung":return
		if mode=="ok":callback.call(true,{},200)
		else:callback.call(false,{"error":{"message":"Join this shift before sending live commands."}},403)

class Client:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		api=LeaveApi.new()
		api.mode=OS.get_cmdline_user_args()[0]
		add_child(api)
		realtime=RroRealtimeClient.new()
		add_child(realtime)
		notepad_store=preload("res://scripts/notepad_store.gd").new()
		add_child(notepad_store)
		current_shift_id="test"
		presence_kind="employee"
		system_confirmation("quit",Callable())
	func _exit_tree() -> void:
		assert(api.calls==1)
		print("Desktop exit complete ",api.mode)

func _initialize() -> void:
	create_timer(4.).timeout.connect(quit.bind(1))
	run.call_deferred()

func run() -> void:
	var game:=Client.new()
	root.add_child(game)
	game.game_menu.card.get_node("Quittodesktop").pressed.emit()
	game.quit_game() # A simultaneous window close must not clock out twice.
	assert(game.quitting and game.api.calls==1)

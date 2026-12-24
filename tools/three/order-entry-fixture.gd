extends "res://scripts/main.gd"
## Check the actual client controls and websocket payloads with a disposable diner.
class Wire:
	extends RroRealtimeClient
	var messages:Array=[]
	var releases:Array=[]
	func send_command(kind:String,_shift:String,payload:Dictionary) -> String:
		if kind=="task.release":
			releases.append(payload.taskId)
			return "release-"+str(releases.size())
		if kind=="task.claim":
			assert(payload.visual and payload.taskId=="bill")
			return "claim-bill"
		assert(kind=="task.action")
		messages.append(payload)
		return str(messages.size())

class NotesApi:
	extends RroApiClient
	var saved:Dictionary
	func request_json(path:String,method:int,payload:Dictionary,callback:Callable,_quiet:=false) -> void:
		assert(path=="/v1/character/notepad")
		if method!=HTTPClient.METHOD_GET:
			assert(payload.revision==saved.revision)
			saved=payload.duplicate(true)
			saved.revision+=1
		callback.call(true,saved.duplicate(true),200)

func _ready() -> void:
	bootstrap={"character":{"id":"fixture-"+str(Time.get_ticks_usec())}}
	var local:=NotesApi.new()
	local.saved={"characterId":bootstrap.character.id,"revision":0,"pages":[[]]}
	local.session_token="fixture"
	api=local
	add_child(api)
	notepad_store=preload("res://scripts/notepad_store.gd").new()
	notepad_store.setup(self)
	add_child(notepad_store)
	latest_snapshot={"layout":{"walkToWork":true,"pos":{"tablets":true}}}
	realtime=Wire.new()
	add_child(realtime)
	current_shift_id="shift"
	presence_kind="employee"
	current_floor=RestaurantFloor.new()
	add_child(current_floor)
	current_task_panel=TaskPanel.new()
	current_task_panel.table_names={"party":"T3 + T5","neighbor":"T2"}
	add_child(current_task_panel)
	current_task_panel.hide()

var menu:=[
	{"category":"drinks","label":"Plain soda","id":"soda","modifiers":[]},
	{"category":"appetizers","label":"Garden salad","id":"garden","modifiers":[]},
	{"category":"entrees","label":"House burger","id":"house","modifiers":["As served","Bacon"]},
	{"category":"entrees","label":"Butter-basted steak","id":"special","modifiers":["As served","Rare","Medium rare","Medium","Medium well","Well done","Garlic butter"]},
	{"category":"entrees","label":"Onion steak","id":"tasting","modifiers":[]},
	{"category":"sides","label":"Fries","id":"fries","modifiers":[]},
	{"category":"desserts","label":"Berry sundae","id":"sundae","modifiers":[]}
]
var line:={"part":"main","table":"T3 + T5","reaction":"They light up.","tone":"Playful",
	"diners":[{"seat":1,"label":"Seat 1","color":"#c47132"},{"seat":2,"label":"Seat 2","color":"#437cc4"}],
	"speaker":{"seat":1,"label":"Seat 1","color":"#c47132"},"readMs":2450,"laughAtMs":0,
	"laughWindowMs":1200,"seen":false,"line":"Butter-basted steak, medium rare, please.","menu":menu}

func click(control:Control) -> void:
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=control.get_global_rect().get_center()
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=pressed
		get_tree().root.push_input(event,true)

func key(code:Key) -> void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	e.unicode=code
	get_tree().root.push_input(e,true)

func open(deferred:=false):
	var speech:=line.duplicate(true)
	if deferred:
		speech.line=""
		speech.seen=true
	_open_station({"id":"ticket","partyId":"party","context":{"conversation":true,"deferredOrder":deferred},
		"challengeKind":"order","claimedByCharacterId":bootstrap.character.id,"label":"Take order","ownerRoleId":"server",
		"phaseIndex":0,"phaseCount":2,"phase":{"actions":["service"]},"challenge":{"kind":"order","conversation":speech}})
	return activity_window.workspace.conversation

func shot(name:String) -> void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://../../run/models/").simplify_path()
	if OS.has_environment("RRO_COURSE_CAPTURE_DIR"):folder=OS.get_environment("RRO_COURSE_CAPTURE_DIR")
	assert(get_tree().root.get_texture().get_image().save_png(folder.path_join("career-order-"+name+".png"))==OK)

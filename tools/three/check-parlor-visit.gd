extends SceneTree
## Run via node tools/three/check-parlor.mjs --restaurant [--capture].
class Session:
	extends RroSessionStore
	func load_server_url() -> String:return OS.get_environment("RRO_TEST_URL")
	func load_token() -> String:return OS.get_environment("RRO_TEST_FRIEND")
	func save_server_url(_url:String) -> void:pass
	func save_token(_token:String) -> void:pass
	func clear() -> void:pass

class Client:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		store=Session.new()
		super._ready()
	func load_server_url() -> String:return store.load_server_url()
	func start_client() -> void:
		api.get_json("/v1/bootstrap",func(ok:bool,data:Dictionary,_code:int):
			assert(ok)
			bootstrap=data
			join_shift(OS.get_environment("RRO_TEST_SHIFT"),"guest","",1))

var player:=Client.new()
var step:="joining service"
func _initialize() -> void:
	if not OS.get_environment("RRO_TEST_URL").begins_with("http://127.0.0.1:"):
		quit(1)
		return
	run.call_deferred()
	create_timer(30.).timeout.connect(fail.bind("timeout"))

func fail(message:String) -> void:
	push_error(step+"  "+message)
	quit(2)

func shot(name:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var dest:=OS.get_environment("RRO_TEST_OUT").path_join(name+".png")
	assert(root.get_texture().get_image().save_png(dest)==OK)

func click(point:Vector2) -> void:
	var pos:Vector2=player.current_floor.get_global_transform_with_canvas()*point
	var hover:=InputEventMouseMotion.new()
	hover.position=pos
	hover.global_position=pos
	root.push_input(hover,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=pos
		event.global_position=pos
		event.pressed=down
		event.button_index=MOUSE_BUTTON_LEFT
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event,true)

func run() -> void:
	root.add_child(player)
	player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player.api.request_failed.connect(fail)
	player.realtime.realtime_error.connect(fail)
	while not is_instance_valid(player.guest_orders) or not player.realtime.authenticated:await process_frame
	var floor_view=player.current_floor
	var guest=floor_view.guest_view
	step="leaving the chair"
	while not guest.seat_button.visible or floor_view.visits_blocked:await process_frame
	assert(guest.games.is_empty())
	click(guest.seat_button.get_global_rect().get_center())
	while not guest.walking:await process_frame
	step="finding cabinet"
	while floor_view.motion.position.distance_to(Vector2(11.,3.5))>.1:await process_frame
	assert(guest.games.size()==1,str(guest.games))
	floor_view.look_yaw=0.
	guest.pitch=-.03
	guest.camera()
	await create_timer(.4).timeout
	var center:Vector2=floor_view.size*.5
	await shot("restaurant-cabinet")
	if guest.cabinet(center).get("id")!="game-dart":
		var lens=guest.view.lens
		fail(str([guest.games,lens.position,center,lens.rotation,lens.get_viewport().size,lens.project_ray_normal(center),floor_view.visits_blocked]))
		return
	step="starting darts"
	click(center)
	while not is_instance_valid(player.parlor) or not is_instance_valid(player.parlor.machine):await process_frame
	assert(floor_view.visits_blocked and not player.parlor.machine.watching)
	await shot("restaurant-darts")
	step="returning to service"
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=KEY_ESCAPE
		key.pressed=down
		root.push_input(key,true)
	await process_frame
	assert(guest.walking and not floor_view.visits_blocked and not is_instance_valid(player.parlor))
	await create_timer(.25).timeout
	player.realtime.close()
	for voice in player.sound.decks+player.sound.voices:
		voice.stop()
		voice.stream=null
	player.queue_free()
	await process_frame
	await create_timer(.25).timeout
	print("Restaurant games verified")
	quit()

extends SceneTree
## profile-flagship.mjs 120 <snapshot> --paired --check-loading
## Exercise the actual join transition against a disposable WebSocket server.
class Fixture:
	extends "res://scripts/main.gd"
	func start_client() -> void:
		pass

var game:=Fixture.new()
var samples:Array[int]=[]
var previous:=0
var snapshots:=0
var saw_cover:=false
var saw_shaders:=false
var seen_live:=false
var output:String

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	output=args[1]
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.has_environment("RRO_PROFILE_DISPLAY"):
		var prefs:=ConfigFile.new()
		assert(prefs.load("user://display.cfg")==OK)
		root.min_size=prefs.get_value("display","window_size",root.size)
		root.size=root.min_size
	root.position=Vector2i(20000,20000)
	game.api.session_token=OS.get_environment("RRO_PROFILE_TOKEN")
	game.api.server_url=OS.get_environment("RRO_PROFILE_URL")
	game.current_shift_id=data.shift.id
	game.current_restaurant_id=data.restaurant.id
	game.presence_kind="employee"
	game.current_role_id="manager"
	game.timed_shift=true
	game.bootstrap={"character":{"id":data.presences[0].characterId,"training":{"roles":[]},"web":[]},
		"content":{"roleEquipment":{"items":[]}}}
	game.latest_snapshot=data
	game.realtime.snapshot_received.connect(func(_state):snapshots+=1)
	game.realtime.realtime_error.connect(func(message):printerr(message);quit(1))
	create_timer(45.).timeout.connect(quit.bind(1))
	RenderingServer.frame_post_draw.connect(check_frame)
	await game._enter_shift(game.current_shift_id)
	assert(saw_cover and saw_shaders and snapshots>0)
	assert(not game.current_floor.visits_blocked)
	assert(game.current_floor.iso.viewport_3d.render_target_update_mode==SubViewport.UPDATE_WHEN_VISIBLE)
	assert(not game.current_floor.iso.has_meta("loading_phase"))
	seen_live=true
	previous=Time.get_ticks_usec()

func check_frame() -> void:
	if not seen_live:
		assert(is_instance_valid(game.shift_loading) and game.shift_loading.visible)
		if not saw_cover:
			assert(not is_instance_valid(game.current_floor))
			saw_cover=true
			root.get_texture().get_image().save_png(output.path_join("entry.png"))
		if is_instance_valid(game.current_floor):
			assert(game.current_floor.visits_blocked)
			if game.shift_loading.draws>=3:saw_shaders=true
		return
	var now:=Time.get_ticks_usec()
	samples.append(now-previous)
	previous=now
	if samples.size()<240:return
	RenderingServer.frame_post_draw.disconnect(check_frame)
	samples.sort()
	var view=game.current_floor.iso
	print("Playable frames ",JSON.stringify({"samples":samples.size(),"snapshots":snapshots,
		"p95_ms":samples[227]*.001,"peak_ms":samples.back()*.001,"over_50":samples.filter(func(t):return t>50000).size(),
		"rt_dispatches":view.hardware.effect.dispatches if view.hardware.effect else 0,"size":str(view.viewport_3d.size)}))
	root.get_texture().get_image().save_png(output.path_join("playable.png"))
	finish.call_deferred()

func finish() -> void:
	game.realtime.close()
	for deck in game.sound.decks:deck.stop()
	game.queue_free()
	# Let the audio mixer release the last service music playback.
	await create_timer(.15).timeout
	quit(0 if samples.back()<1000000 else 1)

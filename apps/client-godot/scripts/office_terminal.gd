extends Control
## Keep the restaurant and its live connection mounted while ordering.
const Canvas=preload("res://scripts/studio_canvas.gd")
var game
var editor
var opening:=false

func setup(host,restaurant_id: String,initial: bool) -> void:
	game=host
	opening=initial
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	# The lot editor listens for raw keys ahead of the embedded viewport.
	# Keep Q/E, Home, and Escape inside the terminal until it closes.
	if opening and is_instance_valid(game.current_site) and game.current_site.is_processing_input():
		game.current_site.set_process_input(false)
		tree_exiting.connect(game.current_site.set_process_input.bind(true),CONNECT_ONE_SHOT)
	var canvas:=Canvas.new()
	add_child(canvas)
	var screen:=SubViewport.new()
	screen.own_world_3d=true
	screen.gui_embed_subwindows=true
	canvas.mount(screen)
	editor=load(game.SUPPLY_PATH).new()
	editor.session=game.bootstrap
	editor.setup(game.api,restaurant_id,opening)
	editor.finished.connect(dismiss)
	screen.add_child(editor)

func close() -> void:
	editor.leave()

func dismiss() -> void:
	if game.menu_window!=self:return
	game.menu_window=null
	if opening and is_instance_valid(game.current_site):
		var id: String=game.current_restaurant_id
		if editor.ledger.has("cash"):
			game.bootstrap.ownedRestaurants[0].treasuryCents=editor.ledger.cash
		var host=game
		game.api.get_json("/v1/restaurants/"+id+"/layout",func(ok: bool,plan: Dictionary,_code: int):
			if ok and host.current_restaurant_id==id and is_instance_valid(host.current_site):
				host.update_plan(plan))
	elif is_instance_valid(game.current_floor):
		game.current_floor.visits_blocked=false
	queue_free()

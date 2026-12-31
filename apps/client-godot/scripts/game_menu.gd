extends ColorRect
## A local input overlay. The world clock, service, audio and heartbeats continue.
const UI=preload("res://scripts/atlas_ui.gd")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
var game
var resume_action:Callable
var card:=Panel.new()
var confirm:=""
var busy:=false
var message:Label
var buttons:Array[Button]=[]

var from_phone:=false

func setup(host,restore:Callable,destination:="") -> void:
	name="GameMenu"
	game=host
	resume_action=restore
	color=Color("03111fc2")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	get_viewport().gui_release_focus()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	add_child(card)
	card.set_anchors_preset(PRESET_CENTER)
	add_to_group("ui_scale_views")
	resized.connect(refresh_ui_scale)
	card.add_theme_stylebox_override("panel",UI.box(Color("102636"),Color("375163"),26,2))
	from_phone=not destination.is_empty()
	_display(destination)

func _button(title:String,callback:Callable,y:float,accent:=false) -> Button:
	var b:=UI.button(card,Rect2(32,y,380,57),title,callback,21)
	b.name=title.replace(" ","")
	UI.skin(b,Color("bfe974") if accent else Color("1e394b"),Color.TRANSPARENT,Color("d9ff8d") if accent else Color("315568"),15)
	if accent:
		for mode in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			b.add_theme_color_override(mode,UI.INK)
	buttons.append(b)
	return b

func _display(destination:="") -> void:
	confirm=destination
	for child in card.get_children():
		card.remove_child(child)
		child.queue_free()
	buttons.clear()
	var h:=338 if confirm else 478
	card.offset_left=-222
	card.offset_right=222
	card.offset_top=-h*.5
	card.offset_bottom=h*.5
	refresh_ui_scale()
	var title:="Game menu"
	if confirm:title="Quit to desktop?" if confirm=="quit" else "Return to main menu?"
	UI.text(card,Rect2(8,23,428,53),title,30 if confirm else 35,UI.PAPER,790,CENTER,true)
	if confirm:
		var detail:="You’ll leave the current session."
		if game.current_shift_id:
			detail="You’ll clock out of your shift." if game.presence_kind=="employee" else "You’ll leave the restaurant and end your visit."
		message=UI.text(card,Rect2(36,78,372,72),detail,18,UI.DIM,560,CENTER)
		message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		_button("Cancel",resume if from_phone else _display,175,true)
		_button("Quit to desktop" if confirm=="quit" else "Main menu",_leave,244)
	else:
		_button("Resume",resume,98,true)
		_button("Options",options,168)
		_button("Main menu",_display.bind("title"),238)
		_button("Quit to desktop",_display.bind("quit"),308)
		UI.text(card,Rect2(12,370,420,27),"The world stays live",15,UI.DIM,540,CENTER)
		UI.text(card,Rect2(12,402,420,22),"Map data from OpenFreeMap and © OpenMapTiles",14,UI.DIM,540,CENTER)
		var source:=LinkButton.new()
		source.name="MapCredits"
		source.text="© OpenStreetMap contributors · ODbL 1.0"
		source.uri="https://www.openstreetmap.org/copyright"
		source.add_theme_font_override("font",UI.font(580))
		source.add_theme_font_size_override("font_size",15)
		source.add_theme_color_override("font_color",Color("9be2da"))
		card.add_child(source)
		source.position=Vector2((444.-source.get_combined_minimum_size().x)*.5,428.)

func refresh_ui_scale() -> void:
	if card.size.x<=0 or card.size.y<=0:return
	card.pivot_offset=card.size*.5
	card.scale=Vector2.ONE*minf(preload("res://scripts/video_settings.gd").ui_scale(),minf(size.x/card.size.x,size.y/card.size.y))

func _leave() -> void:
	if busy:return
	if confirm=="quit":
		game.quit_game()
		return
	busy=true
	for b in buttons:b.disabled=true
	message.text="Leaving…"
	if game.current_shift_id:game.request_leave_shift(confirm)
	else:game.finish_session(confirm)

func failed(reason:String) -> void:
	busy=false
	message.text=reason
	for b in buttons:b.disabled=false

func options() -> void:
	hide()
	game.show_graphics()
	game.video_panel.dismissed.connect(show,CONNECT_ONE_SHOT)

func resume() -> void:
	game.game_menu=null
	hide()
	queue_free()
	if is_instance_valid(game.current_floor):game.current_floor.visits_blocked=game._blocking_panel_open()
	if resume_action.is_valid():resume_action.call()

func _input(event:InputEvent) -> void:
	if is_queued_for_deletion() or not visible:return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if busy:return
		if confirm and not from_phone:_display()
		else:resume()
	elif event is InputEventKey and event.keycode not in [KEY_TAB,KEY_UP,KEY_DOWN,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
		get_viewport().set_input_as_handled()

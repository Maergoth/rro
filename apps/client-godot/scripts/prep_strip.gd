extends PanelContainer
## Service opens on the server. The countdown only controls the local offer.
const UI:=preload("res://scripts/atlas_ui.gd")
const GOLD:=Color("ffd293")
const MINT:=Color("a0f1d4")
var game
var clock: Label
var notice: Label
var declare: Button
var confirm: Button
var cancel: Button
var shift_id:=""
var offset:=0
var until:=0
var seconds:=-1
var single_hour:=false
var monthly:=false
var eligible:=false
var closed:=false
var asking:=false
var no_stock:=false
var has_whole:=false
var pending:=false
var error:=""

func _ready() -> void:
	name="PrepStrip"
	hide()
	set_process(false)
	var style:=UI.box(Color("143f58"),Color("337084"),18)
	style.set_content_margin_all(4)
	style.content_margin_left=16
	add_theme_stylebox_override("panel",style)
	var row:=HBoxContainer.new()
	add_child(row)
	clock=UI.text(row,Rect2(),"",18,GOLD,810)
	clock.name="PrepClock"
	clock.custom_minimum_size=Vector2(132,31)
	notice=UI.text(row,Rect2(),"",16,Color("e5f5fc"),620)
	notice.name="PrepNotice"
	notice.size_flags_horizontal=SIZE_EXPAND_FILL
	notice.mouse_filter=MOUSE_FILTER_PASS
	declare=_button(row,"DeclareTraining","Training only…",172,_ask)
	confirm=_button(row,"ConfirmTraining","Confirm training",175,_confirm)
	cancel=_button(row,"CancelTraining","Cancel",113,_cancel)
	UI.primary(confirm)

func _button(row: HBoxContainer,key: String,caption: String,width: int,callback: Callable) -> Button:
	var button:=UI.button(row,Rect2(),caption,callback,16)
	button.name=key
	button.custom_minimum_size=Vector2(width,32)
	return button

func setup(host,snapshot: Dictionary) -> void:
	game=host
	shift_id=game.current_shift_id
	refresh(snapshot)

func refresh(snapshot: Dictionary) -> void:
	var shift: Dictionary=snapshot.get("shift",{})
	if shift.get("id")!=shift_id or shift.get("state")!="open" or snapshot.get("restaurant",{}).get("isNpc",false):
		_reset()
		return
	closed=closed or shift.get("closedTraining",false)
	until=int(shift.prepUntil) if shift.get("prepUntil") else 0
	offset=int(snapshot.serverTime)-Time.get_ticks_msec()
	single_hour=int(shift.get("closesAt",0))-int(shift.get("openedAt",0))==3600000
	monthly=shift.get("trainingAvailable",false)
	eligible=snapshot.get("canDeclareTraining",false)
	no_stock=snapshot.has("proteinDrawer") and not snapshot.proteinDrawer.any(func(p):return p.portions>0)
	has_whole=snapshot.get("wholeStock",[]).any(func(p):return p.units>0)
	if not eligible:asking=false
	_render()

func _reset() -> void:
	hide()
	asking=false
	eligible=false
	set_process(false)

func _left() -> int:
	var now:=Time.get_ticks_msec()+offset
	return maxi(0,ceili((until-now)/1000.))

func _process(_delta: float) -> void:
	if seconds!=_left():_render()

func _render() -> void:
	seconds=_left()
	if not closed and not seconds:
		_reset()
		return
	show()
	set_process(not closed)
	clock.text="Training only" if closed else "Prep   %d:%02d"%[floori(seconds/60.),seconds%60]
	clock.add_theme_color_override("font_color",MINT if closed else GOLD)
	declare.visible=eligible and not closed and not asking and not pending
	confirm.visible=eligible and not closed and asking and not pending
	cancel.visible=confirm.visible
	if closed:
		notice.text="No guests this hour. Choose Training to practice at an available table."
	elif pending:
		notice.text="Confirming the training hour…"
	elif asking:
		notice.text="Use this month’s training hour? No sales. The restaurant still pays operating costs."
	elif error:
		notice.text=error
	elif no_stock and has_whole:
		notice.text="The drawer is empty. Choose Prep ahead to portion meat before opening."
	elif no_stock:
		notice.text="Empty protein drawer. The owner or chef can order in Kitchen stock before opening."
	elif eligible:
		notice.text="Doors open when prep ends. You can reserve this hour for training instead."
	elif not single_hour:
		notice.text="Doors open when prep ends. Choose a 1-hour shift for training without guests."
	elif not monthly:
		notice.text="Doors open when prep ends. This restaurant already used its training hour this month."
	else:
		notice.text="Doors open when prep ends unless your owner or manager reserves the hour for training."
	notice.tooltip_text=notice.text
	notice.add_theme_color_override("font_color",Color("ffb8a5") if error and not closed else Color("e5f5fc"))

func _ask() -> void:
	if not eligible or pending or closed or not _left():return
	asking=true
	error=""
	_render()
	cancel.grab_focus()

func _cancel() -> void:
	asking=false
	_render()
	if declare.visible:declare.grab_focus()

func _confirm() -> void:
	if not asking or not eligible or pending or closed or not _left() or game.current_shift_id!=shift_id:return
	asking=false
	pending=true
	_render()
	game.api.post_json("/v1/shift/training",{"shiftId":shift_id},_response)

func _response(ok: bool,data: Dictionary,status: int) -> void:
	if not is_inside_tree() or game.current_shift_id!=shift_id:return
	pending=false
	if ok and data.get("closedTraining",false):
		closed=true
	elif not closed:
		error=data.get("error",{}).get("message","Could not reserve the training hour.")
		if not status:error="Connection interrupted. Check the shift status and try again."
		game.show_status(error)
	if visible or closed:_render()

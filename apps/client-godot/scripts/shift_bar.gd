extends VBoxContainer
## One overlay for employee service. Opening a drawer must never resize
## the first-person viewport, move the reticle, or reset the camera.
const UI=preload("res://scripts/atlas_ui.gd")
const NAVY:=Color("0a2332f7")
const SEA:=Color("224855")
const MINT:=Color("9de8ce")
const GOLD:=Color("ffd080")
const PAPER:=Color("fff7e5")
var game
var row:=HBoxContainer.new()
var actions:=HFlowContainer.new()
var flyout:=PanelContainer.new()
var drawer:=VBoxContainer.new()
var toggle:=Button.new()
var arrow:Control
var clock:=Label.new()
var phase:=Label.new()
var tablet_requests:Button
var regional:=Label.new()
var growth:=preload("res://scripts/shift_growth.gd").new()
var notice:=Label.new()
var title:Label
var last_second:=-1

func setup(host,restaurant:String) -> void:
	game=host
	name="ShiftBar"
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	add_theme_constant_override("separation",0)
	var panel:=PanelContainer.new()
	var skin:=UI.box(NAVY)
	skin.border_color=Color("59898e")
	skin.border_width_bottom=1
	skin.content_margin_left=18
	skin.content_margin_right=14
	skin.content_margin_top=7
	skin.content_margin_bottom=7
	panel.add_theme_stylebox_override("panel",skin)
	add_child(panel)
	row.add_theme_constant_override("separation",10)
	panel.add_child(row)
	var glyph:=UI.mark(row,game.current_role_id,0,0,26,GOLD)
	glyph.custom_minimum_size=Vector2(26,26)
	glyph.size_flags_vertical=SIZE_SHRINK_CENTER
	title=UI.text(row,Rect2(),restaurant,19,PAPER,720,HORIZONTAL_ALIGNMENT_LEFT,true)
	title.size_flags_horizontal=SIZE_EXPAND_FILL
	row.add_child(growth)
	resized.connect(_fit_growth)
	_label(clock,"Clock",17,PAPER)
	_label(phase,"DoorState",15,GOLD)
	_label(regional,"RegionalClock",15,MINT)
	toggle.name="ShiftMenu"
	toggle.text="Shift"
	toggle.pressed.connect(_toggle)
	row.add_child(toggle)
	_style_button(toggle,"Tab")
	arrow=UI.mark(toggle,"right",0,0,16,PAPER)
	arrow.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT,PRESET_MODE_KEEP_SIZE)
	arrow.position.x-=9
	arrow.pivot_offset=Vector2(8,8)
	arrow.rotation=PI*.5
	var backing:=UI.box(Color("0d2e40fa"))
	backing.set_content_margin_all(12)
	flyout.add_theme_stylebox_override("panel",backing)
	add_child(flyout)
	flyout.add_child(drawer)
	drawer.add_child(actions)
	actions.name="ServiceStrip"
	actions.add_theme_constant_override("h_separation",8)
	actions.add_theme_constant_override("v_separation",8)
	actions.hide()
	flyout.hide()
	add_child(notice)
	notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	notice.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	notice.mouse_filter=MOUSE_FILTER_IGNORE
	notice.custom_minimum_size.y=32
	notice.clip_text=true
	notice.add_theme_color_override("font_color",GOLD)
	notice.add_theme_stylebox_override("normal",UI.box(Color("102b39eb")))
	notice.hide()
	refresh()

func _fit_growth() -> void:
	var width:=clampf((size.x-1060)*.5,64,122)
	for i in 2:
		growth.tracks[i].custom_minimum_size.x=width
		growth.captions[i].size.x=width-6
	title.visible=size.x>=1160
	regional.visible=size.x>=1100
	if row.has_node("NotesHint"):row.get_node("NotesHint").visible=size.x>=1030

func _label(label:Label,key:String,pt:int,color:Color) -> void:
	row.add_child(label)
	label.name=key
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var face:=UI.font(730)
	face.opentype_features={TextServerManager.get_primary_interface().name_to_tag("tnum"):1}
	label.add_theme_font_override("font",face)
	label.add_theme_font_size_override("font_size",pt)
	label.add_theme_color_override("font_color",color)

# Reserve the widest digits even when a fallback face has no tabular figures.
# Measure only when the surrounding text or the digit count changes.
static func set_time(label:Label,value:String) -> void:
	if label.text==value:return
	var pattern:=""
	for c in value:pattern+="#" if c>="0" and c<="9" else c
	if pattern!=label.get_meta("clock_pattern",""):
		var face:=label.get_theme_font("font")
		var pt:=label.get_theme_font_size("font_size")
		var widest:=0.
		for digit in "0123456789":
			widest=maxf(widest,face.get_string_size(pattern.replace("#",digit),HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x)
		label.custom_minimum_size.x=ceilf(widest)+label.get_theme_stylebox("normal").get_minimum_size().x+2
		label.set_meta("clock_pattern",pattern)
	label.text=value

func _style_button(button:Button,shortcut:="") -> void:
	var primary:=button==toggle
	button.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	button.focus_mode=FOCUS_NONE
	button.custom_minimum_size.y=34
	button.add_theme_font_override("font",UI.font(720))
	button.add_theme_font_size_override("font_size",15)
	UI.skin(button,Color("10736e") if primary else SEA,Color("5aa99c") if primary else Color("365e69"),Color("197c78"),12)
	var width:=36 if primary else 22
	if shortcut:
		var cap:=UI.text(button,Rect2(0,0,width,23),shortcut,12,MINT if primary else PAPER,780,HORIZONTAL_ALIGNMENT_CENTER)
		cap.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT,PRESET_MODE_KEEP_SIZE)
		cap.position.x=8
		cap.add_theme_stylebox_override("normal",UI.box(Color("092738"),Color("72b5a8") if primary else Color("557382"),6))
	for state in ["normal","disabled","hover","pressed"]:
		var style:=button.get_theme_stylebox(state)
		style.content_margin_left=15+width if shortcut else 13
		style.content_margin_right=29 if primary else 13
	button.add_theme_color_override("font_pressed_color",PAPER)

func finish(hud,people:Button) -> void:
	if game.bootstrap.get("character",{}).get("phone",false):
		var phone:=Button.new()
		phone.text="Phone   P"
		phone.pressed.connect(game.shift_phone)
		actions.add_child(phone)
	if is_instance_valid(hud):
		var layout:=Button.new()
		layout.name="HudLayout"
		layout.text="HUD layout"
		layout.pressed.connect(hud._sheet.bind("hud_editor"))
		actions.add_child(layout)
		var character:=Button.new()
		character.text="Character"
		character.pressed.connect(hud._sheet.bind("duty_character"))
		row.add_child(character)
		_style_button(character,"C")
		var hint:=Label.new()
		_label(hint,"NotesHint",15,MINT)
		hint.text="N   Notes"
		tablet_requests=Button.new()
		tablet_requests.text="Service tablet"
		tablet_requests.pressed.connect(hud.open_tablet)
		tablet_requests.hide()
		actions.add_child(tablet_requests)
	if game.current_role_id=="manager":
		var manage:=Button.new()
		manage.text="Manage floor"
		manage.pressed.connect(game.show_guest_care)
		actions.add_child(manage)
		actions.move_child(manage,0)
	for action in actions.get_children():
		if action is Button:
			_style_button(action)
			action.pressed.connect(close)
	_style_button(people)
	people.pressed.connect(close)
	row.move_child(people,-1)
	row.move_child(toggle,-1)
	_fit_growth()

func _toggle() -> void:
	if actions.visible:close()
	else:
		flyout.show()
		actions.show()
		arrow.rotation=-PI*.5

func close() -> void:
	if is_instance_valid(game.prep_strip) and game.prep_strip.asking:game.prep_strip._cancel()
	actions.hide()
	flyout.hide()
	arrow.rotation=PI*.5

func _process(_delta:float) -> void:
	if not is_instance_valid(game.current_floor):return
	var second:=floori(Time.get_ticks_msec()/1000.)
	if last_second!=second:
		last_second=second
		refresh()

func refresh() -> void:
	# Clock-out clears the snapshot before the home screen replaces this bar.
	if not game.latest_snapshot.has("shift"):return
	var shift:Dictionary=game.latest_snapshot.shift
	if is_instance_valid(tablet_requests):
		tablet_requests.visible=game.latest_snapshot.get("layout",{}).get("pos",{}).get("tablets",false)
		var requests:bool=game.latest_snapshot.get("parties",[]).any(func(p):return p.get("checkInRequest"))
		tablet_requests.text="POS · Guest requests" if requests else "Handheld POS"
	set_time(clock,game.duty_clock())
	var now:=Time.get_ticks_msec()+int(game.realtime.clock_offset) if game.realtime.authenticated else int(game.latest_snapshot.get("serverTime",0))
	growth.update(game,now)
	var until:=int(shift.prepUntil) if shift.get("prepUntil") else 0
	var left:=maxi(0,ceili((until-now)*.001))
	var message:="Open"
	if shift.get("state")=="closing":message="Closing"
	elif shift.get("closedTraining"):message="Training"
	elif shift.get("doorLocked"):message="Door locked"
	elif left:message="Doors in %02d:%02d"%[floori(left/60.),left%60]
	elif shift.get("seatingLocked"):message="Last seating"
	elif shift.get("seatingLimit",8)==0:message="Seating paused"
	for task in game.latest_snapshot.get("tasks",[]):
		var escort:Dictionary=task.get("context",{}).get("escort",{})
		if escort and task.get("claimedByCharacterId")==game.current_floor.local_id:
			message=("Menus  ·  " if escort.has("sittingAt") else "Leading to ")+str(escort.table)
			break
	if phase.text==message:return
	phase.add_theme_color_override("font_color",MINT if message=="Open" else GOLD)
	var style:=UI.box(Color("124940") if message=="Open" else Color("504233"),Color.TRANSPARENT,14)
	style.content_margin_left=12
	style.content_margin_right=12
	phase.size_flags_vertical=SIZE_SHRINK_CENTER
	phase.custom_minimum_size.y=28
	phase.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	phase.add_theme_stylebox_override("normal",style)
	set_time(phase,message)

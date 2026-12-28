extends "res://scripts/play_header.gd"
## Opening the shift drawer leaves the first-person viewport untouched.
var game
var actions:=HFlowContainer.new()
var flyout:=PanelContainer.new()
var drawer:=VBoxContainer.new()
var clock:=Label.new()
var phase:=Label.new()
var tablet_requests:Button
var regional:=Label.new()
var growth:=preload("res://scripts/shift_growth.gd").new()
var notice:=Label.new()
var last_second:=-1

func setup(host,restaurant:String) -> void:
	game=host
	name="ShiftBar"
	build(restaurant,game.current_role_id)
	row.add_child(growth)
	_label(clock,"Clock",17,PAPER)
	clock.mouse_filter=MOUSE_FILTER_PASS
	_label(phase,"DoorState",15,GOLD)
	_label(regional,"RegionalClock",15,MINT)
	menu("Shift",_toggle).name="ShiftMenu"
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

func refresh_ui_scale() -> void:
	if not updating and is_inside_tree() and regional.is_inside_tree():_fit_growth()
	super.refresh_ui_scale()

# Use the requested width before the container applies the previous row's
# minimum. Otherwise a wide desktop layout can never collapse on resize.
func _fit_growth() -> void:
	var area:=maxf(900.,get_parent_control().size.x/Layout.bar_scale("header"))
	var hint:=row.get_node_or_null("NotesHint") as Label
	var gap:=row.get_theme_constant("separation")
	var remaining:float=area-row.get_parent_control().get_theme_stylebox("panel").get_minimum_size().x+gap
	for control in row.get_children():
		if not control.visible or control in [title,growth,hint,regional]:continue
		remaining-=control.get_combined_minimum_size().x+gap
	var tracks:=int(growth.tracks[0].visible)+int(growth.tracks[1].visible)
	var fixed:=growth.bonus.get_combined_minimum_size().x+growth.get_theme_constant("separation")*tracks+gap
	growth.visible=remaining>=fixed+90*tracks
	if growth.visible:remaining-=fixed+90*tracks
	var shift:Dictionary=game.latest_snapshot.get("shift",{})
	regional.visible=remaining>=regional.get_combined_minimum_size().x+gap and not shift.get("service",{}).is_empty() and shift.get("state")!="closing" and not shift.get("closedTraining")
	if regional.visible:remaining-=regional.get_combined_minimum_size().x+gap
	if hint:
		hint.visible=remaining>=hint.get_combined_minimum_size().x+gap
		if hint.visible:remaining-=hint.get_combined_minimum_size().x+gap
	title.visible=remaining>=90+gap
	if title.visible:remaining-=90+gap
	var width:=clampf(90.+floorf(remaining/maxi(1,tracks)),90.,122.)
	for i in 2:
		growth.tracks[i].custom_minimum_size.x=width
		growth.captions[i].size.x=width-6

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

func finish(hud,people:Button) -> void:
	if game.bootstrap.get("character",{}).get("phone",false):
		var phone:=Button.new()
		Bindings.track(phone,"Tablet   P" if game.bootstrap.character.get("phoneModel")=="harbor" else "Phone   P")
		phone.pressed.connect(game.shift_phone)
		actions.add_child(phone)
	if is_instance_valid(hud):
		personal(hud._sheet.bind("duty_character"),hud._sheet.bind("field_inventory"))
		var hint:=Label.new()
		_label(hint,"NotesHint",15,MINT)
		Bindings.track(hint,"N   Notes")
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
	refresh_ui_scale()

func _toggle() -> void:
	if actions.visible:close()
	else:
		flyout.show()
		actions.show()
		expanded(true)

func close() -> void:
	if is_instance_valid(game.prep_strip) and game.prep_strip.asking:game.prep_strip._cancel()
	actions.hide()
	flyout.hide()
	expanded(false)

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
	if phase.text==message:
		_fit_growth()
		return
	phase.add_theme_color_override("font_color",MINT if message=="Open" else GOLD)
	var style:=UI.box(Color("124940") if message=="Open" else Color("504233"),Color.TRANSPARENT,14)
	style.content_margin_left=12
	style.content_margin_right=12
	phase.size_flags_vertical=SIZE_SHRINK_CENTER
	phase.custom_minimum_size.y=28
	phase.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	phase.add_theme_stylebox_override("normal",style)
	set_time(phase,message)
	_fit_growth()

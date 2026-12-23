extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Keep one workspace for a whole conversation. Only the current speaker
## and the menu choices change between seats. The player's paper stays put.
signal played(inputs:Array)
signal ready_to_listen
const Device=preload("res://scripts/held_order_device.gd")
const Pad=preload("res://scripts/order_pad.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const DARK:=Color("0e3042")
const LIGHT:=Color("f6fbfc")
const MINT:=Color("b6eedc")
const GOLD:=Color("ffcf78")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER

var activity
var room
var original:Vector2
var conversation:Pad
var focus:=preload("res://scripts/order_speaker.gd").new()
var started:=false
var elapsed:=0.
var seat:int
var tablet:Device
var paper:Device
var notebook
var screen:Control
var bank:Control
var advance:Button
var prompt:Label
var leave:Button
var tag:Label
var tail:Polygon2D
var face_hit:Button
const GLANCE_SECONDS:=.17
var looking_down:=false
var glance:=0.

func attach(owner_round) -> void:
	activity=owner_round
	room=activity.game.current_floor
	original=Vector2(room.look_yaw,room.look_pitch)
	mouse_filter=MOUSE_FILTER_STOP
	leave=UI.button(self,Rect2(0,66,187,44),"Step away",activity.return_ticket,17)
	UI.skin(leave,DARK,Color("4b7783"),Color("215466"),17)
	leave.focus_mode=FOCUS_NONE
	advance=UI.button(self,Rect2(0,0,246,56),"",_advance,20)
	UI.primary(advance)
	advance.focus_mode=FOCUS_NONE
	prompt=UI.text(self,Rect2(0,0,246,40),"",17,UI.PAPER,750,CENTER)
	prompt.add_theme_stylebox_override("normal",UI.box(Color("0e3042ec"),Color.TRANSPARENT,16))
	_align()
	room.resized.connect(_align)

func _align() -> void:
	if not is_instance_valid(room):return
	position=get_parent().get_global_transform_with_canvas().affine_inverse()*room.get_global_transform_with_canvas()*Vector2.ZERO
	size=room.size
	leave.position.x=size.x-leave.size.x-28.
	advance.position=Vector2(size.x-advance.size.x-40.,size.y-221.)
	prompt.position=advance.position+Vector2(0.,68.)

func _exit_tree() -> void:
	focus.release()
	if not is_instance_valid(room):return
	room.look_yaw=original.x
	room.look_pitch=original.y
	if is_instance_valid(room.floor_hud) and room.is_inside_tree():room.floor_hud._eye()

func setup(challenge:Dictionary,_phase:int) -> void:
	if is_instance_valid(conversation):
		conversation.hide()
		conversation.queue_free()
	if is_instance_valid(tablet) and challenge.conversation.get("notesOnly",false):
		tablet.hide()
		tablet.queue_free()
		tablet=null
	seat=maxi(1,int(challenge.conversation.get("speaker",{}).get("seat",1)))
	if challenge.conversation.deferredOrder:
		looking_down=true
		glance=1.
	elif challenge.conversation.get("notesOnly",false) and not paper:looking_down=false
	if challenge.conversation.deferredOrder:focus.release()
	else:focus.setup(room,activity.last_seen.get("partyId",""),seat)
	elapsed=0.
	started=false
	show()
	conversation=Pad.new()
	conversation.tableside=self
	add_child(conversation)
	conversation.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	conversation.mouse_filter=MOUSE_FILTER_IGNORE
	conversation.played.connect(func(inputs:Array):played.emit(inputs))
	conversation.setup(challenge.conversation,{})
	if conversation.greeting:
		advance.hide()
		prompt.hide()

func build_entry(pad:Pad) -> void:
	# No portrait viewport during a live order. The guest is already in the room.
	pad.repeat_button=pad.button(Rect2(0,0,262,46),"Ask again   ·   −2 satisfaction",pad._repeat,17)
	pad.repeat_button.hide()
	pad.repeat_button.disabled=true
	pad.repeat_hint=Label.new()
	pad.repeat_button.add_child(pad.repeat_hint)
	pad.repeat_hint.mouse_filter=MOUSE_FILTER_IGNORE
	face_hit=pad.button(Rect2(0,0,110,105),"",pad._repeat)
	face_hit.hide()
	face_hit.tooltip_text=pad.repeat_button.text
	UI.skin(face_hit,Color.TRANSPARENT,Color.TRANSPARENT,Color.TRANSPARENT,0)
	if pad.notes_only:return
	if tablet:
		# Keep the grip, screen texture and camera mount across the whole
		# course. Only the previous seat's controls need to be retired.
		for child in screen.get_children():
			child.hide()
			child.queue_free()
		tablet.raised=pad.deferred
	else:
		screen=Control.new()
		screen.size=Vector2(720,540)
		tablet=Device.new()
		tablet.raised=pad.deferred
		add_child(tablet)
		tablet.mount(room,screen,false)
	UI.block(screen,Rect2(0,0,720,540),DARK)
	UI.block(screen,Rect2(0,56,720,393),LIGHT)
	var part:String={"starter":"Appetizers","main":"Main course","drink":"Drinks","refill":"Refills",
		"side":"Sides","dessert":"Desserts"}.get(pad.order.part,"Order")
	UI.text(screen,Rect2(239,0,242,55),part,23,GOLD,800,CENTER,true)
	# Preserve the terminal's item grid, scrolling and modifier IDs. Only
	# the entry area moves onto the device, never the spoken words.
	bank=Control.new()
	UI.place(screen,bank,Rect2(-246,-25,960,580))
	bank.mouse_filter=MOUSE_FILTER_IGNORE
	var first:=pad.get_child_count()
	pad.show_menu()
	for child in pad.get_children().slice(first):child.reparent(bank,false)

func _move(control:Control,rect:Rect2) -> void:
	control.reparent(screen,false)
	control.position=rect.position
	control.size=rect.size

func finish_entry() -> void:
	var pad:=conversation
	if tablet:
		if pad.course:
			var course=pad.course
			course.reparent(bank,false)
			course.size=Vector2(960,580)
			_move(course.table,Rect2(10,7,216,42))
			_move(course.review,Rect2(494,7,216,42))
			if course.notepad_hint:
				_move(course.notepad_hint,Rect2(12,486,326,44))
				course.notepad_hint.text=Bindings.hint("N   ·   Notepad")
		else:
			# Compatibility for single-line tickets from an older save.
			_move(pad.table_number,Rect2(10,7,191,42))
			pad.table_number.placeholder_text="Table #"
		_move(pad.ticket_label,Rect2(12,450,696,31))
		_move(pad.send,Rect2(365,484,344,48))
		if pad.later:_move(pad.later,Rect2(365 if pad.course and not pad.course.final_line else 11,484,344,48))
		else:UI.text(screen,Rect2(12,486,326,44),Bindings.hint("N   ·   Notepad"),17,LIGHT,730,CENTER)
		if pad.check_ids:_move(pad.check_ids,Rect2(11,484,698,48))
		# The map and seat list must capture input over the menu underneath.
		if pad.course:pad.course.cover.move_to_front()
	refresh_controls()

func place_speech(pad:Pad,pointer:Polygon2D) -> void:
	tail=pointer
	var bubble:=pad.speech
	bubble.hide()
	bubble.size=Vector2(432,66)
	bubble.add_theme_stylebox_override("panel",UI.box(LIGHT,Color("b6eedc"),22,2))
	tail.color=LIGHT
	tail.polygon=PackedVector2Array([Vector2(-12,-3),Vector2(0,12),Vector2(12,-3)])
	tail.position=Vector2(216,65)
	pad.quote.size=Vector2(392,59)
	pad.time_bar.position.y=56
	pad.time_bar.size.x=0.
	tag=UI.text(bubble,Rect2(5,-30,108,31),"Seat %d"%seat,17,GOLD,820,CENTER)
	tag.add_theme_stylebox_override("normal",UI.box(DARK,Color.TRANSPARENT,13))
	pad.laugh.position=Vector2(0,0)
	pad.laugh_result.add_theme_color_override("font_color",LIGHT)
	pad.laugh_result.add_theme_stylebox_override("normal",UI.box(DARK,Color.TRANSPARENT,20))
	pad.laugh_result.hide()

func place_eye(pad:Pad) -> void:
	pad.eye_badge.reparent(pad.speech,false)
	pad.eye_badge.position=Vector2(pad.speech.size.x-201.,-32.)

func position_words(pad:Pad) -> void:
	# Reuse the audio-aligned beats, but center just the spoken pair over
	# the guest rather than leaving gaps where earlier words used to be.
	var width:=0.
	for word in pad.spoken:
		if word.visible:width+=word.size.x+4.
	if width<=0.:return
	var fit:=minf(1.,(pad.speech.size.x-30.)/width)
	var x:=(pad.speech.size.x-width*fit)*.5
	for word in pad.spoken:
		if not word.visible:continue
		word.scale=Vector2.ONE*fit
		word.position=Vector2(x,30.-17.*fit)
		x+=(word.size.x+4.)*fit

func end_speech(pad:Pad) -> void:
	focus.set_speaking(false)
	face_hit.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	pad.speech.hide()
	pad.repeat_button.show()

func begin_repeat(pad:Pad) -> void:
	pad.repeat_button.hide()
	face_hit.hide()
	if pad.eye_badge:pad.eye_badge.hide()
	pad.speech.show()

func _process(delta:float) -> void:
	if not is_visible_in_tree() or not conversation or not is_instance_valid(room):return
	leave.disabled=activity.release.disabled
	leave.tooltip_text=activity.release.tooltip_text
	if conversation.deferred:return
	glance=move_toward(glance,1. if looking_down else 0.,delta/GLANCE_SECONDS)
	var down:=smoothstep(0.,1.,glance)
	var device:=paper if paper else tablet
	if device:device.lift=down
	var point:Vector2=focus.update(delta,down)
	if conversation.greeting:return
	elapsed+=delta
	# Briefly wait for a late rig. A guest away from their chair must
	# never strand a ticket or place a pointer over a different customer.
	if not started and not focus.framed and elapsed<.65:return
	var anchored:=point.is_finite() and focus.framed
	if not anchored:point=Vector2(size.x*.5,size.y*lerpf(focus.FACE_ROW,focus.TABLET_ROW,down))
	var pad:=conversation
	var bubble:=pad.speech
	tail.visible=anchored
	bubble.position=Vector2(clampf(point.x-216.,10.,size.x-442.),maxf(82.,point.y-159.)).round()
	pad.repeat_button.position=Vector2(point.x-131.,bubble.position.y+19.).round()
	face_hit.position=(point-face_hit.size*.5).round()
	face_hit.visible=anchored and (pad.repeat_button.visible or pad.eye_tracking) and not pad.pending
	face_hit.disabled=not pad.repeat_button.visible
	face_hit.tooltip_text="" if face_hit.disabled else pad.repeat_button.text
	pad.laugh.position=bubble.position+Vector2(446.,0.)
	pad.laugh_result.position=pad.laugh.position
	pad.laugh_result.visible=not pad.laugh_result.text.is_empty()
	if not started:
		started=true
		bubble.show()
		ready_to_listen.emit()

func refresh_controls() -> void:
	var pad:=conversation
	var device:=paper if paper else tablet
	if device:device.lift=smoothstep(0.,1.,glance)
	else:looking_down=false
	if tablet:
		tablet.visible=not paper
		tablet.refresh()
	advance.visible=not tablet or paper!=null
	advance.disabled=pad.pending
	advance.text="Check IDs" if pad.needs_ids else "Finish listening" if pad.order.get("courseLast",true) else "Next guest"
	if pad.deferred or (not pad.needs_ids and pad.course and pad.course.final_line and pad.course.draft.get("seats")):
		advance.text="Return to tablet"
	prompt.text=Bindings.hint("N   ·   Notepad") if not paper else (Bindings.hint("N   ·   Tablet") if tablet else "Esc   ·   Lower notepad")
	prompt.visible=advance.visible or (not pad.deferred and (not looking_down or not pad.course or pad.course.final_line or pad.needs_ids))

func _advance() -> void:
	if conversation.deferred:toggle_notes()
	elif conversation.needs_ids:conversation._check_ids()
	elif conversation.course and conversation.course.final_line and conversation.course.draft.get("seats"):toggle_notes()
	else:conversation._defer()

func toggle_notes() -> void:
	if conversation.greeting:return
	if paper:
		notebook.close()
		return
	paper=Device.new()
	add_child(paper)
	notebook=preload("res://scripts/server_notepad.gd").new()
	notebook.setup(activity.game)
	paper.mount(room,notebook,true)
	notebook.tree_exiting.connect(_lower_notes,CONNECT_ONE_SHOT)
	refresh_controls()

func _lower_notes() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or not paper:return
	paper.hide()
	paper.queue_free()
	paper=null
	notebook=null
	refresh_controls()

func editing() -> bool:
	return (paper and paper.is_editing()) or (tablet and tablet.visible and tablet.is_editing())

func attending() -> bool:
	return not looking_down and glance==0. and not editing()

func _gaze(event:InputEventMouseMotion,device:Device) -> void:
	# Start with the guest. Two different thresholds keep the view still
	# throughout the whole writing surface, including its top buttons.
	if conversation.deferred or device.held or event.button_mask or event.relative.is_zero_approx():return
	var at:Vector2=make_input_local(event).position
	if not Rect2(Vector2.ZERO,size).has_point(at):return
	if looking_down:
		if at.y>size.y*.305:return
		looking_down=false
		device.surface.gui_release_focus()
	else:
		if at.y<size.y*.70 or absf(at.x-size.x*.5)>size.y*(.24 if paper else .43):return
		looking_down=true
	refresh_controls()

func _input(event:InputEvent) -> void:
	if not is_visible_in_tree():return
	var device:=paper if paper else tablet
	if not device:return
	if event is InputEventMouseMotion:_gaze(event,device)
	if not event is InputEventKey:return
	if not device.is_editing() and not (paper and (event.keycode==KEY_ESCAPE or (event.keycode==KEY_Z and event.is_command_or_control_pressed()))):return
	# A focused paper editor owns letters (including N), spaces and Esc.
	get_viewport().set_input_as_handled()
	device.surface.push_input(event.duplicate(),true)
	device.refresh()

func _gui_input(event:InputEvent) -> void:
	if not event is InputEventMouse:return
	var device:=paper if paper else tablet
	if device and looking_down and glance==1. and device.device_input(event):
		var hovered:=device.surface.gui_get_hovered_control()
		mouse_default_cursor_shape=hovered.mouse_default_cursor_shape if hovered else CURSOR_ARROW
	else:
		mouse_default_cursor_shape=CURSOR_ARROW
		if device and event is InputEventMouseButton and event.pressed:device.surface.gui_release_focus()
	accept_event()

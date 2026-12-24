extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## The guest's speech and the published restaurant menu are independent.
## Only the server evaluates a ticket or authorizes a repeat.
signal played(inputs: Array)
signal send_course(lines:Array)
signal repeat_requested
signal defer_requested
signal ids_requested
const UI=preload("res://scripts/atlas_ui.gd")
const Picture=preload("res://scripts/menu_picture.gd")
const Voice=preload("res://scripts/guest_voice.gd")
const Seat=preload("res://scripts/serving_diner.gd")
const Greeting=preload("res://scripts/greeting_round.gd")
const Course=preload("res://scripts/course_draft.gd")
const INK:=Color("103e5d")
const GREEN:=Color("007d7f")
const MID:=Color("496c80")
const PALE:=Color("e3f2f6")
const WHITE:=Color("fbfeff")
const GOLD:=Color("ffcd75")
const MINT:=Color("b6eedc")
const LIME:=Color("bbee68")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const PARTS:={"drink":"drink","refill":"refill","starter":"appetizer","main":"main course","side":"side","dessert":"dessert"}
const CATEGORIES:={"drinks":"Drinks","appetizers":"Appetizers","entrees":"Entrées","sides":"Sides","desserts":"Desserts"}
const CATEGORY:={"drink":"drinks","refill":"drinks","starter":"appetizers","main":"entrees","side":"sides","dessert":"desserts"}
const LAST_FADE_MS:=620.
const AS_SERVED:="As served"

class Diner:
	extends "res://scripts/career_portrait.gd"
	var gesture: String
	var since:=0.
	var wary:=false
	func react(kind: String) -> void:
		gesture=kind
		since=elapsed
	func _process(delta: float) -> void:
		super._process(delta)
		if actor:actor.rotation.y=(-.43 if wary else .07)+sin(elapsed*.65)*.035
		if actor and gesture:actor.react(gesture,elapsed-since)

var order: Dictionary
var instruction: String
var diner: Diner
var greeting: Greeting
var response_title: Label
var choices: Array[Button]=[]
var modifiers: Array[Button]=[]
var send: Button
var check_ids: Button
var needs_ids:=false
var laugh: Button
var laugh_meter: ColorRect
var laugh_result: Label
var speech: Panel
var quote: Label
var words: PackedStringArray
var spoken: Array[Label]=[]
var speaker: Voice
var cadence:=0.
var time_bar: ColorRect
var start_ms:=-1
var laugh_ms:=-1
var item:=-1
var change:=-1
var listening:=false
var finished:=false
var menu: Array=[]
var tabs: Dictionary={}
var items: GridContainer
var options: GridContainer
var detail_label: Label
var table_number: LineEdit
var repeat_button: Button
var later: Button
var pending:=false
var deferred:=false
var can_defer:=false
var notes_only:=false
var repeat_hint: Label
var ticket_label:Label
var eye_contact_ms:=0
var eye_label:Label
var eye_badge:Panel
var eye_last_ms:=0
var eye_tracking:=false
var eye_looking:=false
static var eye_icon:ImageTexture
static var eye_owner:=0
var paired:=false
var pair:Dictionary={}
var section:=""
var saved_scroll:Dictionary={}
var course:Course
var tableside

func configure_course(snapshot:Dictionary,draft:Dictionary) -> void:
	if not course:return
	UI.place(self,course,Rect2(Vector2.ZERO,size))
	course.setup(self,snapshot,draft)

func panel(parent: Control,rect: Rect2,tint: Color,radius:=25) -> Panel:
	var box:=Panel.new()
	box.mouse_filter=MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel",UI.box(tint,Color.TRANSPARENT,radius))
	UI.place(parent,box,rect)
	return box

func button(rect: Rect2,caption: String,call: Callable,pt:=19) -> Button:
	var b:=UI.button(self,rect,caption,call,pt)
	b.focus_mode=FOCUS_NONE
	for mode in ["font_color","font_hover_color","font_pressed_color"]:b.add_theme_color_override(mode,INK)
	b.add_theme_color_override("font_disabled_color",MID)
	UI.skin(b,PALE,Color.TRANSPARENT,Color("d2efed"),20)
	return b

func setup(data: Dictionary,style: Dictionary) -> void:
	order=data
	deferred=order.get("deferredOrder",false)
	notes_only=order.get("notesOnly",false)
	can_defer=notes_only or order.get("canDefer",false)
	if order.part!="tone" and order.get("courseSeats") and not notes_only:
		course=Course.new()
		can_defer=not deferred
	needs_ids=order.get("verifyIds",false)
	clip_contents=true
	set_process(false)
	set_process_input(false)
	if not tableside:portrait(style)
	if order.part=="tone":
		instruction="Choose two lines."
		greeting=Greeting.new()
		UI.place(self,greeting,Rect2(401,0,551,460))
		greeting.setup(self,order.greeting)
		choices=greeting.choices
		greeting.completed.connect(func(picks:Array):
			finished=true
			played.emit(picks))
		return
	instruction="Enter their "+PARTS[order.part]+"."
	if notes_only:instruction=Bindings.hint("Press N to type notes. Send the order from the POS.")
	elif deferred:instruction="Enter the "+PARTS[order.part]+" from your notes."
	if tableside:
		tableside.build_entry(self)
	else:show_menu()
	laugh=button(Rect2(18,353,209,74),"Laugh   ·   Space",join_in,18)
	laugh.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
	laugh.hide()
	UI.skin(laugh,GOLD,INK,Color("ffe49d"),29)
	UI.block(laugh,Rect2(24,56,161,4),Color("edb153"))
	laugh_meter=UI.block(laugh,Rect2(24,56,161,4),INK)
	laugh_result=UI.text(self,Rect2(18,351,209,74),"",16,GREEN,740,CENTER)
	speech=panel(self,Rect2(258,4,694,78),PALE,22)
	var tail:=Polygon2D.new()
	tail.color=PALE
	tail.polygon=PackedVector2Array([Vector2(3,30),Vector2(-16,48),Vector2(3,53)])
	speech.add_child(tail)
	quote=UI.text(speech,Rect2(20,2,654,67),"",18,INK,700,CENTER)
	quote.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	time_bar=UI.block(speech,Rect2(20,70,654,4),GREEN)
	if tableside:
		tableside.place_speech(self,tail)
		if deferred:return
		await tableside.ready_to_listen
		if not is_visible_in_tree() or finished:return
	if order.seen:
		_end_speech()
		return
	# Let the reaction register before the first drink. Measure from the
	# first displayed words, independent of the server's tick and latency.
	if not tableside and order.part=="drink" and order.reaction:
		quote.text=order.reaction
		if diner:diner.react({"They light up.":"proud","They look away.":"turn"}.get(order.reaction,"nod"))
		await get_tree().create_timer(.8).timeout
		if not is_inside_tree() or not is_visible_in_tree() or finished:return
	_start_speech()
	if not deferred and order.line and int(order.readMs)>0:_start_eye_contact()

func _start_eye_contact() -> void:
	# Use a separate cursor shape so menu buttons and text fields keep their
	# normal pointers, even when the player opens the notepad over an order.
	if not eye_icon:
		var icon:=Image.new()
		icon.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="36" height="26"><path d="M2 13 Q18 -8 34 13 Q18 34 2 13 Z" fill="#fbfeff" stroke="#103e5d" stroke-width="2.5"/><circle cx="18" cy="13" r="8.5" fill="#10b7a7"/><circle cx="18" cy="13" r="5" fill="#103e5d"/><circle cx="15.5" cy="10.5" r="2.5" fill="white"/></svg>')
		eye_icon=ImageTexture.create_from_image(icon)
	eye_owner=get_instance_id()
	Input.set_custom_mouse_cursor(eye_icon,Input.CURSOR_HELP,Vector2(18,13))
	speech.mouse_filter=MOUSE_FILTER_STOP
	speech.focus_mode=FOCUS_CLICK
	eye_badge=panel(self,Rect2(24,234,197,33),Color("092c40ed"),17)
	var icon:=TextureRect.new()
	icon.mouse_filter=MOUSE_FILTER_IGNORE
	icon.texture=eye_icon
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	UI.place(eye_badge,icon,Rect2(11,7,26,19))
	eye_label=UI.text(eye_badge,Rect2(36,0,151,33),"Eye contact  +0%",15,MINT,780,CENTER)
	if tableside:tableside.place_eye(self)
	eye_tracking=true
	tree_exiting.connect(_stop_eye_contact,CONNECT_ONE_SHOT)
	visibility_changed.connect(_stop_eye_contact,CONNECT_ONE_SHOT)

func _stop_eye_contact() -> void:
	if not eye_tracking:return
	eye_tracking=false
	eye_looking=false
	speech.mouse_filter=MOUSE_FILTER_IGNORE
	speech.mouse_default_cursor_shape=CURSOR_ARROW
	if eye_owner==get_instance_id():
		Input.set_custom_mouse_cursor(null,Input.CURSOR_HELP)
		eye_owner=0
	if not eye_contact_ms:eye_badge.hide()

func _eye_contact(ms:int,duration:int) -> void:
	# Credit only the preceding interval. Moving into the speech bubble at
	# the very end can't claim the elapsed time. Repeats never restart this.
	var sample:=clampi(ms,eye_last_ms,duration)
	var attending:bool=not tableside or tableside.attending()
	if eye_looking and attending:
		var before:=roundi(10.*eye_contact_ms/duration)
		eye_contact_ms+=sample-eye_last_ms
		var bonus:=roundi(10.*eye_contact_ms/duration)
		if bonus!=before:eye_label.text="Eye contact  +%d%%"%bonus
	eye_last_ms=sample
	var focus:=get_viewport().gui_get_focus_owner()
	var available:bool=not (focus is TextEdit or focus is LineEdit) and not pending and \
		attending and \
		(get_window().has_focus() or DisplayServer.get_name()=="headless")
	if tableside:eye_badge.visible=attending
	speech.mouse_default_cursor_shape=CURSOR_HELP if available else CURSOR_ARROW
	var hovered:=get_viewport().gui_get_hovered_control()
	if tableside:tableside.face_hit.mouse_default_cursor_shape=speech.mouse_default_cursor_shape
	var looking:bool=available and (hovered==speech or (tableside and hovered==tableside.face_hit))
	if looking!=eye_looking:
		eye_looking=looking
		eye_label.add_theme_color_override("font_color",LIME if looking else MINT)
		eye_badge.add_theme_stylebox_override("panel",UI.box(Color("07565b") if looking else Color("092c40ed"),LIME if looking else Color.TRANSPARENT,17))

func _start_speech() -> void:
	if tableside:tableside.focus.set_speaking(true)
	start_ms=-1
	repeat_button.disabled=true
	quote.text=""
	quote.hide()
	speaker=Voice.new()
	add_child(speaker)
	if not speaker.prepare(order):
		speaker.free()
		speaker=null
	else:
		visibility_changed.connect(_silence,CONNECT_ONE_SHOT)
	prepare_words()
	listening=true
	set_process(true)
	set_process_input(true)

func _silence() -> void:
	if speaker:speaker.stop()

func _end_speech() -> void:
	listening=false
	_stop_eye_contact()
	if speaker:
		_silence()
		speaker.queue_free()
		speaker=null
	if visibility_changed.is_connected(_silence):visibility_changed.disconnect(_silence)
	words.clear()
	for word in spoken:
		word.hide()
		word.queue_free()
	spoken.clear()
	time_bar.size.x=0
	quote.text=instruction if deferred else "Click the portrait to ask again   ·   −2 satisfaction"
	if order.get("practice"):quote.text="Click the portrait to hear the order again."
	if tableside:tableside.end_speech(self)
	quote.show()
	repeat_button.disabled=deferred or pending

func replay(line:Dictionary) -> void:
	if finished:return
	_stop_eye_contact()
	order=order.merged(line,true)
	order.seen=false
	order.laughAtMs=0
	laugh.hide()
	laugh_result.text=""
	repeat_hint.show()
	set_pending(false)
	if tableside:tableside.begin_repeat(self)
	_start_speech()

func prepare_words() -> void:
	# Reserve each word's place so the remaining words never jump on wrap
	# or slide backwards when the beginning of the sentence disappears.
	words=("“"+str(order.line).strip_edges()+"”").split(" ",false)
	var tail:=minf(LAST_FADE_MS,float(order.readMs)*.65)
	cadence=(float(order.readMs)-tail)/words.size()
	var face:=UI.font(760,true)
	var x:=0.
	var y:=0.
	var gap:=face.get_string_size(" ",HORIZONTAL_ALIGNMENT_LEFT,-1,26).x
	for word in words:
		var w:=ceilf(face.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,26).x)
		if x+w>650.:
			x=0.
			y+=34.
		var label:=UI.text(speech,Rect2(20+x,y,w+4,34),"",26,INK,760,HORIZONTAL_ALIGNMENT_LEFT,true)
		label.add_theme_font_override("font",face)
		label.hide()
		spoken.append(label)
		x+=w+gap
	# At most two adjacent words are visible, so two rows are sufficient.
	for label in spoken:label.position.y=18.-minf(y,34.)*.5+fmod(label.position.y,68.)

func speak(ms: int) -> void:
	# The last word has its own tail. Earlier words overlap for less than
	# one beat, so the reader sees at most a pair, even on the longest line.
	if speaker:speaker.at_time(ms)
	for i in spoken.size():
		var start:=speaker.word_starts[i] if speaker else i*cadence
		var age:=ms-start
		var last:=i==spoken.size()-1
		var beat:=cadence
		var fade:=float(order.readMs)-words.size()*cadence if last else cadence*.87
		if speaker:
			if last:
				beat=minf(cadence,(float(order.readMs)-start)*.6)
				fade=float(order.readMs)-start-beat
			else:
				beat=speaker.word_starts[i+1]-start
				var following:=speaker.word_starts[i+2] if i+2<spoken.size() else float(order.readMs)
				fade=minf(cadence,following-speaker.word_starts[i+1])*.87
		var word:=spoken[i]
		if age<0. or age>=beat+fade:
			if word.visible:
				word.text=""
				word.hide()
			continue
		if not word.visible:
			word.text=words[i]
			word.show()
		word.modulate.a=smoothstep(0.,minf(60.,beat*.2),age)*(1.-smoothstep(beat,beat+fade,age))

func portrait(style: Dictionary) -> void:
	var greeting_view:bool=order.part=="tone"
	var tile:=panel(self,Rect2(5,13,372 if greeting_view else 235,435),INK,30)
	if greeting_view:panel(tile,Rect2(16,24,340,340),Color("246482"),170)
	else:panel(tile,Rect2(10,55,215,215),Color("246482"),108)
	var guest:Dictionary=order.get("speaker",{})
	if not greeting_view:UI.text(tile,Rect2(11,2,213,47),guest.get("label","Guest"),18,GOLD,820,CENTER)
	if not guest.is_empty() and not greeting_view:
		var bench:=Control.new()
		bench.mouse_filter=MOUSE_FILTER_IGNORE
		UI.place(tile,bench,Rect2(3,264,229,51))
		var diners:Array=order.get("diners",[])
		if diners.is_empty():diners=[guest]
		bench.draw.connect(func():
			var gap:=minf(47.,217./diners.size())
			for i in diners.size():
				var point:=Vector2(114.5+gap*(i-.5*(diners.size()-1)),25)
				var active:bool=diners[i].seat==guest.seat
				if active:bench.draw_circle(point,22.,GOLD,true,-1,true)
				Seat.draw(bench,point,diners[i],.47 if active else .32))
		bench.z_index=1
	diner=Diner.new()
	UI.place(tile,diner,Rect2(5,6,362,417) if greeting_view else Rect2(4,48,227,273))
	if not guest.is_empty():style=style.merged({"primary":str(guest.color).trim_prefix("#")},true)
	var outfit: Dictionary={"creator":style,"accessories":["earring-pair"] if style.get("earrings") else []}
	diner.setup(outfit)
	var camera:=diner.surface.get_camera_3d()
	camera.size=.59 if greeting_view else .79
	camera.position.y=1.81 if greeting_view else 1.76
	if greeting_view:return
	var feedback: String=order.get("reaction","")
	diner.wary=feedback=="They look away."
	var accent:=MINT if feedback=="They light up." else Color("ffbfa8") if feedback=="They look away." else PALE
	var card:=panel(tile,Rect2(8,315,219,112),accent,24)
	var tone: String=order.get("tone","")
	var heading:="FIRST IMPRESSION" if order.has("rapport") else tone.to_upper()+" GREETING" if tone else "UP NEXT"
	response_title=UI.text(card,Rect2(6,10,207,33),heading,15,INK,850,CENTER)
	repeat_hint=UI.text(card,Rect2(6,39,207,61),feedback if feedback else "Choose a greeting",17,INK,750,CENTER)
	repeat_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	repeat_button=button(Rect2(5,13,235,435),"",_repeat)
	UI.skin(repeat_button,Color.TRANSPARENT,Color.TRANSPARENT,Color("7ee6d125"),30)
	repeat_button.disabled=true
	repeat_button.visible=not deferred
	repeat_button.tooltip_text="Replay practice order" if order.get("practice") else "Ask again  ·  −2 satisfaction"
	var response:String={
		"They light up.":"Their favorite tone.",
		"They nod politely.":"They’re neutral about this tone.",
		"They look away.":"They dislike this tone."
	}.get(feedback,feedback if feedback else "Taking the order")
	if order.has("rapport"):response=feedback
	repeat_hint.text=response
	repeat_button.mouse_entered.connect(func():
		if not repeat_button.disabled:repeat_hint.text="Replay order" if order.get("practice") else "Ask again\n−2 satisfaction")
	repeat_button.mouse_exited.connect(func():repeat_hint.text=response)

func _process(_delta: float) -> void:
	if finished or not is_visible_in_tree():return
	if start_ms<0:start_ms=Time.get_ticks_msec()
	_update_line(Time.get_ticks_msec()-start_ms)

func _update_line(ms:int) -> void:
	if listening:
		var duration:=maxi(1,int(order.readMs))
		if eye_tracking:_eye_contact(ms,duration)
		var remaining:=clampf(1.-float(ms)/duration,0.,1.)
		time_bar.size.x=(speech.size.x-40.)*remaining
		speak(ms)
		if tableside:tableside.position_words(self)
		if ms>=duration:_end_speech()
	if int(order.laughAtMs)>0 and laugh_ms<0:
		if in_window(ms):
			if not laugh.visible:
				laugh.show()
				repeat_hint.hide()
				if diner:diner.react("proud")
				get_tree().call_group("rro_audio","play_effect","paper")
			laugh.pivot_offset=laugh.size*.5
			laugh.scale=Vector2.ONE*(1.+.037*sin(ms*.018))
			laugh_meter.size.x=161.*(1.-float(ms-int(order.laughAtMs))/int(order.laughWindowMs))
		elif laugh.visible:
			laugh.hide()
			laugh_result.text="The moment passed."
			laugh_result.add_theme_color_override("font_color",MID)
			_restore_hint()
	if not listening and (laugh_ms>=0 or int(order.laughAtMs)==0 or ms>=order.laughAtMs+order.laughWindowMs):
		set_process(false)
		set_process_input(false)

func in_window(ms: int) -> bool:
	return int(order.laughAtMs)>0 and ms>=order.laughAtMs and ms<order.laughAtMs+order.laughWindowMs

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not laugh.visible:return
	if tableside and tableside.editing():return
	var focus:=get_viewport().gui_get_focus_owner()
	if focus is TextEdit or focus is LineEdit:return
	if event is InputEventKey and event.keycode==KEY_SPACE and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		join_in()

func join_in() -> void:
	var ms:=Time.get_ticks_msec()-start_ms
	if finished or order.seen or laugh_ms>=0 or not laugh.visible or not in_window(ms):return
	laugh_ms=ms
	if course:course.record_laugh(ms)
	laugh.hide()
	laugh_result.text="You laughed together."
	_restore_hint()
	if diner:diner.react("nod")
	get_tree().call_group("rro_audio","play_effect","credit")

func _restore_hint() -> void:
	var timer:=Timer.new()
	timer.one_shot=true
	add_child(timer)
	timer.timeout.connect(func():
		laugh_result.text=""
		repeat_hint.show()
		timer.queue_free())
	timer.start(.9)

func _repeat() -> void:
	if pending or finished or deferred or repeat_button.disabled:return
	if order.get("practice"):
		repeat_hint.text="Taking the order"
		replay({})
		return
	repeat_hint.text=order.get("reaction","")
	set_pending(true)
	repeat_requested.emit()

func _defer() -> void:
	if pending or finished or needs_ids or not can_defer:return
	set_pending(true)
	defer_requested.emit()

func _check_ids() -> void:
	if pending or finished or not needs_ids:return
	set_pending(true)
	ids_requested.emit()

func ids_checked() -> void:
	needs_ids=false
	order.erase("verifyIds")
	if check_ids:check_ids.hide()
	if send:send.visible=not notes_only
	if later:later.show()
	set_pending(false)

func set_pending(value:bool) -> void:
	pending=value
	repeat_button.disabled=pending or listening or deferred
	if is_instance_valid(later):later.disabled=pending
	if is_instance_valid(check_ids):check_ids.disabled=pending
	_validate()
	if tableside:tableside.refresh_controls()

func show_menu() -> void:
	menu=order.get("menu",[])
	paired=order.get("withSide",false)
	if course:
		instruction="Select a seat and enter the order."
	elif paired and not notes_only:
		instruction="Enter the entrée and side from your notes." if deferred else "Enter the entrée and side."
	# Older servers and offline practice sessions offer a single course.
	if menu.is_empty():
		for i in order.choices.size():
			menu.append({"id":order.ids[i],"label":order.choices[i],"category":CATEGORY[order.part],
				"artId":order.get("artIds",order.ids)[i],"modifiers":order.modifiers})
	var groups:=CATEGORIES.keys().filter(func(category):return menu.any(func(row):return row.category==category))
	if course:groups=["entrees","sides"] if paired else [CATEGORY[order.part]]
	var slot:=700./maxi(groups.size(),1)
	for i in groups.size():
		var key:String=groups[i]
		tabs[key]=button(Rect2(258+i*slot,135 if course else 91,slot-6,40),CATEGORIES[key],browse.bind(key),16)
	# The live activity lends its receipt area to the ticket until it is sent.
	var full:=tableside!=null or size.y>=580
	items=_grid(182 if course else 139,181 if full and not course else 122)
	detail_label=UI.text(self,Rect2(260,321 if full else 264,689,30),"",16,MID,760)
	options=_grid(353 if full else 295,117 if full else 79)
	var left:=12 if full else 258
	var y:=496 if full else 377
	if full:ticket_label=UI.text(self,Rect2(254,477,694,33),"",16,MINT,730,CENTER)
	table_number=_table_field(left,y)
	if course:table_number.hide()
	table_number.text_submitted.connect(func(_text:String):table_number.release_focus())
	if can_defer:
		later=button(Rect2(269,y+14,312,58) if full else Rect2(508,391,212,58),"Finish listening",_defer,18)
		later.tooltip_text=Bindings.hint("Press N to type in your notepad. Enter the order at the POS.")
	send=button(Rect2(612 if can_defer else 269,y+14,324 if can_defer else 667,58) if full else Rect2(730,391,222,58),"Send order",submit,19)
	UI.skin(send,LIME,Color.TRANSPARENT,Color("caf487"),24)
	send.add_theme_stylebox_override("disabled",UI.box(PALE,Color.TRANSPARENT,24))
	if notes_only:
		table_number.hide()
		send.hide()
		later.text="Finish listening" if order.get("courseLast",false) else "Next guest"
		later.tooltip_text=Bindings.hint("Press N to type in your notepad.")
		later.position.x=269.
		later.size.x=667.
		UI.skin(later,LIME,Color.TRANSPARENT,Color("caf487"),24)
	if needs_ids:
		send.hide()
		if later:later.hide()
		check_ids=button(Rect2(269,y+14,667,58) if full else Rect2(508,391,444,58),"Check IDs",_check_ids,19)
		UI.skin(check_ids,GOLD,Color.TRANSPARENT,Color("ffe49d"),24)
	if paired:browse("entrees")
	elif groups:browse(groups[0])
	else:_validate()

func _grid(y:float,height:float) -> GridContainer:
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(self,scroll,Rect2(258,y,694,height))
	var grid:=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",5)
	scroll.add_child(grid)
	return grid

func _table_field(x:float,y:float) -> LineEdit:
	if not notes_only and not course:UI.text(self,Rect2(x,y,220,26),"Table #",15,WHITE if ticket_label else INK,750,CENTER)
	var field:=LineEdit.new()
	field.max_length=3
	field.alignment=HORIZONTAL_ALIGNMENT_CENTER
	field.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER
	field.add_theme_stylebox_override("normal",UI.box(PALE,Color("aac9d2"),14,1))
	field.add_theme_stylebox_override("focus",UI.box(WHITE,GREEN,14,2))
	field.add_theme_font_override("font",UI.font(730))
	field.add_theme_font_size_override("font_size",18)
	field.add_theme_color_override("font_color",INK)
	field.add_theme_color_override("caret_color",INK)
	field.text_changed.connect(func(_value:String):_validate())
	UI.place(self,field,Rect2(x,y+28,220,44))
	return field

func _empty_grid(grid:GridContainer,buttons:Array[Button]) -> void:
	for b in buttons:
		grid.remove_child(b)
		b.queue_free()
	buttons.clear()
	grid.get_parent().scroll_vertical=0

func _tile(grid:GridContainer,action:Callable,height:float) -> Button:
	var b:=UI.button(grid,Rect2(0,0,219,height),"",action,15)
	b.focus_mode=FOCUS_NONE
	b.custom_minimum_size=Vector2(219,height)
	UI.skin(b,PALE,Color.TRANSPARENT,Color("d2efed"),14)
	return b

func browse(category:String) -> void:
	if finished or not tabs.has(category):return
	if table_number.has_focus():table_number.release_focus()
	if section:saved_scroll[section]=items.get_parent().scroll_vertical
	section=category
	_empty_grid(items,choices)
	_empty_grid(options,modifiers)
	item=-1
	change=-1
	for key in tabs:
		if key==category:UI.skin(tabs[key],MINT,GREEN,MINT,19)
		else:UI.skin(tabs[key],PALE,Color.TRANSPARENT,Color("d2efed"),19)
	var spacious:=ticket_label!=null and not course and menu.filter(func(entry):return entry.category==category).size()<=6
	var height:=87 if spacious else 57
	var art:=height-10 if spacious else 49
	for i in menu.size():
		var row:Dictionary=menu[i]
		if row.category!=category:continue
		var b:=_tile(items,choose.bind(i,false),height)
		b.set_meta("item",i)
		choices.append(b)
		UI.place(b,Picture.new(row.get("artId",row.id)),Rect2(5,4,art,art))
		var name_tag:=UI.text(b,Rect2(art+8,1,205-art,height-2),row.label,16,INK,770)
		name_tag.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		b.tooltip_text=row.label
		if notes_only:
			b.disabled=true
			for option in row.modifiers:
				if option!=AS_SERVED:b.tooltip_text+="\n"+option
	detail_label.text="Select an item to see its options." if not notes_only else "Menu preview"
	if saved_scroll.get(category,0):
		# Wait for the new menu to set the scroll range after a shorter tab.
		get_tree().process_frame.connect(_restore_scroll.bind(category),CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	if pair.has(category):
		choose(pair[category].item,false,true)
		return
	_validate()

func _restore_scroll(category:String) -> void:
	if section==category:items.get_parent().scroll_vertical=saved_scroll.get(category,0)

func choose(index:int,detail:bool,restore:=false) -> void:
	if finished or notes_only or pending:return
	if course and (course.seat<1 or (not detail and menu[index].category!=section)):return
	if table_number.has_focus():table_number.release_focus()
	if detail:
		change=index if index!=change else menu[item].modifiers.find(AS_SERVED)
		select(modifiers,change)
	else:
		item=index
		for i in choices.size():
			if choices[i].get_meta("item")==item:select(choices,i)
		_empty_grid(options,modifiers)
		var row:Dictionary=menu[item]
		# The server counts the unmodified dish as an option. Keep the original
		# indices on the buttons so hiding that option never shifts a recipe.
		change=row.modifiers.find(AS_SERVED)
		for i in row.modifiers.size():
			if i==change:continue
			var b:=_tile(options,choose.bind(i,true),35)
			b.set_meta("modifier",i)
			var title:=UI.text(b,Rect2(5,0,209,35),row.modifiers[i],14,INK,750,CENTER)
			title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			b.tooltip_text=row.modifiers[i]
			modifiers.append(b)
		if restore:
			change=pair[section].change
			select(modifiers,change)
		detail_label.text=row.label
		if modifiers:detail_label.text+="   ·   Optional changes" if AS_SERVED in row.modifiers else "   ·   Choose an option"
	if paired and section in ["entrees","sides"]:pair[section]={"item":item,"change":change}
	if course and not restore:course.remember(section,menu[item],change)
	_validate()
	if not restore:get_tree().call_group("rro_audio","play_effect","paper")

func table_info() -> Dictionary:
	if not table_number or order.part=="tone" or not order.has("menu"):return {}
	var number:=table_number.text.strip_edges().trim_prefix("T").trim_prefix("t")
	if not number.is_valid_int() or int(number)<1 or int(number)>999:return {}
	return {"tableNumber":int(number)}

func _validate() -> void:
	if not is_instance_valid(send):return
	if course:
		if course.is_inside_tree():course.refresh()
		else:send.disabled=true
		return
	var missing:=order.has("menu") and table_info().is_empty()
	var complete:=item>=0 and (modifiers.is_empty() or change>=0)
	if paired:
		complete=_complete("entrees") and _complete("sides")
		for key in ["entrees","sides"]:
			tabs[key].text=CATEGORIES[key]+("   ✓" if _complete(key) else "")
		send.text="Send order" if complete else ("Choose a side" if _complete("entrees") else "Choose an entrée")
	send.disabled=notes_only or needs_ids or pending or finished or not complete or missing
	send.tooltip_text="Enter a table number (1–999)." if missing else ""
	if ticket_label:
		ticket_label.text=summary()
		ticket_label.tooltip_text=ticket_label.text
		if paired:
			var pt:=16
			var face:=ticket_label.get_theme_font("font")
			while pt>12 and face.get_string_size(ticket_label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>ticket_label.size.x:pt-=1
			ticket_label.add_theme_font_size_override("font_size",pt)

func _complete(key:String) -> bool:
	return pair.has(key) and (pair[key].change>=0 or menu[pair[key].item].modifiers.is_empty())

func _description(index:int,option:int) -> String:
	var row:Dictionary=menu[index]
	var text:String=row.label
	if option>=0:
		var selected:String=row.modifiers[option]
		if selected!=AS_SERVED:text+="   /   "+selected
	elif row.modifiers:text+="   /   Choose an option"
	return text

func summary() -> String:
	if needs_ids:return "Alcohol   ·   21+"
	if notes_only:return Bindings.hint("Press N to type notes. Enter the order at the POS.")
	if course:return course.summary()
	var details:Array[String]=[]
	if paired:
		for key in ["entrees","sides"]:
			if pair.has(key):details.append(_description(pair[key].item,pair[key].change))
			else:details.append("Choose an entrée" if key=="entrees" else "Choose a side")
	elif item>=0:details.append(_description(item,change))
	else:return ""
	var entry:=table_info()
	if entry:details.push_front("T%d"%entry.tableNumber)
	elif order.has("menu"):details.append("Enter table #")
	return "   /   ".join(details)

func select(group: Array[Button],index: int) -> void:
	for i in group.size():
		var b:=group[i]
		if index==b.get_meta("modifier",i):
			UI.skin(b,MINT,GREEN,MINT,20)
			for key in ["normal","hover","pressed"]:b.add_theme_stylebox_override(key,UI.box(MINT,GREEN,20,3))
		else:UI.skin(b,PALE,Color.TRANSPARENT,Color("d2efed"),20)

func submit() -> void:
	if notes_only or needs_ids:return
	if finished or pending:return
	if course:
		var lines:=course.course_lines()
		if not lines:return
		set_pending(true)
		get_tree().call_group("rro_audio","play_effect","paper")
		send_course.emit(lines)
		return
	if paired:
		if not _complete("entrees") or not _complete("sides"):return
	elif item<0 or (not modifiers.is_empty() and change<0):return
	if order.part!="tone" and order.has("menu") and table_info().is_empty():return
	finished=true
	if order.get("practice"):
		if listening:_end_speech()
		quote.text=summary()
		repeat_button.disabled=true
		table_number.editable=false
		for tab in tabs.values():tab.disabled=true
	set_process(false)
	set_process_input(false)
	for b in choices+modifiers:b.disabled=true
	if send:send.disabled=true
	if laugh:laugh.hide()
	get_tree().call_group("rro_audio","play_effect","paper")
	if paired:
		played.emit([menu[pair.entrees.item].id,pair.entrees.change,laugh_ms,menu[pair.sides.item].id,pair.sides.change])
		return
	var selected:Variant=menu[item].id if order.part!="tone" and order.has("menu") else item
	played.emit([selected,change,laugh_ms])

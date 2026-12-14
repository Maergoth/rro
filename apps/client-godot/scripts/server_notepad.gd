extends Control
## A local player's scratchpad. Never populate this from tickets or speech.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("113b56")
const TEAL:=Color("00777a")
const CREAM:=Color("fff8de")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const SIZE:=Vector2(360,670)
const SHEET:=Rect2(13,106,334,475)
const RULE:=28
var path: String
var pages: Array=[[]]
var page:=0
var torn: Dictionary={}
var paper:=Control.new()
var counter: Label
var status: Label
var hint: Label
var previous: Button
var following: Button
var add: Button
var tear: Button
var undo: Button
var save_delay:=Timer.new()
var dirty:=false
var face:=UI.font(640)

func setup(game) -> void:
	size=SIZE
	position=Vector2(1210,108)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var id: String=str(game.bootstrap.character.id)
	path="user://notepad-"+id.sha256_text()+".json"
	_restore()
	save_delay.one_shot=true
	add_child(save_delay)
	save_delay.timeout.connect(flush)
	UI.text(self,Rect2(24,9,175,47),"Notepad",29,CREAM,800,HORIZONTAL_ALIGNMENT_LEFT,true)
	status=UI.text(self,Rect2(178,15,108,36),"",14,Color("b6f0d6"),670,HORIZONTAL_ALIGNMENT_RIGHT)
	var close_button:=UI.button(self,Rect2(301,12,39,39),"",close,17)
	UI.skin(close_button,Color("28566d"),Color.TRANSPARENT,TEAL,19)
	UI.mark(close_button,"close",10,10,19,CREAM)
	close_button.tooltip_text="Close notepad  ·  N or Esc"
	previous=_nav(18,"left",-1)
	following=_nav(151,"right",1)
	counter=UI.text(self,Rect2(59,67,92,35),"",16,INK,780,CENTER)
	add=UI.button(self,Rect2(209,67,127,34),"+ New page",_add_page,15)
	UI.skin(add,TEAL,Color.TRANSPARENT,Color("00978c"),16)
	UI.place(self,paper,SHEET)
	paper.clip_contents=true
	paper.mouse_default_cursor_shape=Control.CURSOR_IBEAM
	paper.gui_input.connect(_write)
	hint=UI.text(paper,Rect2(25,28,294,28),"Click anywhere to start a note.",17,Color("697476"),540)
	tear=UI.button(self,Rect2(21,605,147,43),"Tear out",_tear_page,16)
	UI.skin(tear,Color("8f4335"),Color.TRANSPARENT,Color("af5041"),21)
	undo=UI.button(self,Rect2(191,605,147,43),"Undo tear",_undo_tear,16)
	UI.skin(undo,Color("316788"),Color.TRANSPARENT,TEAL,21)
	_load_page()

func _nav(x: int,symbol: String,direction: int) -> Button:
	var button:=UI.button(self,Rect2(x,67,39,34),"",_flip.bind(direction),17)
	UI.skin(button,INK,Color.TRANSPARENT,TEAL,16)
	UI.mark(button,symbol,10,7,19,CREAM)
	button.tooltip_text="Previous page" if direction<0 else "Next page"
	return button

func _draw() -> void:
	var backing:=UI.box(INK,Color("477386"),23,2)
	backing.shadow_size=8
	backing.shadow_color=Color("07162433")
	draw_style_box(backing,Rect2(Vector2.ZERO,SIZE))
	draw_style_box(UI.box(Color("dbb98d"),Color.TRANSPARENT,9),Rect2(11,65,338,532))
	draw_style_box(UI.box(CREAM,Color.TRANSPARENT,9),Rect2(11,59,338,533))
	for i in 12:
		var p:=Vector2(30+i*27,58)
		draw_circle(p+Vector2(0,5),3,INK)
		draw_line(p-Vector2(0,4),p+Vector2(0,5),Color("89b4c0"),3,true)
	for i in 17:
		var y:=132+i*RULE
		draw_line(Vector2(12,y),Vector2(348,y),Color("abcacf"),1)
	draw_line(Vector2(33,106),Vector2(33,590),Color("dd8b80"),1)

func _restore() -> void:
	if not FileAccess.file_exists(path):return
	var data=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("pages") is Array:return
	var valid: Array=[]
	for entries in data.pages:
		if not entries is Array:continue
		var notes: Array=[]
		for note in entries:
			if not note is Dictionary or not note.get("text") is String or note.text.is_empty():continue
			if not (note.get("x") is float or note.get("x") is int):continue
			if not (note.get("y") is float or note.get("y") is int):continue
			notes.append({"x":clampf(note.x,1.,SHEET.size.x-50.),"y":clampf(note.y,0.,SHEET.size.y-RULE),"text":note.text})
		valid.append(notes)
	if not valid.is_empty():
		pages=valid
		page=clampi(int(data.get("page",0)),0,pages.size()-1)

func _schedule() -> void:
	dirty=true
	status.text=""
	save_delay.start(.25)
	_buttons()

func flush() -> void:
	# TextEdit can defer text_changed until the end of a frame. Capture a
	# final keystroke even when a shift change removes this UI immediately.
	for child in paper.get_children():
		if child is TextEdit:
			var entry: Dictionary=child.get_meta("entry")
			if child.text!=entry.text:
				entry.text=child.text
				dirty=true
	if not dirty:return
	var clean: Array=[]
	for entries in pages:
		clean.append(entries.filter(func(note):return not note.text.is_empty()))
	var file:=FileAccess.open(path+".new",FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"page":page,"pages":clean}))
		file.flush()
		var error:=file.get_error()
		file.close()
		if error==OK and DirAccess.rename_absolute(path+".new",path)==OK:
			dirty=false
			status.text="Saved locally"
			return
	status.text="Save failed"

func _exit_tree() -> void:
	flush()

func _buttons() -> void:
	var empty: bool=not pages[page].any(func(note):return not note.text.is_empty())
	hint.visible=empty and not paper.get_children().any(func(child):return child is TextEdit and child.has_focus())
	counter.text="%d  /  %d"%[page+1,pages.size()]
	previous.disabled=page==0
	following.disabled=page+1>=pages.size()
	tear.disabled=empty and pages.size()==1
	undo.disabled=torn.is_empty()

func _load_page() -> void:
	for child in paper.get_children():
		if child is TextEdit:
			paper.remove_child(child)
			child.queue_free()
	for note in pages[page]:
		if not note.text.is_empty():_editor(note)
	_buttons()

func _change_page(to: int) -> void:
	flush()
	page=to
	_load_page()
	_schedule()
	flush()
	get_tree().call_group("rro_audio","play_effect","paper")

func _flip(direction: int) -> void:
	_change_page(clampi(page+direction,0,pages.size()-1))

func _add_page() -> void:
	pages.append([])
	_change_page(pages.size()-1)

func _tear_page() -> void:
	torn={"index":page,"entries":pages.pop_at(page),"last":pages.is_empty()}
	if pages.is_empty():pages.append([])
	_change_page(mini(page,pages.size()-1))

func _undo_tear() -> void:
	if torn.is_empty():return
	if torn.last and not pages[0].any(func(note):return not note.text.is_empty()):pages.pop_front()
	var index: int=torn.index
	pages.insert(index,torn.entries)
	torn={}
	_change_page(index)

func _write(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed):return
	var note:={"x":clampf(event.position.x,1.,SHEET.size.x-50.),
		"y":clampf(floorf(event.position.y/RULE)*RULE,0.,SHEET.size.y-RULE),"text":""}
	pages[page].append(note)
	var edit:=_editor(note)
	edit.grab_focus()
	hint.hide()
	paper.accept_event()

func _editor(note: Dictionary) -> TextEdit:
	var edit:=TextEdit.new()
	edit.set_meta("entry",note)
	edit.add_theme_font_override("font",face)
	edit.add_theme_font_size_override("font_size",18)
	edit.add_theme_color_override("font_color",INK)
	edit.add_theme_color_override("caret_color",TEAL)
	edit.add_theme_color_override("selection_color",Color("87dace"))
	edit.add_theme_color_override("font_selected_color",INK)
	edit.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	edit.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	edit.add_theme_constant_override("line_spacing",maxi(0,RULE-roundi(face.get_height(18))))
	edit.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	edit.scroll_smooth=false
	edit.text=note.text
	UI.place(paper,edit,Rect2(note.x,note.y,50,RULE))
	_fit(edit,note)
	edit.text_changed.connect(func():
		note.text=edit.text
		_fit(edit,note)
		_schedule())
	edit.focus_exited.connect(func():
		if edit.is_inside_tree() and edit.text.is_empty():
			pages[page].erase(note)
			edit.queue_free()
			_buttons.call_deferred())
	return edit

func _fit(edit: TextEdit,note: Dictionary) -> void:
	# Minimize the hit area of a short note so two columns can share a line.
	var width:=50.
	for line in note.text.split("\n"):
		width=maxf(width,face.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+12.)
	edit.size.x=minf(width,SHEET.size.x-note.x)
	edit.size.y=minf(maxi(1,edit.get_total_visible_line_count())*RULE,SHEET.size.y-note.y)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey and event.pressed and not event.echo):return
	var focused:=get_viewport().gui_get_focus_owner()
	if focused is TextEdit or focused is LineEdit:
		if not is_ancestor_of(focused) or event.keycode!=KEY_ESCAPE:return
		focused.release_focus()
	elif event.keycode in [KEY_N,KEY_ESCAPE]:
		close()
	else:return
	get_viewport().set_input_as_handled()

func close() -> void:
	flush()
	hide()
	queue_free()

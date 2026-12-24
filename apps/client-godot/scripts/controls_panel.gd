extends Control
signal dismissed
const UI=preload("res://scripts/atlas_ui.gd")
const Bindings=preload("res://scripts/control_bindings.gd")
const CREAM:=Color("fff5dc")
const DIM:=Color("a2cdcb")
const GOLD:=Color("ffcc79")
const EDGE:=Color("407176")
const DEFAULT_HINT:="Choose a key to change it. Changes save immediately on this device."

var config_path:String=Bindings.FILE
var buttons:={}
var hint:Label
var reset:Button
var done:Button
var cancel:Button
var confirm:Button
var selected:=0
var proposal:={}

func _ready() -> void:
	mouse_filter=MOUSE_FILTER_STOP
	UI.block(self,Rect2(0,0,1600,900),Color("04191eef"))
	var card:=Panel.new()
	UI.place(self,card,Rect2(190,42,1220,816))
	card.add_theme_stylebox_override("panel",UI.box(Color("0b3038"),EDGE,39,2))
	UI.text(card,Rect2(44,20,320,64),"Controls",42,CREAM,770,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(card,Rect2(360,23,810,30),"Arrow keys also move    ·    Tab opens the header    ·    Esc goes back",18,CREAM,570,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(card,Rect2(360,53,810,26),"Y accepts rides    ·    F8 mutes sound    ·    Ctrl + S saves building edits",17,DIM,540,HORIZONTAL_ALIGNMENT_RIGHT)
	var order:Array=Bindings.ACTIONS.keys()
	var rows:=ceili(order.size()*.5)
	var stride:=mini(47,floori(520./rows))
	for col in 2:
		var x:=45+col*585
		UI.text(card,Rect2(x,88,315,38),["Movement & actions","Menus & shortcuts"][col],23,GOLD,720)
		UI.text(card,Rect2(x+314,88,93,38),"Default",16,DIM,600,HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(card,Rect2(x+418,88,122,38),"Key",16,DIM,600,HORIZONTAL_ALIGNMENT_CENTER)
		for row in mini(rows,order.size()-rows*col):
			var action:int=order[rows*col+row]
			var y:=132+row*stride
			UI.block(card,Rect2(x,y-3,540,1),Color("32575c"))
			UI.text(card,Rect2(x,y,314,stride-3),Bindings.ACTIONS[action][1],19,CREAM,620)
			UI.text(card,Rect2(x+314,y,93,stride-3),Bindings.label(action),18,DIM,620,HORIZONTAL_ALIGNMENT_CENTER)
			var button:=UI.button(card,Rect2(x+418,y+1,122,stride-5),"",capture.bind(action),19)
			buttons[action]=button
	UI.block(card,Rect2(45,652,1130,1),EDGE)
	hint=UI.text(card,Rect2(45,661,1130,53),DEFAULT_HINT,19,CREAM,570)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	reset=UI.button(card,Rect2(45,724,245,56),"Restore defaults",ask_reset,19)
	done=UI.button(card,Rect2(932,724,243,56),"Done",back,21)
	UI.primary(done)
	cancel=UI.button(card,Rect2(698,724,216,56),"Cancel",back,19)
	confirm=UI.button(card,Rect2(932,724,243,56),"",apply_proposal,19)
	UI.primary(confirm)
	refresh()
	buttons[KEY_W].grab_focus()

func refresh() -> void:
	var busy:=selected!=0 or not proposal.is_empty()
	for action in buttons:
		var button:Button=buttons[action]
		button.disabled=busy
		var active:bool=selected==action
		var changed:bool=Bindings.keys.get(action,action)!=action
		button.text="Press key…" if active and proposal.is_empty() else Bindings.shortcut(action)
		button.tooltip_text="%s  ·  %s"%[Bindings.ACTIONS[action][1],button.text]
		UI.skin(button,Color("11695e") if active or changed else Color("214a50"),GOLD if active else EDGE,Color("38656c"),16)
		button.add_theme_color_override("font_disabled_color",GOLD if active else DIM)
	reset.visible=not busy
	done.visible=not busy
	cancel.visible=busy
	confirm.visible=not proposal.is_empty()
	if busy:cancel.grab_focus()

func capture(action:int) -> void:
	selected=action
	hint.text="Press a letter or F1–F7 for %s. Esc cancels."%Bindings.ACTIONS[action][1]
	if selected==KEY_SHIFT:hint.text="Press Shift, a letter or F1–F7 to sprint. Esc cancels."
	if selected==KEY_SPACE:hint.text="Press Space, a letter or F1–F7 for the handbrake. Esc cancels."
	refresh()

func ask_reset() -> void:
	proposal=Bindings.defaults()
	hint.text="Restore the default keys for every action?"
	confirm.text="Restore all"
	refresh()

func propose(key:int) -> void:
	if not Bindings.allowed(key) or (key in [KEY_SHIFT,KEY_SPACE] and selected!=key):
		hint.text="That key is reserved. Choose a letter other than Y or F1–F7. Esc cancels."
		return
	var mapping:Dictionary=Bindings.keys.duplicate() if Bindings.keys else Bindings.defaults()
	var old:int=mapping[selected]
	if key==old:
		back()
		return
	var other=mapping.find_key(key)
	mapping[selected]=key
	if other!=null:
		if old in [KEY_SHIFT,KEY_SPACE]:
			hint.text="That key is taken. Pick an unused key. Esc cancels."
			return
		mapping[other]=old
		hint.text="%s uses %s. Swap with %s (%s)?"%[Bindings.ACTIONS[other][1],Bindings.label(key),Bindings.ACTIONS[selected][1],Bindings.label(old)]
		confirm.text="Swap keys"
		proposal=mapping
		refresh()
	else:
		proposal=mapping
		apply_proposal()

func apply_proposal() -> void:
	var changed:=selected
	var error:=Bindings.save(proposal,config_path)
	back()
	if error!=OK:hint.text="Couldn’t save the keys. Your previous controls are still active."
	elif changed:hint.text="%s now uses %s. Saved."%[Bindings.ACTIONS[changed][1],Bindings.shortcut(changed)]
	else:hint.text="Default keys restored."

func back() -> void:
	if not selected and proposal.is_empty():
		dismissed.emit()
		return
	var last:Button=buttons.get(selected,reset)
	selected=0
	proposal={}
	hint.text=DEFAULT_HINT
	refresh()
	last.grab_focus()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and (selected or proposal):back()

func _input(event:InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey and event.pressed):return
	if event.keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if not event.echo:back()
	elif selected and proposal.is_empty():
		get_viewport().set_input_as_handled()
		if event.echo:return
		if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or (event.shift_pressed and event.keycode!=KEY_SHIFT):
			hint.text="Choose one key without modifiers. Esc cancels."
			return
		propose(Bindings.physical(event))

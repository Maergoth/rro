extends ColorRect
## Keep drawing, focus and hit testing in the same viewport as the editor.
const UI = preload("res://scripts/atlas_ui.gd")
const INK := Color("103e5d")
const PAPER := Color("fbfeff")

signal confirmed
signal canceled
var cancel_button: Button
var discard_button: Button
var close_button: Button
var previous_focus: Control
var title:="Leave the creator?":
	set(value):
		title=value
		if heading:heading.text=value
var heading:Label

func _ready() -> void:
	hide()
	color=Color("062942a6")
	z_index=100
	mouse_filter=MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel:=Panel.new()
	var style:=UI.box(PAPER,Color.TRANSPARENT,32)
	style.shadow_color=Color("06294244")
	style.shadow_size=22
	style.shadow_offset=Vector2(0,10)
	panel.add_theme_stylebox_override("panel",style)
	add_child(panel)
	panel.set_anchors_preset(PRESET_CENTER)
	panel.size=Vector2(560,240)
	panel.position=(size-panel.size)*.5
	heading=UI.text(panel,Rect2(34,24,436,50),title,32,INK,820)
	UI.text(panel,Rect2(35,82,490,58),"You’ll lose your unsaved changes.\nYou won’t be charged.",20,Color("466d81"),550)
	close_button=UI.button(panel,Rect2(485,22,48,48),"",cancel)
	close_button.tooltip_text="Keep editing"
	UI.mark(close_button,"close",12,12,24,INK)
	cancel_button=UI.button(panel,Rect2(34,155,185,56),"Cancel",cancel,20)
	discard_button=UI.button(panel,Rect2(233,155,293,56),"Discard changes",discard,20)
	for b in [cancel_button,close_button]:
		UI.skin(b,Color("e6f3f7"),Color.TRANSPARENT,Color("ccebf3"),24)
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			b.add_theme_color_override(state,INK)
	UI.skin(discard_button,Color("a7352b"),Color.TRANSPARENT,Color("90251e"),25)
	var ring:=[cancel_button,discard_button,close_button]
	for i in ring.size():
		var b:Button=ring[i]
		b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,Color("109bb2"),24,3))
		b.focus_next=b.get_path_to(ring[(i+1)%ring.size()])
		b.focus_previous=b.get_path_to(ring[i-1])
		b.focus_neighbor_left=b.focus_previous
		b.focus_neighbor_right=b.focus_next
		b.focus_neighbor_top=b.focus_previous
		b.focus_neighbor_bottom=b.focus_next

func open() -> void:
	if visible:return
	previous_focus=get_viewport().gui_get_focus_owner()
	move_to_front()
	show()
	cancel_button.grab_focus()

func cancel() -> void:
	if not visible:return
	hide()
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()
	canceled.emit()

func discard() -> void:
	if not visible:return
	hide()
	confirmed.emit()

func _input(event:InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()

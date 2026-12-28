extends VBoxContainer
const Bindings=preload("res://scripts/control_bindings.gd")
## One top edge and shortcut language for walking, driving and service.
## Each scene owns its input and supplies actions that are valid there.
const UI=preload("res://scripts/atlas_ui.gd")
const Layout=preload("res://scripts/ui_layout.gd")
const NAVY:=Color("0a2332f7")
const SEA:=Color("224855")
const MINT:=Color("9de8ce")
const GOLD:=Color("ffd080")
const PAPER:=Color("fff7e5")
var row:HBoxContainer
var title:Label
var glyph:Control
var toggle:Button
var arrow:Control
var character_button:Button
var inventory_button:Button
var updating:=false

func refresh_ui_scale() -> void:
	if updating or not is_inside_tree():return
	var area:=get_parent_control().size
	if not area.x or not area.y:return
	updating=true
	# The bar spans the screen. Let optional labels collapse before the
	# buttons can crowd one another, even with both zoom controls at 150%.
	var zoom:=minf(Layout.bar_scale("header"),area.x/900.)
	position=Vector2.ZERO
	size.x=area.x/zoom
	scale=Vector2.ONE*minf(zoom,area.x/maxf(size.x,1.))
	Layout.place(self,"header",area)
	updating=false

func build(title_text:String,icon:String) -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	add_to_group("ui_scale_views")
	get_parent_control().resized.connect(refresh_ui_scale)
	resized.connect(refresh_ui_scale)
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
	row=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	panel.add_child(row)
	glyph=UI.mark(row,icon,0,0,26,GOLD)
	glyph.custom_minimum_size=Vector2(26,26)
	glyph.size_flags_vertical=SIZE_SHRINK_CENTER
	title=UI.text(row,Rect2(),title_text,19,PAPER,720,HORIZONTAL_ALIGNMENT_LEFT,true)
	title.size_flags_horizontal=SIZE_EXPAND_FILL
	title.tooltip_text=title_text
	title.mouse_filter=MOUSE_FILTER_PASS
	refresh_ui_scale()

func command(caption:String,handler:Callable,shortcut:="") -> Button:
	var button:=Button.new()
	button.text=caption
	button.pressed.connect(handler)
	# Finish styling before joining the live container. Otherwise every
	# override refreshes the theme and invalidates the row's minimum size.
	_style_button(button,shortcut)
	row.add_child(button)
	return button

func personal(character:Callable,items:Callable) -> void:
	character_button=command("Character",character,"C")
	character_button.name="Character"
	inventory_button=command("Inventory",items,"I")
	inventory_button.name="Inventory"
	inventory_button.tooltip_text="Carried items, work gear, fishing equipment and catch"

func show_personal(show_buttons:bool) -> void:
	character_button.visible=show_buttons
	inventory_button.visible=show_buttons

func panel_for(file:String) -> Control:
	return preload("res://scripts/duty_character.gd").new() if file=="duty_character" else preload("res://scripts/field_inventory.gd").new()

func menu(caption:String,handler:Callable) -> Button:
	toggle=Button.new()
	toggle.text=caption
	toggle.pressed.connect(handler)
	_style_button(toggle,"Tab")
	row.add_child(toggle)
	arrow=UI.mark(toggle,"right",0,0,16,PAPER)
	arrow.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT,PRESET_MODE_KEEP_SIZE)
	arrow.position.x-=9
	arrow.pivot_offset=Vector2(8,8)
	arrow.rotation=PI*.5
	return toggle

func expanded(active:bool) -> void:
	arrow.rotation=-PI*.5 if active else PI*.5

func readout(key:String,caption:String,color:=MINT) -> Label:
	var label:=Label.new()
	_label(label,key,15,color)
	label.text=caption
	return label

func _label(label:Label,key:String,pt:int,color:Color) -> void:
	row.add_child(label)
	label.name=key
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var face:=UI.font(730)
	face.opentype_features={TextServerManager.get_primary_interface().name_to_tag("tnum"):1}
	label.add_theme_font_override("font",face)
	label.add_theme_font_size_override("font_size",pt)
	label.add_theme_color_override("font_color",color)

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
		Bindings.track(cap,shortcut)
		cap.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT,PRESET_MODE_KEEP_SIZE)
		cap.position.x=8
		cap.add_theme_stylebox_override("normal",UI.box(Color("092738"),Color("72b5a8") if primary else Color("557382"),6))
	for state in ["normal","disabled","hover","pressed"]:
		var style:=button.get_theme_stylebox(state)
		style.content_margin_left=15+width if shortcut else 13
		style.content_margin_right=29 if primary else 13
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(state,PAPER)

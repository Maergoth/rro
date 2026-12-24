extends Control
## The company computer owns the request and verifies the active owner.
## All selection, previews, undo and drag gestures stay on this screen.
const UI=preload("res://scripts/atlas_ui.gd")
const Logo=preload("res://scripts/restaurant_logo.gd")
const COLORS:=["112f3a","186080","087565","427c3b","82395a","b13332","c56123","745134",
	"fffdf7","8edee2","97dfb4","d3eb70","e6b2df","ff857a","ffbf52","ffe4ae"]
const PARAMETERS:={"x":"Center X","y":"Center Y","width":"Width","height":"Height","angle":"Angle"}
var office
var initial:Array
var layers:Array
var index:int
var board:=Logo.new()
var preview:=Logo.new()
var hex:=LineEdit.new()
var controls:Dictionary={}
var swatches:Dictionary={}
var shapes:Array[Button]=[]
var stack:ScrollContainer
var layer_buttons:Array[Button]=[]
var title:Label
var undo:Button
var redo:Button
var reset:Button
var save:Button
var front:Button
var back:Button
var copy:Button
var remove:Button
var center:Button
var straighten:Button
var lock:=Control.new()
var past:Array=[]
var future:Array=[]
var leaving:=""
var dragging:=false
var grab:Vector2
var sliding:=false
var recorded:=false

func setup(host) -> void:
	office=host
	initial=office.state.logo.layers.duplicate(true) if office.state.logo.layers else Logo.house_mark(office.house)
	# JSON numbers arrive as floats. Use the same integer grid as drags
	# and sliders so moving a shape back to its origin clears dirty state.
	for item in initial:
		for field in PARAMETERS:item[field]=int(item[field])
	layers=initial.duplicate(true)
	index=layers.size()-1
	office._panel(self,Rect2(0,0,378,378),office.PALE,16)
	office._panel(self,Rect2(9,9,360,360),Color("fffcf4"),0)
	UI.place(self,board,Rect2(9,9,360,360))
	board.name="Artboard"
	board.mouse_default_cursor_shape=Control.CURSOR_MOVE
	board.gui_input.connect(_drag)
	office._label(self,Rect2(0,383,378,38),"Select a layer or drag a shape.",18,office.MID,650,office.CENTER)
	var card:Panel=office._panel(self,Rect2(0,426,378,76),office.NAVY)
	UI.place(card,preview,Rect2(7,7,62,62))
	preview.mouse_filter=MOUSE_FILTER_IGNORE
	office._label(card,Rect2(81,7,285,33),office.state.name,20,office.WHITE,800)
	office._label(card,Rect2(81,39,285,30),"Food preview",17,office.MINT,600)
	undo=office._button(self,Rect2(0,522,114,53),"Undo",_restore.bind(past,future))
	redo=office._button(self,Rect2(124,522,114,53),"Redo",_restore.bind(future,past))
	reset=office._button(self,Rect2(248,522,130,53),"Reset",_reset)
	reset.tooltip_text="Revert to the saved logo"
	_make_tools()
	_make_stack()
	UI.place(self,lock,Rect2(Vector2.ZERO,size))
	lock.focus_mode=FOCUS_ALL
	lock.hide()
	_sync()
	office._notice("Build a logo for your restaurant in Food. Add up to 12 shapes, then save.")

func _make_tools() -> void:
	office._label(self,Rect2(404,0,360,33),"Add a shape",22,office.INK,820)
	for i in Logo.SHAPES.size():
		var kind:String=Logo.SHAPES[i]
		var b:Button=office._button(self,Rect2(404+47*i,40,41,44),"",_add.bind(kind))
		b.name="Add"+kind.capitalize()
		b.tooltip_text="Add "+kind
		var icon:=Logo.new()
		UI.place(b,icon,Rect2(6,7,29,29))
		icon.display("",[Logo.layer(kind,"10546b",50,50,92,92)])
		shapes.append(b)
	office._label(self,Rect2(404,94,159,40),"Layer color",20,office.INK,790)
	office._label(self,Rect2(623,94,26,40),"#",20,office.MID,760)
	hex.name="HexColor"
	hex.max_length=6
	hex.alignment=HORIZONTAL_ALIGNMENT_CENTER
	hex.add_theme_font_override("font",UI.font(740))
	hex.add_theme_font_size_override("font_size",19)
	hex.add_theme_color_override("font_color",office.INK)
	hex.add_theme_color_override("caret_color",office.SEA)
	for mode in ["normal","focus"]:
		hex.add_theme_stylebox_override(mode,UI.box(office.WHITE,office.SEA if mode=="focus" else office.PALE,10,2))
	UI.place(self,hex,Rect2(646,96,128,38))
	hex.tooltip_text="Enter six hexadecimal digits"
	hex.text_changed.connect(_custom_color)
	hex.text_submitted.connect(func(_value:String):hex.release_focus())
	hex.focus_exited.connect(func():
		if hex.text.to_lower()!=layers[index].color:
			hex.text=layers[index].color.to_upper()
			office._notice("Incomplete color. Kept the previous color.",true))
	for i in COLORS.size():
		var code:String=COLORS[i]
		var b:Button=office._button(self,Rect2(404+47*(i%8),145+42*floori(i/8.),41,35),"",_change.bind({"color":code}))
		b.toggle_mode=true
		b.add_theme_stylebox_override("pressed",UI.box(office.INK,Color.TRANSPARENT,10))
		b.add_theme_stylebox_override("hover_pressed",b.get_theme_stylebox("pressed"))
		b.tooltip_text="#"+code.to_upper()
		office._panel(b,Rect2(4,4,33,27),Color(code),7).mouse_filter=MOUSE_FILTER_IGNORE
		swatches[code]=b
	var thumb:Texture2D=office._slider_thumb()
	var y:=232
	for field in PARAMETERS:
		office._label(self,Rect2(404,y,92,47),PARAMETERS[field],18,office.INK,720)
		var bar:=HSlider.new()
		bar.name=field.capitalize()
		bar.min_value=4 if field in ["width","height"] else 0
		bar.max_value=359 if field=="angle" else 100
		bar.step=1
		bar.scrollable=false
		office._style_slider(bar,true,thumb)
		UI.place(self,bar,Rect2(500,y,215,47))
		bar.drag_started.connect(func():
			sliding=true
			recorded=false)
		bar.drag_ended.connect(func(_changed:bool):sliding=false)
		bar.value_changed.connect(_slide.bind(field))
		var value:Label=office._label(self,Rect2(718,y,56,47),"",18,office.SEA,740,office.RIGHT)
		controls[field]={"bar":bar,"label":value}
		y+=55
	center=office._button(self,Rect2(404,522,180,53),"Center shape",_change.bind({"x":50,"y":50}))
	straighten=office._button(self,Rect2(594,522,180,53),"Reset angle",_change.bind({"angle":0}))

func _make_stack() -> void:
	title=office._label(self,Rect2(800,0,230,33),"",22,office.INK,820)
	stack=ScrollContainer.new()
	stack.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(self,stack,Rect2(800,40,230,348))
	var list:=VBoxContainer.new()
	list.size_flags_horizontal=SIZE_EXPAND_FILL
	stack.add_child(list)
	for i in Logo.LIMIT:
		var b:Button=office._button(list,Rect2(),"",_select.bind(i))
		b.toggle_mode=true
		b.add_theme_stylebox_override("pressed",UI.box(office.MINT,office.SEA,10,2))
		b.add_theme_stylebox_override("hover_pressed",b.get_theme_stylebox("pressed"))
		b.custom_minimum_size=Vector2(188,39)
		b.name="Layer%d"%i
		var icon:=Logo.new()
		icon.name="Shape"
		UI.place(b,icon,Rect2(9,5,28,28))
		layer_buttons.append(b)
	front=office._button(self,Rect2(800,400,110,46),"Raise",_shift.bind(1))
	back=office._button(self,Rect2(920,400,110,46),"Lower",_shift.bind(-1))
	copy=office._button(self,Rect2(800,456,110,46),"Duplicate",_copy)
	remove=office._button(self,Rect2(920,456,110,46),"Delete",_remove,Color("ffebe1"),office.RED)
	save=office._button(self,Rect2(800,522,230,53),"Save logo",_save,office.SEA,office.WHITE,20)
	save.name="SaveLogo"

func _custom_color(value:String) -> void:
	if value.length()==6 and value.is_valid_hex_number(false) and not value.begins_with("-") and not value.begins_with("+"):
		_change({"color":value.to_lower()})

func _slide(value:float,field:String) -> void:
	var changed:={}
	changed[field]=roundi(value)
	_change(changed)

func _drag(event:InputEvent) -> void:
	if office.busy:return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		dragging=false
		if not event.pressed:return
		var hit:=board.layer_at(event.position)
		if hit<0:return
		_select(layers.size()-hit-1)
		dragging=true
		recorded=false
		grab=event.position*100./board.size-Vector2(layers[index].x,layers[index].y)
	elif event is InputEventMouseMotion and dragging:
		if not event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			dragging=false
			return
		var point:Vector2=event.position*100./board.size-grab
		_change({"x":clampi(roundi(point.x),0,100),"y":clampi(roundi(point.y),0,100)})

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		dragging=false
		sliding=false

func _snapshot() -> Dictionary:
	return {"layers":layers.duplicate(true),"index":index}

func _remember() -> void:
	if not (dragging or sliding) or not recorded:
		past.append(_snapshot())
		if past.size()>64:past.pop_front()
		recorded=true
	future.clear()

func _restore(source:Array,target:Array) -> void:
	if not source:return
	target.append(_snapshot())
	var prior:Dictionary=source.pop_back()
	layers=prior.layers
	index=prior.index
	_sync()

func _reset() -> void:
	_remember()
	layers=initial.duplicate(true)
	index=layers.size()-1
	_sync()

func _change(fields:Dictionary) -> void:
	if office.busy:return
	if layers[index].merged(fields,true)==layers[index]:
		if fields.has("color") and fields.color in swatches:swatches[fields.color].set_pressed_no_signal(true)
		return
	_remember()
	layers[index].merge(fields,true)
	_sync(fields.has("color"))

func _select(row:int) -> void:
	index=layers.size()-row-1
	_sync()

func _add(kind:String) -> void:
	if layers.size()>=Logo.LIMIT:return
	_remember()
	layers.append(Logo.layer(kind,COLORS[(layers.size()+10)%COLORS.size()]))
	index=layers.size()-1
	_sync()

func _copy() -> void:
	if layers.size()>=Logo.LIMIT:return
	_remember()
	var item:Dictionary=layers[index].duplicate()
	item.x+=5 if item.x<=95 else -5
	item.y+=5 if item.y<=95 else -5
	index+=1
	layers.insert(index,item)
	_sync()

func _shift(direction:int) -> void:
	if index+direction<0 or index+direction>=layers.size():return
	_remember()
	var item:Dictionary=layers.pop_at(index)
	index+=direction
	layers.insert(index,item)
	_sync()

func _remove() -> void:
	if layers.size()<=1:return
	_remember()
	layers.remove_at(index)
	index=mini(index,layers.size()-1)
	_sync()

func _sync(refresh_stack:=true) -> void:
	leaving=""
	board.show_layers(layers,index)
	preview.show_layers(layers)
	var item:Dictionary=layers[index]
	if hex.text.to_lower()!=item.color:hex.text=item.color.to_upper()
	for key in controls:
		controls[key].bar.set_value_no_signal(item[key])
		controls[key].label.text="%d°"%item[key] if key=="angle" else "%d"%item[key]
	center.disabled=item.x==50 and item.y==50
	straighten.disabled=item.angle==0
	undo.disabled=past.is_empty()
	redo.disabled=future.is_empty()
	save.disabled=layers==initial
	reset.disabled=save.disabled
	office._notice("No unsaved changes." if save.disabled else "Unsaved logo. Save to update the restaurant in Food.")
	if not refresh_stack:return
	for code in swatches:swatches[code].set_pressed_no_signal(code==item.color)
	var full:=layers.size()>=Logo.LIMIT
	for b in shapes:b.disabled=full
	copy.disabled=full
	remove.disabled=layers.size()==1
	front.disabled=index==layers.size()-1
	back.disabled=index==0
	title.text="Layers    %d / %d"%[layers.size(),Logo.LIMIT]
	# Frontmost layer first, with a separate selector for covered shapes.
	for row in layer_buttons.size():
		var b:=layer_buttons[row]
		var n:=layers.size()-row-1
		b.visible=n>=0
		if n<0:continue
		var part:Dictionary=layers[n]
		b.text="    %d   %s"%[n+1,part.shape.capitalize()]
		b.set_pressed_no_signal(n==index)
		b.get_node("Shape").display("",[Logo.layer(part.shape,part.color,50,50,90,90)])
	if not dragging and not sliding:stack.ensure_control_visible.call_deferred(layer_buttons[layers.size()-index-1])

func _save() -> void:
	if office.busy or save.disabled:return
	office._request("setLogo",{"layers":layers,"revision":office.state.logo.revision},"Logo saved. Players will see it when they open or refresh Food.")

func set_locked(locked:bool) -> void:
	lock.visible=locked
	if locked:lock.grab_focus()
	leaving=""

func can_leave(action:String) -> bool:
	if layers==initial or leaving==action:return true
	leaving=action
	office._notice("Unsaved logo. Choose %s again to discard it, or save your changes."%action,true)
	return false

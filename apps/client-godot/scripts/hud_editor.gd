extends Control
## Edit a working copy. Only Save changes the current shift or future roles.
const UI=preload("res://scripts/atlas_ui.gd")
const Layout=preload("res://scripts/shift_layout.gd")
const CARD:=Vector2(1060,602)
const PANEL_X:=526.
const LABELS:={"physical":"PH","mental":"MH","prompt":"E   Open station","crew":"Sam greeted Table 4"}
const TINT:={"physical":Color("ba384b"),"mental":Color("2578ab"),"prompt":Color("276460"),"crew":Color("2e4c61")}
var card:=Panel.new()
var preview:=Control.new()
var roles:Dictionary
var panels:Dictionary
var slots:Array[Button]=[]
var filters:Array[Button]=[]
var plus:Button
var minus:Button
var scale_text:Label
var note:Label
var copy_button:Button
var game
var hud
var drafts:Dictionary
var role:String
var key:="physical"
var areas:Dictionary={}
var dragging:=false

func setup(host) -> void:
	game=host
	hud=game.current_floor.floor_hud
	drafts=hud.layouts.profiles.duplicate(true)
	role=hud.active_role if hud.active_role in drafts else "server"
	name="HudEditor"
	z_index=60
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.block(self,Rect2(),Color("06161eb5")).set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	card.add_theme_stylebox_override("panel",UI.box(Color("0c2331"),Color("5b898f"),22))
	UI.place(self,card,Rect2(Vector2.ZERO,CARD))
	UI.back_button(card,Rect2(26,20,134,46),_cancel,"Cancel")
	UI.text(card,Rect2(185,16,410,54),"Shift HUD",32,UI.PAPER,780,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(card,Rect2(596,20,436,46),"Service continues while you edit",17,UI.GOLD,650,HORIZONTAL_ALIGNMENT_RIGHT)
	roles=_buttons(Layout.ROLES,26,84,1008,_role)
	UI.block(card,Rect2(26,144,1008,1),UI.RULE)
	UI.text(card,Rect2(26,156,470,32),"Drag a panel or choose a position",18,UI.MINT,740)
	UI.place(card,preview,Rect2(26,202,472,266))
	preview.draw.connect(_preview)
	preview.gui_input.connect(_drag)
	preview.mouse_default_cursor_shape=CURSOR_MOVE
	UI.text(card,Rect2(26,475,472,30),"Positions snap clear of the header and other panels.",16,UI.DIM)
	panels=_buttons(Layout.PANELS,PANEL_X,162,508,_panel)
	UI.text(card,Rect2(PANEL_X,224,128,42),"Size",18,UI.PAPER,730)
	minus=UI.button(card,Rect2(692,224,76,42),"−",_resize.bind(-1),22)
	scale_text=UI.text(card,Rect2(768,224,190,42),"",22,UI.MINT,740,HORIZONTAL_ALIGNMENT_CENTER)
	plus=UI.button(card,Rect2(958,224,76,42),"+",_resize.bind(1),22)
	UI.text(card,Rect2(PANEL_X,281,508,30),"Position",18,UI.PAPER,730)
	for i in 4:slots.append(UI.button(card,Rect2(0,318,100,42),"",_move.bind(i),15))
	UI.text(card,Rect2(PANEL_X,371,508,30),"Show",18,UI.PAPER,730)
	for i in 3:filters.append(UI.button(card,Rect2(0,409,100,42),"",_filter.bind(i),16))
	note=UI.text(card,Rect2(PANEL_X,470,508,40),"",16,UI.DIM)
	UI.block(card,Rect2(26,520,1008,1),UI.RULE)
	UI.button(card,Rect2(26,538,198,44),"Reset this role",_reset)
	copy_button=UI.button(card,Rect2(236,538,304,44),"Copy current role here",_copy)
	var save:=UI.button(card,Rect2(794,538,240,44),"Save layouts",_save,18)
	save.name="Save"
	UI.primary(save)
	resized.connect(_fit)
	_fit()
	_refresh()

func _buttons(choices:Dictionary,x:float,y:float,width:float,action:Callable) -> Dictionary:
	var group:={}
	var step:=(width+8.)/choices.size()
	for id in choices:
		var rect:=Rect2(x+step*group.size(),y,step-8.,42)
		group[id]=UI.button(card,rect,choices[id],action.bind(id),16)
	return group

func _fit() -> void:
	var factor:=minf(1.,minf((size.x-18.)/CARD.x,(size.y-18.)/CARD.y))
	card.scale=Vector2.ONE*maxf(.1,factor)
	card.position=((size-card.scale*CARD)*.5).round()
	preview.queue_redraw()

func _style(button:Button,active:bool) -> void:
	if active:UI.skin(button,Color("0d706c"),UI.MINT,Color("167e79"))
	else:UI.skin(button,UI.TILE,UI.RULE,Color("284258"))

func _row(buttons:Array[Button],choices:Array,selected:int) -> void:
	var step:=516./choices.size()
	for i in buttons.size():
		var button:=buttons[i]
		button.visible=i<choices.size()
		if button.visible:
			button.position.x=PANEL_X+i*step
			button.text=choices[i]
			button.size.x=step-8.
			_style(button,i==selected)

func _refresh() -> void:
	for id in roles:_style(roles[id],role==id)
	for id in panels:_style(panels[id],key==id)
	var prefs:Dictionary=drafts[role][key]
	_row(slots,Layout.anchors(key),prefs.slot)
	_row(filters,Layout.FILTERS[key],prefs.filter)
	scale_text.text="%d%%"%prefs.scale
	minus.disabled=prefs.scale==Layout.SCALES.front()
	plus.disabled=prefs.scale==Layout.SCALES.back()
	copy_button.disabled=role==hud.active_role or not hud.active_role in drafts
	note.add_theme_color_override("font_color",UI.DIM)
	match key:
		"crew":note.text="Table handoffs always come through."
		"prompt":note.text="Health, hygiene and clock-out prompts stay visible."
		_:note.text="Meters return at 25% health or when you open Shift."
	preview.queue_redraw()

func _panel(id:String) -> void:
	key=id
	_refresh()

func _role(id:String) -> void:
	role=id
	_refresh()

func _move(slot:int) -> void:
	Layout.move(drafts[role],key,slot)
	_refresh()

func _resize(delta:int) -> void:
	var prefs:Dictionary=drafts[role][key]
	var next:int=Layout.SCALES.find(prefs.scale)+delta
	if next>=0 and next<Layout.SCALES.size():prefs.scale=Layout.SCALES[next]
	_refresh()

func _filter(mode:int) -> void:
	drafts[role][key].filter=mode
	_refresh()

func _reset() -> void:
	drafts[role]=Layout.profile()
	_refresh()
	note.text="Restored defaults for this role. Save to keep them."

func _copy() -> void:
	drafts[role]=drafts[hud.active_role].duplicate(true)
	_refresh()
	note.text="Copied the %s layout. Save to keep it."%Layout.ROLES[hud.active_role]

func _preview() -> void:
	var world:Vector2=hud.size if is_instance_valid(hud) else size
	if not drafts or world.x<=0 or world.y<=0:return
	var place:=Layout.geometry(drafts[role],world)
	var factor:=minf(preview.size.x/world.x,preview.size.y/world.y)
	var frame:=Rect2((preview.size-world*factor)*.5,world*factor)
	preview.draw_rect(frame,Color("132f40"))
	preview.draw_rect(Rect2(frame.position,Vector2(frame.size.x,54.*factor)),Color("071722"))
	preview.draw_circle(frame.get_center(),2.5,UI.PAPER)
	for id in Layout.PANELS:
		var box:Rect2
		if id=="crew":
			var lane:Dictionary=place.crew
			var height:float=76.*lane.factor
			var at:float=world.y-height-lane.inset if lane.bottom else lane.inset
			box=Rect2((world.x-lane.width)*.5,at,lane.width,height)
		elif id=="prompt":box=place.prompt.bounds
		else:
			var radius:Vector2=Vector2.ONE*52.*place[id].factor
			box=Rect2(place[id].center-radius,radius*2.)
		box=Rect2(frame.position+box.position*factor,box.size*factor)
		areas[id]=box
		var edge:Color=UI.GOLD if key==id else UI.RULE
		if id in ["physical","mental"]:
			preview.draw_circle(box.get_center(),box.size.x*.5+2.,edge,true,-1.,true)
			preview.draw_circle(box.get_center(),box.size.x*.5,TINT[id],true,-1.,true)
		else:
			preview.draw_rect(box.grow(1.5),edge)
			preview.draw_rect(box,TINT[id])
		var pt:=clampi(floori(box.size.y*.76),8,12)
		if box.size.y>=10. and box.size.x>=pt*LABELS[id].length()*.61:
			preview.draw_string(UI.font(720),Vector2(box.position.x,box.get_center().y+pt*.36),LABELS[id],HORIZONTAL_ALIGNMENT_CENTER,box.size.x,pt,UI.PAPER)

func _drag(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		dragging=false
		if event.pressed:
			for id in areas:
				if areas[id].grow(2.).has_point(event.position):
					_panel(id)
					dragging=true
					return
	elif dragging and event is InputEventMouseMotion:
		var slot:=int(event.position.y>=preview.size.y*.5)
		if key in ["mental","physical"]:slot=slot*2+int(event.position.x>=preview.size.x*.5)
		if drafts[role][key].slot!=slot:_move(slot)

func _input(event:InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE,KEY_N,KEY_P]:
		get_viewport().set_input_as_handled()
		if event.keycode==KEY_ESCAPE and not event.echo:_cancel()

func _save() -> void:
	if hud.layouts.save(drafts)!=OK:
		note.add_theme_color_override("font_color",UI.GOLD)
		note.text="Couldn’t save on this device. Check free space and retry."
		return
	hud.apply_layout()
	game.show_status("Shift layouts saved on this device")
	_cancel()

func _cancel() -> void:
	hide()
	queue_free()

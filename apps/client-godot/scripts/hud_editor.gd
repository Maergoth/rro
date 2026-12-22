extends Control
## Changes stay in the preview until the entire device layout saves.
const UI=preload("res://scripts/atlas_ui.gd")
const Layout=preload("res://scripts/shift_layout.gd")
const Common=preload("res://scripts/ui_layout.gd")
const CARD:=Vector2(422,704)
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const PAGES:={"Shift":["header","physical","mental","prompt","crew"],
	"Street":["header","radar","action","speed"],"Home":["header","home_tools","home_tip","catalog"],
	"Dining":["header","guest_card","invitation"],"Bag":["header","inventory"]}
const LABELS:={"physical":"PH","mental":"MH","prompt":"E    Open station","crew":"Sam greeted Table 4",
	"action":"E    Enter home","radar":"Map","speed":"35 mph","header":"Header     ·     Character     ·     Inventory"}
const TINT:={"physical":Color("ba384b"),"mental":Color("2578ab")}
var card:=Panel.new()
var preview:=Control.new()
var pages:Dictionary
var roles:Dictionary
var panels:Dictionary={}
var slots:Array[Button]=[]
var filters:Array[Button]=[]
var plus:Button
var minus:Button
var scale_text:Label
var zoom_text:Label
var zoom_prev:Button
var zoom_next:Button
var note:Label
var copy_button:Button
var reset_role:Button
var position_label:Label
var filter_label:Label
var role_label:Label
var selected:Label
var restore:Button
var cancel:Button
var save:Button
var game
var hud
var layouts:=Layout.new()
var drafts:Dictionary
var elements:Dictionary
var zoom:=100
var page:="Shift"
var role:String
var active_role:="server"
var key:="physical"
var areas:Dictionary={}
var dragging:=false
var sizing:=false
var offset:=Vector2.ZERO
var initial:=Rect2()
var grab_scale:=100
var guides:=Vector2(-1,-1)
var aligned:=[false,false]
var font:=UI.font(750)
var opposite:=false
var title_button:Button

func setup(host) -> void:
	game=host
	var floor_view=host.get("current_floor") if is_instance_valid(host) else null
	if is_instance_valid(floor_view) and is_instance_valid(floor_view.floor_hud):
		hud=floor_view.floor_hud
		layouts=hud.layouts
		if hud.active_role in Layout.ROLES:active_role=hud.active_role
	else:
		layouts.read()
		if is_instance_valid(host):
			if is_instance_valid(host.get("current_editor")):page="Home"
			elif is_instance_valid(host.get("travel")):page="Street"
			elif is_instance_valid(floor_view):page="Dining"
	role=active_role
	drafts=layouts.profiles.duplicate(true)
	elements=Common.panels.duplicate(true)
	zoom=Common.percent
	name="HudEditor"
	z_index=100
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(preview)
	preview.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	preview.draw.connect(_preview)
	preview.gui_input.connect(_drag)
	card.add_theme_stylebox_override("panel",UI.box(Color("0c2331fc"),Color("56838d"),22))
	UI.place(self,card,Rect2(Vector2.ZERO,CARD))
	UI.text(card,Rect2(21,10,193,43),"Edit UI",29,UI.PAPER,800)
	title_button=UI.button(card,Rect2(223,15,178,35),"Move panel  →",_flip,15)
	UI.text(card,Rect2(21,61,170,42),"Overall scale",18,UI.MINT,740)
	zoom_prev=UI.button(card,Rect2(202,61,48,41),"−",_zoom.bind(-1),22)
	zoom_text=UI.text(card,Rect2(253,61,97,41),"",20,UI.PAPER,750,CENTER)
	zoom_next=UI.button(card,Rect2(353,61,48,41),"+",_zoom.bind(1),22)
	pages=_buttons(PAGES.keys(),117,5,_page)
	role_label=UI.text(card,Rect2(21,165,379,26),"Shift role",16,UI.DIM,700)
	roles=_buttons(Layout.ROLES.keys(),195,4,_role)
	panels=_buttons(Layout.PANELS.keys()+Common.LABELS.keys(),290,4,_panel)
	selected=UI.text(card,Rect2(21,388,174,40),"",18,UI.MINT,750)
	minus=UI.button(card,Rect2(202,388,48,40),"−",_resize.bind(-1),22)
	scale_text=UI.text(card,Rect2(253,388,97,40),"",20,UI.PAPER,740,CENTER)
	plus=UI.button(card,Rect2(353,388,48,40),"+",_resize.bind(1),22)
	position_label=UI.text(card,Rect2(21,435,379,25),"Anchor",15,UI.DIM,690)
	for i in 4:slots.append(UI.button(card,Rect2(0,462,90,35),"",_move.bind(i),14))
	filter_label=UI.text(card,Rect2(21,500,379,25),"Show",15,UI.DIM,690)
	for i in 3:filters.append(UI.button(card,Rect2(0,527,121,35),"",_filter.bind(i),14))
	restore=UI.button(card,Rect2(21,460,380,39),"Reset selected element",_clear,16)
	reset_role=UI.button(card,Rect2(21,574,154,36),"Reset role",_reset,15)
	copy_button=UI.button(card,Rect2(183,574,218,36),"Copy active role",_copy,15)
	note=UI.text(card,Rect2(20,614,382,32),"",14,UI.DIM,610,CENTER)
	cancel=UI.button(card,Rect2(21,650,144,39),"Cancel",_cancel,17)
	save=UI.button(card,Rect2(175,650,226,39),"Save layout",_save,18)
	save.name="Save"
	UI.primary(save)
	resized.connect(_fit)
	_fit()
	_page(page)

func _buttons(ids:Array,y:int,cols:int,action:Callable) -> Dictionary:
	var group:={}
	var width:=386./cols
	for i in ids.size():
		var id:String=ids[i]
		var caption:String=Layout.ROLES.get(id,Layout.PANELS.get(id,Common.LABELS.get(id,id)))
		var b:=UI.button(card,Rect2(21+(i%cols)*width,y+floori(float(i)/cols)*44,width-6,38),caption,action.bind(id),14 if id!="host-busser" else 12)
		group[id]=b
	return group

func _flip() -> void:
	opposite=not opposite
	title_button.text="←  Move panel" if opposite else "Move panel  →"
	_fit()

func _fit() -> void:
	var shift:=page=="Shift"
	var delta:=0. if shift else 192.
	card.size=CARD-Vector2(0,delta)
	for b:Button in [reset_role,copy_button]:b.position.y=574.-delta
	note.position.y=614.-delta
	for b:Button in [cancel,save]:b.position.y=650.-delta
	var factor:=minf(1.,minf((size.x-24.)/card.size.x,(size.y-24.)/card.size.y))
	card.scale=Vector2.ONE*maxf(.1,factor)
	var space:=size-card.size*card.scale
	card.position=Vector2(space.x-12. if opposite else 12.,space.y*.5).round()
	_stop_drag()

func _style(button:Button,active:bool) -> void:
	UI.skin(button,Color("0d706c") if active else UI.TILE,UI.MINT if active else UI.RULE,Color("226b70"))

func _row(buttons:Array[Button],choices:Array,index:int) -> void:
	for i in buttons.size():
		var b:=buttons[i]
		b.visible=i<choices.size()
		if not b.visible:continue
		var width:=386./choices.size()
		b.position.x=21.+i*width
		b.size.x=width-6.
		b.text=choices[i]
		_style(b,i==index)

func _page(next:String) -> void:
	page=next
	_fit()
	_panel(PAGES[page][1])

func _prefs() -> Dictionary:
	if key in Layout.PANELS:return drafts[role][key]
	if not elements.has(key):elements[key]={"scale":100,"center":[]}
	return elements[key]

func _refresh() -> void:
	var shift:=page=="Shift"
	var unique:=key in Layout.PANELS
	for id in pages:_style(pages[id],page==id)
	for id in roles:
		roles[id].visible=shift
		_style(roles[id],role==id)
	role_label.text="Shift role" if shift else "Drag a panel or use the arrows to nudge."
	for id in panels:
		var i:int=PAGES[page].find(id)
		var button:Button=panels[id]
		button.visible=i>=0
		if i<0:continue
		var width:float=386./(3 if shift else PAGES[page].size())
		button.position=Vector2(21.+(i%3 if shift else i)*width,(290 if shift else 200)+44*floori(i/3. if shift else 0.))
		button.size.x=width-6.
		_style(button,id==key)
	var prefs:=_prefs()
	var y:=388 if shift else 267
	for element:Control in [selected,minus,plus,scale_text]:element.position.y=y
	selected.text=panels[key].text+" size"
	zoom_text.text="%d%%"%zoom
	zoom_prev.disabled=zoom==Common.SCALES.front()
	zoom_next.disabled=zoom==Common.SCALES.back()
	scale_text.text="%d%%"%prefs.scale
	minus.disabled=prefs.scale==Common.SCALES.front()
	plus.disabled=prefs.scale==Common.SCALES.back()
	position_label.visible=unique
	filter_label.visible=unique
	_row(slots,Layout.anchors(key) if unique else [],prefs.get("slot",-1) if not prefs.get("center") else -1)
	_row(filters,Layout.FILTERS[key] if unique else [],prefs.get("filter",-1))
	restore.visible=not unique
	restore.position.y=459 if shift else 324
	reset_role.text="Reset role" if shift else "Reset view"
	copy_button.disabled=shift and role==active_role
	copy_button.text="Copy active role" if shift else "Reset overall scale"
	note.modulate=Color.WHITE
	note.text="Drag to move   ·   Wheel to resize   ·   Alt for free move"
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
	var prefs:=_prefs()
	var index:int=Common.SCALES.find(prefs.scale)+delta
	if index>=0 and index<Common.SCALES.size():prefs.scale=Common.SCALES[index]
	_refresh()

func _zoom(delta:int) -> void:
	zoom=Common.SCALES[clampi(Common.SCALES.find(zoom)+delta,0,Common.SCALES.size()-1)]
	_refresh()

func _filter(mode:int) -> void:
	drafts[role][key].filter=mode
	_refresh()

func _clear() -> void:
	elements.erase(key)
	_refresh()

func _reset() -> void:
	if page=="Shift":
		drafts[role]=Layout.profile()
		if key=="header":elements.erase(key)
	else:
		for id in PAGES[page]:
			if id!="header":elements.erase(id)
	_refresh()

func _copy() -> void:
	if page=="Shift":drafts[role]=drafts[active_role].duplicate(true)
	else:zoom=100
	_refresh()

func _bar(id:String,area:Vector2) -> Rect2:
	var rect:Rect2=Common.DEFAULTS[id]
	var fit:=minf(area.x/1600.,area.y/900.)
	var extent:=rect.size*fit*(zoom*.01)
	var anchor:=rect.get_center()/Vector2(1600,900)
	if id in Common.BARS:
		extent.x=area.x
		extent.y*=float(elements.get(id,{}).get("scale",100))*.01
		anchor=Vector2(.5,0. if id=="header" else 1.)
	var base:=Rect2(anchor*area-extent*.5,extent)
	return Common.transform_rect(base,id,area,elements)

func _bounds() -> void:
	areas.clear()
	var canvas:=preview.size
	for id in PAGES[page]:
		if id not in Layout.PANELS:areas[id]=_bar(id,canvas)
	if page!="Shift":return
	var place:=Layout.geometry(drafts[role],canvas,zoom*.01)
	for id in Layout.PANELS:
		if id=="crew":
			var lane:Dictionary=place.crew
			var height:float=76.*lane.factor
			var y:float=canvas.y-height-lane.inset if lane.bottom else lane.inset
			areas[id]=Common.positioned(Rect2((canvas.x-lane.width)*.5,y,lane.width,height),canvas,lane.center)
		elif id=="prompt":areas[id]=place.prompt.bounds
		else:
			var radius:Vector2=Vector2.ONE*52.*place[id].factor
			areas[id]=Rect2(place[id].center-radius,radius*2.)

func _preview() -> void:
	if not drafts or preview.size.x<=0 or preview.size.y<=0:return
	_bounds()
	var canvas:=preview.size
	preview.draw_rect(Rect2(Vector2.ZERO,canvas),Color("041c2ad1"))
	for axis in 2:
		for i in 41:
			var a:=Vector2.ZERO
			var b:=canvas
			a[axis]=canvas[axis]*i/40.
			b[axis]=a[axis]
			preview.draw_line(a,b,Color("7eb5bf45") if i%10==0 else Color("9edade15"),1.)
	var order:=areas.keys()
	order.erase(key)
	order.append(key)
	for id in order:
		var rect:Rect2=areas[id]
		var edge:Color=UI.GOLD if key==id else Color("548895")
		var text:String=LABELS.get(id,Common.LABELS.get(id,""))
		if id in TINT:
			preview.draw_circle(rect.get_center(),rect.size.x*.5+2.,edge,true,-1.,true)
			preview.draw_circle(rect.get_center(),rect.size.x*.5,TINT[id],true,-1.,true)
		else:
			preview.draw_style_box(UI.box(Color("123c4ee8"),edge,12,2),rect)
		var pt:=clampi(floori(rect.size.y*.4),11,21)
		preview.draw_string(font,rect.position+Vector2(4,rect.size.y*.5+pt*.35),text,CENTER,rect.size.x-8.,pt,UI.PAPER)
		if key==id:
			preview.draw_rect(Rect2(rect.end-Vector2.ONE*14.,Vector2.ONE*14.),UI.GOLD)
	for axis in 2:
		if guides[axis]<0:continue
		var a:=Vector2.ZERO
		var b:=canvas
		a[axis]=guides[axis]
		b[axis]=a[axis]
		preview.draw_line(a,b,Color("ff495b") if aligned[axis] else UI.MINT,2.)

func _stop_drag() -> void:
	sizing=false
	dragging=false
	guides=Vector2(-1,-1)
	preview.queue_redraw()

func _relocate(point:Vector2,free:bool) -> void:
	var box:Rect2=areas[key]
	box.position=point-box.size*.5
	var other:Array=[]
	for id in areas:
		if id!=key:other.append(areas[id])
	var result:=Common.snap(box,preview.size,other,0. if free else 9.)
	guides=result.guides if not free else Vector2(-1,-1)
	aligned=result.aligned
	var center:Vector2=result.rect.get_center()/preview.size
	# Dragging through the other meter's quadrant must not relocate it.
	# Only an explicit corner button trades anchors between meters.
	if key in ["crew","prompt"]:_prefs().slot=int(center.y>=.5)
	_prefs().center=[center.x,center.y]
	_refresh()
	_bounds()

func _drag(event:InputEvent) -> void:
	if event is InputEventMouseButton:
		if not event.pressed:
			if event.button_index==MOUSE_BUTTON_LEFT:_stop_drag()
			return
		var order:=areas.keys()
		order.erase(key)
		order.append(key)
		order.reverse()
		for id in order:
			var box:Rect2=areas[id]
			if not box.grow(2.).has_point(event.position):continue
			_panel(id)
			if event.button_index==MOUSE_BUTTON_LEFT:
				dragging=true
				sizing=Rect2(box.end-Vector2.ONE*19.,Vector2.ONE*22.).has_point(event.position)
				initial=box
				grab_scale=_prefs().scale
				offset=event.position-box.get_center()
			elif event.button_index==MOUSE_BUTTON_WHEEL_UP:_resize(1)
			elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:_resize(-1)
			return
	if dragging and event is InputEventMouseMotion:
		if sizing:
			var ratio:float=(event.position-initial.position).dot(initial.size)/initial.size.length_squared()
			if key in Common.BARS:ratio=(event.position.y-initial.position.y)/initial.size.y
			var target:=grab_scale*ratio
			var nearest:=100
			for pct:int in Layout.SCALES:
				if absf(target-pct)<absf(target-nearest):nearest=pct
			_prefs().scale=nearest
			_bounds()
			_relocate(initial.position+areas[key].size*.5,event.alt_pressed)
		else:_relocate(event.position-offset,event.alt_pressed)

func _input(event:InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:return
	match event.keycode:
		KEY_ESCAPE:
			if not event.echo:_cancel()
		KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN:
			var delta:=Vector2(int(event.keycode==KEY_RIGHT)-int(event.keycode==KEY_LEFT),int(event.keycode==KEY_DOWN)-int(event.keycode==KEY_UP))
			if areas.has(key):_relocate(areas[key].get_center()+delta*(10. if event.shift_pressed else 1.),true)
		KEY_N,KEY_P,KEY_I,KEY_C,KEY_TAB:pass
		_:return
	get_viewport().set_input_as_handled()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(preview):_stop_drag()

func _save() -> void:
	if layouts.save(drafts,zoom,elements)!=OK:
		note.modulate=UI.GOLD
		note.text="Couldn’t save. Check free space and retry."
		return
	get_tree().call_group("ui_scale_views","refresh_ui_scale")
	if is_instance_valid(hud) and game.has_method("show_status"):game.show_status("UI layout saved on this device")
	_cancel()

func _cancel() -> void:
	hide()
	queue_free()

extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Shared street-facing studio for restaurants, owned homes and rentals.
## Keep every edit local until one version-checked save.
signal closed
const UI=preload("res://scripts/atlas_ui.gd")
const Preview=preload("res://scripts/exterior_preview.gd")
const Grounds=preload("res://scripts/commute_block.gd")
const GroundsView=preload("res://scripts/preview_surface.gd")
const DESIGNS:={"lawn":"Open lawn","orchard":"Orchard","terrace":"Dining terrace","flowers":"Flower beds"}
const Art=preload("res://scripts/exterior_art.gd")
const Catalog=preload("res://scripts/home_catalog.gd")
const PATH:="/v1/exterior"
const WHITE=Color("fbfeff")
const INK=Color("103957")
const SEA=Color("007c80")
const MID=Color("466d81")
const MIST=Color("bcdeeb")
const PALE=Color("eaf6fa")
const LIME=Color("beef69")
const GOLD=Color("ffe3a1")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const SIZE=Vector2(1600,900)
var game
var kind:String
var id:String
var paper:=Control.new()
var view:Preview
var controls:={}
var cards:={}
var tabs:={}
var panel:Control
var content:Control
var tip:Label
var count:Label
var dialog:Control
var state:={}
var draft:={}
var undo:Array[Dictionary]=[]
var redo:Array[Dictionary]=[]
var tab:="Garden"
var held:={}
var moving:=-1
var brush:="grass"
var paint_start:Vector2i=Preview.EMPTY
var target:Vector2i=Preview.EMPTY
var issue:=""
var swatch:="chestnut"
var palette:={}
var busy:=false
var stale:=false
var hovered:=-1
var visible_note:=""
var note_until:=0

func setup(host,property_kind:String,property_id:String) -> void:
	game=host
	kind=property_kind
	id=property_id
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.block(self,Rect2(Vector2.ZERO,size),INK).set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.place(self,paper,Rect2(Vector2.ZERO,SIZE))
	resized.connect(fit)
	fit()
	controls.back=UI.back_button(paper,Rect2(24,19,134,54),back)
	UI.text(paper,Rect2(188,6,528,49),"Exterior studio",32,WHITE,820,HORIZONTAL_ALIGNMENT_LEFT,true)
	controls.name=UI.text(paper,Rect2(189,47,570,33),"",18,MIST,680)
	tip=UI.text(paper,Rect2(325,830,931,56),"Loading the property…",17,WHITE,680,CENTER)
	load_property()

func fit() -> void:
	paper.scale=Vector2.ONE*minf(size.x/SIZE.x,size.y/SIZE.y)
	paper.position=(size-SIZE*paper.scale)*.5

func load_property() -> void:
	busy=true
	game.api.get_json(PATH+"?kind="+kind+"&id="+id.uri_encode(),received)

func received(ok:bool,data:Dictionary,_code:int) -> void:
	if not is_inside_tree() or is_queued_for_deletion():return
	busy=false
	if not ok:
		tip.text=data.get("error",{}).get("message","Couldn’t load the property.")
		if not controls.has("retry"):controls.retry=Catalog.button(paper,Rect2(682,400,236,59),"Try again",load_property)
		return
	if controls.has("retry"):
		controls.retry.queue_free()
		controls.erase("retry")
	state=data
	draft=data.exterior.duplicate(true)
	undo.clear()
	redo.clear()
	stale=false
	if not is_instance_valid(view):build()
	else:
		view.model.setup(state.merged({"kind":kind,"id":id},true))
		view.camera()
		select_tab(tab)
	refresh()

func build() -> void:
	controls.name.text=state.name+("    ·    Rental" if state.rental else "")
	if state.has("yard"):controls.name.text+="    ·    %s    ·    %.2f acres"%[state.yard.parcel.name,state.yard.parcel.acres]
	if kind=="home" and not state.rental and state.has("snapshot") and not state.snapshot.get("buildSite",false) and state.get("hasGarage",true):
		controls.garage=Catalog.button(paper,Rect2(617,20,280,50),"",move_garage,PALE,18)
		controls.garage.tooltip_text="Swap the garage and driveway to the other side as viewed from the street. The garden follows."
	controls.undo=Catalog.button(paper,Rect2(918,20,119,50),"Undo",history.bind(false))
	controls.redo=Catalog.button(paper,Rect2(1048,20,119,50),"Redo",history.bind(true))
	controls.save=Catalog.button(paper,Rect2(1190,18,382,54),"Save changes",save,LIME,19)
	var sky:=Panel.new()
	sky.add_theme_stylebox_override("panel",UI.box(Color("d3eef7"),Color.TRANSPARENT,28))
	UI.place(paper,sky,Rect2(24,91,1100,724))
	view=Preview.new()
	UI.place(sky,view,Rect2(0,0,1100,724))
	view.setup(state.merged({"kind":kind,"id":id},true))
	view.gui_input.connect(stage_input)
	view.mouse_exited.connect(func():aim(Preview.EMPTY))
	var badge:=Panel.new()
	badge.mouse_filter=MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel",UI.box(Color("103957df"),Color.TRANSPARENT,21))
	UI.place(sky,badge,Rect2(24,21,197,43))
	count=UI.text(badge,Rect2(0,0,197,43),"",17,WHITE,720,CENTER)
	if state.has("snapshot"):
		controls.overhead=Catalog.button(sky,Rect2(235,21,170,46),"Overhead",toggle_overhead,PALE,17)
		controls.overhead.tooltip_text="See the full lot and paint around the back of the house."
	if state.has("parcelShape"):
		controls.grounds=Catalog.button(sky,Rect2(816,21,258,48),"Landscape grounds",open_grounds,LIME,17)
	for i in 3:
		var item:Button=Catalog.button(paper,Rect2(23+i*95,836,86,47),[Bindings.hint("Q   Left"),"Fit",Bindings.hint("E   Right")][i],turn_button.bind(i-1))
		item.tooltip_text=["Rotate left","Reset view","Rotate right"][i]
		if i!=1:controls["turn_left" if i==0 else "turn_right"]=item
	controls.delete=Catalog.button(paper,Rect2(1435,836,139,47),Bindings.hint("X   Remove"),remove_item)
	panel=Panel.new()
	panel.add_theme_stylebox_override("panel",UI.box(WHITE,Color.TRANSPARENT,28))
	UI.place(paper,panel,Rect2(1141,91,435,724))
	var choices:=["Garden","Ground","Building"]
	for i in choices.size():
		var label:String=choices[i]
		tabs[label]=Catalog.button(panel,Rect2(18+i*134,20,129,49),label,select_tab.bind(label))
		if state.rental and label=="Building":
			tabs[label].disabled=true
			tabs[label].tooltip_text="Rental walls and roofs stay fixed."
	select_tab("Garden")

func open_grounds() -> void:
	if busy or dialog:return
	cancel()
	dialog=UI.block(dialog_root(),Rect2(0,0,1600,900),Color("041b32b8"))
	dialog.mouse_filter=MOUSE_FILTER_STOP
	var box:=Panel.new()
	box.add_theme_stylebox_override("panel",UI.box(WHITE,Color.TRANSPARENT,32))
	UI.place(dialog,box,Rect2(143,81,1314,738))
	UI.text(box,Rect2(36,12,1230,70),"Landscape the "+("full block" if state.parcelShape=="block" else "L-shaped lot" if state.parcelShape=="corner" else "side garden" if state.parcelShape=="wide" else "back garden"),32,INK,850)
	var stage:=GroundsView.new()
	UI.place(box,stage,Rect2(32,96,853,606))
	var surface:=SubViewport.new()
	surface.own_world_3d=true
	stage.mount(surface)
	var lens:=Camera3D.new()
	surface.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.size=35.
	var focus:=Vector3(floorf(float(state.x)/40.)*40.+20.,.7,floorf(float(state.z)/40.)*40.+20.)
	if state.parcelShape=="wide":focus.z+=float(state.facing)*7.
	if state.parcelShape=="deep":focus.x+=7. if float(state.x)>focus.x else -7.
	lens.look_at_from_position(focus+Vector3(3.,16.,float(state.facing)*9.),focus)
	UI.text(box,Rect2(918,93,360,88),"Open lawn lets you edit all the land. Other designs hide your extra yard edits until you switch back.",17,MID,610).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var buttons:={}
	controls.designs=buttons
	for design in DESIGNS:
		buttons[design]=Catalog.button(box,Rect2(918,201+76*buttons.size(),357,62),DESIGNS[design],preview_grounds.bind(design,surface),PALE,19)
	Catalog.button(box,Rect2(918,557,357,59),"Cancel",dismiss,PALE,19)
	controls.apply_grounds=Catalog.button(box,Rect2(918,634,357,64),"Use design",apply_grounds,LIME,20)
	var current:String=draft.get("grounds","lawn")
	preview_grounds(current,surface)
	buttons[current].grab_focus()

func dialog_root() -> Control:
	return paper

func preview_grounds(design:String,surface:SubViewport) -> void:
	for child in surface.get_children():
		if child is Grounds:child.free()
	dialog.set_meta("design",design)
	for key in controls.designs:Catalog.skin(controls.designs[key],LIME if key==design else PALE)
	var block:=Grounds.new()
	surface.add_child(block)
	block._paint=ShaderMaterial.new()
	block._paint.shader=preload("res://scripts/commute_surface.gdshader")
	block._paint.set_shader_parameter("sun",Vector3(-.37,.81,.58).normalized())
	block._paint.set_shader_parameter("day",1.)
	var place:=state.merged({"kind":"home","id":id,"mine":true,"exterior":draft.merged({"grounds":design},true)},true)
	block.custom_property(place)
	block.extra_grounds(place,{})
	block._bake(block)
	surface.render_target_update_mode=SubViewport.UPDATE_ONCE

func apply_grounds() -> void:
	var design:String=dialog.get_meta("design")
	dismiss()
	if design==draft.get("grounds","lawn"):return
	remember()
	draft.grounds=design
	redraw()
	say(DESIGNS[design]+" selected. Save changes to update the grounds.")

func select_tab(next:String) -> void:
	if busy or (next=="Building" and state.rental):return
	cancel()
	tab=next
	if is_instance_valid(content):
		content.hide()
		content.queue_free()
	content=Control.new()
	UI.place(panel,content,Rect2(16,83,404,629))
	for key in tabs:Catalog.skin(tabs[key],LIME if key==next else PALE)
	cards.clear()
	palette.clear()
	match next:
		"Garden":garden()
		"Ground":ground()
		"Building":building()
	aim(Preview.EMPTY)
	refresh()

func garden() -> void:
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	UI.place(content,scroll,Rect2(1,3,403,444))
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",9)
	grid.add_theme_constant_override("v_separation",9)
	scroll.add_child(grid)
	for code in Art.PROPS:
		var card:=Catalog.button(grid,Rect2(),"",select_item.bind(code))
		card.custom_minimum_size=Vector2(187,137)
		cards[code]=card
		var icon:=TextureRect.new()
		icon.texture=view.icons[code]
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter=MOUSE_FILTER_IGNORE
		UI.place(card,icon,Rect2(26,3,135,97))
		UI.text(card,Rect2(3,99,181,33),Art.PROPS[code],17,INK,760,CENTER)
	colors("Accent color","prop",454)

func ground() -> void:
	UI.text(content,Rect2(5,1,397,54),"Ground cover",25,INK,820)
	var i:=0
	for code in Art.GROUND:
		var b:=Catalog.button(content,Rect2(1+i%2*201,64+floori(i/2.)*104,191,94),"",choose_brush.bind(code))
		var chip:=Panel.new()
		chip.add_theme_stylebox_override("panel",UI.box(Art.tile_color(code),Color.TRANSPARENT,12))
		chip.mouse_filter=MOUSE_FILTER_IGNORE
		UI.place(b,chip,Rect2(10,10,171,42))
		UI.text(b,Rect2(5,55,181,33),Art.GROUND[code],17,INK,720,CENTER)
		cards[code]=b
		i+=1
	Catalog.button(content,Rect2(3,493,390,53),"Cover entire yard",fill,LIME)
	Catalog.button(content,Rect2(3,560,390,49),"Restore original ground",clear_ground)

func building() -> void:
	UI.text(content,Rect2(5,1,397,48),"Roof shape",23,INK,820)
	var i:=0
	for code in Art.ROOFS:
		cards[code]=Catalog.button(content,Rect2(2+i%2*201,53+floori(i/2.)*57,191,48),Art.ROOFS[code],roof.bind(code))
		i+=1
	colors("Roof color","roof",241)
	colors("Siding","walls",428)

func colors(label:String,section:String,top:int) -> void:
	UI.text(content,Rect2(5,top,273,44),label,20,INK,820)
	palette[section]={}
	var i:=0
	for code in Art.COLORS:
		var b:=Catalog.button(content,Rect2(2+i%6*66,top+47+floori(i/6.)*58,59,52),"",color.bind(section,code))
		b.tooltip_text=Art.COLORS[code]
		palette[section][code]=b
		i+=1

func refresh() -> void:
	if controls.has("grounds"):
		controls.grounds.text="Grounds   ·   "+DESIGNS[draft.get("grounds","lawn")]
		controls.grounds.disabled=busy
	if controls.has("garage"):
		controls.garage.disabled=busy
		controls.garage.text="Move garage right" if view.model.address.flipPlan else "Move garage left"
	controls.save.disabled=busy or (draft==state.exterior and not stale)
	controls.save.text="Saving…" if busy else "Review update" if stale else "Save changes" if draft!=state.exterior else "Saved"
	controls.undo.disabled=busy or undo.is_empty()
	controls.redo.disabled=busy or redo.is_empty()
	controls.turn_left.text="−90°" if held else Bindings.hint("Q   Left")
	controls.turn_right.text="+90°" if held else Bindings.hint("E   Right")
	for button in [controls.turn_left,controls.turn_right]:button.disabled=busy
	controls.delete.disabled=busy or moving<0 and hovered<0
	refresh_cards()
	hint()

func refresh_cards() -> void:
	count.text="%d / %d placed"%[draft.objects.size(),object_limit()]
	for code in cards:
		var active:bool=code==held.get("definitionId") if tab=="Garden" else code==brush if tab=="Ground" else code==draft.roof.styleId
		Catalog.skin(cards[code],LIME if active else PALE,active)
	for key in palette:
		var selected:String=swatch if key=="prop" else draft.roof.colorId if key=="roof" else draft.wallColorId
		for code in palette[key]:
			var b:Button=palette[key][code]
			var shade:=Art.swatch(code)
			UI.skin(b,shade,INK if code==selected else Color.TRANSPARENT,shade.lightened(.1),15)
			b.text="✓" if code==selected else ""
			for slot in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
				b.add_theme_color_override(slot,INK if shade.get_luminance()>.48 else WHITE)

func hint() -> void:
	var text:="Choose a decoration, or click one in the yard to move it."
	if tab=="Building":text=Bindings.hint("Choose a roof and siding. Use Q and E to turn the view.")
	elif tab=="Ground":text="Click a tile or drag across the yard to lay "+str(Art.GROUND[brush]).to_lower()+"."
	elif held:text="±90° or wheel   Rotate     ·     Click   Place     ·     Right click   Cancel"
	elif hovered>=0:text=Bindings.hint("Click to move   ·   X to remove")
	elif state.rental:text="Decorate the yard. Rental roofs and walls stay fixed."
	if issue:text=issue
	if Time.get_ticks_msec()<note_until:text=visible_note
	tip.text=text
	tip.add_theme_color_override("font_color",GOLD if issue else WHITE)

func _process(_delta:float) -> void:
	if note_until and Time.get_ticks_msec()>=note_until:
		note_until=0
		hint()

func say(message:String) -> void:
	visible_note=message
	note_until=Time.get_ticks_msec()+3600
	hint()

func remember() -> void:
	note_until=0
	undo.push_back(draft.duplicate(true))
	if undo.size()>64:undo.pop_front()
	redo.clear()

func history(forward:bool) -> void:
	if busy:return
	var source:=redo if forward else undo
	var other:=undo if forward else redo
	if not source:return
	cancel()
	other.push_back(draft)
	draft=source.pop_back()
	redraw()

func redraw() -> void:
	view.model.show_layout(draft)
	view.camera()
	aim(target)
	refresh()

func toggle_overhead() -> void:
	if busy:return
	view.overhead=not view.overhead
	controls.overhead.text="Angled view" if view.overhead else "Overhead"
	turn(0)

func object_limit() -> int:
	return 24*int(state.get("yard",{}).get("parcel",{}).get("squares",1))

func move_garage() -> void:
	if busy or state.rental or not controls.has("garage"):return
	cancel()
	remember()
	var left:bool=not view.model.address.flipPlan
	if left==view.model.default_left and not state.exterior.has("garageSide"):draft.erase("garageSide")
	else:draft.garageSide="left" if left else "right"
	redraw()
	turn(0)
	say("Garage and driveway moved to the %s. The garden followed."%("left" if left else "right"))

func roof(code:String) -> void:
	if busy or state.rental or draft.roof.styleId==code:return
	remember()
	draft.roof.styleId=code
	redraw()

func color(section:String,code:String) -> void:
	if busy:return
	if section=="prop":
		swatch=code
		if held:
			held.colorId=code
			view.hold(held)
			aim(target)
		refresh()
		return
	if state.rental:return
	if (draft.roof.colorId if section=="roof" else draft.wallColorId)==code:return
	remember()
	if section=="roof":draft.roof.colorId=code
	else:draft.wallColorId=code
	redraw()

func choose_brush(code:String) -> void:
	if busy:return
	note_until=0
	brush=code
	refresh()

func clear_ground() -> void:
	if busy or not draft.cells:return
	var keep:Array=draft.cells.filter(func(c):return not view.model.visible_prop(c))
	if keep.size()==draft.cells.size():return
	remember()
	draft.cells=keep
	redraw()

func fill() -> void:
	if not busy:paint(view.model.boundary.position,view.model.boundary.end-Vector2i.ONE)

func paint(a:Vector2i,b:Vector2i) -> void:
	var area:=Rect2i(a.min(b),abs(a-b)+Vector2i.ONE)
	var rows:Array=draft.cells.filter(func(c):
		var tile:=view.model.local_cell(Vector2i(c.x,c.y))
		return not area.has_point(tile) or not view.model.can_pave(tile))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			if not view.model.can_pave(Vector2i(x,y)):continue
			var coord:=view.model.saved_cell(Vector2i(x,y))
			rows.append({"x":coord.x,"y":coord.y,"surfaceId":brush})
	if draft.cells==rows:return
	remember()
	draft.cells=rows
	redraw()

func select_item(code:String,index:=-1) -> void:
	if busy:return
	cancel()
	moving=index
	if index>=0:
		held=draft.objects[index].duplicate()
		swatch=held.colorId
		var preview:Dictionary=draft.duplicate(true)
		preview.objects.remove_at(index)
		view.model.show_layout(preview)
	else:held={"definitionId":code,"rotation":0,"colorId":swatch}
	view.hold(held)
	aim(target)
	refresh()

func rotate_item(direction:=1) -> void:
	if busy or not held:return
	if view.model.address.get("flipPlan",false):direction=-direction
	held.rotation=posmod(int(held.rotation)+90*direction,360)
	view.hold(held)
	aim(target)

func remove_item() -> void:
	if busy or tab!="Garden":return
	var index:=moving if moving>=0 else hovered
	if index<0:return
	remember()
	draft.objects.remove_at(index)
	cancel()
	redraw()

func cancel() -> void:
	if not view:return
	var restore:=moving>=0
	paint_start=Preview.EMPTY
	note_until=0
	held={}
	moving=-1
	view.hold({})
	if restore:view.model.show_layout(draft)
	aim(target)
	refresh()

func aim(tile:Vector2i) -> void:
	target=tile
	issue=""
	hovered=-1
	if tile!=Preview.EMPTY and tab=="Garden":
		for i in draft.objects.size():
			var item:Dictionary=draft.objects[i]
			if moving!=i and view.model.local_cell(Vector2i(item.x,item.y))==tile:
				hovered=i
				break
		if held:
			issue=view.model.prop_issue(tile)
			if hovered>=0:issue="That spot is taken."
			elif moving<0 and draft.objects.size()>=object_limit():issue="All %d spaces are in use. Remove a piece first."%object_limit()
	var show_grid:=not held.is_empty() or tab=="Ground"
	view.reserved=not held.is_empty()
	view.point(tile if show_grid or hovered>=0 else Preview.EMPTY,not issue,show_grid,paint_start)
	controls.delete.disabled=busy or moving<0 and hovered<0
	hint()

func drop() -> void:
	if not held or target==Preview.EMPTY or issue or busy:return
	remember()
	var coord:=view.model.saved_cell(target)
	var item:=held.merged({"x":coord.x,"y":coord.y},true)
	if moving>=0:draft.objects[moving]=item
	else:draft.objects.append(item)
	moving=-1
	cancel()
	redraw()

func turn_button(direction:int) -> void:
	if held and direction:rotate_item(direction)
	else:turn(direction)

func turn(direction:int) -> void:
	if not direction:
		view.zoom=1.
		view.yaw=0. if view.overhead else -.28
	view.spin(direction*.25)
	aim(Preview.EMPTY)

func stage_input(event:InputEvent) -> void:
	if busy or dialog or not event is InputEventMouse:return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
		view.spin(-.004*event.relative.x)
	var tile:=view.location(event.position,draft.objects if tab=="Garden" and not held else [])
	if tile!=target:aim(tile)
	if not event is InputEventMouseButton:return
	if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and paint_start!=Preview.EMPTY:
		var first:=paint_start
		paint_start=Preview.EMPTY
		if tile!=Preview.EMPTY:paint(first,tile)
		aim(tile)
		return
	if not event.pressed:return
	match event.button_index:
		MOUSE_BUTTON_RIGHT:cancel()
		MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP:
			var step:=1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1
			if held:rotate_item(step)
			else:
				view.zoom=clampf(view.zoom+step*.11,.85,1.66)
				view.camera()
				aim(view.location(event.position))
		MOUSE_BUTTON_LEFT:
			if tile==Preview.EMPTY:return
			if tab=="Ground":
				paint_start=tile
				aim(tile)
			elif held:drop()
			elif hovered>=0:select_item(draft.objects[hovered].definitionId,hovered)

func _input(event:InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:return
	if game is Node and is_instance_valid(game.get("notebook")):return
	if event.keycode==KEY_ESCAPE:back()
	elif not view or busy or dialog:return
	elif event.is_command_or_control_pressed():
		match event.keycode:
			KEY_S:save()
			KEY_Z:history(event.shift_pressed)
			KEY_Y:history(true)
			_:return
	else:
		match Bindings.code(event):
			KEY_Q:turn(-1)
			KEY_E:turn(1)
			KEY_HOME:turn(0)
			KEY_X,KEY_DELETE:remove_item()
			_:return
	get_viewport().set_input_as_handled()

func save() -> void:
	if busy:return
	if stale:
		confirm(true)
		return
	if state.exterior==draft:return
	cancel()
	busy=true
	refresh()
	game.api.post_json(PATH,{"id":id,"kind":kind,"version":state.version,"exterior":draft},saved)

func saved(ok:bool,result:Dictionary,status:int) -> void:
	if not is_inside_tree():return
	busy=false
	if ok:
		state=result
		draft=state.exterior.duplicate(true)
		redraw()
		say("Exterior saved.")
	else:
		stale=status==409
		say(result.get("error",{}).get("message","Couldn’t save your edits."))
		refresh()

func back() -> void:
	if busy:return
	if dialog:
		dismiss()
	elif held:cancel()
	elif draft and draft!=state.exterior:confirm(false)
	else:close()

func confirm(reload:bool) -> void:
	dialog=UI.block(paper,Rect2(0,0,1600,900),Color("041b32b8"))
	dialog.mouse_filter=MOUSE_FILTER_STOP
	var box:=Panel.new()
	box.add_theme_stylebox_override("panel",UI.box(WHITE,Color.TRANSPARENT,24))
	UI.place(dialog,box,Rect2(448,335,704,229))
	UI.text(box,Rect2(20,18,664,55),"Reload the latest exterior?" if reload else "Leave without saving?",28,INK,820,CENTER)
	UI.text(box,Rect2(18,76,668,53),"Unsaved changes will be lost.",18,INK,620,CENTER)
	Catalog.button(box,Rect2(27,149,310,54),"Reload" if reload else "Discard changes",reload_latest if reload else close)
	Catalog.button(box,Rect2(352,149,325,54),"Keep editing",dismiss,LIME).grab_focus()

func reload_latest() -> void:
	dismiss()
	load_property()

func dismiss() -> void:
	controls.erase("designs")
	controls.erase("apply_grounds")
	dialog.queue_free()
	dialog=null

func close() -> void:
	hide()
	closed.emit()
	queue_free()

extends "res://scripts/exterior_editor.gd"
## The garden catalog is a tool in HomeBuilder. Only the shared builder
## owns navigation, history, permissions, the pending bill and persistence.
const Elevation=preload("res://scripts/home_lot_preview.gd")
const Draft=preload("res://scripts/home_draft.gd")
var builder
var source_walls:Array
var source_garage:Dictionary={}
var show_roof:=false
var landscape:Grounds
var grab:=Vector2.INF
var dragging:=false
var erase_index:=-1

func mount(home) -> void:
	builder=home
	kind="home"
	id=builder.draft.state.home.siteId
	set_process_input(false)
	set_process(false)
	UI.place(self,paper,Rect2(Vector2.ZERO,size))
	panel=paper
	count=builder.catalog.total
	view=Preview.new()
	builder.stage.add_child(view)
	view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	controls.delete=builder.controls.store
	read_lot()
	builder.view.camera_changed.connect(frame)
	for label in ["Garden","Ground","Building"]:
		var button:=Catalog.button(panel,Rect2(16+124*tabs.size(),0,117,43),"Decor" if label=="Garden" else label,select_tab.bind(label),PALE,16)
		tabs[label]=button
	if state.rental:
		tabs.Building.disabled=true
		tabs.Building.tooltip_text="Rental walls and roofs stay fixed."
	elif not state.get("snapshot",{}).get("buildSite",false) and state.get("hasGarage",true):
		controls.garage=Catalog.button(panel,Rect2(16,565,365,42),"",move_garage)
		controls.garage.tooltip_text="Swap sides from the street. The garden and driveway follow the garage."
	if state.has("parcelShape"):
		controls.grounds=Catalog.button(panel,Rect2(16,565,365,42),"Landscape grounds",open_grounds)

func release() -> void:
	builder.view.camera_changed.disconnect(frame)
	if landscape:landscape.free()
	view.hold({})
	view.model.free()
	view.hide()
	view.queue_free()
	hide()
	queue_free()

func show_plan(on:bool) -> void:
	view.visible=on
	view.model.visible=on
	if landscape:landscape.visible=on

func activate(active:bool) -> void:
	visible=active
	if active:
		if not content:select_tab("Garden")
		else:refresh()
	else:
		aim(Preview.EMPTY)
		view.point(Preview.EMPTY,true,false)
	read_lot()

func read_lot() -> void:
	var home:Draft=builder.draft
	var covered:bool=builder.editing_yard and tab=="Building"
	var changed:=not is_same(state,home.state.outside) or covered!=show_roof
	# Removing or undoing a sliding door need not change a single wall.
	if source_garage!=home.floors[0].get("garage",{}):changed=true
	if not changed:
		changed=source_walls.size()!=(home.floors.size() if covered else 1)
		for i in source_walls.size():
			if changed or not is_same(source_walls[i],home.floors[i].walls):
				changed=true
				break
	if not changed and is_same(draft,home.yard):return
	state=home.state.outside
	draft=home.yard
	if changed:
		show_roof=covered
		source_garage=home.floors[0].get("garage",{}).duplicate()
		var snapshot:=Elevation.shell(home,show_roof)
		source_walls.clear()
		for i in snapshot.levels.size():source_walls.append(home.floors[i].walls)
		var place:Dictionary=state.merged({"kind":kind,"id":id,"exterior":draft,
			"snapshot":snapshot,"stories":home.floors.size(),"fromInside":not show_roof},true)
		if not view.surface:view.attach(builder.view,place)
		else:view.model.setup(place)
	else:view.model.show_layout(draft)
	if draft.objects and not view.icons:view.make_atlas()
	update_landscape()
	if builder.editing_yard:
		aim(Preview.EMPTY)
		refresh()

# Both input paths use the room's orthographic lens. Fit the whole deed,
# including an off-centre house or a mirrored garage, on Fit and resize.
func frame() -> void:
	var room=builder.view
	if room.eye_view:return
	var bounds:=view.model.boundary
	if landscape:
		var parcel:Dictionary=state.yard.parcel
		var extra:Vector2i=Vector2i(int(parcel.across)-1,int(parcel.back)-1)*Art.Facade.LOT
		if view.model.extra_left:extra.x=-extra.x
		bounds=bounds.merge(Rect2i(bounds.position+Vector2i(extra.x,-extra.y),bounds.size))
	var center:=Vector2(bounds.position)+Vector2(bounds.size)*.5+view.model.yard_origin
	var extent:=Vector2(bounds.size)*view.model.transform.basis.x.length()
	var yaw:float=room.angle-(PI*.25 if view.overhead else 0.)
	var pitch:=PI*.5-.0001 if view.overhead else PI*.225
	var width:=absf(cos(yaw))*extent.x+absf(sin(yaw))*extent.y
	var depth:=absf(sin(yaw))*extent.x+absf(cos(yaw))*extent.y
	var height:float=Art.Facade.STOREY*view.model.address.snapshot.levels.size()+1.8 if show_roof else 3.
	var aspect:float=room.size.max(Vector2.ONE).aspect()
	var fitted:=maxf(width+1.2,(depth*sin(pitch)+height*cos(pitch)+1.2)*aspect)
	var focus:Vector3=view.model.transform*Vector3(center.x,height*.5,center.y)+room.pan
	var back:=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var lens:=view.lens
	lens.size=fitted*room.zoom
	var distance:=maxf(55.+height,lens.size/aspect+height+24.)
	lens.far=maxf(140.,distance*2.1)
	lens.look_at_from_position(room.room.to_global(focus+back*distance),room.room.to_global(focus))
	room.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*room.sunlight.basis.z)
	view.queue_redraw()

func select_tab(next:String) -> void:
	if next=="Garden" and not view.icons:view.make_atlas()
	super.select_tab(next)
	if not content:return
	content.position=Vector2(29,49)
	content.scale=Vector2.ONE*.84
	read_lot()

func refresh() -> void:
	if controls.has("grounds"):
		controls.grounds.visible=tab!="Building" and not builder.draft.floors[0].get("buildSite",false)
		controls.grounds.text="Landscape grounds   ·   "+DESIGNS[draft.get("grounds","lawn")]
	if controls.has("garage"):
		controls.garage.visible=tab=="Building" and not view.model.address.snapshot.get("buildSite",false)
		controls.garage.text="Move garage right" if view.model.address.flipPlan else "Move garage left"
	if builder.editing_yard:
		refresh_cards()
		builder.update_controls()

func hint() -> void:
	# The home HUD shows the active object and placement error in its toast.
	controls.delete.disabled=busy or tab!="Garden" or moving<0 and hovered<0

func guidance() -> String:
	if held:return "Turn with ±90° or the wheel   ·   Click to place   ·   Right click cancels"
	if tab=="Ground":return "Drag tiles   ·   Shift + click covers the yard   ·   Right click to finish"
	if tab=="Building":return Bindings.hint("Choose a roof and siding   ·   Q / E to turn   ·   Wheel to zoom")
	return "Click to move   ·   Ctrl to remove   ·   Wheel to zoom   ·   Middle drag to pan"

func prompt() -> String:
	if issue:return issue
	if held:return "%s   ·   %d°   ·   %s"%[Art.PROPS[held.definitionId],held.rotation,"Choose a tile" if target==Preview.EMPTY else "Click to place"]
	if hovered>=0:return str(Art.PROPS[draft.objects[hovered].definitionId])+Bindings.hint("   ·   Click to move   ·   X to remove")
	if tab=="Ground":
		var count_tiles:="" if paint_start==Preview.EMPTY or target==Preview.EMPTY else "   ·   %d × %d"%[absi(target.x-paint_start.x)+1,absi(target.y-paint_start.y)+1]
		return str(Art.GROUND[brush])+count_tiles
	return ""

func say(message:String) -> void:
	builder.say(message)

# Render a preset on the adjoining land using the same district mesh,
# anchored in plan space. Keep it across furniture and decoration edits.
func update_landscape() -> void:
	var place:=view.model.address
	var design:String="lawn" if Art.Facade.custom(place) else place.exterior.get("grounds","lawn")
	if landscape and landscape.get_meta("design")!=design:landscape.free()
	if design!="lawn" and place.has("parcelShape"):
		if not landscape:
			landscape=Grounds.new()
			landscape.set_meta("design",design)
			builder.view.room.add_child(landscape)
			landscape.visible=view.model.visible
			landscape._paint=view.model.surface
			landscape.extra_grounds(place,{})
			landscape._bake(landscape)
		var street:=Art.Facade.to_street(place,builder.draft.limit.size,0,Grounds.door_offset(place),place.exterior)
		landscape.transform=street.affine_inverse()
	view.grid_sections.clear()
	frame()

func open_grounds() -> void:
	if busy or builder.dialog or not state.has("parcelShape"):return
	cancel()
	view.point(Preview.EMPTY,true,false)
	dialog=UI.block(builder,Rect2(0,0,1600,900),Color.TRANSPARENT)
	dialog.mouse_filter=MOUSE_FILTER_STOP
	builder.dialog=dialog
	var box:=Panel.new()
	box.add_theme_stylebox_override("panel",UI.box(WHITE,Color.TRANSPARENT,24))
	UI.place(dialog,box,Rect2(Vector2.ZERO,builder.catalog.size))
	controls.grounds_panel=box
	fit_grounds()
	UI.text(box,Rect2(22,12,354,47),"Landscape grounds",25,INK,780,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(box,Rect2(22,65,350,100),"Choose a design for the extra land. Open lawn brings back any paving and decorations you placed there.",17,MID,610).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	controls.designs={}
	for design in DESIGNS:
		controls.designs[design]=Catalog.button(box,Rect2(16,186+78*controls.designs.size(),365,62),DESIGNS[design],try_design.bind(design),PALE,19)
	Catalog.button(box,Rect2(16,650,149,56),"Cancel",dismiss)
	controls.apply_grounds=Catalog.button(box,Rect2(175,650,206,56),"Use design",apply_grounds,LIME)
	var current:String=draft.get("grounds","lawn")
	try_design(current)
	controls.designs[current].grab_focus()

func fit_grounds() -> void:
	controls.grounds_panel.position=builder.catalog.position
	controls.grounds_panel.scale=builder.catalog.scale

func try_design(design:String) -> void:
	dialog.set_meta("design",design)
	for key in controls.designs:Catalog.skin(controls.designs[key],LIME if key==design else PALE)
	if design==view.model.address.exterior.get("grounds","lawn"):return
	view.model.show_layout(draft.merged({"grounds":design},true))
	update_landscape()

func apply_grounds() -> void:
	var design:String=dialog.get_meta("design")
	if design!=draft.get("grounds","lawn"):
		if design!=view.model.address.exterior.get("grounds","lawn"):try_design(design)
		# try_design already built the immutable replacement in the scene.
		draft=view.model.address.exterior
		builder.draft.set_yard(draft)
		say(DESIGNS[design]+" selected. Save changes to update the grounds.")
		refresh()
	dismiss()

func dismiss() -> void:
	builder.dialog=null
	controls.erase("grounds_panel")
	super.dismiss()
	if not is_same(view.model.address.exterior,draft):
		view.model.show_layout(draft)
		update_landscape()
	aim(Preview.EMPTY)

func remember() -> void:
	# The old design is still referenced by the shared undo stack and by
	# the server snapshot. Copy only when committing an actual edit.
	draft=draft.duplicate(true)

func redraw() -> void:
	builder.draft.set_yard(draft)
	super.redraw()
	update_landscape()

func turn(direction:int) -> void:
	# Moving the garage must not reset the room camera.
	if direction:builder.camera(KEY_Q if direction<0 else KEY_E)

func toggle_overhead() -> void:
	if busy:return
	view.overhead=not view.overhead
	frame()
	builder.aim()
	builder.update_controls()

func placing() -> bool:
	return not held.is_empty() or paint_start!=Preview.EMPTY or erase_index>=0

func cancel() -> void:
	erase_index=-1
	grab=Vector2.INF
	dragging=false
	super.cancel()

func cancel_tool() -> void:
	if tab=="Ground" and paint_start==Preview.EMPTY:select_tab("Garden")
	else:cancel()

func point_at(pos:Vector2) -> void:
	var tile:Vector2i=Preview.EMPTY
	if Rect2(Vector2.ZERO,view.size).has_point(pos):
		tile=view.location(pos,draft.objects if tab=="Garden" and not held else [])
	if tile!=target:aim(tile)

func stage_input(event:InputEvent) -> void:
	if busy or dialog or not event is InputEventMouse:return
	if not Rect2(Vector2.ZERO,view.size).has_point(event.position):
		if event is InputEventMouseButton and not event.pressed and event.button_index==MOUSE_BUTTON_LEFT:cancel()
		aim(Preview.EMPTY)
		return
	var tile:=target
	if grab!=Vector2.INF and grab.distance_to(event.position)>5.:dragging=true
	if not event is InputEventMouseButton:return
	if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
		cancel_tool()
		return
	if event.button_index!=MOUSE_BUTTON_LEFT:return
	if not event.pressed:
		if paint_start!=Preview.EMPTY:
			var first:=paint_start
			paint_start=Preview.EMPTY
			if tile!=Preview.EMPTY:paint(first,tile)
			else:say("Stroke cancelled.")
			aim(tile)
		elif erase_index>=0:
			if erase_index==hovered:remove_item()
			erase_index=-1
		elif dragging:
			if tile==Preview.EMPTY:cancel()
			else:drop()
		grab=Vector2.INF
		dragging=false
		return
	builder.timeout=0
	if tile==Preview.EMPTY:return
	if tab=="Ground":
		if event.shift_pressed:fill()
		else:
			paint_start=tile
			aim(tile)
	elif held:drop()
	elif hovered>=0:
		if event.ctrl_pressed:erase_index=hovered
		else:
			select_item(draft.objects[hovered].definitionId,hovered)
			grab=event.position

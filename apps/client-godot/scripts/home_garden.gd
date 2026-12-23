extends "res://scripts/exterior_editor.gd"
## The garden catalog is a tool in HomeBuilder. Only the shared builder
## owns navigation, history, permissions, the pending bill and persistence.
const Elevation=preload("res://scripts/home_lot_preview.gd")
const Draft=preload("res://scripts/home_draft.gd")
var builder
var sky:Panel
var source_floors:Array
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
	panel=Panel.new()
	panel.add_theme_stylebox_override("panel",UI.box(WHITE,Color.TRANSPARENT,24))
	UI.place(paper,panel,Rect2(Vector2.ZERO,size))
	UI.text(panel,Rect2(22,10,218,43),"Home garden",25,INK,780,HORIZONTAL_ALIGNMENT_LEFT,true)
	count=UI.text(panel,Rect2(231,12,145,40),"",16,SEA,800,HORIZONTAL_ALIGNMENT_RIGHT)
	sky=Panel.new()
	sky.mouse_filter=MOUSE_FILTER_IGNORE
	sky.show_behind_parent=true
	sky.add_theme_stylebox_override("panel",UI.box(builder.view.lens.environment.background_color,Color.TRANSPARENT,0))
	builder.stage.add_child(sky)
	sky.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	view=Preview.new()
	sky.add_child(view)
	view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	view.yaw=PI*.25
	controls.delete=builder.controls.store
	read_lot()
	view.mouse_filter=MOUSE_FILTER_IGNORE
	for label in ["Garden","Ground","Building"]:
		var button:=Catalog.button(panel,Rect2(16+124*tabs.size(),61,117,43),label,select_tab.bind(label),PALE,16)
		tabs[label]=button
	if state.rental:
		tabs.Building.disabled=true
		tabs.Building.tooltip_text="Rental walls and roofs stay fixed."
	elif state.get("hasGarage",true):
		controls.garage=Catalog.button(panel,Rect2(16,674,365,42),"",move_garage)
		controls.garage.tooltip_text="Swap sides from the street. The garden and driveway follow the garage."
	if state.has("parcelShape"):
		controls.grounds=Catalog.button(panel,Rect2(16,674,365,42),"Landscape grounds",open_grounds)
	select_tab("Garden")

func read_lot() -> void:
	var home:Draft=builder.draft
	var changed:=not is_same(source_floors,home.floors) or not is_same(state,home.state.outside)
	if not changed and is_same(draft,home.yard):return
	state=home.state.outside
	draft=home.yard
	source_floors=home.floors
	if changed:
		var snapshot:=Elevation.from_draft(home)
		var place:Dictionary=state.merged({"kind":kind,"id":id,"exterior":draft,
			"snapshot":snapshot,"stories":snapshot.levels.size()},true)
		if not view.surface:view.setup(place)
		else:view.model.setup(place)
	else:view.model.show_layout(draft)
	view.camera()
	aim(Preview.EMPTY)
	refresh()

func select_tab(next:String) -> void:
	super.select_tab(next)
	if not content:return
	content.position=Vector2(16,112)
	content.scale=Vector2.ONE*(365./404.)

func refresh() -> void:
	if controls.has("grounds"):
		controls.grounds.visible=tab!="Building"
		controls.grounds.text="Landscape grounds   ·   "+DESIGNS[draft.get("grounds","lawn")]
	if controls.has("garage"):
		controls.garage.visible=tab=="Building"
		controls.garage.text="Move garage right" if view.model.address.flipPlan else "Move garage left"
	refresh_cards()
	if builder.editing_yard:builder.update_controls()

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

func dialog_root() -> Control:
	return builder

func open_grounds() -> void:
	if busy or builder.dialog:return
	super.open_grounds()
	builder.dialog=dialog

func dismiss() -> void:
	builder.dialog=null
	super.dismiss()

func remember() -> void:
	# The old design is still referenced by the shared undo stack and by
	# the server snapshot. Copy only when committing an actual edit.
	draft=draft.duplicate(true)

func redraw() -> void:
	builder.draft.set_yard(draft)
	super.redraw()

func turn(direction:int) -> void:
	if not direction:
		view.zoom=1.
		view.pan=Vector3.ZERO
		view.yaw=0. if view.overhead else PI*.25
	view.spin(direction*PI*.5)
	aim(Preview.EMPTY)

func toggle_overhead() -> void:
	if busy:return
	view.overhead=not view.overhead
	turn(0)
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

func stage_input(event:InputEvent) -> void:
	if busy or dialog or not event is InputEventMouse:return
	if not Rect2(Vector2.ZERO,view.size).has_point(event.position):
		if event is InputEventMouseButton and not event.pressed and event.button_index==MOUSE_BUTTON_LEFT:cancel()
		aim(Preview.EMPTY)
		return
	if held and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		rotate_item(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1)
		return
	view.camera_input(event)
	var tile:=view.location(event.position,draft.objects if tab=="Garden" and not held else [])
	if tile!=target:aim(tile)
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

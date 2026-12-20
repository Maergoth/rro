extends Control
## One draft, two cameras. Tab frees the mouse at eye level. Selecting a
## furnishing returns directly to aiming without losing the player's place.
signal closed(latest:Dictionary)
signal manage_visits
signal edit_outside
const UI=preload("res://scripts/atlas_ui.gd")
const Catalog=preload("res://scripts/home_catalog.gd")
const Draft=preload("res://scripts/home_draft.gd")
const Room=preload("res://scripts/home_room.gd")
const Session=preload("res://scripts/home_session.gd")
const GamePanel=preload("res://scripts/parlor.gd")
const INK:=Color("103957")
const PAPER:=Color("fbfeff")
const LIME:=Color("beef69")
const MINT:=Color("88f0c8")
const MIST:=Color("bedae9")
const GREEN:=Color("51fa99")
const RED:=Color("ff836d")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
var game
var draft:=Draft.new()
var view:=Room.new()
var catalog:=Catalog.new()
var stage:=Control.new()
var hud:=Control.new()
var nav:={}
var controls:={}
var floor_buttons:Array[Button]=[]
var stair_destination:=-1
var pointer:=Vector2(-1,-1)
var hover:Dictionary={}
var piece:Dictionary={}
var tool:=""
var option:=""
var issue:=""
var access:=""
var notice:=""
var timeout:=0
var anchor:=Vector2.INF
var erasing:=false
var filling:=false
var drag_tool:=""
var room_fill:=false
var brush:String:
	get:
		if anchor!=Vector2.INF:return drag_tool
		if erasing and not piece and building and not guest and not view.eye_view and draft.state.home.tenure=="own":return "erase"
		return tool
var stroke:Dictionary={}
var looking:=false
var touring:=false
var pending:=false
var dialog:Control
var toast:Label
var tip:Label
var tools:Control
var click_origin:=Vector2.INF
var hit:Dictionary={}
var dragging:=false
var offset:=Vector2.ZERO
var label_face:=UI.font(700)
var owner_id:=""
var guest:=false
var can_move:=true
var building:=false
var opened_as_editor:=false
var family:=false
var interactions:=preload("res://scripts/home_interactions.gd").new()
var closet:=preload("res://scripts/home_closet.gd").new()
var action_hint:=""
var admission:=""
var session:Session
var group_state:Dictionary={}
var to_street:=false
var end_message:=""
var newer:={}

func setup(host,data:Dictionary,editing:bool,preview:=false,joined:Dictionary={}) -> void:
	game=host
	touring=preview or data.get("preview",false) or data.home.tenure=="preview"
	owner_id=joined.get("ownerId","")
	guest=joined.get("access","owner")!="owner"
	family=data.home.tenure=="family"
	can_move=not touring and not family and joined.get("canMove",true)
	building=editing and can_move
	opened_as_editor=building
	admission=joined.get("access","")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents=true
	draft.setup(data)
	UI.block(self,Rect2(0,0,1600,900),INK)
	UI.place(self,stage,Rect2(0,83,1180,741))
	stage.clip_contents=true
	stage.mouse_filter=MOUSE_FILTER_STOP
	# Live homes share the street's sky. Replacing a temporary sky before
	# its first draw leaks two radiance textures in Godot 4.4 OpenGL.
	view.live_address=not touring and not owner_id.is_empty() and data.home.has("siteId") and game.has_method("exit_home_to_street")
	view.weather.own_sky=not view.live_address
	stage.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.show_behind_parent=true
	view.setup(draft)
	stage.draw.connect(draw_stage)
	stage.gui_input.connect(stage_input)
	stage.mouse_exited.connect(leave_stage)
	UI.place(self,hud,Rect2(0,0,1600,900))
	hud.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(hud,catalog,Rect2(1188,90,397,730))
	if touring or guest or family:
		catalog.hide()
	else:
		catalog.setup(draft,view)
		catalog.selected.connect(select)
	header()
	footer()
	add_child(interactions)
	interactions.setup(self)
	add_child(closet)
	closet.setup(self)
	refresh()
	switch_view(not building)
	if not touring:preload("res://scripts/home_water.gd").prepare(view.lens)
	if joined:
		session=Session.new()
		add_child(session)
		session.setup(self,joined)
		if not guest:interactions.update_pantry()
		hud.show()

func read_local(channel:String) -> void:
	if building or touring or pending or closet.active:return
	if channel=="phone" and not game.bootstrap.character.get("phone",false):
		say("Cellphones are available in the paper outside.")
		return
	unlock()
	hud.hide()
	game.read_local(channel,func():
		if not guest:interactions.update_pantry()
		hud.show()
		capture(),{},view.lens,photo_input)

func photo_input(turn:Vector2,walk:Vector2,dt:float) -> void:
	if not view.eye_view or pending or building or is_instance_valid(dialog) or not is_visible_in_tree():return
	if turn:view.look(turn)
	if interactions.seated:
		if not walk:return
		interactions.stand()
	if view.advance(dt,walk) and owner_id:
		game.directory_view.close()
		exit_to_street()

func header() -> void:
	var head:=UI.block(hud,Rect2(0,0,1600,83),INK)
	head.mouse_filter=MOUSE_FILTER_STOP
	nav.back=UI.back_button(hud,Rect2(21,16,122,51),back)
	UI.text(hud,Rect2(165,6,430,42),draft.state.home.name,29,PAPER,780,HORIZONTAL_ALIGNMENT_LEFT,true)
	var line:="Tour" if touring else "Renting" if draft.state.home.tenure=="rent" else "Owned"
	if family:line="With parents"
	if guest:line="Visiting"
	nav.room=UI.text(hud,Rect2(166,42,444,31),"%s    ·    %.1f m²    ·    %s"%[line,draft.limit.get_area()*.25*draft.floors.size(),draft.state.home.regionName],16,MIST,630)
	nav.view=Catalog.button(hud,Rect2(625,17,188,49),"",toggle_view)
	nav.undo=Catalog.button(hud,Rect2(828,17,89,49),"Undo",history.bind(false))
	nav.redo=Catalog.button(hud,Rect2(924,17,89,49),"Redo",history.bind(true))
	nav.undo.tooltip_text="Undo   ·   Ctrl + Z"
	nav.redo.tooltip_text="Redo   ·   Ctrl + Y"
	nav.money=UI.text(hud,Rect2(1028,8,299,35),"",22,PAPER,790,HORIZONTAL_ALIGNMENT_RIGHT)
	nav.balance=UI.text(hud,Rect2(1028,42,299,30),"",16,MINT,690,HORIZONTAL_ALIGNMENT_RIGHT)
	nav.save=Catalog.button(hud,Rect2(1351,15,226,53),"Save",save,LIME,19)
	nav.save.tooltip_text="Save this home   ·   Ctrl + S"
	nav.build=Catalog.button(hud,Rect2(1351,15,226,53),"Build   B",start_build,LIME,19)
	if touring:
		for node in [nav.save,nav.money,nav.balance,nav.redo,nav.undo]:node.hide()
		UI.text(hud,Rect2(920,18,625,47),"Preview only    ·    Room for %d pieces"%draft.state.home.objectLimit,20,PAPER,700,HORIZONTAL_ALIGNMENT_RIGHT)
	elif guest:
		nav.money.hide()
		nav.rights=UI.text(hud,Rect2(1028,8,299,35),"",21,PAPER,780,HORIZONTAL_ALIGNMENT_RIGHT)
	elif owner_id:
		nav.visitors=Catalog.button(hud,Rect2(478,17,132,49),"Access",show_visitors)
		if not family and draft.state.home.has("siteId"):
			nav.outside=Catalog.button(hud,Rect2(464,17,147,49),"Edit outside",open_yard)
			nav.outside.tooltip_text="Garden and paving" if draft.state.home.tenure=="rent" else "Garden, paving, garage and finishes"
	if owner_id and not touring:
		nav.group=Catalog.button(hud,Rect2(625,17,188,49),"Group up   G",group_up)

func footer() -> void:
	tools=UI.block(hud,Rect2(0,824,1600,76),INK)
	tools.mouse_filter=MOUSE_FILTER_STOP
	controls.left=Catalog.button(tools,Rect2(20,14,90,48),"Q   Left",camera.bind(KEY_Q))
	controls.right=Catalog.button(tools,Rect2(117,14,104,48),"E   Right",camera.bind(KEY_E))
	controls.fit=Catalog.button(tools,Rect2(228,14,77,48),"Fit",camera.bind(KEY_HOME))
	controls.focus=Catalog.button(tools,Rect2(20,14,135,48),"Resume",capture)
	controls.entry=Catalog.button(tools,Rect2(163,14,140,48),"Front door",camera.bind(KEY_HOME))
	if draft.floors.size()>1:
		for index in draft.floors.size():
			var b:=Catalog.button(tools,Rect2(314+97*index,14,89,48),"Floor %d"%(index+1),change_level.bind(index))
			b.tooltip_text="Page Up / Page Down"
			floor_buttons.append(b)
	tip=UI.text(tools,Rect2(320,0,856,73),"",17,MIST,670,CENTER)
	controls.rotate=Catalog.button(tools,Rect2(1190,14,122,48),"R   Rotate",rotate_piece)
	controls.store=Catalog.button(tools,Rect2(1320,14,134,48),"X   Store",store)
	controls.cancel=Catalog.button(tools,Rect2(1462,14,121,48),"Cancel",cancel)
	if guest:controls.store.hide()
	if touring:
		for node in [controls.rotate,controls.store,controls.cancel]:node.hide()
	toast=UI.text(self,Rect2(0,0,0,0),"",17,PAPER,720,CENTER)
	toast.add_theme_stylebox_override("normal",UI.box(Color("082b42ed"),Color.TRANSPARENT,18))

func switch_view(first:bool) -> void:
	if pending:return
	if first and tool and not piece:cancel()
	unlock()
	anchor=Vector2.INF
	hit={}
	dragging=false
	offset=Vector2.ZERO
	hover={}
	nav.view.text="Floor plan   V" if first else "First person   V"
	controls.focus.visible=first
	controls.entry.visible=first
	for b in [controls.left,controls.right,controls.fit]:b.visible=not first
	stage.position=Vector2.ZERO if first else Vector2(0,83)
	stage.size=Vector2(1600,900) if first else Vector2(1180 if building and not guest else 1600,741)
	view.perspective(first)
	if first:capture()
	else:
		pointer=stage.get_local_mouse_position()
		aim()
	update_controls()

func toggle_view() -> void:
	if not building and not touring:return
	switch_view(not view.eye_view)

func change_level(index:int) -> void:
	if pending or is_instance_valid(dialog) or draft.level==index or index<0 or index>=draft.floors.size():return
	interactions.clear_target()
	hit={}
	dragging=false
	offset=Vector2.ZERO
	anchor=Vector2.INF
	draft.select_level(index)
	refresh()
	if session:session.until_sync=0.

func start_build() -> void:
	if not can_move or pending or building or is_instance_valid(dialog):return
	building=true
	unlock()
	if not view.eye_view:stage.size=Vector2(1180 if not guest else 1600,741)
	update_controls()
	aim()

func finish_build() -> void:
	cancel()
	building=false
	opened_as_editor=false
	switch_view(true)

func capture() -> void:
	if not view.eye_view or pending or is_instance_valid(dialog):return
	if not preload("res://scripts/pointer_capture.gd").capture(self):return
	looking=true
	hud.hide()
	pointer=stage.size*.5
	aim()

func unlock() -> void:
	if is_instance_valid(closet) and closet.active:closet.close()
	if looking:interactions.clear_target()
	if looking and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	looking=false
	if is_instance_valid(hud):hud.show()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		unlock()
		hit={}
		dragging=false
		anchor=Vector2.INF
		erasing=false
		filling=false
		if draft.state:aim()

func _exit_tree() -> void:
	unlock()

func show_visitors() -> void:
	if not pending and not guest and not touring:manage_visits.emit()

func open_yard() -> void:
	if not building or pending or guest or family or touring or is_instance_valid(dialog):return
	unlock()
	erasing=false
	filling=false
	cancel()
	edit_outside.emit()

func group_up() -> void:
	if pending or touring or building or not session or is_instance_valid(dialog):return
	unlock()
	dialog=preload("res://scripts/home_group.gd").new()
	UI.place(self,dialog,Rect2(0,0,1600,900))
	dialog.setup(self)

func exit_to_street() -> void:
	if pending or not owner_id or building or tool or hit:return
	to_street=true
	unlock()
	back()

func visit_ended(message:String) -> void:
	end_message=message
	to_street=false
	close()

func permissions(allowed:bool,kind:String) -> void:
	allowed=allowed and not family and not touring
	if can_move==allowed and admission==kind:return
	admission=kind
	can_move=allowed
	if not allowed:
		building=false
		if is_instance_valid(dialog) and not dialog is GamePanel:dismiss()
		cancel()
		draft.setup(newer if newer else draft.state)
		newer={}
		refresh()
		if not view.eye_view:switch_view(true)
	update_controls()
	say("You can rearrange furniture." if allowed else "Your host has set this visit to view only.")

func receive_layout(latest:Dictionary) -> void:
	if newer and latest.version<=newer.version:return
	if closet.active:closet.close()
	if not draft.merge_saved(latest):
		newer=latest
		update_controls()
		say("This room changed. Review the update before saving.")
		return
	newer={}
	if tool or hit:cancel()
	# The cabinet lease checks the revised plan. A visitor's game can keep
	# running across unrelated furniture edits and rearrangement permissions.
	if is_instance_valid(dialog) and not dialog is GamePanel and not draft.dirty():dismiss()
	refresh()
	say("Home updated.")

func back() -> void:
	if pending:return
	if is_instance_valid(dialog):
		dismiss()
		return
	if tool or hit or anchor!=Vector2.INF:
		cancel()
		return
	if looking:
		unlock()
		return
	if not draft.dirty():
		if building and not opened_as_editor:finish_build()
		else:close()
		return
	dialog=UI.block(self,Rect2(0,0,1600,900),Color("041b32b8"))
	dialog.mouse_filter=MOUSE_FILTER_STOP
	var box:=Panel.new()
	box.add_theme_stylebox_override("panel",UI.box(PAPER,Color.TRANSPARENT,24))
	UI.place(dialog,box,Rect2(484,335,632,229))
	UI.text(box,Rect2(25,18,582,59),"Leave without saving?",30,INK,810,CENTER,true)
	UI.text(box,Rect2(22,81,588,42),"Unsaved edits will be lost. You won’t be charged.",18,INK,610,CENTER)
	Catalog.button(box,Rect2(29,149,275,54),"Discard changes",discard)
	Catalog.button(box,Rect2(320,149,281,54),"Keep editing",dismiss,LIME).grab_focus()

func dismiss() -> void:
	if dialog is GamePanel:dialog.close()
	else:dialog.queue_free()
	dialog=null
	to_street=false

func discard() -> void:
	if opened_as_editor:
		close()
		return
	dismiss()
	draft.setup(newer if newer else draft.state)
	newer={}
	refresh()
	finish_build()

func close() -> void:
	unlock()
	if session:session.leave()
	closed.emit(draft.state)
	queue_free()

func save() -> void:
	if pending or not building:return
	if newer:
		review_update()
		return
	if not draft.dirty():
		finish_build()
		return
	if access:
		say(access)
		return
	if draft.costs>draft.state.cashCents:
		say("You need "+UI.money(draft.costs-draft.state.cashCents)+" more. Undo a purchase or build a smaller area.")
		return
	cancel()
	pending=true
	update_controls()
	if session:session.save(draft.payload())
	else:game.api.post_json("/v1/housing",draft.payload(),saved)

func review_update() -> void:
	if is_instance_valid(dialog):return
	unlock()
	dialog=UI.block(self,Rect2(0,0,1600,900),Color("041b32b8"))
	dialog.mouse_filter=MOUSE_FILTER_STOP
	var box:=Panel.new()
	box.add_theme_stylebox_override("panel",UI.box(PAPER,Color.TRANSPARENT,24))
	UI.place(dialog,box,Rect2(448,335,704,229))
	UI.text(box,Rect2(20,18,664,55),"Someone else edited the room",27,INK,820,CENTER)
	UI.text(box,Rect2(18,76,668,53),"Reload to discard your unsaved edits, or undo conflicting moves.",18,INK,620,CENTER)
	Catalog.button(box,Rect2(27,149,310,54),"Reload saved home",reload_saved)
	Catalog.button(box,Rect2(352,149,325,54),"Keep editing",dismiss,LIME).grab_focus()

func reload_saved() -> void:
	dismiss()
	cancel()
	draft.setup(newer)
	newer={}
	refresh()

func saved(ok:bool,data:Dictionary,_code:int) -> void:
	pending=false
	if ok:
		var charge:int=draft.costs
		draft.setup(data)
		refresh()
		finish_build()
		say("Home saved"+("   ·   Paid "+UI.money(charge) if charge else ""))
	else:
		say(data.get("error",{}).get("message","Couldn’t save. Your draft is still here."))
		update_controls()

func say(message:String) -> void:
	notice=message
	timeout=Time.get_ticks_msec()+3400

func refresh() -> void:
	view.refresh()
	access=draft.all_access_issue()
	if not touring and not guest and not family:
		catalog.refresh()
		catalog.highlight(tool,option)
	update_controls()
	aim()

func update_controls() -> void:
	var at_limit:bool=draft.placed>=draft.state.home.objectLimit
	var show_floors:=not floor_buttons.is_empty() and (building or touring)
	for index in floor_buttons.size():
		var b:=floor_buttons[index]
		b.visible=show_floors
		b.disabled=pending
		Catalog.skin(b,LIME if index==draft.level else Catalog.PALE)
	controls.entry.text="Landing" if draft.level else "Front door"
	controls.entry.tooltip_text=controls.entry.text+"   ·   Home"
	tip.position.x=516 if show_floors else 320
	tip.size.x=1176-tip.position.x
	nav.build.visible=can_move and not building
	nav.view.visible=building or touring
	if nav.has("outside"):
		nav.visitors.visible=not building
		nav.outside.visible=building
		nav.outside.disabled=pending
	if nav.has("group"):nav.group.visible=not building
	catalog.visible=building and not guest
	for item in [nav.undo,nav.redo,nav.save,controls.rotate,controls.cancel]:item.visible=building
	controls.store.visible=building and not guest
	nav.balance.visible=building or guest or family
	nav.undo.disabled=pending or not draft.undo_stack
	nav.redo.disabled=pending or not draft.redo_stack
	nav.save.disabled=pending or (not newer and draft.dirty() and (not access.is_empty() or draft.costs>draft.state.cashCents))
	nav.save.tooltip_text="Construction %s   ·   Furniture %s   ·   Ctrl + S"%[UI.money(draft.build_cost),UI.money(draft.costs-draft.build_cost)]
	nav.save.text="Saving…" if pending else "Save   ·   "+UI.money(draft.costs) if draft.costs else "Save changes" if draft.dirty() else "Done"
	if newer:nav.save.text="Review update"
	nav.money.text=UI.money(draft.state.cashCents)+" cash"
	nav.balance.text=UI.money(draft.state.cashCents-draft.costs)+" after save"
	if family:nav.balance.text="%d%% of income"%int(draft.state.home.incomePercent)
	if guest:
		nav.rights.text="House key" if admission=="key" else "One visit"
		nav.balance.text="Can move furniture" if can_move else "Visit only"
	controls.rotate.disabled=not piece
	controls.store.disabled=not piece or not view.targets.has(piece.id)
	controls.store.text="X   Remove" if piece and not draft.owned.has(piece.id) else "X   Store"
	controls.cancel.disabled=not tool
	tip.text="Wheel to zoom   ·   Middle drag to pan   ·   Click furniture to move"
	if at_limit and not guest:tip.text="Placement limit reached. Select a piece and press X to free space."
	if view.eye_view:tip.text="WASD to walk   ·   Mouse to aim   ·   B to open the catalog"
	if view.eye_view and guest:tip.text="WASD to walk   ·   Click furniture to move it   ·   Ctrl + S to save"
	if piece:tip.text="Half-tile snap   ·   Wheel or R rotates   ·   Right click cancels"
	if tool=="floor":tip.text="Drag tiles   ·   Shift + click fills the room   ·   Ctrl erases walls"
	if tool=="switch":tip.text="Click a solid wall to add or remove a switch   ·   Right click to finish"
	if tool in Catalog.TOOLS:tip.text="Drag along a grid edge   ·   Ctrl erases walls   ·   Right click to finish"
	if tool=="solid":tip.text="Drag from a corner   ·   Shift + click paints the room   ·   Ctrl erases"
	if not building:tip.text="WASD to walk   ·   Click to interact   ·   Tab for menu" if view.eye_view else "Wheel to zoom   ·   Middle drag to pan   ·   V to walk inside"
	if access:tip.text=access
	if draft.costs>draft.state.cashCents:tip.text="Over budget by "+UI.money(draft.costs-draft.state.cashCents)+"   ·   Undo to reduce the bill"
	tip.add_theme_color_override("font_color",RED if access or draft.costs>draft.state.cashCents else MIST)
	stage.queue_redraw()

func history(forward:bool) -> void:
	if pending or not building:return
	cancel()
	draft.history(forward)
	if newer and draft.merge_saved(newer):newer={}
	refresh()

func cancel() -> void:
	if pending:return
	tool=""
	option=""
	timeout=0
	issue=""
	anchor=Vector2.INF
	stroke={}
	hit={}
	dragging=false
	offset=Vector2.ZERO
	piece={}
	view.clear_ghost()
	catalog.highlight("","")
	update_controls()
	aim()

func select(kind:String,id:String,serial:String) -> void:
	if pending or not building or guest:return
	if kind and kind!="piece" and draft.state.home.tenure!="own":return
	cancel()
	if not kind:return
	tool=kind
	option=id
	if kind=="piece":
		piece=draft.candidate(id,serial)
		view.hold(piece)
	elif view.eye_view:
		# Architecture uses a full plan so both ends of a stroke are visible.
		switch_view(false)
	catalog.highlight(tool,option)
	update_controls()
	if view.eye_view:capture()
	aim()

func pick(obj:Dictionary,drag:=false) -> void:
	if pending or not building:return
	tool="piece"
	option=obj.definitionId
	piece=obj.duplicate()
	dragging=drag
	if not view.eye_view:
		var grab:=click_origin if drag else pointer
		offset=draft.footprint(piece).get_center()-view.grid(grab)
	view.hold(piece)
	hit={}
	catalog.highlight(tool,option)
	update_controls()
	aim()

func rotate_piece(direction:=1) -> void:
	if pending or not piece:return
	piece.rotation=posmod(int(piece.rotation)+90*direction,360)
	aim()

func store() -> void:
	if pending or not building or guest:return
	var obj:=piece if piece else hover
	if not obj or not view.targets.has(obj.id):return
	var owned:bool=draft.owned.has(obj.id)
	draft.move(obj,true)
	cancel()
	refresh()
	say("Moved to storage" if owned else "Removed from purchase")

func place() -> void:
	if issue:
		say(issue)
		return
	var obj:=piece
	cancel()
	draft.move(obj)
	refresh()

func camera(key:int) -> void:
	if pending or anchor!=Vector2.INF:return
	if view.eye_view and key==KEY_HOME:view.return_to_door()
	else:view.key_input(key)
	aim()

func inside() -> bool:
	return Rect2(Vector2.ZERO,stage.size).has_point(pointer)

func leave_stage() -> void:
	if not looking and anchor==Vector2.INF and not hit:
		pointer=Vector2(-1,-1)
		aim()

func aim() -> void:
	hover={}
	issue=""
	stroke={}
	stage.queue_redraw()
	action_hint=""
	stair_destination=-1
	if not building:
		if looking:
			var target:=view.target_at(pointer,interactions.seated)
			if interactions.seated:action_hint=interactions.aim(target,pointer)
			elif owner_id and view.aiming_at_exit():
				# From an angle the door's broad exit target can overlap
				# the plate on the next panel. Give a direct hit priority.
				if not touring and not target:
					action_hint=interactions.aim(target,pointer)
					if interactions.current.get("kind")=="switch":return
				interactions.clear_target()
				action_hint="Step outside"
			elif target.get("kind")=="stairs":
				interactions.clear_target()
				stair_destination=target.destination
				action_hint=target.name
			elif not touring:action_hint=interactions.aim(target,pointer)
		return
	if piece:
		view.ghost.visible=inside()
		if inside():issue=view.preview(piece,view.grid(pointer)+offset)
		return
	if not inside() and anchor==Vector2.INF:return
	var kind:=brush
	if not kind:
		hover=view.pick(pointer)
		return
	var point:=view.grid(pointer)
	var start:=point if anchor==Vector2.INF else anchor
	if not Rect2(draft.limit).grow(.23).has_point(start):
		issue="Start inside the home."
		return
	if kind in ["solid","floor"] and (filling if anchor==Vector2.INF else room_fill):
		stroke=draft.room_stroke(start,kind,option)
		issue=stroke.issue
		var end:=Vector2i(point.floor())
		if not issue and (not draft.limit.has_point(end) or not stroke.members.has(end.x+end.y*draft.limit.size.x)):
			issue="Release in the selected room."
	elif kind=="switch":
		stroke=draft.switch_stroke(start,draft.plan.switches)
		issue=stroke.issue
		if start.distance_to(point)>.45:issue="Switch placement cancelled."
	elif kind=="floor":
		var last:=draft.limit.size-Vector2i.ONE
		var a:=Vector2i(start.floor()).clamp(Vector2i.ZERO,last)
		var b:=Vector2i(point.floor()).clamp(Vector2i.ZERO,last)
		stroke={"area":Rect2i(a.min(b),abs(a-b)+Vector2i.ONE)}
	else:
		stroke=draft.wall_stroke(start,point,kind,option)
		issue=stroke.issue

func click(pressed:bool) -> void:
	if not building:
		if pressed and looking:
			aim()
			if interactions.seated or interactions.current.get("kind")=="switch":interactions.use()
			elif owner_id and view.aiming_at_exit():exit_to_street()
			elif stair_destination>=0:change_level(stair_destination)
			elif not touring:interactions.use()
		return
	if pressed:
		timeout=0
		if piece:
			place()
		elif brush:
			# A modifier released before the mouse must not change the
			# material or turn a demolition into a construction stroke.
			drag_tool=brush
			room_fill=filling
			anchor=view.grid(pointer)
			aim()
		elif hover:
			if looking:pick(hover)
			else:
				hit=hover
				click_origin=pointer
	elif anchor!=Vector2.INF:
		anchor=Vector2.INF
		if not inside():say("Stroke cancelled.")
		elif issue:say(issue)
		elif stroke:
			if stroke.has("members"):draft.commit(stroke.key,stroke.rows)
			elif drag_tool=="floor":draft.repaint(stroke.area,option)
			elif drag_tool=="switch":
				draft.commit("switches",stroke.rows)
				say("Switch removed" if stroke.removing else "Switch added")
				timeout=Time.get_ticks_msec()+850
			else:draft.commit("walls",stroke.rows)
			refresh()
		aim()
	elif dragging:
		dragging=false
		if inside():place()
		else:cancel()
	elif hit:pick(hit)

func stage_input(event:InputEvent) -> void:
	if pending or looking or is_instance_valid(dialog) or not event is InputEventMouse:return
	if view.eye_view:
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:capture()
		return
	pointer=event.position
	erasing=event.ctrl_pressed
	filling=event.shift_pressed
	if hit and pointer.distance_to(click_origin)>5:pick(hit,true)
	if piece and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		rotate_piece(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1)
		return
	if view.camera_input(event):
		aim()
		return
	aim()
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:cancel()
		if event.button_index==MOUSE_BUTTON_LEFT:click(event.pressed)

func _input(event:InputEvent) -> void:
	if not is_visible_in_tree() or not draft.state or is_queued_for_deletion():return
	if event is InputEventKey and event.keycode in [KEY_CTRL,KEY_SHIFT] and not event.echo:
		if event.keycode==KEY_CTRL:erasing=event.pressed
		else:filling=event.pressed
		if building and not view.eye_view and not pending and not is_instance_valid(dialog):aim()
		return
	# The account notebook is a separate full-screen overlay. Do not let
	# typing notes rotate a piece or move the first-person camera.
	if game is Node and (is_instance_valid(game.get("game_menu")) or is_instance_valid(game.get("notebook")) or (not touring and is_instance_valid(game.get("directory_view")))):return
	if closet.active and (event is InputEventKey or event is InputEventMouse):
		get_viewport().set_input_as_handled()
		closet.handle(event)
		return
	if looking and event is InputEventMouse:
		# Clicking the door can synchronously detach this room and its HUD.
		get_viewport().set_input_as_handled()
		if not pending:
			if event is InputEventMouseMotion:
				view.look(event.relative)
				aim()
			elif event is InputEventMouseButton and event.pressed:
				match event.button_index:
					MOUSE_BUTTON_LEFT:click(true)
					MOUSE_BUTTON_RIGHT:cancel()
					MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
						var direction:=1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1
						if building:rotate_piece(direction)
						else:interactions.scroll(direction)
		return
	if not event is InputEventKey or not event.pressed or event.echo:return
	# Keep the original viewport for actions that leave the scene mid-event.
	var window_view:=get_viewport()
	if event.keycode==KEY_ESCAPE:
		window_view.set_input_as_handled()
		if building or touring or is_instance_valid(dialog) or pending:back()
		elif not looking:capture()
		elif game.has_method("open_game_menu"):
			unlock()
			hud.hide()
			game.open_game_menu(capture)
		else:back()
		return
	elif is_instance_valid(dialog):return
	elif pending:pass
	elif event.is_command_or_control_pressed():
		match event.keycode:
			KEY_S:save()
			KEY_Z:history(event.shift_pressed)
			KEY_Y:history(true)
			_:return
	else:
		match event.keycode:
			KEY_G:group_up()
			KEY_P:
				if not looking or building or not session:return
				read_local("phone")
			KEY_F:
				if looking and not building:click(true)
				else:return
			KEY_R:rotate_piece()
			KEY_X,KEY_DELETE:store()
			KEY_E:
				if looking and not building:click(true)
				else:camera(event.keycode)
			KEY_Q,KEY_HOME:camera(event.keycode)
			KEY_PAGEUP,KEY_PAGEDOWN:
				if building or touring:change_level(draft.level+(1 if event.keycode==KEY_PAGEUP else -1))
				else:return
			KEY_V:toggle_view()
			KEY_B:
				if not building:start_build()
				elif looking:unlock()
				elif view.eye_view:capture()
			KEY_TAB:
				if not view.eye_view:return
				if looking:unlock()
				else:capture()
			_:return
	window_view.set_input_as_handled()

func _process(dt:float) -> void:
	if not draft.state or not is_visible_in_tree():return
	if looking and not pending and not closet.active:
		if interactions.seated and Input.get_vector("move_left","move_right","move_up","move_down"):
			interactions.stand()
			aim()
		var before:Vector3=view.lens.position
		if view.advance(dt) and not building and owner_id:
			exit_to_street()
			return
		if before!=view.lens.position:aim()
	var message:=""
	var color:=PAPER
	var kind:=brush
	if piece:
		var def:Dictionary=draft.catalog[option]
		message=def.name+"   ·   %d°   ·   "%piece.rotation
		if not issue and not draft.owned.has(piece.id) and not view.targets.has(piece.id) and not draft.on_other_floor(piece.id):message+=UI.money(def.priceCents)+" on save   ·   "
		message+=issue if issue else "Click to place" if inside() else "Aim at the floor"
		color=RED if issue else GREEN if inside() else PAPER
	elif hover:
		message=draft.catalog[hover.definitionId].name+"   ·   Click to move"
		if not guest:message+="   ·   X to "+("store" if draft.owned.has(hover.id) else "remove")
	elif kind=="switch":
		message="Choose a solid wall for the switch."
		if issue:
			message=issue
			color=RED
		elif stroke:
			var finish:=switch_finish(stroke.wall)
			message=("Remove switch" if stroke.removing else "Add switch")+"   ·   "+Catalog.FLOORS.get(finish,finish)+" lights"
			color=MINT
	elif kind:
		message=Catalog.FLOORS[option] if kind=="floor" else Catalog.TOOLS[kind]
		if kind=="door" and not draft.level:
			message="Exterior door" if stroke.get("exterior_door",false) else "Door   ·   Choose an interior or exterior wall"
		if stroke.has("members"):
			message+="   ·   %d tiles"%stroke.members.size() if kind=="floor" else "   ·   Paint %d panels"%stroke.boundary.size()
		if stroke.has("area"):message+="   ·   1 tile" if stroke.area.get_area()==1 else "   ·   %d tiles"%stroke.area.get_area()
		if issue:
			message=issue
			color=RED
		elif stroke and draft.rates:
			var quote:=draft.preview_bill(kind,option,stroke)
			message+="   ·   "+UI.money(quote)+" total after placement"
			if quote>draft.state.cashCents:color=RED
	elif closet.active:message=closet.prompt
	elif looking and building:message="Tab   Catalog      ·      V   Floor plan      ·      Ctrl + S   Save"
	elif looking:
		message="WASD   Walk      ·      Tab   Menu"
		if session:message+="      ·      G   Group up"
		if can_move:message+="      ·      B   Build"
		if action_hint:message="Click or press F   ·   "+action_hint
	if looking and piece:message+="     /     Wheel or R   Rotate     /     Right click   Cancel"
	if newer:message="Home changed   ·   Ctrl + S to review"
	if pending:message="Saving home…"
	elif timeout>Time.get_ticks_msec():message=notice
	toast.visible=not message.is_empty() and not is_instance_valid(dialog)
	if toast.text!=message:
		toast.text=message
		toast.size=Vector2(minf(1130,toast.get_theme_font("font").get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+46),42)
	if toast.get_theme_color("font_color")!=color:toast.add_theme_color_override("font_color",color)
	toast.position=Vector2((stage.size.x-toast.size.x)*.5,825 if looking else 96)

func pixel(p:Vector2) -> Vector2:
	return view.grid_to_screen(p,.025)

func outline(r:Rect2,tone:Color) -> void:
	var points:=PackedVector2Array([pixel(r.position),pixel(Vector2(r.end.x,r.position.y)),pixel(r.end),pixel(Vector2(r.position.x,r.end.y))])
	stage.draw_colored_polygon(points,Color(tone,.19))
	points.append(points[0])
	stage.draw_polyline(points,tone,3.,true)

func switch_finish(wall:Dictionary) -> String:
	return draft.plan.cells[int(wall.y)*draft.limit.size.x+int(wall.x)].surfaceId

func switch_marker(wall:Dictionary,tone:Color) -> void:
	# Set the marker just inside the tile the plate faces on a partition.
	var direction:=Vector2(Draft.SIDES[Draft.EDGES.find(wall.edge)])
	var p:=pixel(Vector2(wall.x+.5,wall.y+.5)+direction*.39)
	stage.draw_circle(p,9.,INK,true,-1,true)
	stage.draw_arc(p,5.,-.93,PI+.93,24,tone,2.,true)
	stage.draw_line(p+Vector2.UP*6.,p,tone,2.,true)

func draw_switches() -> void:
	var target:Dictionary=stroke.get("wall",{})
	var finish:=switch_finish(target) if target and not issue else ""
	for wall in draft.plan.switches:
		if target and Draft.wall_key(wall)==Draft.wall_key(target):continue
		switch_marker(wall,MINT if switch_finish(wall)==finish else PAPER)
	if target:
		var tone:=RED if issue or stroke.removing else GREEN
		stage.draw_line(pixel(stroke.a),pixel(stroke.b),tone,5.,true)
		if target.openingType=="solid":
			outline(Rect2(Vector2(target.x,target.y),Vector2.ONE),tone)
			switch_marker(target,tone)

func draw_stage() -> void:
	if closet.active:return
	if view.eye_view:
		if not looking:return
		var p:=pointer
		var tone:=(RED if issue else GREEN) if piece else MINT if hover or action_hint else PAPER
		stage.draw_circle(p,6,Color("132532ab"),true,-1,true)
		stage.draw_circle(p,3,tone,true,-1,true)
		stage.draw_arc(p,11,0,TAU,36,tone,1.7,true)
		var text:="%d / %d pieces    ·    %s due    ·    Ctrl + S to save"%[draft.placed,draft.state.home.objectLimit,UI.money(draft.costs)]
		if not building:text=draft.state.home.name
		if touring:text="%s    ·    Preview only"%draft.state.home.name
		if guest:text=draft.state.home.name+("    ·    Ctrl + S to save moves" if building else "    ·    Visiting")
		if floor_buttons:text="Floor %d    ·    "%(draft.level+1)+text
		var card_width:=label_face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+34
		stage.draw_style_box(UI.box(Color("082b42dc"),Color.TRANSPARENT,18),Rect2(21,21,card_width,47))
		stage.draw_string(label_face,Vector2(38,50),text,HORIZONTAL_ALIGNMENT_LEFT,-1,17,PAPER)
		return
	var dims:=draft.limit.size
	var kind:=brush
	if kind:
		var faint:=Color("f5ffff59")
		if piece:
			for x in dims.x:stage.draw_line(pixel(Vector2(x+.5,0)),pixel(Vector2(x+.5,dims.y)),Color(faint,.13),1.,true)
			for y in dims.y:stage.draw_line(pixel(Vector2(0,y+.5)),pixel(Vector2(dims.x,y+.5)),Color(faint,.13),1.,true)
		for x in dims.x+1:stage.draw_line(pixel(Vector2(x,0)),pixel(Vector2(x,dims.y)),faint,1.,true)
		for y in dims.y+1:stage.draw_line(pixel(Vector2(0,y)),pixel(Vector2(dims.x,y)),faint,1.,true)
		if draft.stairwell.has_area():outline(Rect2(draft.stairwell),MIST)
	var tone:=RED if issue else GREEN
	for index in draft.plan.walls.size():
		var wall:Dictionary=draft.plan.walls[index]
		var door:bool=wall.openingType=="door"
		if not kind and not door:continue
		var start:=Vector2(wall.x+int(wall.edge=="east"),wall.y+int(wall.edge=="south"))
		var end:=start+(Vector2.RIGHT if wall.edge in ["north","south"] else Vector2.DOWN)
		stage.draw_line(pixel(start),pixel(end),INK,6.,true)
		stage.draw_line(pixel(start),pixel(end),MINT if door else Color("7fc8fd") if wall.openingType=="window" else Color("f3bf82"),3.,true)
		if stroke.has("boundary") and stroke.boundary.has(index):
			stage.draw_line(pixel(start),pixel(end),tone,5.,true)
	if hover:outline(draft.footprint(hover),MINT)
	if piece and view.ghost.visible:
		var r:=draft.footprint(piece)
		outline(r,tone)
		var arrow:=Vector2.DOWN.rotated(deg_to_rad(piece.rotation))
		var edge:=r.get_center()+arrow*r.size*.5
		stage.draw_colored_polygon(PackedVector2Array([pixel(edge+arrow*.48),pixel(edge+arrow.orthogonal()*.33),pixel(edge-arrow.orthogonal()*.33)]),tone)
	if kind=="switch":draw_switches()
	elif stroke.has("area"):outline(Rect2(stroke.area),tone)
	elif stroke.has("a"):
		var a:=pixel(stroke.a)
		var b:=pixel(stroke.b)
		var rise:=view.grid_to_screen(Vector2.ZERO,1.6)-pixel(Vector2.ZERO)
		stage.draw_colored_polygon(PackedVector2Array([a,b,b+rise,a+rise]),Color(tone,.29))
		stage.draw_line(a,b,tone,6.,true)

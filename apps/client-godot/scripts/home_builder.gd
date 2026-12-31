extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
const History=preload("res://scripts/construction_history.gd")
## One draft for the whole lot. Tab frees the mouse at eye level. Selecting a
## furnishing returns directly to aiming without losing the player's place.
signal closed(latest:Dictionary)
signal manage_visits
signal exterior_updated(design:Dictionary)
const UI=preload("res://scripts/atlas_ui.gd")
const Layout=preload("res://scripts/ui_layout.gd")
const Catalog=preload("res://scripts/home_catalog.gd")
const Garden=preload("res://scripts/home_garden.gd")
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
const REMOVE:=Color("ff524a")
static var dollar:ImageTexture
static var cursor_owner:=0
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
var game
var draft:=Draft.new()
var view:Room
var catalog:=Catalog.new()
var stage:=Control.new()
var hud:=Control.new()
const Header=preload("res://scripts/play_header.gd")
var bar:Header
var nav:={}
var controls:={}
var floor_buttons:Array[Button]=[]
var stair_hover:=false
var stair_grab:=false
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
var erase_item:=""
var marked_item:=""
var marked_parts:={}
var erase_delta:=0
var price_box:=UI.box(Color("082b42f2"),REMOVE,12,2)
var deleting:bool:
	get:
		if not building or editing_yard or not can_move or guest or pending or view.eye_view or piece or hit or tool=="stairs" or is_instance_valid(dialog):return false
		if anchor!=Vector2.INF:return drag_tool=="erase"
		return erasing or tool=="erase"
var brush:String:
	get:
		if anchor!=Vector2.INF:return drag_tool
		if deleting and draft.state.home.tenure=="own":return "erase"
		return tool
var stroke:Dictionary={}
var looking:=false
var touring:=false
var tour_frontage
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
var editing_yard:=false
var garden_target:=-1
var garden:Garden
var opened_as_editor:=false
var from_ground:=false
var ground_city
var surroundings:=preload("res://scripts/build_surroundings.gd").new()
var build_at:=Vector2.INF

func frame_deed() -> void:
	if ground_city:
		view.zoom=1.16
		view.pan=Vector3.ZERO
		if draft.plan.get("sparse",false):view.zoom_min=minf(.24,6./maxi(draft.limit.size.x,draft.limit.size.y))
		view.refresh_camera()
		return
	if not draft.plan.get("sparse",false):return
	var metres:=Vector2(draft.limit.size)*.5
	var point:=build_at if build_at.is_finite() else metres*.5
	var span:=maxf(metres.x,metres.y)
	view.zoom_min=minf(.24,3./span)
	view.zoom=minf(.95,17./span)
	view.pan=Vector3(point.x-metres.x*.5,0.,point.y-metres.y*.5)
	view.refresh_camera()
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

func _init(prepared:Room=null) -> void:
	view=prepared if prepared else Room.new()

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
	view.live_address=is_instance_valid(tour_frontage) or (not touring and not owner_id.is_empty() and data.home.has("siteId") and game.has_method("exit_home_to_street"))
	view.weather.own_sky=not view.live_address
	var bootstrap:Dictionary=game.get("bootstrap") if game.get("bootstrap") is Dictionary else {}
	view.fixed_shadows.bind_home(owner_id if not touring and not guest else "",str(bootstrap.get("character",{}).get("id","")),str(data.home.get("siteId","")),draft.level)
	view.walk_scale=1.+float(bootstrap.get("character",{}).get("webEffects",{}).get("speed",0.))/100.
	if view.get_parent():
		view.reparent(stage,false)
		view.process_mode=PROCESS_MODE_INHERIT
		view.viewport_3d.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
		view.show()
	else:stage.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.show_behind_parent=true
	view.setup(draft)
	if ground_city:
		surroundings.home(ground_city,view,draft)
		build_at=Vector2(surroundings.local_player.x,surroundings.local_player.z)
	view.floor_crossed.connect(cross_floor)
	stage.draw.connect(draw_stage)
	stage.gui_input.connect(stage_input)
	stage.mouse_exited.connect(leave_stage)
	UI.place(self,hud,Rect2(0,0,1600,900))
	hud.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(hud,catalog,Rect2(1188,90,397,730))
	catalog.hide()
	if building:prepare_catalog()
	header()
	footer()
	add_to_group("ui_scale_views")
	add_child(interactions)
	interactions.setup(self)
	add_child(closet)
	closet.setup(self)
	# Room.setup has already refreshed the shared meshes and walk map.
	# Hidden editing checks can wait until the owner opens Build.
	if building:
		access=draft.all_access_issue()
		if catalog.draft:catalog.refresh()
	# Staging can already be at eye level. Take ownership only after
	# adopting the meshes and admitting the player to a real visit.
	view.player_visit=view.live_address or (not touring and not owner_id.is_empty())
	switch_view(not building)
	if building:frame_deed()
	if not touring:preload("res://scripts/home_water.gd").prepare(view.lens)
	if joined:
		session=Session.new()
		add_child(session)
		session.setup(self,joined)
		if not guest:interactions.update_pantry()
		if not looking:hud.show()

func read_local(channel:String) -> void:
	if building or touring or pending or closet.active:return
	if closet.pending:
		say("Waiting for the wardrobe to update.")
		return
	if channel=="phone" and not game.bootstrap.character.get("phone",false):
		say("Phones and tablets are available in the paper outside.")
		return
	unlock()
	hud.hide()
	game.read_local(channel,func():
		if not guest:
			draft.state.cashCents=game.bootstrap.character.cashCents
			update_controls()
			interactions.update_pantry()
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
	bar=Header.new()
	add_child(bar)
	bar.build(draft.state.home.name,"home")
	nav.back=bar.command("Back",back)
	bar.row.move_child(nav.back,0)
	nav.room=bar.readout("Home","")
	nav.money=bar.readout("Cash","",bar.GOLD)
	nav.balance=bar.readout("Balance","")
	if touring:
		nav.money.hide()
		bar.readout("Preview","Preview only    ·    Room for %d pieces"%draft.state.home.objectLimit)
	elif guest:
		nav.money.hide()
		nav.rights=bar.readout("Permission","",bar.GOLD)
	bar.personal(open_sheet.bind("duty_character"),open_sheet.bind("field_inventory"))
	if not touring and owner_id:
		if not guest:
			nav.visitors=bar.command("Access",show_visitors)
		nav.group=bar.command("Group up",group_up,"G")
		nav.phone=bar.command("Phone",read_local.bind("phone"),"P")
	if can_move and not guest and draft.yard and draft.state.home.has("siteId") and not draft.apartment():
		nav.overhead=bar.command("Overhead",toggle_overhead)
	nav.view=bar.command("",toggle_view,"V")
	nav.undo=bar.command("Undo",history.bind(false))
	nav.redo=bar.command("Redo",history.bind(true))
	nav.undo.tooltip_text="Undo   ·   Ctrl + Z"
	nav.redo.tooltip_text="Redo   ·   Ctrl + Y"
	nav.save=bar.command("Save",save)
	nav.build=bar.command("Build",start_build,"B")
	bar.menu("Home",toggle_menu)
	bar.resized.connect(fit_header)
	hud.visibility_changed.connect(fit_header)

func fit_header() -> void:
	if not nav.has("build") or not is_instance_valid(bar) or not is_instance_valid(view):return
	bar.visible=looking or hud.visible
	bar.expanded(hud.visible)
	bar.toggle.visible=view.eye_view
	bar.toggle.text="Resume" if hud.visible else "Catalog" if building else "Home"
	nav.back.visible=hud.visible
	# The floor, capacity and purchase quote belong to the header. The old
	# first-person label at the top of the stage was behind the new bar.
	var prefix:="Floor %d   ·   "%(draft.level+1) if draft.floors.size()>1 else ""
	if building:prefix+="%d / %d pieces   ·   "%[draft.placed,draft.state.home.objectLimit]
	bar.title.text=prefix+draft.state.home.name
	bar.title.tooltip_text=bar.title.text
	nav.room.visible=not building and bar.size.x>=1420
	nav.money.visible=not touring and not guest and bar.size.x>=1180
	nav.balance.visible=(building and bar.size.x>=1240) or guest or family
	if nav.has("phone"):
		nav.phone.visible=not building and game.bootstrap.character.get("phone",false)
		nav.phone.text="Tablet" if game.bootstrap.character.get("phoneModel")=="harbor" else "Phone"

func toggle_menu() -> void:
	if not view.eye_view or pending or is_instance_valid(dialog):return
	if looking:unlock()
	else:capture()

func open_sheet(file:String) -> void:
	if building or touring or pending or closet.active or not session or is_instance_valid(dialog):return
	var resume:=looking
	unlock()
	dialog=bar.panel_for(file)
	add_child(dialog)
	dialog.setup(game)
	dialog.tree_exited.connect(func():
		dialog=null
		if resume and is_inside_tree() and not is_queued_for_deletion() and is_visible_in_tree():capture(),CONNECT_ONE_SHOT)

func footer() -> void:
	# Build the complete strip off-tree so individual button style changes
	# don't trigger repeated theme updates during the doorway handoff.
	var strip:=ColorRect.new()
	strip.color=bar.NAVY
	tools=strip
	tools.mouse_filter=MOUSE_FILTER_STOP
	controls.left=Catalog.button(tools,Rect2(20,14,90,48),Bindings.hint("Q   Left"),turn_button.bind(-1))
	controls.right=Catalog.button(tools,Rect2(117,14,104,48),Bindings.hint("E   Right"),turn_button.bind(1))
	controls.fit=Catalog.button(tools,Rect2(228,14,77,48),"Fit",camera.bind(KEY_HOME))
	controls.focus=Catalog.button(tools,Rect2(20,14,135,48),"Resume",capture)
	controls.entry=Catalog.button(tools,Rect2(163,14,140,48),"Front door",camera.bind(KEY_HOME))
	controls.floor=UI.text(tools,Rect2(373,12,72,52),"",16,PAPER,740,CENTER)
	for index in 2:
		var b:=Catalog.button(tools,Rect2(314+131*index,14,58,48),"Up" if index else "Down",step_level.bind(1 if index else -1),Catalog.PALE,15)
		b.tooltip_text="Page Up" if index else "Page Down"
		floor_buttons.append(b)
	tip=UI.text(tools,Rect2(320,0,856,73),"",17,MIST,670,CENTER)
	controls.store=Catalog.button(tools,Rect2(1320,14,134,48),Bindings.hint("X   Store"),store)
	controls.cancel=Catalog.button(tools,Rect2(1462,14,121,48),"Cancel",cancel_tool)
	if guest:controls.store.hide()
	if touring:
		for node in [controls.store,controls.cancel]:node.hide()
	UI.place(hud,tools,Rect2(0,824,1600,76))
	toast=UI.text(self,Rect2(0,0,0,0),"",17,PAPER,720,CENTER)
	toast.add_theme_stylebox_override("normal",UI.box(bar.NAVY,Color.TRANSPARENT,14))
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func refresh_ui_scale() -> void:
	if not is_instance_valid(tools) or not hud.size.x:return
	# Keep the controls around a wrapping tip. Aiming and floor-plan input
	# continue to use the original stage dimensions at every zoom.
	var width:=hud.size.x
	var height:=hud.size.y
	var minimum_width:=1300. if building and view.eye_view and piece else 1130. if building else 890.
	var k:=minf(Layout.bar_scale("home_tools"),width/minimum_width)
	tools.scale=Vector2.ONE*k
	tools.size.x=width/k
	tools.position=Vector2(0,height-tools.size.y*k)
	Layout.place(tools,"home_tools",hud.size)
	controls.left.position.x=tools.size.x-490 if view.eye_view else 20.
	controls.right.position.x=controls.left.position.x+97.
	controls.store.position.x=tools.size.x-280
	controls.cancel.position.x=tools.size.x-138
	tip.position.x=516. if controls.floor.visible else 320.
	var space:=500. if view.eye_view and piece else 290. if building else 20.
	tip.size.x=maxf(10.,tools.size.x-space-tip.position.x)
	var top:=maxf(90.,bar.size.y*bar.scale.y+6.)
	var bottom:=height-tools.size.y*k-4.
	var fit:=minf(Layout.factor(),(bottom-top)/catalog.size.y)
	catalog.scale=Vector2.ONE*fit
	catalog.position=Vector2(width-15.-catalog.size.x*fit,top)
	Layout.place(catalog,"catalog",hud.size)
	if garden and garden.dialog:garden.fit_grounds()
	fit_header()
	position_tip()

func position_tip() -> void:
	toast.scale=Vector2.ONE*minf(Layout.factor(),(stage.size.x-20.)/maxf(1.,toast.size.x))
	toast.position=Vector2((stage.size.x-toast.size.x*toast.scale.x)*.5,867.-toast.size.y*toast.scale.y if looking else maxf(96.,bar.size.y*bar.scale.y+6.))
	Layout.place(toast,"home_tip",hud.size)

func switch_view(first:bool) -> void:
	if pending:return
	if first and editing_yard:catalog.switch(catalog.previous_tab)
	if first and tool and not piece:cancel()
	reset_drag()
	unlock()
	offset=Vector2.ZERO
	hover={}
	nav.view.text="Floor plan" if first else "First person"
	controls.focus.visible=first
	controls.entry.visible=first
	controls.fit.visible=not first
	if ground_city:surroundings.set_level(draft.level)
	elif not first:view.room.transform=Transform3D.IDENTITY
	stage.position=Vector2.ZERO if first else Vector2(0,83)
	stage.size=Vector2(1600,900) if first else Vector2(1180 if building and not guest else 1600,741)
	if not first:ensure_garden()
	if garden:garden.show_plan(not first)
	view.perspective(first)
	# Picking can run before the next draw. Update the room's world frame
	# immediately on both transitions so the first click uses plan space.
	if session and is_instance_valid(session.frontage):session.frontage.sync_view()
	if first:capture()
	else:
		pointer=stage.get_local_mouse_position()
		aim()
	update_controls()

func toggle_view() -> void:
	if pending or is_instance_valid(tour_frontage) or (not building and not touring):return
	switch_view(not view.eye_view)

func toggle_overhead() -> void:
	if garden and not view.eye_view:garden.toggle_overhead()

func step_level(direction:int) -> bool:
	if not (building or touring) or view.eye_view and not building:return false
	change_level(draft.level+direction)
	return true

func cross_floor(index:int) -> void:
	change_level(index)
	if is_instance_valid(tour_frontage):tour_frontage.sync_view()
	# The camera has already reached the next slab. Move the local frame
	# before the next draw, including while using the phone camera.
	if session and is_instance_valid(session.frontage):session.frontage.sync_view()

func change_level(index:int) -> void:
	if pending or is_instance_valid(dialog) or draft.level==index or index<0 or index>=draft.floors.size():return
	if editing_yard and garden.tab=="Building":garden.select_tab("Garden")
	interactions.clear_target()
	reset_drag()
	offset=Vector2.ZERO
	draft.select_level(index)
	refresh()
	if session:session.until_sync=0.

# Furniture thumbnails and swatches are only needed by the editor.
func prepare_catalog() -> void:
	if touring or guest or family or catalog.draft:return
	if draft.floors.size()==1 and draft.plan.get("buildSite",false) and draft.state.home.tenure=="own":catalog.tab="Build"
	catalog.setup(draft,view,not draft.plan.get("sparse",false) and not draft.yard.is_empty() and draft.state.home.has("siteId") and not draft.apartment())
	catalog.selected.connect(select)

func start_build() -> void:
	if not can_move or pending or building or is_instance_valid(dialog):return
	view.leave_stairs()
	building=true
	access=draft.all_access_issue()
	prepare_catalog()
	if catalog.draft:catalog.refresh()
	unlock()
	if not view.eye_view:
		stage.size=Vector2(1180 if not guest else 1600,741)
		ensure_garden()
	update_controls()
	aim()

func finish_build() -> void:
	if from_ground:
		close()
		return
	release_garden()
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

func reset_drag() -> void:
	if tool=="stairs":
		view.preview_stairs(draft.steps.position)
		offset=Vector2.ZERO
	stair_grab=false
	stair_hover=false
	hit={}
	dragging=false
	anchor=Vector2.INF
	drag_tool=""
	erase_item=""
	erase_delta=0
	erasing=false
	filling=false
	stroke={}
	mark_item("")
	erase_cursor(false)

func _notification(what:int) -> void:
	if what!=NOTIFICATION_APPLICATION_FOCUS_OUT and (what!=NOTIFICATION_VISIBILITY_CHANGED or is_visible_in_tree()):return
	if not is_node_ready():return
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:unlock()
	if editing_yard and garden and garden.placing():garden.cancel()
	reset_drag()
	pointer=Vector2(-1,-1)
	if draft.state:aim()

func _exit_tree() -> void:
	surroundings.release()
	reset_drag()
	unlock()

func show_visitors() -> void:
	if not pending and not guest and not touring:manage_visits.emit()

func open_yard() -> void:
	if not building or pending or guest or family or touring or is_instance_valid(dialog) or not draft.yard or draft.apartment():return
	catalog.switch(catalog.previous_tab if editing_yard else "Garden")

# The lawn and garage are always present in the owner's floor plan. The
# Garden tab changes tools only. Guests never acquire a landscaping tool.
func ensure_garden() -> void:
	if not building or garden or not catalog.tabs.has("Garden"):return
	garden=Garden.new()
	UI.place(catalog,garden,Rect2(0,111,397,614))
	garden.hide()
	garden.mount(self)

func release_garden() -> void:
	if not garden:return
	editing_yard=false
	garden_target=-1
	if catalog.tab=="Garden":catalog.tab=catalog.previous_tab
	garden.release()
	garden=null

func group_up() -> void:
	if pending or touring or building or not session or is_instance_valid(dialog):return
	unlock()
	dialog=preload("res://scripts/home_group.gd").new()
	UI.place(self,dialog,Rect2(0,0,1600,900))
	dialog.setup(self)

func exit_to_street() -> void:
	if pending or building or tool or hit:return
	if is_instance_valid(tour_frontage):
		tour_frontage.walk_out()
		return
	if not owner_id:return
	if session and is_instance_valid(session.frontage) and session.frontage.walk_out():return
	complete_exit()

func complete_exit() -> void:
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
		release_garden()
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
	if is_instance_valid(dialog) and dialog.has_meta("sale"):dismiss()
	if closet.active:closet.close()
	if not draft.merge_saved(latest):
		newer=latest
		update_controls()
		say("This room changed. Review the update before saving.")
		return
	newer={}
	if editing_yard or tool or hit or anchor!=Vector2.INF:cancel()
	if draft.yard:exterior_updated.emit(draft.state.outside.exterior)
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
	if tool or hit or anchor!=Vector2.INF or deleting or (editing_yard and (garden.placing() or garden.tab=="Ground")):
		cancel_tool()
		return
	if looking:
		unlock()
		return
	if not draft.dirty():
		if building and not opened_as_editor:finish_build()
		else:close()
		return
	reset_drag()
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
	if editing_yard and dialog==garden.dialog:garden.dismiss()
	elif dialog is GamePanel:dialog.close()
	else:
		dialog.hide()
		dialog.queue_free()
	dialog=null
	to_street=false
	if building:aim()

func discard() -> void:
	if opened_as_editor:
		close()
		return
	dismiss()
	release_garden()
	draft.setup(newer if newer else draft.state)
	if newer and draft.yard:exterior_updated.emit(draft.yard)
	newer={}
	refresh()
	finish_build()

func close() -> void:
	unlock()
	release_garden()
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
	if session:session.save(draft.payload(true))
	else:game.api.post_json("/v1/housing",draft.payload(true),saved)

func review_update() -> void:
	if is_instance_valid(dialog):return
	reset_drag()
	unlock()
	dialog=UI.block(self,Rect2(0,0,1600,900),Color("041b32b8"))
	dialog.mouse_filter=MOUSE_FILTER_STOP
	var box:=Panel.new()
	box.add_theme_stylebox_override("panel",UI.box(PAPER,Color.TRANSPARENT,24))
	UI.place(dialog,box,Rect2(448,335,704,229))
	UI.text(box,Rect2(20,18,664,55),"Someone else edited the home",27,INK,820,CENTER)
	UI.text(box,Rect2(18,76,668,53),"Reload to discard your unsaved edits, or undo conflicting moves.",18,INK,620,CENTER)
	Catalog.button(box,Rect2(27,149,310,54),"Reload saved home",reload_saved)
	Catalog.button(box,Rect2(352,149,325,54),"Keep editing",dismiss,LIME).grab_focus()

func reload_saved() -> void:
	dismiss()
	cancel()
	draft.setup(newer)
	if draft.yard:exterior_updated.emit(draft.yard)
	newer={}
	refresh()

func saved(ok:bool,data:Dictionary,_code:int) -> void:
	pending=false
	if ok:
		var charge:int=draft.costs
		var garden_changed:=draft.yard_dirty()
		release_garden()
		var expanded:bool=not draft.floors[0].get("buildSite",false) and data.home.layout.get("buildSite",false)
		var previous:=draft.limit.size
		draft.setup(data)
		if expanded:
			view.motion.position+=Vector2((draft.limit.size-previous)/2)
			reset_drag()
			if view.eye_view:switch_view(false)
			ensure_garden()
			refresh()
			frame_deed()
			say("Lot opened   ·   Extend the walls or place a garage door")
			return
		if garden_changed and draft.yard:exterior_updated.emit(draft.yard)
		refresh()
		finish_build()
		say("Home saved"+("   ·   Received "+UI.money(-charge) if charge<0 else "   ·   Paid "+UI.money(charge) if charge else ""))
	else:
		say(data.get("error",{}).get("message","Couldn’t save. Your draft is still here."))
		update_controls()

func say(message:String) -> void:
	notice=message
	timeout=Time.get_ticks_msec()+3400

func refresh() -> void:
	mark_item("")
	if garden:garden.read_lot()
	view.refresh()
	surroundings.set_level(draft.level)
	if building:access=draft.all_access_issue()
	if building and catalog.draft:
		catalog.refresh()
		catalog.highlight(tool,option)
	update_controls()
	aim()

func update_controls() -> void:
	var at_limit:bool=draft.collection_size()>=draft.state.storageLimit
	var line:="Tour" if touring else "Renting" if draft.state.home.tenure=="rent" else "Owned"
	if draft.apartment():line+="   ·   Unit %d01"%(int(draft.state.home.apartmentFloor)+1)
	if family:line="With parents"
	if guest:line="Visiting"
	nav.room.text="%s    ·    %.1f m²    ·    %s"%[line,draft.limit.get_area()*.25*draft.floors.size(),draft.state.home.regionName]
	var show_floors:=draft.floors.size()>1 and (building or touring and not view.eye_view)
	controls.floor.visible=show_floors
	controls.floor.text="%d / %d"%[draft.level+1,draft.floors.size()]
	for index in floor_buttons.size():
		var b:=floor_buttons[index]
		b.visible=show_floors
		b.disabled=pending or draft.level==(draft.floors.size()-1 if index else 0)
		Catalog.skin(b,Catalog.PALE)
	controls.entry.text="Landing" if draft.level else "Front door"
	controls.entry.tooltip_text=controls.entry.text+"   ·   Home"
	bar.show_personal(not touring and not building and not owner_id.is_empty())
	nav.build.visible=can_move and not building
	nav.view.visible=building or (touring and not is_instance_valid(tour_frontage))
	nav.view.disabled=pending
	if nav.has("visitors"):nav.visitors.visible=not building
	if nav.has("overhead"):
		nav.overhead.visible=building and not view.eye_view
		nav.overhead.disabled=pending
		nav.overhead.text="Angled view" if garden and garden.view.overhead else "Overhead"
	if garden:garden.busy=pending
	nav.view.text="Floor plan" if view.eye_view else "First person"
	if nav.has("group"):nav.group.visible=not building
	catalog.visible=building and not guest
	for key in catalog.tabs:catalog.tabs[key].disabled=pending or (key=="Sets" and not catalog.collections)
	for item in [nav.undo,nav.redo,nav.save,controls.cancel]:item.visible=building
	controls.store.visible=building and not guest
	nav.undo.disabled=pending or not draft.changes.can_undo()
	nav.redo.disabled=pending or not draft.changes.can_redo()
	nav.save.disabled=pending or (not newer and draft.dirty() and (not access.is_empty() or draft.costs>draft.state.cashCents))
	nav.save.tooltip_text="Construction %s   ·   Furniture %s   ·   Sales +%s   ·   Ctrl + S"%[UI.money(draft.build_cost),UI.money(draft.costs-draft.build_cost+draft.sale_cents),UI.money(draft.sale_cents)]
	var total:="+"+UI.money(-draft.costs) if draft.costs<0 else UI.money(draft.costs)
	nav.save.text="Saving…" if pending else "Save   ·   "+total if draft.costs else "Save changes" if draft.dirty() else "Done"
	if newer:nav.save.text="Review update"
	nav.money.text=UI.money(draft.state.cashCents)+" cash"
	nav.balance.text=UI.money(draft.state.cashCents-draft.costs)+" after save"
	if family:nav.balance.text="%d%% of income"%int(draft.state.home.incomePercent)
	if guest:
		nav.rights.text="House key" if admission=="key" else "One visit"
		nav.balance.text="Can move furniture" if can_move else "Visit only"
	var carrying:=not piece.is_empty() or (editing_yard and not garden.held.is_empty())
	controls.left.text="−90°" if carrying else Bindings.hint("Q   Left")
	controls.right.text="+90°" if carrying else Bindings.hint("E   Right")
	for turn in [controls.left,controls.right]:
		turn.visible=not view.eye_view or not piece.is_empty()
		turn.disabled=pending
		turn.tooltip_text="Rotate piece" if carrying else "Turn the camera"
	controls.store.disabled=not piece or not view.targets.has(piece.id)
	controls.store.text=Bindings.hint("X   Remove") if piece and not draft.owned.has(piece.id) else Bindings.hint("X   Store")
	controls.cancel.disabled=not tool
	tip.text="Wheel to zoom   ·   Middle drag to pan   ·   Click furniture to move"
	if building and not guest:tip.text="Click to move   ·   Ctrl to remove   ·   Wheel to zoom   ·   Middle drag to pan"
	if at_limit and not guest:tip.text="Furniture limit reached. Sell a piece or cancel a purchase to buy another."
	if view.eye_view:tip.text=Bindings.hint("WASD to walk   ·   Mouse to aim   ·   B to open the catalog")
	if view.eye_view and guest:tip.text=Bindings.hint("WASD to walk   ·   Click furniture to move it   ·   Ctrl + S to save")
	if piece:tip.text="Half-tile snap   ·   Turn with ±90° or the wheel   ·   Right click cancels"
	if tool=="floor":tip.text="Drag tiles   ·   Shift + click fills the room   ·   Ctrl erases walls"
	if tool=="garage":tip.text="Face the street   ·   Click the door midpoint   ·   Keep the outlined bay and driveway clear"
	if tool=="switch":tip.text="Click a solid wall to add or remove a switch   ·   Right click to finish"
	if tool in Catalog.TOOLS:tip.text="Drag along a grid edge   ·   Ctrl erases walls   ·   Right click to finish"
	if tool=="solid":tip.text="Drag from a corner   ·   Shift + click paints the room   ·   Ctrl erases"
	if tool=="erase":tip.text="Drag over walls or click furniture   ·   Right click to finish"
	if tool=="stairs":tip.text="Move stairs on all floors   ·   Click to place   ·   Right click cancels"
	if not building:tip.text=Bindings.hint("WASD to walk   ·   Click to interact   ·   Tab for menu") if view.eye_view else Bindings.hint("Wheel to zoom   ·   Middle drag to pan   ·   V to walk inside")
	if editing_yard:
		tip.text=garden.guidance()
		controls.cancel.disabled=pending or (not garden.placing() and garden.tab!="Ground")
		controls.store.text=Bindings.hint("X   Remove")
		garden.hint()
	if access:tip.text=access
	if draft.costs>draft.state.cashCents:tip.text="Over budget by "+UI.money(draft.costs-draft.state.cashCents)+"   ·   Undo to reduce the bill"
	tip.add_theme_color_override("font_color",RED if access or draft.costs>draft.state.cashCents else MIST)
	refresh_ui_scale()
	stage.queue_redraw()

func history(forward:bool) -> void:
	if pending or not building or not (draft.changes.can_redo() if forward else draft.changes.can_undo()):return
	cancel()
	var prior_floors:=draft.floors
	var prior_level:int=draft.level
	draft.history(forward)
	if newer and draft.merge_saved(newer):newer={}
	if garden and prior_level==draft.level and is_same(prior_floors,draft.floors):
		garden.read_lot()
		update_controls()
		aim()
	else:refresh()

func cancel_tool() -> void:
	if pending:return
	if editing_yard:garden.cancel_tool()
	else:cancel()

func cancel() -> void:
	if pending:return
	if editing_yard:
		timeout=0
		garden.cancel()
		return
	reset_drag()
	tool=""
	option=""
	timeout=0
	issue=""
	offset=Vector2.ZERO
	piece={}
	view.clear_ghost()
	catalog.highlight("","")
	update_controls()
	aim()

var lot_confirm_until:=0
func expand_lot() -> void:
	if pending or draft.dirty() or not building or guest or draft.state.home.tenure!="own" or draft.apartment():return
	pending=true
	update_controls()
	var payload:={"action":"save","regionId":draft.state.regionId,"version":draft.state.version,"expectedCents":0,"expandLot":true}
	if session:session.save(payload)
	else:game.api.post_json("/v1/housing",payload,saved)

func select(kind:String,id:String,serial:String) -> void:
	if pending or not building or guest:return
	if kind and kind!="piece" and draft.state.home.tenure!="own":return
	if kind=="stairs" and not draft.stairwell.has_area():return
	cancel()
	if editing_yard!=(catalog.tab=="Garden"):
		if view.eye_view:switch_view(false)
		editing_yard=catalog.tab=="Garden"
		hover={}
		reset_drag()
		garden.activate(editing_yard)
		update_controls()
		aim()
	if not kind:return
	if kind=="expand":
		if draft.dirty() or newer:
			say("Save or undo pending edits before opening the lot.")
			return
		if lot_confirm_until>Time.get_ticks_msec():
			lot_confirm_until=0
			expand_lot()
		else:
			say("Click again to permanently open the lot. Your home stays. The prefab garage becomes land and the car moves to the curb.")
			lot_confirm_until=Time.get_ticks_msec()+7000
			timeout=lot_confirm_until
		return
	lot_confirm_until=0
	if kind=="remove_garage":
		draft.set_garage({})
		refresh()
		say("Garage door removed   ·   Save to park at the curb")
		return
	if kind=="add_level":
		var problem:=draft.add_level(session.people,session.local_id) if session else draft.add_level()
		if problem:say(problem)
		else:
			if view.eye_view:switch_view(false)
			refresh()
			say("Stairs installed   ·   Building on floor %d   ·   PgUp / PgDn to change floors"%(draft.level+1))
		return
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

func turn_button(direction:int) -> void:
	if editing_yard:garden.turn_button(direction)
	elif piece:rotate_piece(direction)
	else:camera(KEY_Q if direction<0 else KEY_E)

func rotate_piece(direction:=1) -> void:
	if pending or not piece:return
	piece.rotation=posmod(int(piece.rotation)+90*direction,360)
	aim()

func store() -> void:
	if pending or not building or not can_move or guest:return
	if garden_target>=0:focus_decoration()
	elif editing_yard and hover and not garden.placing():catalog.switch("Furniture")
	if editing_yard:
		garden.remove_item()
		return
	var obj:=piece if piece else hover
	if not obj or not view.targets.has(obj.id):return
	var owned:bool=draft.owned.has(obj.id)
	draft.move(obj,true)
	if piece:cancel()
	refresh()
	say("Moved to storage" if owned else "Removed from purchase")

func review_sale(obj:Dictionary) -> void:
	if pending or guest or not building or not can_move or is_instance_valid(dialog):return
	var refund:=draft.sale_value(obj.id)
	if not refund:return
	reset_drag()
	dialog=UI.block(self,Rect2(0,0,1600,900),Color("041b32b8"))
	dialog.mouse_filter=MOUSE_FILTER_STOP
	dialog.set_meta("sale",obj.id)
	var card:=Panel.new()
	card.name="Sale"
	card.add_theme_stylebox_override("panel",UI.box(PAPER,Color.TRANSPARENT,24))
	UI.place(dialog,card,Rect2(452,320,696,260))
	UI.text(card,Rect2(20,18,656,54),"Sell "+draft.catalog[obj.definitionId].name+"?",25,INK,810,CENTER,true)
	UI.text(card,Rect2(20,76,656,36),"Receive "+UI.money(refund)+" on save, half the catalog price.",19,INK,700,CENTER)
	UI.text(card,Rect2(20,115,656,33),"You can undo until you save. Storage keeps the piece for later.",17,INK,560,CENTER)
	Catalog.button(card,Rect2(28,178,154,54),"Cancel",dismiss).grab_focus()
	Catalog.button(card,Rect2(194,178,195,54),"Store instead",resolve_sale.bind(obj,refund,false)).name="Store"
	Catalog.button(card,Rect2(401,178,267,54),"Sell for "+UI.money(refund),resolve_sale.bind(obj,refund,true),LIME).name="Confirm"
	stage.queue_redraw()

func resolve_sale(obj:Dictionary,refund:int,sell:bool) -> void:
	if not is_instance_valid(dialog) or dialog.get_meta("sale","")!=obj.id:return
	dismiss()
	if pending or guest or not building or not can_move or not view.targets.has(obj.id) or draft.sale_value(obj.id)!=refund:return
	if sell:
		if not draft.sell(obj.id):return
		say("Sale on save   ·   +"+UI.money(refund)+"   ·   Ctrl + Z to undo")
	else:
		draft.move(obj,true)
		say("Moved to storage")
	refresh()

func place() -> void:
	if issue:
		say(issue)
		return
	var obj:=piece
	cancel()
	draft.move(obj)
	refresh()

func place_stairs() -> void:
	if not inside():
		cancel()
		return
	if issue:
		say(issue)
		return
	if not stroke.has("stairs") or guest or not can_move:return
	var moved:=draft.move_stairs(stroke.stairs)
	cancel()
	if moved:
		refresh()
		say("Stairs moved on all floors")

func camera(key:int) -> void:
	if pending or anchor!=Vector2.INF:return
	if editing_yard and garden.held and key in [KEY_Q,KEY_E]:
		garden.rotate_item(-1 if key==KEY_Q else 1)
		return
	if piece and key in [KEY_Q,KEY_E]:
		rotate_piece(-1 if key==KEY_Q else 1)
		return
	if view.eye_view and key==KEY_HOME:view.return_to_door()
	else:view.key_input(key)
	aim()

func inside() -> bool:
	return Rect2(Vector2.ZERO,stage.size).has_point(pointer)

func leave_stage() -> void:
	if not looking and not hit:
		pointer=Vector2(-1,-1)
		aim()

func erase_cursor(active:bool) -> void:
	if active==(stage.mouse_default_cursor_shape==CURSOR_CAN_DROP):return
	stage.mouse_default_cursor_shape=CURSOR_CAN_DROP if active else CURSOR_ARROW
	if active:
		if not dollar:
			var icon:=Image.new()
			icon.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="39" height="36"><circle cx="16" cy="16" r="14.5" fill="#082b42" stroke="#ff524a" stroke-width="2.5"/><path d="M16 5v22M21 10Q19 8 16 8C9 8 8 14 16 16S23 24 16 24Q12 24 10 22" stroke="#fbfeff" stroke-width="2.6" stroke-linecap="round" fill="none"/><circle cx="30" cy="27" r="8" fill="#88f0c8" stroke="#082b42" stroke-width="2"/><path d="M30 23v8M26 27h8" stroke="#082b42" stroke-width="2.5" stroke-linecap="round"/></svg>')
			dollar=ImageTexture.create_from_image(icon)
		cursor_owner=get_instance_id()
		if DisplayServer.get_name()!="headless":Input.set_custom_mouse_cursor(dollar,Input.CURSOR_CAN_DROP,Vector2(16,16))
	elif cursor_owner==get_instance_id():
		cursor_owner=0
		if DisplayServer.get_name()!="headless":Input.set_custom_mouse_cursor(null,Input.CURSOR_CAN_DROP)
	# Modifier keys can toggle the tool without any mouse motion.
	if is_inside_tree() and DisplayServer.get_name()!="headless":get_viewport().update_mouse_cursor_state()

# Keep the existing model and any prior overlays. Moving the cursor within
# the same object does not require rebuilding or revisiting its meshes.
func mark_item(id:String) -> void:
	if marked_item==id:return
	for mesh in marked_parts:
		if is_instance_valid(mesh):mesh.material_overlay=marked_parts[mesh]
	marked_parts.clear()
	marked_item=id
	if not id:return
	var model:Node=view.furnishings.get_node_or_null(id)
	if not model:return
	var parts:Array=model.find_children("*","MeshInstance3D",true,false)
	if model is MeshInstance3D:parts.append(model)
	for mesh in parts:
		marked_parts[mesh]=mesh.material_overlay
		mesh.material_overlay=view.red

func wall_vertex(point:Vector2) -> Vector2:
	# The plan grid is drawn just above the floor. Undo its projection
	# offset so the nearest corner stays the same after rotating the view.
	point-=view.grid(pixel(Vector2.ZERO))
	return draft.Brush.vertex(point,draft.limit.size)

func aim() -> void:
	garden_target=-1
	if editing_yard:
		hover={}
		stair_hover=false
		garden.point_at(pointer)
		if inside() and garden.tab=="Garden" and not garden.placing() and garden.hovered<0 and not pending:
			hover=view.pick(pointer)
			if not hover and draft.state.home.tenure=="own":stair_hover=view.points_at_stairs(pointer)
		return
	find_target()
	# An idle cursor can pick up any visible piece on the deed. Keep
	# drags, paint strokes and held tools bound to their original target.
	if garden and not view.eye_view:
		var tile:Vector2i=Garden.Preview.EMPTY
		if draft.yard.objects and not (tool or hover or stair_hover or hit or pending) and anchor==Vector2.INF and inside():
			tile=garden.view.location(pointer,draft.yard.objects)
			for i in draft.yard.objects.size():
				var item:Dictionary=draft.yard.objects[i]
				if garden.view.model.local_cell(Vector2i(item.x,item.y))==tile:
					garden_target=i
					break
		garden.view.point(tile if garden_target>=0 else Garden.Preview.EMPTY,true,false)
		if garden_target>=0:
			issue=""
			erase_cursor(false)
			mark_item("")
			return
	if tool=="stairs":
		if stroke.has("stairs"):view.preview_stairs(stroke.stairs,view.red if issue else view.green)
		else:view.preview_stairs(draft.steps.position)
	var active:bool=deleting and inside() and (not hover.is_empty() or draft.state.home.tenure=="own")
	if active and hover and draft.owned.has(hover.id) and not draft.sale_value(hover.id):
		issue=Bindings.hint("Included furniture stays with the home. Press X to store this piece." if hover.id.begins_with("deed-") else "Legendary rewards stay with you. Press X to store this piece.")
		active=false
	erase_cursor(active)
	mark_item(hover.id if active and hover else "")
	erase_delta=0
	if not active or issue:return
	if hover:
		erase_delta=-draft.sale_value(hover.id) if draft.owned.has(hover.id) else -int(draft.catalog[hover.definitionId].priceCents)
	elif stroke.has("removed"):
		erase_delta=draft.preview_bill("erase",option,stroke)-draft.costs

func find_target() -> void:
	hover={}
	stair_hover=false
	issue=""
	stroke={}
	stage.queue_redraw()
	action_hint=""
	if building and (pending or is_instance_valid(dialog)):return
	if not building:
		if view.stairs.walking():
			interactions.clear_target()
			return
		if looking:
			var target:=view.target_at(pointer,interactions.seated)
			if interactions.seated:action_hint=interactions.aim(target,pointer)
			elif (owner_id or is_instance_valid(tour_frontage)) and view.aiming_at_exit():
				# From an angle the door's broad exit target can overlap
				# the plate on the next panel. Give a direct hit priority.
				if not touring and not target:
					action_hint=interactions.aim(target,pointer)
					if interactions.current.get("kind")=="switch":return
				interactions.clear_target()
				action_hint="Step outside"
			elif not touring:action_hint=interactions.aim(target,pointer)
		return
	if piece:
		view.ghost.visible=inside()
		if inside():issue=view.preview(piece,view.grid(pointer)+offset)
		return
	if not inside():return
	var kind:=brush
	if not kind and not deleting:
		hover=view.pick(pointer)
		if not hover and not guest and draft.state.home.tenure=="own":stair_hover=view.points_at_stairs(pointer)
		return
	var point:=view.grid(pointer)
	if kind=="stairs":
		var at:=Vector2i((point-view.grid(pixel(Vector2.ZERO))-Vector2(draft.steps.size)*.5+offset).round())
		stroke={"stairs":at}
		issue=draft.stair_issue(at)
		if not issue and session and at!=draft.steps.position:
			var area:=Rect2(Vector2(at),Vector2(draft.stairwell.size)).grow(.35)
			for person in session.people:
				if person.id!=session.local_id and area.has_point(Vector2(person.x,person.y)):
					issue="Someone is standing on the proposed stairs or landing."
					break
		return
	if deleting:
		if anchor==Vector2.INF:
			# A wall tool should still reach the panel behind a tall cabinet.
			hover=view.pick(pointer)
			if hover and (tool not in Catalog.TOOLS or not draft.nearest_panel(point,.2)):return
			hover={}
			if not kind:return
		elif erase_item:
			hover=view.pick(pointer)
			if hover.get("id","")!=erase_item:
				hover={}
				issue="Release over the same piece to remove it."
			return
	var start:=point if anchor==Vector2.INF else anchor
	if kind=="door" and not view.eye_view:
		# Match the same raised plan grid used to start a wall stroke.
		start-=view.grid(pixel(Vector2.ZERO))
	if not Rect2(draft.limit).grow(.23).has_point(start):
		issue="Start inside the home."
		return
	if kind in ["solid","floor"] and (filling if anchor==Vector2.INF else room_fill):
		stroke=draft.room_stroke(start,kind,option)
		issue=stroke.issue
		var end:=Vector2i(point.floor())
		if not issue and not Draft.Brush.contains(stroke.members,end,draft.limit.size):
			issue="Release in the selected room."
	elif kind=="switch":
		stroke=draft.switch_stroke(start,draft.plan.switches)
		issue=stroke.issue
		if start.distance_to(point)>.45:issue="Switch placement cancelled."
	elif kind=="garage":
		stroke=draft.garage_stroke(point)
		issue=stroke.issue
	elif kind=="floor":
		stroke={"area":draft.Brush.area(start,point,draft.limit.size)}
	elif kind=="solid":
		var vertex:=wall_vertex(start)
		var target:=wall_vertex(point)
		var delta:=point-start
		if absf(delta.x)>=absf(delta.y):target.y=vertex.y
		else:target.x=vertex.x
		if delta.length()<.22 or vertex==target:
			stroke={"vertex":vertex}
			return
		stroke=draft.wall_stroke(vertex,target,kind,option)
		issue=stroke.issue
	else:
		if kind=="erase" and start.distance_to(point)<.22:
			var panel:=draft.nearest_panel(start,.4)
			if not panel:
				issue="Point at a wall or a piece of furniture."
				return
			start=(panel.a+panel.b)*.5
			point=start
		stroke=draft.wall_stroke(start,point,kind,option)
		issue=stroke.issue
		if kind=="erase" and not issue and not stroke.removed:issue="No removable walls in this selection."

func click(pressed:bool) -> void:
	if not building:
		if pressed and looking and not view.stairs.walking():
			aim()
			if interactions.seated or interactions.current.get("kind")=="switch":interactions.use()
			elif (owner_id or is_instance_valid(tour_frontage)) and view.aiming_at_exit():exit_to_street()
			elif not touring:interactions.use()
		return
	if pressed:
		timeout=0
		if piece:
			place()
		elif stair_hover:
			select("stairs","","")
			stair_grab=true
			click_origin=pointer
			offset=Rect2(draft.steps).get_center()-view.grid(pointer)+view.grid(pixel(Vector2.ZERO))
			aim()
		elif tool=="stairs":
			place_stairs()
		elif brush or (deleting and hover):
			# A modifier released before the mouse must not change the
			# material or turn a demolition into a construction stroke.
			erase_item=hover.id if deleting and hover else ""
			drag_tool="erase" if erase_item else brush
			room_fill=filling
			anchor=view.grid(pointer)
			aim()
		elif hover:
			if looking:pick(hover)
			else:
				hit=hover
				click_origin=pointer
	elif stair_grab:
		stair_grab=false
		if click_origin.distance_to(pointer)>5.:place_stairs()
	elif anchor!=Vector2.INF:
		anchor=Vector2.INF
		if not inside():say("Stroke cancelled.")
		elif issue:say(issue)
		elif erase_item:
			if hover.get("id")==erase_item:
				if draft.owned.has(erase_item):review_sale(hover)
				else:store()
		elif stroke and not stroke.has("vertex"):
			if stroke.has("members"):draft.commit(stroke.key,stroke.rows)
			elif drag_tool=="floor":draft.repaint(stroke.area,option)
			elif drag_tool=="garage":
				draft.set_garage(stroke)
				say("Garage ready   ·   Drive in and step out to park after saving")
			elif drag_tool=="switch":
				draft.commit("switches",stroke.rows)
				say("Switch removed" if stroke.removing else "Switch added")
				timeout=Time.get_ticks_msec()+850
			else:draft.commit("walls",stroke.rows)
			refresh()
		erase_item=""
		aim()
	elif dragging:
		dragging=false
		if inside():place()
		else:cancel()
	elif hit:pick(hit)

func focus_decoration() -> void:
	catalog.switch("Garden")
	if garden.tab!="Garden":garden.select_tab("Garden")
	aim()

func stage_input(event:InputEvent) -> void:
	if pending or looking or is_instance_valid(dialog) or not event is InputEventMouse:return
	if view.eye_view:
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:capture()
		return
	pointer=event.position
	erasing=event.ctrl_pressed
	filling=event.shift_pressed
	if hit and pointer.distance_to(click_origin)>5:pick(hit,true)
	if (piece or (editing_yard and garden.held)) and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		turn_button(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1)
		return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
		view.pan+=view.on_floor(pointer-event.relative)-view.on_floor(pointer)
		view.refresh_camera()
		aim()
		return
	if view.camera_input(event):
		aim()
		return
	aim()
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		if garden_target>=0:focus_decoration()
		elif editing_yard and (hover or stair_hover):
			catalog.switch("Furniture")
			erasing=event.ctrl_pressed
			aim()
	if editing_yard:
		garden.stage_input(event)
		return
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
		elif game.has_method("read_local"):read_local("phone")
		else:back()
		return
	elif is_instance_valid(dialog):return
	elif pending:pass
	elif event.is_command_or_control_pressed():
		if not History.shortcut(event,save,history):return
	else:
		match Bindings.code(event):
			KEY_C:open_sheet("duty_character")
			KEY_I:open_sheet("field_inventory")
			KEY_G:
				if building:open_yard()
				else:group_up()
			KEY_P:
				if building or not session:return
				read_local("phone")
			KEY_F:
				if looking and not building:click(true)
				else:return
			KEY_X,KEY_DELETE:store()
			KEY_E:
				if looking and not building:click(true)
				else:camera(Bindings.code(event))
			KEY_Q,KEY_HOME:camera(Bindings.code(event))
			KEY_PAGEUP,KEY_PAGEDOWN:
				if not step_level(1 if event.keycode==KEY_PAGEUP else -1):return
			KEY_V:toggle_view()
			KEY_B:
				if not building:start_build()
				elif looking:unlock()
				elif view.eye_view:capture()
			KEY_TAB:toggle_menu()
			_:return
	window_view.set_input_as_handled()

func _process(dt:float) -> void:
	if not draft.state or not is_visible_in_tree():return
	if looking and not pending and not closet.active:
		if interactions.seated and Input.get_vector("move_left","move_right","move_up","move_down"):
			interactions.stand()
			aim()
		var before:Vector3=view.lens.position
		if view.advance(dt,Input.get_vector("move_left","move_right","move_up","move_down"),not building) and not building and (owner_id or is_instance_valid(tour_frontage)):
			exit_to_street()
			return
		if before!=view.lens.position:aim()
	var message:=""
	var color:=PAPER
	var kind:=brush
	if editing_yard and (garden.placing() or not (hover or stair_hover)):
		message=garden.prompt()
		if garden.issue:color=RED
		elif garden.held and garden.target!=Garden.Preview.EMPTY:color=GREEN
	elif garden_target>=0:
		message=Garden.Art.PROPS[draft.yard.objects[garden_target].definitionId]+Bindings.hint("   ·   Click to move   ·   X to remove")
	elif piece:
		var def:Dictionary=draft.catalog[option]
		message=def.name+"   ·   %d°   ·   "%piece.rotation
		if not issue and not draft.owned.has(piece.id) and not view.targets.has(piece.id) and not draft.on_other_floor(piece.id):message+=UI.money(def.priceCents)+" on save   ·   "
		message+=issue if issue else "Click to place" if inside() else "Aim at the floor"
		color=RED if issue else GREEN if inside() else PAPER
	elif deleting and (hover or kind=="erase"):
		if issue:message=issue
		elif hover:
			message=("Sell " if draft.owned.has(hover.id) else "Cancel purchase   ·   ")+draft.catalog[hover.definitionId].name
		elif stroke.has("removed"):
			var count:int=stroke.removed.size()
			message="Remove 1 panel" if count==1 else "Remove %d panels"%count
		else:message="Point at an interior wall or a piece of furniture."
		if (hover or stroke.has("removed")) and not issue:
			var total:int=draft.costs+erase_delta
			message+="   ·   "+("Receive "+UI.money(-total)+" on save" if total<0 else UI.money(total)+" due on save")
		color=RED
	elif hover:
		message=draft.catalog[hover.definitionId].name+"   ·   Click to move"
		if not guest:message+=Bindings.hint("   ·   X to ")+("store" if draft.owned.has(hover.id) else "remove")
	elif stair_hover:
		message="Stairs   ·   Click or drag to move on all floors"
	elif kind=="stairs":
		message=issue if issue else "Move stairs   ·   All flights and landings move together   ·   Free"
		color=RED if issue else GREEN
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
		message=Catalog.FLOORS.get(option,"Remove floor") if kind=="floor" else Catalog.TOOLS.get(kind,"Garage door")
		if kind=="door" and not draft.level:
			message="Door   ·   Choose an interior wall" if draft.apartment() else "Exterior door" if stroke.get("exterior_door",false) else "Door   ·   Choose an interior or exterior wall"
		if stroke.has("members"):
			message+="   ·   %d tiles"%stroke.members.size() if kind=="floor" else "   ·   Paint %d panels"%stroke.boundary.size()
		if stroke.has("area"):message+="   ·   1 tile" if stroke.area.get_area()==1 else "   ·   %d tiles"%stroke.area.get_area()
		if stroke.has("vertex"):message+="   ·   Drag from this corner"
		elif issue:
			message=issue
			color=RED
		elif stroke and draft.rates:
			var quote:=draft.preview_bill(kind,option,stroke)
			message+="   ·   "+UI.money(quote)+" total after placement"
			if quote>draft.state.cashCents:color=RED
	elif closet.active:message=closet.prompt
	elif looking and building:message=Bindings.hint("Tab   Catalog      ·      V   Floor plan      ·      Ctrl + S   Save")
	elif looking:
		message=Bindings.hint("WASD   Walk      ·      Tab   Menu")
		if session:message+=Bindings.hint("      ·      G   Group up")
		if can_move:message+=Bindings.hint("      ·      B   Build")
		if action_hint:message=Bindings.hint("Click or press F   ·   ")+action_hint
	if looking and piece:message+="     /     Wheel   Rotate     /     Right click   Cancel"
	if newer:message="Home changed   ·   Ctrl + S to review"
	if pending:message="Saving home…"
	elif timeout>Time.get_ticks_msec() and not (deleting and (hover or stroke.has("removed"))):message=notice
	toast.visible=not message.is_empty() and not is_instance_valid(dialog)
	if toast.text!=message:
		toast.text=message
		toast.size=Vector2(minf(1130,toast.get_theme_font("font").get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+46),42)
	if toast.get_theme_color("font_color")!=color:toast.add_theme_color_override("font_color",color)
	position_tip()

func pixel(p:Vector2) -> Vector2:
	return view.grid_to_screen(p,.025)

func outline(r:Rect2,tone:Color) -> void:
	var points:=PackedVector2Array([pixel(r.position),pixel(Vector2(r.end.x,r.position.y)),pixel(r.end),pixel(Vector2(r.position.x,r.end.y))])
	stage.draw_colored_polygon(points,Color(tone,.19))
	points.append(points[0])
	stage.draw_polyline(points,tone,3.,true)

func switch_finish(wall:Dictionary) -> String:
	return draft.cell_at(draft.plan,int(wall.x),int(wall.y)).surfaceId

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

func draw_panel(a:Vector2,b:Vector2,tone:Color) -> void:
	var start:=pixel(a)
	var end:=pixel(b)
	var rise:=view.grid_to_screen(Vector2.ZERO,1.6)-pixel(Vector2.ZERO)
	stage.draw_colored_polygon(PackedVector2Array([start,end,end+rise,start+rise]),Color(tone,.39 if tone==REMOVE else .29))
	stage.draw_line(start,end,tone,6.,true)

func erase_price() -> String:
	if hover and draft.owned.has(hover.id):return "+"+UI.money(-erase_delta)+" sale"
	if erase_delta<0:return UI.money(-erase_delta)+" less due"
	if erase_delta>0:return UI.money(erase_delta)+" more due"
	return "$0 change"

func draw_erase_price() -> void:
	var text:=erase_price()
	var extent:=Vector2(label_face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+24,32)
	var at:=pointer+Vector2(21,14)
	at.y=maxf(62.,at.y)
	if at.x+extent.x>stage.size.x-3:at.x=pointer.x-extent.x-21
	if at.y+extent.y>stage.size.y-3:at.y=pointer.y-extent.y-14
	stage.draw_style_box(price_box,Rect2(at,extent))
	stage.draw_string(label_face,at+Vector2(12,22),text,HORIZONTAL_ALIGNMENT_LEFT,-1,16,PAPER)

func draw_stage() -> void:
	if not pending and not is_instance_valid(dialog):surroundings.draw_on(stage)
	if editing_yard or not is_instance_valid(view) or closet.active or is_instance_valid(dialog) or pending:return
	if view.eye_view:
		if not looking:return
		var p:=pointer
		var tone:=(RED if issue else GREEN) if piece else MINT if hover or action_hint else PAPER
		stage.draw_circle(p,6,Color("132532ab"),true,-1,true)
		stage.draw_circle(p,3,tone,true,-1,true)
		stage.draw_arc(p,11,0,TAU,36,tone,1.7,true)
		return
	var dims:=draft.limit.size
	if draft.plan.get("sparse",false):outline(Rect2(Vector2.ZERO,Vector2(dims)),MINT)
	var kind:=brush
	if kind:
		var faint:=Color("f5ffff59")
		if piece:
			for x in dims.x:stage.draw_line(pixel(Vector2(x+.5,0)),pixel(Vector2(x+.5,dims.y)),Color(faint,.13),1.,true)
			for y in dims.y:stage.draw_line(pixel(Vector2(0,y+.5)),pixel(Vector2(dims.x,y+.5)),Color(faint,.13),1.,true)
		for x in dims.x+1:stage.draw_line(pixel(Vector2(x,0)),pixel(Vector2(x,dims.y)),faint,1.,true)
		for y in dims.y+1:stage.draw_line(pixel(Vector2(0,y)),pixel(Vector2(dims.x,y)),faint,1.,true)
		if draft.stairwell.has_area() and kind!="stairs":outline(Rect2(draft.stairwell),MIST)
	var tone:=REMOVE if deleting else RED if issue else GREEN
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
	if hover:outline(draft.footprint(hover),REMOVE if deleting and not issue else MINT)
	if stair_hover:outline(Rect2(draft.stairwell),MINT)
	if stroke.has("stairs"):
		outline(Rect2(Vector2(stroke.stairs),Vector2(draft.steps.size)),tone)
		outline(Rect2(Vector2(stroke.stairs)+Vector2.DOWN*draft.steps.size.y,Vector2(draft.steps.size.x,1)),RED if issue else MINT)
	if piece and view.ghost.visible:
		var r:=draft.footprint(piece)
		outline(r,tone)
		var arrow:=Vector2.DOWN.rotated(deg_to_rad(piece.rotation))
		var edge:=r.get_center()+arrow*r.size*.5
		stage.draw_colored_polygon(PackedVector2Array([pixel(edge+arrow*.48),pixel(edge+arrow.orthogonal()*.33),pixel(edge-arrow.orthogonal()*.33)]),tone)
	if kind=="switch":draw_switches()
	elif stroke.has("area"):
		outline(Rect2(stroke.area),tone)
		if stroke.has("garage"):
			var g:Dictionary=stroke.garage
			outline(draft.garage_lane(g),tone)
			stage.draw_line(pixel(Vector2(g.x,g.y)),pixel(Vector2(g.x+g.get("width",8),g.y)),tone,7.,true)
	elif stroke.has("vertex"):
		var node:=pixel(stroke.vertex)
		stage.draw_circle(node,8.,INK,true,-1,true)
		stage.draw_arc(node,6.,0,TAU,32,tone,2.,true)
		stage.draw_circle(node,2.5,tone,true,-1,true)
	elif deleting:
		if issue or not inside():return
		for wall in stroke.get("removed",[]):
			var start:=Vector2(wall.x+int(wall.edge=="east"),wall.y+int(wall.edge=="south"))
			draw_panel(start,start+(Vector2.RIGHT if wall.edge in ["north","south"] else Vector2.DOWN),REMOVE)
		if hover or stroke.has("removed"):draw_erase_price()
	elif stroke.has("a"):draw_panel(stroke.a,stroke.b,tone)

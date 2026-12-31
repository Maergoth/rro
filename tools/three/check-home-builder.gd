extends SceneTree
## Generate the offline JSON with node tools/three/home-fixtures.mjs first.
## An optional output directory after -- enables captures in graphical runs.
const Draft=preload("res://scripts/home_draft.gd")
const Builder=preload("res://scripts/home_builder.gd")
const Video=preload("res://scripts/video_settings.gd")
const Rays=preload("res://scripts/rt_scene.gd")
const RayPass=preload("res://scripts/rt_pass.gd")
const LocalWalk=preload("res://scripts/local_walk.gd")
const RestaurantView=preload("res://scripts/restaurant_build_view.gd")
const Layout=preload("res://scripts/ui_layout.gd")
const Api=preload("res://scripts/api_client.gd")
var api=self
var bootstrap:={"character":{"id":"host"}}
var payload:Dictionary
var reply:Callable
var output:=""
var errors:=[]

class Offline extends Builder:
	# Exercise the real editor without moving or locking the desktop cursor.
	func capture() -> void:
		if DisplayServer.get_name()=="headless":
			super.capture()
			return
		looking=true
		hud.hide()
		pointer=stage.size*.5
		aim()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args:output=args[0]
	run.call_deferred()

func post_json(route:String,body:Dictionary,callback:Callable) -> void:
	if route=="/v1/character/household":
		callback.call(true,{"expired":false,"stale":false},200)
		return
	check(route=="/v1/housing" and body.action=="save","Unexpected endpoint")
	payload=body.duplicate(true)
	reply=callback

func request_json(route:String,method:int,_body:Dictionary,callback:Callable,quiet:bool) -> void:
	check(route=="/v1/character/inventory?gear=1&fishing=1" and method==HTTPClient.METHOD_GET and quiet,"At home, read the player's equipment without a street action")
	callback.call(true,{"cashCents":7300,"ownedItems":[],"fishing":{"catalog":[{"id":"willow","kind":"rod","name":"Willow creek rod"}],"charms":[],"bait":{},"owned":["willow"],"equipped":{"rod":"willow"},"basket":{}}},200)

func check_header_scale(b:Builder) -> void:
	var area:=b.get_global_rect().grow(1.)
	for percent in [75,150]:
		Layout.restore({"zoom":percent,"panels":{"header":{"scale":percent},"home_tools":{"scale":percent}}})
		call_group("ui_scale_views","refresh_ui_scale")
		for i in 3:await process_frame
		check(area.encloses(b.bar.row.get_global_rect()),"Home header fits at "+str(percent))
		for button:Button in b.bar.row.get_children().filter(func(n):return n is Button and n.is_visible_in_tree()):
			check(area.encloses(button.get_global_rect()),"Visible header action "+button.text)
		if b.building:
			check(area.encloses(b.catalog.get_global_rect()) and area.encloses(b.tools.get_global_rect()),"Build tools fit on screen")
			check(not b.catalog.get_global_rect().intersects(b.tools.get_global_rect()),"Catalog clears the footer")
			check(not b.catalog.get_global_rect().intersects(b.bar.row.get_global_rect()),"Catalog clears the header")
			var right:float=b.catalog.get_global_rect().position.x
			for item:Button in b.catalog.tabs.values():
				check(item.get_global_rect().position.x>=right-.1 and b.catalog.get_global_rect().encloses(item.get_global_rect()),"Catalog tab size "+item.text)
				right=item.get_global_rect().end.x
	Layout.restore({})
	call_group("ui_scale_views","refresh_ui_scale")
	await process_frame

func full_block(custom:bool) -> void:
	var b:=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("country-block" if custom else "country-cottage"),true)
	await process_frame
	var g:=b.garden
	var yard:=g.view
	var stage:=Rect2(Vector2.ZERO,b.stage.size)
	check(yard.model.sections.size()==4 and g.controls.has("garage")!=custom,"The full rural deed includes all four sections and only the finished cottage has a garage")
	var saved:=Vector2i(27,4)
	var local:=yard.model.local_cell(saved)
	check(yard.model.saved_cell(local)==saved and not yard.model.prop_issue(local),"Far side tile maps back to its saved yard cell")
	var before:=yard.model.get_child(0).get_instance_id()
	b.draft.repaint(Rect2i(0,0,1,1),"oak-plank")
	b.refresh()
	check(yard.model.get_child(0).get_instance_id()==before,"Indoor finishes must not rebuild the yard")
	var start:=Time.get_ticks_usec()
	for mode in 2:
		for turn in 4:
			press(b,KEY_E)
			for section:Rect2i in yard.model.sections:
				for corner:Vector2i in [section.position,section.end,Vector2i(section.position.x,section.end.y),Vector2i(section.end.x,section.position.y)]:
					check(stage.has_point(yard.pixel(corner.x,corner.y)),"Fit should include the entire block in either view")
			check(yard.location(yard.pixel(local.x+.5,local.y+.5))==local,"Camera turn changed yard coordinates")
			var p:=Vector2(b.draft.limit.size)*.75
			check(b.view.grid(b.view.grid_to_screen(p,0.)).distance_to(p)<.01,"Camera turn changed room coordinates")
		b.nav.overhead.pressed.emit()
	print("Full block camera and projection checks %.1f ms"%[(Time.get_ticks_usec()-start)*.001])
	press(b,KEY_G)
	g.cards.roses.pressed.emit()
	var ev:=InputEventMouseButton.new()
	ev.button_index=MOUSE_BUTTON_LEFT
	ev.pressed=true
	ev.position=b.stage.get_global_transform_with_canvas()*yard.pixel(local.x+.5,local.y+.5)
	root.push_input(ev,true)
	ev.pressed=false
	root.push_input(ev,true)
	check(b.draft.yard.objects.size()==1 and b.draft.yard.objects[0].x==saved.x,"Normal pointer input reaches the far side of the lot")
	if custom:
		check(not g.controls.grounds.visible and not g.landscape,"A freeform lot keeps the whole parcel available for building")
		b.free()
		await process_frame
		return
	check(g.controls.grounds.visible,"A finished home can landscape the extra grounds")
	g.controls.grounds.pressed.emit()
	g.controls.designs.orchard.pressed.emit()
	check(g.landscape and g.landscape.get_parent()==b.view.room and not b.draft.yard.has("grounds"),"Landscape preview shares the room and does not change the draft")
	b.back()
	check(not g.landscape and yard.model.sections.size()==4 and b.draft.yard.objects.size()==1,"Cancel restores individual tiles and decorations")
	g.controls.grounds.pressed.emit()
	g.controls.designs.terrace.pressed.emit()
	g.controls.apply_grounds.pressed.emit()
	check(g.landscape and b.draft.yard.grounds=="terrace" and not yard.model.visible_prop(b.draft.yard.objects[0]),"Applying a design hides dormant decorations")
	press(b,KEY_V)
	check(b.view.eye_view and not yard.model.visible and not g.landscape.visible,"First-person mode leaves the real street in charge")
	press(b,KEY_G)
	check(not b.view.eye_view and b.editing_yard and yard.model.visible and g.landscape.visible,"Garden from walking restores the entire plan")
	press(b,KEY_Z,true)
	check(not g.landscape and yard.model.visible_prop(b.draft.yard.objects[0]),"Undo restores the extra land")
	b.free()
	await process_frame

func outside_from_room() -> void:
	var market:=preload("res://scripts/housing_market.gd").new()
	root.add_child(market)
	market.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	market.game=self
	market.status=Label.new()
	market.add_child(market.status)
	market.controls.back=Button.new()
	market.add_child(market.controls.back)
	market.state=fixture("furnished")
	market.open_room(true,market.state,{"ownerId":"host","visitId":"","access":"owner","people":[],"canMove":true})
	var b:Builder=market.builder
	b.session.set_process(false)
	await process_frame
	put(b,"nightstand",Vector2i(3,1))
	var cost:=b.draft.costs
	check(cost>0 and b.catalog.tabs.Garden.visible and not b.nav.visitors.visible,"Homeowner needs garden tools during build")
	check(b.bar.title.text.contains("%d / %d pieces"%[b.draft.placed,b.draft.state.home.objectLimit]) and b.nav.save.text.contains(Builder.UI.money(cost)),"Header shows capacity and purchase quote")
	await check_header_scale(b)
	var garden:=b.garden
	check(not b.editing_yard and garden.view.model.is_visible_in_tree() and b.view.furnishings.get_child_count()==3,"The plan opens on the entire lot, including pending furniture")
	check(garden.view.lens==b.view.lens and garden.view.surface==b.view.viewport_3d and garden.view.model.get_parent()==b.view.room,"Room and yard share one camera, world and viewport")
	var pose:=b.view.lens.transform
	b.catalog.tabs.Garden.pressed.emit()
	check(b.visible and b.editing_yard and garden.visible and b.catalog.visible and b.view.visible,"Garden is part of the same catalog and stage")
	check(garden.view.model.address.fromInside and not garden.view.model.has_node("WindowInterior") and b.view.lens.transform.is_equal_approx(pose),"Selecting garden tools preserves the cutaway, furnishings and camera")
	check(b.nav.save.text.contains(Builder.UI.money(cost)),"Keep the pending purchase visible outside")
	await check_header_scale(b)
	check(b.catalog.get_global_rect().grow(1.).encloses(garden.get_global_rect()),"Garden tools fit in the shared catalog")
	b.nav.overhead.pressed.emit()
	check(garden.view.overhead and not b.looking,"Overhead view applies to the whole property")
	var origin:=garden.view.pixel(2.,2.)
	var zoom:=InputEventMouseButton.new()
	zoom.pressed=true
	zoom.position=origin
	zoom.button_index=MOUSE_BUTTON_WHEEL_UP
	b.stage_input(zoom)
	check(b.view.zoom<1. and origin.distance_to(garden.view.pixel(2.,2.))<.1,"Outside zoom stays on the pointed tile")
	var pan:=InputEventMouseMotion.new()
	pan.button_mask=MOUSE_BUTTON_MASK_MIDDLE
	pan.relative=Vector2(30,15)
	pan.position=origin+pan.relative
	b.stage_input(pan)
	check(pan.position.distance_to(garden.view.pixel(2.,2.))<.1,"Middle mouse pans in the yard")
	b.controls.fit.pressed.emit()
	check(b.view.pan==Vector3.ZERO and b.view.zoom==1.,"Fit resets the room and yard camera")
	garden.tabs.Ground.pressed.emit()
	var start:=InputEventMouseButton.new()
	start.position=garden.view.pixel(1.5,2.5)
	start.button_index=MOUSE_BUTTON_LEFT
	start.pressed=true
	b.stage_input(start)
	check(garden.placing(),"Ground drag starts on the pointed tile")
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	start.pressed=false
	b.stage_input(start)
	check(not b.draft.yard_dirty() and not garden.placing(),"Lost focus cancels ground painting")
	b.controls.cancel.pressed.emit()
	check(garden.tab=="Garden","Cancel clears the outdoor brush")
	garden.cards.roses.pressed.emit()
	b.controls.right.pressed.emit()
	check(garden.held.rotation in [90,270] and b.controls.store.disabled,"Shared controls turn the held decoration")
	var tile:=Vector2i(1,2)
	var new_tile:=Vector2i(2,2)
	var pick:=InputEventMouseButton.new()
	pick.position=garden.view.pixel(tile.x+.5,tile.y+.5)
	pick.button_index=MOUSE_BUTTON_LEFT
	pick.pressed=true
	b.stage_input(pick)
	check(b.draft.yard.objects.size()==1 and not b.draft.state.outside.exterior.objects,"Placement uses an independent draft")
	pick.pressed=false
	b.stage_input(pick)
	mouse(b,Vector2(1.5,3),true)
	mouse(b,Vector2(1.5,3),false)
	check(b.piece.get("definitionId")=="bed" and not b.editing_yard,"Select indoor furniture with Garden open")
	b.cancel()
	pick.pressed=true
	b.stage_input(pick)
	check(b.editing_yard and garden.moving==0,"Select a garden piece directly from Furniture")
	var drag:=InputEventMouseMotion.new()
	drag.position=garden.view.pixel(new_tile.x+.5,new_tile.y+.5)
	b.stage_input(drag)
	pick.position=drag.position
	pick.pressed=false
	b.stage_input(pick)
	check(b.draft.yard.objects[0].x==2 and not garden.held,"Click-drag-release moves a yard object")
	press(b,KEY_Z,true)
	check(b.draft.yard.objects[0].x==1 and b.draft.costs==cost,"Undo a yard move, keep indoor purchases")
	b.catalog.tabs.Furniture.pressed.emit()
	check(not b.editing_yard and b.catalog.visible and not garden.visible and garden.view.model.visible,"Changing tools leaves the yard in place")
	b.nav.undo.pressed.emit()
	check(not b.editing_yard and not b.draft.yard_dirty() and not b.draft.payload().has("outside"),"Undo across areas keeps the current tools")
	b.nav.undo.pressed.emit()
	check(not b.editing_yard and not b.draft.dirty(),"The previous undo reverts the indoor purchase")
	b.nav.redo.pressed.emit()
	b.nav.redo.pressed.emit()
	check(not b.editing_yard and b.draft.yard.objects.size()==1 and b.draft.costs==cost,"Redo restores both areas in order")
	drag.position=garden.view.pixel(1.5,2.5)
	b.stage_input(drag)
	press(b,KEY_X)
	check(not b.draft.yard.objects and b.draft.costs==cost,"X from the furniture catalog removes a pointed decoration")
	b.nav.undo.pressed.emit()
	point_at(b,Vector2(1.5,3))
	press(b,KEY_X)
	check(b.draft.stored.size()==1 and b.draft.yard.objects.size()==1,"X from Garden stores a piece of indoor furniture")
	b.nav.undo.pressed.emit()
	check(not b.editing_yard and not b.draft.stored,"Undo restores the furniture without changing tabs")
	press(b,KEY_G)
	garden.tabs.Building.pressed.emit()
	check(not garden.view.model.address.fromInside,"The siding and roof tool shows the finish on this property")
	garden.controls.garage.pressed.emit()
	check((garden.view.model.transform*garden.Art.Facade.plan_frame(garden.view.model.address,b.draft.limit.size)).is_equal_approx(Transform3D.IDENTITY),"Garage side keeps the plan aligned with the street")
	var order:=b.draft.payload()
	check(order.outside.version==market.state.outside.version and order.outside.exterior.has("garageSide") and order.layout.objects.size()==3 and order.expectedCents==-cost,"A single request covers the home, yard and furniture")
	market.back()
	check(is_instance_valid(b.dialog) and b.visible,"One shared discard prompt covers unsaved edits")
	b.dismiss()
	check(b.building and b.draft.yard_dirty() and b.draft.costs==cost,"Keep editing leaves both areas intact")
	b.opened_as_editor=false
	market.back()
	b.discard()
	check(not b.draft.dirty() and not b.garden and not b.editing_yard and b.view.visible,"Discard releases the yard and restores both areas")
	check(not b.catalog.visible and b.nav.visitors.visible,"Access returns outside build mode")
	await process_frame
	check(b.looking and b.bar.is_visible_in_tree() and b.bar.inventory_button.is_visible_in_tree(),"Home keeps the shared header in first person")
	check(b.size==Vector2(1600,900) and b.bar.get_global_rect().size.x>=1599.,"Live home uses the full player viewport")
	check(not b.bar.title.text.contains("pieces"),"Leaving build mode clears the capacity readout")
	await check_header_scale(b)
	await shot("home-header")
	press(b,KEY_I)
	check(b.dialog!=null and not b.looking,"Inventory suspends home interaction")
	if b.dialog:
		b.dialog.page("Fishing")
		await process_frame
		var labels:=b.dialog.find_children("*","Label",true,false)
		check(labels.any(func(l):return l.is_visible_in_tree() and l.text=="Willow creek rod"),"Home inventory shows equipped fishing gear")
		for button:Button in b.dialog.find_children("*","Button",true,false):
			if button.is_visible_in_tree():check(button.text in ["Close","Items","Fishing","Catch"],"No fishing actions in the house")
		b.dialog.close()
		await process_frame
		check(not is_instance_valid(b.dialog) and b.looking,"Closing inventory resumes the home view")
		press(b,KEY_TAB)
		check(not b.looking and b.hud.visible,"Home Tab exposes controls")
		press(b,KEY_TAB)
		check(b.looking and not b.hud.visible,"Resume from the header")
	market.free()
	await process_frame

func check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		errors.append(message)

func fixture_path(id:String) -> String:
	var path:=OS.get_environment("RRO_HOUSING_TEST_ROOT")
	if not path:path="run/housing-test"
	if not path.is_absolute_path():path="res://../../"+path
	return path.path_join(id+".json")

func fixture(id:String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(fixture_path(id)))

func shot(title:String) -> void:
	if output.is_empty() or DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(title+".png"))==OK,"Capture failed")

func press(b:Builder,key:Key,ctrl:=false) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	event.ctrl_pressed=ctrl
	b._input(event)

func mouse(b:Builder,pos:Vector2,down:bool,ctrl:=false,shift:=false) -> void:
	var event:=InputEventMouseButton.new()
	event.ctrl_pressed=ctrl
	event.shift_pressed=shift
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=down
	event.position=b.pixel(pos)
	b.stage_input(event)

func point_at(b:Builder,pos:Vector2,ctrl:=false) -> void:
	var event:=InputEventMouseMotion.new()
	event.ctrl_pressed=ctrl
	event.position=b.pixel(pos)
	b.stage_input(event)

func release_ctrl(b:Builder) -> void:
	var event:=InputEventKey.new()
	event.keycode=KEY_CTRL
	event.pressed=false
	b._input(event)

func room_input() -> void:
	for use_mouse in [false,true]:
		var room:=Offline.new()
		root.add_child(room)
		room.setup(self,fixture("furnished"),false)
		room.owner_id="resident"
		# Returning to the street normally removes the room during this event.
		room.closed.connect(func(_layout):root.remove_child(room))
		await process_frame
		for play in [false,true,false,true]:
			var esc:=InputEventKey.new()
			esc.keycode=KEY_ESCAPE
			esc.pressed=true
			root.push_input(esc,true)
			esc.pressed=false
			root.push_input(esc,true)
			check(room.is_inside_tree() and room.looking==play and room.hud.visible!=play,"Escape left the home or lost mouse control")
		room.view.return_to_door()
		room.view.yaw=PI
		room.view.eye_camera()
		check(room.view.aiming_at_exit(),"Test is not facing the door")
		var action:InputEvent
		if use_mouse:
			action=InputEventMouseButton.new()
			action.button_index=MOUSE_BUTTON_LEFT
		else:
			action=InputEventKey.new()
			action.keycode=KEY_F
		action.pressed=true
		root.push_input(action,true)
		check(room.to_street and not room.is_inside_tree() and root.is_input_handled(),"The door action leaked to the parent")
		await process_frame

func drag_bed(b:Builder) -> void:
	var start:=b.stage.get_global_transform_with_canvas()*b.pixel(Vector2(1.5,3.))
	var end:=b.stage.get_global_transform_with_canvas()*b.pixel(Vector2(4.5,3.))
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	event.position=start
	root.push_input(event,true)
	var move:=InputEventMouseMotion.new()
	move.position=end
	move.relative=end-start
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(move,true)
	check(b.dragging and b.piece.definitionId=="bed" and b.view.ghost.visible,"Drag did not preview a move")
	event.position=end
	event.pressed=false
	root.push_input(event,true)
	check(b.draft.plan.objects[0].x==3 and b.draft.costs==0,"Drag did not move the owned piece")
	press(b,KEY_Z,true)
	check(not b.draft.dirty(),"Undo did not restore initial layout")

func put(b:Builder,id:String,at:Vector2i,turn:=0) -> void:
	b.select("piece",id,"")
	for angle in range(0,turn,90):b.controls.right.pressed.emit()
	var centre:=Vector2(at)+Vector2(b.draft.span(id,turn))*.5
	mouse(b,centre,true)
	check(b.piece.is_empty(),"Couldn’t place %s at %s (%s)"%[id,at,b.issue])
	mouse(b,centre,false)

func check_remove(b:Builder) -> void:
	var d:=b.draft
	var bed:Dictionary=d.plan.objects[0]
	var centre:=d.footprint(bed).get_center()
	var model:MeshInstance3D=b.view.furnishings.get_node(bed.id)
	var old:=model.material_overlay
	var refund:=floori(d.catalog.bed.priceCents*.5)
	point_at(b,centre)
	press(b,KEY_CTRL,true)
	check(b.marked_item==bed.id and model.material_overlay==b.view.red,"Pressing Ctrl over a stationary piece did not highlight it")
	check(b.stage.mouse_default_cursor_shape==Control.CURSOR_CAN_DROP and Builder.dollar and b.erase_delta==-refund,"Selling an owned piece needs a refund and dollar cursor")
	b._process(0.)
	check(b.toast.text.contains("Sell") and b.erase_price()=="+"+Builder.UI.money(refund)+" sale","Owned item lacks its sale preview")
	release_ctrl(b)
	check(model.material_overlay==old and b.stage.mouse_default_cursor_shape==Control.CURSOR_ARROW,"Ctrl release left a tint or dollar cursor")
	press(b,KEY_CTRL,true)
	press(b,KEY_ESCAPE)
	check(not b.deleting and not b.is_queued_for_deletion() and model.material_overlay==old,"Escape closed the room instead of clearing Ctrl")
	mouse(b,centre,true,true)
	mouse(b,Vector2(6,10),false,true)
	check(not d.dirty() and model.material_overlay==old,"Dragging off an item removed it")
	mouse(b,centre,true,true)
	b._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	mouse(b,centre,false)
	check(not d.dirty() and not b.deleting and model.material_overlay==old,"Interrupted removal left a tint or committed a change")
	point_at(b,centre,true)
	b.leave_stage()
	check(b.stage.mouse_default_cursor_shape==Control.CURSOR_ARROW and not b.marked_item,"A catalog hover kept the demolition cursor")
	mouse(b,centre,true,true)
	b.hide()
	b.show()
	mouse(b,centre,false)
	check(not b.deleting and not d.dirty() and model.material_overlay==old,"Hiding the builder left a pending demolition")
	mouse(b,centre,true,true)
	mouse(b,centre,false)
	check(is_instance_valid(b.dialog) and not d.dirty(),"Ctrl sold without confirmation")
	press(b,KEY_ESCAPE)
	check(not d.dirty() and not d.sales and b.view.targets.has(bed.id),"Cancelling a sale changed ownership")
	mouse(b,centre,true,true)
	mouse(b,centre,false)
	b.dialog.get_node("Sale/Store").pressed.emit()
	check(d.stored.has(bed.id) and not d.sales and not d.costs and not b.view.targets.has(bed.id),"Storage caused a sale")
	press(b,KEY_Z,true)
	check(not d.dirty() and b.view.targets.has(bed.id),"Undo did not restore stored furniture")
	mouse(b,centre,true,true)
	mouse(b,centre,false)
	b.dialog.get_node("Sale/Confirm").pressed.emit()
	var request:=d.payload()
	d.move(bed)
	check(d.placement_issue(bed).contains("pending sale") and d.payload()==request,"A stale placement resurrected furniture marked for sale")
	check(request.saleIds==[bed.id] and request.expectedCents==refund and request.expectedSaleCents==refund,"Sale quote and payload disagree")
	check(not d.stored.has(bed.id) and not d.sell(bed.id) and d.costs==-refund and b.nav.save.text.contains("+"),"Sold piece remained available or duplicated")
	press(b,KEY_S,true)
	check(b.pending and payload==request,"Save lost the pending sale")
	reply.call(false,{"error":{"message":"Try again."}},503)
	check(d.sales.has(bed.id) and d.costs==-refund and not b.pending,"Failed save lost the pending refund")
	press(b,KEY_Z,true)
	check(not d.dirty() and not d.sales and not d.costs and b.view.targets.has(bed.id),"Undo failed to cancel a sale")
	press(b,KEY_Y,true)
	check(d.sales.has(bed.id) and d.costs==-refund,"Redo changed the sale proceeds")
	press(b,KEY_Z,true)
	d.catalog.bed.rewardOnly=true
	point_at(b,centre,true)
	check(not d.sell(bed.id) and not b.marked_item and not b.erase_delta and b.issue.contains("Legendary"),"A protected piece could be sold")
	d.catalog.bed.rewardOnly=false
	var partition:=Vector2(7,1.5) # East wall of the cottage bedroom.
	point_at(b,partition,true)
	check(b.stroke.get("removed",[]).size()==1 and not b.erase_delta,"Removing a saved wall offered a refund")
	mouse(b,partition,true,true)
	mouse(b,partition,false)
	check(not d.costs and d.dirty(),"Saved wall removal charged money")
	press(b,KEY_Z,true)
	put(b,"nightstand",Vector2i(3,1))
	var target:=d.footprint(d.plan.objects.back()).get_center()
	var price:int=d.catalog.nightstand.priceCents
	b.select("solid","painted-plaster","")
	point_at(b,target,true)
	check(b.erase_delta==-price and b.erase_price()==Builder.UI.money(price)+" less due","Ctrl did not quote the pending purchase")
	mouse(b,target,true,true)
	release_ctrl(b)
	mouse(b,target,false)
	check(not d.dirty() and not d.costs and b.brush=="solid","Releasing Ctrl changed a pending removal into a wall edit")
	b.cancel()
	b.guest=true
	point_at(b,centre,true)
	check(not b.deleting and not b.marked_item and not b.brush,"A guest could target furniture or walls for deletion")
	press(b,KEY_DELETE)
	b.guest=false
	release_ctrl(b)
	check(not d.dirty(),"A guest removed a piece")

func walking(b:Builder) -> void:
	var view:=b.view
	var studio:=RestaurantView.new()
	studio.iso=view
	var saved:=view.motion
	var yaw:=view.yaw
	var pitch:=view.pitch
	# Drive both real camera handlers against the same collision grid.
	for camera in [view,studio]:
		var label:="Home" if camera==view else "Restaurant studio"
		for rate in [60,144]:
			var dt:=1./float(rate)
			var walk:=LocalWalk.new()
			var cells:=PackedInt32Array()
			cells.resize(16*16)
			walk.map={"width":16,"height":16,"speed":4.8,"cells":cells,"boxes":[]}
			walk.position=Vector2(8.5,11.5)
			camera.motion=walk
			camera.yaw=0.
			camera.pitch=-.4
			camera.look(Vector2.ZERO)
			var worst:=0.
			var mouse_error:=0.
			var turn:=Vector2(65.,8.)*dt
			Input.action_press("move_up")
			for frame in rate:
				var start:=view.lens.position
				camera.look(turn)
				mouse_error=maxf(mouse_error,start.distance_to(view.lens.position))
				camera.advance(dt)
				if frame>=3:
					worst=maxf(worst,absf(start.distance_to(view.lens.position)-2.4*dt))
			Input.action_release("move_up")
			check(worst<.00003 and mouse_error<.000001,"%s stutter at %d Hz"%[label,rate])
			check(is_equal_approx(view.lens.rotation.y,-.169) and is_equal_approx(view.lens.rotation.x,-.4208),"Mouse turn lost in "+label)
			var stopped:=walk.position
			for frame in 4:camera.advance(dt)
			check(walk.position==stopped and walk.camera_point()==stopped and walk.pending.is_empty(),"Release drift or queued local input in "+label)
			walk.position=Vector2(8.5,9.5)
			camera.yaw=0.
			camera.look(Vector2.ZERO)
			check(view.lens.position==Vector3(4.25,LocalWalk.EYE,4.75),"Teleport smoothed through a wall in "+label)
			Input.action_press("move_up")
			for frame in rate:camera.advance(dt)
			check(absf(walk.position.y-4.7)<.00002,"Lost collision steps at %d Hz in %s"%[rate,label])
			cells[3*16+8]=4
			var nearest:=INF
			for frame in rate/2:
				camera.advance(dt)
				nearest=minf(nearest,view.lens.position.z*2.)
			Input.action_release("move_up")
			check(nearest>=4.4 and walk.position.y>=4.4 and walk.position.y<4.49,"Walked through wall in "+label)
			print("%s at %d Hz, maximum step error %.6f mm"%[label,rate,worst*1000.])
	view.motion=saved
	view.yaw=yaw
	view.pitch=pitch
	view.eye_camera()

func home_shadows(b:Builder) -> void:
	var view:=b.view
	var saved:=Video.values.duplicate()
	var pos:=view.motion.position
	var pitch:=view.pitch
	Video.values.lighting=2
	Video.values.reflections=0
	view.outdoor_light({"localTime":"01:00"})
	view.pitch=-1.3
	var first:SpotLight3D=view.overhead.front()
	var last:=first
	# Additional circuit lights can follow the grid in any order.
	for light:SpotLight3D in view.overhead:
		if first.position.distance_squared_to(light.position)>first.position.distance_squared_to(last.position):last=light
	check(first.position.distance_to(last.position)>6.,"Expected opposite ends of a furnished cottage")
	for level in [1,2,3,0,2]:
		Video.values.shadows=level
		view.refresh_lighting()
		check(not view.hardware.effect and not view.shadow_owner,"Home shadows require RT or a fixed lamp")
		check(view.viewport_3d.positional_shadow_atlas_size==[0,1024,2048,2048][level],"Wrong home shadow atlas")
		for lamp:SpotLight3D in [first,last]:
			view.motion.position=Vector2(lamp.position.x,lamp.position.z)*2.
			view.eye_camera()
			for i in 42:view._update_shadows(false,null,.016)
			var lights:=view.overhead.filter(func(light):return light.shadow_enabled)
			check(lights.size()<=[0,2,4,14][level] and lights.has(lamp)==(level>0),"Nearby fixture missing or too many maps")
			check(lights.all(func(light):return light.visible and light.shadow_opacity==1.),"Home shadows faded in late")
		var toward:=view._pool(first)-view.lens.global_position
		check(not first.shadow_enabled,"Distant fixture at tier %s, distance %.2f, facing %.3f"%[level,toward.length(),-view.lens.global_basis.z.dot(toward.normalized())])
	var tile:Vector2i=last.get_meta("tile")
	view.toggle_lights(tile)
	check(not last.shadow_enabled,"Switched-off fixture retained a shadow map")
	view.toggle_lights(tile)
	check(last.shadow_enabled,"Switched-on fixture needs a camera movement")
	view.switch_lights(false,{})
	check(view.shadow_lights.is_empty(),"A dark house is still drawing shadow maps")
	view.outdoor_light({"localTime":"12:00"})
	view.motion.position=Vector2(view.weather.windows.front().position.x,view.weather.windows.front().position.z)*2.
	view.eye_camera()
	check(view.weather.windows.any(func(light):return light.shadow_enabled),"Window spill does not cast shadows")
	var entry:SpotLight3D=view.weather.windows.filter(func(spot):return not spot.has_meta("bays")).front()
	var old_pose:=view.lens.transform
	# Walk backwards from the front doorway while keeping the threshold
	# in frame. Previously a 5.5 m emitter cutoff dropped the stair shadow.
	for quality in [1,2,3]:
		Video.values.shadows=quality
		view.refresh_lighting()
		for step in 12:
			var origin:=entry.position-Vector3(entry.get_meta("outward"))*(4.5+.15*step)
			origin.y=LocalWalk.EYE
			view.lens.look_at_from_position(origin,view._pool(entry))
			for i in 42:view._update_shadows(false,null,.016)
			check(entry.shadow_enabled and entry.shadow_opacity>.98,"Door lost a visible shadow while backing away on tier %s"%quality)
		# Distance is measured to the lit surface, several metres inside
		# the doorway. Walk beyond the close-range band before turning.
		view.lens.position-=Vector3(entry.get_meta("outward"))*1.65
		view.lens.rotate_y(PI)
		view._update_shadows(false,null,.016)
		check(entry.shadow_enabled and entry.shadow_opacity>.90 and entry.shadow_opacity<1.,"Turning away snapped off the doorway shadow")
		for i in 22:view._update_shadows(false,null,.016)
		check(not entry.shadow_enabled,"A distant off-camera doorway kept its shadow")
	view.lens.transform=old_pose
	view.perspective(false)
	check(not view.shadow_lights and view.viewport_3d.positional_shadow_atlas_size==0 and view.sunlight.visible,"Cutaway retained indoor shadow maps")
	view.motion.position=pos
	view.pitch=pitch
	view.perspective(true)
	view.switch_lights(true,{})
	Video.values=saved
	view.outdoor_light({})
	view.refresh_lighting()

func lighting(b:Builder) -> void:
	# Exercise the same room and light buffers submitted to Vulkan, including
	# on stock Godot where no rendering device or ray queries are available.
	var view:=b.view
	var quality:=Video.values.duplicate()
	var env:=view.lens.environment
	Video.values.lighting=Video.RT_LEVELS.lighting
	view.refresh_lighting()
	check(not Video.rt_mask() and not view.hardware.effect and not view.lens.compositor,"Unsupported RT bypassed the capability check")
	check(view.canopy.visible and view.switches.visible and not view.sunlight.visible,"Cutaway lighting leaked into first person")
	var rays:=Rays.new()
	var before:=Time.get_ticks_usec()
	var room:=rays.build(view)
	var elapsed:=Time.get_ticks_usec()-before
	var points:PackedVector3Array=room.vertices
	var colors:PackedColorArray=room.colors
	check(points.size()==3*colors.size() and colors.size()>100,"Incomplete home ray geometry")
	var emitters:=0
	var bed:Dictionary=b.draft.plan.objects.filter(func(obj):return obj.definitionId=="bed").front()
	var centre:Vector3=view.targets[bed.id].get_center()
	var mattress:=false
	var floor_seen:=false
	for i in colors.size():
		# Imported appliances can have their own glowing surfaces.
		if colors[i].a==Rays.LAMP and points[i*3].y>view.WALL_HEIGHT-.05:emitters+=1
		if colors[i].a==Rays.FLOOR:floor_seen=true
		if not mattress:
			mattress=Geometry3D.segment_intersects_triangle(centre+Vector3.UP,centre-Vector3.UP*.3,
				points[3*i],points[3*i+1],points[3*i+2])!=null
	check(emitters==view.overhead.size()*2,"Expected %d fixture triangles, found %d"%[view.overhead.size()*2,emitters])
	check(mattress and floor_seen,"Missing furniture or finishes in home ray geometry")
	view.hold(bed)
	before=Time.get_ticks_usec()
	var moving:=rays.build(view)
	var warm:=Time.get_ticks_usec()-before
	check(moving.colors.size()<colors.size(),"Picked up bed left stale geometry in the ray pass")
	view.clear_ghost()
	check(rays.build(view)==room,"Returning the furniture changed its ray geometry")
	print("Home RT sampling took %.2f ms at entry, %.2f ms for a move (%d triangles, %d placed items)"%[elapsed*.001,warm*.001,colors.size(),view.targets.size()])
	var sampler:=view.hardware
	var ambient:=env.ambient_light_energy
	check(sampler.collect_lights(view) and not sampler.collect_lights(view),"Stationary room uploaded lights twice")
	check(sampler.lamps.size()==view.ray_lights.size()*RayPass.LIGHT_FLOATS,"Lamp buffer stride mismatch")
	var window:SpotLight3D=view.weather.windows.filter(func(spot):return spot.has_meta("bays")).front()
	var index:=view.ray_lights.find(window)*RayPass.LIGHT_FLOATS
	check(index>=0 and absf(sampler.lamps[index+9])<.95,"Window points straight down in the ray pass")
	var open:=window.light_energy
	check(view.weather.sunlight.r>.9,"A clear noon with exterior openings has no sun")
	var blind:=Node3D.new()
	blind.set_meta("bay",window.get_meta("bays").front())
	view.shades_changed({"bay":blind})
	check(window.light_energy<open and env.ambient_light_energy<ambient and sampler.collect_lights(view),"Lowered blind left daylight unchanged")
	var shutters:=rays.blinds(view.lowered)
	var at:Vector2i=blind.get_meta("bay")
	var center:=Vector3(at.x*.25,1.5,at.y*.25)
	var normal:=Vector3.BACK if at.x%2 else Vector3.RIGHT
	var panel:PackedVector3Array=shutters.vertices
	check(panel.size()==6 and (Geometry3D.segment_intersects_triangle(center-normal,center+normal,panel[0],panel[1],panel[2])!=null or
		Geometry3D.segment_intersects_triangle(center-normal,center+normal,panel[3],panel[4],panel[5])!=null),"The lowered blind left a hole for the sun")
	view.shades_changed({})
	blind.free()
	check(is_equal_approx(window.light_energy,open),"Blind did not restore the window")
	check(rays.blinds(view.lowered).vertices.is_empty(),"Raising the last blind left a stale blocker")
	view.outdoor_light({"localTime":"08:00","weather":{"cloud":1.}})
	check(view.weather.sunlight==Color.BLACK and window.light_energy>0.,"Clouds should preserve diffuse sky but hide the sun")
	view.outdoor_light({"localTime":"08:00"})
	var morning:=view.weather.sun
	check(morning.x>.5 and sampler.collect_lights(view),"Missing sunrise direction")
	view.outdoor_light({"localTime":"16:00"})
	check(view.weather.sun.x<-.5 and sampler.collect_lights(view) and not sampler.collect_lights(view),"Sun direction did not follow the sky")
	view.outdoor_light({"localTime":"01:00"})
	check(view.weather.sunlight==Color.BLACK,"Sunlight at night")
	check(view.ray_lights.size()==view.overhead.size() and env.ambient_light_energy<ambient,"Window spill after dark")
	var night:=env.ambient_light_energy
	var tile:Vector2i=view.overhead.front().get_meta("tile")
	var revision:=view.ray_layout
	check(not view.toggle_lights(tile),"Rocker failed to switch its lights off")
	for i in view.overhead.size():
		var lamp:=view.overhead[i]
		var other:Vector2i=lamp.get_meta("tile")
		var on:bool=view.switches.circuits[other]!=view.switches.circuits[tile]
		check(lamp.visible==on and view.ray_lights.has(lamp)==on,"Switch leaked across floor finishes")
		check((view.canopy.get_child(i+1).material_override==null)==on,"Diffuser and ceiling light disagree")
	check(sampler.collect_lights(view) and view.ray_layout==revision and env.ambient_light_energy<night,"Rocker rebuilt geometry or left stale lights")
	check(view.toggle_lights(tile) and is_equal_approx(env.ambient_light_energy,night),"Second switch failed to restore the circuit")
	view.switch_lights(false,{})
	check(not view.ceiling_on and view.ray_lights.is_empty() and env.ambient_light_energy>0. and env.ambient_light_energy<.02,"Missing night fill or an active ceiling light")
	check(is_zero_approx(view.renderer.strokes.get_shader_parameter("rim_gain")),"Silhouette glint is still active in a dark room")
	check(sampler.collect_lights(view) and sampler.lamps.is_empty(),"Darkened room retained a traced source")
	Video.values.lighting=0
	view.refresh_lighting()
	view.switch_lights(true,{})
	check(view.ray_lights.is_empty() and env.ambient_light_energy>night,"Low quality lacks ambient compensation")
	check(is_equal_approx(view.renderer.strokes.get_shader_parameter("rim_gain"),1.),"Restoring light left the silhouette pass dimmed")
	Video.values=quality
	view.outdoor_light({})
	view.refresh_lighting()

func check_switch_use() -> void:
	# The wood at the far ends is separated by a band of tile. Opposite
	# plates must still alternate the same lights, independently of tile.
	var data:=fixture("studio")
	var plan:Dictionary=data.home.layout
	for cell in plan.cells:cell.surfaceId="oak-plank" if int(cell.y) in [0,7] else "white-hex"
	plan.switches=[{"x":4,"y":0,"edge":"north"},{"x":4,"y":7,"edge":"south"},
		{"x":0,"y":5,"edge":"west"},{"x":9,"y":5,"edge":"east"}]
	var b:=Offline.new()
	root.add_child(b)
	b.setup(self,data,false)
	b.owner_id="resident"
	await process_frame
	var panels:=b.view.switches
	var lit:Mesh=panels.get_child(0).mesh
	for i in plan.switches.size():
		var wall:Dictionary=plan.switches[i]
		var tile:=Vector2i(wall.x,wall.y)
		var facing:=Vector2(Draft.SIDES[Draft.EDGES.find(wall.edge)])
		var centre:=Vector2(tile)+Vector2(.5,.5)-facing*2.5
		if wall.edge=="south":
			# The front door occupies 30 cm of the neighbouring half-metre wall.
			centre.x-=.3
			var plate:MeshInstance3D=panels.get_child(i)
			check(plate.position.x+plate.get_aabb().end.x<2.2,"Switch overlaps the front door trim")
		b.view.motion.position=centre
		b.view.yaw=-Vector2.UP.angle_to(facing)
		b.view.pitch=atan2(panels.HEIGHT-LocalWalk.EYE,1.5)
		b.view.eye_camera()
		b.aim()
		var ray:Vector3=-b.view.lens.basis.z
		var eye:=b.view.lens.position
		check(b.interactions.current.get("tile")==tile and b.action_hint.ends_with("off" if i%2==0 else "on"),"Wrong switch prompt on "+wall.edge)
		check(not panels.hit(eye,ray,.8) and not panels.hit(eye+ray*2.,-ray,1.),"A switch could be hit from behind or through an obstacle")
		if i%2==0:press(b,KEY_F)
		else:b.click(true)
		for j in plan.switches.size():
			var match_on:bool=i%2==1 or (i<2)!=(j<2)
			var other:Dictionary=plan.switches[j]
			check(panels.is_on(Vector2i(other.x,other.y))==match_on and (panels.get_child(j).mesh==lit)==match_on,"A paired switch or its rocker failed to follow its floor finish")
	b.view.switch_lights(false,{})
	check(panels.get_children().all(func(p):return p.mesh!=lit),"The ceiling toggle missed a wall plate")
	b.view.switch_lights(true,{})
	check(panels.get_children().all(func(p):return p.mesh==lit),"Ceiling toggle left rockers in the off position")
	b.view.motion.position=Vector2(6.6,7.)
	var toward_plate:=Vector2(4.4,7.84)-b.view.motion.position
	b.view.yaw=-Vector2.UP.angle_to(toward_plate)
	b.view.pitch=atan2(panels.HEIGHT-LocalWalk.EYE,toward_plate.length()*.5)
	b.view.eye_camera()
	b.aim()
	check(b.view.aiming_at_exit() and b.interactions.current.get("kind")=="switch","An angled switch click would exit through the nearby door")
	b.click(true)
	check(not b.to_street and not panels.is_on(Vector2i(4,7)),"The door took priority over its light switch")
	b.free()

func check_brushes(b:Builder) -> void:
	var d:=b.draft
	var start:=Vector2(4.,3.)
	for direction in [Vector2.DOWN,Vector2.RIGHT,Vector2.UP,Vector2.LEFT]:
		var finish:Vector2=start+direction*2.
		var stroke:=d.wall_stroke(start+Vector2(.05,.02),finish,"solid","painted-plaster")
		check(not stroke.issue and stroke.a==start.min(finish) and stroke.b==start.max(finish),"Wrong junction drag "+str(direction))
	var prior:=d.plan.duplicate(true)
	var cost:=d.costs
	b.select("solid","painted-plaster","")
	for i in 4:
		point_at(b,start+Vector2(.46,-.39))
		check(b.stroke=={"vertex":start},"Wall hover did not snap to a single intersection at camera angle %d"%i)
		b.camera(KEY_Q)
	mouse(b,start,true)
	point_at(b,start+Vector2(.03,.02))
	check(b.stroke=={"vertex":start},"Pressing the mouse previewed a panel before dragging")
	mouse(b,start,false)
	check(d.plan==prior and d.costs==cost,"A click without a drag built a stray wall")
	mouse(b,start,true)
	point_at(b,start+Vector2.RIGHT*2.)
	check(b.stroke.a==start and b.stroke.b==start+Vector2.RIGHT*2.,"Wall drag skipped its starting intersection")
	press(b,KEY_ESCAPE)
	mouse(b,start+Vector2.RIGHT*2.,false)
	check(d.plan==prior and b.anchor==Vector2.INF,"Escape committed a wall drag")
	b.select("solid","painted-plaster","")
	mouse(b,start,true)
	mouse(b,start+Vector2.DOWN*2.,false)
	check(d.plan.walls.size()==prior.walls.size()+2,"Vertical wall has a missing or extra end segment")
	mouse(b,start,true,true)
	point_at(b,start+Vector2.DOWN*2.,true)
	check(b.stroke.get("removed",[]).size()==2 and b.erase_delta==cost-d.costs and b.erase_delta<0,"Ctrl did not highlight and credit both panels")
	mouse(b,start+Vector2.DOWN*2.,false)
	check(d.plan==prior and b.tool=="solid" and b.brush=="solid" and d.costs==cost,"Ctrl eraser lost the brush, price or endpoint on release")
	mouse(b,Vector2(3.5,0),true,true)
	check(not b.issue and b.stroke.removed.size()==1 and b.erase_delta==0,"Custom exterior cannot be removed or grants a refund")
	mouse(b,Vector2(3.5,0),false)
	check(d.plan.walls.size()==prior.walls.size()-1 and b.view.open_site,"Opening a perimeter did not lift the roof")
	press(b,KEY_Z,true)
	check(d.plan==prior and not b.view.open_site,"Undo failed to close the exterior")
	b.select("solid","painted-plaster","")
	mouse(b,Vector2(4.,7.),true,true)
	b._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	mouse(b,Vector2(6.,7.),false)
	check(d.plan==prior and b.brush=="solid","Focus loss committed an erase stroke")
	b.select("floor","white-hex","")
	mouse(b,start,true,false,true)
	mouse(b,Vector2(5.,9.),false)
	check(d.plan==prior,"Releasing a room fill across a door painted another room")
	mouse(b,start,true,false,true)
	var quote:=d.preview_bill(b.tool,b.option,b.stroke)
	check(b.stroke.get("members",{}).size()==154,"Room fill passed through the door")
	mouse(b,start,false)
	check(d.costs==quote and d.plan.cells.filter(func(c):return c.surfaceId=="white-hex" and not c.has("unfinished")).size()==154,"Room quote and finished tiles disagree")
	check_ground_cover(b,7)
	press(b,KEY_Z,true)
	check(d.plan==prior and d.costs==cost,"Undo lost the unfinished surface")
	b.select("solid","oak-panel","")
	mouse(b,start,true,false,true)
	quote=d.preview_bill(b.tool,b.option,b.stroke)
	mouse(b,start,false)
	check(d.costs==quote and d.costs!=cost,"Room wall quote incorrect")
	for i in d.plan.walls.size():
		var old:Dictionary=prior.walls[i]
		var wall:Dictionary=d.plan.walls[i]
		if old.y<7 and old.openingType=="solid":check(wall.wallStyleId=="oak-panel","Room skipped a solid panel")
		else:check(wall==old,"Painting a room changed a door, window or unrelated wall")
	check(d.plan.switches==prior.switches,"Painting changed the switches")
	press(b,KEY_Z,true)
	check(d.plan==prior and d.costs==cost,"Room paint was not one history entry")

func check_switch_builder(b:Builder) -> void:
	var d:=b.draft
	var initial:Array=d.plan.switches.duplicate()
	var baseline:=d.costs
	var edge:=Vector2(4.5,7)
	b.catalog.categories.Switches.pressed.emit()
	check(b.tool=="switch" and not b.view.eye_view and b.catalog.cards.has("switch"),"Switch tool did not open")
	for invalid:Vector2 in [Vector2(8.5,7),Vector2(5.5,0),Vector2(3.,3.)]:
		mouse(b,invalid,true)
		check(not b.issue.is_empty(),"Switch preview accepted a door, window or empty tile")
		mouse(b,invalid,false)
	mouse(b,edge,true)
	mouse(b,edge+Vector2.RIGHT,false)
	check(d.plan.switches==initial,"Dragging placed a stray switch")
	mouse(b,edge,true)
	mouse(b,edge,false)
	check(d.costs==baseline and d.plan.switches.size()==initial.size()+1,"Switch placement changed charges or missed the wall")
	check(d.payload().layout.switches==d.plan.switches and b.view.switches.placements==d.plan.switches,"Saved switches and plates disagree")
	check(b.stroke.removing and b.stroke.wall.edge=="south" and b.stroke.wall.y==6,"Switch did not snap to the partition's canonical tile")
	await process_frame
	for row in b.catalog.grid.get_children():
		if row is Label:check(row.get_line_count()==row.get_visible_line_count(),"Switch instructions were clipped")
	await shot("switches")
	mouse(b,edge,true)
	mouse(b,edge,false)
	check(d.plan.switches==initial,"Clicking the switch a second time did not remove it")
	press(b,KEY_Z,true)
	check(d.plan.switches.size()==initial.size()+1,"Undo did not restore the switch")
	b.catalog.categories.Walls.pressed.emit()
	b.catalog.cards.erase.pressed.emit()
	mouse(b,edge,true)
	mouse(b,edge,false)
	check(d.plan.switches==initial and b.view.switches.placements==initial,"Switch remained in midair after erasing its wall")
	press(b,KEY_Z,true)
	check(d.plan.switches.size()==initial.size()+1,"Undoing demolition left the switch missing")
	press(b,KEY_Z,true)
	check(d.plan.switches==initial and d.costs==baseline,"Switch tool left a charge or an unexpected wall change")

func check_ground_cover(b:Builder,min_y:int) -> void:
	var cover:MultiMeshInstance3D=b.view.dressing.get_node_or_null("GroundCover")
	check(is_instance_valid(cover),"Unfinished ground is missing its scrub")
	if not cover:return
	check(cover.multimesh.instance_count>0 and cover.multimesh.instance_count%3==0,"Incomplete shrub clusters")
	# The dummy renderer returns identity for every MultiMesh transform.
	var colors:=PackedColorArray()
	var positions:=b.view.ground_cover(colors)
	check(positions.size()==cover.multimesh.instance_count and colors.size()==positions.size(),"Lost a ground cover instance or tint")
	for i in positions.size():
		var at:=positions[i].origin
		if DisplayServer.get_name()!="headless":check(at.is_equal_approx(cover.multimesh.get_instance_transform(i).origin),"Shrub upload mismatch")
		var tile:=Vector2i(floori(at.x*2.),floori(at.z*2.))
		check(tile.y>=min_y and tile!=b.draft.entry and not b.draft.stairwell.has_point(tile),"Shrub on finished floor, stairs or threshold")

func has_slab(b:Builder,point:Vector2) -> bool:
	var vertices:=b.view.floor_base().get_faces()
	var p:=Vector3(point.x-b.view.map_size.x,0,point.y-b.view.map_size.y)*.5
	for i in range(0,vertices.size(),3):
		if Geometry3D.segment_intersects_triangle(p+Vector3.UP,p+Vector3.DOWN,vertices[i],vertices[i+1],vertices[i+2])!=null:return true
	return false

func move_stairs(b:Builder) -> void:
	var d:=b.draft
	var original:=d.stairwell
	var at:=Vector2i(3,3)
	var destination:=Vector2(at)+Vector2.ONE
	var initial:=Rect2(d.steps).get_center()
	b.catalog.switch("Build")
	check(b.catalog.cards.has("stairs"),"A two-floor owner has no stair control")
	b.catalog.cards.stairs.pressed.emit()
	point_at(b,Vector2(0,0))
	check(b.issue!="" and b.view.spiral.material_overlay==b.view.red,"Out-of-bounds stairs were not blocked")
	point_at(b,destination)
	check(not b.issue and b.view.spiral.material_overlay==b.view.green and d.stairwell==original,"Stair preview changed the saved geometry")
	press(b,KEY_ESCAPE)
	check(not d.dirty() and b.view.spiral.material_overlay==null and b.view.spiral.position==Vector3(initial.x,0,initial.y)*.5,"Cancelling left a moved staircase")
	mouse(b,initial,true)
	check(b.stair_grab,"Clicking the spiral did not pick up the stairs")
	mouse(b,destination,false)
	check(d.steps.position==at and d.landing==at+Vector2i(0,2) and d.costs==0,"Dragging the staircase did not move the landing")
	var payload_after:Dictionary=d.payload().layout
	check(payload_after.stairs.x==at.x and not payload_after.upperFloors[0].has("stairs"),"Two floors must share one saved stair descriptor")
	for index in [1,0]:
		b.change_level(index)
		var collision:=d.collision()
		check(b.view.stair_target.position==Vector3(at.x,0,at.y)*.5 and is_equal_approx(collision.boxes[0][0],at.x-.33),"Stair collision or hit volume did not move on floor "+str(index))
		for lamp in b.view.overhead:check(not d.steps.has_point(lamp.get_meta("tile")),"A ceiling light was inside the stair opening")
		check(d.all_access_issue()=="" and b.view.motion.position==Vector2(d.landing)+Vector2(.5,.5),"New landing is inaccessible on floor "+str(index))
	b.change_level(1)
	check(has_slab(b,initial) and not has_slab(b,destination),"The upstairs floor was not cut at the moved spiral")
	b.catalog.cards.stairs.pressed.emit()
	mouse(b,Vector2(6,5),true)
	mouse(b,Vector2(6,5),false)
	check(d.steps.position==Vector2i(5,4) and d.level==1,"Could not reposition the stairs from upstairs")
	check(has_slab(b,destination) and not has_slab(b,Vector2(6,5)),"The old opening stayed in the upstairs slab after a second move")
	press(b,KEY_Z,true)
	check(d.steps.position==at and d.level==1,"Undo lost the shared stairs upstairs")
	press(b,KEY_Z,true)
	check(d.stairwell==original and d.level==0 and not d.dirty(),"Undo did not restore the original stair placement")
	press(b,KEY_Y,true)
	check(d.steps.position==at and b.view.stair_target.position.x==at.x*.5,"Redo left stale stairs in the same room")
	press(b,KEY_Z,true)
	b.change_level(1)
	var lamp:=d.candidate("floor-lamp")
	lamp.x=at.x
	lamp.y=at.y+2
	d.move(lamp)
	b.change_level(0)
	check(d.stair_issue(at).begins_with("Floor 2") and not d.move_stairs(at),"A hidden-floor furnishing did not block the landing")
	press(b,KEY_Z,true)
	b.change_level(0)
	var newer:=d.state.duplicate(true)
	newer.home.layout=payload_after
	newer.version+=1
	var prior:=d.state.duplicate(true)
	prior.version=newer.version+1
	b.receive_layout(newer)
	check(d.steps.position==at and b.view.stair_target.position.x==at.x*.5,"Live room update did not move the staircase")
	b.receive_layout(prior)
	check(d.stairwell==original and not d.dirty(),"Synced stairs did not return to the original placement")

func walk_flight(b:Builder,up:bool,check_interruptions:=false) -> void:
	var view:=b.view
	var plan:=b.draft
	var start:=plan.level
	var origin:=Vector2(plan.landing)+Vector2(1.5 if up else .5,.5)
	view.motion.position=origin
	view.motion.snap()
	view.yaw=0.
	view.eye_camera()
	var dt:=1./60. if check_interruptions else 1./20.
	if check_interruptions:
		for i in 60:view.advance(dt,Vector2.UP)
		check(view.stairs.walking(),"Holding forward did not put feet on the stairs")
		check(view._landing_index!=plan.level and is_instance_valid(view._landing) and view._landing.has_node("FloorTiles"),"Missing the other landing at the slab crossing")
		var paused:=view.lens.position
		var paused_yaw:=view.yaw
		view.advance(.1,Vector2.ZERO)
		b.click(true)
		press(b,KEY_PAGEUP)
		check(view.lens.position==paused and view.yaw==paused_yaw,"Stopping or clicking moved the player on the stairs")
		for i in 62:
			view.advance(dt,Vector2.DOWN)
			if not view.stairs.walking():break
		check(plan.level==start and not view.stairs.walking() and view.motion.position.distance_to(origin)<.21,"Turning back did not return to the original landing")
	var initial:=view.lens.position.y+plan.level*view.WALL_HEIGHT
	var previous:=initial
	var smooth:=true
	var observers:=true
	var walking:=false
	for i in ceili(4./dt):
		if view.advance(dt,Vector2.UP):smooth=false
		var eye:=view.lens.position.y+plan.level*view.WALL_HEIGHT
		if absf(eye-previous)>dt*2.1 or (eye-previous)*(1. if up else -1.)<-.0001:smooth=false
		previous=eye
		if view.stairs.walking():
			walking=true
			var here:=view.stairs.visitor(view.motion.position,plan.steps,plan.level,plan.floors.size(),view.WALL_HEIGHT)
			var other_eye:=here.x*view.WALL_HEIGHT+here.y+LocalWalk.EYE
			if absf(eye-other_eye)>.08:observers=false
		elif walking:break
	check(observers,"Remote stair height diverged from the local route")
	check(walking and smooth and is_equal_approx(absf(previous-initial),view.WALL_HEIGHT),"One flight must rise smoothly by exactly one storey")
	check(not view.stairs.walking() and view.motion.allowed(view.motion.position) and absf(cos(view.yaw)+1.)<.001,"Did not step off onto solid ground facing the room")

func stairs(b:Builder) -> void:
	var d:=b.draft
	check(d.floors.size()==2 and d.stairwell.has_area(),"Plot is missing its upper floor")
	if d.floors.size()!=2:return
	check_ground_cover(b,0)
	var paint:Dictionary=b.view.finishes._paint
	check(paint.has("site-earth") and paint.has("site-plaster"),"A raw plot looks finished")
	check(not JSON.stringify(d.payload()).contains("site-"),"Visual surface IDs entered a purchase")
	check(not b.building and b.looking and b.view.eye_view,"Entered a home in edit mode")
	var at:=Vector2(d.landing)+Vector2(1.,1.9)
	b.view.motion.position=at
	b.view.yaw=0.
	b.view.pitch=-.1
	b.view.eye_camera()
	b.aim()
	check(b.action_hint=="","Walking upstairs should not need a prompt")
	var lid:MeshInstance3D=b.view.canopy.get_child(0)
	var vertices:=lid.mesh.get_faces()
	var clear:=true
	var solid:=false
	for tile:Vector2i in [d.steps.get_center(),d.landing]:
		var p:=Vector3(tile.x+.5,0,tile.y+.5)*.5
		for i in range(0,vertices.size(),3):
			if Geometry3D.segment_intersects_triangle(p,p+Vector3.UP*4.,vertices[i],vertices[i+1],vertices[i+2])!=null:
				if tile==d.landing:solid=true
				else:clear=false
	check(clear and solid,"The stair opening must pass through the ceiling without cutting away the landing")
	check(b.view.wall_top()<b.view.WALL_HEIGHT-.02,"Lower walls must end inside the slab")
	for section in b.view.walls:
		var panel:Node3D=section[0]
		if panel.has_meta("cut_height"):
			check(is_equal_approx(panel.scale.y,float(panel.get_meta("cut_height"))*b.view.wall_top()/.98),"Reopening first person raised a wall through the tiles")
	var side:=Vector2(d.steps.get_center())+Vector2(1.5,0)
	b.view.motion.position=side
	for i in 12:b.view.advance(1./60.,Vector2.LEFT)
	check(not b.view.stairs.walking() and b.view.motion.position.x>=side.x-.18,"Walking into the side of a spiral bypassed its landing")
	b.view.motion.position=at
	b.view.eye_camera()
	await shot("stairs")
	if DisplayServer.get_name()=="headless":b.view.switch_lights(false,{})
	b.click(true)
	check(d.level==0,"A click still teleported upstairs")
	walk_flight(b,true,true)
	check(d.level==1 and b.view.motion.position==Vector2(d.landing)+Vector2(.5,.5),"Did not arrive upstairs")
	check(paint.has("site-slab") and not b.view.dressing.has_node("GroundCover"),"Ground cover or soil leaked upstairs")
	check(b.view.ceiling_on,"A downstairs switch extinguished the upper storey")
	var below:Node3D=b.view.landing_view(0)
	check(below.position.y+b.view.wall_top(below)<-.02,"Previous landing caps meet upstairs flooring")
	below.free()
	check(not b.view.aiming_at_exit(),"There is a street exit upstairs")
	b.view.motion.position=at
	b.view.yaw=0.
	b.view.pitch=-.62
	b.view.eye_camera()
	b.aim()
	check(b.action_hint=="","Walking downstairs should not need a prompt")
	await shot("landing")
	press(b,KEY_E)
	check(d.level==1,"Interact still teleported downstairs")
	walk_flight(b,false,true)
	check(d.level==0 and not d.dirty(),"Descending changed the saved home")
	check_ground_cover(b,0)
	if DisplayServer.get_name()=="headless":
		check(not b.view.ceiling_on,"Changing floors reset the lower storey’s switches")
		b.view.switch_lights(true,{})
	press(b,KEY_B)
	press(b,KEY_V)
	check(b.building and not b.view.eye_view and b.floor_buttons[0].visible,"Missing floors in build mode")
	for index in d.floors.size():
		b.floor_buttons[index].pressed.emit()
		var chair:=d.candidate("chair")
		chair.x=d.landing.x
		chair.y=d.landing.y
		check(d.placement_issue(chair)!="","Blocked stair landing")
		var start:=Vector2(d.steps.position)+Vector2(.5,1)
		check(d.wall_stroke(start,start,"solid","painted-plaster").issue!="","Wall crossed the staircase")
		chair.x=0
		chair.y=0
		check(d.placement_issue(chair).contains("Finish"),"Furniture placed without paying for the lot floor")
		var area:=Rect2i(0,0,4,1)
		var quote:=d.preview_bill("floor","oak-plank",{"area":area})
		d.repaint(area,"oak-plank")
		check(d.costs==quote,"Area quote changed on placement")
		put(b,"chair",Vector2i(0,0))
	var cost:=int(d.catalog.chair.priceCents)
	var framing:=int(d.rates.framingCents+d.rates.floors["oak-plank"])*8
	check(d.placed==2 and d.costs==cost*2+framing and b.catalog.counts.chair==2,"Furniture costs and bonuses are split by floor")
	press(b,KEY_Z,true)
	check(d.level==1 and d.placed==1 and d.plan.objects.is_empty(),"Undo failed upstairs")
	press(b,KEY_Y,true)
	press(b,KEY_PAGEDOWN)
	check(d.level==0 and d.placed==2 and d.dirty(),"Lost changes after returning downstairs")
	b.pick(d.plan.objects[0])
	press(b,KEY_PAGEUP)
	mouse(b,Vector2(3.5,.5),true)
	mouse(b,Vector2(3.5,.5),false)
	var save:=d.payload()
	check(d.placed==2 and save.layout.objects.is_empty() and save.layout.upperFloors[0].objects.size()==2,"Furniture duplicated during floor change")
	check(save.expectedCents==-cost*2-framing,"Moving between floors changed the charge")
	await shot("upstairs")
	press(b,KEY_Z,true)
	check(d.placed==2 and d.plan.objects.size()==1 and d.floors[0].objects.size()==1,"Undo did not return furniture to its original floor")
	# An enclosed room on a hidden floor must still prevent saving.
	press(b,KEY_PAGEDOWN)
	var wall:=d.wall_stroke(Vector2(.5,7),Vector2(21.5,7),"solid","painted-plaster")
	d.commit("walls",wall.rows)
	press(b,KEY_PAGEUP)
	check(b.access.begins_with("Floor 1") and b.nav.save.disabled,"Hidden floor validation was skipped")

func half_tiles(b:Builder) -> void:
	var d:=b.draft
	b.select("piece","counter","")
	mouse(b,Vector2(2.01,1.49),true)
	mouse(b,Vector2(2.01,1.49),false)
	check(d.placed==1 and d.plan.objects[0].x==1. and d.plan.objects[0].y==1.,"Overhead rounding failed")
	b.select("piece","counter-sink","")
	press(b,KEY_R)
	check(b.piece.rotation==0,"R still rotates home furniture")
	b.controls.left.pressed.emit()
	check(b.piece.rotation==270,"Left rotation button did not turn a piece")
	b.controls.right.pressed.emit()
	b.controls.right.pressed.emit()
	mouse(b,Vector2(4.02,1.48),true)
	mouse(b,Vector2(4.02,1.48),false)
	check(d.placed==2 and d.plan.objects[1].x==3.5 and d.plan.objects[1].y==.5 and d.plan.objects[1].rotation==90,"Half tile rotation failed")
	var collision:=d.collision()
	check(is_equal_approx(collision.boxes[1][0],3.17),"Movement rounded a half tile")
	check(d.placement_issue({"x":3.,"y":2.,"id":"new-bad","rotation":0,"definitionId":"chair"})!="","Half tile overlap accepted")
	var carpet:=d.candidate("rug")
	carpet.x=.5
	carpet.y=.5
	check(not d.placement_issue(carpet),"Carpet should go under furniture")
	d.move(carpet)
	check(d.collision().boxes==collision.boxes,"Carpet blocked movement")
	var saved:=fixture("studio")
	saved.home.layout=JSON.parse_string(JSON.stringify(d.payload().layout))
	for obj in saved.home.layout.objects:obj.id=obj.id.replace("new-","owned-")
	d.setup(saved)
	b.refresh()
	check(d.costs==0 and d.plan.objects[1].x==3.5 and d.plan.objects[1].y==.5,"Reload rounded the footprint")
	b.switch_view(true)
	b.select("piece","counter","")
	b.view.motion.position=Vector2(5.5,7.5)
	b.view.pitch=-1.
	b.view.yaw=0.
	b.view.eye_camera()
	b.aim()
	check(not b.issue and b.piece.x==4.5,"First person failed to retain half grid")
	b.click(true)
	check(d.placed==4 and d.plan.objects[3].x==4.5,"First person click moved the ghost")

func check_flat() -> void:
	var b:=Offline.new()
	root.add_child(b)
	var flat:=fixture("furnished")
	flat.home.apartmentFloor=2
	flat.home.apartmentStories=4
	b.setup(self,flat,true)
	await process_frame
	b.catalog.switch("Build")
	check(b.catalog.cards.has("door"),"An apartment owner can build interior walls and doors")
	check(not b.catalog.tabs.has("Garden") and not b.nav.has("overhead"),"Shared apartment grounds stay outside the flat editor")
	for tool in ["expand","garage","add_level"]:
		check(not b.catalog.cards.has(tool),"Apartment catalog must hide "+tool)
	check(not b.draft.can_add_level() and b.draft.add_level()!="","No stairs into a neighbour's home")
	check("landing" in b.draft.wall_stroke(Vector2(0,1.5),Vector2(0,1.5),"door","oak-panel").issue,"Keep side doors off the upper flat")
	b.free()
	await process_frame

func check_flights() -> void:
	var tower:=fixture("tower")
	var full:Dictionary=tower.home.layout
	var packed:=fixture("tower-packed")
	check(packed.has("finishRuns") and packed.upperFloors.size()==19,"Expected a packed 20-floor plan from the server")
	tower.home.layout=packed
	check(Api.unpack_home({"data":tower}),"A packed home visit failed to decode")
	check(packed==full,"Packed and original tower tiles differ")
	check(is_same(packed.upperFloors[1].cells,packed.upperFloors[18].cells),"Identical slabs were expanded repeatedly")
	var partial:=fixture("tower-packed")
	partial={"upperFloors":partial.upperFloors}
	check(Api.unpack_home({"home":{"layout":partial}}) and partial.upperFloors==full.upperFloors and not partial.has("cells"),"Reused ground floor should decode only the upper levels")
	check(Api.unpack_home({"home":null}) and Api.unpack_home(tower),"No-home and legacy packets must pass through")
	check(not Api.unpack_home({"home":{"layout":{"width":1,"height":1,"finishRuns":[[2,"oak-plank"]]}}}),"Bad run overflowed the floor grid")

	var plan:=Draft.new()
	var start:=Time.get_ticks_usec()
	plan.setup(fixture("country-block"))
	for i in 19:
		check(not plan.add_level() and not plan.all_access_issue(),"Could not extend large rural site at floor %d"%(i+2))
	var room_bytes:=JSON.stringify(plan.payload(true).layout.upperFloors).length()
	check(room_bytes<100 and plan.level==19,"Untouched upper slabs should travel as empty records")
	print("19 flights on the largest lot in %.1f ms, %d extra JSON bytes"%[(Time.get_ticks_usec()-start)*.001,room_bytes])
	plan.repaint(Rect2i(55,43,1,1),"oak-plank")
	check(plan.payload(true).layout.upperFloors.back().cells.back().surfaceId=="oak-plank" and plan.floors[18].cells.back().unfinished,"Editing the top slab leaked through the floor below")
	check(plan.check_stairs(Rect2i(27,41,2,3)).contains("entrance"),"Moving stairs could block the ground-floor entrance")
	plan.setup(fixture("loft"))
	check(not plan.can_add_level() and plan.add_level()!="" and not plan.dirty(),"Rental should not accept a new floor")
	plan.setup(fixture("studio"))
	check(not plan.add_level() and plan.level==1 and plan.floors[1].buildSite and not plan.all_access_issue(),"A furnished-ready home must also accept its first flight")
	plan.setup(fixture("townhouse"))
	plan.select_level(1)
	var chair:=plan.candidate("chair")
	chair.x=0
	chair.y=0
	plan.move(chair)
	check(plan.payload(true).layout.upperFloors[0]=={"objects":[chair]},"A furniture-only save resent the upper shell")

	var b:=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("townhouse"),true)
	await process_frame
	var d:=b.draft
	var first:=d.stairwell
	b.catalog.switch("Build")
	for target in range(3,21):
		check(b.catalog.cards.has("add_level") and b.catalog.cards.add_level.get_meta("target_floor")==target,"Missing flight to floor %d"%target)
		if not b.catalog.cards.has("add_level"):break
		b.catalog.cards.add_level.pressed.emit()
		check(d.floors.size()==target and d.level==target-1 and d.stairwell==first,"A flight must unlock exactly one aligned floor")
		check(d.costs==(target-2)*25000 and not b.access,"Existing staircase recharged or exit obstructed")
	check(not d.can_add_level() and not b.catalog.cards.has("add_level") and d.add_level()!="","Could exceed 20 floors")
	check(b.floor_buttons[1].disabled and not b.floor_buttons[0].disabled and b.controls.floor.text=="20 / 20","Floor counter or limits missing")
	press(b,KEY_Z,true)
	check(d.level==18 and d.floors.size()==19 and d.costs==17*25000,"Undo did not remove the last flight and cost")
	press(b,KEY_Y,true)
	b.floor_buttons[0].pressed.emit()
	check(d.level==18 and b.view.through_stairs,"Upper floor should become a through landing")
	b.floor_buttons[1].pressed.emit()
	check(d.level==19 and not b.view.through_stairs,"Top floor should end in a guard")
	press(b,KEY_G)
	var yard:=b.garden.view
	check(b.editing_yard and b.controls.floor.visible and b.view.visible and yard.model.visible,"Floor navigation and yard remain visible together")
	press(b,KEY_PAGEDOWN)
	check(d.level==18 and b.editing_yard and b.view.through_stairs,"Garden tools do not interrupt floor changes")
	press(b,KEY_PAGEUP)
	b.garden.tabs.Building.pressed.emit()
	check(yard.model.address.snapshot.levels.size()==20 and yard.model.address.snapshot.levels[19].gaps,"Roof preview includes all pending floors and open walls")
	b.nav.overhead.pressed.emit()
	check(yard.lens.position.y>20.*Builder.Garden.Art.Facade.STOREY and yard.location(yard.pixel(1.5,2.5))==Vector2i(1,2),"Overhead view clears the tower roof and retains tile alignment")
	press(b,KEY_G)
	check(d.level==19 and b.controls.floor.visible and not d.yard_dirty(),"Return to the selected storey without an outdoor charge")
	b.save()
	check(b.pending and payload.expectedCents==-18*25000 and payload.layout.upperFloors.size()==19 and payload.layout.upperFloors.all(func(row):return row=={}),"Save sent incorrect total or resent unchanged levels")
	if not b.pending:
		b.free()
		return
	reply.call(true,tower,200)
	check(not d.dirty() and d.level==19 and b.view.eye_view and not d.costs,"Reload lost the active floor or recharged the stairs")
	check(b.nav.room.text.contains("1440.0"),"House size did not follow a newly saved tower")
	var at:=Vector2(d.landing)+Vector2(1.,1.9)
	b.view.motion.position=at
	b.view.yaw=0.
	b.view.pitch=-.62
	b.view.eye_camera()
	b.aim()
	for target in range(18,-1,-1):
		walk_flight(b,false)
		check(d.level==target and not b.view.aiming_at_exit(),"Could not descend to floor %d"%(target+1))
		if d.level!=target:break
	check(not d.level and b.view.exits.size()>0,"Descending did not return to the front door floor")
	b.view.motion.position=at
	b.view.yaw=0.
	b.view.pitch=-.1
	b.view.eye_camera()
	b.aim()
	for target in range(1,20):
		walk_flight(b,true)
		check(d.level==target and b.view.exits.is_empty(),"Could not climb to floor %d"%(target+1))
		if d.level!=target:break
		if target<19:
			check(b.view.spiral.mesh.get_aabb().size.y>=2.*b.view.WALL_HEIGHT and b.view.canopy.visible,"Intermediate landing missing a flight or the slab overhead")
	check(not d.dirty() and not b.view.canopy.visible,"Top slab should remain open to the sky")
	b.free()

func run() -> void:
	if not FileAccess.file_exists(fixture_path("furnished")) or not FileAccess.file_exists(fixture_path("tower")):
		push_error("Run node tools/three/home-fixtures.mjs before checking the builder.")
		quit(1)
		return
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	await room_input()
	await check_switch_use()
	await check_flat()
	await check_flights()
	await full_block(true)
	await full_block(false)
	await outside_from_room()
	var b:=Offline.new()
	root.add_child(b)
	var original:=fixture("furnished")
	b.setup(self,original,true)
	await process_frame
	check(b.view.targets.size()==2 and b.catalog.cards.size()==original.furniture.size() and not b.draft.dirty(),"Missing placed or catalog models")
	var groups:={}
	var last:=""
	for sku in b.catalog.cards:
		var def:Dictionary=b.draft.catalog[sku]
		var item_type:String=def.department+"/"+def.category
		check(item_type==last or not groups.has(item_type),"Separated furniture variants "+item_type)
		groups[item_type]=true
		last=item_type
	check(groups.has("Living/tv"),"No television group")
	b.catalog.browse_by(b.catalog.departments.find("Carpets"))
	check(b.catalog.cards.size()==original.furniture.filter(func(f):return f.carpet).size() and b.catalog.cards.has("rug"),"Carpet category mixed with other departments")
	b.catalog.browse_by(-b.catalog.department)
	b.catalog.switch("Sets")
	check(b.catalog.collections.size()==8,"Missing matching sets")
	for slug in b.catalog.collections:
		for id in b.catalog.cards:
			var piece:Dictionary=b.draft.catalog[id]
			check(piece.collection==slug and (not piece.auctionOnly or b.catalog.cards[id].disabled),"Wrong set or auction purchase enabled")
		b.catalog.browse_by(1)
	b.catalog.switch("Furniture")
	check(not b.view.targets.is_empty() and not b.access,"Valid cottage failed room access")
	check_remove(b)
	drag_bed(b)
	put(b,"wardrobe",Vector2i(4,0))
	put(b,"nightstand",Vector2i(3,1))
	put(b,"desk",Vector2i(3,2))
	put(b,"chair",Vector2i(4,4),180)
	put(b,"fridge",Vector2i(14,0))
	put(b,"sink",Vector2i(12,0))
	put(b,"range",Vector2i(9,0))
	put(b,"table-two",Vector2i(10,3))
	put(b,"bookcase",Vector2i(14,6))
	put(b,"floor-lamp",Vector2i(15,8))
	put(b,"coffee-table",Vector2i(12,10),90)
	put(b,"armchair",Vector2i(11,7))
	put(b,"plants",Vector2i(12,13))
	put(b,"tv",Vector2i(10,9),270)
	put(b,"dresser",Vector2i(0,6))
	check(original.home.layout.objects.size()==2 and b.draft.plan.objects.size()==17,"Editing mutated the saved layout")
	await shot("furniture")
	var cost:=b.draft.costs
	press(b,KEY_Z,true)
	check(b.draft.costs==cost-14500 and not b.nav.redo.disabled,"Undo did not undo cost")
	press(b,KEY_Y,true)
	check(b.draft.costs==cost,"Redo did not restore cost")
	b.pick(b.draft.plan.objects[0])
	press(b,KEY_X)
	check(b.draft.stored.size()==1 and b.draft.costs==cost,"Storage charged for a move")
	b.catalog.switch("Storage")
	b.catalog.cards.bed.pressed.emit()
	mouse(b,Vector2(1.5,3),true)
	check(b.draft.stored.is_empty() and b.draft.costs==cost,"Storage did not reuse the same ID")
	press(b,KEY_V)
	if DisplayServer.get_name()=="headless":
		walking(b)
		home_shadows(b)
		lighting(b)
	b.view.look(Vector2(182.,45.))
	b.aim()
	await shot("inside")
	press(b,KEY_B)
	check(not b.looking and b.hud.visible,"B did not free the cursor")
	b.catalog.switch("Furniture")
	b.catalog.cards.bed.pressed.emit()
	check(b.looking and b.view.eye_view and b.view.ghost!=null,"Catalog did not resume first-person placement")
	b.view.pitch=-1.37
	b.view.eye_camera()
	b.aim()
	check(not b.issue.is_empty() and b.view.ghost.material_overlay==b.view.red,"Blocked preview was not red")
	await shot("blocked")
	press(b,KEY_ESCAPE)
	check(b.looking and not b.piece,"Escape did not cancel just the ghost")
	b.select("piece","nightstand","")
	# Aim at open floor beside the bath, clear of the sitting room TV.
	var to_stand:=Vector2(6.5,9.5)-b.view.motion.position
	b.view.yaw=-Vector2.UP.angle_to(to_stand)
	b.view.pitch=atan2(-LocalWalk.EYE,to_stand.length()*.5)
	b.view.eye_camera()
	b.aim()
	check(not b.issue and b.view.ghost.material_overlay==b.view.green,"Placeable model was not green")
	await shot("valid")
	b.click(true)
	check(not b.piece and b.draft.costs==cost+6500,"First-person placement did not commit")
	var pos:=b.view.motion.position
	press(b,KEY_S,true)
	check(b.pending and payload.version==original.version and payload.layout.objects.size()==18,"Invalid save payload")
	reply.call(false,{"error":{"message":"Try again."}},503)
	check(not b.pending and b.draft.dirty() and b.view.motion.position==pos,"Failed save lost draft or position")
	press(b,KEY_S,true)
	var saved:=original.duplicate(true)
	saved.version+=1
	saved.home.layout.merge(payload.layout,true)
	for obj in saved.home.layout.objects:obj.id=obj.id.replace("new-","owned-")
	saved.cashCents-=b.draft.costs
	reply.call(true,saved,200)
	check(not b.pending and not b.draft.dirty() and b.looking and b.view.motion.position==pos,"Saving moved the player or lost mouse control")
	b.free()
	b=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("plot"),false)
	await process_frame
	check(not b.catalog.draft and not b.catalog.visible,"Unopened catalogue was built on entry")
	check(b.view.open_site and not b.view.canopy.visible and not b.view.overhead and not b.view.front_leaf,"Unbuilt land grew a roof, lights or door")
	check(b.view.exits.size()==1 and b.draft.floors.size()==1 and not b.draft.plan.walls,"Vacant plot must be accessible without a shell")
	check_ground_cover(b,0)
	b.start_build()
	b.switch_view(false)
	check(b.catalog.cards.has("add_level"),"A plot needs an explicit second storey tool")
	b.catalog.cards.solid.pressed.emit()
	mouse(b,Vector2(0,18),true)
	mouse(b,Vector2(22,18),false)
	check(b.draft.plan.walls.size()==22 and is_instance_valid(b.view.front_leaf),"A wall spanning the front gate must fit an entry door")
	var leaf=b.view.front_leaf
	check(leaf.hinge.mesh.get_surface_count()==1 and leaf.hinge.mesh.get_aabb().size.y>2.,"Entry leaf must render in a single full-height surface")
	var pivot:Vector3=leaf.hinge.position
	leaf.swing(true,.12)
	check(leaf.hinge.rotation.y>.1 and leaf.hinge.rotation.y<1.4,"Door should ease open rather than jump")
	leaf.swing(false,.05)
	leaf.swing(true,.31)
	check(leaf.hinge.position==pivot and leaf.hinge.rotation.y>1.45,"Reversing a swinging door should keep the hinges fixed")
	leaf.swing(false,.6)
	check(is_zero_approx(leaf.hinge.rotation.y),"Door should close after passage")
	check(b.draft.costs==22*b.draft.rates.walls[b.option]+b.draft.rates.openings.door,"Automatic front door was not quoted")
	b.catalog.cards.add_level.pressed.emit()
	check(b.draft.stairwell.has_area() and b.floor_buttons[1].visible and b.catalog.cards.has("stairs"),"Add upstairs failed to install stairs")
	b.change_level(1)
	b.draft.repaint(Rect2i(0,0,1,1),"oak-plank")
	check(not b.draft.all_access_issue() and b.draft.payload().layout.upperFloors.size()==1,"Unsaveable second level")
	press(b,KEY_Z,true)
	press(b,KEY_Z,true)
	check(b.draft.floors.size()==1 and b.draft.level==0 and not b.draft.stairwell.has_area() and not b.floor_buttons[1].visible,"Undo left an inaccessible storey")
	press(b,KEY_Z,true)
	check(not b.draft.dirty() and not b.view.front_leaf,"Undo didn't restore a bare lot")
	b.free()
	b=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("country-block"),false)
	await process_frame
	check(b.draft.plan.cells.size()==56*44 and b.view.open_site,"Largest country site lost its saved footprint")
	b.start_build()
	b.switch_view(false)
	b.catalog.cards.solid.pressed.emit()
	mouse(b,Vector2(0,44),true)
	mouse(b,Vector2(56,44),false)
	check(b.draft.plan.walls.size()==56 and is_instance_valid(b.view.front_leaf),"Full rural frontage must be reachable at Fit zoom")
	b.catalog.cards.add_level.pressed.emit()
	b.change_level(1)
	b.draft.repaint(Rect2i(55,43,1,1),"oak-plank")
	var upper_corner:Dictionary=b.draft.payload().layout.upperFloors[0].cells.back()
	check(upper_corner.surfaceId=="oak-plank" and not b.draft.all_access_issue(),"Upper far corner must accept a floor finish")
	b.free()
	b=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("constructed"),false)
	await process_frame
	await stairs(b)
	b.free()
	b=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("constructed"),true)
	await process_frame
	move_stairs(b)
	b.catalog.switch("Build")
	check(b.catalog.categories.Walls.visible and b.catalog.cards.has("lagoon-zellige"),"Missing wall palette")
	b.catalog.cards["lagoon-zellige"].pressed.emit()
	b.catalog.cards.solid.pressed.emit()
	var wall_quote:=b.draft.preview_bill("solid","lagoon-zellige",b.draft.wall_stroke(Vector2(.5,7),Vector2(21.5,7),"solid","lagoon-zellige"))
	mouse(b,Vector2(.5,7),true)
	mouse(b,Vector2(21.5,7),false)
	check(b.draft.costs==wall_quote and wall_quote==22*b.draft.rates.walls["lagoon-zellige"],"Wall quote omitted a tile")
	check(not b.access.is_empty() and b.nav.save.disabled,"Sealed room should disable saving")
	b.catalog.cards.door.pressed.emit()
	mouse(b,Vector2(8.5,7),true)
	mouse(b,Vector2(8.5,7),false)
	check(not b.access and not b.nav.save.disabled,"Door did not restore connectivity")
	b.catalog.cards.window.pressed.emit()
	mouse(b,Vector2(5.5,0),true)
	mouse(b,Vector2(6.5,0),false)
	check(b.draft.plan.walls.any(func(w):return w.wallStyleId=="lagoon-zellige"),"Wall finish lost")
	await shot("walls")
	check_brushes(b)
	await check_switch_builder(b)
	b.catalog.categories.Floors.pressed.emit()
	check(b.catalog.cards.has("maple-herringbone"),"Missing floor palette")
	b.catalog.cards["white-hex"].pressed.emit()
	mouse(b,Vector2(.5,.5),true)
	mouse(b,Vector2(21.5,6.5),false)
	check(b.draft.plan.cells.filter(func(c):return c.surfaceId=="white-hex").size()==154,"Floor brush painted wrong area")
	b.catalog.cards["maple-herringbone"].pressed.emit()
	mouse(b,Vector2(0.5,7.5),true)
	mouse(b,Vector2(21.5,10.5),false)
	check(b.draft.plan.cells.filter(func(c):return c.surfaceId=="maple-herringbone").size()==88,"Floor finish lost")
	await shot("construction")
	check(b.draft.placement_issue({"id":"new-block","x":8,"y":6,"definitionId":"chair","rotation":0})!="","Doorway can be obstructed")
	var walker:=b.view.motion
	walker.position=Vector2(8.5,8.5)
	for i in 32:walker.step(Vector2.UP)
	check(walker.position.y<7.,"Could not cross an open door")
	walker.position=Vector2(6.5,8.5)
	for i in 32:walker.step(Vector2.UP)
	check(walker.position.y>=7.39,"Walked through a closed wall")
	put(b,"shower",Vector2i(0,0))
	put(b,"toilet",Vector2i(2,0))
	put(b,"washer",Vector2i(3,0))
	b.view.motion.position=Vector2(3.5,6.5)
	b.switch_view(true)
	b.view.pitch=-.14
	b.view.eye_camera()
	await shot("utility")
	b.switch_view(false)
	b.cancel()
	b.back()
	check(is_instance_valid(b.dialog),"Dirty plan did not prompt before discard")
	b.dismiss()
	b.free()
	b=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("loft"),true)
	b.catalog.switch("Build")
	check(not b.catalog.tabs.has("Build") and b.catalog.tab!="Build" and not b.catalog.cards.has("terrazzo"),"Rental palette offered construction")
	check(not b.draft.plan.switches.is_empty() and b.view.switches.placements==b.draft.plan.switches,"Rental lacks its pre-installed switches")
	b.select("floor","terrazzo","")
	b.select("switch","","")
	b.draft.repaint(Rect2i(0,0,2,2),"terrazzo")
	b.draft.commit("switches",[])
	check(b.tool.is_empty() and not b.draft.dirty(),"Rental finish or switch changed through a direct edit")
	check(b.draft.wall_stroke(Vector2(1,1),Vector2(4,1),"solid","painted-plaster").issue!="","Rental partition accepted")
	check(b.draft.room_stroke(Vector2(1,1),"floor","white-hex").issue!="","Rental room fill accepted")
	mouse(b,Vector2(1,1),true,true)
	check(b.brush.is_empty(),"Ctrl unlocked rental walls")
	mouse(b,Vector2(1,1),false)
	b.catalog.tabs.Rugs.pressed.emit()
	check(b.catalog.cards.has("rug") and b.catalog.cards.keys().all(func(id):return b.draft.catalog[id].get("carpet",false)),"Rugs tab did not filter the rental catalog")
	b.catalog.cards.rug.pressed.emit()
	mouse(b,Vector2(3,2),true)
	mouse(b,Vector2(3,2),false)
	check(b.draft.placed==1 and b.draft.plan.cells==b.draft.old_floors[0].cells,"Rental rug placement failed or changed the underlying finish")
	var carpet:=b.draft.footprint(b.draft.plan.objects[0]).get_center()
	mouse(b,carpet,true,true)
	mouse(b,carpet,false)
	check(not b.draft.dirty(),"Rental Ctrl removal should only cancel the unpaid rug")
	b.free()
	b=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("estate"),false,true)
	b.select("piece","sofa","")
	check(b.looking and not b.piece and not b.catalog.visible,"Tour is editable")
	await shot("tour")
	b.free()
	var plan:=Draft.new()
	for id in ["studio","loft","townhouse","estate","plot","cottage"]:
		plan.setup(fixture(id))
		check(not plan.all_access_issue(),"Inaccessible default rooms in "+id)
	b=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("studio"),true)
	await process_frame
	half_tiles(b)
	b.free()
	var full_home:=fixture("furnished-tower")
	check(Api.unpack_home(full_home),"Full tower should decode from a packed save")
	plan.setup(full_home)
	check(plan.floors.size()==20 and plan.placed==1000 and plan.collection_size()==1000,"Missing upper floor furnishings")
	var lamp:Dictionary=plan.plan.objects[0].duplicate()
	plan.select_level(19)
	lamp.x=50
	check(not plan.placement_issue(lamp),"A full home should allow moving a piece between floors")
	plan.move(lamp)
	check(plan.placed==1000 and plan.floors[0].objects.size()==49,"Moving a lamp changed the collection size")
	plan.move(lamp,true)
	check(plan.placed==999 and plan.collection_size()==1000 and plan.purchase_issue("floor-lamp",false)!="","Storage bypassed the purchase limit")
	check(not plan.placement_issue(lamp),"Stored furniture must be placeable at the limit")
	plan.move(lamp)
	check(plan.sell(lamp.id) and not plan.purchase_issue("floor-lamp",false),"A pending sale should free a slot")
	plan.history(false)
	check(plan.collection_size()==1000 and plan.purchase_issue("floor-lamp",false)!="","Undo must restore the limit")
	print("Home builder checks complete. Failures ",errors.size())
	quit(int(not errors.is_empty()))

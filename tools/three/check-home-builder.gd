extends SceneTree
## Generate the offline JSON with node tools/three/home-fixtures.mjs first.
## An optional output directory after -- enables captures in graphical runs.
const Draft=preload("res://scripts/home_draft.gd")
const Builder=preload("res://scripts/home_builder.gd")
var api=self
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
	check(route=="/v1/housing" and body.action=="save","Unexpected endpoint")
	payload=body.duplicate(true)
	reply=callback

func check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		errors.append(message)

func fixture(id:String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://../../run/housing-test/"+id+".json"))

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

func mouse(b:Builder,pos:Vector2,down:bool) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=down
	event.position=b.pixel(pos)
	b.stage_input(event)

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
	if turn:press(b,KEY_R)
	var centre:=Vector2(at)+Vector2(b.draft.span(id,turn))*.5
	mouse(b,centre,true)
	check(b.piece.is_empty(),"Couldn’t place %s at %s (%s)"%[id,at,b.issue])
	mouse(b,centre,false)

func stairs(b:Builder) -> void:
	var d:=b.draft
	check(d.floors.size()==2 and d.stairwell.has_area(),"Plot is missing its upper floor")
	if d.floors.size()!=2:return
	check(not b.building and b.looking and b.view.eye_view,"Entered a home in edit mode")
	var at:=Vector2(d.landing)+Vector2(1.,1.9)
	b.view.motion.position=at
	b.view.yaw=0.
	b.view.pitch=-.1
	b.view.eye_camera()
	b.aim()
	check(b.action_hint=="Go upstairs","Cannot look at the staircase")
	await shot("stairs")
	b.click(true)
	check(d.level==1 and b.view.motion.position==Vector2(d.landing)+Vector2(.5,.5),"Did not arrive upstairs")
	check(not b.view.aiming_at_exit(),"There is a street exit upstairs")
	b.view.motion.position=at
	b.view.yaw=0.
	b.view.pitch=-.62
	b.view.eye_camera()
	b.aim()
	check(b.action_hint=="Go downstairs","Cannot look down into the staircase")
	await shot("landing")
	press(b,KEY_E)
	check(d.level==0 and not d.dirty(),"Descending changed the saved home")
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

func run() -> void:
	if not FileAccess.file_exists("res://../../run/housing-test/furnished.json"):
		push_error("Run node tools/three/home-fixtures.mjs before checking the builder.")
		quit(1)
		return
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	await room_input()
	var b:=Offline.new()
	root.add_child(b)
	var original:=fixture("furnished")
	b.setup(self,original,true)
	await process_frame
	check(b.view.targets.size()==2 and b.catalog.cards.size()==original.furniture.size() and not b.draft.dirty(),"Missing placed or catalog models")
	b.catalog.browse_by(b.catalog.departments.find("Carpets"))
	check(b.catalog.cards.size()==3 and b.catalog.cards.has("rug"),"Carpet category mixed with other departments")
	b.catalog.browse_by(-b.catalog.department)
	check(not b.view.targets.is_empty() and not b.access,"Valid cottage failed room access")
	drag_bed(b)
	put(b,"wardrobe",Vector2i(6,0))
	put(b,"nightstand",Vector2i(3,1))
	put(b,"desk",Vector2i(5,3))
	put(b,"chair",Vector2i(6,5))
	put(b,"fridge",Vector2i(14,0))
	put(b,"sink",Vector2i(12,0))
	put(b,"range",Vector2i(9,0))
	put(b,"table-two",Vector2i(10,3))
	put(b,"bookcase",Vector2i(0,7))
	put(b,"floor-lamp",Vector2i(0,9))
	put(b,"coffee-table",Vector2i(3,11),90)
	put(b,"armchair",Vector2i(3,8))
	put(b,"plants",Vector2i(12,13))
	put(b,"tv",Vector2i(6,7))
	put(b,"dresser",Vector2i(6,2))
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
	b.view.yaw=-.457
	b.view.pitch=-.67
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
	await stairs(b)
	b.free()
	b=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("plot"),true)
	await process_frame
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
	check(not b.catalog.cards.has("door") and b.catalog.cards.has("terrazzo"),"Rental permissions incorrect")
	check(b.draft.wall_stroke(Vector2(1,1),Vector2(4,1),"solid","painted-plaster").issue!="","Rental partition accepted")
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
	plan.setup(fixture("studio"))
	for i in int(plan.state.home.objectLimit):
		var item:=plan.candidate("chair")
		item.x=i%10
		item.y=i/10
		plan.move(item)
	check(plan.purchase_issue("bed",false)!="","Object limit missing")
	print("Home builder checks complete. Failures ",errors.size())
	quit(int(not errors.is_empty()))

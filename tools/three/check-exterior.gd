extends SceneTree
const Editor=preload("res://scripts/exterior_editor.gd")
var api=self
var mocks:={}
var calls:=0
var reject:=false
var output:=""
var failures:=0
var property_kind:="home"

func check(ok:bool,label:String) -> void:
	if not ok:
		failures+=1
		push_error(label)

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args:output=args[0]
	root.unfocusable=true
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	run.call_deferred()

func get_json(path:String,callback:Callable) -> void:
	check(path=="/v1/exterior?kind="+property_kind+"&id=site","Wrong property requested")
	callback.call(true,mocks.duplicate(true),200)

func post_json(path:String,payload:Dictionary,callback:Callable) -> void:
	calls+=1
	check(path=="/v1/exterior" and payload.version==mocks.version and payload.kind==property_kind and payload.id=="site","Wrong save body")
	if reject:
		callback.call(false,{"error":{"message":"Another builder changed the exterior."}},409)
		return
	mocks.version+=1
	mocks.exterior=payload.exterior.duplicate(true)
	callback.call(true,mocks.duplicate(true),200)

func open(kind:String,rented:=false) -> Editor:
	property_kind=kind
	mocks={"exterior":{"objects":[],"cells":[],"roof":{"styleId":"gable" if kind=="home" else "flat","colorId":"slate"},"wallColorId":"cream"},"rental":rented,"style":2,"version":0,"name":"My home" if kind=="home" else "The Bristol","area":"suburb","stories":1}
	if kind=="home":
		mocks.snapshot={"width":24,"height":20,"levels":[{"windows":[[4,5,17,18],[6,7,12],[2,3,4,18,19,20],[7,8]]},
			{"windows":[[4,5,17,18],[6,7,12],[2,3,4,8,9,14,15,18,19,20],[7,8]]}]}
	var editor:=Editor.new()
	root.add_child(editor)
	editor.setup(self,kind,"site")
	return editor

func mouse(editor:Editor,x:int,y:int,button:=MOUSE_BUTTON_LEFT,down:=true) -> void:
	var p:=editor.view.pixel(x+.5,y+.5)
	check(editor.view.location(p)==Vector2i(x,y),"Perspective error")
	var event:=InputEventMouseButton.new()
	event.position=p
	event.pressed=down
	event.button_index=button
	editor.stage_input(event)

func shot(label:String) -> void:
	if output.is_empty() or DisplayServer.get_name()=="headless":return
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK,"Couldn’t capture "+label)

func run() -> void:
	var editor:=open("home")
	await process_frame
	for yaw in [.61,-.61,0.]:
		editor.view.spin(yaw-editor.view.yaw)
		for x in 12:
			for y in 5:
				var hit=editor.view.location(editor.view.pixel(x+.5,y+.5))
				check(hit==Vector2i(x,y),"Estate landscaping at "+str(Vector2i(x,y)))
	check(editor.cards.size()==22,"Missing catalog")
	editor.cards.maple.pressed.emit()
	mouse(editor,9,1)
	mouse(editor,5,2)
	check(editor.draft.objects.size()==0 and editor.held and editor.issue!="","Garage and path must stay open")
	mouse(editor,1,1,MOUSE_BUTTON_WHEEL_DOWN)
	check(editor.held.rotation==270,"Wheel direction")
	mouse(editor,1,1,MOUSE_BUTTON_WHEEL_UP)
	check(editor.held.rotation==0,"Wheel rotation")
	mouse(editor,1,1)
	check(editor.draft.objects.size()==1 and not editor.held,"Place prop")
	var v=editor.view
	var crown:Vector2=v.lens.unproject_position(Vector3(1.5,2.1,1.5))*v.size/Vector2(v.surface.size)
	check(v.location(crown,editor.draft.objects)==Vector2i(1,1),"Clicking the tree must select it")
	mouse(editor,1,1)
	mouse(editor,5,3)
	check(editor.held and editor.draft.objects[0].x==1,"Invalid move changed the exterior")
	mouse(editor,1,2)
	check(editor.draft.objects[0].y==2,"Move failed")
	editor.history(false)
	check(editor.draft.objects[0].y==1,"Undo failed")
	editor.history(true)
	editor.remove_item()
	check(editor.draft.objects.is_empty(),"Remove failed")
	editor.history(false)
	for row in [["lantern",4,0],["lantern",7,0],["hedge",2,0],["hedge",1,0],["bench",3,2],["roses",2,3],["lavender",1,3],["fountain",8,2],["fence",0,4],["fence",1,4],["fence",2,4],["mailbox",4,4]]:
		editor.cards[row[0]].pressed.emit()
		mouse(editor,row[1],row[2])
	editor.tabs.Ground.pressed.emit()
	editor.cards.brick.pressed.emit()
	mouse(editor,3,3)
	editor.aim(Vector2i(6,0))
	check(v.brush_start==Vector2i(3,3),"Show the full brush rectangle")
	mouse(editor,6,0,MOUSE_BUTTON_LEFT,false)
	check(v.brush_start==v.EMPTY,"Release the paint preview")
	check(editor.draft.cells.size()==16,"Ground stroke")
	editor.tabs.Building.pressed.emit()
	editor.cards.hip.pressed.emit()
	editor.palette.roof.ocean.pressed.emit()
	editor.palette.walls.sage.pressed.emit()
	var before:Vector2=v.pixel(10.5,1.5)
	editor.controls.garage.pressed.emit()
	check(editor.draft.garageSide=="left" and v.pixel(10.5,1.5).x<before.x,"Garage and driveway should swap sides")
	for x in 12:
		for y in 5:
			check(v.location(v.pixel(x+.5,y+.5))==Vector2i(x,y),"Mirrored yard must stay clickable")
	editor.history(false)
	check(not editor.draft.has("garageSide") and not v.model.address.flipPlan,"Undo garage relocation")
	editor.history(true)
	editor.tabs.Garden.pressed.emit()
	var pick:=InputEventMouseButton.new()
	pick.position=v.lens.unproject_position(v.model.transform*Vector3(1.5,2.1,2.5))*v.size/Vector2(v.surface.size)
	pick.button_index=MOUSE_BUTTON_LEFT
	pick.pressed=true
	editor.stage_input(pick)
	check(editor.moving==0,"Select the mirrored maple above the lavender")
	mouse(editor,10,3)
	check(editor.held and editor.issue!="","Relocated driveway remains clear")
	mouse(editor,1,4)
	check(editor.held and editor.issue!="","The fence still occupies this spot after the move")
	mouse(editor,2,2)
	check(not editor.held and editor.draft.objects[0].x==2,"Tree can move with garage on left")
	editor.tabs.Building.pressed.emit()
	await shot("exterior-building")
	editor.controls.save.pressed.emit()
	check(mocks.exterior.garageSide=="left" and editor.draft==editor.state.exterior,"Garage side did not persist")
	check(calls==1 and mocks.exterior.roof.styleId=="hip" and mocks.exterior.wallColorId=="sage","Missing saved exterior")
	editor.tabs.Garden.pressed.emit()
	editor.cards.cypress.pressed.emit()
	editor.aim(Vector2i(7,3))
	await shot("exterior-home")
	editor.drop()
	editor.back()
	check(is_instance_valid(editor.dialog),"Discard confirmation")
	editor.dismiss()
	reject=true
	editor.save()
	check(editor.stale and editor.draft!=mocks.exterior,"Conflict lost local changes")
	editor.save()
	editor.reload_latest()
	check(not editor.stale and editor.draft==mocks.exterior,"Reload did not clear stale version")
	editor.close()
	await process_frame
	editor=open("home",true)
	editor.move_garage()
	check(not editor.controls.has("garage") and editor.draft==mocks.exterior,"Rental garage stays fixed")
	editor.select_tab("Building")
	editor.roof("shed")
	editor.color("walls","gold")
	check(editor.tab=="Garden" and editor.tabs.Building.disabled and editor.draft==mocks.exterior,"Renters cannot change structural finishes")
	editor.close()
	await process_frame
	editor=open("restaurant")
	check(not editor.controls.has("garage"),"Restaurant has no home garage")
	var shop=editor.view.model
	check(shop.panes.size()==4 and shop.has_node("WindowDetails"),"Missing restaurant window interiors")
	editor.select_tab("Building")
	editor.roof("mansard")
	editor.color("roof","berry")
	editor.color("walls","sand")
	editor.select_tab("Garden")
	await process_frame
	check(shop.panes.size()==4 and shop.has_node("WindowDetails"),"Changing the finish must replace window details once")
	await shot("exterior-garden")
	for row in [["cypress",0,0],["cypress",11,0],["bistro",1,3],["bistro",10,3],["sign",4,1],["bench",8,0],["urn",4,4],["urn",7,4],["planter",1,0],["planter",10,0],["lamp",0,4],["lamp",11,4],["cherry",3,3]]:
		editor.cards[row[0]].pressed.emit()
		mouse(editor,row[1],row[2])
	editor.select_tab("Ground")
	editor.choose_brush("tile")
	mouse(editor,5,0)
	mouse(editor,6,4,MOUSE_BUTTON_LEFT,false)
	await shot("exterior-restaurant")
	check(editor.draft.objects.size()==13,"Restaurant should allow props on the right")
	editor.close()
	await process_frame
	print("Exterior checks complete. Failures ",failures)
	quit(int(failures!=0))

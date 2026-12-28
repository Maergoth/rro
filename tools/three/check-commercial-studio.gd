extends SceneTree
## Drive the actual lot tools from a vacant restaurant through construction,
## interior decoration, stairs, outside sales and a server round trip.
const Editor=preload("res://scripts/site_editor.gd")
const Palette=preload("res://scripts/builder_palette.gd")
const Bar=preload("res://scripts/restaurant_plan_bar.gd")
var site:=Editor.new()
var palette:=Palette.new()
var bar:=Bar.new()
var requests:Array=[]
var failures:=PackedStringArray()
var furniture:=[{"id":"mop-bucket","name":"Mop bucket","category":"Utility","width":1,"height":1,"costCents":8400},
	{"id":"range","name":"Range","category":"Kitchen","width":3,"height":2,"costCents":100000},
	{"id":"table-two","name":"Table for two","category":"Dining","width":2,"height":2,"costCents":36000},
	{"id":"host-stand","name":"Host stand","category":"Service","width":2,"height":1,"costCents":48000},
	{"id":"booth","name":"Booth","category":"Dining","width":4,"height":2,"costCents":94000},
	{"id":"plants","name":"Plants","category":"Decor","width":3,"height":1,"costCents":72000}]
var layout:={"width":0,"height":0,"lotDraft":true,"draftVersion":"lot-1","treasuryCents":950000,
	"entrance":{},"objects":[],"objectLimit":24,"outside":[],"outdoorLimit":12,"parking":[],
	"frontage":{},"connections":[],"restaurantId":"lot-test",
	"lot":{"name":"Orchard Road","width":40,"height":40,"street":11.4,"upkeepCents":4100,"buildRate":30,
		"obstacles":[{"kind":"Tree","id":"tree","x":1,"z":1,"span":1.5,"costCents":600}]},
	"parkingOptions":[{"slot":"space","sku":"marked-parking-bay-00","name":"Standard bay","priceCents":4800},
		{"slot":"space","sku":"accessible-parking-bay-00","name":"Accessible bay","priceCents":8500},
		{"slot":"front","sku":"wheel-stop-00","name":"Wheel stop","priceCents":420}],
	"cells":[],"walls":[],"floorTypes":{"oak-plank":"dining","quarry-tile":"outdoor"}}
var construction:={"surfaces":[{"id":"oak-plank","label":"Oak","spaceType":"dining","costCents":80},
	{"id":"quarry-tile","label":"Tiles","spaceType":"outdoor","costCents":100}],
	"wallStyles":[{"id":"painted-plaster","label":"Paint","costCents":50}]}

var capture_path:=""
func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		root.unfocusable=true
		root.position=Vector2i(-25000,-25000)
		root.gui_disable_input=true
		capture_path=OS.get_environment("RRO_STUDIO_CAPTURE")
		print("Studio capture ",capture_path," ",root.unfocusable," ",root.position)
		if capture_path.is_empty() or not root.unfocusable or root.position.x>-10000 or not DirAccess.dir_exists_absolute(capture_path):
			site.free()
			palette.free()
			bar.free()
			quit(1)
			return
	create_timer(50.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	if not ok:failures.append(message+"  "+site.reason+" "+site.status)

func mouse(at:Vector2,down:bool) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=site.grid_pixel(at)
	event.pressed=down
	site._gui_input(event)

func stroke(a:Vector2,b:Vector2) -> void:
	mouse(a,true)
	mouse(b,false)

func choose(group:String,key:String) -> void:
	palette.group_buttons[group].pressed.emit()
	check(palette.tiles.has(key),"Missing "+key)
	if palette.tiles.has(key):palette.tiles[key].pressed.emit()

func run() -> void:
	if not capture_path:root.size=Vector2i(1600,900)
	bar.position=Vector2(15,825)
	bar.size=Vector2(1560,54)
	palette.position=Vector2(15,19)
	site.venue_name="Orchard Café"
	site.size=Vector2(1220,780)
	site.position=Vector2(350,19)
	root.add_child(site)
	root.add_child(bar)
	bar.setup(site)
	site.edit.connect(func(action,payload):requests.append([action,payload]))
	palette.size=Vector2(314,780)
	palette.site=site
	palette.content={"furniture":furniture,"construction":construction}
	palette.tool_selected.connect(site.pick_tool)
	root.add_child(palette)
	site.plan_changed.connect(func():palette.set_layout(site.plan))
	site.apply_layout(layout,furniture,construction)
	await process_frame
	check(site.plan.width==40 and not site.plan.cells and not site.draft.dirty(),"Vacant property")
	site.apply_edit("lot",{"action":"clear","id":"tree"})
	check(not site.plan.lot.obstacles and site.draft.cost==600,"Obstacle held in draft")
	choose("Floors","floor/oak-plank")
	stroke(Vector2(.5,.5),Vector2(12.5,12.5))
	stroke(Vector2(30.5,33.5),Vector2(39.5,39.5))
	check(site.tiles.size()==239 and site.tiles.has(Vector2i(39,39)) and not site.tiles.has(Vector2i(22,22)),"Separate buildings at edges")
	check(site.draft.cost==600+239*110,"New floor quote")
	choose("Lot","strip/")
	stroke(Vector2(30.5,33.5),Vector2(31.5,34.5))
	check(site.tiles.size()==235 and site.draft.cost==600+235*110,"Cut floor back to L")
	choose("Walls","wall/painted-plaster")
	stroke(Vector2(0,13),Vector2(13,13))
	check(site.plan.walls.size()==13,"Detached wall")
	palette._filter("door")
	stroke(Vector2(4.5,13),Vector2(4.5,13))
	check(site.plan.entrance.get("x")==4.5 and site.plan.entrance.edge=="south","Door on new exterior")
	choose("Lot","stairs/")
	stroke(Vector2(8.5,6),Vector2(8.5,6))
	check(site.plan.site.stairs.size()==1 and site.plan.site.upper.size()==1,"Stairs connect an upper floor")
	check(not site.draft.save_issue(),"Automatic landing")
	check(not site.draft.quote("stairs",{"x":7,"y":2}).issue.is_empty(),"Duplicate stairs rejected")
	check(not site.draft.quote("place",{"x":7,"y":2,"definitionId":"mop-bucket","rotation":0}).issue.is_empty(),"Furniture blocking stairs rejected")
	palette.following.pressed.emit()
	check(site.plan.level==1 and site.tiles.size()==24 and site.plan.belowCells.size()==235,"Floor switch")
	check(not site.draft.quote("floor",{"surfaceId":"oak-plank","cells":[{"x":24,"y":24}]}).issue.is_empty(),"Unsupported upstairs tiles")
	choose("Floors","floor/oak-plank")
	stroke(Vector2(.5,.5),Vector2(12.5,12.5))
	check(site.tiles.size()==169 and not palette.group_buttons["Kitchen"].disabled and palette.group_buttons["Patio"].disabled,"Supported upper floor")
	var start_cost:=site.draft.cost
	site.apply_edit("place",{"x":3,"y":5,"definitionId":"plants","rotation":0})
	site.apply_edit("place",{"x":2,"y":2,"definitionId":"range","rotation":0})
	site.apply_edit("place",{"x":2,"y":7,"definitionId":"table-two","rotation":90})
	var upstairs:Array=site.plan.objects.duplicate(true)
	check(upstairs.size()==3 and site.draft.cost==start_cost+208000 and upstairs.all(func(obj):return obj.level==1),"Upstairs kitchen, dining and decor")
	check(not site.draft.quote("place",{"x":2,"y":2,"definitionId":"mop-bucket","rotation":0}).issue.is_empty(),"Prevent overlap within a floor")
	check(not site.draft.quote("remove-storey",{}).issue.is_empty(),"Keep furnished floors until cleared")
	palette.add_storey.pressed.emit()
	check(site.plan.level==2 and not site.draft.save_issue().is_empty(),"Incomplete storey held")
	bar.undo.pressed.emit()
	check(site.plan.level==1 and site.plan.objects.size()==3,"Undo storey")
	palette.previous.pressed.emit()
	site.apply_edit("place",{"x":2,"y":2,"definitionId":"mop-bucket","rotation":0})
	check(site.plan.objects.size()==1 and site.plan.objects[0].definitionId=="mop-bucket","Equipment on ground floor")
	choose("Floors","floor/quarry-tile")
	stroke(Vector2(.5,20.5),Vector2(8.5,26.5))
	site.apply_edit("lot",{"action":"place","x":2.,"z":12.,"sku":"bicycle-rack-00","rotation":0})
	check(site.plan.outside.size()==1 and site.plan.cells.size()==298,"Patio and furniture")
	choose("Lot","bay/marked-parking-bay-00")
	var key:=InputEventKey.new()
	key.keycode=KEY_E
	key.pressed=true
	site._input(key)
	stroke(Vector2(27.5,22.),Vector2(27.5,22.))
	check(site.plan.parking.size()==1 and site.plan.parking[0].rotation==90,"Rotated parking bay")
	check(not site.draft.quote("parking",{"x":21,"y":20,"rotation":0,"sku":"marked-parking-bay-00"}).issue.is_empty(),"Parking overlap rejected")
	site.apply_edit("parking",{"bay":0,"slot":"front","sku":"wheel-stop-00"})
	check(site.plan.parking.size()==1 and site.plan.parking[0].front=="wheel-stop-00","Fit bay")
	var quote:int=site.draft.cost
	site.apply_edit("parking",{"bay":0,"x":18,"y":17,"rotation":90})
	check(site.draft.cost==quote and site.plan.parking[0].x==18,"Move bay without buying it again")
	bar.undo.pressed.emit()
	check(site.plan.parking[0].x==19,"Undo the move")
	bar.redo.pressed.emit()
	check(not requests and site.plan.parking[0].x==18,"One local draft")
	bar.save.pressed.emit()
	check(requests.size()==1 and requests[0][0]=="draft","One save")
	var body:Dictionary=requests[0][1]
	check(body.site.floors.size()==2 and body.site.floors[0].cells.size()==298 and not body.site.floors[1].objects,"Complete storeys")
	check(body.site.outside.size()==1 and body.site.clear==["tree"] and body.site.bays.size()==1 and body.objects.size()==4,"Complete yard")
	check(body.objects.filter(func(o):return o.action=="place" and o.level==1).size()==3,"Single furniture order across floors")
	var rebuilt:=site.plan.duplicate(true)
	rebuilt.draftVersion="lot-2"
	for obj:Dictionary in upstairs:
		obj.id=obj.definitionId+"-1"
		rebuilt.objects.append(obj)
	rebuilt.outside[0].id="rack-1"
	site.apply_layout(rebuilt,furniture,construction)
	check(not site.draft.dirty() and not site.draft.can_undo() and not site.draft.cost,"Saved lot baseline")
	site.apply_edit("parking",{"bay":0,"x":19,"y":17,"rotation":90})
	check(site.draft.cost==0 and site.draft.dirty(),"Free move on a saved lot")
	site.apply_edit("parking",{"bay":0,"remove":true})
	check(not site.plan.parking and not site.draft.cost,"Remove a saved stripe and fitting")
	bar.undo.pressed.emit()
	check(site.plan.parking.size()==1 and site.plan.parking[0].front=="wheel-stop-00","Undo parking removal")
	palette._open_need({"fix":{"id":"range-1","issue":"move"}})
	check(site.plan.level==1 and site.target.get("ref")=="range-1","Checklist did not open the correct floor")
	site.cancel()
	check(site.plan.objects.size()==3 and site.iso.placed.has("plants-1") and site.iso.placed.has("range-1"),"Registered upstairs furniture")
	var table:Dictionary=site.plan.objects.filter(func(obj):return obj.id=="table-two-1")[0]
	site.begin_drag({"slot":"indoor","sku":"table-two","ref":table.id,"entry":table},false)
	palette.previous.pressed.emit()
	check(site.drag.get("ref")==table.id and site.drag.get("rotation")==90 and site.drag.get("cost")==0,"Carry an owned table between floors")
	site.refresh_drag(site.grid_pixel(Vector2(3,8)))
	site.finish_drag()
	check(site.plan.objects.size()==2 and not site.draft.cost and site.draft.payload().objects==[{"action":"move","objectId":table.id,"x":2,"y":7,"rotation":90,"level":0}],"Same tile on a different level is a free move")
	bar.undo.pressed.emit()
	site.go_level(1)
	check(site.iso.placed.has(table.id) and site.draft.payload().objects.is_empty(),"Undo keeps the original upper table")
	site.apply_edit("sell",{"id":table.id})
	check(site.draft.cost<0 and site.draft.payload().objects==[{"action":"sell","objectId":table.id}],"Sell the upper table once")
	bar.undo.pressed.emit()
	if capture_path:await capture_examples()
	site.go_level(0)
	site.toggle_view()
	var walk=site.walk
	var motion=walk.motion
	motion.position=Vector2(8.5,9.5)
	motion.snap()
	for i in 88:
		motion.step(Vector2.UP)
		walk.follow_stairs()
	check(site.plan.level==1 and motion.position.y<3. and is_equal_approx(motion.elevation,3.),"Walk upstairs from the bottom landing")
	for i in 88:
		motion.step(Vector2.DOWN)
		walk.follow_stairs()
	check(site.plan.level==0 and motion.position.y>9. and is_equal_approx(motion.elevation,0.),"Walk downstairs")
	site.toggle_view()
	print("Whole commercial lot, sparse buildings, stairs, patio, parking and draft ",failures)
	site.queue_free()
	palette.queue_free()
	bar.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func capture_examples() -> void:
	for level in [0,1]:
		site.go_level(level)
		for wall in [[0,0,"north"],[0,0,"west"],[12,0,"east"]]:
			site.apply_edit("wall",{"x":wall[0],"y":wall[1],"edge":wall[2],"length":13,"wallStyleId":"painted-plaster","openingType":"solid"})
		site.apply_edit("wall",{"x":2,"y":0,"edge":"north","length":4,"wallStyleId":"painted-plaster","openingType":"window"})
		if not level:
			for wall in [[30,33,"north",10],[39,33,"east",7],[30,33,"west",7],[30,39,"south",10]]:
				site.apply_edit("wall",{"x":wall[0],"y":wall[1],"edge":wall[2],"length":wall[3],"wallStyleId":"painted-plaster","openingType":"solid"})
			site.apply_edit("wall",{"x":35,"y":33,"edge":"north","wallStyleId":"painted-plaster","openingType":"door"})
			site.apply_edit("wall",{"x":39,"y":35,"edge":"east","length":3,"wallStyleId":"painted-plaster","openingType":"window"})
			site.apply_edit("place",{"x":1,"y":5,"definitionId":"table-two","rotation":90})
			site.apply_edit("place",{"x":1,"y":9,"definitionId":"table-two","rotation":90})
			site.apply_edit("place",{"x":6,"y":11,"definitionId":"host-stand","rotation":0})
			site.apply_edit("place",{"x":33,"y":36,"definitionId":"booth","rotation":0})
			site.apply_edit("parking",{"sku":"accessible-parking-bay-00","x":18,"y":25,"rotation":90})
			site.apply_edit("floor",{"surfaceId":"quarry-tile","area":{"x":0,"y":20,"width":15,"height":18}})
			site.apply_edit("floor",{"surfaceId":"quarry-tile","area":{"x":3,"y":13,"width":4,"height":7}})
			site.apply_edit("floor",{"surfaceId":"quarry-tile","area":{"x":30,"y":33,"width":2,"height":2}})
			site.apply_edit("lot",{"action":"place","x":2.,"z":15.,"sku":"patio-umbrella-00","rotation":0})
			site.apply_edit("lot",{"action":"place","x":2.,"z":17.5,"sku":"waiting-bench-00","rotation":0})
			site.apply_edit("lot",{"action":"place","x":4.75,"z":15.,"sku":"waiting-bench-00","rotation":90})
			site.apply_edit("lot",{"action":"place","x":6.,"z":11.5,"sku":"parking-lamp-00","rotation":0})
			site.apply_edit("lot",{"action":"place","x":6.,"z":17.,"sku":"parking-lamp-00","rotation":0})
		else:
			site.apply_edit("place",{"x":1,"y":9,"definitionId":"plants","rotation":0})
			site.apply_edit("wall",{"x":0,"y":12,"edge":"south","length":13,"wallStyleId":"painted-plaster","openingType":"solid"})
		palette.choose_group("Lot")
		site.pointer=Vector2(-100,-100)
		site.expiry=0.
		for i in 16:await process_frame
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		check(image.save_png(capture_path.path_join("studio-"+str(level)+".png"))==OK,"Capture")

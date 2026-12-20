extends SceneTree
## A local studio with serialized placement requests and simulated replies.
const Editor=preload("res://scripts/site_editor.gd")
const Palette=preload("res://scripts/builder_palette.gd")
var site:=Editor.new()
var palette:=Palette.new()
var requests:Array=[]
var tool:={"id":"mop-bucket","name":"Mop & wringer bucket","width":1,"height":1,"category":"Utility","costCents":8400}
var offer:={"definitionId":"mop-bucket","offerId":"mop-bucket@8.50","rank":8,"rarity":"epic",
	"costCents":45000,"stock":1,"width":2,"height":1,"upkeepCents":40,"bonuses":[]}
var plan:={"width":16,"height":16,"entrance":{"x":8.5,"y":15.5},"treasuryCents":50000,
	"objects":[],"objectLimit":1,"outdoorLimit":1,"outside":[],"frontage":{},"parking":[{"index":0,"x":2.,"space":"","blocked":false}],
	"lot":{"name":"Test","width":32,"height":40,"street":11.4,"upkeepCents":0,"obstacles":[]},
	"cells":[],"walls":[],"connections":[]}

func _initialize() -> void:
	run.call_deferred()

func key(code:Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	site._input(event)

func click(code:MouseButton) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=code
	event.pressed=true
	site._input(event)

func update() -> void:
	palette.set_layout(plan)
	site.apply_layout(plan,[tool])

func run() -> void:
	root.size=Vector2i(1600,900)
	site.size=Vector2(1100,720)
	site.position=Vector2(350,85)
	root.add_child(site)
	site.edit.connect(func(action,payload):requests.append([action,payload]))
	palette.size=Vector2(314,720)
	palette.site=site
	palette.content={"furniture":[tool],"construction":{"surfaces":[],"wallStyles":[{"id":"painted-plaster","label":"Paint","costCents":50}]}}
	palette.tool_selected.connect(site.pick_tool)
	root.add_child(palette)
	for y in 16:
		for x in 16:
			plan.cells.append({"x":x,"y":y,"surfaceId":"oak-plank","walkable":1})
		plan.walls.append({"x":4,"y":y,"edge":"east","openingType":"solid","wallStyleId":"painted-plaster"})
	plan.cells[19].walkable=0
	plan.walls.append({"x":8,"y":15,"edge":"south","openingType":"door","wallStyleId":"painted-plaster"})
	update()
	await process_frame
	assert(site.issue(plan.lot.width,plan.lot.height).is_empty())
	assert(not site.issue(plan.lot.width,plan.lot.height+1).is_empty())
	plan.parking[0].space="marked-parking-bay-00"
	assert(site.issue(plan.lot.width,plan.lot.height).contains("parking bay"))
	plan.parking[0].space=""
	assert(not site.clear_floor({"id":""},Rect2(4,3,2,1)))
	assert(not site.clear_floor({"id":""},Rect2(8,15,1,1)))
	assert(not site.clear_floor({"id":""},Rect2(3,1,1,1)))
	assert(not site.iso.eye_view and palette.limits.visible)
	palette.perspective.pressed.emit()
	var walk=site.walk
	await process_frame
	assert(walk.looking and site.iso.eye_view and site.iso.lens.projection==Camera3D.PROJECTION_PERSPECTIVE)
	for i in 80:walk.motion.step(Vector2.LEFT)
	assert(walk.motion.position.x>=5.39)
	walk.motion.position=Vector2(8.5,14.5)
	walk.yaw=0.
	walk.camera()
	key(KEY_TAB)
	assert(not walk.looking)
	site.pick_tool("object",tool.id,offer)
	assert(walk.looking and site.ok and site.ghost.visible and site.drag.span==Vector2(1.,.5))
	assert(site.ghost_parts.size()>0 and site.ghost_parts[0].material_overlay==site.valid_tint)
	key(KEY_R)
	assert(site.preview.rotation==0 and palette.turn_left.is_visible_in_tree())
	key(KEY_TAB)
	palette.turn_left.pressed.emit()
	assert(site.preview.rotation==270)
	palette.turn_right.pressed.emit()
	palette.turn_right.pressed.emit()
	key(KEY_TAB)
	assert(site.drag.span==Vector2(.5,1.) and site.preview.rotation==90)
	var motion:=InputEventMouseMotion.new()
	motion.relative=Vector2(0,-300)
	site._input(motion)
	await process_frame
	assert(not site.ok and site.ghost_parts[0].material_overlay==site.invalid_tint)
	click(MOUSE_BUTTON_LEFT)
	assert(not requests and site.drag)
	motion.relative=Vector2(0,300)
	site._input(motion)
	assert(site.ok)
	site.blocked=func():return true
	click(MOUSE_BUTTON_LEFT)
	assert(not requests and site.drag and not walk.looking)
	site.blocked=Callable()
	key(KEY_TAB)
	click(MOUSE_BUTTON_LEFT)
	assert(site.pending and requests.size()==1 and requests[0][0]=="place")
	var piece:Dictionary=requests[0][1]
	assert(piece.offerId==offer.offerId and piece.rank==offer.rank and piece.rotation==90)
	piece.merge({"id":"tool","state":"operational","width":2,"height":1},true)
	plan.objects=[piece]
	var eye:=site.iso.lens.position
	update()
	await process_frame
	assert(site.iso.eye_view and site.iso.lens.position==eye and walk.looking and not site.pending)
	assert(walk.pick().ref=="tool")
	click(MOUSE_BUTTON_LEFT)
	assert(site.drag.ref=="tool" and not site.iso.placed.tool.visible)
	click(MOUSE_BUTTON_RIGHT)
	assert(not site.drag and site.iso.placed.tool.visible)
	site.pick_tool("object",tool.id)
	assert(not site.ok and site.reason.contains("limit"))
	click(MOUSE_BUTTON_LEFT)
	assert(requests.size()==1)
	key(KEY_ESCAPE)
	click(MOUSE_BUTTON_LEFT)
	click(MOUSE_BUTTON_WHEEL_UP)
	assert(site.ok and site.preview.rotation==180)
	click(MOUSE_BUTTON_LEFT)
	assert(requests[1][0]=="move" and requests[1][1].id=="tool")
	update()
	key(KEY_G)
	assert(not walk.indoors())
	site.pick_tool("prop",site.tray[0].id)
	await process_frame
	assert(site.choices and not walk.looking)
	site.action_choice(site.choices[0])
	assert(walk.looking and site.drag.slot=="outdoor" and site.ok)
	click(MOUSE_BUTTON_LEFT)
	assert(requests[2][0]=="lot" and requests[2][1].action=="place")
	plan.outside=[requests[2][1].merged({"id":"prop"},true)]
	update()
	site.pick_tool("prop",site.tray[0].id)
	site.action_choice(site.choices[0])
	assert(not site.ok and site.reason.contains("limit"))
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	assert(not walk.looking and site.iso.eye_view)
	key(KEY_V)
	assert(not site.iso.eye_view and site.iso.lens.projection==Camera3D.PROJECTION_ORTHOGONAL)
	site.pick_tool("object",tool.id)
	site.refresh_drag(site.size*.5)
	assert(not site.ok and site.reason.contains("limit"))
	var turn:=InputEventMouseButton.new()
	turn.button_index=MOUSE_BUTTON_LEFT
	turn.pressed=true
	turn.position=site.rotation_button(-1).get_center()
	site._gui_input(turn)
	assert(site.preview.rotation==270 and not palette.turn_left.is_visible_in_tree() and requests.size()==3)
	site.cancel()
	assert(not palette.turn_left.is_visible_in_tree())
	palette.free()
	site.free()
	print("PASS restaurant view switching, collision, aiming, tint, rank, rotation, cancel, moves, patio and limits.")
	quit()

extends SceneTree
const Tickets:=preload("res://scripts/kitchen_tickets.gd")
const Grill:=preload("res://scripts/grill_queue.gd")
const NOW:=1807891000123
var order:=""
func _initialize() -> void:
	run.call_deferred()

func item(id:String,seat:int,food:String,mods:=[],side:="",side_mods:=[]) -> Dictionary:
	return {"taskId":id,"seat":seat,"name":food,"temperature":"","modifiers":mods,"side":side,
		"sideModifiers":side_mods,"stage":"heat","started":false,"ready":false}

func ticket(label:String,server:String,course:String,items:Array,age:int,target:int) -> Dictionary:
	return {"table":label,"id":label+"/"+course,"server":server,"course":course,
		"items":items,"orderedAt":NOW-age*1000,"dueAt":NOW+(target-age)*1000,"started":false,"ready":false}

func run() -> void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(940,778)
	root.unfocusable=true
	var board:=Tickets.new()
	root.add_child(board)
	board.size=Vector2(940,778)
	var steak:=item("a",2,"Butter-basted steak",["No herb butter"],"Baked potato",["Extra chives","Sour cream on the side"])
	steak.temperature="Medium rare"
	steak.recook=true
	var rush:=ticket("T8","Ava","Entree",[steak],356,356)
	rush.recook=true
	var other:=ticket("T4","Miles","Appetizer",[item("b",1,"Calamari",["Extra lemon"]),item("c",2,"Crab cakes")],205,240)
	var busy:=ticket("T6","Devon","Entree",[
		item("d",1,"House burger",["No tomato","Extra pickles"],"Potato wedges"),
		item("e",2,"Lemon chicken skillet",[],"Side salad",["Ranch on the side"]),
		item("f",3,"Mushroom Swiss burger",["No onion"],"Sweet potato fries")],381,540)
	busy.started=true
	busy.items[0].started=true
	var sweet:=ticket("T11","Mina","Dessert",[item("g",1,"Chocolate cake"),item("h",2,"Lemon tart",["Extra cream"])],49,240)
	var joined:=ticket("T4+T7+T5","Aaliyah","Entree",[],13,540)
	for i in 12:joined.items.append(item("big%d"%i,i+1,"Grilled chicken burger",["No mayo"],"Side Caesar",["Dressing on the side"]))
	var can:={}
	for o in [rush,other,busy,sweet,joined]:
		for line in o.items:can[line.taskId]="Cook"
	board.update_queue([rush,other,busy,sweet,joined],can,"",NOW,3)
	await process_frame
	assert(not board.previous.visible or board.previous.disabled)
	assert(board.pages.size()>1)
	assert(board.styles[0].clock.text=="NOW")
	assert(Tickets.pulse(busy,NOW,false)==0. and Tickets.pulse(sweet,NOW,true)==0.)
	assert(Tickets.pulse(sweet,NOW,false)>0. and Tickets.pulse(busy,NOW+200000,true)>0.)
	assert(Tickets.urgency(rush,NOW)!=Tickets.urgency(sweet,NOW))
	assert(Tickets.urgency(other,NOW)!=Tickets.urgency(sweet,NOW))
	var seats:=[]
	for parts in board.pages:
		for piece in parts:
			assert(piece.at.y+piece.height<board.size.y-51.)
			if piece.ticket==joined:
				for row in piece.rows:seats.append(row.item.seat)
	assert(seats==range(1,13))
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var path:=ProjectSettings.globalize_path("res://../../run/floor-pass/kitchen-tickets.png").simplify_path()
		assert(root.get_texture().get_image().save_png(path)==OK)
	board.forward.pressed.emit()
	assert(board.page==1 and not board.previous.disabled)
	board._page(500)
	assert(board.forward.disabled)
	board._page(-500)
	assert(board.previous.disabled)
	# Real JSON snapshots supply floating-point numbers, unlike the fixture
	# constructors above. Verify both single- and double-digit seat badges.
	var live:Dictionary=JSON.parse_string(JSON.stringify(busy))
	live.items[0].seat=12.0
	board.update_queue([live],{"e":"Cook"},"",NOW)
	assert(board.buttons.d.get_child(0).text=="12" and board.buttons.d.tooltip_text=="Seat 12")
	assert(board.buttons.e.get_child(0).text=="2" and board.buttons.e.tooltip_text=="Seat 2  ·  Cook")
	assert(board.buttons.f.get_child(0).text=="3")
	board.free()
	var queue:=Grill.new()
	root.add_child(queue)
	queue.size=Vector2(248,798)
	queue.position.x=670
	queue.selected.connect(func(t):order=t.id)
	var tasks:=[]
	for i in [steak]+busy.items:
		tasks.append({"challengeKind":"sear","claimedByCharacterId":"","id":i.taskId,"context":{}})
	var kitchen:={"available":4,"burners":[],"tickets":[rush,busy]}
	var game:={"latest_snapshot":{"tasks":tasks,"kitchen":kitchen,"serverTime":NOW},
		"bootstrap":{"character":{"id":"cook"}},"current_task_panel":null}
	queue.refresh(game,"",false)
	assert(queue.board_view.visible and queue.wide)
	var old:Button=queue.board_view.buttons.a
	queue.board_view.buttons.d.pressed.emit()
	assert(order=="d" and not queue.wide)
	queue.refresh(game,"d",false)
	assert(queue.board_view.buttons.d.disabled)
	kitchen.tickets=[busy]
	tasks.pop_front()
	queue.refresh(game,"d",false)
	old.pressed.emit()
	assert(order=="d" and not queue.board_view.buttons.has("a"))
	print("PASS ticket colours, pacing, joined parties, pagination and pan handoff")
	quit()

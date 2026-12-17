extends SceneTree
## Run with --headless --path apps/client-godot --script ../../tools/three/check-office-sections.gd
const Office=preload("res://scripts/company_computer.gd")

class Desk:
	extends Control
	var api=self
	var current_restaurant_id="house"
	var bootstrap:={"character":{"id":"sam"}}
	var current_floor
	var current_site
	var activity_window
	var menu_window
	var sent:Array=[]
	var respond:Callable
	func open_notes() -> void:pass
	func post_json(path:String,payload:Dictionary,done:Callable) -> void:
		assert(path==Office.ENDPOINT)
		sent.append(payload)
		respond=done

var desk:=Desk.new()
var pc
var data:={"name":"House","owner":true,"unlocked":true,"supplierAvailable":true,"bar":{"menu":[]},
	"summary":{"treasuryCents":0,"revenueCents":0,"expensesCents":0,"rating":4,"guests":0,"tables":3,"seats":12,
		"staff":2,"sanitation":99,"repairCount":0,"pendingOrders":0,"upkeepCents":0,"debtCents":0,"buyoutCents":0},
	"sections":{"shiftId":"shift","version":"auto","manual":false,"canEdit":true,
		"servers":[{"id":"sam","name":"Sam","npc":false,"sectionIndex":0},{"id":"pat","name":"Pat","npc":true,"sectionIndex":1}],
		"tables":[
			{"tableObjectId":"a","label":"T1","seats":2,"serverId":"sam","serverName":"Sam","sectionIndex":0},
			{"tableObjectId":"b","label":"T2","seats":4,"serverId":"sam","serverName":"Sam","sectionIndex":0},
			{"tableObjectId":"c","label":"T3","seats":6,"serverId":"pat","serverName":"Pat","sectionIndex":1}],
		"layout":{"width":20,"height":14,"walls":[],"objects":[
			{"id":"a","x":2,"y":1,"width":3,"height":3,"rotation":0,"definitionId":"table-round-2"},
			{"id":"b","x":2,"y":7,"width":4,"height":4,"rotation":0,"definitionId":"table-square-4"},
			{"id":"c","x":12,"y":3,"width":5,"height":3,"rotation":90,"definitionId":"table-6"}]}}}

func _initialize() -> void:run.call_deferred()

func click(point:Vector2) -> void:
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=point
		e.pressed=down
		root.push_input(e,true)
	await process_frame

func click_table(id:String) -> void:
	var plan=pc.body.plan
	await click(plan.global_position+plan._hitboxes[id].get_center())
	assert(plan.selected==id)

func refresh(next:Dictionary) -> void:
	pc._request()
	desk.respond.call(true,next,200)
	await process_frame
	await process_frame

func check_credit() -> void:
	var tickets:=preload("res://scripts/task_panel.gd").new()
	tickets.character_id="sam"
	var ctx:={"assignedServerId":null,"suggestedServerId":"pat","suggestedName":"Pat"}
	assert(tickets.table_credit(ctx)=="Section · Pat" and tickets.credit_hint(ctx).contains("greets the table gets the tip"))
	ctx.assignedServerId="sam"
	ctx.serverName="Sam"
	assert(tickets.table_credit(ctx)=="Tip · You" and tickets.credit_hint(ctx).contains("You greeted"))
	tickets.character_id="pat"
	assert(tickets.table_credit(ctx)=="Tip · Sam" and tickets.credit_hint(ctx).contains("Sam greeted"))
	tickets.free()
	var scores:=preload("res://scripts/work_scores.gd").new()
	root.add_child(scores)
	scores.refresh({"average":87,"count":1,"recent":[{"average":87,"subject":"T1","count":1,
		"action":"Delivery","score":87,"receipt":{"name":"Sam"}}]})
	assert(scores.rows.get_children().any(func(row):return row is Label and row.text.contains("Tip goes to Sam")))
	scores.free()

func run() -> void:
	create_timer(10.).timeout.connect(quit.bind(1))
	check_credit()
	data=JSON.parse_string(JSON.stringify(data))
	root.add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Office.open(desk)
	pc=desk.menu_window
	desk.respond.call(true,data,200)
	assert(pc.frame.get_node("PageAccess").get_rect().end.y<693)
	await click(pc.frame.get_node("PageSections").get_global_rect().get_center())
	await process_frame
	assert(pc.body.mode.text=="Automatic" and pc.body.save.disabled and pc.body.reset.disabled)
	assert(pc.status.text.contains("greets the table gets the tip"))
	assert(pc.body.plan.tables.c.grid.size==Vector2(3,5))
	assert(pc.body.rows.sam.seats==6 and pc.body.rows.pat.seats==6)
	await click(pc.body.rows.pat.card.get_global_rect().get_center())
	await click_table("a")
	assert(desk.sent.size()==1 and pc.body.mode.text=="Unsaved" and pc.body.plan.tables.a.serverName=="Pat")
	assert(pc.body.rows.sam.seats==4 and pc.body.rows.pat.seats==8 and not pc.body.save.disabled)
	await click(pc.body.discard.get_global_rect().get_center())
	assert(pc.body.save.disabled and pc.body.plan.tables.a.serverName=="Sam")
	await click(pc.body.rows.pat.card.get_global_rect().get_center())
	await click_table("b")
	await refresh(data)
	assert(pc.body.rows.sam.seats==2 and pc.body.rows.pat.seats==10)
	await click(pc.body.save.get_global_rect().get_center())
	assert(desk.sent.back()=={"action":"assignSections","restaurantId":"house","version":"auto","shiftId":"shift",
		"assignments":[{"tableObjectId":"a","serverId":"sam"},{"tableObjectId":"b","serverId":"pat"},{"tableObjectId":"c","serverId":"pat"}]})
	var manual:=data.duplicate(true)
	manual.sections.manual=true
	manual.sections.version="edited"
	manual.sections.tables[1].serverId="pat"
	desk.respond.call(true,manual,200)
	assert(not pc.section_edits and pc.body.mode.text=="Manual" and not pc.body.reset.disabled)
	pc.body.reset.pressed.emit()
	assert(not pc.busy)
	pc.body.reset.pressed.emit()
	assert(desk.sent.back()=={"action":"resetSections","restaurantId":"house","version":"edited","shiftId":"shift"})
	desk.respond.call(true,data,200)
	pc.body.rows.pat.card.pressed.emit()
	pc.body.plan.select("a")
	pc.body.save.pressed.emit()
	desk.respond.call(false,{"error":{"message":"Refresh sections."}},409)
	assert(pc.status.text=="Refresh sections." and pc.section_edits)
	await refresh(manual)
	assert(not pc.section_edits and pc.body.rows.sam.seats==2)
	data.owner=false
	data.sections.canEdit=false
	await refresh(data)
	await click_table("a")
	assert(pc.body.hint.text.contains("Sam") and not pc.section_edits and not pc.body.save)
	assert(pc.body.find_children("*","Button",true,false).is_empty())
	data.sections.servers=[]
	for t in data.sections.tables:
		t.serverId=null
		t.serverName=null
		t.sectionIndex=-1
	await refresh(data)
	assert(pc.body.mode.text=="Unassigned")
	data.sections=null
	await refresh(data)
	assert(not pc.body.plan)
	pc.close()
	await process_frame
	print("Verified office sections, seat counts, save, reset, conflicts, view-only access and greeting tip credit.")
	quit()

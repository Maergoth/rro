extends SceneTree
## Native room, no database. Exercise both placement and projected clicks.
var view:=preload("res://scripts/iso_room.gd").new()
var frame: Dictionary

func _initialize() -> void:
	run.call_deferred()

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func snapshot() -> Dictionary:
	var cells:=[]
	var walls:=[]
	for y in 10:
		for x in 14:
			cells.append({"x":x,"y":y,"surfaceId":"oak-plank"})
			if x==0 or y==0:walls.append({"x":x,"y":y,"edge":"west" if x==0 else "north","wallStyleId":"painted-plaster","openingType":"solid"})
	var objects:=[
		{"id":"pass","definitionId":"pass","x":5,"y":4,"rotation":0},
		{"id":"range","definitionId":"range","x":7,"y":0,"rotation":0},
		{"id":"pit","definitionId":"dish-machine","x":1,"y":3,"rotation":90},
		{"id":"prep","definitionId":"prep","x":3,"y":0,"rotation":0}]
	var state:={"layout":{"width":14,"height":10,"cells":cells,"walls":walls,"objects":objects},
		"incidents":[{"id":"juice","type":"spill","x":9.2,"y":5.26},{"id":"soda","type":"spill","x":3.8,"y":6.55}],
		"tasks":[{"id":"pass-spill","context":{"cleanup":"spills"}},{"id":"juice-spill","incidentId":"juice","context":{"cleanup":"spills"}},
			{"id":"soda-spill","incidentId":"soda","context":{"cleanup":"spills","worldPosition":{"x":3.8,"y":6.55}}}],"pass":[]}
	for i in 12:
		var row:={"table":"T"+str(i+1),"taskId":"plate-task"+str(i),"plates":[{"number":1,"ready":true}],
			"side":["Fries","Roasted potatoes","Side salad","Seasonal vegetables"][i%4],
			"menuId":["house","special","tasting"][i%3]}
		if i in [3,6,7]:
			row.extra={3:"garden",6:"cake",7:"sundae"}[i]
			row.side=""
		if i==4:
			row.tomato=true
			row.side=""
		if i==11:
			row.taskId=""
			row.plates.append({"number":2,"ready":false})
		else:state.tasks.append({"id":row.taskId,"context":{}})
		state["pass"].append(row)
	return state

func display(file: String) -> void:
	for i in 5:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var path:=ProjectSettings.globalize_path("res://../../run/models/"+file+".png").simplify_path()
	if root.get_texture().get_image().save_png(path)!=OK:fail("Could not write "+path)

func run() -> void:
	root.size=Vector2i(1600,900)
	root.add_child(view)
	view.size=root.get_visible_rect().size
	frame=snapshot()
	view.update_snapshot(frame)
	view.focus=Vector3(3.25,.72,2.55)
	view.zoom=.385
	view.refresh_camera()
	await display("career-pass-pile")
	var events:=view.events
	if not events.props.has("plate11") or events.targets.has("plate11") or events.props.has("plate12"):return fail("Wrong partial double or plate cap")
	if events.props.plate0.mesh==events.props.plate1.mesh or events.props.plate0.mesh==events.props.plate3.mesh:return fail("One mesh for all dishes")
	if not view.alerts.is_empty() or not events.props["spill/juice"].position.is_equal_approx(Vector3(4.6,.012,2.63)):return fail("Spill duplicated or displaced")
	for turn in 4:
		view.angle=PI*.25+PI*.5*turn
		view.refresh_camera()
		for key in events.targets:
			var point:=view.project_to_floor(events.props[key].position+Vector3.UP*(.075 if key.begins_with("plate") else .035))
			if events.at_pixel(view,point)!=events.targets[key]:return fail("Wrong pick "+key+" turn "+str(turn))
	var before: int=events.props.plate0.get_instance_id()
	view.update_snapshot(frame)
	if events.props.plate0.get_instance_id()!=before:return fail("Unchanged view rebuilt")
	frame.tasks[3].challengeKind="tray"
	frame.tasks[3].phaseIndex=1
	view.update_snapshot(frame)
	if events.targets.values().has("plate-task0") or events.props.has("plate11"):return fail("Loaded plate stayed under the lamp")
	frame["pass"].resize(3)
	frame["pass"][0].taskId="replacement"
	frame.tasks.append({"id":"replacement","context":{}})
	frame.incidents.pop_back()
	frame.tasks.remove_at(2)
	view.angle=PI*.25
	view.refresh_camera()
	view.update_snapshot(frame)
	if events.targets.plate0!="replacement" or events.props.has("plate3") or events.props.has("spill/soda"):return fail("Stale food or spill after pickup")
	await display("career-pass-food")
	frame.layout.objects.append({"id":"second","definitionId":"pass","x":9,"y":4,"rotation":90})
	view.update_snapshot(frame)
	if events.props.plate1.position.distance_to(view.placed.second.position)>1.:return fail("Second serving window not used")
	frame["pass"]=[]
	frame.tasks=[]
	frame.incidents=[]
	view.update_snapshot(frame)
	if not events.props.is_empty() or not events.targets.is_empty():return fail("Leftover props or tickets")
	frame.layout.restroom={"x":8,"y":0,"sink":{"x":11,"y":3}}
	frame.layout.janitorDock={"x":7,"y":1}
	frame.tasks=[{"id":"wash","context":{"surface":"restroom"}},{"id":"clog","context":{"cleanup":"maintenance"}}]
	events.sync(view,frame)
	if not events.props.restroom.position.is_equal_approx(Vector3(5.636,.818,1.49)):return fail("Soil not on the restroom basin")
	if not events.props.repair.position.is_equal_approx(events.props.restroom.position+Vector3.UP*.14):return fail("Restroom clog marker in wrong room")
	frame.cleanup={"dishes":3,"trash":7}
	frame.tasks.append_array([{"id":"d","context":{"cleanup":"dishes"}},{"id":"w","context":{"cleanup":"trash"}}])
	frame.incidents=[{"id":"fault","type":"jam","x":4,"y":3}]
	view.update_snapshot(frame)
	if events.targets.wash0!="d" or events.targets.trash!="w":return fail("Untrained player lost physical cleanup")
	for key in ["wash0","trash","repair"]:
		if not events.props[key].find_children("*","Label3D",true,false).is_empty():return fail("Untrained label "+key)
	if view.alerts.fault.get_node("IncidentLabel").visible:return fail("Untrained incident label")
	frame.floorHints={"dishes":true}
	view.update_snapshot(frame)
	if events.props.wash0.find_children("*","Label3D",true,false)[0].text!="3 dirty":return fail("Intake Order missing count")
	if not events.props.trash.find_children("*","Label3D",true,false).is_empty():return fail("Intake Order leaked waste")
	frame.floorHints={"trash":true,"faults":true,"incidents":true}
	view.update_snapshot(frame)
	if events.props.trash.find_children("*","Label3D",true,false):return fail("Trash should show its contents without a label")
	if events.props.repair.find_children("*","Label3D",true,false)[0].text!="Blocked drain":return fail("Machine Ear missing clog")
	if not view.alerts.fault.get_node("IncidentLabel").visible:return fail("Room Scan missing incident")
	if not events.props.wash0.find_children("*","Label3D",true,false).is_empty():return fail("Previous player count persisted")
	frame.layout.objects.append({"id":"dining","definitionId":"table-four","x":6,"y":5,"rotation":0})
	frame.sanitation={"stations":[{"key":"table:dining","name":"T1 tabletop","loss":2}]}
	view.update_snapshot(frame)
	if not events.props.has("table:dining/crumbs") or events.targets.has("table:dining"):return fail("Missing inert grime at occupied table")
	if absf(events.props["table:dining"].position.y-.759)>.01:return fail("Drink ring is not on tabletop")
	frame.tasks.append({"id":"wipe","context":{"surface":"table:dining"}})
	view.update_snapshot(frame)
	if events.targets["table:dining"]!="wipe" or events.targets["table:dining/crumbs"]!="wipe":return fail("Vacated table has no wipe target")
	frame.sanitation.stations=[]
	frame.tasks.pop_back()
	view.update_snapshot(frame)
	if events.props.has("table:dining") or events.props.has("table:dining/crumbs"):return fail("Residue remained after wipe")
	print("PASS Floor events: 12 plates, partial double, ticket handoff, spills, four angles, two windows, clear and restroom")
	quit()

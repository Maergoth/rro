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
		{"id":"hot-and-cold","definitionId":"bain-marie","x":10,"y":1,"rotation":90},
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

func check_heated_pass() -> String:
	var state:=snapshot()
	state.incidents=[]
	state.tasks=[]
	state.layout.objects=[
		{"id":"small","definitionId":"pass","variant":"alternate","x":1,"y":1,"rotation":180},
		{"id":"wide","definitionId":"expo-pass-heated","x":5,"y":1,"rotation":90},
		{"id":"other","definitionId":"expo-pass-heated","variant":"alternate","x":10,"y":1,"rotation":270},
		{"id":"cold","definitionId":"prep-table-refrigerated","x":1,"y":5,"rotation":90},
		{"id":"well","definitionId":"bain-marie","x":7,"y":7,"rotation":0}]
	var events:=view.events
	var tickets:Array=state["pass"].slice(0,10)
	state["pass"]=[{"taskId":"unfinished","plates":[{"number":1,"ready":false}]}]
	var salad:={"sideId":"caesar-side","hot":false,"remaining":1,"quality":100.,"state":"cooking"}
	state.kitchen={"sidePans":[salad,{"sideId":"shoestring","hot":true,"remaining":1,"quality":100.,"state":"cooking"}]}
	view.update_snapshot(state)
	if events.props or events.targets:return "Unfinished mains or sides appeared on an empty pass"
	salad.state="holding"
	view.update_snapshot(state)
	if events.props.size()!=2 or not events.props.has("cold/0") or not events.props.has("prep_shelf/0") or events.targets:
		return "Loose Caesar should only be on the prep shelf"
	var prep:Node3D=view.placed.cold
	var local:Vector3=prep.transform.affine_inverse()*events.props["cold/0"].position
	if absf(local.x)>.55 or absf(local.z)>.25 or local.y<.93:return "Cold batch missed the rotated prep shelf"
	salad.storageId="well"
	view.update_snapshot(state)
	if events.props.size()!=1 or not events.props.has("well/well/0"):return "Stored salad still on prep or pass"
	state.kitchen.sidePans=[]
	# The two-slot stand fills first. The last open spot is on the four-slot stand.
	for ticket in tickets:
		state["pass"].append(ticket)
		state.tasks.append({"id":ticket.taskId,"challengeKind":"tray","phaseIndex":0,"context":{}})
	view.update_snapshot(state)
	var spots:Array[Vector3]=[]
	for id in ["small","wide","other"]:
		var stand:Node3D=view.placed[id]
		var slots:Array=view.library.index[stand.get_meta("model_key")].passSlots
		if slots.size()!={"small":2,"wide":4,"other":3}[id]:return "Wrong lamp count for "+id
		for p in slots:spots.append(stand.transform*Vector3(p[0],.676,p[2]))
	for i in 9:
		var plate:MeshInstance3D=events.props.get("plate"+str(i))
		if not plate:return "Missing heated pass meal "+str(i)
		var slot:=spots.find_custom(func(spot:Vector3):return spot.is_equal_approx(plate.position))
		if slot<0:return "Meal missed its counter or overflowed early at "+str(plate.position)
		spots.remove_at(slot)
	if not events.props.has("shelf9") or events.props.plate9.position.y<1.17:return "Missing overflow above the last lamp"
	state.tasks[1].phaseIndex=1
	view.update_snapshot(state)
	if events.props.size()!=9 or events.targets.values().has(tickets[1].taskId) or events.targets.size()!=9:
		return "Loaded plate or overflow shelf stayed after pickup"
	for task in state.tasks:task.phaseIndex=1
	view.update_snapshot(state)
	if events.props or events.targets:return "Picked-up meals left stale food or click targets"
	return ""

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
	frame.cleanup={"cans":[{"id":"sink","x":5,"y":4,"count":1,"capacity":12}]}
	view.update_snapshot(frame)
	var height:float=events.props["waste/trash/sink"].position.y
	var can:Mesh=events.props["trash/sink"].mesh
	frame.cleanup.cans[0].count=7
	view.update_snapshot(frame)
	if events.props["waste/trash/sink"].position.y<=height:return fail("Waste height did not rise")
	if events.props["trash/sink"].mesh!=can or events.props.plate0.get_instance_id()!=before:return fail("A scrap rebuilt the room")
	frame.cleanup.cans=[]
	view.update_snapshot(frame)
	if events.props.has("waste/trash/sink"):return fail("Stale scraps")
	frame.serverTime=600000
	frame["pass"][0].plates[0].merge({"readyAt":600000,"lamp":{"graceMs":0,"fadeMs":12000000,"maxLoss":100}})
	frame.kitchen={"sidePans":[{"storageId":"hot-and-cold","hot":true,"sideId":"fries","quality":100.,"remaining":4},
		{"storageId":"hot-and-cold","hot":false,"sideId":"salad","quality":100.,"remaining":2}]}
	view.update_snapshot(frame)
	var fries:MeshInstance3D=events.props["well/hot-and-cold/0"]
	var fresh:Mesh=fries.mesh
	var cold:Mesh=events.props["well/hot-and-cold/1"].mesh
	var meal:Mesh=events.props.plate0.mesh
	if fries.basis!=view.placed["hot-and-cold"].basis:return fail("Well lost counter rotation")
	frame.serverTime+=1000
	frame.kitchen.sidePans[0].quality=99.991
	view.update_snapshot(frame)
	if not is_instance_valid(fries):return fail("One clock tick rebuilt the kitchen")
	frame.serverTime+=599000
	frame.kitchen.sidePans[0].quality=95.
	view.update_snapshot(frame)
	if fries.mesh!=fresh or events.props["well/hot-and-cold/1"].mesh!=cold or events.props.plate0.mesh!=meal:return fail("Aging rebuilt serving geometry")
	if fries.material_override.get_shader_parameter("browning")<=.1 or events.props["well/hot-and-cold/1"].material_override.get_shader_parameter("browning")!=0.:return fail("Wells did not age separately")
	var mask:PackedVector2Array=meal.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	if mask[0].x!=0. or not mask.has(Vector2.RIGHT) or events.props.plate0.material_override!=fries.material_override:return fail("Food should brown without tinting the plate")
	frame["pass"][0].plates[0].inPan=true
	view.update_snapshot(frame)
	if events.props.plate0.mesh.get_aabb().end.z<.25:return fail("Resting pan has no handle")
	frame.kitchen.sidePans[0].storageId=""
	frame.kitchen.sidePans[0].state="holding"
	view.update_snapshot(frame)
	if not events.props.has("plate12") or events.targets.has("plate12"):return fail("A finished side pan should be visible without its own pickup job")
	frame.kitchen.sidePans=[]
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
	frame.kitchen.sidePans=[]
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
	var rack_before=events.props.wash0
	var repair_before=events.props.repair
	frame.floorHints={"dishes":true}
	view.update_snapshot(frame)
	if events.props.wash0!=rack_before or events.props.repair!=repair_before:return fail("Hints replaced stable cleaning targets")
	if events.props.wash0.find_children("*","Label3D",true,false)[0].text!="3 dirty":return fail("Intake Order missing count")
	frame.cleanup.dishes=4
	view.update_snapshot(frame)
	if events.props.wash0!=rack_before or rack_before.find_children("*","Label3D",true,false)[0].text!="4 dirty":return fail("Rack not updated in place")
	frame.cleanup.dishes=3
	if not events.props.trash.find_children("*","Label3D",true,false).is_empty():return fail("Intake Order leaked waste")
	frame.floorHints={"trash":true,"faults":true,"incidents":true}
	view.update_snapshot(frame)
	if events.props.trash.find_children("*","Label3D",true,false):return fail("Trash should show its contents without a label")
	if events.props.repair.find_children("*","Label3D",true,false)[0].text!="Blocked drain":return fail("Machine Ear missing clog")
	frame.tasks[1].context.damageReport=true
	view.update_snapshot(frame)
	if events.props.repair!=repair_before or repair_before.find_children("*","Label3D",true,false)[0].text!="Equipment fault":return fail("Stale maintenance target")
	frame.tasks[1].context.erase("damageReport")
	view.update_snapshot(frame)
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
	var issue:=check_heated_pass()
	if issue:return fail(issue)
	print("PASS Floor events: 12 plates, partial double, ticket handoff, spills, four angles, rotated heated passes, overflow, cold prep, clear and restroom")
	quit()

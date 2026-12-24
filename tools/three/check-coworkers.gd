extends SceneTree

var room:=preload("res://scripts/iso_room.gd").new()

func _initialize() -> void:
	run.call_deferred()

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	assert(root.get_texture().get_image().save_png(folder.path_join(file))==OK)

func check_host(crew: Dictionary) -> void:
	var hosts:=crew.values().filter(func(g):return g.station in room.coworkers.stations["host-stand"])
	assert(not hosts.is_empty())
	for host in hosts:
		var desk: Node3D=room.placed[host.station]
		var offset: Vector3=host.actor.position-desk.position
		assert(offset.dot(desk.basis.z)>.24)
		assert(offset.dot(host.actor.basis.z)<0.)

func run() -> void:
	create_timer(22.).timeout.connect(quit.bind(1))
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.update_snapshot(data.prep)
	var crew:=room.coworkers.crew
	var used: Array[Vector3]=[]
	for slot in data.prep.dutySlots:
		if not slot.get("npc"):
			assert(not crew.has(slot.id))
			continue
		var g: Dictionary=crew[slot.id]
		var point: Dictionary=data.prep.layout.crewPositions.filter(func(p):return p.id==slot.id)[0]
		assert(g.goal.is_equal_approx(Vector3(point.x,0,point.y)*.5))
		assert(g.style.head==absi((str(data.prep.restaurant.id)+str(slot.npc.name)).hash())%20)
		assert(g.goal not in used and g.station and g.actor.position==g.goal)
		used.append(g.goal)
	assert(crew.size()==used.size() and room.actors.size()==1)
	check_host(crew)
	assert(room.diners.guests.size()==5)
	await capture("career-npc-prep.png")
	var runner: Dictionary=crew[data.runner]
	var initial: Vector3=runner.actor.position
	var actor=runner.actor
	room.update_snapshot(data.active)
	assert(runner.actor==actor and runner.has("serving") and runner.station==data.active.parties[0].tableObjectId)
	assert(runner.serving.get_child_count()==2 and runner.serving.get_child(0).mesh==room.serving_trays._glass("soda"))
	var target: Dictionary=data.active.layout.crewPositions.filter(func(p):return p.id==data.runner)[0]
	assert(runner.goal.is_equal_approx(Vector3(target.x,0,target.y)*.5))
	assert(runner.path.size()>1 and runner.actor.position==initial)
	for frame in 135:room._process(.1)
	assert(runner.actor.position.is_equal_approx(runner.goal) and not runner.actor.position.is_equal_approx(initial))
	room.angle=PI*.25
	room.refresh_camera()
	await capture("career-npc-service.png")
	var tray=runner.serving
	for slot in data.active.dutySlots:
		if slot.id==data.runner:slot.npc.erase("tray")
	room.update_snapshot(data.active)
	assert(not runner.has("serving") and not is_instance_valid(tray))
	var person:Dictionary=data.active.dutySlots.filter(func(s):return s.id==data.runner)[0].npc
	person.merge({"activityId":"staff.break","tableObjectId":null,"rarity":"epic","symbol":"sun","bonusActive":true},true)
	room.update_snapshot(data.active)
	assert("Sun +" in runner.tag.text and "On break" in runner.tag.text)
	assert(runner.intent=="phone" and runner.tag.modulate.is_equal_approx(room.coworkers.BADGES.epic))
	for i in 18:room._process(.1)
	assert(runner.phone.visible)
	person.erase("symbol")
	person.merge({"rarity":"legendary","activityId":null},true)
	room.update_snapshot(data.active)
	assert("Legendary" in runner.tag.text and "On break" not in runner.tag.text)
	assert(not runner.phone.visible)
	for slot in data.active.dutySlots:
		if slot.id==data.runner:slot.staffing="player"
	room.update_snapshot(data.active)
	assert(not crew.has(data.runner) and not is_instance_valid(actor))
	for slot in data.active.dutySlots:slot.erase("npc")
	room.update_snapshot(data.active)
	assert(crew.is_empty() and room.actors.size()==1)
	data.prep.layout.crewPositions=data.rounds
	room.update_snapshot(data.prep)
	var visited:Array[Vector3]=[]
	for point in data.rounds:
		var worker:Dictionary=crew[point.id]
		assert(worker.goal.is_equal_approx(Vector3(point.x,0,point.y)*.5))
		assert(worker.goal not in visited)
		visited.append(worker.goal)
		if not point.has("round"):continue
		var stop:Dictionary=point.round
		assert(worker.intent==stop.intent and worker.station==stop.targetId)
		if stop.intent=="chat":
			var peer:Dictionary=crew[stop.partnerId]
			assert(peer.voice%2!=worker.voice%2 and peer.since==worker.since)
			assert(worker.actor.basis.z.dot((peer.goal-worker.goal).normalized())>.99)
	for i in 15:room._process(.1)
	for worker in crew.values():
		if worker.intent=="phone":assert(worker.phone.visible)
	await capture("career-npc-rounds.png")
	# Remove the reporting crew before testing a legacy placement afresh.
	room.update_snapshot(data.active)
	data.prep.layout.erase("crewPositions")
	room.update_snapshot(data.prep)
	assert(crew.size()==used.size())
	check_host(crew)
	print("Verified coworkers. ",used.size()," hires, prep rounds, one delivery, human takeover, NPC staff off.")
	room.queue_free()
	await process_frame
	quit()

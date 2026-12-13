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
		assert(g.style.head==absi((str(data.prep.restaurant.id)+str(slot.npc.name)).hash())%20)
		assert(g.goal not in used and g.station and g.actor.position==g.goal)
		used.append(g.goal)
	assert(crew.size()==used.size() and room.actors.size()==1)
	assert(room.diners.guests.size()==5)
	await capture("career-npc-prep.png")
	var runner: Dictionary=crew[data.runner]
	var initial: Vector3=runner.actor.position
	var actor=runner.actor
	room.update_snapshot(data.active)
	assert(runner.actor==actor and runner.style.tray and runner.station==data.active.parties[0].tableObjectId)
	assert(runner.path.size()>1 and runner.actor.position==initial)
	for frame in 135:room._process(.1)
	assert(runner.actor.position.is_equal_approx(runner.goal) and not runner.actor.position.is_equal_approx(initial))
	room.angle=PI*.25
	room.refresh_camera()
	await capture("career-npc-service.png")
	for slot in data.active.dutySlots:
		if slot.id==data.runner:slot.staffing="player"
	room.update_snapshot(data.active)
	assert(not crew.has(data.runner) and not is_instance_valid(actor))
	for slot in data.active.dutySlots:slot.erase("npc")
	room.update_snapshot(data.active)
	assert(crew.is_empty() and room.actors.size()==1)
	print("Verified coworkers. ",used.size()," hires, one delivery, human takeover, NPC staff off.")
	room.queue_free()
	await process_frame
	quit()

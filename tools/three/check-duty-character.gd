extends SceneTree
var latest_snapshot:Dictionary
var current_role_id:="server"
var car_xp:Dictionary={}
var shift_start_xp:=0
var bootstrap:Dictionary
var api
var current_task_panel

func _initialize() -> void:run.call_deferred()

func run() -> void:
	latest_snapshot=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_PROFILE_STATE")))
	api=load("res://scripts/api_client.gd").new()
	root.add_child(api)
	api.server_url=OS.get_environment("RRO_CAREER_URL")
	api.session_token=OS.get_environment("RRO_CAREER_TOKEN")
	api.get_json("/v1/bootstrap",func(ok:bool,data:Dictionary,_code:int):
		if not ok:push_error(str(data));quit(1);return
		bootstrap=data)
	while not bootstrap:await process_frame
	for code in [KEY_C,KEY_ESCAPE,0]:
		var panel=load("res://scripts/duty_character.gd").new()
		root.add_child(panel)
		panel.setup(self)
		for i in 4:await process_frame
		assert(panel.role_label.text.begins_with("Server"))
		# The bike commute costs 15 physical health before the two test actions.
		assert(panel.speed.text=="109%" and panel.meters.physical.value.text.contains("73%"))
		assert(panel.rows.has("server-click-pen") and panel.rows.has("socks"))
		assert(not panel.rows.has("lucky-coin") and panel.bag==["lucky-coin"])
		for attribute in ["intellect","stamina","luck"]:
			assert(panel.stat_totals[attribute].text=="5.3")
		panel._choose("lucky-coin")
		assert(panel.caption.text=="Lucky coin")
		if code==KEY_C and DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var dir:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
			if root.get_texture().get_image().save_png(dir.path_join("duty-character.png"))!=OK:quit(1)
		panel.tabs.Inventory.pressed.emit()
		while panel.fetching:await process_frame
		assert(panel.rows.has("lucky-coin") and panel.rows.has("server-click-pen"))
		assert(panel.wallet.text.begins_with("$"))
		panel.sections.Profession.pressed.emit()
		var progress=panel.progress
		assert(progress.roles.size()==7 and progress.roles.has("bartender") and progress.trees.size()==4)
		for role in progress.roles:
			assert(progress.roles[role].get_rect().end.x<=progress.profession.size.x)
			progress.roles[role].pressed.emit()
			assert(progress.chosen_role==role and progress.trees.size()==4)
		progress.roles.server.pressed.emit()
		progress.trees["server/timing"].pressed.emit()
		assert(progress.current_tree.points==1 and progress.current_tree.xp==240)
		assert(progress.trees["server/timing"].get_node("Points").text.contains("1 skill point invested"))
		assert(progress.note.text.contains("1 flexible point ") and progress.note.text.contains("460 / 1,000"))
		if code==0:
			progress._buy("server/timing",progress.current_tree.perks[0],false)
			while progress.pending:await process_frame
			assert(progress.current_tree.points==0 and progress.current_tree.perks[0].level==2)
		if code==KEY_C:await capture("duty-profession")
		panel.sections.Performance.pressed.emit()
		assert(progress.promotion and progress.performance.visible)
		if code==KEY_C:await capture("duty-performance")
		panel.sections.Character.pressed.emit()
		assert(panel.identity.visible)
		if code:
			var event:=InputEventKey.new()
			event.keycode=code
			event.pressed=true
			root.push_input(event,true)
		else:
			assert(panel.account_level==3)
			progress._buy("server/timing",progress.current_tree.perks[0],true)
			panel.back.pressed.emit()
		await process_frame
		await process_frame
		assert(not is_instance_valid(panel))
	var deadline:=Time.get_ticks_msec()+3000
	while bootstrap.character.level<4 and Time.get_ticks_msec()<deadline:await process_frame
	assert(bootstrap.character.level==4 and bootstrap.character.skillPoints==0)
	print("Character checked. Live equipment, bag, inventory, vitals, C, Escape and back button.")
	quit()

func capture(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(dir.path_join(label+".png"))!=OK:quit(1)

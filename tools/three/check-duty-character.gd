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
		var web=progress.profession
		await process_frame
		assert(web.role=="server" and web.roles.size()==7 and web.roles.has("bartender"))
		if code==KEY_C:check_graph(web)
		web.roles.server.pressed.emit()
		var node:Dictionary=web.graph.stars["drink-forgiveness"].group
		assert(node.points==2 and node.xp==340 and web.earned==2)
		assert(web.wallet.text=="3 points available" and web.progress.text.contains("460 / 1,000"))
		web.select("drink-forgiveness")
		assert(web.rank.text.contains("Rank 1 / 3") and not web.spend.disabled)
		if code==0:
			web.spend.pressed.emit()
			assert(progress.pending and web.spend.disabled)
			web.spend.pressed.emit()
			while progress.pending:await process_frame
			assert(node.points==1 and node.perks[0].level==2)
			assert(web.rank.text.contains("Rank 2 / 3") and web.wallet.text=="2 points available")
			# A server's remaining point can buy a passive in an untouched job.
			web.roles.bartender.pressed.emit()
			web.list.item_selected.emit(web.list_ids["web-bartender-mixing-large"])
			assert(web.rank.text.contains("Large passive") and web.rank.text.contains("0 / 1"))
			web.spend.pressed.emit()
			panel.sections.Performance.pressed.emit()
			while progress.pending:await process_frame
			panel.sections.Profession.pressed.emit()
			assert(node.points==0 and web.wallet.text=="1 point available" and web.spend.disabled)
			assert(web.rank.text.contains("1 / 1") and web.profile.webEffects.mental==15)
			web.bonus.button_pressed=true
			web.bonus.pressed.emit()
			assert(web.detail.get_parsed_text().contains("Dexterity   +1"))
			panel._refresh()
			assert(panel.stat_totals.dexterity.get_parent().tooltip_text.contains("Skill web   +1.0"))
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
			assert(panel.account_level==4)
			panel.sections.Profession.pressed.emit()
			web.select("web-chef-leadership-ornate")
			assert(web.rank.text.contains("Ornate passive") and not web.spend.disabled)
			web.spend.pressed.emit()
			panel.back.pressed.emit()
		await process_frame
		await process_frame
		assert(not is_instance_valid(panel))
	var deadline:=Time.get_ticks_msec()+3000
	while bootstrap.character.level<5 and Time.get_ticks_msec()<deadline:await process_frame
	assert(bootstrap.character.level==5 and bootstrap.character.skillPoints==0 and bootstrap.character.webEffects.zen)
	check_late_receipt()
	print("Character checked. Equipment, vitals, connected skill web, cross-job spending, late receipts and dismissal.")
	quit()

func press(graph,pos:Vector2,button:int,down:bool)->void:
	var event:=InputEventMouseButton.new()
	event.position=pos
	event.button_index=button
	event.pressed=down
	graph._gui_input(event)

func check_graph(web)->void:
	var graph=web.graph
	var count:=0
	for role in web.roles:
		assert(web.roles[role].get_rect().end.x<=web.size.x)
		web.roles[role].pressed.emit()
		assert(web.role==role and graph.zones[role].rings.size()==4)
		for id in graph.zones[role].ids:
			var point:Vector2=graph.screen(graph.stars[id].pos)
			assert(Rect2(Vector2.ZERO,graph.size).has_point(point) and graph._hit(point)==id)
			count+=1
	assert(count==graph.stars.size() and count==278)
	graph.fit()
	assert(web.zoom_out.disabled)
	for star in graph.stars.values():
		assert(Rect2(Vector2.ZERO,graph.size).has_point(graph.screen(star.pos)))
	# There must be a path to every skill. Switching focus must never swap maps.
	var neighbors:={}
	for id in graph.stars:neighbors[id]=[]
	for pair in graph.lines:
		neighbors[pair[0]].append(pair[1])
		neighbors[pair[1]].append(pair[0])
	var queue:=["drink-forgiveness"]
	var seen:={}
	while queue:
		var id=queue.pop_back()
		if id in seen:continue
		seen[id]=true
		queue.append_array(neighbors[id])
	assert(seen.size()==count)
	web.roles.server.pressed.emit()
	var at:Vector2=graph.screen(graph.stars.floater.pos)
	var origin:Vector2=graph.center
	press(graph,at,MOUSE_BUTTON_WHEEL_UP,true)
	assert(graph.screen(graph.stars.floater.pos).distance_to(at)<.01 and graph.center!=origin)
	press(graph,at,MOUSE_BUTTON_LEFT,true)
	press(graph,at,MOUSE_BUTTON_LEFT,false)
	assert(graph.selected=="floater" and web.list.get_item_metadata(web.list.selected)=="floater")
	press(graph,at,MOUSE_BUTTON_LEFT,true)
	var motion:=InputEventMouseMotion.new()
	motion.position=at+Vector2(40,50)
	graph._gui_input(motion)
	press(graph,motion.position,MOUSE_BUTTON_LEFT,false)
	assert(graph.selected=="floater" and graph.screen(graph.stars.floater.pos).distance_to(motion.position)<.01)
	web.list.item_selected.emit(web.list_ids["drink-forgiveness"])
	assert(graph.selected=="drink-forgiveness" and graph.zoom>=1.35)
	var arrow:=InputEventKey.new()
	arrow.pressed=true
	arrow.keycode=KEY_RIGHT
	graph._gui_input(arrow)
	assert(graph.selected!="drink-forgiveness" and graph.selected==web.list.get_item_metadata(web.list.selected))

func check_late_receipt()->void:
	var live:={"key":"server/timing","xp":420,"rank":4,"points":2}
	var account:={"level":3,"web":[live]}
	var receipt:={"level":4,"web":[{"key":"server/timing","xp":340,"rank":3,"points":0}]}
	var web=preload("res://scripts/skill_web.gd")
	web._settle(true,receipt,200,account,null,Callable())
	assert(live.xp==420 and live.rank==4 and live.points==1 and account.level==4)
	web._settle(true,{"level":2,"web":[]},200,account,null,Callable())
	assert(account.level==4)

func capture(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(dir.path_join(label+".png"))!=OK:quit(1)

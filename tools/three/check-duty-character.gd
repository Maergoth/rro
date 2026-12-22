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
		assert(node.points==8 and node.xp==940 and web.earned==8)
		assert(web.wallet.text=="9 points available" and web.progress.text.contains("460 / 1,000"))
		web.select("drink-forgiveness")
		assert(web.status.text.contains("Learned") and web.spend.disabled)
		assert(not web.progress.visible and not web.progress.text and not web.detail.get_parsed_text().contains("XP"))
		assert(not web.note.text and not web.status.text.contains("Rank"))
		if code==0:
			web.select("drink-forgiveness~2")
			assert(web.status.text.contains("Extra use") and not web.spend.disabled)
			web.spend.pressed.emit()
			assert(progress.pending and web.spend.disabled)
			web.spend.pressed.emit()
			while progress.pending:await process_frame
			assert(node.points==7 and web.graph.perk_for("drink-forgiveness~2").level==1)
			assert(web.graph.overall==3 and web.status.text.contains("Learned") and web.wallet.text=="8 points available")
			# The role tab is the only card with earning details.
			web.roles.bartender.pressed.emit()
			assert(web.job_name.text=="Bartender" and web.progress.visible and web.status.text.contains("Bartender XP"))
			assert(web.detail.get_parsed_text().contains("Finish a frozen drink"))
			web.list.item_selected.emit(web.list_ids["web-bartender-mixing-large"])
			assert(web.status.text.contains("Notable") and web.status.text.contains("Locked"))
			assert(web.spend.disabled and web.route.visible and web.graph.path.size()==4)
			web.spend.pressed.emit()
			assert(not progress.pending)
			web.route.pressed.emit()
			assert(web.graph.selected=="bartender-mixing-1")
			for perk in ["bartender-mixing-1","web-bartender-mixing-tiny","web-bartender-mixing-small"]:
				await buy(web,perk)
			web.select("web-bartender-mixing-large")
			assert(not web.spend.disabled and not web.route.visible)
			web.spend.pressed.emit()
			panel.sections.Performance.pressed.emit()
			while progress.pending:await process_frame
			panel.sections.Profession.pressed.emit()
			assert(node.points==3 and web.wallet.text=="4 points available" and web.spend.disabled)
			assert(web.status.text.contains("Learned") and web.profile.webEffects.mental==15)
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
			assert(panel.account_level==7)
			panel.sections.Profession.pressed.emit()
			for perk in ["chef-leadership-1","web-chef-leadership-tiny","web-chef-leadership-small"]:
				await buy(web,perk)
			assert(node.points==0 and web.wallet.text=="1 point available")
			web.select("web-chef-leadership-ornate")
			assert(web.status.text.contains("Keystone") and not web.spend.disabled)
			web.spend.pressed.emit()
			panel.back.pressed.emit()
		await process_frame
		await process_frame
		assert(not is_instance_valid(panel))
	var deadline:=Time.get_ticks_msec()+3000
	while bootstrap.character.level<11 and Time.get_ticks_msec()<deadline:await process_frame
	assert(bootstrap.character.level==11 and bootstrap.character.skillPoints==0 and bootstrap.character.webEffects.zen)
	check_late_receipt()
	print("Character checked. Equipment, vitals, connected skill web, cross-job spending, late receipts and dismissal.")
	quit()

func buy(web,perk:String)->void:
	web.select(perk)
	assert(not web.spend.disabled)
	web.spend.pressed.emit()
	while web.pending:await process_frame
	assert(web.spend.disabled and web.graph.perk_for(perk).level==1)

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
		var zone:Dictionary=graph.zones[role]
		assert(web.role==role and zone.branches.size()==4 and graph.selected=="")
		assert(web.progress.visible and not web.spend.visible and graph.overall==2)
		assert(graph.lines.size()==zone.ids.size()-4 and graph.lines.size()<100)
		var children:={}
		for pair in graph.lines:
			var ends:PackedVector2Array=graph.link_ends(pair)
			assert(graph.perk_for(pair[1]).requires==pair[0] and not children.has(pair[1]))
			children[pair[1]]=true
			for index in 2:
				var star:Dictionary=graph.stars[pair[index]]
				assert(is_equal_approx(ends[index].distance_to(graph.screen(star.pos)),star.r+1.))
			for id in zone.ids:
				if id in pair:continue
				var other:Dictionary=graph.stars[id]
				var pos:Vector2=graph.screen(other.pos)
				assert(pos.distance_to(Geometry2D.get_closest_point_to_segment(pos,ends[0],ends[1]))>other.r+3.)
		for id in zone.ids:
			var star:Dictionary=graph.stars[id]
			var point:Vector2=graph.screen(star.pos)
			assert(Rect2(Vector2.ZERO,graph.size).grow(-star.r-5.).has_point(point) and graph._hit(point)==id)
			assert(graph.perk_for(id).maxRank==1 and (graph.perk_for(id).requires!="" or not children.has(id)))
			assert(star.pos.length()>graph.PLATE+star.r+5.)
			for other in zone.ids:
				if id==other:continue
				assert(star.pos.distance_to(graph.stars[other].pos)>star.r+graph.stars[other].r+7.)
			count+=1
	assert(count==graph.stars.size() and count==694)
	graph.fit()
	assert(web.zoom_out.disabled)
	web.roles.server.pressed.emit()
	web.select("floater")
	var plate:Vector2=graph.screen(Vector2.ZERO)
	press(graph,plate,MOUSE_BUTTON_LEFT,true)
	press(graph,plate,MOUSE_BUTTON_LEFT,false)
	assert(graph.selected=="" and web.progress.visible)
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

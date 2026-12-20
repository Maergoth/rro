extends SceneTree
## Run from the installed Windows client against the disposable updater world.
## The title, login form, creator, checkout, roster and export are production nodes.

func _initialize() -> void:
	var temp:=OS.get_environment("RRO_INSTALL_EXPORT").replace("\\","/")
	if temp.is_empty() or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(temp.to_lower()+"/") or DisplayServer.get_name()!="headless" or not OS.get_environment("RRO_REMOTE_WORLD").begins_with("http://127.0.0.1:"):
		push_error("Installed account check needs an isolated profile, headless display and loopback host")
		quit(1)
		return
	create_timer(25.).timeout.connect(quit.bind(1))
	run.call_deferred()

func run() -> void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	assert(is_instance_valid(game.title_screen) and game.api.session_token.is_empty())
	game.title_screen.play_requested.emit()
	while not is_instance_valid(game.status_label):await process_frame
	var signup:=OS.get_environment("RRO_INSTALL_STEP")=="create"
	var fields:={"New username":"InstallPilot","Email":"pilot@example.invalid","Password (6+ characters)":"Fixture$Only42"} if signup else {"Username or email":"InstallPilot","Password":"Fixture$Only42"}
	for field in game.find_children("*","LineEdit",true,false):
		assert(not field.placeholder_text.contains("Character"))
		if field.placeholder_text in fields:
			field.text=fields[field.placeholder_text]
			fields.erase(field.placeholder_text)
	assert(fields.is_empty())
	var action:="Create account" if signup else "Log in"
	for button in game.find_children("*","Button",true,false):
		if button.text==action:
			button.pressed.emit()
			break
	if signup:
		while not is_instance_valid(game.current_editor):await process_frame
		var guide=game.current_editor.guide
		assert(game.current_editor.first_setup and not is_instance_valid(game.roster))
		guide.go_to(guide.REVIEW)
		guide.name_field.text="River"
		guide.forward()
		await process_frame
		var training=game.career_view.training_view
		training.select_role("server")
		training.choose_preset(0)
		for stat in ["stamina","intellect","luck","charisma","dexterity"]:training.move_stat(stat,1)
		training.open_skills()
		training.choose_skill("server-timing-1")
		training.save.pressed.emit()
		while not is_instance_valid(game.car_picker) or game.car_picker.pending:await process_frame
		assert(game.bootstrap.character.name=="River")
		assert(is_instance_valid(game.car_picker.street))
		game.car_picker.street.back.emit()
		for button in game.car_picker.status.find_children("*","Button",true,false):
			if button.text=="Back to title":
				button.pressed.emit()
				break
		await process_frame
		game.title_screen.play_requested.emit()
	while not is_instance_valid(game.roster):await process_frame
	assert(game.roster.people.size()==1 and game.roster.people.front().name=="River")
	assert(not is_instance_valid(game.current_editor))
	if signup:
		game.roster.my_data.pressed.emit()
		var export_panel=game.roster.export_panel
		export_panel.request_copy(OS.get_environment("RRO_INSTALL_EXPORT"))
		while export_panel.fetching:await process_frame
		assert(export_panel.saved_path,export_panel.status.text)
		export_panel.go_back()
	assert(not FileAccess.get_file_as_string("user://session.cfg").contains("Fixture$Only42"))
	game.store.clear()
	print("Installed client verified ",OS.get_environment("RRO_INSTALL_STEP"))
	game.sound.set_process(false)
	for deck in game.sound.decks:deck.stop()
	game.queue_free()
	await create_timer(.55).timeout
	quit()

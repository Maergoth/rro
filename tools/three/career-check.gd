extends SceneTree
var game
var deadline: int
func _initialize() -> void:
	run.call_deferred()
func check(condition: Callable,step: String) -> bool:
	while not condition.call() and Time.get_ticks_msec()<deadline:await process_frame
	if condition.call():return true
	push_error("Timeout at "+step)
	quit(1)
	return false

func shot(title: String) -> void:
	await create_timer(.45).timeout
	if not "--render" in OS.get_cmdline_user_args():return
	await RenderingServer.frame_post_draw
	var path:=ProjectSettings.globalize_path("res://").path_join("../../run/models/"+title+".png")
	if root.get_texture().get_image().save_png(path)!=OK:push_error("Screenshot failed")

func run() -> void:
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deadline=Time.get_ticks_msec()+42000
	if not await check(func():return is_instance_valid(game.title_screen),"title"):return
	var title=game.title_screen
	if not game.bootstrap.is_empty() or is_instance_valid(game.current_editor) or not title.discord.disabled:
		push_error("Title must wait for Play and leave Discord disabled")
		quit(1)
		return
	await shot("career-title")
	title.options.pressed.emit()
	if not title.settings.visible or title.menu.visible:quit(1);return
	await shot("career-options")
	title.back.pressed.emit()
	if not title.menu.visible or title.settings.visible:quit(1);return
	title.play.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_editor),"appearance"):return
	await shot("career-creator")
	var edit=game.current_editor
	var saved_head: int=edit.look.head
	edit.lock_buttons.head.pressed.emit()
	edit.lock_buttons.hair_primary.pressed.emit()
	var tint: String=edit.look.hair_primary
	for i in 3:edit.shuffle()
	if edit.look.head!=saved_head or edit.look.hair_primary!=tint:push_error("Randomizer ignored locks");quit(1);return
	edit.choose(0,"beard")
	edit.choose(0,"hair")
	edit.choose(5,"tone")
	edit.choose(0,"broad")
	edit.dyes.hair_primary.pressed.emit()
	await shot("career-wheel")
	edit.wheel_panel.queue_free()
	edit.continue_button.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.training_view),"training"):return
	await shot("career-training")
	var train=game.career_view.training_view
	train.role_buttons.cook.pressed.emit()
	train.use_preset()
	if train.remaining()!=0:quit(1);return
	train.save.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("solo"),"starter"):return
	await shot("career-path")
	game.career_view.controls.solo.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.first_home,"world"):return
	await shot("career-start")
	var screen=game.career_view
	if not screen.first_home or not screen.globe.visible:quit(1);return
	screen.map_button.pressed.emit()
	await shot("career-board")
	screen.map_button.pressed.emit()
	screen.pick.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("Skills"),"home"):return
	await shot("career-home")
	var region=game.bootstrap.character.homeRegionId
	game.career_view.settings()
	game.career_view.controls.title.pressed.emit()
	await process_frame
	if not is_instance_valid(game.title_screen) or not game.bootstrap.is_empty():quit(1);return
	game.title_screen.play.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("Skills"),"resume"):return
	if game.bootstrap.character.homeRegionId!=region:quit(1);return
	game.career_view.controls.Skills.pressed.emit()
	await shot("career-skills")
	game.career_view.dismiss()
	screen=game.career_view
	screen.controls.calendar.pressed.emit()
	await shot("career-calendar")
	screen.dismiss()
	screen.controls.team.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view.team_room.create_button),"crew invite"):return
	await shot("career-invite")
	screen.team_room.create_button.pressed.emit()
	if not await check(func():return game.career_view.team_room.crew.joined,"create crew"):return
	await shot("career-team")
	screen.dismiss()
	screen.controls.work.pressed.emit()
	await shot("career-work")
	game.career_view.pick.pressed.emit()
	await shot("career-jobs")
	game.navigate_back()
	game.navigate_back()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("owner"),"back"):return
	game.career_view.controls.owner.pressed.emit()
	await process_frame
	var ui=game.property_market
	ui.area("Suburbs")
	ui.cards.get_child(2).pressed.emit()
	ui.finance.button_pressed=true
	ui.consent.button_pressed=true
	await shot("career-market")
	ui.buy.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_site) and not game.current_site.plan.is_empty(),"restaurant"):return
	await shot("career-site")
	game.navigate_back()
	await shot("career-owner")
	screen=game.career_view
	screen.controls.hours.pressed.emit()
	var today:=int(game.bootstrap.opening.today)
	var override_day:=today+2
	if not screen.day_buttons.has(override_day):
		screen.month_offset+=1
		screen.render_calendar()
	screen.day_buttons[override_day].pressed.emit()
	await shot("career-schedule")
	var previous_id:int=screen.get_instance_id()
	screen.controls.save_hours.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.get_instance_id()!=previous_id,"save days"):return
	if game.bootstrap.opening.exceptions.get(str(override_day),true):push_error("Date override did not persist");quit(1);return
	game.career_view.controls.owner.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_site) and not game.current_site.plan.is_empty(),"return to lot"):return
	game.navigate_back()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("team"),"team home"):return
	game.career_view.controls.team.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view.team_room.ready_button),"ready check"):return
	game.career_view.team_room.duty_buttons.owner.pressed.emit()
	game.career_view.team_room.ready_button.pressed.emit()
	if not await check(func():return game.career_view.team_room.crew.get("ready",false),"confirmed seat"):return
	await shot("career-seat")
	game.career_view.team_room.open_button.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_task_panel) and game.current_task_panel.tasks.size()>0,"working"):return
	await shot("career-live")
	game.current_task_panel.play_key(KEY_SPACE)
	if not await check(func():return game.current_task_panel.selected_task.get("timing")!=null,"timed task"):return
	await shot("career-action")
	for i in 3:
		var index:=i
		await create_timer(.36).timeout
		game.current_task_panel.play_key(KEY_SPACE)
		if not await check(func():return game.shift_tasks_completed>0 or int(game.current_task_panel.selected_task.get("phaseIndex",0))>index,"timed input "+str(index)):return
		if game.shift_tasks_completed>0:break
	if not await check(func():return game.shift_tasks_completed>0,"service ticket"):return
	game.request_leave_shift()
	if not await check(func():return game.current_shift_id=="","departure"):return
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("done"),"earnings"):return
	await shot("career-recap")
	print("Title, options, resume, creator locks, wheel, training, crew selection, globe, property, schedule, crew seat, timed work and payout passed.")
	game.free()
	await process_frame
	quit(0)

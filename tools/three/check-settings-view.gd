extends "profile-relay.gd"
## Use a disposable APPDATA inside run/. Headless checks use the same frozen
## street, phone and settings controls as the optional guarded Relay captures.
class Client extends "res://scripts/main.gd":
	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bootstrap={"character":{"id":"sample","phoneModel":"basic","homeRegionId":"us-mid-atlantic"}}
		sound.settings.muted=true
		phone_services=preload("res://scripts/phone_services.gd").new()
		add_child(phone_services)
		phone_services.setup(self)
		phone_comms=preload("res://scripts/phone_comms.gd").new()
		add_child(phone_comms)

func check_bounds(panel:Control) -> void:
	var middle:float=panel.size.x*.5
	check(panel.dock.get_global_rect().position.x>=middle,"Dock covered the left half")
	check(panel.card.get_global_rect().end.x<=panel.size.x,"Card outside window")
	check(not panel.shade.visible and not is_instance_valid(panel.scene),"Live view covered by shade or preview")
	for item:Control in [panel.back,panel.done,panel.reset,panel.hint,panel.tabs.Quality]:
		check(item.get_global_rect().position.x>=middle,"Control covered the left half")

func left_difference(reference:Image) -> float:
	var image:=root.get_texture().get_image()
	var sampled:=0
	var changed:=0
	for x in range(0,image.get_width()/2,4):
		for y in range(0,image.get_height(),4):
			var delta:=image.get_pixel(x,y)-reference.get_pixel(x,y)
			if maxf(absf(delta.r),maxf(absf(delta.g),absf(delta.b)))>8./255.:changed+=1
			sampled+=1
	print("Left view changed on ",changed," of ",sampled," samples")
	return float(changed)/maxi(sampled,1)

func run() -> void:
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run").simplify_path()
	if not OS.get_user_data_dir().replace("\\","/").begins_with(folder+"/"):
		push_error("Use a disposable APPDATA directory inside run/")
		quit(1)
		return
	if DisplayServer.get_name()=="headless":
		root.content_scale_size=Vector2i(1600,900)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var street:=await prepare_street()
	if not street:return
	street.frozen=true
	street.lens.position=Vector3(relay.x,0.,relay.z)+Vector3(-12.62,Street.Walking.EYE,-6.74)
	street.lens.look_at(street.lens.position+Vector3(.39,.185,1.))
	street.sunlight.update(street,false)
	var camera:=street.lens.transform
	var game:=Client.new()
	root.add_child(game)
	await shot("settings-before")
	var rendered:=DisplayServer.get_name()!="headless"
	var before:Image=root.get_texture().get_image() if rendered else null
	game.read_local("phone",Callable(),{},street.lens)
	var phone:Control=game.directory_view
	phone.launcher.open_app("utilities")
	phone.launcher.open_app("options")
	await process_frame
	var panel:Control=game.video_panel
	check(not phone.visible and panel.visible,"Phone still covers the live view")
	check_bounds(panel)
	await shot("settings-display")
	panel.tabs.Quality.pressed.emit()
	await shot("settings-quality")
	if rendered:check(left_difference(before)<.01,"Opening settings tinted the live view")
	for preset in ["Performance","High"]:
		panel.presets[preset].pressed.emit()
		check(street.stage.msaa_3d==Display.antialiasing(),"Street sampling did not change")
		check(street.sunlight.key.shadow_enabled==(preset=="High"),"Frozen street missed lighting change")
		check(street.frozen and street.lens.transform==camera,"Preview changed the camera or resumed movement")
		check_bounds(panel)
		await shot("settings-"+preset.to_lower())
		if rendered:
			if preset=="Performance":before=root.get_texture().get_image()
			else:check(left_difference(before)>.05,"No visible difference between Performance and High")
	panel.tabs.Appearance.pressed.emit()
	panel.rows.ink.choices[0].pressed.emit()
	check(Engine.get_meta("rro_video").ink==0,"Ink setting did not reach live scene")
	panel.reset.pressed.emit()
	check(Engine.get_meta("rro_video").ink==1 and Engine.get_meta("rro_video").rim==0,"Appearance reset")
	await shot("settings-appearance")
	if DisplayServer.get_name()=="headless":
		for dimensions in [Vector2(960,540),Vector2(1280,720),Vector2(1920,1080),Vector2(1600,600)]:
			game.size=dimensions
			await process_frame
			await process_frame
			check_bounds(panel)
		var motion:=InputEventMouseMotion.new()
		motion.position=panel.tabs.Quality.get_global_rect().get_center()
		root.push_input(motion,true)
		var wheel:=InputEventMouseButton.new()
		wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
		wheel.position=motion.position
		wheel.pressed=true
		root.push_input(wheel,true)
		await process_frame
		check(panel.dock.scroll_vertical>0,"Mouse wheel over buttons failed to scroll")
		panel.done.grab_focus()
		await process_frame
		check(panel.dock.scroll_vertical>0 and panel.done.get_global_rect().end.y<=game.size.y,"Focus failed to scroll to Done")
		panel.back.grab_focus()
		await process_frame
		check(panel.back.get_global_rect().position.y>=0,"Focus failed to return to Back")
	panel.done.pressed.emit()
	check(phone.visible and phone.launcher.current=="utilities" and not game.video_panel,"Done did not return to phone")
	phone.launcher.open_app("options")
	check_bounds(game.video_panel)
	game.video_panel.back.pressed.emit()
	check(phone.visible and not game.video_panel,"Back did not restore phone")
	phone.close()
	game.free()
	street.free()
	await process_frame
	print("Live settings checks ",errors)
	quit(int(not errors.is_empty()))

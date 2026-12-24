extends SceneTree
## Run headlessly. Always exercise persistence against a disposable settings file.
const Bindings=preload("res://scripts/control_bindings.gd")
const Options=preload("res://scripts/graphics_panel.gd")
const Video=preload("res://scripts/video_settings.gd")
var errors:=[]
var path:="user://controls-test-%d.cfg"%OS.get_process_id()

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,note:String) -> void:
	if not ok:errors.append(note)

func key(code:Key,down:=true) -> InputEventKey:
	var event:=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=down
	return event

func press(code:Key) -> void:
	root.push_input(key(code))
	root.push_input(key(code,false))

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Bindings.load_saved(path)
	var options:=Options.new()
	root.add_child(options)
	options.open(false)
	var header:=preload("res://scripts/play_header.gd").new()
	options.add_child(header)
	var command:=Button.new()
	header.add_child(command)
	header._style_button(command,"C")
	var shortcut:Label=command.get_child(0)
	options.controls_button.grab_focus()
	press(KEY_ENTER)
	await process_frame
	var panel=options.controls
	if not panel:
		push_error("Keyboard navigation did not open Controls")
		quit(1)
		return
	panel.config_path=path
	check(panel.buttons.size()==Bindings.ACTIONS.size() and panel.buttons[KEY_W].has_focus(),"Initial focus and keyboard actions")
	for button in panel.buttons.values():
		check(panel.get_global_rect().encloses(button.get_global_rect()),"Key outside panel")
		check(button.get_global_rect().end.y<=panel.hint.get_global_rect().position.y,"Last control overlaps hint")
	for label in panel.find_children("*","Label",true,false):
		var width:float=label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
		check(width<=label.size.x,"Clipped controls label "+label.text)
	press(KEY_ENTER)
	press(KEY_ESCAPE)
	check(not panel.selected and panel.buttons[KEY_W].has_focus() and not FileAccess.file_exists(path),"Cancel capture")
	press(KEY_ENTER)
	press(KEY_UP)
	check(panel.selected==KEY_W and not FileAccess.file_exists(path),"Reserved arrows")
	panel.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not panel.selected and not panel.proposal,"Lost focus while rebinding")
	Input.parse_input_event(key(KEY_W))
	Input.flush_buffered_events()
	check(Input.is_action_pressed("move_up"),"Movement starts from the default key")
	press(KEY_ENTER)
	press(KEY_U)
	check(not Input.is_action_pressed("move_up"),"Held movement stuck after changing the key")
	Input.parse_input_event(key(KEY_W,false))
	Input.parse_input_event(key(KEY_U))
	Input.flush_buffered_events()
	check(Input.is_action_pressed("move_up") and Input.get_vector("move_left","move_right","move_up","move_down").y<0,"Rebound key actually moves the character")
	Input.parse_input_event(key(KEY_U,false))
	Input.flush_buffered_events()
	check(InputMap.event_is_action(key(KEY_U),"move_up") and not InputMap.event_is_action(key(KEY_W),"move_up"),"Movement update")
	check(InputMap.event_is_action(key(KEY_UP),"move_up") and Bindings.hint("WASD")=="UASD","Arrow alias and movement hint")
	panel.buttons[KEY_C].pressed.emit()
	press(KEY_I)
	check(panel.confirm.visible and panel.cancel.has_focus() and shortcut.text=="C","Swap needs confirmation")
	press(KEY_ESCAPE)
	check(not panel.confirm.visible and Bindings.code(key(KEY_I))==KEY_I,"Swap cancellation")
	panel.buttons[KEY_C].pressed.emit()
	press(KEY_I)
	panel.confirm.pressed.emit()
	check(Bindings.code(key(KEY_I))==KEY_C and Bindings.code(key(KEY_C))==KEY_I and shortcut.text=="I","Swap and live header")
	check(Bindings.hint("I   Inventory · C   Character")=="C   Inventory · I   Character","Non-recursive replacement")
	panel.buttons[KEY_SHIFT].pressed.emit()
	press(KEY_W)
	check(InputMap.event_is_action(key(KEY_W),"sprint"),"Freed key can be reused")
	panel.buttons[KEY_SPACE].pressed.emit()
	press(KEY_F2)
	check(InputMap.event_is_action(key(KEY_F2),"handbrake") and not InputMap.event_is_action(key(KEY_SPACE),"handbrake"),"Rebind car handbrake")
	Bindings.apply(Bindings.defaults())
	Bindings.load_saved(path)
	check(quick_check() and Bindings.shortcut(KEY_SHIFT)=="W","Restore after relaunch")
	check(Bindings.hint("Space   Handbrake")=="F2   Handbrake","Restore handbrake key and prompt after relaunch")
	var invalid:=Bindings.keys.duplicate()
	invalid[KEY_M]=KEY_C
	check(Bindings.save(invalid,path)==ERR_INVALID_DATA and quick_check(),"Reject duplicate config")
	panel.config_path=path+"/unwritable.cfg"
	panel.buttons[KEY_P].pressed.emit()
	press(KEY_J)
	check(Bindings.code(key(KEY_P))==KEY_P and panel.hint.text.contains("Couldn’t save"),"Failed save leaves previous controls active")
	panel.config_path=path
	panel.reset.pressed.emit()
	panel.cancel.pressed.emit()
	check(quick_check(),"Cancel reset")
	panel.reset.pressed.emit()
	panel.confirm.pressed.emit()
	Bindings.load_saved(path)
	check(Bindings.keys==Bindings.defaults() and shortcut.text=="C" and InputMap.action_get_events("move_up").size()==2,"Reset persists without duplicate keys")
	var legacy:=ConfigFile.new()
	for action in Bindings.ACTIONS:
		if action not in [KEY_SPACE,KEY_H,KEY_Z]:legacy.set_value("keys",Bindings.ACTIONS[action][0],action)
	legacy.set_value("keys","map",KEY_H)
	legacy.set_value("keys","interact",KEY_J)
	legacy.save(path)
	Bindings.load_saved(path)
	var migrated:=Bindings.keys.duplicate()
	check(Bindings.valid(migrated) and migrated[KEY_M]==KEY_H and migrated[KEY_E]==KEY_J and migrated[KEY_SPACE]==KEY_SPACE,"Preserve earlier keys while adding staff care and handbrake")
	check(Bindings.code(key(KEY_H))==KEY_M and Bindings.code(key(migrated[KEY_H]))==KEY_H and Bindings.hint("H   First aid")==Bindings.shortcut(KEY_H)+"   First aid","Staff care has a free key and prompt")
	Bindings.save(migrated,path)
	Bindings.load_saved(path)
	check(Bindings.keys==migrated,"Keep migrated shortcuts after relaunch")
	var broken:=ConfigFile.new()
	broken.set_value("keys","move_up",KEY_S)
	broken.set_value("keys","character","invalid")
	broken.save(path)
	Bindings.load_saved(path)
	check(Bindings.keys==Bindings.defaults(),"Corrupt preferences fall back safely")
	press(KEY_ESCAPE)
	check(options.controls==null and options.controls_button.has_focus() and options.visible,"Return to options")
	press(KEY_ESCAPE)
	check(not options.visible,"Close options")
	options.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await process_frame
	print("Controls checked keyboard access, defaults, remapping, conflicts, focus, persistence and hints. Errors ",errors)
	quit(0 if errors.is_empty() else 1)

func quick_check() -> bool:
	return Bindings.code(key(KEY_I))==KEY_C and InputMap.event_is_action(key(KEY_U),"move_up")

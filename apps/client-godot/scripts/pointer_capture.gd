extends RefCounted
## Scripted SceneTrees drive input themselves. Even a focused test window
## must never move, hide or trap the desktop pointer.
static func simulated(owner:Node) -> bool:
	return DisplayServer.get_name()=="headless" or owner.get_tree().get_script()!=null

static func mode(focused:bool,window:Rect2i,screen:Rect2i) -> Input.MouseMode:
	# Windows can focus an offscreen window and clamp the native lock
	# point to a corner of the desktop.
	if focused and window.has_area() and screen.has_point(window.get_center()):
		return Input.MOUSE_MODE_CAPTURED
	return Input.MOUSE_MODE_VISIBLE

static func capture(owner:Node) -> bool:
	if simulated(owner):return true
	var window:=owner.get_window()
	var screen:=window.current_screen
	var area:=Rect2i(DisplayServer.screen_get_position(screen),DisplayServer.screen_get_size(screen))
	var focused:=window.visible and not window.unfocusable and window.has_focus() and window.mode!=Window.MODE_MINIMIZED
	var next:=mode(focused,Rect2i(window.position,window.size),area)
	if Input.mouse_mode!=next:Input.mouse_mode=next
	return next==Input.MOUSE_MODE_CAPTURED

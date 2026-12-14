extends RefCounted
## A career, a local co-op seat and a remote character share this machine's video settings.
const FILE := "user://display.cfg"
const QUALITY := ["scale","aa","sun","lamps","rays","ao","surfaces"]
const APPEARANCE := ["ink","cel","rim"]
const PRESETS := {
	"Performance":[75,0,0,0,0,0,0],
	"Balanced":[100,2,1,1,0,0,1],
	"High":[100,4,2,2,1,1,2],
	"Ultra":[150,4,3,2,2,2,3],
}
const VALUES := {
	"scale":[75,100,125,150], "aa":[0,2,4], "surfaces":[0,1,2,3],
	"ink":[0,1,2,3], "cel":[0,1,2], "rim":[0,1,2],
	"sun":[0,1,2,3], "lamps":[0,1,2], "rays":[0,1,2], "ao":[0,1,2],
	"fps":[0,30,60,90,120,144,165,240], "vsync":[true,false], "mode":["Windowed","Fullscreen","Windowed fullscreen"]
}
static var values := {}
static var window_size := Vector2i.ZERO
static var atlas_quality := -1

static func reset_appearance() -> void:
	for key in APPEARANCE:values[key] = 1

static func preset(name: String) -> void:
	for i in QUALITY.size():
		values[QUALITY[i]] = PRESETS[name][i]

static func current_preset(ignore_surfaces := false) -> String:
	for name in PRESETS:
		var matched := true
		for i in QUALITY.size():
			if ignore_surfaces and QUALITY[i] == "surfaces":continue
			if values[QUALITY[i]] != PRESETS[name][i]:
				matched = false
				break
		if matched:return name
	return "Custom"

static func render_scale() -> float:
	return float(values.get("scale",100)) / 100.0

static func antialiasing() -> Viewport.MSAA:
	match int(values.get("aa",4)):
		0:return Viewport.MSAA_DISABLED
		2:return Viewport.MSAA_2X
	return Viewport.MSAA_4X

static func sizes(window: Window) -> Array[Vector2i]:
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen).size - Vector2i(16,52)
	var choices: Array[Vector2i] = []
	for width in [960,1152,1280,1440,1600,1920,2240,2560,2880,3200,3840,5120]:
		var dims := Vector2i(width,roundi(width * 9.0 / 16.0))
		if dims.x <= usable.x and dims.y <= usable.y:choices.append(dims)
	if choices.is_empty():choices.append(Vector2i(960,540))
	return choices

static func read_preferences(prefs: ConfigFile, window: Window) -> void:
	values = {"fps":0,"mode":"Windowed","vsync":true}
	if window.mode == Window.MODE_FULLSCREEN:values.mode = "Windowed fullscreen"
	if window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:values.mode = "Fullscreen"
	preset("High")
	reset_appearance()
	window_size = window.size
	# Both older formats used the borderless desktop mode. An explicit
	# choice in a newer save takes precedence over the old toggle.
	if prefs.get_value("display","fullscreen",false):values.mode = "Windowed fullscreen"
	for key in VALUES:
		var value: Variant = prefs.get_value("display",key,values[key])
		if key == "mode" and value is String and value == "Borderless":value = "Windowed fullscreen"
		if typeof(value) == typeof(values[key]) and value in VALUES[key]:values[key] = value
	# Preserve old presets. Custom setups keep the original material cost
	# until the player opts into the extra detail.
	if not prefs.has_section_key("display","surfaces"):
		var old := current_preset(true)
		values.surfaces = PRESETS[old][QUALITY.find("surfaces")] if old in PRESETS else 0
	var dims: Variant = prefs.get_value("display","window_size",Vector2i.ZERO)
	if dims is Vector2i and dims in sizes(window):window_size = dims

static func load_display(window: Window) -> void:
	var prefs := ConfigFile.new()
	var saved := prefs.load(FILE) == OK
	read_preferences(prefs,window)
	if saved:apply_window(window)
	apply_quality(window)

static func apply_window(window: Window) -> void:
	if DisplayServer.get_name() == "headless":return
	if values.mode != "Windowed":
		window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN if values.mode=="Fullscreen" else Window.MODE_FULLSCREEN
	else:
		var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
		if window_size.x > usable.size.x or window_size.y > usable.size.y - 32:
			window_size = sizes(window).back()
		if window.mode != Window.MODE_WINDOWED or window.size != window_size:
			window.mode = Window.MODE_WINDOWED
			window.size = window_size
			window.position = usable.get_center() - window_size / 2

static func apply_quality(window: Window) -> void:
	Engine.max_fps = values.fps
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
		if atlas_quality != values.sun:
			atlas_quality = values.sun
			RenderingServer.directional_shadow_atlas_set_size([512,1024,4096,8192][atlas_quality],false)
	# Also consumed by the standalone wardrobe renderer when embedded in Career.
	Engine.set_meta("rro_video",values.duplicate())
	var tree := window.get_tree()
	tree.call_group("cel_passes","refresh_ink")
	tree.call_group("room_lights","refresh_lighting")
	tree.call_group("scaled_views","refresh_quality")

static func save() -> Error:
	var prefs := ConfigFile.new()
	for key in values:prefs.set_value("display",key,values[key])
	prefs.set_value("display","window_size",window_size)
	return prefs.save(FILE)

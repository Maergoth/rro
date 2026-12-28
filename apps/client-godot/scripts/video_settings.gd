extends RefCounted
## A career, a local co-op seat and a remote character share this machine's video settings.
const FILE := "user://display.cfg"
const UILayout=preload("res://scripts/ui_layout.gd")
const QUALITY := ["scale","aa","lighting","shadows","surfaces","reflections","characters"]
const APPEARANCE := ["ink","rim"]
const RT_LEVELS := {"lighting":4,"reflections":3}
# Both temporal upscalers use the same internal pixel ratios. Index 1 is native AA.
const RATIOS := [1.0,1.0,2.0/3.0,0.58,0.5,1.0/3.0]
const PRESETS := {
	"Performance":[75,0,0,0,0,0,0],
	"Balanced":[100,2,1,1,1,0,1],
	"High":[100,4,2,2,2,0,2],
	"Ultra":[150,4,3,3,3,1,2],
	"Ultra RT":[150,4,4,3,3,3,2],
}
const VALUES := {
	"renderer":["OpenGL","Vulkan","RTX"],
	"scale":[75,100,125,150], "aa":[0,2,4], "surfaces":[0,1,2,3], "characters":[0,1,2],
	"dlss":[0,1,2,3,4,5], "fsr":[0,1,2,3,4,5], "sharpness":[0,25,50,75,100], "frame_gen":[false,true],
	"ink":[0,1,2,3], "rim":[0,1,2],
	"lighting":[0,1,2,3,4], "shadows":[0,1,2,3], "reflections":[0,1,2,3],
	"fps":[0,30,60,90,120,144,165,240], "show_fps":[false,true,"advanced"], "vsync":[true,false], "mode":["Windowed","Fullscreen","Windowed fullscreen"]
}
static var values := {}
static var window_size := Vector2i.ZERO
static var atlas_quality := -1
static var dlss_mode := -1
static var fsr_available := false
static var generation_available := false
static var generation:=preload("res://scripts/frame_generation.gd").new()
static var reflection_limit := 0
static var hardware_rt := false
static var _rt_failed := false
static var renderers: Array[String] = []
static var current_renderer := "OpenGL"

# Use runtime probes so this script can also load in standard Godot.
static func streamline_supports(feature: String) -> bool:
	var key := "STREAMLINE_CAPABILITY_" + feature
	if not Engine.has_singleton("Streamline") or not ClassDB.class_has_integer_constant("Streamline",key):return false
	var sl := Engine.get_singleton("Streamline")
	return sl.has_method("get_capability") and sl.call("get_capability",ClassDB.class_get_integer_constant("Streamline",key))

static func _supports_ray_queries() -> bool:
	if _rt_failed or not fsr_available:return false
	var rd:=RenderingServer.get_rendering_device()
	if not rd.has_method("has_feature") or not rd.has_method("blas_create") or not rd.has_method("tlas_create"):return false
	if not ClassDB.class_has_integer_constant("RenderingDevice","SUPPORTS_RAY_QUERY"):return false
	return rd.call("has_feature",ClassDB.class_get_integer_constant("RenderingDevice","SUPPORTS_RAY_QUERY"))

static func detect_features() -> void:
	fsr_available = RenderingServer.get_current_rendering_method()=="forward_plus" and RenderingServer.get_rendering_device()!=null
	dlss_mode = -1
	if fsr_available and ClassDB.class_has_integer_constant("Viewport","SCALING_3D_MODE_DLSS") and streamline_supports("DLSS"):
		dlss_mode = ClassDB.class_get_integer_constant("Viewport","SCALING_3D_MODE_DLSS")
	generation_available = dlss_mode>=0 and ClassDB.class_has_method("Viewport","set_frame_generation") and streamline_supports("DLSS_G") and streamline_supports("REFLEX") and streamline_supports("PCL")
	renderers.clear()
	var installed:=OS.get_environment("RRO_RENDERERS").replace("Vulkan + DLSS","RTX").split(",")
	for i in installed.size():installed[i]=installed[i].strip_edges()
	for method in VALUES.renderer:
		if method in installed:renderers.append(method)
	current_renderer="OpenGL"
	if fsr_available:current_renderer="RTX" if Engine.has_singleton("Streamline") else "Vulkan"
	if not renderers.is_empty() and current_renderer not in renderers:renderers.append(current_renderer)
	# Probe the device independently of Streamline and the renderer label.
	hardware_rt = _supports_ray_queries()
	reflection_limit = 3 if hardware_rt else (2 if fsr_available else 0)

static func rt_mask() -> int:
	if not hardware_rt:return 0
	var mask:=0
	if values.get("lighting",0)==RT_LEVELS.lighting:mask|=1
	if values.get("reflections",0)==RT_LEVELS.reflections:mask|=4
	return mask

static func choices(key:String) -> Array:
	if key=="renderer":return renderers
	if key=="reflections":return VALUES[key].slice(0,reflection_limit+1)
	if key in RT_LEVELS and not hardware_rt:return VALUES[key].slice(0,RT_LEVELS[key])
	return VALUES[key]

static func available_presets() -> Array:
	var result:=PRESETS.keys()
	if not hardware_rt:result.erase("Ultra RT")
	return result

static func _cap_quality() -> void:
	# Use the Ultra preset's screen reflections if device support is lost.
	# The more expensive software room grid is a separate opt-in.
	if not hardware_rt:
		for key in RT_LEVELS:
			if values.get(key)==RT_LEVELS[key]:values[key]=1 if key=="reflections" else 3
	values.reflections=mini(values.get("reflections",0),reflection_limit)

static func disable_hardware_rt() -> void:
	_rt_failed=true
	hardware_rt=false
	reflection_limit=2 if fsr_available else 0
	if not values.is_empty():_cap_quality()

static func configure_reflections(env: Environment) -> void:
	var mode := mini(reflection_limit,int(values.get("reflections",0)))
	env.ssr_enabled = mode in [1,2]
	if env.ssr_enabled:
		env.ssr_max_steps = 48
		env.ssr_depth_tolerance = .12

static func dlss_enabled() -> bool:
	return dlss_mode>=0 and values.get("dlss",0)>0

static func fsr_enabled() -> bool:
	return fsr_available and values.get("fsr",0)>0

static func temporal() -> bool:
	return dlss_enabled() or fsr_enabled()

static func release_generation(view:SubViewport) -> void:
	if generation.source==view:generation.stop()
	elif generation_available and view.call("get_frame_generation"):
		view.call("set_frame_generation",false)

static func configure_room(view: SubViewport, live: bool) -> void:
	if not fsr_available:return
	# The active street, shift or home supplies the window's motion vectors.
	# A preview must never take over Streamline's single presentation context.
	var requested:bool=generation_available and dlss_enabled() and values.get("frame_gen",false)
	var generate:bool=live and requested and not generation.paused
	if not generate:release_generation(view)
	if temporal() and (live or not requested):
		view.msaa_3d = Viewport.MSAA_DISABLED
		view.scaling_3d_scale = RATIOS[values.dlss if dlss_enabled() else values.fsr]
		view.fsr_sharpness = 2.0 - float(values.sharpness)/50.0 if fsr_enabled() else 0.0
		view.set("scaling_3d_mode",dlss_mode if dlss_enabled() else Viewport.SCALING_3D_MODE_FSR2)
		if generate:
			generation.track(view)
			if not view.call("get_frame_generation"):view.call("set_frame_generation",true)
	else:
		view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		view.scaling_3d_scale = 1.0
		view.msaa_3d = antialiasing()

static func reset_upscaling() -> void:
	values.dlss = 2 if dlss_mode>=0 else 0
	values.fsr = 0
	values.frame_gen = false
	values.sharpness = 50

static func reset_appearance() -> void:
	values.ink = 1
	values.rim = 0

static func preset(name: String) -> void:
	for i in QUALITY.size():
		values[QUALITY[i]] = PRESETS[name][i]
	_cap_quality()

static func current_preset(ignore_surfaces := false) -> String:
	for name in available_presets():
		var matched := true
		for i in QUALITY.size():
			if ignore_surfaces and QUALITY[i] in ["surfaces","reflections","characters"]:continue
			var expected:int=PRESETS[name][i]
			if QUALITY[i]=="reflections":expected=mini(expected,reflection_limit)
			if values.get(QUALITY[i],0) != expected:
				matched = false
				break
		if matched:return name
	return "Custom"

static func ui_scale() -> float:
	return UILayout.factor()

static func render_scale() -> float:
	if temporal():return 1.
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
	UILayout.load_local()
	detect_features()
	values = {"fps":0,"show_fps":false,"mode":"Windowed","vsync":true,"renderer":current_renderer}
	reset_upscaling()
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
		# Restore both lamp maps and contact occlusion in old RT profiles.
		if key=="shadows" and value is int and value==4:value=3
		if (typeof(value)==typeof(values[key]) or (key=="show_fps" and value is String)) and value in VALUES[key]:values[key]=value
	if values.renderer not in renderers:values.renderer=current_renderer
	# A legacy FSR preference may predate the DLSS setting.
	if dlss_mode<0 or (values.fsr>0 and not prefs.has_section_key("display","dlss")):values.dlss=0
	if not fsr_available or dlss_enabled():values.fsr=0
	if not generation_available or not dlss_enabled():values.frame_gen=false
	# Convert pre-tier saves once, respecting explicitly disabled effects.
	if not prefs.has_section_key("display","lighting") and prefs.has_section_key("display","lamps"):
		var lamps: Variant = prefs.get_value("display","lamps")
		if lamps is int and lamps in [0,1,2]:
			values.lighting = 0 if lamps==0 else (3 if prefs.get_value("display","ao",0)==2 else lamps)
	if not prefs.has_section_key("display","shadows") and prefs.has_section_key("display","sun"):
		var sun: Variant = prefs.get_value("display","sun")
		if sun is int and sun>=0 and sun<=3:values.shadows=sun
	_cap_quality()
	# Preserve old presets. Custom setups keep the original material cost
	# until the player opts into the extra detail.
	if not prefs.has_section_key("display","surfaces"):
		var old := current_preset(true)
		values.surfaces = PRESETS[old][QUALITY.find("surfaces")] if old in PRESETS else 0
	# Match existing material detail once. The controls then work independently.
	if not prefs.has_section_key("display","characters"):
		values.characters = mini(2,values.surfaces)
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
		var mode:=Window.MODE_EXCLUSIVE_FULLSCREEN if values.mode=="Fullscreen" else Window.MODE_FULLSCREEN
		if window.mode!=mode:window.mode=mode
	else:
		var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
		if window_size.x > usable.size.x or window_size.y > usable.size.y - 32:
			window_size = sizes(window).back()
		if window.mode != Window.MODE_WINDOWED or window.size != window_size:
			window.mode = Window.MODE_WINDOWED
			window.size = window_size
			window.position = usable.get_center() - window_size / 2

static func apply_quality(window: Window) -> void:
	_cap_quality()
	Engine.max_fps = values.fps
	if DisplayServer.get_name() != "headless":
		var sync:=DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode()!=sync:DisplayServer.window_set_vsync_mode(sync)
		var atlas:=mini(3,values.shadows)
		if atlas_quality != atlas:
			atlas_quality = atlas
			RenderingServer.directional_shadow_atlas_set_size([512,1024,2048,4096][atlas_quality],false)
	# Also consumed by the standalone wardrobe renderer when embedded in Career.
	var shader_settings := values.duplicate()
	shader_settings.rays = (2 if rt_mask()&1 else 1) if values.shadows==3 else 0
	shader_settings.ao = clampi(values.lighting-1,0,2)
	Engine.set_meta("rro_video",shader_settings)
	preload("res://runtime3d/normal_pages.gd").refresh(shader_settings)
	preload("res://scripts/outdoor_surfaces.gd").refresh(values.surfaces)
	preload("res://scripts/meal_finish.gd").refresh(values.surfaces)
	preload("res://scripts/bar_optics.gd").refresh(values.surfaces)
	var tree := window.get_tree()
	tree.call_group("cel_passes","refresh_ink")
	tree.call_group("room_lights","refresh_lighting")
	tree.call_group("scaled_views","refresh_quality")

static func save() -> Error:
	var prefs := ConfigFile.new()
	prefs.load(FILE)
	if prefs.has_section_key("display","cel"):prefs.erase_section_key("display","cel")
	for key in values:
		if key=="renderer" and (renderers.is_empty() or (prefs.get_value("display",key,"")=="RTX" and "RTX" not in renderers and values.renderer==current_renderer)):continue
		if key=="reflections" and not fsr_available:continue
		# Opening a renderer without ray queries must not drop an RT choice
		# when the player only changes an unrelated setting.
		if key in RT_LEVELS and not hardware_rt and prefs.get_value("display",key,-1)==RT_LEVELS[key]:
			if values[key]==(1 if key=="reflections" else 3):continue
		# Launching the compatibility client must not erase Vulkan preferences.
		if key in ["dlss","fsr","frame_gen","sharpness"] and not fsr_available:continue
		if key=="frame_gen" and not generation_available:continue
		if key=="dlss" and dlss_mode<0:continue
		prefs.set_value("display",key,values[key])
	prefs.set_value("display","window_size",window_size)
	return prefs.save(FILE)

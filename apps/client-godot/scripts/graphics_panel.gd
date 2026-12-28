extends Control
signal dismissed
const UI = preload("res://scripts/atlas_ui.gd")
const Video = preload("res://scripts/video_settings.gd")
const WorldSurface = preload("res://scripts/world_surface.gd")
const INK := Color("0a3036")
const CREAM := Color("fff5dc")
const DIM := Color("a2cdcb")
const GOLD := Color("ffcc79")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const GROUPS := {
	"Display":["mode","size","vsync","fps","show_fps","dlss","fsr","frame_gen","sharpness"],
	"Quality":Video.QUALITY,
	"Appearance":Video.APPEARANCE
}
const INFO := {
	"mode":["Display mode",Video.VALUES.mode,"Fullscreen uses the whole display. Windowed fullscreen lets you switch apps more easily."],
	"size":["Resolution",[],"Choose a window size that fits your desktop."],
	"fps":["Frame cap",[],"A lower cap saves power. VSync can also limit the frame rate."],
	"show_fps":["Show FPS",["Off","On","Advanced"],"Advanced estimates what limits each frame and shows timing in ms. Server wait excludes the normal input tick. Generated frames are excluded."],
	"vsync":["VSync",["On","Off"],"Match the monitor’s refresh cycle to reduce tearing."],
	"scale":["Render scale",[],"100% matches the display. Higher settings render extra pixels for finer edges."],
	"dlss":["NVIDIA DLSS",["Off","DLAA","Quality","Balanced","Performance","Ultra Performance"],"DLAA smooths native resolution. Quality through Ultra Performance render fewer pixels. Selecting DLSS turns off FSR."],
	"frame_gen":["Frame generation",["Off","DLSS 2×"],"Adds frames between rendered frames. The FPS counter excludes them. Leave off for the fastest input response."],
	"fsr":["AMD FSR 2.2",["Off","Native AA","Quality","Balanced","Performance","Ultra Performance"],"Reconstruct the view from fewer pixels. Native AA keeps full resolution. FSR turns off DLSS and frame generation."],
	"sharpness":["FSR sharpness",[],"Bring out fine details after upscaling. Lower this if edges shimmer."],
	"aa":["Antialiasing",["Off","2× MSAA","4× MSAA"],"Smooth the edges of 3D models. Higher settings use more graphics memory."],
	"ink":["Ink outlines",["Off","Fine","Medium","Bold"],"Trace silhouettes and overlapping objects with dark ink."],
	"rim":["Rim light",["Off","Soft","Bright"],"Add a thin highlight around silhouettes."],
	"lighting":["Lighting",["Low","Medium","High","Ultra","Hardware RT"],"Higher settings add indirect light from nearby surfaces. High and Ultra deepen shading under furniture and in corners."],
	"shadows":["Shadows",["Off","Low","High","Ultra"],"Higher settings extend sun shadows. Ultra adds fine contact shadows and moving shadows from nearby indoor lights."],
	"surfaces":["Surface detail",["Original","Fine detail","Normal maps","Parallax"],"Add grain, light the grooves with normal maps, or use parallax for extra depth at an angle."],
	"reflections":["Reflections",["Off","Screen Space","Room Grid","Hardware RT"],"Screen Space adds reflections on wet roads and polished steel. Room Grid adds off-screen objects on steel. Car mirrors stay live."],
	"characters":["Characters",["Flat","Soft","Detailed"],"All levels stay matte. Flat uses solid colors. Soft blends skin tones. Detailed adds fine texture to skin, hair and fabric."],
}
const RT_HINTS := {
	"lighting":"Trace indirect light during shifts and in first-person homes. Streets use Ultra lighting with finer contact shadows.",
	"reflections":"Trace off-screen objects during shifts and in first-person homes. Wet streets use screen-space reflections.",
}
const PRESET_HINTS := {
	"Performance":"Turns off sun shadows, surface maps and ambient occlusion.",
	"Balanced":"Adds nearby sun shadows and fine surface textures.",
	"High":"Adds soft corner shading, longer sun shadows and normal maps.",
	"Ultra":"Adds contact and fixture shadows, wet-road reflections and parallax detail.",
	"Ultra RT":"Traces light and reflections during shifts and in first-person homes. Streets use Ultra lighting and screen reflections in rain.",
}
var layout := Control.new()
var dock := ScrollContainer.new()
var content := Control.new()
var card := Panel.new()
var done: Button
var back: Button
var reset: Button
var hint: Label
var sampling: Label
var badge: Label
var samples: Label
var rows := {}
var presets := {}
var tabs := {}
var section := "Display"
var audio_button: Button
var controls_button:Button
var controls
var edit_ui:Button
var ui_editor:Control
var mixer
var scene
var monitor_time := 0.0
var shade := ColorRect.new()
var display_pitch:=76

func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 90
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.place(self,layout,Rect2(0,0,1600,900))
	add_child(dock)
	dock.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dock.follow_focus = true
	dock.add_child(content)
	UI.place(content,card,Rect2(0,0,730,816))
	resized.connect(fit)
	fit()
	back=UI.back_button(card,Rect2(43,34,130,52),close)
	var border := UI.box(Color("0b3038"),Color("407176"),39,2)
	border.shadow_size = 22
	border.shadow_color = Color("04191e72")
	card.add_theme_stylebox_override("panel",border)
	audio_button=UI.button(card,Rect2(210,36,95,48),"Sound",open_mixer,17)
	UI.skin(audio_button,Color("214a50"),Color("548185"),Color("38656c"),24)
	audio_button.visible=get_tree().has_group("rro_audio")
	edit_ui=UI.button(card,Rect2(313,36,101,48),"Edit UI",open_ui,17)
	edit_ui.tooltip_text="Scale the interface and arrange individual panels"
	UI.skin(edit_ui,Color("11695e"),Color("548185"),Color("248278"),24)
	controls_button=UI.button(card,Rect2(422,36,116,48),"Controls",open_controls,17)
	controls_button.tooltip_text="View and change keyboard bindings"
	UI.skin(controls_button,Color("214a50"),Color("548185"),Color("38656c"),24)
	badge = UI.text(card,Rect2(542,37,144,50),"",16,GOLD,740,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in GROUPS.size():
		var name_key: String = GROUPS.keys()[i]
		tabs[name_key] = UI.button(card,Rect2(44+i*216,108,208,52),name_key,switch.bind(name_key),20)
	for preset in Video.PRESETS:
		presets[preset] = UI.button(card,Rect2(43,182,154,48),preset,set_preset.bind(preset),18)
	var display_rows:=5 + int(Video.dlss_mode>=0) + (2 if Video.fsr_available else 0)
	display_pitch=mini(76,floori(432.0/display_rows))
	for group_name in GROUPS:
		for i in GROUPS[group_name].size():
			var key: String = GROUPS[group_name][i]
			if key=="dlss" and Video.dlss_mode<0:continue
			if key=="frame_gen" and not Video.generation_available:continue
			if key in ["fsr","sharpness"] and not Video.fsr_available:continue
			if group_name == "Appearance":style_row(key,i)
			else:step_row(key,i if group_name=="Quality" else rows.size(),group_name=="Quality")
	sampling = UI.text(card,Rect2(46,609,638,34),"",17,GOLD,650)
	hint = UI.text(card,Rect2(46,627,638,74),"",18,DIM,530)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reset = UI.button(card,Rect2(44,719,255,59),"Reset display",restore,19)
	UI.skin(reset,INK,Color("548185"),Color("24555d"),30)
	done = UI.button(card,Rect2(315,719,369,59),"Done",close,22)
	UI.primary(done)
	get_window().size_changed.connect(window_changed)

func window_changed() -> void:
	if visible:refresh.call_deferred()

func step_row(key: String, index: int, dense: bool) -> void:
	var row := Control.new()
	var pitch := mini(76,floori(366.0/Video.QUALITY.size())) if dense else display_pitch
	var y := (241 if dense else 175) + index*pitch
	var h := mini(60,pitch-2)
	UI.place(card,row,Rect2(45,y,640,h+2))
	UI.text(row,Rect2(0,0,272,h),INFO[key][0],21,CREAM,630)
	UI.block(row,Rect2(0,h+1,638,1),Color("32575c"))
	var prev := arrow(row,key,-1,276,h)
	var value := UI.button(row,Rect2(328,4,258,h-8),"",change.bind(key,1),20)
	var next := arrow(row,key,1,590,h)
	UI.skin(value,Color.TRANSPARENT,Color.TRANSPARENT,Color("204b53"),25)
	value.add_theme_color_override("font_disabled_color",DIM)
	row.mouse_entered.connect(explain.bind(key))
	for btn in [prev,value,next]:
		btn.focus_entered.connect(explain.bind(key))
		btn.mouse_entered.connect(explain.bind(key))
	rows[key] = {"wrap":row,"value":value,"prev":prev,"next":next}

func style_row(key: String,index: int) -> void:
	var row := Control.new()
	UI.place(card,row,Rect2(45,199+index*149,640,115))
	UI.text(row,Rect2(0,0,640,39),INFO[key][0],22,CREAM,670)
	var labels: Array = INFO[key][1]
	var stride := 648.0 / labels.size()
	var choices: Array[Button] = []
	for i in labels.size():
		var btn := UI.button(row,Rect2(i*stride,51,stride-9,53),labels[i],select_style.bind(key,i),19)
		btn.focus_entered.connect(explain.bind(key))
		btn.mouse_entered.connect(explain.bind(key))
		choices.append(btn)
	row.mouse_entered.connect(explain.bind(key))
	rows[key] = {"wrap":row,"choices":choices}

func fit() -> void:
	layout.scale = Vector2.ONE * minf(size.x/1600.0,size.y/900.0)
	layout.position = (size - layout.size*layout.scale)*.5
	# Keep the entire left half clear, including the drop shadow. On short
	# windows, scroll vertically instead of shrinking the text to fit.
	if size.x <= 0 or size.y <= 0:return
	var bar := dock.get_v_scroll_bar().get_combined_minimum_size().x
	var factor := minf(maxf(1.,size.y/900.) * Video.ui_scale(), maxf(1.,size.x*.5-bar) / 778.)
	card.scale = Vector2.ONE * factor
	card.position = Vector2.ONE * (24. * factor)
	content.custom_minimum_size.y = ceilf((card.size.y+48.) * factor)
	var width := minf(floorf(size.x*.5),ceilf(778. * factor) + bar)
	dock.size = Vector2(width,minf(content.custom_minimum_size.y,size.y))
	dock.position = Vector2(size.x-width,floorf((size.y-dock.size.y)*.5))

func arrow(row: Control,key: String,signum: int,x: int,h: int) -> Button:
	var b := UI.button(row,Rect2(x,(h-48)*.5,48,48),"",change.bind(key,signum))
	UI.skin(b,Color("214a50"),Color.TRANSPARENT,Color("38656c"),24)
	UI.mark(b,"left" if signum<0 else "right",12,12,24,GOLD)
	return b

func open(preview := true) -> void:
	show()
	shade.visible = preview
	shade.color = Color("04191eef")
	dock.scroll_vertical = 0
	if preview:
		scene = preload("res://scripts/graphics_preview.gd").new()
		UI.place(layout,scene,Rect2(62,42,710,816))
		samples = scene.samples
	monitor_time = 0.0
	switch("Display")
	tabs[section].grab_focus()

func open_ui() -> void:
	if is_instance_valid(ui_editor):return
	ui_editor=preload("res://scripts/hud_editor.gd").new()
	add_child(ui_editor)
	layout.hide()
	dock.hide()
	shade.hide()
	ui_editor.setup(get_parent())
	ui_editor.tree_exiting.connect(func():
		layout.show()
		dock.show()
		shade.visible = is_instance_valid(scene)
		fit()
		edit_ui.grab_focus())

func open_controls() -> void:
	if is_instance_valid(controls):return
	controls=preload("res://scripts/controls_panel.gd").new()
	dock.hide()
	if is_instance_valid(scene):scene.hide()
	UI.place(layout,controls,Rect2(0,0,1600,900))
	controls.dismissed.connect(close_controls)

func close_controls() -> void:
	controls.hide()
	controls.queue_free()
	controls=null
	dock.show()
	if is_instance_valid(scene):scene.show()
	controls_button.grab_focus()

func open_mixer() -> void:
	if is_instance_valid(mixer):return
	mixer=preload("res://scripts/sound_panel.gd").new()
	UI.place(card,mixer,Rect2(Vector2.ZERO,card.size))
	card.move_child(back,-1)
	mixer.dismissed.connect(close_mixer)

func close_mixer() -> void:
	mixer.queue_free()
	mixer=null
	audio_button.grab_focus()

func close() -> void:
	if is_instance_valid(controls):
		controls.back()
		return
	if is_instance_valid(ui_editor):
		ui_editor.queue_free()
		return
	if is_instance_valid(mixer):
		close_mixer()
		return
	if is_instance_valid(scene):
		scene.queue_free()
		scene = null
		samples = null
	hide()
	dismissed.emit()

func _input(event: InputEvent) -> void:
	if not visible:return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _process(delta: float) -> void:
	if visible and section=="Display" and rows.has("frame_gen") and Video.generation.paused and Video.values.frame_gen and rows.frame_gen.value.text!="Paused":
		refresh()
	if visible and section=="Quality" and presets["Ultra RT"].visible!=Video.hardware_rt:
		refresh()
		if not Video.hardware_rt:hint.text="Hardware ray tracing is unavailable. The affected settings now use Ultra quality."
	if not visible or not is_instance_valid(samples):return
	monitor_time -= delta
	if monitor_time <= 0:
		var dims := get_window().size
		samples.text = "%d × %d"%[dims.x,dims.y]
		if Engine.get_frames_per_second() > 1.0:samples.text += "    ·    %d FPS"%roundi(Engine.get_frames_per_second())
		monitor_time = .35

func explain(key: String) -> void:
	if section=="Quality" and is_instance_valid(scene) and scene.appearance!=(key=="characters"):
		scene.show_section("Characters" if key=="characters" else section)
	if key=="reflections" and Video.reflection_limit==0:
		hint.text="Reflections are unavailable on this device."
	elif key in Video.RT_LEVELS and Video.values[key]==Video.RT_LEVELS[key]:
		hint.text=RT_HINTS[key]
	elif key in ["aa","scale"] and Video.temporal():
		hint.text = "Change %s under Display to control resolution and antialiasing."%("DLSS" if Video.dlss_enabled() else "FSR")
	elif key=="frame_gen" and Video.generation.paused and Video.values.frame_gen:
		hint.text="Frame generation paused after repeated display resets. DLSS is still on. Switch frame generation off and on to retry."
	elif key=="frame_gen" and not Video.dlss_enabled():
		hint.text = "Choose DLAA or a DLSS quality level to enable frame generation."
	elif key=="sharpness" and not Video.fsr_enabled():
		hint.text = "Select an AMD FSR mode to adjust its sharpness."
	elif key == "size" and Video.values.mode != "Windowed":
		var setting:="Render scale under Quality"
		if Video.temporal():setting="DLSS" if Video.dlss_enabled() else "FSR"
		hint.text = "Fullscreen uses your desktop resolution. Adjust 3D resolution with %s."%setting
	else:
		hint.text = INFO[key][2]

func highlight(btn: Button,active: bool,tab := false) -> void:
	var base := Color("a3ead4") if tab else GOLD
	UI.skin(btn,base if active else Color("123e46"),base if active else Color("3a646a"),
		base.lightened(.1) if active else Color("2c5b62"),25)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		btn.add_theme_color_override(state,INK if active else CREAM)

func switch(tab: String) -> void:
	section = tab
	if is_instance_valid(scene):scene.show_section(section)
	for key in tabs:highlight(tabs[key],section==key,true)
	reset.text = "Reset " + section.to_lower()
	refresh()
	match section:
		"Quality":
			if Video.current_preset()=="Ultra RT":hint.text=PRESET_HINTS["Ultra RT"]
			elif Video.temporal():hint.text=temporal_hint()
			else:hint.text = "Use the arrows to inspect different surfaces." if is_instance_valid(scene) else "Choose a preset or adjust individual settings. Changes appear immediately."
		"Appearance":hint.text = "Choose your style. These settings stay the same across all quality presets."
		_:
			if Video.fsr_available:hint.text="Choose an upscaler for the 3D view. Menus stay at display resolution."
			else:explain("mode")

func temporal_hint() -> String:
	return "%s sets resolution and antialiasing across presets. Adjust it under Display."%("DLSS" if Video.dlss_enabled() else "FSR")

static func sampling_text(view:SubViewport,screen:Vector2i) -> String:
	var pixels:=Vector2i(Vector2(view.size)*view.scaling_3d_scale)
	var aa:String=["AA off","2× MSAA","4× MSAA","8× MSAA"][view.msaa_3d]
	if Video.dlss_enabled() and int(view.scaling_3d_mode)==Video.dlss_mode:
		aa="DLAA" if Video.values.dlss==1 else "DLSS "+INFO.dlss[1][Video.values.dlss]
	elif Video.fsr_enabled() and view.scaling_3d_mode==Viewport.SCALING_3D_MODE_FSR2:
		aa="FSR "+INFO.fsr[1][Video.values.fsr]
	return "3D  %d × %d    ·    %s    ·    Display  %d × %d"%[pixels.x,pixels.y,aa,screen.x,screen.y]

func refresh_sampling() -> void:
	# Only the player's live surface reflects the window's actual sampling.
	# Ignore character cards, the title preview and suspended city views.
	sampling.hide()
	if section!="Appearance" and not is_instance_valid(scene):
		for view in get_tree().get_nodes_in_group("scaled_views"):
			if view is WorldSurface and view.camera_active() and view.get_window()==get_window():
				sampling.text=sampling_text(view.surface,get_window().size)
				sampling.show()
				break
	hint.position.y=644 if sampling.visible else 627
	hint.size.y=72 if sampling.visible else 74
	hint.add_theme_font_size_override("font_size",17 if sampling.visible else 18)

func refresh() -> void:
	refresh_sampling()
	var active := Video.current_preset()
	badge.text = active
	var x:=43
	for preset in presets:
		var button:Button=presets[preset]
		button.visible = section=="Quality" and (preset!="Ultra RT" or Video.hardware_rt)
		if not button.visible:continue
		button.position.x=x
		button.size.x=154 if not Video.hardware_rt else (148 if preset=="Performance" else 115)
		x+=int(button.size.x)+9
		highlight(button,active==preset)
	for key in rows:
		var row: Dictionary = rows[key]
		row.wrap.visible = key in GROUPS[section]
		# These controls share one slot. FSR and DLSS are mutually exclusive.
		if key=="frame_gen" and Video.fsr_enabled():row.wrap.hide()
		if key=="sharpness":
			if not Video.fsr_enabled():row.wrap.hide()
			if rows.has("frame_gen"):row.wrap.position.y=rows.frame_gen.wrap.position.y
		if not row.wrap.visible:continue
		if key in Video.APPEARANCE:
			for i in row.choices.size():
				highlight(row.choices[i],Video.values[key] == Video.VALUES[key][i])
			continue
		var automatic: bool = key in ["scale","aa"] and Video.temporal()
		var locked: bool = automatic or (key == "size" and Video.values.mode != "Windowed") or (key=="frame_gen" and not Video.dlss_enabled()) or (key=="sharpness" and not Video.fsr_enabled())
		if key=="reflections" and Video.reflection_limit==0:locked=true
		row.prev.visible = not locked
		row.next.visible = not locked
		for step in [-1,1]:
			var arrow_button: Button = row.prev if step<0 else row.next
			arrow_button.disabled = locked or next_value(key,step)==null
			arrow_button.modulate.a = .28 if arrow_button.disabled else 1.0
			arrow_button.mouse_default_cursor_shape = CURSOR_ARROW if arrow_button.disabled else CURSOR_POINTING_HAND
		row.value.disabled = row.next.disabled
		row.value.add_theme_color_override("font_disabled_color",DIM if locked else CREAM)
		row.value.mouse_default_cursor_shape = row.next.mouse_default_cursor_shape
		if automatic:
			var tech := "DLSS" if Video.dlss_enabled() else "FSR"
			var ratio: float = Video.RATIOS[Video.values.dlss if Video.dlss_enabled() else Video.values.fsr]
			row.value.text = "%s  ·  %d%%"%[tech,roundi(ratio*100)] if key=="scale" else ("DLAA" if Video.values.dlss==1 else tech)
			continue
		match key:
			"frame_gen":row.value.text="Paused" if Video.generation.paused and Video.values.frame_gen else INFO[key][1][int(Video.values.frame_gen)]
			"size":
				var dims := DisplayServer.screen_get_size(get_window().current_screen) if locked else get_window().size
				row.value.text = "%d × %d"%[dims.x,dims.y]+("  ·  Native" if locked else "")
			"fps":row.value.text = "%d FPS"%Video.values.fps if Video.values.fps else "Unlimited"
			"scale","sharpness":row.value.text = str(Video.values[key])+"%"
			_:row.value.text = INFO[key][1][Video.VALUES[key].find(Video.values[key])]

func select_style(key: String,index: int) -> void:
	Video.values[key] = Video.VALUES[key][index]
	explain(key)
	apply(false)

func next_value(key: String,direction: int) -> Variant:
	if key=="size":
		var size_choices := Video.sizes(get_window())
		var current := get_window().size
		var index := size_choices.bsearch(current,direction<0) - int(direction<0)
		return size_choices[index] if index>=0 and index<size_choices.size() else null
	var choices:=Video.choices(key)
	var index := choices.find(Video.values[key]) + direction
	if key=="show_fps":return choices[posmod(index,choices.size())]
	return choices[index] if index>=0 and index<choices.size() else null

func change(key: String,direction: int) -> void:
	if not rows.has(key) or key in Video.APPEARANCE:return
	if (rows[key].prev if direction<0 else rows[key].next).disabled:return
	var value: Variant = next_value(key,direction)
	if value == null:return
	if key == "size":
		if Video.values.mode != "Windowed":return
		Video.window_size = value
	else:
		Video.values[key] = value
		if key=="frame_gen":Video.generation.paused=false
		if key=="dlss" and Video.dlss_enabled():Video.values.fsr=0
		if key=="fsr" and Video.fsr_enabled():Video.values.dlss=0
		if not Video.dlss_enabled():Video.values.frame_gen=false
	explain(key)
	if key=="show_fps":
		refresh()
		if Video.save()!=OK:hint.text="Couldn’t save display.cfg. This choice applies until you quit."
		return
	apply(key in ["mode","size"])

func restore() -> void:
	match section:
		"Quality":set_preset("High")
		"Appearance":
			Video.reset_appearance()
			hint.text = "Restored fine outlines, high contrast and no rim light."
			apply(false)
		"Display":
			Video.reset_upscaling()
			Video.values.vsync = true
			Video.values.fps = 0
			Video.values.show_fps = false
			Video.values.mode = "Windowed"
			Video.window_size = Vector2i(1440,810)
			hint.text = "Restored windowed mode and VSync with no frame cap."
			apply(true)

func set_preset(preset: String) -> void:
	if preset not in Video.available_presets():return
	Video.preset(preset)
	hint.text = PRESET_HINTS[preset]
	if Video.temporal() and preset in ["Performance","Balanced"]:
		hint.text += " "+temporal_hint()
	apply(false)

func apply(resize_window: bool) -> void:
	if resize_window:Video.apply_window(get_window())
	Video.apply_quality(get_window())
	refresh()
	if resize_window:refresh.call_deferred()
	if Video.save() != OK:hint.text = "These settings only apply until you quit. Couldn’t save display.cfg."

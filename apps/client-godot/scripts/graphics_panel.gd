extends Control
signal dismissed
const UI = preload("res://scripts/atlas_ui.gd")
const Video = preload("res://scripts/video_settings.gd")
const INK := Color("0a3036")
const CREAM := Color("fff5dc")
const DIM := Color("a2cdcb")
const GOLD := Color("ffcc79")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const PRESETS := ["Performance","Balanced","High","Ultra"]
const GROUPS := {
	"Display":["mode","size","vsync","fps","show_fps"],
	"Quality":Video.QUALITY,
	"Appearance":Video.APPEARANCE
}
const INFO := {
	"mode":["Display mode",Video.VALUES.mode,"Fullscreen uses the whole display. Windowed fullscreen lets you switch apps more easily."],
	"size":["Resolution",[],"Choose a window size that fits your desktop."],
	"fps":["Frame cap",[],"A lower cap saves power. VSync can also limit the frame rate."],
	"show_fps":["Show FPS",["Off","On"],"Show the current frame rate in the corner of the screen."],
	"vsync":["VSync",["On","Off"],"Match the monitor’s refresh cycle to reduce tearing."],
	"scale":["Render scale",[],"100% matches the display. Higher settings render extra pixels for finer edges."],
	"dlss":["NVIDIA DLSS",["Off","DLAA","Quality","Balanced","Performance"],"Reconstruct the restaurant at display resolution. DLAA smooths edges at native resolution."],
	"aa":["Antialiasing",["Off","2× MSAA","4× MSAA"],"Smooth the edges of 3D models. Higher settings use more graphics memory."],
	"cel":["Cel shading",["Soft","Classic","High contrast"],"Change the contrast between bands of light and shadow on characters."],
	"ink":["Ink outlines",["Off","Fine","Medium","Bold"],"Trace silhouettes and overlapping objects with dark ink."],
	"rim":["Rim light",["Off","Soft","Bright"],"Catch a sliver of light along hair, clothes and equipment."],
	"sun":["Directional shadows",["Off","Low","High","Ultra"],"Raise the sun’s shadow resolution to keep thin table legs and chair backs in focus."],
	"lamps":["Point lights",["Off","Lights only","With shadows"],"Light the room from overhead fixtures. Local shadows cost more to draw."],
	"rays":["Contact shadows",["Off","Screen space","Fine screen space"],"Trace short rays across visible surfaces. Objects outside the view can’t cast these shadows."],
	"ao":["Ambient occlusion",["Off","Subtle","Deep"],"Darken nearby corners and contact points using the scene’s depth."],
	"surfaces":["Surface detail",["Original","Fine detail","Normal maps","Parallax"],"Add grain, light the grooves with normal maps, or use parallax for extra depth at an angle."],
}
var layout := Control.new()
var card := Panel.new()
var done: Button
var reset: Button
var hint: Label
var badge: Label
var samples: Label
var rows := {}
var presets := {}
var tabs := {}
var section := "Display"
var audio_button: Button
var mixer
var scene
var monitor_time := 0.0
var shade := ColorRect.new()

func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 90
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.place(self,layout,Rect2(0,0,1600,900))
	resized.connect(fit)
	fit()
	UI.place(layout,card,Rect2(807,42,730,816))
	var border := UI.box(Color("0b3038"),Color("407176"),39,2)
	border.shadow_size = 22
	border.shadow_color = Color("04191e72")
	card.add_theme_stylebox_override("panel",border)
	UI.text(card,Rect2(43,21,263,76),"Graphics",48,CREAM,770,HORIZONTAL_ALIGNMENT_LEFT,true)
	audio_button=UI.button(card,Rect2(311,36,131,48),"Sound",open_mixer,18)
	UI.skin(audio_button,Color("214a50"),Color("548185"),Color("38656c"),24)
	audio_button.visible=get_tree().has_group("rro_audio")
	badge = UI.text(card,Rect2(448,37,232,50),"",18,GOLD,740,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in GROUPS.size():
		var name_key: String = GROUPS.keys()[i]
		tabs[name_key] = UI.button(card,Rect2(44+i*216,108,208,52),name_key,switch.bind(name_key),20)
	for i in PRESETS.size():
		var preset: String = PRESETS[i]
		presets[preset] = UI.button(card,Rect2(43+i*163,182,154,48),preset,set_preset.bind(preset),18)
	for group_name in GROUPS:
		for i in GROUPS[group_name].size():
			var key: String = GROUPS[group_name][i]
			if group_name == "Appearance":style_row(key,i)
			else:step_row(key,i,group_name == "Quality")
	if Video.dlss_mode>=0:step_row("dlss",Video.QUALITY.size(),true)
	hint = UI.text(card,Rect2(46,627,638,74),"",18,DIM,530)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reset = UI.button(card,Rect2(44,719,255,59),"Reset display",restore,19)
	UI.skin(reset,INK,Color("548185"),Color("24555d"),30)
	done = UI.button(card,Rect2(315,719,369,59),"Done",close,22)
	UI.primary(done)
	get_window().size_changed.connect(window_changed)

func window_changed() -> void:
	if visible and section == "Display":refresh.call_deferred()

func step_row(key: String, index: int, dense: bool) -> void:
	var row := Control.new()
	var pitch := 48 if Video.dlss_mode>=0 else 54
	var y := 241 + index*pitch if dense else 193 + index*86
	var h := pitch-2 if dense else 60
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

func arrow(row: Control,key: String,signum: int,x: int,h: int) -> Button:
	var b := UI.button(row,Rect2(x,(h-48)*.5,48,48),"",change.bind(key,signum))
	UI.skin(b,Color("214a50"),Color.TRANSPARENT,Color("38656c"),24)
	UI.mark(b,"left" if signum<0 else "right",12,12,24,GOLD)
	return b

func open(preview := true) -> void:
	show()
	shade.color = Color("04191eef") if preview else Color("06203436")
	if preview:
		scene = preload("res://scripts/graphics_preview.gd").new()
		UI.place(layout,scene,Rect2(62,42,710,816))
		samples = scene.samples
	monitor_time = 0.0
	switch("Display")
	tabs[section].grab_focus()

func open_mixer() -> void:
	if is_instance_valid(mixer):return
	mixer=preload("res://scripts/sound_panel.gd").new()
	UI.place(layout,mixer,Rect2(0,0,1600,900))
	mixer.dismissed.connect(close_mixer)

func close_mixer() -> void:
	mixer.queue_free()
	mixer=null
	audio_button.grab_focus()

func close() -> void:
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
	if not visible or not is_instance_valid(samples):return
	monitor_time -= delta
	if monitor_time <= 0:
		var dims := get_viewport().get_texture().get_size()
		samples.text = "%d × %d"%[dims.x,dims.y]
		if Engine.get_frames_per_second() > 1.0:samples.text += "    ·    %d FPS"%roundi(Engine.get_frames_per_second())
		monitor_time = .35

func explain(key: String) -> void:
	if key in ["aa","scale"] and Video.dlss_enabled():
		hint.text = "NVIDIA DLSS controls resolution and antialiasing in the restaurant."
	elif key == "size" and Video.values.mode != "Windowed":
		hint.text = "Both fullscreen modes use your desktop resolution. Change Render scale under Quality to adjust 3D detail."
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
		"Quality":hint.text = "Use First person in the preview to inspect the room up close." if is_instance_valid(scene) else "Choose a preset or adjust individual settings."
		"Appearance":hint.text = "Choose your style. These settings stay the same across all quality presets."
		_:explain("mode")

func refresh() -> void:
	var active := Video.current_preset()
	badge.text = active+" quality"
	for preset in presets:
		presets[preset].visible = section == "Quality"
		if section == "Quality":highlight(presets[preset],active==preset)
	for key in rows:
		var row: Dictionary = rows[key]
		row.wrap.visible = key in GROUPS[section] or (key=="dlss" and section=="Quality")
		if not row.wrap.visible:continue
		if key in Video.APPEARANCE:
			for i in row.choices.size():
				highlight(row.choices[i],Video.values[key] == Video.VALUES[key][i])
			continue
		var automatic: bool = key in ["scale","aa"] and Video.dlss_enabled()
		var locked: bool = automatic or (key == "size" and Video.values.mode != "Windowed")
		row.prev.visible = not locked
		row.next.visible = not locked
		row.value.disabled = locked
		row.value.mouse_default_cursor_shape = CURSOR_ARROW if locked else CURSOR_POINTING_HAND
		if automatic:
			row.value.text = "Native" if key=="scale" and Video.values.dlss==1 else ("DLAA" if Video.values.dlss==1 else "DLSS")
			continue
		match key:
			"size":
				var dims := DisplayServer.screen_get_size(get_window().current_screen) if locked else get_window().size
				row.value.text = "%d × %d"%[dims.x,dims.y]+("  ·  Native" if locked else "")
			"fps":row.value.text = "%d FPS"%Video.values.fps if Video.values.fps else "Unlimited"
			"scale":row.value.text = str(Video.values.scale)+"%"
			_:row.value.text = INFO[key][1][Video.VALUES[key].find(Video.values[key])]

func select_style(key: String,index: int) -> void:
	Video.values[key] = Video.VALUES[key][index]
	explain(key)
	apply(false)

func change(key: String,direction: int) -> void:
	var window := get_window()
	if key == "size":
		if Video.values.mode != "Windowed":return
		var sizes := Video.sizes(window)
		var index := sizes.find(window.size)
		if index == -1:
			index = sizes.bsearch(window.size) - (1 if direction>0 else 0)
		Video.window_size = sizes[posmod(index+direction,sizes.size())]
	else:
		var pool: Array = Video.VALUES[key]
		Video.values[key] = pool[posmod(pool.find(Video.values[key])+direction,pool.size())]
	explain(key)
	apply(key in ["mode","size"])

func restore() -> void:
	match section:
		"Quality":set_preset("High")
		"Appearance":
			Video.reset_appearance()
			hint.text = "Restored fine outlines, classic cel shading and soft rim light."
			apply(false)
		"Display":
			Video.values.vsync = true
			Video.values.fps = 0
			Video.values.show_fps = false
			Video.values.mode = "Windowed"
			Video.window_size = Vector2i(1440,810)
			hint.text = "Restored windowed mode and VSync with no frame cap."
			apply(true)

func set_preset(preset: String) -> void:
	Video.preset(preset)
	hint.text = {
		"Performance":"Fewer pixels and simpler lighting for a faster frame rate.",
		"Balanced":"Native resolution, 2× MSAA and fine surface textures.",
		"High":"Native resolution, 4× MSAA, normal maps and contact shadows.",
		"Ultra":"150% render scale, 4× MSAA and parallax for depth up close. Best on a powerful GPU."
	}[preset]
	apply(false)

func apply(resize_window: bool) -> void:
	if resize_window:Video.apply_window(get_window())
	Video.apply_quality(get_window())
	refresh()
	if resize_window:refresh.call_deferred()
	if Video.save() != OK:hint.text = "These settings only apply until you quit. Couldn’t save display.cfg."

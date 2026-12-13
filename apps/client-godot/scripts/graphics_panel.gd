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
	"Display":["mode","size","fps","vsync"],
	"Cel shading":["scale","aa","cel","ink","rim"],
	"Lighting":["sun","lamps","rays","ao"]
}
const INFO := {
	"mode":["Display mode",Video.VALUES.mode,"Fullscreen uses your monitor’s native resolution. Borderless lets you switch apps more easily."],
	"size":["Resolution",[],"Choose a window size that fits your desktop."],
	"fps":["Frame limit",[],"A lower cap saves power. VSync can also limit the frame rate."],
	"vsync":["VSync",["On","Off"],"Match the monitor’s refresh cycle to reduce tearing."],
	"scale":["Render scale",[],"100% matches the display. Higher settings render extra pixels for finer edges."],
	"aa":["Antialiasing",["Off","2× MSAA","4× MSAA"],"Smooth the edges of 3D models. Higher settings use more graphics memory."],
	"cel":["Cel shading",["Soft","Classic","High contrast"],"Change the contrast between bands of light and shadow on characters."],
	"ink":["Ink outlines",["Off","Fine","Medium","Bold"],"Trace silhouettes and overlapping objects with dark ink."],
	"rim":["Rim light",["Off","Soft","Bright"],"Catch a sliver of light along hair, clothes and equipment."],
	"sun":["Sun shadows",["Off","Low","High","Ultra"],"More detail preserves thin shadows under tables and chairs."],
	"lamps":["Point lights",["Off","Lights only","With shadows"],"Light the room from overhead fixtures. Local shadows cost more to draw."],
	"rays":["Ray-traced shadows",["Off","Screen space","Fine screen space"],"Trace short rays against visible surfaces. Hidden objects can’t cast these contact shadows."],
	"ao":["Ambient occlusion",["Off","Subtle","Deep"],"Darken nearby corners and contact points using the scene’s depth."],
}
var layout := Control.new()
var card := Panel.new()
var done: Button
var hint: Label
var badge: Label
var samples: Label
var rows := {}
var presets := {}
var tabs := {}
var section := "Display"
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
	UI.text(card,Rect2(43,21,445,76),"Graphics",48,CREAM,770,HORIZONTAL_ALIGNMENT_LEFT,true)
	badge = UI.text(card,Rect2(448,37,232,50),"",18,GOLD,740,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in PRESETS.size():
		var preset: String = PRESETS[i]
		presets[preset] = UI.button(card,Rect2(43+i*163,113,154,51),preset,set_preset.bind(preset),18)
	for i in GROUPS.size():
		var name_key: String = GROUPS.keys()[i]
		tabs[name_key] = UI.button(card,Rect2(44+i*216,193,208,49),name_key,switch.bind(name_key),20)
	for group_name in GROUPS:
		for i in GROUPS[group_name].size():
			var key: String = GROUPS[group_name][i]
			var row := Control.new()
			UI.place(card,row,Rect2(45,264+i*73,640,70))
			UI.text(row,Rect2(0,0,295,68),INFO[key][0],21,CREAM,630)
			UI.block(row,Rect2(0,68,638,1),Color("32575c"))
			var prev := arrow(row,key,-1,299)
			var next := arrow(row,key,1,590)
			var value := UI.button(row,Rect2(349,6,239,54),"",change.bind(key,1),20)
			UI.skin(value,Color.TRANSPARENT,Color.TRANSPARENT,Color("204b53"),25)
			row.mouse_entered.connect(explain.bind(key))
			for btn in [prev,value,next]:
				btn.focus_entered.connect(explain.bind(key))
				btn.mouse_entered.connect(explain.bind(key))
			rows[key] = {"wrap":row,"value":value,"prev":prev,"next":next}
	hint = UI.text(card,Rect2(46,627,638,74),"",18,DIM,530)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var reset := UI.button(card,Rect2(44,719,255,59),"Restore defaults",restore,19)
	UI.skin(reset,INK,Color("548185"),Color("24555d"),30)
	done = UI.button(card,Rect2(315,719,369,59),"Done",close,22)
	UI.primary(done)

func fit() -> void:
	layout.scale = Vector2.ONE * minf(size.x/1600.0,size.y/900.0)
	layout.position = (size - layout.size*layout.scale)*.5

func arrow(row: Control,key: String,signum: int,x: int) -> Button:
	var b := UI.button(row,Rect2(x,10,48,48),"",change.bind(key,signum))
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

func close() -> void:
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
		var dims := get_window().size
		samples.text = "%d × %d"%[dims.x,dims.y]
		if Engine.get_frames_per_second() > 1.0:samples.text += "    ·    %d FPS"%roundi(Engine.get_frames_per_second())
		monitor_time = .35

func explain(key: String) -> void:
	if key == "size" and Video.values.mode != "Windowed":
		hint.text = "Use Render scale under Cel shading to change the 3D resolution in fullscreen."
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
	for key in tabs:highlight(tabs[key],section==key,true)
	refresh()
	explain(GROUPS[section][0])

func refresh() -> void:
	var active := Video.current_preset()
	badge.text = active if active=="Custom" else active+" preset"
	for preset in presets:highlight(presets[preset],active==preset)
	for key in rows:
		var row: Dictionary = rows[key]
		row.wrap.visible = key in GROUPS[section]
		if not row.wrap.visible:continue
		var locked: bool = key == "size" and Video.values.mode != "Windowed"
		row.prev.visible = not locked
		row.next.visible = not locked
		row.value.disabled = locked
		match key:
			"size":
				var dims := get_window().size
				row.value.text = "%d × %d"%[dims.x,dims.y]+("  ·  Native" if locked and dims==DisplayServer.screen_get_size(get_window().current_screen) else "")
			"fps":row.value.text = "%d FPS"%Video.values.fps if Video.values.fps else "Unlimited"
			"scale":row.value.text = str(Video.values.scale)+"%"
			_:row.value.text = INFO[key][1][Video.VALUES[key].find(Video.values[key])]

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
	Video.preset("High")
	Video.values.vsync = true
	Video.values.fps = 0
	Video.values.mode = "Windowed"
	Video.window_size = Vector2i(1440,810)
	hint.text = "Restored High quality and the default window."
	apply(true)

func set_preset(preset: String) -> void:
	Video.preset(preset)
	hint.text = {
		"Performance":"Fewer pixels and simpler lighting for a faster frame rate.",
		"Balanced":"Native pixels, 2× MSAA and a smaller shadow map.",
		"High":"Native pixels, fine ink, 4× MSAA and screen-space contact shadows.",
		"Ultra":"150% render scale, 4× MSAA and the most detailed shadows. Best on a powerful GPU."
	}[preset]
	apply(false)

func apply(resize_window: bool) -> void:
	if resize_window:Video.apply_window(get_window())
	Video.apply_quality(get_window())
	refresh()
	if resize_window:refresh.call_deferred()
	if Video.save() != OK:hint.text = "These settings only apply until you quit. Couldn’t save display.cfg."

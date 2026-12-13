extends Control

signal play_requested

const UI = preload("res://scripts/atlas_ui.gd")
const ART = preload("res://assets/ui/title.png")
const CONFIG := "user://display.cfg"
const FRAME_LIMITS := [0, 30, 60, 120, 144]
const GOLD := Color("ffcb76")
const CREAM := Color("fff5d9")
const INK := Color("092c32")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const DESIGN := Vector2(1600, 900)

var layout := Control.new()
var menu := Control.new()
var settings := Control.new()
var play: Button
var options: Button
var discord: Button
var back: Button
var display_mode: Button
var frame_limit: Button
var sync: Button
var notice: Label
var preferences := ConfigFile.new()

func setup(version: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var artwork := TextureRect.new()
	artwork.texture = ART
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(artwork)
	artwork.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.place(self, layout, Rect2(Vector2.ZERO, DESIGN))
	resized.connect(fit)
	fit()
	build_logo()
	UI.place(layout, menu, Rect2(108, 414, 364, 348))
	play = action(menu, 0, "Play", begin, "play", true)
	options = action(menu, 92, "Options", show_options, "sliders")
	discord = action(menu, 171, "Discord", Callable(), "chat")
	discord.disabled = true
	discord.focus_mode = FOCUS_NONE
	discord.mouse_default_cursor_shape = CURSOR_ARROW
	discord.add_theme_color_override("font_disabled_color", Color("9bb3b6"))
	UI.text(discord, Rect2(232, 0, 104, 64), "Coming soon", 15, Color("9bb3b6"), 580, HORIZONTAL_ALIGNMENT_RIGHT)
	action(menu, 250, "Quit", get_tree().quit, "exit")
	notice = UI.text(layout, Rect2(10, 790, 560, 42), "", 18, GOLD, 600, CENTER)
	UI.text(layout, Rect2(65, 834, 450, 32), "v" + version, 15, Color("95aeb1"), 560, CENTER, false, 1)
	build_options()
	play.grab_focus()

func fit() -> void:
	var ratio := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	layout.scale = Vector2.ONE * ratio
	layout.position = (size - DESIGN * ratio) * .5

class Crest:
	extends Control
	func _draw() -> void:
		var ink := Color("ffcb76")
		draw_arc(Vector2(40, 42), 24, PI, TAU, 54, ink, 3.5, true)
		draw_arc(Vector2(40, 42), 17, PI * 1.08, PI * 1.36, 25, ink, 2.5, true)
		draw_line(Vector2(40, 10), Vector2(40, 17), ink, 3.5, true)
		draw_line(Vector2(34, 10), Vector2(46, 10), ink, 4, true)
		draw_line(Vector2(9, 43), Vector2(71, 43), ink, 4, true)
		draw_line(Vector2(16, 50), Vector2(64, 50), ink, 2.5, true)
		for star in [Vector3(65, 12, 9), Vector3(12, 22, 6)]:
			var path := PackedVector2Array()
			for i in 8:
				var ray: Vector2 = Vector2.RIGHT.rotated(i * PI / 4) * star.z
				path.append(Vector2(star.x, star.y) + ray * (.32 if i % 2 else 1.0))
			draw_colored_polygon(path, ink)

func build_logo() -> void:
	UI.place(layout, Crest.new(), Rect2(250, 52, 80, 58))
	var rush := UI.text(layout, Rect2(46, 91, 376, 152), "Rush", 131, CREAM, 870, CENTER, true, -5)
	var amp := UI.text(layout, Rect2(407, 118, 106, 126), "&", 92, GOLD, 760, CENTER, true)
	var revenue := UI.text(layout, Rect2(8, 200, 558, 137), "Revenue", 111, CREAM, 860, CENTER, true, -5)
	for label in [rush, amp, revenue]:
		label.add_theme_color_override("font_shadow_color", Color("02232be6"))
		label.add_theme_constant_override("shadow_offset_x", 2)
		label.add_theme_constant_override("shadow_offset_y", 5)
	UI.text(layout, Rect2(173, 324, 242, 44), "ONLINE", 22, GOLD, 800, CENTER, false, 9)
	for x in [106, 378]:
		UI.block(layout, Rect2(x, 345, 96, 2), Color("eab86fa6"))
		var gem := UI.block(layout, Rect2(x + 44, 342, 8, 8), GOLD)
		gem.pivot_offset = Vector2(4, 4)
		gem.rotation = PI / 4

func action(parent: Control, y: int, caption: String, handler: Callable, symbol: String, primary := false) -> Button:
	var radius := 38 if primary else 32
	var h := radius * 2
	var btn := UI.button(parent, Rect2(0, y, parent.size.x, h), caption, handler if handler.is_valid() else noop, 31 if primary else 24)
	var edge := Color("ffe1a8") if primary else Color("5d8990")
	var fill := GOLD if primary else Color("10343be8")
	var tint := INK if primary else CREAM
	UI.skin(btn, fill, edge, Color("ffdf98") if primary else Color("21505a"), radius)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		btn.add_theme_color_override(state, tint)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := btn.get_theme_stylebox(state)
		style.content_margin_left = 88
		style.content_margin_right = 18
	var focus := UI.box(Color.TRANSPARENT, CREAM, radius + 5, 2)
	focus.set_expand_margin_all(5)
	btn.add_theme_stylebox_override("focus", focus)
	if symbol != "":
		UI.mark(btn, symbol, 32, radius - 13, 26, INK if primary else (GOLD if handler.is_valid() else Color("9bb3b6")))
	if primary:
		UI.mark(btn, "right", parent.size.x - 57, radius - 12, 24, INK)
	return btn

func noop() -> void:
	pass

func begin() -> void:
	if play.disabled:return
	play.disabled = true
	options.disabled = true
	play.text = "Connecting…"
	notice.text = ""
	play_requested.emit()

func retry(message: String) -> void:
	play.disabled = false
	options.disabled = false
	play.text = "Play"
	notice.text = message
	play.grab_focus()

func build_options() -> void:
	UI.place(layout, settings, Rect2(86, 389, 408, 400))
	settings.hide()
	UI.text(settings, Rect2(0, 0, 408, 48), "Options", 34, CREAM, 720, CENTER, true)
	display_mode = setting(66, "Display", toggle_window)
	frame_limit = setting(144, "Frame limit", cycle_limit)
	sync = setting(222, "VSync", toggle_sync)
	back = action(settings, 310, "Back", show_menu, "left")
	if preferences.load(CONFIG) == OK:
		var fps := int(preferences.get_value("display", "fps", 0))
		if fps in FRAME_LIMITS:Engine.max_fps = fps
		get_window().mode = Window.MODE_FULLSCREEN if preferences.get_value("display", "fullscreen", false) else Window.MODE_WINDOWED
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if preferences.get_value("display", "vsync", true) else DisplayServer.VSYNC_DISABLED)

func setting(y: int, caption: String, handler: Callable) -> Button:
	var btn := action(settings, y, "", handler, "")
	btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := btn.get_theme_stylebox(state)
		style.content_margin_left = 0
		style.content_margin_right = 50
	UI.text(btn, Rect2(27, 0, 154, 64), caption, 20, Color("c2dcda"), 580)
	UI.mark(btn, "right", 365, 21, 22, GOLD)
	return btn

func show_options() -> void:
	notice.text = ""
	menu.hide()
	settings.show()
	refresh()
	display_mode.grab_focus()

func show_menu() -> void:
	notice.text = ""
	settings.hide()
	menu.show()
	options.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if settings.visible and event.is_action_pressed("ui_cancel"):
		show_menu()
		get_viewport().set_input_as_handled()

func toggle_window() -> void:
	get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	refresh(true)

func cycle_limit() -> void:
	Engine.max_fps = FRAME_LIMITS[(FRAME_LIMITS.find(Engine.max_fps) + 1) % FRAME_LIMITS.size()]
	refresh(true)

func toggle_sync() -> void:
	var enabled := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if enabled else DisplayServer.VSYNC_ENABLED)
	refresh(true)

func refresh(save := false) -> void:
	var fullscreen := get_window().mode == Window.MODE_FULLSCREEN
	var vsync := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	display_mode.text = "Fullscreen" if fullscreen else "Windowed"
	frame_limit.text = "%d FPS" % Engine.max_fps if Engine.max_fps else "Unlimited"
	sync.text = "On" if vsync else "Off"
	if save:
		preferences.set_value("display", "fullscreen", fullscreen)
		preferences.set_value("display", "fps", Engine.max_fps)
		preferences.set_value("display", "vsync", vsync)
		if preferences.save(CONFIG) != OK:notice.text = "Couldn’t save display settings."

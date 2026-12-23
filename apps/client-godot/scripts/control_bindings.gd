extends RefCounted
## Keyboard shortcuts use physical positions, just like movement. Map only gameplay
## input, leaving text entry, OS shortcuts and the engine's UI navigation intact.
const FILE := "user://controls.cfg"
const ACTIONS := {
	KEY_W:["move_up","Forward / accelerate"],
	KEY_S:["move_down","Back / brake"],
	KEY_A:["move_left","Move / steer left"],
	KEY_D:["move_right","Move / steer right"],
	KEY_SHIFT:["sprint","Sprint / boost"],
	KEY_E:["interact","Interact / confirm / turn right"],
	KEY_F:["use","Use / sit / auto drive"],
	KEY_Q:["turn_left","Turn view left"],
	KEY_B:["build","Build / choose bike"],
	KEY_X:["store","Store item"],
	KEY_C:["character","Character"],
	KEY_I:["inventory","Inventory"],
	KEY_P:["phone","Phone / tablet"],
	KEY_N:["notes","Notes / end ride"],
	KEY_M:["map","Map / dining menu"],
	KEY_V:["destination","Destination / home view"],
	KEY_L:["headlights","Headlights"],
	KEY_G:["garage","Garage / group up"],
	KEY_T:["toggle_tasks","Training / test drive"],
	KEY_R:["rotate_build_item","Call server / pack clothing"],
}
const ARROWS := {KEY_W:KEY_UP,KEY_S:KEY_DOWN,KEY_A:KEY_LEFT,KEY_D:KEY_RIGHT}
static var keys := {}
static var actions := {}
static var hints := {}
static var tokens := RegEx.create_from_string("\\b(?:WASD|Shift|[ECIPMNVFLGTBQXR])\\b")

static func allowed(key:int) -> bool:
	# Y answers ride invitations, F8 mutes and F12 is reserved for diagnostics.
	return (key>=KEY_A and key<=KEY_Z and key!=KEY_Y) or (key>=KEY_F1 and key<=KEY_F7) or key==KEY_SHIFT

static func physical(event:InputEventKey) -> int:
	return event.physical_keycode if event.physical_keycode else event.keycode

static func code(event:InputEventKey) -> int:
	var key:=physical(event)
	if actions.is_empty():return key
	# An abandoned default must not trigger a second shortcut.
	return actions.get(key,KEY_NONE if ACTIONS.has(key) else key)

static func held(action:int) -> bool:
	return Input.is_physical_key_pressed(keys.get(action,action))

static func label(key:int) -> String:
	if DisplayServer.get_name()!="headless":
		var localized:=DisplayServer.keyboard_get_keycode_from_physical(key as Key)
		if localized!=KEY_NONE:key=localized
	return OS.get_keycode_string(key as Key)

static func shortcut(action:int) -> String:
	return label(keys.get(action,action))

# Only pass static shortcut templates here, never names or other player text.
# Replace all matches in one pass so swapping two keys cannot change a hint twice.
static func hint(template:String) -> String:
	if not hints.has(template):
		var result:=""
		var start:=0
		for token in tokens.search_all(template):
			result+=template.substr(start,token.get_start()-start)
			var word:=token.get_string()
			if word=="WASD":
				for key in [KEY_W,KEY_A,KEY_S,KEY_D]:result+=shortcut(key)
			else:result+=shortcut(KEY_SHIFT if word=="Shift" else word.unicode_at(0))
			start=token.get_end()
		hints[template]=result+template.substr(start)
	return hints[template]

static func track(control:Control,template:String) -> void:
	control.set_meta("key_template",template)
	control.add_to_group("rro_key_hints")
	control.set("text",hint(template))

static func defaults() -> Dictionary:
	var result:={}
	for action in ACTIONS:result[action]=action
	return result

static func valid(mapping:Dictionary) -> bool:
	var assigned:={}
	for action in ACTIONS:
		var key=mapping.get(action)
		if not key is int or not allowed(key) or assigned.has(key):return false
		if key==KEY_SHIFT and action!=KEY_SHIFT:return false
		assigned[key]=true
	return mapping.size()==ACTIONS.size()

static func load_saved(path:=FILE) -> void:
	var config:=ConfigFile.new()
	var mapping:=defaults()
	if config.load(path)==OK:
		for action in ACTIONS:mapping[action]=config.get_value("keys",ACTIONS[action][0],action)
	apply(mapping if valid(mapping) else defaults())

static func save(mapping:Dictionary,path:=FILE) -> Error:
	if not valid(mapping):return ERR_INVALID_DATA
	var config:=ConfigFile.new()
	for action in ACTIONS:config.set_value("keys",ACTIONS[action][0],mapping[action])
	var error:=config.save(path)
	if error==OK:apply(mapping)
	return error

static func apply(mapping:Dictionary) -> void:
	keys=mapping.duplicate()
	actions.clear()
	hints.clear()
	for action in ACTIONS:
		var id:StringName=ACTIONS[action][0]
		actions[keys[action]]=action
		if not InputMap.has_action(id):InputMap.add_action(id)
		# Preserve non-keyboard mappings and keep the arrow keys as alternates.
		if Input.is_action_pressed(id):Input.action_release(id)
		for old in InputMap.action_get_events(id):
			if old is InputEventKey:InputMap.action_erase_event(id,old)
		var mapped:=InputEventKey.new()
		mapped.physical_keycode=keys[action]
		InputMap.action_add_event(id,mapped)
		if ARROWS.has(action):
			var arrow:=InputEventKey.new()
			arrow.physical_keycode=ARROWS[action]
			InputMap.action_add_event(id,arrow)
	var tree:=Engine.get_main_loop() as SceneTree
	if tree:
		for control in tree.get_nodes_in_group("rro_key_hints"):
			control.set("text",hint(control.get_meta("key_template")))

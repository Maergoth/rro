extends Node3D
const Library = preload("res://library.gd")
const Work = preload("res://work.gd")
const WIDTH := 344.0
const INK := Color("#173d37")
const PAPER := Color("#fffaf0")
const GOLD := Color("#efbf70")
const TEAL := Color("#21564a")
const SOFT := Color("#586e63")
const LIGHT := Color("#dce7d9")
var lib = Library.new()
var lens := Camera3D.new()
var space := Node3D.new()
var selected := "F132"
var menu := OptionButton.new()
var lookup := LineEdit.new()
var items := ItemList.new()
var person := OptionButton.new()
var colors := OptionButton.new()
var deck := OptionButton.new()
var heading := Label.new()
var caption := Label.new()
var info := Label.new()
var controls := HBoxContainer.new()
var state_label := Label.new()
var pause_button: Button
var angle := PI / 4
var center := Vector3(0, .81, 0)
var zoom := 1.0
var extent := 4.6
var hero := false
var paused := false
var pose := "Service"
var slot := 3
var timer := 4.45
var avatar: Node3D
var piece: Node3D
var meta: Dictionary
var companions := []
var back_wall := []
var side_wall := []
var current_code := "C001"
var dragging := false
var loading := false
var fullscreen_art := false
var gui := CanvasLayer.new()
var proof := ""
var clock_mode := "Loop"
var comparison := preload("res://compare.gd").new()
var action := ""
var work: Node3D

func style(col: Color, radius := 9) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.content_margin_left = 13
	s.content_margin_right = 13
	s.content_margin_top = 7
	s.content_margin_bottom = 7
	return s

func font(label: Label, text: String, size: int, color: Color, serif := false) -> Label:
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if serif:
		var face := SystemFont.new()
		face.font_names = ["Georgia", "Cambria", "DejaVu Serif"]
		face.font_weight = 700
		label.add_theme_font_override("font", face)
	return label

func skin(b: Button, lit := false) -> void:
	for key in ["normal","hover","pressed","focus","disabled"]:
		var fill := (GOLD if lit else TEAL) if key == "normal" else (Color("#f2cd91") if lit else Color("#317663"))
		b.add_theme_stylebox_override(key,style(fill))
	for key in ["font_color","font_pressed_color","font_hover_color","font_focus_color"]:
		b.add_theme_color_override(key, INK if lit else PAPER)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",16)
	b.custom_minimum_size.y = 40
	b.focus_mode = Control.FOCUS_NONE

func button(parent: Control, label: String, action: Callable, lit := false) -> Button:
	var b := Button.new()
	b.text = label
	skin(b,lit)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func option(parent: Control, node: OptionButton, labels: Array, picked: Callable) -> void:
	skin(node)
	node.fit_to_longest_item = false
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s in labels:
		node.add_item(s)
	node.item_selected.connect(picked)
	parent.add_child(node)

func build_ui() -> void:
	var layer := gui
	add_child(layer)
	var back := Panel.new()
	layer.add_child(back)
	back.add_theme_stylebox_override("panel",style(PAPER,0))
	back.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	back.offset_right = WIDTH
	var rail := VBoxContainer.new()
	back.add_child(rail)
	rail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rail.offset_left = 20
	rail.offset_right = -20
	rail.offset_top = 23
	rail.offset_bottom = -23
	rail.add_theme_constant_override("separation",8)
	rail.add_child(font(Label.new(),"RUSH  &  REVENUE     /     3D",14,Color("#aa4d32")))
	rail.add_child(font(Label.new(),"Model studio",32,INK,true))
	var start:=HBoxContainer.new()
	rail.add_child(start)
	button(start,"Dining scene",rehearse,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button(start,"Creator",func():get_tree().change_scene_to_file("res://fitting.tscn")).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var views:=HBoxContainer.new()
	rail.add_child(views)
	button(views,"Compare tiers",func():comparison.open(selected)).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button(views,"Game angle",func():open_creator_view(3),true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button(rail,"Restaurant supply  ·  Fleet & equipment",func():get_tree().change_scene_to_file("res://supplier.tscn"))
	var shortcuts:=HBoxContainer.new()
	rail.add_child(shortcuts)
	button(shortcuts,"Kitchen actions",demo_work,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button(shortcuts,"Tongs",func():demo_work("T001")).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	option(rail,menu,["All %d models"%lib.index.size(),"Seating","Furniture","Inventory","Construction","Props & symbols","Crew","Work stations"],func(_i):refresh_list())
	lookup.placeholder_text = "Find a model or ID"
	lookup.add_theme_stylebox_override("normal",style(LIGHT))
	lookup.add_theme_stylebox_override("focus",style(Color("#cadfce")))
	lookup.add_theme_color_override("font_color",INK)
	lookup.add_theme_color_override("font_placeholder_color",SOFT)
	lookup.add_theme_color_override("caret_color",INK)
	lookup.custom_minimum_size.y = 42
	lookup.clear_button_enabled = true
	rail.add_child(lookup)
	lookup.text_changed.connect(func(_t):refresh_list())
	lookup.text_submitted.connect(func(_t):
		if items.item_count:
			pick(0)
			lookup.release_focus())
	items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	items.add_theme_stylebox_override("panel",style(PAPER,0))
	items.add_theme_stylebox_override("selected",style(LIGHT))
	items.add_theme_stylebox_override("selected_focus",style(LIGHT))
	items.add_theme_stylebox_override("hovered",style(Color("#efe9d8")))
	items.add_theme_color_override("font_color",INK)
	items.add_theme_color_override("font_selected_color",INK)
	items.add_theme_color_override("font_hovered_color",INK)
	items.add_theme_color_override("font_hovered_selected_color",INK)
	items.add_theme_constant_override("v_separation",13)
	items.add_theme_font_size_override("font_size",15)
	rail.add_child(items)
	items.item_selected.connect(pick)
	rail.add_child(font(info,"",14,SOFT))
	rail.add_child(font(Label.new(),"CAST  /  UNIFORM",13,SOFT))
	var cast := []
	for k in lib.index:
		if k.begins_with("C"):
			cast.append(lib.index[k].name)
	option(rail,person,cast,func(i):
		current_code="C%03d"%(i+1)
		if selected.begins_with("C"):selected=current_code
		rebuild())
	option(rail,colors,lib.data.palettes.map(func(p):return str(p.id).capitalize()),func(_i):rebuild())
	rail.add_child(font(Label.new(),"FLOOR MATERIAL",13,SOFT))
	var tiles := []
	for i in 12: tiles.append(lib.index["B%03d"%(i+1)].name)
	option(rail,deck,tiles,func(_i):rebuild())
	deck.select(4)
	var banner := VBoxContainer.new()
	layer.add_child(banner)
	banner.position=Vector2(WIDTH+32,29)
	banner.add_child(font(caption,"",14,GOLD))
	banner.add_child(font(heading,"",31,PAPER,true))
	var footer := VBoxContainer.new()
	layer.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	footer.offset_left=WIDTH+32
	footer.offset_top=-102
	footer.offset_bottom=-27
	footer.add_theme_constant_override("separation",8)
	state_label.add_theme_stylebox_override("normal",style(Color("#113732ef")))
	footer.add_child(font(state_label,"",16,PAPER))
	controls.add_theme_constant_override("separation",8)
	footer.add_child(controls)
	refresh_list()

func refresh_list() -> void:
	items.clear()
	var k := menu.get_item_text(menu.selected)
	var q := lookup.text.strip_edges().to_lower().replace("-"," ")
	for key in lib.index:
		var m: Dictionary = lib.index[key]
		if menu.selected == 1 and m.get("seats",[]).is_empty():continue
		if menu.selected==7 and Work.for_key(key).is_empty():continue
		if menu.selected > 1 and menu.selected!=7 and m.kind != k:continue
		var second: bool = key.ends_with("-alt")
		var desc: String = m.code + (" B" if second else "") + "   " + m.name
		var haystack := str(desc," ",m.id," ",m.category," ",m.get("variant","")," ",m.key).to_lower().replace("-"," ")
		var show := true
		for word in q.split(" ",false):
			if not word in haystack:show=false
		if show:
			var pos := items.add_item(desc)
			items.set_item_metadata(pos,key)
			items.set_item_tooltip(pos,desc)
			if key == selected and not hero:items.select(pos)
	info.text = str(items.item_count)+" models   /   B marks a second design"

func pick(i: int) -> void:
	if i < 0 or i >= items.item_count:return
	pick_key(items.get_item_metadata(i))

func pick_key(key: String) -> void:
	selected=key
	action=""
	if menu.selected==7 and not Work.for_key(key).is_empty():action=Work.for_key(key)[0]
	hero=false
	slot=0
	timer=4.5
	paused=false
	clock_mode="Loop"
	zoom=1
	angle=PI/4
	if action!="":angle=1.02 if action=="Till" else 2.33
	if selected.begins_with("C"):
		current_code=selected
		person.select(int(selected.substr(1))-1)
	refresh_list()
	rebuild()

func demo_work(code: String="I028") -> void:
	menu.select(7)
	lookup.clear()
	current_code="C010"
	person.select(9)
	pick_key(code)
	timer=0.0

func cycle_action() -> void:
	var options:=Work.for_key(selected)
	var next:=options.find(action)+1
	action=options[next] if next<options.size() else ""
	timer=0.0
	paused=false
	zoom=1.0
	angle=(1.02 if action=="Till" else 2.33) if action!="" else PI/4
	rebuild()

func open_creator_view(view: int) -> void:
	get_tree().set_meta("creator_view",view)
	get_tree().change_scene_to_file("res://fitting.tscn")

func rehearse() -> void:
	action=""
	hero=true
	slot=3
	timer=0
	paused=false
	clock_mode="Loop"
	selected="F054"
	angle=PI/4
	zoom=1.0
	items.deselect_all()
	rebuild()

func add_model(key: String, where := Vector3.ZERO, yaw := 0.0) -> Node3D:
	var obj: Node3D = lib.instantiate(key)
	space.add_child(obj)
	obj.position=where
	obj.rotation.y=yaw
	return obj

func cast_member(key: String, palette: int, kit: Array) -> Node3D:
	var who := add_model(key)
	lib.tint(who,palette)
	for item in kit:
		lib.attach(who,item)
	return who

func block(xyz: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var base := MeshInstance3D.new()
	var box := BoxMesh.new()
	var surface := StandardMaterial3D.new()
	surface.albedo_color=color
	box.size=size
	base.mesh=box
	base.material_override=surface
	base.position=xyz
	space.add_child(base)
	return base

func floor_set(w: int, d: int) -> void:
	for i in w:
		for j in d:
			var id := 8 if hero and j==0 else deck.selected+1
			add_model("B%03d"%id, Vector3((i-w*.5+.5)*.5,0,-(j-d*.5+.5)*.5))
	block(Vector3(0,-.088,0),Vector3(.5*w+.06,.10,.5*d+.06),INK)
	block(Vector3(0,-.149,0),Vector3(.5*w+.063,.024,.5*d+.063),GOLD)

func restaurant() -> void:
	for i in 10:
		back_wall.append(add_model("B013" if i in [0,1,2,8,9] else "B016",Vector3(i*.5-2.25,0,-1.98)))
	for j in 8:
		side_wall.append(add_model("B031" if j in [1,2,5,6] else "B028",Vector3(-2.485,0,-j*.5+1.75),PI*.5))
	back_wall.append(block(Vector3(0,2.125,-1.97),Vector3(5.07,.085,.131),INK))
	side_wall.append(block(Vector3(-2.482,2.125,0),Vector3(.13,.085,4.07),INK))
	add_model("F015",Vector3(-1.94,0,-1.34),.27)
	back_wall.append(add_model("F014",Vector3(1.49,.116,-1.614)))
	add_model("F007",Vector3(1.537,0,-1.37))
	add_model("F204",Vector3(-1.903,0,1.312))
	add_model("F204",Vector3(2.10,0,1.64))
	add_model("F005",Vector3(-1.792,0,.362),PI/2)
	add_model("F203",Vector3(.124,0,-1.546))
	var server := cast_member("C007",0,["I003","I017","I019"])
	server.position=Vector3(1.537,0,-.329)
	server.rotation.y=-.78
	companions.append([server,"Idle"])
	for record in [["C002",2,0],["C004",1,2]]:
		var visitor := cast_member(record[0],record[1],[])
		lib.place_guest(piece,meta,visitor,record[2],1.0)
		companions.append([visitor,"Seated"])

func rebuild() -> void:
	loading=true
	for child in space.get_children():child.free()
	work=null
	avatar=null
	piece=null
	companions.clear()
	back_wall.clear()
	side_wall.clear()
	meta=lib.index[selected]
	var is_seat: bool=not meta.get("seats",[]).is_empty()
	var body: bool=meta.kind=="Crew" or meta.get("wearable",false)
	caption.text= "SERVICE REHEARSAL     /     24 FPS" if hero else str(selected.to_upper(),"    /    ",str(meta.category).to_upper())
	heading.text="A table for three" if hero else str(meta.name)
	if not action.is_empty():
		var work_key: String=Work.demo_station(selected)
		piece=add_model(work_key)
		work=Work.new()
		space.add_child(work)
		work.start(lib,selected,action,current_code,colors.selected)
		avatar=work.person
		caption.text=lib.index[work_key].name.to_upper()+"   /   "+work_key
		heading.text=Work.NAMES[action]
		center=Vector3(0,.86,work.anchor.z*.53)
		extent=3.35
		floor_set(5,5)
		ui_controls()
		loading=false
		update_frame()
		refresh_camera()
		return
	if not body:piece=add_model(selected)
	center=Vector3(0,.77,0)
	extent=4.5
	var floor_size:=4
	if hero:
		restaurant()
		extent=7.65
		center.y=.95
		floor_set(10,8)
	elif is_seat:
		extent=maxf(3.7,float(meta.max[0]-meta.min[0])*1.5+1.6)
		floor_size=int(ceil(extent/.8))
		floor_set(floor_size,floor_size)
	elif body:
		extent=3.4
		center.y=.88
		floor_set(3,3)
	else:
		var low: Array=meta.min
		var high: Array=meta.max
		center=Vector3(low[0]+high[0],low[2]+high[2],-low[1]-high[1])*.5
		var span := Vector3(high[0]-low[0],high[2]-low[2],high[1]-low[1])
		extent=maxf(.57,maxf(span.length()*1.55,span.y*2.35))
		floor_size=clampi(int(ceil(maxf(span.x,span.z)*2))+1,1,8)
		if not meta.has("tile"):floor_set(floor_size,floor_size)
	if body or is_seat:
		var kit := ["I002"] if hero else []
		if meta.get("wearable",false):kit=[selected]
		avatar=cast_member(current_code,colors.selected,kit)
	ui_controls()
	loading=false
	update_frame()
	refresh_camera()

func choose_variant() -> void:
	selected=meta.code if selected.ends_with("-alt") else meta.code+"-alt"
	refresh_list()
	rebuild()

func next_seat() -> void:
	slot=(slot+1)%meta.seats.size()
	timer=4.5
	rebuild()

func hold() -> void:
	paused=not paused
	pause_button.text="Resume" if paused else "Pause"

func set_pose() -> void:
	timer=0.0
	paused=false
	clock_mode="Loop" if clock_mode=="Walk" else "Walk"
	ui_controls()

func restart() -> void:
	paused=false
	timer=0.0
	pause_button.text="Pause"

func ui_controls() -> void:
	for c in controls.get_children():
		controls.remove_child(c)
		c.queue_free()
	button(controls,"Turn left",func():angle-=PI*.5;refresh_camera())
	button(controls,"Turn right",func():angle+=PI*.5;refresh_camera())
	if avatar:
		pause_button=button(controls,"Resume" if paused else "Pause",hold)
		if work:
			button(controls,"Replay",restart)
		elif not meta.get("seats",[]).is_empty():
			button(controls,"Replay",restart,true)
			if not hero and meta.seats.size()>1:
				button(controls,"Seat %d / %d"%[slot+1,meta.seats.size()],next_seat)
		else:button(controls,"Idle" if clock_mode=="Walk" else "Walk",set_pose,true)
	var act:=Work.for_key(selected)
	if not act.is_empty() and not hero:
		var next:=act.find(action)+1
		button(controls,Work.NAMES[act[next]] if next<act.size() else "View model",cycle_action,true)
	if meta.kind=="Furniture" and not hero:
		button(controls,"Design B" if not selected.ends_with("-alt") else "Design A",choose_variant,true)

func refresh_camera() -> void:
	for segment in back_wall:segment.visible=cos(angle)>-.04
	for segment in side_wall:segment.visible=sin(angle)>-.04
	var w:=get_viewport().get_visible_rect().size.x
	var sidebar := 0.0 if fullscreen_art else WIDTH
	lens.size=extent*zoom*w/maxf(200.0,w-sidebar)
	lens.position=center+Vector3(sin(angle)*cos(PI/6),.5,cos(angle)*cos(PI/6))*10.0
	lens.look_at(center,Vector3.UP)
	lens.position-=lens.transform.basis.x*(lens.size*sidebar/(2*w))

func update_frame() -> void:
	pose="Model"
	if work:
		work.sample(timer)
		pose=action
	elif avatar:
		if not meta.get("seats",[]).is_empty():
			pose=lib.perform(timer,avatar,piece,meta,slot)
		else:
			pose="Walk" if clock_mode=="Walk" else "Idle"
			lib.sample(avatar,pose,fposmod(timer,1.0 if pose=="Walk" else 2.0))
	for entry in companions:
		lib.sample(entry[0],entry[1],fposmod(timer,2.0 if entry[1]=="Idle" else 56.0/24.0))
	state_label.text=("%s   /   "%pose if avatar else "")+"Orthographic   ·   Drag to orbit   ·   Scroll to zoom"

func _unhandled_input(event: InputEvent) -> void:
	if comparison.visible:
		comparison.input_event(event)
		return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:dragging=event.pressed
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			zoom=clampf(zoom*(.9 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.1),.38,2.6)
			refresh_camera()
	if event is InputEventMouseMotion and dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		angle-=event.relative.x*.008
		refresh_camera()
	if event is InputEventKey and event.pressed and not event.echo and not lookup.has_focus():
		if event.keycode==KEY_C:
			comparison.open(selected)
			return
		if event.keycode==KEY_H:
			fullscreen_art=not fullscreen_art
			gui.visible=not fullscreen_art
			refresh_camera()
		if event.keycode==KEY_SPACE and avatar:hold()
		if event.keycode==KEY_R and avatar:restart()
		if event.keycode==KEY_A and not Work.for_key(selected).is_empty():cycle_action()
		if event.keycode==KEY_Q:angle-=PI*.5;refresh_camera()
		if event.keycode==KEY_E:angle+=PI*.5;refresh_camera()

func _process(delta: float) -> void:
	if loading or paused or comparison.visible:return
	timer+=delta
	update_frame()

func _ready() -> void:
	add_child(space)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#113732")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#faf5f4")
	env.ambient_light_energy=.62
	lens.environment=env
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	lens.near=.05
	lens.far=48.0
	add_child(lens)
	var key:=DirectionalLight3D.new()
	key.rotation_degrees=Vector3(-54,-28,0)
	key.light_energy=.37
	key.light_color=Color("#ffefdc")
	key.shadow_enabled=true
	key.directional_shadow_max_distance=20
	key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(key)
	var fill:=DirectionalLight3D.new()
	fill.rotation_degrees=Vector3(-31,134,0)
	fill.light_color=Color("#dce9ff")
	fill.light_energy=.2
	add_child(fill)
	build_ui()
	add_child(comparison)
	comparison.setup(self)
	rebuild()
	get_viewport().size_changed.connect(refresh_camera)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--compare="):
			comparison.open(arg.trim_prefix("--compare="))
		if arg.begins_with("--review="):
			review(arg.trim_prefix("--review="))
		if arg.begins_with("--actions="):
			action_proof(arg.trim_prefix("--actions="))
		if arg.begins_with("--proof="):
			proof=arg.trim_prefix("--proof=")
			captures()
		if arg.begins_with("--reel="):
			reel(arg.trim_prefix("--reel="))

func action_proof(folder: String) -> void:
	demo_work()
	for key in ["I028","T001","I030","I034","I025","F005","F095"]:
		pick_key(key)
		paused=true
		var worst:=0.0
		for i in 101:
			work.sample(work.time_seconds*i/100.0)
			worst=maxf(worst,work.reach_error)
		print(key," max reach residual ",worst)
		timer=work.time_seconds*({"I028":.3,"T001":.415,"I030":.415,"I034":.52,"I025":.45,"F005":.25,"F095":.85}[key])
		update_frame()
		await snapshot(folder,"work-"+key)
	menu.select(0)
	for key in ["T001","I028","I019","I017","I034","I030"]:
		pick_key(key)
		paused=true
		angle=-.8 if key in ["T001","I028","I017","I034"] else .8
		refresh_camera()
		await snapshot(folder,"carry-"+key)
	rehearse()
	paused=true
	timer=4.5
	update_frame()
	await snapshot(folder,"new-hero")
	get_tree().quit()

func review(folder: String) -> void:
	paused=true
	for k in ["F054","F003","F132","F216","B001","I019"]:
		comparison.open(k)
		await snapshot(folder,"compare-"+k)
		comparison.close()
	get_tree().quit()

func snapshot(folder: String,file: String) -> void:
	for n in 4:await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var result:=get_viewport().get_texture().get_image().save_png(folder+"/"+file+".png")
	if result!=OK:get_tree().quit(1)

func reel(folder: String) -> void:
	paused=true
	fullscreen_art=true
	gui.visible=false
	var idx:=0
	for shot in [["F054","C001",0,3,5.25,0.74,.16],["F066","C007",0,0,3.3,1.13,-.56],["F003","C004",5,0,3.78,.58,.46]]:
		selected=shot[0]
		current_code=shot[1]
		hero=selected=="F054"
		colors.select(shot[2])
		slot=shot[3]
		rebuild()
		extent=shot[4]
		center.y=.81
		for j in 168:
			angle=shot[5]+shot[6]*smoothstep(0,167,j)
			timer=j/24.0
			update_frame()
			refresh_camera()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var result:=get_viewport().get_texture().get_image().save_png(folder+"/%04d.png"%idx)
			if result!=OK:
				get_tree().quit(1)
				return
			idx+=1
		print("Recorded frames ",idx)
	get_tree().quit()

func captures() -> void:
	paused=true
	for sample in [["F054",3,4.5],["F066",0,4.5],["F003",0,4.5],["F215",0,4.5],["I019",0,0.04],["C007",0,.24],["F066",0,0.02],["F066",0,2.85],["F066",0,4.45],["F057-alt",4,4.5]]:
		hero=sample[0]=="F054"
		selected=sample[0]
		slot=sample[1]
		timer=sample[2]
		if selected=="C007":person.select(6);current_code="C007";clock_mode="Walk"
		refresh_list()
		rebuild()
		for n in 4:await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var file:=proof+"/"+selected+"-"+str(sample[2])+".png"
		var err:=get_viewport().get_texture().get_image().save_png(file)
		print(file," ",err)
	get_tree().quit()

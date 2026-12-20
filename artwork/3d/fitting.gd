extends "res://atelier.gd"
## The creator displays the same rig and the same material names as the fitting tests.
const Wardrobe=preload("res://wardrobe.gd")
const Look=preload("res://appearance.gd")
const FILE="user://fine-contour-v1.json"
const RAIL:=390.
const CARD:=Color("#e3dfd6")
const FIELDS:=["top","apron","legs","shoes"]
const GARMENTS:=[
	["Oxford shirt","Chef jacket","Denim shirt","Waffle-knit henley","Regatta polo","Lucky lanes shirt","Breton sailor tee","Field utility shirt","Oxblood waistcoat","Pit crew zip shirt","Bluebell gingham","Varsity jacket","Cherry soda camp shirt","Sundown western shirt","Midnight pinstripe vest","Foundry rugby shirt","Crane silk blouse"],
	["Full bib","Waist apron","No apron"],
	["Pressed slacks","Chinos","Stretch cargo pants","Selvedge jeans","Pleated herringbone","Side-stripe joggers","Checkered trousers","Satin tuxedo pants","Carpenter whites"],
	["Leather derbies","Court shoes","Citrus running shoes","Penny loafers","Foundry boots","Two-tone saddle shoes","Lucky high-tops"]]
const EXTRAS:=["earrings","towel","tray"]
var look: Dictionary=Look.DEFAULT.duplicate()
var bodies: Array[Wardrobe]=[]
var panes: Array=[]
var windows: Array=[]
var cafe:=Node3D.new()
var rail:=VBoxContainer.new()
var panel:=ScrollContainer.new()
var pages: Array=[]
var tabs: Array=[]
var page:=0
var fields:={}

var frames: Array=[]
var swatches:={}
var dyes:={}
var locks: Dictionary={}
var lock_buttons: Dictionary={}
var wheel_panel: Panel
var first_setup:=false
var guide # Optional Career controls. The standalone studio keeps its comparison tools.
var continue_button: Button
var files: HBoxContainer
var shop:=preload("res://shop.gd").new()
var session: Dictionary={}
var api
var saving:=false
signal finished
var gear: RefCounted
var replay:=false
var switches: Array=[]
var actions: Array=[]
var chips: Array=[]
var covers: Array=[]
var status: Label
var motion:=0
var clock:=0.
var frozen:=false
var freeze: Button
var tilt:=.04
var pan:=0.
var dragging_y:=false
var clicked:=Vector2.ZERO
var cells: Array[Rect2]=[]
var setting:=false

func _ready() -> void:
	if api:
		look=Look.account(session.character.appearance)
	else:get_window().title="Rush & Revenue   •   Character creator"
	shaders()
	add_child(lens)
	lens.environment=Environment.new()
	lens.environment.background_mode=Environment.BG_COLOR
	lens.environment.background_color=PAPER
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.far=60
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	strokes.set_shader_parameter("choice",0)
	add_child(root)
	if guide:
		# Keep the standalone controls off screen and owned by the scene.
		strip.hide()
		for unused in [top,bottom,rail,panel]:strip.add_child(unused)
		overlay.add_child(strip)
		root.add_child(cafe)
		mode=2
		strokes.set_shader_parameter("enabled",true)
		gear=preload("res://outfit_gear.gd").new()
		add_child(overlay)
		overlay.add_child(guide)
		guide.setup(self)
		return
	root.add_child(cafe)
	var table:=load_art("res://models/furniture/F048-craftsman-cafe-two-top.glb",0)
	cafe.add_child(table)
	table.position.x=-.51
	gear=preload("res://outfit_gear.gd").new()
	menu()
	get_viewport().size_changed.connect(refresh)
	set_mode(get_tree().get_meta("creator_view",6))
	if get_tree().has_meta("creator_view"):get_tree().remove_meta("creator_view")
	for arg in OS.get_cmdline_user_args():
		if arg=="--walk":
			look.tray=false
			animate(1)
			set_mode(2)
		if arg.begins_with("--walk-reel="):reel(arg.trim_prefix("--walk-reel="))
		if arg.begins_with("--fit="):proof(arg.trim_prefix("--fit="))

func make_actor() -> void:
	var i:=bodies.size()
	var body:=Wardrobe.new()
	if i==0:root.add_child(body)
	else:add_child(body)
	bodies.append(body)
	panes.append([])
	windows.append(null)
	body.setup(paint_part.bind(i))

func paint_part(path: String, style: int, pane: int) -> Node3D:
	var start:=contours.size()
	var node:=load_art(path,style)
	panes[pane].append_array(contours.slice(start))
	windows[pane]=null
	return node

func tag(group: Control, text: String, pt:=13, color:=MUTE) -> Label:
	var l:=label(group,text,pt,color)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	return l

func row(group: Control) -> HBoxContainer:
	var r:=HBoxContainer.new()
	r.add_theme_constant_override("separation",5)
	group.add_child(r)
	return r

func action_button(group: Control, text: String, callback: Callable) -> Button:
	var b:=button(group,text,callback)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",14)
	return b

func field(group: Control, key: String, choices: Array) -> void:
	var f:=OptionButton.new()
	group.add_child(f)
	f.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	f.focus_mode=Control.FOCUS_NONE
	f.add_theme_font_size_override("font_size",16)
	f.get_popup().add_theme_font_size_override("font_size",16)
	for item in choices:f.add_item(item)
	f.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	tint(f,false)
	f.item_selected.connect(choose.bind(key))
	fields[key]=f

func colors(group: Control, key: String, palette: Array, count: int) -> void:
	var grid:=GridContainer.new()
	grid.columns=count
	grid.add_theme_constant_override("h_separation",4)
	grid.add_theme_constant_override("v_separation",4)
	group.add_child(grid)
	swatches[key]=[]
	for i in palette.size():
		var b:=Button.new()
		b.custom_minimum_size=Vector2(floor((RAIL-51.-4.*(count-1))/count),30.)
		b.focus_mode=Control.FOCUS_NONE
		b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		b.tooltip_text="#"+str(palette[i]).to_upper()
		b.pressed.connect(choose.bind(i,key))
		grid.add_child(b)
		swatches[key].append(b)

func show_swatches(key: String, palette: Array) -> void:
	var selected_index: int=palette.find(look.hair_primary) if key=="hair_color" else look[key]
	for i in palette.size():
		var b: Button=swatches[key][i]
		var fill:=Color(palette[i])
		var bg:=StyleBoxFlat.new()
		bg.set_corner_radius_all(5)
		bg.bg_color=fill
		bg.set_border_width_all(2 if i==selected_index else 0)
		bg.border_color=TEAL
		b.add_theme_stylebox_override("normal",bg)
		var hover:=bg.duplicate() as StyleBoxFlat
		hover.set_border_width_all(2)
		hover.border_color=Color.WHITE
		b.add_theme_stylebox_override("hover",hover)
		b.text="•" if i==selected_index else ""
		b.add_theme_color_override("font_color",INK if fill.get_luminance()>.5 else PAPER)

func menu() -> void:
	add_child(overlay)
	strip.color=CARD
	overlay.add_child(strip)
	overlay.add_child(panel)
	panel.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(rail)
	rail.add_theme_constant_override("separation",6)
	rail.custom_minimum_size.x=RAIL-48
	tag(rail,"1   /   APPEARANCE" if first_setup else "R U S H   &   R E V E N U E",13,TEAL)
	heading=label(rail,"Character creator",28,INK,true)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	var nav:=row(rail)
	for i in 3:tabs.append(action_button(nav,["Character","Clothes","Shop"][i],set_page.bind(i)))
	rail.add_child(HSeparator.new())
	for i in 2:
		var box:=VBoxContainer.new()
		box.add_theme_constant_override("separation",6)
		rail.add_child(box)
		pages.append(box)
	pages.append(shop)
	rail.add_child(shop)
	shop.setup(self,session,api)
	var body: Control=pages[0]
	var outfit: Control=pages[1]
	lock_item(body,"FACE","head")
	var names:=row(body)
	var labels: Array=[]
	for i in 20:labels.append(Look.face_label(i))
	field(names,"head",labels)
	action_button(names,"All faces",set_mode.bind(4))
	lock_item(body,"BUILD SIZE","broad")
	var frame:=row(body)
	for i in 2:frames.append(action_button(frame,["Slim","Broad"][i],choose.bind(i,"broad")))
	lock_item(body,"SKIN TONE","tone")
	colors(body,"tone",Look.SKIN,7)
	lock_item(body,"HAIRSTYLE","hair")
	var cuts:=row(body)
	field(cuts,"hair",Look.HAIR_LABELS)
	action_button(cuts,"All hair",set_mode.bind(7))
	add_pickers(body,["hair_primary","hair_secondary"],"HAIR ")
	tag(body,"HAIR COLOR PRESETS")
	colors(body,"hair_color",Look.HAIR,10)
	var facial:=row(body)
	lock_item(facial,"FACIAL HAIR","beard")
	field(facial,"beard",["Clean shaven","Stubble","Moustache","Goatee","Short beard"])
	for i in 4:
		lock_item(outfit,["SHIRT","APRON","TROUSERS","SHOES"][i],FIELDS[i])
		field(outfit,FIELDS[i],GARMENTS[i])
	tag(outfit,"ACCESSORIES")
	var lock_row:=row(outfit)
	lock_item(lock_row,"EARRINGS","earrings")
	lock_item(lock_row,"TOWEL","towel")
	var extra:=row(outfit)
	for i in 3:switches.append(action_button(extra,["Earrings","Towel","Tray"][i],toggle_extra.bind(i)))
	tag(outfit,"UNIFORM PRESETS")
	var presets:=row(outfit)
	for i in Look.DYES.size():
		var b:=Button.new()
		b.custom_minimum_size=Vector2(44,34)
		b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		b.tooltip_text=["Café","Oxblood","Navy","Charcoal","Cream","Plum"][i]
		var shape:=StyleBoxFlat.new()
		shape.bg_color=Color(Look.DYES[i][0])
		shape.set_corner_radius_all(5)
		shape.border_color=Color(Look.DYES[i][1])
		shape.border_width_bottom=10
		b.add_theme_stylebox_override("normal",shape)
		b.add_theme_stylebox_override("hover",shape)
		b.pressed.connect(preset.bind(i))
		presets.add_child(b)
	var help:=tag(outfit,"The apron uses the primary color. Remove it to use that color on the shirt.",14)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	rail.add_child(HSeparator.new())
	add_pickers(outfit,["primary","secondary"],"")
	files=row(rail)
	rail.move_child(files,3)
	action_button(files,"Randomize",shuffle)
	continue_button=action_button(files,"Next   ›   Stats" if first_setup else ("Save & continue" if api else "Save"),save_look)
	tint(continue_button,true)
	if not api:action_button(files,"Load",load_look)
	status=tag(rail,"",13)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for i in 2:
		var cover:=ColorRect.new()
		cover.color=PAPER
		cover.mouse_filter=Control.MOUSE_FILTER_IGNORE
		overlay.add_child(cover)
		covers.append(cover)
	overlay.add_child(top)
	overlay.add_child(bottom)
	top.add_theme_constant_override("separation",5)
	bottom.add_theme_constant_override("separation",6)
	for i in [6,4,7,5,0,1,2,3]:
		modes.append([i,action_button(top,["Both sides","Torso","Full figure","Game angle","Faces","Profile","Preview","Hair"][i],set_mode.bind(i))])
	if api and not first_setup:action_button(top,"Back",func():
		if not saving and not shop.busy:finished.emit())
	elif not api:action_button(top,"Studio",func():get_tree().change_scene_to_file("res://studio.tscn"))
	for i in 3:actions.append(button(bottom,["Still","Walk","Reach"][i],animate.bind(i)))
	freeze=button(bottom,"Pause",pause)
	var hint:=label(bottom,"Drag to orbit    ·    Scroll to zoom    ·    Q / E",14,MUTE)
	hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	ink_toggle=button(bottom,"Outlines",toggle_lines)
	spin=button(bottom,"Turntable",turntable)
	button(bottom,"Reset",reset)
	for i in 21:chips.append(label(overlay,"",15,MUTE))
	set_page(0)

func add_pickers(group: Control, keys: Array, prefix: String) -> void:
	var dyes_row:=row(group)
	for i in 2:
		var col:=VBoxContainer.new()
		col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		dyes_row.add_child(col)
		lock_item(col,prefix+["PRIMARY","SECONDARY"][i],keys[i])
		var pick:=Button.new()
		pick.tooltip_text="Open color wheel"
		pick.custom_minimum_size=Vector2(0,32)
		pick.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		pick.pressed.connect(show_dye.bind(keys[i]))
		col.add_child(pick)
		dyes[keys[i]]=pick

func set_page(i: int) -> void:
	if guide:
		guide.go_to(guide.SHOP if i==2 else guide.PALETTE if i==1 else 0)
		return
	if is_instance_valid(wheel_panel):wheel_panel.queue_free()
	page=i
	for j in pages.size():
		pages[j].visible=j==page
		tint(tabs[j],j==page)
	files.get_child(0).visible=page!=2
	files.visible=page!=2 or api!=null
	panel.scroll_vertical=0
	if page!=0 and mode in [4,5,7]:set_mode(6)
	elif not bodies.is_empty():dress()

func choose(i: int, key: String) -> void:
	if setting:return
	if key=="hair_color":
		look.hair_primary=Look.HAIR[i]
		look.hair_secondary=Color(Look.HAIR[i]).lerp(Color("b08158"),.41).to_html(false)
	else:look[key]=bool(i) if key=="broad" else i
	if (key=="head" and mode==4) or (key=="hair" and mode==7):set_mode(6)
	else:dress()

func toggle_extra(i: int) -> void:
	look[EXTRAS[i]]=not look[EXTRAS[i]]
	dress()

func dye(color: Color,key: String) -> void:
	if setting:return
	look[key]=color.to_html(false)
	if guide:
		bodies[0].style(look)
		guide.paint_color(key)
		return
	paint_swatch(key)
	if key=="hair_primary":show_swatches("hair_color",Look.HAIR)
	for body in bodies:
		if body.visible:body.style(look)

func preset(i: int) -> void:
	look.primary=Look.DYES[i][0]
	look.secondary=Look.DYES[i][1]
	dress()

func lock_item(parent: Control,title: String,key: String) -> void:
	var line:=row(parent)
	var caption:=tag(line,title,12)
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var hold:=action_button(line,"Lock",toggle_lock.bind(key))
	hold.add_theme_font_size_override("font_size",12)
	hold.size_flags_horizontal=Control.SIZE_SHRINK_END
	hold.tooltip_text="Keep this choice when randomizing"
	lock_buttons[key]=hold

func toggle_lock(key: String) -> void:
	locks[key]=not locks.get(key,false)
	if guide:
		guide.sync()
		return
	lock_buttons[key].text="Locked" if locks[key] else "Lock"
	tint(lock_buttons[key],locks[key])

func shuffle() -> void:
	if is_instance_valid(wheel_panel):wheel_panel.queue_free()
	if page==2:return
	var keys: Array=["hair","head","tone","broad","beard","hair_primary","hair_secondary"] if page==0 else FIELDS+["earrings","towel","primary","secondary"]
	if guide:keys=["hair","head","tone","broad","beard","hair_primary","hair_secondary"]+["primary","secondary"]
	var palette: Array=Look.DYES.pick_random()
	for key in keys:
		if locks.get(key,false):continue
		if guide and key=="hair":
			look[key]=guide.allowed_values(key).pick_random()
			continue
		match key:
			"primary":look[key]=palette[0]
			"secondary":look[key]=palette[1]
			"hair_primary","hair_secondary":look[key]=Look.HAIR.pick_random()
			"broad","towel","earrings":look[key]=bool(randi()%2)
			_:look[key]=randi()%Look.LIMITS[key]
	if mode in [4,7]:set_mode(6)
	else:dress()

func show_dye(key: String) -> void:
	if guide:
		guide.open_color(key)
		return
	if is_instance_valid(wheel_panel):wheel_panel.queue_free()
	wheel_panel=Panel.new()
	var card:=color_style(Color("fbfeff"))
	card.set_corner_radius_all(28)
	card.shadow_color=Color("15385444")
	card.shadow_size=16
	wheel_panel.add_theme_stylebox_override("panel",card)
	wheel_panel.size=Vector2(333,420)
	wheel_panel.position=Vector2(27,172)
	overlay.add_child(wheel_panel)
	var title:=label(wheel_panel,key.capitalize(),18,INK,true)
	title.position=Vector2(27,17)
	var wheel:=preload("res://dye_wheel.gd").new()
	wheel_panel.add_child(wheel)
	wheel.position=Vector2(0,38)
	var original:=Color(look[key])
	wheel.setup(original)
	wheel.changed.connect(dye.bind(key))
	var cancel:=action_button(wheel_panel,"Cancel",func():
		dye(original,key)
		wheel_panel.queue_free())
	cancel.position=Vector2(21,366)
	cancel.size=Vector2(134,40)
	var done:=action_button(wheel_panel,"Done",func():wheel_panel.queue_free())
	done.position=Vector2(169,366)
	wheel.validity_changed.connect(func(ok:bool):done.disabled=not ok)
	done.size=Vector2(144,40)
	tint(done,true)

func paint_swatch(key: String) -> void:
	var color:=Color(look[key])
	for state in ["normal","hover","pressed"]:
		var swatch:=color_style(color)
		swatch.set_border_width_all(2)
		swatch.border_color=Color("668298") if state=="normal" else TEAL
		dyes[key].add_theme_stylebox_override(state,swatch)

func save_look() -> void:
	if not Look.valid(look):
		status.text="Check your options before saving"
		return
	if api:
		if saving or shop.busy:return
		saving=true
		status.text="Saving…"
		var data:=look.duplicate()
		for key in ["tray","nose_ring","single_earring","belt_towel","belt","opal_cuff","pocket_watch","casual","wearables","work_shoes","work_shirt"]:data.erase(key)
		data.earrings=false
		data.towel=false
		api.patch_json("/v1/character/appearance",{"creator":data},saved)
		return
	var file:=FileAccess.open(FILE,FileAccess.WRITE)
	if not file:
		status.text="Could not save this look"
		return
	file.store_string(JSON.stringify(look,"  "))
	file.close()
	status.text="Saved to this computer"

func saved(ok: bool, data: Dictionary, _code: int) -> void:
	saving=false
	if ok:
		session.character=data
		finished.emit()
	else:status.text=data.get("error",{}).get("message","Could not save the character")

func load_look() -> void:
	if not FileAccess.file_exists(FILE):
		status.text="No saved look yet"
		return
	var data:=Look.restore(JSON.parse_string(FileAccess.get_file_as_string(FILE)))
	if data.is_empty():
		status.text="Invalid save. Current look kept."
		return
	look=data
	set_mode(6)
	status.text="Saved look restored"

func sync_fields() -> void:
	if guide:
		guide.sync()
		return
	setting=true
	for i in 2:tint(frames[i],i==int(look.broad))
	for key in dyes:paint_swatch(key)
	for key in fields:fields[key].select(int(look[key]))
	for i in 3:
		var b: Button=switches[i]
		if i==2:b.visible=not api
		b.disabled=i==1 and look.apron==2
		b.tooltip_text="Towels attach to aprons" if b.disabled else ""
		tint(b,look[EXTRAS[i]] and not b.disabled)
	show_swatches("tone",Look.SKIN)
	show_swatches("hair_color",Look.HAIR)
	status.text="Select a face to try it on" if mode==4 else "Select a cut to try it on" if mode==7 else "Shop purchases use personal funds" if page==2 and api else Look.face_label(look.head)+"   ·   "+Look.HAIR_LABELS[look.hair]
	setting=false

func count_views() -> int:
	return 20 if mode==4 else 21 if mode==7 else 1 if mode in [2,3] else 2

func dress(preview_art: Variant=null) -> void:
	var count:=count_views()
	while bodies.size()<count:make_actor()
	for i in bodies.size():
		var body:=bodies[i]
		body.visible=i<count
		if i>=count:continue
		var data:=look.duplicate()
		if mode==4:data.head=i
		if mode==7:data.hair=i
		var kit: Array=shop.equipped_art() if mode not in [4,7] else []
		if preview_art is Array:kit=preview_art
		gear.prepare(data,kit)
		var ids:=Wardrobe.outfit(data)
		if not body.equip(ids):return
		body.style(data)
		gear.fit(body,kit)
		body.pose(motion,clock)
	sync_fields()
	refresh()

func animate(i: int) -> void:
	motion=i
	clock=0.
	frozen=false
	for body in bodies:body.pose(i,clock)
	refresh()

func pause() -> void:
	frozen=not frozen
	refresh()

func set_mode(i: int) -> void:
	mode=i
	if mode in [4,7] and page!=0:set_page(0)
	angle=[-.38,-.22,-.38,PI*.25,-.29,-.09,-.39,-.49][mode]
	tilt=[.057,.0,.057,PI/6,.025,.02,.037,.11][mode]
	zoom=1.
	pan=0.
	dress()

func reset() -> void:
	if auto:turntable()
	outline=true
	set_mode(6)

func refresh() -> void:
	var count:=count_views()
	if chips.is_empty() or bodies.size()<count:return
	var sz:=get_viewport().get_visible_rect().size
	var w:=sz.x
	var h:=sz.y
	var room:=w-RAIL
	strip.size=Vector2(RAIL,h)
	panel.position=Vector2(21,18)
	panel.size=Vector2(RAIL-24,h-28)
	top.position=Vector2(RAIL+16,18)
	top.size=Vector2(room-32,43)
	bottom.position=Vector2(RAIL+24,h-64)
	bottom.size=Vector2(room-48,43)
	for m in modes:tint(m[1],m[0]==mode)
	for i in actions.size():tint(actions[i],i==motion)
	freeze.visible=motion!=0
	freeze.text="Resume" if frozen else "Pause"
	tint(freeze,frozen)
	tint(ink_toggle,outline)
	strokes.set_shader_parameter("enabled",outline)
	covers[0].position=Vector2(RAIL,0)
	covers[0].size=Vector2(room,76)
	covers[1].position=Vector2(RAIL,h-78)
	covers[1].size=Vector2(room,80)
	var cols:=5 if mode==4 else 7 if mode==7 else count
	var rows:=4 if mode==4 else 3 if mode==7 else 1
	var cw:=room/cols
	var ch:=(h-154.)/rows
	var head: float=Look.HEAD_SIZE
	var ratio:=head/1.50
	var cy:=1.465+.132*head
	var full:=1.57+.302*head
	var fy: float=[full*.47,1.315,full*.47,.84,cy-.018*ratio,cy-.022*ratio,full*.47,cy-.005][mode]
	var height: float=[full,1.21,full,2.63,.525*ratio,.455*ratio,full,.55*ratio][mode]
	var span: float=[1.11,.69,1.3,3.44,.37*ratio,.435*ratio,1.16,.432*ratio][mode]
	var ppm:=minf((ch-39.)/height,(cw-15.)/span)/zoom
	lens.size=w/ppm
	lens.rotation=Vector3(-tilt,0,0)
	lens.position=Vector3(-RAIL*.5/ppm,fy+pan,0)+lens.basis.z*12.-lens.basis.y*(16./ppm)
	root.rotation.y=-angle
	cafe.visible=mode==3
	cells.clear()
	for chip in chips:chip.visible=false
	for i in count:
		var col:=i%cols
		var r:=floori(i/float(cols))
		var area:=Rect2(RAIL+col*cw,76.+r*ch,cw,ch)
		cells.append(area)
		var rect:=Rect2((area.position.x+5)/w,(area.position.y+1)/h,(cw-10)/w,(ch-34)/h)
		if windows[i]!=rect:
			windows[i]=rect
			for paint in panes[i]:
				paint.set_shader_parameter("window_x",Vector2(rect.position.x,rect.end.x))
				paint.set_shader_parameter("window_y",Vector2(rect.position.y,rect.end.y))
		var dx: float=(area.get_center().x-RAIL-room*.5)/ppm
		var dy: float=(h*.5-area.get_center().y)/ppm
		var center: float=.143*cos(angle) if look.tray and mode in [0,2,6] else 0.
		var obj:=bodies[i]
		var offset:=lens.basis.y*dy
		if mode==5:
			offset.x-=sin(-angle+(0. if i==0 else PI*.5))*.18*head*maxf(0.,1.-zoom)
		if i==0:
			root.position=offset+Vector3.RIGHT*(dx+center)
			obj.position=Vector3.RIGHT*.723 if mode==3 else Vector3.ZERO
			obj.rotation.y=-.12 if mode==3 else 0.
		else:
			var magnify:=1.
			if mode==6:
				magnify=minf((ch-42.)/(.538*ratio),(cw-12.)/(.425*ratio))/ppm/zoom
				offset.y+=fy-(cy-.026*ratio)*magnify
			obj.scale=Vector3.ONE*magnify
			obj.position=offset+Vector3.RIGHT*(dx-(center if mode==0 else 0.))
			obj.rotation.y=-angle+(PI*.5+angle if replay else PI if mode in [0,1] else PI*.5 if mode==5 else .0)
		var caption: Label=chips[i]
		caption.visible=true
		caption.position=Vector2(area.position.x,area.end.y-30)
		caption.size=Vector2(cw,25)
		var title: String=Look.face_label(look.head)
		var lit:=false
		if mode==4:
			title=Look.face_label(i)
			lit=i==look.head
		elif mode==7:
			title=Look.HAIR_LABELS[i]
			lit=i==look.hair
		elif mode==6:title=title if i==0 else Look.HAIR_LABELS[look.hair]
		elif i==1:title="Quarter turn" if mode==5 else "Reverse"
		caption.text=("•   " if lit else "")+title
		caption.add_theme_color_override("font_color",TEAL if lit else MUTE)

func _process(delta: float) -> void:
	if guide:return
	if auto:
		angle+=delta*.55
		refresh()
	if motion!=0 and not frozen:
		clock+=delta*(TAU*Wardrobe.CADENCE/120. if motion==1 else 2.78)
		for body in bodies:
			if body.visible:body.pose(motion,clock)

func _unhandled_input(event: InputEvent) -> void:
	if guide:return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode>=KEY_1 and event.keycode<=KEY_8:
		set_mode(event.keycode-KEY_1)
		return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:dragging_y=event.pressed
		if event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:clicked=event.position
			elif dragging and mode in [4,7] and clicked.distance_to(event.position)<5.:
				dragging=false
				for i in cells.size():
					if cells[i].has_point(event.position):
						choose(i,"head" if mode==4 else "hair")
						return
	if event is InputEventMouseMotion:
		if dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			tilt=clampf(tilt+event.relative.y*.005,-.36,1.32)
		if dragging_y and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			pan=clampf(pan+event.relative.y*lens.size/get_viewport().get_visible_rect().size.x,-1.,1.)
			refresh()
	super._unhandled_input(event)

func proof(folder: String) -> void:
	for entry in [["creator",6],["faces",4],["cuts",7],["profile",5],["iso",3],["shop",6],["broad",6],["denim",0],["reach",0]]:
		match entry[0]:
			"shop":set_page(2)
			"broad":
				set_page(0)
				look.head=15
				look.beard=4
				look.broad=true
				look.tone=10
				look.hair=14
				look.top=1
				look.earrings=false
				look.hair_secondary="c38a51"
				preset(2)
			"denim":
				look.top=2
				look.apron=2
				look.tray=false
				look.shoes=1
				motion=1
			"reach":
				motion=2
				look.apron=1
				look.legs=1
				look.hair=2
		frozen=true
		clock=PI if motion==2 else PI/2
		set_mode(entry[1])
		if entry[0]=="profile":
			angle=0.
			zoom=.56
			pan=-.022
			refresh()
		for n in 3:await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var result:=get_viewport().get_texture().get_image().save_png(folder+"/fit-"+entry[0]+".png")
		if result!=OK:get_tree().quit(1)
	get_tree().quit()


func reel(folder: String) -> void:
	replay=true
	frozen=true
	motion=1
	overlay.hide()
	for tray in [false,true]:
		look.tray=tray
		set_mode(0)
		angle=-.47
		zoom=.935
		tilt=.03
		refresh()
		for i in 32:
			for body in bodies:
				if body.visible:body.pose(1,TAU*i/32.)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img:=get_viewport().get_texture().get_image()
			var frame:=img.get_region(Rect2i(344,70,1096,750))
			frame.save_png(folder+"/%03d.png"%(i+int(tray)*32))
	get_tree().quit()

extends "res://atelier.gd"
## The creator displays the same rig and the same material names as the fitting tests.
const Wardrobe=preload("res://wardrobe.gd")
const Look=preload("res://appearance.gd")
const FILE="user://fine-contour-v1.json"
const RAIL:=344.
const CARD:=Color("#e3dfd6")
const FIELDS:=["top","apron","legs","shoes"]
const GARMENTS:=[
	["Oxford shirt","Chef jacket","Denim shirt"],
	["Full bib","Waist apron","No apron"],
	["Pressed slacks","Chinos"],["Leather derbies","Court shoes"]]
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
var gender: Array=[]
var frames: Array=[]
var cuts_page:=0
var hair_pages: Array=[]
var swatches:={}
var size_buttons: Array=[]
var sizer:=HSlider.new()
var readout: Label
var dyes: Array=[]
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
	get_window().title="Rush & Revenue   •   Character creator"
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
	root.add_child(cafe)
	var table:=load_art("res://models/furniture/F048-craftsman-cafe-two-top.glb",0)
	cafe.add_child(table)
	table.position.x=-.51
	menu()
	get_viewport().size_changed.connect(refresh)
	set_mode(get_tree().get_meta("creator_view",6))
	if get_tree().has_meta("creator_view"):get_tree().remove_meta("creator_view")
	for arg in OS.get_cmdline_user_args():
		if arg=="--barber":
			look.tone=7
			look.beard=1
			category(1)
			show_hair(1)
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
	for i in palette.size():
		var b: Button=swatches[key][i]
		var fill:=Color(palette[i])
		var bg:=StyleBoxFlat.new()
		bg.set_corner_radius_all(5)
		bg.bg_color=fill
		bg.set_border_width_all(2 if i==look[key] else 0)
		bg.border_color=TEAL
		b.add_theme_stylebox_override("normal",bg)
		var hover:=bg.duplicate() as StyleBoxFlat
		hover.set_border_width_all(2)
		hover.border_color=Color.WHITE
		b.add_theme_stylebox_override("hover",hover)
		b.text="•" if i==look[key] else ""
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
	tag(rail,"R U S H   &   R E V E N U E",13,TEAL)
	heading=label(rail,"Character creator",28,INK,true)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	var nav:=row(rail)
	for i in 2:tabs.append(action_button(nav,["Character","Clothes"][i],set_page.bind(i)))
	rail.add_child(HSeparator.new())
	for i in 2:
		var box:=VBoxContainer.new()
		box.add_theme_constant_override("separation",6)
		rail.add_child(box)
		pages.append(box)
	var body: Control=pages[0]
	var outfit: Control=pages[1]
	tag(body,"FACE LIBRARY")
	var genders:=row(body)
	for i in 2:gender.append(action_button(genders,["Female","Male"][i],category.bind(i)))
	var names:=row(body)
	field(names,"head",[])
	action_button(names,"All faces",set_mode.bind(4))
	tag(body,"BUILD")
	var frame:=row(body)
	for i in 2:frames.append(action_button(frame,["Tailored","Broad"][i],choose.bind(i,"broad")))
	readout=tag(body,"HEAD SIZE")
	sizer.min_value=1.
	sizer.max_value=1.60
	sizer.step=.01
	sizer.focus_mode=Control.FOCUS_NONE
	sizer.value_changed.connect(resize_head)
	sizer.custom_minimum_size=Vector2(0,20)
	body.add_child(sizer)
	var sizes:=row(body)
	for f in [1.,1.16,1.50]:
		size_buttons.append(action_button(sizes,"%d%%"%roundi(100*f),resize_head.bind(f)))
	tag(body,"SKIN TONE")
	colors(body,"tone",Look.SKIN,7)
	var books:=row(body)
	for i in 2:hair_pages.append(action_button(books,["Salon","Barber"][i],show_hair.bind(i)))
	var cuts:=row(body)
	field(cuts,"hair",Look.HAIR_LABELS)
	tag(body,"HAIR COLOR")
	colors(body,"hair_color",Look.HAIR,10)
	var facial:=row(body)
	tag(facial,"FACIAL HAIR   ")
	field(facial,"beard",["Clean shaven","Stubble","Moustache","Goatee","Short beard"])
	for i in 4:
		tag(outfit,["SHIRT","APRON","TROUSERS","SHOES"][i])
		field(outfit,FIELDS[i],GARMENTS[i])
	tag(outfit,"ACCESSORIES")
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
	var dyes_row:=row(rail)
	for i in 2:
		var col:=VBoxContainer.new()
		col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		dyes_row.add_child(col)
		tag(col,["PRIMARY","SECONDARY"][i])
		var pick:=ColorPickerButton.new()
		pick.edit_alpha=false
		pick.custom_minimum_size=Vector2(0,32)
		pick.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		pick.color_changed.connect(dye.bind(["primary","secondary"][i]))
		col.add_child(pick)
		dyes.append(pick)
	var files:=row(rail)
	action_button(files,"Shuffle",shuffle)
	action_button(files,"Save",save_look)
	action_button(files,"Load",load_look)
	status=tag(rail,"",13)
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
	action_button(top,"Studio",func():get_tree().change_scene_to_file("res://studio.tscn"))
	for i in 3:actions.append(button(bottom,["Still","Walk","Reach"][i],animate.bind(i)))
	freeze=button(bottom,"Pause",pause)
	var hint:=label(bottom,"Drag to orbit    ·    Scroll to zoom    ·    Q / E",14,MUTE)
	hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	ink_toggle=button(bottom,"Outlines",toggle_lines)
	spin=button(bottom,"Turntable",turntable)
	button(bottom,"Reset",reset)
	for i in 10:chips.append(label(overlay,"",15,MUTE))
	set_page(0)

func set_page(i: int) -> void:
	page=i
	for j in 2:
		pages[j].visible=j==page
		tint(tabs[j],j==page)
	panel.scroll_vertical=0
	if page==1 and mode in [4,5,7]:set_mode(6)

func category(i: int) -> void:
	if i==int(look.head>=10):return
	look.head=int(look.head)%10+10*i
	look.broad=i==1
	cuts_page=i
	if i==1 and look.hair==0:
		look.hair=12
		look.earrings=false
	elif i==0 and look.hair==12:
		look.hair=0
		look.earrings=true
	dress()

func show_hair(index: int) -> void:
	cuts_page=index
	set_mode(7)

func choose(i: int, key: String) -> void:
	if setting:return
	if key=="head":i+=10*int(look.head>=10)
	if key=="hair" and i!=10:cuts_page=int(i>10)
	look[key]=bool(i) if key=="broad" else i
	if (key=="head" and mode==4) or (key=="hair" and mode==7):set_mode(6)
	else:dress()

func toggle_extra(i: int) -> void:
	look[EXTRAS[i]]=not look[EXTRAS[i]]
	dress()

func resize_head(value: float) -> void:
	if setting:return
	look["size"]=value
	dress()

func dye(color: Color,key: String) -> void:
	if setting:return
	look[key]=color.to_html(false)
	for body in bodies:
		if body.visible:body.style(look)

func preset(i: int) -> void:
	look.primary=Look.DYES[i][0]
	look.secondary=Look.DYES[i][1]
	dress()

func shuffle() -> void:
	if page==0:
		for key in ["hair","hair_color","tone"]:look[key]=randi()%Look.LIMITS[key]
		look.head=10*int(look.head>=10)+randi()%10
		cuts_page=int(look.hair>10)
	else:
		for key in FIELDS:look[key]=randi()%Look.LIMITS[key]
		preset(randi()%Look.DYES.size())
	if mode in [4,7]:set_mode(6)
	else:dress()

func save_look() -> void:
	if not Look.valid(look):
		status.text="Check your options before saving"
		return
	var file:=FileAccess.open(FILE,FileAccess.WRITE)
	if not file:
		status.text="Could not save this look"
		return
	file.store_string(JSON.stringify(look,"  "))
	file.close()
	status.text="Saved to this computer"

func load_look() -> void:
	if not FileAccess.file_exists(FILE):
		status.text="No saved look yet"
		return
	var data: Variant=JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if data is Dictionary and not data.has("beard"):data.beard=0
	if not Look.valid(data):
		status.text="Invalid save. Current look kept."
		return
	for key in Look.DEFAULT:look[key]=int(data[key]) if key in Look.LIMITS else data[key]
	cuts_page=int(look.hair>10)
	set_mode(6)
	status.text="Saved look restored"

func sync_fields() -> void:
	setting=true
	var sex:=int(look.head>=10)
	for i in 2:
		tint(gender[i],i==sex)
		tint(frames[i],i==int(look.broad))
		tint(hair_pages[i],i==cuts_page)
		dyes[i].color=Color(look[["primary","secondary"][i]])
	var names: OptionButton=fields.head
	names.clear()
	for i in 10:names.add_item("%02d    %s"%[i+1,Look.NAMES[10*sex+i]])
	for key in fields:fields[key].select(int(look[key])%10 if key=="head" else int(look[key]))
	readout.text="HEAD SIZE      %d%%"%roundi(look["size"]*100)
	sizer.value=look["size"]
	for i in 3:
		tint(size_buttons[i],is_equal_approx(look["size"],[1.,1.16,1.5][i]))
		var b: Button=switches[i]
		b.disabled=i==1 and look.apron==2
		b.tooltip_text="Towels attach to aprons" if b.disabled else ""
		tint(b,look[EXTRAS[i]] and not b.disabled)
	show_swatches("tone",Look.SKIN)
	show_swatches("hair_color",Look.HAIR)
	status.text="Select a face to try it on" if mode==4 else "Select a cut to try it on" if mode==7 else "Local preview   /   "+Look.NAMES[look.head]
	setting=false

func count_views() -> int:
	return 10 if mode in [4,7] else 1 if mode in [2,3] else 2

func dress() -> void:
	var count:=count_views()
	while bodies.size()<count:make_actor()
	for i in bodies.size():
		var body:=bodies[i]
		body.visible=i<count
		if i>=count:continue
		var data:=look.duplicate()
		if mode==4:data.head=10*int(look.head>=10)+i
		if mode==7:data.hair=i+11*cuts_page
		var ids:=Wardrobe.outfit(data)
		if not body.equip(ids):return
		body.style(data)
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
	if mode in [4,7] and page==1:set_page(0)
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
	var grid:=count==10
	var cols:=5 if grid else count
	var rows:=2 if grid else 1
	var cw:=room/cols
	var ch:=(h-154.)/rows
	var head: float=look["size"]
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
	for i in 10:chips[i].visible=false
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
			obj.rotation.y=-angle+(PI if mode in [0,1] else PI*.5 if mode==5 else .0)
		var caption: Label=chips[i]
		caption.visible=true
		caption.position=Vector2(area.position.x,area.end.y-30)
		caption.size=Vector2(cw,25)
		var title: String=Look.NAMES[look.head]
		var lit:=false
		if mode==4:
			title="%02d    %s"%[i+1,Look.NAMES[int(look.head>=10)*10+i]]
			lit=i==int(look.head)%10
		elif mode==7:
			title=Look.HAIR_LABELS[i+11*cuts_page]
			lit=i+11*cuts_page==look.hair
		elif mode==6:title="%s     /     %d%%"%[title,roundi(head*100)] if i==0 else Look.HAIR_LABELS[look.hair]
		elif i==1:title="Quarter turn" if mode==5 else "Reverse"
		caption.text=("•   " if lit else "")+title
		caption.add_theme_color_override("font_color",TEAL if lit else MUTE)

func _process(delta: float) -> void:
	if auto:
		angle+=delta*.55
		refresh()
	if motion!=0 and not frozen:
		clock+=delta*(3.91 if motion==1 else 2.78)
		for body in bodies:
			if body.visible:body.pose(motion,clock)

func _unhandled_input(event: InputEvent) -> void:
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
						choose(i if mode==4 else i+11*cuts_page,"head" if mode==4 else "hair")
						return
	if event is InputEventMouseMotion:
		if dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			tilt=clampf(tilt+event.relative.y*.005,-.36,1.32)
		if dragging_y and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			pan=clampf(pan+event.relative.y*lens.size/get_viewport().get_visible_rect().size.x,-1.,1.)
			refresh()
	super._unhandled_input(event)

func proof(folder: String) -> void:
	for entry in [["creator",6],["women",4],["cuts",7],["portrait",5],["profile",5],["pair",0],["torso",1],["iso",3],["small",6],["men",4],["barber",7],["sidecuts",7],["backcuts",7],["male",6],["male-profile",5],["denim",0],["reach",0]]:
		match entry[0]:
			"small":look["size"]=1.16
			"men":
				look["size"]=1.5
				look.head=10
				look.broad=true
				look.hair=12
				cuts_page=1
				look.earrings=false
				look.beard=1
				look.tone=7
			"male":
				look.head=15
				look.beard=4
				look.tone=10
				look.hair=14
				look.top=1
				look.hair_color=0
				preset(2)
				set_page(1)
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
		if entry[0] in ["sidecuts","backcuts"]:
			angle=PI/2 if entry[0]=="sidecuts" else PI
			refresh()
		for n in 3:await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var result:=get_viewport().get_texture().get_image().save_png(folder+"/fit-"+entry[0]+".png")
		if result!=OK:get_tree().quit(1)
	get_tree().quit()

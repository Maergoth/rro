extends Node3D
## One projection for all samples, with paired rows and a common pixels-per-metre ratio.
const GOLD := Color("#efbf70")
const PAPER := Color("#fffaf0")
const MUTED := Color("#97c3b5")
const PINE := Color("#113732")
var studio
var groups: Array = JSON.parse_string(FileAccess.get_file_as_string("res://families.json"))
var family := 0
var include_extra := false
var blind := false
var revealed := false
var mode := 0
var samples: Array = []
var by_code := {}
var tiles := Node3D.new()
var lens := Camera3D.new()
var gui := CanvasLayer.new()
var cards := Control.new()
var top := HBoxContainer.new()
var bottom := HBoxContainer.new()
var selector := OptionButton.new()
var variant := OptionButton.new()
var extras: Button
var test: Button
var detail := Label.new()
var sub := Label.new()
var order: Array = []
var down := false
var start := Vector2.ZERO
var drag_origin := 0.0
var angle := PI/4
var zoom := 1.0
var focus := -1
var columns := 6
var rows := 2

func setup(host) -> void:
	studio=host
	hide()
	add_child(tiles)
	add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	lens.environment=studio.lens.environment
	lens.far=100.0
	add_child(gui)
	gui.visible=false
	for node in [cards,top,bottom,sub,detail]:
		gui.add_child(node)
		node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation",8)
	bottom.add_theme_constant_override("separation",8)
	studio.button(top,"‹  Studio",close)
	studio.button(top,"‹",func():change(-1))
	var names := []
	for i in groups.size():
		names.append(groups[i].label)
		for row in groups[i].items:
			by_code[row.key]=i
	studio.option(top,selector,names,select_group)
	selector.custom_minimum_size.x=202
	selector.get_popup().max_size=Vector2i(480,520)
	studio.button(top,"›",func():change(1))
	studio.option(top,variant,["Both designs","Only A","Only B"],func(i):mode=i;rebuild(false))
	variant.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	variant.custom_minimum_size.x=154
	extras=studio.button(top,"Show all",func():include_extra=not include_extra;rebuild())
	test=studio.button(top,"Blind test",cycle_test,true)
	studio.font(sub,"",14,MUTED)
	studio.font(detail,"",15,PAPER)
	detail.clip_text=true
	detail.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	studio.button(bottom,"Q   ↶",func():turn(-PI*.5))
	studio.button(bottom,"E   ↷",func():turn(PI*.5))
	studio.button(bottom,"Reset view",reset_camera)
	get_viewport().size_changed.connect(arrange)

func open(code: String) -> void:
	studio.lookup.release_focus()
	studio.gui.visible=false
	studio.space.visible=false
	studio.fullscreen_art=false
	show()
	gui.visible=true
	lens.make_current()
	angle=studio.angle
	zoom=1.0
	blind=false
	revealed=false
	var ref: String=code.trim_suffix("-alt")
	family=by_code.get(ref,0)
	mode=0
	variant.select(0)
	include_extra=not groups[family].items.any(func(r):return r.key==ref and r.line)
	rebuild()

func close() -> void:
	down=false
	gui.visible=false
	hide()
	studio.gui.visible=true
	studio.space.visible=true
	studio.lens.make_current()
	studio.angle=angle
	studio.refresh_camera()
	clear_tiles()

func change(delta: int) -> void:
	select_group(posmod(family+delta,groups.size()))

func select_group(i: int) -> void:
	family=i
	zoom=1.0
	rebuild()

func cycle_test() -> void:
	if not blind:
		blind=true
		revealed=false
		rebuild()
	elif not revealed:
		revealed=true
		rebuild(false)
	else:
		blind=false
		revealed=false
		rebuild()

func clear_tiles() -> void:
	samples.clear()
	for p in [tiles,cards]:
		for n in p.get_children():n.free()

func money(price) -> String:
	if price==null:return ""
	return "$"+String.num(float(price)*.01,0 if int(price)%100==0 else 2)

func label_for(value: String, size_px: int, color: Color) -> Label:
	var label: Label=studio.font(Label.new(),value,size_px,color)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text=true
	cards.add_child(label)
	return label

func rebuild(reset_order:=true) -> void:
	clear_tiles()
	focus=-1
	selector.select(family)
	var g: Dictionary=groups[family]
	var furniture: bool=g.kind=="F"
	var six: bool=g.items.any(func(r):return r.line)
	extras.visible=six and g.items.size()>6
	extras.text="Six collections" if include_extra else "All %d lines"%g.items.size()
	variant.visible=furniture
	if reset_order:
		revealed=false
		order=g.items.filter(func(r):return not six or include_extra or r.line)
		if blind:order.shuffle()
	var question:=blind and not revealed
	test.text=("Reveal prices" if question else "Price order") if blind else "Blind test"
	var directions := ["","-alt"] if furniture and mode==0 else ["-alt" if furniture and mode==2 else ""]
	columns=order.size()
	rows=directions.size()
	if not furniture and columns>7:
		columns=ceili(order.size()/2.0)
		rows=2
	sub.text=("BLIND REVIEW    /    Pick the entry and luxury versions before revealing" if question else ("SHUFFLED    /    Prices revealed" if revealed else "PRICE ORDER    /    Low to high")) + ("       ·       A above   /   B below" if furniture and mode==0 else "")+"       ·       Shared scale"
	for design in directions:
		for r in order:
			var key: String=r.key+design
			var data: Dictionary=studio.lib.index[key]
			var obj: Node3D=studio.lib.instantiate(key)
			var pivot := Node3D.new()
			tiles.add_child(pivot)
			pivot.add_child(obj)
			if g.kind=="C":
				studio.lib.tint(obj,studio.colors.selected)
				studio.lib.sample(obj,"Idle",0.15)
			var lo:=Vector3(data.min[0],data.min[2],-data.max[1])
			var hi:=Vector3(data.max[0],data.max[2],-data.min[1])
			obj.position=-(lo+hi)*.5
			var span:=hi-lo
			var radius:=Vector2(span.x,span.z).length()*.5
			var idx:=samples.size()
			var panel:=Panel.new()
			panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
			cards.add_child(panel)
			var norm: StyleBoxFlat=studio.style(Color.TRANSPARENT,12)
			norm.border_color=Color("#447468")
			norm.set_border_width_all(1)
			panel.add_theme_stylebox_override("panel",norm)
			var letter: String=("B" if design=="-alt" else "A") if furniture else ""
			var txt: String=("Sample %02d"%(order.find(r)+1)) if question else r.title
			var tier: String="" if question else "   ·   ".join(PackedStringArray([r.tier,money(r.get("price"))].filter(func(t):return not t.is_empty())))
			var tag:=label_for((letter if question else (r.key+"   "+letter)).strip_edges(),13,GOLD)
			var title:=label_for(txt,17,PAPER)
			var desc:=label_for(tier,14,MUTED)
			var shade:=MeshInstance3D.new()
			var disk:=SphereMesh.new()
			disk.radius=1.0
			disk.height=2.0
			disk.radial_segments=32
			disk.rings=4
			var mat:=StandardMaterial3D.new()
			mat.albedo_color=Color("#0b2c27")
			mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			disk.material=mat
			shade.mesh=disk
			shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(shade)
			shade.scale=Vector3(maxf(span.x*.53,.015),.002,maxf(span.z*.53,.015))
			shade.position.y=-span.y*.5-.004
			samples.append({"pivot":pivot,"data":data,"row":r,"key":key,"box":panel,"edge":norm,
				"label":title,"desc":desc,"tag":tag,"radius":radius,"h":span.y,"area":Rect2()})
	hover(-1)
	arrange()

func arrange() -> void:
	if not visible or samples.is_empty():return
	var screen:=get_viewport().get_visible_rect().size
	var w:=screen.x
	var h:=screen.y
	top.position=Vector2(24,20)
	top.size=Vector2(w-48,40)
	sub.position=Vector2(27,74)
	bottom.position=Vector2(24,h-62)
	detail.position=Vector2(302,h-62)
	detail.size=Vector2(w-328,40)
	var cell:=Vector2((w-40.0)/columns,(h-181.0)/rows)
	var max_width:=0.0
	var max_height:=0.0
	for s in samples:
		max_width=maxf(max_width,s.radius*2.0)
		max_height=maxf(max_height,s.h*.8660254+s.radius)
	var ppm:=minf((cell.x-28)/max_width,maxf(cell.y-100,28)/max_height)*zoom
	lens.size=w/ppm
	lens.position=Vector3(sin(angle)*cos(PI/6),.5,cos(angle)*cos(PI/6))*32.0
	lens.look_at(Vector3.ZERO,Vector3.UP)
	for i in samples.size():
		var s: Dictionary=samples[i]
		var base:=Vector2(20,105)+cell*Vector2(i%columns,floori(float(i)/columns))
		var rect:=Rect2(base+Vector2(4,4),cell-Vector2(8,8))
		s.area=rect
		s.box.position=rect.position
		s.box.size=rect.size
		var center:=rect.get_center()-Vector2(0,13)
		var delta:=center-screen*.5
		s.pivot.position=lens.basis.x*(delta.x/ppm)-lens.basis.y*(delta.y/ppm)
		s.label.add_theme_font_size_override("font_size",15 if cell.x<185 else 18)
		s.desc.add_theme_font_size_override("font_size",12 if cell.x<161 else 14)
		for pair in [[s.tag,10],[s.label,rect.size.y-55],[s.desc,rect.size.y-30]]:
			pair[0].position=rect.position+Vector2(4,pair[1])
			pair[0].size=Vector2(rect.size.x-8,23)

func hover(idx: int) -> void:
	if focus>=0 and focus<samples.size():samples[focus].edge.border_color=Color("#447468")
	focus=idx
	if idx>=0:samples[idx].edge.border_color=GOLD
	if blind and not revealed:
		detail.text="Prices and names hidden. Both designs keep the same column."
	elif idx<0:
		detail.text="Drag to orbit all models   ·   Click to inspect   ·   C to compare   ·   Esc to return"
	else:
		var tile: Dictionary=samples[idx]
		var r: Dictionary=tile.row
		var attributes: Array=[tile.data.name]
		if r.get("style","")!="":attributes.append(r.style)
		for k in ["Comfort","Ambience","Reliability","Cleanability","Seats","Slip Resistance"]:
			if r.stats.has(k):attributes.append(k+" "+str(int(r.stats[k])))
		if r.has("upkeep"):attributes.append(r.upkeep+" upkeep")
		detail.text="   ·   ".join(attributes)

func turn(by: float) -> void:
	angle+=by
	arrange()

func reset_camera() -> void:
	angle=PI/4
	zoom=1.0
	arrange()

func input_event(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if down and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			angle=drag_origin-(event.position.x-start.x)*.009
			arrange()
		var idx:=samples.find_custom(func(s):return s.area.has_point(event.position))
		if idx!=focus:hover(idx)
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				down=true
				start=event.position
				drag_origin=angle
			elif down and event.position.distance_to(start)<5.0 and (not blind or revealed):
				var idx:=samples.find_custom(func(s):return s.area.has_point(event.position))
				if idx>=0:
					var key: String=samples[idx].key
					close()
					studio.pick_key(key)
					return
			down=event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(1.08 if event.button_index==MOUSE_BUTTON_WHEEL_UP else .92),.52,1.18)
			arrange()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE, KEY_C: close()
			KEY_LEFT: change(-1)
			KEY_RIGHT: change(1)
			KEY_Q: turn(-PI*.5)
			KEY_E: turn(PI*.5)
			KEY_B: cycle_test()
			KEY_0: reset_camera()

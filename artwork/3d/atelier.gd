extends Node3D
## Interactive geometry review with a single orthographic camera and common palette.
const LABELS := ["Fine contour","Brush ink","Cut planes"]
const TAGS := ["Smooth forms   /   fine edges","Tapered fit   /   graphic shadows","Broader forms   /   flat facets"]
const PAPER := Color("#f1ede5")
const INK := Color("#1d2931")
const MUTE := Color("#586263")
const GOLD := Color("#efbd70")
const TEAL := Color("#22584e")
var root := Node3D.new()
var lens := Camera3D.new()
var overlay := CanvasLayer.new()
var top := HBoxContainer.new()
var bottom := HBoxContainer.new()
var captions: Array = []
var selector: Array = []
var modes: Array = []
var parts: Array = []
var angle: float = -.39
var mode := 0
var sample_idx := -1
var zoom := 1.0
var dragging := false
var auto := false
var spin: Button
var outline := true
var ink_toggle: Button
var fills := Shader.new()
var strokes := ShaderMaterial.new()
var contours: Array = []
var strip:=ColorRect.new()
var stage_buttons: Array = []
var tables := false
var heading: Label

func color_style(fill: Color) -> StyleBoxFlat:
	var bg:=StyleBoxFlat.new()
	bg.bg_color=fill
	bg.set_corner_radius_all(7)
	bg.content_margin_left=14
	bg.content_margin_right=14
	bg.content_margin_top=9
	bg.content_margin_bottom=9
	return bg

func tint(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal",color_style(GOLD if on else INK))
	b.add_theme_stylebox_override("hover",color_style(Color("#f4cc92") if on else TEAL))
	b.add_theme_stylebox_override("pressed",color_style(GOLD))
	b.add_theme_color_override("font_color",INK if on else PAPER)
	b.add_theme_color_override("font_hover_color",INK if on else PAPER)
	b.add_theme_color_override("font_pressed_color",INK)

func button(group: Control, text: String, fn: Callable) -> Button:
	var b:=Button.new()
	b.text=text
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",16)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.pressed.connect(fn)
	tint(b,false)
	group.add_child(b)
	return b

func label(group: Node, text: String, pt: int, color: Color, serif:=false) -> Label:
	var l:=Label.new()
	l.text=text
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",pt)
	if serif:
		var face:=SystemFont.new()
		face.font_names=["Georgia","Cambria"]
		face.font_weight=700
		l.add_theme_font_override("font",face)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	group.add_child(l)
	return l

func menu() -> void:
	add_child(overlay)
	overlay.add_child(strip)
	strip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	strip.color=PAPER
	overlay.add_child(top)
	overlay.add_child(bottom)
	top.add_theme_constant_override("separation",7)
	bottom.add_theme_constant_override("separation",8)
	heading=label(top,"Rush & Revenue    /    3D studies",24,INK,true)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for i in 3:
		modes.append(button(top,["Full figure","Portrait","Game angle"][i],set_mode.bind(i)))
	top.add_child(VSeparator.new())
	button(top,"Creator",func():get_tree().change_scene_to_file("res://fitting.tscn"))
	button(top,"Model studio",func():get_tree().change_scene_to_file("res://studio.tscn"))
	for i in 4:
		selector.append(button(bottom,["All three","1","2","3"][i],select.bind(i-1)))
	var hint:=label(bottom,"Drag to orbit    ·    Scroll to zoom    ·    Q / E to turn",15,MUTE)
	hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ink_toggle=button(bottom,"Outlines",toggle_lines)
	spin=button(bottom,"Turntable",turntable)
	button(bottom,"Reset",reset)
	for i in 3:
		captions.append([label(overlay,"0%d     %s"%[i+1,LABELS[i]],23,INK,true),label(overlay,TAGS[i],15,MUTE)])

func load_art(path: String, idx: int) -> Node3D:
	var loader:=GLTFDocument.new()
	var state:=GLTFState.new()
	if loader.append_from_file(path,state)!=OK:push_error("Cannot load "+path)
	var model:=loader.generate_scene(state) as Node3D
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var base: StandardMaterial3D=part.mesh.surface_get_material(i)
			var paint:=ShaderMaterial.new()
			paint.shader=fills
			if base.resource_name.begins_with("portrait_"):
				paint.set_shader_parameter("portrait",true)
				paint.set_shader_parameter("ink_map",base.albedo_texture)
			paint.set_shader_parameter("pigment",base.albedo_color)
			paint.set_shader_parameter("use_vertex",base.vertex_color_use_as_albedo)
			paint.set_shader_parameter("look",idx)
			paint.set_shader_parameter("flat_pigment",base.resource_name in ["stripe","towel","cheek","stroke","crease","fold","iris","eye","glint","nose","lock","shine","ear","liplight","gold","lips","pleat"])
			contours.append(paint)
			part.set_surface_override_material(i,paint)
	return model

func shaders() -> void:
	fills.code="""
shader_type spatial;
render_mode unshaded,cull_disabled;
uniform vec4 pigment: source_color;
uniform bool use_vertex;
uniform int look;
uniform bool flat_pigment;
uniform bool crop;
uniform vec2 window_x = vec2(0.0,1.0);
uniform vec2 window_y = vec2(0.0,1.0);
uniform bool portrait;
uniform sampler2D ink_map : filter_nearest, repeat_disable;
uniform sampler2D ink_palette : source_color, filter_nearest, repeat_disable;
vec4 ink(vec2 uv){
	int pigment_id=int(round(textureLod(ink_map,uv,0.).r*255.0));
	return texelFetch(ink_palette,ivec2(pigment_id,0),0);
}
void fragment(){
	if(SCREEN_UV.x < window_x.x || SCREEN_UV.x > window_x.y){discard;}
	if(SCREEN_UV.y < window_y.x || SCREEN_UV.y > window_y.y){discard;}
	if(crop && int(floor(SCREEN_UV.x*3.0))!=look){discard;}
	vec3 rgb=pigment.rgb;
	float flat_color=flat_pigment?1.:0.;
	if(portrait){
		vec2 a=dFdx(UV)*.26;
		vec2 b=dFdy(UV)*.26;
		vec4 paint=(ink(UV+a+b)+ink(UV-a+b)+ink(UV+a-b)+ink(UV-a-b))*.25;
		rgb=paint.rgb;
		flat_color=paint.a;
	}
	if(use_vertex){
		rgb=COLOR.rgb;
		if(OUTPUT_IS_SRGB){rgb=mix(rgb*12.92,1.055*pow(max(rgb,vec3(0.0)),vec3(1.0/2.4))-.055,step(vec3(.0031308),rgb));}
	}
	float v=dot(normalize(NORMAL),normalize(vec3(-.5,.79,.44)));
	float w=max(.012,fwidth(v)*.65);
	float light=smoothstep(.11-w,.11+w,v);
	float dark=1.0-smoothstep(-.48-w,-.48+w,v);
	float t=look==0?.19:(look==1?.43:.32);
	vec3 shadow=rgb*vec3(1.0-t,1.0-t*1.05,1.0-t*.80);
	vec3 base=mix(shadow,rgb,light);
	base=mix(base,base*vec3(.69,.72,.82),dark);
	if(look==0){base=mix(base,rgb*(.92+.14*v),.56);}
	ALBEDO=mix(base,rgb,flat_color);
}
"""
	strokes.shader=Shader.new()
	strokes.shader.code="""
shader_type spatial;
render_mode unshaded,cull_disabled,depth_test_disabled,depth_draw_never;
uniform sampler2D screen_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform int choice;
uniform bool enabled;
void vertex(){
	POSITION=vec4(VERTEX.xy,1.0,1.0);
}
void fragment(){
	int look=choice<0 ? int(floor(3.0*SCREEN_UV.x)) : choice;
	vec2 d=(look==0?.8:look==1?1.58:1.1)/VIEWPORT_SIZE;
	float here=textureLod(screen_depth,SCREEN_UV,0.).r;
	float farther=0.;
	for(int i=-1;i<=1;i++){
		for(int j=-1;j<=1;j++){
			vec2 v=vec2(float(i),float(j));
			float near_depth=textureLod(screen_depth,SCREEN_UV+d*v/max(1.,length(v)),0.).r;
			farther=max(farther,near_depth-here);
		}
	}
	float line=smoothstep(.00032,.00135,farther);
	ALBEDO=vec3(.096,.067,.107);
	ALPHA=enabled?line*(look==0?.60:look==1?.97:.87):0.0;
}
"""
	var edge:=MeshInstance3D.new()
	var quad:=QuadMesh.new()
	quad.size=Vector2(2,2)
	edge.mesh=quad
	edge.material_override=strokes
	edge.extra_cull_margin=100
	edge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(edge)

func _ready() -> void:
	get_window().title="Rush & Revenue   •   3D style studies"
	shaders()
	add_child(root)
	add_child(lens)
	lens.environment=Environment.new()
	lens.environment.background_mode=Environment.BG_COLOR
	lens.environment.background_color=PAPER
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.far=60
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	for i in 3:
		var rig:=Node3D.new()
		root.add_child(rig)
		var actor:=load_art("res://studies/server%d.glb"%(i+1),i)
		rig.add_child(actor)
		parts.append(rig)
	menu()
	get_viewport().size_changed.connect(refresh)
	refresh()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--study="):proof(arg.trim_prefix("--study="))

func set_mode(i: int) -> void:
	mode=i
	zoom=1.0
	angle=[-.39,-.31,PI*.25][i]
	refresh()

func select(i: int) -> void:
	sample_idx=i
	refresh()

func toggle_lines() -> void:
	outline=not outline
	refresh()

func turntable() -> void:
	auto=not auto
	spin.text="Pause" if auto else "Turntable"
	tint(spin,auto)

func reset() -> void:
	if auto:turntable()
	outline=true
	sample_idx=-1
	set_mode(0)

func refresh() -> void:
	if parts.size()<3 or captions.is_empty():return
	var sz:=get_viewport().get_visible_rect().size
	var w:=sz.x
	var h:=sz.y
	strip.position=Vector2(0,h-163)
	strip.size=Vector2(w,165)
	top.position=Vector2(32,22)
	top.size=Vector2(w-64,44)
	bottom.position=Vector2(32,h-66)
	bottom.size=Vector2(w-64,42)
	for i in selector.size():tint(selector[i],i-1==sample_idx)
	for i in modes.size():tint(modes[i],i==mode)
	tint(ink_toggle,outline)
	var elev: float=[.04,.018,PI/6][mode]
	var fy: float=[.899,1.561,.883][mode]
	var height: float=[1.89,.443,1.86][mode]
	var cell:=w/(3.0 if sample_idx<0 else 1.0)
	var ppm:=minf(maxf(120,h-223)/height,(cell-30)/(.445 if mode==1 else 1.18))/zoom
	lens.size=w/ppm
	lens.rotation=Vector3(-elev,0,0)
	lens.position=Vector3(0,fy,0)+lens.basis.z*9.0-lens.basis.y*(48.0/ppm)
	for entry in contours:entry.set_shader_parameter("crop",sample_idx<0)
	strokes.set_shader_parameter("choice",sample_idx)
	strokes.set_shader_parameter("enabled",outline)
	for i in 3:
		var center: float=(i+.5)*cell if sample_idx<0 else w*.5
		var obj: Node3D=parts[i]
		obj.visible=sample_idx<0 or i==sample_idx
		obj.rotation.y=-angle
		obj.position.x=(center-w*.5)/ppm+(.0 if mode==1 else .152*cos(angle))
		for j in 2:
			var cap: Label=captions[i][j]
			cap.visible=obj.visible
			cap.position=Vector2(center-cell*.5,h-147+33*j)
			cap.size=Vector2(cell,32)
			cap.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _process(delta: float) -> void:
	if auto:
		angle+=.55*delta
		refresh()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:dragging=event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(.89 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.12),.42,1.8)
			refresh()
	if event is InputEventMouseMotion and dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		angle-=event.relative.x*.009
		refresh()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_Q:angle-=PI/2
			KEY_E:angle+=PI/2
			KEY_SPACE:turntable()
			KEY_0,KEY_ESCAPE:reset()
			KEY_1,KEY_2,KEY_3:select(event.keycode-KEY_1)
			KEY_I:toggle_lines()
		refresh()

func proof(folder: String) -> void:
	for entry in [["full",0,-.39],["face",1,-.3],["play",2,PI/4],["back",0,2.78],["profile",1,1.32]]:
		set_mode(entry[1])
		angle=entry[2]
		refresh()
		for n in 4:await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var result:=get_viewport().get_texture().get_image().save_png(folder+"/study-"+entry[0]+".png")
		if result!=OK:get_tree().quit(1)
	get_tree().quit()

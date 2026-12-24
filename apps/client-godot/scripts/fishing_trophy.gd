extends Panel
## Isolated catch portrait. One mesh, no district lights or per-species scene loads.
const UI=preload("res://scripts/atlas_ui.gd")
const GRADES:={"common":"b7d5db","uncommon":"83e5be","rare":"66c9fa","epic":"ce9aff","legendary":"ffc369"}
# Dorsal color, lateral scales, belly, fins, body depth, head length, dorsal origin.
const SPECIES:={
	"Silver shiner":["306881","b0dae1","ffefd3","eeb267",.095,.16,.38],
	"Yellow perch":["355d46","eeb83b","ffeaa3","ef6027",.155,.18,.25],
	"Brook trout":["174e48","509677","ffcc84","ea602f",.125,.19,.4],
	"Largemouth bass":["244e41","92af53","f6e2a4","70964c",.16,.21,.25],
	"Channel catfish":["263d58","648398","d1e3d7","365e7b",.12,.215,.26],
	"Chinook salmon":["124466","62a9b6","f4e2c3","356684",.132,.185,.4],
	"Northern pike":["285333","719045","f6dfa4","d08338",.09,.23,.63],
	"Lake sturgeon":["28354a","55708b","dfd6b0","3e596a",.108,.235,.63]
}
var specimen:=MeshInstance3D.new()
var tool:SurfaceTool
var species:String
var depth:float
var head:float
var paint:Array[Color]=[]
var elapsed:=0.

func present(result:Dictionary) -> void:
	name="CatchReveal"
	var grade:String=result.rarity
	var accent:=Color(GRADES[grade])
	var size_name:="Trophy" if result.size>=850 else "Large" if result.size>=620 else "Small" if result.size<230 else "Standard"
	var scale_ui:=minf(1.,minf(get_parent().size.x/1600.,get_parent().size.y/900.))
	size=Vector2(478,392)
	scale=Vector2.ONE*scale_ui
	position=Vector2(97,226)*scale_ui
	mouse_filter=MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",UI.box(Color("092638f7"),accent,24,2))
	UI.text(self,Rect2(8,18,462,33),("Personal best" if result.record else "Fish landed").to_upper(),18,accent,760,HORIZONTAL_ALIGNMENT_CENTER)
	UI.text(self,Rect2(8,54,462,46),result.name,32,UI.PAPER,820,HORIZONTAL_ALIGNMENT_CENTER,true)
	var portrait:=SubViewportContainer.new()
	UI.place(self,portrait,Rect2(15,101,448,182))
	portrait.mouse_filter=MOUSE_FILTER_IGNORE
	var stage:=SubViewport.new()
	stage.size=Vector2i(448,182)
	stage.own_world_3d=true
	stage.transparent_bg=true
	stage.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	stage.msaa_3d=Viewport.MSAA_2X
	portrait.add_child(stage)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=.54
	camera.position=Vector3(0.,.022,2.)
	stage.add_child(camera)
	for key in [true,false]:
		var light:=DirectionalLight3D.new()
		light.rotation_degrees=Vector3(-38.,-30.,0.) if key else Vector3(36.,48.,0.)
		light.light_color=Color("fff5df" if key else "bbddff")
		light.light_energy=1.35 if key else .7
		stage.add_child(light)
	specimen.mesh=model(result.name)
	specimen.scale=Vector3.ONE*(.86+.23*float(result.size)/1000.)
	stage.add_child(specimen)
	UI.text(self,Rect2(12,288,454,38),"%s   ·   %s"%[grade.capitalize(),size_name],22,accent,740,HORIZONTAL_ALIGNMENT_CENTER)
	UI.text(self,Rect2(12,331,454,37),"%.2f kg    ·    %s"%[result.grams*.001,UI.money(result.value)],24,UI.PAPER,720,HORIZONTAL_ALIGNMENT_CENTER)
	var anim:=create_tween()
	modulate.a=0.
	anim.tween_property(self,"modulate:a",1.,.18)
	anim.tween_interval(4.)
	anim.tween_property(self,"modulate:a",0.,.36)
	anim.tween_callback(queue_free)

func _process(dt:float) -> void:
	if not visible or not is_instance_valid(specimen):return
	elapsed+=dt
	specimen.rotation=Vector3(.09*sin(elapsed*2.),.29*sin(elapsed*1.65-.6),.05)
	specimen.position.y=.012*sin(elapsed*2.8)

func radius(t:float) -> float:
	var nose:=smoothstep(-.055,head,t)
	if species=="Northern pike":nose=.39+.61*smoothstep(.09,.3,t)
	if species=="Lake sturgeon":nose=.07+.93*smoothstep(0.,.295,t)
	var taper:=1.-.8*smoothstep(.34,.97,t)
	return depth*nose*taper

func spine(t:float) -> float:
	return .016*sin(t*PI)-.018*t+(.075*t*t*t if species=="Lake sturgeon" else 0.)

func point(t:float,h:float,side:float) -> Vector3:
	var r:=radius(t)
	var width:=.94 if species=="Channel catfish" else .63
	return Vector3(-.51+t*.838,spine(t)+r*h,side*width*r*sqrt(maxf(0.,1.-h*h)))

func pigment(t:float,h:float) -> Color:
	var tone:Color=paint[2].lerp(paint[1],smoothstep(-.79,-.18,h)).lerp(paint[0],smoothstep(.06,.85,h))
	if t<head:return tone
	var x:=t+.018*sin(h*4.)
	match species:
		"Yellow perch":
			if h>-.31 and cos(x*47.)>.36-.61*h:return tone.lerp(paint[0],.84)
		"Largemouth bass":
			if absf(h+.06)<.13+.083*sin(t*92.):return paint[0]
		"Brook trout","Northern pike","Chinook salmon","Channel catfish":
			var spot:=sin(t*129.+floor(h*4.)*19.)*cos(h*13.+t*17.)
			if spot>.73 and h>-.54 and t<.86:
				if species=="Brook trout":return Color("ff7142") if h<.32 else Color("ffd45e")
				return paint[2] if species=="Northern pike" else paint[0]
		"Silver shiner":
			if absf(h)<.095:return Color("f6fffe")
	return tone

func vertex(p:Vector3,n:Vector3,c:Color) -> void:
	tool.set_color(c)
	tool.set_normal(n)
	tool.add_vertex(p)

func skin(t:float,a:float) -> void:
	var h:=sin(a)
	var turn:=(radius(t-.01)-radius(t+.01))/.01676
	var normal:=Vector3(turn,h,cos(a)*1.36).normalized()
	vertex(point(t,h,signf(cos(a))),normal,pigment(t,h))

func triangle(a:Vector3,b:Vector3,c:Vector3,tint:Color,side:=1.) -> void:
	var n:=(b-a).cross(c-a).normalized()
	if n.z*side<0:n=-n
	vertex(a,n,tint)
	vertex(b,n,tint)
	vertex(c,n,tint)

func fin(a:Vector3,b:Vector3,tip:Vector3,side:=1.) -> void:
	for j in 9:
		var tone:=paint[3].lerp(paint[2],.21 if j%2 else .04)
		triangle(a.lerp(b,j/9.),a.lerp(b,(j+1)/9.),tip,tone,side)

func ribbon(a:Vector3,b:Vector3,r:float,c:Color,side:float) -> void:
	var d:=Vector3(b.y-a.y,a.x-b.x,0.).normalized()*r
	triangle(a+d,b+d,b-d,c,side)
	triangle(a+d,b-d,a-d,c,side)

func disc(origin:Vector3,r:float,c:Color,side:float) -> void:
	for i in 16:
		var a:=Vector2.from_angle(TAU*i/16.)*r
		var b:=Vector2.from_angle(TAU*(i+1)/16.)*r
		triangle(origin,origin+Vector3(a.x,a.y,0.),origin+Vector3(b.x,b.y,0.),c,side)

func model(kind:String) -> ArrayMesh:
	species=kind
	var style:Array=SPECIES[kind]
	depth=style[4]
	head=style[5]
	paint.clear()
	for i in 4:paint.append(Color(style[i]))
	tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 96:
		for j in 36:
			var t:=i/96.
			var u:=(i+1)/96.
			var a:=TAU*j/36.
			var b:=TAU*(j+1)/36.
			skin(t,a)
			skin(t,b)
			skin(u,a)
			skin(u,a)
			skin(t,b)
			skin(u,b)
	for t:float in [0.,1.]:
		for i in 24:
			var a:=TAU*i/24.
			var b:=TAU*(i+1)/24.
			triangle(point(t,0.,0.),point(t,sin(a),signf(cos(a))),point(t,sin(b),signf(cos(b))),paint[0])
	# Forked tail, extended upper lobe on the sturgeon, dorsal and anal fins.
	var d:float=style[6]
	var split:=.475 if kind in ["Largemouth bass","Northern pike"] else .422
	var fork:=Vector3(split,spine(1.),0.)
	for side:float in [1.,-1.]:
		var tip:=Vector3(.512,spine(1.)+side*(.119 if kind!="Lake sturgeon" or side>0 else .055),0.)
		fin(point(.95,side*.9,0.),fork,tip)
		triangle(point(.95,side*.9,0.),point(.95,0.,0.),fork,paint[3])
	fin(point(d,.82,0.),point(d+.22,.86,0.),point(d+.11,.94,0.)+Vector3(.011,.078,0.))
	if kind in ["Yellow perch","Largemouth bass"]:
		fin(point(.47,.92,0.),point(.73,.93,0.),point(.59,.96,0.)+Vector3(.015,.055,0.))
	if kind in ["Brook trout","Channel catfish","Chinook salmon"]:
		fin(point(.74,.86,0.),point(.86,.95,0.),point(.82,1.,0.)+Vector3(0.,.032,0.))
	fin(point(.62,-.88,0.),point(.81,-.87,0.),point(.8,-1.,0.)+Vector3(.018,-.057,0.))
	for side:float in [-1.,1.]:
		var z:=Vector3(0.,0.,side)
		var eye:=point(head*.7,.25,side)+z*.008
		disc(eye,.022,Color("173237"),side)
		disc(eye+z*.001,.018,Color("ffcb67"),side)
		disc(eye+z*.002,.012,Color("101f29"),side)
		disc(eye+z*.003+Vector3(-.004,.005,0.),.004,Color.WHITE,side)
		for j in 12:
			var h:=-.71+.11*j
			ribbon(point(head+.035*(1.-h*h),h,side)+z*.002,point(head+.035*(1.-pow(h+.11,2)),h+.11,side)+z*.002,.0027,paint[0],side)
		var lip:=.18 if kind=="Largemouth bass" else .09
		for j in 8:
			ribbon(point(lip*j/8.,-.26,side)+z*.003,point(lip*(j+1)/8.,-.26,side)+z*.003,.003,paint[0],side)
		fin(point(head+.05,-.12,side),point(head+.055,-.52,side),point(head+.21,-.65,side)+z*.045,side)
		if kind=="Channel catfish" or kind=="Lake sturgeon":
			for j in 2:
				var pos:=point(.068+j*.029,-.47,side)
				for k in 10:
					var next:=pos+Vector3(.011+j*.006,-.013+.0018*k,side*.006)
					ribbon(pos,next,.0026,paint[2],side)
					pos=next
		if kind=="Lake sturgeon":
			for j in 14:
				var t:=.27+.049*j
				var pos:=point(t,.06,side)+z*.004
				triangle(pos+Vector3(-.014,0.,0.),pos+Vector3(.015,.01,0.),pos+Vector3(.012,-.012,0.),paint[2],side)
				var back:=point(t,1.,0.)
				triangle(back,back+Vector3(.029,.013,0.),back+Vector3(.033,-.009,0.),paint[1],side)
	var finish:=StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo=true
	finish.vertex_color_is_srgb=true
	finish.cull_mode=BaseMaterial3D.CULL_DISABLED
	finish.roughness=.38
	finish.metallic=.12
	tool.set_material(finish)
	tool.index()
	var mesh:=tool.commit()
	tool=null
	return mesh

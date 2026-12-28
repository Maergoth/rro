extends RefCounted
## Road geometry, casing and colours are shared between the local
## driving display and the full route preview on either phone.
const NAVY:=Color("14384b")
const LOCAL:=0
const MAIN:=1
const BRIDGE:=2
var overview:=[]

func _roads(streets,indices) -> Array:
	var layers:=[PackedVector2Array(),PackedVector2Array(),PackedVector2Array()]
	for i:int in indices:
		var edge:Array=streets.edges[i]
		var layer:int=BRIDGE if edge[3] else MAIN if edge[2]>=3 else LOCAL
		var points:PackedVector2Array=layers[layer]
		points.append(streets.nodes[int(edge[0])])
		points.append(streets.nodes[int(edge[1])])
	return layers

func visible_roads(nav,center:Vector2,radius:float) -> Array:
	if radius<1800.:
		return _roads(nav.streets,nav.ground.survey.edges_near(center,radius))
	if not overview:overview=_roads(nav.streets,nav.streets.edges.size())
	return overview

func draw_base(canvas:Control,nav,center:Vector2,scale:float,angle:=0.) -> void:
	var half:=canvas.size*.5
	var origin:Vector2=-Vector2.ONE*nav.ground.belt
	canvas.draw_rect(Rect2(Vector2.ZERO,canvas.size),Color("13698f"))
	canvas.draw_set_transform(half-center.rotated(angle)*scale,angle,Vector2.ONE*scale)
	canvas.draw_texture_rect(nav.chart,Rect2(origin,nav.ground.SIZE-origin*2.),false)
	var layers:=visible_roads(nav,center,half.length()/scale+10.)
	var minor:=clampf(scale*6.,.8,10.)
	var major:=clampf(scale*9.,1.5,13.)
	for i in layers.size():
		var edges:PackedVector2Array=layers[i]
		if not edges:continue
		var width:float=minor if i==LOCAL else major
		var color:=Color("7896a7a8") if scale<.2 else Color("7295a6")
		if i!=LOCAL:
			color=Color("d4be92") if i==MAIN else Color("f5d091")
			canvas.draw_multiline(edges,NAVY,(width+(2.5 if i==BRIDGE else 1.2))/scale)
		canvas.draw_multiline(edges,color,width/scale)
		# Cap the joints of bends on close views. Split line pairs alone
		# would leave triangular notches at survey vertices.
		if width>3.:
			for point in edges:canvas.draw_circle(point,width*.5/scale,color)
	canvas.draw_set_transform(Vector2.ZERO)

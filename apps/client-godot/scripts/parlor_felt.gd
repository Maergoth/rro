extends Node2D
## Static underlay for nine-ball. Only the moving pieces and HUD redraw.
const Rack=preload("res://scripts/parlor_rack.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const BRASS:=Color("e8b379")
const INK:=Color("080f16")
var table:Rack
var cloth:=GradientTexture2D.new()
static var weave:ImageTexture

func _ready() -> void:
	# An overhead island of light with cool shadow under the cushions.
	var gradient:=Gradient.new()
	gradient.offsets=PackedFloat32Array([0.,.62,.92,1.])
	gradient.colors=PackedColorArray([Color("209675"),Color("117c69"),Color("0d635a"),Color("095551")])
	cloth.gradient=gradient
	cloth.width=256
	cloth.height=128
	cloth.fill=GradientTexture2D.FILL_RADIAL
	cloth.fill_from=Vector2(.48,.39)
	cloth.fill_to=Vector2(.48,1.07)
	texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
	if not weave:
		# Reuse the same small tile across all tables and game modes.
		var noise:=RandomNumberGenerator.new()
		noise.seed=58190
		var tile:=Image.create(96,96,false,Image.FORMAT_L8)
		for y in 96:
			for x in 96:
				var fiber:=noise.randf()*.84+.16*((x+y)%2)
				tile.set_pixel(x,y,Color(fiber,fiber,fiber))
		weave=ImageTexture.create_from_image(tile)

func _draw() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=761
	var edge:=table.FIELD.grow(38)
	# Walnut surround with beveled edging, hand-cut sight diamonds and
	# alternating figure in the grain. Stays batched behind the playfield.
	draw_rect(Rect2(0,0,1280,720),Color("091922"))
	draw_style_box(UI.box(Color("041018"),Color.TRANSPARENT,31),Rect2(edge.grow(6).position+Vector2(0,4),edge.grow(6).size))
	draw_style_box(UI.box(Color("603424"),Color("281d1d"),30,4),edge.grow(5))
	draw_style_box(UI.box(Color("8a5130"),BRASS,26,2),edge)
	for s in [-1.,1.]:
		for i in 62:
			var d:=rng.randf_range(19.,35.)
			var x:=rng.randf_range(126.,1084.)
			var y:=rng.randf_range(119.,539.)
			var tone:=Color("46292a44") if i%2 else Color("ffd58828")
			draw_line(Vector2(x,360.+s*(264.+d)),Vector2(x+rng.randf_range(12.,72.),360.+s*(264.+d)+.44),tone,1.)
			draw_line(Vector2(640.+s*(528.+d),y),Vector2(640.+s*(528.+d)-.42,y+rng.randf_range(10.,57.)),tone,1.)
		for i in [-3,-2,-1,1,2,3]:
			diamond(Vector2(640.+132.*i,360.+s*291.),false)
		for i in [-1,0,1]:
			diamond(Vector2(640.+s*555.,360.+132.*i),true)
	draw_style_box(UI.box(Color("342020"),Color("da9355"),15,1),table.FIELD.grow(18))
	draw_texture_rect(cloth,table.FIELD.grow(16),false)
	draw_texture_rect(weave,table.FIELD.grow(16),true,Color(.5,.9,.73,.058))
	for i in 12:
		draw_rect(table.FIELD.grow(-i),Color("041729",.13*(12-i)/12.),false,2.)
	draw_line(Vector2(table.HEAD.x,96.),Vector2(table.HEAD.x,624.),Color("b8f0ca32"),1.)
	for point in [table.HEAD,table.FOOT]:
		draw_circle(point,5.2,Color("083e40"),true,-1,true)
		draw_circle(point,3.1,Color("c2dac2"),true,-1,true)
	# Engraved brass pocket surrounds. The beveled ends of each cushion
	# overlap the rings, leaving the exact opening used by the simulation.
	for at:Vector2 in table.POCKETS:
		draw_circle(at,29.,Color("382624"),true,-1,true)
		draw_circle(at,27.,BRASS,true,-1,true)
		draw_circle(at,25.,Color("523428"),true,-1,true)
		draw_circle(at,23.,INK,true,-1,true)
		draw_arc(at,21.,.19,2.9,30,Color("34404b"),2.,true)
	for jaw:PackedVector2Array in table.banks:
		var light:=(Vector2(640,360)-jaw[1]).normalized().dot(Vector2(-1,-1).normalized())
		draw_colored_polygon(jaw,Color("0e574b").lightened(maxf(0.,light)*.08))
		var inset:=PackedVector2Array([jaw[0].lerp(jaw[1],.13),jaw[0].lerp(jaw[1],.74),jaw[3].lerp(jaw[2],.74),jaw[3].lerp(jaw[2],.13)])
		draw_colored_polygon(inset,Color("29866b"))
		draw_polyline(jaw,Color("093331"),1.7,true)
		draw_line(inset[1],inset[2],Color("59b288"),1.15,true)
		draw_line(inset[0],inset[3],Color("2b6c54"),1.4,true)

func diamond(at:Vector2,side:bool) -> void:
	var x:=Vector2(6.,0.) if side else Vector2(4.,0.)
	var y:=Vector2(0.,4.) if side else Vector2(0.,6.)
	var points:=PackedVector2Array([at+x,at+y,at-x,at-y,at+x])
	draw_colored_polygon(points.slice(0,4),Color("f9dba1"))
	draw_polyline(points,Color("513021"),1.,true)

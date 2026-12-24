extends Control
## Flat artwork uses a square 0–100 grid, back to front. The editor and
## even the smallest Food shortcut draw exactly the same clipped polygons.
const SHAPES:=["circle","rectangle","triangle","star","hexagon","arch","heart","leaf"]
const LIMIT:=12
const PALETTES:=[
	["123d53","ffbd51","fff2c5"],["963449","ffc568","fff6d8"],
	["096758","fd9c68","fff9db"],["5f3978","ee999b","ffeac7"],
	["895131","fcc664","fff1dc"],["144a82","8ae7dc","fff4c2"],
	["374d2c","ed9345","f8f5c3"],["4e303b","f98d7e","fae4a5"]]
var layers:Array=[]
var selected:=-1

static func layer(shape:String,color:String,x:=50,y:=50,w:=50,h:=50,angle:=0) -> Dictionary:
	return {"shape":shape,"color":color,"x":x,"y":y,"width":w,"height":h,"angle":angle}

# Existing restaurants and NPCs get a stable, editable house mark. Store
# only owner changes, never generated icons or a saved copy per favorite.
static func house_mark(id:String) -> Array:
	var key:=id.hash()
	var palette:Array=PALETTES[(key>>3)%PALETTES.size()]
	var ink:String=palette[0]
	var fill:String=palette[1]
	var cream:String=palette[2]
	var mark:=[layer("circle" if key%2 else "hexagon",ink,50,50,98,98)]
	var motif:=(key>>7)%5
	match motif:
		0: # Hot bowl
			mark.append_array([layer("arch",cream,50,60,62,35,180),layer("rectangle",fill,50,45,66,6),
				layer("rectangle",fill,50,79,32,5),layer("leaf",cream,40,31,20,8,115),
				layer("leaf",cream,59,28,21,8,115)])
		1: # Sun over hills
			mark.append_array([layer("circle",fill,50,41,42,42),layer("triangle",cream,39,55,46,38),
				layer("triangle",cream,62,51,41,46),layer("rectangle",fill,50,76,38,4)])
		2: # Citrus
			mark.append_array([layer("circle",fill,47,56,52,52),
				layer("leaf",cream,60,25,34,21,338),layer("leaf",cream,33,42,13,6,325)])
		3: # Burger
			mark.append_array([layer("arch",fill,50,37,62,36),layer("rectangle",cream,50,49,68,6),
				layer("rectangle",fill,50,59,61,9),layer("arch",cream,50,74,59,16,180),
				layer("circle",cream,39,31,5,5),layer("circle",cream,56,34,5,5)])
		_: # Blossom
			for i in 6:
				var p:=Vector2.RIGHT.rotated(i*PI/3.)*21.
				mark.append(layer("leaf",cream,50+roundi(p.x),50+roundi(p.y),34,19,i*60))
			mark.append(layer("circle",fill,50,50,28,28))
	return mark

func show_layers(design:Array,highlight:=-1) -> void:
	layers=design
	selected=highlight
	clip_contents=true
	queue_redraw()

func display(id:String,design:Array) -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	show_layers(design if design else house_mark(id))

static func _outline(shape:String) -> PackedVector2Array:
	var points:=PackedVector2Array()
	match shape:
		"rectangle":return PackedVector2Array([Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)])
		"triangle":return PackedVector2Array([Vector2(0,-1),Vector2(1,1),Vector2(-1,1)])
		"hexagon":return PackedVector2Array([Vector2(0,-1),Vector2(1,-.5),Vector2(1,.5),Vector2(0,1),Vector2(-1,.5),Vector2(-1,-.5)])
		"star":
			for i in 10:points.append(Vector2.UP.rotated(i*PI/5.)*(.46 if i%2 else 1.))
		"arch":
			for i in 33:
				var a:=PI+i*PI/32.
				points.append(Vector2(cos(a),1.+sin(a)*2.))
		_:
			for i in 48:
				var a:=TAU*i/48.
				match shape:
					"leaf":points.append(Vector2(cos(a),sin(a)*absf(sin(a))))
					"heart":points.append(Vector2(pow(sin(a),3.),(-13.*cos(a)+5.*cos(2.*a)+2.*cos(3.*a)+cos(4.*a)-2.5)/14.5))
					_:points.append(Vector2(cos(a),sin(a)))
	return points

func polygon(item:Dictionary) -> PackedVector2Array:
	var center:=Vector2(item.x,item.y)*size*.01
	var radius:=Vector2(item.width,item.height)*size*.005
	var transform:=Transform2D(deg_to_rad(item.angle),radius,0.,center)
	return transform*_outline(item.shape)

func layer_at(pixel:Vector2) -> int:
	for i in range(layers.size()-1,-1,-1):
		if Geometry2D.is_point_in_polygon(pixel,polygon(layers[i])):return i
	return -1

func _draw() -> void:
	if not size.x or not size.y:return
	var selection:=PackedVector2Array()
	for i in layers.size():
		var points:=polygon(layers[i])
		var color:=Color(layers[i].color)
		draw_colored_polygon(points,color)
		points.append(points[0])
		draw_polyline(points,color,1.,true)
		if selected==i:selection=points
	if selection:
		draw_polyline(selection,Color("163850"),3.,true)
		draw_polyline(selection,Color.WHITE,1.5,true)

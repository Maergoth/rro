extends "res://scripts/service_props.gd"
## Build the tabletop once per style. Chairs stay separate so diners can
## pull them out, using the same seat transforms as the floor plan and service.
const ROUND_RADII:=[0.,0.,.39,.43,.47,.54,.62,.69,.76]
const SQUARE_RADII:=[0.,0.,.39,.43,.48,.58,.62,.71,.76]
const PER_SIDE:=[[],[],[1,0,1,0],[1,1,1,0],[1,1,1,1],[2,1,1,1],[2,1,2,1],[2,2,2,1],[2,2,2,2]]
var chairs:={}
static var icons:={}

static func catalog_icon(sku:String) -> Texture2D:
	if icons.has(sku):return icons[sku]
	var round_top:=sku.begins_with("table-round-")
	var count:=int(sku.get_slice("-",2))
	if count<2 or count>8:return null
	var radius:float=(ROUND_RADII if round_top else SQUARE_RADII)[count]
	var scale_factor:=47./(radius+.27)
	var width:=int(radius*scale_factor)
	var svg:='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" width="120" height="120">'
	for seat in seat_positions(round_top,count):
		var x:=60.+float(seat.x)*.5*scale_factor
		var y:=60.-float(seat.y)*.5*scale_factor
		svg+='<circle cx="%f" cy="%f" r="9" fill="#187771" stroke="#193b52" stroke-width="3"/>'%[x,y]
	svg+='<rect x="%d" y="%d" width="%d" height="%d" rx="%d" fill="#d89c57" stroke="#713f23" stroke-width="4"/>'%[60-width,60-width,width*2,width*2,width if round_top else 5]
	var image:=Image.new()
	if image.load_svg_from_string(svg+"</svg>")!=OK:return null
	icons[sku]=ImageTexture.create_from_image(image)
	return icons[sku]

static func seat_positions(round_top:bool,count:int) -> Array:
	var radius:float=(ROUND_RADII if round_top else SQUARE_RADII)[count]
	var sides:=count if round_top else 4
	var seats:=[]
	for side in sides:
		var yaw:=TAU*side/sides
		var places:int=1 if round_top else PER_SIDE[count][side]
		for i in places:
			var offset:=0. if places==1 else (.255 if i==0 else -.255)
			var hip:=Vector3(offset,0,-radius-.27).rotated(Vector3.UP,yaw)
			seats.append({"tag":"Chair%02d"%(seats.size()+1),"type":"loose","x":hip.x*2.,"y":-hip.z*2.,"yaw":yaw,
				"park":.34,"pull":.71,"access":0,"surface":.82,"reach":.455 if round_top else .425})
	return seats

func register(ids:Dictionary,index:Dictionary) -> void:
	for key in ["F004","F004-alt"]:
		for seat in index[key].seats:seat.reach=.375
	for round_top in [true,false]:
		for count in range(2,9):
			var sku:=("table-round-" if round_top else "table-square-")+str(count)
			ids[sku]=sku
			var span:=3 if count<4 else 4 if count<6 else 5
			var seats:=seat_positions(round_top,count)
			for key in [sku,sku+"-alt"]:
				index[key]={"id":sku,"key":key,"footprint":[span,span],"seats":seats,
					"max":[span*.25,span*.25,.875],"min":[-span*.25,-span*.25,0.],
					"round_top":round_top,"top_radius":(ROUND_RADII if round_top else SQUARE_RADII)[count]}

func _top(entry:Dictionary,alternate:bool,library) -> ArrayMesh:
	var key:String=entry.key
	if meshes.has(key):return meshes[key]
	_start()
	var radius:float=entry.top_radius
	var shape:="disk" if entry.round_top else "box"
	# Match the linear walnut and oak swatches used by imported dining sets.
	# That lets the same material add grain when surface detail is enabled.
	var edge:=Color("914c28" if alternate else "492420").srgb_to_linear().to_html(false)
	var stain:=Color("c3884e" if alternate else "72402a").srgb_to_linear().to_html(false)
	var metal:=Color("e5b859" if alternate else "d39c4c").srgb_to_linear().to_html(false)
	var foot:=radius*.59
	_part("disk",Vector3(0,.019,0),Vector3(foot,.019,foot),edge)
	_part("disk",Vector3(0,.041,0),Vector3(foot*.96,.004,foot*.96),metal)
	_part("disk",Vector3(0,.058,0),Vector3(foot*.82,.013,foot*.82),stain)
	_part("disk",Vector3(0,.377,0),Vector3(.086,.31,.086),edge)
	for i in 10:
		var yaw:=TAU*i/10.
		_part("box",Vector3(0,.362,.086).rotated(Vector3.UP,yaw),Vector3(.015,.238,.006),stain,Vector3(0,yaw,0))
	for y in [.105,.623]:
		_part("disk",Vector3(0,y,0),Vector3(.11,.026,.11),stain)
		_part("disk",Vector3(0,y,0),Vector3(.114,.006,.114),metal)
	_part(shape,Vector3(0,.672,0),Vector3(radius*.71,.024,radius*.71),edge)
	_part(shape,Vector3(0,.705,0),Vector3(radius,.012,radius),edge)
	_part(shape,Vector3(0,.721,0),Vector3(radius,.004,radius),metal)
	_part(shape,Vector3(0,.735,0),Vector3(radius,.01,radius),edge)
	_part(shape,Vector3(0,.746,0),Vector3(radius-.011,.001,radius-.011),metal)
	_part(shape,Vector3(0,.7475,0),Vector3(radius-.016,.0005,radius-.016),stain)
	var mesh:=_finish(key)
	var paint:=ShaderMaterial.new()
	paint.shader=library.pigment
	paint.resource_name="DiningTable"
	paint.set_shader_parameter("finish",.55)
	library.relief.track(mesh,0,"furniture-Dining",paint)
	return mesh

func place(parent:Node3D,point:Vector3,library,entry:Dictionary) -> Node3D:
	var alternate:bool=entry.key.ends_with("-alt")
	var style:="F002-alt" if alternate else "F002"
	var reference:Dictionary=library.index[style].seats[0]
	if not chairs.has(style):
		var sample:Node3D=library.instantiate(style)
		var chair:=sample.find_child(style+"_"+reference.tag,true,false) as MeshInstance3D
		chairs[style]=chair.mesh
		sample.free()
	var model:=MeshInstance3D.new()
	model.mesh=_top(entry,alternate,library)
	model.name=entry.key
	model.position=point
	parent.add_child(model)
	for seat in entry.seats:
		var chair:=MeshInstance3D.new()
		chair.name=entry.key+"_"+seat.tag
		chair.mesh=chairs[style]
		chair.basis=library.facing(seat)*library.facing(reference).inverse()
		chair.position=library.hip(seat)-chair.basis*library.hip(reference)
		chair.set_meta("rest",chair.position)
		model.add_child(chair)
	return model

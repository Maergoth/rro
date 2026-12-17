extends RefCounted
## Shallow, opaque illustrations between the glass and the sash. The street
## feed describes a property's type and lights, never its occupants or layout.
## All panes on a block share one static mesh and the district's day/night shader.
const INK:=Color("192a35")
const OAK:=Color("623b2a")
const BRASS:=Color("cf8954")
const GLOW:=Color(Color("ffda81"),0.)
var points:=PackedVector3Array()
var colors:=PackedColorArray()
var normals:=PackedVector3Array()
var indices:=PackedInt32Array()
var frame:=Transform3D.IDENTITY
var mirror:=false

# Normalized coordinates from the bottom of the glass. Keep the four
# relief layers within the shallowest custom window's 29 mm mullion.
func panel(x:float,y:float,w:float,h:float,tone:Color,layer:int,top:=1.) -> void:
	var i:=points.size()
	var base:=frame*Vector3(.5-x if mirror else x-.5,y-.5,.006*layer)
	var left:=frame.basis.x*(.5*w)
	var rise:=frame.basis.y*h
	points.append(base+rise-left*top)
	points.append(base+rise+left*top)
	points.append(base+left)
	points.append(base-left)
	var tint:=tone.srgb_to_linear()
	for j in 4:
		colors.append(tint)
		normals.append(frame.basis.z)
	indices.append(i)
	indices.append(i+1)
	indices.append(i+2)
	indices.append(i)
	indices.append(i+2)
	indices.append(i+3)

func pane(place:Dictionary,center:Vector3,normal:Vector3,w:float,h:float,slot:int) -> void:
	frame=Transform3D(Basis(Vector3.UP.cross(normal)*w,Vector3.UP*h,normal),center)
	var style:=int(place.get("style",0))+slot
	mirror=bool(style&2)
	var lit:=bool(place.get("lit",false))
	var shade:=OAK if lit else INK
	var lamp:=GLOW if lit else Color("7997a4")
	var accent:=Color("935245") if style%3==0 else Color("25605f")
	var exterior:Dictionary=place.get("exterior",{})
	if exterior.has("wallColorId"):
		accent=preload("res://scripts/exterior_art.gd").swatch(exterior.wallColorId).darkened(.34)
	if not lit:accent=accent.lerp(INK,.58)
	# Dark returns and a lintel above the interior wall.
	panel(.5,.78,1.,.22,shade,1)
	for x in [.036,.964]:panel(x,0.,.072,.78,shade,1)
	if place.kind=="home":
		# Drapes, a shaded lamp, and either a reading nook or bookshelves.
		for x in [.085,.915]:panel(x,0.,.11,1.,accent,3,1.54)
		panel(.29,.08,.022,.37,INK,2)
		panel(.29,.40,.22,.142,lamp,3,.62)
		panel(.29,.372,.23,.028,shade,3)
		if style%2:
			panel(.72,.0,.31,.53,shade,1)
			for j in 5:
				panel(.606+j*.054,.268,.041,.114+.031*(j%3),accent if j%2 else BRASS,2)
			panel(.72,.23,.31,.038,INK,2)
		else:
			panel(.69,.39,.214,.176,shade,1)
			panel(.69,.41,.178,.136,accent,2)
			panel(.62,.0,.58,.246,accent,2,.95)
			panel(.71,.04,.19,.137,shade,3,.81)
		panel(.5,0.,1.,.08,INK,4)
	else:
		# Pendant, brass rim and booth. Set places only during service.
		var x:=.31 if style%2 else .68
		panel(x,.633,.012,.367,INK,2)
		panel(x,.542,.24,.103,accent,3,.34)
		panel(x,.52,.251,.022,BRASS if lit else shade,3)
		panel(x,.498,.076,.022,lamp,3,.9)
		panel(.5,.0,1.,.215,shade,1)
		panel(.5,.0,.86,.19,accent,2)
		if style%2:
			panel(.74,.301,.31,.032,shade,2)
			for j in 3:
				var bx:=.66+j*.079
				panel(bx,.333,.048,.102,accent if j==1 else shade,2,.85)
				panel(bx,.435,.022,.042,shade,2)
		panel(.5,.046,.78,.04,INK,3)
		panel(.5,.086,.78,.02,BRASS if lit else shade,3)
		if place.get("serving",false):
			for seat in [.24,.76]:
				panel(seat,.106,.132,.024,lamp,4,1.23)
				panel(seat+.088,.106,.018,.102,INK,4)
				panel(seat+.088,.208,.054,.055,INK,4,1.25)

func bake(root:Node3D,surface:ShaderMaterial) -> void:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var details:=MeshInstance3D.new()
	details.name="WindowDetails"
	details.mesh=mesh
	details.material_override=surface
	details.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	details.visibility_range_end=43.
	root.add_child(details)

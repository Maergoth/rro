extends RefCounted

# Supply art faces +X. Paint, trim and glass share one vertex-colored mesh.
# Sample the broadest hood triangle in plan view, above the undercarriage,
# so stripes, headlights and two-tone roofs don't determine the finish.
static func finish(model:Node3D) -> Color:
	var paint:=Color("536a78")
	if not model:return paint
	var body:=model.find_child("body*",true,false) as MeshInstance3D
	if not body or not body.mesh or body.mesh.get_surface_count()==0:return paint
	var arrays:=body.mesh.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_COLOR]==null or arrays[Mesh.ARRAY_INDEX]==null:return paint
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var length:=body.mesh.get_aabb().size.x
	var largest:=0.
	for i in range(0,indices.size(),3):
		var a:=vertices[indices[i]]
		if a.x<length*.25 or a.y<length*.1:continue
		var b:=vertices[indices[i+1]]
		var c:=vertices[indices[i+2]]
		if minf(b.x,c.x)<length*.25 or minf(b.y,c.y)<length*.1:continue
		var area:=absf((b-a).cross(c-a).y)
		if area>largest:
			largest=area
			paint=colors[indices[i]].linear_to_srgb()
	return paint

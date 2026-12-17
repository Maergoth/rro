extends SceneTree
## Check the actual kiosk triangles, including the tilted display. Faces
## touching back-to-back are fine. Two overlapping outward faces are not.
const Art=preload("res://scripts/room_interiors.gd")
const CLEARANCE:=.00075

func _initialize() -> void:
	run.call_deferred()

func check_faces(model:MeshInstance3D) -> int:
	var planes:={}
	var overlaps:=0
	for part:MeshInstance3D in [model,model.get_node("OrderScreen")]:
		var local:=Transform3D.IDENTITY if part==model else part.transform
		var faces:PackedVector3Array=local*part.mesh.get_faces()
		for i in range(0,faces.size(),3):
			var triangle:=faces.slice(i,i+3)
			var normal:Vector3=(triangle[1]-triangle[0]).cross(triangle[2]-triangle[0]).normalized()
			var axis:=normal.abs().max_axis_index()
			var key:=normal.snapped(Vector3.ONE*.001)
			var depth:=normal.dot(triangle[0])
			var polygon:=PackedVector2Array()
			for v in triangle:polygon.append(Vector2(v[(axis+1)%3],v[(axis+2)%3]))
			if not planes.has(key):planes[key]=[]
			for other in planes[key]:
				if absf(depth-other.depth)>=CLEARANCE:continue
				if Geometry2D.intersect_polygons(polygon,other.polygon).is_empty():continue
				if overlaps<3:push_error("Overlapping POS faces at %s and %s"%[polygon,other.polygon])
				overlaps+=1
			planes[key].append({"depth":depth,"polygon":polygon})
	return overlaps

func run() -> void:
	var art:=Art.new()
	var holder:=Node3D.new()
	root.add_child(holder)
	var overlaps:=0
	for alternate in [false,true]:
		var kiosk:=art.service_terminal(holder,Vector3.ZERO,0.,alternate)
		overlaps+=check_faces(kiosk)
	holder.free()
	if not overlaps:print("PASS Both POS finishes have separate keypad, trim, cabinet and display faces")
	quit(1 if overlaps else 0)

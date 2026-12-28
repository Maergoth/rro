extends RefCounted
## Share one mesh per style and one draw per nearby group of solid panels.
## Keep every wall's original pivot for seating, cutaways and the grill camera.
const Tiles=preload("res://scripts/floor_tiles.gd")
const RUN_METRES:=3.
var styles:={}

# One static occluder for a large service floor. Use the same jamb insets
# as the visible wall. Never bridge an opening, glass, or a short partition.
# The room disables culling entirely for its overhead cutaway camera.
static func occluder(view,spans:Dictionary) -> OccluderInstance3D:
	var vertices:=PackedVector3Array()
	var indices:=PackedInt32Array()
	for at:Vector2i in spans:
		var span:Dictionary=spans[at]
		if not span.solid:continue
		var step:Vector2i=span.axis
		if spans.get(at-step,{}).get("solid",false):continue
		var end:=at
		while spans.get(end+step,{}).get("solid",false):end+=step
		var axis:=Vector3(step.x,0,step.y)*.5
		var a:Vector3=Vector3(at.x,0,at.y)*.25-axis*(.23+view._edge_offset(spans,at,-step))
		var b:Vector3=Vector3(end.x,0,end.y)*.25+axis*(.23+view._edge_offset(spans,end,step))
		if (b-a).dot(axis)<.5:continue
		var lo:=Vector3.UP*.02
		var hi:Vector3=Vector3.UP*(view.WALL_HEIGHT-.02)
		var n:=vertices.size()
		vertices.append_array([a+lo,b+lo,b+hi,a+hi])
		indices.append_array([n,n+1,n+2,n,n+2,n+3])
	if vertices.is_empty():return null
	var faces:=ArrayOccluder3D.new()
	faces.set_arrays(vertices,indices)
	var node:=OccluderInstance3D.new()
	node.occluder=faces
	view.dressing.add_child(node)
	return node

func panel(parent:Node3D,key:String,point:Vector3,yaw:float,sunlit:=false) -> Node3D:
	var wall:=Node3D.new()
	wall.name=key
	wall.position=point
	wall.rotation.y=yaw
	parent.add_child(wall)
	# Batches never straddle a corner, cross a parallel wall or mix faces.
	# All members therefore share both visibility and the cutaway height.
	var group:=Vector4i(roundi(yaw*2/PI),roundi(point.dot(wall.basis.z)*4),
		floori(point.dot(wall.basis.x)/RUN_METRES),int(sunlit))
	if not styles.has(key):styles[key]={}
	var groups:Dictionary=styles[key]
	if not groups.has(group):groups[group]=[]
	groups[group].append(wall)
	return wall

var keys:Array=[]
var points:Array=[]
var style:=0
var parts:Array=[]
var runs:Array=[]
var piece:=0
var cursor:=0

func build(view) -> void:
	advance(view,0)

func advance(view,until:int) -> bool:
	if not keys:keys=styles.keys()
	while style<keys.size():
		if not runs:
			parts=Tiles.pieces(view,keys[style])
			runs=styles[keys[style]].values()
			if until and Time.get_ticks_usec()>=until:return false
		while cursor<runs.size():
			var run:Array=runs[cursor]
			var first:Node3D=run[0]
			# Panels share the first pivot's cutaway scale. Their offsets
			# stay in its horizontal plane for every mesh in the style.
			if not points:
				var inverse:=first.transform.affine_inverse()
				for panel_node:Node3D in run:points.append(inverse*panel_node.position)
			while piece<parts.size():
				Tiles._patch(first,parts[piece][0],parts[piece][1],points)
				piece+=1
				if until and Time.get_ticks_usec()>=until:return false
			points.clear()
			piece=0
			cursor+=1
		cursor=0
		runs=[]
		style+=1
	return true

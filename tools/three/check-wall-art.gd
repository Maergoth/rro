extends SceneTree
## Check the actual extents of wall fixtures along each side of a dining room.
const Art=preload("res://scripts/room_interiors.gd")
var art:=Art.new()
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for edge in ["north","south","west","east"]:
		for divider in ["near","far","room","finish","door","arch","window","glass","switch","kitchen","cabinet"]:
			check_span(edge,divider)
	if failures:push_error("%d wall fixtures crossed a divider or lost their support"%failures)
	else:print("PASS Wall art, clocks, sconces and shelves clear room boundaries, panels and doors on all four walls")
	quit(1 if failures else 0)

func check_span(edge:String,divider:String) -> void:
	art.high=Node3D.new()
	var layout:={"width":32,"height":32,"walls":[]}
	var cells:={}
	var along_x:=edge in ["north","south"]
	var fixed:=0 if edge in ["north","west"] else 31
	var step:=Vector2i.RIGHT if along_x else Vector2i.DOWN
	var origin:=Vector2i(0,fixed) if along_x else Vector2i(fixed,0)
	for i in 32:
		var p:=origin+step*i
		var finish:="oak-panel" if divider=="finish" and i>=16 else "painted-plaster"
		if divider=="glass" and i==16:finish="glass-partition"
		var opening:=divider if i==16 and divider in ["door","arch","window"] else "solid"
		layout.walls.append({"x":p.x,"y":p.y,"edge":edge,"openingType":opening,"wallStyleId":finish})
		cells[p]="kitchen" if divider=="kitchen" else "dining"
	var seam:=origin+step*16
	if divider in ["near","far","kitchen"]:
		var side:="west" if along_x else "north"
		if divider=="near":
			seam-=step
			side="east" if along_x else "south"
		layout.walls.append({"x":seam.x,"y":seam.y,"edge":side,"openingType":"solid","wallStyleId":"oak-panel"})
	elif divider=="room":
		layout.rooms=[{"name":"Private dining","x":16 if along_x else 0,"y":0 if along_x else 16,"width":16 if along_x else 32,"height":32 if along_x else 16}]
	elif divider=="switch":
		var normal:=Vector2i.DOWN if along_x else Vector2i.RIGHT
		if fixed:normal=-normal
		layout.lightSwitch={"x":seam.x+.5-normal.x*.5,"y":seam.y+.5-normal.y*.5,"dx":normal.x,"dy":normal.y}
	var blocked:={}
	if divider=="cabinet":
		blocked[seam]=true
		blocked[seam+step]=true
	art._walls(layout,cells,blocked)
	var axis:=Vector3.AXIS_X if along_x else Vector3.AXIS_Z
	var right:=9. if divider=="cabinet" else 8.5 if divider in ["door","arch","window","glass","switch"] else 8.
	var before:=false
	var after:=false
	for node:MeshInstance3D in art.high.get_children():
		var box:=node.transform*node.get_aabb()
		if box.end[axis]<=8.-.30:before=true
		elif box.position[axis]>=right+.30:after=true
		else:
			if failures<3:push_error("%s at %s %s crosses %.2f to %.2f"%[node.name,edge,divider,box.position[axis],box.end[axis]])
			failures+=1
	if not before or not after:failures+=1
	art.high.free()

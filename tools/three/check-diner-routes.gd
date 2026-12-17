extends SceneTree
## Compare the accelerated room graph with normal player collision checks.
const Diners:=preload("res://scripts/live_diners.gd")
const Motion:=preload("res://scripts/movement.gd")
var diners:=Diners.new()

func _reference(collision:Dictionary,start:Vector2i) -> Dictionary:
	var motion:=Motion.new()
	motion.map=collision
	var distance:={}
	distance[start]=0
	var queue:Array[Vector2i]=[start]
	var cursor:=0
	while cursor<queue.size():
		var cell:=queue[cursor]
		cursor+=1
		motion.position=Vector2(cell)+Vector2(.5,.5)
		for step in Diners.STEPS:
			var next:Vector2i=cell+step
			if not distance.has(next) and motion.allowed(Vector2(next)+Vector2(.5,.5)):
				distance[next]=int(distance[cell])+1
				queue.append(next)
	return distance

func _plan(width:int,height:int) -> Dictionary:
	var flags:=[]
	flags.resize(width*height)
	flags.fill(0)
	return {"collision":{"width":width,"height":height,"cells":flags,"boxes":[]}}

func _initialize() -> void:
	var layout:=_plan(12,9)
	var map:Dictionary=layout.collision
	map.cells[14]=16
	map.cells[12]=1
	map.cells[0]=2
	# One-sided walls from alternate directions and a door halfway along.
	for y in 9:
		if y==4:continue
		map.cells[12*y+5+(y%2)]=2 if y%2==0 else 8
	map.boxes=[[2.5,2.5,4.5,4.5],[6.86,1.86,8.14,3.14],[8.8,4.8,11.2,7.2]]
	diners.door=Vector2i(1,1)
	diners._arrange(layout)
	var reached:=_reference(map,diners.door)
	assert(diners.previous.size()==reached.size() and not diners.previous.has(Vector2i.ZERO))
	for point in reached:
		assert(diners.previous.has(point))
		assert(diners._nearest(diners._center(point))==point)
	# A partial search should find the shortest route in either direction,
	# even when it doesn't touch the tree rooted at the entrance.
	for start in [diners.door,Vector2i(11,6),Vector2i(7,8)]:
		var distances:=_reference(map,start)
		for goal in reached:
			var route:=diners._flood(layout,start,goal)
			assert(route.size()==int(distances[goal])+1)
			for point in route:
				if point!=start:assert(distances[point]==distances[route[point]]+1)
	for aim in [Vector3(-2.,0.,-1.),Vector3(5.,0.,3.),Vector3(.2,0.,.25)]:
		var nearest:=diners._center(diners._nearest(aim)).distance_squared_to(aim)
		for point in reached:assert(nearest<=diners._center(point).distance_squared_to(aim)+.00001)
	var lead:={"actor":{"position":diners._center(diners.door)}}
	var tail:=lead.duplicate(true)
	var target:=diners._center(Vector2i(11,8))
	diners._walk_to(lead,layout,target,0,"party")
	diners._walk_to(tail,layout,target,1,"party")
	assert(lead.path.size()==tail.path.size()+1)
	assert(diners.walks.party.map.size()<reached.size())
	layout.tableSlides=[{"id":"joined","x":4,"y":5}]
	map.boxes.append([3.8,4.8,5.2,6.2])
	diners._arrange(layout)
	assert(not diners.walks and not diners.previous.has(Vector2i(4,5)))
	diners._walk_to(lead,layout,target,0,"party")
	assert(diners.walks.has("party"))
	assert(not diners._flood(layout,diners.door,Vector2i(4,5)))
	assert(diners._crumbs()==diners._crumbs() and diners.crumbs.instance_count==6)
	_profile()
	quit()

func _profile() -> void:
	var layout:=_plan(74,42)
	for y in range(2,39,5):
		for x in range(2,70,5):
			layout.collision.boxes.append([x-.2,y-.2,x+3.2,y+3.2])
	var start:=Time.get_ticks_usec()
	var reference:=_reference(layout.collision,diners.door)
	var before:=Time.get_ticks_usec()
	diners._arrange(layout)
	var ready:=Time.get_ticks_usec()
	assert(diners.previous.size()==reference.size())
	for i in 16:
		var point:=diners._nearest(Vector3(34.+i*.1,0.,18.))
		var route:=diners._flood(layout,Vector2i(71,35),point)
		assert(route.has(point))
	print("Diner routing, 74x42 with 112 tables. Reference flood ",before-start,
		" us, room graph ",ready-before," us, 16 seat routes ",Time.get_ticks_usec()-ready," us.")

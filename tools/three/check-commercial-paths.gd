extends SceneTree
## Deterministic geometry shared by customer walk-in, car and indoor paths.
const Paths=preload("res://scripts/commercial_paths.gd")
const Diners=preload("res://scripts/live_diners.gd")
const Motion=preload("res://scripts/movement.gd")
const W:=32
const H:=28

func _initialize() -> void:
	var cells:=[]
	var inside:={}
	for y in range(3,14):
		for x in range(2,28):
			if x>=12 and x<17:continue
			if y>9 and x>22:continue
			cells.append({"x":x,"y":y,"roomTag":"dining"})
			inside[Vector2i(x,y)]=true
	cells.append({"x":16,"y":16,"roomTag":"outdoor"})
	var stairs:=[{"x":4,"y":4,"level":0}]
	var mask:=PackedByteArray()
	mask.resize(W*H)
	var bay:={"space":"standard","x":10,"y":16,"rotation":90}
	var layout:={"width":W,"height":H,"cells":cells,"parking":[bay],"site":{"stairs":stairs},
		"entrance":{"x":18.5,"y":13.5,"edge":"south"},
		"collision":{"width":W,"height":H,"cells":mask,"boxes":[],"speed":6.,"stairs":stairs}}
	var solids:=Paths.vehicle_solids(layout)
	assert(solids.size()==3)
	for y in H:
		for x in W:
			var covered:=false
			for solid in solids:
				if solid.has_point(Vector2(x+.5,y+.5)*.5):covered=true
			assert(covered==inside.has(Vector2i(x,y)))
	var approach:=Paths.approach(layout)
	assert(approach.size()>=4)
	assert(approach.back()==Paths.center(Vector2i(18,14)))
	var blocked:=Rect2(5.,8.,8.5,4.)
	for i in range(1,approach.size()):
		var start:=Vector2(approach[i-1].x,approach[i-1].z)
		var end:=Vector2(approach[i].x,approach[i].z)
		assert(start.x==end.x or start.y==end.y)
		assert(not blocked.intersects(Rect2(start,end-start).abs().grow(.01)))
	var diners:=Diners.new()
	diners.door=Vector2i(18,13)
	diners._arrange(layout)
	assert(diners.previous.has(Vector2i(3,7)))
	assert(not diners.previous.has(Vector2i(5,7)))
	assert(not diners.previous.has(Vector2i(15,18)))
	var player:=Motion.new()
	player.map=layout.collision
	player.map.upper=[{"cells":mask,"boxes":[]}]
	player.position=Vector2(5.5,11.5)
	for i in 70:player.step(Vector2.UP)
	assert(is_equal_approx(player.elevation,3.))
	for i in 70:player.step(Vector2.DOWN)
	assert(is_zero_approx(player.elevation))
	assert(player.position.distance_to(Vector2(5.5,11.5))<.001)
	print("Commercial paths passed. %d building tiles, %d vehicle rectangles, %d approach points."%[inside.size(),solids.size(),approach.size()])
	quit()

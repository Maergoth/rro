extends SceneTree
## Headless. Exchange the same addresses between the shell and skyline,
## then check the leftover ground against diagonal roads, a path and water.
const City=preload("res://scripts/city_neighborhood.gd")
const Terrain=preload("res://scripts/city_terrain.gd")
const Infill=preload("res://scripts/city_infill.gd")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	run.call_deferred()

func run() -> void:
	var city:=City.new()
	root.add_child(city)
	city.daylight_setup()
	var ground:=Terrain.new()
	city.ground=ground
	city.add_child(ground)
	ground.ground=city.paint.duplicate()
	ground.install_sun(city.paint,city.daylight,city.sun)
	var survey:=Terrain.Survey.new()
	ground.survey=survey
	survey.setup({"nodes":[[0,30],[160,125]],"edges":[[0,1,1,0,0]],
		"water":[[[[0,90],[35,105],[19,160],[0,160]]]]},{"waterBeyondM":640.,"outlets":[]})
	survey.pave(Vector2(115,100),Vector2(135,5),-4.)
	var skyline=city.skyline
	var at:=Vector2(80,80)
	for i in 4:
		var x:=50.+i*18.
		ground.add_pad(Rect2(x-7.,45.,14.,16.),0.)
		skyline.index({"id":str(i),"centerX":x,"centerZ":50.,"width":14.,"depth":16.,
			"padCm":0.,"facing":-1,"lateral":i==3,"stories":5+i*5})
	city.active={"0":true,"1":true}
	skyline.stream(city,at,true)
	var page=skyline.live[Vector2i.ZERO]
	assert(page.batch.multimesh.visible_instance_count==2 and page.ids[page.order[0]]=="2")
	assert(page.colors[page.order[1]].a==20.)
	assert(is_equal_approx(page.poses[3].basis.z.z,16.-.32))
	city.active={"2":true,"3":true}
	skyline.stream(city,at,true)
	assert(page.batch.multimesh.visible_instance_count==2 and page.ids[page.order[0]]=="0")
	skyline.stream(city,Vector2(1800,500),true)
	assert(skyline.live.is_empty())
	city.active.clear()
	skyline.stream(city,at,true)
	assert(skyline.live[Vector2i.ZERO].batch.multimesh.visible_instance_count==4)
	var blocks:=Infill.footprints(city,Vector2i.ZERO)
	assert(not blocks.is_empty())
	city.infill_cache.clear()
	assert(blocks==Infill.footprints(city,Vector2i.ZERO))
	assert(Infill.footprints(city,Vector2i(5,5)).is_empty())
	for b:Rect2 in blocks:
		assert(Infill.covered(b.get_center(),city))
		assert(b.size.x>=8. and b.size.x<=28. and b.size.y>=8. and b.size.y<=35.)
		for pad in ground.pads[Vector2i.ZERO]:assert(not b.intersects(pad.box))
		for other in blocks:
			if other!=b:assert(not b.grow(.9).intersects(other))
		for i in int(b.size.x)+1:
			for j in int(b.size.y)+1:
				var p:=b.position+Vector2(i,j)
				assert(not survey.inside_road(p,10.) and not survey.water_at(p))
				assert(p.distance_to(Geometry2D.get_closest_point_to_segment(p,Vector2(115,100),Vector2(135,5)))>2.)
	print("Skyline swaps and ",blocks.size()," infill buildings passed.")
	city.queue_free()
	quit()

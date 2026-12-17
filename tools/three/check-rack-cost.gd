extends SceneTree
## Measure the CPU cost of an actual changing load, excluding scene startup.
func _initialize() -> void:
	var racks=preload("res://scripts/dish_racks.gd").new()
	var samples:Array[int]=[]
	var shelf:Array[int]=[]
	for count in range(1,37):
		var start:=Time.get_ticks_usec()
		var basket:Mesh=racks.basket(true,36,count,true,[],false,floori(float(count)/4.))
		samples.append(Time.get_ticks_usec()-start)
		assert(basket.get_surface_count()==1)
		start=Time.get_ticks_usec()
		racks.shelf_stack(true,count,floori(float(count)/4.))
		shelf.append(Time.get_ticks_usec()-start)
	for series in [samples,shelf]:
		series.sort()
		print("Median %.3f ms, p95 %.3f, peak %.3f"%[series[18]*.001,series[34]*.001,series[35]*.001])
	quit()

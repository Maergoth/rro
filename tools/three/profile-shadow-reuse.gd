extends "check-restaurant-shadows.gd"
## Compare live incremental rebuilds with an exhaustive pass over every
## caster. Includes capture, scene metadata and mips. Headless mode has
## no real GPU upload or drawing cost.
const Cache=preload("res://scripts/fixture_shadow_cache.gd")
const STEPS:=33
const WARMUP:=3

class Full extends Cache:
	func _near(_source:Vector3,_reach:float,_slot:int) -> Array[AABB]:
		return blockers

func raster(cache:Cache,from_scratch:=false) -> int:
	var start:=Time.get_ticks_usec()
	if from_scratch:cache._last=null
	cache.ensure(room)
	return Time.get_ticks_usec()-start

func image(cache:Cache) -> PackedByteArray:
	var side:=cache.tiles*Cache.TILE
	var mask:=Image.create_from_data(side,side,false,Image.FORMAT_R8,cache._last.pixels)
	mask.generate_mipmaps()
	return mask.get_data()

func trial(w:int,h:int) -> void:
	var layout:=kitchen()
	layout.width=w
	layout.height=h
	layout.cells=[]
	for x in w:
		for y in h:
			layout.cells.append({"x":x,"y":y,"roomTag":"kitchen","surfaceId":"quarry-tile"})
	for x in range(1,w-3,5):
		for y in range(5,h-3,5):
			layout.objects.append({"id":"table%d-%d"%[x,y],"definitionId":"table-four","x":x,"y":y,"rotation":0})
	room.stage(layout)
	var model:Node3D=room.placed["table16-10"]
	var at:=model.position
	var full:=Full.new()
	var indexed:=Cache.new()
	var live:=room.fixed_shadows
	var prior:=image(live)
	var base:=[]
	var fresh:=[]
	var partial:=[]
	var seen:={}
	var changed_pixels:=0
	var matches:=true
	# Move, remove and restore the same table. Alternate timing order to
	# reduce bias. Live edits build on the previous incremental result.
	for i in STEPS:
		model.visible=(i%3)!=1
		model.position=at+Vector3(.5,0.,0.) if (i%3)==0 else at
		room.diners.positions_key+=1
		var control:int
		var cold:int
		var edited:int
		if i%2:
			control=raster(full,true)
			edited=raster(live)
		else:
			edited=raster(live)
			control=raster(full,true)
		cold=raster(indexed,true)
		var data:=image(full)
		if data!=prior:changed_pixels+=1
		if data!=image(indexed) or indexed.entries!=full.entries:matches=false
		if data!=image(live) or live.entries!=full.entries:matches=false
		seen[i%3]=live.rebuilt
		if i>=WARMUP:
			base.append(control)
			fresh.append(cold)
			partial.append(edited)
		prior=data
	check(matches,"At least one indexed or incremental mask or draw record differed from the exhaustive bake")
	check(changed_pixels==STEPS,"At least one edit did not change the shadow mask")
	check(seen.values().max()<live.lamps.size(),"Trial exhausted the full light list")
	print("Shadow reuse ",JSON.stringify({
		"grid":[w,h],"lamps":live.lamps.size(),"blockers":live._last.boxes.size(),
		"changed_images":changed_pixels,"tiles_rebuilt":seen,"retained_image_bytes":live._last.pixels.size(),
		"full_us_med":median(base),"indexed_full_us_med":median(fresh),
		"incremental_us_med":median(partial),"n":base.size(),"match":matches
	}))
	full.clear()
	indexed.clear()

func median(samples:Array) -> float:
	samples.sort()
	var mid:=samples.size()>>1
	if samples.size()%2:return samples[mid]
	return .5*(samples[mid-1]+samples[mid])

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	Video.values={"fps":60,"vsync":false,"lighting":3,"shadows":3,"reflections":0}
	room.playable=true
	root.add_child(room)
	room.set_process(false)
	room.eye_level(true)
	trial(44,18)
	trial(76,40)
	room.queue_free()
	await process_frame
	quit(1 if failed else 0)

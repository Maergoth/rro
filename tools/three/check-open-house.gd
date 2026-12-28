extends "check-home-doors.gd"
## Inspect an address from the pavement, through the real doorway and back.
const Travel=preload("res://scripts/travel.gd")

func inspect_address(model:String,facing:int) -> void:
	var data:=layout(model)
	var district:=street_data(data.outside.snapshot,facing,"right")
	var place:=home.merged({"id":"tour-22","ownerId":"","tour":true,"mine":false,"accessible":true,
		"exterior":data.outside.exterior,"snapshot":data.outside.snapshot,"stories":data.outside.stories},true)
	data.home.tenure="preview"
	data.home.erase("siteId")
	data.preview=true
	data.tourSite=place
	if model=="studio":
		place.apartmentFloor=1
		place.apartmentStories=3
		place.exterior={"objects":[]}
		data.home.apartmentFloor=1
		data.home.apartmentStories=3
	var trip:=Travel.new()
	root.add_child(trip)
	trip.game=self
	trip.region=data.regionId
	var b:=make(district)
	b.reparent(trip,false)
	trip.street=b
	b.enter.connect(trip.arrive)
	var threshold:=Travel.Threshold.new()
	threshold.trip=trip
	trip.threshold=threshold
	trip.add_child(threshold)
	threshold.set_process(false)
	b.position_2d=b.point(place)+Vector2(1.,6.*facing)
	var start:=b.position_2d
	var original:Array=b.map_blocks[b.Preparation.cell(place)].duplicate(true)
	trip.start_tour(data)
	var tour=trip.tour
	var staged=threshold.staged
	check(start==b.position_2d and b.visible and not tour.builder,"Sign leaves feet on pavement")
	var key:=Vector2i(2,staged.draft.entry.x)
	var doors:=b.house_entrances(place)
	check(doors.has(key),"Surveyed model and real opening agree")
	if not doors.has(key):
		trip.free()
		return
	var handle:Transform2D=doors[key]
	b.position_2d=handle.origin+handle.y*.6
	b.stair_height=float(place.get("apartmentFloor",0))*b.Block.Facade.STOREY
	b.yaw=facing_angle(-handle.y)
	b.pitch=0.
	b.update_camera()
	b.nearest()
	check(b.nearby==place and b.nearby_door==key,"Aim at door to enter")
	press(b,KEY_E)
	for i in 240:
		threshold.step(.016)
		if tour.builder:break
		if i%4==0:await process_frame
	var builder=tour.builder
	check(is_instance_valid(builder),"Walk through staged door")
	if is_instance_valid(builder):
		check(not b.visible and builder.view==staged and builder.view.viewport_3d.world_3d==b.stage.world_3d,"Adopt staged room and original street world")
		check(builder.touring and not builder.can_move and not builder.session and requested.is_empty(),"No visit, build or inventory rights")
		builder.toggle_view()
		check(builder.view.eye_view,"Stay on foot")
		builder.view.exit_door=key
		builder.exit_to_street()
		for i in 180:
			if not tour.builder:break
			tour.frontage.stride(.016)
		check(b.visible and not b.frozen and b.get_parent()==trip and not tour.builder,"Walk out onto same street")
		check(b.position_2d.distance_to(handle.origin)<1. and b.walkable(b.position_2d),"Return to correct landing")
		check(b.house_entrances(place).has(key),"Keep stairs for descent")
		tour.finish()
		check(not b.tour_place and b.map_blocks[b.Preparation.cell(place)]==original,"Restore original block records")
	trip.free()
	await process_frame

func run() -> void:
	if not configure_benchmark():return
	await inspect_address("studio",-1)
	await inspect_address("townhouse",1)
	print("Street tours ",errors)
	quit(0 if errors.is_empty() else 1)

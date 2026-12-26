extends "check-commute-street.gd"
## Headless, with actual streamed lamp positions and both bumper lights.
const Video=preload("res://scripts/video_settings.gd")
const Lamps=preload("res://scripts/car_headlights.gd")

func person(view:Street,at:Vector2,vehicle:=false) -> Dictionary:
	var node:=Node3D.new()
	view.district.add_child(node)
	var g:={"node":node,"point":at,"dir":Vector2.UP,"width":1.9,"length":4.2}
	if vehicle:view.activity.cars.append(g)
	else:view.activity.walkers.append(g)
	return g

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Video.preset("Ultra")
	var view:=make(fixture(23.))
	view.activity.set_process(false)
	var shade=view.activity.shadows
	var post:Vector2=view.batches[Vector2i(4,4)].lamp_points.front()
	view.position_2d=post+Vector2(0.,6.)
	view.car.position=Vector3(view.position_2d.x,0.,view.position_2d.y)
	view.car.rotation=Vector3.ZERO
	view.driving=true
	if not view.lamps:
		view.lamps=Lamps.new()
		view.lens.add_child(view.lamps)
		view.lamps.setup(view)
	view.lamps.update(view,true,false)
	var walker:=person(view,post+Vector2(.25,-1.))
	for i in 14:shade.update(view,1./60.)
	check(not Video.rt_mask() and shade.posts.has(post),"Street shadows must work without RT")
	check(shade.road.count>=1 and shade.beam.count==2,"Missing real lamp or bumper shadow")
	var projected:Vector4=shade.road.axes[shade.road.ids.find(walker.node.get_instance_id())]
	check(projected.z>0. and projected.w<0.,"Street shadow must extend away from the lamp")
	check(shade.beam.axes[0].z*shade.beam.axes[1].z<0.,"Both headlights used one centre")
	check(view.asphalt.get_shader_parameter("projected_count")==shade.road.count and view.lamps.beam.get_shader_parameter("projected_count")==2,"Shadow parameters did not reach materials")
	walker.node.hide()
	shade.update(view,1./60.)
	check(shade.beam.widths[0].y>.7 and shade.beam.widths[0].y<.94,"Disappearing actor snapped")
	for i in 14:shade.update(view,1./60.)
	check(not shade.beam.count,"Hidden walker retained projection")
	walker.node.show()
	for i in 13:person(view,post+Vector2(i*.34-2.,-.2-i*.16))
	for i in 12:person(view,post+Vector2(i*.42-2.,-1.-i*.35),true)
	var elapsed:=PackedInt64Array()
	var peak:=0
	for i in 600:
		for g in view.activity.cars:g.point.y+=.01*cos(i*.12)
		var started:=Time.get_ticks_usec()
		shade.update(view,1./60.)
		elapsed.append(Time.get_ticks_usec()-started)
		peak=maxi(peak,maxi(shade.road.count,shade.beam.count))
	elapsed.sort()
	check(peak==8 and shade.beam.count==8,"Crowded pool exceeded the projection limit")
	print("Street shadow selection, 26 casters, 600 samples, peak per material ",peak,", median us ",elapsed[300],", p95 us ",elapsed[570])
	view.paint.set_shader_parameter("day",1.)
	view.lamps.update(view,true,true)
	for i in 14:shade.update(view,1./60.)
	check(not shade.road.count and shade.throw_m==50. and shade.beam.count,"Daylight or high-beam selection failed")
	Video.values.shadows=2
	for i in 14:shade.update(view,1./60.)
	check(not shade.beam.count and not view.lamps.beam.get_shader_parameter("projected_count"),"Lower tier retained dynamic shadows")
	view.free()
	if not errors:print("PASS Street lamp and headlight projection, source direction, fade, daylight, lower settings and cap")
	quit(1 if errors else 0)

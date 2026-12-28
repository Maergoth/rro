extends "profile-relay.gd"
## Inspect the same moving pose front and back on two staged revisions.
## prepare_street enforces an unfocusable, offscreen window without input.

func run() -> void:
	var street:=await prepare_street()
	if not street:return
	var actor:Node3D=street.activity.walkers.back().node
	var target:=actor.global_position+Vector3.UP*.94
	street.sunlight.next_sample=Time.get_ticks_msec()+120000
	for direction in [-1.,1.]:
		street.lens.position=target+Vector3(.19,.45,3.63*direction)
		street.lens.look_at(target)
		street.sunlight.update(street,false)
		for weight in [1,3,0]:
			Display.values.ink=weight
			Display.apply_quality(root)
			var side:="front" if direction<0. else "back"
			var label:="outline-%s-%s"%[side,["off","fine","medium","bold"][weight]]
			await shot(label)
			if DisplayServer.get_name()!="headless":
				var frame:=root.get_texture().get_image()
				var detail:=frame.get_region(Rect2i(frame.get_size()/2-Vector2i(144,208),Vector2i(288,416)))
				check(detail.save_png(output.path_join(label+"-crop.png"))==OK,"Saving detail")
	street.free()
	await process_frame
	quit(int(not errors.is_empty()))

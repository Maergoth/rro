extends "check-world-stove.gd"
## Switch hot pans in the physical kitchen, even when every burner is in use.
const Recipe=preload("res://scripts/recipe_target.gd")
const TimerDial=preload("res://scripts/egg_timer.gd")

func check_full_range(station) -> void:
	assert(Recipe.cook_time(480)=="8:00" and Recipe.cook_time(90)=="1:30" and Recipe.cook_time(6.9)=="0:07")
	for tick in 219:
		var seconds:=TimerDial.wind(tick*2.)
		assert(seconds==(tick if tick<=60 else 60+(tick-60)*5 if tick<=168 else 600+(tick-168)*60))
	assert(TimerDial.wind(900.)==3600 and TimerDial.wind(-80.)==0)
	assert(room.iso.grill.live.size()==6)
	assert(station.grill_queue.buttons[data.waiting].disabled)
	await frame("career-pan-shared")
	for change in [[data.first,data.taskId,data.swap,data.swapped,0],[data.taskId,data.first,data.resume,data.resumed,2]]:
		var ticket:Button=station.grill_queue.buttons[change[0]]
		assert(not ticket.disabled)
		ticket.pressed.emit()
		assert(link.sent=="kitchen.focus" and link.body.taskId==change[0] and link.body.from==change[1])
		station.acknowledge(link.sent,change[2])
		apply(change[3])
		await settle()
		assert(game.activity_window==station and station.pan_active and station.workspace.grill_focus==change[4])
		assert(game.latest_snapshot.kitchen.occupied==6 and room.iso.grill.live.size()==6)
		assert(game.latest_snapshot.kitchen.burners.filter(func(b):return b.attended).size()==1)
		assert(not game.latest_snapshot.kitchen.timers.any(func(t):return t.alarm!=null))
	assert(roundi(absf(station.workspace.turn_degrees))==90 and station.workspace.flips==2)
	await frame("career-pan-focus")
	print("Verified shared burners, disabled seventh ticket, two-cook takeover and independent pan rotations")

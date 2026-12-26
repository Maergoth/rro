extends RefCounted
## A counter and its tickets are real pick targets. Servers only ever see
## existing ticket IDs, with the same claim check as a task from the floor.
const Glass=preload("res://scripts/table_glass.gd")
var shelves:Dictionary={}

func sync(hud) -> void:
	var keep:={}
	for station in hud.events:
		if station.key not in ["service-station","bar-well"]:continue
		var model:Node3D=hud.room.iso.placed.get(station.objectId)
		if not is_instance_valid(model):continue
		var jobs:=[]
		for job in station.jobs:
			var ctx:Dictionary=job.context
			if not hud._drink_pickup(job) or ctx.get("practice") or ctx.get("guestChallenge"):continue
			if ctx.get("freePour") and not ctx.get("dispenserId") and ctx.get("pouredBy")!=hud.room.local_id:continue
			if job.get("challengeKind")=="tray":jobs.append(job)
		if not jobs:continue
		var view=hud.room.iso
		var glasses:=[]
		if station.key=="bar-well":
			for cup in view.bar_art.stations.get(station.objectId,[]):
				if not cup.visible:continue
				for job in jobs:
					var key:String=cup.get_meta("glass_id","")
					if key and (job.context.get("barGlass")==key or job.id==key or key in job.context.get("barGlasses",[])):
						glasses.append(target(cup,job))
						break
		else:
			var shelf:Node3D=model.get_node_or_null("DrinkRail")
			if not shelf:
				shelf=Node3D.new()
				shelf.name="DrinkRail"
				model.add_child(shelf)
				shelves[station.objectId]=shelf
			keep[station.objectId]=true
			# Two rows over the dry counter in front of the brewer. Each
			# round has its own representative glass, quantity and ticket.
			var occupied:={}
			for job in jobs:
				if job.context.get("dispensedSlot"):occupied[int(job.context.dispensedSlot)-1]=true
			var available:=range(8).filter(func(slot):return not occupied.has(slot))
			var n:=0
			for i in jobs.size():
				var pad:=int(jobs[i].context.get("dispensedSlot",0))-1
				if pad<0:
					if not available:continue
					pad=available.pop_front()
				var job:Dictionary=jobs[i]
				var cup:Glass
				if n<shelf.get_child_count():cup=shelf.get_child(n)
				else:
					cup=Glass.new()
					shelf.add_child(cup)
				cup.position=Vector3(-.374+.217*(pad%4),.924,.34-.2*(pad>>2))
				n+=1
				var ctx:Dictionary=job.context
				var details:Dictionary=ctx.get("servingDetails",{})
				cup.fill_with(details.get("id",ctx.get("drinkId","water")),details,0,view.serving_trays)
				cup.show()
				var where:="Open pour"
				if job.get("partyId"):
					where=ctx.get("ticketLabel","")
					if not where:
						for party in hud.data.parties:
							if party.id==job.partyId:where=party.tableLabel
					var seats:Array=ctx.get("loadSeats",[])
					if seats.size()==1:where+=" · Seat %d"%int(seats[0])
				var count:=int(ctx.get("drinkTray",1))
				var label:String=("%d × "%count if count>1 else "")+str(ctx.get("drinkLabel",cup.drink.capitalize()))
				view.bar_art.pass_ticket(cup,label,where,Vector3(.106,.03,.027),1.)
				glasses.append(target(cup,job))
			for i in range(n,shelf.get_child_count()):shelf.get_child(i).hide()
		if glasses:
			station.glasses=glasses
			var rounds:={}
			for item in glasses:rounds[item.job.id]=item.job
			station.rounds=rounds.values()
	for id in shelves.keys():
		if keep.has(id):continue
		if is_instance_valid(shelves[id]):shelves[id].free()
		shelves.erase(id)

func target(cup:Glass,job:Dictionary) -> Dictionary:
	var body:=cup.get_aabb()
	# Do not target the long straw, garnish or rim of an adjacent glass.
	var radius:=clampf(body.size.x*.5,.047,.068)
	var box:=AABB(Vector3(-radius,0,-radius),Vector3(radius*2.,clampf(body.size.y,.105,.235),radius*2.))
	var slip:MeshInstance3D=cup.get_node("PassSlip")
	return {"job":job,"title":cup.get_meta("ticket"),"glass":cup.global_transform*box,
		"paper":slip.global_transform*slip.get_aabb()}

func aimed(place:Dictionary,lens:Camera3D) -> Dictionary:
	var closest:=2.5
	var chosen:Dictionary={}
	for item in place.glasses:
		for box:AABB in [item.glass,item.paper]:
			var hit=box.intersects_ray(lens.global_position,-lens.global_basis.z)
			if hit==null:continue
			var distance:=lens.global_position.distance_to(hit)
			if distance>=closest:continue
			closest=distance
			chosen=item
	if not chosen:return {}
	var more:="   ·   Shift + E   Round" if place.rounds.size()>1 else ""
	return place.merged({"pickup":chosen.job.id,"title":str(chosen.title)+more,"hit_distance":closest},true)

func take(hud,aim:Dictionary,combine:bool) -> void:
	# A colleague can take the same glass during a click. Never re-target
	# to its neighbor or the next ticket occupying that slot.
	for place in hud.events:
		if place.get("objectId")!=aim.objectId or not place.has("rounds") or not hud._in_reach(place):continue
		for task in place.rounds:
			if task.id!=aim.pickup:continue
			var aboard:int=hud._tray_spaces_used()
			var count:=int(task.context.get("drinkTray",1))
			if not hud._require_tray(aboard+count):return
			var batch:Dictionary=hud._drink_batch(place.rounds,hud._tray_capacity()-aboard,task.id) if combine else {}
			hud._close_picker()
			hud.game.begin_activity(task.merged({"drinkLoads":batch.ids.slice(1)}) if batch else task)
			return
	hud.game.show_status("That glass is no longer in reach.")

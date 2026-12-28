extends RefCounted
## The counter targets the glass under the crosshair. Ticketed rounds use
## their tasks. Open drinks must still occupy the same pad when claimed.
const Glass=preload("res://scripts/table_glass.gd")
var shelves:Dictionary={}
var claims:Dictionary={}

func sync(hud) -> void:
	var keep:={}
	var loose:={}
	for row in hud.data.get("bar",{}).get("ready",[]):
		if row.get("openPour") and row.get("id"):loose[row.id]=row
	for id in claims.keys():
		if not loose.has(id):claims.erase(id)
	for station in hud.events:
		if station.key not in ["service-station","bar-well"]:continue
		station.erase("glasses")
		station.erase("rounds")
		var model:Node3D=hud.room.iso.placed.get(station.objectId)
		if not is_instance_valid(model):continue
		var jobs:=[]
		for job in station.jobs:
			var ctx:Dictionary=job.context
			if not hud._drink_pickup(job) or ctx.get("practice") or ctx.get("guestChallenge"):continue
			if ctx.get("freePour") and not ctx.get("dispenserId") and ctx.get("pouredBy")!=hud.room.local_id:continue
			if job.get("challengeKind")=="tray":jobs.append(job)
		if not jobs and (station.key!="bar-well" or not loose):continue
		var view=hud.room.iso
		var glasses:=[]
		if station.key=="bar-well":
			var cups:Array=view.bar_art.stations.get(station.objectId,[])
			for i in cups.size():
				var cup:Glass=cups[i]
				if not cup.visible:continue
				var key:String=cup.get_meta("glass_id","")
				if loose.has(key) and loose[key].wellId==station.objectId and int(loose[key].slot)==i+1:
					glasses.append(target(cup,{}).merged({"preparedId":key,"slot":i+1}))
					continue
				for job in jobs:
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
			for item in glasses:
				if item.job:rounds[item.job.id]=item.job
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
	if chosen.has("preparedId"):
		return place.merged({"pickup":chosen.preparedId,"preparedId":chosen.preparedId,"slot":chosen.slot,
			"title":"Take "+str(chosen.title),"hit_distance":closest},true)
	var more:="   ·   Shift + E   Round" if place.rounds.size()>1 else ""
	return place.merged({"pickup":chosen.job.id,"title":str(chosen.title)+more,"hit_distance":closest},true)

func take(hud,aim:Dictionary,combine:bool) -> void:
	# A colleague can take the same glass during a click. Never re-target
	# to its neighbor or the next ticket occupying that slot.
	for place in hud.events:
		if place.get("objectId")!=aim.objectId or not place.has("rounds") or not hud._in_reach(place):continue
		if aim.has("preparedId"):
			if not place.glasses.any(func(item):return item.get("preparedId")==aim.preparedId and item.slot==aim.slot):break
			if not hud.data.get("bar",{}).get("ready",[]).any(func(item):return item.get("id")==aim.preparedId and item.get("openPour") and item.wellId==place.objectId and int(item.slot)==aim.slot):break
			if claims.has(aim.preparedId) or not hud._require_tray(hud._tray_spaces_used()+1):return
			hud._close_picker()
			var live=hud.game.realtime
			if not live.command_rejected.is_connected(_retry):live.command_rejected.connect(_retry)
			claims[aim.preparedId]=live.send_command("bar.claim",hud.game.current_shift_id,
				{"wellId":place.objectId,"slot":aim.slot,"preparedId":aim.preparedId,"destination":"carry"})
			return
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

func _retry(command:String,_message:String) -> void:
	var id=claims.find_key(command)
	if id!=null:claims.erase(id)

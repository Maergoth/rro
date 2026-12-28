extends RefCounted
## Reconstruct the same local commutes from the shared survey and clock.
## Residents are street actors. Their trips never claim a real shift slot.
const SESSIONS:=["Breakfast","Lunch","Dinner"]
const OPEN:=[7,11,17] # regional-time.ts, each service period lasts three hours.
const ROLES:=["cook","host-busser","server","dishwasher"]
const GIVEN:=["Ari","Taylor","Morgan","Robin","Sam","Casey","Remy","Jess","Lee","Jamie","Alex","Sydney","Ash","Cameron"]
const FAMILY:=["Reed","Nguyen","Silva","Patel","Chen","Brown","Walker","Kim","Brownlee","Foster","Kelly","Wilson","Santos","Gill","Martin","Gomez"]
const LOCAL:={
	"fr":[["Camille","Noé","Lou","Charlie","Jules","Maxime","Alix","Eden"],["Martin","Leroy","Diaz","Dubois","Laurent","Petit","Mercier","Roux"]],
	"jp":[["Haru","Ren","Kei","Rin","Nao","Sora","Akira","Yuki"],["Mori","Aoki","Ito","Hayashi","Sato","Tanaka","Arai","Kato"]],
	"mx":[["Cruz","Dani","Ariel","Alex","Paz","Sol","Ángel","Guadalupe"],["Moreno","Díaz","Castro","Reyes","Lara","García","Ríos","Luna"]]
}

static func full_name(region:String,id:String) -> String:
	var names:Array=LOCAL.get(region.left(2),[GIVEN,FAMILY])
	return names[0][hash(id+"/first")%names[0].size()]+" "+names[1][hash(id+"/last")%names[1].size()]

static func local_time(clock:Dictionary,stamp:float) -> float:
	# The region service clock already accounts for local daylight saving.
	# Recover seconds within the minute from the server timestamp.
	var time:=str(clock.localTime)
	return int(time.get_slice(":",0))*3600.+int(time.get_slice(":",1))*60.+fposmod(stamp,60.)

static func shifts(region:String,venue:String,room:Dictionary,planned:Dictionary) -> Array[Dictionary]:
	var homes:Array[String]=[]
	for home:String in planned:
		if home!="court":homes.append(home)
	var workers:Array[Dictionary]=[]
	var roster:Array=room.get("residents",[])
	var next_worker:=0
	if not homes:return workers
	homes.sort()
	var tables:=0
	for item:Dictionary in room.layout.objects:
		if str(item.definitionId).begins_with("table-") and item.get("state")!="broken":tables+=1
	# Choose a walkable subset of each service crew. Larger dining rooms
	# draw an extra local worker during lunch and dinner.
	for session in OPEN.size():
		var count:=mini(homes.size(),1+int(tables>=4)+int(tables>=8 and session>0))
		if roster:count=mini(count,roster.size())
		for i in count:
			var home:=homes[(session+i)%homes.size()]
			var id:=home+"/worker/"+venue+"/"+str(session)
			var seed_value:=hash(id)
			var role:String=ROLES[(session+i)%ROLES.size()]
			var person:=full_name(region,id)
			if roster:
				# The same seed and uniform are used by live_coworkers.gd.
				# A small venue can have a worker cover multiple services.
				var slot:Dictionary=roster[next_worker%roster.size()]
				next_worker+=1
				person=slot.name
				role=slot.roleId
				home=homes[hash(venue+person)%homes.size()]
				id=home+"/worker/"+venue+"/"+person+"/"+str(session)
				seed_value=hash(id)
			var prep:=35 if role=="cook" else 18 if role=="host-busser" else 8
			var cleanup:=34 if role=="dishwasher" else 15
			var start:=int(OPEN[session])*3600
			workers.append({"id":id,"home":home,"work":venue,"role":role,"session":SESSIONS[session],
				"name":person,"identity":venue+person if roster else id,"workplace":room.restaurant.name,
				"arrival":start-prep*60-seed_value%400,"departure":start+10800+cleanup*60+(seed_value>>9)%600})
	return workers

# Keep the existing walk at each end. The car runs forward around its
# circuit in both directions, so the two travel times may be different.
static func commute(record:Dictionary,seconds:float) -> Dictionary:
	var pool:Dictionary=record.pool
	var t:=fposmod(seconds-record.delay,86400.)
	var inbound:bool=t<record.departure
	var full:float=record.length/record.speed
	var tail:float=full-pool.last
	var distance:float=pool.there if inbound else pool.back
	var duration:float=distance/pool.path.speed
	var start:float=record.arrival-tail-duration-4. if inbound else record.departure+tail
	var phase:=t-start
	var walking:float=pool.first+phase if inbound else pool.last-phase
	if phase>=duration+4.:
		walking=pool.last+phase-duration-4. if inbound else pool.first-phase+duration+4.
	elif phase>=2.:
		walking=-1.
	elif phase>=0.:
		walking=pool.first if inbound else pool.last
	return {"inbound":inbound,"seconds":walking,"phase":phase,"duration":duration,"distance":distance,
		"pickup":pool.home if inbound else pool.work}

static func progress(record:Dictionary,seconds:float) -> Dictionary:
	var travel:float=record.length/record.speed
	if record.has("pool"):
		var leg:=commute(record,seconds)
		if leg.seconds<0. or leg.seconds>travel+.001:return {}
		return leg
	var t:=fposmod(seconds-record.delay,86400.)
	var arriving:float=t-record.arrival
	var leaving:float=t-record.departure
	if arriving>=-travel and arriving<=2.:
		return {"seconds":minf(travel,travel+arriving),"inbound":true}
	if leaving>=0. and leaving<=travel:
		return {"seconds":travel-leaving,"inbound":false}
	return {}

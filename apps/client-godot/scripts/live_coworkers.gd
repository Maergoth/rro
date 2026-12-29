extends RefCounted
const Walk=preload("res://scripts/movement.gd")
const Turn=preload("res://scripts/character_turn.gd")
const Idle=preload("res://scripts/standing_idle.gd")
var cadence:=preload("res://scripts/pose_cadence.gd").new()
## Real shifts follow the host's aisle positions. Older replays and previews
## without those positions still choose a nearby working spot locally.
const STATIONS:={
	"host-busser":["host-stand","dining"],"server":["service-station","pass"],
	"bartender":["bar-well"],
	"manager":["dining"],"dishwasher":["dish-machine"],
	"chef":["pass"],"cook":["range","prep"]
}
const JOBS:={
	"cook-knife-prep":"prep","cook-heat-control":"range","chef-plate-inspection":"pass",
	"server-beverage-discovery":"service-station","host-busser-arrival-dialogue":"host-stand"
}
const COUNTERS:=["host-stand","service-station","range","prep","pass","dish-machine"]
const BADGES:={"common":Color("e3eef0"),"uncommon":Color("a0efb7"),"rare":Color("9edaff"),"epic":Color("ddb0ff"),"legendary":Color("ffdc80")}
var crew:={}
var stations:={}
var machine_id:=""
const Racks=preload("res://scripts/dish_racks.gd")
var cells:={}
var signature:=-1
var clock:=0.

func _build(view,layout: Dictionary) -> void:
	signature=view.map_hash
	stations.clear()
	for item in layout.objects:
		if not view.placed.has(item.id):continue
		if not stations.has(item.definitionId):stations[item.definitionId]=[]
		stations[item.definitionId].append(item.id)
		if item.definitionId!="dish-machine" and Racks.machine(item.definitionId):
			if not stations.has("dish-machine"):stations["dish-machine"]=[]
			stations["dish-machine"].append(item.id)
		if item.definitionId.ends_with("-expo-pass") or item.definitionId=="expo-pass-heated":
			if not stations.has("pass"):stations["pass"]=[]
			stations["pass"].append(item.id)
		var model_data:Dictionary=view.library.index[view.placed[item.id].get_meta("model_key")]
		if model_data.get("seats"):
			if not stations.has("dining"):stations.dining=[]
			stations.dining.append(item.id)
	var entry: Dictionary=layout.get("entrance",{})
	var door:=Vector2i(entry.get("x",.5),entry.get("y",.5))
	# The diners' flood already checks walls, doors and fixture footprints.
	# Prep can have no diners, so derive the reachable aisle set here too.
	cells=view.diners._flood(layout,door).duplicate()
	cells.erase(door)

func _target(view,slot: Dictionary) -> String:
	var well:=str(slot.npc.get("returnTo",slot.npc.get("stop",slot.npc.get("pickup","")))).trim_suffix(":pickup")
	if not well.is_empty() and well in stations.get("bar-well",[]):return well
	if slot.npc.has("applianceId") and view.placed.has(slot.npc.applianceId):return str(slot.npc.applianceId)
	var role: String=slot.npc.get("roleId",slot.roleId)
	var job: String=slot.npc.activityId if slot.npc.get("activityId") else ""
	var table: String=slot.npc.tableObjectId if slot.npc.get("tableObjectId") else ""
	var home: Array=STATIONS.get(role,["host-stand"])
	var index:=int(slot.slotIndex)
	if table and slot.npc.has("leadingPartyId") and view.placed.has(table):return table
	if table and view.placed.has(table) and role in ["server","host-busser","manager"] and not JOBS.has(job) and not slot.npc.has("pickup") and not slot.npc.has("returnTo"):
		return table
	var kind: String=slot.npc.get("returnTo",slot.npc.get("pickup",JOBS.get(job,home[index%home.size()])))
	if kind=="dish-machine" and view.placed.has(machine_id):return machine_id
	var choices: Array=stations.get(kind,[])
	if not choices and role=="server":choices=stations.get("pass" if kind=="service-station" else "service-station",[])
	if kind=="dining":
		# Cover separate sections during prep and between assignments.
		if role=="host-busser":index=floori(choices.size()*.5)
	return str(choices[index%choices.size()]) if choices else ""

func _make(view,identity: String,role: String,location: Vector3,prepared=null) -> Dictionary:
	# Match the employee portrait in District Explorer, including both dyes.
	var seed_value:=absi(identity.hash())
	var style: Dictionary=view.appearance.employee(identity,role)
	var actor=prepared
	if not actor:
		actor=view.wardrobe.new()
		view.room.add_child(actor)
		actor.setup(view.renderer.load_art)
	actor.equip(view.wardrobe.outfit(style))
	actor.style(style)
	actor.scale=Vector3.ONE*view.ACTOR_SCALE
	actor.position=location
	actor.show()
	view.renderer.contours.clear()
	var tag:=view.badge(actor,"",2.06,Color("c2f8f0")) as Label3D
	tag.font_size=32
	tag.visible=false
	return {"actor":actor,"identity":identity,"tag":tag,"style":style,"role":role,"goal":location,
		"clock":float(seed_value%900)/100.,"variant":seed_value,"moved":-1.,"path":[],"stride":0.,"yaw":0.,"weight":0.}

func _spot(view,station: String,role: String,used: Array[Vector3]) -> Vector3:
	var obj:=view.placed.get(station) as Node3D
	var focus: Vector3=obj.position if obj else view.focus
	var front: Vector3=obj.basis.z if obj else Vector3.ZERO
	var edge:=0.
	for kind in COUNTERS:
		if obj and station in stations.get(kind,[]):
			if kind=="pass" and role=="server":front=-front
			var footprint: Array=view.library.index[obj.get_meta("model_key")].footprint
			edge=.25*float(footprint[1])
			break
	var camera:=Vector3(sin(view.angle),0,cos(view.angle))
	var best:=INF
	var point:=Vector3.ZERO
	for cell in cells:
		var candidate:Vector3=view.diners._center(cell)
		if not is_equal_approx(candidate.y,roundf(focus.y/Walk.STOREY)*Walk.STOREY):continue
		var offset:=candidate-focus
		var cost:=offset.length_squared()
		if cost>=best:continue
		# Prefer an equipment's working side and leave space for teammates.
		if edge>0. and offset.dot(front)<edge:cost+=3.
		for player in view.actors.values():
			var relative: Vector3=candidate-player.goal
			if relative.dot(camera)>0. and relative.length_squared()<5. and absf(relative.cross(camera).y)<.54:
				cost+=6.
		for other in used:
			var gap:=candidate.distance_squared_to(other)
			if gap<.4:cost+=40.
			elif gap<.95:cost+=1.
		if cost<best:
			best=cost
			point=candidate
	return point

func _route(view,g: Dictionary,next: Vector3,stamp:int) -> void:
	if next.is_equal_approx(g.goal):
		Walk.queue_walk(g,[],stamp)
		return
	# The guest graph has the furniture exclusions and both ends of each
	# ramp. Preserve the server's exact foot position between those bends.
	var waypoints:Array[Vector3]=view.diners.aisle_path(g.goal,next)
	if not waypoints:return
	if waypoints.size()>1 and not Walk.landing_turn(g.goal,waypoints[0],waypoints[1]):
		waypoints.pop_front()
	# The reported foot can fall halfway between two slope samples.
	# End on that foot, without walking past it and coming back.
	var previous:Vector3=waypoints[-2] if waypoints.size()>1 else g.goal
	if waypoints.back().is_equal_approx(next) or (waypoints.back()-next).dot(next-previous)>0.:
		waypoints[-1]=next
	else:waypoints.append(next)
	Walk.queue_walk(g,waypoints,stamp)

func _work(npc:Dictionary,g:Dictionary) -> String:
	if not g.active:return "check" if npc.has("applianceId") else "idle"
	if npc.activityId=="staff.break":return "phone"
	if npc.activityId=="hygiene.wash":return "wash"
	if npc.get("tableObjectId")==g.station and g.role in ["host-busser","server","manager"]:
		return "prep" if npc.activityId=="host-busser-reset-sequence" else "chat"
	if npc.activityId=="host-busser-arrival-dialogue":return "chat"
	if npc.activityId=="chef-plate-inspection":return "check"
	return "prep"

func badge_text(npc:Dictionary,role:String) -> String:
	var title:="%s  ·  %s %d"%[npc.name,role.capitalize(),npc.level]
	if npc.get("symbol"):title+="  ·  "+str(npc.symbol).capitalize()+(" +" if npc.get("bonusActive") else "")
	if npc.get("rarity")=="legendary":title+="  ·  Legendary"
	if npc.get("activityId")=="staff.break":title+="  ·  On break"
	return title

func _gesture(view,g:Dictionary,slot:Dictionary,stop:Dictionary,now:int,positions:Dictionary) -> void:
	var partner:String=stop.get("partnerId","")
	var intent:String=stop.get("intent","") if not g.active else ""
	var started:=int(stop.get("startedAt",-1))
	g.partner=""
	g.voice=g.variant
	if intent=="chat":
		if positions.has(partner):
			var toward:Vector3=positions[partner]-g.goal
			g.yaw=atan2(toward.x,toward.z)
			# Same beat clock, opposite turns. Each keeps their usual handedness.
			g.voice=(g.variant & ~1)+int(str(slot.id)>partner)
		else:intent=""
	elif intent=="coach" and view.actors.has(partner):
		g.partner=partner
	if intent.is_empty():intent=_work(slot.npc,g)
	if g.get("intent")!=intent or g.get("began")!=started:
		g.intent=intent
		g.began=started
		g.since=clock-maxf(0.,(now-started)*.001) if started>=0 else clock
		g.ends=clock+(int(stop.until)-now)*.001 if stop.has("until") else INF
	if intent!="phone":Idle.clear(g)
	var y:=.87
	if g.station in stations.get("dining",[]):y=.78
	elif g.station in stations.get("bar-well",[]):y=1.01
	elif g.station in stations.get("service-station",[]) or g.station in stations.get("dish-machine",[]):y=.95
	g.work_height=y/view.ACTOR_SCALE

func sync(view,data: Dictionary,admit:=Callable(),only:="",prepared=null) -> void:
	# Crew routes lead to an occupied square (their own authoritative goal).
	# The host has already resolved pedestrians and the right of way.
	var layout: Dictionary=data.layout
	machine_id=str(data.get("cleanup",{}).get("pit",{}).get("machineId",""))
	if layout.get("collision",{}).has("people"):
		layout=layout.duplicate()
		layout.collision=layout.collision.duplicate()
		layout.collision.erase("people")
	var roster: Array=data.get("dutySlots",[]).filter(func(slot):return slot.get("staffing")=="npc" and slot.get("npc") is Dictionary)
	var seen:={}
	if signature!=view.map_hash or roster.is_empty():
		for g in crew.values():g.actor.free()
		crew.clear()
		if roster.is_empty():return
		_build(view,layout)
	var reported: bool=layout.has("crewPositions")
	var positions: Dictionary={}
	var rounds:Dictionary={}
	for worker in layout.get("crewPositions",[]):
		var foot:=Vector3(worker.x*.5,worker.get("elevation",0.),worker.y*.5)
		positions[worker.id]=view.diners.on_flight(foot) if foot.y>0. else foot
		if worker.has("round"):rounds[worker.id]=worker.round
	if not reported and not cells:return
	var used: Array[Vector3]=[]
	for player in view.actors.values():used.append(player.goal)
	for slot in roster:
		var key: String=slot.id
		if reported and not positions.has(key):continue
		var role: String=slot.npc.get("roleId",slot.roleId)
		var identity:=str(data.restaurant.id)+str(slot.npc.name)
		var wanted:bool=not only or (identity==only and (not crew.has(key) or crew[key].identity!=identity))
		# Legacy packets lack positions, so reserve the earlier slots even
		# when installing only one worker from the current roster.
		if not wanted and reported:continue
		var station:=_target(view,slot)
		var stop:Dictionary=rounds.get(key,{}) if slot.npc.get("activityId")==null else {}
		if view.placed.has(stop.get("targetId","")):station=stop.targetId
		var place: Vector3=positions[key] if reported else _spot(view,station,role,used)
		used.append(place)
		if not wanted:continue
		seen[key]=true
		var changed:bool=crew.has(key) and identity!=crew[key].identity
		if changed:
			crew[key].actor.free()
			crew.erase(key)
		var fresh:=not crew.has(key)
		if fresh and admit.is_valid() and not admit.call(identity,slot.npc.get("homeRoleId",slot.roleId)):continue
		if fresh:crew[key]=_make(view,identity,slot.npc.get("homeRoleId",slot.roleId),place,prepared)
		var g: Dictionary=crew[key]
		g.street_slot=str(slot.roleId)+"-"+str(int(slot.slotIndex))
		g.role=role
		_route(view,g,place,int(data.get("serverTime",0)))
		if reported and not g.goal.is_equal_approx(place):
			# A moved table can invalidate the old aisle. Re-anchor at the
			# host's new free position instead of crossing a wall to reach it.
			g.path.clear()
			g.erase("step_aside")
			g.goal=place
			g.actor.position=place
		g.station=station
		g.active=slot.npc.get("activityId")!=null or slot.npc.get("visitOrder",false)
		g.display_name=slot.npc.name
		g.tag.text=badge_text(slot.npc,role)
		g.tag.modulate=BADGES.get(slot.npc.get("rarity",""),Color("c2f8f0"))
		var aim: Vector3=(view.placed[station].position if station else view.focus)-g.goal
		if slot.npc.has("workSpot"):
			aim=Vector3(slot.npc.workSpot.x,0,slot.npc.workSpot.y)*.5-g.goal
		g.yaw=atan2(aim.x,aim.z)
		_gesture(view,g,slot,stop,int(data.get("serverTime",0)),positions)
		if slot.npc.get("visitOrder"):
			for party in data.get("parties",[]):
				if party.get("tableObjectId")==station and party.get("guestCharacterId"):
					g.partner=party.guestCharacterId
					break
		if fresh:
			# A reconnect may draw the snapshot before the first animation
			# tick. Do not show the bind pose with its empty raised tray hand.
			# A table across the room can be sideways to a flight. Until
			# playback has a direction, face the destination's landing so
			# a loaded tray stays between the rails during the first tick.
			if view.diners.flights and not is_zero_approx(fposmod(place.y,Walk.STOREY)):
				g.yaw=PI if station and view.placed[station].position.y>place.y else 0.
			g.actor.rotation.y=g.yaw
			g.actor.pose(0,0.)
			if view.diners.flights:view.diners.plant_feet(g.actor)
		var loadout:Dictionary=slot.npc.get("tray",{})
		if slot.npc.get("stockCarry"):
			loadout=view.serving_trays.stock_load(slot.npc.stockCarry)
		elif slot.npc.get("cleanLoad"):
			loadout={"id":slot.npc.cleanTaskId,"cleanLoad":slot.npc.cleanLoad}
		elif slot.npc.get("trashBag"):
			loadout={"id":slot.npc.trashTaskId,"trashBag":true}
			if layout.get("exits"):
				var door:Dictionary=layout.exits[0]
				var heading:Vector3=Vector3(door.x,0,door.y)*.5-g.goal
				if heading.length_squared()>.001:g.yaw=atan2(heading.x,heading.z)
		view.serving_trays.sync(view,g,loadout)
		if only:return
	if only:return
	for key in crew.keys():
		if not seen.has(key):
			crew[key].actor.free()
			crew.erase(key)

# When an occupied column forces the server to use the middle path, pass
# shoulder to shoulder in the two usable lanes. Apply this to the pose
# only. The next playback sample still starts at the confirmed footfall.
func _pass_on_flight(view,g:Dictionary) -> void:
	var p:Vector3=g.actor.position
	for flight:Dictionary in view.diners.flights:
		# The rails continue to the flat turns. Keep the passing lane
		# until both walkers clear the posts at either end.
		if not is_equal_approx(p.x,float(flight.x)*.5+.75):continue
		var run:=float(flight.y)*.5+3.5-p.z
		if run<-.25 or run>3.25 or absf(p.y-float(flight.level)*Walk.STOREY-clampf(run,0.,3.))>.001:continue
		for id in crew:
			var other:Dictionary=crew[id]
			var gap:Vector3=other.actor.position-p
			if absf(gap.z)>1.4 or absf(gap.y)>1.4 or absf(gap.x)<.279 or absf(gap.x)>.501:continue
			var step:float=-signf(gap.x)*view.diners.OUTER_LANE*(1.-smoothstep(.5,1.4,absf(gap.z)))
			g.step_aside=step
			g.actor.position.x+=step
			break
		break

# The server tracks crew, but departing diners finish their walks locally.
# A returning busser can catch the last diner from behind. Match the
# diner's pace around the landing, preserving every queued server bend.
func _stair_delta(view,g:Dictionary,delta:float) -> float:
	var p:Vector3=g.actor.position
	var near:=not is_zero_approx(fposmod(p.y,Walk.STOREY))
	# Server snapshots may land between two aisle nodes. Keep the
	# reservation until the last fraction of a step clears the merge.
	if not near:
		near=view.diners.merge_stops.has(Vector3(floorf(p.x*2.)*.5+.25,p.y,floorf(p.z*2.)*.5+.25))
	if not near:return delta
	# A short network footfall can use only a fraction of the frame.
	# Preview the same remaining distance as advance_walk, around bends.
	var speed:=float(g.get("walk_speed",1.))
	if speed<=0.:return 0.
	var distance:=delta*speed
	var next:=p
	for stop:Vector3 in g.path:
		var gap:=next.distance_to(stop)
		next=next.move_toward(stop,distance)
		distance-=gap
		if distance<=0.:break
	for id in view.diners.guests:
		var diner:Dictionary=view.diners.guests[id]
		if not diner.path:continue
		var foot:Vector3=diner.actor.position
		if absf(foot.y-next.y)>.8 or Vector2(foot.x-next.x,foot.z-next.z).length_squared()>.8*.8:continue
		if is_equal_approx(next.y,foot.y) and is_equal_approx(next.y,p.y):
			delta=minf(delta,view.diners.aisle_clearance(p,next,foot,diner.path[0]-foot,true)/speed)
			continue
		if Vector2(foot.x-next.x,foot.z-next.z).length_squared()>.55*.55:continue
		# On a perpendicular crossing the diner yields to crew. Waiting
		# on both sides of the same turn would trap them indefinitely.
		if (foot-p).dot(next-p)<=0. or (diner.path[0]-foot).dot(next-p)<=0.:continue
		var clear:=Vector2(foot.x-p.x,foot.z-p.z).length()-.55
		delta=minf(delta,maxf(0.,clear)/speed)
	return delta

func animate(view,delta: float,observer:Camera3D=null) -> void:
	if crew.is_empty():return
	clock+=delta
	cadence.begin(observer if observer else view.lens)
	var hover: Label3D
	var closest:=18.
	var cursor: Vector2=view.get_local_mouse_position()
	for g in crew.values():
		var actor=g.actor
		g.clock+=delta
		if g.has("step_aside"):
			actor.position.x-=g.step_aside
			g.erase("step_aside")
		var dt:=delta
		if g.path and view.diners.merge_stops and view.diners.guests:dt=_stair_delta(view,g,delta)
		var facing:=Walk.advance_walk(g,dt)
		if view.diners.flights and (g.path or g.travelled):_pass_on_flight(view,g)
		g.weight=move_toward(g.weight,0. if dt==0. or g.path.is_empty() else 1.,delta*7.)
		g.stride=fposmod(g.stride+g.travelled/(view.wardrobe.STRIDE*view.ACTOR_SCALE),1.)
		if g.partner and g.weight==0. and view.actors.has(g.partner) and clock<g.ends:
			var toward:Vector3=view.actors[g.partner].actor.position-actor.position
			if toward.length_squared()>.01:facing=atan2(toward.x,toward.z)
		Turn.advance(g,facing,delta)
		if g.has("mop"):view.equipment.move_mop(g,delta)
		var carrying:bool=g.has("serving") or g.has("mop")
		if cadence.due(g,delta,g.weight>0. or carrying):
			if g.weight>0. or carrying:
				Idle.clear(g)
				actor.pose(1,g.stride*TAU,g.weight,sin(float(g.clock)*2.3))
				Turn.pose(g,not carrying)
				if g.has("serving"):view.serving_trays.pose(view,g)
				if g.has("mop"):view.equipment.pose_mop(view,g)
				g.moved=clock
				if g.began<0:g.since=clock
			elif g.intent=="idle" or clock>=g.ends:
				Idle.pose(g,"idle",g.clock,g.variant,INF,clock-g.moved)
			else:
				Idle.pose(g,g.intent,clock-g.since,g.voice,g.ends-clock,clock-g.moved)
			if g.weight==0. and not carrying:Turn.pose(g,false)
			if view.diners.flights:view.diners.plant_feet(actor)
		g.tag.visible=false
		if view.eye_view:continue
		if view.lens.is_position_behind(actor.global_position):continue
		var point: Vector2=view.project_to_floor(actor.to_global(Vector3.UP*1.5))
		var distance:=point.distance_to(cursor)
		if distance<closest:
			closest=distance
			hover=g.tag
	if hover:hover.visible=true

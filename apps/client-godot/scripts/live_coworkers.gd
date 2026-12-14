extends RefCounted
const Walk=preload("res://scripts/movement.gd")
var cadence:=preload("res://scripts/pose_cadence.gd").new()
## Real shifts follow the host's aisle positions. Older replays and previews
## without those positions still choose a nearby working spot locally.
const STATIONS:={
	"host-busser":["host-stand","dining"],"server":["service-station","pass"],
	"manager":["dining"],"dishwasher":["dish-machine"],
	"chef":["pass"],"cook":["range","prep"]
}
const JOBS:={
	"cook-knife-prep":"prep","cook-heat-control":"range","chef-plate-inspection":"pass",
	"server-beverage-discovery":"service-station","host-busser-arrival-dialogue":"host-stand"
}
const COUNTERS:=["host-stand","service-station","range","prep","pass","dish-machine"]
var crew:={}
var stations:={}
var machine_id:=""
const Racks=preload("res://scripts/dish_racks.gd")
var cells:={}
var signature:=-1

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
		if item.definitionId in ["table-two","table-four","booth","banquette"]:
			if not stations.has("dining"):stations.dining=[]
			stations.dining.append(item.id)
	var entry: Dictionary=layout.get("entrance",{})
	var door:=Vector2i(entry.get("x",.5),entry.get("y",.5))
	# The diners' flood already checks walls, doors and fixture footprints.
	# Prep can have no diners, so derive the reachable aisle set here too.
	cells=view.diners._flood(layout,door)
	cells.erase(door)

func _target(view,slot: Dictionary) -> String:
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

func _make(view,identity: String,role: String,location: Vector3) -> Dictionary:
	# Match the employee portrait in District Explorer, including both dyes.
	var seed_value:=absi(identity.hash())
	var style: Dictionary=view.appearance.employee(identity,role)
	var actor=view.wardrobe.new()
	view.room.add_child(actor)
	actor.setup(view.renderer.load_art)
	actor.equip(view.wardrobe.outfit(style))
	actor.style(style)
	actor.scale=Vector3.ONE*view.ACTOR_SCALE
	actor.position=location
	view.renderer.contours.clear()
	var tag:=view.badge(actor,"",2.06,Color("c2f8f0")) as Label3D
	tag.font_size=32
	tag.visible=false
	return {"actor":actor,"identity":identity,"tag":tag,"style":style,"role":role,"goal":location,
		"clock":float(seed_value%900)/100.,"path":[],"stride":0.,"yaw":0.,"weight":0.}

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
		var candidate:=Vector3(cell.x+.5,0,cell.y+.5)*.5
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

func _route(view,layout: Dictionary,g: Dictionary,next: Vector3,stamp:int) -> void:
	if next==g.goal:
		Walk.queue_walk(g,[],stamp)
		return
	# Begin at the previous confirmed destination, preserving aisle turns.
	var start: Vector3=g.goal
	var from:=Vector2i(start.x*2,start.z*2)
	var to:=Vector2i(next.x*2,next.z*2)
	var back: Dictionary=view.diners._flood(layout,from,to)
	if not back.has(to):return
	var waypoints: Array[Vector3]=[]
	while to!=from:
		waypoints.push_front(Vector3(to.x+.5,0,to.y+.5)*.5)
		to=back[to]
	Walk.queue_walk(g,waypoints,stamp)

func sync(view,data: Dictionary) -> void:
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
	for worker in layout.get("crewPositions",[]):
		positions[worker.id]=Vector3(worker.x,0,worker.y)*.5
	if not reported and not cells:return
	var used: Array[Vector3]=[]
	for player in view.actors.values():used.append(player.goal)
	for slot in roster:
		var key: String=slot.id
		if reported and not positions.has(key):continue
		var role: String=slot.npc.get("roleId",slot.roleId)
		var identity:=str(data.restaurant.id)+str(slot.npc.name)
		var station:=_target(view,slot)
		var place: Vector3=positions[key] if reported else _spot(view,station,role,used)
		used.append(place)
		seen[key]=true
		if crew.has(key) and identity!=crew[key].identity:
			crew[key].actor.free()
			crew.erase(key)
		var fresh:=not crew.has(key)
		if fresh:crew[key]=_make(view,identity,slot.npc.get("homeRoleId",slot.roleId),place)
		var g: Dictionary=crew[key]
		g.role=role
		_route(view,layout,g,place,int(data.get("serverTime",0)))
		if reported and not g.goal.is_equal_approx(place):
			# A moved table can invalidate the old aisle. Re-anchor at the
			# host's new free position instead of crossing a wall to reach it.
			g.path.clear()
			g.goal=place
			g.actor.position=place
		g.station=station
		g.active=slot.npc.get("activityId")!=null
		g.tag.text="%s  ·  %s %d"%[slot.npc.name,role.capitalize(),slot.npc.level]
		var aim: Vector3=(view.placed[station].position if station else view.focus)-g.goal
		if slot.npc.has("workSpot"):
			aim=Vector3(slot.npc.workSpot.x,0,slot.npc.workSpot.y)*.5-g.goal
		g.yaw=atan2(aim.x,aim.z)
		if fresh:g.actor.rotation.y=g.yaw
		var loadout:Dictionary=slot.npc.get("tray",{})
		if slot.npc.get("cleanLoad"):
			loadout={"id":slot.npc.cleanTaskId,"cleanLoad":slot.npc.cleanLoad}
		elif slot.npc.get("trashBag"):
			loadout={"id":slot.npc.trashTaskId,"trashBag":true}
			if layout.get("exits"):
				var door:Dictionary=layout.exits[0]
				var heading:Vector3=Vector3(door.x,0,door.y)*.5-g.goal
				if heading.length_squared()>.001:g.yaw=atan2(heading.x,heading.z)
		view.serving_trays.sync(view,g,loadout)
	for key in crew.keys():
		if not seen.has(key):
			crew[key].actor.free()
			crew.erase(key)

func animate(view,delta: float) -> void:
	if crew.is_empty():return
	cadence.begin(view.lens)
	var hover: Label3D
	var closest:=18.
	var cursor: Vector2=view.get_local_mouse_position()
	for g in crew.values():
		var actor=g.actor
		g.clock+=delta
		var facing:=Walk.advance_walk(g,delta)
		g.weight=move_toward(g.weight,0. if g.path.is_empty() else 1.,delta*7.)
		g.stride=fposmod(g.stride+g.travelled/(view.wardrobe.STRIDE*view.ACTOR_SCALE),1.)
		actor.rotation.y=lerp_angle(actor.rotation.y,facing,1.-exp(-delta*14.))
		if cadence.due(g,delta,g.weight>0. or g.active or g.has("serving")):
			var breath:=sin(float(g.clock)*2.3)
			if g.weight>0.:actor.pose(1,g.stride*TAU,g.weight,breath)
			elif g.active and g.role in ["chef","cook","dishwasher","server","manager"]:actor.pose(2,g.clock*3.1,1.,breath)
			else:
				actor.pose(0,0.,0.,breath)
				actor.react("nod" if g.active else "turn",fmod(g.clock,3.1 if g.active else 7.7))
			if g.has("serving"):view.serving_trays.pose(view,g)
		g.tag.visible=false
		if view.lens.is_position_behind(actor.global_position):continue
		var point: Vector2=view.project_to_floor(actor.to_global(Vector3.UP*1.5))
		var distance:=point.distance_to(cursor)
		if distance<closest:
			closest=distance
			hover=g.tag
	if hover:hover.visible=true

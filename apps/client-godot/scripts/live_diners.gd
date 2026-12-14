extends RefCounted
## A party's scene follows its real booking. Walking and posing never advance orders.
const Motion:=preload("res://scripts/movement.gd")
const UI:=preload("res://scripts/atlas_ui.gd")
const TRAINING_GOLD:=Color("ffd184")
const Paper=preload("res://scripts/dining_paper.gd")
const Glass=preload("res://scripts/table_glass.gd")
const MEAL_PHASES:=["server-two-bite-check","server-dessert-check-read","server-split-payment","host-busser-reset-sequence","last-request"]
const SIT_TIME:=.78
const SPEED:=1.55
var guests:={}
var training:={}
var inspector:={}
const VISIT_SECONDS:=30.
const VISITORS:={
	"inspector":["Inspector","manager",Color("99eaff"),109],
	"line":["Waiting","crew",TRAINING_GOLD,122],
	"friend":["Friend","crew",Color("91f4c9"),89]
}
var tables:={}
var positions_key:=-1
var previous:={}
var door:=Vector2i.ZERO
var street:=Vector3.ZERO
var line_head:=Vector3.ZERO
var mat: Node3D
var along:=Vector3.ZERO
var inside:=Vector3.ZERO
var signature:=-1

func _center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x+.5,0,cell.y+.5)*.5

# One flood from the entrance per layout. Use the same furniture exclusion
# rectangles, cell walkability and wall openings as local staff movement.
func _routes(view,layout: Dictionary) -> void:
	if is_instance_valid(mat):mat.queue_free()
	mat=null
	previous.clear()
	tables.clear()
	positions_key=-1
	for obj in layout.objects:
		if not view.placed.has(obj.id):continue
		var key: String=view.ids[obj.definitionId]+("-alt" if obj.get("variant","")=="alternate" else "")
		var entry: Dictionary=view.library.index[key]
		if not entry.get("seats",[]).is_empty():tables[obj.id]={"model":view.placed[obj.id],"entry":entry,"home":view.placed[obj.id].position,"x":obj.x,"y":obj.y}
	var entrance: Dictionary=layout.get("entrance",{})
	door=Vector2i(entrance.get("x",.5),entrance.get("y",.5))
	var start:=_center(door)
	match entrance.get("edge","north"):
		"south":street=Vector3(start.x,0,view.site_depth+1.3)
		"west":street=Vector3(-1.3,0,start.z)
		"east":street=Vector3(view.site_width+1.3,0,start.z)
		_:street=Vector3(start.x,0,-1.3)
	inside=(start-street).normalized()
	along=inside.cross(Vector3.UP)
	# Queue toward the longer stretch of pavement, leaving the door clear.
	if along.dot(Vector3(view.site_width*.5,0,view.site_depth*.5)-start)<0:along=-along
	line_head=street+inside*.62+Vector3.DOWN*.026
	previous=_flood(layout,door)

func _flood(layout: Dictionary,origin: Vector2i,goal:=Vector2i(-1,-1)) -> Dictionary:
	var mover:=Motion.new()
	mover.map=layout.get("collision",{})
	if mover.map.is_empty():return {}
	var bounds:=Rect2i(0,0,mover.map.width,mover.map.height)
	if not bounds.has_point(origin):return {}
	var queue: Array[Vector2i]=[origin]
	var back:={}
	back[origin]=origin
	var cursor:=0
	while cursor<queue.size():
		var cell:=queue[cursor]
		if cell==goal:break
		cursor+=1
		mover.position=Vector2(cell)+Vector2(.5,.5)
		for direction in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]:
			var adjacent: Vector2i=cell+direction
			if back.has(adjacent) or not bounds.has_point(adjacent):continue
			if mover.allowed(Vector2(adjacent)+Vector2(.5,.5)):
				back[adjacent]=cell
				queue.append(adjacent)
	return back

func _nearest(endpoint: Vector3) -> Vector2i:
	var point:=door
	var nearest:=INF
	for candidate in previous:
		var distance:=_center(candidate).distance_squared_to(endpoint)
		if distance<nearest:
			nearest=distance
			point=candidate
	return point

func _path(endpoint: Vector3) -> Array[Vector3]:
	var point:=_nearest(endpoint)
	var path: Array[Vector3]=[endpoint]
	while previous.has(point):
		path.push_front(_center(point))
		if point==door:break
		point=previous[point]
	return path

func _make(view,identity: String,number: int,queue: int,trainer:=false,special:="") -> Dictionary:
	var dice:=RandomNumberGenerator.new()
	dice.seed=hash(identity)
	var style: Dictionary=view.appearance.visitor(identity,number)
	if trainer:
		style.merge({"casual":false,"top":0,"apron":0,"primary":"fff4dd","secondary":"007e80"},true)
	elif special=="inspector":
		style.merge({"casual":false,"top":0,"legs":0,"shoes":0,"earrings":false,"hair":7,
			"primary":"21446b","secondary":"95d7ef","hair_primary":"64758c","hair_secondary":"cbd2da"},true)
	var actor=view.wardrobe.new()
	view.room.add_child(actor)
	actor.setup(view.renderer.load_art)
	actor.equip(view.wardrobe.outfit(style))
	actor.style(style)
	actor.scale=Vector3.ONE*view.ACTOR_SCALE
	actor.pose(0,0.)
	view.renderer.contours.clear()
	var origin:=street+inside.cross(Vector3.UP)*(2.3+queue*.68)
	actor.position=origin
	var g:={"actor":actor,"style":style,"path":[street],"history":[origin],"table":"","seat":number,"special":special,
		"stride":0.,"clock":dice.randf()*TAU,"sit":0.,"leaving":false,"meal":false,"drinks":false,
		"plate":null,"cup":null,"wait":Vector3.ZERO,"pose_delay":0.,"trainer":trainer}
	if special:_visitor_tag(view,g)
	return g

func _book(view,g: Dictionary,table: String) -> void:
	var booking: Dictionary=tables[table]
	var seat: Dictionary=booking.entry.seats[g.seat]
	var basis: Basis=view.library.facing(seat)
	var offset:=Vector3(float(seat.access),0,-float(seat.pull))*.5
	var hip: Vector3=view.library.hip(seat)
	var model: Node3D=booking.model
	g.table=table
	g.aim=model.transform*Transform3D(basis,hip)
	g.pull=model.basis*basis*offset
	if not g.trainer:g.path.append_array(_path(g.aim.origin+g.pull))
	# Props are children of the room so they can survive a table rebuild safely.
	# The long banquette has two tabletops separated by a center gap.
	var lateral:=.277 if booking.entry.id=="banquette" and g.seat in [1,4] else 0.
	var center:Vector3=g.aim*Vector3(lateral,.755,.425)
	if g.trainer:
		g.plate=view.place(view.room,"P012",center,basis.get_euler().y+model.rotation.y)
	else:
		g.plate=MeshInstance3D.new()
		view.room.add_child(g.plate)
		g.plate.position=center
		g.plate.rotation.y=basis.get_euler().y+model.rotation.y
	g.plate.scale=Vector3.ONE*.76
	g.plate.hide()
	# Dishes and the crumbs around them leave together when the table is bussed.
	if not g.trainer and not g.get("friend_table",false):
		var fleck:=SphereMesh.new()
		fleck.radius=.018
		fleck.height=.018
		fleck.radial_segments=7
		fleck.rings=3
		var sauce:=StandardMaterial3D.new()
		sauce.albedo_color=Color("bd6029")
		fleck.material=sauce
		for i in 6:
			var spot:=MeshInstance3D.new()
			spot.mesh=fleck
			spot.position=Vector3(-.2+.03*(i%3),.013,.1+.044*(i%4))
			spot.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.plate.add_child(spot)
	g.cup=Glass.new()
	view.room.add_child(g.cup)
	g.cup.transform=g.aim*Transform3D(Basis.IDENTITY,Vector3(lateral+.163,.755,.44))
	g.cup.hide()
	if not g.trainer:
		g.paper=Paper.new()
		view.room.add_child(g.paper)
		g.paper.setup(g.aim,lateral,g.identity)

func _remove(g: Dictionary) -> void:
	if g.get("special"):
		g.sign.queue_free()
		g.stem.queue_free()
	for node in [g.actor,g.plate,g.cup,g.get("paper")]:
		if is_instance_valid(node):node.queue_free()

# These labels stay readable at street zoom and never absorb a table click.
func _visitor_tag(view,g: Dictionary) -> void:
	var spec: Array=VISITORS[g.special]
	var stem:=Line2D.new()
	stem.width=1.8
	stem.default_color=spec[2]
	stem.end_cap_mode=Line2D.LINE_CAP_ROUND
	stem.antialiased=true
	view.add_child(stem)
	var placard:=Panel.new()
	placard.mouse_filter=Control.MOUSE_FILTER_IGNORE
	placard.add_theme_stylebox_override("panel",UI.box(Color("102b38f5"),spec[2],13,1))
	UI.place(view,placard,Rect2(0,0,spec[3],26))
	UI.mark(placard,spec[1],7,4,18,spec[2])
	g.tag=UI.text(placard,Rect2(26,0,spec[3]-32,26),spec[0],15,spec[2],790,HORIZONTAL_ALIGNMENT_CENTER)
	g.sign=placard
	g.stem=stem
	placard.hide()
	stem.hide()

func _place_visitors(view) -> void:
	var tagged: Array[Dictionary]=[]
	if inspector:tagged.append(inspector)
	for g in guests.values():
		if g.special:tagged.append(g)
	if tagged.is_empty():return
	var occupied: Array[Rect2]=[]
	for g in training.values():
		if g.sign.visible:occupied.append(g.sign.get_rect().grow(4))
	# Floor checks draw their table buttons above this layer.
	var parent=view.get_parent()
	if "visits" in parent and is_instance_valid(parent.visits) and parent.visits.visible:
		for button in parent.visits.badges.values():
			if button.visible:occupied.append(button.get_rect().grow(4))
	for worker in view.actors.values():
		var name_at: Vector2=view.project_to_floor(worker.actor.to_global(Vector3.UP*2.04))
		occupied.append(Rect2(name_at-Vector2(42,12),Vector2(84,24)))
		var foot: Vector2=view.project_to_floor(worker.actor.position)
		occupied.append(Rect2(name_at-Vector2(17,0),Vector2(34,maxf(0.,foot.y-name_at.y))))
	for guest in guests.values():
		var head: Vector2=view.project_to_floor(_head(guest))
		occupied.append(Rect2(head-Vector2(12,12),Vector2(24,24)))
	var usable:=Rect2(5,55,view.size.x-10,view.size.y-126)
	for g in tagged:
		var placard: Panel=g.sign
		var anchor: Vector2=view.project_to_floor(_head(g)+Vector3.UP*.18)
		placard.visible=Rect2(Vector2.ZERO,view.size).has_point(anchor)
		g.stem.visible=placard.visible
		if not placard.visible:continue
		var best:=INF
		var position:=Vector2.ZERO
		for offset in [Vector2(0,-21),Vector2(46,-25),Vector2(-46,-25),Vector2(0,-56),
				Vector2(79,-22),Vector2(-79,-22),Vector2(76,-57),Vector2(-76,-57),Vector2(0,-91),
				Vector2(86,14),Vector2(-86,14)]:
			var corner: Vector2=(anchor+offset-placard.size*.5).clamp(usable.position,usable.end-placard.size).round()
			var slot:=Rect2(corner,placard.size)
			var score:=0.
			for other in occupied:score+=other.intersection(slot).get_area()
			if score<best:
				position=corner
				best=score
			if best==0.:break
		placard.position=position
		occupied.append(placard.get_rect().grow(4))
		g.stem.points=PackedVector2Array([placard.get_rect().get_center(),anchor])

# Practice bookings are presentation only. They never enter the guest,
# order, incident or check-on-table collections.
func _trainer(view,table: String) -> Dictionary:
	var booking: Dictionary=tables[table]
	var seat_index:=0
	var best:=-INF
	for i in booking.entry.seats.size():
		var direction: Vector3=booking.model.basis*view.library.facing(booking.entry.seats[i]).z
		var facing:=direction.dot(view.lens.basis.z)
		if facing>best:
			best=facing
			seat_index=i
	var g:=_make(view,"instructor/"+table,seat_index,0,true)
	_book(view,g,table)
	g.sit=1.
	g.drinks=true
	g.actor.basis=g.aim.basis.scaled(Vector3.ONE*view.ACTOR_SCALE)
	_seat(view,g,0.)
	var stem:=Line2D.new()
	stem.width=2.
	stem.default_color=TRAINING_GOLD
	stem.antialiased=true
	stem.end_cap_mode=Line2D.LINE_CAP_ROUND
	view.add_child(stem)
	var placard:=Panel.new()
	placard.mouse_filter=Control.MOUSE_FILTER_IGNORE
	placard.add_theme_stylebox_override("panel",UI.box(Color("11344b"),TRAINING_GOLD,12,2))
	UI.place(view,placard,Rect2(0,0,132,46))
	g.header=UI.text(placard,Rect2(5,3,122,19),"",13,TRAINING_GOLD,820,HORIZONTAL_ALIGNMENT_CENTER)
	g.name_tag=UI.text(placard,Rect2(5,20,122,21),"",15,Color.WHITE,690,HORIZONTAL_ALIGNMENT_CENTER)
	g.sign=placard
	g.stem=stem
	return g

func _pin(view,g: Dictionary) -> void:
	var placard: Panel=g.sign
	var anchor: Vector2=view.project_to_floor(g.plate.position+Vector3.UP*.07)
	placard.visible=Rect2(Vector2.ZERO,view.size).has_point(anchor)
	g.stem.visible=placard.visible
	if not placard.visible:return
	var above: Vector2=view.project_to_floor(g.plate.position+Vector3.UP*.94)
	var offset:=maxf(anchor.y-above.y,36.)
	var top:=anchor.y-offset-placard.size.y
	var below:=top<0.
	if below:top=anchor.y+28.
	placard.position=Vector2(clampf(anchor.x-placard.size.x*.5,0.,maxf(0.,view.size.x-placard.size.x)),top).round()
	g.stem.points=PackedVector2Array([placard.position+Vector2(placard.size.x*.5,0 if below else placard.size.y),anchor])

func _stop_training(view,g: Dictionary) -> void:
	if is_instance_valid(tables[g.table].model):
		_move_chair(view,g,0.)
	g.sign.free()
	g.stem.free()
	_remove(g)

func _sync_training(view,rows: Array) -> void:
	var seen:={}
	for row in rows:
		var table:=str(row.tableObjectId)
		if not tables.has(table):continue
		seen[table]=true
		if not training.has(table):training[table]=_trainer(view,table)
		var g: Dictionary=training[table]
		g.header.text="TRAINING  ·  "+str(row.tableLabel)
		g.name_tag.text=str(row.displayName)
		_pin(view,g)
	for table in training.keys():
		if seen.has(table):continue
		_stop_training(view,training[table])
		training.erase(table)

# Start at reported problems, then vary the routine checks on each visit.
# Target the nearest open aisle even if a booth or counter is occupied.
func _inspection_sites(view,data: Dictionary,visit: Dictionary) -> Array:
	var names:={"prep":"Prep counter","pass":"Kitchen pass","service-station":"Drink station",
		"range":"Grill","dish-machine":"Dish station","host-stand":"Host stand"}
	var sites:={}
	for item in data.layout.objects:
		if view.placed.has(item.id) and names.has(item.definitionId):
			sites[names[item.definitionId]]=view.placed[item.id].position
	for station in data.sanitation.get("stations",[]):
		var key:=str(station.key)
		if key.begins_with("chairs:"):
			var id:=key.trim_prefix("chairs:")
			if tables.has(id):sites[station.name]=tables[id].model.position
	var findings: Array=visit.get("findings",[])
	for party in data.get("parties",[]):
		var name:=str(party.get("tableLabel",""))+" chairs"
		var id:=str(party.get("tableObjectId",""))
		if name in findings and tables.has(id):sites[name]=tables[id].model.position
	var host: Vector3=sites.get("Host stand",_center(door))
	sites["Dining floor"]=host+Vector3(0,0,1.3)
	var spill: Vector3=sites.get("Kitchen pass",sites["Dining floor"])
	for incident in data.get("incidents",[]):
		if "spill" in str(incident.type):spill=Vector3(incident.x,0,incident.y)*.5
	var extra:={"Unresolved spill":spill,"Unresolved repair":sites.get("Dish station",host),"Overflowing waste":sites.get("Dish station",host)}
	var results: Array=[]
	for finding in findings:
		if extra.has(finding):sites[finding]=extra[finding]
		if sites.has(finding):results.append({"name":finding,"aim":sites[finding]})
	var routine: Array=sites.keys()
	var dice:=RandomNumberGenerator.new()
	dice.seed=int(visit.at)
	while routine:
		var key: String=routine.pop_at(dice.randi_range(0,routine.size()-1))
		if key not in findings:results.append({"name":key,"aim":sites[key]})
	return results

func _tour(view,data: Dictionary,visit: Dictionary) -> void:
	var route:=Curve3D.new()
	route.add_point(inspector.actor.position)
	route.add_point(street)
	route.add_point(_center(door))
	var last:=door
	var stops: Array[Dictionary]=[]
	for site in _inspection_sites(view,data,visit):
		var goal:=_nearest(site.aim)
		if goal==door or stops.any(func(s):return s.cell==goal):continue
		# Walk directly between counters instead of returning to the door.
		var back:=previous if last==door else _flood(data.layout,last,goal)
		if not back.has(goal):continue
		var path: Array[Vector3]=[]
		var cell:=goal
		while cell!=last:
			path.push_front(_center(cell))
			cell=back[cell]
		if stops.size()>=2 and route.get_baked_length()+path.size()*.5+_center(goal).distance_to(street)>36.:continue
		for point in path:route.add_point(point)
		stops.append({"at":route.get_baked_length(),"cell":goal,"name":site.name,"aim":site.aim})
		last=goal
		if stops.size()==3:break
	while last!=door:
		last=previous[last]
		route.add_point(_center(last))
	route.add_point(street)
	route.add_point(inspector.actor.position)
	var distance:=route.get_baked_length()
	var pause:=clampf((VISIT_SECONDS-distance/SPEED)/maxi(1,stops.size()),1.5,5.)
	inspector.route=route
	inspector.stops=stops
	inspector.pause=pause
	inspector.speed=distance/(VISIT_SECONDS-stops.size()*pause)

# The server has already scored the visit. Its clock also restores progress
# through the tour on reconnect. No table, shift task or player input is used.
func _visit(view,data: Dictionary,visit: Dictionary,elapsed: float) -> void:
	if inspector.get("at")!=visit.at:
		if inspector:_remove(inspector)
		inspector=_make(view,"inspection/"+str(visit.at),0,0,false,"inspector")
		inspector.at=visit.at
		_tour(view,data,visit)
	inspector.elapsed=elapsed
	_inspect(view,0.)

func _inspect(view,delta: float) -> void:
	inspector.elapsed+=delta
	var elapsed: float=inspector.elapsed
	if elapsed>=VISIT_SECONDS:
		_remove(inspector)
		inspector={}
		return
	var route: Curve3D=inspector.route
	var traveled: float=elapsed*inspector.speed
	var idle_distance: float=inspector.pause*inspector.speed
	var inspecting: Dictionary={}
	for stop in inspector.stops:
		if traveled<stop.at:break
		if traveled<stop.at+idle_distance:
			inspecting=stop
			traveled=stop.at
			break
		traveled-=idle_distance
	var actor=inspector.actor
	actor.position=route.sample_baked(traveled)
	var heading: Vector3
	if inspecting.is_empty():
		heading=route.sample_baked(minf(traveled+.14,route.get_baked_length()))-actor.position
		actor.pose(1,traveled*TAU/(view.wardrobe.STRIDE*view.ACTOR_SCALE))
	else:
		heading=inspecting.aim-actor.position
		actor.pose(0,0.,1.,sin(elapsed*2.2))
		actor.orient("Spine",Basis(Vector3.RIGHT,.16+.04*cos(elapsed*2.3)))
		actor.orient("Head",Basis(Vector3.UP,.35*sin(elapsed*1.6))*Basis(Vector3.RIGHT,.2))
	if heading.length_squared()>.0001:
		actor.rotation.y=lerp_angle(actor.rotation.y,atan2(heading.x,heading.z),1.-exp(-delta*18.) if delta else 1.)

# A cutaway hides the outside wall. The welcome mat keeps the real doorway
# visible while the first groups wait and walk in.
func _mat(view) -> void:
	mat=Node3D.new()
	view.room.add_child(mat)
	mat.position=line_head+inside*.14
	mat.rotation.y=atan2(inside.x,inside.z)
	for i in 4:
		var piece:=MeshInstance3D.new()
		var slab:=BoxMesh.new()
		slab.size=Vector3(1.16,.016,.80) if not i else Vector3(1.04,.004,.03)
		var cloth:=StandardMaterial3D.new()
		cloth.albedo_color=Color("195950") if not i else Color("f4c975")
		slab.material=cloth
		piece.mesh=slab
		if i:piece.position=Vector3(0,.009,[0.,-.314,-.234,.315][i])
		mat.add_child(piece)

# A party keeps its rig, clothes and current position when the server admits
# it. Until then there is no seat reservation, tableware or clickable ticket.
func _queue(view,rows: Array,now: int,seen: Dictionary) -> void:
	var count:=0
	for row in rows:
		if int(row.arrivedAt)<=now:count+=int(row.size)
	if count and not is_instance_valid(mat):_mat(view)
	var slot:=0
	var gap:=0.
	for row in rows:
		if int(row.arrivedAt)>now:continue
		var age: float=maxf(0.,(now-int(row.arrivedAt))*.001)
		for i in int(row.size):
			var id:=str(row.id)+"/"+str(i)
			seen[id]=true
			var at:=line_head+along*(.39+.79*slot+gap)-inside*(.15 if slot%2 else 0.)
			if not guests.has(id):
				var fresh:=_make(view,id,i,slot)
				fresh.actor.position=at+along*maxf(0.,2.7-SPEED*age)
				fresh.actor.rotation.y=atan2(-along.x,-along.z)
				fresh.queued=true
				guests[id]=fresh
			var g: Dictionary=guests[id]
			if g.wait!=at:
				g.wait=at
				g.path=[at] if not g.actor.position.is_equal_approx(at) else []
				# When a training-only hour is declared, leave along the
				# sidewalk. Never retrace the line through the doorway.
				g.history=[at+along*8.]
			if slot==0:
				if g.special!="line":
					g.special="line"
					_visitor_tag(view,g)
				g.tag.text="%d waiting"%count
			slot+=1
		gap+=.32

func _leave_line(g: Dictionary) -> void:
	if g.special=="line":
		g.sign.hide()
		g.stem.hide()
		g.sign.queue_free()
		g.stem.queue_free()
		g.special=""
	g.queued=false

func _arrange(layout:Dictionary) -> void:
	var slides:Array=layout.get("tableSlides",[])
	var key:=hash(slides)
	if key==positions_key:return
	positions_key=key
	for booking in tables.values():
		booking.model.position=booking.home
	for slide in slides:
		var t:Dictionary=tables.get(slide.id,{})
		if t:t.model.position=t.home+Vector3(slide.x-t.x,0,slide.y-t.y)*.5
	previous=_flood(layout,door)

func sync(view,data: Dictionary) -> void:
	var drills: Array=data.get("trainingTables",[])
	var shift: Dictionary=data.get("shift",{})
	var line: Array=[] if shift.get("closedTraining") else shift.get("openingQueue",[])
	var visit=data.get("sanitation",{}).get("visit")
	var elapsed:=float(int(data.serverTime)-int(visit.at))*.001 if visit else VISIT_SECONDS
	var visiting:=elapsed>=0. and elapsed<VISIT_SECONDS
	if not visiting and inspector:
		_remove(inspector)
		inspector={}
	if not visiting and guests.is_empty() and line.is_empty() and data.get("parties",[]).is_empty() and training.is_empty() and drills.is_empty():return
	var next_signature:=hash([view.map_hash,data.layout.get("entrance")])
	if next_signature!=signature:
		signature=next_signature
		for g in guests.values():_remove(g)
		guests.clear()
		for g in training.values():_stop_training(view,g)
		training.clear()
		if inspector:
			_remove(inspector)
			inspector={}
		_routes(view,data.layout)
	_arrange(data.layout)
	if visiting:_visit(view,data,visit,elapsed)
	_sync_training(view,drills)
	var seen:={}
	_queue(view,line,int(data.get("serverTime",0)),seen)
	var waiting:=0
	var arrivals:=0
	for party in data.get("parties",[]):
		if party.get("kind","npc")!="npc":continue
		var visitor:=str(party.get("specialGuest",""))
		var props:=Paper.service(party,data.get("tasks",[]),int(data.get("serverTime",0)))
		for i in range(int(party.size)):
			var table:=str(party.get("tableObjectId",""))
			var seat_index:int=i
			for part in party.get("tables",[]):
				if seat_index<int(part.seats):
					table=str(part.tableObjectId)
					break
				seat_index-=int(part.seats)
			var id: String=str(party.id)+"/"+str(i)
			seen[id]=true
			if not guests.has(id):
				var special:="friend" if i==0 and visitor=="friend" else ""
				guests[id]=_make(view,id,i,arrivals,false,special)
				guests[id].friend_table=visitor=="friend"
				arrivals+=1
			var g: Dictionary=guests[id]
			if g.get("queued"):
				_leave_line(g)
				g.path=[line_head]
				g.history=[street-along*6.,street]
				g.wait=Vector3.ZERO
				g.friend_table=visitor=="friend"
				if visitor=="friend" and i==0:
					g.special="friend"
					_visitor_tag(view,g)
			if g.table.is_empty():
				if party.get("state")=="waiting":
					# The host may choose a different table. Wait at the
					# entrance until the seat assignment is final.
					if g.wait==Vector3.ZERO:
						g.wait=line_head+inside*.4-along*.48*waiting
						g.path.append(g.wait)
					waiting+=1
				elif tables.has(table) and seat_index<tables[table].entry.seats.size():
					g.seat=seat_index
					g.identity=id
					_book(view,g,table)
				else:
					waiting+=1
					if g.wait==Vector3.ZERO:
						g.wait=street+(_center(door)-street).normalized().cross(Vector3.UP)*(-.64*waiting)
						g.path.append(g.wait)
			g.meal=party.platesOnTable>i if party.has("platesOnTable") else party.get("servicePhase","") in MEAL_PHASES
			var dishes:Array=party.get("servedMeals",[])
			if dishes:g.meal=i<dishes.size() and dishes[i]!=null
			if g.meal and g.plate:
				# Older snapshots only identified the main. Keep training props,
				# table crumbs and glasses independent of the meal mesh.
				var meal:Dictionary=dishes[i] if dishes else {"menuId":party.get("order",{}).get("main","house")}
				g.plate.mesh=view.serving_trays.serving(meal)
			g.drinks=party.get("drinksServed",false)
			if g.get("paper"):
				g.paper.sync(props,i==0,g.meal)
				if g.drinks:g.cup.fill_with(str(party.get("servedDrinkId","water")))
	for id in guests:
		var g: Dictionary=guests[id]
		if seen.has(id) or g.leaving:continue
		if g.get("queued"):_leave_line(g)
		g.leaving=true
		g.path=g.history.duplicate()
		g.path.reverse()
		if g.plate:
			g.plate.hide()
			g.cup.hide()

func _head(g: Dictionary) -> Vector3:
	var actor=g.actor
	var head: Transform3D=actor.rig.get_bone_global_pose(actor.bind.Head[0])
	return actor.rig.to_global(head.origin+Vector3.UP*.22)

func _pose(g: Dictionary,amount: float,scale: float) -> void:
	var actor=g.actor
	var t: float=g.clock
	var paper=g.get("paper")
	var reading:float=paper.lift if paper else 0.
	var bite:=smoothstep(.16,.93,sin(t*1.83))*amount if g.meal and not (paper and paper.mode=="bill") else 0.
	actor.pose(0,0.,1.,sin(t*2.2))
	var pelvis: Vector3=actor.rests.Pelvis.origin
	var cushion:=float(tables[g.table].entry.seats[g.seat].surface)*.5
	pelvis.y=lerpf(pelvis.y,cushion/scale+.084,amount)
	actor.rig.set_bone_pose_position(actor.bind.Pelvis[0],pelvis)
	for side in ["_L","_R"]:
		# Keep the knee at its standing height as the hips settle. With
		# shins upright, shoes stay on the floor at any chair height.
		var thigh: Vector3=actor.rests["Shin"+side].origin-actor.rests["Thigh"+side].origin
		var knee_y: float=thigh.y+actor.rests.Pelvis.origin.y-pelvis.y
		var knee_z:=sqrt(maxf(0.,thigh.y*thigh.y+thigh.z*thigh.z-knee_y*knee_y))
		var pitch:=atan2(thigh.y,thigh.z)-atan2(knee_y,knee_z)
		actor.orient("Thigh"+side,Basis(Vector3.RIGHT,pitch))
		actor.orient("Shin"+side,Basis.IDENTITY)
		actor.orient("Foot"+side,Basis.IDENTITY)
	actor.orient("Spine",Basis(Vector3.RIGHT,(.082+.036*sin(t*1.8))*amount+.105*bite))
	actor.orient("Head",Basis(Vector3.UP,sin(t)*.18*amount)*Basis(Vector3.RIGHT,.09*amount+.24*bite+.19*reading))
	for side in ["_L","_R"]:
		var rest:=Vector3(.312,.757,.046) if side=="_L" else Vector3(-.29,.757,.046)
		# Reach in table metres, then convert to the rig's local units.
		var target:=Vector3(.14 if side=="_L" else -.14,.792,.37)/scale
		if side=="_L" and g.meal:
			var head: Transform3D=actor.rig.get_bone_global_pose(actor.bind.Head[0])
			var mouth:=head.origin+head.basis.orthonormalized()*Vector3(.045,.11,.19)
			target=(Vector3(.062,.838,.41)/scale).lerp(mouth,bite)
		if side=="_R" and g.trainer:target=Vector3(-.052+.035*sin(2.*t),.84,.38+.042*cos(t))/scale
		if paper and paper.mode=="bill" and side=="_R":target=Vector3(-.105,.793,.327)/scale
		if reading>0.:
			target=target.lerp(paper.hand(side)/scale,smoothstep(0.,.34,reading))
		actor.grip(side,rest.lerp(target,amount),Vector3(-.025 if side=="_L" else .025,.023+.08*bite+.042*reading,.1))

func _move_chair(view,g: Dictionary,pull: float) -> void:
	var booking: Dictionary=tables[g.table]
	var seat: Dictionary=booking.entry.seats[g.seat]
	if seat.type=="bench":return
	var chair:=booking.model.find_child(booking.entry.key+"_"+seat.tag,true,false) as MeshInstance3D
	if chair:chair.position=view.library.facing(seat)*Vector3.FORWARD*.5*pull

func _seat(view,g: Dictionary,delta: float) -> void:
	var actor=g.actor
	var seat: Dictionary=tables[g.table].entry.seats[g.seat]
	g.sit=move_toward(g.sit,0. if g.leaving else 1.,delta/SIT_TIME)
	var slide:=smoothstep(.5,1.,g.sit)
	var amount:=smoothstep(0.,.55,g.sit)
	actor.rotation.y=lerp_angle(actor.rotation.y,g.aim.basis.get_euler().y,1.-exp(-delta*15.))
	actor.position=g.aim.origin+g.pull*(1.-slide)
	_move_chair(view,g,0. if g.sit==0. else seat.park+seat.pull*(1.-slide))
	g.plate.visible=(g.meal or g.trainer) and not g.leaving and g.sit>.88
	g.cup.visible=g.drinks and not g.leaving and g.sit>.88
	if g.get("paper"):g.paper.animate(delta,not g.leaving and g.sit>.88,g.clock)
	# Stagger seated skeleton updates across frames in busy rooms.
	g.pose_delay-=delta
	if g.sit<1. or g.pose_delay<=0.:
		g.pose_delay=1./24.
		_pose(g,amount,view.ACTOR_SCALE)

func animate(view,delta: float) -> void:
	if inspector:_inspect(view,delta)
	for g in training.values():
		g.clock+=delta
		_pin(view,g)
		_seat(view,g,delta)
	for id in guests.keys():
		var g: Dictionary=guests[id]
		var actor=g.actor
		g.clock+=delta
		if g.sit>0. or (not g.leaving and g.path.is_empty() and not g.table.is_empty()):
			_seat(view,g,delta)
		elif not g.path.is_empty():
			var target: Vector3=g.path[0]
			var before: Vector3=actor.position
			var heading:=target-before
			if heading.length_squared()>.0001:actor.rotation.y=lerp_angle(actor.rotation.y,atan2(heading.x,heading.z),1.-exp(-delta*18.))
			actor.position=before.move_toward(target,SPEED*delta)
			g.stride+=before.distance_to(actor.position)/(view.wardrobe.STRIDE*view.ACTOR_SCALE)
			actor.pose(1,g.stride*TAU)
			if actor.position.is_equal_approx(target):
				if not g.leaving:g.history.append(target)
				g.path.pop_front()
		elif g.leaving:
			_remove(g)
			guests.erase(id)
		else:
			actor.pose(0,0.,1.,sin(g.clock*2.2))
			if g.get("queued"):
				var looking:=inside*.52-along
				actor.rotation.y=lerp_angle(actor.rotation.y,atan2(looking.x,looking.z),1.-exp(-delta*6.))
				actor.orient("Head",Basis(Vector3.UP,.32*sin(g.clock*.8)))
	_place_visitors(view)

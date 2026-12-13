extends RefCounted
## A party's scene follows its real booking. Walking and posing never advance orders.
const Motion:=preload("res://scripts/movement.gd")
const UI:=preload("res://scripts/atlas_ui.gd")
const TRAINING_GOLD:=Color("ffd184")
const MEAL_PHASES:=["server-two-bite-check","server-dessert-check-read","server-split-payment","host-busser-reset-sequence","last-request"]
const SIT_TIME:=.78
const SPEED:=1.55
var guests:={}
var training:={}
var inspector:={}
const VISIT_SECONDS:=30.
var tables:={}
var previous:={}
var door:=Vector2i.ZERO
var street:=Vector3.ZERO
var signature:=-1

func _center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x+.5,0,cell.y+.5)*.5

# One flood from the entrance per layout. Use the same furniture exclusion
# rectangles, cell walkability and wall openings as local staff movement.
func _routes(view,layout: Dictionary) -> void:
	previous.clear()
	tables.clear()
	for obj in layout.objects:
		if not view.placed.has(obj.id):continue
		var key: String=view.ids[obj.definitionId]+("-alt" if obj.get("variant","")=="alternate" else "")
		var entry: Dictionary=view.library.index[key]
		if not entry.get("seats",[]).is_empty():tables[obj.id]={"model":view.placed[obj.id],"entry":entry}
	var entrance: Dictionary=layout.get("entrance",{})
	door=Vector2i(entrance.get("x",.5),entrance.get("y",.5))
	var start:=_center(door)
	match entrance.get("edge","north"):
		"south":street=Vector3(start.x,0,view.site_depth+1.3)
		"west":street=Vector3(-1.3,0,start.z)
		"east":street=Vector3(view.site_width+1.3,0,start.z)
		_:street=Vector3(start.x,0,-1.3)
	var mover:=Motion.new()
	mover.map=layout.get("collision",{})
	if mover.map.is_empty():return
	var bounds:=Rect2i(0,0,mover.map.width,mover.map.height)
	if not bounds.has_point(door):return
	var queue: Array[Vector2i]=[door]
	previous[door]=door
	var cursor:=0
	while cursor<queue.size():
		var cell:=queue[cursor]
		cursor+=1
		mover.position=Vector2(cell)+Vector2(.5,.5)
		for direction in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]:
			var adjacent: Vector2i=cell+direction
			if previous.has(adjacent) or not bounds.has_point(adjacent):continue
			if mover.allowed(Vector2(adjacent)+Vector2(.5,.5)):
				previous[adjacent]=cell
				queue.append(adjacent)

func _path(endpoint: Vector3) -> Array[Vector3]:
	var point:=door
	var nearest:=INF
	for candidate in previous:
		var distance:=_center(candidate).distance_squared_to(endpoint)
		if distance<nearest:
			nearest=distance
			point=candidate
	var path: Array[Vector3]=[endpoint]
	while previous.has(point):
		path.push_front(_center(point))
		if point==door:break
		point=previous[point]
	return path

func _make(view,identity: String,number: int,queue: int,trainer:=false) -> Dictionary:
	var dice:=RandomNumberGenerator.new()
	dice.seed=hash(identity)
	var style: Dictionary=view.appearance.DEFAULT.duplicate()
	for key in ["head","tone","hair","top","legs","shoes"]:
		style[key]=dice.randi_range(0,view.appearance.LIMITS[key]-1)
	var pair: Array=view.appearance.DYES[dice.randi_range(0,view.appearance.DYES.size()-1)]
	style.merge({"casual":true,"apron":2,"tray":false,"towel":false,"earrings":dice.randf()<.25,
		"broad":dice.randf()<.5,"hair_primary":view.appearance.HAIR[dice.randi_range(0,7)],
		"primary":pair[0],"secondary":pair[1]},true)
	style.hair_secondary=Color(style.hair_primary).lightened(.1).to_html(false)
	if trainer:
		style.merge({"casual":false,"top":0,"apron":0,"primary":"fff4dd","secondary":"007e80"},true)
	elif identity.begins_with("inspection/"):
		style.merge({"casual":true,"top":0,"legs":0,"shoes":0,"earrings":false,
			"primary":"244575","secondary":"ffb656","hair_primary":"64758c","hair_secondary":"cbd2da"},true)
	var actor=view.wardrobe.new()
	view.room.add_child(actor)
	actor.setup(view.renderer.load_art)
	actor.equip(view.wardrobe.outfit(style))
	actor.style(style)
	actor.scale=Vector3.ONE*view.ACTOR_SCALE
	actor.pose(0,0.)
	view.renderer.contours.clear()
	var along:=(_center(door)-street).normalized().cross(Vector3.UP)
	var origin:=street+along*(2.3+queue*.68)
	actor.position=origin
	return {"actor":actor,"path":[street],"history":[origin],"table":"","seat":number,
		"stride":0.,"clock":dice.randf()*TAU,"sit":0.,"leaving":false,"meal":false,"drinks":false,
		"plate":null,"cup":null,"wait":Vector3.ZERO,"pose_delay":0.,"trainer":trainer}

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
	g.plate=view.place(view.room,"P012" if g.trainer else "P015",g.aim*Vector3(lateral,.755,.425),basis.get_euler().y+model.rotation.y)
	g.plate.scale=Vector3.ONE*.76
	g.plate.hide()
	# Dishes and the crumbs around them leave together when the table is bussed.
	if not g.trainer:
		var fleck:=SphereMesh.new()
		fleck.radius=.018
		fleck.height=.018
		fleck.radial_segments=7
		fleck.rings=3
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("bd6029")
		fleck.material=mat
		for i in 6:
			var spot:=MeshInstance3D.new()
			spot.mesh=fleck
			spot.position=Vector3(-.2+.03*(i%3),.013,.1+.044*(i%4))
			spot.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.plate.add_child(spot)
	g.cup=view.place(view.room,"P013",g.aim*Vector3(lateral+.163,.755,.44))
	g.cup.scale=Vector3.ONE*.39
	g.cup.hide()

func _remove(g: Dictionary) -> void:
	for node in [g.actor,g.plate,g.cup]:
		if is_instance_valid(node):node.queue_free()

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

# The visit is already scored by the server. Show its route at the same
# elapsed time on reconnect, without occupying a table or creating a task.
func _visit(view,data: Dictionary,visit: Dictionary,elapsed: float) -> void:
	if inspector.get("at")!=visit.at:
		if inspector:_remove(inspector)
		inspector=_make(view,"inspection/"+str(visit.at),0,0)
		inspector.at=visit.at
		var tag: Label3D=view.badge(inspector.actor,"Inspector",2.38,Color("95eaff"))
		tag.pixel_size=.0059
		tag.font_size=49
		var stations:={}
		for item in data.layout.objects:
			if view.placed.has(item.id):stations[item.definitionId]=view.placed[item.id].position
		var targets:=["prep","pass","service-station","dish-machine","host-stand"]
		for finding in visit.get("findings",[]):
			var id: String={"Prep counter":"prep","Kitchen pass":"pass","Drink station":"service-station",
				"Grill":"range","Dish station":"dish-machine","Host stand":"host-stand","Overflowing waste":"dish-machine"}.get(finding,"")
			if stations.has(id):
				targets.push_front(id)
				break
		var aim:=_center(door)
		for id in targets:
			if stations.has(id):
				aim=stations[id]
				break
		var route:=Curve3D.new()
		route.add_point(inspector.actor.position)
		route.add_point(street)
		var path:=_path(aim)
		path.pop_back() # Stop beside the station on the nearest walkable tile.
		for point in path:route.add_point(point)
		inspector.route=route
		inspector.aim=aim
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
	var length:=route.get_baked_length()
	var traveled:=minf(elapsed,VISIT_SECONDS-elapsed)*maxf(SPEED,length/12.)
	var actor=inspector.actor
	actor.position=route.sample_baked(minf(length,traveled))
	var heading: Vector3=inspector.aim-actor.position
	if traveled<length:
		var leaving:=elapsed>VISIT_SECONDS*.5
		heading=route.sample_baked(clampf(traveled+(-.14 if leaving else .14),0.,length))-actor.position
		actor.pose(1,(length*2.-traveled if leaving else traveled)*TAU/(view.wardrobe.STRIDE*view.ACTOR_SCALE))
	else:
		actor.pose(0,0.,1.,sin(elapsed*2.2))
		actor.orient("Head",Basis(Vector3.UP,.35*sin(elapsed*1.6))*Basis(Vector3.RIGHT,.2))
	if heading.length_squared()>.0001:
		actor.rotation.y=lerp_angle(actor.rotation.y,atan2(heading.x,heading.z),1.-exp(-delta*18.) if delta else 1.)

func sync(view,data: Dictionary) -> void:
	var drills: Array=data.get("trainingTables",[])
	var visit=data.get("sanitation",{}).get("visit")
	var elapsed:=float(int(data.serverTime)-int(visit.at))*.001 if visit else VISIT_SECONDS
	var visiting:=elapsed>=0. and elapsed<VISIT_SECONDS
	if not visiting and inspector:
		_remove(inspector)
		inspector={}
	if not visiting and guests.is_empty() and data.get("parties",[]).is_empty() and training.is_empty() and drills.is_empty():return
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
	if visiting:_visit(view,data,visit,elapsed)
	_sync_training(view,drills)
	var seen:={}
	var waiting:=0
	var arrivals:=0
	for party in data.get("parties",[]):
		if party.get("kind","npc")!="npc":continue
		var table:=str(party.get("tableObjectId",""))
		for i in range(int(party.size)):
			var id: String=str(party.id)+"/"+str(i)
			seen[id]=true
			if not guests.has(id):
				guests[id]=_make(view,id,i,arrivals)
				arrivals+=1
			var g: Dictionary=guests[id]
			if g.table.is_empty():
				if tables.has(table) and i<tables[table].entry.seats.size():
					_book(view,g,table)
				else:
					waiting+=1
					if g.wait==Vector3.ZERO:
						g.wait=street+(_center(door)-street).normalized().cross(Vector3.UP)*(-.64*waiting)
						g.path.append(g.wait)
			g.meal=party.platesOnTable>0 if party.has("platesOnTable") else party.get("servicePhase","") in MEAL_PHASES
			g.drinks=party.get("drinksServed",false)
	for id in guests:
		var g: Dictionary=guests[id]
		if seen.has(id) or g.leaving:continue
		g.leaving=true
		g.path=g.history.duplicate()
		g.path.reverse()
		if g.plate:
			g.plate.hide()
			g.cup.hide()

func _pose(g: Dictionary,amount: float,scale: float) -> void:
	var actor=g.actor
	var t: float=g.clock
	var bite:=smoothstep(.16,.93,sin(t*1.83))*amount if g.meal else 0.
	actor.pose(0,0.,1.,sin(t*2.2))
	var pelvis: Vector3=actor.rests.Pelvis.origin
	pelvis.y=lerpf(pelvis.y,(float(tables[g.table].entry.seats[g.seat].surface)*.5+.076)/scale,amount)
	actor.rig.set_bone_pose_position(actor.bind.Pelvis[0],pelvis)
	for side in ["_L","_R"]:
		actor.orient("Thigh"+side,Basis(Vector3.RIGHT,-1.54*amount))
		actor.orient("Shin"+side,Basis(Vector3.RIGHT,.12*amount))
		actor.orient("Foot"+side,Basis.IDENTITY)
	actor.orient("Spine",Basis(Vector3.RIGHT,(.082+.036*sin(t*1.8))*amount+.105*bite))
	actor.orient("Head",Basis(Vector3.UP,sin(t)*.18*amount)*Basis(Vector3.RIGHT,.09*amount+.24*bite))
	for side in ["_L","_R"]:
		var rest:=Vector3(.312,.757,.046) if side=="_L" else Vector3(-.29,.757,.046)
		var target:=Vector3(.18 if side=="_L" else -.18,.81/scale,.344)
		if side=="_L" and g.meal:target=Vector3(.095,.86/scale,.425).lerp(Vector3(.052,1.15,.202),bite)
		if side=="_R" and g.trainer:target=Vector3(-.052+.035*sin(2.*t),.84/scale,.38+.042*cos(t))
		actor.grip(side,rest.lerp(target,amount),Vector3(-.025 if side=="_L" else .025,.023+.08*bite,.1))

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
		else:actor.pose(0,0.,1.,sin(g.clock*2.2))

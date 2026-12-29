extends RefCounted
## A party's scene follows its real booking. Walking and posing never advance orders.
const Hitches:=preload("res://scripts/frame_hitches.gd")
const UI:=preload("res://scripts/atlas_ui.gd")
const TRAINING_GOLD:=Color("ffd184")
const Paper=preload("res://scripts/dining_paper.gd")
const Glass=preload("res://scripts/table_glass.gd")
const Walk=preload("res://scripts/movement.gd")
const Building=preload("res://scripts/commercial_structure.gd")
const Idle=preload("res://scripts/standing_idle.gd")
const Turn=preload("res://scripts/character_turn.gd")
const MEAL_PHASES:=["server-two-bite-check","server-dessert-check-read","server-split-payment","host-busser-reset-sequence","last-request"]
const SIT_TIME:=.78
const SPEED:=1.55
var cadence:=preload("res://scripts/pose_cadence.gd").new()
var outfits:=preload("res://scripts/guest_meshes.gd").new()
var prioritized:=false
var guests:={}
# These settings belong to the table, even while the player is walking.
var visitor_places:={}
var training:={}
var inspector:={}
const VISIT_SECONDS:=30.
const VISITORS:={
	"inspector":["Inspector","manager",Color("99eaff"),109],
}
const FaceHint=preload("res://scripts/face_hint.gd")
var star_mesh:ImmediateMesh
var sight_walls:Array=[]
var sight_floors:Array=[]
var tables:={}
var positions_key:=-1
var stair_key:=-1
var previous:={}
var aisles:=AStar3D.new()
var grid_height:=0
var ramp_points:={}
# The navigation grid has three half-metre columns. At the outer columns
# the centre of a cell is only 19 cm from the handrail. Narrow the three
# paths inside the rail on the approach, keeping both landing edges.
const OUTER_LANE:=.28
var flights:Array=[]
var stair_stops:={}
var merge_stops:={}
var grid_width:=0
var crumbs:MultiMesh
var door:=Vector2i.ZERO
var street:=Vector3.ZERO
const LotPaths=preload("res://scripts/commercial_paths.gd")
var approach:Array[Vector3]=[]
var line_head:=Vector3.ZERO
var mat: Node3D
var along:=Vector3.ZERO
var inside:=Vector3.ZERO
var signature:=-1
var social_clock:=0.

func _center(cell: Vector2i) -> Vector3:
	if ramp_points.has(cell):return ramp_points[cell]
	var level:=floori(float(cell.y)/grid_height) if grid_height else 0
	return Vector3(cell.x+.5,level*6,cell.y-level*grid_height+.5)*.5

# One flood from the entrance per layout. Use the same furniture exclusion
# rectangles, cell walkability and wall openings as local staff movement.
func _routes(view,layout: Dictionary) -> void:
	if is_instance_valid(mat):mat.queue_free()
	mat=null
	previous.clear()
	grid_height=int(layout.get("height",0))
	ramp_points.clear()
	tables.clear()
	positions_key=-1
	for obj in layout.objects:
		if not view.placed.has(obj.id):continue
		var key: String=view.ids[obj.definitionId]+("-alt" if obj.get("variant","")=="alternate" else "")
		var entry: Dictionary=view.library.index[key]
		if not entry.get("seats",[]).is_empty():
			var booking:={"model":view.placed[obj.id],"entry":entry,"home":view.placed[obj.id].position,"x":obj.x,"y":obj.y}
			if obj.definitionId=="bar-pair":
				for i in 2:
					var stool:=entry.merged({"seats":[entry.seats[i]]},true)
					tables[obj.id+("/2" if i else "")]=booking.merged({"entry":stool},true)
			else:tables[obj.id]=booking
	var entrance: Dictionary=layout.get("entrance",{})
	door=Vector2i(entrance.get("x",.5),entrance.get("y",.5))
	var start:=_center(door)
	match entrance.get("edge","north"):
		"south":street=Vector3(start.x,0,view.site_depth+1.3)
		"west":street=Vector3(-1.3,0,start.z)
		"east":street=Vector3(view.site_width+1.3,0,start.z)
		_:street=Vector3(start.x,0,-1.3)
	approach=LotPaths.approach(layout)
	if approach:
		street=approach[0]+Vector3.BACK*1.25
		inside=Vector3.FORWARD
	else:inside=(start-street).normalized()
	along=inside.cross(Vector3.UP)
	# Queue toward the longer stretch of pavement, leaving the door clear.
	if along.dot(Vector3(view.site_width*.5,0,view.site_depth*.5)-start)<0:along=-along
	line_head=street+inside*.62+Vector3.DOWN*.026

# Guests only visit cell centres. With a 0.4-cell body the nearest wall is
# always clear there, so test the two facing wall bits on a crossing. Mark
# the whole reserved footprint, keeping guest paths clear of moving chairs.
const STEPS:=[Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]
const OUTWARD:=[4,8,2,1]
const INWARD:=[1,2,8,4]
# Store floor cells in stacked rows, then give each ramp its own sequence
# of IDs. Only the landings connect it to the rest of the graph.
func _id(tile:Vector2i) -> int:
	return tile.y*grid_width+tile.x

func _tile(id:int) -> Vector2i:
	return Vector2i(id%grid_width,floori(float(id)/grid_width))

func _add_flights(cells:PackedByteArray,levels:int,landings:Array[int]) -> Dictionary:
	var links:={}
	for flight in flights:
		var bottom:=int(flight.level)
		if bottom+1>=levels:continue
		var base:=Vector2i(flight.x,int(flight.y)+bottom*grid_height)
		var top:=base+Vector2i.DOWN*grid_height
		for origin:Vector2i in [base,top]:
			for row in range(1,7):
				var start:=_id(origin+Vector2i.DOWN*row)
				for x in 3:cells[start+x]|=16
		for lane in 3:
			var low:=base+Vector2i(lane,7)
			var high:=top+Vector2i(lane,0)
			if cells[_id(low)]&(16|1) or cells[_id(high)]&(16|4):continue
			var at:=low
			landings.append(_id(low))
			landings.append(_id(high))
			stair_stops[_center(low)]=true
			stair_stops[_center(high)]=true
			for step in 8:
				var next:=high
				if step<7:
					# Include both exact edges so an actor never cuts a landing.
					next=_tile(cells.size()+ramp_points.size())
					ramp_points[next]=Vector3(base.x*.5+.75+(lane-1)*OUTER_LANE,bottom*3.+step*.5,(int(flight.y)+7-step)*.5)
					stair_stops[ramp_points[next]]=true
				if not links.has(at):links[at]=[]
				if not links.has(next):links[next]=[]
				links[at].append(next)
				links[next].append(at)
				at=next
	return links

# Four diners and a busser can converge several cells before reaching
# a post. Trace the walkable aisles once when the room changes. Neither
# closed walls nor an unrelated floor should extend a landing's queue.
func _mark_merges(landings:Array[int]) -> void:
	merge_stops=stair_stops.duplicate()
	for depth in 10:
		var frontier:Array[int]=[]
		for cell in landings:
			if not aisles.has_point(cell):continue
			for adjacent in aisles.get_point_connections(cell):
				var point:=aisles.get_point_position(adjacent)
				if merge_stops.has(point):continue
				merge_stops[point]=true
				frontier.append(adjacent)
		if not frontier:break
		landings=frontier

func _build_aisles(layout:Dictionary,origin:Vector2i) -> Dictionary:
	aisles.clear()
	ramp_points.clear()
	stair_stops.clear()
	merge_stops.clear()
	flights=[]
	var collision:Dictionary=layout.get("collision",{})
	if collision.is_empty():return {}
	grid_width=int(collision.width)
	grid_height=int(collision.height)
	if not Rect2i(0,0,grid_width,grid_height).has_point(origin):return {}
	var cells:=LotPaths.ground(layout)
	var upper:Array=collision.get("upper",[])
	for floor_map:Dictionary in upper:
		cells.append_array(LotPaths.ground({"collision":floor_map.merged({"width":grid_width,"height":grid_height})}))
	flights=collision.get("stairs",layout.get("site",{}).get("stairs",[]))
	var landings:Array[int]=[]
	var links:=_add_flights(cells,upper.size()+1,landings)
	var queue:Array[Vector2i]=[origin]
	var back:={origin:origin}
	aisles.add_point(_id(origin),_center(origin))
	var cursor:=0
	while cursor<queue.size():
		var cell:=queue[cursor]
		cursor+=1
		var here:=_id(cell)
		if links.has(cell):
			for adjacent:Vector2i in links[cell]:
				var next:=_id(adjacent)
				if not back.has(adjacent):
					back[adjacent]=cell
					queue.append(adjacent)
					aisles.add_point(next,_center(adjacent))
				if next>here:aisles.connect_points(here,next)
		if here>=cells.size():continue
		for side in 4:
			if cells[here]&OUTWARD[side]:continue
			var adjacent:Vector2i=cell+STEPS[side]
			var local_y:int=cell.y%grid_height+STEPS[side].y
			if adjacent.x<0 or adjacent.x>=grid_width or local_y<0 or local_y>=grid_height:continue
			var next:=_id(adjacent)
			if cells[next]&(16|INWARD[side]):continue
			if not back.has(adjacent):
				back[adjacent]=cell
				queue.append(adjacent)
				aisles.add_point(next,_center(adjacent))
			# Only connect each undirected edge once, including shortcuts
			# between aisles reached via different branches of the flood.
			if next>here:aisles.connect_points(here,next)
	if landings:_mark_merges(landings)
	return back

func _flood(layout: Dictionary,origin: Vector2i,goal:=Vector2i(-1,-1)) -> Dictionary:
	var started:=Time.get_ticks_usec()
	var back:={}
	if goal==Vector2i(-1,-1):
		back=_build_aisles(layout,origin)
	elif aisles.has_point(_id(origin)) and aisles.has_point(_id(goal)):
		var last:=origin
		for id in aisles.get_id_path(_id(origin),_id(goal)):
			var cell:=_tile(id)
			back[cell]=last
			last=cell
	Hitches.record(&"guest_routes",started)
	return back

func _nearest(endpoint: Vector3) -> Vector2i:
	var started:=Time.get_ticks_usec()
	var level:=maxi(0,roundi(endpoint.y/3.))
	var point:=Vector2i(floori(endpoint.x*2.),floori(endpoint.z*2.))
	var inside_floor:=point.x>=0 and point.x<grid_width and point.y>=0 and point.y<grid_height
	point.y+=level*grid_height
	if not inside_floor or not aisles.has_point(_id(point)):
		var closest:=aisles.get_closest_point(endpoint)
		point=door if closest<0 else _tile(closest)
		# A seat above a clear aisle must never pull a guest through the
		# slab. Prefer a reachable tile on the seat's own floor.
		if absf(endpoint.y-level*3.)<.18 and absf(_center(point).y-level*3.)>.18:
			var best:=INF
			for id in aisles.get_point_ids():
				var pos:=aisles.get_point_position(id)
				if absf(pos.y-level*3.)>.18:continue
				var gap:=pos.distance_squared_to(endpoint)
				if gap<best:
					best=gap
					point=_tile(id)
	Hitches.record(&"nearest_aisle",started)
	return point

# The server sends the intermediate, half-step footfall even on a turn.
# Keep its exact elevation and travel along Z, inset only its lateral lane.
func on_flight(point:Vector3) -> Vector3:
	if is_zero_approx(fposmod(point.y,Walk.STOREY)):return point
	for flight:Dictionary in flights:
		var x:=float(flight.x)*.5+.75
		var z:=float(flight.y)*.5+2.
		if absf(point.x-x)<.75 and absf(point.z-z)<1.5 and floori(point.y/Walk.STOREY)==int(flight.level):
			point.x=clampf(point.x,x-OUTER_LANE,x+OUTER_LANE)
			break
	return point

func plant_feet(actor) -> void:
	var point:Vector3=actor.position
	for f:Dictionary in flights:
		var run:=float(f.y)*.5+3.5-point.z
		if run<-.25 or run>Building.RISE+.25 or absf(point.x-float(f.x)*.5-.75)>.51:continue
		if absf(point.y-Building.RISE*float(f.level)-clampf(run,0.,Building.RISE))>.001:continue
		actor.stair_feet(run,Building.RISE,Building.STEP)
		return

func aisle_path(start:Vector3,end:Vector3) -> Array[Vector3]:
	var path:Array[Vector3]=[]
	if not aisles.get_point_count():return path
	var from:=_id(_nearest(start))
	var to:=_id(_nearest(end))
	for pos in aisles.get_point_path(from,to):path.append(pos)
	return path

func _path(endpoint: Vector3) -> Array[Vector3]:
	var point:=_nearest(endpoint)
	var path: Array[Vector3]=[endpoint]
	while previous.has(point):
		path.push_front(_center(point))
		if point==door:break
		point=previous[point]
	return approach+path if approach else path

# On a reconnect the first snapshot can already contain seated guests.
# Prioritize the first two parties before the room is furnished. No server
# state is retained here and a prediction never creates an actor early.
func prioritize_outfits(data:Dictionary) -> void:
	if prioritized or not outfits.preparation or outfits.task<0:return
	const Appearance=preload("res://runtime3d/appearance.gd")
	const Wardrobe=preload("res://runtime3d/wardrobe.gd")
	var shift:Dictionary=data.get("shift",{})
	var opening:Array=[] if shift.get("closedTraining") else shift.get("openingQueue",[])
	var selected:={}
	var names:={}
	for list in [opening,data.get("parties",[])]:
		for party in list:
			if selected.size()>=2:break
			if party.get("kind","npc")!="npc" or selected.has(party.id):continue
			selected[party.id]=true
			for i in int(party.size):
				var style:=Appearance.visitor(str(party.id)+"/"+str(i),i)
				for id in Wardrobe.outfit(style):
					if outfits.directory.has(id):names[id]=true
	if names:
		prioritized=true
		outfits.preparation.prioritize(names.keys())

func _make(view,identity: String,number: int,queue: int,trainer:=false,special:="") -> Dictionary:
	var started:=Time.get_ticks_usec()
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
	var _materials:=outfits.first_materials()
	actor.setup(view.renderer.load_art)
	var step:=Hitches.record(&"guest_setup",started)
	var panels:=[]
	if trainer or special=="inspector":
		actor.equip(view.wardrobe.outfit(style))
		actor.style(style)
	else:panels=outfits.dress(view,actor,style)
	step=Hitches.record(&"guest_dress",step)
	actor.scale=Vector3.ONE*view.ACTOR_SCALE
	actor.pose(0,0.)
	view.renderer.contours.clear()
	Hitches.record(&"guest_pose",step)
	var origin:=street+inside.cross(Vector3.UP)*(2.3+queue*.68)
	actor.position=origin
	var party:=identity.get_base_dir()
	var pair:=absi(hash(party+"/"+str(number & ~1)))
	var g:={"actor":actor,"style":style,"panels":panels,"path":[street],"history":[origin],"table":"","seat":number,"special":special,
		"identity":identity,"display_name":view.appearance.visitor_name(identity),"party":party,"neighbor":party+"/"+str(number ^ 1),"pair_seed":pair,
		"stride":0.,"clock":dice.randf()*TAU,"sit":0.,"leaving":false,"meal":false,"drinks":false,
		"plate":null,"cup":null,"wait":Vector3.ZERO,"trainer":trainer}
	if special:_visitor_tag(view,g)
	Hitches.record(&"spawn_guest",started)
	return g

# Follow the host through the same open aisles as staff, with a small gap
# between people. A moving party shares one reverse route map per host cell.
var walks:={}
func _walk_to(g:Dictionary,layout:Dictionary,end:Vector3,behind:int,party:String) -> void:
	Idle.clear(g)
	var goal:=_nearest(end)
	if behind>=0 and g.get("follow_goal")==goal and g.get("follow_plan")==positions_key:return
	var origin:=_nearest(g.actor.position)
	var outside:bool=g.actor.position.distance_squared_to(_center(origin))>1.
	if approach and g.actor.position.z>=street.z-.9:outside=true
	if g.actor.position.y>.05:outside=false
	if outside:origin=door
	var corner:=_center(origin)
	var path:Array[Vector3]=[]
	if behind>=0:
		g.follow_goal=goal
		g.follow_plan=positions_key
		if walks.get(party,{}).get("goal")!=goal:
			walks[party]={"goal":goal,"map":{}}
		var map:Dictionary=walks[party].map
		if not map.has(origin):map.merge(_flood(layout,goal,origin))
		while origin!=goal and map.has(origin):
			origin=map[origin]
			path.append(_center(origin))
		path.resize(maxi(0,path.size()-1-behind))
	else:
		var map:=_flood(layout,origin,goal)
		while goal!=origin and map.has(goal):
			path.push_front(_center(goal))
			goal=map[goal]
		path.append(end)
	if outside:
		# A new arrival or a reconnect may still be outside.
		path.push_front(_center(door))
		if approach:path=approach+path
		path.push_front(line_head)
		path.push_front(street)
	elif path and (Walk.landing_turn(g.actor.position,corner,path[0]) or
		(stair_stops.has(corner) and not corner.is_equal_approx(g.actor.position) and
		((absf(corner.x-path[0].x)>.25 and absf(g.actor.position.z-corner.z)>.001) or
		(absf(corner.z-path[0].z)>.2 and absf(g.actor.position.x-corner.x)>.001)))):
		# A host changing course can redirect us just before a landing.
		# Keep both the edge and the flat turn around the post, including
		# in the history used for departure.
		path.push_front(corner)
	g.path=path

func _book(view,g: Dictionary,table: String) -> void:
	Idle.clear(g)
	var booking: Dictionary=tables[table]
	var seat: Dictionary=booking.entry.seats[g.seat]
	var basis: Basis=view.library.facing(seat)
	var offset:=Vector3(float(seat.access)*.5,-float(seat.get("lift",0.)),-float(seat.pull)*.5)
	var hip: Vector3=view.library.hip(seat)
	var model: Node3D=booking.model
	g.table=table
	g.aim=model.transform*Transform3D(basis,hip)
	g.pull=model.basis*basis*offset
	if not g.trainer:g.path.append_array(_path(g.aim.origin+g.pull))
	# Props are children of the room so they can survive a table rebuild safely.
	var place_distance:=float(seat.get("reach",.425))
	var center:Vector3=g.aim*Vector3(0,.755,place_distance)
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
		var spots:=MultiMeshInstance3D.new()
		spots.multimesh=_crumbs()
		spots.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.plate.add_child(spots)
	g.cup=Glass.new()
	view.room.add_child(g.cup)
	g.cup.transform=g.aim*Transform3D(Basis.IDENTITY,Vector3(.17,.755,place_distance+.04))
	g.cup.rest=g.cup.transform
	g.cup.hide()
	if not g.trainer:
		g.paper=Paper.new()
		view.room.add_child(g.paper)
		g.paper.setup(g.aim,place_distance,g.identity)

# The same six crumbs are attached to every regular plate.
func _crumbs() -> MultiMesh:
	if not crumbs:
		var fleck:=SphereMesh.new()
		fleck.radius=.018
		fleck.height=.018
		fleck.radial_segments=7
		fleck.rings=3
		var sauce:=StandardMaterial3D.new()
		sauce.albedo_color=Color("bd6029")
		fleck.material=sauce
		crumbs=MultiMesh.new()
		crumbs.transform_format=MultiMesh.TRANSFORM_3D
		crumbs.mesh=fleck
		crumbs.instance_count=6
		for i in 6:
			var point:=Vector3(-.2+.03*(i%3),.013,.1+.044*(i%4))
			crumbs.set_instance_transform(i,Transform3D(Basis.IDENTITY,point))
	return crumbs

func _remove(g: Dictionary) -> void:
	if g.get("panels"):outfits.retire(g.panels)
	if g.get("special"):
		g.sign.queue_free()
		if g.has("stem"):g.stem.queue_free()
	for node in [g.actor,g.plate,g.cup,g.get("paper")]:
		if is_instance_valid(node):node.queue_free()

func _friend_marker(view) -> MeshInstance3D:
	if not star_mesh:
		var paint:=StandardMaterial3D.new()
		paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
		paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.albedo_color=Color("ffd26aaf")
		paint.cull_mode=BaseMaterial3D.CULL_DISABLED
		star_mesh=ImmediateMesh.new()
		star_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,paint)
		for i in 10:
			star_mesh.surface_add_vertex(Vector3.ZERO)
			for j in [i,i+1]:
				star_mesh.surface_add_vertex(Vector3.UP.rotated(Vector3.FORWARD,j*PI/5.)*(.037 if j%2 else .083))
		star_mesh.surface_end()
	var mark:=MeshInstance3D.new()
	mark.mesh=star_mesh
	mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.room.add_child(mark)
	mark.hide()
	return mark

func _place_star(view,g:Dictionary) -> void:
	var star:MeshInstance3D=g.sign
	star.global_position=_head(g)+Vector3.UP*.24
	# Depth handles objects and closed doors. Check the wall spans as well
	# so transparent windows and cutaway walls cannot reveal the guest.
	var eye:Vector3=view.room.to_local(view.lens.global_position)
	var point:Vector3=view.room.to_local(star.global_position)
	var level:=roundi(g.actor.position.y/3.)
	var walls:Array=sight_floors[level-1].walls if level>0 and level<=sight_floors.size() else sight_walls
	star.visible=g.actor.visible and (not view.eye_view or (floori(eye.y/3.)==level and FaceHint.clear_line(
		Vector2(eye.x,eye.z)*2.,Vector2(point.x,point.z)*2.,walls)))

func _visitor_tag(view,g: Dictionary) -> void:
	if g.special=="friend":
		g.sign=_friend_marker(view)
		return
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
		if g.special=="friend":_place_star(view,g)
		elif g.special:tagged.append(g)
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
	g.actor.basis=g.aim.basis.orthonormalized().scaled(Vector3.ONE*view.ACTOR_SCALE)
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
	var machine_id: String=str(data.get("cleanup",{}).get("pit",{}).get("machineId",""))
	if view.placed.has(machine_id):sites["Dish station"]=view.placed[machine_id].position
	for station in data.sanitation.get("stations",[]):
		var key:=str(station.key)
		if key.begins_with("chairs:") or key.begins_with("table:"):
			var id:=key.substr(key.find(":")+1)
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
		if "spill" in str(incident.type):spill=Vector3(incident.x*.5,incident.get("elevation",0.),incident.y*.5)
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
	for point in approach:route.add_point(point)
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
	for i in range(approach.size()-1,-1,-1):route.add_point(approach[i])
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
	inspector.clock+=delta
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
	var update:=cadence.due(inspector,delta,inspecting.is_empty())
	var heading: Vector3
	if inspecting.is_empty():
		heading=route.sample_baked(minf(traveled+.14,route.get_baked_length()))-actor.position
		if update:actor.pose(1,traveled*TAU/(view.wardrobe.STRIDE*view.ACTOR_SCALE))
	else:
		heading=inspecting.aim-actor.position
		if update:
			actor.pose(0,0.,1.,sin(elapsed*2.2))
			actor.orient("Spine",Basis(Vector3.RIGHT,.16+.04*cos(elapsed*2.3)))
			actor.orient("Head",Basis(Vector3.UP,.35*sin(elapsed*1.6))*Basis(Vector3.RIGHT,.2))
	if heading.length_squared()>.0001:
		var facing:=atan2(heading.x,heading.z)
		if not delta:actor.rotation.y=facing
		Turn.advance(inspector,facing,delta)
		if update:Turn.pose(inspector,inspecting.is_empty())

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
func _queue(view,rows: Array,now: int,seen: Dictionary,admit:=Callable(),only:="") -> void:
	var slot:=0
	var gap:=0.
	for row in rows:
		if int(row.arrivedAt)>now:continue
		if not is_instance_valid(mat):_mat(view)
		var age: float=maxf(0.,(now-int(row.arrivedAt))*.001)
		for i in int(row.size):
			var id:=str(row.id)+"/"+str(i)
			seen[id]=true
			if (only and id!=only) or (not guests.has(id) and admit.is_valid() and not admit.call(id,i)):
				slot+=1
				continue
			var at:=line_head+along*(.39+.79*slot+gap)-inside*(.15 if slot%2 else 0.)
			if not guests.has(id):
				var fresh:=_make(view,id,i,slot)
				fresh.actor.position=at+along*maxf(0.,2.7-SPEED*age)
				fresh.actor.rotation.y=atan2(-along.x,-along.z)
				fresh.queued=true
				guests[id]=fresh
			var g: Dictionary=guests[id]
			if g.wait!=at:
				Idle.clear(g)
				g.wait=at
				g.path=[at] if not g.actor.position.is_equal_approx(at) else []
				# When a training-only hour is declared, leave along the
				# sidewalk. Never retrace the line through the doorway.
				g.history=[at+along*8.]
			slot+=1
		gap+=.32

func _arrange(layout:Dictionary) -> void:
	var slides:Array=layout.get("tableSlides",[])
	var key:=hash(slides)
	if key==positions_key:return
	positions_key=key
	walks.clear()
	for booking in tables.values():
		booking.model.position=booking.home
	for slide in slides:
		var t:Dictionary=tables.get(slide.id,{})
		if t:t.model.position=t.home+Vector3(slide.x-t.x,0,slide.y-t.y)*.5
	previous=_flood(layout,door)

# Rigs and place settings belong to the room, not the furniture subtree.
# Rebind chairs after a rebuild. Only a changed seat needs a new booking.
func _refresh_bookings(view,changed_stairs:=false) -> void:
	for id in guests.keys():
		var g:Dictionary=guests[id]
		g.erase("follow_goal")
		if not g.table:continue
		var booking:Dictionary=tables.get(g.table,{})
		if booking and g.seat<booking.entry.seats.size():
			var seat:Dictionary=booking.entry.seats[g.seat]
			var target:Transform3D=booking.model.transform*Transform3D(view.library.facing(seat),view.library.hip(seat))
			if target.is_equal_approx(g.aim):
				# Rebuild the departure route if a new plan moved a flight
				# while this booking stayed at the very same table.
				if changed_stairs and g.sit==1. and not g.leaving and not g.has("trip"):
					g.history=[g.history[0],street]
					g.history.append_array(_path(g.aim.origin+g.pull))
				g.erase("chair")
				g.parked=false
				continue
		_remove(g)
		guests.erase(id)

func sync(view,data: Dictionary,admit:=Callable(),only:="") -> void:
	sight_walls=data.layout.get("walls",[])
	sight_floors=data.layout.get("site",{}).get("upper",[])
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
	var rebuilt:=next_signature!=signature
	if rebuilt:
		signature=next_signature
		walks.clear()
		for g in training.values():_stop_training(view,g)
		training.clear()
		if inspector:
			_remove(inspector)
			inspector={}
		_routes(view,data.layout)
	_arrange(data.layout)
	if rebuilt:
		var new_stairs:=hash(data.layout.get("site",{}).get("stairs",[]))
		_refresh_bookings(view,stair_key!=new_stairs)
		stair_key=new_stairs
	if visiting and not only:_visit(view,data,visit,elapsed)
	# A present employee sits in their own rig. Never put a training extra on their lap.
	if not only:_sync_training(view,drills.filter(func(row):return not view.actors.has(row.get("characterId",""))))
	var seen:={}
	_queue(view,line,int(data.get("serverTime",0)),seen,admit,only)
	var waiting:=0
	var arrivals:=0
	var escorts:={}
	# A partially served ticket still has its own tray. Only the items that
	# left it belong on the table until the finished meal replaces them.
	var handed_meals:={}
	var handed_drinks:={}
	var table_tasks:={}
	for ticket in data.get("tasks",[]):
		if ticket.get("partyId"):
			if not table_tasks.has(ticket.partyId):table_tasks[ticket.partyId]=[]
			table_tasks[ticket.partyId].append(ticket)
		var context:Dictionary=ticket.get("context",{})
		var handed:Array=context.get("handedOut",[])
		if handed:
			var meals:Array=context.get("meals",[])
			var drinks:Array=context.get("drinks",[])
			for j in handed.size():
				if not handed[j]:continue
				var recipient:=str(ticket.partyId)+"/"+str(int(handed[j])-1)
				if j<meals.size():handed_meals[recipient]=meals[j]
				elif j-meals.size()<drinks.size():handed_drinks[recipient]=drinks[j-meals.size()]
		var escort:Dictionary=context.get("escort",{})
		if not escort:continue
		var lead:Dictionary={}
		for p in data.get("presences",[]):
			if p.characterId==ticket.get("claimedByCharacterId"):
				lead=p
				break
		escorts[ticket.partyId]={"trip":escort,"host":lead}
	for slot in data.get("dutySlots",[]):
		var npc=slot.get("npc")
		if not npc or not npc.get("leadingPartyId"):continue
		var key:String=npc.leadingPartyId
		if escorts.get(key,{}).get("trip",{}).has("sittingAt"):continue
		for pos in data.layout.get("crewPositions",[]):
			if pos.id!=slot.id:continue
			var route:={"menus":[]}
			if npc.get("seatingAt"):
				var times:=[]
				for i in 16:times.append(int(npc.seatingAt)+1750+i*580)
				route.sittingAt=times
			escorts[key]={"trip":route,"host":pos}
			break
	for key in walks.keys():
		if not escorts.has(key):walks.erase(key)
	# A deferred seat must use the same paper, route and tray logic as a
	# regular arrival without replaying updates on the other seated guests.
	var wanted:=only.get_base_dir()
	for party in data.get("parties",[]):
		if party.get("kind","npc")!="npc":continue
		var visitor:=str(party.get("specialGuest",""))
		var props:=Paper.service(party,table_tasks.get(party.id,[]),int(data.get("serverTime",0))) if not only or party.id==wanted else {}
		var host:Dictionary=escorts.get(party.id,{}).get("host",{})
		var trip_data:Dictionary=escorts.get(party.id,{}).get("trip",{})
		for i in range(int(party.size)):
			var id: String=str(party.id)+"/"+str(i)
			if only and id!=only:
				var other:Dictionary=guests.get(id,{})
				if other:
					if not other.table and other.wait!=Vector3.ZERO:waiting+=1
					if other.path and other.path[0]==street:arrivals+=1
				continue
			var table:=str(party.get("tableObjectId",""))
			var seat_index:int=i
			for part in party.get("tables",[]):
				if seat_index<int(part.seats):
					table=str(part.tableObjectId)
					break
				seat_index-=int(part.seats)
			seen[id]=true
			var fresh:=not guests.has(id)
			if fresh:
				if admit.is_valid() and not admit.call(id,i):continue
				var special:="friend" if i==0 and visitor=="friend" else ""
				guests[id]=_make(view,id,i,arrivals,false,special)
				guests[id].friend_table=visitor=="friend"
				arrivals+=1
			var g: Dictionary=guests[id]
			if g.leaving:
				# A partial update or a reconnect may briefly omit this party.
				g.leaving=false
				g.path.clear()
				if g.table and g.sit==0.:_walk_to(g,data.layout,g.aim.origin+g.pull,-1,party.id)
			if g.get("queued"):
				Idle.clear(g)
				g.queued=false
				g.path=[line_head]
				g.history=[street-along*6.,street]
				g.wait=Vector3.ZERO
				g.friend_table=visitor=="friend"
				if visitor=="friend" and i==0:
					g.special="friend"
					_visitor_tag(view,g)
			if g.table.is_empty():
				if trip_data and host and not trip_data.has("sittingAt"):
					_walk_to(g,data.layout,Vector3(host.x*.5,host.get("elevation",0.),host.y*.5),i,party.id)
				elif party.get("state")=="waiting" and not trip_data.has("sittingAt"):
					# The host may choose a different table. Wait at the
					# entrance until the seat assignment is final.
					if g.wait==Vector3.ZERO:
						g.wait=line_head+inside*.4-along*.48*waiting
						g.path.append(g.wait)
					waiting+=1
				elif tables.has(table) and seat_index<tables[table].entry.seats.size():
					g.seat=seat_index
					_book(view,g,table)
					if fresh and not trip_data and party.get("state") in ["ordering","dining"]:
						# Joining mid-service must not replay the entrance. Keep
						# the route as history for when the party actually leaves.
						g.history.append_array(g.path)
						g.path.clear()
						g.sit=1.
						g.actor.rotation.y=g.aim.basis.get_euler().y
						_seat(view,g,0.)
					elif trip_data or g.has("follow_goal"):
						_walk_to(g,data.layout,g.aim.origin+g.pull,-1,party.id)
						if trip_data.has("sittingAt"):
							g.sit_delay=maxf(0.,(int(trip_data.sittingAt[i])-int(data.serverTime))*.001-SIT_TIME)
				else:
					waiting+=1
					if g.wait==Vector3.ZERO:
						g.wait=street+(_center(door)-street).normalized().cross(Vector3.UP)*(-.64*waiting)
						g.path.append(g.wait)
			g.meal=party.platesOnTable>i if party.has("platesOnTable") else party.get("servicePhase","") in MEAL_PHASES
			var dishes:Array=party.get("servedMeals",[])
			# A returned plate leaves a hole at its own seat. Never infer
			# its replacement from other guests' plates or the service phase.
			if party.has("servedMeals"):g.meal=i<dishes.size() and dishes[i]!=null
			if handed_meals.has(id):g.meal=true
			if g.meal and g.plate:
				# Older snapshots only identified the main. Keep training props,
				# table crumbs and glasses independent of the meal mesh.
				var meal:Dictionary=handed_meals[id] if handed_meals.has(id) else dishes[i] if dishes else {"menuId":party.get("order",{}).get("main","")}
				var plate_key:=hash(meal)
				if not g.plate.mesh or g.get("plate_key")!=plate_key:
					g.plate_key=plate_key
					var plated:=Time.get_ticks_usec()
					g.plate.mesh=view.serving_trays.serving(meal)
					Hitches.record(&"guest_plate",plated)
			var cups:Array=party.get("servedDrinks",[])
			g.drinks=(i<cups.size() and cups[i]!=null) if cups else party.get("drinksServed",false)
			if handed_drinks.has(id):g.drinks=true
			if g.get("paper"):
				if trip_data:
					for j in trip_data.menus.size():
						var drop:Dictionary=trip_data.menus[j]
						if int(drop.seat)!=i:continue
						var spot:Vector3=g.plate.position+Vector3(drop.x,0.,drop.z)*.001
						var height:=0
						for k in j:
							var lower:Dictionary=trip_data.menus[k]
							var other:Dictionary=guests.get(party.id+"/"+str(int(lower.seat)),{})
							if not is_instance_valid(other.get("plate")):continue
							var on_table:Vector3=other.plate.position+Vector3(lower.x,0.,lower.z)*.001
							if spot.distance_to(on_table)<.19:height+=1
						g.paper.place_menu({"x":drop.x,"z":drop.z,"stack":height})
				else:
					g.paper.sync(props,i==0,g.meal)
				if g.drinks:
					var drink:Dictionary=handed_drinks[id] if handed_drinks.has(id) else cups[i] if cups else {"id":party.get("servedDrinkId","water")}
					var now:=int(data.get("serverTime",0))
					g.cup.fill_with(str(drink.id),drink,now,view.serving_trays)
					# Schedule once on the local animation clock. Repeated snapshots
					# cannot replay a sip or interrupt the return during a fill change.
					var until:float=(g.cup.next_sip-now)*.001
					if g.cup.next_sip and until>0. and until<3. and g.get("sip_id")!=g.cup.next_sip:
						g.sip_id=g.cup.next_sip
						# The center banquette places its glass over the far edge of the
						# split tabletop, outside this rig's seated reach.
						if until>=1.22 and g.sit==1. and not g.has("trip") and not g.has("address") and not g.cup.vessel.is_empty():
							g.sip_at=g.clock+until
					if g.has("sip_at") and int(drink.get("servedAt",0))>=g.sip_id:
						g.erase("sip_at")
				else:
					g.erase("sip_at")
					g.cup.set_down()
				# Prop visibility follows the delivery packet, even when a parked
				# guest is off camera and their next skeleton update is deferred.
				_show_setting(g)
	# A single gesture from the leader acknowledges the host for the party.
	# Repeated snapshots, a reconnect or a delayed packet never loop it.
	for greeting in shift.get("hostVisits",[]):
		if only and only!=str(greeting.id)+"/0":continue
		var guest:Dictionary=guests.get(str(greeting.id)+"/0",{})
		if not guest or not greeting.get("servedAt") or guest.get("greeted")==greeting.servedAt:continue
		guest.greeted=greeting.servedAt
		var delay:float=clampf((int(data.serverTime)-int(greeting.servedAt))*.001,0.,1.)
		if delay>=.94 or guest.has("trip") or guest.has("address"):continue
		var point:Vector3=guest.actor.position
		var closest:=INF
		for employee in data.get("presences",[]):
			if employee.get("roleId")!="host-busser" or absf(employee.get("elevation",0.)-point.y)>.8:continue
			var gap:=Vector2(employee.x,employee.y)*.5-Vector2(point.x,point.z)
			if gap.length_squared()>=closest:continue
			closest=gap.length_squared()
			guest.host_nod=guest.clock-delay
			guest.host_face=atan2(gap.x,gap.y)
	var away:={}
	var single=data.layout.get("restroomTrip")
	for trip in data.layout.get("restroomTrips",[single] if single else []):
		away[str(trip.partyId)+"/"+str(int(trip.seat))]=trip
	for id in guests:
		if only and id!=only:continue
		var g: Dictionary=guests[id]
		if seen.has(id):
			if away.has(id) or g.has("trip"):
				_restroom(g,data.layout,away.get(id),int(data.get("serverTime",0)))
			continue
		if g.leaving or (not data.has("parties") and not g.get("queued")):continue
		g.queued=false
		Idle.clear(g)
		g.leaving=true
		if g.get("trip",{}).get("heading_back",false):
			var exit_route:Array=g.history.duplicate()
			exit_route.reverse()
			g.path.append_array(exit_route)
		else:
			g.path=g.history.duplicate()
			g.path.reverse()
		g.erase("trip")
		if g.plate:
			g.plate.hide()
			g.cup.hide()

# Route from the seat through the same aisles and door as the player.
# The visit is server timed. A snapshot can never restart the walk.
func _restroom(g:Dictionary,layout:Dictionary,trip,now:int) -> void:
	if not g.has("trip"):
		if not trip or g.sit<1. or now>=trip.returnAt or g.get("last_trip")==trip.startedAt:return
		g.last_trip=trip.startedAt
		var room:Dictionary=layout.restroom
		var toilet:=Vector2i(int(room.x)+1,int(room.y)+1)
		var sink:=toilet+Vector2i.DOWN
		if room.get("stalls"):
			var slot:=int(trip.get("stallIndex",0))
			if slot<0 or slot>=room.stalls.size():return
			toilet.x=int(room.stalls[slot].x)
			sink.x=int(room.sinks[slot%room.sinks.size()].x)
		var start:=_nearest(g.aim.origin+g.pull)
		var route:=_flood(layout,start,toilet)
		if not route.has(toilet):return
		var cell:=toilet
		while cell!=start:
			g.path.push_front(_center(cell))
			cell=route[cell]
		g.path.push_front(_center(start))
		var wash_path:Array[Vector3]=[]
		if room.get("stalls"):wash_path.append(_center(toilet+Vector2i.DOWN))
		wash_path.append(_center(sink))
		g.trip={"home":g.history.size(),"wash_path":wash_path,"washing":false,"heading_back":false}
	if g.trip.heading_back:return
	if not trip or now>=trip.returnAt:
		g.trip.heading_back=true
		g.path=g.history.slice(g.trip.home-1)
		g.path.reverse()
		g.history.resize(g.trip.home)
	elif now>=trip.washAt and not g.trip.washing:
		g.trip.washing=true
		g.path.append_array(g.trip.wash_path)

# Opening and reception queues are straight lines ordered by party. Adjacent
# pairs are nearest neighbors, and the last guest in an odd party waits solo.
# Never aim at a stranger, a former spot in line or a moving guest.
func _nod(g:Dictionary) -> Vector2:
	var phase:float=clampf(g.clock-g.host_nod,0.,1.)
	var weight:=sin(PI*phase)
	var glance:=angle_difference(g.actor.rotation.y,g.host_face)
	return Vector2(clampf(glance,-.65,.65)*weight,.21*weight*sin(phase*TAU))

func _waiting(g:Dictionary,delta:float) -> void:
	var actor=g.actor
	var queued:bool=g.get("queued",false)
	var update:=cadence.due(g,delta,false)
	if update:
		var peer:Dictionary=guests.get(g.neighbor,{})
		var seed_value:int=g.pair_seed
		var variant:=2*(seed_value%53)+int(g.seat)%2
		var cycle:=24.+float(seed_value%87)*.1
		var phase:=fposmod(social_clock+float(seed_value%271)*.13,cycle)
		var facing:=inside*.74-along if queued else inside
		var check_at:=8.1+6.2*(variant%2)+float(seed_value%81)*.01
		var chat:=false
		if phase<7.65 and peer and peer.path.is_empty() and not peer.table and not peer.leaving and peer.wait!=Vector3.ZERO and not peer.has("follow_goal"):
			var gap:Vector3=peer.actor.position-actor.position
			if gap.length_squared()>.18 and gap.length_squared()<1.:
				# Keep the inner elbow clear where the line bunches up.
				facing=gap.normalized()+inside*(.21 if queued else .68)
				chat=true
		if chat:
			Idle.pose(g,"chat",phase,variant,7.65-phase)
		elif phase>=check_at and phase<check_at+5.7:
			Idle.pose(g,"phone",phase-check_at,variant,check_at+5.7-phase)
		else:
			Idle.pose(g,"look",g.clock,variant)
		g.wait_yaw=atan2(facing.x,facing.z)
	Turn.advance(g,g.get("wait_yaw",actor.rotation.y),delta)
	if update:
		Turn.pose(g,false)
		if g.has("host_nod"):
			var gesture_nod:=_nod(g)
			actor.orient("Head",Basis(Vector3.UP,gesture_nod.x)*Basis(Vector3.RIGHT,gesture_nod.y))

func _available(g:Dictionary) -> bool:
	return not g.is_empty() and g.sit==1. and not g.leaving and not g.has("trip") and not g.has("sip_at") and g.paper.lift==0. and g.paper.mode!="bill"

# Chatter has already grouped the occupants by table. Only search that small
# list when a voice starts. A speaker addresses the closest free companion.
func converse(members:Array,index:int,duration:float) -> void:
	if index>=members.size():return
	var speaker:Dictionary=guests.get(members[index],{})
	if speaker.has("address") or not _available(speaker):return
	var listener:Dictionary={}
	var best:=4.
	for id in members:
		if id==members[index]:continue
		var other:Dictionary=guests.get(id,{})
		if other.has("address") or not _available(other) or other.party!=speaker.party:continue
		var dist:float=speaker.actor.position.distance_squared_to(other.actor.position)
		if dist<best:
			listener=other
			best=dist
	if not listener:return
	for guest in [speaker,listener]:
		var talks:=is_same(guest,speaker)
		var partner:Dictionary=listener if talks else speaker
		var aim:Vector3=guest.aim.basis.inverse()*(partner.actor.position-guest.actor.position)
		guest.turn={"start":guest.clock+(0. if talks else .18),"length":maxf(1.3,duration+.2),
			"yaw":clampf(atan2(aim.x,aim.z),-1.04,1.04),"speaking":talks}

func _head(g: Dictionary) -> Vector3:
	var actor=g.actor
	var head: Transform3D=actor.rig.get_bone_global_pose(actor.bind.Head[0])
	return actor.rig.to_global(head.origin+Vector3.UP*.22)

func _pose(g: Dictionary,amount: float,scale: float) -> void:
	var actor=g.actor
	var t: float=g.clock
	var paper=g.get("paper")
	var reading:float=paper.lift if paper else 0.
	var reach:=0.
	var sip:=0.
	if g.has("sip_at"):
		var age:float=t-g.sip_at
		if g.sit<1. or g.leaving or g.has("trip") or reading>0. or paper.mode=="bill" or g.cup.vessel.is_empty() or age>=1.35 or (g.has("address") and age<=-1.22):
			g.erase("sip_at")
		else:
			reach=smoothstep(-1.22,-.87,age)*(1.-smoothstep(.97,1.35,age))
			sip=smoothstep(-.87,-.12,age)*(1.-smoothstep(.22,.97,age))
	if g.get("cup") and g.cup.lifted and not reach:g.cup.set_down()
	var bite:=smoothstep(.16,.93,sin(t*1.83))*amount*(1.-reach) if g.meal and not (paper and paper.mode=="bill") else 0.
	# Once seated, the chair fixes the pelvis and legs. The upper-body solve
	# below already sets the entire spine, head and both arms each sample.
	if amount<1. or not g.get("planted",false):
		_plant(g,amount,scale)
		g.planted=amount==1.
	var yaw:=sin(t)*.18*amount*(1.-sip)
	var gesture:=0.
	var nod:=0.
	var twist:=0.
	if g.has("turn"):
		var age:float=t-g.turn.start
		var left:float=g.turn.length-age
		if left<=0. or not _available(g):
			g.erase("turn")
		else:
			# Let the torso follow the gaze. The right hand opens to make a
			# point and settles between phrases, leaving the meal hand free.
			var engaged:=smoothstep(0.,.31,age)*smoothstep(0.,.42,left)*(1.-bite)
			yaw=lerpf(yaw,g.turn.yaw,engaged)
			twist=.25*g.turn.yaw*engaged
			if g.turn.speaking:gesture=engaged*(.78+.22*cos(t*6.8))
			else:nod=engaged*(.048-.09*cos(age*7.8))
	var lean:=(.082+.036*sin(t*1.8))*amount+.105*bite+.045*sip+.38*nod
	var tilt:=.09*amount+.24*bite+.19*reading-.17*sip+nod
	if g.has("address"):
		# Listen between phrases. Finish setting down a glass or menu
		# before gesturing, and ease back to idle on the guest's own clock.
		var address:Dictionary=g.address
		var dt:=maxf(0.,t-address.at)
		address.at=t
		var active:bool=address.active and not g.get("leaving",false) and not g.has("trip")
		address.attention=move_toward(address.attention,1. if active else 0.,dt*3.5)
		address.talk=move_toward(address.talk,1. if active and address.speaking else 0.,dt*4.8)
		var attention:=smoothstep(0.,1.,address.attention)*(1.-reach)
		var talk:=smoothstep(0.,1.,address.talk)
		var beat:=talk*(.5+.5*sin(t*5.))
		var response:=float(address.get("reaction",0.))
		bite*=1.-attention
		yaw=lerpf(yaw,address.yaw-.16*maxf(-response,0.),attention)
		twist=lerpf(twist,.31*address.yaw,attention)
		lean=lerpf(lean,.015+.026*beat,attention)
		tilt=lerpf(tilt,address.pitch+.042*beat+.08*response,attention)
		gesture=lerpf(gesture,talk*(.67+.28*sin(t*4.))*(1.-smoothstep(0.,.34,reading)),attention)
		if not active and address.attention==0.:g.erase("address")
	elif g.has("host_nod") and not reach:
		var gesture_nod:=_nod(g)
		yaw=lerpf(yaw,gesture_nod.x,sin(PI*clampf(t-g.host_nod,0.,1.)))
		tilt+=gesture_nod.y
	if g.has("look"):
		# A seated player's head follows their own gaze. Solve the arms
		# afterwards so their hands stay on the table during a glance.
		yaw=g.look.x
		twist=Turn.shoulders(yaw)
		tilt=-g.look.y
	actor.orient("Spine",Basis(Vector3.UP,twist)*Basis(Vector3.RIGHT,lean))
	actor.orient("Head",Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,tilt))
	_reach(g,amount,scale,paper,reading,bite,reach,sip,gesture)

func _plant(g:Dictionary,amount:float,scale:float) -> void:
	var actor=g.actor
	actor.pose(0,0.)
	var pelvis: Vector3=actor.rests.Pelvis.origin
	var cushion:=float(tables[g.table].entry.seats[g.seat].surface)*.5
	pelvis.y=lerpf(pelvis.y,cushion/scale+preload("res://scripts/world_scale.gd").PELVIS_GAP,amount)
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

func _reach(g:Dictionary,amount:float,scale:float,paper,reading:float,bite:float,reach:float,sip:float,gesture:float) -> void:
	var actor=g.actor
	var t:float=g.clock
	for side in ["_L","_R"]:
		var rest:=Vector3(.312,.757,.046) if side=="_L" else Vector3(-.29,.757,.046)
		# Reach in table metres, then convert to the rig's local units.
		var target:=Vector3(.14 if side=="_L" else -.14,.792,.37)/scale
		if side=="_L" and g.meal:
			var head: Transform3D=actor.rig.get_bone_global_pose(actor.bind.Head[0])
			var mouth:=head.origin+head.basis.orthonormalized()*Vector3(.045,.11,.19)
			target=(Vector3(.062,.838,paper.reach-.015 if paper else .41)/scale).lerp(mouth,bite)
		if side=="_R" and g.trainer:target=Vector3(-.052+.035*sin(2.*t),.84,.38+.042*cos(t))/scale
		if paper and paper.mode=="bill" and side=="_R":target=Vector3(-.105,.793,.327)/scale
		if reading>0.:
			target=target.lerp(paper.hand(side)/scale,smoothstep(0.,.34,reading))
		var direction:=Vector3(-.025 if side=="_L" else .025,.023+.08*bite+.042*reading,.1)
		if side=="_R" and gesture>0.:
			target=target.lerp(Vector3(-.17+.073*sin(t*4.6),.986+.044*sin(t*5.7),.295)/scale,gesture)
			direction=direction.lerp(Vector3(.067,.072,.047),gesture)
		if side=="_L" and reach:
			var head:Transform3D=actor.rig.get_bone_global_pose(actor.bind.Head[0])
			var lips:=head.origin+head.basis.orthonormalized()*Vector3(0,.118,.132)
			target=target.lerp(g.cup.raise_to(g.aim,lips*scale,sip)/scale,reach)
			direction=direction.lerp(Vector3(-.027,.022+.05*sip,.1),reach)
		if side=="_R" and g.get("call",0):
			var urgency:=float(g.call)
			var beat:=sin(t*(4.+urgency))
			var reach_up:=smoothstep(-.67,.05,cos(t*1.34))
			target=target.lerp(Vector3(-.275+.087*beat,1.08+urgency*.097,.18)/scale,reach_up)
			direction=direction.lerp(Vector3(beat*.04,.135,.021),reach_up)
		actor.grip(side,rest.lerp(target,amount),direction)

func _move_chair(view,g: Dictionary,pull: float) -> void:
	var booking: Dictionary=tables[g.table]
	var seat: Dictionary=booking.entry.seats[g.seat]
	if seat.type=="bench":return
	var chair:=g.get("chair") as MeshInstance3D
	if not is_instance_valid(chair):
		chair=booking.model.find_child(booking.entry.key+"_"+seat.tag,true,false) as MeshInstance3D
		g.chair=chair
	if chair:chair.position=chair.get_meta("rest",Vector3.ZERO)+view.library.facing(seat)*Vector3.FORWARD*.5*pull

func _show_setting(g:Dictionary) -> void:
	var at_table:bool=not g.leaving and (g.has("trip") or g.sit>.88)
	g.plate.visible=(g.meal or g.trainer) and at_table
	g.cup.visible=g.drinks and at_table

func _seat(view,g: Dictionary,delta: float) -> void:
	var actor=g.actor
	var away:=g.has("trip")
	# A fully seated guest can update their paper, props and skeleton
	# together. Advance by elapsed time so putting a menu down or paying
	# takes the same time at every distance, including behind the camera.
	var resting:bool=g.get("parked",false) and not g.leaving and not away
	var update:=cadence.due(g,delta,not resting or g.has("address"))
	if resting and not update:return
	if g.get("sit_delay",0.)>0. and not g.leaving:
		g.sit_delay-=delta
		Turn.advance(g,g.aim.basis.get_euler().y,delta)
		if update:
			actor.pose(0,0.,1.,sin(g.clock*2.2))
			Turn.pose(g)
		return
	# A parked actor's root transform is fixed. Rewriting it every frame
	# invalidates each child transform even when its next pose isn't due.
	if g.leaving or away or not g.get("parked",false):
		# The seat solver owns the root and gaze until the next walk.
		g.erase("gaze")
		g.erase("turning")
		var seat:Dictionary=tables[g.table].entry.seats[g.seat]
		g.sit=move_toward(g.sit,0. if g.leaving or away else 1.,delta/SIT_TIME)
		var slide:=smoothstep(.5,1.,g.sit)
		var facing:float=g.aim.basis.get_euler().y
		actor.rotation.y=facing if g.sit==1. else lerp_angle(actor.rotation.y,facing,1.-exp(-delta*15.))
		actor.position=g.aim.origin+g.pull*(1.-slide)
		_move_chair(view,g,0. if g.sit==0. else seat.park+seat.pull*(1.-slide))
		g.parked=g.sit==1.
	_show_setting(g)
	if g.sit==0.:g.erase("last_seated_at")
	if not update:return
	var elapsed:float=g.clock-g.get("last_seated_at",g.clock-delta)
	if g.sit>0.:g.last_seated_at=g.clock
	if g.get("paper"):
		g.paper.update_detail(cadence.distance_squared)
		var ready:bool=g.paper.ready_to_order
		if g.has("address") and g.paper.mode=="menu":
			g.paper.ready_to_order=true
			g.paper.phase_age=maxf(3.4,g.paper.phase_age)
		g.paper.animate(elapsed,not g.leaving and not away and g.sit>.88,g.clock)
		g.paper.ready_to_order=ready
	_pose(g,smoothstep(0.,.55,g.sit),view.ACTOR_SCALE)

# At a right-angle merge, reserve a whole grid cell before the turn.
# Two people 40 cm short of the crossing are more than 50 cm apart,
# but neither could then advance without passing through the other.
func aisle_clearance(at:Vector3,next:Vector3,other:Vector3,ahead:Vector3,priority:bool) -> float:
	var gap:=other-at
	var axis:=(next-at).normalized()
	var ours:=gap.dot(axis)
	if ours<=0. or absf(gap.cross(axis).y)>=.49999:return INF
	var theirs:=-gap.dot(ahead.normalized())
	if theirs>0. and (ours<theirs-.001 or (absf(ours-theirs)<.001 and priority)):return INF
	return maxf(0.,ours-.5)

# The host's path describes a destination, not the space between followers.
# Recheck the next step on the flight and both landing approaches, including
# after a seat assignment replaces the escort path or a party stands to go.
func _yield_step(view,g:Dictionary,at:Vector3,next:Vector3) -> bool:
	var travel:=next-at
	if travel.is_zero_approx():return false
	for occupants:Dictionary in [view.coworkers.crew,guests]:
		for id in occupants:
			var other:Dictionary=occupants[id]
			if other.actor==g.actor:continue
			var p:Vector3=other.actor.position
			if absf(next.y-p.y)>.8 or Vector2(next.x-p.x,next.z-p.z).length_squared()>.8*.8:continue
			if not other.path:continue
			if is_equal_approx(next.y,p.y) and is_equal_approx(next.y,at.y) and not p.is_equal_approx(at):
				if aisle_clearance(at,next,p,other.path[0]-p,g.identity<str(id))+.0001<travel.length():return true
				continue
			if Vector2(next.x-p.x,next.z-p.z).length_squared()>.55*.55:continue
			# Several paths can merge at right angles to the same landing.
			# A walker who is already separating has the right of way.
			if p.is_equal_approx(at):
				if g.identity<str(id):continue
			elif next.distance_squared_to(p)>=at.distance_squared_to(p):continue
			# A person waiting for an escort or walking into us must also
			# be able to move. Keep priority deterministic on a deadlock.
			if travel.dot(other.path[0]-p)<=0. and g.identity<str(id):continue
			return true
	return false

func animate(view,delta: float,observer:Camera3D=null,warm_wardrobe:=true) -> void:
	if not guests and not training and not inspector:return
	social_clock+=delta
	cadence.begin(observer if observer else view.lens)
	if inspector:_inspect(view,delta)
	for g in training.values():
		g.clock+=delta
		_pin(view,g)
		_seat(view,g,delta)
	var ids:=guests.keys()
	if warm_wardrobe and ids and outfits.pending and Time.get_ticks_msec()>=outfits.next_step:
		var started:=Time.get_ticks_usec()
		outfits.warm(view,guests[ids[0]].actor,Time.get_ticks_msec())
		Hitches.record(&"guest_wardrobe",started)
	for id in ids:
		var g: Dictionary=guests[id]
		var actor=g.actor
		g.clock+=delta
		if g.has("host_nod") and g.clock-g.host_nod>=1.:
			g.erase("host_nod")
			g.erase("host_face")
		if g.has("trip"):
			g.plate.visible=g.meal
			g.cup.visible=g.drinks
			if g.sit==0. and g.path.is_empty():
				if g.trip.heading_back:
					g.erase("trip")
				else:
					Turn.advance(g,PI*.5,delta)
					if cadence.due(g,delta,false):
						actor.pose(0,0.,1.,sin(g.clock*2.2))
						Turn.pose(g,false)
						if g.trip.washing:
							for sign_x in [-1,1]:
								var hand:Vector3=Vector3(.06*sign_x,.94+.018*sin(g.clock*9.*sign_x),.35)/view.ACTOR_SCALE
								actor.grip("_L" if sign_x>0 else "_R",hand,Vector3(.02,.05,.1))
					continue
		if g.sit>0. or (not g.leaving and g.path.is_empty() and not g.table.is_empty()):
			_seat(view,g,delta)
		elif not g.path.is_empty():
			if g.has("phone"):Idle.clear(g)
			var target: Vector3=g.path[0]
			var before: Vector3=actor.position
			var heading:=target-before
			Turn.advance(g,atan2(heading.x,heading.z) if heading.length_squared()>.0001 else actor.rotation.y,delta)
			var next:=before.move_toward(target,SPEED*delta)
			if merge_stops.has(target) and _yield_step(view,g,before,next):
				if cadence.due(g,delta,false):
					actor.pose(0,0.,1.,sin(g.clock*2.2))
					plant_feet(actor)
					Turn.pose(g)
				continue
			actor.position=next
			g.stride+=before.distance_to(actor.position)/(view.wardrobe.STRIDE*view.ACTOR_SCALE)
			if cadence.due(g,delta,true):
				actor.pose(1,g.stride*TAU)
				if flights:plant_feet(actor)
				Turn.pose(g)
				if g.has("host_nod"):
					var gesture_nod:=_nod(g)
					actor.orient("Head",Basis(Vector3.UP,gesture_nod.x)*Basis(Vector3.RIGHT,gesture_nod.y))
			if actor.position.is_equal_approx(target):
				if not g.leaving and (not g.has("trip") or not g.trip.heading_back):g.history.append(target)
				g.path.pop_front()
		elif g.leaving:
			_remove(g)
			guests.erase(id)
		elif g.wait!=Vector3.ZERO and not g.has("follow_goal"):
			_waiting(g,delta)
		elif cadence.due(g,delta,false):
			Idle.clear(g)
			actor.pose(0,0.,1.,sin(g.clock*2.2))
			if flights:plant_feet(actor)
	_place_visitors(view)

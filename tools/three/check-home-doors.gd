extends "check-commute-street.gd"
## Uses the standard studio and townhouse from home-fixtures.mjs.
const Builder=preload("res://scripts/home_builder.gd")
const Draft=Builder.Draft
const Frontage=preload("res://scripts/home_frontage.gd")
const KEYS:=[Vector2i(0,2),Vector2i(1,5),Vector2i(2,7),Vector2i(3,3),Vector2i(2,5)]
const WALLS:=[Vector2(2.5,0),Vector2(10,5.5),Vector2(7.5,8),Vector2(0,3.5),Vector2(5.5,8)]
var bootstrap:={"character":{"id":"host"}}
var api=self
var requested:Dictionary={}

func post_json(path:String,body:Dictionary,_callback:Callable) -> void:
	check(path=="/v1/housing/visits","Only the existing visit call should carry the entrance")
	requested=body

func layout(name:String) -> Dictionary:
	var path:=OS.get_environment("RRO_HOUSING_TEST_ROOT")
	if not path:path="run/housing-test"
	if not path.is_absolute_path():path="res://../../"+path
	return JSON.parse_string(FileAccess.get_file_as_string(path.path_join(name+".json")))

func owned_studio() -> Dictionary:
	var data:=layout("studio")
	var draft:=Draft.new()
	draft.setup(data)
	var price:int=draft.rates.walls["painted-plaster"]+draft.rates.openings.door
	for index in 4:
		var at:Vector2=WALLS[index]
		var stroke:=draft.wall_stroke(at,at,"door","painted-plaster")
		check(not stroke.issue and stroke.exterior_door,"Ground-floor door stroke "+str(index))
		draft.commit("walls",stroke.rows)
		check(draft.costs==price*(index+1) and not draft.access_issue(),"Door cost and access "+str(index))
		var tile:=at-Vector2(Draft.SIDES[index])*.5-Vector2(.5,.5)
		var chair:={"id":"new-test","definitionId":"chair","x":tile.x,"y":tile.y,"rotation":0}
		check(draft.placement_issue(chair).contains("doorway"),"Block furniture at "+str(tile))
	draft.history(false)
	check(draft.costs==price*3,"Undo doorway")
	draft.history(true)
	check(draft.costs==price*4,"Redo doorway")
	check(not draft.wall_stroke(WALLS[4],WALLS[4],"solid","painted-plaster").issue.is_empty(),"Keep front door")
	data.home.layout=draft.plan
	data.snapshot={"width":10,"height":8,"doors":[[2],[5],[7],[3]],"levels":[{"windows":[[3,8,9],[3],[1,2,8],[]]}]}
	draft.setup(data)
	var divider:=draft.wall_stroke(Vector2(4,.5),Vector2(4,7.5),"solid","painted-plaster")
	draft.commit("walls",divider.rows)
	check(draft.access_issue().contains("enclosed"),"Exits cannot connect two sealed rooms")
	draft.setup(layout("townhouse"))
	draft.select_level(1)
	check(draft.wall_stroke(WALLS[0],WALLS[0],"door","painted-plaster").issue.contains("ground floor"),"No upstairs exits")
	draft.state.home.tenure="rent"
	draft.select_level(0)
	check(draft.wall_stroke(WALLS[0],WALLS[0],"door","painted-plaster").issue.contains("Rental"),"Rental walls stay fixed")
	return data

func street_data(shell:Dictionary,facing:int,garage_side:String) -> Dictionary:
	home.residential=true
	home.ownerId="host"
	home.facing=facing
	home.z=170 if facing==-1 else 190
	home.exterior={"garageSide":garage_side,"objects":[{"x":4,"y":0,"definitionId":"planter","rotation":0,"colorId":"cream"}]}
	var data:=fixture(12.)
	data.vehicle=""
	data.frontages={home.id:JSON.parse_string(JSON.stringify(shell))}
	return data

func facing_angle(direction:Vector2) -> float:
	return -Vector2.UP.angle_to(direction)

func check_street(shell:Dictionary,facing:int,drive:String) -> void:
	# Also cover the fresh street load used when leaving before the window
	# preview has finished downloading.
	var data:=street_data(shell,facing,drive)
	data.exit_door={"site":home.id,"key":KEYS[0],"yaw":PI,"pitch":-.23}
	var b:=make(data)
	var doors:=b.house_entrances(home)
	check(doors.size()==5,"All door frames on street")
	var north:Transform2D=doors[KEYS[0]]
	check(b.position_2d.distance_to(north.origin+north.y*.46)<.001 and is_equal_approx(b.pitch,-.23),"Early exit preserves the rear threshold")
	var ratio:=Street.Block.Facade.parcel_scale(shell.width,shell.height)
	var anchor:=Street.point(home)+Vector2(Street.Block.door_offset(home),facing*Street.Block.Facade.FRONT)
	var front:=Vector2(floorf(shell.width*.5)+.5,shell.height)
	for key:Vector2i in doors:
		var frame:Transform2D=doors[key]
		var normal:=Vector2(Draft.SIDES[key.x])*facing
		var tile:Vector2=[Vector2(key.y+.5,0),Vector2(shell.width,key.y+.5),Vector2(key.y+.5,shell.height),Vector2(0,key.y+.5)][key.x]
		var expected:=anchor+(tile-front)*.5*ratio*facing
		check(frame.origin.distance_to(expected)<.001 and frame.y.distance_to(normal)<.001,"Correct mirrored frame for "+str(key))
		b.leave_house(home,key,facing_angle(normal*facing),-.12)
		check(b.walkable(b.position_2d) and b.position_2d.distance_to(expected+normal*.46)<.002,"Clear landing at "+str(key))
		check(Street.forward(b.yaw).distance_to(normal)<.001,"Look direction preserved")
		b.nearest()
		check(not b.nearby,"No prompt behind the player")
		b.yaw=facing_angle(-normal)
		for i in 20:b.walk(Vector2.UP,1./90.)
		check((b.position_2d-frame.origin).dot(normal)>=Street.WALK_RADIUS-.001,"Solid until entry accepted")
		b.nearest()
		check(b.nearby_door==key and b.nearby.get("id")==home.id,"Street reticle selects "+str(key))
		var old:=events.size()
		check(not b.walk_through_door(Vector2.RIGHT),"Strafing cannot admit a player")
		check(b.walk_through_door(Vector2.UP) and events.size()==old+1 and b.entering_door==key,"Walk into the selected door")
		check(not b.walk_through_door(Vector2.UP),"Only one admission per crossing")
		b.frozen=false
		old=events.size()
		press(b,KEY_E)
		check(events.size()==old+1 and b.entering_door==key,"E crosses only the selected door")
		b.frozen=false
		b.update_places([home.merged({"accessible":false},true)])
		check(not b.nearby,"A revoked key removes all entrances")
		b.update_places([home,cafe])
		b.position_2d=expected+normal*3.
		b.nearest()
		check(not b.nearby,"Out of reach")
	b.position_2d=north.origin+north.y*1.6
	b.yaw=facing_angle(-north.y)
	var block:Street.Block=b.batches[Street.Preparation.cell(home)]
	block.solids.append(Rect2(north.origin+north.y*.85-Vector2(.1,.1),Vector2(.2,.2)))
	b.nearest()
	check(not b.nearby,"No access through a solid obstacle")
	block.solids.pop_back()
	b.nearest()
	check(b.nearby_door==KEYS[0],"Restored approach")
	if facing==1 and drive=="right" and shell.width==36:
		var then:=Time.get_ticks_usec()
		for i in 1000:b.nearest()
		print("Street door prompt over 1,000 frames averaged %.2f us"%((Time.get_ticks_usec()-then)*.001))
	b.position_2d+=north.x.normalized()*.61
	b.nearest()
	check(not b.nearby,"No prompt through the adjacent panel")
	b.position_2d=Vector2(425,425)
	b.stream()
	check(not is_instance_valid(block) and not b.house_entrances(home),"Thresholds unload with their block")
	b.free()

func expanded_doors(shell:Dictionary) -> void:
	# The front door of a wide deed belongs near the block centre, even
	# when the original street address is the opposite corner.
	var original:=home.duplicate(true)
	for shape in ["wide","block"]:
		var span:=Vector2i(36,16 if shape=="wide" else 28)
		var plan:=shell.merged({"width":span.x,"height":span.y},true)
		for x in [170,190]:
			for facing:int in [-1,1]:
				for drive in ["left","right"]:
					home.x=x
					home.parcelShape=shape
					var b:=make(street_data(plan,facing,drive))
					var block:Street.Block=b.batches[Street.Preparation.cell(home)]
					var art:Street.Block.Exterior=block.properties[home.id]
					var extra:=Street.Block.Facade.expansion(home)
					check(extra==Vector2(7,0 if shape=="wide" else 14),"Correct contiguous expansion "+shape)
					check(art.sections.size()==(2 if shape=="wide" else 4) and art.boundary.size==Vector2i(28,14+int(extra.y)),"Yard uses the full deed")
					check(art.get_meta("footprint").size==Vector2(span)*.5,"No compression on a large enough deed")
					var frame:=b.room_frame(home,span)
					check(frame.is_equal_approx(art.transform*Street.Block.Facade.plan_frame(art.address,span)),"Street shell and walkable room agree")
					var side:=facing if drive=="right" else -facing
					var expected:=Vector2(180.-side*2.2+facing*.25,home.z-facing*1.5)
					var front:Transform2D=b.house_entrances(home)[Vector2i(2,18)]
					var threshold:=frame*Vector3(9.25,0,span.y*.5)
					check(front.origin.distance_to(expected)<.001 and front.origin.distance_to(Vector2(threshold.x,threshold.z))<.001,"Aligned middle entrance")
					check(is_equal_approx(Street.garage_slot(home).x,180.+side*12.),"Garage follows the outside edge")
					check(art.local_cell(Vector2i(15,1))==Vector2i(-2,1) and art.prop_issue(Vector2i(-2,1)) and not art.prop_issue(Vector2i(5,1)),"Protection follows the relocated entrance")
					check(not art.can_pave(Vector2i(-7,-4)) and not art.can_pave(Vector2i(1,-4)),"The same house protects both front squares")
					b.leave_house(home,Vector2i(2,18),PI,-.1)
					check(b.walkable(b.position_2d) and b.position_2d.distance_to(expected+front.y*.46)<.002,"Clear landing at expanded front door")
					b.yaw=facing_angle(-front.y)
					b.nearest()
					check(b.nearby_door==Vector2i(2,18) and b.walk_through_door(Vector2.UP),"Re-enter through the shifted doorway")
					b.free()
	home=original

func round_trip(data:Dictionary,index:int) -> void:
	var key:Vector2i=KEYS[index]
	var one_visit:=index==3
	home.mine=not one_visit
	home.accessible=true
	home.name="Morgan’s home" if one_visit else "My home"
	if one_visit:
		data=data.duplicate(true)
		data.snapshot.levels[0].merge({"pieces":[["chair",6.5,4.5,0,1,1]],"stripes":[[0,0,10,"oak-plank"]],"walls":[]})
	data=data.duplicate(true)
	data.snapshot=JSON.parse_string(JSON.stringify(data.snapshot))
	var b:=make(street_data(data.snapshot,-1,"left"))
	var frame:Transform2D=b.house_entrances(home)[key]
	b.position_2d=frame.origin+frame.y*.46
	b.yaw=facing_angle(-frame.y)+.07
	b.pitch=-.11
	b.update_camera()
	var pavement_eye:=b.lens.position.y
	var pavement_fov:=b.lens.fov
	var pavement_near:=b.lens.near
	press(b,KEY_E)
	var market:=preload("res://scripts/housing_market.gd").new()
	root.add_child(market)
	market.game=self
	market.status=Label.new()
	market.add_child(market.status)
	market.page=Control.new()
	market.add_child(market.page)
	market.arriving_street=b
	market.enter(false,"host")
	check(requested.get("door",[])==[key.x,key.y],"Send the precise entrance in the authenticated visit")
	market.free()
	var builder:=Builder.new()
	root.add_child(builder)
	builder.setup(self,data,false)
	builder.owner_id="host"
	builder.admission="invite" if one_visit else "owner"
	var view:=builder.view
	check(view.exits.size()==5 and view.exits.get(key)==WALLS[index],"Only perimeter openings lead outside")
	var normal:=Vector2(Draft.SIDES[key.x])
	view.motion.position=WALLS[index]-normal*.5
	var bridge:=Frontage.new()
	builder.add_child(bridge)
	bridge.setup(builder,b)
	check(Street.forward(view.yaw).distance_to(-Street.forward(b.yaw))<.001 and view.pitch==b.pitch,"Keep approach angle indoors")
	check(is_equal_approx(pavement_eye,view.lens.position.y) and is_equal_approx(pavement_fov,view.lens.fov) and is_equal_approx(pavement_near,view.lens.near),"Standing eyes, FOV and clip plane match on both sides")
	check(b.frozen and not b.house_entrances(home),"Remove duplicate shell while inside")
	var prepared:Street.Block=b.batches[Street.Preparation.cell(home)]
	if index==1:
		# A co-builder's committed door removal invalidates the already
		# prepared block while keeping the selected east entrance.
		var changed:=data.duplicate(true)
		changed.snapshot.doors[0]=[]
		for panel in changed.home.layout.walls:
			if panel.edge=="north" and panel.x==2:panel.openingType="solid"
		builder.draft.setup(changed)
		builder.refresh()
		bridge.sync_view()
		check(not is_instance_valid(prepared) and not view.exits.has(KEYS[0]),"Committed edit drops stale doors inside and outside")
		prepared=b.batches[Street.Preparation.cell(home)]
	var facing:=facing_angle(normal)
	view.yaw=facing
	view.eye_camera()
	builder.aim()
	check(view.aiming_at_exit() and view.exit_door==key and builder.action_hint=="Step outside","Inside prompt at "+str(key))
	var crossing:=view.advance(.1,Vector2.UP)
	check(crossing and view.exit_door==key,"Walking through %s at %s heading %f from %s"%[key,view.motion.position,view.yaw,view.exits[key]])
	view.motion.position=Vector2(1.5,.5)
	view.yaw=0.
	view.eye_camera()
	check(not view.advance(.1,Vector2.UP) and not view.aiming_at_exit(),"No walk-out through plaster")
	view.motion.position=WALLS[index]-normal*.5
	view.yaw=facing
	view.eye_camera()
	var transitions:=[]
	builder.closed.connect(func(_state):transitions.append(bridge.depart()))
	builder.click(true)
	check(transitions==[b] and (one_visit or b.batches.get(Street.Preparation.cell(home))==prepared),"Click retains the current block unless privacy changed")
	root.add_child(b)
	check(b.position_2d.distance_to(frame.origin+frame.y*.46)<.001 and Street.forward(b.yaw).distance_to(frame.y)<.001,"Exit stays on the chosen threshold")
	if index==1:check(not b.house_entrances(home).has(KEYS[0]),"A removed door cannot be reused")
	if one_visit:
		b.yaw=facing_angle(-frame.y)
		b.nearest()
		check(not b.nearby and not b.places[0].accessible and b.places[0].ownerId=="" and b.places[0].name=="Private home","Spent invite cannot offer re-entry")
		for record in b.map_blocks[Street.Preparation.cell(home)]:
			if record.id==home.id:
				check(record.snapshot.levels[0].keys()==["windows"] and record.snapshot.doors==data.snapshot.doors,"Public elevations only after the invite")
		check(b.batches[Street.Preparation.cell(home)].interiors.is_empty() and data.snapshot.levels[0].has("pieces"),"No hidden private models or mutation of the saved home")
	b.free()
	await process_frame

func inset_doors() -> void:
	# The yard surrounds this 4 m square. North and west walls are stored
	# on the adjacent yard tiles. A merged south door spans two handles.
	var panels:=[[6,2,1,0,"door"],[10,6,0,1,"door"],[6,10,2,0,"door"],[2,6,0,1,"door"],[5,4,0,1,"door"]]
	var cells:=[Vector2i(6,2),Vector2i(9,6),Vector2i(6,9),Vector2i(2,6),Vector2i(7,9)]
	for side in [-1.,1.]:
		var b:=Street.Block.new()
		var bounds:=Transform2D(Vector2.RIGHT*side*.45,Vector2.DOWN*side*.45,Vector2(20,30))
		for panel in panels:b.inset_entries("shed",bounds,22,panel,[[2,2,8,8]])
		var doors:Dictionary=b.house_doors.shed
		check(doors.size()==5,"Separate merged doors and ignore partitions")
		for i in cells.size():
			var cell:Vector2i=cells[i]
			var face:=i if i<4 else 2
			var normal:=Vector2(Draft.SIDES[face])
			var key:=Vector2i(face,-1-cell.y*22-cell.x)
			var frame:Transform2D=doors[key]
			var center:=bounds*(Vector2(cell)+Vector2(.5,.5)+normal*.5)
			check(frame.origin.is_equal_approx(center) and frame.y.is_equal_approx(normal*side),"Inset door landed on wrong side "+str(key))
		b.free()

func run() -> void:
	if not configure_benchmark():return
	inset_doors()
	var data:=owned_studio()
	home.id=data.home.siteId
	expanded_doors(data.snapshot)
	for facing in [-1,1]:
		for driveway in ["left","right"]:
			check_street(data.snapshot,facing,driveway)
			check_street(data.snapshot.merged({"width":36,"height":28},true),facing,driveway)
	for index in 5:await round_trip(data,index)
	print("Home exterior door checks ",errors)
	quit(0 if errors.is_empty() else 1)

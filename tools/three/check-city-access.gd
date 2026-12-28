extends SceneTree
const District=preload("res://scripts/city_neighborhood.gd")
const Terrain=preload("res://scripts/city_terrain.gd")
const Venue=preload("res://scripts/city_venue.gd")
var city:District
var camera:Camera3D
var errors:Array[String]=[]

# The editor expects a game host. Its city property is a play session,
# while the district under test here is just the neighbourhood geometry.
class BuilderHost:
	var bootstrap:={"character":{"id":"yard-builder"}}

func build_check(state:Dictionary) -> void:
	var b:=preload("res://scripts/home_builder.gd").new()
	root.add_child(b)
	b.from_ground=true
	b.build_at=Vector2(498.,2.)
	b.setup(BuilderHost.new(),state,true)
	await process_frame
	var draft=b.draft
	check(b.view.zoom<.1 and b.view.pan.x>240.,"Editor opened away from builder")
	var area:=Rect2i(928,0,72,4)
	var price:int=288*int(state.construction.floors["pattern-cement"])
	check(draft.preview_bill("floor","pattern-cement",{"area":area})==price,"Incorrect full-deed preview price")
	draft.repaint(area,"pattern-cement")
	check(draft.costs==price,"Wrong cost for workshop")
	draft.repaint(Rect2i(0,997,5,3),"oak-plank")
	check(draft.plan.cells.size()==303,"Missing distant tiles")
	draft.history(false)
	check(draft.plan.cells.size()==288,"Undo changed both buildings")
	draft.history(true)
	check(draft.plan.cells.size()==303,"Redo lost remote building")
	draft.repaint(Rect2i(0,997,4,3),"bare")
	check(draft.plan.cells.size()==291,"Clearing did not remove bare tiles")
	check(draft.cell_at(draft.plan,4,999).surfaceId=="oak-plank","Far edge lookup")
	var change:Dictionary=draft.garage_stroke(Vector2(4.,14.))
	check(not change.issue and change.area.size==Vector2i(8,14),"Garage footprint changed with lot size")
	if not change.issue:draft.set_garage(change)
	var stroke:Dictionary=draft.wall_stroke(Vector2(496.,1000.),Vector2(504.,1000.),"solid","painted-plaster")
	check(not stroke.issue and stroke.rows.all(func(w):return w.openingType=="solid"),"Unrequested front door")
	draft.commit("walls",stroke.rows)
	b.refresh()
	check(not b.access,"Builder blocked the yard")
	check(draft.add_level()=="","Adding stairs on a large property")
	check(draft.plan.get("sparse",false) and not draft.plan.cells,"Every upstairs tile started furnished")
	draft.repaint(Rect2i(draft.stairwell.position,Vector2i(6,4)),"oak-plank")
	b.refresh()
	check(not b.access and draft.payload(true).layout.upperFloors.size()==1,"Incomplete upper storey")
	draft.repaint(Rect2i(0,998,1000,2),"pattern-cement")
	var packed:Dictionary=draft.payload(true).layout
	var upper:Dictionary=packed.upperFloors[0]
	check(upper.has("tileRuns") and not upper.has("cells"),"Large floors must travel as strips")
	var api_type=preload("res://scripts/api_client.gd")
	check(api_type.unpack_home({"homes":[{"layout":packed}]}),"Street could not read saved floor")
	check(upper.cells.size()==draft.plan.cells.size() and upper.cells[-1].x==999 and upper.cells[-1].y==999,"Lost far edge through compact save")
	check(not api_type.unpack_home({"home":{"layout":{"width":1000,"height":1000,"sparse":true,"tileRuns":[[999999,2,"oak-plank"]]}}}),"Read past the lot boundary")
	b.free()
	await process_frame

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,label:String) -> void:
	if not ok:errors.append(label)

func travel(start:Vector2,goal:Vector2) -> bool:
	var p:=start
	var count:=ceili(start.distance_to(goal)/.05)
	for i in range(1,count+1):
		var next:=start.lerp(goal,float(i)/count)
		var q:=city.walk(p,next-p)
		if q.distance_to(next)>.002:return false
		p=q
	return true

func doorstep(lot:Dictionary,level:int,allowed:bool) -> void:
	var block=city.active[lot.id]
	var stair=block.apartments_by_id[lot.id]
	var key:String=lot.id if level==1 else lot.id+"/"+str(level)
	check(city.tours.has(key)==allowed,"Incorrect permission on floor "+str(level))
	var gate:Vector2=stair.point(0.,.85)
	var entry:Vector2=stair.point(0.,-.70)
	city.gallery=block.position.y+level*District.Tour.HEIGHT
	for i in 20:city.tick(gate,.02,camera)
	var walked:=travel(gate,entry)
	check(walked==allowed,"Incorrect physical entry on floor "+str(level))
	if walked:check(travel(entry,gate),"Cannot leave apartment")

func run() -> void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_CITY_ACCESS")))
	city=District.new()
	root.add_child(city)
	camera=Camera3D.new()
	city.add_child(camera)
	city.configure(data.project,data.trip,data.houses,Terrain.new(),Venue.plan(data.trip))
	var lot:Dictionary=data.trip.unit
	for phase in ["locked","key","revoked"]:
		city.sync_homes(data.states[phase])
		city.stream(city.point(lot.sign))
		doorstep(lot,1,phase=="key")
		doorstep(lot,2,true)
		doorstep(lot,3,true)
		await process_frame
	city.sync_homes(data.states.key)
	city.stream(city.point(lot.sign))
	var stair=city.active[lot.id].apartments_by_id[lot.id]
	var landing:Vector2=stair.point(0.,.85)
	var inside:Vector2=stair.point(0.,-.7)
	city.gallery=city.active[lot.id].position.y+District.Tour.HEIGHT
	for i in 20:city.tick(landing,.02,camera)
	check(travel(landing,inside),"Key holder cannot enter")
	check(city.parcels.resume(city,inside)==inside,"Visitor with key lost position")
	city.sync_homes(data.states.revoked,inside)
	city.stream(inside)
	check(travel(inside,landing),"Revoking a key trapped the visitor")
	city.stream(landing)
	doorstep(lot,1,false)
	check(city.parcels.resume(city,inside).distance_to(landing)<.02,"Signed back in behind a locked door")
	city.gallery+=District.Tour.HEIGHT
	check(city.parcels.resume(city,inside)==inside,"Changed a different floor's saved position")
	await process_frame
	await build_check(data.editor)
	var center:=Vector2(data.plot.centerX,data.plot.centerZ)
	for phase in ["empty","garage"]:
		city.sync_homes(data[phase])
		city.stream(center)
		city.stream(city.point(data.buildAt))
		check(city.tours.has(data.plot.id),"A corner of the deed failed to stream")
		var tour=city.tours[data.plot.id]
		if phase=="garage":
			check(tour.bounds.get_center().distance_to(center)<.01,"Builder and garage disagree on the foundation")
			for edge in [tour.bounds.position,tour.bounds.end]:
				check(absf(city.ground.height_at(edge)-data.plot.padCm*.01)<.02,"Saved building overhangs flat land")
		var editor=tour.rooms[0].draft
		check(editor.limit.size==Vector2i(1000,1000),"Wrong deed dimensions")
		check(editor.all_access_issue()=="","False blocked entrance")
		if phase=="garage":
			check(tour.contains(tour.point(Vector2(995.,4.)),tour.base),"Cottage not recognised")
			check(tour.contains(tour.point(Vector2(48.,989.)),tour.base),"Workshop not recognised")
			check(not tour.contains(center,tour.base),"A yard must not start a visit")
			check(tour.rooms[0].covered_tiles.size()==944,"Roof spans unbuilt land")
		var extent:Vector2=Vector2(editor.limit.size)
		for dir:Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			var edge:=extent*.5*(Vector2.ONE+dir)
			var p:Vector2=tour.point(edge+dir*2.)
			var q:Vector2=tour.point(edge-dir*3.)
			city.gallery=city.ground.height_at(p)
			check(travel(p,q) and travel(q,p),"Unbuilt boundary blocked "+phase+" "+str(dir))
		if phase=="garage":
			check(tour.rooms[0].dressing.has_node("GarageDoor"),"Missing saved garage")
			check(travel(tour.point(Vector2(4.,18.)),tour.point(Vector2(4.,7.))),"Open bay blocked")
		await process_frame
	city.free()
	await process_frame
	for error in errors:printerr(error)
	if not errors:print("City door and lot checks passed")
	quit(int(not errors.is_empty()))

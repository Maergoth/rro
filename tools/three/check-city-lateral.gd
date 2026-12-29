extends SceneTree
## Exercise the actual district, facade and furniture solvers. Only the
## level terrain is synthetic, so both sides use identical lot dimensions.
const District=preload("res://scripts/city_neighborhood.gd")
const Survey=preload("res://scripts/city_survey.gd")
const Retirement=preload("res://scripts/worker_retirement.gd")
const Tour=District.Tour

class Pad:
	var h:=5.73
	func water_at(_point:Vector2) -> bool:return false
	func height_at(_point:Vector2) -> float:return h
	func register_block(_block) -> void:pass

var city:District
var label:String
var errors:=PackedStringArray()

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,reason:String) -> void:
	if not ok and errors.size()<24:errors.append(label+" "+reason)

func leg(start:Vector2,goal:Vector2) -> Vector2:
	var p:=start
	var n:=ceili(start.distance_to(goal)/.05)
	for i in range(1,n+1):
		city.tick(p,.02,null)
		var next:=start.lerp(goal,float(i)/n)
		var before:=city.gallery
		var q:=city.walk(p,next-p)
		if q.distance_to(next)>.002:
			check(false,"Blocked at "+str(p)+" walking to "+str(goal))
			return p
		check(absf(before-city.gallery)<.025,"Vertical jump on foot")
		p=q
	return p

func climb(tour:Tour,p:Vector2,inward:Vector2,down:bool,lower:=0) -> Vector2:
	var shaft:=tour.rooms[0].stairs
	var direction:=inward
	var started:=false
	for i in 100:
		var h:=city.gallery
		var q:=p
		if i==30:
			check(city.walk(p,Vector2.ZERO)==p and is_equal_approx(city.gallery,h),"Stairs move while idle")
			q=city.walk(p,-direction*.05)
			check((city.gallery-h)*(1. if down else -1.)>0.,"Stair reversal failed")
		else:
			q=city.walk(p,Vector2(direction.x*.05,0.))
			q=city.walk(q,Vector2(0.,direction.y*.05))
		direction=direction.rotated(-city.turn_delta)
		city.turn_delta=0.
		check(absf(city.gallery-h)<.1 and p.distance_to(q)<.1,"Discontinuous stair motion")
		p=q
		if shaft.walking():started=true
		elif started:break
		elif i>6:break
	check(started and not shaft.walking() and absf(city.gallery-tour.base-(lower+int(not down))*Tour.HEIGHT)<.01,"Wrong stair landing")
	return p

func stairs_and_back(tour:Tour,inner:Vector2,inward:Vector2) -> Vector2:
	var p:=inner
	var steps:=Vector2(tour.rooms[0].draft.steps.get_center())
	p=leg(p,tour.point(steps+Vector2(.5,2.5)))
	p=leg(p,tour.point(steps+Vector2(.5,1.5)))
	p=climb(tour,p,inward,false)
	p=climb(tour,p,inward,true)
	p=leg(p,tour.point(steps+Vector2(.5,2.5)))
	p=leg(p,inner)
	return p

func stair_checkpoint() -> void:
	label="private stair checkpoints"
	var stairs=preload("res://scripts/home_stairs.gd")
	var run=stairs.new()
	var restored=stairs.new()
	var opening:=Rect2i(10,11,2,3)
	var center:=Vector2(opening.get_center())
	for level in [0,1]:
		for down in [false,true]:
			var entry:=center+Vector2(-.44 if down else .37,1.36)
			check(run.start(opening,level+int(down),3,entry,1.,.4),"Invalid take-off")
			for i in range(3,98):
				run.progress=i*.01
				var at:Vector2=run.point()
				var h:float=run.elevation(0,Tour.HEIGHT)/Tour.HEIGHT
				check(restored.resume_flight(opening,3,at,h),"Lost step "+str(i))
				check(restored.lower==level and restored.point().distance_to(at)<.025 and
					absf(restored.elevation(0,Tour.HEIGHT)-h*Tour.HEIGHT)<.002,"Wrong flight "+str(i))
				check(absf(restored.facing-restored.turn())<.001,"Facing jump after reconnect")
				restored.leave()
	check(not restored.resume_flight(opening,3,center,.5),"Reattached at the spindle")
	check(not restored.resume_flight(opening,3,center+Vector2(.5,1.5),1.),"Grabbed a stationary landing")
	check(not restored.resume_flight(opening,1,center,.5),"One-storey stair")

func setup(lot:Dictionary,houses:Dictionary) -> void:
	city=District.new()
	root.add_child(city)
	city.region=lot.region
	city.houses=houses
	city.ground=Pad.new()
	city.ground.h=lot.padCm*.01
	city.add_child(city.sun)
	city.daylight_setup()
	city.parcels.parcels[int(lot.lot)]=lot

func edit_on_stairs(lot:Dictionary,houses:Dictionary) -> void:
	label="occupied terrace"
	setup(lot,houses)
	city.origins[Vector2i(floori(lot.x/160.),floori(lot.z/160.))]=[lot]
	var home:Dictionary=houses.terrace.duplicate(true)
	home.merge({"lot":lot.lot,"siteId":lot.id,"ownerId":"owner","accessible":true,"version":1})
	city.sync_homes([home])
	city.gallery=city.ground.h
	city.parcels.stream(city,Vector2(lot.centerX,lot.centerZ))
	var first:Tour=city.tours[lot.id]
	var shaft:=first.rooms[0].stairs
	var opening:Rect2i=first.rooms[0].draft.steps
	check(shaft.start(opening,0,2,Vector2(opening.get_center())+Vector2(.5,1.4),1.,.5),"No stair start")
	shaft.progress=.51
	shaft.facing=shaft.turn()
	var at:=first.point(shaft.point())
	city.gallery=first.base+shaft.elevation(0,Tour.HEIGHT)
	# The first save is replaced before its room can publish. A fresh
	# version must take over on the same step with the same private shaft.
	for version in [2,3]:
		var edit:=home.duplicate(true)
		edit.version=version
		edit.layout.objects.resize(edit.layout.objects.size()-version+1)
		city.sync_homes([edit],at)
		check(city.parcels.staging.is_empty() and city.tours.get(lot.id)==first,"Kept stale work or dropped the occupied floor")
		for i in 20:
			city.parcels.stream(city,at,false,true)
			if city.parcels.staging:break
			await process_frame
		check(not city.parcels.staging.is_empty(),"Edit never started")
	for i in 400:
		city.parcels.stream(city,at,false,true)
		if city.tours.get(lot.id)!=first:break
		await process_frame
	var ready:Tour=city.tours[lot.id]
	var current:=ready.rooms[0].stairs
	check(ready.resident.version==3 and not city.parcels.refits,"Stale version published")
	check(current.walking() and absf(current.progress-.51)<.001 and ready.point(current.point()).distance_to(at)<.002,"Lost a stair mid-edit")
	city.free()

# Check the actual visible models against the supplied floor records, not
# just the draft. A floor can reuse furniture IDs from the neighbouring flat.
func furnishings(tour:Tour,layout:Dictionary) -> void:
	var levels:Array=[layout]+layout.get("upperFloors",[])
	check(tour.rooms.size()==levels.size(),"Wrong number of furnished floors")
	for i in mini(tour.rooms.size(),levels.size()):
		var view:=tour.rooms[i]
		if i or not tour.open_ground:
			check(view.floor_base()==null,"An upper foundation hides the lamps below")
		if i+1<levels.size() or not tour.open_ground:
			var lid:MeshInstance3D=view.canopy.get_child(0)
			if lid.mesh:
				var cap:AABB=(view.room.global_transform.affine_inverse()*lid.global_transform)*lid.get_aabb()
				check(cap.end.y<Tour.HEIGHT-.038,"Downstairs ceiling cuts through the floor above")
				for lamp in view.overhead:check(lamp.position.y<cap.position.y,"Light trapped above ceiling")
		var objects:Array=levels[i].objects
		check(view.placements.size()==objects.size() and view.furnishings.get_child_count()==objects.size(),"Duplicate or missing furniture")
		for obj:Dictionary in objects:
			if not view.placements.has(obj.id):
				check(false,"Missing "+obj.id)
				continue
			var model:Node3D=view.placements[obj.id].model
			var def:Dictionary=view.draft.catalog[obj.definitionId]
			var size:=Vector2(def.width,def.height)
			if int(obj.rotation)%180:size=Vector2(size.y,size.x)
			var cell:=Vector2(obj.x,obj.y)+size*.5
			var target:=District.world(tour.point(cell),tour.base+i*Tour.HEIGHT)
			check(model.visible and model.global_position.distance_to(target)<.002,obj.id+" left its floor or footprint")
			var bounds:AABB=view.targets[obj.id]
			check(Vector2(bounds.size.x,bounds.size.z).distance_to(size*.5)<.001,obj.id+" picking bounds rotated incorrectly")
			if obj.definitionId!="range":continue
			var pieces:=model.find_children("*","MeshInstance3D",true,false)
			if model is MeshInstance3D:pieces.append(model)
			check(not pieces.is_empty(),"Missing stove geometry")
			var area:=Rect2(Vector2(obj.x,obj.y)*.5,size*.5).grow(.005)
			for mesh:MeshInstance3D in pieces:
				if not mesh.mesh:continue
				var box:AABB=(tour.inverse*mesh.global_transform)*mesh.get_aabb()
				check(area.has_point(Vector2(box.position.x,box.position.z)) and area.has_point(Vector2(box.end.x,box.end.z)),"Stove crosses the kitchen wall")

func tower_floor(lot:Dictionary,model:Dictionary) -> void:
	# Inspect the true transforms before the lobby, balcony and floor bands
	# are combined into a single instance buffer. Godot's headless renderer
	# does not retain individual MultiMesh transforms for readback.
	lot=preload("res://scripts/city_frontage.gd").local_lot(lot).duplicate()
	lot.tower=true
	var place:=city.parcels.make_place(city,lot,model,1,true)
	place.sharedFloors=[1,2]
	place.landing=1
	var block:=District.Block.new()
	var tour:=Tour.new()
	tour.locate(block,place)
	preload("res://scripts/city_tower.gd").build(block,lot,place)
	var room:=AABB(Vector3(.08,-.038,.08),Vector3(4.84,.04,3.84))
	var substrate:=false
	var treads:=0
	var stair:District.Block.Apartment=block.apartments_by_id[lot.id]
	for row in block._boxes:
		var box:AABB=(tour.inverse*row[0])*AABB(-Vector3.ONE*.5,Vector3.ONE)
		if box.has_point(Vector3(2.5,-.2,2.)):substrate=true
		check(not box.intersects(room),"Tower shell cuts through the apartment floor")
		if row[1]==stair.STONE and is_equal_approx(box.size.y,.25):
			treads+=1
			check(box.end.y<=(lot.stories-2)*Tour.HEIGHT+.001,"Stairs lead through the roof")
	check(substrate,"Missing lobby below apartment")
	check(treads==(lot.stories-1)*2*stair.RISERS,"Incomplete switchback stairs")
	block.free()

func shell_cache(first:Tour,other:Tour) -> void:
	var library=first.rooms[0].library
	var cache:Tour.Furnishing.Shells=city.parcels.shell_models
	var path:String=library.base_path+library.index.B005.file
	check(not library.prepared_geometry.is_valid(),"Published room retained the build callback")
	check(cache.templates.has(path),"No cached oak floor after repeated previews")
	if not cache.templates.has(path):return
	var saved:WeakRef=weakref(cache.templates[path])
	var tile:=cache.take(path)
	var copy:=cache.take(path)
	var a:Mesh=tile.find_children("*","MeshInstance3D",true,false)[0].mesh
	var b:Mesh=copy.find_children("*","MeshInstance3D",true,false)[0].mesh
	var original:=b.surface_get_material(0) as StandardMaterial3D
	check(a!=b and a.surface_get_material(0)!=original and original.resource_name.begins_with("Tile_"),"Raw floor or its material shared across floors")
	var texture:=original.albedo_texture
	check(texture and texture==a.surface_get_material(0).albedo_texture,"Duplicated the donor image")
	if texture and texture.get_image():check(texture.has_meta(&"rro_tile_ready"),"Tile requested another readback")
	a.surface_set_material(0,null)
	check(b.surface_get_material(0)==original,"Surface replacement escaped one flat")
	tile.free()
	copy.free()
	var floors:=preload("res://scripts/floor_tiles.gd")
	var first_mesh:Mesh=floors.pieces(first.rooms[0],"B005")[0][0]
	var second_mesh:Mesh=floors.pieces(other.rooms[0],"B005")[0][0]
	check(first_mesh!=second_mesh and first_mesh.surface_get_material(0)!=second_mesh.surface_get_material(0),"Finished rooms share mutable surfaces")
	for i in range(13,13+cache.LIMIT*2):
		if not saved.get_ref():break
		cache.take(library.base_path+library.index["B%03d"%i].file).free()
	check(cache.templates.size()<=cache.LIMIT and not saved.get_ref(),"Cached geometry outlived eviction")

func apartments(site:Dictionary,houses:Dictionary) -> void:
	var lot:=site.duplicate()
	lot.model="studio"
	lot.homePlan="studio"
	lot.stories=4
	label="stacked apartments"
	setup(lot,houses)
	tower_floor(lot,houses.studio)
	city.parcels.build(city,lot,true)
	var first:Tour=city.tours[lot.id]
	for i in range(1,4):
		var unit:Tour=city.tours[lot.id if i==1 else lot.id+"/"+str(i)]
		check(absf(unit.base-first.base-(i-1)*Tour.HEIGHT)<.001,"Two flats overlap")
		furnishings(unit,houses.studio.layout)
	shell_cache(first,city.tours[lot.id+"/2"])
	# A new occupant refits the middle floor. No model from
	# the preview should survive in that flat or change the adjacent flats.
	var home:Dictionary=houses.studio.duplicate(true)
	home.merge({"lot":lot.lot,"siteId":lot.id,"apartmentFloor":2,"accessible":true,"ownerId":"tenant","version":2})
	home.layout.objects.pop_back()
	home.layout.cells[0].surfaceId="slate-tile"
	home.layout.walls[0].wallStyleId="exposed-brick"
	city.sync_homes([home])
	check(city.tours.is_empty(),"Stale preview after occupancy change")
	city.parcels.build(city,lot,true)
	furnishings(city.tours[lot.id],houses.studio.layout)
	furnishings(city.tours[lot.id+"/2"],home.layout)
	furnishings(city.tours[lot.id+"/3"],houses.studio.layout)
	for key in ["B004","B023"]:
		check(city.tours[lot.id+"/2"].rooms[0].library.templates.has(key),"Missing edited finish "+key)
		check(not city.tours[lot.id+"/3"].rooms[0].library.templates.has(key),"Edited finish escaped the flat "+key)
	var retained:WeakRef=weakref(city.parcels.shell_models)
	city.free()
	check(not retained.get_ref(),"District retained unpainted models after release")

func tower_landing(lot:Dictionary,at:Vector2,floor_index:int) -> void:
	var props=city.parcels
	var id:String=lot.id
	for i in 350:
		props.stream(city,at,false,true)
		if props.landings.get(id)==floor_index and not props.staging:break
		await process_frame
	check(props.landings.get(id)==floor_index,"Did not finish staging floor "+str(floor_index))
	check(city.tours.size()<=3,"Furnished the entire tower")
	for n in range(maxi(1,floor_index-1),mini(int(lot.stories),floor_index+2)):
		var key:=id if n==1 else id+"/"+str(n)
		if not city.tours.has(key):
			check(false,"Missing nearby apartment "+key)
			continue
		var unit:Tour=city.tours[key]
		check(absf(unit.base-city.ground.h-n*Tour.HEIGHT-Tour.Facade.FLOOR)<.002,"Wrong landing elevation")
		check(unit.rooms[0].viewport_3d.world_3d==city.get_world_3d(),"A finished flat stayed in its staging world")

# Run the actual Shiro switchback while the next tenant moves furniture.
# One stream per 50 ms of movement, with the player's 120 Hz substeps.
func tower_edit(lot:Dictionary,houses:Dictionary) -> void:
	label=lot.address+" stair edit"
	setup(lot,houses)
	city.origins[Vector2i(floori(lot.x/160.),floori(lot.z/160.))]=[lot]
	var id:String=lot.id
	var second:Dictionary=houses.studio.duplicate(true)
	second.merge({"lot":lot.lot,"siteId":id+"/2","apartmentFloor":2,"ownerId":"neighbor","accessible":true,"version":1})
	var edited:=second.duplicate(true)
	edited.layout.objects.pop_back()
	edited.version=2
	var upstairs:=second.duplicate()
	upstairs.merge({"siteId":id+"/17","apartmentFloor":17,"ownerId":"remote","accessible":false},true)
	city.sync_homes([second])
	city.gallery=city.ground.h+Tour.HEIGHT
	var props=city.parcels
	props.stream(city,Vector2(lot.centerX,lot.centerZ))
	var shell:District.Block=city.active[id]
	var stair:District.Block.Apartment=shell.apartments_by_id[id]
	var first:Tour=city.tours[id]
	var at:=stair.point(0.,.85)
	var offset:=stair.point(-.78,.85)
	var middle:=stair.point(-.78,stair.LAND+stair.RUN*.5)
	var turn:=stair.point(-.78,stair.TURN+.62)
	var across:=stair.point(.78,stair.TURN+.62)
	var finish:=stair.point(.78,.85)
	var path:=[offset,middle,turn,across,turn,middle,offset,at,offset,turn,across,finish,at]
	var changed:=false
	var leased:=false
	var steps:=0
	for target:Vector2 in path:
		while at.distance_to(target)>.002:
			var next:=at.move_toward(target,5.8*.05)
			for i in 6:
				var before:=city.gallery
				at=city.walk(at,(next-at)/(6-i))
				check(absf(city.gallery-before)<.05,"Height jump during an edit")
			if at.distance_to(next)>.002:
				check(false,"Stair blocked after an edit")
				city.free()
				return
			if not changed and at.distance_to(middle)<.001:
				city.sync_homes([edited],at)
				changed=true
			elif changed and not leased and props.staging:
				var stage:District.Block=props.staging.block
				city.sync_homes([edited,upstairs],at)
				check(props.staging.get("block")==stage,"A lease on floor 17 cancelled the first landing")
				leased=true
			props.stream(city,at,false,true)
			if city.active.get(id)!=shell or city.tours.get(id)!=first:
				check(false,"Neighbour update removed the public staircase or an unrelated flat")
				city.free()
				return
			check(shell.apartments_by_id[id]==stair and stair.end_flight==20,"Incomplete public staircase")
			steps+=1
			await process_frame
	check(changed and leased and absf(city.gallery-city.ground.h-2.*Tour.HEIGHT)<.01,"Missed edit or landing")
	await tower_landing(lot,at,2)
	check(city.tours[id+"/2"].resident.version==2,"The edited flat stayed stale")
	check(props.tenants[int(lot.lot)][17]==upstairs,"Offscreen lease lost")
	# A lease on the incoming floor is different. Cancel that preview
	# before it becomes accessible and retain the landing below.
	var next:Tour=city.tours[id+"/3"]
	var fourth:=upstairs.duplicate()
	fourth.merge({"siteId":id+"/4","apartmentFloor":4},true)
	city.gallery=city.ground.h+3.*Tour.HEIGHT
	props.build(city,lot,true,true)
	var incoming:District.Block=props.staging.block
	check(props.staging.layers.has(id+"/4"),"Missing next floor preview")
	city.sync_homes([edited,upstairs,fourth],at)
	check(not props.staging and incoming.is_queued_for_deletion(),"Incoming lease kept a stale preview")
	for i in 350:
		props.stream(city,at,false,true)
		if props.landings.get(id)==3:break
		await process_frame
	check(city.active.get(id)==shell and city.tours.get(id+"/3")==next,"Incoming lease removed the landing")
	check(props.landings.get(id)==3 and props.tower_layers[id].has(id+"/4") and not city.tours.has(id+"/4"),"Locked floor was published as accessible")
	print(lot.address," stair edit and reversal in ",steps," ticks")
	city.free()

func tower_sprint(site:Dictionary,houses:Dictionary) -> void:
	var lot:=site.duplicate()
	lot.merge({"tower":true,"model":"studio","stories":20,"homePlan":"studio"},true)
	label="twenty storey sprint"
	setup(lot,houses)
	tower_floor(lot,houses.studio)
	city.origins[Vector2i(floori(lot.x/160.),floori(lot.z/160.))]=[lot]
	# Restore an upstairs checkpoint from across the district, without
	# pumping even one frame. Then request a tour from the pavement.
	var center:=Vector2(lot.centerX,lot.centerZ)
	city.parcels.stream(city,center+Vector2.RIGHT*1780.,true,true)
	city.gallery=city.ground.h+14.*Tour.HEIGHT
	city.parcels.stream(city,center,false,true)
	var saved:Tour=city.tours.get(lot.id+"/14")
	check(saved!=null and city.tours.size()==3,"Lost saved floor on a long move")
	if saved:
		var point:=saved.bounds.get_center()
		check(saved.contains(point,city.gallery) and city.parcels.resume(city,point)==point,"Lost upstairs room on resume")
	var layout:Dictionary=houses.studio.layout.duplicate(true)
	layout.objects.pop_back()
	city.start_tour({"home":{"parcel":lot,"apartmentFloor":1,"layout":layout},
		"tourSite":houses.studio,"furniture":houses.studio.furniture})
	city.gallery=city.ground.h
	city.parcels.stream(city,Vector2(lot.x-.8,lot.centerZ),false,true)
	check(city.tours.has(lot.id) and city.tours[lot.id].rooms[0].placements.size()==layout.objects.size(),"Tour did not open the requested door immediately")
	var shell:District.Block=city.active[lot.id]
	var stair:District.Block.Apartment=shell.apartments_by_id[lot.id]
	check(stair.first_flight==0 and stair.end_flight==20,"Partial staircase on foot")
	var steps:Array[Vector2]=[]
	for q in [Vector2(0.,.85),Vector2(-.78,.85),Vector2(-.78,stair.TURN+.62),Vector2(.78,stair.TURN+.62),Vector2(.78,.85),Vector2(0.,.85)]:
		var p:=stair.point(q.x,q.y)
		steps.append(Vector2(p.y,-p.x) if lot.lateral else p)
	var at:=steps[0]
	var second:Tour=city.tours[lot.id+"/2"]
	var level:=0
	# Reverse during an in-flight room update, then sprint the full
	# staircase both ways, twice. No waits between consecutive flights.
	var goals:=[2,1,2,19,0,19,0]
	for index in goals.size():
		var goal:int=goals[index]
		var path:=steps.duplicate()
		var descending:bool=goal<level
		if descending:path.reverse()
		while level!=goal:
			for target:Vector2 in path:
				var count:=ceili(at.distance_to(target)/.16)
				for i in count:
					var next:=at.lerp(target,1./(count-i))
					var moved:=city.walk(at,next-at)
					if moved.distance_to(next)>.003:
						check(false,"Blocked stair run at "+str(level))
						city.free()
						return
					at=moved
			level+=-1 if descending else 1
			check(absf(city.gallery-city.ground.h-level*Tour.HEIGHT)<.01,"Skipped landing "+str(level))
			city.parcels.stream(city,at,false,true)
			check(city.active[lot.id]==shell and shell.apartments_by_id[lot.id]==stair,"Stair core replaced mid-step")
		if index<2:continue
		await tower_landing(lot,at,maxi(level,1))
		if goal==2:check(city.tours.get(lot.id+"/2")==second,"Open flat replaced by a neighbouring move")
		check(city.active[lot.id]==shell,"Lost the shared stair core")
	city.parcels.cancel_stage()
	# A lease change must retire both the room and the retained stair core.
	var locked:Dictionary=houses.studio.duplicate()
	locked.merge({"lot":lot.lot,"apartmentFloor":1,"accessible":false})
	city.sync_homes([locked],at)
	check(city.tours.is_empty() and not city.parcels.tower_layers.has(lot.id) and shell.is_queued_for_deletion(),"Stale tower after lease change")
	city.free()

func stacked_home(row:Dictionary,houses:Dictionary) -> void:
	var lot:Dictionary=row.site
	var home:Dictionary=houses.terrace.duplicate(true)
	var extra:Dictionary=home.layout.upperFloors[0].duplicate(true)
	for obj in extra.objects:obj.id+="-third"
	home.layout.upperFloors.append(extra)
	home.snapshot.levels.append(home.snapshot.levels[1].duplicate(true))
	setup(lot,houses)
	label="through landing"
	city.parcels.tenants[int(lot.lot)]={0:home}
	city.parcels.build(city,lot,true)
	var tour:Tour=city.tours[lot.id]
	var middle:=tour.rooms[1]
	check(middle.spiral.mesh.get_aabb().end.y>=Tour.HEIGHT,"Staircase ends a storey early")
	var steps:=Vector2(middle.draft.steps.get_center())
	city.gallery=tour.base
	var at:=tour.point(steps+Vector2(.5,1.5))
	var inward:=Vector2.LEFT*float(lot.facing) if lot.lateral else Vector2.UP*float(lot.facing)
	for lap in 2:
		for down in [false,true]:
			for lower in ([1,0] if down else [0,1]):
				at=leg(at,tour.point(steps+Vector2(-.5 if down else .5,1.5)))
				at=climb(tour,at,inward,down,lower)
	check(middle.landing_views.is_empty(),"Duplicated the city stair mesh")
	# A standalone home uses lightweight neighbours instead. Changing sides
	# on the through landing must keep both of them in place.
	middle._near_landing(steps+Vector2(.5,1.5))
	var up:=middle._landing
	for side in [-1.,1.,-1.,1.]:middle._near_landing(steps+Vector2(side*.5,1.5))
	check(middle._landing==up and middle.landing_views.size()==2,"Through landing flickered on reversal")
	city.free()

func journey(row:Dictionary,houses:Dictionary,custom:bool) -> void:
	var lot:Dictionary=row.site
	label=str([lot.id,lot.lateral,lot.facing,custom])
	setup(lot,houses)
	if custom:city.parcels.tenants[int(lot.lot)]={0:row.custom}
	city.parcels.build(city,lot,true)
	var tour:Tour=city.tours[lot.id]
	furnishings(tour,row.custom.layout if custom else houses.terrace.layout)
	var inward:=Vector2.LEFT*float(lot.facing) if lot.lateral else Vector2.UP*float(lot.facing)
	check(tour.lateral==lot.lateral,"Wrong building basis")
	for sample in (row.customPoints if custom else row.stockPoints):
		var cell:=Vector2(sample.bed.x,sample.bed.y)
		var world:=Vector2(sample.pose.x,sample.pose.z)
		check(tour.point(cell).distance_to(world)<.001 and tour.local(world).distance_to(cell)<.002,"Server and room disagree on wake point")
		check(absf(tour.base+Tour.HEIGHT*sample.bed.floor-sample.pose.y)<.001,"Wrong storey")
	if custom:
		var plot:=Rect2(lot.x,lot.z,lot.width,lot.depth)
		var grid:=(plot.size*2).floor()*.5
		check(tour.bounds.get_center().distance_to(plot.get_center())<.001 and tour.bounds.size.distance_to(grid)<.001,"Rotated build zone leaves the lot")
		var size:=Vector2(tour.room_span)
		for dir:Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			var edge:=size*.5*(Vector2.ONE+dir)
			# Narrow terraces can sit a single tile off one side.
			# Test the crossing in the open yard, away from the wall.
			if dir.x!=0.:edge.y=3.
			var start:=tour.point(edge+dir*1.5)
			var finish:=tour.point(edge-dir*1.5)
			city.gallery=lot.padCm*.01
			leg(start,finish)
			leg(finish,start)
		var cell:=Vector2(row.custom.dx+9.5,row.custom.dy+16.)
		var gate:=tour.point(cell)
		check(gate.distance_to(Survey.home_threshold(lot,Survey.home_walk(lot)))<.35,"Expanded door missed the paved path")
		var start:=gate-inward*1.
		var inner:=gate+inward*.75
		city.gallery=tour.base
		check(tour.contains(inner,tour.base) and not tour.contains(start,tour.base),"Wrong floor patch")
		var wall:=tour.point(cell+Vector2(2.,.67))
		check(city.walk(wall,inward*.15)==wall,"Expanded exterior wall did not block entry")
		var p:=leg(start,inner)
		if p.distance_to(inner)<.002:
			p=stairs_and_back(tour,inner,inward)
			leg(p,start)
	else:
		var entry:=Survey.home_walk(lot)
		city.parcels.sign_at(city,lot,entry)
		var board:Node3D=city.parcels.boards[lot.id]
		check(board.global_position.distance_to(District.world(District.point(lot.sign),lot.padCm*.01))<.002,"For-sale board misses purchase point")
		check(absf(board.global_basis.z.dot(District.world(inward)))>.99,"For-sale board faces the wrong street")
		var threshold:=Survey.home_threshold(lot,entry)
		check(tour.door.distance_to(threshold)<.002,"Paved path misses front door")
		var leaf:=tour.rooms[0].front_leaf
		check(leaf.global_position.distance_to(District.world(tour.door,tour.base))<.002,"Hinge not on sill")
		var outside:=tour.door-inward*.32
		city.gallery=lot.padCm*.01
		check(city.walk(outside,inward*.06)==outside,"Closed door did not block entry")
		var inner:=tour.door+inward*.75
		var p:=leg(entry,inner)
		check(leaf.angle>.8,"Door did not open from sidewalk")
		if p.distance_to(inner)<.002:
			p=stairs_and_back(tour,inner,inward)
			leg(p,entry)
			check(leaf.angle<.01 and absf(city.gallery-lot.padCm*.01)<.002,"Door failed to close or lost street height")
	city.free()

func drive_shell(site:Dictionary,houses:Dictionary,vacant:bool) -> void:
	var lot:=site.duplicate()
	if vacant:lot.model="plot"
	label="driving shell "+lot.model
	setup(lot,houses)
	var props=city.parcels
	var center:=Vector2(lot.centerX,lot.centerZ)
	props.riding=true
	props.sliced=true
	props.last_position=center+Vector2(90.,0.)
	props.build(city,lot,false)
	var direct:District.Block=city.active[lot.id]
	var solids:=direct.solids.duplicate()
	var count:=direct.find_children("*","GeometryInstance3D",true,false).size()
	props.clear(city,lot.id)
	props.build(city,lot,false,true)
	var shell:District.Block=props.staging.block
	props.advance(city,Time.get_ticks_usec()+10000000)
	check(not city.active.has(lot.id) and not shell.visible and not city.buildings.has(shell) and shell.parts,"Street batch uploaded or published during assembly")
	while not shell.upload_ready():await process_frame
	props.advance(city,Time.get_ticks_usec()+10000000)
	check(city.active.get(lot.id)==shell and shell.visible and city.buildings.has(shell),"Missing completed shell")
	check(shell.solids==solids and shell.find_children("*","GeometryInstance3D",true,false).size()==count,"Staged shell lost collision or geometry")
	props.clear(city,lot.id)
	props.build(city,lot,false,true)
	shell=props.staging.block
	props.consider(city,center,lot,{})
	check(shell.is_queued_for_deletion() and city.active.has(lot.id) and city.active[lot.id].solids==solids,"Reached the driving ring without solid geometry")
	city.free()

# The headless renderer discards instance buffers. Decode the actual worker
# result before upload, checking every row against the ordinary geometry.
func check_stream(stream:PackedFloat32Array,rows:Array,foliage:bool) -> void:
	check(stream.size()==rows.size()*16,"Changed number of instances")
	var palette:=[{},{}]
	for i in mini(stream.size()>>4,rows.size()):
		var n:=i*16
		var basis:=Basis(Vector3(stream[n],stream[n+1],stream[n+2]),
			Vector3(stream[n+4],stream[n+5],stream[n+6]),
			Vector3(stream[n+8],stream[n+9],stream[n+10])).transposed()
		var pose:=Transform3D(basis,Vector3(stream[n+3],stream[n+7],stream[n+11]))
		var tone:=Color(stream[n+12],stream[n+13],stream[n+14],stream[n+15])
		check(pose==rows[i][0],"Moved or reordered instance "+str(i))
		check(tone==District.Block.instance_color(rows[i][1],foliage,palette),"Changed tint or surface finish")

# Optional CPU-only comparison, deliberately without timing gates. Alternate
# order and count every foreground poll, excluding work on the pool and the
# wait between frames. Headless Godot cannot measure the driver's GPU upload.
func upload_cost(lot:Dictionary,core:Dictionary,close:bool) -> void:
	var samples:=[[],[]]
	var longest_wait:=0
	var count:=0
	var lights:=[]
	core.sharedFloors=[1,2] if close else []
	core.separateFlats=close
	core.landing=int(close)
	for i in 54:
		var worker:=int(i%4 in [1,2])
		var block:=city.make_block(lot.padCm*.01,lot.id)
		city.parcels.Frontage.approach(block,city.ground,lot,core)
		count=block._boxes.size()
		var elapsed:=0
		var start:=Time.get_ticks_usec()
		if worker:
			check(block.prepare_upload(),"Tower skipped worker")
			elapsed+=Time.get_ticks_usec()-start
			var ticks:=0
			while true:
				await process_frame
				ticks+=1
				start=Time.get_ticks_usec()
				if block.upload_ready():break
				elapsed+=Time.get_ticks_usec()-start
			longest_wait=maxi(longest_wait,ticks)
		block._bake(block)
		elapsed+=Time.get_ticks_usec()-start
		if i>=6:samples[worker].append(elapsed)
		var sources:=District.Block.Radiance.take_reflectors(block)
		if i==0:lights=sources
		else:check(lights==sources,"Lighting changed between synchronous and staged tower")
		city.buildings.erase(block)
		block.free()
		await process_frame
	for times in samples:times.sort()
	print(lot.address," ",("walking" if close else "driving")," ",count," instances, ",lights.size(),
		" reflectors. Main thread us p50/p95 (24 each) direct ",samples[0][12],"/",samples[0][22],
		" staged ",samples[1][12],"/",samples[1][22]," longest wait ",longest_wait," ticks")

func tower_upload(lot:Dictionary,houses:Dictionary) -> void:
	label=lot.address
	setup(lot,houses)
	city.paint.set_shader_parameter("district_sun",true)
	var props=city.parcels
	props.riding=true
	props.sliced=true
	var center:=Vector2(lot.centerX,lot.centerZ)
	props.last_position=center+Vector2.RIGHT*90.
	var core:Dictionary=props.make_place(city,lot,houses.studio,1,false)
	core.merge({"landing":0,"sharedFloors":[],"separateFlats":false})
	var direct:=city.make_block(lot.padCm*.01,lot.id)
	props.Frontage.approach(direct,city.ground,lot,core)
	var boxes:=direct._boxes.duplicate()
	var solids:=direct.solids.duplicate()
	direct._bake(direct)
	var lights:=District.Block.Radiance.take_reflectors(direct)
	city.buildings.erase(direct)
	direct.free()
	props.build(city,lot,false,true)
	var shell:District.Block=props.staging.block
	props.advance(city,Time.get_ticks_usec()+10000000)
	check(shell._upload!=null and shell._boxes.is_empty() and not shell.visible and not city.active.has(lot.id),"Tower published before worker finished")
	while not shell.upload_ready():await process_frame
	if shell._upload:check_stream(shell._upload.streams[0],boxes,false)
	props.advance(city,Time.get_ticks_usec()+10000000)
	check(shell._upload==null and city.active.get(lot.id)==shell and shell.solids==solids,"Tower publication lost collision")
	check(lights and lights==District.Block.Radiance.take_reflectors(shell),"Shifted indirect light")
	# Cancel a second submission while the worker owns the buffers. The
	# near ring still needs immediate collision on a jump to the address.
	props.clear(city,lot.id)
	props.build(city,lot,false,true)
	shell=props.staging.block
	props.advance(city,Time.get_ticks_usec()+10000000)
	check(shell._upload!=null,"Interrupted shell was not submitted")
	var cancelled:=shell._upload.task
	props.consider(city,center,lot,{})
	check(shell.is_queued_for_deletion() and city.active[lot.id].solids==solids,"Lost the immediate collision handoff")
	check(shell._upload==null and Retirement.tasks.has(cancelled),"Cancelled job still owned by the discarded shell")
	await process_frame
	# Exercise both groups, including a non-axis-aligned transform.
	var mixed:=city.make_block(0.,lot.id)
	mixed._boxes=boxes
	mixed.Grove.tree(mixed,1.,2.,1.1,city.region)
	var crowns:=mixed._foliage.duplicate()
	check(mixed.prepare_upload(),"Mixed batch skipped the worker")
	while not mixed.upload_ready():await process_frame
	if mixed._upload:check_stream(mixed._upload.streams[1],crowns,true)
	mixed._bake(mixed)
	check(crowns and not props.staging and city.active[lot.id].solids==solids,"Cancelled job replaced active tower")
	print(lot.address," staged ",boxes.size()," structural instances, ",lights.size()," reflectors, ",crowns.size()," crowns and interrupted handoff")
	if OS.get_environment("RRO_TRACE_UPLOAD")=="1":
		for close in [true,false]:await upload_cost(lot,core,close)
	# A rapid trip can discard several jobs in one frame. The common
	# retirement queue is capped. District teardown owns the final cancel.
	props.clear(city,lot.id)
	for i in 12:
		props.build(city,lot,false,true)
		props.advance(city,Time.get_ticks_usec()+10000000)
		if i<11:props.cancel_stage()
		check(Retirement.tasks.size()<=8,"Unbounded cancelled jobs")
	city.free()
	for step in 80:
		if not Retirement.tasks:break
		await process_frame
	check(not Retirement.tasks,"Worker jobs survived district teardown")

func run() -> void:
	stair_checkpoint()
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_LATERAL")))
	await tower_upload(data.tower,data.houses)
	await process_frame
	for vacant in [false,true]:
		await drive_shell(data.cases[1].site,data.houses,vacant)
		await process_frame
	apartments(data.cases[1].site,data.houses)
	await process_frame
	await edit_on_stairs(data.cases[1].site,data.houses)
	await process_frame
	await tower_edit(data.tower,data.houses)
	await process_frame
	await tower_sprint(data.cases[1].site,data.houses)
	await process_frame
	stacked_home(data.cases[1],data.houses)
	await process_frame
	for row in data.cases:
		for custom in [false,true]:
			journey(row,data.houses,custom)
			await process_frame
	for reason in errors:printerr(reason)
	if not errors:print("Lateral walk passed, 4 street orientations, short setbacks, doors, reversible stairs, whole-deed foundations, stove bounds, apartment resync and twenty-storey sprints")
	quit(int(not errors.is_empty()))

extends SceneTree
## Headless. Exchange the same addresses between the shell and skyline,
## then check the leftover ground against diagonal roads, a path and water.
const City=preload("res://scripts/city_neighborhood.gd")
const Terrain=preload("res://scripts/city_terrain.gd")
const Infill=preload("res://scripts/city_infill.gd")
const Skyline=preload("res://scripts/city_skyline.gd")
const Frontage=preload("res://scripts/city_frontage.gd")
const CUBE:=AABB(-Vector3.ONE*.5,Vector3.ONE)
const Lamps=preload("res://scripts/city_lanterns.gd")
const BlockArt=preload("res://scripts/city_block_interiors.gd")

class MeasuredPage extends Skyline.Page:
	var writes:=0
	var scans:=0

	func show_at(mesh:MultiMesh,source:int,target:int) -> void:
		writes+=1
		super.show_at(mesh,source,target)

	func sync(active:Dictionary) -> void:
		scans+=1
		super.sync(active)

func roofs(city:City) -> void:
	# The first two fixtures are 6 Takada Station Avenue and 18 Haruno
	# Crossing Way. Exercise both street axes, both signs and all crowns.
	var lots:=[]
	var ids:=[26402,6079]
	var designs:={}
	var skyline:=Skyline.new()
	assert(preload("res://scripts/district_horizon.gdshader").get_shader_uniform_list().size()>=7)
	var at:=Vector2(353.55,7820.83)
	var key:=Vector2i((at/Skyline.PAGE).floor())
	for i in 64:
		var lateral:=i%2==0
		var facing:=-1 if i%4<2 else 1
		var id:="jp-kanto/home/%d/0"%(ids[i] if i<2 else i)
		var x:=342.82 if lateral else 361.31
		var z:=7791.94 if lateral else 7845.99
		var width:=15. if lateral else 12.
		var depth:=12.25 if lateral else 15.
		var cx:=x+((4.5 if facing<0 else width-4.5) if lateral else width*.5)
		var cz:=z+((4.5 if facing<0 else depth-4.5) if not lateral else depth*.5)
		var lot:={"id":id,"region":"jp-kanto","x":x,"z":z,"width":width,"depth":depth,
			"centerX":cx,"centerZ":cz,"facing":facing,"lateral":lateral,"address":id,
			"padCm":510 if lateral else 502,"stories":(5 if lateral else 19) if i<2 else 4+i%17}
		lots.append(lot)
		skyline.index(lot)
		designs[Skyline.Roof.design(id)%4]=true
	assert(designs.size()==4)
	var page:=MeasuredPage.new(lots,skyline.shell,skyline.material)
	assert(page.roofs.size()==lots.size() and page.batch.multimesh.instance_count==2*lots.size())
	for i in lots.size():
		var lot:=Frontage.local_lot(lots[i])
		var flags:=roundi(fposmod(page.colors[i].a,1.)*64.)
		assert(floori(page.colors[i].a)==lot.stories and ((flags&31)>>2)-1==Frontage.Tower.Street.design(lot.id))
		assert(bool(flags&2)==lots[i].lateral and bool(flags&1)==(lot.facing<0))
		var block:=City.Block.new()
		if lots[i].lateral:block.basis=Basis(Vector3.FORWARD,Vector3.UP,Vector3.RIGHT)
		block.position.y=lot.padCm*.01
		var place:={"kind":"scenery","residential":true,"id":lot.id,"x":lot.centerX,"z":lot.centerZ,
			"facing":lot.facing,"apartmentStories":lot.stories,"sharedFloors":[],"landing":0}
		Frontage.Tower.build(block,lot,place)
		var offset:=1.05 if flags&32 else -.55
		assert(is_equal_approx(offset,block.door_offset(place)*lot.facing))
		var cap:=page.roofs[i]*CUBE
		var plot:=Rect2(lots[i].x,lots[i].z,lots[i].width,lots[i].depth).grow(.002)
		var deck:float=block.position.y+Frontage.Tower.Facade.FLOOR+lot.stories*Frontage.Tower.H
		var found:=false
		for row:Array in block._boxes:
			var box:AABB=(block.transform*row[0])*CUBE
			assert(box.end.y<=cap.end.y+.002)
			if box.position.y>deck:
				assert(plot.encloses(Rect2(City.flat(box.position),City.flat(box.size))))
			if absf(box.end.y-cap.end.y)>.002:continue
			assert(City.flat(box.get_center()).distance_to(City.flat(cap.get_center()))<.003)
			assert(absf(box.size.x-cap.size.x)<.003 and absf(box.size.z-cap.size.z)<.003)
			found=true
		assert(found and page.batch.custom_aabb.encloses(cap))
		block.free()
	skyline.focus=at
	skyline.live[key]=page
	city.add_child(page.batch)
	skyline.stream(city,at,true,city.parcels.shell_revision)
	assert(page.shown==lots.size())
	for i in 12:skyline.stream(city,at,true,city.parcels.shell_revision)
	assert(page.scans==1)
	page.writes=0
	var id:String=lots[0].id
	var shell:=city.make_block(0.,id)
	city.parcels.publish_shell(city,id,shell)
	skyline.stream(city,at,true,city.parcels.shell_revision)
	assert(page.writes==1 and page.batch.multimesh.visible_instance_count==126)
	city.parcels.clear(city,id)
	skyline.stream(city,at,true,city.parcels.shell_revision)
	assert(page.writes==2 and page.batch.multimesh.visible_instance_count==128)
	# A stationary player can still have pages pending after a turn.
	for direction:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT]:
		var neighbour:Dictionary=lots[0].duplicate()
		neighbour.centerX+=direction.x*Skyline.PAGE
		skyline.index(neighbour)
		skyline.pending.append(key+direction)
	for expected in [1,0]:
		skyline.stream(city,at,true,city.parcels.shell_revision)
		assert(skyline.pending.size()==expected)
	# A large jump used to load all pages in one call, even when sliced.
	skyline.stream(city,at+Vector2(2000,0),true,city.parcels.shell_revision)
	assert(skyline.live.is_empty())
	for expected in [1,2,3]:
		skyline.stream(city,at,true,city.parcels.shell_revision)
		assert(skyline.live.size()==expected)
	for mask in [1,3,5,7,2,4,8,9,0]:
		var active:={}
		for i in lots.size():
			if i&mask:active[lots[i].id]=true
		page.sync(active)
		var seen:={}
		for i in lots.size():
			var index:=page.order[i]
			assert(not seen.has(index) and active.has(page.ids[index])==(i>=page.shown))
			seen[index]=true
	print("64 Tokyo roof envelopes matched. One page scan in 13 stable frames, one slot per handoff.")

func regional_shell(site:Dictionary,seed_id:int) -> void:
	var lot:=Frontage.local_lot(site)
	var block:=City.Block.new()
	var place:={"kind":"scenery","residential":true,"id":lot.id,"x":lot.centerX,"z":lot.centerZ,
		"facing":lot.facing,"apartmentStories":lot.stories,"sharedFloors":[],"landing":0}
	Frontage.Tower.build(block,lot,place)
	var stair=block.apartments_by_id[lot.id]
	var windows:=0
	for row:Array in block._boxes:
		if row[1] not in [Frontage.Tower.BAY,Frontage.Tower.BAY_WARM]:continue
		assert(row[1].ends_with("e6"))
		var point:Vector3=row[0].origin
		var local:Vector2=stair.local(City.flat(point))
		var floor_id:=floori(point.y/Frontage.Tower.H)
		var side:=signi(roundi(local.x*10.))
		var warm:=posmod(seed_id+floor_id*13+side,7)<3
		if local.y>=Frontage.Tower.FACE:
			warm=posmod(seed_id+floor_id*7+side,5)==0
		assert((row[1]==Frontage.Tower.BAY_WARM)==warm)
		windows+=1
	assert(windows==8*lot.stories-1)
	block.free()

func regional_walls(city:City) -> void:
	# Check the custom data prepared for upload, including the fractional
	# flags. Keep one body instance per tower on non-Japanese pages.
	var names:={"us-mid-atlantic":5,"ca-great-lakes":5,"gb-london":6,"fr-idf":6,"mx-central":7}
	var count:=0
	var signature:=0
	for region:String in names:
		var lots:=[]
		for i in 24:
			lots.append({"region":region,"id":region+"/home/%d/0"%(173+i*7919),
				"centerX":50.+i*18.,"centerZ":80.+i,"x":43.+i*18.,"z":72.+i,
				"width":14.,"depth":16.,"address":region,
				"padCm":0.,"facing":-1 if i%2 else 1,"lateral":bool(i&2),"stories":i%17+4})
		var page:=Skyline.Page.new(lots,city.skyline.shell,city.skyline.material)
		assert(page.stride==1 and page.batch.multimesh.instance_count==lots.size())
		var rails:={}
		for i in lots.size():
			var lot:Dictionary=lots[i]
			var color:Color=page.colors[i]
			var seed_id:=posmod(hash(lot.id),100001)
			var code:=roundi(fposmod(color.a,1.)*8192.)
			var flags:=code>>7
			var room_seed:=code&127
			assert(floori(color.a)==lot.stories and ((flags&31)>>2)==names[region])
			assert(room_seed==seed_id%105)
			assert(bool(flags&1)==(lot.facing<0) and bool(flags&2)==lot.lateral)
			var local_x:float=-lot.centerZ if lot.lateral else lot.centerX
			assert(bool(flags&32)==((fposmod(local_x,40.)<20.)==(lot.facing>0)))
			var wall:String=Frontage.Tower.KEY[posmod(hash(lot.id),4)][0]
			if region=="gb-london":wall="ad6951"
			elif region=="fr-idf":wall="d9c7a4"
			elif region=="mx-central":wall=Frontage.Tower.MEXICO[seed_id%4]
			assert(color.to_html(false)==wall)
			if i<4 or lot.stories==20:regional_shell(lot,room_seed)
			rails[room_seed%3==1]=true
			signature=posmod(signature*257+code*31+color.to_rgba32(),2147483647)
			count+=1
		assert(rails.size()==2)
		page.batch.free()
	print(count," regional tower walls, stair orientations and balcony variants matched. Signature ",signature)

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	run.call_deferred()

func interior_pages(city:City,at:Vector2,plots:Array[Rect2]) -> void:
	city.ground.elevation.resize(Terrain.STRIDE*(Terrain.CELLS.y+1))
	city.region="jp-kanto"
	var pages=city.blocks
	var key:=Vector2i.ZERO
	var reference:=city.make_block(0.,"service/"+str(key))
	for plot in plots:pages.build(city,reference,plot)
	var count:=reference._boxes.size()
	assert(count>=256)
	city.buildings.erase(reference)
	reference.free()
	# Exercise cancellation, ordinary non-blocking polling and a request
	# for an immediate scene between submission and publication.
	for action in ["jump","poll","flush"]:
		pages.focus=at
		pages.pending.assign([key])
		for i in 120:
			pages.stream(city,at,true)
			if pages.stage.has("packing"):break
		assert(pages.stage.has("packing"))
		var staged:City.Block=pages.stage.block
		assert(staged not in city.buildings and not pages.live.has(key))
		assert(staged._upload and not pages.roofs and not staged.get_child_count())
		if action=="jump":
			pages.stream(city,at+Vector2(1700,0),true)
			assert(staged.is_queued_for_deletion() and not staged._upload)
			assert(not pages.live.has(key) and staged not in city.buildings)
		else:
			for i in 60:
				pages.stream(city,at,action=="poll")
				if pages.live.has(key):break
				assert(action=="poll")
				await process_frame
			assert(pages.live.get(key)==staged and staged in city.buildings)
			assert(pages.roofs==plots.size() and staged.solids==plots)
			assert(not staged._upload and staged.get_child_count()==1)
			assert(staged.get_child(0).multimesh.instance_count==count)
			pages.stream(city,at+Vector2(1700,0),false)
			assert(not pages.live.has(key) and not pages.roofs and staged not in city.buildings)
		await process_frame
		pages.live.clear()
	# A jump straight to the block must still make all local walls solid.
	pages.stream(city,at,true)
	assert(pages.guards.has(key) and pages.guards[key].block.solids==plots)
	var guard=pages.guards[key].block
	assert(guard in city.buildings and not guard.get_child_count())
	assert(not pages.live.has(key))
	pages.stream(city,at+Vector2(1700,0),true)
	assert(not pages.guards.has(key) and guard not in city.buildings)
	pages.stream(city,at,true)
	for i in 120:
		pages.stream(city,at,true)
		if pages.live.has(key):break
		await process_frame
	assert(pages.live[key].solids==plots and not pages.guards.has(key))
	assert(pages.live[key] in city.buildings)
	print("Infill ",count," instances, cancellation, polling, immediate collision and progressive upload passed.")

func street_furniture(city:City) -> void:
	var survey:=Terrain.Survey.new()
	survey.setup({"nodes":[[40,20],[40,230],[190,230],[190,20]],"edges":[[0,1,1,0],[1,2,1,0],[2,3,1,1]],
		"water":[]},{"waterBeyondM":640.,"outlets":[]})
	var bounds:=Rect2(Vector2.ZERO,Vector2(240,240))
	assert(Lamps.layout(survey,bounds).is_empty())
	survey.cover.fill(Color.WHITE)
	var border:=Vector2(40.+Lamps.OFFSET,96.1)
	assert(Lamps.clear(survey,border,0))
	survey.pave(Vector2(44.,93.7),Vector2(52.,93.7),-4.)
	assert(not Lamps.clear(survey,border,0))
	var before:=Lamps.layout(survey,bounds)
	assert(before.size()>12)
	var p:=Vector2(before[0].x,before[0].y)
	survey.pave(p+Vector2(20.,0.),p-Vector2(20.,0.),-5.6)
	var after:=Lamps.layout(survey,bounds)
	assert(after.size()<before.size() and not before[0] in after)
	var split:=Lamps.layout(survey,Rect2(0,0,240,160))+Lamps.layout(survey,Rect2(0,160,240,80))
	assert(split.size()==after.size())
	var block:=city.make_block(0.,"post-check")
	for row:Vector4 in after:
		assert(split.count(row)==1)
		var post:=Vector2(row.x,row.y)
		var hit:=survey.nearest_road(post)
		assert(hit.edge!=2 and absf(hit.distance-Lamps.OFFSET)<.002)
		var mark:Vector4=survey.markings[hit.edge]
		var along:float=survey.nodes[survey.edges[hit.edge][0]].distance_to(hit.pos)
		assert(minf(absf(along-mark.z),absf(along-mark.w))>=2.54)
		Lamps.build(block,row,0.,true)
		assert(block.solids.back().has_point(post))
		assert(absf(survey.nearest_road(block.lamp_points.back()).distance-(Lamps.OFFSET-1.46))<.002)
		assert(hit.distance-Lamps.FOOT*.71>Terrain.Survey.BAY_OFFSET+1.32 and hit.distance+Lamps.FOOT*.71<7.85-.3)
	assert(block._boxes.size()==10*after.size())
	var trees:Array[Vector4]=[]
	var halves:Array[Vector4]=[]
	assert(Lamps.layout(survey,bounds,trees,true)==after)
	Lamps.layout(survey,Rect2(0,0,240,160),halves,true)
	Lamps.layout(survey,Rect2(0,160,240,80),halves,true)
	assert(trees.size()>10 and trees.size()==halves.size())
	var grove:=city.make_block(0.,"street-trees")
	for tree:Vector4 in trees:
		assert(halves.count(tree)==1)
		var base:=Vector2(tree.x,tree.y)
		var line:=survey.nearest_road(base)
		assert(line.edge!=2 and absf(line.distance-Lamps.TREE_OFFSET)<.003)
		assert(Lamps.clear(survey,base,line.edge))
		assert(line.distance-.445>Terrain.Survey.BAY_OFFSET+1.32 and line.distance+.16<7.85-.3)
		var bars:Vector4=survey.markings[line.edge]
		var station:float=survey.nodes[survey.edges[line.edge][0]].distance_to(line.pos)
		assert(minf(absf(station-bars.z),absf(station-bars.w))>=2.99)
		for lamp in after:assert(base.distance_to(Vector2(lamp.x,lamp.y))>5.)
		Lamps.ginkgo(grove,tree,.45)
		assert(grove.solids.back().has_point(base))
		assert(grove.branches[-8][0].origin.y>1.5)
		assert(grove._foliage.back()[0].origin.y>4.)
	assert(grove.branches.size()==trees.size()*8 and grove._foliage.size()==trees.size()*7)
	grove._bake(grove)
	print(trees.size()," avenue trees keep driveways, kerb strips, crossings and lamps clear")
	block._bake(block)
	assert(block.get_child_count()==1)
	var lighting:Terrain.CityLight=city.ground.lighting
	city.ground.register_block(block)
	lighting.update(p,true)
	assert(lighting.batch and lighting.batch.cookie)
	# Headless texture updates have no GPU readback. Inspect the worker's
	# actual upload before the main thread releases it.
	var first:=lighting.batch
	for i in 60:
		if not lighting.batch:break
		await process_frame
		lighting.update(p,true)
	assert(not lighting.batch and lighting.painted==first.revision)
	var probe:=Vector2i(((block.lamp_points.front()-p.floor()+Vector2.ONE*Lamps.HALF)/Lamps.PITCH).floor())
	assert(first.pools.get_pixelv(probe).a>.96)
	# Retiring a service page clears its light even in a stationary camera.
	city.buildings.erase(block)
	block.free()
	lighting.light.field.last_upload=0
	lighting.update(p,true)
	var second:=lighting.batch
	for i in 60:
		if not lighting.batch:break
		await process_frame
		lighting.update(p,true)
	assert(not lighting.batch and lighting.posts.is_empty() and second.pools.get_pixelv(probe).a<.01)
	for size:Vector2 in [Vector2(8.,8.),Vector2(28.,35.)]:
		for key in 16:
			var building:=City.Block.new()
			var rect:=Rect2(Vector2.ZERO,size)
			BlockArt.roof_plant(building,rect,10.,"8f7766",key)
			assert(building._boxes.size()<=19)
			for row in building._boxes:
				var box:AABB=row[0]*CUBE
				assert(box.position.y>=10. and box.end.y<=13.6)
				assert(rect.grow(-.3).encloses(Rect2(City.flat(box.position),City.flat(box.size))))
			building.free()
	print(after.size()," surveyed lamps, clear approaches, light retirement and 32 roof plans passed.")

func houses(city:City) -> void:
	var horizon:=Skyline.new(true)
	var skin:=city.houses
	var cottage:={"snapshot":{"width":16,"height":14,"levels":[{}]}}
	city.houses={"studio":cottage,"cottage":cottage}
	for i in 4:
		var lot:={"id":"home-"+str(i),"address":str(i)+" Aoyagi Walk Drive","lot":i,
			"x":0.,"z":0.,"width":16.,"depth":16.,"centerX":38.+20.*i,"centerZ":56.,
			"facing":1 if i%2 else -1,"lateral":i>1,"padCm":528,"stories":1,
			"model":"house","homePlan":"cottage","region":"jp-kanto"}
		horizon.index(lot)
	var at:=Vector2(280,50)
	horizon.stream(city,at,true,0)
	var page:Skyline.Page=horizon.live[Vector2i.ZERO]
	assert(page.shown==4 and page.batch.multimesh.visible_instance_count==8)
	# Keep the original 509 m CPU page budget while retaining roofs
	# past 400 m. The last 64 m movement and footprint still fit.
	var limit:float=horizon.material.get_shader_parameter("roof_range")
	assert(limit>400. and limit<Terrain.PITCH*Terrain.RADIUS)
	assert(horizon.reach<=509. and limit+Skyline.STEP+10.<=horizon.reach)
	horizon.stream(city,Vector2(-430,56),true,0)
	horizon.stream(city,Vector2(-368,56),true,0)
	assert(horizon.live[Vector2i.ZERO]==page and page.shown==4)
	assert(page.poses[0].origin.x+368.<limit)
	horizon.stream(city,at,true,0)
	for i in 4:
		var wall:=page.poses[i]*CUBE
		var top:=page.roofs[i]*CUBE
		assert(absf(wall.position.y-5.28)<.001 and wall.intersects(top))
		assert(wall.size.is_equal_approx(Vector3(7.,wall.size.y,8.) if i>1 else Vector3(8.,wall.size.y,7.)))
		assert(page.colors[i].a==65. and page.covers[i].a>=96. and page.covers[i].a<=100.)
	city.active["home-2"]=true
	horizon.stream(city,at,true,1)
	assert(page.shown==3 and page.batch.multimesh.visible_instance_count==6)
	for i in page.shown:assert(page.ids[page.order[i]]!="home-2")
	city.active.erase("home-2")
	horizon.stream(city,at,true,2)
	assert(page.shown==4)
	city.parcels.tenants[2]={0:{"foundation":{}}}
	horizon.invalidate(horizon.cells[Vector2i.ZERO][2])
	horizon.stream(city,at,true,2)
	page=horizon.live[Vector2i.ZERO]
	assert(page.shown==3 and not page.ids.has("home-2"))
	city.parcels.tenants.clear()
	city.houses=skin
	horizon.stream(city,at+Vector2(1400.,0.),true,2)
	assert(not horizon.live)
	print("Low-rise walls, rotated roof envelopes, detailed swap and removal after a rebuild passed.")

func run() -> void:
	var city:=City.new()
	root.add_child(city)
	city.daylight_setup()
	var ground:=Terrain.new()
	city.ground=ground
	city.add_child(ground)
	ground.ground=city.paint.duplicate()
	ground.install_sun(city.paint,city.daylight,city.sun)
	await street_furniture(city)
	var survey:=Terrain.Survey.new()
	ground.survey=survey
	survey.setup({"nodes":[[0,30],[160,125]],"edges":[[0,1,1,0,0]],
		"water":[[[[0,90],[35,105],[19,160],[0,160]]]]},{"waterBeyondM":640.,"outlets":[]})
	survey.pave(Vector2(115,100),Vector2(135,5),-4.)
	roofs(city)
	regional_walls(city)
	houses(city)
	var skyline=city.skyline
	var at:=Vector2(80,80)
	for i in 4:
		var x:=50.+i*18.
		ground.add_pad(Rect2(x-7.,45.,14.,16.),0.)
		skyline.index({"id":str(i),"centerX":x,"centerZ":50.,"width":14.,"depth":16.,
			"padCm":0.,"facing":-1,"lateral":i==3,"stories":5+i*5})
	city.active={"0":true,"1":true}
	skyline.stream(city,at,true)
	var page=skyline.live[Vector2i.ZERO]
	assert(page.batch.multimesh.visible_instance_count==2 and page.ids[page.order[0]]=="2")
	assert(floori(page.colors[page.order[1]].a)==20)
	assert(is_equal_approx(page.poses[3].basis.z.z,16.-.32))
	city.active={"2":true,"3":true}
	skyline.stream(city,at,true)
	assert(page.batch.multimesh.visible_instance_count==2 and page.ids[page.order[0]]=="0")
	skyline.stream(city,Vector2(1800,500),true)
	assert(skyline.live.is_empty())
	city.active.clear()
	skyline.stream(city,at,true)
	assert(skyline.live[Vector2i.ZERO].batch.multimesh.visible_instance_count==4)
	var blocks:=Infill.footprints(city,Vector2i.ZERO)
	assert(not blocks.is_empty())
	city.infill_cache.clear()
	assert(blocks==Infill.footprints(city,Vector2i.ZERO))
	assert(Infill.footprints(city,Vector2i(5,5)).is_empty())
	for b:Rect2 in blocks:
		assert(Infill.covered(b.get_center(),city))
		assert(b.size.x>=8. and b.size.x<=28. and b.size.y>=8. and b.size.y<=35.)
		for pad in ground.pads[Vector2i.ZERO]:assert(not b.intersects(pad.box))
		for other in blocks:
			if other!=b:assert(not b.grow(.9).intersects(other))
		for i in int(b.size.x)+1:
			for j in int(b.size.y)+1:
				var p:=b.position+Vector2(i,j)
				assert(not survey.inside_road(p,10.) and not survey.water_at(p))
				assert(p.distance_to(Geometry2D.get_closest_point_to_segment(p,Vector2(115,100),Vector2(135,5)))>2.)
	await interior_pages(city,at,blocks)
	print("Skyline swaps and ",blocks.size()," infill buildings passed.")
	city.queue_free()
	quit()

extends SceneTree
## Headless. Exchange the same addresses between the shell and skyline,
## then check the leftover ground against diagonal roads, a path and water.
const City=preload("res://scripts/city_neighborhood.gd")
const Terrain=preload("res://scripts/city_terrain.gd")
const Infill=preload("res://scripts/city_infill.gd")
const Skyline=preload("res://scripts/city_skyline.gd")
const Frontage=preload("res://scripts/city_frontage.gd")
const CUBE:=AABB(-Vector3.ONE*.5,Vector3.ONE)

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

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	run.call_deferred()

func run() -> void:
	var city:=City.new()
	root.add_child(city)
	city.daylight_setup()
	var ground:=Terrain.new()
	city.ground=ground
	city.add_child(ground)
	ground.ground=city.paint.duplicate()
	ground.install_sun(city.paint,city.daylight,city.sun)
	var survey:=Terrain.Survey.new()
	ground.survey=survey
	survey.setup({"nodes":[[0,30],[160,125]],"edges":[[0,1,1,0,0]],
		"water":[[[[0,90],[35,105],[19,160],[0,160]]]]},{"waterBeyondM":640.,"outlets":[]})
	survey.pave(Vector2(115,100),Vector2(135,5),-4.)
	roofs(city)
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
	assert(page.colors[page.order[1]].a==20.)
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
	print("Skyline swaps and ",blocks.size()," infill buildings passed.")
	city.queue_free()
	quit()

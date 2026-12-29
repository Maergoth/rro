extends SceneTree
## Compare streamed visibility to an exhaustive walk without building meshes.
const Props=preload("res://scripts/city_properties.gd")

class District:
	var focus:=Vector2.INF
	var gallery:=0.
	var active:={}
	var tours:={}
	var origins:={}
	func point(v:Array) -> Vector2:
		return Vector2(v[0],v[1])
	func flat(p:Vector3) -> Vector2:
		return Vector2(p.x,p.z)
	func retire(group:Dictionary,id:String) -> void:
		group.erase(id)

class Probe extends Props:
	func build(city,lot:Dictionary,close:bool,_stage:=false) -> void:
		city.active[lot.id]=true
		built[lot.id]=close
		landings[lot.id]=landing(city,lot,close)
	func sign_at(_city,lot:Dictionary,_at:Vector2) -> void:
		boards[lot.id]={"position":Vector3(lot.sign[0],0.,lot.sign[1])}
	func remove_board(id:String) -> void:
		boards.erase(id)

var props:=Probe.new()
var city:=District.new()
var all_lots:Array[Dictionary]=[]
var expected:={}
var signs:={}
var failures:=PackedStringArray()

func place(x:float,z:float,size:=16.,model:="house") -> Dictionary:
	var id:=all_lots.size()
	var lot:={"lot":id,"id":str(id),"x":x,"z":z,"width":size,"depth":size,
		"model":model,"sign":[x+1.,z+1.],"centerX":x+size*.5,"centerZ":z+size*.5}
	all_lots.append(lot)
	if size>100.:props.large.append(lot)
	else:
		var key:=Vector2i(floori(x/160.),floori(z/160.))
		if not city.origins.has(key):city.origins[key]=[]
		city.origins[key].append(lot)
	return lot

func visit(at:Vector2) -> void:
	props.stream(city,at)
	for lot in all_lots:
		var distance:=at.distance_to(Vector2(lot.centerX,lot.centerZ))
		if props.tenants.has(lot.lot):
			var edge:=Vector2(lot.x,lot.z)
			distance=at.distance_to(at.clamp(edge,edge+Vector2(lot.width,lot.depth)))
		var reach:=520. if lot.model=="manor" else 185.
		if distance<=reach+(42. if expected.has(lot.id) else 0.):expected[lot.id]=true
		else:expected.erase(lot.id)
		if city.point(lot.sign).distance_to(at)<=(96. if signs.has(lot.id) else 82.):signs[lot.id]=true
		else:signs.erase(lot.id)
	if expected!=city.active:failures.append("missing or stale shell at "+str(at))
	if signs.keys().any(func(id):return not props.boards.has(id)) or signs.size()!=props.boards.size():
		failures.append("missing or stale sign at "+str(at))

func _initialize() -> void:
	for z in range(-120,131,32):
		for x in range(-480,481,24):place(x,z)
	place(228.,-250.,500.,"manor")
	var yard:=place(-565.,-510.,500.)
	var tower:=place(-8.,-8.)
	tower.merge({"tower":true,"padCm":0,"stories":20})
	var partial:=Props.Survey.new(city.origins,props.large,Vector2.ZERO)
	if partial.advance(1) or not partial.pages:failures.append("expired slice drained the survey")
	if not partial.advance(0) or partial.pages:failures.append("survey failed to resume")
	visit(Vector2.ZERO)
	var initial:=props.window
	for step in 9:
		var at:=Vector2((step+1)*4.,0.)
		visit(at)
		# Between focus updates, advance a bounded survey without moving.
		for tick in 8:props.stream(city,at)
		if step==4 and initial==props.window:failures.append("prefetch did not advance")
	# Change ownership after prefetch. Check the plot edge, not the centre.
	props.tenants[yard.lot]={0:{"foundation":{"x":-200.,"z":-300.}}}
	city.focus=Vector2.INF
	visit(Vector2(36.,0.))
	if not city.active.has(yard.id):failures.append("new freeform yard not detected")
	for x in [24.,4.,0.,-32.,-98.,-158.,-162.,-488.,12.,0.]:visit(Vector2(x,0.))
	city.gallery=Props.Block.Facade.STOREY*14.
	visit(Vector2.ZERO)
	if props.landings.get(tower.id)!=14:failures.append("lost stationary stair transition")
	props.pending_boards.append(tower)
	props.retired.append(tower.id)
	props.pump(city,Vector2.ZERO,1)
	if not props.pending_boards or not props.retired:failures.append("pump ignored exhausted budget")
	# A change of mode supersedes stale queues. A jump within the district
	# still needs solid shells on the same call even with deferred scenery.
	var near:=place(76.,-8.)
	props.stream(city,Vector2(84.,0.),true,true)
	if not city.active.has(near.id) or props.retired.has(tower.id):failures.append("stale driving queue or missing near shell")
	# A 1.78 km tow must install the collision set on the same call, but
	# leave outer addresses queued. Reverse before that work finishes.
	var remote:=Vector2(1864.,0.)
	var row:Array[Dictionary]=[]
	for i in 8:row.append(place(remote.x-8.+24.*i,-8.))
	props.stream(city,remote,true,true)
	for lot in row.slice(0,2):
		if not city.active.has(lot.id) or props.built.get(lot.id):failures.append("tow lost solid street shell")
	if props.queued.size()<5 or not props.retired:failures.append("tow synchronously rebuilt the street")
	props.stream(city,Vector2(84.,0.),true,true)
	if props.queued.any(func(job):return row.has(job.lot)):failures.append("stale job after reverse tow")
	props.stream(city,remote,false,true)
	if not props.built.get(row[0].id) or props.queued.size()<5:failures.append("indoor return lost room or loaded whole street")
	for i in 300:
		if not props.queued and not props.retired and not props.pending_boards:break
		props.stream(city,remote,false,true)
	if props.queued or props.retired or props.pending_boards or city.active.size()!=row.size():
		failures.append("relocated street did not converge")
	if failures:
		for reason in failures:push_error(reason)
		quit(1)
	else:
		print("City parcel survey passed ",all_lots.size()," plots, reversals, teleports, ownership and stair changes")
		quit()

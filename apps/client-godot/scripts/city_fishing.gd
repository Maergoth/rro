extends "res://scripts/fishing.gd"
## Reuse the tackle inventory, fight, trophy, and server receipts. A cast
## from a city deck starts immediately if the angler has equipped a rod.
const Pier=preload("res://scripts/city_pier.gd")
var city
var direct_cast:=false
var structures:={}

func setup(host) -> void:
	trip=host
	street=host
	city=host.city
	game=city.game
	angler=self
	for site:Dictionary in city.district.ground.piers:piers[site.id]=site
	hide()
	city.add_child(self)
	z_index=60
	size=Vector2(1600,900)
	city.resized.connect(layout)
	layout()

func layout() -> void:
	var k:=minf(city.size.x/1600.,city.size.y/900.)
	scale=Vector2.ONE*k
	position=(city.size-size*k)*.5

func stream() -> void:
	if not structures and city.player.distance_squared_to(city.district.ground.beach)>310.*310.:return
	for site:Dictionary in piers.values():
		var d:=Pier.position(site).distance_squared_to(city.player)
		if not structures.has(site.id) and d<255.*255.:
			structures[site.id]=Pier.build(city.district,site)
		elif structures.has(site.id) and d>310.*310.:
			city.district.ground.lighting.surfaces.erase(structures[site.id]._paint)
			city.district.retire(structures,site.id)

func shop() -> bool:
	var site:Dictionary=piers.get("pier-0",{})
	if not site or not structures.has(site.id):return false
	var q:=Pier.offset(site,city.player)
	return absf(q.x+4.6)<=2.1 and q.y>-.9 and q.y<1.54 and facing(site)

func facing(site:Dictionary) -> bool:
	return absf(city.district.gallery-site.level)<.6 and Vector2.UP.rotated(-city.aim).dot(Pier.outward(site))>.45

func water() -> bool:
	if not structures:return false
	var site:=Pier.deck(city.district.ground.piers,city.player)
	return site and Pier.offset(site,city.player).y>=31. and facing(site)

func prompt() -> String:
	if not structures:return ""
	if chest_at():return "Dig up the buried chest"
	if shop():return "Tide & Timber   ·   Buy tackle or sell fish"
	if water():return "Fish at the railing"
	return ""

func sync_chests(rows:Array) -> void:
	var keep:={}
	for row:Dictionary in rows:
		if city.driving():break
		keep[row.id]=true
		if chests.has(row.id):continue
		var mound:=Chest.new()
		mound.build(city.district,city.paint,row)
		mound.position.y+=city.vehicle_elevation(Vector2(row.x,row.z))
		chests[row.id]=mound
	for id in chests.keys():
		if not keep.has(id):remove_mound(id)

func open_box(context:=true) -> void:
	if visible or city.driving() or city.blocked():return
	heading=Vector2(city.aim,city.tilt)
	city.busy=true
	city.release()
	for label in [city.hint,city.guide,city.notice,city.marker]:label.hide()
	wanted=chest_at() if context else ""
	tab=("Shop" if shop() else "Fishing") if context else "Items"
	direct_cast=context and water() and not wanted
	data={}
	bag={}
	scroll=0
	show()
	fetch()

func request_fishing() -> void:
	if not direct_cast:
		super.request_fishing()
		return
	busy=true
	var stamp:int=sequence
	await trip.confirm_walk()
	if stamp!=sequence or not visible:return
	busy=false
	send("view")

func received(ok:bool,state:Dictionary,code:int,action:String,stamp:int) -> void:
	if stamp!=sequence or not visible:return
	if action=="view" and direct_cast:
		direct_cast=false
		if ok and state.water and state.equipped.has("rod") and not state.has("cast"):
			data=state
			busy=false
			send("cast")
			return
	super.received(ok,state,code,action,stamp)

func play_cast() -> void:
	clear()
	var site:=Pier.deck(city.district.ground.piers,city.player)
	city.aim=-Vector2.UP.angle_to(Pier.outward(site))
	city.tilt=-.31
	city.update_camera()
	round_view=Cast.new()
	add_child(round_view)
	round_view.reeled.connect(finish_cast)
	round_view.start(data.cast)

func locate() -> void:
	if not target:return
	city.route_to(target)
	close()

func close() -> void:
	if not visible:return
	if round_view and not busy:cancel_cast()
	sequence+=1
	busy=false
	clear()
	hide()
	city.aim=heading.x
	city.tilt=heading.y
	city.busy=false
	city.update_camera()
	for label in [city.hint,city.guide,city.notice,city.marker]:label.show()
	city.capture()

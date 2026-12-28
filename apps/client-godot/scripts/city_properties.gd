extends RefCounted
## A physical address and each occupied apartment have separate identities.
## Sign, path, shell and room all read the same surveyed front door.
const Block=preload("res://scripts/commute_block.gd")
const Garden=preload("res://scripts/city_garden.gd")
const Frontage=preload("res://scripts/city_frontage.gd")
const Tour=preload("res://scripts/city_tour.gd")
const Realty=preload("res://scripts/street_realty.gd")
const Art=preload("res://scripts/scenery.gd")
var realty:=Realty.new()
var tenants:={}
var tours:={}
var exits:={}
var previews:={}
var built:={}
var boards:={}
var parcels:={}
var large:Array=[]
var commercial:Array=[]

func setup(city) -> void:
	var apartment:Dictionary=city.trip.unit
	var key:=Vector2i(floori(apartment.x/160.),floori(apartment.z/160.))
	if not city.origins.has(key):city.origins[key]=[]
	city.origins[key].append(apartment)
	large=city.project.lots+city.project.belt.lots
	for lot:Dictionary in city.project.ordinary:parcels[int(lot.lot)]=lot
	for lot:Dictionary in large:parcels[int(lot.lot)]=lot

func sync_homes(city,list:Array,player:=Vector2.INF) -> void:
	var fresh:={}
	for home:Dictionary in list:
		var number:=int(home.lot)
		if not parcels.has(number):continue
		if not fresh.has(number):fresh[number]={}
		var floor_index:=int(home.get("apartmentFloor",0))
		fresh[number][floor_index]=home
		if previews.get(number,{}).get("floor")==floor_index:previews.erase(number)
	for number in tenants.merged(fresh):
		if fresh.get(number)==tenants.get(number):continue
		var id:String=parcels[number].id
		# While a visitor is in a unit that just changed locks, retain the
		# last room they saw until both feet clear the threshold. Subsequent
		# responses contain the public shell only.
		exits.erase(id)
		for floor_index in fresh.get(number,{}):
			if fresh[number][floor_index].accessible:continue
			var key:=id if floor_index<=1 else id+"/"+str(floor_index)
			var tour:Tour=city.tours.get(key)
			if tour and tour.contains(player,city.gallery):
				exits[id]=tour
				break
		if not exits.has(id):clear(city,id)
		remove_board(id)
		city.focus=Vector2.INF
	tenants=fresh

# Only on a cold return. A saved pose can belong to a unit that changed
# hands while this character was away. Use the actual room frame so other
# landings, unlocked homes and outdoor checkpoints retain their position.
func resume(city,p:Vector2) -> Vector2:
	for number in tenants:
		var lot:Dictionary=parcels[number]
		if not built.get(lot.id,false):continue
		var block:Block=city.active[lot.id]
		for index in tenants[number]:
			var unit:Dictionary=tenants[number][index]
			if unit.accessible:continue
			var room:=Tour.new()
			room.locate(block,make_place(city,lot,unit,index,false))
			if not room.bounds.grow(Tour.SHOULDER).has_point(p):continue
			if unit.has("foundation") and not room.contains(p,city.gallery):continue
			if index>0:
				if absf(city.gallery-room.base)>.24:continue
				var stair=block.apartments_by_id[lot.id]
				city.gallery=block.position.y+index*Tour.HEIGHT
				return stair.point(0.,.85)
			# On large freeform builds the public sign can be hundreds of
			# metres away. Step onto the nearest clear edge of the yard.
			var edges:=room.bounds.grow(.75)
			var result:=Vector2.INF
			for edge in [edges.position,edges.end]:
				for q:Vector2 in [Vector2(edge.x,p.y),Vector2(p.x,edge.y)]:
					if q.distance_squared_to(p)<result.distance_squared_to(p) and city.clear_at(q,p):result=q
			if result.is_finite():
				city.gallery=city.ground.height_at(result)
				return result
	return p

func start_tour(city,data:Dictionary) -> void:
	var home:Dictionary=data.get("home",{})
	var number:=int(home.get("parcel",{}).get("lot",-1))
	if not parcels.has(number) or not data.get("tourSite"):return
	var floor_index:=int(home.get("apartmentFloor",0))
	if tenants.get(number,{}).has(floor_index):return
	previews[number]={"floor":floor_index,"snapshot":data.tourSite.snapshot,"layout":home.layout,
		"furniture":data.furniture,"exterior":data.tourSite.exterior,"accessible":true}
	clear(city,parcels[number].id)
	city.focus=Vector2.INF

func remove_board(id:String) -> void:
	if boards.has(id):
		boards[id].queue_free()
		boards.erase(id)

func sign_at(city,lot:Dictionary,at:Vector2) -> void:
	var point:Vector2=city.point(lot.sign)
	if point.distance_to(at)>82. or boards.has(lot.id):return
	var leases:Dictionary=tenants.get(int(lot.lot),{})
	if leases.size()>=(int(lot.stories)-1 if lot.model=="studio" else 1):return
	var board:=Art.new()
	city.add_child(board)
	board.set_process(false)
	board._paint=city.paint
	board.position=city.world(point,city.ground.height_at(point))
	if lot.get("side","") in ["east","west"]:board.rotation.y=PI*.5
	var title:String={"restaurant":lot.address,"studio":"Apartments","plot":"Land","house":"House","manor":"Manor"}[lot.model]
	realty.post(board,{"point":Vector2.ZERO,"listingId":lot.model,"title":lot.get("title",title)})
	board._bake(board)
	boards[lot.id]=board
	city.ground.register_block(board)

func clear(city,id:String) -> void:
	exits.erase(id)
	if not city.active.has(id):return
	for key in tours.get(id,[]):city.tours.erase(key)
	tours.erase(id)
	built.erase(id)
	city.retire(city.active,id)

func listings(city,list:Array) -> void:
	if commercial==list:return
	for lot:Dictionary in commercial:remove_board(lot.id)
	commercial=list
	city.focus=Vector2.INF

func stream(city,at:Vector2) -> void:
	for id in exits.keys():
		var room:Tour=exits[id]
		if room.bounds.grow(Tour.SHOULDER).has_point(at):continue
		clear(city,id)
		city.focus=Vector2.INF
	if at.distance_squared_to(city.focus)<16.:return
	city.focus=at
	var nearby:={}
	var key:=Vector2i((at/160.).floor())
	for z in range(key.y-2,key.y+3):
		for x in range(key.x-2,key.x+3):
			for lot:Dictionary in city.origins.get(Vector2i(x,z),[]):
				sign_at(city,lot,at)
				consider(city,at,lot,nearby)
	for lot:Dictionary in large:
		sign_at(city,lot,at)
		consider(city,at,lot,nearby)
	for lot:Dictionary in commercial:sign_at(city,lot,at)
	for id in city.active.keys():
		if not nearby.has(id):clear(city,id)
	for id in boards.keys():
		if at.distance_to(city.flat(boards[id].position))>96.:remove_board(id)

func consider(city,at:Vector2,lot:Dictionary,nearby:Dictionary) -> void:
	var number:=int(lot.lot)
	var foundation:Dictionary=tenants.get(number,{}).get(0,{}).get("foundation",{})
	var p:=Vector2(foundation.x,foundation.z) if foundation else Vector2(lot.centerX,lot.centerZ)
	if foundation:p=at.clamp(Vector2(lot.x,lot.z),Vector2(lot.x+lot.width,lot.z+lot.depth))
	var distance:=at.distance_to(p)
	var manor:bool=lot.model=="manor"
	if distance>(520. if manor else 185.):return
	var vacant:bool=lot.model=="plot" and not tenants.has(number)
	if vacant and lot.width>100.:return
	nearby[lot.id]=true
	if vacant:
		if city.active.has(lot.id):return
		var grove:Block=city.make_block(lot.padCm*.01,lot.id)
		Frontage.plant_vacant(grove,city.region,lot)
		grove._bake(grove)
		city.ground.register_block(grove)
		city.active[lot.id]=grove
		return
	if exits.has(lot.id):return
	var close:bool=distance<(64. if built.get(lot.id,false) else 43.)
	if built.get(lot.id)==close:return
	if city.active.has(lot.id):clear(city,lot.id)
	var block:Block=city.make_block(lot.padCm*.01,lot.id)
	var occupants:Dictionary=tenants.get(number,{})
	var model:Dictionary=city.houses.manors[lot.variant] if manor else city.houses.studio
	var units:=occupants.duplicate()
	var apartments:bool=lot.model=="studio"
	if previews.has(number):
		var requested:Dictionary=previews[number]
		units[requested.floor]=requested
	if apartments:
		for floor_index in range(1,int(lot.stories)):
			if not units.has(floor_index) and (close or not units):units[floor_index]=model
	elif not units:units[0]=model
	var floors:=units.keys()
	floors.sort()
	var places:=[]
	for i in floors:
		var unit:Dictionary=units[i]
		var visit:bool=close and unit.get("accessible",true) and unit.has("layout")
		var place:=make_place(city,lot,unit,i,visit)
		place.sharedFloors=floors
		place.flatOnly=not places.is_empty()
		if place.flatOnly:place.id=lot.id+"/"+str(i)
		block.facade(place,city.region)
		places.append([place,unit,visit])
		if not close and not occupants:break
	if manor and not foundation:
		Garden.plant(block,city.region,int(lot.variant),Vector2(lot.x+250.,lot.z+250.),lot.facing,places.front()[0])
	elif lot.width<=100. and not foundation:
		Frontage.approach(block,city.ground,lot,places.front()[0])
	block._bake(block)
	city.ground.register_block(block)
	block.window_detail(close)
	tours[lot.id]=[]
	for row in places:
		if not row[2]:continue
		var key:String=row[0].id
		var tour:=Tour.new()
		tour.mount(city,block,row[0],row[1])
		city.tours[key]=tour
		tours[lot.id].append(key)
	city.active[lot.id]=block
	built[lot.id]=close

func make_place(city,lot:Dictionary,unit:Dictionary,index:int,visit:bool) -> Dictionary:
	var place:={"id":lot.id,"kind":"home","name":lot.address,"x":lot.centerX,"z":lot.centerZ,
		"facing":lot.facing,"style":posmod(hash(lot.id),Block.PAINT.size()),"cityLot":true,
		"mine":unit.get("mine",false),"lit":true,"accessible":unit.get("accessible",true),
		"residential":true,"stories":unit.snapshot.levels.size(),"hasGarage":unit.get("hasGarage",lot.model=="house"),
		"snapshot":unit.snapshot,"exterior":unit.get("exterior",{}),"walkAllFloors":visit,"parcelShape":"single"}
	if unit.has("foundation"):
		place.foundation=unit.foundation
		place.x=unit.foundation.x
		place.z=unit.foundation.z+lot.facing*(float(unit.snapshot.height)*.25-Block.Facade.front_z(place))
	if lot.model=="studio":
		place.apartmentStories=int(lot.stories)
		place.apartmentFloor=index
	if lot.model=="manor" and not unit.has("foundation"):
		var garden:=Garden.address(city.houses.manors[lot.variant],lot.id,lot.variant,Vector2(lot.x+250.,lot.z+250.),lot.facing)
		place.parcelShape=garden.parcelShape
		place.exterior=garden.exterior.merged(place.exterior,true)
		place.style=garden.style
		place.hasGarage=unit.get("hasGarage",true)
	return place

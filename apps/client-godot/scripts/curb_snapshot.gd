extends RefCounted
## Keep only the facing row of addresses and a parked exterior. In particular
## no reference to a street, viewport, traffic pool or driver crosses the door.
const Block=preload("res://scripts/commute_block.gd")
var id:String
var region:String
var center:Vector2
var side:float
var row:Array[Dictionary]=[]
var sku:=""
var paint_seed:=0
var damage:=0
var plate_id:=""
var slot:Vector2
var bay:=-1
var yaw:=0.

func capture(street,place:Dictionary) -> void:
	row.clear()
	bay=-1
	sku=""
	paint_seed=0
	damage=0
	plate_id=""
	id=place.id
	region=street.region
	side=place.facing
	center=Vector2(place.x+Block.door_offset(place),place.z+side*10.)
	var opposite:=center.y+side*10.
	var nearby:={}
	var source:=Vector2i((Vector2(place.x,place.z)/street.BLOCK).floor())
	for offset in range(-2,3):
		var key:=Vector2i((Vector2(center.x,opposite)/street.BLOCK).floor())+Vector2i(offset,0)
		for lot in street.map_blocks.get(key,[]):
			if lot.z==opposite and absf(lot.x-center.x)<=60.:nearby[lot.x]=lot
	# A traveller can arrive before the last scenery response.
	for lot in street.places:
		if lot.z!=opposite or absf(lot.x-center.x)>60.:continue
		# The address list has no saved plan. Preserve the streamed snapshot,
		# but never keep a private interior after the viewer lost a key.
		var current:Dictionary=nearby.get(lot.x,{})
		var key:=Vector2i((Vector2(lot.x,opposite)/street.BLOCK).floor())
		if current.get("id")!=lot.id or not current.has("snapshot") or (key-source).length_squared()>2:
			nearby[lot.x]=lot
		elif not lot.get("accessible",false) and not lot.get("mine",false):
			var shell:Dictionary=current.duplicate(true)
			for floor_plan in shell.snapshot.levels:
				for field in ["pieces","walls","stripes"]:floor_plan.erase(field)
			nearby[lot.x]=shell
	for x in nearby:
		var key:=Vector2i((Vector2(x,opposite)/street.BLOCK).floor())
		if (key-source).length_squared()>2 and nearby[x].has("snapshot"):
			nearby[x]=nearby[x].duplicate()
			nearby[x].erase("snapshot")
	for lot in nearby.values():row.append(lot.duplicate(true))
	if street.car and street.parking.get("kind")=="lot" and street.parking.placeId==id:
		bay=int(street.parking.bay)
	if street.car and (street.parking.get("kind")=="street" or bay>=0):
		slot=(street.point(street.parking)-center)*side
		if bay>=0 or absf(slot.y)<3.1 and absf(slot.x)<52.:
			sku=street.vehicle_sku
			if street.exterior_model:
				paint_seed=int(street.exterior_model.get_meta("paint_seed",0))
				damage=int(street.exterior_model.get_meta("damage",0))
				plate_id=street.exterior_model.get_meta("plate_id","")
			yaw=street.parking.yaw+PI*.5+(PI if side<0. else 0.)

func mount(scene,host,width:float,depth:float) -> void:
	# Property lots have different dimensions from their district shells.
	# Align the road centreline and preserve the side, heading and offset.
	var midpoint:=Vector3(width*.5,-.04,depth+6.1)
	# The compact fallback only draws the facing street. A vehicle in
	# the rear lot belongs to the full street and must not appear twice.
	if bay<0 and sku and host.supply_index.has(sku):
		var car:Node3D=host.mounted_art(scene,sku,midpoint+Vector3(slot.x,0.,slot.y),false,paint_seed)
		preload("res://scripts/vehicle_art.gd").damage(car,damage)
		preload("res://scripts/vehicle_art.gd").identify(car,plate_id)
		car.name="CurbVehicle"
		car.rotation.y=yaw
	if row.is_empty():return
	var block:=Block.new()
	block.name="OppositeFronts"
	block.set_process(false)
	scene.add_child(block)
	block._paint=scene._paint
	var turn:=Basis(Vector3.UP,PI if side<0. else 0.)
	block.transform=Transform3D(turn,midpoint-turn*Vector3(center.x,0.,center.y))
	for lot in row:
		block.facade(lot,region)
		if lot.has("parcelShape") and lot.has("snapshot"):block.extra_grounds(lot,{})
	block._bake(block)
	block.window_detail(true)

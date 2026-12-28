extends SceneTree
## Run after generating the city proposals and houses.catalog.
const Street=preload("res://scripts/commute_street.gd")
const Contacts=preload("res://scripts/street_contacts.gd")
const Garden=preload("res://scripts/city_garden.gd")
const Facade=Garden.Facade
var errors:=0
var street:=Street.new()
var paint:=ShaderMaterial.new()

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,label:String) -> void:
	if ok:return
	if errors<8:printerr(label)
	errors+=1

func clearance(c:Vector2,side:float,box:Rect2,entry:Vector2) -> void:
	var d:=box.get_center()-c
	var x:=absf(d.x)-box.size.x*.5
	var z:=d.y*side-box.size.y*.5
	var end:=z+box.size.y
	check(Rect2(c-Vector2.ONE*250.,Vector2.ONE*500.).encloses(box),"Outside the deed "+str(box))
	# Preserve the avenue, the complete turning court and the back of the
	# house. The only planting within them is beside the front footpath.
	if end<=-20. or x>=(24. if z>=26. else 20.):return
	check(z>0. and end<5.5 and absf(box.get_center().x-entry.x)-box.size.x*.5>1.15 and x>7.,
		"Manor planting obstructs the court, entrance or drive "+str(box))

func visit(house:Dictionary,v:int,c:Vector2,side:float) -> void:
	var region:="us-mid-atlantic" if side>0. else "jp-kansai"
	var block:=Street.Block.new()
	root.add_child(block)
	block._paint=paint
	block._rng.seed=123567
	var place:=Garden.address(house,"estate",v,c,side)
	block.facade(place,region)
	var art=block.properties[place.id]
	var outline:Rect2=art.get_meta("footprint")
	check(outline.size.is_equal_approx(Vector2(18.,14.)),"Manor was rescaled")
	check(art.has_node("WindowInterior") and art.has_node("GroundProxy"),"Missing interior")
	var entry:=Vector2(c.x+Street.Block.door_offset(place),c.y)
	check(block.house_doors[place.id].values().any(func(t):return t.origin.is_equal_approx(entry)),"Door out of alignment")
	var gps:=Street.garage_slot(place)
	var bay:=Garden.bay(c,side)
	var garage:Vector3=art.transform*Vector3(Facade.PORCH+Facade.YARD_ORIGIN.x+Facade.DRIVE,0.,-Facade.BAY_DEPTH)
	check(Street.point(gps).is_equal_approx(bay) and Vector2(garage.x,garage.z).is_equal_approx(bay),"Garage and parking disagree")
	var start:=block.solids.size()
	Garden.plant(block,region,v,c,side,place)
	var windbreak:=0
	var borders:=0
	for r in block.solids.slice(start):
		clearance(c,side,r,entry)
		var relative:Vector2=r.get_center()-c
		if relative.y*side< -20.:windbreak+=1
		if absf(relative.x)<23. and r.size.is_equal_approx(Vector2(1.99,6.48)):borders+=1
	check(windbreak>=30 and borders==6,"Missing rear grove or court borders")
	var pavement:=0.
	for group in [block._boxes,block._foliage,block.branches]:
		for row in group:
			var box:AABB=row[0]*AABB(-Vector3.ONE*.5,Vector3.ONE)
			if box.end.y<=.15:
				if box.position.x<=c.x-4.8 and box.end.x>=c.x+4.8:pavement+=box.size.z
				continue
			clearance(c,side,Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z)),entry)
	check(is_equal_approx(pavement,252.-5.5),"Drive does not reach public walk")
	block._bake(block)
	var water:=0
	for child in block.get_children():
		if child is MultiMeshInstance3D and child.multimesh.mesh==Garden.Yard.Garden.mesh("pool"):
			water+=child.multimesh.instance_count
	check(water==(2 if v==1 else 0),"Missing fountain basins")
	# Host this large lot for each of the cells traversed by the car.
	for x in range(-1,2):
		for z in range(-9,10):street.batches[Vector2i((c/Street.BLOCK).floor())+Vector2i(x,z)]=block
	var contact:=Contacts.new()
	for step in 628:
		var p:=bay+Vector2(0.,step*.5*side)
		check(contact.contact(street,p,gps.yaw,true)=="","Car blocked en route to garage at "+str(p))
	check(contact.contact(street,bay+Vector2(1.35,0.),gps.yaw,true)=="Obstacle","Garage wall has no collision")
	street.batches.clear()
	block.free()

func run() -> void:
	for child in [street.activity,street.sound_drive,street.stage,street.lens,street.district,street.hud,street.veil]:
		street.add_child(child)
	street.extent=Vector2(4000.,4000.)
	street.car_length=5.27
	street.car_width=2.38
	paint.shader=preload("res://scripts/commute_surface.gdshader")
	var path:=ProjectSettings.globalize_path("res://").path_join("../../run/city-elevation/proposals/houses.catalog")
	var houses=JSON.parse_string(FileAccess.get_file_as_string(path))
	if houses is Dictionary and houses.get("manors",[]).size()==3:
		for side:float in [1.,-1.]:
			for v in 3:visit(houses.manors[v],v,Vector2(1600.+20.*(v%2),960.),side)
	else:check(false,"Generate the proposal house catalog first")
	street.free()
	if errors==0:print("Manors, approaches and garage clearance passed in both directions")
	quit(int(errors>0))

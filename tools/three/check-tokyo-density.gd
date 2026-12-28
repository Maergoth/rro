extends SceneTree
## Fixed original High aerial camera, independent of where a new player starts.
## Measure actual streamed outer envelopes, excluding eaves and trim. Gross
## includes streets. Net removes the full carriageway and both sidewalks.
const City=preload("res://scripts/city_neighborhood.gd")
const Terrain=preload("res://scripts/city_terrain.gd")
const Infill=preload("res://scripts/city_infill.gd")
const CENTER:=Vector2(353.55,7820.83)
const WINDOW:=Rect2(CENTER-Vector2(100.,75.),Vector2(200.,150.))
const SAMPLE:=.25

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or not OS.has_environment("RRO_DENSITY_CITY"):
		quit(1)
		return
	run.call_deferred()

func run() -> void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_DENSITY_CITY")))
	var city:=City.new()
	root.add_child(city)
	city.region=data.region
	city.daylight_setup()
	var ground:=Terrain.new()
	city.ground=ground
	city.add_child(ground)
	ground.configure(data,data.trip,city.paint)
	ground.install_sun(city.paint,city.daylight,city.sun)
	for lot:Dictionary in data.ordinary:
		if lot.get("tower",false):city.skyline.index(lot)
		elif WINDOW.intersects(Terrain.lot_rect(lot)):
			push_error("New non-tower deed in Tokyo sample. Check its envelope: "+lot.id)
			quit(1)
			return
	city.skyline.stream(city,CENTER,false)
	var boxes:Array[Rect2]=[]
	var housing:=0.
	for page in city.skyline.live.values():
		for pose:Transform3D in page.poses:
			var size:=Vector2(pose.basis.x.x,pose.basis.z.z)
			var box:=WINDOW.intersection(Rect2(City.flat(pose.origin)-size*.5,size))
			if not box.has_area():continue
			boxes.append(box)
			housing+=box.get_area()
	var infill:=0.
	var first:=Terrain.tile_at(WINDOW.position)
	var last:=Terrain.tile_at(WINDOW.end)
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			for plot:Rect2 in Infill.footprints(city,Vector2i(x,z)):
				var box:=WINDOW.intersection(plot)
				if not box.has_area():continue
				boxes.append(box)
				infill+=box.get_area()
	for i in boxes.size():
		for j in i:assert(not boxes[i].intersects(boxes[j]),"Overlapping footprints")
	# Sample the union of road buffers, counting intersections just once.
	var public:=0.
	for z in int(WINDOW.size.y/SAMPLE):
		for x in int(WINDOW.size.x/SAMPLE):
			var p:=WINDOW.position+Vector2(x+.5,z+.5)*SAMPLE
			if ground.survey.inside_road(p,Terrain.STREET_WIDTH) or ground.survey.water_at(p):public+=SAMPLE*SAMPLE
	var gross:=100.*(housing+infill)/WINDOW.get_area()
	var net:=100.*(housing+infill)/(WINDOW.get_area()-public)
	print("Tokyo 200x150 %s, %d footprints, %.1f m2 housing, %.1f m2 infill, %.1f m2 street/water, %.1f%% gross, %.1f%% net"%
		[data.revision,boxes.size(),housing,infill,public,gross,net])
	city.queue_free()
	quit(int(gross<40. or net<67. or housing<5800. or infill<7000.))

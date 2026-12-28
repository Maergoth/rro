extends SceneTree
## Headless checks of the shared travel chart, street labels and marker hits.
const Phone=preload("res://scripts/phone_maps.gd")
const Terrain=preload("res://scripts/city_terrain.gd")
const Satnav=preload("res://scripts/city_satnav.gd")
var failures:=PackedStringArray()

class Driver extends Control:
	var district:Dictionary
	var player:Vector2
	var car:={"yaw":PI*.5,"driver":true}
	var destination:Dictionary
	var directions

	func driving() -> bool:
		return car.driver

func _initialize() -> void:
	call_deferred("run")

func check(ok:bool,why:String) -> void:
	if not ok and failures.size()<10:failures.append(why)

func texel(nav,p:Vector2) -> Vector2i:
	return Vector2i((p+Vector2.ONE*nav.ground.belt)/nav.PIXEL_M)

func dashboard(nav,project:Dictionary,origin:Vector2) -> void:
	var city:=Driver.new()
	city.size=Vector2(1280.,720.)
	city.district={"project":project}
	city.player=origin
	city.directions=nav
	var shore:Vector2=nav.ground.beach
	city.destination={"name":"Shore","x":shore.x,"z":shore.y}
	check(nav.guide(origin,city.car.yaw,city.destination).contains("Shore"),"Missing directions")
	root.add_child(city)
	var panel=preload("res://scripts/car_navigation.gd").new()
	var stage:=Node3D.new()
	city.add_child(stage)
	stage.add_child(panel)
	panel.setup(1.,Color.WHITE)
	panel.mount_region(city)
	var gps:Satnav=panel.regional
	gps.refresh()
	check(gps.visible and gps.stop==shore,"Dashboard reads the same destination")
	var point:=origin+Vector2.LEFT*40.
	var ahead:=gps.project(point)-gps.size*.5
	check(absf(ahead.x)<.01 and ahead.y<0.,"Map orientation follows the driver")
	panel.magnify(-1)
	check((gps.project(point)-gps.size*.5).length()<ahead.length(),"Driver can zoom out without opening the phone")
	city.destination={}
	gps.next_ms=0
	gps.refresh()
	check(not gps.stop.is_finite(),"Ending the route clears the dashboard")
	stage.free()
	check(not is_instance_valid(gps),"Leaving the vehicle stows the dashboard")
	city.free()

func portland(nav,project:Dictionary,image:Image) -> void:
	# Use the eastern approach to the central river bridges and select
	# actual properties near it rather than requiring specific deed IDs.
	var distance:=0.
	var stops:=PackedVector2Array()
	var names:=[]
	for kind:String in ["studio","house","plot"]:
		var selected:={}
		distance=INF
		var reference:=Terrain.SIZE*Vector2(.8,.65)-Vector2.RIGHT*900.*stops.size()
		for lot:Dictionary in project.ordinary:
			if lot.model!=kind or not lot.streetName:continue
			var d:=reference.distance_squared_to(Vector2(lot.entrance[0],lot.entrance[1]))
			if d>=distance:continue
			distance=d
			selected=lot
		check(not selected.is_empty(),"Missing Portland "+kind)
		if not selected:return
		stops.append(Vector2(selected.sign[0],selected.sign[1]))
		names.append([selected.id,kind,project.network.names[selected.streetName]])
	var manor:={}
	for lot:Dictionary in project.lots:
		if lot.use=="manor" and lot.width==500 and (not manor or lot.x<manor.x):manor=lot
	check(not manor.is_empty(),"Portland countryside approach")
	if not manor:return
	var drive:=Vector2(manor.entrance[0],manor.entrance[1])
	# Only mark a bridge the driver actually uses on the way to the manor.
	var final:PackedVector2Array=nav.path(stops[-1],drive)
	var crossing:=Vector2.INF
	var bridge:=""
	distance=0.
	for i in range(1,final.size()):
		var a:=final[i-1]
		var b:=final[i]
		if a.distance_to(b)<=distance:continue
		var hit:Dictionary=nav.ground.nearest_road(a.lerp(b,.5))
		if not nav.streets.edges[hit.edge][3]:continue
		# Long ramps can put a bridge's geometric midpoint on land.
		# Find the midpoint of its longest continuous span over water.
		var count:=ceili(a.distance_to(b)/nav.PIXEL_M)
		var first:=0
		for j in count+1:
			if j<count and image.get_pixelv(texel(nav,a.lerp(b,(j+.5)/count))).to_html(false)=="13698f":continue
			var width:=a.distance_to(b)*float(j-first)/count
			if width>distance:
				crossing=a.lerp(b,(first+j)*.5/count)
				bridge=nav.streets.name_at(hit.edge)
				distance=width
			first=j+1
	check(crossing.is_finite(),"Missing Portland river crossing")
	if not crossing.is_finite():return
	check(not nav.ground.water_at(crossing),"Bridge deck flooded")
	stops.append(crossing)
	names.append(["bridge",bridge])
	stops.append(drive)
	names.append([manor.id,manor.use])
	var heights:=PackedFloat32Array()
	var legs:=PackedFloat32Array()
	var profile:=[]
	var travelled:=0.
	for i in stops.size():
		heights.append(nav.ground.height_at(stops[i]))
		if not i:continue
		var path:PackedVector2Array=nav.path(stops[i-1],stops[i])
		check(path.size()>=2 and path[0]==stops[i-1] and path[-1]==stops[i],"Portland navigation leg "+str(i))
		for j in range(1,path.size()):
			check(nav._dry(path[j-1],path[j]),"Portland route enters water "+str(i))
			var length_m:=path[j-1].distance_to(path[j])
			var samples:=maxi(1,ceili(length_m/8.))
			for k in samples:
				var t:=float(k)/float(samples)
				var p:=path[j-1].lerp(path[j],t)
				profile.append([p.x,p.y,travelled+t*length_m,nav.ground.height_at(p)])
			travelled+=length_m
		legs.append(nav.length(path))
	profile.append([stops[-1].x,stops[-1].y,travelled,heights[-1]])
	check(heights[0]!=heights[-1] and travelled>3000.,"Portland route spans multiple elevations and districts")
	print("Portland stops ",names," route ",stops," metres ",legs," heights ",heights)
	if OS.has_environment("RRO_ROUTE_PROFILE"):
		var output:=FileAccess.open(OS.get_environment("RRO_ROUTE_PROFILE"),FileAccess.WRITE)
		if not output:
			check(false,"Cannot write requested profile")
			return
		output.store_string(JSON.stringify({"stops":names,"heights":Array(heights),"legs":Array(legs),"route":profile}))
		output.close()

func run() -> void:
	var atlas:=Phone.new()
	root.add_child(atlas)
	for node in [atlas.chart,atlas.rows,atlas.scroll,atlas.filter]:atlas.add_child(node)
	atlas.city=Phone.IndoorMap.new()
	atlas.add_child(atlas.city)
	var nav=atlas.city.directions
	var ground:=Terrain.new()
	atlas.add_child(ground)
	var paint:=ShaderMaterial.new()
	paint.shader=preload("res://scripts/commute_surface.gdshader")
	var dir:=ProjectSettings.globalize_path("res://../../run/city-elevation/proposals/")
	var total:=0
	var outlets:=0
	var captions:=0
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".route"):continue
		var project:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir+file.get_basename()+".json"))
		var trip:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir+file))
		# Mirror city-world's public frontage marker in the proposal data.
		for lot:Dictionary in project.ordinary:
			var lateral:bool=lot.get("lateral",false)
			var across:float=-(lot.z+lot.depth*.5) if lateral else lot.x+lot.width*.5
			var inward:=1. if fposmod(across,40.)<20. else -1.
			var board:float=across-(lot.facing if lot.model=="studio" else inward)*4.2
			var front:float=lot.road-lot.facing*11.3
			lot.sign=[front,-board] if lateral else [board,front]
		ground.configure(project,trip,paint)
		nav.setup(ground,project)
		check(Phone.REGIONS.has(project.region) and not nav.chart and nav.streets.graph.get_point_count()==project.network.nodes.size(),"Map reset for "+file)
		var image:Image=nav.map_image(project)
		check(image.get_size()==Vector2i((Terrain.SIZE+Vector2.ONE*ground.belt*2.)/nav.PIXEL_M),"Map projection "+file)
		var hills:Image=nav.relief()
		check(hills.get_used_rect().get_area()>200000,"Missing relief "+file)
		for outlet:Dictionary in project.belt.outlets:
			var mid:float=(outlet.start+outlet.end)*.5
			var p:Vector2={"north":Vector2(mid,-350.),"south":Vector2(mid,Terrain.SIZE.y+350.),
				"west":Vector2(-350.,mid),"east":Vector2(Terrain.SIZE.x+350.,mid)}[outlet.side]
			var pixel:=texel(nav,p)
			check(image.get_pixelv(pixel).to_html(false)=="13698f","Wet inlet "+str(p))
			outlets+=1
		nav.prepare_map(project)
		if project.region=="us-pacific-northwest":portland(nav,project,image)
		check(nav.chart.get_size()==Vector2(image.get_size()),"Missing chart "+file)
		atlas.extent=Terrain.SIZE+Vector2.ONE*ground.belt*2.
		atlas.origin=-Vector2.ONE*ground.belt
		atlas.chart.size=Vector2(670.,480.)
		var door:Array=trip.access.path[-1]
		atlas.source=Vector2(door[0],door[1])
		atlas.center=atlas.source
		var path:PackedVector2Array=nav.path(atlas.source,ground.beach)
		dashboard(nav,project,atlas.source)
		check(path.size()>2 and path[0]==atlas.source and path[-1]==ground.beach,"Unreachable shore "+file)
		var gate:=Vector2(trip.access.entrance[0],trip.access.entrance[1])
		check(path.size()>1 and path[1]==gate,"Host door route bypasses frontage "+file)
		for j in range(2,path.size()):
			var here:=path[j-1].lerp(path[j],.5)
			check(ground.road_distance(here)<.02,"Route left mapped streets "+file+" "+str(here))
			check(not ground.water_at(here),"Route under water "+file)
		var layers:=preload("res://scripts/city_map_layers.gd").new()
		var roads:Array=layers.visible_roads(nav,atlas.source,20000.)
		check(roads[0].size()+roads[1].size()+roads[2].size()==project.network.edges.size()*2,"Missing road strokes "+file)

		atlas.places=[{"kind":"restaurant","x":door[0],"z":door[1]},
			{"kind":"plot","x":door[0]+5,"z":door[1]},{"kind":"house","x":door[0]+4000,"z":door[1]}]
		atlas._index_stops()
		for zoom:float in [1.,4.,11.,24.,64.,128.]:
			atlas.zoom=zoom
			var factor:float=atlas._scale()
			var scale_pixels:=Phone.scale_length(factor)*factor
			check(scale_pixels>=39.9 and scale_pixels<=100.1,"Scale bar "+str(scale_pixels))
			var stops:=atlas._visible_stops()
			check(stops.size()==(2 if zoom>=10. else 1),"Stop hit list "+file)
			var prior:Array[Rect2]=[]
			for label:Dictionary in atlas._street_labels(factor):
				check(label.text in project.network.names or label.text.begins_with("Route "),"Invented a street name "+file)
				var box:Rect2=label.box
				check(Rect2(Vector2.ZERO,atlas.chart.size).encloses(box) and not box.has_point(atlas._project(atlas.source)),"Street caption position")
				for drawn in prior:check(not drawn.intersects(box),"Overlapping street names "+file)
				prior.append(box)
				captions+=1
		total+=1
		await process_frame
	atlas.free()
	check(total==13 and captions>13 and outlets>0,"Missing regional map samples")
	print("Checked travel maps for ",total," regions with ",captions," street labels and ",outlets," tidal inlets ",failures)
	quit(int(not failures.is_empty()))

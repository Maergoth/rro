extends SceneTree
## Verify links after the server assigns service kinds. Exercise paved
## widths on both sides, not just the centre of the destination marker.
const Terrain=preload("res://scripts/city_terrain.gd")
const Directions=preload("res://scripts/city_directions.gd")
var failures:=PackedStringArray()
var sites:=0
var walks:=0
var drives:=0
var smallest_gap:=INF

func check(ok:bool,message:String) -> void:
	if not ok and failures.size()<24:failures.append(message)

func check_strip(terrain:Terrain,index:int,label:String,center:Vector2) -> void:
	var survey:=terrain.survey
	var line:=survey.paving[index]
	var profile:=survey.paving[index+1]
	var a:=Vector2(line.x,line.y)
	var b:=Vector2(line.z,line.w)
	var axis:=a.direction_to(b)
	var radius:=absf(profile.x)
	var apron:=profile.y==survey.SERVICE_YARD
	if not apron:
		check(survey.inside_road(b,5.5 if profile.x<0. else 8.),label+" stops before curb")
		if profile.x<0.:
			drives+=1
			var gap:=INF
			for id:int in survey.edges_near(b,17.):
				var edge:Array=survey.edges[id]
				if edge[3]:continue
				var marks:=survey.markings[id]
				var u:=survey.nodes[edge[0]]
				var v:=survey.nodes[edge[1]]
				if int(marks.y)&16:check(b.distance_to(u)>=11.+radius-.01,label+" in junction")
				if int(marks.y)&32:check(b.distance_to(v)>=11.+radius-.01,label+" in junction")
				for mark:float in [marks.z,marks.w]:
					if mark<0.:continue
					var zebra:=u+u.direction_to(v)*mark
					var out:=u.direction_to(v).orthogonal()*5.65
					var points:=Geometry2D.get_closest_points_between_segments(a,b,zebra-out,zebra+out)
					gap=minf(gap,points[0].distance_to(points[1])-radius-1.65)
			check(gap>=1.,label+" at zebra")
			smallest_gap=minf(gap,smallest_gap)
		else:
			walks+=1
			check(survey.sidewalk(a,8.25).is_finite(),label+" missing sidewalk link")
	var n:=ceili(a.distance_to(b)*2.)
	for i in n+1:
		var mid:=a.lerp(b,float(i)/n)
		for offset:float in [-radius,0.,radius]:
			var p:=mid+offset*axis.orthogonal()
			check(index in survey.aprons.get(survey.page(p),[]),label+" page seam")
			check(not survey.water_at(p),label+" flooded at "+str(p))
			for pad:Dictionary in terrain.pads.get(terrain.tile_at(p),[]):
				var rect:Rect2=pad.box
				if rect.has_point(center):continue
				check(not rect.has_point(p),label+" crosses lot at "+str(p))

func check_site(terrain:Terrain,place:Dictionary,nav:Directions) -> void:
	var survey:=terrain.survey
	var center:=Vector2(place.x,place.z)
	var label:=str(place.address)
	var entries:={}
	var curb_cuts:=0
	var prior:=smallest_gap
	smallest_gap=INF
	for index in range(0,survey.paving.size(),2):
		var line:=survey.paving[index]
		var profile:=survey.paving[index+1]
		if profile.y!=0. or profile.z!=1. or profile.w!=0.:continue
		var p:=Vector2(line.x,line.y)
		if absf(p.x-center.x)>26.2 or absf(p.y-center.y)>7.:continue
		check_strip(terrain,index,label,center)
		if profile.x<0.:
			curb_cuts+=1
			check(profile.x<=(-1.799 if place.kind=="clinic" else -2.299),label+" narrow drive")
			for spot:Dictionary in place.spots:
				var car:=Vector2(spot.x,spot.z)
				var road:=Vector2(line.z,line.w)
				# The drive stops at the near curb. The far side of the
				# road stays open to parked cars.
				var curb:=road+road.direction_to(p)*6.
				var near:=Geometry2D.get_closest_point_to_segment(car,p,curb)
				check(car.distance_to(near)>=2.7-profile.x,label+" parked across drive")
		else:entries[snappedf(p.x-center.x,.01)]=profile.x
	check(curb_cuts>=1,label+" no safe driveway")
	if place.id=="fuel-0":print(label,": ",curb_cuts," drive(s), zebra clearance ",snappedf(smallest_gap,.01)," m")
	smallest_gap=minf(prior,smallest_gap)
	var found:=false
	for index:int in survey.aprons.get(survey.page(center),[]):
		var line:=survey.paving[index]
		var profile:=survey.paving[index+1]
		if profile.y!=survey.SERVICE_YARD or absf(line.x-center.x)>.01 or absf(line.w-center.y-25.5)>.01:continue
		found=true
		check(profile.x>=(26. if place.kind=="dealer" else 20.),label+" blocked parking row")
		check_strip(terrain,index,label,center)
	check(found,label+" no parking apron")
	for side:float in [-1.,1.]:
		match place.kind:
			"fuel":
				check(entries.get(snappedf(side*9.45,.01),0.)>.9,label+" no market path")
			"clinic":
				check(entries.get(0.,0.)>1.3,label+" no lobby path")
			"dealer":
				check(entries.get(snappedf(side*4.73,.01),0.)>.9,label+" no showroom path")
	var gate:=Vector2(place.entrance[0],place.entrance[1])
	var drive:=nav.path(gate,center,true)
	var walk:=nav.path(gate,center,false)
	check(drive.size()>1 and walk.size()>1,label+" directions disconnected")
	if drive.size()>1 and walk.size()>1:
		var car:=drive[-1]-center
		var feet:=walk[-1]-center
		match place.kind:
			"fuel":
				check(absf(absf(car.x)-3.7)<.01 and absf(car.y)<.01,label+" routed onto pump island")
				check(feet.distance_to(Vector2(0.,12.8))<.01,label+" missed market counter")
				check(walk[-2].distance_to(center+Vector2(0.,7.25))<.01,label+" through shop window")
			"clinic":
				check(absf(car.x)>14. and car.y>11.,label+" clinic parking")
				check(feet.length()<.01,label+" clinic lobby")
			"dealer":
				check(car.distance_to(Vector2(0.,18.5))<.01,label+" service lift")
				check(feet.distance_to(Vector2(3.55,-3.09))<2.1 and feet.y<-3.4,label+" kiosk")
		nav.advance(gate,center,true)
		check(nav.line==drive,label+" guide differs from driving preview")
		nav.advance(gate,center,false)
		check(nav.line==walk,label+" guide still driving after exit")
		var exit_at:=drive[-1]+Vector2(1.55,0.)
		var local:=nav.path(exit_at,center,false)
		check(local.size()>1 and local[-1]==walk[-1],label+" lost route to desk")
		for p:Vector2 in local:check(not survey.inside_road(p,8.),label+" sent driver back to street")
	sites+=1

func _initialize() -> void:
	var folder:=OS.get_cmdline_user_args()[0]
	var count:=0
	var paint:=ShaderMaterial.new()
	paint.shader=preload("res://scripts/commute_surface.gdshader")
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".json"):continue
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(file)))
		var terrain:=Terrain.new()
		terrain.configure(data,data.trip,paint)
		var nav:=Directions.new()
		nav.setup(terrain,data)
		for place:Dictionary in data.services+data.dealers:check_site(terrain,place,nav)
		terrain.free()
		count+=1
	print("Checked ",count," regions, ",sites," service sites, ",drives," curb cuts, ",walks," walks. Minimum crossing clearance ",snappedf(smallest_gap,.01)," m. ",failures)
	quit(int(count!=13 or sites==0 or not failures.is_empty()))

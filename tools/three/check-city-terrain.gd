extends SceneTree
## Run after generating the anonymous proposals with city-parcels.mjs.
## No camera or desktop interaction. Check actual streamed triangles.
const Terrain=preload("res://scripts/city_terrain.gd")
const Routes=preload("res://scripts/city_walk_routes.gd")
const Directions=preload("res://scripts/city_directions.gd")
const Video=preload("res://scripts/video_settings.gd")
const Radiance=Terrain.Radiance
var failures:=PackedStringArray()
var marked:=0
var deeds:=0
var venues:=0
var walks:=0
var drives:=0
var side_homes:=0

func check_access(survey:Terrain.Survey,lot:Dictionary) -> void:
	if lot.model=="plot":return
	var edge:=survey.home_walk(lot)
	var side:=float(lot.facing)
	var lateral:bool=lot.get("lateral",false)
	var porch:=Vector2(lot.centerX+Terrain.Survey.Facade.FRONT*side,edge.y) if lateral else Vector2(edge.x,lot.centerZ+Terrain.Survey.Facade.FRONT*side)
	if lateral:
		side_homes+=1
		var route:=Routes.home_path(lot)
		var stop:=Directions.property_stop(null,lot)
		var across:float=-lot.centerZ
		var sign_offset:=1. if fposmod(across,40.)<20. else -1.
		var door:=Vector2(lot.centerX,lot.centerZ-sign_offset*.8-side*.25)
		# The public side entrance to an apartment is 2.35 m across
		# from the front door and .85 m beyond the stair threshold.
		if lot.model=="studio":door-=Vector2(.65,2.35)*side
		check(route[0].distance_to(door)<.005 and route[-1].distance_to(Vector2(lot.road-side*10.,door.y))<.005,"Side-street approach "+lot.id)
		check(route[0].distance_to(Vector2(stop.x,stop.z))<.005,"Wrong navigation stop "+lot.id)
	var target:=survey.sidewalk(edge,8.25)
	check(target.is_finite(),"No public walk at "+lot.id)
	var have_walk:=false
	var have_drive:=false
	var direction:=1. if fposmod(lot.x+lot.width*.5,40.)<20. else -1.
	var bay:=Vector2(lot.x+lot.width*.5+direction*8.,porch.y-side*.5)
	for at:Vector2 in [porch,bay]:
		for id:int in survey.aprons.get(survey.page(at),[]):
			var s:=survey.paving[id]
			var p:=Vector2(s.x,s.y)
			var q:=Vector2(s.z,s.w)
			if survey.paving[id+1].x<0.:
				if p.distance_squared_to(bay)<.0001:have_drive=true
			elif p.distance_squared_to(porch)<.0001 and Geometry2D.get_closest_point_to_segment(edge,p,q).distance_squared_to(edge)<.0001:
				have_walk=true
	check(have_walk,"Disconnected porch "+lot.id)
	walks+=1
	if lot.model=="house" and not lateral and lot.width>=21.1 and lot.get("hasGarage",true):
		check(have_drive,"Disconnected driveway "+lot.id)
		var driveway:=Vector2(bay.x,edge.y)
		var reaches_road:=false
		for id:int in survey.aprons.get(survey.page(driveway),[]):
			if survey.paving[id+1].x>=0.:continue
			var s:=survey.paving[id]
			var end:=Vector2(s.z,s.w)
			if Geometry2D.get_closest_point_to_segment(driveway,Vector2(s.x,s.y),end).distance_squared_to(driveway)<.0001 and survey.inside_road(end,6.):
				reaches_road=true
				break
		check(reaches_road,"No vehicle access "+lot.id)
		drives+=1
	else:check(not have_drive,"Spurious driveway "+lot.id)

func check_deed(terrain:Terrain,lot:Dictionary) -> void:
	var yard:=Terrain.lot_rect(lot)
	var pad:float=lot.padCm*.01
	for p:Vector2 in [yard.position,yard.end,Vector2(yard.position.x,yard.end.y),
			Vector2(yard.end.x,yard.position.y),yard.get_center()]:
		check(absf(terrain.height_at(p)-pad)<.001,"Uneven deed "+lot.get("id","commercial")+" at "+str(p))
	if lot.has("entrance"):
		var gate:=Vector2(lot.entrance[0],lot.entrance[1])
		check(terrain.road_distance(gate)<.02,"Missing driveway "+lot.get("id","commercial")+" at "+str(gate))
	deeds+=1

func _initialize() -> void:
	call_deferred("run")

func check(condition:bool,message:String) -> void:
	if not condition and failures.size()<20:failures.append(message)

func table_value(image:Image,id:int) -> Color:
	return image.get_pixel(id%Terrain.Survey.TEXELS,floori(float(id)/Terrain.Survey.TEXELS))

func check_surface(terrain:Terrain) -> void:
	var zones:ImageTexture=terrain.ground.get_shader_parameter("zoning")
	var segments:ImageTexture=terrain.ground.get_shader_parameter("terrain")
	var headers:=zones.get_image()
	var data:=segments.get_image()
	var survey:=terrain.survey
	check(headers.get_size()==survey.span and data.get_format()==Image.FORMAT_RGBAF,"Lost vector data")
	for i in range(0,survey.edges.size(),31):
		var e:Array=survey.edges[i]
		var a:=survey.nodes[e[0]]
		var b:=survey.nodes[e[1]]
		var p:=a.lerp(b,.37)
		var hit:=terrain.nearest_road(p)
		check(hit.distance<.003 and not terrain.water_at(p),"Missing street at "+str(p))
		var page:=headers.get_pixelv(survey.page(p))
		var found:=false
		for j in int(page.g)%Terrain.Survey.COUNT_BASE:
			var index:=int(page.r)+j*2
			var row:=table_value(data,index)
			if Vector2(row.r,row.g)!=a or Vector2(row.b,row.a)!=b:continue
			var marks:=table_value(data,index+1)
			check(Vector4(marks.r,marks.g,marks.b,marks.a)==survey.markings[i],"Incorrect road markings")
			if marks.b>=0. or marks.a>=0.:marked+=1
			found=true
		check(found,"Missing painted street at "+str(p))
	for id in range(0,survey.paving.size(),74):
		var walk:=survey.paving[id]
		var p:=Vector2(walk.x,walk.y).lerp(Vector2(walk.z,walk.w),.23)
		var h:=headers.get_pixelv(survey.page(p))
		var from:=int(h.r)+2*(int(h.g)%Terrain.Survey.COUNT_BASE)
		var found:=false
		for j in floori(h.g/Terrain.Survey.COUNT_BASE):
			var row:=table_value(data,from+j*2)
			if Vector4(row.r,row.g,row.b,row.a)==walk:
				var spec:=table_value(data,from+j*2+1)
				check(spec.r==survey.paving[id+1].x and spec.g==survey.paving[id+1].y,"Incorrect pavement width or destination")
				found=true
		check(found,"Missing walk or driveway at "+str(p))
	# Reconstruct the shader's page-local even/odd crossing from its exact
	# GPU data. Compare against the full survey ray on either side of banks.
	for i in range(0,survey.shore.size(),13):
		var line:=survey.shore[i]
		var a:=Vector2(line.x,line.y)
		var b:=Vector2(line.z,line.w)
		for gap:float in [-1.29,1.29]:
			var p:Vector2=a.lerp(b,.395)+a.direction_to(b).orthogonal()*gap
			var key:=survey.page(p)
			if not Rect2i(Vector2i.ZERO,survey.span).has_point(key):continue
			if terrain.road_distance(p)<=10.:continue
			var h:=headers.get_pixelv(key)
			var wet:=h.a<0.
			var anchor:=Vector2(key)*survey.PAGE+survey.ANCHOR+survey.origin
			var ray:=p-anchor
			for j in int(-h.a-1. if h.a<0. else h.a):
				var s:=table_value(data,int(h.b)+j)
				var u:=Vector2(s.r,s.g)-anchor
				var v:=Vector2(s.b,s.a)-anchor
				if (ray.cross(u)>0.)!=(ray.cross(v)>0.):
					var t:=u.cross(v-u)/ray.cross(v-u)
					if t>0. and t<=1.:wet=not wet
			check(wet==terrain.water_at(p),"Mismatched shore at "+str(p))

func check_foundation() -> void:
	var home:={"mine":true,"foundation":{"x":80.,"z":35.},
		"snapshot":{"width":20,"height":32,"levels":[{}],"doors":[[],[],[8],[]]}}
	for side in [-1,1]:
		var lot:={"id":"turn","address":"Gate","model":"house","centerX":80.,"centerZ":35.,
			"facing":side,"sign":[80.+side*10.,35.],"lateral":true}
		var stop:=Directions.property_stop(null,lot,home)
		check(Vector2(stop.x,stop.z)==Vector2(80.+side*8.,35.+side*.75),"Turned foundation door")
		lot.lateral=false
		stop=Directions.property_stop(null,lot,home)
		check(Vector2(stop.x,stop.z)==Vector2(80.-side*.75,35.+side*8.),"Original foundation door")

func check_island() -> void:
	var region:=Terrain.Survey.new()
	var network:={"nodes":[[30,1],[78,103],[201,55]],"edges":[[0,1,3,1,0],[1,2,2,0,0]],
		"water":[[[[15,10],[227,10],[227,151],[15,151]],[[120,36],[152,36],[152,54],[120,54]]]]}
	region.setup(network,{"waterBeyondM":640,"outlets":[]})
	var mask:=region.water_image(4.)
	for p:Vector2 in [Vector2(130,42),Vector2(160,140),Vector2(206,110),Vector2(258,102)]:
		var water:=p.x>150. and p.x<220.
		check(region.water_at(p)==water and (mask.get_pixelv(Vector2i((p-region.origin)/4.)).a>.5)==water,"Island "+str(p))
	var center:=Vector2(54,52)
	var across:=Vector2(48,102).normalized().orthogonal()
	check(not region.water_at(center+9.98*across) and region.water_at(center+10.02*across),"Bridge width")
	check(region.nearest_road(Vector2(160,140)).distance>20.,"Ghost grid road")
	check(region.nearest_road(Vector2(8000,6000)).edge==1,"Distant nearest road")
	check(region.edges_near(center,3.)==[0],"Local street lookup")

func building(terrain:Terrain,x:float,level:float) -> Node3D:
	var block:=Node3D.new()
	block.position=Vector3(x,level,12.)
	terrain.add_child(block)
	var batch:=MultiMeshInstance3D.new()
	block.add_child(batch)
	Radiance.register(batch,[[Transform3D(Basis.from_scale(Vector3(6.,4.,8.)),Vector3.UP*2.),Color("7b282811")]])
	terrain.register_block(block)
	return block

func check_light(terrain:Terrain,paint:ShaderMaterial) -> void:
	var sky:=Terrain.Weather.new()
	sky.setup(Environment.new())
	sky._sample({"localTime":"08:00"})
	var sun:=DirectionalLight3D.new()
	terrain.install_sun(paint,sky,sun)
	var expected:=Color("fff0d4") if RenderingServer.get_current_rendering_method()=="forward_plus" else Color.BLACK
	check(sun.light_color==expected,"Directional light colour for the active renderer")
	check(sun.light_cull_mask==Radiance.LAYER and sun.basis.z.x>.45,"Sun mask and morning orientation")
	var one:=building(terrain,40.,-18.)
	var two:=building(terrain,56.,9.)
	var field:=terrain.lighting.light.field
	var at:=Vector2(40.,12.)
	for quality in 4:
		Video.values.shadows=quality
		Video.values.lighting=quality
		terrain.refresh(at)
		check(sun.shadow_enabled==(quality>0) and sun.directional_shadow_max_distance==[0.,38.,76.,112.][quality],"Shadow preset")
		for surface in [paint,terrain.ground]:
			check(surface.get_shader_parameter("atlas_lighting") and surface.get_shader_parameter("district_sun") and surface.get_shader_parameter("sun_maps")==sun.shadow_enabled,"City shadow binding")
			check(surface.get_shader_parameter("bounce_field")==field.texture and surface.get_shader_parameter("bounce_quality")==quality,"City bounce preset")
	var west:=Vector2i(62,19)
	var east:=Vector2i(66,19)
	var next:=Vector2i(89,19)
	check(field.map.get_pixelv(west).a>.4 and field.map.get_pixelv(east).a>.4,"Shadow across pages")
	check(terrain.lighting.levels.get_pixelv(east).r==-18. and terrain.lighting.levels.get_pixelv(next).r==9.,"Raised and below-datum buildings")
	one.free()
	field.last_upload=0
	sky._sample({"localTime":"16:00"})
	terrain.refresh(at)
	check(field.map.get_pixelv(east).a==0. and field.map.get_pixelv(next).a>.4,"Unloading leaves the next building's light intact")
	check(sun.basis.z.x<-.45 and sun.basis.z.is_equal_approx(paint.get_shader_parameter("sun")),"Sun follows afternoon sky")
	terrain.refresh(at+Vector2(800.,0.))
	check(field.map.get_pixelv(next).a==0.,"No distant shadow repeated at a new address")
	two.free()

func run() -> void:
	var material:=ShaderMaterial.new()
	material.shader=preload("res://scripts/commute_surface.gdshader")
	check(material.shader.get_shader_uniform_list().any(func(item):return item.name=="atlas_ground"),"Ground shader failed to compile")
	var dir:=ProjectSettings.globalize_path("res://../../run/city-elevation/proposals/")
	check_island()
	check_foundation()
	var total:=0
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".route"):continue
		var project:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir+file.get_basename()+".json"))
		var trip:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir+file))
		var terrain:=Terrain.new()
		root.add_child(terrain)
		# Proposals omit the server's room anchor. Reconstruct it for the
		# commissioned client so this exercises the complete door-to-road run.
		for lot:Dictionary in project.ordinary:
			var lateral:bool=lot.get("lateral",false)
			var edge:float=lot.road-lot.facing*10.
			var anchor:float=edge-lot.facing*lot.get("setback",7. if lot.model=="studio" else 11.)
			lot.centerX=anchor if lateral else lot.x+lot.width*.5
			lot.centerZ=lot.z+lot.depth*.5 if lateral else anchor
			lot.address=lot.id
		terrain.configure(project,trip,material)
		check_surface(terrain)
		for lot:Dictionary in project.ordinary:check_access(terrain.survey,lot)
		for venue in project.venues:
			var access:Dictionary=venue.access
			var entrance:Array=access.path[-1]
			var door:=Vector2(entrance[0],entrance[1])
			var gate:=terrain.survey.sidewalk(door,8.25)
			check(gate!=Vector2.INF and terrain.survey.inside_road(gate,8.3),"No public path at "+str(door))
			var commercial:=false
			for index:int in terrain.survey.aprons.get(terrain.survey.page(door),[]):
				var strip:=terrain.survey.paving[index]
				var info:=terrain.survey.paving[index+1]
				var closest:=Geometry2D.get_closest_point_to_segment(door,Vector2(strip.x,strip.y),Vector2(strip.z,strip.w))
				if closest.distance_squared_to(door)<.0001 and info.y==int(venue.venue.cell)+1 and info.x>0.:
					commercial=true
					break
			check(commercial,"Unbound court path "+str(door))
			var driveway:=Vector2(access.driveway[0],access.driveway[1])
			check(terrain.survey.inside_road(driveway,.02),"Missing driveway at "+str(driveway))
			venues+=1
		for pad in project.pads:check_deed(terrain,pad)
		check(terrain.ground.shader==material.shader and terrain.ground.get_shader_parameter("atlas_ground") and terrain.ground.get_shader_parameter("ground"),"Shared surface "+file)
		var parcels:Array=project.lots+project.belt.lots+[trip.unit]
		for lot in project.ordinary:check_deed(terrain,lot)
		for lot in parcels:
			var rect:=Terrain.lot_rect(lot)
			for at in [rect.position,rect.end,Vector2(rect.end.x,rect.position.y),Vector2(rect.position.x,rect.end.y),
					rect.get_center(),rect.position+rect.size*Vector2(.13,.81)]:
				check(absf(terrain.height_at(at)-lot.padCm*.01)<.001,"Pad height "+lot.id+" at "+str(at))
				check(not terrain.water_at(at),"Wet deed "+lot.id+" at "+str(at))
		for lot in project.lots:
			var gate:=Vector2(lot.entrance[0],lot.entrance[1])
			var center:=Terrain.lot_rect(lot).get_center()
			for i in 65:
				for side:float in [-8.,0.,8.]:
					var pos:=center.lerp(gate,i/64.)+Vector2(side,0.)
					check(absf(terrain.height_at(pos)-lot.padCm*.01)<.001,"Sloping drive "+lot.id+" "+str(pos))
		for i in range(1,trip.route.size()):
			var a:Array=trip.route[i-1]
			var b:Array=trip.route[i]
			var start:=Vector2(a[0],a[1])
			var finish:=Vector2(b[0],b[1])
			for n in 41:
				var waypoint:=start.lerp(finish,n*.025)
				check(terrain.road_distance(waypoint)<.01,"Missing road "+file+" "+str(waypoint))
				check(not terrain.water_at(waypoint),"Submerged road "+file+" "+str(waypoint))
		var outward:=(terrain.beach-terrain.turn).normalized()
		check(not terrain.water_at(terrain.beach+outward*36.) and terrain.water_at(terrain.beach+outward*41.),"Coastal path "+file)
		for outlet in project.belt.outlets:
			var p:=Vector2((outlet.start+outlet.end)*.5,-300.)
			match outlet.side:
				"south":p.y=Terrain.SIZE.y+300.
				"east":p=Vector2(Terrain.SIZE.x+300.,p.x)
				"west":p=Vector2(-300.,p.x)
			check(terrain.water_at(p),"Missing inlet "+file+" "+str(p))
		if total==0:
			check_light(terrain,material)
			var pad:=Rect2(Vector2(-546.5,-537.3),Vector2(83.,82.))
			terrain.add_pad(pad,12.5)
			var at:=pad.get_center()
			terrain.refresh(at)
			var key:=Terrain.tile_at(at)
			var tile:MeshInstance3D=terrain.tiles[key]
			terrain.refresh(at+Vector2.RIGHT*160.)
			check(tile==terrain.tiles[key] and terrain.tiles.size()==49,"Keep overlapping tiles")
			var arrays:Array=tile.mesh.surface_get_arrays(0)
			var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			for i in range(0,indices.size(),3):
				var a:=points[indices[i]]
				var b:=points[indices[i+1]]
				var c:=points[indices[i+2]]
				var mid:=(a+b+c)/3.
				check((c-a).cross(b-a).y>0.,"Ground winding")
				check(absf(terrain.height_at(Vector2(mid.x,mid.z))-mid.y)<.002,"Surface mismatch "+str(mid))
			check(is_equal_approx(terrain.height_at(at),12.5),"Restaurant foundation")
			check(terrain.paved_around(at),"Loaded neighbourhood")
			terrain.refresh(terrain.beach,true)
			check(not terrain.paved_around(terrain.beach) and terrain.jobs.size()<=2,"A distant tow should queue the terrain")
			var previous:=terrain.tiles.size()
			for i in 180:
				await process_frame
				terrain.refresh(terrain.beach,true)
				check(terrain.tiles.size()<=previous+1,"Publish at most one terrain mesh per frame")
				previous=terrain.tiles.size()
				if terrain.paved_around(terrain.beach):break
			check(terrain.paved_around(terrain.beach) and terrain.waiting.size()>0,"Reveal the nearby terrain before the horizon")
			terrain.refresh(terrain.beach)
			check(terrain.tiles.size()==49 and not terrain.tiles.has(key) and not is_instance_valid(tile),"Release unloaded blocks")
		total+=1
		terrain.free()
		await process_frame
	check(total==13,"Generate all 13 route proposals first")
	check(marked>0,"No marked crossings")
	print("City terrain ",total," regions, ",deeds," full deeds, ",walks," walks (",side_homes," sideways), ",drives," drives, ",venues," venues, ",marked," sampled streets with crossings ",failures)
	quit(int(not failures.is_empty()))

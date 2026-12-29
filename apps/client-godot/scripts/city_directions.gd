extends RefCounted
## The phone, the dashboard and the walking guide use the same metric
## coordinates as the visible streets, including intermediate curve points.
const Terrain=preload("res://scripts/city_terrain.gd")
const Roads=preload("res://scripts/city_route_graph.gd")
const Grid=preload("res://scripts/district_grid.gd")
const Facade=preload("res://scripts/home_facade.gd")
const PIXEL_M:=4.
var ground:Terrain
var streets:=Roads.new()
var doorways:={}
var line:=PackedVector2Array()
var offset:=1
var last:=Vector2.INF
var target:=Vector2.INF
var target_driving:=false
var next_turn:Vector2
var caption:String
var region:String
var chart:ImageTexture
var estates:={}
var named_edges:={}

func setup(terrain:Terrain,project:Dictionary) -> void:
	ground=terrain
	region=project.region
	chart=null
	streets.setup(project.network,terrain.survey.nodes)
	line.clear()
	offset=1
	last=Vector2.INF
	target=Vector2.INF
	caption=""
	estates.clear()
	doorways.clear()
	named_edges.clear()
	for lot:Dictionary in project.lots+project.belt.lots+project.ordinary:
		if lot.has("sign"):doorways[Vector2(lot.sign[0],lot.sign[1])]=Vector2(lot.entrance[0],lot.entrance[1])
		var rect:=Terrain.lot_rect(lot)
		var first:=Terrain.tile_at(rect.position)
		var final:=Terrain.tile_at(rect.end)
		for z in range(first.y,final.y+1):
			for x in range(first.x,final.x+1):
				var key:=Vector2i(x,z)
				if not estates.has(key):estates[key]=[]
				estates[key].append(lot)
	for walk:Dictionary in project.walks:
		if not walk.access.path:continue
		var p:Array=walk.access.path[-1]
		var e:Array=walk.access.entrance
		doorways[Vector2(p[0],p[1])]=Vector2(e[0],e[1])

func prepare_map(project:Dictionary) -> void:
	if chart:return
	chart=ImageTexture.create_from_image(map_image(project))

func relief() -> Image:
	# Tint ridges and shade slopes facing away from the northwest. Sample
	# the terrain heights once per survey, never on a pan or zoom.
	var h:=ground.elevation
	var low:=h[0]
	var high:=h[0]
	for y in h:
		low=mini(low,y)
		high=maxi(high,y)
	var scale:=maxf(2000.,high-low)
	var grid:Vector2i=Terrain.CELLS+Vector2i.ONE
	var shade:=Image.create(grid.x,grid.y,false,Image.FORMAT_RGBA8)
	for z in grid.y:
		for x in grid.x:
			var i:int=x+z*grid.x
			var rise:=h[i+int(x<grid.x-1)]-h[i-int(x>0)]
			rise+=h[i+int(z<grid.y-1)*grid.x]-h[i-int(z>0)*grid.x]
			var light:=clampf(rise/580.+(h[i]-(high+low)*.5)/scale,-1.,1.)
			var tint:=Color("a4c398") if light>=0. else Color("061a30")
			tint.a=absf(light)*(.26 if light>=0. else .49)
			shade.set_pixel(x,z,tint)
	# Align filter centers with altitude samples, then crop the half-cell border.
	shade.resize(grid.x*Grid.SAMPLES,grid.y*Grid.SAMPLES,Image.INTERPOLATE_BILINEAR)
	return shade.get_region(Rect2i(Vector2i.ONE*(Grid.SAMPLES>>1),Terrain.CELLS*Grid.SAMPLES))

func map_image(_project:Dictionary) -> Image:
	# Reuse the park and land-use colours only. The old chart covered
	# 9,000 m vertically and baked in a coarse blue coastline. Remove that
	# layer before projecting the same polygons used by the water shader.
	var span:Vector2i=Terrain.CELLS*Grid.SAMPLES
	var bytes:=Marshalls.base64_to_raw(Grid.LAND_USE[region]).decompress(span.x*span.y*3,FileAccess.COMPRESSION_DEFLATE)
	for i in range(2,bytes.size(),3):
		if bytes[i]<=94:continue
		bytes[i-2]=32
		bytes[i-1]=65
		bytes[i]=79
	var core:=Image.create_from_data(span.x,span.y,false,Image.FORMAT_RGB8,bytes)
	var border:=roundi(ground.belt/PIXEL_M)
	var crop:=roundi(20./PIXEL_M)
	var size:=Vector2i(Terrain.SIZE/PIXEL_M)
	core.convert(Image.FORMAT_RGBA8)
	core.blend_rect(relief(),Rect2i(Vector2i.ZERO,span),Vector2i.ZERO)
	core.convert(Image.FORMAT_RGB8)
	core.resize(size.x,size.y+crop*2,Image.INTERPOLATE_BILINEAR)
	var mask:Image=ground.survey.water_image(PIXEL_M)
	var image:=Image.create(mask.get_width(),mask.get_height(),false,Image.FORMAT_RGB8)
	image.fill(Color("234a4d"))
	image.blit_rect(core,Rect2i(Vector2i(0,crop),size),Vector2i.ONE*border)
	var water:=Image.create(mask.get_width(),mask.get_height(),false,Image.FORMAT_RGB8)
	water.fill(Color("13698f"))
	image.blit_rect_mask(water,mask,Rect2i(Vector2i.ZERO,mask.get_size()),Vector2i.ZERO)
	return image

func street_name(a:Vector2,b:Vector2) -> String:
	var hit:Dictionary=ground.nearest_road(a.lerp(b,.5))
	if not hit or hit.distance>1.:return ""
	return streets.name_at(hit.edge)

# Index only on the first street query. The phone also accepts roads with
# no lots or public services, and sends the driver to the nearest sidewalk.
func street_results(term:String,source:Vector2,limit:=4) -> Array:
	if term.length()<2:return []
	if named_edges.is_empty():
		for i in streets.edges.size():
			var name:=streets.name_at(i)
			if not name:continue
			if not named_edges.has(name):named_edges[name]=[]
			named_edges[name].append(i)
	var matches:=[]
	for name:String in named_edges:
		if name.findn(term)<0:continue
		if name.nocasecmp_to(term)==0:
			matches=[name]
			break
		if matches.size()<limit:matches.append(name)
	var stops:=[]
	for name:String in matches:
		var best:=INF
		var stop:={}
		for i:int in named_edges[name]:
			var edge:Array=streets.edges[i]
			var a:=streets.nodes[edge[0]]
			var b:=streets.nodes[edge[1]]
			var tangent:=a.direction_to(b)
			var inset:=minf(13.,a.distance_to(b)*.5)
			var nearest:=a.lerp(b,.5)
			if inset==13. and a.distance_squared_to(b)>676.:
				nearest=Geometry2D.get_closest_point_to_segment(source,a+tangent*inset,b-tangent*inset)
			for p:Vector2 in [nearest,a.lerp(b,.5)]:
				for side:float in [-8.,8.]:
					var q:=p+side*tangent.orthogonal()
					var d:=source.distance_squared_to(q)
					if d>=best or ground.survey.inside_road(q,7.) or ground.water_at(q):continue
					var hit:=ground.nearest_road(q)
					if streets.name_at(hit.edge)!=name:continue
					best=d
					stop={"id":"street/"+str(i),"kind":"street","name":name,"x":q.x,"z":q.y}
		if stop:stops.append(stop)
	return stops

func _dry(a:Vector2,b:Vector2) -> bool:
	var n:=maxi(1,ceili(a.distance_to(b)/2.))
	for step in n+1:
		if ground.water_at(a.lerp(b,float(step)/n)):return false
	return true

func _append(path:PackedVector2Array,p:Vector2) -> void:
	if not path or path[-1]!=p:path.append(p)

static func _custom_entrance(lot:Dictionary,unit:Dictionary) -> Vector2:
	var center:=Vector2(unit.foundation.x,unit.foundation.z)
	var plan:Dictionary=unit.get("snapshot",{})
	if not plan.get("levels"):return center
	var size:=Vector2(plan.width,plan.height)
	var roadside:=Vector2(lot.sign[0],lot.sign[1])
	var level:Dictionary=plan.levels[0]
	var targets:=PackedVector2Array()
	# Shell spans also include unroofed fences. A real entrance must
	# lead under a roof, even on a lot with several detached buildings.
	for span in level.get("shell",[]):
		if span[4]!="door":continue
		var across:=Vector2.RIGHT if span[2] else Vector2.DOWN
		var mid:=Vector2(span[0],span[1])+across*.5
		var normal:=across.orthogonal()
		for rect in level.get("cover",[]):
			var roof:=Rect2(rect[0],rect[1],rect[2],rect[3])
			if roof.has_point(mid+normal*.5) or roof.has_point(mid-normal*.5):
				targets.append(mid)
				break
	var edges:Array=plan.get("doors",[])
	for edge in edges.size():
		for index in edges[edge]:
			var tile:=float(index)+.5
			targets.append([Vector2(tile,0),Vector2(size.x,tile),Vector2(tile,size.y),Vector2(0,tile)][edge])
	if not targets and plan.get("garage"):
		targets.append(Vector2(plan.garage.x+4,plan.garage.y))
	var best:=center
	var distance:=INF
	for tile in targets:
		var door_delta:Vector2=(tile-size*.5)*(.5*float(lot.facing))
		if lot.get("lateral",false):door_delta=Vector2(door_delta.y,-door_delta.x)
		var door:=center+door_delta
		if roadside.distance_squared_to(door)<distance:
			best=door
			distance=roadside.distance_squared_to(door)
	return best

static func property_stop(city,lot:Dictionary,unit:Dictionary={}) -> Dictionary:
	# A sale listing stays on the public verge. A visitor who has already
	# inspected it needs the actual entrance at the far end of the drive.
	var p:=Vector2(lot.centerX,lot.centerZ)
	if unit.get("foundation"):
		p=_custom_entrance(lot,unit)
	elif lot.model in ["studio","house"]:
		p=Terrain.Survey.home_porch(lot)
	elif lot.model=="manor":
		var place:Dictionary=city.parcels.make_place(city,lot,unit if unit else city.houses.manors[lot.variant],0,true)
		p.x+=Facade.entry_offset(place)
		p.y+=lot.facing*(Facade.front_z(place)+1.)
	var title:="My home" if unit.get("mine") else "Manor entrance" if lot.model=="manor" else "Home" if unit else "Building site"
	var stop:={"id":lot.id+"/gate","kind":"home","name":title,"address":lot.address,"x":p.x,"z":p.y}
	if unit.get("siteId") and (unit.get("mine") or unit.get("accessible")):stop.siteId=unit.siteId
	if lot.model=="studio" and unit.get("apartmentFloor",0)>0:
		stop.building=lot.id
		stop.apartmentFloor=int(unit.apartmentFloor)
		stop.name+="  ·  Unit %d01"%(stop.apartmentFloor+1)
	return stop

# A stop at the sale sign is complete at the kerb. For a private address
# use the physical landing, including the block transform on side streets.
# The same point on another floor never completes this route.
static func stair_guide(city,here:Vector2,stop:Dictionary) -> String:
	var block=city.active.get(stop.building)
	if not block:return ""
	var stair=block.apartments_by_id.get(stop.building)
	if not stair:return ""
	var q:Vector2=stair.local(city.flat(block.transform.affine_inverse()*city.world(here)))
	var floor_index:=int(stop.apartmentFloor)
	var rise:float=floor_index*Facade.STOREY+block.position.y-city.gallery
	var unit:="Unit %d01"%(floor_index+1)
	if absf(q.x)>stair.HALF+.12 or q.y>stair.END+.16:
		if here.distance_squared_to(Vector2(stop.x,stop.z))>9.:return ""
		return "%s    ·    Take the stairs to floor %d"%[unit,floor_index+1]
	if q.y<-.15:
		return "reached" if q.y>=-1. and absf(rise)<.24 else ""
	if absf(rise)<.24:
		return "reached" if absf(q.x)<.66 and q.y<=minf(stair.LAND,1.12) else "%s    ·    On this landing"%unit
	return "%s    ·    %s to floor %d"%[unit,"Upstairs" if rise>0. else "Downstairs",floor_index+1]

func _estate(p:Vector2) -> Dictionary:
	for lot:Dictionary in estates.get(Terrain.tile_at(p),[]):
		if Terrain.lot_rect(lot).has_point(p):return lot
	return {}

func _approach(lot:Dictionary,p:Vector2) -> PackedVector2Array:
	if doorways.has(p):return PackedVector2Array([doorways[p],p])
	if not lot:return PackedVector2Array([p])
	var gate:=Vector2(lot.entrance[0],lot.entrance[1])
	var yard:=Terrain.lot_rect(lot)
	var result:=PackedVector2Array([gate])
	# Roads can be closer behind the house. Always enter via the street
	# frontage, then follow the private drive to the court or build pad.
	var point:=gate.clamp(yard.position,yard.end)
	if lot.get("model")=="manor":point=Vector2(lot.centerX,lot.centerZ+lot.facing*14.)
	elif lot.get("model") in ["studio","house"] and p.is_equal_approx(Terrain.Survey.home_porch(lot)):
		point=Terrain.Survey.home_walk(lot)
		var curb:=ground.survey.sidewalk(point,8.25)
		if curb.is_finite():_append(result,curb)
	_append(result,point)
	_append(result,p)
	return result

# A Maps pin indicates the business. Its exact centre can be a concrete
# pump island, a waiting room or a car display. Follow the painted link
# to the actual destination for this mode of travel.
func _service_route(center:Vector2,driving:bool) -> PackedVector2Array:
	var gates:Dictionary=ground.survey.service_gates.get(center,{})
	var route:PackedVector2Array=gates.get("drive" if driving else "walk",PackedVector2Array())
	if not route:return route
	route=route.duplicate()
	var lane:=route[-1].x-center.x
	match gates.kind:
		"fuel":
			if driving:route.append(center+Vector2(lane,0.))
			else:
				route.append(center+Vector2(lane,7.25))
				route.append(center+Vector2(0.,7.25))
				route.append(center+Vector2(0.,12.8))
		"clinic":
			# The aisle leaves both customer parking rows accessible.
			route.append(center+Vector2(lane,13.2) if driving else center)
		"dealer":
			if driving:route.append(center+Vector2(0.,preload("res://scripts/dealer_lot.gd").REPAIR_Z-10.))
			else:route[-1].y=center.y-4.35
	return route

# Leaving the seat can change a Maps route from a pump to the till
# without moving the pin. Stay inside the forecourt on that last walk.
func _from_car(start:Vector2,center:Vector2,walk:PackedVector2Array) -> PackedVector2Array:
	var local:=start-center
	var x:=absf(local.x)
	var result:=PackedVector2Array([start])
	var kind:String=ground.survey.service_gates[center].kind
	var parking:=x>13.95 and x<20.8 and local.y>=-6.9 and local.y<=24.
	if kind=="fuel":
		var aisle:=x>1.15 and x<6.25 or x>8.5 and x<10.35
		if not parking and not (aisle and local.y>=-3.35 and local.y<=9.1):return PackedVector2Array()
		_append(result,Vector2(start.x,walk[-2].y))
		_append(result,walk[-2])
	elif kind=="clinic" and parking:
		_append(result,Vector2(start.x,center.y-6.))
		_append(result,center+Vector2(0.,-6.))
	elif kind=="dealer" and x<2.85 and local.y>=-3.35 and local.y<21.:
		_append(result,Vector2(start.x,walk[-1].y))
	else:return PackedVector2Array()
	_append(result,walk[-1])
	return result

func path(start:Vector2,end:Vector2,driving:=false) -> PackedVector2Array:
	if ground.water_at(start):
		var pier:=Terrain.Pier.deck(ground.piers,start)
		if not pier:return PackedVector2Array()
		var beach_route:=path(Terrain.Pier.position(pier),end,driving)
		if beach_route:beach_route.insert(0,start)
		return beach_route
	var from:=_estate(start)
	var to:=_estate(end)
	if from and from==to and _dry(start,end):return PackedVector2Array([start,end])
	var departure:=_approach(from,start)
	var arrival:=_service_route(end,driving)
	if not arrival:arrival=_approach(to,end)
	elif not driving:
		var local:=_from_car(start,end,arrival)
		if local:return local
	var road:=_street_path(departure[0],arrival[0])
	if not road:return road
	departure.reverse()
	var result:=PackedVector2Array()
	for part:PackedVector2Array in [departure,road,arrival]:
		for i in part.size():
			if part!=road and i and not _dry(part[i-1],part[i]):return PackedVector2Array()
			_append(result,part[i])
	return result

func _street_hit(p:Vector2) -> Dictionary:
	var hit:Dictionary=ground.nearest_road(p)
	if not hit or hit.edge<0:return {}
	# Frontage coordinates are rounded to centimetres in the survey.
	# Avoid phantom turns across a few millimetres of rounding error.
	if hit.distance<.01:
		hit.pos=p
		return hit
	if _dry(p,hit.pos):return hit
	# Across a narrow inlet the closest centre line can be on the wrong
	# bank. Try streets reachable on foot without cutting across water.
	var best:Dictionary={}
	var radius:=maxf(200.,float(hit.distance)*2.)
	var distance:=radius*radius
	for index:int in ground.survey.edges_near(p,radius):
		var edge:Array=streets.edges[index]
		var q:=Geometry2D.get_closest_point_to_segment(p,streets.nodes[int(edge[0])],streets.nodes[int(edge[1])])
		var d:=p.distance_squared_to(q)
		if d>=distance or not _dry(p,q):continue
		best={"pos":q,"edge":index}
		distance=d
	return best

func _street_path(start:Vector2,end:Vector2) -> PackedVector2Array:
	var result:=PackedVector2Array()
	if ground.water_at(end) or ground.water_at(start):return result
	var route:=streets.route(_street_hit(start),_street_hit(end))
	if not route:return result
	_append(result,start)
	for p in route:_append(result,p)
	_append(result,end)
	return result

static func distance(meters:float) -> String:
	return "%.1f km"%(meters*.001) if meters>=1000. else "%d m"%roundi(meters)

static func length(path_points:PackedVector2Array) -> float:
	var meters:=0.
	for i in range(1,path_points.size()):meters+=path_points[i-1].distance_to(path_points[i])
	return meters

func advance(here:Vector2,goal:Vector2,driving:=false) -> void:
	var same:=goal==target and target_driving==driving
	if same and here.distance_squared_to(last)<1.:return
	last=here
	# Match progress to a segment, not a radius around the next bend.
	# With close shape points a radius can consume an entire hairpin.
	var error:=INF
	if same and line.size()>1:
		var best:=offset
		for i in range(maxi(1,offset-4),mini(offset+5,line.size())):
			var q:=Geometry2D.get_closest_point_to_segment(here,line[i-1],line[i])
			var d:=here.distance_squared_to(q)
			if d<=error:
				best=i
				error=d
		offset=best
	if error>12.*12.:
		target=goal
		target_driving=driving
		line=path(here,goal,driving)
		offset=1
	if line.size()<2:
		caption="Arrived" if line else "No connected road to this stop"
		return
	while offset+1<line.size() and here.distance_squared_to(line[offset])<1.:offset+=1
	next_turn=line[offset]
	var remaining:=here.distance_to(next_turn)
	var instruction:=""
	for i in range(offset,line.size()-1):
		var next:=line[i+1]
		var turn:=(line[i]-line[i-1]).angle_to(next-line[i])
		if absf(turn)<.5:
			remaining+=line[i].distance_to(next)
			continue
		var road:=street_name(line[i],next)
		if i==line.size()-2 and next.distance_to(line[i])<28. and not road:
			instruction="On your right" if turn>0. else "On your left"
		else:
			instruction="Turn right" if turn>0. else "Turn left"
			if absf(turn)>2.75:instruction="Turn around"
			if road:instruction+=" onto "+road
		break
	caption=distance(remaining)+("  ·  "+instruction if instruction else "")

func guide(here:Vector2,yaw:float,stop:Dictionary,driving:=false) -> String:
	var goal:=Vector2(stop.x,stop.z)
	advance(here,goal,driving)
	if line.size()<2:
		if not stop.get("apartmentFloor"):return caption
		var unit:="Unit %d01"%(stop.apartmentFloor+1)
		return "%s    ·    %s"%[unit,caption if not line else "At the entrance"]
	var angle:=Vector2.UP.rotated(-yaw).angle_to(next_turn-here)
	var arrow:String=["↑","↗","→","↘","↓","↙","←","↖"][posmod(roundi(angle*4./PI),8)]
	var label:String=stop.get("address","")
	if not label:label=stop.name
	if stop.get("apartmentFloor"):label+="    ·    Unit %d01"%(stop.apartmentFloor+1)
	return "%s    %s    ·    %s"%[arrow,caption,label]

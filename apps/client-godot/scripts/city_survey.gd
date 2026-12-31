extends RefCounted
## Metric centrelines and closed shore rings. Each lookup page contains the
## actual line segments that touch it, including a margin for the sidewalk
## or beach. Page boundaries never determine a road or a shoreline.
const SIZE:=Vector2(12000.,8960.)
const PAGE:=32.
const TEXELS:=1024
const ANCHOR:=Vector2(16.125,15.875)
const MARGIN:=12.
const CROSSING:=13.
const BAY_OFFSET:=5.4
const Facade=preload("res://scripts/home_facade.gd")
const COUNT_BASE:=1024
var belt:float
var origin:Vector2
var span:Vector2i
var nodes:=PackedVector2Array()
var edges:Array
var incident:Array=[]
var streets:={}
var banks:={}
var rows:={}
var shore:Array[Vector4]=[]
var markings:Array[Vector4]=[]
var aprons:={}
var service_gates:={}
var paving:=PackedVector4Array()
# Continuous hardscape fills the service lanes and courtyards between
# buildings. A single filtered texel covers 16 m, shared by every tile.
const COVER_STEP:=16.
var cover:=Image.create(750,560,false,Image.FORMAT_R8)

# Match the linear, edge-clamped city_cover lookup in city_surface.
# This only samples the continuous paving between individual deeds.
func hardscape(p:Vector2) -> bool:
	if p.x<=0. or p.y<=0. or p.x>=SIZE.x or p.y>=SIZE.y:return false
	var limit:=cover.get_size()-Vector2i.ONE
	var px:=(p/COVER_STEP-Vector2(.5,.5)).clamp(Vector2.ZERO,Vector2(limit))
	var a:=Vector2i(px)
	var b:=(a+Vector2i.ONE).min(limit)
	var u:=px.x-a.x
	var north:=lerpf(cover.get_pixel(a.x,a.y).r,cover.get_pixel(b.x,a.y).r,u)
	var south:=lerpf(cover.get_pixel(a.x,b.y).r,cover.get_pixel(b.x,b.y).r,u)
	return lerpf(north,south,px.y-a.y)>.52

func setup(network:Dictionary,coast:Dictionary,sites:Array=[]) -> void:
	belt=coast.waterBeyondM
	origin=-Vector2.ONE*belt
	span=Vector2i(((SIZE-2.*origin)/PAGE).ceil())
	edges=network.edges
	for p:Array in network.nodes:
		nodes.append(Vector2(p[0],p[1]))
		incident.append([])
	for i in edges.size():
		var e:Array=edges[i]
		incident[e[0]].append(i)
		incident[e[1]].append(i)
		index_line(streets,i,nodes[e[0]],nodes[e[1]],MARGIN)
	paint_lines()
	for pad:Dictionary in sites:
		if pad.has("entrance"):mark_access(Vector2(pad.entrance[0],pad.entrance[1]))
	for polygon:Array in network.water:
		for ring:Array in polygon:
			var points:=PackedVector2Array()
			for p:Array in ring:points.append(Vector2(p[0],p[1]))
			add_ring(points)
	for outlet:Dictionary in coast.outlets:
		var a:=Vector2(outlet.start,-belt)
		var b:=Vector2(outlet.end,0.)
		match outlet.side:
			"south":a.y=SIZE.y;b.y=SIZE.y+belt
			"west":a=Vector2(-belt,outlet.start);b=Vector2(0.,outlet.end)
			"east":a=Vector2(SIZE.x,outlet.start);b=Vector2(SIZE.x+belt,outlet.end)
		add_ring(PackedVector2Array([a,Vector2(a.x,b.y),b,Vector2(b.x,a.y)]))

func page(p:Vector2) -> Vector2i:
	return Vector2i(((p-origin)/PAGE).floor())

func index_line(table:Dictionary,id:int,a:Vector2,b:Vector2,margin:float) -> void:
	var first:=page(a.min(b)-Vector2.ONE*margin).max(Vector2i.ZERO)
	var last:=page(a.max(b)+Vector2.ONE*margin).min(span-Vector2i.ONE)
	# Bound long oblique bridges to their strip instead of indexing an
	# entire bay. A horizontal row only sees its own section of the line.
	for z in range(first.y,last.y+1):
		var left:=first.x
		var right:=last.x
		if right-left>3 and absf(b.y-a.y)>PAGE:
			var y:float=origin.y+z*PAGE
			var x0:=lerpf(a.x,b.x,clampf((y-margin-a.y)/(b.y-a.y),0.,1.))
			var x1:=lerpf(a.x,b.x,clampf((y+PAGE+margin-a.y)/(b.y-a.y),0.,1.))
			left=maxi(left,floori((minf(x0,x1)-margin-origin.x)/PAGE))
			right=mini(right,floori((maxf(x0,x1)+margin-origin.x)/PAGE))
		for x in range(left,right+1):
			var key:=Vector2i(x,z)
			if not table.has(key):table[key]=[]
			table[key].append(id)

func add_ring(points:PackedVector2Array) -> void:
	for i in points.size():
		var a:=points[i-1]
		var b:=points[i]
		if a==b:continue
		var id:=shore.size()
		shore.append(Vector4(a.x,a.y,b.x,b.y))
		index_line(banks,id,a,b,4.)
		if a.y==b.y:continue
		for z in range(page(a.min(b)).y,page(a.max(b)).y+1):
			if not rows.has(z):rows[z]=[]
			rows[z].append(id)

func paint_lines() -> void:
	# A bend carries the paving joints and lane dash phase around the
	# corner. Start new runs at real intersections, then handle closed loops.
	markings.resize(edges.size())
	var painted:=PackedByteArray()
	painted.resize(edges.size())
	for pass_index in 2:
		for start in nodes.size():
			if pass_index==0 and incident[start].size()==2:continue
			for initial:int in incident[start]:
				var id:=initial
				var source:=start
				var along:=0.
				while not painted[id]:
					painted[id]=1
					var e:Array=edges[id]
					var a:int=e[0]
					var b:int=e[1]
					var length:=nodes[a].distance_to(nodes[b])
					var junction_a:bool=incident[a].size()>=3
					var junction_b:bool=incident[b].size()>=3
					var flags:=int(e[2]) | (int(e[3])<<3) | (int(junction_a)<<4) | (int(junction_b)<<5) | (int(a!=source)<<6)
					var first:=-100.
					var last:=-100.
					if junction_a!=junction_b and length>=CROSSING+5.:
						# An intermediate vertex on a bend isn't another
						# junction. Reserve space for one zebra, not two.
						if junction_a:first=CROSSING
						else:last=length-CROSSING
					elif junction_a and junction_b and length>=2.*CROSSING and length<2.*CROSSING+5.:
						first=length*.5
					elif length>=2.*CROSSING+5.:
						if junction_a:first=CROSSING
						if junction_b:last=length-CROSSING
						if not junction_a and not junction_b and length>48.:first=length*.5
					markings[id]=Vector4(fposmod(along,4.),flags,first,last)
					along+=length
					source=b if source==a else a
					if incident[source].size()!=2:break
					id=incident[source][int(incident[source][0]==id)]

func mark_access(entrance:Vector2) -> void:
	# A public site also needs a way across mid-block. Replace its nearer
	# generic zebra, keeping away from turn mouths and any second crossing.
	var hit:=nearest_road(entrance)
	if hit.distance>1.:return
	var e:Array=edges[hit.edge]
	var length:=nodes[e[0]].distance_to(nodes[e[1]])
	if length<2.*CROSSING:return
	var m:=markings[hit.edge]
	var offset:=clampf(nodes[e[0]].distance_to(hit.pos),CROSSING,length-CROSSING)
	if m.z<0. or absf(m.z-offset)<absf(m.w-offset):m.z=offset
	else:m.w=offset
	if absf(m.z-m.w)<5.:m.w=-100.
	markings[hit.edge]=m

func edges_near(p:Vector2,radius:float) -> Array[int]:
	var first:=page(p-Vector2.ONE*radius).max(Vector2i.ZERO)
	var last:=page(p+Vector2.ONE*radius).min(span-Vector2i.ONE)
	var found:={}
	var result:Array[int]=[]
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			for id:int in streets.get(Vector2i(x,z),[]):
				if found.has(id):continue
				found[id]=true
				var e:Array=edges[id]
				var point:=Geometry2D.get_closest_point_to_segment(p,nodes[e[0]],nodes[e[1]])
				if p.distance_squared_to(point)<=radius*radius:result.append(id)
	return result

# Match occupiedCurbs in city-ground.ts. Use the live property roster,
# including private apartments, without referring to player identities.
static func occupied_curbs(city) -> Array[Dictionary]:
	var fronts:Array[Dictionary]=[]
	var seen:={}
	for home:Dictionary in city.homes:
		var lot:=int(home.lot)
		if not seen.has(lot) and city.parcels.has(lot):
			seen[lot]=true
			fronts.append(city.parcels[lot])
	var project:Dictionary=city.district.project
	for walk:Dictionary in project.walks:
		if not walk.get("restaurantId"):continue
		var cell:=int(walk.venue.cell)
		if cell>=0 and cell<project.pads.size():fronts.append(project.pads[cell])
	# Clinics, dealers and Relay share a 54 m service frontage, even
	# where a narrow driveway only occupies one end of the pad.
	for site:Dictionary in project.get("facilities",[]):
		fronts.append({"x":site.x-27.,"z":site.z-10.,"width":54.,"depth":36.,"entrance":site.entrance})
	return fronts

static func blocks_frontage(fronts:Array[Dictionary],point:Vector2,outward:Vector2) -> bool:
	for site:Dictionary in fronts:
		var lateral:bool=site.get("lateral",false) or site.get("side","") in ["east","west"]
		var first:float=site.z if lateral else site.x
		var breadth:float=site.depth if lateral else site.width
		var along:=point.y if lateral else point.x
		if along<first-3. or along>first+breadth+3.:continue
		var base:float=site.x if lateral else site.z
		var depth:float=site.width if lateral else site.depth
		var road:float=site.entrance[0 if lateral else 1]
		var facing:=1. if road>base+depth*.5 else -1.
		if (outward.x if lateral else outward.y)*facing>-.5:continue
		var edge:=base+(depth if facing>0. else 0.)
		var away:=((point.x if lateral else point.y)-edge)*facing
		if away>=-3. and away<=absf(road-edge)+5.:return true
	return false

# Keep these dimensions in sync with streetParking and atlas_surface.
# Search once when planning the last approach, never during driving.
func curb_bay(edge:int,goal:Vector2,outward:Vector2,car,heading:Vector2,start:Vector2,fronts:Array[Dictionary]) -> Vector2:
	var e:Array=edges[edge]
	if e[2]>=5 or e[3]:return Vector2.INF
	var a:=nodes[e[0]]
	var b:=nodes[e[1]]
	var axis:=a.direction_to(b)
	var marks:=markings[edge]
	var at:=11.
	var best:=Vector2.INF
	var distance:=42.
	while at<=a.distance_to(b)-11.:
		var center:=a+axis*at+outward*BAY_OFFSET
		var allowed:=minf(absf(at-marks.z),absf(at-marks.w))>=4.8
		at+=6.4
		if not allowed or center.distance_to(goal)>=distance or (center-start).dot(heading)<8.:continue
		for id:int in streets.get(page(center),[]):
			if id==edge:continue
			var other:Array=edges[id]
			if Geometry2D.get_closest_point_to_segment(center,nodes[other[0]],nodes[other[1]]).distance_squared_to(center)<81.:
				allowed=false
				break
		for id:int in aprons.get(page(center),[]):
			if paving[id+1].x>=0.:continue
			var drive:=paving[id]
			if Geometry2D.get_closest_point_to_segment(center,Vector2(drive.x,drive.y),Vector2(drive.z,drive.w)).distance_to(center)<absf(paving[id+1].x)+2.9:
				allowed=false
				break
		if allowed and not blocks_frontage(fronts,center,outward) and car.free_space(center,heading):
			best=center
			distance=center.distance_to(goal)
	return best

func nearest_road(p:Vector2) -> Dictionary:
	var best:=-1
	var pos:=p
	var d2:=INF
	var candidates:Array=streets.get(page(p),[])
	var range_m:=MARGIN
	while true:
		for id:int in candidates:
			var e:Array=edges[id]
			var point:=Geometry2D.get_closest_point_to_segment(p,nodes[e[0]],nodes[e[1]])
			var gap:=p.distance_squared_to(point)
			if gap<d2 or gap==d2 and id<best:
				best=id
				pos=point
				d2=gap
		if d2<=range_m*range_m or edges.is_empty() or range_m>p.length()+SIZE.length()+belt*2.:break
		range_m=maxf(range_m*3.,p.distance_to(p.clamp(origin,SIZE-origin))+PAGE)
		candidates=edges_near(p,range_m)
	var direction:=Vector2.ZERO
	if best>=0:direction=nodes[edges[best][0]].direction_to(nodes[edges[best][1]])
	return {"edge":best,"pos":pos,"direction":direction,"distance":sqrt(d2)}

func hits(y:float) -> PackedFloat64Array:
	# Rings are disjoint. Even/odd fill preserves holes, islands and narrow
	# inlets. Horizontal edges are skipped and each vertex belongs to one end.
	# Keep sub-millimetre precision here. Rounding an intersection onto
	# a page anchor would invert that entire shoreline page.
	var result:=PackedFloat64Array()
	for id:int in rows.get(floori((y-origin.y)/PAGE),[]):
		var s:=shore[id]
		if (s.y>y)!=(s.w>y):result.append(lerpf(s.x,s.z,(y-s.y)/(s.w-s.y)))
	result.sort()
	return result

func inside_road(p:Vector2,radius:=10.) -> bool:
	# Bounded query within the local page margin, including end caps.
	for id:int in streets.get(page(p),[]):
		var e:Array=edges[id]
		var q:=Geometry2D.get_closest_point_to_segment(p,nodes[e[0]],nodes[e[1]])
		if p.distance_squared_to(q)<=radius*radius:return true
	return false

func water_at(p:Vector2) -> bool:
	if p!=p.clamp(origin,SIZE-origin):return true
	if inside_road(p):return false
	var wet:=false
	for id:int in rows.get(page(p).y,[]):
		var s:=shore[id]
		if (s.y>p.y)!=(s.w>p.y) and p.x<lerpf(s.x,s.z,(p.y-s.y)/(s.w-s.y)):wet=not wet
	return wet

func water_image(step_m:float) -> Image:
	# Cartography paints the road layer over this alpha mask. The same
	# scanline pass at the page pitch seeds the shader's vector fill.
	var count:=Vector2i(((SIZE-2.*origin)/step_m).ceil())
	var image:=Image.create(count.x,count.y,false,Image.FORMAT_LA8)
	image.fill(Color.TRANSPARENT)
	# Test the four quadrants of each chart pixel. A single centre
	# sample loses the thin tidal channels along Yucatan's coast.
	for z in count.y:
		for sub:float in [.25,.75]:
			var spans:=hits(origin.y+step_m*(z+sub))
			for i in range(1,spans.size(),2):
				var l:=ceili((spans[i-1]-origin.x)/step_m-.75)
				var r:=ceili((spans[i]-origin.x)/step_m-.25)
				if l<r:image.fill_rect(Rect2i(l,z,r-l,1),Color.WHITE)
	return image

# Gates and approach paths share their lateral offset with the actual
# threshold. Apartment stairs are open on the side of the ground landing.
static func home_walk(lot:Dictionary) -> Vector2:
	# Work in frontage coordinates just like the block. On side streets
	# local +Z faces east, local +X points north.
	var lateral:bool=lot.get("lateral",false)
	var local_x:float=-(lot.z+lot.depth*.5) if lateral else lot.x+lot.width*.5
	var place:={"x":local_x,"facing":lot.facing,"residential":true}
	var x:=local_x+Facade.entry_offset(place)
	if lot.model=="studio":x+=2.35*lot.facing
	var z:float=lot.road-lot.facing*10.
	return Vector2(z,-x) if lateral else Vector2(x,z)

static func home_threshold(lot:Dictionary,edge:Vector2) -> Vector2:
	var dx:float=lot.facing*Facade.FRONT
	if lot.get("lateral",false):return Vector2(lot.centerX+dx,edge.y)
	return Vector2(edge.x,lot.centerZ+dx)

static func home_porch(lot:Dictionary) -> Vector2:
	var threshold:=home_threshold(lot,home_walk(lot))
	var outward:=Vector2.RIGHT if lot.get("lateral",false) else Vector2.DOWN
	return threshold+outward*(.85 if lot.model=="studio" else 1.5)*lot.facing

func pave(a:Vector2,b:Vector2,width:float,court:=0,entrance:=Vector2.ZERO) -> void:
	if a.distance_squared_to(b)<.001:return
	index_line(aprons,paving.size(),a,b,absf(width)*.5+(6.4 if width<0. else .15))
	paving.append(Vector4(a.x,a.y,b.x,b.y))
	paving.append(Vector4(width*.5,court,entrance.x,entrance.y))

func sidewalk(entry:Vector2,offset:float) -> Vector2:
	# Follow the paved route itself to the sidewalk. The closest road
	# projection can cut across the adjoining garden on an oblique street.
	for id:int in aprons.get(page(entry),[]):
		if paving[id+1].x<0. or paving[id+1].y<0.:continue
		var s:=paving[id]
		var a:=Vector2(s.x,s.y)
		var b:=Vector2(s.z,s.w)
		if entry.distance_squared_to(Geometry2D.get_closest_point_to_segment(entry,a,b))>.001:continue
		if not inside_road(b,offset):continue
		a=entry
		for i in 11:
			var mid:=(a+b)*.5
			if inside_road(mid,offset):b=mid
			else:a=mid
		return b
	return Vector2.INF

func pave_home(a:Vector2,road:Vector2,width:float,plots:Dictionary,pitch:float,threshold:=Vector2.INF,lateral:=false,porch:=false) -> void:
	# Walk straight out to the angled street. If that would run across an
	# intervening deed, try the actual frontage point instead. The renderer
	# trims the path against the curved back edge of the public sidewalk.
	var radius:=absf(width)*.5
	var straight:=Vector2(road.x,a.y) if lateral else Vector2(a.x,road.y)
	var fixture:=Vector2(0.,Facade.PORCH_HEIGHT if width>0. else Facade.GARAGE_LAMP.y) if porch else Vector2.ZERO
	for b:Vector2 in [straight,road]:
		# A road may bend away from the axis of the front door. Do not
		# finish in grass or cut a driveway off in the middle of a walk.
		if not inside_road(b,5.5 if width<0. else 7.5):continue
		var clear:=true
		var bounds:=Rect2(a,Vector2.ZERO).expand(b).grow(radius)
		var first:=Vector2i((bounds.position/pitch).floor())
		var last:=Vector2i((bounds.end/pitch).floor())
		for z in range(first.y,last.y+1):
			for x in range(first.x,last.x+1):
				for pad:Dictionary in plots.get(Vector2i(x,z),[]):
					var yard:Rect2=pad.box
					if yard.grow(.005).has_point(a):continue
					if yard.intersects(bounds):
						clear=false
						break
		if not clear:continue
		if threshold.is_finite() and b==straight:
			pave(threshold,b,width,0,fixture)
		else:
			if threshold.is_finite():pave(threshold,a,width,0,fixture)
			pave(a,b,width)
		return
	if threshold.is_finite():pave(threshold,a,width,0,fixture)

# The survey reserves a 54 × 36 m north-facing pad. The clerk / dispenser
# anchor is 7 m inside it. Service aisles use the same terrain triangles as
# the tires, including the short slope between the level pad and the curb.
const SERVICE_YARD:=-3
const SERVICE_LINK:=Vector2(1.,0.)

static func _clear_access(box:Rect2,center:Vector2,plots:Dictionary,pitch:float) -> bool:
	var first:=Vector2i((box.position/pitch).floor())
	var last:=Vector2i((box.end/pitch).floor())
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			for pad:Dictionary in plots.get(Vector2i(x,z),[]):
				var other:Rect2=pad.box
				if other.intersects(box) and not other.has_point(center):return false
	return true

func _service_access(site:Dictionary,plots:Dictionary,pitch:float) -> void:
	if not site.has("entrance"):return
	var center:=Vector2(site.x,site.z)
	var dealer:bool=site.kind=="dealer"
	var reach:=26.2 if dealer else 20.8
	var front:=center-Vector2(0.,10.)
	var rear:=center+Vector2(0.,25.5)
	# The transverse lane allows turns to the outward-facing parking rows.
	# Pull it back inside the pad if a neighbour owns the narrow verge.
	if not _clear_access(Rect2(front-Vector2(reach,0.),Vector2(2.*reach,35.5)),center,plots,pitch):
		front.y=center.y-7.
	pave(front,rear,2.*reach,SERVICE_YARD)
	service_gates[center]=preload("res://scripts/service_access.gd").new(self,site,plots,pitch).build()

func frontage(project:Dictionary,plots:Dictionary,pitch:float) -> void:
	var japanese:bool=project.get("region","").begins_with("jp-")
	for site:Dictionary in project.get("services",[]):_service_access(site,plots,pitch)
	for site:Dictionary in project.get("dealers",[]):_service_access(site,plots,pitch)
	for lot:Dictionary in project.ordinary:
		# A field profile occupies only its own atlas pages. Negative court
		# IDs distinguish an unpaved swath from public and private paving.
		if lot.width>=65. and lot.depth>=65.:
			var x:float=lot.x+lot.width*.5
			var end:float=lot.z if lot.facing<0. else lot.z+lot.depth
			var start:float=lot.road-lot.facing*5.9
			pave(Vector2(x,start),Vector2(x,end-lot.facing*(lot.depth-.5)),lot.width-1.,-1)
		if lot.model=="plot":continue
		var edge:=home_walk(lot)
		if lot.get("paved",false):
			var radius:=3 if lot.get("tower",false) else 1
			var cell:=Vector2i(Vector2(lot.x+lot.width*.5,lot.z+lot.depth*.5)/COVER_STEP)
			var area:=Rect2i(cell-Vector2i.ONE*radius,Vector2i.ONE*(1+radius*2))
			cover.fill_rect(area.intersection(Rect2i(Vector2i.ZERO,cover.get_size())),Color.WHITE)
			# A flush forecourt meets the continuous footway, including on
			# a rotated pad. The road shader gives priority to public land.
			var lateral:bool=lot.get("lateral",false)
			var normal:Vector2=(Vector2.RIGHT if lateral else Vector2.DOWN)*lot.facing
			var center:=Vector2(lot.x+lot.width*.5,lot.z+lot.depth*.5)
			var reach:float=(lot.width if lateral else lot.depth)*.5
			var breadth:float=lot.depth if lateral else lot.width
			var begin:=center+normal*(reach+4.)
			var entrance:=Vector2.ZERO
			if japanese and lot.get("tower",false):
				# Reuse the spare half of the pavement record. The stair axis
				# and eave depth come from the same survey as the physical door.
				var local:=home_threshold(lot,edge)-begin
				entrance=Vector2((-normal).cross(local)-2.35,-normal.dot(local)-preload("res://scripts/city_tower_front.gd").FACE)
			pave(begin,center-normal*reach,breadth+.5,-2,entrance)
		var road:=Vector2(lot.entrance[0],lot.entrance[1])
		var threshold:=Vector2.INF
		if lot.has("centerZ"):
			threshold=home_threshold(lot,edge)
		pave_home(edge,road,1.65 if lot.model=="studio" else 1.82,plots,pitch,threshold,lot.get("lateral",false),lot.model=="house")
		if lot.model=="house" and not lot.get("lateral",false) and lot.width>=21.1 and lot.get("hasGarage",true):
			var place:={"x":lot.x+lot.width*.5,"facing":lot.facing,"residential":true}
			edge.x+=Facade.frontage_direction(place)*Facade.DRIVE-lot.facing*Facade.ENTRY_SHIFT
			if threshold.is_finite():
				threshold=Vector2(edge.x,threshold.y-lot.facing*(Facade.BAY_DEPTH-3.))
			pave_home(edge,road,-4.,plots,pitch,threshold,false,true)
	for venue:Dictionary in project.venues:
		# Keep the entire route graph available for navigation. Only paint
		# the commercial walk when its destination is present in the scene.
		var court:=int(venue.venue.cell)+1
		var access:Dictionary=venue.access
		var normal:=Vector2(access.doorNormal[0],access.doorNormal[1])
		var path:=PackedVector2Array()
		for point:Array in access.path:path.append(Vector2(point[0],point[1]))
		var road:=Vector2(access.entrance[0],access.entrance[1])
		var entry:=path[-1]-normal*2.
		pave(path[0]-normal*2.,Vector2(access.driveway[0],access.driveway[1]),-5.6,court)
		for i in range(1,path.size()):pave(path[i-1],path[i],2.2,court)
		var curb:=entry+normal*(road-entry).dot(normal)
		if inside_road(curb,8.):pave(entry,curb,2.2,court)
		else:
			pave(entry,path[-1],2.2,court)
			pave(path[-1],road,2.2,court)

func bind_surface(material:ShaderMaterial) -> void:
	# RGBA32F keeps metre coordinates and integer offsets exact. A fragment
	# only searches its page. No world-sized raster or per-road draw calls.
	var headers:=Image.create(span.x,span.y,false,Image.FORMAT_RGBAF)
	headers.fill(Color(0.,0.,0.,0.))
	for z in span.y:
		var spans:=hits(origin.y+PAGE*z+ANCHOR.y)
		for i in range(1,spans.size(),2):
			var l:=ceili((spans[i-1]-origin.x-ANCHOR.x)/PAGE)
			var r:=ceili((spans[i]-origin.x-ANCHOR.x)/PAGE)
			if l<r:headers.fill_rect(Rect2i(l,z,r-l,1),Color(0.,0.,0.,-1.))
	var table:=PackedVector4Array()
	var roads:=streets.duplicate()
	for key:Vector2i in aprons:
		if not roads.has(key):roads[key]=[]
	for key:Vector2i in roads:
		var header:=headers.get_pixelv(key)
		header.r=table.size()
		# Pack the two small counts in one exactly represented integer.
		header.g=roads[key].size()+COUNT_BASE*aprons.get(key,[]).size()
		headers.set_pixelv(key,header)
		for id:int in roads[key]:
			var e:Array=edges[id]
			var a:=nodes[e[0]]
			var b:=nodes[e[1]]
			table.append(Vector4(a.x,a.y,b.x,b.y))
			table.append(markings[id])
		for id:int in aprons.get(key,[]):
			table.append(paving[id])
			table.append(paving[id+1])
	for key:Vector2i in banks:
		var header:=headers.get_pixelv(key)
		header.b=table.size()
		header.a=-1.-banks[key].size() if header.a<0. else banks[key].size()
		headers.set_pixelv(key,header)
		for id:int in banks[key]:table.append(shore[id])
	var lines:=maxi(1,ceili(float(table.size())/TEXELS))
	table.resize(TEXELS*lines)
	var source:=Image.create_from_data(TEXELS,lines,false,Image.FORMAT_RGBAF,table.to_byte_array())
	material.set_shader_parameter("zoning",ImageTexture.create_from_image(headers))
	material.set_shader_parameter("city_cover",ImageTexture.create_from_image(cover))
	material.set_shader_parameter("terrain",ImageTexture.create_from_image(source))

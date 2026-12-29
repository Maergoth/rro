extends RefCounted
## Street furniture on mapped, built-up roads. The post, its kerb footprint
## and its light share one position and retire with the surrounding block.
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const OFFSET:=6.43
const SIZE:=640
const PITCH:=1.25
const HALF:=SIZE*PITCH*.5
const FOOT:=.32
const IRON:="283749"+Tag.METAL
const COLLAR:="ad8051"+Tag.BRUSHED
const GLASS:="ffe2a2"+Tag.LAMP

static func clear(survey,p:Vector2,edge:int) -> bool:
	if not survey.hardscape(p):return false
	var cell:Vector2i=survey.page(p)
	# Keep junctions, recessed approaches and vehicle gates clear. Short
	# consecutive segments may be collinear. Their end caps count too.
	for id:int in survey.streets.get(cell,[]):
		if id==edge:continue
		var pair:Array=survey.edges[id]
		var q:=Geometry2D.get_closest_point_to_segment(p,survey.nodes[pair[0]],survey.nodes[pair[1]])
		if q.distance_squared_to(p)<98.:return false
	# Aprons are indexed to their painted edge. The clearance around the
	# post can reach a driveway on the other side of a page boundary.
	var first:Vector2i=survey.page(p-Vector2.ONE*.54)
	var last:Vector2i=survey.page(p+Vector2.ONE*.54)
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			for id:int in survey.aprons.get(Vector2i(x,z),[]):
				var profile:Vector4=survey.paving[id+1]
				if profile.y<0.:continue
				var line:Vector4=survey.paving[id]
				var q:=Geometry2D.get_closest_point_to_segment(p,Vector2(line.x,line.y),Vector2(line.z,line.w))
				if p.distance_to(q)<absf(profile.x)+.54:return false
	return true

static func layout(survey,bounds:Rect2) -> Array[Vector4]:
	var posts:Array[Vector4]=[]
	if not survey or not survey.edges:return posts
	var reach:=bounds.size.length()*.5+OFFSET
	for id:int in survey.edges_near(bounds.get_center(),reach):
		var line:Array=survey.edges[id]
		if int(line[3])!=0:continue
		var a:Vector2=survey.nodes[line[0]]
		var b:Vector2=survey.nodes[line[1]]
		var length:=a.distance_to(b)
		if length<19.:continue
		var along:=a.direction_to(b)
		var marks:Vector4=survey.markings[id]
		# Offset the two sides of long streets. Clip the candidate interval
		# before iterating so a long boulevard never costs its entire length.
		var count:=maxi(1,roundi(length/26.))
		var step:=length/count
		var center:=(bounds.get_center()-a).dot(along)
		for i in range(maxi(0,floori((center-reach)/step)),mini(count,ceili((center+reach)/step))):
			for side:float in [-1.,1.]:
				var axis:=along.orthogonal()*side
				var distance:float=step*(i+.5)+side*minf(4.5,step*.5-8.)
				if minf(absf(distance-marks.z),absf(distance-marks.w))<2.55:continue
				var p:Vector2=a+along*distance+axis*OFFSET
				if bounds.has_point(p) and clear(survey,p,id):
					posts.append(Vector4(p.x,p.y,-axis.x,-axis.y))
	return posts

static func build(block,record:Vector4,y:float,japan:bool) -> void:
	var p:=Vector2(record.x,record.y)
	var arm:=Vector2(record.z,record.w)
	var frame:=Basis(Vector3.UP,-arm.angle())
	var foot:=Vector2.ONE*FOOT
	block.solids.append(Rect2(p-foot*.5,foot))
	block._box(p.x,y+.23,p.y,FOOT,.68,FOOT,IRON)
	block._box(p.x,y+.57,p.y,.26,.10,.26,COLLAR)
	block._box(p.x,y+2.93,p.y,.133,4.7,.133,IRON)
	block._box(p.x,y+5.19,p.y,.196,.24,.196,COLLAR)
	# Inward cantilever, folded lip and downward-facing recessed diffuser.
	part(block,frame,p+arm*.65,y+5.24,1.63,.135,.16,IRON)
	part(block,frame,p+arm*1.46,y+5.16,1.05,.17,.46,IRON)
	part(block,frame,p+arm*1.46,y+5.055,.91,.073,.37,GLASS)
	if japan:
		# A small opal pedestrian lantern faces the walk. Its brass shoe
		# matches the brackets on the shop cases across the pavement.
		var q:=p-arm*.27
		part(block,frame,p-arm*.16,y+3.74,.53,.092,.29,IRON)
		part(block,frame,q,y+3.39,.216,.64,.226,GLASS)
		part(block,frame,q,y+3.04,.245,.07,.26,COLLAR)
	block.lamp_points.append(p+arm*1.46)

static func part(block,frame:Basis,p:Vector2,y:float,w:float,h:float,d:float,swatch:String) -> void:
	block._boxes.append([Transform3D(frame*Basis.from_scale(Vector3(w,h,d)),Vector3(p.x,y,p.y)),swatch])

# Bake a soft footprint with the same worker as indirect light. The ground
# reads only the alpha channel. Neighbouring pools blend at their edges.
static func stamp() -> Image:
	var cookie:=Image.create(15,15,false,Image.FORMAT_LA8)
	for z in 15:
		for x in 15:
			var f:=maxf(0.,1.-Vector2(x-7,z-7).length_squared()/49.)
			cookie.set_pixel(x,z,Color(1.,1.,1.,f*f))
	return cookie

static func paint(cookie:Image,origin:Vector2,groups:Array) -> Image:
	var field:=Image.create(SIZE,SIZE,false,Image.FORMAT_LA8)
	field.fill(Color(0.,0.,0.,0.))
	var stamp_rect:=Rect2i(Vector2i.ZERO,cookie.get_size())
	for group:PackedVector2Array in groups:
		for p:Vector2 in group:
			var corner:=Vector2i(((p-origin)/PITCH).floor())-Vector2i(7,7)
			field.blend_rect(cookie,stamp_rect,corner)
	return field

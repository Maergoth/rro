extends RefCounted
## Street furniture on mapped, built-up roads. The post, its kerb footprint
## and its light share one position and retire with the surrounding block.
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
# Outside a 2.64 m parking bay, inside the nearer walking lane at 7.85 m.
# Allow for the diagonal of the collision square at a skew crossing.
# Even the wide planter clears the outer edge of the bay at 6.72 m.
const OFFSET:=7.18
const SIZE:=640
const PITCH:=1.25
const HALF:=SIZE*PITCH*.5
const FOOT:=.32
const TREE_OFFSET:=OFFSET
const Grove=preload("res://scripts/street_grove.gd")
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

static func layout(survey,bounds:Rect2,trees:Array=[],plant:=false,services:Variant=null) -> Array[Vector4]:
	var posts:Array[Vector4]=[]
	if not survey or not survey.edges:return posts
	var reach:=bounds.size.length()*.5+TREE_OFFSET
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
				# Japanese avenue trees share the furnishing strip, on
				# the opposite half of each interval from the light. Each
				# piece belongs to the page containing its own base.
				if plant and step>=20.:
					var offset:float=step*(i+.5)-side*4.
					var tree:Vector2=a+along*offset+axis*TREE_OFFSET
					if bounds.has_point(tree) and minf(absf(offset-marks.z),absf(offset-marks.w))>3. and clear(survey,tree,id):
						trees.append(Vector4(tree.x,tree.y,along.x,along.y))
				if minf(absf(distance-marks.z),absf(distance-marks.w))<2.55:continue
				var p:Vector2=a+along*distance+axis*OFFSET
				if bounds.has_point(p) and clear(survey,p,id):
					posts.append(Vector4(p.x,p.y,-axis.x,-axis.y))
					if services==null:continue
					# Hydrants occupy a clear spot in the existing fixture strip.
					var hydrant:=p+along*1.32
					if hash([id,i,side])%7==0 and bounds.has_point(hydrant) and minf(absf(distance+1.32-marks.z),absf(distance+1.32-marks.w))>2.4 and clear(survey,hydrant,id):
						services.append({"p":hydrant,"dir":along,"hydrant":true})
					# Suspend wires only between two real supports on the
					# same kerb. Recheck the far end even across page seams.
					if side<0. and (plant or id%3==1):
						for signum:float in [-1.,1.]:
							var next:=distance+step*signum
							if next<0. or next>=length or minf(absf(next-marks.z),absf(next-marks.w))<2.55:continue
							var q:=a+along*next+axis*OFFSET
							if not clear(survey,q,id):continue
							if signum<0.:
								services.append({"p":p,"dir":along,"mast":true})
							else:
								services.append({"p":p,"dir":along,"wire":q})
								if i==0 or minf(absf(distance-step-marks.z),absf(distance-step-marks.w))<2.55 or not clear(survey,a+along*(distance-step)+axis*OFFSET,id):
									services.append({"p":p,"dir":along,"mast":true})
	return posts

# Ginkgos are trained above head height. Their fan opens parallel to the
# kerb, leaving the low branches out of the vehicle and pedestrian lanes.
# Keep the same indexed bark and foliage surfaces as the adjoining gardens.
static func ginkgo(block,record:Vector4,y:float) -> void:
	var p:=Vector2(record.x,record.y)
	var along:=Vector2(record.z,record.w)
	var frame:=Basis(Vector3.UP,-along.angle())
	var pos:=Vector3(p.x,y,p.y)
	var seed_id:=posmod(hash(p),997)
	var rise:=.91+.023*float(seed_id%9)
	var bark:=Color(Color("71503b").srgb_to_linear(),120./255.)
	var leaves:Array=Grove.STREET[seed_id%3]
	var foot:=Vector2.ONE*FOOT
	block.solids.append(Rect2(p-foot*.5,foot))
	# A flush iron frame and slotted grate around the planting hole.
	part(block,frame,p,y-.017,1.46,.078,.89,IRON)
	for side:float in [-1.,1.]:
		part(block,frame,p+along*.68*side,y+.025,.044,.012,.86,COLLAR)
		for j in 3:
			part(block,frame,p+along*(.235+.15*j)*side,y+.026,.062,.011,.71,"101820"+Tag.METAL)
	var joint:=pos+Vector3.UP*(2.61*rise)+frame.x*.05
	Grove.branch(block,pos,joint,.228,bark)
	var tip:=joint+Vector3.UP*(2.21*rise)-frame.x*.15
	Grove.branch(block,joint,tip,.137,bark)
	for i in 6:
		var angle:=2.4*i+.1*float(seed_id%12)
		var extent:=1.36-.13*i
		var root:=joint.lerp(tip,.13*i)
		var bud:=root+(frame.x*cos(angle)*extent+frame.z*sin(angle)*extent*.61+Vector3.UP*1.02)*rise
		Grove.branch(block,root,bud,.094-.006*i,bark)
		Grove.spray(block,bud,Vector3(1.63,1.39,1.28)*rise,-along.angle()+.1*i,leaves[1+(i>>1)])
	Grove.spray(block,tip+Vector3.UP*.23,Vector3(1.81,1.52,1.65)*rise,-along.angle(),leaves[4])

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
static func utility(block,ground,item:Dictionary) -> void:
	var p:Vector2=item.p
	var y:float=ground.height_at(p)
	var along:Vector2=item.dir
	var out:=along.orthogonal()
	var frame:=Basis(Vector3.UP,-along.angle())
	if item.has("hydrant"):
		var red:="bf4531"+Tag.ENAMEL
		var brass:="d09a54"+Tag.BRUSHED
		for angle in [0.,PI*.25]:
			var axis:=frame*Basis(Vector3.UP,angle)
			part(block,axis,p,y+.058,.266,.155,.266,IRON)
			part(block,axis,p,y+.41,.193,.71,.193,red)
			part(block,axis,p,y+.69,.231,.08,.231,brass)
			part(block,axis,p,y+.794,.139,.072,.139,red)
		for s:float in [-1.,1.]:
			part(block,frame,p+along*s*.122,y+.49,.142,.114,.143,red)
			part(block,frame,p+along*s*.196,y+.49,.037,.138,.144,brass)
			part(block,frame,p+along*s*.222,y+.49,.028,.062,.062,IRON)
		part(block,frame,p,y+.841,.059,.072,.059,brass)
		return
	if item.has("mast"):
		part(block,frame,p,y+6.35,.116,2.44,.116,"62656b"+Tag.METAL)
		part(block,frame,p,y+7.21,.114,.12,1.21,IRON)
		part(block,frame,p+out*.143,y+6.18,.28,.59,.27,"858784"+Tag.BRUSHED)
		for offset:float in [-.42,0.,.42]:
			part(block,frame,p+out*offset,y+7.35,.095,.198,.093,"abbbba"+Tag.TILE)
			part(block,frame,p+out*offset,y+7.45,.082,.055,.086,IRON)
		return
	var q:Vector2=item.wire
	var end_y:float=ground.height_at(q)
	for offset:float in [-.42,0.,.42]:
		var from:=Vector3(p.x,y+7.45,p.y)+Vector3(out.x,0.,out.y)*offset
		var to:=Vector3(q.x,end_y+7.45,q.y)+Vector3(out.x,0.,out.y)*offset
		var a:=from
		for i in range(1,7):
			var t:float=i/6.
			var b:Vector3=from.lerp(to,t)-Vector3.UP*(t*(1.-t)*(2.47+offset))
			var axis:=Basis.looking_at(b-a)*Basis.from_scale(Vector3(.024,.024,a.distance_to(b)+.012))
			block._boxes.append([Transform3D(axis,(a+b)*.5),"28323c"])
			a=b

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

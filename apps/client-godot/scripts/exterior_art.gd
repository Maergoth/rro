extends Node3D
## The editor and visible properties in the commute share a model.
## Coordinates are local metres. The front yard starts at (0,0) and the
## entrance is centred just behind cells 5 and 6.
const PROPS:={"maple":"Amber maple","cypress":"Cypress","palm":"Palm","cherry":"Flowering cherry",
	"topiary":"Topiary","hedge":"Box hedge","lavender":"Lavender","roses":"Rose bush","urn":"Garden urn",
	"planter":"Flower box","bench":"Slatted bench","chair":"Garden chair","lamp":"Street lamp","lantern":"Lantern",
	"fountain":"Fountain","birdbath":"Birdbath","mailbox":"Mailbox","fence":"Picket fence","rock":"Rock garden",
	"bistro":"Bistro table","sign":"Chalkboard","bollard":"Bollard"}
const GROUND:={"grass":"Lawn","stone":"Flagstone","brick":"Brick","gravel":"Gravel","slate":"Slate",
	"timber":"Decking","sand":"Sand","tile":"Terracotta"}
const COLORS:={"cream":"Cream","sand":"Sand","terracotta":"Terracotta","chestnut":"Chestnut",
	"slate":"Slate","sage":"Sage","pine":"Pine","ocean":"Ocean","sky":"Sky","berry":"Berry","gold":"Gold","white":"White"}
const ROOFS:={"gable":"Gable","hip":"Hip","flat":"Flat","shed":"Shed","mansard":"Mansard"}
const PALETTE:={"cream":"f7e5bd","sand":"c9a577","terracotta":"cb5c41","chestnut":"79412f",
	"slate":"4b5769","sage":"9dbd85","pine":"1a6554","ocean":"23678d","sky":"8fc8dd","berry":"a13855",
	"gold":"eba53c","white":"fffcf1"}
const FLOORS:={"grass":"72a454","stone":"b5afa4","brick":"ad634b","gravel":"9f927e",
	"slate":"5b7282","timber":"b2794e","sand":"e7cd91","tile":"db8850"}
var address:Dictionary
var surface:ShaderMaterial
const UI=preload("res://scripts/atlas_ui.gd")
const Facade=preload("res://scripts/home_facade.gd")
const Grove=preload("res://scripts/street_grove.gd")
const INK:=Color("243645")
const OAK:=Color("935c37")
const CREAM:=Color("fff0ca")
const GREEN:=Color("427850")
const GOLD:=Color("efa84e")
const BULB:=Color(Color("ffda81"),0.)
var rows:Dictionary={}
var panes:Array[Transform3D]=[]
var doors:Dictionary={}
var path_depth:=0.
var meshes:Dictionary={}
var pivot:=Transform3D.IDENTITY
var yard:=false

static func tile_color(id:String) -> Color:return Color(FLOORS.get(id,FLOORS.grass))
static func swatch(id:String) -> Color:return Color(PALETTE.get(id,PALETTE.cream))

func setup(place:Dictionary) -> void:
	address=place
	show_layout(place.get("exterior",{}))

func show_layout(exterior:Dictionary) -> void:
	address.exterior=exterior
	for old in get_children():old.free()
	panes.clear()
	doors.clear()
	path_depth=0.
	pivot=Transform3D.IDENTITY
	yard=false
	var house:bool=address.get("kind")=="home"
	var roof:Dictionary=exterior.get("roof",{})
	var paint:=swatch(exterior.get("wallColorId","cream"))
	var style:String=roof.get("styleId","gable" if house else "flat")
	var cover:=swatch(roof.get("colorId","slate"))
	if house and address.has("snapshot"):
		Facade.new().build(self,address.snapshot,paint,style,cover)
		# Reserve an apron for extra garden exits without moving a saved
		# plant onto a neighbouring cell or narrowing the main path.
		if address.get("street",false) and address.snapshot.has("doors") and address.snapshot.doors[2]:
			path_depth=.81
			var left:=yard_x(0.)
			var span:=yard_x(9.)-left
			part("box",left+span*.5,0.,path_depth*.5,span,.042,path_depth,Color(FLOORS.stone))
	else:structure(house,paint,style,cover)
	yard=true
	var paving:={}
	for item in exterior.get("cells",[]):paving[Vector2i(item.x,item.y)]=item.surfaceId
	for x in 12:
		if address.has("snapshot"):
			var left:=yard_x(x)
			var width:=yard_x(x+1)-left
			pivot=Transform3D(Basis.from_scale(Vector3(width,1.,1.)),Vector3(left-x*width,0,0))
		for z in 5:
			var base:="stone" if x in [5,6] or house and x>=9 else "grass" if house else "slate"
			flooring(x,z,paving.get(Vector2i(x,z),base))
	for item in exterior.get("objects",[]):
		pivot=placed_prop(item)
		detail(item.definitionId,swatch(item.colorId))
	bake(self)
	var interior:=get_node_or_null("WindowInterior") as Facade.Contents
	if interior:
		interior.paint=surface
		# Street blocks decide when to stream. The editor shows just this lot.
		if not address.get("street",false):interior.set_near(true)

func yard_x(x:float) -> float:
	return Facade.yard_x(x,address.get("street",false)) if address.has("snapshot") else x

func placed_prop(item:Dictionary) -> Transform3D:
	var pose:=prop_transform(item)
	pose.origin.x=yard_x(pose.origin.x)
	return pose

static func prop_transform(item:Dictionary) -> Transform3D:
	var base:=Basis(Vector3.UP,-deg_to_rad(float(item.rotation)))
	var setback:=.5
	# Trim props against the first row where they sit below the awning.
	if item.y==0:
		# Clipped fan and espalier crowns stay in front of the bay trim,
		# including existing gardens and quarter turns in the yard editor.
		if item.definitionId in ["palm","cypress","cherry","maple","topiary"]:
			base=base.scaled(Vector3(.93,.73,.52))
			setback=.68
		else:
			base=base.scaled(Vector3(.97,.69 if item.definitionId=="lamp" else 1.,.78))
			setback=.59
	return Transform3D(base,Vector3(item.x+.5,.028,item.y+setback))

func prop(id:String,turn:int=0,color_id:String="") -> Node3D:
	var model:=Node3D.new()
	pivot=Transform3D(Basis(Vector3.UP,-deg_to_rad(turn)),Vector3.ZERO)
	detail(id,swatch(color_id if color_id else "ocean"))
	# The renderer may not have calculated batch bounds yet on first frame.
	var bounds:=AABB()
	for parts in rows.values():
		for entry in parts:
			var extent:AABB=entry[0]*AABB(-Vector3.ONE*.5,Vector3.ONE)
			bounds=bounds.merge(extent) if bounds.has_surface() else extent
	model.set_meta("bounds",bounds)
	bake(model)
	return model

func bake(parent:Node3D) -> void:
	if not surface:
		surface=ShaderMaterial.new()
		surface.shader=preload("res://scripts/commute_surface.gdshader")
		surface.set_shader_parameter("sun",Vector3(-.37,.81,.58).normalized())
		surface.set_shader_parameter("day",1.)
	for id in rows:
		if not meshes.has(id):meshes[id]=primitive(id)
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_colors=true
		batch.mesh=meshes[id]
		batch.instance_count=rows[id].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i,rows[id][i][0])
			batch.set_instance_color(i,rows[id][i][1])
		var draw:=MultiMeshInstance3D.new()
		draw.multimesh=batch
		draw.material_override=surface
		draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(draw)
	rows.clear()

func primitive(id:String) -> Mesh:
	if id=="box":return BoxMesh.new()
	if id=="leaf":return Grove.cluster()
	if id=="ball":
		var ball:=SphereMesh.new()
		ball.radial_segments=10
		ball.rings=5
		return ball
	if id in ["tube","pot","point"]:
		var post:=CylinderMesh.new()
		post.height=1.
		post.radial_segments=12
		post.rings=0
		post.top_radius=0. if id=="point" else .5
		post.bottom_radius=.35 if id=="pot" else .5
		return post
	# Roof frustums with a ridge, flat cap or one higher edge.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x:=.5 if id in ["gable","shed"] else .28 if id=="hip" else .4
	var z:=.005 if id in ["gable","hip"] else .495 if id=="shed" else .34
	var front:=-.48 if id=="shed" else .5
	var points:=[Vector3(-.5,-.5,.5),Vector3(.5,-.5,.5),Vector3(.5,-.5,-.5),Vector3(-.5,-.5,-.5),
		Vector3(-x,front,z),Vector3(x,front,z),Vector3(x,.5,-z),Vector3(-x,.5,-z)]
	for i in 5:
		var j:=(i+1)%4
		var indices:=[i,j,j+4,i+4] if i<4 else [4,5,6,7]
		var a:Vector3=points[indices[0]]
		var b:Vector3=points[indices[1]]
		var c:Vector3=points[indices[2]]
		var normal:=(b-a).cross(c-a).normalized()
		for k in [0,2,1,2,0,3]:
			st.set_normal(normal)
			st.add_vertex(points[indices[k]])
	return st.commit()

func part(id:String,x:float,y:float,z:float,w:float,h:float,d:float,color:Color,roll:=0.,pitch:=0.) -> void:
	var orientation:=Basis(Vector3.BACK,roll)*Basis(Vector3.RIGHT,pitch)
	var pose:=pivot*Transform3D(orientation*Basis.from_scale(Vector3(w,h,d)),Vector3(x,y,z))
	enqueue(id,pose,color)

func enqueue(id:String,pose:Transform3D,color:Color) -> void:
	# Mirroring a plan must preserve front-face winding in a MultiMesh.
	if pose.basis.determinant()<0.:pose.basis.x=-pose.basis.x
	if address.get("street",false):
		# Compress the garden to the setback, preserving the width and depth
		# needed for every model in the personal garage.
		if not address.has("snapshot") and address.kind=="home" and pose.origin.x<9.:
			pose.origin.x=9.+(pose.origin.x-9.)*.8
			pose.basis=pose.basis.scaled(Vector3(.8,1.,1.))
		var depth:=.61 if yard else 1. if address.has("snapshot") else .89
		pose.origin.z=pose.origin.z*depth+(path_depth if yard else 0.)
		pose.basis=pose.basis.scaled(Vector3(1.,1.,depth))
	if not rows.has(id):rows[id]=[]
	rows[id].append([pose,color.srgb_to_linear()])

func structure(house:bool,wall:Color,roof:String,cover:Color) -> void:
	var width:=8.88 if house else 12.
	var x:=width*.5
	var height:=3.54
	var glass:=BULB if address.get("lit",false) else Color("37586d")
	var trim:=wall.darkened(.48)
	part("box",x,height*.5,-3.,width,height,5.96,wall)
	part("box",x,.18,-3.,width+.03,.36,5.99,trim)
	roofline(house,width,roof,cover,trim)
	if house:
		garage(wall,cover,glass)
		for wx in [1.35,3.79,7.94]:window(wx,1.29,glass,trim)
		part("box",6.,2.68,.29,2.03,.15,.79,cover)
		for wx in [.06,8.8]:part("box",wx,1.8,-.006,.11,3.46,.12,CREAM)
	else:
		# Give the painted shopfront a recessed enamel fascia and brass
		# rails. Keep the name legible even with cream or white siding.
		var enamel:=INK.lerp(cover,.28)
		for wx in [1.33,3.76,8.24,10.67]:
			window(wx,1.97,glass,enamel)
			part("box",wx,.255,.034,2.18,.38,.077,enamel)
			part("box",wx,.254,.078,2.02,.27,.034,cover.darkened(.17))
		for px in [.103,2.545,9.455,11.897]:
			part("box",px,1.36,.07,.19,2.72,.21,enamel)
			part("box",px,1.41,.178,.089,2.11,.036,cover)
			part("box",px,.178,.087,.242,.32,.258,enamel)
			part("box",px,.352,.096,.244,.041,.255,GOLD)
		part("box",6.,3.035,.058,12.02,.769,.22,enamel)
		for y in [2.758,3.376]:
			part("box",6.,y,.172,11.89,.027,.027,GOLD)
		for px in [.23,11.77]:
			part("box",px,3.068,.176,.146,.146,.021,GOLD,PI*.25)
		part("box",6.,2.462,.577,12.02,.053,.085,enamel)
		for i in 24:
			var stripe:=cover if i%2 else CREAM
			part("box",.25+.5*i,2.57,.28,.5,.11,.71,stripe,0.,.19)
			part("box",.25+.5*i,2.42,.642,.5,.134,.057,stripe)
		part("box",6.,2.35,.646,12.01,.03,.063,enamel)
		var title:=str(address.get("name",""))
		if title:
			var lettering:=Label3D.new()
			lettering.text=title
			lettering.font=UI.font(810,true)
			lettering.font_size=74
			lettering.outline_size=0
			lettering.pixel_size=minf(.007,10.9/maxf(1.,lettering.font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,74).x))
			lettering.position=Vector3(6.,3.068,.196)
			lettering.visibility_range_end=54.
			add_child(lettering)
	part("box",6.,1.26,.013,1.67,2.52,.11,CREAM)
	part("box",6.,1.22,.074,1.54,2.44,.08,cover)
	part("box",6.,1.61,.13,1.1,1.23,.051,glass)
	part("box",6.,.55,.13,1.1,.58,.051,cover.darkened(.22))
	part("box",6.,.125,.124,1.48,.146,.036,GOLD.darkened(.21))
	for y in [.92,1.25]:part("box",6.64,y,.162,.079,.08,.134,INK)
	part("box",6.64,1.085,.229,.053,.39,.049,GOLD)
	for wx in [5.06,6.94]:
		part("box",wx,2.04,.07,.215,.46,.167,INK)
		part("box",wx,2.04,.193,.186,.31,.151,BULB)
		for y in [1.864,2.216]:part("box",wx,y,.187,.235,.056,.212,INK)
		part("box",wx,1.83,.188,.154,.026,.147,GOLD)

func roofline(house:bool,width:float,roof:String,cover:Color,trim:Color) -> void:
	var x:=width*.5
	var height:=3.54
	part("box",x,height,-3.,width+.26,.24,6.25,CREAM)
	part("box",x,height+.16,-3.,width+.43,.15,6.39,cover.darkened(.26))
	if roof=="flat":
		for side in [-1,1]:
			part("box",x,height+.39,-3.+side*3.03,width+.15,.35,.21,cover)
			part("box",x+side*(x-.03),height+.39,-3.,.2,.35,6.,cover)
		part("box",1.36,height+.49,-4.73,1.3,.57,1.14,INK)
		part("tube",1.36,height+.79,-4.73,.98,.06,.98,cover)
	else:
		var h:=1.43 if roof in ["shed","mansard"] else 2.
		part(roof,x,height+.22+h*.5,-3.,width+.38,h,6.32,cover)
		if roof in ["gable","hip"]:
			var peak:=width+.38 if roof=="gable" else (width+.38)*.56
			part("box",x,height+.24+h,-3.,peak+.052,.11,.18,cover.darkened(.32))
			for d in [-1,1]:
				for i in range(1,10):
					var progress:float=i*.1
					part("box",x,height+.23+h*(1.-progress),-3.+d*(.0316+progress*3.1284),lerpf(peak,width+.38,progress)-.056,.038,.051,cover.darkened(.22))
		elif roof=="shed":
			for i in range(1,10):
				part("box",x,height+.24+h*(1.-i*.098),-6.128+i*.626,width+.31,.04,.061,cover.darkened(.2))
		else:
			part("box",x,height+.225+h,-3.,(width+.38)*.817,.078,4.44,cover.darkened(.23))
			for i in 8:
				part("box",x,height+.267+h,-4.95+i*.55,(width+.38)*.795,.021,.48,cover)
		if house:
			part("box",2.33,5.1,-3.74,.69,1.86,.7,trim)
			part("box",2.33,6.02,-3.74,.85,.15,.84,CREAM)
			part("box",2.33,6.11,-3.74,.54,.04,.52,INK)

func garage(wall:Color,cover:Color,glass:Color) -> void:
	part("box",10.48,3.14,-3.,3.31,.26,6.14,cover)
	if address.has("snapshot"):
		var trim:=wall.darkened(.48)
		var roof:String=address.get("exterior",{}).get("roof",{}).get("styleId","gable")
		part("box",10.5,3.058,-2.99,3.34,.09,6.21,CREAM)
		part("box",10.5,3.268,-2.99,3.38,.068,6.25,cover.darkened(.29))
		if roof!="flat":
			part("hip",10.5,3.568,-3.,3.32,.54,6.18,cover)
			part("box",10.5,3.84,-3.,1.89,.066,.11,cover.darkened(.29))
		part("box",10.5,2.862,.008,3.12,.298,.14,trim)
		part("box",10.5,2.733,.089,3.13,.061,.063,CREAM)
		for s in [-1.,1.]:
			var x:float=10.5+s*1.46
			part("box",x,1.369,.045,.187,2.733,.113,CREAM)
			part("box",x,.223,.062,.216,.445,.128,trim)
			part("box",x,2.634,.09,.22,.17,.102,trim)
			part("box",x,2.346,.121,.152,.324,.137,INK)
			part("box",x,2.351,.14,.133,.255,.14,BULB)
	if address.get("mine",false) and address.get("street",false):
		for side in [-1,1]:
			var x:float=10.5+side*1.46
			part("box",x,1.55,-3.,.18,3.1,5.98,wall)
			part("box",x-side*.095,.35,-3.,.034,.7,5.943,wall.darkened(.48))
			part("box",x-side*.103,.711,-3.,.041,.042,5.942,cover)
			part("box",x-side*.132,2.638,-1.645,.04,.067,3.31,INK)
			part("box",x-side*.132,1.398,-.15,.04,2.48,.047,INK)
		for i in 7:part("box",10.5,2.662,-.218-i*.376,2.601,.054,.367,cover.darkened(.35))
		part("box",10.5,1.55,-5.94,3.1,3.1,.14,INK)
		part("box",10.5,2.92,-3.78,1.44,.06,.22,BULB)
		for side in [-1.,1.]:
			part("box",10.5,2.263,-5.94+.092*side,1.52,.57,.061,wall.darkened(.36))
			for i in 3:part("box",10.029+.471*i,2.263,-5.94+.139*side,.43,.468,.043,glass)
			for i in 7:part("box",10.5,2.051+i*.069,-5.94+.171*side,1.416,.03,.034,CREAM,.0,.4*side)
		part("box",10.5,.0,-3.,3.1,.021,6.,INK)
	else:
		part("box",10.45,1.54,-3.,3.1,3.08,5.98,wall)
		part("box",10.5,1.31,.006,2.86,2.62,.087,INK)
		for i in 7:part("box",10.5,.201+i*.37,.067,2.69,.35,.056,cover)
		for i in 4:part("box",9.55+i*.63,2.05,.107,.51,.21,.046,glass)

func window(x:float,w:float,pane:Color,frame:Color) -> void:
	part("box",x,1.48,.021,w+.18,1.85,.087,CREAM)
	part("box",x,1.48,.069,w,1.69,.062,pane)
	# Keep the actual instance transform after street setback adjustments.
	panes.append(rows.box.back()[0])
	part("box",x,1.87,.11,w,.068,.046,frame)
	part("box",x,1.48,.11,.067,1.7,.046,frame)
	for side in [-1,1]:
		part("box",x+side*(w*.5+.017),1.48,.089,.054,1.765,.101,frame)
	part("box",x,2.349,.086,w+.14,.085,.115,frame)
	part("box",x,.618,.071,w+.254,.06,.19,CREAM)
	part("box",x,.53,.063,w+.28,.124,.25,frame)

func flooring(x:int,z:int,id:String) -> void:
	var tint:=tile_color(id)
	var cx:=x+.5
	var cz:=z+.5
	part("box",cx,.0,cz,.999,.042,.999,tint)
	if id in ["grass","gravel","sand"]:
		for i in 4:
			var a:=sin(15.*x+27.*z+21.*i)
			var b:=cos(19.*x+57.*z+43.*i)
			part("box",cx+.41*a,.022,cz+.41*b,.067+.024*a,.003,.044,tint.darkened(.08+.054*b))
	elif id in ["timber","brick"]:
		for i in 4:
			part("box",cx,.023,z+i*.25,.99,.003,.014,tint.darkened(.46))
			if id=="brick":part("box",x+.5*(i%2),.023,z+.125+i*.25,.016,.003,.247,tint.darkened(.46))
	else:
		for i in 2:
			part("box",cx,.024,z+i*.5,.996,.005,.013,tint.darkened(.31))
			part("box",x+i*.5,.024,cz,.013,.005,.996,tint.darkened(.32))

func canopy(id:String) -> void:
	if id=="palm":
		# Drooping lower fronds and an upright second fan share the same
		# leaf mesh. Rotate around the trunk before applying lot scale.
		for i in 6:
			part("tube",0,.59+i*.243,0,.138,.047,.138,OAK.darkened(.36))
		var base:=pivot
		for i in 11:
			pivot=base*Transform3D(Basis(Vector3.UP,TAU*i/11.),Vector3.ZERO)
			var tip:=.33 if i%2 else .16
			var tint:=Color("6ca44c") if i%2 else Color("3e8452")
			part("leaf",.172,2.04+tip*.5,0,.61,.175,.28,tint,.12+tip*1.66)
			part("leaf",.44,2.03+tip,0,.41,.12,.235,tint.lightened(.15),-.61+tip)
		pivot=base
		part("leaf",0,2.31,0,.31,.68,.37,Color("91b849"))
	elif id=="cypress":
		for i in 5:
			var w:=.93-.124*i
			part("leaf",.023*sin(i*4.),1.+i*.405,0,w,.97,w,GREEN.lightened(.064*i))
	elif id=="topiary":
		part("leaf",0,.962,0,.92,.801,.91,GREEN)
		part("leaf",0,1.48,0,.703,.68,.706,GREEN.lightened(.17))
	else:
		var palette:Array=Grove.PALETTES[3 if id=="cherry" else 4]
		for i in 4:
			var t:=TAU*(i+.09)/4.
			var rise:=i*.114
			var limb:=Vector3(.352*cos(t),.617+rise,.352*sin(t))
			var axes:=Basis(Quaternion(Vector3.UP,limb.normalized()))*Basis.from_scale(Vector3(.063,limb.length(),.063))
			enqueue("tube",pivot*Transform3D(axes,Vector3.UP*1.42+limb*.5),OAK.darkened(.17))
			part("leaf",limb.x,2.106+rise,limb.z,.736,.883,.661,Color(palette[i%2+1]))
			part("leaf",limb.x*.71,2.412+rise,limb.z*.71,.639,.74,.679,Color(palette[i%2+2]))
		part("leaf",0,2.776,0,.842,.88,.851,Color(palette[4]))

func detail(id:String,color:Color) -> void:
	var dark:=color.darkened(.30)
	var light:=color.lightened(.15)
	match id:
		"maple","cherry","cypress","palm","topiary":
			var top:=1.42 if id=="topiary" else 2.06
			part("pot",0,.21,0,.61,.42,.61,color)
			part("tube",0,.084,0,.49,.085,.49,dark)
			part("tube",0,.365,0,.606,.044,.606,light)
			part("tube",0,.426,0,.67,.076,.67,dark)
			part("tube",0,.469,0,.57,.015,.57,OAK.darkened(.5))
			part("tube",0,top*.5+.2,0,.116,top-.4,.116,OAK)
			canopy(id)
		"roses","lavender","hedge","planter":
			part("box",0,.156,0,.87,.312,.51,color)
			part("box",0,.295,0,.961,.107,.59,dark)
			part("box",0,.079,0,.909,.044,.549,dark)
			for x in [-.328,0.,.328]:part("box",x,.191,0,.054,.156,.539,light)
			if id=="hedge":
				for i in 3:
					for side in [-1,1]:
						part("leaf",.288*(i-1),.588,.12*side,.48,.735,.53,GREEN)
					part("leaf",.291*(i-1),.811,0,.47,.47,.742,GREEN.lightened(.14+.036*(i%2)))
			else:
				var bloom:=Color("e75561") if id=="roses" else Color("ba91e3") if id=="lavender" else Color("ffae41")
				for i in 9:
					var x:=(i%3-1)*.289
					var z:=(floorf(i/3.)-1.)*.183
					var h:=.49+.079*((i*5)%4)
					part("leaf",x,.43,z,.39,.35,.31,GREEN.lightened(.073*(i%3)))
					part("tube",x,h,z,.028,.23,.028,GREEN)
					part("ball",x,h+.108,z,.136 if id=="lavender" else .205,.31 if id=="lavender" else .17,.164,bloom.lightened(.105*(i%3)))
		"urn","fountain","birdbath":
			part("tube",0,.067,0,.65,.134,.65,dark)
			part("tube",0,.36,0,.23,.57,.23,color)
			if id=="urn":
				part("tube",0,.195,0,.376,.123,.376,light)
				part("ball",0,.66,0,.73,.78,.73,color)
				part("tube",0,.704,0,.747,.096,.747,dark)
				for y in [.646,.762]:part("tube",0,y,0,.74,.027,.74,GOLD)
				part("pot",0,1.,0,.68,.34,.68,light)
				part("tube",0,1.171,0,.709,.061,.709,dark)
				part("tube",0,1.205,0,.587,.013,.587,INK)
				for s in [-1,1]:
					part("tube",s*.437,.902,0,.059,.264,.063,GOLD)
					for y in [.794,1.01]:part("box",s*.35,y,0,.18,.056,.055,GOLD)
			else:
				part("pot",0,.63,0,.947,.213,.947,color)
				part("tube",0,.746,0,.84,.029,.84,Color("6fcde1"))
				if id=="fountain":
					part("tube",0,.98,0,.106,.56,.106,dark)
					part("ball",0,1.19,0,.26,.24,.26,GOLD)
					for i in 6:
						var t:=TAU*i/6.
						part("tube",.24*sin(t),.963,.24*cos(t),.033,.51,.034,Color("aee8f1"),.45*sin(t),-.45*cos(t))
		"bench","chair","bistro":
			var w:=.96 if id=="bench" else .59
			if id=="bistro":
				part("tube",0,.045,0,.54,.09,.54,INK)
				part("tube",0,.12,0,.236,.082,.236,GOLD)
				part("tube",0,.441,0,.087,.88,.087,INK)
				part("pot",0,.786,0,.35,.164,.35,INK)
				part("tube",0,.913,0,.94,.119,.94,color)
				part("tube",0,.951,0,.954,.019,.954,GOLD)
				for s in [-1,1]:
					part("tube",s*.231,.985,0,.312,.024,.312,CREAM)
					part("tube",s*.231,.999,0,.246,.01,.246,Color("e4c796"))
					part("box",s*.214,.985,.211,.223,.018,.081,INK)
					part("box",s*.214,.997,.211,.037,.011,.087,GOLD)
				part("pot",0,1.063,-.114,.139,.177,.139,CREAM)
				for i in 3:
					var x:=(i-1)*.059
					var y:=1.338-absf(x)
					part("tube",x*.5,1.2,-.114,.014,.22,.014,GREEN,-x*5.)
					part("ball",x,y,-.114,.107,.105,.125,Color(["fa9475","ffe489","df5362"][i]))
			else:
				for s in [-1,1]:
					for t in [-1,1]:part("box",s*w*.39,.216,t*.195,.062,.43,.084,INK)
					part("box",s*w*.39,.68,-.209,.064,.59,.064,INK)
					part("box",s*w*.39,.593,.167,.037,.211,.037,INK)
					part("box",s*w*.39,.701,0,.068,.056,.474,dark)
				for i in 4:
					part("box",0,.468,i*.124-.19,w,.079,.109,color if i%2 else light)
					if i<3:
						part("box",0,.654+i*.127,-.169,w,.104,.041,color)
						for s in [-1,1]:part("box",s*w*.39,.654+i*.127,-.144,.028,.028,.014,GOLD)
		"lamp","lantern","bollard":
			var h:=2.06 if id=="lamp" else .69 if id=="bollard" else .29
			part("tube",0,.08,0,.36,.16,.36,dark)
			part("tube",0,h*.5,0,.19 if id=="bollard" else .109,h,.147,color)
			part("tube",0,h,0,.301,.134,.301,dark)
			if id=="bollard":
				part("tube",0,h+.076,0,.249,.048,.249,BULB)
			else:
				part("box",0,h+.257,0,.294,.39,.294,BULB)
				for s in [-1,1]:
					for t in [-1,1]:part("box",s*.14,h+.26,t*.14,.045,.421,.045,dark)
				part("point",0,h+.56,0,.66,.27,.66,color)
				part("ball",0,h+.703,0,.117,.117,.117,GOLD)
		"mailbox":
			part("box",0,.52,0,.13,1.04,.13,OAK)
			part("box",0,1.17,0,.45,.34,.61,color)
			part("box",0,1.23,.316,.31,.055,.028,INK)
			part("box",.24,1.43,-.119,.046,.41,.035,INK)
			part("box",.24,1.592,-.028,.054,.119,.19,Color("eb5233"))
		"fence":
			for n in 5:
				part("box",(n-2)*.199,.43,0,.139,.86,.138,color)
				part("point",(n-2)*.199,.926,0,.169,.14,.169,light)
			for n in [.27,.69]:part("box",0,n,-.086,1.,.112,.08,dark)
		"rock":
			part("ball",-.09,.227,-.115,.738,.726,.662,dark,.195)
			part("ball",.187,.153,.196,.51,.47,.47,color)
			part("ball",-.181,.126,.247,.422,.37,.397,light)
		"sign":
			for s in [-1,1]:
				for t in [-1,1]:part("box",s*.36,.555,t*.15,.075,1.13,.072,color,0.,-.23*t)
			part("box",0,.751,.149,.838,.737,.088,color)
			part("box",0,.754,.198,.699,.628,.038,INK)
			# A steaming espresso cup, saucer and a pair of chalk flourishes.
			part("pot",0,.783,.222,.274,.176,.02,CREAM)
			part("box",0,.665,.223,.416,.023,.019,GOLD)
			for y in [.74,.834]:part("box",.162,y,.223,.113,.023,.019,CREAM)
			part("box",.213,.787,.223,.027,.11,.019,CREAM)
			for s in [-1,1]:
				part("box",s*.051,.956,.223,.023,.11,.019,CREAM,.27)
				part("box",s*.142,.56,.223,.21,.018,.019,CREAM,s*.095)
			part("box",0,.558,.223,.049,.049,.019,GOLD,PI*.25)

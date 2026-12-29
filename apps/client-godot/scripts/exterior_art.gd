extends Node3D
## The editor and visible properties in the commute share a model.
## Positive Z points toward the curb. The original front yard starts at
## (0,0). Negative rows continue around the building to the back fence.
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
const Garden=preload("res://scripts/garden_mesh.gd")
const Surfaces=preload("res://scripts/outdoor_surfaces.gd")
const Radiance=preload("res://scripts/street_radiance.gd")
const INK:=Color("243645")
const OAK:=Color("935c37")
const CREAM:=Color("fff0ca")
const GREEN:=Color("427850")
const GOLD:=Color("efa84e")
const BULB:=Color(Color("ffda81"),0.)
var rows:Dictionary={}
var panes:Array[Transform3D]=[]
var doors:Dictionary={}
const FRONT_YARD:=Rect2i(0,0,12,5)
const PRIMARY:=Rect2i(0,-9,14,14)
const YARD_ORIGIN:Vector2=Facade.YARD_ORIGIN
var yard_origin:=YARD_ORIGIN
var driveway_x:=INF
var sections:Array[Rect2i]=[]
var boundary:Rect2i
var extra_left:=false
var meshes:Dictionary={}
var pivot:=Transform3D.IDENTITY
var yard:=false
var pending_shell:Facade

static func tile_color(id:String) -> Color:return Color(FLOORS.get(id,FLOORS.grass))
static func swatch(id:String) -> Color:return Color(PALETTE.get(id,PALETTE.cream))

func setup(place:Dictionary) -> void:
	address=place
	show_layout(place.get("exterior",{}))

func stage_property(place:Dictionary,jobs:Array[Callable]) -> void:
	address=place
	prepare_layout(place.get("exterior",{}),jobs)

func show_layout(exterior:Dictionary) -> void:
	prepare_layout(exterior,null)

func prepare_layout(exterior:Dictionary,jobs) -> void:
	address.exterior=exterior
	for old in get_children():old.free()
	panes.clear()
	doors.clear()
	pivot=Transform3D.IDENTITY
	yard=false
	var house:bool=address.get("kind")=="home"
	var roof:Dictionary=exterior.get("roof",{})
	var paint:=swatch(exterior.get("wallColorId","cream"))
	var style:String=roof.get("styleId","gable" if house else "flat")
	var cover:=swatch(roof.get("colorId","slate"))
	if house and address.has("snapshot"):
		# Keep the builder alive only until the last storey is assembled.
		# Editor changes execute the exact same steps immediately.
		var steps:Array[Callable]=[]
		pending_shell=Facade.new()
		pending_shell.schedule(self,address.snapshot,paint,style,cover,steps)
		if jobs!=null:
			jobs.append_array(steps)
			jobs.append(finish_layout.bind(house,exterior))
			return
		for step in steps:step.call()
	elif not address.get("yard_only",false):structure(house,paint,style,cover)
	finish_layout(house,exterior)

func finish_layout(house:bool,exterior:Dictionary) -> void:
	pending_shell=null
	if not address.get("flatOnly",false):build_yard(house,exterior)
	bake(self)
	var interior:=get_node_or_null("WindowInterior") as Facade.Contents
	if interior:
		interior.paint=surface
		# Street blocks decide when to stream. The editor shows just this lot.
		if not address.get("street",false):interior.set_near(true)

func build_yard(house:bool,exterior:Dictionary) -> void:
	yard=true
	configure_lot()
	var paving:={}
	# Surveyed streets already own the terrain. A second 14 m lawn would
	# slice across bends, the public walk and the next property's garden.
	var surveyed:bool=address.get("street",false) and address.get("cityLot",false)
	if address.has("snapshot"):
		# A deeper floor plan advances the front edge toward the street.
		# Keep the yard anchored on the deed, not on the movable walls.
		yard_origin=YARD_ORIGIN-Vector2(0.,Facade.front_z(address)-Facade.FRONT)
		pivot=Transform3D(Basis.IDENTITY,Vector3(yard_origin.x,0.,yard_origin.y))
		if not surveyed:
			for section in sections:lawn(section)
		var shift:=int(Facade.expansion(address).x)
		var walk:Array=[4-shift,5-shift] if not address.snapshot.get("buildSite",false) else []
		driveway_x=INF
		if Facade.custom(address):
			var bay:Dictionary=address.snapshot.get("garage",{})
			if bay:
				var frame:=Facade.plan_frame(address,Facade.plot_size(address))
				driveway_x=(frame*Vector3(bay.x*.5+bay.get("width",8)*.25,0.,0.)).x-yard_origin.x
				var first:=ceili(-yard_origin.y)
				for x in range(roundi(driveway_x)-2,roundi(driveway_x)+2):
					for y in range(first,5):paving[Vector2i(x,y)]="stone"
				var gap:=float(first)+yard_origin.y
				if gap>.001:part("box",driveway_x,0.,gap*.5-yard_origin.y,4.,.042,gap,Surfaces.tagged(tile_color("stone"),1))
		elif address.get("hasGarage",true):walk.append_array([10,11,12,13])
		# CitySurvey paints a single path to the threshold, following the
		# terrain all the way to the curb. Estates use an authored court.
		if not surveyed or address.get("parcelShape")=="block":
			for x in walk:
				for y in range(-1,5):paving[Vector2i(x,y)]="stone"
	else:
		for x in 12:
			for y in 5:paving[Vector2i(x,y)]="stone" if x in [5,6] or house and address.get("hasGarage",true) and x>=9 else "grass" if house else "slate"
	for run in exterior.get("paving",[]):
		for i in int(run[2]):paving[local_cell(Vector2i(int(run[0])+i,run[1]))]=run[3]
	for item in exterior.get("cells",[]):paving[local_cell(Vector2i(item.x,item.y))]=item.surfaceId
	if address.has("snapshot") and not surveyed:
		for section in sections:lawn_tufts(section,paving)
	for tile:Vector2i in paving:
		if on_lot(tile) and (not Facade.custom(address) or can_pave(tile)):flooring(tile.x,tile.y,paving[tile])
	for item in exterior.get("objects",[]):
		if not visible_prop(item):continue
		pivot=placed_prop(item)
		detail(item.definitionId,swatch(item.colorId))
func configure_lot() -> void:
	sections.clear()
	if not address.has("snapshot"):
		boundary=FRONT_YARD
		sections.append(boundary)
		return
	# A garage swap mirrors the front garden but never crosses a property
	# line. The adjoining square stays on the inward side of the block.
	var inward:=1. if fposmod(float(address.get("x",10)),40.)<20. else -1.
	var direction:=float(address.get("facing",1))*(-1. if address.get("flipPlan",false) else 1.)
	extra_left=Facade.expansion(address).x>0. or inward!=direction
	var shape:String=address.get("parcelShape","single") if Facade.custom(address) or address.exterior.get("grounds","lawn")=="lawn" else "single"
	boundary=PRIMARY
	for offset:Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.UP,Vector2i(1,-1)]:
		if offset.x and shape not in ["wide","block","corner"]:continue
		if offset.y and shape not in ["deep","block","corner"]:continue
		if shape=="corner" and offset.x and offset.y:continue
		var section:=PRIMARY
		if extra_left:offset.x=-offset.x
		section.position+=offset*Facade.LOT
		sections.append(section)
		boundary=boundary.merge(section)

func local_cell(tile:Vector2i) -> Vector2i:
	if extra_left and tile.x>=Facade.LOT:tile.x=Facade.LOT-1-tile.x
	return tile

func saved_cell(tile:Vector2i) -> Vector2i:
	if extra_left and tile.x<0:tile.x=Facade.LOT-1-tile.x
	return tile

func on_lot(tile:Vector2i) -> bool:
	for section in sections:
		if section.has_point(tile):return true
	return false

func envelope(clearance:float) -> Dictionary:
	var extra:=Facade.expansion(address)
	var plan:Dictionary=address.snapshot
	var width:=float(plan.width)
	var height:=float(plan.height)
	var fit:=Facade.parcel_scale(int(width),int(height),[],address)
	var entry:=floorf(width*.5)*.5+.25
	var span:=maxf(entry*fit-Facade.ENTRY_SHIFT,(width*.5-entry)*fit+Facade.ENTRY_SHIFT)
	var center:float=Facade.PORCH-extra.x
	if Facade.custom(address):
		center=7.-extra.x
		span=width*.25*fit
		return {"left":floori(center-span-clearance),"right":ceili(center+span+clearance),
			"back":floori(-yard_origin.y-height*.5*fit-clearance),"front":ceili(-yard_origin.y+clearance)}
	return {"left":floori(center-span-clearance),"right":ceili(center+span+clearance),"back":floori(-.5-height*.5*fit-clearance)}

func can_pave(tile:Vector2i) -> bool:
	if not on_lot(tile):return false
	if Facade.custom(address):
		var site:=envelope(0.)
		return tile.y>=site.front or tile.y<site.back or tile.x<site.left or tile.x>=site.right
	if not address.has("snapshot") or tile.y>=-1:return true
	if address.get("hasGarage",true) and tile.y>=-7 and tile.x>=10 and tile.x<Facade.LOT:return false
	var box:=envelope(0.)
	return tile.x<box.left or tile.x>=box.right or tile.y<box.back

func prop_issue(tile:Vector2i) -> String:
	if not can_pave(tile):return "Keep the building clear."
	if not address.has("snapshot"):return ""
	var extra:=Facade.expansion(address)
	if Facade.custom(address):
		var site:=envelope(.85)
		if tile.y>=site.front:
			if absf(tile.x+.5-driveway_x)<2.5:return "Keep the garage entrance clear."
			if absf(tile.x+.5-(7.-extra.x))<1.5:return "Keep the front walk clear."
		elif tile.y>=site.back and tile.x>=site.left and tile.x<site.right:return "Leave a passage around the house."
		return ""
	if tile.y>=0:
		if tile.x+int(extra.x) in [4,5,6]:return "Keep the front walk clear."
		if address.get("hasGarage",true) and tile.x>=9 and tile.x<Facade.LOT:return "Keep the garage entrance clear."
		return ""
	if tile.y==-1 and tile.x<Facade.LOT:return "Keep the doors clear."
	var box:=envelope(.85)
	if address.get("hasGarage",true) and tile.x>=9 and tile.x<Facade.LOT and tile.y>=-8 or tile.x>=box.left and tile.x<box.right and tile.y>=box.back:return "Leave a passage around the house and garage."
	return ""

func visible_prop(item:Dictionary) -> bool:
	var tile:=local_cell(Vector2i(item.x,item.y))
	return on_lot(tile) and (not Facade.custom(address) or not prop_issue(tile))

func lawn(section:Rect2i) -> void:
	# A continuous grass base is cheaper than hundreds of individual
	# unpainted tiles. Add edging only where the plot meets public land
	# or a neighbour. The flush border leaves all approaches walkable.
	var p:=Vector2(section.get_center())
	part("box",p.x,-.001,p.y,14.,.026,14.,Surfaces.tagged(Color("72a454"),0))
	for i in 7:part("box",p.x+i*2.-6.5,.013,p.y,1.,.002,13.98,Surfaces.tagged(Color("75a858"),0))
	if address.get("street",false):return
	for side:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		if on_lot(section.get_center()+side*Facade.LOT):continue
		var edge:=p+Vector2(side)*6.94
		part("box",edge.x,.022,edge.y,.12 if side.x else 14.,.012,14. if side.x else .12,Color("c7bf9c"))

func lawn_tufts(section:Rect2i,paving:Dictionary) -> void:
	# Sparse accents over the continuous base. Keep the grass off painted
	# and occupied surfaces, including extra plots and mirrored driveways.
	for i in 22:
		var cell:=section.position+Vector2i(posmod(i*5+floori(i/7.),14),posmod(i*11+floori(i/3.),14))
		if not paving.has(cell) and can_pave(cell):tufts(cell.x,cell.y,.015)

func tufts(x:int,z:int,y:float) -> void:
	var seed_angle:=x*2.682+z*4.362
	var size_x:=.81+.13*sin(seed_angle)
	var pose:=Basis(Vector3.UP,seed_angle).scaled(Vector3(size_x,.9+.28*cos(seed_angle),size_x))
	garden("turf",Color.WHITE,Transform3D(pose,Vector3(x+.5,y,z+.5)))

func placed_prop(item:Dictionary) -> Transform3D:
	var pose:Transform3D
	if address.has("snapshot"):
		var tile:=local_cell(Vector2i(item.x,item.y))
		var center:=Vector2(tile)+yard_origin+Vector2.ONE*.5
		pose=Transform3D(Basis(Vector3.UP,-deg_to_rad(float(item.rotation))),Vector3(center.x,.028,center.y))
	else:pose=prop_transform(item)
	if item.definitionId=="rock":
		# Keep adjacent clusters distinct. The preview, pick bounds and
		# street share this transform, including the player's quarter turn.
		var vein:=sin(item.x*1.815+item.y*4.271)
		pose.basis=pose.basis*Basis(Vector3.UP,vein*.137)*Basis.from_scale(Vector3(.91,.966+.238*vein,.94))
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
	for key in rows:
		if not meshes.has(key):meshes[key]=primitive(key)
		var local:AABB=meshes[key].get_aabb()
		for entry in rows[key]:
			var extent:AABB=entry[0]*local
			bounds=bounds.merge(extent) if bounds.has_surface() else extent
	model.set_meta("bounds",bounds)
	bake(model)
	return model

func light_porch(source:Vector4,garage_lamps:Vector4) -> void:
	# These three batches can be made in separate stages. They have the
	# same origin even while a furnished room takes over from its proxy.
	for root in [self,get_node_or_null("Shell"),get_node_or_null("GroundProxy")]:
		if not root:continue
		for child in root.get_children():
			if child is MultiMeshInstance3D and child.multimesh.mesh is BoxMesh:
				child.set_instance_shader_parameter("porch_light",source)
				if garage_lamps.w>0.:child.set_instance_shader_parameter("garage_light",garage_lamps)

func bake(parent:Node3D) -> void:
	if not surface:
		surface=ShaderMaterial.new()
		surface.shader=preload("res://scripts/commute_surface.gdshader")
		surface.set_shader_parameter("sun",Vector3(-.37,.81,.58).normalized())
		surface.set_shader_parameter("day",1.)
	Surfaces.bind(surface)
	for id in rows:
		if not meshes.has(id):meshes[id]=primitive(id)
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_colors=true
		batch.use_custom_data=id=="floor_strip"
		batch.mesh=meshes[id]
		batch.instance_count=rows[id].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i,rows[id][i][0])
			batch.set_instance_color(i,rows[id][i][1])
			if batch.use_custom_data:batch.set_instance_custom_data(i,rows[id][i][2])
		var draw:=MultiMeshInstance3D.new()
		draw.multimesh=batch
		draw.material_override=surface
		if surface.get_shader_parameter("district_sun"):
			Radiance.register(draw,rows[id],id=="leaf" or id=="garden/hedge")
		else:draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(draw)
	rows.clear()

func primitive(id:String) -> Mesh:
	if id=="box" or id=="floor_strip":return BoxMesh.new()
	if id=="leaf":return Grove.cluster()
	if id in ["tube","pot"]:
		var post:=CylinderMesh.new()
		post.height=1.
		post.radial_segments=32
		post.rings=0
		post.top_radius=.5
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
	enqueue(id,pose,Surfaces.tagged(color,Surfaces.LEAVES) if id=="leaf" else color)

func garden(id:String,color:=Color.WHITE,pose:=Transform3D.IDENTITY) -> void:
	var key:="garden/"+id
	if id=="trunk":color=Surfaces.tagged(color,Surfaces.BARK)
	elif id in ["roses","lavender","hedge","planter","bouquet"]:color=Surfaces.tagged(color,Surfaces.LEAVES)
	elif id=="turf":color=Surfaces.tagged(color,0)
	elif id in ["bed","mulch"]:color=Surfaces.tagged(color,3)
	elif id in ["pickets","boxwood","post","table","seat","easel"]:color=Surfaces.tagged(color,Surfaces.WOOD)
	elif id in ["scree","outcrop"]:color=Surfaces.tagged(color,Surfaces.ROCK)
	elif id in ["ceramic","amphora","basin"]:color=Surfaces.tagged(color,Surfaces.GLAZE)
	elif id in ["hardware","handles","inlay","spout","letterbox","brackets","wren","ironwork","lamp_stem","lantern_cap"]:color=Surfaces.tagged(color,Surfaces.METAL)
	elif id=="jets":color=Surfaces.tagged(color,Surfaces.JET)
	if not meshes.has(key):meshes[key]=Garden.mesh(id)
	enqueue(key,pivot*pose,color)

func enqueue(id:String,pose:Transform3D,color:Color,strip:=Color.TRANSPARENT) -> void:
	# Mirroring a plan must preserve front-face winding in a MultiMesh.
	if pose.basis.determinant()<0.:pose.basis.x=-pose.basis.x
	if address.get("street",false) and not address.has("snapshot"):
		# Compress the garden to the setback, preserving the width and depth
		# needed for every model in the personal garage.
		if not address.has("snapshot") and address.kind=="home" and pose.origin.x<9.:
			pose.origin.x=9.+(pose.origin.x-9.)*.8
			pose.basis=pose.basis.scaled(Vector3(.8,1.,1.))
		var depth:=.61 if yard else .89
		pose.origin.z*=depth
		pose.basis=pose.basis.scaled(Vector3(1.,1.,depth))
	if not rows.has(id):rows[id]=[]
	var row:=[pose,color.srgb_to_linear()]
	if id=="floor_strip":row.append(strip)
	rows[id].append(row)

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
		if address.get("hasGarage",true):garage(wall,cover,glass)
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
	var post:float=Facade.GARAGE_POST if address.has("snapshot") else 1.46
	var width:float=post*2.+Facade.GARAGE_WALL
	var opening:float=post*2.-Facade.GARAGE_WALL
	part("box",10.5,3.14,-3.,width+.12,.26,6.14,cover)
	if address.has("snapshot"):
		var trim:=wall.darkened(.48)
		var roof:String=address.get("exterior",{}).get("roof",{}).get("styleId","gable")
		part("box",10.5,3.058,-2.99,width+.15,.09,6.21,CREAM)
		part("box",10.5,3.268,-2.99,width+.19,.068,6.25,cover.darkened(.29))
		if roof!="flat":
			part("hip",10.5,3.568,-3.,width+.13,.54,6.18,cover)
			part("box",10.5,3.84,-3.,width*.57,.066,.11,cover.darkened(.29))
		part("box",10.5,2.862,.008,width+.02,.298,.14,trim)
		part("box",10.5,2.733,.089,width+.03,.061,.063,CREAM)
		for s in [-1.,1.]:
			var x:float=10.5+s*post
			part("box",x,1.369,.045,.187,2.733,.113,CREAM)
			part("box",x,.223,.062,.216,.445,.128,trim)
			part("box",x,2.634,.09,.22,.17,.102,trim)
			part("box",x,2.346,.121,.152,.324,.137,INK)
			part("box",x,Facade.GARAGE_LAMP.y,.14,.133,.255,.14,BULB)
	if address.get("mine",false) and address.get("street",false):
		for side in [-1,1]:
			var x:float=10.5+side*post
			part("box",x,1.55,-3.,Facade.GARAGE_WALL,3.1,5.98,wall)
			part("box",x-side*.095,.35,-3.,.034,.7,5.943,wall.darkened(.48))
			part("box",x-side*.103,.711,-3.,.041,.042,5.942,cover)
			part("box",x-side*.132,2.638,-1.645,.04,.067,3.31,INK)
			part("box",x-side*.132,1.398,-.15,.04,2.48,.047,INK)
		for i in 7:part("box",10.5,2.662,-.218-i*.376,opening-.14,.054,.367,cover.darkened(.35))
		part("box",10.5,1.55,-5.94,width,3.1,.14,INK)
		part("box",10.5,2.92,-3.78,1.44,.06,.22,BULB)
		for side in [-1.,1.]:
			part("box",10.5,2.263,-5.94+.092*side,1.52,.57,.061,wall.darkened(.36))
			for i in 3:part("box",10.029+.471*i,2.263,-5.94+.139*side,.43,.468,.043,glass)
			for i in 7:part("box",10.5,2.051+i*.069,-5.94+.171*side,1.416,.03,.034,CREAM,.0,.4*side)
		# The grass base rises 14 mm above zero. Set the concrete slab
		# flush with the driveway and finish its edge with a drain.
		part("box",10.5,.003,-3.,width,.04,6.,Surfaces.tagged(Color("9a9ea2"),Surfaces.FLOOR.stone))
		for i in 2:part("box",10.5,.024,-2.-2.*i,opening-.07,.002,.014,Color("62676c"))
		part("box",10.5,.025,-.183,opening-.09,.006,.099,INK)
		for i in 3:part("box",10.5,.029,-.215+i*.032,opening-.085,.004,.013,Surfaces.tagged(Color("959ea4"),Surfaces.METAL))
		if address.has("snapshot"):
			for s in [-1.,1.]:
				part("box",10.5+s*(post-.28),.029,-2.998,.063,.008,5.46,CREAM)
				for i in 5:part("box",10.5+s*(post-.28),.029,.56+i*1.06,.079,.008,.62,CREAM)
	else:
		part("box",10.5,1.54,-3.,width,3.08,5.98,wall)
		part("box",10.5,1.31,.006,opening+.12,2.62,.087,INK)
		for i in 7:part("box",10.5,.201+i*.37,.067,opening-.05,.35,.056,cover)
		for i in 4:part("box",10.5+(i-1.5)*opening*.23,2.05,.107,opening*.187,.21,.046,glass)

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
	var tint:=Surfaces.tagged(tile_color(id),Surfaces.FLOOR.get(id,1))
	var cx:=x+.5
	var cz:=z+.5
	var width:=1. if id=="grass" else .999
	part("box",cx,.0,cz,width,.042,width,tint)
	if id=="grass":tufts(x,z,.022)
	elif id in ["gravel","sand"]:
		for i in 4:
			var a:=sin(15.*x+27.*z+21.*i)
			var b:=cos(19.*x+57.*z+43.*i)
			part("box",cx+.41*a,.022,cz+.41*b,.067+.024*a,.003,.044,tint.darkened(.08+.054*b))
	elif id in ["timber","brick"]:
		for i in 4:
			part("box",cx,.023,z+i*.25,.99,.003,.014,tint.darkened(.46))
			if id=="brick":part("box",x+.5*(i%2),.023,z+.125+i*.25,.016,.003,.247,tint.darkened(.46))
	else:
		part("box",cx,.024,z+.008,.996,.005,.016,tint.darkened(.31))
		part("box",x+.008,.024,cz,.016,.005,.996,tint.darkened(.32))

func canopy(id:String) -> void:
	if id=="palm":
		for i in 13:
			var tilt:float=[-.27,.3,.78][i%3]+sin(i*1.43)*.13
			var axis:=Basis(Vector3.UP,i*2.4)*Basis(Vector3.BACK,tilt)
			var tint:Color=[Color("b7d9c6"),Color("ddedc3"),Color.WHITE][i%3]
			garden("frond",tint,Transform3D(axis,Vector3.UP*(2.+.024*(i%3))))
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
			enqueue("tube",pivot*Transform3D(axes,Vector3.UP*1.42+limb*.5),Surfaces.tagged(OAK.darkened(.17),Surfaces.BARK))
			part("leaf",limb.x,2.106+rise,limb.z,.736,.883,.661,Color(palette[i%2+1]))
			part("leaf",limb.x*.71,2.412+rise,limb.z*.71,.639,.74,.679,Color(palette[i%2+2]))
		part("leaf",0,2.776,0,.842,.88,.851,Color(palette[4]))

func detail(id:String,color:Color) -> void:
	var dark:=color.darkened(.30)
	var light:=color.lightened(.15)
	match id:
		"maple","cherry","cypress","palm","topiary":
			var top:=1.42 if id=="topiary" else 2.06
			garden("ceramic",light)
			garden("mulch")
			garden("trunk",Color.WHITE,Transform3D(Basis.from_scale(Vector3(1,top-.417,1)),Vector3.UP*.417))
			canopy(id)
		"roses","lavender","hedge","planter":
			garden("boxwood",color)
			garden("bed")
			garden(id)
		"urn":
			garden("amphora",light)
			garden("handles")
		"fountain","birdbath":
			garden("basin",light)
			garden("inlay")
			garden("pool",Surfaces.tagged(Color.WHITE,Surfaces.FOUNTAIN if id=="fountain" else Surfaces.WATER))
			if id=="fountain":
				garden("spout")
				garden("jets")
			else:garden("wren")
		"bench","chair","bistro":
			var w:=.96 if id=="bench" else .59
			if id=="bistro":
				garden("table",light)
				part("tube",0,.125,0,.187,.025,.187,GOLD)
				part("tube",0,.89,0,.96,.018,.96,GOLD)
				for s in [-1,1]:
					part("tube",s*.231,.941,0,.312,.024,.312,CREAM)
					part("tube",s*.231,.955,0,.246,.01,.246,Color("e4c796"))
					part("box",s*.214,.938,.211,.223,.018,.081,INK)
					part("box",s*.214,.95,.211,.037,.011,.087,GOLD)
				garden("bouquet",Color.WHITE,Transform3D(Basis.IDENTITY,Vector3(0,0,-.114)))
			else:
				garden("seat",light,Transform3D(Basis.from_scale(Vector3(w/.96,1,1)),Vector3.ZERO))
				for s in [-1,1]:
					garden("ironwork",Color.WHITE,Transform3D(Basis.IDENTITY,Vector3(s*w*.393,0,0)))
				part("box",0,.269,0,w*.78,.043,.061,INK)
		"lamp","lantern","bollard":
			var h:=2.06 if id=="lamp" else .69 if id=="bollard" else .29
			garden("lamp_stem",color,Transform3D(Basis.from_scale(Vector3(1,h,1)),Vector3.ZERO))
			part("tube",0,h-.016,0,.335,.024,.335,GOLD)
			if id=="bollard":
				part("tube",0,h+.051,0,.268,.102,.268,BULB)
				part("tube",0,h+.124,0,.319,.044,.319,dark)
				for i in 4:
					var a:=TAU*(i+.5)/4.
					part("tube",cos(a)*.137,h+.051,sin(a)*.137,.021,.11,.021,INK)
			else:
				part("tube",0,h+.022,0,.431,.046,.431,dark)
				part("tube",0,h+.233,0,.327,.378,.327,BULB)
				for s in [-1,1]:
					for t in [-1,1]:part("box",s*.126,h+.226,t*.126,.032,.397,.032,dark)
				part("tube",0,h+.117,0,.376,.026,.376,GOLD)
				part("tube",0,h+.376,0,.379,.023,.379,dark)
				garden("lantern_cap",color,Transform3D(Basis.IDENTITY,Vector3.UP*h))
		"mailbox":
			garden("post")
			garden("letterbox",color)
			garden("brackets")
		"fence":
			garden("pickets",light)
			garden("hardware")
		"rock":
			garden("outcrop",light.lerp(Color("afb8bd"),.27))
			garden("scree")
		"sign":
			garden("easel",light)
			var base:=pivot
			for i in 2:
				part("box",.5*(i*2.-1.)*.51,1.131,0,.124,.04,.122,GOLD)
				pivot=base*Transform3D(Basis(Vector3.UP,i*PI),Vector3.ZERO)*Transform3D(
					Basis(Vector3.RIGHT,-.215),Vector3(0,.744,.128))
				sign_face(color)
				pivot=base

func sign_face(color:Color) -> void:
	part("box",0,0,0,.806,.701,.065,Surfaces.tagged(color,Surfaces.WOOD))
	part("box",0,0,.035,.696,.612,.017,INK)
	for s in [-1,1]:
		part("box",s*.354,0,.042,.012,.636,.011,GOLD)
		part("box",0,s*.313,.042,.701,.009,.011,GOLD)
		part("box",s*.238,-.331,.072,.137,.021,.022,CREAM,0.,.21)
	# Raised steam strokes and a pair of ruled chalk flourishes.
	part("pot",-.029,.017,.049,.274,.161,.019,CREAM)
	part("box",0,-.089,.049,.416,.023,.019,GOLD)
	for y in [-.029,.051]:part("box",.137,y,.049,.092,.019,.018,CREAM)
	part("box",.18,.011,.049,.024,.103,.018,CREAM)
	for s in [-1,1]:
		for i in 5:
			part("box",s*.051+.009*sin(i*1.39),.14+i*.023,.049,.016,.032,.017,CREAM,-.44*cos(i*1.39))
		part("box",s*.142,-.196,.049,.21,.018,.019,CREAM,s*.095)
	part("box",0,-.198,.049,.049,.049,.019,GOLD,PI*.25)

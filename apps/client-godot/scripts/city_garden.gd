extends RefCounted
## Estate gardens and drives in street metres. The caller supplies the level
## site, road and house, then bakes the shared block after all planting.
const Grove=preload("res://scripts/street_grove.gd")
const Yard=preload("res://scripts/exterior_art.gd")
const Facade=preload("res://scripts/home_facade.gd")
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const LIMESTONE:="dcc8a8"+Tag.PAVING
const SLATE:="526375"+Tag.SLATE
const IRON:="254346"+Tag.METAL
const COPPER:="b87447"+Tag.METAL
const PATINA:="39827b"+Tag.METAL
const BRASS:="e8b661"+Tag.BRUSHED
const LAMP:="ffe1a6"+Tag.LAMP
const SOIL:="654c3d"+Tag.GRAVEL
const WALK:=252. # The public walk starts 10 m before the street axis.
const APRON:=5.5 # Front edge of the normal garage slab and footpath.
const COURT:=54.

# A full-size 28 m house site sits inside the landscaped 500 m deed.
# The garage faces the same road and occupies the inner wing. Use the
# normal home frame, door, window furniture and collision builder.
static func address(house:Dictionary,id:String,variant:int,center:Vector2,side:float) -> Dictionary:
	var inner:=1. if fposmod(center.x,40.)<20. else -1.
	var exterior:Dictionary=house.exterior.duplicate(true)
	exterior.garageSide="left" if inner==side else "right"
	return {"id":id,"kind":"home","name":["Linden Avenue","Rosewater Hall","Copper Meadow"][variant],
		"x":center.x,"z":center.y-Facade.FRONT*side,"facing":side,"style":variant,
		"mine":true,"accessible":true,"lit":true,"hasGarage":true,"residential":true,"walkAllFloors":true,
		"stories":house.stories,"snapshot":house.snapshot,"exterior":exterior,"parcelShape":"block"}

static func bay(center:Vector2,side:float) -> Vector2:
	var inner:=1. if fposmod(center.x,40.)<20. else -1.
	return center+Vector2(inner*(Facade.LOT*.5-Facade.PORCH-Facade.DRIVE+3.),-side*Facade.BAY_DEPTH)

static func plant(block,region:String,variant:int,center:Vector2,side:float,place:Dictionary={},jobs=null) -> void:
	var art:=Yard.new()
	art.surface=block._paint
	# A cancelled approach frees any unbaked rows with the hidden block.
	block.add_child(art)
	var steps:Array[Callable]=[drive.bind(block,art,variant,center,side)]
	for flank:float in [-1.,1.]:
		steps.append(gate.bind(block,center+Vector2(28.*flank,237.*side),flank,variant))
		match variant:
			0:steps.append(avenue.bind(block,region,center,flank,side))
			1:steps.append(parterre.bind(block,art,region,center,flank,side))
			2:steps.append(meadow.bind(block,art,region,center,flank,side))
	steps.append(grounds.bind(block,art,region,variant,center,side,place))
	steps.append(finish.bind(block,art))
	if jobs!=null:jobs.append_array(steps)
	else:
		for step in steps:step.call()

static func finish(block,art:Yard) -> void:
	# Basin, spray and flowers retain their authored UVs and relief. Group
	# both sides in one instancer per profile. The block owns their lifetime.
	if art.rows:art.bake(block)
	art.free()

# One static planting pass, shared by the live address and the drive test.
# Leave fields beyond the trees. A first lot-wide edit replaces the entire
# preset garden, including its collision, with the player's actual design.
static func grounds(block,art:Yard,region:String,variant:int,c:Vector2,side:float,place:Dictionary) -> void:
	var rng:RandomNumberGenerator=block._rng
	var palette:=["365335","517139","748b38","638a45"]
	var flowers:String=["planter","roses","lavender"][variant]
	# A broken windbreak across the back lawn, with shorter saplings and
	# broad understory groups. Both layers use the block's usual batches.
	for flank:float in [-1.,1.]:
		for i in 10:
			var p:=c+Vector2(flank*(3.5+i*7.4+rng.randf_range(-1.7,1.7)),-side*rng.randf_range(33.,48.))
			tree(block,region,p,rng.randf_range(1.7,2.62))
			if i%3!=0:tree(block,region,p+Vector2(flank*3.1,side*5.4),rng.randf_range(1.03,1.53))
			for n in 4:
				var height:=rng.randf_range(.91,2.42)
				var pos:=Vector3(p.x+flank*(n*1.47-1.5),height*.397,p.y+side*rng.randf_range(1.,3.))
				Grove.spray(block,pos,Vector3(3.46,height,2.62),n*2.147,palette[(n+i)%4])
		for i in 8:
			var p:=c+Vector2(flank*rng.randf_range(32.,42.),side*(-26.+i*7.6))
			tree(block,region,p,rng.randf_range(1.32,2.27))
			for n in 3:
				var pos:=Vector3(p.x-flank*rng.randf_range(.5,2.),.48,p.y+n*1.2-1.35)
				Grove.spray(block,pos,Vector3(1.95,1.28,1.91),i*1.39+n,palette[(n+i)%4])
		# Infilling shrubs with a few breaks between the taller trees.
		for i in 24:
			if i%9==6:continue
			var z:float=side*(-27.+2.58*i)
			var h:=1.82+.71*sin(i*1.48)
			var pos:=Vector3(c.x+flank*(43.+sin(i*.72)*3.),h*.39,c.y+z)
			Grove.spray(block,pos,Vector3(3.21,h,4.97),i*1.17,palette[(i+1)%4])
		# Frame both sides of the forecourt, beyond the 40 m turning pad.
		# Two gaps give access to the longer lawns from the parked cars.
		for i in 4:
			var trunk:=c+Vector2(flank*(26.45+sin(i*3.65)*.74),side*(-10.+i*9.4))
			tree(block,region,trunk,1.48+sin(i*2.17)*.24)
			for n in 6:
				var angle:=n*TAU/6.
				var pos:=Vector3(trunk.x+cos(angle)*.99,.36,trunk.y+sin(angle)*.99)
				Grove.spray(block,pos,Vector3(1.53,.89,1.47),angle,palette[(n+i)%4])
		for z in [4.,13.8,22.4]:
			var p:=c+Vector2(flank*21.51,side*z)
			border(block,art,p,flank,flowers)
	# Never drop default ornaments over a player's garden, moved garage
	# or additional entrances. On the starter manor use its actual door.
	var design:Dictionary=place.get("exterior",{})
	if design.get("objects",[]) or design.get("tiles",[]) or design.get("grounds","lawn")!="lawn":return
	var inner:=1. if fposmod(c.x,40.)<20. else -1.
	var offset:float=Facade.entry_offset(place) if place else inner*(10.+Facade.LOT*.5-Facade.PORCH)+side*Facade.ENTRY_SHIFT
	for flank:float in [-1.,1.]:
		var end:=c+Vector2(offset+flank*2.05,side*3.78)
		solid(block,end,.71,.71)
		block._box(end.x,.083,end.y,.71,.166,.71,SLATE)
		block._box(end.x,.31,end.y,.58,.29,.58,LIMESTONE)
		block._box(end.x,.48,end.y,.66,.07,.66,SLATE)
		art.pivot=Transform3D(Basis.from_scale(Vector3.ONE*1.09),Vector3(end.x,.515,end.y))
		art.detail("lantern",Color("254346"))
		var p:=c+Vector2(offset+flank*2.7,side*1.47)
		var width:=2.74
		solid(block,p,width,1.42)
		block._box(p.x,.14,p.y,width,.28,1.42,LIMESTONE)
		block._box(p.x,.284,p.y,width-.15,.04,1.27,SOIL)
		for j in 2:
			var x:=p.x+(j-.5)*1.27
			art.pivot=Transform3D(Basis.from_scale(Vector3(1.44,1.38,.96)),Vector3(x,-.18,p.y-side*.253))
			art.garden("hedge")
			art.pivot=Transform3D(Basis.from_scale(Vector3(1.33,1.42,1.06)),Vector3(x,-.17,p.y+side*.32))
			art.garden(flowers)
	art.pivot=Transform3D.IDENTITY

static func border(block,art:Yard,p:Vector2,flank:float,flowers:String) -> void:
	solid(block,p,1.99,6.48)
	block._box(p.x,.118,p.y,1.99,.236,6.48,SLATE)
	block._box(p.x,.253,p.y,2.04,.077,6.53,LIMESTONE)
	block._box(p.x,.299,p.y,1.82,.032,6.27,SOIL)
	var turn:=Basis(Vector3.UP,PI*.5)
	for j in 4:
		var z:=p.y+(j-1.5)*1.55
		art.pivot=Transform3D(turn*Basis.from_scale(Vector3(1.81,1.6,1.26)),Vector3(p.x+flank*.373,-.23,z))
		art.garden("hedge")
		art.pivot=Transform3D(turn*Basis.from_scale(Vector3(1.55,1.24,1.37)),Vector3(p.x-flank*.47,-.115,z))
		art.garden(flowers)

static func drive(block,art:Yard,variant:int,center:Vector2,side:float) -> void:
	var finish:String=["808282"+Tag.ASPHALT,"b7a894"+Tag.GRAVEL,"999589"+Tag.PAVING][variant]
	var stop:=23.5
	var court_z:=center.y+side*(stop+APRON)*.5
	# Flush with the four-metre garage apron and the stone footpath.
	block._box(center.x,0.,court_z,40.,.042,stop-APRON,"aca89e"+Tag.PAVING)
	var mid:=center.y+side*(WALK+stop)*.5
	block._box(center.x,0.,mid,9.6,.042,WALK-stop,finish)
	for s:float in [-1.,1.]:
		# A stone threshold marks the pedestrian strip at the house.
		var crossing:=center.y+side*(APRON+1.08)
		block._box(center.x+s*10.,.011,crossing,20.,.04,2.16,"c1b197"+Tag.PAVING)
		for offset:float in [-.92,.92]:
			block._box(center.x+s*10.,.021,crossing+offset,20.,.04,.125,SLATE)
		for k in 16:
			block._box(center.x+s*(k*1.25+.625),.017,crossing,.036,.04,1.73,"766958"+Tag.PAVING)
		block._box(center.x+s*4.94,0.,mid,.28,.048,WALK-stop,SLATE)
		block._box(center.x+s*12.54,0.,center.y+side*(stop-.16),14.92,.06,.32,SLATE)
		# Three bays against each outer edge. Keep the centre free so a
		# long car can turn and reverse into either mirrored garage.
		for i in 4:
			block._box(center.x+16.9*s,.024,center.y+(9.4+i*3.36)*side,5.8,.006,.085,LIMESTONE)
		for i in 3:
			block._box(center.x+19.58*s,.074,center.y+(11.08+i*3.36)*side,.25,.108,1.82,SLATE)
	if variant==2:
		# A continuous curved edge, without overlapping coplanar strips.
		# The road passes through the shallow stacked discs at grade.
		var z:=center.y+side*COURT
		art.part("tube",center.x,0.,z,67.,.062,67.,Color(SLATE))
		art.part("tube",center.x,0.,z,65.8,.076,65.8,Color(LIMESTONE))
		art.part("tube",center.x,0.,z,64.7,.09,64.7,Color(finish))

static func solid(block,at:Vector2,width:float,depth:float) -> void:
	var size:=Vector2(width,depth)
	block.solids.append(Rect2(at-size*.5,size))

static func tree(block,region:String,at:Vector2,scale:float) -> void:
	Grove.tree(block,at.x,at.y,scale,region)
	solid(block,at,.42*scale,.42*scale)

static func pier(block,p:Vector2,height:float,stone:String) -> void:
	solid(block,p,1.14,1.14)
	block._box(p.x,.14,p.y,1.14,.28,1.14,SLATE)
	block._box(p.x,height*.5,p.y,.88,height,.88,stone)
	for h:float in [.32,height-.23]:
		block._box(p.x,h,p.y,.96,.089,.96,LIMESTONE)
	block._box(p.x,height,p.y,1.09,.153,1.09,SLATE)
	block._box(p.x,height+.116,p.y,.83,.084,.83,BRASS)
	block._box(p.x,height+.55,p.y,.49,.796,.49,LAMP)
	for sx:float in [-1.,1.]:
		for sz:float in [-1.,1.]:
			block._box(p.x+sx*.247,height+.55,p.y+sz*.247,.058,.826,.058,IRON)
	block._box(p.x,height+.976,p.y,.744,.102,.744,IRON)
	block._box(p.x,height+1.07,p.y,.526,.093,.526,PATINA)
	block._box(p.x,height+1.19,p.y,.159,.158,.159,BRASS)

static func gate(block,p:Vector2,flank:float,variant:int) -> void:
	var stone:String=["a35540"+Tag.BRICK,LIMESTONE,"8b9c9a"+Tag.SLATE][variant]
	pier(block,p,3.18,stone)
	pier(block,p+Vector2(12.*flank,0.),2.36,stone)
	var mid:=p.x+6.*flank
	solid(block,Vector2(mid,p.y),11.,.48)
	block._box(mid,.27,p.y,11.1,.54,.48,stone)
	block._box(mid,.572,p.y,11.1,.08,.57,LIMESTONE)
	for y:float in [.72,1.66]:block._box(mid,y,p.y,11.1,.084,.12,IRON)
	for i in 27:
		var x:=mid+(i-13)*.405
		var h:=1.87+.32*cos(PI*i/26.)
		block._box(x,.6+h*.5,p.y,.064,h,.064,IRON)
		block._box(x,.604+h,p.y,.132,.132,.092,BRASS,PI*.25)

static func avenue(block,region:String,center:Vector2,flank:float,side:float) -> void:
	# Deliberately stagger the outer row. The inner trunks mark a steady
	# rhythm on approach, with an opening to a seat after every third pair.
	for i in 15:
		var p:=center+Vector2(flank*34.,side*(36.+13.*i))
		tree(block,region,p,block._rng.randf_range(1.51,1.86))
		if i%2==0:
			tree(block,region,p+Vector2(flank*10.,side*5.8),1.43)
		if i%3==1:
			block.bench(p+Vector2(-flank*5.5,side*4.),flank)
		else:
			var bed:=p-Vector2(flank*4.6,0.)
			solid(block,bed,1.92,4.54)
			block._box(bed.x,.145,bed.y,1.92,.29,4.54,"af6651"+Tag.BRICK)
			block._box(bed.x,.311,bed.y,1.97,.085,4.61,LIMESTONE)
			block._box(bed.x,.365,bed.y,1.65,.04,4.27,SOIL)
			block.flowers(bed,.36,"ffd37c" if i%2 else "e37b60")

static func parterre(block,art:Yard,region:String,center:Vector2,flank:float,side:float) -> void:
	# Two open cross paths frame each fountain. The stone lip around the
	# planted quadrants is solid. The exposed paths remain walkable.
	var court:=center+Vector2(flank*48.,side*69.)
	art.pivot=Transform3D(Basis.from_scale(Vector3(4.,2.86,4.)),Vector3(court.x,.12,court.y))
	art.detail("fountain",Color("89bcb5"))
	block._box(court.x,.06,court.y,4.16,.12,4.16,SLATE)
	solid(block,court,4.16,4.16)
	for s:float in [-1.,1.]:
		block.bench(court+Vector2(5.6*s,0.),s)
		for t:float in [-1.,1.]:
			var bed:=court+Vector2(s*8.6,t*8.6)
			solid(block,bed,9.82,9.82)
			block._box(bed.x,.146,bed.y,9.82,.292,9.82,LIMESTONE)
			block._box(bed.x,.301,bed.y,9.39,.039,9.39,SOIL)
			tree(block,region,bed+Vector2(s*7.,t*7.),1.13)
			for edge:float in [-1.,1.]:
				for j in range(-2,3):
					var x:float=bed.x+1.68*j
					art.pivot=Transform3D(Basis.from_scale(Vector3(1.86,.95,1.68)),Vector3(x,-.015,bed.y+edge*4.04))
					art.garden("hedge")
					art.pivot.origin.z=bed.y+edge*2.38
					art.garden("lavender" if s*t>0. else "roses")
				block.flowers(bed+Vector2(edge*3.,0.),.32,"ffe2ac")
			var vase:=Vector3(bed.x,.32,bed.y)
			art.pivot=Transform3D(Basis.from_scale(Vector3.ONE*2.22),vase)
			art.detail("urn",Color("cc6742"))
	for i in 8:
		var p:=center+Vector2(34.*flank,(98.+17.5*i)*side)
		tree(block,region,p,1.42)
		if i%2==0:pier(block,p+Vector2(-flank*5.,0.),1.57,LIMESTONE)

static func meadow(block,art:Yard,region:String,center:Vector2,flank:float,side:float) -> void:
	var court:=center+Vector2(0.,COURT*side)
	# Crescent borders follow the two outer arcs of the visitor court.
	# Gaps on both axes lead to the bronze sculptures and the meadow.
	for k in range(-7,8):
		if absi(k)<=1:continue
		var angle:float=k*.092
		var normal:=Vector2(flank*cos(angle),side*sin(angle))
		var at:=court+normal*35.
		var frame:=Basis(Vector3.UP,-normal.angle())
		var size:=Vector3(1.05,.31,3.18)
		var bed:=Transform3D(frame*Basis.from_scale(size),Vector3(at.x,.155,at.y))
		block._boxes.append([bed,LIMESTONE])
		var extent:=bed*AABB(-Vector3.ONE*.5,Vector3.ONE)
		solid(block,at,extent.size.x,extent.size.z)
		for offset:float in [-.98,0.,.98]:
			var p:=at+normal.orthogonal()*offset
			art.pivot=Transform3D(frame*Basis(Vector3.UP,PI*.5),Vector3(p.x,-.04,p.y))
			art.garden("planter")
		if absi(k)%2==1:tree(block,region,court+normal*43.,1.36)
	sculpture(block,court+Vector2(flank*39.,0.),flank)
	for i in 9:
		var p:=center+Vector2(flank*(37.+6.*sin(i*1.84)),(112.+14.56*i)*side)
		tree(block,region,p+Vector2(flank*8.,0.),block._rng.randf_range(1.16,1.67))
		for j in 11:
			var angle:=j*2.4+i
			var at:=p+Vector2(cos(angle),sin(angle))*sqrt(j)*1.13
			var spin:=Basis(Vector3.UP,angle)
			var scale:float=block._rng.randf_range(1.18,1.74)
			art.pivot=Transform3D(spin*Basis.from_scale(Vector3.ONE*scale),Vector3(at.x,-.347*scale,at.y))
			art.garden("lavender" if (j+i)%3==0 else "planter")
			art.pivot.origin.y=.014
			art.garden("turf")

static func sculpture(block,p:Vector2,flank:float) -> void:
	# Interlocking copper and verdigris rings rise from a stepped plinth.
	solid(block,p,3.2,3.2)
	block._box(p.x,.18,p.y,3.2,.36,3.2,SLATE)
	block._box(p.x,.68,p.y,2.84,.64,2.84,LIMESTONE)
	block._box(p.x,1.027,p.y,2.88,.054,2.88,BRASS)
	block._box(p.x,1.21,p.y,.72,.4,.72,IRON)
	for ring in 2:
		var radius:=1.99-.23*ring
		var axis:=Basis(Vector3.UP,flank*(.42+1.23*ring))*Basis(Vector3.RIGHT,.26 if ring else -.18)
		var pivot:=Vector3(p.x,1.29+radius,p.y)
		for i in 28:
			var arc:=axis*Basis(Vector3.BACK,i*TAU/28.)
			var size:=Vector3(2.*radius*tan(PI/28.)+.022,.229,.243)
			block._boxes.append([Transform3D(arc*Basis.from_scale(size),pivot+arc.y*radius),COPPER if ring else PATINA])

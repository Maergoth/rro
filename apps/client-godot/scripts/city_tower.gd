extends RefCounted
## A single stair core rises through the whole block. Keep the 2.35 m
## approach beside its first flight open right through to the landing.
const Stair=preload("res://scripts/apartment_stairs.gd")
const Facade=preload("res://scripts/home_facade.gd")
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const FRAME:="334553"+Tag.METAL
const UI=preload("res://scripts/atlas_ui.gd")
const STEEL:="83939a"+Tag.BRUSHED
const OPAL:="ffdb95"+Tag.LAMP
# Exterior glazing carries the two day/night window finishes used by
# commute_surface. Tint and occupancy stay constant across a floor swap.
const GLAZE:="334556dd"
const WARM:="536570de"
const H:=Facade.STOREY
const FACE:float=Stair.END+.12
const KEY:=[["c4c5be","36596c","d64b36"],["9c9e9c","274052","197e90"],["ba8f71","473f47","d69232"],["e3d8c4","576571","7d3d51"]]

static func closed(block,stair:Stair,occupied:Array) -> void:
	# The only shared geometry that changes with the active landing.
	# Leave 50 mm above the infill for the upstairs 38 mm floor finish.
	var seed_id:=posmod(hash(stair.site),100001)
	var band:String=KEY[posmod(hash(stair.site),KEY.size())][1]+Tag.METAL
	for i in stair.levels:
		if i in occupied:continue
		var y:=H*i
		if i<stair.end_flight:stair.closed_door(block,y)
		var infill:=H-.05
		var side_glass:=WARM if posmod(seed_id+i*13+1,7)<3 else GLAZE
		stair.part(block,0.,y+infill*.5,-1.96,6.34,infill,4.05,band)
		stair.part(block,0.,y+H*.52,-4.04,5.4,H*.72,.13,side_glass)
		stair.part(block,0.,y+H*.52,-4.12,.1,H*.77,.11,STEEL)

static func build(block,lot:Dictionary,place:Dictionary) -> void:
	var door:=Vector2(place.x+block.door_offset(place),place.z+lot.facing*Facade.FRONT)
	var stair:=Stair.new(place,door)
	block.apartments_by_id[lot.id]=stair
	stair.build(block,0,range(stair.levels))
	if not place.get("separateFlats",false):closed(block,stair,place.sharedFloors)
	stair.barrier(block,-.25,-2.,5.,4.)
	var seed_id:=posmod(hash(lot.id),100001)
	var scheme:Array=KEY[posmod(hash(lot.id),KEY.size())]
	var tile:String=scheme[0]+Tag.TILE
	var band:String=scheme[1]+Tag.METAL
	var accent:String=scheme[2]+Tag.ENAMEL
	var half:float=lot.width*.5-.16
	var dx:float=(lot.centerX-stair.origin.x)*lot.facing
	var height:=stair.levels*H
	var rear:float=-minf(lot.depth-6.22,10.)
	var full:=half*2.
	var japanese:bool=lot.region.begins_with("jp-")
	var stone:bool=lot.region.begins_with("fr-") or lot.region.begins_with("gb-")
	if stone:
		tile=("d9c7a4"+Tag.PAVING if lot.region.begins_with("fr-") else "ad6951"+Tag.BRICK)
		band="594a43"+Tag.METAL
	elif lot.region.begins_with("mx-"):
		tile=["eba865","e48f68","f3dfaf","80b1aa"][seed_id%4]+Tag.TILE
		band="534737"+Tag.WOOD

	# Parapet, cap flashing and recessed rooftop plant. The roof seals
	# the stair and the actual apartment ceiling in the same frame.
	stair.part(block,dx,height+.085,(FACE+rear)*.5,full,.17,FACE-rear+.1,band)
	for depth:float in [rear,FACE]:
		stair.part(block,dx,height+.40,depth,full,.62,.16,tile)
		stair.part(block,dx,height+.74,depth,full+.12,.075,.21,STEEL)
	for s:float in [-1.,1.]:
		stair.part(block,dx+s*(half-.08),height+.41,(FACE+rear)*.5,.16,.6,FACE-rear,band)
	stair.part(block,0.,height+.77,2.,3.6,1.5,3.7,tile)
	stair.part(block,0.,height+1.56,2.,3.8,.16,3.86,band)
	for i in 3:
		stair.part(block,dx-1.9+1.9*i,height+.6,-1.6,1.42,.98,1.56,STEEL)
		stair.part(block,dx-1.9+1.9*i,height+1.1,-1.6,1.16,.06,1.27,FRAME)
	# Glazed lantern at the return of each stair. At street level the
	# right bay is a sheltered through-passage, clear on both sides.
	stair.part(block,0.,height*.5,FACE,3.13,height,.08,GLAZE)
	for x:float in [-1.53,-.51,.51,1.53]:
		stair.part(block,x,height*.5,FACE+.07,.09,height,.14,band)
	for s:float in [-1.,1.]:
		var edge:=half+dx*s
		var inner:=1.59
		var w:=edge-inner
		var mid:=s*(inner+w*.5)
		var start:=H if s>0. else 0.
		# The street wings return around the apartment windows. Leave a
		# narrow light well behind each side pane. Recess the central
		# balconies on the back, directly outside the occupied room.
		var inner_edge:=3.16
		var wing:=edge-inner_edge
		var flank:=s*(inner_edge+wing*.5)
		var side_span:float=FACE-rear
		var side_mid:float=(FACE+rear)*.5
		stair.part(block,flank,height*.5,(rear+1.7)*.5,wing,height,1.7-rear,tile)
		stair.barrier(block,flank,(rear+1.7)*.5,wing,1.7-rear)
		stair.part(block,s*(edge-.05),height*.5,side_mid,.105,height,side_span,tile)
		stair.part(block,s*edge,height*.5,rear+1.42,.13,height,2.5,band)
		stair.part(block,s*edge,height*.5,FACE-1.7,.12,height,.59,band)
		stair.part(block,s*(edge+.044),height*.5,side_mid-.18,.075,height,.16,FRAME)
		for i in stair.levels:
			var top:=H*(i+1)
			var side_glass:=WARM if posmod(seed_id+i*13+int(s),7)<3 else GLAZE
			stair.part(block,s*(edge+.026),top-H*.47,side_mid+.43,.1,H*.54,side_span*.49,side_glass)
			stair.part(block,s*(edge+.07),top-H*.73,side_mid+.43,.14,.12,side_span*.5,STEEL)
			stair.part(block,s*(edge+.03),top-H*.47,rear+1.43,.112,H*.69,1.04,side_glass)
			stair.part(block,flank,top-H*.47,rear-.036,wing*.69,H*.62,.095,side_glass)
			stair.part(block,flank,top-H*.82,rear-.092,wing*.83,.13,.27,band)
			if s<0.:continue
			# Stop the balcony at the back wall. Its lip and the metal
			# ceiling over the lobby must not overlap the flat's oak tiles.
			var apron:=-4.04-rear
			stair.part(block,0.,top-H+.02,rear+apron*.5,6.38,.17,apron,tile)
			stair.part(block,0.,top-H+.51,rear,6.36,.89,.115,band)
			stair.part(block,0.,top-H+1.,rear,6.4,.079,.15,STEEL)
		var depth:float=FACE-Stair.LAND-.12
		stair.part(block,mid,(height+start)*.5,FACE-depth*.5,w,height-start,depth,band)
		if s<0.:
			stair.barrier(block,mid,FACE-depth*.5,w,depth)
		else:
			var pier:=edge-3.32
			stair.part(block,3.32+pier*.5,H*.5,FACE-depth*.5,pier,H,depth,tile)
			stair.barrier(block,3.32+pier*.5,FACE-depth*.5,pier,depth)
			stair.part(block,2.46,H-.15,FACE-depth*.5,1.76,.22,depth,band)
			stair.part(block,2.46,H-.29,FACE-depth*.5,.12,.06,depth*.83,OPAL)
		stair.part(block,s*(edge-.18),height*.5,FACE-.25,.38,height,.88,tile)
		stair.part(block,s*1.68,height*.5,FACE+.05,.22,height,.26,band)
		if s<0. and japanese and w>2.4:
			# Street-level timber screen and bronze drip edge. The blade
			# starts above this eave. Never cross into the open right bay.
			var span:=w-.46
			var bronze:="ac8057"+Tag.BRUSHED
			var lattice:="874a2a"+Tag.WOOD
			stair.part(block,mid,.23,FACE+.088,span,.46,.25,FRAME)
			stair.part(block,mid,.47,FACE+.16,span,.038,.19,bronze)
			stair.part(block,mid,H-.26,FACE+.20,span+.18,.15,.54,band)
			stair.part(block,mid,H-.227,FACE+.478,span+.21,.046,.04,bronze)
			stair.part(block,mid,H-.35,FACE+.265,span-.15,.05,.12,OPAL)
			for side:float in [-1.,1.]:
				var post:=mid+side*(span*.5-.074)
				stair.part(block,post,H*.5,FACE+.125,.14,H-.46,.22,lattice)
				stair.part(block,post,.31,FACE+.13,.162,.16,.236,bronze)
			var slats:=clampi(floori(span*2.),4,13)
			var x0:=mid-span*.5+.23
			for j in slats:
				stair.part(block,x0+.112*j,H*.5+.035,FACE+.175,.052,H-.76,.142,lattice)
		elif s<0.:
			for j in 6:
				stair.part(block,mid-w*.31+.146*j,H*.5,FACE+.19,.073,H-.23,.13,"96603f"+Tag.WOOD)
		elif edge>4.5:
			# Brushed post boxes recessed into the entrance pier.
			stair.part(block,3.98,1.23,FACE+.045,1.15,1.43,.16,band)
			for n in mini(stair.levels-1,20):
				var column:=3.61+.245*(n%4)
				var row:=1.74-.251*floorf(n/4.)
				stair.part(block,column,row,FACE+.14,.229,.225,.044,STEEL)
				stair.part(block,column,row+.03,FACE+.17,.164,.025,.027,FRAME)
		for i in stair.levels:
			var y:=i*H
			stair.part(block,mid,y+H-.14,FACE+.07,w,.275,.35,tile)
			if i==0 and s>0.:continue
			if i==0 and japanese and w>2.4:
				stair.part(block,mid,H*.5+.035,FACE+.025,w-.58,H-.79,.085,WARM)
				stair.part(block,mid,H*.5+.035,FACE+.108,.082,H-.79,.12,FRAME)
				continue
			var tint:=GLAZE if (seed_id+i*7+int(s))%5 else WARM
			stair.part(block,mid,y+H*.54,FACE+.025,w-.58,H*.63,.085,tint)
			stair.part(block,mid,y+H*.54,FACE+.10,.09,H*.66,.12,FRAME)
			stair.part(block,mid,y+.52,FACE+.135,w-.38,.105,.32,STEEL)
			if stone:
				for col:float in [-1.,1.]:
					stair.part(block,mid+col*w*.24,y+H*.54,FACE+.12,.17,H*.93,.24,tile)
				stair.part(block,mid,y+.93,FACE+.25,w-.32,.09,.09,FRAME)
			elif japanese and seed_id%3==2:
				stair.part(block,mid+s*(w*.38),y+H*.56,FACE+.19,.32,H*.81,.26,band)
			if seed_id%3==1:
				stair.part(block,mid,y+.41,FACE+.22,w-.16,.63,.12,tile)
				stair.part(block,mid,y+.8,FACE+.23,w-.08,.08,.17,band)
	for i in stair.levels:
		var y:=i*H
		stair.part(block,0.,y+H*.5,FACE+.065,3.14,.31,.2,band)
		stair.part(block,0.,y+H*.5+.17,FACE+.11,3.14,.055,.16,STEEL)
	# The street canopy and its address are fixed to the open bay.
	stair.part(block,2.46,H-.14,FACE+.24,2.67,.29,.62,accent)
	stair.part(block,2.46,H-.32,FACE+.35,2.21,.055,.17,OPAL)
	if japanese:
		# The enamel blade belongs to this address. From further down
		# the pavement both faces identify the same apartment building.
		var blade_x:=dx-half+.68
		var blade_z:=FACE+.38
		var high:=minf(height-.2,8.4+float(seed_id%5))
		var h:=high-3.
		stair.part(block,blade_x,3.+h*.5,blade_z,.77,h,.34,band)
		stair.part(block,blade_x,3.+h*.5,blade_z+.18,.685,h-.15,.045,accent)
		for s:float in [-1.,1.]:
			stair.part(block,blade_x+s*.327,3.+h*.5,blade_z+.214,.023,h-.24,.026,OPAL)
		var title:String=["AOI","MORI","KIRI","SORA","KAI","REN","UME","NAGI","TSUKI","AKARI"][seed_id%10]
		var text:=Label3D.new()
		text.font=UI.font(840)
		text.text="\n".join(title.split(""))
		text.font_size=64
		text.outline_size=0
		text.pixel_size=minf(.0105,(h-.66)/(90.*title.length()))
		var blade:=stair.point(blade_x,blade_z+.219)
		text.position=Vector3(blade.x,3.04+h*.5,blade.y)
		text.modulate=Color("fff6d9")
		text.rotation.y=PI if lot.facing<0. else 0.
		text.visibility_range_end=98.
		block.add_child(text)
	var number:=Label3D.new()
	number.font=UI.font(840)
	number.text=lot.address
	number.pixel_size=minf(.0048,2.34/number.font.get_string_size(number.text,HORIZONTAL_ALIGNMENT_LEFT,-1,56).x)
	var pos:=stair.point(2.46,FACE+.562)
	number.position=Vector3(pos.x,H-.09,pos.y)
	number.rotation.y=PI if lot.facing<0. else 0.
	number.font_size=56
	number.outline_size=0
	number.modulate=Color("fff7d5")
	number.visibility_range_end=38.
	block.add_child(number)

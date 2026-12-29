extends RefCounted
## A single stair core rises through the whole block. Keep the 2.35 m
## approach beside its first flight open right through to the landing.
const Stair=preload("res://scripts/apartment_stairs.gd")
const Roof=preload("res://scripts/city_tower_roof.gd")
const Street=preload("res://scripts/city_tower_front.gd")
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
# Each regional window is one floor high. Use the same world-addressed
# pane shader as tall curtain walls so occupied rooms vary by floor.
const BAY:="334556e6"
const BAY_WARM:="536570e6"
const MAIL:="9caaacdf"
const H:=Facade.STOREY
const FACE:float=Roof.FACE
const KEY:=[["c4c5be","36596c","d64b36"],["9c9e9c","274052","197e90"],["ba8f71","473f47","d69232"],["e3d8c4","576571","7d3d51"]]
const MEXICO:=["eba865","e48f68","f3dfaf","80b1aa"]

# Return the same cladding at both distances. The foreground adds the
# paving, brick or tile finish to this colour when building the mesh.
static func wall_color(region:String,seed_id:int,base:String) -> String:
	if region.begins_with("fr-"):return "d9c7a4"
	if region.begins_with("gb-"):return "ad6951"
	if region.begins_with("mx-"):return MEXICO[seed_id%4]
	return base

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
	var tile:=wall_color(lot.region,seed_id,scheme[0])
	var band:String=scheme[1]+Tag.METAL
	var accent:String=scheme[2]+Tag.ENAMEL
	var half:float=lot.width*.5-.16
	var dx:float=(lot.centerX-stair.origin.x)*lot.facing
	var height:=stair.levels*H
	var rear:float=-minf(lot.depth-6.22,10.)
	var full:=half*2.
	var japanese:bool=lot.region.begins_with("jp-")
	var design:=Street.design(lot.id) if japanese else -1
	var stone:bool=lot.region.begins_with("fr-") or lot.region.begins_with("gb-")
	if stone:
		tile+=Tag.PAVING if lot.region.begins_with("fr-") else Tag.BRICK
		band="594a43"+Tag.METAL
	else:
		tile+=Tag.TILE
		if lot.region.begins_with("mx-"):band="534737"+Tag.WOOD

	# Parapet, cap flashing and recessed rooftop plant. The roof seals
	# the stair and the actual apartment ceiling in the same frame.
	stair.part(block,dx,height+.085,(FACE+rear)*.5,full,.17,FACE-rear+.1,band)
	for depth:float in [rear,FACE]:
		stair.part(block,dx,height+.40,depth,full,.62,.16,tile)
		stair.part(block,dx,height+.74,depth,full+.12,.075,.21,STEEL)
	for s:float in [-1.,1.]:
		stair.part(block,dx+s*(half-.08),height+.41,(FACE+rear)*.5,.16,.6,FACE-rear,band)
	Roof.build(block,stair,dx,half,rear,tile,band,japanese)
	# Glazed lantern at the return of each stair. At street level the
	# right bay is a sheltered through-passage, clear on both sides.
	stair.part(block,0.,height*.5,FACE,3.13,height,.08,Street.LANTERNS[design] if japanese else GLAZE)
	for x:float in ([-1.53,0.,1.53] if design==Street.Kind.LOGGIA else [-1.53,-.51,.51,1.53]):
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
		if japanese:
			Street.returns(block,stair,design,s,edge,rear,flank,wing,tile,band)
		for i in stair.levels:
			var top:=H*(i+1)
			if not japanese:
				var side_glass:=BAY_WARM if posmod(seed_id+i*13+int(s),7)<3 else BAY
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
		# A washable liner and a flush light at each half landing. Keep the
		# ground passage open on the right and stay outside both handrails.
		stair.part(block,s*1.577,(height+start)*.5,FACE-depth*.5,.021,height-start,depth,"e3dbc8fe")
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
		if s<0. and japanese:
			Street.display(block,stair,mid,w,band,accent)
		elif s<0.:
			for j in 6:
				stair.part(block,mid-w*.31+.146*j,H*.5,FACE+.19,.073,H-.23,.13,"96603f"+Tag.WOOD)
		elif edge>4.5:
			# Size the cabinet to its tenants. A low-rise should not
			# have four rows of blank sheet metal below the last slot.
			var units:=mini(stair.levels-1,20)
			var rows:=ceili(units*.25)
			var first:=minf(1.74,1.29+.119*(rows-1))
			var center:=first-.1255*(rows-1)
			var height_mail:=.251*rows+.137
			stair.part(block,3.98,center,FACE+.045,1.15,height_mail,.16,band)
			if japanese:Street.plinth(block,stair,design,edge,center+height_mail*.5)
			# The reveal casts one shadow per row. Keep the door seams,
			# keyholes and slot lips on the metal, down to the last unit.
			for n in range(0,units,4):
				var count:=mini(units-n,4)
				var row:=first-.251*floorf(n/4.)
				stair.part(block,3.61+.1225*(count-1),row,FACE+.152,.245*count,.225,.063,MAIL)
		if japanese:
			Street.bays(block,stair,design,s,mid,w,tile,band)
			continue
		for i in stair.levels:
			var y:=i*H
			stair.part(block,mid,y+H-.14,FACE+.07,w,.275,.35,tile)
			if i==0 and s>0.:continue
			var tint:=BAY if (seed_id+i*7+int(s))%5 else BAY_WARM
			stair.part(block,mid,y+H*.54,FACE+.025,w-.58,H*.63,.085,tint)
			stair.part(block,mid,y+H*.54,FACE+.10,.09,H*.66,.12,FRAME)
			stair.part(block,mid,y+.52,FACE+.135,w-.38,.105,.32,STEEL)
			if stone:
				for col:float in [-1.,1.]:
					stair.part(block,mid+col*w*.24,y+H*.54,FACE+.12,.17,H*.93,.24,tile)
				stair.part(block,mid,y+.93,FACE+.25,w-.32,.09,.09,FRAME)
			if seed_id%3==1:
				stair.part(block,mid,y+.41,FACE+.22,w-.16,.63,.12,tile)
				stair.part(block,mid,y+.8,FACE+.23,w-.08,.08,.17,band)
	if japanese:
		Street.lantern(block,stair,design,tile,band)
	else:
		for i in stair.levels:
			var y:=i*H
			stair.part(block,0.,y+H*.5,FACE+.065,3.14,.31,.2,band)
			stair.part(block,0.,y+H*.5+.17,FACE+.11,3.14,.055,.16,STEEL)
	# The street canopy and its address are fixed to the open bay.
	var enamel:String=accent.left(6)+Street.LIGHTBOX if japanese else accent
	stair.part(block,2.46,H-.14,FACE+.24,2.67,.29,.62,enamel)
	stair.part(block,2.46,H-(.405 if japanese else .32),FACE+.35,2.21,.055,.17,OPAL)
	if japanese:
		Street.entrance(block,stair,design,band)
		Street.nameplate(block,stair,dx-half+.68,height,band,lot.address)
		Street.street_number(block,stair,lot.address,UI.font(840))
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

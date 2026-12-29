extends RefCounted
## Street-facing bays are outside the real landing and flats. Each piece
## joins the existing street batch, even the glazed exhibition cases.
const Stair=preload("res://scripts/apartment_stairs.gd")
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const FACE:float=preload("res://scripts/city_tower_roof.gd").FACE
const H:float=Stair.Facade.STOREY
const STEEL:="aebcbf"+Tag.BRUSHED
const BRONZE:="bc8554"+Tag.BRUSHED
const OPAL:="ffdb95"+Tag.LAMP
const FRAME:="243843"+Tag.METAL
const CEDAR:="94502b"+Tag.WOOD
# Four inset displays (225..228) and three full-height glazing patterns
# (229..231). The latter divide at exactly the playable floor pitch.
const EXHIBITS:=["213b49e1","284440e2","47372ce3","3d2530e4"]
const RIBBON:="4a6572e5"
const CURTAIN:="3f5361e6"
const LIGHTBOX:="e8"
const PLATES:=["f3","f4","f5","f6","f7","f8","f9","fa"]
enum Kind { REEDS, LOGGIA, FRAMEWORK, TERRACE }
# Translucent pressed glass on the public stair, behind the metal rails.
# One continuous box, with its joints registered to the half landings.
const LANTERNS:=["597383cf","5e8a85d0","5e808fd0","8b7966cf"]

static func design(site:String) -> int:
	return posmod(hash([site,"frontage"]),4)

static func exhibit(site:String) -> int:
	return posmod(hash([site,"display"]),EXHIBITS.size())

static func building_name(address:String) -> int:
	# Walk through eight names on each frontage. Offset the odd side by
	# four to avoid repeating the sign directly across the road.
	var number:=address.get_slice(" ",0).to_int()
	var street:=address.substr(address.find(" ")+1)
	return posmod(hash(street)+3*(number>>1)+4*(number%2),PLATES.size())

# A folded lightbox and two steel shoes at least three metres above
# the walk. The projecting two-sided version reads along the street.
# The flush mount faces across it. Both share one draw with the building.
static func nameplate(block,stair:Stair,x:float,height:float,band:String,address:String) -> void:
	var seed_id:=posmod(hash([stair.site,"building name"]),65521)
	var face:String="263d49"+PLATES[building_name(address)]
	var projected:=seed_id%5<3
	var span:=minf(height-3.27,5.56+.42*(seed_id%6))
	var y:=3.+span*.5
	var width:=span*.125
	var lip:=BRONZE if seed_id&8 else STEEL
	if projected:
		var depth:=FACE+.57+width*.5
		stair.part(block,x,y,depth,.25,span,width,face)
		for side:float in [-1.,1.]:
			stair.part(block,x,y+side*(span*.5-.045),depth,.292,.098,width+.06,lip)
			stair.part(block,x,y,depth+side*(width*.5+.016),.267,span-.098,.034,FRAME)
			stair.part(block,x,y,depth+side*(width*.5+.039),.062,span-.16,.02,OPAL)
			stair.part(block,x,y+side*(span*.5-.26),FACE+.27,.169,.156,.62,band)
	else:
		stair.part(block,x,y,FACE+.54,width+.095,span+.124,.215,band)
		stair.part(block,x,y,FACE+.663,width,span,.046,face)
		for side:float in [-1.,1.]:
			stair.part(block,x,y+side*(span*.5-.26),FACE+.234,.44,.149,.47,FRAME)
			stair.part(block,x+side*(width*.5+.029),y,FACE+.658,.048,span+.074,.069,lip)

# The long canopy address faces across the road. A small perpendicular
# lantern carries just the street number for someone approaching on foot.
# It projects less than the taller nameplate and clears the passage below.
static func street_number(block,stair:Stair,address:String,font:Font) -> void:
	var digits:=address.get_slice(" ",0)
	if not digits.is_valid_int():return
	var x:=3.41
	var z:=FACE+.91
	var y:=H+.24
	var width:=.68 if digits.length()<=2 else .88
	stair.part(block,x,y,FACE+.30,.084,.104,.64,FRAME)
	stair.part(block,x,y,z,.141,.506,width,FRAME)
	stair.part(block,x,y+.24,z,.17,.039,width+.023,BRONZE)
	stair.part(block,x,y,z,.158,.404,width-.092,OPAL)
	var span:=font.get_string_size(digits,HORIZONTAL_ALIGNMENT_LEFT,-1,96).x
	for side:float in [-1.,1.]:
		var pos:=stair.point(x+.083*side,z)
		var plate:=Label3D.new()
		plate.name="StreetNumberLeft" if side<0. else "StreetNumberRight"
		plate.font=font
		plate.text=digits
		plate.font_size=96
		plate.pixel_size=minf(.0037,(width-.142)/span)
		plate.outline_size=0
		plate.modulate=Color("172e39")
		plate.position=Vector3(pos.x,y+Stair.Facade.FLOOR+.019,pos.y)
		plate.rotation.y=side*stair.facing*PI*.5
		plate.double_sided=false
		plate.visibility_range_end=42.
		plate.visibility_range_end_margin=6.
		plate.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		block.add_child(plate)

static func entrance(block,stair:Stair,kind:int,band:String) -> void:
	# Clear the existing stair pier and preserve the walk's headroom.
	# The deeper edge wraps the stair lantern on gallery buildings.
	var trim:=CEDAR if kind in [Kind.REEDS,Kind.TERRACE] else band
	var lip:=BRONZE if kind in [Kind.LOGGIA,Kind.REEDS] else STEEL
	var extended:=kind==Kind.LOGGIA or kind==Kind.FRAMEWORK
	var left:=-1.69 if extended else 1.12
	var span:=3.80-left
	stair.part(block,left+span*.5,H-.342,FACE+.206,span,.092,.617,trim)
	stair.part(block,left+span*.5,H-.352,FACE+.518,span+.03,.041,.044,lip)
	if extended:
		stair.part(block,-.27,H-.40,FACE+.345,2.51,.043,.123,OPAL)
	# Two upright trims sit on the solid cheeks, with kick plates and
	# an inset door light on the return next to the letter boxes.
	for x:float in [1.496,3.412]:
		stair.part(block,x,1.115,FACE+.157,.151,2.26,.238,trim)
		stair.part(block,x,.143,FACE+.159,.166,.295,.26,lip)
	stair.part(block,3.412,1.687,FACE+.291,.117,.678,.096,FRAME)
	stair.part(block,3.412,1.687,FACE+.34,.089,.57,.046,OPAL)

# Carry the upper bay's mullion rhythm down to the tiled splash course.
# Set the screen back from the corner cap and keep the existing passage,
# box faces and sale sign clear. The diffuser uses the street lamp finish.
const PLINTHS:=["463332"+Tag.SLATE,"39655f"+Tag.TILE,"243b4d"+Tag.TILE,"684335"+Tag.BRICK]
static func plinth(block,stair:Stair,kind:int,edge:float,box_top:float) -> void:
	var wood:=kind==Kind.REEDS or kind==Kind.TERRACE
	var lip:=BRONZE if wood else STEEL
	var body:String=PLINTHS[kind]
	var width:=edge-3.52
	stair.part(block,3.52+width*.5,.156,FACE+.101,width,.312,.213,body)
	stair.part(block,3.52+width*.5,.323,FACE+.19,width,.031,.057,lip)
	stair.part(block,4.042,box_top,FACE+.153,1.077,.044,.166,lip)
	var span:=edge-4.60-.38
	if span<.32:return
	var mid:=4.60+span*.5
	var h:=H-.54
	var y:=.338+h*.5
	stair.part(block,mid,y,FACE+.042,span,h,.11,body)
	var vertical:=kind!=Kind.LOGGIA
	var n:=clampi(roundi(span/.161),3,9) if vertical else 6
	var lath:=CEDAR if wood else FRAME
	var pitch:=(span if vertical else h)/n
	for i in n:
		var at:=(i-.5*(n-1))*pitch
		if vertical:
			stair.part(block,mid+at,y,FACE+.132,minf(.093,pitch*.56),h,.105,lath)
		else:
			stair.part(block,mid,y+at,FACE+.132,span,.079,.105,lath)
	# A narrow recessed side light or an illuminated transom.
	if vertical:
		stair.part(block,4.60+pitch,y,FACE+.105,minf(.065,pitch*.39),h-.097,.029,OPAL)
	else:
		stair.part(block,mid,.338+h-pitch,FACE+.105,span-.082,.089,.029,OPAL)

static func display(block,stair:Stair,mid:float,w:float,band:String,accent:String) -> void:
	# The left wing has no door. Glazed street displays let passers-by see
	# local work without advertising a shop the player can't walk into.
	var art:=exhibit(stair.site)
	var post:String=[CEDAR,"537467"+Tag.ENAMEL,"924f35"+Tag.ENAMEL,FRAME][art]
	var lip:=STEEL if art==1 else BRONZE
	var span:=w-.46
	var sill:=.43 if art in [0,2] else .28
	var head:=H-.39
	var canopy:=.57 if art in [0,3] else .43
	stair.part(block,mid,sill*.5,FACE+.088,span,sill,.25,band)
	stair.part(block,mid,sill,FACE+.16,span,.044,.19,lip)
	stair.part(block,mid,(head+sill)*.5,FACE+.036,span-.17,head-sill,.10,EXHIBITS[art])
	stair.part(block,mid,H-.267,FACE+.20,span+.18,.21,canopy,post)
	stair.part(block,mid,H-.215,FACE+.2+canopy*.5,span+.21,.038,.045,lip)
	stair.part(block,mid,head+.002,FACE+.2,span-.15,.05,.12,OPAL)
	for side:float in [-1.,1.]:
		var x:=mid+side*(span*.5-.067)
		stair.part(block,x,head*.5,FACE+.125,.134,head,.204,post)
		stair.part(block,x,.124,FACE+.13,.155,.21,.232,lip)
		if art in [0,1]:
			# End screens leave the centre of the exhibit readable.
			for j in (4 if art==0 else 2):
				stair.part(block,x-side*(.159+.106*j),(head+sill)*.5,FACE+.165,.044,head-sill,.115,CEDAR)
	if art==2:
		# Recessed transom with kumiko divisions.
		stair.part(block,mid,head-.25,FACE+.126,span,.052,.083,post)
		for i in 7:
			stair.part(block,mid+span*(i-3)/8.,head-.12,FACE+.126,.036,.24,.083,post)
	elif art==3:
		# Short textile panels hang beneath the continuous eave.
		var pitch:=(span-.25)/5.
		stair.part(block,mid,head-.027,FACE+.304,span-.12,.052,.058,lip)
		for j in 5:
			var x:=mid+(j-2)*pitch
			stair.part(block,x,head-.16,FACE+.293,pitch-.028,.267,.039,"824039"+Tag.FABRIC)
			stair.part(block,x,head-.26,FACE+.315,pitch-.028,.019,.012,"e4c698"+Tag.FABRIC)
	else:
		stair.part(block,mid,sill*.49,FACE+.221,span-.08,.045,.04,accent)

static func returns(block,stair:Stair,kind:int,side:float,edge:float,rear:float,flank:float,wing:float,tile:String,band:String) -> void:
	# One contiguous reveal per run of windows. The corner piers, trim
	# and party wall still occlude other buildings in depth and shadow.
	var height:=H*stair.levels
	var span:=FACE-rear
	var middle:=(FACE+rear)*.5+.43
	var finish:=CURTAIN if kind==Kind.FRAMEWORK else RIBBON if kind==Kind.LOGGIA else tile.left(6)+"e7"
	stair.part(block,side*(edge+.026),height*.5,middle,.1,height,span*.49,finish)
	stair.part(block,side*(edge+.03),height*.5,rear+1.43,.112,height,1.04,RIBBON)
	stair.part(block,flank,height*.5,rear-.036,wing*.69,height,.095,finish)
	if kind==Kind.REEDS or kind==Kind.FRAMEWORK:
		for sign_x:float in [-1.,1.]:
			stair.part(block,side*(edge+.088),height*.5,middle+sign_x*span*.248,.104,height,.16,band)
	else:
		for i in range(1,stair.levels,2 if kind==Kind.LOGGIA else 3):
			stair.part(block,side*(edge+.072),i*H+.055,middle,.137,.16,span*.52,STEEL)

static func bays(block,stair:Stair,kind:int,s:float,mid:float,w:float,tile:String,band:String) -> void:
	var height:=(stair.levels-1)*H
	var center:=H+height*.5
	var bay:=w-.37
	var glass:=RIBBON if kind==Kind.LOGGIA else tile.left(6)+"e7" if kind==Kind.TERRACE else CURTAIN
	stair.part(block,mid,center,FACE+.023,bay,height,.091,glass)
	stair.part(block,mid,H-.072,FACE+.096,w,.16,.39,band)
	match kind:
		Kind.REEDS:
			# Bronze fins and a deep, asymmetric stone jamb.
			stair.part(block,mid+s*bay*.42,center,FACE+.119,bay*.19,height,.30,tile)
			for i in 3:
				stair.part(block,mid+s*(bay*.28-.113*i),center,FACE+.20,.054,height,.296,BRONZE)
			for i in range(2,stair.levels,3):
				stair.part(block,mid,i*H,FACE+.095,w,.13,.36,STEEL)
		Kind.LOGGIA:
			# Alternating privacy panels return to a projecting slab.
			for i:int in range(1,stair.levels):
				var y:=H*i
				var hand:=s if i%2 else -s
				stair.part(block,mid,y+.026,FACE+.215,w-.18,.18,.58,tile)
				stair.part(block,mid+hand*bay*.323,y+.495,FACE+.424,bay*.35,.77,.112,band)
				stair.part(block,mid,y+.899,FACE+.424,bay,.071,.123,STEEL)
				stair.part(block,mid-hand*bay*.476,y+.49,FACE+.424,.059,.803,.075,FRAME)
		Kind.FRAMEWORK:
			for side:float in [-1.,1.]:
				stair.part(block,mid+side*bay*.475,center,FACE+.159,.24,height,.375,tile)
			stair.part(block,mid,center,FACE+.115,.084,height,.16,STEEL)
			for i in range(1,stair.levels,2):
				stair.part(block,mid,H*i,FACE+.171,w,.27,.39,tile)
				stair.part(block,mid,H*i-.14,FACE+.32,w,.067,.12,band)
		Kind.TERRACE:
			for i:int in range(1,stair.levels):
				var y:=H*i
				var full:=i%3==1
				stair.part(block,mid,y+.419,FACE+.145,bay+.14,.089,.32,STEEL)
				if full:
					stair.part(block,mid,y+.202,FACE+.125,w,.38,.33,band)
					stair.part(block,mid-s*bay*.307,y+H*.54,FACE+.155,bay*.21,H*.83,.25,CEDAR)

static func lantern(block,stair:Stair,kind:int,tile:String,band:String) -> void:
	# Half-storey crossings remain visible on the stair axis. Keep their
	# horizontal rail below the adjacent signage on the first landing.
	for i in stair.levels:
		var y:=(i+.5)*H
		var broad:=kind==Kind.TERRACE or (kind==Kind.FRAMEWORK and i%2==1)
		stair.part(block,0.,y,FACE+.124,3.15,.53 if broad else .185,.276,tile if broad else band)
		if i==0 or broad:
			stair.part(block,0.,y+(.28 if broad else .105),FACE+.221,3.15,.046,.119,BRONZE if i==0 else STEEL)

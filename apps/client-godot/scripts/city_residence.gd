extends RefCounted
## Street-side joinery for the standard low-rise plans. Everything joins
## the existing block batch, including sloped courses, shutters and rails.
## The apartment core, the rooms, door leaves and roofs remain independent.
const Facade=preload("res://scripts/home_facade.gd")
const Door=preload("res://scripts/home_door.gd")
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const Paint=preload("res://scripts/exterior_art.gd").PALETTE
const H:=Facade.STOREY
const S:=Facade.SILL
const L:=Facade.LINTEL
const STONE:="e3d2ad"+Tag.PAVING
const LIME:="f7ead1"+Tag.PAVING
const OAK:="835135"+Tag.WOOD
const WALNUT:="583c32"+Tag.WOOD
const IRON:="32414a"+Tag.METAL
const PORCELAIN:="338389"+Tag.TILE

# Index 0 through 11 are the original shared colours. Keep these
# combinations and their sequence aligned with exterior.ts::modelFacade.
const EXTRA:=[
	["white","gable","slate"],
	["cream","hip","slate"],
	["sand","shed","slate"],
	["terracotta","gable","slate"],
	["chestnut","gable","slate"],
	["sand","hip","slate"],
	["white","flat","slate"],
	["cream","mansard","slate"],
	["sand","mansard","slate"],
	["white","mansard","slate"],
	["cream","hip","terracotta"],
	["sand","hip","terracotta"],
	["cream","flat","terracotta"],
	["gold","flat","chestnut"],
	["terracotta","flat","cream"],
	["sky","flat","white"],
	["sage","flat","cream"],
	["chestnut","shed","pine"]]
const REGIONAL:={
	"jp-kanto":[9,12,13,4,14,9,18],
	"jp-kansai":[12,4,3,13,8,14,9],
	"gb-london":[15,4,16,15,17,9],
	"gb-northwest":[15,16,1,15,4,16],
	"fr-idf":[19,20,19,21,9],
	"fr-provence":[22,3,23,7,11],
	"mx-central":[24,23,25,22,26],
	"mx-yucatan":[27,24,28,25,2,26],
	"us-gulf-coast":[0,2,3,6,8,10,11],
	"us-mid-atlantic":[15,16,4,11,8,9],
	"us-pacific-northwest":[14,8,5,29,13,0],
	"ca-british-columbia":[29,8,7,5,14,9],
	"ca-great-lakes":[1,16,5,11,10,4]}

static func stock(lot:Dictionary,base:Array) -> Dictionary:
	var id:String=lot.id
	var key:=0
	for i in id.length():key=(31*key+id.unicode_at(i))%65521
	var choices:Array=REGIONAL.get(lot.get("region",""),[])
	var choice:int=choices[key%choices.size()] if choices else key%base.size()
	var selected:Array=base[choice] if choice<base.size() else EXTRA[choice-base.size()]
	return {"wallColorId":selected[0],"roof":{"styleId":selected[1],"colorId":selected[2]}}

static func dress(block,lot:Dictionary,place:Dictionary) -> void:
	if lot.get("tower",false) or Facade.custom(place) or lot.model not in ["house","studio"]:return
	var face=new()
	face.build(block,lot,place)

var boxes:Array
var origin:Vector3
var axes:Basis
var region:String
var wall:String
var tile:String
var slate:String
var accent:String
var width:float
var entry:float

func part(x:float,y:float,z:float,w:float,h:float,d:float,tone:String,pitch:=0.) -> void:
	var basis:=axes*Basis(Vector3.RIGHT,pitch)*Basis.from_scale(Vector3(w,h,d))
	boxes.append([Transform3D(basis,origin+axes*Vector3(x,y,z)),tone])

func build(block,lot:Dictionary,place:Dictionary) -> void:
	boxes=block._boxes
	region=lot.region
	var plan:Dictionary=place.snapshot
	var size:=Facade.plot_size(place)
	var exterior:Dictionary=place.exterior
	var frame:=Facade.to_street(place,size,0,block.door_offset(place),exterior)
	var fit:=frame.basis.x.length()
	var side:=float(place.facing)
	axes=Basis.from_scale(Vector3(side,1.,side))
	origin=frame*Vector3(0.,0.,size.y*.5)
	# A walk-up is built around its first occupied unit, which can be
	# several landings above the shared lobby. Dress the entire stack
	# from ground level regardless of which unit provided the snapshot.
	origin.y=Facade.FLOOR
	width=size.x*.5*fit
	entry=(floorf(size.x*.5)*.5+Facade.ENTRY_SHIFT)*fit
	wall=Paint.get(exterior.get("wallColorId","cream"),"f7e5bd")
	slate=Paint.get(exterior.get("roof",{}).get("colorId","slate"),"4b5769")
	tile=slate+Tag.TILE
	accent="205f56"+Tag.WOOD if exterior.get("wallColorId") in ["sky","terracotta","cream","gold"] else "375c7b"+Tag.WOOD
	var floors:=int(place.get("apartmentStories",plan.levels.size()))
	cornice(floors*H)
	var seed_value:=hash(str(lot.get("id",origin))+"/services")
	var bays:=[]
	for i in floors:
		var row:int=i%plan.levels.size()
		var panes:=PackedInt32Array(plan.levels[row].windows[2])
		var doors:=PackedInt32Array()
		if row==0:
			if plan.get("doors"):doors=PackedInt32Array(plan.doors[2])
			if not doors.has(size.x>>1):doors.append(size.x>>1)
		var cuts:=Door.offsets(size.x,doors,fit)
		var gaps:=PackedInt32Array()
		for gap in plan.levels[row].get("gaps",[]):
			if int(gap[0])==2:gaps.append_array(PackedInt32Array(range(gap[1],gap[1]+gap[2])))
		var start:=0
		while start<size.x:
			var end:=start+1
			while end<size.x and panes.has(start)==panes.has(end) and doors.has(start)==doors.has(end) and gaps.has(start)==gaps.has(end):end+=1
			var a:float=(start*.5+cuts[start])*fit
			var b:float=(end*.5+cuts[end])*fit
			if not gaps.has(start) and not doors.has(start):
				if panes.has(start):window((a+b)*.5,i*H,b-a)
				elif region.begins_with("gb-") and b-a>.25:
					part((a+b)*.5,i*H+H*.5,.082,b-a-.054,H-.11,.094,wall+Tag.BRICK)
			# Save only full-height masonry piers on the first storey.
			# Keep a clear strip beside the door, garage and stair approach.
			if not i and not gaps.has(start) and not doors.has(start) and not panes.has(start) and b-a>.83:
				var x:float=a+.42 if a+b<width else b-.42
				if absf(x-entry)>1.27 and (not place.has("apartmentStories") or x<entry-1.6):
					bays.append(x)
			start=end
	if bays and seed_value%5!=0:
		services(bays[(seed_value>>5)%bays.size()],seed_value)

func services(x:float,variation:int) -> void:
	# A two-piece utility cabinet with a recessed glass meter, terminals,
	# return bends and pipe saddles. Conduit ends in the masonry below
	# the cornice rather than running up through an upstairs window.
	var steel:="829297"+Tag.BRUSHED
	var conduit:="a9aea4"+Tag.METAL if variation%2 else "936548"+Tag.METAL
	var lid:="9ca998"+Tag.ENAMEL if variation%3 else "556c76"+Tag.ENAMEL
	var y:=1.25+.11*((variation>>8)%4)
	var s:=1. if variation%2 else -1.
	for offset in [.22,.31]:
		var cx:float=x+s*offset
		var tall:bool=offset<.26
		var pipe_top:=H-.27 if tall else y+.37
		part(cx,pipe_top*.5,.196,.042 if tall else .029,pipe_top,.039,conduit)
		part(cx,pipe_top,.145,.046,.054,.146,conduit)
		for j in range(1,ceili(pipe_top/.75)):
			part(cx,.75*j,.17,.064,.037,.111,IRON)
			part(cx,.75*j,.231,.056,.035,.014,steel)
	if variation%4==0:return
	x-=s*.07
	part(x,y,.183,.356,.5,.142,IRON)
	part(x,y,.259,.329,.462,.029,lid)
	part(x,y+.065,.283,.228,.149,.03,steel)
	part(x,y+.065,.301,.191,.119,.02,"213745"+Tag.METAL)
	part(x-.017,y+.082,.312,.118,.036,.009,"b6ccba"+Tag.TILE)
	for j in 3:part(x,y-.074-j*.031,.276,.161,.014,.012,IRON)
	part(x+s*.146,y-.066,.287,.014,.076,.032,steel)
	for hand:float in [-1.,1.]:
		part(x+hand*.092,(y-.25)*.5,.179,.038,y-.25,.038,steel)
		part(x+hand*.092,y-.268,.179,.059,.055,.057,IRON)

func cornice(top:float) -> void:
	var x:=width*.5
	match region:
		"jp-kanto","jp-kansai","fr-provence":
			# The low edge sheds water away from the lintels. A second
			# overlapping course and raised ribs give the tiles real relief.
			part(x,top-.073,.208,width+.27,.117,.422,WALNUT)
			part(x,top-.042,.423,width+.42,.091,.056,OAK)
			part(x,top+.14,.295,width+.48,.058,.37,tile,.34)
			part(x,top+.023,.593,width+.54,.059,.342,tile,.34)
			var n:=ceili(width/.30)
			var pitch:=(width+.46)/n
			for j in n+1:
				part(j*pitch-.23,top+.126,.452,.054,.045,.646,tile,.34)
			for j in ceili(width/.91):
				part((j+.5)*width/ceili(width/.91),top-.165,.20,.092,.091,.388,OAK)
		"gb-london","gb-northwest","fr-idf":
			part(x,top-.094,.124,width+.26,.152,.254,STONE)
			part(x,top-.017,.185,width+.36,.076,.271,LIME)
			part(x,top-.199,.108,width+.17,.069,.188,slate+Tag.SLATE)
			var count:=ceili(width/.41)
			for i in count:part((i+.5)*width/count,top-.207,.218,.116,.14,.132,STONE)
		"mx-central","mx-yucatan":
			part(x,top-.155,.085,width+.155,.22,.169,STONE)
			part(x,top-.106,.18,width+.234,.14,.142,PORCELAIN)
			part(x,top+.013,.19,width+.30,.09,.22,LIME)
			for i in ceili(width/.55):part((i+.5)*width/ceili(width/.55),top-.106,.253,.101,.101,.014,"f5bc54"+Tag.TILE)
		"us-pacific-northwest","ca-british-columbia":
			part(x,top-.079,.199,width+.41,.193,.41,OAK)
			part(x,top+.045,.304,width+.57,.071,.572,slate+Tag.METAL)
			for i in ceili(width/.88):
				var at:=(i+.5)*width/ceili(width/.88)
				part(at,top-.193,.254,.102,.148,.563,WALNUT,.16)
		_:
			part(x,top-.067,.099,width+.26,.13,.214,LIME)
			part(x,top-.01,.201,width+.36,.072,.19,slate+Tag.METAL)

# The centre light on a terrace can be only one tile wide. Never run
# shutter leaves beyond a corner or into hinges on the door beside it.
func window(x:float,y:float,w:float) -> void:
	if w<.28:return
	var mid:=y+(L+S)*.5
	var high:=y+L
	var low:=y+S
	match region:
		"jp-kanto","jp-kansai":
			# Timber koshi screens protect the lower sash. The upper
			# panes remain clear from the street and from the room.
			part(x,low+.10,.177,w+.135,.069,.129,WALNUT)
			part(x,low+.56,.177,w+.135,.054,.112,OAK)
			var count:=ceili(w/.135)
			for i in count+1:part(x-w*.5+i*w/count,low+.326,.185,.026,.503,.043,WALNUT)
			part(x,high+.04,.13,w+.21,.125,.26,OAK)
			part(x,high+.091,.224,w+.29,.046,.374,tile,.19)
		"gb-london","gb-northwest":
			part(x,high+.084,.12,w+.14,.174,.117,wall+Tag.BRICK)
			part(x,high+.186,.134,w+.206,.055,.129,STONE)
			part(x,high+.082,.179,.129,.201,.066,LIME)
			part(x,low-.032,.137,w+.235,.115,.247,STONE)
			part(x,low-.103,.117,w+.123,.044,.118,LIME)
			part(x,y+S*.46,.081,w+.054,S*.92,.102,wall+Tag.BRICK)
		"fr-idf":
			part(x,high+.08,.15,w+.263,.13,.22,STONE)
			part(x,high+.177,.195,w+.309,.067,.263,LIME)
			part(x,low-.042,.187,w+.272,.108,.324,STONE)
			part(x,low+.38,.306,w+.172,.041,.057,IRON)
			part(x,low+.052,.306,w+.155,.031,.042,IRON)
			var count:=ceili(w/.16)
			for i in count+1:part(x-w*.5+i*w/count,low+.218,.306,.025,.338,.025,IRON)
			for s:float in [-1.,1.]:part(x+s*(w*.5+.063),low+.38,.205,.039,.04,.23,IRON)
		"mx-central","mx-yucatan":
			part(x,high+.074,.122,w+.34,.173,.199,LIME)
			part(x,high+.113,.208,w+.377,.076,.126,PORCELAIN)
			part(x,low-.066,.139,w+.243,.143,.232,STONE)
			part(x,low-.066,.263,w+.19,.12,.025,PORCELAIN)
			for s:float in [-1.,1.]:part(x+s*(w*.5+.072),mid,.131,.116,L-S,.141,LIME)
		"fr-provence","us-gulf-coast":
			part(x,low-.042,.139,w+.263,.105,.218,STONE)
			if region=="us-gulf-coast":
				# Painted box sash, sloped drip cap and shadowed apron.
				# Keep the glass clear for the furnished room behind it.
				var paint:="f2e1bc"+Tag.WOOD
				var reveal:="675345"+Tag.WOOD
				part(x,low-.13,.094,w+.124,.085,.093,paint)
				part(x,high+.073,.115,w+.185,.127,.134,paint)
				part(x,high+.153,.142,w+.26,.053,.217,slate+Tag.METAL,.14)
				for s:float in [-1.,1.]:
					part(x+s*(w*.5+.044),mid,.092,.09,L-S+.052,.101,paint)
					part(x+s*(w*.5-.009),mid,.082,.018,L-S,.051,reveal)
			if w<.75:return
			for s:float in [-1.,1.]:
				var at:=x+s*(w*.5+.204)
				if absf(at-entry)<Door.FRAME*.5+.19 or minf(at,width-at)<.14:continue
				part(at,mid,.147,.263,L-S,.072,accent)
				var louver:=(L-S-.113)/6.
				for i in 6:part(at,low+.056+(i+.5)*louver,.184,.211,louver*.79,.037,accent,.30)
				for upright:float in [-.115,.115]:
					part(at+upright,mid,.192,.032,L-S,.044,accent)
				for z:float in [low+.076,high-.076]:
					part(at-s*.089,z,.21,.088,.044,.035,IRON)
		"ca-british-columbia","us-pacific-northwest":
			part(x,high+.072,.155,w+.363,.153,.173,OAK)
			part(x,high+.137,.243,w+.412,.049,.402,slate+Tag.METAL,.18)
			for s:float in [-1.,1.]:part(x+s*(w*.5+.072),mid,.113,.114,L-S+.15,.154,WALNUT)
			part(x,low-.036,.136,w+.356,.104,.254,OAK)
		_:
			part(x,low-.05,.149,w+.247,.107,.246,STONE)
			part(x,high+.067,.128,w+.279,.153,.173,LIME)
			part(x,high+.152,.184,w+.333,.071,.18,slate+Tag.METAL)
			for s:float in [-1.,1.]:
				part(x+s*(w*.5+.05),mid,.142,.073,L-S,.109,LIME)
				part(x+s*(w*.5-.026),low-.145,.126,.104,.123,.181,STONE)

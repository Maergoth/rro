extends RefCounted
## Generated commercial buildings and unoccupied residential streets.
## The geometry joins the existing city
## batches, with one readable sign only where the player can actually enter.
const Surfaces=preload("res://scripts/outdoor_surfaces.gd")
const Tag=Surfaces.Tag
const Residences=preload("res://scripts/street_residences.gd")
enum Form {ATELIER, DECO, ARCADE, WORKS, LINER, COURT}
const MILK:="fff0d3"
const IRON:="263c46"+Tag.METAL
const BRASS:="e3ac5b"+Tag.METAL
const VERMILION:="bc5240"
const OAK:="86523e"+Tag.WOOD
const TILE:="bf6043"+Tag.TILE
const LAMP:="ffda81"+Tag.LAMP
const SLATE:="405066"+Tag.SLATE
var b
var form:int
var side:float
var inward:float
var center:float
var front:float
var top:float
var trim:String
var glass:String
var wall:String
var light:String
var lit:bool
var business:=false

static func profile(place:Dictionary,region:String) -> int:
	var term:=str(place.name).to_lower()
	if term.contains("noodle") or term.contains("sushi"):return Form.COURT
	if term.contains("brasserie") or term.contains("patisserie"):return Form.ATELIER
	if term.contains("diner"):return Form.LINER
	if term.contains("brew") or term.contains("smokehouse"):return Form.WORKS
	var style:=int(place.style)
	var address:="%s/%d/%d/%d"%[region,place.x,place.z,style]
	var key:=absi(address.hash())
	if key%4==1:
		if region.begins_with("jp-"):return Form.COURT
		if region.begins_with("mx-") or region=="fr-provence":return Form.ARCADE
		if region.begins_with("fr-"):return Form.ATELIER
		if region.begins_with("gb-"):return Form.WORKS
	return key%Form.size()

func _init(block,place:Dictionary,region:String,p:Vector3,into:float,body:String,accent:String,pane:String) -> void:
	b=block
	form=profile(place,region)
	center=p.x
	front=p.z
	top=p.y
	inward=into
	side=place.facing
	wall=body
	trim=accent
	glass=pane
	business=place.kind=="restaurant"
	lit=place.get("lit",false)
	light=LAMP if lit else "eac98b"+Tag.CLEAR

# Local frontage coordinates, so shutters, canopies and trusses mirror
# cleanly across either side of the block and both approaches.
func part(x:float,y:float,z:float,w:float,h:float,d:float,tone:String,roll:=0.) -> void:
	b._box(center+x*inward,y,front+z*side,w,h,d,tone,roll*inward)

func slope(x:float,y:float,z:float,w:float,h:float,d:float,tone:String,pitch:float) -> void:
	var axes:=Basis(Vector3.RIGHT,pitch*side)*Basis.from_scale(Vector3(w,h,d))
	b._boxes.append([Transform3D(axes,Vector3(center+x*inward,y,front+z*side)),tone])

func skyline() -> void:
	var step:=top+.1
	match form:
		Form.ATELIER:
			# Mansard with lead caps and paired dormer lights.
			part(0,step+.56,-3.38,12.13,1.23,5.85,SLATE)
			part(0,step+1.17,-3.38,12.3,.117,5.98,IRON)
			for s in [-1.,1.]:
				slope(0,step+.56,-3.38+s*3.25,12.4,.105,1.39,SLATE,1.01*s)
			for j in [-1.,0.,1.]:
				var x:float=j*3.72
				part(x,step+.5,-.134,1.38,.99,.84,MILK)
				part(x,step+1.02,-.145,1.61,.124,1.,IRON)
				part(x,step+.5,.301,1.14,.762,.042,glass)
				part(x,step+.5,.338,.067,.796,.052,MILK)
		Form.DECO:
			# Stepped parapet running round the corners with a sunburst crest.
			for i in 3:
				part(0,step+.12+i*.282,-3.38,12.34-2.76*i,.283,6.98-i*.681,wall)
				part(0,step+.261+i*.281,-3.38,12.51-2.76*i,.069,7.11-i*.681,trim)
			for j in range(-3,4):
				var h:=1.81-.281*absi(j)
				part(j*.32,step+h*.5,-.124,.21,h,.46,BRASS)
		Form.ARCADE:
			# Shallow terracotta roof with ridged tiles and capped stacks.
			for s in [-1.,1.]:
				slope(0,step+.51,-3.38+s*1.86,12.82,.21,3.91,TILE,.299*s)
				for i in 4:
					slope(0,step+.17+i*.269,-3.38+s*(3.37-.89*i),12.88,.081,.17,"df8551"+Tag.TILE,.299*s)
				part(s*4.67,step+.76,-4.22,.66,1.66,.87,MILK)
				part(s*4.67,step+1.66,-4.22,.86,.21,1.05,TILE)
			part(0,step+1.106,-3.38,12.98,.143,.246,"9d4835"+Tag.TILE)
		Form.WORKS:
			# Clerestory roof with north-light sawteeth and galvanized trim.
			for bay in range(-1,2):
				var x:float=bay*3.89
				part(x,step+.405,-3.38,3.86,.856,6.42,IRON)
				part(x,step+.462,-.148,3.41,.509,.108,Surfaces.swatch("67909e",Surfaces.CLEAR))
				for k in [-1,0,1]:part(x+k*.85,step+.46,-.064,.059,.534,.08,IRON)
				for k in 4:
					part(x-1.458+k*.972,step+.772,-3.38,.976,.982-.264*k,6.38,"3c5360"+Tag.METAL)
				part(x,step+1.136,-3.38,3.97,.141,6.72,IRON,.153)
			part(-5.21,step+1.43,-4.82,.73,2.87,.81,"8a463b"+Tag.BRICK)
			part(-5.21,step+2.92,-4.82,.87,.21,.97,"c17b5e")
		Form.LINER:
			# Wraparound stainless eaves and a setback rooftop lantern.
			part(0,step+.11,-3.38,12.73,.255,7.09,Surfaces.swatch("9ba6ad",Surfaces.METAL))
			part(0,step+.298,-3.38,12.95,.164,7.36,trim)
			part(0,step+.452,-3.38,13.09,.146,7.44,Surfaces.swatch("d4d9d2",Surfaces.METAL))
			part(0,step+.85,-3.61,8.1,.722,3.72,Surfaces.swatch("557987",Surfaces.LAMP if lit else Surfaces.CLEAR))
			part(0,step+1.26,-3.61,8.48,.16,4.16,MILK)
			for i in 9:part(-4.+i,step+.84,-1.74,.093,.74,.086,IRON)
		Form.COURT:
			# A deep timber soffit, ceramic ridge and lifted end caps.
			part(0,step+.24,-3.38,12.11,.52,6.59,OAK)
			for s in [-1.,1.]:
				slope(0,step+.88,-3.38+1.99*s,13.16,.24,4.37,"304d50",.35*s)
				part(0,step+.191,-3.38+4.0*s,13.16,.168,.27,IRON)
				part(6.535*s,step+.33,-3.38,.84,.29,8.27,IRON,-s*.31)
			for j in range(-6,7):part(j*.958,step+.046,.228,.18,.167,.739,"74382e")
			part(0,step+1.65,-3.38,13.54,.216,.333,"59726b")

func upper(y:float,floor_index:int) -> void:
	var count:int=[4,5,3,4,3,5][form]
	var width:float=[1.63,1.32,1.97,2.39,3.32,1.87][form]
	var frame:=IRON if form in [Form.WORKS,Form.COURT] else trim
	for i in count:
		var x:=((i+.5)/count-.5)*12.28
		b.window(center+x*inward,y,front,side,width,glass,frame)
		match form:
			Form.ATELIER:
				if floor_index%2:
					part(x,y-.867,.247,2.02,.088,.64,IRON)
					for j in [-1.,0.,1.]:part(x+.89*j,y-.559,.531,.058,.694,.056,IRON)
					part(x,y-.209,.531,1.99,.063,.071,IRON)
			Form.DECO:
				part(x-1.13,y,.13,.199,2.94,.213,MILK)
				part(x,y+1.02,.094,1.86,.178,.235,trim)
			Form.ARCADE:
				for s in [-1.,1.]:part(x+s*1.371,y,.088,.552,1.837,.147,trim)
			Form.WORKS,Form.COURT:part(x,y-.286,.181,width,.072,.057,frame)
			Form.LINER:
				for s in [-1.,1.]:part(x+s*.83,y,.183,.068,1.74,.044,MILK)

func fascia(place:Dictionary) -> void:
	var band:=IRON if form in [Form.WORKS,Form.COURT] else trim
	var frame:=BRASS if form==Form.DECO else MILK
	part(0,3.08,.09,12.31,.804,.21,band)
	part(0,2.74,.214,12.31,.047,.052,frame)
	part(0,3.431,.214,12.31,.047,.052,frame)
	if business:
		b.signboard(str(place.name),Vector3(center,3.089,front+.213*side),side)
		# The enamel blade is readable from down the street. Cutlery appears
		# only at a working restaurant, on both sides of one static sign.
		part(5.705,3.442,.674,.113,.089,1.446,IRON)
		part(5.705,2.956,.884,.136,.924,.872,BRASS)
		part(5.705,2.956,.884,.161,.832,.77,band)
		part(5.705,2.954,.738,.176,.592,.042,MILK)
		for k in 3:part(5.705,3.151,.674+.064*k,.179,.201,.027,MILK)
		part(5.705,3.06,.738,.175,.04,.153,MILK)
		part(5.705,2.954,1.018,.179,.591,.047,MILK)
		part(5.705,3.11,1.047,.176,.282,.10,MILK)
	elif form in [Form.DECO,Form.LINER,Form.WORKS]:
		# Unlettered fanlights distinguish closed units from playable venues.
		for i in 8:part(i*1.48-5.17,3.083,.211,1.332,.401,.054,glass)
	else:
		for i in 3:part(0,2.902+i*.173,.22,12.29,.071,.051,wall)
	for i in 4:
		var x:float=-4.69 if i==0 else -.63+(i-1)*2.34
		var w:float=[1.93,1.81,1.98,2.06,2.09,1.73][form]
		b.window(center+x*inward,1.53,front,side,w,glass,band,place,i)
		match form:
			Form.ATELIER,Form.ARCADE:
				var stripes:=7 if form==Form.ATELIER else 1
				var span:=2.214/stripes
				for j in stripes:
					var tone:=(trim.left(6) if j%2==0 else MILK)+Tag.FABRIC
					var px:=x+(j+.5)*span-1.107
					slope(px,2.496,.527,span,.106,1.086,tone,.318)
					part(px,2.259,1.02,span,.184,.076,tone)
				part(x,.397,.171,2.084,.29,.393,OAK if form==Form.ATELIER else TILE)
				for j in [-1.,0.,1.]:b._crown(center+(x+j*.58)*inward,.624,front+.23*side,.852,.489,.48,b._pick(b.LEAVES))
			Form.DECO:
				part(x-1.128,1.488,.126,.158,2.39,.274,BRASS)
				for j in [-1.,1.]:part(x+j*.529,2.102,.178,.037,.561,.049,BRASS)
			Form.WORKS:
				part(x,1.15,.19,w,.048,.054,IRON)
				part(x+1.129,1.362,.118,.111,2.706,.285,IRON)
			Form.LINER:
				for j in 3:part(x,.22+j*.11,.138,2.21,.072,.167,"acb7b6"+Tag.METAL)
			Form.COURT:
				for j in [-1.,1.]:part(x+j*.985,1.46,.157,.147,2.48,.195,OAK)
				for j in 4:part(x-.65+j*.434,1.08,.2,.052,.87,.081,IRON)
	match form:
		Form.ATELIER,Form.ARCADE:
			slope(-2.78,2.565,.43,1.662,.122,.821,trim.left(6)+Tag.FABRIC,.18)
		Form.DECO:
			for j in range(3):
				part(-2.78,2.481+j*.089,.625,2.298-j*.274,.077,1.32-j*.122,BRASS if j==1 else IRON)
		Form.WORKS:
			slope(0,2.516,.614,12.461,.125,1.354,IRON,.168)
			for x in [-5.88,-1.785,2.894,5.86]:slope(x,2.243,.492,.094,.102,1.098,IRON,-.43)
		Form.LINER:
			for i in 3:part(0,2.46+i*.102,.614,12.57,.095,1.272+i*.033,light if i==1 else "b1babc"+Tag.METAL)
			for i in 3:part(-5.907+i*.162,1.369,.17,.086,2.101,.204,light if i==1 else trim)
		Form.COURT:
			part(0,2.582,.36,12.558,.181,.864,OAK)
			for x in [-5.937,-3.631,-1.825,.536,2.863,5.209]:
				part(x,2.181,.532,.211,.772,.209,IRON)
				part(x,2.169,.532,.247,.46,.242,light)
				part(x,2.211,.532,.259,.041,.251,VERMILION)

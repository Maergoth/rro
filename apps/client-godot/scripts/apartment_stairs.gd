extends RefCounted
## Public, two-flight stair. All dimensions are metres in the local frame
## of the unit threshold. Visible treads and walk surfaces share the run.
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const Facade=preload("res://scripts/home_facade.gd")
const RISE:=Facade.STOREY*.5
const HALF:=1.55
const LAND:=1.62
const RUN:=2.24
const TURN:=LAND+RUN
const END:=TURN+1.37
const RISERS:=8
# Carry the light from the landing into the profile batch. The street
# shader still uses the paving, metal and timber detail maps respectively.
const STONE:="b4b3aafb"
const EDGE:="e0b668fb"
const RAIL:="435962fc"
const GRIP:="ae7144fd"
var origin:Vector2
var facing:float
var levels:int
var unit:int
var site:String
var stock:bool
static var profiles:Dictionary={}
var labeled:=false
var first_flight:=0
var end_flight:int

func _init(place:Dictionary,threshold:Vector2) -> void:
	origin=threshold
	facing=place.facing
	levels=maxi(2,int(place.apartmentStories))
	unit=int(place.get("apartmentFloor",0))
	end_flight=levels
	# A driving shell only needs the approach. On foot retain all runs
	# as one static batch, independent of the active apartment doors.
	if place.get("landing",1)==0:end_flight=mini(2,levels)
	site=place.id
	stock=place.kind=="scenery"

func point(x:float,z:float) -> Vector2:
	return origin+Vector2(x,z)*facing

func local(p:Vector2) -> Vector2:
	return (p-origin)*facing

# At a shared x/z there may be several storeys. Follow the closest
# continuous flight, never the next flight above or the one below.
func height_at(p:Vector2,previous:float) -> float:
	var q:=local(p)
	if absf(q.x)>HALF or q.y<0. or q.y>END:return 0.
	var t:=clampf((q.y-LAND)/RUN,0.,1.)
	var rise:=RISE*(t if q.x<0. else 2.-t)
	var flight:=roundi((previous-rise)/Facade.STOREY)
	if q.y<=LAND:return clampf(roundf(previous/Facade.STOREY)*Facade.STOREY,0.,(levels-1)*Facade.STOREY)
	if flight<0 or flight>=levels-1:return INF
	return flight*Facade.STOREY+rise

func barrier(block,x:float,z:float,w:float,d:float) -> void:
	var extent:=Vector2(w,d)
	block.solids.append(Rect2(point(x,z)-extent*.5,extent))

func part(block,x:float,y:float,z:float,w:float,h:float,d:float,tone:String) -> void:
	var at:=point(x,z)
	block._box(at.x,y+Facade.FLOOR,at.y,w,h,d,tone)

func build(block,private_floors:int,occupied:Array=[]) -> void:
	# Open at both sides of the ground landing. Upper gallery rails are
	# backed by the step-height constraint, never by a trigger volume.
	barrier(block,0.,END,HALF*2.,.09)
	barrier(block,0.,LAND+RUN*.5,.10,RUN)
	for s in [-1.,1.]:
		barrier(block,s*HALF,(LAND+END)*.5,.10,END-LAND)
	var shared_core:=not stock and private_floors==0 and occupied.size()==levels
	if not stock and not shared_core:
		geometry(block,private_floors,occupied)
		plaques(block)
		return
	# A nearby tower shares its stair profile with every tower of the
	# same height and orientation. Its doors live in the flat batch.
	var key:=Vector3i(levels,int(facing),end_flight if shared_core else 0)
	if not profiles.has(key):
		var prototype:=preload("res://scripts/scenery.gd").new()
		var offset:=origin
		origin=Vector2.ZERO
		geometry(prototype,0,occupied if shared_core else [])
		origin=offset
		if profiles.size()>=24:profiles.erase(profiles.keys()[0])
		profiles[key]=prototype._boxes
		prototype.free()
	var translation:=Vector3(origin.x,0.,origin.y)
	var boxes:Array=block._boxes
	for part_data:Array in profiles[key]:
		boxes.append([part_data[0].translated(translation),part_data[1]])
	if shared_core:plaques(block)

func plaques(block) -> void:
	if labeled:return
	labeled=true
	for floor_index in range(first_flight,end_flight):
		var plate:=Label3D.new()
		plate.position=Vector3(origin.x+.91*facing,floor_index*Facade.STOREY+1.51+Facade.FLOOR,origin.y+.14*facing)
		plate.rotation.y=PI if facing<0 else 0.
		plate.font_size=56
		plate.pixel_size=.0031
		plate.outline_size=0
		plate.text=str(floor_index+1)+"01"
		plate.modulate=Color("fff0c4")
		plate.visibility_range_end=14.
		block.add_child(plate)

func closed_door(block,y:float) -> void:
	part(block,0.,y+1.09,.064,1.15,2.18,.14,RAIL)
	part(block,0.,y+1.04,.15,.96,2.08,.068,"715543"+Tag.WOOD)
	for h in [.48,1.46]:part(block,0.,y+h,.19,.72,.76,.04,GRIP)
	part(block,.39,y+1.03,.225,.14,.05,.10,"d6c399"+Tag.METAL)

func geometry(block,private_floors:int,occupied:Array) -> void:
	for s in [-1.,1.]:
		for z in [LAND,END]:
			var top:=levels*Facade.STOREY
			part(block,s*HALF,top*.5,z,.125,top,.125,RAIL)
			part(block,s*HALF,.11,z,.26,.25,.26,EDGE)
	for floor_index in range(first_flight,end_flight):
		var y:float=floor_index*Facade.STOREY
		part(block,0.,y-.085,LAND*.5,HALF*2.,.17,LAND,STONE)
		part(block,0.,y-.138,LAND-.02,HALF*2.,.085,.06,EDGE)
		if floor_index:
			for s in [-1.,1.]:
				part(block,s*HALF,y+.94,LAND*.5,.085,.085,LAND,GRIP)
				for k in 5:part(block,s*HALF,y+.47,.15+k*.3,.05,.94,.05,RAIL)
		if (floor_index<unit or floor_index>=unit+private_floors) and not floor_index in occupied:
			closed_door(block,y)
		# Small enamel plaques are legible from the landing. Keep the
		# owner's name and permission state out of public geometry.
		part(block,.91,y+1.51,.10,.52,.30,.068,RAIL)
		# Recessed, hooded landing sconce above the number plate. Batch
		# the opal glass with the rail instead of adding one light per flat.
		part(block,.91,y+2.03,.11,.27,.42,.11,RAIL)
		part(block,.91,y+2.03,.185,.21,.30,.089,"ffdb98"+Tag.LAMP)
		part(block,.91,y+2.219,.173,.315,.054,.246,"c59a64"+Tag.METAL)
		if floor_index==levels-1:
			part(block,-HALF*.5,y+.95,LAND,HALF,.09,.09,GRIP)
			for j in 5:part(block,-.16-j*.30,y+.475,LAND,.05,.95,.05,RAIL)
			break
		part(block,0.,y+RISE-.09,(TURN+END)*.5,HALF*2.,.18,END-TURN,STONE)
		part(block,0.,y+RISE+.95,END,HALF*2.,.085,.09,GRIP)
		for j in 10:part(block,-1.35+.3*j,y+RISE+.475,END,.048,.95,.048,RAIL)
		for s in [-1.,1.]:
			var x:float=s*HALF*.5
			var dz:=RUN/RISERS
			for i in RISERS:
				var z:=LAND+(i+.5)*dz
				var h:float=y+RISE*((i+1.)/RISERS if s<0 else 2.-float(i)/RISERS)
				part(block,x,h-.125,z,HALF-.04,.25,dz+.006,STONE)
				part(block,x,h-.02,z+s*(dz*.5-.012),HALF-.045,.041,.035,EDGE)
				for rail in [s*.055,s*HALF]:
					if i%2==0:part(block,rail,h+.45,z,.046,.93,.046,RAIL)
			for rail in [s*.055,s*HALF]:
				var at:=point(rail,LAND+RUN*.5)
				var center:=Vector3(at.x,y+Facade.FLOOR+RISE*(1.+s*.5)+.96,at.y)
				var tilt:=Basis(Vector3.RIGHT,s*facing*atan2(RISE,RUN))
				block._boxes.append([Transform3D(tilt*Basis.from_scale(Vector3(.071,.075,Vector2(RUN,RISE).length())),center),GRIP])
	var roof:=levels*Facade.STOREY-.06
	part(block,0.,roof,END*.5,HALF*2.+.25,.15,END+.18,"374953"+Tag.METAL)
	part(block,0.,roof+.08,END*.5,HALF*2.+.34,.048,END+.24,"a8a38c"+Tag.PAVING)

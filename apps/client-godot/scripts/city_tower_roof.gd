extends RefCounted
## The street shell and the single distant plant volume share one plan.
## X runs from the centre of the lot, Z from the stair threshold towards
## the street. Keep the deck, parapet and all occupied storeys unchanged.
const Stair=preload("res://scripts/apartment_stairs.gd")
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const STEEL:="83939a"+Tag.BRUSHED
const FRAME:="334553"+Tag.METAL
const BRONZE:="b3865b"+Tag.BRUSHED
const INTAKE:="233343"+Tag.METAL
const FACE:float=Stair.END+.12
enum Kind { SCREEN, SPINE, LANTERN, SETBACK }

static func design(site:String) -> int:
	return posmod(hash([site,"rooftop"]),99989)

static func volume(key:int,half:float) -> AABB:
	var hand:=1. if key&4 else -1.
	var size:Vector3
	var x:=0.
	var front:float=FACE
	match key%4:
		Kind.SCREEN:
			size=Vector3(half*1.46,2.14,3.2)
			x=hand*half*.10
			front-=.72
		Kind.SPINE:
			size=Vector3(half*.61,3.88,6.4)
			x=hand*(half-size.x*.5-.56)
			front-=.65
		Kind.LANTERN:
			size=Vector3(half*.78,3.04,4.2)
			front-=.46
		Kind.SETBACK:
			size=Vector3(half*1.10,2.65,3.6)
			x=hand*half*.30
			front=-.35
	return AABB(Vector3(x-size.x*.5,.17,front-size.z),size)

static func build(block,stair:Stair,dx:float,half:float,rear:float,tile:String,band:String,japanese:bool) -> void:
	var height:=stair.levels*Stair.Facade.STOREY
	if not japanese:
		stair.part(block,0.,height+.77,2.,3.6,1.5,3.7,tile)
		stair.part(block,0.,height+1.56,2.,3.8,.16,3.86,band)
		for i in 3:
			stair.part(block,dx-1.9+1.9*i,height+.6,-1.6,1.42,.98,1.56,STEEL)
			stair.part(block,dx-1.9+1.9*i,height+1.1,-1.6,1.16,.06,1.27,FRAME)
		return
	var key:=design(stair.site)
	var kind:=key%4
	var hand:=1. if key&4 else -1.
	var box:=volume(key,half)
	var center:=box.get_center()
	var x:=dx+center.x
	var y:=height+center.y
	var z:=center.z
	var w:=box.size.x
	var h:=box.size.y
	var d:=box.size.z
	var top:=height+box.end.y
	# An inset intake beneath a folded metal cap reads against the sky.
	# Its fins stop inside the overhang to keep the distant outline.
	stair.part(block,x,y-.085,z,w-.32,h-.17,d-.32,tile)
	stair.part(block,x,top-.085,z,w,.17,d,band)
	var front:=box.end.z-.16
	if kind==Kind.SPINE:
		var side:=x+hand*(w*.5-.16)
		stair.part(block,side,y,z,.12,h-.79,d-.89,INTAKE)
		for i in 4:
			stair.part(block,side+hand*.095,y,z+(i-1.5)*1.24,.112,h-.72,.12,STEEL)
		stair.part(block,x,top-.94,front,w-.77,1.08,.12,band)
	elif kind==Kind.LANTERN:
		# Clerestory wrapping the stair head, with a narrow brass sill.
		stair.part(block,x,top-.86,z,w-.23,1.09,d-.23,"536570de")
		stair.part(block,x,top-1.42,z,w-.17,.085,d-.17,BRONZE)
		for s:float in [-1.,1.]:
			stair.part(block,x+s*w*.22,top-.86,front+.077,.10,1.16,.11,band)
	else:
		stair.part(block,x,top-.98,front,w-.83,1.12,.104,INTAKE)
		for i in 3:
			stair.part(block,x,top-.66-i*.32,front+.086,w-.71,.094,.116,STEEL)
	# Project a short eave over the glazed return. It remains inside the
	# surveyed lot, even on a lateral street with a narrow pavement.
	if kind!=Kind.SPINE:
		var span:=half*1.54 if kind==Kind.SETBACK else w
		var at:=dx if kind==Kind.SETBACK else x
		stair.part(block,at,height+.51,FACE+.155,span,.19,.48,band)
		stair.part(block,at,height+.438,FACE+.391,span+.052,.066,.058,BRONZE)
	# Vary the bank length independently of the enclosure. Setback
	# roofs put the bank on the street side of their recessed screen.
	var count:=2+((key>>3)%3)
	var row:=2.42 if kind==Kind.SETBACK else rear+2.1
	var first:=half-1.74
	for i in count:
		var at:=dx-hand*(first-i*1.94)
		stair.part(block,at,height+.66,row,1.5,.98,1.73,STEEL)
		stair.part(block,at,height+1.174,row,1.14,.058,1.34,INTAKE)
	stair.part(block,dx-hand*(first-(count-1)*.97),height+.34,row,(count-1)*1.94+.24,.27,.32,band)

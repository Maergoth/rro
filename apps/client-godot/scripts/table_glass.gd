extends MeshInstance3D
## Retain the same cup and exchange one cached mesh on each visible sip.
## Server timestamps also place a reconnect at exactly the same fill line.
var drink:=""
var level:=-1
var _style:=0
static var _fallback:RefCounted
const Glassware=preload("res://scripts/menu_glass.gd")
var vessel:Dictionary={}
var next_sip:=0
var rest:=Transform3D.IDENTITY
var lifted:=false

func fill_with(id:String,details:Dictionary={},now:=0,art=null) -> void:
	var start:=int(details.get("servedAt",0))
	var end:=int(details.get("emptyAt",0))
	var remaining:=clampi(ceili(6.*float(end-now)/(end-start)),0,6) if end>start else 6
	# The clock predicts the next level change so the hand can reach the
	# glass before it empties. Untimed glassware stays on the table.
	next_sip=roundi(end-(remaining-1)*(end-start)/6.) if remaining>0 and end>start else 0
	var extras:Array=details.get("modifiers",[])
	var temperature:String=details.get("temperature","")
	var key:=hash([id,temperature,extras])
	if mesh and key==_style and level==remaining:return
	if not mesh or key!=_style:
		vessel=Glassware.vessel(id,temperature)
		# Keep separate condiments on the table with the glass.
		if extras.any(func(m):return str(m).begins_with("side-")):vessel.clear()
	_style=key
	drink=id
	level=remaining
	if not art:
		if not _fallback:_fallback=preload("res://scripts/service_props.gd").new()
		art=_fallback
	mesh=art._glass(id,extras,temperature,level)

func set_down() -> void:
	if lifted:
		transform=rest
		lifted=false

# Table-local position of the gripping palm in metres. Keep the rim (or
# straw tip) at the lips through the little tilt at the top of the arc.
func raise_to(seat:Transform3D,mouth:Vector3,amount:float) -> Vector3:
	var h:float=vessel.h
	var w:float=vessel.w
	var tilt:=Basis(Vector3.RIGHT,(-.21 if vessel.straw else -.71)*amount)
	var contact:=Vector3(.017+.18*(h*1.3-vessel.bottom)*.5,h*1.3,.005) if vessel.straw else Vector3(0,h,-w)
	var home:=seat.affine_inverse()*rest.origin
	var base:=home.lerp(mouth-tilt*contact,amount)
	base.y+=.14*amount*(1.-amount)
	transform=seat*Transform3D(tilt,base)
	lifted=true
	var grip_x:=.056 if vessel.warm or vessel.beer or vessel.mule else .013 if vessel.stem else w
	return base+tilt*Vector3(grip_x,h*(.31 if vessel.stem else .54),-.006)

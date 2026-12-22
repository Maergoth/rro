extends MeshInstance3D
## Retain the same cup and exchange one cached mesh on each visible sip.
## Server timestamps also place a reconnect at exactly the same fill line.
var drink:=""
var level:=-1
var _style:=0
static var _fallback:RefCounted
const Glassware=preload("res://scripts/menu_glass.gd")
const Barware=preload("res://scripts/bar_glass.gd")
var vessel:Dictionary={}
var next_sip:=0
var rest:=Transform3D.IDENTITY
var lifted:=false
var condiments:MeshInstance3D

func fill_with(id:String,details:Dictionary={},now:=0,art=null) -> void:
	var start:=int(details.get("servedAt",0))
	var end:=int(details.get("emptyAt",0))
	var remaining:=clampi(ceili(6.*float(end-now)/(end-start)),0,6) if end>start else 6
	# The clock predicts the next level change so the hand can reach the
	# glass before it empties. Untimed glassware stays on the table.
	next_sip=roundi(end-(remaining-1)*(end-start)/6.) if remaining>0 and end>start else 0
	if details.has("sips"):
		# The player's glass changes only when a sip reaches the server.
		remaining=clampi(6-int(details.sips),0,6)
		next_sip=0
	if details.get("glass") and details.get("color"):
		fill_bar(details,remaining,art)
		return
	var extras:Array=details.get("modifiers",[])
	var temperature:String=details.get("temperature","")
	var key:=hash([id,temperature,extras,details.has("sips")])
	if mesh and key==_style and level==remaining:return
	if not mesh or key!=_style:
		vessel=Glassware.vessel(id,temperature)
		if not details.has("sips") and extras.any(func(m):return str(m).begins_with("side-")):vessel.clear()
	_style=key
	drink=id
	level=remaining
	if not art:
		if not _fallback:_fallback=preload("res://scripts/service_props.gd").new()
		art=_fallback
	# NPC glasses with sides stay put. A visitor can lift just the cup
	# without carrying the sugar or cream ramekins to their mouth.
	if condiments:condiments.hide()
	if details.has("sips") and extras:
		var sides:=extras.filter(func(m):return str(m).begins_with("side-"))
		if sides:
			extras=extras.filter(func(m):return not str(m).begins_with("side-"))
			if not condiments:
				condiments=MeshInstance3D.new()
				add_child(condiments)
			var sides_key:="glass-sides/"+",".join(sides)
			if not art.meshes.has(sides_key):
				art._start(true)
				for i in sides.size():
					art._ramekin(Vector3(-.081,0.,.055*(i-1)),sides[i].trim_prefix("side-"))
				art._finish(sides_key)
			condiments.mesh=art.meshes[sides_key]
			condiments.show()
	mesh=art._glass(id,extras,temperature,level)

func fill_bar(info:Dictionary,amount:int=6,art=null) -> void:
	if condiments:condiments.hide()
	var key:=Barware.style_key(info)
	var fill:=clampi(amount,0,6)
	if mesh and key==_style and level==fill:return
	if not art:
		if not _fallback:_fallback=preload("res://scripts/service_props.gd").new()
		art=_fallback
	vessel=Barware.vessel(info)
	_style=key
	drink=info.get("drinkId",info.get("id",""))
	level=fill
	mesh=Barware.make(art,info,level)

func set_down() -> void:
	if lifted:
		transform=rest
		if condiments:condiments.transform=Transform3D.IDENTITY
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
	if condiments:condiments.transform=transform.affine_inverse()*rest
	lifted=true
	var grip_x:=.056 if vessel.warm or vessel.beer or vessel.mule else .013 if vessel.stem else w
	return base+tilt*Vector3(grip_x,h*(.31 if vessel.stem else .54),-.006)

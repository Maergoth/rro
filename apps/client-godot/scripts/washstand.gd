extends "res://scripts/home_furniture.gd"
## Local +Z faces the guest. The mirror insert has its own render layer.
const Basin=preload("res://scripts/collection_kitchen.gd")
const Glass=preload("res://scripts/vanity_mirrors.gd")
const MOUNT:=Vector3(0,1.405,-.227)
const EDGE_TRIM:="dca05b"
const SHADOW:="113440"

func millwork() -> ArrayMesh:
	if meshes.has("vanity"):return meshes.vanity
	_start()
	finish=Finish.ENAMEL
	_joint(Vector3(0,.054,-.016),Vector3(.744,.108,.401),SHADOW)
	_joint(Vector3(0,.362,-.018),Vector3(.846,.549,.486),"145e65",.016)
	# Recessed doors, inset panels and bridge pulls.
	for side:float in [-1.,1.]:
		var centre:=Vector3(.202*side,.369,.232)
		_joint(centre,Vector3(.391,.488,.036),SHADOW)
		_joint(centre+Vector3.BACK*.018,Vector3(.378,.474,.021),"22867e",.009)
		_joint(centre+Vector3.BACK*.027,Vector3(.317,.412,.011),"19736f")
		for height in [.044,-.044]:
			_part("button",Vector3(.065*side,.492+height,.28),Vector3(.011,.018,.011),EDGE_TRIM,Vector3(PI*.5,0,0))
		_joint(Vector3(.065*side,.492,.299),Vector3(.016,.122,.015),GOLD,.007)
	# Wrap the well all the way down to the drain. No slab crosses the bowl.
	var hole:=Vector2(.482,.33)
	_counter_frame(.723,Vector2(.845,.487),hole,.182,"135460")
	_counter_frame(.813,Vector2(.849,.493),hole,.008,EDGE_TRIM)
	finish=Finish.STONE
	_counter_frame(.845,Vector2(.88,.531),hole,.056,"efe4cc")
	_joint(Vector3(0,.843,.265),Vector3(.88,.054,.021),"fff2d6",.009)
	_joint(Vector3(0,.928,-.251),Vector3(.88,.116,.024),"e0e5cc")
	_joint(Vector3(0,.986,-.252),Vector3(.888,.011,.028),EDGE_TRIM)
	finish=Finish.ENAMEL
	Basin._basin(self,"orchard",hole,.203)
	# A framed clear aperture. Frame thickness and bevels stay outside
	# the live reflection, including sight lines from along the wall.
	var half:Vector2=Glass.GLASS_SIZE*.5
	var inner:=MOUNT+Vector3.FORWARD*.004
	for side:float in [-1.,1.]:
		_joint(inner+Vector3((half.x+.021)*side,0,0),Vector3(.045,2.*half.y+.091,.041),SHADOW)
		_joint(inner+Vector3(0,(half.y+.021)*side,0),Vector3(2.*half.x+.011,.045,.041),SHADOW)
		_joint(inner+Vector3((half.x+.005)*side,0,.019),Vector3(.012,2.*half.y+.021,.011),EDGE_TRIM,.004)
		_joint(inner+Vector3(0,(half.y+.005)*side,.019),Vector3(2.*half.x,.012,.011),EDGE_TRIM,.004)
		for end:float in [-1.,1.]:
			_part("button",inner+Vector3((half.x+.025)*side,(half.y+.025)*end,.021),Vector3(.006,.003,.006),GOLD,Vector3(PI*.5,0,0))
	return _finish("vanity")

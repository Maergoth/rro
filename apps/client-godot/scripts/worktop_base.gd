extends "res://scripts/service_props.gd"
## The older commercial range, prep and service models were authored for
## short crew. Lift the intact fixture so its local sockets, food, controls
## and animated parts move together. Keep the horizontal footprint intact.
const LIFTS:={
	"host-stand":.195, "host-stand-pro":.195, "espresso":.185,
	"server-station-pro":.185, "water-station":.185,
	"range":.106, "six-burner-range":.106, "plancha-commercial":.161,
	"prep":.204, "prep-table-refrigerated":.204, "pass":.204, "expo-pass-heated":.204,
	"dish-machine":.204, "dish-machine-high-temp":.204, "three-comp-sink":.28
}
# The standard service station already has its own raised soda shelf.
const LINES:={
	"-host-podium":.195, "-server-console":.185, "-pos-workstation":.185,
	"-beverage-station":.185, "-restaurant-range":.052, "-plancha-griddle":.161,
	"-fry-station":.161, "-prep-counter":.204, "-expo-pass":.204,
	"-dish-machine":.204, "-pot-wash-sink":.28
}

static func rise(id:String) -> float:
	if LIFTS.has(id):return LIFTS[id]
	for suffix:String in LINES:
		if id.ends_with(suffix):return LINES[suffix]
	return 0.

func mount(model:Node3D,entry:Dictionary) -> void:
	var lift:=rise(entry.id)
	if lift<=0.:return
	var wood:bool=entry.id.begins_with("host-") or entry.id.ends_with("-host-podium")
	var w:=minf(-entry.min[0],entry.max[0])
	var d:=minf(-entry.min[1],entry.max[1])
	var key:="%d/%d/%d/%s"%[roundi(w*1000),roundi(d*1000),roundi(lift*1000),wood]
	if not meshes.has(key):
		_start()
		# A recessed toe kick, rubber floor seal and rolled edge under the feet.
		var body:="754132" if wood else "435461"
		var trim:="deac61" if wood else "97acb4"
		_part("box",Vector3(0,-lift*.5,0),Vector3(w-.04,lift*.5-.005,d-.04),body)
		_part("box",Vector3(0,-lift+.006,0),Vector3(w-.033,.006,d-.033),"202933")
		_part("box",Vector3(0,-.009,0),Vector3(w-.004,.009,d-.004),trim)
		_part("box",Vector3(0,-.02,0),Vector3(w-.016,.003,d-.016),"26303a")
		if lift>.12:
			for x in [-w+.068,w-.068]:
				_part("button",Vector3(x,-.05,d-.039),Vector3(.007,.002,.007),trim,Vector3(PI*.5,0,0))
		_textured(key,"timber" if wood else "steel")
	var base:=MeshInstance3D.new()
	base.name="ToeKick"
	base.mesh=meshes[key]
	model.add_child(base)
	model.set_meta("base_height",lift)
	model.position.y+=lift

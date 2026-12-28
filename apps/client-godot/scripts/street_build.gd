extends Control
## A resident editing from the garden stays on the street. No visit is
## opened, no indoor spawn is selected, and neighbours keep seeing them.
const Builder=preload("res://scripts/home_builder.gd")
var trip
var street
var site:Dictionary
var initial_version:int
var builder:Builder

func start(host,place:Dictionary) -> void:
	trip=host
	street=host.street
	site=place
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	street.frozen=true
	street.release()
	street.hud.tell("Opening build tools…")
	trip.game.api.get_json("/v1/housing?regionId="+str(trip.region).uri_encode(),loaded)

func loaded(ok:bool,data:Dictionary,_code:int) -> void:
	if not is_inside_tree() or trip.leaving or not is_instance_valid(street):return
	if not ok:
		resume(data.get("error",{}).get("message","Couldn’t load this property."))
		return
	street.nearest()
	var home:Dictionary=data.home if data.get("home") else {}
	if street.build_site.get("id")!=site.id or home.get("siteId")!=site.id or home.get("tenure")!="own" or home.get("regionId")!=trip.region:
		resume("Build while standing on land you own.")
		trip.refresh_places()
		return
	if not Builder.Room.available():
		resume("Repair the installation to restore the 3D home files.")
		return
	initial_version=data.version
	builder=Builder.new()
	builder.from_ground=true
	add_child(builder)
	builder.closed.connect(finished)
	street.hide()
	builder.setup(trip.game,data,true)

func finished(data:Dictionary) -> void:
	if trip.leaving or not is_instance_valid(street):return
	if int(data.version)==initial_version:
		resume("")
		return
	var game=trip.game
	game.bootstrap.character.cashCents=data.cashCents
	game.bootstrap.housing=data.home.duplicate()
	game.bootstrap.housing.erase("layout")
	# Resolve any shell placed under the builder only after committing.
	# The same block and camera persist, including the parked vehicle.
	trip.threshold.discard()
	var yard:Dictionary=data.get("outside",{})
	var snapshot:Dictionary=yard.get("snapshot",{})
	if snapshot:
		for entry in street.map_blocks.get(street.Preparation.cell(site),[]):
			if entry.id==site.id:entry.exterior=yard.exterior
		site.exterior=yard.exterior
		street.replace_front(site,"",snapshot,true)
		if not street.walkable(street.position_2d):find_clear_ground()
	# Refresh authoritative place/garage metadata and dismiss stale chunks.
	trip.refresh_homes(Callable())
	resume("Home saved")

func find_clear_ground() -> void:
	var origin:Vector2=street.position_2d
	for ring in range(1,81):
		for i in range(-ring,ring):
			for offset in [Vector2(i,-ring),Vector2(ring,i),Vector2(-i,ring),Vector2(-ring,-i)]:
				var p:Vector2=origin+offset*.25
				if street.walkable(p):
					street.position_2d=p
					return

func resume(message:String) -> void:
	street.show()
	street.frozen=false
	street.nearest()
	street.update_camera()
	street.hud.tell(message)
	street.capture()
	queue_free()

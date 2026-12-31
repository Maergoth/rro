extends RefCounted
## The driver sits in the actual trim on owned and dealership drives.
## Each vehicle uses its own meter and the street cockpit.
const Cockpit=preload("res://scripts/commute_cockpit.gd")
var cockpit:=Cockpit.new()
var car
var car_width:float
var car_length:float
var vehicle_recipe:String
var vehicle_sku:String
var listener_id:String
var vehicle_renderer
var exterior_model:Node3D
var catalog_price:int
var base_price:int
var region:String
var energy
var lens:Camera3D
var automatic:=false
var choosing:=false
var driving:=true
var lamps:=preload("res://scripts/car_headlights.gd").new()
var bicycle:=false
var frozen:=false
var focused:bool:
	get:return city.focused
var sound_drive

var paint:ShaderMaterial:
	get:return city.paint
var dealer:={"seated":true,"testing":false}
var inside_id:=""
var orbit:=0.
# Keep the lane ahead in view with the speed and charge readable below it.
const ROAD_PITCH:=-.12
var pitch:=ROAD_PITCH
var speed_unit:String
var hud:RefCounted:
	get:return self
var city
var peer:Dictionary
var ride:Dictionary
var arrival:=false
var map_open:=false
var orbit_delay:=0.
var _searched_at:=Vector2.INF
var _relay:=Vector2.INF
var _last_light:=Vector3.INF
var speed:float:
	get:return float(peer.get("speed",peer.pace)) if peer else car.speed
	set(value):
		if not peer:car.speed=value
var destination:Dictionary:
	get:return city.destination

const Pilot=preload("res://scripts/city_autodrive.gd")
var pilot:Pilot

func can_auto() -> bool:
	return driving and not peer and not dealer.seated and cockpit.cabin_view.touch_display()

func manual() -> void:
	automatic=false
	pilot=null

func start_auto() -> void:
	if not can_auto():
		tell("Auto requires a built-in navigation display and the driver's seat.")
		return
	if not destination:
		show_map()
		return
	if cockpit.cabin_view.door_open() or energy.empty() or city.stops.refuel.busy_hands():
		tell("Close the doors and check your fuel or charge before driving.")
		return
	pilot=Pilot.new()
	if not pilot.plan(city,destination):
		tell(pilot.finish if pilot.finish else "No connected drive to that stop. Check Maps.")
		manual()
		return
	automatic=true
	orbit=0.
	pitch=ROAD_PITCH
	tell("Auto driving to "+str(destination.get("name","your stop"))+"   ·   Steer or brake to take over")

func assistance(dt:float) -> Vector3:
	if not destination or Vector2(destination.x,destination.z)!=pilot.goal or energy.empty() or cockpit.cabin_view.door_open():
		manual()
		return Vector3(0.,0.,1.)
	var input:=pilot.advance(car,dt)
	if pilot.finish:
		tell(pilot.finish)
		manual()
	return input

func tell(message:String) -> void:
	city.tell(message)

func show_map() -> void:
	city.open_phone(true)

func navigation_model() -> String:
	return "" if dealer.seated or peer else city.game.bootstrap.character.get("phoneModel","slate")

func has_navigation() -> bool:
	return not navigation_model().is_empty()

func setup(host,stock:Dictionary,trim:Dictionary,showroom:=true,other:Dictionary={},fitted:Array=[]) -> void:
	fit(host,stock,trim,showroom,other,fitted)
	board()

# Fit actors and trim independently of the active camera and exterior.
# The pending rider can advance dashboard work while the driver decides.
func fit(host,stock:Dictionary,trim:Dictionary,showroom:bool,other:Dictionary,fitted:Array) -> void:
	city=host
	peer=other
	dealer.seated=showroom
	if peer:ride={"rider":true,"peer":false,"packet":{"locked":true}}
	car=peer.node if peer else city.car
	car_width=peer.size.x if peer else car.size.y
	car_length=peer.size.z if peer else car.size.x
	vehicle_recipe=stock.recipe
	vehicle_sku=trim.key
	vehicle_renderer=city.peers.renderer() if peer else car.renderer
	exterior_model=peer.model if peer else car.exterior
	lens=city.camera
	listener_id=city.game.bootstrap.character.id
	region=city.region
	speed_unit="mph" if region.begins_with("us-") or region.begins_with("gb-") else "km/h"
	catalog_price=roundi(trim.priceCents*.01)
	base_price=roundi(stock.variants[0].priceCents*.01)
	energy=city.stops.energy
	if fitted:
		cockpit.actor.free()
		cockpit.actor=fitted[0]
	cockpit.prepare(peer.appearance if peer else city.game.bootstrap.character,not peer.is_empty())
	cockpit.setup(vehicle_renderer,false,car_width,float(city.paint.get_shader_parameter("day")),self)
	if peer:
		cockpit.seat_passenger(vehicle_renderer,city.game.bootstrap.character,fitted[1] if fitted.size()>1 else null)

func board() -> void:
	lamps.setup(self)
	lens.add_child(lamps)
	car.add_child(cockpit)
	while not cockpit.cabin_view.build_next(self):pass
	if peer:
		# The network reports vehicle motion, not the driver's fuel account.
		cockpit.cabin_view.cluster.energy_panel.hide()
	exterior_model.hide()
	# Own the mix with the occupied cabin, including passengers and road
	# tests. A pending ride fitting has no voices until the player boards.
	sound_drive=preload("res://scripts/driving_audio.gd").new()
	sound_drive.setup(self,cockpit)

func discard_fitting() -> void:
	assert(not lamps.get_parent() and not cockpit.get_parent())
	lamps.free()
	cockpit.free()

func leave() -> void:
	driving=false
	manual()
	if is_instance_valid(sound_drive):sound_drive.silence()
	if is_instance_valid(lamps):
		lamps.hide()
		lamps.queue_free()
	if is_instance_valid(exterior_model):exterior_model.show()
	if is_instance_valid(cockpit):
		cockpit.hide()
		cockpit.queue_free()
	peer={}

func look(relative:Vector2) -> void:
	orbit=clampf(orbit-relative.x*.0032,-2.1,2.1)
	pitch=clampf(pitch-relative.y*.0032,-1.18,.7)

# Use station_light's canopy bounds (forecourt_light.gdshaderinc). The
# bonnet crosses the lip before the driver. Keep the gauges self-lit.
static func cover(q:Vector2) -> float:
	return (1.-smoothstep(4.1,5.6,absf(q.y-.37)))*(1.-smoothstep(9.4,11.,absf(q.x)))

func _illuminate(cab) -> void:
	var at:=Vector2(car.position.x,car.position.z)
	if at.distance_squared_to(_searched_at)>18.*18.:
		_searched_at=at
		_relay=Vector2.INF
		for site:Dictionary in city.stops.places:
			if site.kind!="fuel":continue
			var center:=Vector2(site.x,site.z)
			if at.distance_squared_to(center)>36.*36.:continue
			_relay=center
			break
	var weather=city.district.daylight
	var day:float=weather.daylight*(1.-.24*weather.cloud-.18*weather.rain)
	var trim:=0.
	var nose:=0.
	if _relay.is_finite():
		var q:=at-_relay
		trim=cover(q)
		nose=cover(q-Vector2(car.basis.z.x,car.basis.z.z)*car_length*.35)
	var sample:=Vector3(day,trim,nose)
	if sample.is_equal_approx(_last_light):return
	_last_light=sample
	# At night the overhead lamps are warmer and brighter than the street.
	var level:=lerpf(day,.27+.34*day,trim)
	cab.material.set_shader_parameter("day",level)
	cab.mirrors.trim.set_shader_parameter("day",level)
	if exterior_model.has_meta("hood_material"):
		var tint:=Color("7886a0").lerp(Color.WHITE,day)
		var canopy:=Color("bfa483").lerp(Color("cabfb1"),day)
		exterior_model.get_meta("hood_material").set_shader_parameter("outdoor_tint",tint.lerp(canopy,nose))

func update(dt:float) -> void:
	cockpit.pose(dt,speed,0. if peer else car.steering)
	lens.global_position=cockpit.global_transform*cockpit.eye
	if peer:lens.global_position+=cockpit.global_basis.x*(-2.*cockpit.position.x)
	lens.global_basis=car.global_basis*Basis(Vector3.UP,orbit)*Basis(Vector3.RIGHT,pitch)
	var cab=cockpit.cabin_view
	_illuminate(cab)
	var nav=cab.navigation if cab.touch_display() else cab.phone
	if nav and not nav.regional:nav.mount_region(city)
	cab.update(self,dt)
	lamps.update(self,cab.lights,cab.high_beams)

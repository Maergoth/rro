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
var speed:float:
	get:return float(peer.get("speed",peer.pace)) if peer else car.speed
	set(value):
		if not peer:car.speed=value
var destination:Dictionary:
	get:return city.destination

func can_auto() -> bool:
	return false

func tell(message:String) -> void:
	city.tell(message)

func show_map() -> void:
	city.open_phone(true)

func navigation_model() -> String:
	return "" if dealer.seated or peer else city.game.bootstrap.character.get("phoneModel","slate")

func has_navigation() -> bool:
	return not navigation_model().is_empty()

func setup(host,stock:Dictionary,trim:Dictionary,showroom:=true,other:Dictionary={}) -> void:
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
	lamps.setup(self)
	lens.add_child(lamps)
	listener_id=city.game.bootstrap.character.id
	region=city.region
	speed_unit="mph" if region.begins_with("us-") or region.begins_with("gb-") else "km/h"
	catalog_price=roundi(trim.priceCents*.01)
	base_price=roundi(stock.variants[0].priceCents*.01)
	energy=city.stops.energy
	car.add_child(cockpit)
	cockpit.prepare(peer.appearance if peer else city.game.bootstrap.character,not peer.is_empty())
	cockpit.setup(vehicle_renderer,false,car_width,float(city.paint.get_shader_parameter("day")),self)
	while not cockpit.cabin_view.build_next(self):pass
	if peer:
		cockpit.seat_passenger(vehicle_renderer,city.game.bootstrap.character)
		# The network reports vehicle motion, not the driver's fuel account.
		cockpit.cabin_view.cluster.energy_panel.hide()
	exterior_model.hide()

func leave() -> void:
	driving=false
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

func update(dt:float) -> void:
	cockpit.pose(dt,speed,0. if peer else car.steering)
	lens.global_position=cockpit.global_transform*cockpit.eye
	if peer:lens.global_position+=cockpit.global_basis.x*(-2.*cockpit.position.x)
	lens.global_basis=car.global_basis*Basis(Vector3.UP,orbit)*Basis(Vector3.RIGHT,pitch)
	var cab=cockpit.cabin_view
	var nav=cab.navigation if cab.touch_display() else cab.phone
	if nav and not nav.regional:nav.mount_region(city)
	cab.update(self,dt)
	lamps.update(self,cab.lights,cab.high_beams)

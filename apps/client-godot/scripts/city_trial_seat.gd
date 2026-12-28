extends RefCounted
## A showroom drive uses the same trim, seated outfit, gauges and mirrors
## as the street cockpit. Its meter belongs only to this temporary vehicle.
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
var dealer:={"seated":true,"testing":false}
var inside_id:=""
var orbit:=0.
var pitch:=-.31
var speed_unit:String
var hud:RefCounted:
	get:return self
var speed:float:
	get:return car.speed

func has_navigation() -> bool:
	# Never install a personal navigation mount on a dealership car.
	return false

func setup(city,stock:Dictionary,trim:Dictionary) -> void:
	car=city.car
	car_width=car.size.y
	car_length=car.size.x
	vehicle_recipe=stock.recipe
	vehicle_sku=trim.key
	vehicle_renderer=car.renderer
	exterior_model=car.exterior
	lens=city.camera
	listener_id=city.game.bootstrap.character.id
	region=city.region
	speed_unit="mph" if region.begins_with("us-") or region.begins_with("gb-") else "km/h"
	catalog_price=roundi(trim.priceCents*.01)
	base_price=roundi(stock.variants[0].priceCents*.01)
	energy=city.stops.energy
	car.add_child(cockpit)
	cockpit.prepare(city.game.bootstrap.character)
	cockpit.setup(vehicle_renderer,false,car_width,float(city.paint.get_shader_parameter("day")),self)
	while not cockpit.cabin_view.build_next(self):pass
	exterior_model.hide()

func look(relative:Vector2) -> void:
	orbit=clampf(orbit-relative.x*.0032,-2.1,2.1)
	pitch=clampf(pitch-relative.y*.0032,-1.18,.7)

func update(dt:float) -> void:
	cockpit.pose(dt,car.speed,car.steering)
	lens.position=cockpit.global_transform*cockpit.eye
	lens.basis=car.global_basis*Basis(Vector3.UP,orbit)*Basis(Vector3.RIGHT,pitch)
	cockpit.cabin_view.cluster.update(self,dt)
	if DisplayServer.get_name()!="headless":cockpit.cabin_view.mirrors.prime(self)

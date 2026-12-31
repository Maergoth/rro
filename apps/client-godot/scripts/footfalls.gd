extends RefCounted
## Only local physical travel advances the stride. Camera movement, floor
## changes and corrections cannot generate a backlog of catch-up steps.
var distance:=.32
var previous:=Vector2.INF
var left:=false

func moved(point:Vector2,mixer,street=null) -> void:
	var travel:=previous.distance_to(point)
	previous=point
	if travel>.95:
		distance=.32
		return
	if travel<.001:return
	distance+=travel
	if distance<.83:return
	distance=fmod(distance,.83)
	if not is_instance_valid(mixer):return
	var material:="floor"
	if street and not inside(street,point):
		var ground=street.ground
		material="paving" if ground.road_distance(point)<10. or ground.survey.hardscape(point) else "grass"
	left=not left
	mixer.play_effect(material+"_step"+str(int(left)))

func inside(street,point:Vector2) -> bool:
	if street.dining and street.plan.restaurant_bounds.has_point(point):
		return street.dining.interiors.spaces.has(Vector2i(street.cell(point).floor()))
	for tour in street.tours.values():
		if tour.contains(point,street.gallery):return true
	return false

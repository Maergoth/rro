extends Control
## A surveyed model shares the player's current block. A tour has no
## inventory, visit token, edit rights, reservation or separate street.
const Builder=preload("res://scripts/home_builder.gd")
const Frontage=preload("res://scripts/home_frontage.gd")
var trip
var street
var place:Dictionary
var data:Dictionary
var builder:Builder
var frontage:Frontage

func start(host,preview:Dictionary) -> void:
	trip=host
	street=host.street
	data=preview
	place=data.tourSite
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if not Builder.Room.available() or not street.map_blocks.has(street.Preparation.cell(place)):
		street.hud.tell("This address is unavailable. Check the sign again.")
		finish()
		return
	if is_instance_valid(trip.dining) and trip.dining.place:trip.dining.discard()
	trip.threshold.discard()
	street.tour_place=place
	street.replace_front(place,"",{},true)
	trip.threshold.prepare(place,data)
	street.nearest()
	var hint:="Walk through the front door"
	if place.has("apartmentFloor"):hint="Tour unit %d01   ·   Floor %d"%[place.apartmentFloor+1,place.apartmentFloor+1]
	street.hud.tell(hint+"   ·   Return to the sign to buy or rent")

func _process(_dt:float) -> void:
	if builder or trip.leaving or trip.loading or not is_instance_valid(street) or street.frozen:return
	if street.driving or street.position_2d.distance_squared_to(street.point(place))>900.:
		finish()

func open_door() -> void:
	var door:Vector2i=street.entering_door
	var threshold=trip.threshold
	if not street.house_entrances(place).has(door):
		street.resume_trip("Use the front door to tour this home.")
		return
	if not threshold.staged or threshold.candidate.get("id")!=place.id:
		threshold.discard()
		threshold.prepare(place,data)
	trip.loading=true
	threshold.reach(place,door)
	threshold.landing=Vector2(threshold.staged.draft.entry)+Vector2(.5,.5)
	threshold.unlocked={"tour":true}

func enter() -> void:
	var view=trip.threshold.take({"tour":true})
	trip.threshold.unlocked={}
	frontage=Frontage.new()
	builder=Builder.new(view)
	builder.tour_frontage=frontage
	add_child(builder)
	builder.add_child(frontage)
	builder.closed.connect(leave)
	street.hide()
	street.reparent(frontage,false)
	street.replace_front(place,place.id)
	builder.setup(trip.game,data,false,true)
	frontage.builder=builder
	frontage.street=street
	frontage.install(place)

func leave(_state:Dictionary) -> void:
	if not builder.to_street:builder.view.exit_door=Vector2i(2,builder.draft.entry.x)
	var outside=frontage.depart()
	trip.add_child(outside)
	outside.show()
	builder=null
	frontage=null
	# Leave the staircase in place for the descent to the sign.
	trip.threshold.discard()
	trip.threshold.prepare(place,data)
	outside.resume_trip("Return to the For Sale sign to buy or rent")

func finish() -> void:
	if street.tour_place==place:
		if trip.threshold.candidate.get("id")==place.id:trip.threshold.discard()
		street.tour_place={}
		street.replace_front(place,"",{},true)
		street.nearest()
	trip.tour=null
	queue_free()

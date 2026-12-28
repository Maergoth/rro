extends "check-diners.gd"
## Snapshot to real tabletop, including visitors in the same chairs used by a runner.

func diner(id:String) -> Dictionary:
	return {"name":id,"characterId":id,"x":2.5,"y":.5,"kind":"guest","outfit":"casual",
		"primaryColor":"#487a78","secondaryColor":"#f7c586","directionX":0.,"directionY":1.}

func run() -> void:
	root.size=Vector2i(1600,900)
	root.add_child(view)
	view.size=root.get_visible_rect().size
	var meal:={"id":"salmon","slot":"special","side":"asparagus","temperature":"well","modifiers":["lemon"]}
	var other:={"id":"pancakes","slot":"house","side":"fruit","modifiers":["berries"]}
	var cup:={"id":"lime","servedAt":1000,"sips":1}
	var host:=diner("host")
	var companion:=diner("friend")
	var visit:={"id":"v","tableObjectId":"east","guestCharacterId":"host","kind":"player","state":"dining",
		"guestSeats":[{"characterId":"host","seat":1},{"characterId":"friend","seat":2}],"size":2}
	var npc:={"id":"b","tableObjectId":"west","size":2,"kind":"npc","state":"dining",
		"servedMeals":[null,meal],"servedDrinks":[cup,null]}
	var state:={"layout":layout(),"serverTime":1100,"parties":[visit,npc],"presences":[companion,host]}
	view.update_snapshot(state)
	var lead:Dictionary=view.diners.guests["b/0"]
	var second:Dictionary=view.diners.guests["b/1"]
	if lead.plate.visible or not lead.cup.visible or second.cup.visible or not second.plate.visible:
		return fail("Initial NPC dishes waited for a skeleton animation")
	if second.plate.mesh!=view.serving_trays.serving(meal):return fail("Lost NPC meal identity")
	var delivery=preload("res://scripts/tableside_delivery.gd").new()
	delivery.view=view
	delivery.guests=[{"seat":1},{"seat":2}]
	if not delivery._settings(state,"v"):return fail("Cannot deliver to occupied visitor seats")
	visit.servedMeals=[null,meal]
	visit.servedDrinks=[cup,null]
	state.presences.reverse()
	npc.servedMeals=[other,null]
	view.update_snapshot(state)
	if not lead.plate.visible or second.plate.visible:return fail("NPC replacement did not update immediately")
	var first:Dictionary=view.actors.host.seat
	var last:Dictionary=view.actors.friend.seat
	if first.meal or not last.meal or first.props.has("plate") or last.props.has("drink"):
		return fail("Partial delivery crossed visitor seats")
	var drink=first.props.drink
	var plate:MeshInstance3D=last.props.plate
	if drink.level!=5 or not drink.visible or not plate.visible or plate.mesh!=view.serving_trays.serving(meal):
		return fail("Lost visitor meal or drink identity")
	var expected:Transform3D=delivery.by_seat[2].plate
	if not plate.global_transform.is_equal_approx(expected) or not drink.global_transform.is_equal_approx(delivery.by_seat[1].drink):
		return fail("Visitor meal moved when the runner let go")
	delivery._cover(2,"plate")
	if plate.layers!=0:return fail("Duplicate meal under the runner's prop")
	visit.servedMeals[0]=other
	cup.sips=2
	view.update_snapshot(state)
	delivery.restore()
	delivery.free()
	if not plate.layers or last.props.plate!=plate or first.props.plate.mesh!=view.serving_trays.serving(other) or drink.level!=4:
		return fail("Completing a delivery hid or replaced another guest's setting")
	companion.awayFromTable=true
	view.update_snapshot(state)
	if view.actors.friend.has("seat") or not plate.visible or not plate.global_transform.is_equal_approx(expected):
		return fail("Walking to the restroom took a meal along")
	state.presences=[host]
	visit.guestSeats=[visit.guestSeats[0]]
	view.update_snapshot(state)
	if not is_instance_valid(plate) or not plate.global_transform.is_equal_approx(expected):
		return fail("Departed guest's setting disappeared before it was cleared")
	state.visit={"partyId":"v","stage":"eating"}
	view.update_snapshot(state,"host")
	if is_instance_valid(drink) or not first.props.is_empty():return fail("Duplicated the local interactive dishes")
	state.parties=[]
	state.presences=[]
	state.erase("visit")
	view.update_snapshot(state)
	if is_instance_valid(plate) or view.diners.visitor_places:return fail("Failed to bus visitor dishes")
	print("NPC and visitor deliveries, shared handoff positions, seated and walking guests and clearing passed.")
	quit()

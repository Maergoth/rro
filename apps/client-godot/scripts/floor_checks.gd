extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## This layer knows physical locations and our own walk. It never reads ticket
## availability, patience, complaints, or the results of another player's check.
signal requested(spot_id: String)

const UI = preload("res://scripts/atlas_ui.gd")
const RANGE_CELLS := 1.25
const NAVY := Color("102b38")
const RIM := Color("92dfce")
const HOVER := Color("155664")
const HEIGHT := 34.
var worker_id := ""
var project: Callable
var badges := {}
var nearest_id := ""
var _spots := {}
var _pins := {}
var _walking := ""
var _blocked := false
var _first_person := false
var _bar := Panel.new()
var _menu := MenuButton.new()
var _near: Button
var _hint: Label

func _ready() -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	var background := UI.box(Color("092232f2"), Color("446370"), 24)
	_bar.add_theme_stylebox_override("panel",background)
	_bar.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(_bar)
	_menu.text="Locations"
	_menu.flat=false
	_menu.add_theme_font_override("font",UI.font(710))
	_menu.add_theme_font_size_override("font_size",16)
	_menu.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	UI.skin(_menu,NAVY,Color("51898b"),HOVER,18)
	UI.place(_bar,_menu,Rect2(7,7,108,36))
	_menu.get_popup().index_pressed.connect(_choose_location)
	_hint=UI.text(_bar,Rect2(), "", 15, UI.PAPER, 600, HORIZONTAL_ALIGNMENT_CENTER)
	_near=UI.button(_bar,Rect2(),"",check_nearby,15)
	UI.skin(_near,Color("16605c"),RIM,HOVER,18)
	resized.connect(place_badges)
	hide()

func enter_first_person() -> void:
	# The interaction menu still checks spot IDs. No map pins are needed
	# through a perspective lens, where some locations are behind the eye.
	_first_person=true
	_pins.clear()
	_menu.get_popup().hide()
	hide()

func set_blocked(value: bool) -> void:
	_blocked=value
	visible=not _first_person and not _blocked and not _spots.is_empty()
	if _blocked:_menu.get_popup().hide()

func update_state(snapshot: Dictionary) -> void:
	var worker: Dictionary={}
	for person in snapshot.get("presences",[]):
		if person.characterId==worker_id and person.kind=="employee":
			worker=person
			break
	var active: Dictionary={}
	nearest_id=""
	if not worker.is_empty() and snapshot.get("shift",{}).get("state")!="closing":
		var position_cells := Vector2(worker.x,worker.y)
		var closest := RANGE_CELLS
		for spot in snapshot.get("checkSpots",[]):
			active[spot.id]=spot
			var distance := position_cells.distance_to(Vector2(spot.x,spot.y))
			if distance<=closest:
				closest=distance
				nearest_id=spot.id
	var destination: String=snapshot.get("walkingTo","")
	if not active.has(destination):destination=""
	var changed := active!=_spots
	var walking_changed := destination!=_walking
	_walking=destination
	if changed:
		_spots=active
		_sync_buttons()
	if _first_person:return
	if changed:place_badges()
	visible=not _blocked and not _spots.is_empty()
	if changed or walking_changed:
		for id in badges:
			var btn: Button=badges[id]
			var selected: bool=id==_walking
			UI.skin(btn,Color("604526") if selected else NAVY,UI.GOLD if selected else RIM,HOVER,17)
			for state in ["normal","hover","pressed","focus"]:
				var style := btn.get_theme_stylebox(state)
				style.content_margin_left=31
				style.content_margin_right=10
		queue_redraw()
	_hint.text=Bindings.hint("Click to walk and check   ·   WASD move")
	if _walking:_hint.text="Walking to "+_spots[_walking].label+Bindings.hint("   ·   WASD to stop")
	_near.disabled=nearest_id.is_empty()
	_near.text=Bindings.hint("F    Check nearby") if not nearest_id else Bindings.hint("F    Check ")+_spots[nearest_id].label

func _sync_buttons() -> void:
	for id in badges.keys():
		if _spots.has(id):continue
		badges[id].hide()
		badges[id].queue_free()
		badges.erase(id)
	var popup := _menu.get_popup()
	popup.hide()
	popup.clear()
	for spot in _spots.values():
		popup.add_item("Check "+spot.label)
		popup.set_item_metadata(popup.item_count-1,spot.id)
		var button: Button=badges.get(spot.id)
		if not button:
			button=UI.button(self,Rect2(),spot.label,requested.emit.bind(spot.id),16)
			button.mouse_filter=MOUSE_FILTER_PASS
			UI.mark(button,"cook" if spot.kind=="kitchen" else "server",8,7,20,RIM)
			badges[spot.id]=button
		button.text=spot.label
		button.tooltip_text="Walk to "+spot.label+" and check in"
		var label_width := button.get_theme_font("font").get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		button.size=Vector2(ceilf(label_width)+43,HEIGHT)

func _choose_location(index: int) -> void:
	requested.emit(_menu.get_popup().get_item_metadata(index))

func check_nearby() -> void:
	if nearest_id:requested.emit(nearest_id)

func pick_marker(point: Vector2) -> bool:
	var closest := 15.
	var target := ""
	for id in _pins:
		var distance := point.distance_to(_pins[id])
		if distance<closest:
			closest=distance
			target=id
	if not target:return false
	requested.emit(target)
	return true

func place_badges() -> void:
	if not is_node_ready() or _first_person:return
	var width := clampf(size.x-24,0.,600.)
	_bar.size=Vector2(width,50)
	_bar.position=Vector2((size.x-width)*.5,size.y-63).round()
	_hint.position=Vector2(118,0)
	_hint.size=Vector2(maxf(0.,width-280),50)
	_near.position=Vector2(width-159,7)
	_near.size=Vector2(152,36)
	_pins.clear()
	var occupied: Array[Rect2]=[]
	var usable := Rect2(10,60,maxf(0.,size.x-20),maxf(0.,size.y-205))
	var projected := {}
	for id in _spots:
		var spot: Dictionary=_spots[id]
		var center := Vector2(spot.get("markerX",spot.x),spot.get("markerY",spot.y))
		# Overflow tables can have a floor anchor instead of a piece of furniture.
		var height := .88 if spot.kind=="kitchen" else .74
		if center==Vector2(spot.x,spot.y):height=0.
		var pin: Vector2=project.call(center,height)
		projected[id]=pin
		occupied.append(Rect2(pin-Vector2(6,6),Vector2(12,12)))
	for id in _spots:
		var button: Button=badges[id]
		var pin: Vector2=projected[id]
		button.hide()
		if not Rect2(Vector2.ZERO,size).has_point(pin):continue
		# Nearby tables can project onto the same screen point. Find a free
		# label slot and leave room for the worker arriving at that table.
		var approach := Vector2(_spots[id].x,_spots[id].y)
		var feet: Vector2=project.call(approach,0.)
		var head: Vector2=project.call(approach,1.96)
		# Perspective can invert the projected endpoints or tilt the axis.
		var actor := Rect2(head,feet-head).abs().grow_individual(16.,14.,16.,10.)
		var slot := _slot(pin,button.size,usable,occupied,actor)
		if slot.size==Vector2.ZERO:continue # Still reachable from Locations.
		button.position=slot.position
		button.show()
		_pins[id]=pin
		occupied.append(slot.grow(5))
	queue_redraw()

func _slot(pin: Vector2, extent: Vector2, usable: Rect2, occupied: Array[Rect2], actor: Rect2) -> Rect2:
	var fallback := Rect2()
	var side := 1. if actor.get_center().x<=pin.x else -1.
	for offset in [Vector2(0,-34),Vector2(38*side,-34),Vector2(68*side,-29),Vector2(-68*side,-29),
			Vector2(0,34),Vector2(-68,29),Vector2(68,29),Vector2(0,-76),Vector2(0,76),
			Vector2(-75,-73),Vector2(75,-73),Vector2(-75,73),Vector2(75,73)]:
		var corner: Vector2=(pin+offset-extent*.5).round()
		var candidate := Rect2(corner,extent)
		if not usable.encloses(candidate):continue
		var free_slot := true
		for previous in occupied:
			if previous.intersects(candidate):
				free_slot=false
				break
		if not free_slot:continue
		if not actor.intersects(candidate):return candidate
		if fallback.size==Vector2.ZERO:fallback=candidate
	return fallback

func _draw() -> void:
	for id in _pins:
		var anchor: Vector2=_pins[id]
		var center: Vector2=badges[id].get_rect().get_center()
		var tint: Color=UI.GOLD if id==_walking else RIM
		draw_line(center,anchor,NAVY,4,true)
		draw_line(center,anchor,tint,2,true)
		draw_circle(anchor,5,NAVY,true,-1,true)
		draw_circle(anchor,3,tint,true,-1,true)

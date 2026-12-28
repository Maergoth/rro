class_name RestaurantFloor
extends Control
const Bindings=preload("res://scripts/control_bindings.gd")

const IsoRoom = preload("res://scripts/iso_room.gd")
const FloorChecks = preload("res://scripts/floor_checks.gd")
var iso: IsoRoom
var floor_hud
var guest_view
var guest_bite
signal bite_requested(payload:Dictionary)
var guest_menu
var guest_sip
signal sip_requested(payload: Dictionary)
var first_person:=false
var look_yaw:=0.
var look_pitch:=-.17
var visits: FloorChecks
var visits_blocked := false:
	set(value):
		visits_blocked = value
		if is_instance_valid(visits):visits.set_blocked(value)

signal build_action_requested(action: String, payload: Dictionary)
signal movement_input(direction: Vector2)
signal look_input(angles: Vector2)
signal object_selected(object_data: Dictionary)
signal visit_requested(spot_id: String)
# External floor selectors emit this signal to open the corresponding ticket.
@warning_ignore("unused_signal")
signal event_selected(ticket_id: String)
signal player_selected(character_id: String, at: Vector2)

var snapshot: Dictionary = {}
var content: Dictionary = {}
var layout: Dictionary = {}
var build_mode := false
var build_tool := "select"
var selected_catalog_id := ""
var build_rotation := 0
var cell_pixels := 34.0
var camera_offset := Vector2(55, 55)
var panning := false
var pan_origin := Vector2.ZERO
var camera_origin := Vector2.ZERO
var painting := false
var paint_cells: Dictionary = {}
var dragging_object: Dictionary = {}
var drag_preview_cell := Vector2i.ZERO
const Movement = preload("res://scripts/movement.gd")
var motion := Movement.new()
var down_until:=0
var local_id := ""
var local_actor: Dictionary = {}
var step_time := 0.
var last_sent_direction := Vector2.ZERO
var last_look := Vector2.INF
var last_look_at := -100
var texture_cache: Dictionary = {}

const FLOOR_COLORS := {
	"sealed-concrete": Color("586367"), "quarry-tile": Color("805f4b"), "white-hex": Color("d9d6ca"),
	"slate-tile": Color("424d54"), "oak-plank": Color("8f6c48"), "walnut-plank": Color("5d4030"),
	"terrazzo": Color("b7a78d"), "pattern-cement": Color("6d8191"), "commercial-vinyl": Color("8c907f"),
	"rubber-kitchen": Color("27373c"), "entry-mat": Color("33383a"), "outdoor-paver": Color("85796a")
}

const CATEGORY_COLORS := {
	"Dining": Color("b98551"), "Service": Color("4b8c83"), "Kitchen": Color("bd5548"),
	"Utility": Color("52758f"), "Decor": Color("6e9364"), "Storage": Color("80705d"), "Office": Color("776487")
}

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	queue_redraw()

func set_content(value: Dictionary) -> void:
	content = value
	queue_redraw()

func set_snapshot(value: Dictionary) -> void:
	# Keep the authoritative snapshot immutable for ticket and presence logic.
	snapshot = value.duplicate()
	layout = value.get("layout", {})
	local_actor={}
	if local_id and layout.has("collision"):
		snapshot.presences=value.presences.duplicate()
		for i in snapshot.presences.size():
			if snapshot.presences[i].characterId!=local_id:continue
			local_actor=snapshot.presences[i].duplicate()
			snapshot.presences[i]=local_actor
			var health:Dictionary=value.get("vitals",{})
			motion.pace=float(health.get("speed",1.))
			motion.energy_max=float(health.get("physicalMax",100.))
			motion.energy=clampf(health.get("physical",100.),0.,motion.energy_max)
			motion.exhausted=bool(health.get("exhausted",false))
			motion.zen=bool(health.get("zen",false))
			var collision:Dictionary=layout.collision.duplicate()
			if layout.get("walkToWork"):
				collision.people=[]
				if collision.has("stairs"):collision.personHeights=[]
				for p in value.presences:
					if p.characterId==local_id or (p.get("kind")=="guest" and not p.get("awayFromTable",false)):continue
					collision.people.append(Vector2(p.x,p.y))
					if collision.has("stairs"):collision.personHeights.append(p.get("elevation",0.))
				for p in layout.get("crewPositions",[]):
					collision.people.append(Vector2(p.x,p.y))
					if collision.has("stairs"):collision.personHeights.append(p.get("elevation",0.))
				for hit in layout.get("impacts",[]):
					if hit.id==local_id:down_until=maxi(down_until,Time.get_ticks_msec()+int(hit.until-value.serverTime))
			motion.reconcile(collision,local_actor)
			if collision.has("stairs"):local_actor.elevation=motion.elevation
			local_actor.x=motion.position.x
			local_actor.y=motion.position.y
			break
	if is_instance_valid(iso) and iso.visible:refresh_3d()
	if is_instance_valid(visits):visits.update_state(snapshot)
	queue_redraw()

func enable_guest_view() -> void:
	if build_mode or not is_instance_valid(iso) or is_instance_valid(guest_view):return
	first_person=true
	guest_view=preload("res://scripts/guest_view.gd").new()
	add_child(guest_view)
	guest_view.setup(self)
	if snapshot.has("visit"):
		guest_sip=preload("res://scripts/guest_sip.gd").new()
		add_child(guest_sip)
		guest_sip.setup(guest_view)
		guest_bite=preload("res://scripts/guest_bite.gd").new()
		add_child(guest_bite)
		guest_bite.setup(guest_view)

func enable_visits(character_id: String) -> void:
	if build_mode or character_id.is_empty():return
	if not is_instance_valid(visits):
		visits=FloorChecks.new()
		add_child(visits)
		visits.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		visits.requested.connect(request_visit)
		visits.project=project_visit
	visits.worker_id=character_id
	visits.set_blocked(visits_blocked)
	visits.update_state(snapshot)
	if is_instance_valid(iso) and iso.visible:refresh_3d()
	queue_redraw()

func project_visit(point: Vector2, elevation: float) -> Vector2:
	if is_instance_valid(iso) and iso.visible:return iso.grid_to_screen(point,elevation)
	return grid_to_screen(point)

func refresh_visits() -> void:
	if is_instance_valid(visits):visits.place_badges()

func can_visit() -> bool:
	return not build_mode and not visits_blocked and is_processing() and is_instance_valid(visits) and (first_person or visits.is_visible_in_tree())

func request_visit(spot_id: String) -> void:
	if not can_visit() or not visits.badges.has(spot_id):return
	# A trailing stop from earlier manual movement must not cancel a new walk.
	last_sent_direction=Vector2.ZERO
	visit_requested.emit(spot_id)

func refresh_3d() -> void:
	iso.update_snapshot(snapshot,local_id,false,not local_id.is_empty())
	iso.foley.sync(iso,snapshot,local_id)
	if is_instance_valid(guest_view):guest_view.refresh(snapshot)
	if is_instance_valid(guest_sip):guest_sip.refresh(snapshot)
	if is_instance_valid(guest_bite):guest_bite.refresh(snapshot)

# Staff and guest controllers own the live lens. Re-entering the same room
# must never hide it and expose the builder's floor plan.
func enable_3d(curb_view:RefCounted=null,prepared:IsoRoom=null) -> bool:
	if build_mode or not IsoRoom.available():return false
	if not is_instance_valid(iso):
		iso=prepared if prepared else IsoRoom.new()
		iso.scenery.curb_view=curb_view
		iso.playable=true
		if prepared:
			iso.reparent(self,false)
			iso.refresh_lighting()
		else:add_child(iso)
		iso.camera_changed.connect(refresh_visits)
		iso.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if is_instance_valid(visits):move_child(visits,-1)
	iso.show()
	if prepared:iso.refresh_quality()
	refresh_3d()
	refresh_visits()
	queue_redraw()
	return true

func _unhandled_key_input(event: InputEvent) -> void:
	if visits_blocked or not event is InputEventKey or not event.pressed or event.echo:return
	if is_instance_valid(guest_menu) and guest_menu.book_key(Bindings.code(event)):
		get_viewport().set_input_as_handled()
	elif is_instance_valid(guest_view) and guest_view.key_input(Bindings.code(event)):
		get_viewport().set_input_as_handled()
	elif build_mode and is_instance_valid(iso) and iso.visible:
		iso.key_input(Bindings.code(event))

func set_layout(value: Dictionary) -> void:
	layout = value
	if is_instance_valid(iso) and iso.visible:refresh_3d()
	queue_redraw()

func set_build_mode(enabled: bool) -> void:
	build_mode = enabled
	if is_instance_valid(visits):visits.set_blocked(enabled or visits_blocked)
	build_tool = "select"
	selected_catalog_id = ""
	queue_redraw()

func select_tool(tool: String, catalog_id := "") -> void:
	build_tool = tool
	selected_catalog_id = catalog_id
	dragging_object = {}
	paint_cells.clear()
	queue_redraw()

func grid_to_screen(point: Vector2) -> Vector2:
	return camera_offset + point * cell_pixels

func screen_to_grid(point: Vector2) -> Vector2i:
	var cell := (point - camera_offset) / cell_pixels
	return Vector2i(floori(cell.x), floori(cell.y))

func inside_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < int(layout.get("width", 0)) and cell.y < int(layout.get("height", 0))

func furniture_definition(id: String) -> Dictionary:
	for definition in content.get("furniture", []):
		if str(definition.get("id", "")) == id:
			return definition
	return {}

func object_at(cell: Vector2i) -> Dictionary:
	var objects: Array = layout.get("objects", [])
	for index in range(objects.size() - 1, -1, -1):
		var object: Dictionary = objects[index]
		var definition := furniture_definition(str(object.get("definitionId", "")))
		if definition.is_empty(): continue
		var width := int(object.get("width",definition.get("width", 1)))
		var height := int(object.get("height",definition.get("height", 1)))
		if int(object.get("rotation", 0)) in [90, 270]:
			var swap := width; width = height; height = swap
		if cell.x >= int(object.get("x", 0)) and cell.x < int(object.get("x", 0)) + width and cell.y >= int(object.get("y", 0)) and cell.y < int(object.get("y", 0)) + height:
			return object
	return {}

# The camera stays under direct input. Only the visible rig on each client
# interpolates these angles. Godot cameras face -Z and the wardrobe faces +Z.
func _share_look() -> void:
	var angles:=Vector2(look_yaw,look_pitch)
	if is_instance_valid(guest_view):
		angles=Vector2(iso.lens.rotation.y,iso.lens.rotation.x)
	angles.x=wrapf(angles.x+PI,-PI,PI)
	iso.set_look(local_id,angles)
	if iso.actors.size()<2:
		last_look=Vector2.INF
		return
	var now:=Time.get_ticks_msec()
	var elapsed:=now-last_look_at
	# A sparse refresh lets a new observer see a stationary player's gaze.
	var interval:=500 if is_instance_valid(guest_view) else 100
	if elapsed<interval or (elapsed<2000 and angles.distance_squared_to(last_look)<.0001):return
	last_look_at=now
	last_look=angles
	look_input.emit(angles)

func _process(delta: float) -> void:
	if build_mode or visits_blocked or not local_actor:return
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if is_instance_valid(floor_hud) and floor_hud.input_blocked():direction=Vector2.ZERO
	_walk(direction,delta)

# The raised phone owns clicks. Only its live viewfinder may send movement
# through the normal prediction, collision and input sampling path.
func photo_input(turn:Vector2,direction:Vector2,delta:float) -> void:
	if delta<=0. or build_mode or not is_processing() or not local_actor or not is_visible_in_tree():
		stop_walking()
		return
	if turn:
		if is_instance_valid(guest_view):guest_view._turn(-turn.x*.004,-turn.y*.004)
		elif is_instance_valid(floor_hud):floor_hud.turn_view(turn)
	_walk(direction,delta)

func _walk(direction:Vector2,delta:float) -> void:
	if first_person and is_instance_valid(iso):_share_look()
	if is_instance_valid(floor_hud) and floor_hud.staff_table:return
	if (local_actor.get("kind")=="guest" or is_instance_valid(guest_view)) and not local_actor.get("awayFromTable",false):return
	if Time.get_ticks_msec()<down_until:direction=Vector2.ZERO
	direction=direction.rotated(-look_yaw)
	if direction.length()<=.05:direction=Vector2.ZERO
	step_time+=minf(.1,delta)
	var changed:=false
	while step_time>=1./Movement.HZ:
		step_time-=1./Movement.HZ
		motion.frame_offset=Vector2.ZERO
		if direction != last_sent_direction or direction != Vector2.ZERO:
			movement_input.emit(direction)
			last_sent_direction = direction
			changed=true
	if changed:show_prediction(direction)

func show_prediction(direction: Vector2) -> void:
	if not local_actor:return
	local_actor.x=motion.position.x
	local_actor.y=motion.position.y
	if motion.map.has("stairs"):local_actor.elevation=motion.elevation
	local_actor.directionX=direction.x
	local_actor.directionY=direction.y
	snapshot.walkingTo=""
	if is_instance_valid(visits):visits.update_state(snapshot)
	if is_instance_valid(iso) and iso.visible:
		iso.predict(local_id,motion.position,direction,motion.elevation)
	else:queue_redraw()

func stop_walking() -> void:
	if last_sent_direction != Vector2.ZERO:
		movement_input.emit(Vector2.ZERO)
		last_sent_direction = Vector2.ZERO

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not build_mode:stop_walking()

func _exit_tree() -> void:
	last_sent_direction=Vector2.ZERO

# Pick the projected head-to-foot segment, with the same camera and smoothed
# positions used to draw it. Keep mouse events on build mode's normal path.
func player_at(pixel: Vector2) -> String:
	var nearest:=""
	var best:=INF
	for person in snapshot.get("presences",[]):
		var id: String=person.characterId
		var score: float
		if is_instance_valid(iso) and iso.visible:
			if not iso.actors.has(id):continue
			var body: Node3D=iso.actors[id].actor
			if not body.visible or iso.lens.is_position_behind(body.global_position):continue
			if first_person and is_instance_valid(floor_hud) and not floor_hud._reachable(Vector2(person.x,person.y),4.5):continue
			var foot:=iso.project_to_floor(body.global_position)
			var head:=iso.project_to_floor(body.to_global(Vector3.UP*1.76))
			var label:=iso.project_to_floor(body.to_global(Vector3.UP*2.04))
			var height:=foot.distance_to(head)
			var closest:=Geometry2D.get_closest_point_to_segment(pixel,head,foot)
			var radius:=clampf(height*.19,10.,68.)
			score=pixel.distance_to(closest)/radius
			var hit:=Vector2(maxf(21.,height*.04*str(person.name).length()),maxf(8.,height*.07))
			if Rect2(label-hit,hit*2.).has_point(pixel):score=minf(score,pixel.distance_to(label)/hit.length())
		else:
			score=grid_to_screen(Vector2(person.x,person.y)).distance_to(pixel)/18.
		if score<=1. and score<best:
			nearest=id
			best=score
	return nearest

func _gui_input(event: InputEvent) -> void:
	if not build_mode:
		# FloorHUD handles employee input, including interaction and social clicks.
		if visits_blocked or not is_instance_valid(guest_view):return
		if is_instance_valid(guest_menu) and guest_menu.book_input(event):
			mouse_default_cursor_shape=CURSOR_POINTING_HAND if guest_menu.points_at_control() else CURSOR_ARROW
			accept_event()
			return
		if is_instance_valid(guest_sip):
			if event is InputEventMouseMotion:
				mouse_default_cursor_shape=CURSOR_POINTING_HAND if guest_sip.hover(event.position) or guest_bite.hover(event.position) or guest_view.cabinet(event.position) else CURSOR_ARROW
			elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
				if guest_sip.elapsed<0. and is_instance_valid(guest_bite):
					var bite:Dictionary=guest_bite.click(event.position)
					if bite:
						bite_requested.emit(bite)
						accept_event()
						return
					if guest_bite.elapsed>=0.:return
				var sip:Dictionary=guest_sip.click(event.position)
				if sip:
					sip_requested.emit(sip)
					accept_event()
					return
		if guest_view.look_input(event):
			accept_event()
		elif is_processing() and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
			var id:=player_at(event.position)
			if id:
				player_selected.emit(id,get_global_transform()*event.position)
				accept_event()
		return
	if is_instance_valid(iso) and iso.visible:
		if iso.camera_input(event):accept_event()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var before := screen_to_grid(event.position)
		cell_pixels = clampf(cell_pixels * (1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.89), 18.0, 76.0)
		camera_offset += event.position - grid_to_screen(Vector2(before) + Vector2(0.5, 0.5))
		refresh_visits()
		queue_redraw(); accept_event(); return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		panning = event.pressed
		pan_origin = event.position
		camera_origin = camera_offset
		accept_event(); return
	if event is InputEventMouseMotion and panning:
		camera_offset = camera_origin + event.position - pan_origin
		refresh_visits()
		queue_redraw(); accept_event(); return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		build_rotation = (build_rotation + 90) % 360
		if not dragging_object.is_empty():
			build_action_requested.emit("move", {"id": dragging_object.get("id", ""), "x": drag_preview_cell.x, "y": drag_preview_cell.y, "rotation": build_rotation})
			dragging_object = {}
		queue_redraw(); accept_event(); return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var cell := screen_to_grid(event.position)
		if not inside_grid(cell): return
		if event.pressed:
			if build_tool == "floor":
				painting = true; paint_cells.clear(); paint_cells["%d:%d" % [cell.x, cell.y]] = {"x": cell.x, "y": cell.y}; queue_redraw()
			elif build_tool in ["wall", "door", "arch"]:
				var cell_origin := grid_to_screen(Vector2(cell))
				var local: Vector2 = (event.position - cell_origin) / cell_pixels
				var distances := {"north": local.y, "south": 1.0-local.y, "west": local.x, "east": 1.0-local.x}
				var edge := "north"
				for candidate in distances.keys():
					if float(distances[candidate]) < float(distances[edge]): edge = candidate
				var opening := "solid" if build_tool == "wall" else ("service-door" if build_tool == "door" else "arch")
				build_action_requested.emit("wall", {"x": cell.x, "y": cell.y, "edge": edge, "wallStyleId": selected_catalog_id, "openingType": opening, "rotation": build_rotation})
			elif build_tool == "object" and not selected_catalog_id.is_empty():
				build_action_requested.emit("place", {"definitionId": selected_catalog_id, "x": cell.x, "y": cell.y, "rotation": build_rotation})
			else:
				var object := object_at(cell)
				if not object.is_empty():
					dragging_object = object.duplicate(true)
					drag_preview_cell = cell
					build_rotation = int(object.get("rotation", 0))
					object_selected.emit(object)
		else:
			if painting:
				painting = false
				build_action_requested.emit("floor", {"surfaceId": selected_catalog_id, "cells": paint_cells.values()})
				paint_cells.clear()
			elif not dragging_object.is_empty():
				build_action_requested.emit("move", {"id": dragging_object.get("id", ""), "x": cell.x, "y": cell.y, "rotation": build_rotation})
				dragging_object = {}
		queue_redraw(); accept_event(); return
	if event is InputEventMouseMotion:
		var cell := screen_to_grid(event.position)
		if painting and inside_grid(cell):
			paint_cells["%d:%d" % [cell.x, cell.y]] = {"x": cell.x, "y": cell.y}
			queue_redraw(); accept_event()
		elif not dragging_object.is_empty() and inside_grid(cell):
			drag_preview_cell = cell
			queue_redraw(); accept_event()

func _draw() -> void:
	if not build_mode or (is_instance_valid(iso) and iso.visible):return
	draw_rect(Rect2(Vector2.ZERO, size), Color("091114"), true)
	if layout.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(30, 50), "Waiting for authoritative layout…", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("91a1a1"))
		return
	for cell in layout.get("cells", []):
		var draw_position := grid_to_screen(Vector2(float(cell.get("x", 0)), float(cell.get("y", 0))))
		var rect := Rect2(draw_position, Vector2.ONE * cell_pixels)
		var color: Color = FLOOR_COLORS.get(str(cell.get("surfaceId", "sealed-concrete")), Color("586367"))
		color=preload("res://scripts/finishes.gd").tint(cell.get("surfaceId",""),color)
		draw_rect(rect, color, true)
		draw_rect(rect, Color(color).darkened(0.22), false, 1.0)
	if painting:
		for value in paint_cells.values():
			var rect := Rect2(grid_to_screen(Vector2(value.x, value.y)), Vector2.ONE * cell_pixels)
			draw_rect(rect.grow(-2), Color("efbc54", 0.55), true)
	if build_mode:
		for seam in layout.get("connections",[]):
			var here:=grid_to_screen(Vector2(seam.x+.5,seam.y+.5))
			var there:=grid_to_screen(Vector2(seam.nx+.5,seam.ny+.5))
			draw_line(here,there,Color("9af8cd"),cell_pixels*.23,true)
			for p in [here,there]:draw_circle(p,cell_pixels*.14,Color("9af8cd"))
	for wall in layout.get("walls", []):
		draw_wall(wall)
	for object in layout.get("objects", []):
		if not dragging_object.is_empty() and str(object.get("id", "")) == str(dragging_object.get("id", "")): continue
		draw_object(object)
	if not dragging_object.is_empty():
		var preview := dragging_object.duplicate()
		preview.x = drag_preview_cell.x; preview.y = drag_preview_cell.y; preview.rotation = build_rotation
		draw_object(preview, 0.65)
	for incident in snapshot.get("incidents", []): draw_incident(incident)
	# Visit badges replace the old hash-positioned party dots for staff.
	if not is_instance_valid(visits):
		for party in snapshot.get("parties", []): draw_party(party)
	for avatar in snapshot.get("presences", []): draw_avatar(avatar)
	draw_hud()

func draw_wall(wall: Dictionary) -> void:
	var x := float(wall.get("x", 0)); var y := float(wall.get("y", 0)); var edge := str(wall.get("edge", "north"))
	var start := grid_to_screen(Vector2(x, y)); var finish := start
	match edge:
		"north": finish += Vector2(cell_pixels, 0)
		"south": start += Vector2(0, cell_pixels); finish = start + Vector2(cell_pixels, 0)
		"west": finish += Vector2(0, cell_pixels)
		"east": start += Vector2(cell_pixels, 0); finish = start + Vector2(0, cell_pixels)
	var opening := str(wall.get("openingType", "solid"))
	var color := Color("d1cab5") if opening == "solid" else Color("82ccb1")
	draw_line(start, finish, Color("172024"), 7)
	if opening == "solid": draw_line(start, finish, color, 3)
	else:
		draw_line(start, start.lerp(finish, .28), color, 3); draw_line(start.lerp(finish, .72), finish, color, 3)

func draw_object(object: Dictionary, alpha := 1.0) -> void:
	var definition := furniture_definition(str(object.get("definitionId", "")))
	if definition.is_empty(): return
	var source_width := int(object.get("width",definition.get("width", 1))); var source_height := int(object.get("height",definition.get("height", 1)))
	var width := source_width; var height := source_height
	var item_rotation := int(object.get("rotation", 0)) % 360
	if item_rotation in [90, 270]:
		var swap := width
		width = height
		height = swap
	var rect := Rect2(grid_to_screen(Vector2(float(object.get("x", 0)), float(object.get("y", 0)))) + Vector2.ONE * 2, Vector2(width, height) * cell_pixels - Vector2.ONE * 4)
	var color: Color = CATEGORY_COLORS.get(str(definition.get("category", "Decor")), Color("6e9364"))
	var condition := str(object.get("state", "operational"))
	var wear := float(object.get("wear", 0))
	if condition == "broken": color = Color("7b3e3e")
	elif condition == "worn": color = color.darkened(.24)
	color.a = alpha
	draw_style_box(make_object_box(color), rect)
	var texture := texture_for(definition)
	if texture != null:
		var source_size := Vector2(source_width, source_height) * cell_pixels - Vector2.ONE * 8
		var condition_tint := Color(1, 1, 1, alpha)
		if condition == "broken": condition_tint = Color(.62, .43, .40, alpha)
		elif condition == "worn": condition_tint = Color(.78, .72, .65, alpha)
		draw_set_transform(rect.get_center(), deg_to_rad(float(item_rotation)), Vector2.ONE)
		draw_texture_rect(texture, Rect2(-source_size * .5, source_size), false, condition_tint)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var symbol := str(definition.get("symbol", str(definition.get("name", "?"))[0]))
	if texture == null: draw_string(ThemeDB.fallback_font, rect.get_center() + Vector2(-5, 5), symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, clampi(int(cell_pixels * .45), 11, 22), Color("f7f0db", alpha))
	if cell_pixels > 30:
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(5, 14), str(definition.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, int(rect.size.x - 10), 10, Color("f7f0db", alpha * .92))
		if condition in ["worn", "broken"]:
			draw_string(ThemeDB.fallback_font, rect.position + Vector2(5, rect.size.y - 5), "%s · %.0f%%" % [condition.to_upper(), wear], HORIZONTAL_ALIGNMENT_LEFT, int(rect.size.x - 10), 10, Color("ffc6a5", alpha))

func make_object_box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new(); box.bg_color = color; box.border_color = Color(color).lightened(.25); box.set_border_width_all(2); box.set_corner_radius_all(5); return box

func texture_for(definition: Dictionary) -> Texture2D:
	var key := str(definition.get("id", ""))
	var asset_key := str(definition.get("assetId", key))
	for generated_key in [asset_key, key]:
		var generated_path := "res://assets/objects/generated/%s.png" % generated_key
		if ResourceLoader.exists(generated_path):
			if texture_cache.has(generated_path): return texture_cache[generated_path]
			var generated_texture := load(generated_path) as Texture2D
			texture_cache[generated_path] = generated_texture
			return generated_texture
	var mapping := {"table-two": "table-two", "oak-two-top": "table-two", "table-four": "table-four", "walnut-four-top": "table-four", "host-stand": "host-stand", "host-stand-pro": "host-stand", "range": "range", "six-burner-range": "range", "prep": "prep-table", "prep-table-refrigerated": "prep-table", "dish-machine": "dish-machine", "dish-machine-high-temp": "dish-machine", "service-station": "service-station", "server-station-pro": "service-station", "plants": "plant", "large-planter": "plant"}
	var file_name := str(mapping.get(key, mapping.get(asset_key, "")))
	if file_name.is_empty(): return null
	if texture_cache.has(file_name): return texture_cache[file_name]
	var path := "res://assets/objects/%s.svg" % file_name
	if not ResourceLoader.exists(path): return null
	var texture := load(path) as Texture2D
	texture_cache[file_name] = texture
	return texture

func draw_avatar(avatar: Dictionary) -> void:
	var draw_position := grid_to_screen(Vector2(float(avatar.get("x", 0)), float(avatar.get("y", 0))))
	var primary := Color(str(avatar.get("primaryColor", "#2f684f"))); var secondary := Color(str(avatar.get("secondaryColor", "#d6a84b")))
	draw_circle(draw_position, 12, Color("101719")); draw_circle(draw_position, 10, primary); draw_arc(draw_position, 8, -PI*.1, PI*.9, 16, secondary, 4)
	var direction := Vector2(float(avatar.get("directionX", 0)), float(avatar.get("directionY", 1)))
	if direction.length() > .1: draw_line(draw_position, draw_position + direction.normalized() * 15, Color("f5e7c5"), 2)
	draw_string(ThemeDB.fallback_font, draw_position + Vector2(-24, -16), str(avatar.get("name", "Player")), HORIZONTAL_ALIGNMENT_CENTER, 48, 10, Color("f1ecda"))

func draw_party(party: Dictionary) -> void:
	var index: int = absi(str(party.get("id", "")).hash()) % 8
	var draw_position := grid_to_screen(Vector2(3 + index * 1.55, 5 + (index % 2) * 5))
	draw_circle(draw_position, 7, Color("d7d0bd")); draw_circle(draw_position, 3, Color("573f36"))
	if int(party.get("patience", 100)) < 40: draw_arc(draw_position, 12, 0, TAU, 24, Color("dc5b4a"), 2)

func draw_incident(incident: Dictionary) -> void:
	var draw_position := grid_to_screen(Vector2(float(incident.get("x", 0)), float(incident.get("y", 0))))
	var radius := 13.0 + sin(Time.get_ticks_msec() / 160.0) * 3.0
	draw_circle(draw_position, radius, Color("d6a348", .35)); draw_arc(draw_position, radius, 0, TAU, 24, Color("efbd54"), 3)
	draw_string(ThemeDB.fallback_font, draw_position + Vector2(-7, 5), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("2a2117"))

func draw_hud() -> void:
	draw_rect(Rect2(16, 16, 226, 54), Color("0c1518", .9), true)
	draw_string(ThemeDB.fallback_font, Vector2(30, 40), "BUILD MODE", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("efbc54"))
	var hint := "Left drag/place • drag objects • right-click to rotate"
	draw_string(ThemeDB.fallback_font, Vector2(30, 59), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("9aabaa"))

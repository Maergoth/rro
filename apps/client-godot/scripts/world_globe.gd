class_name WorldGlobe
extends Control

signal country_selected(country: Dictionary)
signal region_selected(region: Dictionary)

const UI = preload("res://scripts/atlas_ui.gd")
const Surface = preload("res://scripts/preview_surface.gd")
const SURFACE = preload("res://assets/atlas/earth.gdshader")
const MASK = preload("res://assets/ui/atlas/boundaries.png")
const RELIEF = preload("res://assets/ui/atlas/relief.png")
# The index matches the blue channel in tools/three/atlas.mjs.
const ORDER = ["us","ca","mx","gb","fr","jp"]
# Longitude east, latitude north. Camera centers differ from the real service hubs.
const VIEWS = {
	"us": Vector2(-95,32), "ca": Vector2(-98,47), "mx": Vector2(-99,18),
	"gb": Vector2(-5,50), "fr": Vector2(6,44), "jp": Vector2(139,35)
}
# Representative cities, with label leaders routed around nearby hubs.
const HUBS = {
	"us-mid-atlantic":[-76.61,39.29,1,-1], "us-pacific-northwest":[-122.68,45.52,-1,-1],
	"us-gulf-coast":[-90.07,29.95,1,1], "ca-great-lakes":[-79.38,43.65,1,1],
	"ca-british-columbia":[-123.12,49.28,-1,-1], "mx-central":[-99.13,19.43,-1,1],
	"mx-yucatan":[-86.85,21.16,1,-1], "gb-london":[-0.13,51.51,1,1],
	"gb-northwest":[-2.24,53.48,-1,-1], "fr-idf":[2.35,48.86,-1,-1],
	"fr-provence":[5.37,43.30,1,1], "jp-kanto":[139.69,35.69,1,-1],
	"jp-kansai":[135.5,34.69,-1,1]
}
var countries: Array = []
var enabled_mask := 0
var selected_id := ""
var region_id := ""
var hover_id := ""
var region_hover := ""
var zoom := 1.0
var target_zoom := 1.0
var angles := Vector2.ZERO
var target := Vector2.ZERO
var rotation_basis := Basis.IDENTITY
var spin := Vector2.ZERO
var holding := false
var dragged := false
var origin := Vector2.ZERO
var last_drag := 0
var labels: Dictionary = {}
var markers: Dictionary = {}
var surface_ids: Image
var viewport_3d: SubViewport
var planet: MeshInstance3D
var camera: Camera3D
var earth_material: ShaderMaterial
var label_face := UI.font(720)
var label_style := UI.box(Color("10466ffa"),Color("edfaffdc"),18)
var active_style := UI.box(Color("beef69"),Color.WHITE,18)
var hover_style := UI.box(Color("007f92"),UI.PAPER,18)
var initial_view := true
var controls_enabled := true

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP if controls_enabled else Control.MOUSE_FILTER_IGNORE
	surface_ids = MASK.get_image()
	viewport_3d = SubViewport.new()
	viewport_3d.own_world_3d = true
	viewport_3d.transparent_bg = true
	texture_filter = TEXTURE_FILTER_LINEAR
	viewport_3d.gui_disable_input = true
	add_child(viewport_3d)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = Vector3(0,0,4)
	viewport_3d.add_child(camera)
	planet = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1
	sphere.height = 2
	sphere.radial_segments = 192
	sphere.rings = 96
	planet.mesh = sphere
	earth_material = ShaderMaterial.new()
	earth_material.shader = SURFACE
	earth_material.set_shader_parameter("terrain",RELIEF)
	earth_material.set_shader_parameter("map_ids",MASK)
	planet.material_override = earth_material
	viewport_3d.add_child(planet)
	add_to_group("scaled_views")
	resized.connect(refresh_quality)
	get_window().size_changed.connect(refresh_quality)
	mouse_exited.connect(_clear_hover)
	focus_exited.connect(_clear_hover)
	refresh_quality()

func refresh_quality() -> void:
	if size.x < 1 or size.y < 1:return
	viewport_3d.msaa_3d = Surface.Video.antialiasing()
	viewport_3d.size = Surface.pixels(self)
	_refresh()

func set_countries(value: Array) -> void:
	countries = value
	enabled_mask = 0
	for country in countries:
		var i := ORDER.find(country.id)
		if i>=0 and not country.regions.is_empty():enabled_mask |= 1<<i
	_refresh()

func show_country(code: String, district := "", snap := false) -> void:
	if not VIEWS.has(code):return
	selected_id = code
	region_id = district
	recenter()
	if initial_view or snap:
		angles = target
		zoom = target_zoom
		initial_view = false
	_refresh()

func recenter() -> void:
	target = VIEWS.get(selected_id, VIEWS.us)
	target_zoom = 1.0
	spin = Vector2.ZERO
	_clear_hover()

func magnify(factor: float) -> void:
	target_zoom = clampf(target_zoom*factor,0.75,3.5)

func _radius() -> float:
	return minf(size.y*0.443,size.x*0.445)*zoom

func _refresh() -> void:
	if not is_instance_valid(planet) or _radius() < 1.0:return
	rotation_basis = Basis(Vector3.RIGHT,deg_to_rad(angles.y))*Basis(Vector3.UP,-deg_to_rad(angles.x))
	planet.basis = rotation_basis
	earth_material.set_shader_parameter("markets",float(enabled_mask))
	camera.size = size.y/_radius()
	earth_material.set_shader_parameter("selected",float(ORDER.find(selected_id)+1))
	earth_material.set_shader_parameter("hovered",float(ORDER.find(hover_id)+1))
	viewport_3d.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()

func _process(delta: float) -> void:
	if holding or not is_instance_valid(planet):return
	if spin.length_squared()>0.1:
		target += spin*delta
		target.y = clampf(target.y,-87.0,87.0)
		spin *= exp(-7*delta)
	var dx := wrapf(target.x-angles.x,-180.0,180.0)
	var dy := target.y-angles.y
	if absf(dx)+absf(dy)<0.001 and absf(target_zoom-zoom)<0.0001:return
	var factor := 1.0-exp(-8.0*delta)
	angles += Vector2(dx,dy)*factor
	zoom = lerpf(zoom,target_zoom,factor)
	_refresh()

func project_hub(id: String) -> Vector3:
	var hub: Array = HUBS[id]
	return project(float(hub[0]),float(hub[1]))

func project(longitude: float, latitude: float) -> Vector3:
	var lon := deg_to_rad(longitude)
	var lat := deg_to_rad(latitude)
	var face := rotation_basis*Vector3(sin(lon)*cos(lat),sin(lat),cos(lon)*cos(lat))
	return Vector3(size.x*0.5+face.x*_radius(),size.y*0.5-face.y*_radius(),face.z)

func country_at(point: Vector2) -> String:
	if _radius() < 1.0 or not surface_ids:return ""
	var uv := (point-size*0.5)/_radius()
	if uv.length_squared()>1.0:return ""
	var globe_point := rotation_basis.transposed()*Vector3(uv.x,-uv.y,sqrt(1.0-uv.length_squared()))
	var x := wrapi(floori((0.5+atan2(globe_point.x,globe_point.z)/TAU)*surface_ids.get_width()),0,surface_ids.get_width())
	var y := clampi(floori((0.5-asin(clampf(globe_point.y,-1,1))/PI)*surface_ids.get_height()),0,surface_ids.get_height()-1)
	var index := roundi(surface_ids.get_pixel(x,y).b*255.0/32.0)-1
	return ORDER[index] if index>=0 and index<ORDER.size() and enabled_mask & (1<<index) else ""

func region_at(point: Vector2) -> String:
	for key in labels:
		if labels[key].has_point(point):return key
	var closest := ""
	var distance := 14.0
	for key in markers:
		var d := point.distance_to(markers[key])
		if d < distance:
			closest = key
			distance = d
	return closest

func _clear_hover() -> void:
	tooltip_text = ""
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	if hover_id.is_empty() and region_hover.is_empty():return
	hover_id = ""
	region_hover = ""
	_refresh()

func _hover(point: Vector2) -> void:
	var region := region_at(point)
	var code := country_at(point) if region.is_empty() else ""
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not (code+region).is_empty() else Control.CURSOR_DRAG
	if code == hover_id and region == region_hover:return
	region_hover = region
	hover_id = code
	tooltip_text = ""
	for country in countries:
		if country.id==code:tooltip_text = country.name
	_refresh()

func _choose(point: Vector2) -> void:
	var district := region_at(point)
	var code := country_at(point) if district.is_empty() else selected_id
	for country in countries:
		if country.id != code:continue
		for region in country.regions:
			if region.id == district:
				region_selected.emit(region)
				return
		country_selected.emit(country)
		return

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not holding:
			_hover(event.position)
			return
		if not dragged and origin.distance_to(event.position)<5:return
		dragged = true
		mouse_default_cursor_shape = Control.CURSOR_MOVE
		var scale_deg := 59.0/_radius()
		angles += Vector2(-event.relative.x,event.relative.y)*scale_deg
		angles.y = clampf(angles.y,-87,87)
		target = angles
		spin = (Vector2(-event.velocity.x,event.velocity.y)*scale_deg).limit_length(160.0)
		last_drag = Time.get_ticks_msec()
		_refresh()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				origin = event.position
				holding = true
				dragged = false
				spin = Vector2.ZERO
				_clear_hover()
			elif holding:
				holding = false
				if not dragged:_choose(event.position)
				if Time.get_ticks_msec()-last_drag>80:spin = Vector2.ZERO
				_hover(event.position)
		elif event.pressed:
			match event.button_index:
				MOUSE_BUTTON_RIGHT:recenter()
				MOUSE_BUTTON_WHEEL_UP:magnify(1.18)
				MOUSE_BUTTON_WHEEL_DOWN:magnify(1.0/1.18)
		accept_event()

func _draw() -> void:
	if not is_instance_valid(planet) or _radius()<1:return
	var center := size*0.5
	var r := _radius()
	var dial := Color("6eacc8",0.3)
	# Brass scale and atmosphere sit behind the transparent render of the sphere.
	for i in range(24,0,-1):
		draw_circle(center,r+i,Color(0.18,0.67,0.92,0.033*exp(-i*0.15)))
	draw_arc(center,r+16,0,TAU,240,dial,1,true)
	for i in 120:
		var axis := Vector2.RIGHT.rotated(i*TAU/120)
		var major := i%10==0
		draw_line(center+axis*(r+16),center+axis*(r+(26 if major else 20)),Color("acd8e6",0.65) if major else dial,1.1,true)
	draw_texture_rect(viewport_3d.get_texture(),Rect2(Vector2.ZERO,size),false)
	labels.clear()
	markers.clear()
	for country in countries:
		if country.id != selected_id:continue
		for item in country.regions:
			if HUBS.has(item.id) and item.id!=region_id:_marker(item)
		for item in country.regions:
			if HUBS.has(item.id) and item.id==region_id:_marker(item)

func _marker(item: Dictionary) -> void:
	var hub: Array = HUBS[item.id]
	var pos := project_hub(item.id)
	var point := Vector2(pos.x,pos.y)
	if pos.z<0.06 or not Rect2(Vector2.ZERO,size).grow(-7).has_point(point):return
	markers[item.id] = point
	var active: bool = item.id==region_id
	var over: bool = item.id==region_hover
	var ink: Color = Color("beef69") if active else UI.PAPER
	var sx := float(hub[2])
	var sy := float(hub[3])
	var width := label_face.get_string_size(item.name,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+30
	var bend := point+Vector2(48*sx,52*sy)
	var plate := Rect2(bend.x+(18 if sx>0 else -width-18),bend.y-18,width,36)
	plate.position.x = clampf(plate.position.x,7,size.x-plate.size.x-7)
	plate.position.y = clampf(plate.position.y,7,size.y-plate.size.y-7)
	var visible_label := true
	for other in labels.values():
		if plate.intersects(other.grow(4)):visible_label = false
	if visible_label and not plate.grow(12).has_point(point):
		labels[item.id] = plate
		var end := plate.get_center()-Vector2(sx*width*0.5,0)
		bend = end-Vector2(sx*18,0)
		var connector := PackedVector2Array([point,bend,end])
		draw_polyline(connector,Color("0b1c27",.45),4,true)
		draw_polyline(connector,ink,1.7,true)
		draw_style_box(active_style if active else (hover_style if over else label_style),plate)
		draw_string(label_face,plate.position+Vector2(15,24),item.name,HORIZONTAL_ALIGNMENT_LEFT,-1,17,UI.INK if active else UI.PAPER)
	# Never move a hub away from its coordinates to resolve a tight pair.
	var pin_scale := 1.0
	for other in countries:
		if other.id!=selected_id:continue
		for neighbor in other.regions:
			if neighbor.id==item.id or not HUBS.has(neighbor.id):continue
			var next := project_hub(neighbor.id)
			if next.z<0.06:continue
			var gap := point.distance_to(Vector2(next.x,next.y))
			pin_scale = minf(pin_scale,clampf(gap/24.0,0.48,1.0))
	if active or over:
		draw_circle(point,17*pin_scale,Color(ink,.27))
		draw_circle(point,14*pin_scale,ink,false,1.4,true)
	draw_circle(point,(9 if active else 7)*pin_scale,UI.INK,true,-1,true)
	draw_circle(point,(6 if active else 4.5)*pin_scale,ink,true,-1,true)
